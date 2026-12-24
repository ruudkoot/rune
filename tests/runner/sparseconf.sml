(* Pure-SML 3-Oracle External Differential Conformance Runner for `lib/sparse`,
   `lib/sparse/io`, and `lib/sparse/plot` (`bin/rune-external sparseconf`,
   docs/plans/lib/sparse.md M19).

   Offline KATs & Mathematical Residual Certificates (`--no-oracle`, always run):
     1. offline/formats-spgemm-spmm-kron-onenormest
          CSR/CSC/COO/BSR/BSC/DIA round-trips, explicit zero preservation vs
          `eliminateZeros`/`prune`, `CooBuilder`/`Dok`/`Lil`, `DynSparse` NEP-50,
          Gustavson `SpGEMM`, blocked `SpMM`, `kron`/`kronsum`, `LinearOp.onenormest`
     2. offline/direct-solvers-backward-error
          `SparseChol` (simplicial + supernodal + `cholUpdate`/`cholDowndate`),
          `SparseLdlt` (1x1 + 2x2 Bunch-Kaufman + inertia vs `Lapack.eigvalsh`),
          `SparseLu` (Gilbert-Peierls & KLU BTF-LU, `solveT`, `solveH`),
          `SparseQr` (least-squares & min-norm, orthogonality), `SparseDirect`,
          across `F64` and `C128`
     3. offline/krylov-amg-mesh-independence
          `CG + AMG` (`AmgClassical` & `AmgSmoothedAggregation`, `VCycle`/`WCycle`/`FCycle`)
          mesh-independence across 2D Poisson grids (16^2, 32^2, 64^2), plus all
          14 `SparseKrylov` solvers (`cg`, `minres`, `symmlq`, `gmres`, `fgmres`,
          `lgmres`, `bicgstab`, `bicgstabL`, `tfqmr`, `qmr`, `idrS`, `cgs`, `lsqr`,
          `lsmr`) residual certificates
     4. offline/eigen-svds-expmv
          `SparseEigen` (`eigsh` TRLan regular/shift-invert/generalized, `lobpcg`,
          `eigs` Krylov-Schur, `svds` largest & smallest), `SparseFunc.expmv`
          norm conservation & `Lapack.expm` parity & `action`
     5. offline/exact-algebra
          `SparseExact` Markowitz LU, `solve`, `solveAll`, `rank`, `nullspace`,
          `det`, scalar & block Wiedemann (`GF(p)` & `GF(2)`), Dixon p-adic lifting
          exact `Ax = b` & `Aw = 0` certificates
     6. offline/tensor-csf-io-roundtrip
          N-D `SparseTensor` (`COO`/`CSF`, `ttv`, `ttm`, `mttkrp`, `contract`,
          `unfold`/`fold`), `.mtx`/`.hb`/`.tns`/`.npz`/`.gz`/`.zst` round-trips,
          `GraphSparse`, `SparsePretty`, and `SparsePlot`

   Live 3-Oracle Cross-Checking (`--require-oracles` / `--oracle-check`):
     7. oracle1/scipy-ops-order-solvers
          Python SciPy 1.11.4 + NumPy 1.26.4: `SpGEMM`, `SpADD`, `SpMV`, `SpMM`,
          `kron`, `onenormest`, `reverse_cuthill_mckee`, `dmperm` vs
          `structural_rank` / `maximum_bipartite_matching`, `splu`, `lsqr`/`lsmr`,
          `cg`/`gmres`/`bicgstab`/`minres`
     8. oracle1/scipy-eigen-expmv-io
          Python SciPy 1.11.4 + NumPy 1.26.4: `eigsh` (standard & shift-invert),
          `eigs`, `svds`, `expm_multiply`, plus bidirectional `.mtx`, `.hb`, and
          `.npz` (`scipy.sparse.save_npz`/`load_npz`) parity across formats
     9. oracle2/r-matrix-suitesparse
          R `Matrix 1.6.5` (SuiteSparse CHOLMOD/CXSparse/AMD/COLAMD/SPQR):
          AMD/COLAMD ordering fill-in parity, `Cholesky` + `updown` rank-1
          update/downdate, sparse `qr` residual parity, `readMM`/`writeMM`
    10. oracle3/sympy-pari-exact
          SymPy 1.12 + PARI/GP (`gp -q`): exact rational sparse `rref`,
          `nullspace`, `det`, `dixonSolve`, plus `GF(p)` and `GF(2)` rank and
          kernel dimension parity

   Options:
     --no-oracle        Run offline KATs & mathematical certificates only
     --require-oracles  Fail if any external oracle check is skipped
     --oracle-check     Alias for --require-oracles
     --only NAME        Run only the named check group (or prefix)
     --filter SUBSTR    Run only check groups matching SUBSTR
     --keep             Preserve temporary working directories for inspection
     --list             List available check groups
     --max-print N      Cap failure details printed (default 30)
     -v, --verbose      Print verbose diagnostics
     -h, --help         Show usage *)

structure SparseConf : sig val run : string list -> unit end =
struct
  structure SE = SparseError
  structure TD = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure E = Einsum
  structure R = Rational
  structure SM = SparseMat
  structure SB = SparseBuild
  structure DS = DynSparse
  structure LO = LinearOp
  structure ST = SparseTensor
  structure SO = SparseOrder
  structure SC = SparseChol
  structure SL = SparseLdlt
  structure SU = SparseLu
  structure SQ = SparseQr
  structure SD = SparseDirect
  structure SP = SparsePrecond
  structure SK = SparseKrylov
  structure SG = SparseEigen
  structure SF = SparseFunc
  structure SX = SparseExact
  structure MTX = SparseMtx
  structure HB = SparseHb
  structure TNS = SparseTns
  structure NPZ = SparseNpz
  structure CIO = SparseCompressIo
  structure GS = GraphSparse

  val allCaseNames : string list = [
    "offline/formats-spgemm-spmm-kron-onenormest",
    "offline/direct-solvers-backward-error",
    "offline/krylov-amg-mesh-independence",
    "offline/eigen-svds-expmv",
    "offline/exact-algebra",
    "offline/tensor-csf-io-roundtrip",
    "oracle1/scipy-ops-order-solvers",
    "oracle1/scipy-eigen-expmv-io",
    "oracle2/r-matrix-suitesparse",
    "oracle3/sympy-pari-exact"
  ]

  (* ---- Shell, Formatting & Numerical Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun lastLine (s : string) : string =
    let
      val nonEmpty = List.filter (fn ln => trim ln <> "") (String.fields (fn c => c = #"\n") s)
    in
      case List.rev nonEmpty of
        [] => ""
      | h :: _ => trim h
    end

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun fmtReal (x : real) : string =
    if Real.isFinite x then tildeToMinus (Real.fmt (StringCvt.SCI (SOME 16)) x)
    else if Real.isNan x then "nan"
    else if x > 0.0 then "inf"
    else "-inf"

  fun fmtRealList (xs : real list) : string =
    String.concatWith " " (List.map fmtReal xs)

  fun fmtInt (n : int) : string = tildeToMinus (Int.toString n)

  fun fmtIntList (xs : int list) : string =
    String.concatWith " " (List.map fmtInt xs)

  fun fmtC128List (xs : TD.complex128 list) : string =
    String.concatWith " " (List.map (fn {re, im} => fmtReal re ^ " " ^ fmtReal im) xs)

  fun parseReal (s : string) : real =
    case Real.fromString (minusToTilde (trim s)) of
      SOME x => x
    | NONE => raise Fail ("bad real token: " ^ s)

  fun parseInt (s : string) : int =
    case Int.fromString (minusToTilde (trim s)) of
      SOME n => n
    | NONE => raise Fail ("bad int token: " ^ s)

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

  fun parseRationalStr (s : string) : R.t =
    let
      val t = trim s
    in
      case String.fields (fn c => c = #"/") t of
        [a] =>
          (case IntInf.fromString (minusToTilde a) of
             SOME n => R.fromIntInf n
           | NONE => raise Fail ("bad integer rational: " ^ t))
      | [a, b] =>
          (case (IntInf.fromString (minusToTilde a), IntInf.fromString (minusToTilde b)) of
             (SOME n, SOME d) => R.make (n, d)
           | _ => raise Fail ("bad rational: " ^ t))
      | _ => raise Fail ("bad rational syntax: " ^ t)
    end

  fun approxEq (tol : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.max (Real.abs a, Real.abs b))

  fun allApproxEq (tol : real) (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys andalso ListPair.all (approxEq tol) (xs, ys)

  fun c128CloseVal (tol : real) ({re = r1, im = i1} : TD.complex128, {re = r2, im = i2} : TD.complex128) : bool =
    Real.isFinite r1 andalso Real.isFinite i1 andalso Real.isFinite r2 andalso Real.isFinite i2
    andalso Real.abs (r1 - r2) <= tol * (1.0 + Real.max (Real.abs r1, Real.abs r2))
    andalso Real.abs (i1 - i2) <= tol * (1.0 + Real.max (Real.abs i1, Real.abs i2))

  fun allC128ApproxEq (tol : real) (xs : TD.complex128 list, ys : TD.complex128 list) : bool =
    List.length xs = List.length ys andalso ListPair.all (c128CloseVal tol) (xs, ys)

  fun f64Close (tol : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso allApproxEq tol (T.toList a, T.toList b)

  fun c128Close (tol : real) (a : T.c128, b : T.c128) : bool =
    T.shape a = T.shape b andalso allC128ApproxEq tol (T.toList a, T.toList b)

  fun f64Norm2 (v : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} v)

  fun c128Norm2 (v : T.c128) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} v)

  fun frobResidual (a : T.f64, b : T.f64) : real =
    let
      val diff = T.sub (a, b)
      val denom = Real.max (1.0, f64Norm2 a)
    in
      f64Norm2 diff / denom
    end

  fun frobResidualC128 (a : T.c128, b : T.c128) : real =
    let
      val diff = T.sub (a, b)
      val denom = Real.max (1.0, c128Norm2 a)
    in
      c128Norm2 diff / denom
    end

  fun vecResidualF64 (a : SM.f64, x : T.f64, b : T.f64) : real =
    let
      val r = T.sub (SM.matVec (a, x), b)
      val denom = Real.max (1.0, SM.normFro a * f64Norm2 x + f64Norm2 b)
    in
      f64Norm2 r / denom
    end

  fun vecResidualC128 (a : SM.c128, x : T.c128, b : T.c128) : real =
    let
      val r = T.sub (SM.matVec (a, x), b)
      val denom = Real.max (1.0, SM.normFro a * c128Norm2 x + c128Norm2 b)
    in
      c128Norm2 r / denom
    end

  fun sortReals (xs : real list) : real list =
    let
      fun ins x [] = [x]
        | ins x (y :: ys) = if x <= y then x :: y :: ys else y :: ins x ys
    in
      List.foldl (fn (x, acc) => ins x acc) [] xs
    end

  fun sortC128 (xs : TD.complex128 list) : TD.complex128 list =
    let
      fun le ({re = r1, im = i1} : TD.complex128, {re = r2, im = i2} : TD.complex128) =
        if Real.abs (r1 - r2) > 1.0e~7 then r1 <= r2 else i1 <= i2
      fun ins x [] = [x]
        | ins x (y :: ys) = if le (x, y) then x :: y :: ys else y :: ins x ys
    in
      List.foldl (fn (x, acc) => ins x acc) [] xs
    end

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "sparseconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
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

  fun parseKvLines (s : string) : (string * string) list =
    let
      val lines = String.fields (fn c => c = #"\n") s
    in
      List.mapPartial (fn ln =>
        let val t = trim ln
        in
          if t = "" then NONE
          else
            case String.fields (fn c => c = #"|") t of
              k :: rest => SOME (trim k, trim (String.concatWith "|" rest))
            | [] => NONE
        end) lines
    end

  fun lookupKv (kvs : (string * string) list, key : string) : string =
    case List.find (fn (k, _) => k = key) kvs of
      SOME (_, v) => v
    | NONE => raise Fail ("missing oracle output key: " ^ key)

  (* ---- Oracle Probing & Invocation ---- *)

  type oracle_probe = {
    available : bool,
    version : string,
    note : string
  }

  type oracles = {
    numpyScipy : oracle_probe,
    rMatrix : oracle_probe,
    sympyPari : oracle_probe
  }

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    keep : bool,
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
        runShellCapture (workDir, "probe_scipy",
          "python3 -c \"import numpy, scipy, scipy.sparse, scipy.sparse.linalg, scipy.sparse.csgraph, scipy.io; print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)\"")
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out, note = "numpy+scipy"}
      else
        {available = false, version = "missing", note = firstLine (err ^ " " ^ out)}
    end

  fun probeRMatrix (workDir : string) : oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, "probe_rmatrix",
          "Rscript --vanilla -e \"if (!requireNamespace('Matrix', quietly=TRUE)) quit(status=1); cat(R.version.string, 'Matrix=' , as.character(packageVersion('Matrix')), '\\n', sep='')\"")
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out, note = "suitesparse-Matrix"}
      else
        {available = false, version = "missing", note = firstLine (err ^ " " ^ out)}
    end

  fun probeSympyPari (workDir : string) : oracle_probe =
    let
      val (rcSp, outSp, errSp) =
        runShellCapture (workDir, "probe_sympy",
          "python3 -c \"import sympy; print('sympy=' + sympy.__version__)\"")
      val (rcGp, outGp, errGp) =
        runShellCapture (workDir, "probe_gp", "gp --version")
      val gpVer = firstLine (if trim outGp <> "" then outGp else errGp)
    in
      if rcSp = 0 andalso rcGp = 0 then
        {available = true, version = firstLine outSp ^ "; " ^ gpVer, note = "sympy+pari"}
      else
        {available = false, version = "missing", note = firstLine (errSp ^ " " ^ errGp)}
    end

  fun probeAllOracles (workDir : string) : oracles = {
    numpyScipy = probeNumpyScipy workDir,
    rMatrix = probeRMatrix workDir,
    sympyPari = probeSympyPari workDir
  }

  fun offlineOracles () : oracles =
    let
      val off = {available = false, version = "disabled (--no-oracle)", note = "offline"}
    in
      {numpyScipy = off, rMatrix = off, sympyPari = off}
    end

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (3 external sparse engines):\n";
      show ("1. NumPy+SciPy", #numpyScipy orcs);
      show ("2. R Matrix", #rMatrix orcs);
      show ("3. SymPy+PARI/GP", #sympyPari orcs)
    end

  fun runPythonScript (c : ctx, tag : string, dataLines : string list, pyLines : string list) : bool * string =
    let
      val dataPath = joinPath (#workDir c, tag ^ ".dat")
      val pyPath = joinPath (#workDir c, tag ^ ".py")
      val () = FileIo.writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = FileIo.writeText (pyPath, String.concatWith "\n" pyLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py", "python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "python3 failed (rc=" ^ Int.toString rc ^ "): " ^ lastLine (err ^ "\n" ^ out) ^ " | " ^ trim err)
    end

  fun runRScript (c : ctx, tag : string, dataLines : string list, rLines : string list) : bool * string =
    let
      val dataPath = joinPath (#workDir c, tag ^ ".dat")
      val rPath = joinPath (#workDir c, tag ^ ".R")
      val () = FileIo.writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = FileIo.writeText (rPath, String.concatWith "\n" rLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_r", "Rscript --vanilla " ^ shQuote rPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "Rscript failed (rc=" ^ Int.toString rc ^ "): " ^ lastLine (err ^ "\n" ^ out) ^ " | " ^ trim err)
    end

  fun runGpScript (c : ctx, tag : string, gpLines : string list) : bool * string =
    let
      val gpPath = joinPath (#workDir c, tag ^ ".gp")
      val () = FileIo.writeText (gpPath, String.concatWith "\n" gpLines ^ "\nquit\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_gp", "gp -q -f < " ^ shQuote gpPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "gp failed (rc=" ^ Int.toString rc ^ "): " ^ lastLine (err ^ "\n" ^ out) ^ " | " ^ trim err)
    end

  fun wantCheck (c : ctx, name : string) : bool =
    case #onlyName c of
      SOME nm => nm = name orelse String.isPrefix (nm ^ "/") name
    | NONE => ConfHarness.matchesFilter (#opts c, name)

  fun runOfflineCase (c : ctx, name : string, f : unit -> bool * string) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
      val (ok, detail) = f () handle SE.SparseError info => (false, "SparseError: " ^ SE.format info)
                                   | TensorError.TensorError info => (false, "TensorError: " ^ TensorError.format info)
                                   | exn => (false, "exception: " ^ General.exnMessage exn)
    in
      if ok then
        (print ("PASS sparseconf [" ^ name ^ "]: " ^ detail ^ "\n");
         ConfHarness.recordPass (#tally c, name))
      else
        (print ("FAIL sparseconf [" ^ name ^ "]: " ^ detail ^ "\n");
         ConfHarness.recordFail (#tally c, name, detail))
    end

  fun runOracleCase (
    c : ctx,
    name : string,
    neededOracles : (string * oracle_probe) list,
    liveFn : unit -> bool * string
  ) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
    in
      if not (#oracleEnabled c) then
        (ConfHarness.recordSkip (#tally c, name, "skipped (--no-oracle)");
         if #verbose c then print ("SKIP sparseconf [" ^ name ^ "]: skipped (--no-oracle)\n") else ())
      else
        let
          val missing = List.filter (fn (_, p) => not (#available p)) neededOracles
        in
          if not (List.null missing) then
            let
              val missStr = String.concatWith "," (List.map (fn (nm, p) => nm ^ ":" ^ #note p) missing)
            in
              if #strictOracle c then
                (print ("FAIL sparseconf [" ^ name ^ "]: required oracle unavailable (" ^ missStr ^ ")\n");
                 ConfHarness.recordFail (#tally c, name, "required oracle unavailable (" ^ missStr ^ ")"))
              else
                (#skipN c := !(#skipN c) + 1;
                 ConfHarness.recordSkip (#tally c, name, "oracle unavailable (" ^ missStr ^ ")");
                 print ("SKIP sparseconf [" ^ name ^ "]: oracle unavailable (" ^ missStr ^ ")\n"))
            end
          else
            let
              val (ok, msg) = liveFn () handle SE.SparseError info => (false, "SparseError: " ^ SE.format info)
                                             | TensorError.TensorError info => (false, "TensorError: " ^ TensorError.format info)
                                             | exn => (false, "exception: " ^ General.exnMessage exn)
            in
              if ok then
                (print ("PASS sparseconf [" ^ name ^ "]: " ^ msg ^ "\n");
                 ConfHarness.recordPass (#tally c, name))
              else
                (print ("FAIL sparseconf [" ^ name ^ "]: " ^ msg ^ "\n");
                 ConfHarness.recordFail (#tally c, name, msg))
            end
        end
    end

  (* ---- Deterministic Matrix Generators ---- *)

  (* 2D 5-point Dirichlet Poisson Laplacian on nx x ny grid (SPD) *)
  fun makePoisson2d (nx : int, ny : int) : SM.f64 =
    let
      val n = nx * ny
      val cb = SB.CooBuilder.create TD.f64 (n, n)
      val () = SB.CooBuilder.reserve (cb, 5 * n)
      fun loop y =
        if y >= ny then ()
        else
          let
            fun lx x =
              if x >= nx then ()
              else
                let val u = y * nx + x
                in
                  SB.CooBuilder.push (cb, u, u, 4.0);
                  if x + 1 < nx then
                    (SB.CooBuilder.push (cb, u, u + 1, ~1.0);
                     SB.CooBuilder.push (cb, u + 1, u, ~1.0))
                  else ();
                  if y + 1 < ny then
                    (SB.CooBuilder.push (cb, u, u + nx, ~1.0);
                     SB.CooBuilder.push (cb, u + nx, u, ~1.0))
                  else ();
                  lx (x + 1)
                end
          in lx 0; loop (y + 1) end
      val () = loop 0
    in
      SB.CooBuilder.toCsr SB.Sum cb
    end

  fun makeRhsVec (n : int) : T.f64 =
    T.fromVector TD.f64 ([n], Vector.tabulate (n, fn i =>
      Math.sin (Real.fromInt (i + 1) * 0.37) + 0.5))

  fun makeRhsC128 (n : int) : T.c128 =
    T.fromVector TD.c128 ([n], Vector.tabulate (n, fn i =>
      {re = Math.cos (Real.fromInt (i + 1) * 0.31),
       im = Math.sin (Real.fromInt (i + 1) * 0.53)}))

  (* Symmetric positive-definite sparse matrix of size n with bandwidth 2 *)
  fun makeSpdBand (n : int) : SM.f64 =
    let
      val cb = SB.CooBuilder.create TD.f64 (n, n)
      fun go i =
        if i >= n then ()
        else
          (SB.CooBuilder.push (cb, i, i, 5.0 + 0.1 * Real.fromInt (i mod 5));
           if i + 1 < n then
             (SB.CooBuilder.push (cb, i, i + 1, ~1.1);
              SB.CooBuilder.push (cb, i + 1, i, ~1.1))
           else ();
           if i + 2 < n then
             (SB.CooBuilder.push (cb, i, i + 2, 0.35);
              SB.CooBuilder.push (cb, i + 2, i, 0.35))
           else ();
           go (i + 1))
      val () = go 0
    in
      SB.CooBuilder.toCsr SB.Sum cb
    end

  (* Hermitian positive-definite C128 matrix *)
  fun makeHpdC128 (n : int) : SM.c128 =
    let
      val cb = SB.CooBuilder.create TD.c128 (n, n)
      fun go i =
        if i >= n then ()
        else
          (SB.CooBuilder.push (cb, i, i, {re = 6.0 + 0.2 * Real.fromInt (i mod 4), im = 0.0});
           if i + 1 < n then
             (SB.CooBuilder.push (cb, i, i + 1, {re = ~1.0, im = 0.6});
              SB.CooBuilder.push (cb, i + 1, i, {re = ~1.0, im = ~0.6}))
           else ();
           if i + 3 < n then
             (SB.CooBuilder.push (cb, i, i + 3, {re = 0.3, im = ~0.2});
              SB.CooBuilder.push (cb, i + 3, i, {re = 0.3, im = 0.2}))
           else ();
           go (i + 1))
      val () = go 0
    in
      SB.CooBuilder.toCsr SB.Sum cb
    end

  (* Non-symmetric diagonally-dominant convection-diffusion-like sparse matrix *)
  fun makeNonSym (n : int) : SM.f64 =
    let
      val cb = SB.CooBuilder.create TD.f64 (n, n)
      fun go i =
        if i >= n then ()
        else
          (SB.CooBuilder.push (cb, i, i, 4.5 + 0.1 * Real.fromInt (i mod 7));
           if i + 1 < n then
             (SB.CooBuilder.push (cb, i, i + 1, ~1.4);
              SB.CooBuilder.push (cb, i + 1, i, ~0.7))
           else ();
           if i + 3 < n then
             SB.CooBuilder.push (cb, i, i + 3, 0.3)
           else ();
           if i + 4 < n then
             SB.CooBuilder.push (cb, i + 4, i, ~0.25)
           else ();
           go (i + 1))
      val () = go 0
    in
      SB.CooBuilder.toCsr SB.Sum cb
    end

  fun makeNonSymC128 (n : int) : SM.c128 =
    let
      val cb = SB.CooBuilder.create TD.c128 (n, n)
      fun go i =
        if i >= n then ()
        else
          (SB.CooBuilder.push (cb, i, i, {re = 5.0, im = ~0.8});
           if i + 1 < n then
             (SB.CooBuilder.push (cb, i, i + 1, {re = ~1.2, im = 0.4});
              SB.CooBuilder.push (cb, i + 1, i, {re = ~0.6, im = ~0.3}))
           else ();
           if i + 2 < n then
             SB.CooBuilder.push (cb, i, i + 2, {re = 0.25, im = 0.15})
           else ();
           go (i + 1))
      val () = go 0
    in
      SB.CooBuilder.toCsr SB.Sum cb
    end

  (* ---- Case 1: Offline Formats, SpGEMM, SpMM, Kron, Onenormest ---- *)

  fun case1OfflineFormats () : bool * string =
    let
      (* 6x6 block-friendly matrix with an explicit structural zero at (1, 1) *)
      val entries = [
        (0, 0, 2.0), (0, 1, ~1.0), (0, 3, 0.5),
        (1, 0, 1.5), (1, 1, 0.0), (1, 2, 3.0),
        (2, 2, 4.0), (2, 5, ~0.75),
        (3, 1, 0.25), (3, 3, 5.0), (3, 4, ~1.25),
        (4, 3, 0.8), (4, 4, 2.5),
        (5, 0, ~0.4), (5, 4, 1.0), (5, 5, 3.5)
      ]
      val csr = SM.fromTriplets TD.f64 {rows = 6, cols = 6, entries = entries}
      val csc = SM.toCsc csr
      val coo = SM.toCoo csr
      val bsr = SM.toBsr (2, 2) csr
      val bsc = SM.toBsc (2, 2) csr
      val dia = SM.toDia csr

      (* Explicit structural zero preserved by default; stripped by eliminateZeros/prune *)
      val zeroPreserved = SM.nnz csr = 16 andalso Real.== (SM.sub (csr, 1, 1), 0.0)
      val elim = SM.eliminateZeros csr
      val pruned = SM.prune {tol = 0.3} csr
      val elimOk = SM.nnz elim = 15 andalso SM.nnz pruned = 14

      val dCsr = SM.toTensor csr
      val fmtOk =
        f64Close 1.0e~13 (dCsr, SM.toTensor csc)
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor coo)
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor bsr)
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor bsc)
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor dia)
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor (SM.toCsr dia))

      (* CooBuilder, Dok, Lil *)
      val dok = SB.Dok.create TD.f64 (6, 6)
      val lil = SB.Lil.create TD.f64 (6, 6)
      val () = List.app (fn (r, c, v) => (SB.Dok.set (dok, r, c, v); SB.Lil.set (lil, r, c, v))) entries
      val buildersOk =
        f64Close 1.0e~13 (dCsr, SM.toTensor (SB.Dok.toCsr dok))
        andalso f64Close 1.0e~13 (dCsr, SM.toTensor (SB.Lil.toCsr lil))

      (* DynSparse NEP-50 promotion *)
      val d32 = DS.pack (SM.cast TD.f32 csr)
      val d64 = DS.pack csr
      val dSum = DS.add (d32, d64)
      val dynOk = DS.dtypeId dSum = TD.id TD.f64
        andalso f64Close 1.0e~6 (SM.toTensor (DS.unpackExn TD.f64 dSum), B.scal (2.0, dCsr))

      (* Gustavson SpGEMM, SpADD, blocked SpMM, kron, kronsum *)
      val bMat = SM.fromTriplets TD.f64 {rows = 6, cols = 6, entries = [
        (0, 0, 1.0), (0, 2, ~0.5), (1, 1, 2.0), (2, 0, 0.75), (2, 3, 1.25),
        (3, 2, ~1.0), (3, 4, 0.5), (4, 5, 1.5), (5, 1, 0.3), (5, 5, 2.0)
      ]}
      val ab = SM.matMul (csr, bMat)
      val abDense = B.matmul (dCsr, SM.toTensor bMat)
      val xDense = T.fromList TD.f64 ([6, 3], List.tabulate (18, fn i => Real.fromInt (i - 5) * 0.25))
      val axDense = SM.matMulDense (csr, xDense)
      val axRef = B.matmul (dCsr, xDense)
      val kA = SM.fromTriplets TD.f64 {rows = 2, cols = 2, entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 1, 3.0)]}
      val kB = SM.fromTriplets TD.f64 {rows = 2, cols = 2, entries = [(0, 0, 4.0), (1, 0, ~1.0), (1, 1, 2.0)]}
      val kr = SM.kron (kA, kB)
      val ks = SM.kronsum (kA, kB)
      val algOk =
        frobResidual (SM.toTensor ab, abDense) < 1.0e~12
        andalso frobResidual (axDense, axRef) < 1.0e~12
        andalso frobResidual (SM.toTensor kr, E.kron (SM.toTensor kA, SM.toTensor kB)) < 1.0e~12
        andalso SM.nnz ks > 0

      (* LinearOp.onenormest vs exact norm1 *)
      val exactN1 = SM.norm1 csr
      val estN1 = LO.onenormest {t = 2, maxIter = 8, seed = 0w42} (LO.fromSparse csr)
      val normOk = estN1 <= exactN1 * (1.0 + 1.0e~12) andalso estN1 >= 0.8 * exactN1

      val ok = zeroPreserved andalso elimOk andalso fmtOk andalso buildersOk andalso dynOk andalso algOk andalso normOk
    in
      (ok, "6 formats + explicit-zero + Dok/Lil + DynSparse + SpGEMM/SpMM/kron + onenormest=" ^ fmtReal estN1 ^ " vs norm1=" ^ fmtReal exactN1)
    end

  (* ---- Case 2: Direct Solvers Backward-Error Certificates (F64 & C128) ---- *)

  fun case2OfflineDirect () : bool * string =
    let
      (* 1. SparseChol simplicial & supernodal (9x9 grid = 81 > 64) + cholUpdate/cholDowndate *)
      val aGrid = makePoisson2d (9, 9)
      val bGrid = makeRhsVec 81
      val optsSimp : SC.options = {
        ordering = SO.Amd, supernodal = false, relaxMerge = 4, refineSteps = 1, limits = SE.defaultLimits
      }
      val optsSup : SC.options = {
        ordering = SO.Amd, supernodal = true, relaxMerge = 4, refineSteps = 1, limits = SE.defaultLimits
      }
      val xSimp = SC.solve optsSimp (aGrid, bGrid)
      val symSup = SC.analyze optsSup aGrid
      val facSup = SC.factorize (symSup, aGrid)
      val xSup = SC.solveVec (facSup, bGrid)
      val resSimp = vecResidualF64 (aGrid, xSimp, bGrid)
      val resSup = vecResidualF64 (aGrid, xSup, bGrid)

      (* Rank-1 cholUpdate & cholDowndate on 16x16 SPD *)
      val a16 = makeSpdBand 16
      val w16 = T.fromVector TD.f64 ([16], Vector.tabulate (16, fn i => 0.2 * Math.cos (Real.fromInt i * 0.7)))
      val b16 = makeRhsVec 16
      val fac16 = SC.factorize (SC.analyze optsSimp a16, a16)
      val facUp = SC.cholUpdate (fac16, w16)
      val xUp = SC.solveVec (facUp, b16)
      (* Compare against explicit (A + w w^T) solve *)
      val wCol = T.reshape (w16, [16, 1])
      val aUpDense = T.add (SM.toTensor a16, B.matmul (wCol, T.transpose2d wCol))
      val xUpRef = L.solve (aUpDense, T.reshape (b16, [16, 1]))
      val upErr = frobResidual (T.reshape (xUp, [16, 1]), xUpRef)
      val facDn = SC.cholDowndate (facUp, w16)
      val xDn = SC.solveVec (facDn, b16)
      val resDn = vecResidualF64 (a16, xDn, b16)

      (* C128 HPD Cholesky *)
      val aHpd = makeHpdC128 18
      val bHpd = makeRhsC128 18
      val xHpd = SC.solve SC.defaultOptions (aHpd, bHpd)
      val resHpd = vecResidualC128 (aHpd, xHpd, bHpd)

      (* 2. SparseLdlt 2x2 Bunch-Kaufman + inertia vs Lapack.eigvalsh *)
      (* Saddle-point symmetric indefinite matrix with zero diagonal block *)
      val cbInd = SB.CooBuilder.create TD.f64 (10, 10)
      val () = (
        (* Top-left 6x6 SPD tridiagonal *)
        List.tabulate (6, fn i => (
          SB.CooBuilder.push (cbInd, i, i, 4.0);
          if i + 1 < 6 then (SB.CooBuilder.push (cbInd, i, i + 1, ~1.0); SB.CooBuilder.push (cbInd, i + 1, i, ~1.0)) else ()
        ));
        (* Coupling B between [0..5] and [6..9] *)
        List.tabulate (4, fn j => (
          SB.CooBuilder.push (cbInd, j, 6 + j, 1.5);
          SB.CooBuilder.push (cbInd, 6 + j, j, 1.5);
          SB.CooBuilder.push (cbInd, j + 1, 6 + j, ~0.8);
          SB.CooBuilder.push (cbInd, 6 + j, j + 1, ~0.8)
        ));
        ()
      )
      val aIndef = SB.CooBuilder.toCsr SB.Sum cbInd
      val bIndef = makeRhsVec 10
      val facLdlt = SL.factorize (SL.analyze SL.defaultOptions aIndef, aIndef)
      val xLdlt = SL.solveVec (facLdlt, bIndef)
      val resLdlt = vecResidualF64 (aIndef, xLdlt, bIndef)
      val inert = SL.inertia facLdlt
      val evalsDense = T.toList (L.eigvalsh {uplo = L.Lower} (SM.toTensor aIndef))
      val densePos = List.length (List.filter (fn v => v > 1.0e~10) evalsDense)
      val denseNeg = List.length (List.filter (fn v => v < ~1.0e~10) evalsDense)
      val inertOk = #pos inert = densePos andalso #neg inert = denseNeg andalso #zero inert = 0

      (* 3. SparseLu: Gilbert-Peierls (btf=false) vs KLU BTF-LU (btf=true), solveT/solveH, C128 *)
      (* Block-triangular 2-block matrix for BTF *)
      val cbBtf = SB.CooBuilder.create TD.f64 (12, 12)
      val () = (
        List.tabulate (6, fn i => (
          SB.CooBuilder.push (cbBtf, i, i, 3.5);
          if i + 1 < 6 then (SB.CooBuilder.push (cbBtf, i, i + 1, ~1.2); SB.CooBuilder.push (cbBtf, i + 1, i, 0.4)) else ()
        ));
        List.tabulate (6, fn i => (
          SB.CooBuilder.push (cbBtf, 6 + i, 6 + i, 4.0);
          if i + 1 < 6 then (SB.CooBuilder.push (cbBtf, 6 + i, 6 + i + 1, 0.8); SB.CooBuilder.push (cbBtf, 6 + i + 1, 6 + i, ~1.1)) else ()
        ));
        (* Coupling only from block 2 to block 1 (upper block-triangular) *)
        SB.CooBuilder.push (cbBtf, 2, 7, 0.9);
        SB.CooBuilder.push (cbBtf, 4, 10, ~0.6)
      )
      val aBtf = SB.CooBuilder.toCsr SB.Sum cbBtf
      val bBtf = makeRhsVec 12
      val luNoBtf : SU.options = {
        ordering = SO.Colamd, btf = false, equilibrate = true, pivTol = 0.1, refineSteps = 1, limits = SE.defaultLimits
      }
      val facLuBtf = SU.factorize (SU.analyze SU.defaultOptions aBtf, aBtf)
      val facLuNoBtf = SU.factorize (SU.analyze luNoBtf aBtf, aBtf)
      val xLu1 = SU.solveVec (facLuBtf, bBtf)
      val xLu2 = SU.solveVec (facLuNoBtf, bBtf)
      val xLuT = SU.solveT (facLuBtf, bBtf)
      val resLu1 = vecResidualF64 (aBtf, xLu1, bBtf)
      val resLu2 = vecResidualF64 (aBtf, xLu2, bBtf)
      val resLuT = vecResidualF64 (SM.transpose aBtf, xLuT, bBtf)
      val aLuC = makeNonSymC128 14
      val bLuC = makeRhsC128 14
      val facLuC = SU.factorize (SU.analyze SU.defaultOptions aLuC, aLuC)
      val xLuC = SU.solveVec (facLuC, bLuC)
      val xLuCH = SU.solveH (facLuC, bLuC)
      val resLuC = vecResidualC128 (aLuC, xLuC, bLuC)
      val resLuCH = vecResidualC128 (SM.adjoint aLuC, xLuCH, bLuC)

      (* 4. SparseQr: overdetermined LS + underdetermined min-norm + C128 *)
      val aOver = SM.fromTriplets TD.f64 {rows = 10, cols = 5, entries = [
        (0,0,2.0),(0,1,0.5),(1,0,~1.0),(1,1,3.0),(1,2,0.4),(2,1,1.0),(2,2,2.5),
        (3,2,~0.8),(3,3,3.2),(4,3,1.1),(4,4,2.8),(5,0,0.6),(5,4,~0.9),
        (6,1,0.7),(6,3,~0.5),(7,2,1.2),(7,4,0.4),(8,0,0.3),(8,2,~0.6),(9,3,0.9),(9,4,1.1)
      ]}
      val bOver = makeRhsVec 10
      val xLs = SQ.solveLeastSquares SQ.defaultOptions (aOver, bOver)
      val rLs = T.sub (SM.matVec (aOver, xLs), bOver)
      val normalOrtho = f64Norm2 (SM.matVecT (aOver, rLs)) / Real.max (1.0, SM.normFro aOver * f64Norm2 bOver)

      val aUnder = SM.transpose aOver (* 5 x 10 *)
      val bUnder = makeRhsVec 5
      val xMin = SQ.solveMinNorm SQ.defaultOptions (aUnder, bUnder)
      val resMin = vecResidualF64 (aUnder, xMin, bUnder)

      val aOverC = SM.cast TD.c128 aOver
      val bOverC = makeRhsC128 10
      val xLsC = SQ.solveLeastSquares SQ.defaultOptions (aOverC, bOverC)
      val rLsC = T.sub (SM.matVec (aOverC, xLsC), bOverC)
      val normalOrthoC = c128Norm2 (SM.matVecH (aOverC, rLsC)) / Real.max (1.0, SM.normFro aOverC * c128Norm2 bOverC)

      (* 5. SparseDirect Auto *)
      val xDir = SD.solve SD.defaultOptions (aBtf, bBtf)
      val resDir = vecResidualF64 (aBtf, xDir, bBtf)

      val ok =
        resSimp < 1.0e~12 andalso resSup < 1.0e~12
        andalso upErr < 1.0e~11 andalso resDn < 1.0e~12
        andalso resHpd < 1.0e~12
        andalso resLdlt < 1.0e~11 andalso inertOk
        andalso resLu1 < 1.0e~12 andalso resLu2 < 1.0e~12
        andalso resLuT < 1.0e~12 andalso SU.btfBlocks facLuBtf >= 2
        andalso resLuC < 1.0e~12 andalso resLuCH < 1.0e~12
        andalso normalOrtho < 1.0e~12 andalso resMin < 1.0e~12 andalso normalOrthoC < 1.0e~12
        andalso resDir < 1.0e~12
    in
      (ok, "Chol(sup/simp/up/dn)=" ^ fmtReal resSup ^ "/" ^ fmtReal upErr
           ^ ", LDLt(inertia " ^ fmtInt (#pos inert) ^ "/" ^ fmtInt (#neg inert) ^ ")=" ^ fmtReal resLdlt
           ^ ", LU(btf=" ^ fmtInt (SU.btfBlocks facLuBtf) ^ ")=" ^ fmtReal resLu1
           ^ ", QR(ls/min)=" ^ fmtReal normalOrtho ^ "/" ^ fmtReal resMin)
    end

  (* ---- Case 3: Krylov & AMG Mesh-Independence ---- *)

  fun case3OfflineKrylovAmg () : bool * string =
    let
      (* 1. CG + AMG mesh independence on 16x16, 32x32, 64x64 2D Poisson *)
      val dOpts = SK.defaultOptions
      val cgOpts : SK.options = {
        rtol = 1.0e~8, atol = 0.0, maxIter = 100,
        restart = #restart dOpts, outerK = #outerK dOpts, s = #s dOpts, ell = #ell dOpts,
        damp = #damp dOpts, btol = #btol dOpts, conlim = #conlim dOpts,
        precondSide = #precondSide dOpts, callback = NONE
      }
      val amgSa = SP.defaultAmgOptions
      val amgCl : SP.amg_options = {
        method = SP.AmgClassical, cycle = SP.VCycle, theta = 0.25, omega = 1.0,
        smoother = SP.SmoothGaussSeidel, preSmooth = 1, postSmooth = 1, maxLevels = 12, coarseSize = 20
      }
      fun runAmg (aOpts, nSide) =
        let
          val a = makePoisson2d (nSide, nSide)
          val b = makeRhsVec (nSide * nSide)
          val m = SP.build (SP.PrecondAmg aOpts) a
        in
          SK.cg cgOpts {a = LO.fromSparse a, b = b, x0 = NONE, precond = SOME m}
        end
      val rSa16 = runAmg (amgSa, 16)
      val rSa32 = runAmg (amgSa, 32)
      val rSa64 = runAmg (amgSa, 64)
      val rCl16 = runAmg (amgCl, 16)
      val rCl32 = runAmg (amgCl, 32)
      val amgOk =
        #converged rSa16 andalso #converged rSa32 andalso #converged rSa64
        andalso #converged rCl16 andalso #converged rCl32
        andalso #iterations rSa16 <= 25 andalso #iterations rSa32 <= 25 andalso #iterations rSa64 <= 30
        andalso #iterations rCl16 <= 25 andalso #iterations rCl32 <= 25

      (* 2. All 14 Krylov solvers residual checks *)
      val kOpts : SK.options = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 500,
        restart = 25, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val aSpd = makeSpdBand 24
      val bSpd = makeRhsVec 24
      val opSpd = LO.fromSparse aSpd
      val preSpd = SOME (SP.build SP.PrecondIc0 aSpd)

      (* Symmetric indefinite *)
      val aSym = SM.subMat (aSpd, SM.scale (6.0, SM.eye TD.f64 24))
      val opSym = LO.fromSparse aSym

      (* Non-symmetric *)
      val aNs = makeNonSym 24
      val opNs = LO.fromSparse aNs
      val preNs = SOME (SP.build SP.PrecondIlu0 aNs)

      (* Rectangular for LSQR / LSMR *)
      val aRect = SM.fromTriplets TD.f64 {rows = 30, cols = 12, entries =
        List.concat (List.tabulate (12, fn j => [
          (j, j, 3.0), (j + 12, j, 1.2), ((j + 6) mod 30, (j + 1) mod 12, ~0.4)
        ]))}
      val bRect = makeRhsVec 30
      val opRect = LO.fromSparse aRect

      fun checkSymSolver (nm, f) =
        let val res = f kOpts {a = opSpd, b = bSpd, x0 = NONE, precond = preSpd}
        in (#converged res andalso #relativeResidual res <= 1.0e~8, nm) end

      fun checkIndefSolver (nm, f) =
        let val res = f kOpts {a = opSym, b = bSpd, x0 = NONE, precond = NONE}
        in (#converged res andalso #relativeResidual res <= 1.0e~8, nm) end

      fun checkNsSolver (nm, f) =
        let val res = f kOpts {a = opNs, b = bSpd, x0 = NONE, precond = preNs}
        in (#converged res andalso #relativeResidual res <= 1.0e~8, nm) end

      val checks = [
        checkSymSolver ("cg", SK.cg),
        checkIndefSolver ("minres", SK.minres),
        checkIndefSolver ("symmlq", SK.symmlq),
        checkNsSolver ("gmres", SK.gmres),
        let val r = SK.fgmres {
              rtol = 1.0e~9, atol = 0.0, maxIter = 500, restart = 25, outerK = 3,
              s = 4, ell = 2, damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
              precondSide = SK.Right, callback = NONE
            } {a = opNs, b = bSpd, x0 = NONE, precond = preNs}
        in (#converged r andalso #relativeResidual r <= 1.0e~8, "fgmres") end,
        checkNsSolver ("lgmres", SK.lgmres),
        checkNsSolver ("bicgstab", SK.bicgstab),
        checkNsSolver ("bicgstabL", SK.bicgstabL),
        checkNsSolver ("tfqmr", SK.tfqmr),
        checkNsSolver ("qmr", SK.qmr),
        checkNsSolver ("idrS", SK.idrS),
        checkNsSolver ("cgs", SK.cgs),
        let val r = SK.lsqr kOpts {a = opRect, b = bRect, x0 = NONE, precond = NONE}
            val rnorm = f64Norm2 (SM.matVecT (aRect, T.sub (SM.matVec (aRect, #solution r), bRect)))
        in (#converged r andalso rnorm < 1.0e~7, "lsqr") end,
        let val r = SK.lsmr kOpts {a = opRect, b = bRect, x0 = NONE, precond = NONE}
            val rnorm = f64Norm2 (SM.matVecT (aRect, T.sub (SM.matVec (aRect, #solution r), bRect)))
        in (#converged r andalso rnorm < 1.0e~7, "lsmr") end
      ]
      val failed = List.mapPartial (fn (ok, nm) => if ok then NONE else SOME nm) checks
      (* Complex GMRES check *)
      val aC = makeNonSymC128 14
      val bC = makeRhsC128 14
      val rC = SK.gmres kOpts {a = LO.fromSparse aC, b = bC, x0 = NONE, precond = SOME (SP.build SP.PrecondIlu0 aC)}
      val ok = amgOk andalso List.null failed andalso #converged rC
    in
      (ok, "AMG-SA iters 16^2/32^2/64^2=" ^ fmtInt (#iterations rSa16) ^ "/" ^ fmtInt (#iterations rSa32) ^ "/" ^ fmtInt (#iterations rSa64)
           ^ ", AMG-Cl=" ^ fmtInt (#iterations rCl16) ^ "/" ^ fmtInt (#iterations rCl32)
           ^ ", all 14 Krylov solvers ok (failed=" ^ (if List.null failed then "none" else String.concatWith "," failed) ^ ")")
    end

  (* ---- Case 4: Eigen, SVDS, Expmv Certificates ---- *)

  fun case4OfflineEigenExpmv () : bool * string =
    let
      val aLap = makePoisson2d (5, 5) (* 25x25 SPD *)
      val eSmall = SG.eigsh {
        k = 3, which = SG.SmallestAlg, tol = 1.0e~10, maxIter = 400, ncv = NONE, mode = SG.ModeRegular, seed = 0w11
      } {a = aLap, b = NONE}
      val eShift = SG.eigsh {
        k = 3, which = SG.LargestMag, tol = 1.0e~10, maxIter = 400, ncv = NONE, mode = SG.ModeShiftInvert 1.5, seed = 0w11
      } {a = aLap, b = NONE}
      val preAmg = SP.build (SP.PrecondAmg SP.defaultAmgOptions) aLap
      val eLob = SG.lobpcg {
        k = 3, largest = false, tol = 1.0e~8, maxIter = 120, seed = 0w17
      } {a = LO.fromSparse aLap, b = NONE, precond = SOME preAmg, x0 = NONE}
      (* Verify residual & orthonormality *)
      val vtV = B.matmul (T.transpose2d (#vectors eSmall), #vectors eSmall)
      val orthoErr = frobResidual (vtV, T.identity TD.f64 3)
      val maxResSmall = List.foldl Real.max 0.0 (T.toList (#residuals eSmall))
      val maxResShift = List.foldl Real.max 0.0 (T.toList (#residuals eShift))
      val maxResLob = List.foldl Real.max 0.0 (T.toList (#residuals eLob))

      (* General eigs on 20x20 non-symmetric *)
      val aNs = makeNonSym 20
      val eGen = SG.eigs {
        k = 3, which = SG.LM, tol = 1.0e~9, maxIter = 400, ncv = NONE, sigma = NONE, seed = 0w23
      } {a = aNs, b = NONE}
      val maxResGen = List.foldl Real.max 0.0 (T.toList (#residuals eGen))

      (* svds SvdLargest & SvdSmallest *)
      val aRect = SM.fromTriplets TD.f64 {rows = 16, cols = 12, entries =
        List.concat (List.tabulate (12, fn j => [
          (j, j, 3.0 + 0.5 * Real.fromInt j),
          ((j + 4) mod 16, j, ~0.8),
          ((j + 9) mod 16, (j + 1) mod 12, 0.4)
        ]))}
      val svL = SG.svds {k = 3, which = SG.SvdLargest, tol = 1.0e~10, maxIter = 400, ncv = NONE, seed = 0w31} aRect
      val svS = SG.svds {k = 3, which = SG.SvdSmallest, tol = 1.0e~10, maxIter = 400, ncv = NONE, seed = 0w31} aRect
      val maxResSvL = List.foldl Real.max 0.0 (T.toList (#residuals svL))
      val maxResSvS = List.foldl Real.max 0.0 (T.toList (#residuals svS))

      (* SparseFunc.expmv vs Lapack.expm & unitary norm conservation for -i t H *)
      val a10 = makeNonSym 10
      val v10 = makeRhsVec 10
      val tVal = 0.35
      val yExp = SF.expmv SF.defaultExpmvOptions {a = a10, t = tVal, v = v10}
      val expDense = L.expm (B.scal (tVal, SM.toTensor a10))
      val yRef = T.reshape (B.matmul (expDense, T.reshape (v10, [10, 1])), [10])
      val expErr = frobResidual (yExp, yRef)

      (* Unitary Schroedinger evolution e^{-i t H} v preserves ||v||_2 *)
      val h16 = makeHpdC128 16
      val minusIH = SM.scale ({re = 0.0, im = ~1.0}, h16)
      val psi0 = makeRhsC128 16
      val norm0 = c128Norm2 psi0
      val psiT = SF.expmv SF.defaultExpmvOptions {a = minusIH, t = 1.25, v = psi0}
      val normT = c128Norm2 psiT
      val normDrift = Real.abs (normT - norm0) / norm0

      (* SparseFunc.action *)
      val actRes = SF.action SF.defaultActionOptions {a = LO.fromSparse a10, func = SF.Exp, t = tVal, v = v10}
      val actErr = frobResidual (#result actRes, yRef)

      val ok =
        #converged eSmall andalso #converged eShift andalso #converged eLob
        andalso orthoErr < 1.0e~11 andalso maxResSmall < 1.0e~8 andalso maxResShift < 1.0e~8 andalso maxResLob < 1.0e~6
        andalso #converged eGen andalso maxResGen < 1.0e~7
        andalso #converged svL andalso #converged svS andalso maxResSvL < 1.0e~8 andalso maxResSvS < 1.0e~8
        andalso expErr < 1.0e~11 andalso normDrift < 1.0e~10 andalso actErr < 1.0e~9
    in
      (ok, "eigsh/lobpcg/eigs/svds maxRes<1e-7, expmv-vs-Lapack.expm=" ^ fmtReal expErr ^ ", unitary drift=" ^ fmtReal normDrift)
    end

  (* ---- Case 5: Exact Algebra Certificates (Markowitz LU, Wiedemann, Dixon) ---- *)

  fun case5OfflineExact () : bool * string =
    let
      (* 1. Rational system (ill-conditioned Cauchy/Hilbert-like sparse) *)
      val aQ = SM.fromTriplets TD.rational {rows = 5, cols = 5, entries = [
        (0, 0, R.make (1, 1)), (0, 1, R.make (1, 2)), (0, 2, R.make (1, 3)),
        (1, 0, R.make (1, 2)), (1, 1, R.make (1, 3)), (1, 2, R.make (1, 4)), (1, 3, R.make (1, 5)),
        (2, 1, R.make (1, 3)), (2, 2, R.make (1, 4)), (2, 3, R.make (1, 5)), (2, 4, R.make (1, 6)),
        (3, 2, R.make (1, 4)), (3, 3, R.make (1, 5)), (3, 4, R.make (1, 6)),
        (4, 0, R.make (1, 5)), (4, 3, R.make (1, 6)), (4, 4, R.make (1, 7))
      ]}
      val bQ = T.fromList TD.rational ([5], [R.make (1, 1), R.make (2, 3), R.make (~1, 4), R.make (3, 5), R.make (1, 7)])
      val xMark = SX.solve (aQ, bQ)
      val xDix = SX.dixonSolve (aQ, bQ)
      val axMark = SM.matVec (aQ, xMark)
      val qExact = ListPair.all (fn (x, y) => x = y) (T.toList axMark, T.toList bQ)
        andalso ListPair.all (fn (x, y) => x = y) (T.toList xMark, T.toList xDix)
      val detQ = SX.det aQ

      (* 2. GF(p) p=65521 rank-deficient rectangular nullspace & Wiedemann *)
      val p = IntInf.fromInt 65521
      val gfP = SX.primeField p
      fun fp k = IntInf.mod (IntInf.fromInt k, p)
      val aP = SM.fromTriplets gfP {rows = 5, cols = 7, entries = [
        (0, 0, fp 1), (0, 1, fp 2), (0, 4, fp 5),
        (1, 1, fp 3), (1, 2, fp 4), (1, 5, fp 7),
        (2, 0, fp 1), (2, 1, fp 5), (2, 2, fp 4), (2, 4, fp 5), (2, 5, fp 7), (* row0 + row1 *)
        (3, 2, fp 2), (3, 3, fp 9), (3, 6, fp 11),
        (4, 3, fp 1), (4, 4, fp 4), (4, 6, fp 3)
      ]}
      val rkP = SX.rank aP
      val nsP = SX.nullspace aP
      val bwNsP = SX.blockWiedemannNullspace {blockSize = 2, maxBasis = 4, seed = 0w91} aP
      fun isZeroVecP v = List.all (fn x => IntInf.mod (x, p) = 0) (T.toList v)
      val pOk =
        rkP = 4 andalso List.length nsP = 3
        andalso List.all (fn w => isZeroVecP (SM.matVec (aP, w))) nsP
        andalso not (List.null bwNsP)
        andalso List.all (fn w => isZeroVecP (SM.matVec (aP, w))) bwNsP

      (* 3. GF(2) Block Wiedemann *)
      val a2 = SM.fromTriplets SX.gf2 {rows = 6, cols = 8, entries = [
        (0, 0, true), (0, 1, true), (0, 4, true),
        (1, 1, true), (1, 2, true), (1, 5, true),
        (2, 0, true), (2, 2, true), (2, 4, true), (2, 5, true), (* row0 + row1 *)
        (3, 3, true), (3, 6, true),
        (4, 4, true), (4, 6, true), (4, 7, true),
        (5, 5, true), (5, 7, true)
      ]}
      val a2Bool = SM.fromTriplets TD.bool {rows = 6, cols = 8, entries = [
        (0, 0, true), (0, 1, true), (0, 4, true),
        (1, 1, true), (1, 2, true), (1, 5, true),
        (2, 0, true), (2, 2, true), (2, 4, true), (2, 5, true), (* row0 + row1 *)
        (3, 3, true), (3, 6, true),
        (4, 4, true), (4, 6, true), (4, 7, true),
        (5, 5, true), (5, 7, true)
      ]}
      val rk2 = SX.rank a2
      val ns2 = SX.nullspace a2
      val bw2 = SX.blockWiedemannGf2Nullspace {maxBasis = 4, seed = 0w103} a2
      val bw2Bool = SX.blockWiedemannGf2Nullspace {maxBasis = 4, seed = 0w103} a2Bool
      fun checkGf2NullVec (w : bool T.t) =
        let
          val wGf2 = T.fromList SX.gf2 (T.shape w, T.toList w)
        in
          List.all not (T.toList (SM.matVec (a2, wGf2)))
        end
      val f2Ok =
        rk2 = 5 andalso List.length ns2 = 3
        andalso List.all (fn w => List.all not (T.toList (SM.matVec (a2, w)))) ns2
        andalso not (List.null bw2)
        andalso not (List.null bw2Bool)
        andalso List.all checkGf2NullVec bw2
        andalso List.all checkGf2NullVec bw2Bool

      (* 4. Markowitz LU reconstruction P A Q = L U on 4x4 invertible GF(p) *)
      val sqP = SM.fromTriplets gfP {rows = 4, cols = 4, entries = [
        (0, 0, fp 2), (0, 2, fp 5), (1, 1, fp 3), (1, 3, fp 1),
        (2, 0, fp 1), (2, 1, fp 4), (3, 2, fp 7), (3, 3, fp 2)
      ]}
      val luP = SX.markowitzLu sqP
      val paq = SM.permute {rowPerm = SOME (#rowPerm luP), colPerm = SOME (#colPerm luP)} sqP
      val luProd = SM.matMul (#l luP, #u luP)
      val luDiff = SM.eliminateZeros (SM.subMat (paq, luProd))
      val luOk = #rank luP = 4 andalso SM.nnz luDiff = 0
        andalso not (R.isZero detQ)
    in
      (qExact andalso pOk andalso f2Ok andalso luOk,
       "Q=" ^ Bool.toString qExact ^ ", GF(65521)=" ^ Bool.toString pOk
       ^ ", GF(2)=" ^ Bool.toString f2Ok ^ ", MarkowitzLU=" ^ Bool.toString luOk)
    end

  (* ---- Case 6: N-D SparseTensor (COO/CSF), I/O Round-Trips, GraphSparse, SparsePlot ---- *)

  fun case6OfflineTensorIo (workDir : string) () : bool * string =
    let
      (* 1. 3-way SparseTensor COO vs CSF ttv/ttm/mttkrp/contract *)
      val shape3 = [4, 5, 6]
      val entries3 = [
        ([0, 1, 2], 1.5), ([0, 3, 4], ~2.0), ([1, 0, 1], 0.75),
        ([1, 2, 5], 3.25), ([2, 4, 0], ~1.25), ([3, 1, 3], 2.5),
        ([3, 4, 5], 0.5), ([2, 2, 2], 0.0) (* explicit zero *)
      ]
      val tCoo = ST.fromEntries TD.f64 {shape = shape3, entries = entries3}
      val tCsf = ST.toCsf [2, 0, 1] tCoo
      val tDense = ST.toTensor tCoo

      val f0 = T.fromList TD.f64 ([4, 3], List.tabulate (12, fn i => Real.fromInt (i + 1) * 0.25))
      val f1 = T.fromList TD.f64 ([5, 3], List.tabulate (15, fn i => Real.fromInt (i - 4) * 0.3))
      val f2 = T.fromList TD.f64 ([6, 3], List.tabulate (18, fn i => Real.fromInt (7 - i) * 0.2))
      val mkCoo = ST.mttkrp {mode = 1} (tCoo, [f0, f1, f2])
      val mkCsf = ST.mttkrp {mode = 1} (tCsf, [f0, f1, f2])
      val mkRef = E.einsum ("ijk,ir,kr->jr", [tDense, f0, f2])

      val uMat = T.fromList TD.f64 ([3, 5], List.tabulate (15, fn i => Real.fromInt i * 0.15 - 0.5))
      val ttmRes = ST.ttm {mode = 1} (tCsf, uMat)
      val ttmRef = E.einsum ("ijk,mj->imk", [tDense, uMat])

      val cRes = ST.contract {axesA = [2], axesB = [2]} (tCoo, tCsf)
      val cRef = E.einsum ("ijk,abk->ijab", [tDense, tDense])
      val tensOk =
        ST.nnz tCoo = 8 andalso ST.nnz (ST.eliminateZeros tCoo) = 7
        andalso frobResidual (mkCoo, mkRef) < 1.0e~12
        andalso frobResidual (mkCsf, mkRef) < 1.0e~12
        andalso frobResidual (ST.toTensor ttmRes, ttmRef) < 1.0e~12
        andalso frobResidual (ST.toTensor cRes, cRef) < 1.0e~12

      (* 2. Round-trips: .mtx, .hb, .tns, .npz, .mtx.gz, .mtx.zst, .hb.gz, .tns.gz, .tns.zst *)
      val mat = makeSpdBand 8
      val dyn = DS.pack mat
      val mtxPath = joinPath (workDir, "rt.mtx")
      val hbPath = joinPath (workDir, "rt.hb")
      val tnsPath = joinPath (workDir, "rt.tns")
      val npzPath = joinPath (workDir, "rt.npz")
      val mtxGz = joinPath (workDir, "rt.mtx.gz")
      val mtxZst = joinPath (workDir, "rt.mtx.zst")
      val hbGz = joinPath (workDir, "rt.hb.gz")
      val tnsGz = joinPath (workDir, "rt.tns.gz")
      val tnsZst = joinPath (workDir, "rt.tns.zst")

      val () = MTX.writeFile {symmetry = MTX.Symmetric, comments = ["sparseconf"]} (mtxPath, dyn)
      val (_, mtxRt) = MTX.readFile SE.defaultLimits {expandSymmetry = true} mtxPath
      val () = HB.writeFile {title = "sparseconf", key = "SPCONF", symmetry = HB.HbSymmetric} (hbPath, dyn, NONE)
      val {mat = hbRt, ...} = HB.readFile SE.defaultLimits {expandSymmetry = true} hbPath
      val () = TNS.writeFile (tnsPath, tCoo)
      val tnsRt = TNS.readFile SE.defaultLimits TD.f64 {shape = SOME shape3} tnsPath
      val () = NPZ.writeFile {compress = true} (npzPath, dyn)
      val npzRt = NPZ.readFile SE.defaultLimits npzPath

      val () = CIO.writeMtxGzip {symmetry = MTX.General, comments = []} (mtxGz, dyn)
      val (_, mtxGzRt) = CIO.readMtxGzip SE.defaultLimits {expandSymmetry = false} mtxGz
      val () = CIO.writeMtxZstd {symmetry = MTX.General, comments = []} (mtxZst, dyn)
      val (_, mtxZstRt) = CIO.readMtxZstd SE.defaultLimits {expandSymmetry = false} mtxZst
      val () = CIO.writeHbGzip {title = "gz", key = "SPGZ", symmetry = HB.HbUnsymmetric} (hbGz, dyn, NONE)
      val {mat = hbGzRt, ...} = CIO.readHbGzip SE.defaultLimits {expandSymmetry = false} hbGz
      val () = CIO.writeTnsGzip (tnsGz, tCoo)
      val tnsGzRt = CIO.readTnsGzip SE.defaultLimits TD.f64 {shape = SOME shape3} tnsGz
      val () = CIO.writeTnsZstd (tnsZst, tCoo)
      val tnsZstRt = CIO.readTnsZstd SE.defaultLimits TD.f64 {shape = SOME shape3} tnsZst

      val dRef = SM.toTensor mat
      val ioOk =
        frobResidual (SM.toTensor (DS.unpackExn TD.f64 mtxRt), dRef) < 1.0e~12
        andalso frobResidual (SM.toTensor (DS.unpackExn TD.f64 hbRt), dRef) < 1.0e~12
        andalso frobResidual (ST.toTensor tnsRt, tDense) < 1.0e~12
        andalso frobResidual (SM.toTensor (DS.unpackExn TD.f64 npzRt), dRef) < 1.0e~12
        andalso frobResidual (SM.toTensor (DS.unpackExn TD.f64 mtxGzRt), dRef) < 1.0e~12
        andalso frobResidual (SM.toTensor (DS.unpackExn TD.f64 mtxZstRt), dRef) < 1.0e~12
        andalso frobResidual (SM.toTensor (DS.unpackExn TD.f64 hbGzRt), dRef) < 1.0e~12
        andalso frobResidual (ST.toTensor tnsGzRt, tDense) < 1.0e~12
        andalso frobResidual (ST.toTensor tnsZstRt, tDense) < 1.0e~12

      (* 3. GraphSparse & SparsePretty & SparsePlot *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0), (0, 2)]
      }
      val vw = GraphCsr.fullView g
      val gLap = GS.laplacian {normalized = false, weighted = false} vw
      val gNlap = GS.normalizedLaplacian {weighted = false} vw
      val gInc = GS.incidenceMatrix {weighted = false} vw
      (* B * B^T = L for undirected oriented incidence *)
      val incDiff = frobResidual (SM.toTensor (SM.matMul (gInc, SM.transpose gInc)), SM.toTensor gLap)
      val spyS = SparsePretty.spyString {width = 16, height = 8} gLap
      val fig = SparsePlot.spyPlot SparsePlot.defaultOpts {bins = NONE} gLap
      val scene = Plot.toDraw (FontBook.default ()) fig
      val bridgePlotOk =
        incDiff < 1.0e~12 andalso SM.rows gNlap = 5
        andalso String.size spyS > 0 andalso #widthPt scene > 0.0
    in
      (tensOk andalso ioOk andalso bridgePlotOk,
       "COO/CSF mttkrp/ttm/contract, .mtx/.hb/.tns/.npz/.gz/.zst round-trips, GraphSparse B*B^T=L, SparsePlot")
    end

  (* ---- Case 7: Oracle 1 -- SciPy Ops, Orderings, Direct & Krylov ---- *)

  fun case7SciPyOpsOrderSolvers (c : ctx) () : bool * string =
    let
      val a = SM.fromTriplets TD.f64 {rows = 12, cols = 12, entries = [
        (0,0,5.0),(0,1,~1.2),(0,5,0.4),(1,0,~0.8),(1,1,4.5),(1,2,~1.0),(1,7,0.3),
        (2,1,~0.9),(2,2,4.8),(2,3,~1.1),(3,2,~0.6),(3,3,5.2),(3,4,~1.3),(3,9,0.5),
        (4,3,~1.0),(4,4,4.7),(4,5,~0.8),(5,0,0.5),(5,4,~0.7),(5,5,5.1),(5,6,~1.2),
        (6,5,~1.1),(6,6,4.9),(6,7,~0.9),(7,1,0.4),(7,6,~0.8),(7,7,4.6),(7,8,~1.0),
        (8,7,~1.2),(8,8,5.3),(8,9,~0.7),(9,3,0.3),(9,8,~0.9),(9,9,4.4),(9,10,~1.1),
        (10,9,~0.8),(10,10,5.0),(10,11,~1.0),(11,10,~1.3),(11,11,4.8),(11,2,0.25)
      ]}
      val bMat = SM.fromTriplets TD.f64 {rows = 12, cols = 12, entries =
        List.concat (List.tabulate (12, fn i => [
          (i, i, 2.0), (i, (i + 3) mod 12, ~0.5), ((i + 5) mod 12, i, 0.35)
        ]))}
      val rhs = makeRhsVec 12
      val xDense = T.fromList TD.f64 ([12, 3], List.tabulate (36, fn i => Math.sin (Real.fromInt i * 0.41)))

      val cGemm = SM.matMul (a, bMat)
      val cAdd = SM.add (a, bMat)
      val mv = SM.matVec (a, rhs)
      val mm = SM.matMulDense (a, xDense)
      val kr = SM.kron (SM.fromTriplets TD.f64 {rows = 3, cols = 3, entries = [(0,0,1.0),(0,2,2.0),(1,1,3.0),(2,0,~1.0),(2,2,4.0)]},
                        SM.fromTriplets TD.f64 {rows = 2, cols = 2, entries = [(0,0,2.0),(0,1,~1.0),(1,1,5.0)]})
      val oneEst = LO.onenormest {t = 2, maxIter = 8, seed = 0w55} (LO.fromSparse a)

      (* RCM ordering *)
      val rcmP = SO.rcmOrder a
      val aRcm = SM.permute {rowPerm = SOME rcmP, colPerm = SOME rcmP} a
      val bwOrig = #maxBw (SO.bandwidth a)
      val bwRcm = #maxBw (SO.bandwidth aRcm)

      (* dmperm structural rank *)
      val dmpMat = SM.fromTriplets TD.f64 {rows = 6, cols = 6, entries = [
        (0,0,1.0),(0,2,2.0),(1,0,3.0),(1,2,~1.0),(2,1,4.0),(3,3,2.0),(3,5,1.0),(4,4,5.0)
      ]}
      val dmp = SO.dmperm dmpMat

      (* splu & Krylov *)
      val xLu = SU.solve SU.defaultOptions (a, rhs)
      val kOpts : SK.options = {
        rtol = 1.0e~11, atol = 0.0, maxIter = 400, restart = 20, outerK = 3,
        s = 4, ell = 2, damp = 0.0, btol = 1.0e~11, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val rGmres = SK.gmres kOpts {a = LO.fromSparse a, b = rhs, x0 = NONE, precond = NONE}
      val rBicg = SK.bicgstab kOpts {a = LO.fromSparse a, b = rhs, x0 = NONE, precond = NONE}

      val aSpd = makeSpdBand 16
      val rhs16 = makeRhsVec 16
      val rCg = SK.cg kOpts {a = LO.fromSparse aSpd, b = rhs16, x0 = NONE, precond = NONE}
      val rMin = SK.minres kOpts {a = LO.fromSparse aSpd, b = rhs16, x0 = NONE, precond = NONE}

      val aRect = SM.fromTriplets TD.f64 {rows = 10, cols = 5, entries = [
        (0,0,2.0),(1,0,1.0),(1,1,3.0),(2,1,~1.0),(2,2,2.5),(3,2,1.2),(3,3,3.0),
        (4,3,~0.8),(4,4,2.2),(5,0,0.7),(6,1,0.5),(7,2,~0.6),(8,3,0.9),(9,4,1.1)
      ]}
      val bRect = makeRhsVec 10
      val rLsqr = SK.lsqr kOpts {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}
      val rLsmr = SK.lsmr kOpts {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}

      (* Write A, B, dmpMat, aSpd, aRect to .mtx for SciPy *)
      val aMtx = joinPath (#workDir c, "sc7_a.mtx")
      val bMtx = joinPath (#workDir c, "sc7_b.mtx")
      val dmpMtx = joinPath (#workDir c, "sc7_dmp.mtx")
      val spdMtx = joinPath (#workDir c, "sc7_spd.mtx")
      val rectMtx = joinPath (#workDir c, "sc7_rect.mtx")
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (aMtx, DS.pack a)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (bMtx, DS.pack bMat)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (dmpMtx, DS.pack dmpMat)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (spdMtx, DS.pack aSpd)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (rectMtx, DS.pack aRect)

      val pyData = [
        "a_mtx|" ^ aMtx,
        "b_mtx|" ^ bMtx,
        "dmp_mtx|" ^ dmpMtx,
        "spd_mtx|" ^ spdMtx,
        "rect_mtx|" ^ rectMtx,
        "rhs|" ^ fmtRealList (T.toList rhs),
        "xdense|" ^ fmtRealList (T.toList xDense),
        "rhs16|" ^ fmtRealList (T.toList rhs16),
        "brect|" ^ fmtRealList (T.toList bRect),
        "cgemm|" ^ fmtRealList (T.toList (SM.toTensor cGemm)),
        "cadd|" ^ fmtRealList (T.toList (SM.toTensor cAdd)),
        "mv|" ^ fmtRealList (T.toList mv),
        "mm|" ^ fmtRealList (T.toList mm),
        "kron|" ^ fmtRealList (T.toList (SM.toTensor kr)),
        "oneest|" ^ fmtReal oneEst,
        "bw_rcm|" ^ fmtInt bwRcm,
        "sprank|" ^ fmtInt (#structuralRank dmp),
        "xlu|" ^ fmtRealList (T.toList xLu),
        "xgmres|" ^ fmtRealList (T.toList (#solution rGmres)),
        "xbicg|" ^ fmtRealList (T.toList (#solution rBicg)),
        "xcg|" ^ fmtRealList (T.toList (#solution rCg)),
        "xmin|" ^ fmtRealList (T.toList (#solution rMin)),
        "xlsqr|" ^ fmtRealList (T.toList (#solution rLsqr)),
        "xlsmr|" ^ fmtRealList (T.toList (#solution rLsmr))
      ]
      val pyScript = [
        "import sys, numpy as np, scipy.sparse as sp, scipy.sparse.linalg as spla, scipy.sparse.csgraph as csg, scipy.io as sio",
        "kv = dict(ln.strip().split('|', 1) for ln in open(sys.argv[1]))",
        "arr = lambda k: np.array([float(x) for x in kv[k].split()])",
        "A = sio.mmread(kv['a_mtx']).tocsc()",
        "B = sio.mmread(kv['b_mtx']).tocsc()",
        "D = sio.mmread(kv['dmp_mtx']).tocsr()",
        "S = sio.mmread(kv['spd_mtx']).tocsc()",
        "R = sio.mmread(kv['rect_mtx']).tocsc()",
        "rhs = arr('rhs'); Xd = arr('xdense').reshape(12, 3)",
        "rhs16 = arr('rhs16'); brect = arr('brect')",
        "assert np.allclose(arr('cgemm'), (A @ B).toarray().ravel(), rtol=1e-12, atol=1e-12)",
        "assert np.allclose(arr('cadd'), (A + B).toarray().ravel(), rtol=1e-12, atol=1e-12)",
        "assert np.allclose(arr('mv'), A @ rhs, rtol=1e-12, atol=1e-12)",
        "assert np.allclose(arr('mm'), (A @ Xd).ravel(), rtol=1e-12, atol=1e-12)",
        "k1 = sp.csr_matrix([[1.0,0.0,2.0],[0.0,3.0,0.0],[-1.0,0.0,4.0]])",
        "k2 = sp.csr_matrix([[2.0,-1.0],[0.0,5.0]])",
        "assert np.allclose(arr('kron'), sp.kron(k1, k2).toarray().ravel(), rtol=1e-12)",
        "est_sp = spla.onenormest(A, t=2)",
        "exact_n1 = np.linalg.norm(A.toarray(), ord=1)",
        "assert 0.8 * exact_n1 <= float(kv['oneest']) <= exact_n1 * (1 + 1e-12)",
        "rcm = csg.reverse_cuthill_mckee(A.tocsr(), symmetric_mode=False)",
        "P = A.tocsr()[rcm, :][:, rcm]; rr, cc = P.nonzero()",
        "bw_sp = int(np.max(np.abs(rr - cc)))",
        "assert int(kv['bw_rcm']) <= bw_sp + 2",
        "match = csg.maximum_bipartite_matching(D, perm_type='column')",
        "assert int(kv['sprank']) == int(np.sum(match >= 0))",
        "x_splu = spla.splu(A).solve(rhs)",
        "assert np.allclose(arr('xlu'), x_splu, rtol=1e-11, atol=1e-11)",
        "x_gm, _ = spla.gmres(A, rhs, tol=1e-11)",
        "x_bi, _ = spla.bicgstab(A, rhs, tol=1e-11)",
        "assert np.allclose(arr('xgmres'), x_gm, rtol=1e-9, atol=1e-9)",
        "assert np.allclose(arr('xbicg'), x_bi, rtol=1e-9, atol=1e-9)",
        "x_cg, _ = spla.cg(S, rhs16, tol=1e-11)",
        "x_mi, _ = spla.minres(S, rhs16, tol=1e-11)",
        "assert np.allclose(arr('xcg'), x_cg, rtol=1e-9, atol=1e-9)",
        "assert np.allclose(arr('xmin'), x_mi, rtol=1e-9, atol=1e-9)",
        "x_lsqr = spla.lsqr(R, brect, atol=1e-12, btol=1e-12)[0]",
        "x_lsmr = spla.lsmr(R, brect, atol=1e-12, btol=1e-12)[0]",
        "assert np.allclose(arr('xlsqr'), x_lsqr, rtol=1e-9, atol=1e-9)",
        "assert np.allclose(arr('xlsmr'), x_lsmr, rtol=1e-9, atol=1e-9)",
        "print(f'SCIPY_OK ops/rcm({bw_sp})/sprank({int(np.sum(match >= 0))})/splu/cg/minres/gmres/bicgstab/lsqr/lsmr')"
      ]
    in
      if bwRcm > bwOrig then (false, "RCM increased bandwidth")
      else runPythonScript (c, "case7_scipy", pyData, pyScript)
    end

  (* ---- Case 8: Oracle 1 -- SciPy eigsh/eigs/svds, expm_multiply & Bidirectional .mtx/.hb/.npz ---- *)

  fun case8SciPyEigenIo (c : ctx) () : bool * string =
    let
      val aSpd = makePoisson2d (5, 5)
      val eStd = SG.eigsh {
        k = 4, which = SG.SmallestAlg, tol = 1.0e~10, maxIter = 400, ncv = NONE, mode = SG.ModeRegular, seed = 0w7
      } {a = aSpd, b = NONE}
      val eShift = SG.eigsh {
        k = 3, which = SG.LargestMag, tol = 1.0e~10, maxIter = 400, ncv = NONE, mode = SG.ModeShiftInvert 2.5, seed = 0w7
      } {a = aSpd, b = NONE}

      val aNs = makeNonSym 16
      val eGen = SG.eigs {
        k = 4, which = SG.LM, tol = 1.0e~9, maxIter = 400, ncv = NONE, sigma = NONE, seed = 0w13
      } {a = aNs, b = NONE}

      val aRect = SM.fromTriplets TD.f64 {rows = 14, cols = 10, entries =
        List.concat (List.tabulate (10, fn j => [
          (j, j, 2.5 + 0.4 * Real.fromInt j),
          ((j + 3) mod 14, j, ~0.7),
          ((j + 7) mod 14, (j + 2) mod 10, 0.5)
        ]))}
      val svRes = SG.svds {k = 4, which = SG.SvdLargest, tol = 1.0e~10, maxIter = 400, ncv = NONE, seed = 0w19} aRect

      val v16 = makeRhsVec 16
      val expRes = SF.expmv SF.defaultExpmvOptions {a = aNs, t = 0.5, v = v16}

      (* Bidirectional .mtx, .hb, and .npz across CSR, CSC, COO, BSR, DIA *)
      val aBlock = makeSpdBand 6
      val aPosHb = SM.fromTriplets TD.f64 {rows = 6, cols = 6, entries = [
        (0,0,5.0),(0,1,1.1),(0,2,0.35),
        (1,0,1.1),(1,1,5.1),(1,2,1.1),(1,3,0.35),
        (2,0,0.35),(2,1,1.1),(2,2,5.2),(2,3,1.1),(2,4,0.35),
        (3,1,0.35),(3,2,1.1),(3,3,5.3),(3,4,1.1),(3,5,0.35),
        (4,2,0.35),(4,3,1.1),(4,4,5.4),(4,5,1.1),
        (5,3,0.35),(5,4,1.1),(5,5,5.0)
      ]}
      val runeMtx = joinPath (#workDir c, "rune_out.mtx")
      val runeHb = joinPath (#workDir c, "rune_out.hb")
      val runeCsrNpz = joinPath (#workDir c, "rune_csr.npz")
      val runeCscNpz = joinPath (#workDir c, "rune_csc.npz")
      val runeCooNpz = joinPath (#workDir c, "rune_coo.npz")
      val runeBsrNpz = joinPath (#workDir c, "rune_bsr.npz")
      val runeDiaNpz = joinPath (#workDir c, "rune_dia.npz")

      val () = MTX.writeFile {symmetry = MTX.Symmetric, comments = ["from rune"]} (runeMtx, DS.pack aBlock)
      val () = HB.writeFile {title = "RuneHB", key = "RUNEHB", symmetry = HB.HbUnsymmetric} (runeHb, DS.pack aPosHb, NONE)
      val () = NPZ.writeFile {compress = true} (runeCsrNpz, DS.pack (SM.toCsr aBlock))
      val () = NPZ.writeFile {compress = true} (runeCscNpz, DS.pack (SM.toCsc aBlock))
      val () = NPZ.writeFile {compress = true} (runeCooNpz, DS.pack (SM.toCoo aBlock))
      val () = NPZ.writeFile {compress = true} (runeBsrNpz, DS.pack (SM.toBsr (2, 2) aBlock))
      val () = NPZ.writeFile {compress = true} (runeDiaNpz, DS.pack (SM.toDia aBlock))

      (* Paths where SciPy will write .mtx, .hb, and .npz for Rune to read back *)
      val pyMtx = joinPath (#workDir c, "py_out.mtx")
      val pyHb = joinPath (#workDir c, "py_out.hb")
      val pyCsrNpz = joinPath (#workDir c, "py_csr.npz")
      val pyCscNpz = joinPath (#workDir c, "py_csc.npz")
      val pyCooNpz = joinPath (#workDir c, "py_coo.npz")
      val pyBsrNpz = joinPath (#workDir c, "py_bsr.npz")
      val pyDiaNpz = joinPath (#workDir c, "py_dia.npz")

      val spdMtx = joinPath (#workDir c, "sc8_spd.mtx")
      val nsMtx = joinPath (#workDir c, "sc8_ns.mtx")
      val rectMtx = joinPath (#workDir c, "sc8_rect.mtx")
      val () = MTX.writeFile {symmetry = MTX.Symmetric, comments = []} (spdMtx, DS.pack aSpd)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (nsMtx, DS.pack aNs)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (rectMtx, DS.pack aRect)

      val pyData = [
        "spd_mtx|" ^ spdMtx,
        "ns_mtx|" ^ nsMtx,
        "rect_mtx|" ^ rectMtx,
        "eig_std|" ^ fmtRealList (sortReals (T.toList (#values eStd))),
        "eig_sh|" ^ fmtRealList (sortReals (T.toList (#values eShift))),
        "eigs_lm|" ^ fmtC128List (sortC128 (T.toList (#values eGen))),
        "svds_s|" ^ fmtRealList (sortReals (T.toList (#s svRes))),
        "v16|" ^ fmtRealList (T.toList v16),
        "expmv|" ^ fmtRealList (T.toList expRes),
        "rune_mtx|" ^ runeMtx,
        "rune_hb|" ^ runeHb,
        "rune_csr_npz|" ^ runeCsrNpz,
        "rune_csc_npz|" ^ runeCscNpz,
        "rune_coo_npz|" ^ runeCooNpz,
        "rune_bsr_npz|" ^ runeBsrNpz,
        "rune_dia_npz|" ^ runeDiaNpz,
        "py_mtx|" ^ pyMtx,
        "py_hb|" ^ pyHb,
        "py_csr_npz|" ^ pyCsrNpz,
        "py_csc_npz|" ^ pyCscNpz,
        "py_coo_npz|" ^ pyCooNpz,
        "py_bsr_npz|" ^ pyBsrNpz,
        "py_dia_npz|" ^ pyDiaNpz
      ]
      val pyScript = [
        "import sys, numpy as np, scipy.sparse as sp, scipy.sparse.linalg as spla, scipy.io as sio",
        "kv = dict(ln.strip().split('|', 1) for ln in open(sys.argv[1]))",
        "arr = lambda k: np.array([float(x) for x in kv[k].split()])",
        "L = sio.mmread(kv['spd_mtx']).tocsc()",
        "N = sio.mmread(kv['ns_mtx']).tocsc()",
        "R = sio.mmread(kv['rect_mtx']).tocsc()",
        "w_std = np.sort(spla.eigsh(L, k=4, which='SA', return_eigenvectors=False))",
        "assert np.allclose(arr('eig_std'), w_std, rtol=1e-7, atol=1e-7)",
        "w_sh = np.sort(spla.eigsh(L, k=3, sigma=2.5, which='LM', return_eigenvectors=False))",
        "assert np.allclose(arr('eig_sh'), w_sh, rtol=1e-7, atol=1e-7)",
        "w_ns = spla.eigs(N, k=4, which='LM', return_eigenvectors=False)",
        "w_ns_sorted = sorted(w_ns, key=lambda z: (round(z.real, 5), z.imag))",
        "raw_c = arr('eigs_lm'); got_c = [complex(raw_c[2*i], raw_c[2*i+1]) for i in range(4)]",
        "got_c_sorted = sorted(got_c, key=lambda z: (round(z.real, 5), z.imag))",
        "assert np.allclose(np.array(got_c_sorted), np.array(w_ns_sorted), rtol=1e-6, atol=1e-6)",
        "sv_sp = np.sort(spla.svds(R, k=4, which='LM', return_singular_vectors=False))",
        "assert np.allclose(arr('svds_s'), sv_sp, rtol=1e-7, atol=1e-7)",
        "ex_sp = spla.expm_multiply(0.5 * N, arr('v16'))",
        "assert np.allclose(arr('expmv'), ex_sp, rtol=1e-10, atol=1e-10)",
        "# Bidirectional Rune -> SciPy",
        "M_mtx = sio.mmread(kv['rune_mtx']).toarray()",
        "M_hb = sio.hb_read(kv['rune_hb']).toarray()",
        "assert np.allclose(M_hb, np.abs(M_mtx), rtol=1e-12, atol=1e-12)",
        "for fmt_key in ['rune_csr_npz', 'rune_csc_npz', 'rune_coo_npz', 'rune_bsr_npz', 'rune_dia_npz']:",
        "    M_npz = sp.load_npz(kv[fmt_key]).toarray()",
        "    assert np.allclose(M_npz, M_mtx, rtol=1e-12, atol=1e-12), f'mismatch {fmt_key}'",
        "# Bidirectional SciPy -> Rune",
        "sio.mmwrite(kv['py_mtx'], sp.csr_matrix(M_mtx))",
        "sio.hb_write(kv['py_hb'], sp.csc_matrix(np.abs(M_mtx)))",
        "sp.save_npz(kv['py_csr_npz'], sp.csr_matrix(M_mtx))",
        "sp.save_npz(kv['py_csc_npz'], sp.csc_matrix(M_mtx))",
        "sp.save_npz(kv['py_coo_npz'], sp.coo_matrix(M_mtx))",
        "sp.save_npz(kv['py_bsr_npz'], sp.bsr_matrix(M_mtx, blocksize=(2, 2)))",
        "sp.save_npz(kv['py_dia_npz'], sp.dia_matrix(M_mtx))",
        "print('SCIPY_EIGEN_IO_OK eigsh/shift-invert/eigs/svds/expm_multiply + bidirectional mtx/hb/npz')"
      ]
      val (pyOk, pyMsg) = runPythonScript (c, "case8_scipy", pyData, pyScript)
    in
      if not pyOk then (false, pyMsg)
      else
        let
          val refDense = SM.toTensor aBlock
          val refPosHb = SM.toTensor aPosHb
          val (_, rMtx) = MTX.readFile SE.defaultLimits {expandSymmetry = true} pyMtx
          val {mat = rHb, ...} = HB.readFile SE.defaultLimits {expandSymmetry = true} pyHb
          val rCsr = NPZ.readFile SE.defaultLimits pyCsrNpz
          val rCsc = NPZ.readFile SE.defaultLimits pyCscNpz
          val rCoo = NPZ.readFile SE.defaultLimits pyCooNpz
          val rBsr = NPZ.readFile SE.defaultLimits pyBsrNpz
          val rDia = NPZ.readFile SE.defaultLimits pyDiaNpz
          fun errD (refT, dyn) = frobResidual (SM.toTensor (DS.unpackExn TD.f64 dyn), refT)
          val eMtx = errD (refDense, rMtx)
          val eHb = errD (refPosHb, rHb)
          val eCsr = errD (refDense, rCsr)
          val eCsc = errD (refDense, rCsc)
          val eCoo = errD (refDense, rCoo)
          val eBsr = errD (refDense, rBsr)
          val eDia = errD (refDense, rDia)
          val rtOk =
            eMtx < 1.0e~12 andalso eHb < 1.0e~12 andalso eCsr < 1.0e~12
            andalso eCsc < 1.0e~12 andalso eCoo < 1.0e~12 andalso eBsr < 1.0e~12 andalso eDia < 1.0e~12
        in
          (rtOk, if rtOk then pyMsg
                 else "SciPy -> Rune decode mismatch: mtx=" ^ fmtReal eMtx
                      ^ " hb=" ^ fmtReal eHb ^ " csr=" ^ fmtReal eCsr
                      ^ " csc=" ^ fmtReal eCsc ^ " coo=" ^ fmtReal eCoo
                      ^ " bsr=" ^ fmtReal eBsr ^ " dia=" ^ fmtReal eDia)
        end
    end

  (* ---- Case 9: Oracle 2 -- R Matrix 1.6.5 (SuiteSparse CHOLMOD/CXSparse/AMD/COLAMD/SPQR) ---- *)

  fun case9RMatrix (c : ctx) () : bool * string =
    let
      val aSpd = makePoisson2d (6, 6) (* 36x36 SPD *)
      val b36 = makeRhsVec 36
      val w36 = T.fromVector TD.f64 ([36], Vector.tabulate (36, fn i => 0.15 * Math.sin (Real.fromInt (i + 1))))

      val cholOpts : SC.options = {
        ordering = SO.Amd, supernodal = false, relaxMerge = 4, refineSteps = 1, limits = SE.defaultLimits
      }
      val sym = SC.analyze cholOpts aSpd
      val fac = SC.factorize (sym, aSpd)
      val xChol = SC.solveVec (fac, b36)
      val facUp = SC.cholUpdate (fac, w36)
      val xUp = SC.solveVec (facUp, b36)
      val facDn = SC.cholDowndate (facUp, w36)
      val xDn = SC.solveVec (facDn, b36)
      val nnzRuneAmd = SC.nnzFactor fac

      (* Sparse QR on rectangular 14x8 *)
      val aRect = SM.fromTriplets TD.f64 {rows = 14, cols = 8, entries =
        List.concat (List.tabulate (8, fn j => [
          (j, j, 3.0 + 0.2 * Real.fromInt j),
          ((j + 4) mod 14, j, ~0.9),
          ((j + 8) mod 14, (j + 1) mod 8, 0.45)
        ]))}
      val bRect = makeRhsVec 14
      val xQr = SQ.solveLeastSquares SQ.defaultOptions (aRect, bRect)
      val rQrNorm = f64Norm2 (T.sub (SM.matVec (aRect, xQr), bRect))

      (* COLAMD fill count comparison *)
      val symQrCol = SO.symbolicQr SO.Colamd aRect
      val nnzRRune = #nnzR symQrCol

      val spdMtx = joinPath (#workDir c, "r_spd.mtx")
      val rectMtx = joinPath (#workDir c, "r_rect.mtx")
      val rWriteMtx = joinPath (#workDir c, "r_written.mtx")
      val () = MTX.writeFile {symmetry = MTX.Symmetric, comments = ["r oracle"]} (spdMtx, DS.pack aSpd)
      val () = MTX.writeFile {symmetry = MTX.General, comments = []} (rectMtx, DS.pack aRect)

      val rData = [
        "spd_mtx|" ^ spdMtx,
        "rect_mtx|" ^ rectMtx,
        "r_written|" ^ rWriteMtx,
        "b36|" ^ fmtRealList (T.toList b36),
        "w36|" ^ fmtRealList (T.toList w36),
        "xchol|" ^ fmtRealList (T.toList xChol),
        "xup|" ^ fmtRealList (T.toList xUp),
        "xdn|" ^ fmtRealList (T.toList xDn),
        "nnz_l_rune|" ^ fmtInt nnzRuneAmd,
        "brect|" ^ fmtRealList (T.toList bRect),
        "xqr|" ^ fmtRealList (T.toList xQr),
        "rqr_norm|" ^ fmtReal rQrNorm,
        "nnz_r_rune|" ^ fmtInt nnzRRune
      ]
      val rScript = [
        "library(Matrix)",
        "args <- commandArgs(trailingOnly=TRUE)",
        "lines <- readLines(args[1])",
        "kv <- list()",
        "for (ln in lines) { p <- strsplit(ln, '|', fixed=TRUE)[[1]]; kv[[p[1]]] <- paste(p[-1], collapse='|') }",
        "numv <- function(k) as.numeric(strsplit(trimws(kv[[k]]), '[[:space:]]+')[[1]])",
        "A <- forceSymmetric(as(readMM(kv$spd_mtx), 'CsparseMatrix'))",
        "b <- numv('b36')",
        "w <- Matrix(numv('w36'), nrow=length(b), ncol=1, sparse=TRUE)",
        "ch <- Cholesky(A, perm=TRUE, LDL=FALSE, super=FALSE)",
        "x_r <- as.numeric(solve(ch, b))",
        "stopifnot(max(abs(x_r - numv('xchol'))) < 1e-10)",
        "ch_up <- updown('+', w, ch)",
        "x_up_r <- as.numeric(solve(ch_up, b))",
        "stopifnot(max(abs(x_up_r - numv('xup'))) < 1e-10)",
        "ch_dn <- updown('-', w, ch_up)",
        "x_dn_r <- as.numeric(solve(ch_dn, b))",
        "stopifnot(max(abs(x_dn_r - numv('xdn'))) < 1e-10)",
        "nnz_l_r <- length(ch@x)",
        "nnz_l_rune <- as.integer(kv$nnz_l_rune)",
        "stopifnot(nnz_l_rune <= ceiling(nnz_l_r * 1.25) + 10)",
        "B <- as(readMM(kv$rect_mtx), 'CsparseMatrix')",
        "brect <- numv('brect')",
        "qf <- qr(B)",
        "xqr_r <- as.numeric(qr.coef(qf, brect))",
        "stopifnot(max(abs(xqr_r - numv('xqr'))) < 1e-10)",
        "res_r <- sqrt(sum((as.numeric(B %*% xqr_r) - brect)^2))",
        "stopifnot(abs(res_r - as.numeric(kv$rqr_norm)) < 1e-10)",
        "writeMM(B, kv$r_written)",
        "cat('R_MATRIX_OK Cholesky/updown/qr/readMM-writeMM nnzL_rune=', nnz_l_rune, ' nnzL_cholmod=', nnz_l_r, '\\n', sep='')"
      ]
      val (rOk, rMsg) = runRScript (c, "case9_r", rData, rScript)
    in
      if not rOk then (false, rMsg)
      else
        let
          val (_, rMatRt) = MTX.readFile SE.defaultLimits {expandSymmetry = false} rWriteMtx
          val rtOk = frobResidual (SM.toTensor (DS.unpackExn TD.f64 rMatRt), SM.toTensor aRect) < 1.0e~12
        in
          (rtOk, if rtOk then rMsg else "R writeMM -> Rune SparseMtx.readFile mismatch")
        end
    end

  (* ---- Case 10: Oracle 3 -- SymPy 1.12 + PARI/GP Exact Algebra ---- *)

  fun case10SympyPariExact (c : ctx) () : bool * string =
    let
      (* 1. Rational 4x4 invertible system & 4x6 rank-3 system *)
      val aQ = SM.fromTriplets TD.rational {rows = 4, cols = 4, entries = [
        (0, 0, R.make (2, 3)), (0, 1, R.make (1, 1)), (0, 3, R.make (~1, 2)),
        (1, 0, R.make (1, 4)), (1, 1, R.make (3, 1)), (1, 2, R.make (~1, 1)),
        (2, 1, R.make (2, 1)), (2, 2, R.make (5, 2)), (2, 3, R.make (1, 3)),
        (3, 0, R.make (1, 1)), (3, 2, R.make (~2, 1)), (3, 3, R.make (4, 1))
      ]}
      val bQ = T.fromList TD.rational ([4], [R.make (1, 1), R.make (~2, 5), R.make (3, 2), R.make (7, 1)])
      val detQ = SX.det aQ
      val xDix = SX.dixonSolve (aQ, bQ)
      val xMark = SX.solve (aQ, bQ)

      val rQ = SM.fromTriplets TD.rational {rows = 4, cols = 6, entries = [
        (0, 0, R.make (1, 2)), (0, 1, R.make (1, 1)), (0, 4, R.make (~2, 1)),
        (1, 1, R.make (3, 1)), (1, 2, R.make (~1, 2)), (1, 5, R.make (4, 1)),
        (2, 0, R.make (1, 2)), (2, 1, R.make (4, 1)), (2, 2, R.make (~1, 2)), (2, 4, R.make (~2, 1)), (2, 5, R.make (4, 1)),
        (3, 2, R.make (2, 1)), (3, 3, R.make (5, 1)), (3, 5, R.make (~1, 1))
      ]}
      val rkQ = SX.rank rQ
      val nullQ = SX.nullspace rQ

      (* 2. GF(p) p=1009 and GF(2) *)
      val p = IntInf.fromInt 1009
      val gfP = SX.primeField p
      fun fp k = IntInf.mod (IntInf.fromInt k, p)
      val aP = SM.fromTriplets gfP {rows = 4, cols = 6, entries = [
        (0, 0, fp 1), (0, 1, fp 2), (0, 4, fp 5),
        (1, 1, fp 3), (1, 2, fp 4), (1, 5, fp 7),
        (2, 0, fp 1), (2, 1, fp 5), (2, 2, fp 4), (2, 4, fp 5), (2, 5, fp 7),
        (3, 3, fp 9), (3, 5, fp 11)
      ]}
      val rkP = SX.rank aP
      val nsP = SX.nullspace aP
      val bwNsP = SX.blockWiedemannNullspace {blockSize = 2, maxBasis = 4, seed = 0w21} aP

      val a2 = SM.fromTriplets SX.gf2 {rows = 4, cols = 6, entries = [
        (0, 0, true), (0, 1, true), (0, 4, true),
        (1, 1, true), (1, 2, true), (1, 5, true),
        (2, 0, true), (2, 2, true), (2, 4, true), (2, 5, true),
        (3, 3, true), (3, 5, true)
      ]}
      val rk2 = SX.rank a2
      val ns2 = SX.nullspace a2

      fun fmtQ q = tildeToMinus (R.toString q)

      val pyData = [
        "det_q|" ^ fmtQ detQ,
        "xdix|" ^ String.concatWith " " (List.map fmtQ (T.toList xDix)),
        "xmark|" ^ String.concatWith " " (List.map fmtQ (T.toList xMark)),
        "rk_q|" ^ fmtInt rkQ,
        "null_q|" ^ fmtInt (List.length nullQ),
        "rk_p|" ^ fmtInt rkP,
        "null_p|" ^ fmtInt (List.length nsP),
        "bw_p|" ^ fmtInt (List.length bwNsP),
        "rk_2|" ^ fmtInt rk2,
        "null_2|" ^ fmtInt (List.length ns2)
      ]
      val pyScript = [
        "import sys, sympy as sp",
        "from sympy.polys.matrices import DomainMatrix",
        "kv = dict(ln.strip().split('|', 1) for ln in open(sys.argv[1]))",
        "A = sp.SparseMatrix(4, 4, {",
        "  (0,0): sp.Rational(2,3), (0,1): 1, (0,3): sp.Rational(-1,2),",
        "  (1,0): sp.Rational(1,4), (1,1): 3, (1,2): -1,",
        "  (2,1): 2, (2,2): sp.Rational(5,2), (2,3): sp.Rational(1,3),",
        "  (3,0): 1, (3,2): -2, (3,3): 4",
        "})",
        "b = sp.Matrix([1, sp.Rational(-2,5), sp.Rational(3,2), 7])",
        "assert A.det() == sp.Rational(kv['det_q'])",
        "x_ref = list(A.LUsolve(b))",
        "assert [sp.Rational(s) for s in kv['xdix'].split()] == x_ref",
        "assert [sp.Rational(s) for s in kv['xmark'].split()] == x_ref",
        "R_q = sp.SparseMatrix(4, 6, {",
        "  (0,0): sp.Rational(1,2), (0,1): 1, (0,4): -2,",
        "  (1,1): 3, (1,2): sp.Rational(-1,2), (1,5): 4,",
        "  (2,0): sp.Rational(1,2), (2,1): 4, (2,2): sp.Rational(-1,2), (2,4): -2, (2,5): 4,",
        "  (3,2): 2, (3,3): 5, (3,5): -1",
        "})",
        "assert R_q.rank() == int(kv['rk_q'])",
        "assert len(R_q.nullspace()) == int(kv['null_q'])",
        "F1009 = sp.GF(1009)",
        "dm_p = DomainMatrix({0:{0:F1009(1),1:F1009(2),4:F1009(5)}, 1:{1:F1009(3),2:F1009(4),5:F1009(7)}, 2:{0:F1009(1),1:F1009(5),2:F1009(4),4:F1009(5),5:F1009(7)}, 3:{3:F1009(9),5:F1009(11)}}, (4,6), F1009)",
        "assert dm_p.nullspace().shape[0] == int(kv['null_p'])",
        "assert 6 - dm_p.nullspace().shape[0] == int(kv['rk_p'])",
        "assert int(kv['bw_p']) >= 1",
        "F2 = sp.GF(2)",
        "dm_2 = DomainMatrix({0:{0:F2(1),1:F2(1),4:F2(1)}, 1:{1:F2(1),2:F2(1),5:F2(1)}, 2:{0:F2(1),2:F2(1),4:F2(1),5:F2(1)}, 3:{3:F2(1),5:F2(1)}}, (4,6), F2)",
        "assert dm_2.nullspace().shape[0] == int(kv['null_2'])",
        "assert 6 - dm_2.nullspace().shape[0] == int(kv['rk_2'])",
        "print('SYMPY_OK')"
      ]
      val (spOk, spMsg) = runPythonScript (c, "case10_sympy", pyData, pyScript)

      val gpLines = [
        "A = [2/3, 1, 0, -1/2; 1/4, 3, -1, 0; 0, 2, 5/2, 1/3; 1, 0, -2, 4];",
        "b = [1, -2/5, 3/2, 7]~;",
        "print(\"DET|\", matdet(A));",
        "x = matsolve(A, b);",
        "print(\"SOL|\", x[1], \" \", x[2], \" \", x[3], \" \", x[4]);",
        "Rq = [1/2, 1, 0, 0, -2, 0; 0, 3, -1/2, 0, 0, 4; 1/2, 4, -1/2, 0, -2, 4; 0, 0, 2, 5, 0, -1];",
        "print(\"RKQ|\", matrank(Rq), \"|\", matsize(matker(Rq))[2]);",
        "Mp = [1,2,0,0,5,0; 0,3,4,0,0,7; 1,5,4,0,5,7; 0,0,0,9,0,11];",
        "print(\"RKP|\", matrank(Mod(Mp, 1009)), \"|\", matsize(matker(Mod(Mp, 1009)))[2]);",
        "M2 = [1,1,0,0,1,0; 0,1,1,0,0,1; 1,0,1,0,1,1; 0,0,0,1,0,1];",
        "print(\"RK2|\", matrank(Mod(M2, 2)), \"|\", matsize(matker(Mod(M2, 2)))[2]);"
      ]
      val (gpOk, gpOut) = runGpScript (c, "case10_gp", gpLines)
    in
      if not spOk then (false, spMsg)
      else if not gpOk then (false, gpOut)
      else
        let
          val kvs = parseKvLines gpOut
          val gpDet = parseRationalStr (lookupKv (kvs, "DET"))
          val gpSol = List.map parseRationalStr (tokenizeWords (lookupKv (kvs, "SOL")))
          val rkqParts = String.fields (fn ch => ch = #"|") (lookupKv (kvs, "RKQ"))
          val rkpParts = String.fields (fn ch => ch = #"|") (lookupKv (kvs, "RKP"))
          val rk2Parts = String.fields (fn ch => ch = #"|") (lookupKv (kvs, "RK2"))
          val ok =
            gpDet = detQ
            andalso ListPair.all (fn (x, y) => x = y) (gpSol, T.toList xDix)
            andalso rkqParts = [Int.toString rkQ, Int.toString (List.length nullQ)]
            andalso rkpParts = [Int.toString rkP, Int.toString (List.length nsP)]
            andalso rk2Parts = [Int.toString rk2, Int.toString (List.length ns2)]
        in
          (ok, if ok then "SymPy 1.12 + PARI/GP Q(det/dixon/rank/null) & GF(1009)/GF(2) exact parity"
               else "PARI/GP mismatch: " ^ gpOut)
        end
    end

  (* ---- CLI Entry Point ---- *)

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external sparseconf [OPTIONS]\n",
      "  --no-oracle        Run offline KATs & mathematical certificates only\n",
      "  --require-oracles  Fail if any external oracle check is skipped\n",
      "  --oracle-check     Alias for --require-oracles\n",
      "  --only NAME        Run only the named check group (or prefix)\n",
      "  --filter SUBSTR    Run only check groups matching SUBSTR\n",
      "  --keep             Preserve temporary working directories\n",
      "  --list             List available check groups\n",
      "  --max-print N      Cap failure details printed (default 30)\n",
      "  -v, --verbose      Print verbose diagnostics\n",
      "  -h, --help         Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val strictRef = ref false
      val keepRef = ref false
      val onlyRef = ref (NONE : string option)
      val helpRef = ref false
      val hasMaxFlag =
        List.exists (fn a =>
          a = "--max-print" orelse a = "--max-errors"
          orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMaxFlag then #maxPrint opts else 30)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--no-oracle" :: r) = (oracleRef := false; strictRef := false; parse r)
        | parse ("--require-oracles" :: r) = (oracleRef := true; strictRef := true; parse r)
        | parse ("--oracle-check" :: r) = (oracleRef := true; strictRef := true; parse r)
        | parse ("--keep" :: r) = (keepRef := true; parse r)
        | parse ("--all" :: r) = parse r
        | parse ("--only" :: g :: r) = (onlyRef := SOME g; parse r)
        | parse (a :: r) =
            if String.isPrefix "--only=" a then
              (onlyRef := SOME (String.extract (a, String.size "--only=", NONE)); parse r)
            else parse r
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val () =
            case !onlyRef of
              SOME nm =>
                if not (List.exists (fn x => x = nm orelse String.isPrefix (nm ^ "/") x) allCaseNames) then
                  (print ("FAIL sparseconf: unknown case '" ^ nm ^ "'\n");
                   Posix.Process.exit 0w1)
                else ()
            | NONE => ()
          val shouldFail =
            withWorkDir (!keepRef) "sparseconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "sparseconf", maxPrint = !maxPrintRef}
                val skipN = ref 0
                val totalN = ref 0
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  strictOracle = !strictRef,
                  keep = !keepRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  skipN = skipN,
                  totalN = totalN
                }

                fun maybeOffline (nm, f) =
                  if wantCheck (c, nm) then runOfflineCase (c, nm, f) else ()
                fun maybeOracle (nm, reqs, f) =
                  if wantCheck (c, nm) then runOracleCase (c, nm, reqs, f) else ()

                val () = maybeOffline ("offline/formats-spgemm-spmm-kron-onenormest", case1OfflineFormats)
                val () = maybeOffline ("offline/direct-solvers-backward-error", case2OfflineDirect)
                val () = maybeOffline ("offline/krylov-amg-mesh-independence", case3OfflineKrylovAmg)
                val () = maybeOffline ("offline/eigen-svds-expmv", case4OfflineEigenExpmv)
                val () = maybeOffline ("offline/exact-algebra", case5OfflineExact)
                val () = maybeOffline ("offline/tensor-csf-io-roundtrip", case6OfflineTensorIo workDir)

                val () = maybeOracle ("oracle1/scipy-ops-order-solvers",
                  [("numpy+scipy", #numpyScipy orcs)], case7SciPyOpsOrderSolvers c)
                val () = maybeOracle ("oracle1/scipy-eigen-expmv-io",
                  [("numpy+scipy", #numpyScipy orcs)], case8SciPyEigenIo c)
                val () = maybeOracle ("oracle2/r-matrix-suitesparse",
                  [("R Matrix", #rMatrix orcs)], case9RMatrix c)
                val () = maybeOracle ("oracle3/sympy-pari-exact",
                  [("sympy+pari", #sympyPari orcs)], case10SympyPariExact c)

                val () =
                  if !strictRef andalso !skipN > 0 then
                    ConfHarness.recordFail (tally, "strict-oracle", "skipped checks under --require-oracles")
                  else ()
                val () =
                  if !totalN = 0 then
                    ConfHarness.recordFail (tally, "sparseconf", "no checks ran")
                  else ()

                val st = ConfHarness.finish tally
              in
                not (OS.Process.isSuccess st)
              end)
        in
          if shouldFail then Posix.Process.exit 0w1 else ()
        end
    end
end
