(* NAG Mark 31.1 Chapter `D06` compatibility facade covering 2D boundary
   discretization, Constrained Delaunay triangulation, Ruppert/Chew quality
   refinement, Advancing-Front mesh generation, inversion-free smoothing,
   P1/P2 FEM CSR sparsity pattern extraction, affine transforms, and mesh
   joining via shallow delegation to `Geom2dFemMesh`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D06` (`d06aa`, `d06ab`, `d06ac`, `d06ba`,
   `d06ca`, `d06cb`, `d06da`, `d06db`); `Geom2dFemMesh`. *)
signature NAG_D06 =
sig
  (* ---- 2D Boundary Discretization (`D06BA`) ---- *)

  (* `d06ba cfg` discretizes 2D exterior and hole boundary curves into a validated PSLG.

     Equivalents: NAG `d06ba` (`nag_mesh2d_bound`); `Geom2dFemMesh.discretizeBoundary`. *)
  val d06ba : Geom2dFemMesh.boundary_config -> Geom2dFemMesh.pslg

  (* `nag_mesh2d_bound cfg` discretizes 2D boundary curves into a validated PSLG (`d06ba`). *)
  val nag_mesh2d_bound : Geom2dFemMesh.boundary_config -> Geom2dFemMesh.pslg

  (* ---- 2D Triangulation & Quality Refinement (`D06AA`, `D06AB`, `D06AC`) ---- *)

  (* `d06aa pslg` builds the exact 2D Constrained Delaunay Triangulation of `pslg`.

     Equivalents: NAG `d06aa` (`nag_mesh2d_inc`); `Geom2dFemMesh.constrainedDelaunay`. *)
  val d06aa : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_inc pslg` builds a 2D Constrained Delaunay mesh (`d06aa`). *)
  val nag_mesh2d_inc : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `d06ab opts pslg` builds a Ruppert/Chew quality-refined 2D Delaunay-Voronoi mesh of `pslg`.

     Equivalents: NAG `d06ab` (`nag_mesh2d_delaunay`); `Geom2dFemMesh.refineRuppert`. *)
  val d06ab : Geom2dFemMesh.refine_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_delaunay opts pslg` builds a quality-refined 2D Delaunay mesh (`d06ab`). *)
  val nag_mesh2d_delaunay : Geom2dFemMesh.refine_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `d06ac opts pslg` builds a 2D triangular mesh of `pslg` via the Advancing-Front method.

     Equivalents: NAG `d06ac` (`nag_mesh2d_front`); `Geom2dFemMesh.advancingFront`. *)
  val d06ac : Geom2dFemMesh.advancing_front_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_front opts pslg` builds a 2D Advancing-Front triangular mesh (`d06ac`). *)
  val nag_mesh2d_front : Geom2dFemMesh.advancing_front_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* ---- Smoothing, FEM Sparsity Pattern, Transform & Join (`D06CA`, `D06CB`, `D06DA`, `D06DB`) ---- *)

  (* `d06ca opts mesh` smooths interior vertices of `mesh` while guaranteeing positive triangle orientation.

     Equivalents: NAG `d06ca` (`nag_mesh2d_smooth`); `Geom2dFemMesh.smoothMesh`. *)
  val d06ca : Geom2dFemMesh.smooth_options -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_smooth opts mesh` smooths interior vertices of a 2D mesh (`d06ca`). *)
  val nag_mesh2d_smooth : Geom2dFemMesh.smooth_options -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh

  (* `d06cb order mesh` extracts the symmetric CSR node-to-node FEM sparsity pattern of `mesh`.

     Equivalents: NAG `d06cb` (`nag_mesh2d_sparsity`); `Geom2dFemMesh.femSparsityPattern`. *)
  val d06cb : Geom2dFemMesh.fem_element_order -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.sparsity_pattern

  (* `nag_mesh2d_sparsity order mesh` extracts the symmetric CSR FEM sparsity pattern (`d06cb`). *)
  val nag_mesh2d_sparsity : Geom2dFemMesh.fem_element_order -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.sparsity_pattern

  (* `d06da mat mesh` applies invertible 2D affine transform `mat` to `mesh` preserving CCW orientation.

     Equivalents: NAG `d06da` (`nag_mesh2d_trans`); `Geom2dFemMesh.transformMesh`. *)
  val d06da : Geom2d.matrix -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_trans mat mesh` applies a 2D affine transformation to `mesh` (`d06da`). *)
  val nag_mesh2d_trans : Geom2d.matrix -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh

  (* `d06db {tolerance} (m1, m2)` conformally joins two 2D meshes `m1` and `m2` along matching boundaries.

     Equivalents: NAG `d06db` (`nag_mesh2d_join`); `Geom2dFemMesh.joinMeshes`. *)
  val d06db : {tolerance : real} -> Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_join {tolerance} (m1, m2)` conformally joins two 2D meshes (`d06db`). *)
  val nag_mesh2d_join : {tolerance : real} -> Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
end
