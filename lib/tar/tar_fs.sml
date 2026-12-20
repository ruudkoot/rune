(* PEP 706 / CVE-2007-4559 hardened TAR filesystem extraction and deterministic
   sorted directory packing with optional `(dev, ino)` hardlink detection.

   Implements: TAR_FS *)
structure TarFs :> TAR_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  datatype hardlink_extract_policy = datatype ArchiveFs.hardlink_extract_policy
  datatype special_file_policy = datatype ArchiveFs.special_file_policy
  type extract_report = ArchiveFs.extract_report

  type extract_options = {
    readOptions : Tar.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialFiles : special_file_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (TarFormat.header -> bool) option
  }

  val defaultExtractOptions : extract_options = {
    readOptions = Tar.defaultReadOptions,
    overwrite = FailIfExists,
    symlinks = SymlinkReject,
    hardlinks = HardlinkReject,
    specialFiles = SpecialReject,
    restoreTimestamps = true,
    restorePermissions = true,
    stripSpecialModeBits = true,
    filter = NONE
  }

  type pack_options = {
    writeOptions : Tar.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    detectHardlinks : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options = {
    writeOptions = Tar.defaultWriteOptions,
    symlinks = PackFollow,
    includeEmptyDirs = true,
    detectHardlinks = true,
    filter = NONE
  }

  fun raiseErr (kind, entry, msg) =
    raise Tar.TarError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun mapFsError (nm : string) (fe : ArchiveFs.fs_error) =
    case fe of
      ArchiveFs.EscapedRoot p =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm, "path escapes extraction root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm, "refusing to traverse symlink component: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        raiseErr (Tar.IoError, SOME nm, "directory creation blocked by non-directory: " ^ p)

  fun mapExistingError (nm : string) (ee : ArchiveFs.existing_error) =
    case ee of
      ArchiveFs.TargetExists p =>
        raiseErr (Tar.IoError, SOME nm, "extraction target already exists: " ^ p)
    | ArchiveFs.ExistingSymlink p =>
        raiseErr (Tar.IoError, SOME nm, "extraction target already exists: " ^ p)
    | ArchiveFs.CannotOverwriteDirectory p =>
        raiseErr (Tar.IoError, SOME nm, "cannot overwrite directory with file/link: " ^ p)

  fun mapSymlinkError (nm : string) (se : ArchiveFs.symlink_error) =
    case se of
      ArchiveFs.UnsafeLinkTarget target =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                  "symlink target escapes extraction root: " ^ target)
    | ArchiveFs.SymlinkFsError fe => mapFsError nm fe
    | ArchiveFs.SymlinkExistingError ee => mapExistingError nm ee

  fun mapHardlinkError (nm : string) (he : ArchiveFs.hardlink_error) =
    case he of
      ArchiveFs.UnsafeTargetPath (iss, t) =>
        raiseErr (Tar.UnsafePath iss, SOME nm, "unsafe hardlink target: " ^ t)
    | ArchiveFs.MissingTarget t =>
        raiseErr (Tar.IoError, SOME nm, "hardlink target does not exist: " ^ t)
    | ArchiveFs.SymlinkTarget t =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm, "refusing hardlink to symlink: " ^ t)
    | ArchiveFs.DirectoryTarget t =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm, "refusing hardlink to directory: " ^ t)
    | ArchiveFs.EscapedTarget t =>
        raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm, "hardlink target escapes extraction root: " ^ t)
    | ArchiveFs.HardlinkFsError fe => mapFsError nm fe
    | ArchiveFs.HardlinkExistingError ee => mapExistingError nm ee

  fun extractOne (opts : extract_options, rootReal : string, hdr : TarFormat.header,
                  writeTo : ByteSink.sink -> IntInf.int,
                  filesExt : int ref, dirsCr : int ref, symsCr : int ref,
                  hlinksCr : int ref, skipped : int ref, written : IntInf.int ref) : unit =
    let
      val nm = #name hdr
      val allowed =
        case #filter opts of
          NONE => true
        | SOME f => f hdr
    in
      if not allowed then
        skipped := !skipped + 1
      else if #entryType hdr = TarFormat.TypeDirectory andalso TarFormat.isRootDotPath nm then
        (* Benign canonical "." or "./" root directory entry produced by `tar -cf a.tar .` *)
        ()
      else
        let
          val cleanPath =
            case ArchivePath.validateSafePath nm of
              ArchivePath.SafePath p => p
            | ArchivePath.UnsafePath iss =>
                raiseErr (Tar.UnsafePath iss, SOME nm, "unsafe TAR member path: " ^ nm)
          val segs = ArchivePath.splitSegments cleanPath
        in
          case #entryType hdr of
            TarFormat.TypeDirectory =>
              let
                val (dirPath, made) =
                  ArchiveFs.mkdirsSafe {rootReal = rootReal, relSegments = segs, onError = mapFsError nm}
                val () = dirsCr := !dirsCr + made
                val () =
                  if #restorePermissions opts then
                    ArchiveFs.applyUnixMode {path = dirPath, mode = #mode hdr, stripSpecial = #stripSpecialModeBits opts}
                  else ()
                val () =
                  if #restoreTimestamps opts then
                    ArchiveFs.applyMtime {path = dirPath, instant = #mtime hdr}
                  else ()
              in
                ()
              end
          | TarFormat.TypeSymlink =>
              (case #symlinks opts of
                 SymlinkReject =>
                   raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                             "symlink extraction rejected by policy: " ^ nm)
               | SymlinkIgnore => skipped := !skipped + 1
               | SymlinkExtractSafe =>
                   let
                     val {dirsCreated = made, created} =
                       ArchiveFs.createSymlinkSafe {
                         rootReal = rootReal,
                         entrySegments = segs,
                         targetRaw = #linkName hdr,
                         overwrite = #overwrite opts,
                         onError = mapSymlinkError nm
                       }
                     val () = dirsCr := !dirsCr + made
                   in
                     if created then symsCr := !symsCr + 1
                     else skipped := !skipped + 1
                   end)
          | TarFormat.TypeHardlink =>
              (case #hardlinks opts of
                 HardlinkReject =>
                   raiseErr (Tar.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                             "hardlink extraction rejected by policy: " ^ nm)
               | HardlinkIgnore => skipped := !skipped + 1
               | HardlinkExtractSafe =>
                   let
                     val {dirsCreated = made, created} =
                       ArchiveFs.createHardlinkSafe {
                         rootReal = rootReal,
                         entrySegments = segs,
                         targetRaw = #linkName hdr,
                         overwrite = #overwrite opts,
                         onError = mapHardlinkError nm
                       }
                     val () = dirsCr := !dirsCr + made
                   in
                     if created then hlinksCr := !hlinksCr + 1
                     else skipped := !skipped + 1
                   end)
          | TarFormat.TypeRegular =>
              let
                val {dirsCreated = made, extracted, bytesWritten = nWrote} =
                  ArchiveFs.extractFileSafe {
                    rootReal = rootReal,
                    entrySegments = segs,
                    overwrite = #overwrite opts,
                    mode = if #restorePermissions opts then SOME (#mode hdr) else NONE,
                    mtime = if #restoreTimestamps opts then SOME (#mtime hdr) else NONE,
                    stripSpecial = #stripSpecialModeBits opts,
                    writeTo = writeTo,
                    onFsError = mapFsError nm,
                    onExistingError = mapExistingError nm
                  }
                val () = dirsCr := !dirsCr + made
              in
                if extracted then (filesExt := !filesExt + 1; written := IntInf.+ (!written, nWrote))
                else skipped := !skipped + 1
              end
          | TarFormat.TypeContiguous =>
              extractOne (opts, rootReal,
                {format = #format hdr, entryType = TarFormat.TypeRegular, name = #name hdr,
                 linkName = #linkName hdr, mode = #mode hdr, uid = #uid hdr, gid = #gid hdr,
                 uname = #uname hdr, gname = #gname hdr, size = #size hdr, physicalSize = #physicalSize hdr,
                 mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, devMajor = #devMajor hdr,
                 devMinor = #devMinor hdr, sparseMap = #sparseMap hdr, xattrs = #xattrs hdr,
                 paxRecords = #paxRecords hdr},
                writeTo, filesExt, dirsCr, symsCr, hlinksCr, skipped, written)
          | TarFormat.TypeGnuSparse =>
              extractOne (opts, rootReal,
                {format = #format hdr, entryType = TarFormat.TypeRegular, name = #name hdr,
                 linkName = #linkName hdr, mode = #mode hdr, uid = #uid hdr, gid = #gid hdr,
                 uname = #uname hdr, gname = #gname hdr, size = #size hdr, physicalSize = #physicalSize hdr,
                 mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, devMajor = #devMajor hdr,
                 devMinor = #devMinor hdr, sparseMap = #sparseMap hdr, xattrs = #xattrs hdr,
                 paxRecords = #paxRecords hdr},
                writeTo, filesExt, dirsCr, symsCr, hlinksCr, skipped, written)
          | _ =>
              (case #specialFiles opts of
                 SpecialReject =>
                   raiseErr (Tar.UnsupportedFeature ("special-file-" ^ Char.toString (TarFormat.entryTypeChar (#entryType hdr))),
                             SOME nm, "special TAR entry rejected by policy: " ^ nm)
               | SpecialIgnore => skipped := !skipped + 1)
        end
    end

  fun extractToDir (opts : extract_options) {archive : Tar.archive, destDir : string} : extract_report =
    let
      val rootReal = ArchiveFs.ensureDestRoot destDir
      val filesExt = ref 0
      val dirsCr = ref 0
      val symsCr = ref 0
      val hlinksCr = ref 0
      val skipped = ref 0
      val written = ref (IntInf.fromInt 0)
      val () =
        List.app (fn e =>
          extractOne (opts, rootReal, #header e,
            fn sink =>
              let val n = ref (IntInf.fromInt 0)
              in
                Tar.streamEntry (archive, e, fn sl =>
                  (ByteSink.writeSlice (sink, sl);
                   n := IntInf.+ (!n, IntInf.fromInt (Word8VectorSlice.length sl))));
                !n
              end,
            filesExt, dirsCr, symsCr, hlinksCr, skipped, written)) (Tar.entries archive)
    in
      {filesExtracted = !filesExt,
       dirsCreated = !dirsCr,
       symlinksCreated = !symsCr,
       hardlinksCreated = !hlinksCr,
       entriesSkipped = !skipped,
       bytesWritten = !written}
    end

  fun extractStreamToDir (opts : extract_options) {reader : TarStream.reader, destDir : string} : extract_report =
    let
      val rootReal = ArchiveFs.ensureDestRoot destDir
      val filesExt = ref 0
      val dirsCr = ref 0
      val symsCr = ref 0
      val hlinksCr = ref 0
      val skipped = ref 0
      val written = ref (IntInf.fromInt 0)
      fun loop () =
        case TarStream.nextEntry reader of
          NONE => ()
        | SOME se =>
            let
              val hdr = TarStream.entryInfo se
              val () =
                extractOne (opts, rootReal, hdr,
                  fn sink =>
                    let
                      val n = ref (IntInf.fromInt 0)
                      fun pump () =
                        let val ch = TarStream.readChunk (se, 65536)
                        in
                          if Word8Vector.length ch = 0 then ()
                          else
                            (ByteSink.writeBytes (sink, ch);
                             n := IntInf.+ (!n, IntInf.fromInt (Word8Vector.length ch));
                             pump ())
                        end
                    in
                      pump (); !n
                    end,
                  filesExt, dirsCr, symsCr, hlinksCr, skipped, written)
              val () = TarStream.skipEntry se
            in
              loop ()
            end
      val () = loop ()
    in
      {filesExtracted = !filesExt,
       dirsCreated = !dirsCr,
       symlinksCreated = !symsCr,
       hardlinksCreated = !hlinksCr,
       entriesSkipped = !skipped,
       bytesWritten = !written}
    end

  fun extractFileToDir (opts : extract_options) {path : string, destDir : string} : extract_report =
    let
      val ins = BinIO.openIn path
      val rep =
        (let
           val r = TarStream.readFromInstream (#readOptions opts) ins
           val res = extractStreamToDir opts {reader = r, destDir = destDir}
           val _ = TarStream.finishReader r
         in
           res
         end)
        handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
      val () = BinIO.closeIn ins
    in
      rep
    end

  (* ---- Deterministic Sorted Packing with Optional (dev, ino) Hardlink Detection ---- *)

  fun statHeader (relPath : string, fullPath : string, et : TarFormat.entry_type, linkTarget : string) : Tar.entry_header =
    let
      val metaOpt = SOME (ArchiveFs.lstatMeta fullPath) handle _ => NONE
      val stOpt = SOME (Posix.FileSys.lstat fullPath) handle _ => NONE
      val (modeOpt, mtimeOpt) =
        case metaOpt of
          SOME m => (SOME (#mode m), SOME (#mtime m))
        | NONE => (NONE, NONE)
      val (uidOpt, gidOpt) =
        case stOpt of
          SOME st =>
            (SOME (SysWord.toLargeInt (Posix.ProcEnv.uidToWord (Posix.FileSys.ST.uid st))),
             SOME (SysWord.toLargeInt (Posix.ProcEnv.gidToWord (Posix.FileSys.ST.gid st))))
        | NONE => (SOME (IntInf.fromInt 0), SOME (IntInf.fromInt 0))
    in
      {name = relPath,
       entryType = et,
       linkName = linkTarget,
       mode = modeOpt,
       uid = uidOpt,
       gid = gidOpt,
       uname = "",
       gname = "",
       mtime = mtimeOpt,
       atime = NONE,
       ctime = NONE,
       devMajor = IntInf.fromInt 0,
       devMinor = IntInf.fromInt 0,
       xattrs = [],
       paxRecords = []}
    end

  fun devInoKey (fullPath : string) : string option =
    let
      val st = Posix.FileSys.stat fullPath
    in
      if Posix.FileSys.ST.nlink st > 1 then
        SOME (SysWord.toString (Posix.FileSys.devToWord (Posix.FileSys.ST.dev st)) ^ ":" ^
              SysWord.toString (Posix.FileSys.inoToWord (Posix.FileSys.ST.ino st)))
      else NONE
    end
    handle _ => NONE

  fun streamDiskFile (w : TarStream.writer, hdr : Tar.entry_header, fullPath : string) : unit =
    let
      val sz = #size (ArchiveFs.lstatMeta fullPath)
      val ew = TarStream.beginEntry w (hdr, sz)
      val _ =
        ArchiveFs.streamDiskFile {
          path = fullPath, chunkSize = 65536,
          onChunk = fn sl => TarStream.writeChunk (ew, sl)
        }
    in
      TarStream.endEntry ew
    end

  fun packDir (opts : pack_options) {sourceDir : string, outPath : string} : unit =
    let
      val items = ArchiveFs.walkDirSorted {
        rootDir = sourceDir,
        symlinks = #symlinks opts,
        includeEmptyDirs = #includeEmptyDirs opts,
        filter = #filter opts
      }
      val seenInodes = ref (StringMap.empty : string StringMap.map)
    in
      FileIo.withAtomicFile outPath (fn sink =>
        let
          val w = TarStream.newWriter (#writeOptions opts) sink
          val () =
            List.app (fn it =>
              case it of
                ArchiveFs.WalkEmptyDir {relPath, fullPath} =>
                  let val hdr = statHeader (relPath, fullPath, TarFormat.TypeDirectory, "")
                  in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
              | ArchiveFs.WalkSymlink {relPath, fullPath, target} =>
                  let val hdr = statHeader (relPath, fullPath, TarFormat.TypeSymlink, target)
                  in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
              | ArchiveFs.WalkFile {relPath, fullPath} =>
                  let
                    val linkFirst =
                      if #detectHardlinks opts then
                        case devInoKey fullPath of
                          NONE => NONE
                        | SOME k =>
                            (case StringMap.find (!seenInodes, k) of
                               SOME firstRel => SOME firstRel
                             | NONE => (seenInodes := StringMap.insert (!seenInodes, k, relPath); NONE))
                      else NONE
                  in
                    case linkFirst of
                      SOME targetRel =>
                        let val hdr = statHeader (relPath, fullPath, TarFormat.TypeHardlink, targetRel)
                        in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
                    | NONE =>
                        let val hdr = statHeader (relPath, fullPath, TarFormat.TypeRegular, "")
                        in streamDiskFile (w, hdr, fullPath) end
                  end) items
        in
          TarStream.finishWriter w
        end)
    end

  fun packPaths (opts : pack_options) {items : (string * string) list, outPath : string} : unit =
    let
      val ordered =
        if #sortEntries (#writeOptions opts) orelse #reproducible (#writeOptions opts) then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
      val seenInodes = ref (StringMap.empty : string StringMap.map)
    in
      FileIo.withAtomicFile outPath (fn sink =>
        let
          val w = TarStream.newWriter (#writeOptions opts) sink
          val () =
            List.app (fn (arcName, diskPath) =>
              if OS.FileSys.isLink diskPath andalso #symlinks opts = PackStoreLink then
                let
                  val target = OS.FileSys.readLink diskPath
                  val hdr = statHeader (arcName, diskPath, TarFormat.TypeSymlink, target)
                in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
              else if OS.FileSys.isDir diskPath then
                let
                  val clean = if String.isSuffix "/" arcName then arcName else arcName ^ "/"
                  val hdr = statHeader (clean, diskPath, TarFormat.TypeDirectory, "")
                in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
              else
                let
                  val linkFirst =
                    if #detectHardlinks opts then
                      case devInoKey diskPath of
                        NONE => NONE
                      | SOME k =>
                          (case StringMap.find (!seenInodes, k) of
                             SOME firstRel => SOME firstRel
                           | NONE => (seenInodes := StringMap.insert (!seenInodes, k, arcName); NONE))
                    else NONE
                in
                  case linkFirst of
                    SOME targetRel =>
                      let val hdr = statHeader (arcName, diskPath, TarFormat.TypeHardlink, targetRel)
                      in TarStream.addEntry w (hdr, Word8Vector.fromList []) end
                  | NONE =>
                      let val hdr = statHeader (arcName, diskPath, TarFormat.TypeRegular, "")
                      in streamDiskFile (w, hdr, diskPath) end
                end) ordered
        in
          TarStream.finishWriter w
        end)
    end
end
