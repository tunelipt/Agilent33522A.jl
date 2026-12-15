# Per-channel settings. Every function takes the channel number (1 or 2).
# Setters accept a number or one of :MIN, :MAX, :DEF (as the SCPI keywords).

const WAVEFORMS = (:SIN, :SQU, :TRI, :RAMP, :PULS, :PRBS, :NOIS, :ARB, :DC)

function _chk(ch::Integer)
    ch in (1, 2) || throw(ArgumentError("channel must be 1 or 2, got $ch"))
    return ch
end

_src(ch) = "SOUR$(_chk(ch)):"

_num(x::Real) = (isfinite(x) || throw(ArgumentError("value must be finite, got $x")); string(Float64(x)))
function _num(x::Symbol)
    s = uppercase(String(x))
    s in ("MIN", "MAX", "DEF") || throw(ArgumentError("expected :MIN, :MAX or :DEF, got :$x"))
    return s
end

_kw(x) = uppercase(String(x))

# Define getter/setter pairs that map to one numeric SCPI header.
for (name, header) in [(:frequency, "FREQ"),
                       (:amplitude, "VOLT"),
                       (:offset, "VOLT:OFFS"),
                       (:phase, "PHAS"),
                       (:highlevel, "VOLT:HIGH"),
                       (:lowlevel, "VOLT:LOW"),
                       (:dutycycle, "FUNC:SQU:DCYC"),
                       (:symmetry, "FUNC:RAMP:SYMM"),
                       (:pulsewidth, "FUNC:PULS:WIDT")]
    setter = Symbol(name, :!)
    @eval begin
        $setter(fg::FuncGen, ch::Integer, x) = write(fg, string(_src(ch), $header, " ", _num(x)))
        $name(fg::FuncGen, ch::Integer) = query_float(fg, string(_src(ch), $header, "?"))
    end
end

@doc "    frequency!(fg, ch, hz)\n    frequency(fg, ch) -> Float64\n\nWaveform frequency in Hz." frequency!
@doc (@doc frequency!) frequency
@doc "    amplitude!(fg, ch, v)\n    amplitude(fg, ch) -> Float64\n\nAmplitude, in the unit set by [`voltunit!`](@ref) (Vpp by default)." amplitude!
@doc (@doc amplitude!) amplitude
@doc "    offset!(fg, ch, v)\n    offset(fg, ch) -> Float64\n\nDC offset in volts." offset!
@doc (@doc offset!) offset
@doc "    phase!(fg, ch, deg)\n    phase(fg, ch) -> Float64\n\nPhase offset in degrees." phase!
@doc (@doc phase!) phase
@doc "    highlevel!(fg, ch, v)\n    highlevel(fg, ch) -> Float64\n\nHigh voltage level (alternative to amplitude and offset)." highlevel!
@doc (@doc highlevel!) highlevel
@doc "    lowlevel!(fg, ch, v)\n    lowlevel(fg, ch) -> Float64\n\nLow voltage level (alternative to amplitude and offset)." lowlevel!
@doc (@doc lowlevel!) lowlevel
@doc "    dutycycle!(fg, ch, percent)\n    dutycycle(fg, ch) -> Float64\n\nSquare-wave duty cycle in percent." dutycycle!
@doc (@doc dutycycle!) dutycycle
@doc "    symmetry!(fg, ch, percent)\n    symmetry(fg, ch) -> Float64\n\nRamp symmetry in percent (50 is a triangle)." symmetry!
@doc (@doc symmetry!) symmetry
@doc "    pulsewidth!(fg, ch, seconds)\n    pulsewidth(fg, ch) -> Float64\n\nPulse width in seconds." pulsewidth!
@doc (@doc pulsewidth!) pulsewidth

"""
    waveform!(fg, ch, w)
    waveform(fg, ch) -> Symbol

Waveform shape: one of `:SIN, :SQU, :TRI, :RAMP, :PULS, :PRBS, :NOIS, :ARB, :DC`.
For `:ARB`, choose the waveform first with [`arb_load!`](@ref) or [`arb_select!`](@ref).
"""
function waveform!(fg::FuncGen, ch::Integer, w)
    s = Symbol(_kw(w))
    s in WAVEFORMS || throw(ArgumentError("unknown waveform :$w; use one of $(WAVEFORMS)"))
    write(fg, string(_src(ch), "FUNC ", s))
end
waveform(fg::FuncGen, ch::Integer) = Symbol(query(fg, string(_src(ch), "FUNC?")))

"""
    edgetime!(fg, ch, seconds)

Pulse rise and fall time (both edges), in seconds.
"""
edgetime!(fg::FuncGen, ch::Integer, t) = write(fg, string(_src(ch), "FUNC:PULS:TRAN ", _num(t)))

"""
    voltunit!(fg, ch, unit)
    voltunit(fg, ch) -> Symbol

Unit for [`amplitude!`](@ref): `:VPP`, `:VRMS` or `:DBM`.
"""
function voltunit!(fg::FuncGen, ch::Integer, unit)
    u = _kw(unit)
    u in ("VPP", "VRMS", "DBM") || throw(ArgumentError("unit must be :VPP, :VRMS or :DBM"))
    write(fg, string(_src(ch), "VOLT:UNIT ", u))
end
voltunit(fg::FuncGen, ch::Integer) = Symbol(query(fg, string(_src(ch), "VOLT:UNIT?")))

"""
    load!(fg, ch, ohms)
    load(fg, ch) -> Float64

Expected load impedance in ohms (1 to 10 kΩ), or `Inf` for high impedance.
The instrument uses it to compute the displayed voltages; the real output
impedance is always 50 Ω.
"""
function load!(fg::FuncGen, ch::Integer, ohms)
    v = (ohms isa Real && isinf(ohms)) ? "INF" : _num(ohms)
    write(fg, string("OUTP$(_chk(ch)):LOAD ", v))
end
load(fg::FuncGen, ch::Integer) = query_float(fg, "OUTP$(_chk(ch)):LOAD?")

"""
    output!(fg, ch, on::Bool)
    output(fg, ch) -> Bool

Turn the channel's output on or off.
"""
output!(fg::FuncGen, ch::Integer, on::Bool) = write(fg, string("OUTP$(_chk(ch)) ", on ? "ON" : "OFF"))
output(fg::FuncGen, ch::Integer) = query_bool(fg, "OUTP$(_chk(ch))?")

"""
    configure!(fg, ch; waveform, frequency, amplitude, offset, phase, load, check=true)

Set several parameters at once; any keyword left out is unchanged. Unlike
SCPI `APPLy`, this does not turn the output on. With `check=true` it reads the
error queue afterwards and throws an [`InstrumentError`](@ref) if a value was
rejected.

```julia
configure!(fg, 1; waveform=:SQU, frequency=10e3, amplitude=2.0, offset=0.5)
```
"""
function configure!(fg::FuncGen, ch::Integer; waveform=nothing, frequency=nothing,
                    amplitude=nothing, offset=nothing, phase=nothing, load=nothing,
                    check::Bool=true)
    load === nothing || load!(fg, ch, load)
    waveform === nothing || waveform!(fg, ch, waveform)
    frequency === nothing || frequency!(fg, ch, frequency)
    amplitude === nothing || amplitude!(fg, ch, amplitude)
    offset === nothing || offset!(fg, ch, offset)
    phase === nothing || phase!(fg, ch, phase)
    check && check_errors(fg)
    return nothing
end

"""
    phase_sync!(fg)

Restart the phase of both channels together, so that their phase offsets
are relative to each other.
"""
phase_sync!(fg::FuncGen) = write(fg, "SOUR1:PHAS:SYNC")

# ---------------------------------------------------------------- burst / trigger

"""
    burst!(fg, ch, on::Bool; ncycles=nothing, mode=nothing, period=nothing, phase=nothing)
    burst(fg, ch) -> Bool

Turn burst mode on or off and optionally set its parameters:

- `ncycles`: cycles per burst (an integer, or `Inf` for an infinite burst)
- `mode`: `:TRIG` (triggered) or `:GAT` (gated by the external trigger input)
- `period`: interval between bursts in seconds, for an internal (`:TIM`) trigger
- `phase`: start phase in degrees

Set the trigger with [`trigger_source!`](@ref).
"""
function burst!(fg::FuncGen, ch::Integer, on::Bool; ncycles=nothing, mode=nothing,
                period=nothing, phase=nothing)
    src = _src(ch)
    if mode !== nothing
        m = _kw(mode)
        m in ("TRIG", "GAT") || throw(ArgumentError("burst mode must be :TRIG or :GAT"))
        write(fg, string(src, "BURS:MODE ", m))
    end
    if ncycles !== nothing
        n = (ncycles isa Real && isinf(ncycles)) ? "INF" :
            ncycles isa Symbol ? _num(ncycles) : string(Int(ncycles))
        write(fg, string(src, "BURS:NCYC ", n))
    end
    period === nothing || write(fg, string(src, "BURS:INT:PER ", _num(period)))
    phase === nothing || write(fg, string(src, "BURS:PHAS ", _num(phase)))
    write(fg, string(src, "BURS:STAT ", on ? "ON" : "OFF"))
end
burst(fg::FuncGen, ch::Integer) = query_bool(fg, string(_src(ch), "BURS:STAT?"))

"""
    trigger_source!(fg, ch, src)

Trigger source for burst and sweep: `:IMM` (immediate), `:EXT` (rear-panel
input), `:TIM` (internal timer) or `:BUS` (software, see [`trigger!`](@ref)).
"""
function trigger_source!(fg::FuncGen, ch::Integer, src)
    s = _kw(src)
    s in ("IMM", "EXT", "TIM", "BUS") || throw(ArgumentError("trigger source must be :IMM, :EXT, :TIM or :BUS"))
    write(fg, string("TRIG$(_chk(ch)):SOUR ", s))
end

"""
    trigger!(fg)

Send a software trigger (`*TRG`) to channels whose trigger source is `:BUS`.
"""
trigger!(fg::FuncGen) = write(fg, "*TRG")
