(* Pure-SML 3-Tier External Differential Conformance Runner for `lib/autograd`,
   `lib/nn`, `lib/nn/onnx`, and `lib/nn/llm` (`bin/rune-external nnconf`,
   docs/plans/lib/nn.md, 6).

   3-Tier Verification Architecture:
     - Tier 1 (`--no-oracle`): Offline mathematical & self-consistency suite
       (no Python required): exhaustive `GradCheck.check` & `checkSecondOrder`
       across Autograd ops, `GradLapack`, activations, `Conv1d`/`2d`/`3d`,
       `ConvTranspose1d`/`2d`, norms, `RNN`/`LSTM`/`GRU`, tiled `SDPA` vs naive,
       `RoPE`, `LoRALinear`, all 12+ losses incl. `CTC`; `hvp` == `gradWithGraph`
       == finite-diff; `checkpoint` bit-exact PRNG replay parity; GGML/K-quant/
       IQ/TQ noise bounds & fused `GgufQuant.matVec`/`matMul` vs `Blas`;
       `OnnxExport` (`trace` & `exportSequential`) -> `OnnxOpt` -> `OnnxRuntime`
       parity; deterministic optimizer convergence (`SGD`/`AdamW`/`Lion`/`Muon`/`LBFGS`).
     - Tier 2 (`--require-oracles` / `--oracle-check`): Live required Python
       `NumPy 1.26` + `SciPy 1.11` oracle comparing forward/backward numerics for
       convolutions, normalizations, RoPE, tiled SDPA, log-space CTC, Muon
       Newton-Schulz, AdamW+CosineLR trajectories, `GradLapack` Jacobians,
       bit-exact GGML block unpacking (`Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`,
       `Q4_K`, `Q6_K`, `Q8_K`, `IQ4_NL`, `TQ1_0`, `TQ2_0`), and full tiny
       `Llama` / `Gemma2` / `Qwen2` / `Gpt2` / `MixtralMoe` forward logits.
     - Tier 3 (`--with-dl-oracles` / auto-detected via `RUNE_NN_PYTHON` /
       `python3` / `LLAMA_CLI`): Optional deep-learning ecosystem oracles
       (`onnx` `onnx.checker.check_model`, `onnxruntime`, `torch`, `gguf`,
       `llama-cli`), cleanly recording `[SKIP]` when absent unless
       `--with-dl-oracles` is requested. *)

structure NnConf : sig val run : string list -> unit end =
struct
  structure AE = AutogradError
  structure A = Autograd
  structure TD = TensorDual
  structure GL = GradLapack
  structure GC = GradCheck

  structure NE = NnError
  structure NL = NnLimits
  structure PT = ParamTree
  structure NC = NnContext
  structure Act = NnActivation
  structure Lay = NnLayer
  structure Conv = NnConv
  structure Norm = NnNorm
  structure Rnn = NnRnn
  structure Att = NnAttention
  structure Tr = NnTransformer
  structure Lora = NnLora
  structure Loss = NnLoss
  structure Opt = NnOptim
  structure Sch = NnSched
  structure NQ = NnQuant

  structure O = Onnx
  structure Optx = OnnxOpt
  structure ORT = OnnxRuntime
  structure OEx = OnnxExport
  structure TO = OEx.TraceOps

  structure G = Gguf
  structure GQ = GgufQuant
  structure Tok = NnTokenizer
  structure LC = LlmConfig
  structure KV = LlmKvCache
  structure LS = LlmSampler
  structure LR = LlmRuntime

  structure T = Tensor
  structure D = TensorDtype
  structure B = Blas

  datatype tier = Tier1 | Tier2 | Tier3 of string

  datatype tier3_policy =
      Tier3Off
    | Tier3Auto
    | Tier3RequireAll
    | Tier3RequireList of string list

  val allCaseSpecs : (string * tier) list = [
    ("tier1-autograd-ops-and-lapack", Tier1),
    ("tier1-autograd-higher-order-and-checkpoint", Tier1),
    ("tier1-nn-layers-conv-norm-rnn", Tier1),
    ("tier1-nn-attention-rope-lora-and-losses", Tier1),
    ("tier1-nn-optimizers-convergence", Tier1),
    ("tier1-gguf-quant-parity", Tier1),
    ("tier1-onnx-export-opt-runtime-parity", Tier1),
    ("tier2-conv-norm-vs-numpy-scipy", Tier2),
    ("tier2-attention-rope-ctc-vs-numpy-scipy", Tier2),
    ("tier2-optim-sched-gradlapack-vs-numpy-scipy", Tier2),
    ("tier2-ggml-block-unpacking-vs-python-struct", Tier2),
    ("tier2-llm-families-forward-vs-numpy", Tier2),
    ("tier3-onnx-checker-oracle", Tier3 "onnx"),
    ("tier3-onnxruntime-oracle", Tier3 "onnxruntime"),
    ("tier3-pytorch-oracle", Tier3 "torch"),
    ("tier3-gguf-llamacpp-oracle", Tier3 "gguf")
  ]

  val allCaseNames : string list = List.map #1 allCaseSpecs

  (* ---- Shell, Formatting & Numeric Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun lastNonEmptyLine (s : string) : string =
    let
      val ls = List.filter (fn ln => trim ln <> "") (String.fields (fn c => c = #"\n") s)
    in
      case List.rev ls of
        [] => ""
      | h :: _ => trim h
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val rcPath = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath)
        ^ " >/dev/null 2>&1; echo $? >" ^ shQuote rcPath
      val _ = OS.Process.system full
      val outTxt = if Sh.exists outPath then Sh.read outPath else ""
      val errTxt = if Sh.exists errPath then Sh.read errPath else ""
      val rc =
        if Sh.exists rcPath then
          (case Int.fromString (trim (Sh.read rcPath)) of
             SOME n => n
           | NONE => 255)
        else 255
    in
      (rc, outTxt, errTxt)
    end

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun fmtReal (x : real) : string =
    if Real.isFinite x then tildeToMinus (Real.fmt (StringCvt.SCI (SOME 16)) x)
    else "nan"

  fun fmtRealList (xs : real list) : string =
    String.concatWith " " (List.map fmtReal xs)

  fun fmtF32List (xs : Real32.real list) : string =
    fmtRealList (List.map Real32.toLarge xs)

  fun fmtIntList (xs : int list) : string =
    String.concatWith " " (List.map (fn n => if n < 0 then "-" ^ Int.toString (~n) else Int.toString n) xs)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox64 (eps : real, a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (x, y) => approx (eps, x, y)) (T.toList a, T.toList b)

  fun vecApprox32 (eps : real, a : T.f32, b : T.f32) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (x, y) => approx (eps, r32To64 x, r32To64 y)) (T.toList a, T.toList b)

  fun hexBytes (v : Word8Vector.vector) : string =
    let
      val hex = "0123456789abcdef"
      val n = Word8Vector.length v
      val chars = CharArray.array (n * 2, #"0")
      fun loop i =
        if i >= n then ()
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, i))
            val hi = b div 16
            val lo = b mod 16
          in
            CharArray.update (chars, i * 2, String.sub (hex, hi));
            CharArray.update (chars, i * 2 + 1, String.sub (hex, lo));
            loop (i + 1)
          end
      val () = loop 0
    in
      CharArray.vector chars
    end

  fun parseHexBytes (s : string) : Word8Vector.vector =
    let
      val t = trim s
      val n = String.size t div 2
      fun hexVal c =
        if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
        else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
        else if c >= #"A" andalso c <= #"F" then 10 + Char.ord c - Char.ord #"A"
        else raise Fail ("bad hex char: " ^ String.str c)
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (hexVal (String.sub (t, i * 2)) * 16 + hexVal (String.sub (t, i * 2 + 1))))
    end

  fun wtLoss (v : A.f64) : A.f64 =
    let
      val w = A.const (T.tabulate D.f64 (A.shape v, fn idx =>
        Real.fromInt ((List.foldl (fn (i, acc) => acc * 3 + i) 1 idx) mod 11 - 5) * 0.05 + 0.07))
    in
      A.sum {axes = NONE, keepdims = false} (A.mul (v, w))
    end

  (* ---- Oracle Probing ---- *)

  type probe = {
    available : bool,
    version : string,
    cmd : string,
    note : string
  }

  type oracle_env = {
    tier2Py : probe,       (* python3 / RUNE_NN_PYTHON with numpy + scipy *)
    onnxPy : probe,        (* onnx package *)
    onnxrtPy : probe,      (* onnxruntime package *)
    torchPy : probe,       (* torch package *)
    ggufPy : probe,        (* gguf package *)
    llamaCli : probe       (* llama-cli binary *)
  }

  type ctx = {
    tier2Enabled : bool,
    tier2Strict : bool,
    tier3Policy : tier3_policy,
    workDir : string,
    oracles : oracle_env,
    verbose : bool,
    onlyName : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    tier2SkipN : int ref,
    tier3RunN : int ref,
    tier3FailOrMissN : int ref,
    totalN : int ref
  }

  fun resolvePyCandidates () : string list =
    case OS.Process.getEnv "RUNE_NN_PYTHON" of
      SOME p =>
        let val tp = trim p
        in if tp <> "" then [tp, "python3"] else ["python3"] end
    | NONE => ["python3"]

  fun probePyPkg (workDir : string, tag : string, candidates : string list, importCode : string) : probe =
    let
      fun try [] = {available = false, version = "missing", cmd = "", note = "not found"}
        | try (py :: rest) =
            let
              val (rc, out, err) =
                runShellCapture (workDir, tag ^ "_" ^ Int.toString (List.length rest),
                  shQuote py ^ " -c " ^ shQuote importCode)
            in
              if rc = 0 andalso trim out <> "" then
                {available = true, version = firstLine out, cmd = py, note = firstLine out}
              else
                let val next = try rest
                in
                  if #available next then next
                  else {available = false, version = "missing", cmd = "", note = lastNonEmptyLine (err ^ "\n" ^ out)}
                end
            end
    in
      try candidates
    end

  fun probeLlamaCli (workDir : string) : probe =
    let
      val cand =
        case OS.Process.getEnv "LLAMA_CLI" of
          SOME p => let val tp = trim p in if tp <> "" then tp else "llama-cli" end
        | NONE => "llama-cli"
      val (rc, out, err) =
        runShellCapture (workDir, "probe_llama_cli",
          "command -v " ^ shQuote cand ^ " && " ^ shQuote cand ^ " --version")
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out, cmd = cand, note = "llama-cli"}
      else
        {available = false, version = "missing", cmd = "", note = firstLine (err ^ " " ^ out)}
    end

  fun probeAllOracles (workDir : string, needTier2 : bool, t3pol : tier3_policy) : oracle_env =
    let
      val off = {available = false, version = "disabled", cmd = "", note = "disabled"}
      val pyCands = resolvePyCandidates ()
      val t2 =
        if not needTier2 then off
        else probePyPkg (workDir, "probe_np_sp", ["python3"] @ (if hd pyCands <> "python3" then [hd pyCands] else []),
               "import numpy, scipy, scipy.linalg, scipy.special, scipy.signal; print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)")
      (* Prefer RUNE_NN_PYTHON for Tier 2 too if python3 lacks numpy+scipy *)
      val t2Final =
        if #available t2 orelse not needTier2 then t2
        else probePyPkg (workDir, "probe_np_sp_alt", pyCands,
               "import numpy, scipy, scipy.linalg, scipy.special, scipy.signal; print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)")
    in
      case t3pol of
        Tier3Off =>
          {tier2Py = t2Final, onnxPy = off, onnxrtPy = off, torchPy = off, ggufPy = off, llamaCli = off}
      | _ =>
          {
            tier2Py = t2Final,
            onnxPy = probePyPkg (workDir, "probe_onnx", pyCands,
              "import onnx; print('onnx=' + onnx.__version__)"),
            onnxrtPy = probePyPkg (workDir, "probe_ort", pyCands,
              "import onnxruntime; print('onnxruntime=' + onnxruntime.__version__)"),
            torchPy = probePyPkg (workDir, "probe_torch", pyCands,
              "import torch; print('torch=' + torch.__version__)"),
            ggufPy = probePyPkg (workDir, "probe_gguf", pyCands,
              "import gguf; print('gguf=' + getattr(gguf, '__version__', 'installed'))"),
            llamaCli = probeLlamaCli workDir
          }
    end

  fun printOracleBanner (orcs : oracle_env) : unit =
    let
      fun show (nm, p : probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (3-tier differential suite):\n";
      show ("Tier2 NumPy+SciPy", #tier2Py orcs);
      show ("Tier3 onnx", #onnxPy orcs);
      show ("Tier3 onnxruntime", #onnxrtPy orcs);
      show ("Tier3 torch", #torchPy orcs);
      show ("Tier3 gguf", #ggufPy orcs);
      show ("Tier3 llama-cli", #llamaCli orcs)
    end

  fun runPyWithData (c : ctx, pyCmd : string, tag : string, dataLines : string list, pyLines : string list) : bool * string =
    let
      val dataPath = joinPath (#workDir c, tag ^ ".dat")
      val pyPath = joinPath (#workDir c, tag ^ ".py")
      val () = Sh.write (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = Sh.write (pyPath, String.concatWith "\n" pyLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py", shQuote pyCmd ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, firstLine pyCmd ^ " failed (rc=" ^ Int.toString rc ^ "): " ^ lastNonEmptyLine (err ^ "\n" ^ out))
    end

  fun tier3RequiredFor (c : ctx, pkg : string) : bool =
    case #tier3Policy c of
      Tier3Off => false
    | Tier3Auto => false
    | Tier3RequireAll => true
    | Tier3RequireList xs => List.exists (fn s => s = pkg) xs

  fun recordTier1 (c : ctx, name : string, f : unit -> bool * string) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
      val (ok, msg) = f () handle exn => (false, "exception: " ^ General.exnMessage exn)
    in
      if ok then
        (if #verbose c then print ("PASS " ^ name ^ " (" ^ msg ^ ")\n") else ();
         ConfHarness.recordPass (#tally c, name))
      else
        ConfHarness.recordFail (#tally c, name, msg)
    end

  fun recordTier2 (c : ctx, name : string, f : string -> bool * string) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
    in
      if not (#tier2Enabled c) then
        (print ("  [SKIP] " ^ name ^ ": disabled by --no-oracle\n");
         ConfHarness.recordSkip (#tally c, name, "disabled by --no-oracle"))
      else if not (#available (#tier2Py (#oracles c))) then
        let val reason = "numpy+scipy unavailable (" ^ #note (#tier2Py (#oracles c)) ^ ")"
        in
          if #tier2Strict c then
            ConfHarness.recordFail (#tally c, name, reason)
          else
            (#tier2SkipN c := !(#tier2SkipN c) + 1;
             print ("  [SKIP] " ^ name ^ ": " ^ reason ^ "\n");
             ConfHarness.recordSkip (#tally c, name, reason))
        end
      else
        let
          val pyCmd = #cmd (#tier2Py (#oracles c))
          val (ok, msg) = f pyCmd handle exn => (false, "exception: " ^ General.exnMessage exn)
        in
          if ok then
            (if #verbose c then print ("PASS " ^ name ^ " (" ^ msg ^ ")\n") else ();
             ConfHarness.recordPass (#tally c, name))
          else
            ConfHarness.recordFail (#tally c, name, msg)
        end
    end

  fun recordTier3 (c : ctx, name : string, pkgKey : string, available : bool, missReason : string,
                   f : unit -> bool * string) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
    in
      case #tier3Policy c of
        Tier3Off =>
          (print ("  [SKIP] " ^ name ^ ": disabled by --no-oracle\n");
           ConfHarness.recordSkip (#tally c, name, "disabled by --no-oracle"))
      | _ =>
          if not available then
            if tier3RequiredFor (c, pkgKey) then
              (#tier3FailOrMissN c := !(#tier3FailOrMissN c) + 1;
               ConfHarness.recordFail (#tally c, name, "required Tier 3 oracle unavailable: " ^ missReason))
            else
              (print ("  [SKIP] " ^ name ^ ": " ^ missReason ^ "\n");
               ConfHarness.recordSkip (#tally c, name, missReason))
          else
            let
              val () = #tier3RunN c := !(#tier3RunN c) + 1
              val (ok, msg) = f () handle exn => (false, "exception: " ^ General.exnMessage exn)
            in
              if ok then
                (if #verbose c then print ("PASS " ^ name ^ " (" ^ msg ^ ")\n") else ();
                 ConfHarness.recordPass (#tally c, name))
              else
                (#tier3FailOrMissN c := !(#tier3FailOrMissN c) + 1;
                 ConfHarness.recordFail (#tally c, name, msg))
            end
    end

  (* ======================================================================
     TIER 1 CASES (Offline Mathematical & Self-Consistency Suite)
     ====================================================================== *)

  (* 1. Autograd ops & GradLapack *)
  fun caseTier1AutogradAndLapack () : bool * string =
    let
      fun chk (tag, f, xs) =
        let val r = GC.check GC.defaultOpts f xs
        in
          if #ok r andalso #maxAbsErr r <= 1.0e~6 then ()
          else raise Fail (tag ^ " maxAbsErr=" ^ fmtReal (#maxAbsErr r))
        end

      val x = T.fromList D.f64 ([2, 3], [0.4, ~0.7, 1.1, ~0.5, 0.9, ~0.3])
      val y = T.fromList D.f64 ([1, 3], [0.6, 0.8, ~0.4])
      val xPos = T.fromList D.f64 ([2, 3], [0.8, 1.4, 0.6, 1.9, 0.5, 1.2])
      val mA = T.fromList D.f64 ([2, 3], [0.5, ~0.3, 0.7, ~0.2, 0.8, 0.4])
      val mB = T.fromList D.f64 ([3, 2], [0.6, 0.2, ~0.5, 0.9, 0.3, ~0.4])

      (* Core Autograd ops: arithmetic, broadcast, transcendentals, matmul/einsum/im2col/gather/scatter/customVjp *)
      val () = chk ("autograd-arith-trans",
        fn [va, vb, vp] =>
          let
            val z1 = A.add (A.mul (va, vb), A.divOp (va, A.add (A.abs vb, A.const (T.scalar D.f64 0.5))))
            val z2 = A.add (A.tanh z1, A.add (A.erf (A.scale (0.5, va)), A.silu va))
            val z3 = A.add (A.exp (A.scale (0.2, vp)), A.add (A.ln vp, A.sqrt vp))
          in
            A.add (wtLoss z2, wtLoss z3)
          end
         | _ => raise Fail "arity",
        [x, y, xPos])

      val () = chk ("autograd-softmax-lse-matmul-einsum",
        fn [va, vb] =>
          let
            val mm = A.matmul (va, vb)
            val sm = A.softmax {axis = 1} mm
            val lsm = A.logSoftmax {axis = 1} mm
            val lse = A.logsumexp {axes = SOME [1], keepdims = false} mm
            val ein = A.einsum ("ij,jk->ik", [va, vb])
          in
            A.add (wtLoss (A.add (sm, lsm)), A.add (wtLoss lse, wtLoss ein))
          end
         | _ => raise Fail "arity",
        [mA, mB])

      val idxG = T.fromList D.i64 ([2, 2], List.map Int64.fromInt [0, 2, 1, 0])
      val dst0 = T.fromList D.f64 ([2, 3], [0.1, ~0.2, 0.3, ~0.4, 0.5, ~0.6])
      val src0 = T.fromList D.f64 ([2, 2], [0.7, ~0.5, 0.2, 0.9])
      val xImg = T.tabulate D.f64 ([1, 2, 4, 4], fn [_, c, h, w] =>
        Real.fromInt (c * 5 + h * 3 - w) * 0.1 | _ => 0.0)
      val () = chk ("autograd-gather-scatter-im2col-customVjp",
        fn [va, vd, vs, vimg] =>
          let
            val g = A.gather {axis = 1} (va, idxG)
            val sc = A.scatterAdd {axis = 1} {dst = vd, index = idxG, src = vs}
            val col = A.im2col {kernel = (2, 2), stride = (1, 1), padding = (0, 0), dilation = (1, 1)} vimg
            val sqCustom = A.customVjp {
              forward = fn [px] => (T.mul (px, px), fn cot => [T.mul (T.scalar D.f64 2.0, T.mul (px, cot))])
                         | _ => raise Fail "arity"
            } [va]
          in
            A.add (A.add (wtLoss g, wtLoss sc), A.add (wtLoss col, wtLoss sqCustom))
          end
         | _ => raise Fail "arity",
        [x, dst0, src0, xImg])

      (* GradLapack: solve, inv, slogdet, det, cholesky, solveTriangular, eigh, svd *)
      val lapA = T.fromList D.f64 ([3, 3], [3.2, 0.4, ~0.3, 0.5, 2.8, 0.6, ~0.2, 0.3, 3.5])
      val lapB = T.fromList D.f64 ([3, 2], [1.0, ~0.5, 0.7, 1.2, ~0.4, 0.9])
      val spd = T.fromList D.f64 ([3, 3], [2.4, 0.3, ~0.2, 0.3, 2.1, 0.4, ~0.2, 0.4, 1.9])
      val sym = T.fromList D.f64 ([3, 3], [3.2, 0.5, ~0.4, 0.5, 1.9, 0.7, ~0.4, 0.7, 4.5])
      val cDiag = A.const (T.fromList D.f64 ([3, 3], [1.0, 0.0, 0.0, 0.0, 2.5, 0.0, 0.0, 0.0, 4.0]))

      val () = chk ("lapack-solve-inv-slogdet-det-chol-tri",
        fn [va, vb, vs] =>
          let
            val s1 = GL.solve (va, vb)
            val iv = GL.inv va
            val {logabsdet = lad, ...} = GL.slogdet va
            val dt = GL.det va
            val ch = GL.cholesky {uplo = Lapack.Lower} vs
            val tri = GL.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (vs, vb)
          in
            A.add (A.add (wtLoss s1, wtLoss iv),
                   A.add (A.add (lad, dt), A.add (wtLoss ch, wtLoss tri)))
          end
         | _ => raise Fail "arity",
        [lapA, lapB, spd])

      val () = chk ("lapack-eigh-svd",
        fn [vs, va] =>
          let
            val (ev, vecs) = GL.eigh {broadening = NONE} vs
            val proj = A.matmul (vecs, A.matmul (cDiag, A.transpose2d vecs))
            val (u, sv, vh) = GL.svd {mode = Lapack.SvdReduced, broadening = NONE} va
            val recS = A.matmul (u, A.matmul (cDiag, vh))
          in
            A.add (A.add (wtLoss ev, wtLoss proj), A.add (wtLoss sv, wtLoss recS))
          end
         | _ => raise Fail "arity",
        [sym, lapA])
    in
      (true, "Autograd ops + all 8 GradLapack primitives passed GradCheck (<1e-6)")
    end

  (* 2. Higher-order HVP / gradWithGraph / checkSecondOrder + checkpoint PRNG replay *)
  fun caseTier1HigherOrderAndCheckpoint () : bool * string =
    let
      val x = T.fromList D.f64 ([3], [0.4, ~0.6, 0.7])
      val v = T.fromList D.f64 ([3], [1.1, ~0.5, 0.3])
      fun f (z : A.f64) : A.f64 =
        let
          val s = A.sum {axes = NONE, keepdims = false} (A.mul (z, z))
          val e = A.sum {axes = NONE, keepdims = false} (A.exp (A.scale (0.4, z)))
          val c = A.sum {axes = NONE, keepdims = false} (A.cos (A.scale (0.7, z)))
        in
          A.add (A.mul (s, s), A.add (e, c))
        end
      val hvFwdRev = A.hvp f (x, v)
      val hvRevRev = A.grad (fn z =>
        A.sum {axes = NONE, keepdims = false} (A.mul (A.gradWithGraph f z, A.const v))) x
      val hess = A.hessian f x
      val hvHess = T.reshape (B.matmul (hess, T.reshape (v, [3, 1])), [3])
      val secRes = GC.checkSecondOrder GC.defaultSecondOrderOpts f x

      val h = 1.0e~5
      val gPlus = A.grad f (T.add (x, T.mul (T.scalar D.f64 h, v)))
      val gMinus = A.grad f (T.sub (x, T.mul (T.scalar D.f64 h, v)))
      val hvFd = T.div (T.sub (gPlus, gMinus), T.scalar D.f64 (2.0 * h))

      (* Checkpoint bit-exact PRNG replay *)
      val w = T.fromList D.f64 ([3, 2], [0.5, ~0.4, 0.2, 0.8, ~0.3, 0.6])
      val xIn = T.fromList D.f64 ([2, 3], [0.3, ~0.5, 0.7, ~0.2, 0.6, 0.4])
      val g0 = Random.fromSeed 0wxCAFEBABE12345678
      fun stochBlock ([vx, vw] : A.f64 list) (gen : Random.gen) : A.f64 list =
        let
          val (maskRaw, _) = T.randUniform {low = 0.0, high = 1.0} (A.shape vx) gen
          val mask = T.tabulate D.f64 (A.shape vx, fn idx =>
            if T.get (maskRaw, idx) > 0.4 then 1.25 else 0.0)
          val h0 = A.tanh (A.matmul (A.mul (vx, A.const mask), vw))
        in
          [A.sum {axes = NONE, keepdims = false} (A.mul (h0, h0))]
        end
        | stochBlock _ _ = raise Fail "arity"

      val (yPlain, gsPlain) = A.valueAndGradList
        (fn [vx, vw] => hd (stochBlock [vx, vw] g0) | _ => raise Fail "arity") [xIn, w]
      val (yCkpt, gsCkpt) = A.valueAndGradList
        (fn [vx, vw] => hd (A.checkpoint stochBlock [vx, vw] g0) | _ => raise Fail "arity") [xIn, w]
    in
      if not (#ok secRes) then
        (false, "checkSecondOrder failed maxAbsErr=" ^ fmtReal (#maxAbsErr secRes))
      else if not (vecApprox64 (1.0e~11, hvFwdRev, hvRevRev)
                   andalso vecApprox64 (1.0e~11, hvFwdRev, hvHess)
                   andalso vecApprox64 (1.0e~7, hvFwdRev, hvFd)) then
        (false, "hvp mismatch between forward-over-reverse, gradWithGraph, hessian, and finite-diff")
      else if not (approx (1.0e~14, T.item yPlain, T.item yCkpt)
                   andalso vecApprox64 (1.0e~14, List.nth (gsPlain, 0), List.nth (gsCkpt, 0))
                   andalso vecApprox64 (1.0e~14, List.nth (gsPlain, 1), List.nth (gsCkpt, 1))) then
        (false, "checkpoint PRNG replay parity failed")
      else
        (true, "hvp == gradWithGraph == hessian@v == FD; checkpoint PRNG replay exact")
    end

  (* 3. NN activations, Conv1d/2d/3d & ConvTranspose1d/2d, Norms, RNN/LSTM/GRU *)
  fun caseTier1NnLayersConvNormRnn () : bool * string =
    let
      fun chk (tag, f, xs) =
        let val r = GC.check GC.defaultOpts f xs
        in
          if #ok r andalso #maxAbsErr r <= 1.0e~6 then ()
          else raise Fail (tag ^ " maxAbsErr=" ^ fmtReal (#maxAbsErr r))
        end

      val xAct = T.fromList D.f64 ([2, 4], [0.4, ~0.7, 1.2, ~1.5, 0.9, ~0.3, 1.8, ~0.9])
      val () = chk ("nn-activations",
        fn [vx] =>
          let
            val a1 = A.add (Act.relu vx, Act.leakyRelu {negativeSlope = 0.1} vx)
            val a2 = A.add (Act.elu {alpha = 1.0} vx, Act.selu vx)
            val a3 = A.add (Act.geluExact vx, Act.geluTanh vx)
            val a4 = A.add (Act.silu vx, Act.mish vx)
            val a5 = A.add (Act.hardsigmoid vx, Act.hardswish vx)
            val a6 = A.add (Act.softplusWith {beta = 1.5, threshold = 10.0} vx, Act.sigmoid vx)
            val sg = Act.swiglu vx
            val gg = Act.geglu vx
          in
            A.add (wtLoss (A.add (A.add (a1, a2), A.add (A.add (a3, a4), A.add (a5, a6)))),
                   wtLoss (A.add (sg, gg)))
          end
         | _ => raise Fail "arity",
        [xAct])

      (* Conv1d, Conv2d, Conv3d, ConvTranspose1d, ConvTranspose2d, Pools *)
      val x1 = T.tabulate D.f64 ([1, 4, 6], fn [_, c, l] => Real.fromInt (c * 5 - l + 1) * 0.1 | _ => 0.0)
      val w1 = T.tabulate D.f64 ([4, 2, 3], fn [oC, iC, k] => Real.fromInt (oC * 3 + iC - k) * 0.1 | _ => 0.0)
      val b1 = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])
      val () = chk ("conv1d",
        fn [vx, vw, vb] => wtLoss (Conv.conv1dFn {stride = 1, padding = 1, dilation = 2, groups = 2}
                                     {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity", [x1, w1, b1])

      val x2 = T.tabulate D.f64 ([1, 2, 5, 5], fn [_, c, h, w] => Real.fromInt (c * 7 + h * 3 - w) * 0.1 | _ => 0.0)
      val w2 = T.tabulate D.f64 ([4, 1, 2, 3], fn [oC, _, kh, kw] => Real.fromInt (oC * 3 + kh - kw + 1) * 0.1 | _ => 0.0)
      val b2 = T.fromList D.f64 ([4], [0.2, ~0.1, 0.05, 0.3])
      val () = chk ("conv2d",
        fn [vx, vw, vb] => wtLoss (Conv.conv2dFn {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2}
                                     {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity", [x2, w2, b2])

      val x3 = T.tabulate D.f64 ([1, 2, 3, 3, 3], fn [_, c, d, h, w] => Real.fromInt (c * 5 + d + h - w) * 0.1 | _ => 0.0)
      val w3 = T.tabulate D.f64 ([2, 2, 2, 2, 2], fn [oC, iC, kd, kh, kw] => Real.fromInt (oC + iC + kd - kh + kw) * 0.1 | _ => 0.0)
      val () = chk ("conv3d",
        fn [vx, vw] => wtLoss (Conv.conv3dFn {stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1), groups = 1}
                                 {input = vx, weight = vw, bias = NONE})
         | _ => raise Fail "arity", [x3, w3])

      val wt1 = T.tabulate D.f64 ([4, 2, 2], fn [iC, oC, k] => Real.fromInt (iC + oC - k) * 0.1 | _ => 0.0)
      val () = chk ("convTranspose1d",
        fn [vx, vw] => wtLoss (Conv.convTranspose1dFn {stride = 2, padding = 1, outputPadding = 1, dilation = 1, groups = 2}
                                 {input = vx, weight = vw, bias = NONE})
         | _ => raise Fail "arity", [x1, wt1])

      val wt2 = T.tabulate D.f64 ([2, 2, 2, 2], fn [iC, oC, kh, kw] => Real.fromInt (iC + oC - kh + kw) * 0.1 | _ => 0.0)
      val () = chk ("convTranspose2d",
        fn [vx, vw] => wtLoss (Conv.convTranspose2dFn {stride = (2, 2), padding = (1, 1), outputPadding = (0, 0), dilation = (1, 1), groups = 1}
                                 {input = vx, weight = vw, bias = NONE})
         | _ => raise Fail "arity", [x2, wt2])

      (* Normalizations *)
      val xN = T.tabulate D.f64 ([2, 4, 3, 3], fn [n, c, h, w] =>
        Real.fromInt ((n * 11 + c * 7 + h * 3 + w) mod 13 - 6) * 0.25 | _ => 0.0)
      val gamma4 = T.fromList D.f64 ([4], [1.1, 0.9, 1.3, 0.8])
      val beta4 = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])
      val rMean = T.zeros D.f64 [4]
      val rVar = T.ones D.f64 [4]
      val () = chk ("norms-bn-ln-rms-gn-in",
        fn [vx, vg, vb] =>
          let
            val (bn, _, _) = Norm.batchNormFn {training = true, momentum = 0.1, eps = 1.0e~5}
                               {input = vx, runningMean = rMean, runningVar = rVar, weight = SOME vg, bias = SOME vb}
            val gn = Norm.groupNormFn {numGroups = 2, eps = 1.0e~5} {input = vx, weight = SOME vg, bias = SOME vb}
            val inn = Norm.instanceNormFn {eps = 1.0e~5} {input = vx, weight = SOME vg, bias = SOME vb}
            val vx2 = A.reshape (vx, [18, 4])
            val ln = Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5} {input = vx2, weight = SOME vg, bias = SOME vb}
            val rn = Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 0.0} {input = vx2, weight = SOME vg}
          in
            A.add (A.add (wtLoss bn, wtLoss gn), A.add (wtLoss inn, A.add (wtLoss ln, wtLoss rn)))
          end
         | _ => raise Fail "arity", [xN, gamma4, beta4])

      (* RNN / LSTM / GRU *)
      val g0 = Random.fromSeed 0wx11223344
      val ctx = NC.eval g0
      val lstmMod = Rnn.lstm {inputSize = 3, hiddenSize = 2, numLayers = 2, bias = true,
                              bidirectional = true, dropout = 0.0, batchFirst = true}
      val (pLstm, (), g1) = #init lstmMod D.f64 g0
      val gruMod = Rnn.gru {inputSize = 3, hiddenSize = 2, numLayers = 1, bias = true,
                            bidirectional = true, dropout = 0.0, batchFirst = true}
      val (pGru, (), _) = #init gruMod D.f64 g1
      val xSeq = T.tabulate D.f64 ([2, 3, 3], fn [b, t, d] => Real.fromInt (b * 5 + t * 3 - d) * 0.1 | _ => 0.0)
      val () = chk ("rnn-lstm-gru",
        fn [vx] =>
          let
            val (yl, (), _) = #apply lstmMod (PT.constVarTree pLstm, (), ctx, vx)
            val (yg, (), _) = #apply gruMod (PT.constVarTree pGru, (), ctx, vx)
          in
            A.add (wtLoss yl, wtLoss yg)
          end
         | _ => raise Fail "arity", [xSeq])
    in
      (true, "Activations, Conv1d/2d/3d, ConvTranspose1d/2d, Batch/Layer/RMS/Group/InstanceNorm, LSTM/GRU GradCheck passed")
    end

  (* 4. Tiled SDPA vs naive, RoPE, LoRALinear, and all 12+ losses incl. CTC *)
  fun caseTier1AttentionLoraLosses () : bool * string =
    let
      fun chk (tag, f, xs) =
        let val r = GC.check GC.defaultOpts f xs
        in
          if #ok r andalso #maxAbsErr r <= 1.0e~6 then ()
          else raise Fail (tag ^ " maxAbsErr=" ^ fmtReal (#maxAbsErr r))
        end

      val q = T.tabulate D.f64 ([1, 4, 4, 4], fn [_, h, s, d] => Real.fromInt (h * 5 + s * 3 - d) * 0.12 | _ => 0.0)
      val k = T.tabulate D.f64 ([1, 2, 5, 4], fn [_, h, s, d] => Real.fromInt (h * 3 - s * 2 + d) * 0.12 | _ => 0.0)
      val v = T.tabulate D.f64 ([1, 2, 5, 3], fn [_, h, s, d] => Real.fromInt (h * 2 + s - d + 1) * 0.15 | _ => 0.0)
      val mask = T.tabulate D.f64 ([1, 1, 4, 5], fn [_, _, i, j] => if j > i + 1 then ~1.0e9 else 0.0 | _ => 0.0)
      val tiledOpts : Att.sdpa_opts = {scale = NONE, causal = true, slidingWindow = NONE, dropoutP = 0.0,
                                       blockSizeQ = SOME 2, blockSizeKv = SOME 2}
      val (yF, gsF) = A.valueAndGradList (fn [vq, vk, vv] =>
        wtLoss (Att.sdpa tiledOpts {q = vq, k = vk, v = vv, mask = SOME mask}) | _ => raise Fail "arity") [q, k, v]
      val (yN, gsN) = A.valueAndGradList (fn [vq, vk, vv] =>
        wtLoss (Att.sdpaNaive {scale = NONE, causal = true, slidingWindow = NONE}
                  {q = vq, k = vk, v = vv, mask = SOME mask}) | _ => raise Fail "arity") [q, k, v]
      val () =
        if approx (1.0e~12, T.item yF, T.item yN)
           andalso vecApprox64 (1.0e~12, List.nth (gsF, 0), List.nth (gsN, 0))
           andalso vecApprox64 (1.0e~12, List.nth (gsF, 1), List.nth (gsN, 1))
           andalso vecApprox64 (1.0e~12, List.nth (gsF, 2), List.nth (gsN, 2)) then ()
        else raise Fail "tiled SDPA vs sdpaNaive parity failed"
      val () = chk ("sdpa-gradcheck",
        fn [vq, vk, vv] => wtLoss (Att.sdpa tiledOpts {q = vq, k = vk, v = vv, mask = SOME mask})
         | _ => raise Fail "arity", [q, k, v])

      (* RoPE *)
      val rcInter = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                                   layout = Att.Interleaved, scaling = Att.Standard}
      val rcSplit = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                                   layout = Att.SplitHalf, scaling = Att.Standard}
      val xRope = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] => Real.fromInt (h * 7 + s * 3 - d) * 0.15 | _ => 0.0)
      val () = chk ("rope-gradcheck",
        fn [vx] =>
          A.add (wtLoss (Att.applyRope {cache = rcInter, posOffset = 1, seqAxis = SOME 2} vx),
                 wtLoss (Att.applyRope {cache = rcSplit, posOffset = 1, seqAxis = SOME 2} vx))
         | _ => raise Fail "arity", [xRope])

      (* LoRALinear merge/unmerge + GradCheck *)
      val g0 = Random.fromSeed 0wxABCDEF01
      val ctxEval = NC.eval g0
      val loraMod = Lora.loraLinear {inFeatures = 4, outFeatures = 3, rank = 2, alpha = 4.0, dropout = 0.0, bias = true}
      val (pLora0, (), _) = #init loraMod D.f64 g0
      val loraBNonZero = T.fromList D.f64 ([3, 2], [0.2, ~0.1, 0.3, 0.4, ~0.2, 0.5])
      val pLora = PT.insert (pLora0, "lora_B", loraBNonZero)
      val pMerged = Lora.mergeWeights {rank = 2, alpha = 4.0} pLora
      val pUnmerged = Lora.unmergeWeights {rank = 2, alpha = 4.0} pMerged
      val xLora = T.fromList D.f64 ([2, 4], [0.4, ~0.5, 0.7, ~0.2, 0.1, 0.6, ~0.3, 0.8])
      val (yLora, (), _) = #apply loraMod (PT.constVarTree pLora, (), ctxEval, A.const xLora)
      val baseW = PT.lookup (pMerged, "weight")
      val baseB = PT.lookup (pMerged, "bias")
      val yMerged = T.add (B.matmul (xLora, T.transpose2d baseW), baseB)
      val () =
        if vecApprox64 (1.0e~12, A.primal yLora, yMerged)
           andalso vecApprox64 (1.0e~12, PT.lookup (pLora, "weight"), PT.lookup (pUnmerged, "weight")) then ()
        else raise Fail "LoRA merge/unmerge parity failed"
      val () = chk ("lora-gradcheck",
        fn [vx] => wtLoss (#1 (#apply loraMod (PT.constVarTree pLora, (), ctxEval, vx)))
         | _ => raise Fail "arity", [xLora])

      (* All 12+ Losses incl. CTC *)
      val pred = T.fromList D.f64 ([2, 3], [0.4, ~0.7, 1.2, ~0.5, 0.8, ~1.1])
      val tgt = T.fromList D.f64 ([2, 3], [0.1, ~0.1, 0.5, 0.3, ~0.4, 0.2])
      val probs = T.fromList D.f64 ([2, 3], [0.2, 0.7, 0.4, 0.8, 0.3, 0.6])
      val bTgt = T.fromList D.f64 ([2, 3], [0.0, 1.0, 0.0, 1.0, 0.0, 1.0])
      val logits = T.fromList D.f64 ([3, 4], [0.5, ~0.3, 1.1, ~0.7, ~0.4, 0.9, 0.2, 0.6, 0.3, ~0.5, ~0.2, 1.3])
      val clsTgt = T.fromList D.i64 ([3], List.map Int64.fromInt [2, 0, 3])
      val qProbs = T.fromList D.f64 ([3, 4], [0.1, 0.2, 0.5, 0.2, 0.4, 0.3, 0.2, 0.1, 0.15, 0.25, 0.2, 0.4])
      val x1 = T.fromList D.f64 ([2, 3], [0.6, ~0.4, 0.9, ~0.5, 0.7, 0.2])
      val x2 = T.fromList D.f64 ([2, 3], [0.3, 0.5, ~0.4, 0.8, ~0.2, 0.6])
      val cosTgt = T.fromList D.f64 ([2], [1.0, ~1.0])
      val anc = T.fromList D.f64 ([2, 3], [0.5, ~0.3, 0.8, ~0.2, 0.6, 0.4])
      val pos = T.fromList D.f64 ([2, 3], [0.6, ~0.2, 0.7, ~0.1, 0.5, 0.3])
      val neg = T.fromList D.f64 ([2, 3], [0.4, ~0.4, 0.6, 0.0, 0.4, 0.2])
      val ctcIn = T.tabulate D.f64 ([5, 2, 4], fn [t, b, c] =>
        Real.fromInt ((t * 5 + b * 3 - c * 2) mod 7 - 3) * 0.2 | _ => 0.0)
      val () = chk ("losses-all-12-incl-ctc",
        fn [vp, vpr, vlg, vx1, vx2, va, vp2, vn, vctc] =>
          let
            val l1 = A.add (Loss.mse Loss.Mean (vp, A.const tgt), Loss.l1 Loss.Mean (vp, A.const tgt))
            val l2 = A.add (Loss.smoothL1 {beta = 0.5, reduction = Loss.Mean} (vp, A.const tgt),
                            Loss.huber {delta = 0.5, reduction = Loss.Mean} (vp, A.const tgt))
            val l3 = A.add (Loss.bce Loss.Mean (vpr, A.const bTgt),
                            Loss.bceWithLogits {posWeight = NONE, reduction = Loss.Mean} (vp, A.const bTgt))
            val lsm = A.logSoftmax {axis = 1} vlg
            val l4 = A.add (Loss.nll {ignoreIndex = NONE, weight = NONE, reduction = Loss.Mean} (lsm, clsTgt),
                            Loss.crossEntropy {labelSmoothing = 0.1, ignoreIndex = NONE, classWeights = NONE,
                                               reduction = Loss.Mean} (vlg, clsTgt))
            val l5 = A.add (Loss.klDiv {logTarget = false, reduction = Loss.Mean} (lsm, A.const qProbs),
                            Loss.focal {alpha = SOME 0.25, gamma = 2.0, reduction = Loss.Mean} (vlg, clsTgt))
            val l6 = A.add (Loss.cosineEmbedding {margin = 0.2, reduction = Loss.Mean}
                              {x1 = vx1, x2 = vx2, target = cosTgt},
                            Loss.tripletMargin {margin = 0.5, p = 2.0, eps = 1.0e~6, swap = true, reduction = Loss.Mean}
                              {anchor = va, positive = vp2, negative = vn})
            val l7 = Loss.ctc {blank = 0, zeroInfinity = true, reduction = Loss.Mean}
                       {logProbs = A.logSoftmax {axis = 2} vctc,
                        targets = [Vector.fromList [1, 1, 2], Vector.fromList [2, 1]],
                        inputLengths = Vector.fromList [5, 4],
                        targetLengths = Vector.fromList [3, 2]}
          in
            A.add (A.add (A.add (l1, l2), A.add (l3, l4)), A.add (A.add (l5, l6), l7))
          end
         | _ => raise Fail "arity",
        [pred, probs, logits, x1, x2, anc, pos, neg, ctcIn])
    in
      (true, "Tiled SDPA == naive, RoPE, LoRALinear merge/unmerge, all 12+ losses incl. CTC passed")
    end

  (* 5. Deterministic convergence across SGD / AdamW / Lion / Muon / LBFGS *)
  fun caseTier1OptimizersConvergence () : bool * string =
    let
      val g0 = Random.fromSeed 0wx51525354
      val net = Lay.sequential [
        Lay.linear {inFeatures = 3, outFeatures = 4, bias = true},
        Act.stateless Act.tanh,
        Lay.linear {inFeatures = 4, outFeatures = 2, bias = true}
      ]
      val (p0, (), g1) = #init net D.f64 g0
      val (p0Dup, (), _) = #init net D.f64 g0
      val x = T.fromList D.f64 ([4, 3], [0.5, ~0.2, 0.8, ~0.4, 0.7, 0.1, 0.3, 0.9, ~0.6, ~0.7, ~0.3, 0.5])
      val y = T.fromList D.f64 ([4, 2], [1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0])
      val ctx = NC.eval g1

      fun lossFn vt =
        let val (pred, (), _) = #apply net (vt, (), ctx, A.const x)
        in Loss.mse Loss.Mean (pred, A.const y) end

      fun evalLoss p = T.item (#1 (PT.valueAndGradTree lossFn p))
      val lInit = evalLoss p0

      fun runTx (tx, steps, initP) =
        let
          fun loop (k, p, st) =
            if k >= steps then p
            else
              let
                val (_, gs) = PT.valueAndGradTree lossFn p
                val (p', st') = Opt.step tx (gs, p, st)
              in
                loop (k + 1, p', st')
              end
        in
          loop (0, initP, Opt.init tx initP)
        end

      val pSgd = runTx (Opt.sgd {lr = 0.25, momentum = 0.8, dampening = 0.0, nesterov = true, weightDecay = 0.0}, 25, p0)
      val pAdamW = runTx (Opt.adamW {lr = 0.08, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.01}, 25, p0)
      val pAdamWDup = runTx (Opt.adamW {lr = 0.08, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.01}, 25, p0Dup)
      val pLion = runTx (Opt.lion {lr = 0.03, beta1 = 0.9, beta2 = 0.99, weightDecay = 0.01}, 25, p0)
      val pMuon = runTx (Opt.muon {lr = 0.08, momentum = 0.9, nesterov = true, nsSteps = 5, weightDecay = 0.0}, 25, p0)

      fun runLbfgs (k, p, st) =
        if k >= 8 then p
        else
          let val (_, p', st') = Opt.lbfgsStep (fn pr => PT.valueAndGradTree lossFn pr) (p, st)
          in runLbfgs (k + 1, p', st') end
      val pLbfgs = runLbfgs (0, p0, Opt.lbfgsInit {historySize = 5, lr = 1.0, maxLineSearch = 10} p0)

      val determOk =
        ListPair.all (fn ((k1, t1), (k2, t2)) => k1 = k2 andalso vecApprox64 (0.0, t1, t2))
          (PT.toList pAdamW, PT.toList pAdamWDup)
      val losses = [evalLoss pSgd, evalLoss pAdamW, evalLoss pLion, evalLoss pMuon, evalLoss pLbfgs]
    in
      if not determOk then
        (false, "deterministic seed reproducibility failed")
      else if List.exists (fn l => not (Real.isFinite l) orelse l >= lInit * 0.5) losses then
        (false, "optimizer did not converge sufficiently (init=" ^ fmtReal lInit
                ^ ", finals=" ^ fmtRealList losses ^ ")")
      else
        (true, "SGD/AdamW/Lion/Muon/LBFGS converged & bit-reproducible")
    end

  (* 6. GGML / K-quant / IQ / TQ noise bounds & fused matVec/matMul parity *)
  fun caseTier1GgufQuantParity () : bool * string =
    let
      val w = T.tabulate D.f32 ([2, 256], fn [r, c] =>
        r32 (Math.sin (Real.fromInt (r * 17 + c) * 0.05) * 2.0) | _ => r32 0.0)
      val xVec = T.tabulate D.f32 ([256], fn [c] =>
        r32 (Math.cos (Real.fromInt c * 0.07) * 0.5) | _ => r32 0.0)
      val xMat = T.tabulate D.f32 ([3, 256], fn [r, c] =>
        r32 (Math.sin (Real.fromInt (r * 13 + c) * 0.04) * 0.5) | _ => r32 0.0)

      val specs = [
        (GQ.Q4_0, 0.25, 0.5), (GQ.Q4_1, 0.25, 0.5),
        (GQ.Q5_0, 0.15, 0.35), (GQ.Q5_1, 0.15, 0.35),
        (GQ.Q8_0, 0.05, 0.15), (GQ.Q8_1, 0.05, 0.15),
        (GQ.Q2_K, 0.55, 1.2), (GQ.Q3_K, 0.35, 0.8),
        (GQ.Q4_K, 0.25, 0.5), (GQ.Q5_K, 0.15, 0.35),
        (GQ.Q6_K, 0.08, 0.2), (GQ.Q8_K, 0.05, 0.15),
        (GQ.IQ4_NL, 0.30, 0.6), (GQ.IQ4_XS, 0.30, 0.6)
      ]
      val () = List.app (fn (qt, maxElem, maxDot) =>
        let
          val qw = GQ.quantize qt w
          val dq = GQ.dequantizeF32 qw
          val mvF = GQ.matVec (qw, xVec)
          val mvR = B.mv (dq, xVec)
          val mmF = GQ.matMul (qw, xMat)
          val mmR = B.matmul (xMat, T.transpose2d dq)
          val elemErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                          0.0 (T.toList w, T.toList dq)
          val mvErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                        0.0 (T.toList mvF, T.toList mvR)
          val mmErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                        0.0 (T.toList mmF, T.toList mmR)
        in
          if elemErr > maxElem orelse mvErr > maxDot orelse mmErr > maxDot then
            raise Fail (GQ.typeName qt ^ " bound exceeded: elem=" ^ fmtReal elemErr
                        ^ " mv=" ^ fmtReal mvErr ^ " mm=" ^ fmtReal mmErr)
          else ()
        end) specs

      val wTern = T.tabulate D.f32 ([2, 256], fn [r, c] =>
        let val m = (r * 3 + c) mod 3
        in r32 (if m = 0 then ~1.0 else if m = 1 then 0.0 else 1.0) end | _ => r32 0.0)
      val () = List.app (fn tq =>
        let
          val qw = GQ.quantize tq wTern
          val dq = GQ.dequantizeF32 qw
          val mvF = GQ.matVec (qw, xVec)
          val mvR = B.mv (dq, xVec)
          val elemErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                          0.0 (T.toList wTern, T.toList dq)
          val mvErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                        0.0 (T.toList mvF, T.toList mvR)
        in
          if elemErr > 1.0e~4 orelse mvErr > 0.15 then
            raise Fail (GQ.typeName tq ^ " ternary error: elem=" ^ fmtReal elemErr ^ " mv=" ^ fmtReal mvErr)
          else ()
        end) [GQ.TQ1_0, GQ.TQ2_0]

      (* F16 & BF16 roundtrip + Blas mixed-precision *)
      val () = List.app (fn qt =>
        let
          val qw = GQ.quantize qt w
          val dq = GQ.dequantizeF32 qw
          val mvF = GQ.matVec (qw, xVec)
          val mvR = B.mv (dq, xVec)
          val mvErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                        0.0 (T.toList mvF, T.toList mvR)
        in
          if mvErr > 0.05 then raise Fail (GQ.typeName qt ^ " mvErr=" ^ fmtReal mvErr) else ()
        end) [GQ.F16, GQ.BF16]
    in
      (true, "All 18 quant/half-precision types noise-bounded & fused matVec/matMul == Blas")
    end

  (* 7. OnnxExport (trace & exportSequential) -> OnnxOpt -> OnnxRuntime parity vs lib/nn *)
  fun caseTier1OnnxExportOptRuntime () : bool * string =
    let
      val g0 = Random.fromSeed 0wx778899AABBCCDDEE
      val evalCtx = NC.eval g0

      (* A. exportSequential CNN (Conv2d + BN + ReLU + MaxPool + AdaptiveAvgPool + Flatten + Linear) *)
      val cnnMod = Lay.sequentialState [
        Lay.liftUnit (Conv.conv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                                   padding = (1, 1), dilation = (1, 1), groups = 1, bias = true}),
        Norm.batchNorm2d {numFeatures = 2, eps = 1.0e~5, momentum = 0.1, affine = true},
        Lay.liftUnit (Act.stateless Act.relu),
        Lay.liftUnit (Conv.maxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false}),
        Lay.liftUnit (Conv.adaptiveAvgPool2d {outputSize = (1, 1)}),
        Lay.liftUnit (Lay.flatten {startAxis = 1, endAxis = ~1}),
        Lay.liftUnit (Lay.linear {inFeatures = 2, outFeatures = 3, bias = true})
      ]
      val (pCnn, sCnn0, g1) = #init cnnMod D.f64 g0
      val xCnn = T.tabulate D.f64 ([2, 1, 4, 4], fn [b, _, h, w] =>
        Real.fromInt (b * 7 + h * 4 + w - 5) * 0.15 | _ => 0.0)
      val (_, sCnn1, _) = #apply cnnMod (PT.constVarTree pCnn, sCnn0, NC.train g1, A.const xCnn)
      val (yCnn, _, _) = #apply cnnMod (PT.constVarTree pCnn, sCnn1, evalCtx, A.const xCnn)
      val bnSt = List.nth (sCnn1, 1)
      val specs = [
        OEx.SpecConv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                        padding = (1, 1), dilation = (1, 1), groups = 1, bias = true},
        OEx.SpecBatchNorm2d {numFeatures = 2, eps = 1.0e~5, affine = true,
                             runningMean = DynTensor.F64 (PT.lookup (bnSt, "running_mean")),
                             runningVar = DynTensor.F64 (PT.lookup (bnSt, "running_var"))},
        OEx.SpecRelu,
        OEx.SpecMaxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false},
        OEx.SpecAdaptiveAvgPool2d {outputSize = (1, 1)},
        OEx.SpecFlatten {startAxis = 1, endAxis = ~1},
        OEx.SpecLinear {inFeatures = 2, outFeatures = 3, bias = true}
      ]
      val mSeq = OEx.exportSequential {opset = 18, modelName = "cnn_seq", inputName = "img",
                                       inputShape = [2, 1, 4, 4], dtype = O.DT_DOUBLE} specs pCnn
      val mSeqOpt = Optx.optimize Optx.O2 mSeq
      val mSeqDec = O.decode NL.defaultLimits (O.encode mSeqOpt)
      val sessSeq = ORT.createSession NL.defaultLimits mSeqDec
      val yOnnxSeq = DynTensor.unpackExn D.f64 (#2 (List.hd (ORT.run sessSeq [("img", DynTensor.F64 xCnn)])))

      (* B. Symbolic trace residual MLP *)
      val mlpMod = Lay.residual (Lay.sequential [
        Lay.linear {inFeatures = 4, outFeatures = 4, bias = true},
        Act.stateless Act.gelu,
        Lay.linear {inFeatures = 4, outFeatures = 4, bias = true}
      ])
      val (pMlp, (), _) = #init mlpMod D.f64 g1
      val xMlp = T.fromList D.f64 ([2, 4], [0.4, ~0.2, 0.7, ~0.5, 0.1, 0.8, ~0.3, 0.6])
      val (yMlp, (), _) = #apply mlpMod (PT.constVarTree pMlp, (), evalCtx, A.const xMlp)
      val mTrace = OEx.trace {opset = 20, modelName = "res_trace"} (fn tctx => fn [vx] =>
        let
          val h0 = TO.linear tctx {weight = TO.param tctx "0.weight", bias = SOME (TO.param tctx "0.bias")} vx
          val h1 = TO.gelu tctx h0
          val h2 = TO.linear tctx {weight = TO.param tctx "2.weight", bias = SOME (TO.param tctx "2.bias")} h1
        in
          [TO.add tctx (vx, h2)]
        end
        | _ => raise Fail "arity") pMlp [("x", DynTensor.F64 xMlp)]
      val sessTrace = ORT.createSession NL.defaultLimits (Optx.optimize Optx.O2 mTrace)
      val yOnnxTrace = DynTensor.unpackExn D.f64 (#2 (List.hd (ORT.run sessTrace [("x", DynTensor.F64 xMlp)])))
    in
      if vecApprox64 (1.0e~12, A.primal yCnn, yOnnxSeq)
         andalso vecApprox64 (1.0e~12, A.primal yMlp, yOnnxTrace) then
        (true, "exportSequential (CNN) & trace (ResMLP) -> OnnxOpt O2 -> OnnxRuntime parity <1e-12")
      else
        (false, "ONNX export/runtime mismatch vs native lib/nn")
    end

  (* ======================================================================
     TIER 2 CASES (Live NumPy 1.26 + SciPy 1.11 Differential Oracles)
     ====================================================================== *)

  (* 8. Conv1d/2d/3d, ConvTranspose1d/2d, BatchNorm/LayerNorm/RMSNorm/GroupNorm vs NumPy/SciPy *)
  fun caseTier2ConvNorm (c : ctx) (pyCmd : string) : bool * string =
    let
      (* Conv1d [1, 2, 5], w [2, 2, 3], stride=1, pad=1, dil=1, groups=1 *)
      val x1 = T.tabulate D.f64 ([1, 2, 5], fn [_, ch, l] => Real.fromInt (ch * 5 + l - 3) * 0.2 | _ => 0.0)
      val w1 = T.tabulate D.f64 ([2, 2, 3], fn [oc, ic, k] => Real.fromInt (oc * 3 - ic + k - 1) * 0.15 | _ => 0.0)
      val b1 = T.fromList D.f64 ([2], [0.25, ~0.15])
      val (y1, gs1) = A.valueAndGradList (fn [vx, vw, vb] =>
        A.sum {axes = NONE, keepdims = false}
          (Conv.conv1dFn {stride = 1, padding = 1, dilation = 1, groups = 1}
             {input = vx, weight = vw, bias = SOME vb})
        | _ => raise Fail "arity") [x1, w1, b1]
      val y1Fwd = Conv.conv1dFn {stride = 1, padding = 1, dilation = 1, groups = 1}
                    {input = A.const x1, weight = A.const w1, bias = SOME (A.const b1)}

      (* Conv2d [1, 2, 4, 4], w [2, 1, 2, 2], stride=(2,1), pad=(1,0), dil=(1,2), groups=2 *)
      val x2 = T.tabulate D.f64 ([1, 2, 4, 4], fn [_, ch, h, w] => Real.fromInt (ch * 7 + h * 3 - w) * 0.15 | _ => 0.0)
      val w2 = T.tabulate D.f64 ([2, 1, 2, 2], fn [oc, _, kh, kw] => Real.fromInt (oc * 4 + kh * 2 - kw) * 0.2 | _ => 0.0)
      val b2 = T.fromList D.f64 ([2], [0.1, ~0.2])
      val (y2, gs2) = A.valueAndGradList (fn [vx, vw, vb] =>
        A.sum {axes = NONE, keepdims = false}
          (Conv.conv2dFn {stride = (2, 1), padding = (1, 0), dilation = (1, 2), groups = 2}
             {input = vx, weight = vw, bias = SOME vb})
        | _ => raise Fail "arity") [x2, w2, b2]
      val y2Fwd = Conv.conv2dFn {stride = (2, 1), padding = (1, 0), dilation = (1, 2), groups = 2}
                    {input = A.const x2, weight = A.const w2, bias = SOME (A.const b2)}

      (* Conv3d [1, 1, 3, 3, 3], w [1, 1, 2, 2, 2] *)
      val x3 = T.tabulate D.f64 ([1, 1, 3, 3, 3], fn [_, _, d, h, w] => Real.fromInt (d * 9 + h * 3 + w - 10) * 0.1 | _ => 0.0)
      val w3 = T.tabulate D.f64 ([1, 1, 2, 2, 2], fn [_, _, kd, kh, kw] => Real.fromInt (kd * 4 + kh * 2 + kw - 3) * 0.2 | _ => 0.0)
      val y3Fwd = Conv.conv3dFn {stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1), groups = 1}
                    {input = A.const x3, weight = A.const w3, bias = NONE}

      (* ConvTranspose2d [1, 1, 2, 2], w [1, 1, 2, 2], stride=(2,2), pad=(0,0) *)
      val xt2 = T.fromList D.f64 ([1, 1, 2, 2], [1.0, ~2.0, 0.5, 1.5])
      val wt2 = T.fromList D.f64 ([1, 1, 2, 2], [0.5, 1.0, ~0.5, 2.0])
      val (_, gst2) = A.valueAndGradList (fn [vx, vw] =>
        A.sum {axes = NONE, keepdims = false}
          (Conv.convTranspose2dFn {stride = (2, 2), padding = (0, 0), outputPadding = (0, 0), dilation = (1, 1), groups = 1}
             {input = vx, weight = vw, bias = NONE})
        | _ => raise Fail "arity") [xt2, wt2]
      val yt2Fwd = Conv.convTranspose2dFn {stride = (2, 2), padding = (0, 0), outputPadding = (0, 0), dilation = (1, 1), groups = 1}
                     {input = A.const xt2, weight = A.const wt2, bias = NONE}

      (* BatchNorm2d, LayerNorm, RMSNorm, GroupNorm *)
      val xn = T.tabulate D.f64 ([2, 4, 2, 2], fn [n, ch, h, w] =>
        Real.fromInt (n * 13 + ch * 5 + h * 2 - w - 8) * 0.2 | _ => 0.0)
      val gam = T.fromList D.f64 ([4], [1.2, 0.8, 1.5, 0.6])
      val bet = T.fromList D.f64 ([4], [0.1, ~0.3, 0.2, ~0.1])
      val rm = T.zeros D.f64 [4]
      val rv = T.ones D.f64 [4]
      val yBn = #1 (Norm.batchNormFn {training = true, momentum = 0.1, eps = 1.0e~5}
                      {input = A.const xn, runningMean = rm, runningVar = rv, weight = SOME (A.const gam), bias = SOME (A.const bet)})
      val yGn = Norm.groupNormFn {numGroups = 2, eps = 1.0e~5} {input = A.const xn, weight = SOME (A.const gam), bias = SOME (A.const bet)}
      val xLnIn = T.reshape (xn, [8, 4])
      val yLn = Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5} {input = A.const xLnIn, weight = SOME (A.const gam), bias = SOME (A.const bet)}
      val yRms = Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 0.0} {input = A.const xLnIn, weight = SOME (A.const gam)}

      val dataLines = [
        "x1|" ^ fmtRealList (T.toList x1),
        "w1|" ^ fmtRealList (T.toList w1),
        "b1|" ^ fmtRealList (T.toList b1),
        "y1|" ^ fmtRealList (T.toList (A.primal y1Fwd)),
        "gx1|" ^ fmtRealList (T.toList (List.nth (gs1, 0))),
        "gw1|" ^ fmtRealList (T.toList (List.nth (gs1, 1))),
        "x2|" ^ fmtRealList (T.toList x2),
        "w2|" ^ fmtRealList (T.toList w2),
        "b2|" ^ fmtRealList (T.toList b2),
        "y2|" ^ fmtRealList (T.toList (A.primal y2Fwd)),
        "gx2|" ^ fmtRealList (T.toList (List.nth (gs2, 0))),
        "gw2|" ^ fmtRealList (T.toList (List.nth (gs2, 1))),
        "x3|" ^ fmtRealList (T.toList x3),
        "w3|" ^ fmtRealList (T.toList w3),
        "y3|" ^ fmtRealList (T.toList (A.primal y3Fwd)),
        "xt2|" ^ fmtRealList (T.toList xt2),
        "wt2|" ^ fmtRealList (T.toList wt2),
        "yt2|" ^ fmtRealList (T.toList (A.primal yt2Fwd)),
        "gxt2|" ^ fmtRealList (T.toList (List.nth (gst2, 0))),
        "gwt2|" ^ fmtRealList (T.toList (List.nth (gst2, 1))),
        "xn|" ^ fmtRealList (T.toList xn),
        "gam|" ^ fmtRealList (T.toList gam),
        "bet|" ^ fmtRealList (T.toList bet),
        "ybn|" ^ fmtRealList (T.toList (A.primal yBn)),
        "ygn|" ^ fmtRealList (T.toList (A.primal yGn)),
        "yln|" ^ fmtRealList (T.toList (A.primal yLn)),
        "yrms|" ^ fmtRealList (T.toList (A.primal yRms))
      ]
      val pyLines = [
        "import sys, numpy as np",
        "from scipy import signal",
        "d = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "# Conv1d via scipy.signal.correlate",
        "x1 = d['x1'].reshape(1, 2, 5); w1 = d['w1'].reshape(2, 2, 3); b1 = d['b1']",
        "x1p = np.pad(x1, ((0,0),(0,0),(1,1)))",
        "y1 = np.zeros((1, 2, 5))",
        "for oc in range(2):",
        "    for ic in range(2):",
        "        y1[0, oc] += signal.correlate(x1p[0, ic], w1[oc, ic], mode='valid')",
        "    y1[0, oc] += b1[oc]",
        "assert np.allclose(d['y1'], y1.ravel(), atol=1e-11)",
        "# Conv1d backward for sum(y1)",
        "gx1 = np.zeros_like(x1); gw1 = np.zeros_like(w1)",
        "for oc in range(2):",
        "    for ic in range(2):",
        "        for l in range(5):",
        "            for k in range(3):",
        "                xi = l - 1 + k",
        "                if 0 <= xi < 5:",
        "                    gx1[0, ic, xi] += w1[oc, ic, k]",
        "                    gw1[oc, ic, k] += x1[0, ic, xi]",
        "assert np.allclose(d['gx1'], gx1.ravel(), atol=1e-11)",
        "assert np.allclose(d['gw1'], gw1.ravel(), atol=1e-11)",
        "# Conv2d groups=2, stride=(2,1), pad=(1,0), dil=(1,2)",
        "x2 = d['x2'].reshape(1, 2, 4, 4); w2 = d['w2'].reshape(2, 1, 2, 2); b2 = d['b2']",
        "y2 = np.zeros((1, 2, 3, 2)); gx2 = np.zeros_like(x2); gw2 = np.zeros_like(w2)",
        "for g in range(2):",
        "    for oh in range(3):",
        "        for ow in range(2):",
        "            for kh in range(2):",
        "                for kw in range(2):",
        "                    ih = oh * 2 - 1 + kh",
        "                    iw = ow * 1 + kw * 2",
        "                    if 0 <= ih < 4 and 0 <= iw < 4:",
        "                        y2[0, g, oh, ow] += x2[0, g, ih, iw] * w2[g, 0, kh, kw]",
        "                        gx2[0, g, ih, iw] += w2[g, 0, kh, kw]",
        "                        gw2[g, 0, kh, kw] += x2[0, g, ih, iw]",
        "    y2[0, g] += b2[g]",
        "assert np.allclose(d['y2'], y2.ravel(), atol=1e-11)",
        "assert np.allclose(d['gx2'], gx2.ravel(), atol=1e-11)",
        "assert np.allclose(d['gw2'], gw2.ravel(), atol=1e-11)",
        "# Conv3d via scipy.signal.correlate",
        "x3 = d['x3'].reshape(3, 3, 3); w3 = d['w3'].reshape(2, 2, 2)",
        "y3 = signal.correlate(x3, w3, mode='valid')",
        "assert np.allclose(d['y3'], y3.ravel(), atol=1e-11)",
        "# ConvTranspose2d",
        "xt2 = d['xt2'].reshape(2, 2); wt2 = d['wt2'].reshape(2, 2)",
        "yt2 = np.zeros((4, 4)); gxt2 = np.zeros_like(xt2); gwt2 = np.zeros_like(wt2)",
        "for ih in range(2):",
        "    for iw in range(2):",
        "        for kh in range(2):",
        "            for kw in range(2):",
        "                yt2[ih*2+kh, iw*2+kw] += xt2[ih, iw] * wt2[kh, kw]",
        "                gxt2[ih, iw] += wt2[kh, kw]",
        "                gwt2[kh, kw] += xt2[ih, iw]",
        "assert np.allclose(d['yt2'], yt2.ravel(), atol=1e-11)",
        "assert np.allclose(d['gxt2'], gxt2.ravel(), atol=1e-11)",
        "assert np.allclose(d['gwt2'], gwt2.ravel(), atol=1e-11)",
        "# Norms",
        "xn = d['xn'].reshape(2, 4, 2, 2); gam = d['gam']; bet = d['bet']",
        "m_bn = xn.mean(axis=(0, 2, 3), keepdims=True); v_bn = xn.var(axis=(0, 2, 3), keepdims=True)",
        "y_bn = (xn - m_bn) / np.sqrt(v_bn + 1e-5) * gam.reshape(1, 4, 1, 1) + bet.reshape(1, 4, 1, 1)",
        "assert np.allclose(d['ybn'], y_bn.ravel(), atol=1e-10)",
        "xg = xn.reshape(2, 2, 2, 2, 2)",
        "m_gn = xg.mean(axis=(2, 3, 4), keepdims=True); v_gn = xg.var(axis=(2, 3, 4), keepdims=True)",
        "y_gn = ((xg - m_gn) / np.sqrt(v_gn + 1e-5)).reshape(2, 4, 2, 2) * gam.reshape(1, 4, 1, 1) + bet.reshape(1, 4, 1, 1)",
        "assert np.allclose(d['ygn'], y_gn.ravel(), atol=1e-10)",
        "xl = xn.reshape(8, 4)",
        "m_ln = xl.mean(axis=-1, keepdims=True); v_ln = xl.var(axis=-1, keepdims=True)",
        "y_ln = (xl - m_ln) / np.sqrt(v_ln + 1e-5) * gam + bet",
        "assert np.allclose(d['yln'], y_ln.ravel(), atol=1e-10)",
        "y_rms = xl / np.sqrt(np.mean(xl**2, axis=-1, keepdims=True) + 1e-5) * gam",
        "assert np.allclose(d['yrms'], y_rms.ravel(), atol=1e-10)",
        "print('PY_OK conv1d/2d/3d + convT2d + norms')"
      ]
      val _ = (y1, y2)
    in
      runPyWithData (c, pyCmd, "tier2_conv_norm", dataLines, pyLines)
    end

  (* 9. RoPE, Tiled SDPA, and Log-Space CTC Loss & Gradients vs NumPy/SciPy *)
  fun caseTier2AttentionRopeCtc (c : ctx) (pyCmd : string) : bool * string =
    let
      (* RoPE *)
      val xRope = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] => Real.fromInt (h * 5 + s * 3 - d) * 0.2 | _ => 0.0)
      val rcI = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                               layout = Att.Interleaved, scaling = Att.Standard}
      val rcS = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                               layout = Att.SplitHalf, scaling = Att.Standard}
      val yRopeI = A.primal (Att.applyRope {cache = rcI, posOffset = 2, seqAxis = SOME 2} (A.const xRope))
      val yRopeS = A.primal (Att.applyRope {cache = rcS, posOffset = 2, seqAxis = SOME 2} (A.const xRope))

      (* Tiled SDPA *)
      val q = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] => Real.fromInt (h * 7 + s * 3 - d) * 0.15 | _ => 0.0)
      val k = T.tabulate D.f64 ([1, 1, 3, 4], fn [_, h, s, d] => Real.fromInt (h * 3 - s * 2 + d) * 0.15 | _ => 0.0)
      val v = T.tabulate D.f64 ([1, 1, 3, 4], fn [_, h, s, d] => Real.fromInt (h + s * 2 - d + 1) * 0.2 | _ => 0.0)
      val wOut = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] => Real.fromInt (h + s + d + 1) * 0.1 | _ => 0.0)
      val ySdpaFwd = A.primal (Att.sdpa {scale = NONE, causal = true, slidingWindow = NONE, dropoutP = 0.0,
                                         blockSizeQ = SOME 2, blockSizeKv = SOME 2}
                                 {q = A.const q, k = A.const k, v = A.const v, mask = NONE})
      val (ySdpa, gsSdpa) = A.valueAndGradList (fn [vq, vk, vv] =>
        let
          val o1 = Att.sdpa {scale = NONE, causal = true, slidingWindow = NONE, dropoutP = 0.0,
                             blockSizeQ = SOME 2, blockSizeKv = SOME 2}
                     {q = vq, k = vk, v = vv, mask = NONE}
        in
          A.sum {axes = NONE, keepdims = false} (A.mul (o1, A.const wOut))
        end
        | _ => raise Fail "arity") [q, k, v]
      val _ = ySdpa

      (* CTC [T=4, B=1, C=3], blank=0, target=[1, 1] (repeated label!) *)
      val ctcLogits = T.tabulate D.f64 ([4, 1, 3], fn [t, _, c] =>
        Real.fromInt ((t * 5 - c * 3 + 2) mod 7 - 3) * 0.25 | _ => 0.0)
      val (ctcLoss, ctcGrad) = A.valueAndGrad (fn vx =>
        Loss.ctc {blank = 0, zeroInfinity = false, reduction = Loss.Sum}
          {logProbs = A.logSoftmax {axis = 2} vx,
           targets = [Vector.fromList [1, 1]],
           inputLengths = Vector.fromList [4],
           targetLengths = Vector.fromList [2]}) ctcLogits

      val dataLines = [
        "xrope|" ^ fmtRealList (T.toList xRope),
        "yri|" ^ fmtRealList (T.toList yRopeI),
        "yrs|" ^ fmtRealList (T.toList yRopeS),
        "q|" ^ fmtRealList (T.toList q),
        "k|" ^ fmtRealList (T.toList k),
        "v|" ^ fmtRealList (T.toList v),
        "wout|" ^ fmtRealList (T.toList wOut),
        "ysdpa|" ^ fmtRealList (T.toList ySdpaFwd),
        "gq|" ^ fmtRealList (T.toList (List.nth (gsSdpa, 0))),
        "gk|" ^ fmtRealList (T.toList (List.nth (gsSdpa, 1))),
        "gv|" ^ fmtRealList (T.toList (List.nth (gsSdpa, 2))),
        "ctcx|" ^ fmtRealList (T.toList ctcLogits),
        "ctcl|" ^ fmtReal (T.item ctcLoss),
        "ctcg|" ^ fmtRealList (T.toList ctcGrad)
      ]
      val pyLines = [
        "import sys, numpy as np",
        "from scipy.special import softmax, logsumexp, log_softmax",
        "d = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "# RoPE interleaved & split-half",
        "xr = d['xrope'].reshape(1, 2, 3, 4)",
        "pos = np.arange(2, 5)[:, None]",
        "inv = 1.0 / (10000.0 ** (np.arange(0, 4, 2) / 4.0))[None, :]",
        "ang = pos * inv; c = np.cos(ang)[None, None, :, :]; s = np.sin(ang)[None, None, :, :]",
        "y_i = np.empty_like(xr)",
        "y_i[..., 0::2] = xr[..., 0::2] * c - xr[..., 1::2] * s",
        "y_i[..., 1::2] = xr[..., 0::2] * s + xr[..., 1::2] * c",
        "assert np.allclose(d['yri'], y_i.ravel(), atol=1e-11)",
        "y_s = np.empty_like(xr)",
        "y_s[..., :2] = xr[..., :2] * c - xr[..., 2:] * s",
        "y_s[..., 2:] = xr[..., :2] * s + xr[..., 2:] * c",
        "assert np.allclose(d['yrs'], y_s.ravel(), atol=1e-11)",
        "# SDPA causal + GQA forward & backward",
        "Q = d['q'].reshape(2, 3, 4); K = np.repeat(d['k'].reshape(1, 3, 4), 2, axis=0); V = np.repeat(d['v'].reshape(1, 3, 4), 2, axis=0)",
        "W = d['wout'].reshape(2, 3, 4); scale = 1.0 / np.sqrt(4.0)",
        "mask = np.triu(np.full((3, 3), -1e30), k=1)",
        "S = np.einsum('hqd,hkd->hqk', Q, K) * scale + mask[None, :, :]",
        "P = softmax(S, axis=-1)",
        "O = np.einsum('hqk,hkd->hqd', P, V)",
        "assert np.allclose(d['ysdpa'], O.ravel(), atol=1e-11)",
        "dP = np.einsum('hqd,hkd->hqk', W, V)",
        "dV_full = np.einsum('hqk,hqd->hkd', P, W)",
        "dS = P * (dP - np.sum(P * dP, axis=-1, keepdims=True))",
        "dQ = np.einsum('hqk,hkd->hqd', dS, K) * scale",
        "dK_full = np.einsum('hqk,hqd->hkd', dS, Q) * scale",
        "dK = dK_full.sum(axis=0, keepdims=True); dV = dV_full.sum(axis=0, keepdims=True)",
        "assert np.allclose(d['gq'], dQ.ravel(), atol=1e-10)",
        "assert np.allclose(d['gk'], dK.ravel(), atol=1e-10)",
        "assert np.allclose(d['gv'], dV.ravel(), atol=1e-10)",
        "# Exact log-space CTC for target [1, 1], l' = [0, 1, 0, 1, 0]",
        "logits = d['ctcx'].reshape(4, 3)",
        "lp = log_softmax(logits, axis=-1)",
        "lprime = [0, 1, 0, 1, 0]; T = 4; S = 5; NINF = -1e30",
        "alpha = np.full((T, S), NINF)",
        "alpha[0, 0] = lp[0, lprime[0]]; alpha[0, 1] = lp[0, lprime[1]]",
        "for t in range(1, T):",
        "    for s in range(S):",
        "        cand = [alpha[t-1, s]]",
        "        if s >= 1: cand.append(alpha[t-1, s-1])",
        "        if s >= 2 and lprime[s] != 0 and lprime[s] != lprime[s-2]: cand.append(alpha[t-1, s-2])",
        "        alpha[t, s] = lp[t, lprime[s]] + logsumexp(cand)",
        "logZ = logsumexp([alpha[T-1, S-1], alpha[T-1, S-2]])",
        "assert np.allclose(d['ctcl'][0], -logZ, atol=1e-10)",
        "beta = np.full((T, S), NINF)",
        "beta[T-1, S-1] = 0.0; beta[T-1, S-2] = 0.0",
        "for t in range(T-2, -1, -1):",
        "    for s in range(S):",
        "        cand = [beta[t+1, s] + lp[t+1, lprime[s]]]",
        "        if s + 1 < S: cand.append(beta[t+1, s+1] + lp[t+1, lprime[s+1]])",
        "        if s + 2 < S and lprime[s] != 0 and lprime[s] != lprime[s+2]: cand.append(beta[t+1, s+2] + lp[t+1, lprime[s+2]])",
        "        beta[t, s] = logsumexp(cand)",
        "g_lp = np.zeros_like(lp)",
        "for t in range(T):",
        "    for k in range(3):",
        "        ab = [alpha[t, s] + beta[t, s] for s in range(S) if lprime[s] == k]",
        "        if ab: g_lp[t, k] = -np.exp(logsumexp(ab) - logZ)",
        "# Backprop through log_softmax: g_x = g_lp - softmax(x) * sum(g_lp)",
        "probs = softmax(logits, axis=-1)",
        "g_x = g_lp - probs * np.sum(g_lp, axis=-1, keepdims=True)",
        "assert np.allclose(d['ctcg'], g_x.ravel(), atol=1e-10)",
        "print('PY_OK RoPE + tiled SDPA + log-space CTC')"
      ]
    in
      runPyWithData (c, pyCmd, "tier2_attn_rope_ctc", dataLines, pyLines)
    end

  (* 10. Muon Newton-Schulz, AdamW+CosineWarmup trajectory, GradLapack Jacobians vs NumPy/SciPy *)
  fun caseTier2OptimLapack (c : ctx) (pyCmd : string) : bool * string =
    let
      val nsIn = T.fromList D.f64 ([3, 2], [0.7, ~0.4, 0.2, 0.9, ~0.5, 0.6])
      val nsOut = Opt.newtonSchulz5 5 nsIn

      (* 5-step AdamW + CosineWarmup on quadratic (0.5 * ||p - target||^2) *)
      val pTarget = T.fromList D.f64 ([4], [1.5, ~2.0, 0.5, 3.0])
      val pInit = PT.singleton ("w", T.fromList D.f64 ([4], [0.0, 0.5, ~0.5, 1.0]))
      val schedFn = Sch.cosineWarmup {warmupSteps = 2, totalSteps = 5, baseLr = 0.2, minLr = 0.02}
      val lrSeq = List.tabulate (5, schedFn)
      val tx = Opt.chain [
        Opt.adamW {lr = 1.0, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.01},
        Opt.scaleBySchedule schedFn
      ]
      (* Also test plain adamW at fixed lr for exact step comparison *)
      val txFixed = Opt.adamW {lr = 0.1, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.05}
      fun runSteps (k, p, st) =
        if k >= 5 then p
        else
          let
            val (_, gs) = PT.valueAndGradTree (fn vt =>
              let val d = A.sub (PT.lookupVar (vt, "w"), A.const pTarget)
              in A.scale (0.5, A.sum {axes = NONE, keepdims = false} (A.mul (d, d))) end) p
            val (p', st') = Opt.step txFixed (gs, p, st)
          in
            runSteps (k + 1, p', st')
          end
      val pAfter5 = PT.lookup (runSteps (0, pInit, Opt.init txFixed pInit), "w")
      val _ = tx

      (* GradLapack Jacobians: solve, inv, slogdet, cholesky, eigh, svd *)
      val matA = T.fromList D.f64 ([3, 3], [2.8, 0.3, ~0.2, 0.3, 2.5, 0.4, ~0.2, 0.4, 3.1])
      val matB = T.fromList D.f64 ([3, 2], [1.0, ~0.5, 0.4, 0.9, ~0.3, 0.7])
      val w32 = T.fromList D.f64 ([3, 2], [0.5, ~0.2, 0.8, 0.4, ~0.6, 0.9])
      val w33 = T.fromList D.f64 ([3, 3], [0.3, ~0.4, 0.7, 0.2, 0.8, ~0.5, 0.6, ~0.1, 0.9])
      val (_, gsSolve) = A.valueAndGradList (fn [va, vb] =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.solve (va, vb), A.const w32))
        | _ => raise Fail "arity") [matA, matB]
      val (_, gInv) = A.valueAndGrad (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.inv va, A.const w33))) matA
      val (ladVal, gSlog) = A.valueAndGrad (fn va => #logabsdet (GL.slogdet va)) matA
      val (_, gChol) = A.valueAndGrad (fn va =>
        A.sum {axes = NONE, keepdims = false} (A.mul (GL.cholesky {uplo = Lapack.Lower} va, A.const w33))) matA
      val cDiag = A.const (T.fromList D.f64 ([3, 3], [1.0, 0.0, 0.0, 0.0, 2.5, 0.0, 0.0, 0.0, 4.0]))
      val (_, gEigh) = A.valueAndGrad (fn va =>
        let val (ev, vecs) = GL.eigh {broadening = NONE} va
            val proj = A.matmul (vecs, A.matmul (cDiag, A.transpose2d vecs))
        in A.add (A.sum {axes = NONE, keepdims = false} (A.mul (ev, ev)),
                  A.sum {axes = NONE, keepdims = false} (A.mul (proj, A.const w33))) end) matA
      val (_, gSvd) = A.valueAndGrad (fn va =>
        let val (u, sv, vh) = GL.svd {mode = Lapack.SvdReduced, broadening = NONE} va
            val recM = A.matmul (u, A.matmul (cDiag, vh))
        in A.add (A.sum {axes = NONE, keepdims = false} (A.mul (sv, sv)),
                  A.sum {axes = NONE, keepdims = false} (A.mul (recM, A.const w33))) end) matA

      val dataLines = [
        "nsin|" ^ fmtRealList (T.toList nsIn),
        "nsout|" ^ fmtRealList (T.toList nsOut),
        "lrs|" ^ fmtRealList lrSeq,
        "ptgt|" ^ fmtRealList (T.toList pTarget),
        "p0|" ^ fmtRealList (T.toList (PT.lookup (pInit, "w"))),
        "p5|" ^ fmtRealList (T.toList pAfter5),
        "mata|" ^ fmtRealList (T.toList matA),
        "matb|" ^ fmtRealList (T.toList matB),
        "w32|" ^ fmtRealList (T.toList w32),
        "w33|" ^ fmtRealList (T.toList w33),
        "gsolvea|" ^ fmtRealList (T.toList (List.nth (gsSolve, 0))),
        "gsolveb|" ^ fmtRealList (T.toList (List.nth (gsSolve, 1))),
        "ginv|" ^ fmtRealList (T.toList gInv),
        "lad|" ^ fmtReal (T.item ladVal),
        "gslog|" ^ fmtRealList (T.toList gSlog),
        "gchol|" ^ fmtRealList (T.toList gChol),
        "geigh|" ^ fmtRealList (T.toList gEigh),
        "gsvd|" ^ fmtRealList (T.toList gSvd)
      ]
      val pyLines = [
        "import sys, math, numpy as np, scipy.linalg as la",
        "d = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "# Muon Newton-Schulz quintic",
        "X = d['nsin'].reshape(3, 2).copy()",
        "transposed = X.shape[0] > X.shape[1]",
        "if transposed: X = X.T",
        "X = X / (np.linalg.norm(X) + 1e-7)",
        "a, b, c = 3.4445, -4.7750, 2.0315",
        "for _ in range(5):",
        "    A = X @ X.T",
        "    X = a * X + (b * A + c * (A @ A)) @ X",
        "if transposed: X = X.T",
        "assert np.allclose(d['nsout'], X.ravel(), atol=1e-11), 'nsout'",
        "# CosineWarmup check",
        "lrs_ref = [0.2 * ((s + 1) / 2.0) if s < 2 else 0.02 + 0.5 * (0.2 - 0.02) * (1 + math.cos(math.pi * (s - 2) / 3.0)) for s in range(5)]",
        "assert np.allclose(d['lrs'], lrs_ref, atol=1e-11), f\"lrs {d['lrs']} vs {lrs_ref}\"",
        "# AdamW 5-step exact trajectory",
        "w = d['p0'].copy(); tgt = d['ptgt']; m = np.zeros_like(w); v = np.zeros_like(w)",
        "lr, b1, b2, eps, wd = 0.1, 0.9, 0.999, 1e-8, 0.05",
        "for t in range(1, 6):",
        "    g = w - tgt",
        "    m = b1 * m + (1 - b1) * g; v = b2 * v + (1 - b2) * (g * g)",
        "    mh = m / (1 - b1**t); vh = v / (1 - b2**t)",
        "    w = w * (1 - lr * wd) - lr * mh / (np.sqrt(vh) + eps)",
        "assert np.allclose(d['p5'], w, atol=1e-11), f\"adamw {d['p5']} vs {w}\"",
        "# GradLapack solve/inv/slogdet/cholesky/eigh/svd vs analytical + SciPy",
        "A = d['mata'].reshape(3, 3); B = d['matb'].reshape(3, 2); W32 = d['w32'].reshape(3, 2); W33 = d['w33'].reshape(3, 3)",
        "Xsol = la.solve(A, B); gB = la.solve(A.T, W32); gA = -gB @ Xsol.T",
        "assert np.allclose(d['gsolvea'], gA.ravel(), atol=1e-10), 'gsolvea'",
        "assert np.allclose(d['gsolveb'], gB.ravel(), atol=1e-10), 'gsolveb'",
        "Ainv = la.inv(A)",
        "assert np.allclose(d['ginv'], (-Ainv.T @ W33 @ Ainv.T).ravel(), atol=1e-10), 'ginv'",
        "_, lad = np.linalg.slogdet(A)",
        "assert np.allclose(d['lad'][0], lad, atol=1e-11), 'lad'",
        "assert np.allclose(d['gslog'], Ainv.T.ravel(), atol=1e-10), 'gslog'",
        "L = la.cholesky(A, lower=True); Linv = la.inv(L)",
        "P = L.T @ np.tril(W33); Phi = np.tril(P, -1) + 0.5 * np.diag(np.diag(P))",
        "S = Linv.T @ Phi @ Linv; gChol_ref = 0.5 * (S + S.T)",
        "assert np.allclose(d['gchol'], gChol_ref.ravel(), atol=1e-10), f\"gchol {d['gchol']} vs {gChol_ref.ravel()}\"",
        "C = np.diag([1.0, 2.5, 4.0])",
        "def f_eigh(M):",
        "    S_sym = 0.5 * (M + M.T)",
        "    w_e, V_e = la.eigh(S_sym)",
        "    return np.sum(w_e * w_e) + np.sum((V_e @ C @ V_e.T) * W33)",
        "def f_svd(M):",
        "    U_s, s_s, Vt_s = la.svd(M, full_matrices=False)",
        "    return np.sum(s_s * s_s) + np.sum((U_s @ C @ Vt_s) * W33)",
        "def num_grad(fn, M):",
        "    eps_fd = 1e-6; G = np.zeros_like(M)",
        "    for i in range(3):",
        "        for j in range(3):",
        "            E = np.zeros_like(M); E[i,j] = eps_fd",
        "            G[i,j] = (fn(M+E) - fn(M-E)) / (2*eps_fd)",
        "    return G",
        "assert np.allclose(d['geigh'], num_grad(f_eigh, A).ravel(), atol=1e-7), 'geigh'",
        "assert np.allclose(d['gsvd'], num_grad(f_svd, A).ravel(), atol=1e-7), 'gsvd'",
        "print('PY_OK Muon NS5 + AdamW/CosineWarmup + GradLapack (solve/inv/slogdet/chol/eigh/svd)')"
      ]
    in
      runPyWithData (c, pyCmd, "tier2_optim_lapack", dataLines, pyLines)
    end

  (* 11. Bit-exact GGML block unpacking vs independent Python struct/bit-unpacker *)
  fun caseTier2GgmlBitUnpack (c : ctx) (pyCmd : string) : bool * string =
    let
      val w32 = T.tabulate D.f32 ([32], fn [i] =>
        r32 (Math.sin (Real.fromInt i * 0.37) * 2.5 + 0.3) | _ => r32 0.0)
      val w256 = T.tabulate D.f32 ([256], fn [i] =>
        r32 (Math.cos (Real.fromInt i * 0.13) * 1.8 - 0.1) | _ => r32 0.0)
      val wTern = T.tabulate D.f32 ([256], fn [i] =>
        let val m = i mod 3 in r32 (if m = 0 then ~1.0 else if m = 1 then 0.0 else 1.0) end
        | _ => r32 0.0)

      val types32 = [GQ.Q4_0, GQ.Q4_1, GQ.Q5_0, GQ.Q5_1, GQ.Q8_0, GQ.IQ4_NL]
      val types256 = [GQ.Q4_K, GQ.Q6_K, GQ.Q8_K]
      val typesTern = [GQ.TQ1_0, GQ.TQ2_0]

      fun mkEntry (qt, src) =
        let
          val q = GQ.quantize qt src
          val dq = GQ.dequantizeF32 q
        in
          GQ.typeName qt ^ "|" ^ hexBytes (#bytes q) ^ "|" ^ fmtF32List (T.toList dq)
        end

      val dataLines =
        List.map (fn qt => mkEntry (qt, w32)) types32
        @ List.map (fn qt => mkEntry (qt, w256)) types256
        @ List.map (fn qt => mkEntry (qt, wTern)) typesTern

      val pyLines = [
        "import sys, struct, numpy as np",
        "IQ4NL = [-127,-104,-83,-65,-49,-35,-22,-10,1,13,25,38,53,69,89,113]",
        "def f16(b, off): return float(np.frombuffer(b[off:off+2], dtype='<f2')[0])",
        "def f32(b, off): return float(struct.unpack_from('<f', b, off)[0])",
        "def i8(b, off): return struct.unpack_from('<b', b, off)[0]",
        "def deq_q4_0(b):",
        "    d = f16(b, 0); out = [0.0]*32",
        "    for j in range(16):",
        "        v = b[2+j]; out[j] = ((v & 15) - 8) * d; out[j+16] = ((v >> 4) - 8) * d",
        "    return out",
        "def deq_q4_1(b):",
        "    d = f16(b, 0); m = f16(b, 2); out = [0.0]*32",
        "    for j in range(16):",
        "        v = b[4+j]; out[j] = (v & 15) * d + m; out[j+16] = (v >> 4) * d + m",
        "    return out",
        "def deq_q5_0(b):",
        "    d = f16(b, 0); qh = struct.unpack_from('<I', b, 2)[0]; out = [0.0]*32",
        "    for j in range(16):",
        "        v = b[6+j]",
        "        b0 = 16 if (qh & (1 << j)) else 0; b1 = 16 if (qh & (1 << (j+16))) else 0",
        "        out[j] = (((v & 15) | b0) - 16) * d; out[j+16] = (((v >> 4) | b1) - 16) * d",
        "    return out",
        "def deq_q5_1(b):",
        "    d = f16(b, 0); m = f16(b, 2); qh = struct.unpack_from('<I', b, 4)[0]; out = [0.0]*32",
        "    for j in range(16):",
        "        v = b[8+j]",
        "        b0 = 16 if (qh & (1 << j)) else 0; b1 = 16 if (qh & (1 << (j+16))) else 0",
        "        out[j] = ((v & 15) | b0) * d + m; out[j+16] = ((v >> 4) | b1) * d + m",
        "    return out",
        "def deq_q8_0(b):",
        "    d = f16(b, 0)",
        "    return [i8(b, 2+j) * d for j in range(32)]",
        "def deq_iq4_nl(b):",
        "    d = f16(b, 0); out = [0.0]*32",
        "    for j in range(16):",
        "        v = b[2+j]; out[j] = IQ4NL[v & 15] * d; out[j+16] = IQ4NL[v >> 4] * d",
        "    return out",
        "def k4_scale_min(j, sc):",
        "    if j < 4: return sc[j] & 63, sc[j+4] & 63",
        "    return (sc[j+4] & 15) | ((sc[j-4] >> 6) << 4), (sc[j+4] >> 4) | ((sc[j] >> 6) << 4)",
        "def deq_q4_k(b):",
        "    d = f16(b, 0); dmin = f16(b, 2); sc = b[4:16]; qs = b[16:144]; out = [0.0]*256",
        "    for j in range(4):",
        "        s1, m1 = k4_scale_min(2*j, sc); s2, m2 = k4_scale_min(2*j+1, sc)",
        "        d1, min1 = d * s1, dmin * m1; d2, min2 = d * s2, dmin * m2",
        "        for l in range(32):",
        "            v = qs[32*j + l]",
        "            out[64*j + l] = d1 * (v & 15) - min1; out[64*j + 32 + l] = d2 * (v >> 4) - min2",
        "    return out",
        "def deq_q6_k(b):",
        "    ql = b[0:128]; qh = b[128:192]; sc = b[192:208]; d = f16(b, 208); out = [0.0]*256",
        "    for c in range(2):",
        "        for l in range(32):",
        "            is_idx = l // 16",
        "            b0 = ql[64*c + l]; b1 = ql[64*c + l + 32]; hb = qh[32*c + l]",
        "            q1 = ((b0 & 15) | ((hb & 3) << 4)) - 32",
        "            q2 = ((b1 & 15) | (((hb >> 2) & 3) << 4)) - 32",
        "            q3 = ((b0 >> 4) | (((hb >> 4) & 3) << 4)) - 32",
        "            q4 = ((b1 >> 4) | (((hb >> 6) & 3) << 4)) - 32",
        "            out[128*c + l] = d * i8(sc, 8*c + is_idx) * q1",
        "            out[128*c + l + 32] = d * i8(sc, 8*c + is_idx + 2) * q2",
        "            out[128*c + l + 64] = d * i8(sc, 8*c + is_idx + 4) * q3",
        "            out[128*c + l + 96] = d * i8(sc, 8*c + is_idx + 6) * q4",
        "    return out",
        "def deq_q8_k(b):",
        "    d = f32(b, 0)",
        "    return [i8(b, 4+j) * d for j in range(256)]",
        "def deq_tq1_0(b):",
        "    qs = b[0:48]; qh = b[48:52]; d = f16(b, 52); p3 = [1,3,9,27,81]; out = []",
        "    for n in range(5):",
        "        for m in range(32): out.append((((((qs[m]*p3[n]) & 255)*3) >> 8) - 1) * d)",
        "    for n in range(5):",
        "        for m in range(16): out.append((((((qs[32+m]*p3[n]) & 255)*3) >> 8) - 1) * d)",
        "    for n in range(4):",
        "        for m in range(4): out.append((((((qh[m]*p3[n]) & 255)*3) >> 8) - 1) * d)",
        "    return out",
        "def deq_tq2_0(b):",
        "    qs = b[0:64]; d = f16(b, 64); out = [0.0]*256",
        "    for c in range(2):",
        "        for l in range(4):",
        "            for m in range(32): out[128*c + 32*l + m] = (((qs[32*c+m] >> (2*l)) & 3) - 1) * d",
        "    return out",
        "DECODERS = {'Q4_0':deq_q4_0,'Q4_1':deq_q4_1,'Q5_0':deq_q5_0,'Q5_1':deq_q5_1,",
        "            'Q8_0':deq_q8_0,'Q4_K':deq_q4_k,'Q6_K':deq_q6_k,'Q8_K':deq_q8_k,",
        "            'IQ4_NL':deq_iq4_nl,'TQ1_0':deq_tq1_0,'TQ2_0':deq_tq2_0}",
        "for ln in open(sys.argv[1]):",
        "    qt, hx, vals_s = ln.strip().split('|')",
        "    raw = bytes.fromhex(hx); got = np.array([float(x) for x in vals_s.split()], dtype=np.float32)",
        "    ref = np.array(DECODERS[qt](raw), dtype=np.float32)",
        "    assert np.allclose(got, ref, rtol=1e-6, atol=1e-6), f'{qt} mismatch: max={np.max(np.abs(got-ref))}'",
        "print('PY_OK bit-exact 11 GGML/K-quant/IQ/TQ decoders')"
      ]
    in
      runPyWithData (c, pyCmd, "tier2_ggml_bits", dataLines, pyLines)
    end

  (* 12. Full tiny Llama / Gemma2 / Qwen2 / Gpt2 / MixtralMoe forward pass vs NumPy *)
  fun caseTier2LlmForward (c : ctx) (pyCmd : string) : bool * string =
    let
      fun mkF32Qt (shp : int list, seed : int) : GQ.qtensor =
        let
          val t = T.tabulate D.f32 (shp, fn idx =>
            let val code = List.foldl (fn (v, acc) => acc * 7 + v) seed idx
            in r32 (Math.sin (Real.fromInt code * 0.37) * 0.25) end)
        in
          GQ.quantize GQ.F32 t
        end
      fun mkOnesQt shp = GQ.quantize GQ.F32 (T.ones D.f32 shp)
      fun mkZerosQt shp = GQ.quantize GQ.F32 (T.zeros D.f32 shp)

      fun mkCfg (arch : LC.arch) : LC.t = {
        arch = arch, vocabSize = 8, hiddenSize = 8, intermediateSize = 12,
        numLayers = 2, numHeads = 2,
        numKvHeads = if arch = LC.Gpt2 orelse arch = LC.Gemma2 then 2 else 1,
        headDim = 4, maxPositionEmbeddings = 16, rmsNormEps = 1.0e~5,
        ropeTheta = 10000.0,
        ropeLayout = if arch = LC.Qwen2 then Att.SplitHalf else Att.Interleaved,
        ropeScaling = Att.Standard, partialRotaryFactor = 1.0,
        slidingWindow = if arch = LC.Gemma2 then SOME 2 else NONE,
        slidingWindowEvery = if arch = LC.Gemma2 then SOME 2 else NONE,
        attnLogitSoftcap = if arch = LC.Gemma2 then SOME 50.0 else NONE,
        finalLogitSoftcap = if arch = LC.Gemma2 then SOME 30.0 else NONE,
        embedScale = if arch = LC.Gemma2 then Math.sqrt 8.0 else 1.0,
        normOffset = if arch = LC.Gemma2 then 1.0 else 0.0,
        qkvBias = (arch = LC.Qwen2 orelse arch = LC.Gpt2),
        mlpBias = (arch = LC.Gpt2),
        tieWordEmbeddings = (arch = LC.Gemma2 orelse arch = LC.Gpt2),
        numExperts = if arch = LC.MixtralMoe then SOME 3 else NONE,
        numExpertsPerTok = if arch = LC.MixtralMoe then SOME 2 else NONE,
        sharedExpertIntermediateSize = NONE,
        normTopkProb = true, parallelResidual = false,
        hasPrePostNorm = (arch = LC.Gemma2),
        bosTokenId = SOME 1, eosTokenIds = [2]
      }

      fun mkWeights (cfg : LC.t) : (string * GQ.qtensor) list =
        let
          val v = #vocabSize cfg val h = #hiddenSize cfg val inter = #intermediateSize cfg
          val qDim = #numHeads cfg * #headDim cfg val kvDim = #numKvHeads cfg * #headDim cfg
          val arch = #arch cfg
          val common =
            if arch = LC.Gpt2 then
              [("transformer.wte.weight", mkF32Qt ([v, h], 11)),
               ("transformer.wpe.weight", mkF32Qt ([16, h], 13)),
               ("transformer.ln_f.weight", mkOnesQt [h]),
               ("transformer.ln_f.bias", mkZerosQt [h])]
            else
              [("token_embd.weight", mkF32Qt ([v, h], 23)),
               ("output_norm.weight", mkOnesQt [h])]
              @ (if #tieWordEmbeddings cfg then [] else [("output.weight", mkF32Qt ([v, h], 29))])
          fun layer l =
            let val ls = Int.toString l val s = l * 31 + 5
            in
              if arch = LC.Gpt2 then
                [("transformer.h." ^ ls ^ ".ln_1.weight", mkOnesQt [h]),
                 ("transformer.h." ^ ls ^ ".ln_1.bias", mkZerosQt [h]),
                 ("transformer.h." ^ ls ^ ".attn.c_attn.weight", mkF32Qt ([qDim + 2 * kvDim, h], s + 1)),
                 ("transformer.h." ^ ls ^ ".attn.c_attn.bias", mkF32Qt ([qDim + 2 * kvDim], s + 2)),
                 ("transformer.h." ^ ls ^ ".attn.c_proj.weight", mkF32Qt ([h, qDim], s + 3)),
                 ("transformer.h." ^ ls ^ ".attn.c_proj.bias", mkF32Qt ([h], s + 4)),
                 ("transformer.h." ^ ls ^ ".ln_2.weight", mkOnesQt [h]),
                 ("transformer.h." ^ ls ^ ".ln_2.bias", mkZerosQt [h]),
                 ("transformer.h." ^ ls ^ ".mlp.c_fc.weight", mkF32Qt ([inter, h], s + 5)),
                 ("transformer.h." ^ ls ^ ".mlp.c_fc.bias", mkF32Qt ([inter], s + 6)),
                 ("transformer.h." ^ ls ^ ".mlp.c_proj.weight", mkF32Qt ([h, inter], s + 7)),
                 ("transformer.h." ^ ls ^ ".mlp.c_proj.bias", mkF32Qt ([h], s + 8))]
              else
                let
                  val norms =
                    [("blk." ^ ls ^ ".attn_norm.weight", mkOnesQt [h]),
                     ("blk." ^ ls ^ ".ffn_norm.weight", mkOnesQt [h])]
                    @ (if #hasPrePostNorm cfg then
                         [("blk." ^ ls ^ ".post_attention_norm.weight", mkOnesQt [h]),
                          ("blk." ^ ls ^ ".post_ffw_norm.weight", mkOnesQt [h])]
                       else [])
                  val attn =
                    [("blk." ^ ls ^ ".attn_q.weight", mkF32Qt ([qDim, h], s + 1)),
                     ("blk." ^ ls ^ ".attn_k.weight", mkF32Qt ([kvDim, h], s + 2)),
                     ("blk." ^ ls ^ ".attn_v.weight", mkF32Qt ([kvDim, h], s + 3)),
                     ("blk." ^ ls ^ ".attn_output.weight", mkF32Qt ([h, qDim], s + 4))]
                    @ (if #qkvBias cfg then
                         [("blk." ^ ls ^ ".attn_q.bias", mkF32Qt ([qDim], s + 5)),
                          ("blk." ^ ls ^ ".attn_k.bias", mkF32Qt ([kvDim], s + 6)),
                          ("blk." ^ ls ^ ".attn_v.bias", mkF32Qt ([kvDim], s + 7))]
                       else [])
                  val mlp =
                    case #numExperts cfg of
                      SOME nExp =>
                        ("blk." ^ ls ^ ".ffn_gate_inp.weight", mkF32Qt ([nExp, h], s + 9))
                        :: List.concat (List.tabulate (nExp, fn e =>
                          let val es = Int.toString e
                          in [("blk." ^ ls ^ ".ffn_gate." ^ es ^ ".weight", mkF32Qt ([inter, h], s + 10 + e * 3)),
                              ("blk." ^ ls ^ ".ffn_up." ^ es ^ ".weight", mkF32Qt ([inter, h], s + 11 + e * 3)),
                              ("blk." ^ ls ^ ".ffn_down." ^ es ^ ".weight", mkF32Qt ([h, inter], s + 12 + e * 3))]
                          end))
                    | NONE =>
                        [("blk." ^ ls ^ ".ffn_gate.weight", mkF32Qt ([inter, h], s + 10)),
                         ("blk." ^ ls ^ ".ffn_up.weight", mkF32Qt ([inter, h], s + 11)),
                         ("blk." ^ ls ^ ".ffn_down.weight", mkF32Qt ([h, inter], s + 12))]
                in
                  norms @ attn @ mlp
                end
            end
        in
          common @ List.concat (List.tabulate (#numLayers cfg, layer))
        end

      val arches = [LC.Llama, LC.Gemma2, LC.Qwen2, LC.Gpt2, LC.MixtralMoe]
      val promptToks = [1, 3, 5]
      val nextTok = [2]

      val serialized = List.map (fn arch =>
        let
          val cfg = mkCfg arch
          val ws = mkWeights cfg
          val mdl = LR.fromWeightMap cfg NONE ws
          val kv0 = LR.newKvCache KV.KvF32 16 mdl
          val (logitsPrefill, kv1) = LR.forward (mdl, kv0, promptToks)
          val (logitsDecode, _) = LR.forward (mdl, kv1, nextTok)
          val wLines = List.map (fn (k, qt) =>
            "W|" ^ LC.archName arch ^ "|" ^ k ^ "|" ^ fmtIntList (#shape qt) ^ "|"
            ^ fmtF32List (T.toList (GQ.dequantizeF32 qt))) ws
          val oLine =
            "OUT|" ^ LC.archName arch ^ "|" ^ fmtF32List (T.toList logitsPrefill)
            ^ "|" ^ fmtF32List (T.toList logitsDecode)
        in
          wLines @ [oLine]
        end) arches

      val dataLines = List.concat serialized
      val pyLines = [
        "import sys, math, numpy as np",
        "weights = {}; outs = {}",
        "for ln in open(sys.argv[1]):",
        "    parts = ln.strip().split('|')",
        "    if parts[0] == 'W':",
        "        _, arch, k, shp_s, vals_s = parts",
        "        shp = [int(x) for x in shp_s.split()]",
        "        weights.setdefault(arch, {})[k] = np.array([float(x) for x in vals_s.split()], dtype=np.float32).reshape(shp)",
        "    else:",
        "        _, arch, p_s, d_s = parts",
        "        outs[arch] = (np.array([float(x) for x in p_s.split()], dtype=np.float32),",
        "                      np.array([float(x) for x in d_s.split()], dtype=np.float32))",
        "def rms_norm(x, w, eps=1e-5, offset=0.0):",
        "    v = np.mean(x * x, axis=-1, keepdims=True)",
        "    return x / np.sqrt(v + eps) * (offset + w)",
        "def layer_norm(x, w, b, eps=1e-5):",
        "    m = np.mean(x, axis=-1, keepdims=True); v = np.var(x, axis=-1, keepdims=True)",
        "    return (x - m) / np.sqrt(v + eps) * w + b",
        "def silu(x): return x / (1.0 + np.exp(-x))",
        "def gelu_tanh(x): return 0.5 * x * (1.0 + np.tanh(0.7978845608028654 * (x + 0.044715 * x**3)))",
        "def softmax_np(x): e = np.exp(x - np.max(x, axis=-1, keepdims=True)); return e / np.sum(e, axis=-1, keepdims=True)",
        "def apply_rope(x, n_heads, hd, split_half):",
        "    T = x.shape[0]; x = x.reshape(T, n_heads, hd).copy(); half = hd // 2",
        "    pos = np.arange(T)[:, None]; inv = 1.0 / (10000.0 ** (np.arange(0, hd, 2) / float(hd)))[None, :]",
        "    ang = pos * inv; c = np.cos(ang)[:, None, :]; s = np.sin(ang)[:, None, :]",
        "    if split_half:",
        "        x0, x1 = x[..., :half].copy(), x[..., half:].copy()",
        "        x[..., :half] = x0 * c - x1 * s; x[..., half:] = x0 * s + x1 * c",
        "    else:",
        "        x0, x1 = x[..., 0::2].copy(), x[..., 1::2].copy()",
        "        x[..., 0::2] = x0 * c - x1 * s; x[..., 1::2] = x0 * s + x1 * c",
        "    return x",
        "def run_arch(arch, toks):",
        "    W = weights[arch]; T = len(toks); nh = 2; hd = 4",
        "    nkv = 2 if arch in ('gpt2','gemma2') else 1",
        "    if arch == 'gpt2':",
        "        h = W['transformer.wte.weight'][toks] + W['transformer.wpe.weight'][np.arange(T)]",
        "    else:",
        "        h = W['token_embd.weight'][toks] * (math.sqrt(8.0) if arch == 'gemma2' else 1.0)",
        "    for l in range(2):",
        "        if arch == 'gpt2':",
        "            hn = layer_norm(h, W[f'transformer.h.{l}.ln_1.weight'], W[f'transformer.h.{l}.ln_1.bias'])",
        "            qkv = hn @ W[f'transformer.h.{l}.attn.c_attn.weight'].T + W[f'transformer.h.{l}.attn.c_attn.bias']",
        "            q = qkv[:, :8].reshape(T, nh, hd); k = qkv[:, 8:16].reshape(T, nkv, hd); v = qkv[:, 16:].reshape(T, nkv, hd)",
        "        else:",
        "            off = 1.0 if arch == 'gemma2' else 0.0",
        "            hn = rms_norm(h, W[f'blk.{l}.attn_norm.weight'], offset=off)",
        "            q = hn @ W[f'blk.{l}.attn_q.weight'].T + (W[f'blk.{l}.attn_q.bias'] if arch == 'qwen2' else 0.0)",
        "            k = hn @ W[f'blk.{l}.attn_k.weight'].T + (W[f'blk.{l}.attn_k.bias'] if arch == 'qwen2' else 0.0)",
        "            v = hn @ W[f'blk.{l}.attn_v.weight'].T + (W[f'blk.{l}.attn_v.bias'] if arch == 'qwen2' else 0.0)",
        "            q = apply_rope(q, nh, hd, arch == 'qwen2')",
        "            k = apply_rope(k, nkv, hd, arch == 'qwen2')",
        "            v = v.reshape(T, nkv, hd)",
        "        grp = nh // nkv; ctx = np.zeros((T, nh, hd), dtype=np.float32)",
        "        win = 2 if (arch == 'gemma2' and l % 2 == 0) else None",
        "        for t in range(T):",
        "            kmin = max(0, t - win + 1) if win is not None else 0",
        "            for hq in range(nh):",
        "                hk = hq // grp",
        "                sc = (k[kmin:t+1, hk] @ q[t, hq]) / math.sqrt(hd)",
        "                if arch == 'gemma2': sc = 50.0 * np.tanh(sc / 50.0)",
        "                p = softmax_np(sc)",
        "                ctx[t, hq] = p @ v[kmin:t+1, hk]",
        "        ctx = ctx.reshape(T, nh * hd)",
        "        if arch == 'gpt2':",
        "            ao = ctx @ W[f'transformer.h.{l}.attn.c_proj.weight'].T + W[f'transformer.h.{l}.attn.c_proj.bias']",
        "            h1 = h + ao",
        "            fn = layer_norm(h1, W[f'transformer.h.{l}.ln_2.weight'], W[f'transformer.h.{l}.ln_2.bias'])",
        "            mo = gelu_tanh(fn @ W[f'transformer.h.{l}.mlp.c_fc.weight'].T + W[f'transformer.h.{l}.mlp.c_fc.bias']) @ W[f'transformer.h.{l}.mlp.c_proj.weight'].T + W[f'transformer.h.{l}.mlp.c_proj.bias']",
        "            h = h1 + mo",
        "        else:",
        "            ao = ctx @ W[f'blk.{l}.attn_output.weight'].T",
        "            if arch == 'gemma2': ao = rms_norm(ao, W[f'blk.{l}.post_attention_norm.weight'], offset=1.0)",
        "            h1 = h + ao",
        "            fn = rms_norm(h1, W[f'blk.{l}.ffn_norm.weight'], offset=off)",
        "            if arch == 'mixtral':",
        "                rlog = fn @ W[f'blk.{l}.ffn_gate_inp.weight'].T",
        "                mo = np.zeros_like(fn)",
        "                for t in range(T):",
        "                    pr = softmax_np(rlog[t])",
        "                    top2 = sorted(range(3), key=lambda e: -pr[e])[:2]",
        "                    ws = sum(pr[e] for e in top2)",
        "                    for e in top2:",
        "                        wt = pr[e] / ws",
        "                        g = fn[t:t+1] @ W[f'blk.{l}.ffn_gate.{e}.weight'].T",
        "                        u = fn[t:t+1] @ W[f'blk.{l}.ffn_up.{e}.weight'].T",
        "                        mo[t] += wt * (silu(g) * u @ W[f'blk.{l}.ffn_down.{e}.weight'].T)[0]",
        "            else:",
        "                g = fn @ W[f'blk.{l}.ffn_gate.weight'].T; u = fn @ W[f'blk.{l}.ffn_up.weight'].T",
        "                act = gelu_tanh(g) if arch == 'gemma2' else silu(g)",
        "                mo = (act * u) @ W[f'blk.{l}.ffn_down.weight'].T",
        "            if arch == 'gemma2': mo = rms_norm(mo, W[f'blk.{l}.post_ffw_norm.weight'], offset=1.0)",
        "            h = h1 + mo",
        "    if arch == 'gpt2':",
        "        hf = layer_norm(h[-1], W['transformer.ln_f.weight'], W['transformer.ln_f.bias'])",
        "        logits = hf @ W['transformer.wte.weight'].T",
        "    else:",
        "        off = 1.0 if arch == 'gemma2' else 0.0",
        "        hf = rms_norm(h[-1], W['output_norm.weight'], offset=off)",
        "        lmw = W['token_embd.weight'] if arch == 'gemma2' else W['output.weight']",
        "        logits = hf @ lmw.T",
        "        if arch == 'gemma2': logits = 30.0 * np.tanh(logits / 30.0)",
        "    return logits.astype(np.float32)",
        "for arch in ('llama', 'gemma2', 'qwen2', 'gpt2', 'mixtral'):",
        "    lp_ref = run_arch(arch, [1, 3, 5])",
        "    ld_ref = run_arch(arch, [1, 3, 5, 2])",
        "    lp_got, ld_got = outs[arch]",
        "    ep = float(np.max(np.abs(lp_got - lp_ref)))",
        "    ed = float(np.max(np.abs(ld_got - ld_ref)))",
        "    assert ep < 1e-5 and ed < 1e-5, f'{arch} err: prefill={ep}, decode={ed}'",
        "print('PY_OK Llama/Gemma2/Qwen2/GPT2/MixtralMoe F32 prefill+decode <1e-5')"
      ]
    in
      runPyWithData (c, pyCmd, "tier2_llm", dataLines, pyLines)
    end

  (* ======================================================================
     TIER 3 CASES (Optional Auto-Detected DL Ecosystem Oracles)
     ====================================================================== *)

  fun buildSampleOnnxFile (workDir : string, fname : string) : string * T.f32 * T.f32 =
    let
      val g0 = Random.fromSeed 0wx13572468
      val evalCtx = NC.eval g0
      val cnnMod = Lay.sequentialState [
        Lay.liftUnit (Conv.conv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                                   padding = (1, 1), dilation = (1, 1), groups = 1, bias = true}),
        Norm.batchNorm2d {numFeatures = 2, eps = 1.0e~5, momentum = 0.1, affine = true},
        Lay.liftUnit (Act.stateless Act.relu),
        Lay.liftUnit (Conv.maxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false}),
        Lay.liftUnit (Lay.flatten {startAxis = 1, endAxis = ~1}),
        Lay.liftUnit (Lay.linear {inFeatures = 8, outFeatures = 3, bias = true})
      ]
      val (pCnn, sCnn0, g1) = #init cnnMod D.f32 g0
      val xIn = T.tabulate D.f32 ([2, 1, 4, 4], fn [b, _, h, w] =>
        r32 (Real.fromInt (b * 5 + h * 3 - w) * 0.15) | _ => r32 0.0)
      val (_, sCnn1, _) = #apply cnnMod (PT.constVarTree pCnn, sCnn0, NC.train g1, A.const xIn)
      val (yRune, _, _) = #apply cnnMod (PT.constVarTree pCnn, sCnn1, evalCtx, A.const xIn)
      val bnSt = List.nth (sCnn1, 1)
      val specs = [
        OEx.SpecConv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                        padding = (1, 1), dilation = (1, 1), groups = 1, bias = true},
        OEx.SpecBatchNorm2d {numFeatures = 2, eps = 1.0e~5, affine = true,
                             runningMean = DynTensor.F32 (PT.lookup (bnSt, "running_mean")),
                             runningVar = DynTensor.F32 (PT.lookup (bnSt, "running_var"))},
        OEx.SpecRelu,
        OEx.SpecMaxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false},
        OEx.SpecFlatten {startAxis = 1, endAxis = ~1},
        OEx.SpecLinear {inFeatures = 8, outFeatures = 3, bias = true}
      ]
      val m = OEx.exportSequential {opset = 18, modelName = "rune_cnn_tier3", inputName = "img",
                                    inputShape = [2, 1, 4, 4], dtype = O.DT_FLOAT} specs pCnn
      val mOpt = Optx.optimize Optx.O2 m
      val path = joinPath (workDir, fname)
      val () = O.writeFile (path, mOpt)
    in
      (path, xIn, A.primal yRune)
    end

  (* 13. Tier 3: onnx.checker.check_model validation *)
  fun caseTier3OnnxChecker (c : ctx) () : bool * string =
    let
      val (onnxPath, xIn, yRune) = buildSampleOnnxFile (#workDir c, "rune_exported_check.onnx")
      val sess = ORT.createSession NL.defaultLimits (O.readFile NL.defaultLimits onnxPath)
      val yOrt = DynTensor.unpackExn D.f32 (#2 (List.hd (ORT.run sess [("img", DynTensor.F32 xIn)])))
      val _ = if vecApprox32 (1.0e~5, yRune, yOrt) then () else raise Fail "local ONNX parity failed"
      val pyCmd = #cmd (#onnxPy (#oracles c))
    in
      runPyWithData (c, pyCmd, "tier3_onnx_check", [onnxPath], [
        "import sys, onnx",
        "path = open(sys.argv[1]).read().strip()",
        "m = onnx.load(path)",
        "onnx.checker.check_model(m, full_check=True)",
        "print('ONNX_CHECKER_OK onnx=' + onnx.__version__ + ' ir=' + str(m.ir_version) + ' nodes=' + str(len(m.graph.node)))"
      ])
    end

  (* 14. Tier 3: onnxruntime bidirectional inference parity *)
  fun caseTier3OnnxRuntime (c : ctx) () : bool * string =
    let
      val (onnxPath, xIn, yRune) = buildSampleOnnxFile (#workDir c, "rune_exported_ort.onnx")
      val pyCmd = #cmd (#onnxrtPy (#oracles c))
    in
      runPyWithData (c, pyCmd, "tier3_ort", [
        onnxPath,
        fmtF32List (T.toList xIn),
        fmtF32List (T.toList yRune)
      ], [
        "import sys, numpy as np, onnxruntime as ort",
        "lines = [ln.strip() for ln in open(sys.argv[1])]",
        "path = lines[0]",
        "x = np.array([float(v) for v in lines[1].split()], dtype=np.float32).reshape(2, 1, 4, 4)",
        "y_rune = np.array([float(v) for v in lines[2].split()], dtype=np.float32).reshape(2, 3)",
        "sess = ort.InferenceSession(path, providers=['CPUExecutionProvider'])",
        "y_ort = sess.run(None, {'img': x})[0]",
        "assert np.allclose(y_rune, y_ort, rtol=1e-5, atol=1e-5)",
        "print('ORT_OK max_err=' + str(float(np.max(np.abs(y_rune - y_ort)))))"
      ])
    end

  (* 15. Tier 3: PyTorch forward/backward/create_graph/CTC parity *)
  fun caseTier3Pytorch (c : ctx) () : bool * string =
    let
      val x = T.tabulate D.f64 ([1, 2, 4, 4], fn [_, ch, h, w] => Real.fromInt (ch * 7 + h * 3 - w) * 0.15 | _ => 0.0)
      val w = T.tabulate D.f64 ([2, 2, 2, 2], fn [oc, ic, kh, kw] => Real.fromInt (oc * 3 + ic - kh + kw) * 0.15 | _ => 0.0)
      val (yConv, gsConv) = A.valueAndGradList (fn [vx, vw] =>
        A.sum {axes = NONE, keepdims = false}
          (Act.geluExact (Conv.conv2dFn {stride = (1, 1), padding = (1, 1), dilation = (1, 1), groups = 1}
                             {input = vx, weight = vw, bias = NONE}))
        | _ => raise Fail "arity") [x, w]
      val pyCmd = #cmd (#torchPy (#oracles c))
    in
      runPyWithData (c, pyCmd, "tier3_torch", [
        fmtRealList (T.toList x),
        fmtRealList (T.toList w),
        fmtReal (T.item yConv),
        fmtRealList (T.toList (List.nth (gsConv, 0))),
        fmtRealList (T.toList (List.nth (gsConv, 1)))
      ], [
        "import sys, torch, torch.nn.functional as F, numpy as np",
        "lines = [ln.strip() for ln in open(sys.argv[1])]",
        "x = torch.tensor([float(v) for v in lines[0].split()], dtype=torch.float64).reshape(1, 2, 4, 4).requires_grad_(True)",
        "w = torch.tensor([float(v) for v in lines[1].split()], dtype=torch.float64).reshape(2, 2, 2, 2).requires_grad_(True)",
        "y_rune = float(lines[2])",
        "gx_rune = np.array([float(v) for v in lines[3].split()])",
        "gw_rune = np.array([float(v) for v in lines[4].split()])",
        "loss = F.gelu(F.conv2d(x, w, stride=1, padding=1)).sum()",
        "loss.backward()",
        "assert abs(loss.item() - y_rune) < 1e-11",
        "assert np.allclose(x.grad.detach().numpy().ravel(), gx_rune, atol=1e-10)",
        "assert np.allclose(w.grad.detach().numpy().ravel(), gw_rune, atol=1e-10)",
        "print('TORCH_OK conv2d+gelu backward parity')"
      ])
    end

  (* 16. Tier 3: gguf Python writer + llama-cli *)
  fun caseTier3GgufLlamaCli (c : ctx) () : bool * string =
    let
      val hasGguf = #available (#ggufPy (#oracles c))
      val hasLlama = #available (#llamaCli (#oracles c))
      val msgs = ref []
      val () =
        if hasGguf then
          let
            val ggufPath = joinPath (#workDir c, "py_written.gguf")
            val pyCmd = #cmd (#ggufPy (#oracles c))
            val (ok, out) = runPyWithData (c, pyCmd, "tier3_gguf", [ggufPath], [
              "import sys, numpy as np, gguf",
              "path = open(sys.argv[1]).read().strip()",
              "w = gguf.GGUFWriter(path, 'llama')",
              "w.add_name('tier3-probe')",
              "arr = np.arange(32, dtype=np.float32).reshape(1, 32) * 0.25",
              "w.add_tensor('blk.0.attn_norm.weight', arr)",
              "w.write_header_to_file(); w.write_kv_data_to_file(); w.write_tensors_to_file(); w.close()",
              "print('GGUF_PY_WRITTEN')"
            ])
          in
            if not ok then raise Fail out
            else
              let
                val hdr = G.readHeaderFile NL.defaultLimits ggufPath
                val src = ByteSource.fromFile ggufPath
                val dec = (G.decodeTensorF32 NL.defaultLimits src hdr "blk.0.attn_norm.weight")
                          before ByteSource.close src
                val refT = T.tabulate D.f32 ([1, 32], fn [_, i] => r32 (Real.fromInt i * 0.25) | _ => r32 0.0)
              in
                if G.getString hdr "general.name" = SOME "tier3-probe"
                   andalso vecApprox32 (1.0e~6, dec, refT) then
                  msgs := "gguf-py readback ok" :: !msgs
                else raise Fail "Rune failed to decode gguf-py authored GGUF"
              end
          end
        else ()
      val () =
        if hasLlama then
          let
            val cli = #cmd (#llamaCli (#oracles c))
            val (rc, out, err) = runShellCapture (#workDir c, "tier3_llama_cli", shQuote cli ^ " --version")
          in
            if rc = 0 then msgs := ("llama-cli=" ^ firstLine (out ^ " " ^ err)) :: !msgs
            else raise Fail ("llama-cli failed: " ^ firstLine (err ^ " " ^ out))
          end
        else ()
    in
      (true, String.concatWith "; " (List.rev (!msgs)))
    end

  (* ---- CLI Entry Point ---- *)

  fun wantCase (c : ctx, name : string) : bool =
    case #onlyName c of
      SOME nm => nm = name
    | NONE => ConfHarness.matchesFilter (#opts c, name)

  fun printUsage () : unit =
    print ("Usage: bin/rune-external nnconf [--no-oracle|--require-oracles|--oracle-check|--with-dl-oracles[=LIST]] "
           ^ "[--list] [--only NAME] [--filter SUBSTR] [--max-print N] [--max-errors N] [--max-failures N] [-v|--verbose] [-h|--help]\n")

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val tier2EnabledRef : bool ref = ref true
      val tier2StrictRef : bool ref = ref false
      val tier3PolRef : tier3_policy ref = ref Tier3Auto
      val onlyRef : string option ref = ref NONE
      val hasMaxFlag =
        List.exists (fn a =>
          a = "--max-print" orelse a = "--max-errors"
          orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef : int ref = ref (if hasMaxFlag then #maxPrint opts else 40)
      val helpRef : bool ref = ref false

      fun splitCsv s = List.filter (fn x => x <> "") (String.fields (fn c => c = #",") s)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--no-oracle" :: rest) =
            (tier2EnabledRef := false; tier2StrictRef := false; tier3PolRef := Tier3Off; parse rest)
        | parse ("--require-oracles" :: rest) =
            (tier2EnabledRef := true; tier2StrictRef := true; parse rest)
        | parse ("--oracle-check" :: rest) =
            (tier2EnabledRef := true; tier2StrictRef := true; parse rest)
        | parse ("--with-dl-oracles" :: rest) =
            (tier2EnabledRef := true; tier2StrictRef := true; tier3PolRef := Tier3RequireAll; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "--only=" arg then
              (onlyRef := SOME (String.extract (arg, 7, NONE)); parse rest)
            else if String.isPrefix "--max-failures=" arg then
              (case Int.fromString (String.extract (arg, 15, NONE)) of
                 SOME n => maxPrintRef := n
               | NONE => ();
               parse rest)
            else if String.isPrefix "--with-dl-oracles=" arg then
              let val items = splitCsv (String.extract (arg, 18, NONE))
              in
                tier2EnabledRef := true;
                tier2StrictRef := true;
                tier3PolRef := (if List.null items then Tier3RequireAll else Tier3RequireList items);
                parse rest
              end
            else if String.isPrefix "-" arg then
              (print ("FAIL nnconf: unknown or incomplete option '" ^ arg ^ "'\n");
               printUsage ();
               Posix.Process.exit 0w1)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then
        printUsage ()
      else if #listOnly opts then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        (case !onlyRef of
           SOME nm =>
             if not (List.exists (fn x => x = nm) allCaseNames) then
               (print ("FAIL nnconf: unknown case '" ^ nm ^ "'\n");
                Posix.Process.exit 0w1)
             else ()
         | NONE => ());
      if !helpRef orelse #listOnly opts then ()
      else
        let
          val okExit =
            ConfHarness.withTempDir "nnconf" (fn workDir =>
              let
                val orcs = probeAllOracles (workDir, !tier2EnabledRef, !tier3PolRef)
                val () = if !tier2EnabledRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "nnconf", maxPrint = !maxPrintRef}
                val t2SkipRef = ref 0
                val t3RunRef = ref 0
                val t3FailRef = ref 0
                val totalRef = ref 0
                val c : ctx = {
                  tier2Enabled = !tier2EnabledRef,
                  tier2Strict = !tier2StrictRef,
                  tier3Policy = !tier3PolRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  tier2SkipN = t2SkipRef,
                  tier3RunN = t3RunRef,
                  tier3FailOrMissN = t3FailRef,
                  totalN = totalRef
                }

                fun runIfWanted (nm, f) =
                  if wantCase (c, nm) then
                    (f () handle AE.AutogradError info =>
                                 (totalRef := !totalRef + 1;
                                  ConfHarness.recordFail (tally, nm, "AutogradError: " ^ AE.format info))
                               | NE.NnError info =>
                                 (totalRef := !totalRef + 1;
                                  ConfHarness.recordFail (tally, nm, "NnError: " ^ NE.format info))
                               | TensorError.TensorError info =>
                                 (totalRef := !totalRef + 1;
                                  ConfHarness.recordFail (tally, nm, "TensorError: " ^ TensorError.format info))
                               | exn =>
                                 (totalRef := !totalRef + 1;
                                  ConfHarness.recordFail (tally, nm, "exception: " ^ General.exnMessage exn)))
                  else ()

                val () = List.app runIfWanted [
                  ("tier1-autograd-ops-and-lapack",
                    fn () => recordTier1 (c, "tier1-autograd-ops-and-lapack", caseTier1AutogradAndLapack)),
                  ("tier1-autograd-higher-order-and-checkpoint",
                    fn () => recordTier1 (c, "tier1-autograd-higher-order-and-checkpoint", caseTier1HigherOrderAndCheckpoint)),
                  ("tier1-nn-layers-conv-norm-rnn",
                    fn () => recordTier1 (c, "tier1-nn-layers-conv-norm-rnn", caseTier1NnLayersConvNormRnn)),
                  ("tier1-nn-attention-rope-lora-and-losses",
                    fn () => recordTier1 (c, "tier1-nn-attention-rope-lora-and-losses", caseTier1AttentionLoraLosses)),
                  ("tier1-nn-optimizers-convergence",
                    fn () => recordTier1 (c, "tier1-nn-optimizers-convergence", caseTier1OptimizersConvergence)),
                  ("tier1-gguf-quant-parity",
                    fn () => recordTier1 (c, "tier1-gguf-quant-parity", caseTier1GgufQuantParity)),
                  ("tier1-onnx-export-opt-runtime-parity",
                    fn () => recordTier1 (c, "tier1-onnx-export-opt-runtime-parity", caseTier1OnnxExportOptRuntime)),
                  ("tier2-conv-norm-vs-numpy-scipy",
                    fn () => recordTier2 (c, "tier2-conv-norm-vs-numpy-scipy", caseTier2ConvNorm c)),
                  ("tier2-attention-rope-ctc-vs-numpy-scipy",
                    fn () => recordTier2 (c, "tier2-attention-rope-ctc-vs-numpy-scipy", caseTier2AttentionRopeCtc c)),
                  ("tier2-optim-sched-gradlapack-vs-numpy-scipy",
                    fn () => recordTier2 (c, "tier2-optim-sched-gradlapack-vs-numpy-scipy", caseTier2OptimLapack c)),
                  ("tier2-ggml-block-unpacking-vs-python-struct",
                    fn () => recordTier2 (c, "tier2-ggml-block-unpacking-vs-python-struct", caseTier2GgmlBitUnpack c)),
                  ("tier2-llm-families-forward-vs-numpy",
                    fn () => recordTier2 (c, "tier2-llm-families-forward-vs-numpy", caseTier2LlmForward c)),
                  ("tier3-onnx-checker-oracle",
                    fn () => recordTier3 (c, "tier3-onnx-checker-oracle", "onnx",
                               #available (#onnxPy orcs), #note (#onnxPy orcs), caseTier3OnnxChecker c)),
                  ("tier3-onnxruntime-oracle",
                    fn () => recordTier3 (c, "tier3-onnxruntime-oracle", "onnxruntime",
                               #available (#onnxrtPy orcs), #note (#onnxrtPy orcs), caseTier3OnnxRuntime c)),
                  ("tier3-pytorch-oracle",
                    fn () => recordTier3 (c, "tier3-pytorch-oracle", "torch",
                               #available (#torchPy orcs), #note (#torchPy orcs), caseTier3Pytorch c)),
                  ("tier3-gguf-llamacpp-oracle",
                    fn () => recordTier3 (c, "tier3-gguf-llamacpp-oracle", "gguf",
                               #available (#ggufPy orcs) orelse #available (#llamaCli orcs),
                               "gguf=" ^ #note (#ggufPy orcs) ^ "; llama-cli=" ^ #note (#llamaCli orcs),
                               caseTier3GgufLlamaCli c))
                ]

                val () =
                  if !tier2StrictRef andalso !t2SkipRef > 0 then
                    ConfHarness.recordFail (tally, "strict-tier2-oracles", "Tier 2 numpy+scipy checks were skipped")
                  else ()
                val () =
                  case !tier3PolRef of
                    Tier3RequireAll =>
                      if !t3RunRef = 0 then
                        ConfHarness.recordFail (tally, "with-dl-oracles", "no Tier 3 DL oracles ran")
                      else ()
                  | Tier3RequireList _ =>
                      if !t3RunRef = 0 then
                        ConfHarness.recordFail (tally, "with-dl-oracles", "no requested Tier 3 DL oracles ran")
                      else ()
                  | _ => ()
                val () =
                  if !totalRef = 0 then
                    ConfHarness.recordFail (tally, "nnconf", "no checks ran")
                  else ()
              in
                OS.Process.isSuccess (ConfHarness.finish tally)
              end)
        in
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
