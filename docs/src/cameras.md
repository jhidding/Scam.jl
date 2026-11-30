Cameras
=======

A camera looks from a `position` at a `target`. A third vector, `up`, says which direction should point up in the image; it shouldn't be parallel to the line of sight. (In the original scam this was called `shub`, for "should be up".) The camera frame has its ``x`` axis pointing right in the image, ``y`` pointing up, and ``z`` along the line of sight, so that ``z`` is the depth of a point in front of the camera. Note that this frame is left-handed.

The camera then *projects* points in its frame to the image plane. Each projection also gives a depth, which the renderer uses to sort the items from back to front.

| Projection | Image coordinates | Depth |
| --- | --- | --- |
| `Parallel()` | ``(x, y)`` | ``z`` |
| `Perspective()` | ``(x/z, y/z)`` | ``z`` |
| `Hammer()` | Hammer projection of the direction of the point | distance |

```julia
#| id: cameras
<<camera>>
<<projections>>
<<hammer>>
<<prepare>>
```

```julia
#| id: camera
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
```

The original scam built the same transformation from two quaternion rotations: one turning the line of sight into the ``z`` axis, and one rolling around it so that the up vector points up. Building the orthonormal frame directly from cross products is simpler.

Projections
-----------

The parallel projection drops the depth. The perspective projection divides by it, so that the image plane is at unit distance from the camera: an image coordinate of ``\pm 1`` corresponds to a viewing angle of ``45°``. The perspective projection is only defined in front of the camera, so the scene is first clipped to the half-space ``z \ge z_\text{near}``. The original scam called this the weak-perspective projection, but since it divides each point by its own depth, it is a true perspective projection.

The `side` argument is used by map projections, as explained below.

```julia
#| id: projections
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
```

The Hammer projection
---------------------

To show the sky as seen from a point inside the scene, as in a galaxy survey, we use a map projection. We put the observer at the camera position, and describe the direction of a point in the camera frame by its longitude and latitude,

```math
\lambda = \operatorname{atan}(x, z), \qquad \phi = \operatorname{atan}\left(y, \sqrt{x^2 + z^2}\right),
```

so that the target is at the centre of the map and longitude increases to the right. The Hammer projection (also known as the Hammer–Aitoff projection) maps these to

```math
X = \frac{2\sqrt{2}\cos\phi\sin(\lambda/2)}{\sqrt{1 + \cos\phi\cos(\lambda/2)}}, \qquad
Y = \frac{\sqrt{2}\sin\phi}{\sqrt{1 + \cos\phi\cos(\lambda/2)}}.
```

The whole sky becomes an ellipse with semi-axes ``2\sqrt{2}`` and ``\sqrt{2}``, and the projection is *equal-area*: the area of a region on the map is proportional to its solid angle. That makes it the natural choice to show how structures are distributed over the sky.

```julia
#| id: hammer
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
```

### The seam

A map projection has a seam: the half-plane behind the observer where ``\lambda`` jumps from ``\pi`` to ``-\pi``. A polygon that crosses the seam would be drawn as a long sliver across the whole map. Following the original scam, we cut every item that is not entirely in front of the observer by the plane ``x = 0``, into a right half (``x \ge 0``) and a left half (``x < 0``). Each half gets a *side* that tells the projection on which edge of the map it belongs. A point exactly on the seam then gets ``\lambda = \pi`` in the right half and ``-\pi`` in the left half, and rounding errors that put a point of the left half at ``x = +10^{-17}`` don't send it to the other side of the map. Items entirely in front (``z > 0``) don't need cutting: they can't reach the seam.

Straight edges become curves on the map. After splitting, we subdivide the edges so that each piece spans an angle of at most `max_angle` as seen from the observer.

### Preparing the scene

Before projecting, each camera *prepares* the scene: it clips or cuts what it can't project, and returns each item with its side (zero for the parallel and perspective projections).

```julia
#| id: prepare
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
```

Tests
-----

The camera frame should be orthonormal (and left-handed), with the target straight ahead. The Hammer projection should map the centre, the edge and the poles to the right places, and be equal-area: its Jacobian determinant should be ``\cos\phi``, the area element of the sphere. A square behind the observer that straddles the seam should be cut in two, ending up on opposite edges of the map. And the perspective camera should clip away what is behind it.

```julia
#| file: test/cameras.jl
using Scam
using Scam: frame, project, prepare, points

@testset "cameras" begin
    c = Camera((1, 2, 3), (4, -1, 5), (0, 0, 1))
    @test collect(frame(c, (4, -1, 5))) ≈ [0, 0, sqrt(22)] atol = 1e-12
    @test Scam.dot3(c.right, c.up) ≈ 0 atol = 1e-12
    @test collect(Scam.cross3(c.right, c.up)) ≈ collect(.-c.forward)
    @test c.up[3] > 0
    @test_throws ArgumentError Camera((0, 0, 0), (0, 0, 1), (0, 0, 1))

    @test collect(hammer(0, 0)) ≈ [0, 0] atol = 1e-12
    @test collect(hammer(π, 0)) ≈ [2√2, 0] atol = 1e-12
    @test collect(hammer(0, π / 2)) ≈ [0, √2] atol = 1e-12
    for (λ, φ) in ((0.3, 0.2), (-2.5, 1.1), (3.0, -0.7))
        h = 1e-6
        ∂λ = (hammer(λ + h, φ) .- hammer(λ - h, φ)) ./ 2h
        ∂φ = (hammer(λ, φ + h) .- hammer(λ, φ - h)) ./ 2h
        @test ∂λ[1] * ∂φ[2] - ∂λ[2] * ∂φ[1] ≈ cos(φ) rtol = 1e-6
    end

    hc = Camera((0, 0, 0), (0, 1, 0), (0, 0, 1); projection = Hammer())
    behind = Polygon([(-0.5, -1, -0.5), (0.5, -1, -0.5), (0.5, -1, 0.5), (-0.5, -1, 0.5)], nothing)
    halves = prepare(hc, [behind])
    @test sort(unique(last.(halves))) == [-1, 1]
    for (item, side) in halves
        xs = [project(hc.projection, frame(hc, p), side)[1] for p in points(item)]
        @test all(x -> sign(x) == side, xs)
        @test maximum(abs, xs) ≈ 2√2 atol = 1e-3
    end
    front = Polygon([(-0.5, 1, -0.5), (0.5, 1, -0.5), (0.5, 1, 0.5)], nothing)
    @test all(==(0), last.(prepare(hc, [front])))

    pc = Camera((0, 0, 0), (0, 0, 1), (0, 1, 0); projection = Perspective(near = 0.1))
    triangle = Polygon([(0, 0, -1), (1, 0, 1), (0, 1, 1)], nothing)
    clipped = only(prepare(pc, [triangle]))
    @test all(p -> frame(pc, p)[3] >= 0.1 - 1e-12, points(first(clipped)))
end
```
