"""
    Agilent33522A

Control the Agilent/Keysight 33522A two-channel function/arbitrary waveform
generator over LAN, sending SCPI commands on a raw TCP socket (port 5025).
No VISA library is needed.

```julia
using Agilent33522A
fg = FuncGen("192.168.0.230")
configure!(fg, 1; waveform=:SIN, frequency=1e3, amplitude=1.0, offset=0.0)
output!(fg, 1, true)
close(fg)
```
"""
module Agilent33522A

using Sockets

export FuncGen, InstrumentTimeout, InstrumentError
export query, query_float, query_int, query_bool
export idn, reset!, clear!, wait_complete, errors, check_errors, reconnect!
export waveform!, waveform, frequency!, frequency, amplitude!, amplitude,
       offset!, offset, phase!, phase, highlevel!, highlevel, lowlevel!, lowlevel,
       voltunit!, voltunit, load!, load, output!, output, configure!,
       dutycycle!, dutycycle, symmetry!, symmetry, pulsewidth!, pulsewidth,
       edgetime!, phase_sync!
export burst!, burst, trigger_source!, trigger!
export sweep!, sweep, sweep_settings
export arb_load!, arb_select!, arb_srate!, arb_srate, arb_clear!, arb_catalog

include("connection.jl")
include("channel.jl")
include("sweep.jl")
include("arb.jl")

end # module
