(* libraries: test/unit encoding calendar pretty *)
(* Unit tests for Lha core reader, validator, SFX scanner, reproducible mode,
   and one-shot creator across Levels 0-3 and all encodable codecs. *)
structure LhaCoreTests =
struct
  val check = Expect.that

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun expectLhaErr (want : Lha.error_kind, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Lha.LhaError {kind, ...} => kind = want

  fun testEmptyAndAllLevelsAndMethods () =
    let
      val emptyBytes = Lha.createBytes Lha.defaultWriteOptions []
      val emptyA = Lha.openBytes emptyBytes
      val () = check ("empty archive has 0 entries", Lha.entryCount emptyA = 0)
      val payload = mkRepeat ("LHA/LHarc/LArc verification payload 0123456789!\n", 40)
      val methods = [
        LhaFormat.Lh0, LhaFormat.Lh1, LhaFormat.Lh4, LhaFormat.Lh5,
        LhaFormat.Lh6, LhaFormat.Lh7, LhaFormat.Lhx, LhaFormat.Lzs,
        LhaFormat.Lz4, LhaFormat.Lz5, LhaFormat.Pm0
      ]
      val levels = [LhaFormat.Level0, LhaFormat.Level1, LhaFormat.Level2, LhaFormat.Level3]
      fun checkCombo lvl m =
        let
          val opts : Lha.write_options = {
            headerLevel = lvl, defaultMethod = m, fallbackToStore = false,
            hostOs = LhaFormat.Unix, encoding = Encoding.Utf8,
            emitCodepage = (lvl <> LhaFormat.Level0),
            emitWindowsTimestamps = (lvl = LhaFormat.Level2),
            emit64BitSizes = (lvl = LhaFormat.Level3),
            prefix = Word8Vector.fromList [],
            reproducible = false, fixedTime = NONE, sortEntries = false,
            maxStreamBufferBytes = 1024 * 1024
          }
          val bytes = Lha.createBytes opts [{header = Lha.makeEntryHeader "dir/item.txt", data = payload}]
          val a = Lha.openBytes bytes
          val e = Lha.entryAt (a, 0)
        in
          check ("level matches", #level e = lvl);
          check ("method matches", #method e = m);
          check ("payload matches", Lha.readEntry (a, e) = payload);
          check ("verifyAll clean", null (Lha.verifyAll a))
        end
    in
      List.app (fn lvl => List.app (checkCombo lvl) methods) levels
    end

  fun testSfxPrefixTrailingAndLimits () =
    let
      (* SFX stub with decoy "-lh5-" bytes + bad checksum before the real archive *)
      val decoy = Byte.stringToBytes "MZstub-lh5-not-a-real-header-decoy-padding-bytes-0123456789"
      val opts : Lha.write_options = {
        headerLevel = LhaFormat.Level2, defaultMethod = LhaFormat.Lh5, fallbackToStore = true,
        hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = decoy,
        reproducible = false, fixedTime = NONE, sortEntries = false,
        maxStreamBufferBytes = 1024 * 1024
      }
      val raw = Lha.createBytes opts [{header = Lha.makeEntryHeader "sfx.txt", data = Byte.stringToBytes "hello sfx!"}]
      val a = Lha.openBytes raw
      val withTrail = Word8Vector.concat [raw, Byte.stringToBytes "TRAILING-JUNK"]
      val aTrail = Lha.openBytes withTrail
      val strictOpts : Lha.read_options = {
        limits = Lha.strictLimits, defaultEncoding = Encoding.Utf8,
        encodingOverride = NONE, textErrorMode = Encoding.Strict, normalizeDosCase = false
      }
      val noSfxRaw = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "dup.txt", data = Byte.stringToBytes "1"},
        {header = Lha.makeEntryHeader "dup.txt", data = Byte.stringToBytes "2"}
      ]
      val listing = Lha.formatListing a
    in
      check ("SFX prefix length", Lha.prefixLength a = IntInf.fromInt (Word8Vector.length decoy));
      check ("SFX prefix bytes", Lha.prefixBytes a = decoy);
      check ("SFX payload", Lha.readEntryText (a, Lha.entryAt (a, 0)) = "hello sfx!");
      check ("default allows trailing junk", Lha.entryCount aTrail = 1);
      check ("strict rejects SFX prefix", expectLhaErr (Lha.NotAnLha, fn () => Lha.openBytesWith strictOpts raw));
      check ("strict rejects duplicate names", expectLhaErr (Lha.DuplicateEntry, fn () => Lha.openBytesWith strictOpts noSfxRaw));
      check ("strict rejects trailing junk", expectLhaErr (Lha.CorruptHeader, fn () =>
        Lha.openBytesWith strictOpts (Word8Vector.concat [Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "a", data = Byte.stringToBytes "x"}], Byte.stringToBytes "JUNK"])));
      check ("validate clean", #valid (Lha.validate a));
      check ("pretty listing includes filename", String.isSubstring "sfx.txt" listing)
    end

  fun testReproducibleDeterminism () =
    let
      val specsA = [
        {header = Lha.makeEntryHeader "z.txt", data = Byte.stringToBytes "last"},
        {header = Lha.makeEntryHeader "a.txt", data = Byte.stringToBytes "first"}
      ]
      val specsB = List.rev specsA
      val b1 = Lha.createBytes Lha.reproducibleWriteOptions specsA
      val b2 = Lha.createBytes Lha.reproducibleWriteOptions specsB
      val a = Lha.openBytes b1
    in
      check ("reproducible bit-for-bit identical regardless of input order", b1 = b2);
      check ("reproducible sorted order", #name (Lha.entryAt (a, 0)) = "a.txt" andalso #name (Lha.entryAt (a, 1)) = "z.txt")
    end

  fun testSecurityChecks () =
    let
      (* 1. Stored (-lh0-) compressedSize <> uncompressedSize rejected immediately *)
      val badStoreHdr = LhaFormat.encodeHeader {
        header = {
          level = LhaFormat.Level2, method = LhaFormat.Lh0, hostOs = LhaFormat.Unix,
          kind = LhaFormat.File, name = "mismatch.bin",
          rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
          comment = "", compressedSize = IntInf.fromInt 10, uncompressedSize = IntInf.fromInt 4,
          crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx20,
          mtimeDos = NONE, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
          unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
          codepage = NONE, extendedHeaders = []
        },
        encoding = Encoding.Utf8
      }
      val badStoreBytes = Word8Vector.concat [badStoreHdr, Byte.stringToBytes "0123456789", LhaFormat.endOfArchiveByte]
      val aBadStore = Lha.openBytes badStoreBytes

      (* 2. Empty file with non-zero CRC-16 rejected *)
      val badZeroCrcHdr = LhaFormat.encodeHeader {
        header = {
          level = LhaFormat.Level2, method = LhaFormat.Lh0, hostOs = LhaFormat.Unix,
          kind = LhaFormat.File, name = "empty.bin",
          rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
          comment = "", compressedSize = IntInf.fromInt 0, uncompressedSize = IntInf.fromInt 0,
          crc16 = 0wxBEEF, commonCrc16 = NONE, dosAttrs = 0wx20,
          mtimeDos = NONE, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
          unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
          codepage = NONE, extendedHeaders = []
        },
        encoding = Encoding.Utf8
      }
      val aBadZeroCrc = Lha.openBytes (Word8Vector.concat [badZeroCrcHdr, LhaFormat.endOfArchiveByte])

      (* 3. verifyAll enforces maxTotalUncompressed across multiple entries *)
      val chunk400 = Word8Vector.tabulate (400, fn i => Word8.fromInt (i mod 251))
      val multi = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "e0.bin", data = chunk400},
        {header = Lha.makeEntryHeader "e1.bin", data = chunk400},
        {header = Lha.makeEntryHeader "e2.bin", data = chunk400}
      ]
      val d0 = Lha.defaultLimits
      val capTot : Lha.read_options = {
        limits = {
          maxEntries = #maxEntries d0, maxEntryUncompressed = SOME (IntInf.fromInt 800),
          maxTotalUncompressed = SOME (IntInf.fromInt 900),
          maxCompressionRatio = #maxCompressionRatio d0, ratioMinBytes = #ratioMinBytes d0,
          maxHeaderBytes = #maxHeaderBytes d0, maxExtendedHeaders = #maxExtendedHeaders d0,
          maxScanBytes = #maxScanBytes d0, allowPrefixBytes = #allowPrefixBytes d0,
          allowTrailingBytes = #allowTrailingBytes d0, allowDuplicateNames = #allowDuplicateNames d0
        },
        defaultEncoding = Encoding.Utf8, encodingOverride = NONE,
        textErrorMode = Encoding.Strict, normalizeDosCase = false
      }
      val aCap = Lha.openBytesWith capTot multi
      val verifyCapHit = List.exists (fn iss => #kind iss = Lha.OutputLimitExceeded) (Lha.verifyAll aCap)

      (* 4. Corrupt 2nd entry with valid -lh5- tag is NOT swallowed as trailing junk *)
      val valid1 = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}
      ]
      val withoutEoa = Word8VectorSlice.vector (Word8VectorSlice.slice (valid1, 0, SOME (Word8Vector.length valid1 - 1)))
      val badSecond = Word8Vector.concat [
        withoutEoa,
        Byte.stringToBytes "\001\000-lh5-corrupt-second-entry-header-bytes"
      ]
    in
      check ("stored -lh0- size mismatch rejected",
             expectLhaErr (Lha.SizeMismatch, fn () => Lha.readEntry (aBadStore, Lha.entryAt (aBadStore, 0))));
      check ("0-byte entry non-zero CRC-16 rejected",
             expectLhaErr (Lha.ChecksumMismatch, fn () => Lha.readEntry (aBadZeroCrc, Lha.entryAt (aBadZeroCrc, 0))));
      check ("verifyAll enforces maxTotalUncompressed across entries", verifyCapHit);
      check ("corrupt 2nd entry starting with -lh5- not swallowed as trailing junk",
             expectLhaErr (Lha.CorruptHeader, fn () => Lha.openBytes badSecond))
    end

  val tests =
    Test.describe "lha/core" [
      Test.it "empty-and-all-levels-methods" testEmptyAndAllLevelsAndMethods,
      Test.it "sfx-prefix-trailing-and-limits" testSfxPrefixTrailingAndLimits,
      Test.it "reproducible-determinism" testReproducibleDeterminism,
      Test.it "security-checks" testSecurityChecks
    ]
end

structure LhaCoreMain = Main (struct val name = "lha/core" val tests = LhaCoreTests.tests end)
val () = LhaCoreMain.main ()
