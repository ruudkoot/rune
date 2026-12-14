(* Pure-SML 2D analytical scanline software rasterizer wrapping DrawScanline
   (docs/plans/lib/plot.md, M9). *)

(* Implements: DRAW_RASTER *)
structure DrawRaster :> DRAW_RASTER =
struct
  type limits = DrawScanline.limits
  type rect_px = DrawScanline.rect_px
  type options = DrawScanline.options

  exception RasterLimitError = DrawScanline.RasterLimitError

  val defaultLimits = DrawScanline.defaultLimits
  val defaultOptions = DrawScanline.defaultOptions
  val rasterize = DrawScanline.rasterize
  val rasterizeWithCache = DrawScanline.rasterizeWithCache
end
