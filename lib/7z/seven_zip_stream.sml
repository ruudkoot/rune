(* Constant-memory 7z streaming writer and single-pass solid-block pull reader
   (docs/plans/lib/7zip.md, M8).

   Implements: SEVEN_ZIP_STREAM *)
structure SevenZipStream :> SEVEN_ZIP_STREAM =
struct
  type stream_summary = {
    entriesRead : int,
    foldersDecoded : int
  }

  fun fail (kind, entry, msg) =
    raise SevenZip.SevenZipError {kind = kind, entry = entry, offset = NONE, message = msg}

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  fun filterToMethodAndProps (f : Bcj.filter) =
    case f of
      Bcj.X86 => (SevenZipFormat.BcjX86, Word8Vector.fromList [])
    | Bcj.Arm => (SevenZipFormat.BcjArm, Word8Vector.fromList [])
    | Bcj.ArmThumb => (SevenZipFormat.BcjArmThumb, Word8Vector.fromList [])
    | Bcj.Arm64 => (SevenZipFormat.BcjArm64, Word8Vector.fromList [])
    | Bcj.PowerPc => (SevenZipFormat.BcjPpc, Word8Vector.fromList [])
    | Bcj.Sparc => (SevenZipFormat.BcjSparc, Word8Vector.fromList [])
    | Bcj.Ia64 => (SevenZipFormat.BcjIa64, Word8Vector.fromList [])
    | Bcj.RiscV => (SevenZipFormat.BcjRiscV, Word8Vector.fromList [])
    | Bcj.Delta d => (SevenZipFormat.Delta, Word8Vector.fromList [Word8.fromInt (d - 1)])
    | Bcj.Swap2 => (SevenZipFormat.Swap2, Word8Vector.fromList [])
    | Bcj.Swap4 => (SevenZipFormat.Swap4, Word8Vector.fromList [])

  fun compressSingle (m : SevenZip.write_method, plain : Word8Vector.vector) =
    case m of
      SevenZip.WriteCopy => (SevenZipFormat.Copy, Word8Vector.fromList [], plain)
    | SevenZip.WriteLzma2 (props, lvl) =>
        let val {data, dictProp} = Lzma2.compress {props = props, level = lvl} plain
        in (SevenZipFormat.Lzma2, Word8Vector.fromList [dictProp], data) end
    | SevenZip.WriteLzma (props, lvl) =>
        (SevenZipFormat.Lzma, Lzma.encodeProps5 props, Lzma.compressRaw {props = props, level = lvl, writeEndMarker = false} plain)
    | SevenZip.WritePpmd params =>
        (SevenZipFormat.Ppmd, Ppmd.encodeProps5 params, Ppmd.compress7z params plain)
    | SevenZip.WriteBzip2 lvl =>
        (SevenZipFormat.Bzip2, Word8Vector.fromList [], Bzip2.compress lvl plain)
    | SevenZip.WriteDeflate lvl =>
        (SevenZipFormat.Deflate, Word8Vector.fromList [], Deflate.compress lvl plain)
    | SevenZip.WriteZstd opts =>
        (SevenZipFormat.Zstd, Word8Vector.fromList [], Zstd.compressWith opts plain)

  fun encodeFolder (opts : SevenZip.write_options, plain : Word8Vector.vector, seedOff : Word64.word)
      : SevenZipFormat.folder * Word8Vector.vector list =
    let
      val plainSz = IntInf.fromInt (Word8Vector.length plain)
      fun maybeAes (data, extraSeed : Word64.word) =
        case #password opts of
          NONE => NONE
        | SOME pwd =>
            let
              val sOpt = Option.map (fn s => Word64.+ (Word64.+ (s, seedOff), extraSeed)) (#deterministicCryptoSeed opts)
              val ap = SevenZipCrypto.makeRandomProps {cyclesPower = #kdfCyclesPower opts, saltLen = 0, ivLen = 16, seed = sOpt}
              val ct = SevenZipCrypto.encrypt {password = pwd, props = ap, data = data}
              val c : SevenZipFormat.coder = {method = SevenZipFormat.Aes256Sha256, numInStreams = 1, numOutStreams = 1, properties = SevenZipCrypto.encodeProps ap}
            in SOME (c, IntInf.fromInt (Word8Vector.length data), ct) end
    in
      case #filter opts of
        SevenZip.FilterBcj2 =>
          let
            val {main, call, jump, range} = Bcj.encodeBcj2 plain
            val (mId, mProps, mainComp) = compressSingle (#method opts, main)
            val bcj2C : SevenZipFormat.coder = {method = SevenZipFormat.Bcj2, numInStreams = 4, numOutStreams = 1, properties = Word8Vector.fromList []}
            val mainC : SevenZipFormat.coder = {method = mId, numInStreams = 1, numOutStreams = 1, properties = mProps}
            val mainSz = IntInf.fromInt (Word8Vector.length main)
          in
            case maybeAes (mainComp, 0w17) of
              NONE =>
                ({coders = [mainC, bcj2C], bindPairs = [{inIndex = 1, outIndex = 0}],
                  packedStreamIndices = [0, 2, 3, 4], unpackSizes = [mainSz, plainSz], unpackCrc = NONE},
                 [mainComp, call, jump, range])
            | SOME (aesMain, aesMainSz, mainEnc) =>
                let
                  val (aesCall, callSz, callEnc) = Option.valOf (maybeAes (call, 0w18))
                  val (aesJump, jumpSz, jumpEnc) = Option.valOf (maybeAes (jump, 0w19))
                  val (aesRange, rangeSz, rangeEnc) = Option.valOf (maybeAes (range, 0w20))
                in
                  ({coders = [aesMain, mainC, aesCall, aesJump, aesRange, bcj2C],
                    bindPairs = [
                      {inIndex = 1, outIndex = 0},
                      {inIndex = 5, outIndex = 1},
                      {inIndex = 6, outIndex = 2},
                      {inIndex = 7, outIndex = 3},
                      {inIndex = 8, outIndex = 4}
                    ],
                    packedStreamIndices = [0, 2, 3, 4],
                    unpackSizes = [aesMainSz, mainSz, callSz, jumpSz, rangeSz, plainSz],
                    unpackCrc = NONE},
                   [mainEnc, callEnc, jumpEnc, rangeEnc])
                end
          end
      | _ =>
          let
            val (filtered, fCoderOpt) =
              case #filter opts of
                SevenZip.NoFilter => (plain, NONE)
              | SevenZip.FilterSingle f =>
                  let val (fid, fp) = filterToMethodAndProps f
                  in (Bcj.encode (f, 0w0) plain, SOME {method = fid, numInStreams = 1, numOutStreams = 1, properties = fp}) end
              | SevenZip.FilterBcj2 => (plain, NONE)
            val (mId, mProps, compBytes) = compressSingle (#method opts, filtered)
            val compC : SevenZipFormat.coder = {method = mId, numInStreams = 1, numOutStreams = 1, properties = mProps}
            val filtSz = IntInf.fromInt (Word8Vector.length filtered)
            val aesOpt = maybeAes (compBytes, 0w1)
            val (coders, unpackSizes, finalPacked) =
              case (aesOpt, fCoderOpt) of
                (NONE, NONE) => ([compC], [plainSz], compBytes)
              | (NONE, SOME fc) => ([compC, fc], [filtSz, plainSz], compBytes)
              | (SOME (ac, aSz, ct), NONE) => ([ac, compC], [aSz, plainSz], ct)
              | (SOME (ac, aSz, ct), SOME fc) => ([ac, compC, fc], [aSz, filtSz, plainSz], ct)
            val nC = List.length coders
          in
            ({coders = coders, bindPairs = List.tabulate (nC - 1, fn i => {inIndex = i + 1, outIndex = i}),
              packedStreamIndices = [0], unpackSizes = unpackSizes, unpackCrc = NONE},
             [finalPacked])
          end
    end

  fun normHeader (opts : SevenZip.write_options, eh : SevenZip.entry_header) : SevenZip.entry_header =
    if #reproducible opts then
      let
        val t = SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        val pm : Word32.word =
          case #kind eh of SevenZipFormat.Directory => 0wx41ED | SevenZipFormat.Symlink => 0wxA1FF | _ => 0wx81A4
        val wa : Word32.word = case #kind eh of SevenZipFormat.Directory => 0wx10 | _ => 0wx20
      in
        {name = ArchivePath.normalizeSeparators (#name eh), kind = #kind eh,
         ctime = NONE, atime = NONE, mtime = t, winAttrs = SOME wa, posixMode = SOME pm}
      end
    else
      {name = ArchivePath.normalizeSeparators (#name eh), kind = #kind eh,
       ctime = #ctime eh, atime = #atime eh,
       mtime = case #mtime eh of SOME t => SOME t | NONE => #fixedTime opts,
       winAttrs = #winAttrs eh,
       posixMode =
         case #kind eh of
           SevenZipFormat.Symlink =>
             SOME (Word32.orb (0wxA000, Word32.andb (Option.getOpt (#posixMode eh, 0wx01FF), 0wx0FFF)))
         | _ => #posixMode eh}

  (* ===================================================================== *)
  (* Streaming Writer                                                      *)
  (* ===================================================================== *)

  type writer = {
    opts : SevenZip.write_options,
    sink : ByteSink.sink,
    seekable : bool,
    sigOff : IntInf.int,
    pipePackBuf : ByteBuf.t option,
    packedWritten : IntInf.int ref,
    packSizesRev : IntInf.int list ref,
    foldersRev : SevenZipFormat.folder list ref,
    numSubRev : int list ref,
    subSizesRev : IntInf.int list ref,
    subCrcsRev : Word32.word option list ref,
    streamFilesRev : SevenZipFormat.raw_file_info list ref,
    emptyFilesRev : SevenZipFormat.raw_file_info list ref,
    solidBuf : ByteBuf.t,
    solidItemsRev : (SevenZip.entry_header * IntInf.int * Word32.word) list ref,
    seedSeq : Word64.word ref,
    entryOpen : bool ref,
    finished : bool ref
  }

  type entry_writer = {
    parent : writer,
    eh : SevenZip.entry_header,
    buf : ByteBuf.t,
    crc : Word32.word ref,
    closed : bool ref
  }

  fun newWriter (opts : SevenZip.write_options) (sink : ByteSink.sink) : writer =
    let
      val () = if Word8Vector.length (#prefix opts) > 0 then ByteSink.writeBytes (sink, #prefix opts) else ()
      val seekable = ByteSink.isSeekable sink
      val sigOff = ByteSink.position sink
      val () =
        if seekable then
          ByteSink.writeBytes (sink, SevenZipFormat.encodeSignatureHeader {
            nextHeaderOffset = IntInf.fromInt 0, nextHeaderSize = IntInf.fromInt 0, nextHeaderCrc = 0w0
          })
        else ()
    in
      {opts = opts, sink = sink, seekable = seekable, sigOff = sigOff,
       pipePackBuf = if seekable then NONE else SOME (ByteBuf.new 4096),
       packedWritten = ref (IntInf.fromInt 0),
       packSizesRev = ref [], foldersRev = ref [], numSubRev = ref [],
       subSizesRev = ref [], subCrcsRev = ref [],
       streamFilesRev = ref [], emptyFilesRev = ref [],
       solidBuf = ByteBuf.new 4096, solidItemsRev = ref [],
       seedSeq = ref 0w100, entryOpen = ref false, finished = ref false}
    end

  fun writeToFile opts path =
    let val sink = ByteSink.toFile path handle ex => fail (SevenZip.IoError, NONE, exnMessage ex)
    in newWriter opts sink end

  fun writeToBytes opts =
    let val (sink, done) = ByteSink.toBytes ()
    in (newWriter opts sink, done) end

  fun writeToOutstream opts outs = newWriter opts (ByteSink.toOutstream outs)

  fun ensureReady (w : writer) =
    if !(#finished w) then fail (SevenZip.IoError, NONE, "SevenZipStream writer already finished")
    else if !(#entryOpen w) then fail (SevenZip.IoError, NONE, "SevenZipStream entry still open")
    else ()

  fun writePackedSlice (w : writer, sl : Word8VectorSlice.slice) =
    let val n = Word8VectorSlice.length sl
    in
      if n = 0 then ()
      else
        (#packedWritten w := IntInf.+ (!(#packedWritten w), IntInf.fromInt n);
         case #pipePackBuf w of
           NONE => ByteSink.writeSlice (#sink w, sl)
         | SOME pb => ByteBuf.pushSlice (pb, sl))
    end

  fun flushSolidFolder (w : writer) : unit =
    let val items = List.rev (!(#solidItemsRev w))
    in
      if null items then ()
      else
        let
          val plain = ByteBuf.toVector (#solidBuf w)
          val () = ByteBuf.clear (#solidBuf w)
          val () = #solidItemsRev w := []
          val seedOff = !(#seedSeq w)
          val () = #seedSeq w := Word64.+ (seedOff, 0w7)
          val (folder, packedVecs) = encodeFolder (#opts w, plain, seedOff)
          val () = List.app (fn pv =>
            (writePackedSlice (w, Word8VectorSlice.full pv);
             #packSizesRev w := IntInf.fromInt (Word8Vector.length pv) :: !(#packSizesRev w))) packedVecs
          val () = #foldersRev w := folder :: !(#foldersRev w)
          val () = #numSubRev w := List.length items :: !(#numSubRev w)
          val () = List.app (fn (h : SevenZip.entry_header, sz, crc) =>
            (#subSizesRev w := sz :: !(#subSizesRev w);
             #subCrcsRev w := SOME crc :: !(#subCrcsRev w);
             #streamFilesRev w := {
               name = #name h, kind = #kind h, hasStream = true, size = sz, crc32 = SOME crc,
               ctime = #ctime h, atime = #atime h, mtime = #mtime h,
               winAttrs = #winAttrs h, posixMode = #posixMode h, startPos = NONE
             } :: !(#streamFilesRev w))) items
        in () end
    end

  fun shouldFlushBefore (w : writer, nextBytes : IntInf.int) : bool =
    if null (!(#solidItemsRev w)) then false
    else
      case #solid (#opts w) of
        SevenZip.SolidLimit {maxFiles, maxBytes} =>
          let
            val limF = Int.max (1, maxFiles)
            val limB = if IntInf.<= (maxBytes, IntInf.fromInt 0) then IntInf.fromInt 1 else maxBytes
          in
            List.length (!(#solidItemsRev w)) >= limF orelse
            IntInf.> (IntInf.+ (IntInf.fromInt (ByteBuf.length (#solidBuf w)), nextBytes), limB)
          end
      | _ => false

  fun shouldFlushAfter (w : writer) : bool =
    case #solid (#opts w) of
      SevenZip.NonSolid => true
    | SevenZip.Solid => false
    | SevenZip.SolidByExtension => false
    | SevenZip.SolidLimit {maxFiles, maxBytes} =>
        List.length (!(#solidItemsRev w)) >= Int.max (1, maxFiles) orelse
        IntInf.>= (IntInf.fromInt (ByteBuf.length (#solidBuf w)), maxBytes)

  fun addNormalizedEntry (w : writer, eh : SevenZip.entry_header, data : Word8Vector.vector, crcOpt : Word32.word option) : unit =
    let
      val hasPayload = (#kind eh = SevenZipFormat.File orelse #kind eh = SevenZipFormat.Symlink) andalso Word8Vector.length data > 0
    in
      if not hasPayload then
        #emptyFilesRev w := {
          name = #name eh, kind = #kind eh, hasStream = false, size = IntInf.fromInt 0, crc32 = NONE,
          ctime = #ctime eh, atime = #atime eh, mtime = #mtime eh,
          winAttrs = #winAttrs eh, posixMode = #posixMode eh, startPos = NONE
        } :: !(#emptyFilesRev w)
      else
        let
          val sz = IntInf.fromInt (Word8Vector.length data)
          val () = if shouldFlushBefore (w, sz) then flushSolidFolder w else ()
          val crc = case crcOpt of SOME c => c | NONE => Crc32.compute data
        in
          ByteBuf.pushBytes (#solidBuf w, data);
          #solidItemsRev w := (eh, sz, crc) :: !(#solidItemsRev w);
          if shouldFlushAfter w then flushSolidFolder w else ()
        end
    end

  fun addEntry (w : writer) (eh0 : SevenZip.entry_header, data : Word8Vector.vector) : unit =
    let
      val () = ensureReady w
      val eh = normHeader (#opts w, eh0)
    in
      addNormalizedEntry (w, eh, data, NONE)
    end

  fun addDirectory (w : writer) (name : string) =
    let val h0 = SevenZip.makeEntryHeader name
    in addEntry w ({name = #name h0, kind = SevenZipFormat.Directory, ctime = NONE, atime = NONE, mtime = NONE,
                    winAttrs = SOME 0wx10, posixMode = SOME 0wx41ED}, Word8Vector.fromList []) end

  fun addSymlink (w : writer) {name : string, target : string, mtime : DateTime.instant option} =
    addEntry w ({name = name, kind = SevenZipFormat.Symlink, ctime = NONE, atime = NONE, mtime = mtime,
                 winAttrs = SOME 0wx20, posixMode = SOME 0wxA1FF}, Byte.stringToBytes target)

  fun addAntiItem (w : writer) (name : string) =
    addEntry w ({name = name, kind = SevenZipFormat.AntiItem, ctime = NONE, atime = NONE, mtime = NONE,
                 winAttrs = NONE, posixMode = NONE}, Word8Vector.fromList [])

  fun beginEntry (w : writer) (eh0 : SevenZip.entry_header) : entry_writer =
    let
      val () = ensureReady w
      val eh = normHeader (#opts w, eh0)
      val () = #entryOpen w := true
    in
      {parent = w, eh = eh, buf = ByteBuf.new 1024, crc = ref Crc32.init, closed = ref false}
    end

  fun writeChunk (ew : entry_writer, sl : Word8VectorSlice.slice) =
    if !(#closed ew) then fail (SevenZip.IoError, SOME (#name (#eh ew)), "SevenZipStream entry already closed")
    else (ByteBuf.pushSlice (#buf ew, sl); #crc ew := Crc32.updateSlice (!(#crc ew), sl))

  fun endEntry (ew : entry_writer) =
    if !(#closed ew) then fail (SevenZip.IoError, SOME (#name (#eh ew)), "SevenZipStream entry already closed")
    else
      let
        val data = ByteBuf.toVector (#buf ew)
        val crc = Crc32.finish (!(#crc ew))
        val () = ByteBuf.clear (#buf ew)
        val () = #closed ew := true
        val w = #parent ew
        val () = #entryOpen w := false
      in addNormalizedEntry (w, #eh ew, data, SOME crc) end

  fun copyRawFolder (w : writer) {archive : SevenZip.archive, folderIndex : int, entries : (SevenZip.entry * SevenZip.entry_header) list} : unit =
    let
      val () = ensureReady w
      val () = flushSolidFolder w
      val fi =
        SevenZip.folderAt (archive, folderIndex)
        handle Subscript => fail (SevenZip.CorruptFolder, NONE, "folderIndex out of bounds in copyRawFolder")
      val () =
        if List.length entries <> #numEntries fi then
          fail (SevenZip.CorruptFolder, NONE, "copyRawFolder entry count disagrees with source folder")
        else ()
      val () = SevenZip.streamRawFolder (archive, folderIndex, fn sl => writePackedSlice (w, sl))
      val () = List.app (fn sz => #packSizesRev w := sz :: !(#packSizesRev w)) (#packSizes fi)
      val () = #foldersRev w := #folder fi :: !(#foldersRev w)
      val () = #numSubRev w := List.length entries :: !(#numSubRev w)
      val () = List.app (fn (origE : SevenZip.entry, newH : SevenZip.entry_header) =>
        (#subSizesRev w := #size origE :: !(#subSizesRev w);
         #subCrcsRev w := #crc32 origE :: !(#subCrcsRev w);
         #streamFilesRev w := {
           name = ArchivePath.normalizeSeparators (#name newH),
           kind = #kind newH,
           hasStream = true,
           size = #size origE,
           crc32 = #crc32 origE,
           ctime = #ctime newH, atime = #atime newH, mtime = #mtime newH,
           winAttrs = #winAttrs newH, posixMode = #posixMode newH, startPos = NONE
         } :: !(#streamFilesRev w))) entries
    in () end

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else if !(#entryOpen w) then fail (SevenZip.IoError, NONE, "cannot finish SevenZipStream writer with open entry")
    else
      let
        val () = flushSolidFolder w
        val opts = #opts w
        val allFiles = List.rev (!(#streamFilesRev w)) @ List.rev (!(#emptyFilesRev w))
        val mainStreamsOpt =
          if null (!(#foldersRev w)) then NONE
          else SOME {
            packPos = IntInf.fromInt 0,
            packSizes = List.rev (!(#packSizesRev w)),
            packCrcs = [],
            folders = List.rev (!(#foldersRev w)),
            numUnpackStreamsPerFolder = List.rev (!(#numSubRev w)),
            subStreamSizes = List.rev (!(#subSizesRev w)),
            subStreamCrcs = List.rev (!(#subCrcsRev w))
          }
        val needEncHdr = (#encryptHeaders opts andalso Option.isSome (#password opts))
        val nextHeaderBytes =
          if null allFiles andalso not needEncHdr then Word8Vector.fromList []
          else
            let
              val plainHeaderBytes = SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
                archiveProperties = [], additionalStreams = NONE, mainStreams = mainStreamsOpt,
                files = allFiles, unknownFileProperties = []
              })
            in
              if not (#compressHeaders opts) andalso not needEncHdr then plainHeaderBytes
              else
                let
                  val hdrPackPos = !(#packedWritten w)
                  val hdrOpts : SevenZip.write_options = {
                    method = if #compressHeaders opts then SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Default) else SevenZip.WriteCopy,
                    filter = SevenZip.NoFilter, solid = SevenZip.Solid,
                    compressHeaders = false,
                    password = if needEncHdr then #password opts else NONE,
                    encryptHeaders = false, kdfCyclesPower = #kdfCyclesPower opts,
                    prefix = Word8Vector.fromList [], reproducible = false, fixedTime = NONE,
                    sortEntries = false, deterministicCryptoSeed = #deterministicCryptoSeed opts
                  }
                  val (hdrFolder0, hdrPacks) = encodeFolder (hdrOpts, plainHeaderBytes, 0w9999)
                  val hdrCrc = SOME (Crc32.compute plainHeaderBytes)
                  val hdrFolder : SevenZipFormat.folder = {
                    coders = #coders hdrFolder0, bindPairs = #bindPairs hdrFolder0,
                    packedStreamIndices = #packedStreamIndices hdrFolder0,
                    unpackSizes = #unpackSizes hdrFolder0, unpackCrc = hdrCrc
                  }
                  val () = List.app (fn pv => writePackedSlice (w, Word8VectorSlice.full pv)) hdrPacks
                in
                  SevenZipFormat.encodeNextHeader (SevenZipFormat.EncodedHeader {
                    packPos = hdrPackPos,
                    packSizes = List.map (fn pv => IntInf.fromInt (Word8Vector.length pv)) hdrPacks,
                    packCrcs = [],
                    folders = [hdrFolder],
                    numUnpackStreamsPerFolder = [1],
                    subStreamSizes = [IntInf.fromInt (Word8Vector.length plainHeaderBytes)],
                    subStreamCrcs = [hdrCrc]
                  })
                end
            end
        val nhOffset = !(#packedWritten w)
        val nhSize = IntInf.fromInt (Word8Vector.length nextHeaderBytes)
        val nhCrc = if Word8Vector.length nextHeaderBytes = 0 then 0w0 else Crc32.compute nextHeaderBytes
        val sigHdr = SevenZipFormat.encodeSignatureHeader {
          nextHeaderOffset = nhOffset, nextHeaderSize = nhSize, nextHeaderCrc = nhCrc
        }
        val () =
          case #pipePackBuf w of
            NONE =>
              (ByteSink.writeBytes (#sink w, nextHeaderBytes);
               ByteSink.patchAt (#sink w, #sigOff w, Word8VectorSlice.full sigHdr))
          | SOME pb =>
              (ByteSink.writeBytes (#sink w, sigHdr);
               ByteSink.writeBytes (#sink w, ByteBuf.toVector pb);
               ByteBuf.clear pb;
               ByteSink.writeBytes (#sink w, nextHeaderBytes))
        val () = ByteSink.flush (#sink w)
        val () = ByteSink.close (#sink w)
        val () = #finished w := true
      in () end

  (* ===================================================================== *)
  (* Lazy Single-Pass Solid Sequential Pull Reader (O(1 folder) memory)    *)
  (* ===================================================================== *)

  type stream_entry = {
    entry : SevenZip.entry,
    loadData : unit -> Word8Vector.vector,
    loaded : Word8Vector.vector option ref,
    pos : int ref,
    exhausted : bool ref
  }

  type reader = {
    arch : SevenZip.archive,
    ownsArch : bool,
    closed : bool ref,
    maxTotalOpt : IntInf.int option,
    totalDecoded : IntInf.int ref,
    queue : SevenZip.entry list ref,
    curFolder : (int * (int * Word8Vector.vector) vector) option ref,
    entriesRead : int ref,
    foldersDecoded : int ref
  }

  fun bsearchEntry (vec : (int * Word8Vector.vector) vector, targetIdx : int) : Word8Vector.vector =
    let
      fun go (lo, hi) =
        if lo > hi then Word8Vector.fromList []
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, v) = Vector.sub (vec, mid)
          in
            if k = targetIdx then v
            else if k < targetIdx then go (mid + 1, hi)
            else go (lo, mid - 1)
          end
    in go (0, Vector.length vec - 1) end

  fun mkReader (arch : SevenZip.archive, owns : bool, maxTotalOpt : IntInf.int option) : reader =
    let
      val nf = SevenZip.folderCount arch
      val byFolder = Array.array (nf, [] : SevenZip.entry list)
      val noFolder = ref ([] : SevenZip.entry list)
      val () = List.app (fn e : SevenZip.entry =>
        case #folderIndex e of
          NONE => noFolder := e :: !noFolder
        | SOME fi => Array.update (byFolder, fi, e :: Array.sub (byFolder, fi))) (SevenZip.entries arch)
      fun collectFolders (fIdx, acc) =
        if fIdx >= nf then acc
        else collectFolders (fIdx + 1, List.foldl op:: acc (List.rev (Array.sub (byFolder, fIdx))))
      val orderedRev = collectFolders (0, List.foldl op:: [] (List.rev (!noFolder)))
    in
      {arch = arch, ownsArch = owns, closed = ref false,
       maxTotalOpt = maxTotalOpt, totalDecoded = ref (IntInf.fromInt 0),
       queue = ref (List.rev orderedRev), curFolder = ref NONE,
       entriesRead = ref 0, foldersDecoded = ref 0}
    end

  fun newReader (arch : SevenZip.archive) : reader = mkReader (arch, false, NONE)
  fun readFromBytes opts data = mkReader (SevenZip.openBytesWith opts data, true, #maxTotalUncompressed (#limits opts))
  fun readFromFile opts path = mkReader (SevenZip.openFileWith opts path, true, #maxTotalUncompressed (#limits opts))
  fun readFromSource opts src = mkReader (SevenZip.openSource opts src, false, #maxTotalUncompressed (#limits opts))
  fun readFromInstream opts ins = readFromBytes opts (BinIO.inputAll ins)

  fun loadFolderData (r : reader, fIdx : int, e : SevenZip.entry) : Word8Vector.vector =
    case !(#curFolder r) of
      SOME (cachedIdx, vec) =>
        if cachedIdx = fIdx then bsearchEntry (vec, #index e)
        else
          let
            val () = #curFolder r := NONE
          in loadFolderData (r, fIdx, e) end
    | NONE =>
        let
          val fi = SevenZip.folderAt (#arch r, fIdx)
          val nextTot = IntInf.+ (!(#totalDecoded r), #unpackSize fi)
          val () =
            case #maxTotalOpt r of
              SOME cap =>
                if IntInf.> (nextTot, cap) then
                  fail (SevenZip.OutputLimitExceeded, SOME (#name e),
                        "SevenZipStream total decompressed bytes exceed maxTotalUncompressed")
                else ()
            | NONE => ()
          val itemsRev = ref ([] : (int * Word8Vector.vector) list)
          val () = SevenZip.streamAll (#arch r, fn x => #folderIndex x = SOME fIdx, fn x =>
            if #size x = IntInf.fromInt 0 then
              (itemsRev := (#index x, Word8Vector.fromList []) :: !itemsRev; fn _ => ())
            else
              let
                val buf = ByteBuf.new (Int.min (65536, IntInf.toInt (IntInf.min (#size x, IntInf.fromInt 65536))))
                val rem = ref (IntInf.toInt (#size x))
              in
                fn sl =>
                  (ByteBuf.pushSlice (buf, sl);
                   rem := !rem - Word8VectorSlice.length sl;
                   if !rem <= 0 then itemsRev := (#index x, ByteBuf.toVector buf) :: !itemsRev else ())
              end)
          val vec = Vector.fromList (List.rev (!itemsRev))
          val () = #totalDecoded r := nextTot
          val () = #foldersDecoded r := !(#foldersDecoded r) + 1
          val () = #curFolder r := SOME (fIdx, vec)
        in
          bsearchEntry (vec, #index e)
        end

  fun nextEntry (r : reader) : stream_entry option =
    case !(#queue r) of
      [] => NONE
    | e :: rest =>
        let
          val () = #queue r := rest
          val () = #entriesRead r := !(#entriesRead r) + 1
          val () =
            case (!(#curFolder r), #folderIndex e) of
              (SOME (cachedIdx, _), SOME fIdx) =>
                if cachedIdx <> fIdx then #curFolder r := NONE else ()
            | (SOME _, NONE) => #curFolder r := NONE
            | _ => ()
          fun loader () =
            case #folderIndex e of
              NONE => Word8Vector.fromList []
            | SOME fIdx =>
                if #size e = IntInf.fromInt 0 then
                  (case #crc32 e of
                     SOME want =>
                       if want <> 0w0 then fail (SevenZip.ChecksumMismatch, SOME (#name e), "7z empty entry CRC-32 mismatch")
                       else Word8Vector.fromList []
                   | NONE => Word8Vector.fromList [])
                else loadFolderData (r, fIdx, e)
        in
          SOME {entry = e, loadData = loader, loaded = ref NONE, pos = ref 0, exhausted = ref false}
        end

  fun entryInfo (se : stream_entry) = #entry se

  fun ensureLoaded (se : stream_entry) : Word8Vector.vector =
    if !(#exhausted se) then Word8Vector.fromList []
    else
      case !(#loaded se) of
        SOME v => v
      | NONE =>
          let val v = (#loadData se) ()
          in #loaded se := SOME v; v end

  fun readChunk (se : stream_entry, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 orelse !(#exhausted se) then Word8Vector.fromList []
    else
      let
        val data = ensureLoaded se
        val p = !(#pos se)
        val n = Word8Vector.length data
      in
        if p >= n then (#exhausted se := true; #loaded se := NONE; Word8Vector.fromList [])
        else
          let
            val take = Int.min (maxBytes, n - p)
            val out = Word8VectorSlice.vector (Word8VectorSlice.slice (data, p, SOME take))
            val nextP = p + take
          in
            #pos se := nextP;
            if nextP >= n then (#exhausted se := true; #loaded se := NONE) else ();
            out
          end
      end

  fun readAll (se : stream_entry) =
    if !(#exhausted se) then Word8Vector.fromList []
    else
      let
        val data = ensureLoaded se
        val p = !(#pos se)
        val n = Word8Vector.length data
      in
        #pos se := n;
        #exhausted se := true;
        #loaded se := NONE;
        if p = 0 then data
        else if p >= n then Word8Vector.fromList []
        else Word8VectorSlice.vector (Word8VectorSlice.slice (data, p, NONE))
      end

  fun skipEntry (se : stream_entry) =
    (#exhausted se := true; #loaded se := NONE)

  fun finishReader (r : reader) : stream_summary =
    let
      val () = #queue r := []
      val () = #curFolder r := NONE
      val () =
        if #ownsArch r andalso not (!(#closed r)) then
          (#closed r := true; SevenZip.close (#arch r))
        else ()
    in {entriesRead = !(#entriesRead r), foldersDecoded = !(#foldersDecoded r)} end
end
