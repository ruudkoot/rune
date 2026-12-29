(* Mapbox Vector Tiles (MVT) v2.1 encoder, decoder, and tile feature clipper
   (docs/plans/lib/gis.md, M11).

   Implements: MVT *)
structure Mvt :> MVT =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure Ov = GeoOverlay
  structure V = GeoValid
  structure PW = GisProtoWire

  datatype prop_value =
      StringVal of string
    | FloatVal of real
    | DoubleVal of real
    | IntVal of IntInf.int
    | UintVal of IntInf.int
    | SintVal of IntInf.int
    | BoolVal of bool

  datatype geom_type =
      UnknownGeom
    | PointGeom
    | LineStringGeom
    | PolygonGeom

  datatype geometry =
      UnknownData of (int * int) vector
    | Points of (int * int) vector
    | Lines of (int * int) vector vector
    | Polygons of {exterior : (int * int) vector, holes : (int * int) vector vector} vector

  type feature = {
    id : IntInf.int option,
    tags : (string * prop_value) list,
    geomType : geom_type,
    geometry : geometry
  }

  type layer = {
    version : int,
    name : string,
    extent : int,
    features : feature list
  }

  type tile = {
    layers : layer list
  }

  type decode_options = {
    limits : L.limits
  }

  type encode_options = {
    extent : int,
    buffer : int,
    simplifyTolerance : real option,
    version : int
  }

  val defaultDecodeOptions : decode_options = {
    limits = L.defaults
  }

  val defaultEncodeOptions : encode_options = {
    extent = 4096,
    buffer = 64,
    simplifyTolerance = SOME 0.5,
    version = 2
  }

  val emptyTile : tile = {layers = []}

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun propValueEqual (a : prop_value, b : prop_value) : bool =
    case (a, b) of
      (StringVal x, StringVal y) => x = y
    | (FloatVal x, FloatVal y) => Real.== (x, y)
    | (DoubleVal x, DoubleVal y) => Real.== (x, y)
    | (IntVal x, IntVal y) => x = y
    | (UintVal x, UintVal y) => x = y
    | (SintVal x, SintVal y) => x = y
    | (BoolVal x, BoolVal y) => x = y
    | _ => false

  fun shoelace2 (ring : (int * int) vector) : IntInf.int =
    let
      val n = Vector.length ring
      fun loop (i, acc) =
        if i >= n - 1 then acc
        else
          let
            val (x0, y0) = Vector.sub (ring, i)
            val (x1, y1) = Vector.sub (ring, i + 1)
            val term =
              IntInf.fromInt x0 * IntInf.fromInt y1 -
              IntInf.fromInt x1 * IntInf.fromInt y0
          in
            loop (i + 1, acc + term)
          end
    in
      if n < 3 then IntInf.fromInt 0 else loop (0, IntInf.fromInt 0)
    end

  fun ensureClosedTileRing (ring : (int * int) vector) : (int * int) vector =
    let val n = Vector.length ring in
      if n = 0 then ring
      else
        let
          val p0 = Vector.sub (ring, 0)
          val pn = Vector.sub (ring, n - 1)
        in
          if p0 = pn then ring
          else Vector.tabulate (n + 1, fn i => if i = n then p0 else Vector.sub (ring, i))
        end
    end

  (* ---- Decoding ---- *)

  fun decodeValue (lim : L.limits, cur : PW.cursor) : prop_value =
    let
      fun loop (c, vOpt) =
        case PW.readTag lim c of
          NONE =>
            (case vOpt of
               SOME v => v
             | NONE => failFmt "MVT Value message has no field set")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Value.string_value"
            else let val (s, c2) = PW.readString lim c1 in loop (c2, SOME (StringVal s)) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireFixed32 then failFmt "invalid MVT Value.float_value"
            else let val (f, c2) = PW.readFloat32 c1 in loop (c2, SOME (FloatVal f)) end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireFixed64 then failFmt "invalid MVT Value.double_value"
            else let val (d, c2) = PW.readFloat64 c1 in loop (c2, SOME (DoubleVal d)) end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Value.int_value"
            else let val (n, c2) = PW.readSigned64 c1 in loop (c2, SOME (IntVal n)) end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Value.uint_value"
            else let val (u, c2) = PW.readVarint c1 in loop (c2, SOME (UintVal u)) end
        | SOME (6, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Value.sint_value"
            else let val (s, c2) = PW.readSint64 c1 in loop (c2, SOME (SintVal s)) end
        | SOME (7, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Value.bool_value"
            else let val (b, c2) = PW.readBool c1 in loop (c2, SOME (BoolVal b)) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), vOpt)
    in
      loop (cur, NONE)
    end

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
  val maxCmdCountInf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w29), IntInf.fromInt 1)
  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31))
  val maxI32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w31), IntInf.fromInt 1)
  val maxU64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun zigzag32Inf (u : IntInf.int) : IntInf.int =
    if u < zeroInf orelse u > maxU32Inf then
      failFmt "MVT geometry parameter exceeds uint32 range"
    else
      PW.zigzagDecode u

  fun decodeCommands (lim : L.limits, totalCoords : int ref, totalRings : int ref,
                      gtype : geom_type, cmdArr : IntInf.int vector) : geometry =
    let
      val n = Vector.length cmdArr
      val nInf = IntInf.fromInt n
      val maxCoords = #maxCoords lim

      fun parseCmdHeader (raw : IntInf.int) : int * IntInf.int =
        if raw < zeroInf orelse raw > maxU32Inf then
          failFmt "MVT geometry command integer exceeds uint32 range"
        else
          let
            val cid = IntInf.toInt (IntInf.mod (raw, IntInf.fromInt 8))
            val cntInf = IntInf.div (raw, IntInf.fromInt 8)
          in
            (cid, cntInf)
          end

      fun checkAddCount (cntInf : IntInf.int, idx : int) : int =
        if cntInf <= zeroInf then
          failFmt "MVT geometry command count must be positive"
        else if IntInf.fromInt (!totalCoords) + cntInf > IntInf.fromInt maxCoords then
          failLim "MVT feature coordinate count exceeds maxCoords"
        else if IntInf.fromInt idx + IntInf.fromInt 2 * cntInf > nInf then
          failFmt "MVT geometry command parameters truncated"
        else
          let
            val cnt = IntInf.toInt cntInf handle Overflow => failLim "MVT command count overflow"
          in
            totalCoords := !totalCoords + cnt;
            cnt
          end

      fun toTileCoordInt (v : IntInf.int) : int =
        IntInf.toInt v handle Overflow => failFmt "MVT coordinate exceeds platform int range"

      fun readSteps (idx : int, rem : int, cx : IntInf.int, cy : IntInf.int, acc : (int * int) list) =
        if rem = 0 then (List.rev acc, cx, cy, idx)
        else
          let
            val dx = zigzag32Inf (Vector.sub (cmdArr, idx))
            val dy = zigzag32Inf (Vector.sub (cmdArr, idx + 1))
            val nx = cx + dx
            val ny = cy + dy
            val pt = (toTileCoordInt nx, toTileCoordInt ny)
          in
            readSteps (idx + 2, rem - 1, nx, ny, pt :: acc)
          end
    in
      case gtype of
        UnknownGeom =>
          let
            fun loop (i, cx, cy, acc) =
              if i >= n then UnknownData (Vector.fromList (List.rev acc))
              else
                let
                  val (cid, cntInf) = parseCmdHeader (Vector.sub (cmdArr, i))
                in
                  if cid = 1 orelse cid = 2 then
                    let
                      val cnt = checkAddCount (cntInf, i + 1)
                      val (pts, cx', cy', i') = readSteps (i + 1, cnt, cx, cy, [])
                    in
                      loop (i', cx', cy', List.revAppend (pts, acc))
                    end
                  else if cid = 7 then
                    if cntInf <> IntInf.fromInt 1 then failFmt "MVT ClosePath count must be 1"
                    else loop (i + 1, cx, cy, acc)
                  else failFmt ("invalid MVT command id: " ^ Int.toString cid)
                end
          in
            loop (0, zeroInf, zeroInf, [])
          end
      | PointGeom =>
          let
            fun loop (i, cx, cy, acc) =
              if i >= n then Points (Vector.fromList (List.rev acc))
              else
                let
                  val (cid, cntInf) = parseCmdHeader (Vector.sub (cmdArr, i))
                in
                  if cid = 1 then
                    let
                      val cnt = checkAddCount (cntInf, i + 1)
                      val (pts, cx', cy', i') = readSteps (i + 1, cnt, cx, cy, [])
                    in
                      loop (i', cx', cy', List.revAppend (pts, acc))
                    end
                  else failFmt "MVT Point geometry only permits MoveTo commands"
                end
          in
            loop (0, zeroInf, zeroInf, [])
          end
      | LineStringGeom =>
          let
            fun loop (i, cx, cy, curPtsRev, linesRev) =
              if i >= n then
                let
                  val linesRev' =
                    case curPtsRev of
                      [] => linesRev
                    | _ =>
                        let val v = Vector.fromList (List.rev curPtsRev) in
                          if Vector.length v < 2 then failFmt "MVT LineString has fewer than 2 points"
                          else v :: linesRev
                        end
                in
                  Lines (Vector.fromList (List.rev linesRev'))
                end
              else
                let
                  val (cid, cntInf) = parseCmdHeader (Vector.sub (cmdArr, i))
                in
                  if cid = 1 then
                    let
                      val _ = if cntInf <> IntInf.fromInt 1 then failFmt "MVT LineString MoveTo count must be 1" else ()
                      val _ = checkAddCount (IntInf.fromInt 1, i + 1)
                      val linesRev' =
                        case curPtsRev of
                          [] => linesRev
                        | _ =>
                            let val v = Vector.fromList (List.rev curPtsRev) in
                              if Vector.length v < 2 then failFmt "MVT LineString has fewer than 2 points"
                              else v :: linesRev
                            end
                      val (pts, cx', cy', i') = readSteps (i + 1, 1, cx, cy, [])
                    in
                      loop (i', cx', cy', List.rev pts, linesRev')
                    end
                  else if cid = 2 then
                    let
                      val _ = if null curPtsRev then failFmt "MVT LineString LineTo before MoveTo" else ()
                      val cnt = checkAddCount (cntInf, i + 1)
                      val (pts, cx', cy', i') = readSteps (i + 1, cnt, cx, cy, [])
                    in
                      loop (i', cx', cy', List.revAppend (pts, curPtsRev), linesRev)
                    end
                  else failFmt "MVT LineString does not allow ClosePath"
                end
          in
            loop (0, zeroInf, zeroInf, [], [])
          end
      | PolygonGeom =>
          let
            fun flushRing (curPtsRev : (int * int) list,
                           curPolyOpt : ((int * int) vector * (int * int) vector list) option,
                           polysRev) =
              let
                val _ = totalRings := !totalRings + 1
                val _ = L.checkRings (lim, !totalRings)
                val rawRing = Vector.fromList (List.rev curPtsRev)
                val ring = ensureClosedTileRing rawRing
                val _ = if Vector.length ring < 4 then failFmt "MVT Polygon ring has too few points" else ()
                val area2 = shoelace2 ring
              in
                if area2 > zeroInf then
                  let
                    val polysRev' =
                      case curPolyOpt of
                        NONE => polysRev
                      | SOME (ext, holesRev) =>
                          {exterior = ext, holes = Vector.fromList (List.rev holesRev)} :: polysRev
                  in
                    (SOME (ring, []), polysRev')
                  end
                else if area2 < zeroInf then
                  (case curPolyOpt of
                     NONE => failFmt "MVT Polygon interior ring appears before exterior ring"
                   | SOME (ext, holesRev) => (SOME (ext, ring :: holesRev), polysRev))
                else
                  (curPolyOpt, polysRev)
              end
            fun loop (i, cx, cy, curPtsRev, curPolyOpt, polysRev) =
              if i >= n then
                let
                  val _ = if not (null curPtsRev) then failFmt "MVT Polygon ring missing ClosePath" else ()
                  val polysRev' =
                    case curPolyOpt of
                      NONE => polysRev
                    | SOME (ext, holesRev) =>
                        {exterior = ext, holes = Vector.fromList (List.rev holesRev)} :: polysRev
                in
                  Polygons (Vector.fromList (List.rev polysRev'))
                end
              else
                let
                  val (cid, cntInf) = parseCmdHeader (Vector.sub (cmdArr, i))
                in
                  if cid = 1 then
                    let
                      val _ = if not (null curPtsRev) then failFmt "MVT Polygon MoveTo before ClosePath" else ()
                      val _ = if cntInf <> IntInf.fromInt 1 then failFmt "MVT Polygon MoveTo count must be 1" else ()
                      val _ = checkAddCount (IntInf.fromInt 1, i + 1)
                      val (pts, cx', cy', i') = readSteps (i + 1, 1, cx, cy, [])
                    in
                      loop (i', cx', cy', List.rev pts, curPolyOpt, polysRev)
                    end
                  else if cid = 2 then
                    let
                      val _ = if null curPtsRev then failFmt "MVT Polygon LineTo before MoveTo" else ()
                      val cnt = checkAddCount (cntInf, i + 1)
                      val (pts, cx', cy', i') = readSteps (i + 1, cnt, cx, cy, [])
                    in
                      loop (i', cx', cy', List.revAppend (pts, curPtsRev), curPolyOpt, polysRev)
                    end
                  else if cid = 7 then
                    let
                      val _ = if cntInf <> IntInf.fromInt 1 then failFmt "MVT ClosePath count must be 1" else ()
                      val _ = if length curPtsRev < 3 then failFmt "MVT Polygon ring closed with < 3 points" else ()
                      val (curPolyOpt', polysRev') = flushRing (curPtsRev, curPolyOpt, polysRev)
                    in
                      loop (i + 1, cx, cy, [], curPolyOpt', polysRev')
                    end
                  else failFmt ("invalid MVT Polygon command id: " ^ Int.toString cid)
                end
          in
            loop (0, zeroInf, zeroInf, [], NONE, [])
          end
    end

  fun readPackedU32Infs (lim : L.limits, maxCount : int, c : PW.cursor) : IntInf.int list * PW.cursor =
    let
      val (sub, rest) = PW.readSubCursor lim c
      fun loop (sc, cnt, acc) =
        if PW.isEmpty sc then (List.rev acc, rest)
        else if cnt >= maxCount then failLim "MVT packed uint32 field exceeds limit"
        else
          let
            val (u, sc') = PW.readVarint sc
            val _ = if u > maxU32Inf then failFmt "MVT packed uint32 exceeds 32-bit range" else ()
          in
            loop (sc', cnt + 1, u :: acc)
          end
    in
      loop (sub, 0, [])
    end

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampInt (x : IntInf.int) : int =
    if x <= zeroInf then 0
    else if x >= maxPlatIntInf then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun decodeFeature (lim : L.limits, totalCoords : int ref, totalRings : int ref,
                     keys : string vector, vals : prop_value vector, cur : PW.cursor) : feature =
    let
      val maxTags = clampInt (IntInf.fromInt (Int.max (#maxParts lim, 256)) * IntInf.fromInt 2)
      val maxCmdInts = clampInt (IntInf.fromInt (#maxCoords lim) * IntInf.fromInt 3 + IntInf.fromInt 16)
      fun decodeTags ([], acc) = List.rev acc
        | decodeTags (kIdx :: vIdx :: rest, acc) =
            if kIdx < 0 orelse kIdx >= Vector.length keys then
              failFmt ("MVT tag key index out of bounds: " ^ Int.toString kIdx)
            else if vIdx < 0 orelse vIdx >= Vector.length vals then
              failFmt ("MVT tag value index out of bounds: " ^ Int.toString vIdx)
            else
              decodeTags (rest, (Vector.sub (keys, kIdx), Vector.sub (vals, vIdx)) :: acc)
        | decodeTags ([_], _) = failFmt "MVT feature tags array has odd length"
      fun decodeGeomType 0 = UnknownGeom
        | decodeGeomType 1 = PointGeom
        | decodeGeomType 2 = LineStringGeom
        | decodeGeomType 3 = PolygonGeom
        | decodeGeomType t = failFmt ("unknown MVT GeomType: " ^ Int.toString t)
      fun loop (c, idOpt, tagIdxsRev, tagCnt, gt, geomIntsRev, geomCnt) =
        case PW.readTag lim c of
          NONE =>
            {id = idOpt,
             tags = decodeTags (List.rev tagIdxsRev, []),
             geomType = gt,
             geometry = decodeCommands (lim, totalCoords, totalRings, gt, Vector.fromList (List.rev geomIntsRev))}
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Feature.id"
            else let val (v, c2) = PW.readVarint c1 in loop (c2, SOME v, tagIdxsRev, tagCnt, gt, geomIntsRev, geomCnt) end
        | SOME (2, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val remTags = maxTags - tagCnt
                val _ = if remTags <= 0 then failLim "MVT feature tag count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, remTags, c1)
                val nNew = List.length xs
              in
                loop (c2, idOpt, List.revAppend (xs, tagIdxsRev), tagCnt + nNew, gt, geomIntsRev, geomCnt)
              end
            else if wt = PW.wireVarint then
              if tagCnt >= maxTags then failLim "MVT feature tag count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, x :: tagIdxsRev, tagCnt + 1, gt, geomIntsRev, geomCnt) end
            else failFmt "invalid MVT Feature.tags"
        | SOME (3, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Feature.type"
            else
              let val (t, c2) = PW.readVarintInt c1
              in loop (c2, idOpt, tagIdxsRev, tagCnt, decodeGeomType t, geomIntsRev, geomCnt) end
        | SOME (4, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val remCmd = maxCmdInts - geomCnt
                val _ = if remCmd <= 0 then failLim "MVT feature geometry command count exceeds limit" else ()
                val (xs, c2) = readPackedU32Infs (lim, remCmd, c1)
                val nNew = List.length xs
              in
                loop (c2, idOpt, tagIdxsRev, tagCnt, gt, List.revAppend (xs, geomIntsRev), geomCnt + nNew)
              end
            else if wt = PW.wireVarint then
              if geomCnt >= maxCmdInts then failLim "MVT feature geometry command count exceeds limit"
              else
                let
                  val (u, c2) = PW.readVarint c1
                  val _ = if u > maxU32Inf then failFmt "MVT geometry command exceeds uint32 range" else ()
                in
                  loop (c2, idOpt, tagIdxsRev, tagCnt, gt, u :: geomIntsRev, geomCnt + 1)
                end
            else failFmt "invalid MVT Feature.geometry"
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 2, wt, c1), idOpt, tagIdxsRev, tagCnt, gt, geomIntsRev, geomCnt)
    in
      loop (cur, NONE, [], 0, UnknownGeom, [], 0)
    end

  fun decodeLayer (lim : L.limits, totalCoords : int ref, totalRings : int ref, totalFeats : int ref, cur : PW.cursor) : layer =
    let
      val maxFeats = #maxParts lim
      fun collect (c, verOpt, nameOpt, featCursRev, keysRev, keyCnt, valsRev, valCnt, extOpt) =
        case PW.readTag lim c of
          NONE => (verOpt, nameOpt, List.rev featCursRev, List.rev keysRev, List.rev valsRev, extOpt)
        | SOME (15, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Layer.version"
            else let val (v, c2) = PW.readVarintInt c1 in collect (c2, SOME v, nameOpt, featCursRev, keysRev, keyCnt, valsRev, valCnt, extOpt) end
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Layer.name"
            else let val (s, c2) = PW.readString lim c1 in collect (c2, verOpt, SOME s, featCursRev, keysRev, keyCnt, valsRev, valCnt, extOpt) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Layer.features"
            else
              let
                val nextF = !totalFeats + 1
                val _ = L.checkParts (lim, nextF)
                val _ = totalFeats := nextF
                val (sub, c2) = PW.readSubCursor lim c1
              in
                collect (c2, verOpt, nameOpt, sub :: featCursRev, keysRev, keyCnt, valsRev, valCnt, extOpt)
              end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Layer.keys"
            else if keyCnt >= maxFeats then failLim "MVT Layer keys count exceeds limit"
            else
              let val (s, c2) = PW.readString lim c1
              in collect (c2, verOpt, nameOpt, featCursRev, s :: keysRev, keyCnt + 1, valsRev, valCnt, extOpt) end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Layer.values"
            else if valCnt >= maxFeats then failLim "MVT Layer values count exceeds limit"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val v = decodeValue (lim, sub)
              in
                collect (c2, verOpt, nameOpt, featCursRev, keysRev, keyCnt, v :: valsRev, valCnt + 1, extOpt)
              end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid MVT Layer.extent"
            else let val (e, c2) = PW.readVarintInt c1 in collect (c2, verOpt, nameOpt, featCursRev, keysRev, keyCnt, valsRev, valCnt, SOME e) end
        | SOME (_, wt, c1) =>
            collect (PW.skipField (lim, 1, wt, c1), verOpt, nameOpt, featCursRev, keysRev, keyCnt, valsRev, valCnt, extOpt)
      val (verOpt, nameOpt, featCurs, keys, vals, extOpt) =
        collect (cur, NONE, NONE, [], [], 0, [], 0, NONE)
      val name =
        case nameOpt of
          SOME s => s
        | NONE => failFmt "MVT Layer missing required name"
      val ver = Option.getOpt (verOpt, 1)
      val ext = Option.getOpt (extOpt, 4096)
      val _ = if ext <= 0 then failFmt "MVT Layer extent must be positive" else ()
      val keysVec = Vector.fromList keys
      val valsVec = Vector.fromList vals
      val feats = List.map (fn fc => decodeFeature (lim, totalCoords, totalRings, keysVec, valsVec, fc)) featCurs
    in
      {version = ver, name = name, extent = ext, features = feats}
    end

  fun decodeWith (opts : decode_options) (bytes : Word8Vector.vector) : tile =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val cur = PW.fromVector lim bytes
      val maxLayers = #maxParts lim
      val totalCoords = ref 0
      val totalRings = ref 0
      val totalFeats = ref 0
      fun loop (c, layerCnt, acc) =
        case PW.readTag lim c of
          NONE => {layers = List.rev acc}
        | SOME (3, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid MVT Tile.layers"
            else if layerCnt >= maxLayers then failLim "MVT layer count exceeds limit"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val lyr = decodeLayer (lim, totalCoords, totalRings, totalFeats, sub)
              in
                loop (c2, layerCnt + 1, lyr :: acc)
              end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 1, wt, c1), layerCnt, acc)
    in
      loop (cur, 0, [])
    end

  fun decode bytes = decodeWith defaultDecodeOptions bytes

  (* ---- Encoding ---- *)

  fun valKey (v : prop_value) : string =
    case v of
      StringVal s => "S:" ^ s
    | FloatVal f =>
        if not (Real.isFinite f) then failFmt "MVT FloatVal must be finite"
        else "F:" ^ Hex.encode (BinaryFloat.encodeF32 (Binary.LittleEndian, f))
    | DoubleVal d =>
        if not (Real.isFinite d) then failFmt "MVT DoubleVal must be finite"
        else "D:" ^ Hex.encode (BinaryFloat.encodeF64 (Binary.LittleEndian, d))
    | IntVal i => "I:" ^ IntInf.toString i
    | UintVal u =>
        if u < IntInf.fromInt 0 then failFmt "MVT UintVal must be non-negative"
        else "U:" ^ IntInf.toString u
    | SintVal s => "Z:" ^ IntInf.toString s
    | BoolVal b => if b then "B:1" else "B:0"

  fun encodeValue (v : prop_value) : ByteBuf.t =
    let val b = ByteBuf.new 16 in
      (case v of
         StringVal s => PW.writeFieldString (b, 1, s)
       | FloatVal f => PW.writeFieldFloat32 (b, 2, f)
       | DoubleVal d => PW.writeFieldFloat64 (b, 3, d)
       | IntVal i => PW.writeFieldSigned64 (b, 4, i)
       | UintVal u => PW.writeFieldVarint (b, 5, u)
       | SintVal s => PW.writeFieldSint64 (b, 6, s)
       | BoolVal bv => PW.writeFieldBool (b, 7, bv));
      b
    end

  fun cmdInf (cid : int, count : int) : IntInf.int =
    let val cntInf = IntInf.fromInt count in
      if cntInf <= zeroInf orelse cntInf > maxCmdCountInf then
        failFmt "MVT command count out of uint29 range"
      else
        cntInf * IntInf.fromInt 8 + IntInf.fromInt cid
    end

  fun encodeCommands (geom : geometry) : IntInf.int list =
    let
      val out : IntInf.int list ref = ref []
      fun emit u = out := u :: !out
      fun emitZig (d : IntInf.int) =
        if d < minI32Inf orelse d > maxI32Inf then
          failFmt "MVT coordinate delta exceeds sint32 range"
        else
          emit (PW.zigzagEncode d)
      fun emitMoveTo (cx : IntInf.int, cy : IntInf.int, x : int, y : int) =
        let val xi = IntInf.fromInt x val yi = IntInf.fromInt y in
          emit (cmdInf (1, 1)); emitZig (xi - cx); emitZig (yi - cy); (xi, yi)
        end
      fun emitRing (cx0 : IntInf.int, cy0 : IntInf.int, ring : (int * int) vector) : IntInf.int * IntInf.int =
        let
          val n0 = Vector.length ring
          val n =
            if n0 >= 2 andalso Vector.sub (ring, 0) = Vector.sub (ring, n0 - 1) then n0 - 1
            else n0
        in
          if n < 3 then failFmt "MVT Polygon ring must have at least 3 vertices"
          else
            let
              val (x0, y0) = Vector.sub (ring, 0)
              val (cx1, cy1) = emitMoveTo (cx0, cy0, x0, y0)
              val () = emit (cmdInf (2, n - 1))
              fun loop (i, cx, cy) =
                if i >= n then (cx, cy)
                else
                  let
                    val (x, y) = Vector.sub (ring, i)
                    val xi = IntInf.fromInt x
                    val yi = IntInf.fromInt y
                  in
                    emitZig (xi - cx); emitZig (yi - cy);
                    loop (i + 1, xi, yi)
                  end
              val (cx2, cy2) = loop (1, cx1, cy1)
              val () = emit (cmdInf (7, 1))
            in
              (cx2, cy2)
            end
        end
    in
      (case geom of
         UnknownData pts =>
           let val n = Vector.length pts in
             if n > 0 then
               (emit (cmdInf (1, n));
                ignore (Vector.foldl (fn ((x, y), (cx, cy)) =>
                  let val xi = IntInf.fromInt x val yi = IntInf.fromInt y in
                    emitZig (xi - cx); emitZig (yi - cy); (xi, yi)
                  end) (zeroInf, zeroInf) pts))
             else ()
           end
       | Points pts =>
           let val n = Vector.length pts in
             if n > 0 then
               (emit (cmdInf (1, n));
                ignore (Vector.foldl (fn ((x, y), (cx, cy)) =>
                  let val xi = IntInf.fromInt x val yi = IntInf.fromInt y in
                    emitZig (xi - cx); emitZig (yi - cy); (xi, yi)
                  end) (zeroInf, zeroInf) pts))
             else ()
           end
       | Lines ls =>
           ignore (Vector.foldl (fn (line, (cx0, cy0)) =>
             let val n = Vector.length line in
               if n < 2 then failFmt "MVT LineString must have at least 2 vertices"
               else
                 let
                   val (x0, y0) = Vector.sub (line, 0)
                   val (cx1, cy1) = emitMoveTo (cx0, cy0, x0, y0)
                   val () = emit (cmdInf (2, n - 1))
                   fun loop (i, cx, cy) =
                     if i >= n then (cx, cy)
                     else
                       let
                         val (x, y) = Vector.sub (line, i)
                         val xi = IntInf.fromInt x
                         val yi = IntInf.fromInt y
                       in
                         emitZig (xi - cx); emitZig (yi - cy);
                         loop (i + 1, xi, yi)
                       end
                 in
                   loop (1, cx1, cy1)
                 end
             end) (zeroInf, zeroInf) ls)
       | Polygons ps =>
           ignore (Vector.foldl (fn ({exterior, holes}, cxy) =>
             let
               val c1 = emitRing (#1 cxy, #2 cxy, exterior)
             in
               Vector.foldl (fn (h, c) => emitRing (#1 c, #2 c, h)) c1 holes
             end) (zeroInf, zeroInf) ps));
      List.rev (!out)
    end

  fun encodeLayer (lyr : layer) : ByteBuf.t =
    let
      val _ = if #extent lyr <= 0 then failFmt "MVT layer extent must be positive" else ()
      val keyMap : int StringMap.map ref = ref StringMap.empty
      val keysRev : string list ref = ref []
      val nextKey = ref 0
      val valMap : int StringMap.map ref = ref StringMap.empty
      val valsRev : prop_value list ref = ref []
      val nextVal = ref 0
      fun internKey k =
        case StringMap.find (!keyMap, k) of
          SOME i => i
        | NONE =>
            let val i = !nextKey
            in nextKey := i + 1; keyMap := StringMap.insert (!keyMap, k, i); keysRev := k :: !keysRev; i end
      fun internVal v =
        let val vk = valKey v in
          case StringMap.find (!valMap, vk) of
            SOME i => i
          | NONE =>
              let val i = !nextVal
              in nextVal := i + 1; valMap := StringMap.insert (!valMap, vk, i); valsRev := v :: !valsRev; i end
        end
      fun geomTypeCode UnknownGeom = 0
        | geomTypeCode PointGeom = 1
        | geomTypeCode LineStringGeom = 2
        | geomTypeCode PolygonGeom = 3

      val lb = ByteBuf.new 256
      val () = PW.writeFieldInt (lb, 15, #version lyr)
      val () = PW.writeFieldString (lb, 1, #name lyr)

      val () = List.app (fn feat =>
        let
          val fb = ByteBuf.new 64
          val () = Option.app (fn id => PW.writeFieldVarint (fb, 1, id)) (#id feat)
          val tagInts =
            List.foldr (fn ((k, v), acc) => internKey k :: internVal v :: acc) [] (#tags feat)
          val () =
            if null tagInts then ()
            else
              let val tb = ByteBuf.new (length tagInts * 2) in
                List.app (fn idx => PW.writeVarintInt (tb, idx)) tagInts;
                PW.writeFieldBuf (fb, 2, tb)
              end
          val _ =
            case (#geomType feat, #geometry feat) of
              (UnknownGeom, UnknownData _) => ()
            | (PointGeom, Points _) => ()
            | (LineStringGeom, Lines _) => ()
            | (PolygonGeom, Polygons _) => ()
            | _ => failFmt "MVT feature geomType does not match geometry payload"
          val () = PW.writeFieldInt (fb, 3, geomTypeCode (#geomType feat))
          val cmds = encodeCommands (#geometry feat)
          val () =
            if null cmds then ()
            else
              let val gb = ByteBuf.new (length cmds * 2) in
                List.app (fn u => PW.writeVarint (gb, u)) cmds;
                PW.writeFieldBuf (fb, 4, gb)
              end
        in
          PW.writeFieldBuf (lb, 2, fb)
        end) (#features lyr)

      val () = List.app (fn k => PW.writeFieldString (lb, 3, k)) (List.rev (!keysRev))
      val () = List.app (fn v => PW.writeFieldBuf (lb, 4, encodeValue v)) (List.rev (!valsRev))
      val () = if #extent lyr <> 4096 then PW.writeFieldInt (lb, 5, #extent lyr) else ()
    in
      lb
    end

  fun encode (t : tile) : Word8Vector.vector =
    let
      val tb = ByteBuf.new 256
      val () = List.app (fn l => PW.writeFieldBuf (tb, 3, encodeLayer l)) (#layers t)
    in
      ByteBuf.toVector tb
    end

  (* ---- Feature Projection, Clipping & Simplification ---- *)

  val halfWorldMerc = 20037508.342789244
  val maxMercLat = 85.05112877980659

  fun tileMercBounds (xyz : TileGrid.tile) : G.bbox =
    let
      val _ = TileGrid.tileToBounds xyz  (* validates z in 0..29 and x,y in bounds *)
      val z = #z xyz
      val n = Real.fromLargeInt (IntInf.<< (IntInf.fromInt 1, Word.fromInt z))
      val tileSize = (2.0 * halfWorldMerc) / n
      val minX = ~halfWorldMerc + Real.fromInt (#x xyz) * tileSize
      val maxX = ~halfWorldMerc + Real.fromInt (#x xyz + 1) * tileSize
      val maxY = halfWorldMerc - Real.fromInt (#y xyz) * tileSize
      val minY = halfWorldMerc - Real.fromInt (#y xyz + 1) * tileSize
    in
      {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
    end

  fun toMercatorCoord (c : G.coord) : G.coord =
    let
      val lat = Real.max (~maxMercLat, Real.min (maxMercLat, #y c))
      val (mx, my) = Proj.forward (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (#x c, lat)
    in
      {x = mx, y = my, z = #z c, m = #m c}
    end

  fun ensureMercator (g : G.t) : G.t =
    case #srid g of
      SOME 3857 => g
    | NONE => G.withSrid (SOME 3857) (G.transformCoords toMercatorCoord g)
    | SOME 4326 => G.withSrid (SOME 3857) (G.transformCoords toMercatorCoord g)
    | SOME s => E.fail (E.InvalidCrs, "MVT fromFeatures supports SRID 4326 or 3857, got " ^ Int.toString s)

  fun dedupTilePts (pts : (int * int) list) : (int * int) vector =
    let
      fun go ([], acc) = Vector.fromList (List.rev acc)
        | go (p :: rest, []) = go (rest, [p])
        | go (p :: rest, prev :: acc) =
            if p = prev then go (rest, prev :: acc) else go (rest, p :: prev :: acc)
    in
      go (pts, [])
    end

  fun revIntVec (v : (int * int) vector) : (int * int) vector =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  fun quantizeRing (ccwPosArea : bool) (toTilePt : G.coord -> int * int) (ring : G.coord vector) :
      (int * int) vector option =
    let
      val raw = Vector.foldr (fn (c, acc) => toTilePt c :: acc) [] ring
      val dedup = dedupTilePts raw
      val closed = ensureClosedTileRing dedup
    in
      if Vector.length closed < 4 then NONE
      else
        let val a2 = shoelace2 closed in
          if a2 = IntInf.fromInt 0 then NONE
          else
            let
              val oriented =
                if (ccwPosArea andalso a2 < IntInf.fromInt 0)
                   orelse (not ccwPosArea andalso a2 > IntInf.fromInt 0)
                then revIntVec closed
                else closed
            in
              SOME oriented
            end
        end
    end

  fun quantizeGeom (toTilePt : G.coord -> int * int) (g : G.t) : (geom_type * geometry) option =
    let
      fun collectPoints (G.Point (SOME c), acc) = toTilePt c :: acc
        | collectPoints (G.MultiPoint cs, acc) =
            Vector.foldr (fn (c, a) => toTilePt c :: a) acc cs
        | collectPoints (G.GeometryCollection gs, acc) =
            Vector.foldr (fn (sub, a) => collectPoints (sub, a)) acc gs
        | collectPoints (_, acc) = acc
      fun collectLines (G.LineString cs, acc) =
            let val v = dedupTilePts (Vector.foldr (fn (c, a) => toTilePt c :: a) [] cs) in
              if Vector.length v >= 2 then v :: acc else acc
            end
        | collectLines (G.MultiLineString ls, acc) =
            Vector.foldr (fn (cs, a) =>
              let val v = dedupTilePts (Vector.foldr (fn (c, a2) => toTilePt c :: a2) [] cs) in
                if Vector.length v >= 2 then v :: a else a
              end) acc ls
        | collectLines (G.GeometryCollection gs, acc) =
            Vector.foldr (fn (sub, a) => collectLines (sub, a)) acc gs
        | collectLines (_, acc) = acc
      fun polyFrom ({exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector}) =
        case quantizeRing true toTilePt exterior of
          NONE => NONE
        | SOME ext =>
            let
              val hs = Vector.foldr (fn (h, acc) =>
                case quantizeRing false toTilePt h of
                  SOME hr => hr :: acc
                | NONE => acc) [] holes
            in
              SOME {exterior = ext, holes = Vector.fromList hs}
            end
      fun collectPolys (G.Polygon (SOME p), acc) =
            (case polyFrom p of SOME mp => mp :: acc | NONE => acc)
        | collectPolys (G.MultiPolygon ps, acc) =
            Vector.foldr (fn (p, a) =>
              case polyFrom p of SOME mp => mp :: a | NONE => a) acc ps
        | collectPolys (G.GeometryCollection gs, acc) =
            Vector.foldr (fn (sub, a) => collectPolys (sub, a)) acc gs
        | collectPolys (_, acc) = acc
    in
      case #geom g of
        G.Point _ =>
          (case collectPoints (#geom g, []) of
             [] => NONE
           | pts => SOME (PointGeom, Points (Vector.fromList pts)))
      | G.MultiPoint _ =>
          (case collectPoints (#geom g, []) of
             [] => NONE
           | pts => SOME (PointGeom, Points (Vector.fromList pts)))
      | G.LineString _ =>
          (case collectLines (#geom g, []) of
             [] => NONE
           | ls => SOME (LineStringGeom, Lines (Vector.fromList ls)))
      | G.MultiLineString _ =>
          (case collectLines (#geom g, []) of
             [] => NONE
           | ls => SOME (LineStringGeom, Lines (Vector.fromList ls)))
      | G.Polygon _ =>
          (case collectPolys (#geom g, []) of
             [] => NONE
           | ps => SOME (PolygonGeom, Polygons (Vector.fromList ps)))
      | G.MultiPolygon _ =>
          (case collectPolys (#geom g, []) of
             [] => NONE
           | ps => SOME (PolygonGeom, Polygons (Vector.fromList ps)))
      | G.GeometryCollection _ =>
          (case collectPolys (#geom g, []) of
             ps as (_ :: _) => SOME (PolygonGeom, Polygons (Vector.fromList ps))
           | [] =>
               (case collectLines (#geom g, []) of
                  ls as (_ :: _) => SOME (LineStringGeom, Lines (Vector.fromList ls))
                | [] =>
                    (case collectPoints (#geom g, []) of
                       pts as (_ :: _) => SOME (PointGeom, Points (Vector.fromList pts))
                     | [] => NONE)))
    end

  fun parseFeatureIdOpt (NONE) : IntInf.int option = NONE
    | parseFeatureIdOpt (SOME s) =
        let
          val n = String.size s
          fun allDigits i = i >= n orelse (Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1))
        in
          if n = 0 orelse not (allDigits 0) then NONE
          else
            case IntInf.fromString s of
              SOME v => if v >= zeroInf andalso v <= maxU64Inf then SOME v else NONE
            | NONE => NONE
        end

  fun fromFeatures (opts : encode_options) (xyz : TileGrid.tile)
                   (layers : (string * G.feature list) list) : tile =
    let
      val ext = #extent opts
      val _ = if ext <= 0 then failFmt "MVT extent must be positive" else ()
      val _ = if #buffer opts < 0 then failFmt "MVT buffer must be non-negative" else ()
      val mb = tileMercBounds xyz
      val tileSize = #maxX mb - #minX mb
      val bufMeters = tileSize * (Real.fromInt (#buffer opts) / Real.fromInt ext)
      val clipRect : G.bbox = {
        minX = #minX mb - bufMeters,
        minY = #minY mb - bufMeters,
        maxX = #maxX mb + bufMeters,
        maxY = #maxY mb + bufMeters
      }
      val extR = Real.fromInt ext
      fun toTilePt (c : G.coord) : int * int =
        if not (Real.isFinite (#x c)) orelse not (Real.isFinite (#y c)) then
          failFmt "non-finite coordinate in MVT fromFeatures"
        else
          let
            val fx = ((#x c - #minX mb) / tileSize) * extR
            val fy = ((#maxY mb - #y c) / tileSize) * extR
            val tx = Real.round fx handle Overflow => failFmt "MVT tile X coordinate overflow"
            val ty = Real.round fy handle Overflow => failFmt "MVT tile Y coordinate overflow"
          in
            (tx, ty)
          end
      val simpMeters =
        case #simplifyTolerance opts of
          SOME tolPx =>
            if tolPx > 0.0 andalso Real.isFinite tolPx then SOME (tolPx * tileSize / extR)
            else NONE
        | NONE => NONE

      fun convertFeat (gf : G.feature) : feature option =
        case #geometry gf of
          NONE => NONE
        | SOME rawG =>
            let
              val mg = ensureMercator rawG
              val clipped = Ov.clipByRect (clipRect, mg)
            in
              if G.isEmpty clipped then NONE
              else
                let
                  val simped =
                    case simpMeters of
                      SOME tol => V.simplifyDouglasPeucker (tol, clipped)
                    | NONE => clipped
                in
                  case quantizeGeom toTilePt simped of
                    NONE => NONE
                  | SOME (gt, mvtG) =>
                      SOME {
                        id = parseFeatureIdOpt (#id gf),
                        tags = List.map (fn (k, v) => (k, StringVal v)) (#props gf),
                        geomType = gt,
                        geometry = mvtG
                      }
                end
            end
      val outLayers =
        List.map (fn (lname, gfs) =>
          {version = #version opts,
           name = lname,
           extent = ext,
           features = List.mapPartial convertFeat gfs}) layers
    in
      {layers = outLayers}
    end

  fun mapMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun propValToString (v : prop_value) : string =
    case v of
      StringVal s => s
    | FloatVal f => mapMinus (Real.toString f)
    | DoubleVal d => mapMinus (Real.toString d)
    | IntVal i => mapMinus (IntInf.toString i)
    | UintVal u => mapMinus (IntInf.toString u)
    | SintVal s => mapMinus (IntInf.toString s)
    | BoolVal true => "true"
    | BoolVal false => "false"

  fun toFeaturesInCrs (srid : int) (xyz : TileGrid.tile) (lyr : layer) : G.feature list =
    let
      val _ =
        if srid <> 4326 andalso srid <> 3857 then
          E.fail (E.InvalidCrs, "MVT toFeaturesInCrs supports SRID 4326 or 3857")
        else ()
      val _ = if #extent lyr <= 0 then failFmt "MVT layer extent must be positive" else ()
      val mb = tileMercBounds xyz
      val tileSize = #maxX mb - #minX mb
      val extR = Real.fromInt (#extent lyr)
      fun unprojPt (tx : int, ty : int) : G.coord =
        let
          val mx = #minX mb + (Real.fromInt tx / extR) * tileSize
          val my = #maxY mb - (Real.fromInt ty / extR) * tileSize
        in
          if srid = 3857 then G.xy (mx, my)
          else
            let val (lon, lat) = Proj.inverseProj (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (mx, my)
            in G.xy (lon, lat) end
        end
      fun unprojRing (r : (int * int) vector) : G.coord vector =
        Vector.map unprojPt r
      fun convertFeat (f : feature) : G.feature =
        let
          val payload =
            case #geometry f of
              UnknownData pts =>
                if Vector.length pts = 0 then G.Point NONE
                else if Vector.length pts = 1 then G.Point (SOME (unprojPt (Vector.sub (pts, 0))))
                else G.MultiPoint (Vector.map unprojPt pts)
            | Points pts =>
                if Vector.length pts = 0 then G.Point NONE
                else if Vector.length pts = 1 then G.Point (SOME (unprojPt (Vector.sub (pts, 0))))
                else G.MultiPoint (Vector.map unprojPt pts)
            | Lines ls =>
                if Vector.length ls = 0 then G.LineString (Vector.fromList [])
                else if Vector.length ls = 1 then G.LineString (Vector.map unprojPt (Vector.sub (ls, 0)))
                else G.MultiLineString (Vector.map (Vector.map unprojPt) ls)
            | Polygons ps =>
                if Vector.length ps = 0 then G.Polygon NONE
                else if Vector.length ps = 1 then
                  let val p = Vector.sub (ps, 0) in
                    G.Polygon (SOME {exterior = unprojRing (#exterior p),
                                     holes = Vector.map unprojRing (#holes p)})
                  end
                else
                  G.MultiPolygon (Vector.map (fn p =>
                    {exterior = unprojRing (#exterior p),
                     holes = Vector.map unprojRing (#holes p)}) ps)
          val g = G.normalize (G.make (SOME srid) G.XY payload)
        in
          {id = Option.map IntInf.toString (#id f),
           geometry = SOME g,
           props = List.map (fn (k, v) => (k, propValToString v)) (#tags f)}
        end
    in
      List.map convertFeat (#features lyr)
    end

  fun toFeatures xyz lyr = toFeaturesInCrs 4326 xyz lyr
end
