(* M10 integration tests: `bin/rlisp.eval.layer` delta emit, omission on non-eval
   programs, `ClSupport` stub errors when unlinked, and full end-to-end eval/load/
   compile/compile-file/macroexpand/read-eval + cross-boundary control tests across
   `runevm` Tiers 0/1/2, native code (`--native`) and `runevm-stack` at `-O0` and `-O2`. *)
structure EvalLayerTests =
struct
  val failures : string list ref = ref []

  fun fail (msg : string) : unit =
    (failures := msg :: !failures;
     print ("FAIL: " ^ msg ^ "\n"))

  fun assert (name : string, ok : bool) : unit =
    if ok then () else fail name

  fun assertEq (name : string, got : string, exp : string) : unit =
    if got = exp then ()
    else fail (name ^ ": expected [" ^ exp ^ "] got [" ^ got ^ "]")

  fun containsSub (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun loop i =
        if i + nn > nh then false
        else if String.substring (hay, i, nn) = needle then true
        else loop (i + 1)
    in
      nn = 0 orelse loop 0
    end

  fun assertContains (name : string, hay : string, needle : string) : unit =
    if containsSub (hay, needle) then ()
    else fail (name ^ ": expected substring [" ^ needle ^ "] in [" ^ hay ^ "]")

  fun shellQuote (s : string) : string =
    let
      val parts = String.fields (fn c => c = #"'") s
    in
      "'" ^ String.concatWith "'\"'\"'" parts ^ "'"
    end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun writeText (path : string, txt : string) : unit =
    let
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, txt);
      TextIO.closeOut outs
    end

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins
    in
      BinIO.closeIn ins;
      v
    end

  fun runCmdCapture (cmd : string) : bool * string =
    let
      val tmpOut = OS.FileSys.tmpName ()
      val fullCmd = "(" ^ cmd ^ ") > " ^ shellQuote tmpOut ^ " 2>&1"
      val status = OS.Process.system fullCmd
      val ok = OS.Process.isSuccess status
      val out = readText tmpOut handle _ => ""
      val _ = OS.FileSys.remove tmpOut handle _ => ()
    in
      (ok, out)
    end

  fun ensureDir (p : string) : unit =
    if OS.FileSys.isDir p handle _ => false then ()
    else OS.FileSys.mkDir p

  fun rmRf (p : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ shellQuote p))

  fun trim (s : string) : string =
    let
      fun ws c = c = #" " orelse c = #"\n" orelse c = #"\r" orelse c = #"\t"
      val n = String.size s
      fun lo i = if i < n andalso ws (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso ws (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun readLines (path : string) : string list =
    List.filter (fn l => l <> "")
      (map trim (String.tokens (fn c => c = #"\n") (readText path)))

  fun readUnitId (rbuPath : string) : string =
    let
      val v = readBytes rbuPath
      fun u32 idx =
        Word8.toInt (Word8Vector.sub (v, idx))
        + 256 * Word8.toInt (Word8Vector.sub (v, idx + 1))
        + 65536 * Word8.toInt (Word8Vector.sub (v, idx + 2))
        + 16777216 * Word8.toInt (Word8Vector.sub (v, idx + 3))
      val len = u32 16
    in
      Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 20, SOME len)))
    end

  fun resolveUnitPath (dir : string, entry : string) : string =
    if OS.FileSys.access (entry, []) then entry
    else
      let
        val p1 = OS.Path.concat (dir, entry)
      in
        if OS.FileSys.access (p1, []) then p1
        else OS.Path.concat (dir, OS.Path.file entry)
      end

  (* ---- 1. Emit & verify eval.layer delta in isolated tmpRoot (read-only on bin/) ---- *)

  fun testEmitAndVerifyEvalLayer (tmpRoot : string) : unit =
    let
      val stgDir = OS.Path.concat (tmpRoot, "eval_stage")
      val stgReg = OS.Path.concat (stgDir, "registers")
      val stgStk = OS.Path.concat (stgDir, "stack")
      val outEvalDir = OS.Path.concat (tmpRoot, "eval.layer")
      val outReg = OS.Path.concat (outEvalDir, "registers")
      val outStk = OS.Path.concat (outEvalDir, "stack")
      val _ = assert ("support.layer/registers/units exists",
        OS.FileSys.access ("bin/rlisp.support.layer/registers/units", []))
      val _ = assert ("support.layer/stack/units exists",
        OS.FileSys.access ("bin/rlisp.support.layer/stack/units", []))
      val _ = assert ("eval.layer/registers/units exists",
        OS.FileSys.access ("bin/rlisp.eval.layer/registers/units", []))
      val _ = assert ("eval.layer/stack/units exists",
        OS.FileSys.access ("bin/rlisp.eval.layer/stack/units", []))
      val _ = (rmRf stgDir; rmRf outEvalDir;
               ensureDir stgDir; ensureDir stgReg; ensureDir stgStk;
               ensureDir outEvalDir; ensureDir outReg; ensureDir outStk)
      val (okReg, out1) = runCmdCapture (
        "bin/rune --units --cache-dir lib/cache --emit-units " ^ shellQuote stgReg
        ^ " --build lib/language/lisp/runtime/eval_runtime.build -o "
        ^ shellQuote (OS.Path.concat (stgDir, "eval.reg.rbc")))
      val _ = assert ("emit eval_runtime registers: " ^ out1, okReg)
      val (okStk, out2) = runCmdCapture (
        "bin/rune --units --target=stack --cache-dir lib/cache --emit-units " ^ shellQuote stgStk
        ^ " --build lib/language/lisp/runtime/eval_runtime.build -o "
        ^ shellQuote (OS.Path.concat (stgDir, "eval.stack.rbc")))
      val _ = assert ("emit eval_runtime stack: " ^ out2, okStk)

      fun filterTarget (tgt : string) =
        let
          val supDir = "bin/rlisp.support.layer/" ^ tgt
          val stgT = OS.Path.concat (stgDir, tgt)
          val outT = OS.Path.concat (outEvalDir, tgt)
          val py =
            "python3 -c 'import os, shutil, struct, sys; "
            ^ "sup_dir, stg_dir, out_dir = sys.argv[1:4]; "
            ^ "read_id = lambda p: (lambda d: d[20:20+struct.unpack(\"<I\", d[16:20])[0]].decode(\"utf-8\"))(open(p, \"rb\").read()); "
            ^ "resolve = lambda d, l: l if os.path.exists(l) else (os.path.join(d, l) if os.path.exists(os.path.join(d, l)) else os.path.join(d, os.path.basename(l))); "
            ^ "sup_ids = {read_id(resolve(sup_dir, l.strip())) for l in open(os.path.join(sup_dir, \"units\")) if l.strip()}; "
            ^ "kept = []; "
            ^ "[ (kept.append(os.path.basename(p)), shutil.copy2(p, os.path.join(out_dir, os.path.basename(p)))) for p in (resolve(stg_dir, l.strip()) for l in open(os.path.join(stg_dir, \"units\")) if l.strip()) if read_id(p) not in sup_ids ]; "
            ^ "open(os.path.join(out_dir, \"units\"), \"w\").write(\"\".join(k + \"\\n\" for k in kept)); "
            ^ "assert len(kept) > 0, \"empty eval delta layer\"' "
            ^ shellQuote supDir ^ " " ^ shellQuote stgT ^ " " ^ shellQuote outT
          val (okF, outF) = runCmdCapture py
          val _ = assert ("delta-filter " ^ tgt ^ ": " ^ outF, okF)
          val supLines = readLines (OS.Path.concat (supDir, "units"))
          val evalLines = readLines (OS.Path.concat (outT, "units"))
          val supIds = map (fn l => readUnitId (resolveUnitPath (supDir, l))) supLines
          val evalIds = map (fn l => readUnitId (resolveUnitPath (outT, l))) evalLines
          val _ = assert (tgt ^ " eval delta non-empty", not (null evalLines))
          val _ = app (fn eid =>
            assert (tgt ^ " zero overlap with support.layer for " ^ eid,
              not (List.exists (fn sid => sid = eid) supIds))) evalIds
          val _ = app (fn reqSub =>
            assert (tgt ^ " eval.layer contains " ^ reqSub,
              List.exists (fn l => containsSub (l, reqSub)) evalLines))
            ["cl_reader", "cl_core", "cl_fasl", "cl_interp", "cl_expand", "cl_eval_bridge", "eval_entry"]
          val _ = app (fn badSub =>
            assert (tgt ^ " eval.layer excludes " ^ badSub,
              not (List.exists (fn l => containsSub (l, badSub)) evalLines)))
            ["initial", "epilogue", "cl_val", "cl_control", "cl_special", "cl_support", "support_entry", "cl_prims"]
        in
          ()
        end
    in
      filterTarget "registers";
      filterTarget "stack";
      rmRf stgDir;
      rmRf outEvalDir
    end

  (* ---- 2. Compiler + multi-VM runner helpers ---- *)

  val opt0Options : ClOpt.options = {
    assignConv = false,
    foldConstants = false,
    fuseMV = false,
    specializePrims = false,
    betaReduce = false,
    pruneDeadCont = false,
    analyzeEscapes = true,
    analyzeMV = true
  }

  (* a program's bytecode, and beside it, of the register bytecode, its
     native code, the executable `native`, which runAcrossVms runs *)
  fun compileAndLink (opts, program, target, outDir, rbcPath) : unit =
    let val exe = OS.Path.concat (outDir, "native") in
      ClToMid.compileAndLinkWhole (opts, program, rbcPath);
      if target <> "registers" then ()
      else
        (CompilerSettings.native := true;
         ClToMid.compileAndLinkWhole (opts, program, exe);
         MidNative.write (exe, Fail);
         CompilerSettings.native := false)
        handle e => (CompilerSettings.native := false; raise e)
    end

  fun compileClSrc
      (workDir : string,
       tag : string,
       src : string,
       tgtStr : string,
       optLevel : int,
       expectEval : bool) : string =
    let
      val _ = CompilerSettings.target := tgtStr
      val _ = Pass.level := optLevel
      val pkgReg = ClPackage.newRegistry ()
      val env = ClExpand.initialEnv pkgReg
      val expRes = ClExpand.expandCompileFileSource (env, tag ^ ".lisp", src)
      val optCfg = if optLevel = 0 then opt0Options else ClOpt.defaultOptions
      val optRes = ClOpt.optimize (optCfg, #program expRes)
      val _ = assertEq (tag ^ " isEvalReachable (" ^ tgtStr ^ " -O" ^ Int.toString optLevel ^ ")",
        Bool.toString (#evalReachable optRes), Bool.toString expectEval)
      val bundle = ClSupportAbi.loadBundle {
        supportDir = "bin/rlisp.support.layer/" ^ tgtStr,
        evalDir = SOME ("bin/rlisp.eval.layer/" ^ tgtStr),
        stdlibDir = NONE
      }
      val opts : ClToMid.options = {
        support = SOME (#support bundle),
        evalSupport = #eval bundle,
        optOptions = optCfg,
        importedFuns = [],
        entry = ClToMid.EntryPrint,
        initRuntime = true
      }
      val lowered = ClToMid.lower (opts, #program expRes)
      val _ = assertEq (tag ^ " lower.evalReachable (" ^ tgtStr ^ " -O" ^ Int.toString optLevel ^ ")",
        Bool.toString (#evalReachable lowered), Bool.toString expectEval)
      val outDir = OS.Path.concat (workDir, tag ^ "_" ^ tgtStr ^ "_O" ^ Int.toString optLevel)
      val _ = ensureDir outDir
      val rbcPath = OS.Path.concat (outDir, "prog.rbc")
      val _ = compileAndLink (opts, #program expRes, tgtStr, outDir, rbcPath)
    in
      if not expectEval then
        let
          val optsNoEval : ClToMid.options = {
            support = SOME (#support bundle),
            evalSupport = NONE,
            optOptions = optCfg,
            importedFuns = [],
            entry = ClToMid.EntryPrint,
            initRuntime = true
          }
          val rbcNoEval = OS.Path.concat (outDir, "prog_noeval.rbc")
          val _ = ClToMid.compileAndLinkWhole (optsNoEval, #program expRes, rbcNoEval)
          val bWith = readBytes rbcPath
          val bWithout = readBytes rbcNoEval
        in
          assert (tag ^ " (" ^ tgtStr ^ " -O" ^ Int.toString optLevel ^ ") support-only byte-identical when eval omitted",
            bWith = bWithout)
        end
      else
        let
          val unitRes = ClToMid.compileMidUnit {
            identity = tag ^ "_probe",
            lower = opts,
            lowered = lowered
          }
          val rbcAutoEval = OS.Path.concat (outDir, "prog_autoeval.rbc")
          val optsAutoEval : ClToMid.options = {
            support = SOME (#support bundle),
            evalSupport = NONE,
            optOptions = optCfg,
            importedFuns = [],
            entry = ClToMid.EntryPrint,
            initRuntime = true
          }
          val _ = ClToMid.compileAndLinkWhole (optsAutoEval, #program expRes, rbcAutoEval)
          val bWith = readBytes rbcPath
          val bAuto = readBytes rbcAutoEval
        in
          assert (tag ^ " (" ^ tgtStr ^ " -O" ^ Int.toString optLevel ^ ") auto-links eval.layer identically",
            bWith = bAuto);
          ignore unitRes
        end;
      rbcPath
    end

  fun runAcrossVms
      (workDir : string,
       name : string,
       rbcPath : string,
       tgtStr : string,
       expectedOut : string) : unit =
    if tgtStr = "registers" then
      let
        val vmCmds = [
          ("tier0", "bin/runevm --heap-limit 536870912 --jit=off " ^ shellQuote rbcPath),
          ("tier1", "bin/runevm --heap-limit 536870912 --jit=baseline --jit-calls=1 " ^ shellQuote rbcPath),
          ("tier2", "bin/runevm --heap-limit 536870912 --jit=all --jit-tier=2 " ^ shellQuote rbcPath),
          ("default", "bin/runevm --heap-limit 536870912 " ^ shellQuote rbcPath),
          ("native", "env RUNEVM_OPTIONS='--heap-limit 536870912' "
                     ^ shellQuote (OS.Path.joinDirFile {dir = OS.Path.dir rbcPath, file = "native"}))
        ]
      in
        app (fn (mode, cmd) =>
          let val (ok, out) = runCmdCapture cmd in
            assert (name ^ " [" ^ mode ^ "] exit 0: " ^ out, ok);
            assertEq (name ^ " [" ^ mode ^ "] output", trim out, trim expectedOut)
          end) vmCmds
      end
    else
      let
        val (ok, out) = runCmdCapture ("bin/runevm-stack --heap-limit 536870912 " ^ shellQuote rbcPath)
        val _ = assert (name ^ " [runevm-stack] exit 0: " ^ out, ok)
        val _ = assertEq (name ^ " [runevm-stack] output", trim out, trim expectedOut)
      in
        ()
      end

  (* ---- 3. Non-eval program + unlinked stub check ---- *)

  fun testNonEvalLayer (tmpRoot : string) : unit =
    let
      val src = "(defun add2 (a b) (+ a b)) (add2 20 22)"
      val _ = app (fn tgt =>
        app (fn optLvl =>
          let
            val rbcPath = compileClSrc (tmpRoot, "noneval", src, tgt, optLvl, false)
          in
            runAcrossVms (tmpRoot, "noneval-" ^ tgt ^ "-O" ^ Int.toString optLvl, rbcPath, tgt, "42")
          end) [0, 2])
        ["registers", "stack"]

      (* Probe compiled ONLY against runtime (zero eval.layer) verifying all 6 stub hooks fail cleanly *)
      val probeSml = OS.Path.concat (tmpRoot, "stub_probe.sml")
      val probeRbc = OS.Path.concat (tmpRoot, "stub_probe.rbc")
      val probeBody =
        "val () = ClSupport.rt_init ()\n"
        ^ "fun checkStub (nm, f) =\n"
        ^ "  (ignore (f ()); print (\"UNEXPECTED_OK:\" ^ nm ^ \"\\n\"))\n"
        ^ "  handle ClControl.ClCondition cond =>\n"
        ^ "    print (nm ^ \":\" ^ ClStream.formatSimple cond ^ \"\\n\")\n"
        ^ "val () = checkStub (\"eval\", fn () => ClSupport.rt_eval (ClVal.Fixnum 1))\n"
        ^ "val () = checkStub (\"load\", fn () => ClSupport.rt_load (Vector.fromList [ClVal.makeString \"x.lisp\"]))\n"
        ^ "val () = checkStub (\"compile\", fn () => ClSupport.rt_compile (Vector.fromList [ClVal.Nil]))\n"
        ^ "val () = checkStub (\"compile-file\", fn () => ClSupport.rt_compile_file (Vector.fromList [ClVal.makeString \"x.lisp\"]))\n"
        ^ "val () = checkStub (\"macroexpand\", fn () => ClSupport.rt_macroexpand (Vector.fromList [ClVal.Nil]))\n"
        ^ "val () = checkStub (\"read-eval\", fn () => ClSupport.rt_read_eval (ClVal.Fixnum 1))\n"
      val _ = writeText (probeSml, probeBody)
      val (okProbeComp, outProbeComp) = runCmdCapture (
        "bin/rune --library language/lisp --cache-dir lib/cache " ^ shellQuote probeSml ^ " -o " ^ shellQuote probeRbc)
      val _ = assert ("stub_probe compile: " ^ outProbeComp, okProbeComp)
      val (okProbeRun, outProbeRun) = runCmdCapture ("bin/runevm --heap-limit 536870912 " ^ shellQuote probeRbc)
      val _ = assert ("stub_probe run: " ^ outProbeRun, okProbeRun)
      val _ = app (fn nm =>
        assertContains ("stub_probe " ^ nm, outProbeRun, nm ^ ":"))
        ["eval", "load", "compile", "compile-file", "macroexpand", "read-eval"]

      (* Regression: non-eval CLI compilation succeeds without eval.layer (stdlib and --no-stdlib) *)
      val noEvalSrc = OS.Path.concat (tmpRoot, "noeval_cli.lisp")
      val noEvalStdRbc = OS.Path.concat (tmpRoot, "noeval_std.rbc")
      val noEvalNoStdRbc = OS.Path.concat (tmpRoot, "noeval_nostd.rbc")
      val missingEvalDir = OS.Path.concat (tmpRoot, "nonexistent_eval_layer")
      val _ = writeText (noEvalSrc, "(defun main () (write-line \"NOEVAL\"))\n(main)\n")
      val (okNoEvalStd, outNoEvalStd) = runCmdCapture (
        "env -u GC_STRESS -u RLISP_STORE bin/rlisp --no-store --eval-support "
        ^ shellQuote missingEvalDir ^ " -o " ^ shellQuote noEvalStdRbc ^ " " ^ shellQuote noEvalSrc)
      val _ = assert ("non-eval CLI stdlib with missing --eval-support: " ^ outNoEvalStd, okNoEvalStd)
      val (okRunStd, outRunStd) = runCmdCapture ("bin/runevm --heap-limit 536870912 " ^ shellQuote noEvalStdRbc)
      val _ = assert ("non-eval CLI stdlib run: " ^ outRunStd, okRunStd)
      val _ = assertEq ("non-eval CLI stdlib output", trim outRunStd, "NOEVAL")

      val (okNoEvalNoStd, outNoEvalNoStd) = runCmdCapture (
        "env -u GC_STRESS -u RLISP_STORE bin/rlisp --no-stdlib --no-snapshot --no-store --eval-support "
        ^ shellQuote missingEvalDir ^ " -o " ^ shellQuote noEvalNoStdRbc ^ " " ^ shellQuote noEvalSrc)
      val _ = assert ("non-eval CLI --no-stdlib with missing --eval-support: " ^ outNoEvalNoStd, okNoEvalNoStd)
      val (okRunNoStd, outRunNoStd) = runCmdCapture ("bin/runevm --heap-limit 536870912 " ^ shellQuote noEvalNoStdRbc)
      val _ = assert ("non-eval CLI --no-stdlib run: " ^ outRunNoStd, okRunNoStd)
      val _ = assertEq ("non-eval CLI --no-stdlib output", trim outRunNoStd, "NOEVAL")
    in
      ()
    end

  (* ---- 4. Eval-reachable end-to-end tests ---- *)

  fun testEvalCase
      (tmpRoot : string,
       tag : string,
       src : string,
       expectedOut : string,
       targets : string list,
       optLevels : int list) : unit =
    app (fn tgt =>
      app (fn optLvl =>
        let
          val rbcPath = compileClSrc (tmpRoot, tag, src, tgt, optLvl, true)
          val tgtName = if tgt = "registers" then "reg" else "stk"
        in
          runAcrossVms (tmpRoot, tag ^ "-" ^ tgtName ^ "-O" ^ Int.toString optLvl, rbcPath, tgt, expectedOut)
        end) optLevels) targets

  fun testEvalReachableSuite (tmpRoot : string) : unit =
    let
      val lispModSrc = OS.Path.concat (tmpRoot, "fasl_mod.lisp")
      val rlfModPath = OS.Path.concat (tmpRoot, "fasl_mod.rlf")
      val lispLoadSrc = OS.Path.concat (tmpRoot, "plain_mod.lisp")
      val _ = writeText (lispModSrc, "(defun fasl-add (x) (+ x 32))")
      val _ = writeText (lispLoadSrc, "(defun loaded-add (x) (+ x 12))")
      val allTargets = ["registers", "stack"]
      val allOpts = [0, 2]

      (* 1. Basic eval + FunRef #'eval + cross-boundary funcall *)
      val srcBasicFuncall =
        "(let* (\n"
        ^ "  (r1 (eval '(+ 40 2)))\n"
        ^ "  (r2 (funcall #'eval '(+ 19 23)))\n"
        ^ "  (c-add (lambda (x) (+ x 2)))\n"
        ^ "  (r3 (eval (list 'funcall c-add 40)))\n"
        ^ "  (i-mul (eval '(lambda (x) (* x 2))))\n"
        ^ "  (r4 (funcall i-mul 21))\n"
        ^ "  (r5 (progn (eval '(defun bridge-add (a b) (+ a b))) (bridge-add 19 23)))\n"
        ^ ")\n"
        ^ "  (list r1 r2 r3 r4 r5))\n"
      val _ = testEvalCase (tmpRoot, "eval_basic", srcBasicFuncall, "(42 42 42 42 42)", allTargets, allOpts)

      (* 2. compile + compile-file (RLF1 FASL) + load (.rlf and .lisp) *)
      val srcCompileFasl =
        "(let* (\n"
        ^ "  (cfn (compile nil '(lambda (x) (+ x 5))))\n"
        ^ "  (r6 (funcall cfn 37))\n"
        ^ "  (r7 (progn (compile 'm10-mul3 '(lambda (x) (* x 3))) (m10-mul3 14)))\n"
        ^ "  (_cf (compile-file \"" ^ lispModSrc ^ "\" :output-file \"" ^ rlfModPath ^ "\"))\n"
        ^ "  (_l1 (load \"" ^ rlfModPath ^ "\"))\n"
        ^ "  (r8 (fasl-add 10))\n"
        ^ "  (_l2 (load \"" ^ lispLoadSrc ^ "\"))\n"
        ^ "  (r9 (loaded-add 30))\n"
        ^ ")\n"
        ^ "  (list r6 r7 r8 r9))\n"
      val _ = OS.FileSys.remove rlfModPath handle _ => ()
      val _ = testEvalCase (tmpRoot, "eval_compile_fasl", srcCompileFasl, "(42 42 42 42)", allTargets, allOpts)
      val faslBytes = readBytes rlfModPath
      val magic =
        if Word8Vector.length faslBytes >= 4 then
          Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (faslBytes, 0, SOME 4)))
        else ""
      val _ = assertEq ("eval_compile_fasl RLF1 magic", magic, "RLF1")

      (* 3. macroexpand / macroexpand-1 + #. read-eval *)
      val srcMacroRead =
        "(let* (\n"
        ^ "  (_m1 (eval '(defmacro m10-twice (x) (list '+ x x))))\n"
        ^ "  (_m2 (eval '(defmacro m10-wrap (x) (list 'm10-twice x))))\n"
        ^ "  (me1 (macroexpand-1 '(m10-wrap 21)))\n"
        ^ "  (me2 (macroexpand '(m10-wrap 21)))\n"
        ^ "  (r10 (if (and (eq (car me1) 'm10-twice) (eq (car me2) '+)) (eval '(m10-wrap 21)) 0))\n"
        ^ "  (r11 (read-from-string \"#.(+ 40 2)\"))\n"
        ^ ")\n"
        ^ "  (list r10 r11))\n"
      val _ = testEvalCase (tmpRoot, "eval_macro_read", srcMacroRead, "(42 42)", allTargets, allOpts)

      (* 4. Cross-boundary SPECIAL bindings, catch/throw, unwind-protect, block/return-from *)
      val _ = testEvalCase (tmpRoot, "eval_dyn_spec1",
        "(defvar *m10-dyn* 100)\n(let ((*m10-dyn* 42)) (eval '*m10-dyn*))",
        "42", allTargets, allOpts)
      val _ = testEvalCase (tmpRoot, "eval_dyn_spec2",
        "(defvar *m10-dyn2* 100)\n(defun read-dyn2 () *m10-dyn2*)\n(eval '(let ((*m10-dyn2* 42)) (read-dyn2)))",
        "42", allTargets, allOpts)
      val _ = testEvalCase (tmpRoot, "eval_dyn_catch1",
        "(let ((cuw 0))\n  (let ((v (catch 'tag-a (unwind-protect (eval '(throw 'tag-a 42)) (setq cuw 7)))))\n    (list v cuw)))",
        "(42 7)", allTargets, allOpts)
      val _ = testEvalCase (tmpRoot, "eval_dyn_catch2",
        "(defun compiled-thrower (tag val) (throw tag val))\n(eval '(let ((uw 0)) (+ (catch 'tag-b (unwind-protect (compiled-thrower 'tag-b 35) (setq uw 7))) uw)))",
        "42", allTargets, allOpts)
      val _ = testEvalCase (tmpRoot, "eval_dyn_block",
        "(defun compiled-apply-it (fn) (funcall fn))\n(eval '(block b1 (compiled-apply-it (lambda () (return-from b1 42))) 0))",
        "42", allTargets, allOpts)

      (* 4b. Symbol function designators across compiled <-> eval + Brent deep cycle *)
      val srcSymAndCycle =
        "(defun c1-comp-fn (x) (+ x 35))\n"
        ^ "(let* (\n"
        ^ "  (a (funcall '+ 1 2))\n"
        ^ "  (b (apply '+ '(3 4)))\n"
        ^ "  (c (eval '(funcall 'c1-comp-fn 7)))\n"
        ^ "  (d (progn (eval '(defun c1-eval-fn (x) (+ x 10))) (funcall 'c1-eval-fn 32)))\n"
        ^ "  (c3 (cons 3 nil))\n"
        ^ "  (cyc (cons 1 (cons 2 c3)))\n"
        ^ "  (_ (rplacd c3 cyc))\n"
        ^ "  (chain cyc)\n"
        ^ "  (_2 (labels ((prepend (n acc) (if (<= n 0) acc (prepend (- n 1) (cons n acc))))) (setq chain (prepend 70 chain))))\n"
        ^ "  (len (eval (list 'labels\n"
        ^ "                   (list (list 'acyclic '(slow fast)\n"
        ^ "                               '(if (not (consp fast)) t\n"
        ^ "                                    (if (not (consp (cdr fast))) t\n"
        ^ "                                        (if (eq slow fast) nil\n"
        ^ "                                            (acyclic (cdr slow) (cdr (cdr fast))))))))\n"
        ^ "                   (list 'if (list 'consp (list 'quote chain))\n"
        ^ "                         (list 'acyclic (list 'quote chain) (list 'cdr (list 'quote chain)))\n"
        ^ "                         t))))\n"
        ^ "  (deep75 (let ((c3b (cons 'c nil)) (tail nil))\n"
        ^ "            (setq tail (cons 'a (cons 'b c3b)))\n"
        ^ "            (rplacd c3b tail)\n"
        ^ "            (labels ((prep (n acc) (if (<= n 0) acc (prep (- n 1) (cons n acc))))) (prep 75 tail))))\n"
        ^ "  (v2i-fn (eval '(lambda (x) (list (eq (nthcdr 75 x) (nthcdr 78 x)) (car (nthcdr 75 x)) (car (nthcdr 78 x))))))\n"
        ^ "  (v2i-ok (funcall v2i-fn deep75))\n"
        ^ ")\n"
        ^ "  (list a b c d len v2i-ok))\n"
      val _ = testEvalCase (tmpRoot, "eval_sym_and_cycle", srcSymAndCycle, "(3 7 42 42 NIL (T A A))", allTargets, allOpts)

      (* 5. Cross-boundary handler-bind + restart-bind/invoke-restart via ClCore *)
      val _ =
        let
          val sp = ClCore.noSpan
          fun clRef nm : ClCore.sym_ref = {pkg = SOME "COMMON-LISP", name = nm}
          fun usrRef nm : ClCore.sym_ref = {pkg = SOME "COMMON-LISP-USER", name = nm}
          val nxt = ref 5000
          fun freshV () = (nxt := !nxt + 1; !nxt)
          fun freshL () = (nxt := !nxt + 1; !nxt)
          fun lam (args, body) =
            ClCore.Lam {
              id = freshL (),
              name = NONE,
              spec = ClCore.simpleLambdaSpec args,
              body = body,
              span = sp
            }
          fun litSym sr = ClCore.Lit (ClCore.CSym sr)
          fun litFix n = ClCore.Lit (ClCore.CFix (IntInf.fromInt n))
          fun lst [] = ClCore.Lit ClCore.CNil
            | lst (x :: xs) = ClCore.PrimOp ("cons", [x, lst xs], sp)
          fun cList [] = ClCore.CNil
            | cList (x :: xs) = ClCore.CCons (x, cList xs)

          val vPairs = freshV ()
          val vThunk1 = freshV ()
          val vEntries = freshV ()
          val vThunk2 = freshV ()
          val vRName = freshV ()
          val vCond = freshV ()
          val vRst = freshV ()
          val vRVal = freshV ()
          val vErrC = freshV ()
          val vRV = freshV ()
          val vR17 = freshV ()
          val blkCompRb = freshL ()

          val evalIntRestartForm =
            cList [
              ClCore.CSym (clRef "BLOCK"),
              ClCore.CSym (usrRef "RB1"),
              cList [
                ClCore.CSym (usrRef "RB-WRAP"),
                cList [
                  ClCore.CSym (clRef "LIST"),
                  cList [
                    ClCore.CSym (clRef "LIST"),
                    cList [ClCore.CSym (clRef "QUOTE"), ClCore.CSym (usrRef "INT-FIX")],
                    cList [
                      ClCore.CSym (clRef "LAMBDA"),
                      cList [ClCore.CSym (usrRef "V")],
                      cList [
                        ClCore.CSym (clRef "RETURN-FROM"),
                        ClCore.CSym (usrRef "RB1"),
                        ClCore.CSym (usrRef "V")
                      ]
                    ]
                  ]
                ],
                cList [
                  ClCore.CSym (clRef "LAMBDA"),
                  ClCore.CNil,
                  cList [ClCore.CSym (clRef "ERROR"), ClCore.CStr "BOOM1"]
                ]
              ]
            ]

          val evalCompHandlerForm =
            cList [
              ClCore.CSym (usrRef "HB-WRAP"),
              cList [
                ClCore.CSym (clRef "LIST"),
                cList [
                  ClCore.CSym (clRef "CONS"),
                  cList [ClCore.CSym (clRef "QUOTE"), ClCore.CSym (clRef "ERROR")],
                  cList [
                    ClCore.CSym (clRef "LAMBDA"),
                    cList [ClCore.CSym (usrRef "C")],
                    cList [
                      ClCore.CSym (usrRef "INV-R"),
                      cList [
                        ClCore.CSym (usrRef "FIND-R"),
                        cList [ClCore.CSym (clRef "QUOTE"), ClCore.CSym (usrRef "COMP-FIX")],
                        ClCore.CSym (usrRef "C")
                      ],
                      ClCore.CFix (IntInf.fromInt 22)
                    ]
                  ]
                ]
              ],
              cList [
                ClCore.CSym (clRef "LAMBDA"),
                ClCore.CNil,
                cList [ClCore.CSym (usrRef "DO-COMP-RB")]
              ]
            ]

          val progCore : ClCore.program = {
            package = SOME "COMMON-LISP-USER",
            decls = [],
            init = ClCore.Progn [
              ClCore.PrimOp ("$defun", [litSym (usrRef "HB-WRAP"),
                lam ([vPairs, vThunk1], ClCore.PrimOp ("$handler-bind", [ClCore.LexRef vPairs, ClCore.LexRef vThunk1], sp))], sp),
              ClCore.PrimOp ("$defun", [litSym (usrRef "RB-WRAP"),
                lam ([vEntries, vThunk2], ClCore.PrimOp ("$restart-bind", [ClCore.LexRef vEntries, ClCore.LexRef vThunk2], sp))], sp),
              ClCore.PrimOp ("$defun", [litSym (usrRef "FIND-R"),
                lam ([vRName, vCond], ClCore.PrimOp ("$find-restart", [ClCore.LexRef vRName, ClCore.LexRef vCond], sp))], sp),
              ClCore.PrimOp ("$defun", [litSym (usrRef "INV-R"),
                lam ([vRst, vRVal], ClCore.PrimOp ("$invoke-restart", [ClCore.LexRef vRst, ClCore.LexRef vRVal], sp))], sp),
              ClCore.PrimOp ("$defun", [litSym (usrRef "DO-COMP-RB"),
                lam ([], ClCore.Block {
                  id = blkCompRb,
                  name = usrRef "COMP-BLK",
                  escapes = true,
                  body = ClCore.PrimOp ("$restart-bind", [
                    lst [lst [litSym (usrRef "COMP-FIX"),
                      lam ([vRV], ClCore.ReturnFrom {id = blkCompRb, value = ClCore.LexRef vRV, span = sp})]],
                    lam ([], ClCore.PrimOp ("error", [ClCore.Lit (ClCore.CStr "BOOM2")], sp))
                  ], sp),
                  span = sp
                })], sp),
              ClCore.Let ([
                (vR17, ClCore.PrimOp ("$handler-bind", [
                  lst [ClCore.PrimOp ("cons", [litSym (clRef "ERROR"),
                    lam ([vErrC], ClCore.PrimOp ("$invoke-restart", [
                      ClCore.PrimOp ("$find-restart", [litSym (usrRef "INT-FIX"), ClCore.LexRef vErrC], sp),
                      litFix 20
                    ], sp))], sp)],
                  lam ([], ClCore.App (ClCore.FunRef (ClCore.FunSym (clRef "EVAL")), [ClCore.Lit evalIntRestartForm], sp))
                ], sp))
              ],
              ClCore.PrimOp ("+", [
                ClCore.LexRef vR17,
                ClCore.App (ClCore.FunRef (ClCore.FunSym (clRef "EVAL")), [ClCore.Lit evalCompHandlerForm], sp)
              ], sp))
            ]
          }
        in
          app (fn tgt =>
            app (fn optLvl =>
              let
                val _ = CompilerSettings.target := tgt
                val _ = Pass.level := optLvl
                val optCfg = if optLvl = 0 then opt0Options else ClOpt.defaultOptions
                val bundle = ClSupportAbi.loadBundle {
                  supportDir = "bin/rlisp.support.layer/" ^ tgt,
                  evalDir = SOME ("bin/rlisp.eval.layer/" ^ tgt),
                  stdlibDir = NONE
                }
                val opts : ClToMid.options = {
                  support = SOME (#support bundle),
                  evalSupport = #eval bundle,
                  optOptions = optCfg,
                  importedFuns = [],
                  entry = ClToMid.EntryPrint,
                  initRuntime = true
                }
                val outDir = OS.Path.concat (tmpRoot, "eval_handlers_" ^ tgt ^ "_O" ^ Int.toString optLvl)
                val _ = ensureDir outDir
                val rbcPath = OS.Path.concat (outDir, "prog.rbc")
                val _ = compileAndLink (opts, progCore, tgt, outDir, rbcPath)
                val tgtName = if tgt = "registers" then "reg" else "stk"
              in
                runAcrossVms (tmpRoot, "eval_handlers-" ^ tgtName ^ "-O" ^ Int.toString optLvl, rbcPath, tgt, "42")
              end) allOpts) allTargets
        end
    in
      ()
    end

  val () =
    let
      val tmpRoot = OS.FileSys.tmpName () ^ "_m10"
    in
      ensureDir tmpRoot;
      testEmitAndVerifyEvalLayer tmpRoot;
      testNonEvalLayer tmpRoot;
      testEvalReachableSuite tmpRoot;
      rmRf tmpRoot;
      if null (!failures) then
        print "PASS: M10 eval layer tests\n"
      else
        (print ("FAILED: " ^ Int.toString (List.length (!failures)) ^ " assertion(s)\n");
         OS.Process.exit OS.Process.failure)
    end
end
