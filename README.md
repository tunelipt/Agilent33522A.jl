# Agilent33522A.jl

Control an Agilent/Keysight 33522A two-channel function/arbitrary waveform
generator from Julia over LAN. Commands go to the instrument's SCPI socket
(TCP port 5025), so no VISA installation is needed.

## Install

```julia
using Pkg
Pkg.add(url="https://github.com/tunelipt/Agilent33522A.jl")
```

## Example

```julia
using Agilent33522A

fg = FuncGen("192.168.0.230")          # timeout=5.0 s by default
println(idn(fg))

# Channel 1: 10 kHz square wave, 2 Vpp, 0.5 V offset, into 50 Ω
configure!(fg, 1; waveform=:SQU, frequency=10e3, amplitude=2.0, offset=0.5, load=50)
dutycycle!(fg, 1, 25)
output!(fg, 1, true)

frequency(fg, 1)                        # -> 10000.0

# Channel 2: arbitrary waveform at 1 MSa/s
t = range(0, 1; length=1000)
arb_load!(fg, 2, sin.(2π*5 .* t) .* exp.(-4 .* t); name="DAMPED", srate=1e6)
amplitude!(fg, 2, 1.0)
output!(fg, 2, true)

# Channel 1: logarithmic sweep 100 Hz -> 10 kHz in 1 s, repeating
sweep!(fg, 1, true; start=100, stop=10e3, time=1.0, spacing=:LOG)
sweep!(fg, 1, false)                    # back to a fixed frequency

# Triggered burst of 3 cycles on channel 1
burst!(fg, 1, true; ncycles=3, mode=:TRIG)
trigger_source!(fg, 1, :BUS)
trigger!(fg)

close(fg)
```

The do-block form closes the connection for you:

```julia
FuncGen("192.168.0.230") do fg
    frequency!(fg, 1, 2e3)
end
```

## Examples

The [examples/](examples) folder has one script for each task tried on the
instrument. Run them from the package folder:

```bash
julia --project=. examples/01_identify.jl
```

| Script | What it does | Changes outputs? |
|---|---|---|
| `01_identify.jl` | Identify the instrument and print both channels' state | no (read-only) |
| `02_sine.jl` | Channel 1: 1 kHz sine, 1 Vpp, output on | yes |
| `03_arb_upload.jl` | Channel 2: upload a damped sine, 1 MSa/s, 1 Vpp, output on | yes |
| `04_sweep.jl` | Channel 1: log sweep 100 Hz → 10 kHz in 1 s, output on | yes |
| `05_high_impedance.jl` | Both channels: high-impedance load, 1 Vpp | settings only |
| `06_outputs_off.jl` | Stop sweeps/bursts and turn both outputs off | yes (off) |
| `07_check_levels.jl` | Check amplitude agrees with high/low levels (troubleshooting) | no (read-only) |

They use `192.168.0.230:5025` unless `AGILENT33522A_HOST` / `AGILENT33522A_PORT` are set.

## Functions

| Area | Functions |
|---|---|
| Connection | `FuncGen`, `close`, `isopen`, `reconnect!` |
| Raw SCPI | `write(fg, cmd)`, `query`, `query_float`, `query_int`, `query_bool` |
| System | `idn`, `reset!`, `clear!`, `wait_complete`, `errors`, `check_errors` |
| Channel (`ch` = 1 or 2) | `waveform!`, `frequency!`, `amplitude!`, `offset!`, `phase!`, `highlevel!`, `lowlevel!`, `voltunit!`, `load!`, `output!`, `configure!`, `dutycycle!`, `symmetry!`, `pulsewidth!`, `edgetime!`, `phase_sync!` |
| Burst / trigger | `burst!`, `burst`, `trigger_source!`, `trigger!` |
| Frequency sweep | `sweep!`, `sweep`, `sweep_settings` |
| Arbitrary waveforms | `arb_load!`, `arb_select!`, `arb_srate!`, `arb_clear!`, `arb_catalog` |

Each setter `name!` has a getter `name(fg, ch)` that reads the value back,
except `edgetime!`, `phase_sync!` and `arb_clear!`. Numeric setters also accept `:MIN`, `:MAX` and `:DEF`.
Every function has a docstring: try `?arb_load!` in the REPL.

Anything not covered can be sent as raw SCPI, e.g.
`write(fg, "SOUR1:AM:STAT ON")` or `query(fg, "SOUR1:AM:DEPT?")`.

`arb_load!` keeps the channel's amplitude and offset (the instrument would
otherwise reset the amplitude to 0.1 Vpp); pass `keep_levels=false` to skip that.

## Errors and timeouts

- Setters don't check the instrument's error queue, so they stay fast.
  `configure!` and `arb_load!` do check it. Call `check_errors(fg)` after other
  settings to get an `InstrumentError` if the instrument rejected a value.
- If a query gets no answer in time, an `InstrumentTimeout` is thrown and the
  socket is closed. Call `reconnect!(fg)` to continue.

## Tests

```julia
Pkg.test("Agilent33522A")
```

The tests run against a fake instrument on localhost. To also run read-only
checks against the real instrument (they only query it), set
`AGILENT33522A_HOST=192.168.0.230` before running the tests.

## License

MIT, see [LICENSE](LICENSE).
