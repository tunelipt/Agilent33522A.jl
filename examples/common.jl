# Shared by the example scripts: instrument address and a state printout.
# Override the address with the environment variables
#   AGILENT33522A_HOST (default 192.168.0.230) and AGILENT33522A_PORT (default 5025).
using Agilent33522A

const HOST = get(ENV, "AGILENT33522A_HOST", "192.168.0.230")
const PORT = parse(Int, get(ENV, "AGILENT33522A_PORT", "5025"))

connect_fg(f) = FuncGen(f, HOST; port=PORT)

"Print the main settings of both channels and the error queue."
function print_state(fg)
    for ch in (1, 2)
        w = waveform(fg, ch)
        line = string("CH", ch, ": ", w)
        if w == :ARB
            line *= string(" ", query(fg, "SOUR$ch:FUNC:ARB?"), " @ ", arb_srate(fg, ch), " Sa/s")
        else
            line *= string(" ", frequency(fg, ch), " Hz")
        end
        line *= string(", ", amplitude(fg, ch), " Vpp, offset ", offset(fg, ch), " V",
                       " (high ", highlevel(fg, ch), " / low ", lowlevel(fg, ch), ")",
                       ", load ", load(fg, ch), " Ω",
                       ", sweep ", sweep(fg, ch) ? "on" : "off",
                       ", output ", output(fg, ch) ? "ON" : "off")
        println(line)
    end
    errs = errors(fg)
    println("errors: ", isempty(errs) ? "none" : join(errs, "; "))
end
