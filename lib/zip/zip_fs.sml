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

  val pathExists = ArchiveFs.pathExists

  fun mkdirsSafe (rootReal : string, relSegments : string list, entryName : string) : string * int =
    ArchiveFs.mkdirsSafe {
      rootReal = rootReal,
      relSegments = relSegments,
      onError = fn err =>
        case err of
          ArchiveFs.EscapedRoot p =>
            fail (Zip.UnsafePath ZipFormat.ParentTraversal, SOME entryName,
                  "extracted path escaped destination root: " ^ p)
        | ArchiveFs.SymlinkTraversal p =>
            fail (Zip.UnsafePath ZipFormat.ParentTraversal, SOME entryName,
                  "refusing to traverse symlink during extraction: " ^ p)
        | ArchiveFs.BlockedByFile p =>
            fail (Zip.IoError, SOME entryName,
                  "non-directory blocks directory creation: " ^ p)
    }

  fun modeBitsToPosix (m : Word32.word, stripSpecial : bool) =
    ArchiveFs.modeBitsToPosix {mode = m, stripSpecial = stripSpecial}

  val posixModeToWord32 = ArchiveFs.posixModeToWord32

  fun extractToDir (opts : extract_options) {archive, destDir} : extract_report =
    let
      val () =
        if not (pathExists destDir) then OS.FileSys.mkDir destDir else ()
      val rootReal = OS.FileSys.fullPath destDir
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
                case ZipFormat.validateSafePath nm of
                  ZipFormat.SafePath p => p
                | ZipFormat.UnsafePath pIss =>
                    fail (Zip.UnsafePath pIss, SOME nm, "unsafe archive member path rejected: " ^ nm)
              val segs = List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") clean)
            in
              case #kind e of
                ZipFormat.Directory =>
                  let val (_, created) = mkdirsSafe (rootReal, segs, nm)
                  in dirsCreated := !dirsCreated + created end
              | ZipFormat.Symlink =>
                  (case #symlinks opts of
                     SymlinkReject =>
                       fail (Zip.UnsafePath ZipFormat.ParentTraversal, SOME nm,
                             "symlink extraction rejected by policy: " ^ nm)
                   | SymlinkIgnore => entriesSkipped := !entriesSkipped + 1
                   | SymlinkExtractSafe =>
                       let
                         val target =
                           case #password opts of
                             NONE => Zip.readEntryText (archive, e)
                           | SOME pw => Byte.bytesToString (Zip.readEntryWithPassword (archive, e, pw))
                         val () =
                           if not (ZipFormat.isSafeRelativeSymlinkTarget {entryPath = clean, linkTarget = target}) then
                             fail (Zip.UnsafePath ZipFormat.ParentTraversal, SOME nm,
                                   "symlink target escapes extraction root: " ^ target)
                           else ()
                         val (parentSegs, leaf) =
                           case List.rev segs of
                             l :: pRev => (List.rev pRev, l)
                           | [] => fail (Zip.UnsafePath ZipFormat.EmptyPath, SOME nm, "empty symlink path")
                         val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                         val () = dirsCreated := !dirsCreated + created
                         val destPath = OS.Path.concat (parentDir, leaf)
                         val skip =
                           if pathExists destPath then
                             case #overwrite opts of
                               FailIfExists => fail (Zip.IoError, SOME nm, "target already exists: " ^ destPath)
                             | SkipExisting => true
                             | Overwrite => (OS.FileSys.remove destPath; false)
                           else false
                       in
                         if skip then entriesSkipped := !entriesSkipped + 1
                         else
                           (Posix.FileSys.symlink {old = target, new = destPath};
                            symlinksCreated := !symlinksCreated + 1)
                       end)
              | _ =>
                  let
                    val (parentSegs, leaf) =
                      case List.rev segs of
                        l :: pRev => (List.rev pRev, l)
                      | [] => fail (Zip.UnsafePath ZipFormat.EmptyPath, SOME nm, "empty file path")
                    val (parentDir, created) = mkdirsSafe (rootReal, parentSegs, nm)
                    val () = dirsCreated := !dirsCreated + created
                    val destPath = OS.Path.concat (parentDir, leaf)
                    val skip =
                      if pathExists destPath then
                        if OS.FileSys.isLink destPath then
                          case #overwrite opts of
                            Overwrite => (OS.FileSys.remove destPath; false)
                          | SkipExisting => true
                          | FailIfExists =>
                              fail (Zip.UnsafePath ZipFormat.ParentTraversal, SOME nm,
                                    "refusing to overwrite existing symlink: " ^ destPath)
                        else
                          case #overwrite opts of
                            FailIfExists => fail (Zip.IoError, SOME nm, "target already exists: " ^ destPath)
                          | SkipExisting => true
                          | Overwrite => false
                      else false
                  in
                    if skip then entriesSkipped := !entriesSkipped + 1
                    else
                      let
                        val out = BinIO.openOut destPath
                          handle ex => fail (Zip.IoError, SOME nm, exnMessage ex)
                        fun emit sl =
                          (checkTotalQuota (Word8VectorSlice.length sl, nm);
                           BinIO.output (out, Word8VectorSlice.vector sl))
                        val () =
                          ((case #password opts of
                              NONE => Zip.streamEntry (archive, e, emit)
                            | SOME pw => Zip.streamEntryWithPassword (archive, e, pw, emit));
                           BinIO.closeOut out)
                          handle ex =>
                            (BinIO.closeOut out;
                             (OS.FileSys.remove destPath handle _ => ());
                             raise ex)
                        val () =
                          if #restorePermissions opts then
                            (case #unixMode e of
                               SOME m =>
                                 (Posix.FileSys.chmod (destPath, modeBitsToPosix (m, #stripSpecialModeBits opts))
                                  handle _ => ())
                             | NONE => ())
                          else ()
                        val () =
                          if #restoreTimestamps opts then
                            (OS.FileSys.setTime (destPath, SOME (DateTime.instantToBasisTime (Zip.effectiveUtcTime e)))
                             handle _ => ())
                          else ()
                      in
                        filesExtracted := !filesExtracted + 1
                      end
                  end
            end
        end

      val () = List.app extractOne (Zip.entries archive)
    in
      {filesExtracted = !filesExtracted,
       dirsCreated = !dirsCreated,
       symlinksCreated = !symlinksCreated,
       entriesSkipped = !entriesSkipped,
       bytesWritten = !bytesWritten}
    end

  fun extractFileToDir (opts : extract_options) {zipPath, destDir} : extract_report =
    Zip.withArchiveWith (#readOptions opts) zipPath (fn arch =>
      extractToDir opts {archive = arch, destDir = destDir})

  fun streamFileIntoWriter (w : ZipStream.writer, archiveName : string, diskPath : string,
                            writeOpts : Zip.write_options) : unit =
    let
      val mtimeOpt =
        if #reproducible writeOpts then #fixedTime writeOpts
        else SOME (DateTime.instantFromBasisTime (OS.FileSys.modTime diskPath))
             handle _ => NONE
      val permsOpt =
        if #reproducible writeOpts then SOME (0wx01A4 : Word32.word)
        else (SOME (posixModeToWord32 (Posix.FileSys.stat diskPath)) handle _ => NONE)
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
      val ins = BinIO.openIn diskPath
        handle ex => fail (Zip.IoError, SOME archiveName, exnMessage ex)
      val ew = ZipStream.beginEntry w hdr
      fun pump () =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then ()
          else (ZipStream.writeChunk (ew, Word8VectorSlice.full chunk); pump ())
        end
    in
      (pump (); BinIO.closeIn ins; ZipStream.endEntry ew)
      handle ex => (BinIO.closeIn ins; raise ex)
    end

  fun packDir (opts : pack_options) {sourceDir, outZipPath} : unit =
    let
      val w = ZipStream.writeToFile (#writeOptions opts) outZipPath
      val items =
        ArchiveFs.walkDirSorted {
          rootDir = sourceDir,
          symlinks = #symlinks opts,
          includeEmptyDirs = #includeEmptyDirs opts,
          filter = #filter opts
        }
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
      (List.app emitOne items; ZipStream.finishWriter w)
      handle ex => (ZipStream.finishWriter w handle _ => (); raise ex)
    end

  fun packPaths (opts : pack_options) {items, outZipPath} : unit =
    let
      val w = ZipStream.writeToFile (#writeOptions opts) outZipPath
      val ordered =
        if #sortEntries (#writeOptions opts) orelse #reproducible (#writeOptions opts) then
          ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) items
        else items
    in
      (List.app (fn (arcName, diskPath) =>
         if OS.FileSys.isDir diskPath then ZipStream.addDirectory w arcName
         else streamFileIntoWriter (w, arcName, diskPath, #writeOptions opts)) ordered;
       ZipStream.finishWriter w)
      handle ex => (ZipStream.finishWriter w handle _ => (); raise ex)
    end
end
