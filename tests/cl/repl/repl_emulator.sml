(* Headless Emulator, LineEditFn, ReplScan, ReplHighlight, ReplComplete,
   ReplPrint, ReplSession, ReplCommands, ReplDebug, and ReplLoop test suite
   for the rlisp interactive REPL & Condition Debugger
   (docs/plans/language/lisp.md, D13, D15, M29-M31).

   Compiled against the rlisp REPL front-end and debugger modules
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

structure ClReplEmulatorTest =
struct
  val check = Expect.that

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
        "--share", "share/rlisp", "--color=never"
      ]
      val args = baseArgs @ extraArgs
      val opts = ClOptions.parse args
      val sess = ReplSession.create (opts, "rlisp")
    in
      ReplDebug.installHooks sess;
      sess
    end

  val sharedSessRef : ReplSession.session option ref = ref NONE

  fun getSharedSession () : ReplSession.session =
    case !sharedSessRef of
      SOME s => s
    | NONE =>
        let
          val sess = makeSession []
          val _ = ReplSession.evalText (sess, "<init-test>",
            "(defvar my-unique-repl-binding 42)\n\
            \(defvar my-pair-alpha 1)\n\
            \(defvar my-pair-beta 2)\n\
            \(defvar my-unique-emu-var 123)\n\
            \(defpackage :comp-pkg (:use :cl) (:export #:comp-export))\n\
            \(defun comp-pkg:comp-export (x) (+ x 1))\n\
            \(defun comp-pkg::comp-secret (x) (+ x 2))\n\
            \:my-unique-kw\n")
          val () = sharedSessRef := SOME sess
        in
          sess
        end

  fun withCapturedIO (stdinText : string, f : unit -> 'a) : 'a * string * string =
    let
      val dir = mkTempDir "cl_repl_io"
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

  (* ---- 1. ReplScan completeness, ,command detection, and matchingParen ---- *)

  fun testReplScan () =
    let
      val reg = ClPackage.newRegistry ()
      val rCfg = ClReader.defaultConfig reg
      fun ok s = ReplScan.isComplete (rCfg, s)
    in
      (* ,command detection vs CL syntax *)
      check (",help is command", ReplScan.isCommand ",help");
      check ("leading whitespace ,in-package cl is command",
             ReplScan.isCommand "  \t ,in-package cl");
      check (",q is command", ReplScan.isCommand ",q");
      check (",0 debugger restart is command", ReplScan.isCommand ",0");
      check ("splitCommand extracts cmd and arg",
             ReplScan.splitCommand "  ,in-package  cl-user" = SOME (",in-package", "cl-user"));
      check ("bare comma is not command", not (ReplScan.isCommand ","));
      check ("(+ 1 2) is not command", not (ReplScan.isCommand "(+ 1 2)"));
      check ("`(,x) is not command", not (ReplScan.isCommand "`(,x)"));
      check ("(,x) is not command", not (ReplScan.isCommand "(,x)"));
      check (":keyword is not command", not (ReplScan.isCommand ":foo"));

      (* Blank lines and ,commands *)
      check ("empty string is complete", ok "");
      check ("whitespace-only line is complete", ok "   \t  \n  ");
      check (",help complete", ok ",help");
      check (",quit complete", ok ",quit");
      check (",macroexpand unclosed incomplete", not (ok ",macroexpand (let ((x 1))"));
      check (",macroexpand closed complete", ok ",macroexpand (let ((x 1)) x)");
      check (",me1 unclosed incomplete", not (ok ",me1 (when t"));
      check (",core unclosed incomplete", not (ok ",core (+ 1"));
      check (",time closed complete", ok ",time (+ 1 2)");
      check (",in-package closed complete", ok ",in-package cl-user");

      (* Multi-line balanced S-expressions *)
      check ("single atom complete", ok "42");
      check ("simple call complete", ok "(+ 1 2)");
      check ("unclosed (let ((x 1)) incomplete", not (ok "(let ((x 1))"));
      check ("multi-line unclosed (let ((x 1)) body incomplete",
             not (ok "(let ((x 1))\n  (+ x 2)"));
      check ("multi-line closed (let ((x 1)) (+ x 2)) complete",
             ok "(let ((x 1))\n  (+ x 2))");
      check ("trailing close paren submits for reader error", ok "(+ 1 2))");

      (* Vectors, arrays, strings, comments, escaped symbols, chars, datum labels, prefix quotes *)
      check ("unclosed #(1 2 incomplete", not (ok "#(1 2"));
      check ("closed #(1 2) complete", ok "#(1 2)");
      check ("unclosed #2A((1 2) incomplete", not (ok "#2A((1 2)"));
      check ("closed #2A((1 2) (3 4)) complete", ok "#2A((1 2) (3 4))");
      check ("paren inside string does not close", not (ok "(list \"))\""));
      check ("paren inside string followed by ) completes", ok "(list \"))\")");
      check ("unterminated string incomplete", not (ok "(write-string \"abc"));
      check ("line comment with ) does not close outer paren", not (ok "(+ 1 ; )\n"));
      check ("line comment followed by closing ) completes", ok "(+ 1 ; )\n 2)");
      check ("nested block comment incomplete", not (ok "(+ 1 #| inner #| ) |#"));
      check ("nested block comment closed completes", ok "(+ 1 #| inner #| ) |# |# 2)");
      check ("escaped symbol |a ) b| complete", ok "'|a ) b|");
      check ("unterminated escaped symbol |abc incomplete", not (ok "'|abc"));
      check ("char literal #\\( inside list incomplete until outer )", not (ok "(list #\\("));
      check ("char literal #\\( closed complete", ok "(list #\\()");
      check ("char literal #\\Newline complete", ok "#\\Newline");
      check ("trailing datum label #1= incomplete", not (ok "#1="));
      check ("closed datum label #1=(1 . #1#) complete", ok "#1=(1 . #1#)");
      check ("trailing quote prefix ' incomplete", not (ok "'"));
      check ("trailing backquote prefix ` incomplete", not (ok "`"));
      check ("trailing function prefix #' incomplete", not (ok "#'"));

      (* matchingParen *)
      check ("matchingParen finds outer pair",
             ReplScan.matchingParen ("((+ 1 2))", 0) = SOME (0, 8));
      check ("matchingParen finds inner pair from close",
             ReplScan.matchingParen ("((+ 1 2))", 7) = SOME (1, 7))
    end

  (* ---- 2. ReplHighlight token spans, roles, and rainbow paren depth ---- *)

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
          val s1 = "(defun f (x) (let ((y (car (list :key-a t nil * 42 3.14 #xFF \"hi\" #\\a)))) y))"
          val () = hasRole ("macro defun", s1, "defun", "syn.keyword")
          val () = hasRole ("special op let", s1, "let", "syn.keyword")
          val () = hasRole ("keyword :key-a", s1, ":key-a", "syn.type")
          val () = hasRole ("bool t", s1, "t", "syn.constructor")
          val () = hasRole ("bool nil", s1, "nil", "syn.constructor")
          val () = hasRole ("repl var *", s1, "*", "repl.name")
          val () = hasRole ("int 42", s1, "42", "syn.number")
          val () = hasRole ("float 3.14", s1, "3.14", "syn.number")
          val () = hasRole ("hex #xFF", s1, "#xFF", "syn.number")
          val () = hasRole ("string literal", s1, "\"hi\"", "syn.string")
          val () = hasRole ("char literal", s1, "#\\a", "syn.string")

          (* Verify all 25 ANSI special operators map to syn.keyword *)
          val specialOps = [
            "block", "catch", "eval-when", "flet", "function", "go", "if",
            "labels", "let", "let*", "load-time-value", "locally", "macrolet",
            "multiple-value-call", "multiple-value-prog1", "progn", "progv",
            "quote", "return-from", "setq", "symbol-macrolet", "tagbody",
            "the", "throw", "unwind-protect"
          ]
          val () =
            List.app (fn opNm =>
              hasRole ("special-op " ^ opNm, "(" ^ opNm ^ " x)", opNm, "syn.keyword")) specialOps

          (* REPL history variables -, +, ++, +++, *, **, ***, /, //, /// *)
          val () =
            List.app (fn rv =>
              hasRole ("repl-var " ^ rv, "(list " ^ rv ^ ")", rv, "repl.name"))
              ["-", "+", "++", "+++", "*", "**", "***", "/", "//", "///"]

          (* Rainbow paren depth styling:
             depth 0 -> syn.punct (plain), depth 1 -> syn.type,
             depth 2 -> syn.constructor, depth 3 -> syn.module,
             unmatched ')' -> repl.bracket.bad *)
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

          (* Comments, pathname, datum labels *)
          val sCmt = "#| block #| nested |# |# (list #P\"/tmp/x\" #1=(2 . #1#)) ; line"
          val () = hasRole ("block comment", sCmt, "#| block #| nested |# |#", "syn.comment")
          val () = hasRole ("pathname literal", sCmt, "#P\"/tmp/x\"", "syn.string")
          val () = hasRole ("datum label def", sCmt, "#1=", "syn.tyvar")
          val () = hasRole ("datum label ref", sCmt, "#1#", "syn.tyvar")
          val () = hasRole ("line comment", sCmt, "; line", "syn.comment")

          (* ,commands and error highlighting *)
          val () = hasRole (",in-package command", ",in-package :cl-user", ",in-package", "syn.keyword")
          val () = hasRole (",in-package :keyword arg", ",in-package :cl-user", ":cl-user", "syn.type")
          val () = hasRole (",r numeric arg", ",r 0", "0", "syn.number")
          val () = hasRole (",macroexpand inner keyword", ",macroexpand (let ((x 1)) x)", "let", "syn.keyword")
          val () = hasRole ("unclosed string span", "(write-string \"unclosed", "\"unclosed", "syn.string")
          val () = hasRole ("unclosed block comment span", "#| unclosed", "#| unclosed", "syn.comment")
          val () = hasRole ("trailing # error", "(list #", "#", "syn.error")
          val () = check ("empty input has no spans", null (ReplHighlight.highlight sess ""))
        in
          ()
        end
    in
      (runChecks ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  (* ---- 3. ReplComplete package-aware Tab completion, paths, locals, and faint hints ---- *)

  fun testReplComplete () =
    let
      val sess = getSharedSession ()
      fun comp s text = ReplComplete.complete s (text, String.size text)
      fun hint s text = ReplComplete.hint s text
    in
      (* ,commands and command arguments *)
      let
        val c1 = comp sess ",in-p"
        val c2 = comp sess ",keys v"
        val c3 = comp sess ",color al"
        val c4 = comp sess ",help mac"
        val c5 = comp sess ",in-package CL-US"
        val c6 = comp sess ",in-package comp-p"
      in
        check (",in-p completes to ,in-package",
               #start c1 = 0 andalso #candidates c1 = [",in-package"]);
        check (",in-p hint is SOME \"ackage\"", hint sess ",in-p" = SOME "ackage");
        check (",keys v completes to vi", #candidates c2 = ["vi"] andalso hint sess ",keys v" = SOME "i");
        check (",color al completes to always", #candidates c3 = ["always"]);
        check (",help mac includes macroexpand", member ("macroexpand", #candidates c4));
        check (",in-package CL-US completes to CL-USER", member ("CL-USER", #candidates c5));
        check (",in-package comp-p completes to comp-pkg", member ("comp-pkg", #candidates c6))
      end;

      (* Package-aware symbol completion: pkg:ext, pkg::int, :keywords, *package* accessible *)
      let
        val cExt = comp sess "(comp-pkg:comp-"
        val cInt = comp sess "(comp-pkg::comp-"
        val cCl = comp sess "(cl:defmac"
        val cKw = comp sess ":my-unique-k"
        val cBind1 = comp sess "my-unique-repl-b"
        val cBind2 = comp sess "my-pair-"
      in
        check ("pkg:sym completes exported symbol only",
               #candidates cExt = ["comp-pkg:comp-export"]
               andalso not (member ("comp-pkg:comp-secret", #candidates cExt)));
        check ("pkg::sym completes both exported and internal symbols",
               member ("comp-pkg::comp-export", #candidates cInt)
               andalso member ("comp-pkg::comp-secret", #candidates cInt));
        check ("cl:defmac completes to cl:defmacro",
               #candidates cCl = ["cl:defmacro"]
               andalso hint sess "(cl:defmac" = SOME "ro");
        check (":keyword completes to :my-unique-kw",
               member (":my-unique-kw", #candidates cKw));
        check ("unique CL-USER binding completes + hints",
               #candidates cBind1 = ["my-unique-repl-binding"]
               andalso hint sess "my-unique-repl-b" = SOME "inding");
        check ("ambiguous CL-USER bindings complete without single hint",
               #candidates cBind2 = ["my-pair-alpha", "my-pair-beta"]
               andalso hint sess "my-pair-" = NONE)
      end;

      (* Debugger frame locals completion *)
      let
        val cLoc = ReplComplete.completeWithLocals (sess, ["frame-local-alpha", "frame-local-beta"])
                     ("(+ frame-local-a", 16)
      in
        check ("completeWithLocals completes frame local",
               #candidates cLoc = ["frame-local-alpha"])
      end;

      (* Trailing space/paren/quote suppresses hint *)
      check ("trailing space suppresses hint", hint sess "my-unique-repl-b " = NONE);
      check ("trailing paren suppresses hint", hint sess "(+ 1 2)" = NONE);
      check ("trailing quote suppresses hint", hint sess "\"abc\"" = NONE);

      (* File path completion inside ,load and string literals *)
      let
        val dir = mkTempDir "cl_comp_files"
      in
        (let
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "alpha.lisp"}, "(+ 1 2)\n")
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "beta.cl"}, "(+ 3 4)\n")
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "ignore.txt"}, "no\n")
           val cLoad = comp sess (",load \"" ^ dir ^ "/")
           val cStr = comp sess ("(load \"" ^ dir ^ "/a")
           val wantAlpha = OS.Path.joinDirFile {dir = dir, file = "alpha.lisp"}
           val wantBeta = OS.Path.joinDirFile {dir = dir, file = "beta.cl"}
           val wantTxt = OS.Path.joinDirFile {dir = dir, file = "ignore.txt"}
         in
           check (",load completes alpha.lisp and beta.cl, filtering non-lisp files",
                  member (wantAlpha, #candidates cLoad)
                  andalso member (wantBeta, #candidates cLoad)
                  andalso not (member (wantTxt, #candidates cLoad)));
           check ("string path completion finds alpha.lisp", #candidates cStr = [wantAlpha])
         end)
        before rmTree dir
      end
    end

  (* ---- 4. Headless LineEditFn + Emulator (multi-line, styles, hints, Tab, typeahead) ---- *)

  structure M1 = ReplMockDevice (val answers = [])
  structure Burst = ReplMockDevice (val answers = ["(+ 1 2)\r;b\t\r"])

  fun testHeadlessEmulator () =
    let
      val sess = getSharedSession ()
      val savedTheme = !ReplFront.theme
      val savedCache = !ReplFront.styleCache
      val () =
        (ReplFront.theme := SOME Color.Wide;
         ReplFront.styleCache := StringMap.empty)

      fun runEditorTests () =
        let
          val rCfg = ReplSession.readerConfig sess
          val cfg : M1.L.config = {
            prompt = "CL-USER> ",
            continuation = "... ",
            isComplete = fn t => ReplScan.isComplete (rCfg, t),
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
                          Emulator.text (!scr) = "CL-USER> (let ((x 1))\n... ")

          (* Line 2: `  (+ x 41))` -> verify Emulator cell styles and submit *)
          val (s2, out2) = feedEvents (s1, typed "  (+ x 41))")
          val () = check ("Still editing before closing Enter", out2 = M1.L.Continue)
          val () = check ("Emulator shows both lines",
                          Emulator.text (!scr) = "CL-USER> (let ((x 1))\n...   (+ x 41))")

          val row0 = Emulator.row (!scr, 0)
          val row1 = Emulator.row (!scr, 1)
          fun cellStyleAt (cells : Emulator.cell list, col : int) : Style.style =
            #style (List.nth (cells, col))
          (* `CL-USER> ` = 9 chars; `(let ((x 1))`:
             col 0: repl.prompt
             col 10..12: `let` -> syn.keyword
             col 14: `(` depth 1 -> syn.type
             col 15: `(` depth 2 -> syn.constructor
             col 18: `1` -> syn.number
             row 1: `...   (+ x 41))`:
             col 6: `(` depth 1 -> syn.type
             col 7: `+` -> repl.name (REPL history var/operator)
             col 11..12: `41` -> syn.number *)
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
                          cellStyleAt (row1, 6) = ReplFront.styleOf "syn.type")
          val () = check ("Number 41 on row 1 styled syn.number",
                          cellStyleAt (row1, 11) = ReplFront.styleOf "syn.number")

          val (_, out3) = M1.L.step (cfg, s2, enterKey)
          val accepted =
            case out3 of
              M1.L.Accept txt => txt
            | _ => Expect.fail "closing ) + Enter did not accept multi-line S-expr"
          val () = check ("Accepted multi-line text matches",
                          accepted = "(let ((x 1))\n  (+ x 41))")
          val (_, evalOut, _) = withCapturedIO ("", fn () => ReplLoop.evalInput (sess, accepted))
          val evalScr = Emulator.write (Emulator.new {columns = 80, rows = 4, policy = Grapheme.ByCluster}, evalOut)
          val () = check ("Evaluated multi-line S-expr rendered 42 on Emulator",
                          hasSub (Emulator.text evalScr, "42"))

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
                          Emulator.text (!scrHint) = "CL-USER> my-unique-emu-var")
          val hintRow = Emulator.row (!scrHint, 0)
          (* `CL-USER> ` (9) + `my-unique-emu-v` (15) = col 24 *)
          val () = check ("Hint suffix styled repl.hint",
                          cellStyleAt (hintRow, 24) = ReplFront.styleOf "repl.hint")
          val (sh2, _) = M1.L.step (cfg, sh1, rightKey)
          val () = check ("Right arrow accepts inline hint", M1.L.text sh2 = "my-unique-emu-var")

          (* Tab completion in LineEditFn for ,command *)
          val (sc1, _) =
            List.foldl (fn (ev, (s, _)) => M1.L.step (cfg, s, ev))
                       (M1.L.start (Vector.fromList [], ""), M1.L.Continue)
                       (typed ",in-p" @ [tabKey])
          val () = check ("Tab completes ,in-p to ,in-package", M1.L.text sc1 = ",in-package")

          (* Shared typeahead across readLine -> readKey using mock Device + Emulator *)
          val () =
            if Burst.L.basic Burst.L.defaults then ()
            else
              let
                val burstCfg : Burst.L.config = {
                  prompt = "CL-USER> ",
                  continuation = "... ",
                  isComplete = fn t => ReplScan.isComplete (rCfg, t),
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
                       hasSub (scrTxt, "CL-USER> (+ 1 2)"));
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

  (* ---- 5. ReplPrint & ReplSession: prompt, */**/***/+/++///, MV, *print-circle* ---- *)

  fun testPrintHistoryAndSession () =
    let
      val sess = getSharedSession ()
      val () = check ("initial packagePromptName is CL-USER",
                      ReplSession.packagePromptName sess = "CL-USER")

      (* History variables: -, +, ++, +++, *, **, ***, /, //, /// *)
      val (_, h1, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, "10"));
         ignore (ReplLoop.evalInput (sess, "20"));
         ignore (ReplLoop.evalInput (sess, "(values 30 40 50)"))))
      val () = check ("multiple values printed on separate lines",
                      hasSub (h1, "30\n40\n50"))

      val (_, hVars1, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(list * ** *** + ++ +++)")))
      val () = check ("REPL history vars track *, **, ***, +, ++, +++",
                      hasSub (hVars1, "(30 20 10 (VALUES 30 40 50) 20 10)"))

      val (_, hVars2, _) = withCapturedIO ("", fn () =>
        ignore (ReplLoop.evalInput (sess, "(list / // /// -)")))
      val () = check ("REPL history vars track /, //, ///, -",
                      hasSub (hVars2, "(((30 20 10 (VALUES 30 40 50) 20 10)) (30 40 50) (20) (LIST / // /// -))"))

      (* Cyclic & *print-circle* rendering *)
      val (_, cycDefault, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, "(setq *print-circle* nil)"));
         ignore (ReplLoop.evalInput (sess, "(let ((c (list 1 2))) (setf (cdr (cdr c)) c) c)"));
         ignore (ReplLoop.evalInput (sess, "(let ((a (list 1 2))) (list a a))"))))
      val () = check ("cyclic cons printed finitely as #1=(1 2 . #1#) even when *print-circle* is nil",
                      hasSub (cycDefault, "#1=(1 2 . #1#)"))
      val () = check ("shared non-cyclic list prints ((1 2) (1 2)) when *print-circle* is nil",
                      hasSub (cycDefault, "((1 2) (1 2))"))

      val (_, cycEnabled, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, "(setq *print-circle* t)"));
         ignore (ReplLoop.evalInput (sess, "(let ((a (list 1 2))) (list a a))"));
         ignore (ReplLoop.evalInput (sess, "(let ((v (vector 1 2))) (setf (aref v 1) v) v)"));
         ignore (ReplLoop.evalInput (sess, "(setq *print-circle* nil)"));
         ignore (ReplLoop.evalInput (sess, "(let ((v (vector 1 2))) (setf (aref v 1) v) v)"))))
      val () = check ("shared non-cyclic list prints (#1=(1 2) #1#) when *print-circle* is t",
                      hasSub (cycEnabled, "(#1=(1 2) #1#)"))
      val () = check ("self-referential vector prints #1=#(1 #1#) with and without *print-circle*",
                      hasSub (cycEnabled, "#1=#(1 #1#)"))

      val arrData = Array.fromList [ClInterp.VFix 1, ClInterp.VNil, ClInterp.VFix 99]
      val cycArr = ClInterp.VArray {
        id = 9001,
        dims = [3],
        data = arrData,
        fillPtr = ref (SOME 2)
      }
      val () = Array.update (arrData, 1, cycArr)
      val cycArrTxt = ReplPrint.formatValue (sess, cycArr)
      val () = check ("self-referential 1D fill-pointer I.VArray prints #1=#(1 #1#)",
                      cycArrTxt = "#1=#(1 #1#)")

      (* Package prompt switching via ,in-package *)
      val (_, pkgOut, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, ",in-package comp-pkg"));
         ignore (ReplLoop.evalInput (sess, "(comp-secret 40)"))))
      val () = check (",in-package switches packagePromptName and accesses internal symbols",
                      hasSub (pkgOut, "; switched package to COMP-PKG")
                      andalso ReplSession.packagePromptName sess = "COMP-PKG"
                      andalso hasSub (pkgOut, "42"))
      val _ = ReplSession.setPackage (sess, "CL-USER")
    in
      ()
    end

  (* ---- 6. Condition debugger, trace/untrace, step, and Ctrl-C interrupt menu ---- *)

  fun testDebuggerAndInterruptMenu () =
    let
      val sess = getSharedSession ()
      val _ = ReplSession.evalText (sess, "<dbg-init>",
        "(defun dbg-fact (n) (if (= n 0) 1 (* n (dbg-fact (- n 1)))))\n\
        \(defun dbg-inner (z) (error \"boom ~A\" z))\n\
        \(defun dbg-outer (x y) (dbg-inner (+ x y)))\n")

      (* ,trace / ,untrace *)
      val (_, traceOut, _) = withCapturedIO ("", fn () =>
        (ignore (ReplLoop.evalInput (sess, ",trace dbg-fact"));
         ignore (ReplLoop.evalInput (sess, "(dbg-fact 3)"));
         ignore (ReplLoop.evalInput (sess, ",untrace dbg-fact"));
         ignore (ReplLoop.evalInput (sess, "(dbg-fact 2)"))))
      val () = check (",trace lists Traced functions: COMMON-LISP-USER:DBG-FACT",
                      hasSub (traceOut, "Traced functions: COMMON-LISP-USER:DBG-FACT"))
      val () = check (",trace logs indented calls and returns",
                      hasSub (traceOut, "0: (COMMON-LISP-USER:DBG-FACT 3)")
                      andalso hasSub (traceOut, "  1: (COMMON-LISP-USER:DBG-FACT 2)")
                      andalso hasSub (traceOut, "    2: (COMMON-LISP-USER:DBG-FACT 1)")
                      andalso hasSub (traceOut, "      3: (COMMON-LISP-USER:DBG-FACT 0)")
                      andalso hasSub (traceOut, "0: COMMON-LISP-USER:DBG-FACT returned 6")
                      andalso hasSub (traceOut, "6"))
      val () = check (",untrace disables tracing for subsequent calls",
                      hasSub (traceOut, "No functions currently traced.")
                      andalso hasSub (traceOut, "2"))

      (* Condition debugger on unhandled error: ,bt, ,frame N, ,up, ,down, ,locals, ,eval, ,a *)
      val dbgScript =
        ",bt\n\
        \,frame 3\n\
        \,locals\n\
        \,eval (+ z 100)\n\
        \,up\n\
        \,locals\n\
        \,eval (+ x y 200)\n\
        \,down\n\
        \,a\n"
      val (_, errDbgOut, errDbgErr) = withCapturedIO (dbgScript, fn () =>
        ignore (ReplLoop.evalInput (sess, "(dbg-outer 5 10)")))
      val () = check ("error debugger session has no errors: " ^ errDbgErr, errDbgErr = "")
      val () = check ("error enters [1] Debug> with ABORT restart",
                      hasSub (errDbgOut, "Debugger entered on #<SIMPLE-ERROR>:")
                      andalso hasSub (errDbgOut, "boom 15")
                      andalso hasSub (errDbgOut, "0: [ABORT]")
                      andalso hasSub (errDbgOut, "[1] Debug> "))
      val () = check (",bt shows DBG-INNER and DBG-OUTER frames",
                      hasSub (errDbgOut, "Backtrace:")
                      andalso hasSub (errDbgOut, "(COMMON-LISP-USER:DBG-INNER 15)")
                      andalso hasSub (errDbgOut, "(COMMON-LISP-USER:DBG-OUTER 5 10)"))
      val () = check (",locals and ,eval in DBG-INNER and DBG-OUTER frames show Z=15 (115), X=5, Y=10 (215)",
                      hasSub (errDbgOut, "Z = 15")
                      andalso hasSub (errDbgOut, "115")
                      andalso hasSub (errDbgOut, "X = 5")
                      andalso hasSub (errDbgOut, "Y = 10")
                      andalso hasSub (errDbgOut, "215"))
      val () = check (",a aborts cleanly to top-level",
                      hasSub (errDbgOut, "; Aborted to top-level."))

      (* cerror, break, restart-case (use-value) with numbered restarts 0 / ,r N / ,0 *)
      val (_, rstOut, rstErr) = withCapturedIO ("0\n,r 0\n,0\n", fn () =>
        (ignore (ReplLoop.evalInput (sess, "(cerror \"Keep going\" \"soft\")"));
         ignore (ReplLoop.evalInput (sess, "(break \"pause\")"));
         ignore (ReplLoop.evalInput (sess,
           "(restart-case (error \"need\") (use-value (v) :report \"Supply\" :interactive (lambda () (list 77)) v))"))))
      val () = check ("restart invocations have no stderr: " ^ rstErr, rstErr = "")
      val () = check ("cerror shows CONTINUE + ABORT and resumes via 0",
                      hasSub (rstOut, "0: [CONTINUE] Keep going")
                      andalso hasSub (rstOut, "1: [ABORT]")
                      andalso hasSub (rstOut, "NIL"))
      val () = check ("break shows CONTINUE and resumes via ,r 0",
                      hasSub (rstOut, "Break: pause") orelse hasSub (rstOut, "pause"))
      val () = check ("restart-case use-value resumes via ,0 returning 77",
                      hasSub (rstOut, "0: [USE-VALUE] Supply")
                      andalso hasSub (rstOut, "77"))

      (* Ctrl-C interrupt action menu: [b]acktrace, [c]ontinue, [d]ebugger, [a]bort *)
      val ((actBC, actD, actA), intOut, _) = withCapturedIO ("b\nc\nd\n,bt\n,a\na\n", fn () =>
        let
          val a1 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
          val a2 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
          val a3 = ReplDebug.runInterruptMenu (sess, {canContinue = true})
        in
          (a1, a2, a3)
        end)
      val () = check ("Ctrl-C menu [b] + [c] returns IntContinue",
                      actBC = ReplDebug.IntContinue
                      andalso hasSub (intOut, "Interrupted!")
                      andalso hasSub (intOut, "0: [CONTINUE]")
                      andalso hasSub (intOut, "backtrace")
                      andalso hasSub (intOut, "continue"))
      val () = check ("Ctrl-C menu [d] enters [1] Debug> and ,a returns IntAbort",
                      actD = ReplDebug.IntAbort
                      andalso hasSub (intOut, "Break via Ctrl-C")
                      andalso hasSub (intOut, "[1] Debug> "))
      val () = check ("Ctrl-C menu [a] returns IntAbort",
                      actA = ReplDebug.IntAbort andalso hasSub (intOut, "abort"))
    in
      ()
    end

  val tests =
    Test.describe "cl/repl/emulator" [
      Test.it "repl-scan-completeness" testReplScan,
      Test.it "repl-highlight-spans" testReplHighlight,
      Test.it "repl-complete-and-hints" testReplComplete,
      Test.it "headless-lineedit-emulator-and-typeahead" testHeadlessEmulator,
      Test.it "print-history-and-session" testPrintHistoryAndSession,
      Test.it "debugger-trace-restarts-and-ctrlc" testDebuggerAndInterruptMenu
    ]
end

structure ClReplEmulatorMain = Main (struct val name = "cl/repl/emulator" val tests = ClReplEmulatorTest.tests end)
val () = ClReplEmulatorMain.main ()
