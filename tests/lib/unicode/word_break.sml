(* libraries: test/unit unicode *)
(* WordBreak (UAX #29) tests against Unicode 18.0.0 WordBreakTest.txt in
   tests/lib/unicode, plus property lookups, boundaries, words filtering,
   bounds checks, and ill-formed UTF-8 handling. Run from the top of the tree. *)
structure WordBreakTest =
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
      val f = TextIO.openIn "tests/lib/unicode/WordBreakTest.txt"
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
      val got = map Utf8.explode (WordBreak.segments s)
      val gotBounds = WordBreak.boundaries s
    in
      Expect.that ("WordBreakTest " ^ WordBreak.version ^ ", line " ^ Int.toString n ^ ": " ^ line,
                   got = want andalso gotBounds = wantBounds)
    end

  fun testProperties () =
    (Expect.that ("version 18.0.0", WordBreak.version = "18.0.0");
     Expect.that ("ASCII and Unicode WB properties",
                  WordBreak.property 0x41 = WordBreak.ALetter
                  andalso WordBreak.property 0x30 = WordBreak.Numeric
                  andalso WordBreak.property 0x20 = WordBreak.WSegSpace
                  andalso WordBreak.property 0x0D = WordBreak.CR
                  andalso WordBreak.property 0x0A = WordBreak.LF
                  andalso WordBreak.property 0x200D = WordBreak.ZWJ
                  andalso WordBreak.property 0x05D0 = WordBreak.Hebrew_Letter
                  andalso WordBreak.property 0x30AB = WordBreak.Katakana
                  andalso WordBreak.property 0x1F1FA = WordBreak.Regional_Indicator
                  andalso WordBreak.property 0x21 = WordBreak.Other
                  andalso WordBreak.property ~1 = WordBreak.Other
                  andalso WordBreak.property 0x110000 = WordBreak.Other))

  fun testWordsAndEdges () =
    let
      val s = "Hello, world! 42 don't caf\195\169 \230\151\165\230\156\172\232\170\158"
      val ws = WordBreak.words s
      val texts = map #3 ws
      val badUtf8 = "hi\255there"
      val segsBad = WordBreak.segments badUtf8
      fun raisesSub f = (ignore (f ()); false) handle Subscript => true
    in
      Expect.that ("empty boundaries/segments/words",
                   WordBreak.boundaries "" = []
                   andalso WordBreak.segments "" = []
                   andalso WordBreak.words "" = []);
      Expect.that ("words filters whitespace and punctuation, keeps CJK",
                   texts = ["Hello", "world", "42", "don't", "caf\195\169", "\230\151\165", "\230\156\172", "\232\170\158"]);
      Expect.that ("words byte offsets match substrings",
                   List.all (fn (a, b, w) => String.substring (s, a, b - a) = w) ws);
      Expect.that ("ill-formed UTF-8 byte isolated as segment",
                   segsBad = ["hi", "\255", "there"]);
      Expect.that ("next out-of-bounds raises Subscript",
                   raisesSub (fn () => WordBreak.next ("", 0))
                   andalso raisesSub (fn () => WordBreak.next ("a", ~1))
                   andalso raisesSub (fn () => WordBreak.next ("a", 1)))
    end

  val tests =
    Test.describe "unicode/word-break"
      ([Test.it "properties" testProperties,
        Test.it "words-and-edges" testWordsAndEdges]
       @ map (fn (n, line) => Test.it ("line-" ^ Int.toString n) (checkCase (n, line))) cases)
end

structure WordBreakMain = Main (struct val name = "unicode/word-break" val tests = WordBreakTest.tests end)
val () = WordBreakMain.main ()
