(* Safe filesystem extraction and deterministic directory packing for `lib/lha`
   built over `ArchiveFs` (docs/plans/lib/lha.md, M8).

   Implements: LHA_FS *)
structure LhaFs :> LHA_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  type extract_options = {
    readOptions : Lha.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (Lha.entry -> bool) option
  }

  val defaultExtractOptions : extract_options = {
    readOptions = Lha.defaultReadOptions,
    overwrite = FailIfExists,
    symlinks = SymlinkReject,
    restoreTimestamps = true,
    restorePermissions = true,
    stripSpecialModeBits = true,
    filter = NONE
  }

  type pack_options = {
    writeOptions : Lha.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options = {
    writeOptions = Lha.defaultWriteOptions,
    symlinks = PackFollow,
    includeEmptyDirs = true,
    filter = NONE
  }

  fun fail (kind, entry, msg) =
    raise Lha.LhaError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun mapFsError (entryName : string) (err : ArchiveFs.fs_error) =
    case err of
      ArchiveFs.EscapedRoot p =>
        fail (Lha.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "extracted path escaped destination root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        fail (Lha.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to traverse symlink during extraction: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        fail (Lha.IoError, SOME entryName,
              "non-directory blocks directory creation: " ^ p)

  fun mapExistingError (entryName : string) (err : ArchiveFs.existing_error) =
    case err of
      ArchiveFs.TargetExists p =>
        fail (Lha.IoError, SOME entryName, "target already exists: " ^ p)
    | ArchiveFs.ExistingSymlink p =>
        fail (Lha.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to overwrite existing symlink: " ^ p)
    | ArchiveFs.CannotOverwriteDirectory p =>
        fail (Lha.IoError, SOME entryName, "cannot overwrite directory: " ^ p)

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = mapFsError entryName
    }

  fun extractToDir (opts : extract_options) {archive : Lha.archive, destDir : string} : extract_report =
    let
      val rootReal =
        ArchiveFs.ensureDestRoot destDir
        handle ex => fail (Lha.IoError, NONE, exnMessage ex)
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
                fail (Lha.OutputLimitExceeded, SOME nm, "extraction total bytes exceed maxTotalUncompressed")
              else bytesWritten := next
          | NONE => bytesWritten := next
        end

      fun applyMeta (destPath : string, e : Lha.entry) =
        (if #restorePermissions opts then
           case #unixMode e of
             SOME m => ArchiveFs.applyUnixMode {path = destPath, mode = m, stripSpecial = #stripSpecialModeBits opts}
           | NONE => ()
         else ();
         if #restoreTimestamps opts then
           ArchiveFs.applyMtime {path = destPath, instant = Lha.effectiveUtcTime e}
         else ())

      fun handleEntry (e : Lha.entry) =
        let
          val allow = case #filter opts of NONE => true | SOME f => f e
        in
          if not allow then entriesSkipped := !entriesSkipped + 1
          else
            let
              val nm = #name e
              val safeNorm =
                case ArchivePath.validateSafePath nm of
                  ArchivePath.SafePath p => p
                | ArchivePath.UnsafePath iss =>
                    fail (Lha.UnsafePath iss, SOME nm, "unsafe LHA entry path: " ^ nm)
              val segs = ArchivePath.splitSegments safeNorm
            in
              case #kind e of
                LhaFormat.Directory =>
                  let val (dirPath, created) = mkdirsSafe (rootReal, segs, nm)
                  in
                    dirsCreated := !dirsCreated + created;
                    if not (null segs) then applyMeta (dirPath, e) else ()
                  end
              | LhaFormat.Symlink tgt =>
                  (case #symlinks opts of
                     SymlinkReject =>
                       fail (Lha.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                             "symlink rejected by LhaFs policy: " ^ nm ^ " -> " ^ tgt)
                   | SymlinkIgnore => entriesSkipped := !entriesSkipped + 1
                   | SymlinkExtractSafe =>
                       let
                         val res =
                           ArchiveFs.createSymlinkSafe {
                             rootReal = rootReal,
                             entrySegments = segs,
                             targetRaw = tgt,
                             overwrite = #overwrite opts,
                             onError = fn err =>
                               case err of
                                 ArchiveFs.UnsafeLinkTarget _ =>
                                   fail (Lha.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                                         "unsafe symlink target escapes root: " ^ nm ^ " -> " ^ tgt)
                               | ArchiveFs.SymlinkFsError fe => mapFsError nm fe
                               | ArchiveFs.SymlinkExistingError ee => mapExistingError nm ee
                           }
                       in
                         dirsCreated := !dirsCreated + #dirsCreated res;
                         if #created res then symlinksCreated := !symlinksCreated + 1
                         else entriesSkipped := !entriesSkipped + 1
                       end)
              | LhaFormat.File =>
                  if null segs then ()
                  else
                    let
                      val () =
                        (ArchiveLimits.checkEntrySize {
                           maxEntryUncompressed = #maxEntryUncompressed lims,
                           size = #uncompressedSize e,
                           onExceeded = fn _ => fail (Lha.OutputLimitExceeded, SOME nm, "LHA entry exceeds maxEntryUncompressed")
                         };
                         ArchiveLimits.checkCompressionRatio {
                           maxRatio = #maxCompressionRatio lims,
                           ratioMinBytes = #ratioMinBytes lims,
                           compressed = #compressedSize e,
                           uncompressed = #uncompressedSize e,
                           onExceeded = fn _ => fail (Lha.RatioLimitExceeded, SOME nm, "LHA compression ratio exceeds limit")
                         })
                      val modeOpt = if #restorePermissions opts then #unixMode e else NONE
                      val mtimeOpt = if #restoreTimestamps opts then SOME (Lha.effectiveUtcTime e) else NONE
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
                                (checkTotalQuota (Word8VectorSlice.length sl, nm);
                                 ByteSink.writeSlice (sink, sl);
                                 writtenThis := IntInf.+ (!writtenThis, IntInf.fromInt (Word8VectorSlice.length sl)))
                              val () = Lha.streamEntry (archive, e, emit)
                            in
                              !writtenThis
                            end,
                          onFsError = mapFsError nm,
                          onExistingError = mapExistingError nm
                        }
                        handle ex as Lha.LhaError _ => raise ex
                             | ex => fail (Lha.IoError, SOME nm, exnMessage ex)
                    in
                      dirsCreated := !dirsCreated + #dirsCreated res;
                      if #extracted res then filesExtracted := !filesExtracted + 1
                      else entriesSkipped := !entriesSkipped + 1
                    end
            end
        end
      val () = List.app handleEntry (Lha.entries archive)
    in
      {filesExtracted = !filesExtracted, dirsCreated = !dirsCreated,
       symlinksCreated = !symlinksCreated, hardlinksCreated = 0,
       entriesSkipped = !entriesSkipped, bytesWritten = !bytesWritten}
    end

  fun extractFileToDir (opts : extract_options) {lhaPath : string, destDir : string} : extract_report =
    Lha.withArchiveWith (#readOptions opts) lhaPath (fn arch =>
      extractToDir opts {archive = arch, destDir = destDir})

  fun statMeta (diskPath : string) : DateTime.instant option * Word32.word option =
    let
      val st = ArchiveFs.statMeta diskPath
    in (SOME (#mtime st), SOME (#mode st)) end
    handle _ => (NONE, NONE)

  fun streamDiskFile (w : LhaStream.writer, archiveName : string, diskPath : string) : unit =
    let
      val (mtOpt, mdOpt) = statMeta diskPath
      val h0 = Lha.makeEntryHeader archiveName
      val eh : Lha.entry_header = {
        name = #name h0, kind = LhaFormat.File, method = NONE, level = NONE,
        mtime = mtOpt, atime = NONE, ctime = NONE, dosTime = NONE,
        unixMode = mdOpt, dosAttrs = NONE, uid = NONE, gid = NONE,
        userName = NONE, groupName = NONE, comment = "", extraHeaders = []
      }
      val ew = LhaStream.beginEntry w eh
      val _ =
        ArchiveFs.streamDiskFile {
          path = diskPath,
          chunkSize = 32768,
          onChunk = fn sl => LhaStream.writeChunk (ew, sl)
        }
        handle ex => fail (Lha.IoError, SOME archiveName, exnMessage ex)
    in
      LhaStream.endEntry ew
    end

  fun packDir (opts : pack_options) {sourceDir : string, outLhaPath : string} : unit =
    let
      val items = ArchiveFs.walkDirSorted {
        rootDir = sourceDir,
        symlinks = #symlinks opts,
        includeEmptyDirs = #includeEmptyDirs opts,
        filter = #filter opts
      }
    in
      FileIo.withAtomicFile outLhaPath (fn sink =>
        let
          val w = LhaStream.newWriter (#writeOptions opts) sink
          val () =
            List.app (fn item =>
              case item of
                ArchiveFs.WalkFile {relPath, fullPath} => streamDiskFile (w, relPath, fullPath)
              | ArchiveFs.WalkEmptyDir {relPath, ...} => LhaStream.addDirectory w relPath
              | ArchiveFs.WalkSymlink {relPath, target, ...} =>
                  LhaStream.addSymlink w {name = relPath, target = target, mtime = NONE}) items
        in
          LhaStream.finishWriter w
        end)
    end

  fun packPaths (opts : pack_options) {items : (string * string) list, outLhaPath : string} : unit =
    let
      val wopts = #writeOptions opts
      val ordered =
        if #sortEntries wopts orelse #reproducible wopts then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      FileIo.withAtomicFile outLhaPath (fn sink =>
        let
          val w = LhaStream.newWriter wopts sink
          val () =
            List.app (fn (archName, diskPath) =>
              if (OS.FileSys.isLink diskPath handle OS.SysErr _ => false) then
                (case #symlinks opts of
                   PackSkip => ()
                 | PackStoreLink =>
                     LhaStream.addSymlink w {name = archName, target = OS.FileSys.readLink diskPath, mtime = NONE}
                 | PackFollow =>
                     if OS.FileSys.isDir diskPath then LhaStream.addDirectory w archName
                     else streamDiskFile (w, archName, diskPath))
              else if OS.FileSys.isDir diskPath then
                LhaStream.addDirectory w archName
              else
                streamDiskFile (w, archName, diskPath)) ordered
        in
          LhaStream.finishWriter w
        end)
    end
end
