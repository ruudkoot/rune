(* PEP 706 / CVE-2007-4559 hardened TAR filesystem extraction and deterministic
   sorted directory packing with optional `(dev, ino)` hardlink detection.

   Implements: TAR_FS *)
structure TarFs :> TAR_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  datatype special_file_policy =
      SpecialReject
    | SpecialIgnore

  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    hardlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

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

  fun ensureDestRoot (destDir : string) : string =
    let
      val () = if ArchiveFs.pathExists destDir then () else OS.FileSys.mkDir destDir
    in
      OS.FileSys.fullPath destDir
    end

  fun mapFsError (nm : string) (fe : ArchiveFs.fs_error) =
    case fe of
      ArchiveFs.EscapedRoot p =>
        raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm, "path escapes extraction root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm, "refusing to traverse symlink component: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        raiseErr (Tar.IoError, SOME nm, "directory creation blocked by non-directory: " ^ p)

  fun splitParentAndLeaf (segs : string list) : string list * string =
    case List.rev segs of
      [] => ([], "")
    | leaf :: parentRev => (List.rev parentRev, leaf)

  fun handleExisting (opts : extract_options, nm : string, targetPath : string) : bool =
    if not (ArchiveFs.pathExists targetPath) then true
    else
      case #overwrite opts of
        SkipExisting => false
      | FailIfExists =>
          raiseErr (Tar.IoError, SOME nm, "extraction target already exists: " ^ targetPath)
      | Overwrite =>
          if OS.FileSys.isLink targetPath then
            (OS.FileSys.remove targetPath; true)
          else if OS.FileSys.isDir targetPath then
            raiseErr (Tar.IoError, SOME nm, "cannot overwrite directory with file/link: " ^ targetPath)
          else
            (OS.FileSys.remove targetPath; true)

  fun extractOne (opts : extract_options, rootReal : string, hdr : TarFormat.header,
                  streamToOut : BinIO.outstream -> IntInf.int,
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
            case TarFormat.validateSafePath nm of
              TarFormat.SafePath p => p
            | TarFormat.UnsafePath iss =>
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
                   raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                             "symlink extraction rejected by policy: " ^ nm)
               | SymlinkIgnore => skipped := !skipped + 1
               | SymlinkExtractSafe =>
                   let
                     val target = #linkName hdr
                     val () =
                       if TarFormat.isSafeRelativeSymlinkTarget {entryPath = cleanPath, linkTarget = target} then ()
                       else raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                                      "symlink target escapes extraction root: " ^ target)
                     val (parentSegs, leaf) = splitParentAndLeaf segs
                     val (parentDir, made) =
                       ArchiveFs.mkdirsSafe {rootReal = rootReal, relSegments = parentSegs, onError = mapFsError nm}
                     val () = dirsCr := !dirsCr + made
                     val destPath = OS.Path.concat (parentDir, leaf)
                   in
                     if handleExisting (opts, nm, destPath) then
                       (Posix.FileSys.symlink {old = target, new = destPath};
                        symsCr := !symsCr + 1)
                     else skipped := !skipped + 1
                   end)
          | TarFormat.TypeHardlink =>
              (case #hardlinks opts of
                 HardlinkReject =>
                   raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                             "hardlink extraction rejected by policy: " ^ nm)
               | HardlinkIgnore => skipped := !skipped + 1
               | HardlinkExtractSafe =>
                   let
                     val targetClean =
                       case TarFormat.validateSafePath (#linkName hdr) of
                         TarFormat.SafePath p => p
                       | TarFormat.UnsafePath iss =>
                           raiseErr (Tar.UnsafePath iss, SOME nm, "unsafe hardlink target: " ^ #linkName hdr)
                     val targetSegs = ArchivePath.splitSegments targetClean
                     val targetPath =
                       List.foldl (fn (seg, acc) => OS.Path.concat (acc, seg)) rootReal targetSegs
                     val () =
                       if not (ArchiveFs.pathExists targetPath) then
                         raiseErr (Tar.IoError, SOME nm, "hardlink target does not exist: " ^ targetClean)
                       else if OS.FileSys.isLink targetPath then
                         raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                                   "refusing hardlink to symlink: " ^ targetClean)
                       else if OS.FileSys.isDir targetPath then
                         raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                                   "refusing hardlink to directory: " ^ targetClean)
                       else
                         let val canon = OS.FileSys.fullPath targetPath
                         in
                           if canon = rootReal orelse String.isPrefix (rootReal ^ "/") canon then ()
                           else raiseErr (Tar.UnsafePath TarFormat.ParentTraversal, SOME nm,
                                          "hardlink target escapes extraction root: " ^ targetClean)
                         end
                     val (parentSegs, leaf) = splitParentAndLeaf segs
                     val (parentDir, made) =
                       ArchiveFs.mkdirsSafe {rootReal = rootReal, relSegments = parentSegs, onError = mapFsError nm}
                     val () = dirsCr := !dirsCr + made
                     val destPath = OS.Path.concat (parentDir, leaf)
                   in
                     if handleExisting (opts, nm, destPath) then
                       (Posix.FileSys.link {old = targetPath, new = destPath};
                        hlinksCr := !hlinksCr + 1)
                     else skipped := !skipped + 1
                   end)
          | TarFormat.TypeRegular =>
              let
                val (parentSegs, leaf) = splitParentAndLeaf segs
                val (parentDir, made) =
                  ArchiveFs.mkdirsSafe {rootReal = rootReal, relSegments = parentSegs, onError = mapFsError nm}
                val () = dirsCr := !dirsCr + made
                val destPath = OS.Path.concat (parentDir, leaf)
              in
                if handleExisting (opts, nm, destPath) then
                  let
                    val outs = BinIO.openOut destPath
                    val nWrote =
                      (streamToOut outs before BinIO.closeOut outs)
                      handle ex => (BinIO.closeOut outs handle _ => (); raise ex)
                    val () =
                      if #restorePermissions opts then
                        ArchiveFs.applyUnixMode {path = destPath, mode = #mode hdr, stripSpecial = #stripSpecialModeBits opts}
                      else ()
                    val () =
                      if #restoreTimestamps opts then
                        ArchiveFs.applyMtime {path = destPath, instant = #mtime hdr}
                      else ()
                  in
                    filesExt := !filesExt + 1;
                    written := IntInf.+ (!written, nWrote)
                  end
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
                streamToOut, filesExt, dirsCr, symsCr, hlinksCr, skipped, written)
          | TarFormat.TypeGnuSparse =>
              extractOne (opts, rootReal,
                {format = #format hdr, entryType = TarFormat.TypeRegular, name = #name hdr,
                 linkName = #linkName hdr, mode = #mode hdr, uid = #uid hdr, gid = #gid hdr,
                 uname = #uname hdr, gname = #gname hdr, size = #size hdr, physicalSize = #physicalSize hdr,
                 mtime = #mtime hdr, atime = #atime hdr, ctime = #ctime hdr, devMajor = #devMajor hdr,
                 devMinor = #devMinor hdr, sparseMap = #sparseMap hdr, xattrs = #xattrs hdr,
                 paxRecords = #paxRecords hdr},
                streamToOut, filesExt, dirsCr, symsCr, hlinksCr, skipped, written)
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
      val rootReal = ensureDestRoot destDir
      val filesExt = ref 0
      val dirsCr = ref 0
      val symsCr = ref 0
      val hlinksCr = ref 0
      val skipped = ref 0
      val written = ref (IntInf.fromInt 0)
      val () =
        List.app (fn e =>
          extractOne (opts, rootReal, #header e,
            fn outs =>
              let val n = ref (IntInf.fromInt 0)
              in
                Tar.streamEntry (archive, e, fn sl =>
                  (BinIO.output (outs, Word8VectorSlice.vector sl);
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
      val rootReal = ensureDestRoot destDir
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
                  fn outs =>
                    let
                      val n = ref (IntInf.fromInt 0)
                      fun pump () =
                        let val ch = TarStream.readChunk (se, 65536)
                        in
                          if Word8Vector.length ch = 0 then ()
                          else
                            (BinIO.output (outs, ch);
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
      val stOpt = SOME (Posix.FileSys.lstat fullPath) handle _ => NONE
      val (modeOpt, mtimeOpt, uidOpt, gidOpt) =
        case stOpt of
          SOME st =>
            (SOME (ArchiveFs.posixModeToWord32 st),
             SOME (DateTime.instantFromBasisTime (Posix.FileSys.ST.mtime st)),
             SOME (SysWord.toLargeInt (Posix.ProcEnv.uidToWord (Posix.FileSys.ST.uid st))),
             SOME (SysWord.toLargeInt (Posix.ProcEnv.gidToWord (Posix.FileSys.ST.gid st))))
        | NONE => (NONE, NONE, SOME (IntInf.fromInt 0), SOME (IntInf.fromInt 0))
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
      val sz = Position.toLarge (OS.FileSys.fileSize fullPath)
      val ew = TarStream.beginEntry w (hdr, sz)
      val ins = BinIO.openIn fullPath
      fun pump () =
        let val ch = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length ch = 0 then ()
          else (TarStream.writeChunk (ew, Word8VectorSlice.full ch); pump ())
        end
      val () = (pump (); BinIO.closeIn ins) handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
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
      ArchiveIo.withAtomicFile outPath (fn sink =>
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
      ArchiveIo.withAtomicFile outPath (fn sink =>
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
