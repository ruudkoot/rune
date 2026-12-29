(* libraries: test/unit unicode color *)
(* ICC: negative tests covering every error_code (TruncatedData, InvalidHeader,
   InvalidSignature, UnsupportedVersion, InvalidTagTable, OverlappingTags,
   UnsupportedTag, MissingRequiredTag, IncompatibleSpaces). *)
structure IccNegativeTests =
struct
  val check = Expect.that

  fun w8 (n : int) = Word8.fromInt (n mod 256)
  fun be16 (n : int) = Word8Vector.fromList [w8 (n div 256), w8 n]
  fun be32 (n : int) =
    Word8Vector.fromList [w8 (n div 16777216), w8 (n div 65536), w8 (n div 256), w8 n]
  fun enc4 (s : string) =
    Word8Vector.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun zeros n = Word8Vector.tabulate (n, fn _ => 0w0)

  fun patchBytes (v : Word8Vector.vector, off : int, repl : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val m = Word8Vector.length repl
    in
      Word8Vector.tabulate (n, fn i =>
        if i >= off andalso i < off + m then Word8Vector.sub (repl, i - off)
        else Word8Vector.sub (v, i))
    end

  fun expectValidateCode (label : string, bytes : Word8Vector.vector,
                          expected : Icc.error_code) : unit =
    let
      val okVal =
        case Icc.validate bytes of
          Icc.Invalid {code, ...} => code = expected
        | Icc.Valid _ => false
      val okParse =
        (ignore (Icc.parse bytes); false)
        handle Icc.IccError {code, ...} => code = expected
    in
      check (label, okVal andalso okParse)
    end

  fun expectRaisesCode (label : string, f : unit -> unit, expected : Icc.error_code) : unit =
    let
      val ok =
        (f (); false)
        handle Icc.IccError {code, ...} => code = expected
    in
      check (label, ok)
    end

  fun makeRawProfile (major : int, devCls : string, dataSp : string, pcsSp : string,
                      entries : (string * int * int) list, tailBytes : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val tagCount = List.length entries
      val totalSz = 132 + 12 * tagCount + Word8Vector.length tailBytes
      val hdr = Word8Vector.concat [
        be32 totalSz, zeros 4,
        Word8Vector.fromList [w8 major, 0w0, 0w0, 0w0],
        enc4 devCls, enc4 dataSp, enc4 pcsSp,
        zeros 12, enc4 "acsp", zeros 24, be32 0,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D,
        zeros 48
      ]
      val tbl = Word8Vector.concat (
        be32 tagCount ::
        List.map (fn (s, off, sz) => Word8Vector.concat [enc4 s, be32 off, be32 sz]) entries)
    in
      Word8Vector.concat [hdr, tbl, tailBytes]
    end

  fun headerAndSignatureErrors () =
    let
      val validSrgb = Icc.toBytes (Icc.srgbProfile ())
      val badSize = patchBytes (validSrgb, 0, be32 (Word8Vector.length validSrgb + 4))
      val badSig = patchBytes (validSrgb, 36, enc4 "NOPE")
      val badVer1 = patchBytes (validSrgb, 8, Word8Vector.fromList [0w1])
      val badVer3 = patchBytes (validSrgb, 8, Word8Vector.fromList [0w3])
      val badVer5 = patchBytes (validSrgb, 8, Word8Vector.fromList [0w5])
      val badCls = patchBytes (validSrgb, 12, enc4 "xxxx")
      val badPcs = patchBytes (validSrgb, 20, enc4 "RGB ")
      val badIntent = patchBytes (validSrgb, 64, be32 9)
    in
      expectValidateCode ("empty buffer -> TruncatedData", zeros 0, Icc.TruncatedData);
      expectValidateCode ("131-byte buffer -> TruncatedData", zeros 131, Icc.TruncatedData);
      expectValidateCode ("profileSize mismatch -> InvalidHeader", badSize, Icc.InvalidHeader);
      expectValidateCode ("bad 'acsp' signature -> InvalidSignature", badSig, Icc.InvalidSignature);
      expectValidateCode ("major version 1 -> UnsupportedVersion", badVer1, Icc.UnsupportedVersion);
      expectValidateCode ("major version 3 -> UnsupportedVersion", badVer3, Icc.UnsupportedVersion);
      expectValidateCode ("major version 5 -> UnsupportedVersion", badVer5, Icc.UnsupportedVersion);
      expectValidateCode ("unknown device class -> InvalidHeader", badCls, Icc.InvalidHeader);
      expectValidateCode ("non-XYZ/Lab PCS on Display -> InvalidHeader", badPcs, Icc.InvalidHeader);
      expectValidateCode ("rendering intent 9 -> InvalidHeader", badIntent, Icc.InvalidHeader)
    end

  fun tagTableAndOverlapErrors () =
    let
      val validSrgb = Icc.toBytes (Icc.srgbProfile ())
      val hugeCount = patchBytes (validSrgb, 128, be32 999999)
      val payload20 = Word8Vector.concat [enc4 "XYZ ", zeros 16]
      val payload32 = Word8Vector.concat [enc4 "XYZ ", zeros 28]

      (* Tag offset inside tag table *)
      val preOff = makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 100, 20)], payload20)
      (* Tag extends past EOF *)
      val pastEof = makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 144, 40)], payload20)
      (* v4 unaligned tag offset (146 mod 4 = 2) *)
      val unalignedV4 = makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 146, 20)], zeros 24)
      (* Duplicate tag signature *)
      val dupSig = makeRawProfile (4, "mntr", "RGB ", "XYZ ",
                                   [("wtpt", 156, 20), ("wtpt", 156, 20)], payload20)
      (* Tag size < 4 *)
      val tinySz = makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 144, 2)], payload20)
      (* Partial overlap: [156, 176) and [164, 184) *)
      val partialOvl = makeRawProfile (4, "mntr", "RGB ", "XYZ ",
                                       [("wtpt", 156, 20), ("bkpt", 164, 20)], payload32)
      (* Same start, different size: [156, 168) and [156, 176) *)
      val subOvl = makeRawProfile (4, "mntr", "RGB ", "XYZ ",
                                   [("wtpt", 156, 12), ("bkpt", 156, 20)], payload32)
      (* Exact shared (offset, size): MUST BE VALID *)
      val sharedOk = makeRawProfile (4, "mntr", "RGB ", "XYZ ",
                                     [("wtpt", 156, 20), ("bkpt", 156, 20)], payload20)
    in
      expectValidateCode ("tag count overflow -> InvalidTagTable", hugeCount, Icc.InvalidTagTable);
      expectValidateCode ("tag offset before tagTableEnd -> InvalidTagTable", preOff, Icc.InvalidTagTable);
      expectValidateCode ("tag past EOF -> InvalidTagTable", pastEof, Icc.InvalidTagTable);
      expectValidateCode ("v4 unaligned tag offset -> InvalidTagTable", unalignedV4, Icc.InvalidTagTable);
      expectValidateCode ("duplicate tag signature -> InvalidTagTable", dupSig, Icc.InvalidTagTable);
      expectValidateCode ("tag size < 4 -> InvalidTagTable", tinySz, Icc.InvalidTagTable);
      expectValidateCode ("partial tag overlap -> OverlappingTags", partialOvl, Icc.OverlappingTags);
      expectValidateCode ("same-start different-size overlap -> OverlappingTags", subOvl, Icc.OverlappingTags);
      check ("exact shared (offset, size) is valid",
             case Icc.validate sharedOk of Icc.Valid _ => true | Icc.Invalid _ => false)
    end

  fun transformAndTagPayloadErrors () =
    let
      val srgb = Icc.srgbProfile ()
      val gray = Icc.sgrayProfile ()
      (* Minimal RGB profile missing TRC/XYZ tags *)
      val emptyRgb = Icc.parse (makeRawProfile (4, "mntr", "RGB ", "XYZ ", [], zeros 0))
      (* Gray profile with unsupported para functionType = 5 *)
      val badPara = Word8Vector.concat [enc4 "para", zeros 4, be16 5, zeros 2, zeros 28]
      val pBadPara = Icc.parse (makeRawProfile (4, "mntr", "GRAY", "XYZ ",
                                                [("kTRC", 144, 40)], badPara))
      (* Gray profile with truncated curv table claiming 100 entries in 16 bytes *)
      val truncCurv = Word8Vector.concat [enc4 "curv", zeros 4, be32 100, zeros 4]
      val pTruncCurv = Icc.parse (makeRawProfile (4, "mntr", "GRAY", "XYZ ",
                                                  [("kTRC", 144, 16)], truncCurv))
      (* DeviceLink profile missing A2B0 *)
      val emptyLink = Icc.parse (makeRawProfile (4, "link", "RGB ", "CMYK", [], zeros 0))
      val srgbToGray = Icc.createTransform {src = srgb, dst = gray, intent = Icc.Perceptual}
    in
      expectRaisesCode ("missing RGB TRC/XYZ -> MissingRequiredTag",
        fn () => ignore (Icc.toPcsXyz (emptyRgb, Icc.Perceptual)), Icc.MissingRequiredTag);
      expectRaisesCode ("unsupported para functionType 5 -> UnsupportedTag",
        fn () => ignore (Icc.toPcsXyz (pBadPara, Icc.Perceptual)), Icc.UnsupportedTag);
      expectRaisesCode ("truncated curv table -> TruncatedData",
        fn () => ignore (Icc.toPcsXyz (pTruncCurv, Icc.Perceptual)), Icc.TruncatedData);
      expectRaisesCode ("DeviceLink toPcsXyz -> IncompatibleSpaces",
        fn () => ignore (Icc.toPcsXyz (emptyLink, Icc.Perceptual)), Icc.IncompatibleSpaces);
      expectRaisesCode ("DeviceLink fromPcsXyz -> IncompatibleSpaces",
        fn () => ignore (Icc.fromPcsXyz (emptyLink, Icc.Perceptual)), Icc.IncompatibleSpaces);
      expectRaisesCode ("DeviceLink missing A2B0 -> MissingRequiredTag",
        fn () => ignore (Icc.createDeviceLinkTransform emptyLink), Icc.MissingRequiredTag);
      expectRaisesCode ("createDeviceLinkTransform on Display -> IncompatibleSpaces",
        fn () => ignore (Icc.createDeviceLinkTransform srgb), Icc.IncompatibleSpaces);
      expectRaisesCode ("wrong channel count to toPcsXyz -> IncompatibleSpaces",
        fn () => ignore (Icc.toPcsXyz (srgb, Icc.Perceptual) (Vector.fromList [0.5, 0.5])),
        Icc.IncompatibleSpaces);
      expectRaisesCode ("applyRgb on RGB->Gray transform -> IncompatibleSpaces",
        fn () => ignore (Icc.applyRgb srgbToGray (0.5, 0.5, 0.5)), Icc.IncompatibleSpaces);
      (* Security: mft1 with >16 channels (e.g. 255ch grid=1 DoS bomb) rejected cleanly *)
      let
        val mft1Bomb = Word8Vector.concat [
          enc4 "mft1", zeros 4,
          Word8Vector.fromList [0w17, 0w3, 0w1, 0w0],
          zeros 36,
          zeros (17 * 256 + 3 + 3 * 256)
        ]
        val pBomb = Icc.parse (makeRawProfile (4, "prtr", "TEST", "XYZ ",
                                               [("A2B0", 144, Word8Vector.length mft1Bomb)],
                                               mft1Bomb))
        (* mAB with inC=1, outC=3, offClut=0 would crash with Subscript if unvalidated *)
        val idCurv = Word8Vector.concat [enc4 "curv", zeros 4, be32 0]
        val mabNoClutMismatch = Word8Vector.concat [
          enc4 "mAB ", zeros 4,
          Word8Vector.fromList [0w1, 0w3, 0w0, 0w0],
          be32 32, be32 0, be32 0, be32 0, be32 0,
          idCurv, idCurv, idCurv
        ]
        val pNoClut = Icc.parse (makeRawProfile (4, "prtr", "GRAY", "XYZ ",
                                                 [("A2B0", 144, Word8Vector.length mabNoClutMismatch)],
                                                 mabNoClutMismatch))
        (* mAB with sub-element offset < 32 (overlapping header) *)
        val mabBadOff = Word8Vector.concat [
          enc4 "mAB ", zeros 4,
          Word8Vector.fromList [0w3, 0w3, 0w0, 0w0],
          be32 16, be32 0, be32 0, be32 0, be32 0,
          idCurv, idCurv, idCurv
        ]
        val pBadOff = Icc.parse (makeRawProfile (4, "prtr", "RGB ", "XYZ ",
                                                 [("A2B0", 144, Word8Vector.length mabBadOff)],
                                                 mabBadOff))
        (* mBA with 3x3+3 matrix when inC <> 3 (DeviceLink 4->4) *)
        val mbaBadMat = Word8Vector.concat [
          enc4 "mBA ", zeros 4,
          Word8Vector.fromList [0w4, 0w4, 0w0, 0w0],
          be32 32, be32 80, be32 0, be32 0, be32 0,
          idCurv, idCurv, idCurv, idCurv,
          zeros 48
        ]
        val pBadMat = Icc.parse (makeRawProfile (4, "link", "CMYK", "CMYK",
                                                 [("A2B0", 144, Word8Vector.length mbaBadMat)],
                                                 mbaBadMat))
      in
        expectRaisesCode ("mft1 with >16 channels -> UnsupportedTag",
          fn () => ignore (Icc.toPcsXyz (pBomb, Icc.Perceptual)), Icc.UnsupportedTag);
        expectRaisesCode ("mAB with offClut=0 and inC<>outC -> TruncatedData",
          fn () => ignore (Icc.toPcsXyz (pNoClut, Icc.Perceptual)), Icc.TruncatedData);
        expectRaisesCode ("mAB with sub-element offset < 32 -> TruncatedData",
          fn () => ignore (Icc.toPcsXyz (pBadOff, Icc.Perceptual)), Icc.TruncatedData);
        expectRaisesCode ("mBA with matrix and inC<>3 -> TruncatedData",
          fn () => ignore (Icc.createDeviceLinkTransform pBadMat), Icc.TruncatedData)
      end
    end

  val tests =
    Test.describe "icc/negative"
      [Test.it "header-and-signature-errors" headerAndSignatureErrors,
       Test.it "tag-table-and-overlap-errors" tagTableAndOverlapErrors,
       Test.it "transform-and-tag-payload-errors" transformAndTagPayloadErrors]
end

structure IccNegativeTestsMain =
  Main (struct val name = "icc/negative" val tests = IccNegativeTests.tests end)
val () = IccNegativeTestsMain.main ()
