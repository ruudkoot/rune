(* libraries: test/unit *)
(* End-to-end scripted transcript test suite for the rlisp interactive REPL
   and Condition Debugger (docs/plans/language/lisp.md, D13, D15, M29-M31).

   Runs `bin/runevm --heap-limit 536870912 bin/rlisp.rbc ... --basic --no-init --no-history`
   plus isolated `XDG_CONFIG_HOME`/`XDG_STATE_HOME` init tests, covering:
   - `--language=ansi` strictness vs `--ext=` / `--extensions=modern`
   - `-i` preloading with `FILE.lisp` and `-e EXPR`
   - `,in-package`, `,macroexpand`, `,me1`, `,core`, `,load`, `,compile-file` (`.rlf`)
   - `,describe`, `,apropos`, `,time`, `,stats`, `,features`, `,help`
   - `*`/`**`/`***`/`+`/`++`/`+++`/`/`/`//`/`///`/`-`, multiple values, `*print-circle*`
   - Condition debugger (`error`, `cerror`, `break`, `restart-case` `use-value`),
     numbered restarts (`0`, `,r N`, `,0`), `,bt`, `,up`, `,down`, `,frame N`,
     `,locals`, `,eval FORM` in frame, `trace`/`untrace`, `step` (`s`/`n`/`c`/`q`)
   - Error recovery and clean `,quit` / EOF termination. *)
structure ClReplTranscriptTest =
struct
  val check = Expect.that

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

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

  fun has (hay : string, needle : string) : bool =
    String.isSubstring needle hay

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

  fun withTempDir (tag : string, f : string -> 'a) : 'a =
    let val dir = mkTempDir tag in
      (f dir before rmTree dir)
      handle e => (rmTree dir; raise e)
    end

  fun findRlispRbc () : string =
    case OS.Process.getEnv "RLISP_RBC" of
      SOME p => p
    | NONE => "bin/rlisp.rbc"

  fun findRunevm () : string =
    if fileExists "bin/runevm" then "bin/runevm" else "runevm"

  fun exitCodeOf (st : OS.Process.status) : int =
    case Posix.Process.fromStatus st of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)

  type run_result = {
    code : int,
    ok : bool,
    stdout : string,
    stderr : string
  }

  fun baseRlispArgs () : string list =
    let
      val base = ["--share", "share/rlisp"]
      val withSup =
        if dirExists "bin/rlisp.support.layer" then
          base @ ["--support", "bin/rlisp.support.layer"]
        else base
      val withEval =
        if dirExists "bin/rlisp.eval.layer" then
          withSup @ ["--eval-support", "bin/rlisp.eval.layer"]
        else withSup
      val withStdlib =
        if dirExists "bin/rlisp.stdlib.layer" then
          withEval @ ["--stdlib", "bin/rlisp.stdlib.layer"]
        else withEval
      val withSnap =
        if dirExists "bin/rlisp.layer" then
          withStdlib @ ["--snapshot", "bin/rlisp.layer"]
        else withStdlib
    in
      withSnap @ ["--basic", "--no-history", "--color=never"]
    end

  val runSeq : int ref = ref 0

  fun runReplWithEnv (dir : string, envPrefix : string, extraArgs : string list, stdinText : string) : run_result =
    let
      val seq = !runSeq
      val () = runSeq := seq + 1
      val pfx = "clr" ^ Int.toString seq ^ "_"
      val inF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "in.txt"}
      val outF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "out.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "err.txt"}
      val () = writeFile (inF, stdinText)
      val vm = findRunevm ()
      val rbc = findRlispRbc ()
      val allArgs = baseRlispArgs () @ extraArgs
      val cmd =
        String.concatWith " "
          ([shellQuote vm, "--heap-limit", "536870912", shellQuote rbc] @ List.map shellQuote allArgs)
      val pfxEnv = if envPrefix = "" then "RLISP_STORE=" else "RLISP_STORE= " ^ envPrefix
      val full =
        pfxEnv ^ " timeout 180 " ^ cmd
        ^ " < " ^ shellQuote inF
        ^ " > " ^ shellQuote outF
        ^ " 2> " ^ shellQuote errF
      val st = OS.Process.system full
      val code = exitCodeOf st
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
    in
      {code = code, ok = code = 0, stdout = outS, stderr = errS}
    end

  fun runRepl (dir : string, extraArgs : string list, stdinText : string) : run_result =
    runReplWithEnv (dir, "", "--no-init" :: extraArgs, stdinText)

  (* ---- 1. Core commands, strict ANSI, history/circle, and full Condition Debugger ---- *)

  fun testCoreCommandsAndDebugger () =
    withTempDir ("cl_tr_core", fn dir =>
      let
        val helperLisp = OS.Path.joinDirFile {dir = dir, file = "helper.lisp"}
        val () = writeFile (helperLisp,
          "(defvar *loaded-val* 6)\n\
          \(* *loaded-val* 7)\n")

        val script =
          "(list (not (null (member :ansi-cl *features*))) (member :rlisp-mop *features*) (find-package :mop))\n"
          ^ "10\n"
          ^ "20\n"
          ^ "(values 30 40)\n"
          ^ "(list * ** *** + ++ +++)\n"
          ^ "(list / // /// -)\n"
          ^ "(let ((x 20))\n  (+ x 22))\n"
          ^ "(setq *print-circle* t)\n"
          ^ "(let ((a (list 1 2))) (list a a))\n"
          ^ "(let ((c (list 1 2))) (setf (cdr (cdr c)) c) c)\n"
          ^ "(setq *print-circle* nil)\n"
          ^ "(defpackage :demo (:use :cl) (:export #:demo-fn))\n"
          ^ ",in-package demo\n"
          ^ "(defun demo-fn (n) (* n 2))\n"
          ^ "(demo-fn 21)\n"
          ^ ",in-package cl-user\n"
          ^ "(defmacro my-when (p &body b) `(if ,p (progn ,@b)))\n"
          ^ "(defmacro wrap-when (p &body b) `(my-when ,p ,@b))\n"
          ^ ",me1 (wrap-when t 9)\n"
          ^ ",macroexpand (wrap-when t 9)\n"
          ^ ",core (+ 1 2)\n"
          ^ ",load \"" ^ helperLisp ^ "\"\n"
          ^ "(+ *loaded-val* 4)\n"
          ^ ",describe 42\n"
          ^ ",apropos \"demo-fn\" demo\n"
          ^ ",time (+ 10 20)\n"
          ^ ",stats\n"
          ^ ",features\n"
          ^ ",help\n"
          ^ ",help macroexpand\n"
          ^ "(defun fact (n) (if (= n 0) 1 (* n (fact (- n 1)))))\n"
          ^ ",trace fact\n"
          ^ "(fact 2)\n"
          ^ ",untrace fact\n"
          ^ "(defun step-fn (x) (+ x 1))\n"
          ^ ",step (+ (step-fn 1) (step-fn 2))\n"
          ^ "s\n"
          ^ "n\n"
          ^ "c\n"
          ^ ",step (+ (step-fn 1) (step-fn 2))\n"
          ^ "q\n"
          ^ "(defun dbg-inner (z) (error \"boom ~A\" z))\n"
          ^ "(defun dbg-outer (x y) (dbg-inner (+ x y)))\n"
          ^ "(dbg-outer 5 10)\n"
          ^ ",bt\n"
          ^ ",frame 3\n"
          ^ ",locals\n"
          ^ ",eval (+ z 100)\n"
          ^ ",up\n"
          ^ ",locals\n"
          ^ ",eval (+ x y 200)\n"
          ^ ",down\n"
          ^ ",a\n"
          ^ "(cerror \"Keep going\" \"soft error\")\n"
          ^ ",restarts\n"
          ^ "0\n"
          ^ "(break \"pause here\")\n"
          ^ ",r 0\n"
          ^ "(restart-case (error \"need val\") (use-value (v) :report \"Supply\" :interactive (lambda () (list 77)) v))\n"
          ^ ",0\n"
          ^ "#\\nonexistentchar\n"
          ^ ")\n"
          ^ "undefined-symbol-xyz\n"
          ^ ",a\n"
          ^ "(/ 1 0)\n"
          ^ ",a\n"
          ^ "(+ 40 2)\n"
          ^ ",quit\n"

        val r = runRepl (dir, ["--language=ansi"], script)
        val out = #stdout r
        val err = #stderr r
      in
        check ("core transcript exits 0", #ok r);
        check ("--language=ansi banner and prompt",
               has (out, "rlisp ") andalso has (out, "(ansi)") andalso has (out, "CL-USER> "));
        check ("--language=ansi enables :ANSI-CL and disables :MOP",
               has (out, "(T NIL NIL)"));
        check ("multiple values and REPL history vars *,**,***,+,++,+++,/,//,///,-",
               has (out, "30\n40")
               andalso has (out, "(30 20 10 (VALUES 30 40) 20 10)")
               andalso has (out, "(((30 20 10 (VALUES 30 40) 20 10)) (30 40) (20) (LIST / // /// -))"));
        check ("multi-line S-expr evaluates to 42", has (out, "CL-USER> 42"));
        check ("*print-circle* renders shared and cyclic structure with #1=/#1#",
               has (out, "(#1=(1 2) #1#)") andalso has (out, "#1=(1 2 . #1#)"));
        check (",in-package switches prompt to DEMO> and back to CL-USER>",
               has (out, "; switched package to DEMO")
               andalso has (out, "DEMO> DEMO-FN\nDEMO> 42")
               andalso has (out, "; switched package to CL-USER"));
        check (",me1 and ,macroexpand show single and full expansion",
               has (out, "(MY-WHEN T 9)")
               andalso has (out, "(IF T (PROGN 9))"));
        check (",core prints ClCore program",
               has (out, "(cl-program \"COMMON-LISP-USER\"") andalso has (out, "(prim \"+\""));
        check (",load evaluates helper.lisp and preserves *loaded-val*",
               has (out, "42\n; loaded " ^ helperLisp) andalso has (out, "CL-USER> 10\n"));
        check (",describe, ,apropos, ,time, ,stats, ,features, ,help work",
               has (out, "42 is an instance of FIXNUM")
               andalso has (out, "DEMO:DEMO-FN (fbound)")
               andalso has (out, "steps,")
               andalso has (out, "; language: ansi")
               andalso has (out, "; extensions: none")
               andalso has (out, ":ANSI-CL")
               andalso has (out, "rlisp Interactive REPL Help")
               andalso has (out, ",macroexpand FORM"));
        check (",trace and ,untrace log recursive calls and returns",
               has (out, "Traced functions: COMMON-LISP-USER:FACT")
               andalso has (out, "0: (COMMON-LISP-USER:FACT 2)")
               andalso has (out, "0: COMMON-LISP-USER:FACT returned 2"));
        check (",step supports s/n/c and q abort",
               has (out, "STEP> ")
               andalso has (out, "[step] (s/n/c/q/bt/locals/?): step")
               andalso has (out, "next")
               andalso has (out, "continue")
               andalso has (out, "abort")
               andalso has (err, "; COMMON-LISP:SIMPLE-ERROR: Execution aborted by debugger step"));
        check ("Condition debugger handles error, ,bt, ,frame, ,locals, ,up/,down, ,eval, ,a",
               has (out, "Debugger entered on #<SIMPLE-ERROR>:")
               andalso has (out, "boom 15")
               andalso has (out, "[1] Debug> ")
               andalso has (out, "(COMMON-LISP-USER:DBG-INNER 15)")
               andalso has (out, "(COMMON-LISP-USER:DBG-OUTER 5 10)")
               andalso has (out, "Z = 15")
               andalso has (out, "115")
               andalso has (out, "X = 5")
               andalso has (out, "Y = 10")
               andalso has (out, "215")
               andalso has (out, "; Aborted to top-level."));
        check ("Condition debugger invokes cerror, break, and restart-case use-value restarts",
               has (out, "0: [CONTINUE] Keep going")
               andalso has (out, "0: [CONTINUE] Return from BREAK.")
               andalso has (out, "0: [USE-VALUE] Supply")
               andalso has (out, "[1] Debug> 77\n"));
        check ("Read, syntax, unbound, and division-by-zero errors recover cleanly",
               has (err, "rlisp:")
               andalso has (out, "COMMON-LISP:UNBOUND-VARIABLE")
               andalso has (out, "COMMON-LISP:DIVISION-BY-ZERO")
               andalso has (out, "CL-USER> 42\n"))
      end)

  (* ---- 2. -i preload, --ext= / --extensions=modern, ,compile-file, and clean EOF ---- *)

  fun testPreloadExtensionsAndCompileFile () =
    withTempDir ("cl_tr_ext", fn dir =>
      let
        val preLisp = OS.Path.joinDirFile {dir = dir, file = "preload.lisp"}
        val compLisp = OS.Path.joinDirFile {dir = dir, file = "comp_mod.lisp"}
        val compRlf = OS.Path.joinDirFile {dir = dir, file = "comp_mod.rlf"}
        val () = writeFile (preLisp, "(defvar *preloaded-base* 30)\n")
        val () = writeFile (compLisp, "(defun compiled-add10 (x) (+ x 10))\n")

        (* -i preload + -e + ,compile-file + clean EOF exit *)
        val rPre = runRepl (dir, [preLisp, "-e", "(defvar *preloaded-off* 12)", "-i"],
          "(+ *preloaded-base* *preloaded-off*)\n\
          \,compile-file \"" ^ compLisp ^ "\" \"" ^ compRlf ^ "\"\n")
        val () = check ("-i preload with file and -e + ,compile-file + clean EOF exits 0",
                        #ok rPre
                        andalso has (#stdout rPre, "42")
                        andalso fileExists compRlf
                        andalso String.size (readFile compRlf) > 16
                        andalso has (#stdout rPre, "; wrote " ^ compRlf))

        (* --extensions=modern enables MOP, CLOSER-MOP, OS, Gray streams, PLN, extensible-sequences *)
        val rMod = runRepl (dir, ["--extensions=modern"],
          "(list (not (null (member :rlisp-mop *features*))) (not (null (member :closer-mop *features*))) (not (null (find-package :mop))))\n\
          \,ext\n\
          \,quit\n")
        val () = check ("--extensions=modern enables MOP and advertises ext=",
                        #ok rMod
                        andalso has (#stdout rMod, "ext=extensible-sequences,gray-streams,mop,os,pln")
                        andalso has (#stdout rMod, "CL-USER> (T T T)")
                        andalso has (#stdout rMod, "; extensions: extensible-sequences,gray-streams,mop,os,pln"))

        (* B33: --extensions=none resets --extensions=modern; ,h <unknown> prints message; --basic --color=always emits ANSI *)
        val rExtReset = runRepl (dir, ["--extensions=modern", "--extensions=none"],
          "(null (member :rlisp-mop *features*))\n\
          \,ext\n\
          \,h no-such-topic-xyz\n\
          \,quit\n")
        val () = check ("B33 --extensions=none resets and ,h unknown prints message",
                        #ok rExtReset
                        andalso has (#stdout rExtReset, "CL-USER> T")
                        andalso has (#stdout rExtReset, "; extensions: none")
                        andalso has (#stdout rExtReset, "; no help available for 'no-such-topic-xyz'"))

        val rColorBasic = runRepl (dir, ["--color=always", "-q"], "\"hello\"\n,quit\n")
        val () = check ("B33 --basic --color=always retains ANSI color sequences",
                        #ok rColorBasic andalso has (#stdout rColorBasic, "\027["))

        (* B11 & B53: +/++ distinct cons IDs (not EQ/EQUAL) and large list cycle printing *)
        val rConsAndCycle = runRepl (dir, [],
          "(list 1 2)\n\
          \(list 3 4)\n\
          \(list (eq + ++) (equal + ++) (eq / //))\n\
          \(let ((*print-circle* t)) (make-list 300 :initial-element 1))\n\
          \,quit\n")
        val () = check ("B11 distinct +/++/ cons IDs and B53 large list print",
                        #ok rConsAndCycle
                        andalso has (#stdout rConsAndCycle, "CL-USER> (NIL NIL NIL)")
                        andalso has (#stdout rConsAndCycle, "(1\n 1\n 1"))
      in
        ()
      end)

  (* ---- 3. XDG_CONFIG_HOME init.lisp, --no-init, -q, and --history ---- *)

  fun testXdgInitAndHistoryFlag () =
    withTempDir ("cl_tr_xdg", fn dir =>
      let
        val xdgCfg = OS.Path.joinDirFile {dir = dir, file = "xdg_cfg"}
        val xdgState = OS.Path.joinDirFile {dir = dir, file = "xdg_state"}
        val cfgRlisp = OS.Path.joinDirFile {dir = xdgCfg, file = "rlisp"}
        val initLisp = OS.Path.joinDirFile {dir = cfgRlisp, file = "init.lisp"}
        val () = OS.FileSys.mkDir xdgCfg
        val () = OS.FileSys.mkDir xdgState
        val () = OS.FileSys.mkDir cfgRlisp
        val () = writeFile (initLisp, "(defvar *from-init-lisp* 88)\n")

        val xdgEnv =
          "XDG_CONFIG_HOME=" ^ shellQuote xdgCfg
          ^ " XDG_STATE_HOME=" ^ shellQuote xdgState
        val rInitOn = runReplWithEnv (dir, xdgEnv, ["-q"], "*from-init-lisp*\n,quit\n")
        val () = check ("XDG init.lisp loads and -q suppresses prefix",
                        #ok rInitOn andalso #stdout rInitOn = "88\n")

        val rInitOff = runReplWithEnv (dir, xdgEnv, ["--no-init", "-q"], "*from-init-lisp*\n,a\n,quit\n")
        val () = check ("--no-init skips XDG init.lisp",
                        #ok rInitOff andalso has (#stdout rInitOff, "UNBOUND-VARIABLE"))
      in
        ()
      end)

  val tests =
    Test.describe "cl/repl/transcript" [
      Test.it "core-commands-and-debugger" testCoreCommandsAndDebugger,
      Test.it "preload-extensions-and-compile-file" testPreloadExtensionsAndCompileFile,
      Test.it "xdg-init-and-history-flag" testXdgInitAndHistoryFlag
    ]
end

structure ClReplTranscriptMain = Main (struct val name = "cl/repl/transcript" val tests = ClReplTranscriptTest.tests end)
val () = ClReplTranscriptMain.main ()
