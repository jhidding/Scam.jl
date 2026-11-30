# ~/~ begin <<docs/src/rendering.md#test/rendering.jl>>[init]
using Scam
using Scam: drawables
using Colors

@testset "rendering" begin
    square(z) = Polygon([(0, 0, z), (1, 0, z), (1, 1, z), (0, 1, z)], Fill("grey"))
    camera = Camera((0.5, 0.5, 5), (0.5, 0.5, 0), (0, 1, 0); projection = Perspective())
    ds = drawables([square(1), square(0)], camera)
    @test [d.depth for d in ds] ≈ [5, 4]
    @test all(d -> d.facing ≈ 1, ds)    # seen face-on, from the side of the normal

    edge = Segment((0, 0, 0), (1, 0, 0), Stroke("black"))
    ds = drawables([edge, square(0)], camera)
    @test ds[1].closed && !ds[2].closed

    torus = parametric_triangles((u, v) -> ((2 + cos(v)) * cos(u), (2 + cos(v)) * sin(u), sin(v)),
                                 range(0, 2π, 25)[1:end-1], range(0, 2π, 13)[1:end-1],
                                 FillStroke(RGBA(0.2, 0.4, 0.8, 0.8), "black", 0.5);
                                 periodic = (true, true))
    scene = [torus; Marker((0, 0, 0), 3, Fill("crimson"))]
    mktempdir() do dir
        for ext in ("svg", "pdf", "png")
            file = joinpath(dir, "torus.$ext")
            @test render(file, scene, Camera((6, 4, 3), (0, 0, 0))) == file
            @test filesize(file) > 1000
        end
        hc = Camera((0, 0, 0), (0, 1, 0); projection = Hammer())
        canvas = Canvas(joinpath(dir, "map.svg"), 600, 300; limits = (-2√2, 2√2, -√2, √2))
        draw!(canvas, scene, hc)
        graticule!(canvas, hc)
        outline!(canvas, hc)
        label!(canvas, (0, -√2), "the sky inside a torus"; align = (:centre, :top))
        @test filesize(finish!(canvas)) > 1000
    end
end
# ~/~ end
