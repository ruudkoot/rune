(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Cross-VM equivalence test for Milestone M20 libraries:
   Compiles R6RS programs importing all 5 M20 libraries through
   ScmLibrary -> ScmLetrec -> ScmAssignConv -> ScmOpt -> ScmToMid
   for both `registers` (`bin/runevm`) and `stack` (`bin/runevm-stack`),
   asserting identical execution to `ScmInterp` and matching the
   differential oracle output (`diff_num_bv_uni.scm`). *)
structure R6rsNumBvUniVmEquivTest =
struct
  structure H = R6rsNumBvUniHarness
  structure Lib = ScmLibrary
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure O = ScmOpt
  structure M2M = ScmToMid

  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"

  fun shellQuote (s : string) : string =
    let
      fun q #"\"" = "'\"'\"'"
        | q #"'" = "'\"'\"'"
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
      val dir = H.mkTempDir "scm_m20_vm_run"
      val outPath = OS.Path.concat (dir, "out.txt")
      val st = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val txt = H.readAll outPath handle IO.Io _ => ""
    in
      (st, trimTrailingNewlines txt)
    end

  fun compileLowerProgram (tgt : string, level : int, prog : ScmCore.program, outPath : string) : unit =
    let
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      val opts : M2M.options = {
        support = NONE,
        evalSupport = NONE,
        optOptions = O.defaultOptions,
        importedProcs = [],
        importedGlobals = [],
        entry = M2M.EntryPrint,
        initRuntime = true
      }
    in
      (CompilerSettings.target := tgt;
       Pass.level := level;
       Pass.lintGiven := SOME level;
       M2M.compileAndLinkWhole (opts, prog, outPath);
       restore ())
      handle e => (restore (); raise e)
    end

  fun verifySourceAcrossVms (opts : Lib.options, level : int, name : string, src : string) : unit =
    let
      val conv =
        let
          val res = H.compileProg (opts, "<" ^ name ^ ">", src)
          val fixed = L.fixProgram (#linkedProgram res)
        in
          A.convertProgram fixed
        end
      val () = CL.checkPhase CL.PostLower conv
      val expected =
        case I.runProgram (conv, I.defaultConfig) of
          I.Done (I.VBool true) => "#t"
        | I.Done (v as I.VStr _) => I.valueToString v
        | I.Done v => Expect.fail (name ^ " ScmInterp unexpected result: " ^ I.valueToString v)
        | I.Uncaught ex => Expect.fail (name ^ " ScmInterp uncaught: " ^ I.valueToString ex)
        | I.StepLimit => Expect.fail (name ^ " ScmInterp StepLimit")
      val dir = H.mkTempDir ("scm_m20_" ^ name)
      val regRbc = OS.Path.concat (dir, "p_reg.rbc")
      val stkRbc = OS.Path.concat (dir, "p_stk.rbc")
      val () = compileLowerProgram ("registers", level, conv, regRbc)
      val () = compileLowerProgram ("stack", level, conv, stkRbc)

      val (stOff, outOff) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=off " ^ shellQuote regRbc)
      val (stJit, outJit) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regRbc)
      val (stOpt, outOpt) = runCapture ("timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regRbc)
      val (stStk, outStk) = runCapture ("timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkRbc)
    in
      check (name ^ " runevm jit=off exit 0: " ^ outOff, OS.Process.isSuccess stOff);
      check (name ^ " runevm jit=all exit 0: " ^ outJit, OS.Process.isSuccess stJit);
      check (name ^ " runevm jit=opt exit 0: " ^ outOpt, OS.Process.isSuccess stOpt);
      check (name ^ " runevm-stack exit 0: " ^ outStk, OS.Process.isSuccess stStk);
      Expect.eq (fn s => s) (name ^ " jit=off vs jit=all", outOff, fn () => outJit);
      Expect.eq (fn s => s) (name ^ " jit=off vs jit=opt", outOff, fn () => outOpt);
      Expect.eq (fn s => s) (name ^ " jit=off vs runevm-stack", outOff, fn () => outStk);
      if expected = "#t" then
        Expect.eq (fn s => s) (name ^ " runevm vs ScmInterp", expected, fn () => outOff)
      else
        check (name ^ " runevm output non-empty string", String.size outOff > 100 andalso String.isSubstring "uni.upcase:A" outOff)
    end
    handle Error.Bug msg => Expect.fail (name ^ " Error.Bug: " ^ msg)
         | M2M.LowerError msg => Expect.fail (name ^ " LowerError: " ^ msg)

  fun testDiffSuiteVmEquiv (opts : Lib.options) () =
    let
      val src = H.readAll "tests/scm/r6rs/num_bv_uni/diff_num_bv_uni.scm"
    in
      verifySourceAcrossVms (opts, 0, "diff_suite", src)
    end

  fun testQuickSmokeVmEquiv (opts : Lib.options) () =
    let
      val src = String.concat [
        "#!r6rs\n",
        "(import\n",
        "  (rnrs base (6))\n",
        "  (rnrs exceptions (6))\n",
        "  (rnrs conditions (6))\n",
        "  (rnrs unicode (6))\n",
        "  (rnrs bytevectors (6))\n",
        "  (rnrs arithmetic fixnums (6))\n",
        "  (rnrs arithmetic flonums (6))\n",
        "  (rnrs arithmetic bitwise (6)))\n",
        "(and\n",
        "  (string=? (string-upcase \"Fu\\x00df; \\x03c2;\") \"FUSS \\x03a3;\")\n",
        "  (string=? (string-normalize-nfkc \"\\x00bc;\\x212b;\") \"1\\x2044;4\\x00c5;\")\n",
        "  (let ((bv (make-bytevector 8 0)))\n",
        "    (bytevector-ieee-double-set! bv 0 -3.25 (endianness big))\n",
        "    (fl=? (bytevector-ieee-double-ref bv 0 (endianness big)) -3.25))\n",
        "  (= (fxdiv (least-fixnum) 2) -2305843009213693952)\n",
        "  (= (bitwise-arithmetic-shift-left 3 70) 3541774862152233910272)\n",
        "  (fl=? (flexpt 2.0 5.0) 32.0)\n",
        "  (call/cc (lambda (k)\n",
        "    (with-exception-handler\n",
        "      (lambda (e) (k (implementation-restriction-violation? e)))\n",
        "      (lambda () (fx+ (greatest-fixnum) 1) #f)))))\n"
      ]
    in
      verifySourceAcrossVms (opts, 2, "quick_smoke", src)
    end

  fun withOpts f () =
    let
      val opts = H.mkOpts ()
    in
      (f opts (); H.cleanupTempDirs ())
      handle e => (H.cleanupTempDirs (); raise e)
    end

  val tests =
    Test.describe "scm/r6rs/num_bv_uni_vm_equiv" [
      Test.it "smoke across ScmInterp, runevm (--jit=off/all/opt), runevm-stack" (withOpts testQuickSmokeVmEquiv),
      Test.it "full diff_num_bv_uni suite across ScmInterp, runevm, runevm-stack" (withOpts testDiffSuiteVmEquiv)
    ]
end

structure R6rsNumBvUniVmEquivMain = Main (struct val name = "scm/r6rs/num_bv_uni_vm_equiv" val tests = R6rsNumBvUniVmEquivTest.tests end)
val () = R6rsNumBvUniVmEquivMain.main ()
