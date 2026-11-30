# Scam.jl

Publication-quality vector graphics of 3D scenes made of flat polygons, line
segments and points, rendered with Cairo to SVG, PDF or PNG. A Julia port of
[scam](https://github.com/jhidding/scam) (Guile Scheme / C++), made to draw the
cosmic web of the adhesion model.

![Zeeman's umbilic bracelet, drawn with Scam.jl](docs/src/fig/umbilic.svg)

- painter's algorithm with fill and outline per polygon, via material functions
- clipping by planes, balls and their complements (slabs, boxes, shells)
- parallel, perspective and Hammer equal-area map projections, with seam splitting

The package is written as literate Julia with [Entangled](https://entangled.github.io):
the sources in `src/` and `test/` are generated from the chapters in `docs/src/`.

```sh
uv run entangled tangle               # generate src/ and test/ from docs/src/
julia --project=test test/runtests.jl # run the tests
uv run brei figures                   # make the figures
julia --project=docs docs/make.jl     # build the documentation
```
