# 3D Meshes and Geometry Processing

Pure Standard ML '97 3D triangle and polygonal meshes, procedural primitives,
half-edge topology, spatial acceleration structures, exact CSG booleans,
remeshing, discrete differential geometry, parameterization, and scene graphs.

Provides unboxed float64 [`Mesh.t`](sig/MESH.md#type-t) indexed triangle meshes with MikkTSpace
tangents and coordinate-system transforms, lossless quad/N-gon [`PolyMesh.t`](sig/POLY_MESH.md#type-t)
meshes with constrained earcut triangulation, procedural [`MeshPrim`](str/MeshPrim.md)
constructors, structured `SourcePos` diagnostics in [`MeshError`](str/MeshError.md), and
pre-allocation resource budgets in [`MeshLimits`](str/MeshLimits.md). This is a Rune-only library
per docs/plans/lib/mesh.md (D1).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Graphics

| Signature |  |
| --- | --- |
| [`HALF_EDGE`](sig/HALF_EDGE.md) | Dense array-indexed topological half-edge surface mesh supporting O(1) 1-ring adjacency circulation, boundary-loop traversal, manifold validation, and link-condition-guarded Euler operators. |
| [`MESH`](sig/MESH.md) | Immutable densely-indexed 3D triangle mesh representation backed by unboxed float64 `RealVector.vector` coordinate and attribute arrays, with MikkTSpace tangent generation, coordinate-system conversion, and functional builders. |
| [`MESH_BVH`](sig/MESH_BVH.md) | Surface Area Heuristic (SAH) and Morton LBVH Bounding Volume Hierarchy for watertight ray-triangle intersection, closest-point queries, generalized winding-number signed distance, frustum culling, and BVH-vs-BVH overlap. |
| [`MESH_CSG`](sig/MESH_CSG.md) | Exact corefinement and mesh-arrangement CSG boolean operations (Zhou/Cherchi/CGAL style using adaptive-exact `orient3d`, `Rational.t` exact intersection points, 2D CDT coplanar retriangulation, and generalized winding-number classification), watertight plane slicing/clipping, and optional SDF/voxel CSG for non-manifold soups. |
| [`MESH_DIFF_GEOM`](sig/MESH_DIFF_GEOM.md) | Discrete differential geometry over `lib/sparse`: cotangent Laplace-Beltrami operator, discrete Gaussian/mean/principal curvatures, Crane et al. Heat Method geodesics, graph Dijkstra geodesics, Laplace-Beltrami spectral eigenmodes, and Dirichlet harmonic scalar fields. |
| [`MESH_ERROR`](sig/MESH_ERROR.md) | Structured diagnostic error categories, spans, and formatting for `lib/mesh`, `lib/mesh/io`, and `lib/mesh/draw`. |
| [`MESH_HULL`](sig/MESH_HULL.md) | Exact 3D convex hull, 3D Bowyer-Watson Delaunay tetrahedralization, 3D alpha shapes, minimum bounding spheres, oriented bounding boxes (OBB), and GJK/EPA/SAT convex collision queries powered by adaptive-exact `orient3d` and `insphere`. |
| [`MESH_IMPLICIT`](sig/MESH_IMPLICIT.md) | Volumetric signed-distance grids, analytical SDF combinators, mesh-to-SDF voxelization, topologically consistent Chernyaev/Lewiner Marching Cubes 33, sharp-feature QEF Dual Contouring, and greedy binary voxel meshing. |
| [`MESH_LIMITS`](sig/MESH_LIMITS.md) | Pre-allocation, recursion, and algorithmic complexity budgets protecting parsers, CSG, voxelization, and compressed bitstream decoders against adversarial inputs and out-of-memory bombs. |
| [`MESH_OPT`](sig/MESH_OPT.md) | GPU-ready and storage mesh optimization algorithms: attribute-aware vertex reindexing, Forsyth post-transform vertex-cache optimization, overdraw reduction, linear vertex-fetch reordering, and spatial meshlet generation. |
| [`MESH_PARAM`](sig/MESH_PARAM.md) | UV parameterization and atlas generation: Tutte barycentric/cotangent disk embedding, Levy et al. Least-Squares Conformal Maps (LSCM), automatic chart segmentation and seam cutting, skyline rectangle atlas packing, and conformal and area stretch distortion diagnostics. |
| [`MESH_POINT_CLOUD`](sig/MESH_POINT_CLOUD.md) | 3D point-cloud containers, PCA normal estimation with MST consistent orientation, voxel/outlier filtering, Ball-Pivoting and Screened Poisson surface reconstruction, and Point-to-Point / Point-to-Plane Iterative Closest Point (ICP) registration. |
| [`MESH_PRIM`](sig/MESH_PRIM.md) | Procedural 3D primitive mesh generators, Platonic solids, quad meshes, and 2D-to-3D extrusion, lathe revolution, and sweep constructors with analytical normals and clean UV parameterizations. |
| [`MESH_REMESH`](sig/MESH_REMESH.md) | Mesh decimation (Garland-Heckbert QEM with boundary and attribute preservation), subdivision surfaces (Loop, Catmull-Clark, Sqrt(3), Midpoint), Botsch-Kobbelt isotropic remeshing, and Laplacian / Taubin / implicit / bilateral smoothing. |
| [`MESH_REPAIR`](sig/MESH_REPAIR.md) | Topological inspection, mesh repair, vertex welding, consistent winding orientation, Liepa minimum-dihedral hole filling, and exact Mirtich/Eberly polyhedral mass and inertia tensor properties. |
| [`MESH_REPL`](sig/MESH_REPL.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`Mesh.t`](sig/MESH.md#type-t), [`PolyMesh.t`](sig/POLY_MESH.md#type-t), [`HalfEdge.t`](sig/HALF_EDGE.md#type-t), [`MeshBvh.t`](sig/MESH_BVH.md#type-t), [`MeshPointCloud.t`](sig/MESH_POINT_CLOUD.md#type-t), and [`MeshScene.scene`](sig/MESH_SCENE.md#type-scene) activated upon `rune-repl --library mesh` or `:load mesh`. |
| [`MESH_SCENE`](sig/MESH_SCENE.md) | Image-free glTF 2.0-complete 3D scene graph, Metallic-Roughness PBR and Khronos extension material descriptors, cameras, punctual lights, skeletal skins with CPU linear-blend skinning, and keyframe animations. |
| [`MESH_SPATIAL`](sig/MESH_SPATIAL.md) | 3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D octree for hierarchical spatial partitioning of points and triangles. |
| [`POLY_MESH`](sig/POLY_MESH.md) | Lossless general polygonal mesh representation preserving triangles, quads, and arbitrary N-gons with split per-corner attribute indices (OBJ, PLY, OFF, Catmull-Clark subdivision) and deterministic earcut/fan triangulation. |

---

<sub>Generated by runedoc; do not edit.</sub>
