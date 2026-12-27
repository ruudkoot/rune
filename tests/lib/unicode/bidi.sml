(* libraries: test/unit unicode *)
(* Bidi (UAX #9) tests against Unicode 18.0.0 DerivedBidiClass.txt,
   BidiBrackets.txt, and BidiMirroring.txt in tests/lib/unicode, plus
   paragraph level resolution, isolates, bracket pairing, and visual reordering.
   Run from the top of the tree. *)
structure BidiTest =
struct
  val top = 0x110000

  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)
  fun trim s = String.concatWith " " (String.tokens Char.isSpace s)

  fun splitRange s =
    let
      val n = String.size s
      fun findDots i =
        if i + 1 >= n then NONE
        else if String.sub (s, i) = #"." andalso String.sub (s, i + 1) = #"." then SOME i
        else findDots (i + 1)
    in
      case findDots 0 of
        NONE => let val c = hex s in (c, c) end
      | SOME i => (hex (String.substring (s, 0, i)), hex (String.extract (s, i + 2, NONE)))
    end

  fun parseClass s =
    case s of
      "L" => Bidi.L | "Left_To_Right" => Bidi.L
    | "R" => Bidi.R | "Right_To_Left" => Bidi.R
    | "AL" => Bidi.AL | "Arabic_Letter" => Bidi.AL
    | "EN" => Bidi.EN | "European_Number" => Bidi.EN
    | "ES" => Bidi.ES | "European_Separator" => Bidi.ES
    | "ET" => Bidi.ET | "European_Terminator" => Bidi.ET
    | "AN" => Bidi.AN | "Arabic_Number" => Bidi.AN
    | "CS" => Bidi.CS | "Common_Separator" => Bidi.CS
    | "NSM" => Bidi.NSM | "Nonspacing_Mark" => Bidi.NSM
    | "BN" => Bidi.BN | "Boundary_Neutral" => Bidi.BN
    | "B" => Bidi.B | "Paragraph_Separator" => Bidi.B
    | "S" => Bidi.S | "Segment_Separator" => Bidi.S
    | "WS" => Bidi.WS | "White_Space" => Bidi.WS
    | "ON" => Bidi.ON | "Other_Neutral" => Bidi.ON
    | "LRE" => Bidi.LRE | "Left_To_Right_Embedding" => Bidi.LRE
    | "LRO" => Bidi.LRO | "Left_To_Right_Override" => Bidi.LRO
    | "RLE" => Bidi.RLE | "Right_To_Left_Embedding" => Bidi.RLE
    | "RLO" => Bidi.RLO | "Right_To_Left_Override" => Bidi.RLO
    | "PDF" => Bidi.PDF | "Pop_Directional_Format" => Bidi.PDF
    | "LRI" => Bidi.LRI | "Left_To_Right_Isolate" => Bidi.LRI
    | "RLI" => Bidi.RLI | "Right_To_Left_Isolate" => Bidi.RLI
    | "FSI" => Bidi.FSI | "First_Strong_Isolate" => Bidi.FSI
    | "PDI" => Bidi.PDI | "Pop_Directional_Isolate" => Bidi.PDI
    | _ => raise Fail ("unknown Bidi_Class: " ^ s)

  fun readBidiClasses () =
    let
      val arr = Array.array (top, Bidi.L)
      val f = TextIO.openIn "tests/lib/unicode/DerivedBidiClass.txt"
      fun setRange (a, b, v) =
        let fun go i = if i > b then () else (Array.update (arr, i, v); go (i + 1))
        in go a end
      val missing = ref [] : (int * int * Bidi.bidi_class) list ref
      val records = ref [] : (int * int * Bidi.bidi_class) list ref
      fun loop () =
        case TextIO.inputLine f of
          NONE => ()
        | SOME line =>
            let val s = trim line
            in
              if String.isPrefix "# @missing:" s then
                let val rest = trim (String.extract (s, size "# @missing:", NONE))
                in
                  (case List.map trim (String.fields (fn c => c = #";") rest) of
                     rng :: prop :: _ =>
                       let val (a, b) = splitRange rng
                       in missing := (a, b, parseClass prop) :: !missing end
                   | _ => ());
                  loop ()
                end
              else
                let
                  val body = case String.fields (fn c => c = #"#") line of b :: _ => trim b | [] => ""
                in
                  if body <> "" then
                    (case List.map trim (String.fields (fn c => c = #";") body) of
                       rng :: prop :: _ =>
                         let val (a, b) = splitRange rng
                         in records := (a, b, parseClass prop) :: !records end
                     | _ => ())
                  else ();
                  loop ()
                end
            end
      val () = loop ()
      val () = TextIO.closeIn f
      val () = List.app setRange (List.rev (!missing))
      val () = List.app setRange (List.rev (!records))
    in
      arr
    end

  fun dataLines file =
    let
      val f = TextIO.openIn ("tests/lib/unicode/" ^ file)
      fun loop acc =
        case TextIO.inputLine f of
          NONE => List.rev acc
        | SOME line =>
            let val body = case String.fields (fn c => c = #"#") line of b :: _ => trim b | [] => ""
            in
              if body = "" then loop acc
              else loop (List.map trim (String.fields (fn c => c = #";") body) :: acc)
            end
    in
      loop [] before TextIO.closeIn f
    end

  fun testBidiClassAll () =
    let
      val want = readBidiClasses ()
      fun go i =
        if i >= top then true
        else Bidi.bidiClass i = Array.sub (want, i) andalso go (i + 1)
    in
      Expect.that ("Bidi.bidiClass matches DerivedBidiClass.txt for all 0..0x10FFFF", go 0);
      Expect.that ("Bidi.bidiClass out-of-range defaults to L",
                   Bidi.bidiClass ~1 = Bidi.L andalso Bidi.bidiClass 0x110000 = Bidi.L)
    end

  fun testMirrorsAndBrackets () =
    let
      val mirs = Array.array (top, ~1)
      val () = List.app (fn fs =>
        case fs of
          cpS :: mS :: _ => Array.update (mirs, hex cpS, hex mS)
        | _ => raise Fail "bad BidiMirroring line") (dataLines "BidiMirroring.txt")
      fun checkMirs i =
        if i >= top then true
        else
          let
            val w = Array.sub (mirs, i)
            val got = Bidi.mirrorCodepoint i
          in
            (if w < 0 then got = NONE else got = SOME w) andalso checkMirs (i + 1)
          end

      val brks = Array.array (top, NONE) : (int * Bidi.bracket_type) option array
      val () = List.app (fn fs =>
        case fs of
          cpS :: pS :: kS :: _ =>
            let val k = if kS = "o" then Bidi.BracketOpen else Bidi.BracketClose
            in Array.update (brks, hex cpS, SOME (hex pS, k)) end
        | _ => raise Fail "bad BidiBrackets line") (dataLines "BidiBrackets.txt")
      fun checkBrks i =
        if i >= top then true
        else Bidi.pairedBracket i = Array.sub (brks, i) andalso checkBrks (i + 1)
    in
      Expect.that ("Bidi.mirrorCodepoint matches BidiMirroring.txt", checkMirs 0);
      Expect.that ("Bidi.pairedBracket matches BidiBrackets.txt", checkBrks 0)
    end

  fun testUax9Algorithm () =
    let
      val rEmpty = Bidi.itemize Bidi.DirAuto ""
      val rMixed = Bidi.itemize Bidi.DirAuto "\215\169\215\156\215\149\215\157 abc"
      val rIso = Bidi.resolveLevels Bidi.DirAuto
        (Vector.fromList [0x2066, 0x05D0, 0x2069, 0x0041])
      val rBrk = Bidi.resolveLevels Bidi.DirRtl
        (Vector.fromList [0x05D0, 0x0028, 0x0041, 0x0029, 0x05D1])
      val vis = Bidi.reorderVisual [
        {startByte = 0, endByte = 2, level = 0, dir = Bidi.Ltr},
        {startByte = 2, endByte = 4, level = 1, dir = Bidi.Rtl},
        {startByte = 4, endByte = 6, level = 2, dir = Bidi.Ltr}
      ]
    in
      Expect.that ("empty input", #baseLevel rEmpty = 0 andalso null (#runs rEmpty));
      Expect.that ("mixed Hebrew + ASCII auto direction",
                   #baseLevel rMixed = 1 andalso length (#runs rMixed) = 2);
      Expect.that ("isolate skips LRI..PDI in P2/P3",
                   #baseLevel rIso = 0 andalso Vector.sub (#levels rIso, 1) = 3);
      Expect.that ("N0 bracket inside RTL containing LTR resolves to RTL level 1",
                   Vector.sub (#levels rBrk, 1) = 1 andalso Vector.sub (#levels rBrk, 3) = 1);
      Expect.that ("L2 visual reordering",
                   List.map #startByte vis = [0, 4, 2])
    end

  fun testUax9Regressions () =
    let
      (* P2/P3: unmatched leading PDI must not stop paragraph direction detection *)
      val rUnmatchedPdi = Bidi.resolveLevels Bidi.DirAuto
        (Vector.fromList [0x2069, 0x05D0])
      (* X5c FSI skipping nested isolate LRI..PDI to find RTL Alef *)
      val rFsiNested = Bidi.resolveLevels Bidi.DirLtr
        (Vector.fromList [0x2068, 0x2066, 0x0041, 0x2069, 0x05D0, 0x2069])
      (* Empty FSI followed by RTL still yields RTL paragraph *)
      val rEmptyFsi = Bidi.resolveLevels Bidi.DirAuto
        (Vector.fromList [0x2068, 0x2069, 0x05D0])
      (* Deep nested FSI stress test (2000 FSIs + Alef): must run in O(n) and cap at 125 *)
      val deepFsi = Vector.tabulate (2001, fn i => if i = 2000 then 0x05D0 else 0x2068)
      val rDeepFsi = Bidi.resolveLevels Bidi.DirLtr deepFsi
      (* L2 reorderByLevel edge cases *)
      val negOnly = Bidi.reorderByLevel (fn x => x) [~1, 0, ~3]
      val negMix = Bidi.reorderByLevel (fn x => x) [~1, 1, 2]
      val evenOnly = Bidi.reorderByLevel (fn x => x) [2, 4, 4, 2]
      val nested234 =
        List.map #1 (Bidi.reorderByLevel #2 [(#"A", 2), (#"B", 4), (#"C", 4), (#"D", 3)])
      val sparseHuge =
        List.map #1 (Bidi.reorderByLevel #2 [(#"a", 0), (#"b", 1), (#"c", 1000000), (#"d", 1000000)])
      val maxIntOk =
        case Int.maxInt of
          NONE => true
        | SOME m =>
            let
              val oddM = if m mod 2 = 1 then m else m - 1
              val evenM = oddM - 1
              val r1 = List.map #1 (Bidi.reorderByLevel #2 [(#"a", 0), (#"b", oddM), (#"c", oddM)])
              val r2 = List.map #1 (Bidi.reorderByLevel #2 [(#"a", 0), (#"b", 1), (#"c", evenM), (#"d", evenM)])
            in
              r1 = [#"a", #"c", #"b"] andalso r2 = [#"a", #"c", #"d", #"b"]
            end
    in
      Expect.that ("unmatched leading PDI skipped in P2/P3",
                   #baseLevel rUnmatchedPdi = 1
                   andalso Vector.sub (#levels rUnmatchedPdi, 0) = 1
                   andalso Vector.sub (#levels rUnmatchedPdi, 1) = 1);
      Expect.that ("FSI skips nested LRI..PDI to resolve RTL",
                   #baseLevel rFsiNested = 0
                   andalso Vector.sub (#levels rFsiNested, 2) = 2
                   andalso Vector.sub (#levels rFsiNested, 4) = 1);
      Expect.that ("empty FSI before RTL yields baseLevel 1",
                   #baseLevel rEmptyFsi = 1);
      Expect.that ("2000 nested FSIs cap at maxDepth 125 in O(n)",
                   #baseLevel rDeepFsi = 0 andalso Vector.sub (#levels rDeepFsi, 2000) = 125);
      Expect.that ("reorderByLevel handles negative and even-only levels",
                   negOnly = [~1, 0, ~3] andalso negMix = [~1, 2, 1] andalso evenOnly = [2, 4, 4, 2]);
      Expect.that ("reorderByLevel nested levels 2/3/4",
                   nested234 = [#"A", #"D", #"B", #"C"]);
      Expect.that ("reorderByLevel sparse high levels and Int.maxInt",
                   sparseHuge = [#"a", #"c", #"d", #"b"] andalso maxIntOk)
    end

  val tests =
    Test.describe "unicode/bidi"
      [Test.it "version" (fn () => Expect.that ("18.0.0", Bidi.version = "18.0.0")),
       Test.it "bidiClass-all" testBidiClassAll,
       Test.it "mirrors-and-brackets" testMirrorsAndBrackets,
       Test.it "uax9-algorithm" testUax9Algorithm,
       Test.it "uax9-regressions" testUax9Regressions]
end

structure BidiMain = Main (struct val name = "unicode/bidi" val tests = BidiTest.tests end)
val () = BidiMain.main ()
