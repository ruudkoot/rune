(* libraries: test/unit unicode *)
(* SentenceBreak (UAX #29) tests against Unicode 18.0.0 SentenceBreakTest.txt
   in tests/lib/unicode, plus property lookups, boundaries, bounds checks,
   and ill-formed UTF-8 handling. Run from the top of the tree. *)
structure SentenceBreakTest =
struct
  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)

  fun expected line =
    let
      val body = case String.fields (fn c => c = #"#") line of b :: _ => b | [] => ""
      val words = String.tokens Char.isSpace body
      fun go ([], cur, acc) = rev (if null cur then acc else rev cur :: acc)
        | go (w :: ws, cur, acc) =
            if w = "\195\183" then go (ws, [], if null cur then acc else rev cur :: acc)
            else if w = "\195\151" then go (ws, cur, acc)
            else go (ws, hex w :: cur, acc)
    in
      go (words, [], [])
    end

  val cases =
    let
      val f = TextIO.openIn "tests/lib/unicode/SentenceBreakTest.txt"
      fun chomp l = if String.isSuffix "\n" l then String.substring (l, 0, size l - 1) else l
      fun loop (n, acc) =
        case TextIO.inputLine f of
          NONE => rev acc
        | SOME l => loop (n + 1, if String.isPrefix "\195\183" l then (n, chomp l) :: acc else acc)
    in
      loop (1, []) before TextIO.closeIn f
    end

  fun checkCase (n, line) () =
    let
      val want = expected line
      val segStrs = map Utf8.implode want
      val s = String.concat segStrs
      val wantBounds =
        let
          fun loop ([], off, acc) = rev (off :: acc)
            | loop (seg :: rest, off, acc) = loop (rest, off + String.size seg, off :: acc)
        in
          if String.size s = 0 then [] else loop (segStrs, 0, [])
        end
      val gotSegs = SentenceBreak.sentences s
      val got = map (fn (_, _, seg) => Utf8.explode seg) gotSegs
      val gotBounds = SentenceBreak.boundaries s
    in
      Expect.that ("SentenceBreakTest " ^ SentenceBreak.version ^ ", line " ^ Int.toString n ^ ": " ^ line,
                   got = want andalso gotBounds = wantBounds
                   andalso List.all (fn (a, b, seg) => String.substring (s, a, b - a) = seg) gotSegs)
    end

  fun testProperties () =
    (Expect.that ("version 18.0.0", SentenceBreak.version = "18.0.0");
     Expect.that ("ASCII and Unicode SB properties",
                  SentenceBreak.property 0x41 = SentenceBreak.Upper
                  andalso SentenceBreak.property 0x61 = SentenceBreak.Lower
                  andalso SentenceBreak.property 0x30 = SentenceBreak.Numeric
                  andalso SentenceBreak.property 0x20 = SentenceBreak.Sp
                  andalso SentenceBreak.property 0x2E = SentenceBreak.ATerm
                  andalso SentenceBreak.property 0x21 = SentenceBreak.STerm
                  andalso SentenceBreak.property 0x2C = SentenceBreak.SContinue
                  andalso SentenceBreak.property 0x29 = SentenceBreak.Close
                  andalso SentenceBreak.property 0x0D = SentenceBreak.CR
                  andalso SentenceBreak.property 0x0A = SentenceBreak.LF
                  andalso SentenceBreak.property 0x85 = SentenceBreak.Sep
                  andalso SentenceBreak.property 0x0301 = SentenceBreak.Extend
                  andalso SentenceBreak.property 0x2060 = SentenceBreak.Format
                  andalso SentenceBreak.property ~1 = SentenceBreak.Other
                  andalso SentenceBreak.property 0x110000 = SentenceBreak.Other))

  fun testSentencesAndEdges () =
    let
      val badUtf8 = "Hi.\255Bye."
      val segsBad = map #3 (SentenceBreak.sentences badUtf8)
      fun raisesSub f = (ignore (f ()); false) handle Subscript => true
    in
      Expect.that ("empty boundaries/sentences",
                   SentenceBreak.boundaries "" = []
                   andalso SentenceBreak.sentences "" = []);
      Expect.that ("U.S.A. abbreviation and decimal kept",
                   map #3 (SentenceBreak.sentences "U.S.A. is 1.5x big. Next!") = ["U.S.A. is 1.5x big. ", "Next!"]);
      Expect.that ("ill-formed UTF-8 byte isolated as segment",
                   segsBad = ["Hi.", "\255", "Bye."]);
      Expect.that ("next out-of-bounds raises Subscript",
                   raisesSub (fn () => SentenceBreak.next ("", 0))
                   andalso raisesSub (fn () => SentenceBreak.next ("a", ~1))
                   andalso raisesSub (fn () => SentenceBreak.next ("a", 1)))
    end

  val tests =
    Test.describe "unicode/sentence-break"
      ([Test.it "properties" testProperties,
        Test.it "sentences-and-edges" testSentencesAndEdges]
       @ map (fn (n, line) => Test.it ("line-" ^ Int.toString n) (checkCase (n, line))) cases)
end

structure SentenceBreakMain = Main (struct val name = "unicode/sentence-break" val tests = SentenceBreakTest.tests end)
val () = SentenceBreakMain.main ()
