(* libraries: test/unit binary calendar io *)
(* Unit tests for shared archive foundation lib/archive (with lib/io):
   ByteSource/ByteSink/FileIo, ArchivePath, ArchiveTime, and ArchiveFs. *)
structure ArchiveSuiteTests =
struct
  val check = Expect.that

  fun testArchiveIo () =
    let
      val data = Byte.stringToBytes "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
      val sBytes = ByteSource.fromBytes data
      val () = check ("fromBytes size", ByteSource.size sBytes = IntInf.fromInt 36)
      val () = check ("fromBytes readExact",
        Byte.bytesToString (ByteSource.readExact (sBytes, IntInf.fromInt 10, 6)) = "ABCDEF")
      val () = Expect.raises ("readExact past EOF raises IO.Io",
        fn IO.Io _ => true | _ => false,
        fn () => ignore (ByteSource.readExact (sBytes, IntInf.fromInt 32, 10)))

      (* Seekable bytes sink + patchAt + copyRange *)
      val (sk, done) = ByteSink.toBytes ()
      val () = check ("toBytes seekable", ByteSink.isSeekable sk)
      val () = ByteSink.writeBytes (sk, Byte.stringToBytes "hello ")
      val () = ByteSink.copyRange {src = sBytes, offset = IntInf.fromInt 10, length = IntInf.fromInt 5, dst = sk}
      val () = ByteSink.patchAt (sk, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "H"))
      val () = ByteSink.close sk
      val () = check ("patchAt and copyRange", Byte.bytesToString (done ()) = "Hello ABCDE")

      (* Disk file + withAtomicFile *)
      val tmp = OS.FileSys.tmpName ()
      val () = FileIo.withAtomicFile tmp (fn s =>
        ByteSink.writeBytes (s, Byte.stringToBytes "atomic-payload-v1"))
      val fSrc = ByteSource.fromFile tmp
      val got1 = Byte.bytesToString (ByteSource.readExact (fSrc, IntInf.fromInt 0, 17))
      val () = ByteSource.close fSrc
      val () = check ("withAtomicFile v1", got1 = "atomic-payload-v1")

      (* Atomic failure preserves original file *)
      val () = Expect.raises ("withAtomicFile exception keeps old file",
        fn Fail _ => true | _ => false,
        fn () => FileIo.withAtomicFile tmp (fn s =>
          (ByteSink.writeBytes (s, Byte.stringToBytes "partial"); raise Fail "boom")))
      val fSrc2 = ByteSource.fromFile tmp
      val got2 = Byte.bytesToString (ByteSource.readExact (fSrc2, IntInf.fromInt 0, 17))
      val () = ByteSource.close fSrc2
      val () = OS.FileSys.remove tmp handle _ => ()
    in
      check ("original preserved after atomic abort", got2 = "atomic-payload-v1")
    end

  fun testArchivePath () =
    (check ("normalizeSeparators", ArchivePath.normalizeSeparators "a\\b\\c.txt" = "a/b/c.txt");
     check ("filespecPosition slash", ArchivePath.filespecPosition "dir/sub/file.txt" = 8);
     check ("filespecPosition backslash", ArchivePath.filespecPosition "dir\\file.txt" = 4);
     check ("filespecPosition bare", ArchivePath.filespecPosition "file.txt" = 0);
     check ("validateSafePath clean", ArchivePath.validateSafePath "a/./b/c.txt" = ArchivePath.SafePath "a/b/c.txt");
     check ("validateSafePath dir", ArchivePath.validateSafePath "dir/sub/" = ArchivePath.SafePath "dir/sub/");
     check ("reject empty", ArchivePath.validateSafePath "" = ArchivePath.UnsafePath ArchivePath.EmptyPath);
     check ("reject abs", ArchivePath.validateSafePath "/etc/passwd" = ArchivePath.UnsafePath ArchivePath.AbsolutePath);
     check ("reject drive", ArchivePath.validateSafePath "C:\\evil.txt" = ArchivePath.UnsafePath ArchivePath.DrivePrefix);
     check ("reject traversal", ArchivePath.validateSafePath "a/../../evil" = ArchivePath.UnsafePath ArchivePath.ParentTraversal);
     check ("reject nul", ArchivePath.validateSafePath "a\000b" = ArchivePath.UnsafePath ArchivePath.NulByte);
     check ("reject control", ArchivePath.validateSafePath "a\nb" = ArchivePath.UnsafePath ArchivePath.ControlCharacter);
     check ("reject DEL chr 127", ArchivePath.validateSafePath ("a" ^ String.str (chr 127) ^ "b") = ArchivePath.UnsafePath ArchivePath.ControlCharacter);
     check ("safe symlink", ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"});
     check ("unsafe symlink escape", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"}));
     check ("unsafe symlink abs", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "/etc/passwd"})))

  fun testArchiveTime () =
    let
      val p = DateTime.makePlain (CivilDate.fromYmd {year = 2008, month = 10, day = 6},
                                  TimeOfDay.fromHms {hour = 23, minute = 50, second = 52})
      val w32 = ArchiveTime.encodeDosPacked32 p
      val inst = DateTime.instantFromEpochSeconds (IntInf.fromInt 1223329852, 0)
      val inst2099 = DateTime.instantFromEpochSeconds (IntInf.fromInt 4070908800, 0)
    in
      check ("dosPacked32 roundtrip", ArchiveTime.decodeDosPacked32 w32 = SOME p);
      check ("dosPacked32 zero is NONE", ArchiveTime.decodeDosPacked32 0w0 = NONE);
      check ("ntfs roundtrip", ArchiveTime.ntfsTicksToInstant (ArchiveTime.instantToNtfsTicks inst) = inst);
      check ("unixU32 zero is NONE", ArchiveTime.unixU32ToInstant 0w0 = NONE);
      check ("unixU32 roundtrip 2008", ArchiveTime.unixU32ToInstant (ArchiveTime.instantToUnixU32 inst) = SOME inst);
      check ("unixU32 unsigned >2038 (2099)", ArchiveTime.unixU32ToInstant (ArchiveTime.instantToUnixU32 inst2099) = SOME inst2099)
    end

  fun testArchiveFs () =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle _ => ()
      val () = OS.FileSys.mkDir base
      val rootReal = OS.FileSys.fullPath base
      val (dirPath, created) =
        ArchiveFs.mkdirsSafe {
          rootReal = rootReal,
          relSegments = ["sub", "nested"],
          onError = fn _ => raise Fail "unexpected fs error"
        }
      val () = check ("mkdirsSafe created 2", created = 2)
      val () = check ("mkdirsSafe exists", ArchiveFs.pathExists dirPath)
      val linkPath = OS.Path.concat (rootReal, "escape_link")
      val () = Posix.FileSys.symlink {old = "/tmp", new = linkPath}
      val () = Expect.raises ("mkdirsSafe refuses symlink traversal",
        fn Fail msg => String.isSubstring "symlink" msg | _ => false,
        fn () => ignore (ArchiveFs.mkdirsSafe {
          rootReal = rootReal,
          relSegments = ["escape_link", "pwn"],
          onError = fn ArchiveFs.SymlinkTraversal _ => raise Fail "symlink"
                     | _ => raise Fail "other"
        }))
      val items =
        ArchiveFs.walkDirSorted {
          rootDir = rootReal,
          symlinks = ArchiveFs.PackStoreLink,
          includeEmptyDirs = true,
          filter = NONE
        }
      val targetFile = OS.Path.concat (dirPath, "orig.txt")
      val () = FileIo.writeText (targetFile, "hardlink-target")
      val hlRes = ArchiveFs.createHardlinkSafe {
        rootReal = rootReal,
        entrySegments = ["sub", "nested", "link.txt"],
        targetRaw = "sub/nested/orig.txt",
        overwrite = ArchiveFs.FailIfExists,
        onError = fn _ => raise Fail "unexpected hardlink error"
      }
      val hlText = FileIo.readText (OS.Path.concat (dirPath, "link.txt"))
      val extRes = ArchiveFs.extractFileSafe {
        rootReal = rootReal,
        entrySegments = ["sub", "extracted.txt"],
        overwrite = ArchiveFs.FailIfExists,
        mode = SOME 0wx01A4,
        mtime = SOME DateTime.unixEpochInstant,
        stripSpecial = true,
        writeTo = fn sink =>
          let val data = Byte.stringToBytes "extracted-safe"
          in ByteSink.writeBytes (sink, data); IntInf.fromInt (Word8Vector.length data) end,
        onFsError = fn _ => raise Fail "unexpected fs error",
        onExistingError = fn _ => raise Fail "unexpected existing error"
      }
      val extPath = OS.Path.concat (OS.Path.concat (rootReal, "sub"), "extracted.txt")
      val extMeta = ArchiveFs.statMeta extPath
      val symRes = ArchiveFs.createSymlinkSafe {
        rootReal = rootReal,
        entrySegments = ["sub", "safe_sym"],
        targetRaw = "extracted.txt",
        overwrite = ArchiveFs.FailIfExists,
        onError = fn _ => raise Fail "unexpected symlink error"
      }
      val symMeta = ArchiveFs.lstatMeta (OS.Path.concat (OS.Path.concat (rootReal, "sub"), "safe_sym"))
      val streamedBuf = ByteBuf.new 32
      val streamedLen = ArchiveFs.streamDiskFile {
        path = extPath, chunkSize = 4,
        onChunk = fn sl => ByteBuf.pushSlice (streamedBuf, sl)
      }
      val () = OS.FileSys.remove (OS.Path.concat (OS.Path.concat (rootReal, "sub"), "safe_sym")) handle _ => ()
      val () = OS.FileSys.remove extPath handle _ => ()
      val () = OS.FileSys.remove (OS.Path.concat (dirPath, "link.txt")) handle _ => ()
      val () = OS.FileSys.remove targetFile handle _ => ()
      val () = OS.FileSys.remove linkPath handle _ => ()
      val () = OS.FileSys.rmDir dirPath handle _ => ()
      val () = OS.FileSys.rmDir (OS.Path.concat (rootReal, "sub")) handle _ => ()
      val () = OS.FileSys.rmDir rootReal handle _ => ()
    in
      check ("walkDirSorted finds symlink and empty dir", List.length items = 2);
      check ("isContained handles rootReal = '/' safely",
        ArchiveFs.isContained {rootReal = "/", canonicalPath = "/tmp/a"}
        andalso not (ArchiveFs.isContained {rootReal = "/tmp/a", canonicalPath = "/tmp/ab"}));
      check ("createHardlinkSafe creates link inside root",
        #created hlRes andalso hlText = "hardlink-target");
      check ("extractFileSafe + statMeta + streamDiskFile",
        #extracted extRes andalso #bytesWritten extRes = IntInf.fromInt 14
        andalso #size extMeta = IntInf.fromInt 14 andalso not (#isDir extMeta) andalso not (#isLink extMeta)
        andalso streamedLen = IntInf.fromInt 14 andalso Byte.bytesToString (ByteBuf.toVector streamedBuf) = "extracted-safe");
      check ("createSymlinkSafe + lstatMeta",
        #created symRes andalso #isLink symMeta)
    end

  val tests =
    Test.describe "archive/suite" [
      Test.it "archive-io" testArchiveIo,
      Test.it "archive-path" testArchivePath,
      Test.it "archive-time" testArchiveTime,
      Test.it "archive-fs" testArchiveFs
    ]
end

structure ArchiveSuiteMain =
  Main (struct val name = "archive/suite" val tests = ArchiveSuiteTests.tests end)
val () = ArchiveSuiteMain.main ()
