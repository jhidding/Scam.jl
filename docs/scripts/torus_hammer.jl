# ~/~ begin <<docs/src/examples.md#docs/scripts/torus_hammer.jl>>[init]
using Scam
using Colors
using Random

mix(a::HSVA, b::HSVA, x) = HSVA(a.h + x * (b.h - a.h), a.s + x * (b.s - a.s),
                                a.v + x * (b.v - a.v), a.alpha + x * (b.alpha - a.alpha))

function material(s::Shading)
    fill!(s, mix(HSVA(0, 0.8, 0.8, 0.8), HSVA(72, 0.7, 0.5, 0.3), abs(s.facing)))
    stroke!(s, "black", 0.3)
end

torus(R, r) = (u, v) -> ((R + r * cos(v)) * cos(u), (R + r * cos(v)) * sin(u), r * sin(v))
triangles = parametric_triangles(torus(1, 0.5), range(0, 2π, 41)[1:end-1],
                                 range(0, 2π, 21)[1:end-1], material; periodic = (true, true))

rng = Xoshiro(1)
stars = map(1:600) do _
    v = randn(rng, 3)
    Marker(Tuple(5 .* v ./ sqrt(sum(abs2, v))), 0.5 + 1.5 * rand(rng)^3, Fill("black"))
end

camera = Camera((0, 0, 0), (0, 1, 0), (1, 0, 1); projection = Hammer(max_angle = deg2rad(2)))
mkpath("docs/src/fig")
canvas = Canvas("docs/src/fig/torus_hammer.svg", 640, 330; limits = (-2√2, 2√2, -√2, √2) .* 1.03)
graticule!(canvas, camera)
draw!(canvas, [stars; triangles], camera)
outline!(canvas, camera)
finish!(canvas)
# ~/~ end
