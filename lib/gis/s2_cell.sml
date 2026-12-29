(* Bit-exact Google S2 64-bit Hilbert cell hierarchy and S2RegionCoverer
   for `lib/gis` (docs/plans/lib/gis.md, M8).

   Implements: S2_CELL *)
structure S2Cell :> S2_CELL =
struct
  structure E = GisError
  structure L = GisLimits
  structure S = GeoSphere
  structure PQ = PriorityQueue

  type t = Word64.word

  type coverer_options = {
    minLevel : int,
    maxLevel : int,
    levelMod : int,
    maxCells : int
  }

  val defaultCovererOptions : coverer_options = {
    minLevel = 0,
    maxLevel = 30,
    levelMod = 1,
    maxCells = 8
  }

  val maxLevel = 30
  val numFaces = 6
  val maxCoordInt : int = 1073741823          (* 2^30 - 1, 31-bit safe *)
  val maxCoordInf : IntInf.int = IntInf.<< (1, 0w30) (* 2^30 *)
  val maxCoordReal = 1073741824.0             (* 2^30 as real *)
  val pi = Math.pi
  val halfPi = 0.5 * pi
  val twoPi = 2.0 * pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi

  fun failCell msg = E.fail (E.InvalidGridCell, msg)

  (* ---- Hilbert curve orientation tables matching Google S2 ---- *)
  (* swap = 1, invert = 2 *)
  val posToOrient = Vector.fromList [1, 0, 0, 3]
  val posToIJTable = Vector.fromList [
    Vector.fromList [0, 1, 3, 2],
    Vector.fromList [0, 2, 3, 1],
    Vector.fromList [3, 2, 0, 1],
    Vector.fromList [3, 1, 0, 2]
  ]
  val ijToPosTable = Vector.fromList [
    Vector.fromList [0, 1, 3, 2],
    Vector.fromList [0, 3, 1, 2],
    Vector.fromList [2, 3, 1, 0],
    Vector.fromList [2, 1, 3, 0]
  ]

  (* ---- Bit helpers ---- *)

  fun lsbOf (w : Word64.word) : Word64.word =
    Word64.andb (w, Word64.~ w)

  fun trailingZeroCount (w : Word64.word) : int =
    if w = 0w0 then 64
    else
      let
        fun loop (v, k) =
          if Word64.andb (v, 0w1) = 0w1 then k
          else loop (Word64.>> (v, 0w1), k + 1)
      in
        loop (w, 0)
      end

  fun isValidId (w : Word64.word) : bool =
    let
      val f = Word64.toInt (Word64.>> (w, 0w61))
      val lsb = lsbOf w
    in
      f >= 0 andalso f < 6
      andalso lsb <> 0w0
      andalso Word64.andb (lsb, 0wx1555555555555555) <> 0w0
      andalso Word64.andb (w, Word64.<< (lsb, 0w1) - 0w1) = lsb
    end

  fun fromId w =
    if isValidId w then w
    else failCell ("invalid S2CellId: 0x" ^ Word64.fmt StringCvt.HEX w)

  fun id w = w
  fun isValid w = isValidId w

  fun face w = Word64.toInt (Word64.>> (w, 0w61))

  fun level w =
    let val tz = trailingZeroCount w
    in maxLevel - (tz div 2) end

  fun isLeaf w = Word64.andb (w, 0w1) = 0w1
  fun isFace w = Word64.andb (w, 0wx1FFFFFFFFFFFFFFF) = 0wx1000000000000000

  fun lsbForLevel lvl = Word64.<< (0w1, Word.fromInt (2 * (maxLevel - lvl)))

  fun sizeIJInf lvl : IntInf.int =
    IntInf.<< (1, Word.fromInt (maxLevel - lvl))

  fun sizeIJReal lvl : real =
    let
      fun pow2 0 acc = acc
        | pow2 k acc = pow2 (k - 1) (acc * 2.0)
    in
      pow2 (maxLevel - lvl) 1.0
    end

  fun checkLevel lvl =
    if lvl < 0 orelse lvl > maxLevel then
      failCell ("S2 level must be in 0..30, got " ^ Int.toString lvl)
    else ()

  fun toToken (w : Word64.word) : string =
    if w = 0w0 then "X"
    else
      let
        val raw = String.map Char.toLower (Word64.fmt StringCvt.HEX w)
        val pad = 16 - String.size raw
        fun zeros 0 acc = acc
          | zeros k acc = zeros (k - 1) (#"0" :: acc)
        val full = if pad > 0 then String.implode (zeros pad []) ^ raw else raw
        fun trimRight i =
          if i <= 1 then i
          else if String.sub (full, i - 1) = #"0" then trimRight (i - 1)
          else i
      in
        String.substring (full, 0, trimRight 16)
      end

  fun hexVal ch =
    if ch >= #"0" andalso ch <= #"9" then Char.ord ch - Char.ord #"0"
    else if ch >= #"a" andalso ch <= #"f" then Char.ord ch - Char.ord #"a" + 10
    else if ch >= #"A" andalso ch <= #"F" then Char.ord ch - Char.ord #"A" + 10
    else ~1

  fun fromToken (tok : string) : t =
    let
      val n = String.size tok
      val _ =
        if n < 1 orelse n > 16 then
          failCell ("invalid S2 token length: " ^ tok)
        else ()
      fun parse (i, acc : Word64.word) =
        if i >= 16 then acc
        else
          let
            val d =
              if i < n then
                let val v = hexVal (String.sub (tok, i))
                in if v < 0 then failCell ("invalid hex character in S2 token: " ^ tok) else v end
              else 0
          in
            parse (i + 1, Word64.orb (Word64.<< (acc, 0w4), Word64.fromInt d))
          end
      val w = parse (0, 0w0)
    in
      fromId w
    end

  (* ---- Cube Face / UV / ST / IJ projections ---- *)

  fun stToUV s =
    if s >= 0.5 then (1.0 / 3.0) * (4.0 * s * s - 1.0)
    else (1.0 / 3.0) * (1.0 - 4.0 * (1.0 - s) * (1.0 - s))

  fun uvToST u =
    if u >= 0.0 then 0.5 * Math.sqrt (1.0 + 3.0 * u)
    else 1.0 - 0.5 * Math.sqrt (1.0 - 3.0 * u)

  fun stToIJ s =
    if s <= 0.0 then 0
    else if s >= 1.0 then maxCoordInt
    else Int.max (0, Int.min (maxCoordInt, Real.floor (maxCoordReal * s)))

  fun faceUVToXYZ (f : int, u : real, v : real) : {x : real, y : real, z : real} =
    case f of
      0 => {x = 1.0, y = u, z = v}
    | 1 => {x = ~u, y = 1.0, z = v}
    | 2 => {x = ~u, y = ~v, z = 1.0}
    | 3 => {x = ~1.0, y = ~v, z = ~u}
    | 4 => {x = v, y = ~1.0, z = ~u}
    | _ => {x = v, y = u, z = ~1.0}

  fun validFaceXYZToUV (f : int, {x, y, z} : {x : real, y : real, z : real}) : real * real =
    case f of
      0 => (y / x, z / x)
    | 1 => (~x / y, z / y)
    | 2 => (~x / z, ~y / z)
    | 3 => (z / x, y / x)
    | 4 => (z / y, ~x / y)
    | _ => (~y / z, ~x / z)

  fun xyzToFace ({x, y, z} : {x : real, y : real, z : real}) : int =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val az = Real.abs z
    in
      if ax >= ay andalso ax >= az then
        (if x < 0.0 then 3 else 0)
      else if ay >= az then
        (if y < 0.0 then 4 else 1)
      else
        (if z < 0.0 then 5 else 2)
    end

  fun xyzToFaceUV p =
    let
      val f = xyzToFace p
      val (u, v) = validFaceXYZToUV (f, p)
    in
      (f, u, v)
    end

  fun fromFaceIJ (f : int, i : int, j : int) : t =
    let
      val _ =
        if f < 0 orelse f >= numFaces then
          failCell ("S2 face must be in 0..5, got " ^ Int.toString f)
        else if i < 0 orelse i > maxCoordInt orelse j < 0 orelse j > maxCoordInt then
          failCell "S2 (i, j) coordinates out of [0, 2^30 - 1]"
        else ()
      fun loop (k, bits, acc : Word64.word) =
        if k < 0 then
          Word64.orb (Word64.<< (Word64.fromInt f, 0w61),
            Word64.orb (Word64.<< (acc, 0w1), 0w1))
        else
          let
            val mask = Word.fromInt k
            val ib = Word.toInt (Word.andb (Word.>> (Word.fromInt i, mask), 0w1))
            val jb = Word.toInt (Word.andb (Word.>> (Word.fromInt j, mask), 0w1))
            val ij = ib * 2 + jb
            val pos = Vector.sub (Vector.sub (ijToPosTable, bits), ij)
            val bits' = Word.toInt (Word.xorb (Word.fromInt bits, Word.fromInt (Vector.sub (posToOrient, pos))))
            val acc' = Word64.orb (Word64.<< (acc, 0w2), Word64.fromInt pos)
          in
            loop (k - 1, bits', acc')
          end
    in
      loop (29, f mod 2, 0w0)
    end

  fun toFaceIJ (cell : t) : {face : int, i : int, j : int, orientation : int} =
    let
      val f = face cell
      val lvl = level cell
      val lsb = lsbOf cell
      (* Clear sentinel and lower bits to recover exact low corner of level-lvl cell *)
      val hiMask = Word64.notb (Word64.<< (lsb, 0w1) - 0w1)
      val n = Word64.andb (Word64.>> (Word64.andb (cell, hiMask), 0w1), 0wx0FFFFFFFFFFFFFFF)
      fun loop (k, bits, iAcc, jAcc) =
        if k < 0 then
          if lvl = 0 then
            {face = f, i = 0, j = 0, orientation = bits}
          else
            let
              val sz = sizeIJInf lvl
              val iLow = IntInf.toInt (IntInf.* (IntInf.div (IntInf.fromInt iAcc, sz), sz))
              val jLow = IntInf.toInt (IntInf.* (IntInf.div (IntInf.fromInt jAcc, sz), sz))
            in
              {face = f, i = iLow, j = jLow, orientation = bits}
            end
        else
          let
            val shift = Word.fromInt (2 * k)
            val pos = Word64.toInt (Word64.andb (Word64.>> (n, shift), 0w3))
            val ij = Vector.sub (Vector.sub (posToIJTable, bits), pos)
            val ib = ij div 2
            val jb = ij mod 2
            val bitVal = Word.toInt (Word.<< (0w1, Word.fromInt k))
            val iAcc' = if ib = 1 then iAcc + bitVal else iAcc
            val jAcc' = if jb = 1 then jAcc + bitVal else jAcc
            val bits' = Word.toInt (Word.xorb (Word.fromInt bits, Word.fromInt (Vector.sub (posToOrient, pos))))
          in
            loop (k - 1, bits', iAcc', jAcc')
          end
    in
      loop (29, f mod 2, 0, 0)
    end

  fun fromPoint (p : S.s2_point) : t =
    let
      val _ =
        if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)
           andalso (#x p * #x p + #y p * #y p + #z p * #z p > 0.0)
        then ()
        else failCell "invalid point in S2Cell.fromPoint"
      val (f, u, v) = xyzToFaceUV p
      val i = stToIJ (uvToST u)
      val j = stToIJ (uvToST v)
    in
      fromFaceIJ (f, i, j)
    end

  fun fromLonLatDeg (lonDeg, latDeg) =
    if not (Real.isFinite lonDeg) orelse not (Real.isFinite latDeg)
       orelse latDeg < ~90.0 orelse latDeg > 90.0
    then failCell "invalid coordinates in S2Cell.fromLonLatDeg"
    else fromPoint (S.fromLonLatDeg (lonDeg, latDeg))

  fun cellCenterUV (cell : t) : int * real * real =
    let
      val lvl = level cell
      val {face = f, i, j, ...} = toFaceIJ cell
      val szR = sizeIJReal lvl
      val si = Real.fromInt i + 0.5 * szR
      val sj = Real.fromInt j + 0.5 * szR
      val s = si / maxCoordReal
      val t = sj / maxCoordReal
    in
      (f, stToUV s, stToUV t)
    end

  fun toPoint cell =
    let val (f, u, v) = cellCenterUV cell
    in S.normalize (faceUVToXYZ (f, u, v)) end

  fun toLonLatDeg cell = S.toLonLatDeg (toPoint cell)

  (* ---- Hierarchy & Hilbert traversal ---- *)

  fun parentAt (lvl, cell) =
    let
      val _ = checkLevel lvl
      val cur = level cell
    in
      if lvl > cur then
        failCell ("target level " ^ Int.toString lvl ^ " > cell level " ^ Int.toString cur)
      else if lvl = cur then cell
      else
        let
          val newLsb = lsbForLevel lvl
        in
          Word64.orb (Word64.andb (cell, Word64.notb (Word64.<< (newLsb, 0w1) - 0w1)), newLsb)
        end
    end

  fun parent cell =
    let val lvl = level cell
    in
      if lvl = 0 then failCell "level-0 face S2Cell has no parent"
      else parentAt (lvl - 1, cell)
    end

  fun children cell =
    let val lvl = level cell
    in
      if lvl >= maxLevel then failCell "leaf S2Cell has no children"
      else
        let
          val lsb = lsbOf cell
          val childLsb = Word64.>> (lsb, 0w2)
          val base = cell - lsb
          val step = Word64.<< (childLsb, 0w1)
        in
          Vector.tabulate (4, fn k => base + Word64.fromInt k * step + childLsb)
        end
    end

  fun childBeginAt (lvl, cell) =
    let
      val _ = checkLevel lvl
      val cur = level cell
    in
      if lvl < cur then
        failCell "childBeginAt level < cell level"
      else
        cell - lsbOf cell + lsbForLevel lvl
    end

  fun childBegin cell = childBeginAt (maxLevel, cell)

  fun childEndAt (lvl, cell) =
    let
      val _ = checkLevel lvl
      val cur = level cell
    in
      if lvl < cur then
        failCell "childEndAt level < cell level"
      else
        cell + lsbOf cell + lsbForLevel lvl
    end

  fun childEnd cell = childEndAt (maxLevel, cell)

  val kEndFace : Word64.word = 0wxC000000000000000

  fun next cell =
    let
      val lsb = lsbOf cell
      val cand = cell + Word64.<< (lsb, 0w1)
    in
      if cand >= kEndFace then lsb else cand
    end

  fun prev cell =
    let
      val lsb = lsbOf cell
      val step = Word64.<< (lsb, 0w1)
    in
      if cell < step then kEndFace - lsb
      else cell - step
    end

  fun contains (a, b) =
    let
      val la = lsbOf a
      val lb = lsbOf b
    in
      la >= lb andalso b >= (a - la + 0w1) andalso b <= (a + la - 0w1)
    end

  fun intersects (a, b) = contains (a, b) orelse contains (b, a)

  (* ---- Neighbors via exact cube boundary wrapping ---- *)

  fun cellFromWrappedUV (f : int, u : real, v : real, lvl : int) : t =
    let
      val p = faceUVToXYZ (f, u, v)
      val (f', u', v') = xyzToFaceUV p
      val i' = stToIJ (uvToST (if u' < ~1.0 then ~1.0 else if u' > 1.0 then 1.0 else u'))
      val j' = stToIJ (uvToST (if v' < ~1.0 then ~1.0 else if v' > 1.0 then 1.0 else v'))
    in
      parentAt (lvl, fromFaceIJ (f', i', j'))
    end

  fun neighborAtIJ (f : int, i : int, j : int, lvl : int, di : int, dj : int) : t option =
    let
      val sz = sizeIJInf lvl
      val ni = IntInf.+ (IntInf.fromInt i, IntInf.* (IntInf.fromInt di, sz))
      val nj = IntInf.+ (IntInf.fromInt j, IntInf.* (IntInf.fromInt dj, sz))
    in
      if ni >= 0 andalso ni < maxCoordInf andalso nj >= 0 andalso nj < maxCoordInf then
        SOME (parentAt (lvl, fromFaceIJ (f, IntInf.toInt ni, IntInf.toInt nj)))
      else if (ni < 0 orelse ni >= maxCoordInf) andalso (nj < 0 orelse nj >= maxCoordInf) then
        (* Cube corner diagonal does not exist across 3 faces *)
        NONE
      else
        let
          val eps = 1.0e~10
          val szR = sizeIJReal lvl
          val sc = (Real.fromInt i + 0.5 * szR) / maxCoordReal
          val tc = (Real.fromInt j + 0.5 * szR) / maxCoordReal
          val u =
            if ni < 0 then ~1.0 - eps
            else if ni >= maxCoordInf then 1.0 + eps
            else stToUV sc
          val v =
            if nj < 0 then ~1.0 - eps
            else if nj >= maxCoordInf then 1.0 + eps
            else stToUV tc
        in
          SOME (cellFromWrappedUV (f, u, v, lvl))
        end
    end

  fun edgeNeighbors cell =
    let
      val lvl = level cell
      val {face = f, i, j, ...} = toFaceIJ cell
      val n0 = Option.valOf (neighborAtIJ (f, i, j, lvl, ~1, 0))
      val n1 = Option.valOf (neighborAtIJ (f, i, j, lvl, 1, 0))
      val n2 = Option.valOf (neighborAtIJ (f, i, j, lvl, 0, ~1))
      val n3 = Option.valOf (neighborAtIJ (f, i, j, lvl, 0, 1))
    in
      Vector.fromList [n0, n1, n2, n3]
    end

  fun sortIds (xs : t list) : t list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            if x <= y then merge (xs', y :: ys', x :: acc)
            else merge (x :: xs', ys', y :: acc)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r, []) end
    in
      sort xs
    end

  fun dedupCells (xs : t list) : t list =
    let
      fun go ([], acc) = List.rev acc
        | go (y :: ys, []) = go (ys, [y])
        | go (y :: ys, acc as (prev :: _)) =
            if y = prev then go (ys, acc) else go (ys, y :: acc)
    in
      go (sortIds xs, [])
    end

  fun allNeighbors (nbrLvl, cell) =
    let
      val _ = checkLevel nbrLvl
      val cur = level cell
      val _ =
        if nbrLvl < cur then
          failCell "allNeighbors level < cell level"
        else ()
      val sz = sizeIJInf cur
      val nsz = sizeIJInf nbrLvl
      val steps = IntInf.div (sz, nsz)
      val est = IntInf.+ (IntInf.* (4, steps), 4)
      val cap = IntInf.fromInt (#maxGridCells L.defaults)
      val _ =
        if IntInf.> (est, cap) then
          E.failDetail (E.LimitExceeded, "maxGridCells limit exceeded in S2Cell.allNeighbors",
            IntInf.toString est ^ " > " ^ Int.toString (#maxGridCells L.defaults))
        else ()
      val {face = f, i, j, ...} = toFaceIJ cell
      val iInf = IntInf.fromInt i
      val jInf = IntInf.fromInt j
      val nszR = sizeIJReal nbrLvl
      val eps = 1.0e~10
      fun wrapSub (ii : IntInf.int, jj : IntInf.int) =
        if ii >= 0 andalso ii < maxCoordInf andalso jj >= 0 andalso jj < maxCoordInf then
          SOME (parentAt (nbrLvl, fromFaceIJ (f, IntInf.toInt ii, IntInf.toInt jj)))
        else if (ii < 0 orelse ii >= maxCoordInf) andalso (jj < 0 orelse jj >= maxCoordInf) then
          NONE
        else
          let
            val maxValid = IntInf.- (maxCoordInf, nsz)
            val ci = IntInf.toInt (IntInf.max (0, IntInf.min (maxValid, ii)))
            val cj = IntInf.toInt (IntInf.max (0, IntInf.min (maxValid, jj)))
            val sMid = (Real.fromInt ci + 0.5 * nszR) / maxCoordReal
            val tMid = (Real.fromInt cj + 0.5 * nszR) / maxCoordReal
            val u = if ii < 0 then ~1.0 - eps else if ii >= maxCoordInf then 1.0 + eps else stToUV sMid
            val v = if jj < 0 then ~1.0 - eps else if jj >= maxCoordInf then 1.0 + eps else stToUV tMid
          in
            SOME (cellFromWrappedUV (f, u, v, nbrLvl))
          end
      fun addOpt (NONE, acc) = acc
        | addOpt (SOME c, acc) = c :: acc
      fun walkEdges (k : IntInf.int, acc) =
        if k >= steps then acc
        else
          let
            val off = IntInf.* (k, nsz)
            val a1 = addOpt (wrapSub (IntInf.+ (iInf, off), IntInf.- (jInf, nsz)), acc)
            val a2 = addOpt (wrapSub (IntInf.+ (iInf, off), IntInf.+ (jInf, sz)), a1)
            val a3 = addOpt (wrapSub (IntInf.- (iInf, nsz), IntInf.+ (jInf, off)), a2)
            val a4 = addOpt (wrapSub (IntInf.+ (iInf, sz), IntInf.+ (jInf, off)), a3)
          in
            walkEdges (IntInf.+ (k, 1), a4)
          end
      val acc0 = walkEdges (0, [])
      val acc1 = addOpt (wrapSub (IntInf.- (iInf, nsz), IntInf.- (jInf, nsz)), acc0)
      val acc2 = addOpt (wrapSub (IntInf.+ (iInf, sz), IntInf.- (jInf, nsz)), acc1)
      val acc3 = addOpt (wrapSub (IntInf.+ (iInf, sz), IntInf.+ (jInf, sz)), acc2)
      val acc4 = addOpt (wrapSub (IntInf.- (iInf, nsz), IntInf.+ (jInf, sz)), acc3)
    in
      Vector.fromList (dedupCells acc4)
    end

  (* ---- Cell geometry, area, and bounds ---- *)

  fun cellVertices cell =
    let
      val lvl = level cell
      val {face = f, i, j, ...} = toFaceIJ cell
      val szR = sizeIJReal lvl
      val s0 = Real.fromInt i / maxCoordReal
      val s1 = (Real.fromInt i + szR) / maxCoordReal
      val t0 = Real.fromInt j / maxCoordReal
      val t1 = (Real.fromInt j + szR) / maxCoordReal
      val u0 = stToUV s0
      val u1 = stToUV s1
      val v0 = stToUV t0
      val v1 = stToUV t1
    in
      Vector.fromList [
        S.normalize (faceUVToXYZ (f, u0, v0)),
        S.normalize (faceUVToXYZ (f, u1, v0)),
        S.normalize (faceUVToXYZ (f, u1, v1)),
        S.normalize (faceUVToXYZ (f, u0, v1))
      ]
    end

  fun cellPolygon cell =
    let val lp = S.loopFromPoints (cellVertices cell)
    in S.fromLoops (Vector.fromList [lp]) end

  (* L'Huilier spherical triangle area for numerical stability at level 30. *)
  fun triArea (a : S.s2_point, b : S.s2_point, c : S.s2_point) : real =
    let
      val ab = S.angleRad (a, b)
      val bc = S.angleRad (b, c)
      val ca = S.angleRad (c, a)
      val s = 0.5 * (ab + bc + ca)
      val prod =
        Math.tan (0.5 * s)
        * Math.tan (Real.max (0.0, 0.5 * (s - ab)))
        * Math.tan (Real.max (0.0, 0.5 * (s - bc)))
        * Math.tan (Real.max (0.0, 0.5 * (s - ca)))
    in
      if prod <= 0.0 then 0.0
      else 4.0 * Math.atan (Math.sqrt prod)
    end

  fun exactAreaSteradians cell =
    let
      val vs = cellVertices cell
      val v0 = Vector.sub (vs, 0)
      val v1 = Vector.sub (vs, 1)
      val v2 = Vector.sub (vs, 2)
      val v3 = Vector.sub (vs, 3)
    in
      triArea (v0, v1, v2) + triArea (v0, v2, v3)
    end

  fun cellBound cell =
    S.loopGetRectBound (S.loopFromPoints (cellVertices cell))

  fun cellCapBound cell =
    S.rectGetCapBound (cellBound cell)

  (* ---- S2RegionCoverer ---- *)

  datatype region =
      RegCap of S.s2_cap
    | RegRect of S.s2_lat_lng_rect
    | RegPoly of S.s2_polygon * S.s2_lat_lng_rect

  fun capContainsCell (cap : S.s2_cap, cell : t) : bool =
    if S.capIsFull cap then true
    else if S.capIsEmpty cap then false
    else
      let
        val h = S.capHeight cap
      in
        if h > 1.0 then
          (* Concave cap: contains cell iff complement cap does not intersect cell *)
          let
            val ax = S.capAxis cap
            val comp = S.capFromAxisHeight ({x = ~ (#x ax), y = ~ (#y ax), z = ~ (#z ax)}, 2.0 - h)
          in
            not (capMayIntersectCell (comp, cell))
          end
        else
          (* Convex cap: contains cell iff all 4 vertices and center lie inside cap *)
          let
            val vs = cellVertices cell
          in
            S.capContains (cap, toPoint cell)
            andalso Vector.all (fn v => S.capContains (cap, v)) vs
          end
      end

  and capMayIntersectCell (cap : S.s2_cap, cell : t) : bool =
    if S.capIsEmpty cap then false
    else if S.capIsFull cap then true
    else
      let
        val rad = S.capRadiusRad cap
        val ax = S.capAxis cap
        val vs = cellVertices cell
        val v0 = Vector.sub (vs, 0)
        val v1 = Vector.sub (vs, 1)
        val v2 = Vector.sub (vs, 2)
        val v3 = Vector.sub (vs, 3)
        val edgeHit =
          S.pointToEdgeDistanceRad (ax, (v0, v1)) <= rad + 1.0e~13
          orelse S.pointToEdgeDistanceRad (ax, (v1, v2)) <= rad + 1.0e~13
          orelse S.pointToEdgeDistanceRad (ax, (v2, v3)) <= rad + 1.0e~13
          orelse S.pointToEdgeDistanceRad (ax, (v3, v0)) <= rad + 1.0e~13
      in
        edgeHit orelse S.loopContainsPoint (S.loopFromPoints vs, ax)
      end

  fun edgeIntersectsLatLngRect (loLat : real, hiLat : real, loLon : real, hiLon : real,
                                isFullLon : bool, a : S.s2_point, b : S.s2_point) : bool =
    let
      val twoPi = 2.0 * Math.pi
      val halfPi = 0.5 * Math.pi
      fun dot3 (u : S.s2_point, v : S.s2_point) = #x u * #x v + #y u * #y v + #z u * #z v
      fun cross3 (u : S.s2_point, v : S.s2_point) : S.s2_point = {
        x = #y u * #z v - #z u * #y v,
        y = #z u * #x v - #x u * #z v,
        z = #x u * #y v - #y u * #x v
      }
      fun norm3 (u : S.s2_point) = Math.sqrt (dot3 (u, u))
      fun lonIn (lon : real) : bool =
        if isFullLon then true
        else if loLon <= hiLon then
          (lon >= loLon - 1.0e~11 andalso lon <= hiLon + 1.0e~11)
          orelse (lon + twoPi >= loLon - 1.0e~11 andalso lon + twoPi <= hiLon + 1.0e~11)
          orelse (lon - twoPi >= loLon - 1.0e~11 andalso lon - twoPi <= hiLon + 1.0e~11)
        else
          lon >= loLon - 1.0e~11 orelse lon <= hiLon + 1.0e~11
      fun ptInRect (p : S.s2_point) : bool =
        let
          val zc = Real.max (~1.0, Real.min (1.0, #z p))
          val lat = Math.asin zc
        in
          if lat < loLat - 1.0e~11 orelse lat > hiLat + 1.0e~11 then false
          else if Real.abs lat >= halfPi - 1.0e~11 then true
          else lonIn (Math.atan2 (#y p, #x p))
        end
    in
      if ptInRect a orelse ptInRect b then true
      else
        let
          val ab = dot3 (a, b)
          val nRaw = cross3 (a, b)
          val nLen = norm3 nRaw
        in
          if nLen <= 1.0e~15 then false
          else
            let
              val n : S.s2_point = {x = #x nRaw / nLen, y = #y nRaw / nLen, z = #z nRaw / nLen}
              val theta = Math.atan2 (nLen, ab)
              val u = cross3 (n, a)
              val bn = cross3 (b, n)
              fun onArc (p : S.s2_point) : bool =
                dot3 (p, u) >= ~1.0e~11 andalso dot3 (p, bn) >= ~1.0e~11
              fun wrap2Pi x =
                let val r = Real.rem (x, twoPi)
                in if r < 0.0 then r + twoPi else r end
              val rZ = Math.sqrt (#z a * #z a + #z u * #z u)
              fun checkParallel (phi : real) : bool =
                if rZ <= 1.0e~15 then false
                else
                  let
                    val s = Math.sin phi
                  in
                    if Real.abs s > rZ + 1.0e~12 then false
                    else
                      let
                        val alpha = Math.atan2 (#z u, #z a)
                        val delta = Math.acos (Real.max (~1.0, Real.min (1.0, s / rZ)))
                        fun testT rawT =
                          let val t = wrap2Pi rawT
                          in
                            if t <= theta + 1.0e~11 orelse t >= twoPi - 1.0e~11 then
                              let
                                val tt = Real.max (0.0, Real.min (theta, if t >= twoPi - 1.0e~11 then 0.0 else t))
                                val ct = Math.cos tt
                                val st = Math.sin tt
                                val p : S.s2_point = {
                                  x = #x a * ct + #x u * st,
                                  y = #y a * ct + #y u * st,
                                  z = #z a * ct + #z u * st
                                }
                              in
                                ptInRect p
                              end
                            else false
                          end
                      in
                        testT (alpha + delta) orelse testT (alpha - delta)
                      end
                  end
              fun checkMeridian (lam : real) : bool =
                let
                  val m : S.s2_point = {x = ~(Math.sin lam), y = Math.cos lam, z = 0.0}
                  val qRaw = cross3 (n, m)
                  val qLen = norm3 qRaw
                in
                  if qLen <= 1.0e~15 then
                    onArc (S.fromLonLatRad (lam, loLat)) orelse onArc (S.fromLonLatRad (lam, hiLat))
                  else
                    let
                      val q : S.s2_point = {x = #x qRaw / qLen, y = #y qRaw / qLen, z = #z qRaw / qLen}
                      val nq : S.s2_point = {x = ~(#x q), y = ~(#y q), z = ~(#z q)}
                    in
                      (onArc q andalso ptInRect q) orelse (onArc nq andalso ptInRect nq)
                    end
                end
            in
              checkParallel loLat orelse checkParallel hiLat
              orelse (not isFullLon andalso (checkMeridian loLon orelse checkMeridian hiLon))
            end
        end
    end

  fun rectMayIntersectCell (rect : S.s2_lat_lng_rect, cell : t) : bool =
    if S.rectIsEmpty rect then false
    else if S.rectIsFull rect then true
    else
      let
        val cb = cellBound cell
      in
        if not (S.rectIntersects (rect, cb)) then false
        else if S.rectContains (rect, toPoint cell) then true
        else
          let
            val vs = cellVertices cell
          in
            if Vector.exists (fn v => S.rectContains (rect, v)) vs then true
            else
              let
                val degToRad = Math.pi / 180.0
                val halfPi = 0.5 * Math.pi
                val b = S.rectBoundsDeg rect
                val loLat = #loLat b * degToRad
                val hiLat = #hiLat b * degToRad
                val loLon = #loLon b * degToRad
                val hiLon = #hiLon b * degToRad
                val isFullLon = S.rectIsFull rect orelse (#hiLon b - #loLon b >= 360.0 - 1.0e~9)
                val lp = S.loopFromPoints vs
                val c0 = S.fromLonLatRad (loLon, loLat)
                val c1 = S.fromLonLatRad (hiLon, loLat)
                val c2 = S.fromLonLatRad (hiLon, hiLat)
                val c3 = S.fromLonLatRad (loLon, hiLat)
                val midPt = S.rectCenter rect
                val hasNorth = hiLat >= halfPi - 1.0e~11
                val hasSouth = loLat <= ~halfPi + 1.0e~11
                val v0 = Vector.sub (vs, 0)
                val v1 = Vector.sub (vs, 1)
                val v2 = Vector.sub (vs, 2)
                val v3 = Vector.sub (vs, 3)
                val cEdges = [(v0, v1), (v1, v2), (v2, v3), (v3, v0)]
              in
                S.loopContainsPoint (lp, c0)
                orelse S.loopContainsPoint (lp, c1)
                orelse S.loopContainsPoint (lp, c2)
                orelse S.loopContainsPoint (lp, c3)
                orelse S.loopContainsPoint (lp, midPt)
                orelse (hasNorth andalso S.loopContainsPoint (lp, {x = 0.0, y = 0.0, z = 1.0}))
                orelse (hasSouth andalso S.loopContainsPoint (lp, {x = 0.0, y = 0.0, z = ~1.0}))
                orelse List.exists (fn (e0, e1) =>
                  edgeIntersectsLatLngRect (loLat, hiLat, loLon, hiLon, isFullLon, e0, e1)) cEdges
              end
          end
      end

  fun rectContainsCell (rect : S.s2_lat_lng_rect, cell : t) : bool =
    if S.rectIsFull rect then true
    else if S.rectIsEmpty rect then false
    else S.rectContainsRect (rect, cellBound cell)

  fun polyMayIntersectCell (poly : S.s2_polygon, polyRect : S.s2_lat_lng_rect, cell : t) : bool =
    if S.polygonIsEmpty poly then false
    else if S.polygonIsFull poly then true
    else if not (S.rectIntersects (polyRect, cellBound cell)) then false
    else S.intersects (poly, cellPolygon cell)

  fun polyContainsCell (poly : S.s2_polygon, polyRect : S.s2_lat_lng_rect, cell : t) : bool =
    if S.polygonIsFull poly then true
    else if S.polygonIsEmpty poly then false
    else if not (S.rectContainsRect (polyRect, cellBound cell)) then false
    else
      let
        val vs = cellVertices cell
      in
        if not (S.containsPoint (poly, toPoint cell))
           orelse not (Vector.all (fn v => S.containsPoint (poly, v)) vs)
        then false
        else
          let
            val cellPoly = cellPolygon cell
            val ls = S.loops poly
            val v0 = Vector.sub (vs, 0)
            val v1 = Vector.sub (vs, 1)
            val v2 = Vector.sub (vs, 2)
            val v3 = Vector.sub (vs, 3)
            val cEdges = [(v0, v1), (v1, v2), (v2, v3), (v3, v0)]
            fun loopHits i =
              if i >= Vector.length ls then false
              else
                let
                  val pvs = S.loopVertices (Vector.sub (ls, i))
                  val pn = Vector.length pvs
                  fun checkEdges j =
                    if j >= pn then false
                    else
                      let
                        val a = Vector.sub (pvs, j)
                        val b = Vector.sub (pvs, (j + 1) mod pn)
                      in
                        if S.containsPoint (cellPoly, a) then true
                        else if List.exists (fn (c0, c1) => S.edgeCross (a, b, c0, c1)) cEdges then true
                        else checkEdges (j + 1)
                      end
                in
                  checkEdges 0 orelse loopHits (i + 1)
                end
          in
            not (loopHits 0)
          end
      end

  fun regMayIntersect (reg, cell) =
    case reg of
      RegCap c => capMayIntersectCell (c, cell)
    | RegRect r => rectMayIntersectCell (r, cell)
    | RegPoly (p, r) => polyMayIntersectCell (p, r, cell)

  fun regContains (reg, cell) =
    case reg of
      RegCap c => capContainsCell (c, cell)
    | RegRect r => rectContainsCell (r, cell)
    | RegPoly (p, r) => polyContainsCell (p, r, cell)

  fun validateCovererOpts (lim : L.limits) (opts : coverer_options) =
    let
      val _ = L.validate lim
      val _ = checkLevel (#minLevel opts)
      val _ = checkLevel (#maxLevel opts)
      val _ =
        if #minLevel opts > #maxLevel opts then
          failCell "coverer minLevel > maxLevel"
        else if #levelMod opts < 1 orelse #levelMod opts > 3 then
          failCell "coverer levelMod must be in 1..3"
        else if #maxCells opts < 1 then
          failCell "coverer maxCells must be >= 1"
        else if #maxCells opts > #maxGridCells lim then
          E.failDetail (E.LimitExceeded, "maxGridCells limit exceeded in S2RegionCoverer",
            Int.toString (#maxCells opts) ^ " > " ^ Int.toString (#maxGridCells lim))
        else ()
    in
      ()
    end

  fun snapMaxLevel (opts : coverer_options) =
    let
      val span = (#maxLevel opts - #minLevel opts) div #levelMod opts
    in
      #minLevel opts + span * #levelMod opts
    end

  fun expandAtStep (cell : t, targetLvl : int) : t list =
    let
      val cur = level cell
      fun go (lvl, cells) =
        if lvl >= targetLvl then cells
        else
          let
            val nextCells = List.concat (List.map (fn c =>
              let val ch = children c
              in [Vector.sub (ch, 0), Vector.sub (ch, 1), Vector.sub (ch, 2), Vector.sub (ch, 3)] end) cells)
          in
            go (lvl + 1, nextCells)
          end
    in
      go (cur, [cell])
    end

  fun normalizeCovering (minLvl : int, levelMod : int, xs : t list) : t list =
    let
      fun mergePass (cells : t list) : t list * bool =
        let
          fun loop ([], acc, changed) = (List.rev acc, changed)
            | loop (a :: b :: c :: d :: rest, acc, changed) =
                let
                  val la = level a
                in
                  if la - levelMod >= minLvl andalso level b = la andalso level c = la andalso level d = la then
                    let
                      val pa = parentAt (la - 1, a)
                    in
                      if levelMod = 1 andalso parentAt (la - 1, b) = pa
                         andalso parentAt (la - 1, c) = pa andalso parentAt (la - 1, d) = pa then
                        loop (rest, pa :: acc, true)
                      else
                        loop (b :: c :: d :: rest, a :: acc, changed)
                    end
                  else
                    loop (b :: c :: d :: rest, a :: acc, changed)
                end
            | loop (x :: rest, acc, changed) = loop (rest, x :: acc, changed)
        in
          loop (sortIds cells, [], false)
        end
      fun repeat cells =
        let val (cells', changed) = mergePass cells
        in if changed then repeat cells' else cells' end
    in
      repeat xs
    end

  fun coverRegionWith (lim : L.limits) (opts : coverer_options) (reg : region) : t vector =
    let
      val _ = validateCovererOpts lim opts
      val emptyRegion =
        case reg of
          RegCap c => S.capIsEmpty c
        | RegRect r => S.rectIsEmpty r
        | RegPoly (p, _) => S.polygonIsEmpty p
    in
      if emptyRegion then Vector.fromList []
      else
        let
          val minLvl = #minLevel opts
          val effMaxLvl = snapMaxLevel opts
          val lmod = #levelMod opts
          val maxCells = #maxCells opts
          val hardCap = #maxGridCells lim
          (* Max-heap priority: coarser cells first (smaller level -> higher priority, i.e., negative priority = level) *)
          val pq : (int * t * bool) PQ.t = PQ.new (fn ((p1, c1, _), (p2, c2, _)) =>
            case Int.compare (p1, p2) of
              EQUAL => Word64.compare (c1, c2)
            | ord => ord)
          val faceCells = List.tabulate (6, fn f => fromId (Word64.orb (Word64.<< (Word64.fromInt f, 0w61), 0wx1000000000000000)))
          fun seedAtMinLevel () =
            let
              fun filterExpand (c, (cnt, acc)) =
                if not (regMayIntersect (reg, c)) then (cnt, acc)
                else if level c >= minLvl then
                  let val cnt' = cnt + 1
                  in
                    if cnt' > hardCap then
                      E.failDetail (E.LimitExceeded, "maxGridCells limit exceeded in S2RegionCoverer",
                        Int.toString cnt' ^ " > " ^ Int.toString hardCap)
                    else (cnt', c :: acc)
                  end
                else
                  let
                    val ch = children c
                    val st1 = filterExpand (Vector.sub (ch, 0), (cnt, acc))
                    val st2 = filterExpand (Vector.sub (ch, 1), st1)
                    val st3 = filterExpand (Vector.sub (ch, 2), st2)
                  in
                    filterExpand (Vector.sub (ch, 3), st3)
                  end
              val (_, seeds) = List.foldl filterExpand (0, []) faceCells
            in
              seeds
            end
          val seeds = seedAtMinLevel ()
          val () = List.app (fn c =>
            let val isTerm = (level c >= effMaxLvl) orelse regContains (reg, c)
            in PQ.push (pq, (level c, c, isTerm)) end) seeds

          fun refine (results, resCount, totalExpanded) =
            let val qCount = PQ.size pq
            in
              if qCount = 0 then results
              else if resCount + qCount >= maxCells then
                let
                  fun drain acc =
                    case PQ.pop pq of
                      NONE => acc
                    | SOME (_, c, _) => drain (c :: acc)
                in
                  drain results
                end
              else
                case PQ.pop pq of
                  NONE => results
                | SOME (_, c, isTerm) =>
                    if isTerm then
                      refine (c :: results, resCount + 1, totalExpanded)
                    else
                      let
                        val nextLvl = Int.min (effMaxLvl, level c + lmod)
                        val expanded = expandAtStep (c, nextLvl)
                        val hitting = List.filter (fn ch => regMayIntersect (reg, ch)) expanded
                        val hitLen = List.length hitting
                      in
                        if hitLen = 0 then
                          refine (results, resCount, totalExpanded)
                        else if hitLen > 1 andalso resCount + (qCount - 1) + hitLen > maxCells then
                          (* Expanding c would exceed maxCells; retain c instead. *)
                          refine (c :: results, resCount + 1, totalExpanded)
                        else
                          let
                            val newTotal = totalExpanded + hitLen
                            val _ =
                              if newTotal > hardCap then
                                E.failDetail (E.LimitExceeded,
                                  "maxGridCells limit exceeded in S2RegionCoverer",
                                  Int.toString newTotal ^ " > " ^ Int.toString hardCap)
                              else ()
                            val () = List.app (fn ch =>
                              let val term = (level ch >= effMaxLvl) orelse regContains (reg, ch)
                              in PQ.push (pq, (level ch, ch, term)) end) hitting
                          in
                            refine (results, resCount, newTotal)
                          end
                      end
            end

          val raw = refine ([], 0, List.length seeds)
          val norm = normalizeCovering (minLvl, lmod, raw)
        in
          Vector.fromList norm
        end
    end

  fun coverCap opts cap = coverRegionWith L.defaults opts (RegCap cap)
  fun coverRect opts rect = coverRegionWith L.defaults opts (RegRect rect)
  fun coverPolygonWith lim opts poly =
    if S.polygonIsEmpty poly then
      (validateCovererOpts lim opts; Vector.fromList [])
    else if S.polygonIsFull poly then
      coverRegionWith lim opts (RegPoly (poly, S.fullRect))
    else
      let
        val ls = S.loops poly
        val b = Vector.foldl (fn (lp, acc) => S.rectUnion (acc, S.loopGetRectBound lp)) S.emptyRect ls
      in
        coverRegionWith lim opts (RegPoly (poly, b))
      end
  fun coverPolygon opts poly = coverPolygonWith L.defaults opts poly
end
