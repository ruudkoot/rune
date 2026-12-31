(* libraries: test/unit *)
(* Grapheme against Unicode's own test data: every line of
   tests/lib/unicode/GraphemeBreakTest.txt (copied by
   scripts/gen-unicode-tables.py from the version Grapheme follows) is a
   string of code points with ÷ where a cluster ends and × where it does
   not; Grapheme.clusters must cut the same string at the same places. One
   test for each, named by the number of its line. Run from the top of the
   tree. *)
structure GraphemeTest =
struct
  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)

  (* "÷ 0061 × 0308 ÷" to the clusters, each a list of code points *)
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

  (* the lines of cases, with their numbers *)
  val cases =
    let
      val f = TextIO.openIn "tests/lib/unicode/GraphemeBreakTest.txt"
      fun chomp l = if String.isSuffix "\n" l then String.substring (l, 0, size l - 1) else l
      fun loop (n, acc) =
        case TextIO.inputLine f of
          NONE => rev acc
        | SOME l => loop (n + 1, if String.isPrefix "\195\183" l then (n, chomp l) :: acc else acc)
    in
      loop (1, []) before TextIO.closeIn f
    end

  fun check (n, line) () =
    let
      val want = expected line
      val s = Utf8.implode (List.concat want)
      val got = map Utf8.explode (Grapheme.clusters s)
    in
      Expect.that ("GraphemeBreakTest " ^ Grapheme.version ^ ", line " ^ Int.toString n ^ ": " ^ line, got = want)
    end

  (* The columns of a cluster with the selector U+FE0F: two after a character
     with an emoji presentation sequence in the version's
     emoji-variation-sequences.txt, the character's own after any other. *)
  fun selector () =
    List.app
      (fn (what, codes, columns) =>
         Expect.eq Int.toString (what, columns, fn () => Grapheme.width Grapheme.ByCluster (Utf8.implode codes)))
      [("a letter", [0x61, 0xFE0F], 1),
       ("a letter with an accent", [0x65, 0x301, 0xFE0F], 1),
       ("a wide character", [0x4E00, 0xFE0F], 2),
       ("a mark alone", [0x301, 0xFE0F], 0),
       ("the selector alone", [0xFE0F], 0),
       ("a heart", [0x2764], 1),
       ("a heart as text", [0x2764, 0xFE0E], 1),
       ("a heart as an emoji", [0x2764, 0xFE0F], 2),
       ("a heart, an accent and the selector", [0x2764, 0x301, 0xFE0F], 1),
       ("a black star, which has no sequence", [0x2605, 0xFE0F], 1),
       ("a keycap", [0x31, 0xFE0F, 0x20E3], 2),
       ("a digit with a keycap and no selector", [0x31, 0x20E3], 1),
       ("a heart on fire", [0x2764, 0xFE0F, 0x200D, 0x1F525], 2),
       ("two clusters", [0x61, 0xFE0F, 0x2764, 0xFE0F], 3)]

  val tests =
    Test.describe "unicode/graphemes"
      (Test.it "width-selector" selector ::
       map (fn (n, line) => Test.it ("line-" ^ Int.toString n) (check (n, line))) cases)
end

structure GraphemeMain = Main (struct val name = "unicode/graphemes" val tests = GraphemeTest.tests end)
val () = GraphemeMain.main ()
