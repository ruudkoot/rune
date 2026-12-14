(* W3C SVG 1.1 and SVG 2 path data parsing, formatting, curve algebra, and
   shape-to-path constructors.

   Supports all 20 SVG path commands (`M/m`, `L/l`, `H/h`, `V/v`, `C/c`, `S/s`,
   `Q/q`, `T/t`, `A/a`, `Z/z`), including implicit `L`/`l` continuations after
   `M`/`m`, packed negative signs and chained decimals, and single-bit
   elliptical-arc flag scanning (`"0150"`).

   Area: Graphics *)
signature SVG_PATH =
sig
  (* ---- Types and exceptions ---- *)

  (* A single SVG path command with absolute (`rel = false`) or relative (`rel = true`) coordinates. *)
  datatype cmd =
      (* Move to `pt`, starting a new subpath (`M` / `m`). *)
      MoveTo of {rel : bool, pt : Geom2d.point}
      (* Straight line segment to `pt` (`L` / `l`). *)
    | LineTo of {rel : bool, pt : Geom2d.point}
      (* Horizontal line segment to coordinate `x` (`H` / `h`). *)
    | HorizTo of {rel : bool, x : real}
      (* Vertical line segment to coordinate `y` (`V` / `v`). *)
    | VertTo of {rel : bool, y : real}
      (* Cubic Bezier curve with control points `c1`, `c2` and end point `pt` (`C` / `c`). *)
    | CubicTo of {rel : bool, c1 : Geom2d.point, c2 : Geom2d.point, pt : Geom2d.point}
      (* Smooth cubic Bezier curve reflecting the prior cubic control point (`S` / `s`). *)
    | SmoothCubicTo of {rel : bool, c2 : Geom2d.point, pt : Geom2d.point}
      (* Quadratic Bezier curve with control point `c` and end point `pt` (`Q` / `q`). *)
    | QuadTo of {rel : bool, c : Geom2d.point, pt : Geom2d.point}
      (* Smooth quadratic Bezier curve reflecting the prior quadratic control point (`T` / `t`). *)
    | SmoothQuadTo of {rel : bool, pt : Geom2d.point}
      (* Elliptical arc segment with radii `(rx, ry)`, rotation in degrees, flags, and end point `pt` (`A` / `a`). *)
    | ArcTo of {
        rel : bool, rx : real, ry : real, xAxisRotation : real,
        largeArc : bool, sweep : bool, pt : Geom2d.point
      }
      (* Close the current subpath back to its initial point (`Z` / `z`). *)
    | ClosePath

  (* A parsed or constructed SVG path represented as an ordered list of commands. *)
  type t = cmd list

  (* Raised by `parse` on malformed SVG path data, reporting byte `offset` and diagnostic `message`. *)
  exception PathError of {offset : int, message : string}

  (* ---- Parsing and serialization ---- *)

  (* `parse s` parses an SVG `d` attribute string into a path command list.

     Implements W3C SVG 1.1 section 8.3 and SVG 2 section 9.3, including
     implicit `L`/`l` continuations after `M`/`m`, packed signs and decimals,
     and single-bit elliptical-arc flag scanning without trailing whitespace.

     Raises: `PathError` if `s` is malformed or non-empty without an initial `M`/`m`.

     Example: `List.length (parse "M0 0 10 20 Z") = 3`

     Example: `case parse "M0 0 a25,25-30 0150,-25" of [MoveTo _, ArcTo {largeArc = false, sweep = true, ...}] => true | _ => false` *)
  val parse : string -> t

  (* `toString path` formats `path` as readable space-separated SVG path commands at default precision.

     Raises: `SvgNum.SvgNumberError` if any coordinate in `path` is non-finite.

     Example: `toString [MoveTo {rel = false, pt = Geom2d.pt (0.0, 0.0)}, LineTo {rel = false, pt = Geom2d.pt (10.0, ~5.0)}, ClosePath] = "M 0 0 L 10 -5 Z"` *)
  val toString : t -> string

  (* `toCompactString {precision} path` formats `path` compactly at `precision` fractional digits.

     Collapses repeated command letters (including `L`/`l` after `M`/`m`) and
     omits redundant spaces before `-` and after command letters.

     Raises: `SvgNum.SvgNumberError` if any coordinate in `path` is non-finite.

     Example: `toCompactString {precision = 2} [MoveTo {rel = false, pt = Geom2d.pt (0.0, 0.0)}, LineTo {rel = false, pt = Geom2d.pt (10.0, ~5.0)}, ClosePath] = "M0 0 10-5Z"` *)
  val toCompactString : {precision : int} -> t -> string

  (* ---- Algebraic transformations and curve queries ---- *)

  (* `toAbsolute path` rewrites every command in `path` to absolute coordinates (`rel = false`).

     Example: `toString (toAbsolute (parse "M 10 20 l 5 -5 h 10")) = "M 10 20 L 15 15 H 25"` *)
  val toAbsolute : t -> t

  (* `toRelative path` rewrites every command in `path` to relative coordinates (`rel = true`).

     Example: `toString (toAbsolute (toRelative (parse "M 10 20 L 25 35 Z"))) = "M 10 20 L 25 35 Z"` *)
  val toRelative : t -> t

  (* `expandShorthands path` expands `H`/`h`, `V`/`v`, `S`/`s`, and `T`/`t` into explicit lines and Beziers.

     Applies W3C reflection rules for `S`/`s` and `T`/`t`, resetting reflection
     after `ClosePath` or any non-matching command.

     Example: `toString (expandShorthands (parse "M 0 0 C 0 10 10 10 20 0 S 40 -10 40 0")) = "M 0 0 C 0 10 10 10 20 0 C 30 -10 40 -10 40 0"` *)
  val expandShorthands : t -> t

  (* `arcsToCubics path` replaces every `ArcTo` command in `path` with cubic Bezier segments via `Geom2d.arcToCubics`.

     Example: `List.all (fn ArcTo _ => false | _ => true) (arcsToCubics (ofCircle {cx = 0.0, cy = 0.0, r = 10.0}))` *)
  val arcsToCubics : t -> t

  (* `toSubpaths path` converts `path` into lists of absolute `Geom2d.segment` values grouped by subpath.

     Emits a closing `Geom2d.SegLine` on `ClosePath` whenever the current point
     differs from the subpath start point.

     Example: `List.length (List.hd (toSubpaths (parse "M 0 0 L 10 0 L 10 10 Z"))) = 3` *)
  val toSubpaths : t -> Geom2d.segment list list

  (* `transform m path` applies affine matrix `m` to every command in `path`, returning an absolute path.

     Elliptical arcs are transformed exactly via `Geom2d.transformSegment`,
     including sweep-flag reversal under negative determinants.

     Example: `toString (transform (Geom2d.translate (5.0, ~2.0)) (parse "M 1 2 H 11")) = "M 6 0 L 16 0"` *)
  val transform : Geom2d.matrix -> t -> t

  (* `reverse path` reverses the direction of every subpath in `path`, preserving exact curve geometry.

     Example: `toString (reverse (parse "M 0 0 L 10 0 L 10 10")) = "M 10 10 L 10 0 L 0 0"` *)
  val reverse : t -> t

  (* `bounds path` computes the tight analytical axis-aligned bounding box of `path`.

     Uses `Geom2d.segmentBounds` across all subpaths, falling back to `MoveTo`
     coordinates when a path has no drawing segments, and `Geom2d.EmptyBox` for
     an empty path.

     Example: `case bounds (parse "M 0 0 Q 5 10 10 0") of Geom2d.Box b => Real.abs (#maxY b - 5.0) < 1.0e~12 | Geom2d.EmptyBox => false` *)
  val bounds : t -> Geom2d.bbox

  (* `totalLength path` computes the total arc length of all segments in `path` via `Geom2d.segmentLength`.

     Example: `Real.abs (totalLength (parse "M 0 0 L 3 4 L 3 10") - 11.0) < 1.0e~12` *)
  val totalLength : t -> real

  (* ---- Shape-to-path constructors and splines ---- *)

  (* `ofRect {x, y, width, height, rx, ry}` converts an SVG rectangle to its equivalent path per SVG 2 section 9.2.

     Returns `[]` when `width <= 0.0` or `height <= 0.0`. Corner radii `rx` and
     `ry` are clamped to `width / 2.0` and `height / 2.0`; if either is `<= 0.0`
     a sharp rectangle is emitted, otherwise four elliptical corner arcs.

     Example: `Real.abs (totalLength (ofRect {x = 0.0, y = 0.0, width = 10.0, height = 5.0, rx = 0.0, ry = 0.0}) - 30.0) < 1.0e~12` *)
  val ofRect : {x : real, y : real, width : real, height : real, rx : real, ry : real} -> t

  (* `ofCircle {cx, cy, r}` converts a circle of center `(cx, cy)` and radius `r` to a two-arc closed path.

     Returns `[]` when `r <= 0.0`.

     Example: `Real.abs (totalLength (ofCircle {cx = 0.0, cy = 0.0, r = 5.0}) - 10.0 * Math.pi) < 1.0e~9` *)
  val ofCircle : {cx : real, cy : real, r : real} -> t

  (* `ofEllipse {cx, cy, rx, ry}` converts an ellipse of center `(cx, cy)` and radii `(rx, ry)` to a two-arc closed path.

     Returns `[]` when `rx <= 0.0` or `ry <= 0.0`.

     Example: `case bounds (ofEllipse {cx = 10.0, cy = 20.0, rx = 4.0, ry = 7.0}) of Geom2d.Box b => Real.abs (#minX b - 6.0) < 1.0e~12 andalso Real.abs (#maxY b - 27.0) < 1.0e~12 | Geom2d.EmptyBox => false` *)
  val ofEllipse : {cx : real, cy : real, rx : real, ry : real} -> t

  (* `ofLine {x1, y1, x2, y2}` converts a line segment from `(x1, y1)` to `(x2, y2)` to a path.

     Example: `toString (ofLine {x1 = 1.0, y1 = 2.0, x2 = 4.0, y2 = 6.0}) = "M 1 2 L 4 6"` *)
  val ofLine : {x1 : real, y1 : real, x2 : real, y2 : real} -> t

  (* `ofPolyline pts` converts a sequence of vertices into an open `MoveTo`/`LineTo` path.

     Example: `toString (ofPolyline [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)]) = "M 0 0 L 5 5 L 10 0"` *)
  val ofPolyline : Geom2d.point list -> t

  (* `ofPolygon pts` converts a sequence of vertices into a closed `MoveTo`/`LineTo`/`ClosePath` path.

     Example: `toString (ofPolygon [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0), Geom2d.pt (5.0, 10.0)]) = "M 0 0 L 10 0 L 5 10 Z"` *)
  val ofPolygon : Geom2d.point list -> t

  (* `catmullRom {tension, closed} pts` interpolates `pts` with a smooth Cardinal/Catmull-Rom cubic Bezier spline.

     Uses Cardinal tangent scale `(1.0 - tension) / 2.0`, so `tension = 0.0` is
     the classic Catmull-Rom spline and `tension = 1.0` yields straight chords.
     When `closed = true`, indices wrap cyclically and the path ends with `ClosePath`.

     Example: `List.length (catmullRom {tension = 0.0, closed = false} [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 10.0), Geom2d.pt (20.0, 0.0)]) = 3` *)
  val catmullRom : {tension : real, closed : bool} -> Geom2d.point list -> t
end
