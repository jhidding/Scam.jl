Geometry
========

```julia
#| id: geometry
<<vectors>>
<<items>>
<<polygon-properties>>
<<refine>>
<<parametric>>
```

Vectors
-------

Points and vectors are both represented as `NTuple{3,Float64}`. The original scam had separate types for points and vectors, and for *vertices*: points with an identity, so that the intersection of a shared edge with a plane is computed only once and the two polygons on either side get the same new vertex. In floating point, the intersection of an edge with a plane is a deterministic function of the two end points, so as long as we always compute it from the same edge in the same direction, we get the same point. Clipping takes care of that (see [Clipping](@ref)), so we don't need vertex identities.

We define the few vector operations we need ourselves, rather than taking them from `LinearAlgebra`, which works on arrays and not on tuples. They are not exported.

```julia
#| id: vectors
const Point = NTuple{3,Float64}
const Vec = NTuple{3,Float64}

"Convert anything with three components to a `Point`."
point(p) = (Float64(p[1]), Float64(p[2]), Float64(p[3]))

dot3(a, b) = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
cross3(a, b) = (a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1])
norm3(a) = sqrt(dot3(a, a))
unit3(a) = a ./ norm3(a)
lerp(p, q, t) = p .+ t .* (q .- p)

"The angle between the vectors `a` and `b`."
angle3(a, b) = atan(norm3(cross3(a, b)), dot3(a, b))
```

Items
-----

A scene is a list of items: polygons, line segments and markers. Each item carries a *material*, a function that is called when the item is drawn and that decides how it looks. Materials are described in [Rendering](@ref); for now it is enough to know that a material can be any function, and that it is kept with the item through clipping and projection.

```julia
#| id: items
"A drawable object: a `Polygon`, `Segment` or `Marker`."
abstract type Item end

"""
    Polygon(points, material)

A flat polygon with vertices `points` (in order) and a `material`.
"""
struct Polygon{M} <: Item
    points::Vector{Point}
    material::M
end

Polygon(points, material) = Polygon(Point[point(p) for p in points], material)

"""
    Segment(a, b, material)

A line segment from `a` to `b`.
"""
struct Segment{M} <: Item
    points::NTuple{2,Point}
    material::M
end

Segment(a, b, material) = Segment((point(a), point(b)), material)

"""
    Marker(position, radius, material)

A disc of `radius` (in device units, points for SVG and PDF) at `position`.
Markers keep the same size regardless of their depth.
"""
struct Marker{M} <: Item
    position::Point
    radius::Float64
    material::M
end

Marker(position, radius, material) = Marker(point(position), Float64(radius), material)

points(p::Polygon) = p.points
points(s::Segment) = s.points
points(m::Marker) = (m.position,)
```

The renderer needs a normal and a centre for each polygon. The normal is used by materials for shading. We compute it with Newell's method, which sums the contributions of all edges and is robust for any planar polygon, also when some of its vertices are (nearly) collinear, which happens a lot after clipping. The normal points to the side from which the vertices go around counter-clockwise.

```julia
#| id: polygon-properties
"The unit normal of the polygon with vertices `points`, by Newell's method."
function normal(points)
    n = (0.0, 0.0, 0.0)
    for (i, p) in enumerate(points)
        q = points[mod1(i + 1, length(points))]
        n = n .+ ((p[2] - q[2]) * (p[3] + q[3]),
                  (p[3] - q[3]) * (p[1] + q[1]),
                  (p[1] - q[1]) * (p[2] + q[2]))
    end
    ℓ = norm3(n)
    return ℓ > 0 ? n ./ ℓ : n
end

"The area of the planar polygon with vertices `points`."
function area(points)
    n = normal(points)
    a = (0.0, 0.0, 0.0)
    for (i, p) in enumerate(points)
        a = a .+ cross3(p, points[mod1(i + 1, length(points))])
    end
    return abs(dot3(a, n)) / 2
end

centroid(points) = reduce(.+, points) ./ length(points)
```

Refinement
----------

Straight lines in space are not always straight in the image: in a map projection they become curves. To draw them, we subdivide the edges of polygons and segments into short pieces. Inserting points on the edges keeps a polygon flat. A segment is split into several segments, so subdivision returns a list of items.

```julia
#| id: refine
# Subdivide the edges of an item into `pieces(a, b)` parts each; returns a list.
function subdivide(p::Polygon, pieces)
    pts = Point[]
    for (i, a) in enumerate(p.points)
        b = p.points[mod1(i + 1, length(p.points))]
        n = max(1, pieces(a, b))
        for k in 0:n-1
            push!(pts, lerp(a, b, k / n))
        end
    end
    return [Polygon(pts, p.material)]
end

function subdivide(s::Segment, pieces)
    a, b = s.points
    n = max(1, pieces(a, b))
    return [Segment(lerp(a, b, (k - 1) / n), lerp(a, b, k / n), s.material) for k in 1:n]
end

subdivide(m::Marker, pieces) = [m]

function subdivide(items::AbstractVector, pieces)
    out = Item[]
    for item in items
        append!(out, subdivide(item, pieces))
    end
    return out
end

"""
    refine(items, maxlength)

Subdivide the edges of polygons and segments so that no edge is longer than
`maxlength`.
"""
refine(items, maxlength::Real) = subdivide(items, (a, b) -> ceil(Int, norm3(b .- a) / maxlength))
```

Parametric surfaces
-------------------

For examples and tests it is useful to triangulate a parametric surface ``\mathbf{f}(u, v)``. Each cell of the parameter grid is split into two triangles. If the surface is periodic in a parameter, the last grid line is connected to the first; the grid should then not repeat the first value at the end.

```julia
#| id: parametric
"""
    parametric_triangles(f, us, vs, material; periodic = (false, false))

Triangulate the surface `f(u, v)` on the grid `us × vs`.
"""
function parametric_triangles(f, us, vs, material; periodic = (false, false))
    P = [point(f(u, v)) for u in us, v in vs]
    nu, nv = size(P)
    tris = Polygon{typeof(material)}[]
    for i in (periodic[1] ? (1:nu) : (1:nu-1)), j in (periodic[2] ? (1:nv) : (1:nv-1))
        i₂, j₂ = mod1(i + 1, nu), mod1(j + 1, nv)
        a, b, c, d = P[i, j], P[i₂, j], P[i₂, j₂], P[i, j₂]
        push!(tris, Polygon([a, b, c], material), Polygon([a, c, d], material))
    end
    return tris
end
```

Tests
-----

```julia
#| file: test/geometry.jl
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
```
