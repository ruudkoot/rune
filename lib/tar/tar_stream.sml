(* Constant-memory non-seeking TAR streaming writer and 1-byte-chunk-invariant
   pull reader supporting all dialects, sparse files, and outer compressions.

   Implements: TAR_STREAM *)
structure TarStream :> TAR_STREAM =
struct
  fun raiseErr (kind, entry, offset, msg) =
    raise Tar.TarError {kind = kind, entry = entry, offset = offset, message = msg}

  fun mapEx (entryOpt, offOpt) ex =
    case ex of
      Tar.TarError _ => raise ex
    | TarFormat.FormatError {kind, message} =>
        let
          val k =
            case kind of
              "Truncated" => Tar.Truncated
            | "CorruptHeader" => Tar.CorruptHeader
            | "CorruptPax" => Tar.CorruptPax
            | "CorruptSparse" => Tar.CorruptSparse
            | "HeaderLimitExceeded" => Tar.HeaderLimitExceeded
            | "UnsupportedFeature" => Tar.UnsupportedFeature message
            | _ => Tar.CorruptHeader
        in
          raiseErr (k, entryOpt, offOpt, message)
        end
    | Deflate.CompressError {code, message, ...} =>
        let
          val k =
            if code = "OUTPUT-LIMIT" then Tar.OutputLimitExceeded
            else if code = "LZMA-DICT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZ4-BLOCK-LIMIT" then
              Tar.DictLimitExceeded
            else if code = "TRUNCATED" then Tar.Truncated
            else if String.isSubstring "CRC" code orelse String.isSubstring "CHECK" code orelse String.isSubstring "ISIZE" code then
              Tar.ChecksumMismatch
            else Tar.CorruptHeader
        in
          raiseErr (k, entryOpt, offOpt, code ^ ": " ^ message)
        end
    | IO.Io {name, function, ...} =>
        raiseErr (Tar.IoError, entryOpt, offOpt, "I/O error in " ^ function ^ " (" ^ name ^ ")")
    | OS.SysErr (msg, _) =>
        raiseErr (Tar.IoError, entryOpt, offOpt, msg)
    | _ => raise ex

  val zero512 : Word8Vector.vector = Word8Vector.tabulate (512, fn _ => 0w0)
  val zero64K : Word8Vector.vector = Word8Vector.tabulate (65536, fn _ => 0w0)

  (* ---- Streaming Writer ---- *)

  type writer = {
    opts : Tar.write_options,
    sink : ByteSink.sink,
    enc : TarCodec.encoder,
    openEntry : bool ref,
    finished : bool ref
  }

  type entry_writer = {
    writer : writer,
    name : string,
    expectedSize : IntInf.int,
    written : IntInf.int ref,
    closed : bool ref
  }

  fun newWriter (opts : Tar.write_options) (sink : ByteSink.sink) : writer =
    {opts = opts,
     sink = sink,
     enc = TarCodec.newEncoder (#compression opts),
     openEntry = ref false,
     finished = ref false}

  fun writeToFile opts path =
    newWriter opts (ByteSink.toFile path handle ex => mapEx (NONE, NONE) ex)

  fun writeToOutstream opts outs =
    newWriter opts (ByteSink.toOutstream outs)

  fun writeToBytes opts =
    let
      val (sink, finish) = ByteSink.toBytes ()
    in
      (newWriter opts sink, finish)
    end

  fun emitSlice (w : writer, sl : Word8VectorSlice.slice) : unit =
    if Word8VectorSlice.length sl = 0 then ()
    else
      let val c = TarCodec.encodeChunk (#enc w, sl)
      in if Word8Vector.length c > 0 then ByteSink.writeBytes (#sink w, c) else () end

  fun emitVec (w : writer, v : Word8Vector.vector) : unit =
    emitSlice (w, Word8VectorSlice.full v)

  fun emitPad (w : writer, written : IntInf.int) : unit =
    let
      val rem = IntInf.toInt (IntInf.mod (written, IntInf.fromInt 512))
    in
      if rem <> 0 then
        emitSlice (w, Word8VectorSlice.slice (zero512, 0, SOME (512 - rem)))
      else ()
    end

  fun canonicalMode (et : TarFormat.entry_type) : Word32.word =
    case et of
      TarFormat.TypeDirectory => 0wx01ED
    | TarFormat.TypeSymlink => 0wx01FF
    | _ => 0wx01A4

  fun makeFmtHeader (opts : Tar.write_options, eh : Tar.entry_header, physSize : IntInf.int, logSize : IntInf.int,
                     sp : TarFormat.sparse_entry list option) : TarFormat.header =
    let
      val repro = #reproducible opts
      val fmt = if repro then TarFormat.FormatPax else #format opts
      val mtime =
        case #fixedTime opts of
          SOME t => t
        | NONE =>
            if repro then DateTime.unixEpochInstant
            else (case #mtime eh of SOME t => t | NONE => DateTime.unixEpochInstant)
      val mode =
        if repro then canonicalMode (#entryType eh)
        else (case #mode eh of SOME m => m | NONE => canonicalMode (#entryType eh))
      val uid = if repro then IntInf.fromInt 0 else (case #uid eh of SOME u => u | NONE => IntInf.fromInt 0)
      val gid = if repro then IntInf.fromInt 0 else (case #gid eh of SOME g => g | NONE => IntInf.fromInt 0)
    in
      {format = fmt,
       entryType = #entryType eh,
       name = #name eh,
       linkName = #linkName eh,
       mode = mode,
       uid = uid,
       gid = gid,
       uname = if repro then "" else #uname eh,
       gname = if repro then "" else #gname eh,
       size = logSize,
       physicalSize = physSize,
       mtime = mtime,
       atime = if repro then NONE else #atime eh,
       ctime = if repro then NONE else #ctime eh,
       devMajor = #devMajor eh,
       devMinor = #devMinor eh,
       sparseMap = sp,
       xattrs = #xattrs eh,
       paxRecords = #paxRecords eh}
    end

  fun checkWriterReady (w : writer) : unit =
    if !(#finished w) then
      raiseErr (Tar.IoError, NONE, NONE, "TAR streaming writer already finished")
    else if !(#openEntry w) then
      raiseErr (Tar.IoError, NONE, NONE, "previous TAR streaming entry is still open")
    else ()

  fun beginEntry (w : writer) (eh : Tar.entry_header, size : IntInf.int) : entry_writer =
    let
      val () = checkWriterReady w
      val () =
        if IntInf.< (size, IntInf.fromInt 0) then
          raiseErr (Tar.SizeMismatch, SOME (#name eh), NONE, "negative TAR entry size")
        else ()
      val hasData = TarFormat.hasPayloadData (#entryType eh)
      val effSize = if hasData then size else IntInf.fromInt 0
      val fmt = if #reproducible (#opts w) then TarFormat.FormatPax else #format (#opts w)
      val fh = makeFmtHeader (#opts w, eh, effSize, effSize, NONE)
      val hdrBytes =
        TarFormat.encodeHeaderBlocks {format = fmt, header = fh}
        handle ex => mapEx (SOME (#name eh), NONE) ex
      val () = emitVec (w, hdrBytes)
      val () = #openEntry w := true
    in
      {writer = w,
       name = #name eh,
       expectedSize = effSize,
       written = ref (IntInf.fromInt 0),
       closed = ref false}
    end

  fun writeChunk (ew : entry_writer, sl : Word8VectorSlice.slice) : unit =
    if !(#closed ew) then
      raiseErr (Tar.IoError, SOME (#name ew), NONE, "TAR entry writer already closed")
    else
      let
        val n = Word8VectorSlice.length sl
        val nextW = IntInf.+ (!(#written ew), IntInf.fromInt n)
      in
        if IntInf.> (nextW, #expectedSize ew) then
          raiseErr (Tar.SizeMismatch, SOME (#name ew), NONE, "wrote more bytes than declared TAR entry size")
        else
          (#written ew := nextW;
           emitSlice (#writer ew, sl))
      end

  fun endEntry (ew : entry_writer) : unit =
    if !(#closed ew) then ()
    else
      let
        val () = #closed ew := true
        val () = #openEntry (#writer ew) := false
      in
        if !(#written ew) <> #expectedSize ew then
          raiseErr (Tar.SizeMismatch, SOME (#name ew), NONE, "wrote fewer bytes than declared TAR entry size")
        else
          emitPad (#writer ew, #expectedSize ew)
      end

  fun addEntry (w : writer) (eh : Tar.entry_header, data : Word8Vector.vector) : unit =
    let
      val sz =
        if TarFormat.hasPayloadData (#entryType eh) then IntInf.fromInt (Word8Vector.length data)
        else IntInf.fromInt 0
      val ew = beginEntry w (eh, sz)
      val () =
        if IntInf.> (sz, IntInf.fromInt 0) then writeChunk (ew, Word8VectorSlice.full data) else ()
    in
      endEntry ew
    end

  fun normalizeSparseRegions (realSize : IntInf.int,
                              regions : {offset : IntInf.int, data : Word8Vector.vector} list)
      : (TarFormat.sparse_entry * Word8Vector.vector) list =
    let
      val rawSpans =
        List.map (fn {offset, data} => {offset = offset, length = IntInf.fromInt (Word8Vector.length data)}) regions
      val rawDataBytes =
        List.foldl (fn ({data, ...}, acc) => IntInf.+ (acc, IntInf.fromInt (Word8Vector.length data)))
                   (IntInf.fromInt 0) regions
      val () =
        TarFormat.validateSparseMap {
          entries = rawSpans, realSize = realSize, physicalSize = rawDataBytes, maxEntries = 1000000
        }
      (* Align regions to 512-byte boundaries (merging overlapping aligned blocks) for GNU tar PAX 1.0 interop. *)
      val nonEmpty = List.filter (fn {data, ...} => Word8Vector.length data > 0) regions
      fun alignDown x = IntInf.* (IntInf.div (x, IntInf.fromInt 512), IntInf.fromInt 512)
      fun alignUp x =
        let val up = TarFormat.padToBlock x
        in if IntInf.> (up, realSize) then realSize else up end
      fun mergeGroups [] = []
        | mergeGroups ((r as {offset, data}) :: rest) =
            let
              val gStart = alignDown offset
              val gEnd = alignUp (IntInf.+ (offset, IntInf.fromInt (Word8Vector.length data)))
              fun takeMore ([], curEnd, acc) = (curEnd, List.rev acc, [])
                | takeMore (xs as ({offset = o2, data = d2} :: more), curEnd, acc) =
                    let
                      val s2 = alignDown o2
                      val e2 = alignUp (IntInf.+ (o2, IntInf.fromInt (Word8Vector.length d2)))
                    in
                      if IntInf.<= (s2, curEnd) then
                        takeMore (more, if IntInf.> (e2, curEnd) then e2 else curEnd, {offset = o2, data = d2} :: acc)
                      else (curEnd, List.rev acc, xs)
                    end
              val (finalEnd, grp, rem) = takeMore (rest, gEnd, [r])
              val gLen = IntInf.toInt (IntInf.- (finalEnd, gStart))
              val arr = Word8Array.array (gLen, 0w0)
              val () =
                List.app (fn {offset = ro, data = rd} =>
                  Word8ArraySlice.copyVec {
                    src = Word8VectorSlice.full rd,
                    dst = arr,
                    di = IntInf.toInt (IntInf.- (ro, gStart))
                  }) grp
            in
              ({offset = gStart, length = IntInf.fromInt gLen}, Word8Array.vector arr) :: mergeGroups rem
            end
      val aligned = mergeGroups nonEmpty
      val needsSentinel =
        IntInf.> (realSize, IntInf.fromInt 0) andalso
        (case List.rev aligned of
           [] => true
         | ({offset, length}, _) :: _ => IntInf.< (IntInf.+ (offset, length), realSize))
    in
      if needsSentinel then
        aligned @ [({offset = realSize, length = IntInf.fromInt 0}, Word8Vector.fromList [])]
      else aligned
    end

  fun addSparseEntry (w : writer) {
        header = eh : Tar.entry_header,
        realSize : IntInf.int,
        regions : {offset : IntInf.int, data : Word8Vector.vector} list
      } : unit =
    let
      val () = checkWriterReady w
      val norm =
        normalizeSparseRegions (realSize, regions)
        handle ex => mapEx (SOME (#name eh), NONE) ex
      val spans = List.map #1 norm
      val dataBytes =
        List.foldl (fn ((_, d), acc) => IntInf.+ (acc, IntInf.fromInt (Word8Vector.length d)))
                   (IntInf.fromInt 0) norm
      val mapPrefix = TarFormat.encodePaxSparse10Prefix spans
      val physSize = IntInf.+ (IntInf.fromInt (Word8Vector.length mapPrefix), dataBytes)
      val ehReg : Tar.entry_header = {
        name = #name eh,
        entryType = TarFormat.TypeRegular,
        linkName = "",
        mode = #mode eh,
        uid = #uid eh,
        gid = #gid eh,
        uname = #uname eh,
        gname = #gname eh,
        mtime = #mtime eh,
        atime = #atime eh,
        ctime = #ctime eh,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = #xattrs eh,
        paxRecords = #paxRecords eh
      }
      val fh = makeFmtHeader (#opts w, ehReg, physSize, realSize, SOME spans)
      val hdrBytes =
        TarFormat.encodeHeaderBlocks {format = TarFormat.FormatPax, header = fh}
        handle ex => mapEx (SOME (#name eh), NONE) ex
    in
      emitVec (w, hdrBytes);
      emitVec (w, mapPrefix);
      List.app (fn (_, d) => emitVec (w, d)) norm;
      emitPad (w, physSize)
    end

  fun addDirectory (w : writer) (name : string) : unit =
    let
      val clean = if String.isSuffix "/" name then name else name ^ "/"
      val h0 = Tar.makeEntryHeader clean
      val eh : Tar.entry_header = {
        name = clean,
        entryType = TarFormat.TypeDirectory,
        linkName = "",
        mode = SOME 0wx01ED,
        uid = #uid h0,
        gid = #gid h0,
        uname = #uname h0,
        gname = #gname h0,
        mtime = #mtime h0,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [],
        paxRecords = []
      }
    in
      addEntry w (eh, Word8Vector.fromList [])
    end

  fun addSymlink (w : writer) {name : string, target : string, mtime : DateTime.instant option} : unit =
    let
      val eh : Tar.entry_header = {
        name = name,
        entryType = TarFormat.TypeSymlink,
        linkName = target,
        mode = SOME 0wx01FF,
        uid = SOME (IntInf.fromInt 0),
        gid = SOME (IntInf.fromInt 0),
        uname = "",
        gname = "",
        mtime = mtime,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [],
        paxRecords = []
      }
    in
      addEntry w (eh, Word8Vector.fromList [])
    end

  fun addHardlink (w : writer) {name : string, target : string} : unit =
    let
      val eh : Tar.entry_header = {
        name = name,
        entryType = TarFormat.TypeHardlink,
        linkName = target,
        mode = SOME 0wx01A4,
        uid = SOME (IntInf.fromInt 0),
        gid = SOME (IntInf.fromInt 0),
        uname = "",
        gname = "",
        mtime = SOME DateTime.unixEpochInstant,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [],
        paxRecords = []
      }
    in
      addEntry w (eh, Word8Vector.fromList [])
    end

  fun entryHeaderOf (e : Tar.entry) : Tar.entry_header =
    {name = #name e,
     entryType = #entryType e,
     linkName = #linkName e,
     mode = SOME (#mode e),
     uid = SOME (#uid e),
     gid = SOME (#gid e),
     uname = #uname e,
     gname = #gname e,
     mtime = SOME (#mtime e),
     atime = #atime e,
     ctime = #ctime e,
     devMajor = #devMajor e,
     devMinor = #devMinor e,
     xattrs = #xattrs e,
     paxRecords = #paxRecords e}

  fun copyRawEntry (w : writer) (arch : Tar.archive, e : Tar.entry, overrideOpt : Tar.entry_header option) : unit =
    let
      val () = checkWriterReady w
      val eh = case overrideOpt of SOME h => h | NONE => entryHeaderOf e
      val fmt = if #reproducible (#opts w) then TarFormat.FormatPax else #format (#opts w)
    in
      case #sparseMap e of
        SOME spans =>
          if fmt = TarFormat.FormatPax orelse fmt = TarFormat.FormatStar then
            let
              val mapPrefix = TarFormat.encodePaxSparse10Prefix spans
              val physSize = IntInf.+ (IntInf.fromInt (Word8Vector.length mapPrefix), #physicalSize e)
              val fh = makeFmtHeader (#opts w, eh, physSize, #size e, SOME spans)
              val hdrBytes =
                TarFormat.encodeHeaderBlocks {format = TarFormat.FormatPax, header = fh}
                handle ex => mapEx (SOME (#name eh), NONE) ex
            in
              emitVec (w, hdrBytes);
              emitVec (w, mapPrefix);
              Tar.streamRawPayload (arch, e, fn sl => emitSlice (w, sl));
              emitPad (w, physSize)
            end
          else
            let
              val ehReg : Tar.entry_header =
                if #entryType eh = TarFormat.TypeGnuSparse then
                  {name = #name eh, entryType = TarFormat.TypeRegular, linkName = #linkName eh,
                   mode = #mode eh, uid = #uid eh, gid = #gid eh, uname = #uname eh, gname = #gname eh,
                   mtime = #mtime eh, atime = #atime eh, ctime = #ctime eh, devMajor = #devMajor eh,
                   devMinor = #devMinor eh, xattrs = #xattrs eh, paxRecords = #paxRecords eh}
                else eh
              val ew = beginEntry w (ehReg, #size e)
              val () = Tar.streamEntry (arch, e, fn sl => writeChunk (ew, sl))
            in
              endEntry ew
            end
      | NONE =>
          let
            val sz = if TarFormat.hasPayloadData (#entryType eh) then #size e else IntInf.fromInt 0
            val ew = beginEntry w (eh, sz)
            val () =
              if IntInf.> (sz, IntInf.fromInt 0) then
                Tar.streamRawPayload (arch, e, fn sl => writeChunk (ew, sl))
              else ()
          in
            endEntry ew
          end
    end

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else if !(#openEntry w) then
      raiseErr (Tar.IoError, NONE, NONE, "cannot finish TAR writer while an entry is open")
    else
      let
        val () = #finished w := true
        val () = emitVec (w, TarFormat.endOfArchiveBlocks)
        val tail = TarCodec.finishEncode (#enc w)
        val () = if Word8Vector.length tail > 0 then ByteSink.writeBytes (#sink w, tail) else ()
        val () = ByteSink.flush (#sink w)
      in
        ByteSink.close (#sink w)
      end

  (* ---- Streaming Pull Reader (O(1) Memory, 1-Byte Chunk Invariant) ---- *)

  type stream_summary = {
    entriesRead : int,
    compression : TarCodec.compression
  }

  datatype sparse_cursor =
      NonSparse of IntInf.int ref
    | SparseCursor of {
        logPos : IntInf.int ref,
        logSize : IntInf.int,
        spans : TarFormat.sparse_entry list ref,
        inSpanRem : IntInf.int ref,
        physRem : IntInf.int ref
      }

  type reader = {
    opts : Tar.read_options,
    decPb : PullBuf.t,
    compDetected : TarCodec.compression option ref,
    globalPaxMap : (int * string) StringMap.map ref,
    globalPaxSeq : int ref,
    globalPax : (string * string) list ref,
    globalBlockCount : int ref,
    seenNames : StringSet.set ref,
    entriesRead : int ref,
    totalLogical : IntInf.int ref,
    atEoa : bool ref,
    activeSkip : (unit -> unit) option ref
  }

  type stream_entry = {
    reader : reader,
    header : TarFormat.header,
    cursor : sparse_cursor,
    padBytes : int ref,
    finished : bool ref
  }

  fun checkRatio (lims : Tar.limits, compIn : IntInf.int, outB : IntInf.int) : unit =
    ArchiveLimits.checkCompressionRatio {
      maxRatio = #maxCompressionRatio lims,
      ratioMinBytes = #ratioMinBytes lims,
      compressed = compIn,
      uncompressed = outB,
      onExceeded = fn _ =>
        raiseErr (Tar.RatioLimitExceeded, NONE, NONE,
                  "TAR stream compression ratio exceeds maxCompressionRatio")
    }

  fun newReader (opts : Tar.read_options) (pullChunk : unit -> Word8Vector.vector) : reader =
    let
      val lims = #limits opts
      val rawPb = PullBuf.fromChunks {
        nextChunk = fn () =>
          let val v = pullChunk ()
          in if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v) end,
        maxBytes = NONE
      }
      val compDetected = ref (NONE : TarCodec.compression option)
      val decoder = ref (NONE : TarCodec.decoder option)
      val decDone = ref false
      val compIn = ref (IntInf.fromInt 0)
      val uncompOut = ref (IntInf.fromInt 0)

      fun nextDecodedSlice () : Word8VectorSlice.slice option =
        if !decDone then NONE
        else
          case !decoder of
            NONE =>
              let
                val _ = PullBuf.ensure (rawPb, 512)
                val initial = PullBuf.takeUpTo (rawPb, 512)
                val comp =
                  case #compressionOverride opts of
                    SOME c => c
                  | NONE => TarCodec.detectCompression initial
                val () = compDetected := SOME comp
                val dec = TarCodec.newDecoder {
                  compression = comp,
                  limits = {
                    maxStreamBytes = #maxStreamBytes lims,
                    maxDictSize = #maxDictSize lims,
                    maxLz4BlockSize = #maxLz4BlockSize lims
                  }
                }
                val () = decoder := SOME dec
              in
                if Word8Vector.length initial > 0 then
                  let
                    val () = compIn := IntInf.+ (!compIn, IntInf.fromInt (Word8Vector.length initial))
                    val {out, ...} =
                      TarCodec.decodeChunk (dec, Word8VectorSlice.full initial)
                      handle ex => mapEx (NONE, NONE) ex
                  in
                    if Word8Vector.length out > 0 then
                      (uncompOut := IntInf.+ (!uncompOut, IntInf.fromInt (Word8Vector.length out));
                       checkRatio (lims, !compIn, !uncompOut);
                       SOME (Word8VectorSlice.full out))
                    else nextDecodedSlice ()
                  end
                else nextDecodedSlice ()
              end
          | SOME dec =>
              let
                val rawTake =
                  case !compDetected of
                    SOME TarCodec.Uncompressed => 65536
                  | _ => 4096
                val raw = PullBuf.takeUpTo (rawPb, rawTake)
              in
                if Word8Vector.length raw = 0 then
                  let
                    val {out, ...} =
                      TarCodec.decodeChunk (dec, Word8VectorSlice.full (Word8Vector.fromList []))
                      handle ex => mapEx (NONE, NONE) ex
                    val () = TarCodec.finishDecode dec handle ex => mapEx (NONE, NONE) ex
                    val () = decDone := true
                  in
                    if Word8Vector.length out > 0 then
                      (uncompOut := IntInf.+ (!uncompOut, IntInf.fromInt (Word8Vector.length out));
                       checkRatio (lims, !compIn, !uncompOut);
                       SOME (Word8VectorSlice.full out))
                    else NONE
                  end
                else
                  let
                    val () = compIn := IntInf.+ (!compIn, IntInf.fromInt (Word8Vector.length raw))
                    val {out, ...} =
                      TarCodec.decodeChunk (dec, Word8VectorSlice.full raw)
                      handle ex => mapEx (NONE, NONE) ex
                  in
                    if Word8Vector.length out > 0 then
                      (uncompOut := IntInf.+ (!uncompOut, IntInf.fromInt (Word8Vector.length out));
                       checkRatio (lims, !compIn, !uncompOut);
                       SOME (Word8VectorSlice.full out))
                    else nextDecodedSlice ()
                  end
              end

      val decPb = PullBuf.fromChunks {nextChunk = nextDecodedSlice, maxBytes = NONE}
    in
      {opts = opts,
       decPb = decPb,
       compDetected = compDetected,
       globalPaxMap = ref StringMap.empty,
       globalPaxSeq = ref 0,
       globalPax = ref [],
       globalBlockCount = ref 0,
       seenNames = ref StringSet.empty,
       entriesRead = ref 0,
       totalLogical = ref (IntInf.fromInt 0),
       atEoa = ref false,
       activeSkip = ref NONE}
    end

  fun readFromInstream opts ins =
    newReader opts (fn () => BinIO.inputN (ins, 65536))

  fun readFromBytes opts data =
    let
      val n = Word8Vector.length data
      val pos = ref 0
    in
      newReader opts (fn () =>
        if !pos >= n then Word8Vector.fromList []
        else
          let
            val take = Int.min (65536, n - !pos)
            val v = Word8VectorSlice.vector (Word8VectorSlice.slice (data, !pos, SOME take))
          in
            pos := !pos + take; v
          end)
    end

  fun pullDecoded (r : reader, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 then Word8Vector.fromList []
    else PullBuf.takeUpTo (#decPb r, maxBytes)

  fun readExactOpt (r : reader, n : int, what : string) : Word8Vector.vector option =
    if n = 0 then SOME (Word8Vector.fromList [])
    else
      let
        val avail = PullBuf.ensure (#decPb r, n)
      in
        if avail = 0 then NONE
        else if avail < n then raiseErr (Tar.Truncated, NONE, NONE, "truncated " ^ what)
        else
          SOME (PullBuf.takeExact (#decPb r, n)
            handle PullBuf.UnexpectedEof _ => raiseErr (Tar.Truncated, NONE, NONE, "truncated " ^ what))
      end

  fun readExact (r : reader, n : int, what : string) : Word8Vector.vector =
    PullBuf.takeExact (#decPb r, n)
    handle PullBuf.UnexpectedEof _ => raiseErr (Tar.Truncated, NONE, NONE, "unexpected EOF reading " ^ what)

  fun discardExact (r : reader, n : IntInf.int, what : string) : unit =
    if IntInf.<= (n, IntInf.fromInt 0) then ()
    else if IntInf.< (PullBuf.drop (#decPb r, n), n) then
      raiseErr (Tar.Truncated, NONE, NONE, "unexpected EOF skipping " ^ what)
    else ()

  fun trimTrailingNuls (v : Word8Vector.vector) : string =
    let
      fun findEnd i =
        if i <= 0 then 0
        else if Word8Vector.sub (v, i - 1) = 0w0 then findEnd (i - 1)
        else i
      val len = findEnd (Word8Vector.length v)
    in
      Byte.unpackStringVec (Word8VectorSlice.slice (v, 0, SOME len))
    end

  fun readStreamChunk (se : stream_entry, maxBytes : int) : Word8Vector.vector =
    if !(#finished se) orelse maxBytes <= 0 then Word8Vector.fromList []
    else
      case #cursor se of
        NonSparse remRef =>
          let val rem = !remRef
          in
            if IntInf.<= (rem, IntInf.fromInt 0) then
              (discardExact (#reader se, IntInf.fromInt (!(#padBytes se)), "entry padding");
               #padBytes se := 0;
               #finished se := true;
               #activeSkip (#reader se) := NONE;
               Word8Vector.fromList [])
            else
              let
                val want = if IntInf.< (rem, IntInf.fromInt maxBytes) then IntInf.toInt rem else maxBytes
                val ch = pullDecoded (#reader se, want)
                val g = Word8Vector.length ch
              in
                if g = 0 then raiseErr (Tar.Truncated, SOME (#name (#header se)), NONE, "truncated TAR entry payload")
                else
                  let val rem' = IntInf.- (rem, IntInf.fromInt g)
                  in
                    remRef := rem';
                    if rem' = IntInf.fromInt 0 then
                      (discardExact (#reader se, IntInf.fromInt (!(#padBytes se)), "entry padding");
                       #padBytes se := 0;
                       #finished se := true;
                       #activeSkip (#reader se) := NONE)
                    else ();
                    ch
                  end
              end
          end
      | SparseCursor {logPos, logSize, spans, inSpanRem, physRem} =>
          let
            fun finishSparse () =
              (if IntInf.> (!physRem, IntInf.fromInt 0) then
                 (discardExact (#reader se, !physRem, "sparse trailing physical data");
                  physRem := IntInf.fromInt 0)
               else ();
               if !(#padBytes se) > 0 then
                 (discardExact (#reader se, IntInf.fromInt (!(#padBytes se)), "sparse padding");
                  #padBytes se := 0)
               else ();
               #finished se := true;
               #activeSkip (#reader se) := NONE)
            val lp = !logPos
          in
            if IntInf.>= (lp, logSize) then
              (finishSparse (); Word8Vector.fromList [])
            else if IntInf.> (!inSpanRem, IntInf.fromInt 0) then
              let
                val remS = !inSpanRem
                val want = if IntInf.< (remS, IntInf.fromInt maxBytes) then IntInf.toInt remS else maxBytes
                val ch = pullDecoded (#reader se, want)
                val g = Word8Vector.length ch
              in
                if g = 0 then raiseErr (Tar.Truncated, SOME (#name (#header se)), NONE, "truncated sparse payload")
                else
                  (inSpanRem := IntInf.- (remS, IntInf.fromInt g);
                   physRem := IntInf.- (!physRem, IntInf.fromInt g);
                   logPos := IntInf.+ (lp, IntInf.fromInt g);
                   if IntInf.>= (!logPos, logSize) then finishSparse () else ();
                   ch)
              end
            else
              case !spans of
                [] =>
                  (* Trailing zero hole up to logSize *)
                  let
                    val hole = IntInf.- (logSize, lp)
                    val want = Int.min (maxBytes, if IntInf.< (hole, IntInf.fromInt 65536) then IntInf.toInt hole else 65536)
                  in
                    logPos := IntInf.+ (lp, IntInf.fromInt want);
                    if IntInf.>= (!logPos, logSize) then finishSparse () else ();
                    Word8VectorSlice.vector (Word8VectorSlice.slice (zero64K, 0, SOME want))
                  end
              | ({offset, length} :: rest) =>
                  if IntInf.< (lp, offset) then
                    let
                      val hole = IntInf.- (offset, lp)
                      val want = Int.min (maxBytes, if IntInf.< (hole, IntInf.fromInt 65536) then IntInf.toInt hole else 65536)
                    in
                      logPos := IntInf.+ (lp, IntInf.fromInt want);
                      Word8VectorSlice.vector (Word8VectorSlice.slice (zero64K, 0, SOME want))
                    end
                  else
                    (spans := rest;
                     inSpanRem := length;
                     readStreamChunk (se, maxBytes))
          end

  fun skipEntry (se : stream_entry) : unit =
    if !(#finished se) then ()
    else
      let
        val () = #finished se := true
        val () = #activeSkip (#reader se) := NONE
      in
        case #cursor se of
          NonSparse remRef =>
            let val rem = !remRef
            in
              remRef := IntInf.fromInt 0;
              discardExact (#reader se, IntInf.+ (rem, IntInf.fromInt (!(#padBytes se))), "skipped entry");
              #padBytes se := 0
            end
        | SparseCursor {physRem, ...} =>
            let val pr = !physRem
            in
              physRem := IntInf.fromInt 0;
              discardExact (#reader se, IntInf.+ (pr, IntInf.fromInt (!(#padBytes se))), "skipped sparse entry");
              #padBytes se := 0
            end
      end

  fun readChunk (se, maxBytes) = readStreamChunk (se, maxBytes)

  fun readAll (se : stream_entry) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 4096
      fun loop () =
        let val ch = readStreamChunk (se, 65536)
        in
          if Word8Vector.length ch = 0 then ByteBuf.toVector buf
          else (ByteBuf.pushBytes (buf, ch); loop ())
        end
    in
      loop ()
    end

  fun entryInfo (se : stream_entry) : TarFormat.header = #header se

  fun nextEntry (r : reader) : stream_entry option =
    let
      val () =
        case !(#activeSkip r) of
          SOME sk => sk ()
        | NONE => ()
      val lims = #limits (#opts r)

      val maxGlobalBlocks = Int.max (64, Option.getOpt (#maxEntries lims, 65536))

      fun preservesEmptyPaxKey k =
        k = "GNU.sparse.map" orelse
        String.isPrefix "SCHILY.xattr." k orelse
        String.isPrefix "LIBARCHIVE.xattr." k

      fun mergeGlobalPax (recs : (string * string) list) : unit =
        let
          val () = #globalBlockCount r := !(#globalBlockCount r) + 1
          val () =
            if !(#globalBlockCount r) > maxGlobalBlocks then
              raiseErr (Tar.HeaderLimitExceeded, NONE, NONE, "too many PAX global header blocks")
            else ()
          fun applyOne (k, v) =
            if v = "" andalso not (preservesEmptyPaxKey k) then
              #globalPaxMap r := StringMap.remove (!(#globalPaxMap r), k)
            else
              let val seq = !(#globalPaxSeq r)
              in
                #globalPaxSeq r := seq + 1;
                #globalPaxMap r := StringMap.insert (!(#globalPaxMap r), k, (seq, v));
                if StringMap.size (!(#globalPaxMap r)) > #maxPaxRecords lims then
                  raiseErr (Tar.HeaderLimitExceeded, NONE, NONE,
                            "cumulative PAX global records exceed maxPaxRecords")
                else ()
              end
          val () = List.app applyOne recs
          val ordered =
            List.map (fn (k, (_, v)) => (k, v))
              (ListSort.sort (fn ((_, (s1, _)), (_, (s2, _))) => Int.compare (s1, s2))
                (StringMap.toList (!(#globalPaxMap r))))
        in
          #globalPax r := ordered
        end

      fun readMeta (sz : IntInf.int, what : string) : Word8Vector.vector =
        let
          val () =
            if IntInf.> (sz, IntInf.fromInt (#maxMetaBytes lims)) then
              raiseErr (Tar.HeaderLimitExceeded, NONE, NONE, what ^ " exceeds maxMetaBytes")
            else ()
          val v = readExact (r, IntInf.toInt sz, what)
          val rem = IntInf.toInt (IntInf.mod (sz, IntInf.fromInt 512))
          val () = if rem <> 0 then discardExact (r, IntInf.fromInt (512 - rem), what ^ " pad") else ()
        in
          v
        end

      fun readPaxSparse10Stream (physSize : IntInf.int, entryName : string) : TarFormat.sparse_entry list * int =
        let
          val maxB =
            let val cap = IntInf.fromInt (#maxMetaBytes lims)
            in if IntInf.< (physSize, cap) then IntInf.toInt physSize else IntInf.toInt cap end
          val blkBuf = ref (Word8Vector.fromList [])
          val blkPos = ref 0
          val totalRead = ref 0
          fun pullBlock () =
            if !totalRead + 512 > maxB then
              raiseErr (Tar.CorruptSparse, SOME entryName, NONE,
                        "PAX 1.0 sparse map exceeds maxMetaBytes or physical size")
            else
              let val b = readExact (r, 512, "PAX 1.0 sparse map block")
              in
                blkBuf := b;
                blkPos := 0;
                totalRead := !totalRead + 512
              end
          fun readLine () : string =
            let
              val lineBuf = ByteBuf.new 32
              fun step () =
                let
                  val () = if !blkPos >= Word8Vector.length (!blkBuf) then pullBlock () else ()
                  val p = !blkPos
                  val b = Word8Vector.sub (!blkBuf, p)
                  val () = blkPos := p + 1
                in
                  if b = 0wx0A then Byte.bytesToString (ByteBuf.toVector lineBuf)
                  else if ByteBuf.length lineBuf >= 1024 then
                    raiseErr (Tar.CorruptSparse, SOME entryName, NONE, "overlong line in PAX 1.0 sparse map")
                  else (ByteBuf.pushByte (lineBuf, b); step ())
                end
            in
              step ()
            end
          fun readNonComment () : string =
            let val s = readLine ()
            in if String.isPrefix "#" s then readNonComment () else s end
          fun parseNonNegDec (s : string, what : string) : IntInf.int =
            let
              val n = String.size s
              val () = if n = 0 then raiseErr (Tar.CorruptSparse, SOME entryName, NONE, "empty decimal in " ^ what) else ()
              fun go (i, acc) =
                if i >= n then acc
                else
                  let val c = Char.ord (String.sub (s, i))
                  in
                    if c >= 48 andalso c <= 57 then
                      go (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (c - 48)))
                    else raiseErr (Tar.CorruptSparse, SOME entryName, NONE, "invalid decimal in " ^ what)
                  end
            in
              go (0, IntInf.fromInt 0)
            end
          val cntInf = parseNonNegDec (readNonComment (), "PAX 1.0 sparse count")
          val () =
            if IntInf.> (cntInf, IntInf.fromInt (#maxSparseEntries lims)) then
              raiseErr (Tar.HeaderLimitExceeded, SOME entryName, NONE, "PAX 1.0 sparse count exceeds maxSparseEntries")
            else ()
          val cnt = IntInf.toInt cntInf
          fun readPairs (k, acc) =
            if k >= cnt then List.rev acc
            else
              let
                val off = parseNonNegDec (readLine (), "PAX 1.0 sparse offset")
                val len = parseNonNegDec (readLine (), "PAX 1.0 sparse length")
              in
                readPairs (k + 1, {offset = off, length = len} :: acc)
              end
          val entries = readPairs (0, [])
        in
          (entries, !totalRead)
        end

      fun scan (localPaxRev, localPaxCount, metaRun, longName, longLink) =
        if !(#atEoa r) then NONE
        else
          case readExactOpt (r, 512, "TAR header block") of
            NONE =>
              if not (null localPaxRev) orelse Option.isSome longName orelse Option.isSome longLink then
                raiseErr (Tar.Truncated, NONE, NONE, "dangling TAR metadata header at EOF")
              else if #requireTwoZeroBlocks lims then
                raiseErr (Tar.Truncated, NONE, NONE, "TAR stream missing two zero EOA blocks")
              else (#atEoa r := true; NONE)
          | SOME blk =>
              let
                val parsed = TarFormat.parseRawBlock blk handle ex => mapEx (NONE, NONE) ex
              in
                case parsed of
                  TarFormat.ZeroBlock =>
                    let
                      val () =
                        if not (null localPaxRev) orelse Option.isSome longName orelse Option.isSome longLink then
                          raiseErr (Tar.Truncated, NONE, NONE, "dangling TAR metadata header before EOA")
                        else ()
                      val () =
                        if #requireTwoZeroBlocks lims then
                          let val blk2 = readExact (r, 512, "second zero EOA block")
                          in
                            if not (TarFormat.isZeroBlock blk2) then
                              raiseErr (Tar.CorruptHeader, NONE, NONE, "non-zero second TAR EOA block")
                            else ()
                          end
                        else ()
                      val () = #atEoa r := true
                    in
                      NONE
                    end
                | TarFormat.PaxGlobalBlock {size} =>
                    let
                      val payload = readMeta (size, "PAX global header")
                      val recs =
                        TarFormat.parsePaxRecords {data = payload, maxRecords = #maxPaxRecords lims}
                        handle ex => mapEx (NONE, NONE) ex
                      val () = mergeGlobalPax recs
                    in
                      scan (localPaxRev, localPaxCount, metaRun, longName, longLink)
                    end
                | TarFormat.PaxLocalBlock {size} =>
                    let
                      val () =
                        if metaRun >= 64 then
                          raiseErr (Tar.HeaderLimitExceeded, NONE, NONE, "too many consecutive TAR metadata blocks")
                        else ()
                      val payload = readMeta (size, "PAX local header")
                      val recs =
                        TarFormat.parsePaxRecords {data = payload, maxRecords = #maxPaxRecords lims}
                        handle ex => mapEx (NONE, NONE) ex
                      val newCnt = localPaxCount + List.length recs
                      val () =
                        if newCnt > #maxPaxRecords lims then
                          raiseErr (Tar.HeaderLimitExceeded, NONE, NONE,
                                    "cumulative local PAX records exceed maxPaxRecords")
                        else ()
                    in
                      scan (List.revAppend (recs, localPaxRev), newCnt, metaRun + 1, longName, longLink)
                    end
                | TarFormat.GnuLongNameBlock {size} =>
                    let
                      val () =
                        if metaRun >= 64 then
                          raiseErr (Tar.HeaderLimitExceeded, NONE, NONE, "too many consecutive TAR metadata blocks")
                        else ()
                      val payload = readMeta (size, "GNU longname header")
                    in
                      scan (localPaxRev, localPaxCount, metaRun + 1, SOME (trimTrailingNuls payload), longLink)
                    end
                | TarFormat.GnuLongLinkBlock {size} =>
                    let
                      val () =
                        if metaRun >= 64 then
                          raiseErr (Tar.HeaderLimitExceeded, NONE, NONE, "too many consecutive TAR metadata blocks")
                        else ()
                      val payload = readMeta (size, "GNU longlink header")
                    in
                      scan (localPaxRev, localPaxCount, metaRun + 1, longName, SOME (trimTrailingNuls payload))
                    end
                | TarFormat.EntryBlock {header = baseHdr, oldGnuSparse, oldGnuSparseExtended, oldGnuRealSize} =>
                    let
                      val cnt = !(#entriesRead r)
                      val () =
                        case #maxEntries lims of
                          SOME m =>
                            if cnt >= m then
                              raiseErr (Tar.EntryLimitExceeded, SOME (#name baseHdr), NONE, "TAR entry count exceeds maxEntries")
                            else ()
                        | NONE => ()
                      fun readOldExt (ext, accRev) =
                        if not ext then List.rev accRev
                        else if List.length accRev > #maxSparseEntries lims then
                          raiseErr (Tar.HeaderLimitExceeded, SOME (#name baseHdr), NONE, "OldGNU sparse entries exceed limit")
                        else
                          let
                            val eb = readExact (r, 512, "OldGNU sparse extension block")
                            val {entries = more, extended} =
                              TarFormat.parseOldGnuSparseExt eb handle ex => mapEx (SOME (#name baseHdr), NONE) ex
                          in
                            readOldExt (extended, List.revAppend (more, accRev))
                          end
                      val allOldSp = readOldExt (oldGnuSparseExtended, List.rev oldGnuSparse)
                      val (hdr0, {isPaxSparse10}) =
                        TarFormat.applyMetadata {
                          base = baseHdr,
                          globalPax = !(#globalPax r),
                          localPax = List.rev localPaxRev,
                          longName = longName,
                          longLink = longLink,
                          oldGnuSparse = allOldSp,
                          oldGnuRealSize = oldGnuRealSize,
                          maxSparseEntries = #maxSparseEntries lims
                        } handle ex => mapEx (SOME (#name baseHdr), NONE) ex
                      val finalHdr =
                        if isPaxSparse10 then
                          let
                            val (spEntries, mapPrefixLen) = readPaxSparse10Stream (#physicalSize hdr0, #name hdr0)
                            val dataPhys = IntInf.- (#physicalSize hdr0, IntInf.fromInt mapPrefixLen)
                            val () =
                              TarFormat.validateSparseMap {
                                entries = spEntries,
                                realSize = #size hdr0,
                                physicalSize = dataPhys,
                                maxEntries = #maxSparseEntries lims
                              } handle ex => mapEx (SOME (#name hdr0), NONE) ex
                          in
                            {format = #format hdr0,
                             entryType = #entryType hdr0,
                             name = #name hdr0,
                             linkName = #linkName hdr0,
                             mode = #mode hdr0,
                             uid = #uid hdr0,
                             gid = #gid hdr0,
                             uname = #uname hdr0,
                             gname = #gname hdr0,
                             size = #size hdr0,
                             physicalSize = dataPhys,
                             mtime = #mtime hdr0,
                             atime = #atime hdr0,
                             ctime = #ctime hdr0,
                             devMajor = #devMajor hdr0,
                             devMinor = #devMinor hdr0,
                             sparseMap = SOME spEntries,
                             xattrs = #xattrs hdr0,
                             paxRecords = #paxRecords hdr0}
                          end
                        else hdr0
                      val logSz = #size finalHdr
                      val () =
                        case #maxEntryUncompressed lims of
                          SOME m =>
                            if IntInf.> (logSz, m) then
                              raiseErr (Tar.OutputLimitExceeded, SOME (#name finalHdr), NONE,
                                        "TAR entry logical size exceeds maxEntryUncompressed")
                            else ()
                        | NONE => ()
                      val () = #totalLogical r := IntInf.+ (!(#totalLogical r), logSz)
                      val () =
                        case #maxTotalUncompressed lims of
                          SOME m =>
                            if IntInf.> (!(#totalLogical r), m) then
                              raiseErr (Tar.OutputLimitExceeded, SOME (#name finalHdr), NONE,
                                        "TAR total logical size exceeds maxTotalUncompressed")
                            else ()
                        | NONE => ()
                      val () =
                        if not (#allowDuplicateNames lims) then
                          if StringSet.member (!(#seenNames r), #name finalHdr) then
                            raiseErr (Tar.DuplicateEntry, SOME (#name finalHdr), NONE,
                                      "duplicate TAR entry name: " ^ #name finalHdr)
                          else #seenNames r := StringSet.add (!(#seenNames r), #name finalHdr)
                        else ()
                      val () = #entriesRead r := cnt + 1

                      val physSz = #physicalSize finalHdr
                      val pad =
                        let val m = IntInf.toInt (IntInf.mod (physSz, IntInf.fromInt 512))
                        in if m = 0 then 0 else 512 - m end
                      val cursor =
                        case #sparseMap finalHdr of
                          NONE => NonSparse (ref physSz)
                        | SOME spans =>
                            SparseCursor {
                              logPos = ref (IntInf.fromInt 0),
                              logSize = logSz,
                              spans = ref spans,
                              inSpanRem = ref (IntInf.fromInt 0),
                              physRem = ref physSz
                            }
                      val se : stream_entry = {
                        reader = r,
                        header = finalHdr,
                        cursor = cursor,
                        padBytes = ref pad,
                        finished = ref false
                      }
                      val () = #activeSkip r := SOME (fn () => skipEntry se)
                    in
                      SOME se
                    end
              end
    in
      scan ([], 0, 0, NONE, NONE)
    end

  fun finishReader (r : reader) : stream_summary =
    let
      fun drainEntries () =
        case nextEntry r of
          NONE => ()
        | SOME se => (skipEntry se; drainEntries ())
      val () = drainEntries ()
      (* Drain remaining trailing zero blocks / outer compression trailer to verify checksums! *)
      val allowTrail = #allowTrailingBytes (#limits (#opts r))
      fun drainTail () =
        let val ch = pullDecoded (r, 65536)
        in
          if Word8Vector.length ch = 0 then ()
          else
            let
              val () =
                if not allowTrail then
                  let
                    val n = Word8Vector.length ch
                    fun checkZ i =
                      if i >= n then ()
                      else if Word8Vector.sub (ch, i) <> 0w0 then
                        raiseErr (Tar.CorruptHeader, NONE, NONE, "non-zero trailing bytes after TAR EOA")
                      else checkZ (i + 1)
                  in checkZ 0 end
                else ()
            in
              drainTail ()
            end
        end
      val () = drainTail ()
      val comp = case !(#compDetected r) of SOME c => c | NONE => TarCodec.Uncompressed
    in
      {entriesRead = !(#entriesRead r), compression = comp}
    end
end
