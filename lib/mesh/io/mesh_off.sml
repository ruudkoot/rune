(* Princeton / CGAL / Thingi10K Object File Format (OFF, COFF, NOFF, CNOFF,
   STOFF, and binary OFF) reader and writer for `Mesh.t` and `PolyMesh.t`. *)

(* Implements: MESH_OFF *)
structure MeshOff :> MESH_OFF =
struct
  type read_options = {
    limits : MeshIoLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  type write_options = {
    binary : bool,
    writeNormals : bool,
    writeColors : bool,
    writeTexcoords : bool
  }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
    triangulateMode = PolyMesh.Earcut
  }

  val defaultWriteOptions : write_options = {
    binary = false,
    writeNormals = true,
    writeColors = true,
    writeTexcoords = true
  }

  (* ---- Helpers ---- *)

  type off_flags = {
    hasSt : bool,
    hasC : bool,
    hasN : bool,
    has4 : bool,
    isBinary : bool
  }

  fun parseHeaderKeyword (tok : string) : off_flags option =
    let
      val u = Ascii.toUpper tok
      val n = String.size u
    in
      if n < 3 orelse String.substring (u, n - 3, 3) <> "OFF" then NONE
      else
        let
          val pfx = String.substring (u, 0, n - 3)
          fun scan (i, st, c, norm, dim4) =
            if i >= String.size pfx then
              SOME {hasSt = st, hasC = c, hasN = norm, has4 = dim4, isBinary = false}
            else if i + 2 <= String.size pfx andalso String.substring (pfx, i, 2) = "ST" then
              scan (i + 2, true, c, norm, dim4)
            else
              case String.sub (pfx, i) of
                #"C" => scan (i + 1, st, true, norm, dim4)
              | #"N" => scan (i + 1, st, c, true, dim4)
              | #"4" => scan (i + 1, st, c, norm, true)
              | _ => NONE
        in
          scan (0, false, false, false, false)
        end
    end

  fun parseReal (s : string) : real =
    case MeshIoUtil.parseStrictReal s of
      MeshIoUtil.RealOk r => r
    | MeshIoUtil.RealNonFinite =>
        MeshError.fail (MeshError.Degenerate, "OFF_NONFINITE_FLOAT",
          "non-finite float '" ^ s ^ "' in OFF")
    | MeshIoUtil.RealInvalid =>
        MeshError.fail (MeshError.Syntax, "OFF_BAD_FLOAT",
          "invalid float '" ^ s ^ "' in OFF")

  fun parseInt (s : string) : int =
    case MeshIoUtil.parseStrictInt s of
      MeshIoUtil.IntOk k => k
    | MeshIoUtil.IntOverflow =>
        MeshError.fail (MeshError.LimitExceeded, "OFF_INT_OVERFLOW",
          "integer '" ^ s ^ "' overflows integer range in OFF")
    | MeshIoUtil.IntInvalid =>
        MeshError.fail (MeshError.Syntax, "OFF_BAD_INT",
          "invalid integer '" ^ s ^ "' in OFF")

  fun stripComment (s : string) : string =
    let
      val n = String.size s
      val n2 = if n > 0 andalso String.sub (s, n - 1) = #"\r" then n - 1 else n
      fun findHash i =
        if i >= n2 then n2
        else if String.sub (s, i) = #"#" then i
        else findHash (i + 1)
    in
      String.substring (s, 0, findHash 0)
    end

  fun nextAsciiLine (bytes : Word8Vector.vector, pos : int) : (string * int) option =
    let
      val n = Word8Vector.length bytes
      val start =
        if pos = 0 andalso n >= 3
           andalso Word8Vector.sub (bytes, 0) = 0wxEF
           andalso Word8Vector.sub (bytes, 1) = 0wxBB
           andalso Word8Vector.sub (bytes, 2) = 0wxBF
        then 3
        else pos
      fun scan i =
        if i >= n then
          if start >= n then NONE
          else SOME (Byte.bytesToString (Word8VectorSlice.vector
            (Word8VectorSlice.slice (bytes, start, SOME (n - start)))), n)
        else
          let val b = Word8Vector.sub (bytes, i)
          in
            if b = 0wx0A then
              SOME (Byte.bytesToString (Word8VectorSlice.vector
                (Word8VectorSlice.slice (bytes, start, SOME (i - start)))), i + 1)
            else if b = 0wx0D then
              let
                val nextIdx =
                  if i + 1 < n andalso Word8Vector.sub (bytes, i + 1) = 0wx0A then i + 2 else i + 1
              in
                SOME (Byte.bytesToString (Word8VectorSlice.vector
                  (Word8VectorSlice.slice (bytes, start, SOME (i - start)))), nextIdx)
              end
            else scan (i + 1)
          end
    in
      scan start
    end

  fun nextDataLineToks (bytes : Word8Vector.vector, pos : int) : (string list * int) option =
    case nextAsciiLine (bytes, pos) of
      NONE => NONE
    | SOME (raw, nextPos) =>
        let
          val clean = stripComment raw
          val toks = String.tokens Ascii.isSpace clean
        in
          if null toks then nextDataLineToks (bytes, nextPos)
          else SOME (toks, nextPos)
        end

  (* ---- Binary OFF decoder ---- *)

  fun decodeBinaryOff (lim : MeshIoLimits.limits, flags : off_flags,
                       bytes : Word8Vector.vector, startOff : int) : PolyMesh.t =
    let
      val len = Word8Vector.length bytes
      val needHeader = 12
    in
      if startOff + needHeader > len then
        MeshError.fail (MeshError.Format, "OFF_BINARY_TRUNCATED",
          "binary OFF header truncated")
      else
        let
          val nVerts = Int32.toInt (Binary.getI32BE (bytes, startOff))
          val nFaces = Int32.toInt (Binary.getI32BE (bytes, startOff + 4))
          val _ = Int32.toInt (Binary.getI32BE (bytes, startOff + 8))
          val () = MeshIoLimits.checkVertices (lim, nVerts)
          val () = MeshIoLimits.checkPolygons (lim, nFaces)
          val vertFloats =
            3 + (if #has4 flags then 1 else 0)
            + (if #hasN flags then 3 else 0)
            + (if #hasC flags then 4 else 0)
            + (if #hasSt flags then 2 else 0)
          val vertBytes = 4 * vertFloats
          val minVertBytes = IntInf.* (IntInf.fromInt nVerts, IntInf.fromInt vertBytes)
          val minFaceBytes = IntInf.* (IntInf.fromInt nFaces, IntInf.fromInt 20)
          val remBytes = IntInf.fromInt (len - (startOff + 12))
          val () =
            if IntInf.< (remBytes, IntInf.+ (minVertBytes, minFaceBytes)) then
              MeshError.fail (MeshError.Format, "OFF_BINARY_TRUNCATED",
                "binary OFF buffer truncated for declared vertex/face counts")
            else ()

          val posArr = RealArray.array (3 * nVerts, 0.0)
          val normOpt = if #hasN flags then SOME (RealArray.array (3 * nVerts, 0.0)) else NONE
          val colOpt = if #hasC flags then SOME (RealArray.array (4 * nVerts, 1.0)) else NONE
          val uvOpt = if #hasSt flags then SOME (RealArray.array (2 * nVerts, 0.0)) else NONE

          fun readF32 (off : int) : real =
            let val r = BinaryFloat.getF32BE (bytes, off)
            in
              if Real.isFinite r then r
              else MeshError.fail (MeshError.Degenerate, "OFF_NONFINITE_FLOAT",
                     "non-finite float in binary OFF")
            end

          fun readVerts (v : int, cur : int) : int =
            if v >= nVerts then cur
            else
              let
                val x = readF32 cur
                val y = readF32 (cur + 4)
                val z = readF32 (cur + 8)
                val off1 =
                  if #has4 flags then
                    let
                      val w = readF32 (cur + 12)
                      val (px, py, pz) =
                        if Real.abs w > 1.0e~12 andalso not (Real.== (w, 1.0)) then
                          let val (rx, ry, rz) = (x / w, y / w, z / w)
                          in
                            if Real.isFinite rx andalso Real.isFinite ry andalso Real.isFinite rz then (rx, ry, rz)
                            else MeshError.fail (MeshError.Degenerate, "OFF_NONFINITE_FLOAT",
                                   "4OFF homogeneous division produced non-finite coordinate")
                          end
                        else (x, y, z)
                    in
                      RealArray.update (posArr, 3 * v, px);
                      RealArray.update (posArr, 3 * v + 1, py);
                      RealArray.update (posArr, 3 * v + 2, pz);
                      cur + 16
                    end
                  else
                    (RealArray.update (posArr, 3 * v, x);
                     RealArray.update (posArr, 3 * v + 1, y);
                     RealArray.update (posArr, 3 * v + 2, z);
                     cur + 12)
                val off2 =
                  case normOpt of
                    NONE => off1
                  | SOME na =>
                      (RealArray.update (na, 3 * v, readF32 off1);
                       RealArray.update (na, 3 * v + 1, readF32 (off1 + 4));
                       RealArray.update (na, 3 * v + 2, readF32 (off1 + 8));
                       off1 + 12)
                val off3 =
                  case colOpt of
                    NONE => off2
                  | SOME ca =>
                      (RealArray.update (ca, 4 * v, readF32 off2);
                       RealArray.update (ca, 4 * v + 1, readF32 (off2 + 4));
                       RealArray.update (ca, 4 * v + 2, readF32 (off2 + 8));
                       RealArray.update (ca, 4 * v + 3, readF32 (off2 + 12));
                       off2 + 16)
                val off4 =
                  case uvOpt of
                    NONE => off3
                  | SOME ua =>
                      (RealArray.update (ua, 2 * v, readF32 off3);
                       RealArray.update (ua, 2 * v + 1, readF32 (off3 + 4));
                       off3 + 8)
              in
                readVerts (v + 1, off4)
              end

          val faceStart = readVerts (0, startOff + 12)
          val offsArr = Array.array (nFaces + 1, 0)
          val fpDyn = DynArray.new (3 * nFaces, 0)

          fun readFaces (f : int, cur : int) : unit =
            if f >= nFaces then ()
            else if cur + 4 > len then
              MeshError.fail (MeshError.Format, "OFF_BINARY_TRUNCATED",
                "binary OFF face count truncated")
            else
              let
                val k = Int32.toInt (Binary.getI32BE (bytes, cur))
                val () = MeshIoLimits.checkPolygonArity (lim, k)
                val needBytesInf = IntInf.+ (IntInf.fromInt 8, IntInf.* (IntInf.fromInt 4, IntInf.fromInt k))
                val () =
                  if IntInf.> (IntInf.+ (IntInf.fromInt cur, needBytesInf), IntInf.fromInt len) then
                    MeshError.fail (MeshError.Format, "OFF_BINARY_TRUNCATED",
                      "binary OFF face vertices truncated")
                  else ()
                fun cp i =
                  if i >= k then ()
                  else
                    let val vi = Int32.toInt (Binary.getI32BE (bytes, cur + 4 + 4 * i))
                    in
                      if vi < 0 orelse vi >= nVerts then
                        MeshError.fail (MeshError.InvalidIndex, "OFF_INDEX_OOB",
                          "OFF face vertex index " ^ Int.toString vi ^ " out of bounds")
                      else (DynArray.push (fpDyn, vi); cp (i + 1))
                    end
                val () = cp 0
                val nColorComps = Int32.toInt (Binary.getI32BE (bytes, cur + 4 + 4 * k))
                val () =
                  if nColorComps < 0 orelse nColorComps > 4 then
                    MeshError.fail (MeshError.Format, "OFF_BAD_FACE_COLOR_COUNT",
                      "invalid binary OFF face color count")
                  else ()
                val nextCurInf = IntInf.+ (IntInf.fromInt cur,
                  IntInf.+ (needBytesInf, IntInf.* (IntInf.fromInt 4, IntInf.fromInt nColorComps)))
                val () =
                  if IntInf.> (nextCurInf, IntInf.fromInt len) then
                    MeshError.fail (MeshError.Format, "OFF_BINARY_TRUNCATED",
                      "binary OFF face color truncated")
                  else ()
                val nextCur = IntInf.toInt nextCurInf
              in
                Array.update (offsArr, f + 1, DynArray.length fpDyn);
                readFaces (f + 1, nextCur)
              end
          val () = readFaces (0, faceStart)
          val fpVec = DynArray.toVector fpDyn
        in
          PolyMesh.fromRaw {
            name = NONE,
            positions = RealArray.vector posArr,
            normals = Option.map RealArray.vector normOpt,
            texcoords = Option.map RealArray.vector uvOpt,
            colors = Option.map RealArray.vector colOpt,
            faceOffsets = Array.vector offsArr,
            facePositions = fpVec,
            faceNormals = Option.map (fn _ => fpVec) normOpt,
            faceTexcoords = Option.map (fn _ => fpVec) uvOpt,
            faceColors = Option.map (fn _ => fpVec) colOpt,
            faceMaterialIds = NONE,
            faceSmoothingGroups = NONE
          }
        end
    end

  (* ---- ASCII OFF decoder ---- *)

  fun decodeAsciiOff (lim : MeshIoLimits.limits, flags : off_flags,
                      bytes : Word8Vector.vector, inlineRest : string list, posAfterHeader : int) : PolyMesh.t =
    let
      val (nVerts, nFaces, posAfterCounts) =
        let
          val countToksAndPos =
            if not (null inlineRest) then SOME (inlineRest, posAfterHeader)
            else nextDataLineToks (bytes, posAfterHeader)
        in
          case countToksAndPos of
            SOME (vS :: fS :: restC, p1) =>
              let
                val nv = parseInt vS
                val nf = parseInt fS
                val () =
                  case restC of
                    [] => ()
                  | eS :: _ => ignore (parseInt eS)
              in
                MeshIoLimits.checkVertices (lim, nv);
                MeshIoLimits.checkPolygons (lim, nf);
                (nv, nf, p1)
              end
          | _ =>
              MeshError.fail (MeshError.Format, "OFF_MISSING_COUNTS",
                "expected 'nVertices nFaces nEdges' in OFF header")
        end

      val needMinVertToks =
        3 + (if #has4 flags then 1 else 0)
        + (if #hasN flags then 3 else 0)
        + (if #hasC flags then 3 else 0)
        + (if #hasSt flags then 2 else 0)
      (* Guard against tiny-file huge-count OOM pre-allocation: every vertex line takes >= 2*needMinVertToks bytes
         and every face line (k v0 v1 v2) takes >= 8 bytes (minus 1 for optional trailing newline on last line). *)
      val minVertBytes = IntInf.* (IntInf.fromInt nVerts, IntInf.fromInt (2 * needMinVertToks))
      val minFaceBytes = IntInf.* (IntInf.fromInt nFaces, IntInf.fromInt 8)
      val minTotal = IntInf.+ (minVertBytes, minFaceBytes)
      val minReq = if IntInf.> (minTotal, IntInf.fromInt 0) then IntInf.- (minTotal, IntInf.fromInt 1) else IntInf.fromInt 0
      val remBytes = IntInf.fromInt (Word8Vector.length bytes - posAfterCounts)
      val () =
        if IntInf.< (remBytes, minReq) then
          MeshError.fail (MeshError.Format, "OFF_TRUNCATED_PAYLOAD",
            "ASCII OFF buffer (" ^ IntInf.toString remBytes
            ^ " bytes) shorter than minimum required for " ^ Int.toString nVerts
            ^ " vertices and " ^ Int.toString nFaces ^ " faces")
        else ()

      val posArr = RealArray.array (3 * nVerts, 0.0)
      val normOpt = if #hasN flags then SOME (RealArray.array (3 * nVerts, 0.0)) else NONE
      val colOpt = if #hasC flags then SOME (RealArray.array (4 * nVerts, 1.0)) else NONE
      val uvOpt = if #hasSt flags then SOME (RealArray.array (2 * nVerts, 0.0)) else NONE
      val maxColorVal = ref 0.0

      fun readVerts (v : int, curPos : int) : int =
        if v >= nVerts then curPos
        else
          case nextDataLineToks (bytes, curPos) of
            NONE =>
              MeshError.fail (MeshError.Format, "OFF_TRUNCATED_VERTICES",
                "unexpected EOF while reading OFF vertices")
          | SOME (toks, nextPos) =>
              let
                val vals = Vector.fromList (List.map parseReal toks)
                val nVals = Vector.length vals
                val needMin =
                  3 + (if #has4 flags then 1 else 0)
                  + (if #hasN flags then 3 else 0)
                  + (if #hasC flags then 3 else 0)
                  + (if #hasSt flags then 2 else 0)
                val () =
                  if nVals < needMin then
                    MeshError.fail (MeshError.Syntax, "OFF_BAD_VERTEX",
                      "OFF vertex line has too few coordinates")
                  else ()
                val x = Vector.sub (vals, 0)
                val y = Vector.sub (vals, 1)
                val z = Vector.sub (vals, 2)
                val idx1 =
                  if #has4 flags then
                    let
                      val w = Vector.sub (vals, 3)
                      val (px, py, pz) =
                        if Real.abs w > 1.0e~12 andalso not (Real.== (w, 1.0)) then
                          let val (rx, ry, rz) = (x / w, y / w, z / w)
                          in
                            if Real.isFinite rx andalso Real.isFinite ry andalso Real.isFinite rz then (rx, ry, rz)
                            else MeshError.fail (MeshError.Degenerate, "OFF_NONFINITE_FLOAT",
                                   "4OFF homogeneous division produced non-finite coordinate")
                          end
                        else (x, y, z)
                    in
                      RealArray.update (posArr, 3 * v, px);
                      RealArray.update (posArr, 3 * v + 1, py);
                      RealArray.update (posArr, 3 * v + 2, pz);
                      4
                    end
                  else
                    (RealArray.update (posArr, 3 * v, x);
                     RealArray.update (posArr, 3 * v + 1, y);
                     RealArray.update (posArr, 3 * v + 2, z);
                     3)
                val idx2 =
                  case normOpt of
                    NONE => idx1
                  | SOME na =>
                      (RealArray.update (na, 3 * v, Vector.sub (vals, idx1));
                       RealArray.update (na, 3 * v + 1, Vector.sub (vals, idx1 + 1));
                       RealArray.update (na, 3 * v + 2, Vector.sub (vals, idx1 + 2));
                       idx1 + 3)
                val idx3 =
                  case colOpt of
                    NONE => idx2
                  | SOME ca =>
                      let
                        val remAfterCol = if #hasSt flags then 2 else 0
                        val hasAlpha = nVals - (idx2 + remAfterCol) >= 4
                        val r = Vector.sub (vals, idx2)
                        val g = Vector.sub (vals, idx2 + 1)
                        val b = Vector.sub (vals, idx2 + 2)
                        val a = if hasAlpha then Vector.sub (vals, idx2 + 3) else ~1.0
                      in
                        maxColorVal := Real.max (!maxColorVal, Real.max (r, Real.max (g, Real.max (b, a))));
                        RealArray.update (ca, 4 * v, r);
                        RealArray.update (ca, 4 * v + 1, g);
                        RealArray.update (ca, 4 * v + 2, b);
                        RealArray.update (ca, 4 * v + 3, a);
                        idx2 + (if hasAlpha then 4 else 3)
                      end
                val () =
                  case uvOpt of
                    NONE => ()
                  | SOME ua =>
                      (RealArray.update (ua, 2 * v, Vector.sub (vals, idx3));
                       RealArray.update (ua, 2 * v + 1, Vector.sub (vals, idx3 + 1)))
              in
                readVerts (v + 1, nextPos)
              end

      val facePosStart = readVerts (0, posAfterCounts)
      val () =
        case colOpt of
          NONE => ()
        | SOME ca =>
            let
              val scale = if !maxColorVal > 1.0 then 1.0 / 255.0 else 1.0
              fun normC i =
                if i >= nVerts then ()
                else
                  let
                    val r = RealArray.sub (ca, 4 * i) * scale
                    val g = RealArray.sub (ca, 4 * i + 1) * scale
                    val b = RealArray.sub (ca, 4 * i + 2) * scale
                    val rawA = RealArray.sub (ca, 4 * i + 3)
                    val a = if rawA < 0.0 then 1.0 else rawA * scale
                  in
                    RealArray.update (ca, 4 * i, r);
                    RealArray.update (ca, 4 * i + 1, g);
                    RealArray.update (ca, 4 * i + 2, b);
                    RealArray.update (ca, 4 * i + 3, a);
                    normC (i + 1)
                  end
            in
              normC 0
            end

      val offsArr = Array.array (nFaces + 1, 0)
      val fpDyn = DynArray.new (3 * nFaces, 0)
      fun readFaces (f : int, curPos : int) : unit =
        if f >= nFaces then ()
        else
          case nextDataLineToks (bytes, curPos) of
            NONE =>
              MeshError.fail (MeshError.Format, "OFF_TRUNCATED_FACES",
                "unexpected EOF while reading OFF faces")
          | SOME (toks, nextPos) =>
              (case toks of
                 [] => readFaces (f, nextPos)
               | kS :: rest =>
                   let
                     val k = parseInt kS
                     val () = MeshIoLimits.checkPolygonArity (lim, k)
                     fun takeVerts (0, _) = ()
                       | takeVerts (rem, []) =
                           MeshError.fail (MeshError.Syntax, "OFF_BAD_FACE",
                             "OFF face line has fewer vertices than declared arity")
                       | takeVerts (rem, tok :: tl) =
                           let val vi = parseInt tok
                           in
                             if vi < 0 orelse vi >= nVerts then
                               MeshError.fail (MeshError.InvalidIndex, "OFF_INDEX_OOB",
                                 "OFF face vertex index " ^ Int.toString vi ^ " out of bounds")
                             else (DynArray.push (fpDyn, vi); takeVerts (rem - 1, tl))
                           end
                   in
                     takeVerts (k, rest);
                     Array.update (offsArr, f + 1, DynArray.length fpDyn);
                     readFaces (f + 1, nextPos)
                   end)
      val () = readFaces (0, facePosStart)
      val fpVec = DynArray.toVector fpDyn
    in
      PolyMesh.fromRaw {
        name = NONE,
        positions = RealArray.vector posArr,
        normals = Option.map RealArray.vector normOpt,
        texcoords = Option.map RealArray.vector uvOpt,
        colors = Option.map RealArray.vector colOpt,
        faceOffsets = Array.vector offsArr,
        facePositions = fpVec,
        faceNormals = Option.map (fn _ => fpVec) normOpt,
        faceTexcoords = Option.map (fn _ => fpVec) uvOpt,
        faceColors = Option.map (fn _ => fpVec) colOpt,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
    end

  fun decodePoly (opts : read_options) (bytes : Word8Vector.vector) : PolyMesh.t =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val () = MeshIoLimits.checkBufferBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
    in
      case nextDataLineToks (bytes, 0) of
        NONE => MeshError.fail (MeshError.Format, "OFF_EMPTY", "empty OFF input")
      | SOME (toks, nextPos) =>
          (case toks of
             kw :: rest =>
               (case parseHeaderKeyword kw of
                  NONE =>
                    MeshError.fail (MeshError.Format, "OFF_BAD_MAGIC",
                      "expected OFF header keyword, found '" ^ kw ^ "'")
                | SOME flags =>
                    let
                      val isBin =
                        case rest of
                          r0 :: _ => Ascii.toUpper r0 = "BINARY"
                        | [] => false
                    in
                      if isBin then
                        decodeBinaryOff (lim, flags, bytes, nextPos)
                      else
                        decodeAsciiOff (lim, flags, bytes, rest, nextPos)
                    end)
           | [] => MeshError.fail (MeshError.Format, "OFF_EMPTY", "empty OFF input"))
    end

  fun decodeMesh (opts : read_options) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val lim = #limits opts
      val pm = decodePoly opts bytes
      val m = PolyMesh.toMesh (#triangulateMode opts) pm
    in
      MeshIoLimits.checkTriangles (lim, Mesh.triangleCount m);
      m
    end

  (* ---- Encoding ---- *)

  fun fmtReal (x : real) : string =
    let
      val v = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 9)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun encodePoly (opts : write_options) (pm : PolyMesh.t) : Word8Vector.vector =
    let
      val raw = PolyMesh.toRaw pm
      val vCount = PolyMesh.vertexCount pm
      val fCount = PolyMesh.faceCount pm
      val pos = #positions raw
      val fp = #facePositions raw
      fun indicesMatch opt =
        fCount = 0 orelse
        (case opt of
           NONE => false
         | SOME iv => iv = fp)
      val normOpt =
        if #writeNormals opts andalso indicesMatch (#faceNormals raw) then
          case #normals raw of
            SOME ns => if RealVector.length ns = 3 * vCount then SOME ns else NONE
          | NONE => NONE
        else NONE
      val colOpt =
        if #writeColors opts andalso indicesMatch (#faceColors raw) then
          case #colors raw of
            SOME cs => if RealVector.length cs = 4 * vCount then SOME cs else NONE
          | NONE => NONE
        else NONE
      val uvOpt =
        if #writeTexcoords opts andalso indicesMatch (#faceTexcoords raw) then
          case #texcoords raw of
            SOME uvs => if RealVector.length uvs = 2 * vCount then SOME uvs else NONE
          | NONE => NONE
        else NONE
      val headerWord =
        (if Option.isSome uvOpt then "ST" else "")
        ^ (if Option.isSome colOpt then "C" else "")
        ^ (if Option.isSome normOpt then "N" else "")
        ^ "OFF"
    in
      if #binary opts then
        let
          val maxI32Inf = IntInf.fromLarge 2147483647
          fun toI32 (what, k) =
            if k < 0 orelse IntInf.> (IntInf.fromInt k, maxI32Inf) then
              MeshError.fail (MeshError.LimitExceeded, "OFF_I32_OVERFLOW",
                "binary OFF " ^ what ^ " (" ^ Int.toString k ^ ") exceeds int32 range")
            else Int32.fromInt k
          val (sink, finish) = ByteSink.toBytes ()
          val () = ByteSink.writeString (sink, headerWord ^ " BINARY\n")
          val hdrInts = Word8Array.array (12, 0w0)
          val () = Binary.setI32BE (hdrInts, 0, toI32 ("vertexCount", vCount))
          val () = Binary.setI32BE (hdrInts, 4, toI32 ("faceCount", fCount))
          val () = Binary.setI32BE (hdrInts, 8, Int32.fromInt 0)
          val () = ByteSink.writeBytes (sink, Word8Array.vector hdrInts)
          val fBuf = Word8Array.array (4, 0w0)
          fun writeF32 r =
            (BinaryFloat.setF32BE (fBuf, 0, r);
             ByteSink.writeBytes (sink, Word8Array.vector fBuf))
          fun writeI32 k =
            (Binary.setI32BE (fBuf, 0, toI32 ("index", k));
             ByteSink.writeBytes (sink, Word8Array.vector fBuf))
          fun writeV i =
            if i >= vCount then ()
            else
              (writeF32 (RealVector.sub (pos, 3 * i));
               writeF32 (RealVector.sub (pos, 3 * i + 1));
               writeF32 (RealVector.sub (pos, 3 * i + 2));
               (case normOpt of
                  NONE => ()
                | SOME ns =>
                    (writeF32 (RealVector.sub (ns, 3 * i));
                     writeF32 (RealVector.sub (ns, 3 * i + 1));
                     writeF32 (RealVector.sub (ns, 3 * i + 2))));
               (case colOpt of
                  NONE => ()
                | SOME cs =>
                    (writeF32 (RealVector.sub (cs, 4 * i));
                     writeF32 (RealVector.sub (cs, 4 * i + 1));
                     writeF32 (RealVector.sub (cs, 4 * i + 2));
                     writeF32 (RealVector.sub (cs, 4 * i + 3))));
               (case uvOpt of
                  NONE => ()
                | SOME uvs =>
                    (writeF32 (RealVector.sub (uvs, 2 * i));
                     writeF32 (RealVector.sub (uvs, 2 * i + 1))));
               writeV (i + 1))
          val () = writeV 0
          fun writeF f =
            if f >= fCount then ()
            else
              let val iv = PolyMesh.faceVertexIndices (pm, f)
              in
                writeI32 (Vector.length iv);
                Vector.app writeI32 iv;
                writeI32 0;
                writeF (f + 1)
              end
          val () = writeF 0
        in
          ByteSink.close sink;
          finish ()
        end
      else
        let
          val buf = CharBuf.new 1024
          val () = CharBuf.pushString (buf, headerWord ^ "\n")
          val () = CharBuf.pushString (buf, Int.toString vCount ^ " " ^ Int.toString fCount ^ " 0\n")
          fun writeV i =
            if i >= vCount then ()
            else
              (CharBuf.pushString (buf,
                 fmtReal (RealVector.sub (pos, 3 * i))
                 ^ " " ^ fmtReal (RealVector.sub (pos, 3 * i + 1))
                 ^ " " ^ fmtReal (RealVector.sub (pos, 3 * i + 2)));
               (case normOpt of
                  NONE => ()
                | SOME ns =>
                    CharBuf.pushString (buf,
                      " " ^ fmtReal (RealVector.sub (ns, 3 * i))
                      ^ " " ^ fmtReal (RealVector.sub (ns, 3 * i + 1))
                      ^ " " ^ fmtReal (RealVector.sub (ns, 3 * i + 2))));
               (case colOpt of
                  NONE => ()
                | SOME cs =>
                    CharBuf.pushString (buf,
                      " " ^ fmtReal (RealVector.sub (cs, 4 * i))
                      ^ " " ^ fmtReal (RealVector.sub (cs, 4 * i + 1))
                      ^ " " ^ fmtReal (RealVector.sub (cs, 4 * i + 2))
                      ^ " " ^ fmtReal (RealVector.sub (cs, 4 * i + 3))));
               (case uvOpt of
                  NONE => ()
                | SOME uvs =>
                    CharBuf.pushString (buf,
                      " " ^ fmtReal (RealVector.sub (uvs, 2 * i))
                      ^ " " ^ fmtReal (RealVector.sub (uvs, 2 * i + 1))));
               CharBuf.pushChar (buf, #"\n");
               writeV (i + 1))
          val () = writeV 0
          fun writeF f =
            if f >= fCount then ()
            else
              let val iv = PolyMesh.faceVertexIndices (pm, f)
              in
                CharBuf.pushString (buf, Int.toString (Vector.length iv));
                Vector.app (fn vi => CharBuf.pushString (buf, " " ^ Int.toString vi)) iv;
                CharBuf.pushChar (buf, #"\n");
                writeF (f + 1)
              end
          val () = writeF 0
        in
          Byte.stringToBytes (CharBuf.toString buf)
        end
    end

  fun encodeMesh (opts : write_options) (m : Mesh.t) : Word8Vector.vector =
    encodePoly opts (PolyMesh.fromMesh m)

  fun readFile (opts : read_options) (path : string) : Mesh.t =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val bytes =
        FileIo.readBytesBounded (#maxBufferBytes lim, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
            "OFF file exceeds maxBufferBytes (" ^ IntInf.toString limit ^ ")")
        | IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "OFF_OPEN_FAILED",
            "cannot read OFF file '" ^ name ^ "' (" ^ function ^ ")")
    in
      decodeMesh opts bytes
    end

  fun writeFile (opts : write_options) (path : string) (m : Mesh.t) : unit =
    FileIo.writeBytes (path, encodeMesh opts m)
    handle IO.Io {name, function, ...} =>
      MeshError.fail (MeshError.IoError, "OFF_WRITE_FAILED",
        "cannot write OFF file '" ^ name ^ "' (" ^ function ^ ")")
end
