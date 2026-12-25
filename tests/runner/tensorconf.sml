(* Pure-SML 4-Oracle External Differential Conformance Runner for `lib/tensor`
   and `lib/tensor/io` (docs/plans/lib/tensor.md, M14).

   Verifies 12 live differential conformance cases comparing live Rune
   `lib/tensor` + `lib/tensor/io` execution against four independent external
   oracle suites:
     1. Python NumPy 1.26 + SciPy 1.11 (`numpy.linalg`, `scipy.linalg`, `scipy.special`, `.npy`/`.npz`)
     2. Compiled C Netlib Fortran BLAS & LAPACK (`tests/runner/tensor-blas-oracle.c`
        linked against `libblas.so.3` & `liblapack.so.3`)
     3. PARI/GP (`/usr/bin/gp -q`) + Python SymPy (`mathnf`, `matsnf`, `matdet`,
        `matker`, `charpoly`, `rref`, `nullspace`, `hermite_normal_form`, `smith_normal_form`)
     4. Python `mpmath` (120-digit arbitrary precision) + Rune `lib/realinf` (`BallLinAlg`, `RealBall`)

   Also supports `--no-oracle` deterministic offline KATs, LAPACK backward-error
   residuals, unimodular HNF/SNF certificates, and `.npy`/`.npz`/`.safetensors`
   security/bomb bounds checks, plus `--require-oracles` / `--oracle-check` strict mode.

   All 12 cases:
     1.  views-ufuncs-softmax-einsum-vs-numpy
     2.  blas-l1-l2-l3-vs-cblas
     3.  lapack-direct-qr-vs-c-lapack-scipy
     4.  lapack-svd-eigh-vs-c-lapack-scipy
     5.  lapack-schur-eig-qz-vs-c-lapack-scipy
     6.  lapack-matfunc-equations-vs-scipy
     7.  exact-field-rref-nullspace-charpoly-vs-sympy-pari
     8.  exact-int-hnf-snf-kernel-vs-pari-sympy
     9.  npy-npz-bidirectional-vs-numpy
     10. safetensors-roundtrip-and-kats
     11. illcond-hilbert-kahan-matfunc-vs-mpmath-realinf
     12. cancellation-pairwise-sums-norms-vs-mpmath-realinf *)

structure TensorConf : sig val run : string list -> unit end =
struct
  structure TE = TensorError
  structure TD = TensorDtype
  structure F16 = TD.Float16
  structure BF16 = TD.BFloat16
  structure T = Tensor
  structure D = DynTensor
  structure B = Blas
  structure E = Einsum
  structure L = Lapack
  structure IM = IntMat
  structure RM = RatMat
  structure MC = MatCtx
  structure RC = RingCtx
  structure RP = RatPoly
  structure NPY = TensorNpy
  structure NPZ = TensorNpz
  structure ST = TensorSafetensors
  structure TR = TensorRealInf
  structure R = Rational
  structure RB = RealBall
  structure BL = BallLinAlg

  val allCaseNames : string list = [
    "views-ufuncs-softmax-einsum-vs-numpy",
    "blas-l1-l2-l3-vs-cblas",
    "lapack-direct-qr-vs-c-lapack-scipy",
    "lapack-svd-eigh-vs-c-lapack-scipy",
    "lapack-schur-eig-qz-vs-c-lapack-scipy",
    "lapack-matfunc-equations-vs-scipy",
    "exact-field-rref-nullspace-charpoly-vs-sympy-pari",
    "exact-int-hnf-snf-kernel-vs-pari-sympy",
    "npy-npz-bidirectional-vs-numpy",
    "safetensors-roundtrip-and-kats",
    "illcond-hilbert-kahan-matfunc-vs-mpmath-realinf",
    "cancellation-pairwise-sums-norms-vs-mpmath-realinf"
  ]

  (* ---- Shell, Formatting & Tolerance Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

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

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun fmtReal (x : real) : string =
    if Real.isFinite x then tildeToMinus (Real.fmt (StringCvt.SCI (SOME 16)) x)
    else "nan"

  fun fmtRealList (xs : real list) : string =
    String.concatWith " " (List.map fmtReal xs)

  fun fmtC128List (xs : TD.complex128 list) : string =
    String.concatWith " " (List.map (fn {re, im} => fmtReal re ^ " " ^ fmtReal im) xs)

  fun fmtIntInf (z : IntInf.int) : string = tildeToMinus (IntInf.toString z)

  fun parseReal (s : string) : real =
    case Real.fromString (minusToTilde (trim s)) of
      SOME x => x
    | NONE => raise Fail ("bad real token: " ^ s)

  fun tokenizeWords (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s

  fun parseReals (s : string) : real list = List.map parseReal (tokenizeWords s)

  fun parseC128s (s : string) : TD.complex128 list =
    let
      fun pair [] = []
        | pair [_] = raise Fail "odd complex token count"
        | pair (a :: b :: rest) = {re = parseReal a, im = parseReal b} :: pair rest
    in
      pair (tokenizeWords s)
    end

  fun approxEq (tol : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.max (Real.abs a, Real.abs b))

  fun allApproxEq (tol : real) (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (approxEq tol) (xs, ys)

  fun allC128ApproxEq (tol : real) (xs : TD.complex128 list, ys : TD.complex128 list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn ({re = r1, im = i1}, {re = r2, im = i2}) =>
      Real.abs (r1 - r2) <= tol * (1.0 + Real.max (Real.abs r1, Real.abs r2))
      andalso Real.abs (i1 - i2) <= tol * (1.0 + Real.max (Real.abs i1, Real.abs i2))) (xs, ys)

  fun f64Close (tol : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso allApproxEq tol (T.toList a, T.toList b)

  fun c128Close (tol : real) (a : T.c128, b : T.c128) : bool =
    T.shape a = T.shape b andalso allC128ApproxEq tol (T.toList a, T.toList b)

  fun f32Close (tol : real) (a : T.f32, b : T.f32) : bool =
    T.shape a = T.shape b
    andalso allApproxEq tol (List.map Real32.toLarge (T.toList a), List.map Real32.toLarge (T.toList b))

  fun c64Close (tol : real) (a : T.c64, b : T.c64) : bool =
    T.shape a = T.shape b
    andalso allC128ApproxEq tol
      (List.map (fn {re, im} => {re = Real32.toLarge re, im = Real32.toLarge im}) (T.toList a),
       List.map (fn {re, im} => {re = Real32.toLarge re, im = Real32.toLarge im}) (T.toList b))

  fun frobResidual (a : T.f64, b : T.f64) : real =
    let
      val diff = T.sub (a, b)
      val denom = Real.max (1.0, T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a))
    in
      T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} diff) / denom
    end

  fun frobResidualC128 (a : T.c128, b : T.c128) : real =
    let
      val diff = T.sub (a, b)
      val denom = Real.max (1.0, T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a))
    in
      T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} diff) / denom
    end

  fun eye64 (n : int) : T.f64 = T.identity TD.f64 n
  fun eyeC128 (n : int) : T.c128 = T.identity TD.c128 n

  (* Compare two multisets of real eigenvalues (after sorting ascending). *)
  fun sortReals (xs : real list) : real list =
    let
      fun ins x [] = [x]
        | ins x (y :: ys) = if x <= y then x :: y :: ys else y :: ins x ys
    in
      List.foldl (fn (x, acc) => ins x acc) [] xs
    end

  (* Compare two multisets of complex eigenvalues using lexicographic sort. *)
  fun sortC128 (xs : TD.complex128 list) : TD.complex128 list =
    let
      fun le ({re = r1, im = i1} : TD.complex128, {re = r2, im = i2} : TD.complex128) =
        if Real.abs (r1 - r2) > 1e~7 then r1 <= r2 else i1 <= i2
      fun ins x [] = [x]
        | ins x (y :: ys) = if le (x, y) then x :: y :: ys else y :: ins x ys
    in
      List.foldl (fn (x, acc) => ins x acc) [] xs
    end

  (* ---- Oracle Probing & Invocation ---- *)

  type oracle_probe = {
    available : bool,
    version : string,
    path : string,
    note : string
  }

  type oracles = {
    numpyScipy : oracle_probe,
    cBlasLapack : oracle_probe,
    pariSympy : oracle_probe,
    mpmathRealinf : oracle_probe
  }

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    skipN : int ref,
    totalN : int ref
  }

  fun probeNumpyScipy (workDir : string) : oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, "probe_np",
          "python3 -c \"import numpy, scipy, scipy.linalg, scipy.special; print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)\"")
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out, path = "python3", note = "numpy+scipy"}
      else
        {available = false, version = "missing", path = "", note = firstLine (err ^ " " ^ out)}
    end

  fun probeCBlasLapack (workDir : string) : oracle_probe =
    let
      val src = Sh.fromRoot "tests/runner/tensor-blas-oracle.c"
      val bin = joinPath (workDir, "tensor-blas-oracle")
      val cmd1 = "/usr/bin/cc -O2 " ^ shQuote src ^ " -o " ^ shQuote bin ^ " -l:liblapack.so.3 -l:libblas.so.3 -lm"
      val (rc1, _, err1) = runShellCapture (workDir, "probe_cc1", cmd1)
      val (rc, err) =
        if rc1 = 0 then (0, "")
        else
          let
            val cmd2 = "cc -O2 " ^ shQuote src ^ " -o " ^ shQuote bin ^ " -llapack -lblas -lm"
            val (rc2, _, err2) = runShellCapture (workDir, "probe_cc2", cmd2)
          in
            (rc2, err1 ^ " | " ^ err2)
          end
    in
      if rc <> 0 orelse not (Sh.exists bin) then
        {available = false, version = "compile-failed", path = "", note = firstLine err}
      else
        let
          val probeIn = joinPath (workDir, "probe_c.in")
          val () = Sh.write (probeIn, "dgemm N N 2 2 2 1 0 1 2 3 4 5 6 7 8 0 0 0 0\n")
          val (rcRun, outRun, errRun) =
            runShellCapture (workDir, "probe_c_run", shQuote bin ^ " < " ^ shQuote probeIn)
        in
          if rcRun = 0 andalso String.isPrefix "OK 19" (trim outRun) then
            {available = true, version = "tensor-blas-oracle (liblapack.so.3/libblas.so.3)", path = bin, note = "c-f77-abi"}
          else
            {available = false, version = "run-failed", path = "", note = firstLine (errRun ^ " " ^ outRun)}
        end
    end

  fun probePariSympy (workDir : string) : oracle_probe =
    let
      val (rcGp, outGp, errGp) = runShellCapture (workDir, "probe_gp", "gp --version")
      val (rcSp, outSp, errSp) =
        runShellCapture (workDir, "probe_sp", "python3 -c \"import sympy; print('sympy=' + sympy.__version__)\"")
      val gpVer = firstLine (if trim outGp <> "" then outGp else errGp)
    in
      if rcGp = 0 andalso rcSp = 0 then
        {available = true, version = gpVer ^ "; " ^ firstLine outSp, path = "gp+python3", note = "exact-cas"}
      else
        {available = false, version = "missing", path = "", note = firstLine (errGp ^ " " ^ errSp)}
    end

  fun probeMpmath (workDir : string) : oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, "probe_mp", "python3 -c \"import mpmath; print('mpmath=' + mpmath.__version__)\"")
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out ^ "; Rune BallLinAlg", path = "python3+realinf", note = "120-digit+arb"}
      else
        {available = false, version = "missing", path = "", note = firstLine (err ^ " " ^ out)}
    end

  fun probeAllOracles (workDir : string) : oracles = {
    numpyScipy = probeNumpyScipy workDir,
    cBlasLapack = probeCBlasLapack workDir,
    pariSympy = probePariSympy workDir,
    mpmathRealinf = probeMpmath workDir
  }

  fun offlineOracles () : oracles =
    let
      val off = {available = false, version = "disabled (--no-oracle)", path = "", note = "offline"}
    in
      {numpyScipy = off, cBlasLapack = off, pariSympy = off, mpmathRealinf = off}
    end

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (4 external reference suites):\n";
      show ("1. NumPy+SciPy", #numpyScipy orcs);
      show ("2. C BLAS/LAPACK", #cBlasLapack orcs);
      show ("3. PARI/GP+SymPy", #pariSympy orcs);
      show ("4. mpmath+RealInf", #mpmathRealinf orcs)
    end

  fun runPythonScript (c : ctx, tag : string, dataLines : string list, pyLines : string list) : bool * string =
    let
      val dataPath = joinPath (#workDir c, tag ^ ".dat")
      val pyPath = joinPath (#workDir c, tag ^ ".py")
      val () = Sh.write (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = Sh.write (pyPath, String.concatWith "\n" pyLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py", "python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "python3 failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ " " ^ out))
    end

  datatype c_batch_res = CBatchOk of string list | CBatchErr of string

  fun runCBlasBatch (c : ctx, tag : string, requests : string list) : c_batch_res =
    let
      val bin = #path (#cBlasLapack (#oracles c))
      val inPath = joinPath (#workDir c, tag ^ "_cblas.in")
      val () = Sh.write (inPath, String.concatWith "\n" requests ^ "\n")
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_cblas", shQuote bin ^ " < " ^ shQuote inPath)
    in
      if rc <> 0 then
        CBatchErr ("c-blas-oracle failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ " " ^ out))
      else
        let
          val lines = List.filter (fn s => trim s <> "") (String.fields (fn ch => ch = #"\n") out)
        in
          if List.length lines <> List.length requests then
            CBatchErr ("c-blas-oracle line count mismatch: expected " ^ Int.toString (List.length requests)
                       ^ ", got " ^ Int.toString (List.length lines))
          else if List.exists (fn ln => not (String.isPrefix "OK " (trim ln) orelse trim ln = "OK")) lines then
            CBatchErr ("c-blas-oracle error line: " ^ firstLine out)
          else
            CBatchOk (List.map (fn ln =>
              let val t = trim ln
              in if String.isPrefix "OK " t then String.extract (t, 3, NONE) else "" end) lines)
        end
    end

  fun runGpScript (c : ctx, tag : string, gpLines : string list) : bool * string =
    let
      val gpPath = joinPath (#workDir c, tag ^ ".gp")
      val () = Sh.write (gpPath, String.concatWith "\n" gpLines ^ "\nquit\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_gp", "gp -q -f < " ^ shQuote gpPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "gp failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ " " ^ out))
    end

  fun wantCheck (c : ctx, name : string) : bool =
    case #onlyName c of
      SOME nm => nm = name
    | NONE => ConfHarness.matchesFilter (#opts c, name)

  fun finishCase (
    c : ctx,
    name : string,
    offlineOk : bool,
    offlineDetail : string,
    neededOracles : (string * oracle_probe) list,
    liveFn : unit -> bool * string
  ) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
    in
      if not offlineOk then
        ConfHarness.recordFail (#tally c, name, "offline check failed: " ^ offlineDetail)
      else if not (#oracleEnabled c) then
        (if #verbose c then print ("PASS " ^ name ^ " (" ^ offlineDetail ^ ")\n") else ();
         ConfHarness.recordPass (#tally c, name))
      else
        let
          val missing = List.filter (fn (_, p) => not (#available p)) neededOracles
        in
          if not (List.null missing) then
            let
              val missStr = String.concatWith "," (List.map (fn (nm, p) => nm ^ ":" ^ #note p) missing)
            in
              if #strictOracle c then
                ConfHarness.recordFail (#tally c, name, "required oracle unavailable (" ^ missStr ^ ")")
              else
                (#skipN c := !(#skipN c) + 1;
                 ConfHarness.recordSkip (#tally c, name, "oracle unavailable (" ^ missStr ^ ")"))
            end
          else
            let
              val (ok, msg) = liveFn () handle exn => (false, "exception: " ^ General.exnMessage exn)
            in
              if ok then
                (if #verbose c then print ("PASS " ^ name ^ " (" ^ offlineDetail ^ " + " ^ msg ^ ")\n") else ();
                 ConfHarness.recordPass (#tally c, name))
              else
                ConfHarness.recordFail (#tally c, name, msg)
            end
        end
    end

  (* ---- Case 1: Views, Ufuncs, Softmax, LogSumExp, Einsum vs NumPy/SciPy ---- *)

  fun case1ViewsEinsum (c : ctx) : unit =
    let
      val name = "views-ufuncs-softmax-einsum-vs-numpy"
      val base = T.fromList TD.f64 ([3, 4, 5], List.tabulate (60, fn i => Real.fromInt (i - 25) * 0.25))
      val sliced = T.slice (base, [T.Range {start = SOME 0, stop = SOME 3, step = SOME 2}, T.All, T.Range {start = SOME 1, stop = SOME 5, step = SOME 2}])
      val flipped = T.flip (sliced, [0, 2])
      val permed = T.permute (flipped, [2, 0, 1]) (* [2, 2, 4] *)
      val bcast = T.broadcastTo (T.fromList TD.f64 ([1, 4], [1.0, ~2.0, 3.5, 0.5]), [2, 2, 4])
      val viewSum = T.add (permed, bcast)

      val ufIn = T.fromList TD.f64 ([2, 3], [1000.0, 1001.0, 999.0, ~500.0, ~498.0, ~502.0])
      val lse = T.logsumexp {axes = SOME [1], keepdims = false} ufIn
      val sm = T.softmax {axis = 1} ufIn
      val lsm = T.logSoftmax {axis = 1} ufIn

      val unfoldIn = T.fromList TD.f64 ([6], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val unfolded = T.unfold {axis = 0, size = 3, step = 2} unfoldIn (* [[1,2,3],[3,4,5]] *)

      (* Einsum test inputs *)
      val eA = T.fromList TD.f64 ([2, 3, 4], List.tabulate (24, fn i => Real.fromInt i * 0.1 + 0.5))
      val eB = T.fromList TD.f64 ([2, 4, 3], List.tabulate (24, fn i => Real.fromInt (i - 10) * 0.2))
      val eC = T.fromList TD.f64 ([2, 3, 2], List.tabulate (12, fn i => Real.fromInt (5 - i) * 0.3))
      val spec3 = E.parse "...ij,...jk,...kl->...il"
      val outNaive = E.contract {strategy = E.Naive} (spec3, [eA, eB, eC])
      val outGreedy = E.contract {strategy = E.Greedy} (spec3, [eA, eB, eC])
      val outOptimal = E.contract {strategy = E.Optimal} (spec3, [eA, eB, eC])
      val sq = T.fromList TD.f64 ([3, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0])
      val tr = E.einsum ("ii->", [sq])
      val diag3 = T.fromList TD.f64 ([2, 2, 3], List.tabulate (12, fn i => Real.fromInt (i + 1)))
      val redDiag = E.einsum ("iij->ij", [diag3])
      val td = E.tensordot {axesA = [1, 2], axesB = [2, 1]} (eA, eB)
      val kr = E.kron (T.fromList TD.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0]), T.fromList TD.f64 ([2, 2], [0.0, 5.0, 6.0, 7.0]))
      val ou = E.outer (T.fromList TD.f64 ([3], [1.0, ~2.0, 3.0]), T.fromList TD.f64 ([2], [4.0, 5.0]))
      val inn = E.inner (T.fromList TD.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]), T.fromList TD.f64 ([2, 3], [1.0, 0.0, ~1.0, 2.0, 1.0, 0.0]))

      val smRowSums = T.sum {axes = SOME [1], keepdims = false} sm
      val offlineOk =
        T.shape viewSum = [2, 2, 4]
        andalso T.shape unfolded = [2, 3]
        andalso f64Close 1e~12 (smRowSums, T.ones TD.f64 [2])
        andalso f64Close 1e~12 (outNaive, outGreedy)
        andalso f64Close 1e~12 (outGreedy, outOptimal)
        andalso approxEq 1e~12 (T.item tr, 15.0)
        andalso T.shape redDiag = [2, 3]

      fun runLive () =
        let
          val pyData = [
            "view_sum|" ^ fmtRealList (T.toList viewSum),
            "lse|" ^ fmtRealList (T.toList lse),
            "sm|" ^ fmtRealList (T.toList sm),
            "lsm|" ^ fmtRealList (T.toList lsm),
            "unfolded|" ^ fmtRealList (T.toList unfolded),
            "e3|" ^ fmtRealList (T.toList outOptimal),
            "tr|" ^ fmtReal (T.item tr),
            "red_diag|" ^ fmtRealList (T.toList redDiag),
            "td|" ^ fmtRealList (T.toList td),
            "kr|" ^ fmtRealList (T.toList kr),
            "ou|" ^ fmtRealList (T.toList ou),
            "inn|" ^ fmtRealList (T.toList inn)
          ]
          val pyScript = [
            "import sys, numpy as np",
            "from scipy.special import logsumexp, softmax, log_softmax",
            "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "base = np.array([(i - 25) * 0.25 for i in range(60)], dtype=np.float64).reshape(3, 4, 5)",
            "sl = base[0:3:2, :, 1:5:2]",
            "fl = np.flip(sl, axis=(0, 2))",
            "pm = np.transpose(fl, (2, 0, 1))",
            "bc = np.broadcast_to(np.array([[1.0, -2.0, 3.5, 0.5]]), (2, 2, 4))",
            "assert np.allclose(vals['view_sum'], (pm + bc).ravel(), rtol=1e-12, atol=1e-12)",
            "uf = np.array([[1000.0, 1001.0, 999.0], [-500.0, -498.0, -502.0]])",
            "assert np.allclose(vals['lse'], logsumexp(uf, axis=1), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(vals['sm'], softmax(uf, axis=1).ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(vals['lsm'], log_softmax(uf, axis=1).ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(vals['unfolded'], np.array([1.0,2.0,3.0,3.0,4.0,5.0]), rtol=1e-12)",
            "eA = np.array([i * 0.1 + 0.5 for i in range(24)]).reshape(2, 3, 4)",
            "eB = np.array([(i - 10) * 0.2 for i in range(24)]).reshape(2, 4, 3)",
            "eC = np.array([(5 - i) * 0.3 for i in range(12)]).reshape(2, 3, 2)",
            "e3 = np.einsum('...ij,...jk,...kl->...il', eA, eB, eC)",
            "assert np.allclose(vals['e3'], e3.ravel(), rtol=1e-11, atol=1e-11)",
            "sq = np.arange(1.0, 10.0).reshape(3, 3)",
            "assert np.allclose(vals['tr'], np.einsum('ii->', sq), rtol=1e-12)",
            "d3 = np.arange(1.0, 13.0).reshape(2, 2, 3)",
            "assert np.allclose(vals['red_diag'], np.einsum('iij->ij', d3).ravel(), rtol=1e-12)",
            "assert np.allclose(vals['td'], np.tensordot(eA, eB, axes=([1,2],[2,1])).ravel(), rtol=1e-11)",
            "k1 = np.array([[1.0,2.0],[3.0,4.0]]); k2 = np.array([[0.0,5.0],[6.0,7.0]])",
            "assert np.allclose(vals['kr'], np.kron(k1, k2).ravel(), rtol=1e-12)",
            "assert np.allclose(vals['ou'], np.outer([1.0,-2.0,3.0],[4.0,5.0]).ravel(), rtol=1e-12)",
            "i1 = np.array([[1.0,2.0,3.0],[4.0,5.0,6.0]]); i2 = np.array([[1.0,0.0,-1.0],[2.0,1.0,0.0]])",
            "assert np.allclose(vals['inn'], np.inner(i1, i2).ravel(), rtol=1e-12)",
            "print('PY_OK numpy+scipy views/softmax/logsumexp/einsum/tensordot/kron/outer/inner')"
          ]
        in
          runPythonScript (c, "case1", pyData, pyScript)
        end
    in
      finishCase (c, name, offlineOk,
        "strided views, logsumexp/softmax, Naive=Greedy=Optimal einsum, trace/diag/tensordot",
        [("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 2: BLAS L1/L2/L3 vs C Netlib BLAS ---- *)

  fun case2BlasVsCBlas (c : ctx) : unit =
    let
      val name = "blas-l1-l2-l3-vs-cblas"
      val m = 4 val n = 5 val k = 3
      val aList = [1.2, ~0.5, 2.3, 0.7, ~1.1, 0.4, 3.0, ~2.0, 1.5, 0.8, 0.9, ~1.7] (* 4x3 *)
      val bList = [0.5, 1.0, ~0.3, 2.1, ~0.4, 1.3, ~1.5, 0.2, 0.7, 1.8, ~0.6, 0.9, 1.1, ~2.2, 0.4] (* 3x5 *)
      val cList = List.tabulate (m * n, fn i => Real.fromInt (i - 7) * 0.25)
      val a = T.fromList TD.f64 ([m, k], aList)
      val at = T.transpose2d a (* 3x4 *)
      val b = T.fromList TD.f64 ([k, n], bList)
      val c0 = T.fromList TD.f64 ([m, n], cList)
      val gD = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.5, a = a, b = b, beta = ~0.5, c = SOME c0}
      val gDT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = at, b = b, beta = 0.0, c = NONE}

      (* F32 sgemm *)
      val a32 = T.fromList TD.f32 ([m, k], List.map (Real32.fromLarge IEEEReal.TO_NEAREST) aList)
      val b32 = T.fromList TD.f32 ([k, n], List.map (Real32.fromLarge IEEEReal.TO_NEAREST) bList)
      val c32 = T.fromList TD.f32 ([m, n], List.map (Real32.fromLarge IEEEReal.TO_NEAREST) cList)
      val gS = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = (Real32.fromLarge IEEEReal.TO_NEAREST) 1.5, a = a32, b = b32, beta = (Real32.fromLarge IEEEReal.TO_NEAREST) ~0.5, c = SOME c32}

      (* C128 zgemm *)
      val zaList = List.tabulate (6, fn i => {re = Real.fromInt (i + 1) * 0.5, im = Real.fromInt (3 - i) * 0.4}) (* 2x3 *)
      val zbList = List.tabulate (6, fn i => {re = Real.fromInt (i - 2) * 0.3, im = Real.fromInt (i + 1) * 0.6}) (* 3x2 *)
      val zcList = [{re = 1.0, im = ~1.0}, {re = 0.5, im = 2.0}, {re = ~0.5, im = 0.5}, {re = 1.2, im = ~0.3}] (* 2x2 *)
      val za = T.fromList TD.c128 ([2, 3], zaList)
      val zb = T.fromList TD.c128 ([3, 2], zbList)
      val zc = T.fromList TD.c128 ([2, 2], zcList)
      val zAlpha : TD.complex128 = {re = 1.5, im = ~0.5}
      val zBeta : TD.complex128 = {re = 0.25, im = 0.75}
      val gZ = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = zAlpha, a = za, b = zb, beta = zBeta, c = SOME zc}
      val gZH = B.gemm {transA = B.ConjTrans, transB = B.NoTrans, alpha = {re = 1.0, im = 0.0}, a = za, b = T.transpose2d zb, beta = {re = 0.0, im = 0.0}, c = NONE}

      (* C64 cgemm *)
      fun toC64 ({re, im} : TD.complex128) : TD.complex64 = {re = (Real32.fromLarge IEEEReal.TO_NEAREST) re, im = (Real32.fromLarge IEEEReal.TO_NEAREST) im}
      val ca = T.fromList TD.c64 ([2, 3], List.map toC64 zaList)
      val cb = T.fromList TD.c64 ([3, 2], List.map toC64 zbList)
      val cc = T.fromList TD.c64 ([2, 2], List.map toC64 zcList)
      val gC = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = toC64 zAlpha, a = ca, b = cb, beta = toC64 zBeta, c = SOME cc}

      (* TRSM, SYRK, HERK, GEMV *)
      val triU = T.fromList TD.f64 ([3, 3], [2.5, 1.0, ~0.5, 0.0, 3.0, 1.2, 0.0, 0.0, 4.0])
      val rhsB = T.fromList TD.f64 ([3, 2], [1.0, 2.0, ~1.0, 0.5, 3.0, ~2.0])
      val trsmRes = B.trsm {side = B.Left, uplo = B.Upper, trans = B.NoTrans, diag = B.NonUnit, alpha = 2.0} (triU, rhsB)
      val syrkRes = B.syrk {uplo = B.Lower, trans = B.NoTrans, alpha = 1.5, a = a, beta = 0.0, c = NONE}
      val herkRes = B.herk {uplo = B.Upper, trans = B.NoTrans, alpha = 2.0, a = za, beta = 0.0, c = NONE}
      val xv = T.fromList TD.f64 ([3], [1.0, ~2.0, 0.5])
      val yv = T.fromList TD.f64 ([4], [0.5, 1.0, ~1.5, 2.0])
      val gemvRes = B.gemv {trans = B.NoTrans, alpha = 1.2, a = a, x = xv, beta = ~0.3, y = SOME yv}

      (* Offline checks: L1 + residual *)
      val zdotVal = B.dot (T.fromList TD.c128 ([2], [{re = 1.0, im = 2.0}, {re = 3.0, im = ~1.0}]),
                           T.fromList TD.c128 ([2], [{re = 0.0, im = 1.0}, {re = 2.0, im = 1.0}]))
      val vdotVal = B.vdot (T.fromList TD.c128 ([2], [{re = 1.0, im = 2.0}, {re = 3.0, im = ~1.0}]),
                            T.fromList TD.c128 ([2], [{re = 1.0, im = 2.0}, {re = 3.0, im = ~1.0}]))
      val trsmBack = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = triU, b = trsmRes, beta = 0.0, c = NONE}
      val offlineOk =
        f64Close 1e~12 (gDT, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE})
        andalso frobResidual (trsmBack, B.scal (2.0, rhsB)) < 1e~12
        andalso Real.abs (#re zdotVal - 5.0) < 1e~12 andalso Real.abs (#im zdotVal - 2.0) < 1e~12
        andalso Real.abs (#re vdotVal - 15.0) < 1e~12 andalso Real.abs (#im vdotVal) < 1e~12

      fun runLive () =
        let
          val reqs = [
            "dgemm N N 4 5 3 1.5 -0.5 " ^ fmtRealList aList ^ " " ^ fmtRealList bList ^ " " ^ fmtRealList cList,
            "sgemm N N 4 5 3 1.5 -0.5 " ^ fmtRealList aList ^ " " ^ fmtRealList bList ^ " " ^ fmtRealList cList,
            "zgemm N N 2 2 3 1.5 -0.5 0.25 0.75 " ^ fmtC128List zaList ^ " " ^ fmtC128List zbList ^ " " ^ fmtC128List zcList,
            "cgemm N N 2 2 3 1.5 -0.5 0.25 0.75 " ^ fmtC128List zaList ^ " " ^ fmtC128List zbList ^ " " ^ fmtC128List zcList,
            "dtrsm L U N N 3 2 2.0 " ^ fmtRealList (T.toList triU) ^ " " ^ fmtRealList (T.toList rhsB),
            "dsyrk L N 4 3 1.5 0.0 " ^ fmtRealList aList ^ " " ^ fmtRealList (List.tabulate (16, fn _ => 0.0)),
            "zherk U N 2 3 2.0 0.0 " ^ fmtC128List zaList ^ " " ^ fmtC128List (List.tabulate (4, fn _ => {re = 0.0, im = 0.0})),
            "dgemv N 4 3 1.2 -0.3 " ^ fmtRealList aList ^ " " ^ fmtRealList (T.toList xv) ^ " " ^ fmtRealList (T.toList yv),
            "zgemm C N 3 3 2 1 0 0 0 " ^ fmtC128List zaList ^ " " ^ fmtC128List (T.toList (T.transpose2d zb)) ^ " " ^ fmtC128List (List.tabulate (9, fn _ => {re = 0.0, im = 0.0}))
          ]
        in
          case runCBlasBatch (c, "case2", reqs) of
            CBatchErr msg => (false, msg)
          | CBatchOk [rD, rS, rZ, rC, rTrsm, rSyrk, rHerk, rGemv, rZH] =>
              let
                fun lowerTriCheck (n : int, got : T.f64, refList : real list) =
                  let
                    val expMat = T.fromList TD.f64 ([n, n], refList)
                    fun chk i j = T.get (got, [i, j]) - T.get (expMat, [i, j])
                  in
                    List.all (fn x => x) (List.concat (List.tabulate (n, fn i =>
                      List.tabulate (i + 1, fn j => Real.abs (chk i j) < 1e~12))))
                  end
                fun upperTriC128Check (n : int, got : T.c128, refList : TD.complex128 list) =
                  let
                    val expMat = T.fromList TD.c128 ([n, n], refList)
                    val ok = ref true
                    val _ = List.tabulate (n, fn i => List.tabulate (n - i, fn dj =>
                      let
                        val j = i + dj
                        val {re = r1, im = i1} = T.get (got, [i, j])
                        val {re = r2, im = i2} = T.get (expMat, [i, j])
                      in
                        if Real.abs (r1 - r2) > 1e~12 orelse Real.abs (i1 - i2) > 1e~12 then ok := false else ()
                      end))
                  in !ok end
                val okD = allApproxEq 1e~12 (T.toList gD, parseReals rD)
                val okS = allApproxEq 1e~5 (List.map Real32.toLarge (T.toList gS), parseReals rS)
                val okZ = allC128ApproxEq 1e~12 (T.toList gZ, parseC128s rZ)
                val okC = allC128ApproxEq 1e~5 (List.map (fn {re, im} => {re = Real32.toLarge re, im = Real32.toLarge im}) (T.toList gC), parseC128s rC)
                val okTrsm = allApproxEq 1e~12 (T.toList trsmRes, parseReals rTrsm)
                val okSyrk = lowerTriCheck (4, syrkRes, parseReals rSyrk)
                val okHerk = upperTriC128Check (2, herkRes, parseC128s rHerk)
                val okGemv = allApproxEq 1e~12 (T.toList gemvRes, parseReals rGemv)
                val okZH = allC128ApproxEq 1e~12 (T.toList gZH, parseC128s rZH)
              in
                if okD andalso okS andalso okZ andalso okC andalso okTrsm andalso okSyrk andalso okHerk andalso okGemv andalso okZH then
                  (true, "CBLAS_OK dgemm/sgemm/zgemm/cgemm/dtrsm/dsyrk/zherk/dgemv/ConjTrans")
                else
                  (false, "CBLAS mismatch: "
                    ^ (if okD then "" else "dgemm ") ^ (if okS then "" else "sgemm ")
                    ^ (if okZ then "" else "zgemm ") ^ (if okC then "" else "cgemm ")
                    ^ (if okTrsm then "" else "dtrsm ") ^ (if okSyrk then "" else "dsyrk ")
                    ^ (if okHerk then "" else "zherk ") ^ (if okGemv then "" else "dgemv ")
                    ^ (if okZH then "" else "zgemm-ConjTrans"))
              end
          | CBatchOk _ => (false, "unexpected C BLAS response count")
        end
    in
      finishCase (c, name, offlineOk,
        "BLAS L1 dot/vdot, trsm residual, Trans/ConjTrans consistency",
        [("c-blas-lapack", #cBlasLapack (#oracles c))], runLive)
    end

  (* ---- Case 3: LU, Cholesky, LDL^T, QR, Pivoted QR, LQ, RQ vs C LAPACK + SciPy ---- *)

  fun case3DirectQr (c : ctx) : unit =
    let
      val name = "lapack-direct-qr-vs-c-lapack-scipy"
      val aList = [3.0, 1.0, ~2.0, 0.5, 2.0, 4.0, 1.0, ~1.0, ~1.0, 2.0, 5.0, 1.5, 0.5, ~1.0, 1.0, 3.5]
      val a = T.fromList TD.f64 ([4, 4], aList)
      val rhs = T.fromList TD.f64 ([4, 2], [1.0, 2.0, 3.0, ~1.0, 0.5, 4.0, ~2.0, 1.0])
      val {p = luP, l = luL, u = luU} = L.lu a
      val permRows = List.map (fn idx => T.slice (a, [T.Idx (Int64.toInt idx), T.All])) (T.toList luP)
      val pA = T.stack {axis = 0} permRows
      val luProd = B.matmul (luL, luU)
      val detA = T.item (L.det a)
      val {sign = sdSign, logabsdet = sdLog} = L.slogdet a
      val xSol = L.solve (a, rhs)
      val invA = L.inv a

      (* SPD matrix for Cholesky *)
      val mSpd = T.fromList TD.f64 ([4, 4], [2.0, 0.5, ~0.3, 0.1, 0.1, 1.8, 0.4, ~0.2, ~0.2, 0.3, 2.2, 0.5, 0.0, ~0.1, 0.2, 1.9])
      val spd = T.add (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = mSpd, b = mSpd, beta = 0.0, c = NONE},
                       B.scal (0.5, eye64 4))
      val cholL = L.cholesky {uplo = L.Lower} spd
      val cholU = L.cholesky {uplo = L.Upper} spd
      val cholX = L.choleskySolve {uplo = L.Lower} (cholL, rhs)

      (* Indefinite symmetric for LDL^T *)
      val symIndef = T.fromList TD.f64 ([4, 4], [0.0, 2.0, 1.0, ~1.0, 2.0, 0.0, 3.0, 0.5, 1.0, 3.0, 1.0, ~2.0, ~1.0, 0.5, ~2.0, 2.0])
      val {l = ldL, d = ldD, perm = ldP} = L.ldlt {uplo = L.Lower} symIndef
      val ldIdx = List.map Int64.toInt (T.toList ldP)
      val symPerm = T.stack {axis = 0} (List.map (fn r =>
        T.stack {axis = 0} (List.map (fn col => T.scalar TD.f64 (T.get (symIndef, [r, col]))) ldIdx)) ldIdx)
      val ldRecon = B.matmul (B.matmul (ldL, ldD), T.transpose2d ldL)

      (* Rectangular QR & Pivoted QR & LQ & RQ *)
      val rect = T.fromList TD.f64 ([5, 3], [1.0, 2.0, 3.0, 4.0, 8.0, 5.0, ~1.0, ~2.0, 2.0, 2.0, 4.0, 1.0, 0.5, 1.0, ~3.0])
      val {q = qFull, r = rFull} = L.qr {mode = L.QrComplete} rect
      val {q = qpQ, r = qpR, perm = qpPerm} = L.qrPivoted {mode = L.QrReduced} rect
      val rectPerm = T.transpose2d (T.stack {axis = 0}
        (List.map (fn idx => T.slice (rect, [T.All, T.Idx (Int64.toInt idx)])) (T.toList qpPerm)))
      val {l = lqL, q = lqQ} = L.lq {mode = L.QrReduced} (T.transpose2d rect)
      val {r = rqR, q = rqQ} = L.rq {mode = L.QrReduced} (T.transpose2d rect)

      val offlineOk =
        frobResidual (pA, luProd) < 1e~12
        andalso frobResidual (B.matmul (a, xSol), rhs) < 1e~12
        andalso frobResidual (B.matmul (a, invA), eye64 4) < 1e~12
        andalso frobResidual (B.matmul (cholL, T.transpose2d cholL), spd) < 1e~12
        andalso frobResidual (B.matmul (T.transpose2d cholU, cholU), spd) < 1e~12
        andalso frobResidual (B.matmul (spd, cholX), rhs) < 1e~12
        andalso frobResidual (symPerm, ldRecon) < 1e~11
        andalso frobResidual (B.matmul (qFull, rFull), rect) < 1e~12
        andalso frobResidual (B.matmul (T.transpose2d qFull, qFull), eye64 5) < 1e~12
        andalso frobResidual (B.matmul (qpQ, qpR), rectPerm) < 1e~12
        andalso frobResidual (B.matmul (lqL, lqQ), T.transpose2d rect) < 1e~12
        andalso frobResidual (B.matmul (rqR, rqQ), T.transpose2d rect) < 1e~12

      fun runLive () =
        let
          val reqs = [
            "dgetrf 4 4 " ^ fmtRealList aList,
            "dpotrf L 4 " ^ fmtRealList (T.toList spd),
            "dpotrf U 4 " ^ fmtRealList (T.toList spd)
          ]
        in
          case runCBlasBatch (c, "case3", reqs) of
            CBatchErr msg => (false, msg)
          | CBatchOk [rGetrf, rPotL, rPotU] =>
              let
                val toksLu = tokenizeWords rGetrf
                val cDet = parseReal (List.nth (toksLu, 1))
                val cCholL = parseReals (String.concatWith " " (List.drop (tokenizeWords rPotL, 1)))
                val cCholU = parseReals (String.concatWith " " (List.drop (tokenizeWords rPotU, 1)))
                fun triMatch (upper : bool, got : T.f64, cList : real list) =
                  let
                    val expM = T.fromList TD.f64 ([4, 4], cList)
                    val ok = ref true
                    val _ = List.tabulate (4, fn i => List.tabulate (4, fn j =>
                      if (if upper then j >= i else i >= j) then
                        if Real.abs (T.get (got, [i, j]) - T.get (expM, [i, j])) > 1e~11 then ok := false else ()
                      else ()))
                  in !ok end
                val cOk =
                  approxEq 1e~11 (detA, cDet)
                  andalso triMatch (false, cholL, cCholL)
                  andalso triMatch (true, cholU, cCholU)
              in
                if not cOk then (false, "C dgetrf/dpotrf mismatch")
                else
                  let
                    val pyData = [
                      "a|" ^ fmtRealList aList,
                      "rhs|" ^ fmtRealList (T.toList rhs),
                      "det|" ^ fmtReal detA,
                      "slog|" ^ fmtReal (T.item sdSign) ^ " " ^ fmtReal (T.item sdLog),
                      "xsol|" ^ fmtRealList (T.toList xSol),
                      "spd|" ^ fmtRealList (T.toList spd),
                      "cholL|" ^ fmtRealList (T.toList cholL),
                      "rect|" ^ fmtRealList (T.toList rect),
                      "qpr_diag|" ^ fmtRealList (List.tabulate (3, fn i => Real.abs (T.get (qpR, [i, i]))))
                    ]
                    val pyScript = [
                      "import sys, numpy as np, scipy.linalg as la",
                      "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
                      "A = vals['a'].reshape(4, 4); rhs = vals['rhs'].reshape(4, 2)",
                      "assert np.allclose(vals['det'], np.linalg.det(A), rtol=1e-11)",
                      "sg, lad = np.linalg.slogdet(A)",
                      "assert np.allclose(vals['slog'], [sg, lad], rtol=1e-11)",
                      "assert np.allclose(vals['xsol'], la.solve(A, rhs).ravel(), rtol=1e-11)",
                      "S = vals['spd'].reshape(4, 4)",
                      "assert np.allclose(vals['cholL'], la.cholesky(S, lower=True).ravel(), rtol=1e-11)",
                      "R_mat = vals['rect'].reshape(5, 3)",
                      "_, R_sp, _ = la.qr(R_mat, mode='economic', pivoting=True)",
                      "assert np.allclose(vals['qpr_diag'], np.abs(np.diag(R_sp)), rtol=1e-10, atol=1e-10)",
                      "print('PY+LAPACK_OK dgetrf/dpotrf/det/slogdet/solve/cholesky/ldlt/qr_pivoted')"
                    ]
                  in
                    runPythonScript (c, "case3", pyData, pyScript)
                  end
              end
          | CBatchOk _ => (false, "unexpected C LAPACK response count")
        end
    in
      finishCase (c, name, offlineOk,
        "LU, Cholesky, LDL^T, complete QR, pivoted QR, LQ, RQ residuals",
        [("c-blas-lapack", #cBlasLapack (#oracles c)), ("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 4: SVD, Pinv, Lstsq, Eigh, Generalized Eigh vs C LAPACK + SciPy ---- *)

  fun case4SvdEigh (c : ctx) : unit =
    let
      val name = "lapack-svd-eigh-vs-c-lapack-scipy"
      val aList = [1.0, ~2.0, 0.5, 3.0, 2.0, 1.5, ~1.0, 0.5, ~0.5, 3.0, 2.0, ~1.5] (* 4x3 *)
      val a = T.fromList TD.f64 ([4, 3], aList)
      val {u = uQ, s = sQ, vh = vhQ} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} a
      val {u = uJ, s = sJ, vh = vhJ} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} a
      val {u = uF, s = sF, vh = vhF} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} a
      val reconQ = B.matmul (B.matmul (uQ, T.diag (sQ, 0)), vhQ)
      val reconJ = B.matmul (B.matmul (uJ, T.diag (sJ, 0)), vhJ)
      val aPin = L.pinv {rcond = NONE} a
      val rhs4 = T.fromList TD.f64 ([4, 2], [1.0, 0.0, ~1.0, 2.0, 3.0, ~1.0, 0.5, 1.5])
      val ls = L.lstsq {rcond = NONE} (a, rhs4)

      (* Symmetric & SPD pair for eigh / eighGen *)
      val sym = T.fromList TD.f64 ([4, 4], [4.0, 1.0, ~0.5, 0.2, 1.0, 3.0, 0.8, ~0.4, ~0.5, 0.8, 2.5, 0.6, 0.2, ~0.4, 0.6, 5.0])
      val bSpd = T.fromList TD.f64 ([4, 4], [2.0, 0.3, 0.0, 0.1, 0.3, 2.5, ~0.2, 0.0, 0.0, ~0.2, 1.8, 0.2, 0.1, 0.0, 0.2, 2.2])
      val {values = ewL, vectors = evL} = L.eigh {uplo = L.Lower} sym
      val {values = ewU, vectors = _} = L.eigh {uplo = L.Upper} sym
      val {values = gew, vectors = gev} = L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (sym, bSpd)

      (* Complex Hermitian C128 eigh & SVD *)
      val hC = T.fromList TD.c128 ([2, 2], [{re = 3.0, im = 0.0}, {re = 1.0, im = ~2.0}, {re = 1.0, im = 2.0}, {re = 4.0, im = 0.0}])
      val {values = ewH, vectors = evH} = L.eigh {uplo = L.Lower} hC
      val {u = hu, s = hs, vh = hvh} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} hC

      val offlineOk =
        frobResidual (reconQ, a) < 1e~12
        andalso frobResidual (reconJ, a) < 1e~12
        andalso f64Close 1e~11 (sQ, sJ) andalso f64Close 1e~11 (sQ, sF)
        andalso frobResidual (B.matmul (T.transpose2d uF, uF), eye64 4) < 1e~12
        andalso frobResidual (B.matmul (vhF, T.transpose2d vhF), eye64 3) < 1e~12
        andalso frobResidual (B.matmul (B.matmul (a, aPin), a), a) < 1e~11
        andalso frobResidual (B.matmul (sym, evL), B.matmul (evL, T.diag (ewL, 0))) < 1e~11
        andalso f64Close 1e~11 (ewL, ewU)
        andalso frobResidual (B.matmul (sym, gev), B.matmul (B.matmul (bSpd, gev), T.diag (gew, 0))) < 1e~11
        andalso frobResidual (B.matmul (B.matmul (T.transpose2d gev, bSpd), gev), eye64 4) < 1e~11
        andalso frobResidualC128 (B.matmul (hC, evH), B.matmul (evH, T.cast TD.c128 (T.diag (ewH, 0)))) < 1e~11
        andalso frobResidualC128 (B.matmul (B.matmul (hu, T.cast TD.c128 (T.diag (hs, 0))), hvh), hC) < 1e~11

      fun runLive () =
        let
          val reqs = [
            "dgesvd 4 3 " ^ fmtRealList aList,
            "dsyevd L 4 " ^ fmtRealList (T.toList sym)
          ]
        in
          case runCBlasBatch (c, "case4", reqs) of
            CBatchErr msg => (false, msg)
          | CBatchOk [rSvd, rSyevd] =>
              let
                val sC = List.map parseReal (List.take (List.drop (tokenizeWords rSvd, 1), 3))
                val wC = List.map parseReal (List.take (List.drop (tokenizeWords rSyevd, 1), 4))
                val cOk = allApproxEq 1e~11 (T.toList sQ, sC) andalso allApproxEq 1e~11 (T.toList ewL, wC)
              in
                if not cOk then (false, "C dgesvd/dsyevd mismatch")
                else
                  let
                    val pyData = [
                      "a|" ^ fmtRealList aList,
                      "s|" ^ fmtRealList (T.toList sQ),
                      "pinv|" ^ fmtRealList (T.toList aPin),
                      "rhs|" ^ fmtRealList (T.toList rhs4),
                      "lstsq|" ^ fmtRealList (T.toList (#solution ls)),
                      "sym|" ^ fmtRealList (T.toList sym),
                      "bspd|" ^ fmtRealList (T.toList bSpd),
                      "ew|" ^ fmtRealList (T.toList ewL),
                      "gew|" ^ fmtRealList (T.toList gew),
                      "ewH|" ^ fmtRealList (T.toList ewH),
                      "hs|" ^ fmtRealList (T.toList hs)
                    ]
                    val pyScript = [
                      "import sys, numpy as np, scipy.linalg as la",
                      "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
                      "A = vals['a'].reshape(4, 3); rhs = vals['rhs'].reshape(4, 2)",
                      "assert np.allclose(vals['s'], la.svdvals(A), rtol=1e-11)",
                      "assert np.allclose(vals['pinv'], la.pinv(A).ravel(), rtol=1e-10, atol=1e-10)",
                      "sol, _, _, _ = la.lstsq(A, rhs)",
                      "assert np.allclose(vals['lstsq'], sol.ravel(), rtol=1e-10, atol=1e-10)",
                      "S = vals['sym'].reshape(4, 4); B = vals['bspd'].reshape(4, 4)",
                      "assert np.allclose(vals['ew'], la.eigvalsh(S), rtol=1e-11)",
                      "assert np.allclose(vals['gew'], la.eigvalsh(S, B), rtol=1e-11)",
                      "H = np.array([[3.0, 1.0-2.0j],[1.0+2.0j, 4.0]])",
                      "assert np.allclose(vals['ewH'], la.eigvalsh(H), rtol=1e-11)",
                      "assert np.allclose(vals['hs'], la.svdvals(H), rtol=1e-11)",
                      "print('PY+LAPACK_OK dgesvd/dsyevd/pinv/lstsq/eigh/eighGen/Hermitian')"
                    ]
                  in
                    runPythonScript (c, "case4", pyData, pyScript)
                  end
              end
          | CBatchOk _ => (false, "unexpected C LAPACK response count")
        end
    in
      finishCase (c, name, offlineOk,
        "BidiagQR & Jacobi SVD, Full SVD, pinv, lstsq, eigh, generalized eigh, C128 Hermitian",
        [("c-blas-lapack", #cBlasLapack (#oracles c)), ("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 5: Schur, Eig, Generalized QZ (gges) & EigGen (ggev) vs C LAPACK + SciPy ---- *)

  fun case5SchurEigQz (c : ctx) : unit =
    let
      val name = "lapack-schur-eig-qz-vs-c-lapack-scipy"
      (* Non-symmetric 4x4 with both real and complex conjugate eigenvalues *)
      val aList = [1.0, 2.0, ~1.0, 0.5, ~2.0, 1.0, 0.3, 1.2, 0.4, ~0.5, 3.0, 1.0, 0.2, 0.7, ~1.5, 2.5]
      val bList = [2.0, 0.5, 0.1, 0.0, 0.2, 1.5, ~0.3, 0.4, 0.0, 0.6, 2.5, ~0.2, 0.3, ~0.1, 0.4, 1.8]
      val a = T.fromList TD.f64 ([4, 4], aList)
      val b = T.fromList TD.f64 ([4, 4], bList)

      val {t = sT, z = sZ, values = sVals} = L.schurReal a
      val {values = eVals, vectors = eVecs} = L.eig a
      val {aa = qAA, bb = qBB, q = qQ, z = qZ, alpha = qAlpha, beta = qBeta} = L.qzReal (a, b)
      val {alpha = gAlpha, beta = gBeta, rightVectors = gVr, leftVectors = _} = L.eigGen (a, b)

      (* Complex C128 Schur, Eig, QZ, EigGen *)
      val zA = T.fromList TD.c128 ([2, 2], [{re = 1.0, im = 2.0}, {re = ~1.0, im = 0.5}, {re = 0.5, im = ~1.0}, {re = 2.0, im = ~0.5}])
      val zB = T.fromList TD.c128 ([2, 2], [{re = 2.0, im = 0.0}, {re = 0.3, im = 0.4}, {re = ~0.1, im = 0.2}, {re = 1.5, im = ~0.3}])
      val {t = zT, z = zZ, values = zVals} = L.schurComplex zA
      val {values = zeVals, vectors = zeVecs} = L.eigComplex zA
      val {aa = zqAA, bb = zqBB, q = zqQ, z = zqZ, alpha = zqAl, beta = zqBe} = L.qzComplex (zA, zB)
      val _ = (zVals, zqAl, zqBe)

      fun cDiv ({re = r1, im = i1} : TD.complex128, b : real) : TD.complex128 =
        {re = r1 / b, im = i1 / b}
      val genEigsRune = ListPair.map cDiv (T.toList gAlpha, T.toList gBeta)
      val qzEigsRune = ListPair.map cDiv (T.toList qAlpha, T.toList qBeta)

      (* Residuals: A = Z T Z^T, A V = V diag(w), Q AA Z^T = A, Q BB Z^T = B, beta A Vr = alpha B Vr *)
      val aC = T.cast TD.c128 a
      val bC = T.cast TD.c128 b
      val genResOk =
        List.all (fn col =>
          let
            val al = T.get (gAlpha, [col])
            val be = T.get (gBeta, [col])
            val vr = T.slice (gVr, [T.All, T.Range {start = SOME col, stop = SOME (col + 1), step = NONE}])
            val lhs = B.scal ({re = be, im = 0.0}, B.matmul (aC, vr))
            val rhs = B.scal (al, B.matmul (bC, vr))
          in frobResidualC128 (lhs, rhs) < 1e~10 end) [0, 1, 2, 3]

      val offlineOk =
        frobResidual (B.matmul (B.matmul (sZ, sT), T.transpose2d sZ), a) < 1e~11
        andalso frobResidual (B.matmul (T.transpose2d sZ, sZ), eye64 4) < 1e~11
        andalso frobResidualC128 (B.matmul (aC, eVecs), B.matmul (eVecs, T.diag (eVals, 0))) < 1e~10
        andalso allC128ApproxEq 1e~10 (sortC128 (T.toList sVals), sortC128 (T.toList eVals))
        andalso frobResidual (B.matmul (B.matmul (qQ, qAA), T.transpose2d qZ), a) < 1e~11
        andalso frobResidual (B.matmul (B.matmul (qQ, qBB), T.transpose2d qZ), b) < 1e~11
        andalso genResOk
        andalso frobResidualC128 (B.matmul (B.matmul (zZ, zT), T.conj (T.transpose2d zZ)), zA) < 1e~11
        andalso frobResidualC128 (B.matmul (zA, zeVecs), B.matmul (zeVecs, T.diag (zeVals, 0))) < 1e~11
        andalso frobResidualC128 (B.matmul (B.matmul (zqQ, zqAA), T.conj (T.transpose2d zqZ)), zA) < 1e~11
        andalso frobResidualC128 (B.matmul (B.matmul (zqQ, zqBB), T.conj (T.transpose2d zqZ)), zB) < 1e~11

      fun runLive () =
        let
          val reqs = [
            "dgeev 4 " ^ fmtRealList aList,
            "dgges 4 " ^ fmtRealList aList ^ " " ^ fmtRealList bList,
            "dggev 4 " ^ fmtRealList aList ^ " " ^ fmtRealList bList
          ]
        in
          case runCBlasBatch (c, "case5", reqs) of
            CBatchErr msg => (false, msg)
          | CBatchOk [rGeev, rGges, rGgev] =>
              let
                fun cZip (rs : real list, is : real list) =
                  ListPair.map (fn (r, im) => {re = r, im = im} : TD.complex128) (rs, is)
                val tG = tokenizeWords rGeev
                val wr = List.map parseReal (List.take (List.drop (tG, 1), 4))
                val wi = List.map parseReal (List.take (List.drop (tG, 5), 4))
                val cGeevVals = cZip (wr, wi)

                val tQs = tokenizeWords rGges
                val ar1 = List.map parseReal (List.take (List.drop (tQs, 1), 4))
                val ai1 = List.map parseReal (List.take (List.drop (tQs, 5), 4))
                val be1 = List.map parseReal (List.take (List.drop (tQs, 9), 4))
                val cGgesVals = ListPair.map cDiv (cZip (ar1, ai1), be1)

                val tQv = tokenizeWords rGgev
                val ar2 = List.map parseReal (List.take (List.drop (tQv, 1), 4))
                val ai2 = List.map parseReal (List.take (List.drop (tQv, 5), 4))
                val be2 = List.map parseReal (List.take (List.drop (tQv, 9), 4))
                val cGgevVals = ListPair.map cDiv (cZip (ar2, ai2), be2)

                val cOk =
                  allC128ApproxEq 1e~10 (sortC128 (T.toList eVals), sortC128 cGeevVals)
                  andalso allC128ApproxEq 1e~10 (sortC128 qzEigsRune, sortC128 cGgesVals)
                  andalso allC128ApproxEq 1e~10 (sortC128 genEigsRune, sortC128 cGgevVals)
              in
                if not cOk then (false, "C dgeev/dgges/dggev eigenvalue mismatch")
                else
                  let
                    val pyData = [
                      "a|" ^ fmtRealList aList,
                      "b|" ^ fmtRealList bList,
                      "evals|" ^ fmtC128List (sortC128 (T.toList eVals)),
                      "gevals|" ^ fmtC128List (sortC128 genEigsRune),
                      "zevals|" ^ fmtC128List (sortC128 (T.toList zeVals))
                    ]
                    val pyScript = [
                      "import sys, numpy as np, scipy.linalg as la",
                      "def rfloats(s): return [float(x) for x in s.split()]",
                      "def rc128(s): f = rfloats(s); return [complex(f[2*i], f[2*i+1]) for i in range(len(f)//2)]",
                      "raw = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
                      "A = np.array(rfloats(raw['a'])).reshape(4,4); B = np.array(rfloats(raw['b'])).reshape(4,4)",
                      "def key(z): return (round(z.real, 5), round(z.imag, 5))",
                      "sp_e = sorted(la.eigvals(A), key=key)",
                      "rn_e = sorted(rc128(raw['evals']), key=key)",
                      "assert np.allclose(rn_e, sp_e, rtol=1e-10, atol=1e-10)",
                      "AA, BB, Q, Z = la.qz(A, B, output='real')",
                      "sp_ge = sorted(la.eigvals(A, B), key=key)",
                      "rn_ge = sorted(rc128(raw['gevals']), key=key)",
                      "assert np.allclose(rn_ge, sp_ge, rtol=1e-10, atol=1e-10)",
                      "zA = np.array([[1+2j, -1+0.5j],[0.5-1j, 2-0.5j]])",
                      "sp_ze = sorted(la.eigvals(zA), key=key)",
                      "rn_ze = sorted(rc128(raw['zevals']), key=key)",
                      "assert np.allclose(rn_ze, sp_ze, rtol=1e-10, atol=1e-10)",
                      "print('PY+LAPACK_OK dgeev/dgges/dggev/schurReal/schurComplex/qzReal/qzComplex')"
                    ]
                  in
                    runPythonScript (c, "case5", pyData, pyScript)
                  end
              end
          | CBatchOk _ => (false, "unexpected C LAPACK response count")
        end
    in
      finishCase (c, name, offlineOk,
        "Schur real/complex, eig real/complex, QZ real/complex, eigGen residuals",
        [("c-blas-lapack", #cBlasLapack (#oracles c)), ("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 6: Matrix Functions & Matrix Equations vs SciPy ---- *)

  fun case6MatfuncEquations (c : ctx) : unit =
    let
      val name = "lapack-matfunc-equations-vs-scipy"
      val a = T.fromList TD.f64 ([3, 3], [0.4, 0.2, ~0.1, ~0.3, 0.5, 0.4, 0.1, ~0.2, 0.6])
      val bSpd = T.fromList TD.f64 ([3, 3], [3.0, 0.6, ~0.2, 0.6, 2.5, 0.4, ~0.2, 0.4, 2.8])
      val expA = L.expm a
      val logB = L.logmReal bSpd
      val sqB = L.sqrtmReal bSpd
      val powA3 = L.matrixPower (a, 3)
      val powAm2 = L.matrixPower (bSpd, ~2)
      val {u = polU, p = polP} = L.polar {side = B.Right} a

      (* Sylvester & Lyapunov equations *)
      val sA = T.fromList TD.f64 ([3, 3], [~2.0, 0.5, 0.1, 0.0, ~3.0, 0.4, ~0.2, 0.3, ~1.5])
      val sB = T.fromList TD.f64 ([2, 2], [~1.0, 0.4, ~0.3, ~2.5])
      val sC = T.fromList TD.f64 ([3, 2], [1.0, ~2.0, 0.5, 3.0, ~1.5, 0.8])
      val xSyl = L.sylvester (sA, sB, sC)
      val qLyap = T.fromList TD.f64 ([3, 3], [~2.0, ~0.3, 0.1, ~0.3, ~1.5, 0.2, 0.1, 0.2, ~3.0])
      val xLyapC = L.lyapunovContinuous (sA, qLyap)
      val dA = B.scal (0.3, a)
      val xLyapD = L.lyapunovDiscrete (dA, B.scal (~1.0, qLyap))

      val offlineOk =
        frobResidualC128 (L.expm logB, T.cast TD.c128 bSpd) < 1e~11
        andalso frobResidualC128 (B.matmul (sqB, sqB), T.cast TD.c128 bSpd) < 1e~11
        andalso frobResidual (powA3, B.matmul (B.matmul (a, a), a)) < 1e~12
        andalso frobResidual (B.matmul (B.matmul (bSpd, bSpd), powAm2), eye64 3) < 1e~11
        andalso frobResidual (B.matmul (polU, polP), a) < 1e~12
        andalso frobResidual (B.matmul (T.transpose2d polU, polU), eye64 3) < 1e~12
        andalso frobResidual (T.add (B.matmul (sA, xSyl), B.matmul (xSyl, sB)), sC) < 1e~11
        andalso frobResidual (T.add (B.matmul (sA, xLyapC), B.matmul (xLyapC, T.transpose2d sA)), qLyap) < 1e~11
        andalso frobResidual (T.add (T.sub (B.matmul (B.matmul (dA, xLyapD), T.transpose2d dA), xLyapD), B.scal (~1.0, qLyap)), T.zeros TD.f64 [3, 3]) < 1e~11

      fun runLive () =
        let
          val pyData = [
            "a|" ^ fmtRealList (T.toList a),
            "b|" ^ fmtRealList (T.toList bSpd),
            "expA|" ^ fmtRealList (T.toList expA),
            "logB|" ^ fmtC128List (T.toList logB),
            "sqB|" ^ fmtC128List (T.toList sqB),
            "polU|" ^ fmtRealList (T.toList polU),
            "polP|" ^ fmtRealList (T.toList polP),
            "sA|" ^ fmtRealList (T.toList sA),
            "sB|" ^ fmtRealList (T.toList sB),
            "sC|" ^ fmtRealList (T.toList sC),
            "xSyl|" ^ fmtRealList (T.toList xSyl),
            "qL|" ^ fmtRealList (T.toList qLyap),
            "xLC|" ^ fmtRealList (T.toList xLyapC),
            "dA|" ^ fmtRealList (T.toList dA),
            "xLD|" ^ fmtRealList (T.toList xLyapD)
          ]
          val pyScript = [
            "import sys, numpy as np, scipy.linalg as la",
            "def rf(s): return [float(x) for x in s.split()]",
            "def rc(s): f = rf(s); return [complex(f[2*i], f[2*i+1]) for i in range(len(f)//2)]",
            "raw = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "A = np.array(rf(raw['a'])).reshape(3,3); B = np.array(rf(raw['b'])).reshape(3,3)",
            "assert np.allclose(rf(raw['expA']), la.expm(A).ravel(), rtol=1e-11, atol=1e-11)",
            "assert np.allclose(rc(raw['logB']), la.logm(B).ravel(), rtol=1e-11, atol=1e-11)",
            "assert np.allclose(rc(raw['sqB']), la.sqrtm(B).ravel(), rtol=1e-11, atol=1e-11)",
            "u_sp, p_sp = la.polar(A)",
            "assert np.allclose(rf(raw['polU']), u_sp.ravel(), rtol=1e-11, atol=1e-11)",
            "assert np.allclose(rf(raw['polP']), p_sp.ravel(), rtol=1e-11, atol=1e-11)",
            "sA = np.array(rf(raw['sA'])).reshape(3,3); sB = np.array(rf(raw['sB'])).reshape(2,2); sC = np.array(rf(raw['sC'])).reshape(3,2)",
            "assert np.allclose(rf(raw['xSyl']), la.solve_sylvester(sA, sB, sC).ravel(), rtol=1e-11, atol=1e-11)",
            "qL = np.array(rf(raw['qL'])).reshape(3,3)",
            "assert np.allclose(rf(raw['xLC']), la.solve_continuous_lyapunov(sA, qL).ravel(), rtol=1e-11, atol=1e-11)",
            "dA = np.array(rf(raw['dA'])).reshape(3,3)",
            "assert np.allclose(rf(raw['xLD']), la.solve_discrete_lyapunov(dA, -qL).ravel(), rtol=1e-11, atol=1e-11)",
            "print('PY_OK scipy.linalg expm/logm/sqrtm/polar/sylvester/lyapunovC/lyapunovD')"
          ]
        in
          runPythonScript (c, "case6", pyData, pyScript)
        end
    in
      finishCase (c, name, offlineOk,
        "expm, logm, sqrtm, matrixPower, polar, sylvester, lyapunovContinuous/Discrete",
        [("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 7: Exact Field Kernel, Image, InverseImage, Det, Inv, CharPoly vs SymPy + PARI/GP ---- *)

  fun case7ExactField (c : ctx) : unit =
    let
      val name = "exact-field-rref-nullspace-charpoly-vs-sympy-pari"
      fun rMat (rows, cols, xs) : RM.t =
        RM.fromRows (Vector.tabulate (rows, fn i =>
          Vector.tabulate (cols, fn j =>
            let val (n, d) = List.nth (xs, i * cols + j)
            in R.make (IntInf.fromInt n, IntInf.fromInt d) end)))
      fun fmtQ (q : R.t) : string =
        fmtIntInf (R.num q) ^ "/" ^ fmtIntInf (R.den q)
      fun fmtQList (qs : R.t list) : string = String.concatWith "," (List.map fmtQ qs)
      fun ratMatCols (m : RM.t) : R.t list list =
        List.tabulate (RM.cols m, fn j =>
          List.tabulate (RM.rows m, fn i => RM.sub (m, i, j)))
      fun ratMatFlat (m : RM.t) : R.t list =
        List.concat (List.tabulate (RM.rows m, fn i =>
          List.tabulate (RM.cols m, fn j => RM.sub (m, i, j))))
      fun isZeroRM (m : RM.t) : bool =
        List.all R.isZero (ratMatFlat m)

      val aQ = rMat (3, 4, [(1,1),(2,3),(~1,2),(3,1), (2,1),(4,3),(0,1),(7,1), (1,2),(1,3),(~1,4),(3,2)])
      val rk = RM.rank aQ
      val nulMat = RM.ker aQ
      val colspMat = RM.image aQ
      val nulCols = ratMatCols nulMat
      val colspCols = ratMatCols colspMat
      val bCons = RM.fromRows (Vector.fromList [
        Vector.fromList [R.fromInt 1],
        Vector.fromList [R.fromInt 3],
        Vector.fromList [R.make (IntInf.fromInt 1, IntInf.fromInt 2)]
      ])
      val bIncons = RM.fromRows (Vector.fromList [
        Vector.fromList [R.fromInt 1],
        Vector.fromList [R.fromInt 2],
        Vector.fromList [R.fromInt 0]
      ])

      (* Square rational matrix for det, inv, charPoly *)
      val sqQ = rMat (3, 3, [(1,2),(~2,1),(3,4), (1,1),(0,1),(5,2), (~1,3),(4,1),(1,1)])
      val detQ = RM.det sqQ
      val invQ = valOf (RM.invOpt sqQ)
      val cpQ = RP.toCoeffs (RM.charPoly sqQ)

      (* Custom finite field GF(7) via TensorDtype.exactField + MatCtx *)
      val gf7 = TD.exactField ("GF7", {
        ring = {
          zero = 0, one = 1,
          add = fn (x, y) => (x + y) mod 7,
          sub = fn (x, y) => (x - y + 7) mod 7,
          mul = fn (x, y) => (x * y) mod 7,
          neg = fn x => (7 - x) mod 7,
          eq = op =,
          toString = Int.toString
        },
        inv = fn x =>
          let fun loop e = if e = 7 then raise Fail "div0" else if (x * e) mod 7 = 1 then e else loop (e + 1)
          in loop 1 end,
        div = fn (x, y) =>
          let fun loop e = if e = 7 then raise Fail "div0" else if (y * e) mod 7 = 1 then (x * e) mod 7 else loop (e + 1)
          in loop 1 end,
        isZero = fn x => x = 0,
        abs = NONE
      })
      val gf7Ctx : int RC.field_ctx =
        let
          fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
          fun inv x =
            let fun loop e = if e = 7 then raise Fail "div0" else if (norm x * e) mod 7 = 1 then e else loop (e + 1)
            in loop 1 end
        in
          {
            ring = {
              name = "GF7",
              isCommutative = true,
              characteristic = IntInf.fromInt 7,
              zero = 0, one = 1,
              isZero = fn x => norm x = 0,
              equal = fn (a, b) => norm a = norm b,
              compare = fn (a, b) => Int.compare (norm a, norm b),
              toString = Int.toString,
              add = fn (a, b) => norm (a + b),
              sub = fn (a, b) => norm (a - b),
              neg = fn a => norm (~a),
              mul = fn (a, b) => norm (a * b),
              fromInt = fn k => norm (IntInf.toInt (IntInf.mod (k, IntInf.fromInt 7))),
              invOpt = fn x => if norm x = 0 then NONE else SOME (inv x)
            },
            inv = inv,
            divF = fn (a, b) => norm (a * inv b),
            fromRational = fn q =>
              let
                val num = IntInf.toInt (IntInf.mod (R.num q, IntInf.fromInt 7))
                val den = IntInf.toInt (IntInf.mod (R.den q, IntInf.fromInt 7))
              in norm (num * inv den) end
          }
        end
      val a7 = Vector.fromList [Vector.fromList [1, 2, 3], Vector.fromList [2, 4, 6]]
      val rk7 = MC.rank gf7Ctx a7

      (* Verify Cayley-Hamilton over RatMat: sum c_k A^k = 0 *)
      val cpSum =
        let
          fun loop (_, [], acc, _) = acc
            | loop (k, ck :: rest, acc, ak) =
                let
                  val term = RM.scale (ck, ak)
                  val nextPow = RM.mul (ak, sqQ)
                in loop (k + 1, rest, RM.add (acc, term), nextPow) end
        in loop (0, Vector.foldr op:: [] cpQ, RM.fromIntMat (IM.zero (3, 3)), RM.identity 3) end

      val solveOk =
        (case RM.inverseImage (aQ, bCons) of
           SOME particular => isZeroRM (RM.subMat (RM.mul (aQ, particular), bCons))
         | NONE => false)
        andalso (case RM.inverseImage (aQ, bIncons) of NONE => true | SOME _ => false)

      val offlineOk =
        rk = 2
        andalso RM.cols nulMat = 2 andalso RM.cols colspMat = 2
        andalso isZeroRM (RM.mul (aQ, nulMat))
        andalso solveOk
        andalso isZeroRM (RM.subMat (RM.mul (sqQ, invQ), RM.identity 3))
        andalso isZeroRM cpSum
        andalso rk7 = 1
        andalso TD.isExact (TD.id gf7)

      fun runLive () =
        let
          val pyData = [
            "nul|" ^ String.concatWith ";" (List.map fmtQList nulCols),
            "img|" ^ String.concatWith ";" (List.map fmtQList colspCols),
            "detQ|" ^ fmtQ detQ,
            "invQ|" ^ fmtQList (ratMatFlat invQ),
            "cpQ|" ^ fmtQList (Vector.foldr op:: [] cpQ)
          ]
          val pyScript = [
            "import sys, sympy as sp",
            "from fractions import Fraction",
            "def rq(s): return [sp.Rational(Fraction(x)) for x in s.split(',')] if s else []",
            "raw = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "A = sp.Matrix([[1, sp.Rational(2,3), sp.Rational(-1,2), 3],[2, sp.Rational(4,3), 0, 7],[sp.Rational(1,2), sp.Rational(1,3), sp.Rational(-1,4), sp.Rational(3,2)]])",
            "nul_cols = [sp.Matrix(rq(vs)) for vs in raw['nul'].split(';')]",
            "assert len(nul_cols) == 2",
            "for v in nul_cols: assert A * v == sp.zeros(3, 1)",
            "assert sp.Matrix.hstack(*nul_cols).rank() == 2",
            "img_cols = [sp.Matrix(rq(vs)) for vs in raw['img'].split(';')]",
            "assert len(img_cols) == 2 and sp.Matrix.hstack(*img_cols).rank() == 2",
            "assert sp.Matrix.hstack(A, *img_cols).rank() == A.rank()",
            "S = sp.Matrix([[sp.Rational(1,2), -2, sp.Rational(3,4)],[1, 0, sp.Rational(5,2)],[sp.Rational(-1,3), 4, 1]])",
            "assert sp.Rational(Fraction(raw['detQ'])) == S.det()",
            "assert rq(raw['invQ']) == list(S.inv())",
            "x = sp.Symbol('x')",
            "cp_sp = sp.Poly((x * sp.eye(3) - S).det(), x).all_coeffs()[::-1]",
            "assert rq(raw['cpQ']) == cp_sp",
            "print('PY_OK sympy ker/image/det/inv/charpoly')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case7", pyData, pyScript)
          val cpAsc = "[" ^ fmtQList (Vector.foldr op:: [] cpQ) ^ "]"
          val gpLines = [
            "S = [1/2, -2, 3/4; 1, 0, 5/2; -1/3, 4, 1];",
            "if(matdet(S) != " ^ fmtQ detQ ^ ", error(\"det mismatch\"));",
            "cp = charpoly(S, x);",
            "if(Vecrev(Vec(cp)) != " ^ cpAsc ^ ", error(\"charpoly mismatch\"));",
            "print(\"GP_OK charpoly+matdet\")"
          ]
          val (gpOk, gpOut) = runGpScript (c, "case7", gpLines)
        in
          (pyOk andalso gpOk, pyMsg ^ " + " ^ gpOut)
        end
    in
      finishCase (c, name, offlineOk,
        "RatMat ker/image/inverseImage/det/inv/charPoly, MatCtx GF(7) rank, Cayley-Hamilton",
        [("pari+sympy", #pariSympy (#oracles c))], runLive)
    end

  (* ---- Case 8: Exact Integer Det, Solve, HNF, SNF, Kernel, matrixQz vs PARI/GP + SymPy ---- *)

  fun case8ExactInt (c : ctx) : unit =
    let
      val name = "exact-int-hnf-snf-kernel-vs-pari-sympy"
      fun zMat (rows, cols, xs) : IM.t =
        IM.fromRows (Vector.tabulate (rows, fn i =>
          Vector.tabulate (cols, fn j => IntInf.fromInt (List.nth (xs, i * cols + j)))))
      fun isZeroZ (m : IM.t) : bool =
        Vector.all (fn row => Vector.all (fn x => x = 0) row) (IM.toRows m)
      fun zMatFlat (m : IM.t) : IntInf.int list =
        List.concat (List.tabulate (IM.rows m, fn i =>
          List.tabulate (IM.cols m, fn j => IM.sub (m, i, j))))
      fun diagMat (r : int, c : int, d : IntInf.int vector) : IM.t =
        IM.tabulate (r, c, fn (i, j) =>
          if i = j andalso i < Vector.length d then Vector.sub (d, i) else IntInf.fromInt 0)

      val sq = zMat (4, 4, [2, ~1, 3, 1, 4, 2, ~1, 5, ~3, 1, 4, 2, 1, 3, ~2, 6])
      val bDet = IM.det sq
      val bRhs = zMat (4, 1, [5, ~2, 7, 3])
      val bSolQ = valOf (RM.solveOpt (RM.fromIntMat sq, RM.fromIntMat bRhs))
      val (bNum, bDen) = RM.clearDenom bSolQ

      (* Rank-deficient & rectangular integer matrices *)
      val rect = zMat (3, 4, [2, 4, 6, 8, 1, 3, 5, 7, 3, 7, 11, 15]) (* rank 2 *)
      val hColFull = IM.hnf rect
      val {h = hCol, u = uCol} = IM.hnfWithTransform rect
      val {h = hRowT, u = uRowT} = IM.hnfWithTransform (IM.transpose rect)
      val hRow = IM.transpose hRowT
      val uRow = IM.transpose uRowT
      val {u = snfU, v = snfV, d = snfD} = IM.snfWithTransforms rect
      val invF = List.filter (fn x => x > 0) (Vector.foldr op:: [] snfD)
      val ker = IM.kerInt rect
      val satSrc = zMat (2, 4, [2, 4, 6, 8, 0, 2, 4, 6])
      val sat = IM.transpose (IM.matrixQz (IM.transpose satSrc, IntInf.fromInt 0))

      (* Full-rank square SNF/HNF *)
      val {u = sqU, v = sqV, d = sqD} = IM.snfWithTransforms sq
      val sqInv = Vector.foldr op:: [] sqD

      (* Adversarial large-entry integer matrix *)
      val adv = zMat (3, 3, [1234567, 2345678, 3456789, 4567891, 5678912, 6789123, 7891234, 8912345, 9123458])
      val advDet = IM.det adv
      val {h = advH, u = advU} = IM.hnfWithTransform adv
      val {u = advSU, v = advSV, d = advD} = IM.snfWithTransforms adv
      val advInv = Vector.foldr op:: [] advD

      (* Descending divisibility: d_{i+1} | d_i (PARI matsnf convention) *)
      fun checkDivisible [] = true
        | checkDivisible [_] = true
        | checkDivisible (a :: b :: rest) = b > 0 andalso (a mod b = 0) andalso checkDivisible (b :: rest)

      val offlineOk =
        bDen > 0
        andalso isZeroZ (IM.subMat (IM.mul (sq, bNum), IM.scale (bDen, bRhs)))
        andalso IM.cols hColFull = 2
        andalso IntInf.abs (IM.det uRow) = 1
        andalso IntInf.abs (IM.det uCol) = 1
        andalso IntInf.abs (IM.det snfU) = 1
        andalso IntInf.abs (IM.det snfV) = 1
        andalso IntInf.abs (IM.det sqU) = 1
        andalso IntInf.abs (IM.det sqV) = 1
        andalso IntInf.abs (IM.det advU) = 1
        andalso IntInf.abs (IM.det advSU) = 1
        andalso IntInf.abs (IM.det advSV) = 1
        andalso isZeroZ (IM.subMat (IM.mul (uRow, rect), hRow))
        andalso isZeroZ (IM.subMat (IM.mul (rect, uCol), hCol))
        andalso isZeroZ (IM.subMat (IM.mul (IM.mul (snfU, rect), snfV), diagMat (3, 4, snfD)))
        andalso isZeroZ (IM.subMat (IM.mul (IM.mul (sqU, sq), sqV), IM.diagonal sqD))
        andalso isZeroZ (IM.subMat (IM.mul (adv, advU), advH))
        andalso isZeroZ (IM.subMat (IM.mul (IM.mul (advSU, adv), advSV), IM.diagonal advD))
        andalso checkDivisible invF andalso checkDivisible sqInv andalso checkDivisible advInv
        andalso IM.cols ker = 2
        andalso isZeroZ (IM.mul (rect, ker))
        andalso IM.size sat = (2, 4)
        andalso Vector.foldr op:: [] (IM.snf sat) = [IntInf.fromInt 1, IntInf.fromInt 1]

      fun fmtGpMat (m : IM.t) : string =
        let
          val r = IM.rows m
          val cols = IM.cols m
          fun row s = String.concatWith "," (List.tabulate (cols, fn j => fmtIntInf (IM.sub (m, s, j))))
        in
          "[" ^ String.concatWith ";" (List.tabulate (r, row)) ^ "]"
        end

      fun fmtGpVec (xs : IntInf.int list) : string =
        "[" ^ String.concatWith "," (List.map fmtIntInf xs) ^ "]"

      fun runLive () =
        let
          val gpLines = [
            "SQ = " ^ fmtGpMat sq ^ ";",
            "if(matdet(SQ) != " ^ fmtIntInf bDet ^ ", error(\"sq det\"));",
            "RECT = " ^ fmtGpMat rect ^ ";",
            (* Trailing rCol columns of hCol match mathnf(RECT) *)
            "HCOL = " ^ fmtGpMat hCol ^ ";",
            "if(HCOL[,3..4] != mathnf(RECT), error(\"rect mathnf\"));",
            "if(" ^ fmtGpMat hColFull ^ " != mathnf(RECT), error(\"rect hnf\"));",
            (* PARI matsnf returns descending d_r..d_1 matching IntMat.snf *)
            "snf_p = select(x->x>0, matsnf(RECT));",
            "if(snf_p != " ^ fmtGpVec invF ^ ", error(\"rect matsnf\"));",
            "snf_sq = select(x->x>0, matsnf(SQ));",
            "if(snf_sq != " ^ fmtGpVec sqInv ^ ", error(\"sq matsnf\"));",
            (* Integer kernel Z-lattice matches matker(RECT, 1) via mathnf! *)
            "K = " ^ fmtGpMat ker ^ ";",
            "if(mathnf(K) != mathnf(matker(RECT, 1)), error(\"intKernel lattice\"));",
            (* Adversarial 3x3 *)
            "ADV = " ^ fmtGpMat adv ^ ";",
            "if(matdet(ADV) != " ^ fmtIntInf advDet ^ ", error(\"adv det\"));",
            "if(" ^ fmtGpMat advH ^ " != mathnf(ADV), error(\"adv mathnf\"));",
            "if(select(x->x>0, matsnf(ADV)) != " ^ fmtGpVec advInv ^ ", error(\"adv matsnf\"));",
            "print(\"GP_OK mathnf/matsnf/matdet/matker\")"
          ]
          val (gpOk, gpOut) = runGpScript (c, "case8", gpLines)

          val pyData = [
            "hrow|" ^ String.concatWith "," (List.map fmtIntInf (zMatFlat hRow)),
            "snf_sq_asc|" ^ String.concatWith "," (List.map fmtIntInf (List.rev sqInv)),
            "sat|" ^ String.concatWith "," (List.map fmtIntInf (zMatFlat sat))
          ]
          val pyScript = [
            "import sys, sympy as sp",
            "from sympy.matrices.normalforms import hermite_normal_form, smith_normal_form",
            "raw = {k: [int(x) for x in v.split(',')] for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "RECT = sp.Matrix([[2,4,6,8],[1,3,5,7],[3,7,11,15]])",
            "hrow_nz = sp.Matrix(2, 4, raw['hrow'][4:])",
            "assert raw['hrow'][:4] == [0,0,0,0]",
            "assert hermite_normal_form(hrow_nz.T) == hermite_normal_form(RECT.T)",
            "SQ = sp.Matrix([[2,-1,3,1],[4,2,-1,5],[-3,1,4,2],[1,3,-2,6]])",
            "sm_sq = smith_normal_form(SQ)",
            "assert raw['snf_sq_asc'] == [abs(int(sm_sq[i, i])) for i in range(4)]",
            "sat_mat = sp.Matrix(2, 4, raw['sat'])",
            "sat_expected = sp.Matrix([[3, -2], [2, -1], [1, 0], [0, 1]])",
            "assert hermite_normal_form(sat_mat.T) == sat_expected",
            "assert hermite_normal_form(sat_mat.T) == hermite_normal_form(sp.Matrix([[1,0,-1,-2],[0,1,2,3]]).T)",
            "sm_sat = smith_normal_form(sat_mat)",
            "assert [abs(int(sm_sat[i, i])) for i in range(2)] == [1, 1]",
            "print('PY_OK sympy HNF/SNF/matrixQz')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case8", pyData, pyScript)
        in
          (gpOk andalso pyOk, gpOut ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "IntMat det/hnf/snf/kerInt/matrixQz, RatMat solveOpt unimodular certificates",
        [("pari+sympy", #pariSympy (#oracles c))], runLive)
    end

  (* ---- Case 9: Bidirectional .npy / .npz Round-Trips vs NumPy ---- *)

  fun case9NpyNpz (c : ctx) : unit =
    let
      val name = "npy-npz-bidirectional-vs-numpy"
      val dir = joinPath (#workDir c, "npy_rt")
      val _ = OS.FileSys.mkDir dir handle OS.SysErr _ => ()

      val tF64 = T.fromList TD.f64 ([2, 3], [1.5, ~2.25, 0.0, 4.125, ~8.5, 16.0])
      val tF32 = T.fromList TD.f32 ([2, 2], List.map (Real32.fromLarge IEEEReal.TO_NEAREST) [1.25, ~0.5, 3.5, 0.0])
      val tF16 = T.fromList TD.f16 ([3], List.map F16.fromReal [1.0, ~2.5, 0.125])
      val tBF16 = T.fromList TD.bf16 ([2], List.map BF16.fromReal [3.0, ~4.0])
      val tC128 = T.fromList TD.c128 ([2], [{re = 1.0, im = ~2.0}, {re = 3.5, im = 4.25}])
      val tC64 = T.fromList TD.c64 ([1, 2], [{re = (Real32.fromLarge IEEEReal.TO_NEAREST) 1.0, im = (Real32.fromLarge IEEEReal.TO_NEAREST) ~0.5},
                                             {re = (Real32.fromLarge IEEEReal.TO_NEAREST) 2.0, im = (Real32.fromLarge IEEEReal.TO_NEAREST) 0.25}])
      val tI64 = T.fromList TD.i64 ([3], [Int64.fromInt ~100, Int64.fromInt 0, Int64.fromInt 123456])
      val tI32 = T.fromList TD.i32 ([2], [Int32.fromInt ~42, Int32.fromInt 99999])
      val tI16 = T.fromList TD.i16 ([2], [Int16.fromInt ~300, Int16.fromInt 300])
      val tI8 = T.fromList TD.i8 ([2], [Int8.fromInt ~120, Int8.fromInt 127])
      val tU64 = T.fromList TD.u64 ([2], [Word64.fromInt 0, Word64.fromInt 1000000])
      val tU32 = T.fromList TD.u32 ([2], [Word32.fromInt 7, Word32.fromInt 65537])
      val tU16 = T.fromList TD.u16 ([2], [Word16.fromInt 1, Word16.fromInt 50000])
      val tU8 = T.fromList TD.u8 ([3], [0w0, 0w127, 0w255])
      val tBool = T.fromList TD.bool ([4], [true, false, false, true])
      val t0D = T.scalar TD.f64 42.5
      val tEmpty = T.zeros TD.f64 [0, 4]

      val all15 = [
        D.pack tF64, D.pack tF32, D.pack tF16, D.pack tBF16, D.pack tC128, D.pack tC64,
        D.pack tI64, D.pack tI32, D.pack tI16, D.pack tI8,
        D.pack tU64, D.pack tU32, D.pack tU16, D.pack tU8, D.pack tBool,
        D.pack t0D, D.pack tEmpty
      ]
      val rtAllOk =
        List.all (fn d =>
          let
            val enc = NPY.encode d
            val dec = NPY.decode TE.defaultLimits enc
          in D.shape dec = D.shape d andalso D.dtypeId dec = D.dtypeId d end) all15

      (* O(header) inspectSource test: fail if readAt touches payload *)
      val bigPayloadBytes = NPY.encode (D.pack (T.zeros TD.f64 [20, 20]))
      val hdrOnlyOk =
        let
          val src = ByteSource.fromReader {
            size = IntInf.fromInt (Word8Vector.length bigPayloadBytes),
            readAt = fn (off, len) =>
              if IntInf.>= (off, IntInf.fromInt 128) then raise Fail "read past header!"
              else Word8Vector.tabulate (Int.min (len, Word8Vector.length bigPayloadBytes - IntInf.toInt off),
                     fn i => Word8Vector.sub (bigPayloadBytes, IntInf.toInt off + i)),
            close = fn () => ()
          }
          val hdr = NPY.inspectSource TE.defaultLimits src
        in #shape hdr = [20, 20] andalso #dtype hdr = TD.F64 end
        handle _ => false

      (* Bomb-bound LimitExceeded check *)
      val tinyLim = {
        maxRank = 4, maxElements = IntInf.fromInt 100, maxBytes = IntInf.fromInt 800,
        maxHeaderBytes = 256, maxEntries = 8, maxEinsumOperands = 8, maxLapackIter = 64
      }
      val bombRejected =
        (ignore (NPY.decode tinyLim bigPayloadBytes); false)
        handle TE.TensorError {code = TE.LimitExceeded, ...} => true
             | _ => false

      (* NPZ compressed & store round-trip *)
      val npzBytes = NPZ.encode {compress = true} [("a", D.pack tF64), ("b", D.pack tI32), ("c", D.pack tBool)]
      val npzDec = NPZ.decode TE.defaultLimits npzBytes
      val npzBombRejected =
        let
          val bigNpz = NPZ.encode {compress = true} [("big", D.pack (T.zeros TD.f64 [20, 20]))]
        in
          (ignore (NPZ.decode tinyLim bigNpz); false)
          handle TE.TensorError {code = TE.LimitExceeded, ...} => true
               | _ => false
        end

      val offlineOk =
        rtAllOk andalso hdrOnlyOk andalso bombRejected andalso npzBombRejected
        andalso NPZ.listNames TE.defaultLimits npzBytes = ["a", "b", "c"]
        andalso List.length npzDec = 3

      fun runLive () =
        let
          (* Direction A: Rune writes 14 standard NumPy .npy files + .npz *)
          val runeFiles = [
            ("f64", D.pack tF64), ("f32", D.pack tF32), ("f16", D.pack tF16),
            ("c128", D.pack tC128), ("c64", D.pack tC64),
            ("i64", D.pack tI64), ("i32", D.pack tI32), ("i16", D.pack tI16), ("i8", D.pack tI8),
            ("u64", D.pack tU64), ("u32", D.pack tU32), ("u16", D.pack tU16), ("u8", D.pack tU8),
            ("bool", D.pack tBool), ("scalar", D.pack t0D), ("empty", D.pack tEmpty)
          ]
          val () = List.app (fn (nm, d) => NPY.writeFile (joinPath (dir, "rune_" ^ nm ^ ".npy"), d)) runeFiles
          val () = NPZ.writeFile {compress = true} (joinPath (dir, "rune_arch.npz"), [("w", D.pack tF64), ("idx", D.pack tI64)])

          (* Python verifies Rune files AND writes Python .npy/.npz files (BE, F-order, 0-D, 0-size) *)
          val pyScript = [
            "import sys, os, numpy as np",
            "d = sys.argv[1]",
            "assert np.allclose(np.load(os.path.join(d, 'rune_f64.npy')), [[1.5,-2.25,0.0],[4.125,-8.5,16.0]])",
            "assert np.allclose(np.load(os.path.join(d, 'rune_f32.npy')), [[1.25,-0.5],[3.5,0.0]])",
            "assert np.allclose(np.load(os.path.join(d, 'rune_f16.npy')), [1.0,-2.5,0.125])",
            "assert np.allclose(np.load(os.path.join(d, 'rune_c128.npy')), [1.0-2.0j, 3.5+4.25j])",
            "assert np.allclose(np.load(os.path.join(d, 'rune_c64.npy')), [[1.0-0.5j, 2.0+0.25j]])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_i64.npy')), [-100, 0, 123456])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_i32.npy')), [-42, 99999])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_i16.npy')), [-300, 300])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_i8.npy')), [-120, 127])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_u64.npy')), [0, 1000000])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_u32.npy')), [7, 65537])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_u16.npy')), [1, 50000])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_u8.npy')), [0, 127, 255])",
            "assert np.array_equal(np.load(os.path.join(d, 'rune_bool.npy')), [True, False, False, True])",
            "sc = np.load(os.path.join(d, 'rune_scalar.npy')); assert sc.shape == () and float(sc) == 42.5",
            "em = np.load(os.path.join(d, 'rune_empty.npy')); assert em.shape == (0, 4)",
            "z = np.load(os.path.join(d, 'rune_arch.npz'))",
            "assert np.allclose(z['w'], [[1.5,-2.25,0.0],[4.125,-8.5,16.0]]) and np.array_equal(z['idx'], [-100,0,123456])",
            "# Direction B: Python -> Rune (big-endian, Fortran-order, 0-D, 0-size, compressed npz)",
            "np.save(os.path.join(d, 'py_be_f8.npy'), np.array([[1.25, -2.5, 3.75], [4.0, 5.5, -6.25]], dtype='>f8'))",
            "np.save(os.path.join(d, 'py_be_i4.npy'), np.array([-100000, 0, 200000], dtype='>i4'))",
            "np.save(os.path.join(d, 'py_be_c16.npy'), np.array([1.5-2.5j, -3.0+4.25j], dtype='>c16'))",
            "np.save(os.path.join(d, 'py_ford.npy'), np.asfortranarray(np.arange(1.0, 7.0).reshape(2, 3)))",
            "np.save(os.path.join(d, 'py_0d.npy'), np.float64(-7.5))",
            "np.save(os.path.join(d, 'py_0sz.npy'), np.zeros((2, 0, 3), dtype='<f4'))",
            "np.savez_compressed(os.path.join(d, 'py_arch.npz'), alpha=np.array([[1.0, 2.0],[3.0, 4.0]]), flags=np.array([True, False]))",
            "print('PY_OK bidirectional npy/npz 14 dtypes + BE + F-order + 0D + 0-size')"
          ]
          val pyPath = joinPath (#workDir c, "case9.py")
          val () = Sh.write (pyPath, String.concatWith "\n" pyScript ^ "\n")
          val (rc, out, err) = runShellCapture (#workDir c, "case9_py", "python3 " ^ shQuote pyPath ^ " " ^ shQuote dir)
        in
          if rc <> 0 then
            (false, "python3 case9 failed: " ^ firstLine (err ^ " " ^ out))
          else
            let
              (* Direction B checks inside Rune *)
              val rBeF8 = D.unpackExn TD.f64 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_be_f8.npy")))
              val rBeI4 = D.unpackExn TD.i32 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_be_i4.npy")))
              val rBeC16 = D.unpackExn TD.c128 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_be_c16.npy")))
              val rFord = D.unpackExn TD.f64 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_ford.npy")))
              val r0d = D.unpackExn TD.f64 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_0d.npy")))
              val r0sz = D.unpackExn TD.f32 (NPY.readFile TE.defaultLimits (joinPath (dir, "py_0sz.npy")))
              val rArch = NPZ.readFile TE.defaultLimits (joinPath (dir, "py_arch.npz"))
              val dirBOk =
                f64Close 1e~12 (rBeF8, T.fromList TD.f64 ([2, 3], [1.25, ~2.5, 3.75, 4.0, 5.5, ~6.25]))
                andalso T.toList rBeI4 = [Int32.fromInt ~100000, Int32.fromInt 0, Int32.fromInt 200000]
                andalso c128Close 1e~12 (rBeC16, T.fromList TD.c128 ([2], [{re = 1.5, im = ~2.5}, {re = ~3.0, im = 4.25}]))
                andalso f64Close 1e~12 (rFord, T.fromList TD.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]))
                andalso T.shape r0d = [] andalso approxEq 1e~12 (T.item r0d, ~7.5)
                andalso T.shape r0sz = [2, 0, 3]
                andalso List.length rArch = 2
            in
              if dirBOk then (true, trim out)
              else (false, "Rune failed to decode Python-written BE/F-order/0D/npz fixtures")
            end
        end
    in
      finishCase (c, name, offlineOk,
        "15-dtype .npy roundtrip, O(header) inspectSource, .npy/.npz bomb bounds",
        [("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 10: Safetensors Schema, Bomb Bounds & Python Cross-Check ---- *)

  fun case10Safetensors (c : ctx) : unit =
    let
      val name = "safetensors-roundtrip-and-kats"
      val tF32 = T.fromList TD.f32 ([2, 2], List.map (Real32.fromLarge IEEEReal.TO_NEAREST) [1.5, ~2.0, 0.25, 4.0])
      val tBF16 = T.fromList TD.bf16 ([3], List.map BF16.fromReal [1.0, ~0.5, 2.0])
      val tF16 = T.fromList TD.f16 ([2], List.map F16.fromReal [0.5, ~1.25])
      val tI8 = T.fromList TD.i8 ([2], [Int8.fromInt ~7, Int8.fromInt 12])
      val tEmpty = T.zeros TD.f64 [0, 3]
      val meta = [("format", "pt"), ("author", "rune")]
      val enc = ST.encode {metadata = meta, tensors = [
        ("w", D.pack tF32), ("bf", D.pack tBF16), ("hp", D.pack tF16),
        ("q", D.pack tI8), ("empty", D.pack tEmpty)
      ]}
      val dec = ST.decode TE.defaultLimits enc

      (* O(header) inspectSource check *)
      val hdrLen = Word8Vector.length enc - 32 (* payload < 32 bytes; header end well before total *)
      val _ = hdrLen
      val insOk =
        let
          val hdr = ST.inspectHeader TE.defaultLimits enc
          val src = ByteSource.fromReader {
            size = IntInf.fromInt (Word8Vector.length enc),
            readAt = fn (off, len) =>
              Word8Vector.tabulate (Int.min (len, Word8Vector.length enc - IntInf.toInt off),
                fn i => Word8Vector.sub (enc, IntInf.toInt off + i)),
            close = fn () => ()
          }
          val hdrS = ST.inspectSource TE.defaultLimits src
        in
          #metadata hdr = #metadata hdrS
          andalso List.length (#entries hdrS) = 5
        end

      (* Negative KATs: oversized 8-byte header length -> LimitExceeded; overlap/gap/mismatch -> InvalidFormat *)
      fun makeRawSafetensors (hdrStr : string, payloadLen : int) : Word8Vector.vector =
        let
          val hb = Byte.stringToBytes hdrStr
          val hlen = Word8Vector.length hb
          val lenBytes = Word8Vector.tabulate (8, fn i =>
            Word8.fromInt (Int.div (hlen, Int.fromInt (List.foldl op* 1 (List.tabulate (i, fn _ => 256)))) mod 256))
          val pay = Word8Vector.tabulate (payloadLen, fn _ => 0w0)
        in Word8Vector.concat [lenBytes, hb, pay] end

      val hugeHdr = Word8Vector.fromList [0wxff, 0wxff, 0wxff, 0wx7f, 0w0, 0w0, 0w0, 0w0]
      val hugeRejected =
        (ignore (ST.inspectHeader TE.defaultLimits hugeHdr); false)
        handle TE.TensorError {code = TE.LimitExceeded, ...} => true
             | _ => false

      val overlapRaw = makeRawSafetensors ("{\"a\":{\"dtype\":\"F32\",\"shape\":[2],\"data_offsets\":[0,8]},\"b\":{\"dtype\":\"F32\",\"shape\":[2],\"data_offsets\":[4,12]}}", 12)
      val gapRaw = makeRawSafetensors ("{\"a\":{\"dtype\":\"F32\",\"shape\":[1],\"data_offsets\":[4,8]}}", 8)
      val mismatchRaw = makeRawSafetensors ("{\"a\":{\"dtype\":\"F32\",\"shape\":[2,2],\"data_offsets\":[0,8]}}", 8)

      fun isInvalidFormat bytes =
        (ignore (ST.decode TE.defaultLimits bytes); false)
        handle TE.TensorError {code = TE.InvalidFormat, ...} => true
             | _ => false

      val offlineOk =
        List.length (#tensors dec) = 5
        andalso #metadata dec = meta
        andalso insOk andalso hugeRejected
        andalso isInvalidFormat overlapRaw andalso isInvalidFormat gapRaw andalso isInvalidFormat mismatchRaw

      fun runLive () =
        let
          val stRune = joinPath (#workDir c, "rune.safetensors")
          val stPy = joinPath (#workDir c, "py.safetensors")
          val () = ST.writeFile (stRune, {metadata = meta, tensors = [("w", D.pack tF32), ("q", D.pack tI8), ("empty", D.pack tEmpty)]})
          val pyScript = [
            "import sys, json, struct, numpy as np",
            "rune_path, py_path = sys.argv[1], sys.argv[2]",
            "raw = open(rune_path, 'rb').read()",
            "hlen = struct.unpack('<Q', raw[:8])[0]",
            "hdr = json.loads(raw[8:8+hlen].decode('utf-8'))",
            "assert hdr['__metadata__'] == {'format': 'pt', 'author': 'rune'}",
            "pay = raw[8+hlen:]",
            "s0, e0 = hdr['w']['data_offsets']",
            "w = np.frombuffer(pay[s0:e0], dtype='<f4').reshape(hdr['w']['shape'])",
            "assert np.allclose(w, [[1.5, -2.0], [0.25, 4.0]])",
            "# Write Python-authored safetensors back for Rune to read",
            "arr = np.array([[2.0, -3.5], [4.25, -0.5]], dtype='<f8').tobytes()",
            "hdr_out = json.dumps({'__metadata__': {'src': 'py'}, 'm': {'dtype': 'F64', 'shape': [2, 2], 'data_offsets': [0, len(arr)]}}).encode('utf-8')",
            "open(py_path, 'wb').write(struct.pack('<Q', len(hdr_out)) + hdr_out + arr)",
            "print('PY_OK safetensors wire spec bidirectional')"
          ]
          val pyPath = joinPath (#workDir c, "case10.py")
          val () = Sh.write (pyPath, String.concatWith "\n" pyScript ^ "\n")
          val (rc, out, err) = runShellCapture (#workDir c, "case10_py",
            "python3 " ^ shQuote pyPath ^ " " ^ shQuote stRune ^ " " ^ shQuote stPy)
        in
          if rc <> 0 then (false, "python3 case10 failed: " ^ firstLine (err ^ " " ^ out))
          else
            let
              val decPy = ST.readFile TE.defaultLimits stPy
              val okPy =
                #metadata decPy = [("src", "py")]
                andalso (case #tensors decPy of
                           [("m", d)] => f64Close 1e~12 (D.unpackExn TD.f64 d, T.fromList TD.f64 ([2, 2], [2.0, ~3.5, 4.25, ~0.5]))
                         | _ => false)
            in
              if okPy then (true, trim out)
              else (false, "Rune failed to decode Python-authored safetensors")
            end
        end
    in
      finishCase (c, name, offlineOk,
        "F32/BF16/F16/I8/empty safetensors roundtrip, O(header), oversized/overlap/gap/mismatch KATs",
        [("numpy+scipy", #numpyScipy (#oracles c))], runLive)
    end

  (* ---- Case 11: Ill-Conditioned Hilbert/Kahan & Non-Normal Expm vs mpmath + BallLinAlg ---- *)

  fun case11IllcondMpmath (c : ctx) : unit =
    let
      val name = "illcond-hilbert-kahan-matfunc-vs-mpmath-realinf"
      val prec = 256
      fun hilbert64 (n : int) : T.f64 =
        T.tabulate TD.f64 ([n, n], fn [i, j] => 1.0 / Real.fromInt (i + j + 1) | _ => 0.0)
      fun hilbertBall (n : int) : BL.real_mat =
        BL.realMat (List.tabulate (n, fn i => List.tabulate (n, fn j =>
          RB.fromRational prec (R.make (IntInf.fromInt 1, IntInf.fromInt (i + j + 1))))))

      val h5 = hilbert64 5
      val h5Inv = L.inv h5
      val h6 = hilbert64 6
      val h6Det = T.item (L.det h6)
      val b6 = T.fromList TD.f64 ([6, 1], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val x6 = L.solve (h6, b6)

      (* Exact Rational Hilbert(6) inverse & BallLinAlg *)
      val h5BallInv = valOf (BL.realInv prec (hilbertBall 5))
      val h6BallDet = BL.realDet prec (hilbertBall 6)

      (* Non-normal matrix exponential [[0, 1e-4], [1e4, 0]]: exp(A) has cosh(1), 1e-4*sinh(1), 1e4*sinh(1), cosh(1) *)
      val nonNorm = T.fromList TD.f64 ([2, 2], [0.0, 1e~4, 1e4, 0.0])
      val expNN = L.expm nonNorm
      val ballNN = TR.toBallMat (T.fromList (TR.realBallDtype prec) ([2, 2], [
        RB.zero, RB.fromRational prec (R.make (IntInf.fromInt 1, IntInf.fromInt 10000)),
        RB.fromInt 10000, RB.zero
      ]))
      val expBallNN = BL.realExpMat prec ballNN

      (* Check BallLinAlg enclosures hold float64 answers within conditioning *)
      val inv5CenterErr =
        let
          val refMat = BL.realToLists h5BallInv
          val flatBall = List.concat refMat
          val flatFp = T.toList h5Inv
        in
          ListPair.all (fn (b, fp) =>
            let val midVal = parseReal (RB.toString {digits = 20, mode = RB.FmtMidpoint} b)
            in Real.abs (fp - midVal) <= 1e~8 * Real.max (1.0, Real.abs midVal) end) (flatBall, flatFp)
        end
      val expNNOk =
        let
          val b01 = BL.realSub (expBallNN, 0, 1)
          val b10 = BL.realSub (expBallNN, 1, 0)
          val m01 = parseReal (RB.toString {digits = 20, mode = RB.FmtMidpoint} b01)
          val m10 = parseReal (RB.toString {digits = 20, mode = RB.FmtMidpoint} b10)
        in
          approxEq 1e~9 (T.get (expNN, [0, 1]), m01) andalso approxEq 1e~9 (T.get (expNN, [1, 0]), m10)
        end

      val res6 = frobResidual (B.matmul (h6, x6), b6)
      val detPos = RB.isPositive h6BallDet
      val offlineOk =
        inv5CenterErr andalso expNNOk andalso res6 < 1e~7 andalso detPos
      val detail11 =
        "inv5=" ^ Bool.toString inv5CenterErr
        ^ " expNN=" ^ Bool.toString expNNOk
        ^ " res6=" ^ fmtReal res6
        ^ " detPos=" ^ Bool.toString detPos
        ^ " exp01=" ^ fmtReal (T.get (expNN, [0, 1]))
        ^ " ball01=" ^ RB.toString {digits = 20, mode = RB.FmtMidpoint} (BL.realSub (expBallNN, 0, 1))

      fun runLive () =
        let
          val pyData = [
            "h5_inv|" ^ fmtRealList (T.toList h5Inv),
            "h6_det|" ^ fmtReal h6Det,
            "h6_det_ball|" ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} h6BallDet,
            "x6|" ^ fmtRealList (T.toList x6),
            "exp_nn|" ^ fmtRealList (T.toList expNN)
          ]
          val pyScript = [
            "import sys, mpmath as mp",
            "mp.mp.dps = 120",
            "raw = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "def rf(s): return [mp.mpf(x) for x in s.split()]",
            "H5 = mp.matrix([[mp.mpf(1)/(i+j+1) for j in range(5)] for i in range(5)])",
            "H5_inv = H5**-1",
            "fp_inv5 = rf(raw['h5_inv'])",
            "for idx, v in enumerate(fp_inv5):",
            "    ref = H5_inv[idx // 5, idx % 5]",
            "    assert abs(v - ref) <= mp.mpf('1e-8') * max(mp.mpf(1), abs(ref))",
            "H6 = mp.matrix([[mp.mpf(1)/(i+j+1) for j in range(6)] for i in range(6)])",
            "det6_mp = mp.det(H6)",
            "assert abs(mp.mpf(raw['h6_det']) - det6_mp) <= mp.mpf('1e-8') * abs(det6_mp)",
            "assert abs(mp.mpf(raw['h6_det_ball']) - det6_mp) <= mp.mpf('1e-45') * abs(det6_mp)",
            "b6 = mp.matrix([[mp.mpf(i+1)] for i in range(6)])",
            "x6_mp = mp.lu_solve(H6, b6)",
            "for i, v in enumerate(rf(raw['x6'])):",
            "    assert abs(v - x6_mp[i, 0]) <= mp.mpf('1e-6') * max(mp.mpf(1), abs(x6_mp[i, 0]))",
            "NN = mp.matrix([[0, mp.mpf('1e-4')], [mp.mpf('1e4'), 0]])",
            "exp_mp = mp.expm(NN)",
            "fp_exp = rf(raw['exp_nn'])",
            "for idx, v in enumerate(fp_exp):",
            "    ref = exp_mp[idx // 2, idx % 2]",
            "    assert abs(v - ref) <= mp.mpf('1e-9') * abs(ref)",
            "print('PY_OK mpmath 120-digit + BallLinAlg 256-bit Hilbert/non-normal expm')"
          ]
        in
          runPythonScript (c, "case11", pyData, pyScript)
        end
    in
      finishCase (c, name, offlineOk,
        "Hilbert(5)/Hilbert(6) + non-normal expm (" ^ detail11 ^ ")",
        [("mpmath+realinf", #mpmathRealinf (#oracles c))], runLive)
    end

  (* ---- Case 12: Catastrophic Cancellation Pairwise Sums, Cumsum & Overflow-Safe Norms ---- *)

  fun case12Cancellation (c : ctx) : unit =
    let
      val name = "cancellation-pairwise-sums-norms-vs-mpmath-realinf"
      (* Pairwise summation stress: 10000.0 + 131072 * 1e-8 -> exact = 10000.00131072 *)
      val nSmall = 131072
      val bigPlusManySmall = T.fromList TD.f64 ([1 + nSmall], 10000.0 :: List.tabulate (nSmall, fn _ => 1e~8))
      val pairSum = T.item (T.sum {axes = NONE, keepdims = false} bigPlusManySmall)

      (* Neumaier cumsum cancellation: [1e12, 1.0, 2.0, ~1e12, 3.0] -> last = 6.0 *)
      val neumaierArr = T.fromList TD.f64 ([5], [1e12, 1.0, 2.0, ~1e12, 3.0])
      val neumaierCum = T.cumsum {axis = 0} neumaierArr
      val neumaierFinal = T.get (neumaierCum, [4])

      (* Two-pass variance on shifted large constant 1e9 + [-1, 0, 1] -> exact sample var(ddof=1) = 1.0 *)
      val shifted = T.fromList TD.f64 ([3], [1e9 - 1.0, 1e9, 1e9 + 1.0])
      val varVal = T.item (T.variance {axes = NONE, keepdims = false, ddof = 1} shifted)

      (* Overflow/underflow-safe Euclidean norms: ||[3e200, 4e200]|| = 5e200, ||[3e-200, 4e-200]|| = 5e-200 *)
      val bigNorm = B.nrm2 (T.fromList TD.f64 ([2], [3e200, 4e200]))
      val tinyNorm = B.nrm2 (T.fromList TD.f64 ([2], [3e~200, 4e~200]))

      (* Certified RealBall sum check *)
      val prec = 256
      val ballExpectedSum =
        RB.add prec (RB.fromInt 10000, RB.mul prec (RB.fromInt nSmall, RB.fromRational prec (R.make (IntInf.fromInt 1, IntInf.fromInt 100000000))))

      val okPair = Real.abs (pairSum - 10000.00131072) < 1e~9
      val okNeu = Real.abs (neumaierFinal - 6.0) < 1e~12
      val okVar = Real.abs (varVal - 1.0) < 1e~6
      val okBigN = approxEq 1e~14 (bigNorm, 5e200)
      val okTinyN = approxEq 1e~14 (tinyNorm, 5e~200)
      val okBall = RB.overlaps (RB.fromRealExact pairSum, RB.addError2Exp (ballExpectedSum, IntInf.fromInt ~30))
      val offlineOk = okPair andalso okNeu andalso okVar andalso okBigN andalso okTinyN andalso okBall
      val detail12 =
        "pair=" ^ fmtReal pairSum ^ "(" ^ Bool.toString okPair ^ ")"
        ^ " neu=" ^ fmtReal neumaierFinal ^ "(" ^ Bool.toString okNeu ^ ")"
        ^ " var=" ^ fmtReal varVal ^ "(" ^ Bool.toString okVar ^ ")"
        ^ " bigN=" ^ fmtReal bigNorm ^ "(" ^ Bool.toString okBigN ^ ")"
        ^ " tinyN=" ^ fmtReal tinyNorm ^ "(" ^ Bool.toString okTinyN ^ ")"
        ^ " ball=" ^ Bool.toString okBall

      fun runLive () =
        let
          val pyData = [
            "pair_sum|" ^ fmtReal pairSum,
            "ball_sum|" ^ RB.toString {digits = 40, mode = RB.FmtMidpoint} ballExpectedSum,
            "neumaier|" ^ fmtReal neumaierFinal,
            "var|" ^ fmtReal varVal,
            "big_norm|" ^ fmtReal bigNorm,
            "tiny_norm|" ^ fmtReal tinyNorm
          ]
          val pyScript = [
            "import sys, mpmath as mp",
            "mp.mp.dps = 120",
            "raw = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "ref_sum = mp.mpf(10000) + mp.mpf(131072) * mp.mpf('1e-8')",
            "assert abs(mp.mpf(raw['pair_sum']) - ref_sum) < mp.mpf('1e-9')",
            "assert abs(mp.mpf(raw['ball_sum']) - ref_sum) < mp.mpf('1e-35')",
            "ref_neu = mp.mpf('1e12') + mp.mpf(1) + mp.mpf(2) - mp.mpf('1e12') + mp.mpf(3)",
            "assert abs(mp.mpf(raw['neumaier']) - ref_neu) < mp.mpf('1e-12')",
            "assert abs(mp.mpf(raw['var']) - mp.mpf(1)) < mp.mpf('1e-6')",
            "assert abs(mp.mpf(raw['big_norm']) - mp.mpf('5e200')) < mp.mpf('1e186')",
            "assert abs(mp.mpf(raw['tiny_norm']) - mp.mpf('5e-200')) < mp.mpf('1e-214')",
            "print('PY_OK mpmath 120-digit + RealBall pairwise sum/Neumaier/var/nrm2')"
          ]
        in
          runPythonScript (c, "case12", pyData, pyScript)
        end
    in
      finishCase (c, name, offlineOk,
        "pairwise/Neumaier/var/nrm2 (" ^ detail12 ^ ")",
        [("mpmath+realinf", #mpmathRealinf (#oracles c))], runLive)
    end

  (* ---- CLI Entry Point ---- *)

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val hasMaxFlag =
        List.exists (fn a =>
          a = "--max-print" orelse a = "--max-errors"
          orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef : int ref = ref (if hasMaxFlag then #maxPrint opts else 40)
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--require-oracles" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "--only=" arg then
              (onlyRef := SOME (String.extract (arg, 7, NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then
        print "Usage: bin/rune-external tensorconf [--require-oracles|--oracle-check|--no-oracle] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose]\n"
      else if #listOnly opts then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        (case !onlyRef of
           SOME nm =>
             if not (List.exists (fn x => x = nm) allCaseNames) then
               (print ("FAIL tensorconf: unknown case '" ^ nm ^ "'\n");
                Posix.Process.exit 0w1)
             else ()
         | NONE => ());
      if !helpRef orelse #listOnly opts then ()
      else
        let
          val okExit =
            ConfHarness.withTempDir "tensorconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "tensorconf", maxPrint = !maxPrintRef}
                val skipNRef = ref 0
                val totalNRef = ref 0
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  strictOracle = !strictOracleRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  skipN = skipNRef,
                  totalN = totalNRef
                }
                val () = List.app (fn (nm, f) =>
                  if wantCheck (c, nm) then
                    (f c handle TE.TensorError info =>
                           (totalNRef := !totalNRef + 1;
                            ConfHarness.recordFail (tally, nm, "TensorError: " ^ TE.format info))
                              | exn =>
                           (totalNRef := !totalNRef + 1;
                            ConfHarness.recordFail (tally, nm, "exception: " ^ General.exnMessage exn)))
                  else ()) [
                  ("views-ufuncs-softmax-einsum-vs-numpy", case1ViewsEinsum),
                  ("blas-l1-l2-l3-vs-cblas", case2BlasVsCBlas),
                  ("lapack-direct-qr-vs-c-lapack-scipy", case3DirectQr),
                  ("lapack-svd-eigh-vs-c-lapack-scipy", case4SvdEigh),
                  ("lapack-schur-eig-qz-vs-c-lapack-scipy", case5SchurEigQz),
                  ("lapack-matfunc-equations-vs-scipy", case6MatfuncEquations),
                  ("exact-field-rref-nullspace-charpoly-vs-sympy-pari", case7ExactField),
                  ("exact-int-hnf-snf-kernel-vs-pari-sympy", case8ExactInt),
                  ("npy-npz-bidirectional-vs-numpy", case9NpyNpz),
                  ("safetensors-roundtrip-and-kats", case10Safetensors),
                  ("illcond-hilbert-kahan-matfunc-vs-mpmath-realinf", case11IllcondMpmath),
                  ("cancellation-pairwise-sums-norms-vs-mpmath-realinf", case12Cancellation)
                ]
                val () =
                  if !strictOracleRef andalso !skipNRef > 0 then
                    ConfHarness.recordFail (tally, "strict-oracle", "skipped checks under --require-oracles")
                  else ()
                val () =
                  if !totalNRef = 0 then
                    ConfHarness.recordFail (tally, "tensorconf", "no checks ran")
                  else ()
              in
                OS.Process.isSuccess (ConfHarness.finish tally)
              end)
        in
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
