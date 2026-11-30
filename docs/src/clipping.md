Clipping
========

To show the inside of a three-dimensional structure, we have to cut parts of it away: a slab, a box, or a spherical shell around an observer. In Scam we clip the items of a scene by *regions*. A region is defined by a *level function* ``\ell(\mathbf{x})``, which is non-negative inside the region and negative outside. We have three kinds of regions:

- a `HalfSpace`, with ``\ell(\mathbf{x}) = (\mathbf{x} - \mathbf{o}) \cdot \hat{\mathbf{n}}``: the side of a plane through ``\mathbf{o}`` that the normal ``\hat{\mathbf{n}}`` points into;
- a `Ball`, with ``\ell(\mathbf{x}) = r - |\mathbf{x} - \mathbf{c}|``;
- the complement of a region, `Outside(region)`, with ``\ell \to -\ell``.

Intersections of regions are given as a list (or tuple) of regions: the item is clipped by each in turn. With these we can build slabs, boxes and shells.

```julia
#| id: clipping
<<regions>>
<<crossings>>
<<clip>>
<<shapes>>
```

```julia
#| id: regions
"A region of space to clip items by, defined by a level function that is non-negative inside."
abstract type Region end

"""
    HalfSpace(origin, normal)

The half-space on the side of the plane through `origin` that `normal` points into.
"""
struct HalfSpace <: Region
    origin::Point
    normal::Vec
    HalfSpace(origin, normal) = new(point(origin), unit3(point(normal)))
end

"""
    Ball(centre, radius)

The (closed) ball of `radius` around `centre`.
"""
struct Ball <: Region
    centre::Point
    radius::Float64
    Ball(centre, radius) = new(point(centre), Float64(radius))
end

"""
    Outside(region)

The complement of `region`.
"""
struct Outside{R<:Region} <: Region
    region::R
end

level(h::HalfSpace, p) = dot3(p .- h.origin, h.normal)
level(b::Ball, p) = b.radius - norm3(p .- b.centre)
level(o::Outside, p) = -level(o.region, p)

inside(r::Region, p) = level(r, p) >= 0
```

Crossings
---------

When an edge goes from inside to outside a region, or the other way around, we need the point where it crosses the boundary. For a plane, the level function is linear along the edge, so we can interpolate it. For a sphere, we solve ``|\mathbf{p} + t(\mathbf{q} - \mathbf{p}) - \mathbf{c}|^2 = r^2`` for ``t``. Writing ``\mathbf{d} = \mathbf{q} - \mathbf{p}`` and ``\mathbf{m} = \mathbf{p} - \mathbf{c}``, this is

```math
|\mathbf{d}|^2 t^2 + 2(\mathbf{d}\cdot\mathbf{m})\,t + |\mathbf{m}|^2 - r^2 = 0.
```

If ``\mathbf{p}`` is inside the ball, the edge leaves the ball at the larger root; if it is outside, the edge enters at the smaller root. A point exactly on the sphere counts as inside both the ball and its complement, and is its own crossing. We decide between these cases with the same level function that decides what is inside, so that rounding can't make the two disagree.

The complement of a region has the same boundary, so the crossing is the same. This is important: when we cut a polygon in two, each half is computed separately, by clipping to the region and to its complement. Because both halves compute the crossing from the same edge, in the same direction, with the same arithmetic, they get exactly the same new vertex, and no hairline gap appears between them.

Clipping only adds points on the edges of a polygon, so where a sphere cuts through a polygon, the new boundary is the straight chord between the two crossings, not the circular arc. Also, an edge with both ends outside a ball can still pass through it, and we don't detect that. Neither matters when the polygons in a scene are small compared to the radius of the ball, as the original scam assumed. If they are not, triangulate them first.

```julia
#| id: crossings
"The point where the edge from `p` to `q` crosses the boundary of a region."
function crossing(h::HalfSpace, p, q)
    a, b = level(h, p), level(h, q)
    return lerp(p, q, a / (a - b))
end

function crossing(b::Ball, p, q)
    ℓ = level(b, p)
    ℓ == 0 && return p
    d, m = q .- p, p .- b.centre
    A, B, C = dot3(d, d), dot3(d, m), dot3(m, m) - b.radius^2
    D = sqrt(max(B^2 - A * C, 0.0))
    t = ℓ > 0 ? (-B + D) / A : (-B - D) / A
    return lerp(p, q, clamp(t, 0.0, 1.0))
end

crossing(o::Outside, p, q) = crossing(o.region, p, q)
```

Clipping items
--------------

Polygons are clipped with the Sutherland–Hodgman algorithm. We walk along the edges, and keep the vertices that are inside the region. Whenever an edge crosses the boundary, we add the crossing. For a convex region and a convex polygon, the result is again a convex polygon. A non-convex polygon can come out with zero-width bridges along the boundary, which don't show when the polygon is drawn. This is the same algorithm as `cut-polygon` in the original scam.

A polygon that is entirely inside is returned as it is. A segment is shortened to the part inside the region. A marker is kept if it is inside. `clip` returns `nothing` if nothing is left. `cut` gives both the part inside and the part outside.

```julia
#| id: clip
function clip_points(region::Region, pts)
    out = Point[]
    n = length(pts)
    for i in 1:n
        p, q = pts[i], pts[mod1(i + 1, n)]
        ip, iq = inside(region, p), inside(region, q)
        ip && push!(out, p)
        ip != iq && push!(out, crossing(region, p, q))
    end
    return out
end

"""
    clip(item, region)
    clip(item, regions)
    clip(items, regions)

Clip an item (or a list of items) to the inside of a region, or of the
intersection of a list of regions. A single item gives `nothing` if nothing is
left; a list of items gives the list of what is left.
"""
function clip(p::Polygon, region::Region)
    all(q -> inside(region, q), p.points) && return p
    pts = clip_points(region, p.points)
    return length(pts) >= 3 ? Polygon(pts, p.material) : nothing
end

function clip(s::Segment, region::Region)
    a, b = s.points
    ia, ib = inside(region, a), inside(region, b)
    ia && ib && return s
    ia && return Segment(a, crossing(region, a, b), s.material)
    ib && return Segment(crossing(region, a, b), b, s.material)
    return nothing
end

clip(m::Marker, region::Region) = inside(region, m.position) ? m : nothing

function clip(item::Item, regions::Union{Tuple,AbstractVector})
    for region in regions
        item = clip(item, region)
        item === nothing && return nothing
    end
    return item
end

function clip(items::AbstractVector, regions)
    out = Item[]
    for item in items
        c = clip(item, regions)
        c === nothing || push!(out, c)
    end
    return out
end

"""
    cut(item, region)

Cut an item in two: the parts inside and outside `region` (either can be `nothing`).
"""
cut(item::Item, region::Region) = (clip(item, region), clip(item, Outside(region)))
```

Shapes
------

Some common intersections of regions:

```julia
#| id: shapes
"""
    slab(origin, normal, thickness)

The slab of `thickness` around the plane through `origin` with `normal`.
"""
function slab(origin, normal, thickness)
    n = unit3(point(normal))
    h = (thickness / 2) .* n
    return (HalfSpace(point(origin) .- h, n), HalfSpace(point(origin) .+ h, .-n))
end

"""
    box(lower, upper)

The axis-aligned box between the corners `lower` and `upper`.
"""
function box(lower, upper)
    e(k) = ntuple(i -> Float64(i == k), 3)
    return (ntuple(k -> HalfSpace(lower, e(k)), 3)...,
            ntuple(k -> HalfSpace(upper, .-e(k)), 3)...)
end

"""
    shell(centre, inner, outer)

The spherical shell between the radii `inner` and `outer` around `centre`.
"""
shell(centre, inner, outer) = (Outside(Ball(centre, inner)), Ball(centre, outer))
```

Tests
-----

Cutting a polygon in two should conserve its area, and both halves should be on the right side. Clipping to a ball should leave only points inside the ball.

```julia
#| file: test/clipping.jl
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
```
