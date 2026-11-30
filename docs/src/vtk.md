Reading VTK files
=================

Scenes often come from other programs. VTK PolyData (`.vtp`) is a good exchange format for them: one file holds points (*verts*), polylines (*lines*) and polygons (*polys*), with any number of named attributes per cell. ParaView, VisIt and PyVista read and write it, and in Julia [WriteVTK.jl](https://github.com/JuliaVTK/WriteVTK.jl) writes it. The geometric adhesion model of [StructureFormation.jl](https://codeberg.org/jhidding/StructureFormation.jl) writes its walls, filaments and nodes this way.

`read_vtp` turns such a file into Scam items: each polygon becomes a `Polygon`, each polyline a chain of `Segment`s, and each vertex a `Marker`. The attributes decide how they are drawn. For every cell, `read_vtp` calls a function for its kind with the cell's attributes, and that function returns the material, or `nothing` to leave the cell out. Markers also need a radius, so their function returns a `(radius, material)` pair.

Reading the XML files, with their compressed binary blocks, is done by [ReadVTK.jl](https://github.com/JuliaVTK/ReadVTK.jl). So that Scam itself depends only on Cairo and Colors, the reader is a package extension: it becomes available when ReadVTK is loaded as well.

```julia
using Scam, ReadVTK

items = read_vtp("web.vtp";
    polygon = c -> c.dimension == 2 ? Fill(RGBA(0, 0, 1, 0.1)) : nothing,
    marker = c -> (sqrt(c.measure), Fill("red")))
```

The attributes of a cell
------------------------

The functions get a `CellData`, which shows the attributes of one cell as properties: `c.density` is the value of the `density` array for that cell. An attribute with several components, like a velocity, comes as a tuple.

```julia
#| id: vtk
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
```

The extension
-------------

VTK numbers the cells of all kinds together: first the verts, then the lines, then the polys. The cell data arrays follow that numbering, so we count on across the three kinds. ReadVTK has already converted the zero-based indices of the file to one-based ones. Its `offsets` give where each cell *ends* in the `connectivity` array.

A file can leave out the kinds of cells it doesn't have. ReadVTK refuses to read a missing kind, so we first look for its XML element.

```julia
#| file: ext/ScamReadVTKExt.jl
module ScamReadVTKExt

using Scam
using Scam: CellData, point
using ReadVTK

default_polygon(_) = FillStroke("lightgrey", "black", 0.5)
default_segment(_) = Stroke("black", 1.0)
default_marker(_) = (1.0, Fill("black"))

has_primitives(vtk, kind) = !isnothing(ReadVTK.find_element(ReadVTK.piece(vtk), kind))

function cells(vtk, kind)
    has_primitives(vtk, kind) || return Vector{Int}[]
    p = get_primitives(vtk, kind)
    starts = [0; p.offsets[1:end-1]]
    return [collect(p.connectivity[s+1:e]) for (s, e) in zip(starts, p.offsets)]
end

function Scam.read_vtp(filename::AbstractString; polygon = default_polygon,
                       segment = default_segment, marker = default_marker)
    vtk = VTKFile(filename)
    xyz = get_points(vtk)
    position(i) = point(view(xyz, :, i))
    data = get_cell_data(vtk)
    arrays = Dict{Symbol,Array}(Symbol(name) => collect(get_data(data[name])) for name in keys(data))

    items = Item[]
    index = 0
    for cell in cells(vtk, "Verts")
        index += 1
        style = marker(CellData(arrays, index))
        isnothing(style) && continue
        radius, material = style
        append!(items, Marker(position(i), radius, material) for i in cell)
    end
    for cell in cells(vtk, "Lines")
        index += 1
        material = segment(CellData(arrays, index))
        isnothing(material) && continue
        append!(items, Segment(position(a), position(b), material)
                       for (a, b) in zip(cell[1:end-1], cell[2:end]))
    end
    for cell in cells(vtk, "Polys")
        index += 1
        material = polygon(CellData(arrays, index))
        isnothing(material) && continue
        push!(items, Polygon(map(position, cell), material))
    end
    return items
end

end
```

Tests
-----

We write a small file with WriteVTK: two vertices, a polyline of three points, and a square, with a scalar and a vector attribute.

```julia
#| file: test/vtk.jl
using Scam
using ReadVTK
using WriteVTK

@testset "VTK" begin
    points = [0 1 0 1 2 0 1 1 0
              0 0 1 1 1 0 0 1 1
              0 0 0 0 0 1 1 1 1]
    verts = [MeshCell(PolyData.Verts(), [1]), MeshCell(PolyData.Verts(), [2])]
    lines = [MeshCell(PolyData.Lines(), [3, 4, 5])]
    polys = [MeshCell(PolyData.Polys(), [6, 7, 8, 9])]
    file = tempname() * ".vtp"
    vtk_grid(file, points, verts, lines, polys) do vtk
        vtk["mass", VTKCellData()] = [1.0, 2.0, 3.0, 4.0]
        vtk["velocity", VTKCellData()] = [1.0 0 0 0; 0 1 0 0; 0 0 1 0]
    end

    items = read_vtp(file)
    @test count(i -> i isa Marker, items) == 2
    @test count(i -> i isa Segment, items) == 2
    @test only(filter(i -> i isa Polygon, items)).points ==
          [(0.0, 0.0, 1.0), (1.0, 0.0, 1.0), (1.0, 1.0, 1.0), (0.0, 1.0, 1.0)]

    seen = Dict{Symbol,Any}()
    items = read_vtp(file;
        marker = c -> (seen[:marker] = c.velocity; c.mass > 1 ? (c.mass, Fill("red")) : nothing),
        segment = c -> (seen[:segment] = c.mass; nothing),
        polygon = c -> (seen[:polygon] = c.mass; Fill("blue")))
    @test seen[:marker] == (0.0, 1.0, 0.0)          # the second vertex is the last one seen
    @test seen[:segment] == 3.0 && seen[:polygon] == 4.0
    @test length(items) == 2
    @test only(filter(i -> i isa Marker, items)).radius == 2.0
    @test hasproperty(Scam.CellData(Dict{Symbol,Array}(:a => [1]), 1), :a)

    # a file with polygons only
    vtk_grid(file, points, polys) do vtk
        vtk["mass", VTKCellData()] = [4.0]
    end
    @test only(read_vtp(file)) isa Polygon
end
```
