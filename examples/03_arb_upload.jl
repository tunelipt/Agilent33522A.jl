# Channel 2: upload a damped sine (5 cycles decaying exponentially) as an
# arbitrary waveform, play it at 1 MSa/s (1000 points -> repeats every 1 ms)
# at 1 Vpp, then turn the output on.
#
# arb_load! keeps the channel's amplitude and offset; the amplitude is then set
# explicitly anyway. For this asymmetric waveform 1 Vpp gives about +0.6 / -0.4 V.
#
#   julia --project=. examples/03_arb_upload.jl
include("common.jl")

t = range(0, 1; length=1000)
y = sin.(2π * 5 .* t) .* exp.(-4 .* t)

connect_fg() do fg
    arb_load!(fg, 2, y; name="DAMPED", srate=1e6, normalize=true)
    amplitude!(fg, 2, 1.0)
    offset!(fg, 2, 0.0)
    check_errors(fg)
    output!(fg, 2, true)
    println("points: ", query(fg, "SOUR2:DATA:ATTR:POIN?"))   # unquoted name/none: see AGENTS.md
    print_state(fg)
end
