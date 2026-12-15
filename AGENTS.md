# AGENTS.md

Guide for AI coding agents (and people) using or changing **Agilent33522A.jl**.
For the user-facing overview, see [README.md](README.md).

## What this package is

A Julia package that controls an Agilent/Keysight **33522A** two-channel
function/arbitrary waveform generator over LAN. It sends SCPI text commands on
a raw TCP socket to **port 5025**. It does **not** use VISA, NI-VISA or
Instruments.jl, and its only dependency is the `Sockets` stdlib.

- Lab instrument: `192.168.0.230`, serial MY50004254, firmware 1.14-1.19-1.01-50-00
- Repository: https://github.com/tunelipt/Agilent33522A.jl (MIT; Paulo Jabardo and IPT)

## Safety rules for agents

The generator drives real hardware, and whatever is connected to its outputs
receives the signal.

- **Ask before turning an output on** (`output!(fg, ch, true)`), unless the user
  explicitly asked for it. Changing settings with the output off is harmless.
- **Ask before `reset!`**: it wipes the user's whole setup.
- Prefer read-only queries when checking the instrument.
- When finished, report the state you left: which outputs are on, and whether a
  sweep or burst is running.
- `arb_load!` clears the channel's volatile arb memory by default (`clear=true`),
  deleting the user's other uploaded waveforms. Pass `clear=false` to keep them.

## Using it

```julia
using Agilent33522A

FuncGen("192.168.0.230") do fg            # closes the connection at the end
    println(idn(fg))
    configure!(fg, 1; waveform=:SIN, frequency=1e3, amplitude=1.0, offset=0.0, load=50)
    output!(fg, 1, true)
end
```

From a shell, a one-off command (the project folder above this repo has an
environment with the package `dev`ed):

```bash
julia --project=. -e 'using Agilent33522A; FuncGen("192.168.0.230") do fg; output!(fg, 1, false); output!(fg, 2, false); end'
```

### API at a glance

Channels are always `1` or `2`, and every per-channel function takes `(fg, ch, ...)`.
Each single-setting setter `name!` has a getter `name(fg, ch)`, e.g.
`frequency!`/`frequency`, except `edgetime!`, `trigger_source!` and `arb_select!`.
Actions (`reset!`, `clear!`, `configure!`, `trigger!`, `phase_sync!`, `arb_load!`,
`arb_clear!`, `reconnect!`) have none. To read a value without a getter, use `query`.
The exceptions `InstrumentError` and `InstrumentTimeout` are exported.

| Area | Functions |
|---|---|
| Connection | `FuncGen(host; port=5025, timeout=5.0)`, do-block form, `close`, `isopen`, `reconnect!` |
| Raw SCPI | `write(fg, cmd)`, `query`, `query_float`, `query_int`, `query_bool` |
| System | `idn`, `reset!`, `clear!`, `wait_complete`, `errors`, `check_errors` |
| Channel | `waveform!`, `frequency!`, `amplitude!`, `offset!`, `phase!`, `highlevel!`, `lowlevel!`, `voltunit!`, `load!`, `output!`, `configure!`, `dutycycle!`, `symmetry!`, `pulsewidth!`, `edgetime!`, `phase_sync!` |
| Burst / trigger | `burst!`, `burst`, `trigger_source!`, `trigger!` |
| Sweep | `sweep!`, `sweep`, `sweep_settings` |
| Arbitrary waveform | `arb_load!`, `arb_select!`, `arb_srate!`, `arb_srate`, `arb_clear!`, `arb_catalog` |

Key behaviour:

- Waveforms are Symbols: `:SIN, :SQU, :TRI, :RAMP, :PULS, :PRBS, :NOIS, :ARB, :DC`
  (case-insensitive on input; getters return uppercase).
- Numeric setters take a number or `:MIN`, `:MAX`, `:DEF`. `load!` takes `Inf`
  for high impedance, and `load` returns `Inf` for it (the instrument sends 9.9E37).
- `configure!`, `sweep!` and `arb_load!` check the error queue and throw
  `InstrumentError`. The single setters don't, so call `check_errors(fg)` after them.
- `configure!` and `sweep!` never turn the output on, unlike SCPI `APPLy`. Avoid
  `APPLy` for this reason.
- `arb_load!` needs at least 8 samples in -1…1 (or `normalize=true`), sent as
  little-endian Float32 in a binary block.
- Loading an arb makes the instrument reset the amplitude to 0.1 Vpp, so
  `arb_load!` restores the previous amplitude and offset (`keep_levels=true`).
  For an arb, amplitude means the peak-to-peak of the samples as played, so an
  asymmetric waveform has unequal high/low levels around the offset (e.g. +0.6/-0.4 V at 1 Vpp).
- A query with no reply throws `InstrumentTimeout` and **closes the socket**,
  so a late reply can't be read as the answer to the next query. Then call `reconnect!(fg)`.
- Anything not wrapped can be sent raw: `write(fg, "SOUR1:AM:STAT ON")`,
  `query(fg, "SOUR1:AM:DEPT?")`.

### Quirks of this instrument and firmware (1.14)

- `DATA:ATTR:POIN? "NAME"` (quoted) never answers and times out. Use it unquoted:
  `query(fg, "SOUR2:DATA:ATTR:POIN? DAMPED")`, or no name for the selected arb.
- After setting start/stop in `:LOG` sweep mode, `FREQ:CENT?`/`FREQ:SPAN?`
  can return stale values. Trust start/stop.
- An out-of-range value is **clipped and stored** while raising error -222, so
  the setting changes anyway. Set it again after an `InstrumentError`.
- `DATA:VOL:CLE` reloads the built-in `EXP_RISE`, so `arb_catalog` always lists it.
- Queries return `+1.000000000000000E+03`-style numbers, booleans as `1`/`0`,
  and catalogs as quoted comma lists.
- Uploaded arbitrary waveforms live in volatile memory and are **lost at power-off**.
  Upload them again after a power cycle.

### Troubleshooting: the instrument can get stuck

The instrument once got into a state where it accepted commands, reported the
new values and listed no errors, but didn't apply them to the outputs.
Symptoms seen:

- `amplitude(fg, ch)` disagreed with `highlevel`/`lowlevel`. For example,
  amplitude read 1 Vpp while the levels stayed at ±1 V, and the scope showed 2 Vpp.
  Setting the levels directly did take effect.
- An output that reported on (`output(fg, 2) == true`) put out no signal at all,
  even as a plain sine.

A **power cycle** fixed both problems. To check for this state, set an amplitude
and confirm that `highlevel - lowlevel` matches it (for a symmetric waveform such
as a sine). If it doesn't, or a scope disagrees with the readings, ask the user
to switch the generator off and on.
After that, re-read the state: power-on settings are defaults (outputs off,
0.1 Vpp, 50 Ω load) unless the user changes them on the front panel, and uploaded arbs are gone.

- The load setting only rescales the numbers: the real output impedance is
  always 50 Ω. With a 50 Ω load setting, a high-impedance (1 MΩ) scope input
  shows **twice** the programmed amplitude. Use `load!(fg, ch, Inf)` when
  measuring with a 1 MΩ input.

## Code layout

```
src/Agilent33522A.jl   module, exports, includes
src/connection.jl      FuncGen, socket I/O, timeouts, query helpers, system commands, errors
src/channel.jl         per-channel settings, configure!, burst/trigger
src/sweep.jl           frequency sweep
src/arb.jl             arbitrary waveform upload and memory
test/mockserver.jl     fake 33522A on localhost
test/runtests.jl       tests (mock always; real hardware optional)
examples/              one script per hardware task (01_identify … 07_check_levels), common.jl helpers
```

## Adding a feature

1. Look up the SCPI command in the Keysight 33500 Series Operating and Service
   Guide (SCPI reference chapter).
2. Build commands with the helpers in `channel.jl`:
   - `_src(ch)` → `"SOUR1:"` (also validates `ch`), `_chk(ch)` for `OUTP$ch`/`TRIG$ch`
   - `_num(x)` formats numbers and `:MIN/:MAX/:DEF` and rejects NaN/Inf
   - `_kw(x)` uppercases a Symbol/String keyword; validate it against an allowed list
3. For a plain numeric setting, add `(name, "HEADER")` to the loop in
   `channel.jl`, which defines `name!`/`name`, then add a `@doc` line.
4. Multi-setting functions take keywords defaulting to `nothing` (meaning
   unchanged) and a `check::Bool=true`, like `sweep!`.
5. Export it in `src/Agilent33522A.jl`, add it to the README table and to this file.
6. Add tests (below). Don't use a quoted string argument in a query without
   checking it against the real instrument (see quirks).

## Testing

Example scripts take `AGILENT33522A_HOST`/`AGILENT33522A_PORT`, so they can be
run against the mock server too. `01_identify.jl` and `07_check_levels.jl` are
read-only and safe to run on the instrument at any time. The others change
outputs: ask the user first. Keep the examples working when the API changes.

```bash
cd Agilent33522A && julia --project=. -e 'using Pkg; Pkg.test()'
```

- `test/mockserver.jl` listens on localhost, logs every command in `m.log`,
  stores `"HEADER value"` so that `"HEADER?"` returns `value`, decodes binary blocks
  into `m.blobs`, returns queued `m.errors` from `SYST:ERR?`, and never answers
  queries in `m.silent` (for timeout tests).
- Writes aren't acknowledged. Before asserting on `m.log` or `m.state`, send a
  query (e.g. `idn(fg)`), so that the mock has processed everything before it.
- Real-instrument tests only read, and run when the host is set:

  ```bash
  cd Agilent33522A && AGILENT33522A_HOST=192.168.0.230 julia --project=. -e 'using Pkg; Pkg.test()'
  ```
- For a new feature that sets values, also try it on the instrument with the
  outputs off, read it back with the getter, check `errors(fg)` is empty,
  and restore the previous state.

## Git and publishing

- Push over **HTTPS** with a personal access token: this network blocks SSH
  (port 22) to github.com. The remote is already HTTPS.
- The maintainer pushes manually. Commit when asked, and leave the push to them.
- `Manifest.toml` is ignored on purpose (library package).
- The Julia compat floor is 1.6; it's tested on 1.12.
