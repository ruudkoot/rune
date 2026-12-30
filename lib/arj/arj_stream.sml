(* Constant-memory sequential ARJ streaming writer and pull-based reader
   (docs/plans/lib/arj.md, M8).

   Implements: ARJ_STREAM *)
structure ArjStream :> ARJ_STREAM =
struct
  fun fail (kind, entry, offset, msg) =
    raise Arj.ArjError {kind = kind, entry = entry, offset = offset, message = msg}

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  (* ---- Streaming Writer ---- *)

  type stream_summary = {
    entriesRead : int,
    mainHeader : ArjFormat.main_header,
    trailingBytes : IntInf.int
  }

  type writer = {
    opts : Arj.write_options,
    sink : ByteSink.sink,
    filePath : string option,
    encoding : Encoding.scheme,
    mainHdrPos : IntInf.int,
    mainHdr : ArjFormat.main_header ref,
    maxChap : int ref,
    usedEnc : ArjFormat.encryption ref,
    activeEntry : bool ref,
    finished : bool ref
  }

  datatype comp_stream =
      CompStore
    | CompArjLz of ArjLz.deflater
    | CompHollow

  type entry_writer = {
    w : writer,
    hdrPos : IntInf.int,
    hdrTemplate : ArjFormat.local_header,
    comp : comp_stream,
    cipher : ArjCrypto.state option,
    pipeBuf : ByteBuf.t option,
    crc : Word32.word ref,
    origSize : IntInf.int ref,
    compSize : IntInf.int ref,
    closed : bool ref
  }

  fun pad3 (n : int) : string =
    if n < 10 then "00" ^ Int.toString n
    else if n < 100 then "0" ^ Int.toString n
    else Int.toString n

  fun encodeText (enc : Encoding.scheme, s : string) : Word8Vector.vector =
    Encoding.encodeString (enc, s) handle _ => Byte.stringToBytes s

  fun resolveTime (opts : Arj.write_options, mtimeOpt : DateTime.instant option,
                   dosOpt : DateTime.plain option, isUnix : bool)
      : Word32.word * DateTime.plain option * DateTime.instant option =
    let
      val instOpt =
        if #reproducible opts then SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        else
          case mtimeOpt of
            SOME t => SOME t
          | NONE =>
              (case dosOpt of
                 SOME p => SOME (DateTime.instantFromUtcPlain p)
               | NONE => #fixedTime opts)
    in
      case instOpt of
        NONE =>
          if isUnix then
            (ArchiveTime.instantToUnixU32 dosEpochInstant, SOME ArchiveTime.dosEpoch, SOME dosEpochInstant)
          else
            (ArchiveTime.encodeDosPacked32 ArchiveTime.dosEpoch, SOME ArchiveTime.dosEpoch, NONE)
      | SOME inst =>
          if isUnix then
            (ArchiveTime.instantToUnixU32 inst, SOME (DateTime.instantToUtcPlain inst), SOME inst)
          else
            let val p = Option.getOpt (dosOpt, DateTime.instantToUtcPlain inst)
            in (ArchiveTime.encodeDosPacked32 p, SOME p, SOME inst) end
    end

  fun makeMainHeader (opts : Arj.write_options, encMode : ArjFormat.encryption, lastChap : int)
      : ArjFormat.main_header =
    let
      val os = if #reproducible opts then ArjFormat.Unix else #hostOs opts
      val archVer = 11
      val isUnix = ArjFormat.usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val tInst = Option.getOpt (#fixedTime opts, dosEpochInstant)
      val rawT =
        if isUnix then ArchiveTime.instantToUnixU32 tInst
        else ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain tInst)
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val fl : ArjFormat.main_flags = {
        raw = 0w0,
        garbled = encMode <> ArjFormat.NoEncryption,
        oldSecured = false,
        ansiCodepage = #ansiCodepage opts,
        volume = false,
        arjProtect = false,
        pathSym = true,
        backup = false,
        secured = false,
        dualName = false
      }
    in
      {firstHeaderSize = ArjFormat.extendedMainFirstHeaderSize,
       archiverVer = archVer,
       minVerToExtract = 1,
       hostOs = os,
       flags = fl,
       securityVer = 0,
       reserved = Option.getOpt (#passwordModifier opts, 0w0),
       rawCreatedTime = rawT,
       rawModifiedTime = rawT,
       createdDos = SOME (DateTime.instantToUtcPlain tInst),
       createdUtc = if isUnix then SOME tInst else NONE,
       modifiedDos = SOME (DateTime.instantToUtcPlain tInst),
       modifiedUtc = if isUnix then SOME tInst else NONE,
       archiveSize = IntInf.fromInt 0,
       securityEnvelopePos = IntInf.fromInt 0,
       filespecPos = ArchivePath.filespecPosition (#archiveName opts),
       securityEnvelopeLen = 0,
       encryption = encMode,
       lastChapter = lastChap,
       protectionFactor = 0,
       flags2 = if Word8Vector.length (#prefix opts) > 0 then 0w1 else 0w0,
       rawExtraData = Word8Vector.fromList [],
       archiveName = #archiveName opts,
       rawArchiveName = encodeText (encScheme, #archiveName opts),
       comment = #comment opts,
       rawComment = encodeText (encScheme, #comment opts),
       headerCrc32 = 0w0,
       extendedHeaders = []}
    end

  fun encodeMainChecked (hdr, enc) =
    ArjFormat.encodeMainHeader {header = hdr, encoding = enc}
    handle Fail msg => fail (Arj.HeaderLimitExceeded, NONE, NONE, msg)

  fun encodeLocalChecked (hdr, enc, nm) =
    ArjFormat.encodeLocalHeader {header = hdr, encoding = enc}
    handle Fail msg => fail (Arj.HeaderLimitExceeded, SOME nm, NONE, msg)

  fun newWriterWithPath (opts : Arj.write_options, sink : ByteSink.sink, filePath : string option) : writer =
    let
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val initEnc =
        case #encryption opts of
          SOME (e, _) => e
        | NONE => ArjFormat.NoEncryption
      val () =
        if Word8Vector.length (#prefix opts) > 0 then ByteSink.writeBytes (sink, #prefix opts) else ()
      val mainPos = ByteSink.position sink
      val mHdr = makeMainHeader (opts, initEnc, 0)
      val () = ByteSink.writeBytes (sink, encodeMainChecked (mHdr, encScheme))
    in
      {opts = opts,
       sink = sink,
       filePath = filePath,
       encoding = encScheme,
       mainHdrPos = mainPos,
       mainHdr = ref mHdr,
       maxChap = ref 0,
       usedEnc = ref initEnc,
       activeEntry = ref false,
       finished = ref false}
    end

  fun newWriter (opts : Arj.write_options) (sink : ByteSink.sink) : writer =
    newWriterWithPath (opts, sink, NONE)

  fun writeToFile (opts : Arj.write_options) (path : string) : writer =
    let
      val sink = ByteSink.toFile path
        handle ex => fail (Arj.IoError, NONE, NONE, exnMessage ex)
    in
      newWriterWithPath (opts, sink, SOME path)
    end

  fun writeToOutstream (opts : Arj.write_options) (outs : BinIO.outstream) : writer =
    newWriter opts (ByteSink.toOutstream outs)

  fun writeToBytes (opts : Arj.write_options) : writer * (unit -> Word8Vector.vector) =
    let
      val (sink, done) = ByteSink.toBytes ()
      val w = newWriter opts sink
      fun finalize () =
        let val raw = done ()
        in
          case #protectionFactor opts of
            NONE => raw
          | SOME f =>
              (ArjProtect.attachBytes {archiveBytes = raw, factor = f})
              handle ArjProtect.ProtectError msg => fail (Arj.ProtectErrorKind, NONE, NONE, msg)
        end
    in
      (w, finalize)
    end

  fun makeTemplateLocalHeader (w : writer, hdr : Arj.entry_header, mUsed : ArjFormat.method,
                               isGarb : bool, pwMod : Word8.word) : ArjFormat.local_header =
    let
      val opts = #opts w
      val encScheme = #encoding w
      val os = if #reproducible opts then ArjFormat.Unix else #hostOs opts
      val archVer = 11
      val isUnix = ArjFormat.usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val (rawMt, mDos, mUtc) = resolveTime (opts, #mtime hdr, #dosTime hdr, isUnix)
      val normName = ArchivePath.normalizeSeparators (#name hdr)
      val defaultMode : Word32.word =
        case #fileType hdr of
          ArjFormat.Directory => if isUnix then 0wx41ED else 0wx10
        | ArjFormat.UnixSpecial => 0wxA1FF
        | _ => if isUnix then 0wx81A4 else 0wx20
      val fMode = if #reproducible opts then defaultMode else Option.getOpt (#fileMode hdr, defaultMode)
      val minVer =
        case #fileType hdr of
          ArjFormat.UnixSpecial => 11
        | ArjFormat.Directory => 3
        | _ => 1
      val firstSz =
        if #emitR9Timestamps opts andalso not (#reproducible opts) then ArjFormat.r9LocalFirstHeaderSize
        else ArjFormat.minFirstHeaderSize
      val fl : ArjFormat.local_flags = {
        raw = 0w0,
        garbled = isGarb,
        volume = false,
        extFile = false,
        pathSym = true,
        backup = false,
        dualName = false
      }
    in
      {firstHeaderSize = firstSz,
       archiverVer = archVer,
       minVerToExtract = minVer,
       hostOs = os,
       flags = fl,
       method = mUsed,
       fileType = #fileType hdr,
       passwordModifier = pwMod,
       rawMtime = rawMt,
       mtimeDos = mDos,
       mtimeUtc = mUtc,
       atimeDos = Option.map DateTime.instantToUtcPlain (#atime hdr),
       atimeUtc = #atime hdr,
       ctimeDos = Option.map DateTime.instantToUtcPlain (#ctime hdr),
       ctimeUtc = #ctime hdr,
       compressedSize = IntInf.fromInt 0,
       uncompressedSize = IntInf.fromInt 0,
       crc32 = 0w0,
       filespecPos = ArchivePath.filespecPosition normName,
       fileMode = fMode,
       firstChapter = #firstChapter hdr,
       lastChapter = #lastChapter hdr,
       extFilePos = IntInf.fromInt 0,
       origSizeFull = NONE,
       rawExtraData = Word8Vector.fromList [],
       name = normName,
       rawName = encodeText (encScheme, normName),
       altName = NONE,
       comment = #comment hdr,
       rawComment = encodeText (encScheme, #comment hdr),
       headerCrc32 = 0w0,
       extendedHeaders = #extendedHeaders hdr}
    end

  fun updateMainTrackers (w : writer, nm : string, lastChap : int, encOpt : (ArjFormat.encryption * string) option) =
    (if lastChap > !(#maxChap w) then #maxChap w := lastChap else ();
     case encOpt of
       SOME (enc, _) =>
         if enc <> ArjFormat.NoEncryption andalso !(#usedEnc w) = ArjFormat.NoEncryption then
           (if not (ByteSink.isSeekable (#sink w)) andalso enc <> ArjFormat.StandardGarble then
              fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode enc), SOME nm, NONE,
                    "non-seekable ARJ writer requires write_options.encryption to be set for GOST modes")
            else #usedEnc w := enc)
         else ()
     | NONE => ())

  fun beginEntry (w : writer) (hdr : Arj.entry_header) : entry_writer =
    if !(#finished w) then fail (Arj.IoError, SOME (#name hdr), NONE, "writer already finished")
    else if !(#activeEntry w) then fail (Arj.IoError, SOME (#name hdr), NONE, "previous entry not ended")
    else
      let
        val opts = #opts w
        val isSpecial =
          case #fileType hdr of
            ArjFormat.Directory => true
          | ArjFormat.VolumeLabel => true
          | ArjFormat.ChapterLabel => true
          | ArjFormat.UnixSpecial => true
          | _ => false
        val reqM = if isSpecial then ArjFormat.Store else Option.getOpt (#method hdr, #defaultMethod opts)
        val encOpt = case #encryption hdr of SOME x => SOME x | NONE => #encryption opts
        val () = updateMainTrackers (w, #name hdr, #lastChapter hdr, encOpt)
        val isUnix = ArjFormat.usesUnixTimestamps {
          hostOs = if #reproducible opts then ArjFormat.Unix else #hostOs opts,
          archiverVer = 11
        }
        val (rawMt, _, _) = resolveTime (opts, #mtime hdr, #dosTime hdr, isUnix)
        val pwMod =
          case #passwordModifier hdr of
            SOME b => b
          | NONE => Option.getOpt (#passwordModifier opts, Word8.fromInt (Word32.toInt (Word32.andb (rawMt, 0wxFF))))
        val (isGarb, cipherOpt) =
          case encOpt of
            NONE => (false, NONE)
          | SOME (ArjFormat.NoEncryption, _) => (false, NONE)
          | SOME (encMode, pw) =>
              if isSpecial then (false, NONE)
              else
                (true,
                 SOME (ArjCrypto.initEncrypt {
                   mode = encMode, password = pw, passwordModifier = pwMod, rawMtime = rawMt
                 } handle ArjCrypto.CryptoError {message, ...} =>
                     fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode encMode), SOME (#name hdr), NONE, message)))

        val comp =
          if isSpecial then CompHollow
          else
            case reqM of
              ArjFormat.Store => CompStore
            | ArjFormat.CompressedMost => CompArjLz (ArjLz.newDeflater ArjLz.Method1)
            | ArjFormat.Compressed => CompArjLz (ArjLz.newDeflater ArjLz.Method2)
            | ArjFormat.CompressedFaster => CompArjLz (ArjLz.newDeflater ArjLz.Method3)
            | ArjFormat.CompressedFastest => CompArjLz (ArjLz.newDeflater ArjLz.Method4)
            | ArjFormat.NoDataNoCrc => CompHollow
            | ArjFormat.NoData => CompHollow
            | ArjFormat.UnknownMethod c =>
                fail (Arj.UnsupportedMethod c, SOME (#name hdr), NONE, "unsupported ARJ compression method " ^ Int.toString c)

        val tmpl = makeTemplateLocalHeader (w, hdr, reqM, isGarb, pwMod)
        val sink = #sink w
        val (hdrPos, pipeBufOpt) =
          if ByteSink.isSeekable sink then
            let
              val pos = ByteSink.position sink
              val () = ByteSink.writeBytes (sink, encodeLocalChecked (tmpl, #encoding w, #name hdr))
            in (pos, NONE) end
          else
            (IntInf.fromInt 0,
             SOME (ByteBuf.newBounded {initial = 4096, maxBytes = #maxStreamBufferBytes opts}))
        val () = #activeEntry w := true
      in
        {w = w,
         hdrPos = hdrPos,
         hdrTemplate = tmpl,
         comp = comp,
         cipher = cipherOpt,
         pipeBuf = pipeBufOpt,
         crc = ref Crc32.init,
         origSize = ref (IntInf.fromInt 0),
         compSize = ref (IntInf.fromInt 0),
         closed = ref false}
      end

  fun emitWire (ew : entry_writer, compBytes : Word8Vector.vector) : unit =
    if Word8Vector.length compBytes = 0 then ()
    else
      let
        val wire =
          case #cipher ew of
            NONE => compBytes
          | SOME st => ArjCrypto.transformSlice (st, Word8VectorSlice.full compBytes)
        val n = Word8Vector.length wire
        val () = #compSize ew := IntInf.+ (!(#compSize ew), IntInf.fromInt n)
      in
        case #pipeBuf ew of
          SOME buf =>
            (ByteBuf.pushBytes (buf, wire)
             handle ByteBuf.CapacityExceeded =>
               fail (Arj.OutputLimitExceeded, SOME (#name (#hdrTemplate ew)), NONE,
                     "non-seekable stream entry exceeds maxStreamBufferBytes"))
        | NONE => ByteSink.writeBytes (#sink (#w ew), wire)
      end

  fun writeChunk (ew : entry_writer, sl : Word8VectorSlice.slice) : unit =
    if !(#closed ew) then fail (Arj.IoError, SOME (#name (#hdrTemplate ew)), NONE, "entry writer already closed")
    else
      let
        val n = Word8VectorSlice.length sl
      in
        if n = 0 then ()
        else
          (case #comp ew of
             CompHollow =>
               (#origSize ew := IntInf.+ (!(#origSize ew), IntInf.fromInt n);
                #crc ew := Crc32.updateSlice (!(#crc ew), sl))
           | CompStore =>
               (#origSize ew := IntInf.+ (!(#origSize ew), IntInf.fromInt n);
                #crc ew := Crc32.updateSlice (!(#crc ew), sl);
                emitWire (ew, Word8VectorSlice.vector sl))
           | CompArjLz def =>
               (#origSize ew := IntInf.+ (!(#origSize ew), IntInf.fromInt n);
                #crc ew := Crc32.updateSlice (!(#crc ew), sl);
                emitWire (ew, ArjLz.deflateChunk (def, sl))))
      end

  fun endEntry (ew : entry_writer) : unit =
    if !(#closed ew) then ()
    else
      let
        val () = #closed ew := true
        val () = #activeEntry (#w ew) := false
        val () =
          case #comp ew of
            CompArjLz def => emitWire (ew, ArjLz.finishDeflate def)
          | _ => ()
        val tmpl = #hdrTemplate ew
        val finalOrig = !(#origSize ew)
        val finalComp = !(#compSize ew)
        val finalCrc =
          case #method tmpl of
            ArjFormat.NoDataNoCrc => 0w0
          | _ => if finalOrig = IntInf.fromInt 0 then 0w0 else Crc32.finish (!(#crc ew))
        val fl0 = #flags tmpl
        val finalFlags : ArjFormat.local_flags = {
          raw = #raw fl0,
          garbled = #garbled fl0 andalso IntInf.> (finalComp, IntInf.fromInt 0),
          volume = #volume fl0,
          extFile = #extFile fl0,
          pathSym = #pathSym fl0,
          backup = #backup fl0,
          dualName = #dualName fl0
        }
        val finalHdr : ArjFormat.local_header = {
          firstHeaderSize = #firstHeaderSize tmpl,
          archiverVer = #archiverVer tmpl,
          minVerToExtract = #minVerToExtract tmpl,
          hostOs = #hostOs tmpl,
          flags = finalFlags,
          method = #method tmpl,
          fileType = #fileType tmpl,
          passwordModifier = #passwordModifier tmpl,
          rawMtime = #rawMtime tmpl,
          mtimeDos = #mtimeDos tmpl,
          mtimeUtc = #mtimeUtc tmpl,
          atimeDos = #atimeDos tmpl,
          atimeUtc = #atimeUtc tmpl,
          ctimeDos = #ctimeDos tmpl,
          ctimeUtc = #ctimeUtc tmpl,
          compressedSize = finalComp,
          uncompressedSize = finalOrig,
          crc32 = finalCrc,
          filespecPos = #filespecPos tmpl,
          fileMode = #fileMode tmpl,
          firstChapter = #firstChapter tmpl,
          lastChapter = #lastChapter tmpl,
          extFilePos = #extFilePos tmpl,
          origSizeFull = #origSizeFull tmpl,
          rawExtraData = #rawExtraData tmpl,
          name = #name tmpl,
          rawName = #rawName tmpl,
          altName = #altName tmpl,
          comment = #comment tmpl,
          rawComment = #rawComment tmpl,
          headerCrc32 = 0w0,
          extendedHeaders = #extendedHeaders tmpl
        }
        val hdrBytes = encodeLocalChecked (finalHdr, #encoding (#w ew), #name tmpl)
        val sink = #sink (#w ew)
      in
        case #pipeBuf ew of
          SOME buf =>
            (ByteSink.writeBytes (sink, hdrBytes);
             ByteSink.writeBytes (sink, ByteBuf.toVector buf))
        | NONE =>
            ByteSink.patchAt (sink, #hdrPos ew, Word8VectorSlice.full hdrBytes)
      end

  fun addEntry (w : writer) (hdr : Arj.entry_header, data : Word8Vector.vector) : unit =
    if !(#finished w) then fail (Arj.IoError, SOME (#name hdr), NONE, "writer already finished")
    else if !(#activeEntry w) then fail (Arj.IoError, SOME (#name hdr), NONE, "previous entry not ended")
    else
      let
        val opts = #opts w
        val isSpecial =
          case #fileType hdr of
            ArjFormat.Directory => true
          | ArjFormat.VolumeLabel => true
          | ArjFormat.ChapterLabel => true
          | ArjFormat.UnixSpecial => true
          | _ => false
        val reqM = if isSpecial then ArjFormat.Store else Option.getOpt (#method hdr, #defaultMethod opts)
        val (mUsed, comp0) =
          if isSpecial orelse Word8Vector.length data = 0 then (ArjFormat.Store, Word8Vector.fromList [])
          else
            let
              fun tryLz lzM =
                let val c = ArjLz.compress lzM data
                in if #fallbackToStore opts andalso Word8Vector.length c >= Word8Vector.length data then (ArjFormat.Store, data) else (reqM, c) end
            in
              case reqM of
                ArjFormat.Store => (ArjFormat.Store, data)
              | ArjFormat.CompressedMost => tryLz ArjLz.Method1
              | ArjFormat.Compressed => tryLz ArjLz.Method2
              | ArjFormat.CompressedFaster => tryLz ArjLz.Method3
              | ArjFormat.CompressedFastest => tryLz ArjLz.Method4
              | ArjFormat.NoDataNoCrc => (ArjFormat.NoDataNoCrc, Word8Vector.fromList [])
              | ArjFormat.NoData => (ArjFormat.NoData, Word8Vector.fromList [])
              | ArjFormat.UnknownMethod c => fail (Arj.UnsupportedMethod c, SOME (#name hdr), NONE, "unsupported method")
            end
        val encOpt = case #encryption hdr of SOME x => SOME x | NONE => #encryption opts
        val () = updateMainTrackers (w, #name hdr, #lastChapter hdr, encOpt)
        val isUnix = ArjFormat.usesUnixTimestamps {
          hostOs = if #reproducible opts then ArjFormat.Unix else #hostOs opts,
          archiverVer = 11
        }
        val (rawMt, _, _) = resolveTime (opts, #mtime hdr, #dosTime hdr, isUnix)
        val pwMod =
          case #passwordModifier hdr of
            SOME b => b
          | NONE => Option.getOpt (#passwordModifier opts, Word8.fromInt (Word32.toInt (Word32.andb (rawMt, 0wxFF))))
        val (isGarb, wire) =
          case encOpt of
            NONE => (false, comp0)
          | SOME (ArjFormat.NoEncryption, _) => (false, comp0)
          | SOME (encMode, pw) =>
              if isSpecial orelse Word8Vector.length comp0 = 0 then (false, comp0)
              else
                (true,
                 ArjCrypto.encryptBytes {mode = encMode, password = pw, passwordModifier = pwMod, rawMtime = rawMt} comp0
                 handle ArjCrypto.CryptoError {message, ...} =>
                   fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode encMode), SOME (#name hdr), NONE, message))
        val origSz = if isSpecial then IntInf.fromInt 0 else IntInf.fromInt (Word8Vector.length data)
        val crc = if isSpecial orelse mUsed = ArjFormat.NoDataNoCrc then 0w0 else Crc32.compute data
        val tmpl = makeTemplateLocalHeader (w, hdr, mUsed, isGarb, pwMod)
        val lh : ArjFormat.local_header = {
          firstHeaderSize = #firstHeaderSize tmpl,
          archiverVer = #archiverVer tmpl,
          minVerToExtract = #minVerToExtract tmpl,
          hostOs = #hostOs tmpl,
          flags = #flags tmpl,
          method = mUsed,
          fileType = #fileType tmpl,
          passwordModifier = pwMod,
          rawMtime = #rawMtime tmpl,
          mtimeDos = #mtimeDos tmpl,
          mtimeUtc = #mtimeUtc tmpl,
          atimeDos = #atimeDos tmpl,
          atimeUtc = #atimeUtc tmpl,
          ctimeDos = #ctimeDos tmpl,
          ctimeUtc = #ctimeUtc tmpl,
          compressedSize = IntInf.fromInt (Word8Vector.length wire),
          uncompressedSize = origSz,
          crc32 = crc,
          filespecPos = #filespecPos tmpl,
          fileMode = #fileMode tmpl,
          firstChapter = #firstChapter tmpl,
          lastChapter = #lastChapter tmpl,
          extFilePos = IntInf.fromInt 0,
          origSizeFull = NONE,
          rawExtraData = Word8Vector.fromList [],
          name = #name tmpl,
          rawName = #rawName tmpl,
          altName = NONE,
          comment = #comment tmpl,
          rawComment = #rawComment tmpl,
          headerCrc32 = 0w0,
          extendedHeaders = #extendedHeaders tmpl
        }
      in
        ByteSink.writeBytes (#sink w, encodeLocalChecked (lh, #encoding w, #name tmpl));
        ByteSink.writeBytes (#sink w, wire)
      end

  fun addDirectory (w : writer) (name : string) : unit =
    let
      val h0 = Arj.makeEntryHeader name
      val hdr : Arj.entry_header = {
        name = #name h0, fileType = ArjFormat.Directory, method = SOME ArjFormat.Store,
        mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
        comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
        encryption = NONE, passwordModifier = NONE
      }
    in
      addEntry w (hdr, Word8Vector.fromList [])
    end

  fun addSymlink (w : writer) {name : string, target : string, mtime : DateTime.instant option} : unit =
    let
      val hdr : Arj.entry_header = {
        name = name, fileType = ArjFormat.UnixSpecial, method = SOME ArjFormat.Store,
        mtime = mtime, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0wxA1FF,
        comment = "", extendedHeaders = [ArjFormat.ExtUnixSpecial (ArjFormat.UxSymlink target)],
        firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
      }
    in
      addEntry w (hdr, Word8Vector.fromList [])
    end

  fun addChapterMark (w : writer) {chapter : int, mtime : DateTime.instant option} : unit =
    let
      val () = if chapter < 1 orelse chapter > 250 then fail (Arj.CorruptChapter, NONE, NONE, "chapter must be in 1..250") else ()
      val hdr : Arj.entry_header = {
        name = "<<<" ^ pad3 chapter ^ ">>>",
        fileType = ArjFormat.ChapterLabel,
        method = SOME ArjFormat.Store,
        mtime = mtime, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0w0,
        comment = "", extendedHeaders = [],
        firstChapter = chapter, lastChapter = chapter,
        encryption = NONE, passwordModifier = NONE
      }
    in
      addEntry w (hdr, Word8Vector.fromList [])
    end

  fun copyRawEntryWith (w : writer) (arch : Arj.archive, e : Arj.entry,
      ov : {name : string option, comment : string option, mtime : DateTime.instant option,
            fileMode : Word32.word option, firstChapter : int option, lastChapter : int option,
            extendedHeaders : ArjFormat.ext_header list option}) : unit =
    if !(#finished w) then fail (Arj.IoError, SOME (#name e), NONE, "writer already finished")
    else if !(#activeEntry w) then fail (Arj.IoError, SOME (#name e), NONE, "previous entry not ended")
    else
      let
        val nm = ArchivePath.normalizeSeparators (Option.getOpt (#name ov, #name e))
        val comm = Option.getOpt (#comment ov, #comment e)
        val encScheme = #encoding w
        val rawNm = case #name ov of SOME _ => encodeText (encScheme, nm) | NONE => #rawName e
        val rawCm = case #comment ov of SOME _ => encodeText (encScheme, comm) | NONE => #rawComment e
        val isUnix = ArjFormat.usesUnixTimestamps {hostOs = #hostOs e, archiverVer = #archiverVer e}
        val (rawMt, mDos, mUtc) =
          case #mtime ov of
            NONE => (#rawMtime e, #mtimeDos e, #mtimeUtc e)
          | SOME inst =>
              if isUnix then (ArchiveTime.instantToUnixU32 inst, SOME (DateTime.instantToUtcPlain inst), SOME inst)
              else (ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain inst), SOME (DateTime.instantToUtcPlain inst), SOME inst)
        val fc = Option.getOpt (#firstChapter ov, #firstChapter e)
        val lc = Option.getOpt (#lastChapter ov, #lastChapter e)
        val () = if lc > !(#maxChap w) then #maxChap w := lc else ()
        val () =
          if #garbled (#flags e) andalso !(#usedEnc w) = ArjFormat.NoEncryption then
            #usedEnc w := #encryption e
          else ()
        val exts = Option.getOpt (#extendedHeaders ov, #extendedHeaders e)
        val fMode = Option.getOpt (#fileMode ov, #fileMode e)
        val firstSz =
          if Option.isSome (#atimeUtc e) orelse Option.isSome (#ctimeUtc e) then ArjFormat.r9LocalFirstHeaderSize
          else ArjFormat.minFirstHeaderSize
        val fl0 = #flags e
        val cleanFlags : ArjFormat.local_flags = {
          raw = #raw fl0,
          garbled = #garbled fl0,
          volume = false,
          extFile = false,
          pathSym = true,
          backup = #backup fl0,
          dualName = false
        }
        val lh : ArjFormat.local_header = {
          firstHeaderSize = firstSz,
          archiverVer = #archiverVer e,
          minVerToExtract = #minVerToExtract e,
          hostOs = #hostOs e,
          flags = cleanFlags,
          method = #method e,
          fileType = #fileType e,
          passwordModifier = #passwordModifier e,
          rawMtime = rawMt,
          mtimeDos = mDos,
          mtimeUtc = mUtc,
          atimeDos = Option.map DateTime.instantToUtcPlain (#atimeUtc e),
          atimeUtc = #atimeUtc e,
          ctimeDos = Option.map DateTime.instantToUtcPlain (#ctimeUtc e),
          ctimeUtc = #ctimeUtc e,
          compressedSize = #compressedSize e,
          uncompressedSize = #uncompressedSize e,
          crc32 = #crc32 e,
          filespecPos = ArchivePath.filespecPosition nm,
          fileMode = fMode,
          firstChapter = fc,
          lastChapter = lc,
          extFilePos = IntInf.fromInt 0,
          origSizeFull = NONE,
          rawExtraData = Word8Vector.fromList [],
          name = nm,
          rawName = rawNm,
          altName = NONE,
          comment = comm,
          rawComment = rawCm,
          headerCrc32 = 0w0,
          extendedHeaders = exts
        }
        val sink = #sink w
      in
        ByteSink.writeBytes (sink, encodeLocalChecked (lh, encScheme, nm));
        Arj.streamRawCompressed (arch, e, fn sl => ByteSink.writeSlice (sink, sl))
      end

  fun copyRawEntry (w : writer) (arch : Arj.archive, e : Arj.entry) : unit =
    copyRawEntryWith w (arch, e, {
      name = NONE, comment = NONE, mtime = NONE, fileMode = NONE,
      firstChapter = NONE, lastChapter = NONE, extendedHeaders = NONE
    })

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else if !(#activeEntry w) then fail (Arj.IoError, NONE, NONE, "cannot finish writer while entry is open")
    else
      let
        val () = #finished w := true
        val sink = #sink w
        val () = ByteSink.writeBytes (sink, ArjFormat.endOfArchiveMarker)
        val () =
          if ByteSink.isSeekable sink then
            let
              val oldM = !(#mainHdr w)
              val curChap = !(#maxChap w)
              val curEnc = !(#usedEnc w)
            in
              if curChap <> #lastChapter oldM orelse curEnc <> #encryption oldM then
                let
                  val updated = makeMainHeader (#opts w, curEnc, curChap)
                  val bytes = encodeMainChecked (updated, #encoding w)
                in
                  ByteSink.patchAt (sink, #mainHdrPos w, Word8VectorSlice.full bytes)
                end
              else ()
            end
          else ()
        val () = ByteSink.flush sink
        val () = ByteSink.close sink
        val () =
          case (#filePath w, #protectionFactor (#opts w)) of
            (SOME path, SOME f) =>
              let
                val raw = FileIo.readBytes path
                  handle ex => fail (Arj.IoError, NONE, NONE, exnMessage ex)
                val prot =
                  ArjProtect.attachBytes {archiveBytes = raw, factor = f}
                  handle ArjProtect.ProtectError msg => fail (Arj.ProtectErrorKind, NONE, NONE, msg)
              in
                FileIo.writeBytesAtomic (path, prot)
                handle ex => fail (Arj.IoError, NONE, NONE, exnMessage ex)
              end
          | _ => ()
      in
        ()
      end

  fun writeVolumes (opts : Arj.write_options) {maxVolumeBytes, openVolumeSink, entries} : int =
    let
      val vols = Arj.createVolumes opts {maxVolumeBytes = maxVolumeBytes, specs = entries}
      fun emitAll (idx, []) = idx
        | emitAll (idx, v :: rest) =
            let
              val sink = openVolumeSink idx
              val () =
                (ByteSink.writeBytes (sink, v);
                 ByteSink.flush sink;
                 ByteSink.close sink)
                handle ex => (ByteSink.close sink; raise ex)
            in
              emitAll (idx + 1, rest)
            end
    in
      emitAll (0, vols)
    end

  (* ---- Streaming Pull Reader ---- *)

  fun pullTakeExact (pb : PullBuf.t, n : int, errMsg : string) : Word8Vector.vector =
    PullBuf.takeExact (pb, n)
    handle PullBuf.UnexpectedEof _ =>
      fail (Arj.Truncated, NONE, SOME (PullBuf.totalRead pb), errMsg)

  fun readExtHeadersPull (pb : PullBuf.t, lims : Arj.limits) : ArjFormat.ext_header list =
    let
      val maxCnt = #maxExtendedHeaders lims
      val maxBytes = IntInf.fromInt (#maxExtendedHeaderBytes lims)
      fun finishPending (NONE, acc) = acc
        | finishPending (SOME (pid, chunksRev), acc) =
            ArjFormat.decodeExtHeader (pid, Word8Vector.concat (List.rev chunksRev)) :: acc
      fun loop (cnt, bytesAcc, pendingOpt, acc) =
        let
          val len2 = pullTakeExact (pb, 2, "truncated extended header length")
          val extLen = Binary.getU16LE (len2, 0)
        in
          if extLen = 0 then List.rev (finishPending (pendingOpt, acc))
          else
            let
              val cnt' = cnt + 1
              val bytes' = IntInf.+ (bytesAcc, IntInf.fromInt extLen)
              val () =
                if cnt' > maxCnt orelse IntInf.> (bytes', maxBytes) then
                  fail (Arj.HeaderLimitExceeded, NONE, SOME (PullBuf.totalRead pb), "extended headers exceed limits")
                else ()
              val blk = pullTakeExact (pb, extLen, "truncated extended header block")
              val crc4 = pullTakeExact (pb, 4, "truncated extended header CRC-32")
              val () =
                if Binary.getU32LE (crc4, 0) <> Crc32.compute blk then
                  fail (Arj.CorruptExtendedHeader, NONE, SOME (PullBuf.totalRead pb), "extended header CRC-32 mismatch")
                else ()
            in
              if extLen < 2 then
                loop (cnt', bytes', NONE, ArjFormat.ExtUnknown {id = 0w0, data = blk} :: finishPending (pendingOpt, acc))
              else
                let
                  val id = Word8Vector.sub (blk, 0)
                  val cont = Word8Vector.sub (blk, 1) <> 0w0
                  val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (blk, 2, NONE))
                  val (nextP, nextA) =
                    case pendingOpt of
                      SOME (pid, chunks) =>
                        if pid = id then
                          if cont then (SOME (pid, payload :: chunks), acc)
                          else (NONE, ArjFormat.decodeExtHeader (pid, Word8Vector.concat (List.rev (payload :: chunks))) :: acc)
                        else
                          let val acc1 = finishPending (pendingOpt, acc)
                          in if cont then (SOME (id, [payload]), acc1) else (NONE, ArjFormat.decodeExtHeader (id, payload) :: acc1) end
                    | NONE =>
                        if cont then (SOME (id, [payload]), acc) else (NONE, ArjFormat.decodeExtHeader (id, payload) :: acc)
                in
                  loop (cnt', bytes', nextP, nextA)
                end
            end
        end
    in
      loop (0, IntInf.fromInt 0, NONE, [])
    end

  datatype decomp_state =
      DecStore
    | DecArjLz of ArjLz.inflater
    | DecEmpty

  type reader = {
    opts : Arj.read_options,
    pb : PullBuf.t,
    mainHdr : ArjFormat.main_header,
    entriesRead : int ref,
    totalUncomp : IntInf.int ref,
    seenNames : StringSet.set ref,
    isChapterArchive : bool,
    eoaReached : bool ref,
    active : (unit -> unit) option ref
  }

  type stream_entry = {
    r : reader,
    hdr : ArjFormat.local_header,
    encryption : ArjFormat.encryption,
    compRem : IntInf.int ref,
    origOut : IntInf.int ref,
    crc : Word32.word ref,
    pw : string option ref,
    started : bool ref,
    cipher : ArjCrypto.state option ref,
    decomp : decomp_state option ref,
    outQueue : Word8Vector.vector ref,
    outPos : int ref,
    done : bool ref
  }

  fun newReader (opts : Arj.read_options) (pull : unit -> Word8Vector.vector) : reader =
    let
      val lims = #limits opts
      val pb = PullBuf.fromChunks {
        nextChunk = fn () =>
          let val v = pull ()
          in if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v) end,
        maxBytes = NONE
      }
      val maxH = Int.min (#maxHeaderBytes lims, ArjFormat.maxBasicHeaderSize)
      val maxScan = if #allowPrefixBytes lims then #maxScanBytes lims else IntInf.fromInt 0
      val sawTruncAtZero = ref false

      fun tryReadMain (scanned : IntInf.int) : ArjFormat.main_header =
        if PullBuf.ensure (pb, 4) < 4 then
          if scanned = IntInf.fromInt 0 orelse !sawTruncAtZero then
            fail (Arj.Truncated, NONE, SOME scanned, "truncated ARJ main header")
          else
            fail (Arj.NotAnArj, NONE, SOME scanned, "no valid ARJ main header found within maxScanBytes")
        else
          let
            val b0 = Option.valOf (PullBuf.peekByte (pb, 0))
            val b1 = Option.valOf (PullBuf.peekByte (pb, 1))
            val bSz = Word8.toInt (Option.valOf (PullBuf.peekByte (pb, 2))) +
                      256 * Word8.toInt (Option.valOf (PullBuf.peekByte (pb, 3)))
          in
            if b0 = 0wx60 andalso b1 = 0wxEA andalso bSz >= ArjFormat.minFirstHeaderSize + 2 andalso bSz <= maxH then
              if PullBuf.ensure (pb, 4 + bSz + 4) < 4 + bSz + 4 then
                (if scanned = IntInf.fromInt 0 then sawTruncAtZero := true else ();
                 if IntInf.< (scanned, maxScan) then
                   (ignore (PullBuf.drop (pb, IntInf.fromInt 1)); tryReadMain (IntInf.+ (scanned, IntInf.fromInt 1)))
                 else
                   fail (Arj.Truncated, NONE, SOME scanned, "truncated ARJ main header body"))
              else
                let
                  val basic = Word8Vector.tabulate (bSz, fn i => Option.valOf (PullBuf.peekByte (pb, 4 + i)))
                  val crc4 = Word8Vector.tabulate (4, fn i => Option.valOf (PullBuf.peekByte (pb, 4 + bSz + i)))
                  val firstSz = Word8.toInt (Word8Vector.sub (basic, 0))
                  val fType = Word8.toInt (Word8Vector.sub (basic, 6))
                  val storedCrc = Binary.getU32LE (crc4, 0)
                in
                  if firstSz >= ArjFormat.minFirstHeaderSize andalso firstSz <= bSz - 2
                     andalso fType = 2 andalso Crc32.compute basic = storedCrc then
                    let
                      val _ = PullBuf.drop (pb, IntInf.fromInt (4 + bSz + 4))
                      val exts = readExtHeadersPull (pb, lims)
                    in
                      ArjFormat.parseMainHeaderBasic {
                        basicBytes = basic,
                        headerCrc32 = storedCrc,
                        extendedHeaders = exts,
                        encodingOverride = #encodingOverride opts,
                        textErrorMode = #textErrorMode opts
                      }
                    end
                  else if IntInf.< (scanned, maxScan) then
                    (ignore (PullBuf.drop (pb, IntInf.fromInt 1)); tryReadMain (IntInf.+ (scanned, IntInf.fromInt 1)))
                  else
                    fail (Arj.CorruptHeader, NONE, SOME scanned, "invalid ARJ main header")
                end
            else if IntInf.< (scanned, maxScan) then
              (ignore (PullBuf.drop (pb, IntInf.fromInt 1)); tryReadMain (IntInf.+ (scanned, IntInf.fromInt 1)))
            else if b0 = 0wx60 andalso b1 = 0wxEA andalso bSz = 0 then
              fail (Arj.CorruptHeader, NONE, SOME scanned, "missing ARJ main header (starts with EOA)")
            else if !sawTruncAtZero then
              fail (Arj.Truncated, NONE, SOME (IntInf.fromInt 0), "truncated ARJ main header")
            else
              fail (Arj.NotAnArj, NONE, SOME scanned, "missing ARJ main header signature")
          end

      val mHdr = tryReadMain (IntInf.fromInt 0)
    in
      {opts = opts,
       pb = pb,
       mainHdr = mHdr,
       entriesRead = ref 0,
       totalUncomp = ref (IntInf.fromInt 0),
       seenNames = ref StringSet.empty,
       isChapterArchive = #lastChapter mHdr > 0,
       eoaReached = ref false,
       active = ref NONE}
    end

  fun readFromInstream (opts : Arj.read_options) (ins : BinIO.instream) : reader =
    newReader opts (fn () => BinIO.inputN (ins, 32768))

  fun readFromBytes (opts : Arj.read_options) (data : Word8Vector.vector) : reader =
    let
      val sent = ref false
    in
      newReader opts (fn () =>
        if !sent then Word8Vector.fromList [] else (sent := true; data))
    end

  fun mainHeader (r : reader) : ArjFormat.main_header = #mainHdr r

  fun skipEntry (se : stream_entry) : unit =
    if !(#done se) then ()
    else
      let
        val pb = #pb (#r se)
        fun drain () =
          let val rem = !(#compRem se)
          in
            if IntInf.<= (rem, IntInf.fromInt 0) then ()
            else
              let
                val take = if IntInf.< (rem, IntInf.fromInt 32768) then IntInf.toInt rem else 32768
                val _ = pullTakeExact (pb, take, "truncated compressed payload while skipping entry")
              in
                #compRem se := IntInf.- (rem, IntInf.fromInt take);
                drain ()
              end
          end
      in
        drain ();
        #done se := true;
        #active (#r se) := NONE
      end

  fun nextEntry (r : reader) : stream_entry option =
    let
      val () =
        case !(#active r) of
          SOME finishPrev => finishPrev ()
        | NONE => ()
    in
      if !(#eoaReached r) then NONE
      else
        let
          val pb = #pb r
          val lims = #limits (#opts r)
          val maxH = Int.min (#maxHeaderBytes lims, ArjFormat.maxBasicHeaderSize)
          val sig4 = pullTakeExact (pb, 4, "unexpected EOF waiting for ARJ local header")
          val id = Binary.getU16LE (sig4, 0)
          val bSz = Binary.getU16LE (sig4, 2)
        in
          if id <> ArjFormat.headerId then
            fail (Arj.CorruptHeader, NONE, SOME (PullBuf.totalRead pb), "invalid ARJ local header signature")
          else if bSz = 0 then
            (#eoaReached r := true; NONE)
          else if bSz < ArjFormat.minFirstHeaderSize + 2 orelse bSz > maxH then
            fail (Arj.CorruptHeader, NONE, SOME (PullBuf.totalRead pb), "ARJ local header size out of bounds")
          else
            let
              val basic = pullTakeExact (pb, bSz, "truncated ARJ local header body")
              val firstSz = Word8.toInt (Word8Vector.sub (basic, 0))
              val () =
                if firstSz < ArjFormat.minFirstHeaderSize orelse firstSz > bSz - 2 then
                  fail (Arj.CorruptHeader, NONE, SOME (PullBuf.totalRead pb), "ARJ local first_hdr_size out of bounds")
                else ()
              val crc4 = pullTakeExact (pb, 4, "truncated ARJ local header CRC-32")
              val storedCrc = Binary.getU32LE (crc4, 0)
              val () =
                if Crc32.compute basic <> storedCrc then
                  fail (Arj.CorruptHeader, NONE, SOME (PullBuf.totalRead pb), "ARJ local header CRC-32 mismatch")
                else ()
              val exts = readExtHeadersPull (pb, lims)
              val mHdr = #mainHdr r
              val lh = ArjFormat.parseLocalHeaderBasic {
                basicBytes = basic,
                headerCrc32 = storedCrc,
                extendedHeaders = exts,
                mainAnsiCodepage = #ansiCodepage (#flags mHdr),
                mainDualName = #dualName (#flags mHdr),
                encodingOverride = #encodingOverride (#opts r),
                textErrorMode = #textErrorMode (#opts r)
              }
              val cnt = !(#entriesRead r) + 1
              val () = #entriesRead r := cnt
              val () =
                case #maxEntries lims of
                  SOME m => if cnt > m then fail (Arj.EntryLimitExceeded, SOME (#name lh), NONE, "entry limit exceeded") else ()
                | NONE => ()
              val () =
                case #fileType lh of
                  ArjFormat.ChapterLabel => ()
                | _ =>
                    if not (#allowDuplicateNames lims) andalso not (#isChapterArchive r)
                       andalso StringSet.member (!(#seenNames r), #name lh) then
                      fail (Arj.DuplicateEntry, SOME (#name lh), NONE, "duplicate ARJ entry name: " ^ #name lh)
                    else
                      #seenNames r := StringSet.add (!(#seenNames r), #name lh)
              val enc =
                if not (#garbled (#flags lh)) then ArjFormat.NoEncryption
                else if #encryption mHdr = ArjFormat.NoEncryption then ArjFormat.StandardGarble
                else #encryption mHdr
              val se : stream_entry = {
                r = r,
                hdr = lh,
                encryption = enc,
                compRem = ref (#compressedSize lh),
                origOut = ref (IntInf.fromInt 0),
                crc = ref Crc32.init,
                pw = ref NONE,
                started = ref false,
                cipher = ref NONE,
                decomp = ref NONE,
                outQueue = ref (Word8Vector.fromList []),
                outPos = ref 0,
                done = ref false
              }
              val () = #active r := SOME (fn () => skipEntry se)
            in
              SOME se
            end
        end
    end

  fun entryInfo (se : stream_entry) : ArjFormat.local_header = #hdr se
  fun setPassword (se : stream_entry, pw : string) : unit = #pw se := SOME pw

  fun startStreamEntry (se : stream_entry) : unit =
    if !(#started se) then ()
    else
      let
        val () = #started se := true
        val lh = #hdr se
        val nm = #name lh
        val lims = #limits (#opts (#r se))
        val isEnc = #garbled (#flags lh)
        val () =
          case #maxEntryUncompressed lims of
            SOME m => if IntInf.> (#uncompressedSize lh, m) then fail (Arj.OutputLimitExceeded, SOME nm, NONE, "entry exceeds maxEntryUncompressed") else ()
          | NONE => ()
        val () =
          case #maxTotalUncompressed lims of
            SOME m =>
              if IntInf.> (IntInf.+ (!(#totalUncomp (#r se)), #uncompressedSize lh), m) then
                fail (Arj.OutputLimitExceeded, SOME nm, NONE, "archive total uncompressed size exceeds maxTotalUncompressed")
              else ()
          | NONE => ()
        val () =
          case #maxCompressionRatio lims of
            SOME ratio =>
              if IntInf.>= (#uncompressedSize lh, #ratioMinBytes lims) then
                let val denom = if IntInf.<= (#compressedSize lh, IntInf.fromInt 0) then IntInf.fromInt 1 else #compressedSize lh
                in
                  if IntInf.> (#uncompressedSize lh, IntInf.* (denom, IntInf.fromInt ratio)) then
                    fail (Arj.RatioLimitExceeded, SOME nm, NONE, "ARJ entry compression ratio exceeds maxCompressionRatio")
                  else ()
                end
              else ()
          | NONE => ()
        val () =
          if isEnc andalso not (#allowEncrypted lims) then
            fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption se)), SOME nm, NONE, "encrypted entries disallowed")
          else ()
        val () =
          if isEnc andalso not (Option.isSome (!(#pw se))) then
            fail (Arj.PasswordRequired, SOME nm, NONE, "password required for encrypted ARJ entry: " ^ nm)
          else ()
        val () =
          if isEnc then
            #cipher se := SOME (ArjCrypto.initDecrypt {
              mode = #encryption se,
              password = Option.valOf (!(#pw se)),
              passwordModifier = #passwordModifier lh,
              rawMtime = #rawMtime lh
            } handle ArjCrypto.CryptoError {message, ...} =>
                fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption se)), SOME nm, NONE, message))
          else ()
        val isSpecial =
          case #fileType lh of
            ArjFormat.Directory => true
          | ArjFormat.VolumeLabel => true
          | ArjFormat.ChapterLabel => true
          | ArjFormat.UnixSpecial => true
          | _ => false
        fun mkLz m =
          let
            val winSz =
              if #archiverVer lh = 51 then ArjLz.arjzWindowSize
              else if #archiverVer lh >= 11 then ArjLz.extendedWindowSize
              else ArjLz.defaultWindowSize
          in
            DecArjLz (ArjLz.newInflater {
              method = m,
              expectedSize = #uncompressedSize lh,
              maxOutput = #maxEntryUncompressed lims,
              windowSize = winSz,
              strictDistances = #strictLzssDistances lims,
              oldMethod4 = (#archiverVer lh = 1)
            })
          end
        val dec =
          if isSpecial orelse #uncompressedSize lh = IntInf.fromInt 0 then
            (if not isSpecial andalso #method lh = ArjFormat.Store andalso #compressedSize lh <> IntInf.fromInt 0 then
               fail (if isEnc then Arj.WrongPassword else Arj.SizeMismatch, SOME nm, NONE, "stored entry compressedSize <> uncompressedSize")
             else DecEmpty)
          else
            case #method lh of
              ArjFormat.Store =>
                if #compressedSize lh <> #uncompressedSize lh then
                  fail (if isEnc then Arj.WrongPassword else Arj.SizeMismatch, SOME nm, NONE, "stored entry compressedSize <> uncompressedSize")
                else DecStore
            | ArjFormat.CompressedMost => mkLz ArjLz.Method1
            | ArjFormat.Compressed => mkLz ArjLz.Method2
            | ArjFormat.CompressedFaster => mkLz ArjLz.Method3
            | ArjFormat.CompressedFastest => mkLz ArjLz.Method4
            | ArjFormat.NoDataNoCrc => DecEmpty
            | ArjFormat.NoData => DecEmpty
            | ArjFormat.UnknownMethod c => fail (Arj.UnsupportedMethod c, SOME nm, NONE, "unsupported method " ^ Int.toString c)
      in
        #decomp se := SOME dec
      end

  fun readChunk (se : stream_entry, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 then Word8Vector.fromList []
    else
      let
        val () = startStreamEntry se
        val lh = #hdr se
        val nm = #name lh
        val isEnc = #garbled (#flags lh)

        fun takeQueued () =
          let
            val q = !(#outQueue se)
            val p = !(#outPos se)
            val avail = Word8Vector.length q - p
          in
            if avail <= 0 then NONE
            else
              let val take = Int.min (maxBytes, avail)
              in
                #outPos se := p + take;
                SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (q, p, SOME take)))
              end
          end

        fun verifyEnd () =
          let
            val () = skipEntry se
            val () =
              case #fileType lh of
                ArjFormat.Directory => ()
              | ArjFormat.VolumeLabel => ()
              | ArjFormat.ChapterLabel => ()
              | ArjFormat.UnixSpecial => ()
              | _ =>
                  (case #method lh of
                     ArjFormat.NoDataNoCrc => ()
                   | ArjFormat.NoData => ()
                   | _ =>
                       let
                         val gotCrc = if !(#origOut se) = IntInf.fromInt 0 then 0w0 else Crc32.finish (!(#crc se))
                       in
                         if !(#origOut se) <> #uncompressedSize lh then
                           fail (if isEnc then Arj.WrongPassword else Arj.SizeMismatch, SOME nm, NONE, "streamed size mismatch")
                         else if gotCrc <> #crc32 lh then
                           fail (if isEnc then Arj.WrongPassword else Arj.ChecksumMismatch, SOME nm, NONE, "streamed CRC-32 mismatch")
                         else ()
                       end)
          in
            Word8Vector.fromList []
          end

        fun accountOut (n : int) : unit =
          let
            val lims = #limits (#opts (#r se))
            val nextEntry = IntInf.+ (!(#origOut se), IntInf.fromInt n)
            val nextTotal = IntInf.+ (!(#totalUncomp (#r se)), IntInf.fromInt n)
            val () =
              case #maxEntryUncompressed lims of
                SOME m => if IntInf.> (nextEntry, m) then fail (Arj.OutputLimitExceeded, SOME nm, NONE, "streamed entry exceeds maxEntryUncompressed") else ()
              | NONE => ()
            val () =
              case #maxTotalUncompressed lims of
                SOME m => if IntInf.> (nextTotal, m) then fail (Arj.OutputLimitExceeded, SOME nm, NONE, "streamed total exceeds maxTotalUncompressed") else ()
              | NONE => ()
            val () =
              case #maxCompressionRatio lims of
                SOME ratio =>
                  if IntInf.>= (nextEntry, #ratioMinBytes lims) then
                    let val denom = if IntInf.<= (#compressedSize lh, IntInf.fromInt 0) then IntInf.fromInt 1 else #compressedSize lh
                    in
                      if IntInf.> (nextEntry, IntInf.* (denom, IntInf.fromInt ratio)) then
                        fail (Arj.RatioLimitExceeded, SOME nm, NONE, "streamed entry exceeds maxCompressionRatio")
                      else ()
                    end
                  else ()
              | NONE => ()
          in
            #origOut se := nextEntry;
            #totalUncomp (#r se) := nextTotal
          end

        fun pump () =
          case takeQueued () of
            SOME v => v
          | NONE =>
              if !(#done se) then Word8Vector.fromList []
              else
                case Option.valOf (!(#decomp se)) of
                  DecEmpty => verifyEnd ()
                | DecStore =>
                    let val rem = !(#compRem se)
                    in
                      if IntInf.<= (rem, IntInf.fromInt 0) then verifyEnd ()
                      else
                        let
                          val take = Int.min (maxBytes, if IntInf.< (rem, IntInf.fromInt 32768) then IntInf.toInt rem else 32768)
                          val raw = pullTakeExact (#pb (#r se), take, "truncated stored ARJ entry")
                          val () = #compRem se := IntInf.- (rem, IntInf.fromInt take)
                          val plain =
                            case !(#cipher se) of
                              NONE => raw
                            | SOME st => ArjCrypto.transformSlice (st, Word8VectorSlice.full raw)
                          val () = accountOut (Word8Vector.length plain)
                          val () = #crc se := Crc32.update (!(#crc se), plain)
                        in
                          plain
                        end
                    end
                | DecArjLz inf =>
                    if #finished (ArjLz.inflaterStats inf) then verifyEnd ()
                    else
                    let val rem = !(#compRem se)
                    in
                      if IntInf.<= (rem, IntInf.fromInt 0) then
                        ((ArjLz.finishInflate inf
                          handle Deflate.CompressError {code, message, ...} =>
                            if isEnc then fail (Arj.WrongPassword, SOME nm, NONE, "wrong password (" ^ code ^ ")")
                            else fail (Arj.Truncated, SOME nm, NONE, message));
                         verifyEnd ())
                      else
                        let
                          val take = if IntInf.< (rem, IntInf.fromInt 8192) then IntInf.toInt rem else 8192
                          val raw = pullTakeExact (#pb (#r se), take, "truncated compressed ARJ entry")
                          val () = #compRem se := IntInf.- (rem, IntInf.fromInt take)
                          val plainIn =
                            case !(#cipher se) of
                              NONE => raw
                            | SOME st => ArjCrypto.transformSlice (st, Word8VectorSlice.full raw)
                          val {out, finished, ...} =
                            ArjLz.inflateChunk (inf, Word8VectorSlice.full plainIn)
                            handle Deflate.CompressError {code, message, ...} =>
                              if code = "OUTPUT-LIMIT" then fail (Arj.OutputLimitExceeded, SOME nm, NONE, message)
                              else if isEnc then fail (Arj.WrongPassword, SOME nm, NONE, "wrong password (" ^ code ^ ")")
                              else fail (Arj.CorruptHeader, SOME nm, NONE, message)
                          val () =
                            if Word8Vector.length out > 0 then
                              (accountOut (Word8Vector.length out);
                               #crc se := Crc32.update (!(#crc se), out);
                               #outQueue se := out;
                               #outPos se := 0)
                            else ()
                        in
                          if Word8Vector.length out > 0 then pump ()
                          else if finished then verifyEnd ()
                          else pump ()
                        end
                    end
      in
        pump ()
      end

  fun readAll (se : stream_entry) : Word8Vector.vector =
    let
      val acc = ByteBuf.new 256
      fun loop () =
        let val c = readChunk (se, 32768)
        in
          if Word8Vector.length c = 0 then ByteBuf.toVector acc
          else (ByteBuf.pushBytes (acc, c); loop ())
        end
    in
      loop ()
    end

  fun finishReader (r : reader) : stream_summary =
    let
      fun drainEntries () =
        case nextEntry r of
          NONE => ()
        | SOME se => (skipEntry se; drainEntries ())
      val () = drainEntries ()
      val pb = #pb r
      fun countTail acc =
        let val chunk = PullBuf.takeUpTo (pb, 32768)
            val n = Word8Vector.length chunk
        in
          if n = 0 then acc else countTail (IntInf.+ (acc, IntInf.fromInt n))
        end
      val tail = countTail (IntInf.fromInt 0)
      val lims = #limits (#opts r)
      val mHdr = #mainHdr r
      val () =
        if not (#allowTrailingBytes lims) andalso IntInf.> (tail, IntInf.fromInt 0) then
          let
            val explained =
              #arjProtect (#flags mHdr)
              orelse (#secured (#flags mHdr) andalso #securityEnvelopeLen mHdr > 0)
          in
            if not explained then
              fail (Arj.CorruptHeader, NONE, NONE, "unexpected trailing bytes after ARJ end-of-archive marker")
            else ()
          end
        else ()
    in
      {entriesRead = !(#entriesRead r),
       mainHeader = mHdr,
       trailingBytes = tail}
    end
end
