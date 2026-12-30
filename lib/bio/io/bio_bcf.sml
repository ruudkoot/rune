(* Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access
   query engine, and on-the-fly `.csi` builder over `BioBgzf` and `BioVcf`. *)

(* Implements: BIO_BCF *)
structure BioBcf :> BIO_BCF =
struct
  (* ---- Types ---- *)

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type write_config = {
    level : Deflate.level,
    buildCsi : {minShift : int, depth : int} option
  }

  datatype bcf_elem_type =
      BcfVoid
    | BcfInt8
    | BcfInt16
    | BcfInt32
    | BcfFloat32
    | BcfChar

  type header_dicts = {
    contigByRid : string IntMap.map,
    contigToRid : int StringMap.map,
    maxContigRid : int,
    filterByIdx : string IntMap.map,
    infoByIdx : BioVcf.field_meta IntMap.map,
    formatByIdx : BioVcf.field_meta IntMap.map,
    nameToIdx : int StringMap.map,
    infoTypes : BioVcf.field_type StringMap.map,
    formatTypes : BioVcf.field_type StringMap.map
  }

  type bin_acc = {
    minVoff : BioBgzf.voffset,
    chunks : BioIndex.chunk list ref
  }

  type ref_csi_acc = {
    bins : bin_acc IntMap.map ref,
    tileMin : BioBgzf.voffset IntMap.map ref,
    longSpans : (IntInf.int * IntInf.int * BioBgzf.voffset) list ref,
    firstVoff : BioBgzf.voffset option ref,
    lastVoff : BioBgzf.voffset ref,
    mappedCount : Word64.word ref
  }

  type csi_builder = {
    minShift : int,
    depth : int,
    maxBins : int option,
    totalBins : int ref,
    prevRefId : int ref,
    prevPos : Int64.int ref,
    refs : ref_csi_acc vector
  }

  type reader = {
    cfg : read_config,
    bgzf : BioBgzf.reader,
    hdr : BioVcf.header,
    dicts : header_dicts,
    closed : bool ref
  }

  type writer = {
    cfg : write_config,
    bgzf : BioBgzf.writer,
    hdr : BioVcf.header,
    dicts : header_dicts,
    csi : csi_builder option,
    closed : bool ref
  }

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val defaultWriteConfig : write_config = {
    level = Deflate.Default,
    buildCsi = NONE
  }

  (* ---- BCF 2.2 Sentinels & Host Caps ---- *)

  val i8Missing : int = ~128
  val i8End : int = ~127
  val i8MinValid : int = ~120
  val i8MaxValid : int = 127

  val i16Missing : int = ~32768
  val i16End : int = ~32767
  val i16MinValid : int = ~32760
  val i16MaxValid : int = 32767

  val i32MissingW : Word32.word = 0wx80000000 : Word32.word
  val i32EndW : Word32.word = 0wx80000001 : Word32.word
  val i32ReservedEndW : Word32.word = 0wx80000007 : Word32.word

  val f32MissingW : Word32.word = 0wx7F800001 : Word32.word
  val f32EndW : Word32.word = 0wx7F800002 : Word32.word
  val f32ReservedEndW : Word32.word = 0wx7F800007 : Word32.word

  val hostMaxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.min (IntInf.fromInt m, IntInf.fromInt Word8Vector.maxLen)
    | NONE => IntInf.fromInt Word8Vector.maxLen

  (* ---- Error Wrapping Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, off : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = off
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "BCF buffer capacity exceeded", NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "BCF sink capacity exceeded", NONE)
    | ByteReader.Truncated {offset, wanted, remaining} =>
        failBio (BioError.Format, "TRUNCATED_BCF",
                 "truncated BCF payload at offset " ^ Int.toString offset ^
                 " (wanted " ^ Int.toString wanted ^ ", remaining " ^ Int.toString remaining ^ ")",
                 SOME (IntInf.fromInt offset))
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in BCF", NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BCF", NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "BCF allocation exceeds vector size limit", NONE)
    | _ => raise exn

  (* ---- Dictionary & Header Helpers ---- *)

  fun findAttr ([], _ : string) = NONE
    | findAttr ((k, v) :: rest, target) =
        if k = target then SOME v else findAttr (rest, target)

  fun setAttr (key : string, value : string, extra : (string * string) list) : (string * string) list =
    let
      fun go [] = [(key, value)]
        | go ((k, v) :: rest) =
            if k = key then (k, value) :: rest
            else (k, v) :: go rest
    in
      go extra
    end

  fun parseNonNegIdx (s : string, label : string) : int =
    let
      val n = String.size s
      fun allDig i =
        if i >= n then true
        else Ascii.isDigit (String.sub (s, i)) andalso allDig (i + 1)
    in
      if n = 0 orelse not (allDig 0) then
        failBio (BioError.Format, "INVALID_BCF_IDX",
                 "invalid IDX '" ^ s ^ "' on " ^ label, NONE)
      else
        (case Int.fromString s of
           SOME v => v
         | NONE => failBio (BioError.Format, "INVALID_BCF_IDX",
                            "invalid IDX '" ^ s ^ "' on " ^ label, NONE))
        handle Overflow =>
          failBio (BioError.Format, "INVALID_BCF_IDX",
                   "IDX overflow on " ^ label, NONE)
    end

  fun buildHeaderDicts (hdr : BioVcf.header) : header_dicts =
    let
      val contigsVec = #contigs hdr
      val contigByRidRef = ref (IntMap.empty : string IntMap.map)
      val contigToRidRef = ref (StringMap.empty : int StringMap.map)
      val usedContigIdx = ref IntSet.empty
      val nextContigAuto = ref 0
      val maxContigRidRef = ref ~1

      fun allocContigIdx () : int =
        let
          fun loop k =
            if IntSet.member (!usedContigIdx, k) then loop (k + 1)
            else (usedContigIdx := IntSet.add (!usedContigIdx, k); nextContigAuto := k + 1; k)
        in
          loop (!nextContigAuto)
        end

      val () = Vector.app (fn (c : BioVcf.contig_meta) =>
        case findAttr (#extra c, "IDX") of
          NONE => ()
        | SOME idxStr =>
            let val idx = parseNonNegIdx (idxStr, "contig:" ^ #id c) in
              usedContigIdx := IntSet.add (!usedContigIdx, idx);
              contigByRidRef := IntMap.insert (!contigByRidRef, idx, #id c);
              contigToRidRef := StringMap.insertIfAbsent (!contigToRidRef, #id c, idx);
              if idx > !maxContigRidRef then maxContigRidRef := idx else ()
            end) contigsVec

      val () = Vector.app (fn (c : BioVcf.contig_meta) =>
        case findAttr (#extra c, "IDX") of
          SOME _ => ()
        | NONE =>
            let val idx = allocContigIdx () in
              contigByRidRef := IntMap.insert (!contigByRidRef, idx, #id c);
              contigToRidRef := StringMap.insertIfAbsent (!contigToRidRef, #id c, idx);
              if idx > !maxContigRidRef then maxContigRidRef := idx else ()
            end) contigsVec

      val nameToIdx = ref (StringMap.insert (StringMap.empty, "PASS", 0))
      val usedIdx = ref (IntSet.singleton 0)
      val nextAuto = ref 1

      fun allocFreshIdx () : int =
        let
          fun loop k =
            if IntSet.member (!usedIdx, k) then loop (k + 1)
            else (usedIdx := IntSet.add (!usedIdx, k); nextAuto := k + 1; k)
        in
          loop (!nextAuto)
        end

      fun registerExplicit (id : string, extra : (string * string) list) : unit =
        case findAttr (extra, "IDX") of
          NONE => ()
        | SOME idxStr =>
            let val idx = parseNonNegIdx (idxStr, id) in
              case StringMap.find (!nameToIdx, id) of
                SOME prev =>
                  if prev <> idx then
                    failBio (BioError.Format, "CONFLICTING_BCF_IDX",
                             "conflicting IDX values for '" ^ id ^ "'", NONE)
                  else ()
              | NONE =>
                  (nameToIdx := StringMap.insert (!nameToIdx, id, idx);
                   usedIdx := IntSet.add (!usedIdx, idx))
            end

      val () = List.app (fn (f : BioVcf.simple_meta) => registerExplicit (#id f, #extra f)) (#filters hdr)
      val () = List.app (fn (m : BioVcf.field_meta) => registerExplicit (#id m, #extra m)) (#infos hdr)
      val () = List.app (fn (m : BioVcf.field_meta) => registerExplicit (#id m, #extra m)) (#formats hdr)

      fun ensureAssigned (id : string) : int =
        case StringMap.find (!nameToIdx, id) of
          SOME idx => idx
        | NONE =>
            let val idx = allocFreshIdx () in
              nameToIdx := StringMap.insert (!nameToIdx, id, idx);
              idx
            end

      val filterMap = ref (IntMap.singleton (0, "PASS"))
      val () = List.app (fn (f : BioVcf.simple_meta) =>
        let val idx = ensureAssigned (#id f) in
          filterMap := IntMap.insert (!filterMap, idx, #id f)
        end) (#filters hdr)

      val infoMap = ref IntMap.empty
      val infoTypes0 = StringMap.insert (StringMap.empty, "END", BioVcf.TypeInteger)
      val infoTypesRef = ref infoTypes0
      val () = List.app (fn (m : BioVcf.field_meta) =>
        let val idx = ensureAssigned (#id m) in
          infoMap := IntMap.insert (!infoMap, idx, m);
          infoTypesRef := StringMap.insert (!infoTypesRef, #id m, #fieldType m)
        end) (#infos hdr)

      val formatMap = ref IntMap.empty
      val formatTypesRef = ref StringMap.empty
      val () = List.app (fn (m : BioVcf.field_meta) =>
        let val idx = ensureAssigned (#id m) in
          formatMap := IntMap.insert (!formatMap, idx, m);
          formatTypesRef := StringMap.insert (!formatTypesRef, #id m, #fieldType m)
        end) (#formats hdr)
    in
      {contigByRid = !contigByRidRef,
       contigToRid = !contigToRidRef,
       maxContigRid = !maxContigRidRef,
       filterByIdx = !filterMap,
       infoByIdx = !infoMap,
       formatByIdx = !formatMap,
       nameToIdx = !nameToIdx,
       infoTypes = !infoTypesRef,
       formatTypes = !formatTypesRef}
    end

  fun annotateHeaderWithIdx (hdr : BioVcf.header, dicts : header_dicts) : BioVcf.header =
    let
      val nameToIdx = #nameToIdx dicts
      fun idxOf id =
        case StringMap.find (nameToIdx, id) of
          SOME i => Int.toString i
        | NONE => "0"
      val hasPass = List.exists (fn (f : BioVcf.simple_meta) => #id f = "PASS") (#filters hdr)
      val filters0 =
        if hasPass then #filters hdr
        else {id = "PASS", description = "All filters passed", extra = []} :: #filters hdr
      val filters' =
        List.map (fn (f : BioVcf.simple_meta) =>
          {id = #id f,
           description = #description f,
           extra = setAttr ("IDX", idxOf (#id f), #extra f)}) filters0
      val infos' =
        List.map (fn (m : BioVcf.field_meta) =>
          {id = #id m,
           number = #number m,
           fieldType = #fieldType m,
           description = #description m,
           extra = setAttr ("IDX", idxOf (#id m), #extra m)}) (#infos hdr)
      val formats' =
        List.map (fn (m : BioVcf.field_meta) =>
          {id = #id m,
           number = #number m,
           fieldType = #fieldType m,
           description = #description m,
           extra = setAttr ("IDX", idxOf (#id m), #extra m)}) (#formats hdr)
      val contigs' =
        Vector.mapi (fn (i, c : BioVcf.contig_meta) =>
          let
            val cid =
              case StringMap.find (#contigToRid dicts, #id c) of
                SOME r => r
              | NONE => i
          in
            {id = #id c,
             length = #length c,
             extra = setAttr ("IDX", Int.toString cid, #extra c)}
          end) (#contigs hdr)
      val ff = if #fileFormat hdr = "" then "VCFv4.2" else #fileFormat hdr
    in
      {fileFormat = ff,
       contigs = contigs',
       filters = filters',
       infos = infos',
       formats = formats',
       alts = #alts hdr,
       otherMeta = #otherMeta hdr,
       samples = #samples hdr}
    end

  (* ---- Typed BCF Vector Primitives (Decoder) ---- *)

  fun decodeElemType (code : int) : bcf_elem_type =
    case code of
      0 => BcfVoid
    | 1 => BcfInt8
    | 2 => BcfInt16
    | 3 => BcfInt32
    | 5 => BcfFloat32
    | 7 => BcfChar
    | _ =>
        failBio (BioError.Format, "INVALID_BCF_TYPE",
                 "unsupported BCF typed vector code " ^ Int.toString code, NONE)

  fun elemSize BcfVoid = 0
    | elemSize BcfInt8 = 1
    | elemSize BcfInt16 = 2
    | elemSize BcfInt32 = 4
    | elemSize BcfFloat32 = 4
    | elemSize BcfChar = 1

  fun readI8 (r : ByteReader.t) : int * ByteReader.t =
    let val (u, r') = ByteReader.readU8 r in
      (if u >= 128 then u - 256 else u, r')
    end

  fun readI16LE (r : ByteReader.t) : int * ByteReader.t =
    let val (u, r') = ByteReader.readU16LE r in
      (if u >= 32768 then u - 65536 else u, r')
    end

  fun readI32LEWord (r : ByteReader.t) : Word32.word * ByteReader.t =
    ByteReader.readU32LE r

  fun word32ToIntChecked (w : Word32.word, label : string) : int =
    let
      val i32 = Binary.word32ToInt32 w
    in
      Int32.toInt i32
      handle Overflow =>
        failBio (BioError.Coordinate, "BCF_INT_OVERFLOW",
                 "32-bit BCF integer overflows host Int.int in " ^ label, NONE)
    end

  fun readScalarIntChecked (r : ByteReader.t, label : string) : int * ByteReader.t =
    let
      val (td, r1) = ByteReader.readU8 r
      val typ = decodeElemType (td mod 16)
      val lenNib = td div 16
      val () =
        if lenNib <> 1 then
          failBio (BioError.Format, "EXPECTED_BCF_SCALAR_INT",
                   "expected scalar integer (count=1) for " ^ label, NONE)
        else ()
    in
      case typ of
        BcfInt8 =>
          let val (v, r2) = readI8 r1 in
            if v < i8MinValid then
              failBio (BioError.Format, "MISSING_BCF_SCALAR_INT",
                       "missing/sentinel integer for " ^ label, NONE)
            else (v, r2)
          end
      | BcfInt16 =>
          let val (v, r2) = readI16LE r1 in
            if v < i16MinValid then
              failBio (BioError.Format, "MISSING_BCF_SCALAR_INT",
                       "missing/sentinel integer for " ^ label, NONE)
            else (v, r2)
          end
      | BcfInt32 =>
          let val (w, r2) = readI32LEWord r1 in
            if Word32.>= (w, i32MissingW) andalso Word32.<= (w, i32ReservedEndW) then
              failBio (BioError.Format, "MISSING_BCF_SCALAR_INT",
                       "missing/sentinel integer for " ^ label, NONE)
            else (word32ToIntChecked (w, label), r2)
          end
      | _ =>
          failBio (BioError.Format, "EXPECTED_BCF_INT_TYPE",
                   "expected integer type for " ^ label, NONE)
    end

  fun readTypedHeader (r : ByteReader.t, label : string) : bcf_elem_type * int * ByteReader.t =
    let
      val (td, r1) = ByteReader.readU8 r
      val typ = decodeElemType (td mod 16)
      val lenNib = td div 16
    in
      if lenNib < 15 then (typ, lenNib, r1)
      else
        let val (cnt, r2) = readScalarIntChecked (r1, label ^ ".length") in
          if cnt < 0 then
            failBio (BioError.Format, "NEGATIVE_BCF_LEN",
                     "negative BCF vector length in " ^ label, NONE)
          else (typ, cnt, r2)
        end
    end

  fun checkSpanBytes (r : ByteReader.t, typ : bcf_elem_type, totalElems : int, label : string) : unit =
    let
      val esz = elemSize typ
      val needed = IntInf.* (IntInf.fromInt totalElems, IntInf.fromInt esz)
      val rem = IntInf.fromInt (ByteReader.remaining r)
    in
      if IntInf.> (needed, rem) then
        failBio (BioError.Format, "TRUNCATED_BCF_VECTOR",
                 "BCF vector '" ^ label ^ "' exceeds record bounds", NONE)
      else ()
    end

  fun readTypedString (r : ByteReader.t, label : string) : string * ByteReader.t =
    let
      val (typ, cnt, r1) = readTypedHeader (r, label)
    in
      case typ of
        BcfVoid => ("", r1)
      | BcfChar =>
          let
            val () = checkSpanBytes (r1, BcfChar, cnt, label)
            val (bv, r2) = ByteReader.readBytes (r1, cnt)
          in
            (Byte.bytesToString bv, r2)
          end
      | _ =>
          failBio (BioError.Format, "EXPECTED_BCF_CHAR",
                   "expected BCF Char vector for " ^ label, NONE)
    end

  datatype decoded_int =
      DecIntVal of int
    | DecIntMissing
    | DecIntEnd

  fun readOneIntElem (r : ByteReader.t, typ : bcf_elem_type, label : string)
      : decoded_int * ByteReader.t =
    case typ of
      BcfInt8 =>
        let val (v, r') = readI8 r in
          if v = i8Missing then (DecIntMissing, r')
          else if v = i8End then (DecIntEnd, r')
          else if v < i8MinValid then (DecIntMissing, r')
          else (DecIntVal v, r')
        end
    | BcfInt16 =>
        let val (v, r') = readI16LE r in
          if v = i16Missing then (DecIntMissing, r')
          else if v = i16End then (DecIntEnd, r')
          else if v < i16MinValid then (DecIntMissing, r')
          else (DecIntVal v, r')
        end
    | BcfInt32 =>
        let val (w, r') = readI32LEWord r in
          if w = i32MissingW then (DecIntMissing, r')
          else if w = i32EndW then (DecIntEnd, r')
          else if Word32.> (w, i32EndW) andalso Word32.<= (w, i32ReservedEndW) then (DecIntMissing, r')
          else (DecIntVal (word32ToIntChecked (w, label)), r')
        end
    | _ =>
        failBio (BioError.Format, "EXPECTED_BCF_INT",
                 "expected integer vector for " ^ label, NONE)

  datatype decoded_float =
      DecFloatVal of real
    | DecFloatMissing
    | DecFloatEnd

  fun readOneFloatElem (r : ByteReader.t) : decoded_float * ByteReader.t =
    let
      val (sl, r') = ByteReader.readSlice (r, 4)
      val vec = Word8VectorSlice.vector sl
      val w = Binary.getU32LE (vec, 0)
    in
      if w = f32MissingW then (DecFloatMissing, r')
      else if w = f32EndW then (DecFloatEnd, r')
      else if Word32.> (w, f32EndW) andalso Word32.<= (w, f32ReservedEndW) then (DecFloatMissing, r')
      else (DecFloatVal (BinaryFloat.getF32LE (vec, 0)), r')
    end

  fun readIntVectorList (r : ByteReader.t, typ : bcf_elem_type, cnt : int, label : string)
      : int option list * ByteReader.t =
    let
      val () = checkSpanBytes (r, typ, cnt, label)
      fun loop (i : int, cur : ByteReader.t, ended : bool, acc : int option list) =
        if i >= cnt then (List.rev acc, cur)
        else
          let val (d, cur') = readOneIntElem (cur, typ, label) in
            if ended then loop (i + 1, cur', true, acc)
            else
              case d of
                DecIntVal v => loop (i + 1, cur', false, SOME v :: acc)
              | DecIntMissing => loop (i + 1, cur', false, NONE :: acc)
              | DecIntEnd => loop (i + 1, cur', true, acc)
          end
    in
      loop (0, r, false, [])
    end

  fun readFloatVectorList (r : ByteReader.t, cnt : int, label : string)
      : real option list * ByteReader.t =
    let
      val () = checkSpanBytes (r, BcfFloat32, cnt, label)
      fun loop (i : int, cur : ByteReader.t, ended : bool, acc : real option list) =
        if i >= cnt then (List.rev acc, cur)
        else
          let val (d, cur') = readOneFloatElem cur in
            if ended then loop (i + 1, cur', true, acc)
            else
              case d of
                DecFloatVal v => loop (i + 1, cur', false, SOME v :: acc)
              | DecFloatMissing => loop (i + 1, cur', false, NONE :: acc)
              | DecFloatEnd => loop (i + 1, cur', true, acc)
          end
    in
      loop (0, r, false, [])
    end

  fun splitChar (sep : char, s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = sep then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun stripTrailingNul (s : string) : string =
    let
      val n = String.size s
      fun findNul i =
        if i >= n then n
        else if String.sub (s, i) = #"\000" then i
        else findNul (i + 1)
      val endIdx = findNul 0
    in
      if endIdx = n then s else String.substring (s, 0, endIdx)
    end

  fun hasBracket (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else
          let val c = String.sub (s, i) in
            c = #"[" orelse c = #"]" orelse go (i + 1)
          end
    in
      go 0
    end

  fun decodeAltString (tok : string) : BioVcf.alt_allele =
    let val n = String.size tok in
      if tok = "*" then BioVcf.AltSpanningDel
      else if tok = "<NON_REF>" orelse tok = "<*>" then BioVcf.AltNonRef
      else if n >= 3 andalso String.sub (tok, 0) = #"<" andalso String.sub (tok, n - 1) = #">" then
        BioVcf.AltSymbolic tok
      else if hasBracket tok orelse (n >= 2 andalso (String.sub (tok, 0) = #"." orelse String.sub (tok, n - 1) = #".")) then
        BioVcf.AltBreakend tok
      else
        BioVcf.AltBases tok
    end

  fun decodeCharStrings (ftOpt : BioVcf.field_type option, s : string, label : string)
      : BioVcf.field_value =
    let
      val clean = stripTrailingNul s
    in
      if clean = "" orelse clean = "\007" then
        case ftOpt of
          SOME BioVcf.TypeCharacter => BioVcf.ValChars [NONE]
        | _ => BioVcf.ValStrings [NONE]
      else
        let
          val parts = splitChar (#",", clean)
        in
          case ftOpt of
            SOME BioVcf.TypeCharacter =>
              BioVcf.ValChars (List.map (fn p =>
                if p = "." orelse p = "" orelse p = "\007" then NONE
                else if String.size p = 1 then SOME (String.sub (p, 0))
                else failBio (BioError.Format, "INVALID_BCF_CHAR",
                              "expected single character in " ^ label ^ ", got '" ^ p ^ "'", NONE)) parts)
          | _ =>
              BioVcf.ValStrings (List.map (fn p => if p = "." orelse p = "\007" then NONE else SOME p) parts)
        end
    end

  fun decodeTypedFieldValue (ftOpt : BioVcf.field_type option, r : ByteReader.t, label : string)
      : BioVcf.field_value * ByteReader.t =
    let
      val (typ, cnt, r1) = readTypedHeader (r, label)
    in
      case typ of
        BcfVoid => (BioVcf.ValFlag, r1)
      | BcfInt8 =>
          let val (xs, r2) = readIntVectorList (r1, BcfInt8, cnt, label) in
            case ftOpt of
              SOME BioVcf.TypeFlag => (BioVcf.ValFlag, r2)
            | _ => (BioVcf.ValInts xs, r2)
          end
      | BcfInt16 =>
          let val (xs, r2) = readIntVectorList (r1, BcfInt16, cnt, label) in
            case ftOpt of
              SOME BioVcf.TypeFlag => (BioVcf.ValFlag, r2)
            | _ => (BioVcf.ValInts xs, r2)
          end
      | BcfInt32 =>
          let val (xs, r2) = readIntVectorList (r1, BcfInt32, cnt, label) in
            case ftOpt of
              SOME BioVcf.TypeFlag => (BioVcf.ValFlag, r2)
            | _ => (BioVcf.ValInts xs, r2)
          end
      | BcfFloat32 =>
          let val (xs, r2) = readFloatVectorList (r1, cnt, label) in
            (BioVcf.ValFloats xs, r2)
          end
      | BcfChar =>
          let
            val () = checkSpanBytes (r1, BcfChar, cnt, label)
            val (bv, r2) = ByteReader.readBytes (r1, cnt)
          in
            (decodeCharStrings (ftOpt, Byte.bytesToString bv, label), r2)
          end
    end

  fun decodeGtForSample (r : ByteReader.t, typ : bcf_elem_type, cnt : int)
      : BioVcf.genotype * ByteReader.t =
    let
      fun loop (i : int, cur : ByteReader.t, ended : bool, sawMissingSentinel : bool, acc : BioVcf.gt_allele list) =
        if i >= cnt then
          if null acc andalso sawMissingSentinel then ([{allele = NONE, phased = false}], cur)
          else (List.rev acc, cur)
        else
          let val (d, cur') = readOneIntElem (cur, typ, "GT") in
            if ended then loop (i + 1, cur', true, sawMissingSentinel, acc)
            else
              case d of
                DecIntEnd => loop (i + 1, cur', true, sawMissingSentinel, acc)
              | DecIntMissing =>
                  if null acc andalso not sawMissingSentinel then
                    loop (i + 1, cur', false, true, acc)
                  else
                    let
                      val acc' =
                        if null acc andalso sawMissingSentinel then
                          [{allele = NONE, phased = false}, {allele = NONE, phased = false}]
                        else
                          {allele = NONE, phased = false} :: acc
                    in
                      loop (i + 1, cur', false, true, acc')
                    end
              | DecIntVal v =>
                  if v < 0 then
                    failBio (BioError.Format, "INVALID_BCF_GT",
                             "negative encoded BCF genotype value " ^ Int.toString v, NONE)
                  else
                    let
                      val phased = (v mod 2) = 1
                      val allele = if v < 2 then NONE else SOME ((v div 2) - 1)
                      val baseAcc =
                        if null acc andalso sawMissingSentinel then
                          [{allele = NONE, phased = false}]
                        else acc
                    in
                      loop (i + 1, cur', false, sawMissingSentinel,
                            {allele = allele, phased = phased} :: baseAcc)
                    end
          end
    in
      loop (0, r, false, false, [])
    end

  (* ---- BCF Record Decoder ---- *)

  fun decodeBcfRecord (cfg : read_config, hdr : BioVcf.header, dicts : header_dicts,
                       shared : Word8Vector.vector, indiv : Word8Vector.vector) : BioVcf.record =
    let
      val r0 = ByteReader.fromVector shared
      val (ridW, r1) = ByteReader.readU32LE r0
      val (posW, r2) = ByteReader.readU32LE r1
      val (rlenW, r3) = ByteReader.readU32LE r2
      val (qualSl, r4) = ByteReader.readSlice (r3, 4)
      val (nInfo, r5) = ByteReader.readU16LE r4
      val (nAllele, r6) = ByteReader.readU16LE r5
      val (nFmtSampleW, r7) = ByteReader.readU32LE r6

      val rid = word32ToIntChecked (ridW, "chrom")
      val chrom =
        case IntMap.find (#contigByRid dicts, rid) of
          SOME name => name
        | NONE =>
            failBio (BioError.Format, "INVALID_BCF_RID",
                     "BCF contig index " ^ Int.toString rid ^ " out of header bounds", NONE)

      val pos32 = Binary.word32ToInt32 posW
      val pos64 = Int64.fromLarge (Int32.toLarge pos32)
      val pos = BioCoord.posFromZero pos64
      val _ = rlenW

      val qualVec = Word8VectorSlice.vector qualSl
      val qualW = Binary.getU32LE (qualVec, 0)
      val qual =
        if qualW = f32MissingW orelse qualW = f32EndW
           orelse (Word32.> (qualW, f32EndW) andalso Word32.<= (qualW, f32ReservedEndW)) then
          NONE
        else
          SOME (BinaryFloat.getF32LE (qualVec, 0))

      val nSample = Word32.toInt (Word32.andb (nFmtSampleW, 0wx00FFFFFF : Word32.word))
      val nFmt = Word32.toInt (Word32.>> (nFmtSampleW, 0w24))
      val hdrSamples = Vector.length (#samples hdr)
      val () =
        if nSample <> hdrSamples then
          failBio (BioError.Format, "BCF_SAMPLE_COUNT_MISMATCH",
                   "BCF record n_sample (" ^ Int.toString nSample ^
                   ") <> header samples (" ^ Int.toString hdrSamples ^ ")", NONE)
        else ()
      val () =
        if nAllele < 1 then
          failBio (BioError.Format, "BCF_NO_ALLELES",
                   "BCF record must declare at least 1 allele (REF)", NONE)
        else ()

      val (idStr, r8) = readTypedString (r7, "ID")
      val ids = if idStr = "" orelse idStr = "." then [] else splitChar (#";", idStr)

      fun readAlleles (i : int, cur : ByteReader.t, acc : string list) : string list * ByteReader.t =
        if i >= nAllele then (List.rev acc, cur)
        else
          let val (a, cur') = readTypedString (cur, "ALLELE") in
            readAlleles (i + 1, cur', a :: acc)
          end
      val (alleleStrs, r9) = readAlleles (0, r8, [])
      val (refAllele, altAlleles) =
        case alleleStrs of
          refA :: alts => (refA, List.map decodeAltString alts)
        | [] => failBio (BioError.Format, "BCF_NO_ALLELES", "missing REF allele", NONE)

      val (fltTyp, fltCnt, r10) = readTypedHeader (r9, "FILTER")
      val (filters, r11) =
        case fltTyp of
          BcfVoid => ([], r10)
        | _ =>
            let
              val (fIdxs, r10') = readIntVectorList (r10, fltTyp, fltCnt, "FILTER")
              fun lookupFilter NONE = NONE
                | lookupFilter (SOME fid) =
                    case IntMap.find (#filterByIdx dicts, fid) of
                      SOME name => SOME name
                    | NONE =>
                        case #mode cfg of
                          BioError.Lenient => SOME ("FILTER_" ^ Int.toString fid)
                        | BioError.Strict =>
                            failBio (BioError.Format, "UNKNOWN_BCF_FILTER_IDX",
                                     "unknown BCF FILTER IDX " ^ Int.toString fid, NONE)
            in
              (List.mapPartial lookupFilter fIdxs, r10')
            end

      fun readInfos (i : int, cur : ByteReader.t, acc : (string * BioVcf.field_value) list)
          : (string * BioVcf.field_value) list * ByteReader.t =
        if i >= nInfo then (List.rev acc, cur)
        else
          let
            val (keyIdx, cur1) = readScalarIntChecked (cur, "INFO.key")
            val (keyName, ftOpt) =
              case IntMap.find (#infoByIdx dicts, keyIdx) of
                SOME m => (#id m, SOME (#fieldType m))
              | NONE =>
                  case #mode cfg of
                    BioError.Lenient => ("INFO_" ^ Int.toString keyIdx, NONE)
                  | BioError.Strict =>
                      failBio (BioError.Format, "UNKNOWN_BCF_INFO_IDX",
                               "unknown BCF INFO IDX " ^ Int.toString keyIdx, NONE)
            val (fv, cur2) = decodeTypedFieldValue (ftOpt, cur1, "INFO." ^ keyName)
          in
            readInfos (i + 1, cur2, (keyName, fv) :: acc)
          end
      val (info, rEndShared) = readInfos (0, r11, [])
      val () =
        if #mode cfg = BioError.Strict andalso not (ByteReader.isEmpty rEndShared) then
          failBio (BioError.Format, "BCF_TRAILING_SHARED",
                   "unexpected trailing bytes in BCF shared section", NONE)
        else ()

      val sampleAcc = Array.array (nSample, [] : (string * BioVcf.field_value) list)
      val formatKeysRev = ref ([] : string list)

      fun readOneFmt (cur : ByteReader.t) : ByteReader.t =
        let
          val (keyIdx, cur1) = readScalarIntChecked (cur, "FORMAT.key")
          val (keyName, ftOpt) =
            case IntMap.find (#formatByIdx dicts, keyIdx) of
              SOME m => (#id m, SOME (#fieldType m))
            | NONE =>
                case #mode cfg of
                  BioError.Lenient => ("FMT_" ^ Int.toString keyIdx, NONE)
                | BioError.Strict =>
                    failBio (BioError.Format, "UNKNOWN_BCF_FORMAT_IDX",
                             "unknown BCF FORMAT IDX " ^ Int.toString keyIdx, NONE)
          val () = formatKeysRev := keyName :: !formatKeysRev
          val (typ, cnt, cur2) = readTypedHeader (cur1, "FORMAT." ^ keyName)
          val () =
            if typ = BcfVoid andalso cnt <> 0 then
              failBio (BioError.Format, "INVALID_BCF_VOID_LEN",
                       "BCF Void FORMAT field '" ^ keyName ^ "' must have length 0", NONE)
            else if keyName = "GT" andalso typ <> BcfVoid andalso typ <> BcfInt8
                    andalso typ <> BcfInt16 andalso typ <> BcfInt32 then
              failBio (BioError.Format, "INVALID_BCF_GT_TYPE",
                       "BCF FORMAT GT must have integer type", NONE)
            else ()
          val totalElems =
            IntInf.toInt (IntInf.* (IntInf.fromInt nSample, IntInf.fromInt cnt))
            handle Overflow =>
              failBio (BioError.LimitExceeded, "BCF_FORMAT_OVERFLOW",
                       "FORMAT array element count overflows Int.int", NONE)
          val () = checkSpanBytes (cur2, typ, totalElems, "FORMAT." ^ keyName)
          fun loopSamples (sIdx : int, c : ByteReader.t) : ByteReader.t =
            if sIdx >= nSample then c
            else if keyName = "GT" then
              if typ = BcfVoid then loopSamples (sIdx + 1, c)
              else
                let
                  val (gt, c') = decodeGtForSample (c, typ, cnt)
                in
                  (if null gt then ()
                   else Array.update (sampleAcc, sIdx, (keyName, BioVcf.ValGenotype gt) :: Array.sub (sampleAcc, sIdx)));
                  loopSamples (sIdx + 1, c')
                end
            else
              case typ of
                BcfVoid => loopSamples (sIdx + 1, c)
              | BcfInt8 =>
                  let val (xs, c') = readIntVectorList (c, BcfInt8, cnt, keyName) in
                    if null xs then ()
                    else Array.update (sampleAcc, sIdx, (keyName, BioVcf.ValInts xs) :: Array.sub (sampleAcc, sIdx));
                    loopSamples (sIdx + 1, c')
                  end
              | BcfInt16 =>
                  let val (xs, c') = readIntVectorList (c, BcfInt16, cnt, keyName) in
                    if null xs then ()
                    else Array.update (sampleAcc, sIdx, (keyName, BioVcf.ValInts xs) :: Array.sub (sampleAcc, sIdx));
                    loopSamples (sIdx + 1, c')
                  end
              | BcfInt32 =>
                  let val (xs, c') = readIntVectorList (c, BcfInt32, cnt, keyName) in
                    if null xs then ()
                    else Array.update (sampleAcc, sIdx, (keyName, BioVcf.ValInts xs) :: Array.sub (sampleAcc, sIdx));
                    loopSamples (sIdx + 1, c')
                  end
              | BcfFloat32 =>
                  let val (xs, c') = readFloatVectorList (c, cnt, keyName) in
                    if null xs then ()
                    else Array.update (sampleAcc, sIdx, (keyName, BioVcf.ValFloats xs) :: Array.sub (sampleAcc, sIdx));
                    loopSamples (sIdx + 1, c')
                  end
              | BcfChar =>
                  let
                    val (bv, c') = ByteReader.readBytes (c, cnt)
                    val s = stripTrailingNul (Byte.bytesToString bv)
                  in
                    (if s = "" orelse s = "\007" then ()
                     else
                       let val fv = decodeCharStrings (ftOpt, s, keyName) in
                         Array.update (sampleAcc, sIdx, (keyName, fv) :: Array.sub (sampleAcc, sIdx))
                       end);
                    loopSamples (sIdx + 1, c')
                  end
        in
          loopSamples (0, cur2)
        end

      fun readAllFmts (i : int, cur : ByteReader.t) : ByteReader.t =
        if i >= nFmt then cur
        else readAllFmts (i + 1, readOneFmt cur)

      val rEndIndiv = readAllFmts (0, ByteReader.fromVector indiv)
      val () =
        if #mode cfg = BioError.Strict andalso not (ByteReader.isEmpty rEndIndiv) then
          failBio (BioError.Format, "BCF_TRAILING_INDIV",
                   "unexpected trailing bytes in BCF indiv section", NONE)
        else ()
      val samplesVec = Vector.tabulate (nSample, fn i => List.rev (Array.sub (sampleAcc, i)))
    in
      {chrom = chrom,
       pos = pos,
       ids = ids,
       refAllele = refAllele,
       altAlleles = altAlleles,
       qual = qual,
       filters = filters,
       info = info,
       formatKeys = List.rev (!formatKeysRev),
       samples = samplesVec}
    end

  (* ---- Typed BCF Vector Primitives (Encoder) ---- *)

  val i32MinValidInf : IntInf.int =
    IntInf.+ (IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt)), IntInf.fromInt 8)
  val i32MaxValidInf : IntInf.int = IntInf.fromLarge (Int32.toLarge (valOf Int32.maxInt))

  fun pushI8 (buf : ByteBuf.t, v : int) : unit =
    ByteBuf.pushIntByte (buf, v)

  fun pushI16LE (buf : ByteBuf.t, v : int) : unit =
    ByteBuf.pushU16LE (buf, v)

  fun pushI32LE (buf : ByteBuf.t, v : int) : unit =
    let
      val vi = IntInf.fromInt v
    in
      if IntInf.< (vi, i32MinValidInf) orelse IntInf.> (vi, i32MaxValidInf) then
        failBio (BioError.Coordinate, "BCF_INT32_RANGE",
                 "BCF int32 value " ^ IntInf.toString vi ^ " outside valid [-2147483640, 2147483647]",
                 NONE)
      else
        ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromLarge vi))
    end

  fun pushTypedScalarInt (buf : ByteBuf.t, v : int) : unit =
    if v >= i8MinValid andalso v <= i8MaxValid then
      (ByteBuf.pushIntByte (buf, 17);
       pushI8 (buf, v))
    else if v >= i16MinValid andalso v <= i16MaxValid then
      (ByteBuf.pushIntByte (buf, 18);
       pushI16LE (buf, v))
    else
      (ByteBuf.pushIntByte (buf, 19);
       pushI32LE (buf, v))

  fun pushTypedHeader (buf : ByteBuf.t, typ : bcf_elem_type, count : int) : unit =
    let
      val code =
        case typ of
          BcfVoid => 0
        | BcfInt8 => 1
        | BcfInt16 => 2
        | BcfInt32 => 3
        | BcfFloat32 => 5
        | BcfChar => 7
    in
      if count < 15 then
        ByteBuf.pushIntByte (buf, count * 16 + code)
      else
        (ByteBuf.pushIntByte (buf, 15 * 16 + code);
         pushTypedScalarInt (buf, count))
    end

  fun pushTypedString (buf : ByteBuf.t, s : string) : unit =
    let
      val n = String.size s
    in
      pushTypedHeader (buf, BcfChar, n);
      if n > 0 then ByteBuf.pushString (buf, s) else ()
    end

  fun chooseIntWidth (vals : int list) : bcf_elem_type =
    let
      val all8 = List.all (fn v => v >= i8MinValid andalso v <= i8MaxValid) vals
    in
      if all8 then BcfInt8
      else
        let val all16 = List.all (fn v => v >= i16MinValid andalso v <= i16MaxValid) vals in
          if all16 then BcfInt16 else BcfInt32
        end
    end

  fun pushIntElem (buf : ByteBuf.t, typ : bcf_elem_type, v : int) : unit =
    case typ of
      BcfInt8 => pushI8 (buf, v)
    | BcfInt16 => pushI16LE (buf, v)
    | BcfInt32 => pushI32LE (buf, v)
    | _ => ()

  fun pushIntMissing (buf : ByteBuf.t, typ : bcf_elem_type) : unit =
    case typ of
      BcfInt8 => pushI8 (buf, i8Missing)
    | BcfInt16 => pushI16LE (buf, i16Missing)
    | BcfInt32 => ByteBuf.pushU32LE (buf, i32MissingW)
    | _ => ()

  fun pushIntEnd (buf : ByteBuf.t, typ : bcf_elem_type) : unit =
    case typ of
      BcfInt8 => pushI8 (buf, i8End)
    | BcfInt16 => pushI16LE (buf, i16End)
    | BcfInt32 => ByteBuf.pushU32LE (buf, i32EndW)
    | _ => ()

  fun pushTypedIntOptList (buf : ByteBuf.t, xs : int option list) : unit =
    let
      val count = List.length xs
    in
      if count = 0 then
        pushTypedHeader (buf, BcfVoid, 0)
      else
        let
          val concrete = List.mapPartial (fn x => x) xs
          val typ = chooseIntWidth concrete
        in
          pushTypedHeader (buf, typ, count);
          List.app (fn opt =>
            case opt of
              NONE => pushIntMissing (buf, typ)
            | SOME v => pushIntElem (buf, typ, v)) xs
        end
    end

  fun pushTypedFloatOptList (buf : ByteBuf.t, xs : real option list) : unit =
    let
      val count = List.length xs
    in
      if count = 0 then
        pushTypedHeader (buf, BcfVoid, 0)
      else
        (pushTypedHeader (buf, BcfFloat32, count);
         List.app (fn opt =>
           case opt of
             NONE => ByteBuf.pushU32LE (buf, f32MissingW)
           | SOME r => ByteBuf.pushF32LE (buf, r)) xs)
    end

  fun formatAltString (alt : BioVcf.alt_allele) : string =
    case alt of
      BioVcf.AltBases s => s
    | BioVcf.AltSymbolic s =>
        let val n = String.size s in
          if n >= 2 andalso String.sub (s, 0) = #"<" andalso String.sub (s, n - 1) = #">" then s
          else "<" ^ s ^ ">"
        end
    | BioVcf.AltBreakend s => s
    | BioVcf.AltSpanningDel => "*"
    | BioVcf.AltNonRef => "<NON_REF>"

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun formatRealAscii (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then
      if r < 0.0 then "-inf" else "inf"
    else tildeToMinus (Real.toString r)

  fun formatFieldAsString (fv : BioVcf.field_value) : string =
    case fv of
      BioVcf.ValFlag => ""
    | BioVcf.ValInts [] => "."
    | BioVcf.ValInts xs => String.concatWith "," (List.map (fn NONE => "." | SOME v => tildeToMinus (Int.toString v)) xs)
    | BioVcf.ValFloats [] => "."
    | BioVcf.ValFloats xs => String.concatWith "," (List.map (fn NONE => "." | SOME r => formatRealAscii r) xs)
    | BioVcf.ValChars [] => "."
    | BioVcf.ValChars xs => String.concatWith "," (List.map (fn NONE => "." | SOME c => String.str c) xs)
    | BioVcf.ValStrings [] => "."
    | BioVcf.ValStrings xs => String.concatWith "," (List.map (fn NONE => "." | SOME s => s) xs)
    | BioVcf.ValGenotype gt => BioVcf.formatGenotype gt

  fun findAssoc ([], _ : string) = NONE
    | findAssoc ((k, v) :: rest, target) =
        if k = target then SOME v else findAssoc (rest, target)

  fun encodeBcfRecord (hdr : BioVcf.header, dicts : header_dicts, item : BioVcf.record)
      : Word8Vector.vector * Word8Vector.vector =
    let
      val rid =
        case StringMap.find (#contigToRid dicts, #chrom item) of
          SOME i => i
        | NONE =>
            failBio (BioError.Format, "UNKNOWN_BCF_CONTIG",
                     "contig '" ^ #chrom item ^ "' not declared in BCF header", NONE)
      val pos0 = BioCoord.posToZero (#pos item)
      val posInt =
        Int64.toInt pos0
        handle Overflow =>
          failBio (BioError.Coordinate, "BCF_POS_OVERFLOW",
                   "position overflows 32-bit BCF pos", NONE)
      val regSpan = BioCoord.regionSpan (BioVcf.recordRegion item)
      val rlen64 = BioCoord.spanLength regSpan
      val rlen32 =
        Int32.fromLarge (Int64.toLarge rlen64)
        handle Overflow =>
          failBio (BioError.Coordinate, "BCF_RLEN_OVERFLOW",
                   "variant span length overflows 32-bit BCF rlen", NONE)
      val nInfo = List.length (#info item)
      val nAllele = 1 + List.length (#altAlleles item)
      val nSamples = Vector.length (#samples hdr)
      val () =
        if Vector.length (#samples item) <> nSamples then
          failBio (BioError.Format, "SAMPLE_COUNT_MISMATCH",
                   "record samples count <> header samples count", NONE)
        else if nInfo > 65535 then
          failBio (BioError.Format, "BCF_TOO_MANY_INFO",
                   "BCF record INFO count exceeds uint16 limit (65535)", NONE)
        else if nAllele > 65535 then
          failBio (BioError.Format, "BCF_TOO_MANY_ALLELES",
                   "BCF record allele count exceeds uint16 limit (65535)", NONE)
        else if nSamples > 16777215 then
          failBio (BioError.Format, "BCF_TOO_MANY_SAMPLES",
                   "BCF record sample count exceeds 24-bit limit (16777215)", NONE)
        else ()
      val fks = #formatKeys item
      val nFmt = if nSamples = 0 then 0 else List.length fks
      val () =
        if nFmt > 255 then
          failBio (BioError.Format, "BCF_TOO_MANY_FORMAT",
                   "BCF record FORMAT count exceeds uint8 limit (255)", NONE)
        else ()

      val sharedBuf = ByteBuf.new 128
      val () = pushI32LE (sharedBuf, rid)
      val () = pushI32LE (sharedBuf, posInt)
      val () = ByteBuf.pushU32LE (sharedBuf, Binary.int32ToWord32 rlen32)
      val () =
        case #qual item of
          NONE => ByteBuf.pushU32LE (sharedBuf, f32MissingW)
        | SOME q => ByteBuf.pushF32LE (sharedBuf, q)
      val () = ByteBuf.pushU16LE (sharedBuf, nInfo)
      val () = ByteBuf.pushU16LE (sharedBuf, nAllele)
      val nFmtSampleW =
        Word32.orb (Word32.<< (Word32.fromInt nFmt, 0w24),
                    Word32.andb (Word32.fromInt nSamples, 0wx00FFFFFF : Word32.word))
      val () = ByteBuf.pushU32LE (sharedBuf, nFmtSampleW)

      val idStr = case #ids item of [] => "" | xs => String.concatWith ";" xs
      val () = pushTypedString (sharedBuf, idStr)
      val () = pushTypedString (sharedBuf, #refAllele item)
      val () = List.app (fn a => pushTypedString (sharedBuf, formatAltString a)) (#altAlleles item)

      val filterIdxs =
        List.map (fn fname =>
          case StringMap.find (#nameToIdx dicts, fname) of
            SOME idx => SOME idx
          | NONE =>
              failBio (BioError.Format, "UNKNOWN_BCF_FILTER",
                       "FILTER '" ^ fname ^ "' not declared in BCF header", NONE)) (#filters item)
      val () = pushTypedIntOptList (sharedBuf, filterIdxs)

      val () = List.app (fn (k, fv) =>
        let
          val keyIdx =
            case StringMap.find (#nameToIdx dicts, k) of
              SOME idx => idx
            | NONE =>
                failBio (BioError.Format, "UNKNOWN_BCF_INFO",
                         "INFO '" ^ k ^ "' not declared in BCF header", NONE)
        in
          pushTypedScalarInt (sharedBuf, keyIdx);
          case fv of
            BioVcf.ValFlag => pushTypedHeader (sharedBuf, BcfVoid, 0)
          | BioVcf.ValInts xs => pushTypedIntOptList (sharedBuf, xs)
          | BioVcf.ValFloats xs => pushTypedFloatOptList (sharedBuf, xs)
          | BioVcf.ValChars xs => pushTypedString (sharedBuf, formatFieldAsString (BioVcf.ValChars xs))
          | BioVcf.ValStrings xs => pushTypedString (sharedBuf, formatFieldAsString (BioVcf.ValStrings xs))
          | BioVcf.ValGenotype gt => pushTypedString (sharedBuf, BioVcf.formatGenotype gt)
        end) (#info item)

      val indivHint =
        if nFmt = 0 orelse nSamples = 0 then 0
        else
          let
            val prod = IntInf.* (IntInf.fromInt nSamples, IntInf.fromInt (nFmt * 4))
          in
            IntInf.toInt (IntInf.min (prod, IntInf.fromInt 65536))
          end
      val indivBuf = ByteBuf.new indivHint
      fun encodeGtAllele ({allele, phased} : BioVcf.gt_allele) : int =
        let
          val base = case allele of NONE => 0 | SOME k => (k + 1) * 2
        in
          if phased then base + 1 else base
        end

      fun encodeOneFmt (fk : string) : unit =
        let
          val keyIdx =
            case StringMap.find (#nameToIdx dicts, fk) of
              SOME idx => idx
            | NONE =>
                failBio (BioError.Format, "UNKNOWN_BCF_FORMAT",
                         "FORMAT '" ^ fk ^ "' not declared in BCF header", NONE)
          val () = pushTypedScalarInt (indivBuf, keyIdx)
          val perSampleOpt =
            Vector.tabulate (nSamples, fn i =>
              findAssoc (Vector.sub (#samples item, i), fk))
        in
          if fk = "GT" then
            let
              val gts = Vector.map (fn opt =>
                case opt of
                  SOME (BioVcf.ValGenotype gt) => SOME (List.map encodeGtAllele gt)
                | NONE => NONE
                | SOME _ =>
                    failBio (BioError.Format, "INVALID_BCF_GT_VALUE",
                             "FORMAT GT must carry ValGenotype", NONE)) perSampleOpt
              val maxP = Vector.foldl (fn (opt, mx) =>
                case opt of NONE => mx | SOME xs => Int.max (mx, List.length xs)) 1 gts
              val allCodes = Vector.foldl (fn (opt, acc) =>
                case opt of NONE => acc | SOME xs => xs @ acc) [] gts
              val typ = chooseIntWidth allCodes
              val () = pushTypedHeader (indivBuf, typ, maxP)
              fun emitSample i =
                if i >= nSamples then ()
                else
                  (case Vector.sub (gts, i) of
                     NONE =>
                       let
                         fun pad j = if j >= maxP then () else (pushIntEnd (indivBuf, typ); pad (j + 1))
                       in
                         pushIntMissing (indivBuf, typ);
                         pad 1
                       end
                   | SOME xs =>
                       let
                         val len = List.length xs
                         fun pad j = if j >= maxP then () else (pushIntEnd (indivBuf, typ); pad (j + 1))
                       in
                         List.app (fn v => pushIntElem (indivBuf, typ, v)) xs;
                         pad len
                       end;
                   emitSample (i + 1))
            in
              emitSample 0
            end
          else
            let
              fun inferKind i =
                if i >= nSamples then
                  case StringMap.find (#formatTypes dicts, fk) of
                    SOME BioVcf.TypeInteger => SOME (BioVcf.ValInts [])
                  | SOME BioVcf.TypeFloat => SOME (BioVcf.ValFloats [])
                  | _ => NONE
                else
                  case Vector.sub (perSampleOpt, i) of
                    SOME v => SOME v
                  | NONE => inferKind (i + 1)
            in
              case inferKind 0 of
                SOME (BioVcf.ValInts _) =>
                  let
                    val vecs = Vector.map (fn opt =>
                      case opt of
                        NONE => NONE
                      | SOME (BioVcf.ValInts xs) => SOME xs
                      | SOME _ =>
                          failBio (BioError.Format, "FORMAT_TYPE_MISMATCH",
                                   "FORMAT '" ^ fk ^ "' has inconsistent value types", NONE)) perSampleOpt
                    val maxLen = Vector.foldl (fn (opt, mx) =>
                      case opt of NONE => mx | SOME xs => Int.max (mx, List.length xs)) 1 vecs
                    val allInts = Vector.foldl (fn (opt, acc) =>
                      case opt of
                        NONE => acc
                      | SOME xs => List.mapPartial (fn x => x) xs @ acc) [] vecs
                    val typ = chooseIntWidth allInts
                    val () = pushTypedHeader (indivBuf, typ, maxLen)
                    fun emitSample i =
                      if i >= nSamples then ()
                      else
                        (case Vector.sub (vecs, i) of
                           NONE =>
                             let
                               fun pad j = if j >= maxLen then () else (pushIntEnd (indivBuf, typ); pad (j + 1))
                             in
                               pushIntMissing (indivBuf, typ);
                               pad 1
                             end
                         | SOME xs =>
                             let
                               val len = List.length xs
                               fun pad j = if j >= maxLen then () else (pushIntEnd (indivBuf, typ); pad (j + 1))
                             in
                               List.app (fn opt =>
                                 case opt of
                                   NONE => pushIntMissing (indivBuf, typ)
                                 | SOME v => pushIntElem (indivBuf, typ, v)) xs;
                               pad len
                             end;
                         emitSample (i + 1))
                  in
                    emitSample 0
                  end
              | SOME (BioVcf.ValFloats _) =>
                  let
                    val vecs = Vector.map (fn opt =>
                      case opt of
                        NONE => NONE
                      | SOME (BioVcf.ValFloats xs) => SOME xs
                      | SOME _ =>
                          failBio (BioError.Format, "FORMAT_TYPE_MISMATCH",
                                   "FORMAT '" ^ fk ^ "' has inconsistent value types", NONE)) perSampleOpt
                    val maxLen = Vector.foldl (fn (opt, mx) =>
                      case opt of NONE => mx | SOME xs => Int.max (mx, List.length xs)) 1 vecs
                    val () = pushTypedHeader (indivBuf, BcfFloat32, maxLen)
                    fun emitSample i =
                      if i >= nSamples then ()
                      else
                        (case Vector.sub (vecs, i) of
                           NONE =>
                             let
                               fun pad j = if j >= maxLen then () else (ByteBuf.pushU32LE (indivBuf, f32EndW); pad (j + 1))
                             in
                               ByteBuf.pushU32LE (indivBuf, f32MissingW);
                               pad 1
                             end
                         | SOME xs =>
                             let
                               val len = List.length xs
                               fun pad j = if j >= maxLen then () else (ByteBuf.pushU32LE (indivBuf, f32EndW); pad (j + 1))
                             in
                               List.app (fn opt =>
                                 case opt of
                                   NONE => ByteBuf.pushU32LE (indivBuf, f32MissingW)
                                 | SOME r => ByteBuf.pushF32LE (indivBuf, r)) xs;
                               pad len
                             end;
                         emitSample (i + 1))
                  in
                    emitSample 0
                  end
              | _ =>
                  let
                    val strs = Vector.map (fn opt =>
                      case opt of
                        NONE => "."
                      | SOME fv => formatFieldAsString fv) perSampleOpt
                    val maxLen = Vector.foldl (fn (s, mx) => Int.max (mx, String.size s)) 1 strs
                    val () = pushTypedHeader (indivBuf, BcfChar, maxLen)
                    fun emitSample i =
                      if i >= nSamples then ()
                      else
                        let
                          val s = Vector.sub (strs, i)
                          val slen = String.size s
                        in
                          if slen > 0 then ByteBuf.pushString (indivBuf, s) else ();
                          if slen < maxLen then ByteBuf.pushZeros (indivBuf, maxLen - slen) else ();
                          emitSample (i + 1)
                        end
                  in
                    emitSample 0
                  end
            end
        end

      val () = if nFmt > 0 then List.app encodeOneFmt fks else ()
    in
      (ByteBuf.toVector sharedBuf, ByteBuf.toVector indivBuf)
    end

  (* ---- Streaming CSI Index Builder ---- *)

  fun newCsiBuilder (minShift : int, depth : int, maxBins : int option, nContigs : int) : csi_builder =
    let
      val _ = BioIndex.reg2bin {minShift = minShift, depth = depth}
                (BioCoord.fromZeroHalfOpen {start = Int64.fromInt 0, stop = Int64.fromInt 1})
      val () =
        case maxBins of
          SOME m =>
            if nContigs > m + 1024 andalso nContigs > 65536 then
              failBio (BioError.LimitExceeded, "CSI_CONTIG_LIMIT",
                       "BCF contig index table exceeds limit for .csi", NONE)
            else ()
        | NONE => ()
      val refs = Vector.tabulate (nContigs, fn _ =>
        {bins = ref IntMap.empty,
         tileMin = ref IntMap.empty,
         longSpans = ref [],
         firstVoff = ref NONE,
         lastVoff = ref (BioBgzf.voffsetFromWord64 0w0),
         mappedCount = ref 0w0})
    in
      {minShift = minShift,
       depth = depth,
       maxBins = maxBins,
       totalBins = ref 0,
       prevRefId = ref ~1,
       prevPos = ref (Int64.fromInt ~1),
       refs = refs}
    end

  fun csiAddRecord (cb : csi_builder, refId : int, span : BioCoord.span,
                    recStart : BioBgzf.voffset, recStop : BioBgzf.voffset) : unit =
    let
      val nContigs = Vector.length (#refs cb)
      val () =
        if refId < 0 orelse refId >= nContigs then
          failBio (BioError.Index, "INVALID_CSI_REFID",
                   "BCF contig index " ^ Int.toString refId ^ " out of bounds for .csi", NONE)
        else ()
      val {start, stop} = BioCoord.toZeroHalfOpen span
      val () =
        if refId < !(#prevRefId cb) then
          failBio (BioError.Index, "UNSORTED_BCF",
                   "BCF contigs are not sorted in header order for .csi index", NONE)
        else if refId = !(#prevRefId cb) andalso Int64.< (start, !(#prevPos cb)) then
          failBio (BioError.Index, "UNSORTED_BCF",
                   "BCF records are not coordinate-sorted for .csi index", NONE)
        else ()
      val () = (#prevRefId cb := refId; #prevPos cb := start)

      val rAcc = Vector.sub (#refs cb, refId)
      val tileSizeInf = IntInf.<< (IntInf.fromInt 1, Word.fromInt (#minShift cb))
      val effEnd =
        if Int64.> (stop, start) then stop
        else Int64.+ (start, Int64.fromInt 1)
      val wStartInf = IntInf.div (Int64.toLarge start, tileSizeInf)
      val wEndInf = IntInf.div (Int64.toLarge (Int64.- (effEnd, Int64.fromInt 1)), tileSizeInf)
      val () =
        if IntInf.<= (IntInf.- (wEndInf, wStartInf), IntInf.fromInt 4096)
           andalso IntInf.<= (wEndInf, hostMaxIntInf) then
          let
            val ws = IntInf.toInt wStartInf
            val we = IntInf.toInt wEndInf
            fun markTile w =
              if w > we then ()
              else
                (case IntMap.find (!(#tileMin rAcc), w) of
                   SOME prev =>
                     if BioBgzf.compareVoffset (recStart, prev) = LESS then
                       #tileMin rAcc := IntMap.insert (!(#tileMin rAcc), w, recStart)
                     else ()
                 | NONE =>
                     #tileMin rAcc := IntMap.insert (!(#tileMin rAcc), w, recStart);
                 markTile (w + 1))
          in
            markTile ws
          end
        else
          #longSpans rAcc := (wStartInf, wEndInf, recStart) :: !(#longSpans rAcc)

      val () =
        case !(#firstVoff rAcc) of
          NONE => #firstVoff rAcc := SOME recStart
        | SOME _ => ()
      val () = #lastVoff rAcc := recStop
      val () = #mappedCount rAcc := Word64.+ (!(#mappedCount rAcc), 0w1)

      val binIdW = BioIndex.reg2bin {minShift = #minShift cb, depth = #depth cb} span
      val binKey = Word32.toInt binIdW
    in
      case IntMap.find (!(#bins rAcc), binKey) of
        SOME ba =>
          (case !(#chunks ba) of
             [] => #chunks ba := [{start = recStart, stop = recStop}]
           | prev :: rest =>
               if BioBgzf.compareVoffset (#stop prev, recStart) = EQUAL
                  orelse BioBgzf.voffsetCoffset (#stop prev) = BioBgzf.voffsetCoffset recStart then
                 #chunks ba := {start = #start prev, stop = recStop} :: rest
               else
                 #chunks ba := {start = recStart, stop = recStop} :: prev :: rest)
      | NONE =>
          (case #maxBins cb of
             SOME m =>
               if !(#totalBins cb) >= m then
                 failBio (BioError.LimitExceeded, "CSI_BIN_LIMIT",
                          "CSI bin count exceeds maxIndexBins (" ^ Int.toString m ^ ")", NONE)
               else ()
           | NONE => ();
           #totalBins cb := !(#totalBins cb) + 1;
           #bins rAcc := IntMap.insert (!(#bins rAcc), binKey,
             {minVoff = recStart,
              chunks = ref [{start = recStart, stop = recStop}]}))
    end

  fun csiBinFirstTile (depth : int, binIdW : Word32.word) : IntInf.int =
    let
      val b64 = Word64.fromLargeInt (Word32.toLargeInt binIdW)
      fun findLevel (l : int, offset : Word64.word) : int * Word64.word =
        if l >= depth then (depth, Word64.- (b64, offset))
        else
          let val nextOff = Word64.+ (offset, Word64.<< (0w1, Word.fromInt (3 * l))) in
            if Word64.< (b64, nextOff) then (l, Word64.- (b64, offset))
            else findLevel (l + 1, nextOff)
          end
      val (lvl, idxInLevel) = findLevel (0, 0w0)
      val tile64 = Word64.<< (idxInLevel, Word.fromInt (3 * (depth - lvl)))
    in
      Word64.toLargeInt tile64
    end

  fun csiFinish (cb : csi_builder) : BioIndex.csi =
    let
      val depth = #depth cb
      val refs = Vector.map (fn (rAcc : ref_csi_acc) =>
        let
          val tm = !(#tileMin rAcc)
          val longs = !(#longSpans rAcc)
          fun computeLoff (binIdW : Word32.word, fallback : BioBgzf.voffset) : BioBgzf.voffset =
            let
              val firstTile = csiBinFirstTile (depth, binIdW)
              val best1 =
                if IntInf.<= (firstTile, hostMaxIntInf) then
                  case IntMap.find (tm, IntInf.toInt firstTile) of
                    SOME v =>
                      if BioBgzf.compareVoffset (v, fallback) = LESS then v else fallback
                  | NONE => fallback
                else fallback
            in
              List.foldl (fn ((ws, we, v), best) =>
                if IntInf.<= (ws, firstTile) andalso IntInf.<= (firstTile, we)
                   andalso BioBgzf.compareVoffset (v, best) = LESS then v
                else best) best1 longs
            end
          val binList = IntMap.foldli (fn (k, ba : bin_acc, acc) =>
            let val bid = Word32.fromInt k in
              {binId = bid,
               loffset = SOME (computeLoff (bid, #minVoff ba)),
               chunks = Vector.fromList (List.rev (!(#chunks ba)))} :: acc
            end) [] (!(#bins rAcc))
          val sortedBins = Vector.fromList (List.rev binList)
          val meta =
            case !(#firstVoff rAcc) of
              NONE => NONE
            | SOME fst =>
                SOME {unmappedBegin = fst,
                      unmappedEnd = !(#lastVoff rAcc),
                      mappedCount = !(#mappedCount rAcc),
                      unmappedCount = 0w0}
        in
          {bins = sortedBins,
           linearOffsets = Vector.fromList [],
           meta = meta}
        end) (#refs cb)
    in
      {minShift = #minShift cb,
       depth = #depth cb,
       aux = Word8Vector.fromList [],
       refs = refs,
       noCoordUnmapped = SOME 0w0}
    end

  (* ---- Streaming & Indexed BCF Reading ---- *)

  fun stripTrailingNuls (bv : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length bv
      fun findEnd i =
        if i <= 0 then 0
        else if Word8Vector.sub (bv, i - 1) = 0w0 then findEnd (i - 1)
        else i
      val len = findEnd n
    in
      Byte.unpackStringVec (Word8VectorSlice.slice (bv, 0, SOME len))
    end

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val bgzf = BioBgzf.openReader (#limits cfg) src
      fun init () =
        let
          val magic = BioBgzf.readExact (bgzf, 5)
          val () =
            if magic <> Byte.stringToBytes "BCF\002\002"
               andalso magic <> Byte.stringToBytes "BCF\002\001" then
              failBio (BioError.Format, "BAD_BCF_MAGIC",
                       "invalid BCF magic header (expected BCF\\2\\2 or BCF\\2\\1)", NONE)
            else ()
          val lTextVec = BioBgzf.readExact (bgzf, 4)
          val lTextW = Binary.getU32LE (lTextVec, 0)
          val lTextInf = Word32.toLargeInt lTextW
          val () =
            case #maxHeaderBytes (#limits cfg) of
              NONE => ()
            | SOME cap =>
                if IntInf.> (lTextInf, cap) then
                  failBio (BioError.LimitExceeded, "BCF_HEADER_LIMIT",
                           "BCF header l_text (" ^ IntInf.toString lTextInf ^
                           ") exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")", NONE)
                else ()
          val () =
            if IntInf.> (lTextInf, hostMaxIntInf) then
              failBio (BioError.LimitExceeded, "BCF_HEADER_HOST_LIMIT",
                       "BCF header l_text exceeds host vector capacity", NONE)
            else ()
          val lText = IntInf.toInt lTextInf
          val hdrBytes = BioBgzf.readExact (bgzf, lText)
          val hdrText = stripTrailingNuls hdrBytes
          val hdr = BioVcf.parseHeader {mode = #mode cfg, limits = #limits cfg} hdrText
          val dicts = buildHeaderDicts hdr
        in
          {cfg = cfg,
           bgzf = bgzf,
           hdr = hdr,
           dicts = dicts,
           closed = ref false}
        end
    in
      init ()
      handle exn => (BioBgzf.closeReader bgzf handle _ => (); wrapExn exn)
    end

  fun headerOf (r : reader) : BioVcf.header = #hdr r

  fun checkNotClosed (r : reader) : unit =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BCF reader is closed", NONE)
    else ()

  fun currentVoffset (r : reader) : BioBgzf.voffset =
    (checkNotClosed r; BioBgzf.currentVoffset (#bgzf r))
    handle exn => wrapExn exn

  fun nextRecord (r : reader) : BioVcf.record option =
    let
      val () = checkNotClosed r
      val bgzf = #bgzf r
      val lSharedVec = BioBgzf.readBytes (bgzf, 4)
      val nRead = Word8Vector.length lSharedVec
    in
      if nRead = 0 then NONE
      else if nRead < 4 then
        failBio (BioError.Format, "TRUNCATED_BCF_RECORD",
                 "truncated BCF record l_shared prefix", NONE)
      else
        let
          val lIndivVec = BioBgzf.readExact (bgzf, 4)
          val lSharedW = Binary.getU32LE (lSharedVec, 0)
          val lIndivW = Binary.getU32LE (lIndivVec, 0)
          val lSharedInf = Word32.toLargeInt lSharedW
          val lIndivInf = Word32.toLargeInt lIndivW
          val totalInf = IntInf.+ (lSharedInf, lIndivInf)
          val () =
            case #maxRecordBytes (#limits (#cfg r)) of
              NONE => ()
            | SOME cap =>
                if IntInf.> (totalInf, cap) then
                  failBio (BioError.LimitExceeded, "BCF_RECORD_LIMIT",
                           "BCF record size l_shared + l_indiv (" ^ IntInf.toString totalInf ^
                           ") exceeds maxRecordBytes (" ^ IntInf.toString cap ^ ")", NONE)
                else ()
          val () =
            if IntInf.> (lSharedInf, hostMaxIntInf) orelse IntInf.> (lIndivInf, hostMaxIntInf) then
              failBio (BioError.LimitExceeded, "BCF_RECORD_HOST_LIMIT",
                       "BCF record section exceeds host vector capacity", NONE)
            else ()
          val () =
            if IntInf.< (lSharedInf, IntInf.fromInt 24) then
              failBio (BioError.Format, "INVALID_BCF_LSHARED",
                       "BCF l_shared (" ^ IntInf.toString lSharedInf ^ ") < 24", NONE)
            else ()
          val lShared = IntInf.toInt lSharedInf
          val lIndiv = IntInf.toInt lIndivInf
          val shared = BioBgzf.readExact (bgzf, lShared)
          val indiv = if lIndiv = 0 then Word8Vector.fromList [] else BioBgzf.readExact (bgzf, lIndiv)
        in
          SOME (decodeBcfRecord (#cfg r, #hdr r, #dicts r, shared, indiv))
        end
    end
    handle exn => wrapExn exn

  fun queryRegion (r : reader, csi : BioIndex.csi, reg : BioCoord.region) : BioVcf.record list =
    let
      val () = checkNotClosed r
      val chrom = BioCoord.regionChrom reg
      val span = BioCoord.regionSpan reg
    in
      case StringMap.find (#contigToRid (#dicts r), chrom) of
        NONE => []
      | SOME rid =>
          let
            val chunks = BioIndex.queryCsi (csi, rid, span)
            val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen span
            val acc = ref ([] : BioVcf.record list)
            val lastVoff = ref (NONE : BioBgzf.voffset option)
            fun readChunk ({start, stop} : BioIndex.chunk) : bool =
              let
                val () = BioBgzf.seekVoffset (#bgzf r, start)
                fun loop () : bool =
                  let
                    val cur = BioBgzf.currentVoffset (#bgzf r)
                  in
                    if BioBgzf.compareVoffset (cur, stop) <> LESS then true
                    else
                      case nextRecord r of
                        NONE => false
                      | SOME recItem =>
                          let
                            val alreadySeen =
                              case !lastVoff of
                                NONE => false
                              | SOME prev => BioBgzf.compareVoffset (cur, prev) <> GREATER
                            val () = if not alreadySeen then lastVoff := SOME cur else ()
                            val p0 = BioCoord.posToZero (#pos recItem)
                          in
                            if #chrom recItem = chrom
                               andalso (Int64.> (p0, qStop)
                                        orelse (Int64.< (qStart, qStop) andalso p0 = qStop)) then
                              false
                            else
                              (if not alreadySeen andalso #chrom recItem = chrom
                                  andalso BioCoord.regionOverlaps {strandAware = false} (BioVcf.recordRegion recItem, reg) then
                                 acc := recItem :: !acc
                               else ();
                               loop ())
                          end
                  end
              in
                loop ()
              end
            fun runChunks [] = ()
              | runChunks (c :: cs) = if readChunk c then runChunks cs else ()
          in
            runChunks chunks;
            List.rev (!acc)
          end
    end
    handle exn => wrapExn exn

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.closeReader (#bgzf r))
      handle exn => wrapExn exn

  (* ---- Streaming BCF Writing & Indexing ---- *)

  fun openWriter (cfg : write_config) (hdr : BioVcf.header, sink : ByteSink.sink) : writer =
    let
      val dicts = buildHeaderDicts hdr
      val hdrOut = annotateHeaderWithIdx (hdr, dicts)
      val hdrText = BioVcf.formatHeader hdrOut
      val lText = String.size hdrText + 1
      val csiOpt =
        case #buildCsi cfg of
          NONE => NONE
        | SOME {minShift, depth} =>
            SOME (newCsiBuilder (minShift, depth, NONE, Int.max (Vector.length (#contigs hdrOut), #maxContigRid dicts + 1)))
      val bgzf = BioBgzf.openWriter {level = #level cfg, buildGzi = false} sink
      val () =
        let
          val buf = ByteBuf.new 9
        in
          ByteBuf.pushString (buf, "BCF\002\002");
          ByteBuf.pushU32LE (buf, Word32.fromInt lText);
          BioBgzf.writeBytes (bgzf, ByteBuf.toVector buf);
          BioBgzf.writeString (bgzf, hdrText);
          BioBgzf.writeBytes (bgzf, Word8Vector.fromList [0w0])
        end
    in
      {cfg = cfg,
       bgzf = bgzf,
       hdr = hdrOut,
       dicts = dicts,
       csi = csiOpt,
       closed = ref false}
    end
    handle exn => wrapExn exn

  fun writeRecord (w : writer, item : BioVcf.record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "BCF writer is closed", NONE)
    else
      let
        val bgzf = #bgzf w
        val recStart = BioBgzf.writerVoffset bgzf
        val (shared, indiv) = encodeBcfRecord (#hdr w, #dicts w, item)
        val lShared = Word8Vector.length shared
        val lIndiv = Word8Vector.length indiv
        val hdrBuf = ByteBuf.new 8
        val () = ByteBuf.pushU32LE (hdrBuf, Word32.fromInt lShared)
        val () = ByteBuf.pushU32LE (hdrBuf, Word32.fromInt lIndiv)
        val () = BioBgzf.writeBytes (bgzf, ByteBuf.toVector hdrBuf)
        val () = BioBgzf.writeBytes (bgzf, shared)
        val () = if lIndiv > 0 then BioBgzf.writeBytes (bgzf, indiv) else ()
        val recStop = BioBgzf.writerVoffset bgzf
      in
        case #csi w of
          NONE => ()
        | SOME cb =>
            let
              val rid =
                case StringMap.find (#contigToRid (#dicts w), #chrom item) of
                  SOME i => i
                | NONE => 0
              val span = BioCoord.regionSpan (BioVcf.recordRegion item)
            in
              csiAddRecord (cb, rid, span, recStart, recStop)
            end
      end
      handle exn => wrapExn exn

  fun finishWriter (w : writer) : BioIndex.csi option =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "BCF writer is closed", NONE)
    else
      let
        val () = #closed w := true
        val _ = BioBgzf.finishWriter (#bgzf w)
      in
        case #csi w of
          NONE => NONE
        | SOME cb => SOME (csiFinish cb)
      end
      handle exn => wrapExn exn

  fun buildCsi (cfg : read_config) {minShift : int, depth : int} (src : ByteSource.source)
      : BioIndex.csi =
    let
      val () = BioLimits.validate (#limits cfg)
      val _ = BioIndex.reg2bin {minShift = minShift, depth = depth}
                (BioCoord.fromZeroHalfOpen {start = Int64.fromInt 0, stop = Int64.fromInt 1})
      val r = openReader cfg src
      fun run () =
        let
          val hdr = headerOf r
          val nCsiRefs = Int.max (Vector.length (#contigs hdr), #maxContigRid (#dicts r) + 1)
          val cb = newCsiBuilder (minShift, depth, #maxIndexBins (#limits cfg), nCsiRefs)
          val contigMap = #contigToRid (#dicts r)
          fun loop () =
            let
              val recStart = currentVoffset r
            in
              case nextRecord r of
                NONE => ()
              | SOME item =>
                  let
                    val recStop = currentVoffset r
                    val rid =
                      case StringMap.find (contigMap, #chrom item) of
                        SOME i => i
                      | NONE =>
                          failBio (BioError.Index, "UNKNOWN_BCF_CONTIG",
                                   "contig '" ^ #chrom item ^ "' missing from BCF header", NONE)
                    val span = BioCoord.regionSpan (BioVcf.recordRegion item)
                  in
                    csiAddRecord (cb, rid, span, recStart, recStop);
                    loop ()
                  end
            end
        in
          loop ();
          csiFinish cb
        end
      val idx =
        run ()
        handle exn => (closeReader r handle _ => (); raise exn)
      val () = closeReader r
    in
      idx
    end
    handle exn => wrapExn exn
end
