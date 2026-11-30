# ~/~ begin <<docs/src/vtk.md#test/vtk.jl>>[init]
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
# ~/~ end
