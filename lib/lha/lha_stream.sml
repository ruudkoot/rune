(* Constant-memory sequential LHA streaming writer and 1-byte-chunk-invariant
   pull-based reader (docs/plans/lib/lha.md, M6).

   Implements: LHA_STREAM *)
structure LhaStream :> LHA_STREAM =
struct
  type stream_summary = {
    entriesRead : int,
    trailingBytes : IntInf.int
  }

  fun fail (kind, entry, offset, msg) =
    raise Lha.LhaError {kind = kind, entry = entry, offset = offset, message = msg}

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  fun encodingToCodepage enc =
    case enc of
      Encoding.ShiftJis => SOME 932
    | Encoding.Utf8 => SOME 65001
    | Encoding.Cp437 => SOME 437
    | Encoding.Windows1252 => SOME 1252
    | Encoding.Iso8859_1 => SOME 28591
    | Encoding.MacRoman => SOME 10000
    | _ => NONE

  fun mapToLzhMethod m =
    case m of
      LhaFormat.Lh1 => SOME Lzh.Lh1
    | LhaFormat.Lh4 => SOME Lzh.Lh4
    | LhaFormat.Lh5 => SOME Lzh.Lh5
    | LhaFormat.Lh6 => SOME Lzh.Lh6
    | LhaFormat.Lh7 => SOME Lzh.Lh7
    | LhaFormat.Lhx => SOME Lzh.Lhx
    | LhaFormat.Lk7 => SOME Lzh.Lk7
    | LhaFormat.Lzs => SOME Lzh.Lzs
    | LhaFormat.Lz5 => SOME Lzh.Lz5
    | LhaFormat.Pm2 => SOME Lzh.Pm2
    | _ => NONE

  fun buildWireHeader (opts : Lha.write_options, eh : Lha.entry_header, methodUsed : LhaFormat.method,
                       compSz : IntInf.int, origSz : IntInf.int, crc16 : Word32.word) : LhaFormat.header =
    let
      val lvl = if #reproducible opts then LhaFormat.Level2 else Option.getOpt (#level eh, #headerLevel opts)
      val os = if #reproducible opts then LhaFormat.Unix else #hostOs opts
      val mtimeOpt =
        if #reproducible opts then SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        else case #mtime eh of SOME t => SOME t | NONE => #fixedTime opts
      val mtimeDos =
        case #dosTime eh of
          SOME p => SOME p
        | NONE => Option.map DateTime.instantToUtcPlain mtimeOpt
      val defaultUnixMode : Word32.word =
        case #kind eh of
          LhaFormat.Directory => 0wx41ED
        | LhaFormat.Symlink _ => 0wxA1FF
        | LhaFormat.File => 0wx81A4
      val uMode =
        if #reproducible opts then SOME defaultUnixMode
        else
          case #unixMode eh of
            SOME m =>
              (case #kind eh of
                 LhaFormat.Symlink _ => SOME (Word32.orb (0wxA000, Word32.andb (m, 0wx0FFF)))
               | LhaFormat.Directory => SOME (Word32.orb (0wx4000, Word32.andb (m, 0wx0FFF)))
               | LhaFormat.File => SOME (if Word32.andb (m, 0wxF000) = 0w0 then Word32.orb (0wx8000, m) else m))
          | NONE => if os = LhaFormat.Unix orelse (case #kind eh of LhaFormat.Symlink _ => true | _ => false) then SOME defaultUnixMode else NONE
      val dAttrs = Option.getOpt (#dosAttrs eh, case #kind eh of LhaFormat.Directory => 0wx10 | _ => 0wx20)
      val cpOpt = if #emitCodepage opts then encodingToCodepage (#encoding opts) else NONE
      val exts0 =
        if #emit64BitSizes opts andalso
           not (List.exists (fn LhaFormat.ExtFileSizes64 _ => true | _ => false) (#extraHeaders eh)) then
          LhaFormat.ExtFileSizes64 {compressedSize = compSz, uncompressedSize = origSz} :: #extraHeaders eh
        else #extraHeaders eh
    in
      {level = lvl,
       method = methodUsed,
       hostOs = os,
       kind = #kind eh,
       name = #name eh,
       rawFilename = Word8Vector.fromList [],
       rawDirectory = Word8Vector.fromList [],
       comment = #comment eh,
       compressedSize = compSz,
       uncompressedSize = origSz,
       crc16 = crc16,
       commonCrc16 = NONE,
       dosAttrs = dAttrs,
       mtimeDos = mtimeDos,
       mtimeUtc = mtimeOpt,
       atimeUtc = if #emitWindowsTimestamps opts andalso not (#reproducible opts) then
                    case #atime eh of SOME t => SOME t | NONE => mtimeOpt
                  else NONE,
       ctimeUtc = if #emitWindowsTimestamps opts andalso not (#reproducible opts) then
                    case #ctime eh of SOME t => SOME t | NONE => mtimeOpt
                  else NONE,
       unixMode = uMode,
       uid = if #reproducible opts then NONE else #uid eh,
       gid = if #reproducible opts then NONE else #gid eh,
       userName = if #reproducible opts then NONE else #userName eh,
       groupName = if #reproducible opts then NONE else #groupName eh,
       codepage = cpOpt,
       extendedHeaders = exts0}
    end

  (* ===================================================================== *)
  (* Streaming Writer                                                      *)
  (* ===================================================================== *)

  type writer = {
    opts : Lha.write_options,
    sink : ArchiveIo.sink,
    entryOpen : bool ref,
    finished : bool ref
  }

  datatype enc_engine =
      EncStore
    | EncLzh of Lzh.deflater

  datatype sink_mode =
      SeekPatch of {hdrOff : IntInf.int, hdrLen : int}
    | BufferedPipe of ByteBuf.t

  type entry_writer = {
    parent : writer,
    eh : Lha.entry_header,
    method : LhaFormat.method,
    engine : enc_engine,
    mode : sink_mode,
    crc16 : Word32.word ref,
    origSize : IntInf.int ref,
    compSize : IntInf.int ref,
    closed : bool ref
  }

  fun newWriter (opts : Lha.write_options) (sink : ArchiveIo.sink) : writer =
    let
      val () = if Word8Vector.length (#prefix opts) > 0 then ArchiveIo.writeBytes (sink, #prefix opts) else ()
    in
      {opts = opts, sink = sink, entryOpen = ref false, finished = ref false}
    end

  fun writeToFile (opts : Lha.write_options) (path : string) : writer =
    let val sink = ArchiveIo.toFile path handle ex => fail (Lha.IoError, NONE, NONE, exnMessage ex)
    in newWriter opts sink end

  fun writeToBytes (opts : Lha.write_options) : writer * (unit -> Word8Vector.vector) =
    let val (sink, done) = ArchiveIo.toBytes ()
    in (newWriter opts sink, done) end

  fun ensureWriterReady (w : writer) =
    if !(#finished w) then fail (Lha.IoError, NONE, NONE, "LhaStream writer already finished")
    else if !(#entryOpen w) then fail (Lha.IoError, NONE, NONE, "LhaStream entry still open")
    else ()

  fun beginEntry (w : writer) (eh : Lha.entry_header) : entry_writer =
    let
      val () = ensureWriterReady w
      val opts = #opts w
      val reqM =
        case #kind eh of
          LhaFormat.Directory => LhaFormat.Lhd
        | LhaFormat.Symlink _ => LhaFormat.Lhd
        | LhaFormat.File => Option.getOpt (#method eh, #defaultMethod opts)
      val engine =
        case reqM of
          LhaFormat.Lh0 => EncStore
        | LhaFormat.Lz4 => EncStore
        | LhaFormat.Pm0 => EncStore
        | LhaFormat.Lhd => EncStore
        | m =>
            (case mapToLzhMethod m of
               SOME lzhM =>
                 if Lzh.canEncode lzhM then EncLzh (Lzh.newDeflater lzhM)
                 else fail (Lha.UnsupportedMethod (LhaFormat.methodToTag m), SOME (#name eh), NONE,
                            "cannot encode LHA method " ^ LhaFormat.methodToTag m)
             | NONE => fail (Lha.UnsupportedMethod (LhaFormat.methodToTag m), SOME (#name eh), NONE,
                             "unsupported LHA method " ^ LhaFormat.methodToTag m))
      val sink = #sink w
      val mode =
        if ArchiveIo.isSeekable sink then
          let
            val phWire = buildWireHeader (opts, eh, reqM, IntInf.fromInt 0, IntInf.fromInt 0, 0w0)
            val phBytes =
              LhaFormat.encodeHeader {header = phWire, encoding = #encoding opts}
              handle Fail msg => fail (Lha.CorruptHeader, SOME (#name eh), NONE, msg)
            val off = ArchiveIo.position sink
            val () = ArchiveIo.writeBytes (sink, phBytes)
          in
            SeekPatch {hdrOff = off, hdrLen = Word8Vector.length phBytes}
          end
        else BufferedPipe (ByteBuf.new 1024)
      val () = #entryOpen w := true
    in
      {parent = w, eh = eh, method = reqM, engine = engine, mode = mode,
       crc16 = ref Crc16.ibmInit, origSize = ref (IntInf.fromInt 0),
       compSize = ref (IntInf.fromInt 0), closed = ref false}
    end

  fun emitCompBytes (ew : entry_writer, v : Word8Vector.vector) =
    let val n = Word8Vector.length v
    in
      if n = 0 then ()
      else
        let
          val nextC = IntInf.+ (!(#compSize ew), IntInf.fromInt n)
          val () = #compSize ew := nextC
        in
          case #mode ew of
            SeekPatch _ => ArchiveIo.writeBytes (#sink (#parent ew), v)
          | BufferedPipe buf =>
              let val cap = #maxStreamBufferBytes (#opts (#parent ew))
              in
                if ByteBuf.length buf + n > cap then
                  fail (Lha.OutputLimitExceeded, SOME (#name (#eh ew)), NONE,
                        "non-seekable LhaStream entry exceeds maxStreamBufferBytes")
                else ByteBuf.pushBytes (buf, v)
              end
        end
    end

  fun writeChunk (ew : entry_writer, sl : Word8VectorSlice.slice) : unit =
    if !(#closed ew) then fail (Lha.IoError, SOME (#name (#eh ew)), NONE, "LhaStream entry already closed")
    else
      let val n = Word8VectorSlice.length sl
      in
        if n = 0 then ()
        else
          case #kind (#eh ew) of
            LhaFormat.Directory => ()
          | LhaFormat.Symlink _ => ()
          | LhaFormat.File =>
              (#origSize ew := IntInf.+ (!(#origSize ew), IntInf.fromInt n);
               #crc16 ew := Crc16.ibmUpdateSlice (!(#crc16 ew), sl);
               case #engine ew of
                 EncStore => emitCompBytes (ew, Word8VectorSlice.vector sl)
               | EncLzh def => emitCompBytes (ew, Lzh.deflateChunk (def, sl)))
      end

  fun endEntry (ew : entry_writer) : unit =
    if !(#closed ew) then fail (Lha.IoError, SOME (#name (#eh ew)), NONE, "LhaStream entry already closed")
    else
      let
        val () =
          case #engine ew of
            EncStore => ()
          | EncLzh def => emitCompBytes (ew, Lzh.finishDeflate def)
        val w = #parent ew
        val opts = #opts w
        val origSz = !(#origSize ew)
        val compSz = !(#compSize ew)
        val finalMethod =
          case #kind (#eh ew) of
            LhaFormat.File => if origSz = IntInf.fromInt 0 then LhaFormat.Lh0 else #method ew
          | _ => LhaFormat.Lhd
        val wire = buildWireHeader (opts, #eh ew, finalMethod, compSz, origSz, !(#crc16 ew))
        val hdrBytes =
          LhaFormat.encodeHeader {header = wire, encoding = #encoding opts}
          handle Fail msg => fail (Lha.CorruptHeader, SOME (#name (#eh ew)), NONE, msg)
        val () =
          case #mode ew of
            SeekPatch {hdrOff, hdrLen} =>
              if Word8Vector.length hdrBytes <> hdrLen then
                fail (Lha.IoError, SOME (#name (#eh ew)), SOME hdrOff,
                      "header length changed during seek-backpatch (enable emit64BitSizes for >= 4 GiB entries)")
              else ArchiveIo.patchAt (#sink w, hdrOff, Word8VectorSlice.full hdrBytes)
          | BufferedPipe buf =>
              (ArchiveIo.writeBytes (#sink w, hdrBytes);
               ArchiveIo.writeBytes (#sink w, ByteBuf.toVector buf))
        val () = #closed ew := true
        val () = #entryOpen w := false
      in () end

  fun addEntry (w : writer) (eh : Lha.entry_header, data : Word8Vector.vector) : unit =
    let
      val () = ensureWriterReady w
      val opts = #opts w
      val (mUsed, compBytes, origSz, crc16) =
        case #kind eh of
          LhaFormat.Directory => (LhaFormat.Lhd, Word8Vector.fromList [], IntInf.fromInt 0, 0w0)
        | LhaFormat.Symlink _ => (LhaFormat.Lhd, Word8Vector.fromList [], IntInf.fromInt 0, 0w0)
        | LhaFormat.File =>
            if Word8Vector.length data = 0 then (LhaFormat.Lh0, data, IntInf.fromInt 0, 0w0)
            else
              let
                val reqM = Option.getOpt (#method eh, #defaultMethod opts)
                val (mU, c) =
                  case reqM of
                    LhaFormat.Lh0 => (LhaFormat.Lh0, data)
                  | LhaFormat.Lz4 => (LhaFormat.Lz4, data)
                  | LhaFormat.Pm0 => (LhaFormat.Pm0, data)
                  | LhaFormat.Lhd => (LhaFormat.Lhd, Word8Vector.fromList [])
                  | _ =>
                      (case mapToLzhMethod reqM of
                         SOME lzhM =>
                           if not (Lzh.canEncode lzhM) then
                             fail (Lha.UnsupportedMethod (LhaFormat.methodToTag reqM), SOME (#name eh), NONE,
                                   "cannot encode " ^ LhaFormat.methodToTag reqM)
                           else
                             let val comp = Lzh.compress lzhM data
                             in if #fallbackToStore opts andalso Word8Vector.length comp >= Word8Vector.length data
                                then (LhaFormat.Lh0, data) else (reqM, comp) end
                       | NONE => fail (Lha.UnsupportedMethod (LhaFormat.methodToTag reqM), SOME (#name eh), NONE,
                                       "unsupported LHA method " ^ LhaFormat.methodToTag reqM))
              in (mU, c, IntInf.fromInt (Word8Vector.length data), Crc16.ibmCompute data) end
      val wire = buildWireHeader (opts, eh, mUsed, IntInf.fromInt (Word8Vector.length compBytes), origSz, crc16)
      val hdrBytes =
        LhaFormat.encodeHeader {header = wire, encoding = #encoding opts}
        handle Fail msg => fail (Lha.CorruptHeader, SOME (#name eh), NONE, msg)
    in
      ArchiveIo.writeBytes (#sink w, hdrBytes);
      ArchiveIo.writeBytes (#sink w, compBytes)
    end

  fun addDirectory (w : writer) (name : string) : unit =
    let
      val base = Lha.makeEntryHeader name
      val eh = {
        name = #name base, kind = LhaFormat.Directory, method = SOME LhaFormat.Lhd,
        level = #level base, mtime = #mtime base, atime = #atime base, ctime = #ctime base,
        dosTime = #dosTime base, unixMode = SOME 0wx41ED, dosAttrs = SOME 0wx10,
        uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
        comment = "", extraHeaders = []
      }
    in addEntry w (eh, Word8Vector.fromList []) end

  fun addSymlink (w : writer) {name : string, target : string, mtime : DateTime.instant option} : unit =
    let
      val base = Lha.makeEntryHeader name
      val eh = {
        name = #name base, kind = LhaFormat.Symlink target, method = SOME LhaFormat.Lhd,
        level = #level base, mtime = mtime, atime = NONE, ctime = NONE,
        dosTime = NONE, unixMode = SOME 0wxA1FF, dosAttrs = SOME 0wx20,
        uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
        comment = "", extraHeaders = []
      }
    in addEntry w (eh, Word8Vector.fromList []) end

  fun copyRawEntryWith (w : writer) (arch : Lha.archive, e : Lha.entry, ov : {
      name : string option,
      level : LhaFormat.header_level option,
      comment : string option,
      mtime : DateTime.instant option,
      unixMode : Word32.word option,
      extraHeaders : LhaFormat.ext_header list option
    }) : unit =
    let
      val () = ensureWriterReady w
      val orig = #header e
      val newMtime = case #mtime ov of SOME t => SOME t | NONE => #mtimeUtc orig
      val newDos = case #mtime ov of SOME t => SOME (DateTime.instantToUtcPlain t) | NONE => #mtimeDos orig
      val newHdr : LhaFormat.header = {
        level = Option.getOpt (#level ov, #level orig),
        method = #method orig,
        hostOs = #hostOs orig,
        kind = #kind orig,
        name = Option.getOpt (#name ov, #name orig),
        rawFilename = Word8Vector.fromList [],
        rawDirectory = Word8Vector.fromList [],
        comment = Option.getOpt (#comment ov, #comment orig),
        compressedSize = #compressedSize orig,
        uncompressedSize = #uncompressedSize orig,
        crc16 = #crc16 orig,
        commonCrc16 = NONE,
        dosAttrs = #dosAttrs orig,
        mtimeDos = newDos,
        mtimeUtc = newMtime,
        atimeUtc = #atimeUtc orig,
        ctimeUtc = #ctimeUtc orig,
        unixMode = case #unixMode ov of SOME m => SOME m | NONE => #unixMode orig,
        uid = #uid orig,
        gid = #gid orig,
        userName = #userName orig,
        groupName = #groupName orig,
        codepage = #codepage orig,
        extendedHeaders = Option.getOpt (#extraHeaders ov, #extendedHeaders orig)
      }
      val hdrBytes =
        LhaFormat.encodeHeader {header = newHdr, encoding = #encoding (#opts w)}
        handle Fail msg => fail (Lha.CorruptHeader, SOME (#name newHdr), NONE, msg)
    in
      ArchiveIo.writeBytes (#sink w, hdrBytes);
      Lha.streamRawCompressed (arch, e, fn sl => ArchiveIo.writeSlice (#sink w, sl))
    end

  fun copyRawEntry (w : writer) (arch : Lha.archive, e : Lha.entry) : unit =
    copyRawEntryWith w (arch, e, {name = NONE, level = NONE, comment = NONE, mtime = NONE, unixMode = NONE, extraHeaders = NONE})

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else if !(#entryOpen w) then fail (Lha.IoError, NONE, NONE, "cannot finish LhaStream writer with open entry")
    else
      (ArchiveIo.writeBytes (#sink w, LhaFormat.endOfArchiveByte);
       ArchiveIo.flushSink (#sink w);
       ArchiveIo.closeSink (#sink w);
       #finished w := true)

  (* ===================================================================== *)
  (* Streaming Pull Reader (1-byte chunk invariant across Levels 0-3)      *)
  (* ===================================================================== *)

  datatype dec_engine =
      DecEmpty
    | DecStore
    | DecLzh of Lzh.inflater

  type stream_entry = {
    hdr : LhaFormat.header,
    engine : dec_engine,
    compRem : IntInf.int ref,
    outProd : IntInf.int ref,
    crc16 : Word32.word ref,
    outBuf : ByteBuf.t,
    outPos : int ref,
    done : bool ref,
    readerRef : {
      readMore : int -> Word8Vector.vector,
      skipMore : IntInf.int -> unit,
      lims : Lha.limits,
      totalUncomp : IntInf.int ref
    }
  }

  type reader = {
    opts : Lha.read_options,
    pull : unit -> Word8Vector.vector,
    buf : Word8Vector.vector ref,
    pos : int ref,
    eof : bool ref,
    streamOff : IntInf.int ref,
    started : bool ref,
    atEoa : bool ref,
    entriesRead : int ref,
    totalUncomp : IntInf.int ref,
    seen : StringSet.set ref,
    activeEntry : stream_entry option ref
  }

  fun newReader (opts : Lha.read_options) (pull : unit -> Word8Vector.vector) : reader = {
    opts = opts,
    pull = pull,
    buf = ref (Word8Vector.fromList []),
    pos = ref 0,
    eof = ref false,
    streamOff = ref (IntInf.fromInt 0),
    started = ref false,
    atEoa = ref false,
    entriesRead = ref 0,
    totalUncomp = ref (IntInf.fromInt 0),
    seen = ref StringSet.empty,
    activeEntry = ref NONE
  }

  fun readFromInstream (opts : Lha.read_options) (ins : BinIO.instream) : reader =
    newReader opts (fn () => BinIO.inputN (ins, 32768))

  fun readFromBytes (opts : Lha.read_options) (data : Word8Vector.vector) : reader =
    let
      val off = ref 0
      val n = Word8Vector.length data
    in
      newReader opts (fn () =>
        if !off >= n then Word8Vector.fromList []
        else
          let val take = Int.min (32768, n - !off)
              val v = Word8VectorSlice.vector (Word8VectorSlice.slice (data, !off, SOME take))
          in off := !off + take; v end)
    end

  fun avail (r : reader) = Word8Vector.length (!(#buf r)) - !(#pos r)

  fun ensure (r : reader, want : int) : int =
    if avail r >= want orelse !(#eof r) then avail r
    else
      let
        val rem = avail r
        val carry = if rem > 0 then [Word8VectorSlice.vector (Word8VectorSlice.slice (!(#buf r), !(#pos r), SOME rem))] else []
        fun fill (got, chunks) =
          if got >= want orelse !(#eof r) then
            (if null chunks then #buf r := Word8Vector.fromList []
             else #buf r := Word8Vector.concat (List.rev chunks);
             #pos r := 0;
             got)
          else
            let val c = (#pull r) ()
                val cl = Word8Vector.length c
            in
              if cl = 0 then (#eof r := true; fill (got, chunks))
              else fill (got + cl, c :: chunks)
            end
      in fill (rem, carry) end

  fun peekBytes (r : reader, n : int) : Word8Vector.vector =
    let val got = ensure (r, n)
        val take = Int.min (got, n)
    in Word8VectorSlice.vector (Word8VectorSlice.slice (!(#buf r), !(#pos r), SOME take)) end

  fun takeBytes (r : reader, n : int) : Word8Vector.vector =
    let val got = ensure (r, n)
    in
      if got < n then fail (Lha.Truncated, NONE, SOME (!(#streamOff r)), "unexpected EOF in LhaStream")
      else
        let val v = Word8VectorSlice.vector (Word8VectorSlice.slice (!(#buf r), !(#pos r), SOME n))
        in #pos r := !(#pos r) + n; #streamOff r := IntInf.+ (!(#streamOff r), IntInf.fromInt n); v end
    end

  fun takeUpTo (r : reader, n : int) : Word8Vector.vector =
    let val got = ensure (r, Int.min (n, 4096))
        val take = Int.min (got, n)
    in
      if take = 0 then Word8Vector.fromList []
      else
        let val v = Word8VectorSlice.vector (Word8VectorSlice.slice (!(#buf r), !(#pos r), SOME take))
        in #pos r := !(#pos r) + take; #streamOff r := IntInf.+ (!(#streamOff r), IntInf.fromInt take); v end
    end

  fun skipN (r : reader, n : IntInf.int) : unit =
    if IntInf.<= (n, IntInf.fromInt 0) then ()
    else
      let
        val take = if IntInf.< (n, IntInf.fromInt 32768) then IntInf.toInt n else 32768
        val _ = takeBytes (r, take)
      in skipN (r, IntInf.- (n, IntInf.fromInt take)) end

  fun looksLikeMethodTag (v : Word8Vector.vector, i : int) =
    Word8Vector.length v >= i + 5 andalso
    Word8Vector.sub (v, i) = 0wx2D andalso Word8Vector.sub (v, i + 4) = 0wx2D andalso
    LhaFormat.isKnownMethodTag (Byte.unpackStringVec (Word8VectorSlice.slice (v, i, SOME 5)))

  fun skipEntry (se : stream_entry) : unit =
    if !(#done se) then ()
    else
      let val rem = !(#compRem se)
      in
        if IntInf.> (rem, IntInf.fromInt 0) then
          ((#skipMore (#readerRef se)) rem; #compRem se := IntInf.fromInt 0)
        else ();
        #done se := true
      end

  fun entryInfo (se : stream_entry) = #hdr se

  fun verifyEntryComplete (se : stream_entry) =
    let
      val hdr = #hdr se
      val nm = #name hdr
      val rem = !(#compRem se)
      val () =
        if IntInf.> (rem, IntInf.fromInt 0) then
          ((#skipMore (#readerRef se)) rem; #compRem se := IntInf.fromInt 0)
        else ()
      val () =
        case #engine se of
          DecLzh inf =>
            (Lzh.finishInflate inf
             handle Deflate.CompressError {code, message, ...} =>
               if code = "OUTPUT-LIMIT" then fail (Lha.OutputLimitExceeded, SOME nm, NONE, message)
               else if code = "TRUNCATED" then fail (Lha.Truncated, SOME nm, NONE, message)
               else fail (Lha.CorruptHeader, SOME nm, NONE, message))
        | _ => ()
    in
      if !(#outProd se) <> #uncompressedSize hdr then
        fail (Lha.SizeMismatch, SOME nm, NONE, "LhaStream decompressed size mismatch")
      else if #kind hdr = LhaFormat.File andalso #uncompressedSize hdr <> IntInf.fromInt 0
              andalso !(#crc16 se) <> #crc16 hdr then
        fail (Lha.ChecksumMismatch, SOME nm, NONE, "LhaStream CRC-16-IBM mismatch")
      else #done se := true
    end

  fun readChunk (se : stream_entry, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 then Word8Vector.fromList []
    else
      let
        val nm = #name (#hdr se)
        val lims = #lims (#readerRef se)
        val totR = #totalUncomp (#readerRef se)

        fun onOut sl =
          let
            val n = Word8VectorSlice.length sl
            val nextE = IntInf.+ (!(#outProd se), IntInf.fromInt n)
            val nextT = IntInf.+ (!totR, IntInf.fromInt n)
            val () =
              case #maxEntryUncompressed lims of
                SOME m => if IntInf.> (nextE, m) then fail (Lha.OutputLimitExceeded, SOME nm, NONE, "LhaStream entry exceeds maxEntryUncompressed") else ()
              | NONE => ()
            val () =
              case #maxTotalUncompressed lims of
                SOME m => if IntInf.> (nextT, m) then fail (Lha.OutputLimitExceeded, SOME nm, NONE, "LhaStream total exceeds maxTotalUncompressed") else ()
              | NONE => ()
          in
            #outProd se := nextE;
            totR := nextT;
            #crc16 se := Crc16.ibmUpdateSlice (!(#crc16 se), sl);
            ByteBuf.pushSlice (#outBuf se, sl)
          end

        fun drainBuffered () =
          let
            val availOut = ByteBuf.length (#outBuf se) - !(#outPos se)
          in
            if availOut <= 0 then Word8Vector.fromList []
            else
              let
                val full = ByteBuf.toVector (#outBuf se)
                val take = Int.min (maxBytes, availOut)
                val out = Word8VectorSlice.vector (Word8VectorSlice.slice (full, !(#outPos se), SOME take))
                val newPos = !(#outPos se) + take
              in
                if newPos >= ByteBuf.length (#outBuf se) then (ByteBuf.clear (#outBuf se); #outPos se := 0)
                else #outPos se := newPos;
                out
              end
          end

        fun pump () =
          if ByteBuf.length (#outBuf se) - !(#outPos se) > 0 then drainBuffered ()
          else if !(#done se) then Word8Vector.fromList []
          else
            case #engine se of
              DecEmpty => (verifyEntryComplete se; Word8Vector.fromList [])
            | DecStore =>
                let val rem = !(#compRem se)
                in
                  if IntInf.<= (rem, IntInf.fromInt 0) then (verifyEntryComplete se; Word8Vector.fromList [])
                  else
                    let
                      val want = if IntInf.< (rem, IntInf.fromInt maxBytes) then IntInf.toInt rem else maxBytes
                      val chunk = (#readMore (#readerRef se)) want
                      val got = Word8Vector.length chunk
                    in
                      if got = 0 then fail (Lha.Truncated, SOME nm, NONE, "truncated stored LHA stream")
                      else
                        (#compRem se := IntInf.- (rem, IntInf.fromInt got);
                         onOut (Word8VectorSlice.full chunk);
                         drainBuffered ())
                    end
                end
            | DecLzh inf =>
                let
                  val rem = !(#compRem se)
                in
                  if #finished (Lzh.inflaterStats inf) then (verifyEntryComplete se; drainBuffered ())
                  else if IntInf.<= (rem, IntInf.fromInt 0) then (verifyEntryComplete se; drainBuffered ())
                  else
                    let
                      val want = if IntInf.< (rem, IntInf.fromInt 4096) then IntInf.toInt rem else 4096
                      val chunk = (#readMore (#readerRef se)) want
                      val got = Word8Vector.length chunk
                    in
                      if got = 0 then fail (Lha.Truncated, SOME nm, NONE, "truncated compressed LHA stream")
                      else
                        let
                          val () = #compRem se := IntInf.- (rem, IntInf.fromInt got)
                          val {finished, ...} =
                            Lzh.inflateInto (inf, Word8VectorSlice.full chunk, onOut)
                            handle Deflate.CompressError {code, message, ...} =>
                              if code = "OUTPUT-LIMIT" then fail (Lha.OutputLimitExceeded, SOME nm, NONE, message)
                              else if code = "TRUNCATED" then fail (Lha.Truncated, SOME nm, NONE, message)
                              else fail (Lha.CorruptHeader, SOME nm, NONE, message)
                        in
                          if finished then verifyEntryComplete se else ();
                          if ByteBuf.length (#outBuf se) - !(#outPos se) > 0 then drainBuffered ()
                          else pump ()
                        end
                    end
                end
      in pump () end

  fun readAll (se : stream_entry) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      fun lp () =
        let val c = readChunk (se, 32768)
        in if Word8Vector.length c = 0 then ByteBuf.toVector buf else (ByteBuf.pushBytes (buf, c); lp ()) end
    in lp () end

  fun readHeaderSeq (r : reader) : Word8Vector.vector option =
    let
      val lims = #limits (#opts r)
      val maxH = #maxHeaderBytes lims
      val maxExt = #maxExtendedHeaders lims
      val p1 = peekBytes (r, 1)
    in
      if Word8Vector.length p1 = 0 then (#atEoa r := true; NONE)
      else
        let
          val b0 = Word8Vector.sub (p1, 0)
          val p7 = peekBytes (r, 7)
          val isUnpaddedLvl2 = b0 = 0w0 andalso Word8Vector.length p7 = 7 andalso looksLikeMethodTag (p7, 2)
        in
          if b0 = 0w0 andalso not isUnpaddedLvl2 then
            (ignore (takeBytes (r, 1)); #atEoa r := true; NONE)
          else
            let
              val off0 = !(#streamOff r)
              val got22 = ensure (r, 22)
            in
              if got22 < 22 then
                if #allowTrailingBytes lims andalso !(#entriesRead r) > 0 then (#atEoa r := true; NONE)
                else fail (Lha.Truncated, NONE, SOME off0, "truncated LHA stream header (< 22 bytes)")
              else
                let
                  val lead22 = takeBytes (r, 22)
                  val lvl = Word8.toInt (Word8Vector.sub (lead22, 20))
                  val acc = ByteBuf.new 128
                  val () = ByteBuf.pushBytes (acc, lead22)
                in
                  case lvl of
                    0 =>
                      let
                        val hLen = Word8.toInt (Word8Vector.sub (lead22, 0))
                        val totalLen = hLen + 2
                        val () = if hLen < 22 then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 0 header_len < 22") else ()
                        val () = if totalLen > maxH then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 0 header exceeds maxHeaderBytes") else ()
                        val () = ByteBuf.pushBytes (acc, takeBytes (r, totalLen - 22))
                      in SOME (ByteBuf.toVector acc) end
                  | 1 =>
                      let
                        val hLen = Word8.toInt (Word8Vector.sub (lead22, 0))
                        val baseLen = hLen + 2
                        val () = if hLen < 25 then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 1 header_len < 25") else ()
                        val () = if baseLen > maxH then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 1 header exceeds maxHeaderBytes") else ()
                        val restBase = takeBytes (r, baseLen - 22)
                        val () = ByteBuf.pushBytes (acc, restBase)
                        val baseVec = ByteBuf.toVector acc
                        val skipLeft = ref (Word32.toLargeInt (Binary.getU32LE (baseVec, 7)))
                        val firstExt = Binary.getU16LE (baseVec, baseLen - 2)
                        fun rdExts (el, cnt) =
                          if el = 0 then ()
                          else if cnt >= maxExt then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 1 extended header count exceeds limit")
                          else if el < 3 then fail (Lha.CorruptExtendedHeader, NONE, SOME off0, "Level 1 extended header len < 3")
                          else if IntInf.> (IntInf.fromInt el, !skipLeft) then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 1 ext_len exceeds skip_size")
                          else if ByteBuf.length acc + el > maxH then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 1 header exceeds maxHeaderBytes")
                          else
                            let val chunk = takeBytes (r, el)
                            in
                              ByteBuf.pushBytes (acc, chunk);
                              skipLeft := IntInf.- (!skipLeft, IntInf.fromInt el);
                              rdExts (Binary.getU16LE (chunk, el - 2), cnt + 1)
                            end
                        val () = rdExts (firstExt, 0)
                      in SOME (ByteBuf.toVector acc) end
                  | 2 =>
                      let
                        val hLen0 = Binary.getU16LE (lead22, 0)
                        val () = if hLen0 < 26 then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 2 header_len < 26") else ()
                        val extra4 = takeBytes (r, 4)
                        val () = ByteBuf.pushBytes (acc, extra4)
                        val osByte = Word8Vector.sub (extra4, 1)
                        val hLen = if osByte = 0wx4B then hLen0 + 2 else hLen0
                        val () = if hLen > maxH then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 2 header exceeds maxHeaderBytes") else ()
                        val () = if hLen > 26 then ByteBuf.pushBytes (acc, takeBytes (r, hLen - 26)) else ()
                        val raw = ByteBuf.toVector acc
                        fun countExts (pos, cnt) =
                          if pos + 2 > hLen then ()
                          else
                            let val el = Binary.getU16LE (raw, pos)
                            in
                              if el = 0 then ()
                              else if cnt >= maxExt then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 2 extended header count exceeds limit")
                              else if el < 3 orelse pos + el > hLen then fail (Lha.CorruptExtendedHeader, NONE, SOME off0, "Level 2 corrupt extended header")
                              else countExts (pos + el, cnt + 1)
                            end
                        val () = countExts (24, 0)
                      in SOME raw end
                  | 3 =>
                      let
                        val wordSz = Binary.getU16LE (lead22, 0)
                        val () = if wordSz <> 4 then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 3 word size <> 4") else ()
                        val extra10 = takeBytes (r, 10)
                        val () = ByteBuf.pushBytes (acc, extra10)
                        val hLenInf = Word32.toLargeInt (Binary.getU32LE (extra10, 2))
                        val () =
                          if IntInf.< (hLenInf, IntInf.fromInt 32) then fail (Lha.CorruptHeader, NONE, SOME off0, "Level 3 header_len < 32")
                          else if IntInf.> (hLenInf, IntInf.fromInt maxH) then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 3 header exceeds maxHeaderBytes")
                          else ()
                        val hLen = IntInf.toInt hLenInf
                        val () = if hLen > 32 then ByteBuf.pushBytes (acc, takeBytes (r, hLen - 32)) else ()
                        val raw = ByteBuf.toVector acc
                        fun countExts (pos, cnt) =
                          if pos + 4 > hLen then ()
                          else
                            let val elInf = Word32.toLargeInt (Binary.getU32LE (raw, pos))
                            in
                              if elInf = IntInf.fromInt 0 then ()
                              else if cnt >= maxExt then fail (Lha.HeaderLimitExceeded, NONE, SOME off0, "Level 3 extended header count exceeds limit")
                              else if IntInf.< (elInf, IntInf.fromInt 5) orelse IntInf.> (IntInf.+ (IntInf.fromInt pos, elInf), IntInf.fromInt hLen) then
                                fail (Lha.CorruptExtendedHeader, NONE, SOME off0, "Level 3 corrupt extended header")
                              else countExts (pos + IntInf.toInt elInf, cnt + 1)
                            end
                        val () = countExts (28, 0)
                      in SOME raw end
                  | _ => fail (Lha.CorruptHeader, NONE, SOME off0, "unsupported LHA header level " ^ Int.toString lvl)
                end
            end
        end
    end

  fun skipPrefixIfNeeded (r : reader) : unit =
    let
      val lims = #limits (#opts r)
      val p7 = peekBytes (r, 7)
    in
      if Word8Vector.length p7 = 0 then fail (Lha.NotAnLha, NONE, SOME (IntInf.fromInt 0), "empty LHA stream")
      else if Word8Vector.length p7 = 1 andalso Word8Vector.sub (p7, 0) = 0w0 then ()
      else if looksLikeMethodTag (p7, 2) then ()
      else if not (#allowPrefixBytes lims) orelse IntInf.<= (#maxScanBytes lims, IntInf.fromInt 0) then
        fail (Lha.NotAnLha, NONE, SOME (IntInf.fromInt 0), "input does not start with LHA header")
      else
        let
          fun scan skipped =
            if IntInf.> (skipped, #maxScanBytes lims) then
              fail (Lha.NotAnLha, NONE, SOME skipped, "no LHA header found within maxScanBytes")
            else
              let val w7 = peekBytes (r, 7)
              in
                if Word8Vector.length w7 < 7 then fail (Lha.NotAnLha, NONE, SOME skipped, "no LHA header found in stream")
                else if looksLikeMethodTag (w7, 2) then ()
                else (ignore (takeBytes (r, 1)); scan (IntInf.+ (skipped, IntInf.fromInt 1)))
              end
        in scan (IntInf.fromInt 0) end
    end

  fun nextEntry (r : reader) : stream_entry option =
    let
      val () =
        case !(#activeEntry r) of
          SOME prev => (skipEntry prev; #activeEntry r := NONE)
        | NONE => ()
      val () = if not (!(#started r)) then (#started r := true; skipPrefixIfNeeded r) else ()
    in
      if !(#atEoa r) then NONE
      else
        case readHeaderSeq r of
          NONE => NONE
        | SOME raw =>
            let
              val opts = #opts r
              val lims = #limits opts
              val hdr =
                LhaFormat.parseRawHeader {
                  rawBytes = raw,
                  defaultEncoding = #defaultEncoding opts,
                  encodingOverride = #encodingOverride opts,
                  textErrorMode = #textErrorMode opts,
                  normalizeDosCase = #normalizeDosCase opts
                }
                handle Fail msg => fail (Lha.CorruptHeader, NONE, SOME (!(#streamOff r)), msg)
              val cnt = !(#entriesRead r) + 1
              val () = #entriesRead r := cnt
              val () =
                case #maxEntries lims of
                  SOME m => if cnt > m then fail (Lha.EntryLimitExceeded, SOME (#name hdr), NONE, "LhaStream exceeds maxEntries") else ()
                | NONE => ()
              val nm = #name hdr
              val () =
                if not (#allowDuplicateNames lims) andalso StringSet.member (!(#seen r), nm) then
                  fail (Lha.DuplicateEntry, SOME nm, NONE, "duplicate LHA entry name: " ^ nm)
                else #seen r := StringSet.add (!(#seen r), nm)
              val () =
                case #maxEntryUncompressed lims of
                  SOME m => if IntInf.> (#uncompressedSize hdr, m) then fail (Lha.OutputLimitExceeded, SOME nm, NONE, "entry exceeds maxEntryUncompressed") else ()
                | NONE => ()
              val () =
                case #maxCompressionRatio lims of
                  SOME ratio =>
                    if IntInf.>= (#uncompressedSize hdr, #ratioMinBytes lims) then
                      let val denom = if IntInf.<= (#compressedSize hdr, IntInf.fromInt 0) then IntInf.fromInt 1 else #compressedSize hdr
                      in if IntInf.> (#uncompressedSize hdr, IntInf.* (denom, IntInf.fromInt ratio))
                         then fail (Lha.RatioLimitExceeded, SOME nm, NONE, "LhaStream ratio limit exceeded") else () end
                    else ()
                | NONE => ()
              val engine =
                case #kind hdr of
                  LhaFormat.Directory => DecEmpty
                | LhaFormat.Symlink _ => DecEmpty
                | LhaFormat.File =>
                    if #uncompressedSize hdr = IntInf.fromInt 0 then DecEmpty
                    else
                      case #method hdr of
                        LhaFormat.Lh0 => DecStore
                      | LhaFormat.Lz4 => DecStore
                      | LhaFormat.Pm0 => DecStore
                      | LhaFormat.Lhd => DecEmpty
                      | m =>
                          (case mapToLzhMethod m of
                             SOME lzhM =>
                               DecLzh (Lzh.newInflater {
                                 method = lzhM,
                                 expectedSize = #uncompressedSize hdr,
                                 maxOutput = #maxEntryUncompressed lims
                               })
                           | NONE => fail (Lha.UnsupportedMethod (LhaFormat.methodToTag m), SOME nm, NONE,
                                           "unsupported LHA method " ^ LhaFormat.methodToTag m))
              val se : stream_entry = {
                hdr = hdr,
                engine = engine,
                compRem = ref (#compressedSize hdr),
                outProd = ref (IntInf.fromInt 0),
                crc16 = ref Crc16.ibmInit,
                outBuf = ByteBuf.new 256,
                outPos = ref 0,
                done = ref false,
                readerRef = {
                  readMore = fn n => takeUpTo (r, n),
                  skipMore = fn n => skipN (r, n),
                  lims = lims,
                  totalUncomp = #totalUncomp r
                }
              }
              val () = #activeEntry r := SOME se
            in
              SOME se
            end
    end

  fun finishReader (r : reader) : stream_summary =
    let
      fun drainEntries () =
        case nextEntry r of
          NONE => ()
        | SOME se => (skipEntry se; drainEntries ())
      val () = drainEntries ()
      fun countTrailing acc =
        let val c = takeUpTo (r, 32768)
            val n = Word8Vector.length c
        in if n = 0 then acc else countTrailing (IntInf.+ (acc, IntInf.fromInt n)) end
      val trailing = countTrailing (IntInf.fromInt 0)
      val () =
        if not (#allowTrailingBytes (#limits (#opts r))) andalso IntInf.> (trailing, IntInf.fromInt 0) then
          fail (Lha.CorruptHeader, NONE, SOME (!(#streamOff r)), "unexpected trailing bytes in LhaStream")
        else ()
    in
      {entriesRead = !(#entriesRead r), trailingBytes = trailing}
    end
end
