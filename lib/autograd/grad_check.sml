(* Central finite-difference gradient and Hessian verification utilities for
   `'a Autograd.var` functions across `F64`, `F32`, `F16`, `BF16`, `C128`, and `C64`.

   Implements: GRAD_CHECK *)
structure GradCheck :> GRAD_CHECK =
struct
  structure A = Autograd
  structure D = TensorDtype

  type opts = {
    eps : real,
    rtol : real,
    atol : real,
    nondetTol : real
  }

  val defaultOpts : opts = {
    eps = 1.0e~6,
    rtol = 1.0e~4,
    atol = 1.0e~5,
    nondetTol = 1.0e~12
  }

  val defaultSecondOrderOpts : opts = {
    eps = 1.0e~4,
    rtol = 1.0e~3,
    atol = 1.0e~4,
    nondetTol = 1.0e~12
  }

  fun checkInputs (xs : 'a Tensor.t list) : unit =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "GradCheck: empty input list")
    | x0 :: rest =>
        let
          val id0 = Tensor.dtypeId x0
          val () =
            if D.isFloat id0 then ()
            else AutogradError.fail (AutogradError.UnsupportedDtype,
                   "GradCheck: expected float tensor, got " ^ D.name (Tensor.dtype x0))
        in
          List.app (fn x =>
            if Tensor.dtypeId x = id0 then ()
            else AutogradError.fail (AutogradError.DtypeMismatch,
                   "GradCheck: input dtypes differ")) rest
        end

  fun elemToReal (dt : 'a D.dtype) (v : 'a) : real =
    case D.id dt of
      D.F64 => Tensor.item (Tensor.cast D.f64 (Tensor.scalar dt v))
    | _ => Tensor.item (Tensor.cast D.f64 (Tensor.scalar dt v))

  fun realToElem (dt : 'a D.dtype) (r : real) : 'a =
    case D.id dt of
      D.F64 => Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))
    | _ => Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun scalarToReal (t : 'a Tensor.t) : real =
    Tensor.item (Tensor.cast D.f64 t)

  fun check (opts : opts) (f : 'a A.var list -> 'a A.var) (xs : 'a Tensor.t list)
    : {ok : bool, maxAbsErr : real, maxRelErr : real,
       analytic : 'a Tensor.t list, numeric : 'a Tensor.t list} =
    let
      val () = checkInputs xs
      val () =
        if #eps opts <= 0.0 orelse not (Real.isFinite (#eps opts)) then
          AutogradError.fail (AutogradError.InvalidArgument, "GradCheck: eps must be positive and finite")
        else ()
      val dt = Tensor.dtype (hd xs)
      val id = D.id dt
      val eps = #eps opts
      val rtol = #rtol opts
      val atol = #atol opts
      val nondetTol = #nondetTol opts

      (* Determinism check *)
      val yDet1 = A.noGrad (fn () => A.primal (f (List.map A.const xs)))
      val () =
        if Tensor.size yDet1 <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "GradCheck: expected scalar output of size 1, got size " ^ Int.toString (Tensor.size yDet1))
        else ()
      val yDet2 = A.noGrad (fn () => A.primal (f (List.map A.const xs)))
      val detDiff = Real.abs (scalarToReal yDet1 - scalarToReal yDet2)
      val detOk = Real.isFinite detDiff andalso detDiff <= nondetTol

      (* Analytic gradients *)
      val (_, analytic) = A.valueAndGradList f xs

      (* Numeric central-difference gradients *)
      fun numericForIdx (idx : int, x : 'a Tensor.t) : 'a Tensor.t =
        let
          val shp = Tensor.shape x
          val n = Tensor.size x
          fun replaceAt (newX : 'a Tensor.t) : 'a Tensor.t list =
            let
              fun go (_, []) = []
                | go (j, item :: rest) =
                    (if j = idx then newX else item) :: go (j + 1, rest)
            in
              go (0, xs)
            end
          fun evalScalar (candX : 'a Tensor.t) : real =
            let
              val curXs = replaceAt candX
              val out = A.noGrad (fn () => A.primal (f (List.map A.const curXs)))
            in
              scalarToReal out
            end
        in
          if n = 0 then Tensor.zeros dt shp
          else if id = D.F64 then
            let
              val x64 = Tensor.cast D.f64 x
              val baseV = Tensor.toRealVector x64
              val numArr = RealArray.array (n, 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val xp = RealVector.tabulate (n, fn j =>
                      if j = i then RealVector.sub (baseV, j) + eps else RealVector.sub (baseV, j))
                    val xm = RealVector.tabulate (n, fn j =>
                      if j = i then RealVector.sub (baseV, j) - eps else RealVector.sub (baseV, j))
                    val fp = evalScalar (Tensor.cast dt (Tensor.fromRealVector (shp, xp)))
                    val fm = evalScalar (Tensor.cast dt (Tensor.fromRealVector (shp, xm)))
                  in
                    RealArray.update (numArr, i, (fp - fm) / (2.0 * eps));
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector numArr))
            end
          else
            let
              val baseVec = Tensor.toVector x
              val numArr = Array.array (n, realToElem dt 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val xi = elemToReal dt (Vector.sub (baseVec, i))
                    val xpElem = realToElem dt (xi + eps)
                    val xmElem = realToElem dt (xi - eps)
                    val denom = elemToReal dt xpElem - elemToReal dt xmElem
                    val vp = Vector.tabulate (n, fn j =>
                      if j = i then xpElem else Vector.sub (baseVec, j))
                    val vm = Vector.tabulate (n, fn j =>
                      if j = i then xmElem else Vector.sub (baseVec, j))
                    val fp = evalScalar (Tensor.fromVector dt (shp, vp))
                    val fm = evalScalar (Tensor.fromVector dt (shp, vm))
                    val deriv = if Real.== (denom, 0.0) then 0.0 else (fp - fm) / denom
                  in
                    Array.update (numArr, i, realToElem dt deriv);
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Tensor.fromVector dt (shp, Array.vector numArr)
            end
        end

      val numeric = List.tabulate (List.length xs, fn i => numericForIdx (i, List.nth (xs, i)))

      val maxAbsRef = ref 0.0
      val maxRelRef = ref 0.0
      val allOkRef = ref detOk

      fun comparePair (aT : 'a Tensor.t, nT : 'a Tensor.t) : unit =
        let
          val a64 = Tensor.toRealVector (Tensor.cast D.f64 aT)
          val n64 = Tensor.toRealVector (Tensor.cast D.f64 nT)
          val m = RealVector.length a64
          fun loop i =
            if i >= m then ()
            else
              let
                val aVal = RealVector.sub (a64, i)
                val nVal = RealVector.sub (n64, i)
              in
                if not (Real.isFinite aVal) orelse not (Real.isFinite nVal) then
                  (allOkRef := false;
                   maxAbsRef := Real.posInf;
                   maxRelRef := Real.posInf)
                else
                  let
                    val absE = Real.abs (aVal - nVal)
                    val relE = absE / Real.max (1.0e~12, Real.abs nVal)
                    val tol = atol + rtol * Real.abs nVal
                  in
                    if absE > !maxAbsRef then maxAbsRef := absE else ();
                    if relE > !maxRelRef then maxRelRef := relE else ();
                    if absE > tol then allOkRef := false else ()
                  end;
                loop (i + 1)
              end
        in
          loop 0
        end

      val () = ListPair.app comparePair (analytic, numeric)
    in
      {ok = !allOkRef,
       maxAbsErr = !maxAbsRef,
       maxRelErr = !maxRelRef,
       analytic = analytic,
       numeric = numeric}
    end

  fun checkExn (opts : opts) (f : 'a A.var list -> 'a A.var) (xs : 'a Tensor.t list) : unit =
    let
      val res = check opts f xs
    in
      if #ok res then ()
      else
        AutogradError.fail (AutogradError.GradCheckFailed,
          "GradCheck failed: maxAbsErr=" ^ Real.toString (#maxAbsErr res)
          ^ ", maxRelErr=" ^ Real.toString (#maxRelErr res))
    end

  fun checkSecondOrder (opts : opts) (f : A.f64 -> A.f64) (x : Tensor.f64)
    : {ok : bool, maxAbsErr : real, maxRelErr : real} =
    let
      val () =
        if Tensor.dtypeId x = D.F64 then ()
        else AutogradError.fail (AutogradError.UnsupportedDtype, "checkSecondOrder: expected float64 tensor")
      val () =
        if #eps opts <= 0.0 orelse not (Real.isFinite (#eps opts)) then
          AutogradError.fail (AutogradError.InvalidArgument, "checkSecondOrder: eps must be positive and finite")
        else ()
      val eps = #eps opts
      val rtol = #rtol opts
      val atol = #atol opts
      val shp = Tensor.shape x
      val n = Tensor.size x
      val hAnalytic = A.hessian f x
      val hAnalyticFlat = Tensor.toRealVector (Tensor.reshape (hAnalytic, [n * n]))
      val baseV = Tensor.toRealVector x
      fun evalF (v : RealVector.vector) : real =
        Tensor.item (A.noGrad (fn () => A.primal (f (A.const (Tensor.fromRealVector (shp, v))))))
      val f0 = evalF baseV

      fun perturb2 (i : int, di : real, j : int, dj : real) : real =
        let
          val v = RealVector.tabulate (n, fn k =>
            RealVector.sub (baseV, k)
            + (if k = i then di else 0.0)
            + (if k = j then dj else 0.0))
        in
          evalF v
        end

      val maxAbsRef = ref 0.0
      val maxRelRef = ref 0.0
      val okRef = ref true

      fun checkIJ (i : int, j : int) : unit =
        let
          val aVal = RealVector.sub (hAnalyticFlat, i * n + j)
          val nVal =
            if i = j then
              (perturb2 (i, eps, i, 0.0) - 2.0 * f0 + perturb2 (i, ~eps, i, 0.0)) / (eps * eps)
            else
              (perturb2 (i, eps, j, eps) - perturb2 (i, eps, j, ~eps)
               - perturb2 (i, ~eps, j, eps) + perturb2 (i, ~eps, j, ~eps)) / (4.0 * eps * eps)
        in
          if not (Real.isFinite aVal) orelse not (Real.isFinite nVal) then
            (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
          else
            let
              val absE = Real.abs (aVal - nVal)
              val relE = absE / Real.max (1.0e~12, Real.abs nVal)
              val tol = atol + rtol * Real.abs nVal
            in
              if absE > !maxAbsRef then maxAbsRef := absE else ();
              if relE > !maxRelRef then maxRelRef := relE else ();
              if absE > tol then okRef := false else ()
            end
        end

      fun loopI i =
        if i >= n then ()
        else
          let fun loopJ j = if j >= n then () else (checkIJ (i, j); loopJ (j + 1))
          in loopJ 0; loopI (i + 1) end
      val () = loopI 0

      (* Also verify HVP consistency against H * v *)
      val () =
        if n > 0 then
          let
            val probe = Tensor.fromRealVector (shp, RealVector.tabulate (n, fn i => Real.fromInt ((i mod 5) + 1) * 0.25))
            val hv = Tensor.toRealVector (A.hvp f (x, probe))
            val h2 = Tensor.reshape (hAnalytic, [n, n])
            val expected = Tensor.toRealVector (Blas.mv (h2, Tensor.reshape (probe, [n])))
            fun chk k =
              if k >= n then ()
              else
                let
                  val eVal = RealVector.sub (expected, k)
                  val d = Real.abs (RealVector.sub (hv, k) - eVal)
                  val tol = atol + rtol * Real.abs eVal
                in
                  if not (Real.isFinite d) then
                    (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
                  else
                    let val relE = d / Real.max (1.0e~12, Real.abs eVal)
                    in
                      if d > !maxAbsRef then maxAbsRef := d else ();
                      if relE > !maxRelRef then maxRelRef := relE else ();
                      if d > tol then okRef := false else ()
                    end;
                  chk (k + 1)
                end
          in
            chk 0
          end
        else ()
    in
      {ok = !okRef, maxAbsErr = !maxAbsRef, maxRelErr = !maxRelRef}
    end

  fun checkInputsDiff (xs : 'a Tensor.t list) : unit =
    case xs of
      [] => AutogradError.fail (AutogradError.InvalidArgument, "GradCheck: empty input list")
    | x0 :: rest =>
        let
          val id0 = Tensor.dtypeId x0
          val () =
            if D.isFloat id0 orelse D.isComplex id0 then ()
            else AutogradError.fail (AutogradError.UnsupportedDtype,
                   "GradCheck: expected float or complex tensor, got " ^ D.name (Tensor.dtype x0))
        in
          List.app (fn x =>
            if Tensor.dtypeId x = id0 then ()
            else AutogradError.fail (AutogradError.DtypeMismatch,
                   "GradCheck: input dtypes differ")) rest
        end

  fun cHypot (x : real, y : real) : real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val mx = Real.max (ax, ay)
      val mn = Real.min (ax, ay)
    in
      if Real.== (mx, 0.0) then 0.0
      else if not (Real.isFinite mx) then mx
      else let val r = mn / mx in mx * Math.sqrt (1.0 + r * r) end
    end

  fun checkRealLoss (opts : opts) (f : 'a A.var list -> 'b A.var) (xs : 'a Tensor.t list)
    : {ok : bool, maxAbsErr : real, maxRelErr : real,
       analytic : 'a Tensor.t list, numeric : 'a Tensor.t list} =
    let
      val () = checkInputsDiff xs
      val () =
        if #eps opts <= 0.0 orelse not (Real.isFinite (#eps opts)) then
          AutogradError.fail (AutogradError.InvalidArgument, "GradCheck: eps must be positive and finite")
        else ()
      val dt = Tensor.dtype (hd xs)
      val id = D.id dt
      val eps = #eps opts
      val rtol = #rtol opts
      val atol = #atol opts
      val nondetTol = #nondetTol opts

      (* Determinism & loss checks: NotScalarLoss before UnsupportedDtype *)
      val yDet1 = A.noGrad (fn () => A.primal (f (List.map A.const xs)))
      val () =
        if Tensor.size yDet1 <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "GradCheck: expected scalar output of size 1, got size " ^ Int.toString (Tensor.size yDet1))
        else ()
      val () =
        if D.isFloat (Tensor.dtypeId yDet1) then ()
        else
          AutogradError.fail (AutogradError.UnsupportedDtype,
            "GradCheck: expected real floating-point loss, got " ^ D.name (Tensor.dtype yDet1))
      val yDet2 = A.noGrad (fn () => A.primal (f (List.map A.const xs)))
      val detDiff = Real.abs (scalarToReal yDet1 - scalarToReal yDet2)
      val detOk = Real.isFinite detDiff andalso detDiff <= nondetTol

      (* Analytic gradients *)
      val (_, analytic) = A.valueAndGradList f xs

      (* Numeric central-difference gradients *)
      fun numericForIdx (idx : int, x : 'a Tensor.t) : 'a Tensor.t =
        let
          val shp = Tensor.shape x
          val n = Tensor.size x
          fun replaceAt (newX : 'a Tensor.t) : 'a Tensor.t list =
            let
              fun go (_, []) = []
                | go (j, item :: rest) =
                    (if j = idx then newX else item) :: go (j + 1, rest)
            in
              go (0, xs)
            end
          fun evalScalar (candX : 'a Tensor.t) : real =
            let
              val curXs = replaceAt candX
              val out = A.noGrad (fn () => A.primal (f (List.map A.const curXs)))
            in
              scalarToReal out
            end
        in
          if n = 0 then Tensor.zeros dt shp
          else if id = D.F64 then
            let
              val x64 = Tensor.cast D.f64 x
              val baseV = Tensor.toRealVector x64
              val numArr = RealArray.array (n, 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val xp = RealVector.tabulate (n, fn j =>
                      if j = i then RealVector.sub (baseV, j) + eps else RealVector.sub (baseV, j))
                    val xm = RealVector.tabulate (n, fn j =>
                      if j = i then RealVector.sub (baseV, j) - eps else RealVector.sub (baseV, j))
                    val fp = evalScalar (Tensor.cast dt (Tensor.fromRealVector (shp, xp)))
                    val fm = evalScalar (Tensor.cast dt (Tensor.fromRealVector (shp, xm)))
                  in
                    RealArray.update (numArr, i, (fp - fm) / (2.0 * eps));
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector numArr))
            end
          else if D.isFloat id then
            let
              val baseVec = Tensor.toVector x
              val numArr = Array.array (n, realToElem dt 0.0)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val xi = elemToReal dt (Vector.sub (baseVec, i))
                    val xpElem = realToElem dt (xi + eps)
                    val xmElem = realToElem dt (xi - eps)
                    val denom = elemToReal dt xpElem - elemToReal dt xmElem
                    val vp = Vector.tabulate (n, fn j =>
                      if j = i then xpElem else Vector.sub (baseVec, j))
                    val vm = Vector.tabulate (n, fn j =>
                      if j = i then xmElem else Vector.sub (baseVec, j))
                    val fp = evalScalar (Tensor.fromVector dt (shp, vp))
                    val fm = evalScalar (Tensor.fromVector dt (shp, vm))
                    val deriv = if Real.== (denom, 0.0) then 0.0 else (fp - fm) / denom
                  in
                    Array.update (numArr, i, realToElem dt deriv);
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Tensor.fromVector dt (shp, Array.vector numArr)
            end
          else
            let
              val xc = Tensor.cast D.c128 x
              val baseV = Tensor.toComplex128RealVector xc
              val m = RealVector.length baseV
              val numArr = RealArray.array (m, 0.0)
              val r32 = Real32.fromLarge IEEEReal.TO_NEAREST
              fun loop k =
                if k >= m then ()
                else
                  let
                    val xk = RealVector.sub (baseV, k)
                    val (xpVal, xmVal, denom) =
                      if id = D.C64 then
                        let
                          val p32 = Real32.toLarge (r32 (xk + eps))
                          val m32 = Real32.toLarge (r32 (xk - eps))
                        in
                          (p32, m32, p32 - m32)
                        end
                      else (xk + eps, xk - eps, 2.0 * eps)
                    val vp = RealVector.tabulate (m, fn j =>
                      if j = k then xpVal else RealVector.sub (baseV, j))
                    val vm = RealVector.tabulate (m, fn j =>
                      if j = k then xmVal else RealVector.sub (baseV, j))
                    val fp = evalScalar (Tensor.cast dt (Tensor.fromComplex128RealVector (shp, vp)))
                    val fm = evalScalar (Tensor.cast dt (Tensor.fromComplex128RealVector (shp, vm)))
                    val deriv = if Real.== (denom, 0.0) then 0.0 else (fp - fm) / denom
                  in
                    RealArray.update (numArr, k, deriv);
                    loop (k + 1)
                  end
              val () = loop 0
            in
              Tensor.cast dt (Tensor.fromComplex128RealVector (shp, RealArray.vector numArr))
            end
        end

      val numeric = List.tabulate (List.length xs, fn i => numericForIdx (i, List.nth (xs, i)))

      val maxAbsRef = ref 0.0
      val maxRelRef = ref 0.0
      val allOkRef = ref detOk

      fun comparePair (aT : 'a Tensor.t, nT : 'a Tensor.t) : unit =
        if D.isComplex id then
          let
            val aV = Tensor.toComplex128RealVector (Tensor.cast D.c128 aT)
            val nV = Tensor.toComplex128RealVector (Tensor.cast D.c128 nT)
            val n = RealVector.length aV div 2
            fun loop i =
              if i >= n then ()
              else
                let
                  val ar = RealVector.sub (aV, 2 * i)
                  val ai = RealVector.sub (aV, 2 * i + 1)
                  val nr = RealVector.sub (nV, 2 * i)
                  val ni = RealVector.sub (nV, 2 * i + 1)
                in
                  if not (Real.isFinite ar) orelse not (Real.isFinite ai)
                     orelse not (Real.isFinite nr) orelse not (Real.isFinite ni) then
                    (allOkRef := false;
                     maxAbsRef := Real.posInf;
                     maxRelRef := Real.posInf)
                  else
                    let
                      val absE = cHypot (ar - nr, ai - ni)
                      val nMag = cHypot (nr, ni)
                      val relE = absE / Real.max (1.0e~12, nMag)
                      val tol = atol + rtol * nMag
                    in
                      if absE > !maxAbsRef then maxAbsRef := absE else ();
                      if relE > !maxRelRef then maxRelRef := relE else ();
                      if absE > tol then allOkRef := false else ()
                    end;
                  loop (i + 1)
                end
          in
            loop 0
          end
        else
          let
            val a64 = Tensor.toRealVector (Tensor.cast D.f64 aT)
            val n64 = Tensor.toRealVector (Tensor.cast D.f64 nT)
            val m = RealVector.length a64
            fun loop i =
              if i >= m then ()
              else
                let
                  val aVal = RealVector.sub (a64, i)
                  val nVal = RealVector.sub (n64, i)
                in
                  if not (Real.isFinite aVal) orelse not (Real.isFinite nVal) then
                    (allOkRef := false;
                     maxAbsRef := Real.posInf;
                     maxRelRef := Real.posInf)
                  else
                    let
                      val absE = Real.abs (aVal - nVal)
                      val relE = absE / Real.max (1.0e~12, Real.abs nVal)
                      val tol = atol + rtol * Real.abs nVal
                    in
                      if absE > !maxAbsRef then maxAbsRef := absE else ();
                      if relE > !maxRelRef then maxRelRef := relE else ();
                      if absE > tol then allOkRef := false else ()
                    end;
                  loop (i + 1)
                end
          in
            loop 0
          end

      val () = ListPair.app comparePair (analytic, numeric)
    in
      {ok = !allOkRef,
       maxAbsErr = !maxAbsRef,
       maxRelErr = !maxRelRef,
       analytic = analytic,
       numeric = numeric}
    end

  fun checkRealLossExn (opts : opts) (f : 'a A.var list -> 'b A.var) (xs : 'a Tensor.t list) : unit =
    let
      val res = checkRealLoss opts f xs
    in
      if #ok res then ()
      else
        AutogradError.fail (AutogradError.GradCheckFailed,
          "GradCheck.checkRealLoss failed: maxAbsErr=" ^ Real.toString (#maxAbsErr res)
          ^ ", maxRelErr=" ^ Real.toString (#maxRelErr res))
    end

  fun checkRealLossSecondOrder (opts : opts) (f : 'a A.var -> 'b A.var) (x : 'a Tensor.t)
    : {ok : bool, maxAbsErr : real, maxRelErr : real} =
    let
      val dt = Tensor.dtype x
      val id = D.id dt
      val () =
        if id = D.F64 orelse id = D.C128 orelse id = D.C64 then ()
        else AutogradError.fail (AutogradError.UnsupportedDtype,
               "checkRealLossSecondOrder: expected float64, complex128, or complex64 tensor")
      val () =
        if #eps opts <= 0.0 orelse not (Real.isFinite (#eps opts)) then
          AutogradError.fail (AutogradError.InvalidArgument,
            "checkRealLossSecondOrder: eps must be positive and finite")
        else ()
      val eps = #eps opts
      val rtol = #rtol opts
      val atol = #atol opts
      val shp = Tensor.shape x
      val n = Tensor.size x
      val yCheck = A.noGrad (fn () => A.primal (f (A.const x)))
      val () =
        if Tensor.size yCheck <> 1 then
          AutogradError.fail (AutogradError.NotScalarLoss,
            "checkRealLossSecondOrder: expected scalar output of size 1, got size "
            ^ Int.toString (Tensor.size yCheck))
        else ()
      val () =
        if D.isFloat (Tensor.dtypeId yCheck) then ()
        else
          AutogradError.fail (AutogradError.UnsupportedDtype,
            "checkRealLossSecondOrder: expected real floating-point loss, got "
            ^ D.name (Tensor.dtype yCheck))
    in
      if D.isFloat id then
        let
          val hAnalytic = A.hessian f x
          val hAnalyticFlat = Tensor.toRealVector (Tensor.reshape (Tensor.cast D.f64 hAnalytic, [n * n]))
          val baseV = Tensor.toRealVector (Tensor.cast D.f64 x)
          fun evalF (v : RealVector.vector) : real =
            scalarToReal (A.noGrad (fn () => A.primal (f (A.const (Tensor.cast dt (Tensor.fromRealVector (shp, v)))))))
          val f0 = evalF baseV
          fun perturb2 (i : int, di : real, j : int, dj : real) : real =
            evalF (RealVector.tabulate (n, fn k =>
              RealVector.sub (baseV, k)
              + (if k = i then di else 0.0)
              + (if k = j then dj else 0.0)))
          val maxAbsRef = ref 0.0
          val maxRelRef = ref 0.0
          val okRef = ref true
          fun checkIJ (i : int, j : int) : unit =
            let
              val aVal = RealVector.sub (hAnalyticFlat, i * n + j)
              val nVal =
                if i = j then
                  (perturb2 (i, eps, i, 0.0) - 2.0 * f0 + perturb2 (i, ~eps, i, 0.0)) / (eps * eps)
                else
                  (perturb2 (i, eps, j, eps) - perturb2 (i, eps, j, ~eps)
                   - perturb2 (i, ~eps, j, eps) + perturb2 (i, ~eps, j, ~eps)) / (4.0 * eps * eps)
            in
              if not (Real.isFinite aVal) orelse not (Real.isFinite nVal) then
                (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
              else
                let
                  val absE = Real.abs (aVal - nVal)
                  val relE = absE / Real.max (1.0e~12, Real.abs nVal)
                  val tol = atol + rtol * Real.abs nVal
                in
                  if absE > !maxAbsRef then maxAbsRef := absE else ();
                  if relE > !maxRelRef then maxRelRef := relE else ();
                  if absE > tol then okRef := false else ()
                end
            end
          fun loopI i =
            if i >= n then ()
            else (let fun loopJ j = if j >= n then () else (checkIJ (i, j); loopJ (j + 1)) in loopJ 0 end; loopI (i + 1))
          val () = loopI 0
          val () =
            if n > 0 then
              let
                val probe = Tensor.cast dt (Tensor.fromRealVector (shp,
                  RealVector.tabulate (n, fn i => Real.fromInt ((i mod 5) + 1) * 0.25)))
                val hv = Tensor.toRealVector (Tensor.cast D.f64 (A.hvp f (x, probe)))
                val h2 = Tensor.reshape (Tensor.cast D.f64 hAnalytic, [n, n])
                val expected = Tensor.toRealVector (Blas.mv (h2, Tensor.reshape (Tensor.cast D.f64 probe, [n])))
                fun chk k =
                  if k >= n then ()
                  else
                    let
                      val eVal = RealVector.sub (expected, k)
                      val d = Real.abs (RealVector.sub (hv, k) - eVal)
                      val tol = atol + rtol * Real.abs eVal
                    in
                      if not (Real.isFinite d) then
                        (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
                      else
                        let val relE = d / Real.max (1.0e~12, Real.abs eVal)
                        in
                          if d > !maxAbsRef then maxAbsRef := d else ();
                          if relE > !maxRelRef then maxRelRef := relE else ();
                          if d > tol then okRef := false else ()
                        end;
                      chk (k + 1)
                    end
              in chk 0 end
            else ()
        in
          {ok = !okRef, maxAbsErr = !maxAbsRef, maxRelErr = !maxRelRef}
        end
      else
        (* Complex C128 / C64 second-order verification via HVP & Hessian consistency *)
        let
          val baseV = Tensor.toComplex128RealVector (Tensor.cast D.c128 x)
          val m = 2 * n
          val probeV = RealVector.tabulate (m, fn k =>
            let
              val elemIdx = k div 2
              val isIm = k mod 2 = 1
            in
              if isIm then Real.fromInt ((elemIdx mod 3) + 1) * ~0.2
              else Real.fromInt ((elemIdx mod 5) + 1) * 0.25
            end)
          val probeT = Tensor.cast dt (Tensor.fromComplex128RealVector (shp, probeV))
          val hvAnalytic = Tensor.toComplex128RealVector (Tensor.cast D.c128 (A.hvp f (x, probeT)))
          fun evalC (v : RealVector.vector) : real =
            scalarToReal (A.noGrad (fn () =>
              A.primal (f (A.const (Tensor.cast dt (Tensor.fromComplex128RealVector (shp, v)))))))
          fun evalMixed (compIdx : int, s : real, t : real) : real =
            evalC (RealVector.tabulate (m, fn k =>
              RealVector.sub (baseV, k)
              + (if k = compIdx then s else 0.0)
              + t * RealVector.sub (probeV, k)))
          val maxAbsRef = ref 0.0
          val maxRelRef = ref 0.0
          val okRef = ref true
          fun chkElem i =
            if i >= n then ()
            else
              let
                val aRe = RealVector.sub (hvAnalytic, 2 * i)
                val aIm = RealVector.sub (hvAnalytic, 2 * i + 1)
                val nRe = (evalMixed (2 * i, eps, eps) - evalMixed (2 * i, eps, ~eps)
                           - evalMixed (2 * i, ~eps, eps) + evalMixed (2 * i, ~eps, ~eps)) / (4.0 * eps * eps)
                val nIm = (evalMixed (2 * i + 1, eps, eps) - evalMixed (2 * i + 1, eps, ~eps)
                           - evalMixed (2 * i + 1, ~eps, eps) + evalMixed (2 * i + 1, ~eps, ~eps)) / (4.0 * eps * eps)
              in
                if not (Real.isFinite aRe) orelse not (Real.isFinite aIm)
                   orelse not (Real.isFinite nRe) orelse not (Real.isFinite nIm) then
                  (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
                else
                  let
                    val absE = cHypot (aRe - nRe, aIm - nIm)
                    val nMag = cHypot (nRe, nIm)
                    val relE = absE / Real.max (1.0e~12, nMag)
                    val tol = atol + rtol * nMag
                  in
                    if absE > !maxAbsRef then maxAbsRef := absE else ();
                    if relE > !maxRelRef then maxRelRef := relE else ();
                    if absE > tol then okRef := false else ()
                  end;
                chkElem (i + 1)
              end
          val () = chkElem 0

          (* Verify Hessian rows match HVP with unit real basis vectors e_j *)
          val () =
            if n > 0 then
              let
                val hess = Tensor.reshape (Tensor.cast D.c128 (A.hessian f x), [n, n])
                val hessV = Tensor.toComplex128RealVector hess
                fun chkRow j =
                  if j >= n then ()
                  else
                    let
                      val ejV = RealVector.tabulate (m, fn k => if k = 2 * j then 1.0 else 0.0)
                      val ejT = Tensor.cast dt (Tensor.fromComplex128RealVector (shp, ejV))
                      val hvRow = Tensor.toComplex128RealVector (Tensor.cast D.c128 (A.hvp f (x, ejT)))
                      fun chkCol c =
                        if c >= n then ()
                        else
                          let
                            val hr = RealVector.sub (hessV, 2 * (j * n + c))
                            val hi = RealVector.sub (hessV, 2 * (j * n + c) + 1)
                            val vr = RealVector.sub (hvRow, 2 * c)
                            val vi = RealVector.sub (hvRow, 2 * c + 1)
                            val vMag = cHypot (vr, vi)
                            val d = cHypot (hr - vr, hi - vi)
                            val tol = atol + rtol * vMag
                          in
                            if not (Real.isFinite d) then
                              (okRef := false; maxAbsRef := Real.posInf; maxRelRef := Real.posInf)
                            else
                              let val relE = d / Real.max (1.0e~12, vMag)
                              in
                                if d > !maxAbsRef then maxAbsRef := d else ();
                                if relE > !maxRelRef then maxRelRef := relE else ();
                                if d > tol then okRef := false else ()
                              end;
                            chkCol (c + 1)
                          end
                    in
                      chkCol 0;
                      chkRow (j + 1)
                    end
              in
                chkRow 0
              end
            else ()
        in
          {ok = !okRef, maxAbsErr = !maxAbsRef, maxRelErr = !maxRelRef}
        end
    end
end
