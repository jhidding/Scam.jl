# ~/~ begin <<docs/src/vtk.md#ext/ScamReadVTKExt.jl>>[init]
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
# ~/~ end
