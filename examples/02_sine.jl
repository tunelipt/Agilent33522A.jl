# Channel 1: 1 kHz sine, 1 Vpp, no offset, then turn its output on.
#
#   julia --project=. examples/02_sine.jl
include("common.jl")

connect_fg() do fg
    configure!(fg, 1; waveform=:SIN, frequency=1e3, amplitude=1.0, offset=0.0)
    output!(fg, 1, true)
    print_state(fg)
end
