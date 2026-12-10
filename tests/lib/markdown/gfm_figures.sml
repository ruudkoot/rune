(* libraries: test/unit *)
(* GFM 0.29 structural verification for runedoc Figure: emission using
   lib/markdown (Markdown.parse), including ../fig/<id>.svg Image nodes,
   balanced <details><summary>Code</summary> HTML blocks, fenced SML code
   blocks containing triple backticks, and escaped alt text. *)
structure GfmFiguresTest =
struct
  val check = Expect.that

  fun readFile path =
    let val ins = TextIO.openIn path
    in TextIO.inputAll ins before TextIO.closeIn ins end

  fun writeFile (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun removeTree path =
    let
      val isDir = OS.FileSys.isDir path handle OS.SysErr _ => false
      val isLink = OS.FileSys.isLink path handle OS.SysErr _ => false
    in
      if isDir andalso not isLink then
        let
          val d = OS.FileSys.openDir path
          fun entries acc =
            case OS.FileSys.readDir d of
              SOME n => entries (n :: acc)
            | NONE => (OS.FileSys.closeDir d; acc)
          val names = entries [] handle ex => (OS.FileSys.closeDir d; raise ex)
        in
          List.app (fn n => removeTree (OS.Path.concat (path, n))) names;
          (OS.FileSys.rmDir path handle OS.SysErr _ => ())
        end
      else
        (OS.FileSys.remove path handle OS.SysErr _ => ())
    end
    handle OS.SysErr _ => ()

  fun makeTempDir () =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => if d <> "" then d else "/tmp"
        | NONE => "/tmp"
      val pid = Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
      fun try i =
        let val p = OS.Path.concat (base, "rune-gfm-fig-test-" ^ pid ^ "-" ^ Int.toString i)
        in (OS.FileSys.mkDir p; p)
           handle OS.SysErr _ => if i < 100 then try (i + 1) else raise Fail ("cannot create temp dir under " ^ base)
        end
    in
      try 0
    end

  fun runCmd (program, args, logPath) =
    let
      val mode = Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr]
      val outFd = Posix.FileSys.creat (logPath, mode)
      val fdNum = SysWord.toInt (Posix.FileSys.fdToWord outFd)
      val pid =
        Subprocess.spawn
          {program = program,
           args = program :: args,
           env = NONE,
           search = false,
           dir = NONE,
           stdin = NONE,
           stdout = SOME fdNum,
           stderr = SOME fdNum,
           group = false,
           limits = Subprocess.unlimited}
        handle ex => (Posix.IO.close outFd handle OS.SysErr _ => (); raise ex)
      val () = (Posix.IO.close outFd handle OS.SysErr _ => ())
      val {status, ...} = Subprocess.wait (SOME pid)
    in
      status = Posix.Process.W_EXITED
    end

  fun inlinePlain (is : Markdown.inline list) : string =
    String.concat
      (List.map (fn Markdown.Text t => t
                  | Markdown.Code c => c
                  | Markdown.Emphasis xs => inlinePlain xs
                  | Markdown.Strong xs => inlinePlain xs
                  | Markdown.Link {text, ...} => inlinePlain text
                  | Markdown.Image {alt, ...} => inlinePlain alt
                  | Markdown.Html h => h
                  | Markdown.SoftBreak => " "
                  | Markdown.HardBreak => " ")
                is)

  fun trim s =
    Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s)))

  (* Find an exact GFM sequence:
       Paragraph [Image {source, ...}]
       HtmlBlock "<details><summary>Code</summary>"
       CodeBlock {info = "sml", text}
       HtmlBlock "</details>" *)
  fun findFigureBlock (blocks : Markdown.block list, targetSrc : string) =
    case blocks of
      Markdown.Paragraph [Markdown.Image {source, title = NONE, alt}]
      :: Markdown.HtmlBlock openHtml
      :: Markdown.CodeBlock {info, text}
      :: Markdown.HtmlBlock closeHtml
      :: rest =>
        if source = targetSrc then
          SOME {alt = alt, openHtml = trim openHtml, info = info, code = text, closeHtml = trim closeHtml}
        else
          findFigureBlock (rest, targetSrc)
    | _ :: rest => findFigureBlock (rest, targetSrc)
    | [] => NONE

  fun isPlainTextOnly (is : Markdown.inline list) : bool =
    List.all (fn Markdown.Text _ => true | _ => false) is

  fun runSuite () =
    let
      val work = makeTempDir ()
      val runedoc = "bin/runedoc"
    in
      (let
         val site1 = work ^ "/site1"
         val ok1 = runCmd (runedoc, ["--lib", "lib", "--library", "./tests/doc/figures.lib",
                                     "--out", site1, "--title", "figures", "--render"], work ^ "/log1")
         val () =
           if not ok1 then check ("runedoc --render on tests/doc/figures.lib failed: " ^ readFile (work ^ "/log1"), false)
           else
             let
               val sigMd = readFile (site1 ^ "/sig/FIGURES_DOC.md")
               val strMd = readFile (site1 ^ "/str/FiguresDoc.md")
               val sigBlocks = Markdown.parse sigMd
               val strBlocks = Markdown.parse strMd
             in
               (case findFigureBlock (sigBlocks, "../fig/FIGURES_DOC-overview-overview.svg") of
                  NONE => check ("FIGURES_DOC.md has overview Image + details + CodeBlock", false)
                | SOME r =>
                    (check ("overview details opener", #openHtml r = "<details><summary>Code</summary>");
                     check ("overview details closer", #closeHtml r = "</details>");
                     check ("overview code info = sml", #info r = "sml");
                     check ("overview code contains FontBook.default", String.isSubstring "FontBook.default ()" (#code r));
                     check ("overview alt text", String.isSubstring "Minimal empty canvas" (inlinePlain (#alt r)))));
               (case findFigureBlock (sigBlocks, "../fig/FIGURES_DOC-val-makebox.svg") of
                  NONE => check ("FIGURES_DOC.md has val-makebox Image + details + CodeBlock", false)
                | SOME r =>
                    (check ("val-makebox details opener", #openHtml r = "<details><summary>Code</summary>");
                     check ("val-makebox details closer", #closeHtml r = "</details>");
                     check ("val-makebox code info = sml", #info r = "sml");
                     check ("val-makebox code contains Random.fromSeed", String.isSubstring "Random.fromSeed 0w42" (#code r))));
               (case findFigureBlock (strBlocks, "../fig/str-FiguresDoc.svg") of
                  NONE => check ("FiguresDoc.md has str-FiguresDoc Image + details + CodeBlock", false)
                | SOME r =>
                    (check ("str-FiguresDoc details opener", #openHtml r = "<details><summary>Code</summary>");
                     check ("str-FiguresDoc details closer", #closeHtml r = "</details>");
                     check ("str-FiguresDoc code info = sml", #info r = "sml");
                     check ("str-FiguresDoc code contains makeBox", String.isSubstring "makeBox (12.0, 12.0)" (#code r))))
             end

         (* Triple-backtick code block and special-character alt text *)
         val lib2 = work ^ "/triple_lib"
         val site2 = work ^ "/site2"
         val () = OS.FileSys.mkDir lib2
         val () = writeFile (lib2 ^ "/README.md", "# Triple\n\n<!-- Area: Testing -->\n\nTriple backtick figure test.\n")
         val () = writeFile (lib2 ^ "/library.build", "exports (signature TRIPLE, structure Triple)\nannotate \"demand\" in\n  triple.sml\nend\n")
         val () = writeFile (lib2 ^ "/triple.sml",
           "(* Library with triple backticks in figure code and special chars in alt.\n\
           \\n\
           \   Figure: Plot with [brackets] *stars* _under_ & <angle> $math$ ~tilde~ #hash |pipe|.\n\
           \\n\
           \       let\n\
           \         val _ = FontBook.default ()\n\
           \         val fence = \"```\"\n\
           \       in\n\
           \         {widthPt = 40.0, heightPt = 30.0, background = SOME Color.white, root = Draw.Empty}\n\
           \       end *)\n\
           \signature TRIPLE =\n\
           \sig\n\
           \  (* `id x` returns `x`. *)\n\
           \  val id : int -> int\n\
           \end\n\
           \\n\
           \(* Implementation of `TRIPLE`.\n\
           \\n\
           \   Implements: TRIPLE *)\n\
           \structure Triple : TRIPLE =\n\
           \struct\n\
           \  fun id x = x\n\
           \end\n")
         val ok2 = runCmd (runedoc, ["--lib", "lib", "--library", lib2, "--out", site2, "--title", "Triple", "--render"], work ^ "/log2")
         val () =
           if not ok2 then check ("runedoc --render on triple_lib failed: " ^ readFile (work ^ "/log2"), false)
           else
             let
               val tripleMd = readFile (site2 ^ "/sig/TRIPLE.md")
               val () = check ("4-backtick fence used for triple-backtick code", String.isSubstring "````sml\n" tripleMd)
               val tripleBlocks = Markdown.parse tripleMd
             in
               case findFigureBlock (tripleBlocks, "../fig/TRIPLE-overview.svg") of
                 NONE => check ("TRIPLE.md has overview Image + details + CodeBlock", false)
               | SOME r =>
                   (check ("triple details opener", #openHtml r = "<details><summary>Code</summary>");
                    check ("triple details closer", #closeHtml r = "</details>");
                    check ("triple code info = sml", #info r = "sml");
                    check ("triple code preserves literal ```", String.isSubstring "val fence = \"```\"" (#code r));
                    check ("escaped alt stays plain text in Markdown.Image", isPlainTextOnly (#alt r));
                    check ("escaped alt preserves special characters",
                           String.isSubstring "[brackets] *stars* _under_ & <angle> $math$ ~tilde~ #hash |pipe|" (inlinePlain (#alt r))))
             end
       in
         ()
       end
       before removeTree work)
      handle ex => (removeTree work; raise ex)
    end

  val tests =
    Test.describe "markdown/gfm_figures"
      [Test.it "gfm-figure-roundtrip" runSuite]
end

structure GfmFiguresMain = Main (struct val name = "markdown/gfm_figures" val tests = GfmFiguresTest.tests end)
val () = GfmFiguresMain.main ()
