(* libraries: test/unit unicode compress geom2d *)
(* OpenType M3 tests: head/hhea/hmtx (short numberOfHMetrics), vhea/vmtx,
   OS/2 fsType permissions & v2 metrics, post v1.0/v2.0/v3.0 & Fixed 16.16 italicAngle,
   name UTF-16BE (incl. astral surrogates) & MacRoman, and cmap formats 0, 4 (delta +
   idRangeOffset glyphIdArray), 6, 12 (UCS-4), and 14 (UVS default & non-default). *)
structure OpenTypeMetricsCmapTests =
struct
  val check = Expect.that

  fun u8 n = [Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))]
  fun u16 n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun u24 n =
    let val w = Word.fromInt n
    in [Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))),
        Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun u32 n =
    let val w = Word32.fromInt n
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))] end
  fun u32w (w : Word32.word) =
    [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
     Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))]

  fun baseFont () =
    OpenTypeOutline.createTrueType {
      familyName = "Base",
      styleName = "Regular",
      postScriptName = "Base-Regular",
      unitsPerEm = 2048,
      ascender = 1600,
      descender = ~400,
      lineGap = 100,
      glyphs = [
        {name = "A", codepoints = [65], advanceWidth = 1200, lsb = 80, contours = []},
        {name = "B", codepoints = [66], advanceWidth = 1100, lsb = 60, contours = []},
        {name = "customGlyph", codepoints = [67], advanceWidth = 1100, lsb = 40, contours = []},
        {name = "D", codepoints = [68], advanceWidth = 1100, lsb = ~20, contours = []}
      ]
    }

  fun patchU16 (v, off, n) =
    let
      val bs = u16 n
      val b0 = List.nth (bs, 0) and b1 = List.nth (bs, 1)
    in
      Word8Vector.tabulate (Word8Vector.length v, fn i =>
        if i = off then b0 else if i = off + 1 then b1 else Word8Vector.sub (v, i))
    end

  fun testHmtxVmtxOs2Post () =
    let
      val f0 = baseFont ()
      val m = OpenType.metrics f0
      val () = check ("unitsPerEm = 2048", #unitsPerEm m = 2048)
      val () = check ("ascender = 1600", #ascender m = 1600)
      val () = check ("descender = ~400", #descender m = ~400)
      val () = check ("lineGap = 100", #lineGap m = 100)
      val () = check ("numGlyphs = 5", OpenType.glyphCount f0 = 5)
      val () = check ("weightClass = SOME 400", #weightClass m = SOME 400)
      val () = check ("xHeight present", Option.isSome (#xHeight m))
      val () = check ("capHeight present", Option.isSome (#capHeight m))

      (* Compact hmtx with numberOfHMetrics = 2 < numGlyphs = 5 *)
      val hheaOld = Option.valOf (OpenType.rawTable (f0, "hhea"))
      val hhea2 = patchU16 (hheaOld, 34, 2)
      val hmtx2 = Word8Vector.fromList (List.concat [
        u16 1024, u16 100,       (* GID 0: adv=1024, lsb=100 *)
        u16 1100, u16 50,        (* GID 1: adv=1100, lsb=50 *)
        u16 30, u16 65516, u16 0 (* GID 2..4 trailing LSBs: 30, -20, 0 sharing adv=1100 *)
      ])
      val fHmtx = OpenType.parse (OpenType.toBytes (
        OpenType.withRawTable (OpenType.withRawTable (f0, "hhea", hhea2), "hmtx", hmtx2)))
      val () = check ("compact hmtx GID 0", OpenType.horizontalMetric (fHmtx, 0) = {advanceWidth = 1024, lsb = 100})
      val () = check ("compact hmtx GID 2 reuses adv", OpenType.horizontalMetric (fHmtx, 2) = {advanceWidth = 1100, lsb = 30})
      val () = check ("compact hmtx GID 3 signed lsb", OpenType.horizontalMetric (fHmtx, 3) = {advanceWidth = 1100, lsb = ~20})

      (* Optional vhea/vmtx *)
      val () = check ("verticalMetric absent by default", OpenType.verticalMetric (f0, 0) = NONE)
      val vheaBytes = Word8Vector.fromList (List.concat [
        u32w 0wx00010000, List.tabulate (30, fn _ => 0w0), u16 2
      ])
      val vmtxBytes = Word8Vector.fromList (List.concat [
        u16 2000, u16 120,
        u16 1800, u16 90,
        u16 80, u16 65526, u16 50
      ])
      val fVmtx = OpenType.withRawTable (OpenType.withRawTable (f0, "vhea", vheaBytes), "vmtx", vmtxBytes)
      val () = check ("vmtx GID 0", OpenType.verticalMetric (fVmtx, 0) = SOME {advanceHeight = 2000, tsb = 120})
      val () = check ("vmtx GID 3 trailing tsb", OpenType.verticalMetric (fVmtx, 3) = SOME {advanceHeight = 1800, tsb = ~10})

      (* OS/2 fsType permissions bits 1, 2, 3, 8, 9 *)
      val os2Orig = Option.valOf (OpenType.rawTable (f0, "OS/2"))
      fun permsFor fs = OpenType.embeddingPermissions (OpenType.withRawTable (f0, "OS/2", patchU16 (os2Orig, 8, fs)))
      val () = check ("fsType 0x0000 installable",
                      permsFor 0x0000 = {fsType = 0, embeddable = true, subsettable = true, bitmapOnly = false})
      val () = check ("fsType 0x0002 restricted",
                      permsFor 0x0002 = {fsType = 2, embeddable = false, subsettable = true, bitmapOnly = false})
      val () = check ("fsType 0x0004 preview/print",
                      permsFor 0x0004 = {fsType = 4, embeddable = true, subsettable = true, bitmapOnly = false})
      val () = check ("fsType 0x0108 editable + no subsetting",
                      permsFor 0x0108 = {fsType = 0x0108, embeddable = true, subsettable = false, bitmapOnly = false})
      val () = check ("fsType 0x0202 restricted + bitmapOnly",
                      permsFor 0x0202 = {fsType = 0x0202, embeddable = false, subsettable = true, bitmapOnly = true})

      (* post v2.0 Mac + custom Pascal names, post v1.0, post v3.0, negative Fixed italicAngle -12.5 *)
      val () = check ("post v2.0 .notdef", OpenType.glyphName (f0, 0) = SOME ".notdef")
      val () = check ("post v2.0 standard A", OpenType.glyphName (f0, 1) = SOME "A")
      val () = check ("post v2.0 custom Pascal name", OpenType.glyphName (f0, 3) = SOME "customGlyph")
      val postV1 = Word8Vector.fromList (List.concat [
        u32w 0wx00010000,
        (* -12.5 in Fixed 16.16 = (-13 << 16) | 32768 = 0xFFF38000 *)
        u32w 0wxFFF38000,
        List.tabulate (24, fn _ => 0w0)
      ])
      val fPost1 = OpenType.withRawTable (f0, "post", postV1)
      val () = check ("post v1.0 italicAngle = ~12.5",
                      Real.abs (#italicAngle (OpenType.metrics fPost1) - ~12.5) < 1.0e~6)
      val () = check ("post v1.0 GID 3 = space", OpenType.glyphName (fPost1, 3) = SOME "space")
      val postV3 = Word8Vector.fromList (List.concat [u32w 0wx00030000, List.tabulate (28, fn _ => 0w0)])
      val fPost3 = OpenType.withRawTable (f0, "post", postV3)
      val () = check ("post v3.0 returns NONE", OpenType.glyphName (fPost3, 1) = NONE)
    in
      ()
    end

  fun testNameEncodings () =
    let
      val f0 = baseFont ()
      (* Include UTF-8 non-ASCII (e-acute U+00E9 + astral grinning face U+1F600) in Platform 3 & MacRoman *)
      val eAcute = Utf8.encode 0x00E9
      val grin = Utf8.encode 0x1F600
      val famText = "Caf" ^ eAcute ^ " " ^ grin
      val macText = "Caf" ^ eAcute
      val recs : OpenType.name_record list = [
        {platformId = 1, encodingId = 0, languageId = 0, nameId = 1, text = macText},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 1, text = famText},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 2, text = "Bold"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 6, text = "Cafe-Bold"}
      ]
      val f1 = OpenType.parse (OpenType.toBytes (OpenType.withNames (f0, recs)))
      val () = check ("name familyName prefers Platform 3 UTF-16BE incl. surrogate pair",
                      OpenType.familyName f1 = SOME famText)
      val () = check ("name styleName = Bold", OpenType.styleName f1 = SOME "Bold")
      val () = check ("name postScriptName = Cafe-Bold", OpenType.postScriptName f1 = SOME "Cafe-Bold")
      val macRec = List.find (fn r => #platformId r = 1 andalso #nameId r = 1) (OpenType.names f1)
      val () = check ("MacRoman 0x8E round-trips to U+00E9",
                      case macRec of SOME r => #text r = macText | NONE => false)
    in
      ()
    end

  fun testCmapAllFormats () =
    let
      val f0 = baseFont ()

      (* 1. Format 0 (byte encoding) *)
      val fmt0Sub = List.concat [
        u16 0, u16 262, u16 0,
        List.tabulate (256, fn i => if i = 65 then 0w1 else if i = 66 then 0w2 else 0w0)
      ]
      val cmap0 = Word8Vector.fromList (List.concat [u16 0, u16 1, u16 1, u16 0, u32 12, fmt0Sub])
      val fFmt0 = OpenType.withRawTable (f0, "cmap", cmap0)
      val () = check ("cmap Format 0 hits & misses",
                      OpenType.glyphId (fFmt0, 65) = SOME 1
                      andalso OpenType.glyphId (fFmt0, 66) = SOME 2
                      andalso OpenType.glyphId (fFmt0, 67) = NONE
                      andalso OpenType.cmapEntries fFmt0 = [(65, 1), (66, 2)])

      (* 2. Format 6 (trimmed table) *)
      val fmt6Sub = List.concat [u16 6, u16 16, u16 0, u16 65, u16 3, u16 2, u16 0, u16 4]
      val cmap6 = Word8Vector.fromList (List.concat [u16 0, u16 1, u16 1, u16 0, u32 12, fmt6Sub])
      val fFmt6 = OpenType.withRawTable (f0, "cmap", cmap6)
      val () = check ("cmap Format 6 lookup",
                      OpenType.glyphId (fFmt6, 65) = SOME 2
                      andalso OpenType.glyphId (fFmt6, 66) = NONE
                      andalso OpenType.glyphId (fFmt6, 67) = SOME 4
                      andalso OpenType.cmapEntries fFmt6 = [(65, 2), (67, 4)])

      (* 3. Format 4 with BOTH idRangeOffset = 0 AND idRangeOffset <> 0 (with non-zero idDelta!) *)
      (* Seg 0: [65..67], idDelta = 10, idRangeOffset = 4 (points past seg 1's ro into glyphIdArray)
            glyphIdArray = [1, 0, 65530] ->
            65: (1 + 10) mod 65536 = 11
            66: raw=0 -> unmapped (NONE)!
            67: (65530 + 10) mod 65536 = 4!
         Seg 1: [0xFFFF..0xFFFF], idDelta = 1, idRangeOffset = 0 *)
      val fmt4Sub = List.concat [
        u16 4, u16 (16 + 2 * 8 + 3 * 2), u16 0,
        u16 4, u16 4, u16 1, u16 0,
        u16 67, u16 0xFFFF,          (* endCode *)
        u16 0,                       (* reservedPad *)
        u16 65, u16 0xFFFF,          (* startCode *)
        u16 10, u16 1,               (* idDelta *)
        u16 4,  u16 0,               (* idRangeOffset *)
        u16 1,  u16 0, u16 65530     (* glyphIdArray *)
      ]
      val cmap4 = Word8Vector.fromList (List.concat [u16 0, u16 1, u16 3, u16 1, u32 12, fmt4Sub])
      val fFmt4 = OpenType.withRawTable (f0, "cmap", cmap4)
      val () = check ("cmap Format 4 idRangeOffset + idDelta mod 65536",
                      OpenType.glyphId (fFmt4, 65) = SOME 11
                      andalso OpenType.glyphId (fFmt4, 66) = NONE
                      andalso OpenType.glyphId (fFmt4, 67) = SOME 4
                      andalso OpenType.cmapEntries fFmt4 = [(65, 11), (67, 4)])

      (* 4. Format 12 (astral UCS-4) + Format 14 (UVS default + non-default) + subtable priority *)
      val fWithAstral = OpenType.withCmapEntries (f0, [
        (65, 1), (66, 2), (67, 3), (0x1F600, 4), (0x1F601, 5)
      ])
      val () = check ("withCmapEntries BMP + astral Format 12 lookup",
                      OpenType.glyphId (fWithAstral, 65) = SOME 1
                      andalso OpenType.glyphId (fWithAstral, 0x1F600) = SOME 4
                      andalso OpenType.glyphId (fWithAstral, 0x1F601) = SOME 5
                      andalso OpenType.glyphId (fWithAstral, 0x1F602) = NONE
                      andalso OpenType.cmapEntries fWithAstral = [(65, 1), (66, 2), (67, 3), (0x1F600, 4), (0x1F601, 5)])

      (* Format 14 UVS alongside Format 4:
         VS = 0xFE0E: default range [65..66] (uses base cmap), non-default (67 -> GID 9) *)
      val fmt4Base = List.concat [
        u16 4, u16 32, u16 0,
        u16 4, u16 4, u16 1, u16 0,
        u16 67, u16 0xFFFF, u16 0,
        u16 65, u16 0xFFFF,
        u16 (65536 - 64), u16 1,
        u16 0, u16 0
      ]
      val defUvsOff = 10 + 11 (* 21 *)
      val nonDefUvsOff = defUvsOff + 8 (* 29 *)
      val fmt14Sub = List.concat [
        u16 14, u32 (nonDefUvsOff + 9), u32 1,
        u24 0xFE0E, u32 defUvsOff, u32 nonDefUvsOff,
        (* defaultUVS: 1 range [65, add=1 -> 65..66] *)
        u32 1, u24 65, u8 1,
        (* nonDefaultUVS: 1 mapping (67 -> GID 9) *)
        u32 1, u24 67, u16 9
      ]
      val off4 = 4 + 2 * 8
      val off14 = off4 + List.length fmt4Base
      val cmap14 = Word8Vector.fromList (List.concat [
        u16 0, u16 2,
        u16 0, u16 5, u32 off14,
        u16 3, u16 1, u32 off4,
        fmt4Base, fmt14Sub
      ])
      val fUvs = OpenType.withRawTable (f0, "cmap", cmap14)
      val () = check ("cmap Format 14 does not shadow Format 4 base",
                      OpenType.glyphId (fUvs, 65) = SOME 1 andalso OpenType.glyphId (fUvs, 67) = SOME 3)
      val () = check ("cmap Format 14 default UVS",
                      OpenType.glyphIdVariation (fUvs, 65, 0xFE0E) = SOME 1
                      andalso OpenType.glyphIdVariation (fUvs, 66, 0xFE0E) = SOME 2)
      val () = check ("cmap Format 14 non-default UVS",
                      OpenType.glyphIdVariation (fUvs, 67, 0xFE0E) = SOME 9)
      val () = check ("cmap Format 14 unknown selector / unmapped cp -> NONE",
                      OpenType.glyphIdVariation (fUvs, 65, 0xFE0F) = NONE
                      andalso OpenType.glyphIdVariation (fUvs, 68, 0xFE0E) = NONE)

      (* 5. Format 13 (many-to-one range mapping): [65..67] -> GID 2, [0x1F600..0x1F601] -> GID 4 *)
      val fmt13Sub = List.concat [
        u16 13, u16 0, u32 (16 + 2 * 12), u32 0, u32 2,
        u32 65, u32 67, u32 2,
        u32 0x1F600, u32 0x1F601, u32 4
      ]
      val cmap13 = Word8Vector.fromList (List.concat [u16 0, u16 1, u16 3, u16 10, u32 12, fmt13Sub])
      val fFmt13 = OpenType.withRawTable (f0, "cmap", cmap13)
      val () = check ("cmap Format 13 many-to-one lookup and entries",
                      OpenType.glyphId (fFmt13, 65) = SOME 2
                      andalso OpenType.glyphId (fFmt13, 66) = SOME 2
                      andalso OpenType.glyphId (fFmt13, 67) = SOME 2
                      andalso OpenType.glyphId (fFmt13, 68) = NONE
                      andalso OpenType.glyphId (fFmt13, 0x1F600) = SOME 4
                      andalso OpenType.glyphId (fFmt13, 0x1F601) = SOME 4
                      andalso OpenType.cmapEntries fFmt13 = [(65, 2), (66, 2), (67, 2), (0x1F600, 4), (0x1F601, 4)])

      (* 6. Large scattered BMP cmap (> 65535 bytes in Format 4) cleanly falls back to Format 12 *)
      val scatteredBmp = List.tabulate (9000, fn i => (32 + i * 2, 1 + (i mod 4)))
      val fBigBmp = OpenType.parse (OpenType.toBytes (OpenType.withCmapEntries (f0, scatteredBmp)))
      val () = check ("large scattered BMP cmap (>64KB fmt4) falls back cleanly to Format 12",
                      OpenType.glyphId (fBigBmp, 32) = SOME 1
                      andalso OpenType.glyphId (fBigBmp, 32 + 8999 * 2) = SOME 4
                      andalso OpenType.glyphId (fBigBmp, 33) = NONE
                      andalso List.length (OpenType.cmapEntries fBigBmp) = 9000)
    in
      ()
    end

  val tests =
    Test.describe "opentype/metrics_cmap"
      [Test.it "hmtx-vmtx-os2-post" testHmtxVmtxOs2Post,
       Test.it "name-utf16be-and-macroman" testNameEncodings,
       Test.it "cmap-formats-0-4-6-12-14" testCmapAllFormats]
end

structure OpenTypeMetricsCmapTestsMain =
  Main (struct val name = "opentype/metrics_cmap" val tests = OpenTypeMetricsCmapTests.tests end)
val () = OpenTypeMetricsCmapTestsMain.main ()
