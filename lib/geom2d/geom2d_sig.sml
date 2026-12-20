(* 2D affine and curve geometry: points, vectors, monoidal bounding boxes,
   3x3 affine matrices, SVG viewBox mapping, Bezier curves, and elliptical arcs.

   Matrices use the SVG and PDF column-vector convention `[a c e; b d f; 0 0 1]`
   mapping `(x, y)` to `(a * x + c * y + e, b * x + d * y + f)`. Elliptical arcs
   follow W3C SVG 1.1 Appendix F.6 (SVG 2 Appendix B.2.4) endpoint-to-center
   parameterization with out-of-range radius scaling and Maisonobe cubic Bezier
   approximation.

   Area: Graphics *)
signature GEOM2D =
sig
  (* ---- Types ---- *)

  (* A 2D Cartesian point with horizontal `x` and vertical `y` coordinates. *)
  type point = {x : real, y : real}

  (* A 2D displacement or tangent vector `(dx, dy)`. *)
  type vec = {dx : real, dy : real}

  (* Width and height extents of a 2D rectangle or bounding box. *)
  type size = {width : real, height : real}

  (* A non-empty axis-aligned bounding box `[minX, maxX] x [minY, maxY]`. *)
  type box = {minX : real, minY : real, maxX : real, maxY : real}

  (* An axis-aligned bounding box that may be empty, forming a monoid under `unionBBox`. *)
  datatype bbox =
      EmptyBox   (* the empty bounding box, identity for `unionBBox` *)
    | Box of box (* a non-empty bounding box *)

  (* A 2D affine matrix `[a c e; b d f; 0 0 1]`, matching SVG `matrix(a b c d e f)` and PDF `cm`. *)
  type matrix = {a : real, b : real, c : real, d : real, e : real, f : real}

  (* QR-style decomposition of an invertible affine matrix as translation, rotation, X-skew and scale. *)
  type decomposed = {
    tx : real,
    ty : real,
    angleRad : real,
    scaleX : real,
    scaleY : real,
    skewXRad : real
  }

  (* Viewport alignment modes matching W3C SVG `preserveAspectRatio`. *)
  datatype align =
      AlignNone (* stretch independently along X and Y without preserving aspect ratio *)
    | XMinYMin  (* align viewBox minimum X and minimum Y with viewport *)
    | XMidYMin  (* align viewBox midpoint X and minimum Y with viewport *)
    | XMaxYMin  (* align viewBox maximum X and minimum Y with viewport *)
    | XMinYMid  (* align viewBox minimum X and midpoint Y with viewport *)
    | XMidYMid  (* center viewBox in viewport along both X and Y *)
    | XMaxYMid  (* align viewBox maximum X and midpoint Y with viewport *)
    | XMinYMax  (* align viewBox minimum X and maximum Y with viewport *)
    | XMidYMax  (* align viewBox midpoint X and maximum Y with viewport *)
    | XMaxYMax  (* align viewBox maximum X and maximum Y with viewport *)

  (* Aspect-ratio fitting mode for SVG `preserveAspectRatio`: contain (`Meet`) or cover (`Slice`). *)
  datatype meet_or_slice =
      Meet  (* scale uniformly so the entire viewBox fits inside the viewport *)
    | Slice (* scale uniformly so the entire viewport is covered by the viewBox *)

  (* Endpoint parameterization of an SVG elliptical arc segment. *)
  type arc_endpoint = {
    from : point,
    rx : real,
    ry : real,
    xAxisRotationDeg : real,
    largeArc : bool,
    sweep : bool,
    to : point
  }

  (* Center parameterization of an elliptical arc per W3C SVG Appendix F.6. *)
  type arc_center = {
    cx : real,
    cy : real,
    rx : real,
    ry : real,
    phiRad : real,
    theta1Rad : real,
    deltaThetaRad : real
  }

  (* A single parametric 2D path segment: line, quadratic Bezier, cubic Bezier, or elliptical arc. *)
  datatype segment =
      SegLine of point * point                 (* straight line segment from `p0` to `p1` *)
    | SegQuad of point * point * point         (* quadratic Bezier `(p0, p1, p2)` *)
    | SegCubic of point * point * point * point (* cubic Bezier `(p0, p1, p2, p3)` *)
    | SegArc of arc_endpoint                   (* elliptical arc in SVG endpoint form *)

  (* ---- Points and vectors ---- *)

  (* The origin point `(0.0, 0.0)`.

     Example: `Real.== (#x origin, 0.0) andalso Real.== (#y origin, 0.0)` *)
  val origin : point

  (* The zero 2D vector `(0.0, 0.0)`.

     Example: `Real.== (#dx zeroVec, 0.0) andalso Real.== (#dy zeroVec, 0.0)` *)
  val zeroVec : vec

  (* `pt (x, y)` constructs the point `{x = x, y = y}`.

     Example: `Real.== (#x (pt (3.0, 4.0)), 3.0)` *)
  val pt : real * real -> point

  (* `vec (dx, dy)` constructs the vector `{dx = dx, dy = dy}`.

     Example: `Real.== (#dy (vec (1.0, ~2.0)), ~2.0)` *)
  val vec : real * real -> vec

  (* `addVec (p, v)` translates point `p` by displacement vector `v`.

     Example: `Real.== (#x (addVec (pt (1.0, 2.0), vec (3.0, 4.0))), 4.0)` *)
  val addVec : point * vec -> point

  (* `subVec (p, v)` translates point `p` by the negation of vector `v`.

     Example: `Real.== (#x (subVec (pt (5.0, 4.0), vec (2.0, 1.0))), 3.0)` *)
  val subVec : point * vec -> point

  (* `subPt (p1, p2)` is the displacement vector from `p2` to `p1`, `p1 - p2`.

     Example: `Real.== (#dx (subPt (pt (5.0, 2.0), pt (2.0, 6.0))), 3.0)` *)
  val subPt : point * point -> vec

  (* `addVecs (u, v)` is the componentwise vector sum `u + v`.

     Example: `Real.== (#dx (addVecs (vec (1.0, 2.0), vec (3.0, 4.0))), 4.0)` *)
  val addVecs : vec * vec -> vec

  (* `subVecs (u, v)` is the componentwise vector difference `u - v`.

     Example: `Real.== (#dy (subVecs (vec (5.0, 7.0), vec (1.0, 2.0))), 5.0)` *)
  val subVecs : vec * vec -> vec

  (* `negVec v` negates both components of vector `v`.

     Example: `Real.== (#dx (negVec (vec (3.0, ~4.0))), ~3.0)` *)
  val negVec : vec -> vec

  (* `scaleVec (s, v)` multiplies both components of vector `v` by scalar `s`.

     Example: `Real.== (#dy (scaleVec (2.5, vec (2.0, 4.0))), 10.0)` *)
  val scaleVec : real * vec -> vec

  (* `dot (u, v)` is the Euclidean inner product `u.dx * v.dx + u.dy * v.dy`.

     Example: `Real.== (dot (vec (1.0, 2.0), vec (3.0, 4.0)), 11.0)` *)
  val dot : vec * vec -> real

  (* `cross (u, v)` is the 2D signed cross product `u.dx * v.dy - u.dy * v.dx`.

     Example: `Real.== (cross (vec (1.0, 0.0), vec (0.0, 1.0)), 1.0)` *)
  val cross : vec * vec -> real

  (* `normSq v` is the squared Euclidean length `dot (v, v)`.

     Example: `Real.== (normSq (vec (3.0, 4.0)), 25.0)` *)
  val normSq : vec -> real

  (* `norm v` is the Euclidean length of vector `v`.

     Example: `Real.== (norm (vec (3.0, 4.0)), 5.0)` *)
  val norm : vec -> real

  (* `normalize v` returns the unit vector in the direction of `v`, or `zeroVec` when zero.

     Example: `Real.abs (norm (normalize (vec (3.0, 4.0))) - 1.0) < 1.0e~12` *)
  val normalize : vec -> vec

  (* `dist (p1, p2)` is the Euclidean distance between `p1` and `p2`.

     Example: `Real.== (dist (pt (1.0, 2.0), pt (4.0, 6.0)), 5.0)` *)
  val dist : point * point -> real

  (* `lerpPt t (p0, p1)` linearly interpolates between `p0` at `t = 0.0` and `p1` at `t = 1.0`.

     Example: `Real.== (#x (lerpPt 0.25 (pt (0.0, 0.0), pt (8.0, 4.0))), 2.0)` *)
  val lerpPt : real -> point * point -> point

  (* `isFinitePoint p` returns `true` iff both coordinates of `p` are finite reals. *)
  val isFinitePoint : point -> bool

  (* ---- Axis-aligned bounding boxes ---- *)

  (* The empty 2D bounding box `EmptyBox`, left and right identity of `unionBBox`.

     Example: `case emptyBBox of EmptyBox => true | Box _ => false` *)
  val emptyBBox : bbox

  (* `pointBBox p` returns the degenerate `Box` whose minimum and maximum corners both equal `p`.

     Example: `case pointBBox (pt (1.0, 2.0)) of Box b => Real.== (#minX b, 1.0) andalso Real.== (#maxY b, 2.0) | EmptyBox => false` *)
  val pointBBox : point -> bbox

  (* `expandBBox (bb, p)` returns the smallest `bbox` containing both `bb` and point `p`.

     Example: `case expandBBox (emptyBBox, pt (4.0, 5.0)) of Box b => Real.== (#maxX b, 4.0) | EmptyBox => false` *)
  val expandBBox : bbox * point -> bbox

  (* `boxFromPoints pts` is the tight bounding box of `pts`, or `EmptyBox` if `pts` is empty.

     Example: `case boxFromPoints [] of EmptyBox => true | Box _ => false` *)
  val boxFromPoints : point list -> bbox

  (* `boxFromRect {x, y, width, height}` converts a rectangle to a normalized bounding box.

     Negative `width` or `height` is normalized so `minX <= maxX` and `minY <= maxY`.

     Example: `Real.== (#maxX (boxFromRect {x = 10.0, y = 20.0, width = 30.0, height = 40.0}), 40.0)` *)
  val boxFromRect : {x : real, y : real, width : real, height : real} -> box

  (* `unionBox (a, b)` is the smallest bounding box containing both `a` and `b`.

     Example: `Real.== (#maxX (unionBox (boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0}, boxFromRect {x = 3.0, y = 1.0, width = 4.0, height = 1.0})), 7.0)` *)
  val unionBox : box * box -> box

  (* `unionBBox (a, b)` is the monoidal union of two possibly empty bounding boxes.

     `EmptyBox` is the left and right identity.

     Example: `case unionBBox (EmptyBox, Box (boxFromRect {x = 1.0, y = 2.0, width = 3.0, height = 4.0})) of Box b => Real.== (#minX b, 1.0) | EmptyBox => false` *)
  val unionBBox : bbox * bbox -> bbox

  (* `intersectBox (a, b)` is `SOME c` where `c` is the overlap of `a` and `b`, or `NONE` if disjoint.

     Touching boxes sharing an edge or corner yield a zero-width or zero-height box.

     Example: `isSome (intersectBox (boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0}, boxFromRect {x = 3.0, y = 3.0, width = 5.0, height = 5.0}))` *)
  val intersectBox : box * box -> box option

  (* `padBox d b` expands `b` outward by `d` on all four sides.

     A negative `d` shrinks `b`; if `2.0 * d` exceeds an extent, that axis collapses to its midpoint.

     Example: `Real.== (#minX (padBox 2.0 (boxFromRect {x = 10.0, y = 10.0, width = 5.0, height = 5.0})), 8.0)` *)
  val padBox : real -> box -> box

  (* `padBBox d bb` pads `bb` by `d` if non-empty, leaving `EmptyBox` unchanged.

     Example: `case padBBox 5.0 EmptyBox of EmptyBox => true | Box _ => false` *)
  val padBBox : real -> bbox -> bbox

  (* `containsPoint (b, p)` is `true` iff `p` lies inside or on the boundary of `b`.

     Example: `containsPoint (boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}, pt (10.0, 5.0))` *)
  val containsPoint : box * point -> bool

  (* `boxSize b` returns the width and height of `b`.

     Example: `Real.== (#height (boxSize (boxFromRect {x = 1.0, y = 2.0, width = 5.0, height = 8.0})), 8.0)` *)
  val boxSize : box -> size

  (* `boxCenter b` returns the center point of `b`.

     Example: `Real.== (#x (boxCenter (boxFromRect {x = 2.0, y = 4.0, width = 6.0, height = 8.0})), 5.0)` *)
  val boxCenter : box -> point

  (* ---- 2D affine transforms ---- *)

  (* The 2D identity matrix `{a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0}`.

     Example: `Real.== (det identity, 1.0)` *)
  val identity : matrix

  (* `translate (tx, ty)` is the translation matrix shifting by `(tx, ty)`.

     Example: `Real.== (#x (applyPoint (translate (5.0, ~3.0), pt (1.0, 2.0))), 6.0)` *)
  val translate : real * real -> matrix

  (* `scale (sx, sy)` is the scaling matrix multiplying X by `sx` and Y by `sy`.

     Example: `Real.== (det (scale (2.0, 3.0)), 6.0)` *)
  val scale : real * real -> matrix

  (* `rotateRad rad` is the rotation matrix by `rad` radians around the origin.

     Follows the SVG coordinate convention: `(1, 0)` rotates to `(cos rad, sin rad)`.

     Example: `Real.abs (#y (applyPoint (rotateRad (Math.pi / 2.0), pt (1.0, 0.0))) - 1.0) < 1.0e~12` *)
  val rotateRad : real -> matrix

  (* `rotateDeg deg` is the rotation matrix by `deg` degrees around the origin.

     Example: `Real.abs (#x (applyPoint (rotateDeg 180.0, pt (1.0, 0.0))) + 1.0) < 1.0e~12` *)
  val rotateDeg : real -> matrix

  (* `rotateAroundDeg (deg, cx, cy)` rotates by `deg` degrees around pivot `(cx, cy)`.

     Equivalent to `translate (cx, cy) * rotateDeg deg * translate (~cx, ~cy)`.

     Example: `let val p = applyPoint (rotateAroundDeg (90.0, 10.0, 10.0), pt (10.0, 10.0)) in Real.abs (#x p - 10.0) < 1.0e~12 andalso Real.abs (#y p - 10.0) < 1.0e~12 end` *)
  val rotateAroundDeg : real * real * real -> matrix

  (* `skewXDeg deg` is the horizontal skew matrix with `c = tan(deg)`.

     Example: `Real.abs (#x (applyPoint (skewXDeg 45.0, pt (0.0, 2.0))) - 2.0) < 1.0e~12` *)
  val skewXDeg : real -> matrix

  (* `skewYDeg deg` is the vertical skew matrix with `b = tan(deg)`.

     Example: `Real.abs (#y (applyPoint (skewYDeg 45.0, pt (2.0, 0.0))) - 2.0) < 1.0e~12` *)
  val skewYDeg : real -> matrix

  (* `mul (m1, m2)` multiplies matrices `m1` and `m2` so `applyPoint (mul (m1, m2), p) = applyPoint (m1, applyPoint (m2, p))`.

     Example: `Real.== (#x (applyPoint (mul (translate (10.0, 0.0), scale (2.0, 2.0)), pt (3.0, 0.0))), 16.0)` *)
  val mul : matrix * matrix -> matrix

  (* `det m` is the determinant `a * d - b * c` of the linear part of `m`.

     Example: `Real.== (det (scale (~2.0, 3.0)), ~6.0)` *)
  val det : matrix -> real

  (* `inverse m` returns `SOME mInv` such that `mul (m, mInv) = identity`, or `NONE` when `|det m| < 1e~12`.

     Example: `not (isSome (inverse (scale (1.0, 0.0))))` *)
  val inverse : matrix -> matrix option

  (* `applyPoint (m, p)` applies affine transform `m` to point `p`.

     Example: `Real.== (#y (applyPoint (translate (1.0, 2.0), pt (3.0, 4.0))), 6.0)` *)
  val applyPoint : matrix * point -> point

  (* `applyVec (m, v)` applies the linear part of `m` to vector `v`, ignoring translation.

     Example: `Real.== (#dx (applyVec (translate (99.0, 99.0), vec (2.0, 3.0))), 2.0)` *)
  val applyVec : matrix * vec -> vec

  (* `applyBox (m, b)` returns the tight axis-aligned bounding box of all four transformed corners of `b`.

     Example: `Real.== (#maxX (applyBox (scale (2.0, 3.0), boxFromRect {x = 1.0, y = 2.0, width = 4.0, height = 5.0})), 10.0)` *)
  val applyBox : matrix * box -> box

  (* `applyBBox (m, bb)` transforms `bb` with `applyBox` if non-empty, leaving `EmptyBox` unchanged.

     Example: `case applyBBox (scale (2.0, 2.0), EmptyBox) of EmptyBox => true | Box _ => false` *)
  val applyBBox : matrix * bbox -> bbox

  (* `decompose m` factors an invertible matrix into translation, rotation, X-skew and scale, or `NONE` if singular.

     Recomposition obeys `mul (translate (tx, ty), mul (rotateRad angleRad, mul (skewXDeg (skewXRad * 180.0 / Math.pi), scale (scaleX, scaleY)))) = m`.

     Example: `case decompose (translate (3.0, 4.0)) of SOME d => Real.== (#tx d, 3.0) andalso Real.== (#ty d, 4.0) | NONE => false` *)
  val decompose : matrix -> decomposed option

  (* `isFiniteMatrix m` returns `true` iff all six entries of `m` are finite reals. *)
  val isFiniteMatrix : matrix -> bool

  (* `isIdentityMatrix m` returns `true` iff `m` equals `identity` within `1.0e~12` in every entry. *)
  val isIdentityMatrix : matrix -> bool

  (* ---- SVG viewBox mapping ---- *)

  (* `viewBoxMatrix {viewBox, viewport, align, meetOrSlice}` computes the exact W3C SVG viewport-fitting matrix.

     Follows W3C SVG 1.1 section 7.8 and SVG 2 section 8.4 across all 10 `align` modes and `Meet`/`Slice`. Returns `identity` if `viewBox` has non-positive width or height.

     Example: `let val m = viewBoxMatrix {viewBox = boxFromRect {x = 0.0, y = 0.0, width = 100.0, height = 50.0}, viewport = boxFromRect {x = 0.0, y = 0.0, width = 200.0, height = 200.0}, align = XMidYMid, meetOrSlice = Meet} val p = applyPoint (m, pt (0.0, 0.0)) in Real.== (#x p, 0.0) andalso Real.== (#y p, 50.0) end` *)
  val viewBoxMatrix : {
    viewBox : box,
    viewport : box,
    align : align,
    meetOrSlice : meet_or_slice
  } -> matrix

  (* ---- Curves, SVG Appendix F.6 arcs, bounds and flattening ---- *)

  (* `arcToCenter arc` converts an SVG endpoint arc to center parameterization per W3C Appendix F.6.5-F.6.6.

     Returns `NONE` when `from` equals `to` or either radius is zero. Out-of-range radii (`Lambda > 1`) are scaled up uniformly per F.6.6.

     Example: `case arcToCenter {from = pt (1.0, 0.0), rx = 1.0, ry = 1.0, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = pt (0.0, 1.0)} of SOME c => Real.abs (#cx c) < 1.0e~12 andalso Real.abs (#cy c) < 1.0e~12 | NONE => false` *)
  val arcToCenter : arc_endpoint -> arc_center option

  (* `arcToCubics arc` approximates an elliptical arc as cubic Bezier segments using Maisonobe's method.

     Splits the sweep into `k = max 1 (ceil (|deltaTheta| / (pi / 4)))` cubics so every point stays within `1e~5 * r` of the true ellipse. Degenerate zero-radius arcs fall back to a line cubic; coincident endpoints yield `[]`.

     Example: `List.length (arcToCubics {from = pt (1.0, 0.0), rx = 1.0, ry = 1.0, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = pt (0.0, 1.0)}) >= 2` *)
  val arcToCubics : arc_endpoint -> (point * point * point * point) list

  (* `quadToCubic (p0, p1, p2)` degree-elevates a quadratic Bezier to an identical cubic Bezier.

     Example: `let val (q0, q1, q2, q3) = quadToCubic (pt (0.0, 0.0), pt (3.0, 6.0), pt (6.0, 0.0)) in Real.== (#x q1, 2.0) andalso Real.== (#y q2, 4.0) end` *)
  val quadToCubic : point * point * point -> point * point * point * point

  (* `evalSegment (seg, t)` evaluates parametric segment `seg` at parameter `t` in `[0.0, 1.0]`.

     Example: `Real.== (#x (evalSegment (SegLine (pt (0.0, 0.0), pt (10.0, 0.0)), 0.5)), 5.0)` *)
  val evalSegment : segment * real -> point

  (* `tangentAt (seg, t)` returns the tangent vector of `seg` at parameter `t`.

     At endpoints with coincident control points, falls back to higher-order differences per SVG 2 section 9.5 so directionality is preserved.

     Example: `Real.== (#dx (tangentAt (SegLine (pt (1.0, 2.0), pt (4.0, 6.0)), 0.5)), 3.0)` *)
  val tangentAt : segment * real -> vec

  (* `startAngleRad seg` is the initial tangent direction of `seg` in radians, or `NONE` if zero-length.

     Handles coincident control points (`P0 = P1` or `P0 = P1 = P2`) per SVG 2 section 9.5.

     Example: `case startAngleRad (SegLine (pt (0.0, 0.0), pt (0.0, 5.0))) of SOME a => Real.abs (a - Math.pi / 2.0) < 1.0e~12 | NONE => false` *)
  val startAngleRad : segment -> real option

  (* `endAngleRad seg` is the final tangent direction of `seg` in radians, or `NONE` if zero-length.

     Handles coincident control points (`P2 = P3` or `P1 = P2 = P3`) per SVG 2 section 9.5.

     Example: `not (isSome (endAngleRad (SegLine (pt (2.0, 2.0), pt (2.0, 2.0)))))` *)
  val endAngleRad : segment -> real option

  (* `splitSegment (seg, t)` subdivides `seg` at parameter `t` into two contiguous sub-segments.

     Uses De Casteljau subdivision for Beziers and exact angular splitting for elliptical arcs.

     Example: `let val (s1, s2) = splitSegment (SegLine (pt (0.0, 0.0), pt (10.0, 0.0)), 0.4) in Real.abs (#x (evalSegment (s1, 1.0)) - 4.0) < 1.0e~12 andalso Real.abs (#x (evalSegment (s2, 0.0)) - 4.0) < 1.0e~12 end` *)
  val splitSegment : segment * real -> segment * segment

  (* `segmentBounds seg` computes the exact analytical tight axis-aligned bounding box of `seg`.

     Solves derivative roots for quadratics and cubics (with stable quadratic formula and linear fallback) and checks swept ellipse extrema for arcs.

     Example: `Real.abs (#maxY (segmentBounds (SegQuad (pt (0.0, 0.0), pt (5.0, 10.0), pt (10.0, 0.0)))) - 5.0) < 1.0e~12` *)
  val segmentBounds : segment -> box

  (* `segmentLength seg` computes the arc length of `seg` using subdivided 5-point Gauss-Legendre quadrature.

     Example: `Real.== (segmentLength (SegLine (pt (0.0, 0.0), pt (3.0, 4.0))), 5.0)` *)
  val segmentLength : segment -> real

  (* `flattenSegment (tol, seg)` adaptively approximates `seg` as a polyline within flatness tolerance `tol`.

     The returned list always begins at the start point and ends at the end point of `seg`.

     Example: `List.length (flattenSegment (0.1, SegLine (pt (0.0, 0.0), pt (10.0, 0.0)))) = 2` *)
  val flattenSegment : real * segment -> point list

  (* `transformSegment (m, seg)` applies affine transform `m` to `seg`, preserving segment kind.

     Elliptical arcs are transformed exactly via 2x2 symmetric eigendecomposition of the transformed axes, flipping `sweep` when `det m < 0.0`.

     Example: `Real.== (#x (evalSegment (transformSegment (translate (5.0, 0.0), SegLine (pt (1.0, 0.0), pt (2.0, 0.0))), 1.0)), 7.0)` *)
  val transformSegment : matrix * segment -> segment

  (* `isFiniteSegment seg` returns `true` iff every coordinate and parameter of `seg` is finite. *)
  val isFiniteSegment : segment -> bool

  (* `segmentStart seg` returns the starting endpoint of `seg`. *)
  val segmentStart : segment -> point

  (* `segmentEnd seg` returns the ending endpoint of `seg`. *)
  val segmentEnd : segment -> point

  (* `contoursBounds contours` computes the tight bounding box of all finite segments in `contours`, or `EmptyBox`. *)
  val contoursBounds : segment list list -> bbox

  (* `transformContours (m, contours)` applies finite affine transform `m` to every finite segment in `contours`, returning `[]` if `m` is non-finite. *)
  val transformContours : matrix * segment list list -> segment list list

  (* ---- Distance, winding, and contour flattening ---- *)

  (* `pointToSegDistSq (p, a, b)` returns the squared Euclidean distance from point `p` to segment `a -> b`.

     Example: `Real.== (pointToSegDistSq (pt (0.0, 3.0), pt (~2.0, 0.0), pt (2.0, 0.0)), 9.0)` *)
  val pointToSegDistSq : point * point * point -> real

  (* `windingNumber (p, edges)` computes the exact integer winding number of closed edge list `edges` around `p`.

     Example: `windingNumber (pt (1.0, 1.0), [(pt (0.0, 0.0), pt (2.0, 0.0)), (pt (2.0, 0.0), pt (2.0, 2.0)), (pt (2.0, 2.0), pt (0.0, 2.0)), (pt (0.0, 2.0), pt (0.0, 0.0))]) = 1` *)
  val windingNumber : point * (point * point) list -> int

  (* `flattenContours (tolerance, contours)` flattens closed segment contours into straight `(start, end)` edges.

     Example: `List.length (flattenContours (0.1, [[SegLine (pt (0.0, 0.0), pt (2.0, 0.0)), SegLine (pt (2.0, 0.0), pt (2.0, 2.0))]])) = 3` *)
  val flattenContours : real * segment list list -> (point * point) list
end
