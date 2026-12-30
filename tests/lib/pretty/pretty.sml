(* libraries: test/unit random *)
(* Pretty: golden layouts of a value at several widths, the budgets, the
   annotations; and properties on random documents -- a layout keeps the
   text, a group that fits is on one line, and no line is wider than the
   width but where one piece of text alone is. *)
structure PrettyTest =
struct
  val check = Expect.that

  open Pretty
  fun list xs = sequence {opening = "[", closing = "]", separator = ","} xs
  fun tuple xs = sequence {opening = "(", closing = ")", separator = ","} xs
  fun int n = text (Int.toString n)

  val value : unit doc = tuple [list (List.tabulate (6, int)), text "\"a string\"", list [list [int 1, int 2], list []]]

  fun goldens () =
    (check ("wide", render 80 value = "([0, 1, 2, 3, 4, 5], \"a string\", [[1, 2], []])");
     check ("narrow", render 30 value = "([0, 1, 2, 3, 4, 5],\n \"a string\",\n [[1, 2], []])");
     check ("narrower", render 12 value = "([0,\n  1,\n  2,\n  3,\n  4,\n  5],\n \"a string\",\n [[1, 2],\n  []])");
     check ("nest and line", render 5 (group (concat [text "let", nest 2 (concat [line, text "x"]), line, text "end"]))
                             = "let\n  x\nend");
     check ("fits", render 20 (group (concat [text "let", nest 2 (concat [line, text "x"]), line, text "end"])) = "let x end");
     check ("cut", render 80 (group (concat [text "a", cut, text "b"])) = "ab");
     check ("hardline breaks its group", render 80 (group (concat [text "a", line, text "b", hardline, text "c"]))
                                         = "a\nb\nc");
     check ("wide characters", render 5 (group (concat [text "\228\184\173\230\150\135", line, text "x"])) = "\228\184\173\230\150\135\nx");
     check ("break, flat", render 80 (group (concat [text "ab", break (2, 4), text "cd"])) = "ab  cd");
     check ("break, broken", render 3 (group (concat [text "ab", break (2, 4), text "cd"])) = "ab\n    cd");
     check ("break in a nest", render 3 (nest 2 (group (concat [text "ab", break (1, ~1), text "cd"]))) = "ab\n cd");
     check ("sized fits as its width", render 6 (group (concat [sized ("\027[1mab\027[0m", 2), line, text "cd"]))
                                       = "\027[1mab\027[0m cd");
     check ("sized breaks as its width", render 4 (group (concat [sized ("ab", 4), line, text "cd"])) = "ab\ncd");
     check ("align", render 5 (concat [text "x = ", align (group (concat [text "ab", line, text "cd"]))]) = "x = ab\n    cd");
     check ("a sequence aligns after its opening where it begins",
            render 12 (concat [text "val x = ", list [int 1, int 2, int 3]]) = "val x = [1,\n         2,\n         3]"))

  fun budgets () =
    let
      val deep : unit doc = list [list [list [list [int 1]]]]
      val long : unit doc = list (List.tabulate (10, int))
    in
      check ("depth", render 80 (bound {depth = SOME 2, length = NONE, nodes = NONE} deep) = "[[...]]");
      check ("length", render 80 (bound {depth = NONE, length = SOME 3, nodes = NONE} long) = "[0, 1, 2, ...]");
      check ("nodes", render 80 (bound {depth = NONE, length = NONE, nodes = SOME 4}
                                       (tuple [list [int 1, int 2], list [int 3, int 4]])) = "([1, 2], [...])");
      check ("no limit", render 80 (bound {depth = NONE, length = NONE, nodes = NONE} long) = render 80 long)
    end

  fun annotations () =
    check ("annotations", renderWith {width = 80, start = fn a => "<" ^ a ^ ">", finish = fn a => "</" ^ a ^ ">"}
                                     (concat [text "val ", annotate ("name", text "x"), text " = 1"])
                          = "val <name>x</name> = 1")

  (* random documents of sequences, groups and nesting *)
  fun draw (d, g) =
    let val (k, g) = Random.int (0, if d = 0 then 1 else 5) g
    in
      case k of
        0 => let val (n, g) = Random.int (0, 12) g in (text (CharVector.tabulate (n, fn i => Char.chr (97 + i mod 26))), g) end
      | 1 => let val (n, g) = Random.int (0, 99999) g in (int n, g) end
      | 2 =>
          let
            val (n, g) = Random.int (0, 5) g
            fun items (0, g, acc) = (rev acc, g)
              | items (k, g, acc) = let val (x, g) = draw (d - 1, g) in items (k - 1, g, x :: acc) end
            val (xs, g) = items (n, g, [])
          in
            (list xs, g)
          end
      | 3 => let val (x, g) = draw (d - 1, g) val (y, g) = draw (d - 1, g) in (group (concat [x, line, y]), g) end
      | 4 => let val (x, g) = draw (d - 1, g) val (n, g) = Random.int (0, 4) g in (nest n (concat [cut, x]), g) end
      | _ => let val (x, g) = draw (d - 1, g) in (annotate ((), x), g) end
    end

  fun squeeze s = String.implode (List.filter (not o Char.isSpace) (String.explode s))
  fun lines s = String.fields (fn c => c = #"\n") s
  fun longestText d =
    foldl (fn (Text s, m) => Int.max (m, size s) | (_, m) => m) 0 (layout 1000000 d)

  fun properties () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (d, g) = draw (5, g)
              val (w, g) = Random.int (8, 60) g
              val r = render w d
              val wide = render 1000000 (group d)
              (* a line wider than w is one where a word and the
                 indentation before it are all there is *)
              val ok = squeeze r = squeeze (flat d)
                       andalso wide = flat d
                       andalso List.all (fn l => size l <= Int.max (w, longestText d + 40)) (lines r)
            in
              if ok then go (k - 1, g)
              else (print ("width " ^ Int.toString w ^ ": text kept " ^ Bool.toString (squeeze r = squeeze (flat d))
                           ^ ", wide is flat " ^ Bool.toString (wide = flat d) ^ "\n" ^ String.toString r ^ "\nflat: "
                           ^ String.toString (flat d) ^ "\nwide: " ^ String.toString wide ^ "\n"); false)
            end
    in
      check ("random documents", go (500, Random.fromSeed 0w31))
    end

  fun negativeIndent () =
    let
      val doc : unit doc = nest ~5 (concat [text "a", line, text "b"])
      val annDoc = annotate ("em", nest ~4 (concat [text "x", line, text "y"]))
      val r = render 2 doc
      val rw = renderWith {width = 2, start = fn t => "<" ^ t ^ ">", finish = fn t => "</" ^ t ^ ">"} annDoc
      val pieces = layout 2 doc
      (* Negative indent must clamp col to 0, NOT leave phantom negative columns *)
      val groupAfterNegDoc : unit doc =
        nest ~10 (concat [text "a", line, group (concat [text "123456", line, text "7890"])])
      val alignAfterNegDoc : unit doc =
        nest ~10 (concat [text "a", line, text "xy", align (concat [text "1", hardline, text "2"])])
      val cancelNegDoc : unit doc =
        nest ~5 (nest 7 (concat [text "a", line, text "b"]))
      val hardAfterNegDoc : unit doc =
        nest ~5 (concat [text "a", hardline, text "b"])
      val groupAfterNeg = render 6 groupAfterNegDoc
      val alignAfterNeg = render 80 alignAfterNegDoc
      val cancelNeg = render 2 cancelNegDoc
      val hardAfterNeg = layout 80 hardAfterNegDoc
    in
      check ("negative nest indent clamps Newline and col to 0 (Bug #28)",
             r = "a\nb"
             andalso rw = "<em>x\ny</em>"
             andalso pieces = [Text "a", Newline 0, Text "b"]
             andalso hardAfterNeg = [Text "a", Newline 0, Text "b"]
             andalso groupAfterNeg = "a\n123456\n7890"
             andalso alignAfterNeg = "a\nxy1\n  2"
             andalso cancelNeg = "a\n  b")
    end

  fun edgeWidthsAndOverflow () =
    let
      val maxW = case Int.maxInt of SOME m => m | NONE => 1073741823
      val minW = case Int.minInt of SOME m => m | NONE => ~1073741824
      val cutDoc : unit doc = group (concat [text "", cut, text ""])
      val lineDoc : unit doc = group (concat [text "", line, text ""])
      val abDoc : unit doc = group (concat [text "a", line, text "b"])
      val negSized : unit doc = group (concat [text "123456", sized ("x", ~5), line, text "y"])
      val hugeSized : unit doc = group (concat [text "a", sized ("X", maxW), line, text "b"])
      val extremeNestDoc : unit doc = nest minW (nest ~10 (concat [text "a", line, text "b"]))
      val trailingDoc : unit doc = concat [group (concat [text "a", line, text "b"]), text "12345"]
      val cjkSeqDoc : unit doc =
        sequence {opening = "\227\128\144", closing = "\227\128\145", separator = ","}
                 [text "a", text "b"]
      val extremeNest = render 4 extremeNestDoc
      val trailingFit = render 6 trailingDoc
      val trailingFitsWide = render 8 trailingDoc
      val cjkSeq = render 4 cjkSeqDoc
      val seqSample : unit doc = list [int 1, int 2]
      val bDepth0 = render 80 (bound {depth = SOME 0, length = NONE, nodes = NONE} seqSample)
      val bLen0 = render 80 (bound {depth = NONE, length = SOME 0, nodes = NONE} seqSample)
      val bNodes0 = render 80 (bound {depth = NONE, length = NONE, nodes = SOME 0} seqSample)
      val bNeg = render 80 (bound {depth = SOME (~1), length = SOME (~1), nodes = SOME (~1)} seqSample)
      val bMax = render 80 (bound {depth = SOME maxW, length = SOME maxW, nodes = SOME maxW} seqSample)
    in
      check ("zero, negative, and extreme widths/indents/sized widths",
        render 0 cutDoc = ""
        andalso render 0 lineDoc = "\n"
        andalso render (~5) cutDoc = "\n"
        andalso render minW abDoc = "a\nb"
        andalso render maxW abDoc = "a b"
        andalso render 4 negSized = "123456x\ny"
        andalso render 10 hugeSized = "aX\nb"
        andalso extremeNest = "a\nb"
        andalso trailingFit = "a\nb12345"
        andalso trailingFitsWide = "a b12345"
        andalso cjkSeq = "\227\128\144a,\n  b\227\128\145");
      check ("bound edge budgets (0, negative, maxInt)",
        bDepth0 = "..."
        andalso bLen0 = "[...]"
        andalso bNodes0 = "[...]"
        andalso bNeg = "..."
        andalso bMax = "[1, 2]")
    end

  fun deepLinearityAndStackSafety () =
    let
      (* 8000 nested Groups around a line-overflowing leaf: O(1) fits keeps this linear *)
      val leaf : unit doc = text "012345678901234567890123456789"
      fun mkDeepGroups (0, acc) = acc
        | mkDeepGroups (k, acc) = mkDeepGroups (k - 1, group (concat [cut, acc]))
      val deepG = mkDeepGroups (8000, leaf)
      val renderedDeep = render 20 deepG
      val flatDeep = flat deepG
      val boundedDeep = render 20 (bound {depth = SOME 5, length = NONE, nodes = NONE} deepG)

      (* Left-nested concat of 4000 zero-width groups (no break) followed by overflowing text *)
      fun mkLeftCats (0, acc) = acc
        | mkLeftCats (k, acc) = mkLeftCats (k - 1, concat [acc, group empty])
      val leftCat = concat [mkLeftCats (4000, group (concat [text "a", line, text "b"])), leaf]
      val renderedLeft = render 20 leftCat

      (* Long 2000-element sequence *)
      val longSeq : unit doc = list (List.tabulate (2000, int))
      val longSeqRendered = render 20 longSeq
      val longSeqLines = List.length (lines longSeqRendered)
    in
      check ("deep nested groups (8000) + left-nested cats (4000) + long sequence (2000)",
        String.size renderedDeep = 8000 + 30
        andalso flatDeep = "012345678901234567890123456789"
        andalso boundedDeep = renderedDeep
        andalso renderedLeft = "a\nb012345678901234567890123456789"
        andalso longSeqLines = 2000)
    end

  val tests =
    Test.describe "pretty"
      [Test.it "goldens" goldens, Test.it "budgets" budgets, Test.it "annotations" annotations,
       Test.it "properties" properties, Test.it "negative-indent" negativeIndent,
       Test.it "edge-widths-and-overflow" edgeWidthsAndOverflow,
       Test.it "deep-linearity-and-stack-safety" deepLinearityAndStackSafety]
end

structure PrettyMain = Main (struct val name = "pretty" val tests = PrettyTest.tests end)
val () = PrettyMain.main ()
