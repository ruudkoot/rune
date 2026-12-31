(* libraries: test/unit *)
(* Unit and end-to-end CLI tests for Milestone M9:
   `rscheme` CLI driver (`ScmOptions`, `ScmUnits`, `ScmDriver`, `ScmMain`,
   `bin/rscheme`, `bin/rscheme.support.layer`)
   (docs/plans/language/scheme.md, M9). *)
structure ScmDriverTest =
struct
  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"
  val rschemeComp = "env -u GC_STRESS bin/rscheme"

  val tempDirs : string list ref = ref []

  fun rmrf path =
    if OS.FileSys.isDir path handle OS.SysErr _ => false then
      let val ds = OS.FileSys.openDir path in
        (let
           fun loop () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME "." => loop ()
             | SOME ".." => loop ()
             | SOME name => (rmrf (path ^ "/" ^ name); loop ())
         in
           loop ()
         end
         handle e => (OS.FileSys.closeDir ds; raise e));
        OS.FileSys.closeDir ds;
        OS.FileSys.remove path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun cleanupTempDirs () : unit =
    (List.app rmrf (!tempDirs); tempDirs := [])

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = base ^ "/" ^ prefix ^ "_" ^ ms ^ "_" ^ Int.toString n in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun readAll (path : string) : string =
    let val ins = TextIO.openIn path in
      TextIO.inputAll ins before TextIO.closeIn ins
    end handle IO.Io _ => ""

  fun writeFile (path : string, text : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun runCaptureWithStdin (stdinOpt : string option, cmd : string) : bool * string =
    let
      val dir = mkTempDir "scm_drv_cmd"
      val outFile = dir ^ "/out.txt"
      val inRedir =
        case stdinOpt of
          SOME txt =>
            let val inFile = dir ^ "/in.txt" in
              writeFile (inFile, txt);
              " <" ^ shellQuote inFile
            end
        | NONE => " </dev/null"
      val st = OS.Process.system (cmd ^ inRedir ^ " >" ^ shellQuote outFile ^ " 2>&1")
      val out = readAll outFile
    in
      (OS.Process.isSuccess st, out)
    end

  fun runCmd (cmd : string) : bool * string =
    runCaptureWithStdin (NONE, cmd)

  fun needCmd (label : string, cmd : string) : string =
    let val (ok, out) = runCmd cmd in
      if ok then out
      else Expect.fail (label ^ " failed (" ^ cmd ^ "): " ^ out)
    end

  fun trimTrailingNl (s : string) : string =
    if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"\n" then
      String.substring (s, 0, String.size s - 1)
    else s

  (* ---- 1. Administrative CLI flags ---- *)

  fun testAdminFlags () : unit =
    let
      val helpOut = needCmd ("--help", "timeout 60 " ^ rschemeComp ^ " --help")
      val () = check ("--help mentions usage", String.isSubstring "usage: rscheme" helpOut)
      val () = check ("--help mentions --language", String.isSubstring "--language" helpOut)
      val () = check ("--help mentions --phasing", String.isSubstring "--phasing" helpOut)
      val () = check ("--help mentions --target", String.isSubstring "--target" helpOut)
      val () = check ("--help mentions --stdlib", String.isSubstring "--stdlib" helpOut)
      val () = check ("--help mentions --no-stdlib", String.isSubstring "--no-stdlib" helpOut)
      val () = check ("--help mentions --emit-stdlib", String.isSubstring "--emit-stdlib" helpOut)

      val verOut = needCmd ("--version", "timeout 60 " ^ rschemeComp ^ " --version")
      val () = check ("--version prefix", String.isPrefix "rscheme " verOut)
      val () = check ("--version mentions identity", String.isSubstring "(identity " verOut)

      val idOut = trimTrailingNl (needCmd ("--identity", "timeout 60 " ^ rschemeComp ^ " --identity"))
      val () = check ("--identity 32 hex chars",
        String.size idOut = 32 andalso CharVector.all Char.isHexDigit idOut)
    in
      ()
    end

  (* ---- 2. -e execution on ScmInterp ---- *)

  fun testInterpEval () : unit =
    let
      val r1 = needCmd ("-e (+ 1 2)", "timeout 60 " ^ rschemeComp ^ " -e '(+ 1 2)'")
      val () = Expect.eq (fn s => s) ("(+ 1 2)", "3\n", fn () => r1)

      val r2 = needCmd ("-e display", "timeout 60 " ^ rschemeComp ^ " -e '(display (+ 10 32))'")
      val () = Expect.eq (fn s => s) ("display 42", "42", fn () => r2)

      val r3 = needCmd ("-e display+write+newline",
        "timeout 60 " ^ rschemeComp ^ " -e '(begin (display \"hello \") (write (list 1 2)) (newline))'")
      val () = Expect.eq (fn s => s) ("display+write+newline", "hello (1 2)\n", fn () => r3)

      val r4 = needCmd ("-e letrec* fact",
        "timeout 60 " ^ rschemeComp ^ " -e '(letrec* ((fact (lambda (n) (if (= n 0) 1 (* n (fact (- n 1))))))) (fact 6))'")
      val () = Expect.eq (fn s => s) ("fact 6", "720\n", fn () => r4)

      val r5 = needCmd ("-e call/cc",
        "timeout 60 " ^ rschemeComp ^ " -e '(call/cc (lambda (k) (+ 1 (k 42))))'")
      val () = Expect.eq (fn s => s) ("call/cc", "42\n", fn () => r5)

      val r6 = needCmd ("-e map",
        "timeout 60 " ^ rschemeComp ^ " -e '(map (lambda (x) (* x x)) (list 1 2 3 4))'")
      val () = Expect.eq (fn s => s) ("map", "(1 4 9 16)\n", fn () => r6)
    in
      ()
    end

  (* ---- 3. Multi-standard --language, --phasing & --ext ---- *)

  fun testStandardsAndExt () : unit =
    let
      (* IEEE 1178-1990: case-folding, rejects block comments *)
      val rIeee = needCmd ("ieee", "timeout 60 " ^ rschemeComp ^ " --language=ieee -e '(eq? (quote Foo) (quote foo))'")
      val () = Expect.eq (fn s => s) ("ieee case-fold", "#t\n", fn () => rIeee)
      val (okIeeeCmt, _) = runCmd ("timeout 60 " ^ rschemeComp ^ " --language=ieee -e '#| cmt |# 1'")
      val () = check ("ieee rejects #|...|#", not okIeeeCmt)

      (* R4RS: syntax-rules gated behind --ext=r4rs-macros *)
      val r4MacSrc = "'(let () (define-syntax id (syntax-rules () ((id x) x))) (id 77))'"
      val (okR4Plain, _) = runCmd ("timeout 60 " ^ rschemeComp ^ " --language=r4rs -e " ^ r4MacSrc)
      val () = check ("r4rs rejects syntax-rules by default", not okR4Plain)
      val r4MacOut = needCmd ("r4rs-macros",
        "timeout 60 " ^ rschemeComp ^ " --language=r4rs --ext=r4rs-macros -e " ^ r4MacSrc)
      val () = Expect.eq (fn s => s) ("r4rs with --ext=r4rs-macros", "77\n", fn () => r4MacOut)

      (* R5RS *)
      val r5Out = needCmd ("r5rs",
        "timeout 60 " ^ rschemeComp ^ " --language=r5rs -e '(let () (define-syntax sw (syntax-rules () ((sw a b) (- a b)))) (sw 10 3))'")
      val () = Expect.eq (fn s => s) ("r5rs syntax-rules", "7\n", fn () => r5Out)

      (* R6RS: brackets, #vu8(...), syntax-case *)
      val r6Out1 = needCmd ("r6rs bv",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs -e '(let ([v #vu8(10 20 30)]) (bytevector-u8-ref v 1))'")
      val () = Expect.eq (fn s => s) ("r6rs brackets + #vu8", "20\n", fn () => r6Out1)

      val r6MacSrc =
        "'(let () (define-syntax add1 (lambda (stx) (syntax-case stx () ((_ e) (quasisyntax (+ (unsyntax (syntax e)) 1)))))) (add1 41))'"
      val r6Out2 = needCmd ("r6rs syntax-case",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs -e " ^ r6MacSrc)
      val () = Expect.eq (fn s => s) ("r6rs syntax-case", "42\n", fn () => r6Out2)

      (* R6RS phasing flag accepted *)
      val r6Imp = needCmd ("r6rs implicit",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs --phasing=implicit -e " ^ r6MacSrc)
      val () = Expect.eq (fn s => s) ("r6rs --phasing=implicit", "42\n", fn () => r6Imp)

      (* R7RS-small default: #u8(...), |...| escaped symbol, datum labels *)
      val r7Out = needCmd ("r7rs-small",
        "timeout 60 " ^ rschemeComp ^ " --language=r7rs-small -e '(list (bytevector-u8-ref #u8(5 6 7) 2) (symbol->string (quote |a b|)) (car (quote #0=(9 . #0#))))'")
      val () = Expect.eq (fn s => s) ("r7rs-small features", "(7 \"a b\" 9)\n", fn () => r7Out)
    in
      ()
    end

  (* ---- 4. Compilation to .rbc (registers & stack) ---- *)

  fun testBytecodeCompilation () : unit =
    let
      val dir = mkTempDir "scm_drv_rbc"
      val dispReg = dir ^ "/disp_reg.rbc"
      val dispStk = dir ^ "/disp_stk.rbc"
      val exprReg = dir ^ "/expr_reg.rbc"

      val _ = needCmd ("compile display reg",
        "timeout 120 " ^ rschemeComp ^ " -e '(display (+ 10 32))' -o " ^ shellQuote dispReg)
      val outReg = needCmd ("run display reg",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote dispReg)
      val () = Expect.eq (fn s => s) ("runevm display 42", "42", fn () => outReg)

      val _ = needCmd ("compile display stack",
        "timeout 120 " ^ rschemeComp ^ " --target=stack -e '(display (+ 10 32))' -o " ^ shellQuote dispStk)
      val outStk = needCmd ("run display stack",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote dispStk)
      val () = Expect.eq (fn s => s) ("runevm-stack display 42", "42", fn () => outStk)

      val _ = needCmd ("compile -e expr reg",
        "timeout 120 " ^ rschemeComp ^ " -e '(+ 1 2)' -o " ^ shellQuote exprReg)
      val outExpr = needCmd ("run -e expr reg",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote exprReg)
      val () = Expect.eq (fn s => s) ("runevm (+ 1 2)", "3", fn () => outExpr)

      val exprNoStd = dir ^ "/expr_nostd.rbc"
      val _ = needCmd ("compile -e expr --no-stdlib",
        "timeout 120 " ^ rschemeComp ^ " --no-stdlib -e '(+ 1 2)' -o " ^ shellQuote exprNoStd)
      val outNoStd = needCmd ("run -e expr --no-stdlib",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote exprNoStd)
      val () = Expect.eq (fn s => s) ("runevm --no-stdlib (+ 1 2)", "3", fn () => outNoStd)

      (* Full Scheme source file across ScmInterp, -O0/-O2 registers, and stack *)
      val scmFile = dir ^ "/prog.scm"
      val () = writeFile (scmFile,
        "(define (fib n)\n\
        \  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))\n\
        \(define xs (map (lambda (x) (* x 2)) (list 1 2 3 4)))\n\
        \(display (fib 10))\n\
        \(display \" \")\n\
        \(write xs)\n\
        \(display \" \")\n\
        \(display (call-with-values (lambda () (values 7 8)) +))\n\
        \(newline)\n")
      val interpOut = needCmd ("interp prog.scm",
        "timeout 60 " ^ rschemeComp ^ " " ^ shellQuote scmFile)
      val () = Expect.eq (fn s => s) ("interp prog.scm", "55 (2 4 6 8) 15\n", fn () => interpOut)

      val progRegO2 = dir ^ "/prog_reg_o2.rbc"
      val progRegO0 = dir ^ "/prog_reg_o0.rbc"
      val progStkO2 = dir ^ "/prog_stk_o2.rbc"
      val _ = needCmd ("compile prog -O2 reg",
        "timeout 120 " ^ rschemeComp ^ " -O2 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote progRegO2)
      val _ = needCmd ("compile prog -O0 reg",
        "timeout 120 " ^ rschemeComp ^ " -O0 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote progRegO0)
      val _ = needCmd ("compile prog -O2 stack",
        "timeout 120 " ^ rschemeComp ^ " --target=stack -O2 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote progStkO2)

      val rO2 = needCmd ("run prog -O2 reg",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote progRegO2)
      val rO0 = needCmd ("run prog -O0 reg",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote progRegO0)
      val sO2 = needCmd ("run prog -O2 stk",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote progStkO2)
      val () = Expect.eq (fn s => s) ("prog -O2 reg", interpOut, fn () => rO2)
      val () = Expect.eq (fn s => s) ("prog -O0 reg", interpOut, fn () => rO0)
      val () = Expect.eq (fn s => s) ("prog -O2 stk", interpOut, fn () => sO2)

      (* `-- ARG...` passing to command-line *)
      val argsFile = dir ^ "/args.scm"
      val () = writeFile (argsFile, "(write (cdr (command-line))) (newline)\n")
      val argsOut = needCmd ("-- args",
        "timeout 60 " ^ rschemeComp ^ " " ^ shellQuote argsFile ^ " -- alpha beta")
      val () = Expect.eq (fn s => s) ("-- args", "(\"alpha\" \"beta\")\n", fn () => argsOut)
    in
      ()
    end

  (* ---- 5. Inspection modes & --dump-core / --read-core ---- *)

  fun testInspectionAndCoreRoundTrip () : unit =
    let
      val dir = mkTempDir "scm_drv_insp"
      val srcFile = dir ^ "/insp.scm"
      val () = writeFile (srcFile,
        "(define-syntax inc (syntax-rules () ((inc x) (+ x 1))))\n\
        \(display (inc 41))\n")

      val toks = needCmd ("--dump-tokens",
        "timeout 60 " ^ rschemeComp ^ " --dump-tokens " ^ shellQuote srcFile)
      val () = check ("--dump-tokens has define-syntax", String.isSubstring "define-syntax" toks)

      val ast = needCmd ("--dump-ast",
        "timeout 60 " ^ rschemeComp ^ " --dump-ast " ^ shellQuote srcFile)
      val () = check ("--dump-ast has span", String.isSubstring "insp.scm:1:1:" ast)

      val prn = needCmd ("--print",
        "timeout 60 " ^ rschemeComp ^ " --print " ^ shellQuote srcFile)
      val () = check ("--print has form", String.isSubstring "(display (inc 41))" prn)

      val _ = needCmd ("--parse-only",
        "timeout 60 " ^ rschemeComp ^ " --parse-only " ^ shellQuote srcFile)
      val _ = needCmd ("--expand-only",
        "timeout 60 " ^ rschemeComp ^ " --expand-only " ^ shellQuote srcFile)
      val _ = needCmd ("--check-only",
        "timeout 60 " ^ rschemeComp ^ " --check-only " ^ shellQuote srcFile)

      val expOut = needCmd ("--dump-expanded",
        "timeout 60 " ^ rschemeComp ^ " --dump-expanded " ^ shellQuote srcFile)
      val () = check ("--dump-expanded expands macro", String.isSubstring "(+ 41 1)" expOut)

      val coreTxt = needCmd ("--dump-core",
        "timeout 60 " ^ rschemeComp ^ " --dump-core " ^ shellQuote srcFile)
      val () = check ("--dump-core has ScmCore program", String.isSubstring "(program" coreTxt)

      val coreFile = dir ^ "/insp.core"
      val () = writeFile (coreFile, coreTxt)
      val readCoreOut = needCmd ("--read-core interp",
        "timeout 60 " ^ rschemeComp ^ " --read-core " ^ shellQuote coreFile)
      val () = Expect.eq (fn s => s) ("--read-core interp", "42", fn () => readCoreOut)

      val coreRbc = dir ^ "/core.rbc"
      val _ = needCmd ("--read-core compile",
        "timeout 120 " ^ rschemeComp ^ " --read-core " ^ shellQuote coreFile ^ " -o " ^ shellQuote coreRbc)
      val coreVmOut = needCmd ("--read-core vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote coreRbc)
      val () = Expect.eq (fn s => s) ("--read-core vm", "42", fn () => coreVmOut)

      (* --dump-after stages *)
      val dumpAfterOut = needCmd ("--dump-after=scmopt",
        "timeout 120 " ^ rschemeComp ^ " --dump-after=scmopt -e '(+ 1 2)' -o " ^ shellQuote (dir ^ "/da.rbc"))
      val () = check ("--dump-after=scmopt prints IR", String.isSubstring "(program" dumpAfterOut)
    in
      ()
    end

  (* ---- 6. Minimal REPL & error exit codes ---- *)

  fun testReplAndErrors () : unit =
    let
      val (okRepl, replOut) = runCaptureWithStdin (SOME "(+ 20 22)\n,quit\n", "timeout 60 " ^ rschemeComp ^ " -i -q")
      val () = check ("minimal repl ok", okRepl)
      val () = Expect.eq (fn s => s) ("minimal repl (+ 20 22)", "42\n", fn () => replOut)

      val (okBadOpt, errOpt) = runCmd ("timeout 60 " ^ rschemeComp ^ " --no-such-flag")
      val () = check ("unknown flag exits 1", not okBadOpt andalso String.isSubstring "unknown option" errOpt)

      val (okUnbound, errUnb) = runCmd ("timeout 60 " ^ rschemeComp ^ " -e 'no-such-var'")
      val () = check ("unbound var exits 1", not okUnbound andalso String.isSubstring "unbound identifier" errUnb)

      val (okMissing, errMiss) = runCmd ("timeout 60 " ^ rschemeComp ^ " /tmp/nonexistent_rscheme_file_xyz.scm")
      val () = check ("missing file exits 1", not okMissing andalso String.isSubstring "rscheme:" errMiss)
    in
      ()
    end

  (* ---- 7. --share manifest autoloading & ScmLibrary (R7RS / R6RS) ---- *)

  fun testAutoloadAndLibraries () : unit =
    let
      val dir = mkTempDir "scm_drv_libs"

      (* 1. IEEE / R4RS / R5RS --share autoloading without passing common/*.scm *)
      val rIeeeChar = needCmd ("ieee autoload char-alphabetic?+sqrt",
        "timeout 60 " ^ rschemeComp ^ " --language=ieee -e '(list (char-alphabetic? #\\a) (string-ci=? \"Ab\" \"aB\") (sqrt 9))'")
      val () = Expect.eq (fn s => s) ("ieee autoload", "(#t #t 3)\n", fn () => rIeeeChar)

      fun scmStr (s : string) : string =
        "\"" ^ String.translate (fn #"\\" => "\\\\" | #"\"" => "\\\"" | c => String.str c) s ^ "\""

      val r4File = dir ^ "/r4_io.scm"
      val r4Tmp = dir ^ "/r4_tmp.txt"
      val () = writeFile (r4File,
        "(with-output-to-file " ^ scmStr r4Tmp ^ " (lambda () (display \"r4-ok\")))\n\
        \(call-with-input-file " ^ scmStr r4Tmp ^ " (lambda (p) (display (read-char p)) (display (read-char p)) (display (read-char p)) (display (read-char p)) (display (read-char p)) (newline)))\n")
      val r4Out = needCmd ("r4rs autoload file+io",
        "timeout 60 " ^ rschemeComp ^ " --language=r4rs " ^ shellQuote r4File)
      val () = Expect.eq (fn s => s) ("r4rs autoload with-output-to-file", "r4-ok\n", fn () => r4Out)

      val r5Out = needCmd ("r5rs autoload values+delay+eval",
        "timeout 60 " ^ rschemeComp ^ " --language=r5rs -e '(let ((p (delay (+ 20 22)))) (list (force p) (call-with-values (lambda () (values 3 4)) +) (eval (quote (sqrt 49)) (scheme-report-environment 5))))'")
      val () = Expect.eq (fn s => s) ("r5rs autoload", "(42 7 7)\n", fn () => r5Out)

      val r5Rbc = dir ^ "/r5_auto.rbc"
      val _ = needCmd ("r5rs autoload compile",
        "timeout 120 " ^ rschemeComp ^ " --language=r5rs -e '(display (list (char-numeric? #\\5) (sqrt 16)))' -o " ^ shellQuote r5Rbc)
      val r5Vm = needCmd ("r5rs autoload runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r5Rbc)
      val () = Expect.eq (fn s => s) ("r5rs autoload runevm", "(#t 4)", fn () => r5Vm)

      (* 2. R7RS-small library system: (scheme base), (scheme write), (scheme file), (scheme time), (scheme process-context), (scheme eval), (scheme r5rs) *)
      val r7Expr =
        "'(import (scheme base) (scheme write)) (let ((p (open-output-string))) (display (+ 20 22) p) (get-output-string p))'"
      val r7Interp = needCmd ("r7rs import interp",
        "timeout 60 " ^ rschemeComp ^ " -e " ^ r7Expr)
      val () = Expect.eq (fn s => s) ("r7rs basic interp", "\"42\"\n", fn () => r7Interp)

      val r7Reg = dir ^ "/r7_reg.rbc"
      val r7Stk = dir ^ "/r7_stk.rbc"
      val _ = needCmd ("r7rs compile reg",
        "timeout 120 " ^ rschemeComp ^ " -e " ^ r7Expr ^ " -o " ^ shellQuote r7Reg)
      val _ = needCmd ("r7rs compile stk",
        "timeout 120 " ^ rschemeComp ^ " --target=stack -e " ^ r7Expr ^ " -o " ^ shellQuote r7Stk)
      val r7RegOut = needCmd ("r7rs runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7Reg)
      val r7StkOut = needCmd ("r7rs runevm-stack",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7Stk)
      val () = Expect.eq (fn s => s) ("r7rs reg", "\"42\"", fn () => r7RegOut)
      val () = Expect.eq (fn s => s) ("r7rs stk", "\"42\"", fn () => r7StkOut)

      (* R7RS (rscheme ...) virtual hooks wired for time, file, process-context, eval, r5rs *)
      val r7IoTmp = dir ^ "/r7_io_test.txt"
      val () = writeFile (r7IoTmp, "hi-r7")
      val r7HooksExpr =
        "'(import (scheme base) (scheme write) (scheme file) (scheme time)\n\
        \        (scheme process-context) (scheme eval) (scheme r5rs))\n\
        \(let* ((exists-before (file-exists? " ^ scmStr r7IoTmp ^ "))\n\
        \       (_ (delete-file " ^ scmStr r7IoTmp ^ "))\n\
        \       (exists-after (file-exists? " ^ scmStr r7IoTmp ^ "))\n\
        \       (ev1 (eval (quote (+ 19 23)) (environment (quote (scheme base)))))\n\
        \       (ev2 (eval (quote (sqrt 81)) (scheme-report-environment 5)))\n\
        \       (out (open-output-string)))\n\
        \  (write (list exists-before exists-after (> (jiffies-per-second) 0) (pair? (command-line)) ev1 ev2) out)\n\
        \  (get-output-string out))'"
      val r7FullInterp = needCmd ("r7rs full hooks interp",
        "timeout 120 " ^ rschemeComp ^ " -e " ^ r7HooksExpr)
      val () = Expect.eq (fn s => s) ("r7rs full hooks interp",
        "\"(#t #f #t #t 42 9)\"\n", fn () => r7FullInterp)

      val () = writeFile (r7IoTmp, "hi-r7")
      val r7HooksCompileExpr =
        "'(import (scheme base) (scheme write) (scheme file) (scheme time)\n\
        \        (scheme process-context) (scheme eval) (scheme load) (scheme repl))\n\
        \(let* ((exists-before (file-exists? " ^ scmStr r7IoTmp ^ "))\n\
        \       (_ (delete-file " ^ scmStr r7IoTmp ^ "))\n\
        \       (exists-after (file-exists? " ^ scmStr r7IoTmp ^ "))\n\
        \       (ev1 (eval (quote (+ 19 23)) (environment (quote (scheme base)))))\n\
        \       (ev2 (eval (quote (* 3 3)) (interaction-environment)))\n\
        \       (out (open-output-string)))\n\
        \  (write (list exists-before exists-after (> (jiffies-per-second) 0) (pair? (command-line)) ev1 ev2) out)\n\
        \  (get-output-string out))'"
      val r7FullReg = dir ^ "/r7_full.rbc"
      val _ = needCmd ("r7rs full hooks compile",
        "timeout 120 " ^ rschemeComp ^ " -e " ^ r7HooksCompileExpr ^ " -o " ^ shellQuote r7FullReg)
      val r7FullVm = needCmd ("r7rs full hooks runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7FullReg)
      val () = Expect.eq (fn s => s) ("r7rs full hooks runevm",
        "\"(#t #f #t #t 42 9)\"", fn () => r7FullVm)

      (* 3. R6RS library system *)
      val r6Expr =
        "'#!r6rs (import (rnrs base (6)) (rnrs io simple (6)) (rnrs io ports (6)) (rnrs control (6)))\n\
        \(call-with-values open-string-output-port (lambda (p get) (when (= 42 (+ 30 12)) (display 42 p)) (get)))'"
      val r6Interp = needCmd ("r6rs import interp",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs -e " ^ r6Expr)
      val () = Expect.eq (fn s => s) ("r6rs import interp", "\"42\"\n", fn () => r6Interp)

      val r6Reg = dir ^ "/r6_reg.rbc"
      val r6Stk = dir ^ "/r6_stk.rbc"
      val _ = needCmd ("r6rs compile reg",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs -e " ^ r6Expr ^ " -o " ^ shellQuote r6Reg)
      val _ = needCmd ("r6rs compile stk",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --target=stack -e " ^ r6Expr ^ " -o " ^ shellQuote r6Stk)
      val r6RegOut = needCmd ("r6rs runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r6Reg)
      val r6StkOut = needCmd ("r6rs runevm-stack",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote r6Stk)
      val () = Expect.eq (fn s => s) ("r6rs reg", "\"42\"", fn () => r6RegOut)
      val () = Expect.eq (fn s => s) ("r6rs stk", "\"42\"", fn () => r6StkOut)

      (* 4. Dialect isolation in library imports *)
      val (okR7Rnrs, _) = runCmd ("timeout 60 " ^ rschemeComp ^ " --language=r7rs-small -e '(import (rnrs base)) 1'")
      val () = check ("r7rs rejects (rnrs base)", not okR7Rnrs)
      val (okR6Sch, _) = runCmd ("timeout 60 " ^ rschemeComp ^ " --language=r6rs -e '(import (scheme base)) 1'")
      val () = check ("r6rs rejects (scheme base)", not okR6Sch)
      val (okR5Imp, _) = runCmd ("timeout 60 " ^ rschemeComp ^ " --language=r5rs -e '(import (scheme base)) 1'")
      val () = check ("r5rs rejects (import ...)", not okR5Imp)
    in
      ()
    end

  (* ---- 8. Challenger regressions: external CWD, exit codes, SRFI granularity, cond-expand, hygiene, complex branch cuts ---- *)

  fun testChallengerRegressions () : unit =
    let
      val dir = mkTempDir "scm_drv_chal"
      val absRscheme = OS.FileSys.fullPath "bin/rscheme"

      (* 1. Compiling from CWD outside the repo root (`support_abi` `InvalidArc` bug) *)
      val cwdRbc = dir ^ "/cwd_out.rbc"
      val _ = needCmd ("compile from outside CWD",
        "cd " ^ shellQuote dir ^ " && env -u GC_STRESS " ^ shellQuote absRscheme
        ^ " -e '(import (scheme base) (scheme write)) (display 99)' -o " ^ shellQuote cwdRbc)
      val cwdVmOut = needCmd ("run outside CWD rbc",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote cwdRbc)
      val () = Expect.eq (fn s => s) ("outside CWD output", "99", fn () => cwdVmOut)

      (* 2. `(exit 42)` preserves exit code 42 in both ScmInterp and compiled runevm *)
      val (_, exitInterpOut) = runCmd
        ("{ timeout 60 " ^ rschemeComp ^ " -e '(import (scheme base) (scheme process-context)) (exit 42)'; echo EXIT=$?; }")
      val () = check ("ScmInterp (exit 42): " ^ exitInterpOut, String.isSubstring "EXIT=42" exitInterpOut)
      val exitRbc = dir ^ "/exit42.rbc"
      val _ = needCmd ("compile exit 42",
        "timeout 120 " ^ rschemeComp ^ " -e '(import (scheme base) (scheme process-context)) (exit 42)' -o " ^ shellQuote exitRbc)
      val (_, exitVmOut) = runCmd
        ("{ timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote exitRbc ^ "; echo EXIT=$?; }")
      val () = check ("runevm (exit 42): " ^ exitVmOut, String.isSubstring "EXIT=42" exitVmOut)

      (* 3. Single `--ext=srfi-13` enables `(srfi 13)` while blocking `(srfi 14)` *)
      val s13Out = needCmd ("--ext=srfi-13 allows (srfi 13)",
        "timeout 60 " ^ rschemeComp ^ " --ext=srfi-13 -e '(import (scheme base) (only (srfi 13) string-null?)) (string-null? \"\")'")
      val () = Expect.eq (fn s => s) ("--ext=srfi-13", "#t\n", fn () => s13Out)
      val (okS14, _) = runCmd
        ("timeout 60 " ^ rschemeComp ^ " --ext=srfi-13 -e '(import (scheme base) (srfi 14)) 1'")
      val () = check ("--ext=srfi-13 blocks (srfi 14)", not okS14)

      (* 4. Expression-level cond-expand with `(library ...)` *)
      val ceNoExt = needCmd ("expr cond-expand no ext",
        "timeout 60 " ^ rschemeComp ^ " -e '(import (scheme base)) (list (cond-expand ((library (scheme base)) #t) (else #f)) (cond-expand ((library (srfi 1)) #t) (else #f)))'")
      val () = Expect.eq (fn s => s) ("expr cond-expand strict", "(#t #f)\n", fn () => ceNoExt)
      val ceSrfi = needCmd ("expr cond-expand srfi",
        "timeout 60 " ^ rschemeComp ^ " --ext=srfi -e '(import (scheme base)) (cond-expand ((library (scheme base)) (cond-expand ((library (srfi 1)) #t) (else #f))) (else #f))'")
      val () = Expect.eq (fn s => s) ("expr cond-expand --ext=srfi", "#t\n", fn () => ceSrfi)

      (* 5. Syntax-rules pattern variable shadowing outer `let` *)
      val patExpr = "'(import (scheme base) (scheme write)) (display (let ((x 10)) (let-syntax ((m (syntax-rules () ((m x) (+ x 1))))) (m 5))))'"
      val patInterp = needCmd ("pattern shadow interp", "timeout 60 " ^ rschemeComp ^ " -e " ^ patExpr)
      val () = Expect.eq (fn s => s) ("pattern shadow interp", "6", fn () => patInterp)
      val patRbc = dir ^ "/pat_shadow.rbc"
      val _ = needCmd ("pattern shadow compile",
        "timeout 120 " ^ rschemeComp ^ " -e " ^ patExpr ^ " -o " ^ shellQuote patRbc)
      val patVm = needCmd ("pattern shadow runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote patRbc)
      val () = Expect.eq (fn s => s) ("pattern shadow runevm", "6", fn () => patVm)

      (* 6. Complex branch cuts, -0.0 addition, expt +nan.0, and least-fixnum number->string *)
      val numSrc =
        "(import (scheme base) (scheme complex) (scheme inexact) (scheme write))\n\
        \(define (approx? a b) (< (abs (- a b)) 1e-9))\n\
        \(define z-sqrt (sqrt -1.0-0.0i))\n\
        \(define z-asin (asin 2.0+0.0i))\n\
        \(define z-acos (acos 2.0+0.0i))\n\
        \(define z-atan (atan -0.0+2.0i))\n\
        \(define z-neg0 (+ -0.0 -0.0))\n\
        \(define e1 (expt 1 +nan.0))\n\
        \(define e2 (expt +nan.0 0))\n\
        \(display\n\
        \  (list\n\
        \    (and (approx? (real-part z-sqrt) 0.0) (approx? (imag-part z-sqrt) -1.0))\n\
        \    (and (approx? (real-part z-asin) 1.5707963267948966) (approx? (imag-part z-asin) 1.3169578969248166))\n\
        \    (and (approx? (real-part z-acos) 0.0) (approx? (imag-part z-acos) -1.3169578969248166))\n\
        \    (and (approx? (real-part z-atan) -1.5707963267948966) (approx? (imag-part z-atan) 0.5493061443340549))\n\
        \    (and (string=? (number->string z-neg0) \"-0.0\") (= (/ 1.0 z-neg0) -inf.0))\n\
        \    (and (inexact? e1) (= e1 1.0))\n\
        \    (and (exact? e2) (= e2 1))))\n"
      val numFile = dir ^ "/num_edge.scm"
      val () = writeFile (numFile, numSrc)
      val numInterp = needCmd ("numeric edge interp", "timeout 60 " ^ rschemeComp ^ " " ^ shellQuote numFile)
      val () = Expect.eq (fn s => s) ("numeric edge interp", "(#t #t #t #t #t #t #t)", fn () => numInterp)
      val numRbc = dir ^ "/num_edge.rbc"
      val _ = needCmd ("numeric edge compile",
        "timeout 120 " ^ rschemeComp ^ " " ^ shellQuote numFile ^ " -o " ^ shellQuote numRbc)
      val numVm = needCmd ("numeric edge runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote numRbc)
      val () = Expect.eq (fn s => s) ("numeric edge runevm", "(#t #t #t #t #t #t #t)", fn () => numVm)

      val lfixSrc =
        "#!r6rs\n(import (rnrs base (6)) (rnrs arithmetic fixnums (6)) (rnrs io simple (6)))\n\
        \(let* ((n (least-fixnum)) (s (number->string n)))\n\
        \  (display (and (string? s) (> (string-length s) 0) (char=? (string-ref s 0) #\\-) (= (string->number s) n))))\n"
      val lfixFile = dir ^ "/least_fix.scm"
      val () = writeFile (lfixFile, lfixSrc)
      val lfixInterp = needCmd ("least-fixnum interp",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs " ^ shellQuote lfixFile)
      val () = Expect.eq (fn s => s) ("least-fixnum interp", "#t", fn () => lfixInterp)
      val lfixRbc = dir ^ "/least_fix.rbc"
      val _ = needCmd ("least-fixnum compile",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs " ^ shellQuote lfixFile ^ " -o " ^ shellQuote lfixRbc)
      val lfixVm = needCmd ("least-fixnum runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote lfixRbc)
      val () = Expect.eq (fn s => s) ("least-fixnum runevm", "#t", fn () => lfixVm)

      (* Regression B47: bytevector-copy bounds check handles huge IntInf without Overflow *)
      val (bv1Ok, bv1Out) = runCmd
        ("timeout 60 " ^ rschemeComp ^ " -e " ^ shellQuote "(bytevector-copy #u8(1 2 3) 999999999999999999999999999)")
      val () = check ("B47 huge IntInf start raises clean Scheme error",
        not bv1Ok andalso String.isSubstring "bytevector-copy: start out of range" bv1Out)
      val (bv2Ok, bv2Out) = runCmd
        ("timeout 60 " ^ rschemeComp ^ " -e " ^ shellQuote "(bytevector-copy #u8(1 2 3) 0 999999999999999999999999999)")
      val () = check ("B47 huge IntInf stop raises clean Scheme error",
        not bv2Ok andalso String.isSubstring "bytevector-copy: bounds out of range" bv2Out)
    in
      ()
    end

  (* ---- 9. M9: Whole-program `--whole -O2` optimization & `-O1` byte-identity ---- *)

  fun testWholeO2 () : unit =
    let
      val dir = mkTempDir "scm_drv_whole_o2"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/store"
      val () = OS.FileSys.mkDir libDir
      val () = OS.FileSys.mkDir (libDir ^ "/m9")

      fun readBytes (p : string) : Word8Vector.vector =
        let val ins = BinIO.openIn p in
          BinIO.inputAll ins before BinIO.closeIn ins
        end

      val () = writeFile (libDir ^ "/m9/math.sld",
        "(define-library (m9 math)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export add-mul unused-table)\n"
        ^ "  (begin\n"
        ^ "    (define (add-mul a b c) (+ (* a b) c))\n"
        ^ "    (define (unused-table n) (make-vector n 42))))\n")
      val r7Main = dir ^ "/m9_r7.scm"
      val () = writeFile (r7Main,
        "(import (scheme base) (scheme write) (m9 math))\n"
        ^ "(display (call-with-values (lambda () (values (add-mul 6 7 1) 10)) +))\n")

      val r7WholeO1 = dir ^ "/r7_whole_o1.rbc"
      val r7SepO1 = dir ^ "/r7_sep_o1.rbc"
      val r7WholeO2 = dir ^ "/r7_whole_o2.rbc"
      val r7WholeO2Stk = dir ^ "/r7_whole_o2_stk.rbc"
      val _ = needCmd ("m9 r7 whole -O1",
        "timeout 120 " ^ rschemeComp ^ " -O1 --whole --no-store --no-stdlib -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r7WholeO1 ^ " " ^ shellQuote r7Main)
      val _ = needCmd ("m9 r7 sep -O1",
        "timeout 120 " ^ rschemeComp ^ " -O1 --store " ^ shellQuote storeDir ^ " -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r7SepO1 ^ " " ^ shellQuote r7Main)
      val () = check ("m9 r7 -O1 whole==separate byte-identity",
        readBytes r7WholeO1 = readBytes r7SepO1)

      val _ = needCmd ("m9 r7 whole -O2 reg",
        "timeout 120 " ^ rschemeComp ^ " -O2 --whole --lint=2 -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r7WholeO2 ^ " " ^ shellQuote r7Main)
      val _ = needCmd ("m9 r7 whole -O2 stack",
        "timeout 120 " ^ rschemeComp ^ " --target=stack -O2 --whole --lint=2 -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r7WholeO2Stk ^ " " ^ shellQuote r7Main)
      val outO1 = trimTrailingNl (needCmd ("m9 r7 o1 vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7WholeO1))
      val outO2 = trimTrailingNl (needCmd ("m9 r7 o2 vm reg",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7WholeO2))
      val outO2Stk = trimTrailingNl (needCmd ("m9 r7 o2 vm stk",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote r7WholeO2Stk))
      val () = Expect.eq (fn s => s) ("m9 r7 o1 vm", "53", fn () => outO1)
      val () = Expect.eq (fn s => s) ("m9 r7 o2 vm reg", "53", fn () => outO2)
      val () = Expect.eq (fn s => s) ("m9 r7 o2 vm stk", "53", fn () => outO2Stk)
      val () = check ("m9 r7 whole -O2 shrinks .rbc vs -O1 via shaking+inlining",
        Word8Vector.length (readBytes r7WholeO2) < Word8Vector.length (readBytes r7WholeO1))

      (* R6RS multi-module `--whole -O2` *)
      val () = writeFile (libDir ^ "/m9/r6helper.sls",
        "#!r6rs\n"
        ^ "(library (m9 r6helper)\n"
        ^ "  (export sq-sum unused-vec)\n"
        ^ "  (import (rnrs base (6)))\n"
        ^ "  (define (sq-sum x y) (+ (* x x) (* y y)))\n"
        ^ "  (define (unused-vec) (make-vector 100 9)))\n")
      val r6Main = dir ^ "/m9_r6.scm"
      val () = writeFile (r6Main,
        "#!r6rs\n"
        ^ "(import (rnrs base (6)) (rnrs io simple (6)) (m9 r6helper))\n"
        ^ "(display (sq-sum 3 4))\n")
      val r6WholeO2 = dir ^ "/r6_whole_o2.rbc"
      val _ = needCmd ("m9 r6 whole -O2",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs -O2 --whole --lint=2 -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r6WholeO2 ^ " " ^ shellQuote r6Main)
      val r6Out = trimTrailingNl (needCmd ("m9 r6 whole -O2 vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r6WholeO2))
      val () = Expect.eq (fn s => s) ("m9 r6 whole -O2 vm", "25", fn () => r6Out)

      (* `eval`-reachable R7RS program under `--whole -O2` retains dynamic eval *)
      val evMain = dir ^ "/m9_eval.scm"
      val () = writeFile (evMain,
        "(import (scheme base) (scheme eval) (scheme write))\n"
        ^ "(display (eval '(+ 40 2) (environment '(scheme base))))\n")
      val evWholeO2 = dir ^ "/eval_whole_o2.rbc"
      val _ = needCmd ("m9 eval whole -O2",
        "timeout 120 " ^ rschemeComp ^ " -O2 --whole --lint=2 -o " ^ shellQuote evWholeO2 ^ " " ^ shellQuote evMain)
      val evOut = trimTrailingNl (needCmd ("m9 eval whole -O2 vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote evWholeO2))
      val () = Expect.eq (fn s => s) ("m9 eval whole -O2 vm", "42", fn () => evOut)
    in
      ()
    end
end

structure ScmDriverTestMain = Main (struct
  val name = "scm-driver"
  val tests = Test.describe "scm-driver" [
    Test.it "admin-flags" (fn () =>
      (ScmDriverTest.testAdminFlags (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "interp-eval" (fn () =>
      (ScmDriverTest.testInterpEval (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "standards-and-ext" (fn () =>
      (ScmDriverTest.testStandardsAndExt (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "bytecode-compilation" (fn () =>
      (ScmDriverTest.testBytecodeCompilation (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "inspection-and-core-roundtrip" (fn () =>
      (ScmDriverTest.testInspectionAndCoreRoundTrip (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "repl-and-errors" (fn () =>
      (ScmDriverTest.testReplAndErrors (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "autoload-and-libraries" (fn () =>
      (ScmDriverTest.testAutoloadAndLibraries (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "challenger-regressions" (fn () =>
      (ScmDriverTest.testChallengerRegressions (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e)),
    Test.it "whole-o2" (fn () =>
      (ScmDriverTest.testWholeO2 (); ScmDriverTest.cleanupTempDirs ())
      handle e => (ScmDriverTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ScmDriverTestMain.main ()
