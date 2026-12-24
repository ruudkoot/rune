# Roadmap: Pure Standard ML '97 3D Meshes, Asset Codecs (glTF/OBJ/STL/PLY/OFF/3MF/Draco), Spatial/BVH/Delaunay, Exact CSG, Geometry Processing & PBR Rendering (`lib/mesh`, `lib/mesh/io`, `lib/mesh/draw`)

**Status:** Implemented (`M0`–`M22`, 2026-12-23; promoted from `CAP-A076` and `CAP-B089` of `docs/plans/lib/missing1.md` after an 11-branch `/grill-me` design review confirming `D1`–`D11`).

Rune already provides almost every geometric, numerical, algebraic, graph-theoretic, binary, compression, container, image, and 2D/3D vector graphics foundation needed to build a complete, state-of-the-art 3D mesh and asset processing ecosystem in pure 7-bit ASCII Standard ML '97 — with **zero C FFI**, **zero `_prim`**, and **zero compiler-bootstrap or cross-host churn**:

- **`lib/geom2d` & `lib/geom3d`** provide 2D/3D points, vectors, monoidal bounding boxes, unit quaternions (SLERP), column-major 4x4 homogeneous transforms, cameras, 6-plane frustum clipping, 3D plane splitting, Horn/Kabsch rigid alignment (`Geom3d.kabschAlign`), 3D uniform spatial hash grids (`Geom3dSpatial`), and 2D adaptive-exact predicates (`Geom2dMesh.orient2d`/`incircle`), 2D Delaunay/Voronoi, and planar polygon booleans.
- **`lib/math/float`** provides dense linear algebra (`LinAlg.svd3x3`, `det3x3`, `solveLu`, `solveCholesky`, `symEigen`, `leastSquaresQr`), sparse CSR linear algebra (`SparseLinAlg.solveSparseSym` RCM $\text{LDL}^T$, preconditioned Conjugate Gradient `solveCg`, reorthogonalized Lanczos `symEigenSmallest`/`symEigenLargest` — directly powering cotangent Laplace–Beltrami operators, Crane Heat Method geodesics, LSCM UV unwrapping, Desbrun implicit fairing, and Screened Poisson reconstruction), and optimization (`Optimize.lbfgs`, `conjugateGradient`).
- **`lib/rational`** provides canonical arbitrary-precision exact rational arithmetic over `IntInf.int` — powering certified zero-T-junction CSG intersection coordinates alongside `M1`'s adaptive-exact `orient3d`/`insphere` predicates.
- **`lib/graph`** provides dense CSR graphs (`GraphCsr`), Dijkstra shortest paths, Minimum Spanning Trees (Hoppe point-cloud normal orientation), and connected components.
- **`lib/binary`, `lib/compress`, `lib/io`, `lib/source`, `lib/pretty`, `lib/unicode`, `lib/encoding`, `lib/random`, `lib/collections`** provide IEEE-754 float32/float64 codecs (`BinaryFloat`), `Leb128`, `Base64`, bit readers/writers, Deflate/Gzip/Zlib/Zstd, 64-bit random-access `ByteSource`/`ByteSink`, caret-underlined `SourcePos` diagnostics, Wadler–Lindig `Pretty`, and SplitMix64 `Random`.
- **`lib/json`, `lib/xml`, `lib/zip`, `lib/image`, `lib/png`, `lib/jpeg`** provide strict RFC 8259 JSON (glTF 2.0), XML + ZIP (3MF), and unboxed strided raster images with PNG/JPEG codecs (glTF/OBJ/3MF PBR textures).
- **`lib/color`, `lib/font`, `lib/draw`, `lib/viz`** provide perceptual `ColorPalette` colormaps, `Draw3d` BSP exact vector projection and Z-buffer rasterization, `VizTheme`, `VizLegend`, and heterogeneous `VizFigure` publication compositions.

Consolidating all `CAP-A076` Ubuntu equivalents (**Assimp**, **CGAL** Polygon Mesh Processing, **Google Draco**, **Intel Embree** BVH/ray-triangle kernels, **OpenSceneGraph**, **`meshoptimizer`**, **Manifold**, **`libigl`**, **`parry3d`**, **`trimesh`**, **`numpy-stl`**, **`tobj`**, and **Khronos glTF 2.0**) into one clean, idiomatic Standard ML '97 architecture, this roadmap specifies **three strictly acyclic, `RuneOnly`, 100% pure-SML '97 libraries** under **`Area: Graphics`** (`31` sealed demand-loaded modules) plus **two targeted `RuneOnly` cross-library refactors** in `M1`:

1. **Cross-Library Refactors (`M1`, `RuneOnly`, zero `rune.plan` / `libhosts.sml` churn):**
   - **`lib/geom3d` (`GEOM3D`):** add adaptive-exact `orient3d` and `insphere` (Shewchuk-style error filter with exact dyadic `IntInf` fallback, mirroring `Geom2dMesh.orient2d`/`incircle`), 4x4 matrix construction/decomposition/normal transforms (`fromCols4`, `toCols4`, `transpose4`, `det4`, `mat4Compose`, `mat4Decompose`, `normalMatrix4`, `quatFromMat4`), and 3D primitive geometry/intersection queries (`boxSurfaceArea3`, `boxVolume3`, `triangleNormal3`, `triangleArea3`, `barycentric3`, `rayBox3`, watertight Woop `rayTriangle3`, Ericson `closestPointTriangle3`).
   - **`lib/geom2d` (`GEOM2D_MESH`):** add constrained earcut triangulation for simple polygons with zero or more holes (`triangulatePolygon`) using exact `orient2d`.
2. **Core Pure-Geometry 3D Mesh Engine (`lib/mesh`, `Area: Graphics`, `19` sealed demand-loaded modules — zero `image`/`json`/`xml`/`zip`/`draw`/`io` deps):**
   Structured diagnostics & DoS caps (`MeshError`, `MeshLimits`), unboxed float64 `RealVector`-backed indexed triangle meshes with MikkTSpace tangents & coordinate-system transforms (`Mesh`), lossless quad/N-gon polygonal meshes (`PolyMesh`), dense array-indexed topological half-edge mesh with link-condition-guarded Euler operators (`HalfEdge`), procedural primitives + 2D extrusion/lathe/Bishop-frame sweep (`MeshPrim`), SAH & Morton LBVH with watertight ray-casting, closest point, Jacobson generalized winding-number SDF & BVH-vs-BVH self-intersection (`MeshBvh`), 3D KD-tree & adaptive Octree (`MeshSpatial`), exact 3D Convex Hull + Bowyer–Watson 3D Delaunay tetrahedralization + Alpha Shapes + Welzl sphere / OBB + GJK/EPA/SAT (`MeshHull`), inspection, welding, Liepa hole filling & Mirtich/Eberly inertia tensor (`MeshRepair`), Forsyth vertex-cache, overdraw, fetch & GPU meshlets (`MeshOpt`), SDF grids, analytical SDFs, Chernyaev/Lewiner Marching Cubes 33 & Ju QEF Dual Contouring (`MeshImplicit`), exact rational/IntInf corefinement & mesh-arrangement CSG + watertight plane slicing + SDF fallback (`MeshCsg`), QEM decimation, Loop/Catmull–Clark/$\sqrt{3}$ subdivision, Botsch–Kobbelt isotropic remeshing & Laplacian/Taubin/implicit/bilateral smoothing (`MeshRemesh`), cotangent Laplace–Beltrami, Gauss–Bonnet curvature, Crane Heat Method geodesics & spectral eigenmodes (`MeshDiffGeom`), Tutte/LSCM UV parameterization, automatic seam cutting & skyline atlas packing (`MeshParam`), point clouds, PCA+MST normals, Ball-Pivoting, Screened Poisson & Point-to-Point/Point-to-Plane ICP (`MeshPointCloud`), image-free glTF 2.0 scene graph, PBR materials, skins & keyframe animations (`MeshScene`), and automatic REPL pretty-printers (`MeshRepl`).
3. **3D Asset & File Format Codecs (`lib/mesh/io`, `Area: Graphics`, `9` sealed demand-loaded modules):**
   ASCII/binary + $O(1)$-memory streaming STL (`MeshStl`), Wavefront OBJ/MTL with PBR extensions & sandboxed resolvers (`MeshObj`), ASCII/binary LE/BE + $O(1)$-memory streaming PLY (`MeshPly`), OFF/COFF/NOFF (`MeshOff`), 3MF Core 1.3 + Materials/Production over `lib/zip` + `lib/xml` (`Mesh3mf`), pure-SML `EXT_meshopt_compression` (`MeshOptCodec`), pure-SML Google Draco v2.2 `.drc` & `KHR_draco_mesh_compression` decode AND encode (`MeshDraco`), complete Khronos glTF 2.0 / GLB with all major Khronos material/lighting/quantization/instancing/meshopt/Draco extensions & PNG/JPEG texture decoding (`MeshGltf`), and unified auto-detecting format dispatcher with transparent `.gz`/`.zst` support (`MeshFormat`).
4. **3D Visualization, PBR Software Rasterizer & BVH Ray Tracer (`lib/mesh/draw`, `Area: Graphics`, `3` sealed demand-loaded modules):**
   Curated inspection/publication themes (`MeshDrawTheme`), `Draw3d` vector/SVG/PDF bridge, diagnostic overlays (wireframe, boundary, non-manifold, normals, BVH, OBB, point clouds) & `VizFigure` 4-view/comparison sheets with `runedoc` `ARTIFACT_LIBS` visual galleries (`MeshDraw`), and a pure-SML glTF 2.0 Metallic-Roughness GGX PBR software rasterizer + deterministic BVH ray tracer (soft shadows, AO, reflections, tonemapping, turntable/animation sequences) rendering directly to `Image.t` (`MeshRender`).
5. **Explicit Non-Goals (with Clean Boundary Interfaces):**
   - C/C++ FFI bindings to `libassimp`, `libcgal`, `libdraco`, or `libembree` (`D1` — 100% pure SML; external engines serve strictly as differential test oracles via `bin/rune-external meshconf`).
   - NURBS curves/surfaces, BREP solid modeling, STEP/IGES/DXF CAD interchange, VTK scientific grids, and quality FEM volumetric hexahedral/constrained tetrahedral meshing (explicitly owned by `lib/cad`, `CAP-A077`, which will consume `lib/mesh` cleanly).
   - Rigid-body impulse/constraint dynamics, joints, ragdolls, and robotics kinematics (owned by `lib/physics`, `CAP-A054`, which will reuse `MeshHull` GJK/EPA/SAT and `MeshBvh` directly).
   - Proprietary binary FBX, OpenUSD (`USDA`/`USDC`), COLLADA `.dae`, and GPU-compressed KTX2/BasisU/WebP textures (deferred; PNG and JPEG textures are decoded natively via `lib/png` and `lib/jpeg`).
   - Standalone CLI binary (`bin/rmesh`, `D10`) and compilation on non-Rune SML '97 hosts (`RuneOnly`, excluded from `libhosts.sml`, `make test-lib-hosts`, and `make check-cross`).

### Acyclic Dependency Architecture

```text
  lib/collections  lib/binary  lib/unicode  lib/random  lib/rational  lib/math/float  lib/graph  lib/pretty  lib/source
         \             |           |            |            |              |            |          |          /
          +------------+-----------+------------+------------+--------------+------------+----------+---------+
                                                             |
                            lib/geom2d (+M1 earcut) ---> lib/geom3d (+M1 orient3d/insphere/TRS/rayTri)
                                                             |
                                                          lib/mesh  (19 sealed pure-geometry modules; ZERO json/xml/zip/image/draw deps)
                                                         /        \
                                                        /          \
              lib/mesh/io (9 codec modules)            /            \        lib/mesh/draw (3 rendering & viz modules)
              (+io, encoding, compress, zip,          /              \       (+color, font, image, draw, viz, random)
               json, xml, image, png, jpeg)          /                \      (ZERO mesh/io, svg, pdf, or png deps)
```

Callers compose external 2D/raster export at the boundary via existing
`lib/svg/draw` (`SvgDraw.fromDraw`), `lib/pdf/draw` (`PdfDraw.fromDraw`), and
`lib/png` (`Png.encode` / `Png.encodeAnimation`), keeping `lib/mesh` completely
free of I/O/image/graphics dependencies and `lib/mesh/draw` completely free of
format/codec dependencies.

Written on 2026-12-22 in the `mesh_roadmap_plan` worktree. All eleven
architectural decisions (`D1`–`D11`) were reviewed and approved during the
2026-12-22 `/grill-me` design interview, and **all 31 verbatim SML '97
signatures (`433` `val` specifications, 100% 7-bit ASCII) plus both `M1`
cross-library extensions (`19` new `val`s in `lib/geom3d` and `lib/geom2d`)
below were materialized and verified live against `RUNE_LINT=2 rune
--basis-check` (`mesh`: `OK` 540 files; `mesh/io`: `OK` 855 files; `mesh/draw`:
`OK` 660 files; combined: `OK` 915 files), `RUNE_LINT=2 rune --typecheck-only`
(exit `0`, zero errors, zero warnings), and a strict doc-comment audit (`0`
issues) in an isolated scratch harness with zero modifications to `lib/`.**

What it rests on:

- **The codebase.** Inspection of `CAP-A076` (`lib/mesh`), `CAP-A077`
  (`lib/cad`), `CAP-A054` (`lib/physics`), `CAP-B085` (`lib/draw`), `CAP-B088`
  (`lib/geom2d`), and `CAP-B089` (`lib/geom3d`) in `docs/plans/lib/missing1.md`,
  plus sealed interfaces across
  [geom2d_mesh_sig.sml](../../../lib/geom2d/geom2d_mesh_sig.sml),
  [geom3d_sig.sml](../../../lib/geom3d/geom3d_sig.sml),
  [geom3d_spatial_sig.sml](../../../lib/geom3d/geom3d_spatial_sig.sml),
  [linalg_sig.sml](../../../lib/math/float/linalg_sig.sml),
  [sparse_linalg_sig.sml](../../../lib/math/float/sparse_linalg_sig.sml),
  [rational_sig.sml](../../../lib/rational/rational_sig.sml),
  [binary_float_sig.sml](../../../lib/binary/binary_float_sig.sml),
  [byte_source_sig.sml](../../../lib/io/byte_source_sig.sml),
  [byte_sink_sig.sml](../../../lib/io/byte_sink_sig.sml),
  [source_pos_sig.sml](../../../lib/source/source_pos_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [json_sig.sml](../../../lib/json/json_sig.sml),
  [xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [color_sig.sml](../../../lib/color/color_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml),
  [draw_sig.sml](../../../lib/draw/draw_sig.sml),
  [draw3d_sig.sml](../../../lib/draw/draw3d_sig.sml),
  [viz_theme_sig.sml](../../../lib/viz/viz_theme_sig.sml),
  [viz_legend_sig.sml](../../../lib/viz/viz_legend_sig.sml),
  [viz_figure_sig.sml](../../../lib/viz/viz_figure_sig.sml),
  [chem_repl_sig.sml](../../../lib/chem/chem_repl_sig.sml),
  [Makefile](../../../Makefile),
  [components.tsv](../../../tests/runner/components.tsv),
  [libhosts.sml](../../../tests/runner/libhosts.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).

---

## Owner-Confirmed Architectural Decisions (`D1`–`D11`)

| ID | Topic | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation model** | **100% Pure SML '97 (`RuneOnly`, zero C FFI, zero `_prim`)** matching `gis`/`chem`/`bio`/`astro`/`tensor`/`ml`/`nn`. External C++/Python/CLI toolkits (`trimesh`/`scipy`, `assimp`, `manifold3d`/`pymeshlab`/`CGAL`, Khronos `gltf_validator`, Google `draco_encoder`/`draco_decoder`) serve strictly as differential test oracles via `bin/rune-external meshconf`. |
| **D2** | **Package layering** | **Three strictly acyclic `RuneOnly` libraries**: `lib/mesh` (pure geometry, topology, spatial/BVH/octree/KD-tree, hull/Delaunay/GJK/EPA, exact CSG, remeshing, diff-geom, parameterization, implicit surfaces, point clouds, image-free scene model, REPL — zero `image`/`json`/`xml`/`zip`/`draw`/`io` deps), `lib/mesh/io` (all file codecs + texture decoding), and `lib/mesh/draw` (`Draw3d` bridge, `VizFigure` sheets, PBR rasterizer + BVH ray tracer, `runedoc` gallery). |
| **D3** | **Cross-library refactors (`M1`)** | Targeted `RuneOnly` additions in `M1` with zero `rune.plan` or `libhosts.sml` churn: add adaptive-exact `orient3d`/`insphere`, `mat4` TRS compose/decompose/transpose/normalMatrix/cols/quatFromMat4, and ray-box/Woop ray-triangle/closest-point-triangle/area/barycentric primitives to `lib/geom3d`; add constrained earcut polygon-with-holes `triangulatePolygon` to `lib/geom2d`; keep `lib/draw` untouched. |
| **D4** | **Core mesh & scene data model** | Unboxed float64 `RealVector.vector`-backed indexed triangle `Mesh.t` (positions, normals, MikkTSpace 4-component tangents, UV0/UV1, vertex colors, skeletal joints/weights, morph targets, material IDs, custom vertex/face attributes), lossless quad/N-gon `PolyMesh.t` (OBJ/PLY/OFF/Catmull–Clark -> earcut `toMesh`), dense array-indexed `HalfEdge.t` with link-condition-guarded Euler operators, and image-free `MeshScene.scene` (TRS hierarchy, full glTF 2.0 PBR materials referencing texture slots by integer ID, cameras, lights, skins, keyframe animations). |
| **D5** | **File formats & compression (`lib/mesh/io`)** | Complete glTF 2.0 / GLB + full Khronos extensions (`KHR_materials_*`, `KHR_texture_transform`, `KHR_lights_punctual`, `KHR_mesh_quantization`, `EXT_mesh_gpu_instancing`) + pure-SML **`EXT_meshopt_compression`** AND pure-SML **Google Draco (`KHR_draco_mesh_compression` / `.drc`) decode & encode**, Wavefront OBJ/MTL, ASCII/binary + $O(1)$ streaming STL, ASCII/binary + $O(1)$ streaming PLY, OFF/COFF/NOFF, 3MF Core 1.3 (`lib/zip` + `lib/xml`), and transparent `.gz`/`.zst` via `MeshFormat`. Explicitly defer FBX, OpenUSD, COLLADA, and STEP/IGES/DXF/VTK (`lib/cad`). |
| **D6** | **Spatial, collision & tetrahedralization** | Full `Embree`/`parry3d`-class surface & spatial suite: SAH & Morton LBVH (watertight ray cast/any/all, closest point, frustum/box/sphere culling, BVH-vs-BVH & self-intersections, Jacobson generalized winding-number SDF), adaptive Octree + balanced 3D KD-tree, exact 3D Convex Hull (`orient3d`), Welzl minimum bounding sphere & OBB, GJK/EPA/SAT convex collision, **PLUS 3D Bowyer–Watson Delaunay tetrahedralization & 3D alpha shapes** inside `lib/mesh` (leveraging `M1`'s exact `orient3d`/`insphere`; constrained FEM volumetric meshing stays in `lib/cad`). |
| **D7** | **CSG robustness architecture (`MeshCsg`)** | **Exact corefinement & mesh-arrangement CSG** (Zhou/Cherchi/CGAL-style using `M1` exact `orient3d` + `lib/rational` exact intersection points + 2D CDT coplanar retriangulation + exact generalized winding-number patch classification, supporting `Union`/`Intersection`/`Difference`/`Xor`/`corefine` and watertight plane slicing/capping) **PLUS optional `VoxelSdf` fallback** (`MeshImplicit` Marching Cubes 33 / Dual Contouring) for dirty/non-manifold polygon soups. |
| **D8** | **Geometry processing & reconstruction** | **Full `CGAL`/`libigl`/`MeshLab`-class suite**: procedural primitives + 2D extrude/revolve/Bishop sweep, MikkTSpace tangents, topology repair/Liepa hole-filling/Mirtich–Eberly inertia, Forsyth vertex-cache/overdraw/meshlets, Garland–Heckbert QEM decimation, Loop/Catmull–Clark/$\sqrt{3}$ subdivision, Botsch–Kobbelt isotropic remeshing, Laplacian/Taubin/implicit/bilateral smoothing, cotangent Laplacian/curvature/Crane Heat Method geodesics/spectral modes, Tutte/LSCM UV unwrapping + skyline atlas packing, Marching Cubes 33 + QEF Dual Contouring + Screened Poisson/Ball-Pivoting + Point-to-Point/Point-to-Plane ICP. |
| **D9** | **Visualization & rendering (`lib/mesh/draw`)** | Full **`MeshDraw`** (`Draw3d` vector/SVG/PDF bridge, diagnostic overlays, `VizFigure` 4-view & comparison sheets, `ARTIFACT_LIBS` `runedoc` SVG gallery) **PLUS `MeshRender`** (pure-SML glTF 2.0 Metallic-Roughness GGX PBR software rasterizer with mipmapped textures/normal maps/MSAA/ACES-AgX tonemapping + deterministic BVH ray tracer with soft shadows/AO/reflections + turntable/animation sequences to `Image.t`), plus `MeshRepl` in `lib/mesh` wired into `REPL_LIBS`. |
| **D10** | **Area, security bounds, oracles, examples & CLI** | **`Area: Graphics`** for all 3 libraries; pre-allocation `MeshLimits` + 16 MiB fixed-heap `lib/mesh/@bomb-bound` proof (adversarial STL/PLY/glTF/Draco/3MF/CSG bombs + $O(1)$ streaming STL/PLY); 3-tier `bin/rune-external meshconf` (offline KATs + live `trimesh`/`scipy`, `assimp`, `manifold3d`/`pymeshlab`/`CGAL`, Khronos `gltf_validator`, Google `draco_encoder`/`draco_decoder` + `glTF-Sample-Assets`/`Thingi10K` corpus hooks); 6 `RuneOnly` examples in `examples/mesh/`; no standalone `bin/rmesh` CLI binary. |
| **D11** | **Roadmap specification depth** | Exhaustive specification roadmap (`docs/plans/lib/mesh.md`) including complete, compiler-verified verbatim SML '97 build manifests and public signatures for all 31 modules plus `M1` extensions (zero source code edits in `M0`). |

---

## Status & Milestone DAG (`M0`–`M22`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote this design-reviewed, signature-verified roadmap to `docs/plans/lib/mesh.md` | Owner approval | Implemented |
| **M1** | **Cross-library `RuneOnly` refactors (`lib/geom3d`, `lib/geom2d`):** adaptive-exact `orient3d`/`insphere` (dyadic `IntInf`), `mat4` TRS/cols/transpose/normalMatrix/quatFromMat4, `boxSurfaceArea3`/`boxVolume3`/`triangleNormal3`/`triangleArea3`/`barycentric3`/`rayBox3`/watertight Woop `rayTriangle3`/Ericson `closestPointTriangle3`; `Geom2dMesh.triangulatePolygon` constrained earcut with holes; unit & QuickCheck tests | M0 | Implemented |
| **M2** | **`lib/mesh` foundation (`MeshError`, `MeshLimits`, `Mesh`, `PolyMesh`, `MeshPrim`):** `lib/mesh/{library.build,README.md}`, structured `SourcePos` errors, DoS caps, unboxed float64 `Mesh.t` + builder + MikkTSpace tangents + coord conversion, lossless quad/N-gon `PolyMesh.t` + earcut/MinArea triangulation, procedural primitives + 2D extrude/revolve/Bishop sweep | M1 | Implemented |
| **M3** | **Topological Half-Edge mesh (`HalfEdge`):** dense half-edge tables, $O(1)$ 1-ring circulation, boundary loops, Euler $\chi$/genus, manifold repair splitter, and link-condition-guarded Euler operators (`flipEdge`, `splitEdge`, `collapseEdge`, `splitFace`) | M2 | Implemented |
| **M4** | **Spatial acceleration & SDF queries (`MeshBvh`, `MeshSpatial`):** binned SAH & Morton LBVH, watertight ray cast/any/all, exact closest point, Jacobson generalized winding-number SDF, frustum/box/sphere culling, BVH-vs-BVH & self-intersections; balanced 3D KD-tree & adaptive Octree | M2 | Implemented |
| **M5** | **3D Convex Hull, 3D Delaunay, Alpha Shapes & GJK/EPA/SAT (`MeshHull`):** exact `orient3d` QuickHull, Bowyer–Watson 3D Delaunay tetrahedralization (`orient3d`/`insphere` + SoS), 3D alpha shapes, Welzl bounding sphere, DiTO-14/PCA OBB, GJK distance, EPA penetration manifold, SAT box-triangle & OBB-OBB | M1, M2, M4 | Implemented |
| **M6** | **Inspection, repair, mass properties & GPU optimization (`MeshRepair`, `MeshOpt`):** full topological/self-intersection report, spatial welding, consistent outward winding, Liepa minimum-dihedral hole filling, exact Mirtich/Eberly volume/centroid/inertia tensor; Forsyth vertex-cache, overdraw, fetch & GPU meshlets | M3, M4 | Implemented |
| **M7** | **Volumetric SDFs, Marching Cubes 33 & Dual Contouring (`MeshImplicit`):** regular SDF grids, analytical SDFs & smooth-min CSG, `meshToSdf`, Chernyaev/Lewiner topologically consistent Marching Cubes 33, Ju QEF Dual Contouring (`LinAlg.svd3x3`), and greedy binary voxel meshing | M4, M6 | Implemented |
| **M8** | **Exact Corefinement CSG & Watertight Plane Slicing (`MeshCsg`):** BVH broadphase + exact `Rational.t`/`orient3d` intersection segments + 2D CDT coplanar retriangulation + exact generalized winding-number classification (`Union`/`Intersection`/`Difference`/`Xor`/`corefine`), N-ary `csg_expr`, watertight earcut-capped plane slicing, plus `VoxelSdf` fallback | M1, M4, M6, M7 | Implemented |
| **M9** | **Decimation, subdivision, isotropic remeshing & smoothing (`MeshRemesh`):** Garland–Heckbert QEM (boundary + attribute quadrics + foldover check), Loop, Catmull–Clark (`PolyMesh.t`), $\sqrt{3}$, Midpoint, Botsch–Kobbelt isotropic remeshing with BVH reprojection, uniform/cotangent/Taubin/Desbrun implicit/bilateral smoothing | M3, M4, M6 | Implemented |
| **M10** | **Discrete differential geometry & UV parameterization (`MeshDiffGeom`, `MeshParam`):** cotangent Laplace–Beltrami (`SparseLinAlg`), Gauss–Bonnet Gaussian/mean/principal curvatures, Crane Heat Method geodesics (`solveSparseSym`), Dijkstra geodesics (`lib/graph`), spectral eigenmodes (`symEigenSmallest`), Dirichlet harmonic fields; Tutte, LSCM, automatic crease/cut-graph seams, skyline atlas packing & distortion metrics | M3, M6 | Implemented |
| **M11** | **Point clouds, surface reconstruction & ICP (`MeshPointCloud`):** point-cloud containers, uniform surface sampling, voxel/statistical/radius filtering, k-NN PCA normals + Hoppe MST orientation, Ball-Pivoting, Screened Poisson reconstruction (`SparseLinAlg.solveCg` + Marching Cubes), Point-to-Point (`kabschAlign`) & Point-to-Plane ICP | M4, M5, M7 | Implemented |
| **M12** | **3D Scene Graph, PBR Materials, Skinning, Animation & REPL (`MeshScene`, `MeshRepl`):** glTF 2.0-complete image-free scene hierarchy, PBR + Khronos extension descriptors, cameras, punctual lights, CPU linear-blend skinning & morph targets, Step/Linear/CubicSpline keyframe animations, flattening, and `MeshRepl` (`REPL_LIBS` pretty-printers + `tests/repl/library_mesh.{in,expected}`) | M2, M4, M6, M11 | Implemented |
| **M13** | **`lib/mesh/io` core formats (`MeshStl`, `MeshObj`, `MeshPly`, `MeshOff`):** `lib/mesh/io/{library.build,README.md}`, ASCII/binary + $O(1)$ streaming STL (VisCAM colors, strict ASCII/binary sniffing), OBJ + PBR MTL + sandboxed resolver, ASCII/binary LE/BE + $O(1)$ streaming PLY (generic lossless document + mesh + point cloud), OFF/COFF/NOFF | M2, M6, M11, M12 | Implemented |
| **M14** | **`lib/mesh/io` 3MF package codec (`Mesh3mf`):** Core 1.3 + Materials & Properties + Production over `lib/zip` + `lib/xml` with unit conversion, build-item transforms, and ZIP-bomb/XXE defenses | M12, M13 | Implemented |
| **M15** | **`lib/mesh/io` mesh compression codecs (`MeshOptCodec`, `MeshDraco`):** pure-SML `EXT_meshopt_compression` (vertex/index/sequence + octahedral/quaternion/exp filters) AND pure-SML Google Draco v2.2 `.drc` / `KHR_draco_mesh_compression` decode & encode (rANS 8/16, standard & valence EdgeBreaker CLERS, quantization, octahedral normals, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction, KD-tree point clouds) | M2, M6, M11 | Implemented |
| **M16** | **`lib/mesh/io` complete glTF 2.0 / GLB & dispatcher (`MeshGltf`, `MeshFormat`):** full glTF 2.0/GLB reader/validator/writer, all component types & sparse accessors, PNG/JPEG textures, all Khronos extensions + `EXT_meshopt_compression` + `KHR_draco_mesh_compression`, and auto-detecting `MeshFormat` with transparent `.gz`/`.zst` | M12, M13, M14, M15 | Implemented |
| **M17** | **`lib/mesh/draw` vector bridge & diagnostic sheets (`MeshDrawTheme`, `MeshDraw`):** `lib/mesh/draw/{library.build,README.md}`, 6 curated themes, `Draw3d` conversion, scalar-field colormaps, wireframe/boundary/non-manifold/normal/BVH/OBB/point-cloud overlays, auto-orbit & 4-view cameras, `VizFigure` sheets, and `runedoc` `Figure:` gallery blocks | M4, M5, M6, M10, M12 | Implemented |
| **M18** | **`lib/mesh/draw` PBR software rasterizer & BVH ray tracer (`MeshRender`):** perspective-correct UV/normal/tangent rasterizer, mipmapped bilinear/trilinear texture sampling, normal maps, GGX Cook–Torrance BRDF, punctual lights + hemisphere IBL, MSAA, ACES/AgX/Reinhard tonemapping, debug modes, deterministic BVH ray tracer (soft shadows, AO, reflections), and turntable/animation frame sequences | M4, M12, M17 | Implemented |
| **M19** | **Unit, QuickCheck property suites & `-O2 --count` benchmarks (`tests/lib/mesh*`):** comprehensive mathematical/topological/codec/rendering unit & QuickCheck tests (Gauss–Bonnet, divergence theorem, exact CSG volume identities, round-trips across all 9 formats, Draco/meshopt bit-exactness, PBR energy conservation) + deterministic `-O2 --count` benchmarks | M2–M18 | Implemented |
| **M20** | **16 MiB fixed-heap bomb-bound & streaming proof (`lib/mesh/@bomb-bound`):** `tests/runner/mesh-bomb-bound.sml` proving 12+ adversarial bombs rejected pre-allocation and 100k+ triangle streaming STL & PLY processed inside 16 MiB fixed heap | M13–M16, M19 | Implemented |
| **M21** | **3-tier external differential conformance runner (`bin/rune-external meshconf`):** `tests/runner/meshconf.sml` wired into `external-main.sml` & `Makefile` verifying offline KATs (`--no-oracle`), live `trimesh`/`scipy`, `assimp`, `manifold3d`/`pymeshlab`/`CGAL`, Khronos `gltf_validator`, Google `draco_encoder`/`draco_decoder` (`--require-oracles`), plus `--gltf-corpus`, `--thingi-corpus`, `--draco-corpus` hooks | M19, M20 | Implemented |
| **M22** | **6 `RuneOnly` examples (`examples/mesh/`), `runedoc` docs & gallery (`ARTIFACT_LIBS`), CI/Repo wiring & final sign-off:** wire `Makefile`, `AGENTS.md`, `components.tsv`, `tools.sml`, `exampleprojects.sml`, `external-main.sml`, `make docs && make check-docs`, `bin/rune-test`, `test-repl`, `lib/mesh/@bomb-bound`, and `bin/rune-external meshconf` | M20, M21 | Implemented |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions (D1-D11)"]
  M1["M1: lib/geom3d (orient3d/insphere/TRS/rayTri) & lib/geom2d (earcut)"]
  M2["M2: MeshError, MeshLimits, Mesh, PolyMesh, MeshPrim"]
  M3["M3: HalfEdge (1-ring & Euler ops)"]
  M4["M4: MeshBvh (SAH/LBVH/SDF) & MeshSpatial (KD-tree/Octree)"]
  M5["M5: MeshHull (ConvexHull, Delaunay3D, AlphaShape, GJK/EPA)"]
  M6["M6: MeshRepair (Liepa/Mirtich) & MeshOpt (Forsyth/Meshlets)"]
  M7["M7: MeshImplicit (SDF, Marching Cubes 33, QEF Dual Contouring)"]
  M8["M8: MeshCsg (Exact Corefine CSG, Plane Slice, VoxelSdf)"]
  M9["M9: MeshRemesh (QEM, Loop/Catmull-Clark, Isotropic, Smooth)"]
  M10["M10: MeshDiffGeom (Laplacian/Heat) & MeshParam (LSCM/Atlas)"]
  M11["M11: MeshPointCloud (PCA/MST, BPA, Screened Poisson, ICP)"]
  M12["M12: MeshScene (glTF Scene/PBR/Skin/Anim) & MeshRepl"]
  M13["M13: MeshStl, MeshObj, MeshPly, MeshOff"]
  M14["M14: Mesh3mf (ZIP/XML 3MF 1.3)"]
  M15["M15: MeshOptCodec & MeshDraco (Decode & Encode)"]
  M16["M16: MeshGltf (glTF 2.0/GLB + KHR Exts) & MeshFormat"]
  M17["M17: MeshDrawTheme & MeshDraw (Draw3d/VizFigure/Gallery)"]
  M18["M18: MeshRender (PBR Rasterizer & BVH Ray Tracer)"]
  M19["M19: Unit, QuickCheck & -O2 --count Benchmarks"]
  M20["M20: 16 MiB @bomb-bound & Streaming Proof"]
  M21["M21: bin/rune-external meshconf (3-Tier Differential Oracles)"]
  M22["M22: 6 Examples, runedoc Docs, ARTIFACT_LIBS & Final Sign-Off"]

  M0 --> M1 --> M2
  M2 --> M3
  M2 --> M4
  M4 --> M5
  M3 --> M6
  M4 --> M6
  M6 --> M7
  M7 --> M8
  M6 --> M9
  M3 --> M10
  M6 --> M10
  M5 --> M11
  M7 --> M11
  M6 --> M12
  M11 --> M12
  M12 --> M13 --> M14
  M11 --> M15
  M14 --> M16
  M15 --> M16
  M10 --> M17
  M12 --> M17 --> M18
  M8 --> M19
  M9 --> M19
  M16 --> M19
  M18 --> M19
  M19 --> M20 --> M21 --> M22
```

---

## Cross-Library Audit & Refactoring Matrix (`M1`)

Both target libraries (`lib/geom3d` and `lib/geom2d`) are already `RuneOnly` (excluded from `rune.plan` and `libhosts.sml`), so `M1` introduces zero compiler bootstrap or cross-host churn while eliminating geometric duplication across Rune's graphics, GIS, chemistry, CAD, and physics libraries:

| Target Library | Files Touched | Additions / Refactors | Downstream Beneficiaries |
|---|---|---|---|
| **`lib/geom3d`** | `geom3d_sig.sml`, `geom3d.sml`, `tests/lib/geom3d/*` | Adaptive-exact `orient3d` and `insphere` (Shewchuk floating-point error filter + exact dyadic `IntInf` fallback, mirroring `Geom2dMesh.orient2d`/`incircle`); 4x4 matrix construction/decomposition (`fromCols4`, `toCols4`, `transpose4`, `det4`, `mat4Compose`, `mat4Decompose`, `normalMatrix4`, `quatFromMat4`); 3D primitive geometry & intersections (`boxSurfaceArea3`, `boxVolume3`, `triangleNormal3`, `triangleArea3`, `barycentric3`, `rayBox3`, watertight Woop 2013 `rayTriangle3`, Ericson `closestPointTriangle3`). | `lib/mesh`, `lib/mesh/io`, `lib/mesh/draw`, future `lib/cad`, `lib/physics`, `lib/gl`, `lib/vulkan`. |
| **`lib/geom2d`** | `geom2d_mesh_sig.sml`, `geom2d_mesh.sml`, `tests/lib/geom2d/*` | `Geom2dMesh.triangulatePolygon` — constrained earcut triangulation of simple 2D polygons with zero or more holes using exact `orient2d` bridge-stitching and reflex-ear verification. | `lib/mesh` (`PolyMesh.toMesh`, `MeshPrim.extrude2d`, `MeshCsg.splitByPlane` caps), `lib/gis`, `lib/draw`, future `lib/cad`. |

### `M1` Verbatim Signature Additions

#### Additions to `lib/geom3d/geom3d_sig.sml` (`GEOM3D`)

```sml
  (* ---- Adaptive-exact 3D geometric predicates ---- *)

  (* `orient3d (a, b, c, d)` returns the signed 6x volume `det(a - d, b - d, c - d)`.

     Positive when `d` lies below the oriented plane `(a, b, c)` (looking from `d`, `(a, b, c)` appears counter-clockwise),
     negative when above, and `0.0` when coplanar, using an adaptive floating-point filter with exact dyadic `IntInf` fallback. *)
  val orient3d : point3 * point3 * point3 * point3 -> real

  (* `insphere (a, b, c, d, e)` tests whether `e` lies inside the circumsphere of tetrahedron `(a, b, c, d)`.

     For positively oriented `(a, b, c, d)` (`orient3d (a, b, c, d) > 0`), positive means strictly inside,
     negative outside, and `0.0` cospherical, with exact dyadic `IntInf` fallback on near-zero cases. *)
  val insphere : point3 * point3 * point3 * point3 * point3 -> real

  (* ---- 4x4 matrix construction, decomposition, and normal transforms ---- *)

  (* `fromCols4 cols` builds a column-major `mat4` from 16 column-major entries (OpenGL / glTF layout).

     Raises: `Domain` if `Vector.length cols <> 16`. *)
  val fromCols4 : real vector -> mat4

  (* `toCols4 m` extracts the 16 column-major entries of `m` (OpenGL / glTF layout). *)
  val toCols4 : mat4 -> real vector

  (* `transpose4 m` returns the transpose of 4x4 matrix `m`. *)
  val transpose4 : mat4 -> mat4

  (* `det4 m` returns the determinant of 4x4 matrix `m`. *)
  val det4 : mat4 -> real

  (* `mat4Compose {translation, rotation, scale}` builds `T * R * S` with `rotation` normalized. *)
  val mat4Compose : {translation : vec3, rotation : quat, scale : vec3} -> mat4

  (* `mat4Decompose m` decomposes affine TRS matrix `m` into `{translation, rotation, scale}`, or `NONE` if singular or projective. *)
  val mat4Decompose : mat4 -> {translation : vec3, rotation : quat, scale : vec3} option

  (* `normalMatrix4 m` computes the inverse-transpose of the upper-left 3x3 linear part of `m`, or `NONE` if singular. *)
  val normalMatrix4 : mat4 -> mat4 option

  (* `quatFromMat4 m` extracts a unit quaternion from the orthonormalized upper-left 3x3 rotation part of `m`. *)
  val quatFromMat4 : mat4 -> quat

  (* ---- 3D primitive geometry and ray/closest-point queries ---- *)

  (* `boxSurfaceArea3 b` returns the surface area `2 * (dx*dy + dy*dz + dz*dx)` of `b`. *)
  val boxSurfaceArea3 : box3 -> real

  (* `boxVolume3 b` returns the volume `(maxX - minX) * (maxY - minY) * (maxZ - minZ)` of `b`. *)
  val boxVolume3 : box3 -> real

  (* `triangleNormal3 (a, b, c)` returns the unnormalized right-handed normal `(b - a) x (c - a)`. *)
  val triangleNormal3 : point3 * point3 * point3 -> vec3

  (* `triangleArea3 (a, b, c)` returns the non-negative area `0.5 * ||(b - a) x (c - a)||`. *)
  val triangleArea3 : point3 * point3 * point3 -> real

  (* `barycentric3 ((a, b, c), p)` computes barycentric coordinates `(u, v, w)` of `p` with respect to `(a, b, c)` (`u + v + w = 1`). *)
  val barycentric3 : (point3 * point3 * point3) * point3 -> real * real * real

  (* `rayBox3 (ray, box, (tMin, tMax))` intersects `ray` against `box` within `[tMin, tMax]`, returning `SOME (tEnter, tExit)` or `NONE`. *)
  val rayBox3 : ray3 * box3 * (real * real) -> (real * real) option

  (* `rayTriangle3 cfg` performs watertight Woop (2013) ray-triangle intersection within `[tMin, tMax]`.

     Returns `SOME {t, u, v, frontFace}` where hit point is `(1 - u - v) * v0 + u * v1 + v * v2`, or `NONE` on miss. *)
  val rayTriangle3 : {
    ray : ray3,
    v0 : point3,
    v1 : point3,
    v2 : point3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> {t : real, u : real, v : real, frontFace : bool} option

  (* `closestPointTriangle3 ((a, b, c), p)` returns the exact closest point on triangle `(a, b, c)` to `p`, its barycentrics, and squared distance. *)
  val closestPointTriangle3 : (point3 * point3 * point3) * point3 -> {
    point : point3,
    bary : real * real * real,
    distSq : real
  }
```

#### Addition to `lib/geom2d/geom2d_mesh_sig.sml` (`GEOM2D_MESH`)

```sml
  (* `triangulatePolygon poly` triangulates a simple polygon with zero or more holes via constrained earcut using exact `orient2d`.

     Returns vertex positions `points` and counter-clockwise triangle index triples `triangles`. *)
  val triangulatePolygon : polygon_with_holes -> {
    points : Geom2d.point vector,
    triangles : (int * int * int) vector
  }
```

---

## Comparative Study & Ecosystem Parity Matrix

Every Ubuntu `CAP-A076` and upstream 3D mesh ecosystem equivalent maps cleanly onto a single canonical Rune module across `lib/mesh`, `lib/mesh/io`, and `lib/mesh/draw`:

| Rune Library & Module | Primary Capabilities | Ubuntu / Upstream Equivalents |
|---|---|---|
| `lib/mesh` — `Mesh`, `PolyMesh` | Dense unboxed `RealVector` triangle meshes, quad/N-gon meshes, MikkTSpace tangents, coordinate conversion, morph targets, skinning attrs | `trimesh.Trimesh`, `libassimp` `aiMesh`, `libigl` `(V, F)`, `OpenSceneGraph` `osg::Geometry` |
| `lib/mesh` — `HalfEdge` | Dense topological half-edge mesh, 1-ring circulation, boundary loops, Euler $\chi$/genus, link-condition Euler operators | `CGAL::Surface_mesh`, `OpenMesh`, `geometry-central` `ManifoldSurfaceMesh` |
| `lib/mesh` — `MeshPrim` | Watertight primitives, Platonic solids, quad meshes, 2D extrude, lathe revolve, Bishop-frame sweep | `trimesh.creation`, `Open3D` `TriangleMesh.create_*`, `three.js` geometries |
| `lib/mesh` — `MeshBvh`, `MeshSpatial` | Binned SAH & Morton LBVH, watertight Woop ray-triangle, closest point, Jacobson winding-number SDF, BVH overlap, 3D KD-tree, adaptive Octree | `libembree-dev` (`rtcIntersect1`, `rtcPointQuery`), `parry3d` `Qbvh`, `CGAL::AABB_tree`, `scipy.spatial.KDTree` |
| `lib/mesh` — `MeshHull` | Exact 3D QuickHull, Bowyer–Watson 3D Delaunay tetrahedralization, 3D alpha shapes, Welzl sphere, OBB, GJK/EPA/SAT | `CGAL::convex_hull_3`, `CGAL::Delaunay_triangulation_3`, `CGAL::Alpha_shape_3`, `parry3d` GJK/EPA, `scipy.spatial.{ConvexHull,Delaunay}` |
| `lib/mesh` — `MeshRepair`, `MeshOpt` | Manifold/watertight/self-intersection inspection, welding, outward winding, Liepa hole filling, Mirtich–Eberly inertia; Forsyth cache, overdraw, fetch, meshlets | `pymeshlab` repair, `CGAL::Polygon_mesh_processing`, `trimesh.repair`, `meshoptimizer` (`meshopt_optimizeVertexCache`, `meshopt_buildMeshlets`) |
| `lib/mesh` — `MeshImplicit` | Analytical SDFs & smooth CSG, `meshToSdf`, Chernyaev/Lewiner Marching Cubes 33, Ju QEF Dual Contouring, greedy voxelization | `skimage.measure.marching_cubes`, `OpenVDB` meshing, `libigl` marching cubes, Dual Contouring |
| `lib/mesh` — `MeshCsg` | Exact rational/`orient3d` corefinement + 2D CDT + generalized winding-number CSG (`Union`/`Intersection`/`Difference`/`Xor`/`corefine`), watertight plane slicing, SDF fallback | `CGAL::Polygon_mesh_processing::corefine_and_compute_boolean_operations`, `Manifold`, `libigl::copyleft::cgal::mesh_boolean` |
| `lib/mesh` — `MeshRemesh` | Garland–Heckbert QEM decimation, Loop / Catmull–Clark / $\sqrt{3}$ / Midpoint subdivision, Botsch–Kobbelt isotropic remeshing, Laplacian/Taubin/implicit/bilateral smoothing | `CGAL` `edge_collapse` & `isotropic_remeshing`, `OpenSubdiv`, `pymeshlab` quadric decimation, `trimesh.smoothing` |
| `lib/mesh` — `MeshDiffGeom`, `MeshParam` | Cotangent Laplace–Beltrami, Gauss–Bonnet curvature, Crane Heat Method geodesics, spectral eigenmodes; Tutte, LSCM, automatic seams & skyline atlas packing | `libigl` (`cotmatrix`, `heat_geodesics`, `lscm`), `geometry-central`, `xatlas` |
| `lib/mesh` — `MeshPointCloud` | Point-cloud containers, PCA+MST normals, voxel/SOR/ROR filters, Ball-Pivoting, Screened Poisson reconstruction, Point-to-Point & Point-to-Plane ICP | `Open3D` `PointCloud` / `registration_icp`, `CGAL` Poisson/BPA, `PCL` |
| `lib/mesh` — `MeshScene`, `MeshRepl` | Image-free glTF 2.0 scene graph, PBR + Khronos extension materials, cameras, lights, CPU linear-blend skinning, Step/Linear/CubicSpline animations, REPL pretty-printers | `libassimp` `aiScene`, `libopenscenegraph-dev`, `tinygltf` / Rust `gltf` |
| `lib/mesh/io` — `MeshStl`, `MeshObj`, `MeshPly`, `MeshOff`, `Mesh3mf` | ASCII/binary + $O(1)$ streaming STL (VisCAM) & PLY, OBJ/MTL PBR + sandboxed resolvers, OFF/COFF/NOFF, 3MF Core 1.3 (`lib/zip` + `lib/xml`) | `numpy-stl`, `node-three-stl-loader`, Rust `tobj`, `rply`/`tinyply`, `lib3mf`, `libassimp-dev` |
| `lib/mesh/io` — `MeshOptCodec`, `MeshDraco`, `MeshGltf`, `MeshFormat` | Bit-exact `EXT_meshopt_compression`, pure-SML Google Draco v2.2 `.drc` & `KHR_draco_mesh_compression` decode/encode, complete glTF 2.0/GLB + Khronos extensions + PNG/JPEG textures, auto-detect + `.gz`/`.zst` | `libdraco-dev`, `meshoptimizer` codec, Khronos `gltf-validator`, `cgltf`, Rust `gltf` |
| `lib/mesh/draw` — `MeshDrawTheme`, `MeshDraw`, `MeshRender` | `Draw3d` vector/SVG/PDF bridge, `VizFigure` 4-view & comparison sheets, diagnostic overlays, `runedoc` SVG gallery, pure-SML glTF 2.0 GGX PBR software rasterizer & deterministic BVH ray tracer | `r-cran-rgl`, `pyrender`, `three.js` `WebGLRenderer`, `trimesh.scene`, `pbrt` / `Embree` ray-tracing |

---

## Detailed Technical Architecture & Algorithmic Specifications

### 1. Coordinate System, Winding, UV & Numeric Precision Contracts

- **Internal precision:** All geometric positions, normals, tangents, UVs, and transforms in `lib/mesh` use 64-bit IEEE-754 `real` stored in flat unboxed `RealVector.vector` arrays (`3 * V` positions/normals, `4 * V` tangents/colors/weights, `2 * V` UVs), eliminating per-vertex tuple/record allocation overhead while matching `Geom3d` float64 precision. Binary codecs (`MeshStl`, `MeshPly`, `MeshGltf`, `MeshDraco`) pack/unpack float32/float16/normalized integers cleanly via `BinaryFloat` and `Binary`.
- **Canonical right-handed convention:** `MeshPrim` and `MeshScene` default to right-handed Y-up (`YUpRightHanded`: `+X` right, `+Y` up, `+Z` toward viewer, counter-clockwise front-face winding), matching glTF 2.0 and OpenGL. Format readers **never silently permute axes** on STL/OBJ/PLY/OFF/3MF load; callers explicitly invoke `Mesh.convertCoordinateSystem {from, to}` when converting between CAD/3D-printing Z-up (`ZUpRightHanded`) and rendering Y-up (`YUpRightHanded`).
- **UV origin convention:** `Mesh.texcoords0`/`texcoords1` follow glTF 2.0 (`V = 0` at top of texture image, `V = 1` at bottom); `MeshObj` exposes explicit `flipV` (defaulting to `false` for raw lossless round-trip, or `true` when rendering OBJ textures in glTF/image space).
- **Exact geometric predicates (`M1`):** `Geom3d.orient3d` and `Geom3d.insphere` use a Shewchuk-style floating-point error bound filter so >99.9% of calls finish in ~15–40 IEEE-754 flops, escalating seamlessly to exact dyadic `IntInf` arithmetic (identical to `Geom2dMesh.orient2d`/`incircle`) only when the determinant falls inside the rounding error envelope.

### 2. Exact Corefinement & Mesh-Arrangement CSG (`MeshCsg`)

Naive floating-point BSP CSG fails catastrophically on coplanar faces, touching solids, and grazing edges. `MeshCsg.ExactCorefine` implements the Zhou et al. (2016) / Cherchi et al. (2020) / CGAL corefinement architecture in pure SML:

1. **Broadphase (`MeshBvh.intersectBvh`):** Compute all overlapping triangle pairs `(tA, tB)` between meshes $A$ and $B$ (and detect self-intersections if present). Enforce `#maxCsgTriangles limits` before allocation.
2. **Exact Intersection Graph (`Geom3d.orient3d` + `Rational.t`):** Classify every triangle-triangle pair symbolically via exact `orient3d`. Compute segment-triangle and coplanar edge-edge intersection points in exact `Rational.t` coordinates $(x, y, z) \in \mathbb{Q}^3$ deduplicated in a canonical exact vertex map — guaranteeing that two faces sharing an intersection edge generate the **exact same vertex ID** (zero cracks, zero T-junctions).
3. **Constrained 2D Retriangulation:** Project each intersected triangle along its dominant normal axis (strictly sign-preserving via exact 2D `orient2d` on rational coordinates), insert all intersection vertices and constrained segments, and perform exact Constrained Delaunay Triangulation (CDT) so every shared boundary edge is conformed identically on both operands.
4. **Patch Decomposition & Exact Classification:** Group triangles separated only by non-intersection edges into maximal surface patches. Classify each patch once against the opposing solid using exact generalized winding number / symbolic ray-casting with Simulation-of-Simplicity perturbation (handling coincident coplanar faces cleanly by comparing normal agreement: same-orientation coplanar kept once in `Union`/`Intersection`, dropped in `Difference`/`Xor`; opposite-orientation coplanar dropped in `Union`/`Intersection`, kept in `Difference`).
5. **Output Reconstruction:** Snap exact rational vertices back to float64 (`RealVector.vector`), weld coincident vertices, orient outward, and strip degenerate zero-area slivers while preserving manifoldness.
6. **Dirty-Soup Fallback (`VoxelSdf`):** When callers pass open, noisy, or non-manifold polygon soups (such as raw photogrammetry scans), `VoxelSdf {resolution, dualContour}` evaluates `MeshImplicit.meshToSdf` on each operand, combines the SDF grids via `min`/`max`, and extracts a guaranteed watertight result via Marching Cubes 33 or QEF Dual Contouring.

### 3. Pure-SML Mesh Compression (`MeshOptCodec` & `MeshDraco`)

- **`MeshOptCodec` (`EXT_meshopt_compression`):** Implements the complete meshoptimizer v0/v1 specification bit-for-bit:
  - `ModeAttributes`: 64-vertex blocks with byte-plane transposition, zigzag delta coding, 2-bit per-4-byte bit-width headers (`0/2/4/8` bits), and version 1 XOR/delta selection.
  - `ModeTriangles`: 16-entry edge FIFO + 16-entry vertex FIFO + 4-bit code nibbles + high-watermark `next` vertex prediction (`0xE0`–`0xEF` escape codes + varint deltas).
  - `ModeIndices`: delta/zigzag sequence coding.
  - Reversible filters: `FilterOctahedral` (unit-vector octahedral quantization), `FilterQuaternion` (3-component + 2-bit max-index quaternion packing), and `FilterExponential` (shared 8-bit exponent + 24-bit mantissa).
- **`MeshDraco` (Google Draco v2.2 `.drc` & `KHR_draco_mesh_compression`):**
  - Header parser/emitter (`"DRACO"`, major `2`, minor `2`, geometry kind, encoder method, metadata flag).
  - Entropy engines: 8-bit and 16-bit precision rANS (asymmetric numeral systems) with static/adaptive symbol tables, tagged/raw bit-length symbol coding, direct bit packing, and `Leb128` varints.
  - Connectivity: complete **EdgeBreaker** decoder & encoder (standard `C`/`L`/`E`/`R`/`S` 1-bit/3-bit topology stream + valence-mode context-adaptive rANS symbol coding, split/merge hole stack, deterministic corner-table reconstruction preserving vertex traversal order) plus sequential connectivity.
  - Attribute decoding & encoding: quantization/dequantization, octahedral normal transform, `PredDifference`, `PredParallelogram`, `PredMultiParallelogram`, `PredConstrainedMultiParallelogram`, `PredTexCoordsPortable`, and `PredGeometricNormal`, plus integer KD-tree point-cloud coding (`MethodKdTree`).
  - Pre-allocation defense: validates `numFaces`, `numPoints`, `numEncodedSymbols`, and `numAttributes` against `MeshLimits.limits` before allocating corner tables or rANS frequency tables.

### 4. Differential Geometry, Parameterization & Surface Reconstruction

- **Cotangent Laplace–Beltrami (`MeshDiffGeom`):** Assembles symmetric positive-semidefinite cotangent weights $w_{ij} = \frac{1}{2}(\cot\alpha_{ij} + \cot\beta_{ij})$ into `SparseLinAlg.csr_mat` paired with Meyer et al. (2003) mixed Voronoi vertex areas $A_i$. Verifies the discrete Gauss–Bonnet theorem $\sum_i K_i A_i = 2\pi \chi$ to `< 1e-11`.
- **Heat Method Geodesics (`MeshDiffGeom`):** Implements Crane–Weischedel–Wardetzky (2013):
  1. Solve $(M + t L) u = \delta_S$ via `SparseLinAlg.solveSparseSym` (RCM $\text{LDL}^T$) with $t = \text{timeFactor} \cdot \bar{h}^2$.
  2. Compute normalized per-triangle negative gradient vector field $X = -\nabla u / \|\nabla u\|$.
  3. Compute integrated divergence $\nabla \cdot X$ and solve the Poisson system $L \phi = \nabla \cdot X$ via `SparseLinAlg.solveSparseSym`, shifting $\min_S \phi = 0$.
- **LSCM UV Unwrapping & Skyline Packing (`MeshParam`):** Cuts closed/high-genus surfaces into disk charts via dihedral crease clustering + spanning-tree cut graph, solves the sparse conformal least-squares system $A^T A x = b$ via `SparseLinAlg.solveSparseSym` (two extremal vertices pinned), verifies zero flipped triangles, and packs charts into `[0, 1]^2` with configurable pixel gutter padding via skyline bin packing.
- **Dual Contouring & Screened Poisson (`MeshImplicit`, `MeshPointCloud`):**
  - Dual Contouring solves each sign-changing voxel cell's 3x3 Quadric Error Function $\min_x \sum_k (n_k \cdot (x - p_k))^2$ using `LinAlg.svd3x3` with singular-value truncation (`svdThreshold`), clamping to the cell bounding box when degenerate — preserving razor-sharp box/cylinder/CSG creases!
  - Screened Poisson solves $(L + \alpha M_{\text{pts}}) \chi = \nabla \cdot V$ on a regular/adaptive grid via `SparseLinAlg.solveCg` (Jacobi/IC0 preconditioned CG), shifts the isovalue to the weighted sample average, and extracts the watertight surface via Marching Cubes 33.

### 5. Pure-SML glTF 2.0 PBR Software Rasterizer & BVH Ray Tracer (`MeshRender`)

- **Rasterizer:** Tile-binned edge-function triangle rasterizer with 4D homogeneous near-plane clipping, top-left fill tie-breaking rule (zero double-drawn seams), perspective-correct interpolation ($1/w$) of position, world normal, MikkTSpace tangent, UV0/UV1, and vertex color, mipmap level-of-detail estimation via screen-space UV partials $(\partial u/\partial x, \partial v/\partial y)$, bilinear/trilinear texture sampling respecting `wrapS`/`wrapT` and `KHR_texture_transform`, tangent-space normal perturbation, full glTF 2.0 Cook–Torrance microfacet PBR BRDF (Trowbridge–Reitz GGX NDF, Height-Correlated Smith GGX visibility, Schlick Fresnel, metallic-roughness energy conservation, clearcoat, sheen, emissive, `AlphaMask`, back-to-front sorted `AlphaBlend`), punctual directional/point/spot lights + hemisphere IBL, 1x/2x/4x MSAA, and ACES/AgX/Reinhard/Linear tonemapping into `Image.t` (`Rgba8` or linear HDR `Float32x4`).
- **Ray Tracer:** Deterministic (`Random.fromSeed`) BVH-accelerated Whitted + PBR ray tracer computing primary rays, hard/soft jittered area-light shadow rays (`MeshBvh.rayAnyHit`), cosine-weighted hemisphere Ambient Occlusion rays, recursive specular reflections up to `maxBounces`, and HDR tonemapping.

### 6. Sandboxed External URI & Path-Containment Security Contract

Following Rune's `lib/xml`, `lib/rdf`, and `lib/gis/io` security policy:
- All buffer/string decoders (`MeshObj.decode*`, `MeshGltf.decode*`, `MeshFormat.load*`) default to `denyExternal`, never touching the filesystem or network.
- `sandboxDirResolver baseDir` (used by `readFile`) canonicalizes relative paths, rejects absolute paths, null bytes, Windows drive prefixes, `..` escaping `baseDir`, and symlinks pointing outside `baseDir`.
- `Mesh3mf` validates ZIP entry counts, per-entry and total uncompressed sizes against `MeshLimits.limits` before inflating any XML stream, and disables external XML DTD/entity resolution.

---

## Library Build Manifests & Live-Verified Verbatim SML '97 Signatures (`31` Public Signatures, `433` `val`s)

Every `library.build` manifest and signature below was materialized and checked
live against this worktree's libraries (`RUNE_LINT=2 rune --basis-check` ->
`mesh`: `OK (540 files)`, `mesh/io`: `OK (855 files)`, `mesh/draw`: `OK (660
files)`, combined: `OK (915 files)`; `RUNE_LINT=2 rune --typecheck-only` ->
exit `0`, zero errors, zero warnings; strict doc-comment audit -> `31`
signatures, `433` `val`s, `0` issues, 100% 7-bit ASCII).

### `lib/mesh/library.build`

```sml
(* Pure Standard ML '97 3D polygonal meshes, half-edge topology, BVH/octree/KD-tree,
   3D convex hull and Delaunay tetrahedralization, GJK/EPA collision, exact CSG booleans,
   geometry processing, parameterization, implicit surface extraction, point clouds,
   and glTF-ready 3D scene graphs (docs/plans/lib/mesh.md).
   Rune-only (AGENTS.md). *)
requires
  collections binary unicode random rational geom2d geom3d math/float graph pretty source
end
exports (
  signature MESH_ERROR,       structure MeshError,
  signature MESH_LIMITS,      structure MeshLimits,
  signature MESH,             structure Mesh,
  signature POLY_MESH,        structure PolyMesh,
  signature HALF_EDGE,        structure HalfEdge,
  signature MESH_PRIM,        structure MeshPrim,
  signature MESH_BVH,         structure MeshBvh,
  signature MESH_SPATIAL,     structure MeshSpatial,
  signature MESH_HULL,        structure MeshHull,
  signature MESH_REPAIR,      structure MeshRepair,
  signature MESH_OPT,         structure MeshOpt,
  signature MESH_IMPLICIT,    structure MeshImplicit,
  signature MESH_CSG,         structure MeshCsg,
  signature MESH_REMESH,      structure MeshRemesh,
  signature MESH_DIFF_GEOM,   structure MeshDiffGeom,
  signature MESH_PARAM,       structure MeshParam,
  signature MESH_POINT_CLOUD, structure MeshPointCloud,
  signature MESH_SCENE,       structure MeshScene,
  signature MESH_REPL,        structure MeshRepl
)
annotate "demand" in
  mesh_error_sig.sml       mesh_error.sml
  mesh_limits_sig.sml      mesh_limits.sml
  mesh_sig.sml             mesh.sml
  poly_mesh_sig.sml        poly_mesh.sml
  half_edge_sig.sml        half_edge.sml
  mesh_prim_sig.sml        mesh_prim.sml
  mesh_bvh_sig.sml         mesh_bvh.sml
  mesh_spatial_sig.sml     mesh_spatial.sml
  mesh_hull_sig.sml        mesh_hull.sml
  mesh_repair_sig.sml      mesh_repair.sml
  mesh_opt_sig.sml         mesh_opt.sml
  mesh_implicit_sig.sml    mesh_implicit.sml
  mesh_csg_sig.sml         mesh_csg.sml
  mesh_remesh_sig.sml      mesh_remesh.sml
  mesh_diff_geom_sig.sml   mesh_diff_geom.sml
  mesh_param_sig.sml       mesh_param.sml
  mesh_point_cloud_sig.sml mesh_point_cloud.sml
  mesh_scene_sig.sml       mesh_scene.sml
  mesh_repl_sig.sml        mesh_repl.sml
end
```

### `lib/mesh/io/library.build`

```sml
(* Pure Standard ML '97 3D mesh and scene file format codecs: glTF 2.0 / GLB,
   OBJ/MTL, streaming ASCII/binary STL and PLY, OFF, 3MF, EXT_meshopt_compression,
   and Google Draco KHR_draco_mesh_compression (docs/plans/lib/mesh.md).
   Rune-only (AGENTS.md). *)
requires
  collections binary unicode encoding source pretty io compress zip json xml image png jpeg geom2d geom3d mesh
end
exports (
  signature MESH_STL,       structure MeshStl,
  signature MESH_OBJ,       structure MeshObj,
  signature MESH_PLY,       structure MeshPly,
  signature MESH_OFF,       structure MeshOff,
  signature MESH_3MF,       structure Mesh3mf,
  signature MESH_OPT_CODEC, structure MeshOptCodec,
  signature MESH_DRACO,     structure MeshDraco,
  signature MESH_GLTF,      structure MeshGltf,
  signature MESH_FORMAT,    structure MeshFormat
)
annotate "demand" in
  mesh_stl_sig.sml       mesh_stl.sml
  mesh_obj_sig.sml       mesh_obj.sml
  mesh_ply_sig.sml       mesh_ply.sml
  mesh_off_sig.sml       mesh_off.sml
  mesh_3mf_sig.sml       mesh_3mf.sml
  mesh_opt_codec_sig.sml mesh_opt_codec.sml
  mesh_draco_sig.sml     mesh_draco.sml
  mesh_gltf_sig.sml      mesh_gltf.sml
  mesh_format_sig.sml    mesh_format.sml
end
```

### `lib/mesh/draw/library.build`

```sml
(* Pure Standard ML '97 3D mesh visualization, Draw3d vector bridge, VizFigure
   inspection sheets, glTF 2.0 Metallic-Roughness PBR software rasterizer, and
   BVH shadow/AO ray tracer (docs/plans/lib/mesh.md).
   Rune-only (AGENTS.md). *)
requires
  collections random color geom2d geom3d font image draw viz pretty mesh
end
exports (
  signature MESH_DRAW_THEME, structure MeshDrawTheme,
  signature MESH_DRAW,       structure MeshDraw,
  signature MESH_RENDER,     structure MeshRender
)
annotate "demand" in
  mesh_draw_theme_sig.sml mesh_draw_theme.sml
  mesh_draw_sig.sml       mesh_draw.sml
  mesh_render_sig.sml     mesh_render.sml
end
```


### Part 1: `lib/mesh` Verbatim Signatures (19 Modules)

#### `lib/mesh/mesh_error_sig.sml` (`signature MESH_ERROR`, `structure MeshError`)

```sml
(* Structured diagnostic error categories, spans, and formatting for `lib/mesh`,
   `lib/mesh/io`, and `lib/mesh/draw`.

   Area: Graphics *)
signature MESH_ERROR =
sig
  (* ---- Types and exceptions ---- *)

  (* Structured error classification across geometry, topology, CSG, codecs, and rendering. *)
  datatype category =
      Syntax           (* Lexical or grammatical error in a text mesh or scene format. *)
    | Format           (* Structural violation of a binary or container mesh specification. *)
    | Topology         (* Invalid topological invariant such as inconsistent orientation or broken links. *)
    | NonManifold      (* Non-manifold edge, vertex, or face encountered where a manifold surface is required. *)
    | Degenerate       (* Degenerate geometry such as zero-area triangles, NaN/Inf coordinates, or singular transforms. *)
    | InvalidAttribute (* Mismatched attribute channel length, stride, component count, or normalization. *)
    | InvalidIndex     (* Vertex, face, material, node, skin, or buffer index out of range. *)
    | Unsupported      (* Unrecognized format version, extension, compression scheme, or pixel layout. *)
    | LimitExceeded    (* Pre-allocation or recursion budget exceeded under `MeshLimits.limits`. *)
    | Convergence      (* Iterative numerical solver or registration failed to converge. *)
    | CsgFailure       (* CSG arrangement or classification encountered an unrecoverable invalid input. *)
    | Compression      (* Corrupted or unsupported Draco, meshopt, zlib, or ZIP compressed bitstream. *)
    | ExternalRef      (* Blocked, missing, or path-traversing external buffer, MTL, or texture URI. *)
    | IoError          (* Underlying file or stream read/write error. *)

  (* Diagnostic payload carried by `MeshError`. *)
  type error = {
    category : category,
    code : string,
    message : string,
    span : SourcePos.span option
  }

  (* Unified exception raised by `lib/mesh`, `lib/mesh/io`, and `lib/mesh/draw`. *)
  exception MeshError of error

  (* ---- Formatting and helpers ---- *)

  (* `categoryToString cat` returns a canonical short ASCII label for `cat`. *)
  val categoryToString : category -> string

  (* `formatError err` renders `err` as a single human-readable diagnostic line. *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, err)` renders `err` with source excerpt and caret underline when `#span err` is present. *)
  val formatErrorWithSource : string * error -> string

  (* `fail (cat, code, msg)` raises `MeshError` with `span = NONE`. *)
  val fail : category * string * string -> 'a

  (* `failAt (cat, code, span, msg)` raises `MeshError` with `span = SOME span`. *)
  val failAt : category * string * SourcePos.span * string -> 'a
end
```

#### `lib/mesh/mesh_limits_sig.sml` (`signature MESH_LIMITS`, `structure MeshLimits`)

```sml
(* Pre-allocation, recursion, and algorithmic complexity budgets protecting
   parsers, CSG, voxelization, and compressed bitstream decoders against
   adversarial inputs and out-of-memory bombs.

   Area: Graphics *)
signature MESH_LIMITS =
sig
  (* ---- Types ---- *)

  (* Hard resource caps enforced before allocating buffers or expanding graphs. *)
  type limits = {
    maxVertices : int,
    maxTriangles : int,
    maxPolygons : int,
    maxPolygonArity : int,
    maxAttributes : int,
    maxMorphTargets : int,
    maxSceneNodes : int,
    maxSceneDepth : int,
    maxBuffers : int,
    maxBufferBytes : IntInf.int,
    maxDecompressedBytes : IntInf.int,
    maxTextureBytes : IntInf.int,
    maxZipEntries : int,
    maxDracoSymbols : int,
    maxBvhDepth : int,
    maxOctreeDepth : int,
    maxCsgTriangles : int,
    maxVoxelCells : int
  }

  (* ---- Preset budgets ---- *)

  (* Balanced default safety limits suitable for desktop and server asset processing. *)
  val default : limits

  (* Conservative limits intended for untrusted network or sandboxed uploads. *)
  val strict : limits

  (* Raised limits for large scientific, photogrammetry, or high-poly CAD meshes. *)
  val permissive : limits

  (* Unbounded limits (only bounded by host memory) for trusted local offline tools. *)
  val unlimited : limits

  (* ---- Pre-allocation guard helpers ---- *)

  (* `checkVertices (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxVertices lim`. *)
  val checkVertices : limits * int -> unit

  (* `checkTriangles (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxTriangles lim`. *)
  val checkTriangles : limits * int -> unit

  (* `checkPolygons (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxPolygons lim`. *)
  val checkPolygons : limits * int -> unit

  (* `checkPolygonArity (lim, arity)` raises `MeshError.LimitExceeded` if `arity < 3` or `arity > #maxPolygonArity lim`. *)
  val checkPolygonArity : limits * int -> unit

  (* `checkBufferBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxBufferBytes lim`. *)
  val checkBufferBytes : limits * IntInf.int -> unit

  (* `checkDecompressedBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxDecompressedBytes lim`. *)
  val checkDecompressedBytes : limits * IntInf.int -> unit

  (* `checkSceneDepth (lim, depth)` raises `MeshError.LimitExceeded` if `depth > #maxSceneDepth lim`. *)
  val checkSceneDepth : limits * int -> unit

  (* `checkVoxelCells (lim, nx, ny, nz)` checks overflow-safe `nx * ny * nz <= #maxVoxelCells lim`. *)
  val checkVoxelCells : limits * int * int * int -> unit

  (* `checkDracoSymbols (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxDracoSymbols lim`. *)
  val checkDracoSymbols : limits * int -> unit
end
```

#### `lib/mesh/mesh_sig.sml` (`signature MESH`, `structure Mesh`)

```sml
(* Immutable densely-indexed 3D triangle mesh representation backed by unboxed
   float64 `RealVector.vector` coordinate and attribute arrays, with MikkTSpace
   tangent generation, coordinate-system conversion, and functional builders.

   Area: Graphics *)
signature MESH =
sig
  (* ---- Types ---- *)

  (* An immutable validated indexed triangle mesh. *)
  type t

  (* Coordinate-system handedness and vertical axis convention. *)
  datatype coord_system =
      YUpRightHanded (* Right-handed `+X` right, `+Y` up, `+Z` toward viewer (glTF 2.0 / OpenGL default). *)
    | ZUpRightHanded (* Right-handed `+X` right, `+Y` forward, `+Z` up (STL / 3MF / CAD / Blender). *)
    | YUpLeftHanded  (* Left-handed `+X` right, `+Y` up, `+Z` into screen (DirectX / Unity). *)
    | ZUpLeftHanded  (* Left-handed `+X` forward, `+Y` right, `+Z` up (Unreal). *)

  (* Vertex-normal weighting and hard-edge crease strategy. *)
  datatype normal_mode =
      AreaWeighted        (* Weight incident face normals by triangle area (cross-product magnitude). *)
    | AngleWeighted       (* Weight incident face normals by interior corner angle (Thuermer-Wuethrich). *)
    | UniformWeighted     (* Equal unit-normal weight per incident triangle. *)
    | CreaseAngle of real (* Split vertices across edges whose dihedral angle exceeds threshold radians. *)

  (* Named morph-target delta channels matching glTF 2.0 morph targets. *)
  type morph_target = {
    name : string option,
    positionDeltas : RealVector.vector,
    normalDeltas : RealVector.vector option,
    tangentDeltas : RealVector.vector option
  }

  (* Custom per-vertex or per-triangle attribute payload (PLY / glTF `_CUSTOM`). *)
  datatype custom_attr =
      CustomReal of {components : int, data : RealVector.vector} (* Packed real scalars with `components >= 1` per element. *)
    | CustomInt of {components : int, data : int vector}         (* Packed integer scalars with `components >= 1` per element. *)

  (* Complete validated mesh construction record. *)
  type raw_mesh = {
    name : string option,
    positions : RealVector.vector,
    indices : int vector,
    normals : RealVector.vector option,
    tangents : RealVector.vector option,
    texcoords0 : RealVector.vector option,
    texcoords1 : RealVector.vector option,
    colors : RealVector.vector option,
    joints : int vector option,
    weights : RealVector.vector option,
    materialIds : int vector option,
    morphTargets : morph_target vector,
    customVertexAttrs : (string * custom_attr) list,
    customFaceAttrs : (string * custom_attr) list
  }

  (* Scoped mutable triangle-mesh accumulator for incremental construction. *)
  type builder

  (* ---- Construction and validation ---- *)

  (* The empty triangle mesh with zero vertices and zero triangles. *)
  val empty : t

  (* `fromRaw raw` validates lengths, finite coordinates, and index bounds, returning an immutable `t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute`, `InvalidIndex`, or `Degenerate`. *)
  val fromRaw : raw_mesh -> t

  (* `toRaw m` returns the immutable underlying packed buffers and metadata of `m`. *)
  val toRaw : t -> raw_mesh

  (* `fromPointsAndTriangles {positions, triangles}` builds a triangle mesh from `Geom3d.point3` and `(i, j, k)` vectors. *)
  val fromPointsAndTriangles : {
    positions : Geom3d.point3 vector,
    triangles : (int * int * int) vector
  } -> t

  (* `validate m` verifies all index bounds, channel lengths, finite coordinates, and unit normal/weight invariants. *)
  val validate : t -> unit

  (* `newBuilder ()` creates an empty incremental mesh builder. *)
  val newBuilder : unit -> builder

  (* `addVertex (b, p)` appends position `p` to `b` and returns its 0-based vertex index. *)
  val addVertex : builder * Geom3d.point3 -> int

  (* `addVertexFull b attr` appends a vertex with optional normal, UV0, and RGBA color, returning its index. *)
  val addVertexFull : builder -> {
    pos : Geom3d.point3,
    normal : Geom3d.vec3 option,
    uv0 : Geom2d.point option,
    color : (real * real * real * real) option
  } -> int

  (* `addTriangle (b, i0, i1, i2)` appends triangle `(i0, i1, i2)` with default material ID `0`. *)
  val addTriangle : builder * int * int * int -> unit

  (* `addTriangleMat (b, i0, i1, i2, matId)` appends triangle `(i0, i1, i2)` tagged with `matId`. *)
  val addTriangleMat : builder * int * int * int * int -> unit

  (* `finishBuilder name b` freezes `b` into a validated immutable `t`. *)
  val finishBuilder : string option -> builder -> t

  (* ---- Basic queries and element access ---- *)

  (* `name m` returns the optional name of `m`. *)
  val name : t -> string option

  (* `withName (m, name)` returns `m` with its optional name replaced. *)
  val withName : t * string option -> t

  (* `vertexCount m` returns the number of vertices `V` in `m`. *)
  val vertexCount : t -> int

  (* `triangleCount m` returns the number of triangles `T` in `m`. *)
  val triangleCount : t -> int

  (* `isEmpty m` is `true` when `triangleCount m = 0`. *)
  val isEmpty : t -> bool

  (* `positions m` returns the flat packed `3 * V` position array `[x0, y0, z0, ...]`. *)
  val positions : t -> RealVector.vector

  (* `indices m` returns the flat packed `3 * T` triangle vertex index array. *)
  val indices : t -> int vector

  (* `vertexPos (m, v)` returns vertex `v` as a `Geom3d.point3`. *)
  val vertexPos : t * int -> Geom3d.point3

  (* `triangleIndices (m, f)` returns `(i0, i1, i2)` for triangle `f`. *)
  val triangleIndices : t * int -> int * int * int

  (* `trianglePositions (m, f)` returns `(p0, p1, p2)` for triangle `f`. *)
  val trianglePositions : t * int -> Geom3d.point3 * Geom3d.point3 * Geom3d.point3

  (* `normals m` returns the optional flat packed `3 * V` unit vertex normal array. *)
  val normals : t -> RealVector.vector option

  (* `tangents m` returns the optional flat packed `4 * V` MikkTSpace tangent array `(tx, ty, tz, sign)`. *)
  val tangents : t -> RealVector.vector option

  (* `texcoords0 m` returns the optional flat packed `2 * V` primary UV array. *)
  val texcoords0 : t -> RealVector.vector option

  (* `texcoords1 m` returns the optional flat packed `2 * V` secondary UV array. *)
  val texcoords1 : t -> RealVector.vector option

  (* `colors m` returns the optional flat packed `4 * V` linear RGBA vertex color array. *)
  val colors : t -> RealVector.vector option

  (* `joints m` returns the optional flat packed `4 * V` skeletal joint index array. *)
  val joints : t -> int vector option

  (* `weights m` returns the optional flat packed `4 * V` skeletal blend weight array. *)
  val weights : t -> RealVector.vector option

  (* `materialIds m` returns the optional `T`-length per-triangle material index array. *)
  val materialIds : t -> int vector option

  (* `morphTargets m` returns the vector of morph targets attached to `m`. *)
  val morphTargets : t -> morph_target vector

  (* `customVertexAttr (m, key)` looks up named custom per-vertex attribute `key`. *)
  val customVertexAttr : t * string -> custom_attr option

  (* `customFaceAttr (m, key)` looks up named custom per-triangle attribute `key`. *)
  val customFaceAttr : t * string -> custom_attr option

  (* `bounds m` returns the tight axis-aligned `Geom3d.bbox3` of `m`. *)
  val bounds : t -> Geom3d.bbox3

  (* ---- Attribute updates, transforms, normals, and MikkTSpace tangents ---- *)

  (* `withNormals (m, ns)` replaces the vertex normal channel after length validation. *)
  val withNormals : t * RealVector.vector option -> t

  (* `withTangents (m, ts)` replaces the 4-component tangent channel after length validation. *)
  val withTangents : t * RealVector.vector option -> t

  (* `withTexcoords0 (m, uvs)` replaces the primary 2-component UV channel. *)
  val withTexcoords0 : t * RealVector.vector option -> t

  (* `withTexcoords1 (m, uvs)` replaces the secondary 2-component UV channel. *)
  val withTexcoords1 : t * RealVector.vector option -> t

  (* `withColors (m, cols)` replaces the 4-component linear RGBA vertex color channel. *)
  val withColors : t * RealVector.vector option -> t

  (* `withMaterialIds (m, ids)` replaces per-triangle material IDs. *)
  val withMaterialIds : t * int vector option -> t

  (* `withCustomVertexAttr (m, key, attr)` adds or replaces named custom vertex attribute `key`. *)
  val withCustomVertexAttr : t * string * custom_attr -> t

  (* `withCustomFaceAttr (m, key, attr)` adds or replaces named custom face attribute `key`. *)
  val withCustomFaceAttr : t * string * custom_attr -> t

  (* `transform (xform, m)` applies `xform` to positions, inverse-transpose normal matrix to normals/tangents, and flips winding if `det4 xform < 0`. *)
  val transform : Geom3d.mat4 * t -> t

  (* `convertCoordinateSystem {from, to} m` converts positions, normals, tangents, and winding between coordinate conventions. *)
  val convertCoordinateSystem : {from : coord_system, to : coord_system} -> t -> t

  (* `flipWinding m` swaps `(i1, i2)` in every triangle and negates vertex normals if present. *)
  val flipWinding : t -> t

  (* `flipV m` maps `v -> 1.0 - v` on `texcoords0` and `texcoords1` when present. *)
  val flipV : t -> t

  (* `computeFaceNormals m` returns one unit face normal per triangle (or `zeroVec3` for degenerate triangles). *)
  val computeFaceNormals : t -> Geom3d.vec3 vector

  (* `computeVertexNormals mode m` computes vertex normals using `mode`, splitting hard crease vertices when `CreaseAngle` is selected. *)
  val computeVertexNormals : normal_mode -> t -> t

  (* `computeTangents m` generates glTF 2.0 / MikkTSpace 4-component vertex tangents `(tx, ty, tz, sign)` from positions, normals, and `texcoords0`.

     Computes angle-weighted vertex normals first if `normals m = NONE`; raises `InvalidAttribute` if `texcoords0 m = NONE`. *)
  val computeTangents : t -> t

  (* ---- Merging and partitioning ---- *)

  (* `merge meshes` concatenates `meshes` into one `t`, intersecting present attribute channels cleanly. *)
  val merge : t list -> t

  (* `extractSubmesh (m, triIndices)` extracts a compact submesh containing only the selected triangles and referenced vertices. *)
  val extractSubmesh : t * int vector -> t

  (* `splitByMaterial m` partitions `m` into `(materialId, submesh)` pairs sorted by `materialId`. *)
  val splitByMaterial : t -> (int * t) list
end
```

#### `lib/mesh/poly_mesh_sig.sml` (`signature POLY_MESH`, `structure PolyMesh`)

```sml
(* Lossless general polygonal mesh representation preserving triangles, quads,
   and arbitrary N-gons with split per-corner attribute indices (OBJ, PLY, OFF,
   Catmull-Clark subdivision) and deterministic earcut/fan triangulation.

   Area: Graphics *)
signature POLY_MESH =
sig
  (* ---- Types ---- *)

  (* An immutable general polygonal mesh with CSR face offsets and split corner indices. *)
  type t

  (* Triangulation strategy used by `toMesh`. *)
  datatype triangulate_mode =
      Earcut  (* Constrained 2D earcut via `Geom2dMesh.triangulatePolygon` projected onto Newell plane (handles concave N-gons). *)
    | Fan     (* Fast triangle fan anchored at corner 0 (exact for convex faces). *)
    | MinArea (* Optimal minimum-area dynamic programming triangulation for polygons up to 64 vertices, Earcut fallback above. *)

  (* Raw polygonal mesh construction record with split position/normal/UV/color corner indices. *)
  type raw_poly = {
    name : string option,
    positions : RealVector.vector,
    normals : RealVector.vector option,
    texcoords : RealVector.vector option,
    colors : RealVector.vector option,
    faceOffsets : int vector,
    facePositions : int vector,
    faceNormals : int vector option,
    faceTexcoords : int vector option,
    faceColors : int vector option,
    faceMaterialIds : int vector option,
    faceSmoothingGroups : int vector option
  }

  (* ---- Construction and inspection ---- *)

  (* The empty polygonal mesh with zero vertices and zero faces. *)
  val empty : t

  (* `fromRaw raw` validates CSR offsets, polygon arities (`>= 3`), and split index bounds. *)
  val fromRaw : raw_poly -> t

  (* `toRaw pm` returns the underlying CSR polygonal representation of `pm`. *)
  val toRaw : t -> raw_poly

  (* `fromMesh m` wraps triangle mesh `m` losslessly as a 3-gon `PolyMesh.t`. *)
  val fromMesh : Mesh.t -> t

  (* `toMesh mode pm` triangulates every polygon using `mode` and unifies split corner attributes into an indexed `Mesh.t`. *)
  val toMesh : triangulate_mode -> t -> Mesh.t

  (* `vertexCount pm` returns the number of unique position vertices in `pm`. *)
  val vertexCount : t -> int

  (* `faceCount pm` returns the number of polygonal faces in `pm`. *)
  val faceCount : t -> int

  (* `cornerCount pm` returns the total number of face corners across all faces. *)
  val cornerCount : t -> int

  (* `faceArity (pm, f)` returns the number of vertices of face `f`. *)
  val faceArity : t * int -> int

  (* `faceVertexIndices (pm, f)` returns the ordered position indices around face `f`. *)
  val faceVertexIndices : t * int -> int vector

  (* `faceNormal (pm, f)` computes the unit Newell plane normal of polygonal face `f`. *)
  val faceNormal : t * int -> Geom3d.vec3

  (* `isPureTriangles pm` is `true` iff every face has arity 3. *)
  val isPureTriangles : t -> bool

  (* `isPureQuads pm` is `true` iff every face has arity 4. *)
  val isPureQuads : t -> bool

  (* `bounds pm` returns the tight `Geom3d.bbox3` enclosing all positions of `pm`. *)
  val bounds : t -> Geom3d.bbox3

  (* `transform (xform, pm)` transforms positions and normals by `xform`, reversing face winding when `det4 xform < 0`. *)
  val transform : Geom3d.mat4 * t -> t
end
```

#### `lib/mesh/half_edge_sig.sml` (`signature HALF_EDGE`, `structure HalfEdge`)

```sml
(* Dense array-indexed topological half-edge surface mesh supporting O(1)
   1-ring adjacency circulation, boundary-loop traversal, manifold validation,
   and link-condition-guarded Euler operators.

   Area: Graphics *)
signature HALF_EDGE =
sig
  (* ---- Types ---- *)

  (* Dense topological half-edge mesh with explicit boundary half-edges (`face = ~1`). *)
  type t

  (* Opaque 0-based vertex identifier. *)
  type vert_id = int

  (* Opaque 0-based half-edge identifier. *)
  type halfedge_id = int

  (* Opaque 0-based undirected edge identifier. *)
  type edge_id = int

  (* Opaque 0-based face identifier (`~1` marks exterior boundary half-edges). *)
  type face_id = int

  (* Report returned when converting an arbitrary polygon soup to a manifold half-edge mesh. *)
  type build_report = {
    mesh : t,
    nonManifoldEdges : (int * int) list,
    nonManifoldVertices : int list,
    flippedFaces : int
  }

  (* ---- Construction and conversion ---- *)

  (* `fromMesh m` builds a half-edge mesh from oriented manifold triangle mesh `m`.

     Raises: `MeshError.NonManifold` or `MeshError.Topology` if `m` contains non-manifold edges/vertices or incompatible winding. *)
  val fromMesh : Mesh.t -> t

  (* `fromPolyMesh pm` builds a half-edge mesh from an oriented manifold general polygon mesh `pm`. *)
  val fromPolyMesh : PolyMesh.t -> t

  (* `fromMeshRepair m` constructs a manifold half-edge mesh by splitting non-manifold edges/vertices and re-orienting faces, returning diagnostics. *)
  val fromMeshRepair : Mesh.t -> build_report

  (* `toMesh he` exports `he` to an indexed triangle `Mesh.t` (triangulating non-triangle faces via earcut). *)
  val toMesh : t -> Mesh.t

  (* `toPolyMesh he` exports `he` losslessly to a `PolyMesh.t` preserving all quad and N-gon faces. *)
  val toPolyMesh : t -> PolyMesh.t

  (* ---- Counts and O(1) navigation ---- *)

  (* `vertexCount he` returns the number of live vertices. *)
  val vertexCount : t -> int

  (* `halfEdgeCount he` returns the number of live directed half-edges (including boundary half-edges). *)
  val halfEdgeCount : t -> int

  (* `edgeCount he` returns the number of live undirected edges. *)
  val edgeCount : t -> int

  (* `faceCount he` returns the number of live interior faces. *)
  val faceCount : t -> int

  (* `position (he, v)` returns the 3D position of vertex `v`. *)
  val position : t * vert_id -> Geom3d.point3

  (* `setPosition (he, v, p)` returns an updated `t` with vertex `v` moved to `p`. *)
  val setPosition : t * vert_id * Geom3d.point3 -> t

  (* `origin (he, h)` returns the source vertex of half-edge `h`. *)
  val origin : t * halfedge_id -> vert_id

  (* `target (he, h)` returns the destination vertex of half-edge `h`. *)
  val target : t * halfedge_id -> vert_id

  (* `next (he, h)` returns the next half-edge around the face or boundary loop of `h`. *)
  val next : t * halfedge_id -> halfedge_id

  (* `prev (he, h)` returns the previous half-edge around the face or boundary loop of `h`. *)
  val prev : t * halfedge_id -> halfedge_id

  (* `twin (he, h)` returns the oppositely oriented mate half-edge of `h`. *)
  val twin : t * halfedge_id -> halfedge_id

  (* `face (he, h)` returns `SOME f` for an interior half-edge or `NONE` for a boundary half-edge. *)
  val face : t * halfedge_id -> face_id option

  (* `edge (he, h)` returns the undirected edge owning half-edge `h`. *)
  val edge : t * halfedge_id -> edge_id

  (* `vertexHalfEdge (he, v)` returns an outgoing half-edge from `v` (boundary outgoing if `v` lies on a boundary), or `NONE` if isolated. *)
  val vertexHalfEdge : t * vert_id -> halfedge_id option

  (* `faceHalfEdge (he, f)` returns one half-edge on the boundary of face `f`. *)
  val faceHalfEdge : t * face_id -> halfedge_id

  (* `edgeHalfEdges (he, e)` returns the twin pair `(h0, h1)` of undirected edge `e`. *)
  val edgeHalfEdges : t * edge_id -> halfedge_id * halfedge_id

  (* ---- 1-ring circulation and topological invariants ---- *)

  (* `isBoundaryHalfEdge (he, h)` is `true` iff `face (he, h) = NONE`. *)
  val isBoundaryHalfEdge : t * halfedge_id -> bool

  (* `isBoundaryEdge (he, e)` is `true` iff either half-edge of `e` is on the boundary. *)
  val isBoundaryEdge : t * edge_id -> bool

  (* `isBoundaryVertex (he, v)` is `true` iff `v` lies on at least one boundary edge. *)
  val isBoundaryVertex : t * vert_id -> bool

  (* `vertexOutgoing (he, v)` returns all outgoing half-edges of `v` in counter-clockwise fan order. *)
  val vertexOutgoing : t * vert_id -> halfedge_id list

  (* `vertexNeighbors (he, v)` returns all 1-ring neighbor vertices of `v` in counter-clockwise order. *)
  val vertexNeighbors : t * vert_id -> vert_id list

  (* `vertexFaces (he, v)` returns all incident interior faces around `v` in counter-clockwise order. *)
  val vertexFaces : t * vert_id -> face_id list

  (* `vertexValence (he, v)` returns the degree (number of incident edges) of `v`. *)
  val vertexValence : t * vert_id -> int

  (* `faceHalfEdges (he, f)` returns the ordered cycle of half-edges around face `f`. *)
  val faceHalfEdges : t * face_id -> halfedge_id list

  (* `faceVertices (he, f)` returns the ordered cycle of vertices around face `f`. *)
  val faceVertices : t * face_id -> vert_id list

  (* `boundaryLoops he` returns every closed boundary loop as an ordered list of boundary half-edges. *)
  val boundaryLoops : t -> halfedge_id list list

  (* `isClosed he` is `true` iff `he` has zero boundary edges. *)
  val isClosed : t -> bool

  (* `eulerCharacteristic he` returns `V - E + F`. *)
  val eulerCharacteristic : t -> int

  (* `genus he` returns the topological genus of a single closed connected orientable surface, or `NONE` if open or multi-component. *)
  val genus : t -> int option

  (* `verifyInvariants he` checks twin involution, `next`/`prev` inverse, face cycle closure, and vertex fan consistency. *)
  val verifyInvariants : t -> unit

  (* ---- Link-condition-guarded Euler operators ---- *)

  (* `canFlipEdge (he, e)` is `true` iff `e` is an interior edge between two triangles whose opposite vertices are not already connected. *)
  val canFlipEdge : t * edge_id -> bool

  (* `flipEdge (he, e)` performs a counter-clockwise diagonal flip on triangle-pair edge `e`. *)
  val flipEdge : t * edge_id -> t

  (* `splitEdge (he, e, pos)` inserts a new vertex at `pos` splitting edge `e` and its adjacent triangles, returning `(he', newVert)`. *)
  val splitEdge : t * edge_id * Geom3d.point3 -> t * vert_id

  (* `canCollapseEdge (he, e)` tests the manifold link condition for safely collapsing triangle edge `e`. *)
  val canCollapseEdge : t * edge_id -> bool

  (* `collapseEdge (he, e, newPos)` collapses edge `e` to a single vertex at `newPos`, returning `(he', keptVert)`. *)
  val collapseEdge : t * edge_id * Geom3d.point3 -> t * vert_id

  (* `splitFace (he, f, pos)` inserts a center vertex at `pos` splitting face `f` into triangles, returning `(he', newVert)`. *)
  val splitFace : t * face_id * Geom3d.point3 -> t * vert_id
end
```

#### `lib/mesh/mesh_prim_sig.sml` (`signature MESH_PRIM`, `structure MeshPrim`)

```sml
(* Procedural 3D primitive mesh generators, Platonic solids, quad meshes,
   and 2D-to-3D extrusion, lathe revolution, and sweep constructors with
   analytical normals and clean UV parameterizations.

   Area: Graphics *)
signature MESH_PRIM =
sig
  (* ---- Types ---- *)

  (* The five regular convex Platonic solids. *)
  datatype platonic_solid =
      Tetrahedron  (* 4 equilateral triangle faces, 4 vertices. *)
    | Cube         (* 6 square faces (12 triangles), 8 logical corners. *)
    | Octahedron   (* 8 equilateral triangle faces, 6 vertices. *)
    | Dodecahedron (* 12 regular pentagon faces (36 triangles), 20 vertices. *)
    | Icosahedron  (* 20 equilateral triangle faces, 12 vertices. *)

  (* Sweep frame propagation strategy along a 3D spine curve. *)
  datatype sweep_frame =
      BishopFrame (* Rotation-minimizing parallel transport frame (twist-free). *)
    | FrenetFrame (* Classical Frenet-Serret `(T, N, B)` frame with fallback at inflections. *)

  (* ---- Standard watertight 3D primitives ---- *)

  (* `box {width, height, depth}` creates a centered outward-oriented box with face normals and per-face UVs. *)
  val box : {width : real, height : real, depth : real} -> Mesh.t

  (* `boxSubdivided {width, height, depth, segX, segY, segZ}` creates a subdivided box grid. *)
  val boxSubdivided : {
    width : real, height : real, depth : real,
    segX : int, segY : int, segZ : int
  } -> Mesh.t

  (* `uvSphere {radius, slices, stacks}` creates a latitude-longitude sphere with smooth normals and equirectangular UVs. *)
  val uvSphere : {radius : real, slices : int, stacks : int} -> Mesh.t

  (* `icoSphere {radius, subdivisions}` creates a geodesically subdivided icosahedron sphere with uniform triangle area. *)
  val icoSphere : {radius : real, subdivisions : int} -> Mesh.t

  (* `cylinder {radiusBottom, radiusTop, height, slices, stacks, capped}` creates a Y-axis cylinder or frustum with optional end caps. *)
  val cylinder : {
    radiusBottom : real,
    radiusTop : real,
    height : real,
    slices : int,
    stacks : int,
    capped : bool
  } -> Mesh.t

  (* `cone {radius, height, slices, capped}` creates a Y-axis cone of base `radius` and `height`. *)
  val cone : {radius : real, height : real, slices : int, capped : bool} -> Mesh.t

  (* `capsule {radius, cylinderHeight, slices, hemiStacks}` creates a watertight hemispherical-capped capsule along the Y axis. *)
  val capsule : {
    radius : real,
    cylinderHeight : real,
    slices : int,
    hemiStacks : int
  } -> Mesh.t

  (* `torus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a watertight genus-1 torus in the XZ plane. *)
  val torus : {
    majorRadius : real,
    minorRadius : real,
    majorSegments : int,
    minorSegments : int
  } -> Mesh.t

  (* `plane {width, depth, segX, segZ}` creates a horizontal XZ grid plane facing `+Y`. *)
  val plane : {width : real, depth : real, segX : int, segZ : int} -> Mesh.t

  (* `platonic {solid, radius}` creates the specified Platonic solid inscribed in a sphere of `radius`. *)
  val platonic : {solid : platonic_solid, radius : real} -> Mesh.t

  (* ---- Quad PolyMesh primitives (for Catmull-Clark subdivision) ---- *)

  (* `polyBox {width, height, depth}` creates a pure-quad 6-face `PolyMesh.t` cube/box. *)
  val polyBox : {width : real, height : real, depth : real} -> PolyMesh.t

  (* `polyTorus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a pure-quad `PolyMesh.t` torus. *)
  val polyTorus : {
    majorRadius : real,
    minorRadius : real,
    majorSegments : int,
    minorSegments : int
  } -> PolyMesh.t

  (* ---- Constructive 2D-to-3D generators ---- *)

  (* `extrude2d cfg` extrudes a 2D polygon with holes along `+Z` by `depth`, with optional end caps and bevel chamfer. *)
  val extrude2d : {
    polygon : Geom2dMesh.polygon_with_holes,
    depth : real,
    bevelSize : real,
    bevelSegments : int,
    capped : bool
  } -> Mesh.t

  (* `revolve2d cfg` revolves a 2D profile `(r, y)` around the Y axis over `angleRad` (`2*pi` for closed lathe) in `segments` steps. *)
  val revolve2d : {
    profile : Geom2d.point vector,
    segments : int,
    angleRad : real,
    weldPoles : bool
  } -> Mesh.t

  (* `sweepPolyline cfg` sweeps a closed 2D cross-section along a 3D spine polyline using `frame`. *)
  val sweepPolyline : {
    profile : Geom2d.point vector,
    spine : Geom3d.point3 vector,
    closedSpine : bool,
    frame : sweep_frame,
    capped : bool
  } -> Mesh.t
end
```

#### `lib/mesh/mesh_bvh_sig.sml` (`signature MESH_BVH`, `structure MeshBvh`)

```sml
(* Surface Area Heuristic (SAH) and Morton LBVH Bounding Volume Hierarchy for
   watertight ray-triangle intersection, closest-point queries, generalized
   winding-number signed distance, frustum culling, and BVH-vs-BVH overlap.

   Area: Graphics *)
signature MESH_BVH =
sig
  (* ---- Types ---- *)

  (* An immutable cache-friendly flat-array BVH over a triangle `Mesh.t`. *)
  type t

  (* BVH construction strategy. *)
  datatype build_mode =
      BinnedSah of {buckets : int, maxLeafSize : int} (* High-quality binned Surface Area Heuristic builder. *)
    | LbvhMorton of {maxLeafSize : int}               (* Fast 30-bit Morton Z-order linear BVH builder. *)

  (* Diagnostic statistics of a compiled BVH tree. *)
  type bvh_stats = {
    triangleCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepth : int,
    sahCost : real
  }

  (* Detailed watertight ray-triangle intersection hit record. *)
  type ray_hit = {
    triIndex : int,
    t : real,
    u : real,
    v : real,
    point : Geom3d.point3,
    geometricNormal : Geom3d.vec3,
    shadingNormal : Geom3d.vec3,
    frontFace : bool
  }

  (* Detailed closest-point query result on a triangle mesh. *)
  type closest_hit = {
    triIndex : int,
    point : Geom3d.point3,
    bary : real * real * real,
    dist : real,
    normal : Geom3d.vec3
  }

  (* ---- Construction and inspection ---- *)

  (* Default binned SAH build configuration (`buckets = 16`, `maxLeafSize = 4`). *)
  val defaultMode : build_mode

  (* `build mode m` constructs a BVH over triangle mesh `m` using `mode`. *)
  val build : build_mode -> Mesh.t -> t

  (* `buildWithLimits limits mode m` constructs a BVH enforcing `MeshLimits.limits`. *)
  val buildWithLimits : MeshLimits.limits -> build_mode -> Mesh.t -> t

  (* `mesh bvh` returns the underlying `Mesh.t` indexed by `bvh`. *)
  val mesh : t -> Mesh.t

  (* `bounds bvh` returns the root `Geom3d.bbox3` of `bvh`. *)
  val bounds : t -> Geom3d.bbox3

  (* `stats bvh` returns node, leaf, depth, and SAH cost metrics of `bvh`. *)
  val stats : t -> bvh_stats

  (* `nodeBoxes {maxDepth} bvh` returns `(depth, box3)` pairs up to `maxDepth` for diagnostic visualization. *)
  val nodeBoxes : {maxDepth : int} -> t -> (int * Geom3d.box3) list

  (* ---- Watertight ray queries ---- *)

  (* `rayCast cfg bvh` returns the nearest watertight ray-triangle hit within `[tMin, tMax]`, or `NONE`. *)
  val rayCast : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> ray_hit option

  (* `rayAnyHit cfg bvh` tests whether any triangle intersects `ray` within `[tMin, tMax]` with early termination. *)
  val rayAnyHit : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> bool

  (* `rayAllHits cfg bvh` returns all ray-triangle intersections within `[tMin, tMax]`, sorted by ascending `t`. *)
  val rayAllHits : {
    ray : Geom3d.ray3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> t -> ray_hit list

  (* ---- Distance, generalized winding number, and signed distance ---- *)

  (* `closestPoint (bvh, p)` finds the globally closest point on the mesh surface to `p`, or `NONE` if empty. *)
  val closestPoint : t * Geom3d.point3 -> closest_hit option

  (* `closestPointWithin (bvh, p, maxDist)` finds the closest point within `maxDist`, pruning distant branches. *)
  val closestPointWithin : t * Geom3d.point3 * real -> closest_hit option

  (* `windingNumber (bvh, p)` evaluates the exact Jacobson et al. (2013) solid-angle generalized winding number at `p`.

     Equals `+1.0` inside a watertight outward-oriented solid, `0.0` outside, and degrades gracefully on open/noisy meshes. *)
  val windingNumber : t * Geom3d.point3 -> real

  (* `signedDistance (bvh, p)` computes signed distance (negative inside, positive outside) using closest point + generalized winding number. *)
  val signedDistance : t * Geom3d.point3 -> real

  (* `pointInMesh (bvh, p)` returns `true` iff `windingNumber (bvh, p) >= 0.5`. *)
  val pointInMesh : t * Geom3d.point3 -> bool

  (* ---- Spatial range queries and triangle-triangle overlap ---- *)

  (* `queryBox (bvh, box)` returns sorted indices of all triangles whose bounding boxes overlap `box`. *)
  val queryBox : t * Geom3d.box3 -> int list

  (* `querySphere (bvh, center, radius)` returns indices of all triangles within `radius` of `center`. *)
  val querySphere : t * Geom3d.point3 * real -> int list

  (* `queryFrustum (bvh, viewProj)` returns indices of triangles whose bounds intersect the 6 homogeneous frustum planes of `viewProj`. *)
  val queryFrustum : t * Geom3d.mat4 -> int list

  (* `intersectBvh {bvhA, bvhB, bToA}` returns all intersecting triangle index pairs `(triA, triB)` where `bvhB` is transformed by `bToA`. *)
  val intersectBvh : {bvhA : t, bvhB : t, bToA : Geom3d.mat4} -> (int * int) list

  (* `selfIntersections bvh` finds all non-adjacent intersecting triangle pairs `(i, j)` (`i < j`) within `bvh`. *)
  val selfIntersections : t -> (int * int) list
end
```

#### `lib/mesh/mesh_spatial_sig.sml` (`signature MESH_SPATIAL`, `structure MeshSpatial`)

```sml
(* 3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D
   octree for hierarchical spatial partitioning of points and triangles.

   Area: Graphics *)
signature MESH_SPATIAL =
sig
  (* ---- Types ---- *)

  (* An immutable balanced 3D KD-tree indexing `(id, point3)` records. *)
  type kdtree

  (* An immutable adaptive 3D octree indexing `(id, box3)` or point entries. *)
  type octree

  (* Octree build parameters. *)
  type octree_config = {
    maxDepth : int,
    leafCapacity : int,
    padEps : real
  }

  (* Summary statistics of a built octree. *)
  type octree_stats = {
    itemCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepthReached : int
  }

  (* ---- 3D KD-Tree ---- *)

  (* `buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` pairs. *)
  val buildKdTree : (int * Geom3d.point3) vector -> kdtree

  (* `kdSize tree` returns the number of indexed points in `tree`. *)
  val kdSize : kdtree -> int

  (* `kdBounds tree` returns the tight `Geom3d.bbox3` of all points in `tree`. *)
  val kdBounds : kdtree -> Geom3d.bbox3

  (* `kdNearest (tree, p)` returns `SOME (id, dist)` for the closest point to `p`, or `NONE` if empty. *)
  val kdNearest : kdtree * Geom3d.point3 -> (int * real) option

  (* `kdNearestK (tree, p, k)` returns up to `k` nearest `(id, dist)` pairs sorted by ascending distance. *)
  val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list

  (* `kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with `dist <= radius`, sorted by ascending distance. *)
  val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list

  (* `kdQueryBox (tree, box)` returns the caller IDs of all points inside or on `box`. *)
  val kdQueryBox : kdtree * Geom3d.box3 -> int list

  (* ---- Adaptive 3D Octree ---- *)

  (* Default octree configuration (`maxDepth = 10`, `leafCapacity = 16`, `padEps = 1.0e~6`). *)
  val defaultOctreeConfig : octree_config

  (* `buildPointOctree cfg pts` builds an adaptive octree over `(id, point3)` entries. *)
  val buildPointOctree : octree_config -> (int * Geom3d.point3) vector -> octree

  (* `buildBoxOctree cfg items` builds an adaptive octree over `(id, box3)` entries. *)
  val buildBoxOctree : octree_config -> (int * Geom3d.box3) vector -> octree

  (* `buildMeshOctree cfg m` builds an adaptive octree indexing all triangles of `m`. *)
  val buildMeshOctree : octree_config -> Mesh.t -> octree

  (* `octreeBounds oct` returns the root `Geom3d.bbox3` of `oct`. *)
  val octreeBounds : octree -> Geom3d.bbox3

  (* `octreeStats oct` returns node, leaf, and depth statistics of `oct`. *)
  val octreeStats : octree -> octree_stats

  (* `octreeLeafBoxes oct` returns `(depth, box3)` for every non-empty octree leaf cell. *)
  val octreeLeafBoxes : octree -> (int * Geom3d.box3) list

  (* `octreeQueryBox (oct, box)` returns deduplicated sorted item IDs overlapping `box`. *)
  val octreeQueryBox : octree * Geom3d.box3 -> int list

  (* `octreeQuerySphere (oct, center, radius)` returns deduplicated sorted item IDs whose cells/bounds overlap the sphere. *)
  val octreeQuerySphere : octree * Geom3d.point3 * real -> int list

  (* `octreeQueryRay (oct, ray, (tMin, tMax))` returns candidate item IDs in leaf cells intersected by `ray`. *)
  val octreeQueryRay : octree * Geom3d.ray3 * (real * real) -> int list
end
```

#### `lib/mesh/mesh_hull_sig.sml` (`signature MESH_HULL`, `structure MeshHull`)

```sml
(* Exact 3D convex hull, 3D Bowyer-Watson Delaunay tetrahedralization, 3D alpha
   shapes, minimum bounding spheres, oriented bounding boxes (OBB), and
   GJK/EPA/SAT convex collision queries powered by adaptive-exact `orient3d`
   and `insphere`.

   Area: Graphics *)
signature MESH_HULL =
sig
  (* ---- Types ---- *)

  (* 3D convex hull result pairing outward-oriented `Mesh.t` with input vertex indices. *)
  type convex_hull = {
    mesh : Mesh.t,
    inputVertexIndices : int vector,
    volume : real,
    surfaceArea : real
  }

  (* 3D Delaunay tetrahedralization mesh with positively oriented tetrahedra `(i, j, k, l)`. *)
  type tet_mesh = {
    points : Geom3d.point3 vector,
    tetrahedra : (int * int * int * int) vector,
    boundaryTriangles : (int * int * int) vector
  }

  (* Bounding sphere defined by center and non-negative radius. *)
  type bounding_sphere = {
    center : Geom3d.point3,
    radius : real
  }

  (* Oriented bounding box defined by center, orthonormal local axes, and non-negative half-extents. *)
  type obb = {
    center : Geom3d.point3,
    axisX : Geom3d.vec3,
    axisY : Geom3d.vec3,
    axisZ : Geom3d.vec3,
    halfExtents : Geom3d.vec3
  }

  (* GJK closest-feature distance result between two convex point sets. *)
  type gjk_result = {
    intersecting : bool,
    distance : real,
    pointA : Geom3d.point3,
    pointB : Geom3d.point3
  }

  (* EPA penetration manifold result for two overlapping convex shapes. *)
  type epa_result = {
    penetrationDepth : real,
    normal : Geom3d.vec3,
    contactA : Geom3d.point3,
    contactB : Geom3d.point3
  }

  (* ---- 3D Convex Hull, Delaunay Tetrahedralization, and Alpha Shapes ---- *)

  (* `convexHull pts` computes the exact 3D convex hull of `pts` using QuickHull with `Geom3d.orient3d`.

     Raises: `MeshError.Degenerate` if fewer than 4 non-coplanar points exist. *)
  val convexHull : Geom3d.point3 vector -> convex_hull

  (* `convexHullMesh m` computes the exact 3D convex hull of the vertices of `m`. *)
  val convexHullMesh : Mesh.t -> convex_hull

  (* `delaunay3d pts` computes the exact Bowyer-Watson 3D Delaunay tetrahedralization of `pts`.

     Uses `Geom3d.orient3d` and `Geom3d.insphere` with Simulation-of-Simplicity perturbation for cospherical degeneracies. *)
  val delaunay3d : Geom3d.point3 vector -> tet_mesh

  (* `alphaShape {alpha} pts` extracts the watertight 3D alpha-shape boundary `Mesh.t` from `delaunay3d pts` keeping tetrahedra with circumradius `<= alpha`. *)
  val alphaShape : {alpha : real} -> Geom3d.point3 vector -> Mesh.t

  (* `alphaShapeFromTets {alpha} tets` extracts the boundary `Mesh.t` directly from a precomputed `tet_mesh`. *)
  val alphaShapeFromTets : {alpha : real} -> tet_mesh -> Mesh.t

  (* ---- Bounding volumes ---- *)

  (* `minBoundingSphere seed pts` computes the exact minimum enclosing sphere via randomized Welzl's algorithm.

     Returns `NONE` if `pts` is empty. *)
  val minBoundingSphere : Word64.word -> Geom3d.point3 vector -> bounding_sphere option

  (* `orientedBoundingBox pts` computes a tight oriented bounding box via convex hull + DiTO-14 / PCA refinement.

     Returns `NONE` if `pts` is empty. *)
  val orientedBoundingBox : Geom3d.point3 vector -> obb option

  (* `obbCorners box` returns the 8 world-space corner points of `box`. *)
  val obbCorners : obb -> Geom3d.point3 vector

  (* `obbToMesh box` converts `box` into a watertight 12-triangle `Mesh.t`. *)
  val obbToMesh : obb -> Mesh.t

  (* ---- GJK / EPA / SAT convex collision detection ---- *)

  (* `gjkDistance cfg` computes exact Euclidean distance and closest witness points between convex point sets `vertsA` (transformed by `xformA`) and `vertsB` (`xformB`). *)
  val gjkDistance : {
    vertsA : Geom3d.point3 vector,
    xformA : Geom3d.mat4,
    vertsB : Geom3d.point3 vector,
    xformB : Geom3d.mat4
  } -> gjk_result

  (* `gjkEpa cfg` runs GJK followed by Expanding Polytope Algorithm (EPA) returning `SOME epa_result` when intersecting, or `NONE` when disjoint. *)
  val gjkEpa : {
    vertsA : Geom3d.point3 vector,
    xformA : Geom3d.mat4,
    vertsB : Geom3d.point3 vector,
    xformB : Geom3d.mat4
  } -> epa_result option

  (* `satBoxTriangle (box, (a, b, c))` performs exact Akenine-Moeller 13-axis Separating Axis Theorem overlap test between `box` and triangle `(a, b, c)`. *)
  val satBoxTriangle : Geom3d.box3 * (Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -> bool

  (* `satObbObb (a, b)` performs the exact 15-axis Separating Axis Theorem overlap test between two OBBs. *)
  val satObbObb : obb * obb -> bool
end
```

#### `lib/mesh/mesh_repair_sig.sml` (`signature MESH_REPAIR`, `structure MeshRepair`)

```sml
(* Topological inspection, mesh repair, vertex welding, consistent winding
   orientation, Liepa minimum-dihedral hole filling, and exact Mirtich/Eberly
   polyhedral mass and inertia tensor properties.

   Area: Graphics *)
signature MESH_REPAIR =
sig
  (* ---- Types ---- *)

  (* Comprehensive topological and geometric health report produced by `inspect`. *)
  type mesh_report = {
    vertexCount : int,
    triangleCount : int,
    edgeCount : int,
    connectedComponents : int,
    boundaryEdges : int,
    boundaryLoops : int,
    nonManifoldEdges : int,
    nonManifoldVertices : int,
    degenerateTriangles : int,
    duplicateTriangles : int,
    unreferencedVertices : int,
    selfIntersections : int option,
    eulerCharacteristic : int,
    genus : int option,
    isManifold : bool,
    isWatertight : bool,
    isConsistentlyOriented : bool
  }

  (* Exact closed-form polyhedral volume, centroid, and inertia tensor properties. *)
  type mass_properties = {
    surfaceArea : real,
    signedVolume : real,
    centerOfMass : Geom3d.point3,
    inertiaOrigin : LinAlg.mat,
    inertiaCentroid : LinAlg.mat,
    principalMoments : real * real * real,
    principalAxes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3
  }

  (* Configuration for the one-shot `repair` pipeline. *)
  type repair_options = {
    weldTolerance : real option,
    removeDegenerates : bool,
    removeDuplicates : bool,
    removeUnreferenced : bool,
    fixWinding : bool,
    orientOutward : bool,
    fillHolesMaxEdges : int option,
    fairFilledHoles : bool
  }

  (* ---- Inspection and mass properties ---- *)

  (* `inspect {checkSelfIntersections} m` analyzes topology, boundaries, manifoldness, degeneracies, and optional BVH self-intersections. *)
  val inspect : {checkSelfIntersections : bool} -> Mesh.t -> mesh_report

  (* `surfaceArea m` returns the total non-negative surface area of all triangles in `m`. *)
  val surfaceArea : Mesh.t -> real

  (* `signedVolume m` computes the signed enclosed volume of `m` via the divergence theorem (exact for watertight meshes). *)
  val signedVolume : Mesh.t -> real

  (* `massProperties {density} m` computes exact Mirtich/Eberly surface area, signed volume, center of mass, 3x3 inertia tensors, and principal axes. *)
  val massProperties : {density : real} -> Mesh.t -> mass_properties

  (* ---- Repair operations ---- *)

  (* Default repair configuration (weld `1e~9`, remove degenerates/duplicates/unreferenced, fix winding outward, fill holes up to 64 edges). *)
  val defaultRepairOptions : repair_options

  (* `weldVertices {tolerance, preserveAttributes} m` merges coincident vertices within `tolerance` using `Geom3dSpatial`. *)
  val weldVertices : {tolerance : real, preserveAttributes : bool} -> Mesh.t -> Mesh.t

  (* `removeDegenerateFaces {areaEps} m` drops triangles with repeated vertex indices or area `<= areaEps`. *)
  val removeDegenerateFaces : {areaEps : real} -> Mesh.t -> Mesh.t

  (* `removeDuplicateFaces m` removes duplicate triangles sharing identical sorted vertex index triples. *)
  val removeDuplicateFaces : Mesh.t -> Mesh.t

  (* `removeUnreferencedVertices m` compacts `m` to retain only vertices referenced by at least one triangle. *)
  val removeUnreferencedVertices : Mesh.t -> Mesh.t

  (* `splitConnectedComponents m` decomposes `m` into face-connected component submeshes sorted by descending triangle count. *)
  val splitConnectedComponents : Mesh.t -> Mesh.t list

  (* `keepLargestComponent m` returns the face-connected component with the most triangles (or `Mesh.empty`). *)
  val keepLargestComponent : Mesh.t -> Mesh.t

  (* `fixWinding {orientOutward} m` establishes consistent face winding per connected component and flips closed components outward when `orientOutward` is true. *)
  val fixWinding : {orientOutward : bool} -> Mesh.t -> Mesh.t

  (* `fillHoles {maxHoleEdges, fair} m` triangulates open boundary loops up to `maxHoleEdges` via Liepa minimum-dihedral DP with optional fairing. *)
  val fillHoles : {maxHoleEdges : int, fair : bool} -> Mesh.t -> Mesh.t

  (* `repair opts m` executes the configured repair pipeline deterministically and returns the repaired mesh and post-repair report. *)
  val repair : repair_options -> Mesh.t -> {mesh : Mesh.t, report : mesh_report}
end
```

#### `lib/mesh/mesh_opt_sig.sml` (`signature MESH_OPT`, `structure MeshOpt`)

```sml
(* GPU-ready and storage mesh optimization algorithms: attribute-aware vertex
   reindexing, Forsyth post-transform vertex-cache optimization, overdraw
   reduction, linear vertex-fetch reordering, and spatial meshlet generation.

   Area: Graphics *)
signature MESH_OPT =
sig
  (* ---- Types ---- *)

  (* Post-transform vertex cache and fetch locality metrics. *)
  type cache_stats = {
    cacheSize : int,
    verticesTransformed : int,
    acmr : real,
    atvr : real,
    fetchBytesRatio : real
  }

  (* Spatial GPU triangle cluster (meshlet) with bounding sphere and backface culling cone. *)
  type meshlet = {
    vertexIndices : int vector,
    localTriangles : (int * int * int) vector,
    boundCenter : Geom3d.point3,
    boundRadius : real,
    coneApex : Geom3d.point3,
    coneAxis : Geom3d.vec3,
    coneCutoff : real
  }

  (* ---- Optimization passes ---- *)

  (* `reindex m` deduplicates vertices with bit-identical positions and present attribute channels, remapping all triangle indices. *)
  val reindex : Mesh.t -> Mesh.t

  (* `optimizeVertexCache {cacheSize} m` reorders triangles via Forsyth's linear-speed vertex-cache optimization algorithm. *)
  val optimizeVertexCache : {cacheSize : int} -> Mesh.t -> Mesh.t

  (* `optimizeOverdraw {threshold} m` reorders vertex-cache clusters to minimize pixel overdraw while bounding ACMR increase by `threshold` (e.g. `1.05`). *)
  val optimizeOverdraw : {threshold : real} -> Mesh.t -> Mesh.t

  (* `optimizeVertexFetch m` reorders the vertex buffer in first-reference index order for sequential cache-line fetches. *)
  val optimizeVertexFetch : Mesh.t -> Mesh.t

  (* `optimizeAll {cacheSize, overdrawThreshold} m` runs `reindex -> optimizeVertexCache -> optimizeOverdraw -> optimizeVertexFetch`. *)
  val optimizeAll : {cacheSize : int, overdrawThreshold : real} -> Mesh.t -> Mesh.t

  (* `buildMeshlets {maxVertices, maxTriangles, coneWeight} m` partitions `m` into spatial GPU meshlets (typical limits `maxVertices = 64`, `maxTriangles = 126`). *)
  val buildMeshlets : {
    maxVertices : int,
    maxTriangles : int,
    coneWeight : real
  } -> Mesh.t -> meshlet vector

  (* `computeCacheStats {cacheSize} m` simulates a FIFO post-transform vertex cache of `cacheSize` entries and computes ACMR and ATVR. *)
  val computeCacheStats : {cacheSize : int} -> Mesh.t -> cache_stats
end
```

#### `lib/mesh/mesh_implicit_sig.sml` (`signature MESH_IMPLICIT`, `structure MeshImplicit`)

```sml
(* Volumetric signed-distance grids, analytical SDF combinators, mesh-to-SDF
   voxelization, topologically consistent Chernyaev/Lewiner Marching Cubes 33,
   sharp-feature QEF Dual Contouring, and greedy binary voxel meshing.

   Area: Graphics *)
signature MESH_IMPLICIT =
sig
  (* ---- Types ---- *)

  (* Regular 3D scalar field grid stored flat in X-major order `x + nx * (y + ny * z)`. *)
  type sdf_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    values : RealVector.vector
  }

  (* Binary 3D occupancy grid stored flat in X-major order. *)
  type voxel_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    occupied : Word8Vector.vector
  }

  (* ---- Analytical SDF primitives and CSG combinators ---- *)

  (* `sdfSphere {center, radius} p` evaluates the exact signed distance from `p` to the sphere. *)
  val sdfSphere : {center : Geom3d.point3, radius : real} -> Geom3d.point3 -> real

  (* `sdfBox {center, halfExtents} p` evaluates the exact signed distance from `p` to an axis-aligned box. *)
  val sdfBox : {center : Geom3d.point3, halfExtents : Geom3d.vec3} -> Geom3d.point3 -> real

  (* `sdfTorus {center, majorRadius, minorRadius} p` evaluates the exact signed distance to an XZ torus. *)
  val sdfTorus : {center : Geom3d.point3, majorRadius : real, minorRadius : real} -> Geom3d.point3 -> real

  (* `sdfCapsule {a, b, radius} p` evaluates the exact signed distance to capsule segment `(a, b)` of `radius`. *)
  val sdfCapsule : {a : Geom3d.point3, b : Geom3d.point3, radius : real} -> Geom3d.point3 -> real

  (* `sdfUnion (f, g) p` returns `Real.min (f p, g p)`. *)
  val sdfUnion : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfIntersect (f, g) p` returns `Real.max (f p, g p)`. *)
  val sdfIntersect : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfDiff (f, g) p` returns `Real.max (f p, ~(g p))`. *)
  val sdfDiff : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothUnion k (f, g) p` evaluates polynomial smooth-minimum union with blend radius `k > 0`. *)
  val sdfSmoothUnion : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothIntersect k (f, g) p` evaluates smooth-maximum intersection with blend radius `k > 0`. *)
  val sdfSmoothIntersect : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* `sdfSmoothDiff k (f, g) p` evaluates smooth difference with blend radius `k > 0`. *)
  val sdfSmoothDiff : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real

  (* ---- Grid sampling, interpolation, and mesh voxelization ---- *)

  (* `sampleSdf cfg f` evaluates `f` at every vertex of an `(nx, ny, nz)` regular grid over `bounds`, enforcing `limits`. *)
  val sampleSdf : {
    limits : MeshLimits.limits,
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int
  } -> (Geom3d.point3 -> real) -> sdf_grid

  (* `evalGrid (grid, p)` trilinearly interpolates `grid` at `p` (clamping to grid bounds). *)
  val evalGrid : sdf_grid * Geom3d.point3 -> real

  (* `gradGrid (grid, p)` estimates the central-difference gradient of `grid` at `p`. *)
  val gradGrid : sdf_grid * Geom3d.point3 -> Geom3d.vec3

  (* `meshToSdf cfg bvh` computes an exact signed-distance grid of `bvh` over `bounds` (padded automatically when `NONE`). *)
  val meshToSdf : {
    limits : MeshLimits.limits,
    resolution : int,
    padding : real,
    bounds : Geom3d.box3 option
  } -> MeshBvh.t -> sdf_grid

  (* `voxelize cfg m` rasterizes `m` into a binary solid or surface `voxel_grid`. *)
  val voxelize : {
    limits : MeshLimits.limits,
    resolution : int,
    solid : bool
  } -> Mesh.t -> voxel_grid

  (* `voxelGridToMesh vg` converts occupied voxels of `vg` into a greedy-merged outward-oriented `Mesh.t`. *)
  val voxelGridToMesh : voxel_grid -> Mesh.t

  (* ---- Surface extraction (Marching Cubes 33 and Dual Contouring) ---- *)

  (* `marchingCubes {isoLevel} grid` extracts a topologically consistent crack-free manifold isosurface `Mesh.t` via Chernyaev/Lewiner Marching Cubes 33. *)
  val marchingCubes : {isoLevel : real} -> sdf_grid -> Mesh.t

  (* `dualContouring cfg` extracts a sharp-feature-preserving surface `Mesh.t` via Ju et al. (2002) QEF Dual Contouring solved by `LinAlg.svd3x3`. *)
  val dualContouring : {
    limits : MeshLimits.limits,
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    isoLevel : real,
    svdThreshold : real,
    evalValue : Geom3d.point3 -> real,
    evalNormal : Geom3d.point3 -> Geom3d.vec3
  } -> Mesh.t

  (* `dualContouringGrid {isoLevel, svdThreshold} grid` runs Dual Contouring directly on a sampled `sdf_grid` using grid-interpolated gradients. *)
  val dualContouringGrid : {isoLevel : real, svdThreshold : real} -> sdf_grid -> Mesh.t
end
```

#### `lib/mesh/mesh_csg_sig.sml` (`signature MESH_CSG`, `structure MeshCsg`)

```sml
(* Exact corefinement and mesh-arrangement CSG boolean operations (Zhou/Cherchi/CGAL
   style using adaptive-exact `orient3d`, `Rational.t` exact intersection points,
   2D CDT coplanar retriangulation, and generalized winding-number classification),
   watertight plane slicing/clipping, and optional SDF/voxel CSG for non-manifold soups.

   Area: Graphics *)
signature MESH_CSG =
sig
  (* ---- Types ---- *)

  (* Boolean set operation on 3D solid regions. *)
  datatype bool_op =
      Union        (* Solid union `A U B`. *)
    | Intersection (* Solid intersection `A ^ B`. *)
    | Difference   (* Solid difference `A \ B`. *)
    | Xor          (* Symmetric difference `(A \ B) U (B \ A)`. *)

  (* CSG evaluation backend. *)
  datatype csg_mode =
      ExactCorefine                                       (* Exact rational/IntInf corefinement + 2D CDT + winding-number classification (watertight, zero T-junctions). *)
    | VoxelSdf of {resolution : int, dualContour : bool}  (* Volumetric SDF fallback handling dirty, open, or non-manifold polygon soups. *)

  (* Composable N-ary CSG expression tree. *)
  datatype csg_expr =
      CsgMesh of Mesh.t                         (* Leaf solid mesh operand. *)
    | CsgTransform of Geom3d.mat4 * csg_expr    (* Affine rigid/scaled transformation of a CSG subtree. *)
    | CsgOp of bool_op * csg_expr list          (* N-ary associative boolean combination (`Difference` folds left-to-right). *)

  (* Result of exact mutual corefinement without discarding patches. *)
  type corefine_result = {
    meshA : Mesh.t,
    meshB : Mesh.t,
    intersectionPolylines : Geom3d.point3 vector list
  }

  (* Result of exact plane slicing and optional watertight half-space capping. *)
  type slice_result = {
    front : Mesh.t,
    back : Mesh.t,
    sectionContours : Geom3d.point3 vector list
  }

  (* ---- Boolean operations and corefinement ---- *)

  (* `boolean cfg (a, b)` computes exact or SDF-backed boolean operation `operation` on `(a, b)`, enforcing `limits`. *)
  val boolean : {
    operation : bool_op,
    mode : csg_mode,
    limits : MeshLimits.limits
  } -> Mesh.t * Mesh.t -> Mesh.t

  (* `union (a, b)` is `boolean {operation = Union, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val union : Mesh.t * Mesh.t -> Mesh.t

  (* `intersect (a, b)` is `boolean {operation = Intersection, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val intersect : Mesh.t * Mesh.t -> Mesh.t

  (* `difference (a, b)` is `boolean {operation = Difference, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val difference : Mesh.t * Mesh.t -> Mesh.t

  (* `xor (a, b)` is `boolean {operation = Xor, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val xor : Mesh.t * Mesh.t -> Mesh.t

  (* `corefine limits (a, b)` mutually subdivides `a` and `b` along their exact intersection curves without discarding triangles. *)
  val corefine : MeshLimits.limits -> Mesh.t * Mesh.t -> corefine_result

  (* `evaluate {mode, limits} expr` evaluates an arbitrary N-ary `csg_expr` tree into a single watertight `Mesh.t`. *)
  val evaluate : {mode : csg_mode, limits : MeshLimits.limits} -> csg_expr -> Mesh.t

  (* ---- Watertight plane slicing and clipping ---- *)

  (* `slicePlane (plane, m)` extracts all closed and open 3D intersection polylines where `plane` cuts `m`. *)
  val slicePlane : Geom3d.plane3 * Mesh.t -> Geom3d.point3 vector list

  (* `splitByPlane {plane, cap} m` splits `m` into front (`signedPlaneDist >= 0`) and back half-spaces, capping cross-sections via earcut when `cap = true`. *)
  val splitByPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> slice_result

  (* `clipPlane {plane, cap} m` keeps only the front half-space (`signedPlaneDist >= 0`) of `m`, capping the cut when `cap = true`. *)
  val clipPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> Mesh.t
end
```

#### `lib/mesh/mesh_remesh_sig.sml` (`signature MESH_REMESH`, `structure MeshRemesh`)

```sml
(* Mesh decimation (Garland-Heckbert QEM with boundary and attribute preservation),
   subdivision surfaces (Loop, Catmull-Clark, Sqrt(3), Midpoint), Botsch-Kobbelt
   isotropic remeshing, and Laplacian / Taubin / implicit / bilateral smoothing.

   Area: Graphics *)
signature MESH_REMESH =
sig
  (* ---- Types ---- *)

  (* Configuration for Garland-Heckbert Quadric Error Metric (QEM) simplification. *)
  type decimate_options = {
    targetTriangles : int option,
    maxError : real option,
    preserveBoundary : bool,
    boundaryWeight : real,
    preserveAttributes : bool,
    attributeWeight : real,
    checkFoldover : bool
  }

  (* Result of QEM simplification reporting final quadric error and collapse counts. *)
  type decimate_result = {
    mesh : Mesh.t,
    collapses : int,
    maxCollapseError : real
  }

  (* Configuration for Botsch-Kobbelt incremental isotropic surface remeshing. *)
  type isotropic_options = {
    targetEdgeLength : real,
    iterations : int,
    preserveBoundary : bool,
    featureAngleRad : real option,
    reproject : bool
  }

  (* Surface smoothing and denoising kernel. *)
  datatype smooth_mode =
      LaplacianUniform of {lambda : real, iterations : int, preserveBoundary : bool}     (* Explicit uniform umbrella smoothing. *)
    | LaplacianCotangent of {lambda : real, iterations : int, preserveBoundary : bool}   (* Explicit cotangent-weighted smoothing. *)
    | Taubin of {lambda : real, mu : real, iterations : int, preserveBoundary : bool}    (* Shrinkage-free Taubin passband filter (`mu < ~lambda`). *)
    | ImplicitMeanCurvature of {timeStep : real, iterations : int}                       (* Desbrun et al. unconditionally stable implicit flow via `SparseLinAlg`. *)
    | Bilateral of {sigmaC : real, sigmaS : real, iterations : int}                      (* Fleishman-Drori-Cohen-Or feature-preserving bilateral denoising. *)

  (* ---- Simplification ---- *)

  (* Default QEM simplification preset preserving boundaries and rejecting normal foldovers. *)
  val defaultDecimateOptions : decimate_options

  (* `decimate opts m` simplifies `m` via QEM edge collapses until `targetTriangles` or `maxError` is reached. *)
  val decimate : decimate_options -> Mesh.t -> decimate_result

  (* ---- Subdivision surfaces ---- *)

  (* `subdivideLoop {levels, preserveBoundary} m` applies `levels` iterations of Loop triangle subdivision. *)
  val subdivideLoop : {levels : int, preserveBoundary : bool} -> Mesh.t -> Mesh.t

  (* `subdivideCatmullClark {levels, preserveBoundary} pm` applies `levels` iterations of Catmull-Clark subdivision on general `PolyMesh.t`. *)
  val subdivideCatmullClark : {levels : int, preserveBoundary : bool} -> PolyMesh.t -> PolyMesh.t

  (* `subdivideSqrt3 {levels} m` applies `levels` iterations of Kobbelt Sqrt(3) subdivision on triangle `Mesh.t`. *)
  val subdivideSqrt3 : {levels : int} -> Mesh.t -> Mesh.t

  (* `subdivideMidpoint {levels} m` splits every triangle into 4 linear midpoint sub-triangles without vertex smoothing. *)
  val subdivideMidpoint : {levels : int} -> Mesh.t -> Mesh.t

  (* ---- Isotropic remeshing and smoothing ---- *)

  (* `remeshIsotropic opts m` executes Botsch-Kobbelt split/collapse/flip/tangential-relax/reproject remeshing. *)
  val remeshIsotropic : isotropic_options -> Mesh.t -> Mesh.t

  (* `smooth mode m` denoises or fairs vertex positions of `m` under `mode`. *)
  val smooth : smooth_mode -> Mesh.t -> Mesh.t
end
```

#### `lib/mesh/mesh_diff_geom_sig.sml` (`signature MESH_DIFF_GEOM`, `structure MeshDiffGeom`)

```sml
(* Discrete differential geometry over `SparseLinAlg`: cotangent Laplace-Beltrami
   operator, discrete Gaussian/mean/principal curvatures, Crane et al. Heat Method
   geodesics, graph Dijkstra geodesics, Laplace-Beltrami spectral eigenmodes, and
   Dirichlet harmonic scalar fields.

   Area: Graphics *)
signature MESH_DIFF_GEOM =
sig
  (* ---- Types ---- *)

  (* Discrete cotangent stiffness matrix `L` and lumped Voronoi/mixed mass vector `M`. *)
  type laplacian_system = {
    stiffness : SparseLinAlg.csr_mat,
    massDiag : RealVector.vector
  }

  (* Per-vertex discrete curvature tensors and Voronoi areas. *)
  type curvature_result = {
    gaussian : RealVector.vector,
    mean : RealVector.vector,
    kMin : RealVector.vector,
    kMax : RealVector.vector,
    dirMin : Geom3d.vec3 vector,
    dirMax : Geom3d.vec3 vector,
    vertexArea : RealVector.vector
  }

  (* Pre-factored Crane et al. (2013) Heat Method geodesic solver handle. *)
  type heat_solver

  (* Shortest-path edge geodesic result between two vertices. *)
  type geodesic_path = {
    vertices : int vector,
    length : real
  }

  (* ---- Operators and curvature ---- *)

  (* `cotangentLaplacian m` assembles the symmetric positive-semidefinite cotangent stiffness matrix `L` and mixed Voronoi vertex areas `M`. *)
  val cotangentLaplacian : Mesh.t -> laplacian_system

  (* `curvature m` computes per-vertex Gaussian curvature (angle defect), mean curvature, and principal curvatures/directions. *)
  val curvature : Mesh.t -> curvature_result

  (* `totalGaussianCurvature m` returns the discrete Gauss-Bonnet integral `sum_i K_i * A_i` (equals `2 * pi * chi` on closed surfaces). *)
  val totalGaussianCurvature : Mesh.t -> real

  (* ---- Geodesic distances and paths ---- *)

  (* `prepareHeatSolver {timeFactor} m` builds and pre-validates the Heat Method solver with time step `t = timeFactor * meanEdgeLength^2`. *)
  val prepareHeatSolver : {timeFactor : real} -> Mesh.t -> heat_solver

  (* `heatDistances (solver, sourceVertices)` computes smooth geodesic distances from `sourceVertices` to every vertex in `O(n)` per solve. *)
  val heatDistances : heat_solver * int list -> RealVector.vector

  (* `dijkstraDistances (m, sourceVertices)` computes exact edge-graph shortest-path distances from `sourceVertices` via `lib/graph`. *)
  val dijkstraDistances : Mesh.t * int list -> RealVector.vector

  (* `dijkstraPath (m, src, dst)` computes the shortest edge-graph path between `src` and `dst`, or `NONE` if disconnected. *)
  val dijkstraPath : Mesh.t * int * int -> geodesic_path option

  (* ---- Spectral modes and harmonic fields ---- *)

  (* `spectralModes {k, tol, maxIter, seed} m` computes the `k` smallest nontrivial Laplace-Beltrami eigenpairs via `SparseLinAlg.symEigenSmallest`. *)
  val spectralModes : {
    k : int,
    tol : real,
    maxIter : int,
    seed : Word64.word
  } -> Mesh.t -> {
    eigenvalues : real vector,
    eigenfunctions : RealVector.vector vector,
    converged : bool
  }

  (* `harmonicField {constraints} m` solves `L * u = 0` subject to Dirichlet vertex constraints `(vertexIdx, value)`. *)
  val harmonicField : {constraints : (int * real) list} -> Mesh.t -> RealVector.vector
end
```

#### `lib/mesh/mesh_param_sig.sml` (`signature MESH_PARAM`, `structure MeshParam`)

```sml
(* UV parameterization and atlas generation: Tutte barycentric/cotangent disk
   embedding, Levy et al. Least-Squares Conformal Maps (LSCM), automatic chart
   segmentation and seam cutting, skyline rectangle atlas packing, and conformal
   and area stretch distortion diagnostics.

   Area: Graphics *)
signature MESH_PARAM =
sig
  (* ---- Types ---- *)

  (* Weighting scheme for Tutte fixed-boundary disk parameterization. *)
  datatype tutte_weight =
      TutteUniform   (* Graph-combinatorial uniform barycentric weights (guaranteed bijective on convex boundary). *)
    | TutteCotangent (* Discrete harmonic cotangent weights clamped for stability. *)

  (* One segmented topological-disk UV chart extracted by `autoSeamCut`. *)
  type uv_chart = {
    chartId : int,
    triIndices : int vector,
    mesh : Mesh.t
  }

  (* Configuration for automatic UV unwrapping and atlas packing. *)
  type unwrap_options = {
    angleThresholdRad : real,
    maxCharts : int option,
    paddingPx : int,
    resolutionPx : int,
    allowRotate90 : bool
  }

  (* UV parameterization distortion and overlap quality report. *)
  type distortion_report = {
    flippedTriangles : int,
    zeroAreaUvTriangles : int,
    meanConformalError : real,
    maxConformalError : real,
    meanAreaStretch : real,
    atlasEfficiency : real
  }

  (* ---- Parameterization and chart packing ---- *)

  (* `tutteEmbed {weight, circleBoundary} diskMesh` maps a single topological-disk `Mesh.t` into `[0, 1]^2` (`texcoords0`) via Tutte embedding. *)
  val tutteEmbed : {weight : tutte_weight, circleBoundary : bool} -> Mesh.t -> Mesh.t

  (* `lscm {pinA, pinB} diskMesh` computes a free-boundary Least-Squares Conformal Map via `SparseLinAlg`, auto-picking extremal pins when `NONE`. *)
  val lscm : {
    pinA : (int * Geom2d.point) option,
    pinB : (int * Geom2d.point) option
  } -> Mesh.t -> Mesh.t

  (* `autoSeamCut {angleThresholdRad, maxCharts} m` partitions `m` into disk-topology UV charts along sharp creases and cut-graphs. *)
  val autoSeamCut : {angleThresholdRad : real, maxCharts : int option} -> Mesh.t -> uv_chart vector

  (* `packAtlas {paddingPx, resolutionPx, allowRotate90} charts` packs parameterized UV charts into `[0, 1]^2` and reassembles a single `Mesh.t`. *)
  val packAtlas : {
    paddingPx : int,
    resolutionPx : int,
    allowRotate90 : bool
  } -> Mesh.t vector -> {mesh : Mesh.t, efficiency : real}

  (* `unwrap opts m` executes end-to-end automatic UV unwrapping (`autoSeamCut -> lscm -> packAtlas`). *)
  val unwrap : unwrap_options -> Mesh.t -> {
    mesh : Mesh.t,
    chartCount : int,
    distortion : distortion_report
  }

  (* `uvDistortion m` evaluates flipped UV triangles, conformal angle distortion, area stretch, and atlas occupancy of `texcoords0 m`. *)
  val uvDistortion : Mesh.t -> distortion_report
end
```

#### `lib/mesh/mesh_point_cloud_sig.sml` (`signature MESH_POINT_CLOUD`, `structure MeshPointCloud`)

```sml
(* 3D point-cloud containers, PCA normal estimation with MST consistent orientation,
   voxel/outlier filtering, Ball-Pivoting and Screened Poisson surface reconstruction,
   and Point-to-Point / Point-to-Plane Iterative Closest Point (ICP) registration.

   Area: Graphics *)
signature MESH_POINT_CLOUD =
sig
  (* ---- Types ---- *)

  (* Immutable 3D point cloud backed by unboxed flat `RealVector.vector` arrays. *)
  type t

  (* Construction record for a point cloud with optional normals, RGBA colors, intensities, and custom fields. *)
  type raw_cloud = {
    positions : RealVector.vector,
    normals : RealVector.vector option,
    colors : RealVector.vector option,
    intensities : RealVector.vector option,
    customAttrs : (string * Mesh.custom_attr) list
  }

  (* ICP objective variant. *)
  datatype icp_metric =
      PointToPoint (* Closed-form Horn/Kabsch rigid step via `Geom3d.kabschAlign`. *)
    | PointToPlane (* Linearized point-to-plane 6x6 Gauss-Newton step (requires target normals). *)

  (* Configuration for rigid ICP alignment. *)
  type icp_options = {
    metric : icp_metric,
    maxIterations : int,
    tolerance : real,
    maxCorrespondenceDist : real option,
    trimFraction : real,
    initialTransform : Geom3d.mat4
  }

  (* Outcome of rigid ICP point-cloud registration. *)
  type icp_result = {
    transform : Geom3d.mat4,
    rmse : real,
    inlierCount : int,
    iterations : int,
    converged : bool
  }

  (* ---- Construction, access, and filtering ---- *)

  (* Empty point cloud with zero points. *)
  val empty : t

  (* `fromRaw raw` validates finite coordinates and consistent channel lengths. *)
  val fromRaw : raw_cloud -> t

  (* `toRaw pc` returns the underlying flat buffers of `pc`. *)
  val toRaw : t -> raw_cloud

  (* `fromPoints pts` constructs a point cloud from `Geom3d.point3 vector`. *)
  val fromPoints : Geom3d.point3 vector -> t

  (* `fromMeshVertices m` extracts the vertices (and normals/colors if present) of `m` as a point cloud. *)
  val fromMeshVertices : Mesh.t -> t

  (* `sampleMeshSurface {count, seed} m` draws `count` area-weighted uniform random points with interpolated normals from `m`. *)
  val sampleMeshSurface : {count : int, seed : Word64.word} -> Mesh.t -> t

  (* `pointCount pc` returns the number of points in `pc`. *)
  val pointCount : t -> int

  (* `pointAt (pc, i)` returns point `i` as a `Geom3d.point3`. *)
  val pointAt : t * int -> Geom3d.point3

  (* `bounds pc` returns the tight `Geom3d.bbox3` enclosing `pc`. *)
  val bounds : t -> Geom3d.bbox3

  (* `transform (xform, pc)` transforms positions and normals (if present) by `xform`. *)
  val transform : Geom3d.mat4 * t -> t

  (* `voxelDownsample {voxelSize} pc` merges points inside each cubic voxel cell of side `voxelSize` by centroid averaging. *)
  val voxelDownsample : {voxelSize : real} -> t -> t

  (* `statisticalOutlierRemoval {kNeighbors, stdRatio} pc` drops points whose mean k-NN distance exceeds `mean + stdRatio * stddev`. *)
  val statisticalOutlierRemoval : {kNeighbors : int, stdRatio : real} -> t -> t

  (* `radiusOutlierRemoval {radius, minNeighbors} pc` drops points with fewer than `minNeighbors` neighbors inside `radius`. *)
  val radiusOutlierRemoval : {radius : real, minNeighbors : int} -> t -> t

  (* ---- Normal estimation, surface reconstruction, and ICP registration ---- *)

  (* `estimateNormals {kNeighbors, orientMst} pc` estimates unit normals via k-NN PCA and optionally orients them consistently via Hoppe's Riemannian MST. *)
  val estimateNormals : {kNeighbors : int, orientMst : bool} -> t -> t

  (* `ballPivoting {radii, maxAngleRad} pc` reconstructs a triangle `Mesh.t` via Bernardini et al. (1999) multi-radius Ball-Pivoting (requires normals). *)
  val ballPivoting : {radii : real list, maxAngleRad : real} -> t -> Mesh.t

  (* `screenedPoisson cfg pc` reconstructs a watertight `Mesh.t` via Kazhdan & Hoppe (2013) Screened Poisson reconstruction over `SparseLinAlg` + `MeshImplicit.marchingCubes`. *)
  val screenedPoisson : {
    limits : MeshLimits.limits,
    depth : int,
    pointWeight : real,
    samplesPerNode : real,
    isoTrimDensity : real option
  } -> t -> Mesh.t

  (* `icp opts {source, target}` rigidly registers `source` onto `target` via iterative closest-point minimization. *)
  val icp : icp_options -> {source : t, target : t} -> icp_result
end
```

#### `lib/mesh/mesh_scene_sig.sml` (`signature MESH_SCENE`, `structure MeshScene`)

```sml
(* Image-free glTF 2.0-complete 3D scene graph, Metallic-Roughness PBR and
   Khronos extension material descriptors, cameras, punctual lights, skeletal
   skins with CPU linear-blend skinning, and keyframe animations.

   Textures are referenced by integer index slots so `lib/mesh` remains completely
   free of `lib/image`, `lib/png`, `lib/jpeg`, and `lib/draw` dependencies.

   Area: Graphics *)
signature MESH_SCENE =
sig
  (* ---- Types ---- *)

  (* Linear RGBA color quadruple `(r, g, b, a)`. *)
  type rgba = real * real * real * real

  (* Linear RGB triple `(r, g, b)`. *)
  type rgb = real * real * real

  (* Texture address wrap mode matching glTF 2.0 / OpenGL. *)
  datatype wrap_mode =
      WrapRepeat         (* Tile texture modulo 1.0 (`10497`). *)
    | WrapClampToEdge    (* Clamp coordinates to `[0, 1]` (`33071`). *)
    | WrapMirroredRepeat (* Mirror texture on alternating tiles (`33648`). *)

  (* Texture magnification/minification filter mode. *)
  datatype filter_mode =
      FilterNearest              (* Nearest texel (`9728`). *)
    | FilterLinear               (* Bilinear interpolation (`9729`). *)
    | FilterNearestMipmapNearest (* Nearest mip, nearest texel (`9984`). *)
    | FilterLinearMipmapNearest  (* Nearest mip, bilinear texel (`9985`). *)
    | FilterNearestMipmapLinear  (* Linear mip blend, nearest texel (`9986`). *)
    | FilterLinearMipmapLinear   (* Trilinear mipmap filtering (`9987`). *)

  (* Texture sampling configuration. *)
  type sampler = {
    magFilter : filter_mode option,
    minFilter : filter_mode option,
    wrapS : wrap_mode,
    wrapT : wrap_mode
  }

  (* `KHR_texture_transform` 2D UV affine offset, rotation, and scale. *)
  type texture_transform = {
    offset : real * real,
    rotationRad : real,
    scale : real * real,
    texCoord : int option
  }

  (* Reference to an indexed texture slot with UV set index and optional scale/transform. *)
  type texture_info = {
    textureIndex : int,
    texCoord : int,
    scale : real,
    transform : texture_transform option
  }

  (* Metadata for an image slot referenced by textures (actual `Image.t` pixels live in `lib/mesh/io` or `lib/mesh/draw`). *)
  type image_slot = {
    name : string option,
    uri : string option,
    mimeType : string option
  }

  (* Logical texture pairing an `image_slot` index with an optional `sampler` index. *)
  type texture_slot = {
    name : string option,
    imageIndex : int,
    samplerIndex : int option
  }

  (* Alpha compositing mode for PBR materials. *)
  datatype alpha_mode =
      AlphaOpaque       (* Ignore alpha channel; treat surface as fully opaque. *)
    | AlphaMask of real (* Discard fragments with `alpha < cutoff` (default `0.5`). *)
    | AlphaBlend        (* Porter-Duff source-over alpha blending. *)

  (* Complete glTF 2.0 Metallic-Roughness PBR material plus Khronos material extensions. *)
  type pbr_material = {
    name : string option,
    baseColorFactor : rgba,
    baseColorTexture : texture_info option,
    metallicFactor : real,
    roughnessFactor : real,
    metallicRoughnessTexture : texture_info option,
    normalTexture : texture_info option,
    occlusionTexture : texture_info option,
    emissiveFactor : rgb,
    emissiveStrength : real,
    emissiveTexture : texture_info option,
    alphaMode : alpha_mode,
    doubleSided : bool,
    unlit : bool,
    ior : real,
    specularFactor : real,
    specularColorFactor : rgb,
    transmissionFactor : real,
    clearcoatFactor : real,
    clearcoatRoughnessFactor : real,
    sheenColorFactor : rgb,
    sheenRoughnessFactor : real
  }

  (* Scene camera descriptor matching glTF 2.0 cameras. *)
  datatype scene_camera =
      CameraPerspective of {
        name : string option,
        fovYRad : real,
        aspect : real option,
        zNear : real,
        zFar : real option
      } (* Perspective pinhole camera. *)
    | CameraOrthographic of {
        name : string option,
        xMag : real,
        yMag : real,
        zNear : real,
        zFar : real
      } (* Parallel orthographic camera. *)

  (* `KHR_lights_punctual` light source definition. *)
  datatype punctual_light =
      LightDirectional of {name : string option, color : rgb, intensity : real} (* Infinite directional sun light along local `-Z`. *)
    | LightPoint of {name : string option, color : rgb, intensity : real, range : real option} (* Omnidirectional point light. *)
    | LightSpot of {
        name : string option,
        color : rgb,
        intensity : real,
        range : real option,
        innerConeRad : real,
        outerConeRad : real
      } (* Conical spot light along local `-Z`. *)

  (* Local node transform representation (TRS or explicit 4x4 matrix). *)
  datatype node_transform =
      TransformTrs of {translation : Geom3d.vec3, rotation : Geom3d.quat, scale : Geom3d.vec3} (* Decomposed `T * R * S` transform. *)
    | TransformMatrix of Geom3d.mat4                                                           (* Explicit column-major 4x4 matrix. *)

  (* One node in the acyclic scene transform hierarchy. *)
  type scene_node = {
    name : string option,
    transform : node_transform,
    children : int vector,
    meshIndex : int option,
    skinIndex : int option,
    cameraIndex : int option,
    lightIndex : int option,
    morphWeights : real vector option,
    instanceTransforms : Geom3d.mat4 vector option
  }

  (* Skeletal skin binding joints to inverse-bind matrices. *)
  type skin = {
    name : string option,
    skeletonRoot : int option,
    joints : int vector,
    inverseBindMatrices : Geom3d.mat4 vector
  }

  (* Keyframe interpolation mode. *)
  datatype anim_interp =
      AnimStep        (* Piecewise-constant step interpolation. *)
    | AnimLinear      (* Linear interpolation (`quatSlerp` for rotations). *)
    | AnimCubicSpline (* Hermite cubic spline with in-tangent, value, and out-tangent triples. *)

  (* Animated node property target. *)
  datatype anim_path =
      AnimTranslation (* 3-component translation vector `(tx, ty, tz)`. *)
    | AnimRotation    (* 4-component unit quaternion `(x, y, z, w)` in glTF order. *)
    | AnimScale       (* 3-component non-uniform scale `(sx, sy, sz)`. *)
    | AnimWeights     (* Morph-target scalar weights vector. *)

  (* Single keyframe animation track driving one property of `targetNode`. *)
  type anim_channel = {
    targetNode : int,
    path : anim_path,
    interp : anim_interp,
    times : RealVector.vector,
    values : RealVector.vector
  }

  (* Named keyframe animation clip. *)
  type animation = {
    name : string option,
    channels : anim_channel vector
  }

  (* Complete validated 3D scene graph. *)
  type scene = {
    name : string option,
    meshes : Mesh.t vector,
    materials : pbr_material vector,
    images : image_slot vector,
    textures : texture_slot vector,
    samplers : sampler vector,
    cameras : scene_camera vector,
    lights : punctual_light vector,
    nodes : scene_node vector,
    roots : int vector,
    skins : skin vector,
    animations : animation vector
  }

  (* Evaluated pose state at a given animation timestamp. *)
  type pose = {
    localTransforms : node_transform vector,
    worldTransforms : Geom3d.mat4 vector,
    morphWeights : real vector option vector
  }

  (* ---- Defaults, construction, and validation ---- *)

  (* Default neutral glTF 2.0 Metallic-Roughness PBR material (`baseColor = white`, `metallic = 0`, `roughness = 1`). *)
  val defaultMaterial : pbr_material

  (* Default linear repeat texture sampler. *)
  val defaultSampler : sampler

  (* Identity TRS node transform. *)
  val identityTransform : node_transform

  (* Empty 3D scene with zero nodes and zero meshes. *)
  val empty : scene

  (* `fromMesh m` wraps a single `Mesh.t` with `defaultMaterial` into a one-node scene. *)
  val fromMesh : Mesh.t -> scene

  (* `fromMeshWithMaterial (m, mat)` wraps `m` with `mat` into a one-node scene. *)
  val fromMeshWithMaterial : Mesh.t * pbr_material -> scene

  (* `nodeToMat4 xform` converts a `node_transform` to its equivalent `Geom3d.mat4`. *)
  val nodeToMat4 : node_transform -> Geom3d.mat4

  (* `validate limits sc` verifies index bounds, single-parent tree structure, acyclicity, and `maxSceneDepth`. *)
  val validate : MeshLimits.limits -> scene -> unit

  (* ---- Evaluation, skinning, and flattening ---- *)

  (* `restPose sc` computes local and world transforms of `sc` at bind/rest pose. *)
  val restPose : scene -> pose

  (* `evaluateAnimation {animIndex, timeSec, loop} sc` evaluates animation `animIndex` at `timeSec` and updates all world transforms. *)
  val evaluateAnimation : {
    animIndex : int,
    timeSec : real,
    loop : bool
  } -> scene -> pose

  (* `evaluateSkin {mesh, skin, pose, morphWeights}` applies morph targets and CPU linear-blend skinning returning a posed `Mesh.t`. *)
  val evaluateSkin : {
    mesh : Mesh.t,
    skin : skin option,
    pose : pose,
    morphWeights : real vector option
  } -> Mesh.t

  (* `flattenToMesh pose sc` bakes every visible instanced/skinned mesh node in `sc` into one world-space `Mesh.t`. *)
  val flattenToMesh : pose -> scene -> Mesh.t

  (* `bounds pose sc` returns the tight world-space `Geom3d.bbox3` across all positioned mesh nodes in `sc`. *)
  val bounds : pose -> scene -> Geom3d.bbox3

  (* `toGeom3dCamera {camera, worldTransform, aspectFallback}` converts a scene camera node into a `Geom3d.camera`. *)
  val toGeom3dCamera : {
    camera : scene_camera,
    worldTransform : Geom3d.mat4,
    aspectFallback : real
  } -> Geom3d.camera
end
```

#### `lib/mesh/mesh_repl_sig.sml` (`signature MESH_REPL`, `structure MeshRepl`)

```sml
(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`,
   `MeshPointCloud.t`, and `MeshScene.scene` activated upon
   `rune-repl --library mesh` or `:load mesh`.

   Area: Graphics *)
signature MESH_REPL =
sig
  (* Maximum scene nodes or components expanded in REPL pretty output (default `16`). *)
  val maxItems : int ref

  (* When `true`, render 7-bit ASCII symbols instead of UTF-8 formatting (default `false`). *)
  val ascii : bool ref

  (* When `true`, include bounding box and present attribute channels in mesh summaries (default `true`). *)
  val showDetails : bool ref

  (* `prettyMesh m` formats `m` as a compact `unit Pretty.doc` summary. *)
  val prettyMesh : Mesh.t -> unit Pretty.doc

  (* `prettyPolyMesh pm` formats `pm` as a compact `unit Pretty.doc` summary. *)
  val prettyPolyMesh : PolyMesh.t -> unit Pretty.doc

  (* `prettyHalfEdge he` formats `he` with vertex/edge/face/Euler counts as a `unit Pretty.doc`. *)
  val prettyHalfEdge : HalfEdge.t -> unit Pretty.doc

  (* `prettyBvh bvh` formats `bvh` tree statistics as a `unit Pretty.doc`. *)
  val prettyBvh : MeshBvh.t -> unit Pretty.doc

  (* `prettyPointCloud pc` formats `pc` point count and attributes as a `unit Pretty.doc`. *)
  val prettyPointCloud : MeshPointCloud.t -> unit Pretty.doc

  (* `prettyScene sc` formats `sc` hierarchy, materials, skins, and animations as a `unit Pretty.doc`. *)
  val prettyScene : MeshScene.scene -> unit Pretty.doc

  (* `prettyReport rep` formats a `MeshRepair.mesh_report` as a tabular `unit Pretty.doc`. *)
  val prettyReport : MeshRepair.mesh_report -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for mesh types (no-op in batch builds). *)
  val installPrinters : unit -> unit
end
```


### Part 2: `lib/mesh/io` Verbatim Signatures (9 Modules)

#### `lib/mesh/io/mesh_stl_sig.sml` (`signature MESH_STL`, `structure MeshStl`)

```sml
(* ASCII and binary little-endian STL reader, writer, validator, and O(1)-memory
   streaming codec with VisCAM/Materialise 15-bit per-facet color support and
   strict binary-vs-ASCII auto-detection.

   Area: Graphics *)
signature MESH_STL =
sig
  (* ---- Types ---- *)

  (* STL serialization encoding. *)
  datatype stl_format =
      StlAscii  (* Human-readable `solid ... endsolid` text format. *)
    | StlBinary (* Compact 80-byte header + uint32 count + 50-byte facet records. *)

  (* Single raw STL triangle facet with stored normal and 16-bit binary attribute word. *)
  type facet = {
    normal : Geom3d.vec3,
    v0 : Geom3d.point3,
    v1 : Geom3d.point3,
    v2 : Geom3d.point3,
    attr : Word16.word
  }

  (* Options controlling STL reading. *)
  type read_options = {
    limits : MeshLimits.limits,
    weldTolerance : real option,
    decodeVisCamColors : bool,
    strictCounts : bool
  }

  (* Options controlling STL writing. *)
  type write_options = {
    format : stl_format,
    header : string,
    encodeVisCamColors : bool
  }

  (* ---- Defaults and whole-buffer codecs ---- *)

  (* Default STL read options (`MeshLimits.default`, exact vertex welding `SOME 0.0`, `strictCounts = true`). *)
  val defaultReadOptions : read_options

  (* Default binary STL write options. *)
  val defaultWriteOptions : write_options

  (* `detectFormat bytes` determines whether `bytes` is `StlAscii` or `StlBinary` (handling binary headers beginning with `"solid "`). *)
  val detectFormat : Word8Vector.vector -> stl_format

  (* `decode opts bytes` parses an ASCII or binary STL buffer into `Mesh.t`. *)
  val decode : read_options -> Word8Vector.vector -> Mesh.t

  (* `decodeString opts text` parses an ASCII STL string into `Mesh.t`. *)
  val decodeString : read_options -> string -> Mesh.t

  (* `encode opts m` encodes `m` to ASCII or binary STL bytes. *)
  val encode : write_options -> Mesh.t -> Word8Vector.vector

  (* `encodeString {solidName} m` encodes `m` to an ASCII STL string. *)
  val encodeString : {solidName : string} -> Mesh.t -> string

  (* `readFile opts path` loads an STL file via `ByteSource.fromFile`. *)
  val readFile : read_options -> string -> Mesh.t

  (* `writeFile opts path m` writes `m` to `path` via `ByteSink.toFile`. *)
  val writeFile : write_options -> string -> Mesh.t -> unit

  (* ---- O(1)-memory streaming codecs ---- *)

  (* `streamRead opts src f acc` folds over every facet of an ASCII or binary STL `ByteSource.source` in O(1) memory. *)
  val streamRead : read_options -> ByteSource.source -> (facet * 'a -> 'a) -> 'a -> 'a

  (* `streamWrite opts {triangleCount, writeFacets} sink` streams STL facets into `ByteSink.sink` in O(1) memory, backpatching the binary count if needed. *)
  val streamWrite : write_options -> {
    triangleCount : int option,
    writeFacets : (facet -> unit) -> unit
  } -> ByteSink.sink -> unit
end
```

#### `lib/mesh/io/mesh_obj_sig.sml` (`signature MESH_OBJ`, `structure MeshObj`)

```sml
(* Wavefront OBJ and MTL reader, writer, and line-streaming parser preserving
   quads/N-gons (`PolyMesh.t`), smoothing groups, material libraries, PBR MTL
   extensions, vertex colors, and sandboxed external URI resolution.

   Area: Graphics *)
signature MESH_OBJ =
sig
  (* ---- Types ---- *)

  (* Caller-supplied sandboxed resolver for external `.mtl` and texture image references. *)
  type resolver = string -> Word8Vector.vector option

  (* Parsed Wavefront `.mtl` material entry (classic Phong + PBR extensions). *)
  type mtl_material = {
    name : string,
    ambient : MeshScene.rgb,
    diffuse : MeshScene.rgb,
    specular : MeshScene.rgb,
    emissive : MeshScene.rgb,
    shininess : real,
    opacity : real,
    ior : real,
    metallic : real option,
    roughness : real option,
    illumModel : int,
    mapDiffuse : string option,
    mapBump : string option,
    mapNormal : string option,
    mapMetallic : string option,
    mapRoughness : string option,
    mapEmissive : string option
  }

  (* Options controlling OBJ/MTL decoding. *)
  type read_options = {
    limits : MeshLimits.limits,
    resolver : resolver,
    triangulateMode : PolyMesh.triangulate_mode,
    flipV : bool,
    loadTextures : bool
  }

  (* Options controlling OBJ/MTL encoding. *)
  type write_options = {
    mtlFilename : string option,
    writeNormals : bool,
    writeTexcoords : bool,
    writeVertexColors : bool,
    flipV : bool
  }

  (* Loaded OBJ scene pairing `MeshScene.scene`, decoded textures, and raw `.mtl` records. *)
  type loaded_obj = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    materials : mtl_material list
  }

  (* ---- Defaults and resolvers ---- *)

  (* Resolver that denies all external `.mtl` and texture reads (default safe policy for untrusted buffers). *)
  val denyExternal : resolver

  (* `sandboxDirResolver baseDir` returns a resolver permitting reads strictly within `baseDir` (rejecting `..` traversal and symlinks). *)
  val sandboxDirResolver : string -> resolver

  (* Default OBJ read options (`MeshLimits.default`, `denyExternal`, `Earcut`, `flipV = false`). *)
  val defaultReadOptions : read_options

  (* Default OBJ write options. *)
  val defaultWriteOptions : write_options

  (* ---- OBJ and MTL codecs ---- *)

  (* `decodePoly opts text` parses OBJ text losslessly into a `PolyMesh.t` preserving quads and arbitrary N-gons. *)
  val decodePoly : read_options -> string -> PolyMesh.t

  (* `decodeMesh opts text` parses and triangulates OBJ text into a single `Mesh.t`. *)
  val decodeMesh : read_options -> string -> Mesh.t

  (* `decodeScene opts text` parses OBJ objects, groups, and referenced `.mtl`/textures into `loaded_obj`. *)
  val decodeScene : read_options -> string -> loaded_obj

  (* `decodeMtl limits text` parses a Wavefront `.mtl` library into `mtl_material list`. *)
  val decodeMtl : MeshLimits.limits -> string -> mtl_material list

  (* `encodeMesh opts m` serializes triangle `Mesh.t` to Wavefront OBJ text. *)
  val encodeMesh : write_options -> Mesh.t -> string

  (* `encodePoly opts pm` serializes `PolyMesh.t` to Wavefront OBJ text preserving all quads and N-gons. *)
  val encodePoly : write_options -> PolyMesh.t -> string

  (* `encodeMtl mats` serializes `mtl_material list` to Wavefront `.mtl` text. *)
  val encodeMtl : mtl_material list -> string

  (* `readFile opts path` loads an OBJ file from disk using `sandboxDirResolver` on its parent directory. *)
  val readFile : read_options -> string -> loaded_obj

  (* `writeFile opts path m` writes `m` to an OBJ file at `path`. *)
  val writeFile : write_options -> string -> Mesh.t -> unit
end
```

#### `lib/mesh/io/mesh_ply_sig.sml` (`signature MESH_PLY`, `structure MeshPly`)

```sml
(* Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`)
   reader, writer, generic property-preserving codec, and O(1)-memory streaming
   parser/serializer for triangle meshes, polygon meshes, and point clouds.

   Area: Graphics *)
signature MESH_PLY =
sig
  (* ---- Types ---- *)

  (* PLY wire encoding format. *)
  datatype ply_format =
      PlyAscii        (* Human-readable decimal ASCII (`format ascii 1.0`). *)
    | PlyBinaryLittle (* IEEE-754 / two's-complement little-endian binary (`format binary_little_endian 1.0`). *)
    | PlyBinaryBig    (* IEEE-754 / two's-complement big-endian binary (`format binary_big_endian 1.0`). *)

  (* PLY primitive scalar type tag. *)
  datatype scalar_type =
      PlyInt8    (* Signed 8-bit integer (`char` / `int8`). *)
    | PlyUInt8   (* Unsigned 8-bit integer (`uchar` / `uint8`). *)
    | PlyInt16   (* Signed 16-bit integer (`short` / `int16`). *)
    | PlyUInt16  (* Unsigned 16-bit integer (`ushort` / `uint16`). *)
    | PlyInt32   (* Signed 32-bit integer (`int` / `int32`). *)
    | PlyUInt32  (* Unsigned 32-bit integer (`uint` / `uint32`). *)
    | PlyFloat32 (* 32-bit IEEE-754 float (`float` / `float32`). *)
    | PlyFloat64 (* 64-bit IEEE-754 double (`double` / `float64`). *)

  (* Typed PLY property declaration inside an element header. *)
  datatype property_decl =
      PropScalar of {name : string, ty : scalar_type}                           (* Single scalar property. *)
    | PropList of {name : string, countTy : scalar_type, itemTy : scalar_type}  (* Variable-length list property. *)

  (* Element block declaration in a PLY header. *)
  type element_decl = {
    name : string,
    count : int,
    properties : property_decl list
  }

  (* Parsed PLY header metadata. *)
  type ply_header = {
    format : ply_format,
    comments : string list,
    objInfo : string list,
    elements : element_decl list
  }

  (* Runtime typed scalar value in a generic `ply_document`. *)
  datatype prop_value =
      ValInt of int                    (* Scalar integer property value. *)
    | ValReal of real                  (* Scalar floating-point property value. *)
    | ValIntList of int vector         (* Integer list property value (e.g. `vertex_indices`). *)
    | ValRealList of RealVector.vector (* Floating-point list property value (e.g. `texcoord`). *)

  (* Generic lossless PLY document preserving arbitrary custom elements and properties. *)
  type ply_document = {
    header : ply_header,
    elements : (string * prop_value vector vector) list
  }

  (* Options controlling PLY decoding. *)
  type read_options = {
    limits : MeshLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  (* Options controlling PLY encoding. *)
  type write_options = {
    format : ply_format,
    doublePrecision : bool,
    comments : string list
  }

  (* ---- Defaults and header inspection ---- *)

  (* Default PLY read options (`MeshLimits.default`, `Earcut`). *)
  val defaultReadOptions : read_options

  (* Default binary little-endian float32 PLY write options. *)
  val defaultWriteOptions : write_options

  (* `readHeader limits src` parses only the PLY header in O(1) memory, returning the header and byte offset of the payload. *)
  val readHeader : MeshLimits.limits -> ByteSource.source -> {header : ply_header, dataOffset : IntInf.int}

  (* ---- High-level mesh and point-cloud codecs ---- *)

  (* `decodeMesh opts bytes` decodes a PLY buffer (triangles, N-gons, or `tristrips`) into `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `decodePoly opts bytes` decodes a PLY buffer losslessly into `PolyMesh.t`. *)
  val decodePoly : read_options -> Word8Vector.vector -> PolyMesh.t

  (* `decodePointCloud limits bytes` decodes vertex positions, normals, colors, and custom properties into `MeshPointCloud.t`. *)
  val decodePointCloud : MeshLimits.limits -> Word8Vector.vector -> MeshPointCloud.t

  (* `decodeDocument limits bytes` decodes an arbitrary PLY file losslessly into `ply_document`. *)
  val decodeDocument : MeshLimits.limits -> Word8Vector.vector -> ply_document

  (* `encodeMesh opts m` encodes `Mesh.t` (positions, normals, UVs, colors, custom attrs) to PLY bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `encodePoly opts pm` encodes `PolyMesh.t` to PLY bytes preserving quads and N-gons. *)
  val encodePoly : write_options -> PolyMesh.t -> Word8Vector.vector

  (* `encodePointCloud opts pc` encodes `MeshPointCloud.t` to PLY bytes. *)
  val encodePointCloud : write_options -> MeshPointCloud.t -> Word8Vector.vector

  (* `encodeDocument doc` serializes a generic `ply_document` according to `#format (#header doc)`. *)
  val encodeDocument : ply_document -> Word8Vector.vector

  (* `readMeshFile opts path` reads a PLY file from disk into `Mesh.t`. *)
  val readMeshFile : read_options -> string -> Mesh.t

  (* `writeMeshFile opts path m` writes `m` to disk as a PLY file. *)
  val writeMeshFile : write_options -> string -> Mesh.t -> unit

  (* ---- O(1)-memory streaming codecs ---- *)

  (* `streamRead opts src callbacks` streams vertex and face records from a `ByteSource.source` in O(1) memory. *)
  val streamRead : read_options -> ByteSource.source -> {
    onHeader : ply_header -> unit,
    onVertex : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit,
    onFace : int vector -> unit
  } -> unit

  (* `streamWriteMesh opts cfg sink` writes a binary or ASCII PLY mesh into `ByteSink.sink` in O(1) memory. *)
  val streamWriteMesh : write_options -> {
    vertexCount : int,
    faceCount : int,
    hasNormals : bool,
    hasColors : bool,
    writeVertices : (Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) -> unit,
    writeFaces : (int vector -> unit) -> unit
  } -> ByteSink.sink -> unit
end
```

#### `lib/mesh/io/mesh_off_sig.sml` (`signature MESH_OFF`, `structure MeshOff`)

```sml
(* Princeton / CGAL / Thingi10K Object File Format (OFF, COFF, NOFF, CNOFF,
   STOFF, and binary OFF) reader and writer for `Mesh.t` and `PolyMesh.t`.

   Area: Graphics *)
signature MESH_OFF =
sig
  (* ---- Types ---- *)

  (* OFF format read configuration. *)
  type read_options = {
    limits : MeshLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  (* OFF format write configuration. *)
  type write_options = {
    binary : bool,
    writeNormals : bool,
    writeColors : bool,
    writeTexcoords : bool
  }

  (* ---- Codecs ---- *)

  (* Default OFF read options (`MeshLimits.default`, `Earcut`). *)
  val defaultReadOptions : read_options

  (* Default ASCII OFF write options. *)
  val defaultWriteOptions : write_options

  (* `decodePoly opts bytes` decodes ASCII or binary OFF/COFF/NOFF/CNOFF/STOFF into `PolyMesh.t`. *)
  val decodePoly : read_options -> Word8Vector.vector -> PolyMesh.t

  (* `decodeMesh opts bytes` decodes and triangulates OFF bytes into `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encodePoly opts pm` serializes `PolyMesh.t` to OFF bytes. *)
  val encodePoly : write_options -> PolyMesh.t -> Word8Vector.vector

  (* `encodeMesh opts m` serializes `Mesh.t` to OFF bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `readFile opts path` loads an OFF file from disk into `Mesh.t`. *)
  val readFile : read_options -> string -> Mesh.t

  (* `writeFile opts path m` writes `m` to disk as an OFF file. *)
  val writeFile : write_options -> string -> Mesh.t -> unit
end
```

#### `lib/mesh/io/mesh_3mf_sig.sml` (`signature MESH_3MF`, `structure Mesh3mf`)

```sml
(* 3MF (3D Manufacturing Format Core 1.3 + Materials & Properties + Production
   extensions) reader and writer over `lib/zip` and `lib/xml` with strict
   ZIP-bomb, entry-count, and XML entity expansion defenses.

   Area: Graphics *)
signature MESH_3MF =
sig
  (* ---- Types ---- *)

  (* 3MF model physical length unit. *)
  datatype unit_3mf =
      Micron     (* 10^-6 meters (`"micron"`). *)
    | Millimeter (* 10^-3 meters (`"millimeter"`, 3MF default). *)
    | Centimeter (* 10^-2 meters (`"centimeter"`). *)
    | Inch       (* 0.0254 meters (`"inch"`). *)
    | Foot       (* 0.3048 meters (`"foot"`). *)
    | Meter      (* 1.0 meter (`"meter"`). *)

  (* Options controlling 3MF package decoding. *)
  type read_options = {
    limits : MeshLimits.limits,
    scaleToMeters : bool,
    loadTextures : bool
  }

  (* Options controlling 3MF package encoding. *)
  type write_options = {
    unit : unit_3mf,
    title : string option,
    designer : string option,
    compressLevel : int
  }

  (* Decoded 3MF model package pairing unit, metadata, scene graph, and optional textures. *)
  type model_3mf = {
    unit : unit_3mf,
    metadata : (string * string) list,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  (* ---- Codecs ---- *)

  (* Default 3MF read options (`MeshLimits.default`, `scaleToMeters = false`, `loadTextures = true`). *)
  val defaultReadOptions : read_options

  (* Default 3MF write options (`unit = Millimeter`, default Deflate compression). *)
  val defaultWriteOptions : write_options

  (* `unitToMeters u` returns the exact scale factor converting 3MF unit `u` into meters. *)
  val unitToMeters : unit_3mf -> real

  (* `decode opts bytes` validates and decodes a zipped `.3mf` package into `model_3mf`. *)
  val decode : read_options -> Word8Vector.vector -> model_3mf

  (* `decodeMesh opts bytes` decodes a `.3mf` package and flattens its `<build>` items into a single `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encode opts model` writes `model` as a spec-compliant zipped `.3mf` OPC package. *)
  val encode : write_options -> model_3mf -> Word8Vector.vector

  (* `encodeMesh opts m` packages a single `Mesh.t` as a valid `.3mf` archive. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `readFile opts path` loads a `.3mf` file from disk. *)
  val readFile : read_options -> string -> model_3mf

  (* `writeFile opts path model` writes a `.3mf` archive to disk. *)
  val writeFile : write_options -> string -> model_3mf -> unit
end
```

#### `lib/mesh/io/mesh_opt_codec_sig.sml` (`signature MESH_OPT_CODEC`, `structure MeshOptCodec`)

```sml
(* Pure Standard ML '97 `EXT_meshopt_compression` (meshoptimizer v0/v1) vertex,
   triangle-index, index-sequence, and octahedral/quaternion/exponential filter
   encoder and decoder for bit-exact glTF 2.0 buffer-view compression.

   Area: Graphics *)
signature MESH_OPT_CODEC =
sig
  (* ---- Types ---- *)

  (* `EXT_meshopt_compression` buffer coding mode. *)
  datatype mode =
      ModeAttributes (* Interleaved fixed-stride vertex attribute delta/zigzag/bit-packed coding. *)
    | ModeTriangles  (* High-watermark edge-FIFO triangle index buffer coding. *)
    | ModeIndices    (* General index-sequence delta/zigzag coding. *)

  (* Optional reversible post-decode / pre-encode attribute filter. *)
  datatype filter =
      FilterNone        (* Raw byte-stream pass-through. *)
    | FilterOctahedral  (* Octahedral unit-vector decoding (`4` or `8` byte stride). *)
    | FilterQuaternion  (* Compact 8-byte `(x, y, z, maxIdx)` unit-quaternion decoding. *)
    | FilterExponential (* Shared-exponent floating-point decoding (`4*k` byte stride). *)

  (* ---- Decoding and encoding ---- *)

  (* `decodeBuffer cfg bytes` decompresses a meshopt buffer view into `count * byteStride` bytes, enforcing `limits`. *)
  val decodeBuffer : {
    limits : MeshLimits.limits,
    count : int,
    byteStride : int,
    mode : mode,
    filter : filter
  } -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeBuffer cfg bytes` compresses raw `count * byteStride` bytes using `mode` and `filter`. *)
  val encodeBuffer : {
    count : int,
    byteStride : int,
    mode : mode,
    filter : filter,
    version : int
  } -> Word8Vector.vector -> Word8Vector.vector

  (* `decodeVertexBuffer {limits, count, byteStride} bytes` decodes a `ModeAttributes` stream without filter. *)
  val decodeVertexBuffer : {limits : MeshLimits.limits, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeVertexBuffer {count, byteStride} bytes` encodes a `ModeAttributes` stream without filter. *)
  val encodeVertexBuffer : {count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `decodeIndexBuffer {limits, indexCount, indexSize} bytes` decodes a `ModeTriangles` stream (`indexSize` = 2 or 4). *)
  val decodeIndexBuffer : {limits : MeshLimits.limits, indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeIndexBuffer {indexCount, indexSize} bytes` encodes a `ModeTriangles` stream (`indexSize` = 2 or 4). *)
  val encodeIndexBuffer : {indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `applyFilter {filter, count, byteStride} bytes` applies the forward meshopt filter in place into a fresh vector. *)
  val applyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `unapplyFilter {filter, count, byteStride} bytes` applies the inverse meshopt filter returning decoded attributes. *)
  val unapplyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
end
```

#### `lib/mesh/io/mesh_draco_sig.sml` (`signature MESH_DRACO`, `structure MeshDraco`)

```sml
(* Pure Standard ML '97 Google Draco (`.drc` bitstream v2.2 and glTF 2.0
   `KHR_draco_mesh_compression`) decoder and encoder supporting EdgeBreaker
   and sequential connectivity, rANS 8/16-bit entropy coding, octahedral normals,
   quantization, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction,
   and KD-tree point clouds.

   Area: Graphics *)
signature MESH_DRACO =
sig
  (* ---- Types ---- *)

  (* Encoded Draco geometry kind stored in the 10-byte `DRACO` bitstream header. *)
  datatype geometry_kind =
      DracoPointCloud (* Unconnected 3D point cloud (Sequential or KD-tree). *)
    | DracoTriMesh    (* Indexed triangle mesh (Sequential or EdgeBreaker). *)

  (* Draco connectivity / spatial encoding method. *)
  datatype encoding_method =
      MethodSequential  (* Direct sequential connectivity / attribute coding. *)
    | MethodEdgeBreaker (* Standard or valence-based EdgeBreaker CLERS connectivity coding. *)
    | MethodKdTree      (* Integer KD-tree point-cloud coding. *)

  (* Draco attribute prediction scheme. *)
  datatype prediction_scheme =
      PredNone                          (* No attribute prediction; encode raw quantized values. *)
    | PredDifference                    (* Simple previous-element delta prediction. *)
    | PredParallelogram                 (* Single-triangle parallelogram corner prediction. *)
    | PredMultiParallelogram            (* Averaged multi-parallelogram prediction over visited adjacent faces. *)
    | PredConstrainedMultiParallelogram (* Edge-constrained multi-parallelogram prediction (Draco default for positions). *)
    | PredTexCoordsPortable             (* UV-seam-aware portable texture coordinate prediction. *)
    | PredGeometricNormal               (* Local face-normal prediction for octahedral vertex normals. *)

  (* Semantic attribute role matching Draco `GeometryAttribute::Type`. *)
  datatype attr_kind =
      AttrPosition (* 3D spatial position attribute (`0`). *)
    | AttrNormal   (* Unit surface normal attribute (`1`). *)
    | AttrColor    (* RGB or RGBA vertex color attribute (`2`). *)
    | AttrTexCoord (* 2D texture coordinate attribute (`3`). *)
    | AttrGeneric  (* Arbitrary custom/skinning/tangent generic attribute (`4`). *)

  (* Decoded or encoded Draco attribute channel carrying its unique ID for glTF `KHR_draco_mesh_compression.attributes`. *)
  type draco_attribute = {
    uniqueId : int,
    kind : attr_kind,
    components : int,
    normalized : bool,
    data : Mesh.custom_attr
  }

  (* Parsed Draco bitstream header metadata. *)
  type draco_header = {
    majorVersion : int,
    minorVersion : int,
    geometryKind : geometry_kind,
    method : encoding_method,
    hasMetadata : bool
  }

  (* Complete decoded Draco payload preserving attribute unique IDs for glTF mapping. *)
  type draco_payload = {
    header : draco_header,
    vertexCount : int,
    indices : int vector option,
    attributes : draco_attribute vector
  }

  (* Quantization and compression configuration for Draco encoding. *)
  type encode_options = {
    method : encoding_method,
    useValenceEdgeBreaker : bool,
    positionBits : int,
    normalBits : int,
    texcoordBits : int,
    colorBits : int,
    genericBits : int,
    octahedralNormals : bool,
    prediction : prediction_scheme
  }

  (* ---- Defaults, inspection, decoding, and encoding ---- *)

  (* Default balanced Draco encode options (valence EdgeBreaker, 14-bit pos, 10-bit octahedral normal, 12-bit UV). *)
  val defaultEncodeOptions : encode_options

  (* `inspectHeader bytes` parses and validates the 10-byte `DRACO` bitstream header without decoding payload. *)
  val inspectHeader : Word8Vector.vector -> draco_header

  (* `decodePayload limits bytes` decodes a `.drc` bitstream into `draco_payload`, enforcing `MeshLimits.limits`. *)
  val decodePayload : MeshLimits.limits -> Word8Vector.vector -> draco_payload

  (* `decodeMesh limits bytes` decodes a `.drc` triangle-mesh bitstream directly into `Mesh.t`. *)
  val decodeMesh : MeshLimits.limits -> Word8Vector.vector -> Mesh.t

  (* `decodePointCloud limits bytes` decodes a `.drc` point-cloud bitstream directly into `MeshPointCloud.t`. *)
  val decodePointCloud : MeshLimits.limits -> Word8Vector.vector -> MeshPointCloud.t

  (* `encodeMesh opts m` encodes `Mesh.t` into a Draco v2.2 `.drc` bitstream and returns its attribute unique-ID mapping. *)
  val encodeMesh : encode_options -> Mesh.t -> {
    bytes : Word8Vector.vector,
    attrIds : (string * int) list
  }

  (* `encodePointCloud opts pc` encodes `MeshPointCloud.t` into a Draco v2.2 `.drc` point-cloud bitstream. *)
  val encodePointCloud : encode_options -> MeshPointCloud.t -> Word8Vector.vector

  (* `readMeshFile limits path` loads a standalone `.drc` file from disk into `Mesh.t`. *)
  val readMeshFile : MeshLimits.limits -> string -> Mesh.t

  (* `writeMeshFile opts path m` writes `m` as a standalone `.drc` file. *)
  val writeMeshFile : encode_options -> string -> Mesh.t -> unit
end
```

#### `lib/mesh/io/mesh_gltf_sig.sml` (`signature MESH_GLTF`, `structure MeshGltf`)

```sml
(* Complete Khronos glTF 2.0 and GLB reader, validator, and writer supporting
   all accessor types, sparse accessors, embedded/external PNG and JPEG textures,
   PBR Metallic-Roughness + Khronos material/lighting/quantization/instancing
   extensions, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression`.

   Area: Graphics *)
signature MESH_GLTF =
sig
  (* ---- Types ---- *)

  (* Sandboxed caller-supplied URI resolver for external `.bin` buffers and textures. *)
  type resolver = string -> Word8Vector.vector option

  (* Texture image compression format when writing glTF/GLB assets. *)
  datatype image_codec =
      EncodePng                  (* Lossless PNG encoding via `lib/png`. *)
    | EncodeJpeg of {quality : int} (* Lossy JPEG encoding (`quality` in `1..100`) via `lib/jpeg`. *)

  (* Geometry compression option when writing glTF/GLB assets. *)
  datatype compression_mode =
      CompressNone                                 (* Uncompressed IEEE-754 / integer glTF buffer views. *)
    | CompressMeshopt of {filterNormals : bool}    (* `EXT_meshopt_compression` with optional octahedral normal filtering. *)
    | CompressDraco of MeshDraco.encode_options    (* `KHR_draco_mesh_compression` bitstream encoding. *)

  (* Options controlling glTF 2.0 / GLB decoding. *)
  type read_options = {
    limits : MeshLimits.limits,
    resolver : resolver,
    decodeImages : bool,
    decodeCompressed : bool,
    strictSpec : bool
  }

  (* Options controlling glTF 2.0 / GLB encoding. *)
  type write_options = {
    binaryGlb : bool,
    embedDataUris : bool,
    prettyJson : bool,
    imageCodec : image_codec,
    compression : compression_mode,
    quantizePositions : bool,
    generator : string
  }

  (* Complete loaded glTF 2.0 asset pairing `MeshScene.scene`, decoded `Image.t` textures, and metadata. *)
  type gltf_asset = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    extensionsUsed : string list,
    extensionsRequired : string list,
    assetVersion : string,
    generator : string option,
    copyright : string option,
    extras : Json.value option
  }

  (* Validation finding emitted by `validateAsset`. *)
  type validation_issue = {
    severity : string,
    code : string,
    pointer : string,
    message : string
  }

  (* ---- Defaults and resolvers ---- *)

  (* Default URI resolver denying all external filesystem or network accesses (data URIs still permitted). *)
  val denyExternal : resolver

  (* `sandboxDirResolver baseDir` returns a resolver permitting relative paths strictly inside `baseDir`. *)
  val sandboxDirResolver : string -> resolver

  (* Default glTF read options (`MeshLimits.default`, `denyExternal`, `decodeImages = true`, `decodeCompressed = true`, `strictSpec = false`). *)
  val defaultReadOptions : read_options

  (* Default binary GLB write options (`binaryGlb = true`, `EncodePng`, `CompressNone`). *)
  val defaultWriteOptions : write_options

  (* ---- Decoding, encoding, and validation ---- *)

  (* `isGlb bytes` returns `true` iff `bytes` begins with the 4-byte `"glTF"` binary magic (`0x46546C67`). *)
  val isGlb : Word8Vector.vector -> bool

  (* `decode opts bytes` decodes a `.glb` binary container or UTF-8 `.gltf` JSON buffer into `gltf_asset`. *)
  val decode : read_options -> Word8Vector.vector -> gltf_asset

  (* `decodeString opts jsonText` decodes a `.gltf` JSON document string into `gltf_asset`. *)
  val decodeString : read_options -> string -> gltf_asset

  (* `decodeMesh opts bytes` decodes a `.gltf`/`.glb` asset and flattens its default scene rest pose into a single `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encode opts asset` encodes `gltf_asset` into `.glb` bytes (`binaryGlb = true`) or `.gltf` UTF-8 JSON bytes (`binaryGlb = false`). *)
  val encode : write_options -> gltf_asset -> Word8Vector.vector

  (* `encodeMesh opts m` wraps `m` in a default PBR scene and encodes it as `.glb` or `.gltf` bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `validateAsset asset` checks glTF 2.0 structural invariants (accessor bounds, unit normals/quaternions, tree acyclicity, material/texture refs). *)
  val validateAsset : gltf_asset -> validation_issue list

  (* `readFile opts path` loads a `.gltf` or `.glb` file from disk using `sandboxDirResolver` on its parent directory. *)
  val readFile : read_options -> string -> gltf_asset

  (* `writeFile opts path asset` writes a `.gltf` or `.glb` file to disk. *)
  val writeFile : write_options -> string -> gltf_asset -> unit
end
```

#### `lib/mesh/io/mesh_format_sig.sml` (`signature MESH_FORMAT`, `structure MeshFormat`)

```sml
(* Unified auto-detecting 3D mesh and scene format dispatcher across glTF/GLB,
   OBJ, STL, PLY, OFF, 3MF, and standalone Draco (`.drc`) with transparent
   `.gz` and `.zst` decompression via `lib/compress`.

   Area: Graphics *)
signature MESH_FORMAT =
sig
  (* ---- Types ---- *)

  (* Supported 3D asset container and mesh file formats. *)
  datatype format =
      FmtGltf      (* Khronos glTF 2.0 JSON (`.gltf`). *)
    | FmtGlb       (* Khronos glTF 2.0 binary container (`.glb`). *)
    | FmtObj       (* Wavefront OBJ text geometry (`.obj`). *)
    | FmtStlAscii  (* ASCII STL triangle soup (`.stl`). *)
    | FmtStlBinary (* Little-endian binary STL triangle soup (`.stl`). *)
    | FmtPly       (* Stanford PLY ASCII or binary (`.ply`). *)
    | FmtOff       (* Princeton / CGAL Object File Format (`.off`). *)
    | Fmt3mf       (* 3D Manufacturing Format ZIP/XML package (`.3mf`). *)
    | FmtDraco     (* Standalone Google Draco compressed bitstream (`.drc`). *)

  (* Unified loaded 3D asset wrapper returned by `loadScene` / `loadSceneFile`. *)
  type loaded_asset = {
    format : format,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  (* ---- Detection and unified dispatch ---- *)

  (* `formatName fmt` returns the canonical lowercase name of `fmt` (e.g. `"glb"`, `"obj"`, `"stl"`, `"3mf"`). *)
  val formatName : format -> string

  (* `detectByExtension path` infers `format` from filename extension (stripping trailing `.gz` or `.zst`), or `NONE`. *)
  val detectByExtension : string -> format option

  (* `detectBytes {filenameHint} bytes` sniffs magic headers (GLB, ZIP/3MF, PLY, DRACO, OFF, JSON glTF, STL, OBJ) after transparent `.gz`/`.zst` detection. *)
  val detectBytes : {filenameHint : string option} -> Word8Vector.vector -> format option

  (* `loadMesh {limits, formatHint} bytes` auto-detects format (decompressing `.gz`/`.zst` under `limits`) and decodes into a single `Mesh.t`. *)
  val loadMesh : {limits : MeshLimits.limits, formatHint : format option} -> Word8Vector.vector -> Mesh.t

  (* `loadScene {limits, formatHint, resolver} bytes` auto-detects format and decodes full scene hierarchy, PBR materials, and images. *)
  val loadScene : {
    limits : MeshLimits.limits,
    formatHint : format option,
    resolver : MeshGltf.resolver
  } -> Word8Vector.vector -> loaded_asset

  (* `saveMesh fmt m` encodes `m` using the default write configuration of `fmt`. *)
  val saveMesh : format -> Mesh.t -> Word8Vector.vector

  (* `saveScene fmt asset` encodes `asset` in a scene-capable format (`FmtGltf`, `FmtGlb`, `Fmt3mf`, or flattened `FmtObj`/`FmtStl*`/`FmtPly`/`FmtOff`/`FmtDraco`). *)
  val saveScene : format -> {scene : MeshScene.scene, images : Image.t option vector} -> Word8Vector.vector

  (* `loadMeshFile limits path` reads and decodes any supported 3D file (including `.gz`/`.zst` compressed files) from disk into `Mesh.t`. *)
  val loadMeshFile : MeshLimits.limits -> string -> Mesh.t

  (* `loadSceneFile limits path` reads and decodes any supported 3D scene file from disk with sandboxed sibling-file resolution. *)
  val loadSceneFile : MeshLimits.limits -> string -> loaded_asset

  (* `saveMeshFile path m` infers format from `path` extension and writes `m` to disk. *)
  val saveMeshFile : string -> Mesh.t -> unit
end
```


### Part 3: `lib/mesh/draw` Verbatim Signatures (3 Modules)

#### `lib/mesh/draw/mesh_draw_theme_sig.sml` (`signature MESH_DRAW_THEME`, `structure MeshDrawTheme`)

```sml
(* Curated visual themes, lighting rigs, diagnostic edge/normal colors, and
   perceptual scalar colormaps for `lib/mesh/draw` inspection sheets and
   software PBR rendering.

   Area: Graphics *)
signature MESH_DRAW_THEME =
sig
  (* ---- Types ---- *)

  (* 3D mesh visualization and inspection theme paired with `VizTheme.t`. *)
  type t = {
    name : string,
    viz : VizTheme.t,
    surfaceColor : Color.t,
    wireColor : Color.t,
    wireWidthPt : real,
    boundaryColor : Color.t,
    nonManifoldColor : Color.t,
    normalArrowColor : Color.t,
    bvhBoxColor : Color.t,
    sectionColor : Color.t,
    keyLightDir : Geom3d.vec3,
    fillLightDir : Geom3d.vec3,
    ambient : real,
    skyColor : Color.t,
    groundColor : Color.t
  }

  (* ---- Curated themes ---- *)

  (* Clean neutral studio lighting over white paper for publication figures. *)
  val studio : t

  (* Technical CAD blueprint aesthetic with crisp white lines on deep Prussian blue. *)
  val blueprint : t

  (* Warm terracotta clay shading emphasizing curvature and silhouette flow. *)
  val clay : t

  (* Engineering shaded-with-edges CAD theme using cool steel blue and crisp dark wireframes. *)
  val cadShaded : t

  (* High-contrast dark-background diagnostic inspection theme with bright magenta/cyan highlights. *)
  val darkInspect : t

  (* Monochrome ink-on-paper vector wireframe theme suited to LaTeX/PDF publication diagrams. *)
  val wireframePaper : t
end
```

#### `lib/mesh/draw/mesh_draw_sig.sml` (`signature MESH_DRAW`, `structure MeshDraw`)

```sml
(* Native vector and analytical 3D mesh visualization bridging `lib/mesh` to
   `Draw3d`, `Draw`, `VizLegend`, and `VizFigure` for exact SVG/PDF export,
   multi-view engineering sheets, scalar-field colormaps, and `runedoc`
   visual documentation galleries.

   Area: Graphics *)
signature MESH_DRAW =
sig
  (* ---- Types ---- *)

  (* Per-vertex or per-triangle scalar field mapped through a perceptual `ColorPalette`. *)
  datatype scalar_field =
      VertexScalar of RealVector.vector (* One scalar value per vertex (`length = Mesh.vertexCount m`). *)
    | FaceScalar of RealVector.vector   (* One scalar value per triangle (`length = Mesh.triangleCount m`). *)

  (* Surface coloring mode for `Draw3d` mesh projection. *)
  datatype color_mode =
      SolidColor of Color.t (* Uniform single surface color across all triangles. *)
    | VertexColors          (* Use per-vertex linear RGBA `Mesh.colors` channel when present. *)
    | MaterialPalette       (* Map per-triangle `Mesh.materialIds` onto the theme categorical palette. *)
    | ScalarColormap of {
        field : scalar_field,
        stops : (real * Color.t) list,
        range : (real * real) option,
        label : string option
      } (* Map `field` linearly over `range` (auto min/max when `NONE`) through `stops`. *)

  (* Optional analytical geometry overlays drawn atop a 3D mesh. *)
  type overlay_options = {
    showWireframe : bool,
    showBoundaryEdges : bool,
    showNonManifoldEdges : bool,
    showVertexNormals : real option,
    showBvhDepth : int option,
    showObb : bool
  }

  (* Panel specification for single-view 3D vector/Z-buffer mesh visualization. *)
  type view_spec = {
    widthPt : real,
    heightPt : real,
    theme : MeshDrawTheme.t,
    camera : Geom3d.camera option,
    shading : Draw3d.shading,
    colorMode : color_mode,
    overlays : overlay_options,
    hsr : Draw3d.hsr_mode,
    title : string option,
    showColorbar : bool
  }

  (* ---- Defaults and camera framing ---- *)

  (* Empty overlay configuration (all diagnostic overlays disabled). *)
  val noOverlays : overlay_options

  (* Default publication view specification (`320 x 240 pt`, `MeshDrawTheme.studio`, `HemisphereSmooth`). *)
  val defaultViewSpec : view_spec

  (* `autoOrbitCamera cfg bbox` frames `bbox` cleanly at `azimuthDeg`, `elevationDeg`, and `aspect` with margin factor `margin`. *)
  val autoOrbitCamera : {
    azimuthDeg : real,
    elevationDeg : real,
    aspect : real,
    fovYRad : real option,
    margin : real
  } -> Geom3d.bbox3 -> Geom3d.camera

  (* `fourViewCameras {aspect, margin} bbox` builds `(front, top, right, iso)` orthographic/isometric cameras framing `bbox`. *)
  val fourViewCameras : {aspect : real, margin : real} -> Geom3d.bbox3 -> {
    front : Geom3d.camera,
    top : Geom3d.camera,
    right : Geom3d.camera,
    iso : Geom3d.camera
  }

  (* ---- `Draw3d` node and overlay constructors ---- *)

  (* `meshToNode3d {theme, shading, colorMode} m` converts `m` into a `Draw3d.node3d`. *)
  val meshToNode3d : {
    theme : MeshDrawTheme.t,
    shading : Draw3d.shading,
    colorMode : color_mode
  } -> Mesh.t -> Draw3d.node3d

  (* `polyMeshToNode3d {theme, shading} pm` converts `PolyMesh.t` preserving quad/N-gon wireframe edges into `Draw3d.node3d`. *)
  val polyMeshToNode3d : {theme : MeshDrawTheme.t, shading : Draw3d.shading} -> PolyMesh.t -> Draw3d.node3d

  (* `sceneToNode3d {theme, shading, pose} sc` converts a posed `MeshScene.scene` into a `Draw3d.node3d`. *)
  val sceneToNode3d : {
    theme : MeshDrawTheme.t,
    shading : Draw3d.shading,
    pose : MeshScene.pose
  } -> MeshScene.scene -> Draw3d.node3d

  (* `boundaryOverlay {color, widthPt} m` emits `Draw3d.Polyline3d` segments for all open boundary edges of `m`. *)
  val boundaryOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d

  (* `nonManifoldOverlay {color, widthPt} m` emits highlighted edges for all edges with `> 2` incident faces. *)
  val nonManifoldOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d

  (* `normalQuivers {color, scale, stride} m` emits `Draw3d.Arrows3d` depicting unit vertex normals. *)
  val normalQuivers : {color : Color.t, scale : real, stride : int} -> Mesh.t -> Draw3d.node3d

  (* `bvhOverlay {color, maxDepth, widthPt} bvh` emits wireframe boxes for BVH nodes up to `maxDepth`. *)
  val bvhOverlay : {color : Color.t, maxDepth : int, widthPt : real} -> MeshBvh.t -> Draw3d.node3d

  (* `obbOverlay {color, widthPt} obb` emits the 12 wireframe edges of an `MeshHull.obb`. *)
  val obbOverlay : {color : Color.t, widthPt : real} -> MeshHull.obb -> Draw3d.node3d

  (* `pointCloudOverlay {color, radiusPt} pc` converts `MeshPointCloud.t` into `Draw3d.Points3d`. *)
  val pointCloudOverlay : {color : Color.t, radiusPt : real} -> MeshPointCloud.t -> Draw3d.node3d

  (* ---- `Draw.scene` and `VizFigure` publication compositions ---- *)

  (* `toScene3d spec m` assembles a complete `Draw3d.scene3d` with overlays and auto-framed camera. *)
  val toScene3d : view_spec -> Mesh.t -> Draw3d.scene3d

  (* `toDraw book spec m` projects `m` (plus optional colorbar and title) into a 2D vector `Draw.scene`. *)
  val toDraw : FontBook.t -> view_spec -> Mesh.t -> Draw.scene

  (* `meshPanel spec m` wraps a single mesh view as a composable `VizFigure.panel`. *)
  val meshPanel : view_spec -> Mesh.t -> VizFigure.panel

  (* `fourViewSheet cfg m` builds a 2x2 Front/Top/Right/Isometric engineering `VizFigure.t` sheet for `m`. *)
  val fourViewSheet : {
    theme : MeshDrawTheme.t,
    panelSizePt : real * real,
    shading : Draw3d.shading,
    colorMode : color_mode,
    title : string option
  } -> Mesh.t -> VizFigure.t

  (* `comparisonSheet cfg items` builds a side-by-side labeled `VizFigure.t` comparing meshes (e.g. decimation, CSG, smoothing stages). *)
  val comparisonSheet : {
    theme : MeshDrawTheme.t,
    panelSizePt : real * real,
    shading : Draw3d.shading,
    title : string option
  } -> (string * Mesh.t) list -> VizFigure.t
end
```

#### `lib/mesh/draw/mesh_render_sig.sml` (`signature MESH_RENDER`, `structure MeshRender`)

```sml
(* Pure Standard ML '97 glTF 2.0 Metallic-Roughness PBR software rasterizer
   (perspective-correct UV/normal/tangent interpolation, mipmapped bilinear
   texture sampling, GGX Cook-Torrance BRDF, normal maps, MSAA, tonemapping)
   and deterministic BVH ray tracer (soft shadows, ambient occlusion,
   reflections, depth of field) rendering directly to `Image.t`.

   Area: Graphics *)
signature MESH_RENDER =
sig
  (* ---- Types ---- *)

  (* Output HDR-to-sRGB tonemapping operator. *)
  datatype tonemap =
      TonemapAces     (* Narkowicz ACES filmic curve. *)
    | TonemapAgx      (* Neutral AgX highlight-desaturating curve. *)
    | TonemapReinhard (* Classic global Reinhard `x / (1 + x)`. *)
    | TonemapLinear   (* Clamped linear-to-sRGB without compression. *)

  (* Diagnostic shading override for raster and ray-traced inspection. *)
  datatype render_mode =
      RenderPbr        (* Full glTF 2.0 Metallic-Roughness GGX PBR lighting + extensions. *)
    | RenderNormals    (* World-space normal map encoded as `(0.5*n + 0.5)` RGB. *)
    | RenderUvChecker  (* Procedural UV0 checkerboard validating parameterization and distortion. *)
    | RenderMatCap     (* Clay/studio spherical environment MatCap shading. *)
    | RenderDepth      (* Normalized linear eye-space depth buffer visualization. *)
    | RenderWireframe  (* Shaded surface overlaid with barycentric anti-aliased triangle wireframe. *)

  (* Rasterizer configuration producing an `Image.t` (`Rgba8` sRGB or `Float32x4` linear HDR). *)
  type raster_config = {
    width : int,
    height : int,
    supersample : int,
    camera : Geom3d.camera,
    background : Color.t option,
    skyColor : Color.t,
    groundColor : Color.t,
    envIntensity : real,
    mode : render_mode,
    tonemap : tonemap,
    exposure : real,
    hdrOutput : bool,
    backfaceCull : bool
  }

  (* Deterministic BVH ray-tracer configuration supporting soft shadows, AO, and reflections. *)
  type raytrace_config = {
    width : int,
    height : int,
    samplesPerPixel : int,
    maxBounces : int,
    aoSamples : int,
    aoRadius : real,
    softShadowRadius : real,
    camera : Geom3d.camera,
    background : Color.t,
    skyColor : Color.t,
    groundColor : Color.t,
    envIntensity : real,
    tonemap : tonemap,
    exposure : real,
    hdrOutput : bool,
    seed : Word64.word
  }

  (* ---- Defaults ---- *)

  (* Default PBR rasterizer config (`512 x 512`, `supersample = 2`, `RenderPbr`, `TonemapAces`). *)
  val defaultRasterConfig : Geom3d.camera -> raster_config

  (* Default BVH ray-tracer config (`512 x 512`, `samplesPerPixel = 4`, `maxBounces = 3`, `aoSamples = 8`, `seed = 0w1`). *)
  val defaultRaytraceConfig : Geom3d.camera -> raytrace_config

  (* ---- PBR software rasterizer ---- *)

  (* `rasterizeMesh cfg {mesh, material, images}` renders a single `Mesh.t` with `material` and optional textures to `Image.t`. *)
  val rasterizeMesh : raster_config -> {
    mesh : Mesh.t,
    material : MeshScene.pbr_material,
    images : Image.t option vector
  } -> Image.t

  (* `rasterizeScene cfg {scene, pose, images}` renders a complete posed glTF `MeshScene.scene` (lights, materials, alpha blending, textures) to `Image.t`. *)
  val rasterizeScene : raster_config -> {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -> Image.t

  (* ---- BVH ray tracer ---- *)

  (* `rayTraceMesh cfg {bvh, material, images}` renders `bvh` via deterministic BVH ray tracing with AO, shadows, and reflections to `Image.t`. *)
  val rayTraceMesh : raytrace_config -> {
    bvh : MeshBvh.t,
    material : MeshScene.pbr_material,
    images : Image.t option vector
  } -> Image.t

  (* `rayTraceScene cfg {scene, pose, images}` builds BVHs over the posed scene and ray-traces PBR lighting, shadows, reflections, and AO to `Image.t`. *)
  val rayTraceScene : raytrace_config -> {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -> Image.t

  (* ---- Turntable and animation sequence rendering ---- *)

  (* `renderTurntable cfg {scene, pose, images}` renders `frames` evenly spaced 360-degree orbit frames ready for `Png.encodeAnimation` (APNG). *)
  val renderTurntable : {
    baseConfig : raster_config,
    frames : int,
    elevationDeg : real,
    margin : real
  } -> {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -> Image.t list

  (* `renderAnimation cfg {scene, images}` evaluates `animIndex` over `[startSec, endSec]` in `frames` steps and renders each frame to `Image.t`. *)
  val renderAnimation : {
    baseConfig : raster_config,
    animIndex : int,
    startSec : real,
    endSec : real,
    frames : int
  } -> {
    scene : MeshScene.scene,
    images : Image.t option vector
  } -> Image.t list
end
```

---

## Detailed Milestone Implementation Plan (`M1`–`M22`)

### M1 — Cross-Library Refactors (`lib/geom3d`, `lib/geom2d`)
- **Deliverables:**
  - `lib/geom3d/geom3d_sig.sml` & `geom3d.sml`: implement adaptive-exact `orient3d` and `insphere` (fast floating-point filter with Shewchuk-style error bound `errBound * permanent`, falling back to exact dyadic `IntInf` determinant evaluation on near-zero cases); `fromCols4`, `toCols4`, `transpose4`, `det4`, `mat4Compose`, `mat4Decompose` (polar/QR signed-scale decomposition), `normalMatrix4`, `quatFromMat4` (Shepperd's method); `boxSurfaceArea3`, `boxVolume3`, `triangleNormal3`, `triangleArea3`, `barycentric3`, IEEE-safe Kay–Kajiya `rayBox3`, watertight Woop et al. (2013) `rayTriangle3`, and Ericson Voronoi-region `closestPointTriangle3`.
  - `lib/geom2d/geom2d_mesh_sig.sml` & `geom2d_mesh.sml`: implement constrained earcut `triangulatePolygon` handling arbitrary simple polygons with zero or more holes via `orient2d` bridge-stitching and reflex-vertex ear validation.
  - Unit and QuickCheck tests under `tests/lib/geom3d/` and `tests/lib/geom2d/` proving exact predicate sign invariance under permutation, collinear/cospherical perturbation tests, `mat4Compose`/`mat4Decompose` round-trip, watertight edge-shared ray-triangle hits (zero cracks along shared diagonals), and concave-with-holes earcut total-area conservation.
- **Gate:** `bin/rune-test run --level milestone --changed -j 6` (`0` failures; zero diff to `rune.plan` or `libhosts.sml`).

### M2 — `lib/mesh` Core Foundation (`MeshError`, `MeshLimits`, `Mesh`, `PolyMesh`, `MeshPrim`)
- **Deliverables:**
  - Create `lib/mesh/library.build` and `lib/mesh/README.md` (`<!-- Area: Graphics -->`).
  - Implement `MeshError`, `MeshLimits`, unboxed `RealVector`-backed `Mesh.t` + `builder`, `validate`, `transform` (proper `normalMatrix4` + negative-determinant winding flip), `convertCoordinateSystem`, `computeVertexNormals` (Area/Angle/Uniform/CreaseAngle split), full **MikkTSpace** tangent generation (`computeTangents`), `merge`/`extractSubmesh`/`splitByMaterial`.
  - Implement lossless quad/N-gon `PolyMesh.t` with Newell plane normal and `Earcut`/`Fan`/`MinArea` DP `toMesh`.
  - Implement `MeshPrim`: `box`, `boxSubdivided`, `uvSphere`, `icoSphere`, `cylinder`, `cone`, `capsule`, `torus`, `plane`, all 5 Platonic solids, quad `polyBox`/`polyTorus`, `extrude2d` (with beveled caps over `Geom2dMesh.triangulatePolygon`), `revolve2d`, and Bishop/Frenet `sweepPolyline`.
- **Gate:** All primitives verified watertight with exact analytical area/volume/Euler $\chi$; MikkTSpace tangents orthonormal and right/left-handed sign verified; `RUNE_LINT=2 bin/rune --library mesh --basis-check`.

### M3 — Topological Half-Edge Mesh (`HalfEdge`)
- **Deliverables:**
  - Dense vector/array-backed `HalfEdge.t` with explicit boundary half-edges (`face = ~1`), $O(1)$ twin/next/prev/origin/target/face/edge/1-ring navigation, `boundaryLoops`, `eulerCharacteristic`, `genus`, `verifyInvariants`, `fromMeshRepair` (non-manifold splitting + consistent orientation), and link-condition-guarded Euler operators (`canFlipEdge`, `flipEdge`, `splitEdge`, `canCollapseEdge`, `collapseEdge`, `splitFace`).
- **Gate:** Property tests proving `verifyInvariants` holds after arbitrary random sequences of valid flips/splits/collapses, and lossless round-trip `toPolyMesh (fromPolyMesh pm)` on closed and open manifold meshes.

### M4 — Spatial Acceleration & SDF Queries (`MeshBvh`, `MeshSpatial`)
- **Deliverables:**
  - `MeshBvh`: cache-friendly flat-array BVH with both `BinnedSah` (16-bucket SAH) and `LbvhMorton` (30-bit Morton radix sort), watertight `rayCast`/`rayAnyHit`/`rayAllHits`, branch-and-bound `closestPoint`/`closestPointWithin`, exact Jacobson et al. (2013) solid-angle `windingNumber` (with hierarchical dipole/box acceleration), `signedDistance`/`pointInMesh`, `queryBox`/`querySphere`/`queryFrustum`, rigid-transformed `intersectBvh`, and `selfIntersections`.
  - `MeshSpatial`: balanced median-split 3D `kdtree` (`nearest`, `nearestK`, `queryRadius`, `queryBox`) and adaptive `octree` (`buildPointOctree`, `buildBoxOctree`, `buildMeshOctree`, `octreeQueryBox`/`Sphere`/`Ray`).
- **Gate:** QuickCheck equivalence proving `MeshBvh` ray/closest-point/box/overlap/self-intersection and `MeshSpatial` KD-tree/octree match $O(N)$/$O(N^2)$ brute-force reference bit-for-bit on random meshes and point clouds.

### M5 — 3D Convex Hull, 3D Delaunay, Alpha Shapes & GJK/EPA/SAT (`MeshHull`)
- **Deliverables:**
  - Exact 3D QuickHull (`convexHull`) over `Geom3d.orient3d` with coplanar face merging and outward orientation.
  - Exact 3D Bowyer–Watson Delaunay tetrahedralization (`delaunay3d`) over `Geom3d.orient3d` & `Geom3d.insphere` with Simulation-of-Simplicity perturbation (handling cubic/cospherical lattices cleanly without degenerate loops), plus `alphaShape` / `alphaShapeFromTets`.
  - Exact randomized Welzl `minBoundingSphere`, DiTO-14 + PCA `orientedBoundingBox`, Gilbert–Johnson–Keerthi `gjkDistance`, Expanding Polytope Algorithm `gjkEpa`, and exact 13-axis `satBoxTriangle` / 15-axis `satObbObb`.
- **Gate:** Verify every hull point lies on or inside every hull face (`orient3d <= 0`), every Delaunay tetrahedron has positive orientation and empty circumsphere (`insphere <= 0` for all other sites), Welzl sphere contains all points tightly, and GJK/EPA penetration depths satisfy separating-axis translation recovery to `< 1e-9`.

### M6 — Inspection, Repair, Mass Properties & GPU Optimization (`MeshRepair`, `MeshOpt`)
- **Deliverables:**
  - `MeshRepair`: full `inspect` report, `weldVertices` (`Geom3dSpatial`), `removeDegenerateFaces`, `removeDuplicateFaces`, `removeUnreferencedVertices`, `splitConnectedComponents`, `keepLargestComponent`, `fixWinding`, Liepa (2003) minimum-dihedral `fillHoles` with optional harmonic fairing, `repair`, and exact Mirtich (1996) / Eberly polyhedral `massProperties` (surface area, signed volume, center of mass, origin/centroid 3x3 inertia tensors, `LinAlg.symEigen` principal moments & axes).
  - `MeshOpt`: attribute-aware `reindex`, Forsyth linear-speed `optimizeVertexCache`, cluster `optimizeOverdraw`, linear `optimizeVertexFetch`, `buildMeshlets` (with bounding sphere and backface normal cone), and FIFO `computeCacheStats` (ACMR/ATVR).
- **Gate:** Analytical inertia/volume parity to `< 1e-11` on boxes, spheres, cylinders, tori, and rotated/translated solids; hole-filling restores `isWatertight = true` on punctured meshes; Forsyth optimization reduces ACMR below `0.85` on regular grid/sphere meshes.

### M7 — Volumetric SDFs, Marching Cubes 33 & Dual Contouring (`MeshImplicit`)
- **Deliverables:**
  - Regular `sdf_grid` & `voxel_grid`, analytical SDF primitives and polynomial smooth-min CSG combinators, `sampleSdf`, `evalGrid`, `gradGrid`, `meshToSdf` (via `MeshBvh.signedDistance`), `voxelize` + greedy `voxelGridToMesh`.
  - Topologically consistent **Chernyaev 33 / Lewiner Marching Cubes** (`marchingCubes`) with exact edge-vertex hashing guaranteeing watertight crack-free manifold surfaces.
  - **Ju et al. (2002) QEF Dual Contouring** (`dualContouring` / `dualContouringGrid`) solving per-cell 3x3 QEF via `LinAlg.svd3x3` with singular-value clamping so sharp box/CSG edges and corners stay crisp.
- **Gate:** Extracted sphere/torus/box isosurfaces verified watertight (`boundaryEdges = 0`, `nonManifoldEdges = 0`, correct Euler $\chi = 2$ for sphere/box and $\chi = 0$ for torus) and sharp-corner Hausdorff error of Dual Contouring < 10% of voxel size on an axis-aligned/rotated cube.

### M8 — Exact Corefinement CSG & Watertight Plane Slicing (`MeshCsg`)
- **Deliverables:**
  - Full Zhou/Cherchi/CGAL exact corefinement pipeline (`ExactCorefine`): `MeshBvh.intersectBvh` broadphase -> exact `orient3d` + `Rational.t` intersection vertices -> constrained 2D CDT coplanar retriangulation -> exact patch winding-number classification (with coplanar normal-parity resolution) -> float64 snap & cleanup.
  - `union`, `intersect`, `difference`, `xor`, `corefine`, N-ary `evaluate` over `csg_expr`, exact `slicePlane` / `splitByPlane` / `clipPlane` with earcut cross-section caps, plus `VoxelSdf` fallback for dirty non-manifold soups.
- **Gate:** Inclusion-exclusion volume identity $V(A \cup B) + V(A \cap B) = V(A) + V(B)$ and $V(A \setminus B) = V(A) - V(A \cap B)$ verified to `< 1e-9` across overlapping, **coplanar-face touching**, **edge-grazing**, and nested solids, with `isWatertight = true` and `selfIntersections = 0` on every output.

### M9 — Decimation, Subdivision, Isotropic Remeshing & Smoothing (`MeshRemesh`)
- **Deliverables:**
  - Garland–Heckbert QEM `decimate` with min-heap priority queue, boundary constraint planes, Hoppe wedge attribute quadrics, and triangle-inversion foldover checks.
  - `subdivideLoop` (boundary creases), `subdivideCatmullClark` (general quad/N-gon `PolyMesh.t`), `subdivideSqrt3`, `subdivideMidpoint`.
  - Botsch–Kobbelt `remeshIsotropic` (edge split/collapse/valence-flip/tangential-relaxation + `MeshBvh.closestPoint` reprojection).
  - `smooth`: `LaplacianUniform`, `LaplacianCotangent`, shrinkage-free `Taubin`, Desbrun `ImplicitMeanCurvature` (`SparseLinAlg.solveSparseSym`), and Fleishman `Bilateral` denoising.
- **Gate:** Catmull–Clark on `polyBox` converges to watertight smooth surface with exact valence rules; QEM on subdivided sphere preserves volume within `< 0.5%` at 10x reduction with zero foldovers; Taubin preserves enclosed volume within `< 1%` over 20 iterations.

### M10 — Discrete Differential Geometry & UV Parameterization (`MeshDiffGeom`, `MeshParam`)
- **Deliverables:**
  - `MeshDiffGeom`: symmetric `cotangentLaplacian` + mixed Voronoi areas, `curvature` (Gaussian, mean, principal curvatures & directions), `totalGaussianCurvature`, pre-factored Crane `prepareHeatSolver` / `heatDistances`, `dijkstraDistances` / `dijkstraPath` (`lib/graph`), `spectralModes` (`SparseLinAlg.symEigenSmallest`), and Dirichlet `harmonicField`.
  - `MeshParam`: `tutteEmbed` (uniform & cotangent), `lscm` (Lévy et al. free-boundary conformal map via `SparseLinAlg`), `autoSeamCut` (crease + cut-graph disk partitioning), skyline `packAtlas` with pixel gutter padding, end-to-end `unwrap`, and `uvDistortion` report.
- **Gate:** Discrete Gauss–Bonnet $\sum K_i A_i = 2\pi\chi$ verified to `< 1e-11` on spheres ($\chi=2$), tori ($\chi=0$), and genus-2 CSG solids ($\chi=-2$); Heat Method distances match analytical great-circle distances on refined icospheres within `< 2%`; LSCM on developable cylinder/disk achieves zero flipped triangles and `< 1e-6` conformal distortion.

### M11 — Point Clouds, Surface Reconstruction & ICP (`MeshPointCloud`)
- **Deliverables:**
  - Unboxed `MeshPointCloud.t`, `sampleMeshSurface`, `voxelDownsample`, `statisticalOutlierRemoval`, `radiusOutlierRemoval`.
  - `estimateNormals` (k-NN PCA via `MeshSpatial.kdtree` + `LinAlg.symEigen` + Hoppe MST orientation via `lib/graph`).
  - `ballPivoting` (multi-radius Bernardini et al. 1999) and `screenedPoisson` (Kazhdan–Hoppe 2013 over `SparseLinAlg.solveCg` + `MeshImplicit.marchingCubes`).
  - `icp` supporting both `PointToPoint` (`Geom3d.kabschAlign`) and `PointToPlane` (linearized 6x6 `LinAlg.solveLu`) with trimming and max-correspondence distance.
- **Gate:** ICP recovers known rigid rotations/translations (up to $30^\circ$) to RMSE `< 1e-8`; Screened Poisson reconstructs watertight sphere/torus from oriented surface samples with Hausdorff error `< 2%` of radius.

### M12 — 3D Scene Graph, Skinning, Animation & REPL (`MeshScene`, `MeshRepl`)
- **Deliverables:**
  - `MeshScene`: glTF 2.0-complete image-free scene graph, `validate` (single-parent tree + cycle + depth checks), `restPose`, `evaluateAnimation` (`Step`/`Linear`/`CubicSpline`, shortest-arc `quatSlerp`, morph weights), `evaluateSkin` (4-bone CPU linear-blend skinning + morph deltas), `flattenToMesh`, `bounds`, and `toGeom3dCamera`.
  - `MeshRepl`: pretty-printers for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`, `MeshPointCloud.t`, `MeshScene.scene`, and `MeshRepair.mesh_report`, plus `tests/repl/library_mesh.{in,expected}`.
- **Gate:** Rigid-bone skinning matches rigid node transform to `< 1e-12`; cubic-spline animation matches exact Hermite polynomial evaluation; cyclic scene graphs rejected with `MeshError.Topology`.

### M13 — `lib/mesh/io` Core Geometry Formats (`MeshStl`, `MeshObj`, `MeshPly`, `MeshOff`)
- **Deliverables:**
  - Create `lib/mesh/io/library.build` and `lib/mesh/io/README.md` (`<!-- Area: Graphics -->`).
  - `MeshStl`: ASCII/binary auto-detection (handling `"solid "` binary headers safely!), VisCAM colors, $O(1)$ `streamRead`/`streamWrite` over `ByteSource`/`ByteSink`.
  - `MeshObj`: full OBJ + PBR MTL parser/serializer preserving N-gons (`PolyMesh.t`), negative indices, smoothing groups, vertex colors, and `denyExternal`/`sandboxDirResolver`.
  - `MeshPly`: ASCII, binary LE, binary BE generic property-preserving codec (`ply_document`) + `Mesh.t`/`PolyMesh.t`/`MeshPointCloud.t` + $O(1)$ streaming.
  - `MeshOff`: `OFF`/`COFF`/`NOFF`/`CNOFF`/`STOFF`/binary OFF reader & writer.
- **Gate:** Lossless round-trip across every format variant; path-traversal `../` in `mtllib` / `map_Kd` rejected with `MeshError.ExternalRef`.

### M14 — `lib/mesh/io` 3MF Package Codec (`Mesh3mf`)
- **Deliverables:**
  - `Mesh3mf` over `lib/zip` + `lib/xml`: OPC `_rels/.rels` & `[Content_Types].xml`, 3MF Core 1.3 `<model>` / `<resources>` / `<build>` transforms / `<components>`, Materials & Properties (`<basematerials>`, `<colorgroup>`, `<texture2dgroup>`), unit conversion (`Micron`..`Meter`), and pre-inflation ZIP-bomb & XML-depth enforcement.
- **Gate:** Multi-object transformed `.3mf` assemblies round-trip with exact triangle count, volume, and base-material color preservation.

### M15 — `lib/mesh/io` Pure-SML Mesh Compression (`MeshOptCodec`, `MeshDraco`)
- **Deliverables:**
  - `MeshOptCodec`: bit-exact `EXT_meshopt_compression` v0/v1 vertex/triangle/index codecs and `FilterOctahedral`/`FilterQuaternion`/`FilterExponential`.
  - `MeshDraco`: full pure-SML Google Draco v2.2 `.drc` decoder AND encoder — rANS 8/16-bit, symbol bit-length coding, standard & valence EdgeBreaker CLERS connectivity, sequential connectivity, quantization, octahedral normals, Delta/Parallelogram/Multi-Parallelogram/Constrained-Multi-Parallelogram/TexCoord/GeometricNormal prediction, and KD-tree point clouds, all guarded by `MeshLimits`.
- **Gate:** Bit-exact round-trip of `MeshOptCodec` and quantized bounded-error round-trip of `MeshDraco` across EdgeBreaker, sequential, and KD-tree point clouds; cross-validated in `M21` against upstream `draco_encoder` & `draco_decoder`.

### M16 — `lib/mesh/io` Complete glTF 2.0 / GLB & Unified Dispatcher (`MeshGltf`, `MeshFormat`)
- **Deliverables:**
  - `MeshGltf`: complete `.gltf` & `.glb` reader, structural validator (`validateAsset`), and writer over `lib/json`, `lib/binary`, `lib/png`, `lib/jpeg`, `MeshOptCodec`, and `MeshDraco`: all component types (`5120`–`5126`), normalized attributes, interleaved strides, sparse accessors, all primitive modes, data URIs + `sandboxDirResolver`, skins, morph targets, animations, cameras, and all targeted Khronos extensions (`KHR_materials_unlit`, `emissive_strength`, `ior`, `specular`, `transmission`, `clearcoat`, `sheen`, `pbrSpecularGlossiness`, `KHR_texture_transform`, `KHR_lights_punctual`, `KHR_mesh_quantization`, `EXT_mesh_gpu_instancing`, `EXT_meshopt_compression`, `KHR_draco_mesh_compression`).
  - `MeshFormat`: magic-byte & extension auto-detection across all 9 formats with transparent `.gz`/`.zst` decompression via `lib/compress`.
- **Gate:** Round-trip glTF & GLB assets (uncompressed, meshopt-compressed, and Draco-compressed, with PBR textures, skinning, morph targets, and animations) pass `validateAsset` with zero errors (and pass Khronos `gltf_validator` in `M21`).

### M17 — `lib/mesh/draw` Vector Bridge, Overlays & `VizFigure` Gallery (`MeshDrawTheme`, `MeshDraw`)
- **Deliverables:**
  - Create `lib/mesh/draw/library.build` and `lib/mesh/draw/README.md` (`<!-- Area: Graphics -->`).
  - `MeshDrawTheme`: 6 curated themes (`studio`, `blueprint`, `clay`, `cadShaded`, `darkInspect`, `wireframePaper`).
  - `MeshDraw`: `meshToNode3d`, `polyMeshToNode3d`, `sceneToNode3d`, scalar-field `ColorPalette` mapping with `VizLegend` colorbars, diagnostic overlays (wireframe, boundary, non-manifold, normal quivers, BVH boxes, OBB, point clouds), `autoOrbitCamera`, `fourViewCameras`, `meshPanel`, `fourViewSheet`, `comparisonSheet`, and deterministic `Figure:` doc-comment blocks for `runedoc` (`ARTIFACT_LIBS`).
- **Gate:** Deterministic SVG output via `SvgDraw.fromDraw` and PDF output via `PdfDraw.fromDraw`; zero dependency on `lib/mesh/io`, `lib/svg`, `lib/pdf`, or `lib/png`.

### M18 — `lib/mesh/draw` Pure-SML PBR Software Rasterizer & BVH Ray Tracer (`MeshRender`)
- **Deliverables:**
  - Tile-binned perspective-correct glTF 2.0 Metallic-Roughness GGX PBR software rasterizer with mipmapped texture sampling, normal maps, alpha-mask/blend, punctual lights + hemisphere IBL, MSAA, ACES/AgX/Reinhard/Linear tonemapping, and diagnostic render modes (`RenderNormals`, `RenderUvChecker`, `RenderMatCap`, `RenderDepth`, `RenderWireframe`).
  - Deterministic seeded BVH ray tracer (`rayTraceMesh`, `rayTraceScene`) with soft shadows, cosine-weighted Ambient Occlusion, and specular reflections.
  - `renderTurntable` & `renderAnimation` frame generators producing `Image.t list`.
- **Gate:** Deterministic pixel-exact renders under fixed seed; energy-conservation sanity check (albedo $\le 1$ under uniform white furnace never exceeds `1.0`); normal-map and UV-checker golden images verified.

### M19 — Unit, QuickCheck Property Suites & Benchmarks (`tests/lib/mesh*`)
- **Deliverables:**
  - Comprehensive unit & `lib/test/property` QuickCheck suites under `tests/lib/mesh/`, `tests/lib/mesh-io/`, and `tests/lib/mesh-draw/`.
  - Deterministic `-O2 --count` benchmark harness `tests/lib/mesh/bench.sml`.

### M20 — 16 MiB Fixed-Heap Bomb-Bound & Streaming Proof (`lib/mesh/@bomb-bound`)
- **Deliverables:**
  - `tests/runner/mesh-bomb-bound.sml` wired into `tests/runner/tools.sml` and executed under `bin/runevm --heap 16M` verifying all adversarial bomb rejections and $O(1)$ streaming STL/PLY workloads below.

### M21 — 3-Tier External Differential Conformance Suite (`bin/rune-external meshconf`)
- **Deliverables:**
  - `tests/runner/meshconf.sml` wired into `tests/runner/external-main.sml` and `Makefile`, passing `--no-oracle` offline KATs and `--require-oracles` live differential checks against `trimesh`/`scipy`, `assimp`, `manifold3d`/`pymeshlab`/`CGAL`, Khronos `gltf_validator`, and Google `draco_encoder`/`draco_decoder`, plus external corpus flags.

### M22 — 6 `RuneOnly` Examples, `runedoc` Visual Gallery, CI/Repo Wiring & Final Sign-Off
- **Deliverables:**
  - 6 standalone examples under `examples/mesh/` wired into `tests/runner/exampleprojects.sml`.
  - Complete repository wiring (`Makefile`, `AGENTS.md`, `components.tsv`, `tools.sml`, `external-main.sml`, `tests/repl/library_mesh.{in,expected}`), `make docs && make check-docs`, and full verification sign-off.

---

## Numerical Accuracy Contracts & Property Invariants

| Subsystem | Quantitative Tolerance / Invariant | Verification Method |
|---|---|---|
| `Geom3d` (`orient3d`, `insphere`, `rayTriangle3`, `mat4Decompose`) | Exact sign agreement with arbitrary-precision `IntInf` on collinear, coplanar, near-degenerate, and cospherical perturbations; zero ray leaks along shared triangle edges; `mat4Compose (valOf (mat4Decompose m))` matches `m` to `< 1e-12` | QuickCheck exactness & permutation symmetry + shared-diagonal ray grid |
| `Mesh` & `PolyMesh` | `MikkTSpace` tangent frames orthonormal (`|t.n| < 1e-12`, `||t|| = 1`) and `sign in {~1.0, 1.0}`; negative-det `transform` preserves outward signed volume sign; `PolyMesh.toMesh Earcut` conserves total polygon area to `< 1e-12` | Unit & QuickCheck invariants |
| `HalfEdge` | `verifyInvariants` holds after every Euler operator; `eulerCharacteristic` satisfies $V - E + F = 2 - 2g - b$; lossless `PolyMesh` round-trip | Random Euler-op fuzzing + closed/open genus $0..3$ solids |
| `MeshBvh` & `MeshSpatial` | `rayCast`, `rayAllHits`, `closestPoint`, `queryBox`, `intersectBvh`, `selfIntersections`, KD-tree `nearestK`, and Octree queries match brute-force references identically; `windingNumber` equals `1.0` inside and `0.0` outside watertight solids to `< 1e-12` | QuickCheck differential against brute-force $O(N)$/$O(N^2)$ |
| `MeshHull` | Every input point has `orient3d <= 0` against every hull face; every Delaunay tetrahedron has `orient3d > 0` and empty circumsphere (`insphere <= 0`); GJK/EPA matches analytical sphere/box distances & overlaps to `< 1e-9` | Exact predicate verifier + live `scipy.spatial.{ConvexHull,Delaunay}` differential |
| `MeshRepair` & `MeshOpt` | Exact analytical surface area, volume, centroid, and inertia tensor to `< 1e-11` on boxes, spheres, cylinders, tori, and rigid-transformed solids; `optimizeAll` preserves exact triangle set & signed volume while reducing ACMR | Analytical formulas + live `trimesh` mass-property differential |
| `MeshImplicit` & `MeshCsg` | Marching Cubes 33 & Dual Contouring outputs are watertight manifold (`boundaryEdges = 0`, `nonManifoldEdges = 0`); exact CSG satisfies inclusion-exclusion volume identity to `< 1e-9` on overlapping, coplanar-touching, and edge-grazing solids with `selfIntersections = 0` | Algebraic CSG laws + live `manifold3d` / `CGAL` differential |
| `MeshRemesh`, `MeshDiffGeom` & `MeshParam` | Discrete Gauss–Bonnet $\sum K_i A_i = 2\pi \chi$ to `< 1e-11`; Heat Method geodesics within `< 2%` of exact great-circle distance on refined spheres; QEM decimation introduces zero inverted normals; LSCM produces zero flipped triangles on topological disks | Analytical curvature/geodesics + `pymeshlab` differential |
| `MeshPointCloud` | ICP recovers rigid transforms (up to $30^\circ$ rotation) to RMSE `< 1e-8`; Screened Poisson & Ball-Pivoting reconstruct closed manifolds with Hausdorff error `< 2%` of bounding radius | Synthetic ground-truth recovery |
| `MeshStl`, `MeshObj`, `MeshPly`, `MeshOff`, `Mesh3mf` | Lossless round-trip across ASCII/binary STL, OBJ/MTL, ASCII/LE/BE PLY, OFF, and 3MF; streaming STL/PLY matches in-memory decode bit-for-bit | QuickCheck round-trip + `assimp` / `trimesh` bidirectional interop |
| `MeshOptCodec`, `MeshDraco`, `MeshGltf` | `MeshOptCodec` bit-exact round-trip & upstream `meshoptimizer` parity; `MeshDraco` lossless topology + bounded quantization error `<= 2^{-bits}` + bidirectional `draco_encoder`/`draco_decoder` interop; every emitted `.gltf`/`.glb` passes Khronos `gltf_validator` with `0` errors | Bidirectional upstream CLI + Khronos `gltf_validator` |
| `MeshDraw` & `MeshRender` | Deterministic byte-identical SVG/PNG outputs under fixed seed; white-furnace PBR albedo energy conservation ($\le 1.0$); ray-traced depth/normals match rasterized depth/normals to subpixel tolerance | Golden visual & numerical furnace checks |

---

## 16 MiB Fixed-Heap Bomb-Bound & Streaming Proof (`lib/mesh/@bomb-bound`)

Implemented in `tests/runner/mesh-bomb-bound.sml` and wired as
`lib/mesh/@bomb-bound` (run under `bin/runevm --heap 16M`):

1. **Adversarial Input Bomb Rejection (All Rejected Pre-Allocation with `MeshError` `LimitExceeded` / `Format` / `Compression` / `Topology` / `ExternalRef`):**
   - **Binary STL Triangle-Count Overflow Bomb:** 84-byte binary STL header declaring `0x7FFFFFFF` triangles inside a 134-byte buffer.
   - **PLY Huge Element / List-Arity Bomb:** PLY header claiming `element vertex 999999999` or a face list count of `50000000` inside a 200-byte file.
   - **OBJ Massive Face-Arity & Path-Traversal Bomb:** Single `f` line with `maxPolygonArity + 1` corners, and `mtllib ../../../etc/passwd` rejected under `denyExternal` and `sandboxDirResolver`.
   - **OFF Vertex/Face Count Overflow Bomb:** `OFF\n1000000000 1000000000 0` inside a 32-byte input.
   - **3MF ZIP-Bomb & XML Billion-Laughs Bomb:** Tiny compressed `.3mf` inflating past `maxDecompressedBytes`, archive with `maxZipEntries + 1` entries, and deeply nested XML `<object>` / entity expansion.
   - **glTF / GLB Cyclic Node Graph & Deep Hierarchy Bomb:** Node `0 -> 1 -> 0` cycle and depth `maxSceneDepth + 1` linear chain rejected by `MeshScene.validate`.
   - **glTF Sparse Accessor & Buffer-View OOB Bomb:** Sparse count exceeding `maxVertices` or byte offset/stride overflowing buffer length.
   - **glTF Embedded Image Decompression Bomb:** Tiny PNG/JPEG data URI declaring 65,536 x 65,536 dimensions exceeding `maxTextureBytes`.
   - **Meshopt Decompression Bomb:** Crafted `EXT_meshopt_compression` metadata declaring `count * byteStride > maxDecompressedBytes`.
   - **Draco Bitstream / rANS / EdgeBreaker Bomb:** Crafted `.drc` header declaring huge `numFaces` / `numEncodedSymbols` or malformed rANS table sum / truncated EdgeBreaker `CLERS` stream.
   - **CSG & Voxel Complexity Bomb:** `MeshCsg` input exceeding `maxCsgTriangles` and `MeshImplicit.sampleSdf` / `voxelize` grid exceeding `maxVoxelCells`.
   - **`.gz`/`.zst` Compressed Mesh Wrapper Bomb:** Compressed stream exceeding `maxDecompressedBytes` inside `MeshFormat.loadMesh`.
2. **Constant-Memory Streaming Proofs Inside the Same 16 MiB Heap:**
   - Stream-write and stream-read a **150,000-triangle** binary STL mesh via `MeshStl.streamWrite` / `MeshStl.streamRead` verifying exact triangle count and bounding box inside `< 16 MiB` total VM heap.
   - Stream-write and stream-read a **100,000-vertex / 200,000-triangle** binary little-endian PLY mesh via `MeshPly.streamWriteMesh` / `MeshPly.streamRead` verifying exact vertex/face counts and checksum inside `< 16 MiB` total VM heap.

---

## 3-Tier External Differential Conformance Runner (`bin/rune-external meshconf`)

Implemented in `tests/runner/meshconf.sml` and wired into
`tests/runner/external-main.sml` (`bin/rune-external meshconf`):

- **Tier 1 (`--no-oracle`, always runnable offline in `make check` / CI):**
  - Exact `orient3d`/`insphere` Shewchuk torture vectors; analytical primitive area, volume, centroid, Euler $\chi$, and inertia tensors; Gauss–Bonnet & Heat Method geodesic KATs; exact coplanar/grazing CSG volume & manifold KATs; 3D QuickHull & Delaunay circumsphere KATs; GJK/EPA contact KATs; lossless STL/OBJ/PLY/OFF/3MF/glTF/GLB/meshopt/Draco round-trips; white-furnace PBR & ray-trace invariants.
- **Tier 2 (`--require-oracles`, live differential testing against installed engines):**
  - Auto-probes host tools and skips cleanly with installation instructions when absent unless `--require-oracles` is passed:
    - **`trimesh` & `scipy.spatial` (Python):** cross-checks OBJ/STL/PLY/OFF/3MF/glTF/GLB loading, volume/area/inertia/watertight/Euler, 3D `ConvexHull` & `Delaunay` volumes, and ray-mesh intersections.
    - **`assimp` CLI (`libassimp-dev` / `assimp-utils`):** cross-validates OBJ/MTL, STL, PLY, OFF, and glTF 2.0/GLB export/import parity.
    - **`manifold3d` / `pymeshlab` / `CGAL`:** cross-checks exact CSG `Union`/`Intersection`/`Difference`/`Xor` volumes & manifoldness, QEM decimation, Loop/Catmull–Clark subdivision, and isotropic remeshing.
    - **Khronos `gltf_validator`:** validates EVERY `.gltf` and `.glb` emitted by `MeshGltf` (plain, PBR-textured, skinned, animated, quantized, meshopt, and Draco) expecting `0` errors.
    - **Google `draco_encoder` & `draco_decoder` (`draco-tools` / `libdraco-dev`):** encodes test meshes with Google's `draco_encoder` -> decodes with `MeshDraco.decodeMesh` AND encodes with `MeshDraco.encodeMesh` -> decodes with Google's `draco_decoder`, checking vertex/index/normal/UV parity within quantization bounds!
  - Documented Ubuntu / Python setup for full Tier-2 runs:
    `sudo apt install assimp-utils libassimp-dev libdraco-dev libcgal-dev python3-scipy`
    (plus optional venv `pip install trimesh manifold3d pymeshlab` and Khronos `gltf_validator` binary).
- **Tier 3 (Real-World External Corpus Hooks):**
  - `--gltf-corpus DIR` — runs `MeshGltf.readFile` + `validateAsset` + `MeshScene.flattenToMesh` across the official Khronos `glTF-Sample-Assets` repository (including PBR, skinning, morph targets, animations, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression` models).
  - `--thingi-corpus DIR` — runs `MeshFormat.loadMeshFile` + `MeshRepair.inspect` + `MeshBvh.build` across Thingi10K / Stanford 3D Scanning Repository models (`.stl`, `.ply`, `.off`, `.obj`).
  - `--draco-corpus DIR` — decodes arbitrary upstream `.drc` bitstreams and cross-checks vertex/face counts and bounding boxes against `draco_decoder`.

---

## Performance Benchmarks (`tests/lib/mesh/bench.sml`, `-O2 --count`)

Deterministic instruction-count and throughput benchmarks run at `-O2 --count`:
1. `MeshBvh`: Binned SAH vs. Morton LBVH build + 10,000 primary & shadow rays on a 20,480-triangle icosphere.
2. `MeshHull`: Exact 3D QuickHull and 3D Bowyer–Watson Delaunay tetrahedralization on 2,000 deterministic points.
3. `MeshCsg`: Exact corefinement `Union` & `Difference` on subdivided overlapping spheres/boxes (5,000 triangles).
4. `MeshRemesh`: Garland–Heckbert QEM 80% decimation and Botsch–Kobbelt isotropic remeshing on a 10,000-triangle mesh.
5. `MeshDiffGeom` & `MeshParam`: Cotangent Laplacian + Crane Heat Method geodesic solve + LSCM UV unwrapping on a 4,000-vertex mesh.
6. `MeshImplicit`: Marching Cubes 33 and QEF Dual Contouring on a $64^3$ SDF grid.
7. `MeshGltf` / `MeshDraco` / `MeshOptCodec`: Encode & decode throughput on a 20,000-triangle mesh with normals and UVs.
8. `MeshRender`: 256 x 256 2x-MSAA glTF PBR software rasterization vs. 128 x 128 4-SPP BVH AO ray trace.

---

## Standalone `RuneOnly` Examples (`examples/mesh/`)

All 6 examples build via `.build` files under `examples/mesh/`, accept `--out DIR` for generated 3D/SVG/PDF/PNG artifacts, and register in `tests/runner/exampleprojects.sml` with `gate = RuneOnly`:

1. **`examples/mesh/csg_bracket_and_3mf_export.build`** (`libraries = ["geom2d", "geom3d", "mesh", "mesh/io", "mesh/draw", "color", "font", "draw", "svg", "svg/draw", "viz"]`) —
   Constructs a parametric mechanical mounting bracket by extruding a 2D profile with mounting holes (`MeshPrim.extrude2d`), performing exact corefinement CSG (`MeshCsg.difference` / `union` with cylindrical bosses and counterbores), verifying `isWatertight`, computing exact Mirtich–Eberly volume and principal moments of inertia (`MeshRepair.massProperties`), exporting binary STL and 3MF (`MeshStl`, `Mesh3mf`), and rendering a 4-view engineering drawing (`MeshDraw.fourViewSheet`) to SVG.
2. **`examples/mesh/gltf_pbr_draco_and_render.build`** (`libraries = ["geom3d", "mesh", "mesh/io", "mesh/draw", "color", "image", "png"]`) —
   Builds a multi-node hierarchical PBR scene with procedural checker/normal textures (`Image.t`), metallic-roughness + clearcoat materials, MikkTSpace tangents, and keyframe animation; encodes both `EXT_meshopt_compression` and `KHR_draco_mesh_compression` `.glb` archives (`MeshGltf`), validates and reloads them, evaluates animation frames, and renders a high-quality PBR preview and animated APNG turntable (`MeshRender.renderTurntable` -> `Png.encodeAnimation`).
3. **`examples/mesh/geometry_processing_pipeline.build`** (`libraries = ["geom3d", "mesh", "mesh/io", "mesh/draw", "color", "font", "draw", "svg", "svg/draw", "pdf", "pdf/draw", "viz"]`) —
   Runs a full `CGAL`/`libigl` geometry-processing pipeline: punctures and repairs a mesh (`MeshRepair.fillHoles`), smooths with shrinkage-free Taubin (`MeshRemesh.smooth`), simplifies via QEM (`MeshRemesh.decimate`), computes Gaussian/mean curvature and Crane Heat Method geodesics (`MeshDiffGeom`), automatically unwraps UVs (`MeshParam.unwrap`), optimizes vertex cache & meshlets (`MeshOpt`), and exports a multi-panel `VizFigure` comparison sheet to SVG and PDF.
4. **`examples/mesh/pointcloud_poisson_icp_and_delaunay.build`** (`libraries = ["random", "geom3d", "mesh", "mesh/io", "mesh/draw", "color", "image", "png"]`) —
   Samples noisy oriented point clouds from a genus-1 torus, applies a known rigid misalignment, recovers alignment via Point-to-Plane ICP (`MeshPointCloud.icp`), estimates & MST-orients normals, reconstructs surfaces via Screened Poisson, Ball-Pivoting, and 3D Delaunay Alpha Shapes (`MeshHull.alphaShape`), writes binary PLY, and renders shaded comparison previews to PNG.
5. **`examples/mesh/implicit_dual_contouring_and_raytrace.build`** (`libraries = ["random", "geom3d", "mesh", "mesh/draw", "color", "image", "png"]`) —
   Composes analytical smooth-blended CSG SDFs (`MeshImplicit.sdfSmoothUnion`, `sdfDiff`), extracts both Marching Cubes 33 and sharp-feature QEF Dual Contouring meshes, builds a binned SAH BVH (`MeshBvh`), and renders a soft-shadowed Ambient-Occlusion ray-traced studio image (`MeshRender.rayTraceScene`) to PNG.
6. **`examples/mesh/streaming_stl_ply_and_gjk_collision.build`** (`libraries = ["io", "geom3d", "mesh", "mesh/io"]`) —
   Streams a large procedural mesh through `MeshStl.streamWrite`/`streamRead` and `MeshPly.streamWriteMesh`/`streamRead` in $O(1)$ memory, builds exact 3D convex hulls and OBBs (`MeshHull`), and runs GJK distance & EPA penetration queries across animated collision trajectories.

---

## Repository Wiring & Final Verification Checklist (`M22`)

When implementation milestones `M1`–`M21` complete, `M22` wires and verifies:

- **`Makefile`:**
  - Append `mesh mesh/io mesh/draw` to `REPL_LIBS`.
  - Append `mesh/io mesh/draw` to `DOCS_DEDICATED_LIBS` (so `mesh` runs through `DOC_LIBS` and `mesh/io`, `mesh/draw` use dedicated targets).
  - Append `mesh/draw` to `ARTIFACT_LIBS` (`runedoc` deterministic SVG visual galleries), defining `DOCS_MESH_IO` (`--out docs/lib/mesh-io`), `DOCS_MESH_DRAW` (`--out docs/lib/mesh-draw`), updating `doc_flags` for `mesh/draw` alongside `gis/viz`, adding `--library-page mesh/io mesh-io --library-page mesh/draw mesh-draw` to `DOCS_OVERVIEW`, adding `--check` lines for `DOCS_MESH_IO` and `DOCS_MESH_DRAW`, and adding `--library mesh --library mesh/io --library mesh/draw` to `bin/rune-external.rbc`.
- **`AGENTS.md`:**
  - Append `lib/mesh`, `lib/mesh/io`, `lib/mesh/draw`, and `examples/mesh/` (along with `bin/rune-external meshconf`, `tests/runner/meshconf.sml`) to the `RuneOnly` library list referencing `docs/plans/lib/mesh.md`, `D1`/`D2`.
- **`tests/runner/`:**
  - `components.tsv`: register `lib/mesh/*`, `tests/lib/mesh*`, `examples/mesh/*`, `tests/runner/mesh*` under `mesh`, `mesh/io`, `mesh/draw`.
  - `tools.sml`: register `lib/mesh/@bomb-bound` and `tests/lib/mesh*` suites.
  - `exampleprojects.sml`: register all 6 `RuneOnly` examples under `examples/mesh/`.
  - `external-main.sml`: add `| main ("meshconf" :: args) = MeshConf.run args` and update usage string.
  - `tests/repl/library_mesh.{in,expected}`: verify REPL pretty-printer installation for `MeshRepl`.
- **`runedoc` & Documentation Sync:**
  - Author `lib/mesh/README.md`, `lib/mesh/io/README.md`, and `lib/mesh/draw/README.md` with `<!-- Area: Graphics -->`.
  - Run `make docs && make check-docs` and commit generated `docs/lib/{mesh,mesh-io,mesh-draw,README.md,depends.md,index/*}` including `docs/lib/mesh-draw/artifacts.tsv` & SVGs.
- **Verification Gates (under WSL2 memory guard `systemd-run --user` scope, capped `-j 6`):**
  - `RUNE_LINT=2 bin/rune --library mesh --library mesh/io --library mesh/draw --basis-check`
  - `bin/rune-test run --level milestone --changed -j 6`
  - `bin/rune-test run 'lib/mesh/@bomb-bound' -j 1`
  - `bin/rune-test run 'repl/*' -j 4`
  - `bin/rune-external meshconf --no-oracle` (and `--require-oracles` on an oracle-equipped machine)
  - `make check` (`0` failures, `0` warnings; zero diff in `rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`, or `tests/runner/libhosts.sml`).

---

## References

- Shewchuk, J. R. (1997). *Adaptive Precision Floating-Point Arithmetic and Fast Robust Geometric Predicates*. Discrete & Computational Geometry, 18(3), 305–363.
- Woop, S., Benthin, C., & Wald, I. (2013). *Watertight Ray/Triangle Intersection*. Journal of Computer Graphics Techniques (JCGT), 2(1), 65–82.
- Wald, I. (2007). *On Fast Construction of SAH-Based Bounding Volume Hierarchies*. IEEE Symposium on Interactive Ray Tracing.
- Karras, T. (2012). *Maximizing Parallelism in the Construction of BVHs, Octrees, and k-d Trees* (LBVH Morton codes). HPG 2012.
- Jacobson, A., Kavan, L., & Sorkine-Hornung, O. (2013). *Robust Inside-Outside Segmentation using Generalized Winding Numbers*. ACM SIGGRAPH.
- Edelsbrunner, H., & Mücke, E. P. (1990). *Simulation of Simplicity: A Technique to Cope with Degenerate Cases in Geometric Algorithms*. ACM TOG, 9(1), 66–104.
- Edelsbrunner, H., & Mücke, E. P. (1994). *Three-Dimensional Alpha Shapes*. ACM TOG, 13(1), 43–72.
- Zhou, Q., Grinspun, E., Zorin, D., & Jacobson, A. (2016). *Mesh Arrangements for Solid Geometry*. ACM SIGGRAPH.
- Cherchi, G., Livesu, M., Scateni, R., & Attene, M. (2020). *Fast and Robust Mesh Arrangements using Floating-Point Arithmetic*. ACM SIGGRAPH Asia.
- Mikkelsen, M. (2008). *Simulation of Wrinkled Surfaces Revisited* (MikkTSpace). Master's Thesis, University of Copenhagen.
- Mirtich, B. (1996). *Fast and Accurate Computation of Polyhedral Mass Properties*. Journal of Graphics Tools, 1(2), 31–50.
- Liepa, P. (2003). *Filling Holes in Meshes*. Eurographics Symposium on Geometry Processing (SGP).
- Forsyth, T. (2006). *Linear-Speed Vertex Cache Optimisation*.
- Garland, M., & Heckbert, P. S. (1997). *Surface Simplification Using Quadric Error Metrics*. ACM SIGGRAPH.
- Loop, C. (1987). *Smooth Subdivision Surfaces Based on Triangles*; Catmull, E., & Clark, J. (1978). *Recursively Generated B-Spline Surfaces on Arbitrary Topological Meshes*; Kobbelt, L. (2000). *$\sqrt{3}$-Subdivision*.
- Botsch, M., & Kobbelt, L. (2004). *A Remeshing Approach to Multiresolution Modeling*. Eurographics SGP.
- Taubin, G. (1995). *A Signal Processing Approach to Fair Surface Design*; Desbrun, M., Meyer, M., Schröder, P., & Barr, A. H. (1999). *Implicit Fairing of Irregular Meshes using Diffusion and Curvature Flow*; Fleishman, S., Drori, I., & Cohen-Or, D. (2003). *Bilateral Mesh Denoising*.
- Meyer, M., Desbrun, M., Schröder, P., & Barr, A. H. (2003). *Discrete Differential-Geometry Operators for Triangulated 2-Manifolds*.
- Crane, K., Weischedel, C., & Wardetzky, M. (2013). *Geodesics in Heat: A New Approach to Computing Distance Based on Heat Flow*. ACM TOG, 32(5).
- Lévy, B., Petitjean, S., Ray, N., & Maillot, J. (2002). *Least Squares Conformal Maps for Automatic Texture Atlas Generation*. ACM SIGGRAPH.
- Chernyaev, E. V. (1995). *Marching Cubes 33: Construction of Topologically Correct Isosurfaces*; Lewiner, T., Lopes, H., Vieira, A. W., & Tavares, G. (2003). *Efficient Implementation of Marching Cubes' Cases with Topological Guarantees*.
- Ju, T., Losasso, F., Schaefer, S., & Warren, J. (2002). *Dual Contouring of Hermite Data*. ACM SIGGRAPH.
- Bernardini, F., Mittleman, J., Rushmeier, H., Silva, C., & Taubin, G. (1999). *The Ball-Pivoting Algorithm for Surface Reconstruction*. IEEE TVCG.
- Kazhdan, M., & Hoppe, H. (2013). *Screened Poisson Surface Reconstruction*. ACM TOG, 32(3).
- Khronos Group (2021). *glTF 2.0 Specification (ISO/IEC 12113:2022)* & Official Khronos Extension Registry (`KHR_materials_*`, `KHR_lights_punctual`, `KHR_mesh_quantization`, `KHR_draco_mesh_compression`, `EXT_meshopt_compression`, `EXT_mesh_gpu_instancing`).
- Google (2018). *Draco 3D Data Compression Bitstream Specification* (EdgeBreaker, rANS, Parallelogram & KD-tree coding).
- 3MF Consortium (2020). *3D Manufacturing Format Core Specification v1.3.0 & Materials and Properties Extension*.

---

## Outcome

All 23 roadmap milestones (`M0`–`M22`) landed on `2026-12-23`, delivering two
targeted `RuneOnly` cross-library refactors (`lib/geom3d`, `lib/geom2d`) and
three strictly acyclic, `RuneOnly` pure-SML '97 libraries (`lib/mesh`,
`lib/mesh/io`, `lib/mesh/draw`) totaling 31 sealed demand-loaded public modules
under `Area: Graphics`, with zero C FFI, zero `_prim`, zero `allowAddress`, and
zero modifications to `lib/draw`, compiler/tool build plans (`rune.plan`,
`runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`), or
`tests/runner/libhosts.sml`.

### Delivered Artifacts

- **Cross-Library Refactors (`M1`):**
  - `lib/geom3d` (`GEOM3D`): 18 additions — adaptive-exact `orient3d`/`insphere`
    with dyadic `IntInf` fallback, `fromCols4`/`toCols4`/`transpose4`/`det4`/
    `mat4Compose`/`mat4Decompose`/`normalMatrix4`/`quatFromMat4`,
    `boxSurfaceArea3`/`boxVolume3`, `triangleNormal3`/`triangleArea3`/
    `barycentric3`, `rayBox3`, watertight Woop 2013 `rayTriangle3`, and Ericson
    `closestPointTriangle3`, tested in `tests/lib/geom3d/mesh_queries.sml`.
  - `lib/geom2d` (`GEOM2D_MESH`): constrained earcut triangulation for simple
    polygons with holes (`triangulatePolygon`), tested in
    `tests/lib/geom2d/earcut.sml`.
- **Core Geometry Engine (`lib/mesh`, `M2`–`M12`, 19 sealed modules):**
  `MeshError`, `MeshLimits`, `Mesh`, `PolyMesh`, `HalfEdge`, `MeshPrim`,
  `MeshBvh`, `MeshSpatial`, `MeshHull`, `MeshRepair`, `MeshOpt`,
  `MeshImplicit`, `MeshCsg`, `MeshRemesh`, `MeshDiffGeom`, `MeshParam`,
  `MeshPointCloud`, `MeshScene`, and `MeshRepl` (zero `image`/`json`/`xml`/
  `zip`/`draw`/`io` direct dependencies; migrated sparse linear algebra onto
  `lib/sparse` `SparseMat`/`SparseDirect`/`SparseKrylov`/`SparsePrecond`/
  `SparseEigen` when rebased onto `origin/master` `525f8ce579`; wired into
  `REPL_LIBS` with `tests/repl/library_mesh.{in,expected}`).
- **3D Asset & Compression Codecs (`lib/mesh/io`, `M13`–`M16`, 9 sealed modules):**
  `MeshStl`, `MeshObj`, `MeshPly`, `MeshOff`, `Mesh3mf`, `MeshOptCodec`,
  `MeshDraco` (pure-SML decode and encode), `MeshGltf` (glTF 2.0 / GLB +
  Khronos extensions), and `MeshFormat` (auto-detecting dispatcher with
  transparent `.gz`/`.zst` support).
- **Visualization, PBR Rasterizer & BVH Ray Tracer (`lib/mesh/draw`, `M17`–`M18`, 3 sealed modules):**
  `MeshDrawTheme`, `MeshDraw` (`Draw3d` bridge, diagnostic overlays, `VizFigure`
  4-view & comparison sheets, registered in `ARTIFACT_LIBS` with 5 deterministic
  `runedoc` SVG galleries), and `MeshRender` (pure-SML GGX PBR software
  rasterizer + deterministic BVH ray tracer).
- **Tests, Proofs, Conformance, Examples & Docs (`M19`–`M22`):**
  Unit, QuickCheck, adversarial/challenger regression suites and `-O2 --count`
  benchmarks (`tests/lib/mesh/*`, `tests/lib/mesh/io/*`, `tests/lib/mesh/draw/*`),
  16 MiB fixed-heap bomb-bound & streaming proof
  (`tests/runner/mesh-bomb-bound.sml`), 3-tier differential conformance runner
  (`tests/runner/meshconf.sml`, `bin/rune-external meshconf`), 6 `RuneOnly`
  examples (`examples/mesh/*.{build,sml}`), 34 measured `slow` entries in
  `tests/runner/levels.tsv`, full `runedoc` documentation
  (`docs/lib/{mesh,mesh-io,mesh-draw}` + overview/index), and complete wiring in
  `Makefile`, `AGENTS.md`, and `tests/runner/`.

### Verification Gates

All heavy build, documentation, and test commands were executed under the WSL2
cgroup v2 memory-guarded scope (`systemd-run --user --scope`,
`MemoryHigh=18G`, `MemoryMax=22G`, `MemorySwapMax=4G`):

| Gate | Command | Result |
|---|---|---|
| Full Build | `make -j 6 all repl bin/rune-test bin/rune-doc-check bin/rune-external` | **PASS** (rebuilt on `origin/master` `525f8ce579`, zero warnings/errors) |
| Basis & Export Boundary | `RUNE_LINT=2 bin/rune --lib lib --library geom2d --library geom3d --library mesh --library mesh/io --library mesh/draw --basis-check` | **PASS** (`basis-check: OK (968 files)`) |
| Documentation Generation | `make -j 6 docs` | **PASS** (generated `docs/lib/{mesh,mesh-io,mesh-draw}`, updated `docs/lib/{geom2d,geom3d}`, overview 47 files, and refreshed `source_hash` in `docs/lib/{viz,plot,graphviz,gis-viz,nlp-viz}/artifacts.tsv`) |
| Documentation Freshness & Lint | `make -j 6 check-docs` | **PASS 13 / 13** (`lint-docs: OK`, `docs/figures` across all 6 `ARTIFACT_LIBS`, and every `runedoc --check`) |
| Geometry, Mesh, Examples & REPL Suites | `bin/rune-test run --no-build -j 4 'lib/geom2d/*' 'lib/geom3d/*' 'lib/mesh/*' 'lib/mesh/io/*' 'lib/mesh/draw/*' 'lib/examples/mesh/*'` + REPL transcript check | **PASS** (51/51 library & example tests on `origin/master` + zero diff on `tests/repl/library_mesh.expected`) |
| Runner, Levels & Install Gates | `bin/rune-test run -j 4 --strict 'runner/components' 'runner/levels' 'runner/example-project-inventory' 'scenarios/install/rbc'` | **PASS** (`runner/components` `0` problems, `runner/levels` within 11,500 s budget, `runner/example-project-inventory` and `scenarios/install/rbc` PASS) |
| 16 MiB Fixed-Heap `@bomb-bound` Proof | `bin/rune-test run --no-build -j 1 'lib/mesh/@bomb-bound'` | **PASS 6 / 6** (`37.2 s` wall, `34.8 s` CPU under 16 MiB fixed heap) |
| Differential Conformance (`meshconf`) | `bin/rune-external meshconf --no-oracle` / `bin/rune-external meshconf -v` | **PASS 7 / 7** offline KATs (`0` fail, `10` skipped) and **PASS 8 / 8** with live host `scipy.spatial` parity (`0` fail, `9` skipped absent optional oracles) |
| Hygiene & Artifact Audits | ASCII scan, forbidden-token scan, `docs/lib/mesh-draw/fig/*.svg` inspection, `git diff` boundary check | **PASS** (`0` non-ASCII bytes in all 107 source/test/example/build/README files; `0` `_prim`/`_overload`/`allowPrim`/`allowAddress`/`RuneForeign`; `5` SVGs totaling `92,300` B, max `24,964` B; `lib/draw`, all `*.plan`, `libhosts.sml`, and `notes/` untouched) |

### Scale Benchmarks (`tests/lib/mesh/bench.sml`, `-O2 --count -- --bench`)

Compiled with `bin/rune -O2` and executed via `bin/runevm --count ... -- --bench`
(`3,868,179,988` VM instructions, `1,886,740,032` bytes allocated, `62,086,997`
objects allocated):

| Workload | Scale | Time (ms) | Throughput | Details |
|---|---|---:|---:|---|
| `1a. MeshBvh.build (BinnedSah)` | 20,480 tris | 1,366.9 | 14,983 tri/s | `10k rays=1117.5ms` |
| `1b. MeshBvh.build (LbvhMorton)` | 20,480 tris | 516.2 | 39,671 tri/s | `10k rays=1221.8ms` |
| `2a. MeshHull.convexHull` | 2,000 points | 105.4 | 18,983 pt/s | `hullTris=610` |
| `2b. MeshHull.delaunay3d` | 2,000 points | 513.3 | 3,896 pt/s | `tets=11946` |
| `3. MeshCsg.union + difference` | 4,704 tris | 2,554.4 | 1,842 tri/s | `outU=4164, outD=2664` |
| `4a. MeshRemesh.decimate (80%)` | 5,120 tris | 467.5 | 10,952 tri/s | `out=1024 tris` |
| `4b. MeshRemesh.remeshIsotropic` | 1,024 tris | 108.4 | 9,445 tri/s | `out=490 tris` |
| `5a. MeshDiffGeom (Laplacian + Heat)` | 4,096 verts | 481.2 | 8,512 v/s | `tris=7938` |
| `5b. MeshParam.lscm` | 4,096 verts | 1,524.8 | 2,686 v/s | `0 flips` |
| `6a. MeshImplicit.marchingCubes` | $64^3$ grid | 260.2 | 1,007,560 cell/s | `tris=19196` |
| `6b. MeshImplicit.dualContouring` | $64^3$ grid | 2,014.4 | 130,134 cell/s | `tris=19200` |
| `7a. MeshGltf GLB encode+decode` | 20,480 tris | 97.3 | 210,494 tri/s | `bytes=451776` |
| `7b. MeshDraco encode+decode` | 20,480 tris | 222.0 | 92,263 tri/s | `bytes=49699` |
| `7c. MeshOptCodec encode+decode` | 20,480 tris | 19.3 | 1,058,890 tri/s | `bytes=125017` |
| `8a. MeshRender.rasterizeMesh (2x MSAA)` | 256 x 256 | 321.3 | 203,945 px/s | `PBR` |
| `8b. MeshRender.rayTraceMesh (4 SPP)` | 128 x 128 | 2,013.1 | 32,555 ray/s | `BVH+AO` |
