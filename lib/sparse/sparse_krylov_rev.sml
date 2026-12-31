(* Pure immutable step-state reverse-communication Krylov linear solvers
   matching NAG Mark 31.1 Chapter `F11` (`Cg`, `Symmlq`, `Minres`, `Rgmres`,
   `Cgs`, `BiCgStabL`, and `Tfqmr` across `F64`, `F32`, `C128`, and `C64`).

   Implements: SPARSE_KRYLOV_REV *)
structure SparseKrylovRev :> SPARSE_KRYLOV_REV =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure LO = LinearOp
  structure SK = SparseKrylov
  structure S = SparseStorage

  datatype method =
      Cg
    | Symmlq
    | Minres
    | Rgmres
    | Cgs
    | BiCgStabL
    | Tfqmr

  datatype norm_type =
      NormL1
    | NormL2
    | NormLInf

  type options = {
    method : method,
    rtol : real,
    atol : real,
    maxIter : int,
    restart : int,
    ell : int,
    usePrecond : bool,
    precondSide : SK.precond_side,
    normType : norm_type,
    anorm : real option,
    monitor : bool
  }

  fun defaultOptions (m : method) : options = {
    method = m,
    rtol = 1.0e~8,
    atol = 0.0,
    maxIter = 1000,
    restart = 30,
    ell = 2,
    usePrecond = false,
    precondSide = SK.Left,
    normType = NormL2,
    anorm = NONE,
    monitor = false
  }

  type rv = RealVector.vector
  type cpx = real * real

  (* ---- Immutable Vector Arithmetic (Real & Interleaved Complex) ---- *)

  fun checkSupportedDtype (dt : 'a D.dtype, who : string) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail (E.InvalidDtype,
             who ^ " supports F64, F32, C128, C64; got " ^ D.name dt)

  fun validateOptions (opts : options, who : string) : unit =
    if not (Real.isFinite (#rtol opts)) orelse #rtol opts < 0.0 then
      E.fail (E.InvalidOption, who ^ ": rtol must be finite and >= 0")
    else if not (Real.isFinite (#atol opts)) orelse #atol opts < 0.0 then
      E.fail (E.InvalidOption, who ^ ": atol must be finite and >= 0")
    else if #maxIter opts < 0 then
      E.fail (E.InvalidOption, who ^ ": maxIter must be >= 0")
    else if #restart opts < 1 then
      E.fail (E.InvalidOption, who ^ ": restart must be >= 1")
    else if #ell opts < 1 then
      E.fail (E.InvalidOption, who ^ ": ell must be >= 1")
    else
      case #anorm opts of
        NONE => ()
      | SOME an =>
          if not (Real.isFinite an) orelse an < 0.0 then
            E.fail (E.InvalidOption, who ^ ": anorm must be finite and >= 0")
          else ()

  fun rvIsFinite (v : rv) : bool =
    let
      val len = RealVector.length v
      fun lp i =
        if i >= len then true
        else Real.isFinite (RealVector.sub (v, i)) andalso lp (i + 1)
    in lp 0 end

  fun tensorToRvChecked (isCpx : bool, t : 'a T.t) : rv * bool =
    if not isCpx then
      let
        val tf =
          case DT.pack (T.contiguous t) of
            DT.F64 f => f
          | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous t)))
        val v = T.toRealVector tf
      in
        (v, rvIsFinite v)
      end
    else
      let
        val tc =
          case DT.pack (T.contiguous t) of
            DT.C128 c => c
          | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous t)))
        val cv = T.toVector tc
        val n = Vector.length cv
        val arr = RealArray.array (2 * n, 0.0)
        fun cp (i, ok) =
          if i >= n then ok
          else
            let
              val {re, im} = Vector.sub (cv, i)
              val fin = Real.isFinite re andalso Real.isFinite im
            in
              RealArray.update (arr, 2 * i, re);
              RealArray.update (arr, 2 * i + 1, im);
              cp (i + 1, ok andalso fin)
            end
        val ok = cp (0, true)
      in
        (RealArray.vector arr, ok)
      end

  fun rvToTensor (dt : 'a D.dtype, isCpx : bool, n : int, v : rv) : 'a T.t =
    if not isCpx then
      let val tf = T.fromRealVector ([n], v)
      in
        case D.id dt of
          D.F64 => DT.unpackExn dt (DT.F64 tf)
        | _ => T.cast dt tf
      end
    else
      let
        val cv = Vector.tabulate (n, fn i =>
          {re = RealVector.sub (v, 2 * i), im = RealVector.sub (v, 2 * i + 1)})
        val tc = T.fromVector D.c128 ([n], cv)
      in
        case D.id dt of
          D.C128 => DT.unpackExn dt (DT.C128 tc)
        | _ => T.cast dt tc
      end

  fun vZeros (isCpx : bool, n : int) : rv =
    RealVector.tabulate (if isCpx then 2 * n else n, fn _ => 0.0)

  fun cMul ((ar, ai) : cpx, (br, bi) : cpx) : cpx =
    (ar * br - ai * bi, ar * bi + ai * br)

  fun cAdd ((ar, ai) : cpx, (br, bi) : cpx) : cpx = (ar + br, ai + bi)
  fun cSub ((ar, ai) : cpx, (br, bi) : cpx) : cpx = (ar - br, ai - bi)
  fun cNeg ((ar, ai) : cpx) : cpx = (~ar, ~ai)
  fun cConj ((ar, ai) : cpx) : cpx = (ar, ~ai)
  fun cAbs ((ar, ai) : cpx) : real = S.hypot (ar, ai)

  fun cDiv ((ar, ai) : cpx, (br, bi) : cpx) : cpx =
    if Real.abs br >= Real.abs bi then
      let val r = bi / br; val d = br + r * bi
      in ((ar + r * ai) / d, (ai - r * ar) / d) end
    else
      let val r = br / bi; val d = bi + r * br
      in ((ar * r + ai) / d, (ai * r - ar) / d) end

  fun cFinite ((ar, ai) : cpx) : bool = Real.isFinite ar andalso Real.isFinite ai

  (* Hermitian inner product <u, v> = sum conj(u_i) * v_i. *)
  fun vDot (isCpx : bool, n : int, u : rv, v : rv) : cpx =
    if not isCpx then
      let
        fun lp (i, acc) =
          if i >= n then (acc, 0.0)
          else lp (i + 1, acc + RealVector.sub (u, i) * RealVector.sub (v, i))
      in lp (0, 0.0) end
    else
      let
        fun lp (i, sr, si) =
          if i >= n then (sr, si)
          else
            let
              val ur = RealVector.sub (u, 2 * i)
              val ui = RealVector.sub (u, 2 * i + 1)
              val vr = RealVector.sub (v, 2 * i)
              val vi = RealVector.sub (v, 2 * i + 1)
            in
              lp (i + 1, sr + ur * vr + ui * vi, si + ur * vi - ui * vr)
            end
      in lp (0, 0.0, 0.0) end

  fun vNorm2 (v : rv) : real =
    let
      val len = RealVector.length v
      fun findMx (i, mx) =
        if i >= len then mx
        else findMx (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
      val mx = findMx (0, 0.0)
    in
      if not (Real.isFinite mx) then mx
      else if Real.== (mx, 0.0) then 0.0
      else
        let
          fun sumSq (i, acc) =
            if i >= len then acc
            else let val t = RealVector.sub (v, i) / mx in sumSq (i + 1, acc + t * t) end
        in
          mx * Math.sqrt (sumSq (0, 0.0))
        end
    end

  fun vNorm (isCpx : bool, n : int, nt : norm_type, v : rv) : real =
    case nt of
      NormL2 => vNorm2 v
    | NormL1 =>
        if not isCpx then
          let
            fun lp (i, acc) =
              if i >= n then acc
              else lp (i + 1, acc + Real.abs (RealVector.sub (v, i)))
          in lp (0, 0.0) end
        else
          let
            fun lp (i, acc) =
              if i >= n then acc
              else lp (i + 1, acc + S.hypot (RealVector.sub (v, 2 * i), RealVector.sub (v, 2 * i + 1)))
          in lp (0, 0.0) end
    | NormLInf =>
        if not isCpx then
          let
            fun lp (i, mx) =
              if i >= n then mx
              else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
          in lp (0, 0.0) end
        else
          let
            fun lp (i, mx) =
              if i >= n then mx
              else lp (i + 1, Real.max (mx, S.hypot (RealVector.sub (v, 2 * i), RealVector.sub (v, 2 * i + 1))))
          in lp (0, 0.0) end

  (* y + alpha * x *)
  fun vAxpy (isCpx : bool, n : int, (ar, ai) : cpx, x : rv, y : rv) : rv =
    if not isCpx then
      RealVector.tabulate (n, fn i => RealVector.sub (y, i) + ar * RealVector.sub (x, i))
    else
      let
        val arr = RealArray.array (2 * n, 0.0)
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealVector.sub (x, 2 * i)
              val xi = RealVector.sub (x, 2 * i + 1)
              val yr = RealVector.sub (y, 2 * i)
              val yi = RealVector.sub (y, 2 * i + 1)
            in
              RealArray.update (arr, 2 * i, yr + ar * xr - ai * xi);
              RealArray.update (arr, 2 * i + 1, yi + ar * xi + ai * xr);
              lp (i + 1)
            end
        val () = lp 0
      in RealArray.vector arr end

  (* alpha * x + beta * y *)
  fun vAxpby (isCpx : bool, n : int, (ar, ai) : cpx, x : rv, (br, bi) : cpx, y : rv) : rv =
    if not isCpx then
      RealVector.tabulate (n, fn i => ar * RealVector.sub (x, i) + br * RealVector.sub (y, i))
    else
      let
        val arr = RealArray.array (2 * n, 0.0)
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealVector.sub (x, 2 * i)
              val xi = RealVector.sub (x, 2 * i + 1)
              val yr = RealVector.sub (y, 2 * i)
              val yi = RealVector.sub (y, 2 * i + 1)
            in
              RealArray.update (arr, 2 * i, (ar * xr - ai * xi) + (br * yr - bi * yi));
              RealArray.update (arr, 2 * i + 1, (ar * xi + ai * xr) + (br * yi + bi * yr));
              lp (i + 1)
            end
        val () = lp 0
      in RealArray.vector arr end

  fun vScale (isCpx : bool, n : int, (ar, ai) : cpx, x : rv) : rv =
    if not isCpx then
      RealVector.tabulate (n, fn i => ar * RealVector.sub (x, i))
    else
      let
        val arr = RealArray.array (2 * n, 0.0)
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealVector.sub (x, 2 * i)
              val xi = RealVector.sub (x, 2 * i + 1)
            in
              RealArray.update (arr, 2 * i, ar * xr - ai * xi);
              RealArray.update (arr, 2 * i + 1, ar * xi + ai * xr);
              lp (i + 1)
            end
        val () = lp 0
      in RealArray.vector arr end

  fun vSub (x : rv, y : rv) : rv =
    RealVector.tabulate (RealVector.length x, fn i => RealVector.sub (x, i) - RealVector.sub (y, i))

  fun vAdd (x : rv, y : rv) : rv =
    RealVector.tabulate (RealVector.length x, fn i => RealVector.sub (x, i) + RealVector.sub (y, i))

  (* ---- Common Solver Context & Convergence Check ---- *)

  type 'a ctx = {
    dt : 'a D.dtype,
    isCpx : bool,
    n : int,
    opts : options,
    b : rv,
    bNorm : real,
    bNorm2 : real
  }

  fun tolThreshold (c : 'a ctx, x : rv) : real =
    let
      val opts = #opts c
      val scale =
        case #anorm opts of
          NONE => #bNorm c
        | SOME an => #bNorm c + an * vNorm (#isCpx c, #n c, #normType opts, x)
    in
      Real.max (#rtol opts * scale, #atol opts)
    end

  fun makeResult (c : 'a ctx, x : rv, rNorm2 : real, iters : int,
                  reason : SK.stop_reason, histRev : real list) : 'a SK.solve_result =
    let
      val rel =
        if Real.== (#bNorm2 c, 0.0) then rNorm2
        else rNorm2 / #bNorm2 c
    in
      {
        solution = rvToTensor (#dt c, #isCpx c, #n c, x),
        residualNorm = rNorm2,
        relativeResidual = rel,
        iterations = iters,
        converged = (reason = SK.Converged),
        reason = reason,
        history = Vector.fromList (List.rev histRev)
      }
    end

  (* ---- Small Dense Linear System Solver (for BiCGSTAB(L) MR Step) ---- *)

  fun solveSmallDense (isCpx : bool, m : int, aMat : cpx array, rhs : cpx array) : cpx vector option =
    let
      val aug = Array.tabulate (m * (m + 1), fn idx =>
        let val r = idx div (m + 1); val col = idx mod (m + 1)
        in if col = m then Array.sub (rhs, r) else Array.sub (aMat, r * m + col) end)
      fun get (r, c) = Array.sub (aug, r * (m + 1) + c)
      fun set (r, c, v) = Array.update (aug, r * (m + 1) + c, v)
      fun swapRows (r1, r2) =
        let
          fun lp c =
            if c > m then ()
            else
              let val t = get (r1, c)
              in set (r1, c, get (r2, c)); set (r2, c, t); lp (c + 1) end
        in lp 0 end
      fun elim k =
        if k >= m then true
        else
          let
            fun findPiv (r, bestR, bestA) =
              if r >= m then (bestR, bestA)
              else
                let val a = cAbs (get (r, k))
                in if a > bestA then findPiv (r + 1, r, a) else findPiv (r + 1, bestR, bestA) end
            val (pivR, pivA) = findPiv (k, k, ~1.0)
          in
            if not (Real.isFinite pivA) orelse pivA <= 1.0e~300 then false
            else
              let
                val () = if pivR <> k then swapRows (k, pivR) else ()
                val piv = get (k, k)
                fun elimRow r =
                  if r >= m then ()
                  else
                    let
                      val fac = cDiv (get (r, k), piv)
                      fun upd c =
                        if c > m then ()
                        else (set (r, c, cSub (get (r, c), cMul (fac, get (k, c)))); upd (c + 1))
                    in
                      set (r, k, (0.0, 0.0));
                      upd (k + 1);
                      elimRow (r + 1)
                    end
              in
                elimRow (k + 1);
                elim (k + 1)
              end
          end
      val _ = isCpx
    in
      if not (elim 0) then NONE
      else
        let
          val sol = Array.array (m, (0.0, 0.0))
          fun back r =
            if r < 0 then true
            else
              let
                fun sumRest (c, acc) =
                  if c >= m then acc
                  else sumRest (c + 1, cAdd (acc, cMul (get (r, c), Array.sub (sol, c))))
                val rhsR = cSub (get (r, m), sumRest (r + 1, (0.0, 0.0)))
                val diag = get (r, r)
              in
                if cAbs diag <= 1.0e~300 then false
                else
                  let val v = cDiv (rhsR, diag)
                  in
                    if not (cFinite v) then false
                    else (Array.update (sol, r, v); back (r - 1))
                  end
              end
        in
          if back (m - 1) then SOME (Array.vector sol) else NONE
        end
    end

  (* ---- Pure Immutable State Machine Representations ---- *)

  datatype cg_phase =
      CgInitAx
    | CgInitPrecond
    | CgNeedAp
    | CgNeedPrecondR
    | CgMonitor

  type cg_data = {
    phase : cg_phase,
    x : rv,
    r : rv,
    z : rv,
    p : rv,
    rho : real,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype minres_phase =
      MrInitAx
    | MrInitPrecond
    | MrNeedAv
    | MrNeedPrecondVNext
    | MrMonitor
    | MrVerifyAx of SK.stop_reason

  type minres_data = {
    phase : minres_phase,
    x : rv,
    vPrev : rv,
    vCurr : rv,
    yCurr : rv,
    vNext : rv,
    vUnit : rv,
    alpha : real,
    beta : real,
    oldb : real,
    cs : real,
    sn : real,
    dbar : real,
    epsln : real,
    phibar : real,
    wOld : rv,
    wCur : rv,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype symmlq_phase =
      SlqInitAx
    | SlqInitPrecond
    | SlqNeedAv
    | SlqNeedPrecondVNext
    | SlqMonitor
    | SlqVerifyAx of SK.stop_reason

  type symmlq_data = {
    phase : symmlq_phase,
    xL : rv,
    xBest : rv,
    wbar : rv,
    vPrev : rv,
    vCurr : rv,
    yCurr : rv,
    vNext : rv,
    vUnit : rv,
    alpha : real,
    beta : real,
    oldb : real,
    gbar : real,
    dbar : real,
    epsln : real,
    zbar : real,
    zetaOld : real,
    cs : real,
    sn : real,
    firstStep : bool,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype gmres_phase =
      GmInitAx
    | GmInitLeftPrecond
    | GmNeedRightPrecond
    | GmNeedAv
    | GmNeedLeftPrecondAv
    | GmRestartAx
    | GmMonitor

  type gmres_data = {
    phase : gmres_phase,
    x : rv,
    r : rv,
    (* Arnoldi basis V = [v_0, ..., v_j] stored reversed (head is v_j) *)
    vBasisRev : rv list,
    (* Right-preconditioned Z = [z_0, ..., z_{j-1}] stored reversed *)
    zBasisRev : rv list,
    curZ : rv,
    (* Upper Hessenberg R columns (each column j has length j+1, stored reversed) *)
    hColsRev : cpx vector list,
    (* Previous Givens rotations (cs_k, sn_k) where cs_k is real, sn_k is cpx, stored reversed *)
    givensRev : (real * cpx) list,
    (* Rotated RHS vector g[0..j] stored reversed *)
    gRev : cpx list,
    j : int,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype cgs_phase =
      CgsInitAx
    | CgsNeedPrecondP
    | CgsNeedApHat
    | CgsNeedPrecondUQ
    | CgsNeedAUQHat
    | CgsMonitor
    | CgsVerifyAx of SK.stop_reason

  type cgs_data = {
    phase : cgs_phase,
    x : rv,
    r : rv,
    rTilde : rv,
    u : rv,
    p : rv,
    pHat : rv,
    q : rv,
    uPlusQ : rv,
    uHat : rv,
    rho : cpx,
    alpha : cpx,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype bicg_phase =
      BcInitAx
    | BcNeedPrecondU of int     (* sub-step j in 0..ell-1 *)
    | BcNeedAu of int
    | BcNeedPrecondR of int
    | BcNeedAr of int
    | BcMonitor
    | BcVerifyAx of SK.stop_reason

  type bicg_data = {
    phase : bicg_phase,
    x : rv,
    x0Saved : rv,
    rTilde : rv,
    rList : rv vector,          (* length ell + 1 *)
    uList : rv vector,          (* length ell + 1 *)
    tmpVec : rv,                (* scratch for right-preconditioned vector *)
    rho : cpx,
    alpha : cpx,
    omega : cpx,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype tfqmr_phase =
      TfInitAx
    | TfNeedPrecondU
    | TfNeedAu
    | TfNeedPrecondU2
    | TfNeedAu2
    | TfMonitor
    | TfVerifyAx of SK.stop_reason

  type tfqmr_data = {
    phase : tfqmr_phase,
    x : rv,
    r0 : rv,
    rTilde : rv,
    w : rv,
    y1 : rv,
    y2 : rv,
    v : rv,
    d : rv,
    uHat : rv,
    ay1 : rv,
    ay2 : rv,
    rho : cpx,
    alpha : cpx,
    tau : real,
    theta : real,
    eta : cpx,
    iter : int,
    resNorm : real,
    histRev : real list
  }

  datatype solver_data =
      StCg of cg_data
    | StMinres of minres_data
    | StSymmlq of symmlq_data
    | StGmres of gmres_data
    | StCgs of cgs_data
    | StBicg of bicg_data
    | StTfqmr of tfqmr_data

  datatype 'a state = State of {
    ctx : 'a ctx,
    data : solver_data
  }

  datatype 'a action =
      NeedMatVec of {state : 'a state, input : 'a T.t}
    | NeedPrecond of {state : 'a state, input : 'a T.t}
    | Monitor of {state : 'a state, iteration : int, solution : 'a T.t, residualNorm : real}
    | Done of 'a SK.solve_result

  datatype 'a response =
      MatVecResult of 'a T.t
    | PrecondResult of 'a T.t
    | Continue
    | StopNow

  fun mkNeedMv (c : 'a ctx, d : solver_data, u : rv) : 'a action =
    NeedMatVec {state = State {ctx = c, data = d}, input = rvToTensor (#dt c, #isCpx c, #n c, u)}

  fun mkNeedPc (c : 'a ctx, d : solver_data, u : rv) : 'a action =
    NeedPrecond {state = State {ctx = c, data = d}, input = rvToTensor (#dt c, #isCpx c, #n c, u)}

  fun mkMon (c : 'a ctx, d : solver_data, iter : int, x : rv, rn : real) : 'a action =
    Monitor {
      state = State {ctx = c, data = d},
      iteration = iter,
      solution = rvToTensor (#dt c, #isCpx c, #n c, x),
      residualNorm = rn
    }

  fun expectMvResp (c : 'a ctx, resp : 'a response, who : string) : rv * bool =
    case resp of
      MatVecResult t =>
        let
          val () = S.checkSameDtype (#dt c, T.dtype t)
          val () =
            if T.rank t <> 1 orelse T.size t <> #n c then
              E.fail (E.DimensionMismatch,
                who ^ ": MatVecResult expected 1-D vector of length " ^ Int.toString (#n c))
            else ()
        in
          tensorToRvChecked (#isCpx c, t)
        end
    | _ => E.fail (E.InvalidOption, who ^ ": expected MatVecResult response")

  fun expectPcResp (c : 'a ctx, resp : 'a response, who : string) : rv * bool =
    case resp of
      PrecondResult t =>
        let
          val () = S.checkSameDtype (#dt c, T.dtype t)
          val () =
            if T.rank t <> 1 orelse T.size t <> #n c then
              E.fail (E.DimensionMismatch,
                who ^ ": PrecondResult expected 1-D vector of length " ^ Int.toString (#n c))
            else ()
        in
          tensorToRvChecked (#isCpx c, t)
        end
    | _ => E.fail (E.InvalidOption, who ^ ": expected PrecondResult response")

  fun isRightPrecond (c : 'a ctx) : bool =
    #usePrecond (#opts c) andalso #precondSide (#opts c) = SK.Right

  fun isLeftPrecond (c : 'a ctx) : bool =
    #usePrecond (#opts c) andalso #precondSide (#opts c) <> SK.Right

  (* ---- CG Transitions ---- *)

  fun cgStartWithR (c : 'a ctx, x : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val rNorm = vNorm (#isCpx c, #n c, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x, rNorm2, 0, SK.MaxIterReached, hist))
      else if #usePrecond opts then
        mkNeedPc (c, StCg {phase = CgInitPrecond, x = x, r = r, z = r, p = r,
                           rho = 0.0, iter = 0, resNorm = rNorm, histRev = hist}, r)
      else
        let val (rho, _) = vDot (#isCpx c, #n c, r, r)
        in
          mkNeedMv (c, StCg {phase = CgNeedAp, x = x, r = r, z = r, p = r,
                             rho = rho, iter = 0, resNorm = rNorm, histRev = hist}, r)
        end
    end

  fun stepCg (c : 'a ctx, st : cg_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
    in
      case #phase st of
        CgInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cg)")
          in
            if not ok then
              Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else
              cgStartWithR (c, #x st, vSub (#b c, ax))
          end
      | CgInitPrecond =>
          let val (z0, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Cg)")
          in
            if not ok then
              Done (makeResult (c, #x st, vNorm2 (#r st), 0, SK.NonFinite, #histRev st))
            else
              let val (rho0, _) = vDot (isCpx, n, #r st, z0)
              in
                if not (Real.isFinite rho0) then
                  Done (makeResult (c, #x st, vNorm2 (#r st), 0, SK.NonFinite, #histRev st))
                else if rho0 <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#r st), 0, SK.Breakdown "CG non-positive preconditioned residual", #histRev st))
                else
                  mkNeedMv (c, StCg {phase = CgNeedAp, x = #x st, r = #r st, z = z0, p = z0,
                                     rho = rho0, iter = 0, resNorm = #resNorm st, histRev = #histRev st}, z0)
              end
          end
      | CgNeedAp =>
          let val (q, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cg)")
          in
            if not ok then
              Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              let
                val (denom, _) = vDot (isCpx, n, #p st, q)
              in
                if not (Real.isFinite denom) then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
                else if denom <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st,
                    SK.Breakdown "CG non-positive curvature p^H A p <= 0", #histRev st))
                else
                  let
                    val alpha = #rho st / denom
                    val xNew = vAxpy (isCpx, n, (alpha, 0.0), #p st, #x st)
                    val rNew = vAxpy (isCpx, n, (~alpha, 0.0), q, #r st)
                    val nextIt = #iter st + 1
                    val rNorm = vNorm (isCpx, n, #normType opts, rNew)
                    val rNorm2 = vNorm2 rNew
                    val hist' = rNorm2 :: #histRev st
                    fun proceed () =
                      if not (Real.isFinite rNorm) then
                        Done (makeResult (c, xNew, rNorm2, nextIt, SK.NonFinite, hist'))
                      else if rNorm <= tolThreshold (c, xNew) then
                        Done (makeResult (c, xNew, rNorm2, nextIt, SK.Converged, hist'))
                      else if nextIt >= #maxIter opts then
                        Done (makeResult (c, xNew, rNorm2, nextIt, SK.MaxIterReached, hist'))
                      else if #usePrecond opts then
                        mkNeedPc (c, StCg {phase = CgNeedPrecondR, x = xNew, r = rNew, z = #z st,
                                           p = #p st, rho = #rho st, iter = nextIt,
                                           resNorm = rNorm, histRev = hist'}, rNew)
                      else
                        let
                          val (rhoNew, _) = vDot (isCpx, n, rNew, rNew)
                          val beta = rhoNew / #rho st
                          val pNew = vAxpy (isCpx, n, (beta, 0.0), #p st, rNew)
                        in
                          mkNeedMv (c, StCg {phase = CgNeedAp, x = xNew, r = rNew, z = rNew,
                                             p = pNew, rho = rhoNew, iter = nextIt,
                                             resNorm = rNorm, histRev = hist'}, pNew)
                        end
                  in
                    if #monitor opts andalso Real.isFinite rNorm then
                      mkMon (c, StCg {phase = CgMonitor, x = xNew, r = rNew, z = #z st,
                                      p = #p st, rho = #rho st, iter = nextIt,
                                      resNorm = rNorm, histRev = hist'}, nextIt, xNew, rNorm)
                    else
                      proceed ()
                  end
              end
          end
      | CgMonitor =>
          (case resp of
             StopNow =>
               Done (makeResult (c, #x st, vNorm2 (#r st), #iter st,
                 if #resNorm st <= tolThreshold (c, #x st) then SK.Converged else SK.MaxIterReached,
                 #histRev st))
           | Continue =>
               if #resNorm st <= tolThreshold (c, #x st) then
                 Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.Converged, #histRev st))
               else if #iter st >= #maxIter opts then
                 Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.MaxIterReached, #histRev st))
               else if #usePrecond opts then
                 mkNeedPc (c, StCg {phase = CgNeedPrecondR, x = #x st, r = #r st, z = #z st,
                                    p = #p st, rho = #rho st, iter = #iter st,
                                    resNorm = #resNorm st, histRev = #histRev st}, #r st)
               else
                 let
                   val (rhoNew, _) = vDot (isCpx, n, #r st, #r st)
                   val beta = rhoNew / #rho st
                   val pNew = vAxpy (isCpx, n, (beta, 0.0), #p st, #r st)
                 in
                   mkNeedMv (c, StCg {phase = CgNeedAp, x = #x st, r = #r st, z = #r st,
                                      p = pNew, rho = rhoNew, iter = #iter st,
                                      resNorm = #resNorm st, histRev = #histRev st}, pNew)
                 end
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Cg): expected Continue or StopNow"))
      | CgNeedPrecondR =>
          let val (zNew, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Cg)")
          in
            if not ok then
              Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              let
                val (rhoNew, _) = vDot (isCpx, n, #r st, zNew)
              in
                if not (Real.isFinite rhoNew) then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
                else if rhoNew <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st,
                    SK.Breakdown "CG non-positive preconditioned residual", #histRev st))
                else
                  let
                    val beta = rhoNew / #rho st
                    val pNew = vAxpy (isCpx, n, (beta, 0.0), #p st, zNew)
                  in
                    mkNeedMv (c, StCg {phase = CgNeedAp, x = #x st, r = #r st, z = zNew,
                                       p = pNew, rho = rhoNew, iter = #iter st,
                                       resNorm = #resNorm st, histRev = #histRev st}, pNew)
                  end
              end
          end
    end

  (* ---- MINRES Transitions (Paige-Saunders) ---- *)

  fun minresStartWithR (c : 'a ctx, x : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val z0 = vZeros (isCpx, n)
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x, rNorm2, 0, SK.MaxIterReached, hist))
      else if #usePrecond opts then
        mkNeedPc (c, StMinres {
          phase = MrInitPrecond, x = x, vPrev = z0, vCurr = r, yCurr = z0,
          vNext = z0, vUnit = z0, alpha = 0.0, beta = 0.0, oldb = 0.0,
          cs = ~1.0, sn = 0.0, dbar = 0.0, epsln = 0.0, phibar = rNorm2,
          wOld = z0, wCur = z0, iter = 0, resNorm = rNorm, histRev = hist
        }, r)
      else
        let
          val beta1 = rNorm2
          val vUnit = vScale (isCpx, n, (1.0 / beta1, 0.0), r)
        in
          mkNeedMv (c, StMinres {
            phase = MrNeedAv, x = x, vPrev = z0, vCurr = r, yCurr = r,
            vNext = z0, vUnit = vUnit, alpha = 0.0, beta = beta1, oldb = 0.0,
            cs = ~1.0, sn = 0.0, dbar = 0.0, epsln = 0.0, phibar = beta1,
            wOld = z0, wCur = z0, iter = 0, resNorm = rNorm, histRev = hist
          }, vUnit)
        end
    end

  fun minresFinishStep (c : 'a ctx, st : minres_data, yNext : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val (vy, _) = vDot (isCpx, n, #vNext st, yNext)
    in
      if not (Real.isFinite vy) then
        Done (makeResult (c, #x st, Real.abs (#phibar st), #iter st, SK.NonFinite, #histRev st))
      else if vy < ~1.0e~14 * (#beta st * #beta st + 1.0) then
        Done (makeResult (c, #x st, Real.abs (#phibar st), #iter st,
          SK.Breakdown "MINRES indefinite preconditioner", #histRev st))
      else
        let
          val betaNext = if vy <= 0.0 then 0.0 else Math.sqrt vy
          val oldeps = #epsln st
          val delta = #cs st * #dbar st + #sn st * #alpha st
          val gbar = #sn st * #dbar st - #cs st * #alpha st
          val epslnNew = #sn st * betaNext
          val dbarNew = ~(#cs st) * betaNext
          val gamma = S.hypot (gbar, betaNext)
        in
          if not (Real.isFinite gamma) then
            Done (makeResult (c, #x st, Real.abs (#phibar st), #iter st, SK.NonFinite, #histRev st))
          else if gamma <= 1.0e~300 then
            mkNeedMv (c, StMinres {
              phase = MrVerifyAx SK.Converged, x = #x st, vPrev = #vPrev st, vCurr = #vCurr st,
              yCurr = #yCurr st, vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st,
              beta = betaNext, oldb = #beta st, cs = #cs st, sn = #sn st, dbar = dbarNew,
              epsln = epslnNew, phibar = #phibar st, wOld = #wOld st, wCur = #wCur st,
              iter = #iter st + 1, resNorm = Real.abs (#phibar st), histRev = #histRev st
            }, #x st)
          else
            let
              val csNew = gbar / gamma
              val snNew = betaNext / gamma
              val phi = csNew * #phibar st
              val phibarNew = snNew * #phibar st
              val t1 = vAxpy (isCpx, n, (~oldeps, 0.0), #wOld st, #vUnit st)
              val t2 = vAxpy (isCpx, n, (~delta, 0.0), #wCur st, t1)
              val wNew = vScale (isCpx, n, (1.0 / gamma, 0.0), t2)
              val xNew = vAxpy (isCpx, n, (phi, 0.0), wNew, #x st)
              val nextIt = #iter st + 1
              val estNorm = Real.abs phibarNew
              val hist' = estNorm :: #histRev st
              val nextData = {
                phase = MrMonitor, x = xNew, vPrev = #vCurr st, vCurr = #vNext st,
                yCurr = yNext, vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st,
                beta = betaNext, oldb = #beta st, cs = csNew, sn = snNew, dbar = dbarNew,
                epsln = epslnNew, phibar = phibarNew, wOld = #wCur st, wCur = wNew,
                iter = nextIt, resNorm = estNorm, histRev = hist'
              }
              fun continueAfter () =
                if betaNext <= 1.0e~300 orelse estNorm <= tolThreshold (c, xNew) then
                  mkNeedMv (c, StMinres {
                    phase = MrVerifyAx SK.Converged, x = xNew, vPrev = #vCurr st, vCurr = #vNext st,
                    yCurr = yNext, vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st,
                    beta = betaNext, oldb = #beta st, cs = csNew, sn = snNew, dbar = dbarNew,
                    epsln = epslnNew, phibar = phibarNew, wOld = #wCur st, wCur = wNew,
                    iter = nextIt, resNorm = estNorm, histRev = hist'
                  }, xNew)
                else if nextIt >= #maxIter opts then
                  mkNeedMv (c, StMinres {
                    phase = MrVerifyAx SK.MaxIterReached, x = xNew, vPrev = #vCurr st, vCurr = #vNext st,
                    yCurr = yNext, vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st,
                    beta = betaNext, oldb = #beta st, cs = csNew, sn = snNew, dbar = dbarNew,
                    epsln = epslnNew, phibar = phibarNew, wOld = #wCur st, wCur = wNew,
                    iter = nextIt, resNorm = estNorm, histRev = hist'
                  }, xNew)
                else
                  let val vU = vScale (isCpx, n, (1.0 / betaNext, 0.0), yNext)
                  in
                    mkNeedMv (c, StMinres {
                      phase = MrNeedAv, x = xNew, vPrev = #vCurr st, vCurr = #vNext st,
                      yCurr = yNext, vNext = #vNext st, vUnit = vU, alpha = #alpha st,
                      beta = betaNext, oldb = #beta st, cs = csNew, sn = snNew, dbar = dbarNew,
                      epsln = epslnNew, phibar = phibarNew, wOld = #wCur st, wCur = wNew,
                      iter = nextIt, resNorm = estNorm, histRev = hist'
                    }, vU)
                  end
            in
              if #monitor opts then
                mkMon (c, StMinres nextData, nextIt, xNew, estNorm)
              else
                continueAfter ()
            end
        end
    end

  fun stepMinres (c : 'a ctx, st : minres_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
    in
      case #phase st of
        MrInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Minres)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else minresStartWithR (c, #x st, vSub (#b c, ax))
          end
      | MrInitPrecond =>
          let val (y0, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Minres)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#vCurr st), 0, SK.NonFinite, #histRev st))
            else
              let val (vy, _) = vDot (isCpx, n, #vCurr st, y0)
              in
                if not (Real.isFinite vy) then
                  Done (makeResult (c, #x st, vNorm2 (#vCurr st), 0, SK.NonFinite, #histRev st))
                else if vy <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#vCurr st), 0,
                    SK.Breakdown "MINRES non-positive preconditioner", #histRev st))
                else
                  let
                    val beta1 = Math.sqrt vy
                    val vU = vScale (isCpx, n, (1.0 / beta1, 0.0), y0)
                  in
                    mkNeedMv (c, StMinres {
                      phase = MrNeedAv, x = #x st, vPrev = #vPrev st, vCurr = #vCurr st,
                      yCurr = y0, vNext = #vNext st, vUnit = vU, alpha = 0.0,
                      beta = beta1, oldb = 0.0, cs = ~1.0, sn = 0.0, dbar = 0.0,
                      epsln = 0.0, phibar = beta1, wOld = #wOld st, wCur = #wCur st,
                      iter = 0, resNorm = #resNorm st, histRev = #histRev st
                    }, vU)
                  end
              end
          end
      | MrNeedAv =>
          let val (av, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Minres)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val (alpha, _) = vDot (isCpx, n, #vUnit st, av)
                val v1 =
                  if #oldb st > 0.0 then
                    vAxpy (isCpx, n, (~(#beta st / #oldb st), 0.0), #vPrev st, av)
                  else av
                val vNext = vAxpy (isCpx, n, (~(alpha / #beta st), 0.0), #vCurr st, v1)
                val st' = {
                  phase = MrNeedPrecondVNext, x = #x st, vPrev = #vPrev st, vCurr = #vCurr st,
                  yCurr = #yCurr st, vNext = vNext, vUnit = #vUnit st, alpha = alpha,
                  beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                  dbar = #dbar st, epsln = #epsln st, phibar = #phibar st,
                  wOld = #wOld st, wCur = #wCur st, iter = #iter st,
                  resNorm = #resNorm st, histRev = #histRev st
                }
              in
                if #usePrecond opts then mkNeedPc (c, StMinres st', vNext)
                else minresFinishStep (c, st', vNext)
              end
          end
      | MrNeedPrecondVNext =>
          let val (yNext, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Minres)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else minresFinishStep (c, st, yNext)
          end
      | MrMonitor =>
          (case resp of
             StopNow =>
               mkNeedMv (c, StMinres {
                 phase = MrVerifyAx SK.MaxIterReached, x = #x st, vPrev = #vPrev st,
                 vCurr = #vCurr st, yCurr = #yCurr st, vNext = #vNext st, vUnit = #vUnit st,
                 alpha = #alpha st, beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                 dbar = #dbar st, epsln = #epsln st, phibar = #phibar st, wOld = #wOld st,
                 wCur = #wCur st, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
               }, #x st)
           | Continue =>
               if #beta st <= 1.0e~300 orelse #resNorm st <= tolThreshold (c, #x st) then
                 mkNeedMv (c, StMinres {
                   phase = MrVerifyAx SK.Converged, x = #x st, vPrev = #vPrev st,
                   vCurr = #vCurr st, yCurr = #yCurr st, vNext = #vNext st, vUnit = #vUnit st,
                   alpha = #alpha st, beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                   dbar = #dbar st, epsln = #epsln st, phibar = #phibar st, wOld = #wOld st,
                   wCur = #wCur st, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                 }, #x st)
               else if #iter st >= #maxIter opts then
                 mkNeedMv (c, StMinres {
                   phase = MrVerifyAx SK.MaxIterReached, x = #x st, vPrev = #vPrev st,
                   vCurr = #vCurr st, yCurr = #yCurr st, vNext = #vNext st, vUnit = #vUnit st,
                   alpha = #alpha st, beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                   dbar = #dbar st, epsln = #epsln st, phibar = #phibar st, wOld = #wOld st,
                   wCur = #wCur st, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                 }, #x st)
               else
                 let val vU = vScale (isCpx, n, (1.0 / #beta st, 0.0), #yCurr st)
                 in
                   mkNeedMv (c, StMinres {
                     phase = MrNeedAv, x = #x st, vPrev = #vPrev st, vCurr = #vCurr st,
                     yCurr = #yCurr st, vNext = #vNext st, vUnit = vU, alpha = #alpha st,
                     beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                     dbar = #dbar st, epsln = #epsln st, phibar = #phibar st, wOld = #wOld st,
                     wCur = #wCur st, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                   }, vU)
                 end
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Minres): expected Continue or StopNow"))
      | MrVerifyAx reason =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Minres)")
          in
            if not ok then
              Done (makeResult (c, #x st, Real.posInf, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val rTrue = vSub (#b c, ax)
                val rN = vNorm (isCpx, n, #normType opts, rTrue)
                val rN2 = vNorm2 rTrue
                val finalReason =
                  if rN <= tolThreshold (c, #x st) then SK.Converged
                  else if reason = SK.Converged andalso #beta st > 1.0e~300 andalso #iter st < #maxIter opts then
                    (* Residual estimate was optimistic under preconditioning; keep stepping *)
                    SK.Stagnated
                  else reason
              in
                if finalReason = SK.Stagnated then
                  let val vU = vScale (isCpx, n, (1.0 / #beta st, 0.0), #yCurr st)
                  in
                    mkNeedMv (c, StMinres {
                      phase = MrNeedAv, x = #x st, vPrev = #vPrev st, vCurr = #vCurr st,
                      yCurr = #yCurr st, vNext = #vNext st, vUnit = vU, alpha = #alpha st,
                      beta = #beta st, oldb = #oldb st, cs = #cs st, sn = #sn st,
                      dbar = #dbar st, epsln = #epsln st, phibar = #phibar st, wOld = #wOld st,
                      wCur = #wCur st, iter = #iter st, resNorm = rN, histRev = #histRev st
                    }, vU)
                  end
                else
                  Done (makeResult (c, #x st, rN2, #iter st, finalReason, #histRev st))
              end
          end
    end

  (* ---- SYMMLQ Transitions (Paige-Saunders) ---- *)

  fun symmlqStartWithR (c : 'a ctx, x : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val z0 = vZeros (isCpx, n)
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x, rNorm2, 0, SK.MaxIterReached, hist))
      else if #usePrecond opts then
        mkNeedPc (c, StSymmlq {
          phase = SlqInitPrecond, xL = x, xBest = x, wbar = z0, vPrev = z0,
          vCurr = r, yCurr = z0, vNext = z0, vUnit = z0, alpha = 0.0,
          beta = 0.0, oldb = 0.0, gbar = 0.0, dbar = 0.0, epsln = 0.0,
          zbar = 0.0, zetaOld = 0.0, cs = ~1.0, sn = 0.0, firstStep = true,
          iter = 0, resNorm = rNorm, histRev = hist
        }, r)
      else
        let
          val beta1 = rNorm2
          val vU = vScale (isCpx, n, (1.0 / beta1, 0.0), r)
        in
          mkNeedMv (c, StSymmlq {
            phase = SlqNeedAv, xL = x, xBest = x, wbar = vU, vPrev = z0,
            vCurr = r, yCurr = r, vNext = z0, vUnit = vU, alpha = 0.0,
            beta = beta1, oldb = 0.0, gbar = 0.0, dbar = 0.0, epsln = 0.0,
            zbar = beta1, zetaOld = 0.0, cs = ~1.0, sn = 0.0, firstStep = true,
            iter = 0, resNorm = rNorm, histRev = hist
          }, vU)
        end
    end

  fun symmlqFinishStep (c : 'a ctx, st : symmlq_data, yNext : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val (vy, _) = vDot (isCpx, n, #vNext st, yNext)
    in
      if not (Real.isFinite vy) then
        Done (makeResult (c, #xBest st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
      else if vy < ~1.0e~14 * (#beta st * #beta st + 1.0) then
        Done (makeResult (c, #xBest st, #resNorm st, #iter st,
          SK.Breakdown "SYMMLQ indefinite preconditioner", #histRev st))
      else
        let
          val betaNext = if vy <= 0.0 then 0.0 else Math.sqrt vy
          val vNextU =
            if betaNext > 1.0e~300 then vScale (isCpx, n, (1.0 / betaNext, 0.0), yNext)
            else vZeros (isCpx, n)
          val (gbarCur, zbarCur, epsCur, dbarCur) =
            if #firstStep st then
              (#alpha st, #zbar st, 0.0, betaNext)
            else
              let
                val delta = #cs st * #dbar st + #sn st * #alpha st
                val gbarN = #sn st * #dbar st - #cs st * #alpha st
                val epsN = #sn st * betaNext
                val dbarN = ~(#cs st) * betaNext
                val zbarN = ~(delta * #zetaOld st + #epsln st * 0.0)
                (* Note: zeta_{k-2} term is handled via stored epslnOld below! *)
              in
                (gbarN, zbarN, epsN, dbarN)
              end
          (* Wait: let's keep exact 2-step recurrence (epsOld * zetaPrev2 + delta * zetaPrev1)
             using epsln field for epsOld*zetaPrev2 directly! *)
          val zbarExact =
            if #firstStep st then #zbar st
            else
              let val delta = #cs st * #dbar st + #sn st * #alpha st
              in ~(delta * #zetaOld st + #epsln st) end
          val gamma = S.hypot (gbarCur, betaNext)
        in
          if not (Real.isFinite gamma) then
            Done (makeResult (c, #xBest st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
          else if gamma <= 1.0e~300 then
            mkNeedMv (c, StSymmlq {
              phase = SlqVerifyAx SK.Converged, xL = #xL st, xBest = #xBest st,
              wbar = #wbar st, vPrev = #vCurr st, vCurr = #vNext st, yCurr = yNext,
              vNext = #vNext st, vUnit = vNextU, alpha = #alpha st, beta = betaNext,
              oldb = #beta st, gbar = gbarCur, dbar = dbarCur, epsln = 0.0,
              zbar = zbarExact, zetaOld = 0.0, cs = #cs st, sn = #sn st,
              firstStep = false, iter = #iter st + 1, resNorm = 0.0, histRev = #histRev st
            }, #xBest st)
          else
            let
              val csNew = gbarCur / gamma
              val snNew = betaNext / gamma
              val zeta = zbarExact / gamma
              (* w = csNew * wbar + snNew * vNextU; wbarNew = snNew * wbar - csNew * vNextU *)
              val w = vAxpby (isCpx, n, (csNew, 0.0), #wbar st, (snNew, 0.0), vNextU)
              val wbarNew = vAxpby (isCpx, n, (snNew, 0.0), #wbar st, (~csNew, 0.0), vNextU)
              val xLNew = vAxpy (isCpx, n, (zeta, 0.0), w, #xL st)
              (* CG point xC = xL + (zbar / gbar) * wbar when |gbar| > 0 *)
              val lqNorm = Real.abs (snNew * zbarExact)
              val (xBest, estNorm) =
                if Real.abs gbarCur > 1.0e~12 * gamma then
                  let
                    val xC = vAxpy (isCpx, n, (zbarExact / gbarCur, 0.0), #wbar st, #xL st)
                    val cgNorm = Real.abs (betaNext * (zbarExact / gbarCur))
                  in
                    if cgNorm < lqNorm then (xC, cgNorm) else (xLNew, lqNorm)
                  end
                else (xLNew, lqNorm)
              val nextIt = #iter st + 1
              val hist' = estNorm :: #histRev st
              (* Row k+1 has L_{k+1, k-1} = eps_{k+1} = sn_{k-1} * beta_{k+1} multiplying zeta_{k-1} (= #zetaOld st). *)
              val epsZetaNext = epsCur * (#zetaOld st)
              val nextSt = {
                phase = SlqMonitor, xL = xLNew, xBest = xBest, wbar = wbarNew,
                vPrev = #vCurr st, vCurr = #vNext st, yCurr = yNext, vNext = #vNext st,
                vUnit = vNextU, alpha = #alpha st, beta = betaNext, oldb = #beta st,
                gbar = gbarCur, dbar = dbarCur, epsln = epsZetaNext, zbar = zbarExact,
                zetaOld = zeta, cs = csNew, sn = snNew, firstStep = false,
                iter = nextIt, resNorm = estNorm, histRev = hist'
              }
              fun continueAfter () =
                if betaNext <= 1.0e~300 orelse estNorm <= tolThreshold (c, xBest) then
                  mkNeedMv (c, StSymmlq {
                    phase = SlqVerifyAx SK.Converged, xL = xLNew, xBest = xBest, wbar = wbarNew,
                    vPrev = #vCurr st, vCurr = #vNext st, yCurr = yNext, vNext = #vNext st,
                    vUnit = vNextU, alpha = #alpha st, beta = betaNext, oldb = #beta st,
                    gbar = gbarCur, dbar = dbarCur, epsln = epsZetaNext, zbar = zbarExact,
                    zetaOld = zeta, cs = csNew, sn = snNew, firstStep = false,
                    iter = nextIt, resNorm = estNorm, histRev = hist'
                  }, xBest)
                else if nextIt >= #maxIter opts then
                  mkNeedMv (c, StSymmlq {
                    phase = SlqVerifyAx SK.MaxIterReached, xL = xLNew, xBest = xBest, wbar = wbarNew,
                    vPrev = #vCurr st, vCurr = #vNext st, yCurr = yNext, vNext = #vNext st,
                    vUnit = vNextU, alpha = #alpha st, beta = betaNext, oldb = #beta st,
                    gbar = gbarCur, dbar = dbarCur, epsln = epsZetaNext, zbar = zbarExact,
                    zetaOld = zeta, cs = csNew, sn = snNew, firstStep = false,
                    iter = nextIt, resNorm = estNorm, histRev = hist'
                  }, xBest)
                else
                  mkNeedMv (c, StSymmlq {
                    phase = SlqNeedAv, xL = xLNew, xBest = xBest, wbar = wbarNew,
                    vPrev = #vCurr st, vCurr = #vNext st, yCurr = yNext, vNext = #vNext st,
                    vUnit = vNextU, alpha = #alpha st, beta = betaNext, oldb = #beta st,
                    gbar = gbarCur, dbar = dbarCur, epsln = epsZetaNext, zbar = zbarExact,
                    zetaOld = zeta, cs = csNew, sn = snNew, firstStep = false,
                    iter = nextIt, resNorm = estNorm, histRev = hist'
                  }, vNextU)
            in
              if #monitor opts then
                mkMon (c, StSymmlq nextSt, nextIt, xBest, estNorm)
              else
                continueAfter ()
            end
        end
    end

  fun stepSymmlq (c : 'a ctx, st : symmlq_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
    in
      case #phase st of
        SlqInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Symmlq)")
          in
            if not ok then Done (makeResult (c, #xL st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else symmlqStartWithR (c, #xL st, vSub (#b c, ax))
          end
      | SlqInitPrecond =>
          let val (y0, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Symmlq)")
          in
            if not ok then Done (makeResult (c, #xL st, vNorm2 (#vCurr st), 0, SK.NonFinite, #histRev st))
            else
              let val (vy, _) = vDot (isCpx, n, #vCurr st, y0)
              in
                if not (Real.isFinite vy) then
                  Done (makeResult (c, #xL st, vNorm2 (#vCurr st), 0, SK.NonFinite, #histRev st))
                else if vy <= 1.0e~300 then
                  Done (makeResult (c, #xL st, vNorm2 (#vCurr st), 0,
                    SK.Breakdown "SYMMLQ non-positive preconditioner", #histRev st))
                else
                  let
                    val beta1 = Math.sqrt vy
                    val vU = vScale (isCpx, n, (1.0 / beta1, 0.0), y0)
                  in
                    mkNeedMv (c, StSymmlq {
                      phase = SlqNeedAv, xL = #xL st, xBest = #xBest st, wbar = vU,
                      vPrev = #vPrev st, vCurr = #vCurr st, yCurr = y0, vNext = #vNext st,
                      vUnit = vU, alpha = 0.0, beta = beta1, oldb = 0.0, gbar = 0.0,
                      dbar = 0.0, epsln = 0.0, zbar = beta1, zetaOld = 0.0, cs = ~1.0,
                      sn = 0.0, firstStep = true, iter = 0, resNorm = #resNorm st,
                      histRev = #histRev st
                    }, vU)
                  end
              end
          end
      | SlqNeedAv =>
          let val (av, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Symmlq)")
          in
            if not ok then Done (makeResult (c, #xBest st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val (alpha, _) = vDot (isCpx, n, #vUnit st, av)
                val v1 =
                  if #oldb st > 0.0 then
                    vAxpy (isCpx, n, (~(#beta st / #oldb st), 0.0), #vPrev st, av)
                  else av
                val vNext = vAxpy (isCpx, n, (~(alpha / #beta st), 0.0), #vCurr st, v1)
                val st' = {
                  phase = SlqNeedPrecondVNext, xL = #xL st, xBest = #xBest st, wbar = #wbar st,
                  vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st, vNext = vNext,
                  vUnit = #vUnit st, alpha = alpha, beta = #beta st, oldb = #oldb st,
                  gbar = #gbar st, dbar = #dbar st, epsln = #epsln st, zbar = #zbar st,
                  zetaOld = #zetaOld st, cs = #cs st, sn = #sn st, firstStep = #firstStep st,
                  iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                }
              in
                if #usePrecond opts then mkNeedPc (c, StSymmlq st', vNext)
                else symmlqFinishStep (c, st', vNext)
              end
          end
      | SlqNeedPrecondVNext =>
          let val (yNext, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Symmlq)")
          in
            if not ok then Done (makeResult (c, #xBest st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else symmlqFinishStep (c, st, yNext)
          end
      | SlqMonitor =>
          (case resp of
             StopNow =>
               mkNeedMv (c, StSymmlq {
                 phase = SlqVerifyAx SK.MaxIterReached, xL = #xL st, xBest = #xBest st,
                 wbar = #wbar st, vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st,
                 vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st, beta = #beta st,
                 oldb = #oldb st, gbar = #gbar st, dbar = #dbar st, epsln = #epsln st,
                 zbar = #zbar st, zetaOld = #zetaOld st, cs = #cs st, sn = #sn st,
                 firstStep = #firstStep st, iter = #iter st, resNorm = #resNorm st,
                 histRev = #histRev st
               }, #xBest st)
           | Continue =>
               if #beta st <= 1.0e~300 orelse #resNorm st <= tolThreshold (c, #xBest st) then
                 mkNeedMv (c, StSymmlq {
                   phase = SlqVerifyAx SK.Converged, xL = #xL st, xBest = #xBest st,
                   wbar = #wbar st, vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st,
                   vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st, beta = #beta st,
                   oldb = #oldb st, gbar = #gbar st, dbar = #dbar st, epsln = #epsln st,
                   zbar = #zbar st, zetaOld = #zetaOld st, cs = #cs st, sn = #sn st,
                   firstStep = #firstStep st, iter = #iter st, resNorm = #resNorm st,
                   histRev = #histRev st
                 }, #xBest st)
               else if #iter st >= #maxIter opts then
                 mkNeedMv (c, StSymmlq {
                   phase = SlqVerifyAx SK.MaxIterReached, xL = #xL st, xBest = #xBest st,
                   wbar = #wbar st, vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st,
                   vNext = #vNext st, vUnit = #vUnit st, alpha = #alpha st, beta = #beta st,
                   oldb = #oldb st, gbar = #gbar st, dbar = #dbar st, epsln = #epsln st,
                   zbar = #zbar st, zetaOld = #zetaOld st, cs = #cs st, sn = #sn st,
                   firstStep = #firstStep st, iter = #iter st, resNorm = #resNorm st,
                   histRev = #histRev st
                 }, #xBest st)
               else
                 mkNeedMv (c, StSymmlq {
                   phase = SlqNeedAv, xL = #xL st, xBest = #xBest st, wbar = #wbar st,
                   vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st, vNext = #vNext st,
                   vUnit = #vUnit st, alpha = #alpha st, beta = #beta st, oldb = #oldb st,
                   gbar = #gbar st, dbar = #dbar st, epsln = #epsln st, zbar = #zbar st,
                   zetaOld = #zetaOld st, cs = #cs st, sn = #sn st, firstStep = #firstStep st,
                   iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                 }, #vUnit st)
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Symmlq): expected Continue or StopNow"))
      | SlqVerifyAx reason =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Symmlq)")
          in
            if not ok then
              Done (makeResult (c, #xBest st, Real.posInf, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val rTrue = vSub (#b c, ax)
                val rN = vNorm (isCpx, n, #normType opts, rTrue)
                val rN2 = vNorm2 rTrue
              in
                if rN <= tolThreshold (c, #xBest st) then
                  Done (makeResult (c, #xBest st, rN2, #iter st, SK.Converged, #histRev st))
                else if reason = SK.Converged andalso #beta st > 1.0e~300 andalso #iter st < #maxIter opts then
                  mkNeedMv (c, StSymmlq {
                    phase = SlqNeedAv, xL = #xL st, xBest = #xBest st, wbar = #wbar st,
                    vPrev = #vPrev st, vCurr = #vCurr st, yCurr = #yCurr st, vNext = #vNext st,
                    vUnit = #vUnit st, alpha = #alpha st, beta = #beta st, oldb = #oldb st,
                    gbar = #gbar st, dbar = #dbar st, epsln = #epsln st, zbar = #zbar st,
                    zetaOld = #zetaOld st, cs = #cs st, sn = #sn st, firstStep = #firstStep st,
                    iter = #iter st, resNorm = rN, histRev = #histRev st
                  }, #vUnit st)
                else
                  Done (makeResult (c, #xBest st, rN2, #iter st, reason, #histRev st))
              end
          end
    end

  (* ---- Restarted GMRES(m) Transitions (2-pass MGS + Givens) ---- *)

  fun gmresSolveX (c : 'a ctx, x : rv, vBasisRev : rv list, zBasisRev : rv list,
                   hColsRev : cpx vector list, gRev : cpx list, j : int) : rv =
    if j <= 0 then x
    else
      let
        val isCpx = #isCpx c
        val n = #n c
        val cols = Vector.fromList (List.rev hColsRev)
        val gVec = Vector.fromList (List.rev gRev)
        val y = Array.array (j, (0.0, 0.0))
        fun back k =
          if k < 0 then ()
          else
            let
              fun sumUpper (l, acc) =
                if l >= j then acc
                else
                  let val hkl = Vector.sub (Vector.sub (cols, l), k)
                  in sumUpper (l + 1, cAdd (acc, cMul (hkl, Array.sub (y, l)))) end
              val rhs = cSub (Vector.sub (gVec, k), sumUpper (k + 1, (0.0, 0.0)))
              val diag = Vector.sub (Vector.sub (cols, k), k)
              val yk = if cAbs diag > 1.0e~300 then cDiv (rhs, diag) else (0.0, 0.0)
            in
              Array.update (y, k, yk);
              back (k - 1)
            end
        val () = back (j - 1)
        val basis =
          if isRightPrecond c then Vector.fromList (List.rev zBasisRev)
          else Vector.fromList (List.take (List.rev vBasisRev, j))
        fun accum (k, acc) =
          if k >= j then acc
          else accum (k + 1, vAxpy (isCpx, n, Array.sub (y, k), Vector.sub (basis, k), acc))
      in
        accum (0, x)
      end

  fun gmresStartCycle (c : 'a ctx, x : rv, r : rv, iter : int, histRev : real list) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, iter, SK.NonFinite, histRev))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, iter, SK.Converged, histRev))
      else if iter >= #maxIter opts then
        Done (makeResult (c, x, rNorm2, iter, SK.MaxIterReached, histRev))
      else if isLeftPrecond c then
        mkNeedPc (c, StGmres {
          phase = GmInitLeftPrecond, x = x, r = r, vBasisRev = [], zBasisRev = [],
          curZ = vZeros (isCpx, n), hColsRev = [], givensRev = [], gRev = [],
          j = 0, iter = iter, resNorm = rNorm, histRev = histRev
        }, r)
      else
        let
          val beta = rNorm2
          val v0 = vScale (isCpx, n, (1.0 / beta, 0.0), r)
        in
          if isRightPrecond c then
            mkNeedPc (c, StGmres {
              phase = GmNeedRightPrecond, x = x, r = r, vBasisRev = [v0], zBasisRev = [],
              curZ = v0, hColsRev = [], givensRev = [], gRev = [(beta, 0.0)],
              j = 0, iter = iter, resNorm = rNorm, histRev = histRev
            }, v0)
          else
            mkNeedMv (c, StGmres {
              phase = GmNeedAv, x = x, r = r, vBasisRev = [v0], zBasisRev = [],
              curZ = v0, hColsRev = [], givensRev = [], gRev = [(beta, 0.0)],
              j = 0, iter = iter, resNorm = rNorm, histRev = histRev
            }, v0)
        end
    end

  fun gmresArnoldiStep (c : 'a ctx, st : gmres_data, wIn : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val j = #j st
      val vBasis = Vector.fromList (List.rev (#vBasisRev st))
      val hCol = Array.array (j + 2, (0.0, 0.0))
      (* 2-pass Modified Gram-Schmidt reorthogonalization *)
      fun mgsPass (w : rv) : rv =
        let
          fun lp (i, curW) =
            if i > j then curW
            else
              let
                val vi = Vector.sub (vBasis, i)
                val hij = vDot (isCpx, n, vi, curW)
                val () = Array.update (hCol, i, cAdd (Array.sub (hCol, i), hij))
              in
                lp (i + 1, vAxpy (isCpx, n, cNeg hij, vi, curW))
              end
        in lp (0, w) end
      val w1 = mgsPass wIn
      val w2 = mgsPass w1
      val hNext = vNorm2 w2
      val () = Array.update (hCol, j + 1, (hNext, 0.0))
      (* Apply prior Givens rotations to hCol[0..j+1] *)
      val priorGiv = Vector.fromList (List.rev (#givensRev st))
      fun applyPrior i =
        if i >= j then ()
        else
          let
            val (cs, sn) = Vector.sub (priorGiv, i)
            val hi = Array.sub (hCol, i)
            val hi1 = Array.sub (hCol, i + 1)
            val newHi = cAdd (cMul ((cs, 0.0), hi), cMul (sn, hi1))
            val newHi1 = cSub (cMul ((cs, 0.0), hi1), cMul (cConj sn, hi))
          in
            Array.update (hCol, i, newHi);
            Array.update (hCol, i + 1, newHi1);
            applyPrior (i + 1)
          end
      val () = applyPrior 0
      (* Compute new Givens rotation eliminating hCol[j+1] *)
      val a = Array.sub (hCol, j)
      val b = Array.sub (hCol, j + 1)
      val absA = cAbs a
      val absB = cAbs b
      val denom = S.hypot (absA, absB)
      val (csJ, snJ, rDiag) =
        if denom <= 1.0e~300 then (1.0, (0.0, 0.0), (0.0, 0.0))
        else if absA <= 1.0e~300 then (0.0, cDiv (cConj b, (absB, 0.0)), (absB, 0.0))
        else
          let
            val cs = absA / denom
            val signA = cDiv (a, (absA, 0.0))
            val sn = cMul (signA, cDiv (cConj b, (denom, 0.0)))
          in
            (cs, sn, cMul (signA, (denom, 0.0)))
          end
      val () = Array.update (hCol, j, rDiag)
      val () = Array.update (hCol, j + 1, (0.0, 0.0))
      val gJ = hd (#gRev st)
      val gJNew = cMul ((csJ, 0.0), gJ)
      val gNext = cNeg (cMul (cConj snJ, gJ))
      val gRev' = gNext :: gJNew :: tl (#gRev st)
      val hColsRev' = Vector.tabulate (j + 1, fn i => Array.sub (hCol, i)) :: #hColsRev st
      val givensRev' = (csJ, snJ) :: #givensRev st
      val zBasisRev' = if isRightPrecond c then #curZ st :: #zBasisRev st else #zBasisRev st
      val vNext =
        if hNext > 1.0e~300 then vScale (isCpx, n, (1.0 / hNext, 0.0), w2)
        else vZeros (isCpx, n)
      val vBasisRev' = vNext :: #vBasisRev st
      val jNext = j + 1
      val nextIt = #iter st + 1
      val estRes = cAbs gNext
      val hist' = estRes :: #histRev st
      val needRestart =
        jNext >= #restart opts
        orelse nextIt >= #maxIter opts
        orelse hNext <= 1.0e~300
        orelse estRes <= tolThreshold (c, #x st)
      fun proceed () =
        if needRestart then
          let
            val xNew = gmresSolveX (c, #x st, vBasisRev', zBasisRev', hColsRev', gRev', jNext)
          in
            mkNeedMv (c, StGmres {
              phase = GmRestartAx, x = xNew, r = #r st, vBasisRev = [], zBasisRev = [],
              curZ = vZeros (isCpx, n), hColsRev = [], givensRev = [], gRev = [],
              j = 0, iter = nextIt, resNorm = estRes, histRev = hist'
            }, xNew)
          end
        else if isRightPrecond c then
          mkNeedPc (c, StGmres {
            phase = GmNeedRightPrecond, x = #x st, r = #r st, vBasisRev = vBasisRev',
            zBasisRev = zBasisRev', curZ = vNext, hColsRev = hColsRev',
            givensRev = givensRev', gRev = gRev', j = jNext, iter = nextIt,
            resNorm = estRes, histRev = hist'
          }, vNext)
        else
          mkNeedMv (c, StGmres {
            phase = GmNeedAv, x = #x st, r = #r st, vBasisRev = vBasisRev',
            zBasisRev = zBasisRev', curZ = vNext, hColsRev = hColsRev',
            givensRev = givensRev', gRev = gRev', j = jNext, iter = nextIt,
            resNorm = estRes, histRev = hist'
          }, vNext)
    in
      if not (Real.isFinite estRes) then
        Done (makeResult (c, #x st, estRes, nextIt, SK.NonFinite, hist'))
      else if #monitor opts then
        let
          val xCur = gmresSolveX (c, #x st, vBasisRev', zBasisRev', hColsRev', gRev', jNext)
        in
          mkMon (c, StGmres {
            phase = GmMonitor, x = #x st, r = #r st, vBasisRev = vBasisRev',
            zBasisRev = zBasisRev', curZ = vNext, hColsRev = hColsRev',
            givensRev = givensRev', gRev = gRev', j = jNext, iter = nextIt,
            resNorm = estRes, histRev = hist'
          }, nextIt, xCur, estRes)
        end
      else
        proceed ()
    end

  fun stepGmres (c : 'a ctx, st : gmres_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
    in
      case #phase st of
        GmInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else
              let val r0 = vSub (#b c, ax)
              in gmresStartCycle (c, #x st, r0, 0, [vNorm2 r0]) end
          end
      | GmInitLeftPrecond =>
          let val (pr, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              let val beta = vNorm2 pr
              in
                if not (Real.isFinite beta) then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
                else if beta <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.Converged, #histRev st))
                else
                  let val v0 = vScale (isCpx, n, (1.0 / beta, 0.0), pr)
                  in
                    mkNeedMv (c, StGmres {
                      phase = GmNeedAv, x = #x st, r = #r st, vBasisRev = [v0],
                      zBasisRev = [], curZ = v0, hColsRev = [], givensRev = [],
                      gRev = [(beta, 0.0)], j = 0, iter = #iter st,
                      resNorm = #resNorm st, histRev = #histRev st
                    }, v0)
                  end
              end
          end
      | GmNeedRightPrecond =>
          let val (z, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StGmres {
                phase = GmNeedAv, x = #x st, r = #r st, vBasisRev = #vBasisRev st,
                zBasisRev = #zBasisRev st, curZ = z, hColsRev = #hColsRev st,
                givensRev = #givensRev st, gRev = #gRev st, j = #j st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, z)
          end
      | GmNeedAv =>
          let val (av, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else if isLeftPrecond c then
              mkNeedPc (c, StGmres {
                phase = GmNeedLeftPrecondAv, x = #x st, r = #r st, vBasisRev = #vBasisRev st,
                zBasisRev = #zBasisRev st, curZ = #curZ st, hColsRev = #hColsRev st,
                givensRev = #givensRev st, gRev = #gRev st, j = #j st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, av)
            else
              gmresArnoldiStep (c, st, av)
          end
      | GmNeedLeftPrecondAv =>
          let val (w, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else gmresArnoldiStep (c, st, w)
          end
      | GmMonitor =>
          let
            val xCur = gmresSolveX (c, #x st, #vBasisRev st, #zBasisRev st, #hColsRev st, #gRev st, #j st)
          in
            case resp of
              StopNow =>
                Done (makeResult (c, xCur, #resNorm st, #iter st,
                  if #resNorm st <= tolThreshold (c, xCur) then SK.Converged else SK.MaxIterReached,
                  #histRev st))
            | Continue =>
                let
                  val needRestart =
                    #j st >= #restart opts
                    orelse #iter st >= #maxIter opts
                    orelse vNorm2 (hd (#vBasisRev st)) <= 1.0e~300
                    orelse #resNorm st <= tolThreshold (c, xCur)
                in
                  if needRestart then
                    mkNeedMv (c, StGmres {
                      phase = GmRestartAx, x = xCur, r = #r st, vBasisRev = [], zBasisRev = [],
                      curZ = vZeros (isCpx, n), hColsRev = [], givensRev = [], gRev = [],
                      j = 0, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                    }, xCur)
                  else if isRightPrecond c then
                    mkNeedPc (c, StGmres {
                      phase = GmNeedRightPrecond, x = #x st, r = #r st, vBasisRev = #vBasisRev st,
                      zBasisRev = #zBasisRev st, curZ = hd (#vBasisRev st), hColsRev = #hColsRev st,
                      givensRev = #givensRev st, gRev = #gRev st, j = #j st, iter = #iter st,
                      resNorm = #resNorm st, histRev = #histRev st
                    }, hd (#vBasisRev st))
                  else
                    mkNeedMv (c, StGmres {
                      phase = GmNeedAv, x = #x st, r = #r st, vBasisRev = #vBasisRev st,
                      zBasisRev = #zBasisRev st, curZ = hd (#vBasisRev st), hColsRev = #hColsRev st,
                      givensRev = #givensRev st, gRev = #gRev st, j = #j st, iter = #iter st,
                      resNorm = #resNorm st, histRev = #histRev st
                    }, hd (#vBasisRev st))
                end
            | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Rgmres): expected Continue or StopNow")
          end
      | GmRestartAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Rgmres)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val rNew = vSub (#b c, ax)
                val hist' =
                  case #histRev st of
                    _ :: tl => vNorm2 rNew :: tl
                  | [] => [vNorm2 rNew]
              in
                gmresStartCycle (c, #x st, rNew, #iter st, hist')
              end
          end
    end

  (* ---- CGS Transitions (Sonneveld) ---- *)

  fun cgsStartWithR (c : 'a ctx, x : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val z0 = vZeros (isCpx, n)
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x, rNorm2, 0, SK.MaxIterReached, hist))
      else
        let
          val rho0 = vDot (isCpx, n, r, r)
          val st0 = {
            phase = if #usePrecond opts then CgsNeedPrecondP else CgsNeedApHat,
            x = x, r = r, rTilde = r, u = r, p = r, pHat = r, q = z0,
            uPlusQ = z0, uHat = z0, rho = rho0, alpha = (0.0, 0.0),
            iter = 0, resNorm = rNorm, histRev = hist
          }
        in
          if #usePrecond opts then mkNeedPc (c, StCgs st0, r)
          else mkNeedMv (c, StCgs st0, r)
        end
    end

  fun stepCgs (c : 'a ctx, st : cgs_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      fun startNextIter (xNew, rNew, nextIt, rNorm, hist') =
        let val rhoNew = vDot (isCpx, n, #rTilde st, rNew)
        in
          if not (cFinite rhoNew) then
            Done (makeResult (c, xNew, vNorm2 rNew, nextIt, SK.NonFinite, hist'))
          else if cAbs rhoNew <= 1.0e~300 then
            Done (makeResult (c, xNew, vNorm2 rNew, nextIt, SK.Breakdown "CGS rho breakdown", hist'))
          else
            let
              val beta = cDiv (rhoNew, #rho st)
              val uNew = vAxpy (isCpx, n, beta, #q st, rNew)
              val pNew = vAxpy (isCpx, n, beta, vAxpy (isCpx, n, beta, #p st, #q st), uNew)
              val stN = {
                phase = if #usePrecond opts then CgsNeedPrecondP else CgsNeedApHat,
                x = xNew, r = rNew, rTilde = #rTilde st, u = uNew, p = pNew,
                pHat = pNew, q = #q st, uPlusQ = #uPlusQ st, uHat = #uHat st,
                rho = rhoNew, alpha = #alpha st, iter = nextIt, resNorm = rNorm, histRev = hist'
              }
            in
              if #usePrecond opts then mkNeedPc (c, StCgs stN, pNew)
              else mkNeedMv (c, StCgs stN, pNew)
            end
        end
    in
      case #phase st of
        CgsInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else cgsStartWithR (c, #x st, vSub (#b c, ax))
          end
      | CgsNeedPrecondP =>
          let val (pHat, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StCgs {
                phase = CgsNeedApHat, x = #x st, r = #r st, rTilde = #rTilde st,
                u = #u st, p = #p st, pHat = pHat, q = #q st, uPlusQ = #uPlusQ st,
                uHat = #uHat st, rho = #rho st, alpha = #alpha st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, pHat)
          end
      | CgsNeedApHat =>
          let val (vHat, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              let val sigma = vDot (isCpx, n, #rTilde st, vHat)
              in
                if not (cFinite sigma) then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
                else if cAbs sigma <= 1.0e~300 then
                  Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.Breakdown "CGS sigma breakdown", #histRev st))
                else
                  let
                    val alpha = cDiv (#rho st, sigma)
                    val qNew = vAxpy (isCpx, n, cNeg alpha, vHat, #u st)
                    val uPlusQ = vAdd (#u st, qNew)
                    val st' = {
                      phase = if #usePrecond opts then CgsNeedPrecondUQ else CgsNeedAUQHat,
                      x = #x st, r = #r st, rTilde = #rTilde st, u = #u st, p = #p st,
                      pHat = #pHat st, q = qNew, uPlusQ = uPlusQ, uHat = uPlusQ,
                      rho = #rho st, alpha = alpha, iter = #iter st,
                      resNorm = #resNorm st, histRev = #histRev st
                    }
                  in
                    if #usePrecond opts then mkNeedPc (c, StCgs st', uPlusQ)
                    else mkNeedMv (c, StCgs st', uPlusQ)
                  end
              end
          end
      | CgsNeedPrecondUQ =>
          let val (uHat, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StCgs {
                phase = CgsNeedAUQHat, x = #x st, r = #r st, rTilde = #rTilde st,
                u = #u st, p = #p st, pHat = #pHat st, q = #q st, uPlusQ = #uPlusQ st,
                uHat = uHat, rho = #rho st, alpha = #alpha st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, uHat)
          end
      | CgsNeedAUQHat =>
          let val (au, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.NonFinite, #histRev st))
            else
              let
                val xNew = vAxpy (isCpx, n, #alpha st, #uHat st, #x st)
                val rNew = vAxpy (isCpx, n, cNeg (#alpha st), au, #r st)
                val nextIt = #iter st + 1
                val rNorm = vNorm (isCpx, n, #normType opts, rNew)
                val rNorm2 = vNorm2 rNew
                val hist' = rNorm2 :: #histRev st
              in
                if not (Real.isFinite rNorm) then
                  Done (makeResult (c, xNew, rNorm2, nextIt, SK.NonFinite, hist'))
                else if #monitor opts then
                  mkMon (c, StCgs {
                    phase = CgsMonitor, x = xNew, r = rNew, rTilde = #rTilde st,
                    u = #u st, p = #p st, pHat = #pHat st, q = #q st, uPlusQ = #uPlusQ st,
                    uHat = #uHat st, rho = #rho st, alpha = #alpha st, iter = nextIt,
                    resNorm = rNorm, histRev = hist'
                  }, nextIt, xNew, rNorm)
                else if rNorm <= tolThreshold (c, xNew) then
                  Done (makeResult (c, xNew, rNorm2, nextIt, SK.Converged, hist'))
                else if nextIt >= #maxIter opts then
                  Done (makeResult (c, xNew, rNorm2, nextIt, SK.MaxIterReached, hist'))
                else
                  startNextIter (xNew, rNew, nextIt, rNorm, hist')
              end
          end
      | CgsMonitor =>
          (case resp of
             StopNow =>
               Done (makeResult (c, #x st, vNorm2 (#r st), #iter st,
                 if #resNorm st <= tolThreshold (c, #x st) then SK.Converged else SK.MaxIterReached,
                 #histRev st))
           | Continue =>
               if #resNorm st <= tolThreshold (c, #x st) then
                 Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.Converged, #histRev st))
               else if #iter st >= #maxIter opts then
                 Done (makeResult (c, #x st, vNorm2 (#r st), #iter st, SK.MaxIterReached, #histRev st))
               else
                 startNextIter (#x st, #r st, #iter st, #resNorm st, #histRev st)
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Cgs): expected Continue or StopNow"))
      | CgsVerifyAx reason =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Cgs)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, #iter st, SK.NonFinite, #histRev st))
            else
              let val rT = vSub (#b c, ax)
              in Done (makeResult (c, #x st, vNorm2 rT, #iter st, reason, #histRev st)) end
          end
    end

  (* ---- Bi-CGSTAB(L) Transitions (Sleijpen-Fokkema, Right Preconditioned) ---- *)

  fun vecUpdate (v : 'a vector, idx : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))

  fun bicgStartWithR (c : 'a ctx, x : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val ell = #ell opts
      val z0 = vZeros (isCpx, n)
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x) then
        Done (makeResult (c, x, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x, rNorm2, 0, SK.MaxIterReached, hist))
      else
        let
          val rList = Vector.tabulate (ell + 1, fn i => if i = 0 then r else z0)
          val uList = Vector.tabulate (ell + 1, fn _ => z0)
          (* First BiCG step j=0: rho0=1, alpha=0, omega=1 => rho1 = <rTilde, r[0]>, beta = alpha*rho1/rho0 = 0, u[0] = r[0] *)
          val rho1 = vDot (isCpx, n, r, r)
          val uList' = vecUpdate (uList, 0, r)
          val (xWork, x0Sav) = if #usePrecond opts then (z0, x) else (x, z0)
          val st0 = {
            phase = if #usePrecond opts then BcNeedPrecondU 0 else BcNeedAu 0,
            x = xWork, x0Saved = x0Sav, rTilde = r, rList = rList, uList = uList', tmpVec = r,
            rho = rho1, alpha = (0.0, 0.0), omega = (1.0, 0.0),
            iter = 0, resNorm = rNorm, histRev = hist
          }
        in
          if #usePrecond opts then mkNeedPc (c, StBicg st0, r)
          else mkNeedMv (c, StBicg st0, r)
        end
    end

  fun bicgBeginBiCgStep (c : 'a ctx, st : bicg_data, j : int) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val rj = Vector.sub (#rList st, j)
      val rho1 = vDot (isCpx, n, #rTilde st, rj)
      val denom = cMul (#omega st, #rho st)
    in
      if not (cFinite rho1) then
        Done (makeResult (c, #x st, vNorm2 (Vector.sub (#rList st, 0)), #iter st, SK.NonFinite, #histRev st))
      else if cAbs (#rho st) <= 1.0e~300 orelse cAbs (#omega st) <= 1.0e~300 orelse cAbs denom <= 1.0e~300 then
        Done (makeResult (c, #x st, vNorm2 (Vector.sub (#rList st, 0)), #iter st,
          SK.Breakdown "BiCGSTAB(L) rho/omega breakdown", #histRev st))
      else
        let
          val beta = cDiv (cMul (#alpha st, rho1), denom)
          (* u[i] <- r[i] - beta * u[i] for i = 0 .. j *)
          val uArr = Array.tabulate (Vector.length (#uList st), fn i =>
            if i <= j then
              vAxpy (isCpx, n, cNeg beta, Vector.sub (#uList st, i), Vector.sub (#rList st, i))
            else Vector.sub (#uList st, i))
          val uList' = Array.vector uArr
          val uj = Vector.sub (uList', j)
          val st' = {
            phase = if #usePrecond opts then BcNeedPrecondU j else BcNeedAu j,
            x = #x st, x0Saved = #x0Saved st, rTilde = #rTilde st, rList = #rList st, uList = uList',
            tmpVec = uj, rho = rho1, alpha = #alpha st, omega = #omega st,
            iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
          }
        in
          if #usePrecond opts then mkNeedPc (c, StBicg st', uj)
          else mkNeedMv (c, StBicg st', uj)
        end
    end

  fun bicgFinishMrPhase (c : 'a ctx, st : bicg_data) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val ell = #ell opts
      val rList = #rList st
      val uList = #uList st
      (* Solve ell x ell Gram matrix G[i,j] = <r[i+1], r[j+1]>, rhs[i] = <r[i+1], r[0]> *)
      val gMat = Array.tabulate (ell * ell, fn idx =>
        let val i = idx div ell; val j = idx mod ell
        in vDot (isCpx, n, Vector.sub (rList, i + 1), Vector.sub (rList, j + 1)) end)
      val rhs = Array.tabulate (ell, fn i =>
        vDot (isCpx, n, Vector.sub (rList, i + 1), Vector.sub (rList, 0)))
    in
      case solveSmallDense (isCpx, ell, gMat, rhs) of
        NONE =>
          Done (makeResult (c, #x st, vNorm2 (Vector.sub (rList, 0)), #iter st,
            SK.Breakdown "BiCGSTAB(L) singular MR Gram matrix", #histRev st))
      | SOME gamma =>
          let
            val omegaNew = Vector.sub (gamma, ell - 1)
            fun updX (i, acc) =
              if i >= ell then acc
              else updX (i + 1, vAxpy (isCpx, n, Vector.sub (gamma, i), Vector.sub (rList, i), acc))
            val xNew = updX (0, #x st)
            fun updR0 (i, acc) =
              if i >= ell then acc
              else updR0 (i + 1, vAxpy (isCpx, n, cNeg (Vector.sub (gamma, i)), Vector.sub (rList, i + 1), acc))
            val r0New = updR0 (0, Vector.sub (rList, 0))
            fun updU0 (i, acc) =
              if i >= ell then acc
              else updU0 (i + 1, vAxpy (isCpx, n, cNeg (Vector.sub (gamma, i)), Vector.sub (uList, i + 1), acc))
            val u0New = updU0 (0, Vector.sub (uList, 0))
            val rList' = vecUpdate (rList, 0, r0New)
            val uList' = vecUpdate (uList, 0, u0New)
            val nextIt = #iter st + 1
            val rNorm = vNorm (isCpx, n, #normType opts, r0New)
            val rNorm2 = vNorm2 r0New
            val hist' = rNorm2 :: #histRev st
            val st' = {
              phase = BcMonitor, x = xNew, x0Saved = #x0Saved st, rTilde = #rTilde st,
              rList = rList', uList = uList', tmpVec = r0New,
              rho = #rho st, alpha = #alpha st, omega = omegaNew,
              iter = nextIt, resNorm = rNorm, histRev = hist'
            }
          in
            if not (Real.isFinite rNorm) then
              Done (makeResult (c, xNew, rNorm2, nextIt, SK.NonFinite, hist'))
            else if #monitor opts then
              mkMon (c, StBicg st', nextIt, xNew, rNorm)
            else if rNorm <= tolThreshold (c, xNew) then
              if #usePrecond opts then
                mkNeedPc (c, StBicg {
                  phase = BcVerifyAx SK.Converged, x = xNew, x0Saved = #x0Saved st,
                  rTilde = #rTilde st, rList = rList', uList = uList', tmpVec = xNew,
                  rho = #rho st, alpha = #alpha st, omega = omegaNew, iter = nextIt,
                  resNorm = rNorm, histRev = hist'
                }, xNew)
              else
                Done (makeResult (c, xNew, rNorm2, nextIt, SK.Converged, hist'))
            else if nextIt >= #maxIter opts then
              if #usePrecond opts then
                mkNeedPc (c, StBicg {
                  phase = BcVerifyAx SK.MaxIterReached, x = xNew, x0Saved = #x0Saved st,
                  rTilde = #rTilde st, rList = rList', uList = uList', tmpVec = xNew,
                  rho = #rho st, alpha = #alpha st, omega = omegaNew, iter = nextIt,
                  resNorm = rNorm, histRev = hist'
                }, xNew)
              else
                Done (makeResult (c, xNew, rNorm2, nextIt, SK.MaxIterReached, hist'))
            else
              bicgBeginBiCgStep (c, st', 0)
          end
    end

  fun stepBicg (c : 'a ctx, st : bicg_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val ell = #ell opts
      fun handleAu (j : int, au : rv) : 'a action =
        let
          val uList' = vecUpdate (#uList st, j + 1, au)
          val gamma = vDot (isCpx, n, #rTilde st, au)
        in
          if not (cFinite gamma) then
            Done (makeResult (c, #x st, vNorm2 (Vector.sub (#rList st, 0)), #iter st, SK.NonFinite, #histRev st))
          else if cAbs gamma <= 1.0e~300 then
            Done (makeResult (c, #x st, vNorm2 (Vector.sub (#rList st, 0)), #iter st,
              SK.Breakdown "BiCGSTAB(L) gamma breakdown", #histRev st))
          else
            let
              val alphaNew = cDiv (#rho st, gamma)
              val rArr = Array.tabulate (ell + 1, fn i =>
                if i <= j then
                  vAxpy (isCpx, n, cNeg alphaNew, Vector.sub (uList', i + 1), Vector.sub (#rList st, i))
                else Vector.sub (#rList st, i))
              val rList' = Array.vector rArr
              val xNew = vAxpy (isCpx, n, alphaNew, Vector.sub (uList', 0), #x st)
              val rj = Vector.sub (rList', j)
              val st' = {
                phase = if #usePrecond opts then BcNeedPrecondR j else BcNeedAr j,
                x = xNew, x0Saved = #x0Saved st, rTilde = #rTilde st, rList = rList', uList = uList',
                tmpVec = rj, rho = #rho st, alpha = alphaNew, omega = #omega st,
                iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
              }
            in
              if #usePrecond opts then mkNeedPc (c, StBicg st', rj)
              else mkNeedMv (c, StBicg st', rj)
            end
        end
    in
      case #phase st of
        BcInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else bicgStartWithR (c, #x st, vSub (#b c, ax))
          end
      | BcNeedPrecondU j =>
          let val (mu, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StBicg {
                phase = BcNeedAu j, x = #x st, x0Saved = #x0Saved st, rTilde = #rTilde st,
                rList = #rList st, uList = #uList st, tmpVec = mu, rho = #rho st,
                alpha = #alpha st, omega = #omega st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, mu)
          end
      | BcNeedAu j =>
          let val (au, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else handleAu (j, au)
          end
      | BcNeedPrecondR j =>
          let val (mr, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StBicg {
                phase = BcNeedAr j, x = #x st, x0Saved = #x0Saved st, rTilde = #rTilde st,
                rList = #rList st, uList = #uList st, tmpVec = mr, rho = #rho st,
                alpha = #alpha st, omega = #omega st, iter = #iter st,
                resNorm = #resNorm st, histRev = #histRev st
              }, mr)
          end
      | BcNeedAr j =>
          let val (ar, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val rList' = vecUpdate (#rList st, j + 1, ar)
                val st' = {
                  phase = #phase st, x = #x st, x0Saved = #x0Saved st, rTilde = #rTilde st,
                  rList = rList', uList = #uList st, tmpVec = #tmpVec st, rho = #rho st,
                  alpha = #alpha st, omega = #omega st, iter = #iter st,
                  resNorm = #resNorm st, histRev = #histRev st
                }
              in
                if j + 1 < ell then bicgBeginBiCgStep (c, st', j + 1)
                else bicgFinishMrPhase (c, st')
              end
          end
      | BcMonitor =>
          (case resp of
             StopNow =>
               if #usePrecond opts then
                 mkNeedPc (c, StBicg {
                   phase = BcVerifyAx SK.MaxIterReached, x = #x st, x0Saved = #x0Saved st,
                   rTilde = #rTilde st, rList = #rList st, uList = #uList st, tmpVec = #x st,
                   rho = #rho st, alpha = #alpha st, omega = #omega st, iter = #iter st,
                   resNorm = #resNorm st, histRev = #histRev st
                 }, #x st)
               else
                 Done (makeResult (c, #x st, vNorm2 (Vector.sub (#rList st, 0)), #iter st,
                   if #resNorm st <= tolThreshold (c, #x st) then SK.Converged else SK.MaxIterReached,
                   #histRev st))
           | Continue =>
               let val r0 = Vector.sub (#rList st, 0)
               in
                 if #resNorm st <= tolThreshold (c, #x st) then
                   if #usePrecond opts then
                     mkNeedPc (c, StBicg {
                       phase = BcVerifyAx SK.Converged, x = #x st, x0Saved = #x0Saved st,
                       rTilde = #rTilde st, rList = #rList st, uList = #uList st, tmpVec = #x st,
                       rho = #rho st, alpha = #alpha st, omega = #omega st, iter = #iter st,
                       resNorm = #resNorm st, histRev = #histRev st
                     }, #x st)
                   else
                     Done (makeResult (c, #x st, vNorm2 r0, #iter st, SK.Converged, #histRev st))
                 else if #iter st >= #maxIter opts then
                   if #usePrecond opts then
                     mkNeedPc (c, StBicg {
                       phase = BcVerifyAx SK.MaxIterReached, x = #x st, x0Saved = #x0Saved st,
                       rTilde = #rTilde st, rList = #rList st, uList = #uList st, tmpVec = #x st,
                       rho = #rho st, alpha = #alpha st, omega = #omega st, iter = #iter st,
                       resNorm = #resNorm st, histRev = #histRev st
                     }, #x st)
                   else
                     Done (makeResult (c, #x st, vNorm2 r0, #iter st, SK.MaxIterReached, #histRev st))
                 else
                   bicgBeginBiCgStep (c, st, 0)
               end
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(BiCgStabL): expected Continue or StopNow"))
      | BcVerifyAx reason =>
          let val (mx, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(BiCgStabL)")
          in
            if not ok then Done (makeResult (c, #x0Saved st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val xFinal = vAdd (#x0Saved st, mx)
                val r0 = Vector.sub (#rList st, 0)
              in
                Done (makeResult (c, xFinal, vNorm2 r0, #iter st, reason, #histRev st))
              end
          end
    end

  (* ---- TFQMR Transitions (Freund 1993, Right Preconditioned) ---- *)

  fun tfqmrStartWithR (c : 'a ctx, x0 : rv, r : rv) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      val z0 = vZeros (isCpx, n)
      val rNorm = vNorm (isCpx, n, #normType opts, r)
      val rNorm2 = vNorm2 r
      val hist = [rNorm2]
    in
      if not (Real.isFinite rNorm) then
        Done (makeResult (c, x0, rNorm2, 0, SK.NonFinite, hist))
      else if rNorm <= tolThreshold (c, x0) then
        Done (makeResult (c, x0, rNorm2, 0, SK.Converged, hist))
      else if #maxIter opts = 0 then
        Done (makeResult (c, x0, rNorm2, 0, SK.MaxIterReached, hist))
      else
        let
          val rho0 = vDot (isCpx, n, r, r)
          val st0 = {
            phase = if #usePrecond opts then TfNeedPrecondU else TfNeedAu,
            x = x0, r0 = r, rTilde = r, w = r, y1 = r, y2 = z0, v = z0, d = z0,
            uHat = r, ay1 = z0, ay2 = z0, rho = rho0, alpha = (0.0, 0.0),
            tau = rNorm2, theta = 0.0, eta = (0.0, 0.0),
            iter = 0, resNorm = rNorm, histRev = hist
          }
        in
          if #usePrecond opts then mkNeedPc (c, StTfqmr st0, r)
          else mkNeedMv (c, StTfqmr st0, r)
        end
    end

  fun stepTfqmr (c : 'a ctx, st : tfqmr_data, resp : 'a response) : 'a action =
    let
      val opts = #opts c
      val isCpx = #isCpx c
      val n = #n c
      fun qmrHalfStep (x : rv, w : rv, d : rv, y : rv, ay : rv, alpha : cpx,
                       tau : real, theta : real, eta : cpx, mStep : int)
          : rv * rv * rv * real * real * cpx * real =
        let
          val wNew = vAxpy (isCpx, n, cNeg alpha, ay, w)
          val thetaNew = if tau > 1.0e~300 then vNorm2 wNew / tau else 0.0
          val cc = 1.0 / Math.sqrt (1.0 + thetaNew * thetaNew)
          val tauNew = tau * thetaNew * cc
          val etaNew = cMul ((cc * cc, 0.0), alpha)
          val scaleD =
            if cAbs alpha > 1.0e~300 then cDiv (cMul ((theta * theta, 0.0), eta), alpha)
            else (0.0, 0.0)
          val dNew = vAxpy (isCpx, n, scaleD, d, y)
          val xNew = vAxpy (isCpx, n, etaNew, dNew, x)
          val est = tauNew * Math.sqrt (Real.fromInt (mStep + 1))
        in
          (xNew, wNew, dNew, tauNew, thetaNew, etaNew, est)
        end
      fun finishPair (x2, w2, d2, tau2, theta2, eta2, est2, nextIt, hist', y2, ay2, vCur) =
        let
          val rhoNew = vDot (isCpx, n, #rTilde st, w2)
        in
          if not (cFinite rhoNew) then
            Done (makeResult (c, x2, est2, nextIt, SK.NonFinite, hist'))
          else if cAbs (#rho st) <= 1.0e~300 orelse cAbs rhoNew <= 1.0e~300 then
            mkNeedMv (c, StTfqmr {
              phase = TfVerifyAx (SK.Breakdown "TFQMR rho breakdown"),
              x = x2, r0 = #r0 st, rTilde = #rTilde st, w = w2, y1 = y2, y2 = y2,
              v = vCur, d = d2, uHat = #uHat st, ay1 = ay2, ay2 = ay2,
              rho = rhoNew, alpha = #alpha st, tau = tau2, theta = theta2, eta = eta2,
              iter = nextIt, resNorm = est2, histRev = hist'
            }, x2)
          else
            let
              val beta = cDiv (rhoNew, #rho st)
              val y1Next = vAxpy (isCpx, n, beta, y2, w2)
              val vTerm = vAxpy (isCpx, n, beta, vCur, ay2)
              val vNext = vAxpy (isCpx, n, beta, vTerm, vZeros (isCpx, n))
              (* v_next = A M^-1 y1Next + beta*(ay2 + beta*vCur) -- compute A M^-1 y1Next in next step!
                 Store beta*(ay2 + beta*vCur) in v so next TfNeedAu adds A M^-1 y1Next to it. *)
              val stN = {
                phase = if #usePrecond opts then TfNeedPrecondU else TfNeedAu,
                x = x2, r0 = #r0 st, rTilde = #rTilde st, w = w2, y1 = y1Next, y2 = y2,
                v = vNext, d = d2, uHat = y1Next, ay1 = ay2, ay2 = ay2,
                rho = rhoNew, alpha = #alpha st, tau = tau2, theta = theta2, eta = eta2,
                iter = nextIt, resNorm = est2, histRev = hist'
              }
            in
              if #usePrecond opts then mkNeedPc (c, StTfqmr stN, y1Next)
              else mkNeedMv (c, StTfqmr stN, y1Next)
            end
        end
    in
      case #phase st of
        TfInitAx =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, 0, SK.NonFinite, #histRev st))
            else tfqmrStartWithR (c, #x st, vSub (#b c, ax))
          end
      | TfNeedPrecondU =>
          let val (uHat, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StTfqmr {
                phase = TfNeedAu, x = #x st, r0 = #r0 st, rTilde = #rTilde st,
                w = #w st, y1 = #y1 st, y2 = #y2 st, v = #v st, d = #d st,
                uHat = uHat, ay1 = #ay1 st, ay2 = #ay2 st, rho = #rho st,
                alpha = #alpha st, tau = #tau st, theta = #theta st, eta = #eta st,
                iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
              }, uHat)
          end
      | TfNeedAu =>
          let val (ay1, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                (* On iter 0, v = ay1; on iter > 0, v = ay1 + stored beta*(ay2 + beta*v_old) *)
                val vCur = if #iter st = 0 then ay1 else vAdd (ay1, #v st)
                val sigma = vDot (isCpx, n, #rTilde st, vCur)
              in
                if not (cFinite sigma) then
                  Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
                else if cAbs sigma <= 1.0e~300 then
                  mkNeedMv (c, StTfqmr {
                    phase = TfVerifyAx (SK.Breakdown "TFQMR sigma breakdown"),
                    x = #x st, r0 = #r0 st, rTilde = #rTilde st, w = #w st, y1 = #y1 st,
                    y2 = #y2 st, v = vCur, d = #d st, uHat = #uHat st, ay1 = ay1, ay2 = #ay2 st,
                    rho = #rho st, alpha = #alpha st, tau = #tau st, theta = #theta st,
                    eta = #eta st, iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                  }, #x st)
                else
                  let
                    val alpha = cDiv (#rho st, sigma)
                    val y2 = vAxpy (isCpx, n, cNeg alpha, vCur, #y1 st)
                    (* First half-step (odd m = 2*iter + 1) using uHat = M^-1 y1 *)
                    val (x1, w1, d1, tau1, theta1, eta1, est1) =
                      qmrHalfStep (#x st, #w st, #d st, #uHat st, ay1, alpha,
                                   #tau st, #theta st, #eta st, 2 * #iter st + 1)
                    val st' = {
                      phase = if #usePrecond opts then TfNeedPrecondU2 else TfNeedAu2,
                      x = x1, r0 = #r0 st, rTilde = #rTilde st, w = w1, y1 = #y1 st,
                      y2 = y2, v = vCur, d = d1, uHat = y2, ay1 = ay1, ay2 = #ay2 st,
                      rho = #rho st, alpha = alpha, tau = tau1, theta = theta1, eta = eta1,
                      iter = #iter st, resNorm = est1, histRev = #histRev st
                    }
                  in
                    if not (Real.isFinite est1) then
                      Done (makeResult (c, x1, est1, #iter st + 1, SK.NonFinite, est1 :: #histRev st))
                    else if est1 <= tolThreshold (c, x1) then
                      mkNeedMv (c, StTfqmr {
                        phase = TfVerifyAx SK.Converged, x = x1, r0 = #r0 st, rTilde = #rTilde st,
                        w = w1, y1 = #y1 st, y2 = y2, v = vCur, d = d1, uHat = y2,
                        ay1 = ay1, ay2 = #ay2 st, rho = #rho st, alpha = alpha,
                        tau = tau1, theta = theta1, eta = eta1, iter = #iter st + 1,
                        resNorm = est1, histRev = est1 :: #histRev st
                      }, x1)
                    else if #usePrecond opts then mkNeedPc (c, StTfqmr st', y2)
                    else mkNeedMv (c, StTfqmr st', y2)
                  end
              end
          end
      | TfNeedPrecondU2 =>
          let val (uHat2, ok) = expectPcResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              mkNeedMv (c, StTfqmr {
                phase = TfNeedAu2, x = #x st, r0 = #r0 st, rTilde = #rTilde st,
                w = #w st, y1 = #y1 st, y2 = #y2 st, v = #v st, d = #d st,
                uHat = uHat2, ay1 = #ay1 st, ay2 = #ay2 st, rho = #rho st,
                alpha = #alpha st, tau = #tau st, theta = #theta st, eta = #eta st,
                iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
              }, uHat2)
          end
      | TfNeedAu2 =>
          let val (ay2, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, #resNorm st, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val (x2, w2, d2, tau2, theta2, eta2, est2) =
                  qmrHalfStep (#x st, #w st, #d st, #uHat st, ay2, #alpha st,
                               #tau st, #theta st, #eta st, 2 * #iter st + 2)
                val nextIt = #iter st + 1
                val hist' = est2 :: #histRev st
              in
                if not (Real.isFinite est2) then
                  Done (makeResult (c, x2, est2, nextIt, SK.NonFinite, hist'))
                else if #monitor opts then
                  mkMon (c, StTfqmr {
                    phase = TfMonitor, x = x2, r0 = #r0 st, rTilde = #rTilde st,
                    w = w2, y1 = #y1 st, y2 = #y2 st, v = #v st, d = d2,
                    uHat = #uHat st, ay1 = #ay1 st, ay2 = ay2, rho = #rho st,
                    alpha = #alpha st, tau = tau2, theta = theta2, eta = eta2,
                    iter = nextIt, resNorm = est2, histRev = hist'
                  }, nextIt, x2, est2)
                else if est2 <= tolThreshold (c, x2) then
                  mkNeedMv (c, StTfqmr {
                    phase = TfVerifyAx SK.Converged, x = x2, r0 = #r0 st, rTilde = #rTilde st,
                    w = w2, y1 = #y1 st, y2 = #y2 st, v = #v st, d = d2,
                    uHat = #uHat st, ay1 = #ay1 st, ay2 = ay2, rho = #rho st,
                    alpha = #alpha st, tau = tau2, theta = theta2, eta = eta2,
                    iter = nextIt, resNorm = est2, histRev = hist'
                  }, x2)
                else if nextIt >= #maxIter opts then
                  mkNeedMv (c, StTfqmr {
                    phase = TfVerifyAx SK.MaxIterReached, x = x2, r0 = #r0 st, rTilde = #rTilde st,
                    w = w2, y1 = #y1 st, y2 = #y2 st, v = #v st, d = d2,
                    uHat = #uHat st, ay1 = #ay1 st, ay2 = ay2, rho = #rho st,
                    alpha = #alpha st, tau = tau2, theta = theta2, eta = eta2,
                    iter = nextIt, resNorm = est2, histRev = hist'
                  }, x2)
                else
                  finishPair (x2, w2, d2, tau2, theta2, eta2, est2, nextIt, hist', #y2 st, ay2, #v st)
              end
          end
      | TfMonitor =>
          (case resp of
             StopNow =>
               mkNeedMv (c, StTfqmr {
                 phase = TfVerifyAx SK.MaxIterReached, x = #x st, r0 = #r0 st,
                 rTilde = #rTilde st, w = #w st, y1 = #y1 st, y2 = #y2 st, v = #v st,
                 d = #d st, uHat = #uHat st, ay1 = #ay1 st, ay2 = #ay2 st, rho = #rho st,
                 alpha = #alpha st, tau = #tau st, theta = #theta st, eta = #eta st,
                 iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
               }, #x st)
           | Continue =>
               if #resNorm st <= tolThreshold (c, #x st) then
                 mkNeedMv (c, StTfqmr {
                   phase = TfVerifyAx SK.Converged, x = #x st, r0 = #r0 st,
                   rTilde = #rTilde st, w = #w st, y1 = #y1 st, y2 = #y2 st, v = #v st,
                   d = #d st, uHat = #uHat st, ay1 = #ay1 st, ay2 = #ay2 st, rho = #rho st,
                   alpha = #alpha st, tau = #tau st, theta = #theta st, eta = #eta st,
                   iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                 }, #x st)
               else if #iter st >= #maxIter opts then
                 mkNeedMv (c, StTfqmr {
                   phase = TfVerifyAx SK.MaxIterReached, x = #x st, r0 = #r0 st,
                   rTilde = #rTilde st, w = #w st, y1 = #y1 st, y2 = #y2 st, v = #v st,
                   d = #d st, uHat = #uHat st, ay1 = #ay1 st, ay2 = #ay2 st, rho = #rho st,
                   alpha = #alpha st, tau = #tau st, theta = #theta st, eta = #eta st,
                   iter = #iter st, resNorm = #resNorm st, histRev = #histRev st
                 }, #x st)
               else
                 finishPair (#x st, #w st, #d st, #tau st, #theta st, #eta st,
                             #resNorm st, #iter st, #histRev st, #y2 st, #ay2 st, #v st)
           | _ => E.fail (E.InvalidOption, "SparseKrylovRev.step(Tfqmr): expected Continue or StopNow"))
      | TfVerifyAx reason =>
          let val (ax, ok) = expectMvResp (c, resp, "SparseKrylovRev.step(Tfqmr)")
          in
            if not ok then Done (makeResult (c, #x st, Real.posInf, #iter st, SK.NonFinite, #histRev st))
            else
              let
                val rTrue = vSub (#b c, ax)
                val rN = vNorm (isCpx, n, #normType opts, rTrue)
                val rN2 = vNorm2 rTrue
                val finalReason =
                  if rN <= tolThreshold (c, #x st) then SK.Converged
                  else reason
              in
                Done (makeResult (c, #x st, rN2, #iter st, finalReason, #histRev st))
              end
          end
    end

  (* ---- Public Entry Points ---- *)

  fun init (opts : options) ({b, x0} : {b : 'a T.t, x0 : 'a T.t option}) : 'a action =
    let
      val who = "SparseKrylovRev.init"
      val dt = T.dtype b
      val isCpx = checkSupportedDtype (dt, who)
      val () = validateOptions (opts, who)
      val () =
        if T.rank b <> 1 then
          E.fail (E.DimensionMismatch, who ^ ": b must be a 1-D vector")
        else ()
      val n = T.size b
      val (bRv, bOk) = tensorToRvChecked (isCpx, b)
      val () = if not bOk then E.fail (E.NonFiniteInput, who ^ ": b contains non-finite values") else ()
      val (xRv, hasX0) =
        case x0 of
          NONE => (vZeros (isCpx, n), false)
        | SOME xt =>
            let
              val () = S.checkSameDtype (dt, T.dtype xt)
              val () =
                if T.rank xt <> 1 orelse T.size xt <> n then
                  E.fail (E.DimensionMismatch, who ^ ": x0 must be 1-D with length " ^ Int.toString n)
                else ()
              val (xv, xOk) = tensorToRvChecked (isCpx, xt)
              val () = if not xOk then E.fail (E.NonFiniteInput, who ^ ": x0 contains non-finite values") else ()
            in
              (xv, vNorm2 xv > 0.0)
            end
      val bNorm = vNorm (isCpx, n, #normType opts, bRv)
      val bNorm2 = vNorm2 bRv
      val c : 'a ctx = {
        dt = dt, isCpx = isCpx, n = n, opts = opts,
        b = bRv, bNorm = bNorm, bNorm2 = bNorm2
      }
      val z0 = vZeros (isCpx, n)
    in
      if n = 0 then
        Done (makeResult (c, z0, 0.0, 0, SK.Converged, [0.0]))
      else if hasX0 then
        case #method opts of
          Cg =>
            mkNeedMv (c, StCg {phase = CgInitAx, x = xRv, r = z0, z = z0, p = z0,
                               rho = 0.0, iter = 0, resNorm = bNorm, histRev = []}, xRv)
        | Minres =>
            mkNeedMv (c, StMinres {
              phase = MrInitAx, x = xRv, vPrev = z0, vCurr = z0, yCurr = z0, vNext = z0,
              vUnit = z0, alpha = 0.0, beta = 0.0, oldb = 0.0, cs = ~1.0, sn = 0.0,
              dbar = 0.0, epsln = 0.0, phibar = 0.0, wOld = z0, wCur = z0,
              iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
        | Symmlq =>
            mkNeedMv (c, StSymmlq {
              phase = SlqInitAx, xL = xRv, xBest = xRv, wbar = z0, vPrev = z0, vCurr = z0,
              yCurr = z0, vNext = z0, vUnit = z0, alpha = 0.0, beta = 0.0, oldb = 0.0,
              gbar = 0.0, dbar = 0.0, epsln = 0.0, zbar = 0.0, zetaOld = 0.0,
              cs = ~1.0, sn = 0.0, firstStep = true, iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
        | Rgmres =>
            mkNeedMv (c, StGmres {
              phase = GmInitAx, x = xRv, r = z0, vBasisRev = [], zBasisRev = [],
              curZ = z0, hColsRev = [], givensRev = [], gRev = [],
              j = 0, iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
        | Cgs =>
            mkNeedMv (c, StCgs {
              phase = CgsInitAx, x = xRv, r = z0, rTilde = z0, u = z0, p = z0,
              pHat = z0, q = z0, uPlusQ = z0, uHat = z0, rho = (0.0, 0.0),
              alpha = (0.0, 0.0), iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
        | BiCgStabL =>
            mkNeedMv (c, StBicg {
              phase = BcInitAx, x = xRv, x0Saved = xRv, rTilde = z0,
              rList = Vector.fromList [], uList = Vector.fromList [],
              tmpVec = xRv, rho = (1.0, 0.0), alpha = (0.0, 0.0), omega = (1.0, 0.0),
              iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
        | Tfqmr =>
            mkNeedMv (c, StTfqmr {
              phase = TfInitAx, x = xRv, r0 = z0, rTilde = z0, w = z0, y1 = z0,
              y2 = z0, v = z0, d = z0, uHat = z0, ay1 = z0, ay2 = z0,
              rho = (0.0, 0.0), alpha = (0.0, 0.0), tau = 0.0, theta = 0.0,
              eta = (0.0, 0.0), iter = 0, resNorm = bNorm, histRev = []
            }, xRv)
      else
        case #method opts of
          Cg => cgStartWithR (c, z0, bRv)
        | Minres => minresStartWithR (c, z0, bRv)
        | Symmlq => symmlqStartWithR (c, z0, bRv)
        | Rgmres => gmresStartCycle (c, z0, bRv, 0, [bNorm2])
        | Cgs => cgsStartWithR (c, z0, bRv)
        | BiCgStabL => bicgStartWithR (c, z0, bRv)
        | Tfqmr => tfqmrStartWithR (c, z0, bRv)
    end

  fun step (State {ctx, data}) (resp : 'a response) : 'a action =
    case data of
      StCg d => stepCg (ctx, d, resp)
    | StMinres d => stepMinres (ctx, d, resp)
    | StSymmlq d => stepSymmlq (ctx, d, resp)
    | StGmres d => stepGmres (ctx, d, resp)
    | StCgs d => stepCgs (ctx, d, resp)
    | StBicg d => stepBicg (ctx, d, resp)
    | StTfqmr d => stepTfqmr (ctx, d, resp)

  fun run (opts : options) {a : 'a LO.t, b : 'a T.t, x0 : 'a T.t option, precond : 'a LO.t option}
      : 'a SK.solve_result =
    let
      val who = "SparseKrylovRev.run"
      val (nr, nc) = LO.shape a
      val () =
        if nr <> nc then E.fail (E.NotSquare, who ^ ": operator a must be square")
        else if T.rank b <> 1 orelse T.size b <> nr then
          E.fail (E.DimensionMismatch, who ^ ": b length must match operator dimension")
        else ()
      val () = S.checkSameDtype (LO.dtype a, T.dtype b)
      val () =
        case precond of
          NONE => ()
        | SOME p =>
            let val () = S.checkSameDtype (LO.dtype a, LO.dtype p)
            in
              if LO.shape p <> (nr, nr) then
                E.fail (E.DimensionMismatch, who ^ ": precond shape must match operator shape")
              else ()
            end
      val optsEff : options = {
        method = #method opts,
        rtol = #rtol opts,
        atol = #atol opts,
        maxIter = #maxIter opts,
        restart = #restart opts,
        ell = #ell opts,
        usePrecond = Option.isSome precond,
        precondSide = #precondSide opts,
        normType = #normType opts,
        anorm = #anorm opts,
        monitor = false
      }
      fun drive act =
        case act of
          Done res => res
        | NeedMatVec {state, input} =>
            drive (step state (MatVecResult (LO.matvec (a, input))))
        | NeedPrecond {state, input} =>
            (case precond of
               SOME p => drive (step state (PrecondResult (LO.matvec (p, input))))
             | NONE => drive (step state (PrecondResult input)))
        | Monitor {state, ...} =>
            drive (step state Continue)
    in
      drive (init optsEff {b = b, x0 = x0})
    end

  fun currentIteration (State {data, ...}) : int =
    case data of
      StCg d => #iter d
    | StMinres d => #iter d
    | StSymmlq d => #iter d
    | StGmres d => #iter d
    | StCgs d => #iter d
    | StBicg d => #iter d
    | StTfqmr d => #iter d

  fun currentResidualNorm (State {data, ...}) : real =
    case data of
      StCg d => #resNorm d
    | StMinres d => #resNorm d
    | StSymmlq d => #resNorm d
    | StGmres d => #resNorm d
    | StCgs d => #resNorm d
    | StBicg d => #resNorm d
    | StTfqmr d => #resNorm d

  fun currentSolution (State {ctx, data}) : 'a T.t =
    let
      val rv =
        case data of
          StCg d => #x d
        | StMinres d => #x d
        | StSymmlq d => #xBest d
        | StGmres d =>
            if #j d > 0 then
              gmresSolveX (ctx, #x d, #vBasisRev d, #zBasisRev d, #hColsRev d, #gRev d, #j d)
            else #x d
        | StCgs d => #x d
        | StBicg d => #x d
        | StTfqmr d => #x d
    in
      rvToTensor (#dt ctx, #isCpx ctx, #n ctx, rv)
    end

  fun methodOf (State {ctx, ...}) : method = #method (#opts ctx)
end
