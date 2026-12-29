(* ASCII and binary little-endian STL reader, writer, validator, and O(1)-memory
   streaming codec with VisCAM/Materialise 15-bit per-facet color support and
   strict binary-vs-ASCII auto-detection. *)

(* Implements: MESH_STL *)
structure MeshStl :> MESH_STL =
struct
  datatype stl_format =
      StlAscii
    | StlBinary

  type facet = {
    normal : Geom3d.vec3,
    v0 : Geom3d.point3,
    v1 : Geom3d.point3,
    v2 : Geom3d.point3,
    attr : Word16.word
  }

  type read_options = {
    limits : MeshIoLimits.limits,
    weldTolerance : real option,
    decodeVisCamColors : bool,
    strictCounts : bool
  }

  type write_options = {
    format : stl_format,
    header : string,
    encodeVisCamColors : bool
  }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
    weldTolerance = SOME 0.0,
    decodeVisCamColors = true,
    strictCounts = true
  }

  val defaultWriteOptions : write_options = {
    format = StlBinary,
    header = "Rune STL",
    encodeVisCamColors = false
  }

  (* ---- Internal helpers ---- *)

  fun startsWithSolid (v : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length v
      val start0 =
        if n >= 3
           andalso Word8Vector.sub (v, 0) = 0wxEF
           andalso Word8Vector.sub (v, 1) = 0wxBB
           andalso Word8Vector.sub (v, 2) = 0wxBF
        then 3
        else 0
      fun skipWs i =
        if i >= n then i
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in if c = 32 orelse c = 9 orelse c = 10 orelse c = 13 then skipWs (i + 1) else i end
      val i0 = skipWs start0
    in
      if i0 + 5 > n then false
      else
        let
          fun ch k = Char.toLower (Byte.byteToChar (Word8Vector.sub (v, i0 + k)))
        in
          ch 0 = #"s" andalso ch 1 = #"o" andalso ch 2 = #"l"
          andalso ch 3 = #"i" andalso ch 4 = #"d"
          andalso (i0 + 5 = n orelse Ascii.isSpace (Byte.byteToChar (Word8Vector.sub (v, i0 + 5))))
        end
    end

  fun looksLikeAsciiStlPrefix (v : Word8Vector.vector) : bool =
    let
      val n = Int.min (Word8Vector.length v, 512)
      val s = Ascii.toLower (Byte.bytesToString
        (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME n))))
    in
      String.isSubstring "facet" s orelse String.isSubstring "endsolid" s
    end

  fun detectFormatWithTotalSize (prefix : Word8Vector.vector, totalSize : IntInf.int) : stl_format =
    let
      val plen = Word8Vector.length prefix
      val scanEnd = Int.min (plen, 512)
      val hasCtrl = MeshIoUtil.hasControlByte (prefix, 0, scanEnd)
    in
      if plen >= 84 then
        let
          val triCountInf = Word32.toLargeInt (Binary.getU32LE (prefix, 80))
          val expected = IntInf.+ (IntInf.fromInt 84, IntInf.* (IntInf.fromInt 50, triCountInf))
        in
          if expected = totalSize then
            if startsWithSolid prefix
               andalso not hasCtrl
               andalso looksLikeAsciiStlPrefix prefix
            then StlAscii
            else StlBinary
          else if startsWithSolid prefix andalso not hasCtrl then StlAscii
          else StlBinary
        end
      else if startsWithSolid prefix andalso not hasCtrl then StlAscii
      else StlBinary
    end

  fun detectFormat (bytes : Word8Vector.vector) : stl_format =
    detectFormatWithTotalSize (bytes, IntInf.fromInt (Word8Vector.length bytes))

  fun checkFinitePoint (whereStr : string, p : Geom3d.point3) : unit =
    if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then ()
    else
      MeshError.fail (MeshError.Degenerate, "STL_NONFINITE_VERTEX",
        whereStr ^ ": STL vertex contains non-finite coordinate")

  fun sanitizeVec (v : Geom3d.vec3) : Geom3d.vec3 =
    if Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v) then v
    else Geom3d.zeroVec3

  fun parseMaterialiseHeaderColor (hdr : Word8Vector.vector) : (real * real * real * real) option =
    let
      val lim = Int.min (80, Word8Vector.length hdr)
      val s = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (hdr, 0, SOME lim)))
      val (beforeStr, afterStr) = Substring.position "COLOR=" (Substring.full s)
    in
      ignore beforeStr;
      if Substring.size afterStr < 10 then NONE
      else
        let
          val base = Substring.slice (afterStr, 6, SOME 4)
          val r = Real.fromInt (Char.ord (Substring.sub (base, 0)) handle _ => 0) / 255.0
          val g = Real.fromInt (Char.ord (Substring.sub (base, 1)) handle _ => 0) / 255.0
          val b = Real.fromInt (Char.ord (Substring.sub (base, 2)) handle _ => 0) / 255.0
          val a = Real.fromInt (Char.ord (Substring.sub (base, 3)) handle _ => 255) / 255.0
        in
          SOME (r, g, b, a)
        end
    end
    handle _ => NONE

  fun decodeFacetColor (isMaterialise : bool, globalColor : (real * real * real * real) option, attr : Word16.word)
      : (real * real * real * real) option =
    let
      val w = Word16.toInt attr
      val bit15 = Word16.andb (attr, 0wx8000) <> 0w0
    in
      if isMaterialise then
        if not bit15 then
          let
            val r = Real.fromInt (w mod 32) / 31.0
            val g = Real.fromInt ((w div 32) mod 32) / 31.0
            val b = Real.fromInt ((w div 1024) mod 32) / 31.0
          in
            SOME (r, g, b, 1.0)
          end
        else globalColor
      else if bit15 then
        let
          val r = Real.fromInt ((w div 1024) mod 32) / 31.0
          val g = Real.fromInt ((w div 32) mod 32) / 31.0
          val b = Real.fromInt (w mod 32) / 31.0
        in
          SOME (r, g, b, 1.0)
        end
      else NONE
    end

  fun decodeBinaryFacet (bytes : Word8Vector.vector, off : int) : facet =
    let
      val nx = BinaryFloat.getF32LE (bytes, off)
      val ny = BinaryFloat.getF32LE (bytes, off + 4)
      val nz = BinaryFloat.getF32LE (bytes, off + 8)
      val x0 = BinaryFloat.getF32LE (bytes, off + 12)
      val y0 = BinaryFloat.getF32LE (bytes, off + 16)
      val z0 = BinaryFloat.getF32LE (bytes, off + 20)
      val x1 = BinaryFloat.getF32LE (bytes, off + 24)
      val y1 = BinaryFloat.getF32LE (bytes, off + 28)
      val z1 = BinaryFloat.getF32LE (bytes, off + 32)
      val x2 = BinaryFloat.getF32LE (bytes, off + 36)
      val y2 = BinaryFloat.getF32LE (bytes, off + 40)
      val z2 = BinaryFloat.getF32LE (bytes, off + 44)
      val attr = Word16.fromInt (Binary.getU16LE (bytes, off + 48))
      val v0 = {x = x0, y = y0, z = z0}
      val v1 = {x = x1, y = y1, z = z1}
      val v2 = {x = x2, y = y2, z = z2}
    in
      checkFinitePoint ("binary STL facet", v0);
      checkFinitePoint ("binary STL facet", v1);
      checkFinitePoint ("binary STL facet", v2);
      {
        normal = sanitizeVec {dx = nx, dy = ny, dz = nz},
        v0 = v0,
        v1 = v1,
        v2 = v2,
        attr = attr
      }
    end

  fun decodeBinary (opts : read_options, bytes : Word8Vector.vector) : Mesh.t =
    let
      val len = Word8Vector.length bytes
      val lim = #limits opts
    in
      if len < 84 then
        MeshError.fail (MeshError.Format, "STL_TRUNCATED_HEADER",
          "binary STL buffer shorter than 84 bytes")
      else
        let
          val triCountInf = Word32.toLargeInt (Binary.getU32LE (bytes, 80))
          val maxTri = #maxTriangles (MeshIoLimits.core lim)
          val maxTriInf = IntInf.fromInt maxTri
          val () =
            if triCountInf < 0 orelse triCountInf > maxTriInf then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_TRIANGLES",
                "STL triangle count (" ^ IntInf.toString triCountInf
                ^ ") exceeds limit (" ^ Int.toString maxTri ^ ")")
            else ()
          val triCount = IntInf.toInt triCountInf
          val expectedInf = IntInf.+ (IntInf.fromInt 84, IntInf.* (IntInf.fromInt 50, triCountInf))
          val lenInf = IntInf.fromInt len
          val () =
            if #strictCounts opts andalso expectedInf <> lenInf then
              MeshError.fail (MeshError.Format, "STL_LENGTH_MISMATCH",
                "binary STL byte length (" ^ Int.toString len ^ ") does not match expected "
                ^ IntInf.toString expectedInf ^ " for " ^ Int.toString triCount ^ " triangles")
            else if lenInf < expectedInf then
              MeshError.fail (MeshError.Format, "STL_TRUNCATED_FACETS",
                "binary STL buffer truncated: expected at least " ^ IntInf.toString expectedInf
                ^ " bytes, got " ^ Int.toString len)
            else ()
          val vCountInf = IntInf.* (IntInf.fromInt 3, triCountInf)
          val maxArrInf = IntInf.fromInt Array.maxLen
          val () =
            if IntInf.> (IntInf.* (IntInf.fromInt 12, triCountInf), maxArrInf) then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_VERTICES",
                "STL triangle count (" ^ Int.toString triCount ^ ") exceeds array capacity")
            else ()
          val vCount = IntInf.toInt vCountInf
          val () =
            case #weldTolerance opts of
              NONE => MeshIoLimits.checkVertices (lim, vCount)
            | SOME _ => ()
          val posArr = RealArray.array (3 * vCount, 0.0)
          val idxArr = Array.array (3 * triCount, 0)
          val matColorOpt =
            if #decodeVisCamColors opts then parseMaterialiseHeaderColor bytes else NONE
          val isMat = Option.isSome matColorOpt
          val hasAnyColor = ref false
          val colArrOpt =
            if #decodeVisCamColors opts then SOME (RealArray.array (4 * vCount, 1.0))
            else NONE
          fun fillFacet f =
            if f >= triCount then ()
            else
              let
                val off = 84 + 50 * f
                val {v0, v1, v2, attr, ...} = decodeBinaryFacet (bytes, off)
                val b = 3 * f
              in
                RealArray.update (posArr, 3 * b, #x v0);
                RealArray.update (posArr, 3 * b + 1, #y v0);
                RealArray.update (posArr, 3 * b + 2, #z v0);
                RealArray.update (posArr, 3 * (b + 1), #x v1);
                RealArray.update (posArr, 3 * (b + 1) + 1, #y v1);
                RealArray.update (posArr, 3 * (b + 1) + 2, #z v1);
                RealArray.update (posArr, 3 * (b + 2), #x v2);
                RealArray.update (posArr, 3 * (b + 2) + 1, #y v2);
                RealArray.update (posArr, 3 * (b + 2) + 2, #z v2);
                Array.update (idxArr, 3 * f, b);
                Array.update (idxArr, 3 * f + 1, b + 1);
                Array.update (idxArr, 3 * f + 2, b + 2);
                (case colArrOpt of
                   NONE => ()
                 | SOME colArr =>
                     case decodeFacetColor (isMat, matColorOpt, attr) of
                       NONE => ()
                     | SOME (r, g, bl, a) =>
                         let
                           val () = hasAnyColor := true
                           fun setC k =
                             (RealArray.update (colArr, 4 * (b + k), r);
                              RealArray.update (colArr, 4 * (b + k) + 1, g);
                              RealArray.update (colArr, 4 * (b + k) + 2, bl);
                              RealArray.update (colArr, 4 * (b + k) + 3, a))
                         in
                           setC 0; setC 1; setC 2
                         end);
                fillFacet (f + 1)
              end
          val () = fillFacet 0
          val rawMesh = Mesh.fromRaw {
            name = NONE,
            positions = RealArray.vector posArr,
            indices = Array.vector idxArr,
            normals = NONE,
            tangents = NONE,
            texcoords0 = NONE,
            texcoords1 = NONE,
            colors = if !hasAnyColor then Option.map RealArray.vector colArrOpt else NONE,
            joints = NONE,
            weights = NONE,
            materialIds = NONE,
            morphTargets = Vector.fromList [],
            customVertexAttrs = [],
            customFaceAttrs = []
          }
          val finalMesh =
            case #weldTolerance opts of
              NONE => rawMesh
            | SOME tol => MeshRepair.weldVertices {tolerance = tol, preserveAttributes = !hasAnyColor} rawMesh
        in
          MeshIoLimits.checkVertices (lim, Mesh.vertexCount finalMesh);
          finalMesh
        end
    end

  (* ---- ASCII STL streaming & parsing helpers ---- *)

  val lineSpan = MeshIoError.lineSpan

  fun parseRealToken (lineNo : int, s : string) : real =
    case MeshIoUtil.parseStrictReal s of
      MeshIoUtil.RealOk r => r
    | MeshIoUtil.RealNonFinite =>
        MeshIoError.failAt (MeshError.Degenerate, "STL_NONFINITE_FLOAT", lineSpan lineNo,
          "non-finite floating-point value '" ^ s ^ "'")
    | MeshIoUtil.RealInvalid =>
        MeshIoError.failAt (MeshError.Syntax, "STL_BAD_FLOAT", lineSpan lineNo,
          "invalid floating-point literal '" ^ s ^ "'")

  datatype ascii_state =
      StOutside
    | StInSolid
    | StExpectLoop of Geom3d.vec3
    | StExpectVerts of Geom3d.vec3 * Geom3d.point3 list
    | StExpectEndFacet of facet

  fun splitTokens (line : string) : string list =
    String.tokens Ascii.isSpace line

  fun stepAsciiLine (lim : MeshIoLimits.limits, triCountRef : int ref, sawSolidRef : bool ref,
                     lineNo : int, line : string,
                     st : ascii_state, emit : facet * 'a -> 'a, acc : 'a) : ascii_state * 'a =
    let
      val toks = splitTokens line
    in
      case toks of
        [] => (st, acc)
      | kw :: rest =>
          let val kwl = Ascii.toLower kw
          in
            case st of
              StOutside =>
                if kwl = "solid" then (sawSolidRef := true; (StInSolid, acc))
                else
                  MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_SOLID", lineSpan lineNo,
                    "expected 'solid', found '" ^ kw ^ "'")
            | StInSolid =>
                if kwl = "facet" then
                  (case rest of
                     [nKw, nxS, nyS, nzS] =>
                       if Ascii.toLower nKw <> "normal" then
                         MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_NORMAL", lineSpan lineNo,
                           "expected 'facet normal'")
                       else
                         let
                           val n = {
                             dx = parseRealToken (lineNo, nxS),
                             dy = parseRealToken (lineNo, nyS),
                             dz = parseRealToken (lineNo, nzS)
                           }
                         in
                           (StExpectLoop n, acc)
                         end
                   | _ =>
                       MeshIoError.failAt (MeshError.Syntax, "STL_BAD_FACET", lineSpan lineNo,
                         "expected 'facet normal nx ny nz'"))
                else if kwl = "endsolid" then (StOutside, acc)
                else
                  MeshIoError.failAt (MeshError.Syntax, "STL_UNEXPECTED_TOKEN", lineSpan lineNo,
                    "expected 'facet' or 'endsolid', found '" ^ kw ^ "'")
            | StExpectLoop n =>
                (case toks of
                   [a, b] =>
                     if Ascii.toLower a = "outer" andalso Ascii.toLower b = "loop" then
                       (StExpectVerts (n, []), acc)
                     else
                       MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_OUTER_LOOP", lineSpan lineNo,
                         "expected 'outer loop'")
                 | _ =>
                     MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_OUTER_LOOP", lineSpan lineNo,
                       "expected 'outer loop'"))
            | StExpectVerts (n, revVerts) =>
                if kwl = "vertex" then
                  if List.length revVerts >= 3 then
                    MeshIoError.failAt (MeshError.Syntax, "STL_TOO_MANY_VERTICES", lineSpan lineNo,
                      "STL facet loop has more than 3 vertices")
                  else
                    (case rest of
                       [xS, yS, zS] =>
                         let
                           val p = {
                             x = parseRealToken (lineNo, xS),
                             y = parseRealToken (lineNo, yS),
                             z = parseRealToken (lineNo, zS)
                           }
                         in
                           (StExpectVerts (n, p :: revVerts), acc)
                         end
                     | _ =>
                         MeshIoError.failAt (MeshError.Syntax, "STL_BAD_VERTEX", lineSpan lineNo,
                           "expected 'vertex x y z'"))
                else if kwl = "endloop" andalso null rest then
                  (case revVerts of
                     [v2, v1, v0] =>
                       let
                         val nextTri = !triCountRef + 1
                         val () = MeshIoLimits.checkTriangles (lim, nextTri)
                         val () = triCountRef := nextTri
                       in
                         (StExpectEndFacet {normal = n, v0 = v0, v1 = v1, v2 = v2, attr = 0w0}, acc)
                       end
                   | _ =>
                       MeshIoError.failAt (MeshError.Syntax, "STL_VERTEX_COUNT", lineSpan lineNo,
                         "STL facet loop must have exactly 3 vertices"))
                else
                  MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_VERTEX", lineSpan lineNo,
                    "expected 'vertex' or 'endloop', found '" ^ kw ^ "'")
            | StExpectEndFacet fac =>
                if kwl = "endfacet" andalso null rest then
                  (StInSolid, emit (fac, acc))
                else
                  MeshIoError.failAt (MeshError.Syntax, "STL_EXPECT_ENDFACET", lineSpan lineNo,
                    "expected 'endfacet', found '" ^ kw ^ "'")
          end
    end

  fun finishAsciiState (lineNo : int, sawSolid : bool, st : ascii_state) : unit =
    case st of
      StOutside =>
        if sawSolid then ()
        else
          MeshIoError.failAt (MeshError.Syntax, "STL_NO_SOLID", lineSpan lineNo,
            "empty ASCII STL without 'solid' section")
    | _ =>
        MeshIoError.failAt (MeshError.Syntax, "STL_UNTERMINATED_SOLID", lineSpan lineNo,
          "unexpected end of ASCII STL before 'endsolid'")

  fun streamReadAscii (opts : read_options, src : ByteSource.source,
                       emit : facet * 'a -> 'a, init : 'a) : 'a =
    let
      val lim = #limits opts
      val total = ByteSource.size src
      val chunkSize = 65536
      val maxLineBytes = 65536
      val triCountRef = ref 0
      val sawSolidRef = ref false
      val lineNoRef = ref 1

      fun processLines (buf : string, skipFirstLf : bool, st : ascii_state, acc : 'a)
          : string * bool * ascii_state * 'a =
        let
          val sz = String.size buf
          val initPos =
            if skipFirstLf andalso sz > 0 andalso String.sub (buf, 0) = #"\n" then 1 else 0
          fun scan (lineStart : int, i : int, curSt : ascii_state, curAcc : 'a) =
            if i >= sz then
              let val rem = String.substring (buf, lineStart, sz - lineStart)
              in
                if String.size rem > maxLineBytes then
                  MeshError.fail (MeshError.LimitExceeded, "STL_LINE_TOO_LONG",
                    "ASCII STL line exceeds 65536 bytes")
                else (rem, false, curSt, curAcc)
              end
            else
              let val c = String.sub (buf, i)
              in
                if c = #"\n" orelse c = #"\r" then
                  let
                    val line = String.substring (buf, lineStart, i - lineStart)
                    val lno = !lineNoRef
                    val () = lineNoRef := lno + 1
                    val (nextSt, nextAcc) =
                      stepAsciiLine (lim, triCountRef, sawSolidRef, lno, line, curSt, emit, curAcc)
                  in
                    if c = #"\r" then
                      if i + 1 < sz then
                        let val nextStart = if String.sub (buf, i + 1) = #"\n" then i + 2 else i + 1
                        in scan (nextStart, nextStart, nextSt, nextAcc) end
                      else
                        ("", true, nextSt, nextAcc)
                    else
                      scan (i + 1, i + 1, nextSt, nextAcc)
                  end
                else
                  scan (lineStart, i + 1, curSt, curAcc)
              end
        in
          scan (initPos, initPos, st, acc)
        end

      fun loop (off : IntInf.int, carry : string, skipLf : bool, st : ascii_state, acc : 'a) : 'a =
        if IntInf.>= (off, total) then
          let
            val (finalSt, finalAcc) =
              if carry = "" then (st, acc)
              else stepAsciiLine (lim, triCountRef, sawSolidRef, !lineNoRef, carry, st, emit, acc)
          in
            finishAsciiState (!lineNoRef, !sawSolidRef, finalSt);
            finalAcc
          end
        else
          let
            val remInf = IntInf.- (total, off)
            val take = if IntInf.< (remInf, IntInf.fromInt chunkSize) then IntInf.toInt remInf else chunkSize
            val chunk = ByteSource.readExact (src, off, take)
            val chunkStr =
              if off = IntInf.fromInt 0 then MeshIoUtil.stripUtf8Bom (Byte.bytesToString chunk)
              else Byte.bytesToString chunk
            val combined = carry ^ chunkStr
            val (nextCarry, nextSkipLf, nextSt, nextAcc) = processLines (combined, skipLf, st, acc)
          in
            loop (IntInf.+ (off, IntInf.fromInt take), nextCarry, nextSkipLf, nextSt, nextAcc)
          end
    in
      loop (IntInf.fromInt 0, "", false, StOutside, init)
    end

  fun streamReadBinary (opts : read_options, src : ByteSource.source,
                        emit : facet * 'a -> 'a, init : 'a) : 'a =
    let
      val total = ByteSource.size src
      val lim = #limits opts
    in
      if IntInf.< (total, IntInf.fromInt 84) then
        MeshError.fail (MeshError.Format, "STL_TRUNCATED_HEADER",
          "binary STL source shorter than 84 bytes")
      else
        let
          val hdr = ByteSource.readExact (src, IntInf.fromInt 0, 84)
          val triCountInf = Word32.toLargeInt (Binary.getU32LE (hdr, 80))
          val maxTri = #maxTriangles (MeshIoLimits.core lim)
          val maxTriInf = IntInf.fromInt maxTri
          val () =
            if triCountInf < 0 orelse triCountInf > maxTriInf then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_TRIANGLES",
                "STL triangle count (" ^ IntInf.toString triCountInf
                ^ ") exceeds limit (" ^ Int.toString maxTri ^ ")")
            else ()
          val expectedInf = IntInf.+ (IntInf.fromInt 84, IntInf.* (IntInf.fromInt 50, triCountInf))
          val () =
            if #strictCounts opts andalso expectedInf <> total then
              MeshError.fail (MeshError.Format, "STL_LENGTH_MISMATCH",
                "binary STL byte length does not match triangle count")
            else if IntInf.< (total, expectedInf) then
              MeshError.fail (MeshError.Format, "STL_TRUNCATED_FACETS",
                "binary STL source truncated before end of facets")
            else ()
          val facetsPerChunk = 1024
          val chunkBytes = 50 * facetsPerChunk
          fun loop (remFacets : IntInf.int, off : IntInf.int, acc : 'a) : 'a =
            if IntInf.<= (remFacets, IntInf.fromInt 0) then acc
            else
              let
                val takeFacets =
                  if IntInf.< (remFacets, IntInf.fromInt facetsPerChunk)
                  then IntInf.toInt remFacets
                  else facetsPerChunk
                val nBytes = 50 * takeFacets
                val buf = ByteSource.readExact (src, off, nBytes)
                fun step (i, curAcc) =
                  if i >= takeFacets then curAcc
                  else
                    let val fac = decodeBinaryFacet (buf, 50 * i)
                    in step (i + 1, emit (fac, curAcc)) end
                val nextAcc = step (0, acc)
              in
                loop (IntInf.- (remFacets, IntInf.fromInt takeFacets),
                      IntInf.+ (off, IntInf.fromInt nBytes),
                      nextAcc)
              end
        in
          loop (triCountInf, IntInf.fromInt 84, init)
        end
    end

  fun streamRead (opts : read_options) (src : ByteSource.source)
                 (f : facet * 'a -> 'a) (init : 'a) : 'a =
    let
      val () = MeshIoLimits.validate (#limits opts)
      val total = ByteSource.size src
      val prefixLen =
        if IntInf.< (total, IntInf.fromInt 512) then IntInf.toInt total else 512
      val prefix = ByteSource.readExact (src, IntInf.fromInt 0, prefixLen)
    in
      case detectFormatWithTotalSize (prefix, total) of
        StlBinary => streamReadBinary (opts, src, f, init)
      | StlAscii => streamReadAscii (opts, src, f, init)
    end

  fun decodeString (opts : read_options) (rawText : string) : Mesh.t =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val () = MeshIoLimits.checkBufferBytes (lim, IntInf.fromInt (String.size rawText))
      val text = MeshIoUtil.stripUtf8Bom rawText
      val posBuf = DynArray.new (256, 0.0)
      val triCountRef = ref 0
      val sawSolidRef = ref false
      val lineNoRef = ref 1
      val stRef = ref StOutside
      val sz = String.size text
      val unwelded = not (Option.isSome (#weldTolerance opts))

      fun emitFacet (fac : facet, ()) =
        let
          val () =
            if unwelded then MeshIoLimits.checkVertices (lim, 3 * (!triCountRef))
            else ()
          fun pushP (p : Geom3d.point3) =
            (DynArray.push (posBuf, #x p);
             DynArray.push (posBuf, #y p);
             DynArray.push (posBuf, #z p))
        in
          pushP (#v0 fac);
          pushP (#v1 fac);
          pushP (#v2 fac)
        end

      fun scanLines (lineStart : int, i : int) =
        if i >= sz then
          if lineStart < sz then
            let
              val line = String.substring (text, lineStart, sz - lineStart)
              val (nextSt, _) =
                stepAsciiLine (lim, triCountRef, sawSolidRef, !lineNoRef, line, !stRef, emitFacet, ())
            in
              stRef := nextSt
            end
          else ()
        else
          let val c = String.sub (text, i)
          in
            if c = #"\n" orelse c = #"\r" then
              let
                val line = String.substring (text, lineStart, i - lineStart)
                val lno = !lineNoRef
                val () = lineNoRef := lno + 1
                val (nextSt, _) =
                  stepAsciiLine (lim, triCountRef, sawSolidRef, lno, line, !stRef, emitFacet, ())
                val nextStart =
                  if c = #"\r" andalso i + 1 < sz andalso String.sub (text, i + 1) = #"\n" then i + 2
                  else i + 1
              in
                stRef := nextSt;
                scanLines (nextStart, nextStart)
              end
            else scanLines (lineStart, i + 1)
          end

      val () = scanLines (0, 0)
      val () = finishAsciiState (!lineNoRef, !sawSolidRef, !stRef)
      val tc = !triCountRef
      val vc = 3 * tc
      val () =
        case #weldTolerance opts of
          NONE => MeshIoLimits.checkVertices (lim, vc)
        | SOME _ => ()
      val raw = Mesh.fromRaw {
        name = NONE,
        positions = RealVector.tabulate (3 * vc, fn i => DynArray.sub (posBuf, i)),
        indices = Vector.tabulate (vc, fn i => i),
        normals = NONE,
        tangents = NONE,
        texcoords0 = NONE,
        texcoords1 = NONE,
        colors = NONE,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
      val welded =
        case #weldTolerance opts of
          NONE => raw
        | SOME tol => MeshRepair.weldVertices {tolerance = tol, preserveAttributes = false} raw
    in
      MeshIoLimits.checkVertices (lim, Mesh.vertexCount welded);
      welded
    end

  fun decode (opts : read_options) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val () = MeshIoLimits.validate (#limits opts)
      val () = MeshIoLimits.checkBufferBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
    in
      case detectFormat bytes of
        StlBinary => decodeBinary (opts, bytes)
      | StlAscii => decodeString opts (Byte.bytesToString bytes)
    end

  (* ---- Encoding & O(1) streaming write ---- *)

  fun clampByte01 (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x <= 0.0 then 0
    else if x >= 1.0 then 31
    else Int.min (31, Int.max (0, Real.round (x * 31.0)))

  fun encodeVisCamColor (r : real, g : real, b : real) : Word16.word =
    let
      val r5 = clampByte01 r
      val g5 = clampByte01 g
      val b5 = clampByte01 b
    in
      Word16.fromInt (32768 + r5 * 1024 + g5 * 32 + b5)
    end

  fun meshFacet (encodeColor : bool, m : Mesh.t, faceNormals : Geom3d.vec3 vector, f : int) : facet =
    let
      val (i0, i1, i2) = Mesh.triangleIndices (m, f)
      val v0 = Mesh.vertexPos (m, i0)
      val v1 = Mesh.vertexPos (m, i1)
      val v2 = Mesh.vertexPos (m, i2)
      val n = Vector.sub (faceNormals, f)
      val attr =
        if not encodeColor then 0w0
        else
          case Mesh.colors m of
            NONE => 0w0
          | SOME cols =>
              let
                fun cAt idx k = RealVector.sub (cols, 4 * idx + k)
                val r = (cAt i0 0 + cAt i1 0 + cAt i2 0) / 3.0
                val g = (cAt i0 1 + cAt i1 1 + cAt i2 1) / 3.0
                val b = (cAt i0 2 + cAt i1 2 + cAt i2 2) / 3.0
              in
                encodeVisCamColor (r, g, b)
              end
    in
      {normal = n, v0 = v0, v1 = v1, v2 = v2, attr = attr}
    end

  fun fmtReal (x : real) : string =
    let
      val v = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.SCI (SOME 7)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun sanitizeSolidName (s : string) : string =
    let
      val cleaned =
        String.implode (List.map (fn c =>
          if Ascii.isSpace c orelse Char.ord c < 32 orelse Char.ord c > 126 then #"_" else c)
          (String.explode s))
    in
      if cleaned = "" then "mesh" else cleaned
    end

  fun makeBinaryHeader (hdrStr : string) : Word8Vector.vector =
    let
      val arr = Word8Array.array (80, 0w0)
      val n = Int.min (80, String.size hdrStr)
      fun loop i =
        if i >= n then ()
        else (Word8Array.update (arr, i, Byte.charToByte (String.sub (hdrStr, i))); loop (i + 1))
    in
      loop 0;
      Word8Array.vector arr
    end

  val maxStlU32 : IntInf.int = IntInf.fromLarge 4294967295

  fun streamWrite (opts : write_options)
                  {triangleCount : int option, writeFacets : (facet -> unit) -> unit}
                  (sink : ByteSink.sink) : unit =
    case #format opts of
      StlBinary =>
        let
          val () =
            case triangleCount of
              NONE =>
                if ByteSink.isSeekable sink then ()
                else MeshError.fail (MeshError.IoError, "STL_UNSEEKABLE_SINK",
                  "binary STL streamWrite without triangleCount requires a seekable ByteSink")
            | SOME n =>
                if n < 0 then
                  MeshError.fail (MeshError.InvalidAttribute, "STL_NEG_COUNT",
                    "negative triangleCount")
                else if IntInf.> (IntInf.fromInt n, maxStlU32) then
                  MeshError.fail (MeshError.LimitExceeded, "STL_U32_COUNT_OVERFLOW",
                    "binary STL triangleCount exceeds uint32 maximum")
                else ()
          val hdrBytes = makeBinaryHeader (#header opts)
          val countArr = Word8Array.array (4, 0w0)
          val initCount = case triangleCount of NONE => 0w0 | SOME n => Word32.fromInt n
          val () = Binary.setU32LE (countArr, 0, initCount)
          val () = ByteSink.writeBytes (sink, hdrBytes)
          val () = ByteSink.writeBytes (sink, Word8Array.vector countArr)
          val facArr = Word8Array.array (50, 0w0)
          val writtenRef = ref 0
          fun emit (fac : facet) : unit =
            let
              val n = sanitizeVec (#normal fac)
              val v0 = #v0 fac
              val v1 = #v1 fac
              val v2 = #v2 fac
            in
              checkFinitePoint ("streamWrite", v0);
              checkFinitePoint ("streamWrite", v1);
              checkFinitePoint ("streamWrite", v2);
              BinaryFloat.setF32LE (facArr, 0, #dx n);
              BinaryFloat.setF32LE (facArr, 4, #dy n);
              BinaryFloat.setF32LE (facArr, 8, #dz n);
              BinaryFloat.setF32LE (facArr, 12, #x v0);
              BinaryFloat.setF32LE (facArr, 16, #y v0);
              BinaryFloat.setF32LE (facArr, 20, #z v0);
              BinaryFloat.setF32LE (facArr, 24, #x v1);
              BinaryFloat.setF32LE (facArr, 28, #y v1);
              BinaryFloat.setF32LE (facArr, 32, #z v1);
              BinaryFloat.setF32LE (facArr, 36, #x v2);
              BinaryFloat.setF32LE (facArr, 40, #y v2);
              BinaryFloat.setF32LE (facArr, 44, #z v2);
              Binary.setU16LE (facArr, 48, Word16.toInt (#attr fac));
              ByteSink.writeBytes (sink, Word8Array.vector facArr);
              writtenRef := !writtenRef + 1
            end
          val () = writeFacets emit
          val actual = !writtenRef
        in
          case triangleCount of
            NONE =>
              if IntInf.> (IntInf.fromInt actual, maxStlU32) then
                MeshError.fail (MeshError.LimitExceeded, "STL_U32_COUNT_OVERFLOW",
                  "binary STL emitted facet count exceeds uint32 maximum")
              else
                (Binary.setU32LE (countArr, 0, Word32.fromInt actual);
                 ByteSink.patchAt (sink, IntInf.fromInt 80, Word8VectorSlice.full (Word8Array.vector countArr)))
          | SOME n =>
              if actual <> n then
                MeshError.fail (MeshError.Format, "STL_COUNT_MISMATCH",
                  "streamWrite emitted " ^ Int.toString actual ^ " facets, expected " ^ Int.toString n)
              else ()
        end
    | StlAscii =>
        let
          val sname = sanitizeSolidName (#header opts)
          val () = ByteSink.writeString (sink, "solid " ^ sname ^ "\n")
          val writtenRef = ref 0
          fun emit (fac : facet) : unit =
            let
              val n = sanitizeVec (#normal fac)
              val v0 = #v0 fac
              val v1 = #v1 fac
              val v2 = #v2 fac
              fun ptStr (p : Geom3d.point3) =
                fmtReal (#x p) ^ " " ^ fmtReal (#y p) ^ " " ^ fmtReal (#z p)
              val txt =
                "  facet normal " ^ fmtReal (#dx n) ^ " " ^ fmtReal (#dy n) ^ " " ^ fmtReal (#dz n) ^ "\n"
                ^ "    outer loop\n"
                ^ "      vertex " ^ ptStr v0 ^ "\n"
                ^ "      vertex " ^ ptStr v1 ^ "\n"
                ^ "      vertex " ^ ptStr v2 ^ "\n"
                ^ "    endloop\n"
                ^ "  endfacet\n"
            in
              checkFinitePoint ("streamWrite", v0);
              checkFinitePoint ("streamWrite", v1);
              checkFinitePoint ("streamWrite", v2);
              ByteSink.writeString (sink, txt);
              writtenRef := !writtenRef + 1
            end
          val () = writeFacets emit
          val () =
            case triangleCount of
              NONE => ()
            | SOME n =>
                if !writtenRef <> n then
                  MeshError.fail (MeshError.Format, "STL_COUNT_MISMATCH",
                    "streamWrite emitted " ^ Int.toString (!writtenRef)
                    ^ " facets, expected " ^ Int.toString n)
                else ()
        in
          ByteSink.writeString (sink, "endsolid " ^ sname ^ "\n")
        end

  fun encode (opts : write_options) (m : Mesh.t) : Word8Vector.vector =
    let
      val tCount = Mesh.triangleCount m
      val faceNormals = Mesh.computeFaceNormals m
      val (sink, finish) = ByteSink.toBytes ()
      fun writeAll emit =
        let
          fun loop f =
            if f >= tCount then ()
            else (emit (meshFacet (#encodeVisCamColors opts, m, faceNormals, f)); loop (f + 1))
        in
          loop 0
        end
    in
      streamWrite opts {triangleCount = SOME tCount, writeFacets = writeAll} sink;
      ByteSink.close sink;
      finish ()
    end

  fun encodeString {solidName : string} (m : Mesh.t) : string =
    let
      val bytes = encode {format = StlAscii, header = solidName, encodeVisCamColors = false} m
    in
      Byte.bytesToString bytes
    end

  fun readFile (opts : read_options) (path : string) : Mesh.t =
    let
      val () = MeshIoLimits.validate (#limits opts)
      val src = ByteSource.fromFile path
        handle IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "STL_OPEN_FAILED",
            "cannot open STL file '" ^ name ^ "' (" ^ function ^ ")")
      val total = ByteSource.size src
    in
      (let
         val () = MeshIoLimits.checkBufferBytes (#limits opts, total)
         val () =
           if IntInf.> (total, MeshIoUtil.maxIntInf) then
             MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
               "STL file exceeds host buffer capacity")
           else ()
         val len = IntInf.toInt total
         val bytes = ByteSource.readExact (src, IntInf.fromInt 0, len)
       in
         ByteSource.close src;
         decode opts bytes
       end)
      handle ex => ((ByteSource.close src handle _ => ()); raise ex)
    end

  fun writeFile (opts : write_options) (path : string) (m : Mesh.t) : unit =
    let
      val tCount = Mesh.triangleCount m
      val faceNormals = Mesh.computeFaceNormals m
      val sink = ByteSink.toFile path
        handle IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "STL_WRITE_FAILED",
            "cannot write STL file '" ^ name ^ "' (" ^ function ^ ")")
      fun writeAll emit =
        let
          fun loop f =
            if f >= tCount then ()
            else (emit (meshFacet (#encodeVisCamColors opts, m, faceNormals, f)); loop (f + 1))
        in
          loop 0
        end
    in
      (streamWrite opts {triangleCount = SOME tCount, writeFacets = writeAll} sink;
       ByteSink.flush sink;
       ByteSink.close sink)
      handle ex => ((ByteSink.close sink handle _ => ()); raise ex)
    end
end
