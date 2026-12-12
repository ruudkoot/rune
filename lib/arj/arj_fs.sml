(* Safe filesystem extraction and deterministic directory packing for `lib/arj`
   built over `ArchiveFs` (docs/plans/lib/arj.md, M10).

   Implements: ARJ_FS *)
structure ArjFs :> ARJ_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  datatype special_device_policy =
      SpecialReject
    | SpecialIgnore

  type extract_options = {
    readOptions : Arj.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialDevices : special_device_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    chapter : int option,
    filter : (Arj.entry -> bool) option
  }

  val defaultExtractOptions : extract_options = {
    readOptions = Arj.defaultReadOptions,
    overwrite = FailIfExists,
    symlinks = SymlinkReject,
    hardlinks = HardlinkReject,
    specialDevices = SpecialReject,
    restoreTimestamps = true,
    restorePermissions = true,
    stripSpecialModeBits = true,
    password = NONE,
    chapter = NONE,
    filter = NONE
  }

  type pack_options = {
    writeOptions : Arj.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options = {
    writeOptions = Arj.defaultWriteOptions,
    symlinks = PackFollow,
    includeEmptyDirs = true,
    filter = NONE
  }

  fun fail (kind, entry, msg) =
    raise Arj.ArjError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = fn err =>
        case err of
          ArchiveFs.EscapedRoot p =>
            fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME entryName,
                  "extracted path escaped destination root: " ^ p)
        | ArchiveFs.SymlinkTraversal p =>
            fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME entryName,
                  "refusing to traverse symlink during extraction: " ^ p)
        | ArchiveFs.BlockedByFile p =>
            fail (Arj.IoError, SOME entryName,
                  "non-directory blocks directory creation: " ^ p)
    }

  fun extractToDir (opts : extract_options) {archive : Arj.archive, destDir : string} : extract_report =
    let
      val () =
        if not (ArchiveFs.pathExists destDir) then OS.FileSys.mkDir destDir else ()
      val rootReal = OS.FileSys.fullPath destDir
      val lims = #limits (#readOptions opts)
      val filesExtracted = ref 0
      val dirsCreated = ref 0
      val symlinksCreated = ref 0
      val entriesSkipped = ref 0
      val bytesWritten = ref (IntInf.fromInt 0)

      fun checkTotalQuota (addN : int, nm : string) =
        let val next = IntInf.+ (!bytesWritten, IntInf.fromInt addN)
        in
          case #maxTotalUncompressed lims of
            SOME m =>
              if IntInf.> (next, m) then
                fail (Arj.OutputLimitExceeded, SOME nm, "extraction total bytes exceed maxTotalUncompressed")
              else bytesWritten := next
          | NONE => bytesWritten := next
        end

      fun checkExisting (destPath : string, nm : string) : bool =
        if ArchiveFs.pathExists destPath then
          if OS.FileSys.isLink destPath then
            case #overwrite opts of
              Overwrite => (OS.FileSys.remove destPath; false)
            | SkipExisting => true
            | FailIfExists =>
                fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                      "refusing to overwrite existing symlink: " ^ destPath)
          else
            case #overwrite opts of
              FailIfExists => fail (Arj.IoError, SOME nm, "target already exists: " ^ destPath)
            | SkipExisting => true
            | Overwrite => false
        else false

      fun extractOne (e : Arj.entry) =
        let
          val wanted =
            case #filter opts of
              NONE => true
            | SOME f => f e
        in
          if not wanted then entriesSkipped := !entriesSkipped + 1
          else
            case #fileType e of
              ArjFormat.VolumeLabel => entriesSkipped := !entriesSkipped + 1
            | ArjFormat.ChapterLabel => entriesSkipped := !entriesSkipped + 1
            | _ =>
                let
                  val nm = #name e
                  val clean =
                    case ArchivePath.validateSafePath nm of
                      ArchivePath.SafePath p => p
                    | ArchivePath.UnsafePath iss =>
                        fail (Arj.UnsafePath iss, SOME nm, "unsafe ARJ member path rejected: " ^ nm)
                  val () =
                    case #altName e of
                      NONE => ()
                    | SOME alt =>
                        (case ArchivePath.validateSafePath alt of
                           ArchivePath.SafePath _ => ()
                         | ArchivePath.UnsafePath iss =>
                             fail (Arj.UnsafePath iss, SOME alt, "unsafe ARJ dual-name alternate path rejected: " ^ alt))
                  val segs = ArchivePath.splitSegments clean
                in
                  case #fileType e of
                    ArjFormat.Directory =>
                      let val (_, created) = mkdirsSafe (rootReal, segs, nm)
                      in dirsCreated := !dirsCreated + created end
                  | ArjFormat.UnixSpecial =>
                      (case #unixSpecial e of
                         SOME (ArjFormat.UxSymlink target) =>
                           (case #symlinks opts of
                              SymlinkReject =>
                                fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                                      "symlink extraction rejected by policy: " ^ nm)
                            | SymlinkIgnore => entriesSkipped := !entriesSkipped + 1
                            | SymlinkExtractSafe =>
                                if not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = clean, linkTarget = target}) then
                                  fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                                        "symlink target escapes extraction root: " ^ target)
                                else
                                  let
                                    val (parentSegs, leaf) =
                                      case List.rev segs of
                                        l :: pRev => (List.rev pRev, l)
                                      | [] => fail (Arj.UnsafePath ArjFormat.EmptyPath, SOME nm, "empty symlink path")
                                    val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                                    val () = dirsCreated := !dirsCreated + created
                                    val destPath = OS.Path.concat (parentDir, leaf)
                                    val skip = checkExisting (destPath, nm)
                                  in
                                    if skip then entriesSkipped := !entriesSkipped + 1
                                    else
                                      (if ArchiveFs.pathExists destPath then OS.FileSys.remove destPath else ();
                                       Posix.FileSys.symlink {old = target, new = destPath};
                                       symlinksCreated := !symlinksCreated + 1)
                                  end)
                       | SOME (ArjFormat.UxHardlink target) =>
                           (case #hardlinks opts of
                              HardlinkReject =>
                                fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                                      "hardlink extraction rejected by policy: " ^ nm)
                            | HardlinkIgnore => entriesSkipped := !entriesSkipped + 1
                            | HardlinkExtractSafe =>
                                let
                                  val cleanTarget =
                                    case ArchivePath.validateSafePath target of
                                      ArchivePath.SafePath p => p
                                    | ArchivePath.UnsafePath iss =>
                                        fail (Arj.UnsafePath iss, SOME nm, "unsafe hardlink target rejected: " ^ target)
                                  val targetPath =
                                    List.foldl (fn (seg, acc) => OS.Path.concat (acc, seg))
                                               rootReal (ArchivePath.splitSegments cleanTarget)
                                  val () =
                                    if not (ArchiveFs.pathExists targetPath) orelse OS.FileSys.isLink targetPath then
                                      fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                                            "hardlink target missing or is symlink: " ^ target)
                                    else
                                      let val canon = OS.FileSys.fullPath targetPath
                                      in
                                        if canon = rootReal orelse String.isPrefix (rootReal ^ "/") canon then ()
                                        else fail (Arj.UnsafePath ArjFormat.ParentTraversal, SOME nm,
                                                   "hardlink target escaped extraction root: " ^ target)
                                      end
                                  val (parentSegs, leaf) =
                                    case List.rev segs of
                                      l :: pRev => (List.rev pRev, l)
                                    | [] => fail (Arj.UnsafePath ArjFormat.EmptyPath, SOME nm, "empty hardlink path")
                                  val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                                  val () = dirsCreated := !dirsCreated + created
                                  val destPath = OS.Path.concat (parentDir, leaf)
                                  val skip = checkExisting (destPath, nm)
                                in
                                  if skip then entriesSkipped := !entriesSkipped + 1
                                  else
                                    (if ArchiveFs.pathExists destPath then OS.FileSys.remove destPath else ();
                                     Posix.FileSys.link {old = targetPath, new = destPath};
                                     filesExtracted := !filesExtracted + 1)
                                end)
                       | _ =>
                           (case #specialDevices opts of
                              SpecialReject =>
                                fail (Arj.UnsafePath ArjFormat.ControlCharacter, SOME nm,
                                      "UNIX special device/FIFO rejected by policy: " ^ nm)
                            | SpecialIgnore => entriesSkipped := !entriesSkipped + 1))
                  | _ =>
                      let
                        val (parentSegs, leaf) =
                          case List.rev segs of
                            l :: pRev => (List.rev pRev, l)
                          | [] => fail (Arj.UnsafePath ArjFormat.EmptyPath, SOME nm, "empty file path")
                        val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                        val () = dirsCreated := !dirsCreated + created
                        val destPath = OS.Path.concat (parentDir, leaf)
                        val skip = checkExisting (destPath, nm)
                      in
                        if skip then entriesSkipped := !entriesSkipped + 1
                        else
                          let
                            val out = BinIO.openOut destPath
                              handle ex => fail (Arj.IoError, SOME nm, exnMessage ex)
                            fun emit sl =
                              (checkTotalQuota (Word8VectorSlice.length sl, nm);
                               BinIO.output (out, Word8VectorSlice.vector sl))
                            val () =
                              ((case #password opts of
                                  NONE => Arj.streamEntry (archive, e, emit)
                                | SOME pw => Arj.streamEntryWithPassword (archive, e, pw, emit));
                               BinIO.closeOut out)
                              handle ex =>
                                (BinIO.closeOut out;
                                 (OS.FileSys.remove destPath handle _ => ());
                                 raise ex)
                            val () =
                              if #restorePermissions opts then
                                (case #unixMode e of
                                   SOME m => ArchiveFs.applyUnixMode {path = destPath, mode = m, stripSpecial = #stripSpecialModeBits opts}
                                 | NONE => ())
                              else ()
                            val () =
                              if #restoreTimestamps opts then
                                ArchiveFs.applyMtime {path = destPath, instant = Arj.effectiveUtcTime e}
                              else ()
                          in
                            filesExtracted := !filesExtracted + 1
                          end
                      end
                end
        end

      val entryList =
        case #chapter opts of
          NONE => Arj.entries archive
        | SOME c => Arj.entriesInChapter (archive, c)
      val () = List.app extractOne entryList
    in
      {filesExtracted = !filesExtracted,
       dirsCreated = !dirsCreated,
       symlinksCreated = !symlinksCreated,
       entriesSkipped = !entriesSkipped,
       bytesWritten = !bytesWritten}
    end

  fun extractFileToDir (opts : extract_options) {arjPath : string, destDir : string} : extract_report =
    Arj.withArchiveWith (#readOptions opts) arjPath (fn arch =>
      extractToDir opts {archive = arch, destDir = destDir})

  fun extractVolumesToDir (opts : extract_options) {firstVolumePath : string, destDir : string} : extract_report =
    let
      val paths = Arj.discoverVolumePaths firstVolumePath
      val arch = Arj.openVolumeFiles (#readOptions opts) paths
      val res = extractToDir opts {archive = arch, destDir = destDir}
        handle ex => (Arj.close arch; raise ex)
      val () = Arj.close arch
    in
      res
    end

  fun streamFileIntoWriter (w : ArjStream.writer, archiveName : string, diskPath : string,
                            writeOpts : Arj.write_options) : unit =
    let
      val mtimeOpt =
        if #reproducible writeOpts then #fixedTime writeOpts
        else SOME (DateTime.instantFromBasisTime (OS.FileSys.modTime diskPath))
             handle _ => NONE
      val permsOpt =
        if #reproducible writeOpts then SOME (0wx81A4 : Word32.word)
        else (SOME (Word32.orb (0wx8000, ArchiveFs.posixModeToWord32 (Posix.FileSys.stat diskPath))) handle _ => NONE)
      val hdr : Arj.entry_header = {
        name = archiveName,
        fileType = ArjFormat.Binary,
        method = NONE,
        mtime = mtimeOpt,
        atime = NONE,
        ctime = NONE,
        dosTime = NONE,
        fileMode = permsOpt,
        comment = "",
        extendedHeaders = [],
        firstChapter = 0,
        lastChapter = 0,
        encryption = NONE,
        passwordModifier = NONE
      }
      val ins = BinIO.openIn diskPath
        handle ex => fail (Arj.IoError, SOME archiveName, exnMessage ex)
      val ew = ArjStream.beginEntry w hdr
      fun pump () =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then ()
          else (ArjStream.writeChunk (ew, Word8VectorSlice.full chunk); pump ())
        end
    in
      (pump (); BinIO.closeIn ins; ArjStream.endEntry ew)
      handle ex => (BinIO.closeIn ins; raise ex)
    end

  fun packDir (opts : pack_options) {sourceDir : string, outArjPath : string} : unit =
    let
      val w = ArjStream.writeToFile (#writeOptions opts) outArjPath
      val items =
        ArchiveFs.walkDirSorted {
          rootDir = sourceDir,
          symlinks = #symlinks opts,
          includeEmptyDirs = #includeEmptyDirs opts,
          filter = #filter opts
        }
      fun emitOne it =
        case it of
          ArchiveFs.WalkEmptyDir {relPath, ...} => ArjStream.addDirectory w relPath
        | ArchiveFs.WalkFile {relPath, fullPath} =>
            streamFileIntoWriter (w, relPath, fullPath, #writeOptions opts)
        | ArchiveFs.WalkSymlink {relPath, target, ...} =>
            let
              val mtime =
                if #reproducible (#writeOptions opts) then #fixedTime (#writeOptions opts)
                else NONE
            in
              ArjStream.addSymlink w {name = relPath, target = target, mtime = mtime}
            end
    in
      (List.app emitOne items; ArjStream.finishWriter w)
      handle ex => (ArjStream.finishWriter w handle _ => (); raise ex)
    end

  fun packPaths (opts : pack_options) {items : (string * string) list, outArjPath : string} : unit =
    let
      val w = ArjStream.writeToFile (#writeOptions opts) outArjPath
      val ordered =
        if #sortEntries (#writeOptions opts) orelse #reproducible (#writeOptions opts) then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      (List.app (fn (arcName, diskPath) =>
         if OS.FileSys.isDir diskPath then ArjStream.addDirectory w arcName
         else streamFileIntoWriter (w, arcName, diskPath, #writeOptions opts)) ordered;
       ArjStream.finishWriter w)
      handle ex => (ArjStream.finishWriter w handle _ => (); raise ex)
    end
end
