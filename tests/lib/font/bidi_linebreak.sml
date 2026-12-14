(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontBidi unit tests: UAX #9 BiDi (P2-P3, X1-X10 isolates/embeddings, W1-W7,
   N0-N2 paired brackets, I1-I2, L1-L4), UAX #24 script itemization, and
   UAX #14 line breaking opportunities. *)
structure FontBidiTests =
struct
  val check = Expect.that

  fun u (cp : int) : string = Utf8.encode cp
  fun us (cps : int list) : string = Utf8.implode cps

  fun testBaseDirectionAndRuns () =
    let
      val ltr = FontBidi.itemize FontBidi.DirAuto "Hello world 123"
      (* Hebrew "shalom": 0x05E9 0x05DC 0x05D5 0x05DD *)
      val heb = us [0x05E9, 0x05DC, 0x05D5, 0x05DD]
      val rtlHeb = FontBidi.itemize FontBidi.DirAuto heb
      (* Arabic "salam": 0x0633 0x0644 0x0627 0x0645 *)
      val arab = us [0x0633, 0x0644, 0x0627, 0x0645]
      val rtlArab = FontBidi.itemize FontBidi.DirAuto arab
      val forcedLtr = FontBidi.itemize FontBidi.DirLtr heb
      val forcedRtl = FontBidi.itemize FontBidi.DirRtl "Hello"
    in
      check ("DirAuto LTR baseLevel = 0", #baseLevel ltr = 0);
      check ("DirAuto LTR single Latn run",
             List.length (#runs ltr) = 1 andalso #script (List.hd (#runs ltr)) = "Latn");
      check ("DirAuto Hebrew baseLevel = 1", #baseLevel rtlHeb = 1);
      check ("DirAuto Hebrew run is Rtl Hebr",
             case #runs rtlHeb of
               [r] => #dir r = FontBidi.Rtl andalso #level r = 1 andalso #script r = "Hebr"
             | _ => false);
      check ("DirAuto Arabic baseLevel = 1", #baseLevel rtlArab = 1);
      check ("DirAuto Arabic run is Rtl Arab",
             case #runs rtlArab of
               [r] => #dir r = FontBidi.Rtl andalso #level r = 1 andalso #script r = "Arab"
             | _ => false);
      check ("DirLtr forces baseLevel = 0 on Hebrew with level-1 RTL run",
             #baseLevel forcedLtr = 0
             andalso case #runs forcedLtr of [r] => #level r = 1 andalso #dir r = FontBidi.Rtl | _ => false);
      check ("DirRtl forces baseLevel = 1 on Latin with level-2 LTR run",
             #baseLevel forcedRtl = 1
             andalso case #runs forcedRtl of [r] => #level r = 2 andalso #dir r = FontBidi.Ltr | _ => false)
    end

  fun testMixedNumbersBracketsAndIsolates () =
    let
      (* Arabic text with European digits: AL + SP + EN => EN becomes AN (level 2 inside level 1) *)
      val arabNum = us [0x0633, 0x0644, 0x0020, 0x0031, 0x0032, 0x0033]
      val resNum = FontBidi.itemize FontBidi.DirAuto arabNum
      val visNum = FontBidi.reorderLineVisual (#runs resNum)

      (* Paired brackets N0 in LTR containing Hebrew: "(shalom)" -> brackets stay LTR level 0 *)
      val ltrBr = "(" ^ us [0x05E9, 0x05DC] ^ ")"
      val resLtrBr = FontBidi.itemize FontBidi.DirLtr ltrBr

      (* Explicit RLI ... PDI isolate around Hebrew inside LTR *)
      val isoStr = "ab " ^ u 0x2067 ^ us [0x05E9, 0x05DC] ^ u 0x2069 ^ " cd"
      val resIso = FontBidi.itemize FontBidi.DirLtr isoStr

      (* Multi-level L2 reordering check: levels [0, 1, 2, 1, 0] *)
      val syntheticRuns : FontBidi.bidi_run list = [
        {startByte = 0, endByte = 1, level = 0, dir = FontBidi.Ltr, script = "Latn"},
        {startByte = 1, endByte = 2, level = 1, dir = FontBidi.Rtl, script = "Arab"},
        {startByte = 2, endByte = 3, level = 2, dir = FontBidi.Ltr, script = "Latn"},
        {startByte = 3, endByte = 4, level = 1, dir = FontBidi.Rtl, script = "Arab"},
        {startByte = 4, endByte = 5, level = 0, dir = FontBidi.Ltr, script = "Latn"}
      ]
      val reordered = FontBidi.reorderLineVisual syntheticRuns
    in
      check ("Arabic + digits has baseLevel 1 and level-2 number run",
             #baseLevel resNum = 1
             andalso List.exists (fn r => #level r = 2 andalso #dir r = FontBidi.Ltr) (#runs resNum));
      check ("visual reordering places digits to left of Arabic in RTL line",
             case visNum of
               r0 :: _ => #level r0 = 2
             | [] => false);
      check ("N0 paired brackets in LTR around RTL resolve to level 0",
             case #runs resLtrBr of
               r0 :: r1 :: r2 :: [] => #level r0 = 0 andalso #level r1 = 1 andalso #level r2 = 0
             | _ => false);
      check ("RLI..PDI isolate produces inner RTL run flanked by LTR runs",
             #baseLevel resIso = 0
             andalso List.exists (fn r => #dir r = FontBidi.Rtl) (#runs resIso));
      check ("L2 multi-level visual reorder [0,1,2,1,0] -> starts [0,3,2,1,4]",
             List.map #startByte reordered = [0, 3, 2, 1, 4]);
      check ("mirrorCodepoint maps brackets and leaves letters NONE",
             FontBidi.mirrorCodepoint 0x28 = SOME 0x29
             andalso FontBidi.mirrorCodepoint 0x29 = SOME 0x28
             andalso FontBidi.mirrorCodepoint 0x5B = SOME 0x5D
             andalso FontBidi.mirrorCodepoint 0x27E8 = SOME 0x27E9
             andalso FontBidi.mirrorCodepoint 0x41 = NONE)
    end

  fun testScriptsAndLineBreaks () =
    let
      (* Mixed Latin + Greek + CJK *)
      val mix = "abc " ^ us [0x03B1, 0x03B2] ^ " " ^ us [0x4E2D, 0x6587]
      val mixRes = FontBidi.itemize FontBidi.DirLtr mix
      val scripts = List.map #script (#runs mixRes)

      (* UAX #14 line break checks *)
      val s1 = "hello world\nnext"
      val ops1 = FontBidi.lineBreakOpportunities s1
      fun kindAt (ops, byteOff) =
        let
          fun lp i =
            if i >= Vector.length ops then NONE
            else
              let val (b, k) = Vector.sub (ops, i)
              in if b = byteOff then SOME k else lp (i + 1) end
        in lp 0 end

      (* WJ (U+2060) prohibits breaks on both sides; NBSP (U+00A0) glues words *)
      val wjStr = "a" ^ u 0x2060 ^ "b"
      val opsWj = FontBidi.lineBreakOpportunities wjStr
      val nbspStr = "a" ^ u 0x00A0 ^ "b"
      val opsNbsp = FontBidi.lineBreakOpportunities nbspStr
      (* Numbers: 1,234.56 never breaks inside *)
      val opsNum = FontBidi.lineBreakOpportunities "1,234.56"
      (* CJK ideographs allow break between characters *)
      val cjk = us [0x4E2D, 0x6587]
      val opsCjk = FontBidi.lineBreakOpportunities cjk
      (* Hyphen allows break after HY *)
      val opsHy = FontBidi.lineBreakOpportunities "well-known"
    in
      check ("scriptOf identifies Latn/Grek/Arab/Hebr/Cyrl/Hani/Zyyy",
             FontBidi.scriptOf 0x41 = "Latn"
             andalso FontBidi.scriptOf 0x03B1 = "Grek"
             andalso FontBidi.scriptOf 0x0627 = "Arab"
             andalso FontBidi.scriptOf 0x05D0 = "Hebr"
             andalso FontBidi.scriptOf 0x0410 = "Cyrl"
             andalso FontBidi.scriptOf 0x4E2D = "Hani"
             andalso FontBidi.scriptOf 0x20 = "Zyyy");
      check ("mixed string splits into Latn, Grek, Hani runs",
             scripts = ["Latn", "Grek", "Hani"]);
      check ("prohibited before space, allowed after space, mandatory after newline and EOT",
             kindAt (ops1, 5) = SOME FontBidi.BreakProhibited
             andalso kindAt (ops1, 6) = SOME FontBidi.BreakAllowed
             andalso kindAt (ops1, 12) = SOME FontBidi.BreakMandatory
             andalso kindAt (ops1, 16) = SOME FontBidi.BreakMandatory);
      check ("Word Joiner U+2060 prohibits break before and after",
             #2 (Vector.sub (opsWj, 0)) = FontBidi.BreakProhibited
             andalso #2 (Vector.sub (opsWj, 1)) = FontBidi.BreakProhibited);
      check ("NBSP U+00A0 prohibits break before and after",
             #2 (Vector.sub (opsNbsp, 0)) = FontBidi.BreakProhibited
             andalso #2 (Vector.sub (opsNbsp, 1)) = FontBidi.BreakProhibited);
      check ("numeric string 1,234.56 prohibits all internal breaks",
             List.all (fn i => #2 (Vector.sub (opsNum, i)) = FontBidi.BreakProhibited)
                      (List.tabulate (Vector.length opsNum - 1, fn i => i)));
      check ("CJK ideographs allow break between characters",
             #2 (Vector.sub (opsCjk, 0)) = FontBidi.BreakAllowed
             andalso #2 (Vector.sub (opsCjk, 1)) = FontBidi.BreakMandatory);
      check ("hyphenated word allows break after '-' and prohibits before '-'",
             kindAt (opsHy, 4) = SOME FontBidi.BreakProhibited
             andalso kindAt (opsHy, 5) = SOME FontBidi.BreakAllowed)
    end

  val tests =
    Test.describe "font/bidi_linebreak"
      [Test.it "base-direction-and-runs" testBaseDirectionAndRuns,
       Test.it "mixed-numbers-brackets-isolates" testMixedNumbersBracketsAndIsolates,
       Test.it "scripts-and-line-breaks" testScriptsAndLineBreaks]
end

structure FontBidiTestsMain =
  Main (struct val name = "font/bidi_linebreak" val tests = FontBidiTests.tests end)
val () = FontBidiTestsMain.main ()
