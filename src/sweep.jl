# Frequency sweep.

"""
    sweep!(fg, ch, on::Bool; start=nothing, stop=nothing, center=nothing, span=nothing,
           time=nothing, spacing=nothing, hold=nothing, returntime=nothing,
           trigger=nothing, check=true)
    sweep(fg, ch) -> Bool

Turn the frequency sweep on channel `ch` on or off and optionally set its
parameters. Any keyword left out keeps its current value.

- `start`, `stop`: start and stop frequencies in Hz (`stop < start` sweeps down).
  Alternatively give `center` and `span` (don't mix the two pairs).
- `time`: sweep time in seconds, from start to stop.
- `spacing`: `:LIN` (linear) or `:LOG` (logarithmic).
- `hold`: time to stay at the stop frequency, in seconds.
- `returntime`: time to return from stop to start, in seconds.
- `trigger`: trigger source; same values as [`trigger_source!`](@ref).
  With `:IMM` (the default) the sweep repeats continuously.

Sweeps work with sine, square, ramp, triangle and pulse waveforms. The output
is not turned on. With `check=true` the error queue is read afterwards and an
[`InstrumentError`](@ref) is thrown if a value was rejected.

```julia
sweep!(fg, 1, true; start=100, stop=10e3, time=1.0, spacing=:LOG)
output!(fg, 1, true)
```
"""
function sweep!(fg::FuncGen, ch::Integer, on::Bool; start=nothing, stop=nothing,
                center=nothing, span=nothing, time=nothing, spacing=nothing,
                hold=nothing, returntime=nothing, trigger=nothing, check::Bool=true)
    src = _src(ch)
    if (start !== nothing || stop !== nothing) && (center !== nothing || span !== nothing)
        throw(ArgumentError("give either start/stop or center/span, not both"))
    end
    if spacing !== nothing
        s = _kw(spacing)
        s in ("LIN", "LOG") || throw(ArgumentError("spacing must be :LIN or :LOG"))
        write(fg, string(src, "SWE:SPAC ", s))
    end
    start === nothing || write(fg, string(src, "FREQ:STAR ", _num(start)))
    stop === nothing || write(fg, string(src, "FREQ:STOP ", _num(stop)))
    center === nothing || write(fg, string(src, "FREQ:CENT ", _num(center)))
    span === nothing || write(fg, string(src, "FREQ:SPAN ", _num(span)))
    time === nothing || write(fg, string(src, "SWE:TIME ", _num(time)))
    hold === nothing || write(fg, string(src, "SWE:HTIM ", _num(hold)))
    returntime === nothing || write(fg, string(src, "SWE:RTIM ", _num(returntime)))
    trigger === nothing || trigger_source!(fg, ch, trigger)
    write(fg, string(src, "SWE:STAT ", on ? "ON" : "OFF"))
    check && check_errors(fg)
    return nothing
end

sweep(fg::FuncGen, ch::Integer) = query_bool(fg, string(_src(ch), "SWE:STAT?"))

"""
    sweep_settings(fg, ch) -> NamedTuple

Read the channel's sweep settings:
`(on, start, stop, center, span, time, spacing, hold, returntime)`.
"""
function sweep_settings(fg::FuncGen, ch::Integer)
    src = _src(ch)
    return (on         = sweep(fg, ch),
            start      = query_float(fg, string(src, "FREQ:STAR?")),
            stop       = query_float(fg, string(src, "FREQ:STOP?")),
            center     = query_float(fg, string(src, "FREQ:CENT?")),
            span       = query_float(fg, string(src, "FREQ:SPAN?")),
            time       = query_float(fg, string(src, "SWE:TIME?")),
            spacing    = Symbol(query(fg, string(src, "SWE:SPAC?"))),
            hold       = query_float(fg, string(src, "SWE:HTIM?")),
            returntime = query_float(fg, string(src, "SWE:RTIM?")))
end
