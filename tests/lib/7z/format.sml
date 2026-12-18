(* libraries: test/unit binary unicode calendar archive *)
(* Unit tests for SevenZipFormat: SignatureHeader, REAL_UINT64, all 21 method
   IDs, general Folder Coder DAG (incl. 4-stream BCJ2 & cycle rejection),
   StreamsInfo, FilesInfo, UTF-16LE names, and POSIX mode / symlink extension. *)
structure SevenZipFormatTests =
struct
  val check = Expect.that

  fun testRealU64AndSignature () =
    let
      val vals = [
        IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt 127, IntInf.fromInt 128,
        IntInf.fromInt 16383, IntInf.fromInt 16384, IntInf.fromInt 1000000,
        IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.<< (IntInf.fromInt 1, 0w48),
        IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)
      ]
      val shBytes = SevenZipFormat.encodeSignatureHeader {
        nextHeaderOffset = IntInf.fromInt 4096,
        nextHeaderSize = IntInf.fromInt 512,
        nextHeaderCrc = 0wxDEADBEEF
      }
      val sh = SevenZipFormat.decodeSignatureHeader shBytes
      val badSh = Word8Vector.tabulate (32, fn i => if i = 15 then Word8.xorb (Word8Vector.sub (shBytes, i), 0wxFF) else Word8Vector.sub (shBytes, i))
      val badCrc = (ignore (SevenZipFormat.decodeSignatureHeader badSh); false) handle Fail _ => true
    in
      List.app (fn n =>
        let val enc = SevenZipFormat.encodeRealU64 n
            val (dec, nxt) = SevenZipFormat.decodeRealU64 (enc, 0)
        in check ("REAL_UINT64 " ^ IntInf.toString n, dec = n andalso nxt = Word8Vector.length enc) end) vals;
      check ("SignatureHeader length 32", Word8Vector.length shBytes = 32);
      check ("SignatureHeader roundtrip",
             #majorVersion sh = 0 andalso #minorVersion sh = 4 andalso
             #nextHeaderOffset sh = IntInf.fromInt 4096 andalso
             #nextHeaderSize sh = IntInf.fromInt 512 andalso
             #nextHeaderCrc sh = 0wxDEADBEEF);
      check ("corrupt StartHeader CRC rejected", badCrc)
    end

  fun testMethodsPosixAndDag () =
    let
      val methods = [
        SevenZipFormat.Copy, SevenZipFormat.Delta, SevenZipFormat.Lzma, SevenZipFormat.Lzma2,
        SevenZipFormat.Ppmd, SevenZipFormat.BcjX86, SevenZipFormat.Bcj2, SevenZipFormat.BcjPpc,
        SevenZipFormat.BcjIa64, SevenZipFormat.BcjArm, SevenZipFormat.BcjArmThumb,
        SevenZipFormat.BcjSparc, SevenZipFormat.BcjArm64, SevenZipFormat.BcjRiscV,
        SevenZipFormat.Swap2, SevenZipFormat.Swap4, SevenZipFormat.Deflate,
        SevenZipFormat.Deflate64, SevenZipFormat.Bzip2, SevenZipFormat.Zstd,
        SevenZipFormat.Aes256Sha256
      ]
      val packedAttr = SevenZipFormat.packWinAndPosixAttrs {winAttrs = 0wx20, posixMode = SOME 0wxA1FF}
      val bcj2Folder : SevenZipFormat.folder = {
        coders = [
          {method = SevenZipFormat.Bcj2, numInStreams = 4, numOutStreams = 1, properties = Word8Vector.fromList []},
          {method = SevenZipFormat.Lzma2, numInStreams = 1, numOutStreams = 1, properties = Word8Vector.fromList [0w16]}
        ],
        bindPairs = [{inIndex = 0, outIndex = 1}],
        packedStreamIndices = [4, 1, 2, 3],
        unpackSizes = [IntInf.fromInt 1000, IntInf.fromInt 800],
        unpackCrc = SOME 0wx12345678
      }
      val {finalOutIndex, order} = SevenZipFormat.validateFolderDag {folder = bcj2Folder, maxCoders = 16}
      val cyclicFolder : SevenZipFormat.folder = {
        coders = [
          {method = SevenZipFormat.Copy, numInStreams = 2, numOutStreams = 1, properties = Word8Vector.fromList []},
          {method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 2, properties = Word8Vector.fromList []}
        ],
        bindPairs = [{inIndex = 0, outIndex = 1}, {inIndex = 2, outIndex = 0}],
        packedStreamIndices = [1],
        unpackSizes = [IntInf.fromInt 10, IntInf.fromInt 10, IntInf.fromInt 10],
        unpackCrc = NONE
      }
      val cycRejected = (ignore (SevenZipFormat.validateFolderDag {folder = cyclicFolder, maxCoders = 16}); false) handle Fail _ => true
    in
      List.app (fn m => check ("method roundtrip " ^ SevenZipFormat.methodName m,
                               SevenZipFormat.methodFromBytes (SevenZipFormat.methodToBytes m) = m)) methods;
      check ("POSIX 0x8000 S_IFLNK roundtrip", SevenZipFormat.extractPosixMode packedAttr = SOME 0wxA1FF);
      check ("plain DOS attrs has NONE posixMode", SevenZipFormat.extractPosixMode 0wx20 = NONE);
      check ("BCJ2 DAG order [1, 0] finalOut=0", finalOutIndex = 0 andalso order = [1, 0]);
      check ("cyclic Coder DAG rejected", cycRejected)
    end

  fun testPlainHeaderRoundTrip () =
    let
      val t1 = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000000)
      val utfName = "docs/" ^ Utf8.implode [0x65E5, 0x672C, 0x8A9E, 0x2E, 0x74, 0x78, 0x74]
      val folder : SevenZipFormat.folder = {
        coders = [{method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 1, properties = Word8Vector.fromList []}],
        bindPairs = [], packedStreamIndices = [0],
        unpackSizes = [IntInf.fromInt 15], unpackCrc = SOME 0wx11223344
      }
      val nh0 = SevenZipFormat.PlainHeader {
        archiveProperties = [{id = 0wx77, data = Byte.stringToBytes "archprop"}],
        additionalStreams = NONE,
        mainStreams = SOME {
          packPos = IntInf.fromInt 0, packSizes = [IntInf.fromInt 15], packCrcs = [],
          folders = [folder], numUnpackStreamsPerFolder = [2],
          subStreamSizes = [IntInf.fromInt 10, IntInf.fromInt 5],
          subStreamCrcs = [SOME 0wxAAAA0001, SOME 0wxBBBB0002]
        },
        files = [
          {name = utfName, kind = SevenZipFormat.File, hasStream = true, size = IntInf.fromInt 10,
           crc32 = SOME 0wxAAAA0001, ctime = SOME t1, atime = SOME t1, mtime = SOME t1,
           winAttrs = SOME 0wx20, posixMode = SOME 0wx81A4, startPos = NONE},
          {name = "lnk", kind = SevenZipFormat.Symlink, hasStream = true, size = IntInf.fromInt 5,
           crc32 = SOME 0wxBBBB0002, ctime = NONE, atime = NONE, mtime = SOME t1,
           winAttrs = SOME 0wx20, posixMode = SOME 0wxA1FF, startPos = NONE},
          {name = "empty_dir", kind = SevenZipFormat.Directory, hasStream = false, size = IntInf.fromInt 0,
           crc32 = NONE, ctime = NONE, atime = NONE, mtime = SOME t1,
           winAttrs = SOME 0wx10, posixMode = SOME 0wx41ED, startPos = NONE},
          {name = "gone.txt", kind = SevenZipFormat.AntiItem, hasStream = false, size = IntInf.fromInt 0,
           crc32 = NONE, ctime = NONE, atime = NONE, mtime = NONE,
           winAttrs = NONE, posixMode = NONE, startPos = NONE}
        ],
        unknownFileProperties = []
      }
      val raw = SevenZipFormat.encodeNextHeader nh0
      val nh1 = SevenZipFormat.decodeNextHeader {rawBytes = raw, maxEntries = SOME 100, maxCodersPerFolder = 16}
    in
      case nh1 of
        SevenZipFormat.PlainHeader ph =>
          (check ("4 files roundtrip", List.length (#files ph) = 4);
           check ("UTF-16LE CJK filename preserved", #name (List.nth (#files ph, 0)) = utfName);
           check ("Symlink kind preserved", #kind (List.nth (#files ph, 1)) = SevenZipFormat.Symlink);
           check ("Directory kind preserved", #kind (List.nth (#files ph, 2)) = SevenZipFormat.Directory);
           check ("AntiItem kind preserved", #kind (List.nth (#files ph, 3)) = SevenZipFormat.AntiItem);
           check ("ArchiveProperties preserved", List.length (#archiveProperties ph) = 1))
      | _ => check ("expected PlainHeader", false)
    end

  val tests =
    Test.describe "7z/format" [
      Test.it "real-u64-and-signature-header" testRealU64AndSignature,
      Test.it "methods-posix-and-folder-dag" testMethodsPosixAndDag,
      Test.it "plain-header-utf16-times-anti-roundtrip" testPlainHeaderRoundTrip
    ]
end

structure SevenZipFormatMain = Main (struct val name = "7z/format" val tests = SevenZipFormatTests.tests end)
val () = SevenZipFormatMain.main ()
