# ~/~ begin <<docs/src/geometry.md#test/geometry.jl>>[init]
using Scam
using Scam: normal, area, points

@testset "geometry" begin
    square = Polygon([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], nothing)
    @test normal(square.points) == (0.0, 0.0, 1.0)
    @test normal(reverse(square.points)) == (0.0, 0.0, -1.0)
    @test area(square.points) ≈ 1

    fine = only(refine([square], 0.3))
    @test length(fine.points) == 16
    @test area(fine.points) ≈ 1
    @test all(zip(fine.points, circshift(fine.points, -1))) do (p, q)
        sqrt(sum(abs2, q .- p)) <= 0.3
    end
    @test length(refine([Segment((0, 0, 0), (1, 0, 0), nothing)], 0.3)) == 4

    torus = parametric_triangles((u, v) -> ((2 + cos(v)) * cos(u), (2 + cos(v)) * sin(u), sin(v)),
                                 range(0, 2π, 25)[1:end-1], range(0, 2π, 13)[1:end-1], nothing;
                                 periodic = (true, true))
    @test length(torus) == 2 * 24 * 12
    @test sum(t -> area(t.points), torus) ≈ 4π^2 * 2 rtol = 0.05
end
# ~/~ end
