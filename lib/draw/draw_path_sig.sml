(* 2D vector path builder, arclength dasher, and Kurbo / Tiller-Hanson
   parallel Bezier stroke-to-fill expansion over Geom2d contours.

   Area: Graphics *)
signature DRAW_PATH =
sig
  (* ---- Types ---- *)

  (* Endpoint cap geometry applied to open stroked subpaths and zero-length contours. *)
  datatype line_cap =
      CapButt   (* Flat cut flush at the subpath endpoint. *)
    | CapRound  (* Semicircular cap of radius `widthPt / 2` centered at the endpoint. *)
    | CapSquare (* Rectangular projection extending `widthPt / 2` past the endpoint. *)

  (* Corner join geometry connecting adjacent segments in a stroked subpath. *)
  datatype line_join =
      JoinMiter of real (* Pointed miter corner falling back to bevel above the given miter ratio limit. *)
    | JoinRound         (* Circular arc corner of radius `widthPt / 2` centered at the vertex. *)
    | JoinBevel         (* Straight diagonal cut bridging the outer offset endpoints. *)

  (* Stroke width, endpoint cap, corner join, and arclength dash configuration. *)
  type stroke_style = {
    widthPt : real,
    cap : line_cap,
    join : line_join,
    dash : real list,
    dashOffset : real
  }

  (* Immutable fluent accumulator for building multi-contour `Geom2d.segment` paths. *)
  type builder

  (* ---- Defaults and fluent path builder ---- *)

  (* Default 1 pt solid stroke style with `CapButt` and `JoinMiter 4.0`.

     Example: `Real.== (#widthPt defaultStroke, 1.0) andalso #cap defaultStroke = CapButt` *)
  val defaultStroke : stroke_style

  (* Empty path builder with no open or completed contours.

     Example: `List.null (build empty)` *)
  val empty : builder

  (* `moveTo p b` finishes any open subpath in `b` and starts a new subpath at `p`.

     Example: `List.length (build (lineTo (Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty))) = 1` *)
  val moveTo : Geom2d.point -> builder -> builder

  (* `lineTo p b` appends a straight segment from the current point of `b` to `p`.

     Starts a new subpath at `p` if `b` has no current point.

     Example: `List.length (List.hd (build (lineTo (Geom2d.pt (5.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1` *)
  val lineTo : Geom2d.point -> builder -> builder

  (* `quadTo (c, p) b` appends a quadratic Bezier from the current point through `c` to `p`.

     Example: `List.length (List.hd (build (quadTo (Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1` *)
  val quadTo : Geom2d.point * Geom2d.point -> builder -> builder

  (* `cubicTo (c1, c2, p) b` appends a cubic Bezier with control points `c1`, `c2` to `p`.

     Example: `List.length (List.hd (build (cubicTo (Geom2d.pt (2.0, 6.0), Geom2d.pt (8.0, 6.0), Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1` *)
  val cubicTo : Geom2d.point * Geom2d.point * Geom2d.point -> builder -> builder

  (* `closePath b` closes the current subpath back to its initial `moveTo` point.

     Example: `List.length (List.hd (build (closePath (lineTo (Geom2d.pt (0.0, 10.0)) (lineTo (Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))))) = 3` *)
  val closePath : builder -> builder

  (* `build b` finalizes `b` and returns all accumulated contours in construction order.

     Example: `List.length (build (moveTo (Geom2d.pt (1.0, 1.0)) (lineTo (Geom2d.pt (2.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1` *)
  val build : builder -> Geom2d.segment list list

  (* ---- Standard shape constructors ---- *)

  (* `rect box` returns a closed 4-edge contour for axis-aligned rectangle `box`.

     Example: `List.length (List.hd (rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 20.0})) = 4` *)
  val rect : Geom2d.box -> Geom2d.segment list list

  (* `roundedRect (box, rx, ry)` builds a closed rectangle contour with elliptical corners.

     Radii `rx` and `ry` are clamped to half the width and height of `box`.

     Example: `List.length (List.hd (roundedRect ({minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, 3.0, 3.0))) = 8` *)
  val roundedRect : Geom2d.box * real * real -> Geom2d.segment list list

  (* `circle (center, r)` builds a closed 4-cubic circular contour of radius `r` at `center`.

     Returns `[]` when `r <= 0.0` or inputs are non-finite.

     Example: `List.length (List.hd (circle (Geom2d.pt (5.0, 5.0), 10.0))) = 4` *)
  val circle : Geom2d.point * real -> Geom2d.segment list list

  (* `ellipse (center, rx, ry)` builds a closed 4-cubic elliptical contour with radii `rx`, `ry`.

     Returns `[]` when `rx <= 0.0`, `ry <= 0.0`, or inputs are non-finite.

     Example: `List.length (List.hd (ellipse (Geom2d.origin, 8.0, 4.0))) = 4` *)
  val ellipse : Geom2d.point * real * real -> Geom2d.segment list list

  (* `polyline pts` builds an open polyline contour connecting consecutive points in `pts`.

     Returns `[]` if `pts` has fewer than 2 points.

     Example: `List.length (List.hd (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 0.0), Geom2d.pt (5.0, 5.0)]))) = 2` *)
  val polyline : Geom2d.point vector -> Geom2d.segment list list

  (* `polygon pts` builds a closed polygon contour from vertices `pts`.

     Returns `[]` if `pts` has fewer than 2 points.

     Example: `List.length (List.hd (polygon (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (4.0, 0.0), Geom2d.pt (2.0, 3.0)]))) = 3` *)
  val polygon : Geom2d.point vector -> Geom2d.segment list list

  (* `catmullRom (pts, closed)` interpolates `pts` with a centripetal Catmull-Rom cubic spline.

     Wraps tangents periodically when `closed` is `true`; returns `[]` for fewer than 2 points.

     Example: `List.length (List.hd (catmullRom (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)], false))) = 2` *)
  val catmullRom : Geom2d.point vector * bool -> Geom2d.segment list list

  (* ---- Dashing and Kurbo stroke-to-fill expansion ---- *)

  (* `dashContours (pattern, offset) contours` splits `contours` along arclength dashes.

     Odd-length patterns are doubled per SVG/Cairo rules; non-positive or degenerate patterns leave `contours` unchanged.

     Example: `List.length (dashContours ([4.0, 4.0], 0.0) (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (20.0, 0.0)]))) = 3` *)
  val dashContours : real list * real -> Geom2d.segment list list -> Geom2d.segment list list

  (* `strokeToFill style contours` expands stroked `contours` into closed `NonZero`-fillable outlines.

     Applies arclength dashing, Kurbo parallel Bezier offsetting (`< 0.05 pt` error) with cusp subdivision, and exact caps and joins.

     Example: `not (List.null (strokeToFill defaultStroke (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0)]))))` *)
  val strokeToFill : stroke_style -> Geom2d.segment list list -> Geom2d.segment list list
end
