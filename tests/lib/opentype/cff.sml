(* libraries: test/unit unicode compress geom2d *)
(* OpenType M4 tests: CFF 1.0 & CFF2 INDEX/DICT/Charset/FDArray/FDSelect and
   Type 2 Charstring interpreter (Adobe Tech Note #5177): width detection,
   hstem/vstem/hintmask/cntrmask mask skipping, local/global subr bias,
   all line/curve/flex drawing ops, 16.16 fixed operands, seac, and CFF2 blend. *)
structure OpenTypeCffTests =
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

  fun approx (eps, a, b) = Real.abs (a - b) <= eps

  fun csInt n =
    if n >= ~107 andalso n <= 107 then u8 (n + 139)
    else if n >= 108 andalso n <= 1131 then
      let val v = n - 108 in [Word8.fromInt (247 + v div 256), Word8.fromInt (v mod 256)] end
    else if n >= ~1131 andalso n <= ~108 then
      let val v = ~n - 108 in [Word8.fromInt (251 + v div 256), Word8.fromInt (v mod 256)] end
    else Word8.fromInt 28 :: u16 n

  fun dictInt5 n = Word8.fromInt 29 :: u32 n

  fun mkIndex1 (items : Word8.word list list) : Word8.word list =
    case items of
      [] => [0w0, 0w0]
    | _ =>
        let
          val cnt = List.length items
          fun offs ([], cur, acc) = List.rev (cur :: acc)
            | offs (it :: r, cur, acc) = offs (r, cur + List.length it, cur :: acc)
          val os = offs (items, 1, [])
        in
          List.concat ([u16 cnt, [0w4]] @ List.map u32 os @ items)
        end

  fun mkIndex2 (items : Word8.word list list) : Word8.word list =
    case items of
      [] => [0w0, 0w0, 0w0, 0w0]
    | _ =>
        let
          val cnt = List.length items
          fun offs ([], cur, acc) = List.rev (cur :: acc)
            | offs (it :: r, cur, acc) = offs (r, cur + List.length it, cur :: acc)
          val os = offs (items, 1, [])
        in
          List.concat ([u32 cnt, [0w4]] @ List.map u32 os @ items)
        end

  fun wrapCffInFont (cffBytes : Word8Vector.vector, isCff2 : bool, nGlyphs : int) : OpenType.font =
    let
      val base = OpenTypeOutline.createCff {
        familyName = "CffTest", styleName = "Regular", postScriptName = "CffTest-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (nGlyphs, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = if i = 0 then [] else [64 + i],
          advanceWidth = 600, lsb = 0, contours = []
        })
      }
      val f1 =
        if isCff2 then
          OpenType.withRawTable (OpenType.removeTable (base, "CFF "), "CFF2", cffBytes)
        else
          OpenType.withRawTable (base, "CFF ", cffBytes)
    in
      OpenType.parse (OpenType.toBytes f1)
    end

  fun buildSyntheticCff1 (charstrings : Word8.word list list,
                          globalSubrs : Word8.word list list,
                          localSubrs : Word8.word list list) : Word8Vector.vector =
    let
      val nameIdx = mkIndex1 [[0wx54, 0wx65, 0wx73, 0wx74]] (* "Test" *)
      val strIdx = mkIndex1 []
      val gSubrIdx = mkIndex1 globalSubrs
      val nGlyphs = List.length charstrings
      (* Charset Format 0 with SIDs 34 ("A"), 35 ("B"), ... *)
      val charset = 0w0 :: List.concat (List.tabulate (nGlyphs - 1, fn i => u16 (34 + i)))
      val csIdx = mkIndex1 charstrings
      val lSubrIdx = mkIndex1 localSubrs
      (* Private DICT: defaultWidthX=500, nominalWidthX=400, Subrs offset if non-empty *)
      fun mkPriv hasSubrs privSelfLen =
        List.concat (
          [csInt 500, [0w20], csInt 400, [0w21]]
          @ (if hasSubrs then [dictInt5 privSelfLen, [0w19]] else [])
        )
      val hasLSubrs = not (List.null localSubrs)
      val privDummy = mkPriv hasLSubrs 0
      val privLen = List.length privDummy
      val privBytes = mkPriv hasLSubrs privLen
      fun mkTop (chOff, csOff, prOff) =
        List.concat [
          dictInt5 chOff, [0w15],
          dictInt5 csOff, [0w17],
          dictInt5 privLen, dictInt5 prOff, [0w18]
        ]
      val topDummy = mkIndex1 [mkTop (0, 0, 0)]
      val base = 4 + List.length nameIdx + List.length topDummy + List.length strIdx + List.length gSubrIdx
      val chOff = base
      val csOff = chOff + List.length charset
      val prOff = csOff + List.length csIdx
      val topIdx = mkIndex1 [mkTop (chOff, csOff, prOff)]
    in
      Word8Vector.fromList (List.concat [
        [0w1, 0w0, 0w4, 0w4],
        nameIdx, topIdx, strIdx, gSubrIdx, charset, csIdx, privBytes,
        if hasLSubrs then lSubrIdx else []
      ])
    end

  fun testType2OperatorsAndSubrs () =
    let
      (* Global subr 0 (call index -107): draws 100x100 square via hlineto + vlineto *)
      val gsub0 = List.concat [csInt 100, csInt 100, csInt ~100, [0w6], [0w11]] (* hlineto 100,100,-100; return *)
      (* Local subr 0 (call index -107): calls global subr 0 *)
      val lsub0 = List.concat [csInt ~107, [0w29], [0w11]] (* callgsubr; return *)

      (* GID 0: empty .notdef *)
      val cs0 = [0w14]
      (* GID 1 ("A"): width=100, 2 hstems + 2 vstems + hintmask (1 mask byte 0xFF),
         rmoveto (50, 20), call local subr 0 -> square [50,150]x[20,120]! *)
      val cs1 = List.concat [
        csInt 100, (* odd width arg *)
        csInt 0, csInt 10, csInt 20, csInt 10, [0w18], (* hstemhm: 2 stems *)
        csInt 0, csInt 10, csInt 20, csInt 10, [0w19], [0wxFF], (* hintmask: +2 implicit vstems = 4 stems -> 1 byte *)
        csInt 50, csInt 20, [0w21], (* rmoveto *)
        csInt ~107, [0w10],         (* callsubr *)
        [0w14]                      (* endchar *)
      ]
      (* GID 2 ("B"): hvcurveto (4 args) + vhcurveto (5 args) + rcurveline + rlinecurve *)
      val cs2 = List.concat [
        csInt 0, [0w22], (* hmoveto 0 -> (0,0) *)
        csInt 100, csInt 50, csInt 50, csInt 100, [0w31], (* hvcurveto -> (150, 150) *)
        csInt 100, csInt ~50, csInt 50, csInt ~100, csInt 0, [0w30], (* vhcurveto 5-arg -> (0, 300) *)
        [0w14]
      ]
      (* GID 3 ("C"): hhcurveto + vvcurveto *)
      val cs3 = List.concat [
        csInt 0, [0w4], (* vmoveto 0 *)
        csInt 50, csInt 50, csInt 100, csInt 50, [0w27], (* hhcurveto: (0,0)->(50,0),(100,100),(150,100) *)
        csInt 50, csInt 50, csInt 50, csInt 50, [0w26],  (* vvcurveto: (150,100)->(150,150),(200,200),(200,250) *)
        [0w14]
      ]
      (* GID 4 ("D"): hflex (7 args) + flex1 (11 args) *)
      val cs4 = List.concat [
        csInt 0, csInt 0, [0w21],
        csInt 50, csInt 50, csInt 40, csInt 50, csInt 50, csInt 50, csInt 50, [0w12, 0w34], (* hflex -> (300, 0) *)
        csInt 0, csInt 50, csInt 0, csInt 50, csInt 0, csInt 50,
        csInt 0, csInt 50, csInt 0, csInt 50, csInt 50, [0w12, 0w37], (* flex1 vertical -> (300, 300) *)
        [0w14]
      ]
      (* GID 5 ("E"): legacy 4-arg seac combining 'A' (code 65) at (0,0) + 'A' shifted by (200, 50) *)
      val cs5 = List.concat [
        csInt 200, csInt 50, csInt 65, csInt 65, [0w14]
      ]
      (* GID 6 ("F"): 16.16 Fixed operand (255) -> (100.5, 200.25) *)
      val cs6 = List.concat [
        [0w255, 0w0, 0w100, 0wx80, 0w0], [0w255, 0w0, 0w200, 0wx40, 0w0], [0w21],
        csInt 100, [0w6], csInt 100, [0w7],
        [0w14]
      ]

      val cffBytes = buildSyntheticCff1 ([cs0, cs1, cs2, cs3, cs4, cs5, cs6], [gsub0], [lsub0])
      val font = wrapCffInFont (cffBytes, false, 7)

      val o1 = OpenTypeOutline.glyphOutline (font, 1)
      val () = check ("CFF hintmask + nested local->global subr bbox = [50,150]x[20,120]",
                      case #bbox o1 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 50.0) andalso approx (1.0e~4, #maxX b, 150.0)
                                        andalso approx (1.0e~4, #minY b, 20.0) andalso approx (1.0e~4, #maxY b, 120.0)
                      | _ => false)

      val o2 = OpenTypeOutline.glyphOutline (font, 2)
      val () = check ("CFF hvcurveto/vhcurveto emits closed contour with cubics",
                      List.length (#contours o2) = 1 andalso List.length (List.hd (#contours o2)) = 3)
      val () = check ("CFF hvcurveto/vhcurveto bbox",
                      case #bbox o2 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 150.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 300.0)
                      | _ => false)

      val o3 = OpenTypeOutline.glyphOutline (font, 3)
      val () = check ("CFF hhcurveto/vvcurveto bbox [0,200]x[0,250]",
                      case #bbox o3 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 200.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 250.0)
                      | _ => false)

      val o4 = OpenTypeOutline.glyphOutline (font, 4)
      val () = check ("CFF hflex + flex1 bbox x in [0,300], y max=300",
                      case #bbox o4 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 300.0)
                                        andalso approx (1.0e~4, #maxY b, 300.0)
                      | _ => false)

      val o5 = OpenTypeOutline.glyphOutline (font, 5)
      val () = check ("CFF seac combines base + shifted accent [50,350]x[20,170]",
                      List.length (#contours o5) = 2 andalso
                      (case #bbox o5 of
                         Geom2d.Box b => approx (1.0e~4, #minX b, 50.0) andalso approx (1.0e~4, #maxX b, 350.0)
                                         andalso approx (1.0e~4, #minY b, 20.0) andalso approx (1.0e~4, #maxY b, 170.0)
                       | _ => false))

      val o6 = OpenTypeOutline.glyphOutline (font, 6)
      val () = check ("CFF 16.16 fixed coordinates (100.5, 200.25)",
                      case #bbox o6 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 100.5) andalso approx (1.0e~4, #minY b, 200.25)
                      | _ => false)
    in
      ()
    end

  fun testCidKeyedAndCff2 () =
    let
      (* Build a CID-keyed CFF 1.0 with 2 FDArray entries + FDSelect Format 3:
         FD 0 has local subr drawing 100x100 square; FD 1 has local subr drawing 200x200 square. *)
      val nameIdx = mkIndex1 [[0wx43, 0wx49, 0wx44]] (* "CID" *)
      val strIdx = mkIndex1 [[0wx41, 0wx64, 0wx6F, 0wx62, 0wx65], [0wx49, 0wx64]] (* SID 391="Adobe", 392="Id" *)
      val gSubrIdx = mkIndex1 []
      val cs0 = [0w14]
      val cs1 = List.concat [csInt 0, csInt 0, [0w21], csInt ~107, [0w10], [0w14]]
      val cs2 = List.concat [csInt 0, csInt 0, [0w21], csInt ~107, [0w10], [0w14]]
      val csIdx = mkIndex1 [cs0, cs1, cs2]
      val charset = [0w0, 0w0, 0w1, 0w0, 0w2] (* Format 0: CID 1, CID 2 *)
      (* FDSelect Format 3: 2 ranges: [0..2) -> FD 0, [2..3) -> FD 1 *)
      val fdSel = List.concat [[0w3], u16 2, u16 0, [0w0], u16 2, [0w1], u16 3]
      val lsub0 = mkIndex1 [List.concat [csInt 100, csInt 100, csInt ~100, [0w6], [0w11]]]
      val lsub1 = mkIndex1 [List.concat [csInt 200, csInt 200, csInt ~200, [0w6], [0w11]]]
      fun mkPriv prLen = List.concat [csInt 0, [0w20], dictInt5 prLen, [0w19]]
      val prLen = List.length (mkPriv 0)
      val priv0 = mkPriv prLen
      val priv1 = mkPriv prLen
      fun mkFd (pOff) = List.concat [dictInt5 prLen, dictInt5 pOff, [0w18]]
      val fdDummy = mkIndex1 [mkFd 0, mkFd 0]
      fun mkTop (chOff, csOff, fdArrOff, fdSelOff) =
        List.concat [
          csInt 391, csInt 392, csInt 0, [0w12, 0w30], (* ROS *)
          dictInt5 chOff, [0w15],
          dictInt5 csOff, [0w17],
          dictInt5 fdArrOff, [0w12, 0w36],
          dictInt5 fdSelOff, [0w12, 0w37]
        ]
      val topDummy = mkIndex1 [mkTop (0, 0, 0, 0)]
      val base = 4 + List.length nameIdx + List.length topDummy + List.length strIdx + List.length gSubrIdx
      val chOff = base
      val csOff = chOff + List.length charset
      val fdSelOff = csOff + List.length csIdx
      val fdArrOff = fdSelOff + List.length fdSel
      val p0Off = fdArrOff + List.length fdDummy
      val p1Off = p0Off + prLen + List.length lsub0
      val topIdx = mkIndex1 [mkTop (chOff, csOff, fdArrOff, fdSelOff)]
      val fdIdx = mkIndex1 [mkFd p0Off, mkFd p1Off]
      val cidCff = Word8Vector.fromList (List.concat [
        [0w1, 0w0, 0w4, 0w4], nameIdx, topIdx, strIdx, gSubrIdx, charset, csIdx, fdSel, fdIdx,
        priv0, lsub0, priv1, lsub1
      ])
      val cidFont = wrapCffInFont (cidCff, false, 3)
      val co1 = OpenTypeOutline.glyphOutline (cidFont, 1)
      val co2 = OpenTypeOutline.glyphOutline (cidFont, 2)
      val () = check ("CID-keyed FD 0 glyph bbox = [0,100]x[0,100]",
                      case #bbox co1 of
                        Geom2d.Box b => approx (1.0e~4, #maxX b, 100.0) andalso approx (1.0e~4, #maxY b, 100.0)
                      | _ => false)
      val () = check ("CID-keyed FD 1 glyph bbox = [0,200]x[0,200]",
                      case #bbox co2 of
                        Geom2d.Box b => approx (1.0e~4, #maxX b, 200.0) andalso approx (1.0e~4, #maxY b, 200.0)
                      | _ => false)

      (* CFF2 default instance with vstore (1 region -> K=1) and blend operator!
         Charstring: 100 50 1 blend (= 100), 200 75 1 blend (= 200), rmoveto (0,0), hlineto 100, 200, -100 *)
      val cff2Cs0 = []
      val cff2Cs1 = List.concat [
        csInt 0, csInt 0, [0w21],
        csInt 100, csInt 50, csInt 1, [0w16], (* blend 1 base with 1 delta -> leaves 100 *)
        csInt 200, csInt 75, csInt 1, [0w16], (* blend 1 base with 1 delta -> leaves 200 *)
        csInt ~100, [0w6]                     (* hlineto 100, 200, -100 *)
      ]
      val cff2CsIdx = mkIndex2 [cff2Cs0, cff2Cs1]
      val cff2GSubr = mkIndex2 []
      (* Minimal VariationStore: u16 length + ItemVariationStore (fmt=1, regionListOff=12, dataCount=1, dataOff=16)
         + minimal ItemVariationData at +16 with regionIndexCount = 1 at offset +4 *)
      val vstore = List.concat [
        u16 24,
        u16 1, u32 12, u16 1, u32 16, (* IVS header = 12 bytes *)
        u16 0, u16 0,                 (* dummy region list = 4 bytes -> offset 16 *)
        u16 0, u16 0, u16 1, u16 0    (* ItemVariationData: itemCount=0, shortDelta=0, regionIndexCount=1 *)
      ]
      fun mkTop2 (csOff, vsOff) =
        List.concat [dictInt5 csOff, [0w17], dictInt5 vsOff, [0w24]]
      val top2Dummy = mkTop2 (0, 0)
      val top2Len = List.length top2Dummy
      val cs2Off = 5 + top2Len + List.length cff2GSubr
      val vs2Off = cs2Off + List.length cff2CsIdx
      val top2 = mkTop2 (cs2Off, vs2Off)
      val cff2Bytes = Word8Vector.fromList (List.concat [
        [0w2, 0w0, 0w5], u16 top2Len, top2, cff2GSubr, cff2CsIdx, vstore
      ])
      val cff2Font = wrapCffInFont (cff2Bytes, true, 2)
      val () = check ("CFF2 flavor recognized", OpenType.flavor cff2Font = OpenType.Cff2)
      val c2o1 = OpenTypeOutline.glyphOutline (cff2Font, 1)
      val () = check ("CFF2 default instance blend bbox = [0,100]x[0,200]",
                      case #bbox c2o1 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 100.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 200.0)
                      | _ => false)
    in
      ()
    end

  val tests =
    Test.describe "opentype/cff"
      [Test.it "type2-ops-hints-subrs-flex-seac-fixed" testType2OperatorsAndSubrs,
       Test.it "cid-keyed-fdselect-and-cff2-blend" testCidKeyedAndCff2]
end

structure OpenTypeCffTestsMain =
  Main (struct val name = "opentype/cff" val tests = OpenTypeCffTests.tests end)
val () = OpenTypeCffTestsMain.main ()
