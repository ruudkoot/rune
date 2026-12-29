(* Matrix-free Krylov iterative solvers for SPD, symmetric/Hermitian indefinite,
   general non-symmetric, and rectangular damped least-squares systems over
   `'a LinearOp.t` across `F64`, `F32`, `C128`, and `C64`.

   Implements: SPARSE_KRYLOV *)
structure SparseKrylov :> SPARSE_KRYLOV =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure LO = LinearOp
  structure S = SparseStorage

  datatype stop_reason =
      Converged
    | MaxIterReached
    | Breakdown of string
    | Stagnated
    | NonFinite

  type 'a solve_result = {
    solution : 'a T.t,
    residualNorm : real,
    relativeResidual : real,
    iterations : int,
    converged : bool,
    reason : stop_reason,
    history : real vector
  }

  datatype precond_side = Left | Right | Split

  type options = {
    rtol : real,
    atol : real,
    maxIter : int,
    restart : int,
    outerK : int,
    s : int,
    ell : int,
    damp : real,
    btol : real,
    conlim : real,
    precondSide : precond_side,
    callback : (int * real -> unit) option
  }

  val defaultOptions : options = {
    rtol = 1.0e~8,
    atol = 0.0,
    maxIter = 1000,
    restart = 30,
    outerK = 3,
    s = 4,
    ell = 2,
    damp = 0.0,
    btol = 1.0e~8,
    conlim = 1.0e8,
    precondSide = Left,
    callback = NONE
  }

  (* ---- Dtype, Option & Dimension Validation ---- *)

  fun checkSupportedDtype (dt : 'a D.dtype, who : string) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail (E.InvalidDtype,
             (who ^ " supports F64, F32, C128, C64; got " ^ D.name dt))

  fun checkFiniteRealArr (arr : RealArray.array, len : int) : bool =
    let
      fun loop i =
        if i >= len then true
        else Real.isFinite (RealArray.sub (arr, i)) andalso loop (i + 1)
    in
      loop 0
    end

  fun checkFiniteRealVec (rv : RealVector.vector) : bool =
    let
      val len = RealVector.length rv
      fun loop i =
        if i >= len then true
        else Real.isFinite (RealVector.sub (rv, i)) andalso loop (i + 1)
    in
      loop 0
    end

  fun validateOptions (opts : options, who : string) : unit =
    if not (Real.isFinite (#rtol opts)) orelse #rtol opts < 0.0 then
      E.fail (E.InvalidOption, (who ^ ": rtol must be finite and >= 0"))
    else if not (Real.isFinite (#atol opts)) orelse #atol opts < 0.0 then
      E.fail (E.InvalidOption, (who ^ ": atol must be finite and >= 0"))
    else if #maxIter opts < 0 then
      E.fail (E.InvalidOption, (who ^ ": maxIter must be >= 0"))
    else if #restart opts < 1 then
      E.fail (E.InvalidOption, (who ^ ": restart must be >= 1"))
    else if #outerK opts < 0 then
      E.fail (E.InvalidOption, (who ^ ": outerK must be >= 0"))
    else if #s opts < 1 then
      E.fail (E.InvalidOption, (who ^ ": s must be >= 1"))
    else if #ell opts < 1 then
      E.fail (E.InvalidOption, (who ^ ": ell must be >= 1"))
    else if not (Real.isFinite (#damp opts)) orelse #damp opts < 0.0 then
      E.fail (E.InvalidOption, (who ^ ": damp must be finite and >= 0"))
    else if not (Real.isFinite (#btol opts)) orelse #btol opts < 0.0 then
      E.fail (E.InvalidOption, (who ^ ": btol must be finite and >= 0"))
    else if not (Real.isFinite (#conlim opts)) orelse #conlim opts < 0.0 then
      E.fail (E.InvalidOption, (who ^ ": conlim must be finite and >= 0"))
    else ()

  fun tensorToArr (isCpx : bool, t : 'a T.t, who : string) : RealArray.array =
    if not isCpx then
      let
        val tf =
          case DT.pack (T.contiguous t) of
            DT.F64 f => f
          | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous t)))
        val rv = T.toRealVector tf
        val n = RealVector.length rv
      in
        if not (checkFiniteRealVec rv) then
          E.fail (E.NonFiniteInput, (who ^ ": non-finite value in input tensor"))
        else
          let val arr = RealArray.array (n, 0.0)
          in RealArray.copyVec {src = rv, dst = arr, di = 0}; arr end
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
        fun cp i =
          if i >= n then ()
          else
            let val {re, im} = Vector.sub (cv, i)
            in
              if Real.isFinite re andalso Real.isFinite im then
                (RealArray.update (arr, 2 * i, re);
                 RealArray.update (arr, 2 * i + 1, im);
                 cp (i + 1))
              else
                E.fail (E.NonFiniteInput, (who ^ ": non-finite value in complex input tensor"))
            end
        val () = cp 0
      in
        arr
      end

  fun arrToTensor (dt : 'a D.dtype, isCpx : bool, n : int, arr : RealArray.array) : 'a T.t =
    if not isCpx then
      let val tf = T.fromRealVector ([n], RealArray.vector arr)
      in
        case D.id dt of
          D.F64 => DT.unpackExn dt (DT.F64 tf)
        | _ => T.cast dt tf
      end
    else
      let
        val cv = Vector.tabulate (n, fn i =>
          {re = RealArray.sub (arr, 2 * i), im = RealArray.sub (arr, 2 * i + 1)})
        val tc = T.fromVector D.c128 ([n], cv)
      in
        case D.id dt of
          D.C128 => DT.unpackExn dt (DT.C128 tc)
        | _ => T.cast dt tc
      end

  fun tensorToArrAllowNonFinite (isCpx : bool, t : 'a T.t) : RealArray.array * bool =
    if not isCpx then
      let
        val tf =
          case DT.pack (T.contiguous t) of
            DT.F64 f => f
          | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous t)))
        val rv = T.toRealVector tf
        val n = RealVector.length rv
        val arr = RealArray.array (n, 0.0)
        val () = RealArray.copyVec {src = rv, dst = arr, di = 0}
      in
        (arr, checkFiniteRealVec rv)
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
        val ok = ref true
        fun cp i =
          if i >= n then ()
          else
            let val {re, im} = Vector.sub (cv, i)
            in
              if not (Real.isFinite re andalso Real.isFinite im) then ok := false else ();
              RealArray.update (arr, 2 * i, re);
              RealArray.update (arr, 2 * i + 1, im);
              cp (i + 1)
            end
        val () = cp 0
      in
        (arr, !ok)
      end

  (* ---- Dense Array Vector Primitives (Real & Interleaved C128) ---- *)

  fun vLen (isCpx : bool, n : int) = if isCpx then 2 * n else n

  fun vZeros (isCpx : bool, n : int) = RealArray.array (vLen (isCpx, n), 0.0)

  fun vCopy (src : RealArray.array, dst : RealArray.array, len : int) : unit =
    let
      fun lp i = if i >= len then () else (RealArray.update (dst, i, RealArray.sub (src, i)); lp (i + 1))
    in lp 0 end

  fun vClone (src : RealArray.array, len : int) : RealArray.array =
    let val d = RealArray.array (len, 0.0) in vCopy (src, d, len); d end

  fun vNorm2 (arr : RealArray.array, len : int) : real =
    let
      fun findMx (i, mx) =
        if i >= len then mx
        else findMx (i + 1, Real.max (mx, Real.abs (RealArray.sub (arr, i))))
      val mx = findMx (0, 0.0)
    in
      if not (Real.isFinite mx) then mx
      else if Real.== (mx, 0.0) then 0.0
      else
        let
          fun sumSq (i, acc) =
            if i >= len then acc
            else let val t = RealArray.sub (arr, i) / mx in sumSq (i + 1, acc + t * t) end
        in
          mx * Math.sqrt (sumSq (0, 0.0))
        end
    end

  (* x^H y *)
  fun vDotC (isCpx : bool, n : int, x : RealArray.array, y : RealArray.array) : real * real =
    if not isCpx then
      let
        fun lp (i, acc) =
          if i >= n then (acc, 0.0)
          else lp (i + 1, acc + RealArray.sub (x, i) * RealArray.sub (y, i))
      in lp (0, 0.0) end
    else
      let
        fun lp (i, ar, ai) =
          if i >= n then (ar, ai)
          else
            let
              val xr = RealArray.sub (x, 2 * i)
              val xi = RealArray.sub (x, 2 * i + 1)
              val yr = RealArray.sub (y, 2 * i)
              val yi = RealArray.sub (y, 2 * i + 1)
            in
              lp (i + 1, ar + xr * yr + xi * yi, ai + xr * yi - xi * yr)
            end
      in lp (0, 0.0, 0.0) end

  (* y := a * x + y *)
  fun vAxpyC (isCpx : bool, n : int, ar : real, ai : real, x : RealArray.array, y : RealArray.array) : unit =
    if not isCpx then
      let
        fun lp i =
          if i >= n then ()
          else (RealArray.update (y, i, RealArray.sub (y, i) + ar * RealArray.sub (x, i)); lp (i + 1))
      in lp 0 end
    else
      let
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealArray.sub (x, 2 * i)
              val xi = RealArray.sub (x, 2 * i + 1)
            in
              RealArray.update (y, 2 * i, RealArray.sub (y, 2 * i) + (ar * xr - ai * xi));
              RealArray.update (y, 2 * i + 1, RealArray.sub (y, 2 * i + 1) + (ar * xi + ai * xr));
              lp (i + 1)
            end
      in lp 0 end

  (* z := x - a * y *)
  fun vSubScaled (isCpx : bool, n : int, x : RealArray.array, ar : real, ai : real, y : RealArray.array, z : RealArray.array) : unit =
    if not isCpx then
      let
        fun lp i =
          if i >= n then ()
          else (RealArray.update (z, i, RealArray.sub (x, i) - ar * RealArray.sub (y, i)); lp (i + 1))
      in lp 0 end
    else
      let
        fun lp i =
          if i >= n then ()
          else
            let
              val yr = RealArray.sub (y, 2 * i)
              val yi = RealArray.sub (y, 2 * i + 1)
            in
              RealArray.update (z, 2 * i, RealArray.sub (x, 2 * i) - (ar * yr - ai * yi));
              RealArray.update (z, 2 * i + 1, RealArray.sub (x, 2 * i + 1) - (ar * yi + ai * yr));
              lp (i + 1)
            end
      in lp 0 end

  (* x := a * x *)
  fun vScaleC (isCpx : bool, n : int, ar : real, ai : real, x : RealArray.array) : unit =
    if not isCpx then
      let fun lp i = if i >= n then () else (RealArray.update (x, i, ar * RealArray.sub (x, i)); lp (i + 1))
      in lp 0 end
    else
      let
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealArray.sub (x, 2 * i)
              val xi = RealArray.sub (x, 2 * i + 1)
            in
              RealArray.update (x, 2 * i, ar * xr - ai * xi);
              RealArray.update (x, 2 * i + 1, ar * xi + ai * xr);
              lp (i + 1)
            end
      in lp 0 end

  fun cMul (ar : real, ai : real, br : real, bi : real) : real * real =
    (ar * br - ai * bi, ar * bi + ai * br)

  fun cDiv (ar : real, ai : real, br : real, bi : real) : real * real =
    if Real.abs br >= Real.abs bi then
      let val r = bi / br; val d = br + r * bi
      in ((ar + r * ai) / d, (ai - r * ar) / d) end
    else
      let val r = br / bi; val d = bi + r * br
      in ((ar * r + ai) / d, (ai * r - ar) / d) end

  fun cAbs (re : real, im : real) : real = S.hypot (re, im)

  (* ---- Problem Preparation & Operator Helpers ---- *)

  type 'a ctx = {
    dt : 'a D.dtype,
    isCpx : bool,
    m : int,
    n : int,
    lenM : int,
    lenN : int,
    bArr : RealArray.array,
    bNorm : real,
    tol : real,
    xArr : RealArray.array,
    applyA : RealArray.array -> RealArray.array * bool,
    applyAT : RealArray.array -> RealArray.array * bool,
    applyM : RealArray.array -> RealArray.array * bool,
    applyMT : RealArray.array -> RealArray.array * bool,
    hasM : bool
  }

  fun prepareProblem (who : string, requireSquare : bool, opts : options,
                      {a = op1 : 'a LO.t, b : 'a T.t, x0 : 'a T.t option, precond : 'a LO.t option})
      : 'a ctx =
    let
      val () = validateOptions (opts, who)
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, who)
      val (m, n) = LO.shape op1
      val () =
        if requireSquare andalso m <> n then
          E.fail (E.NotSquare, (who ^ ": expected square operator, got " ^ Int.toString m ^ " x " ^ Int.toString n))
        else ()
      val () = S.checkSameDtype (dt, T.dtype b)
      val () =
        if T.rank b <> 1 orelse T.size b <> m then
          E.fail (E.DimensionMismatch,
            (who ^ ": b must be 1-D of length " ^ Int.toString m ^ ", got size " ^ Int.toString (T.size b)))
        else ()
      val bArr = tensorToArr (isCpx, b, who)
      val xArr =
        case x0 of
          NONE => vZeros (isCpx, n)
        | SOME xv =>
            (S.checkSameDtype (dt, T.dtype xv);
             if T.rank xv <> 1 orelse T.size xv <> n then
               E.fail (E.DimensionMismatch,
                 (who ^ ": x0 must be 1-D of length " ^ Int.toString n ^ ", got size " ^ Int.toString (T.size xv)))
             else tensorToArr (isCpx, xv, who))
      val () =
        case precond of
          NONE => ()
        | SOME mp =>
            let
              val () = S.checkSameDtype (dt, LO.dtype mp)
              val (mr, mc) = LO.shape mp
              val expectedDim = n
            in
              if mr <> expectedDim orelse mc <> expectedDim then
                E.fail (E.DimensionMismatch,
                  (who ^ ": preconditioner shape (" ^ Int.toString mr ^ ", " ^ Int.toString mc
                   ^ ") incompatible with (" ^ Int.toString expectedDim ^ ", " ^ Int.toString expectedDim ^ ")"))
              else ()
            end
      val lenM = vLen (isCpx, m)
      val lenN = vLen (isCpx, n)
      val bNorm = vNorm2 (bArr, lenM)
      val tol = Real.max (#rtol opts * bNorm, #atol opts)
      fun wrapMv (f : 'a T.t -> 'a T.t) (dimIn : int) (arr : RealArray.array) =
        tensorToArrAllowNonFinite (isCpx, f (arrToTensor (dt, isCpx, dimIn, arr)))
      val applyA = wrapMv (fn v => LO.matvec (op1, v)) n
      val applyAT = wrapMv (fn v => LO.rmatvec (op1, v)) m
      val (applyM, applyMT, hasM) =
        case precond of
          NONE => ((fn v => (vClone (v, lenN), true)), (fn v => (vClone (v, lenN), true)), false)
        | SOME mp =>
            let
              val mr = LO.rows mp
              val am = wrapMv (fn v => LO.matvec (mp, v)) mr
              val amt = wrapMv (fn v =>
                LO.rmatvec (mp, v)
                handle E.Error {code = E.UnsupportedOperation, ...} => LO.matvec (mp, v)) mr
            in
              (am, amt, true)
            end
    in
      {
        dt = dt, isCpx = isCpx, m = m, n = n, lenM = lenM, lenN = lenN,
        bArr = bArr, bNorm = bNorm, tol = tol, xArr = xArr,
        applyA = applyA, applyAT = applyAT, applyM = applyM, applyMT = applyMT,
        hasM = hasM
      }
    end

  fun mkResult (c : 'a ctx, x : RealArray.array, rNorm : real, iters : int,
                reason : stop_reason, histRev : real list) : 'a solve_result =
    let
      val rel =
        if Real.== (#bNorm c, 0.0) then
          if Real.== (rNorm, 0.0) then 0.0 else Real.posInf
        else rNorm / #bNorm c
    in
      {
        solution = arrToTensor (#dt c, #isCpx c, #n c, x),
        residualNorm = rNorm,
        relativeResidual = rel,
        iterations = iters,
        converged = (reason = Converged),
        reason = reason,
        history = Vector.fromList (List.rev histRev)
      }
    end

  fun notify (opts : options) (iter : int, rNorm : real) : unit =
    case #callback opts of
      NONE => ()
    | SOME cb => cb (iter, rNorm)

  fun computeResidual (c : 'a ctx, x : RealArray.array) : RealArray.array * real * bool =
    let
      val (ax, ok) = (#applyA c) x
    in
      if not ok then (vZeros (#isCpx c, #m c), Real.posInf, false)
      else
        let
          val r = vZeros (#isCpx c, #m c)
          val () = vSubScaled (#isCpx c, #m c, #bArr c, 1.0, 0.0, ax, r)
          val rn = vNorm2 (r, #lenM c)
        in
          (r, rn, Real.isFinite rn)
        end
    end

  (* ---- 1. Preconditioned Conjugate Gradient (CG) ---- *)

  fun cg (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.cg", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val (z0, okZ0) = (#applyM c) r0
            in
              if not okZ0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
              else
                let
                  val p = vClone (z0, len)
                  val (rho0, _) = vDotC (isCpx, n, r0, z0)
                  fun loop (iter, r, z, rho, rNorm, hist) =
                    if not (Real.isFinite rho) then mkResult (c, x, rNorm, iter, NonFinite, hist)
                    else if rho <= 0.0 then mkResult (c, x, rNorm, iter, Breakdown "non-positive r^H z", hist)
                    else if iter >= maxIt then mkResult (c, x, rNorm, iter, MaxIterReached, hist)
                    else
                      let
                        val (q, okQ) = (#applyA c) p
                      in
                        if not okQ then mkResult (c, x, rNorm, iter, NonFinite, hist)
                        else
                          let
                            val (pq, _) = vDotC (isCpx, n, p, q)
                          in
                            if not (Real.isFinite pq) then mkResult (c, x, rNorm, iter, NonFinite, hist)
                            else if pq <= 0.0 then
                              mkResult (c, x, rNorm, iter, Breakdown "non-positive p^H A p", hist)
                            else if not (Real.isFinite (rho / pq)) then
                              mkResult (c, x, rNorm, iter, Breakdown "zero p^H A p", hist)
                            else
                              let
                                val alpha = rho / pq
                                val () = vAxpyC (isCpx, n, alpha, 0.0, p, x)
                                val nextIt = iter + 1
                                val (rNext, okR) =
                                  if nextIt mod 50 = 0 then
                                    let val (rt, _, ok) = computeResidual (c, x) in (rt, ok) end
                                  else
                                    (vAxpyC (isCpx, n, ~alpha, 0.0, q, r); (r, checkFiniteRealArr (r, len)))
                                val rn = vNorm2 (rNext, len)
                                val () = notify opts (nextIt, rn)
                                val hist' = rn :: hist
                              in
                                if not okR orelse not (Real.isFinite rn) then
                                  mkResult (c, x, rn, nextIt, NonFinite, hist')
                                else if rn <= #tol c then
                                  let
                                    val (rt, rTrue, okT) = computeResidual (c, x)
                                  in
                                    if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                    else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                    else if nextIt >= maxIt then mkResult (c, x, rTrue, nextIt, MaxIterReached, hist')
                                    else
                                      let val (zNext, okZ) = (#applyM c) rt
                                      in
                                        if not okZ then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                        else
                                          let
                                            val (rhoNew, _) = vDotC (isCpx, n, rt, zNext)
                                            val beta = rhoNew / rho
                                            val () = vScaleC (isCpx, n, beta, 0.0, p)
                                            val () = vAxpyC (isCpx, n, 1.0, 0.0, zNext, p)
                                          in
                                            loop (nextIt, rt, zNext, rhoNew, rTrue, hist')
                                          end
                                      end
                                  end
                                else if nextIt >= maxIt then
                                  mkResult (c, x, rn, nextIt, MaxIterReached, hist')
                                else
                                  let val (zNext, okZ) = (#applyM c) rNext
                                  in
                                    if not okZ then mkResult (c, x, rn, nextIt, NonFinite, hist')
                                    else
                                      let
                                        val (rhoNew, _) = vDotC (isCpx, n, rNext, zNext)
                                        val beta = rhoNew / rho
                                        val () = vScaleC (isCpx, n, beta, 0.0, p)
                                        val () = vAxpyC (isCpx, n, 1.0, 0.0, zNext, p)
                                      in
                                        loop (nextIt, rNext, zNext, rhoNew, rn, hist')
                                      end
                                  end
                              end
                          end
                      end
                  val _ = z0
                in
                  loop (0, r0, z0, rho0, r0Norm, [r0Norm])
                end
            end
        end
    end

  (* ---- 2. MINRES (Paige-Saunders) ---- *)

  fun symOrtho (a : real, b : real) : real * real * real =
    if Real.== (b, 0.0) then (if a >= 0.0 then 1.0 else ~1.0, 0.0, Real.abs a)
    else if Real.== (a, 0.0) then (0.0, if b >= 0.0 then 1.0 else ~1.0, Real.abs b)
    else if Real.abs b > Real.abs a then
      let val t = a / b; val s = (if b >= 0.0 then 1.0 else ~1.0) / Math.sqrt (1.0 + t * t); val c = s * t
      in (c, s, b / s) end
    else
      let val t = b / a; val c = (if a >= 0.0 then 1.0 else ~1.0) / Math.sqrt (1.0 + t * t); val s = c * t
      in (c, s, a / c) end

  fun minres (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.minres", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val (z1, okZ1) = (#applyM c) r0
            in
              if not okZ1 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
              else
                let
                  val (beta1Sq, _) = vDotC (isCpx, n, r0, z1)
                in
                  if not (Real.isFinite beta1Sq) then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
                  else if beta1Sq <= 0.0 then mkResult (c, x, r0Norm, 0, Breakdown "non-SPD preconditioner in minres", [r0Norm])
                  else
                    let
                      val beta1 = Math.sqrt beta1Sq
                      val r1 = vClone (r0, len)
                      val r2 = vClone (r0, len)
                      val w = vZeros (isCpx, n)
                      val w2 = vZeros (isCpx, n)
                      fun loop (iter, r1Arr, r2Arr, zArr, beta, oldBeta, phiBar,
                                dOld, dBar, epsln, cOld, sOld, w1Arr, w2Arr, hist) =
                        if iter >= maxIt then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, iter, MaxIterReached, hist) end
                        else
                          let
                            val s = 1.0 / beta
                            val v = vClone (zArr, len)
                            val () = vScaleC (isCpx, n, s, 0.0, v)
                            val (y0, okA) = (#applyA c) v
                          in
                            if not okA then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, iter, NonFinite, hist) end
                            else
                              let
                                val () = if iter >= 1 then vAxpyC (isCpx, n, ~(beta / oldBeta), 0.0, r1Arr, y0) else ()
                                val (alpha, _) = vDotC (isCpx, n, v, y0)
                                val () = vAxpyC (isCpx, n, ~(alpha / beta), 0.0, r2Arr, y0)
                                val r1Next = r2Arr
                                val r2Next = y0
                                val (zNext, okZ) = (#applyM c) r2Next
                              in
                                if not okZ then
                                  let val (_, rn, _) = computeResidual (c, x)
                                  in mkResult (c, x, rn, iter, NonFinite, hist) end
                                else
                                  let
                                    val (bNextSq, _) = vDotC (isCpx, n, r2Next, zNext)
                                  in
                                    if not (Real.isFinite bNextSq) then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                    else if bNextSq < 0.0 then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, iter, Breakdown "non-SPD preconditioner in minres", hist) end
                                    else
                                      let
                                        val betaNext = Math.sqrt bNextSq
                                        val oldb = beta
                                        val delta = cOld * dBar + sOld * alpha
                                        val gbar = sOld * dBar - cOld * alpha
                                        val epsNew = betaNext * sOld
                                        val dbarNew = ~cOld * betaNext
                                        val (cs, sn, gamma) = symOrtho (gbar, betaNext)
                                        val phi = cs * phiBar
                                        val phiBarNext = sn * phiBar
                                        (* w_new = (v - epsln * w1 - delta * w2) / gamma *)
                                        val wNew = vClone (v, len)
                                        val () = vAxpyC (isCpx, n, ~epsln, 0.0, w1Arr, wNew)
                                        val () = vAxpyC (isCpx, n, ~delta, 0.0, w2Arr, wNew)
                                      in
                                        if gamma <= 1.0e~300 then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, iter + 1, Breakdown "singular tridiagonal in minres", hist) end
                                        else
                                          let
                                            val () = vScaleC (isCpx, n, 1.0 / gamma, 0.0, wNew)
                                            val () = vAxpyC (isCpx, n, phi, 0.0, wNew, x)
                                            val nextIt = iter + 1
                                            val estNorm =
                                              if #hasM c then
                                                let val (_, rn, _) = computeResidual (c, x) in rn end
                                              else Real.abs phiBarNext
                                            val () = notify opts (nextIt, estNorm)
                                            val hist' = estNorm :: hist
                                          in
                                            if estNorm <= #tol c orelse betaNext <= 1.0e~300 then
                                              let val (_, rTrue, okT) = computeResidual (c, x)
                                              in
                                                if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                                else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                                else if betaNext <= 1.0e~300 then
                                                  mkResult (c, x, rTrue, nextIt, Breakdown "exact breakdown in minres", hist')
                                                else
                                                  loop (nextIt, r1Next, r2Next, zNext, betaNext, oldb, phiBarNext,
                                                        delta, dbarNew, epsNew, cs, sn, w2Arr, wNew, hist')
                                              end
                                            else
                                              loop (nextIt, r1Next, r2Next, zNext, betaNext, oldb, phiBarNext,
                                                    delta, dbarNew, epsNew, cs, sn, w2Arr, wNew, hist')
                                          end
                                      end
                                  end
                              end
                          end
                      val _ = (w, w2)
                    in
                      loop (0, r1, r2, z1, beta1, beta1, beta1, 0.0, 0.0, 0.0, ~1.0, 0.0, w, w2, [r0Norm])
                    end
                end
            end
        end
    end

  (* ---- 3. SYMMLQ (Paige-Saunders) ---- *)

  fun symmlq (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.symmlq", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x0 = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x0, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x0)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x0, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x0, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x0, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val (z1, okZ1) = (#applyM c) r0
            in
              if not okZ1 then mkResult (c, x0, r0Norm, 0, NonFinite, [r0Norm])
              else
                let val (b1Sq, _) = vDotC (isCpx, n, r0, z1)
                in
                  if not (Real.isFinite b1Sq) then mkResult (c, x0, r0Norm, 0, NonFinite, [r0Norm])
                  else if b1Sq <= 0.0 then mkResult (c, x0, r0Norm, 0, Breakdown "non-SPD preconditioner in symmlq", [r0Norm])
                  else
                    let
                      val beta1 = Math.sqrt b1Sq
                      fun runSymmlq () =
                        let
                          val r1B = vClone (r0, len)
                          val r2B = vClone (r0, len)
                          val zB = ref z1
                          val betaB = ref beta1
                          val oldbB = ref beta1
                          val gbarB = ref 0.0
                          val dbarB = ref 0.0
                          val rhs1 = ref beta1
                          val rhs2 = ref 0.0
                          val xLB = vClone (x0, len)
                          val wBarB = vClone (z1, len)
                          val () = vScaleC (isCpx, n, 1.0 / beta1, 0.0, wBarB)
                          val histB = ref [r0Norm]

                          fun runLoop iter =
                            if iter >= maxIt then
                              let
                                val xc = vClone (xLB, len)
                                val () = if Real.abs (!gbarB) > 1.0e~300 then vAxpyC (isCpx, n, (!rhs1) / (!gbarB), 0.0, wBarB, xc) else ()
                                val (_, rnL, _) = computeResidual (c, xLB)
                                val (_, rnC, _) = computeResidual (c, xc)
                              in
                                if rnC < rnL then mkResult (c, xc, rnC, iter, MaxIterReached, !histB)
                                else mkResult (c, xLB, rnL, iter, MaxIterReached, !histB)
                              end
                            else
                              let
                                val bCur = !betaB
                                val v = vClone (!zB, len)
                                val () = vScaleC (isCpx, n, 1.0 / bCur, 0.0, v)
                                val (y0, okA) = (#applyA c) v
                              in
                                if not okA then
                                  let val (_, rn, _) = computeResidual (c, xLB)
                                  in mkResult (c, xLB, rn, iter, NonFinite, !histB) end
                                else
                                  let
                                    val () = if iter >= 1 then vAxpyC (isCpx, n, ~(bCur / (!oldbB)), 0.0, r1B, y0) else ()
                                    val (alpha, _) = vDotC (isCpx, n, v, y0)
                                    val () = vAxpyC (isCpx, n, ~(alpha / bCur), 0.0, r2B, y0)
                                    val () = vCopy (r2B, r1B, len)
                                    val () = vCopy (y0, r2B, len)
                                    val (zNext, okZ) = (#applyM c) r2B
                                  in
                                    if not okZ then
                                      let val (_, rn, _) = computeResidual (c, xLB)
                                      in mkResult (c, xLB, rn, iter, NonFinite, !histB) end
                                    else
                                      let val (bNextSq, _) = vDotC (isCpx, n, r2B, zNext)
                                      in
                                        if not (Real.isFinite bNextSq) then
                                          let val (_, rn, _) = computeResidual (c, xLB)
                                          in mkResult (c, xLB, rn, iter, NonFinite, !histB) end
                                        else if bNextSq < 0.0 then
                                          let val (_, rn, _) = computeResidual (c, xLB)
                                          in mkResult (c, xLB, rn, iter, Breakdown "non-SPD preconditioner in symmlq", !histB) end
                                        else
                                          let
                                            val betaNext = Math.sqrt bNextSq
                                            val () = oldbB := bCur
                                            val () = betaB := betaNext
                                            val () = zB := zNext
                                            val nextIt = iter + 1
                                          in
                                            if iter = 0 then
                                              (gbarB := alpha;
                                               dbarB := betaNext;
                                               let
                                                 val xc = vClone (xLB, len)
                                                 val () =
                                                   if Real.abs alpha > 1.0e~300 then
                                                     vAxpyC (isCpx, n, beta1 / alpha, 0.0, wBarB, xc)
                                                   else ()
                                                 val (_, rTrue, okT) = computeResidual (c, xc)
                                                 val () = notify opts (nextIt, rTrue)
                                                 val () = histB := rTrue :: !histB
                                               in
                                                 if not okT then mkResult (c, xc, rTrue, nextIt, NonFinite, !histB)
                                                 else if rTrue <= #tol c then mkResult (c, xc, rTrue, nextIt, Converged, !histB)
                                                 else if betaNext <= 1.0e~300 then
                                                   mkResult (c, xc, rTrue, nextIt, Breakdown "exact breakdown in symmlq", !histB)
                                                 else runLoop nextIt
                                               end)
                                            else
                                              let
                                                val (cs, sn, gamma) = symOrtho (!gbarB, bCur)
                                              in
                                                if gamma <= 1.0e~300 then
                                                  let val (_, rn, _) = computeResidual (c, xLB)
                                                  in mkResult (c, xLB, rn, nextIt, Breakdown "singular tridiagonal in symmlq", !histB) end
                                                else
                                                  let
                                                    val delta = cs * (!dbarB) + sn * alpha
                                                    val gbarNew = sn * (!dbarB) - cs * alpha
                                                    val eps = sn * betaNext
                                                    val dbarNew = ~cs * betaNext
                                                    val zVal = (!rhs1) / gamma
                                                    val () = vAxpyC (isCpx, n, zVal * cs, 0.0, wBarB, xLB)
                                                    val () = vAxpyC (isCpx, n, zVal * sn, 0.0, v, xLB)
                                                    val wTmp = vClone (wBarB, len)
                                                    val () = vScaleC (isCpx, n, sn, 0.0, wTmp)
                                                    val () = vAxpyC (isCpx, n, ~cs, 0.0, v, wTmp)
                                                    val () = vCopy (wTmp, wBarB, len)
                                                    val () = gbarB := gbarNew
                                                    val () = dbarB := dbarNew
                                                    val () = rhs1 := !rhs2 - delta * zVal
                                                    val () = rhs2 := ~(eps * zVal)
                                                    val xc = vClone (xLB, len)
                                                    val () =
                                                      if Real.abs gbarNew > 1.0e~300 then
                                                        vAxpyC (isCpx, n, (!rhs1) / gbarNew, 0.0, wBarB, xc)
                                                      else ()
                                                    val (_, rnL, okL) = computeResidual (c, xLB)
                                                    val (_, rnC, okC) = computeResidual (c, xc)
                                                    val (bestX, bestR, okB) =
                                                      if okC andalso (not okL orelse rnC <= rnL) then (xc, rnC, okC)
                                                      else (xLB, rnL, okL)
                                                    val () = notify opts (nextIt, bestR)
                                                    val () = histB := bestR :: !histB
                                                  in
                                                    if not okB then mkResult (c, bestX, bestR, nextIt, NonFinite, !histB)
                                                    else if bestR <= #tol c then mkResult (c, bestX, bestR, nextIt, Converged, !histB)
                                                    else if betaNext <= 1.0e~300 then
                                                      mkResult (c, bestX, bestR, nextIt, Breakdown "exact breakdown in symmlq", !histB)
                                                    else runLoop nextIt
                                                  end
                                              end
                                          end
                                      end
                                  end
                              end
                        in
                          runLoop 0
                        end
                    in
                      runSymmlq ()
                    end
                end
            end
        end
    end

  (* ---- 4, 5, 6. GMRES, FGMRES & LGMRES (with 2-pass MGS/DGKS) ---- *)

  fun solveUpperTri (isCpx : bool, k : int, hRe : RealArray.array, hIm : RealArray.array,
                     stride : int, gRe : RealArray.array, gIm : RealArray.array) : (RealVector.vector * RealVector.vector) option =
    let
      val yRe = RealArray.array (k, 0.0)
      val yIm = RealArray.array (k, 0.0)
      fun back i =
        if i < 0 then true
        else
          let
            fun sumR (j, sr, si) =
              if j >= k then (sr, si)
              else
                let
                  val hr = RealArray.sub (hRe, i * stride + j)
                  val hi = RealArray.sub (hIm, i * stride + j)
                  val yr = RealArray.sub (yRe, j)
                  val yi = RealArray.sub (yIm, j)
                in
                  sumR (j + 1, sr + hr * yr - hi * yi, si + hr * yi + hi * yr)
                end
            val (sr, si) = sumR (i + 1, 0.0, 0.0)
            val dr = RealArray.sub (hRe, i * stride + i)
            val di = RealArray.sub (hIm, i * stride + i)
          in
            if not (Real.isFinite dr andalso Real.isFinite di) orelse cAbs (dr, di) <= 1.0e~300 then false
            else
              let
                val rhsR = RealArray.sub (gRe, i) - sr
                val rhsI = RealArray.sub (gIm, i) - si
                val (yr, yi) =
                  if not isCpx then (rhsR / dr, 0.0)
                  else cDiv (rhsR, rhsI, dr, di)
              in
                if not (Real.isFinite yr andalso Real.isFinite yi) then false
                else
                  (RealArray.update (yRe, i, yr);
                   RealArray.update (yIm, i, yi);
                   back (i - 1))
              end
          end
    in
      if back (k - 1) then SOME (RealArray.vector yRe, RealArray.vector yIm)
      else NONE
    end

  fun gmresCore (who : string, flexible : bool, useLgmres : bool, opts : options, args) : 'a solve_result =
    let
      val c = prepareProblem (who, true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val mBase = Int.max (1, #restart opts)
      val outerK = if useLgmres then #outerK opts else 0
      val rightSide =
        flexible orelse useLgmres orelse (case #precondSide opts of Right => true | _ => false)
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (_, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val mCap = Int.min (mBase, maxIt)
              val _ =
                if isCpx then S.validateDenseBytes L.default D.c128 (Int.max (n, mCap + outerK + 1), mCap + outerK + 1)
                else S.validateDenseBytes L.default D.f64 (Int.max (n, mCap + outerK + 1), mCap + outerK + 1)
              val (tolLeft, okLeftInit) =
                if rightSide then (#tol c, true)
                else
                  let val (mb, okMb) = (#applyM c) (#bArr c)
                  in
                    if not okMb then (#tol c, false)
                    else
                      let val mbNorm = vNorm2 (mb, len)
                      in
                        if not (Real.isFinite mbNorm) then (#tol c, false)
                        else (Real.max (#rtol opts * mbNorm, #atol opts), true)
                      end
                  end
              val errVecs = ref ([] : RealArray.array list)
              val hist = ref [r0Norm]
              val totalIters = ref 0

              fun pushErr (dx : RealArray.array) =
                if outerK <= 0 then ()
                else
                  let
                    val dn = vNorm2 (dx, len)
                  in
                    if dn > 1.0e~300 andalso Real.isFinite dn then
                      let
                        val u = vClone (dx, len)
                        val () = vScaleC (isCpx, n, 1.0 / dn, 0.0, u)
                        val cur = u :: (!errVecs)
                        val trimmed =
                          if List.length cur > outerK then List.take (cur, outerK) else cur
                      in
                        errVecs := trimmed
                      end
                    else ()
                  end

              fun outerCycle () : 'a solve_result =
                if !totalIters >= maxIt then
                  let val (_, rn, _) = computeResidual (c, x)
                  in mkResult (c, x, rn, !totalIters, MaxIterReached, !hist) end
                else
                  let
                    val (rTrue, rTrueNorm, okR) = computeResidual (c, x)
                  in
                    if not okR then mkResult (c, x, rTrueNorm, !totalIters, NonFinite, !hist)
                    else if rTrueNorm <= #tol c then mkResult (c, x, rTrueNorm, !totalIters, Converged, !hist)
                    else
                      let
                        val (rWork, okW) =
                          if rightSide then (rTrue, true)
                          else (#applyM c) rTrue
                      in
                        if not okW then mkResult (c, x, rTrueNorm, !totalIters, NonFinite, !hist)
                        else
                          let
                            val beta = vNorm2 (rWork, len)
                          in
                            if not (Real.isFinite beta) then
                              mkResult (c, x, rTrueNorm, !totalIters, NonFinite, !hist)
                            else if beta <= 1.0e~300 then
                              mkResult (c, x, rTrueNorm, !totalIters, Breakdown "zero preconditioned residual", !hist)
                            else
                              let
                                val zAug = if useLgmres then !errVecs else []
                                val nAug = List.length zAug
                                val remBudget = maxIt - !totalIters
                                val mArnoldi = Int.min (mBase, remBudget)
                                val mMax = mArnoldi + nAug
                                val vBasis = Array.array (mMax + 1, vZeros (isCpx, 0))
                                val zBasis = Array.array (mMax, vZeros (isCpx, 0))
                                val v0 = vClone (rWork, len)
                                val () = vScaleC (isCpx, n, 1.0 / beta, 0.0, v0)
                                val () = Array.update (vBasis, 0, v0)

                                val hRe = RealArray.array ((mMax + 1) * mMax, 0.0)
                                val hIm = RealArray.array ((mMax + 1) * mMax, 0.0)
                                val csRe = RealArray.array (mMax, 1.0)
                                val csIm = RealArray.array (mMax, 0.0)
                                val snRe = RealArray.array (mMax, 0.0)
                                val snIm = RealArray.array (mMax, 0.0)
                                val gRe = RealArray.array (mMax + 1, 0.0)
                                val gIm = RealArray.array (mMax + 1, 0.0)
                                val () = RealArray.update (gRe, 0, beta)
                                val tolWork =
                                  if rightSide then #tol c
                                  else tolLeft

                                fun applyGivens (k : int) : unit =
                                  let
                                    fun prev j =
                                      if j >= k then ()
                                      else
                                        let
                                          val cr = RealArray.sub (csRe, j)
                                          val ci = RealArray.sub (csIm, j)
                                          val sr = RealArray.sub (snRe, j)
                                          val si = RealArray.sub (snIm, j)
                                          val t1r = RealArray.sub (hRe, j * mMax + k)
                                          val t1i = RealArray.sub (hIm, j * mMax + k)
                                          val t2r = RealArray.sub (hRe, (j + 1) * mMax + k)
                                          val t2i = RealArray.sub (hIm, (j + 1) * mMax + k)
                                          (* Row j: conj(c) * t1 + conj(s) * t2 *)
                                          val nr1 = cr * t1r + ci * t1i + sr * t2r + si * t2i
                                          val ni1 = cr * t1i - ci * t1r + sr * t2i - si * t2r
                                          (* Row j+1: -s * t1 + c * t2 *)
                                          val nr2 = ~(sr * t1r - si * t1i) + (cr * t2r - ci * t2i)
                                          val ni2 = ~(sr * t1i + si * t1r) + (cr * t2i + ci * t2r)
                                        in
                                          RealArray.update (hRe, j * mMax + k, nr1);
                                          RealArray.update (hIm, j * mMax + k, ni1);
                                          RealArray.update (hRe, (j + 1) * mMax + k, nr2);
                                          RealArray.update (hIm, (j + 1) * mMax + k, ni2);
                                          prev (j + 1)
                                        end
                                    val () = prev 0
                                    val ar = RealArray.sub (hRe, k * mMax + k)
                                    val ai = RealArray.sub (hIm, k * mMax + k)
                                    val br = RealArray.sub (hRe, (k + 1) * mMax + k)
                                    val bi = RealArray.sub (hIm, (k + 1) * mMax + k)
                                    val am = cAbs (ar, ai)
                                    val bm = cAbs (br, bi)
                                    val denom = S.hypot (am, bm)
                                    val (cr, ci, sr, si, rr, ri) =
                                      if denom <= 1.0e~300 then (1.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                                      else if not isCpx then
                                        let val c0 = ar / denom; val s0 = br / denom
                                        in (c0, 0.0, s0, 0.0, denom, 0.0) end
                                      else
                                        let
                                          val cr0 = am / denom
                                          val (ur, ui) =
                                            if am > 1.0e~300 then (ar / am, ai / am) else (1.0, 0.0)
                                          (* s = (conj(u) * b) / denom so -s*a + c*b = 0 and conj(c)*a + conj(s)*b = u * denom *)
                                          val ucr = ur
                                          val uci = ~ui
                                          val (ubr, ubi) = cMul (ucr, uci, br, bi)
                                          val sr0 = ubr / denom
                                          val si0 = ubi / denom
                                        in
                                          (cr0, 0.0, sr0, si0, ur * denom, ui * denom)
                                        end
                                  in
                                    RealArray.update (csRe, k, cr);
                                    RealArray.update (csIm, k, ci);
                                    RealArray.update (snRe, k, sr);
                                    RealArray.update (snIm, k, si);
                                    RealArray.update (hRe, k * mMax + k, rr);
                                    RealArray.update (hIm, k * mMax + k, ri);
                                    RealArray.update (hRe, (k + 1) * mMax + k, 0.0);
                                    RealArray.update (hIm, (k + 1) * mMax + k, 0.0);
                                    let
                                      val gr = RealArray.sub (gRe, k)
                                      val gi = RealArray.sub (gIm, k)
                                      (* g[k] = conj(c)*g[k], g[k+1] = -s*g[k] *)
                                      val g0r = cr * gr + ci * gi
                                      val g0i = cr * gi - ci * gr
                                      val g1r = ~(sr * gr - si * gi)
                                      val g1i = ~(sr * gi + si * gr)
                                    in
                                      RealArray.update (gRe, k, g0r);
                                      RealArray.update (gIm, k, g0i);
                                      RealArray.update (gRe, k + 1, g1r);
                                      RealArray.update (gIm, k + 1, g1i)
                                    end
                                  end

                                fun updateSolution (kUsed : int) : bool =
                                  case solveUpperTri (isCpx, kUsed, hRe, hIm, mMax, gRe, gIm) of
                                    NONE => false
                                  | SOME (yRe, yIm) =>
                                      let
                                        val dx = vZeros (isCpx, n)
                                        fun acc j =
                                          if j >= kUsed then ()
                                          else
                                            (vAxpyC (isCpx, n, RealVector.sub (yRe, j), RealVector.sub (yIm, j),
                                                     Array.sub (zBasis, j), dx);
                                             acc (j + 1))
                                        val () = acc 0
                                      in
                                        vAxpyC (isCpx, n, 1.0, 0.0, dx, x);
                                        if useLgmres then pushErr dx else ();
                                        true
                                      end

                                fun arnoldiStep (k : int, augLeft : RealArray.array list) =
                                  if k >= mArnoldi + List.length zAug orelse !totalIters >= maxIt then
                                    (k, NONE)
                                  else
                                    let
                                      val (zVec, okZ, nextAug) =
                                        if k < mArnoldi then
                                          let
                                            val vk = Array.sub (vBasis, k)
                                          in
                                            if rightSide then
                                              let val (zv, ok) = (#applyM c) vk in (zv, ok, augLeft) end
                                            else (vk, true, augLeft)
                                          end
                                        else
                                          case augLeft of
                                            zA :: rest => (zA, true, rest)
                                          | [] => (Array.sub (vBasis, k), true, [])
                                      val () = Array.update (zBasis, k, zVec)
                                    in
                                      if not okZ then (k, SOME NonFinite)
                                      else
                                        let
                                          val (w0, okA) = (#applyA c) zVec
                                        in
                                          if not okA then (k, SOME NonFinite)
                                          else
                                            let
                                              val (w, okM) =
                                                if rightSide then (w0, true)
                                                else (#applyM c) w0
                                            in
                                              if not okM then (k, SOME NonFinite)
                                              else
                                                let
                                                  (* 2-pass MGS/DGKS reorthogonalization *)
                                                  fun orthPass () =
                                                    let
                                                      fun lp i =
                                                        if i > k then ()
                                                        else
                                                          let
                                                            val vi = Array.sub (vBasis, i)
                                                            val (hr, hi) = vDotC (isCpx, n, vi, w)
                                                          in
                                                            RealArray.update (hRe, i * mMax + k,
                                                              RealArray.sub (hRe, i * mMax + k) + hr);
                                                            RealArray.update (hIm, i * mMax + k,
                                                              RealArray.sub (hIm, i * mMax + k) + hi);
                                                            vAxpyC (isCpx, n, ~hr, ~hi, vi, w);
                                                            lp (i + 1)
                                                          end
                                                    in lp 0 end
                                                  val () = orthPass ()
                                                  val () = orthPass ()
                                                  val hNext = vNorm2 (w, len)
                                                  val () = RealArray.update (hRe, (k + 1) * mMax + k, hNext)
                                                  val () =
                                                    if hNext > 1.0e~300 then
                                                      let val vNext = vClone (w, len)
                                                      in
                                                        vScaleC (isCpx, n, 1.0 / hNext, 0.0, vNext);
                                                        Array.update (vBasis, k + 1, vNext)
                                                      end
                                                    else Array.update (vBasis, k + 1, vZeros (isCpx, n))
                                                  val () = applyGivens k
                                                  val () = totalIters := !totalIters + 1
                                                  val estR = cAbs (RealArray.sub (gRe, k + 1), RealArray.sub (gIm, k + 1))
                                                  val () = notify opts (!totalIters, estR)
                                                  val () = hist := estR :: !hist
                                                in
                                                  if not (Real.isFinite estR) then (k + 1, SOME NonFinite)
                                                  else if estR <= tolWork orelse hNext <= 1.0e~300 then
                                                    (k + 1, SOME Converged)
                                                  else
                                                    arnoldiStep (k + 1, nextAug)
                                                end
                                            end
                                        end
                                    end

                                val (kUsed, earlyOpt) = arnoldiStep (0, zAug)
                                val okSol = if kUsed > 0 then updateSolution kUsed else true
                              in
                                if not okSol then
                                  let val (_, rn, okC) = computeResidual (c, x)
                                  in
                                    mkResult (c, x, rn, !totalIters,
                                      if not okC then NonFinite else Breakdown "singular Hessenberg system in gmres", !hist)
                                  end
                                else
                                  case earlyOpt of
                                    SOME NonFinite =>
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, !totalIters, NonFinite, !hist) end
                                  | SOME Converged =>
                                      let val (_, rCheck, okC) = computeResidual (c, x)
                                      in
                                        if not okC then mkResult (c, x, rCheck, !totalIters, NonFinite, !hist)
                                        else if rCheck <= #tol c then
                                          mkResult (c, x, rCheck, !totalIters, Converged, !hist)
                                        else outerCycle ()
                                      end
                                  | _ => outerCycle ()
                              end
                          end
                      end
                  end
            in
              if not okLeftInit then mkResult (c, x, r0Norm, 0, NonFinite, !hist)
              else outerCycle ()
            end
        end
    end

  fun gmres opts args = gmresCore ("SparseKrylov.gmres", false, false, opts, args)
  fun fgmres opts args = gmresCore ("SparseKrylov.fgmres", true, false, opts, args)
  fun lgmres opts args = gmresCore ("SparseKrylov.lgmres", false, true, opts, args)

  (* ---- 7. BiCGSTAB & 8. BiCGSTAB(ell) ---- *)

  fun bicgstab (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.bicgstab", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val rTilde = vClone (r, len)
              val p = vZeros (isCpx, n)
              val v = vZeros (isCpx, n)
              fun loop (iter, rhoR, rhoI, alphaR, alphaI, omegaR, omegaI, hist) =
                if iter >= maxIt then
                  let val (_, rn, _) = computeResidual (c, x)
                  in mkResult (c, x, rn, iter, MaxIterReached, hist) end
                else
                  let
                    val (rhoNewR, rhoNewI) = vDotC (isCpx, n, rTilde, r)
                  in
                    if not (Real.isFinite rhoNewR andalso Real.isFinite rhoNewI) then
                      let val (_, rn, _) = computeResidual (c, x)
                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                    else if cAbs (rhoNewR, rhoNewI) <= 1.0e~300 then
                      let val (_, rn, _) = computeResidual (c, x)
                      in mkResult (c, x, rn, iter, Breakdown "rho = 0 in bicgstab", hist) end
                    else
                      let
                        val (betaR, betaI) =
                          if iter = 0 then (0.0, 0.0)
                          else
                            let
                              val (t1r, t1i) = cDiv (rhoNewR, rhoNewI, rhoR, rhoI)
                              val (t2r, t2i) = cDiv (alphaR, alphaI, omegaR, omegaI)
                            in
                              cMul (t1r, t1i, t2r, t2i)
                            end
                        (* p = r + beta * (p - omega * v) *)
                        val () =
                          if iter = 0 then vCopy (r, p, len)
                          else
                            let
                              val () = vAxpyC (isCpx, n, ~omegaR, ~omegaI, v, p)
                              val () = vScaleC (isCpx, n, betaR, betaI, p)
                            in
                              vAxpyC (isCpx, n, 1.0, 0.0, r, p)
                            end
                        val (pHat, okPH) = (#applyM c) p
                      in
                        if not okPH then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, iter, NonFinite, hist) end
                        else
                          let val (v1, okA) = (#applyA c) pHat
                                  in
                                    if not okA then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                    else
                                      let
                                        val () = vCopy (v1, v, len)
                                        val (rtvR, rtvI) = vDotC (isCpx, n, rTilde, v)
                                      in
                                        if not (Real.isFinite rtvR andalso Real.isFinite rtvI) then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, iter, NonFinite, hist) end
                                        else if cAbs (rtvR, rtvI) <= 1.0e~300 then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, iter, Breakdown "r_tilde^H v = 0 in bicgstab", hist) end
                                        else
                                          let
                                            val (aR, aI) = cDiv (rhoNewR, rhoNewI, rtvR, rtvI)
                                            val s = vClone (r, len)
                                            val () = vAxpyC (isCpx, n, ~aR, ~aI, v, s)
                                            val sNorm = vNorm2 (s, len)
                                            val nextIt = iter + 1
                                            fun continueSecondHalf (sCur : RealArray.array) =
                                              let val (sHat, okSH) = (#applyM c) sCur
                                              in
                                                if not okSH then
                                                  let val (_, rn, _) = computeResidual (c, x)
                                                  in mkResult (c, x, rn, iter, NonFinite, hist) end
                                                else
                                                  let val (t, okT2) = (#applyA c) sHat
                                                  in
                                                    if not okT2 then
                                                      let val (_, rn, _) = computeResidual (c, x)
                                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                                    else
                                                      let
                                                        val (ttR, _) = vDotC (isCpx, n, t, t)
                                                      in
                                                        if not (Real.isFinite ttR) then
                                                          let val (_, rn, _) = computeResidual (c, x)
                                                          in mkResult (c, x, rn, nextIt, NonFinite, hist) end
                                                        else if ttR <= 1.0e~300 then
                                                          let
                                                            val () = vAxpyC (isCpx, n, aR, aI, pHat, x)
                                                            val (_, rn, _) = computeResidual (c, x)
                                                            val () = notify opts (nextIt, rn)
                                                          in
                                                            mkResult (c, x, rn, nextIt,
                                                              if rn <= #tol c then Converged else Breakdown "t = 0 in bicgstab",
                                                              rn :: hist)
                                                          end
                                                        else
                                                          let
                                                            val (tsR, tsI) = vDotC (isCpx, n, t, sCur)
                                                            val wR = tsR / ttR
                                                            val wI = tsI / ttR
                                                            val () = vAxpyC (isCpx, n, aR, aI, pHat, x)
                                                            val () = vAxpyC (isCpx, n, wR, wI, sHat, x)
                                                            val () = vCopy (sCur, r, len)
                                                            val () = vAxpyC (isCpx, n, ~wR, ~wI, t, r)
                                                            val rNorm = vNorm2 (r, len)
                                                            val () = notify opts (nextIt, rNorm)
                                                            val hist' = rNorm :: hist
                                                          in
                                                            if not (Real.isFinite rNorm) then
                                                              mkResult (c, x, rNorm, nextIt, NonFinite, hist')
                                                            else if rNorm <= #tol c then
                                                              let val (_, rTrue, okTr) = computeResidual (c, x)
                                                              in
                                                                if not okTr then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                                                else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                                                else loop (nextIt, rhoNewR, rhoNewI, aR, aI, wR, wI, hist')
                                                              end
                                                            else if cAbs (wR, wI) <= 1.0e~300 then
                                                              mkResult (c, x, rNorm, nextIt, Breakdown "omega = 0 in bicgstab", hist')
                                                            else
                                                              loop (nextIt, rhoNewR, rhoNewI, aR, aI, wR, wI, hist')
                                                          end
                                                      end
                                                  end
                                              end
                                          in
                                            if sNorm <= #tol c then
                                              let
                                                val xCand = vClone (x, len)
                                                val () = vAxpyC (isCpx, n, aR, aI, pHat, xCand)
                                                val (rt, rTrue, okT) = computeResidual (c, xCand)
                                              in
                                                if not okT then
                                                  (notify opts (nextIt, rTrue);
                                                   mkResult (c, xCand, rTrue, nextIt, NonFinite, rTrue :: hist))
                                                else if rTrue <= #tol c then
                                                  (vCopy (xCand, x, len);
                                                   notify opts (nextIt, rTrue);
                                                   mkResult (c, x, rTrue, nextIt, Converged, rTrue :: hist))
                                                else
                                                  continueSecondHalf rt
                                              end
                                            else
                                              continueSecondHalf s
                                          end
                                      end
                                  end
                              end
                          end
            in
              loop (0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, [r0Norm])
            end
        end
    end

  fun bicgstabL (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.bicgstabL", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val ell = #ell opts
    in
      if ell = 1 then bicgstab opts args
      else if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val _ =
                if isCpx then S.validateDenseBytes L.default D.c128 (Int.max (n, ell + 1), ell + 1)
                else S.validateDenseBytes L.default D.f64 (Int.max (n, ell + 1), ell + 1)
              val rHat = Array.tabulate (ell + 1, fn _ => vZeros (isCpx, n))
              val uHat = Array.tabulate (ell + 1, fn _ => vZeros (isCpx, n))
              val () = vCopy (r0, Array.sub (rHat, 0), len)
              val rTilde = vClone (r0, len)
              val tauRe = RealArray.array ((ell + 1) * (ell + 1), 0.0)
              val tauIm = RealArray.array ((ell + 1) * (ell + 1), 0.0)
              val sigArr = RealArray.array (ell + 1, 0.0)
              val gamRe = RealArray.array (ell + 1, 0.0)
              val gamIm = RealArray.array (ell + 1, 0.0)
              val gamPRe = RealArray.array (ell + 1, 0.0)
              val gamPIm = RealArray.array (ell + 1, 0.0)
              val gamPPRe = RealArray.array (ell + 1, 0.0)
              val gamPPIm = RealArray.array (ell + 1, 0.0)
              val hist = ref [r0Norm]

              fun applyPreA (v : RealArray.array) : RealArray.array * bool =
                let val (z, okM) = (#applyM c) v
                in if not okM then (z, false) else (#applyA c) z end

              fun outer (iter, rhoR, rhoI, aR, aI, wR, wI) =
                if iter >= maxIt then
                  let val (_, rn, _) = computeResidual (c, x)
                  in mkResult (c, x, rn, iter, MaxIterReached, !hist) end
                else
                  let
                    val (rNeg, iNeg) = cMul (~wR, ~wI, rhoR, rhoI)
                    datatype bicg_res =
                        BSBreakdown
                      | BSNonFinite
                      | BSConverged of int * real
                      | BSOk of real * real * real * real

                    fun bicgStep (j, curRhoR, curRhoI, curAR, curAI) =
                      if j >= ell then BSOk (curRhoR, curRhoI, curAR, curAI)
                      else
                        let
                          val (rho1R, rho1I) = vDotC (isCpx, n, rTilde, Array.sub (rHat, j))
                        in
                          if not (Real.isFinite rho1R andalso Real.isFinite rho1I) then BSNonFinite
                          else if cAbs (curRhoR, curRhoI) <= 1.0e~300 orelse cAbs (rho1R, rho1I) <= 1.0e~300 then BSBreakdown
                          else
                            let
                              val (tR, tI) = cDiv (rho1R, rho1I, curRhoR, curRhoI)
                              val (bR, bI) = cMul (curAR, curAI, tR, tI)
                              fun updU i =
                                if i > j then ()
                                else
                                  let val ui = Array.sub (uHat, i)
                                  in
                                    vScaleC (isCpx, n, ~bR, ~bI, ui);
                                    vAxpyC (isCpx, n, 1.0, 0.0, Array.sub (rHat, i), ui);
                                    updU (i + 1)
                                  end
                              val () = updU 0
                              val (uNext, okU) = applyPreA (Array.sub (uHat, j))
                            in
                              if not okU then BSNonFinite
                              else
                                let
                                  val () = vCopy (uNext, Array.sub (uHat, j + 1), len)
                                  val (gR, gI) = vDotC (isCpx, n, rTilde, uNext)
                                in
                                  if not (Real.isFinite gR andalso Real.isFinite gI) then BSNonFinite
                                  else if cAbs (gR, gI) <= 1.0e~300 then BSBreakdown
                                  else
                                    let
                                      val (naR, naI) = cDiv (rho1R, rho1I, gR, gI)
                                      fun updR i =
                                        if i > j then ()
                                        else
                                          (vAxpyC (isCpx, n, ~naR, ~naI, Array.sub (uHat, i + 1), Array.sub (rHat, i));
                                           updR (i + 1))
                                      val () = updR 0
                                      val (u0Hat, okM0) = (#applyM c) (Array.sub (uHat, 0))
                                    in
                                      if not okM0 then BSNonFinite
                                      else
                                        let
                                          val () = vAxpyC (isCpx, n, naR, naI, u0Hat, x)
                                          val r0Now = vNorm2 (Array.sub (rHat, 0), len)
                                          fun adv () =
                                            let val (rNext, okR) = applyPreA (Array.sub (rHat, j))
                                            in
                                              if not okR then BSNonFinite
                                              else
                                                (vCopy (rNext, Array.sub (rHat, j + 1), len);
                                                 bicgStep (j + 1, rho1R, rho1I, naR, naI))
                                            end
                                        in
                                          if not (Real.isFinite r0Now) then BSNonFinite
                                          else if r0Now <= #tol c then
                                            let val (_, rTrue, okT) = computeResidual (c, x)
                                            in
                                              if not okT then BSNonFinite
                                              else if rTrue <= #tol c then
                                                let
                                                  val nextIt = iter + j + 1
                                                  val () = notify opts (nextIt, rTrue)
                                                  val () = hist := rTrue :: !hist
                                                in
                                                  BSConverged (nextIt, rTrue)
                                                end
                                              else adv ()
                                            end
                                          else adv ()
                                        end
                                    end
                                end
                            end
                        end
                  in
                    case bicgStep (0, rNeg, iNeg, aR, aI) of
                      BSNonFinite =>
                        let val (_, rn, _) = computeResidual (c, x)
                        in mkResult (c, x, rn, iter, NonFinite, !hist) end
                    | BSBreakdown =>
                        let val (_, rn, _) = computeResidual (c, x)
                        in mkResult (c, x, rn, iter, Breakdown "breakdown in bicgstab(l)", !hist) end
                    | BSConverged (nextIt, rTrue) =>
                        mkResult (c, x, rTrue, nextIt, Converged, !hist)
                    | BSOk (rho1R, rho1I, naR, naI) =>
                        let
                          (* MR part: modified Gram-Schmidt on rHat[1..ell] *)
                          fun mrJ j =
                            if j > ell then ()
                            else
                              let
                                val rj = Array.sub (rHat, j)
                                fun mrI i =
                                  if i >= j then ()
                                  else
                                    let
                                      val ri = Array.sub (rHat, i)
                                      val si = RealArray.sub (sigArr, i)
                                    in
                                      if si > 1.0e~300 then
                                        let
                                          val (dr, di) = vDotC (isCpx, n, ri, rj)
                                          val tr = dr / si
                                          val ti = di / si
                                        in
                                          RealArray.update (tauRe, i * (ell + 1) + j, tr);
                                          RealArray.update (tauIm, i * (ell + 1) + j, ti);
                                          vAxpyC (isCpx, n, ~tr, ~ti, ri, rj)
                                        end
                                      else ();
                                      mrI (i + 1)
                                    end
                                val () = mrI 1
                                val (sj, _) = vDotC (isCpx, n, rj, rj)
                                val () = RealArray.update (sigArr, j, sj)
                              in
                                if sj > 1.0e~300 then
                                  let
                                    val (gr, gi) = vDotC (isCpx, n, rj, Array.sub (rHat, 0))
                                  in
                                    RealArray.update (gamPRe, j, gr / sj);
                                    RealArray.update (gamPIm, j, gi / sj)
                                  end
                                else
                                  (RealArray.update (gamPRe, j, 0.0);
                                   RealArray.update (gamPIm, j, 0.0));
                                mrJ (j + 1)
                              end
                          val () = mrJ 1
                          val () = RealArray.update (gamRe, ell, RealArray.sub (gamPRe, ell))
                          val () = RealArray.update (gamIm, ell, RealArray.sub (gamPIm, ell))
                          val nwR = RealArray.sub (gamRe, ell)
                          val nwI = RealArray.sub (gamIm, ell)
                          fun solveGam j =
                            if j < 1 then ()
                            else
                              let
                                fun sumT (k, sr, si) =
                                  if k > ell then (sr, si)
                                  else
                                    let
                                      val (pr, pi) = cMul (RealArray.sub (tauRe, j * (ell + 1) + k),
                                                           RealArray.sub (tauIm, j * (ell + 1) + k),
                                                           RealArray.sub (gamRe, k),
                                                           RealArray.sub (gamIm, k))
                                    in sumT (k + 1, sr + pr, si + pi) end
                                val (sr, si) = sumT (j + 1, 0.0, 0.0)
                              in
                                RealArray.update (gamRe, j, RealArray.sub (gamPRe, j) - sr);
                                RealArray.update (gamIm, j, RealArray.sub (gamPIm, j) - si);
                                solveGam (j - 1)
                              end
                          val () = solveGam (ell - 1)
                          fun solveGamPP j =
                            if j < 1 then ()
                            else
                              let
                                fun sumT (k, sr, si) =
                                  if k >= ell then (sr, si)
                                  else
                                    let
                                      val (pr, pi) = cMul (RealArray.sub (tauRe, j * (ell + 1) + k),
                                                           RealArray.sub (tauIm, j * (ell + 1) + k),
                                                           RealArray.sub (gamRe, k + 1),
                                                           RealArray.sub (gamIm, k + 1))
                                    in sumT (k + 1, sr + pr, si + pi) end
                                val (sr, si) = sumT (j + 1, 0.0, 0.0)
                              in
                                RealArray.update (gamPPRe, j, RealArray.sub (gamRe, j + 1) + sr);
                                RealArray.update (gamPPIm, j, RealArray.sub (gamIm, j + 1) + si);
                                solveGamPP (j - 1)
                              end
                          val () = solveGamPP (ell - 1)

                          (* Update x, r[0], u[0] *)
                          val (r0HatPre, okM0) = (#applyM c) (Array.sub (rHat, 0))
                        in
                          if not okM0 then
                            let val (_, rn, _) = computeResidual (c, x)
                            in mkResult (c, x, rn, iter + 1, NonFinite, !hist) end
                          else
                            let
                              val () = vAxpyC (isCpx, n, RealArray.sub (gamRe, 1), RealArray.sub (gamIm, 1), r0HatPre, x)
                              val () = vAxpyC (isCpx, n, ~(RealArray.sub (gamPRe, ell)), ~(RealArray.sub (gamPIm, ell)),
                                               Array.sub (rHat, ell), Array.sub (rHat, 0))
                              val () = vAxpyC (isCpx, n, ~(RealArray.sub (gamRe, ell)), ~(RealArray.sub (gamIm, ell)),
                                               Array.sub (uHat, ell), Array.sub (uHat, 0))
                              fun updMR j =
                                if j >= ell then true
                                else
                                  let
                                    val () = vAxpyC (isCpx, n, ~(RealArray.sub (gamRe, j)), ~(RealArray.sub (gamIm, j)),
                                                     Array.sub (uHat, j), Array.sub (uHat, 0))
                                    val () = vAxpyC (isCpx, n, ~(RealArray.sub (gamPRe, j)), ~(RealArray.sub (gamPIm, j)),
                                                     Array.sub (rHat, j), Array.sub (rHat, 0))
                                    val (rjPre, okRj) = (#applyM c) (Array.sub (rHat, j))
                                  in
                                    if not okRj then false
                                    else
                                      (vAxpyC (isCpx, n, RealArray.sub (gamPPRe, j), RealArray.sub (gamPPIm, j), rjPre, x);
                                       updMR (j + 1))
                                  end
                              val okUpd = updMR 1
                              val nextIt = iter + ell
                              val rNorm = vNorm2 (Array.sub (rHat, 0), len)
                              val () = notify opts (nextIt, rNorm)
                              val () = hist := rNorm :: !hist
                            in
                              if not okUpd orelse not (Real.isFinite rNorm) then
                                mkResult (c, x, rNorm, nextIt, NonFinite, !hist)
                              else if rNorm <= #tol c then
                                let val (_, rTrue, okT) = computeResidual (c, x)
                                in
                                  if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, !hist)
                                  else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, !hist)
                                  else outer (nextIt, rho1R, rho1I, naR, naI, nwR, nwI)
                                end
                              else if cAbs (nwR, nwI) <= 1.0e~300 then
                                mkResult (c, x, rNorm, nextIt, Breakdown "omega = 0 in bicgstab(l)", !hist)
                              else
                                outer (nextIt, rho1R, rho1I, naR, naI, nwR, nwI)
                            end
                        end
                  end
            in
              outer (0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0)
            end
        end
    end

  (* ---- 9. TFQMR (Freund 1993) ---- *)

  fun tfqmr (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.tfqmr", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val rTilde = vClone (r0, len)
              val w = vClone (r0, len)
              val u1 = vClone (r0, len)
              val u2 = vZeros (isCpx, n)
              val d = vZeros (isCpx, n)
              val (u1Hat, okU1) = (#applyM c) u1
            in
              if not okU1 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
              else
                let
                  val (au1, okV1) = (#applyA c) u1Hat
                in
                  if not okV1 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
                  else
                    let
                      val v1 = vClone (au1, len)
                      val (rhoInitR, rhoInitI) = vDotC (isCpx, n, rTilde, r0)
                      fun loop (k, v, uA, uAHat, auA, uB, rhoR, rhoI, tau, theta, etaR, etaI, hist) =
                        if k >= maxIt then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, k, MaxIterReached, hist) end
                        else if cAbs (rhoR, rhoI) <= 1.0e~300 then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, k, Breakdown "rho = 0 in tfqmr", hist) end
                        else
                          let
                            val (sigR, sigI) = vDotC (isCpx, n, rTilde, v)
                          in
                            if not (Real.isFinite sigR andalso Real.isFinite sigI) then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, k, NonFinite, hist) end
                            else if cAbs (sigR, sigI) <= 1.0e~300 then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, k, Breakdown "sigma = 0 in tfqmr", hist) end
                            else
                              let
                                val (aR, aI) = cDiv (rhoR, rhoI, sigR, sigI)
                                (* uB = uA - alpha * v *)
                                val () = vSubScaled (isCpx, n, uA, aR, aI, v, uB)
                                fun applyHalf (mIdx, umHat, aum, curTau, curTheta, curEtaR, curEtaI) =
                                  let
                                    val () = vAxpyC (isCpx, n, ~aR, ~aI, aum, w)
                                    val wNorm = vNorm2 (w, len)
                                    val thetaNew = if curTau > 1.0e~300 then wNorm / curTau else 0.0
                                    val cVal = 1.0 / Math.sqrt (1.0 + thetaNew * thetaNew)
                                    val tauNew = curTau * thetaNew * cVal
                                    val c2 = cVal * cVal
                                    val (etaNewR, etaNewI) = (c2 * aR, c2 * aI)
                                    val (fR, fI) =
                                      if cAbs (aR, aI) > 1.0e~300 then
                                        let val (qr, qi) = cDiv (curEtaR, curEtaI, aR, aI)
                                            val th2 = curTheta * curTheta
                                        in (th2 * qr, th2 * qi) end
                                      else (0.0, 0.0)
                                    val () = vScaleC (isCpx, n, fR, fI, d)
                                    val () = vAxpyC (isCpx, n, 1.0, 0.0, umHat, d)
                                    val () = vAxpyC (isCpx, n, etaNewR, etaNewI, d, x)
                                    val upperBound = tauNew * Math.sqrt (Real.fromInt (2 * k + mIdx + 1))
                                  in
                                    (upperBound, tauNew, thetaNew, etaNewR, etaNewI)
                                  end

                                fun finishSecondAndAdvance (tau1, th1, e1R, e1I, histBase, alreadyNotified) =
                                  let
                                    val (uBHat, okBH) = (#applyM c) uB
                                    val (auB, okBU) = if okBH then (#applyA c) uBHat else (uB, false)
                                    val nextIt = k + 1
                                  in
                                    if not okBU then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, nextIt, NonFinite, histBase) end
                                    else
                                      let
                                        val (ub2, tau2, th2, e2R, e2I) = applyHalf (2, uBHat, auB, tau1, th1, e1R, e1I)
                                        val hist' =
                                          if alreadyNotified then histBase
                                          else (notify opts (nextIt, ub2); ub2 :: histBase)
                                        fun advance () =
                                          let
                                            val (rhoNewR, rhoNewI) = vDotC (isCpx, n, rTilde, w)
                                          in
                                            if not (Real.isFinite rhoNewR andalso Real.isFinite rhoNewI) then
                                              let val (_, rn, _) = computeResidual (c, x)
                                              in mkResult (c, x, rn, nextIt, NonFinite, hist') end
                                            else if cAbs (rhoNewR, rhoNewI) <= 1.0e~300 then
                                              let val (_, rn, _) = computeResidual (c, x)
                                              in mkResult (c, x, rn, nextIt, Breakdown "rho = 0 in tfqmr", hist') end
                                            else
                                              let
                                                val (bR, bI) = cDiv (rhoNewR, rhoNewI, rhoR, rhoI)
                                                val () = vSubScaled (isCpx, n, w, ~bR, ~bI, uB, uA)
                                                val (uANextHat, okUH) = (#applyM c) uA
                                                val (auANext, okAU) = if okUH then (#applyA c) uANextHat else (uA, false)
                                              in
                                                if not okAU then
                                                  let val (_, rn, _) = computeResidual (c, x)
                                                  in mkResult (c, x, rn, nextIt, NonFinite, hist') end
                                                else
                                                  let
                                                    val vNew = vClone (v, len)
                                                    val () = vScaleC (isCpx, n, bR, bI, vNew)
                                                    val () = vAxpyC (isCpx, n, 1.0, 0.0, auB, vNew)
                                                    val () = vScaleC (isCpx, n, bR, bI, vNew)
                                                    val () = vAxpyC (isCpx, n, 1.0, 0.0, auANext, vNew)
                                                  in
                                                    loop (nextIt, vNew, uA, uANextHat, auANext, uB,
                                                          rhoNewR, rhoNewI, tau2, th2, e2R, e2I, hist')
                                                  end
                                              end
                                          end
                                      in
                                        if not (Real.isFinite ub2) then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, nextIt, NonFinite, hist') end
                                        else if ub2 <= #tol c then
                                          let val (_, rTrue, okT) = computeResidual (c, x)
                                          in
                                            if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                            else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                            else advance ()
                                          end
                                        else advance ()
                                      end
                                  end

                                val (ub1, tau1, th1, e1R, e1I) = applyHalf (1, uAHat, auA, tau, theta, etaR, etaI)
                              in
                                if not (Real.isFinite ub1) then
                                  let val (_, rn, _) = computeResidual (c, x)
                                  in mkResult (c, x, rn, k, NonFinite, hist) end
                                else if ub1 <= #tol c then
                                  let
                                    val (_, rTrue, okT) = computeResidual (c, x)
                                    val nextIt = k + 1
                                    val () = notify opts (nextIt, rTrue)
                                    val hist' = rTrue :: hist
                                  in
                                    if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                    else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                    else finishSecondAndAdvance (tau1, th1, e1R, e1I, hist', true)
                                  end
                                else
                                  finishSecondAndAdvance (tau1, th1, e1R, e1I, hist, false)
                              end
                          end
                    in
                      loop (0, v1, u1, u1Hat, au1, u2, rhoInitR, rhoInitI, r0Norm, 0.0, 0.0, 0.0, [r0Norm])
                    end
                end
            end
        end
    end

  (* ---- 10. QMR (Freund-Nachtigal Two-Sided Lanczos) ---- *)

  fun qmr (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.qmr", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val rightSide = case #precondSide opts of Right => true | _ => false
      fun applyM1 v = if rightSide then (vClone (v, len), true) else (#applyM c) v
      fun applyM2 v = if rightSide then (#applyM c) v else (vClone (v, len), true)
      fun applyM1T v = if rightSide then (vClone (v, len), true) else (#applyMT c) v
      fun applyM2T v = if rightSide then (#applyMT c) v else (vClone (v, len), true)
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r0, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              (* Verify rmatvec works upfront *)
              val (_, okRT) = (#applyAT c) r0
            in
              if not okRT then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
              else
                let
                  val vTilde = vClone (r0, len)
                  val (y0, okY0) = applyM1 vTilde
                  val wTilde = vClone (r0, len)
                  val (z0, okZ0) = applyM2T wTilde
                in
                  if not (okY0 andalso okZ0) then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
                  else
                    let
                      val rho0 = vNorm2 (y0, len)
                      val xi0 = vNorm2 (z0, len)
                      val v = vZeros (isCpx, n)
                      val y = vClone (y0, len)
                      val w = vZeros (isCpx, n)
                      val z = vClone (z0, len)
                      val p = vZeros (isCpx, n)
                      val q = vZeros (isCpx, n)
                      val d = vZeros (isCpx, n)
                      val s = vZeros (isCpx, n)
                      val rCur = vClone (r0, len)

                      fun loop (iter, rho, xi, gamma, gammaOld, etaR, etaI, thetaOld,
                                epsR, epsI, hist) =
                        if iter >= maxIt then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, iter, MaxIterReached, hist) end
                        else if rho <= 1.0e~300 orelse xi <= 1.0e~300 then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, iter, Breakdown "rho or xi zero in qmr", hist) end
                        else
                          let
                            val () = vCopy (vTilde, v, len)
                            val () = vScaleC (isCpx, n, 1.0 / rho, 0.0, v)
                            val () = vScaleC (isCpx, n, 1.0 / rho, 0.0, y)
                            val () = vCopy (wTilde, w, len)
                            val () = vScaleC (isCpx, n, 1.0 / xi, 0.0, w)
                            val () = vScaleC (isCpx, n, 1.0 / xi, 0.0, z)
                            val (ndR, ndI) = vDotC (isCpx, n, z, y)
                          in
                            if not (Real.isFinite ndR andalso Real.isFinite ndI) then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, iter, NonFinite, hist) end
                            else if cAbs (ndR, ndI) <= 1.0e~300 then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, iter, Breakdown "delta = 0 in qmr", hist) end
                            else
                              let
                                val (yTilde, okYT) = applyM2 y
                                val (zTilde, okZT) = applyM1T z
                              in
                                if not (okYT andalso okZT) then
                                  let val (_, rn, _) = computeResidual (c, x)
                                  in mkResult (c, x, rn, iter, NonFinite, hist) end
                                else
                                  let
                                    val () =
                                      if iter = 0 then
                                        (vCopy (yTilde, p, len); vCopy (zTilde, q, len))
                                      else
                                        let
                                          val (f1r, f1i) = cDiv (xi * ndR, xi * ndI, epsR, epsI)
                                          val (f2r, f2i) = cDiv (rho * ndR, rho * ndI, epsR, epsI)
                                          val () = vScaleC (isCpx, n, ~f1r, ~f1i, p)
                                          val () = vAxpyC (isCpx, n, 1.0, 0.0, yTilde, p)
                                          val () = vScaleC (isCpx, n, ~f2r, f2i, q)
                                          val () = vAxpyC (isCpx, n, 1.0, 0.0, zTilde, q)
                                        in () end
                                    val (pTilde, okAp) = (#applyA c) p
                                  in
                                    if not okAp then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                    else
                                      let val (neR, neI) = vDotC (isCpx, n, q, pTilde)
                                      in
                                        if not (Real.isFinite neR andalso Real.isFinite neI) orelse cAbs (neR, neI) <= 1.0e~300 then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, iter, Breakdown "epsilon = 0 in qmr", hist) end
                                        else
                                          let
                                            val (betaR, betaI) = cDiv (neR, neI, ndR, ndI)
                                            val betaMag = cAbs (betaR, betaI)
                                          in
                                            if not (Real.isFinite betaMag) orelse betaMag <= 1.0e~300 then
                                              let val (_, rn, _) = computeResidual (c, x)
                                              in mkResult (c, x, rn, iter, Breakdown "beta = 0 in qmr", hist) end
                                            else
                                              let
                                                val () = vSubScaled (isCpx, n, pTilde, betaR, betaI, v, vTilde)
                                                val (yNew, okYn) = applyM1 vTilde
                                                val (qtW, okAt) = (#applyAT c) q
                                              in
                                                if not (okYn andalso okAt) then
                                                  let val (_, rn, _) = computeResidual (c, x)
                                                  in mkResult (c, x, rn, iter, NonFinite, hist) end
                                                else
                                                  let
                                                    val () = vCopy (yNew, y, len)
                                                    val rhoNew = vNorm2 (y, len)
                                                    val () = vSubScaled (isCpx, n, qtW, betaR, ~betaI, w, wTilde)
                                                    val (zNew, okZn) = applyM2T wTilde
                                                  in
                                                    if not okZn then
                                                      let val (_, rn, _) = computeResidual (c, x)
                                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                                    else
                                                      let
                                                        val () = vCopy (zNew, z, len)
                                                        val xiNew = vNorm2 (z, len)
                                                        val thetaNew = rhoNew / (gamma * betaMag)
                                                        val gammaNew = 1.0 / Math.sqrt (1.0 + thetaNew * thetaNew)
                                                        val g2 = gammaNew * gammaNew
                                                        val gOld2 = gamma * gamma
                                                        val sc = ~(rho * g2 / gOld2)
                                                        val (etaNewR, etaNewI) =
                                                          cDiv (sc * etaR, sc * etaI, betaR, betaI)
                                                        val thG2 = (thetaOld * gammaNew) * (thetaOld * gammaNew)
                                                        val () = vScaleC (isCpx, n, thG2, 0.0, d)
                                                        val () = vAxpyC (isCpx, n, etaNewR, etaNewI, p, d)
                                                        val () = vScaleC (isCpx, n, thG2, 0.0, s)
                                                        val () = vAxpyC (isCpx, n, etaNewR, etaNewI, pTilde, s)
                                                        val () = vAxpyC (isCpx, n, 1.0, 0.0, d, x)
                                                        val () = vAxpyC (isCpx, n, ~1.0, 0.0, s, rCur)
                                                        val nextIt = iter + 1
                                                        val (rNorm, okStep) =
                                                          if nextIt mod 50 = 0 then
                                                            let val (rt, rTrue, okTr) = computeResidual (c, x)
                                                            in
                                                              if okTr then vCopy (rt, rCur, len) else ();
                                                              (rTrue, okTr)
                                                            end
                                                          else
                                                            let val rn = vNorm2 (rCur, len)
                                                            in (rn, Real.isFinite rn) end
                                                        val () = notify opts (nextIt, rNorm)
                                                        val hist' = rNorm :: hist
                                                        val _ = gammaOld
                                                      in
                                                        if not okStep then mkResult (c, x, rNorm, nextIt, NonFinite, hist')
                                                        else if rNorm <= #tol c then
                                                          let val (rt, rTrue, okTr) = computeResidual (c, x)
                                                          in
                                                            if not okTr then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                                            else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                                            else
                                                              (vCopy (rt, rCur, len);
                                                               loop (nextIt, rhoNew, xiNew, gammaNew, gamma, etaNewR, etaNewI,
                                                                     thetaNew, neR, neI, hist'))
                                                          end
                                                        else
                                                          loop (nextIt, rhoNew, xiNew, gammaNew, gamma, etaNewR, etaNewI,
                                                                thetaNew, neR, neI, hist')
                                                      end
                                                  end
                                              end
                                          end
                                      end
                                  end
                              end
                          end
                    in
                      loop (0, rho0, xi0, 1.0, 1.0, ~1.0, 0.0, 0.0, 1.0, 0.0, [r0Norm])
                    end
                end
            end
        end
    end

  (* ---- 11. IDR(s) (Sonneveld-van Gijzen 2008) ---- *)

  fun solveSmallDense (isCpx : bool, s : int, mRe : RealArray.array, mIm : RealArray.array,
                       rhsRe : RealArray.array, rhsIm : RealArray.array)
      : RealArray.array * RealArray.array * bool =
    let
      val aRe = RealArray.array (s * s, 0.0)
      val aIm = RealArray.array (s * s, 0.0)
      val bRe = RealArray.array (s, 0.0)
      val bIm = RealArray.array (s, 0.0)
      val () = vCopy (mRe, aRe, s * s)
      val () = vCopy (mIm, aIm, s * s)
      val () = vCopy (rhsRe, bRe, s)
      val () = vCopy (rhsIm, bIm, s)

      fun elim k =
        if k >= s then true
        else
          let
            fun findPiv (i, bestI, bestM) =
              if i >= s then (bestI, bestM)
              else
                let val mg = cAbs (RealArray.sub (aRe, i * s + k), RealArray.sub (aIm, i * s + k))
                in if mg > bestM then findPiv (i + 1, i, mg) else findPiv (i + 1, bestI, bestM) end
            val (piv, pivM) = findPiv (k, k, 0.0)
          in
            if pivM <= 1.0e~300 then false
            else
              let
                val () =
                  if piv <> k then
                    let
                      fun sw j =
                        if j >= s then ()
                        else
                          let
                            val tr = RealArray.sub (aRe, k * s + j)
                            val ti = RealArray.sub (aIm, k * s + j)
                          in
                            RealArray.update (aRe, k * s + j, RealArray.sub (aRe, piv * s + j));
                            RealArray.update (aIm, k * s + j, RealArray.sub (aIm, piv * s + j));
                            RealArray.update (aRe, piv * s + j, tr);
                            RealArray.update (aIm, piv * s + j, ti);
                            sw (j + 1)
                          end
                      val br = RealArray.sub (bRe, k)
                      val bi = RealArray.sub (bIm, k)
                    in
                      sw k;
                      RealArray.update (bRe, k, RealArray.sub (bRe, piv));
                      RealArray.update (bIm, k, RealArray.sub (bIm, piv));
                      RealArray.update (bRe, piv, br);
                      RealArray.update (bIm, piv, bi)
                    end
                  else ()
                val dr = RealArray.sub (aRe, k * s + k)
                val di = RealArray.sub (aIm, k * s + k)
                fun elimRow i =
                  if i >= s then ()
                  else
                    let
                      val (fR, fI) =
                        if not isCpx then (RealArray.sub (aRe, i * s + k) / dr, 0.0)
                        else cDiv (RealArray.sub (aRe, i * s + k), RealArray.sub (aIm, i * s + k), dr, di)
                      fun upd j =
                        if j >= s then ()
                        else
                          let
                            val (pr, pi) = cMul (fR, fI, RealArray.sub (aRe, k * s + j), RealArray.sub (aIm, k * s + j))
                          in
                            RealArray.update (aRe, i * s + j, RealArray.sub (aRe, i * s + j) - pr);
                            RealArray.update (aIm, i * s + j, RealArray.sub (aIm, i * s + j) - pi);
                            upd (j + 1)
                          end
                      val (bpr, bpi) = cMul (fR, fI, RealArray.sub (bRe, k), RealArray.sub (bIm, k))
                    in
                      upd (k + 1);
                      RealArray.update (bRe, i, RealArray.sub (bRe, i) - bpr);
                      RealArray.update (bIm, i, RealArray.sub (bIm, i) - bpi);
                      elimRow (i + 1)
                    end
              in
                elimRow (k + 1);
                elim (k + 1)
              end
          end
      val ok = elim 0
    in
      if not ok then (bRe, bIm, false)
      else
        let
          fun back i =
            if i < 0 then ()
            else
              let
                fun sumR (j, sr, si) =
                  if j >= s then (sr, si)
                  else
                    let val (pr, pi) = cMul (RealArray.sub (aRe, i * s + j), RealArray.sub (aIm, i * s + j),
                                             RealArray.sub (bRe, j), RealArray.sub (bIm, j))
                    in sumR (j + 1, sr + pr, si + pi) end
                val (sr, si) = sumR (i + 1, 0.0, 0.0)
                val (xr, xi) =
                  if not isCpx then
                    ((RealArray.sub (bRe, i) - sr) / RealArray.sub (aRe, i * s + i), 0.0)
                  else
                    cDiv (RealArray.sub (bRe, i) - sr, RealArray.sub (bIm, i) - si,
                          RealArray.sub (aRe, i * s + i), RealArray.sub (aIm, i * s + i))
              in
                RealArray.update (bRe, i, xr);
                RealArray.update (bIm, i, xi);
                back (i - 1)
              end
          val () = back (s - 1)
        in
          (bRe, bIm, true)
        end
    end

  fun idrS (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.idrS", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val sDim = Int.min (#s opts, Int.max (1, n))
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val _ =
                if isCpx then S.validateDenseBytes L.default D.c128 (Int.max (n, sDim), sDim)
                else S.validateDenseBytes L.default D.f64 (Int.max (n, sDim), sDim)
              (* Build sDim orthonormal random shadow vectors P[0..sDim-1] (Sonneveld-van Gijzen 2008:
                 never pin p_0 = r_0, which makes p_0^H A r_0 = 0 on skew-symmetric systems) *)
              val rng = ref (Random.fromSeed (0wx9E3779B97F4A7C15 : Word64.word))
              fun fillRandVec (arr : RealArray.array) : unit =
                let
                  fun lp i =
                    if i >= len then ()
                    else
                      let val (u, st') = Random.real (!rng)
                      in rng := st'; RealArray.update (arr, i, 2.0 * u - 1.0); lp (i + 1) end
                in lp 0 end
              val pMat = Array.tabulate (sDim, fn _ =>
                let val arr = vZeros (isCpx, n)
                in fillRandVec arr; arr end)
              fun orthP k =
                if k >= sDim then ()
                else
                  let
                    val pk = Array.sub (pMat, k)
                    fun subP i =
                      if i >= k then ()
                      else
                        let
                          val pi = Array.sub (pMat, i)
                          val (dr, di) = vDotC (isCpx, n, pi, pk)
                        in
                          vAxpyC (isCpx, n, ~dr, ~di, pi, pk);
                          subP (i + 1)
                        end
                    fun tryOrth (attempt, basisIdx) =
                      let
                        val () = (subP 0; subP 0)
                        val nrm = vNorm2 (pk, len)
                      in
                        if nrm > 1.0e~12 then vScaleC (isCpx, n, 1.0 / nrm, 0.0, pk)
                        else if attempt < 8 then
                          (fillRandVec pk; tryOrth (attempt + 1, basisIdx))
                        else if basisIdx < n then
                          let
                            fun clr i = if i >= len then () else (RealArray.update (pk, i, 0.0); clr (i + 1))
                            val () = clr 0
                            val () = RealArray.update (pk, if isCpx then 2 * basisIdx else basisIdx, 1.0)
                          in
                            tryOrth (attempt, basisIdx + 1)
                          end
                        else ()
                      end
                  in
                    tryOrth (0, 0);
                    orthP (k + 1)
                  end
              val () = orthP 0

              val gMat = Array.tabulate (sDim, fn _ => vZeros (isCpx, n))
              val uMat = Array.tabulate (sDim, fn _ => vZeros (isCpx, n))
              val mRe = RealArray.array (sDim * sDim, 0.0)
              val mIm = RealArray.array (sDim * sDim, 0.0)
              val () =
                let fun initM i = if i >= sDim then () else (RealArray.update (mRe, i * sDim + i, 1.0); initM (i + 1))
                in initM 0 end
              val fRe = RealArray.array (sDim, 0.0)
              val fIm = RealArray.array (sDim, 0.0)
              val omR = ref 1.0
              val omI = ref 0.0
              val iter = ref 0
              val hist = ref [r0Norm]

              datatype idr_status = IdrOk | IdrNonFinite | IdrBreakdown of string

              fun loop () : 'a solve_result =
                if !iter >= maxIt then
                  let val (_, rn, _) = computeResidual (c, x)
                  in mkResult (c, x, rn, !iter, MaxIterReached, !hist) end
                else
                  let
                    (* f = P^H * r *)
                    fun fillF i =
                      if i >= sDim then ()
                      else
                        let val (dr, di) = vDotC (isCpx, n, Array.sub (pMat, i), r)
                        in RealArray.update (fRe, i, dr); RealArray.update (fIm, i, di); fillF (i + 1) end
                    val () = fillF 0

                    fun innerK k =
                      if k >= sDim orelse !iter >= maxIt then IdrOk
                      else
                        let
                          val rhsR = RealArray.array (sDim - k, 0.0)
                          val rhsIm = RealArray.array (sDim - k, 0.0)
                          val subMRe = RealArray.array ((sDim - k) * (sDim - k), 0.0)
                          val subMIm = RealArray.array ((sDim - k) * (sDim - k), 0.0)
                          val sk = sDim - k
                          fun cpSub i =
                            if i >= sk then ()
                            else
                              (RealArray.update (rhsR, i, RealArray.sub (fRe, k + i));
                               RealArray.update (rhsIm, i, RealArray.sub (fIm, k + i));
                               let
                                 fun cpCol j =
                                   if j >= sk then ()
                                   else
                                     (RealArray.update (subMRe, i * sk + j, RealArray.sub (mRe, (k + i) * sDim + (k + j)));
                                      RealArray.update (subMIm, i * sk + j, RealArray.sub (mIm, (k + i) * sDim + (k + j)));
                                      cpCol (j + 1))
                               in cpCol 0 end;
                               cpSub (i + 1))
                          val () = cpSub 0
                          val (cRe, cIm, okS) = solveSmallDense (isCpx, sk, subMRe, subMIm, rhsR, rhsIm)
                        in
                          if not okS then IdrBreakdown "singular M matrix in idr(s)"
                          else
                            let
                              val v = vClone (r, len)
                              fun subG i =
                                if i >= sk then ()
                                else
                                  (vAxpyC (isCpx, n, ~(RealArray.sub (cRe, i)), ~(RealArray.sub (cIm, i)),
                                           Array.sub (gMat, k + i), v);
                                   subG (i + 1))
                              val () = subG 0
                              val (vHat, okM) = (#applyM c) v
                            in
                              if not okM then IdrNonFinite
                              else
                                let
                                  (* u_k = omega * vHat + sum c_i * u_{k+i} *)
                                  val uk = Array.sub (uMat, k)
                                  val () = vScaleC (isCpx, n, RealArray.sub (cRe, 0), RealArray.sub (cIm, 0), uk)
                                  val () = vAxpyC (isCpx, n, !omR, !omI, vHat, uk)
                                  fun addU i =
                                    if i >= sk then ()
                                    else
                                      (vAxpyC (isCpx, n, RealArray.sub (cRe, i), RealArray.sub (cIm, i),
                                               Array.sub (uMat, k + i), uk);
                                       addU (i + 1))
                                  val () = addU 1
                                  val (gk, okA) = (#applyA c) uk
                                in
                                  if not okA then IdrNonFinite
                                  else
                                    let
                                      val () = vCopy (gk, Array.sub (gMat, k), len)
                                      (* Biorthogonalize g_k, u_k against g_0..g_{k-1} *)
                                      fun biorth i =
                                        if i >= k then ()
                                        else
                                          let
                                            val miiR = RealArray.sub (mRe, i * sDim + i)
                                            val miiI = RealArray.sub (mIm, i * sDim + i)
                                            val (pgr, pgi) = vDotC (isCpx, n, Array.sub (pMat, i), Array.sub (gMat, k))
                                            val (alR, alI) = cDiv (pgr, pgi, miiR, miiI)
                                          in
                                            vAxpyC (isCpx, n, ~alR, ~alI, Array.sub (gMat, i), Array.sub (gMat, k));
                                            vAxpyC (isCpx, n, ~alR, ~alI, Array.sub (uMat, i), uk);
                                            biorth (i + 1)
                                          end
                                      val () = biorth 0
                                      fun updColM i =
                                        if i >= sDim then ()
                                        else
                                          let val (dr, di) = vDotC (isCpx, n, Array.sub (pMat, i), Array.sub (gMat, k))
                                          in
                                            RealArray.update (mRe, i * sDim + k, dr);
                                            RealArray.update (mIm, i * sDim + k, di);
                                            updColM (i + 1)
                                          end
                                      val () = updColM k
                                      val mkkR = RealArray.sub (mRe, k * sDim + k)
                                      val mkkI = RealArray.sub (mIm, k * sDim + k)
                                    in
                                      if not (Real.isFinite mkkR andalso Real.isFinite mkkI) then IdrNonFinite
                                      else if cAbs (mkkR, mkkI) <= 1.0e~300 then IdrBreakdown "zero pivot m_kk in idr(s)"
                                      else
                                        let
                                          val (bR, bI) = cDiv (RealArray.sub (fRe, k), RealArray.sub (fIm, k), mkkR, mkkI)
                                          val () = vAxpyC (isCpx, n, ~(bR), ~(bI), Array.sub (gMat, k), r)
                                          val () = vAxpyC (isCpx, n, bR, bI, uk, x)
                                          val () = iter := !iter + 1
                                          val rNorm = vNorm2 (r, len)
                                          val () = notify opts (!iter, rNorm)
                                          val () = hist := rNorm :: !hist
                                        in
                                          if not (Real.isFinite rNorm) then IdrNonFinite
                                          else if rNorm <= #tol c then IdrOk
                                          else
                                            let
                                              fun updF i =
                                                if i >= sDim then ()
                                                else
                                                  let
                                                    val (pr, pi) = cMul (bR, bI, RealArray.sub (mRe, i * sDim + k),
                                                                         RealArray.sub (mIm, i * sDim + k))
                                                  in
                                                    RealArray.update (fRe, i, RealArray.sub (fRe, i) - pr);
                                                    RealArray.update (fIm, i, RealArray.sub (fIm, i) - pi);
                                                    updF (i + 1)
                                                  end
                                              val () = updF (k + 1)
                                            in
                                              innerK (k + 1)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                  in
                    case innerK 0 of
                      IdrNonFinite =>
                        let val (_, rn, _) = computeResidual (c, x)
                        in mkResult (c, x, rn, !iter, NonFinite, !hist) end
                    | IdrBreakdown msg =>
                        let val (_, rn, _) = computeResidual (c, x)
                        in mkResult (c, x, rn, !iter, Breakdown msg, !hist) end
                    | IdrOk =>
                        let val rNormNow = vNorm2 (r, len)
                        in
                          if rNormNow <= #tol c then
                            let val (_, rTrue, okT) = computeResidual (c, x)
                            in
                              if not okT then mkResult (c, x, rTrue, !iter, NonFinite, !hist)
                              else if rTrue <= #tol c then mkResult (c, x, rTrue, !iter, Converged, !hist)
                              else loop ()
                            end
                          else if !iter >= maxIt then
                            let val (_, rn, _) = computeResidual (c, x)
                            in mkResult (c, x, rn, !iter, MaxIterReached, !hist) end
                          else
                            (* New vector v = r; t = A M^-1 v *)
                            let val (vHat, okM) = (#applyM c) r
                            in
                              if not okM then mkResult (c, x, rNormNow, !iter, NonFinite, !hist)
                              else
                                let val (t, okA) = (#applyA c) vHat
                                in
                                  if not okA then mkResult (c, x, rNormNow, !iter, NonFinite, !hist)
                                  else
                                    let
                                      val (ttR, _) = vDotC (isCpx, n, t, t)
                                      val (trR, trI) = vDotC (isCpx, n, t, r)
                                    in
                                      if not (Real.isFinite ttR andalso Real.isFinite trR andalso Real.isFinite trI) then
                                        mkResult (c, x, rNormNow, !iter, NonFinite, !hist)
                                      else if ttR <= 1.0e~300 then
                                        mkResult (c, x, rNormNow, !iter, Breakdown "omega denominator zero in idr(s)", !hist)
                                      else
                                        let
                                          (* Sonneveld-van Gijzen (2008) angle safeguard kappa = 0.7 *)
                                          val tNorm = Math.sqrt ttR
                                          val trMag = cAbs (trR, trI)
                                          val rhoAng =
                                            if rNormNow > 1.0e~300 then trMag / (tNorm * rNormNow) else 1.0
                                          val (nwR, nwI) =
                                            if rhoAng < 0.7 then
                                              let val targetMag = 0.7 * rNormNow / tNorm
                                              in
                                                if trMag > 1.0e~300 then
                                                  (targetMag * (trR / trMag), targetMag * (trI / trMag))
                                                else (targetMag, 0.0)
                                              end
                                            else (trR / ttR, trI / ttR)
                                          val () = omR := nwR
                                          val () = omI := nwI
                                          val () = vAxpyC (isCpx, n, ~(nwR), ~(nwI), t, r)
                                          val () = vAxpyC (isCpx, n, nwR, nwI, vHat, x)
                                          val () = iter := !iter + 1
                                          val rn2 = vNorm2 (r, len)
                                          val () = notify opts (!iter, rn2)
                                          val () = hist := rn2 :: !hist
                                        in
                                          if not (Real.isFinite rn2) then mkResult (c, x, rn2, !iter, NonFinite, !hist)
                                          else if rn2 <= #tol c then
                                            let val (_, rTrue, okT) = computeResidual (c, x)
                                            in
                                              if not okT then mkResult (c, x, rTrue, !iter, NonFinite, !hist)
                                              else if rTrue <= #tol c then mkResult (c, x, rTrue, !iter, Converged, !hist)
                                              else loop ()
                                            end
                                          else loop ()
                                        end
                                    end
                                end
                            end
                        end
                  end
            in
              loop ()
            end
        end
    end

  (* ---- 12. CGS (Sonneveld 1989) ---- *)

  fun cgs (opts : options) args : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.cgs", true, opts, args)
      val n = #n c
      val len = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
    in
      if n = 0 then mkResult (c, x, 0.0, 0, Converged, [0.0])
      else
        let
          val (r, r0Norm, ok0) = computeResidual (c, x)
          val () = notify opts (0, r0Norm)
        in
          if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else if r0Norm <= #tol c then mkResult (c, x, r0Norm, 0, Converged, [r0Norm])
          else if maxIt = 0 then mkResult (c, x, r0Norm, 0, MaxIterReached, [r0Norm])
          else
            let
              val rTilde = vClone (r, len)
              val p = vZeros (isCpx, n)
              val q = vZeros (isCpx, n)
              val u = vZeros (isCpx, n)
              fun loop (iter, rhoR, rhoI, hist) =
                if iter >= maxIt then
                  let val (_, rn, _) = computeResidual (c, x)
                  in mkResult (c, x, rn, iter, MaxIterReached, hist) end
                else
                  let val (rhoNewR, rhoNewI) = vDotC (isCpx, n, rTilde, r)
                  in
                    if not (Real.isFinite rhoNewR andalso Real.isFinite rhoNewI) then
                      let val (_, rn, _) = computeResidual (c, x)
                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                    else if cAbs (rhoNewR, rhoNewI) <= 1.0e~300 then
                      let val (_, rn, _) = computeResidual (c, x)
                      in mkResult (c, x, rn, iter, Breakdown "rho = 0 in cgs", hist) end
                    else
                      let
                        val () =
                          if iter = 0 then
                            (vCopy (r, u, len); vCopy (r, p, len))
                          else
                            let
                              val (bR, bI) = cDiv (rhoNewR, rhoNewI, rhoR, rhoI)
                              val () = vCopy (r, u, len)
                              val () = vAxpyC (isCpx, n, bR, bI, q, u)
                              (* p = u + beta * (q + beta * p) *)
                              val () = vScaleC (isCpx, n, bR, bI, p)
                              val () = vAxpyC (isCpx, n, 1.0, 0.0, q, p)
                              val () = vScaleC (isCpx, n, bR, bI, p)
                              val () = vAxpyC (isCpx, n, 1.0, 0.0, u, p)
                            in () end
                        val (pHat, okPH) = (#applyM c) p
                      in
                        if not okPH then
                          let val (_, rn, _) = computeResidual (c, x)
                          in mkResult (c, x, rn, iter, NonFinite, hist) end
                        else
                          let val (vHat, okVH) = (#applyA c) pHat
                          in
                            if not okVH then
                              let val (_, rn, _) = computeResidual (c, x)
                              in mkResult (c, x, rn, iter, NonFinite, hist) end
                            else
                              let val (rtvR, rtvI) = vDotC (isCpx, n, rTilde, vHat)
                              in
                                if not (Real.isFinite rtvR andalso Real.isFinite rtvI) then
                                  let val (_, rn, _) = computeResidual (c, x)
                                  in mkResult (c, x, rn, iter, NonFinite, hist) end
                                else if cAbs (rtvR, rtvI) <= 1.0e~300 then
                                  let val (_, rn, _) = computeResidual (c, x)
                                  in mkResult (c, x, rn, iter, Breakdown "r_tilde^H v_hat = 0 in cgs", hist) end
                                else
                                  let
                                    val (aR, aI) = cDiv (rhoNewR, rhoNewI, rtvR, rtvI)
                                    val () = vSubScaled (isCpx, n, u, aR, aI, vHat, q)
                                    val uPlusQ = vClone (u, len)
                                    val () = vAxpyC (isCpx, n, 1.0, 0.0, q, uPlusQ)
                                    val (uHat, okUH) = (#applyM c) uPlusQ
                                  in
                                    if not okUH then
                                      let val (_, rn, _) = computeResidual (c, x)
                                      in mkResult (c, x, rn, iter, NonFinite, hist) end
                                    else
                                      let
                                        val () = vAxpyC (isCpx, n, aR, aI, uHat, x)
                                        val (qHat, okQH) = (#applyA c) uHat
                                      in
                                        if not okQH then
                                          let val (_, rn, _) = computeResidual (c, x)
                                          in mkResult (c, x, rn, iter, NonFinite, hist) end
                                        else
                                          let
                                            val () = vAxpyC (isCpx, n, ~aR, ~aI, qHat, r)
                                            val nextIt = iter + 1
                                            val rNorm = vNorm2 (r, len)
                                            val () = notify opts (nextIt, rNorm)
                                            val hist' = rNorm :: hist
                                          in
                                            if not (Real.isFinite rNorm) then
                                              mkResult (c, x, rNorm, nextIt, NonFinite, hist')
                                            else if rNorm <= #tol c then
                                              let val (_, rTrue, okT) = computeResidual (c, x)
                                              in
                                                if not okT then mkResult (c, x, rTrue, nextIt, NonFinite, hist')
                                                else if rTrue <= #tol c then mkResult (c, x, rTrue, nextIt, Converged, hist')
                                                else loop (nextIt, rhoNewR, rhoNewI, hist')
                                              end
                                            else loop (nextIt, rhoNewR, rhoNewI, hist')
                                          end
                                      end
                                  end
                              end
                          end
                      end
                  end
            in
              loop (0, 1.0, 0.0, [r0Norm])
            end
        end
    end

  (* ---- 13. LSQR & lsqrWithStats (Paige-Saunders 1982) ---- *)

  fun mkDampedAugArgs (dt : 'a D.dtype, m : int, n : int, damp : real,
                       op1 : 'a LO.t, b : 'a T.t, x0Ten : 'a T.t, precond : 'a LO.t option)
      : {a : 'a LO.t, b : 'a T.t, x0 : 'a T.t option, precond : 'a LO.t option} =
    let
      val scDamp = T.cast dt (T.scalar D.f64 damp)
      val scNegDamp = T.cast dt (T.scalar D.f64 (~damp))
      val aAug = LO.fromFn dt {
        shape = (m + n, n),
        matvec = fn v => T.concat {axis = 0} [LO.matvec (op1, v), T.mul (scDamp, v)],
        rmatvec = SOME (fn u =>
          let
            val u1 = T.slice (u, [T.Range {start = SOME 0, stop = SOME m, step = NONE}])
            val u2 = T.slice (u, [T.Range {start = SOME m, stop = SOME (m + n), step = NONE}])
          in
            T.add (LO.rmatvec (op1, u1), T.mul (scDamp, u2))
          end),
        matmat = NONE,
        rmatmat = NONE
      }
      val bAug = T.concat {axis = 0} [T.sub (b, LO.matvec (op1, x0Ten)), T.mul (scNegDamp, x0Ten)]
    in
      {a = aAug, b = bAug, x0 = NONE, precond = precond}
    end

  fun lsqrWithStats (opts : options) (args as {a = op1, b, x0, precond}) : {
    result : 'a solve_result,
    stdError : T.f64,
    anorm : real,
    acond : real,
    xnorm : real
  } =
    let
      val c = prepareProblem ("SparseKrylov.lsqr", false, opts, args)
      val m = #m c
      val n = #n c
      val lenM = #lenM c
      val lenN = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val damp = #damp opts
      val atol = Real.max (#atol opts, #rtol opts)
      val btol = #btol opts
      val conlim = #conlim opts
      val ctol = if conlim > 0.0 then 1.0 / conlim else 0.0
    in
      if n = 0 orelse m = 0 then
        let
          val xOut = if m = 0 andalso damp > 0.0 then vZeros (isCpx, n) else x
        in
          {
            result = mkResult (c, xOut, #bNorm c, 0, Converged, [#bNorm c]),
            stdError = T.zeros D.f64 [n],
            anorm = if m = 0 then damp else 0.0,
            acond = 1.0,
            xnorm = vNorm2 (xOut, lenN)
          }
        end
      else if damp > 0.0 andalso vNorm2 (x, lenN) > 0.0 then
        let
          val x0Ten = valOf x0
          val (_, okAT0) = (#applyAT c) (#bArr c)
          val (_, r0Norm, okR0) = if okAT0 then computeResidual (c, x) else (vZeros (isCpx, m), #bNorm c, false)
          val scNegDampOk = Real.isFinite (damp * vNorm2 (x, lenN))
        in
          if not okAT0 orelse not okR0 orelse not scNegDampOk then
            {
              result = mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm]),
              stdError = T.zeros D.f64 [n],
              anorm = 0.0,
              acond = 1.0,
              xnorm = vNorm2 (x, lenN)
            }
          else
            let
              val optsAug : options = {
                rtol = #rtol opts, atol = #atol opts, maxIter = #maxIter opts,
                restart = #restart opts, outerK = #outerK opts, s = #s opts, ell = #ell opts,
                damp = 0.0, btol = #btol opts, conlim = #conlim opts,
                precondSide = #precondSide opts, callback = #callback opts
              }
              val augArgs = mkDampedAugArgs (#dt c, m, n, damp, op1, b, x0Ten, precond)
              val augStats = lsqrWithStats optsAug augArgs
              val augRes = #result augStats
              val xFinalTen = T.add (x0Ten, #solution augRes)
              val (xFinalArr, okXF) = tensorToArrAllowNonFinite (isCpx, xFinalTen)
              val (_, rTrue, okT) = if okXF then computeResidual (c, xFinalArr) else (vZeros (isCpx, m), Real.posInf, false)
              val finalReason = if not okXF orelse not okT then NonFinite else #reason augRes
              val dofScale = Math.sqrt (Real.fromInt (Int.max (1, m)) / Real.fromInt (Int.max (1, m - n)))
              val seScaled = T.mul (T.scalar D.f64 dofScale, #stdError augStats)
              val xNormF = if okXF then vNorm2 (xFinalArr, lenN) else Real.posInf
            in
              {
                result = mkResult (c, xFinalArr, rTrue, #iterations augRes, finalReason,
                                   List.rev (Vector.foldr (op ::) [] (#history augRes))),
                stdError = seScaled,
                anorm = #anorm augStats,
                acond = #acond augStats,
                xnorm = xNormF
              }
            end
        end
      else
        let
          (* Verify rmatvec works upfront *)
          val (_, okAT0) = (#applyAT c) (#bArr c)
        in
          if not okAT0 then
            {
              result = mkResult (c, x, #bNorm c, 0, NonFinite, [#bNorm c]),
              stdError = T.zeros D.f64 [n],
              anorm = 0.0,
              acond = 1.0,
              xnorm = 0.0
            }
          else
            let
              (* Initial residual u = b - A x0 (warm-start support) *)
              val (r0, r0Norm, ok0) = computeResidual (c, x)
              val () = notify opts (0, r0Norm)
              val varArr = RealArray.array (n, 0.0)
              val hist = ref [r0Norm]
            in
              if not ok0 then
                {
                  result = mkResult (c, x, r0Norm, 0, NonFinite, !hist),
                  stdError = T.zeros D.f64 [n],
                  anorm = 0.0,
                  acond = 1.0,
                  xnorm = vNorm2 (x, lenN)
                }
              else if r0Norm <= #tol c andalso Real.== (damp, 0.0) then
                {
                  result = mkResult (c, x, r0Norm, 0, Converged, !hist),
                  stdError = T.zeros D.f64 [n],
                  anorm = 0.0,
                  acond = 1.0,
                  xnorm = vNorm2 (x, lenN)
                }
              else if maxIt = 0 then
                {
                  result = mkResult (c, x, r0Norm, 0, MaxIterReached, !hist),
                  stdError = T.zeros D.f64 [n],
                  anorm = 0.0,
                  acond = 1.0,
                  xnorm = vNorm2 (x, lenN)
                }
              else
                let
                  val u = vClone (r0, lenM)
                  val beta = ref r0Norm
                  val v = vZeros (isCpx, n)
                  val () =
                    if !beta > 0.0 then vScaleC (isCpx, m, 1.0 / (!beta), 0.0, u) else ()
                  val (atv0, okAtv0) = (#applyAT c) u
                  val (v0, okMv0) = if okAtv0 andalso #hasM c then (#applyMT c) atv0 else (atv0, okAtv0)
                in
                  if not okMv0 then
                    {
                      result = mkResult (c, x, r0Norm, 0, NonFinite, !hist),
                      stdError = T.zeros D.f64 [n],
                      anorm = 0.0,
                      acond = 1.0,
                      xnorm = vNorm2 (x, lenN)
                    }
                  else
                    let
                      val () = vCopy (v0, v, lenN)
                      val alpha = ref (vNorm2 (v, lenN))
                      val () = if !alpha > 0.0 then vScaleC (isCpx, n, 1.0 / (!alpha), 0.0, v) else ()
                      val w = vClone (v, lenN)
                      val phiBar = ref (!beta)
                      val rhoBar = ref (!alpha)
                      val bnorm = !beta
                      val rnorm = ref (!beta)
                      val anorm = ref 0.0
                      val xnorm = ref 0.0
                      val xxnorm = ref 0.0
                      val ddnorm = ref 0.0
                      val res2 = ref 0.0
                      val z = ref 0.0
                      val cs2 = ref ~1.0
                      val sn2 = ref 0.0

                      fun finish (iters, reason) =
                        let
                          val (_, rTrue, okT) = computeResidual (c, x)
                          val finalReason = if not okT then NonFinite else reason
                          val xNormFinal = vNorm2 (x, lenN)
                          val acont =
                            if !anorm > 0.0 andalso !ddnorm > 0.0 then (!anorm) * Math.sqrt (!ddnorm)
                            else 1.0
                          val dof = Real.fromInt (Int.max (1, m - n))
                          val rScale = (rTrue * rTrue + damp * damp * xNormFinal * xNormFinal) / dof
                          val seVec = RealVector.tabulate (n, fn i =>
                            Math.sqrt (Real.max (0.0, rScale * RealArray.sub (varArr, i))))
                        in
                          {
                            result = mkResult (c, x, rTrue, iters, finalReason, !hist),
                            stdError = T.fromRealVector ([n], seVec),
                            anorm = !anorm,
                            acond = acont,
                            xnorm = xNormFinal
                          }
                        end

                      fun step iter =
                        if (!alpha) <= 1.0e~300 orelse (!beta) <= 1.0e~300 then
                          finish (iter, Converged)
                        else if iter >= maxIt then
                          finish (iter, MaxIterReached)
                        else
                          let
                            val (mv, okMv) = if #hasM c then (#applyM c) v else (v, true)
                            val (av, okA) = if okMv then (#applyA c) mv else (vZeros (isCpx, m), false)
                          in
                            if not okA then finish (iter, NonFinite)
                            else
                              let
                                (* u = av - alpha * u *)
                                val () = vAxpyC (isCpx, m, ~(!alpha), 0.0, u, av)
                                val () = vCopy (av, u, lenM)
                                val bNew = vNorm2 (u, lenM)
                              in
                                if not (Real.isFinite bNew) then finish (iter, NonFinite)
                                else
                                  let
                                    val () = if bNew > 0.0 then vScaleC (isCpx, m, 1.0 / bNew, 0.0, u) else ()
                                    val () = anorm := Math.sqrt ((!anorm) * (!anorm) + (!alpha) * (!alpha) + bNew * bNew + damp * damp)
                                    val (atu, okAt) = (#applyAT c) u
                                    val (matu, okMt) = if okAt andalso #hasM c then (#applyMT c) atu else (atu, okAt)
                                  in
                                    if not okMt then finish (iter, NonFinite)
                                    else
                                      let
                                        val () = vAxpyC (isCpx, n, ~bNew, 0.0, v, matu)
                                        val () = vCopy (matu, v, lenN)
                                        val aNew = vNorm2 (v, lenN)
                                        val () = if aNew > 0.0 then vScaleC (isCpx, n, 1.0 / aNew, 0.0, v) else ()
                                        val (cs1, sn1, rhoBar1) =
                                          if Real.== (damp, 0.0) then (1.0, 0.0, !rhoBar)
                                          else symOrtho (!rhoBar, damp)
                                        val psi = sn1 * (!phiBar)
                                        val phiBarTmp = cs1 * (!phiBar)
                                        val (cs, sn, rho) = symOrtho (rhoBar1, bNew)
                                      in
                                        if not (Real.isFinite rho) then finish (iter, NonFinite)
                                        else if rho <= 1.0e~300 then finish (iter, Converged)
                                        else
                                          let
                                            val theta = sn * aNew
                                            val rhoBarNext = ~cs * aNew
                                            val phi = cs * phiBarTmp
                                            val phiBarNext = sn * phiBarTmp
                                            val tau = sn * phi
                                            val t1 = phi / rho
                                            val t2 = ~(theta / rho)
                                            val (wPre, okWp) = if #hasM c then (#applyM c) w else (w, true)
                                          in
                                            if not okWp then finish (iter, NonFinite)
                                            else
                                              let
                                                (* Accumulate dk = wPre / rho and variance *)
                                                val () =
                                                  let
                                                    fun accV i =
                                                      if i >= n then ()
                                                      else
                                                        let
                                                          val dkSq =
                                                            if not isCpx then
                                                              let val d = RealArray.sub (wPre, i) / rho in d * d end
                                                            else
                                                              let
                                                                val dr = RealArray.sub (wPre, 2 * i) / rho
                                                                val di = RealArray.sub (wPre, 2 * i + 1) / rho
                                                              in dr * dr + di * di end
                                                        in
                                                          RealArray.update (varArr, i, RealArray.sub (varArr, i) + dkSq);
                                                          ddnorm := !ddnorm + dkSq;
                                                          accV (i + 1)
                                                        end
                                                  in accV 0 end
                                                val () = vAxpyC (isCpx, n, t1, 0.0, wPre, x)
                                                val () = vScaleC (isCpx, n, t2, 0.0, w)
                                                val () = vAxpyC (isCpx, n, 1.0, 0.0, v, w)

                                                val delta = (!sn2) * rho
                                                val gbar = ~(!cs2) * rho
                                                val rhsX = phi - delta * (!z)
                                                val zbar = if Real.abs gbar > 1.0e~300 then rhsX / gbar else 0.0
                                                val () = xnorm := Math.sqrt (!xxnorm + zbar * zbar)
                                                val (cs2N, sn2N, gamma) = symOrtho (gbar, theta)
                                                val () = cs2 := cs2N
                                                val () = sn2 := sn2N
                                                val zNew = if gamma > 1.0e~300 then rhsX / gamma else 0.0
                                                val () = xxnorm := !xxnorm + zNew * zNew
                                                val () = z := zNew
                                                val () = res2 := !res2 + psi * psi
                                                val rNormNext = Math.sqrt (phiBarNext * phiBarNext + (!res2))
                                                val () = rnorm := rNormNext
                                                val () = phiBar := phiBarNext
                                                val () = rhoBar := rhoBarNext
                                                val () = alpha := aNew
                                                val () = beta := bNew
                                                val nextIt = iter + 1
                                                val () = notify opts (nextIt, rNormNext)
                                                val () = hist := rNormNext :: !hist
                                                val arnorm = aNew * Real.abs tau
                                                val test1 = if bnorm > 0.0 then rNormNext / bnorm else rNormNext
                                                val test2 =
                                                  if (!anorm) > 0.0 andalso rNormNext > 0.0 then arnorm / ((!anorm) * rNormNext)
                                                  else 0.0
                                                val test3 = if (!anorm) > 0.0 andalso (!ddnorm) > 0.0 then 1.0 / ((!anorm) * Math.sqrt (!ddnorm)) else 1.0
                                                val tTol = btol + atol * (!anorm) * (!xnorm) / (if bnorm > 0.0 then bnorm else 1.0)
                                              in
                                                if not (Real.isFinite rNormNext) then finish (nextIt, NonFinite)
                                                else if test1 <= tTol orelse test2 <= atol then finish (nextIt, Converged)
                                                else if ctol > 0.0 andalso test3 <= ctol then finish (nextIt, Stagnated)
                                                else step nextIt
                                              end
                                          end
                                      end
                                  end
                              end
                          end
                    in
                      step 0
                    end
                end
            end
        end
    end

  fun lsqr (opts : options) args : 'a solve_result =
    #result (lsqrWithStats opts args)

  (* ---- 14. LSMR (Fong-Saunders 2011) ---- *)

  fun lsmr (opts : options) (args as {a = op1, b, x0, precond}) : 'a solve_result =
    let
      val c = prepareProblem ("SparseKrylov.lsmr", false, opts, args)
      val m = #m c
      val n = #n c
      val lenM = #lenM c
      val lenN = #lenN c
      val isCpx = #isCpx c
      val x = #xArr c
      val maxIt = #maxIter opts
      val damp = #damp opts
      val atol = Real.max (#atol opts, #rtol opts)
      val btol = #btol opts
      val conlim = #conlim opts
      val ctol = if conlim > 0.0 then 1.0 / conlim else 0.0
    in
      if n = 0 orelse m = 0 then
        let val xOut = if m = 0 andalso damp > 0.0 then vZeros (isCpx, n) else x
        in mkResult (c, xOut, #bNorm c, 0, Converged, [#bNorm c]) end
      else if damp > 0.0 andalso vNorm2 (x, lenN) > 0.0 then
        let
          val x0Ten = valOf x0
          val (_, okAT0) = (#applyAT c) (#bArr c)
          val (_, r0Norm, okR0) = if okAT0 then computeResidual (c, x) else (vZeros (isCpx, m), #bNorm c, false)
          val scNegDampOk = Real.isFinite (damp * vNorm2 (x, lenN))
        in
          if not okAT0 orelse not okR0 orelse not scNegDampOk then
            mkResult (c, x, r0Norm, 0, NonFinite, [r0Norm])
          else
            let
              val optsAug : options = {
                rtol = #rtol opts, atol = #atol opts, maxIter = #maxIter opts,
                restart = #restart opts, outerK = #outerK opts, s = #s opts, ell = #ell opts,
                damp = 0.0, btol = #btol opts, conlim = #conlim opts,
                precondSide = #precondSide opts, callback = #callback opts
              }
              val augArgs = mkDampedAugArgs (#dt c, m, n, damp, op1, b, x0Ten, precond)
              val augRes = lsmr optsAug augArgs
              val xFinalTen = T.add (x0Ten, #solution augRes)
              val (xFinalArr, okXF) = tensorToArrAllowNonFinite (isCpx, xFinalTen)
              val (_, rTrue, okT) = if okXF then computeResidual (c, xFinalArr) else (vZeros (isCpx, m), Real.posInf, false)
              val finalReason = if not okXF orelse not okT then NonFinite else #reason augRes
            in
              mkResult (c, xFinalArr, rTrue, #iterations augRes, finalReason,
                        List.rev (Vector.foldr (op ::) [] (#history augRes)))
            end
        end
      else
        let
          val (_, okAT0) = (#applyAT c) (#bArr c)
        in
          if not okAT0 then mkResult (c, x, #bNorm c, 0, NonFinite, [#bNorm c])
          else
            let
              val (r0, r0Norm, ok0) = computeResidual (c, x)
              val () = notify opts (0, r0Norm)
              val hist = ref [r0Norm]
            in
              if not ok0 then mkResult (c, x, r0Norm, 0, NonFinite, !hist)
              else if r0Norm <= #tol c andalso Real.== (damp, 0.0) then
                mkResult (c, x, r0Norm, 0, Converged, !hist)
              else if maxIt = 0 then
                mkResult (c, x, r0Norm, 0, MaxIterReached, !hist)
              else
                let
                  val u = vClone (r0, lenM)
                  val beta = ref r0Norm
                  val () = if r0Norm > 0.0 then vScaleC (isCpx, m, 1.0 / r0Norm, 0.0, u) else ()
                  val (atv0, okAtv0) = (#applyAT c) u
                  val (v0, okMv0) = if okAtv0 andalso #hasM c then (#applyMT c) atv0 else (atv0, okAtv0)
                in
                  if not okMv0 then mkResult (c, x, r0Norm, 0, NonFinite, !hist)
                  else
                    let
                      val v = vClone (v0, lenN)
                      val alpha = ref (vNorm2 (v, lenN))
                      val () = if !alpha > 0.0 then vScaleC (isCpx, n, 1.0 / (!alpha), 0.0, v) else ()
                      val h = vClone (v, lenN)
                      val hBar = vZeros (isCpx, n)
                      val normB = r0Norm
                      val alphaBar = ref (!alpha)
                      val zetaBar = ref ((!alpha) * (!beta))
                      val rho = ref 1.0
                      val rhoBar = ref 1.0
                      val cBar = ref 1.0
                      val sBar = ref 0.0
                      val normA2 = ref ((!alpha) * (!alpha))
                      val maxrbar = ref 0.0
                      val minrbar = ref 1.0e100
                      val normR = ref (!beta)
                      val normX = ref 0.0

                      fun finish (iters, reason) =
                        let
                          val (_, rTrue, okT) = computeResidual (c, x)
                        in
                          mkResult (c, x, rTrue, iters, if not okT then NonFinite else reason, !hist)
                        end

                      fun step iter =
                        if (!alpha) <= 1.0e~300 orelse (!beta) <= 1.0e~300 then
                          finish (iter, Converged)
                        else if iter >= maxIt then
                          finish (iter, MaxIterReached)
                        else
                          let
                            val (mv, okMv) = if #hasM c then (#applyM c) v else (v, true)
                            val (av, okA) = if okMv then (#applyA c) mv else (vZeros (isCpx, m), false)
                          in
                            if not okA then finish (iter, NonFinite)
                            else
                              let
                                val () = vAxpyC (isCpx, m, ~(!alpha), 0.0, u, av)
                                val () = vCopy (av, u, lenM)
                                val bNew = vNorm2 (u, lenM)
                              in
                                if not (Real.isFinite bNew) then finish (iter, NonFinite)
                                else
                                  let
                                    val () = if bNew > 0.0 then vScaleC (isCpx, m, 1.0 / bNew, 0.0, u) else ()
                                    val (atu, okAt) = (#applyAT c) u
                                    val (matu, okMt) = if okAt andalso #hasM c then (#applyMT c) atu else (atu, okAt)
                                  in
                                    if not okMt then finish (iter, NonFinite)
                                    else
                                      let
                                        val () = vAxpyC (isCpx, n, ~bNew, 0.0, v, matu)
                                        val () = vCopy (matu, v, lenN)
                                        val aNew = vNorm2 (v, lenN)
                                        val () = if aNew > 0.0 then vScaleC (isCpx, n, 1.0 / aNew, 0.0, v) else ()

                                        val (cHat, sHat, alphaHat) = symOrtho (!alphaBar, damp)
                                        val rhoOld = !rho
                                        val (cVal, sVal, rhoNew) = symOrtho (alphaHat, bNew)
                                        val thetaNew = sVal * aNew
                                        val alphaBarNext = cVal * aNew
                                        val rhoBarOld = !rhoBar
                                        val zetaOld = !zetaBar
                                        val thetaBar = (!sBar) * rhoNew
                                        val rhoTmp = (!cBar) * rhoNew
                                        val (cBarN, sBarN, rhoBarN) = symOrtho (rhoTmp, thetaNew)
                                        val zeta = cBarN * (!zetaBar)
                                        val zetaBarNext = ~(sBarN) * (!zetaBar)
                                      in
                                        if not (Real.isFinite rhoNew andalso Real.isFinite rhoBarN) then
                                          finish (iter, NonFinite)
                                        else if rhoNew <= 1.0e~300 orelse rhoBarN <= 1.0e~300 then
                                          finish (iter, Converged)
                                        else
                                          let
                                            (* Update hBar and x *)
                                            val () = vScaleC (isCpx, n, ~(thetaBar * rhoNew / (rhoOld * rhoBarOld)), 0.0, hBar)
                                            val () = vAxpyC (isCpx, n, 1.0, 0.0, h, hBar)
                                            val (hBPre, okHp) = if #hasM c then (#applyM c) hBar else (hBar, true)
                                          in
                                            if not okHp then finish (iter, NonFinite)
                                            else
                                              let
                                                val () = vAxpyC (isCpx, n, zeta / (rhoNew * rhoBarN), 0.0, hBPre, x)
                                                val () = vScaleC (isCpx, n, ~(thetaNew / rhoNew), 0.0, h)
                                                val () = vAxpyC (isCpx, n, 1.0, 0.0, v, h)

                                                val () = normA2 := !normA2 + bNew * bNew + damp * damp
                                                val anorm = Math.sqrt (!normA2)
                                                val () = normA2 := !normA2 + aNew * aNew
                                                val () = if iter > 0 then maxrbar := Real.max (!maxrbar, rhoBarOld) else ()
                                                val () = if iter > 1 then minrbar := Real.min (!minrbar, rhoBarOld) else ()
                                                val condA =
                                                  if (!minrbar) < 1.0e99 andalso (!minrbar) > 0.0 then
                                                    Real.max (!maxrbar, rhoTmp) / Real.min (!minrbar, rhoTmp)
                                                  else 1.0
                                                val normAr = Real.abs zetaBarNext
                                                val nextIt = iter + 1
                                                val () = normR := (if nextIt = 1 then !beta else !normR)
                                                val _ = (cHat, sHat, zetaOld)
                                                val (_, rEst, okEst) = computeResidual (c, x)
                                                val () = normX := vNorm2 (x, lenN)
                                                val rAug = if Real.== (damp, 0.0) then rEst else S.hypot (rEst, damp * (!normX))
                                                val () = notify opts (nextIt, rEst)
                                                val () = hist := rEst :: !hist
                                                val () =
                                                  (alpha := aNew; beta := bNew;
                                                   alphaBar := alphaBarNext; zetaBar := zetaBarNext;
                                                   rho := rhoNew; rhoBar := rhoBarN;
                                                   cBar := cBarN; sBar := sBarN)
                                                val test1 = if normB > 0.0 then rAug / normB else rAug
                                                val test2 = if anorm > 0.0 andalso rAug > 0.0 then normAr / (anorm * rAug) else 0.0
                                                val test3 = 1.0 / condA
                                                val tTol = btol + atol * anorm * (!normX) / (if normB > 0.0 then normB else 1.0)
                                              in
                                                if not okEst orelse not (Real.isFinite rEst) then finish (nextIt, NonFinite)
                                                else if test1 <= tTol orelse test2 <= atol then finish (nextIt, Converged)
                                                else if ctol > 0.0 andalso test3 <= ctol then finish (nextIt, Stagnated)
                                                else step nextIt
                                              end
                                          end
                                      end
                                  end
                              end
                          end
                    in
                      step 0
                    end
                end
            end
        end
    end
end
