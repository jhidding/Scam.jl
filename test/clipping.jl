# ~/~ begin <<docs/src/clipping.md#test/clipping.jl>>[init]
using Scam
using Scam: area, inside, points

@testset "clipping" begin
    square = Polygon([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], nothing)

    plane = HalfSpace((0.3, 0, 0), (1, 0.5, 0))
    a, b = cut(square, plane)
    @test area(a.points) + area(b.points) ≈ 1
    @test all(p -> inside(plane, p), a.points)
    @test all(p -> !inside(plane, p) || abs(Scam.level(plane, p)) < 1e-12, b.points)
    # shared vertices on the cut are identical
    @test length(intersect(Set(a.points), Set(b.points))) == 2

    @test clip(square, HalfSpace((2, 0, 0), (1, 0, 0))) === nothing
    @test clip(square, HalfSpace((-1, 0, 0), (1, 0, 0))) === square

    ball = Ball((0, 0, 0), 0.8)
    grid = range(0, 1, 41)
    tiles = parametric_triangles((u, v) -> (u, v, 0), grid, grid, nothing)
    inner, outer = clip(tiles, ball), clip(tiles, Outside(ball))
    @test all(t -> all(p -> sqrt(sum(abs2, p)) <= 0.8 + 1e-12, t.points), inner)
    @test sum(t -> area(t.points), inner) ≈ π * 0.8^2 / 4 rtol = 1e-3
    @test sum(t -> area(t.points), inner) + sum(t -> area(t.points), outer) ≈ 1

    s = clip(Segment((-1, 0.5, 0), (2, 0.5, 0), nothing), box((0, 0, -1), (1, 1, 1)))
    @test collect(s.points[1]) ≈ [0, 0.5, 0] && collect(s.points[2]) ≈ [1, 0.5, 0]
    @test clip(Segment((0, 0, 0), (1, 0, 0), nothing), slab((0, 1, 0), (0, 1, 0), 0.5)) === nothing

    markers = [Marker((x, 0, 0), 1, nothing) for x in 0:0.25:2]
    @test length(clip(markers, shell((0, 0, 0), 0.5, 1.5))) == 5
end
# ~/~ end
