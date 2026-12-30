(* ISO WKB, PostGIS EWKB, and OGC GeoPackage StandardBinary WKB codec (docs/plans/lib/gis.md, M3).

   Implements: WKB *)
structure Wkb :> WKB =
struct
  structure G = GeoGeom
  structure BR = ByteReader
  structure BB = ByteBuf

  datatype byte_order = datatype Binary.order

  type decode_options = {
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option
  }

  type gpkg_decoded = {
    srid : int,
    envelope : G.bbox option,
    zRange : (real * real) option,
    mRange : (real * real) option,
    empty : bool,
    geom : G.t
  }

  val defaultDecodeOptions : decode_options = {
    limits = GisLimits.defaults,
    arcSegments = 16,
    arcTolerance = NONE
  }

  type state = {
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option,
    coords : int ref,
    rings : int ref,
    parts : int ref
  }

  fun mkState (opts : decode_options) : state = {
    limits = #limits opts,
    arcSegments = Int.max (1, #arcSegments opts),
    arcTolerance = #arcTolerance opts,
    coords = ref 0,
    rings = ref 0,
    parts = ref 0
  }

  fun bumpCoords (st : state, n) =
    let
      val cur = !(#coords st)
      val cap = #maxCoords (#limits st)
    in
      if n < 0 then
        GisLimits.checkCoords (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxCoords limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkCoords (#limits st, cur + n);
         #coords st := cur + n)
    end

  fun bumpRings (st : state, n) =
    let
      val cur = !(#rings st)
      val cap = #maxRings (#limits st)
    in
      if n < 0 then
        GisLimits.checkRings (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxRings limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkRings (#limits st, cur + n);
         #rings st := cur + n)
    end

  fun bumpParts (st : state, n) =
    let
      val cur = !(#parts st)
      val cap = #maxParts (#limits st)
    in
      if n < 0 then
        GisLimits.checkParts (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxParts limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkParts (#limits st, cur + n);
         #parts st := cur + n)
    end

  fun readOrder r =
    let
      val (b, r1) = BR.readU8 r
    in
      case b of
        0 => (BigEndian, r1)
      | 1 => (LittleEndian, r1)
      | _ => GisError.failDetail (GisError.InvalidWkb, "invalid WKB byte order", Int.toString b)
    end

  fun readU32 ord r =
    case ord of
      BigEndian => BR.readU32BE r
    | LittleEndian => BR.readU32LE r

  fun readI32 ord r =
    let val (w, r1) = readU32 ord r
    in (Int32.toInt (Binary.word32ToInt32 w), r1) end

  fun readF64 ord r =
    case ord of
      BigEndian => BR.readF64BE r
    | LittleEndian => BR.readF64LE r

  fun readCheckedCount (st : state, ord : byte_order, r : BR.t,
                        minBytesPerElem : int, cap : int, what : string) : int * BR.t =
    let
      val (w, r1) = readU32 ord r
      val n =
        case Binary.u32ToInt w of
          SOME i => i
        | NONE => GisError.failDetail (GisError.LimitExceeded, what ^ " count exceeds integer range", Word32.toString w)
      val _ =
        if n < 0 orelse n > cap then
          GisError.failDetail (GisError.LimitExceeded, what ^ " count exceeds limit",
            Int.toString n ^ " > " ^ Int.toString cap)
        else ()
      val rem = BR.remaining r1
      val maxFit = rem div minBytesPerElem
      val _ =
        if n > maxFit then
          GisError.failDetail (GisError.InvalidWkb, "truncated WKB: insufficient bytes for " ^ what,
            "count=" ^ Int.toString n ^ ", remaining=" ^ Int.toString rem)
        else ()
    in
      (n, r1)
    end

  fun readCoord (ord : byte_order, d : G.dim, r : BR.t) : G.coord * BR.t =
    let
      val (x, r1) = readF64 ord r
      val (y, r2) = readF64 ord r1
      val (z, r3) =
        if G.hasZ d then
          let val (zv, rz) = readF64 ord r2 in (SOME zv, rz) end
        else (NONE, r2)
      val (m, r4) =
        if G.hasM d then
          let val (mv, rm) = readF64 ord r3 in (SOME mv, rm) end
        else (NONE, r3)
    in
      ({x = x, y = y, z = z, m = m}, r4)
    end

  fun readCoordArray (st : state, ord : byte_order, d : G.dim, r : BR.t, what : string)
      : G.coord vector * BR.t =
    let
      val elemBytes = G.dimComponents d * 8
      val cap = #maxCoords (#limits st) - !(#coords st)
      val (n, r1) = readCheckedCount (st, ord, r, elemBytes, cap, what)
      val _ = bumpCoords (st, n)
      fun loop (i, curR, acc) =
        if i >= n then (Vector.fromList (List.rev acc), curR)
        else
          let val (c, nextR) = readCoord (ord, d, curR)
          in loop (i + 1, nextR, c :: acc) end
    in
      loop (0, r1, [])
    end

  fun decodeHeaderType (typeWord : Word32.word) : int * G.dim * bool =
    let
      val ewkbZ = Word32.andb (typeWord, 0wx80000000) <> 0w0
      val ewkbM = Word32.andb (typeWord, 0wx40000000) <> 0w0
      val hasSrid = Word32.andb (typeWord, 0wx20000000) <> 0w0
      val rawLow = Word32.andb (typeWord, 0wx1FFFFFFF)
      val lowInt =
        case Binary.u32ToInt rawLow of
          SOME i => i
        | NONE => GisError.fail (GisError.InvalidWkb, "unsupported WKB geometry type")
      val baseType = lowInt mod 1000
      val isoDimCode = lowInt div 1000
      val isoZ = isoDimCode = 1 orelse isoDimCode = 3
      val isoM = isoDimCode = 2 orelse isoDimCode = 3
      val _ =
        if isoDimCode < 0 orelse isoDimCode > 3 then
          GisError.failDetail (GisError.InvalidWkb, "invalid WKB dimension modifier", Int.toString lowInt)
        else ()
      val d =
        case (ewkbZ orelse isoZ, ewkbM orelse isoM) of
          (false, false) => G.XY
        | (true, false) => G.XYZ
        | (false, true) => G.XYM
        | (true, true) => G.XYZM
    in
      (baseType, d, hasSrid)
    end

  fun joinDim (d1, d2) =
    case (G.hasZ d1 orelse G.hasZ d2, G.hasM d1 orelse G.hasM d2) of
      (false, false) => G.XY
    | (true, false) => G.XYZ
    | (false, true) => G.XYM
    | (true, true) => G.XYZM

  fun stitchCurveParts (parts : G.coord vector list) : G.coord vector =
    let
      fun appendPart (v, acc) =
        let
          val n = Vector.length v
          fun pushFrom i a =
            if i >= n then a
            else pushFrom (i + 1) (Vector.sub (v, i) :: a)
        in
          case (acc, n) of
            (_, 0) => acc
          | ([], _) => pushFrom 0 acc
          | (prev :: _, _) =>
              if G.coordApproxEqual 1.0e~12 (prev, Vector.sub (v, 0)) then
                pushFrom 1 acc
              else
                pushFrom 0 acc
        end
    in
      Vector.fromList (List.rev (List.foldl appendPart [] parts))
    end

  fun linearizeCircularPts (st : state, pts : G.coord vector) : G.coord vector =
    let
      val n = Vector.length pts
    in
      if n = 0 then pts
      else if n < 3 orelse (n - 1) mod 2 <> 0 then
        GisError.fail (GisError.InvalidWkb, "WKB CircularString requires 2k + 1 >= 3 points")
      else
        let
          val numArcs = (n - 1) div 2
          fun build i acc =
            if i >= numArcs then stitchCurveParts (List.rev acc)
            else
              let
                val arc = G.linearizeArc {
                  p0 = Vector.sub (pts, 2 * i),
                  p1 = Vector.sub (pts, 2 * i + 1),
                  p2 = Vector.sub (pts, 2 * i + 2),
                  segmentsPerQuadrant = #arcSegments st,
                  tolerance = #arcTolerance st
                }
                val added = Int.max (0, Vector.length arc - (if i = 0 then 3 else 2))
                val _ = if added > 0 then bumpCoords (st, added) else ()
              in
                build (i + 1) (arc :: acc)
              end
        in
          build 0 []
        end
    end

  fun closeRingIfNeeded (st : state, ring : G.coord vector) : G.coord vector =
    let
      val n = Vector.length ring
    in
      if n < 2 then ring
      else if G.coordApproxEqual 1.0e~12 (Vector.sub (ring, 0), Vector.sub (ring, n - 1)) then ring
      else
        (bumpCoords (st, 1);
         Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (ring, i) else Vector.sub (ring, 0)))
    end

  fun decodeWkbBody (st : state, depth : int, r : BR.t) : (G.geom * G.dim * int option * int) * BR.t =
    let
      val _ = GisLimits.checkDepth (#limits st, depth)
      val (ord, r1) = readOrder r
      val (typeWord, r2) = readU32 ord r1
      val (baseType, d, hasSrid) = decodeHeaderType typeWord
      val (srid, r3) =
        if hasSrid then
          let val (s, rs) = readI32 ord r2 in (SOME s, rs) end
        else (NONE, r2)

      fun readSubParts (curR, expectedTypes : int list option, what : string) =
        let
          val cap = #maxParts (#limits st) - !(#parts st)
          val (n, rNext) = readCheckedCount (st, ord, curR, 5, cap, what)
          val _ = bumpParts (st, n)
          fun loop (i, cr, acc, dAcc, sAcc) =
            if i >= n then (List.rev acc, dAcc, sAcc, cr)
            else
              let
                val ((subG, subD, subS, subBase), nr) = decodeWkbBody (st, depth + 1, cr)
                val _ =
                  case expectedTypes of
                    NONE => ()
                  | SOME allowed =>
                      if List.exists (fn t => t = subBase) allowed then ()
                      else GisError.failDetail (GisError.InvalidWkb,
                        "unexpected child geometry type in " ^ what, Int.toString subBase)
                val nextS = case sAcc of SOME _ => sAcc | NONE => subS
              in
                loop (i + 1, nr, subG :: acc, joinDim (dAcc, subD), nextS)
              end
        in
          loop (0, rNext, [], d, srid)
        end

      fun readLinearRing (curR, what) =
        (bumpRings (st, 1); readCoordArray (st, ord, d, curR, what))

      fun readPolygonRings curR =
        let
          val cap = #maxRings (#limits st) - !(#rings st)
          val (numRings, rNext) = readCheckedCount (st, ord, curR, 4, cap, "polygon rings")
        in
          if numRings = 0 then (NONE, rNext)
          else
            let
              val (ext, rAfterExt) = readLinearRing (rNext, "exterior ring")
              fun loopHoles (i, cr, acc) =
                if i >= numRings - 1 then
                  (SOME {exterior = ext, holes = Vector.fromList (List.rev acc)}, cr)
                else
                  let val (h, nh) = readLinearRing (cr, "hole ring")
                  in loopHoles (i + 1, nh, h :: acc) end
            in
              loopHoles (0, rAfterExt, [])
            end
        end

      fun extractLineCoords (G.LineString cs) = cs
        | extractLineCoords _ = GisError.fail (GisError.InvalidWkb, "expected linear curve child")

      fun extractPoly (G.Polygon pOpt) = pOpt
        | extractPoly _ = GisError.fail (GisError.InvalidWkb, "expected polygon child")
    in
      case baseType of
        1 => (* Point *)
          let
            val _ = bumpCoords (st, 1)
            val (c, r4) = readCoord (ord, d, r3)
            val g =
              if Real.isNan (#x c) andalso Real.isNan (#y c) then G.Point NONE
              else G.Point (SOME c)
          in
            ((g, d, srid, baseType), r4)
          end
      | 2 => (* LineString *)
          let val (cs, r4) = readCoordArray (st, ord, d, r3, "LineString points")
          in ((G.LineString cs, d, srid, baseType), r4) end
      | 3 => (* Polygon *)
          let val (pOpt, r4) = readPolygonRings r3
          in ((G.Polygon pOpt, d, srid, baseType), r4) end
      | 4 => (* MultiPoint *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [1], "MultiPoint")
            val pts =
              List.foldr (fn (sub, acc) =>
                case sub of
                  G.Point (SOME c) => c :: acc
                | G.Point NONE => acc
                | _ => GisError.fail (GisError.InvalidWkb, "non-Point inside MultiPoint")) [] subs
          in
            ((G.MultiPoint (Vector.fromList pts), dOut, sOut, baseType), r4)
          end
      | 5 => (* MultiLineString *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [2], "MultiLineString")
            val lines = Vector.fromList (List.map extractLineCoords subs)
          in
            ((G.MultiLineString lines, dOut, sOut, baseType), r4)
          end
      | 6 => (* MultiPolygon *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [3], "MultiPolygon")
            val polys =
              List.foldr (fn (sub, acc) =>
                case extractPoly sub of
                  NONE => acc
                | SOME p => p :: acc) [] subs
          in
            ((G.MultiPolygon (Vector.fromList polys), dOut, sOut, baseType), r4)
          end
      | 7 => (* GeometryCollection *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, NONE, "GeometryCollection")
          in
            ((G.GeometryCollection (Vector.fromList subs), dOut, sOut, baseType), r4)
          end
      | 8 => (* CircularString *)
          let val (cs, r4) = readCoordArray (st, ord, d, r3, "CircularString points")
          in ((G.LineString (linearizeCircularPts (st, cs)), d, srid, baseType), r4) end
      | 9 => (* CompoundCurve *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [2, 8], "CompoundCurve")
            val parts = List.map extractLineCoords subs
          in
            ((G.LineString (stitchCurveParts parts), dOut, sOut, baseType), r4)
          end
      | 10 => (* CurvePolygon *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [2, 8, 9], "CurvePolygon")
            val _ = bumpRings (st, List.length subs)
            val rings = List.map (fn sub => closeRingIfNeeded (st, extractLineCoords sub)) subs
            val pOpt =
              case rings of
                [] => NONE
              | ext :: hs => SOME {exterior = ext, holes = Vector.fromList hs}
          in
            ((G.Polygon pOpt, dOut, sOut, baseType), r4)
          end
      | 11 => (* MultiCurve *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [2, 8, 9], "MultiCurve")
            val lines = Vector.fromList (List.map extractLineCoords subs)
          in
            ((G.MultiLineString lines, dOut, sOut, baseType), r4)
          end
      | 12 => (* MultiSurface *)
          let
            val (subs, dOut, sOut, r4) = readSubParts (r3, SOME [3, 10], "MultiSurface")
            val polys =
              List.foldr (fn (sub, acc) =>
                case extractPoly sub of
                  NONE => acc
                | SOME p => p :: acc) [] subs
          in
            ((G.MultiPolygon (Vector.fromList polys), dOut, sOut, baseType), r4)
          end
      | _ => GisError.failDetail (GisError.InvalidWkb, "unsupported WKB geometry type", Int.toString baseType)
    end

  fun isGeoPackageHeader (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Word8Vector.sub (v, 0) = 0wx47 (* 'G' *)
    andalso Word8Vector.sub (v, 1) = 0wx50 (* 'P' *)

  fun decodeGeoPackageWith (opts : decode_options) (v : Word8Vector.vector) : gpkg_decoded =
    let
      val _ = GisLimits.validate (#limits opts)
      val _ = GisLimits.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length v))
      val st = mkState opts
      val r0 = BR.fromVector v
    in
      (let
         val (b0, r1) = BR.readU8 r0
         val (b1, r2) = BR.readU8 r1
         val _ =
           if b0 <> 0x47 orelse b1 <> 0x50 then
             GisError.fail (GisError.InvalidWkb, "missing GeoPackage 'GP' magic")
           else ()
         val (ver, r3) = BR.readU8 r2
         val _ =
           if ver <> 0 then
             GisError.failDetail (GisError.InvalidWkb, "unsupported GeoPackage WKB version", Int.toString ver)
           else ()
         val (flags, r4) = BR.readU8 r3
         val _ =
           if (flags div 64) <> 0 then
             GisError.fail (GisError.InvalidWkb, "non-zero reserved bits in GeoPackage flags")
           else ()
         val ord = if (flags mod 2) = 1 then LittleEndian else BigEndian
         val envType = (flags div 2) mod 8
         val isEmptyFlag = ((flags div 16) mod 2) = 1
         val (srsId, r5) = readI32 ord r4
         val (env, zr, mr, r6) =
           case envType of
             0 => (NONE, NONE, NONE, r5)
           | 1 =>
               let
                 val (minX, a1) = readF64 ord r5
                 val (maxX, a2) = readF64 ord a1
                 val (minY, a3) = readF64 ord a2
                 val (maxY, a4) = readF64 ord a3
               in
                 (SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}, NONE, NONE, a4)
               end
           | 2 =>
               let
                 val (minX, a1) = readF64 ord r5
                 val (maxX, a2) = readF64 ord a1
                 val (minY, a3) = readF64 ord a2
                 val (maxY, a4) = readF64 ord a3
                 val (minZ, a5) = readF64 ord a4
                 val (maxZ, a6) = readF64 ord a5
               in
                 (SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}, SOME (minZ, maxZ), NONE, a6)
               end
           | 3 =>
               let
                 val (minX, a1) = readF64 ord r5
                 val (maxX, a2) = readF64 ord a1
                 val (minY, a3) = readF64 ord a2
                 val (maxY, a4) = readF64 ord a3
                 val (minM, a5) = readF64 ord a4
                 val (maxM, a6) = readF64 ord a5
               in
                 (SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}, NONE, SOME (minM, maxM), a6)
               end
           | 4 =>
               let
                 val (minX, a1) = readF64 ord r5
                 val (maxX, a2) = readF64 ord a1
                 val (minY, a3) = readF64 ord a2
                 val (maxY, a4) = readF64 ord a3
                 val (minZ, a5) = readF64 ord a4
                 val (maxZ, a6) = readF64 ord a5
                 val (minM, a7) = readF64 ord a6
                 val (maxM, a8) = readF64 ord a7
               in
                 (SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY},
                  SOME (minZ, maxZ), SOME (minM, maxM), a8)
               end
           | _ => GisError.failDetail (GisError.InvalidWkb, "invalid GeoPackage envelope indicator", Int.toString envType)
         val ((geom, dim, wkbSrid, _), r7) = decodeWkbBody (st, 1, r6)
         val _ =
           if not (BR.isEmpty r7) then
             GisError.fail (GisError.InvalidWkb, "unexpected trailing bytes after GeoPackage WKB")
           else ()
         val finalSrid =
           case wkbSrid of
             SOME s => SOME s
           | NONE => if srsId > 0 then SOME srsId else NONE
       in
         {srid = srsId,
          envelope = env,
          zRange = zr,
          mRange = mr,
          empty = isEmptyFlag orelse G.geomIsEmpty geom,
          geom = {srid = finalSrid, dim = dim, geom = geom}}
       end)
      handle BR.Truncated {offset, wanted, remaining} =>
        GisError.failDetail (GisError.InvalidWkb, "truncated GeoPackage WKB",
          "offset=" ^ Int.toString offset ^ ", wanted=" ^ Int.toString wanted ^ ", remaining=" ^ Int.toString remaining)
    end

  fun decodeGeoPackage v = decodeGeoPackageWith defaultDecodeOptions v

  fun decodeWith (opts : decode_options) (v : Word8Vector.vector) : G.t =
    if isGeoPackageHeader v then
      #geom (decodeGeoPackageWith opts v)
    else
      let
        val _ = GisLimits.validate (#limits opts)
        val _ = GisLimits.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length v))
        val st = mkState opts
        val r0 = BR.fromVector v
      in
        (let
           val ((geom, dim, srid, _), r1) = decodeWkbBody (st, 1, r0)
           val _ =
             if not (BR.isEmpty r1) then
               GisError.fail (GisError.InvalidWkb, "unexpected trailing bytes after WKB")
             else ()
         in
           {srid = srid, dim = dim, geom = geom}
         end)
        handle BR.Truncated {offset, wanted, remaining} =>
          GisError.failDetail (GisError.InvalidWkb, "truncated WKB",
            "offset=" ^ Int.toString offset ^ ", wanted=" ^ Int.toString wanted ^ ", remaining=" ^ Int.toString remaining)
      end

  fun decode v = decodeWith defaultDecodeOptions v

  (* ---- Encoding ---- *)

  val nanVal : real = Real.posInf - Real.posInf

  fun writeOrder (buf, ord) =
    BB.pushByte (buf, case ord of BigEndian => 0wx00 | LittleEndian => 0wx01)

  fun sridToInt32 (s : int) : Int32.int =
    Int32.fromInt s
    handle Overflow =>
      GisError.failDetail (GisError.InvalidWkb, "SRID out of 32-bit signed integer range", Int.toString s)

  fun writeTypeHeader (buf, ord : byte_order, baseType : int, d : G.dim,
                       ewkb : bool, sridOpt : int option) =
    let
      val w =
        if ewkb then
          let
            val zFlag = if G.hasZ d then 0wx80000000 else 0w0
            val mFlag = if G.hasM d then 0wx40000000 else 0w0
            val sFlag = case sridOpt of SOME _ => 0wx20000000 | NONE => 0w0
          in
            Word32.orb (Word32.fromInt baseType, Word32.orb (zFlag, Word32.orb (mFlag, sFlag)))
          end
        else
          let
            val offset =
              case d of
                G.XY => 0
              | G.XYZ => 1000
              | G.XYM => 2000
              | G.XYZM => 3000
          in
            Word32.fromInt (baseType + offset)
          end
    in
      BB.pushU32 ord (buf, w);
      case (ewkb, sridOpt) of
        (true, SOME s) => BB.pushU32 ord (buf, Binary.int32ToWord32 (sridToInt32 s))
      | _ => ()
    end

  fun writeCoord (buf, ord : byte_order, d : G.dim, c : G.coord) =
    (BB.pushF64 ord (buf, #x c);
     BB.pushF64 ord (buf, #y c);
     if G.hasZ d then BB.pushF64 ord (buf, Option.getOpt (#z c, 0.0)) else ();
     if G.hasM d then BB.pushF64 ord (buf, Option.getOpt (#m c, 0.0)) else ())

  fun writeNanCoord (buf, ord : byte_order, d : G.dim) =
    (BB.pushF64 ord (buf, nanVal);
     BB.pushF64 ord (buf, nanVal);
     if G.hasZ d then BB.pushF64 ord (buf, nanVal) else ();
     if G.hasM d then BB.pushF64 ord (buf, nanVal) else ())

  fun writeCoordVec (buf, ord, d, cs : G.coord vector) =
    (BB.pushU32 ord (buf, Word32.fromInt (Vector.length cs));
     Vector.app (fn c => writeCoord (buf, ord, d, c)) cs)

  fun writePolyRings (buf, ord, d, pOpt) =
    case pOpt of
      NONE => BB.pushU32 ord (buf, 0w0)
    | SOME {exterior, holes} =>
        (BB.pushU32 ord (buf, Word32.fromInt (1 + Vector.length holes));
         writeCoordVec (buf, ord, d, exterior);
         Vector.app (fn h => writeCoordVec (buf, ord, d, h)) holes)

  fun encodeGeomInto (buf, ord : byte_order, ewkb : bool, sridOpt : int option, d : G.dim, g : G.geom) =
    (writeOrder (buf, ord);
     case g of
       G.Point NONE =>
         (writeTypeHeader (buf, ord, 1, d, ewkb, sridOpt);
          writeNanCoord (buf, ord, d))
     | G.Point (SOME c) =>
         (writeTypeHeader (buf, ord, 1, d, ewkb, sridOpt);
          writeCoord (buf, ord, d, c))
     | G.LineString cs =>
         (writeTypeHeader (buf, ord, 2, d, ewkb, sridOpt);
          writeCoordVec (buf, ord, d, cs))
     | G.Polygon pOpt =>
         (writeTypeHeader (buf, ord, 3, d, ewkb, sridOpt);
          writePolyRings (buf, ord, d, pOpt))
     | G.MultiPoint cs =>
         (writeTypeHeader (buf, ord, 4, d, ewkb, sridOpt);
          BB.pushU32 ord (buf, Word32.fromInt (Vector.length cs));
          Vector.app (fn c => encodeGeomInto (buf, ord, ewkb, NONE, d, G.Point (SOME c))) cs)
     | G.MultiLineString ls =>
         (writeTypeHeader (buf, ord, 5, d, ewkb, sridOpt);
          BB.pushU32 ord (buf, Word32.fromInt (Vector.length ls));
          Vector.app (fn cs => encodeGeomInto (buf, ord, ewkb, NONE, d, G.LineString cs)) ls)
     | G.MultiPolygon ps =>
         (writeTypeHeader (buf, ord, 6, d, ewkb, sridOpt);
          BB.pushU32 ord (buf, Word32.fromInt (Vector.length ps));
          Vector.app (fn p => encodeGeomInto (buf, ord, ewkb, NONE, d, G.Polygon (SOME p))) ps)
     | G.GeometryCollection gs =>
         (writeTypeHeader (buf, ord, 7, d, ewkb, sridOpt);
          BB.pushU32 ord (buf, Word32.fromInt (Vector.length gs));
          Vector.app (fn sub => encodeGeomInto (buf, ord, ewkb, NONE, d, sub)) gs))

  fun encodeIso ord (g : G.t) : Word8Vector.vector =
    let
      val buf = BB.new 64
    in
      encodeGeomInto (buf, ord, false, NONE, #dim g, #geom g);
      BB.toVector buf
    end

  fun encodeEwkb ord (g : G.t) : Word8Vector.vector =
    let
      val buf = BB.new 64
    in
      encodeGeomInto (buf, ord, true, #srid g, #dim g, #geom g);
      BB.toVector buf
    end

  fun encode (g : G.t) : Word8Vector.vector =
    case #srid g of
      SOME _ => encodeEwkb LittleEndian g
    | NONE => encodeIso LittleEndian g

  fun zmRanges (g : G.t) : (real * real) option * (real * real) option =
    let
      val pts = G.toPoints g
      val wantZ = G.hasZ (#dim g)
      val wantM = G.hasM (#dim g)
      fun accRange (NONE, x) = if Real.isFinite x then SOME (x, x) else NONE
        | accRange (SOME (lo, hi), x) =
            if Real.isFinite x then SOME (Real.min (lo, x), Real.max (hi, x)) else SOME (lo, hi)
    in
      Vector.foldl (fn (c, (zr, mr)) =>
        let
          val zr1 = if wantZ then accRange (zr, Option.getOpt (#z c, 0.0)) else NONE
          val mr1 = if wantM then accRange (mr, Option.getOpt (#m c, 0.0)) else NONE
        in
          (zr1, mr1)
        end) (NONE, NONE) pts
    end

  fun encodeGeoPackage {order, includeEnvelope} (g : G.t) : Word8Vector.vector =
    let
      val buf = BB.new 128
      val isEmpty = G.isEmpty g
      val envOpt = if includeEnvelope andalso not isEmpty then G.envelope g else NONE
      val (zrOpt, mrOpt) = if includeEnvelope andalso not isEmpty then zmRanges g else (NONE, NONE)
      val envType =
        case envOpt of
          NONE => 0
        | SOME _ =>
            (case (isSome zrOpt, isSome mrOpt) of
               (false, false) => 1
             | (true, false) => 2
             | (false, true) => 3
             | (true, true) => 4)
      val ordBit = case order of LittleEndian => 1 | BigEndian => 0
      val emptyBit = if isEmpty then 16 else 0
      val flags = ordBit + 2 * envType + emptyBit
      val srsId = sridToInt32 (Option.getOpt (#srid g, 0))
    in
      BB.pushByte (buf, 0wx47); (* 'G' *)
      BB.pushByte (buf, 0wx50); (* 'P' *)
      BB.pushByte (buf, 0wx00); (* version 0 *)
      BB.pushIntByte (buf, flags);
      BB.pushU32 order (buf, Binary.int32ToWord32 srsId);
      (case envOpt of
         NONE => ()
       | SOME {minX, minY, maxX, maxY} =>
           (BB.pushF64 order (buf, minX);
            BB.pushF64 order (buf, maxX);
            BB.pushF64 order (buf, minY);
            BB.pushF64 order (buf, maxY);
            (case zrOpt of
               NONE => ()
             | SOME (minZ, maxZ) => (BB.pushF64 order (buf, minZ); BB.pushF64 order (buf, maxZ)));
            (case mrOpt of
               NONE => ()
             | SOME (minM, maxM) => (BB.pushF64 order (buf, minM); BB.pushF64 order (buf, maxM)))));
      encodeGeomInto (buf, order, false, NONE, #dim g, #geom g);
      BB.toVector buf
    end
end
