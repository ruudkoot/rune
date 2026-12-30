(* Safe filesystem extraction and deterministic directory archiving for `lib/zip`.

   Implements: ZIP_FS *)
structure ZipFs :> ZIP_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  type extract_options = {
    readOptions : Zip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    filter : (Zip.entry -> bool) option
  }

  val defaultExtractOptions : extract_options = {
    readOptions = Zip.defaultReadOptions,
    overwrite = FailIfExists,
    symlinks = SymlinkReject,
    restoreTimestamps = true,
    restorePermissions = true,
    stripSpecialModeBits = true,
    password = NONE,
    filter = NONE
  }

  type pack_options = {
    writeOptions : Zip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options = {
    writeOptions = Zip.defaultWriteOptions,
    symlinks = PackFollow,
    includeEmptyDirs = true,
    filter = NONE
  }

  fun fail (kind, entry, msg) =
    raise Zip.ZipError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun mapFsError (entryName : string) (err : ArchiveFs.fs_error) =
    case err of
      ArchiveFs.EscapedRoot p =>
        fail (Zip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "extracted path escaped destination root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        fail (Zip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to traverse symlink during extraction: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        fail (Zip.IoError, SOME entryName,
              "non-directory blocks directory creation: " ^ p)

  fun mapExistingError (entryName : string) (err : ArchiveFs.existing_error) =
    case err of
      ArchiveFs.TargetExists p =>
        fail (Zip.IoError, SOME entryName, "target already exists: " ^ p)
    | ArchiveFs.ExistingSymlink p =>
        fail (Zip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to overwrite existing symlink: " ^ p)
    | ArchiveFs.CannotOverwriteDirectory p =>
        fail (Zip.IoError, SOME entryName, "cannot overwrite directory: " ^ p)

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = mapFsError entryName
    }

  fun extractToDir (opts : extract_options) {archive, destDir} : extract_report =
    let
      val rootReal = ArchiveFs.ensureDestRoot destDir
      val lims = #limits (#readOptions opts)
      val filesExtracted = ref 0
      val dirsCreated = ref 0
      val symlinksCreated = ref 0
      val entriesSkipped = ref 0
      val bytesWritten = ref (0 : IntInf.int)

      fun checkTotalQuota (addN : int, nm : string) =
        let val next = IntInf.+ (!bytesWritten, IntInf.fromInt addN)
        in
          case #maxTotalUncompressed lims of
            SOME m =>
              if IntInf.> (next, m) then
                fail (Zip.OutputLimitExceeded, SOME nm, "extraction total bytes exceed maxTotalUncompressed")
              else bytesWritten := next
          | NONE => bytesWritten := next
        end

      fun extractOne (e : Zip.entry) =
        let
          val wanted =
            case #filter opts of
              NONE => true
            | SOME f => f e
        in
          if not wanted then entriesSkipped := !entriesSkipped + 1
          else
            let
              val nm = #name e
              val clean =
                case ArchivePath.validateSafePath nm of
                  ArchivePath.SafePath p => p
                | ArchivePath.UnsafePath pIss =>
                    fail (Zip.UnsafePath pIss, SOME nm, "unsafe archive member path rejected: " ^ nm)
              val segs = ArchivePath.splitSegments clean
            in
              case #kind e of
                ZipFormat.Directory =>
                  let val (_, created) = mkdirsSafe (rootReal, segs, nm)
                  in dirsCreated := !dirsCreated + created end
              | ZipFormat.OtherKind _ =>
                  fail (Zip.IoError, SOME nm, "refusing to extract special file entry: " ^ nm)
              | ZipFormat.Symlink =>
                  (case #symlinks opts of
                     SymlinkReject =>
                       fail (Zip.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                             "symlink extraction rejected by policy: " ^ nm)
                   | SymlinkIgnore => entriesSkipped := !entriesSkipped + 1
                   | SymlinkExtractSafe =>
                       let
                         val () =
                           if IntInf.> (#uncompressedSize e, IntInf.fromInt 4096) then
                             fail (Zip.OutputLimitExceeded, SOME nm,
                                   "symlink target exceeds 4096-byte safety cap: " ^ nm)
                           else ()
                         val target =
                           case #password opts of
                             NONE => Zip.readEntryText (archive, e)
                           | SOME pw => Byte.bytesToString (Zip.readEntryWithPassword (archive, e, pw))
                         val () =
                           if String.size target > 4096 then
                             fail (Zip.OutputLimitExceeded, SOME nm,
                                   "symlink target exceeds 4096-byte safety cap: " ^ nm)
                           else checkTotalQuota (String.size target, nm)
                         val res =
                           ArchiveFs.createSymlinkSafe {
                             rootReal = rootReal,
                             entrySegments = segs,
                             targetRaw = target,
                             overwrite = #overwrite opts,
                             onError = fn err =>
                               case err of
                                 ArchiveFs.UnsafeLinkTarget t =>
                                   fail (Zip.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                                         "symlink target escapes extraction root: " ^ t)
                               | ArchiveFs.SymlinkFsError fe => mapFsError nm fe
                               | ArchiveFs.SymlinkExistingError ee => mapExistingError nm ee
                           }
                       in
                         dirsCreated := !dirsCreated + #dirsCreated res;
                         if #created res then symlinksCreated := !symlinksCreated + 1
                         else entriesSkipped := !entriesSkipped + 1
                       end)
              | ZipFormat.File =>
                  if String.isSuffix "/" clean then
                    if #uncompressedSize e = IntInf.fromInt 0 then
                      let val (_, created) = mkdirsSafe (rootReal, segs, nm)
                      in dirsCreated := !dirsCreated + created end
                    else
                      fail (Zip.UnsafePath ArchivePath.TrailingDotOrSpace, SOME nm,
                            "non-empty file entry has trailing directory separator: " ^ nm)
                  else
                    let
                      val () =
                        if null segs then fail (Zip.UnsafePath ArchivePath.EmptyPath, SOME nm, "empty file path") else ()
                      val () =
                        case #maxEntryUncompressed lims of
                          SOME m =>
                            if IntInf.> (#uncompressedSize e, m) then
                              fail (Zip.OutputLimitExceeded, SOME nm,
                                    "entry uncompressed size exceeds maxEntryUncompressed limit")
                            else ()
                        | NONE => ()
                      val modeOpt = if #restorePermissions opts then #unixMode e else NONE
                      val mtimeOpt = if #restoreTimestamps opts then SOME (Zip.effectiveUtcTime e) else NONE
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
                                in
                                  (case #maxEntryUncompressed lims of
                                     SOME m =>
                                       if IntInf.> (nextEntry, m) then
                                         fail (Zip.OutputLimitExceeded, SOME nm,
                                               "extracted entry bytes exceed maxEntryUncompressed")
                                       else ()
                                   | NONE => ());
                                  checkTotalQuota (n, nm);
                                  ByteSink.writeSlice (sink, sl);
                                  writtenThis := nextEntry
                                end
                              val () =
                                case #password opts of
                                  NONE => Zip.streamEntry (archive, e, emit)
                                | SOME pw => Zip.streamEntryWithPassword (archive, e, pw, emit)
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

      val () = List.app extractOne (Zip.entries archive)
    in
      {filesExtracted = !filesExtracted,
       dirsCreated = !dirsCreated,
       symlinksCreated = !symlinksCreated,
       hardlinksCreated = 0,
       entriesSkipped = !entriesSkipped,
       bytesWritten = !bytesWritten}
    end

  fun extractFileToDir (opts : extract_options) {zipPath, destDir} : extract_report =
    Zip.withArchiveWith (#readOptions opts) zipPath (fn arch =>
      extractToDir opts {archive = arch, destDir = destDir})

  fun streamFileIntoWriter (w : ZipStream.writer, archiveName : string, diskPath : string,
                            writeOpts : Zip.write_options) : unit =
    let
      val (mtimeOpt, permsOpt) =
        if #reproducible writeOpts then (#fixedTime writeOpts, SOME (0wx01A4 : Word32.word))
        else
          (let val st = ArchiveFs.statMeta diskPath
           in (SOME (#mtime st), SOME (#mode st)) end
           handle _ => (NONE, NONE))
      val hdr : Zip.entry_header = {
        name = archiveName,
        kind = ZipFormat.File,
        method = NONE,
        deflateLevel = NONE,
        mtime = mtimeOpt,
        dosTime = NONE,
        unixMode = permsOpt,
        externalAttrs = NONE,
        comment = "",
        extra = [],
        encryption = NONE
      }
      val ew = ZipStream.beginEntry w hdr
      val _ =
        ArchiveFs.streamDiskFile {
          path = diskPath,
          chunkSize = 65536,
          onChunk = fn sl => ZipStream.writeChunk (ew, sl)
        }
        handle ex => fail (Zip.IoError, SOME archiveName, exnMessage ex)
    in
      ZipStream.endEntry ew
    end

  fun packDir (opts : pack_options) {sourceDir, outZipPath} : unit =
    let
      val items =
        ArchiveFs.walkDirSorted {
          rootDir = sourceDir,
          symlinks = #symlinks opts,
          includeEmptyDirs = #includeEmptyDirs opts,
          filter = #filter opts
        }
    in
      FileIo.withAtomicFile outZipPath (fn sink =>
        let
          val w = ZipStream.newWriter (#writeOptions opts) sink
          fun emitOne it =
            case it of
              ArchiveFs.WalkEmptyDir {relPath, ...} => ZipStream.addDirectory w relPath
            | ArchiveFs.WalkFile {relPath, fullPath} =>
                streamFileIntoWriter (w, relPath, fullPath, #writeOptions opts)
            | ArchiveFs.WalkSymlink {relPath, target, ...} =>
                let
                  val mtime =
                    if #reproducible (#writeOptions opts) then #fixedTime (#writeOptions opts)
                    else NONE
                in
                  ZipStream.addSymlink w {name = relPath, target = target, mtime = mtime}
                end
        in
          List.app emitOne items;
          ZipStream.finishWriter w
        end)
    end

  fun packPaths (opts : pack_options) {items, outZipPath} : unit =
    let
      val ordered =
        if #sortEntries (#writeOptions opts) orelse #reproducible (#writeOptions opts) then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      FileIo.withAtomicFile outZipPath (fn sink =>
        let
          val w = ZipStream.newWriter (#writeOptions opts) sink
          fun emitPair (arcName, diskPath) =
            let
              val isLnk = OS.FileSys.isLink diskPath handle OS.SysErr _ => false
            in
              if isLnk then
                case #symlinks opts of
                  PackSkip => ()
                | PackStoreLink =>
                    let
                      val target = OS.FileSys.readLink diskPath
                      val mtime =
                        if #reproducible (#writeOptions opts) then #fixedTime (#writeOptions opts)
                        else NONE
                    in
                      ZipStream.addSymlink w {name = arcName, target = target, mtime = mtime}
                    end
                | PackFollow =>
                    if (OS.FileSys.isDir diskPath handle OS.SysErr _ => false) then
                      ZipStream.addDirectory w arcName
                    else if OS.FileSys.access (diskPath, []) then
                      streamFileIntoWriter (w, arcName, diskPath, #writeOptions opts)
                    else ()
              else if OS.FileSys.isDir diskPath then
                ZipStream.addDirectory w arcName
              else
                streamFileIntoWriter (w, arcName, diskPath, #writeOptions opts)
            end
        in
          List.app emitPair ordered;
          ZipStream.finishWriter w
        end)
    end
end
