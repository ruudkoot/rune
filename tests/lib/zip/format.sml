(* libraries: test/unit binary unicode encoding calendar compress archive *)
(* ZipFormat & ZipSource: MS-DOS / NTFS / 0x5455 timestamps, 0x0001 ZIP64,
   0x7875 Unix, 0x7075/0x6375 Unicode extra fields, 0x9901 AES, 0xCAFE JAR,
   lossless ExtraUnknown, permissions, and Zip-Slip / symlink path safety. *)
structure ZipFormatTests =
struct
  val check = Expect.that

  fun testDosAndNtfsTimestamps () =
    let
      val p1 = DateTime.makePlain (CivilDate.fromYmd {year = 2026, month = 12, day = 12},
                                   TimeOfDay.fromHms {hour = 15, minute = 30, second = 44})
      val enc1 = ArchiveTime.encodeDosDateTime p1
      val dec1 = ArchiveTime.decodeDosDateTime enc1
      val pre1980 = DateTime.makePlain (CivilDate.fromYmd {year = 1970, month = 1, day = 1}, TimeOfDay.midnight)
      val post2107 = DateTime.makePlain (CivilDate.fromYmd {year = 2150, month = 6, day = 15}, TimeOfDay.noon)
      val inst = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 123456700)
      val ticks = ArchiveTime.instantToNtfsTicks inst
      val back = ArchiveTime.ntfsTicksToInstant ticks
      (* Corrupt MS-DOS month=0, day=0, sec=31 must clamp cleanly without raising *)
      val clamped = ArchiveTime.decodeDosDateTime {dosDate = 0, dosTime = 31}
    in
      check ("DOS timestamp round-trip (even seconds)", dec1 = p1);
      check ("pre-1980 clamps to dosEpoch",
        ArchiveTime.decodeDosDateTime (ArchiveTime.encodeDosDateTime pre1980) = ArchiveTime.dosEpoch);
      check ("post-2107 clamps to 2107-12-31 23:59:58",
        ArchiveTime.decodeDosDateTime (ArchiveTime.encodeDosDateTime post2107)
        = DateTime.makePlain (CivilDate.fromYmd {year = 2107, month = 12, day = 31},
                              TimeOfDay.fromHms {hour = 23, minute = 59, second = 58}));
      check ("NTFS 100-ns FILETIME round-trip", back = inst);
      check ("NTFS Unix epoch is 116444736000000000 ticks",
        ArchiveTime.instantToNtfsTicks DateTime.unixEpochInstant
        = IntInf.* (IntInf.fromInt 11644473600, IntInf.fromInt 10000000));
      check ("corrupt DOS fields clamp safely",
        DateTime.plainDate clamped = CivilDate.fromYmd {year = 1980, month = 1, day = 1})
    end

  fun testExtraFields () =
    let
      val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)
      val t2 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000100, 0)
      val t3 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000200, 0)
      val fields = [
        ZipFormat.ExtraZip64 {
          uncompressedSize = SOME (IntInf.fromInt 5000000000),
          compressedSize = SOME (IntInf.fromInt 1234567890),
          localHeaderOffset = SOME (IntInf.fromInt 9876543210),
          diskStart = SOME 0w0
        },
        ZipFormat.ExtraNtfs {mtime = t1, atime = t2, ctime = t3},
        ZipFormat.ExtraExtendedTimestamp {mtime = SOME t1, atime = SOME t2, ctime = SOME t3},
        ZipFormat.ExtraUnixNew {uid = IntInf.fromInt 1000, gid = IntInf.fromInt 1000},
        ZipFormat.ExtraUnicodePath {nameCrc32 = 0wx12345678, unicodeName = "caf\195\169.txt"},
        ZipFormat.ExtraUnicodeComment {commentCrc32 = 0wxABCDEF01, unicodeComment = "note"},
        ZipFormat.ExtraWinZipAes {aeVersion = 2, strength = ZipFormat.Aes256, actualMethod = ZipFormat.Deflate},
        ZipFormat.ExtraJarMarker,
        ZipFormat.ExtraUnknown {id = 0xBEEF, data = Byte.stringToBytes "custom-payload"}
      ]
      val rawCd = ZipFormat.encodeExtraFields {isCentral = true, fields = fields}
      val parsedCd = ZipFormat.parseExtraFields {
        raw = rawCd, isCentral = true,
        needUncomp64 = true, needComp64 = true, needOffset64 = true, needDisk64 = true
      }
      val rawLfh = ZipFormat.encodeExtraFields {isCentral = false, fields = fields}
      val parsedLfh = ZipFormat.parseExtraFields {
        raw = rawLfh, isCentral = false,
        needUncomp64 = true, needComp64 = true, needOffset64 = false, needDisk64 = false
      }
    in
      check ("CD parses all 9 extra fields", List.length parsedCd = 9);
      check ("LFH parses all 9 extra fields", List.length parsedLfh = 9);
      (* In CD, 0x5455 carries ONLY mtime (atime/ctime omitted per Info-ZIP spec!) *)
      check ("CD 0x5455 omits atime/ctime while LFH preserves all 3",
        List.exists (fn ZipFormat.ExtraExtendedTimestamp {mtime = SOME m, atime = NONE, ctime = NONE} => m = t1 | _ => false) parsedCd
        andalso
        List.exists (fn ZipFormat.ExtraExtendedTimestamp {mtime = SOME m, atime = SOME a, ctime = SOME c} => m = t1 andalso a = t2 andalso c = t3 | _ => false) parsedLfh);
      check ("Unknown extra field 0xBEEF preserved losslessly",
        List.exists (fn ZipFormat.ExtraUnknown {id = 0xBEEF, data} => Byte.bytesToString data = "custom-payload" | _ => false) parsedCd)
    end

  fun testPathSafetyAndPermissions () =
    let
      val eaFile = ZipFormat.encodeUnixExternalAttrs {kind = ZipFormat.File, perms = 0wx01ED}
      val eaDir = ZipFormat.encodeUnixExternalAttrs {kind = ZipFormat.Directory, perms = 0wx01ED}
      val eaLink = ZipFormat.encodeUnixExternalAttrs {kind = ZipFormat.Symlink, perms = 0wx01FF}
    in
      check ("normal path accepted", ArchivePath.validateSafePath "dir/sub/file.txt" = ArchivePath.SafePath "dir/sub/file.txt");
      check ("backslash normalized to slash", ArchivePath.validateSafePath "dir\\sub\\file.txt" = ArchivePath.SafePath "dir/sub/file.txt");
      check ("dot segment stripped", ArchivePath.validateSafePath "./a/./b.txt" = ArchivePath.SafePath "a/b.txt");
      check ("empty path rejected", ArchivePath.validateSafePath "" = ArchivePath.UnsafePath ArchivePath.EmptyPath);
      check ("absolute path rejected", ArchivePath.validateSafePath "/etc/passwd" = ArchivePath.UnsafePath ArchivePath.AbsolutePath);
      check ("UNC/backslash root rejected", ArchivePath.validateSafePath "\\windows\\win.ini" = ArchivePath.UnsafePath ArchivePath.AbsolutePath);
      check ("drive letter rejected", ArchivePath.validateSafePath "C:/evil.exe" = ArchivePath.UnsafePath ArchivePath.DrivePrefix);
      check ("parent traversal rejected", ArchivePath.validateSafePath "a/../../etc/passwd" = ArchivePath.UnsafePath ArchivePath.ParentTraversal);
      check ("backslash traversal rejected", ArchivePath.validateSafePath "a\\..\\..\\evil" = ArchivePath.UnsafePath ArchivePath.ParentTraversal);
      check ("NUL byte rejected", ArchivePath.validateSafePath "a\000b.txt" = ArchivePath.UnsafePath ArchivePath.NulByte);
      check ("control char rejected", ArchivePath.validateSafePath "a\nb.txt" = ArchivePath.UnsafePath ArchivePath.ControlCharacter);
      check ("safe relative symlink",
        ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"});
      check ("escaping relative symlink rejected",
        not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"}));
      check ("absolute symlink rejected",
        not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "/etc/passwd"}));
      check ("Unix file externalAttrs decode",
        ZipFormat.decodeEntryKind {name = "bin/tool", hostOs = ZipFormat.Unix, externalAttrs = eaFile} = ZipFormat.File
        andalso ZipFormat.unixMode {hostOs = ZipFormat.Unix, externalAttrs = eaFile} = SOME 0wx81ED);
      check ("Unix dir externalAttrs decode",
        ZipFormat.decodeEntryKind {name = "dir/", hostOs = ZipFormat.Unix, externalAttrs = eaDir} = ZipFormat.Directory);
      check ("Unix symlink externalAttrs decode",
        ZipFormat.decodeEntryKind {name = "lnk", hostOs = ZipFormat.Unix, externalAttrs = eaLink} = ZipFormat.Symlink)
    end

  val tests =
    Test.describe "zip/format"
      [Test.it "dos-and-ntfs-timestamps" testDosAndNtfsTimestamps,
       Test.it "extra-fields" testExtraFields,
       Test.it "path-safety-and-permissions" testPathSafetyAndPermissions]
end

structure ZipFormatMain =
  Main (struct val name = "zip/format" val tests = ZipFormatTests.tests end)
val () = ZipFormatMain.main ()
