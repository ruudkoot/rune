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
        fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME entryName,
              "extracted path escaped destination root: " ^ p)
    | ArchiveFs.SymlinkTraversal p =>
        fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME entryName,
              "refusing to traverse symlink during extraction: " ^ p)
    | ArchiveFs.BlockedByFile p =>
        fail (SevenZip.IoError, SOME entryName,
              "non-directory blocks directory creation: " ^ p)

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = mapFsError entryName
    }

  fun extractToDir (opts : extract_options) {archive : SevenZip.archive, destDir : string} : extract_report =
    let
      val rootReal = ArchiveFs.ensureDestRoot destDir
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
               onError = fn err =>
                 case err of
                   ArchiveFs.TargetExists p =>
                     fail (SevenZip.IoError, SOME nm, "target already exists: " ^ p)
                 | ArchiveFs.ExistingSymlink p =>
                     fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME nm,
                           "refusing to overwrite existing symlink: " ^ p)
                 | ArchiveFs.CannotOverwriteDirectory p =>
                     fail (SevenZip.IoError, SOME nm, "cannot overwrite directory: " ^ p)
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
            case SevenZipFormat.validateSafePath nm of
              SevenZipFormat.SafePath p => p
            | SevenZipFormat.UnsafePath iss =>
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
                   fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME nm,
                         "7z anti-item rejected by policy: " ^ nm)
               | AntiDeleteSafe =>
                   let
                     val (parentSegs, leaf) = ArchiveFs.splitParentAndLeaf segs
                     val (parentDir, _) = mkdirsSafe (rootReal, parentSegs, nm)
                     val tgt = OS.Path.concat (parentDir, leaf)
                     val () =
                       if leaf <> "" andalso ArchiveFs.pathExists tgt then
                         if OS.FileSys.isDir tgt andalso not (OS.FileSys.isLink tgt) then
                           (OS.FileSys.rmDir tgt handle _ => ())
                         else (OS.FileSys.remove tgt handle _ => ())
                       else ()
                   in fn _ => () end)
          | SevenZipFormat.Symlink =>
              (case #symlinks opts of
                 SymlinkReject =>
                   fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME nm,
                         "symlink rejected by SevenZipFs policy: " ^ nm)
               | SymlinkIgnore => (entriesSkipped := !entriesSkipped + 1; fn _ => ())
               | SymlinkExtractSafe =>
                   let
                     val buf = ByteBuf.new 128
                     val rem = ref (#size e)
                     fun finalizeLink () =
                       let
                         val tgt = Byte.bytesToString (ByteBuf.toVector buf)
                         val () =
                           if not (SevenZipFormat.isSafeRelativeSymlinkTarget {entryPath = safeNorm, linkTarget = tgt}) then
                             fail (SevenZip.UnsafePath SevenZipFormat.ParentTraversal, SOME nm,
                                   "unsafe symlink target escapes root: " ^ nm ^ " -> " ^ tgt)
                           else ()
                         val (parentSegs, leaf) = ArchiveFs.splitParentAndLeaf segs
                         val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                         val () = dirsCreated := !dirsCreated + created
                         val destPath = OS.Path.concat (parentDir, leaf)
                       in
                         if checkExisting (destPath, nm) then entriesSkipped := !entriesSkipped + 1
                         else
                           (Posix.FileSys.symlink {old = tgt, new = destPath};
                            symlinksCreated := !symlinksCreated + 1)
                       end
                   in
                     if IntInf.<= (!rem, IntInf.fromInt 0) then (finalizeLink (); fn _ => ())
                     else
                       fn sl =>
                         (ByteBuf.pushSlice (buf, sl);
                          rem := IntInf.- (!rem, IntInf.fromInt (Word8VectorSlice.length sl));
                          if IntInf.<= (!rem, IntInf.fromInt 0) then finalizeLink () else ())
                   end)
          | SevenZipFormat.File =>
              let
                val (parentSegs, leaf) = ArchiveFs.splitParentAndLeaf segs
                val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                val () = dirsCreated := !dirsCreated + created
                val destPath = OS.Path.concat (parentDir, leaf)
              in
                if leaf = "" then (fn _ => ())
                else if checkExisting (destPath, nm) then (entriesSkipped := !entriesSkipped + 1; fn _ => ())
                else
                  let
                    val out = BinIO.openOut destPath
                    val rem = ref (#size e)
                    val closed = ref false
                    fun finishFile () =
                      if !closed then ()
                      else
                        (closed := true;
                         BinIO.closeOut out;
                         applyMeta (destPath, e);
                         filesExtracted := !filesExtracted + 1)
                  in
                    if IntInf.<= (!rem, IntInf.fromInt 0) then (finishFile (); fn _ => ())
                    else
                      fn sl =>
                        ((checkTotalQuota (Word8VectorSlice.length sl, nm);
                          BinIO.output (out, Word8VectorSlice.vector sl);
                          rem := IntInf.- (!rem, IntInf.fromInt (Word8VectorSlice.length sl));
                          if IntInf.<= (!rem, IntInf.fromInt 0) then finishFile () else ())
                         handle ex =>
                           (if not (!closed) then (closed := true; BinIO.closeOut out handle _ => (); OS.FileSys.remove destPath handle _ => ()) else ();
                            raise ex))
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
      val st = Posix.FileSys.stat diskPath
      val mt = DateTime.instantFromEpochSeconds (Time.toSeconds (Posix.FileSys.ST.mtime st), 0)
      val md = ArchiveFs.posixModeToWord32 st
    in (SOME mt, SOME (Word32.orb (0wx8000, md))) end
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
      val ins = BinIO.openIn diskPath handle ex => fail (SevenZip.IoError, SOME archiveName, exnMessage ex)
      fun loop () =
        let val chunk = BinIO.inputN (ins, 32768)
        in if Word8Vector.length chunk = 0 then () else (SevenZipStream.writeChunk (ew, Word8VectorSlice.full chunk); loop ()) end
    in
      (loop (); BinIO.closeIn ins; SevenZipStream.endEntry ew)
      handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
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
              if OS.FileSys.isLink diskPath andalso #symlinks opts = PackStoreLink then
                SevenZipStream.addSymlink w {name = archName, target = OS.FileSys.readLink diskPath, mtime = NONE}
              else if OS.FileSys.isDir diskPath then SevenZipStream.addDirectory w archName
              else streamDiskFile (w, archName, diskPath)) ordered
        in
          SevenZipStream.finishWriter w
        end)
    end
end
