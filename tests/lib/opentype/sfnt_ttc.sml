(* libraries: test/unit unicode compress geom2d *)
(* OpenType M3 tests: sfnt versions (TrueType, Apple 'true', OTTO CFF/CFF2),
   table sorting, 4-byte padding, head.checkSumAdjustment (0xB1B0AFBA),
   verifyChecksums, TTC v1/v2 parsing & shared-table serialization,
   and table-preserving rawTable/withRawTable/removeTable operations. *)
structure OpenTypeSfntTtcTests =
struct
  val check = Expect.that

  fun u16Bytes n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end

  fun u32Bytes (w : Word32.word) =
    [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))]

  fun rectContour (x0, y0, x1, y1) =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  fun makeSampleTT (fam, ps, adv) =
    OpenTypeOutline.createTrueType {
      familyName = fam,
      styleName = "Regular",
      postScriptName = ps,
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 0,
      glyphs = [
        {name = "A", codepoints = [65], advanceWidth = adv, lsb = 50,
         contours = [rectContour (50.0, 0.0, 550.0, 700.0)]},
        {name = "B", codepoints = [66], advanceWidth = adv, lsb = 40,
         contours = [rectContour (40.0, 0.0, 500.0, 700.0)]}
      ]
    }

  fun makeSampleCff (fam, ps) =
    OpenTypeOutline.createCff {
      familyName = fam,
      styleName = "Regular",
      postScriptName = ps,
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 0,
      glyphs = [
        {name = "A", codepoints = [65], advanceWidth = 600, lsb = 50,
         contours = [rectContour (50.0, 0.0, 550.0, 700.0)]}
      ]
    }

  fun testSfntFlavorsAndChecksums () =
    let
      val tt = makeSampleTT ("RuneTT", "RuneTT-Regular", 600)
      val ttBytes = OpenType.toBytes tt
      val () = check ("TrueType flavor", OpenType.flavor tt = OpenType.TrueType)
      val () = check ("TrueType verifyChecksums", OpenType.verifyChecksums ttBytes)
      val () = check ("sfnt tables sorted lexicographically",
                      let
                        val tags = OpenType.tableTags tt
                        fun isSorted [] = true
                          | isSorted [_] = true
                          | isSorted (a :: b :: r) = String.compare (a, b) = LESS andalso isSorted (b :: r)
                      in isSorted tags end)

      (* Tampering any payload byte breaks verifyChecksums *)
      val lastIdx = Word8Vector.length ttBytes - 5
      val tampered = Word8Vector.tabulate (Word8Vector.length ttBytes, fn i =>
        if i = lastIdx then Word8.xorb (Word8Vector.sub (ttBytes, i), 0w1)
        else Word8Vector.sub (ttBytes, i))
      val () = check ("tampered byte fails verifyChecksums", not (OpenType.verifyChecksums tampered))

      (* Tampering head.checkSumAdjustment fails verifyChecksums *)
      val tampered0 = Word8Vector.tabulate (Word8Vector.length ttBytes, fn i =>
        if i = 20 then Word8.xorb (Word8Vector.sub (ttBytes, i), 0wx80)
        else Word8Vector.sub (ttBytes, i))
      val () = check ("tampered directory fails verifyChecksums", not (OpenType.verifyChecksums tampered0))

      (* Apple 'true' sfntVersion (0x74727565) parses as TrueType and re-emits checksum-valid *)
      val appleBytes = Word8Vector.tabulate (Word8Vector.length ttBytes, fn i =>
        case i of
          0 => 0wx74 | 1 => 0wx72 | 2 => 0wx75 | 3 => 0wx65
        | _ => Word8Vector.sub (ttBytes, i))
      val appleFont = OpenType.parse appleBytes
      val () = check ("Apple 'true' parsed as TrueType", OpenType.flavor appleFont = OpenType.TrueType)
      val appleReserialized = OpenType.toBytes appleFont
      val () = check ("Apple 'true' reserialized preserves 'true' magic",
                      Word8Vector.sub (appleReserialized, 0) = 0wx74
                      andalso Word8Vector.sub (appleReserialized, 1) = 0wx72
                      andalso Word8Vector.sub (appleReserialized, 2) = 0wx75
                      andalso Word8Vector.sub (appleReserialized, 3) = 0wx65)
      val () = check ("Apple 'true' reserialized passes verifyChecksums",
                      OpenType.verifyChecksums appleReserialized)

      (* OTTO CFF & CFF2 flavors *)
      val cff = makeSampleCff ("RuneCFF", "RuneCFF-Regular")
      val cffBytes = OpenType.toBytes cff
      val () = check ("CFF flavor", OpenType.flavor cff = OpenType.Cff)
      val () = check ("CFF verifyChecksums", OpenType.verifyChecksums cffBytes)
      val cff2Font = OpenType.withRawTable (OpenType.removeTable (cff, "CFF "), "CFF2",
                                            Word8Vector.fromList [0w2, 0w0, 0w5, 0w0, 0w0])
      val () = check ("OTTO with CFF2 only reports Cff2 flavor", OpenType.flavor cff2Font = OpenType.Cff2)
      val cff2Parsed = OpenType.parse (OpenType.toBytes cff2Font)
      val () = check ("CFF2 round-trip flavor preserved", OpenType.flavor cff2Parsed = OpenType.Cff2)
    in
      ()
    end

  fun testTablePreservingModification () =
    let
      val f0 = makeSampleTT ("ModFont", "ModFont-Regular", 600)
      val customPayload = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5] (* non-multiple of 4 *)
      val f1 = OpenType.withRawTable (f0, "CUST", customPayload)
      val () = check ("rawTable finds inserted CUST", OpenType.rawTable (f1, "CUST") = SOME customPayload)
      val b1 = OpenType.toBytes f1
      val () = check ("unaligned custom table passes verifyChecksums", OpenType.verifyChecksums b1)
      val f2 = OpenType.parse b1
      val () = check ("unaligned custom table length preserved across round-trip",
                      OpenType.rawTable (f2, "CUST") = SOME customPayload)
      val f3 = OpenType.removeTable (f2, "CUST")
      val () = check ("removeTable deletes CUST", OpenType.rawTable (f3, "CUST") = NONE)
      val () = check ("removed table stays checksum-valid", OpenType.verifyChecksums (OpenType.toBytes f3))
    in
      ()
    end

  fun testTtcCollections () =
    let
      val f1 = makeSampleTT ("FamilyOne", "FamilyOne-Regular", 600)
      val f2 = OpenType.withNames (f1, [
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 1, text = "FamilyTwo"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 2, text = "Alt"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 6, text = "FamilyTwo-Alt"}
      ])
      val singleCol = OpenType.parseCollection (OpenType.toBytes f1)
      val () = check ("parseCollection accepts single sfnt as 1-face vector",
                      Vector.length singleCol = 1
                      andalso OpenType.familyName (Vector.sub (singleCol, 0)) = SOME "FamilyOne")

      val ttcBytes = OpenType.toCollectionBytes (Vector.fromList [f1, f2])
      val sumStandalone = Word8Vector.length (OpenType.toBytes f1) + Word8Vector.length (OpenType.toBytes f2)
      val () = check ("TTC header starts with ttcf",
                      Word8Vector.sub (ttcBytes, 0) = 0wx74
                      andalso Word8Vector.sub (ttcBytes, 1) = 0wx74
                      andalso Word8Vector.sub (ttcBytes, 2) = 0wx63
                      andalso Word8Vector.sub (ttcBytes, 3) = 0wx66)
      val () = check ("TTC shares identical tables (smaller than sum of standalone sfnts)",
                      Word8Vector.length ttcBytes < sumStandalone)

      val faces = OpenType.parseCollection ttcBytes
      val () = check ("parseCollection returns 2 faces", Vector.length faces = 2)
      val r1 = Vector.sub (faces, 0)
      val r2 = Vector.sub (faces, 1)
      val () = check ("TTC face 0 family", OpenType.familyName r1 = SOME "FamilyOne")
      val () = check ("TTC face 1 family", OpenType.familyName r2 = SOME "FamilyTwo")
      val () = check ("TTC face 1 style", OpenType.styleName r2 = SOME "Alt")
      val () = check ("TTC face 1 cmap intact", OpenType.glyphId (r2, 65) = SOME 1)
      val () = check ("TTC extracted face serializes checksum-valid",
                      OpenType.verifyChecksums (OpenType.toBytes r1)
                      andalso OpenType.verifyChecksums (OpenType.toBytes r2))

      (* TTC version 2 header (majorVersion = 2) also parses cleanly *)
      val ttcV2 = Word8Vector.tabulate (Word8Vector.length ttcBytes, fn i =>
        if i = 5 then 0w2 else Word8Vector.sub (ttcBytes, i))
      val facesV2 = OpenType.parseCollection ttcV2
      val () = check ("TTC v2 parses cleanly",
                      Vector.length facesV2 = 2
                      andalso OpenType.familyName (Vector.sub (facesV2, 1)) = SOME "FamilyTwo")
    in
      ()
    end

  val tests =
    Test.describe "opentype/sfnt_ttc"
      [Test.it "sfnt-flavors-and-checksums" testSfntFlavorsAndChecksums,
       Test.it "table-preserving-modification" testTablePreservingModification,
       Test.it "ttc-collections-v1-v2-sharing" testTtcCollections]
end

structure OpenTypeSfntTtcTestsMain =
  Main (struct val name = "opentype/sfnt_ttc" val tests = OpenTypeSfntTtcTests.tests end)
val () = OpenTypeSfntTtcTestsMain.main ()
