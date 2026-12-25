# 3D Meshes and Geometry Processing

<!-- Area: Graphics -->

Pure Standard ML '97 3D triangle and polygonal meshes, procedural primitives,
half-edge topology, spatial acceleration structures, 3D convex hulls and
Delaunay tetrahedralization, mesh repair/optimization, implicit surface
extraction (Marching Cubes 33 and QEF Dual Contouring), and glTF-ready 3D
scene graphs.

Provides unboxed float64 `Mesh.t` indexed triangle meshes with MikkTSpace
tangents and coordinate-system transforms, lossless quad/N-gon `PolyMesh.t`
meshes with constrained earcut triangulation, procedural `MeshPrim`
constructors, structured diagnostics in `MeshError`, and pre-allocation
resource budgets in `MeshLimits`. Companion libraries provide exact CSG
booleans (`lib/mesh/csg`), geometry processing and point clouds
(`lib/mesh/geom`), file codecs (`lib/mesh/io`), and visualization/rendering
(`lib/mesh/draw`). This is a Rune-only library per docs/plans/lib/mesh.md (D1).
