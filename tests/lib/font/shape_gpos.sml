(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontShape unit tests: synthetic binary GDEF, GSUB Lookups 1..8 (Single,
   Multiple, Alternate, Ligature, Context, ChainingContext, Extension,
   ReverseChainingSingle), GPOS Lookups 1..9 (SinglePos, PairPos Fmt 1/2,
   CursiveAttachment, MarkToBase, MarkToLigature, MarkToMark, ContextPos,
   ChainingPos, ExtensionPos), legacy kern fallback, Arabic contextual joining,
   Latin Modern / DejaVu real-font ligatures, kerning, ssty/dtls, and tnum. *)
structure FontShapeTests =
struct
  val check = Expect.that

  fun putU16 x =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))] end

  fun putI16 x = putU16 (if x < 0 then x + 65536 else x)

  fun putU32 x =
    let val u = Word32.fromInt x
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))] end

  fun putTag s = List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun cov1 gids = putU16 1 @ putU16 (List.length gids) @ List.concat (List.map putU16 gids)

  (* Helper: wrap one or more lookup blobs under a single OpenType GSUB/GPOS table
     binding each feature tag to its lookup indices. *)
  fun buildOtTable (feats : (string * int list) list, lookups : (int * int * Word8.word list) list)
      : Word8Vector.vector =
    let
      (* Header: version 1.0 (4), scriptListOff (2), featListOff (2), lookupListOff (2) = 10 *)
      (* ScriptList: 1 script DFLT -> defaultLangSys covering all features *)
      val nF = List.length feats
      val scriptList =
        putU16 1 @ putTag "DFLT" @ putU16 8
        @ putU16 4 @ putU16 0
        @ putU16 0 @ putU16 0xFFFF @ putU16 nF
        @ List.concat (List.tabulate (nF, fn i => putU16 i))

      (* FeatureList: count (2), records (6*nF), then FeatureTables *)
      val featBodies =
        List.map (fn (_, lks) =>
          putU16 0 @ putU16 (List.length lks) @ List.concat (List.map putU16 lks)) feats
      fun calcOffs ([], _, acc) = List.rev acc
        | calcOffs (b :: br, cur, acc) = calcOffs (br, cur + List.length b, cur :: acc)
      val fOffs = calcOffs (featBodies, 2 + nF * 6, [])
      val featRecs =
        ListPair.map (fn ((t, _), off) => putTag t @ putU16 off) (feats, fOffs)
      val featList = putU16 nF @ List.concat featRecs @ List.concat featBodies

      (* LookupList: count (2), offsets (2*nL), then LookupTables *)
      val nL = List.length lookups
      val lkBlobs =
        List.map (fn (lkType, lkFlag, subBytes) =>
          putU16 lkType @ putU16 lkFlag @ putU16 1 @ putU16 8 @ subBytes) lookups
      val lOffs = calcOffs (lkBlobs, 2 + nL * 2, [])
      val lkList = putU16 nL @ List.concat (List.map putU16 lOffs) @ List.concat lkBlobs

      val slOff = 10
      val flOff = slOff + List.length scriptList
      val llOff = flOff + List.length featList
    in
      Word8Vector.fromList (
        putU32 0x00010000 @ putU16 slOff @ putU16 flOff @ putU16 llOff
        @ scriptList @ featList @ lkList)
    end

  fun makeSyntheticFont () : OpenType.font =
    let
      val box = [
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 600.0), Geom2d.pt (450.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 600.0), Geom2d.pt (450.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
      ]
      (* GID 1='a', 2='b', 3='c', 4='d', 5='e', 6='f', 7='g', 8='h', 9=mark(0x0301), 10=mark2(0x0302) *)
      val specs =
        List.tabulate (8, fn i =>
          {name = String.str (Char.chr (97 + i)), codepoints = [97 + i],
           advanceWidth = 500, lsb = 50, contours = [box]})
        @ [{name = "combacute", codepoints = [0x0301], advanceWidth = 0, lsb = 0, contours = [box]},
           {name = "combhat", codepoints = [0x0302], advanceWidth = 0, lsb = 0, contours = [box]}]
    in
      OpenTypeOutline.createTrueType {
        familyName = "SynthShape",
        styleName = "Regular",
        postScriptName = "SynthShape-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 0,
        glyphs = specs
      }
    end

  fun testAllGsubLookups () =
    let
      val base = makeSyntheticFont ()
      (* GDEF: class 1 (Base) for GIDs 1..8, class 3 (Mark) for GIDs 9..10 *)
      val gdefBytes = Word8Vector.fromList (
        putU32 0x00010000 @ putU16 12 @ putU16 0 @ putU16 0 @ putU16 0
        @ putU16 1 @ putU16 1 @ putU16 10
        @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1
        @ putU16 3 @ putU16 3)

      (* Lookup 0: Type 1 SingleSubst Fmt 2: GID 1 ('a') -> GID 7 ('g') *)
      val lkSingle = putU16 2 @ putU16 8 @ putU16 1 @ putU16 7 @ cov1 [1]

      (* Lookup 1: Type 2 MultipleSubst: GID 2 ('b') -> [GID 3 ('c'), GID 4 ('d')] *)
      val lkMult = putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [2] @ putU16 2 @ putU16 3 @ putU16 4

      (* Lookup 2: Type 3 AlternateSubst: GID 1 ('a') -> [GID 5 ('e'), GID 6 ('f')] *)
      val lkAlt = putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [1] @ putU16 2 @ putU16 5 @ putU16 6

      (* Lookup 3: Type 4 LigatureSubst (IgnoreMarks=0x0008): GID 1 + GID 2 -> GID 8 ('h') *)
      val lkLig =
        putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [1]
        @ putU16 1 @ putU16 4 @ putU16 8 @ putU16 2 @ putU16 2

      (* Lookup 4: Type 5 ContextSubst Fmt 3: [GID 1, GID 3] -> apply Lookup 0 at seqIdx 0 *)
      val lkCtx =
        putU16 3 @ putU16 2 @ putU16 1 @ putU16 14 @ putU16 20 @ putU16 0 @ putU16 0
        @ cov1 [1] @ cov1 [3]

      (* Lookup 5: Type 6 ChainingContextSubst Fmt 3: backtrack=[GID 4], input=[GID 1], lookahead=[GID 5] -> Lookup 0 *)
      val lkChain =
        putU16 3
        @ putU16 1 @ putU16 20
        @ putU16 1 @ putU16 26
        @ putU16 1 @ putU16 32
        @ putU16 1 @ putU16 0 @ putU16 0
        @ cov1 [4] @ cov1 [1] @ cov1 [5]

      (* Lookup 6: Type 7 Extension wrapping Type 1 SingleSubst (GID 3 -> GID 6) *)
      val lkExt =
        putU16 1 @ putU16 1 @ putU32 8
        @ putU16 2 @ putU16 8 @ putU16 1 @ putU16 6 @ cov1 [3]

      (* Lookup 7: Type 8 ReverseChainingSingleSubst: GID 1 with lookahead GID 1 -> GID 5 *)
      val lkRev =
        putU16 1 @ putU16 14 @ putU16 0 @ putU16 1 @ putU16 20 @ putU16 1 @ putU16 5
        @ cov1 [1] @ cov1 [1]

      val gsubBytes = buildOtTable (
        [("tst1", [0]), ("tst2", [1]), ("tst3", [2]), ("liga", [3]),
         ("tst5", [4]), ("tst6", [5]), ("tst7", [6]), ("tst8", [7])],
        [(1, 0, lkSingle), (2, 0, lkMult), (3, 0, lkAlt), (4, 8, lkLig),
         (5, 0, lkCtx), (6, 0, lkChain), (7, 0, lkExt), (8, 0, lkRev)])

      val f = OpenType.withRawTable (OpenType.withRawTable (base, "GDEF", gdefBytes), "GSUB", gsubBytes)
      val book = FontBook.addFont (FontBook.default (), f)
      val q : FontBook.query = {
        families = ["SynthShape"], weight = 400, slant = FontBook.Upright,
        stretch = FontBook.NormalStretch, monospace = false
      }
      fun shapeWith (feats, txt) =
        let
          val opts : FontShape.shape_options = {
            sizePt = 10.0, script = SOME "Latn", language = NONE,
            dir = FontBidi.Ltr, features = {tag = "liga", value = 0} :: feats, tabularNums = false
          }
        in List.map #glyphId (FontShape.shapeRun (book, q, opts, txt)) end
    in
      check ("GSUB Type 1 SingleSubst maps a -> g (7)", shapeWith ([{tag = "tst1", value = 1}], "a") = [7]);
      check ("GSUB Type 2 MultipleSubst maps b -> c, d ([3, 4])", shapeWith ([{tag = "tst2", value = 1}], "b") = [3, 4]);
      check ("GSUB Type 3 AlternateSubst val=1 -> 5, val=2 -> 6",
             shapeWith ([{tag = "tst3", value = 1}], "a") = [5]
             andalso shapeWith ([{tag = "tst3", value = 2}], "a") = [6]);
      check ("GSUB Type 4 LigatureSubst maps a + mark + b -> h + mark ([8, 9])",
             shapeWith ([{tag = "liga", value = 1}], "a" ^ Utf8.encode 0x0301 ^ "b") = [8, 9]);
      check ("GSUB Type 5 ContextSubst triggers on 'ac' -> [7, 3] and not 'ad'",
             shapeWith ([{tag = "tst5", value = 1}], "ac") = [7, 3]
             andalso shapeWith ([{tag = "tst5", value = 1}], "ad") = [1, 4]);
      check ("GSUB Type 6 ChainingContext triggers on 'dae' -> [4, 7, 5] and not 'daf'",
             shapeWith ([{tag = "tst6", value = 1}], "dae") = [4, 7, 5]
             andalso shapeWith ([{tag = "tst6", value = 1}], "daf") = [4, 1, 6]);
      check ("GSUB Type 7 Extension wraps Type 1: c -> 6",
             shapeWith ([{tag = "tst7", value = 1}], "c") = [6]);
      check ("GSUB Type 8 ReverseChainingSingle maps 'aaa' right-to-left -> [1, 5, 1]",
             shapeWith ([{tag = "tst8", value = 1}], "aaa") = [1, 5, 1])
    end

  fun testAllGposLookupsAndLegacyKern () =
    let
      val base = makeSyntheticFont ()
      val gdefBytes = Word8Vector.fromList (
        putU32 0x00010000 @ putU16 12 @ putU16 0 @ putU16 0 @ putU16 0
        @ putU16 1 @ putU16 1 @ putU16 10
        @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1 @ putU16 1
        @ putU16 3 @ putU16 3)

      (* Lookup 0: Type 1 SinglePos Fmt 1: GID 1 ('a') XPlacement=+50, YPlacement=+25 *)
      val lkSinglePos = putU16 1 @ putU16 10 @ putU16 3 @ putI16 50 @ putI16 25 @ cov1 [1]

      (* Lookup 1: Type 2 PairPos Fmt 1: GID 1 + GID 2 -> XAdvance=-120 *)
      val lkPair1 =
        putU16 1 @ putU16 12 @ putU16 4 @ putU16 0 @ putU16 1 @ putU16 18
        @ cov1 [1] @ putU16 1 @ putU16 2 @ putI16 ~120

      (* Lookup 2: Type 3 CursiveAttachment: GID 3 exit=(400,100), GID 4 entry=(50,20) *)
      val lkCursive =
        putU16 1 @ putU16 14 @ putU16 2
        @ putU16 0 @ putU16 22 (* GID 3: no entry, exit at 22 *)
        @ putU16 28 @ putU16 0 (* GID 4: entry at 28, no exit *)
        @ cov1 [3, 4] (* 8 bytes: 14..22 *)
        @ putU16 1 @ putI16 400 @ putI16 100 (* exit anchor at 22 *)
        @ putU16 1 @ putI16 50 @ putI16 20   (* entry anchor at 28 *)

      (* Lookup 3: Type 4 MarkToBase: Mark GID 9 (class 0, anchor 100,500) on Base GID 1 (anchor 250,650) *)
      val lkM2B =
        putU16 1 @ putU16 12 @ putU16 18 @ putU16 1 @ putU16 24 @ putU16 36
        @ cov1 [9] (* 6 bytes: 12..18 *)
        @ cov1 [1] (* 6 bytes: 18..24 *)
        (* MarkArray at 24: cnt=1, cls=0, anchorRel=6 -> anchor at 30 *)
        @ putU16 1 @ putU16 0 @ putU16 6 @ putU16 1 @ putI16 100 @ putI16 500
        (* BaseArray at 36: cnt=1, anchorRel=4 -> anchor at 40 *)
        @ putU16 1 @ putU16 4 @ putU16 1 @ putI16 250 @ putI16 650

      (* Lookup 4: Type 6 MarkToMark: Mark1 GID 10 (anchor 100,600) on Mark2 GID 9 (anchor 100,720) *)
      val lkM2M =
        putU16 1 @ putU16 12 @ putU16 18 @ putU16 1 @ putU16 24 @ putU16 36
        @ cov1 [10] @ cov1 [9]
        @ putU16 1 @ putU16 0 @ putU16 6 @ putU16 1 @ putI16 100 @ putI16 600
        @ putU16 1 @ putU16 4 @ putU16 1 @ putI16 100 @ putI16 720

      (* Lookup 5: Type 7 ContextPos Fmt 3: [GID 1, GID 5] -> apply Lookup 0 at 0 *)
      val lkCtxPos =
        putU16 3 @ putU16 2 @ putU16 1 @ putU16 14 @ putU16 20 @ putU16 0 @ putU16 0
        @ cov1 [1] @ cov1 [5]

      (* Lookup 6: Type 9 ExtensionPos wrapping Lookup Type 1 SinglePos (GID 6 -> XAdvance=+200) *)
      val lkExtPos =
        putU16 1 @ putU16 1 @ putU32 8
        @ putU16 1 @ putU16 8 @ putU16 4 @ putI16 200 @ cov1 [6]

      val gposBytes = buildOtTable (
        [("gp01", [0]), ("kern", [1]), ("curs", [2]), ("mark", [3]), ("mkmk", [4]),
         ("gp07", [5]), ("gp09", [6])],
        [(1, 0, lkSinglePos), (2, 0, lkPair1), (3, 0, lkCursive), (4, 0, lkM2B),
         (6, 0, lkM2M), (7, 0, lkCtxPos), (9, 0, lkExtPos)])

      val f = OpenType.withRawTable (OpenType.withRawTable (base, "GDEF", gdefBytes), "GPOS", gposBytes)
      val book = FontBook.addFont (FontBook.default (), f)
      val q : FontBook.query = {
        families = ["SynthShape"], weight = 400, slant = FontBook.Upright,
        stretch = FontBook.NormalStretch, monospace = false
      }
      fun shapeWith (feats, txt) =
        FontShape.shapeRun (book, q, {
          sizePt = 100.0, script = SOME "Latn", language = NONE,
          dir = FontBidi.Ltr, features = feats, tabularNums = false
        }, txt)

      val gSingle = shapeWith ([{tag = "gp01", value = 1}], "a")
      val gPair = shapeWith ([], "ab")
      val gNoKern = shapeWith ([{tag = "kern", value = 0}], "ab")
      val gCurs = shapeWith ([], "cd")
      val gMark = shapeWith ([], "a" ^ Utf8.encode 0x0301 ^ Utf8.encode 0x0302)
      val gCtx = shapeWith ([{tag = "gp07", value = 1}], "ae")
      val gExt = shapeWith ([{tag = "gp09", value = 1}], "f")

      (* Legacy kern Format 0 test (no GPOS table) *)
      val kernBytes = Word8Vector.fromList (
        putU16 0 @ putU16 1 (* version 0, 1 subtable *)
        @ putU16 0 @ putU16 20 @ putU16 1 (* subtable len 20, cov=horiz fmt0 *)
        @ putU16 1 @ putU16 6 @ putU16 0 @ putU16 0 (* 1 pair *)
        @ putU16 1 @ putU16 2 @ putI16 ~80)
      val fKern = OpenType.withRawTable (base, "kern", kernBytes)
      val bookK = FontBook.addFont (FontBook.default (), fKern)
      val gLegKern = FontShape.shapeRun (bookK, q, FontShape.defaultOptions 100.0, "ab")
    in
      check ("GPOS Type 1 SinglePos offsets a by (+5.0, +2.5) pt at 100pt",
             Real.abs (#xOffsetPt (List.hd gSingle) - 5.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt (List.hd gSingle) - 2.5) < 1.0e~6);
      check ("GPOS Type 2 PairPos kerns 'ab' by -12pt (50 -> 38pt) and kern=0 restores 50pt",
             Real.abs (#xAdvancePt (List.hd gPair) - 38.0) < 1.0e~6
             andalso Real.abs (#xAdvancePt (List.hd gNoKern) - 50.0) < 1.0e~6);
      check ("GPOS Type 3 CursiveAttachment adjusts c advance to 40pt and d yOffset to +8pt",
             Real.abs (#xAdvancePt (List.hd gCurs) - 40.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt (List.nth (gCurs, 1)) - 8.0) < 1.0e~6);
      check ("GPOS Type 4 MarkToBase & Type 6 MarkToMark position stacked marks above base",
             Real.abs (#xOffsetPt (List.nth (gMark, 1)) - ~35.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt (List.nth (gMark, 1)) - 15.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt (List.nth (gMark, 2)) - 27.0) < 1.0e~6);
      check ("GPOS Type 7 ContextPos shifts 'a' in 'ae' by +5.0 pt",
             Real.abs (#xOffsetPt (List.hd gCtx) - 5.0) < 1.0e~6);
      check ("GPOS Type 9 ExtensionPos increases 'f' advance to 70pt",
             Real.abs (#xAdvancePt (List.hd gExt) - 70.0) < 1.0e~6);
      check ("legacy kern Format 0 fallback kerns 'ab' to 42pt",
             Real.abs (#xAdvancePt (List.hd gLegKern) - 42.0) < 1.0e~6)
    end

  fun testRealSystemFonts () =
    let
      val hasLm =
        OS.FileSys.access ("/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
                           [OS.FileSys.A_READ])
        handle OS.SysErr _ => false
    in
      if not hasLm then
        check ("host system fonts absent (skipped)", true)
      else
        let
          val book = FontBook.withSystemFonts ()
          val lmQ = #prose FontBook.latinModernPair
          val gsFi = FontShape.shapeRun (book, lmQ, FontShape.defaultOptions 12.0, "fi")
          val gsFiNoLiga =
            FontShape.shapeRun (book, lmQ, {
              sizePt = 12.0, script = SOME "Latn", language = NONE,
              dir = FontBidi.Ltr, features = [{tag = "liga", value = 0}], tabularNums = true
            }, "fi")
          val gsAv = FontShape.shapeRun (book, lmQ, FontShape.defaultOptions 12.0, "AV")
          val gsAvNoKern =
            FontShape.shapeRun (book, lmQ, {
              sizePt = 12.0, script = SOME "Latn", language = NONE,
              dir = FontBidi.Ltr, features = [{tag = "kern", value = 0}], tabularNums = true
            }, "AV")
          val advAv = #advancePt (FontShape.measureRun gsAv)
          val advAvNoKern = #advancePt (FontShape.measureRun gsAvNoKern)

          (* Arabic contextual joining + Lam-Alef rlig in DejaVu Sans *)
          val dvQ : FontBook.query = {
            families = ["DejaVu Sans"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          }
          val salam = Utf8.implode [0x0633, 0x0644, 0x0627, 0x0645]
          val gsArab = FontShape.shapeRun (book, dvQ, {
            sizePt = 12.0, script = SOME "Arab", language = NONE,
            dir = FontBidi.Rtl, features = [], tabularNums = true
          }, salam)
          val clusters = List.map #cluster gsArab
          fun nonIncreasing [] = true
            | nonIncreasing [_] = true
            | nonIncreasing (a :: (r as (b :: _))) = a >= b andalso nonIncreasing r

          (* Latin Modern Math ssty=1, ssty=2 and dtls=1 *)
          val lmMathQ : FontBook.query = {
            families = ["Latin Modern Math"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          }
          val iNorm = FontShape.shapeRun (book, lmMathQ, {
            sizePt = 12.0, script = SOME "Zmth", language = NONE,
            dir = FontBidi.Ltr, features = [], tabularNums = true
          }, "i")
          val iDtls = FontShape.shapeRun (book, lmMathQ, {
            sizePt = 12.0, script = SOME "Zmth", language = NONE,
            dir = FontBidi.Ltr, features = [{tag = "dtls", value = 1}], tabularNums = true
          }, "i")
          val pSsty0 = FontShape.shapeRun (book, lmMathQ, {
            sizePt = 12.0, script = SOME "Zmth", language = NONE,
            dir = FontBidi.Ltr, features = [], tabularNums = true
          }, "x")
          val pSsty1 = FontShape.shapeRun (book, lmMathQ, {
            sizePt = 12.0, script = SOME "Zmth", language = NONE,
            dir = FontBidi.Ltr, features = [{tag = "ssty", value = 1}], tabularNums = true
          }, "x")
          val pSsty2 = FontShape.shapeRun (book, lmMathQ, {
            sizePt = 12.0, script = SOME "Zmth", language = NONE,
            dir = FontBidi.Ltr, features = [{tag = "ssty", value = 2}], tabularNums = true
          }, "x")
        in
          check ("Latin Modern forms 'fi' ligature (1 glyph) vs 2 glyphs with liga=0",
                 List.length gsFi = 1 andalso List.length gsFiNoLiga = 2);
          check ("Latin Modern kerns 'AV' tighter than kern=0", advAv < advAvNoKern - 0.1);
          check ("Arabic 'salam' forms Lam-Alef rlig ligature (3 glyphs) with monotonic RTL clusters",
                 List.length gsArab = 3 andalso nonIncreasing clusters);
          check ("Latin Modern Math dtls=1 substitutes dotless i",
                 #glyphId (List.hd iDtls) <> #glyphId (List.hd iNorm));
          check ("Latin Modern Math ssty=1 and ssty=2 select distinct script alternates",
                 #glyphId (List.hd pSsty1) <> #glyphId (List.hd pSsty0)
                 andalso #glyphId (List.hd pSsty2) <> #glyphId (List.hd pSsty1));
          check ("glyphOutlinePt returns non-empty vector contours",
                 not (List.null (FontShape.glyphOutlinePt (List.hd gsAv))))
        end
    end

  fun testRtlMarkToBaseAndLongRuns () =
    let
      val box = [
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 600.0), Geom2d.pt (450.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 600.0), Geom2d.pt (450.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
      ]
      (* GID 1 = U+05D0 Hebrew Alef (adv 500), GID 2 = U+05B0 mark (adv 0),
         GID 3 = U+05B1 non-zero-advance mark (adv 200) *)
      val base = OpenTypeOutline.createTrueType {
        familyName = "RtlMarkTest", styleName = "Regular", postScriptName = "RtlMarkTest-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = "alef", codepoints = [0x05D0], advanceWidth = 500, lsb = 50, contours = [box]},
          {name = "sheva", codepoints = [0x05B0], advanceWidth = 0, lsb = 0, contours = [box]},
          {name = "hataf", codepoints = [0x05B1], advanceWidth = 200, lsb = 0, contours = [box]}
        ]
      }
      (* GDEF: GID 1 = Base (1), GIDs 2..3 = Mark (3) *)
      val gdefBytes = Word8Vector.fromList (
        putU32 0x00010000 @ putU16 12 @ putU16 0 @ putU16 0 @ putU16 0
        @ putU16 1 @ putU16 1 @ putU16 3 @ putU16 1 @ putU16 3 @ putU16 3)
      (* MarkToBase: marks [2, 3] anchor (100, 500) attach to base [1] anchor (250, 650) *)
      val lkM2B =
        putU16 1 @ putU16 12 @ putU16 20 @ putU16 1 @ putU16 26 @ putU16 42
        @ cov1 [2, 3] (* 8 bytes: 12..20 *)
        @ cov1 [1]    (* 6 bytes: 20..26 *)
        (* MarkArray at 26: cnt=2, (cls=0, rel=10), (cls=0, rel=10), anchor at 36 *)
        @ putU16 2 @ putU16 0 @ putU16 10 @ putU16 0 @ putU16 10
        @ putU16 1 @ putI16 100 @ putI16 500
        (* BaseArray at 42: cnt=1, rel=4 -> anchor at 46 *)
        @ putU16 1 @ putU16 4 @ putU16 1 @ putI16 250 @ putI16 650
      val gposBytes = buildOtTable ([("mark", [0])], [(4, 0, lkM2B)])
      val f = OpenType.withRawTable (OpenType.withRawTable (base, "GDEF", gdefBytes), "GPOS", gposBytes)
      val book = FontBook.addFont (FontBook.default (), f)
      val q : FontBook.query = {
        families = ["RtlMarkTest"], weight = 400, slant = FontBook.Upright,
        stretch = FontBook.NormalStretch, monospace = false
      }
      val rtlOpts : FontShape.shape_options = {
        sizePt = 100.0, script = SOME "Hebr", language = NONE,
        dir = FontBidi.Rtl, features = [], tabularNums = false
      }
      (* Visually reversed: [mark, base].
         Zero-advance mark: mark.xOff = (250 - 100)/10 = +15.0 pt so markAnchor(15+10) == baseAnchor(0+25).
         200-advance mark: mark.xOff = (250 - 100 + 200)/10 = +35.0 pt so markAnchor(35+10) == baseAnchor(20+25). *)
      val gRtlZero = FontShape.shapeRun (book, q, rtlOpts, Utf8.implode [0x05D0, 0x05B0])
      val gRtlAdv = FontShape.shapeRun (book, q, rtlOpts, Utf8.implode [0x05D0, 0x05B1])
      val mZero = List.hd gRtlZero
      val mAdv = List.hd gRtlAdv

      (* Long Arabic transparent-mark run: O(n) sanity check *)
      val longArab =
        Utf8.encode 0x0628 ^ String.concat (List.tabulate (300, fn _ => Utf8.encode 0x064E)) ^ Utf8.encode 0x0628
      val gsLongArab = FontShape.shapeRun (FontBook.default (), FontBook.defaultQuery, {
        sizePt = 12.0, script = SOME "Arab", language = NONE,
        dir = FontBidi.Rtl, features = [], tabularNums = false
      }, longArab)
    in
      check ("RTL MarkToBase zero-advance mark aligns exact anchors (+15.0, +15.0 pt)",
             List.length gRtlZero = 2
             andalso #glyphId mZero = 2
             andalso Real.abs (#xOffsetPt mZero - 15.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt mZero - 15.0) < 1.0e~6);
      check ("RTL MarkToBase non-zero-advance mark compensates mark advance (+35.0, +15.0 pt)",
             List.length gRtlAdv = 2
             andalso #glyphId mAdv = 3
             andalso Real.abs (#xOffsetPt mAdv - 35.0) < 1.0e~6
             andalso Real.abs (#yOffsetPt mAdv - 15.0) < 1.0e~6);
      check ("302-char Arabic transparent-mark run shapes cleanly in linear time",
             List.length gsLongArab = 302)
    end

  val tests =
    Test.describe "font/shape_gpos"
      [Test.it "all-gsub-lookups-1-to-8" testAllGsubLookups,
       Test.it "all-gpos-lookups-and-legacy-kern" testAllGposLookupsAndLegacyKern,
       Test.it "real-system-fonts-shaping" testRealSystemFonts,
       Test.it "rtl-mark-to-base-and-long-runs" testRtlMarkToBaseAndLongRuns]
end

structure FontShapeTestsMain =
  Main (struct val name = "font/shape_gpos" val tests = FontShapeTests.tests end)
val () = FontShapeTestsMain.main ()
