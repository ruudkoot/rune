(* Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning
   math: `.fai`, `.bai`, `.csi`, `.tbi`, and `.crai`. *)

(* Implements: BIO_INDEX *)
structure BioIndex :> BIO_INDEX =
struct
  type fai_entry = {
    name : string,
    length : Int64.int,
    offset : IntInf.int,
    lineBases : int,
    lineBytes : int
  }

  type fai = {
    entries : fai_entry vector
  }

  type chunk = {
    start : BioBgzf.voffset,
    stop : BioBgzf.voffset
  }

  type bin = {
    binId : Word32.word,
    loffset : BioBgzf.voffset option,
    chunks : chunk vector
  }

  type ref_meta = {
    unmappedBegin : BioBgzf.voffset,
    unmappedEnd : BioBgzf.voffset,
    mappedCount : Word64.word,
    unmappedCount : Word64.word
  }

  type ref_index = {
    bins : bin vector,
    linearOffsets : BioBgzf.voffset vector,
    meta : ref_meta option
  }

  datatype tbi_format =
      TbiGeneric
    | TbiSam
    | TbiVcf

  type bai = {
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  type csi = {
    minShift : int,
    depth : int,
    aux : Word8Vector.vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  type tbi = {
    format : tbi_format,
    zeroBasedHalfOpen : bool,
    seqCol : int,
    begCol : int,
    endCol : int,
    metaChar : char,
    skipLines : int,
    names : string vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  type crai_entry = {
    refId : int,
    alignStart : Int64.int,
    alignSpan : Int64.int,
    containerOffset : IntInf.int,
    sliceOffset : IntInf.int,
    sliceLength : IntInf.int
  }

  type crai = {
    entries : crai_entry vector
  }

  (* ---- Error Helpers ---- *)

  fun failIndex (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.Index,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failLimit (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failArg (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.InvalidArgument,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failLine (kind : BioError.kind, code : string, msg : string, lineNo : int) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = SOME lineNo,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | ByteReader.Truncated {offset, wanted, remaining} =>
        BioError.fail {
          kind = BioError.Index,
          code = "TRUNCATED_INDEX",
          message = "truncated index at offset " ^ Int.toString offset ^
                    " (wanted " ^ Int.toString wanted ^ ", remaining " ^ Int.toString remaining ^ ")",
          source = NONE,
          line = NONE,
          offset = SOME (IntInf.fromInt offset)
        }
    | Subscript =>
        failIndex ("TRUNCATED_INDEX", "out-of-bounds index read")
    | ByteBuf.CapacityExceeded =>
        failLimit ("CAPACITY_EXCEEDED", "index buffer capacity exceeded")
    | Overflow =>
        failIndex ("INDEX_OVERFLOW", "integer overflow while decoding index")
    | Size =>
        failLimit ("SIZE_EXCEEDED", "vector or array size limit exceeded")
    | _ => raise exn

  (* ---- Hierarchical Binning Math ---- *)

  fun validateBinParams (minShift : int, depth : int) : unit =
    if minShift < 0 orelse depth < 0 orelse depth > 10 orelse minShift + 3 * depth > 62 then
      failArg ("INVALID_BIN_PARAMS",
               "invalid binning parameters minShift=" ^ Int.toString minShift ^
               ", depth=" ^ Int.toString depth)
    else ()

  fun levelOffset (l : int) : Word64.word =
    Word64.div (Word64.- (Word64.<< (0w1, Word.fromInt (3 * l)), 0w1), 0w7)

  fun pseudoBinForDepth (depth : int) : Word32.word =
    let
      val w = Word64.+ (levelOffset (depth + 1), 0w0)
      (* Wait: levelOffset (depth + 1) = ((1 << (3*depth + 3)) - 1) / 7; pseudo-bin is +1! *)
      val p = Word64.+ (w, 0w1)
    in
      Word32.fromLargeInt (Word64.toLargeInt p)
    end

  fun reg2bin {minShift : int, depth : int} (span : BioCoord.span) : Word32.word =
    let
      val () = validateBinParams (minShift, depth)
      val {start, stop} = BioCoord.toZeroHalfOpen span
      val maxCoord = Word64.<< (0w1, Word.fromInt (minShift + 3 * depth))
      val begW = Word64.fromLargeInt (Int64.toLarge start)
      val endPos = if Int64.> (stop, start) then Int64.- (stop, Int64.fromInt 1) else start
      val endW = Word64.fromLargeInt (Int64.toLarge endPos)
      val () =
        if Word64.>= (endW, maxCoord) then
          BioError.fail {
            kind = BioError.Coordinate,
            code = "COORD_EXCEEDS_INDEX_LIMIT",
            message = "span coordinate exceeds 2^(minShift + 3*depth) limit for minShift=" ^
                      Int.toString minShift ^ ", depth=" ^ Int.toString depth,
            source = NONE,
            line = NONE,
            offset = NONE
          }
        else ()
      fun loop (l : int, s : int) : Word32.word =
        if l <= 0 then 0w0 : Word32.word
        else
          let
            val sh = Word.fromInt s
            val b = Word64.>> (begW, sh)
            val e = Word64.>> (endW, sh)
          in
            if b = e then
              Word32.fromLargeInt (Word64.toLargeInt (Word64.+ (levelOffset l, b)))
            else
              loop (l - 1, s + 3)
          end
    in
      loop (depth, minShift)
    end

  val maxReg2BinsOutput : IntInf.int = IntInf.fromInt 16777216

  fun reg2bins {minShift : int, depth : int} (span : BioCoord.span) : Word32.word list =
    let
      val () = validateBinParams (minShift, depth)
      val {start, stop} = BioCoord.toZeroHalfOpen span
      val maxCoord = Word64.<< (0w1, Word.fromInt (minShift + 3 * depth))
      val begW = Word64.fromLargeInt (Int64.toLarge start)
      val endPos = if Int64.> (stop, start) then Int64.- (stop, Int64.fromInt 1) else start
      val endRaw = Word64.fromLargeInt (Int64.toLarge endPos)
    in
      if Word64.>= (begW, maxCoord) then []
      else
        let
          val endW = if Word64.>= (endRaw, maxCoord) then Word64.- (maxCoord, 0w1) else endRaw
          fun countTotal (l : int, total : IntInf.int) : unit =
            if l > depth then ()
            else
              let
                val s = Word.fromInt (minShift + 3 * (depth - l))
                val spanCnt = IntInf.+ (IntInf.- (Word64.toLargeInt (Word64.>> (endW, s)),
                                                  Word64.toLargeInt (Word64.>> (begW, s))),
                                        IntInf.fromInt 1)
                val total' = IntInf.+ (total, spanCnt)
              in
                if IntInf.> (total', maxReg2BinsOutput) then
                  failLimit ("REG2BINS_LIMIT",
                             "reg2bins output (" ^ IntInf.toString total' ^ ") exceeds maximum safe list size")
                else
                  countTotal (l + 1, total')
              end
          val () = countTotal (0, IntInf.fromInt 0)
          fun emitRange (k : Word64.word, k1 : Word64.word, acc : Word32.word list) =
            if Word64.> (k, k1) then acc
            else
              emitRange (Word64.+ (k, 0w1), k1,
                         Word32.fromLargeInt (Word64.toLargeInt k) :: acc)
          fun loop (l : int, acc : Word32.word list) =
            if l > depth then List.rev acc
            else
              let
                val s = Word.fromInt (minShift + 3 * (depth - l))
                val t = levelOffset l
                val k0 = Word64.+ (t, Word64.>> (begW, s))
                val k1 = Word64.+ (t, Word64.>> (endW, s))
              in
                loop (l + 1, emitRange (k0, k1, acc))
              end
        in
          loop (0, [])
        end
    end

  fun compareChunk (a : chunk, b : chunk) : order =
    case BioBgzf.compareVoffset (#start a, #start b) of
      EQUAL => BioBgzf.compareVoffset (#stop a, #stop b)
    | ord => ord

  fun mergeChunks (chunks : chunk list) : chunk list =
    let
      val nonEmpty =
        List.filter (fn c => BioBgzf.compareVoffset (#start c, #stop c) = LESS) chunks
      val sorted = Vector.foldr (op ::) [] (VectorSort.sort compareChunk (Vector.fromList nonEmpty))
      fun merge ([], acc) = List.rev acc
        | merge (c :: cs, []) = merge (cs, [c])
        | merge (c :: cs, prev :: rest) =
            if BioBgzf.compareVoffset (#start c, #stop prev) <> GREATER then
              let
                val newStop =
                  if BioBgzf.compareVoffset (#stop c, #stop prev) = GREATER then #stop c
                  else #stop prev
              in
                merge (cs, {start = #start prev, stop = newStop} :: rest)
              end
            else
              merge (cs, c :: prev :: rest)
    in
      merge (sorted, [])
    end

  (* ---- .fai Codecs ---- *)

  fun splitLinesCrlf (text : string) : string list =
    let
      val n = String.size text
      fun stripCr (s : string) : string =
        let val m = String.size s in
          if m > 0 andalso String.sub (s, m - 1) = #"\r" then
            String.substring (s, 0, m - 1)
          else s
        end
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          if start = n then List.rev acc
          else List.rev (stripCr (String.substring (text, start, n - start)) :: acc)
        else if String.sub (text, i) = #"\n" then
          loop (i + 1, i + 1, stripCr (String.substring (text, start, i - start)) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun splitTabs (line : string) : string list =
    let
      val n = String.size line
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (line, start, n - start) :: acc)
        else if String.sub (line, i) = #"\t" then
          loop (i + 1, i + 1, String.substring (line, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun allAsciiDigits (s : string, start : int) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      start < n andalso go start
    end

  fun parseNonNegInt (s : string, field : string, lineNo : int) : int =
    if not (allAsciiDigits (s, 0)) then
      failLine (BioError.Index, "INVALID_FAI_INT",
                "invalid non-negative integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
    else
      (case Int.fromString s of
         SOME v => v
       | NONE => failLine (BioError.Index, "INVALID_FAI_INT", "invalid integer for " ^ field, lineNo))
      handle Overflow =>
        failLine (BioError.Index, "FAI_INT_OVERFLOW", "integer overflow for " ^ field, lineNo)

  fun parseNonNegInt64 (s : string, field : string, lineNo : int) : Int64.int =
    if not (allAsciiDigits (s, 0)) then
      failLine (BioError.Index, "INVALID_FAI_INT64",
                "invalid non-negative 64-bit integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
    else
      (case Int64.fromString s of
         SOME v => v
       | NONE => failLine (BioError.Index, "INVALID_FAI_INT64", "invalid Int64 for " ^ field, lineNo))
      handle Overflow =>
        failLine (BioError.Index, "FAI_INT64_OVERFLOW", "Int64 overflow for " ^ field, lineNo)

  fun parseNonNegIntInf (s : string, field : string, lineNo : int) : IntInf.int =
    if not (allAsciiDigits (s, 0)) then
      failLine (BioError.Index, "INVALID_FAI_INTINF",
                "invalid non-negative integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
    else
      case IntInf.fromString s of
        SOME v => v
      | NONE => failLine (BioError.Index, "INVALID_FAI_INTINF", "invalid integer for " ^ field, lineNo)

  fun parseFai (text : string) : fai =
    let
      val lines = splitLinesCrlf text
      fun parseOne (line : string, lineNo : int) : fai_entry =
        if line = "" then
          failLine (BioError.Index, "EMPTY_FAI_LINE", "empty line in .fai index", lineNo)
        else
          case splitTabs line of
            [name, lenStr, offStr, lbStr, lbyStr] =>
              let
                val () =
                  if name = "" then
                    failLine (BioError.Index, "EMPTY_FAI_NAME", "empty contig name in .fai", lineNo)
                  else ()
                val length = parseNonNegInt64 (lenStr, "length", lineNo)
                val offset = parseNonNegIntInf (offStr, "offset", lineNo)
                val lineBases = parseNonNegInt (lbStr, "lineBases", lineNo)
                val lineBytes = parseNonNegInt (lbyStr, "lineBytes", lineNo)
                val () =
                  if Int64.> (length, Int64.fromInt 0) andalso lineBases <= 0 then
                    failLine (BioError.Index, "INVALID_FAI_LINEBASES",
                              "lineBases must be > 0 for non-empty contig '" ^ name ^ "'", lineNo)
                  else if lineBytes < lineBases then
                    failLine (BioError.Index, "INVALID_FAI_LINEBYTES",
                              "lineBytes (" ^ Int.toString lineBytes ^
                              ") < lineBases (" ^ Int.toString lineBases ^ ")", lineNo)
                  else if lineBases = 0 andalso lineBytes > 0 then
                    failLine (BioError.Index, "INVALID_FAI_LINEBYTES",
                              "lineBytes must be 0 when lineBases is 0", lineNo)
                  else ()
              in
                {name = name, length = length, offset = offset,
                 lineBases = lineBases, lineBytes = lineBytes}
              end
          | _ =>
              failLine (BioError.Index, "INVALID_FAI_COLUMNS",
                        "expected 5 tab-separated fields in .fai line", lineNo)
      fun loop ([], _, acc) = Vector.fromList (List.rev acc)
        | loop (l :: ls, lineNo, acc) = loop (ls, lineNo + 1, parseOne (l, lineNo) :: acc)
    in
      {entries = loop (lines, 1, [])}
    end

  fun formatFai ({entries} : fai) : string =
    let
      val n = Vector.length entries
      val cb = CharBuf.new (n * 48)
      fun pushOne i =
        if i >= n then ()
        else
          let val e = Vector.sub (entries, i) in
            CharBuf.pushString (cb, #name e);
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, Int64.toString (#length e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, IntInf.toString (#offset e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, Int.toString (#lineBases e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, Int.toString (#lineBytes e));
            CharBuf.pushChar (cb, #"\n");
            pushOne (i + 1)
          end
    in
      pushOne 0;
      CharBuf.toString cb
    end

  fun findFai ({entries} : fai, name : string) : fai_entry option =
    let
      val n = Vector.length entries
      fun go i =
        if i >= n then NONE
        else
          let val e = Vector.sub (entries, i) in
            if #name e = name then SOME e else go (i + 1)
          end
    in
      go 0
    end

  (* ---- Shared Binary Index Decoding / Encoding Helpers ---- *)

  fun readI32LE (r : ByteReader.t) : int * ByteReader.t =
    let
      val (w, r') = ByteReader.readU32LE r
      val i32 = Binary.word32ToInt32 w
    in
      (Int32.toInt i32, r')
    end

  fun readNonNegCount (r : ByteReader.t, label : string, minBytesPerItem : int,
                       maxAllowedOpt : int option) : int * ByteReader.t =
    let
      val (cnt, r') = readI32LE r
      val () =
        if cnt < 0 then
          failIndex ("NEGATIVE_COUNT", "negative " ^ label ^ " count: " ^ Int.toString cnt)
        else ()
      val () =
        case maxAllowedOpt of
          SOME m =>
            if cnt > m then
              failLimit ("INDEX_BIN_LIMIT",
                         label ^ " count (" ^ Int.toString cnt ^
                         ") exceeds maxIndexBins (" ^ Int.toString m ^ ")")
            else ()
        | NONE => ()
      val rem = IntInf.fromInt (ByteReader.remaining r')
      val needed = IntInf.* (IntInf.fromInt cnt, IntInf.fromInt minBytesPerItem)
      val () =
        if IntInf.> (needed, rem) then
          failIndex ("TRUNCATED_INDEX",
                     label ^ " count (" ^ Int.toString cnt ^ ") exceeds remaining index bytes")
        else ()
    in
      (cnt, r')
    end

  fun checkCumulativeBudget (lim : BioLimits.limits, totalBins : IntInf.int,
                             totalChunks : IntInf.int, totalIntvs : IntInf.int) : unit =
    case #maxIndexBins lim of
      NONE => ()
    | SOME m =>
        let val mInf = IntInf.fromInt m in
          if IntInf.> (totalBins, mInf) then
            failLimit ("INDEX_BIN_LIMIT",
                       "total index bins (" ^ IntInf.toString totalBins ^
                       ") exceeds maxIndexBins (" ^ Int.toString m ^ ")")
          else if IntInf.> (totalChunks, mInf) then
            failLimit ("INDEX_CHUNK_LIMIT",
                       "total index chunks (" ^ IntInf.toString totalChunks ^
                       ") exceeds maxIndexBins (" ^ Int.toString m ^ ")")
          else if IntInf.> (totalIntvs, mInf) then
            failLimit ("INDEX_INTV_LIMIT",
                       "total index linear offsets (" ^ IntInf.toString totalIntvs ^
                       ") exceeds maxIndexBins (" ^ Int.toString m ^ ")")
          else ()
        end

  fun readChunks (r : ByteReader.t, nChunk : int, checkOrder : bool) : chunk vector * ByteReader.t =
    let
      val arr = Array.array (nChunk, {start = BioBgzf.voffsetFromWord64 0w0,
                                      stop = BioBgzf.voffsetFromWord64 0w0})
      fun loop (i : int, cur : ByteReader.t) : ByteReader.t =
        if i >= nChunk then cur
        else
          let
            val (s, cur1) = ByteReader.readU64LE cur
            val (e, cur2) = ByteReader.readU64LE cur1
            val () =
              if checkOrder andalso Word64.> (s, e) then
                failIndex ("INVERTED_CHUNK",
                           "index chunk start virtual offset exceeds stop virtual offset")
              else ()
          in
            Array.update (arr, i, {start = BioBgzf.voffsetFromWord64 s,
                                   stop = BioBgzf.voffsetFromWord64 e});
            loop (i + 1, cur2)
          end
      val r' = loop (0, r)
    in
      (Array.vector arr, r')
    end

  fun readMetaFromChunks (chunks : chunk vector) : ref_meta =
    let
      val c0 = Vector.sub (chunks, 0)
      val c1 = Vector.sub (chunks, 1)
      val () =
        if BioBgzf.compareVoffset (#start c0, #stop c0) = GREATER then
          failIndex ("INVERTED_META_CHUNK",
                     "index metadata unmappedBegin exceeds unmappedEnd")
        else ()
    in
      {unmappedBegin = #start c0,
       unmappedEnd = #stop c0,
       mappedCount = BioBgzf.voffsetToWord64 (#start c1),
       unmappedCount = BioBgzf.voffsetToWord64 (#stop c1)}
    end

  fun decodeBaiStyleRefs (lim : BioLimits.limits, r : ByteReader.t, nRef : int,
                          pseudoBin : Word32.word) : ref_index vector * Word64.word option =
    let
      val maxOpt = #maxIndexBins lim
      val totalBins = ref (IntInf.fromInt 0)
      val totalChunks = ref (IntInf.fromInt 0)
      val totalIntvs = ref (IntInf.fromInt 0)
      fun readOneRef (cur : ByteReader.t) : ref_index * ByteReader.t =
        let
          val (nBin, cur1) = readNonNegCount (cur, "n_bin", 8, maxOpt)
          val binsRev = ref ([] : bin list)
          val metaRef = ref (NONE : ref_meta option)
          fun readBins (i : int, c : ByteReader.t) : ByteReader.t =
            if i >= nBin then c
            else
              let
                val (binId, c1) = ByteReader.readU32LE c
                val (nChunk, c2) = readNonNegCount (c1, "n_chunk", 16, maxOpt)
                val () = totalBins := IntInf.+ (!totalBins, IntInf.fromInt 1)
                val () = totalChunks := IntInf.+ (!totalChunks, IntInf.fromInt nChunk)
                val () = checkCumulativeBudget (lim, !totalBins, !totalChunks, !totalIntvs)
                val isMeta = binId = pseudoBin
                val (chunks, c3) = readChunks (c2, nChunk, not isMeta)
              in
                if isMeta then
                  (if nChunk <> 2 then
                     failIndex ("INVALID_META_BIN",
                                "index metadata pseudo-bin must have 2 chunks, got " ^ Int.toString nChunk)
                   else if Option.isSome (!metaRef) then
                     failIndex ("DUPLICATE_META_BIN", "duplicate index metadata pseudo-bin")
                   else
                     metaRef := SOME (readMetaFromChunks chunks))
                else
                  binsRev := {binId = binId, loffset = NONE, chunks = chunks} :: !binsRev;
                readBins (i + 1, c3)
              end
          val cur2 = readBins (0, cur1)
          val (nIntv, cur3) = readNonNegCount (cur2, "n_intv", 8, maxOpt)
          val () = totalIntvs := IntInf.+ (!totalIntvs, IntInf.fromInt nIntv)
          val () = checkCumulativeBudget (lim, !totalBins, !totalChunks, !totalIntvs)
          val linArr = Array.array (nIntv, BioBgzf.voffsetFromWord64 0w0)
          fun readLin (i : int, c : ByteReader.t) : ByteReader.t =
            if i >= nIntv then c
            else
              let val (off, c') = ByteReader.readU64LE c in
                Array.update (linArr, i, BioBgzf.voffsetFromWord64 off);
                readLin (i + 1, c')
              end
          val cur4 = readLin (0, cur3)
          val refIdx : ref_index = {
            bins = Vector.fromList (List.rev (!binsRev)),
            linearOffsets = Array.vector linArr,
            meta = !metaRef
          }
        in
          (refIdx, cur4)
        end
      val dummyRef : ref_index = {
        bins = Vector.fromList [],
        linearOffsets = Vector.fromList [],
        meta = NONE
      }
      val refsArr = Array.array (nRef, dummyRef)
      fun readAllRefs (i : int, cur : ByteReader.t) : ByteReader.t =
        if i >= nRef then cur
        else
          let val (ri, cur') = readOneRef cur in
            Array.update (refsArr, i, ri);
            readAllRefs (i + 1, cur')
          end
      val endReader = readAllRefs (0, r)
      val rem = ByteReader.remaining endReader
      val noCoord =
        if rem = 0 then NONE
        else if rem = 8 then
          let val (w, _) = ByteReader.readU64LE endReader in SOME w end
        else
          failIndex ("TRAILING_INDEX_BYTES",
                     "unexpected trailing bytes at end of index: " ^ Int.toString rem)
    in
      (Array.vector refsArr, noCoord)
    end

  fun pushI32LE (buf : ByteBuf.t, n : int) : unit =
    ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt n))

  fun encodeBaiStyleRefs (buf : ByteBuf.t, refs : ref_index vector,
                          noCoordUnmapped : Word64.word option, pseudoBin : Word32.word) : unit =
    let
      val nRef = Vector.length refs
      fun pushChunk (c : chunk) : unit =
        (ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#start c));
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#stop c)))
      fun pushBin (b : bin) : unit =
        let
          val nc = Vector.length (#chunks b)
          fun loop i = if i >= nc then () else (pushChunk (Vector.sub (#chunks b, i)); loop (i + 1))
        in
          ByteBuf.pushU32LE (buf, #binId b);
          pushI32LE (buf, nc);
          loop 0
        end
      fun pushMeta (m : ref_meta) : unit =
        (ByteBuf.pushU32LE (buf, pseudoBin);
         pushI32LE (buf, 2);
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#unmappedBegin m));
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#unmappedEnd m));
         ByteBuf.pushU64LEW (buf, #mappedCount m);
         ByteBuf.pushU64LEW (buf, #unmappedCount m))
      fun pushRef (r : ref_index) : unit =
        let
          val nb = Vector.length (#bins r)
          val hasMeta = Option.isSome (#meta r)
          val totalBins = nb + (if hasMeta then 1 else 0)
          fun loopBins i =
            if i >= nb then () else (pushBin (Vector.sub (#bins r, i)); loopBins (i + 1))
          val nLin = Vector.length (#linearOffsets r)
          fun loopLin i =
            if i >= nLin then ()
            else (ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (Vector.sub (#linearOffsets r, i)));
                  loopLin (i + 1))
        in
          pushI32LE (buf, totalBins);
          loopBins 0;
          (case #meta r of SOME m => pushMeta m | NONE => ());
          pushI32LE (buf, nLin);
          loopLin 0
        end
      fun loopRefs i =
        if i >= nRef then () else (pushRef (Vector.sub (refs, i)); loopRefs (i + 1))
    in
      loopRefs 0;
      case noCoordUnmapped of
        SOME w => ByteBuf.pushU64LEW (buf, w)
      | NONE => ()
    end

  (* ---- Fast Sorted-Bin Lookup & Linear-Offset Query ---- *)

  fun cmpBinId (a : bin, b : bin) : order = Word32.compare (#binId a, #binId b)

  fun findBinInSorted (bins : bin vector, target : Word32.word) : bin option =
    case BinarySearch.find (fn (b : bin, id : Word32.word) => Word32.compare (#binId b, id)) (bins, target) of
      SOME idx => SOME (Vector.sub (bins, idx))
    | NONE => NONE

  fun ensureSortedBins (bins : bin vector) : bin vector =
    if VectorSort.isSorted cmpBinId bins then bins
    else VectorSort.sort cmpBinId bins

  fun collectChunksForSpan (bins : bin vector, minShift : int, depth : int,
                            span : BioCoord.span, minOff : BioBgzf.voffset) : chunk list =
    let
      val {start, stop} = BioCoord.toZeroHalfOpen span
      val maxCoord = Word64.<< (0w1, Word.fromInt (minShift + 3 * depth))
      val begW = Word64.fromLargeInt (Int64.toLarge start)
      val endPos = if Int64.> (stop, start) then Int64.- (stop, Int64.fromInt 1) else start
      val endRaw = Word64.fromLargeInt (Int64.toLarge endPos)
      val nBins = Vector.length bins
    in
      if Word64.>= (begW, maxCoord) orelse nBins = 0 then []
      else
        let
          val endW = if Word64.>= (endRaw, maxCoord) then Word64.- (maxCoord, 0w1) else endRaw
          fun collectBinChunks (b : bin, acc : chunk list) : chunk list =
            let
              val cs = #chunks b
              val nc = Vector.length cs
              fun loop (i : int, a : chunk list) =
                if i >= nc then a
                else
                  let val c = Vector.sub (cs, i) in
                    if BioBgzf.compareVoffset (#stop c, minOff) = GREATER then
                      loop (i + 1, c :: a)
                    else
                      loop (i + 1, a)
                  end
            in
              loop (0, acc)
            end
          fun scanRange (idx : int, k1 : Word32.word, acc : chunk list) : chunk list =
            if idx >= nBins then acc
            else
              let val b = Vector.sub (bins, idx) in
                if Word32.> (#binId b, k1) then acc
                else scanRange (idx + 1, k1, collectBinChunks (b, acc))
              end
          fun levelLoop (l : int, acc : chunk list) : chunk list =
            if l > depth then acc
            else
              let
                val s = Word.fromInt (minShift + 3 * (depth - l))
                val t = levelOffset l
                val k0 = Word32.fromLargeInt (Word64.toLargeInt (Word64.+ (t, Word64.>> (begW, s))))
                val k1 = Word32.fromLargeInt (Word64.toLargeInt (Word64.+ (t, Word64.>> (endW, s))))
                val idx0 =
                  BinarySearch.lowerBound
                    (fn (b : bin, target : Word32.word) => Word32.compare (#binId b, target))
                    (bins, k0)
              in
                levelLoop (l + 1, scanRange (idx0, k1, acc))
              end
        in
          mergeChunks (levelLoop (0, []))
        end
    end

  fun queryBaiStyleRef (r : ref_index, span : BioCoord.span) : chunk list =
    let
      val {start, ...} = BioCoord.toZeroHalfOpen span
      val linShift = Word64.>> (Word64.fromLargeInt (Int64.toLarge start), 0w14)
      val nLin = Vector.length (#linearOffsets r)
      val minOff =
        if Word64.< (linShift, Word64.fromInt nLin) then
          Vector.sub (#linearOffsets r, Word64.toInt linShift)
        else
          BioBgzf.voffsetFromWord64 0w0
      val bins = ensureSortedBins (#bins r)
    in
      collectChunksForSpan (bins, 14, 5, span, minOff)
    end

  (* ---- .bai Codecs & Queries ---- *)

  val baiPseudoBin : Word32.word = 0wx924A : Word32.word

  fun decodeBai (lim : BioLimits.limits) (bytes : Word8Vector.vector) : bai =
    let
      val () = BioLimits.validate lim
      val r0 = ByteReader.fromVector bytes
      val (magic, r1) = ByteReader.readBytes (r0, 4)
      val () =
        if magic <> Byte.stringToBytes "BAI\001" then
          failIndex ("BAD_BAI_MAGIC", "invalid .bai magic header (expected BAI\\1)")
        else ()
      val (nRef, r2) = readNonNegCount (r1, "n_ref", 8, #maxIndexBins lim)
      val (refs, noCoord) = decodeBaiStyleRefs (lim, r2, nRef, baiPseudoBin)
    in
      {refs = refs, noCoordUnmapped = noCoord}
    end
    handle exn => wrapExn exn

  fun encodeBai ({refs, noCoordUnmapped} : bai) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
    in
      ByteBuf.pushString (buf, "BAI\001");
      pushI32LE (buf, Vector.length refs);
      encodeBaiStyleRefs (buf, refs, noCoordUnmapped, baiPseudoBin);
      ByteBuf.toVector buf
    end

  fun queryBai ({refs, ...} : bai, refId : int, span : BioCoord.span) : chunk list =
    if refId < 0 orelse refId >= Vector.length refs then []
    else queryBaiStyleRef (Vector.sub (refs, refId), span)

  (* ---- .csi Codecs & Queries ---- *)

  fun decodeCsi (lim : BioLimits.limits) (bytes : Word8Vector.vector) : csi =
    let
      val () = BioLimits.validate lim
      val raw = BioBgzf.decompress lim bytes
      val r0 = ByteReader.fromVector raw
      val (magic, r1) = ByteReader.readBytes (r0, 4)
      val () =
        if magic <> Byte.stringToBytes "CSI\001" then
          failIndex ("BAD_CSI_MAGIC", "invalid .csi magic header (expected CSI\\1)")
        else ()
      val (minShift, r2) = readI32LE r1
      val (depth, r3) = readI32LE r2
      val () =
        if minShift < 0 orelse depth < 0 orelse depth > 10 orelse minShift + 3 * depth > 62 then
          failIndex ("INVALID_CSI_PARAMS",
                     "invalid CSI parameters minShift=" ^ Int.toString minShift ^
                     ", depth=" ^ Int.toString depth)
        else ()
      val (lAux, r4) = readI32LE r3
      val () =
        if lAux < 0 then
          failIndex ("NEGATIVE_CSI_AUX", "negative CSI l_aux: " ^ Int.toString lAux)
        else ()
      val () =
        case #maxHeaderBytes lim of
          SOME m =>
            if IntInf.> (IntInf.fromInt lAux, m) then
              failLimit ("CSI_AUX_LIMIT", "CSI auxiliary header exceeds maxHeaderBytes")
            else ()
        | NONE => ()
      val () =
        if lAux > ByteReader.remaining r4 then
          failIndex ("TRUNCATED_CSI_AUX", "CSI l_aux exceeds remaining bytes")
        else ()
      val (aux, r5) = ByteReader.readBytes (r4, lAux)
      val (nRef, r6) = readNonNegCount (r5, "n_ref", 4, #maxIndexBins lim)
      val pseudoBin = pseudoBinForDepth depth
      val maxOpt = #maxIndexBins lim
      val totalBins = ref (IntInf.fromInt 0)
      val totalChunks = ref (IntInf.fromInt 0)
      val zeroInf = IntInf.fromInt 0
      fun readOneRef (cur : ByteReader.t) : ref_index * ByteReader.t =
        let
          val (nBin, cur1) = readNonNegCount (cur, "n_bin", 16, maxOpt)
          val binsRev = ref ([] : bin list)
          val metaRef = ref (NONE : ref_meta option)
          fun readBins (i : int, c : ByteReader.t) : ByteReader.t =
            if i >= nBin then c
            else
              let
                val (binId, c1) = ByteReader.readU32LE c
                val (loffW, c2) = ByteReader.readU64LE c1
                val (nChunk, c3) = readNonNegCount (c2, "n_chunk", 16, maxOpt)
                val () = totalBins := IntInf.+ (!totalBins, IntInf.fromInt 1)
                val () = totalChunks := IntInf.+ (!totalChunks, IntInf.fromInt nChunk)
                val () = checkCumulativeBudget (lim, !totalBins, !totalChunks, zeroInf)
                val isMeta = binId = pseudoBin
                val (chunks, c4) = readChunks (c3, nChunk, not isMeta)
              in
                if isMeta then
                  (if nChunk <> 2 then
                     failIndex ("INVALID_META_BIN",
                                "CSI metadata pseudo-bin must have 2 chunks, got " ^ Int.toString nChunk)
                   else if Option.isSome (!metaRef) then
                     failIndex ("DUPLICATE_META_BIN", "duplicate CSI metadata pseudo-bin")
                   else
                     metaRef := SOME (readMetaFromChunks chunks))
                else
                  binsRev := {binId = binId,
                              loffset = SOME (BioBgzf.voffsetFromWord64 loffW),
                              chunks = chunks} :: !binsRev;
                readBins (i + 1, c4)
              end
          val cur2 = readBins (0, cur1)
          val refIdx : ref_index = {
            bins = Vector.fromList (List.rev (!binsRev)),
            linearOffsets = Vector.fromList [],
            meta = !metaRef
          }
        in
          (refIdx, cur2)
        end
      val dummyRef : ref_index = {
        bins = Vector.fromList [],
        linearOffsets = Vector.fromList [],
        meta = NONE
      }
      val refsArr = Array.array (nRef, dummyRef)
      fun readAllRefs (i : int, cur : ByteReader.t) : ByteReader.t =
        if i >= nRef then cur
        else
          let val (ri, cur') = readOneRef cur in
            Array.update (refsArr, i, ri);
            readAllRefs (i + 1, cur')
          end
      val endReader = readAllRefs (0, r6)
      val rem = ByteReader.remaining endReader
      val noCoord =
        if rem = 0 then NONE
        else if rem = 8 then
          let val (w, _) = ByteReader.readU64LE endReader in SOME w end
        else
          failIndex ("TRAILING_CSI_BYTES",
                     "unexpected trailing bytes at end of .csi: " ^ Int.toString rem)
    in
      {minShift = minShift,
       depth = depth,
       aux = aux,
       refs = Array.vector refsArr,
       noCoordUnmapped = noCoord}
    end
    handle exn => wrapExn exn

  fun encodeCsi ({minShift, depth, aux, refs, noCoordUnmapped} : csi) : Word8Vector.vector =
    let
      val () = validateBinParams (minShift, depth)
      val pseudoBin = pseudoBinForDepth depth
      val buf = ByteBuf.new 256
      fun pushChunk (c : chunk) : unit =
        (ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#start c));
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#stop c)))
      fun pushBin (b : bin) : unit =
        let
          val nc = Vector.length (#chunks b)
          val loff = case #loffset b of SOME v => BioBgzf.voffsetToWord64 v | NONE => 0w0
          fun loop i = if i >= nc then () else (pushChunk (Vector.sub (#chunks b, i)); loop (i + 1))
        in
          ByteBuf.pushU32LE (buf, #binId b);
          ByteBuf.pushU64LEW (buf, loff);
          pushI32LE (buf, nc);
          loop 0
        end
      fun pushMeta (m : ref_meta) : unit =
        (ByteBuf.pushU32LE (buf, pseudoBin);
         ByteBuf.pushU64LEW (buf, 0w0);
         pushI32LE (buf, 2);
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#unmappedBegin m));
         ByteBuf.pushU64LEW (buf, BioBgzf.voffsetToWord64 (#unmappedEnd m));
         ByteBuf.pushU64LEW (buf, #mappedCount m);
         ByteBuf.pushU64LEW (buf, #unmappedCount m))
      fun pushRef (r : ref_index) : unit =
        let
          val nb = Vector.length (#bins r)
          val hasMeta = Option.isSome (#meta r)
          val totalBins = nb + (if hasMeta then 1 else 0)
          fun loopBins i =
            if i >= nb then () else (pushBin (Vector.sub (#bins r, i)); loopBins (i + 1))
        in
          pushI32LE (buf, totalBins);
          loopBins 0;
          case #meta r of SOME m => pushMeta m | NONE => ()
        end
      val nRef = Vector.length refs
      fun loopRefs i =
        if i >= nRef then () else (pushRef (Vector.sub (refs, i)); loopRefs (i + 1))
    in
      ByteBuf.pushString (buf, "CSI\001");
      pushI32LE (buf, minShift);
      pushI32LE (buf, depth);
      pushI32LE (buf, Word8Vector.length aux);
      ByteBuf.pushBytes (buf, aux);
      pushI32LE (buf, nRef);
      loopRefs 0;
      (case noCoordUnmapped of
         SOME w => ByteBuf.pushU64LEW (buf, w)
       | NONE => ());
      BioBgzf.compress Deflate.Default (ByteBuf.toVector buf)
    end

  fun queryCsi ({minShift, depth, refs, ...} : csi, refId : int, span : BioCoord.span) : chunk list =
    let
      val () = validateBinParams (minShift, depth)
    in
      if refId < 0 orelse refId >= Vector.length refs then []
      else
        let
        val r = Vector.sub (refs, refId)
        val bins = ensureSortedBins (#bins r)
        val {start, ...} = BioCoord.toZeroHalfOpen span
        val begW = Word64.fromLargeInt (Int64.toLarge start)
        val maxCoord = Word64.<< (0w1, Word.fromInt (minShift + 3 * depth))
        val minOff =
          if Word64.>= (begW, maxCoord) then
            BioBgzf.voffsetFromWord64 0w0
          else
            let
              fun findMinLoff (l : int) : BioBgzf.voffset =
                if l < 0 then BioBgzf.voffsetFromWord64 0w0
                else
                  let
                    val s = Word.fromInt (minShift + 3 * (depth - l))
                    val bid = Word32.fromLargeInt (Word64.toLargeInt (
                      Word64.+ (levelOffset l, Word64.>> (begW, s))))
                  in
                    case findBinInSorted (bins, bid) of
                      SOME b =>
                        (case #loffset b of
                           SOME v => v
                         | NONE => findMinLoff (l - 1))
                    | NONE => findMinLoff (l - 1)
                  end
            in
              findMinLoff depth
            end
        in
          collectChunksForSpan (bins, minShift, depth, span, minOff)
        end
    end

  (* ---- .tbi Codecs & Queries ---- *)

  fun parseNulStrings (vec : Word8Vector.vector, nRef : int) : string vector =
    let
      val len = Word8Vector.length vec
    in
      if nRef = 0 then
        if len = 0 then Vector.fromList []
        else failIndex ("INVALID_TBI_NAMES", "expected empty l_nm for n_ref = 0")
      else
        let
          fun loop (start : int, i : int, acc : string list) =
            if i >= len then
              if start < len then
                failIndex ("INVALID_TBI_NAMES", "unterminated sequence name in .tbi")
              else
                List.rev acc
            else if Word8Vector.sub (vec, i) = 0w0 then
              let
                val name = Byte.unpackStringVec (Word8VectorSlice.slice (vec, start, SOME (i - start)))
              in
                loop (i + 1, i + 1, name :: acc)
              end
            else
              loop (start, i + 1, acc)
          val names = loop (0, 0, [])
        in
          if List.length names <> nRef then
            failIndex ("INVALID_TBI_NAMES",
                       ".tbi sequence name count (" ^ Int.toString (List.length names) ^
                       ") <> n_ref (" ^ Int.toString nRef ^ ")")
          else
            Vector.fromList names
        end
    end

  fun decodeTbi (lim : BioLimits.limits) (bytes : Word8Vector.vector) : tbi =
    let
      val () = BioLimits.validate lim
      val raw = BioBgzf.decompress lim bytes
      val r0 = ByteReader.fromVector raw
      val (magic, r1) = ByteReader.readBytes (r0, 4)
      val () =
        if magic <> Byte.stringToBytes "TBI\001" then
          failIndex ("BAD_TBI_MAGIC", "invalid .tbi magic header (expected TBI\\1)")
        else ()
      val (nRef, r2) = readNonNegCount (r1, "n_ref", 8, #maxIndexBins lim)
      val (fmtInt, r3) = readI32LE r2
      val () =
        if fmtInt < 0 then
          failIndex ("INVALID_TBI_FORMAT", "negative .tbi format code " ^ Int.toString fmtInt)
        else ()
      val fmtFlags = fmtInt div 65536
      val () =
        if fmtFlags <> 0 andalso fmtFlags <> 1 then
          failIndex ("INVALID_TBI_FORMAT", "unsupported .tbi format flags in " ^ Int.toString fmtInt)
        else ()
      val zeroBased = fmtFlags = 1
      val fmtBase = fmtInt mod 65536
      val format =
        case fmtBase of
          0 => TbiGeneric
        | 1 => TbiSam
        | 2 => TbiVcf
        | _ => failIndex ("INVALID_TBI_FORMAT", "unsupported .tbi format code " ^ Int.toString fmtBase)
      val (seqCol, r4) = readI32LE r3
      val (begCol, r5) = readI32LE r4
      val (endCol, r6) = readI32LE r5
      val () =
        if seqCol <= 0 orelse begCol <= 0 orelse endCol < 0 then
          failIndex ("INVALID_TBI_COLS",
                     "invalid .tbi column indices (" ^ Int.toString seqCol ^ "," ^
                     Int.toString begCol ^ "," ^ Int.toString endCol ^ ")")
        else ()
      val (metaInt, r7) = readI32LE r6
      val () =
        if metaInt < 0 orelse metaInt > 255 then
          failIndex ("INVALID_TBI_META_CHAR", "invalid .tbi meta char code " ^ Int.toString metaInt)
        else ()
      val metaChar = Char.chr metaInt
      val (skipLines, r8) = readI32LE r7
      val () =
        if skipLines < 0 then
          failIndex ("INVALID_TBI_SKIP", "negative .tbi skipLines " ^ Int.toString skipLines)
        else ()
      val (lNm, r9) = readI32LE r8
      val () =
        if lNm < 0 then
          failIndex ("NEGATIVE_TBI_LNM", "negative .tbi l_nm " ^ Int.toString lNm)
        else ()
      val () =
        case #maxHeaderBytes lim of
          SOME m =>
            if IntInf.> (IntInf.fromInt lNm, m) then
              failLimit ("TBI_NAMES_LIMIT", ".tbi sequence names exceed maxHeaderBytes")
            else ()
        | NONE => ()
      val () =
        if lNm > ByteReader.remaining r9 then
          failIndex ("TRUNCATED_TBI_NAMES", ".tbi l_nm exceeds remaining bytes")
        else ()
      val (namesVec, r10) = ByteReader.readBytes (r9, lNm)
      val names = parseNulStrings (namesVec, nRef)
      val (refs, noCoord) = decodeBaiStyleRefs (lim, r10, nRef, baiPseudoBin)
    in
      {format = format,
       zeroBasedHalfOpen = zeroBased,
       seqCol = seqCol,
       begCol = begCol,
       endCol = endCol,
       metaChar = metaChar,
       skipLines = skipLines,
       names = names,
       refs = refs,
       noCoordUnmapped = noCoord}
    end
    handle exn => wrapExn exn

  fun encodeTbi (idx : tbi) : Word8Vector.vector =
    let
      val nRef = Vector.length (#refs idx)
      val () =
        if Vector.length (#names idx) <> nRef then
          failArg ("TBI_NAME_REF_MISMATCH",
                   ".tbi names length <> refs length")
        else ()
      val fmtBase =
        case #format idx of
          TbiGeneric => 0
        | TbiSam => 1
        | TbiVcf => 2
      val fmtInt = fmtBase + (if #zeroBasedHalfOpen idx then 65536 else 0)
      val namesBuf = ByteBuf.new 128
      fun pushNames i =
        if i >= nRef then ()
        else
          let
            val nm = Vector.sub (#names idx, i)
            val () =
              if CharVector.exists (fn c => c = #"\000") nm then
                failArg ("INVALID_TBI_NAME", ".tbi sequence name must not contain NUL byte")
              else ()
          in
            ByteBuf.pushString (namesBuf, nm);
            ByteBuf.pushByte (namesBuf, 0w0);
            pushNames (i + 1)
          end
      val () = pushNames 0
      val namesBytes = ByteBuf.toVector namesBuf
      val buf = ByteBuf.new 256
    in
      ByteBuf.pushString (buf, "TBI\001");
      pushI32LE (buf, nRef);
      pushI32LE (buf, fmtInt);
      pushI32LE (buf, #seqCol idx);
      pushI32LE (buf, #begCol idx);
      pushI32LE (buf, #endCol idx);
      pushI32LE (buf, Char.ord (#metaChar idx));
      pushI32LE (buf, #skipLines idx);
      pushI32LE (buf, Word8Vector.length namesBytes);
      ByteBuf.pushBytes (buf, namesBytes);
      encodeBaiStyleRefs (buf, #refs idx, #noCoordUnmapped idx, baiPseudoBin);
      BioBgzf.compress Deflate.Default (ByteBuf.toVector buf)
    end

  fun queryTbi ({names, refs, ...} : tbi, chrom : string, span : BioCoord.span) : chunk list =
    let
      val n = Int.min (Vector.length names, Vector.length refs)
      fun findRef i =
        if i >= n then NONE
        else if Vector.sub (names, i) = chrom then SOME i
        else findRef (i + 1)
    in
      case findRef 0 of
        NONE => []
      | SOME refId => queryBaiStyleRef (Vector.sub (refs, refId), span)
    end

  (* ---- .crai Codecs & Queries ---- *)

  fun parseAsciiSignedInt (s : string, field : string, lineNo : int) : int =
    let
      val n = String.size s
      val (neg, start) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else (false, 0)
    in
      if not (allAsciiDigits (s, start)) then
        failLine (BioError.Index, "INVALID_CRAI_INT",
                  "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
      else
        let
          val magStr = String.extract (s, start, NONE)
          val mag =
            (case Int.fromString magStr of
               SOME v => v
             | NONE => failLine (BioError.Index, "INVALID_CRAI_INT",
                                 "invalid integer for " ^ field, lineNo))
            handle Overflow =>
              failLine (BioError.Index, "CRAI_INT_OVERFLOW",
                        "integer overflow for " ^ field, lineNo)
        in
          if neg then ~mag else mag
        end
    end

  fun parseCraiInt64 (s : string, field : string, lineNo : int) : Int64.int =
    if not (allAsciiDigits (s, 0)) then
      failLine (BioError.Index, "INVALID_CRAI_INT64",
                "invalid non-negative integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
    else
      (case Int64.fromString s of
         SOME v => v
       | NONE => failLine (BioError.Index, "INVALID_CRAI_INT64", "invalid Int64 for " ^ field, lineNo))
      handle Overflow =>
        failLine (BioError.Index, "CRAI_INT64_OVERFLOW", "Int64 overflow for " ^ field, lineNo)

  fun parseCraiIntInf (s : string, field : string, lineNo : int) : IntInf.int =
    if not (allAsciiDigits (s, 0)) then
      failLine (BioError.Index, "INVALID_CRAI_INTINF",
                "invalid non-negative integer for " ^ field ^ ": '" ^ s ^ "'", lineNo)
    else
      case IntInf.fromString s of
        SOME v => v
      | NONE => failLine (BioError.Index, "INVALID_CRAI_INTINF", "invalid integer for " ^ field, lineNo)

  fun decodeCrai (lim : BioLimits.limits) (bytes : Word8Vector.vector) : crai =
    let
      val () = BioLimits.validate lim
      val src = ByteSource.fromBytes bytes
      val ar = BioBgzf.openAutoReader lim src
      val maxEntries = #maxIndexBins lim
      val dummy : crai_entry = {
        refId = 0,
        alignStart = Int64.fromInt 0,
        alignSpan = Int64.fromInt 0,
        containerOffset = IntInf.fromInt 0,
        sliceOffset = IntInf.fromInt 0,
        sliceLength = IntInf.fromInt 0
      }
      val arr = DynArray.new (16, dummy)
      fun parseLine (line : string, lineNo : int) : crai_entry =
        if line = "" then
          failLine (BioError.Index, "EMPTY_CRAI_LINE", "empty line in .crai index", lineNo)
        else
          case splitTabs line of
            [refStr, startStr, spanStr, coffStr, soffStr, slenStr] =>
              {refId = parseAsciiSignedInt (refStr, "refId", lineNo),
               alignStart = parseCraiInt64 (startStr, "alignStart", lineNo),
               alignSpan = parseCraiInt64 (spanStr, "alignSpan", lineNo),
               containerOffset = parseCraiIntInf (coffStr, "containerOffset", lineNo),
               sliceOffset = parseCraiIntInf (soffStr, "sliceOffset", lineNo),
               sliceLength = parseCraiIntInf (slenStr, "sliceLength", lineNo)}
          | _ =>
              failLine (BioError.Index, "INVALID_CRAI_COLUMNS",
                        "expected 6 tab-separated fields in .crai line", lineNo)
      fun loop (lineNo : int) : unit =
        case BioBgzf.autoReadLine ar of
          NONE => ()
        | SOME line =>
            (case maxEntries of
               SOME m =>
                 if DynArray.length arr >= m then
                   failLimit ("CRAI_BIN_LIMIT",
                              ".crai entry count exceeds maxIndexBins (" ^ Int.toString m ^ ")")
                 else ()
             | NONE => ();
             DynArray.push (arr, parseLine (line, lineNo));
             loop (lineNo + 1))
    in
      ((loop 1; BioBgzf.autoClose ar; {entries = DynArray.toVector arr})
       handle exn => (BioBgzf.autoClose ar; raise exn))
    end

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatAsciiInt (n : int) : string = tildeToMinus (Int.toString n)

  fun formatAsciiInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)

  fun formatAsciiIntInf (n : IntInf.int) : string = tildeToMinus (IntInf.toString n)

  fun encodeCrai ({entries} : crai) : Word8Vector.vector =
    let
      val n = Vector.length entries
      val cb = CharBuf.new (n * 48)
      fun pushOne i =
        if i >= n then ()
        else
          let val e = Vector.sub (entries, i) in
            CharBuf.pushString (cb, formatAsciiInt (#refId e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, formatAsciiInt64 (#alignStart e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, formatAsciiInt64 (#alignSpan e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, formatAsciiIntInf (#containerOffset e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, formatAsciiIntInf (#sliceOffset e));
            CharBuf.pushChar (cb, #"\t");
            CharBuf.pushString (cb, formatAsciiIntInf (#sliceLength e));
            CharBuf.pushChar (cb, #"\n");
            pushOne (i + 1)
          end
      val () = pushOne 0
      val raw = Byte.stringToBytes (CharBuf.toString cb)
    in
      Gzip.compress Deflate.Default raw
    end

  fun queryCrai ({entries} : crai, refId : int, span : BioCoord.span) : crai_entry list =
    let
      val {start, stop} = BioCoord.toZeroHalfOpen span
      val zero64 = Int64.fromInt 0
      val one64 = Int64.fromInt 1
      fun entryMatches (e : crai_entry) : bool =
        if refId < 0 then
          #refId e = refId
        else if #refId e = ~2 then
          true
        else if #refId e <> refId then
          false
        else if Int64.< (#alignStart e, one64) orelse Int64.<= (#alignSpan e, zero64) then
          false
        else
          let
            val startInf = Int64.toLarge start
            val stopInf = Int64.toLarge stop
            val sBeg = IntInf.- (Int64.toLarge (#alignStart e), IntInf.fromInt 1)
            val sEnd = IntInf.+ (sBeg, Int64.toLarge (#alignSpan e))
          in
            if start = stop then
              IntInf.<= (sBeg, startInf) andalso IntInf.< (startInf, sEnd)
            else
              IntInf.< (sBeg, stopInf) andalso IntInf.< (startInf, sEnd)
          end
      val n = Vector.length entries
      fun loop (i : int, acc : crai_entry list) =
        if i >= n then List.rev acc
        else
          let val e = Vector.sub (entries, i) in
            if entryMatches e then loop (i + 1, e :: acc)
            else loop (i + 1, acc)
          end
    in
      loop (0, [])
    end
end
