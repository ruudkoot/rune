(* Exercise real public check commands in private source trees. Each tree
   changes exactly one input; symlink expansion never edits the source tree. *)
structure DocFaults =
struct
  open Sh
  fun need (name, ok) = if ok then () else say ("FAIL documentation fault: " ^ name ^ "\n")
  fun copyRoot dir =
    (rmTree dir; mkdirs dir; List.app (fn name => Posix.FileSys.symlink {old = fromRoot name, new = dir ^ "/" ^ name})
      (List.filter (fn name => name <> ".git") (entries root)))
  fun override dir relative text =
    let fun parent (dir, []) = dir
          | parent (dir, name :: rest) =
            let val path = dir ^ "/" ^ name
                val () = if (OS.FileSys.isLink path handle OS.SysErr _ => false) then
                  let val original = OS.FileSys.realPath path
                      val names = entries original
                      val () = OS.FileSys.remove path
                      val () = mkdirs path
                  in List.app (fn name => Posix.FileSys.symlink {old = original ^ "/" ^ name, new = path ^ "/" ^ name}) names end
                  else if not (isDir path) then mkdirs path
                  else ()
            in parent (path, rest) end
        val parts = String.fields (fn c => c = #"/") relative
        val path = parent (dir, List.take (parts, length parts - 1)) ^ "/" ^ List.last parts
        val () = if (OS.FileSys.isLink path handle OS.SysErr _ => false) orelse exists path then OS.FileSys.remove path else ()
    in write (path, text) end
  local
    val width = Word.wordSize
    fun w63 (h, m, l) = Word.orb (Word.orb (Word.<< (Word.fromInt h, 0w42), Word.<< (Word.fromInt m, 0w21)), Word.fromInt l)
    fun l63 (h, m, l) = Word64.orb (Word64.orb (Word64.<< (Word64.fromInt h, 0w42), Word64.<< (Word64.fromInt m, 0w21)), Word64.fromInt l)
    val p1 = w63 (0x78dde, 0xd8c2f, 0xbca87)
    val p2 = w63 (0x10acab, 0x11e93e, 0x14eb4f)
    val p3 = w63 (0x59599, 0x1d8cf1, 0x1779f9)
    val p4 = w63 (0x17af2, 0x13be15, 0x12ae63)
    val m63 = w63 (0x1fffff, 0x1fffff, 0x1fffff)
    val l1 = l63 (0x78dde, 0xd8c2f, 0xbca87)
    val l2 = l63 (0x10acab, 0x11e93e, 0x14eb4f)
    val l3 = l63 (0x59599, 0x1d8cf1, 0x1779f9)
    val l4 = l63 (0x17af2, 0x13be15, 0x12ae63)
    val lm = l63 (0x1fffff, 0x1fffff, 0x1fffff)
    fun hexOf nibble = CharVector.tabulate (16, fn i => String.sub ("0123456789abcdef", nibble (60 - 4 * i)))
    fun hexWord w = hexOf (fn s => Word.toInt (Word.andb (Word.>> (w, Word.fromInt s), 0wxF)))
    fun hexLong w = hexOf (fn s => Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt s), 0wxF)))
    fun steps63 s =
      let
        val len = String.size s
        fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
        fun step (a, b, x) =
          let val a = a + x * p2 and b = b + x * p4
          in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
        fun go (i, a, b) =
          if i + 7 > len then (i, a, b)
          else
            let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
                val (a, b) = step (a, b, x)
            in go (i + 7, a, b) end
        fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
        val (i, a, b) = go (0, p1, p3)
        val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
        val (a, b) = step (a, b, Word.fromInt len)
        fun ending h = let val h = Word.xorb (h, Word.>> (h, 0w33)) * p2 val h = Word.xorb (h, Word.>> (h, 0w29)) * p3 in Word.xorb (h, Word.>> (h, 0w32)) end
      in hexWord (ending a) ^ hexWord (ending b) end
    fun stepsWide s =
      let
        val len = String.size s
        fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
        fun step (a, b, x) =
          let val a = Word.andb (a + x * p2, m63) and b = Word.andb (b + x * p4, m63)
          in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
        fun go (i, a, b) =
          if i + 7 > len then (i, a, b)
          else
            let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
                val (a, b) = step (a, b, x)
            in go (i + 7, a, b) end
        fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
        val (i, a, b) = go (0, p1, p3)
        val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
        val (a, b) = step (a, b, Word.fromInt len)
        fun ending h =
          let val h = Word.andb (h, m63) val h = Word.andb (Word.xorb (h, Word.>> (h, 0w33)) * p2, m63)
              val h = Word.andb (Word.xorb (h, Word.>> (h, 0w29)) * p3, m63) in Word.xorb (h, Word.>> (h, 0w32)) end
      in hexWord (ending a) ^ hexWord (ending b) end
    fun stepsNarrow s =
      let
        val len = String.size s
        fun stepLong (a, b, x) =
          let val a = Word64.andb (Word64.+ (a, Word64.* (x, l2)), lm) and b = Word64.andb (Word64.+ (b, Word64.* (x, l4)), lm)
          in (Word64.* (Word64.orb (Word64.<< (a, 0w31), Word64.>> (a, 0w32)), l1), Word64.* (Word64.orb (Word64.<< (b, 0w27), Word64.>> (b, 0w36)), l3)) end
        fun go (i, a, b, p, k) =
          if i = len then (a, b, p, k)
          else
            let val p = Word64.orb (p, Word64.<< (Word64.fromInt (Char.ord (String.sub (s, i))), Word.fromInt (8 * k)))
            in if k = 6 then let val (a, b) = stepLong (a, b, p) in go (i + 1, a, b, 0w0, 0) end else go (i + 1, a, b, p, k + 1) end
        val (a, b, p, k) = go (0, l1, l3, 0w0, 0)
        val (a, b) = if k > 0 then stepLong (a, b, p) else (a, b)
        val (a, b) = stepLong (a, b, Word64.fromInt len)
        fun ending h =
          let val h = Word64.andb (h, lm) val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), l2), lm)
              val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), l3), lm) in Word64.xorb (h, Word64.>> (h, 0w32)) end
      in hexLong (ending a) ^ hexLong (ending b) end
  in
    fun hashBytes s = if width = 63 then steps63 s else if width > 63 then stepsWide s else stepsNarrow s
  end

  fun copyTree (src : string, dst : string) : unit =
    (mkdirs dst;
     List.app (fn name =>
       let val s = src ^ "/" ^ name and d = dst ^ "/" ^ name
       in if isDir s then copyTree (s, d) else write (d, read s) end)
       (entries src))

  fun runRunedoc (work : string, name : string, args : string list) : int * string * string =
    let
      val out = work ^ "/" ^ name ^ ".out"
      val err = work ^ "/" ^ name ^ ".err"
      val status = Children.exec {addressSpace = NONE, cpuTime = SOME 600,
                                  fileSize = SOME (64 * 1024 * 1024), core = SOME 0}
        (fn e => e)
        {cmd = fromRoot "bin/runedoc" :: args, dir = SOME root, stdin = "", stdout = out, stderr = err, timeout = 600}
    in
      (status, read out, read err)
    end

  fun figureFaults (base : string) : unit =
    let
      val fbase = base ^ "/figures-faults"
      val () = (rmTree fbase; mkdirs fbase)
      val site = fbase ^ "/site"
      val (stRender, _, errRender) = runRunedoc (fbase, "render-base",
        ["--lib", "lib", "--library", "./tests/doc/figures.lib", "--out", site, "--title", "figures",
         "--render", "--rune", fromRoot "bin/rune", "--runevm", fromRoot "bin/runevm"])
      val () = need ("render baseline figures.lib (" ^ errRender ^ ")", stRender = 0)
      val origManifest = read (site ^ "/artifacts.tsv")

      (* 1. Mutating a committed .svg or artifacts.tsv fails runedoc --check *)
      val mutSvgSite = fbase ^ "/mut-svg-site"
      val () = copyTree (site, mutSvgSite)
      val () = write (mutSvgSite ^ "/fig/str-FiguresDoc.svg", "<svg/>\n")
      val (stMutSvg, _, errMutSvg) = runRunedoc (fbase, "mut-svg",
        ["--lib", "lib", "--library", "./tests/doc/figures.lib", "--out", mutSvgSite, "--title", "figures", "--check"])
      val () = need ("mutated svg fails --check", stMutSvg <> 0 andalso errMutSvg <> "")

      val mutManSite = fbase ^ "/mut-man-site"
      val () = copyTree (site, mutManSite)
      val headerOnly = case String.fields (fn c => c = #"\n") origManifest of h :: _ => h ^ "\n" | [] => ""
      val () = write (mutManSite ^ "/artifacts.tsv", headerOnly)
      val (stMutMan, _, errMutMan) = runRunedoc (fbase, "mut-man",
        ["--lib", "lib", "--library", "./tests/doc/figures.lib", "--out", mutManSite, "--title", "figures", "--check"])
      val () = need ("mutated artifacts.tsv fails --check", stMutMan <> 0 andalso errMutMan <> "")

      val () = List.app (fn {name, dir} =>
        let
          val svgs = DocChecks.svgFilesIn (dir ^ "/fig")
          val depth = length (String.fields (fn c => c = #"/") name)
          val up = String.concat (List.tabulate (depth, fn _ => "../"))
          val depFlags = List.concat (List.map (fn dep => ["--library-docs", dep, up ^ dep]) (DocChecks.libraryRequires name))
          val manCopy = fbase ^ "/committed-man-" ^ String.translate (fn #"/" => "_" | c => str c) name
          val () = copyTree (dir, manCopy)
          val manLines = String.fields (fn c => c = #"\n") (read (dir ^ "/artifacts.tsv"))
          val () = write (manCopy ^ "/artifacts.tsv", (case manLines of h :: _ => h ^ "\n" | [] => ""))
          val (stCM, _, _) = runRunedoc (fbase, "committed-man-" ^ name,
            ["--lib", "lib", "--library", name, "--out", manCopy,
             "--basis-docs", up ^ "basis", "--conventions", up ^ "conventions.md"] @ depFlags @ ["--check"])
          val () = need ("committed artifacts.tsv mutation fails --check for " ^ name, stCM <> 0)
        in
          case svgs of
            [] => ()
          | firstSvg :: _ =>
              let
                val svgCopy = fbase ^ "/committed-svg-" ^ String.translate (fn #"/" => "_" | c => str c) name
                val () = copyTree (dir, svgCopy)
                val () = write (svgCopy ^ "/fig/" ^ firstSvg, "<svg/>\n")
                val (stCS, _, _) = runRunedoc (fbase, "committed-svg-" ^ name,
                  ["--lib", "lib", "--library", name, "--out", svgCopy,
                   "--basis-docs", up ^ "basis", "--conventions", up ^ "conventions.md"] @ depFlags @ ["--check"])
              in
                need ("committed svg mutation fails --check for " ^ name, stCS <> 0)
              end
        end) (DocChecks.findArtifactManifests ())

      (* 2. Unsafe SVG (<script>, onload=, <foreignObject>, https://) rejected by runedoc --artifacts-dir *)
      fun rewriteManifest (svgBytes : string) : string =
        let
          val ch = hashBytes svgBytes
          val nb = Int.toString (String.size svgBytes)
          val rows = String.fields (fn c => c = #"\n") origManifest
          fun rewrite l =
            case String.fields (fn c => c = #"\t") l of
              [id, kind, page, anchor, sh, path, _, _] =>
                if id = "str-FiguresDoc" then
                  String.concatWith "\t" [id, kind, page, anchor, sh, path, ch, nb]
                else l
            | _ => l
        in
          String.concatWith "\n" (List.map rewrite rows)
        end
      fun checkUnsafe (cname, expected, svgBody) =
        let
          val artDir = fbase ^ "/unsafe-art-" ^ cname
          val outDir = fbase ^ "/unsafe-out-" ^ cname
          val () = (copyTree (site ^ "/fig", artDir ^ "/fig"); mkdirs outDir)
          val () = write (artDir ^ "/fig/str-FiguresDoc.svg", svgBody)
          val () = write (artDir ^ "/artifacts.tsv", rewriteManifest svgBody)
          val (st, _, err) = runRunedoc (fbase, "unsafe-" ^ cname,
            ["--lib", "lib", "--library", "./tests/doc/figures.lib", "--out", outDir,
             "--title", "figures", "--artifacts-dir", artDir])
        in
          need ("unsafe SVG rejected (" ^ cname ^ ")", st <> 0 andalso String.isSubstring expected err)
        end
      val () = checkUnsafe ("script", "<script>",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"60\" height=\"40\" viewBox=\"0 0 60 40\"><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/><script>alert(1)</script></svg>")
      val () = checkUnsafe ("onload", "onload=",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"60\" height=\"40\" viewBox=\"0 0 60 40\" onload=\"alert(1)\"><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/></svg>")
      val () = checkUnsafe ("foreignObject", "<foreignObject>",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"60\" height=\"40\" viewBox=\"0 0 60 40\"><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/><foreignObject width=\"10\" height=\"10\"/></svg>")
      val () = checkUnsafe ("https", "forbidden URI",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"60\" height=\"40\" viewBox=\"0 0 60 40\"><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/><image width=\"10\" height=\"10\" href=\"https://example.com/a.png\"/></svg>")

      (* 3. Impure expression (FontBook.withSystemFonts / Time.now) rejected by runedoc --lint *)
      val impureFonts = fbase ^ "/impure_fonts.sml"
      val () = write (impureFonts,
        "signature IMPURE_FONTS = sig\n  (* Bad figure.\n\n     Figure: Host fonts. `FontBook.withSystemFonts ()` *)\n  val x : int\nend\n")
      val (stIF, _, errIF) = runRunedoc (fbase, "lint-fonts", ["--lint", impureFonts])
      val () = need ("impure FontBook.withSystemFonts rejected by --lint",
        stIF <> 0 andalso String.isSubstring "FontBook.withSystemFonts" errIF)

      val impureTime = fbase ^ "/impure_time.sml"
      val () = write (impureTime,
        "signature IMPURE_TIME = sig\n  (* Bad figure.\n\n     Figure: Wall clock. `Time.now ()` *)\n  val x : int\nend\n")
      val (stIT, _, errIT) = runRunedoc (fbase, "lint-time", ["--lint", impureTime])
      val () = need ("impure Time.now rejected by --lint",
        stIT <> 0 andalso String.isSubstring "Time.now" errIT)

      (* 4. Figure: in README.md rejected by runedoc *)
      val readmeLib = fbase ^ "/readme-fig-lib"
      val readmeOut = fbase ^ "/readme-fig-out"
      val () = (mkdirs readmeLib; mkdirs readmeOut)
      val () = write (readmeLib ^ "/library.build", "library (structure R) =\n  r.sml\nend\n")
      val () = write (readmeLib ^ "/r.sml", "(* Test structure. *)\nstructure R = struct val x = 1 end\n")
      val () = write (readmeLib ^ "/README.md",
        "# ReadmeFig\n\n<!-- Area: Testing -->\n\nShort summary.\n\nFigure: Not allowed in README. `Draw.Empty`\n")
      val (stRM, _, errRM) = runRunedoc (fbase, "readme-fig",
        ["--lib", "lib", "--library", readmeLib, "--out", readmeOut])
    in
      need ("Figure: in README.md rejected by runedoc (" ^ errRM ^ ")",
        stRM <> 0 andalso String.isSubstring "README.md" errRM andalso String.isSubstring "Figure:" errRM)
    end

  fun one () =
    let val base = run ^ "/doc-faults"
        val payload = fromRoot "bin/rune-doc-check.rbc"
        fun attempt (name, path, text, args) =
          let val dir = base ^ "/" ^ name
              val () = copyRoot dir
              val () = override dir path text
              val () = mkdirs (dir ^ "/work")
              val status = Children.exec {addressSpace = SOME (1024 * 1024 * 1024), cpuTime = SOME 600,
                                         fileSize = SOME (64 * 1024 * 1024), core = SOME 0}
                (setEnv ("RUNE_TEST_ROOT", dir) o setEnv ("RUNE_TEST_RUN", dir ^ "/work"))
                {cmd = fromRoot "bin/runevm" :: payload :: args, dir = SOME dir, stdin = "", stdout = dir ^ "/stdout",
                 stderr = dir ^ "/stderr", timeout = 600}
          in need (name, status = 1 andalso String.isSubstring "FAIL documentation" (read (dir ^ "/stdout"))) end
        val document = read (fromRoot "docs/language.md")
        val feature = valOf (List.find (String.isPrefix "| exp.case ") (lines document))
        val () = attempt ("missing-feature", "docs/language.md", String.concatWith "\n" (List.filter (fn line => line <> feature) (lines document)), ["docs-features"])
        val () = attempt ("duplicate-feature", "docs/language.md", document ^ "\n" ^ feature ^ "\n", ["docs-features"])
        val claims = read (fromRoot "docs/lib/basis/claims.tsv")
        val rows = lines claims
        val () = attempt ("duplicate-claim", "docs/lib/basis/claims.tsv", claims ^ List.nth (rows, 1) ^ "\n", ["docs-claims"])
        val () = attempt ("missing-claim", "docs/lib/basis/claims.tsv", hd rows ^ "\n", ["docs-claims"])
        val () = attempt ("missing-notes", "docs/lib/basis/notes.tsv", String.concatWith "\t" DocChecks.notesHeader ^ "\n", ["docs-notes"])
        val () = attempt ("stale-annotations", "tests/basis/annotations.txt", "stale\n", ["docs-annotations"])
        val () = attempt ("signature-token-drift", "lib/basis/sig_list.sml", "signature LIST = sig type planted = int end\n", ["docs-signatures"])
        val build = read (fromRoot "lib/basis/library.build")
        val () = attempt ("stale-signature-block", "lib/basis/library.build", String.concatWith "\n"
                    (List.filter (fn line => DocChecks.trim line <> "sig_list.sml") (String.fields (fn c => c = #"\n") build)), ["docs-signatures"])
        val () = attempt ("compat-isolation-requires", "lib/synthetic_compat_test/library.build",
                    "requires collections compat/pari end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-libraries", "lib/synthetic_compat_test/sub.build",
                    "libraries compat end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-cross-vendor-magma-pari", "lib/compat/magma/library.build",
                    "requires compat/pari end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-cross-vendor-pari-magma", "lib/compat/pari/plot/library.build",
                    "requires compat/magma/group end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-cross-vendor-sub-libraries", "lib/compat/magma/group/library.build",
                    "libraries compat/pari end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-vendor-bare-compat", "lib/compat/magma/library.build",
                    "requires compat end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-vendor-prefix-collision", "lib/compat/magma/library.build",
                    "requires compat/magma2 end\n", ["docs-compat-isolation"])
        val () = attempt ("compat-isolation-no-vendor-dir", "lib/compat/library.build",
                    "requires compat/pari end\n", ["docs-compat-isolation"])
        val () =
          let val dir = base ^ "/compat-isolation-ok"
              val () = copyRoot dir
              val () = override dir "lib/compat/pari/plot/library.build" "requires compat/pari end\n"
              val () = override dir "lib/compat/magma/group/library.build" "requires compat/magma end\n"
              val () = override dir "lib/compat/magma/library.build" "requires compat/magma/group end\n"
              val () = override dir "lib/synthetic_ok/library.build" "requires foo/compat end\n"
              val () = mkdirs (dir ^ "/work")
              val status = Children.exec {addressSpace = SOME (1024 * 1024 * 1024), cpuTime = SOME 600,
                                          fileSize = SOME (64 * 1024 * 1024), core = SOME 0}
                (setEnv ("RUNE_TEST_ROOT", dir) o setEnv ("RUNE_TEST_RUN", dir ^ "/work"))
                {cmd = fromRoot "bin/runevm" :: payload :: ["docs-compat-isolation"], dir = SOME dir, stdin = "",
                 stdout = dir ^ "/stdout", stderr = dir ^ "/stderr", timeout = 600}
          in need ("compat-isolation-allow-compat-and-suffix", status = 0) end
        val () = need ("mutation sample locations", Mutants.sampled 107 2 = [1, 55] andalso Mutants.sampled 0 20 = [])
        val () = need ("surviving mutant", Mutants.classify ["L@S"] "PASS L@S: good\n" = ("SURVIVED", []))
        val () = need ("killed mutant", Mutants.classify ["L@S"] "FAIL L@S: bad\n" = ("KILLED", ["L@S"]))
        fun fake (name, body, timeout, cap) =
          let val dir = base ^ "/child-" ^ name
              val () = mkdirs dir
              val file = dir ^ "/runedoc"
              val () = write (file, "#!/bin/sh\n" ^ body ^ "\n")
              val () = Posix.FileSys.chmod (file, Posix.FileSys.S.flags
                           [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
              val command = {program = fromRoot "bin/runevm", args = [fromRoot "bin/runevm", payload, "mutants-prepare"],
                env = setEnv ("RUNEDOC", file) (setEnv ("RUNE_TEST_RUN", dir) (Posix.ProcEnv.environ ())), dir = root,
                stdin = "/dev/null", stdout = dir ^ "/stdout", stderr = dir ^ "/stderr", timeout = Time.fromSeconds timeout,
                cap = cap, cost = 0.0, cpus = 1, memory = 1000, pools = [], exclusive = false, failedLast = false, deps = []} : Supervisor.command
              val result = ref NONE : Supervisor.result option ref
              val () = Supervisor.run {commands = Vector.fromList [command], cpus = 1, memory = 1000,
                           finished = fn (_, r) => (result := SOME r; Supervisor.Passed), tick = fn _ => ()}
          in valOf (!result) end
        val bad = fake ("pass-before-failure", "printf 'PASS fake\\n'; exit 7", 10, 1000000)
        val () = need ("mutation producer PASS before failure", #outcome bad = Supervisor.Exited 1)
        val crash = fake ("crash", "kill -SEGV $$", 10, 1000000)
        val () = need ("mutation producer crash", #outcome crash = Supervisor.Exited 1)
        val loop = fake ("loop", "exec sleep 30", 1, 1000000)
        val () = need ("mutation producer loop", #outcome loop = Supervisor.TimedOut)
        val flood = fake ("flood", "exec yes FLOOD", 10, 10000)
        val () = need ("mutation producer flood", case #outcome flood of Supervisor.Exited 1 => true
                          | Supervisor.Capped => true | Supervisor.Signalled _ => true | _ => false)
        val leak = fake ("leak", "sleep 30 &\nexit 7", 10, 1000000)
        val () = need ("mutation producer descendant", #leaked leak)
        val () = figureFaults base
    in () end
end
