using Agilent33522A
using Test

include("mockserver.jl")

# Wait until the mock has logged `n` commands (writes are not acknowledged).
function waitlog(m, n; t=2.0)
    timedwait(() -> length(m.log) >= n, t; pollint=0.005)
    return m.log
end

@testset "Agilent33522A (mock instrument)" begin
    m = MockFG()
    fg = FuncGen("127.0.0.1"; port=m.port, timeout=2.0)

    @testset "connection and basics" begin
        @test isopen(fg)
        @test occursin("33522A", idn(fg))
        @test occursin("connected", sprint(show, fg))
        reset!(fg)
        @test "*RST" in m.log
        @test errors(fg) == String[]
        push!(m.errors, "-222,\"Data out of range\"", "-113,\"Undefined header\"")
        @test_throws InstrumentError check_errors(fg)
        @test errors(fg) == String[]
    end

    @testset "channel settings round-trip" begin
        for ch in (1, 2)
            frequency!(fg, ch, 1234.5);  @test frequency(fg, ch) == 1234.5
            amplitude!(fg, ch, 0.75);    @test amplitude(fg, ch) == 0.75
            offset!(fg, ch, -0.1);       @test offset(fg, ch) == -0.1
            phase!(fg, ch, 90);          @test phase(fg, ch) == 90
            dutycycle!(fg, ch, 25);      @test dutycycle(fg, ch) == 25
            waveform!(fg, ch, :squ);     @test waveform(fg, ch) == :SQU
            voltunit!(fg, ch, :vrms);    @test voltunit(fg, ch) == :VRMS
            output!(fg, ch, true);       @test output(fg, ch)
            output!(fg, ch, false);      @test !output(fg, ch)
        end
        @test "SOUR2:FREQ 1234.5" in m.log
        @test "OUTP1 ON" in m.log

        frequency!(fg, 1, :MAX); idn(fg)
        @test m.state["SOUR1:FREQ?"] == "MAX"

        load!(fg, 1, 50);   @test load(fg, 1) == 50
        load!(fg, 1, Inf); idn(fg); @test "OUTP1:LOAD INF" in m.log
        m.state["OUTP1:LOAD?"] = "+9.900000000000000E+37"
        @test load(fg, 1) == Inf
    end

    @testset "argument checks" begin
        @test_throws ArgumentError frequency!(fg, 3, 1e3)
        @test_throws ArgumentError waveform!(fg, 1, :FOO)
        @test_throws ArgumentError amplitude!(fg, 1, NaN)
        @test_throws ArgumentError offset!(fg, 1, :LOTS)
        @test_throws ArgumentError voltunit!(fg, 1, :AMPS)
    end

    @testset "configure!" begin
        n = length(m.log)
        configure!(fg, 2; waveform=:SIN, frequency=1e3, amplitude=2.0, offset=0.5, load=50)
        new = m.log[n+1:end]
        @test new[1:5] == ["OUTP2:LOAD 50.0", "SOUR2:FUNC SIN", "SOUR2:FREQ 1000.0",
                           "SOUR2:VOLT 2.0", "SOUR2:VOLT:OFFS 0.5"]
        @test !any(startswith("OUTP2 "), new)      # does not touch the output
        push!(m.errors, "-222,\"Data out of range\"")
        @test_throws InstrumentError configure!(fg, 2; frequency=1e9)
    end

    @testset "burst and trigger" begin
        n = length(m.log)
        burst!(fg, 1, true; ncycles=5, mode=:TRIG, phase=0)
        trigger_source!(fg, 1, :BUS)
        trigger!(fg)
        @test burst(fg, 1)
        @test m.log[n+1:n+6] == ["SOUR1:BURS:MODE TRIG", "SOUR1:BURS:NCYC 5", "SOUR1:BURS:PHAS 0.0",
                                 "SOUR1:BURS:STAT ON", "TRIG1:SOUR BUS", "*TRG"]
        burst!(fg, 1, false; ncycles=Inf)
        @test "SOUR1:BURS:NCYC INF" in waitlog(m, n + 8)
    end

    @testset "frequency sweep" begin
        n = length(m.log)
        sweep!(fg, 1, true; start=100, stop=10e3, time=2, spacing=:log,
               hold=0.1, returntime=0.2, trigger=:IMM)
        @test m.log[n+1:n+8] == ["SOUR1:SWE:SPAC LOG", "SOUR1:FREQ:STAR 100.0",
                                 "SOUR1:FREQ:STOP 10000.0", "SOUR1:SWE:TIME 2.0",
                                 "SOUR1:SWE:HTIM 0.1", "SOUR1:SWE:RTIM 0.2",
                                 "TRIG1:SOUR IMM", "SOUR1:SWE:STAT ON"]
        @test m.log[n+9] == "SYST:ERR?"
        @test sweep(fg, 1)
        s = sweep_settings(fg, 1)
        @test s.on && s.start == 100 && s.stop == 10e3 && s.time == 2 &&
              s.spacing == :LOG && s.hold == 0.1 && s.returntime == 0.2

        n = length(m.log)
        sweep!(fg, 2, true; center=1e3, span=500)
        @test m.log[n+1:n+3] == ["SOUR2:FREQ:CENT 1000.0", "SOUR2:FREQ:SPAN 500.0",
                                 "SOUR2:SWE:STAT ON"]
        sweep!(fg, 2, false)
        @test !sweep(fg, 2)

        @test_throws ArgumentError sweep!(fg, 1, true; start=1, center=2)
        @test_throws ArgumentError sweep!(fg, 1, true; spacing=:EXP)
        push!(m.errors, "-222,\"Data out of range\"")
        @test_throws InstrumentError sweep!(fg, 1, true; stop=1e12)
    end

    @testset "arbitrary waveform upload" begin
        data = sin.(2π .* (0:99) ./ 100)
        arb_load!(fg, 1, data; name="SINE100", srate=1e5)
        @test "SOUR1:DATA:VOL:CLE" in m.log
        @test "FORM:BORD SWAP" in m.log
        @test "SOUR1:DATA:ARB SINE100,#<block>" in m.log
        @test "SOUR1:FUNC:ARB SINE100" in m.log
        @test "SOUR1:FUNC ARB" in m.log
        @test m.state["SOUR1:FUNC:ARB:SRAT?"] == "100000.0"
        blob = m.blobs[end]
        @test length(blob) == 4 * 100
        @test ltoh.(reinterpret(Float32, blob)) ≈ Float32.(data)

        # normalize
        arb_load!(fg, 2, 3 .* data; name="BIG", normalize=true, select=false)
        @test maximum(abs, reinterpret(Float32, m.blobs[end])) ≈ 1
        @test !("SOUR2:FUNC ARB" in m.log)

        @test_throws ArgumentError arb_load!(fg, 1, 2 .* data)        # out of range
        @test_throws ArgumentError arb_load!(fg, 1, data[1:5])        # too short
        @test_throws ArgumentError arb_load!(fg, 1, data; name="1bad")
        @test_throws ArgumentError arb_load!(fg, 1, [data; NaN])

        # keep_levels: amplitude and offset are read before and restored after
        m.state["SOUR1:VOLT?"] = "+7.5000000000000E-01"
        m.state["SOUR1:VOLT:OFFS?"] = "+1.0000000000000E-01"
        n = length(m.log)
        arb_load!(fg, 1, data; name="KEEP")
        new = m.log[n+1:end]
        iq = findfirst(==("SOUR1:VOLT?"), new)
        iclr = findfirst(==("SOUR1:DATA:VOL:CLE"), new)
        isel = findfirst(==("SOUR1:FUNC ARB"), new)
        iamp = findfirst(==("SOUR1:VOLT 0.75"), new)
        ioff = findfirst(==("SOUR1:VOLT:OFFS 0.1"), new)
        @test all(!isnothing, (iq, iclr, isel, iamp, ioff))
        @test iq < iclr < isel < iamp < ioff
        @test new[end] == "SYST:ERR?"

        n = length(m.log)
        arb_load!(fg, 1, data; name="NOKEEP", keep_levels=false)
        new = m.log[n+1:end]
        @test !any(c -> startswith(c, "SOUR1:VOLT"), new)

        m.state["SOUR1:DATA:VOL:CAT?"] = "\"SINE100\",\"OTHER\""
        @test arb_catalog(fg, 1) == ["SINE100", "OTHER"]
        m.state["SOUR1:DATA:VOL:CAT?"] = "\"\""
        @test arb_catalog(fg, 1) == String[]
    end

    @testset "timeout and reconnect" begin
        push!(m.silent, "SOUR1:FREQ?")
        @test_throws InstrumentTimeout query(fg, "SOUR1:FREQ?"; timeout=0.3)
        @test !isopen(fg)
        @test_throws ErrorException idn(fg)
        reconnect!(fg)
        @test isopen(fg)
        @test occursin("33522A", idn(fg))
    end

    close(fg)
    @test !isopen(fg)

    @testset "do-block closes" begin
        local inner
        r = FuncGen("127.0.0.1"; port=m.port) do g
            inner = g
            idn(g)
        end
        @test occursin("33522A", r)
        @test !isopen(inner)
    end
    close(m)
end

# Optional read-only check against real hardware:
#   AGILENT33522A_HOST=192.168.0.230 julia --project -e 'using Pkg; Pkg.test()'
if haskey(ENV, "AGILENT33522A_HOST")
    @testset "real instrument (read-only)" begin
        FuncGen(ENV["AGILENT33522A_HOST"]) do fg
            @test occursin("33522A", idn(fg))
            for ch in (1, 2)
                @test waveform(fg, ch) isa Symbol
                @test frequency(fg, ch) > 0
                @test amplitude(fg, ch) > 0
                @test offset(fg, ch) isa Float64
                @test output(fg, ch) isa Bool
                @test load(fg, ch) > 0
                @test arb_catalog(fg, ch) isa Vector{String}
            end
            @test errors(fg) isa Vector{String}
        end
    end
end
