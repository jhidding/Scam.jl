# ~/~ begin <<docs/src/index.md#src/Scam.jl>>[init]
module Scam

using Cairo
using Colors

export Item, Polygon, Segment, Marker, refine, parametric_triangles
export Region, HalfSpace, Ball, Outside, slab, box, shell, clip, cut
export Camera, Projection, Parallel, Perspective, Hammer, hammer
export Shading, stroke!, Fill, Stroke, FillStroke
export Canvas, draw!, finish!, render, outline!, graticule!, label!
export CellData, read_vtp

# ~/~ begin <<docs/src/geometry.md#geometry>>[init]
# ~/~ begin <<docs/src/geometry.md#vectors>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/geometry.md#items>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/geometry.md#polygon-properties>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/geometry.md#refine>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/geometry.md#parametric>>[init]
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
# ~/~ end
# ~/~ end
# ~/~ begin <<docs/src/clipping.md#clipping>>[init]
# ~/~ begin <<docs/src/clipping.md#regions>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/clipping.md#crossings>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/clipping.md#clip>>[init]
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
# ~/~ end
# ~/~ begin <<docs/src/clipping.md#shapes>>[init]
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
# ~/~ end
# ~/~ end
# ~/~ begin <<docs/src/cameras.md#cameras>>[init]
# ~/~ begin <<docs/src/cameras.md#camera>>[init]
"A projection from the camera frame to the image plane."
abstract type Projection end

"""
    Camera(position, target, up = (0, 0, 1); projection = Parallel())

A camera at `position`, looking at `target`, with `up` pointing up in the image.
"""
struct Camera{P<:Projection}
    position::Point
    right::Vec
    up::Vec
    forward::Vec
    projection::P
end

function Camera(position, target, up = (0, 0, 1); projection::Projection = Parallel())
    position = point(position)
    forward = unit3(point(target) .- position)
    right = cross3(forward, point(up))
    norm3(right) > 1e-12 || throw(ArgumentError("`up` is parallel to the line of sight"))
    right = unit3(right)
    return Camera(position, right, cross3(right, forward), forward, projection)
end

"Rotate a vector into the camera frame."
rotate(c::Camera, v) = (dot3(v, c.right), dot3(v, c.up), dot3(v, c.forward))

"Transform a point into the camera frame."
frame(c::Camera, p) = rotate(c, p .- c.position)
# ~/~ end
# ~/~ begin <<docs/src/cameras.md#projections>>[init]
"""
    Parallel()

Parallel projection along the line of sight.
"""
struct Parallel <: Projection end

"""
    Perspective(; near = 1e-3)

Perspective projection on an image plane at unit distance. Everything closer
to the camera than `near` is clipped away.
"""
struct Perspective <: Projection
    near::Float64
end

Perspective(; near = 1e-3) = Perspective(near)

project(::Parallel, x, side) = (x[1], x[2], x[3])
project(::Perspective, x, side) = (x[1] / x[3], x[2] / x[3], x[3])

"The direction in which the camera sees the point `p`."
viewdir(c::Camera{Parallel}, p) = c.forward
viewdir(c::Camera, p) = unit3(p .- c.position)
# ~/~ end
# ~/~ begin <<docs/src/cameras.md#hammer>>[init]
"""
    Hammer(; max_angle = deg2rad(1))

Hammer equal-area projection of the whole sky around the camera position.
Edges are subdivided so that each piece spans at most `max_angle`, so that
they are drawn as curves.
"""
struct Hammer <: Projection
    max_angle::Float64
end

Hammer(; max_angle = deg2rad(1)) = Hammer(max_angle)

"""
    hammer(λ, φ)

The Hammer projection of longitude `λ` and latitude `φ` (in radians).
"""
function hammer(λ, φ)
    s = sqrt(1 + cos(φ) * cos(λ / 2))
    return (2√2 * cos(φ) * sin(λ / 2) / s, √2 * sin(φ) / s)
end

function project(::Hammer, x, side)
    λ = atan(x[1], x[3])
    side < 0 && λ > π / 2 && (λ -= 2π)
    side > 0 && λ < -π / 2 && (λ += 2π)
    φ = atan(x[2], hypot(x[1], x[3]))
    return (hammer(λ, φ)..., norm3(x))
end
# ~/~ end
# ~/~ begin <<docs/src/cameras.md#prepare>>[init]
prepare(c::Camera{Parallel}, items) = [(item, 0) for item in items]

function prepare(c::Camera{Perspective}, items)
    near = HalfSpace(c.position .+ c.projection.near .* c.forward, c.forward)
    return [(item, 0) for item in clip(items, near)]
end

function prepare(c::Camera{Hammer}, items)
    seam = HalfSpace(c.position, c.right)
    o, θ = c.position, c.projection.max_angle
    pieces(a, b) = ceil(Int, angle3(a .- o, b .- o) / θ)
    out = Tuple{Item,Int}[]
    for item in items
        halves = all(p -> frame(c, p)[3] > 0, points(item)) ? ((item, 0),) :
                 zip(cut(item, seam), (1, -1))
        for (half, side) in halves
            half === nothing && continue
            for piece in subdivide(half, pieces)
                push!(out, (piece, side))
            end
        end
    end
    return out
end
# ~/~ end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#rendering>>[init]
# ~/~ begin <<docs/src/rendering.md#shading>>[init]
"""
    Shading

What a material gets to work with: the Cairo context `ctx`, with the outline of
the item as the current path, the `depth` of the item, its unit `normal` in the
camera frame and `facing`, the cosine of the angle between the normal and the
direction to the camera.
"""
struct Shading
    ctx::CairoContext
    depth::Float64
    normal::Vec
    facing::Float64
end

Shading(ctx::CairoContext) = Shading(ctx, 0.0, (0.0, 0.0, 0.0), 0.0)

set_colour(ctx, c::AbstractString) = set_colour(ctx, parse(Colorant, c))
function set_colour(ctx, c)
    c = RGBA(c)
    set_source_rgba(ctx, red(c), green(c), blue(c), alpha(c))
end

"""
    fill!(s::Shading, colour)

Fill the outline of the item with `colour`.
"""
function Base.fill!(s::Shading, colour)
    set_colour(s.ctx, colour)
    fill_preserve(s.ctx)
    return s
end

"""
    stroke!(s::Shading, colour, width; dash = nothing)

Stroke the outline of the item with `colour`, with a line `width` in device units.
`dash` is a vector of dash lengths, also in device units.
"""
function stroke!(s::Shading, colour, width; dash = nothing)
    ctx = s.ctx
    save(ctx)
    reset_transform(ctx)
    set_line_width(ctx, width)
    set_colour(ctx, colour)
    dash === nothing || set_dash(ctx, Float64.(dash))
    stroke_preserve(ctx)
    restore(ctx)
    return s
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#materials>>[init]
"""
    Fill(colour)

A material that fills the item.
"""
struct Fill{C}
    colour::C
end

(m::Fill)(s::Shading) = fill!(s, m.colour)

"""
    Stroke(colour, width = 1)

A material that strokes the outline of the item.
"""
struct Stroke{C}
    colour::C
    width::Float64
end

Stroke(colour, width::Real = 1.0) = Stroke(colour, Float64(width))
(m::Stroke)(s::Shading) = stroke!(s, m.colour, m.width)

"""
    FillStroke(fill, stroke, width = 1)

A material that fills the item and strokes its outline.
"""
struct FillStroke{C,D}
    fill::C
    stroke::D
    width::Float64
end

FillStroke(fill, stroke, width::Real = 1.0) = FillStroke(fill, stroke, Float64(width))
(m::FillStroke)(s::Shading) = stroke!(fill!(s, m.fill), m.stroke, m.width)
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#drawables>>[init]
struct Drawable
    path::Vector{NTuple{2,Float64}}
    closed::Bool
    radius::Float64
    key::Vector{Float64}
    depth::Float64
    normal::Vec
    facing::Float64
    material::Any
end

function drawable(c::Camera, p::Polygon, side)
    proj = [project(c.projection, frame(c, x), side) for x in p.points]
    n = normal(p.points)
    facing = -dot3(n, viewdir(c, centroid(p.points)))
    depths = sort!([d for (_, _, d) in proj]; rev = true)
    return Drawable([(u, v) for (u, v, _) in proj], true, 0.0, depths,
                    sum(depths) / length(depths), rotate(c, n), facing, p.material)
end

function drawable(c::Camera, s::Segment, side)
    proj = [project(c.projection, frame(c, x), side) for x in s.points]
    depths = sort!([d for (_, _, d) in proj]; rev = true)
    return Drawable([(u, v) for (u, v, _) in proj], false, 0.0, depths,
                    sum(depths) / 2, (0.0, 0.0, 0.0), 0.0, s.material)
end

function drawable(c::Camera, m::Marker, side)
    u, v, d = project(c.projection, frame(c, m.position), side)
    return Drawable([(u, v)], false, m.radius, [d], d, (0.0, 0.0, 0.0), 0.0, m.material)
end

"""
    drawables(items, camera)

Prepare, project and sort the items for drawing, from back to front.
"""
function drawables(items, camera::Camera)
    ds = Drawable[]
    for (item, side) in prepare(camera, items)
        d = drawable(camera, item, side)
        all(q -> all(isfinite, q), d.path) && push!(ds, d)
    end
    isempty(ds) && return ds
    lo, hi = extrema(d -> d.depth, ds)
    bias = 1e-6 * (hi - lo + 1)
    for d in ds
        d.closed || (d.key .-= bias)
    end
    return sort!(ds; by = d -> d.key, rev = true)
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#canvas>>[init]
"""
    Canvas(filename, width, height; limits, background = nothing)

A drawing surface of `width × height` (points for SVG and PDF, pixels for PNG),
showing the part `limits = (x₀, x₁, y₀, y₁)` of the image plane.
"""
struct Canvas
    filename::String
    surface::CairoSurface
    ctx::CairoContext
    limits::NTuple{4,Float64}
end

function Canvas(filename::AbstractString, width::Real, height::Real;
                limits = (-1, 1, -1, 1), background = nothing)
    ext = lowercase(splitext(filename)[2])
    surface = ext == ".svg" ? CairoSVGSurface(filename, width, height) :
              ext == ".pdf" ? CairoPDFSurface(filename, width, height) :
              ext == ".png" ? CairoARGBSurface(round(Int, width), round(Int, height)) :
              throw(ArgumentError("unknown file type `$ext`; use .svg, .pdf or .png"))
    ctx = CairoContext(surface)
    if background !== nothing
        set_colour(ctx, background)
        paint(ctx)
    end
    set_line_join(ctx, Cairo.CAIRO_LINE_JOIN_ROUND)
    set_line_cap(ctx, Cairo.CAIRO_LINE_CAP_ROUND)
    x₀, x₁, y₀, y₁ = limits
    s = min(width / (x₁ - x₀), height / (y₁ - y₀))
    translate(ctx, width / 2, height / 2)
    scale(ctx, s, -s)
    translate(ctx, -(x₀ + x₁) / 2, -(y₀ + y₁) / 2)
    return Canvas(String(filename), surface, ctx, Float64.(Tuple(limits)))
end

"""
    finish!(canvas)

Write the canvas to its file.
"""
function finish!(canvas::Canvas)
    endswith(lowercase(canvas.filename), ".png") && write_to_png(canvas.surface, canvas.filename)
    finish(canvas.surface)
    return canvas.filename
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#paint>>[init]
function paint!(canvas::Canvas, d::Drawable)
    ctx = canvas.ctx
    save(ctx)
    new_path(ctx)
    if d.radius > 0
        x, y = user_to_device!(ctx, collect(d.path[1]))
        reset_transform(ctx)
        arc(ctx, x, y, d.radius, 0, 2π)
        close_path(ctx)
    else
        move_to(ctx, d.path[1]...)
        for q in d.path[2:end]
            line_to(ctx, q...)
        end
        d.closed && close_path(ctx)
    end
    d.material(Shading(ctx, d.depth, d.normal, d.facing))
    new_path(ctx)
    restore(ctx)
end

"""
    draw!(canvas, items, camera)

Draw the items on the canvas, as seen by `camera`.
"""
function draw!(canvas::Canvas, items, camera::Camera)
    foreach(d -> paint!(canvas, d), drawables(items, camera))
    return canvas
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#render>>[init]
default_limits(::Camera{Hammer}, ds) = (-2√2, 2√2, -√2, √2) .* 1.02

function default_limits(::Camera, ds)
    isempty(ds) && return (-1.0, 1.0, -1.0, 1.0)
    x₀, x₁ = extrema(q[1] for d in ds for q in d.path)
    y₀, y₁ = extrema(q[2] for d in ds for q in d.path)
    m = 0.05 * max(x₁ - x₀, y₁ - y₀)
    return (x₀ - m, x₁ + m, y₀ - m, y₁ + m)
end

"""
    render(filename, items, camera; size = (600, 600), limits, background = nothing)

Draw the items as seen by `camera` to an SVG, PDF or PNG file.
"""
function render(filename::AbstractString, items, camera::Camera;
                size = (600, 600), limits = nothing, background = nothing)
    ds = drawables(items, camera)
    limits = something(limits, default_limits(camera, ds))
    canvas = Canvas(filename, size...; limits, background)
    foreach(d -> paint!(canvas, d), ds)
    return finish!(canvas)
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#map-decorations>>[init]
function trace!(ctx, pts)
    move_to(ctx, pts[1]...)
    for q in pts[2:end]
        line_to(ctx, q...)
    end
end

"""
    outline!(canvas, camera::Camera{Hammer}; colour = "black", width = 1)

Draw the outline of the Hammer map.
"""
function outline!(canvas::Canvas, ::Camera{Hammer}; colour = "black", width = 1.0)
    ctx = canvas.ctx
    new_path(ctx)
    trace!(ctx, [(2√2 * cos(t), √2 * sin(t)) for t in range(0, 2π, 361)])
    close_path(ctx)
    stroke!(Shading(ctx), colour, width)
    new_path(ctx)
    return canvas
end

"""
    graticule!(canvas, camera::Camera{Hammer}; longitudes, latitudes, colour, width)

Draw meridians at `longitudes` and parallels at `latitudes` (in degrees).
"""
function graticule!(canvas::Canvas, ::Camera{Hammer}; longitudes = -150:30:150,
                    latitudes = -60:30:60, colour = RGBA(0, 0, 0, 0.3), width = 0.5)
    ctx = canvas.ctx
    new_path(ctx)
    for λ in deg2rad.(longitudes)
        trace!(ctx, [hammer(λ, φ) for φ in range(-π / 2, π / 2, 181)])
    end
    for φ in deg2rad.(latitudes)
        trace!(ctx, [hammer(λ, φ) for λ in range(-π, π, 361)])
    end
    stroke!(Shading(ctx), colour, width)
    new_path(ctx)
    return canvas
end
# ~/~ end
# ~/~ begin <<docs/src/rendering.md#map-decorations>>[1]
"""
    label!(canvas, position, text; size = 12, colour = "black", align = (:centre, :baseline), font = "sans-serif")

Draw `text` at `position` (in image coordinates).
"""
function label!(canvas::Canvas, position, text::AbstractString; size = 12, colour = "black",
                align = (:centre, :baseline), font = "sans-serif")
    ctx = canvas.ctx
    save(ctx)
    x, y = user_to_device!(ctx, Float64[position[1], position[2]])
    reset_transform(ctx)
    select_font_face(ctx, font, Cairo.FONT_SLANT_NORMAL, Cairo.FONT_WEIGHT_NORMAL)
    set_font_size(ctx, size)
    ext = text_extents(ctx, text)   # x_bearing, y_bearing, width, height, x_advance, y_advance
    dx = align[1] == :left ? 0.0 : align[1] == :right ? -ext[5] : -ext[5] / 2
    dy = align[2] == :top ? -ext[2] : align[2] == :middle ? -ext[2] - ext[4] / 2 : 0.0
    move_to(ctx, x + dx, y + dy)
    set_colour(ctx, colour)
    show_text(ctx, text)
    new_path(ctx)
    restore(ctx)
    return canvas
end
# ~/~ end
# ~/~ end
# ~/~ begin <<docs/src/vtk.md#vtk>>[init]
"""
    CellData

The attributes of one cell of a VTK file, as properties: `c.name` gives the
value of the cell data array `name` for this cell, a number or, for an array
with several components, a tuple. Used by [`read_vtp`](@ref).
"""
struct CellData
    arrays::Dict{Symbol,Array}
    index::Int
end

value(a::AbstractVector, i) = a[i]
value(a::AbstractMatrix, i) = Tuple(view(a, :, i))

Base.getproperty(c::CellData, name::Symbol) =
    value(getfield(c, :arrays)[name], getfield(c, :index))
Base.propertynames(c::CellData) = collect(keys(getfield(c, :arrays)))
Base.hasproperty(c::CellData, name::Symbol) = haskey(getfield(c, :arrays), name)

"""
    read_vtp(filename; polygon, segment, marker)

Read a VTK PolyData file and return its cells as a vector of items. For each
cell, the function for its kind is called with the cell's [`CellData`](@ref):

- `polygon(c)` returns the material for a polygon,
- `segment(c)` the material for the segments of a polyline,
- `marker(c)` a tuple `(radius, material)` for a vertex.

Each function can return `nothing` to skip the cell. By default polygons are
filled in light grey with a black outline, lines are black, and vertices are
small black dots. Triangle strips are not supported.

This needs ReadVTK.jl: run `using ReadVTK` first.
"""
function read_vtp end
# ~/~ end

end
# ~/~ end
