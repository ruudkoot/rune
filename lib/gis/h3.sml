(* Bit-exact Uber H3 v4 hexagonal discrete global grid system (resolutions 0..15,
   122 base cells, 12 pentagons, grid traversal, compaction, polyfill, directed
   edges, and vertices) for `lib/gis` (docs/plans/lib/gis.md, M8).

   Implements: H3 *)
structure H3 :> H3 =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure S = GeoSphere
  structure T = GeoTopo
  structure P = GeoPrepared
  structure HT = H3Tables

  type t = Word64.word

  type lat_lng = {
    latDeg : real,
    lonDeg : real
  }

  val pi = Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi
  val res0UGnomonic = 0.38196601125010515
  val sqrt7 = Math.sqrt 7.0
  val ap7RotRad = Math.asin (Math.sqrt (3.0 / 28.0))
  val sqrt3_2 = 0.5 * Math.sqrt 3.0
  val rSin60 = 2.0 / Math.sqrt 3.0
  val invSqrt3 = 1.0 / Math.sqrt 3.0
  val earthRadiusKm = 6371.007180918475
  val maxRes = 15
  val numBaseCells = 122

  val modeCell = 1
  val modeDirEdge = 2
  val modeVertex = 4

  fun failCell msg = E.fail (E.InvalidGridCell, msg)
  fun failGeom msg = E.fail (E.InvalidGeometry, msg)

  (* ---- Word64 bit-field accessors ---- *)

  fun getHighBit (w : Word64.word) = Word64.toInt (Word64.>> (w, 0w63))
  fun getMode (w : Word64.word) = Word64.toInt (Word64.andb (Word64.>> (w, 0w59), 0wxF))
  fun getReserved (w : Word64.word) = Word64.toInt (Word64.andb (Word64.>> (w, 0w56), 0wx7))
  fun getResolution (w : Word64.word) = Word64.toInt (Word64.andb (Word64.>> (w, 0w52), 0wxF))
  fun getBaseCellNumber (w : Word64.word) = Word64.toInt (Word64.andb (Word64.>> (w, 0w45), 0wx7F))

  fun getDigit (w : Word64.word, r : int) : int =
    Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (45 - 3 * r)), 0wx7))

  fun setBits (w : Word64.word, shift : int, mask : Word64.word, v : int) : Word64.word =
    let
      val sh = Word.fromInt shift
      val clr = Word64.notb (Word64.<< (mask, sh))
      val ins = Word64.<< (Word64.andb (Word64.fromInt v, mask), sh)
    in
      Word64.orb (Word64.andb (w, clr), ins)
    end

  fun setMode (w, m) = setBits (w, 59, 0wxF, m)
  fun setReserved (w, v) = setBits (w, 56, 0wx7, v)
  fun setRes (w, r) = setBits (w, 52, 0wxF, r)
  fun setBaseCell (w, bc) = setBits (w, 45, 0wx7F, bc)
  fun setDigit (w, r, d) = setBits (w, 45 - 3 * r, 0wx7, d)

  val initH3Word : Word64.word = 0wx0800FFFFFFFFFFFF

  fun buildCellWord (res : int, bc : int, digits : int list) : Word64.word =
    let
      val w0 = setBaseCell (setRes (setReserved (setMode (initH3Word, modeCell), 0), res), bc)
      fun fill (_, [], w) = w
        | fill (r, d :: ds, w) = fill (r + 1, ds, setDigit (w, r, d))
    in
      fill (1, digits, w0)
    end

  fun isPentagonBase (bc : int) : bool =
    bc >= 0 andalso bc < numBaseCells andalso #isPentagon (Vector.sub (HT.baseCells, bc))

  fun isPentagon (w : Word64.word) : bool =
    let
      val bc = getBaseCellNumber w
      val res = getResolution w
    in
      if not (isPentagonBase bc) then false
      else
        let
          fun allZero r =
            if r > res then true
            else if getDigit (w, r) <> 0 then false
            else allZero (r + 1)
        in
          allZero 1
        end
    end

  fun isResClassIII w = (getResolution w mod 2 = 1)

  fun isValidCell (w : Word64.word) : bool =
    if getHighBit w <> 0 orelse getMode w <> modeCell orelse getReserved w <> 0 then false
    else
      let
        val res = getResolution w
        val bc = getBaseCellNumber w
      in
        if res < 0 orelse res > maxRes orelse bc < 0 orelse bc >= numBaseCells then false
        else
          let
            val pent = isPentagonBase bc
            fun checkDigits (r, foundNonZero) =
              if r > maxRes then true
              else
                let val d = getDigit (w, r)
                in
                  if r <= res then
                    if d < 0 orelse d >= 7 then false
                    else if pent andalso not foundNonZero andalso d <> 0 then
                      if d = 1 then false
                      else checkDigits (r + 1, true)
                    else
                      checkDigits (r + 1, foundNonZero orelse d <> 0)
                  else
                    if d <> 7 then false
                    else checkDigits (r + 1, foundNonZero)
                end
          in
            checkDigits (1, false)
          end
      end

  fun checkValidCell w =
    if isValidCell w then ()
    else failCell ("invalid H3 cell index: 0x" ^ Word64.fmt StringCvt.HEX w)

  (* ---- IJK coordinate and Aperture-7 arithmetic ---- *)

  fun ijkNorm (i : int, j : int, k : int) : int * int * int =
    let val m = Int.min (i, Int.min (j, k))
    in (i - m, j - m, k - m) end

  fun ijkAdd ((i1, j1, k1), (i2, j2, k2)) =
    ijkNorm (i1 + i2, j1 + j2, k1 + k2)

  fun ijkSub ((i1, j1, k1), (i2, j2, k2)) =
    ijkNorm (i1 - i2, j1 - j2, k1 - k2)

  fun ijkToHex2d (i : int, j : int, k : int) : real * real =
    let
      val ii = Real.fromInt (i - k)
      val jj = Real.fromInt (j - k)
    in
      (ii - 0.5 * jj, jj * sqrt3_2)
    end

  fun hex2dToIjk (x : real, y : real) : int * int * int =
    let
      val a1 = Real.abs x
      val a2 = Real.abs y
      val x2 = a2 * rSin60
      val x1 = a1 + 0.5 * x2
      val m1 = Real.floor x1
      val m2 = Real.floor x2
      val r1 = x1 - Real.fromInt m1
      val r2 = x2 - Real.fromInt m2
      val (i0, j0) =
        if r1 < 0.5 then
          if r1 < 1.0 / 3.0 then
            if r2 < 0.5 * (1.0 + r1) then (m1, m2) else (m1, m2 + 1)
          else
            let
              val j = if r2 < 1.0 - r1 then m2 else m2 + 1
              val i = if 1.0 - r1 <= r2 andalso r2 < 2.0 * r1 then m1 + 1 else m1
            in
              (i, j)
            end
        else
          if r1 < 2.0 / 3.0 then
            let
              val j = if r2 < 1.0 - r1 then m2 else m2 + 1
              val i = if 2.0 * r1 - 1.0 < r2 andalso r2 < 1.0 - r1 then m1 else m1 + 1
            in
              (i, j)
            end
          else
            if r2 < 0.5 * r1 then (m1 + 1, m2) else (m1 + 1, m2 + 1)
      val i1 = if x < 0.0 then j0 - i0 else i0
      val (i2, j2) = if y < 0.0 then (i1 - j0, ~j0) else (i1, j0)
    in
      ijkNorm (i2, j2, 0)
    end

  fun downAp7 (i, j, k) = ijkNorm (3 * i + k, 3 * j + i, 3 * k + j)
  fun downAp7r (i, j, k) = ijkNorm (3 * i + j, 3 * j + k, 3 * k + i)

  fun upAp7 (i, j, k) =
    let
      val ii = Real.fromInt (i - k)
      val jj = Real.fromInt (j - k)
      val ni = (2.0 * ii + jj) / 7.0
      val nj = (3.0 * jj - ii) / 7.0
    in
      hex2dToIjk (ni - 0.5 * nj, nj * sqrt3_2)
    end

  fun upAp7r (i, j, k) =
    let
      val ii = Real.fromInt (i - k)
      val jj = Real.fromInt (j - k)
      val ni = (3.0 * ii - jj) / 7.0
      val nj = (2.0 * jj + ii) / 7.0
    in
      hex2dToIjk (ni - 0.5 * nj, nj * sqrt3_2)
    end

  fun ijkToDigit (i, j, k) =
    (if i > 0 then 4 else 0) + (if j > 0 then 2 else 0) + (if k > 0 then 1 else 0)

  fun digitToIjk d =
    case d of
      1 => (0, 0, 1)
    | 2 => (0, 1, 0)
    | 3 => (0, 1, 1)
    | 4 => (1, 0, 0)
    | 5 => (1, 0, 1)
    | 6 => (1, 1, 0)
    | _ => (0, 0, 0)

  fun rotDigitCcwOnce d =
    case d of
      1 => 5
    | 2 => 3
    | 3 => 1
    | 4 => 6
    | 5 => 4
    | 6 => 2
    | _ => 0

  fun rotDigitCcw (d, steps) =
    let
      val s = ((steps mod 6) + 6) mod 6
      fun loop (0, cur) = cur
        | loop (n, cur) = loop (n - 1, rotDigitCcwOnce cur)
    in
      loop (s, d)
    end

  fun pow7Int k =
    let
      fun loop (0, acc) = acc
        | loop (n, acc) = loop (n - 1, acc * 7)
    in
      loop (k, 1)
    end

  fun pow7Real k =
    let
      fun loop (0, acc) = acc
        | loop (n, acc) = loop (n - 1, acc * 7.0)
    in
      loop (k, 1.0)
    end

  fun pow7Inf k =
    let
      fun loop (0, acc : IntInf.int) = acc
        | loop (n, acc) = loop (n - 1, IntInf.* (acc, 7))
    in
      loop (k, 1)
    end

  fun cellChildCountInf (cell : t, childRes : int) : IntInf.int =
    let
      val diff = childRes - getResolution cell
    in
      if diff <= 0 then 1
      else if isPentagon cell then
        IntInf.+ (1, IntInf.div (IntInf.* (5, IntInf.- (pow7Inf diff, 1)), 6))
      else
        pow7Inf diff
    end

  (* ---- 3D / gnomonic face helpers ---- *)

  fun dot3 (a : HT.vec3, b : HT.vec3) =
    #x a * #x b + #y a * #y b + #z a * #z b

  fun add3 (a : HT.vec3, b : HT.vec3) : HT.vec3 =
    {x = #x a + #x b, y = #y a + #y b, z = #z a + #z b}

  fun scale3 (s : real, a : HT.vec3) : HT.vec3 =
    {x = s * #x a, y = s * #y a, z = s * #z a}

  fun norm3 (v : HT.vec3) : HT.vec3 =
    let val len = Math.sqrt (#x v * #x v + #y v * #y v + #z v * #z v)
    in {x = #x v / len, y = #y v / len, z = #z v / len} end

  fun latLngToVec3 ({latDeg, lonDeg} : lat_lng) : HT.vec3 =
    let
      val la = latDeg * degToRad
      val lo = lonDeg * degToRad
      val cla = Math.cos la
    in
      {x = cla * Math.cos lo, y = cla * Math.sin lo, z = Math.sin la}
    end

  fun vec3ToLatLng (v : HT.vec3) : lat_lng =
    let
      val u = norm3 v
      val zc = if #z u > 1.0 then 1.0 else if #z u < ~1.0 then ~1.0 else #z u
    in
      {latDeg = Math.asin zc * radToDeg, lonDeg = Math.atan2 (#y u, #x u) * radToDeg}
    end

  fun adjustOverageClass2 (f : int, i0 : int, j0 : int, k0 : int, resEven : int) : int * int * int * int =
    let
      val maxDim = 2 * pow7Int (resEven div 2)
      fun step (iter, face, i, j, k) =
        let
          val (i', j', k') = ijkNorm (i, j, k)
        in
          if iter >= 4 orelse i' + j' + k' <= maxDim then (face, i', j', k')
          else
            let
              val edgeOpt =
                if k' = 0 andalso i' + j' > maxDim then SOME 0
                else if i' = 0 andalso j' + k' > maxDim then SOME 1
                else if j' = 0 andalso k' + i' > maxDim then SOME 2
                else NONE
            in
              case edgeOpt of
                NONE => (face, i', j', k')
              | SOME edgeIdx =>
                  let
                    val nbr = Vector.sub (Vector.sub (HT.faceNeighbors, face), edgeIdx)
                    val (t0, t1, t2) = #trans nbr
                    val arr = Array.fromList [t0 * maxDim, t1 * maxDim, t2 * maxDim]
                    fun subSlot (slot, amt) = Array.update (arr, slot, Array.sub (arr, slot) - amt)
                    val () = subSlot (#mapI nbr, i')
                    val () = subSlot (#mapJ nbr, j')
                    val () = subSlot (#mapK nbr, k')
                  in
                    step (iter + 1, #face nbr, Array.sub (arr, 0), Array.sub (arr, 1), Array.sub (arr, 2))
                  end
            end
        end
    in
      step (0, f, i0, j0, k0)
    end

  fun faceIjkToH3 (f0 : int, ijk0 : int * int * int, res : int) : t =
    let
      fun upLoop (r, cur, digs) =
        if r <= 0 then (cur, digs)
        else
          let
            val par = if r mod 2 = 1 then upAp7r cur else upAp7 cur
            val down = if r mod 2 = 1 then downAp7r par else downAp7 par
            val d = ijkToDigit (ijkSub (cur, down))
          in
            upLoop (r - 1, par, d :: digs)
          end
      val (base0, digs0) = upLoop (res, ijk0, [])
      val (f, bi, bj, bk) =
        if #1 base0 > 2 orelse #2 base0 > 2 orelse #3 base0 > 2 then
          adjustOverageClass2 (f0, #1 base0, #2 base0, #3 base0, 0)
        else (f0, #1 base0, #2 base0, #3 base0)
      val idx = ((f * 3 + bi) * 3 + bj) * 3 + bk
      val (bc, ccwRot) = Vector.sub (HT.faceIjkToBaseCell, idx)
      val digsRot = List.map (fn d => rotDigitCcw (d, ccwRot)) digs0
      val digsFinal =
        if isPentagonBase bc then
          let
            fun fixLead [] = digsRot
              | fixLead (d :: ds) =
                  if d = 0 then fixLead ds
                  else if d = 1 then List.map (fn dd => rotDigitCcw (dd, 5)) digsRot
                  else digsRot
          in
            fixLead digsRot
          end
        else digsRot
    in
      buildCellWord (res, bc, digsFinal)
    end

  fun h3ToFaceIjk (cell : t) : int * (int * int * int) =
    let
      val res = getResolution cell
      val bc = getBaseCellNumber cell
      val info = Vector.sub (HT.baseCells, bc)
      val digs = List.tabulate (res, fn idx => getDigit (cell, idx + 1))
      val (fStart, ijkStart, workDigs) =
        if not (#isPentagon info) then
          (#homeFace info, (#homeI info, #homeJ info, #homeK info), digs)
        else
          let
            fun firstNZ [] = NONE
              | firstNZ (d :: ds) = if d <> 0 then SOME d else firstNZ ds
          in
            case firstNZ digs of
              NONE => (#homeFace info, (#homeI info, #homeJ info, #homeK info), digs)
            | SOME ld =>
                let
                  val secs = HT.lookupPentSectors bc
                in
                  case List.find (fn s => #leadDigit s = ld) secs of
                    NONE => (#homeFace info, (#homeI info, #homeJ info, #homeK info), digs)
                  | SOME s =>
                      let
                        val invRot = (6 - #ccwRot60 s) mod 6
                        val wDigs = List.map (fn d => rotDigitCcw (d, invRot)) digs
                      in
                        (#face s, (#i s, #j s, #k s), wDigs)
                      end
                end
          end
      fun downLoop (_, [], cur) = cur
        | downLoop (r, d :: ds, cur) =
            let
              val cur' = if r mod 2 = 1 then downAp7r cur else downAp7 cur
              val nextCur = ijkAdd (cur', digitToIjk d)
            in
              downLoop (r + 1, ds, nextCur)
            end
    in
      (fStart, downLoop (1, workDigs, ijkStart))
    end

  fun latLngToCell (coord as {latDeg, lonDeg} : lat_lng, res : int) : t =
    let
      val _ =
        if res < 0 orelse res > maxRes then
          failCell ("H3 resolution must be in 0..15, got " ^ Int.toString res)
        else if not (Real.isFinite latDeg) orelse not (Real.isFinite lonDeg)
                orelse latDeg < ~90.0 orelse latDeg > 90.0 then
          failCell "invalid coordinates in H3.latLngToCell"
        else ()
      val p = latLngToVec3 coord
      fun bestFace (i, bf, bd) =
        if i >= 20 then bf
        else
          let val d = dot3 (p, #center (Vector.sub (HT.faceInfos, i)))
          in if d > bd then bestFace (i + 1, i, d) else bestFace (i + 1, bf, bd) end
      val f = bestFace (0, 0, ~2.0)
      val fi = Vector.sub (HT.faceInfos, f)
      val cp = dot3 (#center fi, p)
      val gp = add3 (scale3 (1.0 / cp, p), scale3 (~1.0, #center fi))
      val x0 = dot3 (gp, #iHat fi) / res0UGnomonic
      val y0 = dot3 (gp, #jHat fi) / res0UGnomonic
      val isOdd = (res mod 2 = 1)
      val sc = pow7Real (res div 2) * (if isOdd then sqrt7 else 1.0)
      val (x, y) =
        if isOdd then
          let
            val cA = Math.cos (~ap7RotRad)
            val sA = Math.sin (~ap7RotRad)
          in
            (sc * (x0 * cA - y0 * sA), sc * (x0 * sA + y0 * cA))
          end
        else
          (sc * x0, sc * y0)
      val ijk = hex2dToIjk (x, y)
    in
      faceIjkToH3 (f, ijk, res)
    end

  fun cellToLatLng (cell : t) : lat_lng =
    let
      val _ = checkValidCell cell
      val res = getResolution cell
      val (f0, cur) = h3ToFaceIjk cell
      val (f, ci, cj, ck, resEven) =
        if res mod 2 = 1 then
          let
            val c2 = downAp7 cur
            val (fn1, i1, j1, k1) = adjustOverageClass2 (f0, #1 c2, #2 c2, #3 c2, res + 1)
          in
            (fn1, i1, j1, k1, res + 1)
          end
        else
          let
            val (fn1, i1, j1, k1) = adjustOverageClass2 (f0, #1 cur, #2 cur, #3 cur, res)
          in
            (fn1, i1, j1, k1, res)
          end
      val (x, y) = ijkToHex2d (ci, cj, ck)
      val sc = pow7Real (resEven div 2)
      val fi = Vector.sub (HT.faceInfos, f)
      val x0 = x / sc * res0UGnomonic
      val y0 = y / sc * res0UGnomonic
      val p = add3 (#center fi, add3 (scale3 (x0, #iHat fi), scale3 (y0, #jHat fi)))
    in
      vec3ToLatLng p
    end

  (* ---- Boundary vertices ---- *)

  fun hex2dPointToLatLng (f0 : int, vx : real, vy : real, resEven : int) : lat_lng =
    let
      val fi = Vector.sub (HT.faceInfos, f0)
      val sc = pow7Real (resEven div 2)
      val x0 = vx / sc * res0UGnomonic
      val y0 = vy / sc * res0UGnomonic
      val p = add3 (#center fi, add3 (scale3 (x0, #iHat fi), scale3 (y0, #jHat fi)))
    in
      vec3ToLatLng p
    end

  fun cellToBoundary (cell : t) : lat_lng vector =
    let
      val _ = checkValidCell cell
      val res = getResolution cell
      val bc = getBaseCellNumber cell
      val isOdd = (res mod 2 = 1)
      val rotOff = if isOdd then ap7RotRad else 0.0
      val scRes = pow7Real (res div 2) * (if isOdd then sqrt7 else 1.0)
    in
      if isPentagon cell then
        let
          val secsCW = HT.lookupPentSectors bc
          val secsCCW = List.rev secsCW
          fun sectorVert (s : HT.pent_sector) : lat_lng =
            let
              val fi = Vector.sub (HT.faceInfos, #face s)
              val (cx, cy) = ijkToHex2d (#i s, #j s, #k s)
              val baseEdgeDeg =
                if #i s = 2 then 150.0
                else if #j s = 2 then 270.0
                else 30.0
              val ang = baseEdgeDeg * degToRad + rotOff
              val vx = cx * scRes + invSqrt3 * Math.cos ang
              val vy = cy * scRes + invSqrt3 * Math.sin ang
              val x0 = vx / scRes * res0UGnomonic
              val y0 = vy / scRes * res0UGnomonic
              val p = add3 (#center fi, add3 (scale3 (x0, #iHat fi), scale3 (y0, #jHat fi)))
            in
              vec3ToLatLng p
            end
        in
          Vector.fromList (List.map sectorVert secsCCW)
        end
      else
        let
          val (f0, cur0) = h3ToFaceIjk cell
          val (f, curEven, resEven) =
            if isOdd then
              let
                val c2 = downAp7 cur0
                val maxDim = 2 * pow7Int ((res + 1) div 2)
                val (f1, i1, j1, k1) =
                  if #1 c2 + #2 c2 + #3 c2 > maxDim then
                    adjustOverageClass2 (f0, #1 c2, #2 c2, #3 c2, res + 1)
                  else (f0, #1 c2, #2 c2, #3 c2)
              in
                (f1, (i1, j1, k1), res + 1)
              end
            else
              let
                val (f1, i1, j1, k1) = adjustOverageClass2 (f0, #1 cur0, #2 cur0, #3 cur0, res)
              in
                (f1, (i1, j1, k1), res)
              end
          val (cx, cy) = ijkToHex2d curEven
          val scEven = pow7Real (resEven div 2)
          val radius = if isOdd then sqrt7 * invSqrt3 else invSqrt3
          fun vertexAt k =
            let
              val ang = (30.0 + 60.0 * Real.fromInt k) * degToRad + rotOff
              val vx = cx + radius * Math.cos ang
              val vy = cy + radius * Math.sin ang
              val fi = Vector.sub (HT.faceInfos, f)
              val x0 = vx / scEven * res0UGnomonic
              val y0 = vy / scEven * res0UGnomonic
              val p = add3 (#center fi, add3 (scale3 (x0, #iHat fi), scale3 (y0, #jHat fi)))
            in
              vec3ToLatLng p
            end
        in
          Vector.tabulate (6, vertexAt)
        end
    end

  fun cellToPolygon (cell : t) : G.t =
    let
      val b = cellToBoundary cell
      val n = Vector.length b
      val ring = Vector.tabulate (n + 1, fn i =>
        let val ll = Vector.sub (b, if i = n then 0 else i)
        in G.xy (#lonDeg ll, #latDeg ll) end)
    in
      G.withSrid (SOME 4326) (G.polygon {exterior = ring, holes = Vector.fromList []})
    end

  fun cellAreaRad2 (cell : t) : real =
    let
      val b = cellToBoundary cell
      val pts = Vector.map (fn {latDeg, lonDeg} => S.fromLonLatDeg (lonDeg, latDeg)) b
      val lp = S.loopFromPoints pts
    in
      S.loopAreaSteradians lp
    end

  fun cellAreaKm2 (cell : t) : real =
    cellAreaRad2 cell * earthRadiusKm * earthRadiusKm

  (* ---- String / Word64 codecs ---- *)

  fun toWord64 (h : t) : Word64.word = h

  fun isValidDirectedEdge (w : Word64.word) : bool =
    if getHighBit w <> 0 orelse getMode w <> modeDirEdge then false
    else
      let
        val edgeNum = getReserved w
        val orig = setReserved (setMode (w, modeCell), 0)
      in
        edgeNum >= 1 andalso edgeNum <= 6 andalso isValidCell orig
        andalso (not (isPentagon orig) orelse edgeNum <> 1)
      end

  fun cellNeighbors (cell : t) : (int * t) list =
    let
      val res = getResolution cell
      val bc = getBaseCellNumber cell
    in
      if isPentagon cell then
        if res = 0 then
          let
            val secs = HT.lookupPentSectors bc
            fun step (s : HT.pent_sector) =
              let
                val ni = #i s div 2
                val nj = #j s div 2
                val nk = #k s div 2
              in
                (#leadDigit s, faceIjkToH3 (#face s, (ni, nj, nk), 0))
              end
          in
            List.map step secs
          end
        else
          List.map (fn d => (d, setDigit (cell, res, d))) [2, 3, 4, 5, 6]
      else
        let
          val (f0, cur0) = h3ToFaceIjk cell
          val (f, cur) =
            if res mod 2 = 1 then
              let
                val c2 = downAp7 cur0
                val maxDim = 2 * pow7Int ((res + 1) div 2)
              in
                if #1 c2 + #2 c2 + #3 c2 > maxDim then
                  let val (f1, i1, j1, k1) = adjustOverageClass2 (f0, #1 c2, #2 c2, #3 c2, res + 1)
                  in (f1, upAp7 (i1, j1, k1)) end
                else (f0, cur0)
              end
            else
              let
                val maxDim = 2 * pow7Int (res div 2)
              in
                if #1 cur0 + #2 cur0 + #3 cur0 > maxDim then
                  let val (f1, i1, j1, k1) = adjustOverageClass2 (f0, #1 cur0, #2 cur0, #3 cur0, res)
                  in (f1, (i1, j1, k1)) end
                else (f0, cur0)
              end
          val dirs = [1, 2, 3, 4, 5, 6]
          fun stepDir d =
            let
              val nc = ijkAdd (cur, digitToIjk d)
              val nbr =
                if res mod 2 = 1 then
                  let
                    val nc2 = downAp7 nc
                    val maxDim = 2 * pow7Int ((res + 1) div 2)
                  in
                    if #1 nc2 + #2 nc2 + #3 nc2 > maxDim then
                      let
                        val (nf, ni, nj, nk) = adjustOverageClass2 (f, #1 nc2, #2 nc2, #3 nc2, res + 1)
                        val nc' = upAp7 (ni, nj, nk)
                      in
                        faceIjkToH3 (nf, nc', res)
                      end
                    else
                      faceIjkToH3 (f, nc, res)
                  end
                else
                  let
                    val maxDim = 2 * pow7Int (res div 2)
                  in
                    if #1 nc + #2 nc + #3 nc > maxDim then
                      let val (nf, ni, nj, nk) = adjustOverageClass2 (f, #1 nc, #2 nc, #3 nc, res)
                      in faceIjkToH3 (nf, (ni, nj, nk), res) end
                    else
                      faceIjkToH3 (f, nc, res)
                  end
            in
              (d, nbr)
            end
        in
          List.map stepDir dirs
        end
    end

  fun cellToVertexRaw (cell : t, vNum : int) : t =
    let
      val _ = checkValidCell cell
      val bndry = cellToBoundary cell
      val n = Vector.length bndry
      val _ =
        if vNum < 0 orelse vNum >= n then
          failCell ("vertex index out of range: " ^ Int.toString vNum)
        else ()
      val ll = Vector.sub (bndry, vNum)
      val vp = S.fromLonLatDeg (#lonDeg ll, #latDeg ll)
      val nbrs = List.map #2 (cellNeighbors cell)
      (* Pick the 2 neighbors whose centers are closest to vertex vp *)
      fun distTo c =
        let val cll = cellToLatLng c
        in S.angleRad (vp, S.fromLonLatDeg (#lonDeg cll, #latDeg cll)) end
      val scored = List.map (fn c => (distTo c, c)) nbrs
      val sorted = ListSort.sort (fn ((d1, _), (d2, _)) => Real.compare (d1, d2)) scored
      val candCells =
        case sorted of
          (_, c1) :: (_, c2) :: _ => [cell, c1, c2]
        | [(_, c1)] => [cell, c1]
        | [] => [cell]
      val owner = List.foldl (fn (c, best) => if c < best then c else best) cell candCells
      val ownerBndry = cellToBoundary owner
      fun bestVertex (i, bi, bd) =
        if i >= Vector.length ownerBndry then bi
        else
          let
            val oll = Vector.sub (ownerBndry, i)
            val d = S.angleRad (vp, S.fromLonLatDeg (#lonDeg oll, #latDeg oll))
          in
            if d < bd then bestVertex (i + 1, i, d) else bestVertex (i + 1, bi, bd)
          end
      val ov = bestVertex (0, 0, 100.0)
    in
      setReserved (setMode (owner, modeVertex), ov)
    end

  fun isValidVertex (w : Word64.word) : bool =
    if getHighBit w <> 0 orelse getMode w <> modeVertex then false
    else
      let
        val vNum = getReserved w
        val owner = setReserved (setMode (w, modeCell), 0)
      in
        if not (isValidCell owner) then false
        else
          let val maxV = if isPentagon owner then 5 else 6
          in vNum >= 0 andalso vNum < maxV andalso cellToVertexRaw (owner, vNum) = w end
      end

  fun fromWord64 (w : Word64.word) : t =
    if isValidCell w orelse isValidDirectedEdge w orelse isValidVertex w then w
    else failCell ("invalid H3 index: 0x" ^ Word64.fmt StringCvt.HEX w)

  fun toString (h : t) : string =
    String.map Char.toLower (Word64.fmt StringCvt.HEX h)

  fun fromString (s : string) : t =
    let
      val clean =
        if String.isPrefix "0x" s orelse String.isPrefix "0X" s then
          String.extract (s, 2, NONE)
        else s
      val n = String.size clean
      fun allHex i =
        if i >= n then true
        else Char.isHexDigit (String.sub (clean, i)) andalso allHex (i + 1)
      val _ =
        if n < 1 orelse n > 16 then
          failCell ("invalid H3 string length: " ^ s)
        else if not (allHex 0) then
          failCell ("invalid hexadecimal H3 string: " ^ s)
        else ()
    in
      case StringCvt.scanString (Word64.scan StringCvt.HEX) clean of
        SOME w => fromWord64 w
      | NONE => failCell ("invalid hexadecimal H3 string: " ^ s)
    end

  (* ---- Grid traversal ---- *)

  structure H3Map = OrdMapFn (struct
    type ord_key = Word64.word
    val compare = Word64.compare
  end)
  structure H3Set = OrdSetFn (struct
    type ord_key = Word64.word
    val compare = Word64.compare
  end)

  fun gridDiskDistancesWith (lim : L.limits) (origin : t, k : int) : (t * int) vector =
    let
      val _ = L.validate lim
      val _ = checkValidCell origin
      val _ =
        if k < 0 then failCell ("gridDisk k must be >= 0, got " ^ Int.toString k)
        else ()
      val cap = #maxGridCells lim
      (* O(1) sound lower bound on disk size before any BFS allocation:
         within radius <= 7^(res div 2) (one-third of inter-pentagon distance),
         ring d has at least 5*d cells even centered on a pentagon. *)
      val res = getResolution origin
      val rSafe = IntInf.min (IntInf.fromInt k, pow7Inf (res div 2))
      val minDisk = IntInf.+ (1, IntInf.div (IntInf.* (5, IntInf.* (rSafe, IntInf.+ (rSafe, 1))), 2))
      val _ =
        if IntInf.> (minDisk, IntInf.fromInt cap) then
          E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.gridDisk",
            IntInf.toString minDisk ^ " > " ^ Int.toString cap)
        else ()
      fun bfs (dist, frontier, visited, revAcc, count) =
        if dist >= k orelse List.null frontier then Vector.fromList (List.rev revAcc)
        else
          let
            fun expand ([], nextF, vis, acc, cnt) = (List.rev nextF, vis, acc, cnt)
              | expand (u :: us, nextF, vis, acc, cnt) =
                  let
                    val nbrs = cellNeighbors u
                    fun addNbrs ([], nf, v, a, c) = (nf, v, a, c)
                      | addNbrs ((_, nb) :: nbs, nf, v, a, c) =
                          if H3Set.member (v, nb) then addNbrs (nbs, nf, v, a, c)
                          else
                            let
                              val c' = c + 1
                              val _ =
                                if c' > cap then
                                  E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.gridDisk",
                                    Int.toString c' ^ " > " ^ Int.toString cap)
                                else ()
                            in
                              addNbrs (nbs, nb :: nf, H3Set.add (v, nb), (nb, dist + 1) :: a, c')
                            end
                    val (nf', vis', acc', cnt') = addNbrs (nbrs, nextF, vis, acc, cnt)
                  in
                    expand (us, nf', vis', acc', cnt')
                  end
            val (nextF, visited', revAcc', count') = expand (frontier, [], visited, revAcc, count)
          in
            bfs (dist + 1, nextF, visited', revAcc', count')
          end
    in
      bfs (0, [origin], H3Set.singleton origin, [(origin, 0)], 1)
    end

  fun gridDiskDistances (origin, k) = gridDiskDistancesWith L.defaults (origin, k)

  fun gridDisk (origin, k) =
    Vector.map #1 (gridDiskDistances (origin, k))

  fun gridRing (origin, k) =
    let
      val pairs = gridDiskDistances (origin, k)
      fun collect (i, acc) =
        if i >= Vector.length pairs then Vector.fromList (List.rev acc)
        else
          let val (c, d) = Vector.sub (pairs, i)
          in collect (i + 1, if d = k then c :: acc else acc) end
    in
      collect (0, [])
    end

  fun ijkDist ((i1, j1, k1), (i2, j2, k2)) =
    let val (di, dj, dk) = ijkNorm (i1 - i2, j1 - j2, k1 - k2)
    in Int.max (di, Int.max (dj, dk)) end

  fun shortestPathBfs (lim : L.limits) (a : t, b : t) : t list =
    let
      val cap = #maxGridCells lim
      val q0 = Queue.enqueue (Queue.empty, a)
      val parent0 = H3Map.insert (H3Map.empty, a, a)
      fun reconstruct (cur, pm, acc) =
        if cur = a then a :: acc
        else
          case H3Map.find (pm, cur) of
            SOME p => reconstruct (p, pm, cur :: acc)
          | NONE => cur :: acc
      fun bfs (q, pm, cnt) =
        case Queue.dequeue q of
          NONE => failCell "gridDistance/gridPath failed to find path"
        | SOME (u, q') =>
            if u = b then reconstruct (b, pm, [])
            else
              let
                val nbrs = cellNeighbors u
                fun step ([], qq, pmm, c) = (qq, pmm, c, false)
                  | step ((_, nb) :: nbs, qq, pmm, c) =
                      if Option.isSome (H3Map.find (pmm, nb)) then step (nbs, qq, pmm, c)
                      else
                        let
                          val c' = c + 1
                          val _ =
                            if c' > cap then
                              E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.gridPath",
                                Int.toString c' ^ " > " ^ Int.toString cap)
                            else ()
                          val qq' = Queue.enqueue (qq, nb)
                          val pmm' = H3Map.insert (pmm, nb, u)
                        in
                          if nb = b then (qq', pmm', c', true)
                          else step (nbs, qq', pmm', c')
                        end
                val (q'', pm'', cnt', done) = step (nbrs, q', pm, cnt)
              in
                if done then reconstruct (b, pm'', [])
                else bfs (q'', pm'', cnt')
              end
    in
      bfs (q0, parent0, 1)
    end

  fun gridPath (a : t, b : t) : t vector =
    let
      val _ = checkValidCell a
      val _ = checkValidCell b
      val ra = getResolution a
      val rb = getResolution b
      val _ =
        if ra <> rb then failCell "gridPath requires cells of the same resolution"
        else ()
    in
      if a = b then Vector.fromList [a]
      else
        let
          val (fa, ia) = h3ToFaceIjk a
          val (fb, ib) = h3ToFaceIjk b
          val canTryLinear =
            fa = fb andalso ra >= 1
            andalso not (isPentagonBase (getBaseCellNumber a))
            andalso not (isPentagonBase (getBaseCellNumber b))
        in
          if canTryLinear then
            let
              val (fa', ia') =
                if ra mod 2 = 1 then
                  let
                    val c2 = downAp7 ia
                    val maxDim = 2 * pow7Int ((ra + 1) div 2)
                  in
                    if #1 c2 + #2 c2 + #3 c2 > maxDim then
                      let val (f1, i1, j1, k1) = adjustOverageClass2 (fa, #1 c2, #2 c2, #3 c2, ra + 1)
                      in (f1, upAp7 (i1, j1, k1)) end
                    else (fa, ia)
                  end
                else
                  let val (f1, i1, j1, k1) = adjustOverageClass2 (fa, #1 ia, #2 ia, #3 ia, ra)
                  in (f1, (i1, j1, k1)) end
              val (fb', ib') =
                if ra mod 2 = 1 then
                  let
                    val c2 = downAp7 ib
                    val maxDim = 2 * pow7Int ((ra + 1) div 2)
                  in
                    if #1 c2 + #2 c2 + #3 c2 > maxDim then
                      let val (f1, i1, j1, k1) = adjustOverageClass2 (fb, #1 c2, #2 c2, #3 c2, ra + 1)
                      in (f1, upAp7 (i1, j1, k1)) end
                    else (fb, ib)
                  end
                else
                  let val (f1, i1, j1, k1) = adjustOverageClass2 (fb, #1 ib, #2 ib, #3 ib, ra)
                  in (f1, (i1, j1, k1)) end
            in
              if fa' = fb' then
                let
                  val d = ijkDist (ia', ib')
                in
                  if d <= #maxGridCells L.defaults then
                    let
                      val (ax, ay) = ijkToHex2d ia'
                      val (bx, by) = ijkToHex2d ib'
                      val df = Real.fromInt d
                      fun sample i =
                        let
                          val t = Real.fromInt i / df
                          val px = ax + t * (bx - ax)
                          val py = ay + t * (by - ay)
                        in
                          faceIjkToH3 (fa', hex2dToIjk (px, py), ra)
                        end
                      val path = Vector.tabulate (d + 1, sample)
                      (* Verify consecutive cells are neighbors; fall back to BFS if pentagon shortcut exists *)
                      fun verify i =
                        if i >= d then true
                        else
                          let
                            val u = Vector.sub (path, i)
                            val v = Vector.sub (path, i + 1)
                          in
                            List.exists (fn (_, nb) => nb = v) (cellNeighbors u) andalso verify (i + 1)
                          end
                    in
                      if Vector.sub (path, 0) = a andalso Vector.sub (path, d) = b andalso verify 0 then
                        path
                      else
                        Vector.fromList (shortestPathBfs L.defaults (a, b))
                    end
                  else
                    E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.gridPath",
                      Int.toString d ^ " > " ^ Int.toString (#maxGridCells L.defaults))
                end
              else
                Vector.fromList (shortestPathBfs L.defaults (a, b))
            end
          else
            Vector.fromList (shortestPathBfs L.defaults (a, b))
        end
    end

  fun gridDistance (a : t, b : t) : int =
    Vector.length (gridPath (a, b)) - 1

  (* ---- Hierarchy and compaction ---- *)

  fun cellToParent (cell : t, parentRes : int) : t =
    let
      val _ = checkValidCell cell
      val curRes = getResolution cell
      val _ =
        if parentRes < 0 orelse parentRes > curRes then
          failCell ("invalid parentRes " ^ Int.toString parentRes ^ " for resolution " ^ Int.toString curRes)
        else ()
      fun clearBelow (r, w) =
        if r > curRes then w
        else clearBelow (r + 1, setDigit (w, r, 7))
    in
      setRes (clearBelow (parentRes + 1, cell), parentRes)
    end

  fun directChildren (c : t) : t list =
    let
      val res = getResolution c
      val nextRes = res + 1
      val c' = setRes (c, nextRes)
      val digits = if isPentagon c then [0, 2, 3, 4, 5, 6] else [0, 1, 2, 3, 4, 5, 6]
    in
      List.map (fn d => setDigit (c', nextRes, d)) digits
    end

  fun cellToChildrenWith (lim : L.limits) (cell : t, childRes : int) : t vector =
    let
      val _ = L.validate lim
      val _ = checkValidCell cell
      val curRes = getResolution cell
      val _ =
        if childRes < curRes orelse childRes > maxRes then
          failCell ("invalid childRes " ^ Int.toString childRes ^ " for resolution " ^ Int.toString curRes)
        else ()
      val cap = #maxGridCells lim
      val exactCount = cellChildCountInf (cell, childRes)
      val _ =
        if IntInf.> (exactCount, IntInf.fromInt cap) then
          E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.cellToChildren",
            IntInf.toString exactCount ^ " > " ^ Int.toString cap)
        else ()
      fun expand (r, curList) =
        if r >= childRes then Vector.fromList curList
        else
          let
            val next = List.concat (List.map directChildren curList)
          in
            expand (r + 1, next)
          end
    in
      expand (curRes, [cell])
    end

  fun cellToChildren (cell, childRes) = cellToChildrenWith L.defaults (cell, childRes)

  fun cellToCenterChild (cell : t, childRes : int) : t =
    let
      val _ = checkValidCell cell
      val curRes = getResolution cell
      val _ =
        if childRes < curRes orelse childRes > maxRes then
          failCell ("invalid childRes " ^ Int.toString childRes)
        else ()
      fun setZeros (r, w) =
        if r > childRes then w
        else setZeros (r + 1, setDigit (w, r, 0))
    in
      setRes (setZeros (curRes + 1, cell), childRes)
    end

  fun compactCells (cells : t vector) : t vector =
    let
      val n = Vector.length cells
    in
      if n = 0 then Vector.fromList []
      else
        let
          val buckets = Array.array (maxRes + 1, H3Set.empty)
          fun insertAll i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (cells, i)
                val _ = checkValidCell c
                val r = getResolution c
                val s = Array.sub (buckets, r)
                val _ =
                  if H3Set.member (s, c) then
                    failCell ("duplicate cell in compactCells: " ^ toString c)
                  else ()
              in
                Array.update (buckets, r, H3Set.add (s, c));
                insertAll (i + 1)
              end
          val () = insertAll 0
          (* Also ensure no ancestor/descendant overlap in input *)
          fun checkOverlap r =
            if r <= 0 then ()
            else
              let
                val s = Array.sub (buckets, r)
                val () = H3Set.app (fn c =>
                  let
                    fun up pr =
                      if pr < 0 then ()
                      else
                        let val p = cellToParent (c, pr)
                        in
                          if H3Set.member (Array.sub (buckets, pr), p) then
                            failCell "overlapping cells in compactCells"
                          else up (pr - 1)
                        end
                  in
                    up (r - 1)
                  end) s
              in
                checkOverlap (r - 1)
              end
          val () = checkOverlap maxRes
          fun compactLevel r =
            if r <= 0 then ()
            else
              let
                val s = Array.sub (buckets, r)
                fun groupParent (c, m) =
                  let
                    val p = cellToParent (c, r - 1)
                    val prev = case H3Map.find (m, p) of SOME xs => xs | NONE => []
                  in
                    H3Map.insert (m, p, c :: prev)
                  end
                val grouped = H3Set.foldl groupParent H3Map.empty s
                fun finish (p, cs, (remSet, parSet)) =
                  let
                    val needed = if isPentagon p then 6 else 7
                  in
                    if List.length cs = needed then
                      (remSet, H3Set.add (parSet, p))
                    else
                      (List.foldl (fn (c, acc) => H3Set.add (acc, c)) remSet cs, parSet)
                  end
                val (rem, pars) = H3Map.foldli finish (H3Set.empty, Array.sub (buckets, r - 1)) grouped
              in
                Array.update (buckets, r, rem);
                Array.update (buckets, r - 1, pars);
                compactLevel (r - 1)
              end
          val () = compactLevel maxRes
          fun gather (r, acc) =
            if r > maxRes then Vector.fromList (List.rev acc)
            else
              let
                val acc' = H3Set.foldl (fn (c, a) => c :: a) acc (Array.sub (buckets, r))
              in
                gather (r + 1, acc')
              end
        in
          gather (0, [])
        end
    end

  fun uncompactCellsWith (lim : L.limits) (cells : t vector, targetRes : int) : t vector =
    let
      val _ = L.validate lim
      val _ =
        if targetRes < 0 orelse targetRes > maxRes then
          failCell ("invalid targetRes in uncompactCells: " ^ Int.toString targetRes)
        else ()
      val cap = #maxGridCells lim
      val capInf = IntInf.fromInt cap
      val n = Vector.length cells
      fun checkTotal (i, tot : IntInf.int) =
        if i >= n then ()
        else
          let
            val c = Vector.sub (cells, i)
            val _ = checkValidCell c
            val curRes = getResolution c
            val _ =
              if targetRes < curRes then
                failCell ("invalid targetRes " ^ Int.toString targetRes ^ " for resolution " ^ Int.toString curRes)
              else ()
            val tot' = IntInf.+ (tot, cellChildCountInf (c, targetRes))
          in
            if IntInf.> (tot', capInf) then
              E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.uncompactCells",
                IntInf.toString tot' ^ " > " ^ Int.toString cap)
            else checkTotal (i + 1, tot')
          end
      val () = checkTotal (0, 0)
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val c = Vector.sub (cells, i)
            val ch = cellToChildrenWith lim (c, targetRes)
            val m = Vector.length ch
            fun addAll (j, a) =
              if j >= m then a else addAll (j + 1, Vector.sub (ch, j) :: a)
          in
            collect (i + 1, addAll (0, acc))
          end
    in
      collect (0, [])
    end

  fun uncompactCells (cells, targetRes) = uncompactCellsWith L.defaults (cells, targetRes)

  (* ---- Polygonization ---- *)

  fun isArealPayload (G.Polygon _) = true
    | isArealPayload (G.MultiPolygon _) = true
    | isArealPayload (G.GeometryCollection gs) = Vector.all isArealPayload gs
    | isArealPayload _ = false

  fun isArealGeom (g : G.t) : bool = isArealPayload (#geom g)

  fun ringSphericalAreaRad2 (ring : G.coord vector) : real =
    let
      val n = Vector.length ring
    in
      if n < 3 then 0.0
      else
        let
          fun clampLatRad y =
            let val r = y * degToRad
            in if r < ~0.5 * pi then ~0.5 * pi else if r > 0.5 * pi then 0.5 * pi else r end
          fun loop (i, acc) =
            if i >= n then Real.abs (0.5 * acc)
            else
              let
                val a = Vector.sub (ring, i)
                val b = Vector.sub (ring, (i + 1) mod n)
                val dlon = (#x b - #x a) * degToRad
                val lat1 = clampLatRad (#y a)
                val lat2 = clampLatRad (#y b)
              in
                loop (i + 1, acc + dlon * (Math.sin lat1 + Math.sin lat2))
              end
        in
          loop (0, 0.0)
        end
    end

  fun geomSphericalAreaKm2 (geom : G.t) : real =
    let
      fun polyArea {exterior, holes} =
        let
          val ext = ringSphericalAreaRad2 exterior
          val hSum = Vector.foldl (fn (h, s) => s + ringSphericalAreaRad2 h) 0.0 holes
        in
          Real.max (0.0, ext - hSum)
        end
      fun payloadArea (G.Polygon (SOME p)) = polyArea p
        | payloadArea (G.Polygon NONE) = 0.0
        | payloadArea (G.MultiPolygon ps) =
            Vector.foldl (fn (p, s) => s + polyArea p) 0.0 ps
        | payloadArea (G.GeometryCollection gs) =
            Vector.foldl (fn (g, s) => s + payloadArea g) 0.0 gs
        | payloadArea _ = 0.0
    in
      payloadArea (#geom geom) * earthRadiusKm * earthRadiusKm
    end

  fun polygonToCellsWith (lim : L.limits) (geom : G.t, res : int) : t vector =
    let
      val _ = L.validate lim
      val _ =
        if res < 0 orelse res > maxRes then
          failCell ("H3 resolution must be in 0..15, got " ^ Int.toString res)
        else if not (isArealGeom geom) then
          failGeom "H3.polygonToCells requires Polygon or MultiPolygon geometry"
        else ()
    in
      case G.envelope geom of
        NONE => Vector.fromList []
      | SOME env =>
          let
            val cap = #maxGridCells lim
            val areaTotal = 4.0 * pi * earthRadiusKm * earthRadiusKm
            val cellCountEst = 2.0 + 120.0 * pow7Real res
            val avgCellAreaKm2 = areaTotal / cellCountEst
            (* Conservative spherical area lower-bound check before allocating any set/queue *)
            val polyAreaKm2 = geomSphericalAreaKm2 geom
            val maxAllowedAreaKm2 = (4.0 * Real.fromInt cap + 64.0) * avgCellAreaKm2
            val _ =
              if polyAreaKm2 > maxAllowedAreaKm2 then
                E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.polygonToCells",
                  "polygon area exceeds limit for resolution " ^ Int.toString res)
              else ()
            val prep = P.prepare geom
            val srid = #srid geom
            fun centerInside (c : t) : bool =
              let
                val {latDeg, lonDeg} = cellToLatLng c
                val pt = G.withSrid srid (G.point (G.xy (lonDeg, latDeg)))
              in
                P.intersects (prep, pt)
              end
            fun recordInside (c, vis, q, revOut, outCnt) =
              if H3Set.member (vis, c) then (vis, q, revOut, outCnt)
              else if not (centerInside c) then (vis, q, revOut, outCnt)
              else
                let
                  val outCnt' = outCnt + 1
                  val _ =
                    if outCnt' > cap then
                      E.failDetail (E.LimitExceeded, "maxGridCells exceeded in H3.polygonToCells",
                        Int.toString outCnt' ^ " > " ^ Int.toString cap)
                    else ()
                in
                  (H3Set.add (vis, c), Queue.enqueue (q, c), c :: revOut, outCnt')
                end
            (* Approximate hex spacing in degrees, capped to a bounded seed grid *)
            val cellRadiusDeg = Math.sqrt avgCellAreaKm2 / 111.0
            val stepDeg = Real.max (1.0e~5, 0.5 * cellRadiusDeg)
            val dx = #maxX env - #minX env
            val dy = #maxY env - #minY env
            val maxGridSide = Int.min (64, Int.max (4, cap))
            fun clampSteps delta =
              let val ratio = delta / stepDeg
              in
                if ratio >= Real.fromInt maxGridSide then maxGridSide
                else Int.max (1, Real.ceil ratio)
              end
            val nx = clampSteps dx
            val ny = clampSteps dy
            fun addSeeds (ix, iy, vis, q, revOut, outCnt) =
              if iy > ny then (vis, q, revOut, outCnt)
              else if ix > nx then addSeeds (0, iy + 1, vis, q, revOut, outCnt)
              else
                let
                  val lon = #minX env + (Real.fromInt ix + 0.5) / Real.fromInt (nx + 1) * dx
                  val lat = #minY env + (Real.fromInt iy + 0.5) / Real.fromInt (ny + 1) * dy
                in
                  if lat < ~90.0 orelse lat > 90.0 then
                    addSeeds (ix + 1, iy, vis, q, revOut, outCnt)
                  else
                    let
                      val c = latLngToCell ({latDeg = lat, lonDeg = lon}, res)
                      val (v', q', r', n') = recordInside (c, vis, q, revOut, outCnt)
                    in
                      addSeeds (ix + 1, iy, v', q', r', n')
                    end
                end
            (* Also seed around polygon vertices and interior points so thin features are never missed *)
            val pts = G.toPoints geom
            fun seedCoord (pt : G.coord, (vis, q, revOut, outCnt)) =
              if not (G.isFiniteCoord pt) then (vis, q, revOut, outCnt)
              else
                let
                  val lat = if #y pt < ~90.0 then ~90.0 else if #y pt > 90.0 then 90.0 else #y pt
                  val c = latLngToCell ({latDeg = lat, lonDeg = #x pt}, res)
                  val (v1, q1, r1, n1) = recordInside (c, vis, q, revOut, outCnt)
                  val nbrs = cellNeighbors c
                in
                  List.foldl (fn ((_, nb), (vv, qq, rr, nn)) =>
                    recordInside (nb, vv, qq, rr, nn)) (v1, q1, r1, n1) nbrs
                end
            fun addPtSeeds (i, st) =
              if i >= Vector.length pts then st
              else addPtSeeds (i + 1, seedCoord (Vector.sub (pts, i), st))
            fun addInteriorSeeds (gm : G.geom, st) =
              case gm of
                G.Polygon (SOME p) =>
                  (case T.pointOnSurface (G.withSrid srid (G.polygon p)) of
                     SOME c => seedCoord (c, st)
                   | NONE => st)
              | G.MultiPolygon ps =>
                  Vector.foldl (fn (p, acc) =>
                    case T.pointOnSurface (G.withSrid srid (G.polygon p)) of
                      SOME c => seedCoord (c, acc)
                    | NONE => acc) st ps
              | G.GeometryCollection gs =>
                  Vector.foldl (fn (sub, acc) => addInteriorSeeds (sub, acc)) st gs
              | _ => st
            val st0 = addSeeds (0, 0, H3Set.empty, Queue.empty, [], 0)
            val st1 = addPtSeeds (0, st0)
            val (vis1, q1, rev1, cnt1) = addInteriorSeeds (#geom geom, st1)
            fun flood (q, vis, revOut, outCnt) =
              case Queue.dequeue q of
                NONE => Vector.fromList (List.rev revOut)
              | SOME (u, q') =>
                  let
                    val nbrs = cellNeighbors u
                    val (vis', q'', rev', cnt') = List.foldl (fn ((_, nb), (vv, qq, rr, nn)) =>
                      recordInside (nb, vv, qq, rr, nn)) (vis, q', revOut, outCnt) nbrs
                  in
                    flood (q'', vis', rev', cnt')
                  end
          in
            flood (q1, vis1, rev1, cnt1)
          end
    end

  fun polygonToCells (geom, res) = polygonToCellsWith L.defaults (geom, res)

  fun cellsToMultiPolygon (cells : t vector) : G.t =
    let
      val n = Vector.length cells
    in
      if n = 0 then G.withSrid (SOME 4326) (G.multiPolygon (Vector.fromList []))
      else
        let
          val c0 = Vector.sub (cells, 0)
          val _ = checkValidCell c0
          val res0 = getResolution c0
          fun buildSet (i, s) =
            if i >= n then s
            else
              let
                val c = Vector.sub (cells, i)
                val _ = checkValidCell c
                val _ =
                  if getResolution c <> res0 then
                    failCell "cellsToMultiPolygon requires all cells at the same resolution"
                  else ()
              in
                buildSet (i + 1, H3Set.add (s, c))
              end
          val cellSet = buildSet (0, H3Set.empty)
          (* Resolution-adaptive spherical matching tolerances so fine resolutions (res 13..15)
             and antimeridian/polar cells chain accurately without collapsing distinct vertices. *)
          val approxEdgeRad = 0.175 / Math.sqrt (pow7Real res0)
          val closeTolRad = 0.05 * approxEdgeRad
          val maxJoinTolRad = 0.25 * approxEdgeRad
          (* Collect directed boundary segments (p0, p1, s0, s1) where neighbor across edge is NOT in cellSet *)
          fun collectEdges (c, acc) =
            let
              val b = cellToBoundary c
              val bn = Vector.length b
              val nbrs = List.map #2 (cellNeighbors c)
              fun checkEdge (i, a) =
                if i >= bn then a
                else
                  let
                    val p0 = Vector.sub (b, i)
                    val p1 = Vector.sub (b, (i + 1) mod bn)
                    val s0 = S.fromLonLatDeg (#lonDeg p0, #latDeg p0)
                    val s1 = S.fromLonLatDeg (#lonDeg p1, #latDeg p1)
                    (* Spherical midpoint stays exact across +-180 deg and poles *)
                    val m = S.interpolate 0.5 (s0, s1)
                    fun bestNbr ([], best) = best
                      | bestNbr (nb :: nbs, best as (bd, _)) =
                          let
                            val cll = cellToLatLng nb
                            val d = S.angleRad (m, S.fromLonLatDeg (#lonDeg cll, #latDeg cll))
                          in
                            if d < bd then bestNbr (nbs, (d, SOME nb)) else bestNbr (nbs, best)
                          end
                  in
                    case bestNbr (nbrs, (100.0, NONE)) of
                      (_, SOME nb) =>
                        if H3Set.member (cellSet, nb) then checkEdge (i + 1, a)
                        else checkEdge (i + 1, (p0, p1, s0, s1) :: a)
                    | (_, NONE) => checkEdge (i + 1, (p0, p1, s0, s1) :: a)
                  end
            in
              checkEdge (0, acc)
            end
          val segs = H3Set.foldl collectEdges [] cellSet
          (* Chain segments into closed rings using spherical angle matching *)
          fun chainAll ([], rings) = List.rev rings
            | chainAll ((p0, p1, s0, s1) :: rest, rings) =
                let
                  fun extend (curEndS, remaining, revPts) =
                    if S.angleRad (curEndS, s0) <= closeTolRad then
                      (List.rev (p0 :: revPts), remaining)
                    else
                      let
                        fun pickBest ([], _, best) = best
                          | pickBest ((_, sp1, ss0, ss1) :: ss, idx, best as (bd, _, _, _)) =
                              let
                                val d = S.angleRad (ss0, curEndS)
                              in
                                if d < bd then pickBest (ss, idx + 1, (d, idx, sp1, ss1))
                                else pickBest (ss, idx + 1, best)
                              end
                      in
                        case pickBest (remaining, 0, (100.0, ~1, p0, s0)) of
                          (d, idx, sp1, ss1) =>
                            if idx < 0 orelse d > maxJoinTolRad then
                              (List.rev (p0 :: revPts), remaining)
                            else
                              let
                                fun dropAt (_, []) = []
                                  | dropAt (k, x :: xs) = if k = idx then xs else x :: dropAt (k + 1, xs)
                              in
                                extend (ss1, dropAt (0, remaining), sp1 :: revPts)
                              end
                      end
                  val (ringPts, rem') = extend (s1, rest, [p1, p0])
                  val coords = Vector.fromList (List.map (fn ll => G.xy (#lonDeg ll, #latDeg ll)) ringPts)
                in
                  if Vector.length coords >= 4 then
                    chainAll (rem', coords :: rings)
                  else
                    chainAll (rem', rings)
                end
          val rawRings = chainAll (segs, [])
          fun signedArea (r : G.coord vector) : real =
            let
              val rn = Vector.length r
              val p0 = Vector.sub (r, 0)
              fun unwrapLon (prevLon, lon) =
                let val d = lon - prevLon
                in
                  if d > 180.0 then lon - 360.0
                  else if d < ~180.0 then lon + 360.0
                  else lon
                end
              fun loop (i, prevX, acc) =
                if i >= rn - 1 then 0.5 * acc
                else
                  let
                    val a = Vector.sub (r, i)
                    val b = Vector.sub (r, i + 1)
                    val ax = prevX
                    val bx = unwrapLon (ax, #x b)
                  in
                    loop (i + 1, bx, acc + ((ax - #x p0) * (#y b - #y p0) - (bx - #x p0) * (#y a - #y p0)))
                  end
            in
              loop (0, #x p0, 0.0)
            end
          val outersWithArea =
            List.map (fn r => (r, signedArea r)) (List.filter (fn r => signedArea r >= 0.0) rawRings)
          val holesWithArea =
            List.map (fn r => (r, Real.abs (signedArea r))) (List.filter (fn r => signedArea r < 0.0) rawRings)
          fun pointInRing (c : G.coord, r : G.coord vector) : bool =
            let
              val rn = Vector.length r
              fun loop (i, inside) =
                if i >= rn - 1 then inside
                else
                  let
                    val a = Vector.sub (r, i)
                    val b = Vector.sub (r, i + 1)
                    val crossCond = (#y a > #y c) <> (#y b > #y c)
                  in
                    if crossCond andalso
                       #x c < (#x b - #x a) * (#y c - #y a) / (#y b - #y a) + #x a
                    then loop (i + 1, not inside)
                    else loop (i + 1, inside)
                  end
            in
              loop (0, false)
            end
          (* Assign each hole to the smallest-area containing outer ring. *)
          val nOuters = List.length outersWithArea
          val outerArr = Vector.fromList outersWithArea
          val holeBuckets = Array.array (nOuters, [] : G.coord vector list)
          val () = List.app (fn (h, hArea) =>
            let
              val probe = Vector.sub (h, 0)
              fun findOwner (i, bestIdx, bestArea) =
                if i >= nOuters then bestIdx
                else
                  let val (ext, eArea) = Vector.sub (outerArr, i)
                  in
                    if eArea > hArea andalso eArea < bestArea andalso pointInRing (probe, ext) then
                      findOwner (i + 1, i, eArea)
                    else findOwner (i + 1, bestIdx, bestArea)
                  end
              val owner = findOwner (0, ~1, Real.posInf)
            in
              if owner >= 0 then
                Array.update (holeBuckets, owner, h :: Array.sub (holeBuckets, owner))
              else ()
            end) holesWithArea
          val polys =
            Vector.tabulate (nOuters, fn i =>
              {exterior = #1 (Vector.sub (outerArr, i)),
               holes = Vector.fromList (List.rev (Array.sub (holeBuckets, i)))})
        in
          G.withSrid (SOME 4326) (G.multiPolygon polys)
        end
    end

  (* ---- Directed edges ---- *)

  fun areNeighborCells (a : t, b : t) : bool =
    let
      val _ = checkValidCell a
      val _ = checkValidCell b
    in
      if a = b orelse getResolution a <> getResolution b then false
      else List.exists (fn (_, nb) => nb = b) (cellNeighbors a)
    end

  fun cellsToDirectedEdge (origin : t, dest : t) : t =
    let
      val _ = checkValidCell origin
      val _ = checkValidCell dest
      val _ =
        if getResolution origin <> getResolution dest then
          failCell "cellsToDirectedEdge requires cells at the same resolution"
        else ()
      val nbrs = cellNeighbors origin
    in
      case List.find (fn (_, nb) => nb = dest) nbrs of
        SOME (dir, _) => setReserved (setMode (origin, modeDirEdge), dir)
      | NONE => failCell "cellsToDirectedEdge: cells are not neighbors"
    end

  fun getDirectedEdgeOrigin (edge : t) : t =
    if isValidDirectedEdge edge then setReserved (setMode (edge, modeCell), 0)
    else failCell ("invalid H3 directed edge: 0x" ^ Word64.fmt StringCvt.HEX edge)

  fun getDirectedEdgeDestination (edge : t) : t =
    let
      val origin = getDirectedEdgeOrigin edge
      val dir = getReserved edge
      val nbrs = cellNeighbors origin
    in
      case List.find (fn (d, _) => d = dir) nbrs of
        SOME (_, nb) => nb
      | NONE => failCell "invalid directed edge direction"
    end

  fun directedEdgeToCells (edge : t) : t * t =
    (getDirectedEdgeOrigin edge, getDirectedEdgeDestination edge)

  fun originToDirectedEdges (origin : t) : t vector =
    let
      val _ = checkValidCell origin
      val dirs = if isPentagon origin then [2, 3, 4, 5, 6] else [1, 2, 3, 4, 5, 6]
    in
      Vector.fromList (List.map (fn d => setReserved (setMode (origin, modeDirEdge), d)) dirs)
    end

  fun directedEdgeToBoundary (edge : t) : lat_lng vector =
    let
      val (orig, dest) = directedEdgeToCells edge
      val b = cellToBoundary orig
      val n = Vector.length b
      val destCenter = cellToLatLng dest
      val dc = S.fromLonLatDeg (#lonDeg destCenter, #latDeg destCenter)
      fun bestEdge (i, bestIdx, bestDist) =
        if i >= n then
          Vector.fromList [Vector.sub (b, bestIdx), Vector.sub (b, (bestIdx + 1) mod n)]
        else
          let
            val p0 = Vector.sub (b, i)
            val p1 = Vector.sub (b, (i + 1) mod n)
            val s0 = S.fromLonLatDeg (#lonDeg p0, #latDeg p0)
            val s1 = S.fromLonLatDeg (#lonDeg p1, #latDeg p1)
            val mid = S.interpolate 0.5 (s0, s1)
            val d = S.angleRad (mid, dc)
          in
            if d < bestDist then bestEdge (i + 1, i, d)
            else bestEdge (i + 1, bestIdx, bestDist)
          end
    in
      bestEdge (0, 0, 100.0)
    end

  (* ---- Vertices ---- *)

  fun cellToVertex (cell : t, vertexNum : int) : t =
    cellToVertexRaw (cell, vertexNum)

  fun cellToVertexes (cell : t) : t vector =
    let
      val _ = checkValidCell cell
      val n = if isPentagon cell then 5 else 6
    in
      Vector.tabulate (n, fn i => cellToVertexRaw (cell, i))
    end

  fun vertexToLatLng (v : t) : lat_lng =
    if not (isValidVertex v) then
      failCell ("invalid H3 vertex: 0x" ^ Word64.fmt StringCvt.HEX v)
    else
      let
        val owner = setReserved (setMode (v, modeCell), 0)
        val ov = getReserved v
      in
        Vector.sub (cellToBoundary owner, ov)
      end
end
