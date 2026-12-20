(* libraries: test/unit *)
(* End-to-end scripted transcript test suite for the rscheme interactive REPL
   and Scheme debugger (docs/plans/language/scheme.md, D13, D14, M26-M28).

   Runs `bin/runevm --heap-limit 536870912 bin/rscheme.rbc ... --basic --no-init --no-history`
   across all five Scheme standards (`ieee`, `r4rs`, `r5rs`, `r6rs`, `r7rs-small`),
   `-i` preloading, `--ext=srfi-1` vs strict, `,language`, `,import`, `,expand`,
   `,expand1`, `,core`, `,load`, `,trace`/`,untrace`, `,break`/`,unbreak`,
   `[debug 1] > ` sub-REPL (`,bt`, `,locals`, `,up`, `,down`, `,frame`,
   `,step`, `,next`, `,finish`, `,continue`, `,abort`), `$1`/`$2` history,
   multiple values, cyclic printing, cross-prompt `call/cc`, XDG `init.scm`,
   and error recovery. *)
structure ScmReplTranscriptTest =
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

  fun findRschemeRbc () : string =
    case OS.Process.getEnv "RSCHEME_RBC" of
      SOME p => p
    | NONE =>
        if fileExists "bin/rscheme.rbc" then "bin/rscheme.rbc"
        else "bin/rscheme.rbc"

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

  fun baseRschemeArgs () : string list =
    let
      val base = ["--share", "share/rscheme"]
      val withSup =
        if dirExists "bin/rscheme.support.layer" then
          base @ ["--support", "bin/rscheme.support.layer"]
        else base
      val withEval =
        if dirExists "bin/rscheme.eval.layer" then
          withSup @ ["--eval-support", "bin/rscheme.eval.layer"]
        else withSup
      val withSnap =
        if dirExists "bin/rscheme.layer" then
          withEval @ ["--snapshot", "bin/rscheme.layer"]
        else withEval
    in
      withSnap @ ["--basic", "--no-history", "--color=never"]
    end

  val runSeq : int ref = ref 0

  fun runReplWithEnv (dir : string, envPrefix : string, extraArgs : string list, stdinText : string) : run_result =
    let
      val seq = !runSeq
      val () = runSeq := seq + 1
      val pfx = "sr" ^ Int.toString seq ^ "_"
      val inF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "in.txt"}
      val outF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "out.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "err.txt"}
      val () = writeFile (inF, stdinText)
      val vm = findRunevm ()
      val rbc = findRschemeRbc ()
      val allArgs = baseRschemeArgs () @ extraArgs
      val cmd =
        String.concatWith " "
          ([shellQuote vm, "--heap-limit", "536870912", shellQuote rbc] @ List.map shellQuote allArgs)
      val pfxEnv = if envPrefix = "" then "RSCHEME_STORE=" else "RSCHEME_STORE= " ^ envPrefix
      val full =
        pfxEnv ^ " timeout 60 " ^ cmd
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

  (* ---- 1. Dialects (--language=ieee|r4rs|r5rs|r6rs|r7rs-small) & ,language ---- *)

  fun testDialectsAndLanguageSwitch () =
    withTempDir ("scm_tr_lang", fn dir =>
      let
        (* IEEE 1178-1990 *)
        val rIeee = runRepl (dir, ["--language=ieee"],
          "(eq? 'Foo 'foo)\n\
          \#| block |# 1\n\
          \(define-syntax m (syntax-rules () ((m x) x)))\n\
          \,quit\n")
        val () = check ("ieee session exits 0", #ok rIeee)
        val () = check ("ieee prompt and case-folding #t",
                        has (#stdout rIeee, "[ieee] > $1 = #t"))
        val () = check ("ieee rejects #|...|# and define-syntax",
                        has (#stderr rIeee, "read error") andalso has (#stderr rIeee, "unbound identifier"))

        (* R4RS strict vs --ext=r4rs-macros *)
        val r4Strict = runRepl (dir, ["--language=r4rs"],
          "(define-syntax id (syntax-rules () ((id x) x)))\n\
          \(id 7)\n\
          \,quit\n")
        val () = check ("r4rs strict session exits 0", #ok r4Strict)
        val () = check ("r4rs strict prompt and rejects syntax-rules",
                        has (#stdout r4Strict, "[r4rs] > ")
                        andalso has (#stderr r4Strict, "unbound identifier"))

        val r4Mac = runRepl (dir, ["--language=r4rs", "--ext=r4rs-macros"],
          "(define-syntax id (syntax-rules () ((id x) x)))\n\
          \(id 77)\n\
          \,quit\n")
        val () = check ("r4rs --ext=r4rs-macros evaluates syntax-rules",
                        #ok r4Mac andalso has (#stdout r4Mac, "$1 = 77"))

        (* R5RS *)
        val r5 = runRepl (dir, ["--language=r5rs"],
          "(define-syntax sw (syntax-rules () ((sw a b) (- a b))))\n\
          \(sw 10 3)\n\
          \(eval '(+ 19 23) (scheme-report-environment 5))\n\
          \,quit\n")
        val () = check ("r5rs prompt, syntax-rules, eval",
                        #ok r5
                        andalso has (#stdout r5, "[r5rs] > ")
                        andalso has (#stdout r5, "$1 = 7")
                        andalso has (#stdout r5, "$2 = 42"))

        (* R6RS *)
        val r6 = runRepl (dir, ["--language=r6rs"],
          "(let ([bv #vu8(10 20 30)]) (bytevector-u8-ref bv 1))\n\
          \,import (rnrs lists (6))\n\
          \(find even? '(1 3 4 5))\n\
          \,import (scheme base)\n\
          \,quit\n")
        val () = check ("r6rs session exits 0", #ok r6)
        val () = check ("r6rs prompt, brackets, #vu8, ,import (rnrs lists (6))",
                        has (#stdout r6, "[r6rs] > $1 = 20")
                        andalso has (#stdout r6, ";; imported (rnrs lists (6))")
                        andalso has (#stdout r6, "$2 = 4"))
        val () = check ("r6rs rejects (scheme base) import",
                        has (#stderr r6, "rscheme:"))

        (* R7RS-small default & mid-session ,language switching preserving $1/$2 *)
        val rSwitch = runRepl (dir, [],
          "(+ 10 20)\n\
          \(values 30 40)\n\
          \,language r6rs\n\
          \(let ([x $1]) (+ x $2))\n\
          \,language r5rs\n\
          \(eval '(+ 1 2) (scheme-report-environment 5))\n\
          \,language r4rs\n\
          \(+ $3 1)\n\
          \,language ieee\n\
          \(eq? 'Bar 'bar)\n\
          \,language bogus\n\
          \,language\n\
          \,quit\n")
        val oSw = #stdout rSwitch
        val () = check ("mid-session ,language switching exits 0", #ok rSwitch)
        val () = check ("starts in r7rs-small with $1=30, $2=30, $3=40",
                        has (oSw, "[r7rs] > $1 = 30")
                        andalso has (oSw, "$2 = 30\n$3 = 40"))
        val () = check (",language r6rs switches prompt and preserves $1/$2",
                        has (oSw, ";; language: r6rs") andalso has (oSw, "[r6rs] > $4 = 60"))
        val () = check (",language r5rs and r4rs and ieee work mid-session",
                        has (oSw, ";; language: r5rs")
                        andalso has (oSw, "[r5rs] > $5 = 3")
                        andalso has (oSw, ";; language: r4rs")
                        andalso has (oSw, "[r4rs] > $6 = 41")
                        andalso has (oSw, ";; language: ieee")
                        andalso has (oSw, "[ieee] > $7 = #t"))
        val () = check ("invalid ,language reports error on stderr",
                        has (#stderr rSwitch, "unknown language: bogus"))
      in
        ()
      end)

  (* ---- 2. -i preload, --ext=srfi-1 vs strict, ,import, ,expand/,expand1/,core, ,load ---- *)

  fun testPreloadExtensionsAndCommands () =
    withTempDir ("scm_tr_cmd", fn dir =>
      let
        val preScm = OS.Path.joinDirFile {dir = dir, file = "preload.scm"}
        val loadScm = OS.Path.joinDirFile {dir = dir, file = "helper.scm"}
        val () = writeFile (preScm, "(define preloaded-base 30)\n")
        val () = writeFile (loadScm,
          "(define loaded-mul 6)\n\
          \(* loaded-mul 7)\n")

        (* -i with FILE and -e EXPR *)
        val rPre = runRepl (dir, [preScm, "-e", "(define preloaded-off 12)", "-i"],
          "(+ preloaded-base preloaded-off)\n\
          \,quit\n")
        val () = check ("-i with file and -e preloads bindings into live REPL",
                        #ok rPre andalso has (#stdout rPre, "$1 = 42"))

        (* --ext=srfi-1 vs strict *)
        val rStrict = runRepl (dir, [],
          "(cond-expand (srfi-1 'enabled) (else 'strict))\n\
          \,import (srfi 1)\n\
          \,quit\n")
        val () = check ("strict mode cond-expand returns strict",
                        #ok rStrict andalso has (#stdout rStrict, "$1 = strict"))
        val () = check ("strict mode rejects ,import (srfi 1)",
                        has (#stderr rStrict, "disabled in strict mode"))

        val rSrfi1 = runRepl (dir, ["--ext=srfi-1"],
          "(cond-expand (srfi-1 'enabled) (else 'strict))\n\
          \,ext +srfi-2\n\
          \,ext -srfi-1\n\
          \,ext none\n\
          \,quit\n")
        val oSrfi = #stdout rSrfi1
        val () = check ("--ext=srfi-1 advertises ext=srfi-1, enables srfi-1, and ,ext toggles",
                        #ok rSrfi1
                        andalso has (oSrfi, "ext=srfi-1")
                        andalso has (oSrfi, "$1 = enabled")
                        andalso has (oSrfi, "ext: srfi-1,srfi-2")
                        andalso has (oSrfi, "ext: srfi-2")
                        andalso has (oSrfi, "ext: none"))

        (* ,import, ,expand1, ,expand, ,core, ,load, ,stats, ,time, ,help *)
        val rCmds = runRepl (dir, [],
          "(define-syntax my-or (syntax-rules () ((my-or a b) (let ((t a)) (if t t b)))))\n\
          \,expand1 (my-or #f 42)\n\
          \,expand (my-or #f 42)\n\
          \,core (+ 1 2)\n\
          \,import (scheme write) (only (scheme char) char-upcase)\n\
          \(char-upcase #\\a)\n\
          \,load \"" ^ loadScm ^ "\"\n\
          \(+ loaded-mul 4)\n\
          \,time (+ 10 20)\n\
          \,stats\n\
          \,help\n\
          \,help expand\n\
          \,h nonexistent-topic\n\
          \,quit\n")
        val oCmd = #stdout rCmds
        val () = check ("commands session exits 0", #ok rCmds)
        val () = check (",expand1 and ,expand print expanded syntax",
                        has (oCmd, "(let ((t #f)) (if t t 42))"))
        val () = check (",core prints ScmCore IR",
                        has (oCmd, "(program () (prim \"+\""))
        val () = check (",import brings in (only (scheme char) char-upcase)",
                        has (oCmd, ";; imported (scheme write) (only (scheme char) char-upcase)")
                        andalso has (oCmd, "$1 = #\\A"))
        val () = check (",load evaluates helper.scm and preserves bindings",
                        has (oCmd, "$2 = 42")
                        andalso has (oCmd, ";; loaded " ^ loadScm)
                        andalso has (oCmd, "$3 = 10"))
        val () = check (",time prints steps and CPU/real timing",
                        has (oCmd, "$4 = 30") andalso has (oCmd, "steps,"))
        val () = check (",stats and ,help output info",
                        has (oCmd, ";; loaded libraries:")
                        andalso has (oCmd, "rscheme Interactive REPL Help")
                        andalso has (oCmd, ",expand EXPR"))
        val () = check ("B33 ,h <unknown> prints no help available",
                        has (oCmd, ";; no help available for 'nonexistent-topic'"))

        (* B33: --color=always works under --basic *)
        val rColor = runRepl (dir, ["--color=always"], "(+ 1 2)\n,quit\n")
        val () = check ("B33 --color=always emits ANSI under --basic",
                        #ok rColor andalso has (#stdout rColor, "\027["))

        (* XDG init.scm vs --no-init and -q quiet *)
        val xdgDir = OS.Path.joinDirFile {dir = dir, file = "xdg"}
        val xdgScm = OS.Path.joinDirFile {dir = xdgDir, file = "rscheme"}
        val initScm = OS.Path.joinDirFile {dir = xdgScm, file = "init.scm"}
        val () = OS.FileSys.mkDir xdgDir
        val () = OS.FileSys.mkDir xdgScm
        val () = writeFile (initScm, "(define from-init-scm 88)\n")
        val xdgEnv = "XDG_CONFIG_HOME=" ^ shellQuote xdgDir
        val rInitOn = runReplWithEnv (dir, xdgEnv, ["-q"], "from-init-scm\n,quit\n")
        val () = check ("XDG init.scm loads and -q suppresses prefix",
                        #ok rInitOn andalso #stdout rInitOn = "88\n")
        val rInitOff = runReplWithEnv (dir, xdgEnv, ["--no-init", "-q"], "from-init-scm\n,quit\n")
        val () = check ("--no-init skips XDG init.scm",
                        #ok rInitOff andalso has (#stderr rInitOff, "unbound identifier: from-init-scm"))
      in
        ()
      end)

  (* ---- 3. $1/$2 history, multi-line, cyclic print, cross-prompt call/cc, error recovery ---- *)

  fun testHistoryCallCCAndErrorRecovery () =
    withTempDir ("scm_tr_cc", fn dir =>
      let
        val r = runRepl (dir, [],
          "(let ((x 10))\n\
          \  (+ x 5))\n\
          \(values 10 20)\n\
          \(+ $1 $2 $3)\n\
          \(let ((c (list 1 2))) (set-cdr! (cdr c) c) c)\n\
          \(define saved-k #f)\n\
          \(+ 10 (call/cc (lambda (k) (set! saved-k k) 5)))\n\
          \(saved-k 32)\n\
          \(saved-k 90)\n\
          \#\\badchar\n\
          \)\n\
          \undefined-symbol-xyz\n\
          \,debug off\n\
          \(/ 1 0)\n\
          \(+ 40 2)\n\
          \,quit\n")
        val out = #stdout r
        val err = #stderr r
        val () = check ("history/callcc/error recovery exits 0", #ok r)
        val () = check ("multi-line S-expr evaluates to $1 = 15", has (out, "$1 = 15"))
        val () = check ("multiple values produce $2 = 10, $3 = 20 and reuse $4 = 45",
                        has (out, "$2 = 10\n$3 = 20") andalso has (out, "$4 = 45"))
        val () = check ("cyclic printing outputs $5 = #0=(1 2 . #0#)",
                        has (out, "$5 = #0=(1 2 . #0#)"))
        val () = check ("cross-prompt call/cc yields $6 = 15, $7 = 42, $8 = 100",
                        has (out, "$6 = 15") andalso has (out, "$7 = 42") andalso has (out, "$8 = 100"))
        val () = check ("read, syntax, and runtime errors reported cleanly",
                        has (err, "unknown character name")
                        andalso has (err, "unexpected closing parenthesis")
                        andalso has (err, "unbound identifier: undefined-symbol-xyz")
                        andalso has (err, "uncaught exception:"))
        val () = check ("REPL recovers after all errors and evaluates (+ 40 2) => $9 = 42",
                        has (out, "$9 = 42"))

        (* Clean EOF termination *)
        val rEof = runRepl (dir, [], "(+ 20 22)\n")
        val () = check ("clean EOF exits 0 after printing $1 = 42",
                        #ok rEof andalso has (#stdout rEof, "$1 = 42"))
      in
        ()
      end)

  (* ---- 4. Debugger transcript: ,trace, ,untrace, ,break, ,unbreak, ,bt, ,locals, ,step/,next/,finish/,continue/,abort ---- *)

  fun testDebuggerTranscript () =
    withTempDir ("scm_tr_dbg", fn dir =>
      let
        val r = runRepl (dir, [],
          "(define (fact n) (if (= n 0) 1 (* n (fact (- n 1)))))\n\
          \,trace fact\n\
          \(fact 3)\n\
          \,untrace fact\n\
          \(define (inner z) (+ z 1))\n\
          \(define (outer x) (let ((y (+ x 10))) (+ 1 (inner y))))\n\
          \,break outer\n\
          \(outer 5)\n\
          \,step\n\
          \,next\n\
          \,step\n\
          \,bt\n\
          \,locals\n\
          \,up\n\
          \,locals\n\
          \(+ x 200)\n\
          \,down\n\
          \,finish\n\
          \,continue\n\
          \,unbreak\n\
          \(define (tloop n) (if (= n 0) (inner 99) (tloop (- n 1))))\n\
          \,break inner\n\
          \(tloop 75)\n\
          \,bt\n\
          \,abort\n\
          \,unbreak\n\
          \(+ 1 2)\n\
          \,quit\n")
        val out = #stdout r
        val () = check ("debugger transcript exits 0", #ok r)
        val () = check (",trace logs recursive calls and returns",
                        has (out, "Traced procedures: fact")
                        andalso has (out, "[trace] -> (fact 3)")
                        andalso has (out, "[trace] <- 6")
                        andalso has (out, "$1 = 6"))
        val () = check (",break outer enters [debug 1] > and steps into inner",
                        has (out, "Breakpoint hit: (outer 5)")
                        andalso has (out, "[debug 1] > ")
                        andalso has (out, "Stepped to call: (inner 15)"))
        val () = check (",bt, ,locals, ,up, ,down, frame eval, ,finish, ,continue work",
                        has (out, "*#0  (inner 15)")
                        andalso has (out, "#1  (outer 5)")
                        andalso has (out, "z = 15")
                        andalso has (out, "x = 5")
                        andalso has (out, "y = 15")
                        andalso has (out, "205")
                        andalso has (out, "Finished (inner 15) => 16")
                        andalso has (out, "$3 = 17"))
        val () = check ("tloop 75 + ,bt verifies 64-entry bounded tail-call ring and ,abort recovers",
                        has (out, "Breakpoint hit: (inner 99)")
                        andalso has (out, "t#0  (inner, argc=1)")
                        andalso has (out, "t#63  (tloop, argc=1)")
                        andalso not (has (out, "t#64"))
                        andalso has (out, ";; aborted")
                        andalso has (out, "$4 = 3"))
      in
        ()
      end)

  val tests =
    Test.describe "scm/repl/transcript" [
      Test.it "dialects-and-language-switch" testDialectsAndLanguageSwitch,
      Test.it "preload-extensions-and-commands" testPreloadExtensionsAndCommands,
      Test.it "history-callcc-and-error-recovery" testHistoryCallCCAndErrorRecovery,
      Test.it "debugger-transcript" testDebuggerTranscript
    ]
end

structure ScmReplTranscriptMain = Main (struct val name = "scm/repl/transcript" val tests = ScmReplTranscriptTest.tests end)
val () = ScmReplTranscriptMain.main ()
