(* Central finite-difference gradient and Hessian verification utilities for
   `'a Autograd.var` functions across `F64`, `F32`, `F16`, and `BF16`.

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
                    val vp = Vector.tabulate (n, fn j =>
                      if j = i then realToElem dt (xi + eps) else Vector.sub (baseVec, j))
                    val vm = Vector.tabulate (n, fn j =>
                      if j = i then realToElem dt (xi - eps) else Vector.sub (baseVec, j))
                    val fp = evalScalar (Tensor.fromVector dt (shp, vp))
                    val fm = evalScalar (Tensor.fromVector dt (shp, vm))
                  in
                    Array.update (numArr, i, realToElem dt ((fp - fm) / (2.0 * eps)));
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
                  val d = Real.abs (RealVector.sub (hv, k) - RealVector.sub (expected, k))
                  val tol = atol + rtol * Real.abs (RealVector.sub (expected, k))
                in
                  if not (Real.isFinite d) orelse d > tol then okRef := false else ();
                  chk (k + 1)
                end
          in
            chk 0
          end
        else ()
    in
      {ok = !okRef, maxAbsErr = !maxAbsRef, maxRelErr = !maxRelRef}
    end
end
