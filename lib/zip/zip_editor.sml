(* Surgical lossless ZIP archive updater.

   Implements: ZIP_EDITOR *)
structure ZipEditor :> ZIP_EDITOR =
struct
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | Recompress of string
    | Replace of string
    | Add of string
    | Remove of string

  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int,
    commentChanged : bool,
    prefixChanged : bool
  }

  type metadata_patch = {
    mtime : DateTime.instant option,
    unixMode : Word32.word option,
    comment : string option,
    extra : ZipFormat.extra_field list option,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    encryption : (ZipFormat.encryption * string) option
  }

  val emptyMetadataPatch : metadata_patch = {
    mtime = NONE,
    unixMode = NONE,
    comment = NONE,
    extra = NONE,
    method = NONE,
    deflateLevel = NONE,
    encryption = NONE
  }

  datatype payload_src =
      SrcBytes of Word8Vector.vector
    | SrcFile of string

  datatype orig_slot =
      SlotKeep of {
        entry : Zip.entry,
        renamedTo : string option,
        meta : metadata_patch,
        metaTouched : bool
      }
    | SlotReplace of {
        entry : Zip.entry,
        name : string,
        meta : metadata_patch,
        payload : payload_src
      }
    | SlotRemove of Zip.entry

  type added_item = {
    header : Zip.entry_header,
    payload : payload_src
  }

  type editor = {
    archive : Zip.archive,
    ownsArchive : bool,
    closed : bool ref,
    slots : orig_slot array,
    prepended : {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} option ref,
    additions : added_item list ref,
    commentOverride : string option ref,
    prefixOverride : Word8Vector.vector option ref
  }

  fun fail (kind, entry, msg) =
    raise Zip.ZipError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun makeEditor (arch : Zip.archive, owns : bool) : editor =
    let
      val es = Zip.entries arch
      val slots =
        Array.fromList (List.map (fn e =>
          SlotKeep {entry = e, renamedTo = NONE, meta = emptyMetadataPatch, metaTouched = false}) es)
    in
      {archive = arch,
       ownsArchive = owns,
       closed = ref false,
       slots = slots,
       prepended = ref NONE,
       additions = ref [],
       commentOverride = ref NONE,
       prefixOverride = ref NONE}
    end

  fun openBytesWith opts v = makeEditor (Zip.openBytesWith opts v, true)
  fun openBytes v = openBytesWith Zip.defaultReadOptions v
  fun openFileWith opts p = makeEditor (Zip.openFileWith opts p, true)
  fun openFile p = openFileWith Zip.defaultReadOptions p
  fun openArchive arch = makeEditor (arch, false)

  fun close (ed : editor) : unit =
    if !(#closed ed) then ()
    else
      (#closed ed := true;
       if #ownsArchive ed then Zip.close (#archive ed) else ())

  fun slotCurrentName (SlotKeep {entry, renamedTo, ...}) = Option.getOpt (renamedTo, #name entry)
    | slotCurrentName (SlotReplace {name, ...}) = name
    | slotCurrentName (SlotRemove _) = ""

  fun slotAlive (SlotRemove _) = false
    | slotAlive _ = true

  fun mergePatch (a : metadata_patch, b : metadata_patch) : metadata_patch =
    {mtime = (case #mtime b of SOME x => SOME x | NONE => #mtime a),
     unixMode = (case #unixMode b of SOME x => SOME x | NONE => #unixMode a),
     comment = (case #comment b of SOME x => SOME x | NONE => #comment a),
     extra = (case #extra b of SOME x => SOME x | NONE => #extra a),
     method = (case #method b of SOME x => SOME x | NONE => #method a),
     deflateLevel = (case #deflateLevel b of SOME x => SOME x | NONE => #deflateLevel a),
     encryption = (case #encryption b of SOME x => SOME x | NONE => #encryption a)}

  fun needsRecompress (m : metadata_patch) : bool =
    Option.isSome (#method m) orelse
    Option.isSome (#deflateLevel m) orelse
    Option.isSome (#encryption m)

  fun findLastSlotIndex (ed : editor, name : string) : int option =
    let
      val slots = #slots ed
      fun scan i =
        if i < 0 then NONE
        else
          let val sl = Array.sub (slots, i)
          in if slotAlive sl andalso slotCurrentName sl = name then SOME i else scan (i - 1) end
    in
      scan (Array.length slots - 1)
    end

  fun addBytes (ed : editor) (hdr : Zip.entry_header, data : Word8Vector.vector) : unit =
    #additions ed := {header = hdr, payload = SrcBytes data} :: !(#additions ed)

  fun prependStoredRaw (ed : editor) (spec as {name, ...} : {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option}) : unit =
    let
      val slots = #slots ed
      val n = Array.length slots
      fun dropExisting i =
        if i >= n then ()
        else
          let
            val s = Array.sub (slots, i)
            val () =
              if slotAlive s andalso slotCurrentName s = name then
                case s of
                  SlotKeep {entry, ...} => Array.update (slots, i, SlotRemove entry)
                | SlotReplace {entry, ...} => Array.update (slots, i, SlotRemove entry)
                | SlotRemove _ => ()
              else ()
          in dropExisting (i + 1) end
    in
      dropExisting 0;
      #additions ed := List.filter (fn {header, ...} => #name header <> name) (!(#additions ed));
      #prepended ed := SOME spec
    end

  fun addFile (ed : editor) (hdr : Zip.entry_header, diskPath : string) : unit =
    #additions ed := {header = hdr, payload = SrcFile diskPath} :: !(#additions ed)

  fun addDirectory (ed : editor) (name : string) : unit =
    let
      val dirName = if String.isSuffix "/" name then name else name ^ "/"
      val h0 = Zip.makeEntryHeader dirName
      val h : Zip.entry_header = {
        name = dirName, kind = ZipFormat.Directory, method = SOME ZipFormat.Store,
        deflateLevel = NONE, mtime = #mtime h0, dosTime = NONE,
        unixMode = SOME 0wx01ED, externalAttrs = NONE, comment = "", extra = [], encryption = NONE
      }
    in
      addBytes ed (h, Word8Vector.fromList [])
    end

  fun addSymlink (ed : editor) {name, target, mtime} : unit =
    let
      val h : Zip.entry_header = {
        name = name, kind = ZipFormat.Symlink, method = SOME ZipFormat.Store,
        deflateLevel = NONE, mtime = mtime, dosTime = NONE,
        unixMode = SOME 0wx01FF, externalAttrs = NONE, comment = "", extra = [], encryption = NONE
      }
    in
      addBytes ed (h, Byte.stringToBytes target)
    end

  fun replaceWithSrc (ed : editor, name : string, src : payload_src) : unit =
    case findLastSlotIndex (ed, name) of
      SOME i =>
        (case Array.sub (#slots ed, i) of
           SlotKeep {entry, renamedTo, meta, ...} =>
             Array.update (#slots ed, i, SlotReplace {
               entry = entry, name = Option.getOpt (renamedTo, #name entry),
               meta = meta, payload = src
             })
         | SlotReplace {entry, name = nm, meta, ...} =>
             Array.update (#slots ed, i, SlotReplace {entry = entry, name = nm, meta = meta, payload = src})
         | SlotRemove _ => ())
    | NONE =>
        addBytes ed (Zip.makeEntryHeader name,
          case src of
            SrcBytes v => v
          | SrcFile p =>
              let val ins = BinIO.openIn p
                  val v = BinIO.inputAll ins
              in BinIO.closeIn ins; v end)

  fun replaceBytes (ed : editor) (name, data) = replaceWithSrc (ed, name, SrcBytes data)
  fun replaceFile (ed : editor) (name, diskPath) = replaceWithSrc (ed, name, SrcFile diskPath)

  fun shouldUpdateSlot (slot : orig_slot, hdr : Zip.entry_header, data : Word8Vector.vector) : bool =
    let
      val newSize = IntInf.fromInt (Word8Vector.length data)
    in
      case slot of
        SlotKeep {entry, meta, ...} =>
          let
            val oldSize = #uncompressedSize entry
            val oldMtime = case #mtime meta of SOME t => SOME t | NONE => #utcTime entry
            val newer =
              case (#mtime hdr, oldMtime) of
                (SOME tNew, SOME tOld) => DateTime.compareInstant (tNew, tOld) = GREATER
              | (SOME _, NONE) => true
              | (NONE, _) => false
          in
            newer orelse newSize <> oldSize
          end
      | SlotReplace {meta, entry, payload, ...} =>
          let
            val oldSize =
              case payload of
                SrcBytes v => IntInf.fromInt (Word8Vector.length v)
              | SrcFile _ => ~1
            val oldMtime = case #mtime meta of SOME t => SOME t | NONE => #utcTime entry
            val newer =
              case (#mtime hdr, oldMtime) of
                (SOME tNew, SOME tOld) => DateTime.compareInstant (tNew, tOld) = GREATER
              | (SOME _, NONE) => true
              | (NONE, _) => false
          in
            newer orelse newSize <> oldSize
          end
      | SlotRemove _ => false
    end

  fun replaceSlotWithHeader (ed : editor, i : int, entry : Zip.entry, hdr : Zip.entry_header, data : Word8Vector.vector) : unit =
    let
      val patch : metadata_patch = {
        mtime = #mtime hdr,
        unixMode = #unixMode hdr,
        comment = SOME (#comment hdr),
        extra = SOME (#extra hdr),
        method = #method hdr,
        deflateLevel = #deflateLevel hdr,
        encryption = #encryption hdr
      }
    in
      Array.update (#slots ed, i, SlotReplace {
        entry = entry, name = #name hdr, meta = patch, payload = SrcBytes data
      })
    end

  fun updateBytes (ed : editor) (hdr : Zip.entry_header, data : Word8Vector.vector) : bool =
    case findLastSlotIndex (ed, #name hdr) of
      NONE => (addBytes ed (hdr, data); true)
    | SOME i =>
        let val s = Array.sub (#slots ed, i)
        in
          if shouldUpdateSlot (s, hdr, data) then
            (case s of
               SlotKeep {entry, ...} => (replaceSlotWithHeader (ed, i, entry, hdr, data); true)
             | SlotReplace {entry, ...} => (replaceSlotWithHeader (ed, i, entry, hdr, data); true)
             | SlotRemove _ => false)
          else false
        end

  fun freshenBytes (ed : editor) (hdr : Zip.entry_header, data : Word8Vector.vector) : bool =
    case findLastSlotIndex (ed, #name hdr) of
      NONE => false
    | SOME i =>
        let val s = Array.sub (#slots ed, i)
        in
          if shouldUpdateSlot (s, hdr, data) then
            (case s of
               SlotKeep {entry, ...} => (replaceSlotWithHeader (ed, i, entry, hdr, data); true)
             | SlotReplace {entry, ...} => (replaceSlotWithHeader (ed, i, entry, hdr, data); true)
             | SlotRemove _ => false)
          else false
        end

  fun remove (ed : editor) (name : string) : bool =
    let
      val slots = #slots ed
      val n = Array.length slots
      val hit = ref false
      fun go i =
        if i >= n then ()
        else
          (case Array.sub (slots, i) of
             SlotKeep {entry, ...} =>
               if slotCurrentName (Array.sub (slots, i)) = name then
                 (Array.update (slots, i, SlotRemove entry); hit := true)
               else ()
           | SlotReplace {entry, name = nm, ...} =>
               if nm = name then
                 (Array.update (slots, i, SlotRemove entry); hit := true)
               else ()
           | SlotRemove _ => ();
           go (i + 1))
      val () = go 0
      val prevAdds = !(#additions ed)
      val filteredAdds = List.filter (fn a => #name (#header a) <> name) prevAdds
      val () =
        if List.length filteredAdds <> List.length prevAdds then
          (#additions ed := filteredAdds; hit := true)
        else ()
    in
      !hit
    end

  fun removeByIndex (ed : editor) (idx : int) : unit =
    let val slots = #slots ed
    in
      if idx < 0 orelse idx >= Array.length slots then raise Subscript
      else
        case Array.sub (slots, idx) of
          SlotKeep {entry, ...} => Array.update (slots, idx, SlotRemove entry)
        | SlotReplace {entry, ...} => Array.update (slots, idx, SlotRemove entry)
        | SlotRemove _ => ()
    end

  fun removeMatching (ed : editor) (pred : Zip.entry -> bool) : int =
    let
      val slots = #slots ed
      val n = Array.length slots
      val cnt = ref 0
      fun go i =
        if i >= n then !cnt
        else
          (case Array.sub (slots, i) of
             SlotKeep {entry, ...} =>
               if pred entry then (Array.update (slots, i, SlotRemove entry); cnt := !cnt + 1) else ()
           | SlotReplace {entry, ...} =>
               if pred entry then (Array.update (slots, i, SlotRemove entry); cnt := !cnt + 1) else ()
           | SlotRemove _ => ();
           go (i + 1))
    in
      go 0
    end

  fun rename (ed : editor) {from, to} : unit =
    case findLastSlotIndex (ed, from) of
      NONE => fail (Zip.IoError, SOME from, "rename source entry not found: " ^ from)
    | SOME i =>
        (case Array.sub (#slots ed, i) of
           SlotKeep {entry, meta, metaTouched, ...} =>
             Array.update (#slots ed, i, SlotKeep {
               entry = entry, renamedTo = SOME to, meta = meta, metaTouched = metaTouched
             })
         | SlotReplace {entry, meta, payload, ...} =>
             Array.update (#slots ed, i, SlotReplace {
               entry = entry, name = to, meta = meta, payload = payload
             })
         | SlotRemove _ => ())

  fun stripName (s : string) : string =
    let
      val norm = ArchivePath.normalizeSeparators s
      val pos = ArchivePath.filespecPosition norm
    in
      if pos = 0 then norm else String.substring (norm, pos, String.size norm - pos)
    end

  fun stripPaths (ed : editor) : int =
    let
      val slots = #slots ed
      val n = Array.length slots
      fun go (i, count) =
        if i >= n then count
        else
          case Array.sub (slots, i) of
            SlotRemove _ => go (i + 1, count)
          | SlotKeep {entry, renamedTo, meta, metaTouched} =>
              let
                val cur = Option.getOpt (renamedTo, #name entry)
                val next = stripName cur
              in
                if next <> cur andalso next <> "" then
                  (Array.update (slots, i, SlotKeep {
                     entry = entry, renamedTo = SOME next, meta = meta, metaTouched = metaTouched
                   });
                   go (i + 1, count + 1))
                else go (i + 1, count)
              end
          | SlotReplace {entry, name, meta, payload} =>
              let val next = stripName name
              in
                if next <> name andalso next <> "" then
                  (Array.update (slots, i, SlotReplace {
                     entry = entry, name = next, meta = meta, payload = payload
                   });
                   go (i + 1, count + 1))
                else go (i + 1, count)
              end
    in
      go (0, 0)
    end

  fun setMetadata (ed : editor) (name : string, patch : metadata_patch) : unit =
    case findLastSlotIndex (ed, name) of
      NONE => fail (Zip.IoError, SOME name, "setMetadata entry not found: " ^ name)
    | SOME i =>
        (case Array.sub (#slots ed, i) of
           SlotKeep {entry, renamedTo, meta, ...} =>
             Array.update (#slots ed, i, SlotKeep {
               entry = entry, renamedTo = renamedTo,
               meta = mergePatch (meta, patch), metaTouched = true
             })
         | SlotReplace {entry, name = nm, meta, payload} =>
             Array.update (#slots ed, i, SlotReplace {
               entry = entry, name = nm, meta = mergePatch (meta, patch), payload = payload
             })
         | SlotRemove _ => ())

  fun setArchiveComment (ed : editor) (c : string) : unit = #commentOverride ed := SOME c
  fun setPrefix (ed : editor) (p : Word8Vector.vector) : unit = #prefixOverride ed := SOME p

  fun plan (ed : editor) : edit_plan =
    let
      val slots = #slots ed
      val n = Array.length slots
      val rawCopied = ref 0
      val written = ref 0
      val removed = ref 0
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val act =
              case Array.sub (slots, i) of
                SlotRemove e => (removed := !removed + 1; Remove (#name e))
              | SlotReplace {name, ...} => (written := !written + 1; Replace name)
              | SlotKeep {entry, renamedTo, meta, metaTouched} =>
                  if needsRecompress meta then
                    (written := !written + 1; Recompress (Option.getOpt (renamedTo, #name entry)))
                  else
                    (rawCopied := !rawCopied + 1;
                     case renamedTo of
                       SOME to => RenameRaw {from = #name entry, to = to}
                     | NONE => if metaTouched then UpdateMetaRaw (#name entry) else KeepRaw (#name entry))
          in
            collect (i + 1, act :: acc)
          end
      val baseActs = collect (0, [])
      val addActs = List.map (fn a => (written := !written + 1; Add (#name (#header a)))) (List.rev (!(#additions ed)))
    in
      {actions = baseActs @ addActs,
       rawCopied = !rawCopied,
       written = !written,
       removed = !removed,
       commentChanged = Option.isSome (!(#commentOverride ed)),
       prefixChanged = Option.isSome (!(#prefixOverride ed))}
    end

  fun buildPatchedHeader (entry : Zip.entry, name : string, m : metadata_patch) : Zip.entry_header =
    let
      val baseExtras =
        List.filter (fn ZipFormat.ExtraZip64 _ => false
                      | ZipFormat.ExtraWinZipAes _ => false
                      | ZipFormat.ExtraExtendedTimestamp _ => false
                      | ZipFormat.ExtraUnicodePath _ => false
                      | ZipFormat.ExtraUnicodeComment _ => false
                      | _ => true)
          (Option.getOpt (#extra m, #extra entry))
    in
      {name = name,
       kind = #kind entry,
       method = (case #method m of SOME x => SOME x | NONE => SOME (#method entry)),
       deflateLevel = #deflateLevel m,
       mtime = (case #mtime m of SOME t => SOME t | NONE => #utcTime entry),
       dosTime = (case #mtime m of SOME _ => NONE | NONE => SOME (#dosTime entry)),
       unixMode = (case #unixMode m of SOME u => SOME u | NONE => #unixMode entry),
       externalAttrs = (case #unixMode m of SOME _ => NONE | NONE => SOME (#externalAttrs entry)),
       comment = Option.getOpt (#comment m, #comment entry),
       extra = baseExtras,
       encryption = #encryption m}
    end

  fun streamPayloadToEntry (w : ZipStream.writer, hdr : Zip.entry_header, src : payload_src) : unit =
    case src of
      SrcBytes v => ZipStream.addEntry w (hdr, v)
    | SrcFile p =>
        let
          val ins = BinIO.openIn p
            handle ex => fail (Zip.IoError, SOME (#name hdr), exnMessage ex)
          val ew = ZipStream.beginEntry w hdr
          fun pump () =
            let val chunk = BinIO.inputN (ins, 65536)
            in
              if Word8Vector.length chunk = 0 then ()
              else (ZipStream.writeChunk (ew, Word8VectorSlice.full chunk); pump ())
            end
          val () =
            (pump (); BinIO.closeIn ins; ZipStream.endEntry ew)
            handle ex => (BinIO.closeIn ins; raise ex)
        in () end

  fun commitToSink (opts : Zip.write_options, ed : editor, sink : ByteSink.sink) : unit =
    let
      val arch = #archive ed
      val effPrefix =
        case !(#prefixOverride ed) of
          SOME p => p
        | NONE => Zip.prefixBytes arch
      val effComment =
        case !(#commentOverride ed) of
          SOME c => c
        | NONE => if #comment opts <> "" then #comment opts else Zip.comment arch
      val effOpts : Zip.write_options = {
        defaultMethod = #defaultMethod opts,
        deflateLevel = #deflateLevel opts,
        bzip2BlockSize = #bzip2BlockSize opts,
        lzmaProps = #lzmaProps opts,
        zstdOptions = #zstdOptions opts,
        comment = effComment,
        prefix = effPrefix,
        forceZip64 = #forceZip64 opts,
        useDataDescriptor = #useDataDescriptor opts,
        emitExtendedTimestamp = #emitExtendedTimestamp opts,
        reproducible = #reproducible opts,
        fixedTime = #fixedTime opts,
        sortEntries = #sortEntries opts,
        rngSeed = #rngSeed opts,
        codecs = #codecs opts
      }
      val w = ZipStream.newWriter effOpts sink
      val () =
        case !(#prepended ed) of
          SOME pr => ZipStream.addStoredRaw w pr
        | NONE => ()
      val slots = #slots ed
      val n = Array.length slots

      fun emitSlot i =
        if i >= n then ()
        else
          (case Array.sub (slots, i) of
             SlotRemove _ => ()
           | SlotReplace {entry, name, meta, payload} =>
               streamPayloadToEntry (w, buildPatchedHeader (entry, name, meta), payload)
           | SlotKeep {entry, renamedTo, meta, metaTouched} =>
               if needsRecompress meta then
                 let
                   val hdr = buildPatchedHeader (entry, Option.getOpt (renamedTo, #name entry), meta)
                   val ew = ZipStream.beginEntry w hdr
                   val () = Zip.streamEntry (arch, entry, fn sl => ZipStream.writeChunk (ew, sl))
                 in
                   ZipStream.endEntry ew
                 end
               else if Option.isSome renamedTo orelse metaTouched then
                 ZipStream.copyRawEntryWith w (arch, entry, {
                   name = renamedTo,
                   comment = #comment meta,
                   mtime = #mtime meta,
                   unixMode = #unixMode meta,
                   extra = #extra meta
                 })
               else
                 ZipStream.copyRawEntry w (arch, entry);
           emitSlot (i + 1))

      val () = emitSlot 0
      val () =
        List.app (fn {header, payload} => streamPayloadToEntry (w, header, payload))
          (List.rev (!(#additions ed)))
    in
      ZipStream.finishWriter w
    end

  fun commitToBytes (opts : Zip.write_options) (ed : editor) : Word8Vector.vector =
    let
      val (sink, done) = ByteSink.toBytes ()
      val () = commitToSink (opts, ed, sink)
    in
      done ()
    end

  fun commitToFile (opts : Zip.write_options) (ed : editor) (outPath : string) : unit =
    let
      val sink = ByteSink.toFile outPath
        handle ex => fail (Zip.IoError, NONE, exnMessage ex)
    in
      commitToSink (opts, ed, sink)
      handle ex => (ByteSink.close sink; raise ex)
    end

  fun commitAtomic (opts : Zip.write_options) (ed : editor) (targetPath : string) : unit =
    (FileIo.withAtomicFile targetPath (fn sink =>
       (commitToSink (opts, ed, sink);
        close ed)))
    handle ex as Zip.ZipError _ => raise ex
         | ex => fail (Zip.IoError, NONE, exnMessage ex)

  (* Fast O(delta + CD) pure-append for existing disk archives! *)
  fun appendToFile (opts : Zip.write_options) (path : string) (additions : Zip.entry_spec list) : unit =
    if not (OS.FileSys.access (path, [])) then
      Zip.createFile opts path additions
    else
      let
        (* Locate EOCD & existing Central Directory directly from the tail of `path` *)
        val src = ByteSource.fromFile path
          handle ex => fail (Zip.IoError, NONE, exnMessage ex)
        val fileSize = ByteSource.size src
        val scanLen = IntInf.toInt (IntInf.min (fileSize, IntInf.fromInt 65557))
        val scanStart = IntInf.- (fileSize, IntInf.fromInt scanLen)
        val tail = ByteSource.readExact (src, scanStart, scanLen)
        val sigEocd : Word32.word = 0wx06054B50
        val sigZ64Loc : Word32.word = 0wx07064B50
        val sigZ64Eocd : Word32.word = 0wx06064B50
        val sentinel32 : Word32.word = 0wxFFFFFFFF
        val sentinel32Inf : IntInf.int = Word32.toLargeInt sentinel32

        fun findEocd i =
          if i < 0 then
            (ByteSource.close src; fail (Zip.NotAZip, NONE, "EOCD not found in target file"))
          else if Binary.getU32LE (tail, i) = sigEocd then
            let
              val eocdOff = IntInf.+ (scanStart, IntInf.fromInt i)
              val commLen = Binary.getU16LE (tail, i + 20)
            in
              if IntInf.+ (eocdOff, IntInf.fromInt (22 + commLen)) = fileSize then (i, eocdOff, commLen)
              else findEocd (i - 1)
            end
          else findEocd (i - 1)

        val (eIdx, eocdOff, oldCommLen) = findEocd (scanLen - 22)
        val oldCommBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (tail, eIdx + 22, SOME oldCommLen))

        val (oldIsZ64, oldCount, oldCdSize, oldCdOffDecl, cdEnd) =
          if IntInf.>= (eocdOff, 20) then
            let val loc = ByteSource.readExact (src, IntInf.- (eocdOff, 20), 20)
            in
              if Binary.getU32LE (loc, 0) = sigZ64Loc then
                let
                  val zOff = Binary.getU64LE (loc, 8)
                  val zHdr = ByteSource.readExact (src, zOff, 56)
                in
                  if Binary.getU32LE (zHdr, 0) = sigZ64Eocd then
                    (true, Binary.getU64LE (zHdr, 32), Binary.getU64LE (zHdr, 40), Binary.getU64LE (zHdr, 48), zOff)
                  else
                    (false, IntInf.fromInt (Binary.getU16LE (tail, eIdx + 10)),
                     Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 12)),
                     Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 16)), eocdOff)
                end
              else
                (false, IntInf.fromInt (Binary.getU16LE (tail, eIdx + 10)),
                 Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 12)),
                 Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 16)), eocdOff)
            end
          else
            (false, IntInf.fromInt (Binary.getU16LE (tail, eIdx + 10)),
             Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 12)),
             Word32.toLargeInt (Binary.getU32LE (tail, eIdx + 16)), eocdOff)

        val actualCdOff = IntInf.- (cdEnd, oldCdSize)
        val baseOff = IntInf.- (actualCdOff, oldCdOffDecl)
        val oldCdBytes =
          if oldCdSize = IntInf.fromInt 0 then Word8Vector.fromList []
          else ByteSource.readExact (src, actualCdOff, IntInf.toInt oldCdSize)
        val () = ByteSource.close src

        (* Encode ONLY the new entries into a fresh temporary buffer, offsetting their local
           headers relative to `actualCdOff - baseOff`, and splice existing raw CD bytes ahead! *)
        val deltaArchive = Zip.createBytes opts additions
        val deltaArch = Zip.openBytes deltaArchive
        (* Re-serialize new entries directly onto the file starting at actualCdOff! *)
        val () = Zip.close deltaArch

        (* Open file read-write, seek to actualCdOff, write new entries + oldCdBytes + newCd + EOCD! *)
        val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDWR, Posix.FileSys.O.flags [])
          handle ex => fail (Zip.IoError, NONE, exnMessage ex)

        fun writeAllFd (sl : Word8VectorSlice.slice) =
          let
            val n = Word8VectorSlice.length sl
            fun go off =
              if off >= n then ()
              else
                let val k = Posix.IO.writeVec (fd, Word8VectorSlice.subslice (sl, off, NONE))
                in if k <= 0 then fail (Zip.IoError, NONE, "short write during appendToFile") else go (off + k) end
          in go 0 end

        val writePos = ref actualCdOff
        val () = ignore (Posix.IO.lseek (fd, Position.fromLarge actualCdOff, Posix.IO.SEEK_SET))

        (* Build a custom ByteSink.sink starting at logical offset `actualCdOff - baseOff` so
           every new Central Directory localHeaderOffset is automatically exact! *)
        val newCdStartRef = ref (0 : IntInf.int)
        val deltaSink = ByteSink.toWriter {
          write = fn sl =>
            (writeAllFd sl;
             writePos := IntInf.+ (!writePos, IntInf.fromInt (Word8VectorSlice.length sl))),
          seekAndWrite = SOME (fn (relOff, sl) =>
            let val absOff = IntInf.+ (actualCdOff, relOff)
            in
              ignore (Posix.IO.lseek (fd, Position.fromLarge absOff, Posix.IO.SEEK_SET));
              writeAllFd sl;
              ignore (Posix.IO.lseek (fd, Position.fromLarge (!writePos), Posix.IO.SEEK_SET))
            end),
          flush = fn () => (),
          close = fn () => ()
        }

        (* Stream new entries via ZipStream with a fake prefix length? No, even cleaner:
           write new entries to a memory buffer, grab its raw local records + new CD records
           shifted by `shiftOff = actualCdOff - baseOff`! *)
        val () = ignore (newCdStartRef, deltaSink)
        val shiftOff = IntInf.- (actualCdOff, baseOff)

        (* Parse deltaArchive's EOCD to split [0 .. deltaCdOff) = new local entries,
           and [deltaCdOff .. deltaCdEnd) = new CD records! *)
        val dSrc = ByteSource.fromBytes deltaArchive
        val dSize = ByteSource.size dSrc
        val dScanLen = IntInf.toInt (IntInf.min (dSize, IntInf.fromInt 65557))
        val dScanStart = IntInf.- (dSize, IntInf.fromInt dScanLen)
        val dTail = ByteSource.readExact (dSrc, dScanStart, dScanLen)
        fun findDEocd i =
          if Binary.getU32LE (dTail, i) = sigEocd then (i, IntInf.+ (dScanStart, IntInf.fromInt i))
          else findDEocd (i - 1)
        val (dIdx, dEocdOff) = findDEocd (dScanLen - 22)
        val (dIsZ64, dCount, dCdSize, dCdOff) =
          if IntInf.>= (dEocdOff, 20) andalso
             Binary.getU32LE (ByteSource.readExact (dSrc, IntInf.- (dEocdOff, 20), 20), 0) = sigZ64Loc then
            let
              val loc = ByteSource.readExact (dSrc, IntInf.- (dEocdOff, 20), 20)
              val zOff = Binary.getU64LE (loc, 8)
              val zHdr = ByteSource.readExact (dSrc, zOff, 56)
            in
              (true, Binary.getU64LE (zHdr, 32), Binary.getU64LE (zHdr, 40), Binary.getU64LE (zHdr, 48))
            end
          else
            (false, IntInf.fromInt (Binary.getU16LE (dTail, dIdx + 10)),
             Word32.toLargeInt (Binary.getU32LE (dTail, dIdx + 12)),
             Word32.toLargeInt (Binary.getU32LE (dTail, dIdx + 16)))

        val newLocalBytes =
          Word8VectorSlice.slice (deltaArchive, 0, SOME (IntInf.toInt dCdOff))
        val () = writeAllFd newLocalBytes
        val () = writePos := IntInf.+ (!writePos, dCdOff)

        (* Shift every new CD entry's localHeaderOffset by `shiftOff` *)
        val newCdStartRel = IntInf.- (!writePos, baseOff)
        val shiftedNewCd = ByteBuf.new (IntInf.toInt dCdSize + 64)
        val needZ64 = ref (oldIsZ64 orelse dIsZ64 orelse #forceZip64 opts)
        val dCdStartI = IntInf.toInt dCdOff
        val dCdEndI = dCdStartI + IntInf.toInt dCdSize

        fun shiftCd p =
          if p >= dCdEndI then ()
          else
            let
              val nameLen = Binary.getU16LE (deltaArchive, p + 28)
              val extraLen = Binary.getU16LE (deltaArchive, p + 30)
              val commLen = Binary.getU16LE (deltaArchive, p + 32)
              val comp32 = Binary.getU32LE (deltaArchive, p + 20)
              val uncomp32 = Binary.getU32LE (deltaArchive, p + 24)
              val off32 = Binary.getU32LE (deltaArchive, p + 42)
              val rawExtra = Word8VectorSlice.vector (Word8VectorSlice.slice (deltaArchive, p + 46 + nameLen, SOME extraLen))
              val fields = ZipFormat.parseExtraFields {
                raw = rawExtra, isCentral = true,
                needUncomp64 = (uncomp32 = sentinel32),
                needComp64 = (comp32 = sentinel32),
                needOffset64 = (off32 = sentinel32),
                needDisk64 = false
              }
              val oldOff =
                case List.find (fn ZipFormat.ExtraZip64 _ => true | _ => false) fields of
                  SOME (ZipFormat.ExtraZip64 {localHeaderOffset = SOME x, ...}) => x
                | _ => Word32.toLargeInt off32
              val newOff = IntInf.+ (oldOff, shiftOff)
              val needOff64 = IntInf.>= (newOff, sentinel32Inf) orelse #forceZip64 opts
              val () = if needOff64 then needZ64 := true else ()

              val updatedFields =
                let
                  val hasZ64 = List.exists (fn ZipFormat.ExtraZip64 _ => true | _ => false) fields
                in
                  if hasZ64 then
                    List.map (fn ZipFormat.ExtraZip64 {uncompressedSize, compressedSize, diskStart, ...} =>
                                   ZipFormat.ExtraZip64 {
                                     uncompressedSize = uncompressedSize,
                                     compressedSize = compressedSize,
                                     localHeaderOffset = if needOff64 then SOME newOff else NONE,
                                     diskStart = diskStart
                                   }
                               | f => f) fields
                  else if needOff64 then
                    ZipFormat.ExtraZip64 {
                      uncompressedSize = NONE, compressedSize = NONE,
                      localHeaderOffset = SOME newOff, diskStart = NONE
                    } :: fields
                  else fields
                end
              val newExtra = ZipFormat.encodeExtraFields {isCentral = true, fields = updatedFields}
              val hdrStart = ByteBuf.length shiftedNewCd
              val () = ByteBuf.pushSlice (shiftedNewCd, Word8VectorSlice.slice (deltaArchive, p, SOME 46))
              val () = ByteBuf.setU16LE (shiftedNewCd, hdrStart + 30, Word8Vector.length newExtra)
              val () = ByteBuf.setU32LE (shiftedNewCd, hdrStart + 42,
                         if needOff64 then sentinel32 else Word32.fromLargeInt newOff)
              val () = ByteBuf.pushSlice (shiftedNewCd, Word8VectorSlice.slice (deltaArchive, p + 46, SOME nameLen))
              val () = ByteBuf.pushBytes (shiftedNewCd, newExtra)
              val () = ByteBuf.pushSlice (shiftedNewCd, Word8VectorSlice.slice (deltaArchive, p + 46 + nameLen + extraLen, SOME commLen))
            in
              shiftCd (p + 46 + nameLen + extraLen + commLen)
            end
        val () = shiftCd dCdStartI

        val shiftedBytes = ByteBuf.toVector shiftedNewCd
        val combinedCdSize = IntInf.+ (oldCdSize, IntInf.fromInt (Word8Vector.length shiftedBytes))
        val totalCount = IntInf.+ (oldCount, dCount)
        val () = writeAllFd (Word8VectorSlice.full oldCdBytes)
        val () = writeAllFd (Word8VectorSlice.full shiftedBytes)
        val () = writePos := IntInf.+ (!writePos, combinedCdSize)

        val useZ64 =
          !needZ64 orelse IntInf.>= (totalCount, IntInf.fromInt 65535) orelse
          IntInf.>= (newCdStartRel, sentinel32Inf) orelse IntInf.>= (combinedCdSize, sentinel32Inf)

        val () =
          if useZ64 then
            let
              val z64OffRel = IntInf.- (!writePos, baseOff)
              val z64 = ByteBuf.new 76
            in
              ByteBuf.pushU32LE (z64, sigZ64Eocd);
              ByteBuf.pushU64LE (z64, IntInf.fromInt 44);
              ByteBuf.pushU16LE (z64, 3 * 256 + 45);
              ByteBuf.pushU16LE (z64, 45);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU64LE (z64, totalCount);
              ByteBuf.pushU64LE (z64, totalCount);
              ByteBuf.pushU64LE (z64, combinedCdSize);
              ByteBuf.pushU64LE (z64, newCdStartRel);
              ByteBuf.pushU32LE (z64, sigZ64Loc);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU64LE (z64, z64OffRel);
              ByteBuf.pushU32LE (z64, 0w1);
              let val zv = ByteBuf.toVector z64
              in writeAllFd (Word8VectorSlice.full zv);
                 writePos := IntInf.+ (!writePos, IntInf.fromInt (Word8Vector.length zv)) end
            end
          else ()

        val finalComm = if #comment opts <> "" then Byte.stringToBytes (#comment opts) else oldCommBytes
        val eocd = ByteBuf.new (22 + Word8Vector.length finalComm)
        val eCnt = if IntInf.>= (totalCount, IntInf.fromInt 65535) orelse #forceZip64 opts then 65535 else IntInf.toInt totalCount
        val eCdSz = if IntInf.>= (combinedCdSize, sentinel32Inf) orelse #forceZip64 opts then sentinel32 else Word32.fromLargeInt combinedCdSize
        val eCdOff = if IntInf.>= (newCdStartRel, sentinel32Inf) orelse #forceZip64 opts then sentinel32 else Word32.fromLargeInt newCdStartRel
        val () = (
          ByteBuf.pushU32LE (eocd, sigEocd);
          ByteBuf.pushU16LE (eocd, 0);
          ByteBuf.pushU16LE (eocd, 0);
          ByteBuf.pushU16LE (eocd, eCnt);
          ByteBuf.pushU16LE (eocd, eCnt);
          ByteBuf.pushU32LE (eocd, eCdSz);
          ByteBuf.pushU32LE (eocd, eCdOff);
          ByteBuf.pushU16LE (eocd, Word8Vector.length finalComm);
          ByteBuf.pushBytes (eocd, finalComm)
        )
        val eocdVec = ByteBuf.toVector eocd
        val () = writeAllFd (Word8VectorSlice.full eocdVec)
        val finalLen = IntInf.+ (!writePos, IntInf.fromInt (Word8Vector.length eocdVec))
        val () =
          if IntInf.< (finalLen, fileSize) then
            Posix.FileSys.ftruncate (fd, Position.fromLarge finalLen)
          else ()
        val () = Posix.IO.fsync fd handle _ => ()
      in
        Posix.IO.close fd
      end
end
