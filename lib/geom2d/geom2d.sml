(* 2D affine and curve geometry (docs/plans/lib/svg.md, M3). *)

(* Implements: GEOM2D *)
structure Geom2d :> GEOM2D =
struct
  type point = {x : real, y : real}
  type vec = {dx : real, dy : real}
  type size = {width : real, height : real}
  type box = {minX : real, minY : real, maxX : real, maxY : real}

  datatype bbox = EmptyBox | Box of box

  type matrix = {a : real, b : real, c : real, d : real, e : real, f : real}

  type decomposed = {
    tx : real,
    ty : real,
    angleRad : real,
    scaleX : real,
    scaleY : real,
    skewXRad : real
  }

  datatype align =
      AlignNone
    | XMinYMin | XMidYMin | XMaxYMin
    | XMinYMid | XMidYMid | XMaxYMid
    | XMinYMax | XMidYMax | XMaxYMax

  datatype meet_or_slice = Meet | Slice

  type arc_endpoint = {
    from : point,
    rx : real,
    ry : real,
    xAxisRotationDeg : real,
    largeArc : bool,
    sweep : bool,
    to : point
  }

  type arc_center = {
    cx : real,
    cy : real,
    rx : real,
    ry : real,
    phiRad : real,
    theta1Rad : real,
    deltaThetaRad : real
  }

  datatype segment =
      SegLine of point * point
    | SegQuad of point * point * point
    | SegCubic of point * point * point * point
    | SegArc of arc_endpoint

  (* ---- Internal constants and numeric helpers ---- *)

  val twoPi = 2.0 * Math.pi
  val degPerRad = 180.0 / Math.pi
  val radPerDeg = Math.pi / 180.0
  val detEps = 1.0e~12
  val tanEps = 1.0e~12

  fun degToRad deg = deg * radPerDeg
  fun radToDeg rad = rad * degPerRad

  fun clamp (lo, hi) x = Real.max (lo, Real.min (hi, x))

  fun hypot (x, y) =
    let
      val ax = Real.abs x
      val ay = Real.abs y
    in
      if Real.== (ax, Real.posInf) orelse Real.== (ay, Real.posInf) then Real.posInf
      else if Real.isNan ax orelse Real.isNan ay then ax + ay
      else
        let
          val hi = Real.max (ax, ay)
          val lo = Real.min (ax, ay)
        in
          if Real.== (hi, 0.0) then 0.0
          else
            let val r = lo / hi
            in hi * Math.sqrt (1.0 + r * r) end
        end
    end

  fun samePoint ({x = x1, y = y1} : point, {x = x2, y = y2} : point) =
    Real.== (x1, x2) andalso Real.== (y1, y2)

  fun isFinitePt ({x, y} : point) : bool =
    Real.isFinite x andalso Real.isFinite y

  fun isFiniteMat ({a, b, c, d, e, f} : matrix) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
    andalso Real.isFinite d andalso Real.isFinite e andalso Real.isFinite f

  (* ---- Points and vectors ---- *)

  val origin : point = {x = 0.0, y = 0.0}
  val zeroVec : vec = {dx = 0.0, dy = 0.0}

  fun pt (x, y) : point = {x = x, y = y}

  fun vec (dx, dy) : vec = {dx = dx, dy = dy}

  fun addVec ({x, y} : point, {dx, dy} : vec) : point =
    {x = x + dx, y = y + dy}

  fun subVec ({x, y} : point, {dx, dy} : vec) : point =
    {x = x - dx, y = y - dy}

  fun subPt ({x = x1, y = y1} : point, {x = x2, y = y2} : point) : vec =
    {dx = x1 - x2, dy = y1 - y2}

  fun addVecs ({dx = x1, dy = y1} : vec, {dx = x2, dy = y2} : vec) : vec =
    {dx = x1 + x2, dy = y1 + y2}

  fun subVecs ({dx = x1, dy = y1} : vec, {dx = x2, dy = y2} : vec) : vec =
    {dx = x1 - x2, dy = y1 - y2}

  fun negVec ({dx, dy} : vec) : vec =
    {dx = ~dx, dy = ~dy}

  fun scaleVec (s, {dx, dy} : vec) : vec =
    {dx = s * dx, dy = s * dy}

  fun dot ({dx = x1, dy = y1} : vec, {dx = x2, dy = y2} : vec) : real =
    x1 * x2 + y1 * y2

  fun cross ({dx = x1, dy = y1} : vec, {dx = x2, dy = y2} : vec) : real =
    x1 * y2 - y1 * x2

  fun normSq (v : vec) : real = dot (v, v)

  fun norm ({dx, dy} : vec) : real = hypot (dx, dy)

  fun normalize ({dx, dy} : vec) : vec =
    if not (Real.isFinite dx andalso Real.isFinite dy) then zeroVec
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val hi = Real.max (ax, ay)
      in
        if Real.== (hi, 0.0) then zeroVec
        else
          let
            val sx = dx / hi
            val sy = dy / hi
            val n = Math.sqrt (sx * sx + sy * sy)
          in
            {dx = sx / n, dy = sy / n}
          end
      end

  fun dist (p1, p2) : real = norm (subPt (p1, p2))

  fun lerpPt t ({x = x0, y = y0} : point, {x = x1, y = y1} : point) : point =
    let val u = 1.0 - t
    in {x = u * x0 + t * x1, y = u * y0 + t * y1} end

  (* ---- Axis-aligned bounding boxes ---- *)

  val emptyBBox : bbox = EmptyBox

  fun pointBBox ({x, y} : point) : bbox =
    Box {minX = x, minY = y, maxX = x, maxY = y}

  fun expandBBox (EmptyBox, p) = pointBBox p
    | expandBBox (Box b, {x, y}) =
        Box {
          minX = Real.min (#minX b, x),
          minY = Real.min (#minY b, y),
          maxX = Real.max (#maxX b, x),
          maxY = Real.max (#maxY b, y)
        }

  fun boxFromPoints [] = EmptyBox
    | boxFromPoints ({x, y} :: rest) =
        let
          fun go ([], minX, minY, maxX, maxY) =
                Box {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
            | go ({x = px, y = py} :: ps, minX, minY, maxX, maxY) =
                go (ps,
                    Real.min (minX, px), Real.min (minY, py),
                    Real.max (maxX, px), Real.max (maxY, py))
        in
          go (rest, x, y, x, y)
        end

  fun boxFromRect {x, y, width, height} : box =
    let
      val x2 = x + width
      val y2 = y + height
    in
      {minX = Real.min (x, x2),
       minY = Real.min (y, y2),
       maxX = Real.max (x, x2),
       maxY = Real.max (y, y2)}
    end

  fun unionBox (a : box, b : box) : box =
    {minX = Real.min (#minX a, #minX b),
     minY = Real.min (#minY a, #minY b),
     maxX = Real.max (#maxX a, #maxX b),
     maxY = Real.max (#maxY a, #maxY b)}

  fun unionBBox (EmptyBox, b) = b
    | unionBBox (a, EmptyBox) = a
    | unionBBox (Box a, Box b) = Box (unionBox (a, b))

  fun intersectBox (a : box, b : box) : box option =
    if Real.isNan (#minX a) orelse Real.isNan (#minY a)
       orelse Real.isNan (#maxX a) orelse Real.isNan (#maxY a)
       orelse Real.isNan (#minX b) orelse Real.isNan (#minY b)
       orelse Real.isNan (#maxX b) orelse Real.isNan (#maxY b) then
      NONE
    else
      let
        val minX = Real.max (#minX a, #minX b)
        val minY = Real.max (#minY a, #minY b)
        val maxX = Real.min (#maxX a, #maxX b)
        val maxY = Real.min (#maxY a, #maxY b)
      in
        if minX <= maxX andalso minY <= maxY then
          SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        else
          NONE
      end

  fun padAxis (lo, hi, d) =
    let
      val lo' = lo - d
      val hi' = hi + d
    in
      if Real.isNan d orelse Real.isNan lo orelse Real.isNan hi then (lo', hi')
      else if lo' <= hi' then (lo', hi')
      else
        let val mid = 0.5 * lo + 0.5 * hi
        in (mid, mid) end
    end

  fun padBox d ({minX, minY, maxX, maxY} : box) : box =
    let
      val (minX', maxX') = padAxis (minX, maxX, d)
      val (minY', maxY') = padAxis (minY, maxY, d)
    in
      {minX = minX', minY = minY', maxX = maxX', maxY = maxY'}
    end

  fun padBBox _ EmptyBox = EmptyBox
    | padBBox d (Box b) = Box (padBox d b)

  fun containsPoint ({minX, minY, maxX, maxY} : box, {x, y} : point) : bool =
    x >= minX andalso x <= maxX andalso y >= minY andalso y <= maxY

  fun boxSize ({minX, minY, maxX, maxY} : box) : size =
    {width = maxX - minX, height = maxY - minY}

  fun boxCenter ({minX, minY, maxX, maxY} : box) : point =
    {x = 0.5 * minX + 0.5 * maxX, y = 0.5 * minY + 0.5 * maxY}

  (* ---- 2D affine transforms ---- *)

  val identity : matrix =
    {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0}

  fun translate (tx, ty) : matrix =
    {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = tx, f = ty}

  fun scale (sx, sy) : matrix =
    {a = sx, b = 0.0, c = 0.0, d = sy, e = 0.0, f = 0.0}

  fun rotateRad rad : matrix =
    let
      val co = Math.cos rad
      val si = Math.sin rad
    in
      {a = co, b = si, c = ~si, d = co, e = 0.0, f = 0.0}
    end

  fun rotateDeg deg : matrix = rotateRad (degToRad deg)

  fun mul (m1 : matrix, m2 : matrix) : matrix =
    {a = #a m1 * #a m2 + #c m1 * #b m2,
     b = #b m1 * #a m2 + #d m1 * #b m2,
     c = #a m1 * #c m2 + #c m1 * #d m2,
     d = #b m1 * #c m2 + #d m1 * #d m2,
     e = #a m1 * #e m2 + #c m1 * #f m2 + #e m1,
     f = #b m1 * #e m2 + #d m1 * #f m2 + #f m1}

  fun rotateAroundDeg (deg, cx, cy) : matrix =
    mul (translate (cx, cy), mul (rotateDeg deg, translate (~cx, ~cy)))

  fun skewXDeg deg : matrix =
    {a = 1.0, b = 0.0, c = Math.tan (degToRad deg), d = 1.0, e = 0.0, f = 0.0}

  fun skewYDeg deg : matrix =
    {a = 1.0, b = Math.tan (degToRad deg), c = 0.0, d = 1.0, e = 0.0, f = 0.0}

  fun det ({a, b, c, d, ...} : matrix) : real =
    a * d - b * c

  fun inverse (m as {a, b, c, d, e, f} : matrix) : matrix option =
    if not (isFiniteMat m) then NONE
    else
      let val dt = det m
      in
        if not (Real.isFinite dt) orelse Real.abs dt < detEps then NONE
        else
          let
            val inv = 1.0 / dt
            val a' = d * inv
            val b' = ~b * inv
            val c' = ~c * inv
            val d' = a * inv
            val e' = ~(a' * e + c' * f)
            val f' = ~(b' * e + d' * f)
            val res = {a = a', b = b', c = c', d = d', e = e', f = f'}
          in
            if isFiniteMat res then SOME res else NONE
          end
      end

  fun applyPoint ({a, b, c, d, e, f} : matrix, {x, y} : point) : point =
    {x = a * x + c * y + e, y = b * x + d * y + f}

  fun applyVec ({a, b, c, d, ...} : matrix, {dx, dy} : vec) : vec =
    {dx = a * dx + c * dy, dy = b * dx + d * dy}

  fun applyBox (m : matrix, {minX, minY, maxX, maxY} : box) : box =
    let
      val p1 = applyPoint (m, {x = minX, y = minY})
      val p2 = applyPoint (m, {x = maxX, y = minY})
      val p3 = applyPoint (m, {x = minX, y = maxY})
      val p4 = applyPoint (m, {x = maxX, y = maxY})
    in
      {minX = Real.min (Real.min (#x p1, #x p2), Real.min (#x p3, #x p4)),
       minY = Real.min (Real.min (#y p1, #y p2), Real.min (#y p3, #y p4)),
       maxX = Real.max (Real.max (#x p1, #x p2), Real.max (#x p3, #x p4)),
       maxY = Real.max (Real.max (#y p1, #y p2), Real.max (#y p3, #y p4))}
    end

  fun applyBBox (_, EmptyBox) = EmptyBox
    | applyBBox (m, Box b) = Box (applyBox (m, b))

  (* QR decomposition: M = translate(tx, ty) * rotate(angleRad) * skewX(skewXRad) * scale(scaleX, scaleY) *)
  fun decompose (m as {a, b, c, d, e, f} : matrix) : decomposed option =
    if not (isFiniteMat m) then NONE
    else
      let
        val dt = det m
        val sx = hypot (a, b)
      in
        if not (Real.isFinite dt) orelse Real.abs dt < detEps
           orelse not (Real.isFinite sx) orelse sx < detEps then NONE
        else
          let
            val sy = dt / sx
            val cosA = a / sx
            val sinA = b / sx
            val angleRad = Math.atan2 (b, a)
            val skewXRad = Math.atan ((cosA * c + sinA * d) / sy)
          in
            if Real.isFinite sy andalso Real.isFinite angleRad andalso Real.isFinite skewXRad then
              SOME {tx = e,
                    ty = f,
                    angleRad = angleRad,
                    scaleX = sx,
                    scaleY = sy,
                    skewXRad = skewXRad}
            else NONE
          end
      end

  (* ---- SVG viewBox + preserveAspectRatio ---- *)

  fun alignFactors AlignNone = (0.0, 0.0)
    | alignFactors XMinYMin = (0.0, 0.0)
    | alignFactors XMidYMin = (0.5, 0.0)
    | alignFactors XMaxYMin = (1.0, 0.0)
    | alignFactors XMinYMid = (0.0, 0.5)
    | alignFactors XMidYMid = (0.5, 0.5)
    | alignFactors XMaxYMid = (1.0, 0.5)
    | alignFactors XMinYMax = (0.0, 1.0)
    | alignFactors XMidYMax = (0.5, 1.0)
    | alignFactors XMaxYMax = (1.0, 1.0)

  fun viewBoxMatrix {viewBox, viewport, align, meetOrSlice} : matrix =
    let
      val vx = #minX viewBox
      val vy = #minY viewBox
      val vw = #maxX viewBox - vx
      val vh = #maxY viewBox - vy
      val ex = #minX viewport
      val ey = #minY viewport
      val ew = #maxX viewport - ex
      val eh = #maxY viewport - ey
    in
      if not (Real.isFinite vx andalso Real.isFinite vy
              andalso Real.isFinite vw andalso Real.isFinite vh
              andalso Real.isFinite ex andalso Real.isFinite ey
              andalso Real.isFinite ew andalso Real.isFinite eh)
         orelse not (vw > 0.0) orelse not (vh > 0.0) then identity
      else
        let
          val sx0 = ew / vw
          val sy0 = eh / vh
          val (sx, sy) =
            case align of
              AlignNone => (sx0, sy0)
            | _ =>
                let
                  val s =
                    case meetOrSlice of
                      Meet => Real.min (sx0, sy0)
                    | Slice => Real.max (sx0, sy0)
                in
                  (s, s)
                end
          val (ax, ay) = alignFactors align
          val tx = ex + ax * (ew - vw * sx) - vx * sx
          val ty = ey + ay * (eh - vh * sy) - vy * sy
          val res = {a = sx, b = 0.0, c = 0.0, d = sy, e = tx, f = ty}
        in
          if isFiniteMat res then res else identity
        end
    end

  (* ---- Elliptical arcs (W3C SVG 1.1 Appendix F.6) ---- *)

  fun arcToCenter ({from, rx = rx0, ry = ry0, xAxisRotationDeg, largeArc, sweep, to} : arc_endpoint) : arc_center option =
    let
      val x1 = #x from
      val y1 = #y from
      val x2 = #x to
      val y2 = #y to
      val rxAbs = Real.abs rx0
      val ryAbs = Real.abs ry0
    in
      if not (Real.isFinite x1 andalso Real.isFinite y1
              andalso Real.isFinite x2 andalso Real.isFinite y2
              andalso Real.isFinite rxAbs andalso Real.isFinite ryAbs
              andalso Real.isFinite xAxisRotationDeg) then
        NONE
      else if samePoint (from, to) orelse Real.== (rxAbs, 0.0) orelse Real.== (ryAbs, 0.0) then
        NONE
      else
        let
          val phi = degToRad xAxisRotationDeg
          val cphi = Math.cos phi
          val sphi = Math.sin phi
          val dx2 = 0.5 * x1 - 0.5 * x2
          val dy2 = 0.5 * y1 - 0.5 * y2
          val x1p = cphi * dx2 + sphi * dy2
          val y1p = ~sphi * dx2 + cphi * dy2
          val qx0 = x1p / rxAbs
          val qy0 = y1p / ryAbs
          val sqrtLam = hypot (qx0, qy0)
        in
          if not (Real.isFinite sqrtLam) orelse Real.== (sqrtLam, 0.0) then NONE
          else
            let
              val nx = qx0 / sqrtLam
              val ny = qy0 / sqrtLam
              val (rx, ry, qx, qy, sqrtOneMinus, halfAngle) =
                if sqrtLam >= 1.0 then
                  (sqrtLam * rxAbs, sqrtLam * ryAbs, nx, ny, 0.0, 0.5 * Math.pi)
                else
                  let
                    val oneMinusLam = (1.0 - sqrtLam) * (1.0 + sqrtLam)
                  in
                    if oneMinusLam <= 1.0e~14 * (sqrtLam * sqrtLam) then
                      (rxAbs, ryAbs, qx0, qy0, 0.0, 0.5 * Math.pi)
                    else
                      let val som = Math.sqrt oneMinusLam
                      in (rxAbs, ryAbs, qx0, qy0, som, Math.atan2 (sqrtLam, som)) end
                  end
              val sign = if largeArc = sweep then ~1.0 else 1.0
              val sSom = sign * sqrtOneMinus
              val cxp = sSom * rx * ny
              val cyp = ~(sSom * ry * nx)
              val mx = 0.5 * x1 + 0.5 * x2
              val my = 0.5 * y1 + 0.5 * y2
              val cx = cphi * cxp - sphi * cyp + mx
              val cy = sphi * cxp + cphi * cyp + my
              val ux = qx - sSom * ny
              val uy = qy + sSom * nx
              val theta1 =
                if Real.== (ux, 0.0) andalso Real.== (uy, 0.0) then 0.0
                else Math.atan2 (uy, ux)
              val absSmall = 2.0 * halfAngle
              val absD = if largeArc then twoPi - absSmall else absSmall
              val dtheta = if sweep then absD else ~absD
            in
              if Real.isFinite cx andalso Real.isFinite cy
                 andalso Real.isFinite rx andalso Real.isFinite ry
                 andalso Real.isFinite theta1 andalso Real.isFinite dtheta then
                SOME {cx = cx,
                      cy = cy,
                      rx = rx,
                      ry = ry,
                      phiRad = phi,
                      theta1Rad = theta1,
                      deltaThetaRad = dtheta}
              else NONE
            end
        end
    end

  fun evalArcCenter ({cx, cy, rx, ry, phiRad, ...} : arc_center, theta : real) : point =
    let
      val cphi = Math.cos phiRad
      val sphi = Math.sin phiRad
      val rxCos = rx * Math.cos theta
      val rySin = ry * Math.sin theta
    in
      {x = cx + cphi * rxCos - sphi * rySin,
       y = cy + sphi * rxCos + cphi * rySin}
    end

  fun derivArcCenter ({rx, ry, phiRad, ...} : arc_center, theta : real) : vec =
    let
      val cphi = Math.cos phiRad
      val sphi = Math.sin phiRad
      val rxSin = ~(rx * Math.sin theta)
      val ryCos = ry * Math.cos theta
    in
      {dx = cphi * rxSin - sphi * ryCos,
       dy = sphi * rxSin + cphi * ryCos}
    end

  fun lineCubic (p0, p1) =
    (p0, lerpPt (1.0 / 3.0) (p0, p1), lerpPt (2.0 / 3.0) (p0, p1), p1)

  (* Maisonobe (2003): split into segments of at most pi/4 with alpha = (4/3) * tan(delta/4). *)
  fun arcToCubics (arc : arc_endpoint) : (point * point * point * point) list =
    case arcToCenter arc of
      NONE =>
        if not (isFinitePt (#from arc) andalso isFinitePt (#to arc))
           orelse samePoint (#from arc, #to arc) then []
        else [lineCubic (#from arc, #to arc)]
    | SOME c =>
        let
          val absD = Real.abs (#deltaThetaRad c)
          val k = Int.max (1, Real.ceil (absD / (Math.pi / 4.0)))
          val delta = #deltaThetaRad c / Real.fromInt k
          val alpha = (4.0 / 3.0) * Math.tan (0.25 * delta)
          fun build (i, pStart, acc) =
            if i >= k then List.rev acc
            else
              let
                val t1 = #theta1Rad c + Real.fromInt i * delta
                val t2 = #theta1Rad c + Real.fromInt (i + 1) * delta
                val pEnd =
                  if i + 1 = k then #to arc
                  else evalArcCenter (c, t2)
                val d1 = derivArcCenter (c, t1)
                val d2 = derivArcCenter (c, t2)
                val c1 = addVec (pStart, scaleVec (alpha, d1))
                val c2 = addVec (pEnd, scaleVec (~alpha, d2))
              in
                build (i + 1, pEnd, (pStart, c1, c2, pEnd) :: acc)
              end
        in
          build (0, #from arc, [])
        end

  (* ---- Curves: degree elevation, evaluation, tangents, splitting ---- *)

  fun quadToCubic (p0 : point, p1 : point, p2 : point) =
    let
      val c1 = {x = (#x p0 + 2.0 * #x p1) / 3.0, y = (#y p0 + 2.0 * #y p1) / 3.0}
      val c2 = {x = (#x p2 + 2.0 * #x p1) / 3.0, y = (#y p2 + 2.0 * #y p1) / 3.0}
    in
      (p0, c1, c2, p2)
    end

  fun evalQuad (p0 : point, p1 : point, p2 : point, t : real) : point =
    let
      val u = 1.0 - t
      val u2 = u * u
      val ut2 = 2.0 * u * t
      val t2 = t * t
    in
      {x = u2 * #x p0 + ut2 * #x p1 + t2 * #x p2,
       y = u2 * #y p0 + ut2 * #y p1 + t2 * #y p2}
    end

  fun evalCubic (p0 : point, p1 : point, p2 : point, p3 : point, t : real) : point =
    let
      val u = 1.0 - t
      val u2 = u * u
      val t2 = t * t
      val b0 = u2 * u
      val b1 = 3.0 * u2 * t
      val b2 = 3.0 * u * t2
      val b3 = t2 * t
    in
      {x = b0 * #x p0 + b1 * #x p1 + b2 * #x p2 + b3 * #x p3,
       y = b0 * #y p0 + b1 * #y p1 + b2 * #y p2 + b3 * #y p3}
    end

  fun evalSegment (SegLine (p0, p1), t) = lerpPt t (p0, p1)
    | evalSegment (SegQuad (p0, p1, p2), t) = evalQuad (p0, p1, p2, t)
    | evalSegment (SegCubic (p0, p1, p2, p3), t) = evalCubic (p0, p1, p2, p3, t)
    | evalSegment (SegArc arc, t) =
        if Real.== (t, 0.0) then #from arc
        else if Real.== (t, 1.0) then #to arc
        else
          (case arcToCenter arc of
             NONE => lerpPt t (#from arc, #to arc)
           | SOME c => evalArcCenter (c, #theta1Rad c + t * #deltaThetaRad c))

  fun quadDeriv (p0 : point, p1 : point, p2 : point, t : real) : vec =
    let
      val u = 1.0 - t
      val d01x = #x p1 - #x p0
      val d01y = #y p1 - #y p0
      val d12x = #x p2 - #x p1
      val d12y = #y p2 - #y p1
    in
      {dx = 2.0 * (u * d01x + t * d12x),
       dy = 2.0 * (u * d01y + t * d12y)}
    end

  fun cubicDeriv (p0 : point, p1 : point, p2 : point, p3 : point, t : real) : vec =
    let
      val u = 1.0 - t
      val a0 = 3.0 * u * u
      val a1 = 6.0 * u * t
      val a2 = 3.0 * t * t
    in
      {dx = a0 * (#x p1 - #x p0) + a1 * (#x p2 - #x p1) + a2 * (#x p3 - #x p2),
       dy = a0 * (#y p1 - #y p0) + a1 * (#y p2 - #y p1) + a2 * (#y p3 - #y p2)}
    end

  fun firstNonZero [] = {dx = 0.0, dy = 0.0}
    | firstNonZero (v :: vs) =
        if norm v > tanEps then v else firstNonZero vs

  fun tangentAt (SegLine (p0, p1), _) = subPt (p1, p0)
    | tangentAt (SegQuad (p0, p1, p2), t) =
        let val d = quadDeriv (p0, p1, p2, t)
        in
          if norm d > tanEps then d
          else if t <= tanEps orelse t >= 1.0 - tanEps then subPt (p2, p0)
          else d
        end
    | tangentAt (SegCubic (p0, p1, p2, p3), t) =
        let val d = cubicDeriv (p0, p1, p2, p3, t)
        in
          if norm d > tanEps then d
          else if t <= tanEps then
            firstNonZero [subPt (p1, p0), subPt (p2, p0), subPt (p3, p0)]
          else if t >= 1.0 - tanEps then
            firstNonZero [subPt (p3, p2), subPt (p3, p1), subPt (p3, p0)]
          else
            d
        end
    | tangentAt (SegArc arc, t) =
        (case arcToCenter arc of
           NONE => subPt (#to arc, #from arc)
         | SOME c =>
             let
               val theta = #theta1Rad c + t * #deltaThetaRad c
               val d = derivArcCenter (c, theta)
             in
               scaleVec (#deltaThetaRad c, d)
             end)

  fun vecToAngle v =
    let val n = norm v
    in
      if not (Real.isFinite n) orelse n <= tanEps then NONE
      else SOME (Math.atan2 (#dy v, #dx v))
    end

  fun startAngleRad seg = vecToAngle (tangentAt (seg, 0.0))

  fun endAngleRad seg = vecToAngle (tangentAt (seg, 1.0))

  fun splitSegment (SegLine (p0, p1), t) =
        let val m = lerpPt t (p0, p1)
        in (SegLine (p0, m), SegLine (m, p1)) end
    | splitSegment (SegQuad (p0, p1, p2), t) =
        let
          val q0 = lerpPt t (p0, p1)
          val q1 = lerpPt t (p1, p2)
          val r = lerpPt t (q0, q1)
        in
          (SegQuad (p0, q0, r), SegQuad (r, q1, p2))
        end
    | splitSegment (SegCubic (p0, p1, p2, p3), t) =
        let
          val q0 = lerpPt t (p0, p1)
          val q1 = lerpPt t (p1, p2)
          val q2 = lerpPt t (p2, p3)
          val r0 = lerpPt t (q0, q1)
          val r1 = lerpPt t (q1, q2)
          val s = lerpPt t (r0, r1)
        in
          (SegCubic (p0, q0, r0, s), SegCubic (s, r1, q2, p3))
        end
    | splitSegment (SegArc arc, t) =
        (case arcToCenter arc of
           NONE =>
             let
               val m = lerpPt t (#from arc, #to arc)
               val a1 = {from = #from arc, rx = 0.0, ry = 0.0,
                         xAxisRotationDeg = #xAxisRotationDeg arc,
                         largeArc = false, sweep = #sweep arc, to = m}
               val a2 = {from = m, rx = 0.0, ry = 0.0,
                         xAxisRotationDeg = #xAxisRotationDeg arc,
                         largeArc = false, sweep = #sweep arc, to = #to arc}
             in
               (SegArc a1, SegArc a2)
             end
         | SOME c =>
             let
               val dt1 = t * #deltaThetaRad c
               val dt2 = (1.0 - t) * #deltaThetaRad c
               val mid =
                 if Real.== (t, 0.0) then #from arc
                 else if Real.== (t, 1.0) then #to arc
                 else evalArcCenter (c, #theta1Rad c + dt1)
               val sweep1 = if Real.== (dt1, 0.0) then #sweep arc else dt1 > 0.0
               val sweep2 = if Real.== (dt2, 0.0) then #sweep arc else dt2 > 0.0
               val a1 = {from = #from arc,
                         rx = #rx c,
                         ry = #ry c,
                         xAxisRotationDeg = #xAxisRotationDeg arc,
                         largeArc = Real.abs dt1 > Math.pi,
                         sweep = sweep1,
                         to = mid}
               val a2 = {from = mid,
                         rx = #rx c,
                         ry = #ry c,
                         xAxisRotationDeg = #xAxisRotationDeg arc,
                         largeArc = Real.abs dt2 > Math.pi,
                         sweep = sweep2,
                         to = #to arc}
             in
               (SegArc a1, SegArc a2)
             end)

  (* ---- Exact analytical tight bounding boxes ---- *)

  fun quadAxisBounds (a0, a1, a2) =
    let
      val lo = Real.min (a0, a2)
      val hi = Real.max (a0, a2)
      val d0 = a0 - a1
      val d2 = a2 - a1
      val denom = d0 + d2
    in
      if Real.abs denom > 0.0 then
        let val t = d0 / denom
        in
          if t > 0.0 andalso t < 1.0 then
            let
              val u = 1.0 - t
              val v = u * u * a0 + 2.0 * u * t * a1 + t * t * a2
            in
              (Real.min (lo, v), Real.max (hi, v))
            end
          else (lo, hi)
        end
      else (lo, hi)
    end

  fun cubicAxisBounds (a0, a1, a2, a3) =
    let
      val lo0 = Real.min (a0, a3)
      val hi0 = Real.max (a0, a3)
      (* B'(t) = 3 * (a * t^2 + 2 * b * t + c) = 0 *)
      val d0 = a1 - a0
      val d1 = a2 - a1
      val d2 = a3 - a2
      val b00 = d1 - d0
      val a00 = (d2 - d1) - b00
      val c00 = d0
      val sc = Real.max (Real.abs a00, Real.max (Real.abs b00, Real.abs c00))
      val roots =
        if not (sc > 0.0) then []
        else
          let
            val a = a00 / sc
            val b = b00 / sc
            val c = c00 / sc
          in
            if Real.abs a < 1.0e~12 then
              if Real.abs b > 1.0e~12 then [~c / (2.0 * b)] else []
            else
              let val disc = b * b - a * c
              in
                if disc < 0.0 then []
                else
                  let
                    val s = Math.sqrt disc
                    val q = if b >= 0.0 then ~(b + s) else ~(b - s)
                    val t1 = q / a
                    val t2 = if Real.== (q, 0.0) then 0.0 else c / q
                  in
                    [t1, t2]
                  end
              end
          end
      fun eval1D t =
        let
          val u = 1.0 - t
          val u2 = u * u
          val t2 = t * t
        in
          u2 * u * a0 + 3.0 * u2 * t * a1 + 3.0 * u * t2 * a2 + t2 * t * a3
        end
      fun addRoot (t, (lo, hi)) =
        if t > 0.0 andalso t < 1.0 then
          let val v = eval1D t
          in (Real.min (lo, v), Real.max (hi, v)) end
        else (lo, hi)
    in
      List.foldl addRoot (lo0, hi0) roots
    end

  fun boundsOfPoints (p0 : point, rest : point list) : box =
    List.foldl
      (fn ({x, y}, {minX, minY, maxX, maxY}) =>
        {minX = Real.min (minX, x), minY = Real.min (minY, y),
         maxX = Real.max (maxX, x), maxY = Real.max (maxY, y)})
      {minX = #x p0, minY = #y p0, maxX = #x p0, maxY = #y p0}
      rest

  fun arcExtremumPoints (c : arc_center, theta0 : real, lo : real, hi : real, acc : point list) : point list =
    let
      val kStart = Real.floor ((lo - theta0) / Math.pi)
      val kEnd = Real.ceil ((hi - theta0) / Math.pi)
      fun loop (k, pts) =
        if k > kEnd then pts
        else
          let val th = theta0 + Real.fromInt k * Math.pi
          in
            if th > lo andalso th < hi then
              loop (k + 1, evalArcCenter (c, th) :: pts)
            else
              loop (k + 1, pts)
          end
    in
      loop (kStart, acc)
    end

  fun segmentBounds (SegLine (p0, p1)) = boundsOfPoints (p0, [p1])
    | segmentBounds (SegQuad (p0, p1, p2)) =
        let
          val (minX, maxX) = quadAxisBounds (#x p0, #x p1, #x p2)
          val (minY, maxY) = quadAxisBounds (#y p0, #y p1, #y p2)
        in
          {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | segmentBounds (SegCubic (p0, p1, p2, p3)) =
        let
          val (minX, maxX) = cubicAxisBounds (#x p0, #x p1, #x p2, #x p3)
          val (minY, maxY) = cubicAxisBounds (#y p0, #y p1, #y p2, #y p3)
        in
          {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | segmentBounds (SegArc arc) =
        (case arcToCenter arc of
           NONE => boundsOfPoints (#from arc, [#to arc])
         | SOME c =>
             let
               val cphi = Math.cos (#phiRad c)
               val sphi = Math.sin (#phiRad c)
               val thetaX = Math.atan2 (~(#ry c * sphi), #rx c * cphi)
               val thetaY = Math.atan2 (#ry c * cphi, #rx c * sphi)
               val tStart = #theta1Rad c
               val tEnd = tStart + #deltaThetaRad c
               val lo = Real.min (tStart, tEnd)
               val hi = Real.max (tStart, tEnd)
               val pts = [#to arc]
               val pts = arcExtremumPoints (c, thetaX, lo, hi, pts)
               val pts = arcExtremumPoints (c, thetaY, lo, hi, pts)
             in
               boundsOfPoints (#from arc, pts)
             end)

  (* ---- Arc length via subdivided 5-point Gauss-Legendre quadrature ---- *)

  val glSqrt70 = Math.sqrt 70.0
  val glSqrt10_7 = Math.sqrt (10.0 / 7.0)
  val glX1 = Math.sqrt (5.0 - 2.0 * glSqrt10_7) / 3.0
  val glX2 = Math.sqrt (5.0 + 2.0 * glSqrt10_7) / 3.0
  val glW0 = 128.0 / 225.0
  val glW1 = (322.0 + 13.0 * glSqrt70) / 900.0
  val glW2 = (322.0 - 13.0 * glSqrt70) / 900.0

  fun gl5 (f, a, b) =
    let
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
      val s0 = glW0 * f mid
      val s1 = glW1 * (f (mid - half * glX1) + f (mid + half * glX1))
      val s2 = glW2 * (f (mid - half * glX2) + f (mid + half * glX2))
    in
      half * (s0 + s1 + s2)
    end

  fun adaptiveGl5 (f, a, b, whole, depth) =
    let
      val mid = 0.5 * (a + b)
      val left = gl5 (f, a, mid)
      val right = gl5 (f, mid, b)
      val sum = left + right
    in
      if depth <= 0 orelse not (Real.isFinite sum)
         orelse Real.abs (sum - whole) <= 1.0e~10 * sum + 1.0e~300 then
        sum
      else
        adaptiveGl5 (f, a, mid, left, depth - 1)
        + adaptiveGl5 (f, mid, b, right, depth - 1)
    end

  (* Subdivide [0, 1] into 4 equal panels of 5-point Gauss-Legendre, with adaptive
     refinement on high-curvature or near-cusp panels. *)
  fun integrateUnit f =
    let
      fun panel (a, b) = adaptiveGl5 (f, a, b, gl5 (f, a, b), 6)
    in
      panel (0.0, 0.25) + panel (0.25, 0.5) + panel (0.5, 0.75) + panel (0.75, 1.0)
    end

  fun segmentLength (SegLine (p0, p1)) = dist (p0, p1)
    | segmentLength (SegQuad (p0, p1, p2)) =
        integrateUnit (fn t => norm (quadDeriv (p0, p1, p2, t)))
    | segmentLength (SegCubic (p0, p1, p2, p3)) =
        integrateUnit (fn t => norm (cubicDeriv (p0, p1, p2, p3, t)))
    | segmentLength (SegArc arc) =
        (case arcToCenter arc of
           NONE => dist (#from arc, #to arc)
         | SOME c =>
             let
               val absDt = Real.abs (#deltaThetaRad c)
               val rx = #rx c
               val ry = #ry c
               val t1 = #theta1Rad c
               val dt = #deltaThetaRad c
             in
               if Real.== (rx, ry) then rx * absDt
               else
                 integrateUnit (fn t =>
                   let
                     val th = t1 + t * dt
                     val dx = ~(rx * Math.sin th)
                     val dy = ry * Math.cos th
                   in
                     absDt * hypot (dx, dy)
                   end)
             end)

  (* ---- Adaptive flatness-based flattening ---- *)

  val maxFlattenDepth = 16
  val maxArcFlatSteps = 65536

  fun flattenQuadRec (eps, depth, p0 : point, p1 : point, p2 : point, acc : point list) : point list =
    let
      val err = 0.25 * hypot (2.0 * #x p1 - #x p0 - #x p2, 2.0 * #y p1 - #y p0 - #y p2)
    in
      if not (Real.isFinite err) orelse depth <= 0 orelse err <= eps then p2 :: acc
      else
        let
          val q0 = lerpPt 0.5 (p0, p1)
          val q1 = lerpPt 0.5 (p1, p2)
          val r = lerpPt 0.5 (q0, q1)
          val acc1 = flattenQuadRec (eps, depth - 1, p0, q0, r, acc)
        in
          flattenQuadRec (eps, depth - 1, r, q1, p2, acc1)
        end
    end

  fun flattenCubicRec (eps, depth, p0 : point, p1 : point, p2 : point, p3 : point, acc : point list) : point list =
    let
      val d1 = hypot (3.0 * #x p1 - 2.0 * #x p0 - #x p3, 3.0 * #y p1 - 2.0 * #y p0 - #y p3)
      val d2 = hypot (3.0 * #x p2 - #x p0 - 2.0 * #x p3, 3.0 * #y p2 - #y p0 - 2.0 * #y p3)
      val err = 0.25 * Real.max (d1, d2)
    in
      if not (Real.isFinite d1 andalso Real.isFinite d2) orelse depth <= 0 orelse err <= eps then p3 :: acc
      else
        let
          val q0 = lerpPt 0.5 (p0, p1)
          val q1 = lerpPt 0.5 (p1, p2)
          val q2 = lerpPt 0.5 (p2, p3)
          val r0 = lerpPt 0.5 (q0, q1)
          val r1 = lerpPt 0.5 (q1, q2)
          val s = lerpPt 0.5 (r0, r1)
          val acc1 = flattenCubicRec (eps, depth - 1, p0, q0, r0, s, acc)
        in
          flattenCubicRec (eps, depth - 1, s, r1, q2, p3, acc1)
        end
    end

  fun flattenSegment (tol, seg) : point list =
    let val eps = if Real.isFinite tol andalso tol > 1.0e~9 then tol else 1.0e~9
    in
      case seg of
        SegLine (p0, p1) => [p0, p1]
      | SegQuad (p0, p1, p2) => List.rev (flattenQuadRec (eps, maxFlattenDepth, p0, p1, p2, [p0]))
      | SegCubic (p0, p1, p2, p3) => List.rev (flattenCubicRec (eps, maxFlattenDepth, p0, p1, p2, p3, [p0]))
      | SegArc arc =>
          (case arcToCenter arc of
             NONE => [#from arc, #to arc]
           | SOME c =>
               let
                 val rMax = Real.max (#rx c, #ry c)
                 val absDt = Real.abs (#deltaThetaRad c)
                 val nRaw =
                   if rMax <= 0.0 then 1
                   else if eps >= 2.0 * rMax then
                     if absDt > Math.pi then 2 else 1
                   else
                     let
                       val ratio = clamp (0.0, 1.0) (eps / (2.0 * rMax))
                       val maxStep = 4.0 * Math.asin (Math.sqrt ratio)
                     in
                       if maxStep <= 0.0 then maxArcFlatSteps
                       else
                         let val stepsF = absDt / maxStep
                         in
                           if not (Real.isFinite stepsF)
                              orelse stepsF >= Real.fromInt maxArcFlatSteps then
                             maxArcFlatSteps
                           else Real.ceil stepsF
                         end
                     end
                 val n = Int.max (1, Int.min (maxArcFlatSteps, nRaw))
                 val dt = #deltaThetaRad c / Real.fromInt n
                 fun go (i, acc) =
                   if i >= n then List.rev (#to arc :: acc)
                   else go (i + 1, evalArcCenter (c, #theta1Rad c + Real.fromInt i * dt) :: acc)
               in
                 go (1, [#from arc])
               end)
    end

  (* ---- Affine segment transformation ---- *)

  fun transformSegment (m, SegLine (p0, p1)) =
        SegLine (applyPoint (m, p0), applyPoint (m, p1))
    | transformSegment (m, SegQuad (p0, p1, p2)) =
        SegQuad (applyPoint (m, p0), applyPoint (m, p1), applyPoint (m, p2))
    | transformSegment (m, SegCubic (p0, p1, p2, p3)) =
        SegCubic (applyPoint (m, p0), applyPoint (m, p1), applyPoint (m, p2), applyPoint (m, p3))
    | transformSegment (m, SegArc arc) =
        let
          val from' = applyPoint (m, #from arc)
          val to' = applyPoint (m, #to arc)
          val dt = det m
        in
          case arcToCenter arc of
            NONE =>
              SegArc {from = from', rx = 0.0, ry = 0.0, xAxisRotationDeg = 0.0,
                      largeArc = #largeArc arc, sweep = #sweep arc, to = to'}
          | SOME c =>
              let
                val linNormSq = #a m * #a m + #b m * #b m + #c m * #c m + #d m * #d m
              in
              if not (isFiniteMat m) orelse not (Real.isFinite dt)
                 orelse not (Real.isFinite linNormSq)
                 orelse Real.abs dt <= 1.0e~14 * linNormSq then
                SegArc {from = from', rx = 0.0, ry = 0.0, xAxisRotationDeg = 0.0,
                        largeArc = #largeArc arc, sweep = #sweep arc, to = to'}
              else
                let
                  val cphi = Math.cos (#phiRad c)
                  val sphi = Math.sin (#phiRad c)
                  val rx = #rx c
                  val ry = #ry c
                  (* A = R(phi) * diag(rx, ry); J = L * A *)
                  val a11 = rx * cphi
                  val a12 = ~(ry * sphi)
                  val a21 = rx * sphi
                  val a22 = ry * cphi
                  val j11 = #a m * a11 + #c m * a21
                  val j12 = #a m * a12 + #c m * a22
                  val j21 = #b m * a11 + #d m * a21
                  val j22 = #b m * a12 + #d m * a22
                  (* Symmetric 2x2 G = J * J^T *)
                  val g11 = j11 * j11 + j12 * j12
                  val g22 = j21 * j21 + j22 * j22
                  val g12 = j11 * j21 + j12 * j22
                  val tr = g11 + g22
                  val diff = g11 - g22
                  val disc = hypot (diff, 2.0 * g12)
                  val lam1 = 0.5 * (tr + disc)
                  val detJ = j11 * j22 - j12 * j21
                  val lam2 = if lam1 > 0.0 then (detJ * detJ) / lam1 else 0.0
                  val rx' = Math.sqrt lam1
                  val ry' = Math.sqrt lam2
                  val phi' = 0.5 * Math.atan2 (2.0 * g12, diff)
                  val sweep' = if dt < 0.0 then not (#sweep arc) else #sweep arc
                  (* If the source arc is an exact half-ellipse (|deltaTheta| = pi,
                     including Lambda >= 1 arcs), ensure the transformed endpoints
                     yield lambda >= 1 so arcToCenter does not amplify rounding into
                     sqrt(eps) center drift on high-eccentricity ellipses. *)
                  val (rxOut, ryOut) =
                    if Real.abs (Real.abs (#deltaThetaRad c) - Math.pi) < 1.0e~11
                       andalso rx' > 0.0 andalso ry' > 0.0 then
                      let
                        val c2 = Math.cos phi'
                        val s2 = Math.sin phi'
                        val dx2 = 0.5 * #x from' - 0.5 * #x to'
                        val dy2 = 0.5 * #y from' - 0.5 * #y to'
                        val xp = c2 * dx2 + s2 * dy2
                        val yp = ~s2 * dx2 + c2 * dy2
                        val qx = xp / rx'
                        val qy = yp / ry'
                        val sl = hypot (qx, qy)
                      in
                        if sl > 0.0 andalso sl < 1.0 then
                          let val f = sl * (1.0 - 1.0e~14)
                          in (rx' * f, ry' * f) end
                        else (rx', ry')
                      end
                    else (rx', ry')
                in
                  if Real.isFinite rxOut andalso Real.isFinite ryOut andalso Real.isFinite phi' then
                    SegArc {from = from',
                            rx = rxOut,
                            ry = ryOut,
                            xAxisRotationDeg = radToDeg phi',
                            largeArc = #largeArc arc,
                            sweep = sweep',
                            to = to'}
                  else
                    SegArc {from = from', rx = 0.0, ry = 0.0, xAxisRotationDeg = 0.0,
                            largeArc = #largeArc arc, sweep = sweep', to = to'}
                end
              end
        end

  (* ---- Distance, winding, and contour flattening ---- *)

  fun pointToSegDistSq (p : point, a : point, b : point) : real =
    let
      val px = #x p
      val py = #y p
      val x0 = #x a
      val y0 = #y a
      val dx = #x b - x0
      val dy = #y b - y0
      val lenSq = dx * dx + dy * dy
    in
      if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then
        let val ex = px - x0; val ey = py - y0 in ex * ex + ey * ey end
      else if Real.isFinite lenSq andalso lenSq > 0.0 then
        let
          val tRaw = ((px - x0) * dx + (py - y0) * dy) / lenSq
          val t = if tRaw <= 0.0 then 0.0 else if tRaw >= 1.0 then 1.0 else tRaw
          val ex = px - (x0 + t * dx)
          val ey = py - (y0 + t * dy)
        in
          ex * ex + ey * ey
        end
      else
        let
          val hi = Real.max (Real.abs dx, Real.abs dy)
        in
          if not (Real.isFinite hi) orelse Real.== (hi, 0.0) then
            let val ex = px - x0; val ey = py - y0 in ex * ex + ey * ey end
          else
            let
              val sdx = dx / hi
              val sdy = dy / hi
              val sLenSq = sdx * sdx + sdy * sdy
              val tRaw = (((px - x0) / hi) * sdx + ((py - y0) / hi) * sdy) / sLenSq
              val t = if tRaw <= 0.0 then 0.0 else if tRaw >= 1.0 then 1.0 else tRaw
              val ex = px - (x0 + t * dx)
              val ey = py - (y0 + t * dy)
            in
              ex * ex + ey * ey
            end
        end
    end

  val zeroInf = IntInf.fromInt 0

  fun realToDyadic (x : real) : IntInf.int * int =
    if Real.== (x, 0.0) then (zeroInf, 0)
    else
      let
        val {man, exp} = Real.toManExp x
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
      in
        (m, exp - 53)
      end

  fun dyadicAdd ((m1, e1), (m2, e2)) =
    if m1 = zeroInf then (m2, e2)
    else if m2 = zeroInf then (m1, e1)
    else if e1 >= e2 then (IntInf.+ (IntInf.<< (m1, Word.fromInt (e1 - e2)), m2), e2)
    else (IntInf.+ (m1, IntInf.<< (m2, Word.fromInt (e2 - e1))), e1)

  fun dyadicSub (a, (m2, e2)) = dyadicAdd (a, (IntInf.~ m2, e2))

  fun dyadicMul ((m1, e1), (m2, e2)) =
    if m1 = zeroInf orelse m2 = zeroInf then (zeroInf, 0)
    else (IntInf.* (m1, m2), e1 + e2)

  fun isLeftSign (x0, y0, x1, y1, px, py) : int =
    if not (Real.isFinite x0 andalso Real.isFinite y0
            andalso Real.isFinite x1 andalso Real.isFinite y1
            andalso Real.isFinite px andalso Real.isFinite py) then 0
    else
      let
        val lhs = (x1 - x0) * (py - y0)
        val rhs = (px - x0) * (y1 - y0)
        val dt = lhs - rhs
        val sum = Real.abs lhs + Real.abs rhs
        val err = 5.0e~16 * sum + 1.0e~300
      in
        if Real.isFinite sum andalso Real.abs dt > err then
          if dt > 0.0 then 1 else ~1
        else
          let
            val dx0 = realToDyadic x0
            val dy0 = realToDyadic y0
            val dx1 = realToDyadic x1
            val dy1 = realToDyadic y1
            val dpx = realToDyadic px
            val dpy = realToDyadic py
            val (m, _) = dyadicSub (dyadicMul (dyadicSub (dx1, dx0), dyadicSub (dpy, dy0)),
                                    dyadicMul (dyadicSub (dpx, dx0), dyadicSub (dy1, dy0)))
          in
            if m > zeroInf then 1 else if m < zeroInf then ~1 else 0
          end
      end

  fun windingNumber (p : point, edges : (point * point) list) : int =
    if not (isFinitePt p) then 0
    else
      let
        val px = #x p
        val py = #y p
        fun step ((p0 : point, p1 : point), w) =
          let
            val x0 = #x p0
            val y0 = #y p0
            val x1 = #x p1
            val y1 = #y p1
          in
            if y0 <= py then
              if y1 > py andalso isLeftSign (x0, y0, x1, y1, px, py) > 0 then w + 1
              else w
            else
              if y1 <= py andalso isLeftSign (x0, y0, x1, y1, px, py) < 0 then w - 1
              else w
          end
      in
        List.foldl step 0 edges
      end

  val isFinitePoint = isFinitePt

  fun isFiniteSeg (SegLine (p0, p1)) = isFinitePt p0 andalso isFinitePt p1
    | isFiniteSeg (SegQuad (p0, p1, p2)) =
        isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2
    | isFiniteSeg (SegCubic (p0, p1, p2, p3)) =
        isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2 andalso isFinitePt p3
    | isFiniteSeg (SegArc {from, rx, ry, xAxisRotationDeg, to, ...}) =
        isFinitePt from andalso isFinitePt to
        andalso Real.isFinite rx andalso Real.isFinite ry
        andalso Real.isFinite xAxisRotationDeg

  val isFiniteSegment = isFiniteSeg

  val isFiniteMatrix = isFiniteMat

  fun isIdentityMatrix ({a, b, c, d, e, f} : matrix) : bool =
    Real.abs (a - 1.0) <= 1.0e~12 andalso Real.abs b <= 1.0e~12
    andalso Real.abs c <= 1.0e~12 andalso Real.abs (d - 1.0) <= 1.0e~12
    andalso Real.abs e <= 1.0e~12 andalso Real.abs f <= 1.0e~12

  fun segmentStart (SegLine (p0, _)) = p0
    | segmentStart (SegQuad (p0, _, _)) = p0
    | segmentStart (SegCubic (p0, _, _, _)) = p0
    | segmentStart (SegArc a) = #from a

  fun segmentEnd (SegLine (_, p1)) = p1
    | segmentEnd (SegQuad (_, _, p2)) = p2
    | segmentEnd (SegCubic (_, _, _, p3)) = p3
    | segmentEnd (SegArc a) = #to a

  fun contoursBounds (contours : segment list list) : bbox =
    List.foldl (fn (segs, bb0) =>
      List.foldl (fn (s, bb) =>
        if isFiniteSeg s then
          let val sb = segmentBounds s
          in
            if Real.isFinite (#minX sb) andalso Real.isFinite (#minY sb)
               andalso Real.isFinite (#maxX sb) andalso Real.isFinite (#maxY sb) then
              unionBBox (bb, Box sb)
            else bb
          end
        else bb) bb0 segs) EmptyBox contours

  fun transformContours (m : matrix, contours : segment list list) : segment list list =
    if not (isFiniteMatrix m) then []
    else
      List.map (fn segs =>
        List.mapPartial (fn s =>
          if isFiniteSeg s then
            let val s' = transformSegment (m, s)
            in if isFiniteSeg s' then SOME s' else NONE end
          else NONE) segs) contours

  fun flattenContours (tol : real, contours : segment list list) : (point * point) list =
    let
      fun contourEdges (segs : segment list, acc : (point * point) list) : (point * point) list =
        let
          fun collectPts ([], ptsRev) = List.rev ptsRev
            | collectPts (s :: rest, ptsRev) =
                if not (isFiniteSeg s) then collectPts (rest, ptsRev)
                else
                  let
                    val pts = flattenSegment (tol, s)
                    val ptsToAdd =
                      case (ptsRev, pts) of
                        (prev :: _, first :: tl) =>
                          if dist (prev, first) <= 1.0e~12 then tl else pts
                      | _ => pts
                  in
                    collectPts (rest, List.revAppend (ptsToAdd, ptsRev))
                  end
          val pts = collectPts (segs, [])
          fun toPairs ([], a) = a
            | toPairs ([_], a) = a
            | toPairs (p0 :: (rest as (p1 :: _)), a) = toPairs (rest, (p0, p1) :: a)
          fun lastOf (first, []) = first
            | lastOf (_, [x]) = x
            | lastOf (first, _ :: xs) = lastOf (first, xs)
        in
          case pts of
            [] => acc
          | first :: _ =>
              let
                val acc1 = toPairs (pts, acc)
                val last = lastOf (first, pts)
              in
                if not (samePoint (first, last)) then (last, first) :: acc1
                else acc1
              end
        end
    in
      List.rev (List.foldl contourEdges [] contours)
    end
end
