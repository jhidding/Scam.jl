# ~/~ begin <<docs/src/index.md#test/runtests.jl>>[init]
using Test

@testset "Scam" begin
    include("geometry.jl")
    include("clipping.jl")
    include("cameras.jl")
    include("rendering.jl")
end
# ~/~ end
