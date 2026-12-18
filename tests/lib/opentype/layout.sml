(* libraries: test/unit unicode compress geom2d *)
(* OpenType M5 tests: OpenTypeLayout (legacy kern Format 0 & Apple AAT kern,
   GPOS kern PairPos Format 1 & Format 2 with ClassDef Format 1/2 and Extension Type 9,
   GDEF GlyphClassDef Format 1 & 2, GSUB/GPOS featureTags, fvar variationAxes,
   and GSUB applySimpleSubstitutions Types 1, 2, 4 + Type 7 Extension). *)
structure OpenTypeLayoutTests =
struct
  val check = Expect.that

  fun u16 n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun u32 n =
    let val w = Word32.fromInt n
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))] end
  fun tagB s = List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun fixedB (hi, lo) = u16 hi @ u16 lo

  fun baseFont () =
    OpenTypeOutline.createTrueType {
      familyName = "LayTest", styleName = "Regular", postScriptName = "LayTest-Regular",
      unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
      glyphs = List.tabulate (10, fn i => {
        name = "g" ^ Int.toString (i + 1),
        codepoints = [65 + i], advanceWidth = 500, lsb = 0, contours = []
      })
    }

  fun testLegacyKern () =
    let
      val f0 = baseFont ()
      (* Microsoft kern Format 0: pairs (1,2)=-80, (1,3)=+40, (2,5)=-120 *)
      val sub0 = List.concat [
        u16 0, u16 (6 + 8 + 3 * 6), u16 0x0001, (* ver=0, len=32, cov=fmt0|horiz *)
        u16 3, u16 12, u16 1, u16 6,
        u16 1, u16 2, u16 (65536 - 80),
        u16 1, u16 3, u16 40,
        u16 2, u16 5, u16 (65536 - 120)
      ]
      val kernTbl = Word8Vector.fromList (List.concat [u16 0, u16 1, sub0])
      val f = OpenType.withRawTable (f0, "kern", kernTbl)
      val () = check ("legacy kern (1,2) = ~80", OpenTypeLayout.kerningPair (f, 1, 2) = ~80)
      val () = check ("legacy kern (1,3) = 40", OpenTypeLayout.kerningPair (f, 1, 3) = 40)
      val () = check ("legacy kern (2,5) = ~120", OpenTypeLayout.kerningPair (f, 2, 5) = ~120)
      val () = check ("legacy kern miss = 0", OpenTypeLayout.kerningPair (f, 1, 5) = 0)
    in
      ()
    end

  fun testGposPairPosAndExtension () =
    let
      val f0 = baseFont ()
      (* Build GPOS with 'kern' feature -> Lookup 0 (Type 9 Extension -> Type 2 Format 1)
         and Lookup 1 (Type 2 Format 2 ClassDef Format 1 & Format 2).
         Lookup 0 (Fmt 1, VF1 = 0x0044 = XAdvance + XAdvDevice, VF2 = 0):
           Coverage [1] -> PairSet 0: (2, xAdv = -75, devOff = 0)
         Lookup 1 (Fmt 2, VF1 = 0x0004 = XAdvance, VF2 = 0):
           Coverage [1, 3, 4] (Fmt 2 ranges: [1..1]->0, [3..4]->1)
           ClassDef1 (Fmt 1: start=3, cnt=2 -> [1, 1]) -> GID 3,4 are class 1; GID 1 is class 0
           ClassDef2 (Fmt 2: range [5..6] -> class 1) -> GID 5,6 are class 1
           Matrix 2x2: c0->(0, -30), c1->(0, -90)
           So: (1, 5) -> in Cov, c1=0, c2=1 -> -30!
               (3, 6) -> in Cov, c1=1, c2=1 -> -90!
               (2, 5) -> NOT in Cov -> 0!
               (1, 2) -> Lookup 0 gives -75, Lookup 1 gives c1=0,c2=0 -> 0 => total -75! *)

      (* PairPos Format 1 subtable *)
      (* Header: fmt(2) covOff(2) vf1(2) vf2(2) pairSetCnt(2) pairSetOff0(2) = 12B
         Cov Fmt 1 at 12: fmt(2) cnt(2) g0(2) = 6B -> next 18
         PairSet 0 at 18: pairCnt(2) g2(2) xAdv(2) devOff(2) = 8B -> total 26B *)
      val ppFmt1 = List.concat [
        u16 1, u16 12, u16 0x0044, u16 0, u16 1, u16 18,
        u16 1, u16 1, u16 1,
        u16 1, u16 2, u16 (65536 - 75), u16 0
      ]
      (* Extension Pos subtable (Type 9): fmt=1(2), extType=2(2), extOffset=8(4), followed by ppFmt1 *)
      val extSub = List.concat [u16 1, u16 2, u32 8, ppFmt1]

      (* PairPos Format 2 subtable *)
      (* Header: fmt(2) cov(2) vf1(2) vf2(2) cd1(2) cd2(2) c1Cnt(2) c2Cnt(2) = 16B
         ClassRecords (2*2*2B = 8B) at 16..24: (0, -30, 0, -90)
         Cov Fmt 2 at 24: fmt=2(2) rangeCnt=2(2) [1,1,0](6) [3,4,1](6) = 16B -> 40
         ClassDef1 Fmt 1 at 40: fmt=1(2) start=3(2) cnt=2(2) [1,1](4) = 10B -> 50
         ClassDef2 Fmt 2 at 50: fmt=2(2) rangeCnt=1(2) [5,6,1](6) = 10B -> 60 *)
      val ppFmt2 = List.concat [
        u16 2, u16 24, u16 0x0004, u16 0, u16 40, u16 50, u16 2, u16 2,
        u16 0, u16 (65536 - 30), u16 0, u16 (65536 - 90),
        u16 2, u16 2, u16 1, u16 1, u16 0, u16 3, u16 4, u16 1,
        u16 1, u16 3, u16 2, u16 1, u16 1,
        u16 2, u16 1, u16 5, u16 6, u16 1
      ]

      (* Lookup 0 (type 9, 1 subtable at +8) *)
      val lk0 = List.concat [u16 9, u16 0, u16 1, u16 8, extSub]
      (* Lookup 1 (type 2, 1 subtable at +8) *)
      val lk1 = List.concat [u16 2, u16 0, u16 1, u16 8, ppFmt2]
      (* LookupList: count=2(2), off0=6(2), off1=6+len(lk0)(2), lk0, lk1 *)
      val lkList = List.concat [u16 2, u16 6, u16 (6 + List.length lk0), lk0, lk1]

      (* FeatureList: count=2 ("kern" -> [0,1], "mark" -> []) *)
      (* count(2) + 2*6(12) = 14; feat0 at 14 (params=0, cnt=2, [0,1]) = 8B; feat1 at 22 (0,0) = 4B *)
      val featList = List.concat [
        u16 2,
        tagB "kern", u16 14,
        tagB "mark", u16 22,
        u16 0, u16 2, u16 0, u16 1,
        u16 0, u16 0
      ]
      val scriptList = u16 0 (* 2 bytes *)
      val scriptOff = 10
      val featOff = scriptOff + List.length scriptList
      val lkOff = featOff + List.length featList
      val gposTbl = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 scriptOff, u16 featOff, u16 lkOff,
        scriptList, featList, lkList
      ])
      val f = OpenType.withRawTable (f0, "GPOS", gposTbl)
      val () = check ("GPOS Extension Format 1 pair (1,2) = ~75", OpenTypeLayout.kerningPair (f, 1, 2) = ~75)
      val () = check ("GPOS Format 2 class pair (1,5) = ~30", OpenTypeLayout.kerningPair (f, 1, 5) = ~30)
      val () = check ("GPOS Format 2 class pair (3,6) = ~90", OpenTypeLayout.kerningPair (f, 3, 6) = ~90)
      val () = check ("GPOS Format 2 respects Coverage: (2,5) = 0", OpenTypeLayout.kerningPair (f, 2, 5) = 0)
      val tags = OpenTypeLayout.featureTags f
      val () = check ("featureTags GPOS = [kern, mark]", #gpos tags = ["kern", "mark"] andalso #gsub tags = [])
    in
      ()
    end

  fun testGdefFvarAndGsub () =
    let
      val f0 = baseFont ()

      (* 1. GDEF with GlyphClassDef Format 2:
         [1..2] -> 1 (Base), [3..3] -> 2 (Ligature), [4..5] -> 3 (Mark), [6..6] -> 4 (Component) *)
      val gdefTbl = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 12, u16 0, u16 0, u16 0,
        u16 2, u16 4,
        u16 1, u16 2, u16 1,
        u16 3, u16 3, u16 2,
        u16 4, u16 5, u16 3,
        u16 6, u16 6, u16 4
      ])
      val fGdef = OpenType.withRawTable (f0, "GDEF", gdefTbl)
      val () = check ("GDEF classes",
                      OpenTypeLayout.glyphClass (fGdef, 0) = OpenTypeLayout.ClassUnassigned
                      andalso OpenTypeLayout.glyphClass (fGdef, 1) = OpenTypeLayout.ClassBase
                      andalso OpenTypeLayout.glyphClass (fGdef, 3) = OpenTypeLayout.ClassLigature
                      andalso OpenTypeLayout.glyphClass (fGdef, 5) = OpenTypeLayout.ClassMark
                      andalso OpenTypeLayout.glyphClass (fGdef, 6) = OpenTypeLayout.ClassComponent)

      (* 2. fvar with 2 axes: wght (100..400..900), slnt (-12.5..0.0..0.0) *)
      val fvarTbl = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 16, u16 2, u16 2, u16 20, u16 0, u16 0,
        tagB "wght", fixedB (100, 0), fixedB (400, 0), fixedB (900, 0), u16 0, u16 256,
        tagB "slnt", fixedB (~13, 32768), fixedB (0, 0), fixedB (0, 0), u16 0, u16 257
      ])
      val fFvar = OpenType.withRawTable (f0, "fvar", fvarTbl)
      val axes = OpenTypeLayout.variationAxes fFvar
      val () = check ("fvar 2 axes parsed with exact Fixed 16.16 values",
                      List.length axes = 2 andalso
                      let
                        val a0 = List.nth (axes, 0)
                        val a1 = List.nth (axes, 1)
                      in
                        #tag a0 = "wght" andalso Real.abs (#minValue a0 - 100.0) < 1.0e~6
                        andalso Real.abs (#defaultValue a0 - 400.0) < 1.0e~6
                        andalso Real.abs (#maxValue a0 - 900.0) < 1.0e~6
                        andalso #nameId a0 = 256
                        andalso #tag a1 = "slnt" andalso Real.abs (#minValue a1 - ~12.5) < 1.0e~6
                        andalso #nameId a1 = 257
                      end)

      (* 3. GSUB with:
         - Lookup 0 (Type 1 Single Fmt 2, feature "smcp"): 1 -> 8
         - Lookup 1 (Type 2 Multiple Fmt 1, feature "ccmp"): 2 -> [3, 4]
         - Lookup 2 (Type 7 Extension -> Type 4 Ligature Fmt 1, feature "liga"): [5, 6] -> 9, [5, 6, 7] -> 10 (put 3-glyph first!) *)
      val singleSub = List.concat [
        u16 2, u16 8, u16 1, u16 8, (* fmt=2, cov=8, glyphCnt=1, subst=[8] *)
        u16 1, u16 1, u16 1         (* cov Fmt1: [1] *)
      ]
      val multSub = List.concat [
        u16 1, u16 8, u16 1, u16 14, (* fmt=1, cov=8, seqCnt=1, seqOff0=14 *)
        u16 1, u16 1, u16 2,         (* cov at 8: [2] (6B) *)
        u16 2, u16 3, u16 4          (* seq at 14: [3, 4] *)
      ]
      (* Ligature subtable:
         header (8B): fmt=1, cov=8, ligSetCnt=1, ligSetOff0=14
         cov at 8 (6B): fmt=1, cnt=1, [5]
         ligSet at 14: ligCnt=2, ligOff0=6 (rel to 14 -> 20), ligOff1=14 (rel to 14 -> 28)
         lig0 at 20 (8B): ligGlyph=10, compCnt=3, [6, 7]
         lig1 at 28 (6B): ligGlyph=9,  compCnt=2, [6] *)
      val ligSub = List.concat [
        u16 1, u16 8, u16 1, u16 14,
        u16 1, u16 1, u16 5,
        u16 2, u16 6, u16 14,
        u16 10, u16 3, u16 6, u16 7,
        u16 9, u16 2, u16 6
      ]
      val extLig = List.concat [u16 1, u16 4, u32 8, ligSub]

      val lk0 = List.concat [u16 1, u16 0, u16 1, u16 8, singleSub]
      val lk1 = List.concat [u16 2, u16 0, u16 1, u16 8, multSub]
      val lk2 = List.concat [u16 7, u16 0, u16 1, u16 8, extLig]
      val l0Off = 8
      val l1Off = l0Off + List.length lk0
      val l2Off = l1Off + List.length lk1
      val lkList = List.concat [u16 3, u16 l0Off, u16 l1Off, u16 l2Off, lk0, lk1, lk2]
      (* FeatureList: count=3: ccmp->[1], liga->[2], smcp->[0] *)
      val flHead = 2 + 3 * 6 (* 20 *)
      val featList = List.concat [
        u16 3,
        tagB "ccmp", u16 flHead,
        tagB "liga", u16 (flHead + 6),
        tagB "smcp", u16 (flHead + 12),
        u16 0, u16 1, u16 1,
        u16 0, u16 1, u16 2,
        u16 0, u16 1, u16 0
      ]
      val scriptList = u16 0
      val gsubTbl = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 10, u16 12, u16 (12 + List.length featList),
        scriptList, featList, lkList
      ])
      val fGsub = OpenType.withRawTable (f0, "GSUB", gsubTbl)
      val () = check ("GSUB featureTags = [ccmp, liga, smcp]",
                      #gsub (OpenTypeLayout.featureTags fGsub) = ["ccmp", "liga", "smcp"])
      val () = check ("GSUB Single (smcp)",
                      OpenTypeLayout.applySimpleSubstitutions (fGsub, ["smcp"], [1, 2, 1]) = [8, 2, 8])
      val () = check ("GSUB Multiple (ccmp)",
                      OpenTypeLayout.applySimpleSubstitutions (fGsub, ["ccmp"], [1, 2, 5]) = [1, 3, 4, 5])
      val () = check ("GSUB Extension Ligature (liga) longest-first",
                      OpenTypeLayout.applySimpleSubstitutions (fGsub, ["liga"], [5, 6, 7, 5, 6, 1]) = [10, 9, 1])
      val () = check ("GSUB combined features in LookupList order",
                      OpenTypeLayout.applySimpleSubstitutions (fGsub, ["liga", "ccmp", "smcp"], [1, 2, 5, 6]) = [8, 3, 4, 9])
    in
      ()
    end

  fun testLayoutPrimitivesAndBug29 () =
    let
      val extOverflow = Word8Vector.fromList (List.concat [
        u16 0, u16 0, u16 1, u16 4, [0wx40, 0wx00, 0wx00, 0wx00]
      ])
      val extZero = Word8Vector.fromList (List.concat [
        u16 0, u16 0, u16 1, u16 7, [0w0, 0w0, 0w0, 0w0]
      ])
      val extValid = Word8Vector.fromList (List.concat [
        u16 0, u16 0,
        u16 1, u16 7, [0w0, 0w0, 0w0, 0w8],
        u16 1, u16 4, [0w0, 0w0, 0w0, 0w8]
      ])
      val f0 = baseFont ()
      (* GSUB with Type 7 self-referential extension (extRel = 0) and overflow extRel >= 2^30 *)
      val flHead = 2 + 6
      val featList = List.concat [u16 1, tagB "liga", u16 flHead, u16 0, u16 1, u16 0]
      val lkBad = List.concat [u16 7, u16 0, u16 2, u16 10, u16 18,
                               u16 1, u16 7, [0w0, 0w0, 0w0, 0w0],
                               u16 1, u16 4, [0wx40, 0wx00, 0wx00, 0wx00]]
      val lkList = List.concat [u16 1, u16 4, lkBad]
      val badGsub = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 10, u16 12, u16 (12 + List.length featList),
        u16 0, featList, lkList
      ])
      val fBad = OpenType.withRawTable (f0, "GSUB", badGsub)
      (* Valid GSUB Alternate (Type 3) lookup for applyGlyphFeature *)
      val cov1 = List.concat [u16 1, u16 1, u16 2]
      val altSet = List.concat [u16 2, u16 8, u16 9]
      val altSub = List.concat [u16 1, u16 8, u16 1, u16 (8 + List.length cov1), cov1, altSet]
      val lkAlt = List.concat [u16 3, u16 0, u16 1, u16 8, altSub]
      val featAlt = List.concat [u16 1, tagB "ssty", u16 8, u16 0, u16 1, u16 0]
      val gsubAlt = Word8Vector.fromList (List.concat [
        u16 1, u16 0, u16 10, u16 12, u16 (12 + List.length featAlt),
        u16 0, featAlt, u16 1, u16 4, lkAlt
      ])
      val fAlt = OpenType.withRawTable (f0, "GSUB", gsubAlt)
    in
      check ("Bug #29: readExtensionSubtable rejects u32 >= 2^30 cleanly",
             not (isSome (OpenTypeLayout.readExtensionSubtable (extOverflow, 4))));
      check ("readExtensionSubtable rejects extRel = 0 cleanly",
             not (isSome (OpenTypeLayout.readExtensionSubtable (extZero, 4))));
      check ("Bug #29: applySimpleSubstitutions rejects self-ext and >=2^30 ext without looping",
             OpenTypeLayout.applySimpleSubstitutions (fBad, ["liga"], [1, 2]) = [1, 2]);
      check ("readExtensionSubtable decodes valid offset within bounds",
             case OpenTypeLayout.readExtensionSubtable (extValid, 4) of
               SOME {lookupType = 7, subtableOffset = 12} => true
             | _ => false);
      check ("applyGlyphFeature supports GSUB Type 3 Alternate (ssty=1/2)",
             OpenTypeLayout.applyGlyphFeature (fAlt, ["math", "DFLT"], NONE, "ssty", 1, 2) = 8
             andalso OpenTypeLayout.applyGlyphFeature (fAlt, ["math", "DFLT"], NONE, "ssty", 2, 2) = 9);
      check ("valueRecordSize and isFixedPitch work on base font",
             OpenTypeLayout.valueRecordSize 5 = 4
             andalso not (OpenTypeLayout.isFixedPitch f0))
    end

  val tests =
    Test.describe "opentype/layout"
      [Test.it "legacy-kern-format-0" testLegacyKern,
       Test.it "gpos-pairpos-fmt1-fmt2-extension" testGposPairPosAndExtension,
       Test.it "gdef-fvar-and-gsub-types-1-2-4-7" testGdefFvarAndGsub,
       Test.it "primitives-and-bug29-u32-bounds" testLayoutPrimitivesAndBug29]
end

structure OpenTypeLayoutTestsMain =
  Main (struct val name = "opentype/layout" val tests = OpenTypeLayoutTests.tests end)
val () = OpenTypeLayoutTestsMain.main ()
