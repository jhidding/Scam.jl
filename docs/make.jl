using Documenter, Scam

makedocs(
    sitename = "Scam.jl",
    remotes = nothing,
    pages = [
        "Home" => "index.md",
        "Geometry" => "geometry.md",
        "Clipping" => "clipping.md",
        "Cameras" => "cameras.md",
        "Rendering" => "rendering.md",
        "Reading VTK files" => "vtk.md",
        "Examples" => "examples.md",
    ],
)
