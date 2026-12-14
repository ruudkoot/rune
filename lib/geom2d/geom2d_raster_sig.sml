(* Analytical signed-trapezoid scanline rasterizer shared by `lib/font` and `lib/draw`.

   Area: Graphics *)
signature GEOM2D_RASTER =
sig
  (* Path fill rule mapping signed winding coverage to opacity in `[0, 1]`. *)
  datatype fill_rule = NonZero | EvenOdd

  (* A directed straight edge segment `(x0, y0) -> (x1, y1)` in pixel coordinates. *)
  type edge = {x0 : real, y0 : real, x1 : real, y1 : real}

  (* Target pixel region `(x0, y0)` with width `width` and height `height`. *)
  type region = {x0 : int, y0 : int, width : int, height : int}

  (* `rasterizeEdges {region, fillRule, edges}` computes analytical coverage in `[0, 1]` for every pixel of `region`.

     Returns a row-major `real array` of length `width * height`.

     Raises: `Domain` if `width < 0` or `height < 0`.

     Example: `Array.length (Geom2dRaster.rasterizeEdges {region = {x0 = 0, y0 = 0, width = 2, height = 2}, fillRule = Geom2dRaster.NonZero, edges = []}) = 4` *)
  val rasterizeEdges : {region : region, fillRule : fill_rule, edges : edge list} -> real array

  (* `rasterizeContours {region, fillRule, tolerance, contours}` flattens `contours` and rasterizes them over `region`. *)
  val rasterizeContours : {
    region : region,
    fillRule : fill_rule,
    tolerance : real,
    contours : Geom2d.segment list list
  } -> real array
end
