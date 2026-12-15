# Channel 1: logarithmic frequency sweep 100 Hz -> 10 kHz in 1 s, repeating,
# then turn the output on. Stop it with examples/06_outputs_off.jl.
#
#   julia --project=. examples/04_sweep.jl
include("common.jl")

connect_fg() do fg
    waveform!(fg, 1, :SIN)
    sweep!(fg, 1, true; start=100, stop=10e3, time=1.0, spacing=:LOG,
           hold=0, returntime=0, trigger=:IMM)
    output!(fg, 1, true)
    println(sweep_settings(fg, 1))
    print_state(fg)
end
