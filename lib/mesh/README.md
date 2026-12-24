# 3D Meshes and Geometry Processing

<!-- Area: Graphics -->

Pure Standard ML '97 3D triangle and polygonal meshes, procedural primitives,
half-edge topology, spatial acceleration structures, exact CSG booleans,
remeshing, discrete differential geometry, parameterization, and scene graphs.

Provides unboxed float64 `Mesh.t` indexed triangle meshes with MikkTSpace
tangents and coordinate-system transforms, lossless quad/N-gon `PolyMesh.t`
meshes with constrained earcut triangulation, procedural `MeshPrim`
constructors, structured `SourcePos` diagnostics in `MeshError`, and
pre-allocation resource budgets in `MeshLimits`. This is a Rune-only library
per docs/plans/lib/mesh.md (D1).
