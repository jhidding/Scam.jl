Scam.jl
=======

Scam draws three-dimensional scenes made of flat polygons, line segments and points as vector graphics, for publication. It is a Julia port of [scam](https://github.com/jhidding/scam), which was written in Guile Scheme and C++ to draw the cosmic web of the adhesion model: walls are convex polygons, filaments are line segments and clusters are points.

General-purpose 3D plotting packages are not very good at this kind of scene. GPU-based renderers give correct occlusion, but produce pixels. Vector back ends sort whole groups of primitives, or draw all fills before all outlines, so that outlines show through surfaces that should hide them. Scam keeps every polygon separate, sorts them from back to front, and draws each one completely (fill and outline) before the next: the painter's algorithm. It also has two features that we need for the cosmic web and that are hard to find elsewhere: clipping polygons by planes and spheres, so that we can cut out a slab, a box or a spherical shell, and map projections, to show the sky as seen by an observer inside the scene.

A drawing goes through four stages.

1. **Scene.** A scene is a list of *items*: `Polygon`, `Segment` and `Marker`. Each carries a *material*, a function that decides how the item is drawn (see [Geometry](@ref)).
2. **Clipping.** Items can be clipped by half-spaces, balls and their complements, and combinations of these (see [Clipping](@ref)).
3. **Camera.** The camera transforms the scene to its own frame and projects it to the image plane. A map projection first splits the items that cross the edge of the map (see [Cameras](@ref)).
4. **Rendering.** The projected items are sorted on depth and drawn with Cairo, to SVG, PDF or PNG (see [Rendering](@ref)).

Here is a complete example, drawing a tetrahedron:

```julia
using Scam

tetrahedron = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)]
faces = [(1, 2, 3), (1, 2, 4), (1, 3, 4), (2, 3, 4)]
scene = [Polygon(tetrahedron[collect(f)], FillStroke("lightblue", "black", 1.0)) for f in faces]
camera = Camera((3, 2, 1.5), (0.3, 0.3, 0.3); projection = Perspective())
render("tetrahedron.svg", scene, camera; size = (400, 400))
```

The module
----------

Points and vectors are plain `NTuple{3,Float64}`s, so that Scam works directly on the output of other packages without conversion. Scam depends only on Cairo and Colors; reading VTK files needs ReadVTK as well (see [Reading VTK files](@ref)).

```julia
#| file: src/Scam.jl
module Scam

using Cairo
using Colors

export Item, Polygon, Segment, Marker, refine, parametric_triangles
export Region, HalfSpace, Ball, Outside, slab, box, shell, clip, cut
export Camera, Projection, Parallel, Perspective, Hammer, hammer
export Shading, stroke!, Fill, Stroke, FillStroke
export Canvas, draw!, finish!, render, outline!, graticule!, label!
export CellData, read_vtp

<<geometry>>
<<clipping>>
<<cameras>>
<<rendering>>
<<vtk>>

end
```

Tests
-----

```julia
#| file: test/runtests.jl
using Test

@testset "Scam" begin
    include("geometry.jl")
    include("clipping.jl")
    include("cameras.jl")
    include("rendering.jl")
    include("vtk.jl")
end
```

The tests can be run with

```sh
julia --project=test test/runtests.jl
```

The figures in this documentation are made by scripts that Entangled tangles from these pages, and are run with `uv run brei figures`.
