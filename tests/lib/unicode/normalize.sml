(* libraries: test/unit *)
(* Normalize against Unicode's own test data: every line of
   tests/lib/unicode/NormalizationTest.txt (copied by
   bin/rune-generate unicode from the version Normalize follows) has
   five columns c1 to c5, and the invariants of the file's header for the
   canonical and compatibility forms must hold:

     c2 == NFC(c1) == NFC(c2) == NFC(c3),       c4 == NFC(c4) == NFC(c5)
     c3 == NFD(c1) == NFD(c2) == NFD(c3),       c5 == NFD(c4) == NFD(c5)
     c4 == NFKC(c1) == NFKC(c2) == NFKC(c3) == NFKC(c4) == NFKC(c5)
     c5 == NFKD(c1) == NFKD(c2) == NFKD(c3) == NFKD(c4) == NFKD(c5)

   over code points (nfcList, nfdList, nfkcList, nfkdList) and over UTF-8
   (nfc, nfd, nfkc, nfkd), with isNFC/isNFKC and the quick checks agreeing.
   Then the rule of Part 1: every code point that it does not list is
   unchanged by all four forms. One test for each part, which names the
   lines that fail; run from the top of the tree. *)
structure NormalizeTest =
struct
  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)

  (* the parts: their names and their lines, each the line's number and its
     five columns *)
  val parts =
    let
      val f = TextIO.openIn "tests/lib/unicode/NormalizationTest.txt"
      fun columns l =
        let val body = case String.fields (fn c => c = #"#") l of b :: _ => b | [] => ""
        in List.take (map (map hex o String.tokens Char.isSpace) (String.fields (fn c => c = #";") body), 5) end
      fun loop (n, cur, acc) =
        case TextIO.inputLine f of
          NONE => rev (case cur of SOME (p, ls) => (p, rev ls) :: acc | NONE => acc)
        | SOME l =>
            if String.isPrefix "@Part" l then
              let val name = hd (String.tokens Char.isSpace l)
              in loop (n + 1, SOME (name, []), case cur of SOME (p, ls) => (p, rev ls) :: acc | NONE => acc) end
            else if String.isPrefix "#" l orelse String.size l < 2 then loop (n + 1, cur, acc)
            else
              case cur of
                SOME (p, ls) => loop (n + 1, SOME (p, (n, columns l) :: ls), acc)
              | NONE => loop (n + 1, cur, acc)
    in
      loop (1, NONE, []) before TextIO.closeIn f
    end

  val forms = [("NFC", Normalize.nfcList, Normalize.nfc, [2, 2, 2, 4, 4]),
               ("NFD", Normalize.nfdList, Normalize.nfd, [3, 3, 3, 5, 5]),
               ("NFKC", Normalize.nfkcList, Normalize.nfkc, [4, 4, 4, 4, 4]),
               ("NFKD", Normalize.nfkdList, Normalize.nfkd, [5, 5, 5, 5, 5])]

  (* what is wrong with one line: a message for each invariant that fails *)
  fun line (n, cs) =
    let
      val col = fn i => List.nth (cs, i - 1)
      fun one ((name, f, g, want), msgs) =
        case List.foldl
              (fn (w, (i, msgs)) =>
                 let
                   val x = col i
                   val y = col w
                   val bad = (if f x = y then [] else [name ^ "(c" ^ Int.toString i ^ ") over code points"])
                             @ (if g (Utf8.implode x) = Utf8.implode y then []
                                else [name ^ "(c" ^ Int.toString i ^ ") over UTF-8"])
                 in
                   (i + 1, msgs @ bad)
                 end)
              (1, msgs) want of
          (_, msgs) => msgs
      val invariants = List.foldl one [] forms
      (* isNFC/isNFKC and the quick checks, for each column *)
      fun qcCheck (x, msgs) =
        let
          val s = Utf8.implode x
          val isNfc = Normalize.nfc s = s
          val q = Normalize.quickCheck s
          val okC = Normalize.isNFC s = isNfc andalso Normalize.isNFCList x = isNfc
                    andalso (q <> Normalize.Yes orelse isNfc) andalso (q <> Normalize.No orelse not isNfc)
                    andalso Normalize.quickCheckList x = q
          val isNfkc = Normalize.nfkc s = s
          val qkc = Normalize.quickCheckNFKC s
          val okKC = Normalize.isNFKC s = isNfkc andalso Normalize.isNFKCList x = isNfkc
                     andalso (qkc <> Normalize.Yes orelse isNfkc) andalso (qkc <> Normalize.No orelse not isNfkc)
                     andalso Normalize.quickCheckNFKCList x = qkc
        in
          (if okC then msgs else msgs @ ["isNFC or quickCheck"])
          @ (if okKC then [] else ["isNFKC or quickCheckNFKC"])
        end
      val msgs = List.foldl qcCheck invariants cs
    in
      if null msgs then NONE
      else SOME ("line " ^ Int.toString n ^ ": " ^ String.concatWith ", " msgs)
    end

  (* a part: every line, the first ten failures named *)
  fun part (name, ls) () =
    let
      val bad = List.mapPartial line ls
    in
      List.app (fn m => Expect.that (m, false)) (List.take (bad, Int.min (10, length bad)));
      Expect.that (name ^ ": " ^ Int.toString (length bad) ^ " of " ^ Int.toString (length ls)
                   ^ " lines fail (NormalizationTest " ^ Normalize.version ^ ")", null bad)
    end

  (* whether the code point c is its own NFC, NFD, NFKC, and NFKD, as a list
     and as UTF-8 *)
  fun unchanged c =
    let val s = Utf8.encode c
    in Normalize.nfcList [c] = [c] andalso Normalize.nfdList [c] = [c]
       andalso Normalize.nfkcList [c] = [c] andalso Normalize.nfkdList [c] = [c]
       andalso Normalize.nfc s = s andalso Normalize.nfd s = s
       andalso Normalize.nfkc s = s andalso Normalize.nfkd s = s
       andalso Normalize.isNFC s andalso Normalize.isNFKC s end

  (* Part 1's rule: the code points it does not list are unchanged *)
  fun unlisted () =
    let
      val listed = Array.array (0x110000, false)
      val part1 = case List.find (fn (p, _) => p = "@Part1") parts of SOME (_, ls) => ls | NONE => []
      val () = List.app (fn (_, cs) => case hd cs of [c] => Array.update (listed, c, true) | _ => ()) part1
      fun go (c, bad, count) =
        if c > 0x10FFFF then (bad, count)
        else if c = 0xD800 then go (0xE000, bad, count)
        else if Array.sub (listed, c) then go (c + 1, bad, count)
        else if unchanged c orelse length bad >= 10 then go (c + 1, bad, count + 1)
        else go (c + 1, c :: bad, count + 1)
      val (bad, count) = go (0, [], 0)
    in
      List.app (fn c => Expect.that ("U+" ^ Int.fmt StringCvt.HEX c ^ " changes", false)) (rev bad);
      Expect.that (Int.toString count ^ " code points not in Part 1 are unchanged by NFC, NFD, NFKC, and NFKD", null bad)
    end

  (* canonical reordering stability, long combining-mark DoS safety, and
     scalar validation in quickCheckList/isNFCList even after an early No *)
  fun stabilityAndEdges () =
    let
      (* 0x0300, 0x0301, 0x0302 all have ccc=230; 0x0323 has ccc=220; 0x0345 has ccc=240 *)
      val inp = [0x61, 0x0345, 0x0302, 0x0300, 0x0323, 0x0301]
      val want = [0x61, 0x0323, 0x0302, 0x0300, 0x0301, 0x0345]
      (* 4000 alternating ccc=230 and ccc=220 marks: must stay stable and not overflow stack *)
      fun buildMarks (0, acc) = 0x78 :: acc
        | buildMarks (k, acc) =
            buildMarks (k - 1, (if k mod 2 = 0 then 0x0301 else 0x0323) :: acc)
      val bigMarks = buildMarks (4000, [])
      val bigNfd = Normalize.nfdList bigMarks
      val bigNfc = Normalize.nfcList bigMarks
      fun checkOrdered [] = true
        | checkOrdered [_] = true
        | checkOrdered (a :: (rest as b :: _)) =
            Normalize.combiningClass a <= Normalize.combiningClass b andalso checkOrdered rest
      val isChr = fn Chr => true | _ => false
    in
      Expect.that ("reorder preserves relative order of equal combining classes",
                   Normalize.nfdList inp = want);
      Expect.that ("4000 combining marks reorder cleanly without stack overflow",
                   length bigNfd = 4001 andalso hd bigNfd = 0x78
                   andalso checkOrdered (tl bigNfd)
                   andalso length bigNfc = 4001 andalso Normalize.isNFCList bigNfc);
      Expect.raises ("quickCheckList raises Chr even after early No",
                     isChr, fn () => Normalize.quickCheckList [0x0340, 0xD800]);
      Expect.raises ("quickCheckNFKCList raises Chr even after early No",
                     isChr, fn () => Normalize.quickCheckNFKCList [0xFB01, 0xD800]);
      Expect.raises ("isNFCList raises Chr even after early No",
                     isChr, fn () => Normalize.isNFCList [0x0340, 0xD800]);
      Expect.raises ("isNFKCList raises Chr even after early No",
                     isChr, fn () => Normalize.isNFKCList [0xFB01, 0xD800])
    end

  val tests =
    Test.describe "unicode/normalize"
      (map (fn p as (name, _) => Test.it (String.extract (name, 1, NONE)) (part p)) parts
       @ [Test.it "Part1-unlisted" unlisted,
          Test.it "stability-and-edges" stabilityAndEdges])
end

structure NormalizeMain = Main (struct val name = "unicode/normalize" val tests = NormalizeTest.tests end)
val () = NormalizeMain.main ()
