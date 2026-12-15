# Set both channels for a high-impedance load (e.g. a 1 MΩ scope input) and
# 1 Vpp. With the default 50 Ω setting a 1 MΩ input shows twice the amplitude.
# Changing the load only rescales the readings; the amplitude is set again after it.
#
#   julia --project=. examples/05_high_impedance.jl
include("common.jl")

connect_fg() do fg
    for ch in (1, 2)
        load!(fg, ch, Inf)
        amplitude!(fg, ch, 1.0)
    end
    check_errors(fg)
    print_state(fg)
end
