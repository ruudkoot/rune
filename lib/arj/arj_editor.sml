(* Surgical lossless ARJ archive updater (docs/plans/lib/arj.md, M9).

   Implements: ARJ_EDITOR *)
structure ArjEditor :> ARJ_EDITOR =
struct
  fun fail (kind, entry, msg) =
    raise Arj.ArjError {kind = kind, entry = entry, offset = NONE, message = msg}

  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ReEncryptRaw of string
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
    prefixChanged : bool,
    securityEnvelopeCleared : bool,
    newChapter : int option
  }

  type metadata_patch = {
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    fileMode : Word32.word option,
    comment : string option,
    extendedHeaders : ArjFormat.ext_header list option,
    method : ArjFormat.method option
  }

  val emptyMetadataPatch : metadata_patch = {
    mtime = NONE,
    atime = NONE,
    ctime = NONE,
    fileMode = NONE,
    comment = NONE,
    extendedHeaders = NONE,
    method = NONE
  }

  type reencrypt_spec = {
    oldPassword : string option,
    newEncryption : (ArjFormat.encryption * string) option
  }

  datatype slot =
      SlotKeep of {
        entry : Arj.entry,
        renamedTo : string option,
        meta : metadata_patch,
        metaTouched : bool,
        reEncrypt : reencrypt_spec option,
        firstChapOverride : int option,
        lastChapOverride : int option
      }
    | SlotRemoved of Arj.entry
    | SlotReplaceBytes of {
        orig : Arj.entry,
        name : string,
        meta : metadata_patch,
        newEncryption : (ArjFormat.encryption * string) option,
        data : Word8Vector.vector
      }
    | SlotReplaceFile of {
        orig : Arj.entry,
        name : string,
        meta : metadata_patch,
        newEncryption : (ArjFormat.encryption * string) option,
        diskPath : string
      }
    | SlotAddBytes of {
        header : Arj.entry_header,
        data : Word8Vector.vector
      }
    | SlotAddFile of {
        header : Arj.entry_header,
        diskPath : string
      }

  type editor = {
    arch : Arj.archive,
    owned : bool,
    closed : bool ref,
    slots : slot list ref,
    addedRev : slot list ref,
    commentOverride : string option ref,
    archiveNameOverride : string option ref,
    prefixOverride : Word8Vector.vector option ref,
    protectionOverride : int option option ref,
    asNewChapter : bool ref,
    deletedChapters : int list ref
  }

  fun openArchive (arch : Arj.archive) : editor =
    let
      val initSlots =
        List.map (fn e => SlotKeep {
          entry = e, renamedTo = NONE, meta = emptyMetadataPatch, metaTouched = false,
          reEncrypt = NONE, firstChapOverride = NONE, lastChapOverride = NONE
        }) (Arj.entries arch)
    in
      {arch = arch,
       owned = false,
       closed = ref false,
       slots = ref initSlots,
       addedRev = ref [],
       commentOverride = ref NONE,
       archiveNameOverride = ref NONE,
       prefixOverride = ref NONE,
       protectionOverride = ref NONE,
       asNewChapter = ref false,
       deletedChapters = ref []}
    end

  fun openOwned (arch : Arj.archive) : editor =
    let val ed = openArchive arch
    in
      {arch = #arch ed, owned = true, closed = #closed ed, slots = #slots ed,
       addedRev = #addedRev ed,
       commentOverride = #commentOverride ed, archiveNameOverride = #archiveNameOverride ed,
       prefixOverride = #prefixOverride ed, protectionOverride = #protectionOverride ed,
       asNewChapter = #asNewChapter ed, deletedChapters = #deletedChapters ed}
    end

  fun allSlots (ed : editor) : slot list =
    case !(#addedRev ed) of
      [] => !(#slots ed)
    | revAdded =>
        let val s = !(#slots ed) @ List.rev revAdded
        in #slots ed := s; #addedRev ed := []; s end

  fun openBytesWith opts v = openOwned (Arj.openBytesWith opts v)
  fun openBytes v = openBytesWith Arj.defaultReadOptions v
  fun openFileWith opts p = openOwned (Arj.openFileWith opts p)
  fun openFile p = openFileWith Arj.defaultReadOptions p

  fun close (ed : editor) : unit =
    if !(#closed ed) then ()
    else (#closed ed := true; if #owned ed then Arj.close (#arch ed) else ())

  fun slotCurrentName sl =
    case sl of
      SlotKeep {entry, renamedTo, ...} => Option.getOpt (renamedTo, #name entry)
    | SlotRemoved _ => ""
    | SlotReplaceBytes {name, ...} => name
    | SlotReplaceFile {name, ...} => name
    | SlotAddBytes {header, ...} => #name header
    | SlotAddFile {header, ...} => #name header

  fun isLiveSlot (SlotRemoved _) = false
    | isLiveSlot _ = true

  fun addBytes (ed : editor) (hdr : Arj.entry_header, data : Word8Vector.vector) : unit =
    #addedRev ed := SlotAddBytes {header = hdr, data = data} :: !(#addedRev ed)

  fun addFile (ed : editor) (hdr : Arj.entry_header, diskPath : string) : unit =
    #addedRev ed := SlotAddFile {header = hdr, diskPath = diskPath} :: !(#addedRev ed)

  fun addDirectory (ed : editor) (name : string) : unit =
    let
      val h0 = Arj.makeEntryHeader name
      val hdr : Arj.entry_header = {
        name = #name h0, fileType = ArjFormat.Directory, method = SOME ArjFormat.Store,
        mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
        comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
        encryption = NONE, passwordModifier = NONE
      }
    in
      addBytes ed (hdr, Word8Vector.fromList [])
    end

  fun addSymlink (ed : editor) {name : string, target : string, mtime : DateTime.instant option} : unit =
    let
      val hdr : Arj.entry_header = {
        name = name, fileType = ArjFormat.UnixSpecial, method = SOME ArjFormat.Store,
        mtime = mtime, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0wxA1FF,
        comment = "", extendedHeaders = [ArjFormat.ExtUnixSpecial (ArjFormat.UxSymlink target)],
        firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
      }
    in
      addBytes ed (hdr, Word8Vector.fromList [])
    end

  fun replaceBytes (ed : editor) (name : string, data : Word8Vector.vector) : unit =
    let
      val found = ref false
      val next =
        List.map (fn s =>
          if isLiveSlot s andalso slotCurrentName s = name then
            (found := true;
             case s of
               SlotKeep {entry, renamedTo, meta, reEncrypt, ...} =>
                 SlotReplaceBytes {
                   orig = entry,
                   name = Option.getOpt (renamedTo, #name entry),
                   meta = meta,
                   newEncryption = case reEncrypt of SOME r => #newEncryption r | NONE => NONE,
                   data = data
                 }
             | SlotReplaceBytes {orig, name = nm, meta, newEncryption, ...} =>
                 SlotReplaceBytes {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, data = data}
             | SlotReplaceFile {orig, name = nm, meta, newEncryption, ...} =>
                 SlotReplaceBytes {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, data = data}
             | SlotAddBytes {header, ...} => SlotAddBytes {header = header, data = data}
             | SlotAddFile {header, ...} => SlotAddBytes {header = header, data = data}
             | SlotRemoved _ => s)
          else s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, SOME name, "replaceBytes target not found: " ^ name)
      else #slots ed := next
    end

  fun replaceFile (ed : editor) (name : string, diskPath : string) : unit =
    let
      val found = ref false
      val next =
        List.map (fn s =>
          if isLiveSlot s andalso slotCurrentName s = name then
            (found := true;
             case s of
               SlotKeep {entry, renamedTo, meta, reEncrypt, ...} =>
                 SlotReplaceFile {
                   orig = entry,
                   name = Option.getOpt (renamedTo, #name entry),
                   meta = meta,
                   newEncryption = case reEncrypt of SOME r => #newEncryption r | NONE => NONE,
                   diskPath = diskPath
                 }
             | SlotReplaceBytes {orig, name = nm, meta, newEncryption, ...} =>
                 SlotReplaceFile {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, diskPath = diskPath}
             | SlotReplaceFile {orig, name = nm, meta, newEncryption, ...} =>
                 SlotReplaceFile {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, diskPath = diskPath}
             | SlotAddBytes {header, ...} => SlotAddFile {header = header, diskPath = diskPath}
             | SlotAddFile {header, ...} => SlotAddFile {header = header, diskPath = diskPath}
             | SlotRemoved _ => s)
          else s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, SOME name, "replaceFile target not found: " ^ name)
      else #slots ed := next
    end

  fun entryChanged (orig : Arj.entry, hdr : Arj.entry_header, data : Word8Vector.vector) : bool =
    let
      val szDiff = #uncompressedSize orig <> IntInf.fromInt (Word8Vector.length data)
      val crcDiff = #crc32 orig <> Crc32.compute data
      val newer =
        case #mtime hdr of
          SOME t => IntInf.> (DateTime.instantToEpochNanos t, DateTime.instantToEpochNanos (Arj.effectiveUtcTime orig))
        | NONE => false
    in
      szDiff orelse crcDiff orelse newer
    end

  fun updateBytes (ed : editor) (hdr : Arj.entry_header, data : Word8Vector.vector) : bool =
    let
      val nm = #name hdr
      val existing = List.find (fn s => isLiveSlot s andalso slotCurrentName s = nm) (allSlots ed)
    in
      case existing of
        NONE => (addBytes ed (hdr, data); true)
      | SOME (SlotKeep {entry, ...}) =>
          if entryChanged (entry, hdr, data) then (replaceBytes ed (nm, data); true)
          else false
      | SOME _ => (replaceBytes ed (nm, data); true)
    end

  fun freshenBytes (ed : editor) (hdr : Arj.entry_header, data : Word8Vector.vector) : bool =
    let
      val nm = #name hdr
      val existing = List.find (fn s => isLiveSlot s andalso slotCurrentName s = nm) (allSlots ed)
    in
      case existing of
        NONE => false
      | SOME (SlotKeep {entry, ...}) =>
          if entryChanged (entry, hdr, data) then (replaceBytes ed (nm, data); true)
          else false
      | SOME _ => (replaceBytes ed (nm, data); true)
    end

  fun remove (ed : editor) (name : string) : bool =
    let
      val removed = ref false
      val next =
        List.mapPartial (fn s =>
          if isLiveSlot s andalso slotCurrentName s = name then
            (removed := true;
             case s of
               SlotKeep {entry, ...} => SOME (SlotRemoved entry)
             | SlotReplaceBytes {orig, ...} => SOME (SlotRemoved orig)
             | SlotReplaceFile {orig, ...} => SOME (SlotRemoved orig)
             | _ => NONE)
          else SOME s) (allSlots ed)
    in
      #slots ed := next;
      !removed
    end

  fun removeByIndex (ed : editor) (idx : int) : unit =
    let
      val found = ref false
      val next =
        List.map (fn s =>
          case s of
            SlotKeep {entry, ...} =>
              if #index entry = idx then (found := true; SlotRemoved entry) else s
          | SlotReplaceBytes {orig, ...} =>
              if #index orig = idx then (found := true; SlotRemoved orig) else s
          | SlotReplaceFile {orig, ...} =>
              if #index orig = idx then (found := true; SlotRemoved orig) else s
          | _ => s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, NONE, "removeByIndex out of range: " ^ Int.toString idx)
      else #slots ed := next
    end

  fun removeMatching (ed : editor) (pred : Arj.entry -> bool) : int =
    let
      val cnt = ref 0
      val next =
        List.map (fn s =>
          case s of
            SlotKeep {entry, ...} =>
              if pred entry then (cnt := !cnt + 1; SlotRemoved entry) else s
          | SlotReplaceBytes {orig, ...} =>
              if pred orig then (cnt := !cnt + 1; SlotRemoved orig) else s
          | SlotReplaceFile {orig, ...} =>
              if pred orig then (cnt := !cnt + 1; SlotRemoved orig) else s
          | _ => s) (allSlots ed)
    in
      #slots ed := next;
      !cnt
    end

  fun rename (ed : editor) {from : string, to : string} : unit =
    let
      val found = ref false
      val next =
        List.map (fn s =>
          if isLiveSlot s andalso slotCurrentName s = from then
            (found := true;
             case s of
               SlotKeep {entry, meta, metaTouched, reEncrypt, firstChapOverride, lastChapOverride, ...} =>
                 SlotKeep {entry = entry, renamedTo = SOME to, meta = meta, metaTouched = metaTouched,
                           reEncrypt = reEncrypt, firstChapOverride = firstChapOverride, lastChapOverride = lastChapOverride}
             | SlotReplaceBytes {orig, meta, newEncryption, data, ...} =>
                 SlotReplaceBytes {orig = orig, name = to, meta = meta, newEncryption = newEncryption, data = data}
             | SlotReplaceFile {orig, meta, newEncryption, diskPath, ...} =>
                 SlotReplaceFile {orig = orig, name = to, meta = meta, newEncryption = newEncryption, diskPath = diskPath}
             | SlotAddBytes {header = h, data} =>
                 SlotAddBytes {header = {
                   name = to, fileType = #fileType h, method = #method h, mtime = #mtime h,
                   atime = #atime h, ctime = #ctime h, dosTime = #dosTime h, fileMode = #fileMode h,
                   comment = #comment h, extendedHeaders = #extendedHeaders h,
                   firstChapter = #firstChapter h, lastChapter = #lastChapter h,
                   encryption = #encryption h, passwordModifier = #passwordModifier h
                 }, data = data}
             | SlotAddFile {header = h, diskPath} =>
                 SlotAddFile {header = {
                   name = to, fileType = #fileType h, method = #method h, mtime = #mtime h,
                   atime = #atime h, ctime = #ctime h, dosTime = #dosTime h, fileMode = #fileMode h,
                   comment = #comment h, extendedHeaders = #extendedHeaders h,
                   firstChapter = #firstChapter h, lastChapter = #lastChapter h,
                   encryption = #encryption h, passwordModifier = #passwordModifier h
                 }, diskPath = diskPath}
             | SlotRemoved _ => s)
          else s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, SOME from, "rename source not found: " ^ from)
      else #slots ed := next
    end

  fun stripPaths (ed : editor) : int =
    let
      val changed = ref 0
      fun baseOnly nm =
        let val p = ArchivePath.filespecPosition nm
        in if p = 0 then nm else String.substring (nm, p, String.size nm - p) end
      fun stripHdr (h : Arj.entry_header) =
        let val cur = #name h
            val stripped = baseOnly cur
        in
          if stripped <> cur andalso stripped <> "" then
            (changed := !changed + 1;
             {name = stripped, fileType = #fileType h, method = #method h, mtime = #mtime h,
              atime = #atime h, ctime = #ctime h, dosTime = #dosTime h, fileMode = #fileMode h,
              comment = #comment h, extendedHeaders = #extendedHeaders h,
              firstChapter = #firstChapter h, lastChapter = #lastChapter h,
              encryption = #encryption h, passwordModifier = #passwordModifier h})
          else h
        end
      val next =
        List.map (fn s =>
          case s of
            SlotKeep {entry, renamedTo, meta, metaTouched, reEncrypt, firstChapOverride, lastChapOverride} =>
              let
                val cur = Option.getOpt (renamedTo, #name entry)
                val stripped = baseOnly cur
              in
                if stripped <> cur andalso stripped <> "" then
                  (changed := !changed + 1;
                   SlotKeep {entry = entry, renamedTo = SOME stripped, meta = meta, metaTouched = metaTouched,
                             reEncrypt = reEncrypt, firstChapOverride = firstChapOverride, lastChapOverride = lastChapOverride})
                else s
              end
          | SlotReplaceBytes {orig, name, meta, newEncryption, data} =>
              let val stripped = baseOnly name
              in
                if stripped <> name andalso stripped <> "" then
                  (changed := !changed + 1;
                   SlotReplaceBytes {orig = orig, name = stripped, meta = meta, newEncryption = newEncryption, data = data})
                else s
              end
          | SlotReplaceFile {orig, name, meta, newEncryption, diskPath} =>
              let val stripped = baseOnly name
              in
                if stripped <> name andalso stripped <> "" then
                  (changed := !changed + 1;
                   SlotReplaceFile {orig = orig, name = stripped, meta = meta, newEncryption = newEncryption, diskPath = diskPath})
                else s
              end
          | SlotAddBytes {header, data} => SlotAddBytes {header = stripHdr header, data = data}
          | SlotAddFile {header, diskPath} => SlotAddFile {header = stripHdr header, diskPath = diskPath}
          | SlotRemoved _ => s) (allSlots ed)
    in
      #slots ed := next;
      !changed
    end

  fun mergePatch (a : metadata_patch, b : metadata_patch) : metadata_patch = {
    mtime = case #mtime b of SOME x => SOME x | NONE => #mtime a,
    atime = case #atime b of SOME x => SOME x | NONE => #atime a,
    ctime = case #ctime b of SOME x => SOME x | NONE => #ctime a,
    fileMode = case #fileMode b of SOME x => SOME x | NONE => #fileMode a,
    comment = case #comment b of SOME x => SOME x | NONE => #comment a,
    extendedHeaders = case #extendedHeaders b of SOME x => SOME x | NONE => #extendedHeaders a,
    method = case #method b of SOME x => SOME x | NONE => #method a
  }

  fun applyPatchToHdr (h : Arj.entry_header, p : metadata_patch) : Arj.entry_header = {
    name = #name h,
    fileType = #fileType h,
    method = case #method p of SOME x => SOME x | NONE => #method h,
    mtime = case #mtime p of SOME x => SOME x | NONE => #mtime h,
    atime = case #atime p of SOME x => SOME x | NONE => #atime h,
    ctime = case #ctime p of SOME x => SOME x | NONE => #ctime h,
    dosTime = #dosTime h,
    fileMode = case #fileMode p of SOME x => SOME x | NONE => #fileMode h,
    comment = Option.getOpt (#comment p, #comment h),
    extendedHeaders = Option.getOpt (#extendedHeaders p, #extendedHeaders h),
    firstChapter = #firstChapter h,
    lastChapter = #lastChapter h,
    encryption = #encryption h,
    passwordModifier = #passwordModifier h
  }

  fun setMetadata (ed : editor) (name : string, patch : metadata_patch) : unit =
    let
      val found = ref false
      val next =
        List.map (fn s =>
          if isLiveSlot s andalso slotCurrentName s = name then
            (found := true;
             case s of
               SlotKeep {entry, renamedTo, meta, reEncrypt, firstChapOverride, lastChapOverride, ...} =>
                 SlotKeep {entry = entry, renamedTo = renamedTo, meta = mergePatch (meta, patch),
                           metaTouched = true, reEncrypt = reEncrypt,
                           firstChapOverride = firstChapOverride, lastChapOverride = lastChapOverride}
             | SlotReplaceBytes {orig, name = nm, meta, newEncryption, data} =>
                 SlotReplaceBytes {orig = orig, name = nm, meta = mergePatch (meta, patch), newEncryption = newEncryption, data = data}
             | SlotReplaceFile {orig, name = nm, meta, newEncryption, diskPath} =>
                 SlotReplaceFile {orig = orig, name = nm, meta = mergePatch (meta, patch), newEncryption = newEncryption, diskPath = diskPath}
             | SlotAddBytes {header, data} =>
                 SlotAddBytes {header = applyPatchToHdr (header, patch), data = data}
             | SlotAddFile {header, diskPath} =>
                 SlotAddFile {header = applyPatchToHdr (header, patch), diskPath = diskPath}
             | SlotRemoved _ => s)
          else s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, SOME name, "setMetadata target not found: " ^ name)
      else #slots ed := next
    end

  fun setEncryption (ed : editor) {name : string, oldPassword : string option,
                                   newEncryption : (ArjFormat.encryption * string) option} : unit =
    let
      val found = ref false
      fun setHdrEnc (h : Arj.entry_header) : Arj.entry_header = {
        name = #name h, fileType = #fileType h, method = #method h, mtime = #mtime h,
        atime = #atime h, ctime = #ctime h, dosTime = #dosTime h, fileMode = #fileMode h,
        comment = #comment h, extendedHeaders = #extendedHeaders h,
        firstChapter = #firstChapter h, lastChapter = #lastChapter h,
        encryption = newEncryption, passwordModifier = #passwordModifier h
      }
      val next =
        List.map (fn s =>
          if isLiveSlot s andalso slotCurrentName s = name then
            (found := true;
             case s of
               SlotKeep {entry, renamedTo, meta, metaTouched, firstChapOverride, lastChapOverride, ...} =>
                 SlotKeep {entry = entry, renamedTo = renamedTo, meta = meta, metaTouched = metaTouched,
                           reEncrypt = SOME {oldPassword = oldPassword, newEncryption = newEncryption},
                           firstChapOverride = firstChapOverride, lastChapOverride = lastChapOverride}
             | SlotReplaceBytes {orig, name = nm, meta, data, ...} =>
                 SlotReplaceBytes {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, data = data}
             | SlotReplaceFile {orig, name = nm, meta, diskPath, ...} =>
                 SlotReplaceFile {orig = orig, name = nm, meta = meta, newEncryption = newEncryption, diskPath = diskPath}
             | SlotAddBytes {header, data} => SlotAddBytes {header = setHdrEnc header, data = data}
             | SlotAddFile {header, diskPath} => SlotAddFile {header = setHdrEnc header, diskPath = diskPath}
             | SlotRemoved _ => s)
          else s) (allSlots ed)
    in
      if not (!found) then fail (Arj.IoError, SOME name, "setEncryption target not found: " ^ name)
      else #slots ed := next
    end

  fun setArchiveComment (ed : editor) (c : string) : unit = #commentOverride ed := SOME c
  fun setArchiveName (ed : editor) (nm : string) : unit = #archiveNameOverride ed := SOME nm
  fun setPrefix (ed : editor) (p : Word8Vector.vector) : unit = #prefixOverride ed := SOME p
  fun setProtectionFactor (ed : editor) (f : int option) : unit = #protectionOverride ed := SOME f
  fun commitAsNewChapter (ed : editor) : unit = #asNewChapter ed := true

  fun deleteChapter (ed : editor) (chap : int) : unit =
    let
      val () = if chap < 1 orelse chap > 250 then fail (Arj.CorruptChapter, NONE, "chapter must be in 1..250") else ()
      val () = #deletedChapters ed := chap :: !(#deletedChapters ed)
      val next =
        List.map (fn s =>
          case s of
            SlotKeep {entry, renamedTo, meta, metaTouched, reEncrypt, firstChapOverride, lastChapOverride} =>
              let
                val fc = Option.getOpt (firstChapOverride, #firstChapter entry)
                val lc = Option.getOpt (lastChapOverride, #lastChapter entry)
              in
                if fc = chap andalso lc = chap then SlotRemoved entry
                else if lc = chap andalso fc < chap then
                  SlotKeep {entry = entry, renamedTo = renamedTo, meta = meta, metaTouched = true,
                            reEncrypt = reEncrypt, firstChapOverride = SOME fc, lastChapOverride = SOME (chap - 1)}
                else if fc = chap andalso lc > chap then
                  SlotKeep {entry = entry, renamedTo = renamedTo, meta = meta, metaTouched = true,
                            reEncrypt = reEncrypt, firstChapOverride = SOME (chap + 1), lastChapOverride = SOME lc}
                else s
              end
          | _ => s) (allSlots ed)
    in
      #slots ed := next
    end

  fun plan (ed : editor) : edit_plan =
    let
      val rawCnt = ref 0
      val writCnt = ref 0
      val remCnt = ref 0
      fun one s =
        case s of
          SlotRemoved e => (remCnt := !remCnt + 1; Remove (#name e))
        | SlotAddBytes {header, ...} => (writCnt := !writCnt + 1; Add (#name header))
        | SlotAddFile {header, ...} => (writCnt := !writCnt + 1; Add (#name header))
        | SlotReplaceBytes {name, ...} => (writCnt := !writCnt + 1; Replace name)
        | SlotReplaceFile {name, ...} => (writCnt := !writCnt + 1; Replace name)
        | SlotKeep {entry, renamedTo, meta, metaTouched, reEncrypt, ...} =>
            (case #method meta of
               SOME m =>
                 if m <> #method entry then (writCnt := !writCnt + 1; Recompress (Option.getOpt (renamedTo, #name entry)))
                 else (rawCnt := !rawCnt + 1; UpdateMetaRaw (Option.getOpt (renamedTo, #name entry)))
             | NONE =>
                 if Option.isSome reEncrypt then (rawCnt := !rawCnt + 1; ReEncryptRaw (Option.getOpt (renamedTo, #name entry)))
                 else
                   case renamedTo of
                     SOME to => (rawCnt := !rawCnt + 1; RenameRaw {from = #name entry, to = to})
                   | NONE =>
                       if metaTouched then (rawCnt := !rawCnt + 1; UpdateMetaRaw (#name entry))
                       else (rawCnt := !rawCnt + 1; KeepRaw (#name entry)))
      val acts = List.map one (allSlots ed)
      val m0 = Arj.mainHeader (#arch ed)
      val secCleared = #secured (#flags m0) orelse #oldSecured (#flags m0)
      val nextChap =
        if !(#asNewChapter ed) then SOME (Arj.chapterCount (#arch ed) + 1)
        else NONE
    in
      {actions = acts,
       rawCopied = !rawCnt,
       written = !writCnt,
       removed = !remCnt,
       commentChanged = Option.isSome (!(#commentOverride ed)),
       prefixChanged = Option.isSome (!(#prefixOverride ed)),
       securityEnvelopeCleared = secCleared,
       newChapter = nextChap}
    end

  fun streamDiskIntoWriter (w : ArjStream.writer, hdr : Arj.entry_header, diskPath : string) : unit =
    let
      val ew = ArjStream.beginEntry w hdr
      val () =
        (ignore (ArchiveFs.streamDiskFile {
           path = diskPath,
           chunkSize = 65536,
           onChunk = fn sl => ArjStream.writeChunk (ew, sl)
         }))
        handle ex as Arj.ArjError _ => raise ex
             | ex => fail (Arj.IoError, SOME (#name hdr), exnMessage ex)
    in
      ArjStream.endEntry ew
    end

  fun headerFromEntry (e : Arj.entry, nm : string, meta : metadata_patch,
                       encOpt : (ArjFormat.encryption * string) option,
                       fcOpt : int option, lcOpt : int option) : Arj.entry_header = {
    name = nm,
    fileType = #fileType e,
    method = case #method meta of SOME m => SOME m | NONE => SOME (#method e),
    mtime = case #mtime meta of SOME t => SOME t | NONE => #mtimeUtc e,
    atime = case #atime meta of SOME t => SOME t | NONE => #atimeUtc e,
    ctime = case #ctime meta of SOME t => SOME t | NONE => #ctimeUtc e,
    dosTime = #mtimeDos e,
    fileMode = case #fileMode meta of SOME m => SOME m | NONE => SOME (#fileMode e),
    comment = Option.getOpt (#comment meta, #comment e),
    extendedHeaders = Option.getOpt (#extendedHeaders meta, #extendedHeaders e),
    firstChapter = Option.getOpt (fcOpt, #firstChapter e),
    lastChapter = Option.getOpt (lcOpt, #lastChapter e),
    encryption = encOpt,
    passwordModifier = SOME (#passwordModifier e)
  }

  (* Write raw compressed bytes while optionally decrypting old cipher and/or encrypting with new cipher *)
  fun writeReEncryptedRaw (sink : ByteSink.sink, encScheme : Encoding.scheme, arch : Arj.archive,
                           e : Arj.entry, nm : string, meta : metadata_patch,
                           reEnc : reencrypt_spec, fc : int, lc : int) : ArjFormat.encryption =
    let
      val wasEnc = #garbled (#flags e)
      val isUnix = ArjFormat.usesUnixTimestamps {hostOs = #hostOs e, archiverVer = #archiverVer e}
      val (newRawMtime, newMtimeDos, newMtimeUtc) =
        case #mtime meta of
          NONE => (#rawMtime e, #mtimeDos e, #mtimeUtc e)
        | SOME inst =>
            if isUnix then (ArchiveTime.instantToUnixU32 inst, SOME (DateTime.instantToUtcPlain inst), SOME inst)
            else (ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain inst), SOME (DateTime.instantToUtcPlain inst), SOME inst)
      val newAtime = case #atime meta of SOME t => SOME t | NONE => #atimeUtc e
      val newCtime = case #ctime meta of SOME t => SOME t | NONE => #ctimeUtc e
      val decOpt =
        if not wasEnc then NONE
        else
          case #oldPassword reEnc of
            NONE => fail (Arj.PasswordRequired, SOME (#name e), "oldPassword required to decrypt/re-encrypt entry")
          | SOME pw =>
              SOME (ArjCrypto.initDecrypt {
                mode = #encryption e,
                password = pw,
                passwordModifier = #passwordModifier e,
                rawMtime = #rawMtime e
              } handle ArjCrypto.CryptoError {message, ...} =>
                  fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption e)), SOME (#name e), message))
      val (isNewGarb, newEncMode, encOpt) =
        case #newEncryption reEnc of
          NONE => (false, ArjFormat.NoEncryption, NONE)
        | SOME (ArjFormat.NoEncryption, _) => (false, ArjFormat.NoEncryption, NONE)
        | SOME (mode, pw) =>
            (true, mode,
             SOME (ArjCrypto.initEncrypt {
               mode = mode,
               password = pw,
               passwordModifier = #passwordModifier e,
               rawMtime = newRawMtime
             } handle ArjCrypto.CryptoError {message, ...} =>
                 fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode mode), SOME (#name e), message)))
      val fl0 = #flags e
      val fl : ArjFormat.local_flags = {
        raw = #raw fl0,
        garbled = isNewGarb,
        volume = false,
        extFile = false,
        pathSym = true,
        backup = #backup fl0,
        dualName = false
      }
      val comm = Option.getOpt (#comment meta, #comment e)
      val normNm = ArchivePath.normalizeSeparators nm
      val rawNm = Encoding.encodeString (encScheme, normNm) handle _ => Byte.stringToBytes normNm
      val rawCm = Encoding.encodeString (encScheme, comm) handle _ => Byte.stringToBytes comm
      val lh : ArjFormat.local_header = {
        firstHeaderSize = if Option.isSome newAtime orelse Option.isSome newCtime then ArjFormat.r9LocalFirstHeaderSize else ArjFormat.minFirstHeaderSize,
        archiverVer = #archiverVer e,
        minVerToExtract = #minVerToExtract e,
        hostOs = #hostOs e,
        flags = fl,
        method = #method e,
        fileType = #fileType e,
        passwordModifier = #passwordModifier e,
        rawMtime = newRawMtime,
        mtimeDos = newMtimeDos,
        mtimeUtc = newMtimeUtc,
        atimeDos = Option.map DateTime.instantToUtcPlain newAtime,
        atimeUtc = newAtime,
        ctimeDos = Option.map DateTime.instantToUtcPlain newCtime,
        ctimeUtc = newCtime,
        compressedSize = #compressedSize e,
        uncompressedSize = #uncompressedSize e,
        crc32 = #crc32 e,
        filespecPos = ArchivePath.filespecPosition normNm,
        fileMode = Option.getOpt (#fileMode meta, #fileMode e),
        firstChapter = fc,
        lastChapter = lc,
        extFilePos = IntInf.fromInt 0,
        origSizeFull = NONE,
        rawExtraData = Word8Vector.fromList [],
        name = normNm,
        rawName = rawNm,
        altName = NONE,
        comment = comm,
        rawComment = rawCm,
        headerCrc32 = 0w0,
        extendedHeaders = Option.getOpt (#extendedHeaders meta, #extendedHeaders e)
      }
      val hdrBytes =
        ArjFormat.encodeLocalHeader {header = lh, encoding = encScheme}
        handle Fail msg => fail (Arj.HeaderLimitExceeded, SOME normNm, msg)
      val () = ByteSink.writeBytes (sink, hdrBytes)
      val () = Arj.streamRawCompressed (arch, e, fn sl =>
        let
          val s1 =
            case decOpt of
              NONE => sl
            | SOME st => Word8VectorSlice.full (ArjCrypto.transformSlice (st, sl))
          val s2 =
            case encOpt of
              NONE => s1
            | SOME st => Word8VectorSlice.full (ArjCrypto.transformSlice (st, s1))
        in
          ByteSink.writeSlice (sink, s2)
        end)
    in
      newEncMode
    end

  fun commitToBytes (opts0 : Arj.write_options) (ed : editor) : Word8Vector.vector =
    let
      val arch = #arch ed
      val m0 = Arj.mainHeader arch
      val effPrefix =
        case !(#prefixOverride ed) of
          SOME p => p
        | NONE => if Word8Vector.length (#prefix opts0) > 0 then #prefix opts0 else Arj.prefixBytes arch
      val effComment =
        case !(#commentOverride ed) of
          SOME c => c
        | NONE => if #comment opts0 <> "" then #comment opts0 else #comment m0
      val effArchName =
        case !(#archiveNameOverride ed) of
          SOME nm => nm
        | NONE => if #archiveName m0 <> "" then #archiveName m0 else #archiveName opts0
      val effProt =
        case !(#protectionOverride ed) of
          SOME optF => optF
        | NONE =>
            (case #protectionFactor opts0 of
               SOME f => SOME f
             | NONE => if #arjProtect (#flags m0) andalso #protectionFactor m0 > 0 then SOME (#protectionFactor m0) else NONE)
      (* Determine whether any live slot remains encrypted or introduces a new encryption mode *)
      val liveSlots = allSlots ed
      val detectedEnc =
        let
          fun findE [] =
                (case #encryption opts0 of
                   SOME (m, _) => m
                 | NONE => ArjFormat.NoEncryption)
            | findE (SlotKeep {reEncrypt = SOME {newEncryption = SOME (m, _), ...}, ...} :: rest) =
                if m <> ArjFormat.NoEncryption then m else findE rest
            | findE (SlotKeep {reEncrypt = SOME {newEncryption = NONE, ...}, ...} :: rest) =
                findE rest
            | findE (SlotKeep {entry, reEncrypt = NONE, ...} :: rest) =
                if #garbled (#flags entry) andalso #encryption entry <> ArjFormat.NoEncryption then
                  #encryption entry
                else findE rest
            | findE (SlotReplaceBytes {newEncryption = SOME (m, _), ...} :: rest) =
                if m <> ArjFormat.NoEncryption then m else findE rest
            | findE (SlotReplaceFile {newEncryption = SOME (m, _), ...} :: rest) =
                if m <> ArjFormat.NoEncryption then m else findE rest
            | findE (SlotAddBytes {header, ...} :: rest) =
                (case #encryption header of
                   SOME (m, _) => if m <> ArjFormat.NoEncryption then m else findE rest
                 | NONE => findE rest)
            | findE (SlotAddFile {header, ...} :: rest) =
                (case #encryption header of
                   SOME (m, _) => if m <> ArjFormat.NoEncryption then m else findE rest
                 | NONE => findE rest)
            | findE (SlotRemoved e :: rest) =
                if !(#asNewChapter ed) andalso #garbled (#flags e) andalso #encryption e <> ArjFormat.NoEncryption then
                  #encryption e
                else findE rest
            | findE (_ :: rest) = findE rest
        in
          findE liveSlots
        end
      val effOpts : Arj.write_options = {
        archiveName = effArchName,
        comment = effComment,
        defaultMethod = #defaultMethod opts0,
        fallbackToStore = #fallbackToStore opts0,
        hostOs = #hostOs opts0,
        encoding = #encoding opts0,
        ansiCodepage = #ansiCodepage opts0 orelse #ansiCodepage (#flags m0),
        emitR9Timestamps = #emitR9Timestamps opts0,
        prefix = effPrefix,
        reproducible = #reproducible opts0,
        fixedTime = #fixedTime opts0,
        sortEntries = #sortEntries opts0,
        encryption =
          case #encryption opts0 of
            SOME x => SOME x
          | NONE => if detectedEnc <> ArjFormat.NoEncryption then SOME (detectedEnc, "") else NONE,
        passwordModifier = #passwordModifier opts0,
        protectionFactor = NONE,
        maxStreamBufferBytes = #maxStreamBufferBytes opts0
      }
      val newChapOpt =
        if !(#asNewChapter ed) then SOME (Int.max (1, Arj.chapterCount arch + 1)) else NONE
      val encScheme = if #ansiCodepage effOpts then Encoding.Windows1252 else #encoding effOpts
      val (sink, done) = ByteSink.toBytes ()
      (* Don't auto-encrypt newly added entries with dummy "" password *)
      val streamOpts : Arj.write_options = {
        archiveName = #archiveName effOpts,
        comment = #comment effOpts,
        defaultMethod = #defaultMethod effOpts,
        fallbackToStore = #fallbackToStore effOpts,
        hostOs = #hostOs effOpts,
        encoding = #encoding effOpts,
        ansiCodepage = #ansiCodepage effOpts,
        emitR9Timestamps = #emitR9Timestamps effOpts,
        prefix = #prefix effOpts,
        reproducible = #reproducible effOpts,
        fixedTime = #fixedTime effOpts,
        sortEntries = #sortEntries effOpts,
        encryption = #encryption opts0,
        passwordModifier = #passwordModifier effOpts,
        protectionFactor = NONE,
        maxStreamBufferBytes = #maxStreamBufferBytes effOpts
      }
      val w = ArjStream.newWriter streamOpts sink

      (* Preserve existing chapter markers (except deleted ones) *)
      val delChaps = !(#deletedChapters ed)
      val () =
        List.app (fn ch : Arj.chapter_info =>
          if List.exists (fn d => d = #chapter ch) delChaps then ()
          else ArjStream.addChapterMark w {chapter = #chapter ch, mtime = #timestamp ch})
          (Arj.chapters arch)

      (* Emit all slots *)
      fun tagChap (h : Arj.entry_header) : Arj.entry_header =
        case newChapOpt of
          NONE => h
        | SOME c => {
            name = #name h, fileType = #fileType h, method = #method h, mtime = #mtime h,
            atime = #atime h, ctime = #ctime h, dosTime = #dosTime h, fileMode = #fileMode h,
            comment = #comment h, extendedHeaders = #extendedHeaders h,
            firstChapter = c, lastChapter = c,
            encryption = #encryption h, passwordModifier = #passwordModifier h
          }

      fun emitSlot s =
        case s of
          SlotRemoved e =>
            (case newChapOpt of
               NONE => ()
             | SOME _ =>
                 (* In chapter-append mode, keep old entry pinned to its previous chapters! *)
                 ArjStream.copyRawEntry w (arch, e))
        | SlotAddBytes {header, data} => ArjStream.addEntry w (tagChap header, data)
        | SlotAddFile {header, diskPath} => streamDiskIntoWriter (w, tagChap header, diskPath)
        | SlotReplaceBytes {orig, name, meta, newEncryption, data} =>
            let
              val () = case newChapOpt of SOME _ => ArjStream.copyRawEntry w (arch, orig) | NONE => ()
              val hdr = tagChap (headerFromEntry (orig, name, meta, newEncryption, NONE, NONE))
            in
              ArjStream.addEntry w (hdr, data)
            end
        | SlotReplaceFile {orig, name, meta, newEncryption, diskPath} =>
            let
              val () = case newChapOpt of SOME _ => ArjStream.copyRawEntry w (arch, orig) | NONE => ()
              val hdr = tagChap (headerFromEntry (orig, name, meta, newEncryption, NONE, NONE))
            in
              streamDiskIntoWriter (w, hdr, diskPath)
            end
        | SlotKeep {entry, renamedTo, meta, metaTouched, reEncrypt, firstChapOverride, lastChapOverride} =>
            let
              val effName = Option.getOpt (renamedTo, #name entry)
              val fc = Option.getOpt (firstChapOverride, if Option.isSome newChapOpt andalso #firstChapter entry = 0 then 1 else #firstChapter entry)
              val lc =
                case newChapOpt of
                  SOME c => c
                | NONE => Option.getOpt (lastChapOverride, #lastChapter entry)
              val needRecomp =
                case #method meta of
                  SOME m => m <> #method entry
                | NONE => false
            in
              if needRecomp then
                let
                  val plain =
                    case reEncrypt of
                      SOME {oldPassword = SOME pw, ...} => Arj.readEntryWithPassword (arch, entry, pw)
                    | _ => Arj.readEntry (arch, entry)
                  val newEncOpt = case reEncrypt of SOME r => #newEncryption r | NONE => NONE
                  val hdr = headerFromEntry (entry, effName, meta, newEncOpt, SOME fc, SOME lc)
                in
                  ArjStream.addEntry w (hdr, plain)
                end
              else
                case reEncrypt of
                  SOME reEnc =>
                    ignore (writeReEncryptedRaw (sink, encScheme, arch, entry, effName, meta, reEnc, fc, lc))
                | NONE =>
                    if Option.isSome renamedTo orelse metaTouched orelse Option.isSome newChapOpt
                       orelse Option.isSome firstChapOverride orelse Option.isSome lastChapOverride then
                      ArjStream.copyRawEntryWith w (arch, entry, {
                        name = renamedTo,
                        comment = #comment meta,
                        mtime = #mtime meta,
                        fileMode = #fileMode meta,
                        firstChapter = SOME fc,
                        lastChapter = SOME lc,
                        extendedHeaders = #extendedHeaders meta
                      })
                    else
                      ArjStream.copyRawEntry w (arch, entry)
            end

      val () = List.app emitSlot liveSlots
      val () =
        case newChapOpt of
          SOME c => ArjStream.addChapterMark w {chapter = c, mtime = #fixedTime opts0}
        | NONE => ()
      val () = ArjStream.finishWriter w
      val rawOut0 = done ()
      (* If any entry was re-encrypted with a non-default cipher mode, patch Main Header encryptionVer *)
      val rawOut =
        if detectedEnc <> ArjFormat.NoEncryption then
          let
            val pOff = Word8Vector.length effPrefix
            val bSz = Binary.getU16LE (rawOut0, pOff + 2)
            val arr = Word8Array.tabulate (Word8Vector.length rawOut0, fn i => Word8Vector.sub (rawOut0, i))
            val () = Word8Array.update (arr, pOff + 8, Word8.orb (Word8Array.sub (arr, pOff + 8), 0wx01))
            val () = Word8Array.update (arr, pOff + 32, Word8.fromInt (ArjFormat.encryptionToCode detectedEnc))
            val crc = Crc32.finish (Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (arr, pOff + 4, SOME bSz)))
            val () = Word8Array.update (arr, pOff + 4 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (crc, 0wxFF))))
            val () = Word8Array.update (arr, pOff + 5 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w8), 0wxFF))))
            val () = Word8Array.update (arr, pOff + 6 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w16), 0wxFF))))
            val () = Word8Array.update (arr, pOff + 7 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w24), 0wxFF))))
          in
            Word8Array.vector arr
          end
        else rawOut0
    in
      case effProt of
        NONE => rawOut
      | SOME f =>
          (ArjProtect.attachBytes {archiveBytes = rawOut, factor = f})
          handle ArjProtect.ProtectError msg => fail (Arj.ProtectErrorKind, NONE, msg)
    end

  fun commitToFile (opts : Arj.write_options) (ed : editor) (outPath : string) : unit =
    let
      val bytes = commitToBytes opts ed
      val sink = ByteSink.toFile outPath
        handle ex => fail (Arj.IoError, NONE, exnMessage ex)
    in
      (ByteSink.writeBytes (sink, bytes);
       ByteSink.flush sink;
       ByteSink.close sink)
      handle ex => (ByteSink.close sink; raise ex)
    end

  fun commitAtomic (opts : Arj.write_options) (ed : editor) (targetPath : string) : unit =
    let
      val bytes = commitToBytes opts ed
      val () = close ed
    in
      FileIo.writeBytesAtomic (targetPath, bytes)
      handle ex as Arj.ArjError _ => raise ex
           | ex => fail (Arj.IoError, NONE, exnMessage ex)
    end

  (* Fast O(delta) in-place append directly over the trailing 4-byte EOA marker *)
  fun appendToFile (opts : Arj.write_options) (path : string) (additions : Arj.entry_spec list) : unit =
    if not (OS.FileSys.access (path, [])) then
      Arj.createFile opts path additions
    else if null additions then ()
    else
      let
        val arch = Arj.openFile path
        val m0 = Arj.mainHeader arch
        val addEnc =
          case #encryption opts of
            SOME (e, _) => e
          | NONE =>
              let
                fun fe [] = ArjFormat.NoEncryption
                  | fe (sp :: rs) =
                      case #encryption (#header sp) of
                        SOME (e, _) => if e <> ArjFormat.NoEncryption then e else fe rs
                      | NONE => fe rs
              in fe additions end
        val addMaxChap =
          List.foldl (fn (sp : Arj.entry_spec, m) => Int.max (m, #lastChapter (#header sp))) 0 additions
        val needsFullRewrite =
          #arjProtect (#flags m0) orelse #secured (#flags m0) orelse #oldSecured (#flags m0)
          orelse #volume (#flags m0)
          orelse Option.isSome (#protectionFactor opts)
          orelse Option.isSome (Arj.protectionInfo arch)
          orelse (addEnc <> ArjFormat.NoEncryption andalso addEnc <> #encryption m0)
          orelse (addMaxChap > #lastChapter m0)
          orelse (#ansiCodepage opts <> #ansiCodepage (#flags m0))
        val () = Arj.close arch
      in
        if needsFullRewrite then
          let
            val ed = openFile path
            val () = List.app (fn sp : Arj.entry_spec => addBytes ed (#header sp, #data sp)) additions
          in
            commitAtomic opts ed path
          end
        else
          let
            (* Verify trailing 4 bytes are the EOA marker 0x60 0xEA 0x00 0x00 *)
            val src = ByteSource.fromFile path
            val fSize = ByteSource.size src
            val tail4 =
              if IntInf.>= (fSize, IntInf.fromInt 4) then
                ByteSource.readExact (src, IntInf.- (fSize, IntInf.fromInt 4), 4)
              else Word8Vector.fromList []
            val () = ByteSource.close src
          in
            if tail4 <> ArjFormat.endOfArchiveMarker then
              let
                val ed = openFile path
                val () = List.app (fn sp : Arj.entry_spec => addBytes ed (#header sp, #data sp)) additions
              in
                commitAtomic opts ed path
              end
            else
              let
                (* Encode only the new entries + new 4-byte EOA marker with empty prefix/protection *)
                val deltaOpts : Arj.write_options = {
                  archiveName = #archiveName opts,
                  comment = #comment opts,
                  defaultMethod = #defaultMethod opts,
                  fallbackToStore = #fallbackToStore opts,
                  hostOs = #hostOs opts,
                  encoding = #encoding opts,
                  ansiCodepage = #ansiCodepage opts,
                  emitR9Timestamps = #emitR9Timestamps opts,
                  prefix = Word8Vector.fromList [],
                  reproducible = #reproducible opts,
                  fixedTime = #fixedTime opts,
                  sortEntries = #sortEntries opts,
                  encryption = #encryption opts,
                  passwordModifier = #passwordModifier opts,
                  protectionFactor = NONE,
                  maxStreamBufferBytes = #maxStreamBufferBytes opts
                }
                val deltaFull = Arj.createBytes deltaOpts additions
                (* Skip the new Main Header to get exact [local_hdr + payload]* + EOA bytes *)
                val mSz = Binary.getU16LE (deltaFull, 2)
                val entriesOff = 4 + mSz + 4 + 2 (* no ext hdrs on freshly built main hdr *)
                val deltaSlice = Word8VectorSlice.slice (deltaFull, entriesOff, NONE)
                val eoaPos = IntInf.- (fSize, IntInf.fromInt 4)
              in
                FileIo.withPatchFile path (fn pf => FileIo.patchWriteAt (pf, eoaPos, deltaSlice))
                handle ex as Arj.ArjError _ => raise ex
                     | ex => fail (Arj.IoError, NONE, exnMessage ex)
              end
          end
      end
end
