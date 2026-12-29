(* Single-pass solid-block-aware safe filesystem extraction and deterministic
   directory packing for `lib/7z` built over `ArchiveFs`
   (docs/plans/lib/7zip.md, M10).

   Implements: SEVEN_ZIP_FS *)
structure SevenZipFs :> SEVEN_ZIP_FS =
struct
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  datatype anti_item_policy = AntiIgnore | AntiReject | AntiDeleteSafe

  type extract_options = {
    readOptions : SevenZip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    antiItems : anti_item_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (SevenZip.entry -> bool) option
  }

  val defaultExtractOptions : extract_options = {
    readOptions = SevenZip.defaultReadOptions,
    overwrite = FailIfExists,
    symlinks = SymlinkReject,
    antiItems = AntiIgnore,
    restoreTimestamps = true,
    restorePermissions = true,
    stripSpecialModeBits = true,
    filter = NONE
  }

  type pack_options = {
    writeOptions : SevenZip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options = {
    writeOptions = SevenZip.defaultWriteOptions,
    symlinks = PackFollow,
    includeEmptyDirs = true,
    filter = NONE
  }

  fun fail (kind, entry, msg) =
    raise SevenZip.SevenZipError {kind = kind, entry = entry, offset = NONE, message = msg}

  fun mapFsError (entryName : string) (err : ArchiveFs.fs_error) =
    case err of
      ArchiveFs.EscapedRoot p =>
        fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "extracted path escaped destination root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to traverse symlink during extraction: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        fail (SevenZip.IoError, SOME entryName,
              "non-directory blocks directory creation: " ^ p)

  fun mapExistingError (entryName : string) (err : ArchiveFs.existing_error) =
    case err of
      ArchiveFs.TargetExists p =>
        fail (SevenZip.IoError, SOME entryName, "target already exists: " ^ p)
    | ArchiveFs.ExistingSymlink p =>
        fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "refusing to overwrite existing symlink: " ^ p)
    | ArchiveFs.CannotOverwriteDirectory p =>
        fail (SevenZip.IoError, SOME entryName, "cannot overwrite directory: " ^ p)

  fun mapSymlinkError (entryName : string) (err : ArchiveFs.symlink_error) =
    case err of
      ArchiveFs.UnsafeLinkTarget tgt =>
        fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
              "unsafe symlink target escapes root: " ^ entryName ^ " -> " ^ tgt)
    | ArchiveFs.SymlinkFsError fe => mapFsError entryName fe
    | ArchiveFs.SymlinkExistingError ee => mapExistingError entryName ee

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = mapFsError entryName
    }

  fun walkExistingParentSafe (rootReal : string, parentSegs : string list, entryName : string) : string option =
    let
      fun step ([], cur) = SOME cur
        | step (seg :: rest, cur) =
            let val next = OS.Path.concat (cur, seg)
            in
              if not (ArchiveFs.pathExists next) then NONE
              else if (OS.FileSys.isLink next handle OS.SysErr _ => false) then
                fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
                      "refusing to traverse symlink during anti-item delete: " ^ next)
              else if (OS.FileSys.isDir next handle OS.SysErr _ => false) then
                let val canon = OS.FileSys.fullPath next handle OS.SysErr _ => ""
                in
                  if ArchiveFs.isContained {rootReal = rootReal, canonicalPath = canon} then
                    step (rest, next)
                  else
                    fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME entryName,
                          "anti-item path escaped destination root: " ^ next)
                end
              else NONE
            end
    in step (parentSegs, rootReal) end

  fun extractToDir (opts : extract_options) {archive : SevenZip.archive, destDir : string} : extract_report =
    let
      val rootReal =
        ArchiveFs.ensureDestRoot destDir
        handle ex => fail (SevenZip.IoError, NONE, exnMessage ex)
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
              if IntInf.> (next, m) then fail (SevenZip.OutputLimitExceeded, SOME nm, "extraction total exceeds maxTotalUncompressed")
              else bytesWritten := next
          | NONE => bytesWritten := next
        end

      fun checkExisting (destPath : string, nm : string) : bool =
        case ArchiveFs.checkExisting {
               overwrite = #overwrite opts,
               targetPath = destPath,
               onError = mapExistingError nm
             } of
          ArchiveFs.Proceed => false
        | ArchiveFs.Skip => true

      fun applyMeta (destPath : string, e : SevenZip.entry) =
        (if #restorePermissions opts then
           case #posixMode e of
             SOME m => ArchiveFs.applyUnixMode {path = destPath, mode = m, stripSpecial = #stripSpecialModeBits opts}
           | NONE => ()
         else ();
         if #restoreTimestamps opts then
           case #mtime e of
             SOME t => ArchiveFs.applyMtime {path = destPath, instant = t}
           | NONE => ()
         else ())

      val pred = fn e =>
        case #filter opts of
          NONE => true
        | SOME f => if f e then true else (entriesSkipped := !entriesSkipped + 1; false)

      val () = SevenZip.streamAll (archive, pred, fn e =>
        let
          val nm = #name e
          val safeNorm =
            case ArchivePath.validateSafePath nm of
              ArchivePath.SafePath p => p
            | ArchivePath.UnsafePath iss =>
                fail (SevenZip.UnsafePath iss, SOME nm, "unsafe 7z entry path: " ^ nm)
          val segs = ArchivePath.splitSegments safeNorm
        in
          case #kind e of
            SevenZipFormat.Directory =>
              let val (dirPath, created) = mkdirsSafe (rootReal, segs, nm)
              in
                dirsCreated := !dirsCreated + created;
                if not (null segs) then applyMeta (dirPath, e) else ();
                fn _ => ()
              end
          | SevenZipFormat.AntiItem =>
              (case #antiItems opts of
                 AntiIgnore => (entriesSkipped := !entriesSkipped + 1; fn _ => ())
               | AntiReject =>
                   fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                         "7z anti-item rejected by policy: " ^ nm)
               | AntiDeleteSafe =>
                   let
                     val (parentSegs, leaf) = ArchiveFs.splitParentAndLeaf segs
                     val () =
                       if leaf = "" then ()
                       else
                         case walkExistingParentSafe (rootReal, parentSegs, nm) of
                           NONE => ()
                         | SOME parentDir =>
                             let val tgt = OS.Path.concat (parentDir, leaf)
                             in
                               if ArchiveFs.pathExists tgt then
                                 if (OS.FileSys.isLink tgt handle OS.SysErr _ => false) then
                                   (OS.FileSys.remove tgt handle _ => ())
                                 else if (OS.FileSys.isDir tgt handle OS.SysErr _ => false) then
                                   (OS.FileSys.rmDir tgt handle _ => ())
                                 else (OS.FileSys.remove tgt handle _ => ())
                               else ()
                             end
                   in fn _ => () end)
          | SevenZipFormat.Symlink =>
              (case #symlinks opts of
                 SymlinkReject =>
                   fail (SevenZip.UnsafePath ArchivePath.ParentTraversal, SOME nm,
                         "symlink rejected by SevenZipFs policy: " ^ nm)
               | SymlinkIgnore => (entriesSkipped := !entriesSkipped + 1; fn _ => ())
               | SymlinkExtractSafe =>
                   let
                     val () =
                       if IntInf.> (#size e, IntInf.fromInt 4096) then
                         fail (SevenZip.OutputLimitExceeded, SOME nm, "symlink target exceeds 4096 bytes")
                       else ()
                     val buf = ByteBuf.new 128
                     val rem = ref (#size e)
                     fun finalizeLink () =
                       let
                         val rawTgt = ByteBuf.toVector buf
                         val tgt =
                           Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Strict, rawTgt)
                           handle Encoding.EncodingError {message, ...} =>
                             fail (SevenZip.CorruptHeader, SOME nm, "invalid UTF-8 symlink target: " ^ message)
                         val res = ArchiveFs.createSymlinkSafe {
                           rootReal = rootReal,
                           entrySegments = segs,
                           targetRaw = tgt,
                           overwrite = #overwrite opts,
                           onError = mapSymlinkError nm
                         }
                       in
                         dirsCreated := !dirsCreated + #dirsCreated res;
                         if #created res then symlinksCreated := !symlinksCreated + 1
                         else entriesSkipped := !entriesSkipped + 1
                       end
                   in
                     if IntInf.<= (!rem, IntInf.fromInt 0) then (finalizeLink (); fn _ => ())
                     else
                       fn sl =>
                         (checkTotalQuota (Word8VectorSlice.length sl, nm);
                          if ByteBuf.length buf + Word8VectorSlice.length sl > 4096 then
                            fail (SevenZip.OutputLimitExceeded, SOME nm, "symlink target exceeds 4096 bytes")
                          else ();
                          ByteBuf.pushSlice (buf, sl);
                          rem := IntInf.- (!rem, IntInf.fromInt (Word8VectorSlice.length sl));
                          if IntInf.<= (!rem, IntInf.fromInt 0) then finalizeLink () else ())
                   end)
          | SevenZipFormat.File =>
              let
                val () =
                  case #maxEntryUncompressed lims of
                    SOME cap =>
                      if IntInf.> (#size e, cap) then
                        fail (SevenZip.OutputLimitExceeded, SOME nm, "7z entry exceeds maxEntryUncompressed")
                      else ()
                  | NONE => ()
                val (parentSegs, leaf) = ArchiveFs.splitParentAndLeaf segs
                val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                val () = dirsCreated := !dirsCreated + created
                val destPath = OS.Path.concat (parentDir, leaf)
              in
                if leaf = "" then (fn _ => ())
                else if checkExisting (destPath, nm) then (entriesSkipped := !entriesSkipped + 1; fn _ => ())
                else
                  let
                    val out = ByteSink.toFile destPath handle ex => fail (SevenZip.IoError, SOME nm, exnMessage ex)
                    val rem = ref (#size e)
                    val closed = ref false
                    fun finishFile () =
                      if !closed then ()
                      else
                        (closed := true;
                         ByteSink.close out;
                         applyMeta (destPath, e);
                         filesExtracted := !filesExtracted + 1)
                  in
                    if IntInf.<= (!rem, IntInf.fromInt 0) then (finishFile (); fn _ => ())
                    else
                      fn sl =>
                        ((checkTotalQuota (Word8VectorSlice.length sl, nm);
                          ByteSink.writeSlice (out, sl);
                          rem := IntInf.- (!rem, IntInf.fromInt (Word8VectorSlice.length sl));
                          if IntInf.<= (!rem, IntInf.fromInt 0) then finishFile () else ())
                         handle ex as SevenZip.SevenZipError _ =>
                           (if not (!closed) then (closed := true; ByteSink.close out handle _ => (); OS.FileSys.remove destPath handle _ => ()) else ();
                            raise ex)
                              | ex =>
                           (if not (!closed) then (closed := true; ByteSink.close out handle _ => (); OS.FileSys.remove destPath handle _ => ()) else ();
                            fail (SevenZip.IoError, SOME nm, exnMessage ex)))
                  end
              end
        end)
    in
      {filesExtracted = !filesExtracted, dirsCreated = !dirsCreated,
       symlinksCreated = !symlinksCreated, hardlinksCreated = 0,
       entriesSkipped = !entriesSkipped, bytesWritten = !bytesWritten}
    end

  fun extractFileToDir (opts : extract_options) {path : string, destDir : string} : extract_report =
    SevenZip.withArchiveWith (#readOptions opts) path (fn arch =>
      extractToDir opts {archive = arch, destDir = destDir})

  fun statMeta (diskPath : string) : DateTime.instant option * Word32.word option =
    let
      val st = ArchiveFs.statMeta diskPath
    in (SOME (#mtime st), SOME (Word32.orb (0wx8000, #mode st))) end
    handle _ => (NONE, NONE)

  fun streamDiskFile (w : SevenZipStream.writer, archiveName : string, diskPath : string) : unit =
    let
      val (mtOpt, pmOpt) = statMeta diskPath
      val eh : SevenZip.entry_header = {
        name = archiveName, kind = SevenZipFormat.File,
        ctime = NONE, atime = NONE, mtime = mtOpt,
        winAttrs = SOME 0wx20, posixMode = pmOpt
      }
      val ew = SevenZipStream.beginEntry w eh
    in
      (ignore (ArchiveFs.streamDiskFile {
         path = diskPath, chunkSize = 32768,
         onChunk = fn sl => SevenZipStream.writeChunk (ew, sl)
       });
       SevenZipStream.endEntry ew)
      handle ex => fail (SevenZip.IoError, SOME archiveName, exnMessage ex)
    end

  fun packDir (opts : pack_options) {sourceDir : string, outPath : string} : unit =
    let
      val items = ArchiveFs.walkDirSorted {
        rootDir = sourceDir, symlinks = #symlinks opts,
        includeEmptyDirs = #includeEmptyDirs opts, filter = #filter opts
      }
    in
      FileIo.withAtomicFile outPath (fn sink =>
        let
          val w = SevenZipStream.newWriter (#writeOptions opts) sink
          val () =
            List.app (fn item =>
              case item of
                ArchiveFs.WalkFile {relPath, fullPath} => streamDiskFile (w, relPath, fullPath)
              | ArchiveFs.WalkEmptyDir {relPath, ...} => SevenZipStream.addDirectory w relPath
              | ArchiveFs.WalkSymlink {relPath, target, ...} =>
                  SevenZipStream.addSymlink w {name = relPath, target = target, mtime = NONE}) items
        in
          SevenZipStream.finishWriter w
        end)
    end

  fun packPaths (opts : pack_options) {items : (string * string) list, outPath : string} : unit =
    let
      val wopts = #writeOptions opts
      val ordered =
        if #sortEntries wopts orelse #reproducible wopts then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      FileIo.withAtomicFile outPath (fn sink =>
        let
          val w = SevenZipStream.newWriter wopts sink
          val () =
            List.app (fn (archName, diskPath) =>
              if (OS.FileSys.isLink diskPath handle OS.SysErr _ => false) then
                (case #symlinks opts of
                   PackSkip => ()
                 | PackStoreLink =>
                     SevenZipStream.addSymlink w {name = archName, target = OS.FileSys.readLink diskPath, mtime = NONE}
                 | PackFollow =>
                     if OS.FileSys.isDir diskPath then SevenZipStream.addDirectory w archName
                     else streamDiskFile (w, archName, diskPath))
              else if OS.FileSys.isDir diskPath then SevenZipStream.addDirectory w archName
              else streamDiskFile (w, archName, diskPath)) ordered
        in
          SevenZipStream.finishWriter w
        end)
    end
end
