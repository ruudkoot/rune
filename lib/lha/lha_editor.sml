(* Surgical lossless LHA archive updater (docs/plans/lib/lha.md, M7).

   Implements: LHA_EDITOR *)
structure LhaEditor :> LHA_EDITOR =
struct
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ConvertLevelRaw of {name : string, toLevel : LhaFormat.header_level}
    | Recompress of string
    | Replace of string
    | Add of string
    | Remove of string

  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int,
    prefixChanged : bool
  }

  type metadata_patch = {
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    unixMode : Word32.word option,
    comment : string option,
    level : LhaFormat.header_level option,
    extraHeaders : LhaFormat.ext_header list option,
    method : LhaFormat.method option
  }

  val emptyMetadataPatch : metadata_patch = {
    mtime = NONE,
    atime = NONE,
    ctime = NONE,
    unixMode = NONE,
    comment = NONE,
    level = NONE,
    extraHeaders = NONE,
    method = NONE
  }

  fun fail (kind, entry, msg) =
    raise Lha.LhaError {kind = kind, entry = entry, offset = NONE, message = msg}

  datatype payload_src =
      PayBytes of Word8Vector.vector
    | PayFile of string

  datatype slot_state =
      SlotKeep
    | SlotRemoved
    | SlotEdit of {newName : string option, patch : metadata_patch}
    | SlotReplace of {hdr : Lha.entry_header, src : payload_src}

  type editor = {
    arch : Lha.archive,
    ownsArch : bool,
    closed : bool ref,
    orig : Lha.entry vector,
    slots : slot_state array,
    additionsRev : (Lha.entry_header * payload_src) list ref,
    convertLevel : LhaFormat.header_level option ref,
    prefixOverride : Word8Vector.vector option ref
  }

  fun openArchive (arch : Lha.archive) : editor =
    let
      val v = Vector.fromList (Lha.entries arch)
      val n = Vector.length v
    in
      {arch = arch, ownsArch = false, closed = ref false, orig = v,
       slots = Array.array (n, SlotKeep), additionsRev = ref [],
       convertLevel = ref NONE, prefixOverride = ref NONE}
    end

  fun mkOwned arch =
    let
      val v = Vector.fromList (Lha.entries arch)
      val n = Vector.length v
    in
      {arch = arch, ownsArch = true, closed = ref false, orig = v,
       slots = Array.array (n, SlotKeep), additionsRev = ref [],
       convertLevel = ref NONE, prefixOverride = ref NONE}
    end

  fun openBytesWith opts data = mkOwned (Lha.openBytesWith opts data)
  fun openBytes data = openBytesWith Lha.defaultReadOptions data
  fun openFileWith opts path = mkOwned (Lha.openFileWith opts path)
  fun openFile path = openFileWith Lha.defaultReadOptions path

  fun close (ed : editor) =
    if !(#closed ed) then ()
    else (#closed ed := true; if #ownsArch ed then Lha.close (#arch ed) else ())

  fun slotCurrentName (ed : editor, i : int) : string option =
    case Array.sub (#slots ed, i) of
      SlotRemoved => NONE
    | SlotKeep => SOME (#name (Vector.sub (#orig ed, i)))
    | SlotEdit {newName, ...} => SOME (Option.getOpt (newName, #name (Vector.sub (#orig ed, i))))
    | SlotReplace {hdr, ...} => SOME (#name hdr)

  fun findLastSlotByName (ed : editor, nm : string) : int option =
    let
      fun lp i =
        if i < 0 then NONE
        else if slotCurrentName (ed, i) = SOME nm then SOME i
        else lp (i - 1)
    in lp (Vector.length (#orig ed) - 1) end

  fun entryToHeader (e : Lha.entry) : Lha.entry_header = {
    name = #name e,
    kind = #kind e,
    method = SOME (#method e),
    level = SOME (#level e),
    mtime = #mtimeUtc e,
    atime = #atimeUtc e,
    ctime = #ctimeUtc e,
    dosTime = #mtimeDos e,
    unixMode = #unixMode e,
    dosAttrs = SOME (#dosAttrs (#header e)),
    uid = #uid e,
    gid = #gid e,
    userName = #userName e,
    groupName = #groupName e,
    comment = #comment e,
    extraHeaders = #extendedHeaders (#header e)
  }

  fun mergePatch (a : metadata_patch, b : metadata_patch) : metadata_patch = {
    mtime = case #mtime b of SOME _ => #mtime b | NONE => #mtime a,
    atime = case #atime b of SOME _ => #atime b | NONE => #atime a,
    ctime = case #ctime b of SOME _ => #ctime b | NONE => #ctime a,
    unixMode = case #unixMode b of SOME _ => #unixMode b | NONE => #unixMode a,
    comment = case #comment b of SOME _ => #comment b | NONE => #comment a,
    level = case #level b of SOME _ => #level b | NONE => #level a,
    extraHeaders = case #extraHeaders b of SOME _ => #extraHeaders b | NONE => #extraHeaders a,
    method = case #method b of SOME _ => #method b | NONE => #method a
  }

  fun ensureOpen (ed : editor) =
    if !(#closed ed) then fail (Lha.IoError, NONE, "LhaEditor is closed") else ()

  fun addBytes (ed : editor) (hdr : Lha.entry_header, data : Word8Vector.vector) =
    (ensureOpen ed; #additionsRev ed := (hdr, PayBytes data) :: !(#additionsRev ed))

  fun addFile (ed : editor) (hdr : Lha.entry_header, diskPath : string) =
    (ensureOpen ed; #additionsRev ed := (hdr, PayFile diskPath) :: !(#additionsRev ed))

  fun addDirectory (ed : editor) (name : string) =
    let
      val base = Lha.makeEntryHeader name
      val eh = {
        name = #name base, kind = LhaFormat.Directory, method = SOME LhaFormat.Lhd,
        level = NONE, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE,
        unixMode = SOME 0wx41ED, dosAttrs = SOME 0wx10, uid = NONE, gid = NONE,
        userName = NONE, groupName = NONE, comment = "", extraHeaders = []
      }
    in addBytes ed (eh, Word8Vector.fromList []) end

  fun addSymlink (ed : editor) {name : string, target : string, mtime : DateTime.instant option} =
    let
      val base = Lha.makeEntryHeader name
      val eh = {
        name = #name base, kind = LhaFormat.Symlink target, method = SOME LhaFormat.Lhd,
        level = NONE, mtime = mtime, atime = NONE, ctime = NONE, dosTime = NONE,
        unixMode = SOME 0wxA1FF, dosAttrs = SOME 0wx20, uid = NONE, gid = NONE,
        userName = NONE, groupName = NONE, comment = "", extraHeaders = []
      }
    in addBytes ed (eh, Word8Vector.fromList []) end

  fun applyPatchToHeader (h0 : Lha.entry_header, newName : string option, p : metadata_patch) : Lha.entry_header = {
    name = Option.getOpt (newName, #name h0),
    kind = #kind h0,
    method = case #method p of SOME _ => #method p | NONE => #method h0,
    level = case #level p of SOME _ => #level p | NONE => #level h0,
    mtime = case #mtime p of SOME _ => #mtime p | NONE => #mtime h0,
    atime = case #atime p of SOME _ => #atime p | NONE => #atime h0,
    ctime = case #ctime p of SOME _ => #ctime p | NONE => #ctime h0,
    dosTime = #dosTime h0,
    unixMode = case #unixMode p of SOME _ => #unixMode p | NONE => #unixMode h0,
    dosAttrs = #dosAttrs h0, uid = #uid h0, gid = #gid h0,
    userName = #userName h0, groupName = #groupName h0,
    comment = Option.getOpt (#comment p, #comment h0),
    extraHeaders = Option.getOpt (#extraHeaders p, #extraHeaders h0)
  }

  fun replaceSlot (ed : editor, name : string, src : payload_src) =
    let val () = ensureOpen ed
    in
      case findLastSlotByName (ed, name) of
        NONE => fail (Lha.IoError, SOME name, "entry not found for replace: " ^ name)
      | SOME i =>
          let
            val e = Vector.sub (#orig ed, i)
            val eh0 =
              case Array.sub (#slots ed, i) of
                SlotKeep => entryToHeader e
              | SlotEdit {newName, patch} => applyPatchToHeader (entryToHeader e, newName, patch)
              | SlotReplace {hdr, ...} => hdr
              | SlotRemoved => entryToHeader e
            val eh = {
              name = name, kind = LhaFormat.File, method = #method eh0, level = #level eh0,
              mtime = #mtime eh0, atime = #atime eh0, ctime = #ctime eh0, dosTime = #dosTime eh0,
              unixMode = #unixMode eh0, dosAttrs = #dosAttrs eh0, uid = #uid eh0, gid = #gid eh0,
              userName = #userName eh0, groupName = #groupName eh0, comment = #comment eh0,
              extraHeaders = #extraHeaders eh0
            }
          in Array.update (#slots ed, i, SlotReplace {hdr = eh, src = src}) end
    end

  fun replaceBytes (ed : editor) (name : string, data : Word8Vector.vector) =
    replaceSlot (ed, name, PayBytes data)

  fun replaceFile (ed : editor) (name : string, diskPath : string) =
    replaceSlot (ed, name, PayFile diskPath)

  fun isNewerOrDiff (e : Lha.entry, hdr : Lha.entry_header, data : Word8Vector.vector) : bool =
    let
      val newer =
        case #mtime hdr of
          SOME tNew => DateTime.compareInstant (tNew, Lha.effectiveUtcTime e) = GREATER
        | NONE => false
      val diffSize = IntInf.fromInt (Word8Vector.length data) <> #uncompressedSize e
      val diffCrc = Crc16Ibm.compute data <> #crc16 e
    in newer orelse diffSize orelse diffCrc end

  fun updateBytes (ed : editor) (hdr : Lha.entry_header, data : Word8Vector.vector) : bool =
    let val () = ensureOpen ed
    in
      case findLastSlotByName (ed, #name hdr) of
        NONE => (addBytes ed (hdr, data); true)
      | SOME i =>
          let val e = Vector.sub (#orig ed, i)
          in
            if isNewerOrDiff (e, hdr, data) then
              (Array.update (#slots ed, i, SlotReplace {hdr = hdr, src = PayBytes data}); true)
            else false
          end
    end

  fun freshenBytes (ed : editor) (hdr : Lha.entry_header, data : Word8Vector.vector) : bool =
    let val () = ensureOpen ed
    in
      case findLastSlotByName (ed, #name hdr) of
        NONE => false
      | SOME i =>
          let val e = Vector.sub (#orig ed, i)
          in
            if isNewerOrDiff (e, hdr, data) then
              (Array.update (#slots ed, i, SlotReplace {hdr = hdr, src = PayBytes data}); true)
            else false
          end
    end

  fun remove (ed : editor) (name : string) : bool =
    let
      val () = ensureOpen ed
      val n = Vector.length (#orig ed)
      val hit = ref false
      fun lp i =
        if i >= n then ()
        else
          (if slotCurrentName (ed, i) = SOME name then
             (Array.update (#slots ed, i, SlotRemoved); hit := true)
           else ();
           lp (i + 1))
      val () = lp 0
      val remAdds = List.filter (fn (h : Lha.entry_header, _) => #name h <> name) (!(#additionsRev ed))
      val () = if List.length remAdds <> List.length (!(#additionsRev ed)) then (hit := true; #additionsRev ed := remAdds) else ()
    in !hit end

  fun removeByIndex (ed : editor) (idx : int) : unit =
    (ensureOpen ed;
     if idx < 0 orelse idx >= Vector.length (#orig ed) then raise Subscript
     else Array.update (#slots ed, idx, SlotRemoved))

  fun removeMatching (ed : editor) (pred : Lha.entry -> bool) : int =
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

  fun rename (ed : editor) {from : string, to : string} : unit =
    let val () = ensureOpen ed
    in
      case findLastSlotByName (ed, from) of
        NONE => fail (Lha.IoError, SOME from, "entry not found for rename: " ^ from)
      | SOME i =>
          (case Array.sub (#slots ed, i) of
             SlotKeep => Array.update (#slots ed, i, SlotEdit {newName = SOME to, patch = emptyMetadataPatch})
           | SlotEdit {patch, ...} => Array.update (#slots ed, i, SlotEdit {newName = SOME to, patch = patch})
           | SlotReplace {hdr, src} =>
               let val h' = {
                 name = to, kind = #kind hdr, method = #method hdr, level = #level hdr,
                 mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, dosTime = #dosTime hdr,
                 unixMode = #unixMode hdr, dosAttrs = #dosAttrs hdr, uid = #uid hdr, gid = #gid hdr,
                 userName = #userName hdr, groupName = #groupName hdr, comment = #comment hdr,
                 extraHeaders = #extraHeaders hdr
               } in Array.update (#slots ed, i, SlotReplace {hdr = h', src = src}) end
           | SlotRemoved => fail (Lha.IoError, SOME from, "entry removed: " ^ from))
    end

  fun stripName (s : string) : string =
    let
      val norm = ArchivePath.normalizeSeparators s
      val pos = ArchivePath.filespecPosition norm
    in if pos = 0 then norm else String.substring (norm, pos, String.size norm - pos) end

  fun stripPaths (ed : editor) : int =
    let
      val () = ensureOpen ed
      val n = Vector.length (#orig ed)
      val cnt = ref 0
      fun lp i =
        if i >= n then ()
        else
          (case slotCurrentName (ed, i) of
             NONE => ()
           | SOME cur =>
               let val stripped = stripName cur
               in
                 if stripped <> cur andalso stripped <> "" then
                   (cnt := !cnt + 1;
                    case Array.sub (#slots ed, i) of
                      SlotKeep => Array.update (#slots ed, i, SlotEdit {newName = SOME stripped, patch = emptyMetadataPatch})
                    | SlotEdit {patch, ...} => Array.update (#slots ed, i, SlotEdit {newName = SOME stripped, patch = patch})
                    | SlotReplace {hdr, src} =>
                        let val h' = {
                          name = stripped, kind = #kind hdr, method = #method hdr, level = #level hdr,
                          mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, dosTime = #dosTime hdr,
                          unixMode = #unixMode hdr, dosAttrs = #dosAttrs hdr, uid = #uid hdr, gid = #gid hdr,
                          userName = #userName hdr, groupName = #groupName hdr, comment = #comment hdr,
                          extraHeaders = #extraHeaders hdr
                        } in Array.update (#slots ed, i, SlotReplace {hdr = h', src = src}) end
                    | SlotRemoved => ())
                 else ()
               end;
           lp (i + 1))
      val () = lp 0
    in !cnt end

  fun setMetadata (ed : editor) (name : string, patch : metadata_patch) : unit =
    let val () = ensureOpen ed
    in
      case findLastSlotByName (ed, name) of
        NONE => fail (Lha.IoError, SOME name, "entry not found for setMetadata: " ^ name)
      | SOME i =>
          (case Array.sub (#slots ed, i) of
             SlotKeep => Array.update (#slots ed, i, SlotEdit {newName = NONE, patch = patch})
           | SlotEdit {newName, patch = p0} =>
               Array.update (#slots ed, i, SlotEdit {newName = newName, patch = mergePatch (p0, patch)})
           | SlotReplace {hdr, src} =>
               let val h' = {
                 name = #name hdr, kind = #kind hdr,
                 method = case #method patch of SOME _ => #method patch | NONE => #method hdr,
                 level = case #level patch of SOME _ => #level patch | NONE => #level hdr,
                 mtime = case #mtime patch of SOME _ => #mtime patch | NONE => #mtime hdr,
                 atime = case #atime patch of SOME _ => #atime patch | NONE => #atime hdr,
                 ctime = case #ctime patch of SOME _ => #ctime patch | NONE => #ctime hdr,
                 dosTime = #dosTime hdr,
                 unixMode = case #unixMode patch of SOME _ => #unixMode patch | NONE => #unixMode hdr,
                 dosAttrs = #dosAttrs hdr, uid = #uid hdr, gid = #gid hdr,
                 userName = #userName hdr, groupName = #groupName hdr,
                 comment = Option.getOpt (#comment patch, #comment hdr),
                 extraHeaders = Option.getOpt (#extraHeaders patch, #extraHeaders hdr)
               } in Array.update (#slots ed, i, SlotReplace {hdr = h', src = src}) end
           | SlotRemoved => fail (Lha.IoError, SOME name, "entry removed: " ^ name))
    end

  fun convertHeaderLevel (ed : editor) (lvl : LhaFormat.header_level) : unit =
    (ensureOpen ed; #convertLevel ed := SOME lvl)

  fun setPrefix (ed : editor) (p : Word8Vector.vector) : unit =
    (ensureOpen ed; #prefixOverride ed := SOME p)

  fun needsRecompress (e : Lha.entry, patch : metadata_patch) : bool =
    case #method patch of
      NONE => false
    | SOME m => m <> #method e andalso #kind e = LhaFormat.File

  fun plan (ed : editor) : edit_plan =
    let
      val n = Vector.length (#orig ed)
      val actsRev = ref ([] : edit_action list)
      val rawCnt = ref 0
      val wrCnt = ref 0
      val rmCnt = ref 0
      val gLvl = !(#convertLevel ed)
      fun lp i =
        if i >= n then ()
        else
          let val e = Vector.sub (#orig ed, i)
          in
            (case Array.sub (#slots ed, i) of
               SlotRemoved => (actsRev := Remove (#name e) :: !actsRev; rmCnt := !rmCnt + 1)
             | SlotKeep =>
                 (rawCnt := !rawCnt + 1;
                  case gLvl of
                    SOME lvl =>
                      if lvl <> #level e then actsRev := ConvertLevelRaw {name = #name e, toLevel = lvl} :: !actsRev
                      else actsRev := KeepRaw (#name e) :: !actsRev
                  | NONE => actsRev := KeepRaw (#name e) :: !actsRev)
             | SlotEdit {newName, patch} =>
                 let val nm = Option.getOpt (newName, #name e)
                 in
                   if needsRecompress (e, patch) then
                     (wrCnt := !wrCnt + 1; actsRev := Recompress nm :: !actsRev)
                   else
                     (rawCnt := !rawCnt + 1;
                      case newName of
                        SOME to => actsRev := RenameRaw {from = #name e, to = to} :: !actsRev
                      | NONE =>
                          (case (case #level patch of SOME l => SOME l | NONE => gLvl) of
                             SOME lvl =>
                               if lvl <> #level e andalso not (Option.isSome (#mtime patch) orelse Option.isSome (#atime patch) orelse Option.isSome (#ctime patch) orelse Option.isSome (#unixMode patch) orelse Option.isSome (#comment patch) orelse Option.isSome (#extraHeaders patch))
                               then actsRev := ConvertLevelRaw {name = nm, toLevel = lvl} :: !actsRev
                               else actsRev := UpdateMetaRaw nm :: !actsRev
                           | NONE => actsRev := UpdateMetaRaw nm :: !actsRev))
                 end
             | SlotReplace {hdr, ...} =>
                 (wrCnt := !wrCnt + 1; actsRev := Replace (#name hdr) :: !actsRev));
            lp (i + 1)
          end
      val () = lp 0
      val () = List.app (fn (h : Lha.entry_header, _) => (wrCnt := !wrCnt + 1; actsRev := Add (#name h) :: !actsRev))
                        (List.rev (!(#additionsRev ed)))
    in
      {actions = List.rev (!actsRev), rawCopied = !rawCnt, written = !wrCnt,
       removed = !rmCnt, prefixChanged = Option.isSome (!(#prefixOverride ed))}
    end

  fun writePayloadSource (w : LhaStream.writer, hdr : Lha.entry_header, src : payload_src) : unit =
    case src of
      PayBytes v => LhaStream.addEntry w (hdr, v)
    | PayFile diskPath =>
        let
          val ew = LhaStream.beginEntry w hdr
          val _ =
            ArchiveFs.streamDiskFile {
              path = diskPath,
              chunkSize = 32768,
              onChunk = fn sl => LhaStream.writeChunk (ew, sl)
            }
            handle ex => fail (Lha.IoError, SOME (#name hdr), exnMessage ex)
        in
          LhaStream.endEntry ew
        end

  fun commitToSink (opts : Lha.write_options, ed : editor, sink : ByteSink.sink) : unit =
    let
      val () = ensureOpen ed
      val pref =
        case !(#prefixOverride ed) of
          SOME p => p
        | NONE =>
            if Word8Vector.length (#prefix opts) > 0 then #prefix opts
            else Lha.prefixBytes (#arch ed)
      val wOpts : Lha.write_options = {
        headerLevel = #headerLevel opts,
        defaultMethod = #defaultMethod opts,
        fallbackToStore = #fallbackToStore opts,
        hostOs = #hostOs opts,
        encoding = #encoding opts,
        emitCodepage = #emitCodepage opts,
        emitWindowsTimestamps = #emitWindowsTimestamps opts,
        emit64BitSizes = #emit64BitSizes opts,
        prefix = pref,
        reproducible = #reproducible opts,
        fixedTime = #fixedTime opts,
        sortEntries = #sortEntries opts,
        maxStreamBufferBytes = #maxStreamBufferBytes opts
      }
      val w = LhaStream.newWriter wOpts sink
      val gLvl = !(#convertLevel ed)
      val n = Vector.length (#orig ed)
      fun emitOrig i =
        if i >= n then ()
        else
          let val e = Vector.sub (#orig ed, i)
          in
            (case Array.sub (#slots ed, i) of
               SlotRemoved => ()
             | SlotKeep =>
                 (case gLvl of
                    NONE => LhaStream.copyRawEntry w (#arch ed, e)
                  | SOME lvl =>
                      LhaStream.copyRawEntryWith w (#arch ed, e, {
                        name = NONE, level = SOME lvl, comment = NONE,
                        mtime = NONE, unixMode = NONE, extraHeaders = NONE
                      }))
             | SlotEdit {newName, patch} =>
                 if needsRecompress (e, patch) then
                   let
                     val data = Lha.readEntry (#arch ed, e)
                     val h0 = entryToHeader e
                     val h1 : Lha.entry_header = {
                       name = Option.getOpt (newName, #name h0),
                       kind = #kind h0,
                       method = #method patch,
                       level = case #level patch of SOME l => SOME l | NONE => (case gLvl of SOME l => SOME l | NONE => #level h0),
                       mtime = case #mtime patch of SOME t => SOME t | NONE => #mtime h0,
                       atime = case #atime patch of SOME t => SOME t | NONE => #atime h0,
                       ctime = case #ctime patch of SOME t => SOME t | NONE => #ctime h0,
                       dosTime = #dosTime h0,
                       unixMode = case #unixMode patch of SOME m => SOME m | NONE => #unixMode h0,
                       dosAttrs = #dosAttrs h0, uid = #uid h0, gid = #gid h0,
                       userName = #userName h0, groupName = #groupName h0,
                       comment = Option.getOpt (#comment patch, #comment h0),
                       extraHeaders = Option.getOpt (#extraHeaders patch, #extraHeaders h0)
                     }
                   in LhaStream.addEntry w (h1, data) end
                 else
                   let
                     val hasAcTime = Option.isSome (#atime patch) orelse Option.isSome (#ctime patch)
                     val extraOpt =
                       if hasAcTime then
                         let
                           val baseExts = Option.getOpt (#extraHeaders patch, #extendedHeaders (#header e))
                           val filtered = List.filter (fn LhaFormat.ExtWindowsTimestamps _ => false | _ => true) baseExts
                           val effM = Option.getOpt (#mtime patch, Lha.effectiveUtcTime e)
                           val effA = case #atime patch of SOME t => t | NONE => Option.getOpt (#atimeUtc e, effM)
                           val effC = case #ctime patch of SOME t => t | NONE => Option.getOpt (#ctimeUtc e, effM)
                         in SOME (LhaFormat.ExtWindowsTimestamps {ctime = effC, mtime = effM, atime = effA} :: filtered) end
                       else #extraHeaders patch
                   in
                     LhaStream.copyRawEntryWith w (#arch ed, e, {
                       name = newName,
                       level = case #level patch of SOME l => SOME l | NONE => gLvl,
                       comment = #comment patch,
                       mtime = #mtime patch,
                       unixMode = #unixMode patch,
                       extraHeaders = extraOpt
                     })
                   end
             | SlotReplace {hdr, src} =>
                 let
                   val h' = case gLvl of
                     NONE => hdr
                   | SOME l => {
                       name = #name hdr, kind = #kind hdr, method = #method hdr, level = SOME l,
                       mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, dosTime = #dosTime hdr,
                       unixMode = #unixMode hdr, dosAttrs = #dosAttrs hdr, uid = #uid hdr, gid = #gid hdr,
                       userName = #userName hdr, groupName = #groupName hdr, comment = #comment hdr,
                       extraHeaders = #extraHeaders hdr
                     }
                 in writePayloadSource (w, h', src) end);
            emitOrig (i + 1)
          end
      val () = emitOrig 0
      val () = List.app (fn (hdr, src) =>
        let
          val h' = case gLvl of
            NONE => hdr
          | SOME l => {
              name = #name hdr, kind = #kind hdr, method = #method hdr, level = SOME l,
              mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, dosTime = #dosTime hdr,
              unixMode = #unixMode hdr, dosAttrs = #dosAttrs hdr, uid = #uid hdr, gid = #gid hdr,
              userName = #userName hdr, groupName = #groupName hdr, comment = #comment hdr,
              extraHeaders = #extraHeaders hdr
            }
        in writePayloadSource (w, h', src) end) (List.rev (!(#additionsRev ed)))
      val () = LhaStream.finishWriter w
    in () end

  fun commitToBytes (opts : Lha.write_options) (ed : editor) : Word8Vector.vector =
    let val (sink, done) = ByteSink.toBytes ()
        val () = commitToSink (opts, ed, sink)
    in done () end

  fun commitToFile (opts : Lha.write_options) (ed : editor) (outPath : string) : unit =
    let val sink = ByteSink.toFile outPath handle ex => fail (Lha.IoError, NONE, exnMessage ex)
    in
      commitToSink (opts, ed, sink)
      handle ex => (ByteSink.close sink handle _ => (); raise ex)
    end

  fun commitAtomic (opts : Lha.write_options) (ed : editor) (targetPath : string) : unit =
    (FileIo.withAtomicFile targetPath (fn sink => commitToSink (opts, ed, sink)))
    handle ex as Lha.LhaError _ => raise ex
         | ex => fail (Lha.IoError, NONE, exnMessage ex)

  (* Fast O(delta) in-place append directly over the trailing 0x00 EOA byte *)
  fun appendToFile (opts : Lha.write_options) (path : string) (additions : Lha.entry_spec list) : unit =
    if not (OS.FileSys.access (path, [])) then
      Lha.createFile opts path additions
    else if null additions then ()
    else
      let
        val canFast =
          not (#sortEntries opts) andalso not (#reproducible opts)
          andalso Word8Vector.length (#prefix opts) = 0
        val fastEoaOpt =
          if not canFast then NONE
          else
            let
              val eoaPos =
                Lha.withArchive path (fn arch =>
                  case List.rev (Lha.entries arch) of
                    [] => Lha.prefixLength arch
                  | last :: _ => IntInf.+ (#dataOffset last, #compressedSize last))
              val src = ByteSource.fromFile path handle ex => fail (Lha.IoError, NONE, exnMessage ex)
              val cleanEoa =
                (let
                   val fSize = ByteSource.size src
                   val ok =
                     fSize = IntInf.+ (eoaPos, IntInf.fromInt 1) andalso
                     Word8Vector.sub (ByteSource.readExact (src, eoaPos, 1), 0) = 0w0
                   val () = ByteSource.close src
                 in ok end)
                handle ex => (ByteSource.close src handle _ => (); raise ex)
            in
              if cleanEoa then SOME eoaPos else NONE
            end
      in
        case fastEoaOpt of
          NONE =>
            let
              val ed = openFile path
              val () = List.app (fn sp : Lha.entry_spec => addBytes ed (#header sp, #data sp)) additions
              val () = commitAtomic opts ed path handle ex => (close ed; raise ex)
            in close ed end
        | SOME eoaPos =>
          let
            val noPrefOpts : Lha.write_options = {
              headerLevel = #headerLevel opts, defaultMethod = #defaultMethod opts,
              fallbackToStore = #fallbackToStore opts, hostOs = #hostOs opts,
              encoding = #encoding opts, emitCodepage = #emitCodepage opts,
              emitWindowsTimestamps = #emitWindowsTimestamps opts,
              emit64BitSizes = #emit64BitSizes opts,
              prefix = Word8Vector.fromList [],
              reproducible = #reproducible opts, fixedTime = #fixedTime opts,
              sortEntries = #sortEntries opts,
              maxStreamBufferBytes = #maxStreamBufferBytes opts
            }
            val delta = Lha.createBytes noPrefOpts additions
          in
            FileIo.withPatchFile path (fn pf => FileIo.patchWriteAt (pf, eoaPos, Word8VectorSlice.full delta))
            handle ex as Lha.LhaError _ => raise ex
                 | ex => fail (Lha.IoError, NONE, exnMessage ex)
          end
      end
end
