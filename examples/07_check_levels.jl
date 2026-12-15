# Troubleshooting (read-only): check that each channel's amplitude agrees with
# its high and low levels. Once, the instrument got stuck accepting and reporting
# new values without applying them; a power cycle fixed it (see AGENTS.md).
#
# The check applies to symmetric waveforms (sine, square, triangle, ramp, pulse).
# For an arbitrary waveform the levels depend on the samples and are only printed.
#
#   julia --project=. examples/07_check_levels.jl
include("common.jl")

connect_fg() do fg
    ok = true
    for ch in (1, 2)
        w = waveform(fg, ch)
        a, hi, lo = amplitude(fg, ch), highlevel(fg, ch), lowlevel(fg, ch)
        print("CH$ch: $w amplitude $a Vpp, high $hi, low $lo -> ")
        if voltunit(fg, ch) != :VPP
            println("not checked (amplitude unit is ", voltunit(fg, ch), ")")
        elseif w in (:SIN, :SQU, :TRI, :RAMP, :PULS)
            if isapprox(hi - lo, a; rtol=1e-3, atol=1e-4)
                println("OK")
            else
                println("MISMATCH: high - low = ", hi - lo, " Vpp")
                ok = false
            end
        else
            println("not checked (", w, ")")
        end
    end
    errs = errors(fg)
    isempty(errs) || println("errors: ", join(errs, "; "))
    println(ok ? "Levels consistent." :
            "Levels inconsistent: verify with a scope; if it disagrees, power-cycle the generator.")
end
