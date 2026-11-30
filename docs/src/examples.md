Examples
========

Exploding cube
--------------

This is the tutorial from the original scam README. A cube is split into five tetrahedra, which fly apart. Each tetrahedron is a list of four triangles.

The material is the result of a lot of tweaking. The colour runs from deep blue to a transparent green as the face turns towards the viewer, and is desaturated for faces that point up. The outline is drawn twice, a wide white line under a thin black one, which gives the faces a hand-drawn look where they overlap.

```julia
#| file: docs/scripts/exploding_cube.jl
#| classes: [task]
#| creates: [docs/src/fig/exploding_cube.svg]
#| requires: [src/Scam.jl]
#| collect: figures
#| description: Draw the exploding cube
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
```

![An exploding cube, the first example of the original scam.](fig/exploding_cube.svg)

A torus, cut open
-----------------

A torus, triangulated as a parametric surface, seen in perspective. We cut away the part in front of a plane, so that we can look inside. The triangles all go around in the same direction, so their normals all point out of the torus; on the inside we see their back sides, where `facing` is negative. The material uses this to colour the inside differently.

```julia
#| file: docs/scripts/torus_cut.jl
#| classes: [task]
#| creates: [docs/src/fig/torus_cut.svg]
#| requires: [src/Scam.jl]
#| collect: figures
#| description: Draw a torus, cut open by a plane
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
```

![A torus seen in perspective, with the part in front of a plane cut away.](fig/torus_cut.svg)

A map of the sky inside a torus
-------------------------------

Now we put the observer inside the hole of the torus and draw the whole sky in the Hammer projection, as in the `hammer-test` of the original scam. The torus becomes a band across the sky; the part behind the observer is cut by the seam and appears on both edges of the map. Behind the torus we place a shell of random stars, drawn as markers. They are farther away than the torus, so they are drawn first, and the torus hides them.

```julia
#| file: docs/scripts/torus_hammer.jl
#| classes: [task]
#| creates: [docs/src/fig/torus_hammer.svg]
#| requires: [src/Scam.jl]
#| collect: figures
#| description: Draw a Hammer map of the sky inside a torus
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
```

![The sky inside a torus, in the Hammer projection.](fig/torus_hammer.svg)

Zeeman's umbilic bracelet
-------------------------

Zeeman's umbilic bracelet is the surface swept out by a curved triangle, the cross-section of the elliptic and hyperbolic umbilic catastrophes, that turns by a third of a turn as it goes once around a circle. Because the triangle has threefold symmetry, the surface closes on itself after one round, but each side of the triangle has moved on to the next.

This is the `umbilic-test` of the original scam. Going around the main circle of radius ``r_1`` with ``u \in [0, 1]``, the cross-section lies in the plane spanned by the radial direction ``\hat{\mathbf{e}}(u)`` and ``\hat{\mathbf{z}}``. In that plane, written as a complex number, the cross-section is

```math
\frac{r_2}{12}\, e^{2\pi i u/3} \left(9\, e^{2\pi i v} + 4\, e^{-4\pi i v}\right), \qquad v \in [0, 1],
```

a circle with a smaller epicycle turning twice as fast the other way. With a ratio of ``2`` between the radii, this would be a deltoid, with three cusps; scam's ratio of ``9/4`` rounds the cusps off. The factor ``e^{2\pi i u/3}`` turns the triangle by a third of a turn on the way round.

As the scam source already remarked, the mesh can't be closed simply by making it periodic in ``u``: the grid line at ``u = 1`` is the one at ``u = 0``, but shifted by a third in ``v``. Like scam, we use an open grid that includes both ends, so the points along the seams coincide and the seams don't show.

The material colours each triangle by the ``z`` component of its normal in the camera frame, from deep violet for faces seen edge-on through red to a transparent yellow for faces seen head-on, by interpolating in HSV.

```julia
#| file: docs/scripts/umbilic.jl
#| classes: [task]
#| creates: [docs/src/fig/umbilic.svg]
#| requires: [src/Scam.jl]
#| collect: figures
#| description: Draw Zeeman's umbilic bracelet
using Scam
using Colors

function bracelet(r₁, r₂)
    return function (u, v)
        e = (cos(2π * u), sin(2π * u), 0.0)       # radial direction
        w = cis(2π * u / 3) * (9cis(2π * v) + 4cis(-4π * v)) * r₂ / 12
        return r₁ .* e .+ real(w) .* e .+ imag(w) .* (0.0, 0.0, 1.0)
    end
end

mix(a::HSVA, b::HSVA, x) = HSVA(mod(a.h + x * (b.h - a.h), 360), a.s + x * (b.s - a.s),
                                a.v + x * (b.v - a.v), a.alpha + x * (b.alpha - a.alpha))

function material(s::Shading)
    fill!(s, mix(HSVA(-144, 1.0, 0.3, 1.0), HSVA(72, 0.8, 1.0, 0.3), abs(s.normal[3])))
    stroke!(s, RGBA(0, 0, 0, 0.4), 0.5)
end

triangles = parametric_triangles(bracelet(1, 0.4), range(0, 1, 41), range(0, 1, 37), material)
camera = Camera((1.8, 0.3, 1.0), (0, 0, 0), (0, 1, 1))
mkpath("docs/src/fig")
render("docs/src/fig/umbilic.svg", triangles, camera; size = (500, 500))
```

![Zeeman's umbilic bracelet.](fig/umbilic.svg)
