(* ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`)
   reader, O(1)-memory streaming iterator, and writer.

   Implements: SHAPEFILE *)
structure Shapefile :> SHAPEFILE =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  datatype shape_type =
      NullShape
    | PointShape
    | PolyLineShape
    | PolygonShape
    | MultiPointShape
    | PointZShape
    | PolyLineZShape
    | PolygonZShape
    | MultiPointZShape
    | PointMShape
    | PolyLineMShape
    | PolygonMShape
    | MultiPointMShape
    | MultiPatchShape

  datatype multipatch_part_type =
      TriangleStrip
    | TriangleFan
    | OuterRing
    | InnerRing
    | FirstRing
    | Ring

  type multipatch_part = {
    partType : multipatch_part_type,
    coords : G.coord vector
  }

  type shp_bounds = {
    minX : real,
    minY : real,
    maxX : real,
    maxY : real,
    minZ : real option,
    maxZ : real option,
    minM : real option,
    maxM : real option
  }

  type header = {
    shapeType : shape_type,
    fileLengthBytes : IntInf.int,
    bounds : shp_bounds,
    crs : Crs.t option,
    fields : Dbf.field_desc vector,
    encoding : Encoding.scheme,
    recordCount : int option
  }

  type feature = {
    fid : int,
    geometry : G.t option,
    multiPatch : multipatch_part vector option,
    attributes : (string * Dbf.value) list
  }

  type dataset = {
    header : header,
    features : feature list
  }

  type read_sources = {
    shp : ByteSource.source,
    shx : ByteSource.source option,
    dbf : ByteSource.source option,
    prj : string option,
    cpg : string option,
    dbt : ByteSource.source option
  }

  type read_options = {
    limits : L.limits,
    defaultEncoding : Encoding.scheme,
    includeDeleted : bool
  }

  type write_options = {
    shapeType : shape_type option,
    crs : Crs.t option,
    encoding : Encoding.scheme,
    fields : Dbf.field_desc vector option,
    layerName : string
  }

  type write_sinks = {
    shp : ByteSink.sink,
    shx : ByteSink.sink option,
    dbf : ByteSink.sink option,
    prj : (string -> unit) option,
    cpg : (string -> unit) option,
    dbt : ByteSink.sink option
  }

  val defaultReadOptions : read_options = {
    limits = L.defaults,
    defaultEncoding = Encoding.Windows1252,
    includeDeleted = false
  }

  val defaultWriteOptions : write_options = {
    shapeType = NONE,
    crs = NONE,
    encoding = Encoding.Utf8,
    fields = NONE,
    layerName = "layer"
  }

  val noDataM : real = ~1.0e39

  fun isNoDataM (x : real) : bool = not (Real.isFinite x) orelse x < ~1.0e38

  fun listMapi f xs =
    let
      fun go (_, [], acc) = List.rev acc
        | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
    in
      go (0, xs, [])
    end

  fun listAppi f xs =
    let
      fun go (_, []) = ()
        | go (i, y :: ys) = (f (i, y); go (i + 1, ys))
    in
      go (0, xs)
    end

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun shapeTypeCode st =
    case st of
      NullShape => 0
    | PointShape => 1
    | PolyLineShape => 3
    | PolygonShape => 5
    | MultiPointShape => 8
    | PointZShape => 11
    | PolyLineZShape => 13
    | PolygonZShape => 15
    | MultiPointZShape => 18
    | PointMShape => 21
    | PolyLineMShape => 23
    | PolygonMShape => 25
    | MultiPointMShape => 28
    | MultiPatchShape => 31

  fun shapeTypeFromCode c =
    case c of
      0 => SOME NullShape
    | 1 => SOME PointShape
    | 3 => SOME PolyLineShape
    | 5 => SOME PolygonShape
    | 8 => SOME MultiPointShape
    | 11 => SOME PointZShape
    | 13 => SOME PolyLineZShape
    | 15 => SOME PolygonZShape
    | 18 => SOME MultiPointZShape
    | 21 => SOME PointMShape
    | 23 => SOME PolyLineMShape
    | 25 => SOME PolygonMShape
    | 28 => SOME MultiPointMShape
    | 31 => SOME MultiPatchShape
    | _ => NONE

  fun partTypeCode pt =
    case pt of
      TriangleStrip => 0
    | TriangleFan => 1
    | OuterRing => 2
    | InnerRing => 3
    | FirstRing => 4
    | Ring => 5

  fun partTypeFromCode c =
    case c of
      0 => SOME TriangleStrip
    | 1 => SOME TriangleFan
    | 2 => SOME OuterRing
    | 3 => SOME InnerRing
    | 4 => SOME FirstRing
    | 5 => SOME Ring
    | _ => NONE

  fun optFiniteReal (x : real) : real option =
    if Real.isFinite x andalso not (isNoDataM x) then SOME x else NONE

  fun shapeDim st : G.dim =
    case st of
      PointZShape => G.XYZM
    | PolyLineZShape => G.XYZM
    | PolygonZShape => G.XYZM
    | MultiPointZShape => G.XYZM
    | MultiPatchShape => G.XYZ
    | PointMShape => G.XYM
    | PolyLineMShape => G.XYM
    | PolygonMShape => G.XYM
    | MultiPointMShape => G.XYM
    | _ => G.XY

  (* ---- Ring winding & polygon nesting ---- *)

  fun signedRingArea (cs : G.coord vector) : real =
    let val n = Vector.length cs in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then acc * 0.5
            else
              let
                val j = if i + 1 = n then 0 else i + 1
                val p = Vector.sub (cs, i)
                val q = Vector.sub (cs, j)
              in
                loop (i + 1, acc + (#x p * #y q - #x q * #y p))
              end
        in
          loop (0, 0.0)
        end
    end

  fun revVec v =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  fun closeRing (cs : G.coord vector) : G.coord vector =
    let val n = Vector.length cs in
      if n = 0 then cs
      else if G.coordEqual (Vector.sub (cs, 0), Vector.sub (cs, n - 1)) then cs
      else Vector.tabulate (n + 1, fn i => if i = n then Vector.sub (cs, 0) else Vector.sub (cs, i))
    end

  fun orientRingCcw (ccw : bool) (cs : G.coord vector) : G.coord vector =
    let
      val closed = closeRing cs
      val n = Vector.length closed
    in
      if n < 4 then closed
      else
        let val a = signedRingArea closed in
          if (ccw andalso a < 0.0) orelse (not ccw andalso a > 0.0) then
            revVec closed
          else
            closed
        end
    end

  fun classifyPolygonRings (srid : int option, d : G.dim, rings : G.coord vector list) : G.t =
    case rings of
      [] => G.make srid d (G.Polygon NONE)
    | [single] =>
        G.make srid d (G.Polygon (SOME {exterior = orientRingCcw true single, holes = Vector.fromList []}))
    | _ =>
        let
          val closed = List.map closeRing rings
          val withArea = List.map (fn r => (r, signedRingArea r)) closed
          (* ESRI spec: negative area = CW exterior, positive area = CCW hole.
             Fallback: if all rings have positive area, treat all positive as exteriors. *)
          val hasNeg = List.exists (fn (_, a) => a < 0.0) withArea
          val (rawExts, rawHoles) =
            if hasNeg then
              (List.mapPartial (fn (r, a) => if a < 0.0 then SOME (orientRingCcw true r, Real.abs a) else NONE) withArea,
               List.mapPartial (fn (r, a) => if a >= 0.0 then SOME (orientRingCcw false r, Real.abs a) else NONE) withArea)
            else
              (List.map (fn (r, a) => (orientRingCcw true r, Real.abs a)) withArea, [])
          val sortedExts =
            ListSort.sort (fn ((_, a1), (_, a2)) => Real.compare (a1, a2)) rawExts
          val extPolys = List.map (fn (r, a) => (r, a, G.polygon {exterior = r, holes = Vector.fromList []})) sortedExts
          val holesArr = Array.array (List.length extPolys, [] : G.coord vector list)
          val orphanExts = ref ([] : G.coord vector list)
          fun ringInsideShell (h : G.coord vector, hArea : real, extArea : real, polyG : G.t) : bool =
            if Vector.length h < 4 orelse not (hArea < extArea) then false
            else
              let
                val n = Vector.length h - 1
                fun allCovered i =
                  if i >= n then true
                  else if GeoTopo.covers (polyG, G.point (Vector.sub (h, i))) then allCovered (i + 1)
                  else false
              in
                allCovered 0
              end
          val () = List.app (fn (h, hArea) =>
            if Vector.length h < 1 then ()
            else
              let
                fun findIdx (_, []) = NONE
                  | findIdx (i, (_, extArea, polyG) :: rest) =
                      if ringInsideShell (h, hArea, extArea, polyG) then SOME i
                      else findIdx (i + 1, rest)
              in
                case findIdx (0, extPolys) of
                  SOME idx => Array.update (holesArr, idx, h :: Array.sub (holesArr, idx))
                | NONE => orphanExts := orientRingCcw true h :: !orphanExts
              end) rawHoles
          val polys0 =
            listMapi (fn (i, (ext, _)) =>
              {exterior = ext, holes = Vector.fromList (List.rev (Array.sub (holesArr, i)))}) sortedExts
          val polys = polys0 @ List.map (fn e => {exterior = e, holes = Vector.fromList []}) (List.rev (!orphanExts))
        in
          case polys of
            [] => G.make srid d (G.Polygon NONE)
          | [p] => G.make srid d (G.Polygon (SOME p))
          | ps => G.make srid d (G.MultiPolygon (Vector.fromList ps))
        end

  fun multiPatchToGeoGeom (parts : multipatch_part vector) : G.t =
    let
      fun closeCoords cs =
        let val n = Vector.length cs in
          if n < 3 then cs
          else closeRing cs
        end
      fun stripTriangles (cs : G.coord vector) =
        let
          val n = Vector.length cs
          fun loop (i, acc) =
            if i + 2 >= n then List.rev acc
            else
              let
                val a = Vector.sub (cs, i)
                val b = Vector.sub (cs, i + 1)
                val c = Vector.sub (cs, i + 2)
                val ring =
                  if i mod 2 = 0 then Vector.fromList [a, b, c, a]
                  else Vector.fromList [a, c, b, a]
              in
                loop (i + 1, {exterior = ring, holes = Vector.fromList []} :: acc)
              end
        in
          loop (0, [])
        end
      fun fanTriangles (cs : G.coord vector) =
        let
          val n = Vector.length cs
        in
          if n < 3 then []
          else
            let
              val c0 = Vector.sub (cs, 0)
              fun loop (i, acc) =
                if i + 1 >= n then List.rev acc
                else
                  let
                    val b = Vector.sub (cs, i)
                    val c = Vector.sub (cs, i + 1)
                  in
                    loop (i + 1, {exterior = Vector.fromList [c0, b, c, c0], holes = Vector.fromList []} :: acc)
                  end
            in
              loop (1, [])
            end
        end
      fun collect (i, n, curOuter, curHoles, accPolys) =
        if i >= n then
          let
            val finalPolys =
              case curOuter of
                NONE => accPolys
              | SOME ext => {exterior = ext, holes = Vector.fromList (List.rev curHoles)} :: accPolys
          in
            List.rev finalPolys
          end
        else
          let
            val {partType, coords} = Vector.sub (parts, i)
          in
            case partType of
              OuterRing =>
                let
                  val acc' =
                    case curOuter of
                      NONE => accPolys
                    | SOME ext => {exterior = ext, holes = Vector.fromList (List.rev curHoles)} :: accPolys
                in
                  collect (i + 1, n, SOME (closeCoords coords), [], acc')
                end
            | FirstRing =>
                let
                  val acc' =
                    case curOuter of
                      NONE => accPolys
                    | SOME ext => {exterior = ext, holes = Vector.fromList (List.rev curHoles)} :: accPolys
                in
                  collect (i + 1, n, SOME (closeCoords coords), [], acc')
                end
            | InnerRing =>
                collect (i + 1, n, curOuter, closeCoords coords :: curHoles, accPolys)
            | Ring =>
                (case curOuter of
                   NONE => collect (i + 1, n, SOME (closeCoords coords), [], accPolys)
                 | SOME _ => collect (i + 1, n, curOuter, closeCoords coords :: curHoles, accPolys))
            | TriangleStrip =>
                let
                  val acc' =
                    case curOuter of
                      NONE => accPolys
                    | SOME ext => {exterior = ext, holes = Vector.fromList (List.rev curHoles)} :: accPolys
                  val tris = stripTriangles coords
                in
                  collect (i + 1, n, NONE, [], List.revAppend (tris, acc'))
                end
            | TriangleFan =>
                let
                  val acc' =
                    case curOuter of
                      NONE => accPolys
                    | SOME ext => {exterior = ext, holes = Vector.fromList (List.rev curHoles)} :: accPolys
                  val tris = fanTriangles coords
                in
                  collect (i + 1, n, NONE, [], List.revAppend (tris, acc'))
                end
          end
      val polys = collect (0, Vector.length parts, NONE, [], [])
    in
      case polys of
        [] => G.empty G.XYZ (G.MultiPolygon (Vector.fromList []))
      | [p] => G.make NONE G.XYZ (G.Polygon (SOME p))
      | ps => G.make NONE G.XYZ (G.MultiPolygon (Vector.fromList ps))
    end

  (* ---- .shp Main Header and Record Decoder ---- *)

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun i32ToIntSafe (w : Int32.int, label : string) : int =
    Int32.toInt w handle Overflow => failFmtDet ("Shapefile 32-bit integer out of range", label)

  fun parseMainHeader (lim : L.limits, shpSrc : ByteSource.source) :
      {shapeType : shape_type, fileLengthBytes : IntInf.int, bounds : shp_bounds} =
    let
      val sz = ByteSource.size shpSrc
      val _ =
        if sz < IntInf.fromInt 100 then failFmt "Shapefile .shp truncated before 100-byte header"
        else ()
      val hdr = ByteSource.readExact (shpSrc, IntInf.fromInt 0, 100)
      val fileCode = i32ToIntSafe (Binary.getI32BE (hdr, 0), "fileCode")
      val _ =
        if fileCode <> 9994 then
          failFmtDet ("invalid Shapefile .shp file code (expected 9994)", Int.toString fileCode)
        else ()
      val lenWords = Int32.toLarge (Binary.getI32BE (hdr, 24))
      val _ =
        if lenWords < IntInf.fromInt 50 then
          failFmt "invalid Shapefile .shp file length (< 50 words)"
        else ()
      val fileLenBytes = lenWords * IntInf.fromInt 2
      val _ =
        if fileLenBytes > sz then
          failFmt "Shapefile .shp header file length exceeds actual byte size"
        else ()
      val version = i32ToIntSafe (Binary.getI32LE (hdr, 28), "version")
      val _ =
        if version <> 1000 then
          failFmtDet ("unsupported Shapefile version (expected 1000)", Int.toString version)
        else ()
      val stCode = i32ToIntSafe (Binary.getI32LE (hdr, 32), "shapeType")
      val st =
        case shapeTypeFromCode stCode of
          SOME s => s
        | NONE => failFmtDet ("unsupported Shapefile shape type", Int.toString stCode)
      val _ = L.checkInputBytes (lim, IntInf.fromInt 100)
      val minX = BinaryFloat.getF64LE (hdr, 36)
      val minY = BinaryFloat.getF64LE (hdr, 44)
      val maxX = BinaryFloat.getF64LE (hdr, 52)
      val maxY = BinaryFloat.getF64LE (hdr, 60)
      val zMinRaw = BinaryFloat.getF64LE (hdr, 68)
      val zMaxRaw = BinaryFloat.getF64LE (hdr, 76)
      val mMinRaw = BinaryFloat.getF64LE (hdr, 84)
      val mMaxRaw = BinaryFloat.getF64LE (hdr, 92)
      val hasZ =
        st = PointZShape orelse st = PolyLineZShape orelse st = PolygonZShape
        orelse st = MultiPointZShape orelse st = MultiPatchShape
      val hasM =
        hasZ orelse st = PointMShape orelse st = PolyLineMShape
        orelse st = PolygonMShape orelse st = MultiPointMShape
      val bounds : shp_bounds = {
        minX = minX, minY = minY, maxX = maxX, maxY = maxY,
        minZ = if hasZ then optFiniteReal zMinRaw else NONE,
        maxZ = if hasZ then optFiniteReal zMaxRaw else NONE,
        minM = if hasM then optFiniteReal mMinRaw else NONE,
        maxM = if hasM then optFiniteReal mMaxRaw else NONE
      }
    in
      {shapeType = st, fileLengthBytes = fileLenBytes, bounds = bounds}
    end
    handle IO.Io _ => failFmt "I/O error reading Shapefile .shp header"

  fun parseRecordPayload (lim : L.limits, sridOpt : int option, buf : Word8Vector.vector) :
      G.t option * multipatch_part vector option =
    let
      val len = Word8Vector.length buf
      val _ = if len < 4 then failFmt "Shapefile record shorter than 4 bytes" else ()
      val stCode = i32ToIntSafe (Binary.getI32LE (buf, 0), "recordShapeType")
      val st =
        case shapeTypeFromCode stCode of
          SOME s => s
        | NONE => failFmtDet ("unknown record shape type", Int.toString stCode)
      fun checkMinBytes need =
        if len < need then
          failFmt ("Shapefile record truncated (needed " ^ Int.toString need
                   ^ " bytes, got " ^ Int.toString len ^ ")")
        else ()
      fun readInt32NonNeg (off, label) =
        let val w = Binary.getI32LE (buf, off) in
          if Int32.< (w, Int32.fromInt 0) then
            failFmtDet ("negative count in Shapefile record", label)
          else
            Int32.toInt w handle Overflow => failLim ("Shapefile count exceeds 31-bit int: " ^ label)
        end
      fun readXY off =
        let
          val x = BinaryFloat.getF64LE (buf, off)
          val y = BinaryFloat.getF64LE (buf, off + 8)
        in
          if Real.isFinite x andalso Real.isFinite y then (x, y)
          else failFmt "non-finite X/Y coordinate in Shapefile record"
        end
      fun readZ off =
        let val z = BinaryFloat.getF64LE (buf, off) in
          if Real.isFinite z then z
          else failFmt "non-finite Z coordinate in Shapefile record"
        end
      fun decodePolyBase (hasZ : bool, hasM : bool, isMultiPatch : bool, isPolygon : bool) =
        let
          val _ = checkMinBytes 44
          val numParts = readInt32NonNeg (36, "numParts")
          val numPoints = readInt32NonNeg (40, "numPoints")
          val _ = L.checkParts (lim, numParts)
          val _ = if isPolygon then L.checkRings (lim, numParts) else ()
          val _ = L.checkCoords (lim, numPoints)
          val partsBytes = IntInf.fromInt numParts * IntInf.fromInt 4
          val partTypesBytes = if isMultiPatch then partsBytes else IntInf.fromInt 0
          val ptsBytes = IntInf.fromInt numPoints * IntInf.fromInt 16
          val zBytes = if hasZ then IntInf.fromInt 16 + IntInf.fromInt numPoints * IntInf.fromInt 8 else IntInf.fromInt 0
          val minNeeded = IntInf.fromInt 44 + partsBytes + partTypesBytes + ptsBytes + zBytes
          val _ =
            if minNeeded > IntInf.fromInt len then
              failFmt "Shapefile PolyLine/Polygon/MultiPatch header counts exceed record length"
            else ()
          val partsOff = 44
          val partTypesOff = partsOff + numParts * 4
          val ptsOff = partTypesOff + (if isMultiPatch then numParts * 4 else 0)
          val zOff = ptsOff + numPoints * 16 + 16
          val mOffBase = ptsOff + numPoints * 16 + (if hasZ then 16 + numPoints * 8 else 0)
          val hasActualM =
            hasM andalso IntInf.fromInt mOffBase + IntInf.fromInt 16 + IntInf.fromInt numPoints * IntInf.fromInt 8 <= IntInf.fromInt len
          val mOff = mOffBase + 16
          val parts = Vector.tabulate (numParts, fn i =>
            let val p = readInt32NonNeg (partsOff + i * 4, "partIndex") in
              if p > numPoints then failFmt "Shapefile part index exceeds numPoints"
              else p
            end)
          val _ =
            if numParts > 0 andalso Vector.sub (parts, 0) <> 0 then
              failFmt "Shapefile first part index must be 0"
            else ()
          val _ =
            let
              fun chkOrder i =
                if i + 1 >= numParts then ()
                else if Vector.sub (parts, i) > Vector.sub (parts, i + 1) then
                  failFmt "Shapefile part indices must be non-decreasing"
                else chkOrder (i + 1)
            in
              chkOrder 0
            end
          fun coordAt i =
            let
              val (x, y) = readXY (ptsOff + i * 16)
              val zOpt = if hasZ then SOME (readZ (zOff + i * 8)) else NONE
              val mOpt =
                if hasActualM then
                  let val mv = BinaryFloat.getF64LE (buf, mOff + i * 8)
                  in if isNoDataM mv then NONE else SOME mv end
                else NONE
            in
              {x = x, y = y, z = zOpt, m = mOpt}
            end
          val allCoords = Vector.tabulate (numPoints, coordAt)
          val anyM = hasActualM andalso Vector.exists (fn c => isSome (#m c)) allCoords
          fun slicePart i =
            let
              val s = Vector.sub (parts, i)
              val e = if i + 1 < numParts then Vector.sub (parts, i + 1) else numPoints
            in
              Vector.tabulate (e - s, fn k => Vector.sub (allCoords, s + k))
            end
          val partVecs = List.tabulate (numParts, slicePart)
          val partTypesOpt =
            if isMultiPatch then
              SOME (Vector.tabulate (numParts, fn i =>
                let val code = i32ToIntSafe (Binary.getI32LE (buf, partTypesOff + i * 4), "partType") in
                  case partTypeFromCode code of
                    SOME pt => pt
                  | NONE => failFmtDet ("unknown MultiPatch part type", Int.toString code)
                end))
            else NONE
        in
          (partVecs, partTypesOpt, anyM)
        end
    in
      case st of
        NullShape => (NONE, NONE)
      | PointShape =>
          let
            val _ = checkMinBytes 20
            val (x, y) = readXY 4
          in
            (SOME (G.make sridOpt G.XY (G.Point (SOME (G.xy (x, y))))), NONE)
          end
      | PointMShape =>
          let
            val _ = checkMinBytes 28
            val (x, y) = readXY 4
            val mv = BinaryFloat.getF64LE (buf, 20)
            val c = if isNoDataM mv then G.xy (x, y) else G.xym (x, y, mv)
            val dim = if isNoDataM mv then G.XY else G.XYM
          in
            (SOME (G.make sridOpt dim (G.Point (SOME c))), NONE)
          end
      | PointZShape =>
          let
            val _ = checkMinBytes 28
            val (x, y) = readXY 4
            val z = readZ 20
            val mOpt =
              if len >= 36 then
                let val mv = BinaryFloat.getF64LE (buf, 28)
                in if isNoDataM mv then NONE else SOME mv end
              else NONE
            val (c, dim) =
              case mOpt of
                NONE => (G.xyz (x, y, z), G.XYZ)
              | SOME m => (G.xyzm (x, y, z, m), G.XYZM)
          in
            (SOME (G.make sridOpt dim (G.Point (SOME c))), NONE)
          end
      | MultiPointShape =>
          let
            val _ = checkMinBytes 40
            val n = readInt32NonNeg (36, "MultiPoint numPoints")
            val _ = L.checkCoords (lim, n)
            val need = IntInf.fromInt 40 + IntInf.fromInt n * IntInf.fromInt 16
            val _ = if need > IntInf.fromInt len then failFmt "MultiPoint counts exceed record length" else ()
            val cs = Vector.tabulate (n, fn i => let val (x, y) = readXY (40 + i * 16) in G.xy (x, y) end)
          in
            (SOME (G.make sridOpt G.XY (G.MultiPoint cs)), NONE)
          end
      | MultiPointMShape =>
          let
            val _ = checkMinBytes 40
            val n = readInt32NonNeg (36, "MultiPointM numPoints")
            val _ = L.checkCoords (lim, n)
            val baseNeed = IntInf.fromInt 40 + IntInf.fromInt n * IntInf.fromInt 16
            val _ = if baseNeed > IntInf.fromInt len then failFmt "MultiPointM counts exceed record length" else ()
            val mOffBase = 40 + n * 16
            val hasM = IntInf.fromInt mOffBase + IntInf.fromInt 16 + IntInf.fromInt n * IntInf.fromInt 8 <= IntInf.fromInt len
            val mOff = mOffBase + 16
            val cs = Vector.tabulate (n, fn i =>
              let
                val (x, y) = readXY (40 + i * 16)
              in
                if hasM then
                  let val mv = BinaryFloat.getF64LE (buf, mOff + i * 8) in
                    if isNoDataM mv then G.xy (x, y) else G.xym (x, y, mv)
                  end
                else G.xy (x, y)
              end)
            val anyM = hasM andalso Vector.exists (fn c => isSome (#m c)) cs
          in
            (SOME (G.make sridOpt (if anyM then G.XYM else G.XY) (G.MultiPoint cs)), NONE)
          end
      | MultiPointZShape =>
          let
            val _ = checkMinBytes 40
            val n = readInt32NonNeg (36, "MultiPointZ numPoints")
            val _ = L.checkCoords (lim, n)
            val zOffBase = 40 + n * 16
            val zNeed = IntInf.fromInt zOffBase + IntInf.fromInt 16 + IntInf.fromInt n * IntInf.fromInt 8
            val _ = if zNeed > IntInf.fromInt len then failFmt "MultiPointZ counts exceed record length" else ()
            val zOff = zOffBase + 16
            val mOffBase = zOff + n * 8
            val hasM = IntInf.fromInt mOffBase + IntInf.fromInt 16 + IntInf.fromInt n * IntInf.fromInt 8 <= IntInf.fromInt len
            val mOff = mOffBase + 16
            val cs = Vector.tabulate (n, fn i =>
              let
                val (x, y) = readXY (40 + i * 16)
                val z = readZ (zOff + i * 8)
              in
                if hasM then
                  let val mv = BinaryFloat.getF64LE (buf, mOff + i * 8) in
                    if isNoDataM mv then G.xyz (x, y, z) else G.xyzm (x, y, z, mv)
                  end
                else G.xyz (x, y, z)
              end)
            val anyM = hasM andalso Vector.exists (fn c => isSome (#m c)) cs
          in
            (SOME (G.make sridOpt (if anyM then G.XYZM else G.XYZ) (G.MultiPoint cs)), NONE)
          end
      | PolyLineShape =>
          let
            val (parts, _, _) = decodePolyBase (false, false, false, false)
            val g =
              case parts of
                [single] => G.make sridOpt G.XY (G.LineString single)
              | many => G.make sridOpt G.XY (G.MultiLineString (Vector.fromList many))
          in
            (SOME g, NONE)
          end
      | PolyLineMShape =>
          let
            val (parts, _, anyM) = decodePolyBase (false, true, false, false)
            val d = if anyM then G.XYM else G.XY
            val g =
              case parts of
                [single] => G.make sridOpt d (G.LineString single)
              | many => G.make sridOpt d (G.MultiLineString (Vector.fromList many))
          in
            (SOME g, NONE)
          end
      | PolyLineZShape =>
          let
            val (parts, _, anyM) = decodePolyBase (true, true, false, false)
            val d = if anyM then G.XYZM else G.XYZ
            val g =
              case parts of
                [single] => G.make sridOpt d (G.LineString single)
              | many => G.make sridOpt d (G.MultiLineString (Vector.fromList many))
          in
            (SOME g, NONE)
          end
      | PolygonShape =>
          let val (parts, _, _) = decodePolyBase (false, false, false, true) in
            (SOME (classifyPolygonRings (sridOpt, G.XY, parts)), NONE)
          end
      | PolygonMShape =>
          let
            val (parts, _, anyM) = decodePolyBase (false, true, false, true)
            val d = if anyM then G.XYM else G.XY
          in
            (SOME (classifyPolygonRings (sridOpt, d, parts)), NONE)
          end
      | PolygonZShape =>
          let
            val (parts, _, anyM) = decodePolyBase (true, true, false, true)
            val d = if anyM then G.XYZM else G.XYZ
          in
            (SOME (classifyPolygonRings (sridOpt, d, parts)), NONE)
          end
      | MultiPatchShape =>
          let
            val (parts, partTypesOpt, _) = decodePolyBase (true, true, true, false)
            val ptypes = Option.valOf partTypesOpt
            val mpParts = Vector.fromList (listMapi (fn (i, cs) =>
              {partType = Vector.sub (ptypes, i), coords = cs}) parts)
            val g = G.withSrid sridOpt (multiPatchToGeoGeom mpParts)
          in
            (SOME g, SOME mpParts)
          end
    end

  (* ---- Streaming reader ---- *)

  datatype reader = Reader of {
    limits : L.limits,
    hdr : header,
    shp : ByteSource.source,
    shx : ByteSource.source option,
    dbfReader : Dbf.reader option,
    includeDeleted : bool,
    shpCursor : IntInf.int ref,
    closed : bool ref
  }

  fun parsePrjCrs (prjOpt : string option) : Crs.t option =
    case prjOpt of
      NONE => NONE
    | SOME s =>
        let val trimmed = Ascii.trim s in
          if String.size trimmed = 0 then NONE
          else SOME (Crs.parse trimmed)
        end

  fun openReader (opts : read_options) (srcs : read_sources) : reader =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val mainHdr = parseMainHeader (lim, #shp srcs)
      val crsOpt = parsePrjCrs (#prj srcs)
      val dbfReaderOpt =
        case #dbf srcs of
          NONE => NONE
        | SOME dbfSrc =>
            SOME (Dbf.openReader {
              limits = lim,
              cpg = #cpg srcs,
              defaultEncoding = #defaultEncoding opts,
              includeDeleted = true,
              memo = #dbt srcs
            } dbfSrc)
      val (fields, enc, dbfRecCountOpt) =
        case dbfReaderOpt of
          NONE => (Vector.fromList [], #defaultEncoding opts, NONE)
        | SOME dr =>
            let val dh = Dbf.readerHeader dr
            in (#fields dh, #encoding dh, SOME (#recordCount dh)) end
      val shxRecCountOpt =
        case #shx srcs of
          NONE => NONE
        | SOME shxSrc =>
            let
              val shxHdr = parseMainHeader (lim, shxSrc)
              val rem = #fileLengthBytes shxHdr - IntInf.fromInt 100
            in
              if rem < IntInf.fromInt 0 orelse rem mod IntInf.fromInt 8 <> IntInf.fromInt 0 then
                failFmt "Shapefile .shx length invalid"
              else
                let val cntInf = rem div IntInf.fromInt 8 in
                  if cntInf > maxPlatIntInf then
                    failLim "Shapefile .shx record count exceeds platform int"
                  else SOME (IntInf.toInt cntInf)
                end
            end
      val recCountOpt =
        case shxRecCountOpt of
          SOME n => SOME n
        | NONE => dbfRecCountOpt
      val hdr : header = {
        shapeType = #shapeType mainHdr,
        fileLengthBytes = #fileLengthBytes mainHdr,
        bounds = #bounds mainHdr,
        crs = crsOpt,
        fields = fields,
        encoding = enc,
        recordCount = recCountOpt
      }
    in
      Reader {
        limits = lim,
        hdr = hdr,
        shp = #shp srcs,
        shx = #shx srcs,
        dbfReader = dbfReaderOpt,
        includeDeleted = #includeDeleted opts,
        shpCursor = ref (IntInf.fromInt 100),
        closed = ref false
      }
    end

  fun readerHeader (Reader {hdr, ...}) = hdr

  fun closeReader (Reader {dbfReader, closed, ...}) =
    (closed := true;
     case dbfReader of SOME dr => Dbf.closeReader dr | NONE => ())

  fun nextFeature (Reader {limits, hdr, shp, dbfReader, includeDeleted, shpCursor, closed, ...}) : feature option =
    if !closed then failFmt "Shapefile reader is closed"
    else
      let
        val fileEnd = #fileLengthBytes hdr
        val sridOpt = Option.mapPartial Crs.epsgCode (#crs hdr)
        val fields = #fields hdr
        fun loop () =
          let val pos = !shpCursor in
            if pos >= fileEnd then NONE
            else if pos + IntInf.fromInt 8 > fileEnd then
              failFmt "truncated Shapefile record header"
            else
              let
                val rhdr = ByteSource.readExact (shp, pos, 8)
                val fid = i32ToIntSafe (Binary.getI32BE (rhdr, 0), "recordNumber")
                val contentWords = Int32.toLarge (Binary.getI32BE (rhdr, 4))
                val _ =
                  if contentWords < IntInf.fromInt 2 then
                    failFmt "Shapefile record content length < 2 words"
                  else ()
                val contentBytesInf = contentWords * IntInf.fromInt 2
                val rem = fileEnd - (pos + IntInf.fromInt 8)
                val _ =
                  if contentBytesInf > rem then
                    failFmt "Shapefile record length exceeds remaining .shp bytes"
                  else if contentBytesInf > #maxInputBytes limits orelse contentBytesInf > maxPlatIntInf then
                    failLim "Shapefile record exceeds GisLimits.maxInputBytes"
                  else ()
                val contentBytes = IntInf.toInt contentBytesInf
                val payload = ByteSource.readExact (shp, pos + IntInf.fromInt 8, contentBytes)
                val _ = shpCursor := pos + IntInf.fromInt 8 + contentBytesInf
                val (geomOpt, mpOpt) = parseRecordPayload (limits, sridOpt, payload)
                val (deleted, attrs) =
                  case dbfReader of
                    NONE => (false, [])
                  | SOME dr =>
                      (case Dbf.nextRow dr of
                         NONE => (false, [])
                       | SOME r => (#deleted r, Dbf.rowToAssoc (fields, r)))
              in
                if deleted andalso not includeDeleted then loop ()
                else SOME {fid = fid, geometry = geomOpt, multiPatch = mpOpt, attributes = attrs}
              end
          end
      in
        loop ()
      end
      handle IO.Io _ => failFmt "I/O error reading Shapefile record"

  fun readFeatureAt (Reader {limits, hdr, shx, shp, dbfReader, closed, ...}, idx : int) : feature =
    if !closed then failFmt "Shapefile reader is closed"
    else
      case shx of
        NONE => failFmt "random-access readFeatureAt requires .shx index source"
      | SOME shxSrc =>
          let
            val ssz = ByteSource.size shxSrc
            val entryOff = IntInf.fromInt 100 + IntInf.fromInt idx * IntInf.fromInt 8
            val _ =
              if idx < 0 orelse entryOff + IntInf.fromInt 8 > ssz then
                failFmtDet ("Shapefile .shx index out of range", Int.toString idx)
              else ()
            val recEntry = ByteSource.readExact (shxSrc, entryOff, 8)
            val offWords = Int32.toLarge (Binary.getI32BE (recEntry, 0))
            val lenWords = Int32.toLarge (Binary.getI32BE (recEntry, 4))
            val offBytes = offWords * IntInf.fromInt 2
            val lenBytesInf = lenWords * IntInf.fromInt 2
            val shpSize = #fileLengthBytes hdr
            val _ =
              if offWords < IntInf.fromInt 50 orelse lenWords < IntInf.fromInt 2
                 orelse offBytes + IntInf.fromInt 8 + lenBytesInf > shpSize
              then failFmt "Shapefile .shx entry points out of bounds"
              else if lenBytesInf > #maxInputBytes limits orelse lenBytesInf > maxPlatIntInf then
                failLim "Shapefile record exceeds GisLimits.maxInputBytes"
              else ()
            val rhdr = ByteSource.readExact (shp, offBytes, 8)
            val fid = i32ToIntSafe (Binary.getI32BE (rhdr, 0), "recordNumber")
            val shpContentWords = Int32.toLarge (Binary.getI32BE (rhdr, 4))
            val _ =
              if shpContentWords <> lenWords then
                failFmt "Shapefile .shx record length disagrees with .shp record header"
              else ()
            val payload = ByteSource.readExact (shp, offBytes + IntInf.fromInt 8, IntInf.toInt lenBytesInf)
            val sridOpt = Option.mapPartial Crs.epsgCode (#crs hdr)
            val (geomOpt, mpOpt) = parseRecordPayload (limits, sridOpt, payload)
            val attrs =
              case dbfReader of
                NONE => []
              | SOME dr => Dbf.rowToAssoc (#fields hdr, Dbf.readRowAt (dr, idx))
          in
            {fid = fid, geometry = geomOpt, multiPatch = mpOpt, attributes = attrs}
          end
          handle IO.Io _ => failFmt "I/O error reading indexed Shapefile record"

  fun foldFeatures opts srcs f init =
    let
      val r = openReader opts srcs
      fun loop acc =
        case nextFeature r of
          NONE => (closeReader r; acc)
        | SOME feat => loop (f (feat, acc))
    in
      loop init
      handle ex => (closeReader r; raise ex)
    end

  fun readSources opts srcs =
    let
      val lim = #limits opts
      val r = openReader opts srcs
      val hdr = readerHeader r
      val _ = L.checkInputBytes (lim, #fileLengthBytes hdr)
      val totalCoords = ref 0
      val totalFeats = ref 0
      val feats =
        let
          fun loop acc =
            case nextFeature r of
              NONE => (closeReader r; List.rev acc)
            | SOME feat =>
                let
                  val _ = totalFeats := !totalFeats + 1
                  val _ = L.checkParts (lim, !totalFeats)
                  val fc = case #geometry feat of SOME g => G.coordCount g | NONE => 0
                  val _ = totalCoords := !totalCoords + fc
                  val _ = L.checkCoords (lim, !totalCoords)
                in
                  loop (feat :: acc)
                end
        in
          loop [] handle ex => (closeReader r; raise ex)
        end
    in
      {header = hdr, features = feats}
    end

  (* ---- Shapefile encoder & writer ---- *)

  fun inferShapeType (opts : write_options, features : feature list) : shape_type =
    case #shapeType opts of
      SOME st => st
    | NONE =>
        let
          fun fromFeat ({geometry, multiPatch, ...} : feature) =
            case multiPatch of
              SOME _ => SOME MultiPatchShape
            | NONE =>
                (case geometry of
                   NONE => NONE
                 | SOME g =>
                     let
                       val hasZ = G.hasZ (#dim g)
                       val hasM = G.hasM (#dim g)
                     in
                       case (#geom g, hasZ, hasM) of
                         (G.Point _, true, _) => SOME PointZShape
                       | (G.Point _, false, true) => SOME PointMShape
                       | (G.Point _, false, false) => SOME PointShape
                       | (G.MultiPoint _, true, _) => SOME MultiPointZShape
                       | (G.MultiPoint _, false, true) => SOME MultiPointMShape
                       | (G.MultiPoint _, false, false) => SOME MultiPointShape
                       | (G.LineString _, true, _) => SOME PolyLineZShape
                       | (G.LineString _, false, true) => SOME PolyLineMShape
                       | (G.LineString _, false, false) => SOME PolyLineShape
                       | (G.MultiLineString _, true, _) => SOME PolyLineZShape
                       | (G.MultiLineString _, false, true) => SOME PolyLineMShape
                       | (G.MultiLineString _, false, false) => SOME PolyLineShape
                       | (G.Polygon _, true, _) => SOME PolygonZShape
                       | (G.Polygon _, false, true) => SOME PolygonMShape
                       | (G.Polygon _, false, false) => SOME PolygonShape
                       | (G.MultiPolygon _, true, _) => SOME PolygonZShape
                       | (G.MultiPolygon _, false, true) => SOME PolygonMShape
                       | (G.MultiPolygon _, false, false) => SOME PolygonShape
                       | (G.GeometryCollection _, _, _) => NONE
                     end)
          fun findFirst [] = NullShape
            | findFirst (f :: fs) =
                case fromFeat f of SOME st => st | NONE => findFirst fs
        in
          findFirst features
        end

  fun inferDbfFields (opts : write_options, features : feature list) : Dbf.field_desc vector =
    case #fields opts of
      SOME fs => fs
    | NONE =>
        let
          val namesRev : string list ref = ref []
          val typesMap : (Dbf.field_type option * int * int) StringMap.map ref = ref StringMap.empty
          fun observe (name, v) =
            let
              val shortName =
                if String.size name > 11 then String.substring (name, 0, 11)
                else if String.size name = 0 then "FIELD"
                else name
              val (ftOpt, len, dec) =
                case v of
                  Dbf.DbfNull => (NONE, 1, 0)
                | Dbf.DbfString s => (SOME Dbf.CharField, Int.max (1, Int.min (254, String.size s * 2 + 8)), 0)
                | Dbf.DbfInt n => (SOME Dbf.NumericField, Int.max (11, String.size (IntInf.toString n) + 1), 0)
                | Dbf.DbfFloat _ => (SOME Dbf.FloatField, 19, 8)
                | Dbf.DbfBool _ => (SOME Dbf.LogicalField, 1, 0)
                | Dbf.DbfDate _ => (SOME Dbf.DateField, 8, 0)
                | Dbf.DbfMemo _ => (SOME Dbf.MemoField, 10, 0)
            in
              case StringMap.find (!typesMap, shortName) of
                NONE =>
                  (namesRev := shortName :: !namesRev;
                   typesMap := StringMap.insert (!typesMap, shortName, (ftOpt, len, dec)))
              | SOME (ft0Opt, len0, dec0) =>
                  let
                    val ft' =
                      case (ft0Opt, ftOpt) of
                        (NONE, x) => x
                      | (x, NONE) => x
                      | (SOME ft0, SOME ft) =>
                          if ft0 = ft then SOME ft0
                          else if (ft0 = Dbf.NumericField andalso ft = Dbf.FloatField)
                                  orelse (ft0 = Dbf.FloatField andalso ft = Dbf.NumericField) then SOME Dbf.FloatField
                          else SOME Dbf.CharField
                    val dec' = Int.max (dec0, dec)
                    val len' = Int.min (254, Int.max (Int.max (len0, len), dec' + 2))
                  in
                    typesMap := StringMap.insert (!typesMap, shortName, (ft', len', dec'))
                  end
            end
          val () = List.app (fn f => List.app observe (#attributes f)) features
          val names = List.rev (!namesRev)
        in
          case names of
            [] => Vector.fromList [Dbf.makeField ("FID", Dbf.NumericField, 11, 0)]
          | _ => Vector.fromList (List.map (fn nm =>
              let val (ftOpt, len, dec) = StringMap.lookup (!typesMap, nm)
              in Dbf.makeField (nm, Option.getOpt (ftOpt, Dbf.CharField), Int.min (254, len), dec) end) names)
        end

  fun coordsBounds (cs : G.coord vector) =
    let
      val n = Vector.length cs
      fun loop (i, minX, minY, maxX, maxY, minZ, maxZ, minM, maxM) =
        if i >= n then (minX, minY, maxX, maxY, minZ, maxZ, minM, maxM)
        else
          let
            val c = Vector.sub (cs, i)
            val x = #x c
            val y = #y c
            val z = Option.getOpt (#z c, 0.0)
            val _ =
              if not (Real.isFinite x) orelse not (Real.isFinite y) orelse not (Real.isFinite z) then
                E.fail (E.InvalidGeometry, "non-finite coordinate in Shapefile write")
              else ()
            val m = Option.getOpt (#m c, noDataM)
          in
            loop (i + 1,
                  Real.min (minX, x), Real.min (minY, y),
                  Real.max (maxX, x), Real.max (maxY, y),
                  Real.min (minZ, z), Real.max (maxZ, z),
                  if isNoDataM m then minM else Real.min (minM, m),
                  if isNoDataM m then maxM else Real.max (maxM, m))
          end
    in
      loop (0, Real.posInf, Real.posInf, Real.negInf, Real.negInf,
               Real.posInf, Real.negInf, Real.posInf, Real.negInf)
    end

  fun encodePolyOrLineRecord (st : shape_type, parts : G.coord vector list,
                              partTypesOpt : multipatch_part_type vector option) : Word8Vector.vector =
    let
      val isZ =
        st = PolyLineZShape orelse st = PolygonZShape orelse st = MultiPatchShape
      val isM =
        isZ orelse st = PolyLineMShape orelse st = PolygonMShape
      val isMp = st = MultiPatchShape
      val numParts = List.length parts
      val numPoints = List.foldl (fn (v, a) => a + Vector.length v) 0 parts
      val allCoords = Vector.concat parts
      val (minX, minY, maxX, maxY, minZ, maxZ, minM0, maxM0) =
        if numPoints = 0 then (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, noDataM, noDataM)
        else coordsBounds allCoords
      val (minM, maxM) =
        if Real.isFinite minM0 andalso Real.isFinite maxM0 andalso minM0 <= maxM0 then (minM0, maxM0)
        else (noDataM, noDataM)
      val buf = ByteBuf.new (44 + numParts * 8 + numPoints * 32 + 32)
      val _ = (
        ByteBuf.pushU32LE (buf, Word32.fromInt (shapeTypeCode st));
        ByteBuf.pushF64LE (buf, minX);
        ByteBuf.pushF64LE (buf, minY);
        ByteBuf.pushF64LE (buf, maxX);
        ByteBuf.pushF64LE (buf, maxY);
        ByteBuf.pushU32LE (buf, Word32.fromInt numParts);
        ByteBuf.pushU32LE (buf, Word32.fromInt numPoints)
      )
      val _ =
        let
          fun pushOffsets (_, []) = ()
            | pushOffsets (acc, p :: ps) =
                (ByteBuf.pushU32LE (buf, Word32.fromInt acc);
                 pushOffsets (acc + Vector.length p, ps))
        in
          pushOffsets (0, parts)
        end
      val _ =
        if isMp then
          Vector.app (fn pt => ByteBuf.pushU32LE (buf, Word32.fromInt (partTypeCode pt)))
            (Option.valOf partTypesOpt)
        else ()
      val _ = Vector.app (fn c => (ByteBuf.pushF64LE (buf, #x c); ByteBuf.pushF64LE (buf, #y c))) allCoords
      val _ =
        if isZ then
          (ByteBuf.pushF64LE (buf, minZ);
           ByteBuf.pushF64LE (buf, maxZ);
           Vector.app (fn c => ByteBuf.pushF64LE (buf, Option.getOpt (#z c, 0.0))) allCoords)
        else ()
      val _ =
        if isM then
          (ByteBuf.pushF64LE (buf, minM);
           ByteBuf.pushF64LE (buf, maxM);
           Vector.app (fn c => ByteBuf.pushF64LE (buf, Option.getOpt (#m c, noDataM))) allCoords)
        else ()
    in
      ByteBuf.toVector buf
    end

  fun encodeRecord (st : shape_type, feat : feature) : Word8Vector.vector =
    case (#geometry feat, #multiPatch feat) of
      (_, SOME mpParts) =>
        if st <> MultiPatchShape then
          failFmt "MultiPatch feature written to non-MultiPatch Shapefile"
        else
          let
            val parts = Vector.foldr (fn (p, acc) => #coords p :: acc) [] mpParts
            val ptypes = Vector.map #partType mpParts
          in
            encodePolyOrLineRecord (MultiPatchShape, parts, SOME ptypes)
          end
    | (NONE, NONE) =>
        let val buf = ByteBuf.new 4 in
          ByteBuf.pushU32LE (buf, 0w0);
          ByteBuf.toVector buf
        end
    | (SOME g, NONE) =>
        if G.isEmpty g then
          let val buf = ByteBuf.new 4 in
            ByteBuf.pushU32LE (buf, 0w0);
            ByteBuf.toVector buf
          end
        else
          let
            fun encMp (stMp, cs) =
              let
                val isZ = stMp = MultiPointZShape
                val isM = isZ orelse stMp = MultiPointMShape
                val n = Vector.length cs
                val (minX, minY, maxX, maxY, minZ, maxZ, minM0, maxM0) =
                  if n = 0 then (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, noDataM, noDataM)
                  else coordsBounds cs
                val (minM, maxM) =
                  if Real.isFinite minM0 andalso Real.isFinite maxM0 andalso minM0 <= maxM0 then (minM0, maxM0)
                  else (noDataM, noDataM)
                val b = ByteBuf.new (40 + n * 32 + 32)
              in
                ByteBuf.pushU32LE (b, Word32.fromInt (shapeTypeCode stMp));
                ByteBuf.pushF64LE (b, minX); ByteBuf.pushF64LE (b, minY);
                ByteBuf.pushF64LE (b, maxX); ByteBuf.pushF64LE (b, maxY);
                ByteBuf.pushU32LE (b, Word32.fromInt n);
                Vector.app (fn c => (ByteBuf.pushF64LE (b, #x c); ByteBuf.pushF64LE (b, #y c))) cs;
                if isZ then
                  (ByteBuf.pushF64LE (b, minZ); ByteBuf.pushF64LE (b, maxZ);
                   Vector.app (fn c => ByteBuf.pushF64LE (b, Option.getOpt (#z c, 0.0))) cs)
                else ();
                if isM then
                  (ByteBuf.pushF64LE (b, minM); ByteBuf.pushF64LE (b, maxM);
                   Vector.app (fn c => ByteBuf.pushF64LE (b, Option.getOpt (#m c, noDataM))) cs)
                else ();
                ByteBuf.toVector b
              end
            fun isPolyLineSt s = s = PolyLineShape orelse s = PolyLineZShape orelse s = PolyLineMShape
            fun isPolygonSt s = s = PolygonShape orelse s = PolygonZShape orelse s = PolygonMShape
            fun isMultiPtSt s = s = MultiPointShape orelse s = MultiPointZShape orelse s = MultiPointMShape
          in
            case (st, #geom g) of
              (PointShape, G.Point (SOME c)) =>
                let
                  val _ =
                    if Real.isFinite (#x c) andalso Real.isFinite (#y c) then ()
                    else E.fail (E.InvalidGeometry, "non-finite coordinate in Shapefile write")
                  val b = ByteBuf.new 20
                in
                  ByteBuf.pushU32LE (b, 0w1);
                  ByteBuf.pushF64LE (b, #x c);
                  ByteBuf.pushF64LE (b, #y c);
                  ByteBuf.toVector b
                end
            | (PointMShape, G.Point (SOME c)) =>
                let
                  val _ =
                    if Real.isFinite (#x c) andalso Real.isFinite (#y c) then ()
                    else E.fail (E.InvalidGeometry, "non-finite coordinate in Shapefile write")
                  val b = ByteBuf.new 28
                in
                  ByteBuf.pushU32LE (b, 0w21);
                  ByteBuf.pushF64LE (b, #x c);
                  ByteBuf.pushF64LE (b, #y c);
                  ByteBuf.pushF64LE (b, Option.getOpt (#m c, noDataM));
                  ByteBuf.toVector b
                end
            | (PointZShape, G.Point (SOME c)) =>
                let
                  val z = Option.getOpt (#z c, 0.0)
                  val _ =
                    if Real.isFinite (#x c) andalso Real.isFinite (#y c) andalso Real.isFinite z then ()
                    else E.fail (E.InvalidGeometry, "non-finite coordinate in Shapefile write")
                  val b = ByteBuf.new 36
                in
                  ByteBuf.pushU32LE (b, 0w11);
                  ByteBuf.pushF64LE (b, #x c);
                  ByteBuf.pushF64LE (b, #y c);
                  ByteBuf.pushF64LE (b, z);
                  ByteBuf.pushF64LE (b, Option.getOpt (#m c, noDataM));
                  ByteBuf.toVector b
                end
            | (_, G.MultiPoint cs) =>
                if isMultiPtSt st then encMp (st, cs)
                else failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
            | (_, G.LineString cs) =>
                if isPolyLineSt st then encodePolyOrLineRecord (st, [cs], NONE)
                else failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
            | (_, G.MultiLineString ls) =>
                if isPolyLineSt st then encodePolyOrLineRecord (st, Vector.foldr (op ::) [] ls, NONE)
                else failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
            | (_, G.Polygon (SOME {exterior, holes})) =>
                if isPolygonSt st then
                  let
                    val ext = orientRingCcw false exterior
                    val hs = Vector.foldr (fn (h, a) => orientRingCcw true h :: a) [] holes
                  in
                    encodePolyOrLineRecord (st, ext :: hs, NONE)
                  end
                else failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
            | (_, G.MultiPolygon ps) =>
                if isPolygonSt st then
                  let
                    val parts =
                      Vector.foldr (fn ({exterior, holes}, acc) =>
                        orientRingCcw false exterior ::
                        Vector.foldr (fn (h, ha) => orientRingCcw true h :: ha) acc holes) [] ps
                  in
                    encodePolyOrLineRecord (st, parts, NONE)
                  end
                else failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
            | _ => failFmtDet ("geometry incompatible with Shapefile shape type", G.geomTypeName g)
          end

  fun writeMainHeader (st : shape_type, fileLenWords : int, b : shp_bounds) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 100
      val _ = (
        ByteBuf.pushU32BE (buf, Word32.fromInt 9994);
        ByteBuf.pushZeros (buf, 20);
        ByteBuf.pushU32BE (buf, Word32.fromInt fileLenWords);
        ByteBuf.pushU32LE (buf, Word32.fromInt 1000);
        ByteBuf.pushU32LE (buf, Word32.fromInt (shapeTypeCode st));
        ByteBuf.pushF64LE (buf, #minX b);
        ByteBuf.pushF64LE (buf, #minY b);
        ByteBuf.pushF64LE (buf, #maxX b);
        ByteBuf.pushF64LE (buf, #maxY b);
        ByteBuf.pushF64LE (buf, Option.getOpt (#minZ b, 0.0));
        ByteBuf.pushF64LE (buf, Option.getOpt (#maxZ b, 0.0));
        ByteBuf.pushF64LE (buf, Option.getOpt (#minM b, 0.0));
        ByteBuf.pushF64LE (buf, Option.getOpt (#maxM b, 0.0))
      )
    in
      ByteBuf.toVector buf
    end

  fun computeDatasetBounds (features : feature list) : shp_bounds =
    let
      val ptsList =
        List.foldr (fn (f, acc) =>
          case #geometry f of
            SOME g => G.toPoints g :: acc
          | NONE =>
              (case #multiPatch f of
                 SOME parts => Vector.foldr (fn (p, pa) => #coords p :: pa) acc parts
               | NONE => acc)) [] features
      val all = Vector.concat ptsList
    in
      if Vector.length all = 0 then
        {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0,
         minZ = NONE, maxZ = NONE, minM = NONE, maxM = NONE}
      else
        let
          val (minX, minY, maxX, maxY, minZ, maxZ, minM, maxM) = coordsBounds all
          val hasZ = Vector.exists (fn c => isSome (#z c)) all
          val hasM = Vector.exists (fn c => isSome (#m c)) all andalso Real.isFinite minM andalso minM <= maxM
        in
          {
            minX = minX, minY = minY, maxX = maxX, maxY = maxY,
            minZ = if hasZ then SOME minZ else NONE,
            maxZ = if hasZ then SOME maxZ else NONE,
            minM = if hasM then SOME minM else NONE,
            maxM = if hasM then SOME maxM else NONE
          }
        end
    end

  fun writeSinks (opts : write_options) (sinks : write_sinks) (features : feature list) : unit =
    let
      val st = inferShapeType (opts, features)
      val fields = inferDbfFields (opts, features)
      val bounds = computeDatasetBounds features
      val encodedRecs = List.map (fn f => encodeRecord (st, f)) features
      val totalRecWords = List.foldl (fn (r, acc) => acc + 4 + (Word8Vector.length r) div 2) 0 encodedRecs
      val shpLenWords = 50 + totalRecWords
      val shxLenWords = 50 + 4 * List.length encodedRecs
      val shpHdr = writeMainHeader (st, shpLenWords, bounds)
      val shxHdr = writeMainHeader (st, shxLenWords, bounds)
      val _ = ByteSink.writeBytes (#shp sinks, shpHdr)
      val _ = case #shx sinks of SOME sx => ByteSink.writeBytes (sx, shxHdr) | NONE => ()
      val curWordOff = ref 50
      val _ = listAppi (fn (i, recBytes) =>
        let
          val recNum = i + 1
          val contentWords = Word8Vector.length recBytes div 2
          val rh = ByteBuf.new 8
          val _ = (
            ByteBuf.pushU32BE (rh, Word32.fromInt recNum);
            ByteBuf.pushU32BE (rh, Word32.fromInt contentWords)
          )
        in
          ByteSink.writeBytes (#shp sinks, ByteBuf.toVector rh);
          ByteSink.writeBytes (#shp sinks, recBytes);
          (case #shx sinks of
             SOME sx =>
               let val se = ByteBuf.new 8 in
                 ByteBuf.pushU32BE (se, Word32.fromInt (!curWordOff));
                 ByteBuf.pushU32BE (se, Word32.fromInt contentWords);
                 ByteSink.writeBytes (sx, ByteBuf.toVector se)
               end
           | NONE => ());
          curWordOff := !curWordOff + 4 + contentWords
        end) encodedRecs
      val _ = ByteSink.flush (#shp sinks)
      val _ = case #shx sinks of SOME sx => ByteSink.flush sx | NONE => ()
      val _ =
        case #dbf sinks of
          NONE => ()
        | SOME dbfSink =>
            let
              val dbfRows =
                listMapi (fn (i, f : feature) =>
                  let
                    fun attrKeyMatches (k, fname) =
                      k = fname orelse (String.size k > 11 andalso String.substring (k, 0, 11) = fname)
                    val vals = Vector.map (fn (fd : Dbf.field_desc) =>
                      case List.find (fn (k, _) => attrKeyMatches (k, #name fd)) (#attributes f) of
                        SOME (_, v) => v
                      | NONE =>
                          if #name fd = "FID" andalso #fieldType fd = Dbf.NumericField then
                            Dbf.DbfInt (IntInf.fromInt (if #fid f > 0 then #fid f else i + 1))
                          else Dbf.DbfNull) fields
                  in
                    {deleted = false, values = vals}
                  end) features
              val dbfOpts : Dbf.write_options = {
                encoding = #encoding opts,
                version = 0x03,
                lastUpdate = NONE,
                memoSink = #dbt sinks
              }
            in
              Dbf.writeToSink dbfOpts dbfSink (fields, dbfRows)
            end
      val _ =
        case (#prj sinks, #crs opts) of
          (SOME writePrj, SOME crs) => writePrj (Crs.toWkt1 crs)
        | _ => ()
      val _ =
        case #cpg sinks of
          SOME writeCpg => writeCpg (Dbf.codepageName (#encoding opts))
        | NONE => ()
    in
      ()
    end

  (* ---- Filesystem read/write ---- *)

  fun stripShpExt (path : string) : string =
    let val n = String.size path in
      if n >= 4 andalso Ascii.eqIgnoreCase (String.substring (path, n - 4, 4), ".shp") then
        String.substring (path, 0, n - 4)
      else path
    end

  fun fileExists p = OS.FileSys.access (p, [OS.FileSys.A_READ])

  fun findSidecar (stem : string, exts : string list) : string option =
    List.find fileExists (List.map (fn e => stem ^ e) exts)

  fun readBoundedText (lim : L.limits) (p : string) : string =
    let
      val sz = IntInf.fromLarge (Position.toLarge (OS.FileSys.fileSize p))
      val _ = L.checkInputBytes (lim, sz)
    in
      FileIo.readText p
    end

  fun readFileWith (opts : read_options) (path : string) : dataset =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val stem = stripShpExt path
      val shpPath =
        case findSidecar (stem, [".shp", ".SHP"]) of
          SOME p => p
        | NONE => failFmtDet ("Shapefile .shp not found", path)
      val shpSrc = ByteSource.fromFile shpPath
      val shxSrcOpt = Option.map ByteSource.fromFile (findSidecar (stem, [".shx", ".SHX"]))
      val dbfSrcOpt = Option.map ByteSource.fromFile (findSidecar (stem, [".dbf", ".DBF"]))
      val dbtSrcOpt = Option.map ByteSource.fromFile (findSidecar (stem, [".dbt", ".DBT"]))
      val prjOpt = Option.map (readBoundedText lim) (findSidecar (stem, [".prj", ".PRJ"]))
      val cpgOpt = Option.map (readBoundedText lim) (findSidecar (stem, [".cpg", ".CPG"]))
      fun closeAll () =
        (ByteSource.close shpSrc;
         Option.app ByteSource.close shxSrcOpt;
         Option.app ByteSource.close dbfSrcOpt;
         Option.app ByteSource.close dbtSrcOpt)
    in
      (let
         val ds = readSources opts {
           shp = shpSrc,
           shx = shxSrcOpt,
           dbf = dbfSrcOpt,
           prj = prjOpt,
           cpg = cpgOpt,
           dbt = dbtSrcOpt
         }
       in
         closeAll ();
         ds
       end)
      handle ex => (closeAll (); raise ex)
    end
    handle IO.Io {name, ...} => failFmtDet ("I/O error opening Shapefile", name)

  fun readFile path = readFileWith defaultReadOptions path

  fun writeFile (opts : write_options) (path : string) (features : feature list) : unit =
    let
      val stem = stripShpExt path
      val hasMemo =
        case #fields opts of
          SOME fs => Vector.exists (fn f => #fieldType f = Dbf.MemoField) fs
        | NONE => List.exists (fn f =>
            List.exists (fn (_, Dbf.DbfMemo _) => true | _ => false) (#attributes f)) features
      val shpSink = ByteSink.toFile (stem ^ ".shp")
      val shxSink = ByteSink.toFile (stem ^ ".shx")
      val dbfSink = ByteSink.toFile (stem ^ ".dbf")
      val dbtSink = if hasMemo then SOME (ByteSink.toFile (stem ^ ".dbt")) else NONE
      fun closeAll () =
        (ByteSink.close shpSink;
         ByteSink.close shxSink;
         ByteSink.close dbfSink;
         Option.app ByteSink.close dbtSink)
    in
      (writeSinks opts {
         shp = shpSink,
         shx = SOME shxSink,
         dbf = SOME dbfSink,
         prj = SOME (fn s => FileIo.writeText (stem ^ ".prj", s)),
         cpg = SOME (fn s => FileIo.writeText (stem ^ ".cpg", s)),
         dbt = dbtSink
       } features;
       closeAll ())
      handle ex => (closeAll (); raise ex)
    end

  (* ---- .shp.zip support over lib/zip ---- *)

  fun zipReadOpts (lim : L.limits) : Zip.read_options =
    let
      val _ = L.validate lim
      val maxB = #maxInputBytes lim
      val def = Zip.defaultLimits
      val zlim : Zip.limits = {
        maxEntries = SOME 1024,
        maxEntryUncompressed = SOME maxB,
        maxTotalUncompressed = SOME (maxB * IntInf.fromInt 4),
        maxCompressionRatio = SOME 100,
        ratioMinBytes = #ratioMinBytes def,
        maxLzmaDictBytes = #maxLzmaDictBytes def,
        maxZstdWindowBytes = #maxZstdWindowBytes def,
        maxExtraBytes = #maxExtraBytes def,
        maxCommentBytes = #maxCommentBytes def,
        allowOverlappingEntries = false,
        allowDuplicateNames = false,
        allowPrefixBytes = #allowPrefixBytes def,
        allowTrailingBytes = #allowTrailingBytes def,
        checkLocalCentralConsistency = true,
        iso21320Only = false
      }
    in
      {
        limits = zlim,
        legacyEncoding = #legacyEncoding Zip.defaultReadOptions,
        utf8Mode = #utf8Mode Zip.defaultReadOptions,
        codecs = []
      }
    end

  fun splitExtLower (name : string) : string * string =
    let
      val n = String.size name
      fun findDot i =
        if i <= 0 then NONE
        else if String.sub (name, i - 1) = #"." then SOME (i - 1)
        else if String.sub (name, i - 1) = #"/" then NONE
        else findDot (i - 1)
    in
      case findDot n of
        NONE => (Ascii.toLower name, "")
      | SOME dot =>
          (Ascii.toLower (String.substring (name, 0, dot)),
           Ascii.toLower (String.substring (name, dot, n - dot)))
    end

  fun isSafeZipEntryName (name : string) : bool =
    let
      val n = String.size name
    in
      n > 0
      andalso String.sub (name, 0) <> #"/"
      andalso String.sub (name, 0) <> #"\\"
      andalso not (Char.contains name #"\000")
      andalso not (Char.contains name #"\\")
      andalso not (List.exists (fn seg => seg = "..") (String.fields (fn c => c = #"/") name))
    end

  fun readZipSource (opts : read_options) (src : ByteSource.source) : dataset =
    let
      val lim = #limits opts
      val zopts = zipReadOpts lim
      val arch = Zip.openSource zopts src
        handle Zip.ZipError {kind, message, ...} =>
          (case kind of
             Zip.OutputLimitExceeded => failLim message
           | Zip.RatioLimitExceeded => failLim message
           | Zip.EntryLimitExceeded => failLim message
           | Zip.CodecLimitExceeded => failLim message
           | _ => failFmtDet ("ZIP Shapefile error", message))
      fun runWithArch () =
        let
          val rawEntries = Zip.entries arch
          val _ = List.app (fn (e : Zip.entry) =>
            if not (isSafeZipEntryName (#name e)) then
              failFmtDet ("unsafe ZIP entry path in Shapefile archive", #name e)
            else ()) rawEntries
          val allEntries =
            List.filter (fn (e : Zip.entry) =>
              #kind e = ZipFormat.File andalso not (String.isPrefix "__MACOSX/" (#name e)))
              rawEntries
          val shpEntry =
            case List.find (fn e => #2 (splitExtLower (#name e)) = ".shp") allEntries of
              SOME e => e
            | NONE => failFmt "ZIP archive contains no .shp entry"
          val (baseStem, _) = splitExtLower (#name shpEntry)
          fun findByExt ext =
            case List.find (fn e =>
                   let val (s, ex) = splitExtLower (#name e)
                   in s = baseStem andalso ex = ext end) allEntries of
              SOME e => SOME e
            | NONE => List.find (fn e => #2 (splitExtLower (#name e)) = ext) allEntries
          fun readEntryBytes e =
            Zip.readEntry (arch, e)
            handle Zip.ZipError {kind, message, ...} =>
              (case kind of
                 Zip.OutputLimitExceeded => failLim message
               | Zip.RatioLimitExceeded => failLim message
               | _ => failFmtDet ("ZIP Shapefile entry error", message))
          val shpBytes = readEntryBytes shpEntry
          val shxSrcOpt = Option.map (ByteSource.fromBytes o readEntryBytes) (findByExt ".shx")
          val dbfSrcOpt = Option.map (ByteSource.fromBytes o readEntryBytes) (findByExt ".dbf")
          val dbtSrcOpt = Option.map (ByteSource.fromBytes o readEntryBytes) (findByExt ".dbt")
          val prjOpt = Option.map (Byte.bytesToString o readEntryBytes) (findByExt ".prj")
          val cpgOpt = Option.map (Byte.bytesToString o readEntryBytes) (findByExt ".cpg")
        in
          (shpBytes, shxSrcOpt, dbfSrcOpt, prjOpt, cpgOpt, dbtSrcOpt)
        end
      val (shpBytes, shxSrcOpt, dbfSrcOpt, prjOpt, cpgOpt, dbtSrcOpt) =
        runWithArch () handle ex => (Zip.close arch; raise ex)
      val () = Zip.close arch
    in
      readSources opts {
        shp = ByteSource.fromBytes shpBytes,
        shx = shxSrcOpt,
        dbf = dbfSrcOpt,
        prj = prjOpt,
        cpg = cpgOpt,
        dbt = dbtSrcOpt
      }
    end

  fun readZipBytesWith opts bytes =
    let
      val _ = L.validate (#limits opts)
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
    in
      readZipSource opts (ByteSource.fromBytes bytes)
    end

  fun readZipBytes bytes = readZipBytesWith defaultReadOptions bytes

  fun writeZipSink (opts : write_options) (sink : ByteSink.sink) (features : feature list) : unit =
    let
      val (shpSink, finShp) = ByteSink.toBytes ()
      val (shxSink, finShx) = ByteSink.toBytes ()
      val (dbfSink, finDbf) = ByteSink.toBytes ()
      val (dbtSink, finDbt) = ByteSink.toBytes ()
      val prjText : string option ref = ref NONE
      val cpgText : string option ref = ref NONE
      val _ = writeSinks opts {
        shp = shpSink,
        shx = SOME shxSink,
        dbf = SOME dbfSink,
        prj = SOME (fn s => prjText := SOME s),
        cpg = SOME (fn s => cpgText := SOME s),
        dbt = SOME dbtSink
      } features
      val stem = if String.size (#layerName opts) = 0 then "layer" else #layerName opts
      val _ =
        if not (isSafeZipEntryName stem) orelse Char.contains stem #"/" then
          failFmtDet ("invalid Shapefile layerName", stem)
        else ()
      val zw = ZipStream.newWriter Zip.defaultWriteOptions sink
      val _ = ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".shp"), finShp ())
      val _ = ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".shx"), finShx ())
      val _ = ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".dbf"), finDbf ())
      val dbtBytes = finDbt ()
      val _ =
        if Word8Vector.length dbtBytes > 0 then
          ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".dbt"), dbtBytes)
        else ()
      val _ =
        case !prjText of
          SOME s => ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".prj"), Byte.stringToBytes s)
        | NONE => ()
      val _ =
        case !cpgText of
          SOME s => ZipStream.addEntry zw (Zip.makeEntryHeader (stem ^ ".cpg"), Byte.stringToBytes s)
        | NONE => ()
    in
      ZipStream.finishWriter zw
    end

  fun writeZipBytes opts features =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val _ = writeZipSink opts sink features
    in
      finish ()
    end
end
