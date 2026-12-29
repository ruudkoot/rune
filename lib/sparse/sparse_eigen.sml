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
end
