(* Sparse symmetric/Hermitian eigensolvers (`eigsh` Thick-Restart Lanczos and
   `lobpcg`), general non-symmetric Krylov-Schur eigensolver (`eigs`), and
   sparse SVD (`svds` Thick-Restart Golub-Kahan-Lanczos and `svdsRandomized`).

   Implements: SPARSE_EIGEN *)
structure SparseEigen :> SPARSE_EIGEN =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure B = SparseBackend
  structure M = SparseMat
  structure DS = DynSparse
  structure LO = LinearOp
  structure SC = SparseChol
  structure SD = SparseDirect
  structure SL = SparseLu
  structure SLD = SparseLdlt
  structure SK = SparseKrylov
  structure O = SparseOrder
  structure S = SparseStorage

  datatype which_sym = LargestMag | SmallestMag | LargestAlg | SmallestAlg | BothEnds
  datatype which_gen = LM | SM | LR | SR | LI | SI
  datatype gen_mode = ModeRegular | ModeShiftInvert of real | ModeBuckling of real | ModeCayley of real
  datatype svd_which = SvdLargest | SvdSmallest

  type eigsh_options = {
    k : int,
    which : which_sym,
    tol : real,
    maxIter : int,
    ncv : int option,
    mode : gen_mode,
    seed : Word64.word
  }

  type lobpcg_options = {
    k : int,
    largest : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  type eigs_options = {
    k : int,
    which : which_gen,
    tol : real,
    maxIter : int,
    ncv : int option,
    sigma : D.complex128 option,
    seed : Word64.word
  }

  type svds_options = {
    k : int,
    which : svd_which,
    tol : real,
    maxIter : int,
    ncv : int option,
    seed : Word64.word
  }

  type 'a eigsh_result = {
    values : T.f64,
    vectors : 'a T.t,
    residuals : T.f64,
    iterations : int,
    nconv : int,
    converged : bool
  }

  type 'a eigs_result = {
    values : T.c128,
    vectors : T.c128,
    residuals : T.f64,
    iterations : int,
    nconv : int,
    converged : bool
  }

  type 'a svds_result = {
    u : 'a T.t,
    s : T.f64,
    vh : 'a T.t,
    residuals : T.f64,
    iterations : int,
    nconv : int,
    converged : bool
  }

  val defaultEigshOptions : eigsh_options = {
    k = 6,
    which = LargestMag,
    tol = 1.0e~8,
    maxIter = 1000,
    ncv = NONE,
    mode = ModeRegular,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  val defaultLobpcgOptions : lobpcg_options = {
    k = 6,
    largest = true,
    tol = 1.0e~8,
    maxIter = 200,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  val defaultEigsOptions : eigs_options = {
    k = 6,
    which = LM,
    tol = 1.0e~8,
    maxIter = 1000,
    ncv = NONE,
    sigma = NONE,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  val defaultSvdsOptions : svds_options = {
    k = 6,
    which = SvdLargest,
    tol = 1.0e~8,
    maxIter = 1000,
    ncv = NONE,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  (* ---- Common Validation & Numeric Conversion Utilities ---- *)

  fun checkSupportedDtype (dt : 'a D.dtype, who : string) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail (E.InvalidDtype,
             (who ^ " supports F64, F32, C128, C64; got " ^ D.name dt))

  fun checkFiniteRealVec (rv : RealVector.vector, who : string) : unit =
    let
      val len = RealVector.length rv
      fun lp i =
        if i >= len then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else E.fail (E.NonFiniteInput, (who ^ ": non-finite value in matrix or vector"))
    in lp 0 end

  fun checkFiniteSparse (a : 'a M.t, who : string) : unit =
    let
      val dt = M.dtype a
      val nnz = M.nnz a
    in
      if nnz = 0 then ()
      else
        case DS.pack a of
          DS.F64 mf => checkFiniteRealVec (M.valuesReal mf, who)
        | DS.F32 _ =>
            let val t = T.fromVector dt ([nnz], M.values a)
            in
              if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
            end
        | DS.C128 _ =>
            let val t = T.fromVector dt ([nnz], M.values a)
            in
              if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
            end
        | DS.C64 _ =>
            let val t = T.fromVector dt ([nnz], M.values a)
            in
              if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
            end
        | _ => E.fail (E.InvalidDtype, (who ^ ": unsupported dtype " ^ D.name dt))
    end

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
    else E.fail (E.NonFiniteInput, (who ^ ": non-finite value (NaN or Inf)"))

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

  fun randReal (rng : Random.gen ref) : real =
    let
      val (u, g') = Random.real (!rng)
      val () = rng := g'
    in
      2.0 * u - 1.0
    end

  fun toComputeMat (isCpx : bool, a : 'a M.t) : M.f64 option * M.c128 option =
    if not isCpx then
      case DS.pack a of
        DS.F64 mf => (SOME mf, NONE)
      | _ => (SOME (M.cast D.f64 a), NONE)
    else
      case DS.pack a of
        DS.C128 mc => (NONE, SOME mc)
      | _ => (NONE, SOME (M.cast D.c128 a))

  fun opToF64 (op1 : 'a LO.t) : real LO.t =
    let
      val dt = LO.dtype op1
    in
      case D.id dt of
        D.F64 =>
          LO.fromFn D.f64 {
            shape = LO.shape op1,
            matvec = fn x =>
              let val y = LO.matvec (op1, DT.unpackExn dt (DT.F64 x))
              in DT.unpackExn D.f64 (DT.pack y) end,
            rmatvec = SOME (fn y =>
              let val x = LO.rmatvec (op1, DT.unpackExn dt (DT.F64 y))
              in DT.unpackExn D.f64 (DT.pack x) end),
            matmat = NONE,
            rmatmat = NONE
          }
      | _ =>
          LO.fromFn D.f64 {
            shape = LO.shape op1,
            matvec = fn x =>
              let val y = LO.matvec (op1, T.cast dt x)
              in DT.unpackExn D.f64 (DT.pack (T.cast D.f64 y)) end,
            rmatvec = SOME (fn y =>
              let val x = LO.rmatvec (op1, T.cast dt y)
              in DT.unpackExn D.f64 (DT.pack (T.cast D.f64 x)) end),
            matmat = NONE,
            rmatmat = NONE
          }
    end

  fun opToC128 (op1 : 'a LO.t) : D.complex128 LO.t =
    let
      val dt = LO.dtype op1
    in
      case D.id dt of
        D.C128 =>
          LO.fromFn D.c128 {
            shape = LO.shape op1,
            matvec = fn x =>
              let val y = LO.matvec (op1, DT.unpackExn dt (DT.C128 x))
              in DT.unpackExn D.c128 (DT.pack y) end,
            rmatvec = SOME (fn y =>
              let val x = LO.rmatvec (op1, DT.unpackExn dt (DT.C128 y))
              in DT.unpackExn D.c128 (DT.pack x) end),
            matmat = NONE,
            rmatmat = NONE
          }
      | _ =>
          LO.fromFn D.c128 {
            shape = LO.shape op1,
            matvec = fn x =>
              let val y = LO.matvec (op1, T.cast dt x)
              in DT.unpackExn D.c128 (DT.pack (T.cast D.c128 y)) end,
            rmatvec = SOME (fn y =>
              let val x = LO.rmatvec (op1, T.cast dt y)
              in DT.unpackExn D.c128 (DT.pack (T.cast D.c128 x)) end),
            matmat = NONE,
            rmatmat = NONE
          }
    end

  fun castOutVecs (dt : 'a D.dtype, isCpx : bool, n : int, k : int, mat64 : T.f64 option, mat128 : T.c128 option) : 'a T.t =
    if not isCpx then
      let val m64 = valOf mat64
      in
        case D.id dt of
          D.F64 => DT.unpackExn dt (DT.F64 m64)
        | _ => T.cast dt m64
      end
    else
      let val m128 = valOf mat128
      in
        case D.id dt of
          D.C128 => DT.unpackExn dt (DT.C128 m128)
        | _ => T.cast dt m128
      end

  fun arrToTen1D (isCpx : bool, n : int, arr : RealArray.array) : T.f64 option * T.c128 option =
    if not isCpx then (SOME (T.fromRealVector ([n], RealArray.vector arr)), NONE)
    else
      (NONE, SOME (T.fromVector D.c128 ([n], Vector.tabulate (n, fn i =>
        {re = RealArray.sub (arr, 2 * i), im = RealArray.sub (arr, 2 * i + 1)}))))

  fun ten1DToArr (isCpx : bool, n : int, t64Opt : T.f64 option, t128Opt : T.c128 option) : RealArray.array =
    if not isCpx then
      let
        val tf = valOf t64Opt
        val () = checkFiniteTensor (tf, "SparseEigen")
        val rv = T.toRealVector (T.contiguous tf)
        val arr = RealArray.array (n, 0.0)
      in
        RealArray.copyVec {src = rv, dst = arr, di = 0};
        arr
      end
    else
      let
        val tc = valOf t128Opt
        val () = checkFiniteTensor (tc, "SparseEigen")
        val cv = T.toVector (T.contiguous tc)
        val arr = RealArray.array (2 * n, 0.0)
        fun cp i =
          if i >= n then ()
          else let val {re, im} = Vector.sub (cv, i)
               in RealArray.update (arr, 2 * i, re); RealArray.update (arr, 2 * i + 1, im); cp (i + 1) end
        val () = cp 0
      in
        arr
      end

  fun vLen (isCpx : bool, n : int) = if isCpx then 2 * n else n
  fun vZeros (isCpx : bool, n : int) = RealArray.array (vLen (isCpx, n), 0.0)
  fun vClone (a : RealArray.array, len : int) =
    let val d = RealArray.array (len, 0.0)
        fun cp i = if i >= len then () else (RealArray.update (d, i, RealArray.sub (a, i)); cp (i + 1))
    in cp 0; d end

  fun vNorm2 (arr : RealArray.array, len : int) : real =
    let
      fun findMx (i, mx) = if i >= len then mx else findMx (i + 1, Real.max (mx, Real.abs (RealArray.sub (arr, i))))
      val mx = findMx (0, 0.0)
    in
      if not (Real.isFinite mx) then mx
      else if Real.== (mx, 0.0) then 0.0
      else
        let
          fun sq (i, acc) =
            if i >= len then acc else let val t = RealArray.sub (arr, i) / mx in sq (i + 1, acc + t * t) end
        in mx * Math.sqrt (sq (0, 0.0)) end
    end

  fun vDotC (isCpx : bool, n : int, x : RealArray.array, y : RealArray.array) : real * real =
    if not isCpx then
      let fun lp (i, acc) = if i >= n then (acc, 0.0) else lp (i + 1, acc + RealArray.sub (x, i) * RealArray.sub (y, i))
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
            in lp (i + 1, ar + xr * yr + xi * yi, ai + xr * yi - xi * yr) end
      in lp (0, 0.0, 0.0) end

  fun vAxpyC (isCpx : bool, n : int, ar : real, ai : real, x : RealArray.array, y : RealArray.array) : unit =
    if not isCpx then
      let fun lp i = if i >= n then () else (RealArray.update (y, i, RealArray.sub (y, i) + ar * RealArray.sub (x, i)); lp (i + 1))
      in lp 0 end
    else
      let
        fun lp i =
          if i >= n then ()
          else
            let val xr = RealArray.sub (x, 2 * i); val xi = RealArray.sub (x, 2 * i + 1)
            in
              RealArray.update (y, 2 * i, RealArray.sub (y, 2 * i) + (ar * xr - ai * xi));
              RealArray.update (y, 2 * i + 1, RealArray.sub (y, 2 * i + 1) + (ar * xi + ai * xr));
              lp (i + 1)
            end
      in lp 0 end

  fun vScaleC (isCpx : bool, n : int, ar : real, ai : real, x : RealArray.array) : unit =
    if not isCpx then
      let fun lp i = if i >= n then () else (RealArray.update (x, i, ar * RealArray.sub (x, i)); lp (i + 1))
      in lp 0 end
    else
      let
        fun lp i =
          if i >= n then ()
          else
            let val xr = RealArray.sub (x, 2 * i); val xi = RealArray.sub (x, 2 * i + 1)
            in
              RealArray.update (x, 2 * i, ar * xr - ai * xi);
              RealArray.update (x, 2 * i + 1, ar * xi + ai * xr);
              lp (i + 1)
            end
      in lp 0 end

  fun sortIndicesBy (cmp : int * int -> bool) (m : int) : int list =
    let
      val arr = Array.tabulate (m, fn i => i)
      val () = ArraySort.sort (fn (a, b) =>
        if cmp (a, b) then LESS
        else if cmp (b, a) then GREATER
        else EQUAL) arr
    in
      Array.foldr (op ::) [] arr
    end

  (* ---- 1. eigsh / eigshOp (Thick-Restart Lanczos) ---- *)

  fun symOrderIndices (which : which_sym, vals : RealVector.vector, k : int, m : int) : int list =
    let
      fun asc (i, j) = RealVector.sub (vals, i) < RealVector.sub (vals, j)
      fun desc (i, j) = RealVector.sub (vals, i) > RealVector.sub (vals, j)
      fun magDesc (i, j) = Real.abs (RealVector.sub (vals, i)) > Real.abs (RealVector.sub (vals, j))
      fun magAsc (i, j) = Real.abs (RealVector.sub (vals, i)) < Real.abs (RealVector.sub (vals, j))
    in
      case which of
        LargestMag => List.take (sortIndicesBy magDesc m, k)
      | SmallestMag => List.take (sortIndicesBy magAsc m, k)
      | LargestAlg => List.take (sortIndicesBy desc m, k)
      | SmallestAlg => List.take (sortIndicesBy asc m, k)
      | BothEnds =>
          let
            val sortedAsc = Array.fromList (sortIndicesBy asc m)
            fun pick (lo, hi, takeHi, acc) =
              if List.length acc >= k orelse lo > hi then List.rev acc
              else if takeHi then pick (lo, hi - 1, false, Array.sub (sortedAsc, hi) :: acc)
              else pick (lo + 1, hi, true, Array.sub (sortedAsc, lo) :: acc)
          in
            pick (0, m - 1, true, [])
          end
    end

  fun trlanCore (dt : 'a D.dtype, isCpx : bool, n : int, opts : eigsh_options,
                 applyA : RealArray.array -> RealArray.array,
                 applyMOpt : (RealArray.array -> RealArray.array) option,
                 applyBResOpt : (RealArray.array -> RealArray.array) option,
                 applyTOp : RealArray.array -> RealArray.array,
                 mapMuToLambda : real -> real,
                 whichOnMu : which_sym) : 'a eigsh_result =
    let
      val k = #k opts
      val tol = #tol opts
      val maxIter = #maxIter opts
      val m =
        case #ncv opts of
          SOME c => c
        | NONE => Int.min (n, Int.max (2 * k + 1, 20))
      val _ = S.validateDenseBytes L.default D.f64 (m, m)
      val _ = S.validateDenseBytes L.default dt (n, m)
      val len = vLen (isCpx, n)
      val rng = ref (Random.fromSeed (if #seed opts = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else #seed opts))

      fun bDot (x : RealArray.array, y : RealArray.array) : real * real =
        case applyMOpt of
          NONE => vDotC (isCpx, n, x, y)
        | SOME appM => vDotC (isCpx, n, x, appM y)

      fun bNorm (x : RealArray.array) : real =
        case applyMOpt of
          NONE =>
            let val (d, _) = vDotC (isCpx, n, x, x)
            in
              if not (Real.isFinite d) then
                E.fail (E.NonFiniteInput, "SparseEigen.eigsh: non-finite inner product")
              else if d <= 0.0 then 0.0
              else Math.sqrt d
            end
        | SOME appM =>
            let
              val mx = appM x
              val (d, _) = vDotC (isCpx, n, x, mx)
              val nx = vNorm2 (x, len)
              val nmx = vNorm2 (mx, len)
            in
              if not (Real.isFinite d) then
                E.fail (E.NonFiniteInput, "SparseEigen.eigsh: non-finite inner product x^H B x")
              else if d < ~(1.0e~12) * nx * nmx then
                E.fail (E.NotPositiveDefinite, "SparseEigen.eigsh: mass matrix B is not positive definite")
              else if d <= 0.0 then 0.0
              else Math.sqrt d
            end

      fun randUnitB () : RealArray.array =
        let
          val v = vZeros (isCpx, n)
          fun fill i =
            if i >= len then ()
            else (RealArray.update (v, i, randReal rng); fill (i + 1))
          val () = fill 0
          val nrm = bNorm v
        in
          if nrm > 1.0e~300 then (vScaleC (isCpx, n, 1.0 / nrm, 0.0, v); v)
          else (RealArray.update (v, 0, 1.0); v)
        end

      val qBasis = Array.tabulate (m + 1, fn _ => vZeros (isCpx, 0))
      val () = Array.update (qBasis, 0, randUnitB ())

      fun orthoAgainst (jMax : int, w : RealArray.array) : unit =
        let
          fun pass () =
            let
              fun lp i =
                if i >= jMax then ()
                else
                  let
                    val qi = Array.sub (qBasis, i)
                    val (dr, di) = bDot (qi, w)
                  in
                    vAxpyC (isCpx, n, ~dr, ~di, qi, w);
                    lp (i + 1)
                  end
            in lp 0 end
        in
          pass ();
          pass ()
        end

      fun randOrthNew (jMax : int) : RealArray.array =
        let
          fun tryDraw attempt =
            let
              val v = randUnitB ()
              val () = orthoAgainst (jMax, v)
              val nrm = bNorm v
            in
              if nrm > 1.0e~12 then (vScaleC (isCpx, n, 1.0 / nrm, 0.0, v); v)
              else if attempt < 8 then tryDraw (attempt + 1)
              else v
            end
        in
          tryDraw 0
        end

      (* Thick-restart Lanczos loop *)
      val ritzVals = RealArray.array (m, 0.0)
      val ritzCoupling = RealArray.array (m, 0.0)
      val hMat = RealArray.array (m * m, 0.0)

      fun fillFromLanczos (startIdx : int) : real =
        let
          fun step j =
            if j >= m then
              (* Final residual norm is beta_{m-1}, computed at j = m-1 *)
              0.0
            else
              let
                val qj = Array.sub (qBasis, j)
                val w = applyTOp qj
                val wNorm0 = bNorm w
                val () =
                  if j = startIdx andalso startIdx > 0 then
                    let
                      fun subKeep i =
                        if i >= startIdx then ()
                        else
                          let val si = RealArray.sub (ritzCoupling, i)
                          in vAxpyC (isCpx, n, ~si, 0.0, Array.sub (qBasis, i), w); subKeep (i + 1) end
                    in subKeep 0 end
                  else if j > startIdx then
                    let val betaPrev = RealArray.sub (hMat, j * m + (j - 1))
                    in vAxpyC (isCpx, n, ~betaPrev, 0.0, Array.sub (qBasis, j - 1), w) end
                  else ()
                val (alphaR, _) = bDot (qj, w)
                val () = RealArray.update (hMat, j * m + j, alphaR)
                val () = vAxpyC (isCpx, n, ~alphaR, 0.0, qj, w)
                val () = orthoAgainst (j + 1, w)
                val beta = bNorm w
                val isBreak = beta <= 1.0e~13 * wNorm0 orelse beta <= 1.0e~300
              in
                if j + 1 < m then
                  (if isBreak then
                     (RealArray.update (hMat, (j + 1) * m + j, 0.0);
                      RealArray.update (hMat, j * m + (j + 1), 0.0);
                      Array.update (qBasis, j + 1, randOrthNew (j + 1)))
                   else
                     let val qNext = vClone (w, len)
                     in
                       RealArray.update (hMat, (j + 1) * m + j, beta);
                       RealArray.update (hMat, j * m + (j + 1), beta);
                       vScaleC (isCpx, n, 1.0 / beta, 0.0, qNext);
                       Array.update (qBasis, j + 1, qNext)
                     end;
                   step (j + 1))
                else
                  (if isBreak then
                     (Array.update (qBasis, m, vZeros (isCpx, n)); 0.0)
                   else
                     let val qLast = vClone (w, len)
                     in
                       vScaleC (isCpx, n, 1.0 / beta, 0.0, qLast);
                       Array.update (qBasis, m, qLast);
                       beta
                     end)
              end
        in
          step startIdx
        end

      fun buildArrowhead (p : int) : unit =
        let
          fun zeroAll idx = if idx >= m * m then () else (RealArray.update (hMat, idx, 0.0); zeroAll (idx + 1))
          val () = zeroAll 0
          fun fillP i =
            if i >= p then ()
            else
              let val si = RealArray.sub (ritzCoupling, i)
              in
                RealArray.update (hMat, i * m + i, RealArray.sub (ritzVals, i));
                RealArray.update (hMat, i * m + p, si);
                RealArray.update (hMat, p * m + i, si);
                fillP (i + 1)
              end
        in
          fillP 0
        end

      val pKeep = Int.min (m - 1, Int.max (k + 2, m div 2))

      fun finalizeResult (cycles : int, selIdxs : int list, evalsV : RealVector.vector,
                          evecArr : RealVector.vector) : 'a eigsh_result =
        let
          (* selIdxs has length k; lift eigenvectors V_k = Q_m * Y[:, sel] and compute true residuals *)
          val kEff = List.length selIdxs
          val selVec = Vector.fromList selIdxs
          val eigCols = Array.tabulate (kEff, fn j =>
            let
              val col = Vector.sub (selVec, j)
              val v = vZeros (isCpx, n)
              fun acc i =
                if i >= m then ()
                else
                  let val y = RealVector.sub (evecArr, i * m + col)
                  in vAxpyC (isCpx, n, y, 0.0, Array.sub (qBasis, i), v); acc (i + 1) end
              val () = acc 0
              val nrm = vNorm2 (v, len)
            in
              if nrm > 1.0e~300 then vScaleC (isCpx, n, 1.0 / nrm, 0.0, v) else ();
              v
            end)
          val rawLambdas = RealVector.tabulate (kEff, fn j =>
            mapMuToLambda (RealVector.sub (evalsV, Vector.sub (selVec, j))))
          (* Sort final results cleanly according to #which opts *)
          val finalOrder = Vector.fromList (symOrderIndices (#which opts, rawLambdas, kEff, kEff))
          val outVals = RealArray.array (kEff, 0.0)
          val outRes = RealArray.array (kEff, 0.0)
          val nconv = ref 0
          val outMatArr = RealArray.array (vLen (isCpx, n * kEff), 0.0)

          fun emit j =
            if j >= kEff then ()
            else
              let
                val idx = Vector.sub (finalOrder, j)
                val lam = RealVector.sub (rawLambdas, idx)
                val vec = Array.sub (eigCols, idx)
                val av = applyA vec
                val bv = case applyBResOpt of NONE => vec | SOME fB => fB vec
                val () = vAxpyC (isCpx, n, ~lam, 0.0, bv, av)
                val rn = vNorm2 (av, len)
                val () = RealArray.update (outVals, j, lam)
                val () = RealArray.update (outRes, j, rn)
                val () =
                  if rn <= tol * Real.max (1.0, Real.abs lam) then nconv := !nconv + 1 else ()
                fun cp i =
                  if i >= n then ()
                  else
                    (if not isCpx then
                       RealArray.update (outMatArr, i * kEff + j, RealArray.sub (vec, i))
                     else
                       (RealArray.update (outMatArr, 2 * (i * kEff + j), RealArray.sub (vec, 2 * i));
                        RealArray.update (outMatArr, 2 * (i * kEff + j) + 1, RealArray.sub (vec, 2 * i + 1)));
                     cp (i + 1))
              in
                cp 0;
                emit (j + 1)
              end
          val () = emit 0
          val vecsTen =
            if not isCpx then
              castOutVecs (dt, false, n, kEff,
                SOME (T.fromRealVector ([n, kEff], RealArray.vector outMatArr)), NONE)
            else
              let
                val cv = Vector.tabulate (n * kEff, fn p =>
                  {re = RealArray.sub (outMatArr, 2 * p), im = RealArray.sub (outMatArr, 2 * p + 1)})
              in
                castOutVecs (dt, true, n, kEff, NONE, SOME (T.fromVector D.c128 ([n, kEff], cv)))
              end
        in
          {
            values = T.fromRealVector ([kEff], RealArray.vector outVals),
            vectors = vecsTen,
            residuals = T.fromRealVector ([kEff], RealArray.vector outRes),
            iterations = cycles,
            nconv = !nconv,
            converged = (!nconv >= kEff)
          }
        end

      fun cycle (iter : int, startIdx : int) : 'a eigsh_result =
        let
          val betaM = fillFromLanczos startIdx
          val hTen = T.fromRealVector ([m, m], RealArray.vector hMat)
          val {values = evalTen, vectors = evecTen} = Lapack.eigh {uplo = Lapack.Lower} hTen
          val evalsV = T.toRealVector (T.contiguous evalTen)
          val evecV = T.toRealVector (T.contiguous evecTen)
          val selK = symOrderIndices (whichOnMu, evalsV, k, m)
          (* Check Ritz residual estimates betaM * |Y[m-1, col]| *)
          val allEstConv = List.all (fn col =>
            let
              val mu = RealVector.sub (evalsV, col)
              val est = betaM * Real.abs (RealVector.sub (evecV, (m - 1) * m + col))
            in
              est <= tol * Real.max (1.0, Real.abs mu)
            end) selK
          val nextIter = iter + 1
        in
          if allEstConv orelse m = n orelse nextIter >= maxIter then
            let
              val res = finalizeResult (nextIter, selK, evalsV, evecV)
            in
              if #converged res orelse m = n orelse nextIter >= maxIter then res
              else
                (* Rare case: Ritz bound converged on transformed operator, true residual didn't -> restart *)
                let
                  val pSel = symOrderIndices (whichOnMu, evalsV, pKeep, m)
                  val newQ = Array.tabulate (pKeep, fn j =>
                    let
                      val col = List.nth (pSel, j)
                      val v = vZeros (isCpx, n)
                      fun acc i =
                        if i >= m then ()
                        else (vAxpyC (isCpx, n, RealVector.sub (evecV, i * m + col), 0.0, Array.sub (qBasis, i), v);
                              acc (i + 1))
                      val () = acc 0
                    in
                      RealArray.update (ritzVals, j, RealVector.sub (evalsV, col));
                      RealArray.update (ritzCoupling, j, betaM * RealVector.sub (evecV, (m - 1) * m + col));
                      v
                    end)
                  fun cpQ i =
                    if i >= pKeep then ()
                    else (Array.update (qBasis, i, Array.sub (newQ, i)); cpQ (i + 1))
                  val () = cpQ 0
                  val () =
                    if betaM <= 1.0e~13 then Array.update (qBasis, pKeep, randOrthNew pKeep)
                    else Array.update (qBasis, pKeep, Array.sub (qBasis, m))
                  val () = buildArrowhead pKeep
                in
                  cycle (nextIter, pKeep)
                end
            end
          else
            let
              val pSel = symOrderIndices (whichOnMu, evalsV, pKeep, m)
              val newQ = Array.tabulate (pKeep, fn j =>
                let
                  val col = List.nth (pSel, j)
                  val v = vZeros (isCpx, n)
                  fun acc i =
                    if i >= m then ()
                    else (vAxpyC (isCpx, n, RealVector.sub (evecV, i * m + col), 0.0, Array.sub (qBasis, i), v);
                          acc (i + 1))
                  val () = acc 0
                in
                  RealArray.update (ritzVals, j, RealVector.sub (evalsV, col));
                  RealArray.update (ritzCoupling, j, betaM * RealVector.sub (evecV, (m - 1) * m + col));
                  v
                end)
              fun cpQ i =
                if i >= pKeep then ()
                else (Array.update (qBasis, i, Array.sub (newQ, i)); cpQ (i + 1))
              val () = cpQ 0
              val () =
                if betaM <= 1.0e~13 then Array.update (qBasis, pKeep, randOrthNew pKeep)
                else Array.update (qBasis, pKeep, Array.sub (qBasis, m))
              val () = buildArrowhead pKeep
            in
              cycle (nextIter, pKeep)
            end
        end
    in
      cycle (0, 0)
    end

  fun validateEigshOpts (n : int, opts : eigsh_options, who : string) : unit =
    let
      val k = #k opts
    in
      if k < 1 orelse k > n then
        E.fail (E.InvalidOption,
          (who ^ ": k must satisfy 1 <= k <= n (" ^ Int.toString n ^ "), got " ^ Int.toString k))
      else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
        E.fail (E.InvalidOption, (who ^ ": tol must be finite and >= 0"))
      else if #maxIter opts < 1 then
        E.fail (E.InvalidOption, (who ^ ": maxIter must be >= 1"))
      else
        (case #ncv opts of
           NONE => ()
         | SOME c =>
             if (k < n andalso (c <= k orelse c > n)) orelse (k = n andalso c <> n) then
               E.fail (E.InvalidOption,
                 (who ^ ": ncv must satisfy k < ncv <= n (or ncv = n when k = n), got " ^ Int.toString c))
             else ());
      case #mode opts of
        ModeRegular => ()
      | ModeShiftInvert s =>
          if Real.isFinite s then () else E.fail (E.NonFiniteInput, (who ^ ": non-finite sigma"))
      | ModeBuckling s =>
          if Real.isFinite s then () else E.fail (E.NonFiniteInput, (who ^ ": non-finite sigma"))
      | ModeCayley s =>
          if Real.isFinite s then () else E.fail (E.NonFiniteInput, (who ^ ": non-finite sigma"))
    end

  fun whichSymToStr (w : which_sym) : string =
    case w of
      LargestMag => "LM"
    | SmallestMag => "SM"
    | LargestAlg => "LA"
    | SmallestAlg => "SA"
    | BothEnds => "BE"

  fun eigsh (opts : eigsh_options) {a : 'a M.t, b : 'a M.t option} : 'a eigsh_result =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.eigsh")
      val nr = M.rows a
      val nc = M.cols a
      val () =
        if nr <> nc then
          E.fail (E.NotSquare, ("SparseEigen.eigsh: expected square matrix A, got " ^ Int.toString nr ^ " x " ^ Int.toString nc))
        else ()
      val () = checkFiniteSparse (a, "SparseEigen.eigsh")
      val () =
        case b of
          NONE => ()
        | SOME bMat =>
            (S.checkSameDtype (dt, M.dtype bMat);
             if M.rows bMat <> nr orelse M.cols bMat <> nr then
               E.fail (E.DimensionMismatch, "SparseEigen.eigsh: B dimensions must match A")
             else checkFiniteSparse (bMat, "SparseEigen.eigsh"))
      val () = validateEigshOpts (nr, opts, "SparseEigen.eigsh")

      (* Check SparseBackend hook for F64 standard ModeRegular *)
      val bk = B.currentBackend ()
      val csr = M.toCsr a
      val hookRes =
        case (b, #mode opts, D.id dt) of
          (NONE, ModeRegular, D.F64) =>
            if #name bk <> "pure-sml" then
              let
                val nnz = M.nnz csr
                val flops = IntInf.* (IntInf.fromInt 2, IntInf.fromInt nnz)
              in
                if nnz >= #minNnz bk andalso IntInf.>= (flops, #minFlops bk) then
                  let
                    val csr64 = case DS.pack csr of DS.F64 mf => mf | _ => E.fail (E.InvalidDtype, "internal")
                    val desc : B.csr_f64_desc = {
                      nrows = nr, ncols = nc,
                      rowPtr = M.rowPtr csr64, colIdx = M.colIdx csr64, values = M.valuesReal csr64
                    }
                  in
                    #eigshF64 bk {mat = desc, k = #k opts, which = whichSymToStr (#which opts), tol = #tol opts}
                  end
                else NONE
              end
            else NONE
        | _ => NONE
    in
      case hookRes of
        SOME {values, vectors} =>
          let
            val k = #k opts
            val evalsTen = T.fromRealVector ([k], values)
            val resArr = RealArray.array (k, 0.0)
            val vecsTyped = castOutVecs (dt, false, nr, k, SOME vectors, NONE)
            val () =
              let
                fun chk j =
                  if j >= k then ()
                  else
                    let
                      val lam = RealVector.sub (values, j)
                      val v = T.slice (vectors, [T.All, T.Idx j])
                      val av = M.matVec (case DS.pack csr of DS.F64 mf => mf | _ => M.cast D.f64 csr, v)
                      val r = T.sub (av, T.mul (T.scalar D.f64 lam, v))
                      val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} r)
                    in
                      RealArray.update (resArr, j, rn);
                      chk (j + 1)
                    end
              in chk 0 end
          in
            {
              values = evalsTen,
              vectors = vecsTyped,
              residuals = T.fromRealVector ([k], RealArray.vector resArr),
              iterations = 1,
              nconv = k,
              converged = true
            }
          end
      | NONE =>
          let
            val (a64Opt, a128Opt) = toComputeMat (isCpx, csr)
            val (b64Opt, b128Opt) =
              case b of
                NONE => (NONE, NONE)
              | SOME bMat => toComputeMat (isCpx, M.toCsr bMat)

            (* Helper to apply sparse matrix in compute precision *)
            fun appMat64 (mat : M.f64) (arr : RealArray.array) : RealArray.array =
              let
                val rv = M.matVecReal (mat, RealArray.vector arr)
                val out = RealArray.array (nr, 0.0)
              in RealArray.copyVec {src = rv, dst = out, di = 0}; out end

            fun appMat128 (mat : M.c128) (arr : RealArray.array) : RealArray.array =
              let
                val t = valOf (#2 (arrToTen1D (true, nr, arr)))
              in ten1DToArr (true, nr, NONE, SOME (M.matVec (mat, t))) end

            (* Verify A is symmetric/Hermitian via SparseChol/SparseMat symmetry check *)
            val isSym =
              if not isCpx then M.isSymmetric {tol = 1.0e~7} (valOf a64Opt)
              else M.isHermitian {tol = 1.0e~7} (valOf a128Opt)
            val () =
              if not isSym then
                E.fail (if isCpx then E.NotHermitian else E.NotSymmetric,
                  "SparseEigen.eigsh: matrix A must be symmetric/Hermitian")
              else ()

            fun solveDir64 (fac : real SD.factor) (arr : RealArray.array) : RealArray.array =
              ten1DToArr (false, nr, SOME (SD.solveWith (fac, T.fromRealVector ([nr], RealArray.vector arr))), NONE)

            fun solveDir128 (fac : D.complex128 SD.factor) (arr : RealArray.array) : RealArray.array =
              ten1DToArr (true, nr, NONE, SOME (SD.solveWith (fac, valOf (#2 (arrToTen1D (true, nr, arr))))))

            val dirOpts = {
              method = SD.Auto, ordering = O.Amd, btf = true, equilibrate = true,
              pivTol = 0.1, refineSteps = 1, limits = L.default
            }

            val applyA =
              if not isCpx then appMat64 (valOf a64Opt)
              else appMat128 (valOf a128Opt)

            val applyBOpt =
              if not isCpx then Option.map appMat64 b64Opt
              else Option.map appMat128 b128Opt
          in
            case #mode opts of
              ModeRegular =>
                let
                  val applyTOp =
                    case b of
                      NONE => applyA
                    | SOME _ =>
                        if not isCpx then
                          let
                            val facB = SD.factorize {
                              method = SD.Chol, ordering = O.Amd, btf = false, equilibrate = false,
                              pivTol = 0.1, refineSteps = 1, limits = L.default
                            } (valOf b64Opt)
                          in fn v => solveDir64 facB (applyA v) end
                        else
                          let
                            val facB = SD.factorize {
                              method = SD.Chol, ordering = O.Amd, btf = false, equilibrate = false,
                              pivTol = 0.1, refineSteps = 1, limits = L.default
                            } (valOf b128Opt)
                          in fn v => solveDir128 facB (applyA v) end
                in
                  trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, fn mu => mu, #which opts)
                end
            | ModeShiftInvert sigma =>
                let
                  val muWhich = #which opts
                  val applyTOp =
                    if not isCpx then
                      let
                        val a64 = valOf a64Opt
                        val b64 = case b64Opt of SOME bm => bm | NONE => M.eye D.f64 nr
                        val shifted = M.axpby {alpha = 1.0, a = a64, beta = ~sigma, b = b64}
                        val fac = SD.factorize dirOpts shifted
                      in
                        case applyBOpt of
                          NONE => solveDir64 fac
                        | SOME fB => (fn v => solveDir64 fac (fB v))
                      end
                    else
                      let
                        val a128 = valOf a128Opt
                        val b128 = case b128Opt of SOME bm => bm | NONE => M.eye D.c128 nr
                        val shifted = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128, beta = {re = ~sigma, im = 0.0}, b = b128}
                        val fac = SD.factorize dirOpts shifted
                      in
                        case applyBOpt of
                          NONE => solveDir128 fac
                        | SOME fB => (fn v => solveDir128 fac (fB v))
                      end
                  fun mapL mu = if Real.abs mu > 1.0e~300 then sigma + 1.0 / mu else sigma
                in
                  trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, mapL, muWhich)
                end
            | ModeBuckling sigma =>
                let
                  val applyTOp =
                    if not isCpx then
                      let
                        val a64 = valOf a64Opt
                        val b64 = case b64Opt of SOME bm => bm | NONE => M.eye D.f64 nr
                        val shifted = M.axpby {alpha = 1.0, a = a64, beta = ~sigma, b = b64}
                        val fac = SD.factorize dirOpts shifted
                      in fn v => solveDir64 fac (applyA v) end
                    else
                      let
                        val a128 = valOf a128Opt
                        val b128 = case b128Opt of SOME bm => bm | NONE => M.eye D.c128 nr
                        val shifted = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128, beta = {re = ~sigma, im = 0.0}, b = b128}
                        val fac = SD.factorize dirOpts shifted
                      in fn v => solveDir128 fac (applyA v) end
                  fun mapL mu = if Real.abs (mu - 1.0) > 1.0e~300 then sigma * mu / (mu - 1.0) else sigma
                in
                  trlanCore (dt, isCpx, nr, opts, applyA, SOME applyA, applyBOpt, applyTOp, mapL, #which opts)
                end
            | ModeCayley sigma =>
                let
                  val applyTOp =
                    if not isCpx then
                      let
                        val a64 = valOf a64Opt
                        val b64 = case b64Opt of SOME bm => bm | NONE => M.eye D.f64 nr
                        val mMinus = M.axpby {alpha = 1.0, a = a64, beta = ~sigma, b = b64}
                        val mPlus = M.axpby {alpha = 1.0, a = a64, beta = sigma, b = b64}
                        val fac = SD.factorize dirOpts mMinus
                      in fn v => solveDir64 fac (appMat64 mPlus v) end
                    else
                      let
                        val a128 = valOf a128Opt
                        val b128 = case b128Opt of SOME bm => bm | NONE => M.eye D.c128 nr
                        val mMinus = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128, beta = {re = ~sigma, im = 0.0}, b = b128}
                        val mPlus = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128, beta = {re = sigma, im = 0.0}, b = b128}
                        val fac = SD.factorize dirOpts mMinus
                      in fn v => solveDir128 fac (appMat128 mPlus v) end
                  fun mapL mu = if Real.abs (mu - 1.0) > 1.0e~300 then sigma * (mu + 1.0) / (mu - 1.0) else sigma
                in
                  trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, mapL, #which opts)
                end
          end
    end

  fun eigshOp (opts : eigsh_options) {a = op1 : 'a LO.t, bOp : 'a LO.t option} : 'a eigsh_result =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseEigen.eigshOp")
      val (nr, nc) = LO.shape op1
      val () =
        if nr <> nc then
          E.fail (E.NotSquare, "SparseEigen.eigshOp: operator must be square")
        else ()
      val () =
        case bOp of
          NONE => ()
        | SOME bop =>
            (S.checkSameDtype (dt, LO.dtype bop);
             if LO.rows bop <> nr orelse LO.cols bop <> nr then
               E.fail (E.DimensionMismatch, "SparseEigen.eigshOp: bOp dimensions must match op")
             else ())
      val () = validateEigshOpts (nr, opts, "SparseEigen.eigshOp")

      val op64Opt = if not isCpx then SOME (opToF64 op1) else NONE
      val op128Opt = if isCpx then SOME (opToC128 op1) else NONE
      val b64Opt = if not isCpx then Option.map opToF64 bOp else NONE
      val b128Opt = if isCpx then Option.map opToC128 bOp else NONE

      fun appOp64 (o64 : real LO.t) (arr : RealArray.array) : RealArray.array =
        ten1DToArr (false, nr, SOME (LO.matvec (o64, T.fromRealVector ([nr], RealArray.vector arr))), NONE)

      fun appOp128 (o128 : D.complex128 LO.t) (arr : RealArray.array) : RealArray.array =
        ten1DToArr (true, nr, NONE, SOME (LO.matvec (o128, valOf (#2 (arrToTen1D (true, nr, arr))))))

      val applyA =
        if not isCpx then appOp64 (valOf op64Opt)
        else appOp128 (valOf op128Opt)

      val applyBOpt =
        if not isCpx then Option.map appOp64 b64Opt
        else Option.map appOp128 b128Opt

      val kryOpts = {
        rtol = Real.min (1.0e~12, #tol opts * 1.0e~2),
        atol = 0.0, maxIter = Int.max (200, 2 * nr), restart = 30, outerK = 3,
        s = 4, ell = 2, damp = 0.0, btol = 1.0e~12, conlim = 1.0e12,
        precondSide = SK.Left, callback = NONE
      }

      fun solveOp64 (linOp : real LO.t, isSpd : bool) (arr : RealArray.array) : RealArray.array =
        let
          val rhs = T.fromRealVector ([nr], RealArray.vector arr)
          val res =
            if isSpd then SK.cg kryOpts {a = linOp, b = rhs, x0 = NONE, precond = NONE}
            else SK.minres kryOpts {a = linOp, b = rhs, x0 = NONE, precond = NONE}
        in
          ten1DToArr (false, nr, SOME (#solution res), NONE)
        end

      fun solveOp128 (linOp : D.complex128 LO.t, isHpd : bool) (arr : RealArray.array) : RealArray.array =
        let
          val rhs = valOf (#2 (arrToTen1D (true, nr, arr)))
          val res =
            if isHpd then SK.cg kryOpts {a = linOp, b = rhs, x0 = NONE, precond = NONE}
            else SK.minres kryOpts {a = linOp, b = rhs, x0 = NONE, precond = NONE}
        in
          ten1DToArr (true, nr, NONE, SOME (#solution res))
        end
    in
      case #mode opts of
        ModeRegular =>
          let
            val applyTOp =
              case bOp of
                NONE => applyA
              | SOME _ =>
                  if not isCpx then
                    let val b64 = valOf b64Opt in fn v => solveOp64 (b64, true) (applyA v) end
                  else
                    let val b128 = valOf b128Opt in fn v => solveOp128 (b128, true) (applyA v) end
          in
            trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, fn mu => mu, #which opts)
          end
      | ModeShiftInvert sigma =>
          let
            val applyTOp =
              if not isCpx then
                let
                  val o64 = valOf op64Opt
                  val b64 = case b64Opt of SOME bm => bm | NONE => LO.identity D.f64 nr
                  val shifted = LO.sub (o64, LO.scale (sigma, b64))
                in
                  case applyBOpt of
                    NONE => solveOp64 (shifted, false)
                  | SOME fB => (fn v => solveOp64 (shifted, false) (fB v))
                end
              else
                let
                  val o128 = valOf op128Opt
                  val b128 = case b128Opt of SOME bm => bm | NONE => LO.identity D.c128 nr
                  val shifted = LO.sub (o128, LO.scale ({re = sigma, im = 0.0}, b128))
                in
                  case applyBOpt of
                    NONE => solveOp128 (shifted, false)
                  | SOME fB => (fn v => solveOp128 (shifted, false) (fB v))
                end
            fun mapL mu = if Real.abs mu > 1.0e~300 then sigma + 1.0 / mu else sigma
          in
            trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, mapL, #which opts)
          end
      | ModeBuckling sigma =>
          let
            val applyTOp =
              if not isCpx then
                let
                  val o64 = valOf op64Opt
                  val b64 = case b64Opt of SOME bm => bm | NONE => LO.identity D.f64 nr
                  val shifted = LO.sub (o64, LO.scale (sigma, b64))
                in fn v => solveOp64 (shifted, false) (applyA v) end
              else
                let
                  val o128 = valOf op128Opt
                  val b128 = case b128Opt of SOME bm => bm | NONE => LO.identity D.c128 nr
                  val shifted = LO.sub (o128, LO.scale ({re = sigma, im = 0.0}, b128))
                in fn v => solveOp128 (shifted, false) (applyA v) end
            fun mapL mu = if Real.abs (mu - 1.0) > 1.0e~300 then sigma * mu / (mu - 1.0) else sigma
          in
            trlanCore (dt, isCpx, nr, opts, applyA, SOME applyA, applyBOpt, applyTOp, mapL, #which opts)
          end
      | ModeCayley sigma =>
          let
            val applyTOp =
              if not isCpx then
                let
                  val o64 = valOf op64Opt
                  val b64 = case b64Opt of SOME bm => bm | NONE => LO.identity D.f64 nr
                  val mMinus = LO.sub (o64, LO.scale (sigma, b64))
                  val mPlus = LO.add (o64, LO.scale (sigma, b64))
                in fn v => solveOp64 (mMinus, false) (appOp64 mPlus v) end
              else
                let
                  val o128 = valOf op128Opt
                  val b128 = case b128Opt of SOME bm => bm | NONE => LO.identity D.c128 nr
                  val mMinus = LO.sub (o128, LO.scale ({re = sigma, im = 0.0}, b128))
                  val mPlus = LO.add (o128, LO.scale ({re = sigma, im = 0.0}, b128))
                in fn v => solveOp128 (mMinus, false) (appOp128 mPlus v) end
            fun mapL mu = if Real.abs (mu - 1.0) > 1.0e~300 then sigma * (mu + 1.0) / (mu - 1.0) else sigma
          in
            trlanCore (dt, isCpx, nr, opts, applyA, applyBOpt, applyBOpt, applyTOp, mapL, #which opts)
          end
    end

  (* ---- 2. LOBPCG (Knyazev 2001) ---- *)

  fun lobpcg (opts : lobpcg_options)
      {a : 'a LO.t, b : 'a LO.t option, precond : 'a LO.t option, x0 : 'a T.t option}
      : 'a eigsh_result =
    let
      val dt = LO.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.lobpcg")
      val (nr, nc) = LO.shape a
      val k = #k opts
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseEigen.lobpcg: A must be square")
        else if k < 1 orelse k > nr then
          E.fail (E.InvalidOption, ("SparseEigen.lobpcg: k must be in [1, n], got " ^ Int.toString k))
        else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
          E.fail (E.InvalidOption, "SparseEigen.lobpcg: tol must be finite and >= 0")
        else if #maxIter opts < 1 then
          E.fail (E.InvalidOption, "SparseEigen.lobpcg: maxIter must be >= 1")
        else ()
      val () =
        case b of
          NONE => ()
        | SOME bm =>
            (S.checkSameDtype (dt, LO.dtype bm);
             if LO.rows bm <> nr orelse LO.cols bm <> nr then
               E.fail (E.DimensionMismatch, "SparseEigen.lobpcg: B shape mismatch")
             else ())
      val () =
        case precond of
          NONE => ()
        | SOME pm =>
            (S.checkSameDtype (dt, LO.dtype pm);
             if LO.rows pm <> nr orelse LO.cols pm <> nr then
               E.fail (E.DimensionMismatch, "SparseEigen.lobpcg: precond shape mismatch")
             else ())
      val () =
        case x0 of
          NONE => ()
        | SOME xt =>
            (S.checkSameDtype (dt, T.dtype xt);
             if T.shape xt <> [nr, k] then
               E.fail (E.DimensionMismatch, "SparseEigen.lobpcg: x0 must have shape [n, k]")
             else checkFiniteTensor (xt, "SparseEigen.lobpcg"))

      val _ = S.validateDenseBytes L.default dt (nr, Int.min (nr, 3 * k))
      val rng = ref (Random.fromSeed (if #seed opts = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else #seed opts))
      val len = vLen (isCpx, nr)
      val tol = #tol opts

      fun matMulA (cols : RealArray.array list) : RealArray.array list =
        List.map (fn col =>
          if not isCpx then
            let val res = LO.matvec (a, T.cast dt (T.fromRealVector ([nr], RealArray.vector col)))
            in ten1DToArr (false, nr, SOME (DT.unpackExn D.f64 (DT.pack (T.cast D.f64 res))), NONE) end
          else
            let
              val t = valOf (#2 (arrToTen1D (true, nr, col)))
              val res = LO.matvec (a, T.cast dt t)
            in ten1DToArr (true, nr, NONE, SOME (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 res)))) end) cols

      fun matMulB (cols : RealArray.array list) : RealArray.array list =
        case b of
          NONE => List.map (fn c => vClone (c, len)) cols
        | SOME bm =>
            List.map (fn col =>
              if not isCpx then
                let val res = LO.matvec (bm, T.cast dt (T.fromRealVector ([nr], RealArray.vector col)))
                in ten1DToArr (false, nr, SOME (DT.unpackExn D.f64 (DT.pack (T.cast D.f64 res))), NONE) end
              else
                let
                  val t = valOf (#2 (arrToTen1D (true, nr, col)))
                  val res = LO.matvec (bm, T.cast dt t)
                in ten1DToArr (true, nr, NONE, SOME (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 res)))) end) cols

      fun applyM (cols : RealArray.array list) : RealArray.array list =
        case precond of
          NONE => List.map (fn c => vClone (c, len)) cols
        | SOME pm =>
            List.map (fn col =>
              if not isCpx then
                let val res = LO.matvec (pm, T.cast dt (T.fromRealVector ([nr], RealArray.vector col)))
                in ten1DToArr (false, nr, SOME (DT.unpackExn D.f64 (DT.pack (T.cast D.f64 res))), NONE) end
              else
                let
                  val t = valOf (#2 (arrToTen1D (true, nr, col)))
                  val res = LO.matvec (pm, T.cast dt t)
                in ten1DToArr (true, nr, NONE, SOME (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 res)))) end) cols

      fun orthoBasis (cols : RealArray.array list, bCols : RealArray.array list)
          : RealArray.array list * RealArray.array list =
        (* Modified Gram-Schmidt B-orthonormalization keeping linearly independent columns *)
        let
          val cArr = Array.fromList cols
          val bcArr = Array.fromList bCols
          val m = Array.length cArr
          val keptC = ref ([] : RealArray.array list)
          val keptBC = ref ([] : RealArray.array list)
          fun step j =
            if j >= m then ()
            else
              let
                val cj = Array.sub (cArr, j)
                val bcj = Array.sub (bcArr, j)
                val nOrig = vNorm2 (cj, len)
                val bnOrig = vNorm2 (bcj, len)
                val (origSq, _) = vDotC (isCpx, nr, bcj, cj)
                val () =
                  if not (Real.isFinite origSq) then
                    E.fail (E.NonFiniteInput, "SparseEigen.lobpcg: non-finite inner product x^H B x")
                  else if origSq < ~(1.0e~12) * nOrig * bnOrig then
                    E.fail (E.NotPositiveDefinite, "SparseEigen.lobpcg: mass matrix B is not positive definite")
                  else ()
                fun subPrev (cs, bcs) =
                  case (cs, bcs) of
                    (q :: qs, bq :: bqs) =>
                      let val (dr, di) = vDotC (isCpx, nr, bq, cj)
                      in
                        vAxpyC (isCpx, nr, ~dr, ~di, q, cj);
                        vAxpyC (isCpx, nr, ~dr, ~di, bq, bcj);
                        subPrev (qs, bqs)
                      end
                  | _ => ()
                val () = subPrev (!keptC, !keptBC)
                val () = subPrev (!keptC, !keptBC)
                val (nSq, _) = vDotC (isCpx, nr, bcj, cj)
                val nCur = vNorm2 (cj, len)
                val bnCur = vNorm2 (bcj, len)
                val () =
                  if not (Real.isFinite nSq) then
                    E.fail (E.NonFiniteInput, "SparseEigen.lobpcg: non-finite inner product after orthogonalization")
                  else if nSq < ~(1.0e~12) * nCur * bnCur then
                    E.fail (E.NotPositiveDefinite, "SparseEigen.lobpcg: mass matrix B is not positive definite")
                  else ()
                val dropThresh = Real.max (1.0e~300, 1.0e~22 * Real.max (0.0, origSq))
              in
                if nOrig > 1.0e~150 andalso nSq > dropThresh then
                  let val invN = 1.0 / Math.sqrt nSq
                  in
                    vScaleC (isCpx, nr, invN, 0.0, cj);
                    vScaleC (isCpx, nr, invN, 0.0, bcj);
                    keptC := cj :: !keptC;
                    keptBC := bcj :: !keptBC
                  end
                else ();
                step (j + 1)
              end
          val () = step 0
        in
          (List.rev (!keptC), List.rev (!keptBC))
        end

      fun buildInitX () =
        let
          val raw =
            case x0 of
              SOME xt =>
                List.tabulate (k, fn j =>
                  let val col = T.slice (xt, [T.All, T.Idx j])
                  in
                    if not isCpx then ten1DToArr (false, nr, SOME (DT.unpackExn D.f64 (DT.pack (T.cast D.f64 col))), NONE)
                    else ten1DToArr (true, nr, NONE, SOME (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 col))))
                  end)
            | NONE =>
                List.tabulate (k, fn _ =>
                  let val arr = vZeros (isCpx, nr)
                      fun fill i = if i >= len then () else (RealArray.update (arr, i, randReal rng); fill (i + 1))
                  in fill 0; arr end)
          val (xo, bxo) = orthoBasis (raw, matMulB raw)
        in
          if List.length xo = k then xo
          else
            (* Complete with random vectors if x0 was rank-deficient *)
            let
              val maxAttempts = 32 * k
              fun addMore (cur, bCur, attempt) =
                if List.length cur >= k then List.take (cur, k)
                else if attempt >= maxAttempts then
                  E.fail (E.NotPositiveDefinite,
                    "SparseEigen.lobpcg: mass matrix B is rank-deficient or singular")
                else
                  let
                    val arr = vZeros (isCpx, nr)
                    fun fill i = if i >= len then () else (RealArray.update (arr, i, randReal rng); fill (i + 1))
                    val () = fill 0
                    val bArr = matMulB [arr]
                    val (ext, bExt) = orthoBasis (cur @ [arr], bCur @ bArr)
                  in addMore (ext, bExt, attempt + 1) end
            in addMore (xo, bxo, 0) end
        end

      fun rayleighRitzOpt (sCols : RealArray.array list, asCols : RealArray.array list, bsCols : RealArray.array list)
          : (real list * RealArray.array list * RealArray.array list * RealArray.array list) option =
        (* Build S^H A S and S^H B S, solve Lapack.eighGen, select k extreme Ritz pairs *)
        let
          val m = List.length sCols
          val sV = Vector.fromList sCols
          val asV = Vector.fromList asCols
          val bsV = Vector.fromList bsCols
          val eigOpt =
            (SOME (
              if not isCpx then
                let
                  val sa = RealArray.array (m * m, 0.0)
                  val sb = RealArray.array (m * m, 0.0)
                  fun fill i =
                    if i >= m then ()
                    else
                      let
                        fun col j =
                          if j >= m then ()
                          else
                            let
                              val (va, _) = vDotC (false, nr, Vector.sub (sV, i), Vector.sub (asV, j))
                              val (vb, _) = vDotC (false, nr, Vector.sub (sV, i), Vector.sub (bsV, j))
                            in
                              RealArray.update (sa, i * m + j, va);
                              RealArray.update (sa, j * m + i, va);
                              RealArray.update (sb, i * m + j, vb);
                              RealArray.update (sb, j * m + i, vb);
                              col (j + 1)
                            end
                      in col i; fill (i + 1) end
                  val () = fill 0
                  val saT = T.fromRealVector ([m, m], RealArray.vector sa)
                  val sbT = T.fromRealVector ([m, m], RealArray.vector sb)
                  val {values, vectors} =
                    Lapack.eighGen {uplo = Lapack.Lower, itype = Lapack.AxEqLambdaBx} (saT, sbT)
                  val ev = T.toRealVector (T.contiguous values)
                  val vecV = T.toRealVector (T.contiguous vectors)
                  val idxs =
                    if #largest opts then List.tabulate (k, fn i => m - 1 - i)
                    else List.tabulate (k, fn i => i)
                in
                  (List.map (fn idx => RealVector.sub (ev, idx)) idxs,
                   List.map (fn idx => List.tabulate (m, fn i => (RealVector.sub (vecV, i * m + idx), 0.0))) idxs)
                end
              else
                let
                  val sa = Array.array (m * m, {re = 0.0, im = 0.0})
                  val sb = Array.array (m * m, {re = 0.0, im = 0.0})
                  fun fill i =
                    if i >= m then ()
                    else
                      let
                        fun col j =
                          if j >= m then ()
                          else
                            let
                              val (ar, ai) = vDotC (true, nr, Vector.sub (sV, i), Vector.sub (asV, j))
                              val (br, bi) = vDotC (true, nr, Vector.sub (sV, i), Vector.sub (bsV, j))
                            in
                              Array.update (sa, i * m + j, {re = ar, im = ai});
                              Array.update (sa, j * m + i, {re = ar, im = ~ai});
                              Array.update (sb, i * m + j, {re = br, im = bi});
                              Array.update (sb, j * m + i, {re = br, im = ~bi});
                              col (j + 1)
                            end
                      in
                        let
                          val (ar0, _) = vDotC (true, nr, Vector.sub (sV, i), Vector.sub (asV, i))
                          val (br0, _) = vDotC (true, nr, Vector.sub (sV, i), Vector.sub (bsV, i))
                        in
                          Array.update (sa, i * m + i, {re = ar0, im = 0.0});
                          Array.update (sb, i * m + i, {re = br0, im = 0.0})
                        end;
                        col (i + 1);
                        fill (i + 1)
                      end
                  val () = fill 0
                  val saT = T.fromVector D.c128 ([m, m], Array.vector sa)
                  val sbT = T.fromVector D.c128 ([m, m], Array.vector sb)
                  val {values, vectors} =
                    Lapack.eighGen {uplo = Lapack.Lower, itype = Lapack.AxEqLambdaBx} (saT, sbT)
                  val ev = T.toRealVector (T.contiguous values)
                  val vecV = T.toVector (T.contiguous vectors)
                  val idxs =
                    if #largest opts then List.tabulate (k, fn i => m - 1 - i)
                    else List.tabulate (k, fn i => i)
                in
                  (List.map (fn idx => RealVector.sub (ev, idx)) idxs,
                   List.map (fn idx => List.tabulate (m, fn i =>
                     let val {re, im} = Vector.sub (vecV, i * m + idx) in (re, im) end)) idxs)
                end)
            handle TensorError.TensorError _ => NONE)
        in
          case eigOpt of
            NONE => NONE
          | SOME (evalsV, evecListCols) =>
              let
                fun linComb (basis : RealArray.array vector, coeffs : (real * real) list) : RealArray.array =
                  let
                    val out = vZeros (isCpx, nr)
                    fun acc (_, []) = out
                      | acc (idx, (cr, ci) :: rest) =
                          (vAxpyC (isCpx, nr, cr, ci, Vector.sub (basis, idx), out);
                           acc (idx + 1, rest))
                  in acc (0, coeffs) end
                val xNew = List.map (fn cs => linComb (sV, cs)) evecListCols
                val axNew = List.map (fn cs => linComb (asV, cs)) evecListCols
                val bxNew = List.map (fn cs => linComb (bsV, cs)) evecListCols
              in
                SOME (evalsV, xNew, axNew, bxNew)
              end
        end

      val xInit = buildInitX ()
      val axInit = matMulA xInit
      val bxInit = matMulB xInit
      val (lam0, x0Ritz, ax0Ritz, bx0Ritz) =
        case rayleighRitzOpt (xInit, axInit, bxInit) of
          SOME r => r
        | NONE =>
            E.fail (E.NotPositiveDefinite,
              "SparseEigen.lobpcg: initial subspace B-matrix is not positive definite")

      fun packLobpcgResult (iter : int, nconv : int, lams : real list, xs : RealArray.array list,
                            resNorms : real list) : 'a eigsh_result =
        let
          val xsV = Vector.fromList xs
          val outMat = RealArray.array (vLen (isCpx, nr * k), 0.0)
          fun cp j =
            if j >= k then ()
            else
              let
                val vec = Vector.sub (xsV, j)
                val nrm = vNorm2 (vec, len)
                val sc = if nrm > 1.0e~300 then 1.0 / nrm else 1.0
                fun cpR i =
                  if i >= nr then ()
                  else
                    (if not isCpx then RealArray.update (outMat, i * k + j, sc * RealArray.sub (vec, i))
                     else
                       (RealArray.update (outMat, 2 * (i * k + j), sc * RealArray.sub (vec, 2 * i));
                        RealArray.update (outMat, 2 * (i * k + j) + 1, sc * RealArray.sub (vec, 2 * i + 1)));
                     cpR (i + 1))
              in cpR 0; cp (j + 1) end
          val () = cp 0
          val vecsTen =
            if not isCpx then
              castOutVecs (dt, false, nr, k, SOME (T.fromRealVector ([nr, k], RealArray.vector outMat)), NONE)
            else
              let
                val cv = Vector.tabulate (nr * k, fn p =>
                  {re = RealArray.sub (outMat, 2 * p), im = RealArray.sub (outMat, 2 * p + 1)})
              in
                castOutVecs (dt, true, nr, k, NONE, SOME (T.fromVector D.c128 ([nr, k], cv)))
              end
        in
          {
            values = T.fromRealVector ([k], RealVector.fromList lams),
            vectors = vecsTen,
            residuals = T.fromRealVector ([k], RealVector.fromList resNorms),
            iterations = iter,
            nconv = nconv,
            converged = (nconv >= k)
          }
        end

      fun loop (iter : int, lams : real list, xs : RealArray.array list,
                axs : RealArray.array list, bxs : RealArray.array list,
                ps : RealArray.array list, aps : RealArray.array list, bps : RealArray.array list)
          : 'a eigsh_result =
        let
          val residuals =
            ListPair.map (fn (lam, (axc, bxc)) =>
              let val r = vClone (axc, len)
              in vAxpyC (isCpx, nr, ~lam, 0.0, bxc, r); r end) (lams, ListPair.zip (axs, bxs))
          val xScales =
            List.map (fn xc =>
              let val nrm = vNorm2 (xc, len)
              in if nrm > 1.0e~300 then 1.0 / nrm else 1.0 end) xs
          val resNorms =
            ListPair.map (fn (sc, r) => sc * vNorm2 (r, len)) (xScales, residuals)
          val activePairs =
            ListPair.foldr (fn ((lam, rn), r, acc) =>
              if rn > tol * Real.max (1.0, Real.abs lam) then r :: acc else acc)
              [] (ListPair.zip (lams, resNorms), residuals)
          val nconv = k - List.length activePairs
        in
          if nconv >= k orelse iter >= #maxIter opts then
            packLobpcgResult (iter, nconv, lams, xs, resNorms)
          else
            let
              val wsRaw = applyM activePairs
              val (wsOrtho, _) = orthoBasis (xs @ wsRaw, bxs @ matMulB wsRaw)
              val wsOnly = List.drop (wsOrtho, k)
              val awsOnly = matMulA wsOnly
              val bwsOnly = matMulB wsOnly
              val (psOrtho, _) =
                if null ps then ([], [])
                else
                  let val (allO, _) = orthoBasis (xs @ wsOnly @ ps, bxs @ bwsOnly @ bps)
                  in (List.drop (allO, k + List.length wsOnly), []) end
              val apsOnly = matMulA psOrtho
              val bpsOnly = matMulB psOrtho
              val sAll = xs @ wsOnly @ psOrtho
              val asAll = axs @ awsOnly @ apsOnly
              val bsAll = bxs @ bwsOnly @ bpsOnly
              val mAll = List.length sAll
            in
              if mAll <= k then
                packLobpcgResult (iter, nconv, lams, xs, resNorms)
              else
                let
                  val rrRes =
                    case rayleighRitzOpt (sAll, asAll, bsAll) of
                      SOME r => SOME r
                    | NONE =>
                        if not (null psOrtho) andalso not (null wsOnly) then
                          rayleighRitzOpt (xs @ wsOnly, axs @ awsOnly, bxs @ bwsOnly)
                        else NONE
                in
                  case rrRes of
                    NONE => packLobpcgResult (iter, nconv, lams, xs, resNorms)
                  | SOME (newLams, newXs, newAxs, newBxs) =>
                      let
                        (* Extract P = [W, P] component of Ritz vectors by subtracting X-projection *)
                        val newPsRaw = List.map (fn nx =>
                          let
                            val p = vClone (nx, len)
                            val () =
                              List.app (fn (xj, bxj) =>
                                let val (dr, di) = vDotC (isCpx, nr, bxj, nx)
                                in vAxpyC (isCpx, nr, ~dr, ~di, xj, p) end) (ListPair.zip (xs, bxs))
                          in p end) newXs
                        val (newPsClean, _) = orthoBasis (newXs @ newPsRaw, newBxs @ matMulB newPsRaw)
                        val newPs = List.drop (newPsClean, k)
                      in
                        loop (iter + 1, newLams, newXs, newAxs, newBxs, newPs, matMulA newPs, matMulB newPs)
                      end
                end
            end
        end
    in
      loop (0, lam0, x0Ritz, ax0Ritz, bx0Ritz, [], [], [])
    end

  (* ---- 3. eigs / eigsOp (Stewart 2001 Krylov-Schur) ---- *)

  fun wantVal (which : which_gen, re : real, im : real) : real =
    case which of
      LM => cAbs (re, im)
    | SM => ~(cAbs (re, im))
    | LR => re
    | SR => ~re
    | LI => im
    | SI => ~im

  fun sortC128Indices (which : which_gen, vals : (real * real) vector, k : int) : int list =
    let
      val m = Vector.length vals
      fun cmp (i, j) =
        let
          val (r1, i1) = Vector.sub (vals, i)
          val (r2, i2) = Vector.sub (vals, j)
        in
          wantVal (which, r1, i1) > wantVal (which, r2, i2)
        end
    in
      List.take (sortIndicesBy cmp m, k)
    end

  (* Swap adjacent 1x1 complex Schur blocks (k, k+1) in m x m upper-triangular T and unitary Z *)
  fun swapComplex1x1 (m : int, tRe : RealArray.array, tIm : RealArray.array,
                      zRe : RealArray.array, zIm : RealArray.array, k : int) : unit =
    let
      val aR = RealArray.sub (tRe, k * m + k)
      val aI = RealArray.sub (tIm, k * m + k)
      val bR = RealArray.sub (tRe, (k + 1) * m + (k + 1))
      val bI = RealArray.sub (tIm, (k + 1) * m + (k + 1))
      val c12R = RealArray.sub (tRe, k * m + (k + 1))
      val c12I = RealArray.sub (tIm, k * m + (k + 1))
      val diffR = bR - aR
      val diffI = bI - aI
      val n1 = cAbs (c12R, c12I)
      val n2 = cAbs (diffR, diffI)
      val nrm = S.hypot (n1, n2)
    in
      if nrm <= 1.0e~300 then ()
      else
        let
          (* Column 1 of G is [c12, b - a]^T / nrm, Column 2 is [-conj(b - a), conj(c12)]^T / nrm *)
          val g00R = c12R / nrm
          val g00I = c12I / nrm
          val g10R = diffR / nrm
          val g10I = diffI / nrm
          val g01R = ~g10R
          val g01I = g10I
          val g11R = g00R
          val g11I = ~g00I

          (* Left multiply rows k, k+1 of T by G^H across cols k .. m-1 *)
          fun leftRows j =
            if j >= m then ()
            else
              let
                val x0R = RealArray.sub (tRe, k * m + j)
                val x0I = RealArray.sub (tIm, k * m + j)
                val x1R = RealArray.sub (tRe, (k + 1) * m + j)
                val x1I = RealArray.sub (tIm, (k + 1) * m + j)
                val (p1R, p1I) = cMul (g00R, ~g00I, x0R, x0I)
                val (p2R, p2I) = cMul (g10R, ~g10I, x1R, x1I)
                val (q1R, q1I) = cMul (g01R, ~g01I, x0R, x0I)
                val (q2R, q2I) = cMul (g11R, ~g11I, x1R, x1I)
              in
                RealArray.update (tRe, k * m + j, p1R + p2R);
                RealArray.update (tIm, k * m + j, p1I + p2I);
                RealArray.update (tRe, (k + 1) * m + j, q1R + q2R);
                RealArray.update (tIm, (k + 1) * m + j, q1I + q2I);
                leftRows (j + 1)
              end
          val () = leftRows k

          (* Right multiply cols k, k+1 of T by G across rows 0 .. k+1 *)
          fun rightCols i =
            if i > k + 1 then ()
            else
              let
                val x0R = RealArray.sub (tRe, i * m + k)
                val x0I = RealArray.sub (tIm, i * m + k)
                val x1R = RealArray.sub (tRe, i * m + (k + 1))
                val x1I = RealArray.sub (tIm, i * m + (k + 1))
                val (p1R, p1I) = cMul (x0R, x0I, g00R, g00I)
                val (p2R, p2I) = cMul (x1R, x1I, g10R, g10I)
                val (q1R, q1I) = cMul (x0R, x0I, g01R, g01I)
                val (q2R, q2I) = cMul (x1R, x1I, g11R, g11I)
              in
                RealArray.update (tRe, i * m + k, p1R + p2R);
                RealArray.update (tIm, i * m + k, p1I + p2I);
                RealArray.update (tRe, i * m + (k + 1), q1R + q2R);
                RealArray.update (tIm, i * m + (k + 1), q1I + q2I);
                rightCols (i + 1)
              end
          val () = rightCols 0

          (* Clean exact zero below diagonal *)
          val () =
            (RealArray.update (tRe, (k + 1) * m + k, 0.0);
             RealArray.update (tIm, (k + 1) * m + k, 0.0))

          (* Update Z := Z * G *)
          fun updZ i =
            if i >= m then ()
            else
              let
                val x0R = RealArray.sub (zRe, i * m + k)
                val x0I = RealArray.sub (zIm, i * m + k)
                val x1R = RealArray.sub (zRe, i * m + (k + 1))
                val x1I = RealArray.sub (zIm, i * m + (k + 1))
                val (p1R, p1I) = cMul (x0R, x0I, g00R, g00I)
                val (p2R, p2I) = cMul (x1R, x1I, g10R, g10I)
                val (q1R, q1I) = cMul (x0R, x0I, g01R, g01I)
                val (q2R, q2I) = cMul (x1R, x1I, g11R, g11I)
              in
                RealArray.update (zRe, i * m + k, p1R + p2R);
                RealArray.update (zIm, i * m + k, p1I + p2I);
                RealArray.update (zRe, i * m + (k + 1), q1R + q2R);
                RealArray.update (zIm, i * m + (k + 1), q1I + q2I);
                updZ (i + 1)
              end
        in
          updZ 0
        end
    end

  fun reorderSchurComplex (m : int, pTarget : int, which : which_gen,
                           tRe : RealArray.array, tIm : RealArray.array,
                           zRe : RealArray.array, zIm : RealArray.array) : int =
    let
      fun findNextWant (startPos : int) : int option =
        if startPos >= m then NONE
        else
          let
            fun lp (j, bestJ, bestScore) =
              if j >= m then bestJ
              else
                let val sc = wantVal (which, RealArray.sub (tRe, j * m + j), RealArray.sub (tIm, j * m + j))
                in if sc > bestScore then lp (j + 1, j, sc) else lp (j + 1, bestJ, bestScore) end
            val s0 = wantVal (which, RealArray.sub (tRe, startPos * m + startPos), RealArray.sub (tIm, startPos * m + startPos))
          in
            SOME (lp (startPos + 1, startPos, s0))
          end

      fun place i =
        if i >= pTarget then ()
        else
          case findNextWant i of
            NONE => ()
          | SOME idx =>
              let
                fun bubble j =
                  if j <= i then ()
                  else (swapComplex1x1 (m, tRe, tIm, zRe, zIm, j - 1); bubble (j - 1))
              in
                bubble idx;
                place (i + 1)
              end
      val () = place 0
    in
      pTarget
    end

  fun isRealSubdiagNonzero (m : int, tArr : RealArray.array, pos : int) : bool =
    if pos < 0 orelse pos + 1 >= m then false
    else
      let
        val a = RealArray.sub (tArr, pos * m + pos)
        val b = RealArray.sub (tArr, pos * m + (pos + 1))
        val c = RealArray.sub (tArr, (pos + 1) * m + pos)
        val d = RealArray.sub (tArr, (pos + 1) * m + (pos + 1))
        val scale = Real.abs a + Real.abs d + Real.abs b
      in
        Real.abs c > 1.0e~14 * Real.max (1.0e~300, scale)
      end

  (* Swap adjacent real quasi-upper-triangular blocks (k..k+n1-1) and (k+n1..k+n1+n2-1).
     Returns false without modifying T or Z if the blocks share an eigenvalue or fail to decouple. *)
  fun swapRealBlocks (m : int, tArr : RealArray.array, zArr : RealArray.array,
                      k : int, n1 : int, n2 : int) : bool =
    let
      val d = n1 + n2
      (* Solve tiny Sylvester T11 * X - X * T22 = -T12 of unknown size n1 * n2 <= 4 *)
      val sDim = n1 * n2
      val sys = RealArray.array (sDim * sDim, 0.0)
      val rhs = RealArray.array (sDim, 0.0)
      fun blkMax (i, j, acc) =
        if i >= d then acc
        else if j >= d then blkMax (i + 1, 0, acc)
        else blkMax (i, j + 1, Real.max (acc, Real.abs (RealArray.sub (tArr, (k + i) * m + (k + j)))))
      val blkScale = Real.max (1.0e~300, blkMax (0, 0, 0.0))
      (* Variable X[a, b] at index a * n2 + b *)
      fun buildEq (a, b) =
        if a >= n1 then ()
        else if b >= n2 then buildEq (a + 1, 0)
        else
          let
            val row = a * n2 + b
            val () = RealArray.update (rhs, row, ~(RealArray.sub (tArr, (k + a) * m + (k + n1 + b))))
            fun addT11 c =
              if c >= n1 then ()
              else
                let val col = c * n2 + b
                in
                  RealArray.update (sys, row * sDim + col,
                    RealArray.sub (sys, row * sDim + col) + RealArray.sub (tArr, (k + a) * m + (k + c)));
                  addT11 (c + 1)
                end
            fun subT22 c =
              if c >= n2 then ()
              else
                let val col = a * n2 + c
                in
                  RealArray.update (sys, row * sDim + col,
                    RealArray.sub (sys, row * sDim + col) - RealArray.sub (tArr, (k + n1 + c) * m + (k + n1 + b)));
                  subT22 (c + 1)
                end
          in
            addT11 0;
            subT22 0;
            buildEq (a, b + 1)
          end
      val () = buildEq (0, 0)
      val sysTen = T.fromRealVector ([sDim, sDim], RealArray.vector sys)
      val rhsTen = T.fromRealVector ([sDim], RealArray.vector rhs)
      val xSolOpt =
        (SOME (T.toRealVector (T.contiguous (Lapack.solve (sysTen, rhsTen))))
         handle TensorError.TensorError _ => NONE)
    in
      case xSolOpt of
        NONE => false
      | SOME xSol =>
          let
            fun checkX (i, xMax) =
              if i >= sDim then (true, xMax)
              else
                let val v = RealVector.sub (xSol, i)
                in
                  if Real.isFinite v then checkX (i + 1, Real.max (xMax, Real.abs v))
                  else (false, Real.posInf)
                end
            val (xOk, xMax) = checkX (0, 0.0)
            fun checkSylRes (r, mx) =
              if r >= sDim then mx
              else
                let
                  fun dot (c, acc) =
                    if c >= sDim then acc
                    else dot (c + 1, acc + RealArray.sub (sys, r * sDim + c) * RealVector.sub (xSol, c))
                  val diff = Real.abs (dot (0, 0.0) - RealArray.sub (rhs, r))
                in checkSylRes (r + 1, Real.max (mx, diff)) end
          in
            if not xOk orelse checkSylRes (0, 0.0) > 1.0e~7 * blkScale * (1.0 + xMax) then false
            else
              let
                (* Build d x n2 matrix [X; I_{n2}] and compute complete QR *)
                val mat = RealArray.array (d * n2, 0.0)
                fun fillX (a, b) =
                  if a >= n1 then ()
                  else if b >= n2 then fillX (a + 1, 0)
                  else (RealArray.update (mat, a * n2 + b, RealVector.sub (xSol, a * n2 + b)); fillX (a, b + 1))
                val () = fillX (0, 0)
                fun fillI b = if b >= n2 then () else (RealArray.update (mat, (n1 + b) * n2 + b, 1.0); fillI (b + 1))
                val () = fillI 0
                val qrOpt =
                  (SOME (#q (Lapack.qr {mode = Lapack.QrComplete} (T.fromRealVector ([d, n2], RealArray.vector mat))))
                   handle TensorError.TensorError _ => NONE)
              in
                case qrOpt of
                  NONE => false
                | SOME qTen =>
                    let
                      val qV = T.toRealVector (T.contiguous qTen)
                      (* Verify decoupling on the d x d diagonal block before modifying T or Z *)
                      val tq = RealArray.array (d * d, 0.0)
                      fun compTQ (i, b) =
                        if i >= d then ()
                        else if b >= d then compTQ (i + 1, 0)
                        else
                          let
                            fun dot (j, acc) =
                              if j >= d then acc
                              else dot (j + 1, acc + RealArray.sub (tArr, (k + i) * m + (k + j)) * RealVector.sub (qV, j * d + b))
                          in RealArray.update (tq, i * d + b, dot (0, 0.0)); compTQ (i, b + 1) end
                      val () = compTQ (0, 0)
                      fun checkBotLeft (a, b, mx) =
                        if a >= n1 then (true, mx)
                        else if b >= n2 then checkBotLeft (a + 1, 0, mx)
                        else
                          let
                            val rIdx = n2 + a
                            fun dot (i, acc) =
                              if i >= d then acc
                              else dot (i + 1, acc + RealVector.sub (qV, i * d + rIdx) * RealArray.sub (tq, i * d + b))
                            val v = dot (0, 0.0)
                          in
                            if Real.isFinite v then checkBotLeft (a, b + 1, Real.max (mx, Real.abs v))
                            else (false, Real.posInf)
                          end
                      val (blOk, blMax) = checkBotLeft (0, 0, 0.0)
                    in
                      if not blOk orelse blMax > 1.0e~7 * blkScale then false
                      else
                        let
                          (* Apply Q^T on left of rows k..k+d-1 (cols k..m-1) *)
                          val tmpL = RealArray.array (d, 0.0)
                          fun applyLeft j =
                            if j >= m then ()
                            else
                              let
                                fun rLoop a =
                                  if a >= d then ()
                                  else
                                    let
                                      fun dot (i, acc) =
                                        if i >= d then acc
                                        else dot (i + 1, acc + RealVector.sub (qV, i * d + a) * RealArray.sub (tArr, (k + i) * m + j))
                                    in RealArray.update (tmpL, a, dot (0, 0.0)); rLoop (a + 1) end
                                val () = rLoop 0
                                fun cp a = if a >= d then () else (RealArray.update (tArr, (k + a) * m + j, RealArray.sub (tmpL, a)); cp (a + 1))
                              in cp 0; applyLeft (j + 1) end
                          val () = applyLeft k

                          (* Apply Q on right of cols k..k+d-1 (rows 0..k+d-1) *)
                          fun applyRight i =
                            if i >= k + d then ()
                            else
                              let
                                fun cLoop b =
                                  if b >= d then ()
                                  else
                                    let
                                      fun dot (j, acc) =
                                        if j >= d then acc
                                        else dot (j + 1, acc + RealArray.sub (tArr, i * m + (k + j)) * RealVector.sub (qV, j * d + b))
                                    in RealArray.update (tmpL, b, dot (0, 0.0)); cLoop (b + 1) end
                                val () = cLoop 0
                                fun cp b = if b >= d then () else (RealArray.update (tArr, i * m + (k + b), RealArray.sub (tmpL, b)); cp (b + 1))
                              in cp 0; applyRight (i + 1) end
                          val () = applyRight 0

                          (* Clean exact zeros in bottom-left n1 x n2 sub-block *)
                          fun cleanSub (a, b) =
                            if a >= n1 then ()
                            else if b >= n2 then cleanSub (a + 1, 0)
                            else (RealArray.update (tArr, (k + n2 + a) * m + (k + b), 0.0); cleanSub (a, b + 1))
                          val () = cleanSub (0, 0)

                          (* Update Z := Z * Q *)
                          fun updZ i =
                            if i >= m then ()
                            else
                              let
                                fun cLoop b =
                                  if b >= d then ()
                                  else
                                    let
                                      fun dot (j, acc) =
                                        if j >= d then acc
                                        else dot (j + 1, acc + RealArray.sub (zArr, i * m + (k + j)) * RealVector.sub (qV, j * d + b))
                                    in RealArray.update (tmpL, b, dot (0, 0.0)); cLoop (b + 1) end
                                val () = cLoop 0
                                fun cp b = if b >= d then () else (RealArray.update (zArr, i * m + (k + b), RealArray.sub (tmpL, b)); cp (b + 1))
                              in cp 0; updZ (i + 1) end
                        in
                          updZ 0;
                          true
                        end
                    end
              end
          end
    end

  fun realBlockInfo (m : int, tArr : RealArray.array, pos : int) : int * real * real =
    if isRealSubdiagNonzero (m, tArr, pos) then
      let
        val a = RealArray.sub (tArr, pos * m + pos)
        val b = RealArray.sub (tArr, pos * m + (pos + 1))
        val c = RealArray.sub (tArr, (pos + 1) * m + pos)
        val d = RealArray.sub (tArr, (pos + 1) * m + (pos + 1))
        val tr = 0.5 * (a + d)
        val det = (a - tr) * (d - tr) - b * c
        val im = if det < 0.0 then Math.sqrt (~det) else 0.0
      in
        (2, tr, im)
      end
    else
      (1, RealArray.sub (tArr, pos * m + pos), 0.0)

  fun reorderSchurReal (m : int, pTarget : int, which : which_gen,
                        tArr : RealArray.array, zArr : RealArray.array) : int =
    let
      (* List block start positions and their sizes/scores *)
      fun collectBlocks (pos, acc) =
        if pos >= m then List.rev acc
        else
          let
            val (sz, re, im) = realBlockInfo (m, tArr, pos)
            val sc =
              if sz = 1 then wantVal (which, re, 0.0)
              else Real.max (wantVal (which, re, im), wantVal (which, re, ~im))
          in
            collectBlocks (pos + sz, (pos, sz, sc) :: acc)
          end

      val pLimit = Int.min (pTarget, Int.max (0, m - 1))

      fun step curPos =
        if curPos >= pLimit then curPos
        else
          let
            val blocks = collectBlocks (curPos, [])
          in
            case blocks of
              [] => curPos
            | (b0, sz0, sc0) :: rest =>
                let
                  val (bestPos, bestSz, bestSc) =
                    List.foldl (fn ((p, sz, sc), (bp, bsz, bsc)) =>
                      if sc > bsc then (p, sz, sc) else (bp, bsz, bsc))
                      (b0, sz0, sc0) rest
                in
                  if curPos + bestSz >= m then curPos
                  else if bestPos = curPos orelse bestSc <= sc0 then
                    step (curPos + sz0)
                  else
                    let
                      (* Bubble block at bestPos back to curPos; stop early if an unswappable pair is hit *)
                      fun bubble blksRev =
                        case blksRev of
                          [] => true
                        | (pPrev, szPrev, _) :: prevRest =>
                            if pPrev < curPos then true
                            else if swapRealBlocks (m, tArr, zArr, pPrev, szPrev, bestSz) then
                              bubble prevRest
                            else false
                      val priorBlks = List.filter (fn (p, _, _) => p < bestPos) blocks
                      val ok = bubble (List.rev priorBlks)
                      val adv = if ok then bestSz else #1 (realBlockInfo (m, tArr, curPos))
                    in
                      if curPos + adv >= m then curPos
                      else step (curPos + adv)
                    end
                end
          end
    in
      step 0
    end

  fun krylovSchurCore (isCpx : bool, n : int, opts : eigs_options,
                       applyA : RealArray.array -> RealArray.array,
                       applyBOpt : (RealArray.array -> RealArray.array) option,
                       applyTOp : RealArray.array -> RealArray.array,
                       mapMuToLambda : (real * real) -> (real * real),
                       whichOnMu : which_gen) : 'a eigs_result =
    let
      val k = #k opts
      val tol = #tol opts
      val maxIter = #maxIter opts
      val m =
        case #ncv opts of
          SOME c => c
        | NONE => Int.min (n, Int.max (2 * k + 1, 20))
      val _ = S.validateDenseBytes L.default D.c128 (m, m)
      val _ = S.validateDenseBytes L.default D.c128 (n, m)
      val len = vLen (isCpx, n)
      val rng = ref (Random.fromSeed (if #seed opts = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else #seed opts))

      fun randUnit () =
        let
          val v = vZeros (isCpx, n)
          fun fill i = if i >= len then () else (RealArray.update (v, i, randReal rng); fill (i + 1))
          val () = fill 0
          val nrm = vNorm2 (v, len)
        in
          if nrm > 1.0e~300 then (vScaleC (isCpx, n, 1.0 / nrm, 0.0, v); v)
          else (RealArray.update (v, 0, 1.0); v)
        end

      val vBasis = Array.tabulate (m + 1, fn _ => vZeros (isCpx, 0))
      val () = Array.update (vBasis, 0, randUnit ())
      val hRe = RealArray.array (m * m, 0.0)
      val hIm = RealArray.array (m * m, 0.0)
      val fVec = vZeros (isCpx, n)
      val bRowRe = RealArray.array (m, 0.0)
      val bRowIm = RealArray.array (m, 0.0)

      fun orthoAgainst (jMax : int, w : RealArray.array, col : int) : unit =
        let
          fun pass () =
            let
              fun lp i =
                if i >= jMax then ()
                else
                  let
                    val vi = Array.sub (vBasis, i)
                    val (dr, di) = vDotC (isCpx, n, vi, w)
                  in
                    RealArray.update (hRe, i * m + col, RealArray.sub (hRe, i * m + col) + dr);
                    RealArray.update (hIm, i * m + col, RealArray.sub (hIm, i * m + col) + di);
                    vAxpyC (isCpx, n, ~dr, ~di, vi, w);
                    lp (i + 1)
                  end
            in lp 0 end
        in
          pass ();
          pass ()
        end

      fun randOrthNew (jMax : int) : RealArray.array =
        let
          fun tryDraw attempt =
            let
              val v = randUnit ()
              fun pass () =
                let fun lp i = if i >= jMax then () else
                      let val vi = Array.sub (vBasis, i); val (dr, di) = vDotC (isCpx, n, vi, v)
                      in vAxpyC (isCpx, n, ~dr, ~di, vi, v); lp (i + 1) end
                in lp 0 end
              val () = (pass (); pass ())
              val nrm = vNorm2 (v, len)
            in
              if nrm > 1.0e~12 then (vScaleC (isCpx, n, 1.0 / nrm, 0.0, v); v)
              else if attempt < 8 then tryDraw (attempt + 1)
              else v
            end
        in tryDraw 0 end

      fun arnoldiFrom (startIdx : int) : real =
        let
          fun step j =
            if j >= m then 0.0
            else
              let
                val vj = Array.sub (vBasis, j)
                val w = applyTOp vj
                val wNorm0 = vNorm2 (w, len)
                val () = orthoAgainst (j + 1, w, j)
                val beta = vNorm2 (w, len)
                val isBreak = beta <= 1.0e~13 * wNorm0 orelse beta <= 1.0e~300
              in
                if j + 1 < m then
                  (if isBreak then
                     (RealArray.update (hRe, (j + 1) * m + j, 0.0);
                      Array.update (vBasis, j + 1, randOrthNew (j + 1)))
                   else
                     let val vNext = vClone (w, len)
                     in
                       RealArray.update (hRe, (j + 1) * m + j, beta);
                       vScaleC (isCpx, n, 1.0 / beta, 0.0, vNext);
                       Array.update (vBasis, j + 1, vNext)
                     end;
                   step (j + 1))
                else if isBreak then
                  (let fun clr i = if i >= len then () else (RealArray.update (fVec, i, 0.0); clr (i + 1))
                   in clr 0 end;
                   0.0)
                else
                  (let fun cp i = if i >= len then () else (RealArray.update (fVec, i, RealArray.sub (w, i)); cp (i + 1))
                   in cp 0 end;
                   beta)
              end
        in
          step startIdx
        end

      val pTarget =
        if m <= 2 then Int.max (0, m - 1)
        else if m <= k + 2 then Int.min (m - 1, k)
        else Int.min (m - 2, Int.max (k + 2, m div 2))

      fun finalize (cycles : int, pKept : int, tRe : RealArray.array, tIm : RealArray.array,
                    zRe : RealArray.array, zIm : RealArray.array) : 'a eigs_result =
        let
          val pUse =
            let val p0 = Int.max (k, pKept)
            in
              if not isCpx andalso p0 > 0 andalso p0 < m andalso isRealSubdiagNonzero (m, tRe, p0 - 1)
              then p0 + 1
              else p0
            end
          (* Compute eigendecomposition of pUse x pUse top-left block T_11 *)
          val (eigVals, eigVecs) =
            if not isCpx then
              let
                val tSub = RealArray.array (pUse * pUse, 0.0)
                fun cp (i, j) =
                  if i >= pUse then ()
                  else if j >= pUse then cp (i + 1, 0)
                  else (RealArray.update (tSub, i * pUse + j, RealArray.sub (tRe, i * m + j)); cp (i, j + 1))
                val () = cp (0, 0)
                val {values, vectors} = Lapack.eig (T.fromRealVector ([pUse, pUse], RealArray.vector tSub))
              in
                (T.toVector (T.contiguous values), T.toVector (T.contiguous vectors))
              end
            else
              let
                val tSub = Array.array (pUse * pUse, {re = 0.0, im = 0.0})
                fun cp (i, j) =
                  if i >= pUse then ()
                  else if j >= pUse then cp (i + 1, 0)
                  else (Array.update (tSub, i * pUse + j, {re = RealArray.sub (tRe, i * m + j),
                                                            im = RealArray.sub (tIm, i * m + j)});
                        cp (i, j + 1))
                val () = cp (0, 0)
                val {values, vectors} = Lapack.eigComplex (T.fromVector D.c128 ([pUse, pUse], Array.vector tSub))
              in
                (T.toVector (T.contiguous values), T.toVector (T.contiguous vectors))
              end

          (* Lift eigenvectors to length n: V_m * (Z[:, 0..pUse-1] * eigVecs) *)
          val mappedMus = Vector.tabulate (pUse, fn j =>
            let val {re, im} = Vector.sub (eigVals, j)
            in (re, im) end)
          val rawLambdas = Vector.tabulate (pUse, fn j => mapMuToLambda (Vector.sub (mappedMus, j)))
          val finalOrder = Vector.fromList (sortC128Indices (whichOnMu, mappedMus, Int.min (k, pUse)))
          val kOut = Vector.length finalOrder
          val outVals = Array.array (kOut, {re = 0.0, im = 0.0})
          val outVecs = Array.array (n * kOut, {re = 0.0, im = 0.0})
          val outRes = RealArray.array (kOut, 0.0)
          val nconv = ref 0

          fun emit j =
            if j >= kOut then ()
            else
              let
                val col = Vector.sub (finalOrder, j)
                val (lamR, lamI) = Vector.sub (rawLambdas, col)
                val () = Array.update (outVals, j, {re = lamR, im = lamI})
                (* wCoeff = Z[:, 0..pUse-1] * eigVecs[:, col] (length m) *)
                val wRe = RealArray.array (m, 0.0)
                val wIm = RealArray.array (m, 0.0)
                fun compW i =
                  if i >= m then ()
                  else
                    let
                      fun dot (l, sr, si) =
                        if l >= pUse then (sr, si)
                        else
                          let
                            val {re = er, im = ei} = Vector.sub (eigVecs, l * pUse + col)
                            val (pr, pi) = cMul (RealArray.sub (zRe, i * m + l),
                                                 RealArray.sub (zIm, i * m + l), er, ei)
                          in dot (l + 1, sr + pr, si + pi) end
                      val (sr, si) = dot (0, 0.0, 0.0)
                    in RealArray.update (wRe, i, sr); RealArray.update (wIm, i, si); compW (i + 1) end
                val () = compW 0
                (* Lift to complex vector v[0..n-1] *)
                val vRe = RealArray.array (n, 0.0)
                val vIm = RealArray.array (n, 0.0)
                fun liftBasis l =
                  if l >= m then ()
                  else
                    let
                      val wr = RealArray.sub (wRe, l)
                      val wi = RealArray.sub (wIm, l)
                      val vl = Array.sub (vBasis, l)
                      fun addR i =
                        if i >= n then ()
                        else
                          let
                            val (br, bi) =
                              if not isCpx then (RealArray.sub (vl, i), 0.0)
                              else (RealArray.sub (vl, 2 * i), RealArray.sub (vl, 2 * i + 1))
                            val (pr, pi) = cMul (br, bi, wr, wi)
                          in
                            RealArray.update (vRe, i, RealArray.sub (vRe, i) + pr);
                            RealArray.update (vIm, i, RealArray.sub (vIm, i) + pi);
                            addR (i + 1)
                          end
                    in addR 0; liftBasis (l + 1) end
                val () = liftBasis 0
                fun nrmSq (i, acc) =
                  if i >= n then Math.sqrt acc
                  else let val r = RealArray.sub (vRe, i); val im = RealArray.sub (vIm, i)
                       in nrmSq (i + 1, acc + r * r + im * im) end
                val vn = nrmSq (0, 0.0)
                val sc = if vn > 1.0e~300 then 1.0 / vn else 1.0
                val () =
                  let fun norm i = if i >= n then () else
                        (RealArray.update (vRe, i, sc * RealArray.sub (vRe, i));
                         RealArray.update (vIm, i, sc * RealArray.sub (vIm, i));
                         Array.update (outVecs, i * kOut + j, {re = RealArray.sub (vRe, i), im = RealArray.sub (vIm, i)});
                         norm (i + 1))
                  in norm 0 end
                (* True residual ||A v - lambda B v||_2 *)
                val rn =
                  if isCpx then
                    let
                      val vC = vZeros (true, n)
                      fun cp i = if i >= n then () else (RealArray.update (vC, 2 * i, RealArray.sub (vRe, i));
                                                         RealArray.update (vC, 2 * i + 1, RealArray.sub (vIm, i)); cp (i + 1))
                      val () = cp 0
                      val av = applyA vC
                      val bv = case applyBOpt of NONE => vC | SOME fB => fB vC
                      val () = vAxpyC (true, n, ~lamR, ~lamI, bv, av)
                    in vNorm2 (av, 2 * n) end
                  else
                    let
                      val avR = applyA vRe
                      val avI = applyA vIm
                      val bvR = case applyBOpt of NONE => vRe | SOME fB => fB vRe
                      val bvI = case applyBOpt of NONE => vIm | SOME fB => fB vIm
                      fun resSq (i, acc) =
                        if i >= n then Math.sqrt acc
                        else
                          let
                            val br = RealArray.sub (bvR, i)
                            val bi = RealArray.sub (bvI, i)
                            val dr = RealArray.sub (avR, i) - (lamR * br - lamI * bi)
                            val di = RealArray.sub (avI, i) - (lamR * bi + lamI * br)
                          in resSq (i + 1, acc + dr * dr + di * di) end
                    in resSq (0, 0.0) end
                val () = RealArray.update (outRes, j, rn)
                val () = if rn <= tol * Real.max (1.0, cAbs (lamR, lamI)) then nconv := !nconv + 1 else ()
              in
                emit (j + 1)
              end
          val () = emit 0
        in
          {
            values = T.fromVector D.c128 ([kOut], Array.vector outVals),
            vectors = T.fromVector D.c128 ([n, kOut], Array.vector outVecs),
            residuals = T.fromRealVector ([kOut], RealArray.vector outRes),
            iterations = cycles,
            nconv = !nconv,
            converged = (!nconv >= kOut)
          }
        end

      fun cycle (iter : int, startIdx : int) : 'a eigs_result =
        let
          val betaM = arnoldiFrom startIdx
          val (tRe, tIm, zRe, zIm, pKept) =
            if not isCpx then
              let
                val hTen = T.fromRealVector ([m, m], RealArray.vector hRe)
                val {t, z, ...} = Lapack.schurReal hTen
                val tV = T.toRealVector (T.contiguous t)
                val zV = T.toRealVector (T.contiguous z)
                val tA = RealArray.array (m * m, 0.0)
                val zA = RealArray.array (m * m, 0.0)
                val () = RealArray.copyVec {src = tV, dst = tA, di = 0}
                val () = RealArray.copyVec {src = zV, dst = zA, di = 0}
                val pK = reorderSchurReal (m, Int.min (pTarget, m - 1), whichOnMu, tA, zA)
              in
                (tA, RealArray.array (m * m, 0.0), zA, RealArray.array (m * m, 0.0), pK)
              end
            else
              let
                val hTen = T.fromVector D.c128 ([m, m], Vector.tabulate (m * m, fn p =>
                  {re = RealArray.sub (hRe, p), im = RealArray.sub (hIm, p)}))
                val {t, z, ...} = Lapack.schurComplex hTen
                val tV = T.toVector (T.contiguous t)
                val zV = T.toVector (T.contiguous z)
                val tRA = RealArray.array (m * m, 0.0)
                val tIA = RealArray.array (m * m, 0.0)
                val zRA = RealArray.array (m * m, 0.0)
                val zIA = RealArray.array (m * m, 0.0)
                fun cp p =
                  if p >= m * m then ()
                  else
                    let
                      val {re = tr, im = ti} = Vector.sub (tV, p)
                      val {re = zr, im = zi} = Vector.sub (zV, p)
                    in
                      RealArray.update (tRA, p, tr); RealArray.update (tIA, p, ti);
                      RealArray.update (zRA, p, zr); RealArray.update (zIA, p, zi);
                      cp (p + 1)
                    end
                val () = cp 0
                val pK = reorderSchurComplex (m, Int.min (pTarget, m - 1), whichOnMu, tRA, tIA, zRA, zIA)
              in
                (tRA, tIA, zRA, zIA, pK)
              end

          (* Compute residual bound from bottom row of T: bRow = betaM * Z[m-1, 0..pKept-1] *)
          val () =
            let fun fillB j = if j >= pKept then () else
                  (RealArray.update (bRowRe, j, betaM * RealArray.sub (zRe, (m - 1) * m + j));
                   RealArray.update (bRowIm, j, betaM * RealArray.sub (zIm, (m - 1) * m + j));
                   fillB (j + 1))
            in fillB 0 end

          (* Check if top k Ritz pairs have small residual coupling *)
          val maxEst =
            if pKept = 0 then Real.posInf
            else
              let
                fun mx (j, acc) =
                  if j >= Int.min (k, pKept) then acc
                  else
                    let
                      val bMag = cAbs (RealArray.sub (bRowRe, j), RealArray.sub (bRowIm, j))
                      val dMag = Real.max (1.0, cAbs (RealArray.sub (tRe, j * m + j), RealArray.sub (tIm, j * m + j)))
                    in mx (j + 1, Real.max (acc, bMag / dMag)) end
              in mx (0, 0.0) end
          val hScale =
            let
              fun scan (idx, acc) =
                if idx >= m * m then acc
                else scan (idx + 1, Real.max (acc, cAbs (RealArray.sub (hRe, idx), RealArray.sub (hIm, idx))))
            in scan (0, 0.0) end
          val betaSmall = betaM <= 1.0e~13 * hScale orelse betaM <= 1.0e~300
          val nextIter = iter + 1
        in
          if maxEst <= tol orelse betaSmall orelse m = n orelse nextIter >= maxIter then
            let
              val res = finalize (nextIter, pKept, tRe, tIm, zRe, zIm)
            in
              if #converged res orelse betaSmall orelse m = n orelse nextIter >= maxIter then res
              else
                (* Truncate to pKept and restart *)
                let
                  val newV = Array.tabulate (pKept, fn j =>
                    let
                      val v = vZeros (isCpx, n)
                      fun acc i =
                        if i >= m then ()
                        else
                          (vAxpyC (isCpx, n, RealArray.sub (zRe, i * m + j), RealArray.sub (zIm, i * m + j),
                                   Array.sub (vBasis, i), v);
                           acc (i + 1))
                    in acc 0; v end)
                  fun cpV j = if j >= pKept then () else (Array.update (vBasis, j, Array.sub (newV, j)); cpV (j + 1))
                  val () = cpV 0
                  val () =
                    if betaSmall then Array.update (vBasis, pKept, randOrthNew pKept)
                    else
                      let val vP = vClone (fVec, len)
                      in vScaleC (isCpx, n, 1.0 / betaM, 0.0, vP); Array.update (vBasis, pKept, vP) end
                  val () = RealArray.modify (fn _ => 0.0) hRe
                  val () = RealArray.modify (fn _ => 0.0) hIm
                  fun copyT (i, j) =
                    if i >= pKept then ()
                    else if j >= pKept then copyT (i + 1, 0)
                    else
                      (RealArray.update (hRe, i * m + j, RealArray.sub (tRe, i * m + j));
                       RealArray.update (hIm, i * m + j, RealArray.sub (tIm, i * m + j));
                       copyT (i, j + 1))
                  val () = copyT (0, 0)
                  fun copyB j =
                    if j >= pKept then ()
                    else
                      (RealArray.update (hRe, pKept * m + j, RealArray.sub (bRowRe, j));
                       RealArray.update (hIm, pKept * m + j, RealArray.sub (bRowIm, j));
                       copyB (j + 1))
                  val () = copyB 0
                in
                  cycle (nextIter, pKept)
                end
            end
          else
            let
              val newV = Array.tabulate (pKept, fn j =>
                let
                  val v = vZeros (isCpx, n)
                  fun acc i =
                    if i >= m then ()
                    else
                      (vAxpyC (isCpx, n, RealArray.sub (zRe, i * m + j), RealArray.sub (zIm, i * m + j),
                               Array.sub (vBasis, i), v);
                       acc (i + 1))
                in acc 0; v end)
              fun cpV j = if j >= pKept then () else (Array.update (vBasis, j, Array.sub (newV, j)); cpV (j + 1))
              val () = cpV 0
              val vP = vClone (fVec, len)
              val () = vScaleC (isCpx, n, 1.0 / betaM, 0.0, vP)
              val () = Array.update (vBasis, pKept, vP)
              val () = RealArray.modify (fn _ => 0.0) hRe
              val () = RealArray.modify (fn _ => 0.0) hIm
              fun copyT (i, j) =
                if i >= pKept then ()
                else if j >= pKept then copyT (i + 1, 0)
                else
                  (RealArray.update (hRe, i * m + j, RealArray.sub (tRe, i * m + j));
                   RealArray.update (hIm, i * m + j, RealArray.sub (tIm, i * m + j));
                   copyT (i, j + 1))
              val () = copyT (0, 0)
              fun copyB j =
                if j >= pKept then ()
                else
                  (RealArray.update (hRe, pKept * m + j, RealArray.sub (bRowRe, j));
                   RealArray.update (hIm, pKept * m + j, RealArray.sub (bRowIm, j));
                   copyB (j + 1))
              val () = copyB 0
            in
              cycle (nextIter, pKept)
            end
        end
    in
      cycle (0, 0)
    end

  fun validateEigsOpts (n : int, opts : eigs_options, who : string) : unit =
    let val k = #k opts
    in
      if k < 1 orelse k > n then
        E.fail (E.InvalidOption, (who ^ ": k must satisfy 1 <= k <= n, got " ^ Int.toString k))
      else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
        E.fail (E.InvalidOption, (who ^ ": tol must be finite and >= 0"))
      else if #maxIter opts < 1 then
        E.fail (E.InvalidOption, (who ^ ": maxIter must be >= 1"))
      else
        (case #ncv opts of
           NONE => ()
         | SOME c =>
             if (k < n andalso (c <= k orelse c > n)) orelse (k = n andalso c <> n) then
               E.fail (E.InvalidOption,
                 (who ^ ": ncv must satisfy k < ncv <= n (or ncv = n when k = n), got " ^ Int.toString c))
             else ());
      case #sigma opts of
        NONE => ()
      | SOME {re, im} =>
          if Real.isFinite re andalso Real.isFinite im then ()
          else E.fail (E.NonFiniteInput, (who ^ ": non-finite sigma"))
    end

  fun whichGenToStr (w : which_gen) : string =
    case w of
      LM => "LM" | SM => "SM" | LR => "LR" | SR => "SR" | LI => "LI" | SI => "SI"

  fun eigs (opts : eigs_options) {a : 'a M.t, b : 'a M.t option} : 'a eigs_result =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.eigs")
      val nr = M.rows a
      val nc = M.cols a
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseEigen.eigs: matrix A must be square") else ()
      val () = checkFiniteSparse (a, "SparseEigen.eigs")
      val () =
        case b of
          NONE => ()
        | SOME bMat =>
            (S.checkSameDtype (dt, M.dtype bMat);
             if M.rows bMat <> nr orelse M.cols bMat <> nr then
               E.fail (E.DimensionMismatch, "SparseEigen.eigs: B dimensions must match A")
             else checkFiniteSparse (bMat, "SparseEigen.eigs"))
      val () = validateEigsOpts (nr, opts, "SparseEigen.eigs")

      val bk = B.currentBackend ()
      val csr = M.toCsr a
      val hookRes =
        case (b, #sigma opts, D.id dt) of
          (NONE, NONE, D.F64) =>
            if #name bk <> "pure-sml" then
              let
                val nnz = M.nnz csr
                val flops = IntInf.* (IntInf.fromInt 2, IntInf.fromInt nnz)
              in
                if nnz >= #minNnz bk andalso IntInf.>= (flops, #minFlops bk) then
                  let
                    val csr64 = case DS.pack csr of DS.F64 mf => mf | _ => E.fail (E.InvalidDtype, "internal")
                    val desc : B.csr_f64_desc = {
                      nrows = nr, ncols = nc,
                      rowPtr = M.rowPtr csr64, colIdx = M.colIdx csr64, values = M.valuesReal csr64
                    }
                  in
                    #eigsF64 bk {mat = desc, k = #k opts, which = whichGenToStr (#which opts), tol = #tol opts}
                  end
                else NONE
              end
            else NONE
        | _ => NONE
    in
      case hookRes of
        SOME {values, vectors} =>
          let
            val k = #k opts
            val a64 = case DS.pack csr of DS.F64 mf => mf | _ => M.cast D.f64 csr
            val a128 = M.cast D.c128 a64
            val evs = T.toVector (T.contiguous values)
            val resArr = RealArray.array (k, 0.0)
            fun chk j =
              if j >= k then ()
              else
                let
                  val lam = Vector.sub (evs, j)
                  val v = T.slice (vectors, [T.All, T.Idx j])
                  val av = M.matVec (a128, v)
                  val r = T.sub (av, T.mul (T.scalar D.c128 lam, v))
                  val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} r)
                in RealArray.update (resArr, j, rn); chk (j + 1) end
            val () = chk 0
          in
            {
              values = values,
              vectors = vectors,
              residuals = T.fromRealVector ([k], RealArray.vector resArr),
              iterations = 1,
              nconv = k,
              converged = true
            }
          end
      | NONE =>
          let
            fun appMat64 (mat : M.f64) (arr : RealArray.array) : RealArray.array =
              let
                val rv = M.matVecReal (mat, RealArray.vector arr)
                val out = RealArray.array (nr, 0.0)
              in RealArray.copyVec {src = rv, dst = out, di = 0}; out end

            fun appMat128 (mat : M.c128) (arr : RealArray.array) : RealArray.array =
              let val t = valOf (#2 (arrToTen1D (true, nr, arr)))
              in ten1DToArr (true, nr, NONE, SOME (M.matVec (mat, t))) end

            fun solveLu64 (fac : real SL.factor) (arr : RealArray.array) : RealArray.array =
              ten1DToArr (false, nr, SOME (SL.solveVec (fac, T.fromRealVector ([nr], RealArray.vector arr))), NONE)

            fun solveLu128 (fac : D.complex128 SL.factor) (arr : RealArray.array) : RealArray.array =
              ten1DToArr (true, nr, NONE, SOME (SL.solveVec (fac, valOf (#2 (arrToTen1D (true, nr, arr))))))
          in
            case #sigma opts of
              SOME (sigVal as {re = sRe, im = sIm}) =>
                let
                  val liftCpx = isCpx orelse not (Real.== (sIm, 0.0))
                in
                  if not liftCpx then
                    let
                      val a64 = M.cast D.f64 csr
                      val b64 = case b of NONE => M.eye D.f64 nr | SOME bm => M.cast D.f64 (M.toCsr bm)
                      val shifted = M.axpby {alpha = 1.0, a = a64, beta = ~sRe, b = b64}
                      val fac = SL.factorize (SL.analyze SL.defaultOptions shifted, shifted)
                      val appA = appMat64 a64
                      val appBOpt = Option.map (fn _ => appMat64 b64) b
                      val appT =
                        case appBOpt of
                          NONE => solveLu64 fac
                        | SOME fB => (fn v => solveLu64 fac (fB v))
                      fun mapL (mr, mi) =
                        if cAbs (mr, mi) > 1.0e~300 then
                          let val (qr, qi) = cDiv (1.0, 0.0, mr, mi)
                          in (sRe + qr, qi) end
                        else (sRe, 0.0)
                    in
                      krylovSchurCore (false, nr, opts, appA, appBOpt, appT, mapL, #which opts)
                    end
                  else
                    let
                      val a128 = M.cast D.c128 csr
                      val b128 = case b of NONE => M.eye D.c128 nr | SOME bm => M.cast D.c128 (M.toCsr bm)
                      val shifted = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128,
                                             beta = {re = ~sRe, im = ~sIm}, b = b128}
                      val fac = SL.factorize (SL.analyze SL.defaultOptions shifted, shifted)
                      val appA = appMat128 a128
                      val appBOpt = Option.map (fn _ => appMat128 b128) b
                      val appT =
                        case appBOpt of
                          NONE => solveLu128 fac
                        | SOME fB => (fn v => solveLu128 fac (fB v))
                      fun mapL (mr, mi) =
                        if cAbs (mr, mi) > 1.0e~300 then
                          let val (qr, qi) = cDiv (1.0, 0.0, mr, mi)
                          in (sRe + qr, sIm + qi) end
                        else (sRe, sIm)
                      val _ = sigVal
                    in
                      krylovSchurCore (true, nr, opts, appA, appBOpt, appT, mapL, #which opts)
                    end
                end
            | NONE =>
                if not isCpx then
                  let
                    val a64 = M.cast D.f64 csr
                    val appA = appMat64 a64
                  in
                    case b of
                      NONE => krylovSchurCore (false, nr, opts, appA, NONE, appA, fn x => x, #which opts)
                    | SOME bm =>
                        let
                          val b64 = M.cast D.f64 (M.toCsr bm)
                          val facB = SL.factorize (SL.analyze SL.defaultOptions b64, b64)
                        in
                          krylovSchurCore (false, nr, opts, appA, SOME (appMat64 b64),
                                           fn v => solveLu64 facB (appA v), fn x => x, #which opts)
                        end
                  end
                else
                  let
                    val a128 = M.cast D.c128 csr
                    val appA = appMat128 a128
                  in
                    case b of
                      NONE => krylovSchurCore (true, nr, opts, appA, NONE, appA, fn x => x, #which opts)
                    | SOME bm =>
                        let
                          val b128 = M.cast D.c128 (M.toCsr bm)
                          val facB = SL.factorize (SL.analyze SL.defaultOptions b128, b128)
                        in
                          krylovSchurCore (true, nr, opts, appA, SOME (appMat128 b128),
                                           fn v => solveLu128 facB (appA v), fn x => x, #which opts)
                        end
                  end
          end
    end

  fun eigsOp (opts : eigs_options) {a = op1 : 'a LO.t} : 'a eigs_result =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseEigen.eigsOp")
      val (nr, nc) = LO.shape op1
      val () = if nr <> nc then E.fail (E.NotSquare, "SparseEigen.eigsOp: operator must be square") else ()
      val () = validateEigsOpts (nr, opts, "SparseEigen.eigsOp")
      val kryOpts = {
        rtol = Real.min (1.0e~12, #tol opts * 1.0e~2),
        atol = 0.0, maxIter = Int.max (200, 2 * nr), restart = 30, outerK = 3,
        s = 4, ell = 2, damp = 0.0, btol = 1.0e~12, conlim = 1.0e12,
        precondSide = SK.Left, callback = NONE
      }
    in
      case #sigma opts of
        NONE =>
          if not isCpx then
            let
              val o64 = opToF64 op1
              fun appA arr = ten1DToArr (false, nr, SOME (LO.matvec (o64, T.fromRealVector ([nr], RealArray.vector arr))), NONE)
            in
              krylovSchurCore (false, nr, opts, appA, NONE, appA, fn x => x, #which opts)
            end
          else
            let
              val o128 = opToC128 op1
              fun appA arr = ten1DToArr (true, nr, NONE, SOME (LO.matvec (o128, valOf (#2 (arrToTen1D (true, nr, arr))))))
            in
              krylovSchurCore (true, nr, opts, appA, NONE, appA, fn x => x, #which opts)
            end
      | SOME {re = sRe, im = sIm} =>
          let val liftCpx = isCpx orelse not (Real.== (sIm, 0.0))
          in
            if not liftCpx then
              let
                val o64 = opToF64 op1
                val shifted = LO.shift (o64, sRe)
                fun appA arr = ten1DToArr (false, nr, SOME (LO.matvec (o64, T.fromRealVector ([nr], RealArray.vector arr))), NONE)
                fun appT arr =
                  let val res = SK.gmres kryOpts {a = shifted, b = T.fromRealVector ([nr], RealArray.vector arr),
                                                  x0 = NONE, precond = NONE}
                  in ten1DToArr (false, nr, SOME (#solution res), NONE) end
                fun mapL (mr, mi) =
                  if cAbs (mr, mi) > 1.0e~300 then
                    let val (qr, qi) = cDiv (1.0, 0.0, mr, mi) in (sRe + qr, qi) end
                  else (sRe, 0.0)
              in
                krylovSchurCore (false, nr, opts, appA, NONE, appT, mapL, #which opts)
              end
            else
              let
                val o128 =
                  if isCpx then opToC128 op1
                  else
                    let val o64 = opToF64 op1
                    in LO.fromFn D.c128 {
                         shape = (nr, nr),
                         matvec = fn x =>
                           let
                             val xr = T.realPartC128 x
                             val xi = T.imagPartC128 x
                           in T.makeComplex128 (LO.matvec (o64, xr), LO.matvec (o64, xi)) end,
                         rmatvec = NONE, matmat = NONE, rmatmat = NONE
                       }
                    end
                val shifted = LO.shift (o128, {re = sRe, im = sIm})
                fun appA arr = ten1DToArr (true, nr, NONE, SOME (LO.matvec (o128, valOf (#2 (arrToTen1D (true, nr, arr))))))
                fun appT arr =
                  let val res = SK.gmres kryOpts {a = shifted, b = valOf (#2 (arrToTen1D (true, nr, arr))),
                                                  x0 = NONE, precond = NONE}
                  in ten1DToArr (true, nr, NONE, SOME (#solution res)) end
                fun mapL (mr, mi) =
                  if cAbs (mr, mi) > 1.0e~300 then
                    let val (qr, qi) = cDiv (1.0, 0.0, mr, mi) in (sRe + qr, sIm + qi) end
                  else (sRe, sIm)
              in
                krylovSchurCore (true, nr, opts, appA, NONE, appT, mapL, #which opts)
              end
          end
    end

  (* ---- 4. svds / svdsOp (Thick-Restart Golub-Kahan-Lanczos) ---- *)

  fun svdsCore (dt : 'a D.dtype, isCpx : bool, mRows : int, nCols : int, opts : svds_options,
                appA : RealArray.array -> RealArray.array,
                appAH : RealArray.array -> RealArray.array) : 'a svds_result =
    let
      val k = #k opts
      val tol = #tol opts
      val maxIter = #maxIter opts
      val minDim = Int.min (mRows, nCols)
      val lDim =
        case #ncv opts of
          SOME c => c
        | NONE => Int.min (minDim, Int.max (2 * k + 1, 20))
      val _ = S.validateDenseBytes L.default D.c128 (lDim, lDim)
      val _ = S.validateDenseBytes L.default dt (Int.max (mRows, nCols), lDim)
      val lenM = vLen (isCpx, mRows)
      val lenN = vLen (isCpx, nCols)
      val rng = ref (Random.fromSeed (if #seed opts = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else #seed opts))

      fun randUnitN () =
        let
          val v = vZeros (isCpx, nCols)
          fun fill i = if i >= lenN then () else (RealArray.update (v, i, randReal rng); fill (i + 1))
          val () = fill 0
          val nrm = vNorm2 (v, lenN)
        in
          if nrm > 1.0e~300 then (vScaleC (isCpx, nCols, 1.0 / nrm, 0.0, v); v)
          else (RealArray.update (v, 0, 1.0); v)
        end

      val uBasis = Array.tabulate (lDim, fn _ => vZeros (isCpx, 0))
      val vBasis = Array.tabulate (lDim + 1, fn _ => vZeros (isCpx, 0))
      val () = Array.update (vBasis, 0, randUnitN ())

      fun orthoVec (basis : RealArray.array array, jMax : int, dim : int, w : RealArray.array) : unit =
        let
          fun pass () =
            let fun lp i = if i >= jMax then () else
                  let val bi = Array.sub (basis, i); val (dr, di) = vDotC (isCpx, dim, bi, w)
                  in vAxpyC (isCpx, dim, ~dr, ~di, bi, w); lp (i + 1) end
            in lp 0 end
        in pass (); pass () end

      fun randOrth (basis : RealArray.array array, jMax : int, dim : int) : RealArray.array =
        let
          val len = vLen (isCpx, dim)
          fun tryDraw attempt =
            let
              val v = vZeros (isCpx, dim)
              fun fill i = if i >= len then () else (RealArray.update (v, i, randReal rng); fill (i + 1))
              val () = fill 0
              val () = orthoVec (basis, jMax, dim, v)
              val nrm = vNorm2 (v, len)
            in
              if nrm > 1.0e~12 then (vScaleC (isCpx, dim, 1.0 / nrm, 0.0, v); v)
              else if attempt < 8 then tryDraw (attempt + 1)
              else v
            end
        in tryDraw 0 end

      val bRe = RealArray.array (lDim * lDim, 0.0)
      val bIm = RealArray.array (lDim * lDim, 0.0)
      val keepSig = RealArray.array (lDim, 0.0)
      val keepRhoR = RealArray.array (lDim, 0.0)
      val keepRhoI = RealArray.array (lDim, 0.0)

      fun gklFrom (startIdx : int) : real =
        let
          (* At j = startIdx: compute u[startIdx] from v[startIdx], then iterate j = startIdx .. lDim - 1 *)
          val vS = Array.sub (vBasis, startIdx)
          val w0 = appA vS
          val () =
            if startIdx > 0 then
              let
                fun subRho i =
                  if i >= startIdx then ()
                  else
                    (vAxpyC (isCpx, mRows, ~(RealArray.sub (keepRhoR, i)), ~(RealArray.sub (keepRhoI, i)),
                             Array.sub (uBasis, i), w0);
                     subRho (i + 1))
              in subRho 0 end
            else ()
          val () = orthoVec (uBasis, startIdx, mRows, w0)
          val alpha0 = vNorm2 (w0, lenM)
          val () =
            if alpha0 <= 1.0e~13 then
              Array.update (uBasis, startIdx, randOrth (uBasis, startIdx, mRows))
            else
              let val u0 = vClone (w0, lenM)
              in vScaleC (isCpx, mRows, 1.0 / alpha0, 0.0, u0); Array.update (uBasis, startIdx, u0) end
          val () = RealArray.update (bRe, startIdx * lDim + startIdx, alpha0)

          fun step j =
            let
              val uj = Array.sub (uBasis, j)
              val r = appAH uj
              val () =
                if j = startIdx andalso startIdx > 0 then
                  let
                    val aj = RealArray.sub (bRe, j * lDim + j)
                  in
                    vAxpyC (isCpx, nCols, ~aj, 0.0, Array.sub (vBasis, j), r)
                  end
                else
                  let val aj = RealArray.sub (bRe, j * lDim + j)
                  in vAxpyC (isCpx, nCols, ~aj, 0.0, Array.sub (vBasis, j), r) end
              val () = orthoVec (vBasis, j + 1, nCols, r)
              val beta = vNorm2 (r, lenN)
              val () =
                if beta <= 1.0e~13 then
                  Array.update (vBasis, j + 1, randOrth (vBasis, j + 1, nCols))
                else
                  let val vNext = vClone (r, lenN)
                  in vScaleC (isCpx, nCols, 1.0 / beta, 0.0, vNext); Array.update (vBasis, j + 1, vNext) end
            in
              if j + 1 >= lDim then beta
              else
                let
                  val () = RealArray.update (bRe, j * lDim + (j + 1), beta)
                  val vj1 = Array.sub (vBasis, j + 1)
                  val w = appA vj1
                  val () = vAxpyC (isCpx, mRows, ~beta, 0.0, uj, w)
                  val () = orthoVec (uBasis, j + 1, mRows, w)
                  val alphaNext = vNorm2 (w, lenM)
                  val () = RealArray.update (bRe, (j + 1) * lDim + (j + 1), alphaNext)
                  val () =
                    if alphaNext <= 1.0e~13 then
                      Array.update (uBasis, j + 1, randOrth (uBasis, j + 1, mRows))
                    else
                      let val uNext = vClone (w, lenM)
                      in vScaleC (isCpx, mRows, 1.0 / alphaNext, 0.0, uNext); Array.update (uBasis, j + 1, uNext) end
                in
                  step (j + 1)
                end
            end
        in
          step startIdx
        end

      val pKeep = Int.min (lDim - 1, Int.max (k + 2, lDim div 2))

      fun pickSvdIdxs (count : int) : int list =
        case #which opts of
          SvdLargest => List.tabulate (count, fn i => i)
        | SvdSmallest => List.tabulate (count, fn i => lDim - 1 - i)

      fun finalize (cycles : int, sVals : RealVector.vector, uMatRe : RealArray.array, uMatIm : RealArray.array,
                    vhMatRe : RealArray.array, vhMatIm : RealArray.array) : 'a svds_result =
        let
          val sel = Vector.fromList (pickSvdIdxs k)
          val outS = RealArray.array (k, 0.0)
          val outRes = RealArray.array (k, 0.0)
          val outU = RealArray.array (vLen (isCpx, mRows * k), 0.0)
          val outVh = RealArray.array (vLen (isCpx, k * nCols), 0.0)
          val nconv = ref 0

          fun emit j =
            if j >= k then ()
            else
              let
                val col = Vector.sub (sel, j)
                val sigVal = RealVector.sub (sVals, col)
                val () = RealArray.update (outS, j, sigVal)
                (* u_j = sum_i uBasis[i] * P[i, col] *)
                val uj = vZeros (isCpx, mRows)
                fun accU i =
                  if i >= lDim then ()
                  else
                    (vAxpyC (isCpx, mRows, RealArray.sub (uMatRe, i * lDim + col),
                             RealArray.sub (uMatIm, i * lDim + col), Array.sub (uBasis, i), uj);
                     accU (i + 1))
                val () = accU 0
                val un = vNorm2 (uj, lenM)
                val () = if un > 1.0e~300 then vScaleC (isCpx, mRows, 1.0 / un, 0.0, uj) else ()
                (* v_j = sum_i vBasis[i] * conj(Vh[col, i]) *)
                val vj = vZeros (isCpx, nCols)
                fun accV i =
                  if i >= lDim then ()
                  else
                    (vAxpyC (isCpx, nCols, RealArray.sub (vhMatRe, col * lDim + i),
                             ~(RealArray.sub (vhMatIm, col * lDim + i)), Array.sub (vBasis, i), vj);
                     accV (i + 1))
                val () = accV 0
                val vn = vNorm2 (vj, lenN)
                val () = if vn > 1.0e~300 then vScaleC (isCpx, nCols, 1.0 / vn, 0.0, vj) else ()
                (* Compute true residual sqrt(||A v - s u||^2 + ||A^H u - s v||^2) *)
                val av = appA vj
                val () = vAxpyC (isCpx, mRows, ~sigVal, 0.0, uj, av)
                val ahu = appAH uj
                val () = vAxpyC (isCpx, nCols, ~sigVal, 0.0, vj, ahu)
                val r1 = vNorm2 (av, lenM)
                val r2 = vNorm2 (ahu, lenN)
                val rn = S.hypot (r1, r2)
                val () = RealArray.update (outRes, j, rn)
                val () = if rn <= tol * Real.max (1.0, sigVal) then nconv := !nconv + 1 else ()
                fun cpU i =
                  if i >= mRows then ()
                  else
                    (if not isCpx then RealArray.update (outU, i * k + j, RealArray.sub (uj, i))
                     else
                       (RealArray.update (outU, 2 * (i * k + j), RealArray.sub (uj, 2 * i));
                        RealArray.update (outU, 2 * (i * k + j) + 1, RealArray.sub (uj, 2 * i + 1)));
                     cpU (i + 1))
                fun cpVh c =
                  if c >= nCols then ()
                  else
                    (if not isCpx then RealArray.update (outVh, j * nCols + c, RealArray.sub (vj, c))
                     else
                       (RealArray.update (outVh, 2 * (j * nCols + c), RealArray.sub (vj, 2 * c));
                        RealArray.update (outVh, 2 * (j * nCols + c) + 1, ~(RealArray.sub (vj, 2 * c + 1))));
                     cpVh (c + 1))
              in
                cpU 0;
                cpVh 0;
                emit (j + 1)
              end
          val () = emit 0
          val uTen =
            if not isCpx then
              castOutVecs (dt, false, mRows, k, SOME (T.fromRealVector ([mRows, k], RealArray.vector outU)), NONE)
            else
              let val cv = Vector.tabulate (mRows * k, fn p =>
                    {re = RealArray.sub (outU, 2 * p), im = RealArray.sub (outU, 2 * p + 1)})
              in castOutVecs (dt, true, mRows, k, NONE, SOME (T.fromVector D.c128 ([mRows, k], cv))) end
          val vhTen =
            if not isCpx then
              castOutVecs (dt, false, k, nCols, SOME (T.fromRealVector ([k, nCols], RealArray.vector outVh)), NONE)
            else
              let val cv = Vector.tabulate (k * nCols, fn p =>
                    {re = RealArray.sub (outVh, 2 * p), im = RealArray.sub (outVh, 2 * p + 1)})
              in castOutVecs (dt, true, k, nCols, NONE, SOME (T.fromVector D.c128 ([k, nCols], cv))) end
        in
          {
            u = uTen,
            s = T.fromRealVector ([k], RealArray.vector outS),
            vh = vhTen,
            residuals = T.fromRealVector ([k], RealArray.vector outRes),
            iterations = cycles,
            nconv = !nconv,
            converged = (!nconv >= k)
          }
        end

      fun cycle (iter : int, startIdx : int) : 'a svds_result =
        let
          val betaLast = gklFrom startIdx
          val (sV, uRe, uIm, vhRe, vhIm) =
            if not isCpx then
              let
                val bTen = T.fromRealVector ([lDim, lDim], RealArray.vector bRe)
                val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} bTen
                val uV = T.toRealVector (T.contiguous u)
                val vhV = T.toRealVector (T.contiguous vh)
                val uRA = RealArray.array (lDim * lDim, 0.0)
                val vhRA = RealArray.array (lDim * lDim, 0.0)
              in
                RealArray.copyVec {src = uV, dst = uRA, di = 0};
                RealArray.copyVec {src = vhV, dst = vhRA, di = 0};
                (T.toRealVector (T.contiguous s), uRA, RealArray.array (lDim * lDim, 0.0),
                 vhRA, RealArray.array (lDim * lDim, 0.0))
              end
            else
              let
                val bTen = T.fromVector D.c128 ([lDim, lDim], Vector.tabulate (lDim * lDim, fn p =>
                  {re = RealArray.sub (bRe, p), im = RealArray.sub (bIm, p)}))
                val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} bTen
                val uV = T.toVector (T.contiguous u)
                val vhV = T.toVector (T.contiguous vh)
                val uRA = RealArray.array (lDim * lDim, 0.0)
                val uIA = RealArray.array (lDim * lDim, 0.0)
                val vhRA = RealArray.array (lDim * lDim, 0.0)
                val vhIA = RealArray.array (lDim * lDim, 0.0)
                fun cp p =
                  if p >= lDim * lDim then ()
                  else
                    let
                      val {re = ur, im = ui} = Vector.sub (uV, p)
                      val {re = vr, im = vi} = Vector.sub (vhV, p)
                    in
                      RealArray.update (uRA, p, ur); RealArray.update (uIA, p, ui);
                      RealArray.update (vhRA, p, vr); RealArray.update (vhIA, p, vi);
                      cp (p + 1)
                    end
                val () = cp 0
              in
                (T.toRealVector (T.contiguous s), uRA, uIA, vhRA, vhIA)
              end

          val selK = pickSvdIdxs k
          val estConv = List.all (fn col =>
            let
              val sigVal = RealVector.sub (sV, col)
              val est = betaLast * cAbs (RealArray.sub (uRe, (lDim - 1) * lDim + col),
                                         RealArray.sub (uIm, (lDim - 1) * lDim + col))
            in est <= tol * Real.max (1.0, sigVal) end) selK
          val nextIter = iter + 1
        in
          if estConv orelse lDim = minDim orelse nextIter >= maxIter then
            let val res = finalize (nextIter, sV, uRe, uIm, vhRe, vhIm)
            in
              if #converged res orelse lDim = minDim orelse nextIter >= maxIter then res
              else
                let
                  val pSel = pickSvdIdxs pKeep
                  val newU = Array.tabulate (pKeep, fn j =>
                    let
                      val col = List.nth (pSel, j)
                      val u = vZeros (isCpx, mRows)
                      fun acc i = if i >= lDim then () else
                            (vAxpyC (isCpx, mRows, RealArray.sub (uRe, i * lDim + col),
                                     RealArray.sub (uIm, i * lDim + col), Array.sub (uBasis, i), u);
                             acc (i + 1))
                    in acc 0; u end)
                  val newV = Array.tabulate (pKeep, fn j =>
                    let
                      val col = List.nth (pSel, j)
                      val v = vZeros (isCpx, nCols)
                      fun acc i = if i >= lDim then () else
                            (vAxpyC (isCpx, nCols, RealArray.sub (vhRe, col * lDim + i),
                                     ~(RealArray.sub (vhIm, col * lDim + i)), Array.sub (vBasis, i), v);
                             acc (i + 1))
                    in acc 0; v end)
                  fun cpUV j =
                    if j >= pKeep then ()
                    else
                      let val col = List.nth (pSel, j)
                      in
                        Array.update (uBasis, j, Array.sub (newU, j));
                        Array.update (vBasis, j, Array.sub (newV, j));
                        RealArray.update (keepSig, j, RealVector.sub (sV, col));
                        RealArray.update (keepRhoR, j, betaLast * RealArray.sub (uRe, (lDim - 1) * lDim + col));
                        RealArray.update (keepRhoI, j, ~(betaLast * RealArray.sub (uIm, (lDim - 1) * lDim + col)));
                        cpUV (j + 1)
                      end
                  val () = cpUV 0
                  val () = Array.update (vBasis, pKeep, Array.sub (vBasis, lDim))
                  val () = RealArray.modify (fn _ => 0.0) bRe
                  val () = RealArray.modify (fn _ => 0.0) bIm
                  fun fillB j =
                    if j >= pKeep then ()
                    else
                      (RealArray.update (bRe, j * lDim + j, RealArray.sub (keepSig, j));
                       RealArray.update (bRe, j * lDim + pKeep, RealArray.sub (keepRhoR, j));
                       RealArray.update (bIm, j * lDim + pKeep, RealArray.sub (keepRhoI, j));
                       fillB (j + 1))
                  val () = fillB 0
                in
                  cycle (nextIter, pKeep)
                end
            end
          else
            let
              val pSel = pickSvdIdxs pKeep
              val newU = Array.tabulate (pKeep, fn j =>
                let
                  val col = List.nth (pSel, j)
                  val u = vZeros (isCpx, mRows)
                  fun acc i = if i >= lDim then () else
                        (vAxpyC (isCpx, mRows, RealArray.sub (uRe, i * lDim + col),
                                 RealArray.sub (uIm, i * lDim + col), Array.sub (uBasis, i), u);
                         acc (i + 1))
                in acc 0; u end)
              val newV = Array.tabulate (pKeep, fn j =>
                let
                  val col = List.nth (pSel, j)
                  val v = vZeros (isCpx, nCols)
                  fun acc i = if i >= lDim then () else
                        (vAxpyC (isCpx, nCols, RealArray.sub (vhRe, col * lDim + i),
                                 ~(RealArray.sub (vhIm, col * lDim + i)), Array.sub (vBasis, i), v);
                         acc (i + 1))
                in acc 0; v end)
              fun cpUV j =
                if j >= pKeep then ()
                else
                  let val col = List.nth (pSel, j)
                  in
                    Array.update (uBasis, j, Array.sub (newU, j));
                    Array.update (vBasis, j, Array.sub (newV, j));
                    RealArray.update (keepSig, j, RealVector.sub (sV, col));
                    RealArray.update (keepRhoR, j, betaLast * RealArray.sub (uRe, (lDim - 1) * lDim + col));
                    RealArray.update (keepRhoI, j, ~(betaLast * RealArray.sub (uIm, (lDim - 1) * lDim + col)));
                    cpUV (j + 1)
                  end
              val () = cpUV 0
              val () = Array.update (vBasis, pKeep, Array.sub (vBasis, lDim))
              val () = RealArray.modify (fn _ => 0.0) bRe
              val () = RealArray.modify (fn _ => 0.0) bIm
              fun fillB j =
                if j >= pKeep then ()
                else
                  (RealArray.update (bRe, j * lDim + j, RealArray.sub (keepSig, j));
                   RealArray.update (bRe, j * lDim + pKeep, RealArray.sub (keepRhoR, j));
                   RealArray.update (bIm, j * lDim + pKeep, RealArray.sub (keepRhoI, j));
                   fillB (j + 1))
              val () = fillB 0
            in
              cycle (nextIter, pKeep)
            end
        end
    in
      cycle (0, 0)
    end

  fun validateSvdsOpts (m : int, n : int, opts : svds_options, who : string) : unit =
    let
      val minDim = Int.min (m, n)
      val k = #k opts
    in
      if k < 1 orelse k > minDim then
        E.fail (E.InvalidOption,
          (who ^ ": k must satisfy 1 <= k <= min(m, n) (" ^ Int.toString minDim ^ "), got " ^ Int.toString k))
      else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
        E.fail (E.InvalidOption, (who ^ ": tol must be finite and >= 0"))
      else if #maxIter opts < 1 then
        E.fail (E.InvalidOption, (who ^ ": maxIter must be >= 1"))
      else
        case #ncv opts of
          NONE => ()
        | SOME c =>
            if (k < minDim andalso (c <= k orelse c > minDim)) orelse (k = minDim andalso c <> minDim) then
              E.fail (E.InvalidOption,
                (who ^ ": ncv must satisfy k < ncv <= min(m, n) (or ncv = min(m, n) when k = min(m, n))"))
            else ()
    end

  fun svds (opts : svds_options) (a : 'a M.t) : 'a svds_result =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.svds")
      val (m, n) = M.shape a
      val () = checkFiniteSparse (a, "SparseEigen.svds")
      val () = validateSvdsOpts (m, n, opts, "SparseEigen.svds")
      val csr = M.toCsr a
    in
      if not isCpx then
        let
          val a64 = M.cast D.f64 csr
          fun appA arr =
            let val rv = M.matVecReal (a64, RealArray.vector arr)
                val out = RealArray.array (m, 0.0)
            in RealArray.copyVec {src = rv, dst = out, di = 0}; out end
          fun appAH arr =
            let val rv = M.matVecTReal (a64, RealArray.vector arr)
                val out = RealArray.array (n, 0.0)
            in RealArray.copyVec {src = rv, dst = out, di = 0}; out end
        in
          svdsCore (dt, false, m, n, opts, appA, appAH)
        end
      else
        let
          val a128 = M.cast D.c128 csr
          fun appA arr = ten1DToArr (true, m, NONE, SOME (M.matVec (a128, valOf (#2 (arrToTen1D (true, n, arr))))))
          fun appAH arr = ten1DToArr (true, n, NONE, SOME (M.matVecH (a128, valOf (#2 (arrToTen1D (true, m, arr))))))
        in
          svdsCore (dt, true, m, n, opts, appA, appAH)
        end
    end

  fun svdsOp (opts : svds_options) (op1 : 'a LO.t) : 'a svds_result =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseEigen.svdsOp")
      val (m, n) = LO.shape op1
      val () = validateSvdsOpts (m, n, opts, "SparseEigen.svdsOp")
    in
      if not isCpx then
        let
          val o64 = opToF64 op1
          val _ = LO.rmatvec (o64, T.zeros D.f64 [m])
          fun appA arr = ten1DToArr (false, m, SOME (LO.matvec (o64, T.fromRealVector ([n], RealArray.vector arr))), NONE)
          fun appAH arr = ten1DToArr (false, n, SOME (LO.rmatvec (o64, T.fromRealVector ([m], RealArray.vector arr))), NONE)
        in
          svdsCore (dt, false, m, n, opts, appA, appAH)
        end
      else
        let
          val o128 = opToC128 op1
          val _ = LO.rmatvec (o128, T.zeros D.c128 [m])
          fun appA arr = ten1DToArr (true, m, NONE, SOME (LO.matvec (o128, valOf (#2 (arrToTen1D (true, n, arr))))))
          fun appAH arr = ten1DToArr (true, n, NONE, SOME (LO.rmatvec (o128, valOf (#2 (arrToTen1D (true, m, arr))))))
        in
          svdsCore (dt, true, m, n, opts, appA, appAH)
        end
    end

  (* ---- 5. Randomized Sparse SVD (Halko-Martinsson-Tropp 2011) ---- *)

  fun svdsRandomized {k : int, oversampling : int, nPowerIter : int, seed : Word64.word} (a : 'a M.t)
      : {u : 'a T.t, s : T.f64, vh : 'a T.t} =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.svdsRandomized")
      val (m, n) = M.shape a
      val minDim = Int.min (m, n)
      val () =
        if k < 1 orelse k > minDim then
          E.fail (E.InvalidOption, "SparseEigen.svdsRandomized: k must be in [1, min(m, n)]")
        else if oversampling < 0 orelse nPowerIter < 0 then
          E.fail (E.InvalidOption, "SparseEigen.svdsRandomized: oversampling and nPowerIter must be >= 0")
        else ()
      val () = checkFiniteSparse (a, "SparseEigen.svdsRandomized")
      val l = Int.min (minDim, k + oversampling)
      val csr = M.toCsr a
      val rng = ref (Random.fromSeed (if seed = 0w0 then 0wx9E3779B97F4A7C15 else seed))
    in
      if not isCpx then
        let
          val a64 = M.cast D.f64 csr
          val omega = T.fromRealVector ([n, l], RealVector.tabulate (n * l, fn _ => randReal rng))
          val y0 = M.matMulDense (a64, omega)
          val {q = q0, ...} = Lapack.qr {mode = Lapack.QrReduced} y0
          fun powerLoop (it, q) =
            if it >= nPowerIter then q
            else
              let
                val z = M.matMulDenseT (a64, q)
                val {q = qz, ...} = Lapack.qr {mode = Lapack.QrReduced} z
                val y = M.matMulDense (a64, qz)
                val {q = qNext, ...} = Lapack.qr {mode = Lapack.QrReduced} y
              in powerLoop (it + 1, qNext) end
          val qFinal = powerLoop (0, q0)
          (* B = Q^T A -> B^T = A^T Q -> B = (A^T Q)^T *)
          val bMat = T.transpose2d (M.matMulDenseT (a64, qFinal))
          val {u = uHat, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} bMat
          val uFull = Blas.matmul (qFinal, uHat)
          val uK = T.slice (uFull, [T.All, T.Range {start = SOME 0, stop = SOME k, step = NONE}])
          val sK = T.slice (s, [T.Range {start = SOME 0, stop = SOME k, step = NONE}])
          val vhK = T.slice (vh, [T.Range {start = SOME 0, stop = SOME k, step = NONE}, T.All])
        in
          {
            u = castOutVecs (dt, false, m, k, SOME (T.contiguous uK), NONE),
            s = T.contiguous sK,
            vh = castOutVecs (dt, false, k, n, SOME (T.contiguous vhK), NONE)
          }
        end
      else
        let
          val a128 = M.cast D.c128 csr
          val omega = T.fromVector D.c128 ([n, l], Vector.tabulate (n * l, fn _ =>
            {re = randReal rng, im = randReal rng}))
          val y0 = M.matMulDense (a128, omega)
          val {q = q0, ...} = Lapack.qr {mode = Lapack.QrReduced} y0
          fun powerLoop (it, q) =
            if it >= nPowerIter then q
            else
              let
                val z = M.matMulDenseH (a128, q)
                val {q = qz, ...} = Lapack.qr {mode = Lapack.QrReduced} z
                val y = M.matMulDense (a128, qz)
                val {q = qNext, ...} = Lapack.qr {mode = Lapack.QrReduced} y
              in powerLoop (it + 1, qNext) end
          val qFinal = powerLoop (0, q0)
          val bMat = T.conj (T.transpose2d (M.matMulDenseH (a128, qFinal)))
          val {u = uHat, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} bMat
          val uFull = Blas.matmul (qFinal, uHat)
          val uK = T.slice (uFull, [T.All, T.Range {start = SOME 0, stop = SOME k, step = NONE}])
          val sK = T.slice (s, [T.Range {start = SOME 0, stop = SOME k, step = NONE}])
          val vhK = T.slice (vh, [T.Range {start = SOME 0, stop = SOME k, step = NONE}, T.All])
        in
          {
            u = castOutVecs (dt, true, m, k, NONE, SOME (T.contiguous uK)),
            s = T.contiguous sK,
            vh = castOutVecs (dt, true, k, n, NONE, SOME (T.contiguous vhK))
          }
        end
    end

  (* ---- 6. Power Iteration, Inverse Iteration & Subspace Iteration ---- *)

  fun powerIteration {tol : real, maxIter : int, seed : Word64.word} (op1 : 'a LO.t)
      : {value : real, vector : 'a T.t, iterations : int, converged : bool} =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseEigen.powerIteration")
      val (nr, nc) = LO.shape op1
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseEigen.powerIteration: operator must be square")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          E.fail (E.InvalidOption, "SparseEigen.powerIteration: tol must be finite and >= 0")
        else if maxIter < 1 then
          E.fail (E.InvalidOption, "SparseEigen.powerIteration: maxIter must be >= 1")
        else ()
    in
      if nr = 0 then
        {value = 0.0, vector = T.zeros dt [0], iterations = 0, converged = true}
      else
        let
          val rng = ref (Random.fromSeed (if seed = 0w0 then 0wx9E3779B97F4A7C15 else seed))
          val len = vLen (isCpx, nr)
          val v0 = vZeros (isCpx, nr)
          val () =
            let fun fill i = if i >= len then () else (RealArray.update (v0, i, randReal rng); fill (i + 1))
            in fill 0 end
          val n0 = vNorm2 (v0, len)
          val () = if n0 > 1.0e~300 then vScaleC (isCpx, nr, 1.0 / n0, 0.0, v0) else RealArray.update (v0, 0, 1.0)
          val o64Opt = if not isCpx then SOME (opToF64 op1) else NONE
          val o128Opt = if isCpx then SOME (opToC128 op1) else NONE
          fun appA arr =
            if not isCpx then
              ten1DToArr (false, nr, SOME (LO.matvec (valOf o64Opt, T.fromRealVector ([nr], RealArray.vector arr))), NONE)
            else
              ten1DToArr (true, nr, NONE, SOME (LO.matvec (valOf o128Opt, valOf (#2 (arrToTen1D (true, nr, arr))))))

          fun arrToOutVec (vec : RealArray.array) : 'a T.t =
            if not isCpx then
              let val tf = T.fromRealVector ([nr], RealArray.vector vec)
              in case D.id dt of D.F64 => DT.unpackExn dt (DT.F64 tf) | _ => T.cast dt tf end
            else
              let val tc = valOf (#2 (arrToTen1D (true, nr, vec)))
              in case D.id dt of D.C128 => DT.unpackExn dt (DT.C128 tc) | _ => T.cast dt tc end

          fun loop (iter, v) =
            let
              val w = appA v
              val wn = vNorm2 (w, len)
              val nextIt = iter + 1
            in
              if wn <= 1.0e~300 then
                {value = 0.0, vector = arrToOutVec v, iterations = nextIt, converged = true}
              else
                let
                  val (rayR, _) = vDotC (isCpx, nr, v, w)
                  val res = vClone (w, len)
                  val () = vAxpyC (isCpx, nr, ~rayR, 0.0, v, res)
                  val rn = vNorm2 (res, len)
                  val scale = Real.max (wn, Real.abs rayR)
                  val conv = rn <= tol * scale
                in
                  if conv orelse nextIt >= maxIter then
                    {value = rayR, vector = arrToOutVec v, iterations = nextIt, converged = conv}
                  else
                    let
                      val vNext = vClone (w, len)
                      val () = vScaleC (isCpx, nr, 1.0 / wn, 0.0, vNext)
                    in
                      loop (nextIt, vNext)
                    end
                end
            end
        in
          loop (0, v0)
        end
    end

  fun inverseIteration {shift : real, tol : real, maxIter : int, seed : Word64.word} (a : 'a M.t)
      : {value : real, vector : 'a T.t, iterations : int, converged : bool} =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparseEigen.inverseIteration")
      val (nr, nc) = M.shape a
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseEigen.inverseIteration: matrix must be square")
        else if not (Real.isFinite shift) then
          E.fail (E.NonFiniteInput, "SparseEigen.inverseIteration: non-finite shift")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          E.fail (E.InvalidOption, "SparseEigen.inverseIteration: tol must be finite and >= 0")
        else if maxIter < 1 then
          E.fail (E.InvalidOption, "SparseEigen.inverseIteration: maxIter must be >= 1")
        else ()
      val () = checkFiniteSparse (a, "SparseEigen.inverseIteration")
    in
      if nr = 0 then {value = shift, vector = T.zeros dt [0], iterations = 0, converged = true}
      else
        let
          val csr = M.toCsr a
          val rng = ref (Random.fromSeed (if seed = 0w0 then 0wx9E3779B97F4A7C15 else seed))
          val len = vLen (isCpx, nr)
          val v0 = vZeros (isCpx, nr)
          val () =
            let fun fill i = if i >= len then () else (RealArray.update (v0, i, randReal rng); fill (i + 1))
            in fill 0 end
          val n0 = vNorm2 (v0, len)
          val () = if n0 > 1.0e~300 then vScaleC (isCpx, nr, 1.0 / n0, 0.0, v0) else RealArray.update (v0, 0, 1.0)
          val (normA, appA, solveShifted) =
            if not isCpx then
              let
                val a64 = M.cast D.f64 csr
                val shifted = M.axpby {alpha = 1.0, a = a64, beta = ~shift, b = M.eye D.f64 nr}
                val fac = SL.factorize (SL.analyze SL.defaultOptions shifted, shifted)
                fun fA arr =
                  let val rv = M.matVecReal (a64, RealArray.vector arr)
                      val out = RealArray.array (nr, 0.0)
                  in RealArray.copyVec {src = rv, dst = out, di = 0}; out end
                fun fS arr =
                  ten1DToArr (false, nr, SOME (SL.solveVec (fac, T.fromRealVector ([nr], RealArray.vector arr))), NONE)
              in
                (M.normInf a64, fA, fS)
              end
            else
              let
                val a128 = M.cast D.c128 csr
                val shifted = M.axpby {alpha = {re = 1.0, im = 0.0}, a = a128,
                                       beta = {re = ~shift, im = 0.0}, b = M.eye D.c128 nr}
                val fac = SL.factorize (SL.analyze SL.defaultOptions shifted, shifted)
                fun fA arr =
                  ten1DToArr (true, nr, NONE, SOME (M.matVec (a128, valOf (#2 (arrToTen1D (true, nr, arr))))))
                fun fS arr =
                  ten1DToArr (true, nr, NONE, SOME (SL.solveVec (fac, valOf (#2 (arrToTen1D (true, nr, arr))))))
              in
                (M.normInf a128, fA, fS)
              end

          fun arrToOutVec (vec : RealArray.array) : 'a T.t =
            if not isCpx then
              let val tf = T.fromRealVector ([nr], RealArray.vector vec)
              in case D.id dt of D.F64 => DT.unpackExn dt (DT.F64 tf) | _ => T.cast dt tf end
            else
              let val tc = valOf (#2 (arrToTen1D (true, nr, vec)))
              in case D.id dt of D.C128 => DT.unpackExn dt (DT.C128 tc) | _ => T.cast dt tc end

          fun loop (iter, v) =
            let
              val w = solveShifted v
              val wn = vNorm2 (w, len)
              val nextIt = iter + 1
              val vNext =
                if wn > 1.0e~300 then
                  let val vn = vClone (w, len)
                  in vScaleC (isCpx, nr, 1.0 / wn, 0.0, vn); vn end
                else v
              val av = appA vNext
              val (rayR, _) = vDotC (isCpx, nr, vNext, av)
              val res = vClone (av, len)
              val () = vAxpyC (isCpx, nr, ~rayR, 0.0, vNext, res)
              val rn = vNorm2 (res, len)
              val scale = Real.max (normA, Real.abs rayR)
              val conv = rn <= tol * scale
            in
              if conv orelse nextIt >= maxIter orelse wn <= 1.0e~300 then
                {value = rayR, vector = arrToOutVec vNext, iterations = nextIt, converged = conv}
              else
                loop (nextIt, vNext)
            end
        in
          loop (0, v0)
        end
    end

  fun subspaceIteration {k : int, tol : real, maxIter : int, seed : Word64.word} (op1 : 'a LO.t)
      : 'a eigsh_result =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseEigen.subspaceIteration")
      val (nr, nc) = LO.shape op1
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseEigen.subspaceIteration: operator must be square")
        else if k < 1 orelse k > nr then
          E.fail (E.InvalidOption, "SparseEigen.subspaceIteration: k must be in [1, n]")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          E.fail (E.InvalidOption, "SparseEigen.subspaceIteration: tol must be finite and >= 0")
        else if maxIter < 1 then
          E.fail (E.InvalidOption, "SparseEigen.subspaceIteration: maxIter must be >= 1")
        else ()
      val rng = ref (Random.fromSeed (if seed = 0w0 then 0wx9E3779B97F4A7C15 else seed))
      val o64Opt = if not isCpx then SOME (opToF64 op1) else NONE
      val o128Opt = if isCpx then SOME (opToC128 op1) else NONE
      val l = Int.min (nr, k + Int.max (4, k))
    in
      if not isCpx then
        let
          val o64 = valOf o64Opt
          val x0 = T.fromRealVector ([nr, l], RealVector.tabulate (nr * l, fn _ => randReal rng))
          val {q = qInit, ...} = Lapack.qr {mode = Lapack.QrReduced} x0
          fun loop (iter, q) =
            let
              val aq = LO.matmat (o64, q)
              val h = Blas.matmul (T.transpose2d q, aq)
              val hSym = T.mul (T.scalar D.f64 0.5, T.add (h, T.transpose2d h))
              val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} hSym
              val qRitz = Blas.matmul (q, vectors)
              val aqRitz = Blas.matmul (aq, vectors)
              val evalV = T.toRealVector (T.contiguous values)
              val topKIdxs = sortIndicesBy (fn (i, j) =>
                Real.abs (RealVector.sub (evalV, i)) > Real.abs (RealVector.sub (evalV, j))) l
              val selK = List.take (topKIdxs, k)
              val outEvalArr = RealArray.array (k, 0.0)
              val resArr = RealArray.array (k, 0.0)
              val nconv = ref 0
              val outCols = ref ([] : T.f64 list)
              fun chk (j, []) = ()
                | chk (j, idx :: rest) =
                    let
                      val lam = RealVector.sub (evalV, idx)
                      val avj = T.slice (aqRitz, [T.All, T.Idx idx])
                      val qj = T.slice (qRitz, [T.All, T.Idx idx])
                      val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false}
                                        (T.sub (avj, T.mul (T.scalar D.f64 lam, qj))))
                    in
                      RealArray.update (outEvalArr, j, lam);
                      RealArray.update (resArr, j, rn);
                      outCols := qj :: !outCols;
                      if rn <= tol * Real.max (1.0, Real.abs lam) then nconv := !nconv + 1 else ();
                      chk (j + 1, rest)
                    end
              val () = chk (0, selK)
              val nextIt = iter + 1
            in
              if !nconv >= k orelse nextIt >= maxIter then
                let
                  val qOut = T.stack {axis = 1} (List.rev (!outCols))
                in
                  {
                    values = T.fromRealVector ([k], RealArray.vector outEvalArr),
                    vectors = castOutVecs (dt, false, nr, k, SOME qOut, NONE),
                    residuals = T.fromRealVector ([k], RealArray.vector resArr),
                    iterations = nextIt,
                    nconv = !nconv,
                    converged = (!nconv >= k)
                  }
                end
              else
                let val {q = qNext, ...} = Lapack.qr {mode = Lapack.QrReduced} aqRitz
                in loop (nextIt, qNext) end
            end
        in
          loop (0, qInit)
        end
      else
        let
          val o128 = valOf o128Opt
          val x0 = T.fromVector D.c128 ([nr, l], Vector.tabulate (nr * l, fn _ =>
            {re = randReal rng, im = randReal rng}))
          val {q = qInit, ...} = Lapack.qr {mode = Lapack.QrReduced} x0
          fun loop (iter, q) =
            let
              val aq = LO.matmat (o128, q)
              val h = Blas.matmul (T.conj (T.transpose2d q), aq)
              val hHerm = T.mul (T.scalar D.c128 {re = 0.5, im = 0.0},
                                 T.add (h, T.conj (T.transpose2d h)))
              val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} hHerm
              val qRitz = Blas.matmul (q, vectors)
              val aqRitz = Blas.matmul (aq, vectors)
              val evalV = T.toRealVector (T.contiguous values)
              val topKIdxs = sortIndicesBy (fn (i, j) =>
                Real.abs (RealVector.sub (evalV, i)) > Real.abs (RealVector.sub (evalV, j))) l
              val selK = List.take (topKIdxs, k)
              val outEvalArr = RealArray.array (k, 0.0)
              val resArr = RealArray.array (k, 0.0)
              val nconv = ref 0
              val outCols = ref ([] : T.c128 list)
              fun chk (j, []) = ()
                | chk (j, idx :: rest) =
                    let
                      val lam = RealVector.sub (evalV, idx)
                      val avj = T.slice (aqRitz, [T.All, T.Idx idx])
                      val qj = T.slice (qRitz, [T.All, T.Idx idx])
                      val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false}
                                        (T.sub (avj, T.mul (T.scalar D.c128 {re = lam, im = 0.0}, qj))))
                    in
                      RealArray.update (outEvalArr, j, lam);
                      RealArray.update (resArr, j, rn);
                      outCols := qj :: !outCols;
                      if rn <= tol * Real.max (1.0, Real.abs lam) then nconv := !nconv + 1 else ();
                      chk (j + 1, rest)
                    end
              val () = chk (0, selK)
              val nextIt = iter + 1
            in
              if !nconv >= k orelse nextIt >= maxIter then
                let
                  val qOut = T.stack {axis = 1} (List.rev (!outCols))
                in
                  {
                    values = T.fromRealVector ([k], RealArray.vector outEvalArr),
                    vectors = castOutVecs (dt, true, nr, k, NONE, SOME qOut),
                    residuals = T.fromRealVector ([k], RealArray.vector resArr),
                    iterations = nextIt,
                    nconv = !nconv,
                    converged = (!nconv >= k)
                  }
                end
              else
                let val {q = qNext, ...} = Lapack.qr {mode = Lapack.QrReduced} aqRitz
                in loop (nextIt, qNext) end
            end
        in
          loop (0, qInit)
        end
    end

  (* ---- FEAST Contour-Integration Subspace Eigensolver (`F12` `f12j*`) ---- *)

  datatype feast_quadrature =
      FeastGaussLegendre
    | FeastTrapezoidal
    | FeastZolotarev

  datatype feast_contour =
      FeastInterval of {emin : real, emax : real}
    | FeastEllipse of {center : D.complex128, rx : real, ry : real, angle : real}
    | FeastPolygon of D.complex128 list

  datatype feast_linear_solver =
      FeastDirectLu
    | FeastDirectLdlt
    | FeastIterative of {tol : real, maxIter : int, restart : int}

  type feast_options = {
    m0 : int,
    numNodes : int,
    quadrature : feast_quadrature,
    linearSolver : feast_linear_solver,
    tol : real,
    maxIter : int,
    adaptive : bool,
    seed : Word64.word,
    limits : L.t
  }

  val defaultFeastOptions : feast_options = {
    m0 = 12,
    numNodes = 8,
    quadrature = FeastGaussLegendre,
    linearSolver = FeastDirectLu,
    tol = 1.0e~10,
    maxIter = 20,
    adaptive = true,
    seed = (0wxF12EA5701234567 : Word64.word),
    limits = L.default
  }

  type 'a feast_hermitian_result = {
    values : T.f64,
    vectors : 'a T.t,
    residuals : T.f64,
    count : int,
    subspaceDim : int,
    iterations : int,
    converged : bool
  }

  type feast_general_result = {
    values : T.c128,
    vectors : T.c128,
    residuals : T.f64,
    count : int,
    subspaceDim : int,
    iterations : int,
    converged : bool
  }

  (* Exact Gauss-Legendre nodes and weights on [-1, 1] via Newton-Raphson on P_n(x). *)
  fun gaussLegendreNodes (n : int) : (real * real) vector =
    let
      val m = (n + 1) div 2
      val xs = RealArray.array (n, 0.0)
      val ws = RealArray.array (n, 0.0)
      fun evalLeg (x : real) : real * real =
        let
          fun lp (k, p0, p1) =
            if k > n then (p1, Real.fromInt n * (x * p1 - p0) / (x * x - 1.0))
            else
              let
                val kf = Real.fromInt k
                val p2 = ((2.0 * kf - 1.0) * x * p1 - (kf - 1.0) * p0) / kf
              in
                lp (k + 1, p1, p2)
              end
        in
          if n = 1 then (x, 1.0) else lp (2, 1.0, x)
        end
      fun solveRoot (x, it) =
        if it >= 30 then x
        else
          let
            val (pv, dpv) = evalLeg x
            val dx = pv / dpv
            val x' = x - dx
          in
            if Real.abs dx <= 1.0e~15 * Real.max (1.0, Real.abs x') then x'
            else solveRoot (x', it + 1)
          end
      fun loop i =
        if i >= m then ()
        else
          let
            val x0 = Math.cos (Math.pi * (Real.fromInt i + 0.75) / (Real.fromInt n + 0.5))
            val r = solveRoot (x0, 0)
            val (_, dpr) = evalLeg r
            val w = 2.0 / ((1.0 - r * r) * dpr * dpr)
          in
            RealArray.update (xs, i, ~r);
            RealArray.update (ws, i, w);
            RealArray.update (xs, n - 1 - i, r);
            RealArray.update (ws, n - 1 - i, w);
            loop (i + 1)
          end
      val () = loop 0
    in
      Vector.tabulate (n, fn i => (RealArray.sub (xs, i), RealArray.sub (ws, i)))
    end

  (* AGM and Landen transformation for Jacobi elliptic functions sn(u, k) / cn(u, k)
     given complementary modulus b0 = k' = sqrt(1 - k^2) directly without cancellation. *)
  fun ellipAgmFromB (b0 : real) : real * (real * real) vector =
    let
      fun lp (a, b, acc, it) =
        if it >= 40 orelse Real.abs (a - b) <= 1.0e~15 * a then
          let val rev = List.rev ((a, b) :: acc)
          in (Math.pi / (2.0 * a), Vector.fromList rev) end
        else
          lp (0.5 * (a + b), Math.sqrt (a * b), (a, b) :: acc, it + 1)
    in
      lp (1.0, b0, [], 0)
    end

  fun jacobiSnCn (u : real, seq : (real * real) vector) : real * real =
    let
      val n = Vector.length seq - 1
      fun pow2 (k, acc) = if k <= 0 then acc else pow2 (k - 1, acc * 2.0)
      val phi0 = pow2 (n, 1.0) * (#1 (Vector.sub (seq, n))) * u
      fun back (i, phi) =
        if i <= 0 then phi
        else
          let
            val (ap, bp) = Vector.sub (seq, i - 1)
            val ci = 0.5 * (ap - bp)
            val ai = #1 (Vector.sub (seq, i))
            val arg = Real.max (~1.0, Real.min (1.0, (ci / ai) * Math.sin phi))
          in
            back (i - 1, 0.5 * (phi + Math.asin arg))
          end
      val phiF = back (n, phi0)
    in
      (Math.sin phiF, Math.cos phiF)
    end

  (* Zolotarev optimal rational filter nodes and weights on upper half-circle for [emin, emax]. *)
  fun zolotarevUpperHalf (ne : int, emin : real, emax : real) : (D.complex128 * D.complex128) vector =
    let
      val center = 0.5 * (emin + emax)
      val radius = 0.5 * (emax - emin)
      val kp = if ne <= 4 then 0.1 else if ne <= 8 then 0.05 else 0.02
      val l = kp * kp
      val (kVal, seq) = ellipAgmFromB l
      val cOdd = Array.array (ne, 0.0)
      val cEven = Array.array (Int.max (0, ne - 1), 0.0)
      fun fill j =
        if j >= 2 * ne then ()
        else
          let
            val u = Real.fromInt j * kVal / Real.fromInt (2 * ne)
            val (sn, cn) = jacobiSnCn (u, seq)
            val ratio = sn / cn
            val cw = (l * l) * (ratio * ratio) / (kp * kp)
          in
            if j mod 2 = 1 then Array.update (cOdd, j div 2, cw)
            else Array.update (cEven, j div 2 - 1, cw);
            fill (j + 1)
          end
      val () = fill 1
      val aArr = Array.array (ne, 0.0)
      fun compA j =
        if j >= ne then ()
        else
          let
            val cj = Array.sub (cOdd, j)
            fun prodNum (i, acc) =
              if i >= ne - 1 then acc
              else prodNum (i + 1, acc * (~cj + Array.sub (cEven, i)))
            fun prodDen (i, acc) =
              if i >= ne then acc
              else if i = j then prodDen (i + 1, acc)
              else prodDen (i + 1, acc * (~cj + Array.sub (cOdd, i)))
          in
            Array.update (aArr, j, prodNum (0, 1.0) / prodDen (0, 1.0));
            compA (j + 1)
          end
      val () = compA 0
      (* Normalize D on geometric grid [kp, 1/kp] *)
      val nGrid = 120
      val logLo = Math.ln kp
      val logHi = Math.ln (1.0 / kp)
      fun evalS x =
        let
          fun lp (j, acc) =
            if j >= ne then acc
            else lp (j + 1, acc + Array.sub (aArr, j) * x / (x * x + Array.sub (cOdd, j)))
        in lp (0, 0.0) end
      fun minMax (i, lo, hi) =
        if i > nGrid then (lo, hi)
        else
          let
            val t = Real.fromInt i / Real.fromInt nGrid
            val v = evalS (Math.exp (logLo + t * (logHi - logLo)))
          in
            minMax (i + 1, Real.min (lo, v), Real.max (hi, v))
          end
      val v0 = evalS kp
      val (vMin, vMax) = minMax (1, v0, v0)
      val dScale = 2.0 / (vMin + vMax)
    in
      Vector.tabulate (ne, fn j =>
        let
          val yj = Math.sqrt (Array.sub (cOdd, j))
          val aj = Array.sub (aArr, j)
          val denom = yj * yj + 1.0
          val zetaRe = (yj * yj - 1.0) / denom
          val zetaIm = (2.0 * yj) / denom
          val z = {re = center + radius * zetaRe, im = radius * zetaIm}
          (* wj = -0.5 * dScale * aj * radius / (1 + i*yj)^2 *)
          val (sqR, sqI) = cMul (1.0, yj, 1.0, yj)
          val (wr, wi) = cDiv (~0.5 * dScale * aj * radius, 0.0, sqR, sqI)
        in
          (z, {re = wr, im = wi})
        end)
    end

  fun validateContour (contour : feast_contour, who : string) : unit =
    case contour of
      FeastInterval {emin, emax} =>
        if not (Real.isFinite emin andalso Real.isFinite emax) orelse emin >= emax then
          E.fail (E.InvalidOption, who ^ ": FeastInterval requires finite emin < emax")
        else ()
    | FeastEllipse {center, rx, ry, angle} =>
        if not (Real.isFinite (#re center) andalso Real.isFinite (#im center)
                andalso Real.isFinite rx andalso Real.isFinite ry andalso Real.isFinite angle)
           orelse rx <= 0.0 orelse ry <= 0.0 then
          E.fail (E.InvalidOption, who ^ ": FeastEllipse requires finite center, angle, and rx, ry > 0")
        else ()
    | FeastPolygon verts =>
        if List.length verts < 3 then
          E.fail (E.InvalidOption, who ^ ": FeastPolygon requires at least 3 vertices")
        else
          List.app (fn v =>
            if not (Real.isFinite (#re v) andalso Real.isFinite (#im v)) then
              E.fail (E.InvalidOption, who ^ ": FeastPolygon vertices must be finite")
            else ()) verts

  fun validateFeastOptions (opts : feast_options, n : int, who : string) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if #m0 opts < 1 then
        E.fail (E.InvalidOption, who ^ ": m0 must be >= 1")
      else if #numNodes opts < 1 then
        E.fail (E.InvalidOption, who ^ ": numNodes must be >= 1")
      else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
        E.fail (E.InvalidOption, who ^ ": tol must be finite and >= 0")
      else if #maxIter opts < 1 then
        E.fail (E.InvalidOption, who ^ ": maxIter must be >= 1")
      else
        case #linearSolver opts of
          FeastIterative {tol, maxIter, restart} =>
            if not (Real.isFinite tol) orelse tol < 0.0 orelse maxIter < 1 orelse restart < 1 then
              E.fail (E.InvalidOption, who ^ ": invalid FeastIterative options")
            else ()
        | _ => ();
      let
        val mEff = Int.min (n, #m0 opts)
        val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt mEff), IntInf.fromInt 16)
      in
        if IntInf.> (bytes, #maxDenseBytes (#limits opts)) then
          E.fail (E.LimitExceeded, who ^ ": FEAST subspace exceeds maxDenseBytes")
        else if #m0 opts > #maxDim (#limits opts) then
          E.fail (E.LimitExceeded, who ^ ": FEAST m0 exceeds maxDim")
        else ()
      end
    end

  (* Build upper-half contour nodes for real interval [emin, emax] (conjugate-pair symmetric). *)
  fun hermitianHalfNodes (quad : feast_quadrature, ne : int, emin : real, emax : real)
      : (D.complex128 * D.complex128) vector =
    let
      val c = 0.5 * (emin + emax)
      val r = 0.5 * (emax - emin)
    in
      case quad of
        FeastZolotarev => zolotarevUpperHalf (ne, emin, emax)
      | FeastGaussLegendre =>
          let val gl = gaussLegendreNodes ne
          in
            Vector.tabulate (ne, fn k =>
              let
                val (xk, wk) = Vector.sub (gl, k)
                val theta = 0.5 * Math.pi * (1.0 + xk)
                val co = Math.cos theta
                val si = Math.sin theta
                val z = {re = c + r * co, im = r * si}
                val w = {re = 0.25 * wk * r * co, im = 0.25 * wk * r * si}
              in (z, w) end)
          end
      | FeastTrapezoidal =>
          Vector.tabulate (ne, fn k =>
            let
              val theta = Math.pi * (Real.fromInt k + 0.5) / Real.fromInt ne
              val co = Math.cos theta
              val si = Math.sin theta
              val z = {re = c + r * co, im = r * si}
              val w = {re = (r * co) / Real.fromInt (2 * ne), im = (r * si) / Real.fromInt (2 * ne)}
            in (z, w) end)
    end

  (* Build full closed contour nodes and weights for general FEAST. *)
  fun generalContourNodes (quad : feast_quadrature, numNodes : int, contour : feast_contour)
      : (D.complex128 * D.complex128) vector =
    case contour of
      FeastInterval {emin, emax} =>
        let
          val half = hermitianHalfNodes (quad, numNodes, emin, emax)
          val ne = Vector.length half
        in
          Vector.tabulate (2 * ne, fn k =>
            if k < ne then Vector.sub (half, k)
            else
              let val (z, w) = Vector.sub (half, k - ne)
              in ({re = #re z, im = ~(#im z)}, {re = #re w, im = ~(#im w)}) end)
        end
    | FeastEllipse {center, rx, ry, angle} =>
        let
          val nTot = Int.max (2, numNodes)
          val ca = Math.cos angle
          val sa = Math.sin angle
        in
          case quad of
            FeastTrapezoidal =>
              Vector.tabulate (nTot, fn k =>
                let
                  val theta = 2.0 * Math.pi * (Real.fromInt k + 0.5) / Real.fromInt nTot
                  val ct = Math.cos theta
                  val st = Math.sin theta
                  val lx = rx * ct
                  val ly = ry * st
                  val z = {re = #re center + ca * lx - sa * ly,
                           im = #im center + sa * lx + ca * ly}
                  (* z'(theta) = e^{i*angle} (-rx sin t + i ry cos t); w = z'(t) / (i * nTot) *)
                  val dlx = ~rx * st
                  val dly = ry * ct
                  val dzr = ca * dlx - sa * dly
                  val dzi = sa * dlx + ca * dly
                  val w = {re = dzi / Real.fromInt nTot, im = ~dzr / Real.fromInt nTot}
                in (z, w) end)
          | _ =>
              let
                val gl = gaussLegendreNodes nTot
              in
                Vector.tabulate (nTot, fn k =>
                  let
                    val (xk, wk) = Vector.sub (gl, k)
                    val theta = Math.pi * (1.0 + xk)
                    val ct = Math.cos theta
                    val st = Math.sin theta
                    val lx = rx * ct
                    val ly = ry * st
                    val z = {re = #re center + ca * lx - sa * ly,
                             im = #im center + sa * lx + ca * ly}
                    (* dtheta = pi dx => dz/(2*pi*i) = z'(theta) * dx / (2*i) *)
                    val dlx = ~rx * st
                    val dly = ry * ct
                    val dzr = ca * dlx - sa * dly
                    val dzi = sa * dlx + ca * dly
                    val w = {re = 0.5 * wk * dzi, im = ~0.5 * wk * dzr}
                  in (z, w) end)
              end
        end
    | FeastPolygon verts =>
        let
          val vVec = Vector.fromList verts
          val nEdges = Vector.length vVec
          val perEdge = Int.max (2, numNodes)
          val gl = gaussLegendreNodes perEdge
          val invFourPi = 1.0 / (4.0 * Math.pi)
        in
          Vector.tabulate (nEdges * perEdge, fn idx =>
            let
              val e = idx div perEdge
              val k = idx mod perEdge
              val v0 = Vector.sub (vVec, e)
              val v1 = Vector.sub (vVec, (e + 1) mod nEdges)
              val (xk, wk) = Vector.sub (gl, k)
              val t = 0.5 * (1.0 + xk)
              val dr = #re v1 - #re v0
              val di = #im v1 - #im v0
              val z = {re = #re v0 + t * dr, im = #im v0 + t * di}
              (* w = wk * (v1 - v0) / (4*pi*i) = wk * (di - i*dr) / (4*pi) *)
              val w = {re = wk * di * invFourPi, im = ~wk * dr * invFourPi}
            in (z, w) end)
        end

  fun inContour (contour : feast_contour, lam : D.complex128) : bool =
    case contour of
      FeastInterval {emin, emax} =>
        #re lam >= emin andalso #re lam <= emax
    | FeastEllipse {center, rx, ry, angle} =>
        let
          val dx = #re lam - #re center
          val dy = #im lam - #im center
          val ca = Math.cos angle
          val sa = Math.sin angle
          val u = ca * dx + sa * dy
          val v = ~sa * dx + ca * dy
          val q = (u / rx) * (u / rx) + (v / ry) * (v / ry)
        in
          q <= 1.0 + 1.0e~12
        end
    | FeastPolygon verts =>
        (* Ray-casting point-in-polygon test *)
        let
          val px = #re lam
          val py = #im lam
          val vVec = Vector.fromList verts
          val m = Vector.length vVec
          fun lp (i, inside) =
            if i >= m then inside
            else
              let
                val a = Vector.sub (vVec, i)
                val b = Vector.sub (vVec, (i + 1) mod m)
                val ay = #im a
                val by = #im b
                val crosses =
                  ((ay > py) <> (by > py))
                  andalso (px < (#re b - #re a) * (py - ay) / (by - ay) + #re a)
              in
                lp (i + 1, if crosses then not inside else inside)
              end
        in
          lp (0, false)
        end

  fun checkSymmetricOrHermitian (isCpx : bool, a : 'a M.t, who : string) : unit =
    let
      val tol = 1.0e~10 * Real.max (1.0, M.normMax a)
    in
      if not isCpx then
        if M.isSymmetric {tol = tol} a then ()
        else E.fail (E.NotSymmetric, who ^ ": matrix must be symmetric")
      else
        if M.isHermitian {tol = tol} a then ()
        else E.fail (E.NotHermitian, who ^ ": matrix must be Hermitian")
    end

  fun makeShiftedSolver (solverKind : feast_linear_solver, lim : L.t,
                         a128 : M.c128, b128 : M.c128, z : D.complex128)
      : (T.c128 -> T.c128) * (T.c128 -> T.c128) =
    let
      val shifted = M.axpby {alpha = z, a = b128, beta = {re = ~1.0, im = 0.0}, b = a128}
      val n = M.rows a128
      fun makeLu () =
        let
          val luOpts : SL.options = {
            ordering = O.Amd,
            btf = true,
            equilibrate = true,
            pivTol = 0.1,
            refineSteps = 1,
            limits = lim
          }
          val fac = SL.factorize (SL.analyze luOpts shifted, shifted)
        in
          (fn rhs => SL.solveDense (fac, rhs),
           fn rhs => SL.solveH (fac, rhs))
        end
    in
      case solverKind of
        FeastDirectLu => makeLu ()
      | FeastDirectLdlt =>
          if Real.abs (#im z) <= 1.0e~15 andalso M.isHermitian {tol = 1.0e~10 * Real.max (1.0, M.normMax shifted)} shifted then
            (let
               val ldOpts : SLD.options = {
                 mode = SLD.LdltIndefinite,
                 ordering = O.Amd,
                 pivTol = 0.6403882032022076,
                 refineSteps = 1,
                 limits = lim
               }
               val fac = SLD.factorize (SLD.analyze ldOpts shifted, shifted)
               fun slv rhs = SLD.solveDense (fac, rhs)
             in
               (slv, slv)
             end
             handle E.Error {code = E.NotHermitian, ...} => makeLu ())
          else makeLu ()
      | FeastIterative {tol, maxIter, restart} =>
          let
            val kOpts : SK.options = {
              rtol = tol, atol = 0.0, maxIter = maxIter, restart = restart,
              outerK = 3, s = 4, ell = 2, damp = 0.0, btol = tol, conlim = 1.0e8,
              precondSide = SK.Left, callback = NONE
            }
            val opS = LO.fromSparse shifted
            val opSH = LO.fromSparse (M.adjoint shifted)
            fun solveCols (opM : D.complex128 LO.t) (rhs : T.c128) : T.c128 =
              let
                val mCols = List.nth (T.shape rhs, 1)
                val cols = List.tabulate (mCols, fn j =>
                  let val bj = T.contiguous (T.slice (rhs, [T.All, T.Idx j]))
                  in #solution (SK.gmres kOpts {a = opM, b = bj, x0 = NONE, precond = NONE}) end)
              in
                if mCols = 0 then T.zeros D.c128 [n, 0]
                else T.stack {axis = 1} cols
              end
          in
            (solveCols opS, solveCols opSH)
          end
    end

  fun rankRevealBasisReal (q : T.f64) : T.f64 * int =
    let
      val {u, s, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} q
      val sv = T.toRealVector (T.contiguous s)
      val m = RealVector.length sv
      val s0 = if m > 0 then RealVector.sub (sv, 0) else 0.0
    in
      if m = 0 orelse s0 <= 1.0e~300 then (T.zeros D.f64 [List.nth (T.shape q, 0), 0], 0)
      else
        let
          val thresh = 1.0e~13 * s0
          fun cnt (i, c) =
            if i >= m then c
            else if RealVector.sub (sv, i) > thresh then cnt (i + 1, c + 1)
            else c
          val r = cnt (0, 0)
          val ur = T.contiguous (T.slice (u, [T.All, T.Range {start = SOME 0, stop = SOME r, step = NONE}]))
        in
          (ur, r)
        end
    end

  fun rankRevealBasisCpx (q : T.c128) : T.c128 * int =
    let
      val {u, s, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} q
      val sv = T.toRealVector (T.contiguous s)
      val m = RealVector.length sv
      val s0 = if m > 0 then RealVector.sub (sv, 0) else 0.0
    in
      if m = 0 orelse s0 <= 1.0e~300 then (T.zeros D.c128 [List.nth (T.shape q, 0), 0], 0)
      else
        let
          val thresh = 1.0e~13 * s0
          fun cnt (i, c) =
            if i >= m then c
            else if RealVector.sub (sv, i) > thresh then cnt (i + 1, c + 1)
            else c
          val r = cnt (0, 0)
          val ur = T.contiguous (T.slice (u, [T.All, T.Range {start = SOME 0, stop = SOME r, step = NONE}]))
        in
          (ur, r)
        end
    end

  fun feastHermitianCore (who : string, opts : feast_options, a : 'a M.t, bOpt : 'a M.t option,
                          emin : real, emax : real) : 'a feast_hermitian_result =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, who)
      val n = M.rows a
      val () =
        if M.cols a <> n then E.fail (E.NotSquare, who ^ ": matrix a must be square")
        else ()
      val () = checkFiniteSparse (a, who)
      val () = checkSymmetricOrHermitian (isCpx, a, who)
      val () =
        case bOpt of
          NONE => ()
        | SOME b =>
            let
              val () = S.checkSameDtype (dt, M.dtype b)
              val () =
                if M.rows b <> n orelse M.cols b <> n then
                  E.fail (E.DimensionMismatch, who ^ ": b shape must match a")
                else ()
              val () = checkFiniteSparse (b, who)
            in
              checkSymmetricOrHermitian (isCpx, b, who)
            end
      val () = validateContour (FeastInterval {emin = emin, emax = emax}, who)
      val () = validateFeastOptions (opts, n, who)
    in
      if n = 0 then
        {
          values = T.zeros D.f64 [0],
          vectors = T.zeros dt [0, 0],
          residuals = T.zeros D.f64 [0],
          count = 0, subspaceDim = 0, iterations = 0, converged = true
        }
      else
        let
          val a128 = M.cast D.c128 a
          val b128 = case bOpt of SOME b => M.cast D.c128 b | NONE => M.eye D.c128 n
          val halfNodes = hermitianHalfNodes (#quadrature opts, #numNodes opts, emin, emax)
          val ne = Vector.length halfNodes
          val solvers = Vector.tabulate (ne, fn k =>
            let val (zk, wk) = Vector.sub (halfNodes, k)
                val (slv, slvH) = makeShiftedSolver (#linearSolver opts, #limits opts, a128, b128, zk)
            in (wk, slv, slvH) end)
          val normA = M.normInf a
          val normB = case bOpt of SOME b => M.normInf b | NONE => 1.0
          val rng = ref (Random.fromSeed (if #seed opts = 0w0 then 0wxF12EA5701234567 else #seed opts))
          val m0Init = Int.min (n, #m0 opts)
          val lim = #limits opts

          fun checkSubspaceLim mCur =
            let
              val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt mCur), IntInf.fromInt 16)
            in
              if IntInf.> (bytes, #maxDenseBytes lim) then
                E.fail (E.LimitExceeded, who ^ ": adapted FEAST subspace exceeds maxDenseBytes")
              else ()
            end
        in
          if not isCpx then
            let
              val a64 = M.cast D.f64 a
              val b64Opt = Option.map (M.cast D.f64) bOpt
              fun randBlock mCur =
                T.fromRealVector ([n, mCur], RealVector.tabulate (n * mCur, fn _ => randReal rng))
              fun applyB64 y =
                case b64Opt of SOME b64 => M.matMulDense (b64, y) | NONE => y
              fun projectQ (y : T.f64, mCur : int) : T.f64 =
                let
                  val by = applyB64 y
                  val byRv = T.toRealVector (T.contiguous by)
                  val byC = T.fromVector D.c128 ([n, mCur], Vector.tabulate (n * mCur, fn idx =>
                    {re = RealVector.sub (byRv, idx), im = 0.0}))
                  val qArr = RealArray.array (n * mCur, 0.0)
                  fun loopK k =
                    if k >= ne then ()
                    else
                      let
                        val (wk, slv, _) = Vector.sub (solvers, k)
                        val xk = T.toVector (T.contiguous (slv byC))
                        val wr = #re wk
                        val wi = #im wk
                        fun acc idx =
                          if idx >= n * mCur then ()
                          else
                            let val {re, im} = Vector.sub (xk, idx)
                            in
                              RealArray.update (qArr, idx,
                                RealArray.sub (qArr, idx) + 2.0 * (wr * re - wi * im));
                              acc (idx + 1)
                            end
                      in
                        acc 0; loopK (k + 1)
                      end
                  val () = loopK 0
                in
                  T.fromRealVector ([n, mCur], RealArray.vector qArr)
                end
              fun loop (iter : int, mCur : int, y : T.f64) : 'a feast_hermitian_result =
                let
                  val q = projectQ (y, mCur)
                  val qNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} q)
                  val yNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} y)
                in
                  if qNorm <= 1.0e~13 * Real.max (1.0, yNorm) andalso iter >= 2 then
                    {
                      values = T.zeros D.f64 [0],
                      vectors = castOutVecs (dt, false, n, 0, SOME (T.zeros D.f64 [n, 0]), NONE),
                      residuals = T.zeros D.f64 [0],
                      count = 0, subspaceDim = mCur, iterations = iter, converged = true
                    }
                  else
                    let
                      val (u, r) = rankRevealBasisReal q
                    in
                      if r = 0 then
                        {
                          values = T.zeros D.f64 [0],
                          vectors = castOutVecs (dt, false, n, 0, SOME (T.zeros D.f64 [n, 0]), NONE),
                          residuals = T.zeros D.f64 [0],
                          count = 0, subspaceDim = mCur, iterations = iter, converged = true
                        }
                      else
                        let
                          val au = M.matMulDense (a64, u)
                          val aq0 = Blas.matmul (T.transpose2d u, au)
                          val aq = T.mul (T.scalar D.f64 0.5, T.add (aq0, T.transpose2d aq0))
                          val (vals, vecs) =
                            case b64Opt of
                              NONE =>
                                let val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} aq
                                in (values, vectors) end
                            | SOME b64 =>
                                let
                                  val bu = M.matMulDense (b64, u)
                                  val bq0 = Blas.matmul (T.transpose2d u, bu)
                                  val bq = T.mul (T.scalar D.f64 0.5, T.add (bq0, T.transpose2d bq0))
                                  val {values, vectors} =
                                    Lapack.eighGen {uplo = Lapack.Lower, itype = Lapack.AxEqLambdaBx} (aq, bq)
                                in (values, vectors) end
                          val xRitz = Blas.matmul (u, vecs)
                          val axRitz = Blas.matmul (au, vecs)
                          val bxRitz =
                            case b64Opt of
                              NONE => xRitz
                            | SOME b64 => M.matMulDense (b64, xRitz)
                          val evalV = T.toRealVector (T.contiguous vals)
                          (* Filter eigenvalues inside [emin, emax] *)
                          fun collectIn (j, acc) =
                            if j >= r then List.rev acc
                            else
                              let val lam = RealVector.sub (evalV, j)
                              in
                                if lam >= emin andalso lam <= emax then collectIn (j + 1, (j, lam) :: acc)
                                else collectIn (j + 1, acc)
                              end
                          val inList = collectIn (0, [])
                          val mIn = List.length inList
                          val resPairs = List.map (fn (j, lam) =>
                            let
                              val xj = T.contiguous (T.slice (xRitz, [T.All, T.Idx j]))
                              val axj = T.contiguous (T.slice (axRitz, [T.All, T.Idx j]))
                              val bxj = T.contiguous (T.slice (bxRitz, [T.All, T.Idx j]))
                              val xN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} xj)
                              val invX = if xN > 1.0e~300 then 1.0 / xN else 1.0
                              val xUnit = T.mul (T.scalar D.f64 invX, xj)
                              val diff = T.sub (T.mul (T.scalar D.f64 invX, axj),
                                                T.mul (T.scalar D.f64 (lam * invX), bxj))
                              val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} diff)
                              val scale = Real.max (1.0, normA + Real.abs lam * normB)
                            in
                              (lam, xUnit, rn, rn <= #tol opts * scale)
                            end) inList
                          val allConv = List.all (fn (_, _, _, ok) => ok) resPairs
                          val needResize =
                            #adaptive opts andalso mCur < n
                            andalso (mIn >= mCur orelse (mCur >= 4 andalso mIn >= mCur - 1))
                        in
                          if needResize andalso iter < #maxIter opts then
                            let
                              val mNew = Int.min (n, Int.max (mCur + 4, 2 * mCur))
                              val () = checkSubspaceLim mNew
                              val extra = randBlock (mNew - r)
                              val yNext = T.concat {axis = 1} [xRitz, extra]
                            in
                              loop (iter + 1, mNew, yNext)
                            end
                          else if (mIn > 0 andalso allConv andalso not needResize)
                                  orelse (mIn = 0 andalso iter >= 2)
                                  orelse iter >= #maxIter opts then
                            let
                              val outVals = T.fromRealVector ([mIn], RealVector.fromList (List.map #1 resPairs))
                              val outRes = T.fromRealVector ([mIn], RealVector.fromList (List.map #3 resPairs))
                              val outVecs =
                                if mIn = 0 then T.zeros D.f64 [n, 0]
                                else T.stack {axis = 1} (List.map #2 resPairs)
                              val conv = if mIn = 0 then true else allConv
                            in
                              {
                                values = outVals,
                                vectors = castOutVecs (dt, false, n, mIn, SOME outVecs, NONE),
                                residuals = outRes,
                                count = mIn, subspaceDim = mCur, iterations = iter, converged = conv
                              }
                            end
                          else
                            let
                              val yNext =
                                if r < mCur then T.concat {axis = 1} [xRitz, randBlock (mCur - r)]
                                else xRitz
                            in
                              loop (iter + 1, mCur, yNext)
                            end
                        end
                    end
                end
            in
              loop (1, m0Init, randBlock m0Init)
            end
          else
            let
              fun randBlockC mCur =
                T.fromVector D.c128 ([n, mCur], Vector.tabulate (n * mCur, fn _ =>
                  {re = randReal rng, im = randReal rng}))
              fun applyBC y =
                case bOpt of SOME _ => M.matMulDense (b128, y) | NONE => y
              fun projectQC (y : T.c128, mCur : int) : T.c128 =
                let
                  val by = applyBC y
                  val qArr = RealArray.array (2 * n * mCur, 0.0)
                  fun addWeighted (w : D.complex128, x : T.c128) =
                    let
                      val xv = T.toVector (T.contiguous x)
                      val wr = #re w
                      val wi = #im w
                      fun acc idx =
                        if idx >= n * mCur then ()
                        else
                          let val {re, im} = Vector.sub (xv, idx)
                          in
                            RealArray.update (qArr, 2 * idx,
                              RealArray.sub (qArr, 2 * idx) + (wr * re - wi * im));
                            RealArray.update (qArr, 2 * idx + 1,
                              RealArray.sub (qArr, 2 * idx + 1) + (wr * im + wi * re));
                            acc (idx + 1)
                          end
                    in acc 0 end
                  fun loopK k =
                    if k >= ne then ()
                    else
                      let
                        val (wk, slv, slvH) = Vector.sub (solvers, k)
                        val xPos = slv by
                        val xNeg = slvH by
                      in
                        addWeighted (wk, xPos);
                        addWeighted ({re = #re wk, im = ~(#im wk)}, xNeg);
                        loopK (k + 1)
                      end
                  val () = loopK 0
                in
                  T.fromVector D.c128 ([n, mCur], Vector.tabulate (n * mCur, fn idx =>
                    {re = RealArray.sub (qArr, 2 * idx), im = RealArray.sub (qArr, 2 * idx + 1)}))
                end
              fun loop (iter : int, mCur : int, y : T.c128) : 'a feast_hermitian_result =
                let
                  val q = projectQC (y, mCur)
                  val qNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} q)
                  val yNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} y)
                in
                  if qNorm <= 1.0e~13 * Real.max (1.0, yNorm) andalso iter >= 2 then
                    {
                      values = T.zeros D.f64 [0],
                      vectors = castOutVecs (dt, true, n, 0, NONE, SOME (T.zeros D.c128 [n, 0])),
                      residuals = T.zeros D.f64 [0],
                      count = 0, subspaceDim = mCur, iterations = iter, converged = true
                    }
                  else
                    let
                      val (u, r) = rankRevealBasisCpx q
                    in
                      if r = 0 then
                        {
                          values = T.zeros D.f64 [0],
                          vectors = castOutVecs (dt, true, n, 0, NONE, SOME (T.zeros D.c128 [n, 0])),
                          residuals = T.zeros D.f64 [0],
                          count = 0, subspaceDim = mCur, iterations = iter, converged = true
                        }
                      else
                        let
                          val au = M.matMulDense (a128, u)
                          val aq0 = Blas.matmul (T.conj (T.transpose2d u), au)
                          val half = T.scalar D.c128 {re = 0.5, im = 0.0}
                          val aq = T.mul (half, T.add (aq0, T.conj (T.transpose2d aq0)))
                          val (vals, vecs) =
                            case bOpt of
                              NONE =>
                                let val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} aq
                                in (values, vectors) end
                            | SOME _ =>
                                let
                                  val bu = M.matMulDense (b128, u)
                                  val bq0 = Blas.matmul (T.conj (T.transpose2d u), bu)
                                  val bq = T.mul (half, T.add (bq0, T.conj (T.transpose2d bq0)))
                                  val {values, vectors} =
                                    Lapack.eighGen {uplo = Lapack.Lower, itype = Lapack.AxEqLambdaBx} (aq, bq)
                                in (values, vectors) end
                          val xRitz = Blas.matmul (u, vecs)
                          val axRitz = Blas.matmul (au, vecs)
                          val bxRitz = applyBC xRitz
                          val evalV = T.toRealVector (T.contiguous vals)
                          fun collectIn (j, acc) =
                            if j >= r then List.rev acc
                            else
                              let val lam = RealVector.sub (evalV, j)
                              in
                                if lam >= emin andalso lam <= emax then collectIn (j + 1, (j, lam) :: acc)
                                else collectIn (j + 1, acc)
                              end
                          val inList = collectIn (0, [])
                          val mIn = List.length inList
                          val resPairs = List.map (fn (j, lam) =>
                            let
                              val xj = T.contiguous (T.slice (xRitz, [T.All, T.Idx j]))
                              val axj = T.contiguous (T.slice (axRitz, [T.All, T.Idx j]))
                              val bxj = T.contiguous (T.slice (bxRitz, [T.All, T.Idx j]))
                              val xN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} xj)
                              val invX = if xN > 1.0e~300 then 1.0 / xN else 1.0
                              val sInv = T.scalar D.c128 {re = invX, im = 0.0}
                              val xUnit = T.mul (sInv, xj)
                              val diff = T.sub (T.mul (sInv, axj),
                                                T.mul (T.scalar D.c128 {re = lam * invX, im = 0.0}, bxj))
                              val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} diff)
                              val scale = Real.max (1.0, normA + Real.abs lam * normB)
                            in
                              (lam, xUnit, rn, rn <= #tol opts * scale)
                            end) inList
                          val allConv = List.all (fn (_, _, _, ok) => ok) resPairs
                          val needResize =
                            #adaptive opts andalso mCur < n
                            andalso (mIn >= mCur orelse (mCur >= 4 andalso mIn >= mCur - 1))
                        in
                          if needResize andalso iter < #maxIter opts then
                            let
                              val mNew = Int.min (n, Int.max (mCur + 4, 2 * mCur))
                              val () = checkSubspaceLim mNew
                              val yNext = T.concat {axis = 1} [xRitz, randBlockC (mNew - r)]
                            in
                              loop (iter + 1, mNew, yNext)
                            end
                          else if (mIn > 0 andalso allConv andalso not needResize)
                                  orelse (mIn = 0 andalso iter >= 2)
                                  orelse iter >= #maxIter opts then
                            let
                              val outVals = T.fromRealVector ([mIn], RealVector.fromList (List.map #1 resPairs))
                              val outRes = T.fromRealVector ([mIn], RealVector.fromList (List.map #3 resPairs))
                              val outVecs =
                                if mIn = 0 then T.zeros D.c128 [n, 0]
                                else T.stack {axis = 1} (List.map #2 resPairs)
                              val conv = if mIn = 0 then true else allConv
                            in
                              {
                                values = outVals,
                                vectors = castOutVecs (dt, true, n, mIn, NONE, SOME outVecs),
                                residuals = outRes,
                                count = mIn, subspaceDim = mCur, iterations = iter, converged = conv
                              }
                            end
                          else
                            let
                              val yNext =
                                if r < mCur then T.concat {axis = 1} [xRitz, randBlockC (mCur - r)]
                                else xRitz
                            in
                              loop (iter + 1, mCur, yNext)
                            end
                        end
                    end
                end
            in
              loop (1, m0Init, randBlockC m0Init)
            end
        end
    end

  fun feastHermitian opts {a, emin, emax} =
    feastHermitianCore ("SparseEigen.feastHermitian", opts, a, NONE, emin, emax)

  fun feastGenHermitian opts {a, b, emin, emax} =
    feastHermitianCore ("SparseEigen.feastGenHermitian", opts, a, SOME b, emin, emax)

  fun feastGeneralCore (who : string, opts : feast_options, a : 'a M.t, bOpt : 'a M.t option,
                        contour : feast_contour) : feast_general_result =
    let
      val dt = M.dtype a
      val _ = checkSupportedDtype (dt, who)
      val n = M.rows a
      val () =
        if M.cols a <> n then E.fail (E.NotSquare, who ^ ": matrix a must be square")
        else ()
      val () = checkFiniteSparse (a, who)
      val () =
        case bOpt of
          NONE => ()
        | SOME b =>
            let
              val () = S.checkSameDtype (dt, M.dtype b)
              val () =
                if M.rows b <> n orelse M.cols b <> n then
                  E.fail (E.DimensionMismatch, who ^ ": b shape must match a")
                else ()
            in checkFiniteSparse (b, who) end
      val () = validateContour (contour, who)
      val () = validateFeastOptions (opts, n, who)
    in
      if n = 0 then
        {
          values = T.zeros D.c128 [0],
          vectors = T.zeros D.c128 [0, 0],
          residuals = T.zeros D.f64 [0],
          count = 0, subspaceDim = 0, iterations = 0, converged = true
        }
      else
        let
          val a128 = M.cast D.c128 a
          val b128 = case bOpt of SOME b => M.cast D.c128 b | NONE => M.eye D.c128 n
          val nodes = generalContourNodes (#quadrature opts, #numNodes opts, contour)
          val nNodes = Vector.length nodes
          val solvers = Vector.tabulate (nNodes, fn k =>
            let val (zk, wk) = Vector.sub (nodes, k)
                val (slv, _) = makeShiftedSolver (#linearSolver opts, #limits opts, a128, b128, zk)
            in (wk, slv) end)
          val normA = M.normInf a
          val normB = case bOpt of SOME b => M.normInf b | NONE => 1.0
          val rng = ref (Random.fromSeed (if #seed opts = 0w0 then 0wxF12EA5701234567 else #seed opts))
          val m0Init = Int.min (n, #m0 opts)
          val lim = #limits opts
          fun randBlockC mCur =
            T.fromVector D.c128 ([n, mCur], Vector.tabulate (n * mCur, fn _ =>
              {re = randReal rng, im = randReal rng}))
          fun applyBC y =
            case bOpt of SOME _ => M.matMulDense (b128, y) | NONE => y
          fun projectQ (y : T.c128, mCur : int) : T.c128 =
            let
              val by = applyBC y
              val qArr = RealArray.array (2 * n * mCur, 0.0)
              fun loopK k =
                if k >= nNodes then ()
                else
                  let
                    val (wk, slv) = Vector.sub (solvers, k)
                    val xk = T.toVector (T.contiguous (slv by))
                    val wr = #re wk
                    val wi = #im wk
                    fun acc idx =
                      if idx >= n * mCur then ()
                      else
                        let val {re, im} = Vector.sub (xk, idx)
                        in
                          RealArray.update (qArr, 2 * idx,
                            RealArray.sub (qArr, 2 * idx) + (wr * re - wi * im));
                          RealArray.update (qArr, 2 * idx + 1,
                            RealArray.sub (qArr, 2 * idx + 1) + (wr * im + wi * re));
                          acc (idx + 1)
                        end
                  in
                    acc 0; loopK (k + 1)
                  end
              val () = loopK 0
            in
              T.fromVector D.c128 ([n, mCur], Vector.tabulate (n * mCur, fn idx =>
                {re = RealArray.sub (qArr, 2 * idx), im = RealArray.sub (qArr, 2 * idx + 1)}))
            end
          fun loop (iter : int, mCur : int, y : T.c128) : feast_general_result =
            let
              val q = projectQ (y, mCur)
              val qNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} q)
              val yNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} y)
            in
              if qNorm <= 1.0e~13 * Real.max (1.0, yNorm) andalso iter >= 2 then
                {
                  values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [n, 0],
                  residuals = T.zeros D.f64 [0], count = 0, subspaceDim = mCur,
                  iterations = iter, converged = true
                }
              else
                let val (u, r) = rankRevealBasisCpx q
                in
                  if r = 0 then
                    {
                      values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [n, 0],
                      residuals = T.zeros D.f64 [0], count = 0, subspaceDim = mCur,
                      iterations = iter, converged = true
                    }
                  else
                    let
                      val au = M.matMulDense (a128, u)
                      val aq = Blas.matmul (T.conj (T.transpose2d u), au)
                      val (evalVec, vecs) =
                        case bOpt of
                          NONE =>
                            let val {values, vectors} = Lapack.eigComplex aq
                            in (T.toVector (T.contiguous values), vectors) end
                        | SOME _ =>
                            let
                              val bu = M.matMulDense (b128, u)
                              val bq = Blas.matmul (T.conj (T.transpose2d u), bu)
                              val {alpha, beta, rightVectors, ...} = Lapack.eigGenComplex (aq, bq)
                              val av = T.toVector (T.contiguous alpha)
                              val bv = T.toVector (T.contiguous beta)
                              val ev = Vector.tabulate (r, fn j =>
                                let
                                  val aJ = Vector.sub (av, j)
                                  val bJ = Vector.sub (bv, j)
                                  val ab = cAbs (#re bJ, #im bJ)
                                in
                                  if ab <= 1.0e~14 * Real.max (1.0, cAbs (#re aJ, #im aJ)) then
                                    {re = Real.posInf, im = Real.posInf}
                                  else
                                    let val (lr, li) = cDiv (#re aJ, #im aJ, #re bJ, #im bJ)
                                    in {re = lr, im = li} end
                                end)
                            in (ev, rightVectors) end
                      val xRitz = Blas.matmul (u, vecs)
                      val axRitz = Blas.matmul (au, vecs)
                      val bxRitz = applyBC xRitz
                      fun collectIn (j, acc) =
                        if j >= r then List.rev acc
                        else
                          let val lam = Vector.sub (evalVec, j)
                          in
                            if Real.isFinite (#re lam) andalso Real.isFinite (#im lam)
                               andalso inContour (contour, lam) then
                              collectIn (j + 1, (j, lam) :: acc)
                            else collectIn (j + 1, acc)
                          end
                      val inList = collectIn (0, [])
                      val mIn = List.length inList
                      val resPairs = List.map (fn (j, lam) =>
                        let
                          val xj = T.contiguous (T.slice (xRitz, [T.All, T.Idx j]))
                          val axj = T.contiguous (T.slice (axRitz, [T.All, T.Idx j]))
                          val bxj = T.contiguous (T.slice (bxRitz, [T.All, T.Idx j]))
                          val xN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} xj)
                          val invX = if xN > 1.0e~300 then 1.0 / xN else 1.0
                          val sInv = T.scalar D.c128 {re = invX, im = 0.0}
                          val xUnit = T.mul (sInv, xj)
                          val diff = T.sub (T.mul (sInv, axj),
                                            T.mul (T.scalar D.c128 {re = #re lam * invX, im = #im lam * invX}, bxj))
                          val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} diff)
                          val lamAbs = cAbs (#re lam, #im lam)
                          val scale = Real.max (1.0, normA + lamAbs * normB)
                        in
                          (lam, xUnit, rn, rn <= #tol opts * scale)
                        end) inList
                      val allConv = List.all (fn (_, _, _, ok) => ok) resPairs
                      val needResize =
                        #adaptive opts andalso mCur < n
                        andalso (mIn >= mCur orelse (mCur >= 4 andalso mIn >= mCur - 1))
                    in
                      if needResize andalso iter < #maxIter opts then
                        let
                          val mNew = Int.min (n, Int.max (mCur + 4, 2 * mCur))
                          val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt mNew), IntInf.fromInt 16)
                          val () =
                            if IntInf.> (bytes, #maxDenseBytes lim) then
                              E.fail (E.LimitExceeded, who ^ ": adapted FEAST subspace exceeds maxDenseBytes")
                            else ()
                          val yNext = T.concat {axis = 1} [xRitz, randBlockC (mNew - r)]
                        in
                          loop (iter + 1, mNew, yNext)
                        end
                      else if (mIn > 0 andalso allConv andalso not needResize)
                              orelse (mIn = 0 andalso iter >= 2)
                              orelse iter >= #maxIter opts then
                        let
                          val outVals = T.fromVector D.c128 ([mIn], Vector.fromList (List.map #1 resPairs))
                          val outRes = T.fromRealVector ([mIn], RealVector.fromList (List.map #3 resPairs))
                          val outVecs =
                            if mIn = 0 then T.zeros D.c128 [n, 0]
                            else T.stack {axis = 1} (List.map #2 resPairs)
                          val conv = if mIn = 0 then true else allConv
                        in
                          {
                            values = outVals, vectors = outVecs, residuals = outRes,
                            count = mIn, subspaceDim = mCur, iterations = iter, converged = conv
                          }
                        end
                      else
                        let
                          val yNext =
                            if r < mCur then T.concat {axis = 1} [xRitz, randBlockC (mCur - r)]
                            else xRitz
                        in
                          loop (iter + 1, mCur, yNext)
                        end
                    end
                end
            end
        in
          loop (1, m0Init, randBlockC m0Init)
        end
    end

  fun feastGeneral opts {a, contour} =
    feastGeneralCore ("SparseEigen.feastGeneral", opts, a, NONE, contour)

  fun feastGenGeneral opts {a, b, contour} =
    feastGeneralCore ("SparseEigen.feastGenGeneral", opts, a, SOME b, contour)

  (* ---- Pure Step-State Reverse-Communication FEAST (`f12jc`/`f12jd`) ---- *)

  datatype feast_rev_phase =
      FrFactorize of int
    | FrNeedBY
    | FrSolve of int * bool      (* nodeIndex, adjoint *)
    | FrNeedAU
    | FrNeedBU

  type feast_state = {
    opts : feast_options,
    n : int,
    hermitian : bool,
    generalized : bool,
    contour : feast_contour,
    nodes : (D.complex128 * D.complex128) vector, (* upper half if hermitian+interval, else full *)
    useHalfAdj : bool,
    phase : feast_rev_phase,
    iter : int,
    mCur : int,
    y : T.c128,
    by : T.c128,
    qAcc : T.c128,
    uBasis : T.c128,
    au : T.c128,
    rCur : int,
    rng : Random.gen
  }

  datatype feast_action =
      FeastNeedFactorize of {state : feast_state, nodeIndex : int, shift : D.complex128}
    | FeastNeedSolve of {state : feast_state, nodeIndex : int, shift : D.complex128, adjoint : bool, rhs : T.c128}
    | FeastNeedMatMulA of {state : feast_state, vectors : T.c128}
    | FeastNeedMatMulB of {state : feast_state, vectors : T.c128}
    | FeastDone of feast_general_result

  datatype feast_response =
      FeastFactorized
    | FeastSolved of T.c128
    | FeastMatMulResult of T.c128

  fun pureRandC128Block (rng0 : Random.gen, n : int, m : int) : T.c128 * Random.gen =
    let
      val arr = Array.array (n * m, {re = 0.0, im = 0.0})
      fun lp (i, g) =
        if i >= n * m then g
        else
          let
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
          in
            Array.update (arr, i, {re = 2.0 * u1 - 1.0, im = 2.0 * u2 - 1.0});
            lp (i + 1, g2)
          end
      val gEnd = lp (0, rng0)
    in
      (T.fromVector D.c128 ([n, m], Array.vector arr), gEnd)
    end

  fun addWeightedC128 (acc : T.c128, w : D.complex128, x : T.c128) : T.c128 =
    let
      val shp = Tensor.shape acc
      val av = T.toVector (T.contiguous acc)
      val xv = T.toVector (T.contiguous x)
      val len = Vector.length av
      val wr = #re w
      val wi = #im w
    in
      T.fromVector D.c128 (shp, Vector.tabulate (len, fn i =>
        let
          val a = Vector.sub (av, i)
          val b = Vector.sub (xv, i)
        in
          {re = #re a + wr * #re b - wi * #im b,
           im = #im a + wr * #im b + wi * #re b}
        end))
    end

  fun feastInit (opts : feast_options)
                {n : int, hermitian : bool, generalized : bool, contour : feast_contour}
      : feast_action =
    let
      val who = "SparseEigen.feastInit"
      val () = if n < 0 then E.fail (E.InvalidOption, who ^ ": n must be >= 0") else ()
      val () = validateContour (contour, who)
      val () = validateFeastOptions (opts, n, who)
    in
      if n = 0 then
        FeastDone {
          values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [0, 0],
          residuals = T.zeros D.f64 [0], count = 0, subspaceDim = 0,
          iterations = 0, converged = true
        }
      else
        let
          val (nodes, useHalfAdj) =
            case (hermitian, contour) of
              (true, FeastInterval {emin, emax}) =>
                (hermitianHalfNodes (#quadrature opts, #numNodes opts, emin, emax), true)
            | _ =>
                (generalContourNodes (#quadrature opts, #numNodes opts, contour), false)
          val mCur = Int.min (n, #m0 opts)
          val rng0 = Random.fromSeed (if #seed opts = 0w0 then 0wxF12EA5701234567 else #seed opts)
          val (y0, rng1) = pureRandC128Block (rng0, n, mCur)
          val z0 = #1 (Vector.sub (nodes, 0))
          val empty = T.zeros D.c128 [n, 0]
          val st0 : feast_state = {
            opts = opts, n = n, hermitian = hermitian, generalized = generalized,
            contour = contour, nodes = nodes, useHalfAdj = useHalfAdj,
            phase = FrFactorize 0, iter = 1, mCur = mCur,
            y = y0, by = y0, qAcc = T.zeros D.c128 [n, mCur],
            uBasis = empty, au = empty, rCur = 0, rng = rng1
          }
        in
          FeastNeedFactorize {state = st0, nodeIndex = 0, shift = z0}
        end
    end

  fun feastRevStartIter (st : feast_state, iter : int, mCur : int, y : T.c128, rng : Random.gen)
      : feast_action =
    let
      val q0 = T.zeros D.c128 [#n st, mCur]
    in
      if #generalized st then
        let
          val st' : feast_state = {
            opts = #opts st, n = #n st, hermitian = #hermitian st,
            generalized = true, contour = #contour st, nodes = #nodes st,
            useHalfAdj = #useHalfAdj st, phase = FrNeedBY, iter = iter,
            mCur = mCur, y = y, by = q0, qAcc = q0, uBasis = #uBasis st,
            au = #au st, rCur = 0, rng = rng
          }
        in
          FeastNeedMatMulB {state = st', vectors = y}
        end
      else
        let
          val z0 = #1 (Vector.sub (#nodes st, 0))
          val st' : feast_state = {
            opts = #opts st, n = #n st, hermitian = #hermitian st,
            generalized = false, contour = #contour st, nodes = #nodes st,
            useHalfAdj = #useHalfAdj st, phase = FrSolve (0, false), iter = iter,
            mCur = mCur, y = y, by = y, qAcc = q0, uBasis = #uBasis st,
            au = #au st, rCur = 0, rng = rng
          }
        in
          FeastNeedSolve {state = st', nodeIndex = 0, shift = z0, adjoint = false, rhs = y}
        end
    end

  fun feastRevFinishRR (st : feast_state, buOpt : T.c128 option) : feast_action =
    let
      val opts = #opts st
      val n = #n st
      val u = #uBasis st
      val au = #au st
      val r = #rCur st
      val mCur = #mCur st
      val iter = #iter st
      val aq0 = Blas.matmul (T.conj (T.transpose2d u), au)
      val half = T.scalar D.c128 {re = 0.5, im = 0.0}
      val (evalVec, vecs) =
        if #hermitian st then
          let
            val aq = T.mul (half, T.add (aq0, T.conj (T.transpose2d aq0)))
            val (vals, vs) =
              case buOpt of
                NONE =>
                  let val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} aq
                  in (values, vectors) end
              | SOME bu =>
                  let
                    val bq0 = Blas.matmul (T.conj (T.transpose2d u), bu)
                    val bq = T.mul (half, T.add (bq0, T.conj (T.transpose2d bq0)))
                    val {values, vectors} =
                      Lapack.eighGen {uplo = Lapack.Lower, itype = Lapack.AxEqLambdaBx} (aq, bq)
                  in (values, vectors) end
            val ev = T.toRealVector (T.contiguous vals)
          in
            (Vector.tabulate (r, fn j => {re = RealVector.sub (ev, j), im = 0.0}), vs)
          end
        else
          case buOpt of
            NONE =>
              let val {values, vectors} = Lapack.eigComplex aq0
              in (T.toVector (T.contiguous values), vectors) end
          | SOME bu =>
              let
                val bq = Blas.matmul (T.conj (T.transpose2d u), bu)
                val {alpha, beta, rightVectors, ...} = Lapack.eigGenComplex (aq0, bq)
                val av = T.toVector (T.contiguous alpha)
                val bv = T.toVector (T.contiguous beta)
                val ev = Vector.tabulate (r, fn j =>
                  let
                    val aJ = Vector.sub (av, j)
                    val bJ = Vector.sub (bv, j)
                  in
                    if cAbs (#re bJ, #im bJ) <= 1.0e~14 * Real.max (1.0, cAbs (#re aJ, #im aJ)) then
                      {re = Real.posInf, im = Real.posInf}
                    else
                      let val (lr, li) = cDiv (#re aJ, #im aJ, #re bJ, #im bJ)
                      in {re = lr, im = li} end
                  end)
              in (ev, rightVectors) end
      val xRitz = Blas.matmul (u, vecs)
      val axRitz = Blas.matmul (au, vecs)
      val bxRitz = case buOpt of SOME bu => Blas.matmul (bu, vecs) | NONE => xRitz
      fun collectIn (j, acc) =
        if j >= r then List.rev acc
        else
          let val lam = Vector.sub (evalVec, j)
          in
            if Real.isFinite (#re lam) andalso Real.isFinite (#im lam)
               andalso inContour (#contour st, lam) then
              collectIn (j + 1, (j, lam) :: acc)
            else collectIn (j + 1, acc)
          end
      val inList = collectIn (0, [])
      val mIn = List.length inList
      val resPairs = List.map (fn (j, lam) =>
        let
          val xj = T.contiguous (T.slice (xRitz, [T.All, T.Idx j]))
          val axj = T.contiguous (T.slice (axRitz, [T.All, T.Idx j]))
          val bxj = T.contiguous (T.slice (bxRitz, [T.All, T.Idx j]))
          val xN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} xj)
          val invX = if xN > 1.0e~300 then 1.0 / xN else 1.0
          val sInv = T.scalar D.c128 {re = invX, im = 0.0}
          val xUnit = T.mul (sInv, xj)
          val axUnit = T.mul (sInv, axj)
          val bxUnit = T.mul (sInv, bxj)
          val diff = T.sub (axUnit, T.mul (T.scalar D.c128 lam, bxUnit))
          val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} diff)
          val axN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} axUnit)
          val bxN = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} bxUnit)
          val scale = Real.max (1.0, axN + cAbs (#re lam, #im lam) * bxN)
        in
          (lam, xUnit, rn, rn <= #tol opts * scale)
        end) inList
      val allConv = List.all (fn (_, _, _, ok) => ok) resPairs
      val needResize =
        #adaptive opts andalso mCur < n
        andalso (mIn >= mCur orelse (mCur >= 4 andalso mIn >= mCur - 1))
    in
      if needResize andalso iter < #maxIter opts then
        let
          val mNew = Int.min (n, Int.max (mCur + 4, 2 * mCur))
          val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt mNew), IntInf.fromInt 16)
          val () =
            if IntInf.> (bytes, #maxDenseBytes (#limits opts)) then
              E.fail (E.LimitExceeded, "SparseEigen.feastStep: adapted subspace exceeds maxDenseBytes")
            else ()
          val (extra, rng') = pureRandC128Block (#rng st, n, mNew - r)
          val yNext = T.concat {axis = 1} [xRitz, extra]
        in
          feastRevStartIter (st, iter + 1, mNew, yNext, rng')
        end
      else if (mIn > 0 andalso allConv andalso not needResize)
              orelse (mIn = 0 andalso iter >= 2)
              orelse iter >= #maxIter opts then
        let
          val outVals = T.fromVector D.c128 ([mIn], Vector.fromList (List.map #1 resPairs))
          val outRes = T.fromRealVector ([mIn], RealVector.fromList (List.map #3 resPairs))
          val outVecs =
            if mIn = 0 then T.zeros D.c128 [n, 0]
            else T.stack {axis = 1} (List.map #2 resPairs)
          val conv = if mIn = 0 then true else allConv
        in
          FeastDone {
            values = outVals, vectors = outVecs, residuals = outRes,
            count = mIn, subspaceDim = mCur, iterations = iter, converged = conv
          }
        end
      else
        let
          val (yNext, rng') =
            if r < mCur then
              let val (extra, g') = pureRandC128Block (#rng st, n, mCur - r)
              in (T.concat {axis = 1} [xRitz, extra], g') end
            else (xRitz, #rng st)
        in
          feastRevStartIter (st, iter + 1, mCur, yNext, rng')
        end
    end

  fun feastStep (st : feast_state) (resp : feast_response) : feast_action =
    let
      val who = "SparseEigen.feastStep"
      val nNodes = Vector.length (#nodes st)
    in
      case (#phase st, resp) of
        (FrFactorize k, FeastFactorized) =>
          if k + 1 < nNodes then
            let
              val zNext = #1 (Vector.sub (#nodes st, k + 1))
              val st' : feast_state = {
                opts = #opts st, n = #n st, hermitian = #hermitian st,
                generalized = #generalized st, contour = #contour st, nodes = #nodes st,
                useHalfAdj = #useHalfAdj st, phase = FrFactorize (k + 1), iter = #iter st,
                mCur = #mCur st, y = #y st, by = #by st, qAcc = #qAcc st,
                uBasis = #uBasis st, au = #au st, rCur = #rCur st, rng = #rng st
              }
            in
              FeastNeedFactorize {state = st', nodeIndex = k + 1, shift = zNext}
            end
          else
            feastRevStartIter (st, 1, #mCur st, #y st, #rng st)
      | (FrNeedBY, FeastMatMulResult byMat) =>
          let
            val () =
              if T.shape byMat <> [#n st, #mCur st] then
                E.fail (E.DimensionMismatch, who ^ ": B*Y shape mismatch")
              else checkFiniteTensor (byMat, who)
            val z0 = #1 (Vector.sub (#nodes st, 0))
            val st' : feast_state = {
              opts = #opts st, n = #n st, hermitian = #hermitian st,
              generalized = #generalized st, contour = #contour st, nodes = #nodes st,
              useHalfAdj = #useHalfAdj st, phase = FrSolve (0, false), iter = #iter st,
              mCur = #mCur st, y = #y st, by = byMat, qAcc = T.zeros D.c128 [#n st, #mCur st],
              uBasis = #uBasis st, au = #au st, rCur = 0, rng = #rng st
            }
          in
            FeastNeedSolve {state = st', nodeIndex = 0, shift = z0, adjoint = false, rhs = byMat}
          end
      | (FrSolve (k, isAdj), FeastSolved xk) =>
          let
            val () =
              if T.shape xk <> [#n st, #mCur st] then
                E.fail (E.DimensionMismatch, who ^ ": FeastSolved shape mismatch")
              else checkFiniteTensor (xk, who)
            val (zk, wk) = Vector.sub (#nodes st, k)
            val wUse = if isAdj then {re = #re wk, im = ~(#im wk)} else wk
            val qAcc' = addWeightedC128 (#qAcc st, wUse, xk)
          in
            if #useHalfAdj st andalso not isAdj then
              let
                val st' : feast_state = {
                  opts = #opts st, n = #n st, hermitian = #hermitian st,
                  generalized = #generalized st, contour = #contour st, nodes = #nodes st,
                  useHalfAdj = true, phase = FrSolve (k, true), iter = #iter st,
                  mCur = #mCur st, y = #y st, by = #by st, qAcc = qAcc',
                  uBasis = #uBasis st, au = #au st, rCur = 0, rng = #rng st
                }
              in
                FeastNeedSolve {state = st', nodeIndex = k, shift = zk, adjoint = true, rhs = #by st}
              end
            else if k + 1 < nNodes then
              let
                val zNext = #1 (Vector.sub (#nodes st, k + 1))
                val st' : feast_state = {
                  opts = #opts st, n = #n st, hermitian = #hermitian st,
                  generalized = #generalized st, contour = #contour st, nodes = #nodes st,
                  useHalfAdj = #useHalfAdj st, phase = FrSolve (k + 1, false), iter = #iter st,
                  mCur = #mCur st, y = #y st, by = #by st, qAcc = qAcc',
                  uBasis = #uBasis st, au = #au st, rCur = 0, rng = #rng st
                }
              in
                FeastNeedSolve {state = st', nodeIndex = k + 1, shift = zNext, adjoint = false, rhs = #by st}
              end
            else
              let
                val qNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} qAcc')
                val yNorm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (#y st))
              in
                if qNorm <= 1.0e~13 * Real.max (1.0, yNorm) andalso #iter st >= 2 then
                  FeastDone {
                    values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [#n st, 0],
                    residuals = T.zeros D.f64 [0], count = 0, subspaceDim = #mCur st,
                    iterations = #iter st, converged = true
                  }
                else
                  let val (u, r) = rankRevealBasisCpx qAcc'
                  in
                    if r = 0 then
                      FeastDone {
                        values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [#n st, 0],
                        residuals = T.zeros D.f64 [0], count = 0, subspaceDim = #mCur st,
                        iterations = #iter st, converged = true
                      }
                    else
                      let
                        val st' : feast_state = {
                          opts = #opts st, n = #n st, hermitian = #hermitian st,
                          generalized = #generalized st, contour = #contour st, nodes = #nodes st,
                          useHalfAdj = #useHalfAdj st, phase = FrNeedAU, iter = #iter st,
                          mCur = #mCur st, y = #y st, by = #by st, qAcc = qAcc',
                          uBasis = u, au = #au st, rCur = r, rng = #rng st
                        }
                      in
                        FeastNeedMatMulA {state = st', vectors = u}
                      end
                  end
              end
          end
      | (FrNeedAU, FeastMatMulResult auMat) =>
          let
            val () =
              if T.shape auMat <> [#n st, #rCur st] then
                E.fail (E.DimensionMismatch, who ^ ": A*U shape mismatch")
              else checkFiniteTensor (auMat, who)
            val st' : feast_state = {
              opts = #opts st, n = #n st, hermitian = #hermitian st,
              generalized = #generalized st, contour = #contour st, nodes = #nodes st,
              useHalfAdj = #useHalfAdj st, phase = FrNeedBU, iter = #iter st,
              mCur = #mCur st, y = #y st, by = #by st, qAcc = #qAcc st,
              uBasis = #uBasis st, au = auMat, rCur = #rCur st, rng = #rng st
            }
          in
            if #generalized st then FeastNeedMatMulB {state = st', vectors = #uBasis st}
            else feastRevFinishRR (st', NONE)
          end
      | (FrNeedBU, FeastMatMulResult buMat) =>
          let
            val () =
              if T.shape buMat <> [#n st, #rCur st] then
                E.fail (E.DimensionMismatch, who ^ ": B*U shape mismatch")
              else checkFiniteTensor (buMat, who)
          in
            feastRevFinishRR (st, SOME buMat)
          end
      | _ => E.fail (E.InvalidOption, who ^ ": response does not match pending FEAST action")
    end

  (* ---- Sparse Quadratic & Polynomial Eigenproblems (`sparseQep`, `sparsePep`) ---- *)

  datatype pep_solver =
      PepShiftInvert of D.complex128
    | PepFeast of {contour : feast_contour, feastOpts : feast_options}

  type pep_options = {
    k : int,
    which : which_gen,
    tol : real,
    maxIter : int,
    ncv : int option,
    solver : pep_solver,
    seed : Word64.word,
    limits : L.t
  }

  val defaultPepOptions : pep_options = {
    k = 6,
    which = LM,
    tol = 1.0e~8,
    maxIter = 500,
    ncv = NONE,
    solver = PepShiftInvert {re = 0.0, im = 0.0},
    seed = (0wxF12BE901234567 : Word64.word),
    limits = L.default
  }

  type pep_result = {
    values : T.c128,
    vectors : T.c128,
    residuals : T.f64,
    backwardErrors : T.f64,
    iterations : int,
    nconv : int,
    converged : bool
  }

  fun cPow (z : D.complex128, p : int) : D.complex128 =
    let
      fun lp (k, re, im) =
        if k <= 0 then {re = re, im = im}
        else
          let val (nr, ni) = cMul (re, im, #re z, #im z)
          in lp (k - 1, nr, ni) end
    in lp (p, 1.0, 0.0) end

  fun evalPolyMat (coeffs : M.c128 vector, z : D.complex128) : M.c128 =
    let
      val d = Vector.length coeffs - 1
      fun lp (j, acc) =
        if j > d then acc
        else
          let val zj = cPow (z, j)
          in lp (j + 1, M.axpby {alpha = {re = 1.0, im = 0.0}, a = acc,
                                 beta = zj, b = Vector.sub (coeffs, j)}) end
    in
      lp (1, Vector.sub (coeffs, 0))
    end

  fun evalPolyVec (coeffs : M.c128 vector, norms : real vector,
                   lam : D.complex128, x : T.c128) : real * real =
    let
      val d = Vector.length coeffs - 1
      val lamAbs = cAbs (#re lam, #im lam)
      fun lp (j, pPow, magPow, accVec, denom) =
        if j > d then (accVec, denom)
        else
          let
            val ajx = M.matVec (Vector.sub (coeffs, j), x)
            val term = T.mul (T.scalar D.c128 pPow, ajx)
            val acc' = if j = 0 then term else T.add (accVec, term)
            val (nr, ni) = cMul (#re pPow, #im pPow, #re lam, #im lam)
            val denom' = denom + magPow * Vector.sub (norms, j)
          in
            lp (j + 1, {re = nr, im = ni}, magPow * lamAbs, acc', denom')
          end
      val (resVec, denom) = lp (0, {re = 1.0, im = 0.0}, 1.0, x, 0.0)
      val rn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} resVec)
      val xn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} x)
      val berr = if denom * xn > 1.0e~300 then rn / (denom * xn) else rn
    in
      (rn, berr)
    end

  fun genOrderKey (which : which_gen, lam : D.complex128) : real =
    case which of
      LM => cAbs (#re lam, #im lam)
    | SM => ~(cAbs (#re lam, #im lam))
    | LR => #re lam
    | SR => ~(#re lam)
    | LI => #im lam
    | SI => ~(#im lam)

  fun sparsePep (opts : pep_options) (coeffsIn : 'a M.t list) : pep_result =
    let
      val who = "SparseEigen.sparsePep"
      val () = L.validate (#limits opts)
      val d = List.length coeffsIn - 1
      val () =
        if d < 1 then
          E.fail (E.InvalidOption, who ^ ": polynomial eigenproblem requires degree >= 1 (at least 2 matrices)")
        else ()
      val a0 = hd coeffsIn
      val dt = M.dtype a0
      val _ = checkSupportedDtype (dt, who)
      val n = M.rows a0
      val () =
        if M.cols a0 <> n then E.fail (E.NotSquare, who ^ ": coefficient matrices must be square")
        else ()
      val () = List.app (fn m =>
        let
          val () = S.checkSameDtype (dt, M.dtype m)
          val () =
            if M.rows m <> n orelse M.cols m <> n then
              E.fail (E.DimensionMismatch, who ^ ": all coefficient matrices must have identical square shape")
            else ()
        in checkFiniteSparse (m, who) end) coeffsIn
      val dn = d * n
      val () =
        if dn > #maxDim (#limits opts) then
          E.fail (E.LimitExceeded, who ^ ": companion dimension d*n exceeds maxDim")
        else if #k opts < 1 then
          E.fail (E.InvalidOption, who ^ ": k must be >= 1")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
          E.fail (E.InvalidOption, who ^ ": tol must be finite and >= 0")
        else if #maxIter opts < 1 then
          E.fail (E.InvalidOption, who ^ ": maxIter must be >= 1")
        else ()
    in
      if n = 0 then
        {
          values = T.zeros D.c128 [0], vectors = T.zeros D.c128 [0, 0],
          residuals = T.zeros D.f64 [0], backwardErrors = T.zeros D.f64 [0],
          iterations = 0, nconv = 0, converged = true
        }
      else
        let
          val coeffs = Vector.fromList (List.map (M.cast D.c128) coeffsIn)
          val norms = Vector.tabulate (d + 1, fn j => M.normInf (Vector.sub (coeffs, j)))
          fun buildPepResult (pairs : (D.complex128 * T.c128) list, iters : int, targetCount : int) : pep_result =
            let
              val scored = List.map (fn (lam, vRaw) =>
                let
                  val vn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} vRaw)
                  val vUnit =
                    if vn > 1.0e~300 then T.mul (T.scalar D.c128 {re = 1.0 / vn, im = 0.0}, vRaw)
                    else vRaw
                  val (rn, berr) = evalPolyVec (coeffs, norms, lam, vUnit)
                in
                  (lam, vUnit, rn, berr)
                end) pairs
              val mOut = List.length scored
              val nconv = List.length (List.filter (fn (_, _, _, b) => b <= #tol opts) scored)
              val outVals = T.fromVector D.c128 ([mOut], Vector.fromList (List.map #1 scored))
              val outVecs =
                if mOut = 0 then T.zeros D.c128 [n, 0]
                else T.stack {axis = 1} (List.map #2 scored)
              val outRes = T.fromRealVector ([mOut], RealVector.fromList (List.map #3 scored))
              val outBerr = T.fromRealVector ([mOut], RealVector.fromList (List.map #4 scored))
            in
              {
                values = outVals, vectors = outVecs, residuals = outRes,
                backwardErrors = outBerr, iterations = iters, nconv = nconv,
                converged = (nconv >= targetCount)
              }
            end
        in
          case #solver opts of
            PepShiftInvert sigma =>
              let
                val () =
                  if not (Real.isFinite (#re sigma) andalso Real.isFinite (#im sigma)) then
                    E.fail (E.NonFiniteInput, who ^ ": shift sigma must be finite")
                  else ()
                val kReq = Int.min (#k opts, dn)
                val pSig = evalPolyMat (coeffs, sigma)
                val luOpts : SL.options = {
                  ordering = O.Amd, btf = true, equilibrate = true,
                  pivTol = 0.1, refineSteps = 1, limits = #limits opts
                }
                val fac = SL.factorize (SL.analyze luOpts pSig, pSig)
                val ad = Vector.sub (coeffs, d)
                (* Schur-complement companion shift-invert operator: (A_comp - sigma B_comp)^-1 B_comp *)
                fun applyCompSI (vec : T.c128) : T.c128 =
                  let
                    val xs = Vector.tabulate (d, fn j =>
                      T.contiguous (T.slice (vec, [T.Range {start = SOME (j * n), stop = SOME ((j + 1) * n), step = NONE}])))
                    val sSig = T.scalar D.c128 sigma
                    (* w_0 = 0, w_{j+1} = sigma * w_j + x_j *)
                    val wArr = Array.array (d, T.zeros D.c128 [n])
                    fun buildW j =
                      if j >= d - 1 then ()
                      else
                        let val wn = T.add (T.mul (sSig, Array.sub (wArr, j)), Vector.sub (xs, j))
                        in Array.update (wArr, j + 1, wn); buildW (j + 1) end
                    val () = buildW 0
                    (* rhs = -(A_d (x_{d-1} + sigma * w_{d-1}) + sum_{j=1}^{d-1} A_j w_j) *)
                    val topTerm = M.matVec (ad, T.add (Vector.sub (xs, d - 1), T.mul (sSig, Array.sub (wArr, d - 1))))
                    fun sumMid (j, acc) =
                      if j >= d then acc
                      else sumMid (j + 1, T.add (acc, M.matVec (Vector.sub (coeffs, j), Array.sub (wArr, j))))
                    val rhsPos = sumMid (1, topTerm)
                    val rhsNeg = T.mul (T.scalar D.c128 {re = ~1.0, im = 0.0}, rhsPos)
                    val u0 = SL.solveVec (fac, rhsNeg)
                    (* u_j = sigma^j * u_0 + w_j (via recurrence u_{j+1} = sigma * u_j + x_j) *)
                    val uArr = Array.array (d, u0)
                    fun buildU j =
                      if j >= d - 1 then ()
                      else
                        let val uj1 = T.add (T.mul (sSig, Array.sub (uArr, j)), Vector.sub (xs, j))
                        in Array.update (uArr, j + 1, uj1); buildU (j + 1) end
                    val () = buildU 0
                  in
                    T.concat {axis = 0} (Array.foldr (op ::) [] uArr)
                  end
                fun extractOrigEigvec (compV : T.c128, lam : D.complex128) : T.c128 =
                  let
                    (* Choose the block of length n with largest norm to avoid scaling cancellation. *)
                    fun bestBlock (j, bestV, bestN) =
                      if j >= d then bestV
                      else
                        let
                          val blk = T.contiguous (T.slice (compV, [T.Range {start = SOME (j * n), stop = SOME ((j + 1) * n), step = NONE}]))
                          val bn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} blk)
                        in
                          if bn > bestN then bestBlock (j + 1, blk, bn)
                          else bestBlock (j + 1, bestV, bestN)
                        end
                    val _ = lam
                  in
                    bestBlock (0, T.zeros D.c128 [n], ~1.0)
                  end
              in
                if dn <= 16 orelse kReq >= dn - 1 then
                  (* Small companion or full spectrum: materialize dn x dn operator and call Lapack.eigComplex *)
                  let
                    val bytes = IntInf.* (IntInf.* (IntInf.fromInt dn, IntInf.fromInt dn), IntInf.fromInt 16)
                    val () =
                      if IntInf.> (bytes, #maxDenseBytes (#limits opts)) then
                        E.fail (E.LimitExceeded, who ^ ": dense companion operator exceeds maxDenseBytes")
                      else ()
                    val cols = List.tabulate (dn, fn j =>
                      let
                        val ej = T.fromVector D.c128 ([dn], Vector.tabulate (dn, fn i =>
                          if i = j then {re = 1.0, im = 0.0} else {re = 0.0, im = 0.0}))
                      in applyCompSI ej end)
                    val opMat = T.stack {axis = 1} cols
                    val {values = muT, vectors = vecT} = Lapack.eigComplex opMat
                    val muV = T.toVector (T.contiguous muT)
                    val rawPairs = List.mapPartial (fn j =>
                      let val mu = Vector.sub (muV, j)
                      in
                        if cAbs (#re mu, #im mu) <= 1.0e~14 then NONE
                        else
                          let
                            val (invR, invI) = cDiv (1.0, 0.0, #re mu, #im mu)
                            val lam = {re = #re sigma + invR, im = #im sigma + invI}
                            val cv = T.contiguous (T.slice (vecT, [T.All, T.Idx j]))
                          in SOME (lam, extractOrigEigvec (cv, lam)) end
                      end) (List.tabulate (dn, fn i => i))
                    val rawArr = Array.fromList rawPairs
                    val () = ArraySort.sort (fn ((l1, _), (l2, _)) =>
                      let val k1 = genOrderKey (#which opts, l1); val k2 = genOrderKey (#which opts, l2)
                      in if k1 > k2 then LESS else if k1 < k2 then GREATER else EQUAL end) rawArr
                    val sorted = Array.foldr (op ::) [] rawArr
                    val taken = List.take (sorted, Int.min (kReq, List.length sorted))
                  in
                    buildPepResult (taken, 1, Int.min (kReq, List.length taken))
                  end
                else
                  let
                    val opSi = LO.fromFn D.c128 {
                      shape = (dn, dn),
                      matvec = applyCompSI,
                      rmatvec = NONE, matmat = NONE, rmatmat = NONE
                    }
                    val eOpts : eigs_options = {
                      k = kReq, which = LM, tol = #tol opts, maxIter = #maxIter opts,
                      ncv = #ncv opts, sigma = NONE, seed = #seed opts
                    }
                    val eRes = eigsOp eOpts {a = opSi}
                    val muV = T.toVector (T.contiguous (#values eRes))
                    val pairs = List.mapPartial (fn j =>
                      let val mu = Vector.sub (muV, j)
                      in
                        if cAbs (#re mu, #im mu) <= 1.0e~14 then NONE
                        else
                          let
                            val (invR, invI) = cDiv (1.0, 0.0, #re mu, #im mu)
                            val lam = {re = #re sigma + invR, im = #im sigma + invI}
                            val cv = T.contiguous (T.slice (#vectors eRes, [T.All, T.Idx j]))
                          in SOME (lam, extractOrigEigvec (cv, lam)) end
                      end) (List.tabulate (Vector.length muV, fn i => i))
                    val arr = Array.fromList pairs
                    val () = ArraySort.sort (fn ((l1, _), (l2, _)) =>
                      let val k1 = genOrderKey (#which opts, l1); val k2 = genOrderKey (#which opts, l2)
                      in if k1 > k2 then LESS else if k1 < k2 then GREATER else EQUAL end) arr
                  in
                    buildPepResult (Array.foldr (op ::) [] arr, #iterations eRes, kReq)
                  end
              end
          | PepFeast {contour, feastOpts} =>
              let
                val eyeN = M.eye D.c128 n
                val zeroN = M.empty D.c128 (n, n)
                (* Assemble sparse companion pencil (A_comp, B_comp) via SparseMat.bmat *)
                val aGrid = List.tabulate (d, fn r =>
                  List.tabulate (d, fn c =>
                    if r < d - 1 then
                      if c = r + 1 then SOME eyeN else SOME zeroN
                    else
                      SOME (M.neg (Vector.sub (coeffs, c)))))
                val bGrid = List.tabulate (d, fn r =>
                  List.tabulate (d, fn c =>
                    if r <> c then SOME zeroN
                    else if r < d - 1 then SOME eyeN
                    else SOME (Vector.sub (coeffs, d))))
                val aComp = M.bmat aGrid
                val bComp = M.bmat bGrid
                val fRes = feastGenGeneral feastOpts {a = aComp, b = bComp, contour = contour}
                val lv = T.toVector (T.contiguous (#values fRes))
                val mFound = #count fRes
                val pairs = List.tabulate (mFound, fn j =>
                  let
                    val lam = Vector.sub (lv, j)
                    val cv = T.contiguous (T.slice (#vectors fRes, [T.All, T.Idx j]))
                    val v0 = T.contiguous (T.slice (cv, [T.Range {start = SOME 0, stop = SOME n, step = NONE}]))
                  in (lam, v0) end)
              in
                buildPepResult (pairs, #iterations fRes, mFound)
              end
        end
    end

  fun sparseQep (opts : pep_options) {m : 'a M.t, c : 'a M.t, k : 'a M.t} : pep_result =
    sparsePep opts [k, c, m]

  (* ---- Pure Step-State Reverse-Communication ARPACK-Style Driver (`f12ac`/`f12ad`/`f12fc`) ---- *)

  type arnoldi_options = {
    n : int,
    k : int,
    which : which_gen,
    symmetric : bool,
    generalized : bool,
    tol : real,
    maxIter : int,
    ncv : int option,
    sigma : D.complex128 option,
    seed : Word64.word,
    limits : L.t
  }

  fun defaultArnoldiOptions (n : int) : arnoldi_options = {
    n = n,
    k = Int.min (6, Int.max (1, n - 1)),
    which = LM,
    symmetric = false,
    generalized = false,
    tol = 1.0e~8,
    maxIter = 500,
    ncv = NONE,
    sigma = NONE,
    seed = (0wxF12A49AC0123456 : Word64.word),
    limits = L.default
  }

  type rv = RealVector.vector
  type cpx = real * real

  datatype arnoldi_phase =
      ArInitB
    | ArNeedOp
    | ArNeedBW

  type 'a arnoldi_state = {
    opts : arnoldi_options,
    dt : 'a D.dtype,
    isCpx : bool,
    n : int,
    k : int,
    ncv : int,
    phase : arnoldi_phase,
    (* Basis vectors V[0..j] stored reversed (head is v_j) *)
    vBasisRev : rv list,
    (* B*V[0..j] stored reversed when generalized = true, else identical to vBasisRev *)
    bvBasisRev : rv list,
    (* Hessenberg H columns 0..j-1 stored reversed; column c has length ncv + 1 *)
    hColsRev : cpx vector list,
    (* Pending w = OP * v_j awaiting B * w in generalized mode *)
    pendingW : rv,
    j : int,
    iter : int,
    rng : Random.gen
  }

  datatype 'a arnoldi_action =
      ArnoldiNeedOp of {state : 'a arnoldi_state, input : 'a T.t}
    | ArnoldiNeedB of {state : 'a arnoldi_state, input : 'a T.t}
    | ArnoldiDone of 'a eigs_result

  datatype 'a arnoldi_response =
      ArnoldiOpResult of 'a T.t
    | ArnoldiBResult of 'a T.t

  fun arRvDot (isCpx : bool, n : int, u : rv, v : rv) : cpx =
    if not isCpx then
      let fun lp (i, acc) = if i >= n then (acc, 0.0) else lp (i + 1, acc + RealVector.sub (u, i) * RealVector.sub (v, i))
      in lp (0, 0.0) end
    else
      let
        fun lp (i, sr, si) =
          if i >= n then (sr, si)
          else
            let
              val ur = RealVector.sub (u, 2 * i); val ui = RealVector.sub (u, 2 * i + 1)
              val vr = RealVector.sub (v, 2 * i); val vi = RealVector.sub (v, 2 * i + 1)
            in lp (i + 1, sr + ur * vr + ui * vi, si + ur * vi - ui * vr) end
      in lp (0, 0.0, 0.0) end

  fun arRvNorm2 (v : rv) : real =
    let
      val len = RealVector.length v
      fun mx (i, m) = if i >= len then m else mx (i + 1, Real.max (m, Real.abs (RealVector.sub (v, i))))
      val m = mx (0, 0.0)
    in
      if Real.== (m, 0.0) orelse not (Real.isFinite m) then m
      else
        let fun sq (i, a) = if i >= len then a else let val t = RealVector.sub (v, i) / m in sq (i + 1, a + t * t) end
        in m * Math.sqrt (sq (0, 0.0)) end
    end

  fun arRvAxpy (isCpx : bool, n : int, (ar, ai) : cpx, x : rv, y : rv) : rv =
    if not isCpx then
      RealVector.tabulate (n, fn i => RealVector.sub (y, i) + ar * RealVector.sub (x, i))
    else
      let
        val arr = RealArray.array (2 * n, 0.0)
        fun lp i =
          if i >= n then ()
          else
            let
              val xr = RealVector.sub (x, 2 * i); val xi = RealVector.sub (x, 2 * i + 1)
              val yr = RealVector.sub (y, 2 * i); val yi = RealVector.sub (y, 2 * i + 1)
            in
              RealArray.update (arr, 2 * i, yr + ar * xr - ai * xi);
              RealArray.update (arr, 2 * i + 1, yi + ar * xi + ai * xr);
              lp (i + 1)
            end
        val () = lp 0
      in RealArray.vector arr end

  fun arRvScale (isCpx : bool, n : int, s : real, x : rv) : rv =
    RealVector.tabulate (if isCpx then 2 * n else n, fn i => s * RealVector.sub (x, i))

  fun arRandVec (isCpx : bool, n : int, g0 : Random.gen) : rv * Random.gen =
    let
      val len = if isCpx then 2 * n else n
      val arr = RealArray.array (len, 0.0)
      fun lp (i, g) =
        if i >= len then g
        else
          let val (u, g') = Random.real g
          in RealArray.update (arr, i, 2.0 * u - 1.0); lp (i + 1, g') end
      val g1 = lp (0, g0)
    in
      (RealArray.vector arr, g1)
    end

  fun arRvToTensor (dt : 'a D.dtype, isCpx : bool, n : int, v : rv) : 'a T.t =
    if not isCpx then
      let val tf = T.fromRealVector ([n], v)
      in case D.id dt of D.F64 => DT.unpackExn dt (DT.F64 tf) | _ => T.cast dt tf end
    else
      let
        val tc = T.fromVector D.c128 ([n], Vector.tabulate (n, fn i =>
          {re = RealVector.sub (v, 2 * i), im = RealVector.sub (v, 2 * i + 1)}))
      in case D.id dt of D.C128 => DT.unpackExn dt (DT.C128 tc) | _ => T.cast dt tc end

  fun arTensorToRv (dt : 'a D.dtype, isCpx : bool, n : int, t : 'a T.t, who : string) : rv =
    let
      val () = S.checkSameDtype (dt, T.dtype t)
      val () =
        if T.rank t <> 1 orelse T.size t <> n then
          E.fail (E.DimensionMismatch, who ^ ": expected 1-D vector of length " ^ Int.toString n)
        else checkFiniteTensor (t, who)
    in
      if not isCpx then
        let
          val tf =
            case DT.pack (T.contiguous t) of
              DT.F64 f => f
            | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous t)))
        in T.toRealVector tf end
      else
        let
          val tc =
            case DT.pack (T.contiguous t) of
              DT.C128 c => c
            | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous t)))
          val cv = T.toVector tc
          val arr = RealArray.array (2 * n, 0.0)
          fun lp i =
            if i >= n then ()
            else let val {re, im} = Vector.sub (cv, i)
                 in RealArray.update (arr, 2 * i, re); RealArray.update (arr, 2 * i + 1, im); lp (i + 1) end
          val () = lp 0
        in RealArray.vector arr end
    end

  fun arnoldiInit (opts : arnoldi_options) (dt : 'a D.dtype) : 'a arnoldi_action =
    let
      val who = "SparseEigen.arnoldiInit"
      val isCpx = checkSupportedDtype (dt, who)
      val () = L.validate (#limits opts)
      val n = #n opts
      val k = #k opts
      val () =
        if n < 1 then E.fail (E.InvalidOption, who ^ ": n must be >= 1")
        else if k < 1 orelse k > n then E.fail (E.InvalidOption, who ^ ": k must be in [1, n]")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
          E.fail (E.InvalidOption, who ^ ": tol must be finite and >= 0")
        else if #maxIter opts < 1 then E.fail (E.InvalidOption, who ^ ": maxIter must be >= 1")
        else ()
      val ncv =
        case #ncv opts of
          SOME m =>
            if m < k orelse m > n orelse (n > k andalso m <= k) then
              E.fail (E.InvalidOption, who ^ ": ncv must satisfy k < ncv <= n (or ncv = n when k = n)")
            else m
        | NONE => Int.min (n, Int.max (2 * k + 1, k + 8))
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt ncv), IntInf.fromInt (if isCpx then 16 else 8))
      val () =
        if IntInf.> (bytes, #maxDenseBytes (#limits opts)) then
          E.fail (E.LimitExceeded, who ^ ": Arnoldi basis exceeds maxDenseBytes")
        else ()
      val rng0 = Random.fromSeed (if #seed opts = 0w0 then 0wxF12A49AC0123456 else #seed opts)
      val (vRaw, rng1) = arRandVec (isCpx, n, rng0)
      val vn = arRvNorm2 vRaw
      val v0 = if vn > 1.0e~300 then arRvScale (isCpx, n, 1.0 / vn, vRaw) else vRaw
    in
      if #generalized opts then
        let
          val st0 : 'a arnoldi_state = {
            opts = opts, dt = dt, isCpx = isCpx, n = n, k = k, ncv = ncv,
            phase = ArInitB, vBasisRev = [v0], bvBasisRev = [],
            hColsRev = [], pendingW = v0, j = 0, iter = 0, rng = rng1
          }
        in
          ArnoldiNeedB {state = st0, input = arRvToTensor (dt, isCpx, n, v0)}
        end
      else
        let
          val st0 : 'a arnoldi_state = {
            opts = opts, dt = dt, isCpx = isCpx, n = n, k = k, ncv = ncv,
            phase = ArNeedOp, vBasisRev = [v0], bvBasisRev = [v0],
            hColsRev = [], pendingW = v0, j = 0, iter = 0, rng = rng1
          }
        in
          ArnoldiNeedOp {state = st0, input = arRvToTensor (dt, isCpx, n, v0)}
        end
    end

  fun arnoldiFinishCycle (st : 'a arnoldi_state, vBasis : rv vector, bvBasis : rv vector,
                          hCols : cpx vector vector, m : int, beta : real,
                          vNext : rv, bvNext : rv, rng : Random.gen) : 'a arnoldi_action =
    let
      val opts = #opts st
      val isCpx = #isCpx st
      val n = #n st
      val k = #k st
      val nextIt = #iter st + 1
      (* Build dense m x m matrix H_m in C128 *)
      val hMat = T.fromVector D.c128 ([m, m], Vector.tabulate (m * m, fn idx =>
        let
          val r = idx div m
          val c = idx mod m
          val (re, im) = Vector.sub (Vector.sub (hCols, c), r)
        in {re = re, im = im} end))
      val hUse =
        if #symmetric opts then
          T.mul (T.scalar D.c128 {re = 0.5, im = 0.0}, T.add (hMat, T.conj (T.transpose2d hMat)))
        else hMat
      val (evalV, eigVecs) =
        if #symmetric opts then
          let
            val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} hUse
            val ev = T.toRealVector (T.contiguous values)
          in
            (Vector.tabulate (m, fn i => {re = RealVector.sub (ev, i), im = 0.0}), vectors)
          end
        else
          let val {values, vectors} = Lapack.eigComplex hUse
          in (T.toVector (T.contiguous values), vectors) end
      val evMat = T.toVector (T.contiguous eigVecs)
      (* Rank eigenvalues by target spectrum selector *)
      fun backTransform (mu : D.complex128) : D.complex128 =
        case #sigma opts of
          NONE => mu
        | SOME sigZ =>
            if cAbs (#re mu, #im mu) <= 1.0e~300 then {re = Real.posInf, im = Real.posInf}
            else
              let val (ir, ii) = cDiv (1.0, 0.0, #re mu, #im mu)
              in {re = #re sigZ + ir, im = #im sigZ + ii} end
      val orderIdxs = sortIndicesBy (fn (i, j) =>
        let
          val li = Vector.sub (evalV, i)
          val lj = Vector.sub (evalV, j)
          val keyI = case #sigma opts of SOME _ => cAbs (#re li, #im li) | NONE => genOrderKey (#which opts, li)
          val keyJ = case #sigma opts of SOME _ => cAbs (#re lj, #im lj) | NONE => genOrderKey (#which opts, lj)
        in keyI > keyJ end) m
      val selK = List.take (orderIdxs, k)
      (* Check Ritz residual estimates |beta * e_m^T y_i| *)
      val resList = List.map (fn idx =>
        let
          val mu = Vector.sub (evalV, idx)
          val lastComp = Vector.sub (evMat, (m - 1) * m + idx)
          val est = beta * cAbs (#re lastComp, #im lastComp)
          val scale = Real.max (1.0, cAbs (#re mu, #im mu))
        in (idx, backTransform mu, est, est <= #tol opts * scale) end) selK
      val nconv = List.length (List.filter (fn (_, _, _, ok) => ok) resList)
    in
      if nconv >= k orelse nextIt >= #maxIter opts orelse m >= n then
        let
          (* Assemble V_m * Y_k in C128 *)
          val vMatC = T.fromVector D.c128 ([n, m], Vector.tabulate (n * m, fn idx =>
            let
              val r = idx div m
              val c = idx mod m
              val vc = Vector.sub (vBasis, c)
            in
              if not isCpx then {re = RealVector.sub (vc, r), im = 0.0}
              else {re = RealVector.sub (vc, 2 * r), im = RealVector.sub (vc, 2 * r + 1)}
            end))
          val yK = T.fromVector D.c128 ([m, k], Vector.tabulate (m * k, fn idx =>
            let val r = idx div k; val cIdx = List.nth (selK, idx mod k)
            in Vector.sub (evMat, r * m + cIdx) end))
          val ritzVecsRaw = Blas.matmul (vMatC, yK)
          val unitCols = List.tabulate (k, fn j =>
            let
              val col = T.contiguous (T.slice (ritzVecsRaw, [T.All, T.Idx j]))
              val cn = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} col)
            in
              if cn > 1.0e~300 then T.mul (T.scalar D.c128 {re = 1.0 / cn, im = 0.0}, col) else col
            end)
          val outVals = T.fromVector D.c128 ([k], Vector.fromList (List.map #2 resList))
          val outRes = T.fromRealVector ([k], RealVector.fromList (List.map #3 resList))
          val outVecs = T.stack {axis = 1} unitCols
        in
          ArnoldiDone {
            values = outVals, vectors = outVecs, residuals = outRes,
            iterations = nextIt, nconv = nconv, converged = (nconv >= k)
          }
        end
      else
        (* Krylov-Schur / Thick-Restart truncation to p = min(m - 1, max(k, (k + m) div 2)) *)
        let
          val pTarget = Int.min (m - 1, Int.max (k, (k + m) div 2))
          val (qMatC, tMatC, pKeep) =
            if not isCpx then
              let
                val hReal = T.fromRealVector ([m, m], RealVector.tabulate (m * m, fn idx =>
                  #1 (Vector.sub (Vector.sub (hCols, idx mod m), idx div m))))
                val {t = tS, z = zS, values = sVals} = Lapack.schurReal hReal
                val sv = T.toVector (T.contiguous sVals)
                val ord = sortIndicesBy (fn (i, j) =>
                  let
                    val li = Vector.sub (sv, i); val lj = Vector.sub (sv, j)
                    val ki = case #sigma opts of SOME _ => cAbs (#re li, #im li) | NONE => genOrderKey (#which opts, li)
                    val kj = case #sigma opts of SOME _ => cAbs (#re lj, #im lj) | NONE => genOrderKey (#which opts, lj)
                  in ki > kj end) m
                val threshIdx = List.nth (ord, Int.min (pTarget - 1, m - 1))
                val lTh = Vector.sub (sv, threshIdx)
                val thKey = case #sigma opts of SOME _ => cAbs (#re lTh, #im lTh) | NONE => genOrderKey (#which opts, lTh)
                val {t = tOrd, z = zOrd, m = mSel, ...} = Lapack.trsenReal {
                  t = tS, z = zS,
                  select = fn lam =>
                    let val ky = case #sigma opts of SOME _ => cAbs (#re lam, #im lam) | NONE => genOrderKey (#which opts, lam)
                    in ky >= thKey - 1.0e~14 end
                }
                val pUse = Int.max (1, Int.min (m - 1, if mSel > 0 then mSel else pTarget))
                val zC = T.cast D.c128 zOrd
                val tC = T.cast D.c128 tOrd
              in (zC, tC, pUse) end
            else
              let
                val {t = tS, z = zS, values = sVals} = Lapack.schurComplex hUse
                val sv = T.toVector (T.contiguous sVals)
                val ord = sortIndicesBy (fn (i, j) =>
                  let
                    val li = Vector.sub (sv, i); val lj = Vector.sub (sv, j)
                    val ki = case #sigma opts of SOME _ => cAbs (#re li, #im li) | NONE => genOrderKey (#which opts, li)
                    val kj = case #sigma opts of SOME _ => cAbs (#re lj, #im lj) | NONE => genOrderKey (#which opts, lj)
                  in ki > kj end) m
                val threshIdx = List.nth (ord, Int.min (pTarget - 1, m - 1))
                val lTh = Vector.sub (sv, threshIdx)
                val thKey = case #sigma opts of SOME _ => cAbs (#re lTh, #im lTh) | NONE => genOrderKey (#which opts, lTh)
                val {t = tOrd, z = zOrd, m = mSel, ...} = Lapack.trsenComplex {
                  t = tS, z = zS,
                  select = fn lam =>
                    let val ky = case #sigma opts of SOME _ => cAbs (#re lam, #im lam) | NONE => genOrderKey (#which opts, lam)
                    in ky >= thKey - 1.0e~14 end
                }
                val pUse = Int.max (1, Int.min (m - 1, if mSel > 0 then mSel else pTarget))
              in (zOrd, tOrd, pUse) end
          val qVec = T.toVector (T.contiguous qMatC)
          val tVec = T.toVector (T.contiguous tMatC)
          (* Transform basis V_new[0..pKeep-1] = V_m * Q[:, 0..pKeep-1], and append vNext at index pKeep *)
          fun linCombBasis (basis : rv vector, col : int) : rv =
            let
              val len = if isCpx then 2 * n else n
              val arr = RealArray.array (len, 0.0)
              fun lpR r =
                if r >= m then ()
                else
                  let
                    val qrc = Vector.sub (qVec, r * m + col)
                    val vr = Vector.sub (basis, r)
                  in
                    if not isCpx then
                      let
                        val a = #re qrc
                        fun lpI i = if i >= n then ()
                                    else (RealArray.update (arr, i, RealArray.sub (arr, i) + a * RealVector.sub (vr, i)); lpI (i + 1))
                      in lpI 0 end
                    else
                      let
                        val ar = #re qrc; val ai = #im qrc
                        fun lpI i =
                          if i >= n then ()
                          else
                            let val xr = RealVector.sub (vr, 2 * i); val xi = RealVector.sub (vr, 2 * i + 1)
                            in
                              RealArray.update (arr, 2 * i, RealArray.sub (arr, 2 * i) + ar * xr - ai * xi);
                              RealArray.update (arr, 2 * i + 1, RealArray.sub (arr, 2 * i + 1) + ar * xi + ai * xr);
                              lpI (i + 1)
                            end
                      in lpI 0 end;
                    lpR (r + 1)
                  end
              val () = lpR 0
            in RealArray.vector arr end
          val newVRev =
            vNext :: List.rev (List.tabulate (pKeep, fn c => linCombBasis (vBasis, c)))
          val newBvRev =
            if #generalized opts then
              bvNext :: List.rev (List.tabulate (pKeep, fn c => linCombBasis (bvBasis, c)))
            else newVRev
          val newHColsRev =
            List.rev (List.tabulate (pKeep, fn c =>
              Vector.tabulate (#ncv st + 1, fn r =>
                if r < pKeep then
                  let val e = Vector.sub (tVec, r * m + c) in (#re e, #im e) end
                else if r = pKeep then
                  let val qLast = Vector.sub (qVec, (m - 1) * m + c)
                  in (beta * #re qLast, beta * #im qLast) end
                else (0.0, 0.0))))
          val stNext : 'a arnoldi_state = {
            opts = opts, dt = #dt st, isCpx = isCpx, n = n, k = k, ncv = #ncv st,
            phase = ArNeedOp, vBasisRev = newVRev, bvBasisRev = newBvRev,
            hColsRev = newHColsRev, pendingW = vNext, j = pKeep, iter = nextIt, rng = rng
          }
        in
          ArnoldiNeedOp {state = stNext, input = arRvToTensor (#dt st, isCpx, n, vNext)}
        end
    end

  fun arnoldiOrthStep (st : 'a arnoldi_state, wIn : rv, bwIn : rv) : 'a arnoldi_action =
    let
      val isCpx = #isCpx st
      val n = #n st
      val j = #j st
      val ncv = #ncv st
      val vBasis = Vector.fromList (List.rev (#vBasisRev st))
      val bvBasis = Vector.fromList (List.rev (#bvBasisRev st))
      val hCol = Array.array (ncv + 1, (0.0, 0.0))
      (* 2-pass MGS in B-inner-product (or Euclidean when B = I) *)
      fun mgsPass (w : rv, bw : rv) : rv * rv =
        let
          fun lp (i, cw, cbw) =
            if i > j then (cw, cbw)
            else
              let
                val vi = Vector.sub (vBasis, i)
                val bvi = Vector.sub (bvBasis, i)
                val (hr, hi) = arRvDot (isCpx, n, bvi, cw)
                val (oldR, oldI) = Array.sub (hCol, i)
                val () = Array.update (hCol, i, (oldR + hr, oldI + hi))
                val cw' = arRvAxpy (isCpx, n, (~hr, ~hi), vi, cw)
                val cbw' = if #generalized (#opts st) then arRvAxpy (isCpx, n, (~hr, ~hi), bvi, cbw) else cw'
              in lp (i + 1, cw', cbw') end
        in lp (0, w, bw) end
      val (w1, bw1) = mgsPass (wIn, bwIn)
      val (w2, bw2) = mgsPass (w1, bw1)
      val (wbwR, _) = arRvDot (isCpx, n, bw2, w2)
      val beta = if wbwR > 0.0 then Math.sqrt wbwR else 0.0
      val () = Array.update (hCol, j + 1, (beta, 0.0))
      val hColVec = Array.vector hCol
      val hColsRev' = hColVec :: #hColsRev st
      val (vNext, bvNext, rng') =
        if beta > 1.0e~14 then
          (arRvScale (isCpx, n, 1.0 / beta, w2), arRvScale (isCpx, n, 1.0 / beta, bw2), #rng st)
        else
          (* Invariant subspace / breakdown: draw fresh orthogonalized vector *)
          let
            val (r0, g1) = arRandVec (isCpx, n, #rng st)
            fun orthRand (i, cw) =
              if i > j then cw
              else
                let
                  val vi = Vector.sub (vBasis, i)
                  val bvi = Vector.sub (bvBasis, i)
                  val (hr, hi) = arRvDot (isCpx, n, bvi, cw)
                in orthRand (i + 1, arRvAxpy (isCpx, n, (~hr, ~hi), vi, cw)) end
            val r1 = orthRand (0, orthRand (0, r0))
            val rn = arRvNorm2 r1
            val vN = if rn > 1.0e~300 then arRvScale (isCpx, n, 1.0 / rn, r1) else r1
          in (vN, vN, g1) end
    in
      if j + 1 >= ncv then
        arnoldiFinishCycle (st, vBasis, bvBasis, Vector.fromList (List.rev hColsRev'),
                            ncv, beta, vNext, bvNext, rng')
      else
        let
          val stNext : 'a arnoldi_state = {
            opts = #opts st, dt = #dt st, isCpx = isCpx, n = n, k = #k st, ncv = ncv,
            phase = ArNeedOp,
            vBasisRev = vNext :: #vBasisRev st,
            bvBasisRev = bvNext :: #bvBasisRev st,
            hColsRev = hColsRev',
            pendingW = vNext, j = j + 1, iter = #iter st, rng = rng'
          }
        in
          ArnoldiNeedOp {state = stNext, input = arRvToTensor (#dt st, isCpx, n, vNext)}
        end
    end

  fun arnoldiStep (st : 'a arnoldi_state) (resp : 'a arnoldi_response) : 'a arnoldi_action =
    let
      val who = "SparseEigen.arnoldiStep"
      val isCpx = #isCpx st
      val n = #n st
    in
      case (#phase st, resp) of
        (ArInitB, ArnoldiBResult bvT) =>
          let
            val bv0 = arTensorToRv (#dt st, isCpx, n, bvT, who)
            val v0 = hd (#vBasisRev st)
            val (vbv, _) = arRvDot (isCpx, n, v0, bv0)
            val scale = if vbv > 1.0e~300 then 1.0 / Math.sqrt vbv else 1.0
            val v0N = arRvScale (isCpx, n, scale, v0)
            val bv0N = arRvScale (isCpx, n, scale, bv0)
            val st' : 'a arnoldi_state = {
              opts = #opts st, dt = #dt st, isCpx = isCpx, n = n, k = #k st, ncv = #ncv st,
              phase = ArNeedOp, vBasisRev = [v0N], bvBasisRev = [bv0N],
              hColsRev = [], pendingW = v0N, j = 0, iter = 0, rng = #rng st
            }
          in
            ArnoldiNeedOp {state = st', input = arRvToTensor (#dt st, isCpx, n, v0N)}
          end
      | (ArNeedOp, ArnoldiOpResult wT) =>
          let
            val w = arTensorToRv (#dt st, isCpx, n, wT, who)
          in
            if #generalized (#opts st) then
              let
                val st' : 'a arnoldi_state = {
                  opts = #opts st, dt = #dt st, isCpx = isCpx, n = n, k = #k st, ncv = #ncv st,
                  phase = ArNeedBW, vBasisRev = #vBasisRev st, bvBasisRev = #bvBasisRev st,
                  hColsRev = #hColsRev st, pendingW = w, j = #j st, iter = #iter st, rng = #rng st
                }
              in
                ArnoldiNeedB {state = st', input = wT}
              end
            else
              arnoldiOrthStep (st, w, w)
          end
      | (ArNeedBW, ArnoldiBResult bwT) =>
          let val bw = arTensorToRv (#dt st, isCpx, n, bwT, who)
          in arnoldiOrthStep (st, #pendingW st, bw) end
      | _ => E.fail (E.InvalidOption, who ^ ": response does not match pending Arnoldi action")
    end
end
