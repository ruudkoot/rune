(* Surgical lossless TAR archive updater with raw entry streaming, atomic
   commit, and O(delta) in-place append on uncompressed `.tar` files.

   Implements: TAR_EDITOR *)
structure TarEditor :> TAR_EDITOR =
struct
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | Replace of string
    | Add of string
    | Remove of string

  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int
  }

  type metadata_patch = {
    mode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    uname : string option,
    gname : string option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    xattrs : (string * Word8Vector.vector) list option,
    paxRecords : (string * string) list option
  }

  val emptyMetadataPatch : metadata_patch = {
    mode = NONE,
    uid = NONE,
    gid = NONE,
    uname = NONE,
    gname = NONE,
    mtime = NONE,
    atime = NONE,
    ctime = NONE,
    xattrs = NONE,
    paxRecords = NONE
  }

  datatype payload_source =
      FromBytes of Word8Vector.vector
    | FromFile of string

  datatype orig_state =
      OrigKeep of {origName : string, curHeader : Tar.entry_header, renamed : bool, metaChanged : bool}
    | OrigReplace of {curHeader : Tar.entry_header, payload : payload_source}
    | OrigRemove of string

  type added_item = {
    header : Tar.entry_header,
    payload : payload_source
  }

  type editor = {
    archive : Tar.archive,
    owned : bool,
    closed : bool ref,
    origStates : orig_state array,
    additions : added_item list ref
  }

  fun raiseErr (kind, entry, msg) =
    raise Tar.TarError {kind = kind, entry = entry, offset = NONE, message = msg}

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

  fun makeEditor (arch : Tar.archive, owned : bool) : editor =
    let
      val n = Tar.entryCount arch
      val states = Array.tabulate (n, fn i =>
        let val e = Tar.entryAt (arch, i)
        in OrigKeep {origName = #name e, curHeader = entryHeaderOf e, renamed = false, metaChanged = false} end)
    in
      {archive = arch,
       owned = owned,
       closed = ref false,
       origStates = states,
       additions = ref []}
    end

  fun openBytesWith opts data = makeEditor (Tar.openBytesWith opts data, true)
  fun openBytes data = openBytesWith Tar.defaultReadOptions data
  fun openFileWith opts path = makeEditor (Tar.openFileWith opts path, true)
  fun openFile path = openFileWith Tar.defaultReadOptions path
  fun openArchive arch = makeEditor (arch, false)

  fun close (ed : editor) : unit =
    if !(#closed ed) then ()
    else (#closed ed := true; if #owned ed then Tar.close (#archive ed) else ())

  fun curNameOfState (OrigKeep {curHeader, ...}) = SOME (#name curHeader)
    | curNameOfState (OrigReplace {curHeader, ...}) = SOME (#name curHeader)
    | curNameOfState (OrigRemove _) = NONE

  fun curHeaderOfState (OrigKeep {curHeader, ...}) = SOME curHeader
    | curHeaderOfState (OrigReplace {curHeader, ...}) = SOME curHeader
    | curHeaderOfState (OrigRemove _) = NONE

  fun findOrigIndicesByName (ed : editor, name : string) : int list =
    let
      val n = Array.length (#origStates ed)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case curNameOfState (Array.sub (#origStates ed, i)) of
            SOME nm => if nm = name then go (i + 1, i :: acc) else go (i + 1, acc)
          | NONE => go (i + 1, acc)
    in
      go (0, [])
    end

  fun addBytes (ed : editor) (hdr, data) =
    #additions ed := {header = hdr, payload = FromBytes data} :: !(#additions ed)

  fun addFile (ed : editor) (hdr, path) =
    #additions ed := {header = hdr, payload = FromFile path} :: !(#additions ed)

  fun addDirectory (ed : editor) (name : string) =
    let
      val clean = if String.isSuffix "/" name then name else name ^ "/"
      val h0 = Tar.makeEntryHeader clean
      val hdr : Tar.entry_header = {
        name = clean,
        entryType = TarFormat.TypeDirectory,
        linkName = "",
        mode = SOME 0wx01ED,
        uid = #uid h0,
        gid = #gid h0,
        uname = "",
        gname = "",
        mtime = #mtime h0,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [],
        paxRecords = []
      }
    in
      addBytes ed (hdr, Word8Vector.fromList [])
    end

  fun addSymlink (ed : editor) {name, target, mtime} =
    let
      val hdr : Tar.entry_header = {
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
      addBytes ed (hdr, Word8Vector.fromList [])
    end

  fun addHardlink (ed : editor) {name, target} =
    let
      val hdr : Tar.entry_header = {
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
      addBytes ed (hdr, Word8Vector.fromList [])
    end

  fun replaceWithSource (ed : editor, name : string, src : payload_source) : unit =
    case findOrigIndicesByName (ed, name) of
      [] => raiseErr (Tar.CorruptHeader, SOME name, "TAR entry not found for replace: " ^ name)
    | idxs =>
        List.app (fn idx =>
          case curHeaderOfState (Array.sub (#origStates ed, idx)) of
            SOME hdr => Array.update (#origStates ed, idx, OrigReplace {curHeader = hdr, payload = src})
          | NONE => ()) idxs

  fun replaceBytes ed (name, data) = replaceWithSource (ed, name, FromBytes data)
  fun replaceFile ed (name, path) = replaceWithSource (ed, name, FromFile path)

  fun shouldUpdateState (st : orig_state, oldEntry : Tar.entry, newHdr : Tar.entry_header, newData : Word8Vector.vector) : bool =
    let
      val newSz = IntInf.fromInt (Word8Vector.length newData)
      val (curMtime, curSz) =
        case st of
          OrigKeep {curHeader, ...} =>
            (Option.getOpt (#mtime curHeader, #mtime oldEntry), #size oldEntry)
        | OrigReplace {curHeader, payload} =>
            let
              val sz =
                case payload of
                  FromBytes v => IntInf.fromInt (Word8Vector.length v)
                | FromFile p => (#size (ArchiveFs.statMeta p) handle _ => IntInf.fromInt ~1)
            in
              (Option.getOpt (#mtime curHeader, #mtime oldEntry), sz)
            end
        | OrigRemove _ => (DateTime.unixEpochInstant, IntInf.fromInt ~1)
      val newer =
        case #mtime newHdr of
          SOME t =>
            let
              val (sNew, nNew) = DateTime.instantToEpochSeconds t
              val (sOld, nOld) = DateTime.instantToEpochSeconds curMtime
            in
              IntInf.> (sNew, sOld) orelse (sNew = sOld andalso nNew > nOld)
            end
        | NONE => false
    in
      newer orelse newSz <> curSz
    end

  fun updateBytes (ed : editor) (hdr : Tar.entry_header, data : Word8Vector.vector) : bool =
    case findOrigIndicesByName (ed, #name hdr) of
      [] => (addBytes ed (hdr, data); true)
    | idxs =>
        let
          val lastIdx = List.last idxs
          val st = Array.sub (#origStates ed, lastIdx)
          val oldE = Tar.entryAt (#archive ed, lastIdx)
        in
          if shouldUpdateState (st, oldE, hdr, data) then
            (Array.update (#origStates ed, lastIdx, OrigReplace {curHeader = hdr, payload = FromBytes data});
             true)
          else false
        end

  fun freshenBytes (ed : editor) (hdr : Tar.entry_header, data : Word8Vector.vector) : bool =
    case findOrigIndicesByName (ed, #name hdr) of
      [] => false
    | idxs =>
        let
          val lastIdx = List.last idxs
          val st = Array.sub (#origStates ed, lastIdx)
          val oldE = Tar.entryAt (#archive ed, lastIdx)
        in
          if shouldUpdateState (st, oldE, hdr, data) then
            (Array.update (#origStates ed, lastIdx, OrigReplace {curHeader = hdr, payload = FromBytes data});
             true)
          else false
        end

  fun remove (ed : editor) (name : string) : bool =
    let
      val idxs = findOrigIndicesByName (ed, name)
      val () = List.app (fn idx => Array.update (#origStates ed, idx, OrigRemove name)) idxs
      val beforeAdds = List.length (!(#additions ed))
      val () = #additions ed := List.filter (fn it => #name (#header it) <> name) (!(#additions ed))
      val afterAdds = List.length (!(#additions ed))
    in
      not (null idxs) orelse beforeAdds <> afterAdds
    end

  fun removeByIndex (ed : editor) (idx : int) : unit =
    if idx < 0 orelse idx >= Array.length (#origStates ed) then
      raiseErr (Tar.CorruptHeader, NONE, "removeByIndex out of range")
    else
      let val nm = #name (Tar.entryAt (#archive ed, idx))
      in Array.update (#origStates ed, idx, OrigRemove nm) end

  fun removeMatching (ed : editor) (pred : Tar.entry -> bool) : int =
    let
      val n = Array.length (#origStates ed)
      fun go (i, count) =
        if i >= n then count
        else
          case Array.sub (#origStates ed, i) of
            OrigRemove _ => go (i + 1, count)
          | _ =>
              let val e = Tar.entryAt (#archive ed, i)
              in
                if pred e then (Array.update (#origStates ed, i, OrigRemove (#name e)); go (i + 1, count + 1))
                else go (i + 1, count)
              end
    in
      go (0, 0)
    end

  fun setHeaderName (h : Tar.entry_header, newName : string) : Tar.entry_header =
    {name = newName,
     entryType = #entryType h,
     linkName = #linkName h,
     mode = #mode h,
     uid = #uid h,
     gid = #gid h,
     uname = #uname h,
     gname = #gname h,
     mtime = #mtime h,
     atime = #atime h,
     ctime = #ctime h,
     devMajor = #devMajor h,
     devMinor = #devMinor h,
     xattrs = #xattrs h,
     paxRecords = #paxRecords h}

  fun rename (ed : editor) {from : string, to : string} : unit =
    case findOrigIndicesByName (ed, from) of
      [] => raiseErr (Tar.CorruptHeader, SOME from, "TAR entry not found for rename: " ^ from)
    | idxs =>
        List.app (fn idx =>
          case Array.sub (#origStates ed, idx) of
            OrigKeep {origName, curHeader, metaChanged, ...} =>
              Array.update (#origStates ed, idx, OrigKeep {
                origName = origName,
                curHeader = setHeaderName (curHeader, to),
                renamed = true,
                metaChanged = metaChanged
              })
          | OrigReplace {curHeader, payload} =>
              Array.update (#origStates ed, idx, OrigReplace {
                curHeader = setHeaderName (curHeader, to),
                payload = payload
              })
          | OrigRemove _ => ()) idxs

  fun stripName (s : string) : string =
    let
      val norm = ArchivePath.normalizeSeparators s
      val isDir = String.isSuffix "/" norm
      val trimmed = if isDir andalso String.size norm > 1 then String.substring (norm, 0, String.size norm - 1) else norm
      val pos = ArchivePath.filespecPosition trimmed
      val base = String.extract (trimmed, pos, NONE)
    in
      if isDir then base ^ "/" else base
    end

  fun stripPaths (ed : editor) : int =
    let
      val n = Array.length (#origStates ed)
      fun go (i, changed) =
        if i >= n then changed
        else
          case Array.sub (#origStates ed, i) of
            OrigKeep {origName, curHeader, metaChanged, renamed} =>
              let val next = stripName (#name curHeader)
              in
                if next <> #name curHeader then
                  (Array.update (#origStates ed, i, OrigKeep {
                     origName = origName,
                     curHeader = setHeaderName (curHeader, next),
                     renamed = true,
                     metaChanged = metaChanged
                   });
                   go (i + 1, changed + 1))
                else go (i + 1, changed)
              end
          | OrigReplace {curHeader, payload} =>
              let val next = stripName (#name curHeader)
              in
                if next <> #name curHeader then
                  (Array.update (#origStates ed, i, OrigReplace {curHeader = setHeaderName (curHeader, next), payload = payload});
                   go (i + 1, changed + 1))
                else go (i + 1, changed)
              end
          | OrigRemove _ => go (i + 1, changed)
    in
      go (0, 0)
    end

  fun applyPatch (h : Tar.entry_header, p : metadata_patch) : Tar.entry_header =
    {name = #name h,
     entryType = #entryType h,
     linkName = #linkName h,
     mode = case #mode p of SOME m => SOME m | NONE => #mode h,
     uid = case #uid p of SOME u => SOME u | NONE => #uid h,
     gid = case #gid p of SOME g => SOME g | NONE => #gid h,
     uname = case #uname p of SOME u => u | NONE => #uname h,
     gname = case #gname p of SOME g => g | NONE => #gname h,
     mtime = case #mtime p of SOME t => SOME t | NONE => #mtime h,
     atime = case #atime p of SOME t => SOME t | NONE => #atime h,
     ctime = case #ctime p of SOME t => SOME t | NONE => #ctime h,
     devMajor = #devMajor h,
     devMinor = #devMinor h,
     xattrs = case #xattrs p of SOME x => x | NONE => #xattrs h,
     paxRecords = case #paxRecords p of SOME r => r | NONE => #paxRecords h}

  fun setMetadata (ed : editor) (name : string, patch : metadata_patch) : unit =
    case findOrigIndicesByName (ed, name) of
      [] => raiseErr (Tar.CorruptHeader, SOME name, "TAR entry not found for setMetadata: " ^ name)
    | idxs =>
        List.app (fn idx =>
          case Array.sub (#origStates ed, idx) of
            OrigKeep {origName, curHeader, renamed, ...} =>
              Array.update (#origStates ed, idx, OrigKeep {
                origName = origName,
                curHeader = applyPatch (curHeader, patch),
                renamed = renamed,
                metaChanged = true
              })
          | OrigReplace {curHeader, payload} =>
              Array.update (#origStates ed, idx, OrigReplace {
                curHeader = applyPatch (curHeader, patch),
                payload = payload
              })
          | OrigRemove _ => ()) idxs

  fun plan (ed : editor) : edit_plan =
    let
      val actions = ref ([] : edit_action list)
      val rawCopied = ref 0
      val written = ref 0
      val removed = ref 0
      val () =
        Array.app (fn st =>
          case st of
            OrigKeep {origName, curHeader, renamed, metaChanged} =>
              (rawCopied := !rawCopied + 1;
               if renamed then actions := RenameRaw {from = origName, to = #name curHeader} :: !actions
               else if metaChanged then actions := UpdateMetaRaw (#name curHeader) :: !actions
               else actions := KeepRaw (#name curHeader) :: !actions)
          | OrigReplace {curHeader, ...} =>
              (written := !written + 1;
               actions := Replace (#name curHeader) :: !actions)
          | OrigRemove nm =>
              (removed := !removed + 1;
               actions := Remove nm :: !actions)) (#origStates ed)
      val () =
        List.app (fn it =>
          (written := !written + 1;
           actions := Add (#name (#header it)) :: !actions)) (List.rev (!(#additions ed)))
    in
      {actions = List.rev (!actions),
       rawCopied = !rawCopied,
       written = !written,
       removed = !removed}
    end

  fun writePayload (w : TarStream.writer, hdr : Tar.entry_header, src : payload_source) : unit =
    case src of
      FromBytes v => TarStream.addEntry w (hdr, v)
    | FromFile path =>
        let
          val sz = #size (ArchiveFs.statMeta path)
          val ew = TarStream.beginEntry w (hdr, sz)
          val _ =
            ArchiveFs.streamDiskFile {
              path = path, chunkSize = 65536,
              onChunk = fn sl => TarStream.writeChunk (ew, sl)
            }
        in
          TarStream.endEntry ew
        end

  fun commitToSink (opts : Tar.write_options) (ed : editor) (sink : ByteSink.sink) : unit =
    let
      val w = TarStream.newWriter opts sink
      val n = Array.length (#origStates ed)
      fun emitOrig i =
        if i >= n then ()
        else
          (case Array.sub (#origStates ed, i) of
             OrigRemove _ => ()
           | OrigKeep {curHeader, ...} =>
               TarStream.copyRawEntry w (#archive ed, Tar.entryAt (#archive ed, i), SOME curHeader)
           | OrigReplace {curHeader, payload} =>
               writePayload (w, curHeader, payload);
           emitOrig (i + 1))
      val () = emitOrig 0
      val () =
        List.app (fn {header, payload} => writePayload (w, header, payload)) (List.rev (!(#additions ed)))
    in
      TarStream.finishWriter w
    end

  fun commitToBytes opts ed =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = commitToSink opts ed sink
    in
      finish ()
    end

  fun commitToFile opts ed outPath =
    let
      val sink =
        ByteSink.toFile outPath
        handle ex as Tar.TarError _ => raise ex
             | ex => raiseErr (Tar.IoError, NONE, exnMessage ex)
      val () =
        commitToSink opts ed sink
        handle ex => (ByteSink.close sink handle _ => ();
                      case ex of Tar.TarError _ => raise ex | _ => raiseErr (Tar.IoError, NONE, exnMessage ex))
    in
      ()
    end

  fun commitAtomic opts ed targetPath =
    FileIo.withAtomicFile targetPath (fn sink => commitToSink opts ed sink)
    handle ex as Tar.TarError _ => raise ex
         | ex => raiseErr (Tar.IoError, NONE, exnMessage ex)

  fun allZerosFrom (path : string, startOff : IntInf.int, totalSz : IntInf.int) : bool =
    let
      val src = ByteSource.fromFile path
      fun check pos =
        if IntInf.>= (pos, totalSz) then true
        else
          let
            val rem = IntInf.- (totalSz, pos)
            val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
            val ch = ByteSource.readExact (src, pos, take)
            fun ok i =
              if i >= take then true
              else if Word8Vector.sub (ch, i) <> 0w0 then false
              else ok (i + 1)
          in
            if ok 0 then check (IntInf.+ (pos, IntInf.fromInt take)) else false
          end
      val res = check startOff handle _ => false
      val () = ByteSource.close src handle _ => ()
    in
      res
    end

  fun appendToFile (opts : Tar.write_options) (path : string) (additions : Tar.entry_spec list) : unit =
    if null additions then ()
    else
      let
        val (canInPlace, eoaOff) =
          Tar.withArchive path (fn arch =>
            case (Tar.compression arch, #compression opts) of
              (TarCodec.Uncompressed, TarCodec.Uncompressed) =>
                if Tar.hasGlobalPax arch then (false, IntInf.fromInt 0)
                else
                  let
                    val eoa = Tar.eoaOffset arch
                    val tot = Tar.uncompressedSize arch
                    val aligned = IntInf.mod (eoa, IntInf.fromInt 512) = IntInf.fromInt 0
                  in
                    if aligned andalso allZerosFrom (path, eoa, tot) then (true, eoa)
                    else (false, IntInf.fromInt 0)
                  end
            | _ => (false, IntInf.fromInt 0))
      in
        if canInPlace then
          let
            val deltaBytes = Tar.createBytes opts additions
            val newEnd = IntInf.+ (eoaOff, IntInf.fromInt (Word8Vector.length deltaBytes))
            val () =
              FileIo.withPatchFile path (fn pf =>
                (FileIo.patchWriteAt (pf, eoaOff, Word8VectorSlice.full deltaBytes);
                 FileIo.patchTruncate (pf, newEnd)))
              handle ex => raiseErr (Tar.IoError, NONE, exnMessage ex)
          in
            ()
          end
        else
          let
            val ed = openFile path
            val () =
              (List.app (fn {header, data} => addBytes ed (header, data)) additions;
               commitAtomic opts ed path;
               close ed)
              handle ex => (close ed; raise ex)
          in
            ()
          end
      end
end
