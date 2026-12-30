(* Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi`
   random-access query engine, on-the-fly index builder, and `flagstat` /
   `idxstats` QC summaries over `BioBgzf` and `BioSam`. *)

(* Implements: BIO_BAM *)
structure BioBam :> BIO_BAM =
struct
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  datatype write_index =
      WriteIndexNone
    | WriteIndexBai
    | WriteIndexCsi of {minShift : int, depth : int}

  type write_config = {
    level : Deflate.level,
    index : write_index
  }

  datatype built_index =
      BuiltNone
    | BuiltBai of BioIndex.bai
    | BuiltCsi of BioIndex.csi

  datatype index_handle =
      BaiIndex of BioIndex.bai
    | CsiIndex of BioIndex.csi

  type flagstat = {
    total : IntInf.int,
    primary : IntInf.int,
    secondary : IntInf.int,
    supplementary : IntInf.int,
    duplicates : IntInf.int,
    mapped : IntInf.int,
    paired : IntInf.int,
    read1 : IntInf.int,
    read2 : IntInf.int,
    properlyPaired : IntInf.int,
    withItselfAndMateMapped : IntInf.int,
    singletons : IntInf.int,
    mateDiffChr : IntInf.int,
    qcFailed : IntInf.int
  }

  type idxstats_row = {
    refName : string,
    refLength : Int64.int,
    mapped : Word64.word,
    unmapped : Word64.word
  }

  structure W32Map = OrdMapFn (
    struct
      type ord_key = Word32.word
      val compare = Word32.compare
    end
  )

  (* ---- Default Configs ---- *)

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val defaultWriteConfig : write_config = {
    level = Deflate.Default,
    index = WriteIndexNone
  }

  (* ---- Error & Limit Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, offOpt : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = offOpt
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
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "BAM buffer capacity exceeded", NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "BAM sink capacity exceeded", NONE)
    | ByteReader.Truncated {offset, wanted, remaining} =>
        failBio (BioError.Format, "TRUNCATED_BAM",
                 "truncated BAM data at offset " ^ Int.toString offset ^
                 " (wanted " ^ Int.toString wanted ^ ", remaining " ^ Int.toString remaining ^ ")",
                 SOME (IntInf.fromInt offset))
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds BAM read", NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing BAM", NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "BAM allocation exceeds vector/array limit", NONE)
    | _ => raise exn

  val hostMaxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val vecMaxLenInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen
  val arrMaxLenInf : IntInf.int = IntInf.fromInt Array.maxLen

  fun checkHeaderBudget (lim : BioLimits.limits, totalBytes : IntInf.int, what : string) : unit =
    case #maxHeaderBytes lim of
      NONE => ()
    | SOME cap =>
        if IntInf.> (totalBytes, cap) then
          failBio (BioError.LimitExceeded, "BAM_HEADER_LIMIT",
                   what ^ " (" ^ IntInf.toString totalBytes ^
                   ") exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")",
                   NONE)
        else ()

  fun checkHostLen (n : IntInf.int, what : string) : int =
    if IntInf.< (n, IntInf.fromInt 0) then
      failBio (BioError.Format, "NEGATIVE_BAM_LEN", what ^ " must be non-negative", NONE)
    else if IntInf.> (n, hostMaxIntInf) orelse IntInf.> (n, vecMaxLenInf) then
      failBio (BioError.LimitExceeded, "BAM_HOST_LIMIT",
               what ^ " (" ^ IntInf.toString n ^ ") exceeds host vector capacity", NONE)
    else
      IntInf.toInt n

  fun stripTrailingNul (v : Word8Vector.vector, strict : bool, what : string) : string =
    let
      val n = Word8Vector.length v
    in
      if n = 0 then ""
      else
        let
          val () =
            if strict andalso Word8Vector.sub (v, n - 1) <> 0w0 then
              failBio (BioError.Format, "UNTERMINATED_BAM_STRING",
                       what ^ " missing trailing NUL byte", NONE)
            else ()
          fun findEnd i =
            if i <= 0 then 0
            else if Word8Vector.sub (v, i - 1) = 0w0 then findEnd (i - 1)
            else i
          val len = findEnd n
        in
          Byte.unpackStringVec (Word8VectorSlice.slice (v, 0, SOME len))
        end
    end

  fun stripTrailingNulLenient (v : Word8Vector.vector) : string =
    let
      fun findEnd i =
        if i <= 0 then 0
        else if Word8Vector.sub (v, i - 1) = 0w0 then findEnd (i - 1)
        else i
      val len = findEnd (Word8Vector.length v)
    in
      Byte.unpackStringVec (Word8VectorSlice.slice (v, 0, SOME len))
    end

  (* ---- BAM Reader ---- *)

  type reader = {
    cfg : read_config,
    hdr : BioSam.header,
    br : BioBgzf.reader,
    closed : bool ref
  }

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val lim = #limits cfg
      val strict = (#mode cfg = BioError.Strict)
      val br =
        BioBgzf.openReader lim src
        handle exn => wrapExn exn
      fun closeOnErr () = (BioBgzf.closeReader br handle _ => ())
    in
      (let
        val magic = BioBgzf.readExact (br, 4)
        val () =
          if magic <> Byte.stringToBytes "BAM\001" then
            failBio (BioError.Format, "BAD_BAM_MAGIC",
                     "invalid BAM magic header (expected BAM\\1)", SOME (IntInf.fromInt 0))
          else ()
        val lTextVec = BioBgzf.readExact (br, 4)
        val lTextW = Binary.getU32LE (lTextVec, 0)
        val lTextInf = Word32.toLargeInt lTextW
        val hdrBase = IntInf.fromInt 8
        val () = checkHeaderBudget (lim, IntInf.+ (hdrBase, lTextInf), "BAM header text")
        val lText = checkHostLen (lTextInf, "BAM header l_text")
        val textBytes =
          if lText = 0 then Word8Vector.fromList []
          else BioBgzf.readExact (br, lText)
        val textStr = stripTrailingNulLenient textBytes
        val samHdr =
          if textStr = "" then BioSam.emptyHeader
          else BioSam.parseHeader cfg textStr
        val nRefVec = BioBgzf.readExact (br, 4)
        val nRefI32 = Binary.getI32LE (nRefVec, 0)
        val nRefInf = IntInf.fromLarge (Int32.toLarge nRefI32)
        val () =
          if IntInf.< (nRefInf, IntInf.fromInt 0) then
            failBio (BioError.Format, "NEGATIVE_BAM_NREF",
                     "BAM n_ref must be non-negative, got " ^ IntInf.toString nRefInf, NONE)
          else ()
        val hdrAfterNref = IntInf.+ (IntInf.+ (hdrBase, lTextInf), IntInf.fromInt 4)
        val minRefsBytes = IntInf.* (nRefInf, IntInf.fromInt 8)
        val () = checkHeaderBudget (lim, IntInf.+ (hdrAfterNref, minRefsBytes), "BAM reference dictionary")
        val () =
          if IntInf.> (nRefInf, hostMaxIntInf) orelse IntInf.> (nRefInf, arrMaxLenInf) then
            failBio (BioError.LimitExceeded, "BAM_NREF_LIMIT",
                     "BAM n_ref (" ^ IntInf.toString nRefInf ^ ") exceeds array capacity", NONE)
          else ()
        val nRef = IntInf.toInt nRefInf
        val sqMap =
          let
            val sqs = #refSeqs samHdr
            val nSq = Vector.length sqs
            fun ins (i, m) =
              if i >= nSq then m
              else
                let val s = Vector.sub (sqs, i) in
                  ins (i + 1, StringMap.insertIfAbsent (m, #name s, s))
                end
          in
            ins (0, StringMap.empty)
          end
        val dummyRef : BioSam.ref_seq = {
          name = "",
          length = Int64.fromInt 0,
          md5 = NONE,
          uri = NONE,
          extra = []
        }
        val refsArr = Array.array (nRef, dummyRef)
        fun readRefs (i : int, bytesUsed : IntInf.int) : unit =
          if i >= nRef then ()
          else
            let
              val lnVec = BioBgzf.readExact (br, 4)
              val lNameW = Binary.getU32LE (lnVec, 0)
              val lNameInf = Word32.toLargeInt lNameW
              val () =
                if IntInf.< (lNameInf, IntInf.fromInt 1) then
                  failBio (BioError.Format, "INVALID_BAM_LNAME",
                           "BAM reference l_name must be >= 1", NONE)
                else ()
              val nextUsed = IntInf.+ (bytesUsed, IntInf.+ (IntInf.fromInt 8, lNameInf))
              val () = checkHeaderBudget (lim, nextUsed, "BAM reference dictionary")
              val lName = checkHostLen (lNameInf, "BAM reference l_name")
              val nameBytes = BioBgzf.readExact (br, lName)
              val refName = stripTrailingNul (nameBytes, strict, "BAM reference name")
              val () =
                if refName = "" then
                  failBio (BioError.Format, "EMPTY_BAM_REF_NAME",
                           "BAM reference name must not be empty", NONE)
                else ()
              val lRefVec = BioBgzf.readExact (br, 4)
              val lRefW = Binary.getU32LE (lRefVec, 0)
              val lRef64 = Int64.fromLarge (Word32.toLargeInt lRefW)
              val sqEntry : BioSam.ref_seq =
                case StringMap.find (sqMap, refName) of
                  SOME sq =>
                    {name = refName,
                     length = lRef64,
                     md5 = #md5 sq,
                     uri = #uri sq,
                     extra = #extra sq}
                | NONE =>
                    {name = refName,
                     length = lRef64,
                     md5 = NONE,
                     uri = NONE,
                     extra = []}
            in
              Array.update (refsArr, i, sqEntry);
              readRefs (i + 1, nextUsed)
            end
        val () = readRefs (0, hdrAfterNref)
        val mergedHdr : BioSam.header = {
          version = #version samHdr,
          sortOrder = #sortOrder samHdr,
          groupOrder = #groupOrder samHdr,
          refSeqs = Array.vector refsArr,
          readGroups = #readGroups samHdr,
          programs = #programs samHdr,
          comments = #comments samHdr
        }
      in
        {cfg = cfg, hdr = mergedHdr, br = br, closed = ref false}
      end)
      handle exn => (closeOnErr (); wrapExn exn)
    end

  fun headerOf (r : reader) : BioSam.header = #hdr r

  fun currentVoffset (r : reader) : BioBgzf.voffset =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BAM reader is closed", NONE)
    else
      BioBgzf.currentVoffset (#br r)
      handle exn => wrapExn exn

  fun decodeCigarWord (w : Word32.word, strict : bool) : BioSam.cigar_op =
    let
      val opCode = Word32.toInt (Word32.andb (w, 0wxf : Word32.word))
      val opLenW = Word32.>> (w, 0w4)
      val opLenInf = Word32.toLargeInt opLenW
      val () =
        if IntInf.> (opLenInf, hostMaxIntInf) then
          failBio (BioError.LimitExceeded, "BAM_CIGAR_LEN_LIMIT",
                   "BAM CIGAR op length exceeds host Int.int", NONE)
        else ()
      val opLen = IntInf.toInt opLenInf
      val () =
        if strict andalso opLen <= 0 then
          failBio (BioError.Format, "NON_POSITIVE_CIGAR_LEN",
                   "BAM CIGAR operation length must be positive, got " ^ Int.toString opLen,
                   NONE)
        else ()
    in
      case opCode of
        0 => BioSam.Match opLen
      | 1 => BioSam.Ins opLen
      | 2 => BioSam.Del opLen
      | 3 => BioSam.RefSkip opLen
      | 4 => BioSam.SoftClip opLen
      | 5 => BioSam.HardClip opLen
      | 6 => BioSam.Pad opLen
      | 7 => BioSam.SeqMatch opLen
      | 8 => BioSam.SeqDiff opLen
      | _ => failBio (BioError.Format, "INVALID_BAM_CIGAR_OP",
                      "invalid BAM CIGAR opcode " ^ Int.toString opCode, NONE)
    end

  fun findNulByte (v : Word8Vector.vector, pos : int, limit : int, what : string) : int =
    if pos >= limit then
      failBio (BioError.Format, "UNTERMINATED_BAM_AUX",
               "unterminated NUL-delimited " ^ what ^ " in BAM aux", NONE)
    else if Word8Vector.sub (v, pos) = 0w0 then pos
    else findNulByte (v, pos + 1, limit, what)

  fun checkAuxBytesAvailable (pos : int, need : IntInf.int, limit : int, what : string) : unit =
    let
      val rem = IntInf.fromInt (limit - pos)
    in
      if IntInf.> (need, rem) then
        failBio (BioError.Format, "TRUNCATED_BAM_AUX",
                 "truncated BAM auxiliary " ^ what, NONE)
      else ()
    end

  fun decodeAuxTags (v : Word8Vector.vector, startPos : int, limit : int,
                     lim : BioLimits.limits, strict : bool) : BioSam.aux_tag list =
    let
      val maxTags = #maxAuxTags lim
      fun loop (pos : int, cnt : int, seenTags : StringSet.set, acc : BioSam.aux_tag list) : BioSam.aux_tag list =
        if pos >= limit then List.rev acc
        else
          let
            val nextCnt = cnt + 1
            val () =
              case maxTags of
                NONE => ()
              | SOME cap =>
                  if nextCnt > cap then
                    failBio (BioError.LimitExceeded, "AUX_TAG_LIMIT_EXCEEDED",
                             "BAM auxiliary tag count exceeds maxAuxTags (" ^ Int.toString cap ^ ")",
                             NONE)
                  else ()
            val () = checkAuxBytesAvailable (pos, IntInf.fromInt 3, limit, "tag header")
            val tag = Byte.unpackStringVec (Word8VectorSlice.slice (v, pos, SOME 2))
            val () =
              if strict andalso StringSet.member (seenTags, tag) then
                failBio (BioError.Format, "DUPLICATE_BAM_AUX_TAG",
                         "duplicate BAM auxiliary tag '" ^ tag ^ "'", NONE)
              else ()
            val ty = Byte.byteToChar (Word8Vector.sub (v, pos + 2))
            val p = pos + 3
            val (value, nextPos) =
              case ty of
                #"A" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 1, limit, "A tag");
                   let
                     val ch = Byte.byteToChar (Word8Vector.sub (v, p))
                     val ord = Char.ord ch
                   in
                     if strict andalso (ord < 33 orelse ord > 126) then
                       failBio (BioError.Format, "INVALID_BAM_AUX_CHAR",
                                "BAM A: tag char out of printable ASCII range", NONE)
                     else (BioSam.AuxChar ch, p + 1)
                   end)
              | #"c" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 1, limit, "c tag");
                   (BioSam.AuxInt (Int64.fromInt (Binary.getI8 (v, p))), p + 1))
              | #"C" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 1, limit, "C tag");
                   (BioSam.AuxInt (Int64.fromInt (Binary.getU8 (v, p))), p + 1))
              | #"s" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 2, limit, "s tag");
                   (BioSam.AuxInt (Int64.fromInt (Binary.getI16LE (v, p))), p + 2))
              | #"S" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 2, limit, "S tag");
                   (BioSam.AuxInt (Int64.fromInt (Binary.getU16LE (v, p))), p + 2))
              | #"i" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 4, limit, "i tag");
                   (BioSam.AuxInt (Int64.fromLarge (Int32.toLarge (Binary.getI32LE (v, p)))), p + 4))
              | #"I" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 4, limit, "I tag");
                   (BioSam.AuxInt (Int64.fromLarge (Word32.toLargeInt (Binary.getU32LE (v, p)))), p + 4))
              | #"f" =>
                  (checkAuxBytesAvailable (p, IntInf.fromInt 4, limit, "f tag");
                   (BioSam.AuxFloat (BinaryFloat.getF32LE (v, p)), p + 4))
              | #"Z" =>
                  let
                    val nulPos = findNulByte (v, p, limit, "Z string")
                    val s = Byte.unpackStringVec (Word8VectorSlice.slice (v, p, SOME (nulPos - p)))
                  in
                    (BioSam.AuxString s, nulPos + 1)
                  end
              | #"H" =>
                  let
                    val nulPos = findNulByte (v, p, limit, "H hex string")
                    val s = Byte.unpackStringVec (Word8VectorSlice.slice (v, p, SOME (nulPos - p)))
                  in
                    case Hex.decode s of
                      SOME bv => (BioSam.AuxHex bv, nulPos + 1)
                    | NONE =>
                        failBio (BioError.Format, "INVALID_BAM_AUX_HEX",
                                 "invalid hex string in BAM " ^ tag ^ ":H tag", NONE)
                  end
              | #"B" =>
                  let
                    val () = checkAuxBytesAvailable (p, IntInf.fromInt 5, limit, "B array header")
                    val subTy = Byte.byteToChar (Word8Vector.sub (v, p))
                    val elemSize =
                      case subTy of
                        #"c" => 1 | #"C" => 1
                      | #"s" => 2 | #"S" => 2
                      | #"i" => 4 | #"I" => 4 | #"f" => 4
                      | _ => failBio (BioError.Format, "INVALID_BAM_ARRAY_TYPE",
                                      "unsupported BAM B: array subtype '" ^ Char.toString subTy ^ "'",
                                      NONE)
                    val cntW = Binary.getU32LE (v, p + 1)
                    val cntInf = Word32.toLargeInt cntW
                    val dataPos = p + 5
                    val dataBytesInf = IntInf.* (cntInf, IntInf.fromInt elemSize)
                    val () = checkAuxBytesAvailable (dataPos, dataBytesInf, limit, "B array payload")
                    val cnt = checkHostLen (cntInf, "BAM B: array count")
                    val arr =
                      case subTy of
                        #"c" =>
                          BioSam.ArrI8 (Vector.tabulate (cnt, fn k => Binary.getI8 (v, dataPos + k)))
                      | #"C" =>
                          BioSam.ArrU8 (Word8VectorSlice.vector (Word8VectorSlice.slice (v, dataPos, SOME cnt)))
                      | #"s" =>
                          BioSam.ArrI16 (Vector.tabulate (cnt, fn k => Binary.getI16LE (v, dataPos + 2 * k)))
                      | #"S" =>
                          BioSam.ArrU16 (Vector.tabulate (cnt, fn k => Binary.getU16LE (v, dataPos + 2 * k)))
                      | #"i" =>
                          BioSam.ArrI32 (Vector.tabulate (cnt, fn k => Binary.getI32LE (v, dataPos + 4 * k)))
                      | #"I" =>
                          BioSam.ArrU32 (Vector.tabulate (cnt, fn k => Binary.getU32LE (v, dataPos + 4 * k)))
                      | #"f" =>
                          BioSam.ArrF32 (Vector.tabulate (cnt, fn k => BinaryFloat.getF32LE (v, dataPos + 4 * k)))
                      | _ => raise Fail "unreachable"
                  in
                    (BioSam.AuxArray arr, dataPos + cnt * elemSize)
                  end
              | _ =>
                  failBio (BioError.Format, "INVALID_BAM_AUX_TYPE",
                           "unsupported BAM auxiliary tag type '" ^ Char.toString ty ^ "'", NONE)
          in
            loop (nextPos, nextCnt, StringSet.add (seenTags, tag), (tag, value) :: acc)
          end
    in
      loop (startPos, 0, StringSet.empty, [])
    end

  fun resolveLongCigar (cigar : BioSam.cigar_op list, lSeq : int, aux : BioSam.aux_tag list, strict : bool)
      : BioSam.cigar_op list * BioSam.aux_tag list =
    case cigar of
      [BioSam.SoftClip qlen, BioSam.RefSkip _] =>
        if qlen <> lSeq then (cigar, aux)
        else
          let
            fun extractCg ([], _) = NONE
              | extractCg ((t as (k, v)) :: rest, acc) =
                  if k = "CG" then SOME (v, List.rev acc @ rest)
                  else extractCg (rest, t :: acc)
          in
            case extractCg (aux, []) of
              SOME (BioSam.AuxArray (BioSam.ArrU32 words), aux') =>
                let
                  val n = Vector.length words
                  fun go (i, acc) =
                    if i >= n then List.rev acc
                    else go (i + 1, decodeCigarWord (Vector.sub (words, i), strict) :: acc)
                in
                  (go (0, []), aux')
                end
            | SOME (BioSam.AuxArray (BioSam.ArrI32 words), aux') =>
                let
                  val n = Vector.length words
                  fun go (i, acc) =
                    if i >= n then List.rev acc
                    else go (i + 1, decodeCigarWord (Binary.int32ToWord32 (Vector.sub (words, i)), strict) :: acc)
                in
                  (go (0, []), aux')
                end
            | _ => (cigar, aux)
          end
    | _ => (cigar, aux)

  fun decodeRecordBytes (hdr : BioSam.header, lim : BioLimits.limits, strict : bool, recBytes : Word8Vector.vector)
      : BioSam.record =
    let
      val blockSize = Word8Vector.length recBytes
      val nRef = Vector.length (#refSeqs hdr)
      val refIdRaw = Int32.toInt (Binary.getI32LE (recBytes, 0))
      val refId =
        if refIdRaw = ~1 then NONE
        else if refIdRaw < 0 orelse refIdRaw >= nRef then
          failBio (BioError.Format, "INVALID_BAM_REFID",
                   "BAM refID " ^ Int.toString refIdRaw ^ " out of bounds", NONE)
        else SOME refIdRaw
      val posRaw = Int64.fromLarge (Int32.toLarge (Binary.getI32LE (recBytes, 4)))
      val pos =
        if posRaw = Int64.fromInt ~1 then NONE
        else if Int64.< (posRaw, Int64.fromInt 0) then
          failBio (BioError.Format, "INVALID_BAM_POS",
                   "BAM pos must be >= -1, got " ^ Int64.toString posRaw, NONE)
        else SOME (BioCoord.posFromZero posRaw)
      val lReadName = Binary.getU8 (recBytes, 8)
      val () =
        if lReadName < 1 then
          failBio (BioError.Format, "INVALID_BAM_LREADNAME",
                   "BAM l_read_name must be >= 1", NONE)
        else ()
      val mapqRaw = Binary.getU8 (recBytes, 9)
      val mapq = if mapqRaw = 255 then NONE else SOME mapqRaw
      val _ = Binary.getU16LE (recBytes, 10) (* bin *)
      val nCigarOp = Binary.getU16LE (recBytes, 12)
      val flag = Word16.fromInt (Binary.getU16LE (recBytes, 14))
      val lSeqI32 = Binary.getI32LE (recBytes, 16)
      val lSeqInf = IntInf.fromLarge (Int32.toLarge lSeqI32)
      val () =
        if IntInf.< (lSeqInf, IntInf.fromInt 0) then
          failBio (BioError.Format, "NEGATIVE_BAM_LSEQ",
                   "BAM l_seq must be non-negative", NONE)
        else ()
      val () =
        case #maxSequenceBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (lSeqInf, cap) then
              failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                       "BAM l_seq exceeds maxSequenceBytes", NONE)
            else ()
      val lSeq = checkHostLen (lSeqInf, "BAM l_seq")
      val mateRefIdRaw = Int32.toInt (Binary.getI32LE (recBytes, 20))
      val mateRefId =
        if mateRefIdRaw = ~1 then NONE
        else if mateRefIdRaw < 0 orelse mateRefIdRaw >= nRef then
          failBio (BioError.Format, "INVALID_BAM_MATE_REFID",
                   "BAM next_refID " ^ Int.toString mateRefIdRaw ^ " out of bounds", NONE)
        else SOME mateRefIdRaw
      val matePosRaw = Int64.fromLarge (Int32.toLarge (Binary.getI32LE (recBytes, 24)))
      val matePos =
        if matePosRaw = Int64.fromInt ~1 then NONE
        else if Int64.< (matePosRaw, Int64.fromInt 0) then
          failBio (BioError.Format, "INVALID_BAM_MATE_POS",
                   "BAM next_pos must be >= -1, got " ^ Int64.toString matePosRaw, NONE)
        else SOME (BioCoord.posFromZero matePosRaw)
      val tlen = Int64.fromLarge (Int32.toLarge (Binary.getI32LE (recBytes, 28)))

      val qnameOff = 32
      val cigarOffInf = IntInf.+ (IntInf.fromInt qnameOff, IntInf.fromInt lReadName)
      val seqOffInf = IntInf.+ (cigarOffInf, IntInf.* (IntInf.fromInt nCigarOp, IntInf.fromInt 4))
      val seqBytesLenInf = IntInf.div (IntInf.+ (lSeqInf, IntInf.fromInt 1), IntInf.fromInt 2)
      val qualOffInf = IntInf.+ (seqOffInf, seqBytesLenInf)
      val auxOffInf = IntInf.+ (qualOffInf, lSeqInf)
      val () =
        if IntInf.> (auxOffInf, IntInf.fromInt blockSize) then
          failBio (BioError.Format, "TRUNCATED_BAM_RECORD",
                   "BAM record variable fields exceed block_size", NONE)
        else ()
      val cigarOff = IntInf.toInt cigarOffInf
      val seqOff = IntInf.toInt seqOffInf
      val seqBytesLen = IntInf.toInt seqBytesLenInf
      val qualOff = IntInf.toInt qualOffInf
      val auxOff = IntInf.toInt auxOffInf

      val qname =
        stripTrailingNul (Word8VectorSlice.vector (Word8VectorSlice.slice (recBytes, qnameOff, SOME lReadName)),
                          strict, "BAM read_name")
      val () =
        if strict andalso qname = "" then
          failBio (BioError.Format, "EMPTY_BAM_QNAME",
                   "BAM read_name must not be empty", NONE)
        else ()
      val allowDummyZero = (nCigarOp = 2)
      fun readCigar (i, acc) =
        if i >= nCigarOp then List.rev acc
        else
          let val w = Binary.getU32LE (recBytes, cigarOff + 4 * i) in
            readCigar (i + 1, decodeCigarWord (w, strict andalso not allowDummyZero) :: acc)
          end
      val rawCigar = readCigar (0, [])
      val seq =
        if lSeq = 0 then NONE
        else
          let
            val sv = Word8VectorSlice.vector (Word8VectorSlice.slice (recBytes, seqOff, SOME seqBytesLen))
          in
            SOME (BioSeq.unpackBam4Bit (sv, lSeq))
          end
      val qual =
        if lSeq = 0 then NONE
        else
          let
            fun allMissing i =
              if i >= lSeq then true
              else Word8Vector.sub (recBytes, qualOff + i) = 0wxFF andalso allMissing (i + 1)
          in
            if allMissing 0 then NONE
            else
              let
                val qv = Word8VectorSlice.vector (Word8VectorSlice.slice (recBytes, qualOff, SOME lSeq))
              in
                SOME (BioSeq.qualFromPhred qv)
              end
          end
      val rawAux = decodeAuxTags (recBytes, auxOff, blockSize, lim, strict)
      val (cigar, aux) = resolveLongCigar (rawCigar, lSeq, rawAux, strict)
      val () =
        if strict andalso allowDummyZero then
          List.app (fn op1 =>
            let
              val len =
                case op1 of
                  BioSam.Match n => n
                | BioSam.Ins n => n
                | BioSam.Del n => n
                | BioSam.RefSkip n => n
                | BioSam.SoftClip n => n
                | BioSam.HardClip n => n
                | BioSam.Pad n => n
                | BioSam.SeqMatch n => n
                | BioSam.SeqDiff n => n
            in
              if len <= 0 then
                failBio (BioError.Format, "NON_POSITIVE_CIGAR_LEN",
                         "BAM CIGAR operation length must be positive, got " ^ Int.toString len,
                         NONE)
              else ()
            end) cigar
        else ()
      val () =
        case (strict, cigar, seq) of
          (true, _ :: _, SOME s) =>
            let val qlen = BioSam.cigarQueryLength cigar in
              if qlen <> BioSeq.length s then
                failBio (BioError.Format, "BAM_CIGAR_SEQ_MISMATCH",
                         "BAM CIGAR query length (" ^ Int.toString qlen ^
                         ") <> l_seq (" ^ Int.toString (BioSeq.length s) ^ ")",
                         NONE)
              else ()
            end
        | _ => ()
    in
      {qname = qname,
       flag = flag,
       refId = refId,
       pos = pos,
       mapq = mapq,
       cigar = cigar,
       mateRefId = mateRefId,
       matePos = matePos,
       tlen = tlen,
       seq = seq,
       qual = qual,
       aux = aux}
    end

  fun nextRecord (r : reader) : BioSam.record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BAM reader is closed", NONE)
    else
      (let
        val lim = #limits (#cfg r)
        val strict = (#mode (#cfg r) = BioError.Strict)
        val br = #br r
        val bsBytes = BioBgzf.readBytes (br, 4)
        val bn = Word8Vector.length bsBytes
      in
        if bn = 0 then NONE
        else if bn < 4 then
          failBio (BioError.Format, "TRUNCATED_BAM_RECORD",
                   "truncated BAM record block_size at EOF", NONE)
        else
          let
            val blockSizeW = Binary.getU32LE (bsBytes, 0)
            val blockSizeInf = Word32.toLargeInt blockSizeW
            val () =
              if IntInf.< (blockSizeInf, IntInf.fromInt 32) then
                failBio (BioError.Format, "INVALID_BAM_BLOCK_SIZE",
                         "BAM block_size (" ^ IntInf.toString blockSizeInf ^ ") < 32", NONE)
              else ()
            val () =
              case #maxRecordBytes lim of
                NONE => ()
              | SOME cap =>
                  if IntInf.> (blockSizeInf, cap) then
                    failBio (BioError.LimitExceeded, "BAM_RECORD_LIMIT",
                             "BAM block_size (" ^ IntInf.toString blockSizeInf ^
                             ") exceeds maxRecordBytes (" ^ IntInf.toString cap ^ ")", NONE)
                  else ()
            val blockSize = checkHostLen (blockSizeInf, "BAM block_size")
            val recBytes = BioBgzf.readExact (br, blockSize)
          in
            SOME (decodeRecordBytes (#hdr r, lim, strict, recBytes))
          end
      end)
      handle exn => wrapExn exn

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.closeReader (#br r)
       handle exn => wrapExn exn)

  (* ---- Random-Access Region Query ---- *)

  fun queryRegion (r : reader, idx : index_handle, reg : BioCoord.region) : BioSam.record list =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BAM reader is closed", NONE)
    else
      let
        val chrom = BioCoord.regionChrom reg
        val refId =
          case BioSam.findRefId (#hdr r, chrom) of
            SOME rid => rid
          | NONE =>
              failBio (BioError.Index, "CONTIG_NOT_FOUND",
                       "contig '" ^ chrom ^ "' not found in BAM header", NONE)
        val qSpan = BioCoord.regionSpan reg
        val {start = qStart, stop = qStop} = BioCoord.toZeroHalfOpen qSpan
        val qStrand = BioCoord.regionStrand reg
        val chunks =
          case idx of
            BaiIndex b => BioIndex.queryBai (b, refId, qSpan)
          | CsiIndex c => BioIndex.queryCsi (c, refId, qSpan)
        val br = #br r
        val lastRecVoff = ref (NONE : BioBgzf.voffset option)
        val acc = ref ([] : BioSam.record list)
        val one64 = Int64.fromInt 1
        val zero64 = Int64.fromInt 0

        fun recordOverlaps (item : BioSam.record, p0 : Int64.int) : bool =
          let
            val rlen = BioSam.cigarRefLength (#cigar item)
            val effEnd =
              if Int64.> (rlen, zero64) then Int64.+ (p0, rlen)
              else Int64.+ (p0, one64)
            val spanMatch =
              if qStart = qStop then
                Int64.<= (p0, qStart) andalso Int64.< (qStart, effEnd)
              else
                Int64.< (p0, qStop) andalso Int64.< (qStart, effEnd)
            val strandMatch =
              case qStrand of
                BioCoord.Unstranded => true
              | BioCoord.Plus => not (BioSam.isReverse item)
              | BioCoord.Minus => BioSam.isReverse item
          in
            spanMatch andalso strandMatch
          end

        fun scanChunk (ch : BioIndex.chunk) : bool =
          let
            val () = BioBgzf.seekVoffset (br, #start ch)
            fun loop () : bool =
              let
                val cur = BioBgzf.currentVoffset br
              in
                if BioBgzf.compareVoffset (cur, #stop ch) <> LESS then true
                else
                  case nextRecord r of
                    NONE => false
                  | SOME item =>
                      let
                        val alreadySeen =
                          case !lastRecVoff of
                            NONE => false
                          | SOME prev => BioBgzf.compareVoffset (cur, prev) <> GREATER
                      in
                        if not alreadySeen then lastRecVoff := SOME cur else ();
                        case (#refId item, #pos item) of
                          (SOME rid, SOME p) =>
                            if rid < refId then
                              loop ()
                            else if rid > refId then
                              false
                            else
                              let val p0 = BioCoord.posToZero p in
                                if Int64.> (p0, qStop) orelse (Int64.< (qStart, qStop) andalso p0 = qStop) then
                                  false
                                else
                                  (if not alreadySeen andalso recordOverlaps (item, p0) then
                                     acc := item :: !acc
                                   else ();
                                   loop ())
                              end
                        | (SOME rid, NONE) =>
                            if rid < refId then loop ()
                            else if rid > refId then false
                            else loop ()
                        | (NONE, _) => false
                      end
              end
          in
            loop ()
          end

        fun runChunks [] = ()
          | runChunks (c :: cs) =
              if scanChunk c then runChunks cs else ()
      in
        runChunks chunks;
        List.rev (!acc)
      end
      handle exn => wrapExn exn

  (* ---- Streaming Index Accumulator (shared by Writer & buildBai/buildCsi) ---- *)

  type bin_accum = {
    chunks : BioIndex.chunk DynArray.t,
    minVoff : BioBgzf.voffset ref
  }

  type ref_accum = {
    bins : bin_accum W32Map.map ref,
    linear : BioBgzf.voffset DynArray.t,
    hasLinear : bool,
    linOverflowed : bool ref,
    minOff : BioBgzf.voffset option ref,
    maxOff : BioBgzf.voffset ref,
    mappedCount : Word64.word ref,
    unmappedCount : Word64.word ref
  }

  type idx_builder = {
    isCsi : bool,
    minShift : int,
    depth : int,
    refs : ref_accum vector,
    noCoordUnmapped : Word64.word ref,
    lastRefId : int option ref,
    lastPos : Int64.int option ref,
    sawUnplaced : bool ref
  }

  val zeroVoff : BioBgzf.voffset = BioBgzf.voffsetFromWord64 0w0
  val dummyChunk : BioIndex.chunk = {start = zeroVoff, stop = zeroVoff}

  fun newIdxBuilder (isCsi : bool, minShift : int, depth : int, nRef : int) : idx_builder =
    let
      val _ = BioIndex.reg2bin {minShift = minShift, depth = depth} (BioCoord.pointZero (Int64.fromInt 0))
      val refs = Vector.tabulate (nRef, fn _ => {
        bins = ref W32Map.empty,
        linear = DynArray.new (if isCsi then 1 else 16, zeroVoff),
        hasLinear = not isCsi,
        linOverflowed = ref false,
        minOff = ref NONE,
        maxOff = ref zeroVoff,
        mappedCount = ref 0w0,
        unmappedCount = ref 0w0
      })
    in
      {isCsi = isCsi,
       minShift = minShift,
       depth = depth,
       refs = refs,
       noCoordUnmapped = ref 0w0,
       lastRefId = ref NONE,
       lastPos = ref NONE,
       sawUnplaced = ref false}
    end

  fun addChunkToBin (b : bin_accum, vStart : BioBgzf.voffset, vEnd : BioBgzf.voffset) : unit =
    let
      val () =
        if BioBgzf.compareVoffset (vStart, !(#minVoff b)) = LESS then
          #minVoff b := vStart
        else ()
      val arr = #chunks b
      val n = DynArray.length arr
    in
      if n > 0 then
        let val prev = DynArray.sub (arr, n - 1) in
          if #stop prev = vStart orelse
             BioBgzf.voffsetCoffset (#stop prev) = BioBgzf.voffsetCoffset vStart then
            DynArray.update (arr, n - 1, {start = #start prev, stop = vEnd})
          else
            DynArray.push (arr, {start = vStart, stop = vEnd})
        end
      else
        DynArray.push (arr, {start = vStart, stop = vEnd})
    end

  fun pushIndexRecord (b : idx_builder, item : BioSam.record,
                       vStart : BioBgzf.voffset, vEnd : BioBgzf.voffset) : unit =
    let
      val isUnmapped = BioSam.hasFlag (#flag item, BioSam.flagUnmapped)
    in
      case #refId item of
        NONE =>
          (#sawUnplaced b := true;
           #noCoordUnmapped b := Word64.+ (!(#noCoordUnmapped b), 0w1))
      | SOME rid =>
          let
            val () =
              if !(#sawUnplaced b) then
                failBio (BioError.Index, "UNSORTED_BAM",
                         "placed BAM record after unplaced unmapped records", NONE)
              else if rid < 0 orelse rid >= Vector.length (#refs b) then
                failBio (BioError.Coordinate, "INVALID_REF_ID",
                         "BAM record refId out of bounds", NONE)
              else ()
            val () =
              case !(#lastRefId b) of
                NONE => (#lastRefId b := SOME rid; #lastPos b := NONE)
              | SOME prevRid =>
                  if rid < prevRid then
                    failBio (BioError.Index, "UNSORTED_BAM",
                             "BAM records are not sorted by refId", NONE)
                  else if rid > prevRid then
                    (#lastRefId b := SOME rid; #lastPos b := NONE)
                  else ()
            val ra = Vector.sub (#refs b, rid)
            val () =
              if isUnmapped then
                #unmappedCount ra := Word64.+ (!(#unmappedCount ra), 0w1)
              else
                #mappedCount ra := Word64.+ (!(#mappedCount ra), 0w1)
            val () =
              case #minOff ra of
                r as ref NONE => r := SOME vStart
              | _ => ()
            val () =
              if BioBgzf.compareVoffset (vEnd, !(#maxOff ra)) = GREATER then
                #maxOff ra := vEnd
              else ()
          in
            case #pos item of
              NONE => ()
            | SOME p =>
                let
                  val p0 = BioCoord.posToZero p
                  val () =
                    case !(#lastPos b) of
                      SOME prevP =>
                        if Int64.< (p0, prevP) then
                          failBio (BioError.Index, "UNSORTED_BAM",
                                   "BAM records are not coordinate-sorted", NONE)
                        else ()
                    | NONE => ()
                  val () = #lastPos b := SOME p0
                  val rlen = BioSam.cigarRefLength (#cigar item)
                  val effEnd =
                    if Int64.> (rlen, Int64.fromInt 0) then Int64.+ (p0, rlen)
                    else Int64.+ (p0, Int64.fromInt 1)
                  val span = BioCoord.fromZeroHalfOpen {start = p0, stop = effEnd}
                  val binId = BioIndex.reg2bin {minShift = #minShift b, depth = #depth b} span
                  val bAcc =
                    case W32Map.find (!(#bins ra), binId) of
                      SOME existing => existing
                    | NONE =>
                        let
                          val nb : bin_accum = {
                            chunks = DynArray.new (4, dummyChunk),
                            minVoff = ref vStart
                          }
                        in
                          #bins ra := W32Map.insert (!(#bins ra), binId, nb);
                          nb
                        end
                  val () = addChunkToBin (bAcc, vStart, vEnd)
                  val wStart64 = Int64.toLarge (Int64.div (p0, Int64.fromLarge (IntInf.<< (IntInf.fromInt 1, Word.fromInt (#minShift b)))))
                  val wEnd64 = Int64.toLarge (Int64.div (Int64.- (effEnd, Int64.fromInt 1), Int64.fromLarge (IntInf.<< (IntInf.fromInt 1, Word.fromInt (#minShift b)))))
                  val maxLinCap = IntInf.fromInt 1048576
                  val () =
                    if IntInf.<= (wEnd64, maxLinCap) then
                      let
                        val ws = IntInf.toInt wStart64
                        val we = IntInf.toInt wEnd64
                        val lin = #linear ra
                        fun ensureLen target =
                          if DynArray.length lin > target then ()
                          else (DynArray.push (lin, zeroVoff); ensureLen target)
                        fun fillRange w =
                          if w > we then ()
                          else
                            (if DynArray.sub (lin, w) = zeroVoff then
                               DynArray.update (lin, w, vStart)
                             else ();
                             fillRange (w + 1))
                      in
                        ensureLen we;
                        fillRange ws
                      end
                    else
                      #linOverflowed ra := true
                in
                  ()
                end
          end
    end

  fun finalizeLinearVector (lin : BioBgzf.voffset DynArray.t) : BioBgzf.voffset vector =
    let
      val n = DynArray.length lin
      fun fillPass (i : int, prev : BioBgzf.voffset) : unit =
        if i >= n then ()
        else
          let val cur = DynArray.sub (lin, i) in
            if cur = zeroVoff then
              (DynArray.update (lin, i, prev); fillPass (i + 1, prev))
            else
              fillPass (i + 1, cur)
          end
    in
      fillPass (0, zeroVoff);
      DynArray.toVector lin
    end

  fun csiBinLoffset (minShift : int, depth : int, binId : Word32.word,
                     linVec : BioBgzf.voffset vector, linOverflowed : bool,
                     fallback : BioBgzf.voffset) : BioBgzf.voffset =
    let
      val _ = minShift
      val b64 = Word64.fromLargeInt (Word32.toLargeInt binId)
      fun findLevel (l : int, offset : Word64.word) : int * Word64.word =
        if l >= depth then (depth, Word64.- (b64, offset))
        else
          let
            val nextOff = Word64.+ (offset, Word64.<< (0w1, Word.fromInt (3 * l)))
          in
            if Word64.< (b64, nextOff) then (l, Word64.- (b64, offset))
            else findLevel (l + 1, nextOff)
          end
      val (lvl, idxInLevel) = findLevel (0, 0w0)
      val firstTile64 = Word64.<< (idxInLevel, Word.fromInt (3 * (depth - lvl)))
      val nLin = Vector.length linVec
    in
      if Word64.< (firstTile64, Word64.fromInt nLin) then
        let val v = Vector.sub (linVec, Word64.toInt firstTile64) in
          if v <> zeroVoff andalso BioBgzf.compareVoffset (v, fallback) = LESS then v
          else fallback
        end
      else if linOverflowed then
        zeroVoff
      else
        fallback
    end

  fun finalizeRefIndex (isCsi : bool, minShift : int, depth : int, ra : ref_accum) : BioIndex.ref_index =
    let
      val linVec = finalizeLinearVector (#linear ra)
      val ovf = !(#linOverflowed ra)
      val binList = W32Map.foldri (fn (bid, ba, acc) =>
        let
          val loff =
            if isCsi then
              SOME (csiBinLoffset (minShift, depth, bid, linVec, ovf, !(#minVoff ba)))
            else NONE
          val b : BioIndex.bin = {
            binId = bid,
            loffset = loff,
            chunks = DynArray.toVector (#chunks ba)
          }
        in
          b :: acc
        end) [] (!(#bins ra))
      val meta =
        case !(#minOff ra) of
          NONE =>
            if !(#mappedCount ra) = 0w0 andalso !(#unmappedCount ra) = 0w0 then NONE
            else SOME {
              unmappedBegin = zeroVoff,
              unmappedEnd = !(#maxOff ra),
              mappedCount = !(#mappedCount ra),
              unmappedCount = !(#unmappedCount ra)
            }
        | SOME beg =>
            SOME {
              unmappedBegin = beg,
              unmappedEnd = !(#maxOff ra),
              mappedCount = !(#mappedCount ra),
              unmappedCount = !(#unmappedCount ra)
            }
    in
      {bins = Vector.fromList binList,
       linearOffsets = if isCsi then Vector.fromList [] else linVec,
       meta = meta}
    end

  fun finishIdxBuilder (b : idx_builder) : built_index =
    let
      val refs = Vector.map (fn ra => finalizeRefIndex (#isCsi b, #minShift b, #depth b, ra)) (#refs b)
      val noCoord =
        if !(#noCoordUnmapped b) = 0w0 then NONE
        else SOME (!(#noCoordUnmapped b))
    in
      if #isCsi b then
        BuiltCsi {
          minShift = #minShift b,
          depth = #depth b,
          aux = Word8Vector.fromList [],
          refs = refs,
          noCoordUnmapped = noCoord
        }
      else
        BuiltBai {
          refs = refs,
          noCoordUnmapped = noCoord
        }
    end

  (* ---- BAM Writer ---- *)

  type writer = {
    cfg : write_config,
    hdr : BioSam.header,
    bw : BioBgzf.writer,
    idx : idx_builder option,
    closed : bool ref
  }

  val maxCigarOpLen28 : int = 268435455 (* 2^28 - 1 *)

  fun encodeCigarWord (cigarOp : BioSam.cigar_op) : Word32.word =
    let
      val (code, len) =
        case cigarOp of
          BioSam.Match n => (0, n)
        | BioSam.Ins n => (1, n)
        | BioSam.Del n => (2, n)
        | BioSam.RefSkip n => (3, n)
        | BioSam.SoftClip n => (4, n)
        | BioSam.HardClip n => (5, n)
        | BioSam.Pad n => (6, n)
        | BioSam.SeqMatch n => (7, n)
        | BioSam.SeqDiff n => (8, n)
      val () =
        if len <= 0 orelse len > maxCigarOpLen28 then
          failBio (BioError.Format, "INVALID_BAM_CIGAR_LEN",
                   "BAM CIGAR op length must be in 1..268435455, got " ^ Int.toString len,
                   NONE)
        else ()
    in
      Word32.orb (Word32.<< (Word32.fromInt len, 0w4), Word32.fromInt code)
    end

  fun pushAuxTagBam (buf : ByteBuf.t, (tag, value) : BioSam.aux_tag) : unit =
    let
      val () =
        if String.size tag <> 2 then
          failBio (BioError.Format, "INVALID_BAM_AUX_NAME",
                   "BAM auxiliary tag name must have length 2, got '" ^ tag ^ "'", NONE)
        else ()
      val () = ByteBuf.pushString (buf, tag)
    in
      case value of
        BioSam.AuxChar ch =>
          (ByteBuf.pushByte (buf, Byte.charToByte #"A");
           ByteBuf.pushIntByte (buf, Char.ord ch))
      | BioSam.AuxInt n =>
          let
            val nInf = Int64.toLarge n
            val zeroInf = IntInf.fromInt 0
          in
            if IntInf.>= (nInf, zeroInf) andalso IntInf.<= (nInf, IntInf.fromInt 255) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"C");
               ByteBuf.pushIntByte (buf, IntInf.toInt nInf))
            else if IntInf.>= (nInf, IntInf.fromInt ~128) andalso IntInf.< (nInf, zeroInf) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"c");
               ByteBuf.pushIntByte (buf, IntInf.toInt nInf))
            else if IntInf.>= (nInf, zeroInf) andalso IntInf.<= (nInf, IntInf.fromInt 65535) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"S");
               ByteBuf.pushU16LE (buf, IntInf.toInt nInf))
            else if IntInf.>= (nInf, IntInf.fromInt ~32768) andalso IntInf.< (nInf, zeroInf) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"s");
               ByteBuf.pushU16LE (buf, IntInf.toInt nInf))
            else if IntInf.>= (nInf, IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt)))
                    andalso IntInf.<= (nInf, IntInf.fromLarge (Int32.toLarge (valOf Int32.maxInt))) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"i");
               ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromLarge nInf)))
            else if IntInf.>= (nInf, zeroInf)
                    andalso IntInf.<= (nInf, IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)) then
              (ByteBuf.pushByte (buf, Byte.charToByte #"I");
               ByteBuf.pushU32LE (buf, Word32.fromLargeInt nInf))
            else
              failBio (BioError.Format, "BAM_AUX_INT_RANGE",
                       "BAM integer aux tag out of 32-bit range: " ^ Int64.toString n, NONE)
          end
      | BioSam.AuxFloat x =>
          (ByteBuf.pushByte (buf, Byte.charToByte #"f");
           ByteBuf.pushF32LE (buf, x))
      | BioSam.AuxString s =>
          let
            val slen = String.size s
            fun hasNul i =
              if i >= slen then false
              else String.sub (s, i) = #"\000" orelse hasNul (i + 1)
            val () =
              if hasNul 0 then
                failBio (BioError.Format, "INVALID_BAM_AUX_STRING",
                         "BAM Z: tag contains embedded NUL byte", NONE)
              else ()
          in
            ByteBuf.pushByte (buf, Byte.charToByte #"Z");
            ByteBuf.pushString (buf, s);
            ByteBuf.pushByte (buf, 0w0)
          end
      | BioSam.AuxHex bv =>
          (ByteBuf.pushByte (buf, Byte.charToByte #"H");
           ByteBuf.pushString (buf, Hex.encodeUpper bv);
           ByteBuf.pushByte (buf, 0w0))
      | BioSam.AuxArray arr =>
          (ByteBuf.pushByte (buf, Byte.charToByte #"B");
           case arr of
             BioSam.ArrI8 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"c");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn x =>
                  if x < ~128 orelse x > 127 then
                    failBio (BioError.Format, "BAM_AUX_RANGE", "B:c element out of int8 range", NONE)
                  else ByteBuf.pushIntByte (buf, x)) v)
           | BioSam.ArrU8 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"C");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length v));
                ByteBuf.pushBytes (buf, v))
           | BioSam.ArrI16 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"s");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn x =>
                  if x < ~32768 orelse x > 32767 then
                    failBio (BioError.Format, "BAM_AUX_RANGE", "B:s element out of int16 range", NONE)
                  else ByteBuf.pushU16LE (buf, x)) v)
           | BioSam.ArrU16 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"S");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn x =>
                  if x < 0 orelse x > 65535 then
                    failBio (BioError.Format, "BAM_AUX_RANGE", "B:S element out of uint16 range", NONE)
                  else ByteBuf.pushU16LE (buf, x)) v)
           | BioSam.ArrI32 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"i");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn x => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 x)) v)
           | BioSam.ArrU32 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"I");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn w => ByteBuf.pushU32LE (buf, w)) v)
           | BioSam.ArrF32 v =>
               (ByteBuf.pushByte (buf, Byte.charToByte #"f");
                ByteBuf.pushU32LE (buf, Word32.fromInt (Vector.length v));
                Vector.app (fn x => ByteBuf.pushF32LE (buf, x)) v))
    end

  fun openWriter (cfg : write_config) (hdr : BioSam.header, sink : ByteSink.sink) : writer =
    let
      val refs = #refSeqs hdr
      val nRef = Vector.length refs
      val idxOpt =
        case #index cfg of
          WriteIndexNone => NONE
        | WriteIndexBai => SOME (newIdxBuilder (false, 14, 5, nRef))
        | WriteIndexCsi {minShift, depth} => SOME (newIdxBuilder (true, minShift, depth, nRef))
      val bw =
        BioBgzf.openWriter {level = #level cfg, buildGzi = false} sink
        handle exn => wrapExn exn
      val samText = BioSam.formatHeader hdr
      val hdrBuf = ByteBuf.new 256
    in
      (ByteBuf.pushString (hdrBuf, "BAM\001");
       ByteBuf.pushU32LE (hdrBuf, Word32.fromInt (String.size samText));
       ByteBuf.pushString (hdrBuf, samText);
       ByteBuf.pushU32LE (hdrBuf, Word32.fromInt nRef);
       Vector.app (fn (rs : BioSam.ref_seq) =>
         let
           val nm = #name rs
           val nmLen = String.size nm
           fun hasNul i =
             if i >= nmLen then false
             else String.sub (nm, i) = #"\000" orelse hasNul (i + 1)
           val () =
             if nmLen = 0 orelse hasNul 0 then
               failBio (BioError.Format, "INVALID_BAM_REF_NAME",
                        "BAM reference name must be non-empty without NUL bytes", NONE)
             else ()
           val lenInf = Int64.toLarge (#length rs)
           val maxU32Inf = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
           val () =
             if IntInf.< (lenInf, IntInf.fromInt 0) orelse IntInf.> (lenInf, maxU32Inf) then
               failBio (BioError.Coordinate, "INVALID_BAM_REF_LEN",
                        "BAM reference length out of uint32 range", NONE)
             else ()
           val nameLen = nmLen + 1
         in
           ByteBuf.pushU32LE (hdrBuf, Word32.fromInt nameLen);
           ByteBuf.pushString (hdrBuf, nm);
           ByteBuf.pushByte (hdrBuf, 0w0);
           ByteBuf.pushU32LE (hdrBuf, Word32.fromLargeInt lenInf)
         end) refs;
       BioBgzf.writeBytes (bw, ByteBuf.toVector hdrBuf);
       {cfg = cfg, hdr = hdr, bw = bw, idx = idxOpt, closed = ref false})
      handle exn => wrapExn exn
    end

  fun pushI32LEBuf (buf : ByteBuf.t, n : int) : unit =
    ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt n))

  fun writeRecord (w : writer, item : BioSam.record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "BAM writer is closed", NONE)
    else
      (let
        val nRef = Vector.length (#refSeqs (#hdr w))
        val refIdInt =
          case #refId item of
            NONE => ~1
          | SOME rid =>
              if rid < 0 orelse rid >= nRef then
                failBio (BioError.Coordinate, "INVALID_REF_ID",
                         "BAM record refId out of bounds", NONE)
              else rid
        val mateRefIdInt =
          case #mateRefId item of
            NONE => ~1
          | SOME rid =>
              if rid < 0 orelse rid >= nRef then
                failBio (BioError.Coordinate, "INVALID_MATE_REF_ID",
                         "BAM record mateRefId out of bounds", NONE)
              else rid
        val pos32 =
          case #pos item of
            NONE => Int32.fromInt ~1
          | SOME p => Int32.fromLarge (Int64.toLarge (BioCoord.posToZero p))
        val matePos32 =
          case #matePos item of
            NONE => Int32.fromInt ~1
          | SOME p => Int32.fromLarge (Int64.toLarge (BioCoord.posToZero p))
        val qname = #qname item
        val lReadName = String.size qname + 1
        val () =
          let
            fun hasNul i =
              if i >= String.size qname then false
              else String.sub (qname, i) = #"\000" orelse hasNul (i + 1)
          in
            if lReadName < 2 orelse lReadName > 255 orelse hasNul 0 then
              failBio (BioError.Format, "INVALID_BAM_QNAME",
                       "BAM qname length must be in 1..254 without NUL bytes, got " ^
                       Int.toString (String.size qname),
                       NONE)
            else ()
          end
        val mapqInt =
          case #mapq item of
            NONE => 255
          | SOME q =>
              if q < 0 orelse q > 254 then
                failBio (BioError.Format, "INVALID_BAM_MAPQ",
                         "BAM MAPQ must be in 0..254, got " ^ Int.toString q, NONE)
              else q
        val lSeq =
          case #seq item of
            NONE => 0
          | SOME s => BioSeq.length s
        val () =
          case (#seq item, #qual item) of
            (NONE, SOME _) =>
              failBio (BioError.Format, "BAM_QUAL_WITHOUT_SEQ",
                       "cannot encode BAM quality scores when SEQ is NONE", NONE)
          | (SOME s, SOME q) =>
              if BioSeq.length s <> BioSeq.qualLength q then
                failBio (BioError.Format, "BAM_SEQ_QUAL_MISMATCH",
                         "BAM SEQ length <> QUAL length", NONE)
              else ()
          | _ => ()

        val realCigar = #cigar item
        val rlen64 = BioSam.cigarRefLength realCigar
        val (emitCigarWords, emitAux) =
          let
            val nOps = List.length realCigar
          in
            if nOps <= 65535 then
              (Vector.fromList (List.map encodeCigarWord realCigar), #aux item)
            else
              let
                val realWords = Vector.fromList (List.map encodeCigarWord realCigar)
                val rlenInt =
                  Int64.toInt rlen64
                  handle Overflow =>
                    failBio (BioError.Coordinate, "BAM_LONG_CIGAR_OVERFLOW",
                             "long CIGAR reference length overflows BAM 28-bit op_len", NONE)
                val () =
                  if lSeq > maxCigarOpLen28 orelse rlenInt < 0 orelse rlenInt > maxCigarOpLen28 then
                    failBio (BioError.Coordinate, "BAM_LONG_CIGAR_OVERFLOW",
                             "long CIGAR dummy length exceeds BAM 28-bit op_len", NONE)
                  else ()
                val dummy0 = Word32.orb (Word32.<< (Word32.fromInt lSeq, 0w4), 0w4)
                val dummy1 = Word32.orb (Word32.<< (Word32.fromInt rlenInt, 0w4), 0w3)
                val auxClean = List.filter (fn (k, _) => k <> "CG") (#aux item)
                val auxWithCg = auxClean @ [("CG", BioSam.AuxArray (BioSam.ArrU32 realWords))]
              in
                (Vector.fromList [dummy0, dummy1], auxWithCg)
              end
          end
        val nCigarOp = Vector.length emitCigarWords
        val binVal =
          case (#refId item, #pos item) of
            (SOME _, SOME p) =>
              let
                val p0 = BioCoord.posToZero p
                val span =
                  if Int64.> (rlen64, Int64.fromInt 0) then
                    BioCoord.fromZeroHalfOpen {start = p0, stop = Int64.+ (p0, rlen64)}
                  else
                    BioCoord.pointZero p0
                val bw = BioIndex.reg2bin {minShift = 14, depth = 5} span
              in
                Word32.toInt (Word32.andb (bw, 0wxFFFF : Word32.word))
              end
          | _ => 4680

        val buf = ByteBuf.new 128
        val () = ByteBuf.pushZeros (buf, 4) (* placeholder for block_size *)
        val () = pushI32LEBuf (buf, refIdInt)
        val () = ByteBuf.pushU32LE (buf, Binary.int32ToWord32 pos32)
        val () = ByteBuf.pushIntByte (buf, lReadName)
        val () = ByteBuf.pushIntByte (buf, mapqInt)
        val () = ByteBuf.pushU16LE (buf, binVal)
        val () = ByteBuf.pushU16LE (buf, nCigarOp)
        val () = ByteBuf.pushU16LE (buf, Word16.toInt (#flag item))
        val () = pushI32LEBuf (buf, lSeq)
        val () = pushI32LEBuf (buf, mateRefIdInt)
        val () = ByteBuf.pushU32LE (buf, Binary.int32ToWord32 matePos32)
        val () = ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromLarge (Int64.toLarge (#tlen item))))
        val () = ByteBuf.pushString (buf, qname)
        val () = ByteBuf.pushByte (buf, 0w0)
        val () = Vector.app (fn cw => ByteBuf.pushU32LE (buf, cw)) emitCigarWords
        val () =
          case #seq item of
            NONE => ()
          | SOME s => ByteBuf.pushBytes (buf, BioSeq.packBam4Bit s)
        val () =
          if lSeq = 0 then ()
          else
            case #qual item of
              NONE =>
                let fun pushMiss i = if i >= lSeq then () else (ByteBuf.pushByte (buf, 0wxFF); pushMiss (i + 1)) in
                  pushMiss 0
                end
            | SOME q => ByteBuf.pushBytes (buf, BioSeq.qualToPhred q)
        val () = List.app (fn tag => pushAuxTagBam (buf, tag)) emitAux
        val blockSize = ByteBuf.length buf - 4
        val () = ByteBuf.setU32LE (buf, 0, Word32.fromInt blockSize)

        val vStart = BioBgzf.writerVoffset (#bw w)
        val () = BioBgzf.writeSlice (#bw w, ByteBuf.toSlice buf)
        val vEnd = BioBgzf.writerVoffset (#bw w)
      in
        case #idx w of
          NONE => ()
        | SOME b => pushIndexRecord (b, item, vStart, vEnd)
      end)
      handle exn => wrapExn exn

  fun finishWriter (w : writer) : built_index =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "BAM writer is already finished", NONE)
    else
      (#closed w := true;
       (let
         val _ = BioBgzf.finishWriter (#bw w)
       in
         case #idx w of
           NONE => BuiltNone
         | SOME b => finishIdxBuilder b
       end)
       handle exn => wrapExn exn)

  (* ---- Standalone O(1)-Memory Index Builders ---- *)

  fun buildIndexInternal (isCsi : bool, minShift : int, depth : int,
                          cfg : read_config, src : ByteSource.source) : built_index =
    let
      val r = openReader cfg src
      fun cleanup () = (closeReader r handle _ => ())
    in
      (let
        val nRef = Vector.length (#refSeqs (headerOf r))
        val b = newIdxBuilder (isCsi, minShift, depth, nRef)
        fun loop () =
          let
            val vStart = currentVoffset r
          in
            case nextRecord r of
              NONE => ()
            | SOME item =>
                let val vEnd = currentVoffset r in
                  pushIndexRecord (b, item, vStart, vEnd);
                  loop ()
                end
          end
        val () = loop ()
        val () = closeReader r
      in
        finishIdxBuilder b
      end)
      handle exn => (cleanup (); wrapExn exn)
    end

  fun buildBai (cfg : read_config) (src : ByteSource.source) : BioIndex.bai =
    case buildIndexInternal (false, 14, 5, cfg, src) of
      BuiltBai bai => bai
    | _ => raise Fail "unreachable"

  fun buildCsi (cfg : read_config) {minShift : int, depth : int} (src : ByteSource.source) : BioIndex.csi =
    case buildIndexInternal (true, minShift, depth, cfg, src) of
      BuiltCsi csi => csi
    | _ => raise Fail "unreachable"

  (* ---- QC & Index Summaries ---- *)

  fun computeFlagstat (r : reader) : flagstat =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BAM reader is closed", NONE)
    else
      let
        val zero = IntInf.fromInt 0
        val one = IntInf.fromInt 1
        val total = ref zero
        val primary = ref zero
        val secondary = ref zero
        val supplementary = ref zero
        val duplicates = ref zero
        val mapped = ref zero
        val paired = ref zero
        val read1 = ref zero
        val read2 = ref zero
        val properlyPaired = ref zero
        val withBoth = ref zero
        val singletons = ref zero
        val mateDiffChr = ref zero
        val qcFailed = ref zero

        fun inc (rf : IntInf.int ref) = rf := IntInf.+ (!rf, one)

        fun loop () : unit =
          case nextRecord r of
            NONE => ()
          | SOME item =>
              let
                val f = #flag item
                val isSec = BioSam.hasFlag (f, BioSam.flagSecondary)
                val isSupp = BioSam.hasFlag (f, BioSam.flagSupplementary)
                val isPrim = not isSec andalso not isSupp
                val isUnmap = BioSam.hasFlag (f, BioSam.flagUnmapped)
              in
                inc total;
                if isSec then inc secondary else ();
                if isSupp then inc supplementary else ();
                if isPrim then inc primary else ();
                if BioSam.hasFlag (f, BioSam.flagDuplicate) then inc duplicates else ();
                if BioSam.hasFlag (f, BioSam.flagQcFail) then inc qcFailed else ();
                if not isUnmap then inc mapped else ();
                if isPrim andalso BioSam.hasFlag (f, BioSam.flagPaired) then
                  (inc paired;
                   if BioSam.hasFlag (f, BioSam.flagRead1) then inc read1 else ();
                   if BioSam.hasFlag (f, BioSam.flagRead2) then inc read2 else ();
                   if not isUnmap then
                     (if BioSam.hasFlag (f, BioSam.flagMateUnmapped) then
                        inc singletons
                      else
                        (if BioSam.hasFlag (f, BioSam.flagProperPair) then inc properlyPaired else ();
                         inc withBoth;
                         case (#refId item, #mateRefId item) of
                           (SOME rid, SOME mrid) =>
                             if rid <> mrid then inc mateDiffChr else ()
                         | _ => ()))
                   else ())
                else ();
                loop ()
              end
      in
        loop ();
        {total = !total,
         primary = !primary,
         secondary = !secondary,
         supplementary = !supplementary,
         duplicates = !duplicates,
         mapped = !mapped,
         paired = !paired,
         read1 = !read1,
         read2 = !read2,
         properlyPaired = !properlyPaired,
         withItselfAndMateMapped = !withBoth,
         singletons = !singletons,
         mateDiffChr = !mateDiffChr,
         qcFailed = !qcFailed}
      end

  fun idxstats (hdr : BioSam.header, idx : index_handle) : idxstats_row list =
    let
      val sqs = #refSeqs hdr
      val nSq = Vector.length sqs
      val (refs, noCoord) =
        case idx of
          BaiIndex b => (#refs b, #noCoordUnmapped b)
        | CsiIndex c => (#refs c, #noCoordUnmapped c)
      val nIdx = Vector.length refs
      fun rowFor i =
        let
          val sq = Vector.sub (sqs, i)
          val (m, u) =
            if i < nIdx then
              case #meta (Vector.sub (refs, i)) of
                SOME meta => (#mappedCount meta, #unmappedCount meta)
              | NONE => (0w0, 0w0)
            else (0w0, 0w0)
        in
          {refName = #name sq,
           refLength = #length sq,
           mapped = m,
           unmapped = u}
        end
      fun loop (i, acc) =
        if i >= nSq then List.rev acc
        else loop (i + 1, rowFor i :: acc)
      val starRow : idxstats_row = {
        refName = "*",
        refLength = Int64.fromInt 0,
        mapped = 0w0,
        unmapped = case noCoord of SOME w => w | NONE => 0w0
      }
    in
      loop (0, []) @ [starRow]
    end
end
