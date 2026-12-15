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
