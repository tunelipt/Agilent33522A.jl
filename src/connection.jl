"""
    InstrumentTimeout(msg)

Thrown when the instrument does not answer within the timeout. The socket is
closed when this happens, because a late answer would otherwise be read as the
reply to the next query. Call [`reconnect!`](@ref) to continue.
"""
struct InstrumentTimeout <: Exception
    msg::String
end
Base.showerror(io::IO, e::InstrumentTimeout) = print(io, "InstrumentTimeout: ", e.msg)

"""
    InstrumentError(errors)

Thrown by [`check_errors`](@ref) when the instrument's error queue is not empty.
`errors` holds the messages read from `SYST:ERR?`.
"""
struct InstrumentError <: Exception
    errors::Vector{String}
end
Base.showerror(io::IO, e::InstrumentError) =
    print(io, "InstrumentError: ", join(e.errors, "; "))

"""
    FuncGen(host; port=5025, timeout=5.0)
    FuncGen(f, host; kwargs...)

Open a connection to a 33522A at `host` (IP address or hostname). `timeout` is
in seconds and applies to connecting and to each query.

The do-block form runs `f(fg)` and closes the connection afterwards:

```julia
FuncGen("192.168.0.230") do fg
    println(idn(fg))
end
```
"""
mutable struct FuncGen
    host::String
    port::Int
    timeout::Float64
    sock::Union{TCPSocket,Nothing}
end

function FuncGen(host::AbstractString; port::Integer=5025, timeout::Real=5.0)
    fg = FuncGen(String(host), Int(port), Float64(timeout), nothing)
    _open!(fg)
    return fg
end

function FuncGen(f::Function, host::AbstractString; kwargs...)
    fg = FuncGen(host; kwargs...)
    try
        return f(fg)
    finally
        close(fg)
    end
end

function _open!(fg::FuncGen)
    t = @async Sockets.connect(fg.host, fg.port)
    if timedwait(() -> istaskdone(t), fg.timeout; pollint=0.01) === :timed_out
        throw(InstrumentTimeout("could not connect to $(fg.host):$(fg.port) within $(fg.timeout) s"))
    end
    fg.sock = _fetch(t)
    return fg
end

# Unwrap TaskFailedException so callers see the original error.
function _fetch(t::Task)
    try
        return fetch(t)
    catch e
        e isa TaskFailedException ? throw(e.task.exception) : rethrow()
    end
end

Base.isopen(fg::FuncGen) = fg.sock !== nothing && isopen(fg.sock)

function Base.close(fg::FuncGen)
    if fg.sock !== nothing
        close(fg.sock)
        fg.sock = nothing
    end
    return nothing
end

"""
    reconnect!(fg)

Close the connection, if open, and connect again. Use this after an
[`InstrumentTimeout`](@ref).
"""
function reconnect!(fg::FuncGen)
    close(fg)
    return _open!(fg)
end

function Base.show(io::IO, fg::FuncGen)
    state = isopen(fg) ? "connected" : "closed"
    print(io, "FuncGen(\"", fg.host, "\", port=", fg.port, ", ", state, ")")
end

function _sock(fg::FuncGen)
    isopen(fg) || error("connection to $(fg.host) is closed; call reconnect!(fg)")
    return fg.sock
end

"""
    write(fg, cmd)

Send one SCPI command (a newline is appended). Does not wait for completion
or check for errors; see [`wait_complete`](@ref) and [`check_errors`](@ref).
"""
function Base.write(fg::FuncGen, cmd::AbstractString)
    s = _sock(fg)
    write(s, cmd, "\n")
    flush(s)
    return nothing
end

# Send raw bytes (used for binary blocks).
_writebytes(fg::FuncGen, data) = (write(_sock(fg), data); nothing)

"""
    query(fg, cmd; timeout=fg.timeout) -> String

Send `cmd` and return the instrument's reply line, without the trailing
newline. Throws [`InstrumentTimeout`](@ref) if no reply arrives in time.
"""
function query(fg::FuncGen, cmd::AbstractString; timeout::Real=fg.timeout)
    write(fg, cmd)
    s = fg.sock
    timedout = Ref(false)
    timer = Timer(timeout) do _
        timedout[] = true
        close(s)
    end
    line = try
        readline(s)
    catch e
        timedout[] || rethrow()
        ""
    finally
        close(timer)
    end
    if timedout[]
        fg.sock = nothing
        isempty(line) && throw(InstrumentTimeout(
            "no reply to \"$cmd\" within $timeout s; connection closed, call reconnect!(fg)"))
    elseif isempty(line)
        # SCPI replies are never empty: the instrument closed the connection.
        close(fg)
        error("empty reply to \"$cmd\": connection closed by the instrument; call reconnect!(fg)")
    end
    return chomp(line)
end

"""
    query_float(fg, cmd) -> Float64

Query and parse a number. The instrument's 9.9E37 ("infinity", e.g. a
high-impedance load) is returned as `Inf`.
"""
function query_float(fg::FuncGen, cmd::AbstractString; kwargs...)
    x = parse(Float64, query(fg, cmd; kwargs...))
    return x >= 9.9e37 ? Inf : x
end

"""
    query_int(fg, cmd) -> Int
"""
query_int(fg::FuncGen, cmd::AbstractString; kwargs...) =
    round(Int, parse(Float64, query(fg, cmd; kwargs...)))

"""
    query_bool(fg, cmd) -> Bool
"""
function query_bool(fg::FuncGen, cmd::AbstractString; kwargs...)
    r = uppercase(strip(query(fg, cmd; kwargs...)))
    r in ("1", "ON") && return true
    r in ("0", "OFF") && return false
    error("unexpected boolean reply to \"$cmd\": \"$r\"")
end

"""
    idn(fg) -> String

Identification string: manufacturer, model, serial number, firmware.
"""
idn(fg::FuncGen) = query(fg, "*IDN?")

"""
    reset!(fg)

Reset the instrument to its factory default state (`*RST`). Outputs are
turned off. Waits until the reset completes.
"""
function reset!(fg::FuncGen)
    write(fg, "*RST")
    wait_complete(fg)
    return nothing
end

"""
    clear!(fg)

Clear the status registers and the error queue (`*CLS`).
"""
clear!(fg::FuncGen) = write(fg, "*CLS")

"""
    wait_complete(fg; timeout=fg.timeout)

Block until all pending operations are finished (`*OPC?`).
"""
function wait_complete(fg::FuncGen; timeout::Real=fg.timeout)
    query(fg, "*OPC?"; timeout=timeout)
    return nothing
end

"""
    errors(fg) -> Vector{String}

Read and empty the instrument's error queue. Returns an empty vector when
there are no errors.
"""
function errors(fg::FuncGen)
    errs = String[]
    for _ in 1:64   # the queue holds at most 20 entries
        e = query(fg, "SYST:ERR?")
        (startswith(e, "+0,") || startswith(e, "0,")) && break
        push!(errs, e)
    end
    return errs
end

"""
    check_errors(fg)

Throw an [`InstrumentError`](@ref) if the error queue is not empty.
"""
function check_errors(fg::FuncGen)
    errs = errors(fg)
    isempty(errs) || throw(InstrumentError(errs))
    return nothing
end
