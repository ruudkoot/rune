(* NAG Mark 31.1 Chapter D06 compatibility facade delegating to `Geom2dFemMesh`.

   Implements: NAG_D06 *)
structure NagD06 :> NAG_D06 =
struct
  fun d06ba cfg = Geom2dFemMesh.discretizeBoundary cfg
  fun nag_mesh2d_bound cfg = d06ba cfg

  fun d06aa pslg = Geom2dFemMesh.constrainedDelaunay pslg
  fun nag_mesh2d_inc pslg = d06aa pslg

  fun d06ab opts pslg = Geom2dFemMesh.refineRuppert opts pslg
  fun nag_mesh2d_delaunay opts pslg = d06ab opts pslg

  fun d06ac opts pslg = Geom2dFemMesh.advancingFront opts pslg
  fun nag_mesh2d_front opts pslg = d06ac opts pslg

  fun d06ca opts mesh = Geom2dFemMesh.smoothMesh opts mesh
  fun nag_mesh2d_smooth opts mesh = d06ca opts mesh

  fun d06cb order mesh = Geom2dFemMesh.femSparsityPattern order mesh
  fun nag_mesh2d_sparsity order mesh = d06cb order mesh

  fun d06da mat mesh = Geom2dFemMesh.transformMesh mat mesh
  fun nag_mesh2d_trans mat mesh = d06da mat mesh

  fun d06db tolArg meshes = Geom2dFemMesh.joinMeshes tolArg meshes
  fun nag_mesh2d_join tolArg meshes = d06db tolArg meshes
end
