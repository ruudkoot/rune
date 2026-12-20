(* Safe filesystem extraction and deterministic directory traversal primitives.

   Implements: ARCHIVE_FS *)
structure ArchiveFs :> ARCHIVE_FS =
struct
  datatype overwrite_policy =
      FailIfExists
    | Overwrite
    | SkipExisting

  datatype symlink_extract_policy =
      SymlinkReject
    | SymlinkIgnore
    | SymlinkExtractSafe

  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  datatype special_file_policy =
      SpecialReject
    | SpecialIgnore

  datatype symlink_pack_policy =
      PackFollow
    | PackStoreLink
    | PackSkip

  datatype issue_severity =
      SeverityError
    | SeverityWarning

  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    hardlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  datatype fs_error =
      EscapedRoot of string
    | SymlinkTraversal of string
    | BlockedByFile of string

  datatype existing_error =
      TargetExists of string
    | ExistingSymlink of string
    | CannotOverwriteDirectory of string

  datatype existing_action =
      Proceed
    | Skip

  datatype hardlink_error =
      UnsafeTargetPath of ArchivePath.path_issue * string
    | MissingTarget of string
    | SymlinkTarget of string
    | DirectoryTarget of string
    | EscapedTarget of string
    | HardlinkFsError of fs_error
    | HardlinkExistingError of existing_error

  datatype symlink_error =
      UnsafeLinkTarget of string
    | SymlinkFsError of fs_error
    | SymlinkExistingError of existing_error

  type stat_meta = {
    size : IntInf.int,
    mode : Word32.word,
    mtime : DateTime.instant,
    isDir : bool,
    isLink : bool
  }

  datatype walk_item =
      WalkFile of {relPath : string, fullPath : string}
    | WalkEmptyDir of {relPath : string, fullPath : string}
    | WalkSymlink of {relPath : string, fullPath : string, target : string}

  fun pathExists (p : string) : bool =
    (OS.FileSys.isLink p; true) handle OS.SysErr _ => OS.FileSys.access (p, [])

  fun isContained {rootReal : string, canonicalPath : string} : bool =
    canonicalPath = rootReal orelse
    (if rootReal = "/" then String.isPrefix "/" canonicalPath
     else String.isPrefix (rootReal ^ "/") canonicalPath)

  fun ensureDestRoot (destDir : string) : string =
    let
      val () = if pathExists destDir then () else OS.FileSys.mkDir destDir
    in
      OS.FileSys.fullPath destDir
    end

  fun splitParentAndLeaf (segs : string list) : string list * string =
    case List.rev segs of
      [] => ([], "")
    | leaf :: parentRev => (List.rev parentRev, leaf)

  fun mkdirsSafe {rootReal : string, relSegments : string list, onError : fs_error -> 'a} : string * int =
    let
      fun verifyContained (p : string) =
        let val canon = OS.FileSys.fullPath p
        in
          if isContained {rootReal = rootReal, canonicalPath = canon} then ()
          else (ignore (onError (EscapedRoot p)); raise Fail ("escaped root: " ^ p))
        end
      fun step ([], cur, created) = (cur, created)
        | step (seg :: rest, cur, created) =
            let val next = OS.Path.concat (cur, seg)
            in
              if pathExists next then
                if OS.FileSys.isLink next then
                  (ignore (onError (SymlinkTraversal next)); raise Fail ("symlink traversal: " ^ next))
                else if OS.FileSys.isDir next then
                  (verifyContained next; step (rest, next, created))
                else
                  (ignore (onError (BlockedByFile next)); raise Fail ("blocked by non-directory: " ^ next))
              else
                (OS.FileSys.mkDir next;
                 verifyContained next;
                 step (rest, next, created + 1))
            end
    in
      step (relSegments, rootReal, 0)
    end

  fun checkExisting {overwrite : overwrite_policy, targetPath : string,
                     onError : existing_error -> 'a} : existing_action =
    if not (pathExists targetPath) then Proceed
    else
      case overwrite of
        SkipExisting => Skip
      | FailIfExists =>
          let
            val isLnk = OS.FileSys.isLink targetPath handle OS.SysErr _ => false
            val err = if isLnk then ExistingSymlink targetPath else TargetExists targetPath
          in
            ignore (onError err);
            raise Fail ("target already exists: " ^ targetPath)
          end
      | Overwrite =>
          let
            val isLnk = OS.FileSys.isLink targetPath handle OS.SysErr _ => false
          in
            if isLnk then (OS.FileSys.remove targetPath; Proceed)
            else if (OS.FileSys.isDir targetPath handle OS.SysErr _ => false) then
              (ignore (onError (CannotOverwriteDirectory targetPath));
               raise Fail ("cannot overwrite directory: " ^ targetPath))
            else (OS.FileSys.remove targetPath; Proceed)
          end

  fun createHardlinkSafe {rootReal : string, entrySegments : string list,
                          targetRaw : string, overwrite : overwrite_policy,
                          onError : hardlink_error -> 'a}
      : {dirsCreated : int, created : bool} =
    let
      val targetClean =
        case ArchivePath.validateSafePath targetRaw of
          ArchivePath.SafePath p => p
        | ArchivePath.UnsafePath iss =>
            (ignore (onError (UnsafeTargetPath (iss, targetRaw)));
             raise Fail ("unsafe hardlink target: " ^ targetRaw))
      val targetSegs = ArchivePath.splitSegments targetClean
      val targetPath =
        List.foldl (fn (seg, acc) => OS.Path.concat (acc, seg)) rootReal targetSegs
      val () =
        if not (pathExists targetPath) then
          (ignore (onError (MissingTarget targetClean));
           raise Fail ("hardlink target does not exist: " ^ targetClean))
        else if (OS.FileSys.isLink targetPath handle OS.SysErr _ => false) then
          (ignore (onError (SymlinkTarget targetClean));
           raise Fail ("refusing hardlink to symlink: " ^ targetClean))
        else if (OS.FileSys.isDir targetPath handle OS.SysErr _ => false) then
          (ignore (onError (DirectoryTarget targetClean));
           raise Fail ("refusing hardlink to directory: " ^ targetClean))
        else
          let val canon = OS.FileSys.fullPath targetPath
          in
            if isContained {rootReal = rootReal, canonicalPath = canon} then ()
            else (ignore (onError (EscapedTarget targetClean));
                  raise Fail ("hardlink target escaped root: " ^ targetClean))
          end
      val (parentSegs, leaf) = splitParentAndLeaf entrySegments
      val (parentDir, dirsCreated) =
        mkdirsSafe {rootReal = rootReal, relSegments = parentSegs,
                    onError = fn fe => onError (HardlinkFsError fe)}
      val destPath = OS.Path.concat (parentDir, leaf)
    in
      case checkExisting {overwrite = overwrite, targetPath = destPath,
                          onError = fn ee => onError (HardlinkExistingError ee)} of
        Skip => {dirsCreated = dirsCreated, created = false}
      | Proceed =>
          (Posix.FileSys.link {old = targetPath, new = destPath};
           {dirsCreated = dirsCreated, created = true})
    end

  fun modeBitsToPosix {mode : Word32.word, stripSpecial : bool} : Posix.FileSys.S.mode =
    let
      val mask = if stripSpecial then 0wx01FF else 0wx0FFF
      val clean = Word32.andb (mode, mask)
      val w = SysWord.fromLarge (Word32.toLarge clean)
      fun bit (b, fl) = if SysWord.andb (w, b) <> 0w0 then [fl] else []
      val flags =
        bit (0wx0100, Posix.FileSys.S.irusr) @
        bit (0wx0080, Posix.FileSys.S.iwusr) @
        bit (0wx0040, Posix.FileSys.S.ixusr) @
        bit (0wx0020, Posix.FileSys.S.irgrp) @
        bit (0wx0010, Posix.FileSys.S.iwgrp) @
        bit (0wx0008, Posix.FileSys.S.ixgrp) @
        bit (0wx0004, Posix.FileSys.S.iroth) @
        bit (0wx0002, Posix.FileSys.S.iwoth) @
        bit (0wx0001, Posix.FileSys.S.ixoth) @
        (if stripSpecial then []
         else bit (0wx0800, Posix.FileSys.S.isuid) @ bit (0wx0400, Posix.FileSys.S.isgid))
    in
      Posix.FileSys.S.flags flags
    end

  fun posixModeToWord32 (st : Posix.FileSys.ST.stat) : Word32.word =
    let
      val m = Posix.FileSys.ST.mode st
      fun has f = Posix.FileSys.S.anySet (f, m)
      fun b (f, v) = if has f then v else 0w0 : Word32.word
    in
      Word32.orb (b (Posix.FileSys.S.irusr, 0wx0100),
      Word32.orb (b (Posix.FileSys.S.iwusr, 0wx0080),
      Word32.orb (b (Posix.FileSys.S.ixusr, 0wx0040),
      Word32.orb (b (Posix.FileSys.S.irgrp, 0wx0020),
      Word32.orb (b (Posix.FileSys.S.iwgrp, 0wx0010),
      Word32.orb (b (Posix.FileSys.S.ixgrp, 0wx0008),
      Word32.orb (b (Posix.FileSys.S.iroth, 0wx0004),
      Word32.orb (b (Posix.FileSys.S.iwoth, 0wx0002),
                  b (Posix.FileSys.S.ixoth, 0wx0001)))))))))
    end

  fun applyUnixMode {path : string, mode : Word32.word, stripSpecial : bool} : unit =
    (Posix.FileSys.chmod (path, modeBitsToPosix {mode = mode, stripSpecial = stripSpecial}))
    handle _ => ()

  fun applyMtime {path : string, instant : DateTime.instant} : unit =
    (OS.FileSys.setTime (path, SOME (DateTime.instantToBasisTime instant)))
    handle _ => ()

  fun statToMeta (st : Posix.FileSys.ST.stat) : stat_meta = {
    size = Position.toLarge (Posix.FileSys.ST.size st),
    mode = posixModeToWord32 st,
    mtime = DateTime.instantFromBasisTime (Posix.FileSys.ST.mtime st),
    isDir = Posix.FileSys.ST.isDir st,
    isLink = Posix.FileSys.ST.isLink st
  }

  fun statMeta (path : string) : stat_meta =
    statToMeta (Posix.FileSys.stat path)

  fun lstatMeta (path : string) : stat_meta =
    statToMeta (Posix.FileSys.lstat path)

  fun createSymlinkSafe {rootReal : string, entrySegments : string list,
                         targetRaw : string, overwrite : overwrite_policy,
                         onError : symlink_error -> 'a}
      : {dirsCreated : int, created : bool} =
    let
      val entryPath = String.concatWith "/" entrySegments
      val () =
        if null entrySegments orelse not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = entryPath, linkTarget = targetRaw}) then
          (ignore (onError (UnsafeLinkTarget targetRaw));
           raise Fail ("unsafe symlink target: " ^ targetRaw))
        else ()
      val (parentSegs, leaf) = splitParentAndLeaf entrySegments
      val (parentDir, dirsCreated) =
        mkdirsSafe {rootReal = rootReal, relSegments = parentSegs,
                    onError = fn fe => onError (SymlinkFsError fe)}
      val destPath = OS.Path.concat (parentDir, leaf)
    in
      case checkExisting {overwrite = overwrite, targetPath = destPath,
                          onError = fn ee => onError (SymlinkExistingError ee)} of
        Skip => {dirsCreated = dirsCreated, created = false}
      | Proceed =>
          (Posix.FileSys.symlink {old = targetRaw, new = destPath};
           {dirsCreated = dirsCreated, created = true})
    end

  fun extractFileSafe {rootReal : string, entrySegments : string list,
                       overwrite : overwrite_policy, mode : Word32.word option,
                       mtime : DateTime.instant option, stripSpecial : bool,
                       writeTo : ByteSink.sink -> IntInf.int,
                       onFsError : fs_error -> 'a,
                       onExistingError : existing_error -> 'b}
      : {dirsCreated : int, extracted : bool, bytesWritten : IntInf.int} =
    let
      val (parentSegs, leaf) = splitParentAndLeaf entrySegments
      val (parentDir, dirsCreated) =
        mkdirsSafe {rootReal = rootReal, relSegments = parentSegs, onError = onFsError}
      val destPath = OS.Path.concat (parentDir, leaf)
    in
      case checkExisting {overwrite = overwrite, targetPath = destPath, onError = onExistingError} of
        Skip => {dirsCreated = dirsCreated, extracted = false, bytesWritten = IntInf.fromInt 0}
      | Proceed =>
          let
            val sink = ByteSink.toFile destPath
            val bytes =
              (writeTo sink before (ByteSink.flush sink; ByteSink.close sink))
              handle ex =>
                ((ByteSink.close sink handle _ => ());
                 (OS.FileSys.remove destPath handle _ => ());
                 raise ex)
            val () =
              case mode of
                SOME m => applyUnixMode {path = destPath, mode = m, stripSpecial = stripSpecial}
              | NONE => ()
            val () =
              case mtime of
                SOME inst => applyMtime {path = destPath, instant = inst}
              | NONE => ()
          in
            {dirsCreated = dirsCreated, extracted = true, bytesWritten = bytes}
          end
    end

  fun streamDiskFile {path : string, chunkSize : int,
                      onChunk : Word8VectorSlice.slice -> unit} : IntInf.int =
    let
      val cs = Int.max (1, chunkSize)
      val ins = BinIO.openIn path
      fun loop total =
        let val ch = BinIO.inputN (ins, cs)
        in
          if Word8Vector.length ch = 0 then total
          else
            (onChunk (Word8VectorSlice.full ch);
             loop (IntInf.+ (total, IntInf.fromInt (Word8Vector.length ch))))
        end
    in
      (loop (IntInf.fromInt 0) before BinIO.closeIn ins)
      handle ex => ((BinIO.closeIn ins handle _ => ()); raise ex)
    end

  fun readSortedNames (dir : string) : string list =
    let
      val ds = OS.FileSys.openDir dir
      fun loop acc =
        case OS.FileSys.readDir ds of
          NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
        | SOME nm => loop (nm :: acc)
    in
      loop []
      handle ex => (OS.FileSys.closeDir ds; raise ex)
    end

  fun walkDirSorted {rootDir : string, symlinks : symlink_pack_policy,
                     includeEmptyDirs : bool, filter : (string -> bool) option} : walk_item list =
    let
      fun allowed relPath =
        case filter of
          NONE => true
        | SOME f => f relPath
      val acc = ref ([] : walk_item list)
      fun emit it = acc := it :: !acc

      fun walk (diskDir, relPrefix) =
        let
          val names = readSortedNames diskDir
          val () =
            if null names andalso relPrefix <> "" andalso includeEmptyDirs andalso allowed (relPrefix ^ "/") then
              emit (WalkEmptyDir {relPath = relPrefix ^ "/", fullPath = diskDir})
            else ()
        in
          List.app (fn nm =>
            let
              val full = OS.Path.concat (diskDir, nm)
              val rel = if relPrefix = "" then nm else relPrefix ^ "/" ^ nm
              val isLnk = OS.FileSys.isLink full handle _ => false
            in
              if isLnk then
                case symlinks of
                  PackSkip => ()
                | PackStoreLink =>
                    if allowed rel then
                      emit (WalkSymlink {relPath = rel, fullPath = full, target = OS.FileSys.readLink full})
                    else ()
                | PackFollow =>
                    if OS.FileSys.isDir full then walk (full, rel)
                    else if allowed rel then emit (WalkFile {relPath = rel, fullPath = full})
                    else ()
              else if OS.FileSys.isDir full then
                walk (full, rel)
              else if allowed rel then
                emit (WalkFile {relPath = rel, fullPath = full})
              else ()
            end) names
        end
    in
      walk (rootDir, "");
      List.rev (!acc)
    end
end
