(* NAG Mark 31.1 Chapter E04 compatibility facade delegating cleanly to
   `lib/math/opt` and `lib/math/opt/io` with purely immutable handles and
   pure step-state reverse communication.

   Implements: NAG_E04 *)
structure NagE04 :> NAG_E04 =
struct
  type noms_handle = OptModel.t

  datatype rev_action =
      RevEvalObjGrad of RealVector.vector
    | RevDone of OptNlp.solution

  datatype rev_response =
      RevObjGrad of {obj : real, grad : RealVector.vector}

  datatype rev_phase =
      PhaseInit
    | PhaseLineSearch

  type rev_state = {
    n : int,
    colLo : RealVector.vector,
    colHi : RealVector.vector,
    tol : real,
    maxIter : int,
    iter : int,
    evals : int,
    phase : rev_phase,
    x : RealVector.vector,
    f : real,
    g : RealVector.vector,
    prevX : RealVector.vector option,
    prevG : RealVector.vector option,
    dir : RealVector.vector,
    alpha : real,
    btStep : int,
    xTrial : RealVector.vector
  }

  (* ---- Immutable NOMS Handle Lifecycle ---- *)

  fun e04ra (n : int) : noms_handle =
    OptModel.addVars {
      count = n, names = NONE, lower = Real.negInf, upper = Real.posInf, kind = OptModel.Continuous
    } (OptModel.empty ())
  val nag_opt_handle_init = e04ra

  fun e04re spec h = OptModel.setLinObj spec h
  val nag_opt_handle_set_linobj = e04re

  fun e04rf ({lin, quad} : {lin : RealVector.vector option, quad : SparseMat.f64}) (h : noms_handle) : noms_handle =
    let
      val h1 = case lin of NONE => h | SOME c => OptModel.setLinObj {coeffs = c, offset = 0.0} h
    in OptModel.setQuadObj quad h1 end
  val nag_opt_handle_set_quadobj = e04rf

  fun e04rg obj h = OptModel.setNonlinObj obj h
  val nag_opt_handle_set_nlnobj = e04rg

  fun e04rh bounds h = OptModel.setAllBounds bounds h
  val nag_opt_handle_set_simplebounds = e04rh

  fun e04rj (cons : OptModel.lin_con list) (h : noms_handle) : noms_handle =
    List.foldl (fn (c, acc) => OptModel.addLinCon c acc) h cons
  val nag_opt_handle_set_linconstr = e04rj

  fun e04rk con h = OptModel.addNonlinCon con h
  val nag_opt_handle_set_nlnconstr = e04rk

  fun e04rl con h = OptModel.addQuadCon con h
  val nag_opt_handle_set_qconstr = e04rl

  fun e04rm ({evalRes, evalJac} : {evalRes : RealVector.vector -> RealVector.vector,
                                   evalJac : (RealVector.vector -> Tensor.f64) option}) (h : noms_handle) : noms_handle =
    let
      fun evalObj x =
        let val r = evalRes x
            val m = RealVector.length r
            fun go (i, a) = if i >= m then 0.5 * a else let val ri = RealVector.sub (r, i) in go (i + 1, a + ri * ri) end
        in go (0, 0.0) end
      val gradOpt =
        Option.map (fn jf => fn x =>
          let
            val r = evalRes x
            val jt = jf x
            val jv = Tensor.toRealVector jt
            val m = RealVector.length r
            val n = RealVector.length x
          in
            RealVector.tabulate (n, fn j =>
              let fun go (i, a) = if i >= m then a else go (i + 1, a + RealVector.sub (jv, i * n + j) * RealVector.sub (r, i))
              in go (0, 0.0) end)
          end) evalJac
    in
      OptModel.setNonlinObj {eval = evalObj, grad = gradOpt, hess = NONE} h
    end
  val nag_opt_handle_set_nlnls = e04rm

  fun e04rn con h = OptModel.addSdpCon con h
  val nag_opt_handle_set_linmatineq = e04rn

  fun e04rp spec h = OptModel.setVarKind spec h
  val nag_opt_handle_set_property = e04rp

  fun e04rq con h = OptModel.addSocCon con h
  val nag_opt_handle_set_qconstr_fac = e04rq

  fun e04rr ({name, sense} : {name : string option, sense : OptLp.sense}) (h : noms_handle) : noms_handle =
    let val h1 = OptModel.setSense (sense, h)
    in case name of NONE => h1 | SOME nm => OptModel.withName (nm, h1) end
  val nag_opt_handle_set_group = e04rr

  fun e04rs (hessFn : RealVector.vector -> SparseMat.f64) (h : noms_handle) : noms_handle =
    let
      val v = OptModel.inspect h
    in
      case #nonlinObj v of
        SOME no => OptModel.setNonlinObj {eval = #eval no, grad = #grad no, hess = SOME hessFn} h
      | NONE => OptError.fail (OptError.InvalidModel, "e04rs requires a nonlinear objective attached via e04rg")
    end
  val nag_opt_handle_set_nlnhess = e04rs

  fun e04rt spec h = OptModel.setBounds spec h
  val nag_opt_handle_set_bound = e04rt

  fun e04ru h = OptPretty.modelToString h
  val nag_opt_handle_print = e04ru

  fun e04rv (key, h) = OptModel.setOption (key, OptModel.OptBool true) h
  val nag_opt_handle_enable = e04rv

  fun e04rw (key, h) = OptModel.setOption (key, OptModel.OptBool false) h
  val nag_opt_handle_disable = e04rw

  fun e04rx h = OptModel.summary h
  val nag_opt_handle_get_info = e04rx

  fun e04ry (key, h) = OptModel.getOption (key, h)
  val nag_opt_handle_opt_get = e04ry

  fun e04rz (_ : noms_handle) : unit = ()
  val nag_opt_handle_free = e04rz

  fun e04zm (key, v) h = OptModel.setOption (key, v) h
  val nag_opt_handle_opt_set = e04zm

  (* ---- Codecs & Snapshots ---- *)

  fun containsSub (needle : string, hay : string) : bool =
    let
      val nl = String.size needle
      val hl = String.size hay
      fun go i =
        if i + nl > hl then false
        else if String.substring (hay, i, nl) = needle then true
        else go (i + 1)
    in go 0 end

  fun e04sa (lim : OptLimits.t) (text : string) : noms_handle =
    if containsSub ("ENDATA", text) then
      if containsSub ("QUADOBJ", text) orelse containsSub ("QMATRIX", text) then
        OptCodec.parseQps lim text
      else OptCodec.parseMps lim text
    else OptCodec.parseSdpaModel lim text

  fun e04saFile lim path = OptIo.readAuto lim path
  fun nag_opt_read_sdpa lim text = OptCodec.parseSdpaModel lim text

  fun e04sb h = OptCodec.encodeBinary h
  fun e04sbDecode lim bytes = OptCodec.decodeBinary lim bytes
  val nag_opt_handle_snapshot = e04sb

  (* ---- Handle-Based NOMS Solvers ---- *)

  fun e04mt (h : noms_handle) : OptModel.solution =
    OptModel.solve (OptModel.setOption ("method", OptModel.OptString "ipm") h)
  val nag_opt_handle_solve_lp_ipm = e04mt

  fun e04pt (h : noms_handle) : OptModel.solution = OptModel.solveConic h
  val nag_opt_handle_solve_socp = e04pt

  fun e04st (x0 : RealVector.vector, h : noms_handle) : OptModel.solution =
    OptModel.solveWithStart x0 (OptModel.setOption ("method", OptModel.OptString "ipm") h)
  val nag_opt_handle_solve_ipopt = e04st

  fun e04sr (x0 : RealVector.vector, h : noms_handle) : OptModel.solution =
    OptModel.solveWithStart x0 (OptModel.setOption ("method", OptModel.OptString "sqp") h)
  val nag_opt_handle_solve_sqp = e04sr

  fun e04sv (h : noms_handle) : OptModel.solution = OptModel.solveConic h
  val nag_opt_handle_solve_pennon = e04sv

  fun e04kf (x0 : RealVector.vector, h : noms_handle) : OptModel.solution =
    OptModel.solveWithStart x0 (OptModel.setOption ("method", OptModel.OptString "foas") h)
  val nag_opt_handle_solve_bounds_foas = e04kf

  fun e04gg opts prob = OptNls.bxnl opts prob
  val nag_opt_handle_solve_bxnl = e04gg

  fun e04gn opts prob = OptNls.dataFit opts prob
  val nag_opt_handle_solve_nldf = e04gn

  fun e04jd opts prob = OptDfo.bobyqa opts prob
  val e04je = e04jd
  val nag_opt_handle_solve_dfno = e04jd

  fun e04ff opts prob = OptDfo.dfoLs opts prob
  val e04fg = e04ff
  val nag_opt_handle_solve_dfo_ls = e04ff

  fun e04ya opts spec x = OptAutograd.checkGrad opts spec x
  val nag_opt_check_deriv = e04ya

  (* ---- Legacy NAG Chapter E04 Aliases ---- *)

  fun e04ab spec = Optimize.brentMin spec
  fun e04cb opts prob = OptDfo.nelderMead opts prob
  fun e04dg spec = Optimize.conjugateGradient spec
  fun e04fc spec = Optimize.levenbergMarquardt spec

  fun e04mf (opts : OptLp.options) (prob : OptLp.problem) : OptLp.solution =
    OptLp.solve {
      method = OptLp.DualSimplex, presolve = #presolve opts, scale = #scale opts,
      crossover = #crossover opts, tolFeas = #tolFeas opts, tolOpt = #tolOpt opts,
      tolGap = #tolGap opts, maxIter = #maxIter opts, refactorFreq = #refactorFreq opts,
      limits = #limits opts
    } prob

  fun e04nc spec = OptQp.bvls spec

  fun e04nf (opts : OptQp.options) (prob : OptQp.problem) : OptQp.solution =
    OptQp.solve {
      method = OptQp.ActiveSet, tolFeas = #tolFeas opts, tolOpt = #tolOpt opts,
      tolGap = #tolGap opts, maxIter = #maxIter opts, rho = #rho opts,
      alpha = #alpha opts, limits = #limits opts
    } prob

  fun e04nk opts prob = OptQp.solve opts prob
  fun e04nq opts prob = OptQp.solve opts prob

  fun e04uc opts prob = OptNlp.sqp opts prob
  val e04uf = e04uc
  val e04wd = e04uc

  (* ---- Pure Step-State Reverse-Communication Adapter (`irevcm`) ---- *)

  fun clamp (lo : real, hi : real, x : real) : real = if x < lo then lo else if x > hi then hi else x

  fun projBox (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn j =>
      clamp (RealVector.sub (lo, j), RealVector.sub (hi, j), RealVector.sub (x, j)))

  fun projGradNorm (lo : RealVector.vector, hi : RealVector.vector,
                    x : RealVector.vector, g : RealVector.vector) : real =
    let
      val n = RealVector.length x
      fun go (j, mx) =
        if j >= n then mx
        else
          let
            val xj = RealVector.sub (x, j)
            val gj = RealVector.sub (g, j)
            val p = clamp (RealVector.sub (lo, j), RealVector.sub (hi, j), xj - gj) - xj
          in go (j + 1, Real.max (mx, Real.abs p)) end
    in go (0, 0.0) end

  fun makeRevSol (st : rev_state, status : OptLp.status, x : RealVector.vector,
                  f : real, g : RealVector.vector) : OptNlp.solution =
    let
      val n = #n st
      val zL = RealVector.tabulate (n, fn j =>
        let val lj = RealVector.sub (#colLo st, j)
            val gj = RealVector.sub (g, j)
        in if Real.isFinite lj andalso RealVector.sub (x, j) <= lj + 1.0e~6 andalso gj > 0.0 then gj else 0.0 end)
      val zU = RealVector.tabulate (n, fn j =>
        let val uj = RealVector.sub (#colHi st, j)
            val gj = RealVector.sub (g, j)
        in if Real.isFinite uj andalso RealVector.sub (x, j) >= uj - 1.0e~6 andalso gj < 0.0 then ~gj else 0.0 end)
      val dRes = projGradNorm (#colLo st, #colHi st, x, g)
    in
      {status = status, objVal = f, x = x,
       yCon = RealVector.fromList [], yLin = RealVector.fromList [],
       zLower = zL, zUpper = zU, primalRes = 0.0, dualRes = dRes, compRes = 0.0,
       iterations = #iter st, funcEvals = #evals st}
    end

  fun revInit ({x0, colLower, colUpper, tol, maxIter}) : rev_state * rev_action =
    let
      val n = RealVector.length x0
      val () =
        if RealVector.length colLower <> n orelse RealVector.length colUpper <> n then
          OptError.fail (OptError.ShapeMismatch, "revInit bound lengths must match x0")
        else if tol <= 0.0 orelse maxIter <= 0 then
          OptError.fail (OptError.InvalidConfig, "revInit tol and maxIter must be positive")
        else ()
      val xStart = projBox (colLower, colUpper, x0)
      val st : rev_state = {
        n = n, colLo = colLower, colHi = colUpper, tol = tol, maxIter = maxIter,
        iter = 0, evals = 0, phase = PhaseInit,
        x = xStart, f = Real.posInf, g = RealVector.tabulate (n, fn _ => 0.0),
        prevX = NONE, prevG = NONE, dir = RealVector.tabulate (n, fn _ => 0.0),
        alpha = 1.0, btStep = 0, xTrial = xStart
      }
    in
      (st, RevEvalObjGrad xStart)
    end

  fun revStep (st : rev_state, RevObjGrad {obj, grad}) : rev_state * rev_action =
    let
      val n = #n st
      val () =
        if not (Real.isFinite obj) orelse RealVector.length grad <> n then
          OptError.fail (OptError.NonFiniteInput, "revStep received invalid objective or gradient")
        else ()
      val evals' = #evals st + 1

      fun startNextStep (iterNow : int, xCur : RealVector.vector, fCur : real, gCur : RealVector.vector,
                         pX : RealVector.vector option, pG : RealVector.vector option) : rev_state * rev_action =
        let
          val pgNorm = projGradNorm (#colLo st, #colHi st, xCur, gCur)
          val stBase : rev_state = {
            n = n, colLo = #colLo st, colHi = #colHi st, tol = #tol st, maxIter = #maxIter st,
            iter = iterNow, evals = evals', phase = PhaseLineSearch,
            x = xCur, f = fCur, g = gCur, prevX = pX, prevG = pG,
            dir = RealVector.map (fn v => ~v) gCur, alpha = 1.0, btStep = 0, xTrial = xCur
          }
        in
          if pgNorm <= #tol st then
            (stBase, RevDone (makeRevSol (stBase, OptLp.Optimal, xCur, fCur, gCur)))
          else if iterNow >= #maxIter st then
            (stBase, RevDone (makeRevSol (stBase, OptLp.MaxIter, xCur, fCur, gCur)))
          else
            let
              (* Barzilai-Borwein spectral step length when prior step is available *)
              val alpha0 =
                case (pX, pG) of
                  (SOME px, SOME pg) =>
                    let
                      fun go (j, ss, sy) =
                        if j >= n then (ss, sy)
                        else
                          let val sj = RealVector.sub (xCur, j) - RealVector.sub (px, j)
                              val yj = RealVector.sub (gCur, j) - RealVector.sub (pg, j)
                          in go (j + 1, ss + sj * sj, sy + sj * yj) end
                      val (ss, sy) = go (0, 0.0, 0.0)
                    in if sy > 1.0e~16 then clamp (1.0e~6, 1.0e4, ss / sy) else 1.0 end
                | _ =>
                    let val gMax = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 gCur
                    in if gMax > 1.0 then 1.0 / gMax else 1.0 end
              val xTry = projBox (#colLo st, #colHi st,
                RealVector.tabulate (n, fn j => RealVector.sub (xCur, j) - alpha0 * RealVector.sub (gCur, j)))
              val stNext : rev_state = {
                n = n, colLo = #colLo st, colHi = #colHi st, tol = #tol st, maxIter = #maxIter st,
                iter = iterNow, evals = evals', phase = PhaseLineSearch,
                x = xCur, f = fCur, g = gCur, prevX = pX, prevG = pG,
                dir = RealVector.map (fn v => ~v) gCur, alpha = alpha0, btStep = 0, xTrial = xTry
              }
            in
              (stNext, RevEvalObjGrad xTry)
            end
        end
    in
      case #phase st of
        PhaseInit => startNextStep (0, #x st, obj, grad, NONE, NONE)
      | PhaseLineSearch =>
          let
            val xCur = #x st
            val fCur = #f st
            val gCur = #g st
            val xTry = #xTrial st
            fun dotStep (j, a) =
              if j >= n then a
              else dotStep (j + 1, a + RealVector.sub (gCur, j) * (RealVector.sub (xTry, j) - RealVector.sub (xCur, j)))
            val gDotS = dotStep (0, 0.0)
          in
            if obj <= fCur + 1.0e~4 * gDotS then
              startNextStep (#iter st + 1, xTry, obj, grad, SOME xCur, SOME gCur)
            else if #btStep st >= 20 orelse #alpha st < 1.0e~12 then
              let
                val stEnd : rev_state = {
                  n = n, colLo = #colLo st, colHi = #colHi st, tol = #tol st, maxIter = #maxIter st,
                  iter = #iter st, evals = evals', phase = PhaseLineSearch,
                  x = xCur, f = fCur, g = gCur, prevX = #prevX st, prevG = #prevG st,
                  dir = #dir st, alpha = #alpha st, btStep = #btStep st, xTrial = xCur
                }
                val pgN = projGradNorm (#colLo st, #colHi st, xCur, gCur)
                val status = if pgN <= #tol st * 10.0 then OptLp.Optimal else OptLp.Stalled
              in (stEnd, RevDone (makeRevSol (stEnd, status, xCur, fCur, gCur))) end
            else
              let
                val aNext = 0.5 * (#alpha st)
                val xNext = projBox (#colLo st, #colHi st,
                  RealVector.tabulate (n, fn j => RealVector.sub (xCur, j) - aNext * RealVector.sub (gCur, j)))
                val stBt : rev_state = {
                  n = n, colLo = #colLo st, colHi = #colHi st, tol = #tol st, maxIter = #maxIter st,
                  iter = #iter st, evals = evals', phase = PhaseLineSearch,
                  x = xCur, f = fCur, g = gCur, prevX = #prevX st, prevG = #prevG st,
                  dir = #dir st, alpha = aNext, btStep = #btStep st + 1, xTrial = xNext
                }
              in (stBt, RevEvalObjGrad xNext) end
          end
    end
end
