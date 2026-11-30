# ~/~ begin <<docs/src/cameras.md#test/cameras.jl>>[init]
using Scam
using Scam: frame, project, prepare, points

@testset "cameras" begin
    c = Camera((1, 2, 3), (4, -1, 5), (0, 0, 1))
    @test collect(frame(c, (4, -1, 5))) ≈ [0, 0, sqrt(22)] atol = 1e-12
    @test Scam.dot3(c.right, c.up) ≈ 0 atol = 1e-12
    @test collect(Scam.cross3(c.right, c.up)) ≈ collect(.-c.forward)
    @test c.up[3] > 0
    @test_throws ArgumentError Camera((0, 0, 0), (0, 0, 1), (0, 0, 1))

    @test collect(hammer(0, 0)) ≈ [0, 0] atol = 1e-12
    @test collect(hammer(π, 0)) ≈ [2√2, 0] atol = 1e-12
    @test collect(hammer(0, π / 2)) ≈ [0, √2] atol = 1e-12
    for (λ, φ) in ((0.3, 0.2), (-2.5, 1.1), (3.0, -0.7))
        h = 1e-6
        ∂λ = (hammer(λ + h, φ) .- hammer(λ - h, φ)) ./ 2h
        ∂φ = (hammer(λ, φ + h) .- hammer(λ, φ - h)) ./ 2h
        @test ∂λ[1] * ∂φ[2] - ∂λ[2] * ∂φ[1] ≈ cos(φ) rtol = 1e-6
    end

    hc = Camera((0, 0, 0), (0, 1, 0), (0, 0, 1); projection = Hammer())
    behind = Polygon([(-0.5, -1, -0.5), (0.5, -1, -0.5), (0.5, -1, 0.5), (-0.5, -1, 0.5)], nothing)
    halves = prepare(hc, [behind])
    @test sort(unique(last.(halves))) == [-1, 1]
    for (item, side) in halves
        xs = [project(hc.projection, frame(hc, p), side)[1] for p in points(item)]
        @test all(x -> sign(x) == side, xs)
        @test maximum(abs, xs) ≈ 2√2 atol = 1e-3
    end
    front = Polygon([(-0.5, 1, -0.5), (0.5, 1, -0.5), (0.5, 1, 0.5)], nothing)
    @test all(==(0), last.(prepare(hc, [front])))

    pc = Camera((0, 0, 0), (0, 0, 1), (0, 1, 0); projection = Perspective(near = 0.1))
    triangle = Polygon([(0, 0, -1), (1, 0, 1), (0, 1, 1)], nothing)
    clipped = only(prepare(pc, [triangle]))
    @test all(p -> frame(pc, p)[3] >= 0.1 - 1e-12, points(first(clipped)))
end
# ~/~ end
