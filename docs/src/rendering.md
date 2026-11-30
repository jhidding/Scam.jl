Rendering
=========

```julia
#| id: rendering
<<shading>>
<<materials>>
<<drawables>>
<<canvas>>
<<paint>>
<<render>>
<<map-decorations>>
```

Materials
---------

A *material* decides how an item is drawn. When the renderer gets to an item, it traces the item's outline as a path in Cairo, and calls the material with a `Shading`. This holds the Cairo context and some information about the item that the material can use: its depth, its normal in the camera frame, and how much it faces the camera. The material can then fill and stroke the path, as often and in as many colours as it likes, for instance a thick white line under a thin black one. This is the same design as the original scam, where a material was a function of the depth, the normal and a few Cairo operations.

`facing` is the cosine of the angle between the normal of a polygon and the direction to the camera. It is positive when the polygon is seen from the side its normal points to, and negative from the other side. Shading by `abs(facing)` gives the impression of light coming from the camera. For segments and markers, the normal is zero.

Colours can be anything that Colors.jl understands: a `Colorant`, or a string such as `"crimson"` or `"#ffcc00"`. Line widths are in device units (points for SVG and PDF, pixels for PNG), so that they don't depend on the scale of the scene.

```julia
#| id: shading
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
```

Stroking in device units takes a small trick. Cairo stores the path in device coordinates as it is traced, but interprets the line width in the user coordinates that are current when the path is stroked. So we reset the transformation just before stroking, and restore it afterwards.

For simple cases there are three ready-made materials. Any function of a `Shading` works as a material too.

```julia
#| id: materials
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
```

Projecting and sorting
----------------------

Each prepared item is projected to a `Drawable`: its outline in image coordinates, the information for its `Shading`, and a sort key.

Sorting the items from back to front is the heart of the painter's algorithm. Like the original scam, we sort on the list of the depths of all vertices, from far to near, compared lexicographically: the item with the farthest vertex is drawn first, and if two items share their farthest vertex, the next vertex decides, and so on. This works well for the faces of a polyhedral complex like the cosmic web, where polygons only meet at shared edges and vertices. It is not exact: three polygons can overlap each other in a cycle, and then no order is right. Splitting the polygons with a BSP tree would solve that, and is left for the future.

A segment or marker that lies on a polygon should be drawn on top of it, even though it is at the same depth. We therefore move segments and markers slightly forward in the sort, by a small fraction of the total depth range.

```julia
#| id: drawables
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
```

The canvas
----------

A `Canvas` wraps a Cairo surface and context. The file type follows from the extension of the file name: `.svg`, `.pdf` or `.png`. The `limits` ``(x_0, x_1, y_0, y_1)`` of the image plane are mapped to the canvas with the same scale on both axes, centred, and with ``y`` pointing up. This transformation stays on the context, so custom drawing with Cairo on `canvas.ctx` can use image coordinates directly (but text will come out upside down; reset the transformation for that).

```julia
#| id: canvas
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
```

Drawing
-------

To paint a drawable we trace its outline and hand it to the material. A marker is a circle of fixed size in device units, so we find its centre in device coordinates and trace the circle there.

```julia
#| id: paint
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
```

`render` does everything at once. If no limits are given, they are chosen to fit the drawing (or the whole sky for a map projection), with a small margin.

```julia
#| id: render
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
```

Map decorations and labels
--------------------------

A sky map needs an outline and, usually, a grid of meridians and parallels. These are drawn directly in image coordinates.

```julia
#| id: map-decorations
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
```

Text needs the same trick as line widths: since the canvas flips the ``y`` axis, text drawn in image coordinates would come out upside down. `label!` finds the position in device coordinates and draws the text there, with its size in device units. `align` sets which point of the text is at `position`: a horizontal `:left`, `:centre` or `:right`, and a vertical `:top`, `:middle` or `:baseline`.

```julia
#| id: map-decorations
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
```

Tests
-----

Of two squares, one behind the other, the far one should be drawn first. A segment on the edge of a polygon should be drawn after it. And we should be able to write all three file types.

```julia
#| file: test/rendering.jl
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
```
