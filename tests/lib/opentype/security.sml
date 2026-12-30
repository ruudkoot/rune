(* libraries: test/unit unicode compress geom2d *)
(* OpenType security & resilience tests:
   - Composite glyph recursion cap (depth 32 OK, depth 33 and cycles -> RecursionLimitExceeded)
   - CFF Type 2 subroutine recursion cap (depth 64 OK, depth 65 and cycles -> RecursionLimitExceeded)
   - Truncated headers/tables, invalid magic, zero unitsPerEm/numGlyphs, missing required tables,
     out-of-bounds directory/loca/glyf/cmap/CFF indices, and flag repeat overflow. *)
structure OpenTypeSecurityTests =
struct
  val check = Expect.that

  fun u8 n = [Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))]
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
  fun pad4 (bs : Word8.word list) : Word8.word list =
    let val r = List.length bs mod 4 in if r = 0 then bs else bs @ List.tabulate (4 - r, fn _ => 0w0 : Word8.word) end

  fun expectCode (label : string, expected : OpenType.error_code, f : unit -> 'a) : unit =
    let
      val got = (ignore (f ()); NONE)
                handle OpenType.OpenTypeError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun expectAnyOpenTypeError (label : string, f : unit -> 'a) : unit =
    let
      val ok = (ignore (f ()); false)
               handle OpenType.OpenTypeError _ => true
    in
      check (label, ok)
    end

  fun patchU16 (v, off, n) =
    let val bs = u16 n
    in Word8Vector.tabulate (Word8Vector.length v, fn i =>
         if i = off then List.nth (bs, 0)
         else if i = off + 1 then List.nth (bs, 1)
         else Word8Vector.sub (v, i)) end

  fun makeRawTT (glyphs : Word8.word list list) : OpenType.font =
    let
      val n = List.length glyphs
      val base = OpenTypeOutline.createTrueType {
        familyName = "SecTT", styleName = "Regular", postScriptName = "SecTT-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (n, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = [], advanceWidth = 500, lsb = 0, contours = []
        })
      }
      fun pack ([], cur, oa, da) = (List.rev (cur :: oa), Word8Vector.fromList (List.concat (List.rev da)))
        | pack (g :: r, cur, oa, da) =
            let val p = if List.null g then [] else pad4 g
            in pack (r, cur + List.length p, cur :: oa, p :: da) end
      val (offs, glyf) = pack (glyphs, 0, [], [])
      val loca = Word8Vector.fromList (List.concat (List.map (fn o' => u16 (o' div 2)) offs))
      val head = patchU16 (Option.valOf (OpenType.rawTable (base, "head")), 50, 0)
    in
      OpenType.parse (OpenType.toBytes (
        OpenType.withRawTable (OpenType.withRawTable (OpenType.withRawTable (base, "head", head),
                                                      "loca", loca), "glyf", glyf)))
    end

  fun testCompositeRecursionCap () =
    let
      (* Build chain: GID 0 simple triangle; GID k (k=1..33) composite referencing GID (k-1).
         Depth of GID 32 is 32 (allowed); depth of GID 33 is 33 (> 32 -> RecursionLimitExceeded). *)
      val simpleTri = List.concat [
        u16 1, u16 0, u16 0, u16 100, u16 100,
        u16 2, u16 0,
        [0w1, 0w1, 0w1],
        u16 0, u16 100, u16 (65536 - 50),
        u16 0, u16 0, u16 100
      ]
      fun compRef target = List.concat [
        u16 65535, u16 0, u16 0, u16 100, u16 100,
        u16 0x0003, u16 target, u16 1, u16 0
      ]
      val glyphs = simpleTri :: List.tabulate (33, fn i => compRef i)
      val fChain = makeRawTT glyphs
      val o32 = OpenTypeOutline.glyphOutline (fChain, 32)
      val () = check ("composite depth 32 succeeds", List.length (#contours o32) = 1)
      val () = expectCode ("composite depth 33 raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (fChain, 33))

      (* Direct cycle GID 1 -> GID 2 -> GID 1 *)
      val fCycle = makeRawTT [simpleTri, compRef 2, compRef 1]
      val () = expectCode ("composite mutual cycle raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (fCycle, 1))

      (* Binary DAG bomb: depth 20 (<= 32) but 2^20 = 1,048,576 components! *)
      fun compDouble target = List.concat [
        u16 65535, u16 0, u16 0, u16 100, u16 100,
        u16 0x0023, u16 target, u16 0, u16 0,
        u16 0x0003, u16 target, u16 1, u16 0
      ]
      val dagGlyphs = simpleTri :: List.tabulate (20, fn i => compDouble i)
      val fDag = makeRawTT dagGlyphs
      val () = expectCode ("composite binary DAG bomb (2^20 components, depth 20) raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (fDag, 20))
    in
      ()
    end

  fun mkIndex1 items =
    case items of
      [] => [0w0, 0w0]
    | _ =>
        let
          fun offs ([], cur, acc) = List.rev (cur :: acc)
            | offs (it :: r, cur, acc) = offs (r, cur + List.length it, cur :: acc)
          val os = offs (items, 1, [])
        in
          List.concat ([u16 (List.length items), [0w4]] @ List.map u32 os @ items)
        end

  fun dictInt5 n = Word8.fromInt 29 :: u32 n
  fun csInt n =
    if n >= ~107 andalso n <= 107 then u8 (n + 139)
    else Word8.fromInt 28 :: u16 n

  fun makeCffWithGlobalSubrs (charstrings : Word8.word list list, gsubrs : Word8.word list list) =
    let
      val nameIdx = mkIndex1 [[0wx53, 0wx65, 0wx63]]
      val strIdx = mkIndex1 []
      val gSubrIdx = mkIndex1 gsubrs
      val nG = List.length charstrings
      val charset = 0w0 :: List.concat (List.tabulate (nG - 1, fn i => u16 (34 + i)))
      val csIdx = mkIndex1 charstrings
      val privBytes = [0w139, 0w20, 0w139, 0w21]
      fun mkTop (chOff, csOff, prOff) =
        List.concat [dictInt5 chOff, [0w15], dictInt5 csOff, [0w17], dictInt5 4, dictInt5 prOff, [0w18]]
      val topDummy = mkIndex1 [mkTop (0, 0, 0)]
      val base = 4 + List.length nameIdx + List.length topDummy + List.length strIdx + List.length gSubrIdx
      val chOff = base
      val csOff = chOff + List.length charset
      val prOff = csOff + List.length csIdx
      val topIdx = mkIndex1 [mkTop (chOff, csOff, prOff)]
      val cffBytes = Word8Vector.fromList (List.concat [
        [0w1, 0w0, 0w4, 0w4], nameIdx, topIdx, strIdx, gSubrIdx, charset, csIdx, privBytes
      ])
      val baseF = OpenTypeOutline.createCff {
        familyName = "SecCff", styleName = "Regular", postScriptName = "SecCff-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (nG, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = [], advanceWidth = 500, lsb = 0, contours = []
        })
      }
    in
      OpenType.parse (OpenType.toBytes (OpenType.withRawTable (baseF, "CFF ", cffBytes)))
    end

  fun testCffSubrRecursionCap () =
    let
      (* 66 global subrs: subr 0 returns immediately; subr k (k=1..65) calls subr (k-1) then returns.
         Bias for 66 subrs (< 1240) is 107.
         GID 1 calls subr 63 (max depth = 64 -> OK).
         GID 2 calls subr 64 (max depth = 65 -> RecursionLimitExceeded!).
         GID 3 calls subr 65 which calls itself -> RecursionLimitExceeded! *)
      val sub0 = [0w11] (* return *)
      val chainSubrs = List.tabulate (64, fn i => List.concat [csInt (i - 107), [0w29], [0w11]])
      val selfLoop = List.concat [csInt (65 - 107), [0w29], [0w11]]
      val gsubrs = (sub0 :: chainSubrs) @ [selfLoop]
      val cs0 = [0w14]
      val cs1 = List.concat [csInt (63 - 107), [0w29], [0w14]]
      val cs2 = List.concat [csInt (64 - 107), [0w29], [0w14]]
      val cs3 = List.concat [csInt (65 - 107), [0w29], [0w14]]
      val f = makeCffWithGlobalSubrs ([cs0, cs1, cs2, cs3], gsubrs)
      val o1 = OpenTypeOutline.glyphOutline (f, 1)
      val () = check ("CFF subr recursion depth 64 succeeds", List.null (#contours o1))
      val () = expectCode ("CFF subr recursion depth 65 raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (f, 2))
      val () = expectCode ("CFF self-recursive subr raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (f, 3))

      (* Binary subr DAG bomb: depth 25 (<= 64) but 2^25 calls! *)
      val dagSubrs =
        [0w11] :: List.tabulate (25, fn i =>
          List.concat [csInt (i - 107), [0w29], csInt (i - 107), [0w29], [0w11]])
      val csDag = List.concat [csInt (25 - 107), [0w29], [0w14]]
      val fDag = makeCffWithGlobalSubrs ([[0w14], csDag], dagSubrs)
      val () = expectCode ("CFF binary subr DAG bomb (2^25 calls, depth 25) raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (fDag, 1))

      (* Mutual seac recursion cycle: GID 1 ('A'=65) -> 'B'(66), GID 2 ('B'=66) -> 'A'(65) *)
      val csSeacA = List.concat [csInt 0, csInt 0, csInt 66, csInt 66, [0w14]]
      val csSeacB = List.concat [csInt 0, csInt 0, csInt 65, csInt 65, [0w14]]
      val fSeacCycle = makeCffWithGlobalSubrs ([[0w14], csSeacA, csSeacB], [])
      val () = expectCode ("CFF mutual seac cycle raises RecursionLimitExceeded",
                           OpenType.RecursionLimitExceeded,
                           fn () => OpenTypeOutline.glyphOutline (fSeacCycle, 1))

      (* Arithmetic overflow into callsubr (30000^4 -> safeTrunc rejects with CorruptTable, not Overflow) *)
      val csArithOvf = List.concat [
        csInt 30000, [0w12, 0w27, 0w12, 0w24, 0w12, 0w27, 0w12, 0w24],
        [0w29, 0w14]
      ]
      (* Truncated hintmask: 2 hstems -> 1 mask byte needed, none present *)
      val csTruncMask = List.concat [csInt 0, csInt 10, [0w19]]
      val fArith = makeCffWithGlobalSubrs ([[0w14], csArithOvf, csTruncMask], [[0w11]])
      val () = expectCode ("CFF overflow operand to callgsubr raises CorruptTable",
                           OpenType.CorruptTable,
                           fn () => OpenTypeOutline.glyphOutline (fArith, 1))
      val () = expectCode ("CFF truncated hintmask raises TruncatedData",
                           OpenType.TruncatedData,
                           fn () => OpenTypeOutline.glyphOutline (fArith, 2))
    in
      ()
    end

  fun testTruncatedAndCorruptInputs () =
    let
      val () = expectCode ("empty input -> TruncatedData",
                           OpenType.TruncatedData,
                           fn () => OpenType.parse (Word8Vector.fromList []))
      val () = expectCode ("bad magic -> InvalidHeader",
                           OpenType.InvalidHeader,
                           fn () => OpenType.parse (Word8Vector.fromList (List.tabulate (16, fn _ => 0wx42))))
      val () = expectCode ("ttcf passed to single parse -> InvalidHeader",
                           OpenType.InvalidHeader,
                           fn () => OpenType.parse (Word8Vector.fromList [
                             0wx74,0wx74,0wx63,0wx66, 0w0,0w1,0w0,0w0, 0w0,0w0,0w0,0w1, 0w0,0w0,0w0,0w16]))
      val () = expectCode ("zero numTables -> InvalidTableDirectory",
                           OpenType.InvalidTableDirectory,
                           fn () => OpenType.parse (Word8Vector.fromList [
                             0w0,0w1,0w0,0w0, 0w0,0w0, 0w0,0w0, 0w0,0w0, 0w0,0w0]))
      val () = expectCode ("empty toCollectionBytes -> InvalidHeader",
                           OpenType.InvalidHeader,
                           fn () => OpenType.toCollectionBytes (Vector.fromList []))

      val good = OpenTypeOutline.createTrueType {
        familyName = "Good", styleName = "Regular", postScriptName = "Good-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []
      }
      val goodBytes = OpenType.toBytes good
      val halfBytes = Word8Vector.tabulate (Word8Vector.length goodBytes div 2,
                                            fn i => Word8Vector.sub (goodBytes, i))
      val () = expectCode ("truncated sfnt -> TruncatedData",
                           OpenType.TruncatedData,
                           fn () => OpenType.parse halfBytes)
      val () = expectCode ("missing head table on parse -> MissingRequiredTable",
                           OpenType.MissingRequiredTable,
                           fn () => OpenType.parse (OpenType.toBytes (OpenType.removeTable (good, "head"))))
      val () = expectCode ("missing hmtx table on parse -> MissingRequiredTable",
                           OpenType.MissingRequiredTable,
                           fn () => OpenType.parse (OpenType.toBytes (OpenType.removeTable (good, "hmtx"))))
      val () = expectCode ("bad 3-byte table tag -> InvalidTableDirectory",
                           OpenType.InvalidTableDirectory,
                           fn () => OpenType.withRawTable (good, "BAD", Word8Vector.fromList []))
      val () = expectCode ("zero unitsPerEm -> CorruptTable",
                           OpenType.CorruptTable,
                           fn () => OpenType.parse (OpenType.toBytes (
                             OpenType.withRawTable (good, "head",
                               patchU16 (Option.valOf (OpenType.rawTable (good, "head")), 18, 0)))))
      val () = expectCode ("flag repeat overflow in glyf -> CorruptTable",
                           OpenType.CorruptTable,
                           fn () =>
                             let
                               (* Simple glyph: 1 contour, endPt=1 (2 pts), instr=0, REPEAT_FLAG with count=200 *)
                               val badG = List.concat [
                                 u16 1, u16 0, u16 0, u16 10, u16 10,
                                 u16 1, u16 0, [0wx09, 0w200]
                               ]
                               val f = makeRawTT [badG]
                             in OpenTypeOutline.glyphOutline (f, 0) end)
      val () = expectAnyOpenTypeError ("out-of-range glyphOutline GID raises OpenTypeError",
                                       fn () => OpenTypeOutline.glyphOutline (good, 99))
      val () = expectAnyOpenTypeError ("out-of-range horizontalMetric GID raises OpenTypeError",
                                       fn () => OpenType.horizontalMetric (good, ~1))

      (* Security: TTC duplicate face offset bomb & huge numFonts overflow *)
      val ttcBase = OpenType.toCollectionBytes (Vector.fromList [good])
      val ttcTwo = OpenType.toCollectionBytes (Vector.fromList [good, good])
      val ttcDupFace = Word8Vector.tabulate (Word8Vector.length ttcTwo, fn i =>
        if i >= 16 andalso i < 20 then Word8Vector.sub (ttcTwo, i - 4)
        else Word8Vector.sub (ttcTwo, i))
      val ttcHugeCount = Word8Vector.fromList (List.concat [
        [0wx74, 0wx74, 0wx63, 0wx66], u16 1, u16 0, [0wx3F, 0wxFF, 0wxFF, 0wxFF]
      ])
      val () = expectCode ("TTC duplicate face offset -> InvalidHeader",
                           OpenType.InvalidHeader,
                           fn () => OpenType.parseCollection ttcDupFace)
      val () = expectCode ("TTC huge numFonts (0x3FFFFFFF) -> InvalidHeader (no Overflow)",
                           OpenType.InvalidHeader,
                           fn () => OpenType.parseCollection ttcHugeCount)
      val () = check ("valid single-face TTC parses cleanly",
                      Vector.length (OpenType.parseCollection ttcBase) = 1)

      (* Security: cmap Format 12 huge numGroups (0x3FFFFFFF) -> TruncatedData (no Overflow) *)
      val badCmap12 = Word8Vector.fromList (List.concat [
        u16 0, u16 1, u16 3, u16 10, u32 12,
        u16 12, u16 0, u32 16, u32 0, [0wx3F, 0wxFF, 0wxFF, 0wxFF]
      ])
      val () = expectCode ("cmap Format 12 huge numGroups -> TruncatedData (no Overflow)",
                           OpenType.TruncatedData,
                           fn () => OpenType.parse (OpenType.toBytes (OpenType.withRawTable (good, "cmap", badCmap12))))

      (* Security: cmap Format 14 huge numRecs (0x3FFFFFFF) -> TruncatedData (no Overflow) *)
      val badCmap14 = Word8Vector.fromList (List.concat [
        u16 0, u16 1, u16 0, u16 5, u32 12,
        u16 14, u32 10, [0wx3F, 0wxFF, 0wxFF, 0wxFF]
      ])
      val () = expectCode ("cmap Format 14 huge numRecs -> TruncatedData (no Overflow)",
                           OpenType.TruncatedData,
                           fn () => OpenType.parse (OpenType.toBytes (OpenType.withRawTable (good, "cmap", badCmap14))))

      (* Security: GSUB Multiple Substitution exponential 4^16 expansion bomb is bounded *)
      val () =
        let
          fun tagB s = List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
          (* 16 chained lookups: lookup i maps GID (i+1) -> [i+2, i+2, i+2, i+2] *)
          fun mkMultLookup i =
            let
              val inG = i + 1
              val outG = i + 2
              val sub = List.concat [
                u16 1, u16 8, u16 1, u16 14, (* fmt=1, cov=8, seqCnt=1, seqOff=14 *)
                u16 1, u16 1, u16 inG,       (* cov: [inG] *)
                u16 4, u16 outG, u16 outG, u16 outG, u16 outG
              ]
            in
              List.concat [u16 2, u16 0, u16 1, u16 8, sub]
            end
          val lks = List.tabulate (16, mkMultLookup)
          fun lkOffs ([], _, acc) = List.rev acc
            | lkOffs (lk :: r, cur, acc) = lkOffs (r, cur + List.length lk, cur :: acc)
          val lkBase = 2 + 16 * 2
          val offs = lkOffs (lks, lkBase, [])
          val lkList = List.concat ([u16 16] @ List.map u16 offs @ lks)
          val featList = List.concat ([u16 1, tagB "ccmp", u16 8, u16 0, u16 16]
                                      @ List.tabulate (16, fn i => u16 i))
          val gsubBomb = Word8Vector.fromList (List.concat [
            u16 1, u16 0, u16 10, u16 12, u16 (12 + List.length featList),
            u16 0, featList, lkList
          ])
          val fGsubBomb = OpenType.withRawTable (good, "GSUB", gsubBomb)
          val outBomb = OpenTypeLayout.applySimpleSubstitutions (fGsubBomb, ["ccmp"], [1])
        in
          check ("GSUB 4^16 exponential Multiple Substitution bomb capped safely",
                 List.length outBomb <= 4096 andalso List.length outBomb > 0)
        end
    in
      ()
    end

  val tests =
    Test.describe "opentype/security"
      [Test.it "composite-recursion-cap-32" testCompositeRecursionCap,
       Test.it "cff-subr-recursion-cap-64" testCffSubrRecursionCap,
       Test.it "truncated-and-corrupt-tables" testTruncatedAndCorruptInputs]
end

structure OpenTypeSecurityTestsMain =
  Main (struct val name = "opentype/security" val tests = OpenTypeSecurityTests.tests end)
val () = OpenTypeSecurityTestsMain.main ()
