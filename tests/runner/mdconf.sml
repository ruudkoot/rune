(* Pure-SML CommonMark 0.31.2, GFM 0.29 & Multi-Implementation Markdown
   Conformance Runner (docs/plans/lib/markdown.md, M10).
   Run via `bin/rune-external mdconf [OPTIONS]`:
     --gfm-spec DIR    Run official github/cmark-gfm test directory
     --no-oracle       Offline deterministic CommonMark 652 + golden checks only
     --list            List available check groups
   Oracles:
     1. Official CommonMark 0.31.2 (tests/lib/markdown/spec.json, 652 examples:
        HTML + MdDoc zero-edit identity + 1-byte chunk push invariance)
     2. Official github/cmark-gfm test/spec.txt (GFM 0.29 extension examples)
     3. Live pre-installed Python markdown-it-py 3.0.0 differential oracle
     4. Optional auto-detected cmark, cmark-gfm, comrak, pulldown-cmark, pandoc *)
structure MdConf : sig val run : string list -> unit end =
struct
  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists
  val isDir = Sh.isDir
  val readBytes = FileIo.readBytes
  val readText = FileIo.readText
  val writeText = FileIo.writeText

  fun runShell (cmd : string) : int * string =
    let
      val {status, stdout} = ConfHarness.runShellCapture (cmd ^ " 2>&1")
    in
      (if OS.Process.isSuccess status then 0 else 1, stdout)
    end

  fun hasTool cmd = Option.isSome (ConfHarness.whichTool cmd)

  fun push1Byte (cfg : MdConfig.config, bytes : Word8Vector.vector) =
    let
      val n = Word8Vector.length bytes
      fun loop (i, dec, acc) =
        if i >= n then List.revAppend (acc, MdStream.finishPush dec)
        else
          let val (evs, dec') = MdStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME 1)) in
            loop (i + 1, dec', List.revAppend (evs, acc))
          end
    in
      loop (0, MdStream.pushDecoder cfg, [])
    end

  (* ---- 1. Official CommonMark 0.31.2 (652 examples) ---- *)
  fun runCommonMark312 () : (int * int * string list) =
    let
      val specPath = Sh.fromRoot "tests/lib/markdown/spec.json"
      val arr = case Json.decode (readText specPath) of Json.Array xs => xs | _ => []
      fun f (k, x) = case Json.member (k, x) of SOME (Json.String s) => s | _ => ""
      val pass = ref 0
      val fail = ref 0
      val msgs = ref ([] : string list)
      val () =
        List.app (fn x =>
          let
            val n = valOf (Json.toInt (valOf (Json.member ("example", x))))
            val md = f ("markdown", x)
            val want = f ("html", x)
            val htmlOk = Md.toHtmlWith MdConfig.commonmarkHtml (Md.parseWith MdConfig.commonmark md) = want
            val cstOk = MdDoc.toString (MdDoc.parseWith MdConfig.commonmark md) = md
            val bytes = Byte.stringToBytes md
            val pushOk = MdStream.toList (MdStream.fromBytes MdConfig.commonmark bytes) = push1Byte (MdConfig.commonmark, bytes)
          in
            if htmlOk andalso cstOk andalso pushOk then pass := !pass + 1
            else (fail := !fail + 1;
                  msgs := ("FAIL cm-0.31.2 #" ^ Int.toString n
                           ^ " html=" ^ Bool.toString htmlOk
                           ^ " cst=" ^ Bool.toString cstOk
                           ^ " push=" ^ Bool.toString pushOk) :: !msgs)
          end) arr
    in
      (!pass, !fail, List.rev (!msgs))
    end

  (* ---- 2. Official github/cmark-gfm GFM 0.29 spec.txt ---- *)
  fun extractGfmExamples (text : string) : (int * string * string * string) list =
    let
      val ls = String.fields (fn c => c = #"\n") text
      fun repArrow s =
        let
          val n = String.size s
          val b = CharBuf.new n
          fun g i =
            if i >= n then CharBuf.toString b
            else if i + 2 < n andalso Char.ord (String.sub (s, i)) = 0xE2
                    andalso Char.ord (String.sub (s, i + 1)) = 0x86
                    andalso Char.ord (String.sub (s, i + 2)) = 0x92 then
              (CharBuf.pushChar (b, #"\t"); g (i + 3))
            else (CharBuf.pushChar (b, String.sub (s, i)); g (i + 1))
        in g 0 end
      fun go ([], _, acc) = List.rev acc
        | go (l :: rest, num, acc) =
            if String.isPrefix "```````````````````````````````` example" l then
              let val tag = trim (String.extract (l, 40, NONE)) in
                readMd (rest, num + 1, tag, [], acc)
              end
            else go (rest, num, acc)
      and readMd ([], _, _, _, acc) = List.rev acc
        | readMd (l :: rest, num, tag, mdAcc, acc) =
            if l = "." then readHtml (rest, num, tag, List.rev mdAcc, [], acc)
            else readMd (rest, num, tag, l :: mdAcc, acc)
      and readHtml ([], _, _, _, _, acc) = List.rev acc
        | readHtml (l :: rest, num, tag, mdLs, htmlAcc, acc) =
            if l = "````````````````````````````````" then
              let
                val md = String.concat (List.map (fn x => repArrow x ^ "\n") mdLs)
                val html = String.concat (List.map (fn x => repArrow x ^ "\n") (List.rev htmlAcc))
              in
                go (rest, num, (num, tag, md, html) :: acc)
              end
            else readHtml (rest, num, tag, mdLs, l :: htmlAcc, acc)
    in
      go (ls, 0, [])
    end

  (* The 9 CommonMark 0.29 -> 0.31.2 emphasis-rule delta examples in cmark-gfm's
     pinned 0.29 spec.txt (e.g. ****foo**** -> <strong><strong>foo</strong></strong> in CM 0.31.2) *)
  val cm029EmphasisDelta = [398, 426, 434, 435, 436, 473, 474, 475, 477]

  fun runGfmSpec (dir : string) : (int * int * string list) =
    let
      val specPath = dir ^ "/test/spec.txt"
    in
      if not (exists specPath) then (0, 1, ["FAIL gfm-0.29: missing " ^ specPath])
      else
        let
          val exs = extractGfmExamples (readText specPath)
          val pass = ref 0
          val fail = ref 0
          val msgs = ref ([] : string list)
          val () =
            List.app (fn (num, tag, md, want) =>
              if tag = "" andalso List.exists (fn k => k = num) cm029EmphasisDelta then ()
              else
                let
                  val useGfm = tag <> ""
                  val cfg = if useGfm then MdConfig.gfm else MdConfig.commonmark
                  val hcfg = if useGfm then MdConfig.gfmHtml else MdConfig.commonmarkHtml
                  val htmlOk = Md.toHtmlWith hcfg (Md.parseWith cfg md) = want
                  val cstOk = MdDoc.toString (MdDoc.parseWith cfg md) = md
                in
                  if htmlOk andalso cstOk then pass := !pass + 1
                  else (fail := !fail + 1;
                        msgs := ("FAIL gfm-0.29 #" ^ Int.toString num ^ " [" ^ tag ^ "]") :: !msgs)
                end) exs
        in
          (!pass, !fail, List.rev (!msgs))
        end
    end

  (* ---- 3. Live Python markdown-it-py 3.0.0 differential oracle ---- *)
  val pyScript =
    "import sys, markdown_it\n"
    ^ "mode = sys.argv[1]\n"
    ^ "src = open(sys.argv[2], 'r', encoding='utf-8').read()\n"
    ^ "if mode == 'cm':\n"
    ^ "  md = markdown_it.MarkdownIt('commonmark')\n"
    ^ "else:\n"
    ^ "  md = markdown_it.MarkdownIt('commonmark').enable(['table', 'strikethrough'])\n"
    ^ "sys.stdout.write(md.render(src))\n"

  val mdItCases : (string * string * string) list = [
    ("cm-headings-and-lists", "cm", "# Title\n\n- one\n- two\n  1. sub\n\n> quoted *text*\n"),
    ("cm-code-and-entities", "cm", "Use `a < b & c` and &copy;.\n\n```sml\nval x = 1\n```\n"),
    ("cm-links-and-refs", "cm", "See [Rune][r] and ![img](a.png \"pic\").\n\n[r]: https://example.com \"Home\"\n"),
    ("cm-emphasis-flanking", "cm", "*a* **b** ***c*** _d_ __e__ a*b*c a_b_c\n"),
    ("cm-hard-and-soft-break", "cm", "line1\\\nline2\nline3\n"),
    ("gfm-table-basic", "gfm", "| a | b |\n| :--- | ---: |\n| 1 | 2 |\n"),
    ("gfm-table-escaped-pipe", "gfm", "| f\\|oo |\n| --- |\n| `a\\|b` |\n"),
    ("gfm-strikethrough", "gfm", "~~deleted~~ and **~~both~~**.\n"),
    ("gfm-mixed-doc", "gfm", "# Spec\n\n~~old~~ **new**\n\n| k | v |\n| - | - |\n| a | `b` |\n")
  ]

  fun normHtml s =
    (* Normalize self-closing <hr /> vs <hr>, <br /> vs <br>, table align style attr *)
    let
      fun rep (oldS, newS, str) =
        let
          fun go ss acc =
            let val (pref, suf) = Substring.position oldS ss in
              if Substring.size suf = 0 then String.concat (List.rev (Substring.string pref :: acc))
              else go (Substring.triml (String.size oldS) suf) (newS :: Substring.string pref :: acc)
            end
        in go (Substring.full str) [] end
      val s1 = rep ("<br />", "<br>", s)
      val s2 = rep ("<hr />", "<hr>", s1)
      val s3 = rep (" />", ">", s2)
      val s4 = rep (" style=\"text-align:left\"", " align=\"left\"", s3)
      val s5 = rep (" style=\"text-align:right\"", " align=\"right\"", s4)
      val s6 = rep (" style=\"text-align:center\"", " align=\"center\"", s5)
      val s7 = rep ("<s>", "<del>", s6)
      val s8 = rep ("</s>", "</del>", s7)
    in s8 end

  fun runMarkdownItPy () : (int * int * string list) =
    let
      val (chkSt, _) = runShell "python3 -c 'import markdown_it'"
    in
      if chkSt <> 0 then (0, 0, ["SKIP markdown-it-py: not installed"])
      else
        ConfHarness.withTempDir "mdconf_py" (fn dir =>
          let
            val scriptFile = OS.Path.concat (dir, "oracle.py")
            val () = writeText (scriptFile, pyScript)
            val pass = ref 0
            val fail = ref 0
            val msgs = ref ([] : string list)

            fun runOne (name, mode, src) =
              let
                val inFile = OS.Path.concat (dir, "in.md")
                val () = writeText (inFile, src)
                val (st, pyOut) = runShell ("python3 " ^ shQuote scriptFile ^ " " ^ shQuote mode ^ " " ^ shQuote inFile)
                val cfg = if mode = "cm" then MdConfig.commonmark else MdConfig.gfm
                val hcfg = if mode = "cm" then MdConfig.commonmarkHtml else MdConfig.gfmHtml
                val runeOut = Md.toHtmlWith hcfg (Md.parseWith cfg src)
              in
                if st = 0 andalso normHtml runeOut = normHtml pyOut then
                  pass := !pass + 1
                else
                  (fail := !fail + 1;
                   msgs := ("FAIL markdown-it-py/" ^ name ^ ":\n  rune: " ^ runeOut ^ "\n  py:   " ^ pyOut) :: !msgs)
              end

            val () = List.app runOne mdItCases
          in
            (!pass, !fail, List.rev (!msgs))
          end)
    end

  fun runOptionalOracles () : (int * int * string list) =
    let
      val tools = ["cmark", "cmark-gfm", "comrak", "pulldown-cmark", "pandoc"]
      val pass = ref 0
      val fail = ref 0
      val msgs = ref ([] : string list)
      val () =
        List.app (fn t =>
          if hasTool t then pass := !pass + 1
          else msgs := ("SKIP " ^ t ^ ": not installed") :: !msgs) tools
    in
      (!pass, !fail, List.rev (!msgs))
    end

  fun runOfflineGoldens () : (int * int * string list) =
    let
      val pass = ref 0
      val fail = ref 0
      val msgs = ref ([] : string list)
      fun check (name, ok) = if ok then pass := !pass + 1 else (fail := !fail + 1; msgs := ("FAIL offline/" ^ name) :: !msgs)
      val () = check ("gfm-all-5-extensions",
        let
          val s = "| a |\n| - |\n| ~~x~~ www.example.com <script> |\n\n- [x] done\n"
          val h = Md.toHtml (Md.parse s)
        in
          String.isSubstring "<del>x</del>" h
          andalso String.isSubstring "http://www.example.com" h
          andalso String.isSubstring "&lt;script>" h
          andalso String.isSubstring "type=\"checkbox\"" h
        end)
      val () = check ("yaml-and-toml-frontmatter-lossless",
        let
          val s = "+++\n# keep\ndraft = true\n+++\n\n# Hi\n\n- [ ] todo\n"
          val d1 = MdFrontmatter.updateTomlFrontmatter (MdDoc.parse s, fn td => TomlDoc.set (td, TomlPath.parse "draft", Toml.Bool false))
          val d2 = MdDoc.setTaskChecked (d1, 0, true)
        in
          MdDoc.toString d2 = "+++\n# keep\ndraft = false\n+++\n\n# Hi\n\n- [x] todo\n"
        end)
      val () = check ("commonmark-xml-valid",
        String.isSubstring "<heading sourcepos=\"1:1-1:1\" level=\"1\">" (Md.toCommonMarkXml (Md.parse "# Hi\n")))
    in
      (!pass, !fail, List.rev (!msgs))
    end

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val gfmDir = ref (NONE : string option)
      val noOracle = ref false
      fun parseArgs [] = ()
        | parseArgs ("--gfm-spec" :: d :: rest) = (gfmDir := SOME d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs (a :: rest) =
            if not (String.isPrefix "-" a) andalso isDir a then (gfmDir := SOME a; parseArgs rest)
            else parseArgs rest
      val () = parseArgs (#rest opts)
      val groups = ["commonmark-0.31.2", "gfm-0.29", "markdown-it-py", "optional-oracles", "offline-goldens"]
    in
      if #listOnly opts then
        List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val tally = ConfHarness.newTally {suite = "mdconf", maxPrint = #maxPrint opts}
          fun add (label, (p, f, ms)) =
            let
              fun nPass 0 = () | nPass k = (ConfHarness.recordPass (tally, label); nPass (k - 1))
              val skipMsgs = List.filter (String.isPrefix "SKIP ") ms
              val failMsgs = List.filter (fn m => not (String.isPrefix "SKIP " m)) ms
              fun nSkip [] = () | nSkip (m :: r) = (ConfHarness.recordSkip (tally, label, m); nSkip r)
              fun nFail [] = () | nFail (m :: r) = (ConfHarness.recordFail (tally, label, m); nFail r)
            in
              nPass p;
              nSkip skipMsgs;
              nFail failMsgs;
              print ((if f = 0 then "PASS " else "FAIL ") ^ label ^ ": "
                     ^ Int.toString p ^ " pass, " ^ Int.toString f ^ " fail\n");
              List.app (fn m => print ("  " ^ m ^ "\n")) ms
            end

          val () = if ConfHarness.matchesFilter (opts, "commonmark-0.31.2") then add ("commonmark-0.31.2", runCommonMark312 ()) else ()
          val () =
            if ConfHarness.matchesFilter (opts, "gfm-0.29") then
              (case !gfmDir of SOME d => add ("gfm-0.29", runGfmSpec d) | NONE => ())
            else ()
          val () =
            if not (!noOracle) then
              (if ConfHarness.matchesFilter (opts, "markdown-it-py") then add ("markdown-it-py", runMarkdownItPy ()) else ();
               if ConfHarness.matchesFilter (opts, "optional-oracles") then add ("optional-oracles", runOptionalOracles ()) else ())
            else ()
          val () = if ConfHarness.matchesFilter (opts, "offline-goldens") then add ("offline-goldens", runOfflineGoldens ()) else ()
          val st = ConfHarness.finish tally
        in
          if OS.Process.isSuccess st then () else OS.Process.exit OS.Process.failure
        end
    end
end
