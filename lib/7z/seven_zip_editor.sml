(* Surgical lossless 7z archive updater (docs/plans/lib/7zip.md, M9).

   Implements: SEVEN_ZIP_EDITOR *)
structure SevenZipEditor :> SEVEN_ZIP_EDITOR =
struct
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | RepackSolidMember of string
    | Replace of string
    | Add of string
    | Remove of string

  type edit_plan = {
    actions : edit_action list,
    rawCopiedFolders : int,
    repackedFolders : int,
    addedEntries : int,
    removedEntries : int,
    headerOnlyEdit : bool,
    prefixChanged : bool
  }

  type metadata_patch = {
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  val emptyMetadataPatch : metadata_patch = {
    ctime = NONE, atime = NONE, mtime = NONE, winAttrs = NONE, posixMode = NONE
  }

  fun fail (kind, entry, msg) =
    raise SevenZip.SevenZipError {kind = kind, entry = entry, offset = NONE, message = msg}

  datatype payload_src = PayBytes of Word8Vector.vector | PayFile of string

  datatype slot_state =
      SlotKeep
    | SlotRemoved
    | SlotMeta of {newName : string option, patch : metadata_patch}
    | SlotReplace of {hdr : SevenZip.entry_header, src : payload_src}

  type editor = {
    arch : SevenZip.archive,
    ownsArch : bool,
    closed : bool ref,
    orig : SevenZip.entry vector,
    slots : slot_state array,
    additionsRev : (SevenZip.entry_header * payload_src) list ref,
    prefixOverride : Word8Vector.vector option ref
  }

  fun mkEd (arch, owns) : editor =
    let val v = Vector.fromList (SevenZip.entries arch)
    in
      {arch = arch, ownsArch = owns, closed = ref false, orig = v,
       slots = Array.array (Vector.length v, SlotKeep),
       additionsRev = ref [], prefixOverride = ref NONE}
    end

  fun openArchive arch = mkEd (arch, false)
  fun openBytesWith opts data = mkEd (SevenZip.openBytesWith opts data, true)
  fun openBytes data = openBytesWith SevenZip.defaultReadOptions data
  fun openFileWith opts path = mkEd (SevenZip.openFileWith opts path, true)
  fun openFile path = openFileWith SevenZip.defaultReadOptions path

  fun close (ed : editor) =
    if !(#closed ed) then ()
    else (#closed ed := true; if #ownsArch ed then SevenZip.close (#arch ed) else ())

  fun entryToHdr (e : SevenZip.entry) : SevenZip.entry_header = {
    name = #name e, kind = #kind e,
    ctime = #ctime e, atime = #atime e, mtime = #mtime e,
    winAttrs = #winAttrs e, posixMode = #posixMode e
  }

  fun applyMetaPatch (h : SevenZip.entry_header, newName : string option, p : metadata_patch) : SevenZip.entry_header = {
    name = Option.getOpt (newName, #name h),
    kind = #kind h,
    ctime = case #ctime p of SOME _ => #ctime p | NONE => #ctime h,
    atime = case #atime p of SOME _ => #atime p | NONE => #atime h,
    mtime = case #mtime p of SOME _ => #mtime p | NONE => #mtime h,
    winAttrs = case #winAttrs p of SOME _ => #winAttrs p | NONE => #winAttrs h,
    posixMode = case #posixMode p of SOME _ => #posixMode p | NONE => #posixMode h
  }

  fun mergePatch (a : metadata_patch, b : metadata_patch) : metadata_patch = {
    ctime = case #ctime b of SOME _ => #ctime b | NONE => #ctime a,
    atime = case #atime b of SOME _ => #atime b | NONE => #atime a,
    mtime = case #mtime b of SOME _ => #mtime b | NONE => #mtime a,
    winAttrs = case #winAttrs b of SOME _ => #winAttrs b | NONE => #winAttrs a,
    posixMode = case #posixMode b of SOME _ => #posixMode b | NONE => #posixMode a
  }

  fun slotCurrentName (ed : editor, i : int) : string option =
    case Array.sub (#slots ed, i) of
      SlotRemoved => NONE
    | SlotKeep => SOME (#name (Vector.sub (#orig ed, i)))
    | SlotMeta {newName, ...} => SOME (Option.getOpt (newName, #name (Vector.sub (#orig ed, i))))
    | SlotReplace {hdr, ...} => SOME (#name hdr)

  fun findLastSlot (ed : editor, nm : string) : int option =
    let fun lp i = if i < 0 then NONE else if slotCurrentName (ed, i) = SOME nm then SOME i else lp (i - 1)
    in lp (Vector.length (#orig ed) - 1) end

  fun ensureOpen (ed : editor) =
    if !(#closed ed) then fail (SevenZip.IoError, NONE, "SevenZipEditor is closed") else ()

  fun addBytes (ed : editor) (hdr, data) =
    (ensureOpen ed; #additionsRev ed := (hdr, PayBytes data) :: !(#additionsRev ed))
  fun addFile (ed : editor) (hdr, path) =
    (ensureOpen ed; #additionsRev ed := (hdr, PayFile path) :: !(#additionsRev ed))

  fun addDirectory (ed : editor) name =
    addBytes ed ({name = name, kind = SevenZipFormat.Directory, ctime = NONE, atime = NONE, mtime = NONE,
                  winAttrs = SOME 0wx10, posixMode = SOME 0wx41ED}, Word8Vector.fromList [])

  fun addSymlink (ed : editor) {name, target, mtime} =
    addBytes ed ({name = name, kind = SevenZipFormat.Symlink, ctime = NONE, atime = NONE, mtime = mtime,
                  winAttrs = SOME 0wx20, posixMode = SOME 0wxA1FF}, Byte.stringToBytes target)

  fun addAntiItem (ed : editor) name =
    addBytes ed ({name = name, kind = SevenZipFormat.AntiItem, ctime = NONE, atime = NONE, mtime = NONE,
                  winAttrs = NONE, posixMode = NONE}, Word8Vector.fromList [])

  fun replaceSlot (ed : editor, nm : string, src : payload_src) =
    let val () = ensureOpen ed
    in
      case findLastSlot (ed, nm) of
        NONE => fail (SevenZip.IoError, SOME nm, "entry not found for replace: " ^ nm)
      | SOME i =>
          let
            val e = Vector.sub (#orig ed, i)
            val h0 =
              case Array.sub (#slots ed, i) of
                SlotKeep => entryToHdr e
              | SlotMeta {newName, patch} => applyMetaPatch (entryToHdr e, newName, patch)
              | SlotReplace {hdr, ...} => hdr
              | SlotRemoved => entryToHdr e
            val h = {name = nm, kind = SevenZipFormat.File, ctime = #ctime h0, atime = #atime h0,
                     mtime = #mtime h0, winAttrs = #winAttrs h0, posixMode = #posixMode h0}
          in Array.update (#slots ed, i, SlotReplace {hdr = h, src = src}) end
    end

  fun replaceBytes ed (nm, data) = replaceSlot (ed, nm, PayBytes data)
  fun replaceFile ed (nm, path) = replaceSlot (ed, nm, PayFile path)

  fun isNewerOrDiff (e : SevenZip.entry, hdr : SevenZip.entry_header, data : Word8Vector.vector) =
    let
      val newer =
        case (#mtime hdr, #mtime e) of
          (SOME tNew, SOME tOld) => DateTime.compareInstant (tNew, tOld) = GREATER
        | _ => false
      val diffSz = IntInf.fromInt (Word8Vector.length data) <> #size e
      val diffCrc =
        if #size e = IntInf.fromInt 0 andalso Word8Vector.length data = 0 then false
        else case #crc32 e of SOME c => Crc32.compute data <> c | NONE => true
    in newer orelse diffSz orelse diffCrc end

  fun updateBytes (ed : editor) (hdr, data) =
    let val () = ensureOpen ed
    in
      case findLastSlot (ed, #name hdr) of
        NONE => (addBytes ed (hdr, data); true)
      | SOME i =>
          if isNewerOrDiff (Vector.sub (#orig ed, i), hdr, data) then
            (Array.update (#slots ed, i, SlotReplace {hdr = hdr, src = PayBytes data}); true)
          else false
    end

  fun freshenBytes (ed : editor) (hdr, data) =
    let val () = ensureOpen ed
    in
      case findLastSlot (ed, #name hdr) of
        NONE => false
      | SOME i =>
          if isNewerOrDiff (Vector.sub (#orig ed, i), hdr, data) then
            (Array.update (#slots ed, i, SlotReplace {hdr = hdr, src = PayBytes data}); true)
          else false
    end

  fun remove (ed : editor) (name : string) =
    let
      val () = ensureOpen ed
      val n = Vector.length (#orig ed)
      val hit = ref false
      fun lp i =
        if i >= n then ()
        else (if slotCurrentName (ed, i) = SOME name then (Array.update (#slots ed, i, SlotRemoved); hit := true) else (); lp (i + 1))
      val () = lp 0
      val remAdds = List.filter (fn (h : SevenZip.entry_header, _) => #name h <> name) (!(#additionsRev ed))
      val () = if List.length remAdds <> List.length (!(#additionsRev ed)) then (hit := true; #additionsRev ed := remAdds) else ()
    in !hit end

  fun removeByIndex (ed : editor) (idx : int) =
    (ensureOpen ed;
     if idx < 0 orelse idx >= Vector.length (#orig ed) then raise Subscript
     else Array.update (#slots ed, idx, SlotRemoved))

  fun removeMatching (ed : editor) (pred : SevenZip.entry -> bool) =
    let
      val () = ensureOpen ed
      val n = Vector.length (#orig ed)
      val cnt = ref 0
      fun lp i =
        if i >= n then !cnt
        else
          (case Array.sub (#slots ed, i) of
             SlotRemoved => ()
           | _ => if pred (Vector.sub (#orig ed, i)) then (Array.update (#slots ed, i, SlotRemoved); cnt := !cnt + 1) else ();
           lp (i + 1))
    in lp 0 end

  fun rename (ed : editor) {from : string, to : string} =
    let val () = ensureOpen ed
    in
      case findLastSlot (ed, from) of
        NONE => fail (SevenZip.IoError, SOME from, "entry not found for rename: " ^ from)
      | SOME i =>
          (case Array.sub (#slots ed, i) of
             SlotKeep => Array.update (#slots ed, i, SlotMeta {newName = SOME to, patch = emptyMetadataPatch})
           | SlotMeta {patch, ...} => Array.update (#slots ed, i, SlotMeta {newName = SOME to, patch = patch})
           | SlotReplace {hdr, src} =>
               let val h' = {name = to, kind = #kind hdr, ctime = #ctime hdr, atime = #atime hdr,
                             mtime = #mtime hdr, winAttrs = #winAttrs hdr, posixMode = #posixMode hdr}
               in Array.update (#slots ed, i, SlotReplace {hdr = h', src = src}) end
           | SlotRemoved => fail (SevenZip.IoError, SOME from, "entry removed: " ^ from))
    end

  fun stripName s =
    let val norm = ArchivePath.normalizeSeparators s
        val pos = ArchivePath.filespecPosition norm
    in if pos = 0 then norm else String.substring (norm, pos, String.size norm - pos) end

  fun stripPaths (ed : editor) =
    let
      val () = ensureOpen ed
      val n = Vector.length (#orig ed)
      val cnt = ref 0
      fun lp i =
        if i >= n then !cnt
        else
          (case slotCurrentName (ed, i) of
             NONE => ()
           | SOME cur =>
               let val st = stripName cur
               in
                 if st <> cur andalso st <> "" then
                   (cnt := !cnt + 1;
                    case Array.sub (#slots ed, i) of
                      SlotKeep => Array.update (#slots ed, i, SlotMeta {newName = SOME st, patch = emptyMetadataPatch})
                    | SlotMeta {patch, ...} => Array.update (#slots ed, i, SlotMeta {newName = SOME st, patch = patch})
                    | SlotReplace {hdr, src} =>
                        let val h' = {name = st, kind = #kind hdr, ctime = #ctime hdr, atime = #atime hdr,
                                      mtime = #mtime hdr, winAttrs = #winAttrs hdr, posixMode = #posixMode hdr}
                        in Array.update (#slots ed, i, SlotReplace {hdr = h', src = src}) end
                    | SlotRemoved => ())
                 else ()
               end;
           lp (i + 1))
    in lp 0 end

  fun setMetadata (ed : editor) (nm : string, patch : metadata_patch) =
    let val () = ensureOpen ed
    in
      case findLastSlot (ed, nm) of
        NONE => fail (SevenZip.IoError, SOME nm, "entry not found for setMetadata: " ^ nm)
      | SOME i =>
          (case Array.sub (#slots ed, i) of
             SlotKeep => Array.update (#slots ed, i, SlotMeta {newName = NONE, patch = patch})
           | SlotMeta {newName, patch = p0} => Array.update (#slots ed, i, SlotMeta {newName = newName, patch = mergePatch (p0, patch)})
           | SlotReplace {hdr, src} => Array.update (#slots ed, i, SlotReplace {hdr = applyMetaPatch (hdr, NONE, patch), src = src})
           | SlotRemoved => fail (SevenZip.IoError, SOME nm, "entry removed: " ^ nm))
    end

  fun setPrefix (ed : editor) p = (ensureOpen ed; #prefixOverride ed := SOME p)

  (* Classify every original folder as untouched (can raw-copy!) vs dirty (needs repack) *)
  fun analyzeFolders (ed : editor) : bool array =
    let
      val nf = SevenZip.folderCount (#arch ed)
      val dirty = Array.array (nf, false)
      val n = Vector.length (#orig ed)
      fun lp i =
        if i >= n then dirty
        else
          let val e = Vector.sub (#orig ed, i)
          in
            (case (#folderIndex e, Array.sub (#slots ed, i)) of
               (SOME fi, SlotRemoved) => Array.update (dirty, fi, true)
             | (SOME fi, SlotReplace _) => Array.update (dirty, fi, true)
             | _ => ());
            lp (i + 1)
          end
    in lp 0 end

  fun plan (ed : editor) : edit_plan =
    let
      val nf = SevenZip.folderCount (#arch ed)
      val dirty = analyzeFolders ed
      val rawF = ref 0
      val repF = ref 0
      val () =
        let fun lp f = if f >= nf then () else (if Array.sub (dirty, f) then repF := !repF + 1 else rawF := !rawF + 1; lp (f + 1))
        in lp 0 end
      val n = Vector.length (#orig ed)
      val actsRev = ref ([] : edit_action list)
      val rmCnt = ref 0
      val hasReplace = ref false
      fun lp i =
        if i >= n then ()
        else
          let val e = Vector.sub (#orig ed, i)
              val isDirtyF = case #folderIndex e of SOME fi => Array.sub (dirty, fi) | NONE => false
          in
            (case Array.sub (#slots ed, i) of
               SlotRemoved => (rmCnt := !rmCnt + 1; actsRev := Remove (#name e) :: !actsRev)
             | SlotKeep =>
                 actsRev := (if isDirtyF then RepackSolidMember (#name e) else KeepRaw (#name e)) :: !actsRev
             | SlotMeta {newName, ...} =>
                 if isDirtyF then actsRev := RepackSolidMember (Option.getOpt (newName, #name e)) :: !actsRev
                 else
                   (case newName of
                      SOME to => actsRev := RenameRaw {from = #name e, to = to} :: !actsRev
                    | NONE => actsRev := UpdateMetaRaw (#name e) :: !actsRev)
             | SlotReplace {hdr, ...} => (hasReplace := true; actsRev := Replace (#name hdr) :: !actsRev));
            lp (i + 1)
          end
      val () = lp 0
      val adds = List.rev (!(#additionsRev ed))
      val () = List.app (fn (h : SevenZip.entry_header, _) => actsRev := Add (#name h) :: !actsRev) adds
      val addCnt = List.length adds
    in
      {actions = List.rev (!actsRev),
       rawCopiedFolders = !rawF,
       repackedFolders = !repF,
       addedEntries = addCnt,
       removedEntries = !rmCnt,
       headerOnlyEdit = (!repF = 0 andalso not (!hasReplace) andalso addCnt = 0 andalso !rmCnt = 0 andalso not (Option.isSome (!(#prefixOverride ed)))),
       prefixChanged = Option.isSome (!(#prefixOverride ed))}
    end

  fun readFileBytes (diskPath : string, nm : string) : Word8Vector.vector =
    FileIo.readBytes diskPath handle ex => fail (SevenZip.IoError, SOME nm, exnMessage ex)

  fun resolvePayload (src : payload_src, nm : string) : Word8Vector.vector =
    case src of
      PayBytes v => v
    | PayFile p => readFileBytes (p, nm)

  fun commitToSink (opts : SevenZip.write_options, ed : editor, sink : ByteSink.sink) : unit =
    let
      val () = ensureOpen ed
      val pref =
        case !(#prefixOverride ed) of
          SOME p => p
        | NONE =>
            if Word8Vector.length (#prefix opts) > 0 then #prefix opts
            else SevenZip.prefixBytes (#arch ed)
      val wOpts : SevenZip.write_options = {
        method = #method opts, filter = #filter opts, solid = #solid opts,
        compressHeaders = #compressHeaders opts, password = #password opts,
        encryptHeaders = #encryptHeaders opts, kdfCyclesPower = #kdfCyclesPower opts,
        prefix = pref, reproducible = #reproducible opts, fixedTime = #fixedTime opts,
        sortEntries = #sortEntries opts, deterministicCryptoSeed = #deterministicCryptoSeed opts
      }
      val w = SevenZipStream.newWriter wOpts sink
      val nf = SevenZip.folderCount (#arch ed)
      val dirty = analyzeFolders ed
      val byFolder = Array.array (nf, [] : int list)
      val noFolderSlots = ref ([] : int list)
      val n = Vector.length (#orig ed)
      val () =
        let fun lp i =
          if i >= n then ()
          else
            (case #folderIndex (Vector.sub (#orig ed, i)) of
               SOME fi => Array.update (byFolder, fi, i :: Array.sub (byFolder, fi))
             | NONE => noFolderSlots := i :: !noFolderSlots;
             lp (i + 1))
        in lp 0 end

      (* 1. Raw-copy all untouched folders (ZERO decompression / recompression!) *)
      fun emitRawFolders fIdx =
        if fIdx >= nf then ()
        else
          (if not (Array.sub (dirty, fIdx)) then
             let
               val slotIdxs = List.rev (Array.sub (byFolder, fIdx))
               val pairs = List.map (fn si =>
                 let val e = Vector.sub (#orig ed, si)
                     val h =
                       case Array.sub (#slots ed, si) of
                         SlotKeep => entryToHdr e
                       | SlotMeta {newName, patch} => applyMetaPatch (entryToHdr e, newName, patch)
                       | _ => entryToHdr e
                 in (e, h) end) slotIdxs
             in
               if not (null pairs) then
                 SevenZipStream.copyRawFolder w {archive = #arch ed, folderIndex = fIdx, entries = pairs}
               else ()
             end
           else ();
           emitRawFolders (fIdx + 1))
      val () = emitRawFolders 0

      (* 2. Repack only dirty folders in a single O(N) pass with O(1 dirty folder) memory *)
      val keepFlags = Array.array (n, false)
      val hasAnyKeptDirty = ref false
      val () =
        let fun mark i =
          if i >= n then ()
          else
            (case (#folderIndex (Vector.sub (#orig ed, i)), Array.sub (#slots ed, i)) of
               (SOME fi, SlotKeep) =>
                 if Array.sub (dirty, fi) then (Array.update (keepFlags, i, true); hasAnyKeptDirty := true) else ()
             | (SOME fi, SlotMeta _) =>
                 if Array.sub (dirty, fi) then (Array.update (keepFlags, i, true); hasAnyKeptDirty := true) else ()
             | _ => ();
             mark (i + 1))
        in mark 0 end
      val keptData = Array.array (n, NONE : Word8Vector.vector option)
      fun flushDirtyFolder fIdx =
        let
          val slotIdxs = List.rev (Array.sub (byFolder, fIdx))
          fun takeKept si =
            let val v = Option.getOpt (Array.sub (keptData, si), Word8Vector.fromList [])
            in Array.update (keptData, si, NONE); v end
        in
          List.app (fn si =>
            let val e = Vector.sub (#orig ed, si)
            in
              case Array.sub (#slots ed, si) of
                SlotRemoved => ()
              | SlotKeep => SevenZipStream.addEntry w (entryToHdr e, takeKept si)
              | SlotMeta {newName, patch} =>
                  SevenZipStream.addEntry w (applyMetaPatch (entryToHdr e, newName, patch), takeKept si)
              | SlotReplace {hdr, src} => SevenZipStream.addEntry w (hdr, resolvePayload (src, #name hdr))
            end) slotIdxs
        end
      val curDirtyF = ref ~1
      val nextDirtyF = ref 0
      fun flushUpTo targetF =
        while !nextDirtyF < targetF do
          (if Array.sub (dirty, !nextDirtyF) then flushDirtyFolder (!nextDirtyF) else ();
           nextDirtyF := !nextDirtyF + 1)
      val () =
        if !hasAnyKeptDirty then
          SevenZip.streamAll (#arch ed, fn e => Array.sub (keepFlags, #index e), fn e =>
            let
              val fIdx = Option.valOf (#folderIndex e)
              val () =
                if fIdx <> !curDirtyF then
                  (if !curDirtyF >= 0 then flushDirtyFolder (!curDirtyF) else ();
                   flushUpTo fIdx;
                   curDirtyF := fIdx;
                   nextDirtyF := fIdx + 1)
                else ()
            in
              if #size e = IntInf.fromInt 0 then
                (Array.update (keptData, #index e, SOME (Word8Vector.fromList [])); fn _ => ())
              else
                let
                  val buf = ByteBuf.new (Int.min (65536, IntInf.toInt (IntInf.min (#size e, IntInf.fromInt 65536))))
                  val rem = ref (IntInf.toInt (#size e))
                in
                  fn sl =>
                    (ByteBuf.pushSlice (buf, sl);
                     rem := !rem - Word8VectorSlice.length sl;
                     if !rem <= 0 then Array.update (keptData, #index e, SOME (ByteBuf.toVector buf)) else ())
                end
            end)
        else ()
      val () = if !curDirtyF >= 0 then flushDirtyFolder (!curDirtyF) else ()
      val () = flushUpTo nf

      (* 3. Re-emit kept non-stream entries (directories, empty files, anti-items) *)
      val () = List.app (fn si =>
        let val e = Vector.sub (#orig ed, si)
        in
          case Array.sub (#slots ed, si) of
            SlotRemoved => ()
          | SlotKeep => SevenZipStream.addEntry w (entryToHdr e, Word8Vector.fromList [])
          | SlotMeta {newName, patch} =>
              SevenZipStream.addEntry w (applyMetaPatch (entryToHdr e, newName, patch), Word8Vector.fromList [])
          | SlotReplace {hdr, src} => SevenZipStream.addEntry w (hdr, resolvePayload (src, #name hdr))
        end) (List.rev (!noFolderSlots))

      (* 4. Emit queued additions *)
      val () = List.app (fn (hdr, src) =>
        SevenZipStream.addEntry w (hdr, resolvePayload (src, #name hdr))) (List.rev (!(#additionsRev ed)))
      val () = SevenZipStream.finishWriter w
    in () end

  fun commitToBytes opts ed =
    let val (sink, done) = ByteSink.toBytes ()
        val () = commitToSink (opts, ed, sink)
    in done () end

  fun commitToFile opts ed outPath =
    let val sink = ByteSink.toFile outPath handle ex => fail (SevenZip.IoError, NONE, exnMessage ex)
    in commitToSink (opts, ed, sink) handle ex => (ByteSink.close sink handle _ => (); raise ex) end

  fun commitAtomic opts ed targetPath =
    (FileIo.withAtomicFile targetPath (fn sink => commitToSink (opts, ed, sink)))
    handle ex as SevenZip.SevenZipError _ => raise ex
         | ex => fail (SevenZip.IoError, NONE, exnMessage ex)

  (* Fast O(delta + header) append when archive has clean PlainHeader footer at EOF *)
  fun appendToFile (opts : SevenZip.write_options) (path : string) (additions : SevenZip.entry_spec list) : unit =
    if not (OS.FileSys.access (path, [])) then SevenZip.createFile opts path additions
    else if null additions then ()
    else
      let
        fun fallback () =
          let
            val ed = openFile path
            val () = List.app (fn sp : SevenZip.entry_spec => addBytes ed (#header sp, #data sp)) additions
            val () = commitAtomic opts ed path handle ex => (close ed; raise ex)
          in close ed end
        val src = ByteSource.fromFile path handle ex => fail (SevenZip.IoError, NONE, exnMessage ex)
        val (fSize, fastInfoOpt) =
          let
            val sz = ByteSource.size src
            val info =
              if IntInf.< (sz, IntInf.fromInt 32) orelse Word8Vector.length (#prefix opts) > 0
                 orelse #encryptHeaders opts orelse #compressHeaders opts
                 orelse #sortEntries opts orelse #reproducible opts then NONE
              else
                (let
                   val sh = SevenZipFormat.decodeSignatureHeader (ByteSource.readExact (src, IntInf.fromInt 0, 32))
                   val nhOff = IntInf.+ (IntInf.fromInt 32, #nextHeaderOffset sh)
                   val nhEnd = IntInf.+ (nhOff, #nextHeaderSize sh)
                   val maxHdr = IntInf.fromInt (#maxHeaderBytes SevenZip.defaultLimits)
                 in
                   if nhEnd <> sz orelse #nextHeaderSize sh = IntInf.fromInt 0
                      orelse IntInf.> (#nextHeaderSize sh, maxHdr) then NONE
                   else
                     let
                       val rawNh = ByteSource.readExact (src, nhOff, IntInf.toInt (#nextHeaderSize sh))
                     in
                       if Crc32.compute rawNh <> #nextHeaderCrc sh then NONE
                       else
                         case SevenZipFormat.decodeNextHeader {rawBytes = rawNh, maxEntries = SOME 1048576, maxCodersPerFolder = 32} of
                           SevenZipFormat.PlainHeader ph => SOME (nhOff, #nextHeaderOffset sh, ph)
                         | SevenZipFormat.EncodedHeader _ => NONE
                     end
                 end handle _ => NONE)
            val () = ByteSource.close src
          in (sz, info) end
          handle ex => (ByteSource.close src handle _ => (); raise ex)
      in
        case fastInfoOpt of
          NONE => fallback ()
        | SOME (appendPos, oldRelOff, ph) =>
            let
              (* Encode ONLY the new entries as an independent mini-archive to harvest its packed bytes + StreamsInfo + FilesInfo *)
              val noCompHdrOpts : SevenZip.write_options = {
                method = #method opts, filter = #filter opts, solid = #solid opts,
                compressHeaders = false, password = #password opts, encryptHeaders = false,
                kdfCyclesPower = #kdfCyclesPower opts, prefix = Word8Vector.fromList [],
                reproducible = #reproducible opts, fixedTime = #fixedTime opts,
                sortEntries = #sortEntries opts, deterministicCryptoSeed = #deterministicCryptoSeed opts
              }
              val deltaFull = SevenZip.createBytes noCompHdrOpts additions
              val deltaSh = SevenZipFormat.decodeSignatureHeader (Word8VectorSlice.vector (Word8VectorSlice.slice (deltaFull, 0, SOME 32)))
              val deltaPackLen = IntInf.toInt (#nextHeaderOffset deltaSh)
              val deltaPack = Word8VectorSlice.vector (Word8VectorSlice.slice (deltaFull, 32, SOME deltaPackLen))
              val deltaNhRaw = Word8VectorSlice.vector (Word8VectorSlice.slice (deltaFull, 32 + deltaPackLen, SOME (IntInf.toInt (#nextHeaderSize deltaSh))))
              val deltaPh =
                case SevenZipFormat.decodeNextHeader {rawBytes = deltaNhRaw, maxEntries = NONE, maxCodersPerFolder = 32} of
                  SevenZipFormat.PlainHeader p => p
                | SevenZipFormat.EncodedHeader _ => raise Fail "expected PlainHeader"
              (* Merge old mainStreams + delta mainStreams (preserving packPos=0 with exact gap if any!) *)
              val mergedStreams =
                case (#mainStreams ph, #mainStreams deltaPh) of
                  (NONE, dOpt) =>
                    Option.map (fn d : SevenZipFormat.streams_info =>
                      {packPos = oldRelOff, packSizes = #packSizes d, packCrcs = #packCrcs d,
                       folders = #folders d, numUnpackStreamsPerFolder = #numUnpackStreamsPerFolder d,
                       subStreamSizes = #subStreamSizes d, subStreamCrcs = #subStreamCrcs d}) dOpt
                | (SOME m, NONE) => SOME m
                | (SOME m, SOME d) =>
                    let
                      val oldPackSum = List.foldl IntInf.+ (IntInf.fromInt 0) (#packSizes m)
                    in
                      if IntInf.+ (#packPos m, oldPackSum) <> oldRelOff then NONE
                      else
                        SOME {
                          packPos = #packPos m,
                          packSizes = #packSizes m @ #packSizes d,
                          packCrcs = [],
                          folders = #folders m @ #folders d,
                          numUnpackStreamsPerFolder = #numUnpackStreamsPerFolder m @ #numUnpackStreamsPerFolder d,
                          subStreamSizes = #subStreamSizes m @ #subStreamSizes d,
                          subStreamCrcs = #subStreamCrcs m @ #subStreamCrcs d
                        }
                    end
            in
              case mergedStreams of
                NONE => fallback ()
              | SOME ms =>
                  let
                    val (oldStreamFs, oldEmptyFs) = List.partition (fn f : SevenZipFormat.raw_file_info => #hasStream f) (#files ph)
                    val (newStreamFs, newEmptyFs) = List.partition (fn f : SevenZipFormat.raw_file_info => #hasStream f) (#files deltaPh)
                    val newHeaderBytes = SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
                      archiveProperties = #archiveProperties ph,
                      additionalStreams = #additionalStreams ph,
                      mainStreams = SOME ms,
                      files = oldStreamFs @ newStreamFs @ oldEmptyFs @ newEmptyFs,
                      unknownFileProperties = #unknownFileProperties ph
                    })
                    val newSig = SevenZipFormat.encodeSignatureHeader {
                      nextHeaderOffset = IntInf.+ (oldRelOff, IntInf.fromInt deltaPackLen),
                      nextHeaderSize = IntInf.fromInt (Word8Vector.length newHeaderBytes),
                      nextHeaderCrc = Crc32.compute newHeaderBytes
                    }
                    val tailBytes = Word8Vector.concat [deltaPack, newHeaderBytes]
                  in
                    (* Never leave stale trailing bytes if the rewritten header shrank *)
                    if IntInf.< (IntInf.+ (appendPos, IntInf.fromInt (Word8Vector.length tailBytes)), fSize) then
                      fallback ()
                    else
                      FileIo.withPatchFile path (fn pf =>
                        (FileIo.patchWriteAt (pf, appendPos, Word8VectorSlice.full tailBytes);
                         FileIo.patchWriteAt (pf, IntInf.fromInt 0, Word8VectorSlice.full newSig)))
                      handle ex => fail (SevenZip.IoError, NONE, exnMessage ex)
                  end
            end
      end
end
