(* Standalone Rune-only example: Large Sparse Network & Resource-Allocation LP
   Across Matrix-Free `OptPdlp`, `OptLp.Sifting`/`DualSimplex`, and Exact
   `GraphFlowInt.minCostFlow` via `OptDispatch`:
     - Part 1: 8-source x 12-destination capacitated sparse distribution
       network LP (20 flow balance rows, 96 arc variables, 192 nonzeros) solved
       by matrix-free PDLP (`OptPdlp.solveLp` + warm-started `solveFromStart`),
       Glop `OptLp.Sifting` & `OptLp.DualSimplex`, `OptDispatch` (`BackendGlop`,
       `BackendPdlp`, `BackendMinCostFlow`, `BackendAuto`), and direct exact
       `GraphFlowInt.minCostFlow`
     - Independent verification of primal feasibility, dual KKT stationarity
       `||c - A^T y - z||_inf`, primal-dual duality gap, exact integer flow
       conservation, and complementary slackness over integer node potentials
     - Part 2: Wide sparse resource-allocation LP (12 resource rows, 144
       variables, non-network) comparing `OptLp.Sifting`, `OptLp.DualSimplex`,
       and `OptPdlp.solveLp`
     - CPLEX `.lp`, `.sol`, and OR-Tools binary `MPModelProto` (`.pb`) export
       and reload round-trips via `OptIo`
     - Optional `--out DIR` (or `--out=DIR`) writes `network_lp.lp`,
       `network_lp.sol`, `network_lp.pb`, `results.json`, and `report.md`. *)
structure PdlpLargeLpExample =
struct
  val ii = IntInf.fromInt
  val z0 = ii 0
  val inf = Real.posInf
  val ninf = Real.negInf

  val nSrc = 8
  val nDst = 12
  val nArcs = nSrc * nDst
  val nNodes = nSrc + nDst
  val arcCap = 15

  val supplies : int vector = Vector.fromList [24, 30, 18, 28, 22, 26, 20, 32]
  val demands : int vector = Vector.fromList [14, 18, 15, 20, 16, 17, 19, 13, 21, 15, 14, 18]

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("pdlp_large_lp failed: " ^ msg)

  fun fmtIntInf (n : IntInf.int) : string =
    String.translate (fn #"~" => "-" | c => str c) (IntInf.toString n)

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun fmtSci (prec : int) (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME prec)) x
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  fun arcUnitCost (i : int, j : int) : int =
    ((i * 11 + j * 7 + i * j * 5) mod 29) + 3

  (* ---- Independent KKT & Primal Feasibility Diagnostics ---- *)

  fun primalViolation (prob : OptLp.problem, x : RealVector.vector) : real =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val ax = SparseMat.matVecReal (#a prob, x)
      fun rowLoop (i, mx) =
        if i >= m then mx
        else
          let
            val v = RealVector.sub (ax, i)
            val lo = RealVector.sub (#rowLower prob, i)
            val hi = RealVector.sub (#rowUpper prob, i)
            val d1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val d2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in
            rowLoop (i + 1, Real.max (mx, Real.max (d1, d2)))
          end
      fun colLoop (j, mx) =
        if j >= n then mx
        else
          let
            val v = RealVector.sub (x, j)
            val lo = RealVector.sub (#colLower prob, j)
            val hi = RealVector.sub (#colUpper prob, j)
            val d1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val d2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in
            colLoop (j + 1, Real.max (mx, Real.max (d1, d2)))
          end
    in
      colLoop (0, rowLoop (0, 0.0))
    end

  fun kktStationarity (prob : OptLp.problem,
                       y : RealVector.vector,
                       rc : RealVector.vector) : real =
    let
      val (_, n) = SparseMat.shape (#a prob)
      val aty = SparseMat.matVecTReal (#a prob, y)
      fun loop (j, mx) =
        if j >= n then mx
        else
          let
            val err = Real.abs (RealVector.sub (#c prob, j)
                                - RealVector.sub (aty, j)
                                - RealVector.sub (rc, j))
          in
            loop (j + 1, Real.max (mx, err))
          end
    in
      loop (0, 0.0)
    end

  fun verifyMcfSolution (arcs : GraphFlowInt.mcf_arc vector,
                         supplyVec : IntInf.int vector,
                         res : GraphFlowInt.mcf_result) : bool =
    let
      val m = Vector.length arcs
      val flows = #arcFlows res
      val pi = #potentials res
      val net = Array.array (nNodes, z0)
      val costAcc = ref z0
      val ok = ref true
      fun scan e =
        if e >= m then ()
        else
          let
            val {src, dst, capacity, unitCost} = Vector.sub (arcs, e)
            val f = Vector.sub (flows, e)
            val rc = IntInf.- (IntInf.+ (unitCost, Vector.sub (pi, src)), Vector.sub (pi, dst))
          in
            if IntInf.< (f, z0) orelse IntInf.> (f, capacity) then ok := false else ();
            if IntInf.< (f, capacity) andalso IntInf.< (rc, z0) then ok := false else ();
            if IntInf.> (f, z0) andalso IntInf.> (rc, z0) then ok := false else ();
            costAcc := IntInf.+ (!costAcc, IntInf.* (unitCost, f));
            Array.update (net, src, IntInf.+ (Array.sub (net, src), f));
            Array.update (net, dst, IntInf.- (Array.sub (net, dst), f));
            scan (e + 1)
          end
      val () = scan 0
      fun checkBal u =
        if u >= nNodes then true
        else Array.sub (net, u) = Vector.sub (supplyVec, u) andalso checkBal (u + 1)
    in
      !ok andalso !costAcc = #totalCost res andalso checkBal 0
    end

  (* ---- Build Part 1: 8x12 Capacitated Distribution Network LP ---- *)

  fun buildNetworkProblem ()
      : OptLp.problem * OptModel.t * GraphFlowInt.mcf_arc vector * IntInf.int vector =
    let
      val cVec = RealVector.tabulate (nArcs, fn k =>
        Real.fromInt (arcUnitCost (k div nDst, k mod nDst)))
      val trips =
        let
          fun lp (k, acc) =
            if k >= nArcs then acc
            else
              let
                val i = k div nDst
                val j = k mod nDst
              in
                lp (k + 1, (i, k, 1.0) :: (nSrc + j, k, ~1.0) :: acc)
              end
        in lp (0, []) end
      val rhs = RealVector.tabulate (nNodes, fn r =>
        if r < nSrc then Real.fromInt (Vector.sub (supplies, r))
        else ~ (Real.fromInt (Vector.sub (demands, r - nSrc))))
      val lpProb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = cVec,
        objOffset = 0.0,
        a = SparseMat.fromTriplets TensorDtype.f64 {rows = nNodes, cols = nArcs, entries = trips},
        rowLower = rhs,
        rowUpper = rhs,
        colLower = RealVector.tabulate (nArcs, fn _ => 0.0),
        colUpper = RealVector.tabulate (nArcs, fn _ => Real.fromInt arcCap)
      }

      val varNames = List.tabulate (nArcs, fn k =>
        "x_" ^ Int.toString (k div nDst) ^ "_" ^ Int.toString (k mod nDst))
      val m0 = OptModel.setSense (OptLp.Minimize, OptModel.withName ("dist_network_8x12", OptModel.empty ()))
      val m1 = OptModel.addVars {
        count = nArcs,
        names = SOME varNames,
        lower = 0.0,
        upper = Real.fromInt arcCap,
        kind = OptModel.Continuous
      } m0
      val m2 = OptModel.setLinObj {coeffs = cVec, offset = 0.0} m1

      fun addSrcCons (i, mC) =
        if i >= nSrc then mC
        else
          let
            val sVal = Real.fromInt (Vector.sub (supplies, i))
            val coeffs = List.tabulate (nDst, fn j => (i * nDst + j, 1.0))
          in
            addSrcCons (i + 1, OptModel.addLinCon {
              name = "SRC_" ^ Int.toString i,
              coeffs = coeffs,
              lower = sVal,
              upper = sVal
            } mC)
          end

      fun addDstCons (j, mC) =
        if j >= nDst then mC
        else
          let
            val dVal = ~ (Real.fromInt (Vector.sub (demands, j)))
            val coeffs = List.tabulate (nSrc, fn i => (i * nDst + j, ~1.0))
          in
            addDstCons (j + 1, OptModel.addLinCon {
              name = "DST_" ^ Int.toString j,
              coeffs = coeffs,
              lower = dVal,
              upper = dVal
            } mC)
          end

      val model = addDstCons (0, addSrcCons (0, m2))

      val mcfArcs = Vector.tabulate (nArcs, fn k =>
        let
          val i = k div nDst
          val j = k mod nDst
        in
          {src = i, dst = nSrc + j, capacity = ii arcCap, unitCost = ii (arcUnitCost (i, j))}
        end)
      val mcfSupply = Vector.tabulate (nNodes, fn r =>
        if r < nSrc then ii (Vector.sub (supplies, r))
        else ii (~ (Vector.sub (demands, r - nSrc))))
    in
      (lpProb, model, mcfArcs, mcfSupply)
    end

  (* ---- Build Part 2: Wide Sparse Non-Network Resource Allocation LP (12 x 144) ---- *)

  fun buildWideResourceLp () : OptLp.problem * OptModel.t =
    let
      val mRows = 12
      val nCols = 144
      val trips =
        let
          fun lp (j, acc) =
            if j >= nCols then acc
            else
              let
                val r1 = (j * 5 + 1) mod mRows
                val r2 = (j * 7 + 4) mod mRows
                val r3 = (j * 11 + 7) mod mRows
                val v1 = 0.6 + Real.fromInt ((j * 3 + 1) mod 7) * 0.25
                val v2 = 0.4 + Real.fromInt ((j * 5 + 2) mod 6) * 0.20
                val v3 = 0.3 + Real.fromInt ((j * 9 + 3) mod 5) * 0.15
                val a1 = (r1, j, v1) :: acc
                val a2 = if r2 <> r1 then (r2, j, v2) :: a1 else a1
                val a3 = if r3 <> r1 andalso r3 <> r2 then (r3, j, v3) :: a2 else a2
              in
                lp (j + 1, a3)
              end
        in lp (0, []) end
      val cVec = RealVector.tabulate (nCols, fn j =>
        2.0 + Real.fromInt ((j * 17 + 9) mod 31) * 0.35)
      val rowLo = RealVector.tabulate (mRows, fn i => if i mod 4 = 0 then 3.0 else ninf)
      val rowHi = RealVector.tabulate (mRows, fn i => 24.0 + Real.fromInt (i * 3))
      val colLo = RealVector.tabulate (nCols, fn _ => 0.0)
      val colHi = RealVector.tabulate (nCols, fn j => 2.5 + Real.fromInt (j mod 4) * 0.5)
      val lpProb : OptLp.problem = {
        sense = OptLp.Maximize,
        c = cVec,
        objOffset = 0.0,
        a = SparseMat.fromTriplets TensorDtype.f64 {rows = mRows, cols = nCols, entries = trips},
        rowLower = rowLo,
        rowUpper = rowHi,
        colLower = colLo,
        colUpper = colHi
      }

      val rowLists = Array.array (mRows, [] : (int * real) list)
      val () = List.app (fn (r, c, v) =>
        Array.update (rowLists, r, (c, v) :: Array.sub (rowLists, r))) trips
      val m0 = OptModel.setSense (OptLp.Maximize, OptModel.withName ("wide_resource_12x144", OptModel.empty ()))
      val m1 = OptModel.addVars {
        count = nCols,
        names = NONE,
        lower = 0.0,
        upper = 4.0,
        kind = OptModel.Continuous
      } m0
      val m2 = OptModel.setAllBounds {lower = colLo, upper = colHi} m1
      val m3 = OptModel.setLinObj {coeffs = cVec, offset = 0.0} m2
      fun addRows (i, mC) =
        if i >= mRows then mC
        else
          addRows (i + 1, OptModel.addLinCon {
            name = "RES_" ^ Int.toString i,
            coeffs = List.rev (Array.sub (rowLists, i)),
            lower = RealVector.sub (rowLo, i),
            upper = RealVector.sub (rowHi, i)
          } mC)
    in
      (lpProb, addRows (0, m3))
    end

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun dispatchOpts (b : OptDispatch.backend) : OptDispatch.options =
    let val d = OptDispatch.defaultOptions
    in {
      backend = b,
      limits = OptLimits.default,
      cpLimits = #cpLimits d,
      maxTimeSteps = #maxTimeSteps d,
      maxConflicts = #maxConflicts d,
      scaleFactor = #scaleFactor d,
      enableNetworkDetection = true,
      callback = NONE
    } end

  fun lpOpts (m : OptLp.method, pre : bool) : OptLp.options = {
    method = m,
    presolve = pre,
    scale = true,
    crossover = false,
    tolFeas = 1.0e~9,
    tolOpt = 1.0e~9,
    tolGap = 1.0e~9,
    maxIter = 5000,
    refactorFreq = 40,
    limits = OptLimits.default
  }

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Sparse 8x12 Network LP: PDLP vs Sifting vs DualSimplex vs MCF   *)
      (* ================================================================== *)
      val (netLp, netModel, mcfArcs, mcfSupply) = buildNetworkProblem ()

      val () = need (OptDispatch.isNetworkFlowLp netModel,
                     "8x12 distribution LP should be recognized as network flow")
      val () = need (OptDispatch.selectBackend netModel = OptDispatch.BackendMinCostFlow,
                     "OptDispatch.selectBackend should choose BackendMinCostFlow")

      (* Matrix-free PDLP (cold start + warm-start verification) *)
      val pdlpOpts = OptPdlp.defaultOptions
      val solPdlp = OptPdlp.solveLp pdlpOpts netLp
      val pdlpProb : OptPdlp.problem = {
        sense = #sense netLp,
        q = NONE,
        c = #c netLp,
        objOffset = #objOffset netLp,
        a = #a netLp,
        rowLower = #rowLower netLp,
        rowUpper = #rowUpper netLp,
        colLower = #colLower netLp,
        colUpper = #colUpper netLp
      }
      val solPdlpWarm = OptPdlp.solveFromStart pdlpOpts {x0 = #x solPdlp, y0 = #y solPdlp} pdlpProb

      (* Glop Sifting & DualSimplex *)
      val solSift = OptLp.solve (lpOpts (OptLp.Sifting, false)) netLp
      val solDual = OptLp.solve (lpOpts (OptLp.DualSimplex, true)) netLp

      (* Exact IntInf Goldberg-Tarjan cost-scaling Min-Cost Flow *)
      val solMcf = GraphFlowInt.minCostFlow GraphLimits.default {
        nodeCount = nNodes,
        arcs = mcfArcs,
        supply = mcfSupply,
        allowMaxFlow = false
      }

      (* OptDispatch multi-backend cross-solve *)
      val dispGlop = OptDispatch.solve (dispatchOpts OptDispatch.BackendGlop) netModel
      val dispPdlp = OptDispatch.solve (dispatchOpts OptDispatch.BackendPdlp) netModel
      val dispMcf = OptDispatch.solve (dispatchOpts OptDispatch.BackendMinCostFlow) netModel
      val dispAuto = OptDispatch.solve OptDispatch.defaultOptions netModel

      val exactObj = Real.fromLargeInt (IntInf.toLarge (#totalCost solMcf))
      val pdlpPrimViol = primalViolation (netLp, #x solPdlp)
      val pdlpStatErr = kktStationarity (netLp, #y solPdlp, #reducedCosts solPdlp)
      val siftPrimViol = primalViolation (netLp, #x solSift)
      val siftStatErr = kktStationarity (netLp, #y solSift, #z solSift)

      val () = need (#status solMcf = GraphFlowInt.Optimal,
                     "GraphFlowInt.minCostFlow did not return Optimal")
      val () = need (verifyMcfSolution (mcfArcs, mcfSupply, solMcf),
                     "GraphFlowInt flow conservation or complementary slackness failed")
      val () = need (#status solPdlp = OptLp.Optimal andalso #status solPdlpWarm = OptLp.Optimal,
                     "OptPdlp did not converge to Optimal on 8x12 network LP")
      val () = need (#iterations solPdlpWarm <= #iterations solPdlp,
                     "OptPdlp warm-start should not exceed cold-start iterations")
      val () = need (#status solSift = OptLp.Optimal andalso #status solDual = OptLp.Optimal,
                     "OptLp Sifting or DualSimplex did not return Optimal")
      val () = need (#status dispGlop = OptLp.Optimal
                     andalso #status dispPdlp = OptLp.Optimal
                     andalso #status dispMcf = OptLp.Optimal
                     andalso #status dispAuto = OptLp.Optimal,
                     "OptDispatch backend solve failed")

      val pdlpDiff = Real.abs (#objVal solPdlp - exactObj)
      val siftDiff = Real.abs (#objVal solSift - exactObj)
      val dualDiff = Real.abs (#objVal solDual - exactObj)
      val dispMcfDiff = Real.abs (#objVal dispMcf - exactObj)
      val dispAutoDiff = Real.abs (#objVal dispAuto - exactObj)

      val () = need (pdlpDiff < 1.0e~2 andalso pdlpPrimViol < 1.0e~3 andalso pdlpStatErr < 1.0e~9,
                     "OptPdlp accuracy or KKT residual check failed")
      val () = need (Real.abs (#objVal solPdlp - #dualObjVal solPdlp) < 1.0e~2,
                     "OptPdlp strong duality gap too large")
      val () = need (siftDiff < 1.0e~6 andalso dualDiff < 1.0e~6
                     andalso siftPrimViol < 1.0e~7 andalso siftStatErr < 1.0e~7,
                     "OptLp Sifting / DualSimplex disagreement with exact MCF")
      val () = need (dispMcfDiff < 1.0e~7 andalso dispAutoDiff < 1.0e~7
                     andalso Real.abs (#objVal dispGlop - exactObj) < 1.0e~6
                     andalso Real.abs (#objVal dispPdlp - exactObj) < 1.0e~2,
                     "OptDispatch cross-backend disagreement")

      (* ================================================================== *)
      (* 2. Wide Sparse Non-Network Resource LP (12 x 144)                  *)
      (* ================================================================== *)
      val (wideLp, wideModel) = buildWideResourceLp ()
      val () = need (not (OptDispatch.isNetworkFlowLp wideModel),
                     "wide resource LP should not classify as pure network flow")
      val () = need (OptDispatch.selectBackend wideModel = OptDispatch.BackendGlop,
                     "wide resource LP should auto-select BackendGlop")

      val wideSift = OptLp.solve (lpOpts (OptLp.Sifting, false)) wideLp
      val wideDual = OptLp.solve (lpOpts (OptLp.DualSimplex, true)) wideLp
      val widePdlp = OptPdlp.solveLp pdlpOpts wideLp
      val () = need (#status wideSift = OptLp.Optimal
                     andalso #status wideDual = OptLp.Optimal
                     andalso #status widePdlp = OptLp.Optimal,
                     "wide resource LP backend solve failed")
      val wideSiftVsDual = Real.abs (#objVal wideSift - #objVal wideDual)
      val widePdlpVsDual = Real.abs (#objVal widePdlp - #objVal wideDual)
      val () = need (wideSiftVsDual < 1.0e~6 andalso widePdlpVsDual < 5.0e~2,
                     "wide resource LP cross-backend objective mismatch")

      (* ================================================================== *)
      (* 3. Export .lp, .sol, MPModelProto .pb, results.json & report.md    *)
      (* ================================================================== *)
      val lpText = OptCodec.formatLp netModel
      val mpBytes = OptProto.encodeMpModel netModel
      val varNames = #varNames (OptModel.inspect netModel)
      val solRecord = {
        objVal = SOME (#objVal solDual),
        values = List.tabulate (nArcs, fn k => (Vector.sub (varNames, k), RealVector.sub (#x solDual, k)))
      }

      val (lpRtErr, pbRtErr, lpSz, solSz, pbSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pLp = OS.Path.concat (dir, "network_lp.lp")
            val pSol = OS.Path.concat (dir, "network_lp.sol")
            val pPb = OS.Path.concat (dir, "network_lp.pb")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = OptIo.writeLp {compress = false} (pLp, netModel)
            val lpReload = OptIo.readLp OptLimits.default pLp
            val lpReloadSol = OptDispatch.solve (dispatchOpts OptDispatch.BackendGlop) lpReload
            val lpErr = Real.abs (#objVal lpReloadSol - exactObj)
            val () = need (#status lpReloadSol = OptLp.Optimal andalso lpErr < 1.0e~6,
                           "reloaded .lp objective mismatch")

            val () = OptIo.writeMpModelProto {compress = false} (pPb, netModel)
            val pbReload = OptIo.readMpModelProto OptLimits.default pPb
            val pbReloadSol = OptDispatch.solve (dispatchOpts OptDispatch.BackendMinCostFlow) pbReload
            val pbErr = Real.abs (#objVal pbReloadSol - exactObj)
            val () = need (#status pbReloadSol = OptLp.Optimal andalso pbErr < 1.0e~7,
                           "reloaded MPModelProto objective mismatch")

            val () = OptIo.writeSol {compress = false} (pSol, solRecord)
            val solReload = OptIo.readSol OptLimits.default pSol
            val () = need (List.length (#values solReload) = nArcs,
                           "reloaded .sol variable count mismatch")

            val reportJson = Json.Object [
              ("example", Json.String "pdlp_large_lp"),
              ("networkLp", Json.Object [
                ("rows", Json.int nNodes),
                ("cols", Json.int nArcs),
                ("nnz", Json.int (SparseMat.nnz (#a netLp))),
                ("detectedNetworkFlow", Json.Bool true),
                ("autoBackend", Json.String (OptDispatch.backendName (OptDispatch.selectBackend netModel))),
                ("exactMinCostFlowObj", Json.intInf (#totalCost solMcf)),
                ("pdlp", Json.Object [
                  ("primalObj", jsonReal (#objVal solPdlp)),
                  ("dualObj", jsonReal (#dualObjVal solPdlp)),
                  ("dualityGap", jsonReal (#dualityGap solPdlp)),
                  ("primalRes", jsonReal pdlpPrimViol),
                  ("kktStationarity", jsonReal pdlpStatErr),
                  ("iterations", Json.int (#iterations solPdlp)),
                  ("kktPasses", Json.int (#kktPasses solPdlp)),
                  ("restarts", Json.int (#restarts solPdlp)),
                  ("warmStartIterations", Json.int (#iterations solPdlpWarm))
                ]),
                ("sifting", Json.Object [
                  ("objVal", jsonReal (#objVal solSift)),
                  ("primalRes", jsonReal siftPrimViol),
                  ("dualRes", jsonReal siftStatErr),
                  ("iterations", Json.int (#iterations solSift))
                ]),
                ("dualSimplex", Json.Object [
                  ("objVal", jsonReal (#objVal solDual)),
                  ("iterations", Json.int (#iterations solDual))
                ]),
                ("lpRoundtripErr", jsonReal lpErr),
                ("mpProtoRoundtripErr", jsonReal pbErr)
              ]),
              ("wideResourceLp", Json.Object [
                ("rows", Json.int 12),
                ("cols", Json.int 144),
                ("nnz", Json.int (SparseMat.nnz (#a wideLp))),
                ("siftingObj", jsonReal (#objVal wideSift)),
                ("dualSimplexObj", jsonReal (#objVal wideDual)),
                ("pdlpObj", jsonReal (#objVal widePdlp)),
                ("siftingIters", Json.int (#iterations wideSift)),
                ("dualSimplexIters", Json.int (#iterations wideDual)),
                ("pdlpIters", Json.int (#iterations widePdlp))
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            val mdText = String.concat [
              "# Sparse LP Cross-Backend Benchmark: PDLP, Glop Sifting/DualSimplex & Exact MinCostFlow\n\n",
              "## 1. Capacitated 8x12 Distribution Network LP (20 rows, 96 cols, 192 nnz)\n",
              "- `OptDispatch.isNetworkFlowLp = true`, `selectBackend = min_cost_flow`\n",
              "- Exact `GraphFlowInt.minCostFlow`: obj = ", fmtIntInf (#totalCost solMcf),
              " (flow conservation & integer potential complementary slackness verified)\n",
              "- Matrix-free `OptPdlp`: primalObj = ", fmtReal 5 (#objVal solPdlp),
              ", dualObj = ", fmtReal 5 (#dualObjVal solPdlp),
              ", gap = ", fmtSci 2 (#dualityGap solPdlp),
              ", primalViol = ", fmtSci 2 pdlpPrimViol,
              ", stationarity = ", fmtSci 2 pdlpStatErr,
              " (", Int.toString (#iterations solPdlp), " iters, ",
              Int.toString (#restarts solPdlp), " restarts; warm-start ",
              Int.toString (#iterations solPdlpWarm), " iters)\n",
              "- Glop `OptLp.Sifting`: obj = ", fmtReal 6 (#objVal solSift),
              " (", Int.toString (#iterations solSift), " iters)\n",
              "- Glop `OptLp.DualSimplex`: obj = ", fmtReal 6 (#objVal solDual),
              " (", Int.toString (#iterations solDual), " iters)\n",
              "- Export round-trips: `.lp` diff = ", fmtSci 2 lpErr,
              ", `MPModelProto` diff = ", fmtSci 2 pbErr, "\n\n",
              "## 2. Wide Sparse Non-Network Resource LP (12 rows, 144 cols)\n",
              "- `OptLp.Sifting`: obj = ", fmtReal 6 (#objVal wideSift),
              " (", Int.toString (#iterations wideSift), " iters)\n",
              "- `OptLp.DualSimplex`: obj = ", fmtReal 6 (#objVal wideDual),
              " (", Int.toString (#iterations wideDual), " iters)\n",
              "- `OptPdlp`: obj = ", fmtReal 5 (#objVal widePdlp),
              " (", Int.toString (#iterations widePdlp), " iters)\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val sLp = Position.toInt (OS.FileSys.fileSize pLp)
            val sSol = Position.toInt (OS.FileSys.fileSize pSol)
            val sPb = Position.toInt (OS.FileSys.fileSize pPb)
            val sJson = Position.toInt (OS.FileSys.fileSize pJson)
            val sMd = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (sLp = String.size lpText
                           andalso sPb = Word8Vector.length mpBytes
                           andalso sSol > 0
                           andalso sJson = String.size jsonText
                           andalso sMd = String.size mdText,
                           "output artifact size mismatch")
          in
            (lpErr, pbErr, sLp, sSol, sPb, sJson, sMd)
          end)
    in
      print "=== Sparse Network & Wide Resource LP: PDLP vs Sifting vs MinCostFlow ===\n";
      print ("  Network 20x96:  exactMCF=" ^ fmtIntInf (#totalCost solMcf)
             ^ " PDLP=" ^ fmtReal 4 (#objVal solPdlp)
             ^ " Sifting=" ^ fmtReal 4 (#objVal solSift)
             ^ " DualSimplex=" ^ fmtReal 4 (#objVal solDual) ^ "\n");
      print ("  PDLP KKT:       primalViol=" ^ fmtSci 2 pdlpPrimViol
             ^ " stationarity=" ^ fmtSci 2 pdlpStatErr
             ^ " gap=" ^ fmtSci 2 (#dualityGap solPdlp)
             ^ " iters=" ^ Int.toString (#iterations solPdlp)
             ^ " warmIters=" ^ Int.toString (#iterations solPdlpWarm) ^ "\n");
      print ("  Wide LP 12x144: Sifting=" ^ fmtReal 4 (#objVal wideSift)
             ^ " DualSimplex=" ^ fmtReal 4 (#objVal wideDual)
             ^ " PDLP=" ^ fmtReal 4 (#objVal widePdlp) ^ "\n");
      print ("  Artifacts:      network_lp.lp=" ^ Int.toString lpSz
             ^ "B network_lp.sol=" ^ Int.toString solSz
             ^ "B network_lp.pb=" ^ Int.toString pbSz
             ^ "B (lpErr=" ^ fmtSci 2 lpRtErr ^ " pbErr=" ^ fmtSci 2 pbRtErr ^ ")\n");
      print ("  Reports:        results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:          " ^ dir
                 ^ " (network_lp.lp, network_lp.sol, network_lp.pb, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: pdlp_large_lp [--out DIR] [--help]\n",
          "  Solves a sparse 8x12 distribution network LP and a 12x144 wide resource LP\n",
          "  across matrix-free OptPdlp, Glop Sifting/DualSimplex, GraphFlowInt.minCostFlow,\n",
          "  and OptDispatch, verifying KKT residuals, duality gap, and .lp/.sol/.pb export.\n"
        ])
    | Run outOpt => runExample outOpt
end

val () = PdlpLargeLpExample.main ()
