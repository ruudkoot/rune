(* Safe filesystem extraction and deterministic directory packing for `lib/arj`
   built over `ArchiveFs` (docs/plans/lib/arj.md, M10).

   Implements: ARJ_FS *)
structure ArjFs :> ARJ_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  datatype hardlink_extract_policy = datatype ArchiveFs.hardlink_extract_policy
  datatype special_device_policy = datatype ArchiveFs.special_file_policy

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

  fun mapFsError (entryName : string) (err : ArchiveFs.fs_error) =
    case err of
      ArchiveFs.EscapedRoot p =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "extracted path escaped destination root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to traverse symlink during extraction: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        fail (Arj.IoError, SOME entryName,
              "non-directory blocks directory creation: " ^ p)

  fun mapExistingError (entryName : string) (err : ArchiveFs.existing_error) =
    case err of
      ArchiveFs.TargetExists p =>
        fail (Arj.IoError, SOME entryName, "target already exists: " ^ p)
    | ArchiveFs.ExistingSymlink p =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to overwrite existing symlink: " ^ p)
    | ArchiveFs.CannotOverwriteDirectory p =>
        fail (Arj.IoError, SOME entryName, "cannot overwrite directory: " ^ p)

  fun mapHardlinkError (entryName : string) (err : ArchiveFs.hardlink_error) =
    case err of
      ArchiveFs.UnsafeTargetPath (iss, tgt) =>
        fail (Arj.UnsafePath iss, SOME entryName, "unsafe hardlink target rejected: " ^ tgt)
    | ArchiveFs.MissingTarget tgt =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "hardlink target missing or is symlink: " ^ tgt)
    | ArchiveFs.SymlinkTarget tgt =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "hardlink target missing or is symlink: " ^ tgt)
    | ArchiveFs.DirectoryTarget tgt =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing hardlink to directory: " ^ tgt)
    | ArchiveFs.EscapedTarget tgt =>
        fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "hardlink target escaped extraction root: " ^ tgt)
    | ArchiveFs.HardlinkFsError fe => mapFsError entryName fe
    | ArchiveFs.HardlinkExistingError ee => mapExistingError entryName ee

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = mapFsError entryName
    }

  fun extractToDir (opts : extract_options) {archive : Arj.archive, destDir : string} : extract_report =
    let
      val rootReal = ArchiveFs.ensureDestRoot destDir
      val lims = #limits (#readOptions opts)
      val filesExtracted = ref 0
      val dirsCreated = ref 0
      val symlinksCreated = ref 0
      val hardlinksCreated = ref 0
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

      fun checkEntryLimits (e : Arj.entry, nm : string) =
        let
          val () =
            if #garbled (#flags e) andalso not (#allowEncrypted lims) then
              fail (Arj.UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption e)), SOME nm,
                    "encrypted ARJ entries disallowed by extract limits")
            else ()
          val () =
            case #maxEntryUncompressed lims of
              SOME m =>
                if IntInf.> (#uncompressedSize e, m) then
                  fail (Arj.OutputLimitExceeded, SOME nm, "entry exceeds maxEntryUncompressed")
                else ()
            | NONE => ()
          val () =
            case #maxCompressionRatio lims of
              SOME r =>
                if IntInf.>= (#uncompressedSize e, #ratioMinBytes lims) then
                  let val denom = if IntInf.<= (#compressedSize e, IntInf.fromInt 0) then IntInf.fromInt 1 else #compressedSize e
                  in
                    if IntInf.> (#uncompressedSize e, IntInf.* (denom, IntInf.fromInt r)) then
                      fail (Arj.RatioLimitExceeded, SOME nm, "entry exceeds maxCompressionRatio")
                    else ()
                  end
                else ()
            | NONE => ()
        in () end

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
                                fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                                      "symlink extraction rejected by policy: " ^ nm)
                            | SymlinkIgnore => entriesSkipped := !entriesSkipped + 1
                            | SymlinkExtractSafe =>
                                let
                                  val res =
                                    ArchiveFs.createSymlinkSafe {
                                      rootReal = rootReal,
                                      entrySegments = segs,
                                      targetRaw = target,
                                      overwrite = #overwrite opts,
                                      onError = fn err =>
                                        case err of
                                          ArchiveFs.UnsafeLinkTarget t =>
                                            fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                                                  "symlink target escapes extraction root: " ^ t)
                                        | ArchiveFs.SymlinkFsError fe => mapFsError nm fe
                                        | ArchiveFs.SymlinkExistingError ee => mapExistingError nm ee
                                    }
                                in
                                  dirsCreated := !dirsCreated + #dirsCreated res;
                                  if #created res then symlinksCreated := !symlinksCreated + 1
                                  else entriesSkipped := !entriesSkipped + 1
                                end)
                       | SOME (ArjFormat.UxHardlink target) =>
                           (case #hardlinks opts of
                              HardlinkReject =>
                                fail (Arj.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                                      "hardlink extraction rejected by policy: " ^ nm)
                            | HardlinkIgnore => entriesSkipped := !entriesSkipped + 1
                            | HardlinkExtractSafe =>
                                if null segs then fail (Arj.UnsafePath ArchivePath.EmptyPath, SOME nm, "empty hardlink path")
                                else
                                  let
                                    val {dirsCreated = created, created = madeLink} =
                                      ArchiveFs.createHardlinkSafe {
                                        rootReal = rootReal,
                                        entrySegments = segs,
                                        targetRaw = target,
                                        overwrite = #overwrite opts,
                                        onError = mapHardlinkError nm
                                      }
                                    val () = dirsCreated := !dirsCreated + created
                                  in
                                    if madeLink then hardlinksCreated := !hardlinksCreated + 1
                                    else entriesSkipped := !entriesSkipped + 1
                                  end)
                       | _ =>
                           (case #specialDevices opts of
                              SpecialReject =>
                                fail (Arj.UnsafePath ArchivePath.ControlCharacter, SOME nm,
                                      "UNIX special device/FIFO rejected by policy: " ^ nm)
                            | SpecialIgnore => entriesSkipped := !entriesSkipped + 1))
                  | _ =>
                      let
                        val () =
                          if null segs then fail (Arj.UnsafePath ArchivePath.EmptyPath, SOME nm, "empty file path") else ()
                        val () = checkEntryLimits (e, nm)
                        val modeOpt = if #restorePermissions opts then #unixMode e else NONE
                        val mtimeOpt = if #restoreTimestamps opts then SOME (Arj.effectiveUtcTime e) else NONE
                        val res =
                          ArchiveFs.extractFileSafe {
                            rootReal = rootReal,
                            entrySegments = segs,
                            overwrite = #overwrite opts,
                            mode = modeOpt,
                            mtime = mtimeOpt,
                            stripSpecial = #stripSpecialModeBits opts,
                            writeTo = fn sink =>
                              let
                                val writtenThis = ref (IntInf.fromInt 0)
                                fun emit sl =
                                  let
                                    val n = Word8VectorSlice.length sl
                                    val nextEntry = IntInf.+ (!writtenThis, IntInf.fromInt n)
                                    val () =
                                      case #maxEntryUncompressed lims of
                                        SOME m =>
                                          if IntInf.> (nextEntry, m) then
                                            fail (Arj.OutputLimitExceeded, SOME nm, "extracted entry exceeds maxEntryUncompressed")
                                          else ()
                                      | NONE => ()
                                  in
                                    checkTotalQuota (n, nm);
                                    ByteSink.writeSlice (sink, sl);
                                    writtenThis := nextEntry
                                  end
                                val () =
                                  case #password opts of
                                    NONE => Arj.streamEntry (archive, e, emit)
                                  | SOME pw => Arj.streamEntryWithPassword (archive, e, pw, emit)
                              in
                                !writtenThis
                              end,
                            onFsError = mapFsError nm,
                            onExistingError = mapExistingError nm
                          }
                      in
                        dirsCreated := !dirsCreated + #dirsCreated res;
                        if #extracted res then filesExtracted := !filesExtracted + 1
                        else entriesSkipped := !entriesSkipped + 1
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
       hardlinksCreated = !hardlinksCreated,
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
      val (mtimeOpt, permsOpt) =
        if #reproducible writeOpts then (#fixedTime writeOpts, SOME (0wx81A4 : Word32.word))
        else
          (let val st = ArchiveFs.statMeta diskPath
           in (SOME (#mtime st), SOME (Word32.orb (0wx8000, #mode st))) end
           handle _ => (NONE, NONE))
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
      val ew = ArjStream.beginEntry w hdr
      val _ =
        ArchiveFs.streamDiskFile {
          path = diskPath,
          chunkSize = 65536,
          onChunk = fn sl => ArjStream.writeChunk (ew, sl)
        }
        handle ex => fail (Arj.IoError, SOME archiveName, exnMessage ex)
    in
      ArjStream.endEntry ew
    end

  fun packDir (opts : pack_options) {sourceDir : string, outArjPath : string} : unit =
    let
      val items =
        ArchiveFs.walkDirSorted {
          rootDir = sourceDir,
          symlinks = #symlinks opts,
          includeEmptyDirs = #includeEmptyDirs opts,
          filter = #filter opts
        }
    in
      FileIo.withAtomicFile outArjPath (fn sink =>
        let
          val w = ArjStream.newWriter (#writeOptions opts) sink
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
          List.app emitOne items;
          ArjStream.finishWriter w
        end)
    end

  fun packPaths (opts : pack_options) {items : (string * string) list, outArjPath : string} : unit =
    let
      val ordered =
        if #sortEntries (#writeOptions opts) orelse #reproducible (#writeOptions opts) then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      FileIo.withAtomicFile outArjPath (fn sink =>
        let
          val w = ArjStream.newWriter (#writeOptions opts) sink
        in
          List.app (fn (arcName, diskPath) =>
            if OS.FileSys.isDir diskPath then ArjStream.addDirectory w arcName
            else streamFileIntoWriter (w, arcName, diskPath, #writeOptions opts)) ordered;
          ArjStream.finishWriter w
        end)
    end
end
