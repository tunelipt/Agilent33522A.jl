# Stop any sweep or burst and turn both outputs off. Other settings are kept,
# so turning an output on again resumes the same signal.
#
#   julia --project=. examples/06_outputs_off.jl
include("common.jl")

connect_fg() do fg
    for ch in (1, 2)
        sweep!(fg, ch, false; check=false)
        burst!(fg, ch, false)
        output!(fg, ch, false)
    end
    check_errors(fg)
    print_state(fg)
end
