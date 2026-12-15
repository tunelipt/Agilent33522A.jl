# Connect, identify the instrument and print the state of both channels.
# Read-only: changes nothing.
#
#   julia --project=. examples/01_identify.jl
include("common.jl")

connect_fg() do fg
    println(idn(fg))
    print_state(fg)
end
