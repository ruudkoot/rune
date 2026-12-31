(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Cross-VM equivalence test for Milestone M21 I/O libraries:
   Evaluates R6RS programs importing (rnrs io ports (6)), (rnrs io simple (6)),
   (rnrs files (6)), and (rnrs programs (6)) on `ScmInterp`, compiles them via
   `bin/rscheme --language=r6rs --no-store` for both `registers` (`bin/runevm`)
   and `stack` (`bin/runevm-stack`), and verifies identical execution across:
   - ScmInterp
   - bin/runevm --jit=off
   - bin/runevm --jit=baseline
   - bin/runevm --jit=all
   - bin/runevm (default --jit=opt)
   - bin/runevm-stack *)
structure R6rsIoVmEquivTest =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val r6 : D.config = D.configFor D.R6rs
  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"
  val tempDirs : string list ref = ref []

  fun rmrf path =
    if not (OS.FileSys.access (path, []) handle OS.SysErr _ => false) then ()
    else if (OS.FileSys.isDir path handle OS.SysErr _ => false) then
      let
        val ds = OS.FileSys.openDir path
        fun loop () =
          case OS.FileSys.readDir ds of
            NONE => ()
          | SOME f => (rmrf (OS.Path.concat (path, f)); loop ())
      in
        (loop (); OS.FileSys.closeDir ds; OS.FileSys.rmDir path)
        handle OS.SysErr _ => (OS.FileSys.closeDir ds handle OS.SysErr _ => ())
      end
    else (OS.FileSys.remove path handle OS.SysErr _ => ())

  fun cleanupTempDirs () =
    (List.app rmrf (!tempDirs); tempDirs := [])

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = OS.Path.concat (base, prefix ^ "_" ^ ms ^ "_" ^ Int.toString n) in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun readAll (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun writeFile (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun shellQuote (s : string) : string =
    let
      fun q #"'" = "'\"'\"'"
        | q c = String.str c
    in
      "'" ^ String.translate q s ^ "'"
    end

  fun trimTrailingNewlines (s : string) : string =
    let
      val n = String.size s
      fun loop i =
        if i > 0 andalso (String.sub (s, i - 1) = #"\n" orelse String.sub (s, i - 1) = #"\r") then
          loop (i - 1)
        else i
    in
      String.substring (s, 0, loop n)
    end

  fun runCapture (cmd : string) : OS.Process.status * string =
    let
      val dir = mkTempDir "scm_m21_vm_run"
      val outPath = OS.Path.concat (dir, "out.txt")
      val st = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val txt = readAll outPath handle IO.Io _ => ""
    in
      (st, trimTrailingNewlines txt)
    end

  fun mkOpts () : Lib.options =
    let val baseOpts = Lib.defaultOptions r6 in
      {
        dialect = #dialect baseOpts,
        libDirs = [],
        shareDir = SOME "share/rscheme",
        version = #version baseOpts,
        littleEndian = #littleEndian baseOpts,
        isWindows = #isWindows baseOpts,
        builtinLibs = #builtinLibs baseOpts,
        includeBuiltinDefaults = #includeBuiltinDefaults baseOpts,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport baseOpts
      }
    end

  fun compileProg (opts : Lib.options, file : string, src : string) =
    Lib.compileProgram (opts, file, src)
      handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)

  fun compileWithRscheme (tgt : string, level : int, srcPath : string, outPath : string) : unit =
    let
      val tgtFlag = if tgt = "stack" then "--target=stack " else ""
      val cmd =
        "env -u GC_STRESS timeout 180 bin/rscheme --language=r6rs --no-store " ^
        tgtFlag ^ "-O" ^ Int.toString level ^ " " ^
        shellQuote srcPath ^ " -o " ^ shellQuote outPath
      val (st, out) = runCapture cmd
    in
      check ("bin/rscheme compile (" ^ tgt ^ " -O" ^ Int.toString level ^ "): " ^ out,
             OS.Process.isSuccess st)
    end

  fun verifySourceAcrossVms (opts : Lib.options, level : int, name : string, interpSrc : string, printSrc : string) : unit =
    let
      val conv =
        let
          val res = compileProg (opts, "<" ^ name ^ ">", interpSrc)
          val fixed = L.fixProgram (#linkedProgram res)
        in
          A.convertProgram fixed
        end
      val () = CL.checkPhase CL.PostLower conv
      val expected =
        case I.runProgram (conv, I.defaultConfig) of
          I.Done (I.VBool true) => "#t"
        | I.Done (I.VStr (arr, _)) =>
            trimTrailingNewlines (Utf8.implode (Array.foldr op:: [] arr))
        | I.Done v => Expect.fail (name ^ " ScmInterp unexpected result: " ^ I.valueToString v)
        | I.Uncaught ex => Expect.fail (name ^ " ScmInterp uncaught: " ^ I.valueToString ex)
        | I.StepLimit => Expect.fail (name ^ " ScmInterp StepLimit")
      val dir = mkTempDir ("scm_m21_" ^ name)
      val srcPath = OS.Path.concat (dir, name ^ ".scm")
      val regRbc = OS.Path.concat (dir, "p_reg.rbc")
      val stkRbc = OS.Path.concat (dir, "p_stk.rbc")
      val () = writeFile (srcPath, printSrc)
      val () = compileWithRscheme ("registers", level, srcPath, regRbc)
      val () = compileWithRscheme ("stack", level, srcPath, stkRbc)

      val (stOff, outOff) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=off " ^ shellQuote regRbc)
      val (stBase, outBase) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=baseline " ^ shellQuote regRbc)
      val (stJit, outJit) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regRbc)
      val (stOpt, outOpt) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regRbc)
      val (stStk, outStk) = runCapture ("timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkRbc)
    in
      check (name ^ " runevm jit=off exit 0: " ^ outOff, OS.Process.isSuccess stOff);
      check (name ^ " runevm jit=baseline exit 0: " ^ outBase, OS.Process.isSuccess stBase);
      check (name ^ " runevm jit=all exit 0: " ^ outJit, OS.Process.isSuccess stJit);
      check (name ^ " runevm jit=opt exit 0: " ^ outOpt, OS.Process.isSuccess stOpt);
      check (name ^ " runevm-stack exit 0: " ^ outStk, OS.Process.isSuccess stStk);
      Expect.eq (fn s => s) (name ^ " jit=off vs jit=baseline", outOff, fn () => outBase);
      Expect.eq (fn s => s) (name ^ " jit=off vs jit=all", outOff, fn () => outJit);
      Expect.eq (fn s => s) (name ^ " jit=off vs jit=opt", outOff, fn () => outOpt);
      Expect.eq (fn s => s) (name ^ " jit=off vs runevm-stack", outOff, fn () => outStk);
      Expect.eq (fn s => s) (name ^ " runevm vs ScmInterp", expected, fn () => outOff);
      if expected <> "#t" then
        check (name ^ " runevm output non-empty and contains expected diff lines",
               String.size outOff > 500 andalso String.isSubstring "utf8/crlf/replace/rt:#t" outOff)
      else ()
    end

  fun testQuickSmokeVmEquiv (opts : Lib.options) () =
    let
      val dir = mkTempDir "scm_m21_smoke_files"
      val tmpFile = OS.Path.concat (dir, "vm_smoke_tmp.dat")
      val missingFile = OS.Path.concat (dir, "vm_smoke_missing.dat")
      val imports = String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs control (6)) (rnrs conditions (6)) (rnrs exceptions (6))\n",
        "        (rnrs bytevectors (6)) (rnrs io ports (6)) (rnrs io simple (6))\n",
        "        (rnrs files (6)) (rnrs programs (6)))\n"
      ]
      val expr = String.concat [
        "(and\n",
        "  (string=?\n",
        "    (bytevector->string\n",
        "      (string->bytevector \"a\\nb\\n\" (make-transcoder (utf-16-codec) (eol-style crlf)))\n",
        "      (make-transcoder (utf-16-codec) (eol-style lf)))\n",
        "    \"a\\nb\\n\")\n",
        "  (let-values (((p ex) (open-string-output-port)))\n",
        "    (put-datum p '(1 (2 . 3) #vu8(4 5) \"hi\"))\n",
        "    (put-char p #\\space)\n",
        "    (display '(\"z\" #\\!) p)\n",
        "    (string=? (ex) \"(1 (2 . 3) #vu8(4 5) \\\"hi\\\") (z !)\"))\n",
        "  (file-exists? \"share/rscheme/r6rs/rnrs/files.sls\")\n",
        "  (not (file-exists? \"", missingFile, "\"))\n",
        "  (guard (e ((i/o-file-does-not-exist-error? e) #t) (else #f))\n",
        "    (delete-file \"", missingFile, "\") #f)\n",
        "  (let ((cl (command-line)))\n",
        "    (and (pair? cl) (string? (car cl)))))\n"
      ]
      val interpSrc = imports ^ expr
      val printSrc = imports ^ "(put-string (current-output-port) (if " ^ expr ^ " \"#t\" \"#f\"))\n"
      val () = verifySourceAcrossVms (opts, 2, "io_smoke", interpSrc, printSrc)

      (* Also verify real OS file byte/transcoded I/O, stdout/stderr/stdin, delete, & exit status *)
      val fileSrc = String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs control (6)) (rnrs bytevectors (6)) (rnrs io ports (6)) (rnrs files (6)) (rnrs programs (6)))\n",
        "(let ((op (open-file-output-port \"", tmpFile, "\" (file-options no-fail))))\n",
        "  (put-u8 op 7)\n",
        "  (put-bytevector op #vu8(8 9))\n",
        "  (close-port op))\n",
        "(unless (file-exists? \"", tmpFile, "\") (exit 2))\n",
        "(let ((ip (open-file-input-port \"", tmpFile, "\")))\n",
        "  (let ((bv (get-bytevector-all ip)))\n",
        "    (close-port ip)\n",
        "    (unless (bytevector=? bv #vu8(7 8 9)) (exit 4))))\n",
        "(let ((tp (open-file-output-port \"", tmpFile, "\" (file-options no-fail) (buffer-mode block)\n",
        "            (make-transcoder (utf-16-codec) (eol-style crlf)))))\n",
        "  (put-string tp \"ok\\n\")\n",
        "  (close-port tp))\n",
        "(let ((ti (open-file-input-port \"", tmpFile, "\" (file-options) (buffer-mode block)\n",
        "            (make-transcoder (utf-16-codec) (eol-style lf)))))\n",
        "  (let ((line (get-line ti)))\n",
        "    (close-port ti)\n",
        "    (unless (string=? line \"ok\") (exit 5))))\n",
        "(delete-file \"", tmpFile, "\")\n",
        "(when (file-exists? \"", tmpFile, "\") (exit 3))\n",
        "(let ((in-line (get-line (current-input-port))))\n",
        "  (put-string (current-output-port) (string-append \"STDIO_OK:\" in-line \"\\n\"))\n",
        "  (put-string (current-error-port) \"STDERR_OK\\n\")\n",
        "  (flush-output-port (current-output-port))\n",
        "  (flush-output-port (current-error-port))\n",
        "  (exit 0))\n"
      ]
      val fileSrcPath = OS.Path.concat (dir, "io_file_exit.scm")
      val regExit = OS.Path.concat (dir, "exit_reg.rbc")
      val stkExit = OS.Path.concat (dir, "exit_stk.rbc")
      val () = writeFile (fileSrcPath, fileSrc)
      val () = compileWithRscheme ("registers", 1, fileSrcPath, regExit)
      val () = compileWithRscheme ("stack", 1, fileSrcPath, stkExit)
      val (stR, outR) = runCapture ("printf 'STDIN_OK\\n' | timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regExit)
      val (stS, outS) = runCapture ("printf 'STDIN_OK\\n' | timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkExit)

      val exitFailSrc = "#!r6rs\n(import (rnrs base (6)) (rnrs programs (6)))\n(exit #f)\n"
      val failSrcPath = OS.Path.concat (dir, "exit_false.scm")
      val regFail = OS.Path.concat (dir, "exit_fail.rbc")
      val () = writeFile (failSrcPath, exitFailSrc)
      val () = compileWithRscheme ("registers", 1, failSrcPath, regFail)
      val (stF, _) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regFail)
    in
      check ("runevm OS file + stdio + exit 0 succeeded: " ^ outR,
             OS.Process.isSuccess stR andalso
             String.isSubstring "STDIO_OK:STDIN_OK" outR andalso
             String.isSubstring "STDERR_OK" outR);
      check ("runevm-stack OS file + stdio + exit 0 succeeded: " ^ outS,
             OS.Process.isSuccess stS andalso
             String.isSubstring "STDIO_OK:STDIN_OK" outS andalso
             String.isSubstring "STDERR_OK" outS);
      check ("runevm (exit #f) returned non-zero status", not (OS.Process.isSuccess stF))
    end

  fun wrapDiffIoPrint (src : string) : string =
    let
      val target = "(extract))"
      val tlen = String.size target
      val slen = String.size src
      fun findLast i =
        if i < 0 then NONE
        else if String.isPrefix target (String.extract (src, i, NONE)) then SOME i
        else findLast (i - 1)
    in
      case findLast (slen - tlen) of
        SOME idx =>
          String.extract (src, 0, SOME idx) ^
          "(put-string (current-output-port) (extract)))" ^
          String.extract (src, idx + tlen, NONE)
      | NONE => Expect.fail "diff_io.scm missing trailing (extract))"
    end

  fun testDiffSuiteVmEquiv (opts : Lib.options) () =
    let
      val src = readAll "tests/scm/r6rs/io/diff_io.scm"
      val printSrc = wrapDiffIoPrint src
    in
      verifySourceAcrossVms (opts, 0, "diff_io_suite", src, printSrc)
    end

  fun withOpts f () =
    let val opts = mkOpts () in
      (f opts (); cleanupTempDirs ())
      handle e => (cleanupTempDirs (); raise e)
    end

  val tests =
    Test.describe "scm/r6rs/io_vm_equiv" [
      Test.it "M21 smoke across ScmInterp, runevm (--jit=off/baseline/all/opt), runevm-stack" (withOpts testQuickSmokeVmEquiv),
      Test.it "full diff_io suite across ScmInterp, runevm, runevm-stack" (withOpts testDiffSuiteVmEquiv)
    ]
end

structure R6rsIoVmEquivMain = Main (struct val name = "scm/r6rs/io_vm_equiv" val tests = R6rsIoVmEquivTest.tests end)
val () = R6rsIoVmEquivMain.main ()
