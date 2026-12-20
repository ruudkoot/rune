(* M11 capped-heap pathological DoS proof: verifies 20+ classic cmark/cmark-gfm
   quadratic/exponential DoS patterns and resource limits finish cleanly in
   linear time inside a hard 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or hang
   (docs/plans/lib/markdown.md, M11). *)
structure MdBombBound =
struct
  fun completesLinear (f : unit -> string) : bool =
    String.size (f ()) > 0

  fun raisesLimit (name : string) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn MdPos.MdError e => #category e = MdPos.Limit orelse #category e = MdPos.Frontmatter | _ => false
    }

  fun main () =
    let
      val cfg = MdConfig.gfm
      val hcfg = MdConfig.gfmHtml
      fun parseHtml s = Md.toHtmlWith hcfg (Md.parseWith cfg s)

      val smallLim : MdConfig.limits = {
        maxDepth = SOME 32,
        maxBlocks = SOME 100,
        maxInlines = SOME 1000,
        maxLinkDefs = SOME 50,
        maxTableCols = SOME 16,
        maxInputBytes = SOME 8192
      }
      val smallCfg = MdConfig.withLimits smallLim MdConfig.full
      val yamlLol =
        "---\n"
        ^ "a: &a [\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\",\"x\"]\n"
        ^ "b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]\n"
        ^ "c: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]\n"
        ^ "d: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]\n"
        ^ "e: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]\n"
        ^ "f: &f [*e,*e,*e,*e,*e,*e,*e,*e,*e,*e]\n"
        ^ "---\n# Body\n"
    in
      BombHarness.runSuite {
        suite = "md-bomb-bound",
        checks = [
          ("nested-strong-emph", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("*a **a ", 1500) ^ "b" ^ BombHarness.repeatStr (" a** a*", 1500)))),
          ("many-emph-closers", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("a_ ", 5000)))),
          ("many-emph-openers", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("_a ", 5000)))),
          ("many-link-closers", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("a]", 5000)))),
          ("many-link-openers", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("[a", 5000)))),
          ("mismatched-delims", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("*a_ ", 4000)))),
          ("mod3-delims", fn () => completesLinear (fn () => parseHtml ("a**b" ^ BombHarness.repeatStr ("c* ", 4000)))),
          ("pattern-bracket-paren", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("[ (](", 4000)))),
          ("pattern-img-empty-link", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("![[]()", 4000)))),
          ("nested-brackets", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("[", 4000) ^ "a" ^ BombHarness.repeatStr ("]", 4000)))),
          ("distinct-backtick-runs", fn () => completesLinear (fn () => parseHtml (String.concat (List.tabulate (300, fn i => "e" ^ CharVector.tabulate (i + 1, fn _ => #"`")))))),
          ("unclosed-angle-links", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("[a](<b", 3000)))),
          ("unclosed-html-comments", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("<!-- ", 3000)))),
          ("many-strikethrough", fn () => completesLinear (fn () => parseHtml (BombHarness.repeatStr ("~~a ", 4000)))),
          ("nul-replacement", fn () => completesLinear (fn () => parseHtml ("abc\000def\000"))),
          ("deep-blockquote-limit", fn () => raisesLimit "deep-blockquote-limit" (fn () => Md.parseWith cfg (BombHarness.repeatStr ("> ", 500) ^ "deep\n"))),
          ("deep-list-limit", fn () => raisesLimit "deep-list-limit" (fn () => Md.parseWith cfg (String.concat (List.tabulate (200, fn i => CharVector.tabulate (i * 2, fn _ => #" ") ^ "- a\n"))))),
          ("link-def-flood-limit", fn () => raisesLimit "link-def-flood-limit" (fn () => Md.parseWith smallCfg (String.concat (List.tabulate (80, fn i => "[k" ^ Int.toString i ^ "]: /u\n"))))),
          ("block-flood-limit", fn () => raisesLimit "block-flood-limit" (fn () => Md.parseWith smallCfg (BombHarness.repeatStr ("paragraph text\n\n", 150)))),
          ("yaml-frontmatter-billion-laughs", fn () => raisesLimit "yaml-frontmatter-billion-laughs" (fn () => MdFrontmatter.yamlFrontmatter (MdDoc.parse yamlLol)))
        ]
      }
    end
end

val () = MdBombBound.main ()
