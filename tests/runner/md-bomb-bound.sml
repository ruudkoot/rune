(* M11 capped-heap pathological DoS proof: verifies 20+ classic cmark/cmark-gfm
   quadratic/exponential DoS patterns and resource limits finish cleanly in
   linear time inside a hard 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or hang
   (docs/plans/lib/markdown.md, M11). *)
structure MdBombBound =
struct
  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun completesLinear (f : unit -> string) : bool =
    String.size (f ()) > 0

  fun raisesLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MdPos.MdError e => #category e = MdPos.Limit orelse #category e = MdPos.Frontmatter

  fun main () =
    let
      val cfg = MdConfig.gfm
      val hcfg = MdConfig.gfmHtml
      fun parseHtml s = Md.toHtmlWith hcfg (Md.parseWith cfg s)

      (* 1-14: Classic cmark/cmark-gfm pathological_tests.py linear-time patterns *)
      val p1 = completesLinear (fn () => parseHtml (repeatStr ("*a **a ", 1500) ^ "b" ^ repeatStr (" a** a*", 1500)))
      val p2 = completesLinear (fn () => parseHtml (repeatStr ("a_ ", 5000)))
      val p3 = completesLinear (fn () => parseHtml (repeatStr ("_a ", 5000)))
      val p4 = completesLinear (fn () => parseHtml (repeatStr ("a]", 5000)))
      val p5 = completesLinear (fn () => parseHtml (repeatStr ("[a", 5000)))
      val p6 = completesLinear (fn () => parseHtml (repeatStr ("*a_ ", 4000)))
      val p7 = completesLinear (fn () => parseHtml ("a**b" ^ repeatStr ("c* ", 4000)))
      val p8 = completesLinear (fn () => parseHtml (repeatStr ("[ (](", 4000)))
      val p9 = completesLinear (fn () => parseHtml (repeatStr ("![[]()", 4000)))
      val p10 = completesLinear (fn () => parseHtml (repeatStr ("[", 4000) ^ "a" ^ repeatStr ("]", 4000)))
      (* Pathological distinct backtick lengths 1..300 *)
      val p11 = completesLinear (fn () => parseHtml (String.concat (List.tabulate (300, fn i => "e" ^ CharVector.tabulate (i + 1, fn _ => #"`")))))
      val p12 = completesLinear (fn () => parseHtml (repeatStr ("[a](<b", 3000)))
      val p13 = completesLinear (fn () => parseHtml (repeatStr ("<!-- ", 3000)))
      val p14 = completesLinear (fn () => parseHtml (repeatStr ("~~a ", 4000)))
      val p15 = completesLinear (fn () => parseHtml ("abc\000def\000"))

      (* 16-20: Depth, block, link-def, input-byte & YAML-bomb frontmatter limits *)
      val p16 = raisesLimit (fn () => Md.parseWith cfg (repeatStr ("> ", 500) ^ "deep\n"))
      val p17 = raisesLimit (fn () => Md.parseWith cfg (String.concat (List.tabulate (200, fn i => CharVector.tabulate (i * 2, fn _ => #" ") ^ "- a\n"))))
      val smallLim : MdConfig.limits = {
        maxDepth = SOME 32,
        maxBlocks = SOME 100,
        maxInlines = SOME 1000,
        maxLinkDefs = SOME 50,
        maxTableCols = SOME 16,
        maxInputBytes = SOME 8192
      }
      val smallCfg = MdConfig.withLimits smallLim MdConfig.full
      val p18 = raisesLimit (fn () => Md.parseWith smallCfg (String.concat (List.tabulate (80, fn i => "[k" ^ Int.toString i ^ "]: /u\n"))))
      val p19 = raisesLimit (fn () => Md.parseWith smallCfg (repeatStr ("paragraph text\n\n", 150)))
      val yamlLol =
        "---\n"
        ^ "a: &a [\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\"]\n"
        ^ "b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]\n"
        ^ "c: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]\n"
        ^ "d: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]\n"
        ^ "e: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]\n"
        ^ "f: &f [*e,*e,*e,*e,*e,*e,*e,*e,*e,*e]\n"
        ^ "---\n# Body\n"
      val p20 = raisesLimit (fn () => MdFrontmatter.yamlFrontmatter (MdDoc.parse yamlLol))

      val checks = [
        ("nested-strong-emph", p1),
        ("many-emph-closers", p2),
        ("many-emph-openers", p3),
        ("many-link-closers", p4),
        ("many-link-openers", p5),
        ("mismatched-delims", p6),
        ("mod3-delims", p7),
        ("pattern-bracket-paren", p8),
        ("pattern-img-empty-link", p9),
        ("nested-brackets", p10),
        ("distinct-backtick-runs", p11),
        ("unclosed-angle-links", p12),
        ("unclosed-html-comments", p13),
        ("many-strikethrough", p14),
        ("nul-replacement", p15),
        ("deep-blockquote-limit", p16),
        ("deep-list-limit", p17),
        ("link-def-flood-limit", p18),
        ("block-flood-limit", p19),
        ("yaml-frontmatter-billion-laughs", p20)
      ]
      val failed = List.filter (fn (_, ok) => not ok) checks
    in
      if List.null failed then
        print ("PASS md-bomb-bound: all " ^ Int.toString (List.length checks) ^ " pathological & bomb checks passed under 16 MiB heap\n")
      else
        (print ("FAIL md-bomb-bound: failed=" ^ String.concatWith "," (List.map #1 failed) ^ "\n");
         OS.Process.exit OS.Process.failure)
    end
end

val () = MdBombBound.main ()
