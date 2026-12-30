(* Immutable OGC Simple Features 1.2.1 geometry model (docs/plans/lib/gis.md, M3).

   Implements: GEO_GEOM *)
structure GeoGeom :> GEO_GEOM =
struct
  datatype dim = XY | XYZ | XYM | XYZM

  type coord = {
    x : real,
    y : real,
    z : real option,
    m : real option
  }

  type bbox = {
    minX : real,
    minY : real,
    maxX : real,
    maxY : real
  }

  datatype geom =
      Point of coord option
    | LineString of coord vector
    | Polygon of {exterior : coord vector, holes : coord vector vector} option
    | MultiPoint of coord vector
    | MultiLineString of coord vector vector
    | MultiPolygon of {exterior : coord vector, holes : coord vector vector} vector
    | GeometryCollection of geom vector

  type t = {
    srid : int option,
    dim : dim,
    geom : geom
  }

  type feature = {
    id : string option,
    geometry : t option,
    props : (string * string) list
  }

  fun xy (x, y) : coord = {x = x, y = y, z = NONE, m = NONE}
  fun xyz (x, y, z) : coord = {x = x, y = y, z = SOME z, m = NONE}
  fun xym (x, y, m) : coord = {x = x, y = y, z = NONE, m = SOME m}
  fun xyzm (x, y, z, m) : coord = {x = x, y = y, z = SOME z, m = SOME m}

  fun coordDim (c : coord) : dim =
    case (#z c, #m c) of
      (NONE, NONE) => XY
    | (SOME _, NONE) => XYZ
    | (NONE, SOME _) => XYM
    | (SOME _, SOME _) => XYZM

  fun hasZ XYZ = true
    | hasZ XYZM = true
    | hasZ _ = false

  fun hasM XYM = true
    | hasM XYZM = true
    | hasM _ = false

  fun joinDim (d1, d2) =
    case (hasZ d1 orelse hasZ d2, hasM d1 orelse hasM d2) of
      (false, false) => XY
    | (true, false) => XYZ
    | (false, true) => XYM
    | (true, true) => XYZM

  fun dimComponents XY = 2
    | dimComponents XYZ = 3
    | dimComponents XYM = 3
    | dimComponents XYZM = 4

  fun isFiniteOpt NONE = true
    | isFiniteOpt (SOME r) = Real.isFinite r

  fun isFiniteCoord (c : coord) =
    Real.isFinite (#x c) andalso Real.isFinite (#y c)
    andalso isFiniteOpt (#z c) andalso isFiniteOpt (#m c)

  fun optRealEq (NONE, NONE) = true
    | optRealEq (SOME a, SOME b) = Real.== (a, b)
    | optRealEq _ = false

  fun coordEqual (a : coord, b : coord) =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)
    andalso optRealEq (#z a, #z b) andalso optRealEq (#m a, #m b)

  fun approxR eps (a, b) = Real.abs (a - b) <= eps

  fun optApproxR eps (NONE, NONE) = true
    | optApproxR eps (SOME a, SOME b) = approxR eps (a, b)
    | optApproxR _ _ = false

  fun coordApproxEqual eps (a : coord, b : coord) =
    approxR eps (#x a, #x b) andalso approxR eps (#y a, #y b)
    andalso optApproxR eps (#z a, #z b) andalso optApproxR eps (#m a, #m b)

  fun toGeom2dPoint (c : coord) : Geom2d.point = {x = #x c, y = #y c}
  fun fromGeom2dPoint ({x, y} : Geom2d.point) : coord = xy (x, y)

  fun inferCoordsDim (cs : coord vector) : dim =
    Vector.foldl (fn (c, acc) => joinDim (acc, coordDim c)) XY cs

  fun inferVecCoordsDim (v : coord vector vector) : dim =
    Vector.foldl (fn (cs, acc) => joinDim (acc, inferCoordsDim cs)) XY v

  fun inferPolyDim ({exterior, holes} : {exterior : coord vector, holes : coord vector vector}) : dim =
    joinDim (inferCoordsDim exterior, inferVecCoordsDim holes)

  fun inferPolysDim (ps : {exterior : coord vector, holes : coord vector vector} vector) : dim =
    Vector.foldl (fn (p, acc) => joinDim (acc, inferPolyDim p)) XY ps

  fun empty d g : t = {srid = NONE, dim = d, geom = g}
  fun make srid d g : t = {srid = srid, dim = d, geom = g}

  fun point c = {srid = NONE, dim = coordDim c, geom = Point (SOME c)}
  fun lineString cs = {srid = NONE, dim = inferCoordsDim cs, geom = LineString cs}
  fun polygon r = {srid = NONE, dim = inferPolyDim r, geom = Polygon (SOME r)}
  fun multiPoint cs = {srid = NONE, dim = inferCoordsDim cs, geom = MultiPoint cs}
  fun multiLineString ls = {srid = NONE, dim = inferVecCoordsDim ls, geom = MultiLineString ls}
  fun multiPolygon ps = {srid = NONE, dim = inferPolysDim ps, geom = MultiPolygon ps}

  fun geometryCollection (ts : t vector) : t =
    let
      val n = Vector.length ts
      val d = Vector.foldl (fn (x : t, acc) => joinDim (acc, #dim x)) XY ts
      val srid =
        if n = 0 then NONE
        else
          let
            val s0 = #srid (Vector.sub (ts, 0))
            fun allSame i =
              if i >= n then true
              else #srid (Vector.sub (ts, i)) = s0 andalso allSame (i + 1)
          in
            if allSame 1 then s0 else NONE
          end
    in
      {srid = srid, dim = d, geom = GeometryCollection (Vector.map #geom ts)}
    end

  fun geomIsEmpty g =
    case g of
      Point NONE => true
    | Point (SOME _) => false
    | LineString cs => Vector.length cs = 0
    | Polygon NONE => true
    | Polygon (SOME {exterior, ...}) => Vector.length exterior = 0
    | MultiPoint cs => Vector.length cs = 0
    | MultiLineString ls => Vector.all (fn cs => Vector.length cs = 0) ls
    | MultiPolygon ps => Vector.all (fn {exterior, ...} => Vector.length exterior = 0) ps
    | GeometryCollection gs => Vector.all geomIsEmpty gs

  fun isEmpty (g : t) = geomIsEmpty (#geom g)

  fun geomTypeName (g : t) =
    case #geom g of
      Point _ => "Point"
    | LineString _ => "LineString"
    | Polygon _ => "Polygon"
    | MultiPoint _ => "MultiPoint"
    | MultiLineString _ => "MultiLineString"
    | MultiPolygon _ => "MultiPolygon"
    | GeometryCollection _ => "GeometryCollection"

  fun coordCountGeom g =
    case g of
      Point NONE => 0
    | Point (SOME _) => 1
    | LineString cs => Vector.length cs
    | Polygon NONE => 0
    | Polygon (SOME {exterior, holes}) =>
        Vector.foldl (fn (h, acc) => acc + Vector.length h) (Vector.length exterior) holes
    | MultiPoint cs => Vector.length cs
    | MultiLineString ls =>
        Vector.foldl (fn (cs, acc) => acc + Vector.length cs) 0 ls
    | MultiPolygon ps =>
        Vector.foldl (fn ({exterior, holes}, acc) =>
          Vector.foldl (fn (h, a) => a + Vector.length h) (acc + Vector.length exterior) holes) 0 ps
    | GeometryCollection gs =>
        Vector.foldl (fn (sub, acc) => acc + coordCountGeom sub) 0 gs

  fun coordCount (g : t) = coordCountGeom (#geom g)

  fun ringCountGeom g =
    case g of
      Polygon NONE => 0
    | Polygon (SOME {exterior, holes}) =>
        if Vector.length exterior = 0 andalso Vector.length holes = 0 then 0
        else 1 + Vector.length holes
    | MultiPolygon ps =>
        Vector.foldl (fn ({exterior, holes}, acc) =>
          if Vector.length exterior = 0 andalso Vector.length holes = 0 then acc
          else acc + 1 + Vector.length holes) 0 ps
    | GeometryCollection gs =>
        Vector.foldl (fn (sub, acc) => acc + ringCountGeom sub) 0 gs
    | _ => 0

  fun ringCount (g : t) = ringCountGeom (#geom g)

  fun partCountGeom g =
    case g of
      Point NONE => 0
    | Point (SOME _) => 1
    | LineString cs => if Vector.length cs = 0 then 0 else 1
    | Polygon NONE => 0
    | Polygon (SOME {exterior, ...}) => if Vector.length exterior = 0 then 0 else 1
    | MultiPoint cs => Vector.length cs
    | MultiLineString ls => Vector.length ls
    | MultiPolygon ps => Vector.length ps
    | GeometryCollection gs => Vector.length gs

  fun partCount (g : t) = partCountGeom (#geom g)

  fun collectPoints (g, acc) =
    case g of
      Point NONE => acc
    | Point (SOME c) => c :: acc
    | LineString cs => Vector.foldl (op ::) acc cs
    | Polygon NONE => acc
    | Polygon (SOME {exterior, holes}) =>
        let
          val acc1 = Vector.foldl (op ::) acc exterior
        in
          Vector.foldl (fn (h, a) => Vector.foldl (op ::) a h) acc1 holes
        end
    | MultiPoint cs => Vector.foldl (op ::) acc cs
    | MultiLineString ls => Vector.foldl (fn (cs, a) => Vector.foldl (op ::) a cs) acc ls
    | MultiPolygon ps =>
        Vector.foldl (fn ({exterior, holes}, a) =>
          let
            val a1 = Vector.foldl (op ::) a exterior
          in
            Vector.foldl (fn (h, a2) => Vector.foldl (op ::) a2 h) a1 holes
          end) acc ps
    | GeometryCollection gs => Vector.foldl collectPoints acc gs

  fun toPoints (g : t) : coord vector =
    Vector.fromList (List.rev (collectPoints (#geom g, [])))

  fun bboxExpand (b : bbox, c : coord) : bbox =
    if Real.isFinite (#x c) andalso Real.isFinite (#y c) then
      {minX = Real.min (#minX b, #x c),
       minY = Real.min (#minY b, #y c),
       maxX = Real.max (#maxX b, #x c),
       maxY = Real.max (#maxY b, #y c)}
    else b

  fun expandOpt (NONE, c : coord) : bbox option =
        if Real.isFinite (#x c) andalso Real.isFinite (#y c) then
          SOME {minX = #x c, minY = #y c, maxX = #x c, maxY = #y c}
        else NONE
    | expandOpt (SOME b, c) = SOME (bboxExpand (b, c))

  fun bboxFromCoords cs =
    Vector.foldl (fn (c, acc) => expandOpt (acc, c)) NONE cs

  fun bboxGeom (g, acc) =
    case g of
      Point NONE => acc
    | Point (SOME c) => expandOpt (acc, c)
    | LineString cs => Vector.foldl (fn (c, a) => expandOpt (a, c)) acc cs
    | Polygon NONE => acc
    | Polygon (SOME {exterior, holes}) =>
        let
          val a1 = Vector.foldl (fn (c, a) => expandOpt (a, c)) acc exterior
        in
          Vector.foldl (fn (h, a) => Vector.foldl (fn (c, a2) => expandOpt (a2, c)) a h) a1 holes
        end
    | MultiPoint cs => Vector.foldl (fn (c, a) => expandOpt (a, c)) acc cs
    | MultiLineString ls =>
        Vector.foldl (fn (cs, a) => Vector.foldl (fn (c, a2) => expandOpt (a2, c)) a cs) acc ls
    | MultiPolygon ps =>
        Vector.foldl (fn ({exterior, holes}, a) =>
          let
            val a1 = Vector.foldl (fn (c, a2) => expandOpt (a2, c)) a exterior
          in
            Vector.foldl (fn (h, a2) => Vector.foldl (fn (c, a3) => expandOpt (a3, c)) a2 h) a1 holes
          end) acc ps
    | GeometryCollection gs => Vector.foldl bboxGeom acc gs

  fun envelope (g : t) = bboxGeom (#geom g, NONE)

  fun bboxIntersects (a : bbox, b : bbox) =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b

  fun bboxContains (a : bbox, b : bbox) =
    #minX a <= #minX b andalso #maxX a >= #maxX b
    andalso #minY a <= #minY b andalso #maxY a >= #maxY b

  fun bboxContainsCoord (b : bbox, c : coord) =
    #x c >= #minX b andalso #x c <= #maxX b
    andalso #y c >= #minY b andalso #y c <= #maxY b

  fun bboxUnion (a : bbox, b : bbox) : bbox =
    {minX = Real.min (#minX a, #minX b),
     minY = Real.min (#minY a, #minY b),
     maxX = Real.max (#maxX a, #maxX b),
     maxY = Real.max (#maxY a, #maxY b)}

  fun bboxToGeom2d (b : bbox) : Geom2d.box =
    {minX = #minX b, minY = #minY b, maxX = #maxX b, maxY = #maxY b}

  fun bboxFromGeom2d (b : Geom2d.box) : bbox =
    {minX = #minX b, minY = #minY b, maxX = #maxX b, maxY = #maxY b}

  fun withSrid srid (g : t) : t = {srid = srid, dim = #dim g, geom = #geom g}

  fun mapGeom f g =
    case g of
      Point NONE => Point NONE
    | Point (SOME c) => Point (SOME (f c))
    | LineString cs => LineString (Vector.map f cs)
    | Polygon NONE => Polygon NONE
    | Polygon (SOME {exterior, holes}) =>
        Polygon (SOME {exterior = Vector.map f exterior,
                       holes = Vector.map (Vector.map f) holes})
    | MultiPoint cs => MultiPoint (Vector.map f cs)
    | MultiLineString ls => MultiLineString (Vector.map (Vector.map f) ls)
    | MultiPolygon ps =>
        MultiPolygon (Vector.map (fn {exterior, holes} =>
          {exterior = Vector.map f exterior,
           holes = Vector.map (Vector.map f) holes}) ps)
    | GeometryCollection gs => GeometryCollection (Vector.map (mapGeom f) gs)

  fun transformCoords f (g : t) : t =
    let
      val ng = mapGeom f (#geom g)
      val pts = collectPoints (ng, [])
      val nd =
        case pts of
          [] => #dim g
        | _ => List.foldl (fn (c, acc) => joinDim (acc, coordDim c)) XY pts
    in
      {srid = #srid g, dim = nd, geom = ng}
    end

  fun force2d (g : t) : t =
    {srid = #srid g,
     dim = XY,
     geom = mapGeom (fn c => {x = #x c, y = #y c, z = NONE, m = NONE}) (#geom g)}

  fun force3d defaultZ (g : t) : t =
    let
      val nd = if hasM (#dim g) then XYZM else XYZ
    in
      {srid = #srid g,
       dim = nd,
       geom = mapGeom (fn c =>
         {x = #x c, y = #y c,
          z = (case #z c of SOME z => SOME z | NONE => SOME defaultZ),
          m = #m c}) (#geom g)}
    end

  fun forceDim d (g : t) : t =
    let
      val wantZ = hasZ d
      val wantM = hasM d
    in
      {srid = #srid g,
       dim = d,
       geom = mapGeom (fn c =>
         {x = #x c, y = #y c,
          z = if wantZ then (case #z c of SOME z => SOME z | NONE => SOME 0.0) else NONE,
          m = if wantM then (case #m c of SOME m => SOME m | NONE => SOME 0.0) else NONE}) (#geom g)}
    end

  fun revVec v =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i))
    end

  fun reverseGeom g =
    case g of
      Point p => Point p
    | LineString cs => LineString (revVec cs)
    | Polygon NONE => Polygon NONE
    | Polygon (SOME {exterior, holes}) =>
        Polygon (SOME {exterior = revVec exterior,
                       holes = Vector.map revVec holes})
    | MultiPoint cs => MultiPoint cs
    | MultiLineString ls => MultiLineString (Vector.map revVec ls)
    | MultiPolygon ps =>
        MultiPolygon (Vector.map (fn {exterior, holes} =>
          {exterior = revVec exterior,
           holes = Vector.map revVec holes}) ps)
    | GeometryCollection gs => GeometryCollection (Vector.map reverseGeom gs)

  fun reverse (g : t) : t =
    {srid = #srid g, dim = #dim g, geom = reverseGeom (#geom g)}

  fun cmpReal (a : real, b : real) =
    case (Real.isNan a, Real.isNan b) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) =>
        if a < b then LESS
        else if a > b then GREATER
        else EQUAL

  fun cmpOptReal (NONE, NONE) = EQUAL
    | cmpOptReal (NONE, SOME _) = LESS
    | cmpOptReal (SOME _, NONE) = GREATER
    | cmpOptReal (SOME a, SOME b) = cmpReal (a, b)

  fun cmpCoordXY (a : coord, b : coord) =
    case cmpReal (#x a, #x b) of
      EQUAL => cmpReal (#y a, #y b)
    | ord => ord

  fun cmpCoord (a : coord, b : coord) =
    case cmpCoordXY (a, b) of
      EQUAL =>
        (case cmpOptReal (#z a, #z b) of
           EQUAL => cmpOptReal (#m a, #m b)
         | ord => ord)
    | ord => ord

  fun cmpVec cmp (v1, v2) =
    let
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      val m = Int.min (n1, n2)
      fun loop i =
        if i >= m then Int.compare (n1, n2)
        else
          case cmp (Vector.sub (v1, i), Vector.sub (v2, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun sortVec cmp v =
    Vector.fromList (ListSort.sort cmp (Vector.foldr (op ::) [] v))

  fun signedRingArea (ring : coord vector) : real =
    let
      val n = Vector.length ring
    in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then acc * 0.5
            else
              let
                val j = if i + 1 = n then 0 else i + 1
                val p = Vector.sub (ring, i)
                val q = Vector.sub (ring, j)
              in
                loop (i + 1, acc + (#x p * #y q - #x q * #y p))
              end
        in
          loop (0, 0.0)
        end
    end

  fun normalizeRing (ccw : bool) (ring : coord vector) : coord vector =
    let
      val n = Vector.length ring
    in
      if n < 3 then ring
      else
        let
          val isClosed = coordEqual (Vector.sub (ring, 0), Vector.sub (ring, n - 1))
          val openLen = if isClosed andalso n > 1 then n - 1 else n
          val openRing = Vector.tabulate (openLen, fn i => Vector.sub (ring, i))
          val area = signedRingArea openRing
          val oriented =
            if (ccw andalso area < 0.0) orelse (not ccw andalso area > 0.0) then
              revVec openRing
            else
              openRing
          fun minIdx (i, bestI) =
            if i >= openLen then bestI
            else if cmpCoord (Vector.sub (oriented, i), Vector.sub (oriented, bestI)) = LESS then
              minIdx (i + 1, i)
            else
              minIdx (i + 1, bestI)
          val startIdx = minIdx (1, 0)
        in
          Vector.tabulate (openLen + 1, fn i =>
            Vector.sub (oriented, (startIdx + i) mod openLen))
        end
    end

  fun normalizeLine (cs : coord vector) : coord vector =
    let
      val n = Vector.length cs
      fun shouldReverse i =
        let
          val j = n - 1 - i
        in
          if i >= j then false
          else
            case cmpCoord (Vector.sub (cs, i), Vector.sub (cs, j)) of
              LESS => false
            | GREATER => true
            | EQUAL => shouldReverse (i + 1)
        end
    in
      if n < 2 then cs
      else if shouldReverse 0 then revVec cs
      else cs
    end

  fun normalizePoly ({exterior, holes} : {exterior : coord vector, holes : coord vector vector}) =
    let
      val ext = normalizeRing true exterior
      val hs = Vector.map (normalizeRing false) holes
      val sortedHoles = sortVec (cmpVec cmpCoord) hs
    in
      {exterior = ext, holes = sortedHoles}
    end

  fun cmpPoly (a : {exterior : coord vector, holes : coord vector vector},
               b : {exterior : coord vector, holes : coord vector vector}) =
    case cmpVec cmpCoord (#exterior a, #exterior b) of
      EQUAL => cmpVec (cmpVec cmpCoord) (#holes a, #holes b)
    | ord => ord

  fun geomRank g =
    case g of
      Point _ => 0
    | LineString _ => 1
    | Polygon _ => 2
    | MultiPoint _ => 3
    | MultiLineString _ => 4
    | MultiPolygon _ => 5
    | GeometryCollection _ => 6

  fun cmpOpt cmp (NONE, NONE) = EQUAL
    | cmpOpt _ (NONE, SOME _) = LESS
    | cmpOpt _ (SOME _, NONE) = GREATER
    | cmpOpt cmp (SOME a, SOME b) = cmp (a, b)

  fun cmpGeom (g1, g2) =
    case Int.compare (geomRank g1, geomRank g2) of
      LESS => LESS
    | GREATER => GREATER
    | EQUAL =>
        (case (g1, g2) of
           (Point a, Point b) => cmpOpt cmpCoord (a, b)
         | (LineString a, LineString b) => cmpVec cmpCoord (a, b)
         | (Polygon a, Polygon b) => cmpOpt cmpPoly (a, b)
         | (MultiPoint a, MultiPoint b) => cmpVec cmpCoord (a, b)
         | (MultiLineString a, MultiLineString b) => cmpVec (cmpVec cmpCoord) (a, b)
         | (MultiPolygon a, MultiPolygon b) => cmpVec cmpPoly (a, b)
         | (GeometryCollection a, GeometryCollection b) => cmpVec cmpGeom (a, b)
         | _ => EQUAL)

  fun normalizeGeom g =
    case g of
      Point p => Point p
    | LineString cs => LineString (normalizeLine cs)
    | Polygon NONE => Polygon NONE
    | Polygon (SOME p) => Polygon (SOME (normalizePoly p))
    | MultiPoint cs => MultiPoint (sortVec cmpCoord cs)
    | MultiLineString ls =>
        MultiLineString (sortVec (cmpVec cmpCoord) (Vector.map normalizeLine ls))
    | MultiPolygon ps =>
        MultiPolygon (sortVec cmpPoly (Vector.map normalizePoly ps))
    | GeometryCollection gs =>
        GeometryCollection (sortVec cmpGeom (Vector.map normalizeGeom gs))

  fun normalize (g : t) : t =
    {srid = #srid g, dim = #dim g, geom = normalizeGeom (#geom g)}

  fun vecApprox eq (v1, v2) =
    Vector.length v1 = Vector.length v2 andalso
    let
      val n = Vector.length v1
      fun loop i = i >= n orelse (eq (Vector.sub (v1, i), Vector.sub (v2, i)) andalso loop (i + 1))
    in
      loop 0
    end

  fun optApprox eq (NONE, NONE) = true
    | optApprox eq (SOME a, SOME b) = eq (a, b)
    | optApprox _ _ = false

  fun polyApprox eps ({exterior = e1, holes = h1}, {exterior = e2, holes = h2}) =
    vecApprox (coordApproxEqual eps) (e1, e2)
    andalso vecApprox (vecApprox (coordApproxEqual eps)) (h1, h2)

  fun geomApprox eps (g1, g2) =
    case (g1, g2) of
      (Point a, Point b) => optApprox (coordApproxEqual eps) (a, b)
    | (LineString a, LineString b) => vecApprox (coordApproxEqual eps) (a, b)
    | (Polygon a, Polygon b) => optApprox (polyApprox eps) (a, b)
    | (MultiPoint a, MultiPoint b) => vecApprox (coordApproxEqual eps) (a, b)
    | (MultiLineString a, MultiLineString b) =>
        vecApprox (vecApprox (coordApproxEqual eps)) (a, b)
    | (MultiPolygon a, MultiPolygon b) => vecApprox (polyApprox eps) (a, b)
    | (GeometryCollection a, GeometryCollection b) =>
        vecApprox (geomApprox eps) (a, b)
    | _ => false

  fun equalsExact eps (a : t, b : t) =
    #srid a = #srid b andalso #dim a = #dim b
    andalso geomApprox eps (#geom a, #geom b)

  fun interpOpt (NONE, NONE, _ : real) = NONE
    | interpOpt (SOME (a : real), SOME (b : real), t : real) = SOME (a + (b - a) * t)
    | interpOpt (SOME a, NONE, _) = SOME a
    | interpOpt (NONE, SOME b, _) = SOME b

  fun interpZM (p0 : coord, p1 : coord, p2 : coord, t : real, t1 : real) =
    if t <= t1 then
      let val u = if t1 <= 1.0e~12 then 0.0 else t / t1
      in (interpOpt (#z p0, #z p1, u), interpOpt (#m p0, #m p1, u)) end
    else
      let val u = if 1.0 - t1 <= 1.0e~12 then 1.0 else (t - t1) / (1.0 - t1)
      in (interpOpt (#z p1, #z p2, u), interpOpt (#m p1, #m p2, u)) end

  fun wrap2Pi a =
    let
      val twoPi = 2.0 * Math.pi
      val r = Real.rem (a, twoPi)
    in
      if r < 0.0 then r + twoPi else r
    end

  fun arcSegmentCount (r, sweepAbs, segsPerQuad, tolOpt) =
    if not (Real.isFinite sweepAbs) orelse sweepAbs <= 0.0 then 2
    else
      let
        val spq = Int.max (1, Int.min (4096, segsPerQuad))
        val qf = sweepAbs / (Math.pi * 0.5) * Real.fromInt spq
        val nQuad = if qf >= 4096.0 then 4096 else Real.ceil qf
        val nTol =
          case tolOpt of
            NONE => 0
          | SOME tol =>
              if not (Real.isFinite tol) orelse tol <= 0.0
                 orelse not (Real.isFinite r) orelse r <= 0.0 then 0
              else if tol >= r then 2
              else
                let
                  val c = 1.0 - tol / r
                  val clamped = if c < ~1.0 then ~1.0 else if c > 1.0 then 1.0 else c
                  val maxAngle = 2.0 * Math.acos clamped
                in
                  if maxAngle <= 1.0e~9 orelse sweepAbs / maxAngle >= 4096.0 then 4096
                  else Real.ceil (sweepAbs / maxAngle)
                end
        val n = Int.max (2, Int.max (nQuad, nTol))
      in
        Int.min (4096, n)
      end

  fun linearizeArc {p0 : coord, p1 : coord, p2 : coord, segmentsPerQuadrant, tolerance} =
    let
      val _ =
        if isFiniteCoord p0 andalso isFiniteCoord p1 andalso isFiniteCoord p2 then ()
        else GisError.fail (GisError.InvalidGeometry, "non-finite coordinate in linearizeArc")
      val x0 = #x p0 val y0 = #y p0
      val x1 = #x p1 val y1 = #y p1
      val x2 = #x p2 val y2 = #y p2
      val dx02 = x2 - x0 val dy02 = y2 - y0
      val dx01 = x1 - x0 val dy01 = y1 - y0
      val len02 = Math.sqrt (dx02 * dx02 + dy02 * dy02)
      val len01 = Math.sqrt (dx01 * dx01 + dy01 * dy01)
    in
      if len02 <= 1.0e~12 andalso len01 > 1.0e~12 then
        (* Full circle: p0 = p2 and p1 is the antipodal point. *)
        let
          val cx = 0.5 * (x0 + x1)
          val cy = 0.5 * (y0 + y1)
          val r = 0.5 * len01
          val a0 = Math.atan2 (y0 - cy, x0 - cx)
          val n = arcSegmentCount (r, 2.0 * Math.pi, segmentsPerQuadrant, tolerance)
        in
          Vector.tabulate (n + 1, fn i =>
            if i = 0 then p0
            else if i = n then p2
            else
              let
                val t = Real.fromInt i / Real.fromInt n
                val ang = a0 + 2.0 * Math.pi * t
                val (z, m) = interpZM (p0, p1, p2, t, 0.5)
              in
                {x = cx + r * Math.cos ang, y = cy + r * Math.sin ang, z = z, m = m}
              end)
        end
      else
        let
          val ax = x1 - x0 val ay = y1 - y0
          val bx = x2 - x0 val by = y2 - y0
          val d = 2.0 * (ax * by - ay * bx)
        in
          if len01 <= 0.0 orelse len02 <= 0.0
             orelse Real.abs d <= 1.0e~12 * (len01 * len02) then
            if coordApproxEqual 1.0e~12 (p0, p1) orelse coordApproxEqual 1.0e~12 (p1, p2) then
              Vector.fromList [p0, p2]
            else
              Vector.fromList [p0, p1, p2]
          else
            let
              val a2 = ax * ax + ay * ay
              val b2 = bx * bx + by * by
              val ux = (by * a2 - ay * b2) / d
              val uy = (ax * b2 - bx * a2) / d
              val cx = x0 + ux
              val cy = y0 + uy
              val r = Math.sqrt (ux * ux + uy * uy)
              val a0 = Math.atan2 (y0 - cy, x0 - cx)
              val a1 = Math.atan2 (y1 - cy, x1 - cx)
              val a2 = Math.atan2 (y2 - cy, x2 - cx)
              val d1 = wrap2Pi (a1 - a0)
              val d2 = wrap2Pi (a2 - a0)
              val sweep = if d1 < d2 then d2 else d2 - 2.0 * Math.pi
            in
              if not (Real.isFinite r) orelse r <= 0.0 orelse Real.abs sweep <= 1.0e~12 then
                Vector.fromList [p0, p1, p2]
              else
                let
                  val t1 = Real.abs (if d1 < d2 then d1 else d1 - 2.0 * Math.pi) / Real.abs sweep
                  val n = arcSegmentCount (r, Real.abs sweep, segmentsPerQuadrant, tolerance)
                in
                  Vector.tabulate (n + 1, fn i =>
                    if i = 0 then p0
                    else if i = n then p2
                    else
                      let
                        val t = Real.fromInt i / Real.fromInt n
                        val ang = a0 + sweep * t
                        val (z, m) = interpZM (p0, p1, p2, t, t1)
                      in
                        {x = cx + r * Math.cos ang, y = cy + r * Math.sin ang, z = z, m = m}
                      end)
                end
            end
        end
    end

  fun linearizeCircle {center : coord, radius, segments} =
    let
      val _ =
        if isFiniteCoord center andalso Real.isFinite radius then ()
        else GisError.fail (GisError.InvalidGeometry, "non-finite parameter in linearizeCircle")
      val _ =
        if radius < 0.0 then
          GisError.failDetail (GisError.InvalidInput, "radius must be non-negative", Real.toString radius)
        else ()
      val n = Int.max (3, Int.min (4096, segments))
      val cx = #x center
      val cy = #y center
      val p0 = {x = cx + radius, y = cy, z = #z center, m = #m center}
    in
      Vector.tabulate (n + 1, fn i =>
        if i = 0 orelse i = n then p0
        else
          let
            val ang = 2.0 * Math.pi * Real.fromInt i / Real.fromInt n
          in
            {x = cx + radius * Math.cos ang,
             y = cy + radius * Math.sin ang,
             z = #z center,
             m = #m center}
          end)
    end
end
