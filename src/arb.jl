# Arbitrary waveforms held in the channel's volatile memory.

_check_arbname(name) =
    occursin(r"^[A-Za-z][A-Za-z0-9_]*$", name) ||
    throw(ArgumentError("arb name must start with a letter and contain only letters, digits and _ ; got \"$name\""))

"""
    arb_load!(fg, ch, data; name="JLARB", srate=nothing, normalize=false,
              clear=true, select=true, timeout=max(fg.timeout, 30))

Upload the samples in `data` as an arbitrary waveform on channel `ch`.

- Samples must lie in -1…1, which maps to the channel's -amplitude/2 … +amplitude/2
  around the offset. With `normalize=true` the data is scaled so its largest
  absolute value is 1.
- At least 8 points are needed (the 33522A holds up to 1 M points per channel
  as standard).
- `srate`: sample rate in samples/s (sets the playback period to `length(data)/srate`).
- `clear=true` first clears the channel's volatile waveform memory, so repeated
  uploads don't run out of space.
- `select=true` selects the new waveform and switches the channel to `:ARB`.
- `keep_levels=true` reads the channel's amplitude and offset before the upload
  and sets them again afterwards. Without it, the instrument resets the amplitude
  to its default (0.1 Vpp) when the waveform is loaded. For an arbitrary waveform,
  the amplitude is the peak-to-peak of the samples as played.

The data is sent as a binary block of Float32 values. Throws an
[`InstrumentError`](@ref) if the instrument rejects it.

```julia
t = range(0, 1; length=1000)
arb_load!(fg, 1, sin.(2π .* t) .* exp.(-5 .* t); name="DAMPED", srate=1e6)
output!(fg, 1, true)
```
"""
function arb_load!(fg::FuncGen, ch::Integer, data::AbstractVector{<:Real};
                   name::AbstractString="JLARB", srate=nothing, normalize::Bool=false,
                   clear::Bool=true, select::Bool=true, keep_levels::Bool=true,
                   timeout::Real=max(fg.timeout, 30.0))
    src = _src(ch)
    _check_arbname(name)
    n = length(data)
    n >= 8 || throw(ArgumentError("an arbitrary waveform needs at least 8 points, got $n"))
    all(isfinite, data) || throw(ArgumentError("data contains NaN or Inf"))

    x = Float32.(data)
    if normalize
        m = maximum(abs, x)
        m > 0 || throw(ArgumentError("cannot normalize an all-zero waveform"))
        x ./= m
    else
        m = maximum(abs, x)
        m <= 1 || throw(ArgumentError("samples must lie in -1…1 (max |x| = $m); scale them or pass normalize=true"))
    end

    if keep_levels
        amp = query_float(fg, string(src, "VOLT?"))
        off = query_float(fg, string(src, "VOLT:OFFS?"))
    end

    clear && write(fg, string(src, "DATA:VOL:CLE"))
    write(fg, "FORM:BORD SWAP")   # little-endian binary data
    bytes = reinterpret(UInt8, htol.(x))
    len = string(length(bytes))
    write(_sock(fg), string(src, "DATA:ARB ", name, ",#", length(len), len))
    _writebytes(fg, bytes)
    write(fg, "")                 # terminating newline
    wait_complete(fg; timeout=timeout)

    if select
        arb_select!(fg, ch, name)
    end
    srate === nothing || arb_srate!(fg, ch, srate)
    if keep_levels
        write(fg, string(src, "VOLT ", _num(amp)))
        write(fg, string(src, "VOLT:OFFS ", _num(off)))
    end
    check_errors(fg)
    return nothing
end

"""
    arb_select!(fg, ch, name)

Play the arbitrary waveform `name` (already in memory) on channel `ch`.
"""
function arb_select!(fg::FuncGen, ch::Integer, name::AbstractString)
    src = _src(ch)
    write(fg, string(src, "FUNC:ARB ", name))
    write(fg, string(src, "FUNC ARB"))
end

"""
    arb_srate!(fg, ch, sps)
    arb_srate(fg, ch) -> Float64

Arbitrary-waveform sample rate in samples per second.
"""
arb_srate!(fg::FuncGen, ch::Integer, sps) = write(fg, string(_src(ch), "FUNC:ARB:SRAT ", _num(sps)))
arb_srate(fg::FuncGen, ch::Integer) = query_float(fg, string(_src(ch), "FUNC:ARB:SRAT?"))

"""
    arb_clear!(fg, ch)

Erase all user waveforms from channel `ch`'s volatile memory.
"""
arb_clear!(fg::FuncGen, ch::Integer) = write(fg, string(_src(ch), "DATA:VOL:CLE"))

"""
    arb_catalog(fg, ch) -> Vector{String}

Names of the waveforms in channel `ch`'s volatile memory.
"""
function arb_catalog(fg::FuncGen, ch::Integer)
    r = strip(query(fg, string(_src(ch), "DATA:VOL:CAT?")))
    (isempty(r) || r == "\"\"") && return String[]
    return [String(strip(s, ['"', ' '])) for s in split(r, ',')]
end
