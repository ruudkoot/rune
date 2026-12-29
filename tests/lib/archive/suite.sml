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
     check ("reject dot-slash drive bypass", ArchivePath.validateSafePath "./C:/Windows/System32" = ArchivePath.UnsafePath ArchivePath.DrivePrefix);
     check ("reject nested dot drive bypass", ArchivePath.validateSafePath "././D:\\evil.exe" = ArchivePath.UnsafePath ArchivePath.DrivePrefix);
     check ("reject UNC path", ArchivePath.validateSafePath "\\\\server\\share\\x" = ArchivePath.UnsafePath ArchivePath.AbsolutePath);
     check ("reject traversal", ArchivePath.validateSafePath "a/../../evil" = ArchivePath.UnsafePath ArchivePath.ParentTraversal);
     check ("reject nul", ArchivePath.validateSafePath "a\000b" = ArchivePath.UnsafePath ArchivePath.NulByte);
     check ("reject control", ArchivePath.validateSafePath "a\nb" = ArchivePath.UnsafePath ArchivePath.ControlCharacter);
     check ("reject DEL chr 127", ArchivePath.validateSafePath ("a" ^ String.str (chr 127) ^ "b") = ArchivePath.UnsafePath ArchivePath.ControlCharacter);
     check ("reject trailing dot", ArchivePath.validateSafePath "a/file." = ArchivePath.UnsafePath ArchivePath.TrailingDotOrSpace);
     check ("reject trailing space", ArchivePath.validateSafePath "a/file " = ArchivePath.UnsafePath ArchivePath.TrailingDotOrSpace);
     check ("reject dot-dot-space", ArchivePath.validateSafePath "a/.. /evil" = ArchivePath.UnsafePath ArchivePath.TrailingDotOrSpace);
     check ("reject triple-dot", ArchivePath.validateSafePath "a/.../evil" = ArchivePath.UnsafePath ArchivePath.TrailingDotOrSpace);
     check ("accept hidden dotfile", ArchivePath.validateSafePath ".hidden/.gitignore" = ArchivePath.SafePath ".hidden/.gitignore");
     check ("collisionKey normalizes variants",
       ArchivePath.collisionKey "./Dir\\Sub/File.TXT/" = ArchivePath.collisionKey "dir/sub/file.txt");
     check ("safe symlink", ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"});
     check ("unsafe symlink escape", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"}));
     check ("unsafe symlink abs", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "/etc/passwd"}));
     check ("unsafe symlink chaining s1/..", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/b/s2", linkTarget = "s1/.."}));
     check ("unsafe symlink drive after dot", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "./C:/Windows"}));
     check ("unsafe symlink drive after parent", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../C:/Windows"}));
     check ("unsafe symlink trailing space", not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = ".. /.. /etc/passwd"})))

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
      (* Verify mkdirsSafe rejects traversal segment BEFORE creating anything on disk *)
      val probeName = "rune_archive_escape_probe_" ^ Int.toString (Word.toInt (Word.andb (Word.fromInt (String.size rootReal * 31 + 7), 0wxFFFF)))
      val () = Expect.raises ("mkdirsSafe rejects .. segment",
        fn Fail _ => true | _ => false,
        fn () => ignore (ArchiveFs.mkdirsSafe {
          rootReal = rootReal,
          relSegments = ["../" ^ probeName],
          onError = fn ArchiveFs.EscapedRoot _ => raise Fail "escaped"
                     | _ => raise Fail "other"
        }))
      val () = check ("mkdirsSafe did not create escaped dir",
        not (ArchiveFs.pathExists (OS.Path.concat (OS.Path.dir rootReal, probeName))))

      (* Verify extractFileSafe rejects empty and slash-containing entrySegments *)
      val () = Expect.raises ("extractFileSafe rejects empty entrySegments",
        fn Fail _ => true | _ => false,
        fn () => ignore (ArchiveFs.extractFileSafe {
          rootReal = rootReal, entrySegments = [],
          overwrite = ArchiveFs.FailIfExists, mode = NONE, mtime = NONE, stripSpecial = true,
          writeTo = fn _ => IntInf.fromInt 0,
          onFsError = fn ArchiveFs.EscapedRoot _ => raise Fail "escaped" | _ => raise Fail "other",
          onExistingError = fn _ => raise Fail "existing"
        }))
      val () = Expect.raises ("extractFileSafe rejects slash in segment",
        fn Fail _ => true | _ => false,
        fn () => ignore (ArchiveFs.extractFileSafe {
          rootReal = rootReal, entrySegments = ["sub", "../evil.txt"],
          overwrite = ArchiveFs.FailIfExists, mode = NONE, mtime = NONE, stripSpecial = true,
          writeTo = fn _ => IntInf.fromInt 0,
          onFsError = fn ArchiveFs.EscapedRoot _ => raise Fail "escaped" | _ => raise Fail "other",
          onExistingError = fn _ => raise Fail "existing"
        }))

      (* Verify self-hardlink under Overwrite preserves the existing file *)
      val selfHlRes = ArchiveFs.createHardlinkSafe {
        rootReal = rootReal,
        entrySegments = ["sub", "nested", "orig.txt"],
        targetRaw = "sub/nested/orig.txt",
        overwrite = ArchiveFs.Overwrite,
        onError = fn _ => raise Fail "unexpected self-hardlink error"
      }
      val selfHlPreserved = FileIo.readText targetFile = "hardlink-target"

      (* Verify hardlink refuses traversing an intermediate symlink inside root *)
      val subLink = OS.Path.concat (rootReal, "sub_sym")
      val () = Posix.FileSys.symlink {old = "sub", new = subLink}
      val () = Expect.raises ("createHardlinkSafe rejects intermediate symlink",
        fn Fail _ => true | _ => false,
        fn () => ignore (ArchiveFs.createHardlinkSafe {
          rootReal = rootReal,
          entrySegments = ["sub", "via_sym.txt"],
          targetRaw = "sub_sym/nested/orig.txt",
          overwrite = ArchiveFs.FailIfExists,
          onError = fn ArchiveFs.HardlinkFsError (ArchiveFs.SymlinkTraversal _) => raise Fail "sym-trav"
                     | _ => raise Fail "other"
        }))

      (* Verify walkDirSorted PackFollow handles self-loops, parent cycles, and dangling symlinks safely *)
      val loopDir = OS.Path.concat (rootReal, "loopdir")
      val () = OS.FileSys.mkDir loopDir
      val loopChild = OS.Path.concat (loopDir, "child")
      val () = OS.FileSys.mkDir loopChild
      val loopLeaf = OS.Path.concat (loopChild, "leaf.txt")
      val () = FileIo.writeText (loopLeaf, "ok")
      val loopSym = OS.Path.concat (loopDir, "self_loop")
      val () = Posix.FileSys.symlink {old = ".", new = loopSym}
      val parentSym = OS.Path.concat (loopChild, "parent_loop")
      val () = Posix.FileSys.symlink {old = "..", new = parentSym}
      val danglingSym = OS.Path.concat (loopDir, "dangling")
      val () = Posix.FileSys.symlink {old = "does_not_exist_anywhere", new = danglingSym}
      val followItems = ArchiveFs.walkDirSorted {
        rootDir = loopDir,
        symlinks = ArchiveFs.PackFollow,
        includeEmptyDirs = false,
        filter = NONE
      }
      val followFromChild = ArchiveFs.walkDirSorted {
        rootDir = loopChild,
        symlinks = ArchiveFs.PackFollow,
        includeEmptyDirs = false,
        filter = NONE
      }

      val () = OS.FileSys.remove danglingSym handle _ => ()
      val () = OS.FileSys.remove parentSym handle _ => ()
      val () = OS.FileSys.remove loopLeaf handle _ => ()
      val () = OS.FileSys.rmDir loopChild handle _ => ()
      val () = OS.FileSys.remove loopSym handle _ => ()
      val () = OS.FileSys.rmDir loopDir handle _ => ()
      val () = OS.FileSys.remove subLink handle _ => ()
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
      check ("walkDirSorted PackFollow terminates on symlink cycles and dangling link",
        List.length followItems = 1 andalso List.length followFromChild = 1);
      check ("isContained handles rootReal = '/', trailing slash, and rejects empty rootReal",
        ArchiveFs.isContained {rootReal = "/", canonicalPath = "/tmp/a"}
        andalso ArchiveFs.isContained {rootReal = "/tmp/a/", canonicalPath = "/tmp/a/b"}
        andalso not (ArchiveFs.isContained {rootReal = "/tmp/a", canonicalPath = "/tmp/ab"})
        andalso not (ArchiveFs.isContained {rootReal = "", canonicalPath = "/etc/passwd"}));
      check ("createHardlinkSafe creates link inside root and preserves self-hardlink",
        #created hlRes andalso hlText = "hardlink-target"
        andalso not (#created selfHlRes) andalso selfHlPreserved);
      check ("extractFileSafe + statMeta + streamDiskFile",
        #extracted extRes andalso #bytesWritten extRes = IntInf.fromInt 14
        andalso #size extMeta = IntInf.fromInt 14 andalso not (#isDir extMeta) andalso not (#isLink extMeta)
        andalso streamedLen = IntInf.fromInt 14 andalso Byte.bytesToString (ByteBuf.toVector streamedBuf) = "extracted-safe");
      check ("createSymlinkSafe + lstatMeta",
        #created symRes andalso #isLink symMeta)
    end

  fun testArchiveLimitsAndPretty () =
    let
      val () = Expect.raises ("checkEntryCount rejects negative count",
        fn Fail _ => true | _ => false,
        fn () => ArchiveLimits.checkEntryCount {
          maxEntries = SOME 10, count = ~1, onExceeded = fn m => raise Fail m
        })
      val () = Expect.raises ("checkEntryCount rejects negative even when NONE",
        fn Fail _ => true | _ => false,
        fn () => ArchiveLimits.checkEntryCount {
          maxEntries = NONE, count = ~5, onExceeded = fn m => raise Fail m
        })
      val () = check ("isRatioExceeded detects 0-byte compressed bomb",
        ArchiveLimits.isRatioExceeded {
          maxRatio = SOME 100, ratioMinBytes = ArchiveLimits.oneMiB,
          compressed = IntInf.fromInt 0, uncompressed = ArchiveLimits.sixteenMiB
        })
      val () = check ("isRatioExceeded enforces maxRatio = SOME 0",
        ArchiveLimits.isRatioExceeded {
          maxRatio = SOME 0, ratioMinBytes = ArchiveLimits.oneKiB,
          compressed = ArchiveLimits.oneMiB, uncompressed = ArchiveLimits.sixteenMiB
        })
      val () = check ("isRatioExceeded rejects negative uncompressed",
        ArchiveLimits.isRatioExceeded {
          maxRatio = SOME 100, ratioMinBytes = ArchiveLimits.oneMiB,
          compressed = IntInf.fromInt 10, uncompressed = IntInf.fromInt ~1
        })
      val () = check ("isRatioExceeded clamps negative ratioMinBytes",
        not (ArchiveLimits.isRatioExceeded {
          maxRatio = SOME 100, ratioMinBytes = IntInf.fromInt ~10,
          compressed = IntInf.fromInt 0, uncompressed = IntInf.fromInt 0
        }))

      val earlyPlain = DateTime.makePlain (CivilDate.fromYmd {year = 500, month = 3, day = 7},
                                           TimeOfDay.fromHms {hour = 4, minute = 5, second = 6})
      val earlyInst = DateTime.instantFromUtcPlain earlyPlain
      val manyLines = List.tabulate (5000, fn i => "line-" ^ Int.toString i)
      val rendered = ArchivePretty.render80 (ArchivePretty.renderTextLines manyLines)
    in
      check ("fmtInstant zero-pads year < 1000",
        ArchivePretty.fmtInstant earlyInst = "0500-03-07 04:05:06");
      check ("fmtInstantOpt NONE", ArchivePretty.fmtInstantOpt NONE = "-------------------");
      check ("hexWord32", ArchivePretty.hexWord32 0wx00FF0A12 = "00ff0a12");
      check ("joinLines handles 5000 lines tail-recursively",
        String.isPrefix "line-0\n" rendered andalso String.isSuffix "line-4999" rendered)
    end

  val tests =
    Test.describe "archive/suite" [
      Test.it "archive-io" testArchiveIo,
      Test.it "archive-path" testArchivePath,
      Test.it "archive-time" testArchiveTime,
      Test.it "archive-fs" testArchiveFs,
      Test.it "archive-limits-and-pretty" testArchiveLimitsAndPretty
    ]
end

structure ArchiveSuiteMain =
  Main (struct val name = "archive/suite" val tests = ArchiveSuiteTests.tests end)
val () = ArchiveSuiteMain.main ()
