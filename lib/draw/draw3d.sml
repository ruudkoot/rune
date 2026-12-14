(* Native 3D vector scene DAG, 6-plane frustum clipping, BSP vector HSR, and
   supersampled Z-buffer rasterizer wrapping DrawBsp (docs/plans/lib/plot.md, M10). *)

(* Implements: DRAW3D *)
structure Draw3d :> DRAW3D =
struct
  datatype shading = datatype DrawBsp.shading
  datatype hsr_mode = datatype DrawBsp.hsr_mode
  datatype node3d = datatype DrawBsp.node3d
  type scene3d = DrawBsp.scene3d

  val defaultHsr = DrawBsp.defaultHsr
  val projectTo2d = DrawBsp.projectTo2d
  val rasterizeZBuffer = DrawBsp.rasterizeZBuffer
end
