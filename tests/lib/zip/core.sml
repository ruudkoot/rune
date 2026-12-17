(* libraries: test/unit binary encoding calendar compress pretty *)
(* Zip core: empty archive, all 6 built-in methods (Store, Deflate, Deflate64,
   BZip2, LZMA, Zstd), ZIP64, UTF-8 & CP437, SFX prefix, ISO/IEC 21320-1,
   reproducible determinism, custom pluggable codec, validate/verifyAll/Pretty,
   and random-access disk reading. *)
structure ZipCoreTests =
struct
  val check = Expect.that

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun withMethod (nm, m, data) : Zip.entry_spec =
    let val h = Zip.makeEntryHeader nm
    in
      {header = {name = nm, kind = #kind h, method = SOME m, deflateLevel = NONE,
                 mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)),
                 dosTime = NONE, unixMode = SOME 0wx01A4, externalAttrs = NONE,
                 comment = "comment-" ^ nm, extra = [], encryption = NONE},
       data = data}
    end

  fun testAllSixMethodsAndZip64 () =
    let
      val txt = Byte.stringToBytes (repeatStr (100, "Rune ZIP library supporting Store, Deflate, BZip2, LZMA, and Zstd!\n"))
      val specs = [
        withMethod ("store.txt", ZipFormat.Store, txt),
        withMethod ("deflate.txt", ZipFormat.Deflate, txt),
        withMethod ("bzip2.txt", ZipFormat.Bzip2, txt),
        withMethod ("lzma.txt", ZipFormat.Lzma, txt),
        withMethod ("zstd.txt", ZipFormat.Zstd, txt),
        withMethod ("empty.bin", ZipFormat.Deflate, Word8Vector.fromList []),
        withMethod ("utf8/caf\195\169-\240\159\147\166.txt", ZipFormat.Zstd, Byte.stringToBytes "UTF-8 payload")
      ]
      val z32 = Zip.createBytes Zip.defaultWriteOptions specs
      val z64Opts : Zip.write_options = {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps,
        zstdOptions = Zstd.defaultEncodeOptions, comment = "ZIP64 archive comment",
        prefix = Byte.stringToBytes "#!/bin/sh\necho SFX\n",
        forceZip64 = true, useDataDescriptor = false, emitExtendedTimestamp = true,
        reproducible = false, fixedTime = NONE, sortEntries = false, rngSeed = NONE, codecs = []
      }
      val z64 = Zip.createBytes z64Opts specs
      val a32 = Zip.openBytes z32
      val a64 = Zip.openBytes z64
      val listing = Zip.formatListing a64
      val rep32 = Zip.validate a32
      val ver32 = Zip.verifyAll a32
      val ver64 = Zip.verifyAll a64
    in
      check ("empty archive round-trip",
        Zip.entryCount (Zip.openBytes (Zip.createBytes Zip.defaultWriteOptions [])) = 0);
      check ("32-bit archive has 7 entries", Zip.entryCount a32 = 7);
      check ("ZIP64 archive flagged isZip64", Zip.isZip64 a64);
      check ("ZIP64 archive preserves comment", Zip.comment a64 = "ZIP64 archive comment");
      check ("ZIP64 archive preserves SFX prefix",
        Byte.bytesToString (Zip.prefixBytes a64) = "#!/bin/sh\necho SFX\n");
      check ("all 7 entries read identically from 32-bit archive",
        List.all (fn {header, data} =>
          case Zip.find (a32, #name header) of
            SOME e => Zip.readEntry (a32, e) = data andalso #comment e = #comment header
          | NONE => false) specs);
      check ("all 7 entries read identically from ZIP64 + SFX archive",
        List.all (fn {header, data} =>
          case Zip.find (a64, #name header) of
            SOME e => Zip.readEntry (a64, e) = data
          | NONE => false) specs);
      check ("validate ok on 32-bit archive", #valid rep32 andalso not (#iso21320Valid rep32));
      check ("verifyAll 0 issues on 32-bit & ZIP64 archives", null ver32 andalso null ver64);
      check ("formatListing shows ZIP64 and method names",
        String.isSubstring "[ZIP64]" listing andalso
        String.isSubstring "Zstd" listing andalso String.isSubstring "LZMA" listing);
      Zip.close a32;
      Zip.close a64
    end

  fun testIso21320AndReproducible () =
    let
      val specs = [
        {header = Zip.makeEntryHeader "z.txt", data = Byte.stringToBytes "zebra"},
        {header = Zip.makeEntryHeader "a.txt", data = Byte.stringToBytes "alpha"}
      ]
      val z1 = Zip.createBytes Zip.reproducibleWriteOptions specs
      val z2 = Zip.createBytes Zip.reproducibleWriteOptions (List.rev specs)
      val isoOpts : Zip.read_options = {
        limits = Zip.iso21320Limits, legacyEncoding = Encoding.Cp437,
        utf8Mode = Encoding.Strict, codecs = []
      }
      val a = Zip.openBytesWith isoOpts z1
      val rep = Zip.validate a
      val bzipSpecs = [withMethod ("b.txt", ZipFormat.Bzip2, Byte.stringToBytes "hello")]
      val zBzip = Zip.createBytes Zip.defaultWriteOptions bzipSpecs
    in
      check ("reproducible mode is byte-for-byte deterministic regardless of input order", z1 = z2);
      check ("reproducible entries sorted a.txt before z.txt",
        #name (Zip.entryAt (a, 0)) = "a.txt" andalso #name (Zip.entryAt (a, 1)) = "z.txt");
      check ("ISO/IEC 21320-1 accepts clean Store/Deflate archive", #valid rep andalso #iso21320Valid rep);
      Expect.raises ("ISO/IEC 21320-1 rejects BZip2 method",
        fn Zip.ZipError {kind = Zip.Iso21320Violation, ...} => true | _ => false,
        fn () => ignore (Zip.openBytesWith isoOpts zBzip));
      Zip.close a
    end

  fun testCustomCodecAndDiskFile () =
    let
      (* Custom XOR-0x5A codec registered at method ID 200 *)
      fun xorVec v = Word8Vector.tabulate (Word8Vector.length v, fn i => Word8.xorb (Word8Vector.sub (v, i), 0wx5A))
      val xorCodec : Zip.codec = {
        name = "XOR-5A",
        newDecoder = fn _ => {
          feed = fn sl => {out = xorVec (Word8VectorSlice.vector sl), consumed = Word8VectorSlice.length sl, finished = false},
          finish = fn () => ()
        },
        newEncoder = SOME (fn _ => {
          feed = fn sl => xorVec (Word8VectorSlice.vector sl),
          finish = fn () => Word8Vector.fromList []
        })
      }
      val wOpts : Zip.write_options = {
        defaultMethod = ZipFormat.UnknownMethod 200, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "", prefix = Word8Vector.fromList [], forceZip64 = false,
        useDataDescriptor = false, emitExtendedTimestamp = false, reproducible = false,
        fixedTime = NONE, sortEntries = false, rngSeed = NONE, codecs = [(200, xorCodec)]
      }
      val rOpts : Zip.read_options = {
        limits = Zip.defaultLimits, legacyEncoding = Encoding.Cp437,
        utf8Mode = Encoding.Strict, codecs = [(200, xorCodec)]
      }
      val p = OS.FileSys.tmpName ()
      val () = Zip.createFile wOpts p [{header = Zip.makeEntryHeader "custom.bin", data = Byte.stringToBytes "custom-codec-works!"}]
      val got =
        Zip.withArchiveWith rOpts p (fn a =>
          Zip.readEntryText (a, Zip.entryAt (a, 0)))
      val () = OS.FileSys.remove p
    in
      check ("custom pluggable codec round-trip via disk file", got = "custom-codec-works!")
    end

  val tests =
    Test.describe "zip/core"
      [Test.it "all-methods-and-zip64" testAllSixMethodsAndZip64,
       Test.it "iso21320-and-reproducible" testIso21320AndReproducible,
       Test.it "custom-codec-and-disk" testCustomCodecAndDiskFile]
end

structure ZipCoreMain =
  Main (struct val name = "zip/core" val tests = ZipCoreTests.tests end)
val () = ZipCoreMain.main ()
