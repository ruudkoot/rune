# 3D Geometry Processing, Parameterization, and Point Clouds

<!-- Area: Graphics -->

Pure Standard ML '97 surface remeshing, discrete differential geometry, UV
parameterization, point-cloud processing, and REPL pretty-printing built on
`lib/mesh`, `lib/tensor`, `lib/sparse`, and `lib/graph`.

## Modules

- `MeshRemesh`: Garland-Heckbert QEM decimation, Loop/Catmull-Clark/Sqrt(3)/Midpoint subdivision, Botsch-Kobbelt isotropic remeshing, and smoothing.
- `MeshDiffGeom`: Cotangent Laplacian, discrete mean/Gaussian curvatures, Heat Method geodesics, and vector field transport.
- `MeshParam`: Tutte barycentric/cotangent disk embedding, LSCM conformal UV unwrapping, chart segmentation, and texture-atlas packing.
- `MeshPointCloud`: Point-cloud spatial filtering, PCA normal estimation with MST orientation, ICP registration, screened Poisson reconstruction, and Ball Pivoting.
- `MeshRepl`: REPL pretty-printers for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`, `MeshPointCloud.t`, `MeshScene.scene`, and `MeshRepair.mesh_report`.
