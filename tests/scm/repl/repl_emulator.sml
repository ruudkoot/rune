(* Headless Emulator, LineEditFn, ReplScan, ReplHighlight, ReplComplete,
   ReplPrint, ReplSession, ReplCommands, ReplDebug, and ReplLoop test suite
   for the rscheme interactive REPL & debugger
   (docs/plans/language/scheme.md, D13, D14, M26-M28).

   Compiled against the rscheme REPL front-end and debugger modules
   (`ReplFront` through `ReplLoop`) and run headless without requiring a TTY
   or PTY. *)
functor ReplMockDevice (val answers : string list) =
struct
  structure Device =
  struct
    val screen : Emulator.screen ref =
      ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
    val reads : string list ref = ref answers
    val written : string ref = ref ""
    val inRaw : bool ref = ref false
    val enters : int ref = ref 0
    val leaves : int ref = ref 0
    val undone : string ref = ref ""

    fun available () = true
    fun size () = {columns = 80, rows = 24}
    fun resizes () = 0
    fun enter {undo} = (enters := !enters + 1; inRaw := true; undone := undo)
    fun quiet () = (inRaw := false; undone := "")
    fun leave () =
      (leaves := !leaves + 1;
       if !undone <> "" then
         (written := !written ^ !undone;
          screen := Emulator.write (!screen, !undone);
          undone := "")
       else ();
       inRaw := false)
    fun read _ =
      case !reads of
        [] => NONE
      | r :: rest => (reads := rest; SOME r)
    fun write s =
      (written := !written ^ s;
       screen := Emulator.write (!screen, s))
    fun clearScreen () = write "\027[2J\027[H"
    fun policy () = Grapheme.ByCluster
  end

  structure L = LineEditFn (structure Device = Device)
end

structure ScmReplEmulatorTest =
struct
  val check = Expect.that

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end handle IO.Io _ => ""

  fun writeFile (p : string, content : string) : unit =
    let val outs = TextIO.openOut p in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  fun mkTempDir (tag : string) : string =
    let
      val base = OS.FileSys.tmpName () ^ "." ^ tag
      val () = (OS.FileSys.remove base) handle OS.SysErr _ => ()
      val () = OS.FileSys.mkDir base
    in
      base
    end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ shellQuote dir))

  fun hasSub (hay : string, needle : string) : bool =
    String.isSubstring needle hay

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun makeSession (extraArgs : string list) : ReplSession.session =
    let
      val baseArgs = [
        "--no-store", "--no-init", "--no-history",
        "--share", "share/rscheme", "--color=never"
      ]
      val args = baseArgs @ extraArgs
      val opts = ScmOptions.parse args
    in
      ReplSession.create (opts, "rscheme")
    end

  val sharedSessRef : ReplSession.session option ref = ref NONE

  fun getSharedSession () : ReplSession.session =
    case !sharedSessRef of
      SOME s => s
    | NONE =>
        let
          val sess = makeSession []
          val _ = ReplSession.evalText (sess, "<init-test>",
            "(define my-unique-repl-binding 42)\n\
            \(define my-pair-alpha 1)\n\
            \(define my-pair-beta 2)\n\
            \(define (my-dbg-helper z) (+ z 1))\n")
          val _ = ReplSession.recordResult (sess, ScmInterp.VInt 99)
          val () = sharedSessRef := SOME sess
        in
          sess
        end

  fun withCapturedIO (stdinText : string, f : unit -> 'a) : 'a * string * string =
    let
      val dir = mkTempDir "scm_repl_io"
      val outPath = OS.Path.joinDirFile {dir = dir, file = "out.txt"}
      val errPath = OS.Path.joinDirFile {dir = dir, file = "err.txt"}
      val savedIn = TextIO.getInstream TextIO.stdIn
      val savedOut = TextIO.getOutstream TextIO.stdOut
      val savedErr = TextIO.getOutstream TextIO.stdErr
      val inStr = TextIO.openString stdinText
      val outStr = TextIO.openOut outPath
      val errStr = TextIO.openOut errPath
      val () = TextIO.setInstream (TextIO.stdIn, TextIO.getInstream inStr)
      val () = TextIO.setOutstream (TextIO.stdOut, TextIO.getOutstream outStr)
      val () = TextIO.setOutstream (TextIO.stdErr, TextIO.getOutstream errStr)
      fun cleanup () =
        (TextIO.flushOut TextIO.stdOut handle _ => ();
         TextIO.flushOut TextIO.stdErr handle _ => ();
         TextIO.setInstream (TextIO.stdIn, savedIn);
         TextIO.setOutstream (TextIO.stdOut, savedOut);
         TextIO.setOutstream (TextIO.stdErr, savedErr);
         TextIO.closeIn inStr handle _ => ();
         TextIO.closeOut outStr handle _ => ();
         TextIO.closeOut errStr handle _ => ())
      val res = f () handle e => (cleanup (); rmTree dir; raise e)
      val () = cleanup ()
      val outTxt = readFile outPath
      val errTxt = readFile errPath
      val () = rmTree dir
    in
      (res, outTxt, errTxt)
    end

  (* ---- 1. ReplScan completeness & ,command detection ---- *)

  fun testReplScan () =
    let
      val r7Cfg = ScmDialect.defaultConfig
      val r6Cfg : ScmDialect.config = {
        std = ScmDialect.R6rs,
        phasing = ScmDialect.Explicit,
        exts = ScmDialect.emptyExts
      }
      fun r7Ok s = ReplScan.isComplete (r7Cfg, s)
      fun r6Ok s = ReplScan.isComplete (r6Cfg, s)
    in
      (* ,command detection *)
      check (",help is command", ReplScan.isCommand ",help");
      check ("leading whitespace ,language r6rs is command", ReplScan.isCommand "  \t ,language r6rs");
      check (",q is command", ReplScan.isCommand ",q");
      check ("bare comma is not command", not (ReplScan.isCommand ","));
      check (",123 is not command", not (ReplScan.isCommand ",123"));
      check ("(+ 1 2) is not command", not (ReplScan.isCommand "(+ 1 2)"));
      check ("`(,x) is not command", not (ReplScan.isCommand "`(,x)"));

      (* Blank lines and ,commands *)
      check ("empty string is complete", r7Ok "");
      check ("whitespace-only line is complete", r7Ok "   \t  \n  ");
      check (",help complete", r7Ok ",help");
      check (",quit complete", r7Ok ",quit");
      check (",expand unclosed incomplete", not (r7Ok ",expand (let ((x 1))"));
      check (",expand closed complete", r7Ok ",expand (let ((x 1)) x)");
      check (",core unclosed incomplete", not (r7Ok ",core (+ 1"));
      check (",time closed complete", r7Ok ",time (+ 1 2)");
      check (",import closed complete", r7Ok ",import (scheme write)");

      (* Balanced S-expressions across lines *)
      check ("single atom complete", r7Ok "42");
      check ("simple call complete", r7Ok "(+ 1 2)");
      check ("unclosed (let ((x 1)) incomplete", not (r7Ok "(let ((x 1))"));
      check ("multi-line unclosed (let ((x 1)) body incomplete",
             not (r7Ok "(let ((x 1))\n  (+ x 2)"));
      check ("multi-line closed (let ((x 1)) (+ x 2)) complete",
             r7Ok "(let ((x 1))\n  (+ x 2))");
      check ("trailing close paren submits for reader error", r7Ok "(+ 1 2))");

      (* Vectors, bytevectors, R6RS brackets *)
      check ("unclosed #(1 2 incomplete", not (r7Ok "#(1 2"));
      check ("closed #(1 2) complete", r7Ok "#(1 2)");
      check ("unclosed #u8(1 2 incomplete", not (r7Ok "#u8(1 2"));
      check ("closed #u8(1 2) complete", r7Ok "#u8(1 2)");
      check ("R6RS unclosed [x 1 incomplete", not (r6Ok "(let ([x 1])"));
      check ("R6RS closed [x 1] complete", r6Ok "(let ([x 1]) x)");
      check ("R6RS #vu8(1 2 incomplete", not (r6Ok "#vu8(1 2"));
      check ("R6RS #vu8(1 2) complete", r6Ok "#vu8(1 2)");

      (* Strings, comments, datum comments, escaped symbols, and prefix abbrevs *)
      check ("paren inside string does not close", not (r7Ok "(list \"))\""));
      check ("paren inside string followed by ) completes", r7Ok "(list \"))\")");
      check ("unterminated string incomplete", not (r7Ok "(display \"abc"));
      check ("line comment with ) does not close outer paren", not (r7Ok "(+ 1 ; )\n"));
      check ("line comment followed by closing ) completes", r7Ok "(+ 1 ; )\n 2)");
      check ("nested block comment incomplete", not (r7Ok "(+ 1 #| inner #| ) |#"));
      check ("nested block comment closed completes", r7Ok "(+ 1 #| inner #| ) |# |# 2)");
      check ("datum comment #; without datum incomplete", not (r7Ok "#;"));
      check ("datum comment #;( incomplete", not (r7Ok "#;("));
      check ("datum comment #;(1 2) complete", r7Ok "#;(1 2) 3");
      check ("trailing quote prefix incomplete", not (r7Ok "'"));
      check ("trailing label #0= incomplete", not (r7Ok "#0="));
      check ("escaped symbol |a ) b| complete", r7Ok "'|a ) b|")
    end

  (* ---- 2. ReplHighlight token spans, roles, and paren depth styling ---- *)

  fun testReplHighlight () =
    let
      val sess = getSharedSession ()
      val savedTheme = !ReplFront.theme
      val savedCache = !ReplFront.styleCache
      val () =
        (ReplFront.theme := SOME Color.Wide;
         ReplFront.styleCache := StringMap.empty)

      fun findSpan (spans : (int * int * Style.style) list, text : string, sub : string)
                   : (int * int * Style.style) option =
        List.find (fn (a, b, _) =>
          a >= 0 andalso b <= String.size text andalso b >= a
          andalso String.substring (text, a, b - a) = sub) spans

      fun hasRole (label : string, text : string, sub : string, role : string) : unit =
        let
          val spans = ReplHighlight.highlight sess text
          val want = ReplFront.styleOf role
        in
          case findSpan (spans, text, sub) of
            SOME (_, _, st) =>
              check (label ^ " (" ^ sub ^ " -> " ^ role ^ ")", st = want andalso st <> Style.plain)
          | NONE =>
              Expect.fail (label ^ ": missing span for '" ^ sub ^ "' in '" ^ text ^ "'")
        end

      fun runChecks () =
        let
          val s1 = "(define (f x) (let ((y (+ x 42 3.14))) (list $1 \"hi\" #\\a #t)))"
          val () = hasRole ("keyword define", s1, "define", "syn.keyword")
          val () = hasRole ("keyword let", s1, "let", "syn.keyword")
          val () = hasRole ("int 42", s1, "42", "syn.number")
          val () = hasRole ("float 3.14", s1, "3.14", "syn.number")
          val () = hasRole ("result ref $1", s1, "$1", "repl.name")
          val () = hasRole ("string literal", s1, "\"hi\"", "syn.string")
          val () = hasRole ("char literal", s1, "#\\a", "syn.string")
          val () = hasRole ("bool #t", s1, "#t", "syn.constructor")

          (* Paren nesting depth styling: depth 0 is syn.punct (plain),
             depth 1 -> syn.type, depth 2 -> syn.constructor, depth 3 -> syn.module,
             unmatched close paren -> repl.bracket.bad *)
          val sDepth = "(a (b (c (d)))) )"
          val spDepth = ReplHighlight.highlight sess sDepth
          fun styleAtPos pos =
            case List.find (fn (a, b, _) => a = pos andalso b = pos + 1) spDepth of
              SOME (_, _, st) => SOME st
            | NONE => NONE
          val () = check ("depth 1 paren styled syn.type",
                          styleAtPos 3 = SOME (ReplFront.styleOf "syn.type"))
          val () = check ("depth 2 paren styled syn.constructor",
                          styleAtPos 6 = SOME (ReplFront.styleOf "syn.constructor"))
          val () = check ("depth 3 paren styled syn.module",
                          styleAtPos 9 = SOME (ReplFront.styleOf "syn.module"))
          val () = check ("unmatched close paren styled repl.bracket.bad",
                          styleAtPos 16 = SOME (ReplFront.styleOf "repl.bracket.bad"))

          (* Comments and datum labels *)
          val sCmt = "#| block #| nested |# |# (+ 1 #0=(2 . #0#)) ; line"
          val () = hasRole ("block comment", sCmt, "#| block #| nested |# |#", "syn.comment")
          val () = hasRole ("line comment", sCmt, "; line", "syn.comment")
          val () = hasRole ("datum label def", sCmt, "#0=", "syn.tyvar")
          val () = hasRole ("datum label ref", sCmt, "#0#", "syn.tyvar")

          (* ,commands and error highlighting *)
          val () = hasRole (",language command", ",language r6rs", ",language", "syn.keyword")
          val () = hasRole (",language arg", ",language r6rs", "r6rs", "syn.type")
          val () = hasRole (",expand inner keyword", ",expand (let ((x 1)) x)", "let", "syn.keyword")
          val () = hasRole ("unclosed string span", "(display \"unclosed", "\"unclosed", "syn.string")
          val () = hasRole ("unclosed block comment span", "#| unclosed", "#| unclosed", "syn.comment")
          val () = hasRole ("bad lexer char error", "#\\nonexistentchar", "#\\nonexistentchar", "syn.error")
          val () = check ("empty input has no spans", null (ReplHighlight.highlight sess ""))
        in
          ()
        end
    in
      (runChecks ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  (* ---- 3. ReplComplete Tab completions & single-match faint hints ---- *)

  fun testReplComplete () =
    let
      val sess = getSharedSession ()
      fun comp s text = ReplComplete.complete s (text, String.size text)
      fun hint s text = ReplComplete.hint s text
    in
      (* ,commands and command arguments *)
      let
        val c1 = comp sess ",lan"
        val c2 = comp sess ",language r7"
        val c3 = comp sess ",keys v"
        val c4 = comp sess ",color al"
        val c5 = comp sess ",ext +srfi-1"
      in
        check (",lan completes to ,language", #start c1 = 0 andalso #candidates c1 = [",language"]);
        check (",lan hint is SOME \"guage\"", hint sess ",lan" = SOME "guage");
        check (",language r7 completes to r7rs-small", #candidates c2 = ["r7rs-small"]);
        check (",keys v completes to vi", #candidates c3 = ["vi"] andalso hint sess ",keys v" = SOME "i");
        check (",color al completes to always", #candidates c4 = ["always"]);
        check (",ext +srfi-1 includes +srfi-1", member ("+srfi-1", #candidates c5))
      end;

      (* Scheme bindings & $n result history *)
      let
        val cBind1 = comp sess "my-unique-repl-b"
        val cBind2 = comp sess "my-pair-"
        val cRes = comp sess "(+ $1"
      in
        check ("unique Scheme binding completes + hints",
               #candidates cBind1 = ["my-unique-repl-binding"]
               andalso hint sess "my-unique-repl-b" = SOME "inding");
        check ("ambiguous Scheme bindings complete without single hint",
               #candidates cBind2 = ["my-pair-alpha", "my-pair-beta"]
               andalso hint sess "my-pair-" = NONE);
        check ("$1 result binding completes", member ("$1", #candidates cRes))
      end;

      (* (scheme ...) library completion in R7RS + dialect segregation *)
      let
        val cLib1 = comp sess "(import (scheme wri"
        val cLib2 = comp sess ",import (scheme ca"
        val cNoRnrs = comp sess "(import (rnrs "
      in
        check ("(import (scheme wri completes to (scheme write)",
               #candidates cLib1 = ["(scheme write)"]
               andalso hint sess "(import (scheme wri" = SOME "te)");
        check (",import (scheme ca includes (scheme case-lambda)",
               member ("(scheme case-lambda)", #candidates cLib2));
        check ("R7RS session does not suggest (rnrs ...",
               null (#candidates cNoRnrs))
      end;

      (* (rnrs ...) library completion in R6RS + dialect segregation *)
      let
        val r6Sess = makeSession ["--language=r6rs"]
        val cR6Lib = comp r6Sess "(import (rnrs bytevec"
        val cNoScheme = comp r6Sess "(import (scheme "
      in
        check ("R6RS (import (rnrs bytevec completes to (rnrs bytevectors)",
               #candidates cR6Lib = ["(rnrs bytevectors)"]
               andalso hint r6Sess "(import (rnrs bytevec" = SOME "tors)");
        check ("R6RS session does not suggest (scheme ...",
               null (#candidates cNoScheme))
      end;

      (* Trailing punctuation/space suppresses hint *)
      check ("trailing space suppresses hint", hint sess "my-unique-repl-b " = NONE);
      check ("trailing paren suppresses hint", hint sess "(+ 1 2)" = NONE);

      (* File path completion inside ,load and string literals *)
      let
        val dir = mkTempDir "scm_comp_files"
      in
        (let
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "alpha.scm"}, "(+ 1 2)\n")
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "beta.sld"}, "(define-library (beta))\n")
           val cLoad = comp sess (",load \"" ^ dir ^ "/")
           val cStr = comp sess ("(load \"" ^ dir ^ "/a")
           val wantAlpha = OS.Path.joinDirFile {dir = dir, file = "alpha.scm"}
           val wantBeta = OS.Path.joinDirFile {dir = dir, file = "beta.sld"}
         in
           check (",load file completion finds alpha.scm", member (wantAlpha, #candidates cLoad));
           check (",load file completion finds beta.sld", member (wantBeta, #candidates cLoad));
           check ("string path completion finds alpha.scm", #candidates cStr = [wantAlpha])
         end)
        before rmTree dir
      end
    end

  (* ---- 4. Headless LineEditFn + Emulator (multi-line, styles, hints, Tab, typeahead) ---- *)

  structure M1 = ReplMockDevice (val answers = [])
  structure Burst = ReplMockDevice (val answers = ["(+ 1 2)\r;b\t\r"])

  fun testHeadlessEmulator () =
    let
      val sess = makeSession []
      val _ = ReplSession.evalText (sess, "<emu-init>", "(define my-unique-emu-var 123)\n")
      val savedTheme = !ReplFront.theme
      val savedCache = !ReplFront.styleCache
      val () =
        (ReplFront.theme := SOME Color.Wide;
         ReplFront.styleCache := StringMap.empty)

      fun runEditorTests () =
        let
          val lexCfg = ReplSession.dialectConfig sess
          val cfg : M1.L.config = {
            prompt = "[r7rs] > ",
            continuation = "       > ",
            isComplete = fn t => ReplScan.isComplete (lexCfg, t),
            complete = ReplComplete.complete sess,
            hint = ReplComplete.hint sess,
            highlight = ReplHighlight.highlight sess,
            styles = ReplFront.defaultStyles (),
            bindings = #bindings M1.L.defaults,
            escapeTimeout = Time.fromMilliseconds 50,
            policy = Grapheme.ByCluster,
            basic = false,
            keys = M1.L.Emacs
          }

          fun typed s = List.map (fn c => Key.Char (c, Key.none)) (Utf8.explode s)
          val enterKey = Key.Named (Key.Enter, Key.none)
          val tabKey = Key.Named (Key.Tab, Key.none)
          val rightKey = Key.Named (Key.Right, Key.none)

          val scr = ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
          val prevFrame : M1.L.frame option ref = ref NONE
          val drawn = ref 0
          fun drawState s =
            let
              val f = M1.L.layout (cfg, s, 80)
              val (bytes, d') = M1.L.diff {old = !prevFrame, new = f, columns = 80, drawn = !drawn}
            in
              scr := Emulator.write (!scr, bytes);
              prevFrame := SOME f;
              drawn := d'
            end

          fun feedEvents (s0, evs) =
            List.foldl (fn (ev, (s, _)) =>
              let val (s', out) = M1.L.step (cfg, s, ev) in
                drawState s';
                (s', out)
              end) (s0, M1.L.Continue) evs

          val s0 = M1.L.start (Vector.fromList [], "")
          val () = drawState s0

          (* Multi-line balanced S-expr editing: Enter on unclosed (let ((x 1)) *)
          val (s1, out1) = feedEvents (s0, typed "(let ((x 1))" @ [enterKey])
          val () = check ("Enter on unclosed (let ((x 1)) returns Continue", out1 = M1.L.Continue)
          val () = check ("Buffer has newline after line 1", M1.L.text s1 = "(let ((x 1))\n")
          val () = check ("Emulator shows prompt and continuation",
                          Emulator.text (!scr) = "[r7rs] > (let ((x 1))\n       > ")

          (* Line 2: `  (+ x 41))` -> verify Emulator cell styles and submit *)
          val (s2, out2) = feedEvents (s1, typed "  (+ x 41))")
          val () = check ("Still editing before closing Enter", out2 = M1.L.Continue)
          val () = check ("Emulator shows both lines",
                          Emulator.text (!scr) = "[r7rs] > (let ((x 1))\n       >   (+ x 41))")

          val row0 = Emulator.row (!scr, 0)
          val row1 = Emulator.row (!scr, 1)
          fun cellStyleAt (cells : Emulator.cell list, col : int) : Style.style =
            #style (List.nth (cells, col))
          (* `[r7rs] > ` = 9 chars; `(let ((x 1))`:
             col 0: repl.prompt
             col 10..12: `let` -> syn.keyword
             col 14: `(` depth 1 -> syn.type
             col 15: `(` depth 2 -> syn.constructor
             col 18: `1` -> syn.number
             row 1: `       >   (+ x 41))`:
             col 12: `+` -> syn.operator
             col 16..17: `41` -> syn.number *)
          val () = check ("Prompt cell styled repl.prompt",
                          cellStyleAt (row0, 0) = ReplFront.styleOf "repl.prompt")
          val () = check ("Keyword let styled syn.keyword",
                          cellStyleAt (row0, 10) = ReplFront.styleOf "syn.keyword")
          val () = check ("Depth-1 paren styled syn.type",
                          cellStyleAt (row0, 14) = ReplFront.styleOf "syn.type")
          val () = check ("Depth-2 paren styled syn.constructor",
                          cellStyleAt (row0, 15) = ReplFront.styleOf "syn.constructor")
          val () = check ("Number 1 styled syn.number",
                          cellStyleAt (row0, 18) = ReplFront.styleOf "syn.number")
          val () = check ("Depth-1 open paren on row 1 styled syn.type",
                          cellStyleAt (row1, 11) = ReplFront.styleOf "syn.type")
          val () = check ("Number 41 on row 1 styled syn.number",
                          cellStyleAt (row1, 16) = ReplFront.styleOf "syn.number")

          val (_, out3) = M1.L.step (cfg, s2, enterKey)
          val accepted =
            case out3 of
              M1.L.Accept txt => txt
            | _ => Expect.fail "closing ) + Enter did not accept multi-line S-expr"
          val () = check ("Accepted multi-line text matches",
                          accepted = "(let ((x 1))\n  (+ x 41))")
          val (_, evalOut, _) = withCapturedIO ("", fn () => ReplLoop.evalInput (sess, accepted))
          val evalScr = Emulator.write (Emulator.new {columns = 80, rows = 4, policy = Grapheme.ByCluster}, evalOut)
          val () = check ("Evaluated multi-line S-expr rendered $1 = 42 on Emulator",
                          hasSub (Emulator.text evalScr, "$1 = 42"))

          (* Faint inline hint rendered on Emulator and accepted via Right arrow *)
          val scrHint = ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
          val (sh1, _) =
            List.foldl (fn (ev, (s, _)) => M1.L.step (cfg, s, ev))
                       (M1.L.start (Vector.fromList [], ""), M1.L.Continue)
                       (typed "my-unique-emu-v")
          val fh1 = M1.L.layout (cfg, sh1, 80)
          val (bHint, _) = M1.L.diff {old = NONE, new = fh1, columns = 80, drawn = 0}
          val () = scrHint := Emulator.write (!scrHint, bHint)
          val () = check ("Emulator renders faint inline hint my-unique-emu-var",
                          Emulator.text (!scrHint) = "[r7rs] > my-unique-emu-var")
          val hintRow = Emulator.row (!scrHint, 0)
          (* `[r7rs] > ` (9) + `my-unique-emu-v` (15) = col 24 *)
          val () = check ("Hint suffix styled repl.hint",
                          cellStyleAt (hintRow, 24) = ReplFront.styleOf "repl.hint")
          val (sh2, _) = M1.L.step (cfg, sh1, rightKey)
          val () = check ("Right arrow accepts inline hint", M1.L.text sh2 = "my-unique-emu-var")

          (* Tab completion in LineEditFn for ,command *)
          val (sc1, _) =
            List.foldl (fn (ev, (s, _)) => M1.L.step (cfg, s, ev))
                       (M1.L.start (Vector.fromList [], ""), M1.L.Continue)
                       (typed ",lan" @ [tabKey])
          val () = check ("Tab completes ,lan to ,language", M1.L.text sc1 = ",language")

          (* Shared typeahead across readLine -> readKey (;, b, Tab, Enter, EOF)
             using mock Device wired directly to Emulator *)
          val () =
            if Burst.L.basic Burst.L.defaults then ()
            else
              let
                val burstCfg : Burst.L.config = {
                  prompt = "[r7rs] > ",
                  continuation = "       > ",
                  isComplete = fn t => ReplScan.isComplete (lexCfg, t),
                  complete = ReplComplete.complete sess,
                  hint = ReplComplete.hint sess,
                  highlight = ReplHighlight.highlight sess,
                  styles = ReplFront.defaultStyles (),
                  bindings = #bindings Burst.L.defaults,
                  escapeTimeout = Time.fromMilliseconds 50,
                  policy = Grapheme.ByCluster,
                  basic = false,
                  keys = Burst.L.Emacs
                }
                val rLine = Burst.L.readLine (burstCfg, NONE)
                fun rk () =
                  Burst.L.readKey {
                    prompt = "",
                    promptStyle = Style.plain,
                    basic = false,
                    escapeTimeout = Time.fromMilliseconds 50
                  }
                val k1 = rk ()
                val k2 = rk ()
                val k3 = rk ()
                val k4 = rk ()
                val k5 = rk ()
                val scrTxt = Emulator.text (!Burst.Device.screen)
              in
                check ("readLine returned complete expr from burst",
                       rLine = Burst.L.Line "(+ 1 2)");
                check ("Emulator drew expr during readLine",
                       hasSub (scrTxt, "[r7rs] > (+ 1 2)"));
                check ("readKey 1 got queued ';'",
                       k1 = Burst.L.KeyEvent (Key.Char (Char.ord #";", Key.none)));
                check ("readKey 2 got queued 'b'",
                       k2 = Burst.L.KeyEvent (Key.Char (Char.ord #"b", Key.none)));
                check ("readKey 3 got queued Tab",
                       k3 = Burst.L.KeyEvent (Key.Named (Key.Tab, Key.none)));
                check ("readKey 4 got queued Enter",
                       k4 = Burst.L.KeyEvent (Key.Named (Key.Enter, Key.none)));
                check ("readKey 5 got EOF", k5 = Burst.L.KeyEnd)
              end
        in
          ()
        end
    in
      (runEditorTests ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  (* ---- 5. Cyclic printing, multiple values, $1/$2 history, cross-prompt call/cc ---- *)

  fun testPrintHistoryAndCallCC () =
    let
      val sess = makeSession []
      val (_, cycOut, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(let ((x (list 1 2))) (set-cdr! (cdr x) x) x)")))
      val () = check ("cyclic pair printed as $1 = #0=(1 2 . #0#)",
                      hasSub (cycOut, "$1 = #0=(1 2 . #0#)"))

      val (_, mvOut, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(values 10 20 30)")))
      val () = check ("multiple values printed as $2 = 10, $3 = 20, $4 = 30",
                      hasSub (mvOut, "$2 = 10\n$3 = 20\n$4 = 30"))

      val (_, reuseOut, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(+ $2 $3 $4)")))
      val () = check ("$2/$3/$4 reuse sums to $5 = 60",
                      hasSub (reuseOut, "$5 = 60"))

      (* Cross-prompt call/cc + dynamic-wind *)
      val (_, cc0Out, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, "(define saved-k #f)"));
         ignore (ReplLoop.evalInput (sess, "(define dw-log '())"));
         ignore (ReplLoop.evalInput (sess,
           "(+ 10 (dynamic-wind\n\
           \  (lambda () (set! dw-log (cons 'in dw-log)))\n\
           \  (lambda () (call/cc (lambda (k) (set! saved-k k) 5)))\n\
           \  (lambda () (set! dw-log (cons 'out dw-log)))))"))))
      val () = check ("initial dynamic-wind + call/cc yields $6 = 15",
                      hasSub (cc0Out, "$6 = 15"))

      val (_, cc1Out, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(saved-k 32)")))
      val () = check ("cross-prompt call/cc yields $7 = 42",
                      hasSub (cc1Out, "$7 = 42"))

      val (_, dwLogOut, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(reverse dw-log)")))
      val () = check ("cross-prompt call/cc ran dynamic-wind winders",
                      hasSub (dwLogOut, "$8 = (in out in out)"))

      (* B53: O(N) printer handles long lists, empty vectors, and cyclic pairs cleanly *)
      val longList = List.foldl (fn (i, acc) => ScmInterp.VPair (ref (ScmInterp.VInt (IntInf.fromInt i)), ref acc, false))
                       ScmInterp.VNull (List.tabulate (5000, fn i => i))
      val longDoc = ReplPrint.valueToDoc ScmDialect.R7rsSmall {shared = false, maxDepth = SOME 16, maxLength = NONE} longList
      val longRendered = ReplPrint.renderDoc longDoc
      val () = check ("B53 valueToDoc prints 5000-elem list cleanly",
                      String.size longRendered > 10000 andalso hasSub (longRendered, "4999"))
      val emptyVecOut = ReplPrint.renderDoc (ReplPrint.valueToDoc ScmDialect.R7rsSmall ReplPrint.defaultOpts
                          (ScmInterp.VVec (Array.fromList [], false)))
      val () = check ("B53 empty vector renders #()", emptyVecOut = "#()")
    in
      ()
    end

  (* ---- 6. Debugger: ,trace/,untrace, ,break/,unbreak, ,bt + 64-entry ring, frames, steps, Ctrl-C ---- *)

  fun testDebuggerAndInterruptMenu () =
    let
      val sess = makeSession []
      val _ = ReplSession.evalText (sess, "<dbg-init>",
        "(define (fact n) (if (= n 0) 1 (* n (fact (- n 1)))))\n\
        \(define (inner z) (+ z 1))\n\
        \(define (outer x) (let ((y (+ x 10))) (+ 1 (inner y))))\n\
        \(define (tloop n) (if (= n 0) (inner 99) (tloop (- n 1))))\n")

      (* ,trace / ,untrace *)
      val (_, traceOut, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, ",trace fact"));
         ignore (ReplLoop.evalInput (sess, "(fact 3)"));
         ignore (ReplLoop.evalInput (sess, ",untrace fact"));
         ignore (ReplLoop.evalInput (sess, "(fact 2)"))))
      val () = check (",trace lists Traced procedures: fact",
                      hasSub (traceOut, "Traced procedures: fact"))
      val () = check (",trace logs indented calls and returns",
                      hasSub (traceOut, "[trace] -> (fact 3)")
                      andalso hasSub (traceOut, "[trace]   -> (fact 2)")
                      andalso hasSub (traceOut, "[trace]     -> (fact 1)")
                      andalso hasSub (traceOut, "[trace]       -> (fact 0)")
                      andalso hasSub (traceOut, "[trace] <- 6")
                      andalso hasSub (traceOut, "$1 = 6"))
      val () = check (",untrace disables tracing for subsequent calls",
                      hasSub (traceOut, "No procedures currently traced.")
                      andalso hasSub (traceOut, "$2 = 2"))

      (* ,break, [debug 1] > , ,step, ,next, ,bt, ,locals, ,up, ,down, ,frame, frame eval, ,finish, ,continue *)
      val dbgScript =
        ",step\n\
        \,bt\n\
        \,locals\n\
        \,next\n\
        \,locals\n\
        \,step\n\
        \,bt\n\
        \,locals\n\
        \,up\n\
        \,locals\n\
        \(+ x 100)\n\
        \,down\n\
        \,frame 0\n\
        \(+ z 100)\n\
        \,finish\n\
        \,continue\n"
      val (_, brkOut, brkErr) = withCapturedIO (dbgScript, fn () =>
        (ignore (ReplLoop.evalInput (sess, ",break outer"));
         ignore (ReplLoop.evalInput (sess, "(outer 5)"))))
      val () = check ("breakpoint session has no errors: " ^ brkErr, brkErr = "")
      val () = check ("breakpoint hit on (outer 5)",
                      hasSub (brkOut, "Breakpoint hit: (outer 5)"))
      val () = check ("debug sub-REPL prompt shown",
                      hasSub (brkOut, "[debug 1] > "))
      val () = check (",bt shows active continuation frames *#0 (inner 15) and #1 (outer 5)",
                      hasSub (brkOut, "Active continuation frames:")
                      andalso hasSub (brkOut, "*#0  (inner 15)")
                      andalso hasSub (brkOut, "#1  (outer 5)"))
      val () = check (",locals shows x = 5, y = 15 in outer and z = 15 in inner",
                      hasSub (brkOut, "x = 5")
                      andalso hasSub (brkOut, "y = 15")
                      andalso hasSub (brkOut, "z = 15"))
      val () = check ("frame evaluation (+ x 100) => 105 and (+ z 100) => 115",
                      hasSub (brkOut, "105") andalso hasSub (brkOut, "115"))
      val () = check (",finish reports Finished (inner 15) => 16",
                      hasSub (brkOut, "Finished (inner 15) => 16"))
      val () = check (",continue completes outer(5) => $5 = 17",
                      hasSub (brkOut, "$5 = 17"))

      (* ,unbreak + bounded 64-entry tail-call trace ring + ,abort *)
      val (_, tailOut, _) = withCapturedIO (",bt\n,abort\n", fn () =>
        (ignore (ReplLoop.evalInput (sess, ",unbreak outer"));
         ignore (ReplLoop.evalInput (sess, ",break inner"));
         ignore (ReplLoop.evalInput (sess, "(tloop 85)"))))
      val () = check ("tail-call breakpoint hit on (inner 99) [tail]",
                      hasSub (tailOut, "Breakpoint hit: (inner 99)")
                      andalso hasSub (tailOut, "[tail]"))
      val () = check (",bt verifies 64-entry bounded tail-call trace ring (t#0..t#63, no t#64)",
                      hasSub (tailOut, "Recent tail-call trace ring (bounded 64):")
                      andalso hasSub (tailOut, "t#0  (inner, argc=1)")
                      andalso hasSub (tailOut, "t#63  (tloop, argc=1)")
                      andalso not (hasSub (tailOut, "t#64")))
      val () = check (",abort unwinds to top level cleanly",
                      hasSub (tailOut, ";; aborted"))

      val (_, postAbortOut, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, ",unbreak"));
         ignore (ReplLoop.evalInput (sess, "(+ 40 2)"))))
      val () = check ("session evaluates (+ 40 2) => $6 = 42 after ,abort",
                      hasSub (postAbortOut, "$6 = 42"))

      (* Ctrl-C interrupt action menu: [b]acktrace, [c]ontinue, [d]ebug sub-REPL, [a]bort *)
      val ((actBC, actD, actA), intOut, _) = withCapturedIO ("b\nc\nd\n,bt\n,continue\na\n", fn () =>
        let
          val a1 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
          val a2 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
          val a3 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
        in
          (a1, a2, a3)
        end)
      val () = check ("Ctrl-C menu [b] + [c] returns IntContinue",
                      actBC = ReplDebug.IntContinue
                      andalso hasSub (intOut, "Interrupted! [c]ontinue, [d]ebug sub-REPL, [b]acktrace, [a]bort, [q]uit:")
                      andalso hasSub (intOut, "backtrace")
                      andalso hasSub (intOut, "Recent tail-call trace ring (bounded 64):")
                      andalso hasSub (intOut, "continue"))
      val () = check ("Ctrl-C menu [d] enters [debug 1] > and ,continue returns IntContinue",
                      actD = ReplDebug.IntContinue
                      andalso hasSub (intOut, "Break into debugger via Ctrl-C")
                      andalso hasSub (intOut, "[debug 1] > "))
      val () = check ("Ctrl-C menu [a] returns IntAbort",
                      actA = ReplDebug.IntAbort andalso hasSub (intOut, "abort"))
    in
      ()
    end

  val tests =
    Test.describe "scm/repl/emulator" [
      Test.it "repl-scan-completeness" testReplScan,
      Test.it "repl-highlight-spans" testReplHighlight,
      Test.it "repl-complete-and-hints" testReplComplete,
      Test.it "headless-lineedit-emulator-and-typeahead" testHeadlessEmulator,
      Test.it "print-history-and-cross-prompt-callcc" testPrintHistoryAndCallCC,
      Test.it "debugger-trace-break-bt-locals-step-and-ctrlc" testDebuggerAndInterruptMenu
    ]
end

structure ScmReplEmulatorMain = Main (struct val name = "scm/repl/emulator" val tests = ScmReplEmulatorTest.tests end)
val () = ScmReplEmulatorMain.main ()
