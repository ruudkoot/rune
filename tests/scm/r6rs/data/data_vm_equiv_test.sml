(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Cross-VM equivalence test for Milestone M22 R6RS Data Libraries & Composite (rnrs (6)):
   Compiles R6RS programs importing all 9 M22 libraries + composite (rnrs (6)) through
   ScmLibrary -> ScmLetrec -> ScmAssignConv -> ScmOpt -> ScmToMid
   for both `registers` (`bin/runevm`) and `stack` (`bin/runevm-stack`),
   verifying identical execution across:
   - ScmInterp
   - bin/runevm --jit=off
   - bin/runevm --jit=baseline
   - bin/runevm --jit=all
   - bin/runevm (default --jit=opt)
   - bin/runevm-stack *)
structure R6rsDataVmEquivTest =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary
  structure O = ScmOpt
  structure M2M = ScmToMid
  structure SA = ScmSupportAbi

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
      val dir = mkTempDir "scm_m22_vm_run"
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

  fun compileLowerUnits (tgt : string, level : int,
                         units : Lib.compiled_unit list,
                         mainProg : ScmCore.program,
                         outPath : string) : unit =
    let
      val savedTarget = !CompilerSettings.target
      val savedLevel = !Pass.level
      val savedLint = !Pass.lintGiven
      fun restore () =
        (CompilerSettings.target := savedTarget;
         Pass.level := savedLevel;
         Pass.lintGiven := savedLint)
      fun prep prog =
        let val conv = A.convertProgram (L.fixProgram prog) in
          CL.checkPhase CL.PostLower conv;
          conv
        end
    in
      (CompilerSettings.target := tgt;
       Pass.level := level;
       Pass.lintGiven := SOME level;
       let
         val support = SA.loadDir ("bin/rscheme.support.layer/" ^ tgt)
         fun step (idx, [], accProcs, accGlobals, accUnits, anyEval) =
               let
                 val mainOpts : M2M.options = {
                   support = SOME support,
                   evalSupport = NONE,
                   optOptions = O.defaultOptions,
                   importedProcs = accProcs,
                   importedGlobals = accGlobals,
                   entry = M2M.EntryPrint,
                   initRuntime = (idx = 0)
                 }
                 val mRes = M2M.compileUnit ({identity = "scm_main", lower = mainOpts}, prep mainProg)
                 val allUnits = List.rev (#unit mRes :: accUnits)
                 val evalUnits =
                   if anyEval orelse #evalReachable mRes then
                     let val evalDir = "bin/rscheme.eval.layer/" ^ tgt in
                       if OS.FileSys.access (evalDir ^ "/units", []) then
                         SA.units (SA.loadDir evalDir)
                       else []
                     end
                   else []
               in
                 SA.linkWithSupport {
                   supportUnits = SA.units support,
                   evalUnits = evalUnits,
                   schemeUnits = allUnits,
                   target = tgt,
                   out = outPath
                 }
               end
           | step (idx, u :: us, accProcs, accGlobals, accUnits, anyEval) =
               let
                 val uOpts : M2M.options = {
                   support = SOME support,
                   evalSupport = NONE,
                   optOptions = O.defaultOptions,
                   importedProcs = accProcs,
                   importedGlobals = accGlobals,
                   entry = M2M.EntryLibrary,
                   initRuntime = (idx = 0)
                 }
                 val uId = "scm_u_" ^ Int.toString idx ^ "_" ^ Lib.libNameKey (#name (#iface u))
                 val uRes = M2M.compileUnit ({identity = uId, lower = uOpts}, prep (#program u))
               in
                 step (idx + 1, us,
                       #procs uRes @ accProcs,
                       #globals uRes @ accGlobals,
                       #unit uRes :: accUnits,
                       anyEval orelse #evalReachable uRes)
               end
       in
         step (0, units, [], [], [], false)
       end;
       restore ())
      handle e => (restore (); raise e)
    end

  fun verifySourceAcrossVms (opts : Lib.options, level : int, name : string, src : string) : unit =
    let
      val res = compileProg (opts, "<" ^ name ^ ">", src)
      val conv =
        let val c = A.convertProgram (L.fixProgram (#linkedProgram res)) in
          CL.checkPhase CL.PostLower c;
          c
        end
      val expected =
        case I.runProgram (conv, I.defaultConfig) of
          I.Done (I.VBool true) => "#t"
        | I.Done (v as I.VStr _) => I.valueToString v
        | I.Done v => Expect.fail (name ^ " ScmInterp unexpected result: " ^ I.valueToString v)
        | I.Uncaught ex => Expect.fail (name ^ " ScmInterp uncaught: " ^ I.valueToString ex)
        | I.StepLimit => Expect.fail (name ^ " ScmInterp StepLimit")
      val dir = mkTempDir ("scm_m22_" ^ name)
      val regRbc = OS.Path.concat (dir, "p_reg.rbc")
      val stkRbc = OS.Path.concat (dir, "p_stk.rbc")
      val () = compileLowerUnits ("registers", level, #units res, #mainProgram res, regRbc)
      val () = compileLowerUnits ("stack", level, #units res, #mainProgram res, stkRbc)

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
      if expected = "#t" then
        Expect.eq (fn s => s) (name ^ " runevm vs ScmInterp", expected, fn () => outOff)
      else
        Expect.eq (fn s => s) (name ^ " runevm vs ScmInterp", expected, fn () => outOff)
    end
    handle Error.Bug msg => Expect.fail (name ^ " Error.Bug: " ^ msg)
         | M2M.LowerError msg => Expect.fail (name ^ " LowerError: " ^ msg)

  fun testQuickSmokeVmEquiv (opts : Lib.options) () =
    let
      val src = String.concat [
        "#!r6rs\n",
        "(import (rnrs (6)) (rnrs mutable-pairs (6)) (rnrs mutable-strings (6)) (rnrs eval (6)) (rnrs r5rs (6)))\n",
        "(define-enumeration color (red green blue) color-set)\n",
        "(and\n",
        "  (equal? (fold-left + 0 '(1 2 3) '(10 20 30)) 66)\n",
        "  (equal? (list-sort < '(5 1 4 2 3)) '(1 2 3 4 5))\n",
        "  (let ((ht (make-eq-hashtable)))\n",
        "    (hashtable-set! ht 'k 99)\n",
        "    (= (hashtable-ref ht 'k 0) 99))\n",
        "  (equal? (enum-set->list (color-set blue red)) '(red blue))\n",
        "  (let ((p (cons 1 2)) (s (string-copy \"ab\")))\n",
        "    (set-car! p 7) (string-fill! s #\\x)\n",
        "    (and (= (car p) 7) (string=? s \"xx\")))\n",
        "  (= (force (delay (+ 20 22))) 42)\n",
        "  (= (eval '(let ((x 10)) (+ x 5)) (environment '(rnrs (6)))) 15))\n"
      ]
    in
      verifySourceAcrossVms (opts, 2, "data_smoke", src)
    end

  fun testDataStructsVmEquiv (opts : Lib.options) () =
    let
      val src = String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs control (6)) (rnrs unicode (6)) (rnrs lists (6)) (rnrs sorting (6))\n",
        "        (rnrs hashtables (6)) (rnrs enums (6)) (rnrs records syntactic (6))\n",
        "        (rnrs mutable-pairs (6)) (rnrs mutable-strings (6)))\n",
        "(define-enumeration suit (clubs diamonds hearts spades) suit-set)\n",
        "(define-record-type box (fields (mutable val)))\n",
        "(and\n",
        "  ;; lists\n",
        "  (equal? (find even? '(1 3 4 6)) 4)\n",
        "  (for-all < '(1 2 3) '(2 3 4) '(3 4 5))\n",
        "  (exists = '(1 2 3) '(4 2 6))\n",
        "  (let-values (((a b) (partition even? '(1 2 3 4 5)))) (and (equal? a '(2 4)) (equal? b '(1 3 5))))\n",
        "  (equal? (fold-right (lambda (x y acc) (cons (list x y) acc)) 'end '(1 2) '(a b)) '((1 a) (2 b) . end))\n",
        "  (equal? (remp even? '(1 2 3 4 5)) '(1 3 5))\n",
        "  (equal? (cons* 1 2 '(3 4)) '(1 2 3 4))\n",
        "  ;; sorting stability\n",
        "  (equal? (list-sort (lambda (a b) (< (car a) (car b))) '((2 . a) (1 . x) (2 . b) (1 . y)))\n",
        "          '((1 . x) (1 . y) (2 . a) (2 . b)))\n",
        "  (let ((v (vector '(2 . a) '(1 . x) '(2 . b))))\n",
        "    (vector-sort! (lambda (a b) (< (car a) (car b))) v)\n",
        "    (equal? (vector->list v) '((1 . x) (2 . a) (2 . b))))\n",
        "  ;; hashtables & hashing\n",
        "  (let ((ht (make-hashtable string-ci-hash string-ci=?))\n",
        "        (eqht (make-eq-hashtable))\n",
        "        (c1 (cons 1 '()))\n",
        "        (c2 (cons 1 (cons 1 '()))))\n",
        "    (set-cdr! c1 c1) (set-cdr! (cdr c2) c2)\n",
        "    (hashtable-set! ht \"Hello\" 42)\n",
        "    (hashtable-update! ht \"HELLO\" (lambda (n) (+ n 8)) 0)\n",
        "    (hashtable-set! eqht 'a 1)\n",
        "    (let ((imm (hashtable-copy ht)))\n",
        "      (and (= (hashtable-ref ht \"hello\" 0) 50)\n",
        "           (not (hashtable-mutable? imm))\n",
        "           (= (equal-hash c1) (equal-hash c2))\n",
        "           (= (hashtable-ref eqht 'a 0) 1))))\n",
        "  ;; enums & records & mutable strings\n",
        "  (let* ((b (make-box 10))\n",
        "         (s (string-copy \"abcd\"))\n",
        "         (u (make-enumeration '(red green blue red)))\n",
        "         (s1 ((enum-set-constructor u) '(red blue)))\n",
        "         (s2 ((enum-set-constructor u) '(green blue))))\n",
        "    (box-val-set! b 20)\n",
        "    (string-fill! s #\\!)\n",
        "    (and (= (box-val b) 20)\n",
        "         (string=? s \"!!!!\")\n",
        "         (eq? (suit hearts) 'hearts)\n",
        "         (equal? (enum-set->list (enum-set-intersection s1 s2)) '(blue))\n",
        "         (equal? (enum-set->list (suit-set spades clubs)) '(clubs spades)))))\n"
      ]
    in
      verifySourceAcrossVms (opts, 2, "data_structs_vm", src)
    end

  fun testCompositeRnrsVmEquiv (opts : Lib.options) () =
    let
      val src = String.concat [
        "#!r6rs\n",
        "(import (rnrs (6)))\n",
        "(define-enumeration color (red green blue) color-set)\n",
        "(define-record-type pt (fields x y))\n",
        "(let ((ht (make-eqv-hashtable))\n",
        "      (p (make-pt 3 4)))\n",
        "  (hashtable-set! ht 'p p)\n",
        "  (and (= (fold-left + 0 (list-sort < '(3 1 2))) 6)\n",
        "       (eq? (hashtable-ref ht 'p #f) p)\n",
        "       (= (pt-x p) 3)\n",
        "       (equal? (enum-set->list (color-set blue red)) '(red blue))\n",
        "       (= (fx+ 10 20) 30)\n",
        "       (fl=? (fl+ 1.5 2.5) 4.0)\n",
        "       (= (bitwise-and 15 6) 6)))\n"
      ]
    in
      verifySourceAcrossVms (opts, 1, "composite_rnrs_vm", src)
    end

  fun testEvalAndR5rsVmEquiv (opts : Lib.options) () =
    let
      val src = String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs control (6)) (rnrs exceptions (6)) (rnrs conditions (6))\n",
        "        (rnrs eval (6)) (rnrs r5rs (6)))\n",
        "(let ((env-all (environment '(rnrs (6))))\n",
        "      (null5 (null-environment 5))\n",
        "      (rep5 (scheme-report-environment 5))\n",
        "      (calls 0))\n",
        "  (let ((p (delay (begin (set! calls (+ calls 1)) (* 6 7)))))\n",
        "    (and\n",
        "      (= (force p) 42) (= (force p) 42) (= calls 1)\n",
        "      (= (quotient -13 4) -3) (= (remainder -13 4) -1) (= (modulo -13 4) 3)\n",
        "      (= (eval '(letrec ((f (lambda (n) (if (= n 0) 1 (* n (f (- n 1))))))) (f 5)) env-all) 120)\n",
        "      (= (eval '(letrec-syntax ((my-or (syntax-rules () ((_) #f) ((_ e) e) ((_ e1 e2 ...) (let ((t e1)) (if t t (my-or e2 ...))))))) (let ((t 99)) (my-or #f t 3))) env-all) 99)\n",
        "      (= (force (eval '(delay 77) null5)) 77)\n",
        "      (= (eval '(modulo -9 4) rep5) 3)\n",
        "      (guard (e ((syntax-violation? e) #t) (else #f)) (eval '(define bad 1) env-all) #f)\n",
        "      (guard (e ((assertion-violation? e) #t) (else #f)) (null-environment 4) #f))))\n"
      ]
    in
      verifySourceAcrossVms (opts, 1, "eval_r5rs_vm", src)
    end

  fun withOpts f () =
    let val opts = mkOpts () in
      (f opts (); cleanupTempDirs ())
      handle e => (cleanupTempDirs (); raise e)
    end

  val tests =
    Test.describe "scm/r6rs/data_vm_equiv" [
      Test.it "lists, sorting, hashtables, enums, mutable-* across ScmInterp, runevm (--jit=off/baseline/all/opt), runevm-stack" (withOpts testDataStructsVmEquiv),
      Test.it "composite (rnrs (6)) across ScmInterp, runevm (--jit=off/baseline/all/opt), runevm-stack" (withOpts testCompositeRnrsVmEquiv),
      Test.it "eval and r5rs across ScmInterp, runevm, runevm-stack" (withOpts testEvalAndR5rsVmEquiv)
    ]
end

structure R6rsDataVmEquivMain = Main (struct val name = "scm/r6rs/data_vm_equiv" val tests = R6rsDataVmEquivTest.tests end)
val () = R6rsDataVmEquivMain.main ()
