# ~/~ begin <<docs/src/examples.md#docs/scripts/torus_cut.jl>>[init]
using Scam
using Colors

function material(s::Shading)
    shade = abs(s.facing)
    colour = s.facing > 0 ? HSV(210, 0.6, 0.35 + 0.6 * shade) : HSV(30, 0.8, 0.3 + 0.6 * shade)
    fill!(s, colour)
    stroke!(s, RGBA(0, 0, 0, 0.4), 0.3)
end

torus(R, r) = (u, v) -> ((R + r * cos(v)) * cos(u), (R + r * cos(v)) * sin(u), r * sin(v))
triangles = parametric_triangles(torus(2, 0.8), range(0, 2π, 73)[1:end-1],
                                 range(0, 2π, 37)[1:end-1], material; periodic = (true, true))
scene = clip(triangles, HalfSpace((0, -0.5, 0), (0.3, 1, -0.4)))

camera = Camera((2, -7, 4), (0, 0, -0.3), (0, 0, 1); projection = Perspective())
mkpath("docs/src/fig")
render("docs/src/fig/torus_cut.svg", scene, camera; size = (600, 450))
# ~/~ end
