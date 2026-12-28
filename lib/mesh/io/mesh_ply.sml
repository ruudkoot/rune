(* Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`)
   reader, writer, generic property-preserving codec, and O(1)-memory streaming
   parser/serializer for triangle meshes, polygon meshes, and point clouds. *)

(* Implements: MESH_PLY *)
structure MeshPly :> MESH_PLY =
struct
  datatype ply_format =
      PlyAscii
    | PlyBinaryLittle
    | PlyBinaryBig

  datatype scalar_type =
      PlyInt8
    | PlyUInt8
    | PlyInt16
    | PlyUInt16
    | PlyInt32
    | PlyUInt32
    | PlyFloat32
    | PlyFloat64

  datatype property_decl =
      PropScalar of {name : string, ty : scalar_type}
    | PropList of {name : string, countTy : scalar_type, itemTy : scalar_type}

  type element_decl = {
    name : string,
    count : int,
    properties : property_decl list
  }

  type ply_header = {
    format : ply_format,
    comments : string list,
    objInfo : string list,
    elements : element_decl list
  }

  datatype prop_value =
      ValInt of int
    | ValReal of real
    | ValIntList of int vector
    | ValRealList of RealVector.vector

  type ply_document = {
    header : ply_header,
    elements : (string * prop_value vector vector) list
  }

  type read_options = {
    limits : MeshIoLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  type write_options = {
    format : ply_format,
    doublePrecision : bool,
    comments : string list
  }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
    triangulateMode = PolyMesh.Earcut
  }

  val defaultWriteOptions : write_options = {
    format = PlyBinaryLittle,
    doublePrecision = false,
    comments = []
  }

  (* ---- Scalar type helpers ---- *)

  fun scalarByteSize (ty : scalar_type) : int =
    case ty of
      PlyInt8 => 1
    | PlyUInt8 => 1
    | PlyInt16 => 2
    | PlyUInt16 => 2
    | PlyInt32 => 4
    | PlyUInt32 => 4
    | PlyFloat32 => 4
    | PlyFloat64 => 8

  fun isFloatScalar (ty : scalar_type) : bool =
    case ty of
      PlyFloat32 => true
    | PlyFloat64 => true
    | _ => false

  fun scalarTypeName (ty : scalar_type) : string =
    case ty of
      PlyInt8 => "char"
    | PlyUInt8 => "uchar"
    | PlyInt16 => "short"
    | PlyUInt16 => "ushort"
    | PlyInt32 => "int"
    | PlyUInt32 => "uint"
    | PlyFloat32 => "float"
    | PlyFloat64 => "double"

  fun parseScalarType (s : string) : scalar_type option =
    case Ascii.toLower s of
      "char" => SOME PlyInt8
    | "int8" => SOME PlyInt8
    | "uchar" => SOME PlyUInt8
    | "uint8" => SOME PlyUInt8
    | "short" => SOME PlyInt16
    | "int16" => SOME PlyInt16
    | "ushort" => SOME PlyUInt16
    | "uint16" => SOME PlyUInt16
    | "int" => SOME PlyInt32
    | "int32" => SOME PlyInt32
    | "uint" => SOME PlyUInt32
    | "uint32" => SOME PlyUInt32
    | "float" => SOME PlyFloat32
    | "float32" => SOME PlyFloat32
    | "double" => SOME PlyFloat64
    | "float64" => SOME PlyFloat64
    | _ => NONE

  fun formatName (fmt : ply_format) : string =
    case fmt of
      PlyAscii => "ascii"
    | PlyBinaryLittle => "binary_little_endian"
    | PlyBinaryBig => "binary_big_endian"

  fun binaryOrder (fmt : ply_format) : Binary.order =
    case fmt of
      PlyBinaryBig => Binary.BigEndian
    | _ => Binary.LittleEndian

  fun propMinBytes (p : property_decl) : int =
    case p of
      PropScalar {ty, ...} => scalarByteSize ty
    | PropList {countTy, ...} => scalarByteSize countTy

  fun elementMinBytes (el : element_decl) : IntInf.int =
    let
      val rowMin = List.foldl (fn (p, acc) => acc + propMinBytes p) 0 (#properties el)
    in
      IntInf.* (IntInf.fromInt (#count el), IntInf.fromInt rowMin)
    end

  (* ---- Header parsing in O(1) memory ---- *)

  fun readHeaderLinesFromSource (limits : MeshIoLimits.limits, src : ByteSource.source)
      : string list * IntInf.int =
    let
      val total = ByteSource.size src
      val maxHdrBytes = IntInf.min (#maxBufferBytes limits, IntInf.fromInt (1024 * 1024))
      val chunkSize = 4096
      val lineBuf = CharBuf.new 256
      val linesRev = ref ([] : string list)

      fun scanFrom (fileOff : IntInf.int) : IntInf.int =
        if IntInf.>= (fileOff, total) then
          MeshError.fail (MeshError.Format, "PLY_NO_END_HEADER",
            "PLY header missing 'end_header'")
        else if IntInf.>= (fileOff, maxHdrBytes) then
          MeshError.fail (MeshError.LimitExceeded, "PLY_HEADER_TOO_LARGE",
            "PLY header exceeds maximum allowed size")
        else
          let
            val remInf = IntInf.- (total, fileOff)
            val capInf = IntInf.- (maxHdrBytes, fileOff)
            val maxTake = if IntInf.< (remInf, capInf) then remInf else capInf
            val take = if IntInf.< (maxTake, IntInf.fromInt chunkSize)
                       then IntInf.toInt maxTake
                       else chunkSize
            val chunk = ByteSource.readExact (src, fileOff, take)
            fun finishLine (nextOff : IntInf.int, nextWalkIdx : int) =
              let
                val raw = CharBuf.toString lineBuf
                val () = CharBuf.clear lineBuf
                val n = String.size raw
                val clean =
                  if n > 0 andalso String.sub (raw, n - 1) = #"\r"
                  then String.substring (raw, 0, n - 1)
                  else raw
                val () = linesRev := clean :: (!linesRev)
              in
                if Ascii.trim clean = "end_header" then nextOff
                else if nextWalkIdx >= take then scanFrom nextOff
                else walk nextWalkIdx
              end
            and walk i =
              if i >= take then
                scanFrom (IntInf.+ (fileOff, IntInf.fromInt take))
              else
                let val b = Word8Vector.sub (chunk, i)
                in
                  if b = 0wx0A then
                    finishLine (IntInf.+ (fileOff, IntInf.fromInt (i + 1)), i + 1)
                  else if b = 0wx0D then
                    (* Handle both CRLF and CR-only line endings accurately *)
                    if i + 1 < take then
                      if Word8Vector.sub (chunk, i + 1) = 0wx0A then
                        finishLine (IntInf.+ (fileOff, IntInf.fromInt (i + 2)), i + 2)
                      else
                        finishLine (IntInf.+ (fileOff, IntInf.fromInt (i + 1)), i + 1)
                    else
                      let
                        val afterCr = IntInf.+ (fileOff, IntInf.fromInt (i + 1))
                        val hasLf =
                          if IntInf.< (afterCr, total) then
                            Word8Vector.sub (ByteSource.readExact (src, afterCr, 1), 0) = 0wx0A
                          else false
                      in
                        if hasLf then
                          finishLine (IntInf.+ (afterCr, IntInf.fromInt 1), take)
                        else
                          finishLine (afterCr, take)
                      end
                  else if b = 0wx00 then
                    MeshError.fail (MeshError.Format, "PLY_NUL_IN_HEADER",
                      "NUL byte inside PLY header")
                  else
                    (CharBuf.pushChar (lineBuf, Byte.byteToChar b);
                     walk (i + 1))
                end
          in
            walk 0
          end

      val dataOffset = scanFrom (IntInf.fromInt 0)
    in
      (List.rev (!linesRev), dataOffset)
    end

  fun parseHeaderLines (limits : MeshIoLimits.limits, lines : string list, totalBytes : IntInf.int, dataOffset : IntInf.int)
      : ply_header =
    let
      fun stripFirst [] =
            MeshError.fail (MeshError.Format, "PLY_EMPTY_HEADER", "empty PLY header")
        | stripFirst (l :: rest) =
            if Ascii.trim l <> "ply" then
              MeshError.fail (MeshError.Format, "PLY_BAD_MAGIC",
                "expected 'ply' magic on line 1, found '" ^ l ^ "'")
            else rest
      val afterMagic = stripFirst lines
      val fmtRef = ref (NONE : ply_format option)
      val commentsRev = ref ([] : string list)
      val objInfoRev = ref ([] : string list)
      val elemsRev = ref ([] : element_decl list)
      val elemCountRef = ref 0
      val totalRowsRef = ref (IntInf.fromInt 0)
      val curElemRef = ref (NONE : {name : string, count : int, propsRev : property_decl list, propCount : int} option)
      val coreLim = MeshIoLimits.core limits
      val maxElemBlocks = Int.max (64, #maxAttributes coreLim)
      val maxTotalRows = IntInf.+ (IntInf.fromInt (#maxVertices coreLim), IntInf.fromInt (#maxPolygons coreLim))

      fun flushElem () =
        case !curElemRef of
          NONE => ()
        | SOME {name, count, propsRev, ...} =>
            (elemsRev := {name = name, count = count, properties = List.rev propsRev} :: (!elemsRev);
             curElemRef := NONE)

      fun checkElemCount (name : string, count : int) =
        if count < 0 then
          MeshError.fail (MeshError.Format, "PLY_NEG_COUNT",
            "negative count for element '" ^ name ^ "'")
        else
          let
            val () =
              if name = "vertex" then
                MeshIoLimits.checkVertices (limits, count)
              else if name = "face" orelse name = "tristrips" then
                MeshIoLimits.checkPolygons (limits, count)
              else
                let
                  val cap = Int.max (#maxVertices coreLim, #maxPolygons coreLim)
                in
                  if count > cap then
                    MeshError.fail (MeshError.LimitExceeded, "LIMIT_PLY_ELEMENT_COUNT",
                      "element '" ^ name ^ "' count (" ^ Int.toString count ^ ") exceeds limit ("
                      ^ Int.toString cap ^ ")")
                  else ()
                end
            val nextTot = IntInf.+ (!totalRowsRef, IntInf.fromInt count)
          in
            if IntInf.> (nextTot, maxTotalRows) then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_PLY_TOTAL_ROWS",
                "cumulative PLY element row count (" ^ IntInf.toString nextTot ^ ") exceeds limit")
            else
              totalRowsRef := nextTot
          end

      fun extractAfterKeyword (line : string, kwLen : int) : string =
        let
          val n = String.size line
          fun skipLead i =
            if i < n andalso Ascii.isSpace (String.sub (line, i)) then skipLead (i + 1)
            else i
          val startAfterKw = Int.min (n, skipLead 0 + kwLen)
          val rest = String.extract (line, startAfterKw, NONE)
        in
          if String.size rest > 0 andalso String.sub (rest, 0) = #" "
          then String.extract (rest, 1, NONE)
          else Ascii.trimLeft rest
        end

      fun parseLine line =
        let
          val trimmed = Ascii.trim line
        in
          if trimmed = "" orelse trimmed = "end_header" then ()
          else
            case String.tokens Ascii.isSpace trimmed of
              [] => ()
            | kw :: rest =>
                let val kwl = Ascii.toLower kw
                in
                  if kwl = "format" then
                    (if Option.isSome (!fmtRef) then
                       MeshError.fail (MeshError.Format, "PLY_DUP_FORMAT",
                         "duplicate 'format' declaration in PLY header")
                     else ();
                     case rest of
                       [fmtS, verS] =>
                         if verS <> "1.0" then
                           MeshError.fail (MeshError.Unsupported, "PLY_BAD_VERSION",
                             "unsupported PLY version '" ^ verS ^ "'")
                         else
                           let
                             val fmt =
                               case Ascii.toLower fmtS of
                                 "ascii" => PlyAscii
                               | "binary_little_endian" => PlyBinaryLittle
                               | "binary_big_endian" => PlyBinaryBig
                               | _ => MeshError.fail (MeshError.Unsupported, "PLY_BAD_FORMAT",
                                        "unsupported PLY format '" ^ fmtS ^ "'")
                           in
                             fmtRef := SOME fmt
                           end
                     | _ =>
                         MeshError.fail (MeshError.Syntax, "PLY_BAD_FORMAT_LINE",
                           "malformed 'format' line in PLY header"))
                  else if kwl = "comment" then
                    commentsRev := extractAfterKeyword (line, 7) :: (!commentsRev)
                  else if kwl = "obj_info" then
                    objInfoRev := extractAfterKeyword (line, 8) :: (!objInfoRev)
                  else if kwl = "element" then
                    (flushElem ();
                     elemCountRef := !elemCountRef + 1;
                     if !elemCountRef > maxElemBlocks then
                       MeshError.fail (MeshError.LimitExceeded, "LIMIT_PLY_ELEMENTS",
                         "PLY header element count exceeds limit (" ^ Int.toString maxElemBlocks ^ ")")
                     else ();
                     case rest of
                       [name, cntS] =>
                         let
                           val cnt =
                             case MeshIoUtil.parseStrictInt cntS of
                               MeshIoUtil.IntOk c => c
                             | MeshIoUtil.IntOverflow =>
                                 MeshError.fail (MeshError.LimitExceeded, "LIMIT_PLY_ELEMENT_COUNT",
                                   "element '" ^ name ^ "' count '" ^ cntS ^ "' exceeds integer limit")
                             | MeshIoUtil.IntInvalid =>
                                 MeshError.fail (MeshError.Syntax, "PLY_BAD_ELEM_COUNT",
                                   "invalid element count '" ^ cntS ^ "'")
                           val () = checkElemCount (name, cnt)
                         in
                           curElemRef := SOME {name = name, count = cnt, propsRev = [], propCount = 0}
                         end
                     | _ =>
                         MeshError.fail (MeshError.Syntax, "PLY_BAD_ELEMENT",
                           "malformed 'element' line in PLY header"))
                  else if kwl = "property" then
                    (case !curElemRef of
                       NONE =>
                         MeshError.fail (MeshError.Syntax, "PLY_PROP_NO_ELEM",
                           "'property' declared before any 'element'")
                     | SOME {name = eName, count, propsRev, propCount} =>
                         let
                           val () =
                             if propCount >= #maxAttributes coreLim then
                               MeshError.fail (MeshError.LimitExceeded, "LIMIT_ATTRIBUTES",
                                 "element '" ^ eName ^ "' exceeds maxAttributes")
                             else ()
                           val prop =
                             case rest of
                               ["list", cntTyS, itemTyS, pName] =>
                                 (case (parseScalarType cntTyS, parseScalarType itemTyS) of
                                    (SOME ct, SOME it) =>
                                      if isFloatScalar ct then
                                        MeshError.fail (MeshError.Format, "PLY_FLOAT_LIST_COUNT",
                                          "list count type cannot be floating-point")
                                      else PropList {name = pName, countTy = ct, itemTy = it}
                                  | _ =>
                                      MeshError.fail (MeshError.Syntax, "PLY_BAD_PROP_TYPE",
                                        "unknown PLY property type in list"))
                             | [tyS, pName] =>
                                 (case parseScalarType tyS of
                                    SOME t => PropScalar {name = pName, ty = t}
                                  | NONE =>
                                      MeshError.fail (MeshError.Syntax, "PLY_BAD_PROP_TYPE",
                                        "unknown PLY property type '" ^ tyS ^ "'"))
                             | _ =>
                                 MeshError.fail (MeshError.Syntax, "PLY_BAD_PROPERTY",
                                   "malformed 'property' line in PLY header")
                         in
                           curElemRef := SOME {
                             name = eName, count = count,
                             propsRev = prop :: propsRev, propCount = propCount + 1
                           }
                         end)
                  else
                    MeshError.fail (MeshError.Syntax, "PLY_UNKNOWN_HEADER_KW",
                      "unexpected PLY header keyword '" ^ kw ^ "'")
                end
        end

      val () = List.app parseLine afterMagic
      val () = flushElem ()
      val fmt =
        case !fmtRef of
          SOME f => f
        | NONE => MeshError.fail (MeshError.Format, "PLY_MISSING_FORMAT",
                    "PLY header missing 'format' declaration")
      val elems = List.rev (!elemsRev)
      val hdr : ply_header = {
        format = fmt,
        comments = List.rev (!commentsRev),
        objInfo = List.rev (!objInfoRev),
        elements = elems
      }
      val avail = IntInf.- (totalBytes, dataOffset)
      val () =
        List.app (fn (el : element_decl) =>
          if null (#properties el) andalso #count el > 0 then
            MeshError.fail (MeshError.Format, "PLY_EMPTY_ELEMENT_PROPS",
              "PLY element '" ^ #name el ^ "' has count " ^ Int.toString (#count el)
              ^ " but zero declared properties")
          else ()) elems
      val () =
        case fmt of
          PlyAscii =>
            let
              (* Every non-empty ASCII row requires at least 2*nProps bytes (token + separator),
                 minus 1 for the final trailing newline that may be omitted. *)
              val minAscii =
                List.foldl (fn (e : element_decl, acc) =>
                  let val np = List.length (#properties e)
                  in
                    if #count e <= 0 orelse np = 0 then acc
                    else IntInf.+ (acc, IntInf.* (IntInf.fromInt (#count e), IntInf.fromInt (2 * np)))
                  end) (IntInf.fromInt 0) elems
              val minRequired =
                if IntInf.> (minAscii, IntInf.fromInt 0) then IntInf.- (minAscii, IntInf.fromInt 1)
                else IntInf.fromInt 0
            in
              if IntInf.< (avail, minRequired) then
                MeshError.fail (MeshError.Format, "PLY_TRUNCATED_PAYLOAD",
                  "ASCII PLY payload (" ^ IntInf.toString avail ^ " bytes) shorter than minimum required "
                  ^ IntInf.toString minRequired ^ " bytes")
              else ()
            end
        | _ =>
            let
              val minPayload = List.foldl (fn (e, acc) => IntInf.+ (acc, elementMinBytes e))
                                 (IntInf.fromInt 0) elems
            in
              if IntInf.< (avail, minPayload) then
                MeshError.fail (MeshError.Format, "PLY_TRUNCATED_PAYLOAD",
                  "binary PLY payload (" ^ IntInf.toString avail ^ " bytes) shorter than minimum required "
                  ^ IntInf.toString minPayload ^ " bytes")
              else ()
            end
    in
      hdr
    end

  fun readHeader (limits : MeshIoLimits.limits) (src : ByteSource.source)
      : {header : ply_header, dataOffset : IntInf.int} =
    let
      val () = MeshIoLimits.validate limits
      val (lines, dataOffset) = readHeaderLinesFromSource (limits, src)
      val hdr = parseHeaderLines (limits, lines, ByteSource.size src, dataOffset)
    in
      {header = hdr, dataOffset = dataOffset}
    end

  (* ---- Buffered binary & ASCII streaming reader over ByteSource ---- *)

  type stream_reader = {
    src : ByteSource.source,
    total : IntInf.int,
    fileOff : IntInf.int ref,
    buf : Word8Vector.vector ref,
    pos : int ref,
    len : int ref
  }

  fun newStreamReader (src : ByteSource.source, startOff : IntInf.int) : stream_reader = {
    src = src,
    total = ByteSource.size src,
    fileOff = ref startOff,
    buf = ref (Word8Vector.fromList []),
    pos = ref 0,
    len = ref 0
  }

  fun ensureBytes (sr : stream_reader, need : int) : bool =
    let
      val curPos = !(#pos sr)
      val curLen = !(#len sr)
      val avail = curLen - curPos
    in
      if avail >= need then true
      else
        let
          val fOff = !(#fileOff sr)
          val rem = IntInf.- (#total sr, fOff)
        in
          if IntInf.<= (rem, IntInf.fromInt 0) then false
          else
            let
              val leftover = Word8VectorSlice.vector
                (Word8VectorSlice.slice (!(#buf sr), curPos, SOME avail))
              val chunkSize = Int.max (65536, need - avail)
              val take = if IntInf.< (rem, IntInf.fromInt chunkSize)
                         then IntInf.toInt rem
                         else chunkSize
              val nextChunk = ByteSource.readExact (#src sr, fOff, take)
              val combined = if avail = 0 then nextChunk else Word8Vector.concat [leftover, nextChunk]
            in
              #fileOff sr := IntInf.+ (fOff, IntInf.fromInt take);
              #buf sr := combined;
              #pos sr := 0;
              #len sr := Word8Vector.length combined;
              !(#len sr) >= need
            end
        end
    end

  fun takeBytes (sr : stream_reader, n : int) : Word8Vector.vector * int =
    if not (ensureBytes (sr, n)) then
      MeshError.fail (MeshError.Format, "PLY_UNEXPECTED_EOF",
        "unexpected end of PLY binary stream")
    else
      let
        val p = !(#pos sr)
      in
        #pos sr := p + n;
        (!(#buf sr), p)
      end

  fun readBinaryScalar (sr : stream_reader, ord : Binary.order, ty : scalar_type) : prop_value =
    let
      val sz = scalarByteSize ty
      val (v, off) = takeBytes (sr, sz)
    in
      case ty of
        PlyInt8 => ValInt (Binary.getI8 (v, off))
      | PlyUInt8 => ValInt (Binary.getU8 (v, off))
      | PlyInt16 => ValInt (Binary.getI16 ord (v, off))
      | PlyUInt16 => ValInt (Binary.getU16 ord (v, off))
      | PlyInt32 => ValInt (Int32.toInt (Binary.getI32 ord (v, off)))
      | PlyUInt32 =>
          let val w = Binary.getU32 ord (v, off)
          in
            ValInt (case Binary.u32ToInt w of
                      SOME k => k
                    | NONE => MeshError.fail (MeshError.LimitExceeded, "PLY_U32_OVERFLOW",
                                "uint32 value exceeds integer range"))
          end
      | PlyFloat32 => ValReal (BinaryFloat.getF32 ord (v, off))
      | PlyFloat64 => ValReal (BinaryFloat.getF64 ord (v, off))
    end

  fun remainingStreamBytes (sr : stream_reader) : IntInf.int =
    IntInf.+ (IntInf.- (#total sr, !(#fileOff sr)), IntInf.fromInt (!(#len sr) - !(#pos sr)))

  fun readBinaryProp (limits : MeshIoLimits.limits, sr : stream_reader, ord : Binary.order, p : property_decl)
      : prop_value =
    case p of
      PropScalar {ty, ...} => readBinaryScalar (sr, ord, ty)
    | PropList {countTy, itemTy, ...} =>
        let
          val cnt =
            case readBinaryScalar (sr, ord, countTy) of
              ValInt k => k
            | _ => MeshError.fail (MeshError.Format, "PLY_BAD_LIST_COUNT", "non-integer list count")
          val () =
            if cnt < 0 orelse cnt > #maxPolygonArity (MeshIoLimits.core limits) then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_POLYGON_ARITY",
                "PLY list length (" ^ Int.toString cnt ^ ") out of allowed bounds")
            else ()
          val needBytes = IntInf.* (IntInf.fromInt cnt, IntInf.fromInt (scalarByteSize itemTy))
          val () =
            if IntInf.> (needBytes, remainingStreamBytes sr) then
              MeshError.fail (MeshError.Format, "PLY_UNEXPECTED_EOF",
                "truncated PLY binary list payload")
            else ()
        in
          if isFloatScalar itemTy then
            let
              val arr = RealArray.array (cnt, 0.0)
              fun lp i =
                if i >= cnt then ()
                else
                  let
                    val r = case readBinaryScalar (sr, ord, itemTy) of
                              ValReal x => x
                            | ValInt k => Real.fromInt k
                            | _ => 0.0
                  in
                    RealArray.update (arr, i, r);
                    lp (i + 1)
                  end
            in
              lp 0;
              ValRealList (RealArray.vector arr)
            end
          else
            let
              val arr = Array.array (cnt, 0)
              fun lp i =
                if i >= cnt then ()
                else
                  let
                    val k = case readBinaryScalar (sr, ord, itemTy) of
                              ValInt x => x
                            | _ => 0
                  in
                    Array.update (arr, i, k);
                    lp (i + 1)
                  end
            in
              lp 0;
              ValIntList (Array.vector arr)
            end
        end

  (* ASCII token streaming over stream_reader *)
  fun nextAsciiToken (sr : stream_reader) : string option =
    let
      val buf = CharBuf.new 32
      fun peekChar () : char option =
        let
          val p = !(#pos sr)
          val l = !(#len sr)
        in
          if p < l then SOME (Byte.byteToChar (Word8Vector.sub (!(#buf sr), p)))
          else if ensureBytes (sr, 1) then
            SOME (Byte.byteToChar (Word8Vector.sub (!(#buf sr), !(#pos sr))))
          else NONE
        end
      fun advance () = #pos sr := !(#pos sr) + 1
      fun skipWs () =
        case peekChar () of
          NONE => false
        | SOME c =>
            if Ascii.isSpace c then (advance (); skipWs ())
            else true
      fun readWord () =
        case peekChar () of
          NONE => ()
        | SOME c =>
            if Ascii.isSpace c then ()
            else
              (if CharBuf.length buf >= 256 then
                 MeshError.fail (MeshError.LimitExceeded, "PLY_TOKEN_TOO_LONG",
                   "ASCII PLY token exceeds 256 bytes")
               else ();
               CharBuf.pushChar (buf, c);
               advance ();
               readWord ())
    in
      if not (skipWs ()) then NONE
      else (readWord (); SOME (CharBuf.toString buf))
    end

  fun parseAsciiScalar (ty : scalar_type, tok : string) : prop_value =
    if isFloatScalar ty then
      case MeshIoUtil.parseStrictReal tok of
        MeshIoUtil.RealOk r => ValReal r
      | MeshIoUtil.RealNonFinite =>
          MeshError.fail (MeshError.Degenerate, "PLY_NONFINITE_FLOAT",
            "non-finite float '" ^ tok ^ "' in PLY")
      | MeshIoUtil.RealInvalid =>
          MeshError.fail (MeshError.Syntax, "PLY_BAD_FLOAT",
            "invalid float '" ^ tok ^ "' in PLY")
    else
      case MeshIoUtil.parseStrictInt tok of
        MeshIoUtil.IntOk k =>
          let
            val isUnsigned =
              case ty of PlyUInt8 => true | PlyUInt16 => true | PlyUInt32 => true | _ => false
          in
            if isUnsigned andalso k < 0 then
              MeshError.fail (MeshError.Format, "PLY_NEG_UNSIGNED",
                "negative integer '" ^ tok ^ "' for unsigned PLY property")
            else ValInt k
          end
      | MeshIoUtil.IntOverflow =>
          MeshError.fail (MeshError.LimitExceeded, "PLY_INT_OVERFLOW",
            "integer '" ^ tok ^ "' overflows integer range in PLY")
      | MeshIoUtil.IntInvalid =>
          MeshError.fail (MeshError.Syntax, "PLY_BAD_INT",
            "invalid integer '" ^ tok ^ "' in PLY")

  fun readAsciiProp (limits : MeshIoLimits.limits, sr : stream_reader, p : property_decl) : prop_value =
    let
      fun reqTok () =
        case nextAsciiToken sr of
          SOME t => t
        | NONE => MeshError.fail (MeshError.Format, "PLY_UNEXPECTED_EOF",
                    "unexpected end of ASCII PLY stream")
    in
      case p of
        PropScalar {ty, ...} => parseAsciiScalar (ty, reqTok ())
      | PropList {countTy, itemTy, ...} =>
          let
            val cnt =
              case parseAsciiScalar (countTy, reqTok ()) of
                ValInt k => k
              | _ => MeshError.fail (MeshError.Syntax, "PLY_BAD_LIST_COUNT", "non-integer list count")
            val () =
              if cnt < 0 orelse cnt > #maxPolygonArity (MeshIoLimits.core limits) then
                MeshError.fail (MeshError.LimitExceeded, "LIMIT_POLYGON_ARITY",
                  "PLY list length (" ^ Int.toString cnt ^ ") out of allowed bounds")
              else ()
            val minNeed = if cnt > 0 then IntInf.fromInt (2 * cnt - 1) else IntInf.fromInt 0
            val () =
              if IntInf.> (minNeed, remainingStreamBytes sr) then
                MeshError.fail (MeshError.Format, "PLY_UNEXPECTED_EOF",
                  "unexpected end of ASCII PLY list payload")
              else ()
          in
            if isFloatScalar itemTy then
              let
                val arr = RealArray.array (cnt, 0.0)
                fun lp i =
                  if i >= cnt then ()
                  else
                    let
                      val r = case parseAsciiScalar (itemTy, reqTok ()) of
                                ValReal x => x
                              | ValInt k => Real.fromInt k
                              | _ => 0.0
                    in
                      RealArray.update (arr, i, r);
                      lp (i + 1)
                    end
              in
                lp 0;
                ValRealList (RealArray.vector arr)
              end
            else
              let
                val arr = Array.array (cnt, 0)
                fun lp i =
                  if i >= cnt then ()
                  else
                    let
                      val k = case parseAsciiScalar (itemTy, reqTok ()) of
                                ValInt x => x
                              | _ => 0
                    in
                      Array.update (arr, i, k);
                      lp (i + 1)
                    end
              in
                lp 0;
                ValIntList (Array.vector arr)
              end
          end
    end

  fun compilePropReaders (limits : MeshIoLimits.limits, fmt : ply_format, sr : stream_reader,
                          props : property_decl list) : (unit -> prop_value) vector =
    case fmt of
      PlyAscii => Vector.fromList (List.map (fn p => fn () => readAsciiProp (limits, sr, p)) props)
    | _ =>
        let val ord = binaryOrder fmt
        in Vector.fromList (List.map (fn p => fn () => readBinaryProp (limits, sr, ord, p)) props) end

  fun readRowCompiled (readers : (unit -> prop_value) vector) : prop_value vector =
    Vector.map (fn r => r ()) readers

  (* ---- Property extraction helpers ---- *)

  fun propValToReal (pv : prop_value) : real =
    case pv of
      ValReal r =>
        if Real.isFinite r then r
        else MeshError.fail (MeshError.Degenerate, "PLY_NONFINITE", "non-finite float in PLY")
    | ValInt k => Real.fromInt k
    | _ => 0.0

  fun propValToColor01 (ty : scalar_type, pv : prop_value) : real =
    case pv of
      ValReal r =>
        if Real.isFinite r then r
        else MeshError.fail (MeshError.Degenerate, "PLY_NONFINITE", "non-finite color in PLY")
    | ValInt k =>
        (case ty of
           PlyUInt16 => Real.fromInt k / 65535.0
         | _ => Real.fromInt k / 255.0)
    | _ => 1.0

  fun findScalarProp (props : property_decl list, names : string list) : (int * scalar_type) option =
    let
      fun search (_, []) = NONE
        | search (i, p :: rest) =
            case p of
              PropScalar {name, ty} =>
                if List.exists (fn nm => nm = name) names then SOME (i, ty)
                else search (i + 1, rest)
            | PropList _ => search (i + 1, rest)
    in
      search (0, props)
    end

  fun findListProp (props : property_decl list, names : string list) : int option =
    let
      fun search (_, []) = NONE
        | search (i, p :: rest) =
            case p of
              PropList {name, ...} =>
                if List.exists (fn nm => nm = name) names then SOME i
                else search (i + 1, rest)
            | PropScalar _ => search (i + 1, rest)
    in
      search (0, props)
    end

  (* ---- O(1)-memory streamRead ---- *)

  fun streamRead (opts : read_options) (src : ByteSource.source)
                 {onHeader : ply_header -> unit,
                  onVertex : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit,
                  onFace : int vector -> unit} : unit =
    let
      val lim = #limits opts
      val {header, dataOffset} = readHeader lim src
      val () = onHeader header
      val sr = newStreamReader (src, dataOffset)
      val fmt = #format header

      fun streamElement (el : element_decl) : unit =
        let
          val props = #properties el
          val readers = compilePropReaders (lim, fmt, sr, props)
          val nProps = Vector.length readers
          val scratch = Array.array (Int.max (1, nProps), ValInt 0)
          fun readIntoScratch () =
            let
              fun lp i =
                if i >= nProps then ()
                else (Array.update (scratch, i, Vector.sub (readers, i) ()); lp (i + 1))
            in
              lp 0
            end
          val count = #count el
        in
          if #name el = "vertex" then
            let
              val ix = findScalarProp (props, ["x"])
              val iy = findScalarProp (props, ["y"])
              val iz = findScalarProp (props, ["z"])
              val inx = findScalarProp (props, ["nx"])
              val iny = findScalarProp (props, ["ny"])
              val inz = findScalarProp (props, ["nz"])
              val hasN = Option.isSome inx andalso Option.isSome iny andalso Option.isSome inz
              val ir = findScalarProp (props, ["red", "r", "diffuse_red"])
              val ig = findScalarProp (props, ["green", "g", "diffuse_green"])
              val ib = findScalarProp (props, ["blue", "b", "diffuse_blue"])
              val ia = findScalarProp (props, ["alpha", "a"])
              val hasC = Option.isSome ir andalso Option.isSome ig andalso Option.isSome ib
              fun getR (SOME (idx, _)) = propValToReal (Array.sub (scratch, idx))
                | getR NONE = 0.0
              fun getC (SOME (idx, ty)) = propValToColor01 (ty, Array.sub (scratch, idx))
                | getC NONE = 1.0
              fun lp i =
                if i >= count then ()
                else
                  let
                    val () = readIntoScratch ()
                    val pt : Geom3d.point3 = {x = getR ix, y = getR iy, z = getR iz}
                    val nOpt =
                      if hasN then SOME {dx = getR inx, dy = getR iny, dz = getR inz}
                      else NONE
                    val cOpt =
                      if hasC then SOME (getC ir, getC ig, getC ib, getC ia)
                      else NONE
                  in
                    onVertex (pt, nOpt, cOpt);
                    lp (i + 1)
                  end
            in
              lp 0
            end
          else if #name el = "face" then
            let
              val ivIdx = findListProp (props, ["vertex_indices", "vertex_index"])
              fun lp i =
                if i >= count then ()
                else
                  let
                    val () = readIntoScratch ()
                  in
                    (case ivIdx of
                       NONE => ()
                     | SOME idx =>
                         case Array.sub (scratch, idx) of
                           ValIntList iv => onFace iv
                         | _ => ());
                    lp (i + 1)
                  end
            in
              lp 0
            end
          else
            let
              fun lp i =
                if i >= count then ()
                else (readIntoScratch (); lp (i + 1))
            in
              lp 0
            end
        end
    in
      List.app streamElement (#elements header)
    end

  (* ---- Generic Document codec ---- *)

  fun decodeDocumentFromSource (limits : MeshIoLimits.limits, src : ByteSource.source) : ply_document =
    let
      val {header, dataOffset} = readHeader limits src
      val sr = newStreamReader (src, dataOffset)
      val fmt = #format header
      val elemsData =
        List.map (fn (el : element_decl) =>
          let
            val cnt = #count el
            val readers = compilePropReaders (limits, fmt, sr, #properties el)
            val rows = Vector.tabulate (cnt, fn _ => readRowCompiled readers)
          in
            (#name el, rows)
          end) (#elements header)
    in
      {header = header, elements = elemsData}
    end

  fun decodeDocument (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : ply_document =
    let
      val () = MeshIoLimits.validate limits
      val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt (Word8Vector.length bytes))
      val src = ByteSource.fromBytes bytes
    in
      (decodeDocumentFromSource (limits, src) before ByteSource.close src)
      handle ex => ((ByteSource.close src handle _ => ()); raise ex)
    end

  (* ---- Converting ply_document -> PolyMesh / Mesh / PointCloud ---- *)

  fun findElement (doc : ply_document, name : string) : (element_decl * prop_value vector vector) option =
    let
      fun search ([], _) = NONE
        | search (_, []) = NONE
        | search (ed :: eds, (_, rows) :: rws) =
            if #name ed = name then SOME (ed, rows)
            else search (eds, rws)
    in
      search (#elements (#header doc), #elements doc)
    end

  fun extractVertexChannels (el : element_decl, rows : prop_value vector vector) =
    let
      val props = #properties el
      val vCount = Vector.length rows
      val ix = findScalarProp (props, ["x"])
      val iy = findScalarProp (props, ["y"])
      val iz = findScalarProp (props, ["z"])
      val () =
        if Option.isSome ix andalso Option.isSome iy andalso Option.isSome iz then ()
        else MeshError.fail (MeshError.Format, "PLY_MISSING_XYZ",
               "PLY vertex element missing x/y/z properties")
      val inx = findScalarProp (props, ["nx"])
      val iny = findScalarProp (props, ["ny"])
      val inz = findScalarProp (props, ["nz"])
      val hasN = Option.isSome inx andalso Option.isSome iny andalso Option.isSome inz
      val iu = findScalarProp (props, ["s", "u", "texture_u"])
      val iv = findScalarProp (props, ["t", "v", "texture_v"])
      val hasUv = Option.isSome iu andalso Option.isSome iv
      val ir = findScalarProp (props, ["red", "r", "diffuse_red"])
      val ig = findScalarProp (props, ["green", "g", "diffuse_green"])
      val ib = findScalarProp (props, ["blue", "b", "diffuse_blue"])
      val ia = findScalarProp (props, ["alpha", "a"])
      val hasC = Option.isSome ir andalso Option.isSome ig andalso Option.isSome ib

      val posArr = RealArray.array (3 * vCount, 0.0)
      val normOpt = if hasN then SOME (RealArray.array (3 * vCount, 0.0)) else NONE
      val uvOpt = if hasUv then SOME (RealArray.array (2 * vCount, 0.0)) else NONE
      val colOpt = if hasC then SOME (RealArray.array (4 * vCount, 1.0)) else NONE

      fun getR (row, SOME (idx, _)) = propValToReal (Vector.sub (row, idx))
        | getR (_, NONE) = 0.0
      fun getC (row, SOME (idx, ty)) = propValToColor01 (ty, Vector.sub (row, idx))
        | getC (_, NONE) = 1.0

      fun fillV i =
        if i >= vCount then ()
        else
          let val row = Vector.sub (rows, i)
          in
            RealArray.update (posArr, 3 * i, getR (row, ix));
            RealArray.update (posArr, 3 * i + 1, getR (row, iy));
            RealArray.update (posArr, 3 * i + 2, getR (row, iz));
            (case normOpt of
               NONE => ()
             | SOME a =>
                 (RealArray.update (a, 3 * i, getR (row, inx));
                  RealArray.update (a, 3 * i + 1, getR (row, iny));
                  RealArray.update (a, 3 * i + 2, getR (row, inz))));
            (case uvOpt of
               NONE => ()
             | SOME a =>
                 (RealArray.update (a, 2 * i, getR (row, iu));
                  RealArray.update (a, 2 * i + 1, getR (row, iv))));
            (case colOpt of
               NONE => ()
             | SOME a =>
                 (RealArray.update (a, 4 * i, getC (row, ir));
                  RealArray.update (a, 4 * i + 1, getC (row, ig));
                  RealArray.update (a, 4 * i + 2, getC (row, ib));
                  RealArray.update (a, 4 * i + 3, getC (row, ia))));
            fillV (i + 1)
          end
      val () = fillV 0

      (* Custom vertex scalar attributes *)
      val stdNames = ["x", "y", "z", "nx", "ny", "nz",
                      "s", "u", "texture_u", "t", "v", "texture_v",
                      "red", "r", "diffuse_red", "green", "g", "diffuse_green",
                      "blue", "b", "diffuse_blue", "alpha", "a"]
      fun collectCustom (idx, [], acc) = List.rev acc
        | collectCustom (idx, p :: rest, acc) =
            case p of
              PropScalar {name, ty} =>
                if List.exists (fn s => s = name) stdNames then
                  collectCustom (idx + 1, rest, acc)
                else if isFloatScalar ty then
                  let
                    val data = RealVector.tabulate (vCount, fn i =>
                      propValToReal (Vector.sub (Vector.sub (rows, i), idx)))
                  in
                    collectCustom (idx + 1, rest,
                      (name, Mesh.CustomReal {components = 1, data = data}) :: acc)
                  end
                else
                  let
                    val data = Vector.tabulate (vCount, fn i =>
                      case Vector.sub (Vector.sub (rows, i), idx) of
                        ValInt k => k
                      | ValReal r => Real.round r
                      | _ => 0)
                  in
                    collectCustom (idx + 1, rest,
                      (name, Mesh.CustomInt {components = 1, data = data}) :: acc)
                  end
            | PropList _ => collectCustom (idx + 1, rest, acc)
      val customVerts = collectCustom (0, props, [])
    in
      {
        vCount = vCount,
        positions = RealArray.vector posArr,
        normals = Option.map RealArray.vector normOpt,
        texcoords = Option.map RealArray.vector uvOpt,
        colors = Option.map RealArray.vector colOpt,
        customVertexAttrs = customVerts
      }
    end

  fun decodePointCloud (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : MeshPointCloud.t =
    let
      val doc = decodeDocument limits bytes
    in
      case findElement (doc, "vertex") of
        NONE => MeshPointCloud.empty
      | SOME (el, rows) =>
          let
            val vc = extractVertexChannels (el, rows)
          in
            MeshPointCloud.fromRaw {
              positions = #positions vc,
              normals = #normals vc,
              colors = #colors vc,
              intensities = NONE,
              customAttrs = #customVertexAttrs vc
            }
          end
    end

  fun docToPoly (lim : MeshIoLimits.limits, doc : ply_document, vcOpt : {
        vCount : int,
        positions : RealVector.vector,
        normals : RealVector.vector option,
        texcoords : RealVector.vector option,
        colors : RealVector.vector option,
        customVertexAttrs : (string * Mesh.custom_attr) list
      } option) : PolyMesh.t =
    case vcOpt of
      NONE => PolyMesh.empty
    | SOME vc =>
          let
            val vCount = #vCount vc
          in
            case findElement (doc, "face") of
              SOME (fEl, fRows) =>
                let
                  val props = #properties fEl
                  val fCount = Vector.length fRows
                  val ivIdx =
                    case findListProp (props, ["vertex_indices", "vertex_index"]) of
                      SOME idx => idx
                    | NONE => MeshError.fail (MeshError.Format, "PLY_MISSING_FACE_INDICES",
                                "PLY face element missing vertex_indices property")
                  val ftIdxOpt = findListProp (props, ["texcoord"])
                  val offsArr = Array.array (fCount + 1, 0)
                  val fpDyn = DynArray.new (3 * fCount, 0)
                  val ftDynOpt =
                    if Option.isSome ftIdxOpt andalso not (Option.isSome (#texcoords vc))
                    then SOME (DynArray.new (3 * fCount, 0))
                    else NONE
                  val uvDynOpt =
                    if Option.isSome ftIdxOpt andalso not (Option.isSome (#texcoords vc))
                    then SOME (DynArray.new (6 * fCount, 0.0))
                    else NONE
                  fun fillF f =
                    if f >= fCount then ()
                    else
                      let
                        val row = Vector.sub (fRows, f)
                        val iv =
                          case Vector.sub (row, ivIdx) of
                            ValIntList xs => xs
                          | _ => MeshError.fail (MeshError.Format, "PLY_BAD_FACE_LIST",
                                   "face vertex_indices is not an integer list")
                        val arity = Vector.length iv
                        val () = MeshIoLimits.checkPolygonArity (lim, arity)
                        val () =
                          Vector.app (fn vi =>
                            if vi < 0 orelse vi >= vCount then
                              MeshError.fail (MeshError.InvalidIndex, "PLY_INDEX_OOB",
                                "face vertex index " ^ Int.toString vi ^ " out of bounds [0, "
                                ^ Int.toString vCount ^ ")")
                            else DynArray.push (fpDyn, vi)) iv
                        val () =
                          case (ftIdxOpt, ftDynOpt, uvDynOpt) of
                            (SOME fti, SOME ftD, SOME uvD) =>
                              (case Vector.sub (row, fti) of
                                 ValRealList rvs =>
                                   if RealVector.length rvs = 2 * arity then
                                     let
                                       val baseUv = DynArray.length uvD div 2
                                       fun cpU i =
                                         if i >= arity then ()
                                         else
                                           let
                                             val u = RealVector.sub (rvs, 2 * i)
                                             val v = RealVector.sub (rvs, 2 * i + 1)
                                           in
                                             if not (Real.isFinite u andalso Real.isFinite v) then
                                               MeshError.fail (MeshError.Degenerate, "PLY_NONFINITE",
                                                 "non-finite face texcoord in PLY")
                                             else ();
                                             DynArray.push (uvD, u);
                                             DynArray.push (uvD, v);
                                             DynArray.push (ftD, baseUv + i);
                                             cpU (i + 1)
                                           end
                                     in
                                       cpU 0
                                     end
                                   else ()
                               | _ => ())
                          | _ => ()
                        val () = Array.update (offsArr, f + 1, DynArray.length fpDyn)
                      in
                        fillF (f + 1)
                      end
                  val () = fillF 0
                  val fpVec = DynArray.toVector fpDyn
                  val useFaceUvs =
                    case (ftDynOpt, uvDynOpt) of
                      (SOME ftD, SOME uvD) =>
                        DynArray.length uvD > 0 andalso DynArray.length ftD = Vector.length fpVec
                    | _ => false
                  val finalUvs =
                    if useFaceUvs then
                      case uvDynOpt of
                        SOME uvD => SOME (RealVector.tabulate (DynArray.length uvD, fn i => DynArray.sub (uvD, i)))
                      | NONE => #texcoords vc
                    else #texcoords vc
                  val finalFaceUvs =
                    if useFaceUvs then
                      case ftDynOpt of
                        SOME ftD => SOME (DynArray.toVector ftD)
                      | NONE => Option.map (fn _ => fpVec) (#texcoords vc)
                    else Option.map (fn _ => fpVec) (#texcoords vc)
                in
                  PolyMesh.fromRaw {
                    name = NONE,
                    positions = #positions vc,
                    normals = #normals vc,
                    texcoords = finalUvs,
                    colors = #colors vc,
                    faceOffsets = Array.vector offsArr,
                    facePositions = fpVec,
                    faceNormals = Option.map (fn _ => fpVec) (#normals vc),
                    faceTexcoords = finalFaceUvs,
                    faceColors = Option.map (fn _ => fpVec) (#colors vc),
                    faceMaterialIds = NONE,
                    faceSmoothingGroups = NONE
                  }
                end
            | NONE =>
                (* Check tristrips element if present *)
                (case findElement (doc, "tristrips") of
                   SOME (sEl, sRows) =>
                     let
                       val ivIdx =
                         case findListProp (#properties sEl, ["vertex_indices", "vertex_index"]) of
                           SOME idx => idx
                         | NONE => MeshError.fail (MeshError.Format, "PLY_MISSING_STRIP_INDICES",
                                     "PLY tristrips element missing vertex_indices")
                       val trisDyn = DynArray.new (256, (0, 0, 0))
                       fun emitStrip (iv : int vector) =
                         let
                           val n = Vector.length iv
                           fun step (i, runLen, flip) =
                             if i >= n then ()
                             else
                               let val v = Vector.sub (iv, i)
                               in
                                 if v < 0 then step (i + 1, 0, false)
                                 else if v >= vCount then
                                   MeshError.fail (MeshError.InvalidIndex, "PLY_INDEX_OOB",
                                     "tristrip index out of bounds")
                                 else if runLen < 2 then
                                   step (i + 1, runLen + 1, false)
                                 else
                                   let
                                     val a = Vector.sub (iv, i - 2)
                                     val b = Vector.sub (iv, i - 1)
                                     val () = MeshIoLimits.checkTriangles (lim, DynArray.length trisDyn + 1)
                                   in
                                     if flip then DynArray.push (trisDyn, (b, a, v))
                                     else DynArray.push (trisDyn, (a, b, v));
                                     step (i + 1, runLen + 1, not flip)
                                   end
                               end
                         in
                           step (0, 0, false)
                         end
                       val () =
                         Vector.app (fn row =>
                           case Vector.sub (row, ivIdx) of
                             ValIntList iv => emitStrip iv
                           | _ => ()) sRows
                       val tCount = DynArray.length trisDyn
                       val fpArr = Array.array (3 * tCount, 0)
                       val () =
                         DynArray.appi (fn (t, (a, b, c)) =>
                           (Array.update (fpArr, 3 * t, a);
                            Array.update (fpArr, 3 * t + 1, b);
                            Array.update (fpArr, 3 * t + 2, c))) trisDyn
                       val fpVec = Array.vector fpArr
                     in
                       PolyMesh.fromRaw {
                         name = NONE,
                         positions = #positions vc,
                         normals = #normals vc,
                         texcoords = #texcoords vc,
                         colors = #colors vc,
                         faceOffsets = Vector.tabulate (tCount + 1, fn i => 3 * i),
                         facePositions = fpVec,
                         faceNormals = Option.map (fn _ => fpVec) (#normals vc),
                         faceTexcoords = Option.map (fn _ => fpVec) (#texcoords vc),
                         faceColors = Option.map (fn _ => fpVec) (#colors vc),
                         faceMaterialIds = NONE,
                         faceSmoothingGroups = NONE
                       }
                     end
                 | NONE =>
                     PolyMesh.fromRaw {
                       name = NONE,
                       positions = #positions vc,
                       normals = #normals vc,
                       texcoords = #texcoords vc,
                       colors = #colors vc,
                       faceOffsets = Vector.fromList [0],
                       facePositions = Vector.fromList [],
                       faceNormals = NONE,
                       faceTexcoords = NONE,
                       faceColors = NONE,
                       faceMaterialIds = NONE,
                       faceSmoothingGroups = NONE
                     })
          end

  fun decodePoly (opts : read_options) (bytes : Word8Vector.vector) : PolyMesh.t =
    let
      val lim = #limits opts
      val doc = decodeDocument lim bytes
      val vcOpt = Option.map extractVertexChannels (findElement (doc, "vertex"))
    in
      docToPoly (lim, doc, vcOpt)
    end

  fun decodeMesh (opts : read_options) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val lim = #limits opts
      val doc = decodeDocument lim bytes
      val vcOpt = Option.map extractVertexChannels (findElement (doc, "vertex"))
      val pm = docToPoly (lim, doc, vcOpt)
      val baseMesh = PolyMesh.toMesh (#triangulateMode opts) pm
      val () = MeshIoLimits.checkTriangles (lim, Mesh.triangleCount baseMesh)
    in
      case vcOpt of
        NONE => baseMesh
      | SOME vc =>
          if Mesh.vertexCount baseMesh = #vCount vc andalso not (null (#customVertexAttrs vc)) then
            List.foldl (fn ((k, attr), acc) => Mesh.withCustomVertexAttr (acc, k, attr))
              baseMesh (#customVertexAttrs vc)
          else baseMesh
    end

  (* ---- Encoding helpers ---- *)

  fun fmtReal (x : real) : string =
    let
      val v = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 9)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun writeBinaryScalar (sink : ByteSink.sink, ord : Binary.order, ty : scalar_type, pv : prop_value) : unit =
    let
      val sz = scalarByteSize ty
      val arr = Word8Array.array (sz, 0w0)
      fun asInt (ValInt k) = k
        | asInt (ValReal r) = Real.round r
        | asInt _ = 0
      fun asReal (ValReal r) = r
        | asReal (ValInt k) = Real.fromInt k
        | asReal _ = 0.0
    in
      (case ty of
         PlyInt8 => Binary.setI8 (arr, 0, asInt pv)
       | PlyUInt8 => Binary.setU8 (arr, 0, asInt pv)
       | PlyInt16 => Binary.setI16 ord (arr, 0, asInt pv)
       | PlyUInt16 => Binary.setU16 ord (arr, 0, asInt pv)
       | PlyInt32 => Binary.setI32 ord (arr, 0, Int32.fromInt (asInt pv))
       | PlyUInt32 => Binary.setU32 ord (arr, 0, Word32.fromInt (asInt pv))
       | PlyFloat32 => BinaryFloat.setF32 ord (arr, 0, asReal pv)
       | PlyFloat64 => BinaryFloat.setF64 ord (arr, 0, asReal pv));
      ByteSink.writeBytes (sink, Word8Array.vector arr)
    end

  fun writeAsciiScalar (sink : ByteSink.sink, ty : scalar_type, pv : prop_value) : unit =
    let
      val s =
        if isFloatScalar ty then
          case pv of
            ValReal r => fmtReal r
          | ValInt k => fmtReal (Real.fromInt k)
          | _ => "0"
        else
          case pv of
            ValInt k => MeshIoUtil.fmtInt k
          | ValReal r => MeshIoUtil.fmtInt (Real.round r)
          | _ => "0"
    in
      ByteSink.writeString (sink, s)
    end

  fun sanitizeHeaderLine (s : string) : string =
    String.map (fn #"\n" => #" " | #"\r" => #" " | c => c) s

  fun writeHeaderToSink (hdr : ply_header, sink : ByteSink.sink) : unit =
    let
      val () = ByteSink.writeString (sink, "ply\n")
      val () = ByteSink.writeString (sink, "format " ^ formatName (#format hdr) ^ " 1.0\n")
      val () = List.app (fn c => ByteSink.writeString (sink, "comment " ^ sanitizeHeaderLine c ^ "\n")) (#comments hdr)
      val () = List.app (fn oInfo => ByteSink.writeString (sink, "obj_info " ^ sanitizeHeaderLine oInfo ^ "\n")) (#objInfo hdr)
      val () =
        List.app (fn (el : element_decl) =>
          (ByteSink.writeString (sink, "element " ^ sanitizeHeaderLine (#name el) ^ " " ^ Int.toString (#count el) ^ "\n");
           List.app (fn p =>
             case p of
               PropScalar {name, ty} =>
                 ByteSink.writeString (sink, "property " ^ scalarTypeName ty ^ " " ^ sanitizeHeaderLine name ^ "\n")
             | PropList {name, countTy, itemTy} =>
                 ByteSink.writeString (sink,
                   "property list " ^ scalarTypeName countTy ^ " "
                   ^ scalarTypeName itemTy ^ " " ^ sanitizeHeaderLine name ^ "\n"))
             (#properties el)))
          (#elements hdr)
    in
      ByteSink.writeString (sink, "end_header\n")
    end

  fun checkBinaryListCount (countTy : scalar_type, n : int) : unit =
    case countTy of
      PlyUInt8 =>
        if n < 0 orelse n > 255 then
          MeshError.fail (MeshError.Unsupported, "PLY_LIST_COUNT_OVERFLOW",
            "binary PLY uint8 list length (" ^ Int.toString n ^ ") exceeds 255")
        else ()
    | PlyInt8 =>
        if n < 0 orelse n > 127 then
          MeshError.fail (MeshError.Unsupported, "PLY_LIST_COUNT_OVERFLOW",
            "binary PLY int8 list length (" ^ Int.toString n ^ ") exceeds 127")
        else ()
    | PlyUInt16 =>
        if n < 0 orelse n > 65535 then
          MeshError.fail (MeshError.Unsupported, "PLY_LIST_COUNT_OVERFLOW",
            "binary PLY uint16 list length (" ^ Int.toString n ^ ") exceeds 65535")
        else ()
    | PlyInt16 =>
        if n < 0 orelse n > 32767 then
          MeshError.fail (MeshError.Unsupported, "PLY_LIST_COUNT_OVERFLOW",
            "binary PLY int16 list length (" ^ Int.toString n ^ ") exceeds 32767")
        else ()
    | _ =>
        if n < 0 then
          MeshError.fail (MeshError.Format, "PLY_NEG_LIST_COUNT",
            "negative binary PLY list length")
        else ()

  fun encodeDocument (doc : ply_document) : Word8Vector.vector =
    let
      val hdr = #header doc
      val fmt = #format hdr
      val () =
        if List.length (#elements hdr) <> List.length (#elements doc) then
          MeshError.fail (MeshError.Format, "PLY_ELEM_MISMATCH",
            "PLY document element count does not match header")
        else ()
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeHeaderToSink (hdr, sink)
      fun writeProp (p : property_decl, pv : prop_value) =
        case p of
          PropScalar {ty, ...} =>
            (case fmt of
               PlyAscii => writeAsciiScalar (sink, ty, pv)
             | _ => writeBinaryScalar (sink, binaryOrder fmt, ty, pv))
        | PropList {countTy, itemTy, ...} =>
            (case pv of
               ValIntList iv =>
                 let val n = Vector.length iv
                 in
                   (case fmt of
                      PlyAscii =>
                        (ByteSink.writeString (sink, Int.toString n);
                         Vector.app (fn k => ByteSink.writeString (sink, " " ^ MeshIoUtil.fmtInt k)) iv)
                    | _ =>
                        let val ord = binaryOrder fmt
                        in
                          checkBinaryListCount (countTy, n);
                          writeBinaryScalar (sink, ord, countTy, ValInt n);
                          Vector.app (fn k => writeBinaryScalar (sink, ord, itemTy, ValInt k)) iv
                        end)
                 end
             | ValRealList rv =>
                 let val n = RealVector.length rv
                 in
                   (case fmt of
                      PlyAscii =>
                        (ByteSink.writeString (sink, Int.toString n);
                         RealVector.app (fn r => ByteSink.writeString (sink, " " ^ fmtReal r)) rv)
                    | _ =>
                        let val ord = binaryOrder fmt
                        in
                          checkBinaryListCount (countTy, n);
                          writeBinaryScalar (sink, ord, countTy, ValInt n);
                          RealVector.app (fn r => writeBinaryScalar (sink, ord, itemTy, ValReal r)) rv
                        end)
                 end
             | _ => ())
      val () =
        ListPair.appEq (fn (el : element_decl, (_, rows)) =>
          let
            val props = #properties el
            val nProps = List.length props
          in
            if Vector.length rows <> #count el then
              MeshError.fail (MeshError.Format, "PLY_ROW_COUNT_MISMATCH",
                "PLY element '" ^ #name el ^ "' row count does not match header")
            else ();
            Vector.app (fn row =>
              let
                val () =
                  if Vector.length row < nProps then
                    MeshError.fail (MeshError.Format, "PLY_ROW_PROP_MISMATCH",
                      "PLY element '" ^ #name el ^ "' row has fewer properties than header")
                  else ()
                fun lp (i, []) = ()
                  | lp (i, p :: rest) =
                      (if fmt = PlyAscii andalso i > 0 then ByteSink.writeString (sink, " ") else ();
                       writeProp (p, Vector.sub (row, i));
                       lp (i + 1, rest))
              in
                lp (0, props);
                if fmt = PlyAscii then ByteSink.writeString (sink, "\n") else ()
              end) rows
          end) (#elements hdr, #elements doc)
    in
      ByteSink.close sink;
      finish ()
    end

  fun clampU8 (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x <= 0.0 then 0
    else if x >= 1.0 then 255
    else Int.min (255, Int.max (0, Real.round (x * 255.0)))

  fun streamWriteMesh (opts : write_options)
                      {vertexCount : int,
                       faceCount : int,
                       hasNormals : bool,
                       hasColors : bool,
                       writeVertices : (Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) -> unit,
                       writeFaces : (int vector -> unit) -> unit}
                      (sink : ByteSink.sink) : unit =
    let
      val () =
        if vertexCount < 0 orelse faceCount < 0 then
          MeshError.fail (MeshError.InvalidAttribute, "PLY_NEG_COUNT",
            "streamWriteMesh vertexCount and faceCount must be non-negative")
        else ()
      val fmt = #format opts
      val realTy = if #doublePrecision opts then PlyFloat64 else PlyFloat32
      val vProps =
        [PropScalar {name = "x", ty = realTy},
         PropScalar {name = "y", ty = realTy},
         PropScalar {name = "z", ty = realTy}]
        @ (if hasNormals then
             [PropScalar {name = "nx", ty = realTy},
              PropScalar {name = "ny", ty = realTy},
              PropScalar {name = "nz", ty = realTy}]
           else [])
        @ (if hasColors then
             [PropScalar {name = "red", ty = PlyUInt8},
              PropScalar {name = "green", ty = PlyUInt8},
              PropScalar {name = "blue", ty = PlyUInt8},
              PropScalar {name = "alpha", ty = PlyUInt8}]
           else [])
      val fProps = [PropList {name = "vertex_indices", countTy = PlyUInt8, itemTy = PlyInt32}]
      val hdr : ply_header = {
        format = fmt,
        comments = #comments opts,
        objInfo = [],
        elements = [
          {name = "vertex", count = vertexCount, properties = vProps},
          {name = "face", count = faceCount, properties = fProps}
        ]
      }
      val () = writeHeaderToSink (hdr, sink)
      val rSz = scalarByteSize realTy
      val vBytes = 3 * rSz + (if hasNormals then 3 * rSz else 0) + (if hasColors then 4 else 0)
      val vBuf = Word8Array.array (vBytes, 0w0)
      val ord = binaryOrder fmt
      fun setReal (off, x) =
        if #doublePrecision opts then BinaryFloat.setF64 ord (vBuf, off, x)
        else BinaryFloat.setF32 ord (vBuf, off, x)
      val vEmitted = ref 0
      fun emitV (pt : Geom3d.point3, nOpt : Geom3d.vec3 option, cOpt : (real * real * real * real) option) =
        (vEmitted := !vEmitted + 1;
         case fmt of
           PlyAscii =>
             (ByteSink.writeString (sink, fmtReal (#x pt) ^ " " ^ fmtReal (#y pt) ^ " " ^ fmtReal (#z pt));
              (if hasNormals then
                 let val n = Option.getOpt (nOpt, Geom3d.zeroVec3)
                 in ByteSink.writeString (sink, " " ^ fmtReal (#dx n) ^ " " ^ fmtReal (#dy n) ^ " " ^ fmtReal (#dz n)) end
               else ());
              (if hasColors then
                 let val (r, g, b, a) = Option.getOpt (cOpt, (1.0, 1.0, 1.0, 1.0))
                 in
                   ByteSink.writeString (sink,
                     " " ^ Int.toString (clampU8 r) ^ " " ^ Int.toString (clampU8 g)
                     ^ " " ^ Int.toString (clampU8 b) ^ " " ^ Int.toString (clampU8 a))
                 end
               else ());
              ByteSink.writeString (sink, "\n"))
         | _ =>
             let
               val () = setReal (0, #x pt)
               val () = setReal (rSz, #y pt)
               val () = setReal (2 * rSz, #z pt)
               val off1 = 3 * rSz
               val off2 =
                 if hasNormals then
                   let val n = Option.getOpt (nOpt, Geom3d.zeroVec3)
                   in
                     setReal (off1, #dx n);
                     setReal (off1 + rSz, #dy n);
                     setReal (off1 + 2 * rSz, #dz n);
                     off1 + 3 * rSz
                   end
                 else off1
               val () =
                 if hasColors then
                   let val (r, g, b, a) = Option.getOpt (cOpt, (1.0, 1.0, 1.0, 1.0))
                   in
                     Binary.setU8 (vBuf, off2, clampU8 r);
                     Binary.setU8 (vBuf, off2 + 1, clampU8 g);
                     Binary.setU8 (vBuf, off2 + 2, clampU8 b);
                     Binary.setU8 (vBuf, off2 + 3, clampU8 a)
                   end
                 else ()
             in
               ByteSink.writeBytes (sink, Word8Array.vector vBuf)
             end)
      val () = writeVertices emitV
      val () =
        if !vEmitted <> vertexCount then
          MeshError.fail (MeshError.Format, "PLY_VERT_COUNT_MISMATCH",
            "streamWriteMesh emitted " ^ Int.toString (!vEmitted) ^ " vertices, expected " ^ Int.toString vertexCount)
        else ()
      val triBuf = Word8Array.array (13, 0w0)
      val fEmitted = ref 0
      fun emitF (iv : int vector) =
        let val k = Vector.length iv
        in
          fEmitted := !fEmitted + 1;
          case fmt of
            PlyAscii =>
              (ByteSink.writeString (sink, Int.toString k);
               Vector.app (fn vi => ByteSink.writeString (sink, " " ^ MeshIoUtil.fmtInt vi)) iv;
               ByteSink.writeString (sink, "\n"))
          | _ =>
              if k < 3 orelse k > 255 then
                MeshError.fail (MeshError.Unsupported, "PLY_FACE_ARITY_BINARY",
                  "binary PLY streamWriteMesh face arity (" ^ Int.toString k
                  ^ ") out of uint8 range [3, 255]")
              else if k = 3 then
                (Binary.setU8 (triBuf, 0, 3);
                 Binary.setI32 ord (triBuf, 1, Int32.fromInt (Vector.sub (iv, 0)));
                 Binary.setI32 ord (triBuf, 5, Int32.fromInt (Vector.sub (iv, 1)));
                 Binary.setI32 ord (triBuf, 9, Int32.fromInt (Vector.sub (iv, 2)));
                 ByteSink.writeBytes (sink, Word8Array.vector triBuf))
              else
                let
                  val buf = Word8Array.array (1 + 4 * k, 0w0)
                  val () = Binary.setU8 (buf, 0, k)
                  fun cp i =
                    if i >= k then ()
                    else (Binary.setI32 ord (buf, 1 + 4 * i, Int32.fromInt (Vector.sub (iv, i)));
                          cp (i + 1))
                in
                  cp 0;
                  ByteSink.writeBytes (sink, Word8Array.vector buf)
                end
        end
      val () = writeFaces emitF
      val () =
        if !fEmitted <> faceCount then
          MeshError.fail (MeshError.Format, "PLY_FACE_COUNT_MISMATCH",
            "streamWriteMesh emitted " ^ Int.toString (!fEmitted) ^ " faces, expected " ^ Int.toString faceCount)
        else ()
    in
      ()
    end

  fun encodeMesh (opts : write_options) (m : Mesh.t) : Word8Vector.vector =
    let
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val normOpt = Mesh.normals m
      val uvOpt = Mesh.texcoords0 m
      val colOpt = Mesh.colors m
      val customVerts = #customVertexAttrs (Mesh.toRaw m)
    in
      if not (Option.isSome uvOpt) andalso null customVerts then
        let
          val (sink, finish) = ByteSink.toBytes ()
          fun writeV emit =
            let
              fun lp i =
                if i >= vCount then ()
                else
                  let
                    val pt = Mesh.vertexPos (m, i)
                    val nOpt = Option.map (fn ns =>
                      {dx = RealVector.sub (ns, 3 * i),
                       dy = RealVector.sub (ns, 3 * i + 1),
                       dz = RealVector.sub (ns, 3 * i + 2)}) normOpt
                    val cOpt = Option.map (fn cs =>
                      (RealVector.sub (cs, 4 * i),
                       RealVector.sub (cs, 4 * i + 1),
                       RealVector.sub (cs, 4 * i + 2),
                       RealVector.sub (cs, 4 * i + 3))) colOpt
                  in
                    emit (pt, nOpt, cOpt);
                    lp (i + 1)
                  end
            in
              lp 0
            end
          fun writeF emit =
            let
              fun lp f =
                if f >= tCount then ()
                else
                  let val (a, b, c) = Mesh.triangleIndices (m, f)
                  in
                    emit (Vector.fromList [a, b, c]);
                    lp (f + 1)
                  end
            in
              lp 0
            end
        in
          streamWriteMesh opts {
            vertexCount = vCount,
            faceCount = tCount,
            hasNormals = Option.isSome normOpt,
            hasColors = Option.isSome colOpt,
            writeVertices = writeV,
            writeFaces = writeF
          } sink;
          ByteSink.close sink;
          finish ()
        end
      else
        let
          val realTy = if #doublePrecision opts then PlyFloat64 else PlyFloat32
          val customProps = List.concat (List.map (fn (k, attr) =>
            case attr of
              Mesh.CustomReal {components, ...} =>
                if components = 1 then [PropScalar {name = k, ty = realTy}]
                else List.tabulate (components, fn c =>
                  PropScalar {name = k ^ "_" ^ Int.toString c, ty = realTy})
            | Mesh.CustomInt {components, ...} =>
                if components = 1 then [PropScalar {name = k, ty = PlyInt32}]
                else List.tabulate (components, fn c =>
                  PropScalar {name = k ^ "_" ^ Int.toString c, ty = PlyInt32})) customVerts)
          val vProps =
            [PropScalar {name = "x", ty = realTy},
             PropScalar {name = "y", ty = realTy},
             PropScalar {name = "z", ty = realTy}]
            @ (if Option.isSome normOpt then
                 [PropScalar {name = "nx", ty = realTy},
                  PropScalar {name = "ny", ty = realTy},
                  PropScalar {name = "nz", ty = realTy}]
               else [])
            @ (if Option.isSome uvOpt then
                 [PropScalar {name = "s", ty = realTy},
                  PropScalar {name = "t", ty = realTy}]
               else [])
            @ (if Option.isSome colOpt then
                 [PropScalar {name = "red", ty = PlyUInt8},
                  PropScalar {name = "green", ty = PlyUInt8},
                  PropScalar {name = "blue", ty = PlyUInt8},
                  PropScalar {name = "alpha", ty = PlyUInt8}]
               else [])
            @ customProps
          val vRows = Vector.tabulate (vCount, fn i =>
            let
              val p = Mesh.vertexPos (m, i)
              val base = [ValReal (#x p), ValReal (#y p), ValReal (#z p)]
              val ns =
                case normOpt of
                  NONE => []
                | SOME n => [ValReal (RealVector.sub (n, 3 * i)),
                             ValReal (RealVector.sub (n, 3 * i + 1)),
                             ValReal (RealVector.sub (n, 3 * i + 2))]
              val uvs =
                case uvOpt of
                  NONE => []
                | SOME u => [ValReal (RealVector.sub (u, 2 * i)),
                             ValReal (RealVector.sub (u, 2 * i + 1))]
              val cs =
                case colOpt of
                  NONE => []
                | SOME c => [ValInt (clampU8 (RealVector.sub (c, 4 * i))),
                             ValInt (clampU8 (RealVector.sub (c, 4 * i + 1))),
                             ValInt (clampU8 (RealVector.sub (c, 4 * i + 2))),
                             ValInt (clampU8 (RealVector.sub (c, 4 * i + 3)))]
              val cust = List.concat (List.map (fn (_, attr) =>
                case attr of
                  Mesh.CustomReal {components, data} =>
                    List.tabulate (components, fn c =>
                      ValReal (RealVector.sub (data, components * i + c)))
                | Mesh.CustomInt {components, data} =>
                    List.tabulate (components, fn c =>
                      ValInt (Vector.sub (data, components * i + c)))) customVerts)
            in
              Vector.fromList (base @ ns @ uvs @ cs @ cust)
            end)
          val fProps = [PropList {name = "vertex_indices", countTy = PlyUInt8, itemTy = PlyInt32}]
          val fRows = Vector.tabulate (tCount, fn f =>
            let val (a, b, c) = Mesh.triangleIndices (m, f)
            in Vector.fromList [ValIntList (Vector.fromList [a, b, c])] end)
        in
          encodeDocument {
            header = {
              format = #format opts,
              comments = #comments opts,
              objInfo = [],
              elements = [
                {name = "vertex", count = vCount, properties = vProps},
                {name = "face", count = tCount, properties = fProps}
              ]
            },
            elements = [("vertex", vRows), ("face", fRows)]
          }
        end
    end

  fun encodePoly (opts : write_options) (pm : PolyMesh.t) : Word8Vector.vector =
    let
      val raw = PolyMesh.toRaw pm
      val vCount = PolyMesh.vertexCount pm
      val fCount = PolyMesh.faceCount pm
      val pos = #positions raw
      val realTy = if #doublePrecision opts then PlyFloat64 else PlyFloat32
      (* Only encode per-vertex colors if 1:1 with vertex count *)
      val colPerVertOpt =
        case #colors raw of
          SOME cs => if RealVector.length cs = 4 * vCount then SOME cs else NONE
        | NONE => NONE
      val vProps =
        [PropScalar {name = "x", ty = realTy},
         PropScalar {name = "y", ty = realTy},
         PropScalar {name = "z", ty = realTy}]
        @ (if Option.isSome colPerVertOpt then
             [PropScalar {name = "red", ty = PlyUInt8},
              PropScalar {name = "green", ty = PlyUInt8},
              PropScalar {name = "blue", ty = PlyUInt8},
              PropScalar {name = "alpha", ty = PlyUInt8}]
           else [])
      val vRows = Vector.tabulate (vCount, fn i =>
        let
          val base = [ValReal (RealVector.sub (pos, 3 * i)),
                      ValReal (RealVector.sub (pos, 3 * i + 1)),
                      ValReal (RealVector.sub (pos, 3 * i + 2))]
          val cs =
            case colPerVertOpt of
              NONE => []
            | SOME c => [ValInt (clampU8 (RealVector.sub (c, 4 * i))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 1))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 2))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 3)))]
        in
          Vector.fromList (base @ cs)
        end)
      val maxArity =
        let
          fun lp (f, mx) =
            if f >= fCount then mx
            else
              let val a = PolyMesh.faceArity (pm, f)
              in lp (f + 1, if a > mx then a else mx) end
        in
          lp (0, 0)
        end
      val countTy =
        if maxArity <= 255 then PlyUInt8
        else if maxArity <= 65535 then PlyUInt16
        else PlyInt32
      val fProps = [PropList {name = "vertex_indices", countTy = countTy, itemTy = PlyInt32}]
      val fRows = Vector.tabulate (fCount, fn f =>
        Vector.fromList [ValIntList (PolyMesh.faceVertexIndices (pm, f))])
    in
      encodeDocument {
        header = {
          format = #format opts,
          comments = #comments opts,
          objInfo = [],
          elements = [
            {name = "vertex", count = vCount, properties = vProps},
            {name = "face", count = fCount, properties = fProps}
          ]
        },
        elements = [("vertex", vRows), ("face", fRows)]
      }
    end

  fun encodePointCloud (opts : write_options) (pc : MeshPointCloud.t) : Word8Vector.vector =
    let
      val raw = MeshPointCloud.toRaw pc
      val vCount = MeshPointCloud.pointCount pc
      val pos = #positions raw
      val realTy = if #doublePrecision opts then PlyFloat64 else PlyFloat32
      val vProps =
        [PropScalar {name = "x", ty = realTy},
         PropScalar {name = "y", ty = realTy},
         PropScalar {name = "z", ty = realTy}]
        @ (if Option.isSome (#normals raw) then
             [PropScalar {name = "nx", ty = realTy},
              PropScalar {name = "ny", ty = realTy},
              PropScalar {name = "nz", ty = realTy}]
           else [])
        @ (if Option.isSome (#colors raw) then
             [PropScalar {name = "red", ty = PlyUInt8},
              PropScalar {name = "green", ty = PlyUInt8},
              PropScalar {name = "blue", ty = PlyUInt8},
              PropScalar {name = "alpha", ty = PlyUInt8}]
           else [])
      val vRows = Vector.tabulate (vCount, fn i =>
        let
          val base = [ValReal (RealVector.sub (pos, 3 * i)),
                      ValReal (RealVector.sub (pos, 3 * i + 1)),
                      ValReal (RealVector.sub (pos, 3 * i + 2))]
          val ns =
            case #normals raw of
              NONE => []
            | SOME n => [ValReal (RealVector.sub (n, 3 * i)),
                         ValReal (RealVector.sub (n, 3 * i + 1)),
                         ValReal (RealVector.sub (n, 3 * i + 2))]
          val cs =
            case #colors raw of
              NONE => []
            | SOME c => [ValInt (clampU8 (RealVector.sub (c, 4 * i))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 1))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 2))),
                         ValInt (clampU8 (RealVector.sub (c, 4 * i + 3)))]
        in
          Vector.fromList (base @ ns @ cs)
        end)
    in
      encodeDocument {
        header = {
          format = #format opts,
          comments = #comments opts,
          objInfo = [],
          elements = [{name = "vertex", count = vCount, properties = vProps}]
        },
        elements = [("vertex", vRows)]
      }
    end

  fun readMeshFile (opts : read_options) (path : string) : Mesh.t =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val bytes =
        FileIo.readBytesBounded (#maxBufferBytes lim, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
            "PLY file exceeds maxBufferBytes (" ^ IntInf.toString limit ^ ")")
        | IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "PLY_OPEN_FAILED",
            "cannot read PLY file '" ^ name ^ "' (" ^ function ^ ")")
    in
      decodeMesh opts bytes
    end

  fun writeMeshFile (opts : write_options) (path : string) (m : Mesh.t) : unit =
    let
      val bytes = encodeMesh opts m
    in
      FileIo.writeBytes (path, bytes)
      handle IO.Io {name, function, ...} =>
        MeshError.fail (MeshError.IoError, "PLY_WRITE_FAILED",
          "cannot write PLY file '" ^ name ^ "' (" ^ function ^ ")")
    end
end
