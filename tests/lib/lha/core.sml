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

  val tests =
    Test.describe "lha/core" [
      Test.it "empty-and-all-levels-methods" testEmptyAndAllLevelsAndMethods,
      Test.it "sfx-prefix-trailing-and-limits" testSfxPrefixTrailingAndLimits,
      Test.it "reproducible-determinism" testReproducibleDeterminism
    ]
end

structure LhaCoreMain = Main (struct val name = "lha/core" val tests = LhaCoreTests.tests end)
val () = LhaCoreMain.main ()
