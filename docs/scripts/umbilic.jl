# ~/~ begin <<docs/src/examples.md#docs/scripts/umbilic.jl>>[init]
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
# ~/~ end
