# A fake 33522A on localhost: it logs each command, remembers "HEADER value"
# settings so that "HEADER?" returns them, and decodes SCPI binary blocks.

using Sockets

mutable struct MockFG
    server::Sockets.TCPServer
    port::Int
    log::Vector{String}
    state::Dict{String,String}
    blobs::Vector{Vector{UInt8}}
    errors::Vector{String}      # replies for SYST:ERR?, consumed in order
    silent::Set{String}         # queries that get no reply (to test timeouts)
end

function MockFG()
    port, server = listenany(ip"127.0.0.1", 40000)
    m = MockFG(server, Int(port), String[], Dict{String,String}(),
               Vector{UInt8}[], String[], Set{String}())
    @async while isopen(m.server)
        sock = try
            accept(m.server)
        catch
            break
        end
        @async _handle(m, sock)
    end
    return m
end

Base.close(m::MockFG) = close(m.server)

function _readcmd(m::MockFG, sock)
    buf = IOBuffer()
    while !eof(sock)
        c = read(sock, UInt8)
        c == UInt8('\n') && return String(take!(buf))
        if c == UInt8('#')                         # definite-length binary block
            nd = parse(Int, Char(read(sock, UInt8)))
            len = parse(Int, String(read(sock, nd)))
            push!(m.blobs, read(sock, len))
            write(buf, "#<block>")
            continue
        end
        write(buf, c)
    end
    return nothing
end

function _handle(m::MockFG, sock)
    try
        while true
            cmd = _readcmd(m, sock)
            cmd === nothing && break
            push!(m.log, cmd)
            isempty(cmd) && continue
            if endswith(cmd, "?")
                cmd in m.silent && continue
                reply = if cmd == "*IDN?"
                    "Agilent Technologies,33522A,MOCK0001,1.14-1.19-1.01-50-00"
                elseif cmd == "*OPC?"
                    "1"
                elseif cmd == "SYST:ERR?"
                    isempty(m.errors) ? "+0,\"No error\"" : popfirst!(m.errors)
                else
                    get(m.state, cmd, "0")
                end
                write(sock, reply, "\n")
            else
                parts = split(cmd, ' '; limit=2)
                length(parts) == 2 && (m.state[parts[1] * "?"] = parts[2])
            end
        end
    catch e
        e isa Base.IOError || e isa EOFError || rethrow()
    finally
        close(sock)
    end
end
