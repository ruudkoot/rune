(* libraries: test/unit unicode *)
(* LineBreak (UAX #14) tests against Unicode 18.0.0 LineBreak.txt in
   tests/lib/unicode, plus line-break opportunities (mandatory, prohibited,
   allowed breaks, HH Unambiguous_Hyphen, and Regional_Indicator pairs).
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

  val tests =
    Test.describe "unicode/line-break"
      [Test.it "version" (fn () => Expect.that ("18.0.0", LineBreak.version = "18.0.0")),
       Test.it "lineBreakClass-all" testLineBreakClassAll,
       Test.it "opportunities" testOpportunities]
end

structure LineBreakMain = Main (struct val name = "unicode/line-break" val tests = LineBreakTest.tests end)
val () = LineBreakMain.main ()
