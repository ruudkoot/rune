(* libraries: test/unit unicode *)
(* LineBreak (UAX #14) tests against Unicode 18.0.0 LineBreak.txt and
   LineBreakTest.txt in tests/lib/unicode, plus line-break opportunities
   (mandatory, prohibited, allowed breaks, HH Unambiguous_Hyphen, and
   Regional_Indicator pairs).
   Run from the top of the tree. *)
structure LineBreakTest =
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

  fun parseLb s =
    case s of
      "AI" => LineBreak.AI | "AK" => LineBreak.AK | "AL" => LineBreak.AL
    | "AP" => LineBreak.AP | "AS" => LineBreak.AS | "B2" => LineBreak.B2
    | "BA" => LineBreak.BA | "BB" => LineBreak.BB | "BK" => LineBreak.BK
    | "CB" => LineBreak.CB | "CJ" => LineBreak.CJ | "CL" => LineBreak.CL
    | "CM" => LineBreak.CM | "CP" => LineBreak.CP | "CR" => LineBreak.CR
    | "EB" => LineBreak.EB | "EM" => LineBreak.EM | "EX" => LineBreak.EX
    | "GL" => LineBreak.GL | "H2" => LineBreak.H2 | "H3" => LineBreak.H3
    | "HH" => LineBreak.HH | "HL" => LineBreak.HL | "HY" => LineBreak.HY
    | "ID" => LineBreak.ID | "IN" => LineBreak.IN | "IS" => LineBreak.IS
    | "JL" => LineBreak.JL | "JT" => LineBreak.JT | "JV" => LineBreak.JV
    | "LF" => LineBreak.LF | "NL" => LineBreak.NL | "NS" => LineBreak.NS
    | "NU" => LineBreak.NU | "OP" => LineBreak.OP | "PO" => LineBreak.PO
    | "PR" => LineBreak.PR | "QU" => LineBreak.QU | "RI" => LineBreak.RI
    | "SA" => LineBreak.SA | "SG" => LineBreak.SG | "SP" => LineBreak.SP
    | "SY" => LineBreak.SY | "VF" => LineBreak.VF | "VI" => LineBreak.VI
    | "WJ" => LineBreak.WJ | "XX" => LineBreak.XX | "ZW" => LineBreak.ZW
    | "ZWJ" => LineBreak.ZWJ
    | _ => raise Fail ("unknown Line_Break: " ^ s)

  fun testLineBreakClassAll () =
    let
      val arr = Array.array (top, LineBreak.XX)
      val f = TextIO.openIn "tests/lib/unicode/LineBreak.txt"
      fun setRange (a, b, v) =
        let fun go i = if i > b then () else (Array.update (arr, i, v); go (i + 1))
        in go a end
      fun loop () =
        case TextIO.inputLine f of
          NONE => ()
        | SOME line =>
            let val body = case String.fields (fn c => c = #"#") line of b :: _ => trim b | [] => ""
            in
              if body <> "" then
                (case List.map trim (String.fields (fn c => c = #";") body) of
                   rng :: prop :: _ =>
                     let val (a, b) = splitRange rng
                     in setRange (a, b, parseLb prop) end
                 | _ => ())
              else ();
              loop ()
            end
      val () = loop ()
      val () = TextIO.closeIn f
      fun checkAll i =
        if i >= top then true
        else LineBreak.lineBreakClass i = Array.sub (arr, i) andalso checkAll (i + 1)
    in
      Expect.that ("LineBreak.lineBreakClass matches LineBreak.txt for all 0..0x10FFFF", checkAll 0);
      Expect.that ("LineBreak.lineBreakClass out-of-range defaults to XX",
                   LineBreak.lineBreakClass ~1 = LineBreak.XX andalso LineBreak.lineBreakClass 0x110000 = LineBreak.XX);
      Expect.that ("Unicode 18.0.0 HH Unambiguous_Hyphen",
                   LineBreak.lineBreakClass 0x2010 = LineBreak.HH
                   andalso LineBreak.lineBreakClass 0x05BE = LineBreak.HH)
    end

  fun testOpportunities () =
    let
      val ops1 = LineBreak.opportunities "a b\r\nc"
      val opsMaqaf = LineBreak.opportunities "\215\144\214\190a" (* Alef + Maqaf + a *)
      val opsRi = LineBreak.opportunities "\240\159\135\186\240\159\135\184\240\159\135\186\240\159\135\184"
    in
      Expect.that ("empty string", Vector.length (LineBreak.opportunities "") = 0);
      Expect.that ("a b\\r\\nc break kinds",
                   Vector.sub (ops1, 0) = (1, LineBreak.BreakProhibited)
                   andalso Vector.sub (ops1, 1) = (2, LineBreak.BreakAllowed)
                   andalso Vector.sub (ops1, 2) = (3, LineBreak.BreakProhibited)
                   andalso Vector.sub (ops1, 3) = (4, LineBreak.BreakProhibited)
                   andalso Vector.sub (ops1, 4) = (5, LineBreak.BreakMandatory)
                   andalso Vector.sub (ops1, 5) = (6, LineBreak.BreakMandatory));
      Expect.that ("LB21 & LB21a with HH (Hebrew Maqaf)",
                   #2 (Vector.sub (opsMaqaf, 0)) = LineBreak.BreakProhibited
                   andalso #2 (Vector.sub (opsMaqaf, 1)) = LineBreak.BreakProhibited);
      Expect.that ("LB30a Regional_Indicator pairs",
                   #2 (Vector.sub (opsRi, 0)) = LineBreak.BreakProhibited
                   andalso #2 (Vector.sub (opsRi, 1)) = LineBreak.BreakAllowed
                   andalso #2 (Vector.sub (opsRi, 2)) = LineBreak.BreakProhibited
                   andalso #2 (Vector.sub (opsRi, 3)) = LineBreak.BreakMandatory)
    end

  fun testUax14Rules () =
    let
      fun kindAt (s, idx) = #2 (Vector.sub (LineBreak.opportunities s, idx))
      val saThai = Utf8.implode [0x0061, 0x002D, 0x0E34, 0x0062]
      val lb10Zwj = Utf8.implode [0x0020, 0x200D, 0x0301, 0x0031]
      val guillemets = "a \194\171 foo \194\187 b"
      val lb21aCm = Utf8.implode [0x05D0, 0x2010, 0x0301, 0x0061]
      val aksara1 = Utf8.implode [0x11003, 0x1B05, 0x1B44, 0x1B13]
      val aksara2 = Utf8.implode [0x1BC0, 0x1BC0, 0x1BF2]
      val riCm = Utf8.implode [0x1F1FA, 0x0301, 0x1F1F8, 0x1F1FA]
      val cnEpEm = Utf8.implode [0x1F02C, 0x1F3FB]
      val manySpaces = CharVector.tabulate (5000, fn _ => #" ")
      val opsSpaces = LineBreak.opportunities manySpaces
      val manyRi = Utf8.implode (List.tabulate (2000, fn _ => 0x1F1FA))
      val opsManyRi = LineBreak.opportunities manyRi
    in
      Expect.that ("LB1 SA Mn resolves to CM (no break after HY before Thai Mn)",
                   kindAt (saThai, 1) = LineBreak.BreakProhibited
                   andalso kindAt (saThai, 2) = LineBreak.BreakAllowed);
      Expect.that ("LB10 remaining ZWJ treated as AL (attaches to NU after CM)",
                   kindAt (lb10Zwj, 0) = LineBreak.BreakAllowed
                   andalso kindAt (lb10Zwj, 1) = LineBreak.BreakProhibited
                   andalso kindAt (lb10Zwj, 2) = LineBreak.BreakProhibited);
      Expect.that ("LB15a/LB15b French guillemets keep inner space, allow outer",
                   kindAt (guillemets, 1) = LineBreak.BreakAllowed
                   andalso kindAt (guillemets, 3) = LineBreak.BreakProhibited
                   andalso kindAt (guillemets, 7) = LineBreak.BreakProhibited
                   andalso kindAt (guillemets, 9) = LineBreak.BreakAllowed);
      Expect.that ("non-Pi ASCII quote allows break before (",
                   kindAt ("\"hi\" (world)", 4) = LineBreak.BreakAllowed);
      Expect.that ("LB15c/LB15d SP / IS NU vs x IS",
                   kindAt ("a .5", 1) = LineBreak.BreakAllowed
                   andalso kindAt ("a .5", 2) = LineBreak.BreakProhibited
                   andalso kindAt ("a . b", 1) = LineBreak.BreakProhibited);
      Expect.that ("LB20a word-initial hyphen does not break before letter",
                   kindAt ("-foo", 0) = LineBreak.BreakProhibited
                   andalso kindAt ("a -foo", 1) = LineBreak.BreakAllowed
                   andalso kindAt ("a -foo", 2) = LineBreak.BreakProhibited);
      Expect.that ("LB21a HL HH CM x AL across combining mark",
                   kindAt (lb21aCm, 2) = LineBreak.BreakProhibited);
      Expect.that ("LB25 exact numeric sequences vs non-numeric punctuation",
                   kindAt ("(100)%", 4) = LineBreak.BreakProhibited
                   andalso kindAt ("(foo)%", 4) = LineBreak.BreakAllowed
                   andalso kindAt ("$(100)", 0) = LineBreak.BreakProhibited
                   andalso kindAt ("$(.5)", 0) = LineBreak.BreakProhibited
                   andalso kindAt ("$(foo)", 0) = LineBreak.BreakAllowed
                   andalso kindAt ("1/2", 1) = LineBreak.BreakProhibited
                   andalso kindAt ("a/2", 1) = LineBreak.BreakAllowed);
      Expect.that ("LB28a Aksara orthographic syllables",
                   kindAt (aksara1, 0) = LineBreak.BreakProhibited
                   andalso kindAt (aksara1, 1) = LineBreak.BreakProhibited
                   andalso kindAt (aksara1, 2) = LineBreak.BreakProhibited
                   andalso kindAt (aksara2, 0) = LineBreak.BreakProhibited
                   andalso kindAt (aksara2, 1) = LineBreak.BreakProhibited);
      Expect.that ("LB30a Regional_Indicator pair across combining mark",
                   kindAt (riCm, 0) = LineBreak.BreakProhibited
                   andalso kindAt (riCm, 1) = LineBreak.BreakProhibited
                   andalso kindAt (riCm, 2) = LineBreak.BreakAllowed);
      Expect.that ("LB30b unassigned Extended_Pictographic x EM",
                   kindAt (cnEpEm, 0) = LineBreak.BreakProhibited);
      Expect.that ("O(n) stress on 5000 spaces and 2000 RIs",
                   Vector.length opsSpaces = 5000
                   andalso #2 (Vector.sub (opsSpaces, 0)) = LineBreak.BreakProhibited
                   andalso #2 (Vector.sub (opsSpaces, 4999)) = LineBreak.BreakMandatory
                   andalso Vector.length opsManyRi = 2000
                   andalso #2 (Vector.sub (opsManyRi, 0)) = LineBreak.BreakProhibited
                   andalso #2 (Vector.sub (opsManyRi, 1)) = LineBreak.BreakAllowed)
    end

  (* a line of LineBreakTest.txt: its code points, and whether the line may
     break after each *)
  fun parseCase line =
    let
      val body = case String.fields (fn c => c = #"#") line of b :: _ => b | [] => ""
      fun go ([], cps, breaks) = (rev cps, tl (rev breaks))
        | go (w :: ws, cps, breaks) =
            if w = "\195\183" then go (ws, cps, true :: breaks)
            else if w = "\195\151" then go (ws, cps, false :: breaks)
            else go (ws, hex w :: cps, breaks)
    in
      go (String.tokens Char.isSpace body, [], [])
    end

  (* every line of LineBreakTest.txt, the first ten failures named *)
  fun testLineBreakTest () =
    let
      val f = TextIO.openIn "tests/lib/unicode/LineBreakTest.txt"
      fun fails line =
        let val (cps, want) = parseCase line
        in
          Vector.foldr (fn ((_, kind), breaks) => (kind <> LineBreak.BreakProhibited) :: breaks) []
            (LineBreak.opportunities (Utf8.implode cps)) <> want
        end
      fun loop (n, count, bad) =
        case TextIO.inputLine f of
          NONE => (count, rev bad)
        | SOME line =>
            if String.isPrefix "#" line orelse String.size line < 2 then loop (n + 1, count, bad)
            else loop (n + 1, count + 1, if fails line then (n, line) :: bad else bad)
      val (count, bad) = loop (1, 0, []) before TextIO.closeIn f
    in
      List.app (fn (n, line) => Expect.that ("line " ^ Int.toString n ^ ": " ^ trim line, false))
        (List.take (bad, Int.min (10, length bad)));
      Expect.that (Int.toString (length bad) ^ " of " ^ Int.toString count ^ " lines fail (LineBreakTest "
                   ^ LineBreak.version ^ ")", count > 0 andalso null bad)
    end

  val tests =
    Test.describe "unicode/line-break"
      [Test.it "version" (fn () => Expect.that ("18.0.0", LineBreak.version = "18.0.0")),
       Test.it "lineBreakClass-all" testLineBreakClassAll,
       Test.it "opportunities" testOpportunities,
       Test.it "uax14-rules" testUax14Rules,
       Test.it "LineBreakTest" testLineBreakTest]
end

structure LineBreakMain = Main (struct val name = "unicode/line-break" val tests = LineBreakTest.tests end)
val () = LineBreakMain.main ()
