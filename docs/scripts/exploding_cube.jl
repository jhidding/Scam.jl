# ~/~ begin <<docs/src/examples.md#docs/scripts/exploding_cube.jl>>[init]
using Scam
using Colors

corners = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0),
           (0, 0, 1), (1, 0, 1), (0, 1, 1), (1, 1, 1)]
tetrahedra = [[(0, 2, 1), (0, 1, 4), (0, 2, 4), (1, 4, 2)],
              [(3, 1, 2), (3, 2, 7), (3, 7, 1), (1, 7, 2)],
              [(5, 7, 4), (5, 4, 1), (5, 1, 7), (1, 4, 7)],
              [(6, 4, 7), (6, 7, 2), (6, 2, 4), (2, 4, 7)],
              [(2, 4, 1), (2, 7, 1), (7, 4, 1), (7, 4, 2)]]
offsets = [(-1, -1, -1), (1, 1, -1), (1, -1, 1), (-1, 1, 1), (0, 0, 0)]

mix(a::HSVA, b::HSVA, x) = HSVA(a.h + x * (b.h - a.h), a.s + x * (b.s - a.s),
                                a.v + x * (b.v - a.v), a.alpha + x * (b.alpha - a.alpha))
desaturate(c::HSVA, x) = HSVA(c.h, max(c.s - x, 0.0), c.v, c.alpha)

function material(s::Shading)
    colour = mix(HSVA(216, 1.0, 0.4, 1.0), HSVA(120, 1.0, 0.7, 0.3), abs(s.normal[3]))
    fill!(s, desaturate(colour, 0.3 + 0.3 * s.normal[2]))
    stroke!(s, "white", 4.0)
    stroke!(s, "black", 1.5)
end

scene = [Polygon([corners[i+1] .+ 0.2 .* offset for i in face], material)
         for (faces, offset) in zip(tetrahedra, offsets) for face in faces]
camera = Camera((1.0, 3.5, 1.5), (0.5, 0.5, 0.5), (0, 0, 1))

mkpath("docs/src/fig")
render("docs/src/fig/exploding_cube.svg", scene, camera; size = (500, 500))
# ~/~ end
