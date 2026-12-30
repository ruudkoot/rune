(* Sparse matrix preconditioners including Jacobi, Block Jacobi, SOR/SSOR,
   IC(0)/MIC/ICT, ILU(0)/ILU(k)/ILUT/ILUTP, Chebyshev polynomials, SPAI
   approximate inverses, and Ruge-Stuben and Smoothed Aggregation AMG.

   Implements: SPARSE_PRECOND *)
structure SparsePrecond :> SPARSE_PRECOND =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse
  structure LO = LinearOp
  structure SC = SparseChol
  structure SD = SparseDirect
  structure SL = SparseLu
  structure O = SparseOrder
  structure S = SparseStorage

  datatype amg_method = AmgClassical | AmgSmoothedAggregation
  datatype amg_cycle = VCycle | WCycle | FCycle
  datatype amg_smoother =
      SmoothJacobi
    | SmoothGaussSeidel
    | SmoothSsor of real
    | SmoothChebyshev of int

  type amg_options = {
    method : amg_method,
    cycle : amg_cycle,
    theta : real,
    omega : real,
    smoother : amg_smoother,
    preSmooth : int,
    postSmooth : int,
    maxLevels : int,
    coarseSize : int
  }

  val defaultAmgOptions : amg_options = {
    method = AmgSmoothedAggregation,
    cycle = VCycle,
    theta = 0.25,
    omega = 4.0 / 3.0,
    smoother = SmoothSsor 1.0,
    preSmooth = 1,
    postSmooth = 1,
    maxLevels = 25,
    coarseSize = 64
  }

  datatype schwarz_variant =
      SchwarzAdditive
    | SchwarzRestricted
    | SchwarzMultiplicative

  datatype schwarz_local_solver =
      SchwarzLu
    | SchwarzChol
    | SchwarzIlu0

  type schwarz_options = {
    numSubdomains : int,
    overlap : int,
    variant : schwarz_variant,
    localSolver : schwarz_local_solver,
    coarseCorrection : bool,
    limits : L.t
  }

  val defaultSchwarzOptions : schwarz_options = {
    numSubdomains = 4,
    overlap = 1,
    variant = SchwarzRestricted,
    localSolver = SchwarzLu,
    coarseCorrection = false,
    limits = L.default
  }

  datatype precond_spec =
      PrecondNone
    | PrecondJacobi
    | PrecondBlockJacobi of int
    | PrecondSor of real
    | PrecondSsor of real
    | PrecondIc0
    | PrecondMic of {diagShift : real}
    | PrecondIct of {dropTol : real, fillFactor : real, diagShift : real}
    | PrecondIlu0
    | PrecondIluk of {level : int}
    | PrecondIlut of {dropTol : real, fillFactor : real}
    | PrecondIlutp of {dropTol : real, fillFactor : real, pivTol : real}
    | PrecondChebyshev of {degree : int, eigMin : real option, eigMax : real option}
    | PrecondSpai of {maxFill : int, eps : real}
    | PrecondAmg of amg_options
    | PrecondSchwarz of schwarz_options

  (* ---- Numeric Helpers & Validation ---- *)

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
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
        else E.fail (E.NonFiniteInput, (who ^ ": non-finite value (NaN or Inf)"))
    in
      loop 0
    end

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
    else E.fail (E.NonFiniteInput, (who ^ ": non-finite value (NaN or Inf)"))

  fun checkSquareMat (a : 'a M.t, who : string) : int =
    let
      val nr = M.rows a
      val nc = M.cols a
    in
      if nr <> nc then
        E.fail (E.NotSquare,
          (who ^ ": expected square matrix, got "
           ^ Int.toString nr ^ " x " ^ Int.toString nc))
      else nr
    end

  fun toF64Vec (t : 'a T.t) : RealVector.vector =
    let
      val tf =
        case DT.pack (T.contiguous t) of
          DT.F64 f => f
        | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous t)))
      val rv = T.toRealVector tf
      val () = checkFiniteRealVec (rv, "SparsePrecond")
    in
      rv
    end

  fun fromF64Vec (dt : 'a D.dtype, rv : RealVector.vector) : 'a T.t =
    let
      val n = RealVector.length rv
      val tf = T.fromRealVector ([n], rv)
    in
      case D.id dt of
        D.F64 => DT.unpackExn dt (DT.F64 tf)
      | _ => T.cast dt tf
    end

  fun toC128Interleaved (t : 'a T.t) : RealVector.vector =
    let
      val tc =
        case DT.pack (T.contiguous t) of
          DT.C128 c => c
        | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous t)))
      val cv = T.toVector tc
      val n = Vector.length cv
      val arr = RealArray.array (2 * n, 0.0)
      fun loop i =
        if i >= n then ()
        else
          let
            val {re, im} = Vector.sub (cv, i)
          in
            if Real.isFinite re andalso Real.isFinite im then
              (RealArray.update (arr, 2 * i, re);
               RealArray.update (arr, 2 * i + 1, im);
               loop (i + 1))
            else
              E.fail (E.NonFiniteInput, "SparsePrecond: non-finite complex value")
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun fromC128Interleaved (dt : 'a D.dtype, rv : RealVector.vector) : 'a T.t =
    let
      val n = RealVector.length rv div 2
      val cv = Vector.tabulate (n, fn i =>
        {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)})
      val tc = T.fromVector D.c128 ([n], cv)
    in
      case D.id dt of
        D.C128 => DT.unpackExn dt (DT.C128 tc)
      | _ => T.cast dt tc
    end

  datatype num_csr =
      CsrReal of {n : int, rp : int vector, ci : int vector, vals : RealVector.vector}
    | CsrCpx of {n : int, rp : int vector, ci : int vector, vals : RealVector.vector}

  fun extractNumCsr (isCpx : bool, a : 'a M.t, who : string) : num_csr =
    let
      val n = checkSquareMat (a, who)
      val csr = M.toCsr a
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val nnz = M.nnz csr
      val dt = M.dtype csr
    in
      if not isCpx then
        let
          val rv =
            case DS.pack csr of
              DS.F64 mf => M.valuesReal mf
            | _ => T.toRealVector (T.cast D.f64 (T.fromVector dt ([nnz], M.values csr)))
          val () = checkFiniteRealVec (rv, who)
        in
          CsrReal {n = n, rp = rp, ci = ci, vals = rv}
        end
      else
        let
          val cv =
            case DS.pack csr of
              DS.C128 mc => M.values mc
            | _ =>
                let
                  val t = T.fromVector dt ([nnz], M.values csr)
                in
                  T.toVector (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 t)))
                end
          val arr = RealArray.array (2 * nnz, 0.0)
          fun loop i =
            if i >= nnz then ()
            else
              let
                val {re, im} = Vector.sub (cv, i)
              in
                if Real.isFinite re andalso Real.isFinite im then
                  (RealArray.update (arr, 2 * i, re);
                   RealArray.update (arr, 2 * i + 1, im);
                   loop (i + 1))
                else
                  E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
              end
          val () = loop 0
        in
          CsrCpx {n = n, rp = rp, ci = ci, vals = RealArray.vector arr}
        end
    end

  fun cDiv (ar : real, ai : real, br : real, bi : real) : real * real =
    if Real.abs br >= Real.abs bi then
      let
        val r = bi / br
        val d = br + r * bi
      in
        ((ar + r * ai) / d, (ai - r * ar) / d)
      end
    else
      let
        val r = br / bi
        val d = bi + r * br
      in
        ((ar * r + ai) / d, (ai * r - ar) / d)
      end

  fun cAbs (re : real, im : real) : real = S.hypot (re, im)

  fun mkOpFromRealFns (dt : 'a D.dtype, n : int,
                       mv : RealVector.vector -> RealVector.vector,
                       rmv : RealVector.vector -> RealVector.vector) : 'a LO.t =
    LO.fromFn dt {
      shape = (n, n),
      matvec = fn x => fromF64Vec (dt, mv (toF64Vec x)),
      rmatvec = SOME (fn y => fromF64Vec (dt, rmv (toF64Vec y))),
      matmat = NONE,
      rmatmat = NONE
    }

  fun mkOpFromCpxFns (dt : 'a D.dtype, n : int,
                      mv : RealVector.vector -> RealVector.vector,
                      rmv : RealVector.vector -> RealVector.vector) : 'a LO.t =
    LO.fromFn dt {
      shape = (n, n),
      matvec = fn x => fromC128Interleaved (dt, mv (toC128Interleaved x)),
      rmatvec = SOME (fn y => fromC128Interleaved (dt, rmv (toC128Interleaved y))),
      matmat = NONE,
      rmatmat = NONE
    }

  (* ---- Jacobi, SOR & SSOR ---- *)

  fun buildJacobi (dt : 'a D.dtype, ncsr : num_csr) : 'a LO.t =
    case ncsr of
      CsrReal {n, rp, ci, vals} =>
        let
          val invD = RealArray.array (n, 1.0)
          fun loop i =
            if i >= n then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun find k =
                  if k >= e then ()
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      if c = i then
                        let val d = RealVector.sub (vals, k)
                        in
                          if Real.abs d > 1.0e~15 then RealArray.update (invD, i, 1.0 / d)
                          else ()
                        end
                      else if c < i then find (k + 1)
                      else ()
                    end
              in
                find s;
                loop (i + 1)
              end
          val () = loop 0
          val invDv = RealArray.vector invD
          fun apply rv =
            RealVector.tabulate (n, fn i => RealVector.sub (invDv, i) * RealVector.sub (rv, i))
        in
          mkOpFromRealFns (dt, n, apply, apply)
        end
    | CsrCpx {n, rp, ci, vals} =>
        let
          val invD = RealArray.array (2 * n, 0.0)
          fun loop i =
            if i >= n then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun find k =
                  if k >= e then RealArray.update (invD, 2 * i, 1.0)
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      if c = i then
                        let
                          val re = RealVector.sub (vals, 2 * k)
                          val im = RealVector.sub (vals, 2 * k + 1)
                        in
                          if cAbs (re, im) > 1.0e~15 then
                            let val (dr, di) = cDiv (1.0, 0.0, re, im)
                            in
                              RealArray.update (invD, 2 * i, dr);
                              RealArray.update (invD, 2 * i + 1, di)
                            end
                          else RealArray.update (invD, 2 * i, 1.0)
                        end
                      else if c < i then find (k + 1)
                      else RealArray.update (invD, 2 * i, 1.0)
                    end
              in
                find s;
                loop (i + 1)
              end
          val () = loop 0
          val invDv = RealArray.vector invD
          fun apply (isConj : bool) rv =
            let
              val out = RealArray.array (2 * n, 0.0)
              fun run i =
                if i >= n then ()
                else
                  let
                    val dr = RealVector.sub (invDv, 2 * i)
                    val di0 = RealVector.sub (invDv, 2 * i + 1)
                    val di = if isConj then ~di0 else di0
                    val xr = RealVector.sub (rv, 2 * i)
                    val xi = RealVector.sub (rv, 2 * i + 1)
                  in
                    RealArray.update (out, 2 * i, dr * xr - di * xi);
                    RealArray.update (out, 2 * i + 1, dr * xi + di * xr);
                    run (i + 1)
                  end
              val () = run 0
            in
              RealArray.vector out
            end
        in
          mkOpFromCpxFns (dt, n, apply false, apply true)
        end

  fun buildBlockJacobi (dt : 'a D.dtype, bsz : int, isCpx : bool, a : 'a M.t) : 'a LO.t =
    let
      val () =
        if bsz < 1 then
          E.fail (E.InvalidOption, ("PrecondBlockJacobi: block size must be >= 1, got " ^ Int.toString bsz))
        else ()
      val n = checkSquareMat (a, "SparsePrecond.buildBlockJacobi")
      val ncsr = extractNumCsr (isCpx, a, "SparsePrecond.buildBlockJacobi")
    in
      if n = 0 then LO.identity dt 0
      else if bsz = 1 then buildJacobi (dt, ncsr)
      else
        let
          val maxSz = Int.min (n, bsz)
          val _ =
            if isCpx then S.validateDenseBytes L.default D.c128 (maxSz, maxSz)
            else S.validateDenseBytes L.default D.f64 (maxSz, maxSz)
          val numBlocks = (n + bsz - 1) div bsz
        in
          case ncsr of
            CsrReal {rp, ci, vals, ...} =>
              let
                val invBlocks = Vector.tabulate (numBlocks, fn b =>
                  let
                    val r0 = b * bsz
                    val r1 = Int.min (n, r0 + bsz)
                    val sz = r1 - r0
                    val arr = RealArray.array (sz * sz, 0.0)
                    fun fillRow i =
                      if i >= r1 then ()
                      else
                        let
                          val s = Vector.sub (rp, i)
                          val e = Vector.sub (rp, i + 1)
                          val locR = i - r0
                          fun loop k =
                            if k >= e then ()
                            else
                              let val c = Vector.sub (ci, k)
                              in
                                if c >= r0 andalso c < r1 then
                                  RealArray.update (arr, locR * sz + (c - r0), RealVector.sub (vals, k))
                                else ();
                                loop (k + 1)
                              end
                        in
                          loop s;
                          fillRow (i + 1)
                        end
                    val () = fillRow r0
                    val mat = T.fromRealVector ([sz, sz], RealArray.vector arr)
                    val invM =
                      Lapack.inv mat
                      handle TensorError.TensorError _ =>
                        let
                          val eyeM = T.eye D.f64 {rows = sz, cols = sz, k = 0}
                          val blkScale = Real.max (1.0, T.item (T.norm {kind = T.NormInf, axes = NONE, keepdims = false} mat))
                        in
                          Lapack.inv (T.add (mat, T.mul (T.scalar D.f64 (1.0e~12 * blkScale), eyeM)))
                          handle TensorError.TensorError _ => eyeM
                        end
                  in
                    (r0, sz, T.toRealVector (T.contiguous invM))
                  end)
                fun apply (isT : bool) (rv : RealVector.vector) : RealVector.vector =
                  let
                    val out = RealArray.array (n, 0.0)
                    fun doBlk b =
                      if b >= numBlocks then ()
                      else
                        let
                          val (r0, sz, invV) = Vector.sub (invBlocks, b)
                          fun rowLoop i =
                            if i >= sz then ()
                            else
                              let
                                fun colLoop (j, acc) =
                                  if j >= sz then acc
                                  else
                                    let
                                      val idx = if isT then j * sz + i else i * sz + j
                                    in
                                      colLoop (j + 1, acc + RealVector.sub (invV, idx) * RealVector.sub (rv, r0 + j))
                                    end
                              in
                                RealArray.update (out, r0 + i, colLoop (0, 0.0));
                                rowLoop (i + 1)
                              end
                        in
                          rowLoop 0;
                          doBlk (b + 1)
                        end
                    val () = doBlk 0
                  in
                    RealArray.vector out
                  end
              in
                mkOpFromRealFns (dt, n, apply false, apply true)
              end
          | CsrCpx {rp, ci, vals, ...} =>
              let
                val invBlocks = Vector.tabulate (numBlocks, fn b =>
                  let
                    val r0 = b * bsz
                    val r1 = Int.min (n, r0 + bsz)
                    val sz = r1 - r0
                    val arr = Array.array (sz * sz, {re = 0.0, im = 0.0})
                    fun fillRow i =
                      if i >= r1 then ()
                      else
                        let
                          val s = Vector.sub (rp, i)
                          val e = Vector.sub (rp, i + 1)
                          val locR = i - r0
                          fun loop k =
                            if k >= e then ()
                            else
                              let val c = Vector.sub (ci, k)
                              in
                                if c >= r0 andalso c < r1 then
                                  Array.update (arr, locR * sz + (c - r0),
                                    {re = RealVector.sub (vals, 2 * k), im = RealVector.sub (vals, 2 * k + 1)})
                                else ();
                                loop (k + 1)
                              end
                        in
                          loop s;
                          fillRow (i + 1)
                        end
                    val () = fillRow r0
                    val mat = T.fromVector D.c128 ([sz, sz], Array.vector arr)
                    val invM =
                      Lapack.inv mat
                      handle TensorError.TensorError _ =>
                        let
                          val eyeM = T.eye D.c128 {rows = sz, cols = sz, k = 0}
                          val blkScale = Real.max (1.0, T.item (T.norm {kind = T.NormInf, axes = NONE, keepdims = false} mat))
                        in
                          Lapack.inv (T.add (mat, T.mul (T.scalar D.c128 {re = 1.0e~12 * blkScale, im = 0.0}, eyeM)))
                          handle TensorError.TensorError _ => eyeM
                        end
                  in
                    (r0, sz, T.toVector (T.contiguous invM))
                  end)
                fun apply (isH : bool) (rv : RealVector.vector) : RealVector.vector =
                  let
                    val out = RealArray.array (2 * n, 0.0)
                    fun doBlk b =
                      if b >= numBlocks then ()
                      else
                        let
                          val (r0, sz, invV) = Vector.sub (invBlocks, b)
                          fun rowLoop i =
                            if i >= sz then ()
                            else
                              let
                                fun colLoop (j, ar, ai) =
                                  if j >= sz then (ar, ai)
                                  else
                                    let
                                      val idx = if isH then j * sz + i else i * sz + j
                                      val {re = mre, im = mim0} = Vector.sub (invV, idx)
                                      val mim = if isH then ~mim0 else mim0
                                      val xr = RealVector.sub (rv, 2 * (r0 + j))
                                      val xi = RealVector.sub (rv, 2 * (r0 + j) + 1)
                                    in
                                      colLoop (j + 1, ar + mre * xr - mim * xi, ai + mre * xi + mim * xr)
                                    end
                                val (sr, si) = colLoop (0, 0.0, 0.0)
                              in
                                RealArray.update (out, 2 * (r0 + i), sr);
                                RealArray.update (out, 2 * (r0 + i) + 1, si);
                                rowLoop (i + 1)
                              end
                        in
                          rowLoop 0;
                          doBlk (b + 1)
                        end
                    val () = doBlk 0
                  in
                    RealArray.vector out
                  end
              in
                mkOpFromCpxFns (dt, n, apply false, apply true)
              end
        end
    end

  fun buildSorOrSsor (dt : 'a D.dtype, isSsor : bool, omega : real, ncsr : num_csr) : 'a LO.t =
    let
      val () =
        if not (Real.isFinite omega) orelse omega <= 0.0 orelse omega >= 2.0 then
          E.fail (E.InvalidOption,
            ("SparsePrecond SOR/SSOR omega must be finite in (0, 2), got " ^ Real.toString omega))
        else ()
    in
      case ncsr of
        CsrReal {n, rp, ci, vals} =>
          let
            val diagArr = RealArray.array (n, 1.0)
            val diagIdx = Array.array (n, ~1)
            fun prep i =
              if i >= n then ()
              else
                let
                  val s = Vector.sub (rp, i)
                  val e = Vector.sub (rp, i + 1)
                  fun scan k =
                    if k >= e then ()
                    else
                      let val c = Vector.sub (ci, k)
                      in
                        if c = i then
                          let val d = RealVector.sub (vals, k)
                          in
                            if Real.abs d > 1.0e~15 then RealArray.update (diagArr, i, d) else ();
                            Array.update (diagIdx, i, k)
                          end
                        else if c < i then scan (k + 1)
                        else ()
                      end
                in
                  scan s;
                  prep (i + 1)
                end
            val () = prep 0
            val diagV = RealArray.vector diagArr
            val diagPos = Array.vector diagIdx

            fun sorFwd (rv : RealVector.vector) : RealVector.vector =
              let
                val y = RealArray.array (n, 0.0)
                fun rowLoop i =
                  if i >= n then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun sumLower (k, acc) =
                        if k >= e then acc
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c < i then
                              sumLower (k + 1, acc + RealVector.sub (vals, k) * RealArray.sub (y, c))
                            else acc
                          end
                      val lsum = sumLower (s, 0.0)
                      val d = RealVector.sub (diagV, i)
                    in
                      RealArray.update (y, i, omega * (RealVector.sub (rv, i) - lsum) / d);
                      rowLoop (i + 1)
                    end
                val () = rowLoop 0
              in
                RealArray.vector y
              end

            fun sorFwdAdj (rv : RealVector.vector) : RealVector.vector =
              let
                val y = RealArray.array (n, 0.0)
                val () = RealArray.copyVec {src = rv, dst = y, di = 0}
                fun rowLoop i =
                  if i < 0 then ()
                  else
                    let
                      val yi = omega * RealArray.sub (y, i) / RealVector.sub (diagV, i)
                      val () = RealArray.update (y, i, yi)
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun updLower k =
                        if k >= e then ()
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c < i then
                              (RealArray.update (y, c, RealArray.sub (y, c) - RealVector.sub (vals, k) * yi);
                               updLower (k + 1))
                            else ()
                          end
                    in
                      updLower s;
                      rowLoop (i - 1)
                    end
                val () = rowLoop (n - 1)
              in
                RealArray.vector y
              end

            fun ssorApply (rv : RealVector.vector) : RealVector.vector =
              let
                val z = sorFwd rv
                val scaleW = (2.0 - omega) / omega
                val y = RealArray.array (n, 0.0)
                fun rowBack i =
                  if i < 0 then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      val dp = Vector.sub (diagPos, i)
                      val uStart = if dp >= 0 then dp + 1 else s
                      fun sumUpper (k, acc) =
                        if k >= e then acc
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c > i then
                              sumUpper (k + 1, acc + RealVector.sub (vals, k) * RealArray.sub (y, c))
                            else sumUpper (k + 1, acc)
                          end
                      val usum = sumUpper (uStart, 0.0)
                      val d = RealVector.sub (diagV, i)
                      val rhs = scaleW * d * RealVector.sub (z, i) - usum
                    in
                      RealArray.update (y, i, omega * rhs / d);
                      rowBack (i - 1)
                    end
                val () = rowBack (n - 1)
              in
                RealArray.vector y
              end

            fun ssorAdj (rv : RealVector.vector) : RealVector.vector =
              let
                (* Solve (D + omega U)^T w = omega r via column-oriented forward sweep *)
                val w = RealArray.array (n, 0.0)
                val () = RealArray.copyVec {src = rv, dst = w, di = 0}
                fun fwdUT i =
                  if i >= n then ()
                  else
                    let
                      val wi = omega * RealArray.sub (w, i) / RealVector.sub (diagV, i)
                      val () = RealArray.update (w, i, wi)
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      val dp = Vector.sub (diagPos, i)
                      val uStart = if dp >= 0 then dp + 1 else s
                      fun updUpper k =
                        if k >= e then ()
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c > i then
                              RealArray.update (w, c, RealArray.sub (w, c) - RealVector.sub (vals, k) * wi)
                            else ();
                            updUpper (k + 1)
                          end
                    in
                      updUpper uStart;
                      fwdUT (i + 1)
                    end
                val () = fwdUT 0
                val scaleW = (2.0 - omega) / omega
                val rhs = RealVector.tabulate (n, fn i => scaleW * RealVector.sub (diagV, i) * RealArray.sub (w, i))
              in
                sorFwdAdj rhs
              end
          in
            if isSsor then mkOpFromRealFns (dt, n, ssorApply, ssorAdj)
            else mkOpFromRealFns (dt, n, sorFwd, sorFwdAdj)
          end
      | CsrCpx {n, rp, ci, vals} =>
          let
            val diagRe = RealArray.array (n, 1.0)
            val diagIm = RealArray.array (n, 0.0)
            fun prep i =
              if i >= n then ()
              else
                let
                  val s = Vector.sub (rp, i)
                  val e = Vector.sub (rp, i + 1)
                  fun scan k =
                    if k >= e then ()
                    else
                      let val c = Vector.sub (ci, k)
                      in
                        if c = i then
                          let
                            val re = RealVector.sub (vals, 2 * k)
                            val im = RealVector.sub (vals, 2 * k + 1)
                          in
                            if cAbs (re, im) > 1.0e~15 then
                              (RealArray.update (diagRe, i, re);
                               RealArray.update (diagIm, i, im))
                            else ()
                          end
                        else if c < i then scan (k + 1)
                        else ()
                      end
                in
                  scan s;
                  prep (i + 1)
                end
            val () = prep 0
            val dRe = RealArray.vector diagRe
            val dIm = RealArray.vector diagIm

            fun sorFwd (rv : RealVector.vector) : RealVector.vector =
              let
                val y = RealArray.array (2 * n, 0.0)
                fun rowLoop i =
                  if i >= n then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun sumLower (k, ar, ai) =
                        if k >= e then (ar, ai)
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c < i then
                              let
                                val vr = RealVector.sub (vals, 2 * k)
                                val vi = RealVector.sub (vals, 2 * k + 1)
                                val yr = RealArray.sub (y, 2 * c)
                                val yi = RealArray.sub (y, 2 * c + 1)
                              in
                                sumLower (k + 1, ar + vr * yr - vi * yi, ai + vr * yi + vi * yr)
                              end
                            else (ar, ai)
                          end
                      val (lsr, lsi) = sumLower (s, 0.0, 0.0)
                      val rr = omega * (RealVector.sub (rv, 2 * i) - lsr)
                      val ri = omega * (RealVector.sub (rv, 2 * i + 1) - lsi)
                      val (qr, qi) = cDiv (rr, ri, RealVector.sub (dRe, i), RealVector.sub (dIm, i))
                    in
                      RealArray.update (y, 2 * i, qr);
                      RealArray.update (y, 2 * i + 1, qi);
                      rowLoop (i + 1)
                    end
                val () = rowLoop 0
              in
                RealArray.vector y
              end

            fun sorFwdAdj (rv : RealVector.vector) : RealVector.vector =
              let
                val y = RealArray.array (2 * n, 0.0)
                val () = RealArray.copyVec {src = rv, dst = y, di = 0}
                fun rowLoop i =
                  if i < 0 then ()
                  else
                    let
                      val (qr, qi) = cDiv (omega * RealArray.sub (y, 2 * i),
                                           omega * RealArray.sub (y, 2 * i + 1),
                                           RealVector.sub (dRe, i), ~(RealVector.sub (dIm, i)))
                      val () = RealArray.update (y, 2 * i, qr)
                      val () = RealArray.update (y, 2 * i + 1, qi)
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun updLower k =
                        if k >= e then ()
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c < i then
                              let
                                val vr = RealVector.sub (vals, 2 * k)
                                val vi = ~(RealVector.sub (vals, 2 * k + 1))
                              in
                                RealArray.update (y, 2 * c, RealArray.sub (y, 2 * c) - (vr * qr - vi * qi));
                                RealArray.update (y, 2 * c + 1, RealArray.sub (y, 2 * c + 1) - (vr * qi + vi * qr));
                                updLower (k + 1)
                              end
                            else ()
                          end
                    in
                      updLower s;
                      rowLoop (i - 1)
                    end
                val () = rowLoop (n - 1)
              in
                RealArray.vector y
              end

            fun ssorApply (rv : RealVector.vector) : RealVector.vector =
              let
                val z = sorFwd rv
                val scaleW = (2.0 - omega) / omega
                val y = RealArray.array (2 * n, 0.0)
                fun rowBack i =
                  if i < 0 then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun sumUpper (k, ar, ai) =
                        if k >= e then (ar, ai)
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c > i then
                              let
                                val vr = RealVector.sub (vals, 2 * k)
                                val vi = RealVector.sub (vals, 2 * k + 1)
                                val yr = RealArray.sub (y, 2 * c)
                                val yi = RealArray.sub (y, 2 * c + 1)
                              in
                                sumUpper (k + 1, ar + vr * yr - vi * yi, ai + vr * yi + vi * yr)
                              end
                            else sumUpper (k + 1, ar, ai)
                          end
                      val (usr, usi) = sumUpper (s, 0.0, 0.0)
                      val dr = RealVector.sub (dRe, i)
                      val di = RealVector.sub (dIm, i)
                      val zr = RealVector.sub (z, 2 * i)
                      val zi = RealVector.sub (z, 2 * i + 1)
                      val dzr = scaleW * (dr * zr - di * zi)
                      val dzi = scaleW * (dr * zi + di * zr)
                      val (qr, qi) = cDiv (omega * (dzr - usr), omega * (dzi - usi), dr, di)
                    in
                      RealArray.update (y, 2 * i, qr);
                      RealArray.update (y, 2 * i + 1, qi);
                      rowBack (i - 1)
                    end
                val () = rowBack (n - 1)
              in
                RealArray.vector y
              end

            fun ssorAdj (rv : RealVector.vector) : RealVector.vector =
              let
                (* Solve (D^H + omega U^H) w = omega r via column-oriented forward sweep *)
                val w = RealArray.array (2 * n, 0.0)
                val () = RealArray.copyVec {src = rv, dst = w, di = 0}
                fun fwdUH i =
                  if i >= n then ()
                  else
                    let
                      val (wr, wi) = cDiv (omega * RealArray.sub (w, 2 * i),
                                           omega * RealArray.sub (w, 2 * i + 1),
                                           RealVector.sub (dRe, i), ~(RealVector.sub (dIm, i)))
                      val () = RealArray.update (w, 2 * i, wr)
                      val () = RealArray.update (w, 2 * i + 1, wi)
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun updUpper k =
                        if k >= e then ()
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c > i then
                              let
                                val vr = RealVector.sub (vals, 2 * k)
                                val vi = ~(RealVector.sub (vals, 2 * k + 1))
                              in
                                RealArray.update (w, 2 * c, RealArray.sub (w, 2 * c) - (vr * wr - vi * wi));
                                RealArray.update (w, 2 * c + 1, RealArray.sub (w, 2 * c + 1) - (vr * wi + vi * wr))
                              end
                            else ();
                            updUpper (k + 1)
                          end
                    in
                      updUpper s;
                      fwdUH (i + 1)
                    end
                val () = fwdUH 0
                val scaleW = (2.0 - omega) / omega
                val rhs = RealArray.array (2 * n, 0.0)
                fun fillRhs i =
                  if i >= n then ()
                  else
                    let
                      val dr = RealVector.sub (dRe, i)
                      val di = ~(RealVector.sub (dIm, i))
                      val wr = RealArray.sub (w, 2 * i)
                      val wi = RealArray.sub (w, 2 * i + 1)
                    in
                      RealArray.update (rhs, 2 * i, scaleW * (dr * wr - di * wi));
                      RealArray.update (rhs, 2 * i + 1, scaleW * (dr * wi + di * wr));
                      fillRhs (i + 1)
                    end
                val () = fillRhs 0
              in
                sorFwdAdj (RealArray.vector rhs)
              end
          in
            if isSsor then mkOpFromCpxFns (dt, n, ssorApply, ssorAdj)
            else mkOpFromCpxFns (dt, n, sorFwd, sorFwdAdj)
          end
    end

  (* ---- Incomplete Cholesky: IC(0), MIC(0), ICT ---- *)

  fun solveLowerSymReal (n : int, lRp : int vector, lCi : int vector, lVal : RealVector.vector,
                         lDiag : RealVector.vector, rv : RealVector.vector) : RealVector.vector =
    let
      val y = RealArray.array (n, 0.0)
      fun fwd i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (lRp, i)
            val e = Vector.sub (lRp, i + 1)
            fun sumL (k, acc) =
              if k >= e then acc
              else
                let val c = Vector.sub (lCi, k)
                in sumL (k + 1, acc + RealVector.sub (lVal, k) * RealArray.sub (y, c)) end
            val rhs = RealVector.sub (rv, i) - sumL (s, 0.0)
          in
            RealArray.update (y, i, rhs / RealVector.sub (lDiag, i));
            fwd (i + 1)
          end
      val () = fwd 0
      fun bwd i =
        if i < 0 then ()
        else
          let
            val xi = RealArray.sub (y, i) / RealVector.sub (lDiag, i)
            val () = RealArray.update (y, i, xi)
            val s = Vector.sub (lRp, i)
            val e = Vector.sub (lRp, i + 1)
            fun upd k =
              if k >= e then ()
              else
                let val c = Vector.sub (lCi, k)
                in
                  RealArray.update (y, c, RealArray.sub (y, c) - RealVector.sub (lVal, k) * xi);
                  upd (k + 1)
                end
          in
            upd s;
            bwd (i - 1)
          end
      val () = bwd (n - 1)
    in
      RealArray.vector y
    end

  fun solveLowerSymCpx (n : int, lRp : int vector, lCi : int vector, lVal : RealVector.vector,
                        lDiag : RealVector.vector, rv : RealVector.vector) : RealVector.vector =
    let
      val y = RealArray.array (2 * n, 0.0)
      fun fwd i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (lRp, i)
            val e = Vector.sub (lRp, i + 1)
            fun sumL (k, ar, ai) =
              if k >= e then (ar, ai)
              else
                let
                  val c = Vector.sub (lCi, k)
                  val lr = RealVector.sub (lVal, 2 * k)
                  val li = RealVector.sub (lVal, 2 * k + 1)
                  val yr = RealArray.sub (y, 2 * c)
                  val yi = RealArray.sub (y, 2 * c + 1)
                in
                  sumL (k + 1, ar + lr * yr - li * yi, ai + lr * yi + li * yr)
                end
            val (sr, si) = sumL (s, 0.0, 0.0)
            val d = RealVector.sub (lDiag, i)
          in
            RealArray.update (y, 2 * i, (RealVector.sub (rv, 2 * i) - sr) / d);
            RealArray.update (y, 2 * i + 1, (RealVector.sub (rv, 2 * i + 1) - si) / d);
            fwd (i + 1)
          end
      val () = fwd 0
      fun bwd i =
        if i < 0 then ()
        else
          let
            val d = RealVector.sub (lDiag, i)
            val xr = RealArray.sub (y, 2 * i) / d
            val xi = RealArray.sub (y, 2 * i + 1) / d
            val () = RealArray.update (y, 2 * i, xr)
            val () = RealArray.update (y, 2 * i + 1, xi)
            val s = Vector.sub (lRp, i)
            val e = Vector.sub (lRp, i + 1)
            fun upd k =
              if k >= e then ()
              else
                let
                  val c = Vector.sub (lCi, k)
                  val lr = RealVector.sub (lVal, 2 * k)
                  val li = ~(RealVector.sub (lVal, 2 * k + 1))
                in
                  RealArray.update (y, 2 * c, RealArray.sub (y, 2 * c) - (lr * xr - li * xi));
                  RealArray.update (y, 2 * c + 1, RealArray.sub (y, 2 * c + 1) - (lr * xi + li * xr));
                  upd (k + 1)
                end
          in
            upd s;
            bwd (i - 1)
          end
      val () = bwd (n - 1)
    in
      RealArray.vector y
    end

  fun extractLowerCsrReal (n : int, rp : int vector, ci : int vector, vals : RealVector.vector)
      : int vector * int vector * RealVector.vector * RealVector.vector =
    let
      val lRp = Array.array (n + 1, 0)
      val diagA = RealArray.array (n, 0.0)
      val colsRev = ref ([] : int list)
      val valsRev = ref ([] : real list)
      val cnt = ref 0
      fun rowLoop i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun colLoop k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c < i then
                    (colsRev := c :: !colsRev;
                     valsRev := RealVector.sub (vals, k) :: !valsRev;
                     cnt := !cnt + 1;
                     colLoop (k + 1))
                  else if c = i then
                    (RealArray.update (diagA, i, RealVector.sub (vals, k));
                     colLoop (k + 1))
                  else ()
                end
          in
            colLoop s;
            Array.update (lRp, i + 1, !cnt);
            rowLoop (i + 1)
          end
      val () = rowLoop 0
    in
      (Array.vector lRp,
       Vector.fromList (List.rev (!colsRev)),
       RealVector.fromList (List.rev (!valsRev)),
       RealArray.vector diagA)
    end

  fun extractLowerCsrCpx (n : int, rp : int vector, ci : int vector, vals : RealVector.vector)
      : int vector * int vector * RealVector.vector * RealVector.vector =
    let
      val lRp = Array.array (n + 1, 0)
      val diagA = RealArray.array (n, 0.0)
      val colsRev = ref ([] : int list)
      val valsRev = ref ([] : real list)
      val cnt = ref 0
      fun rowLoop i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun colLoop k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c < i then
                    (colsRev := c :: !colsRev;
                     valsRev := RealVector.sub (vals, 2 * k + 1) :: RealVector.sub (vals, 2 * k) :: !valsRev;
                     cnt := !cnt + 1;
                     colLoop (k + 1))
                  else if c = i then
                    (RealArray.update (diagA, i, RealVector.sub (vals, 2 * k));
                     colLoop (k + 1))
                  else ()
                end
          in
            colLoop s;
            Array.update (lRp, i + 1, !cnt);
            rowLoop (i + 1)
          end
      val () = rowLoop 0
    in
      (Array.vector lRp,
       Vector.fromList (List.rev (!colsRev)),
       RealVector.fromList (List.rev (!valsRev)),
       RealArray.vector diagA)
    end

  fun buildIc0OrMic (dt : 'a D.dtype, isMic : bool, diagShift : real, ncsr : num_csr) : 'a LO.t =
    let
      val () =
        if not (Real.isFinite diagShift) orelse diagShift < 0.0 then
          E.fail (E.InvalidOption,
            ("PrecondMic: diagShift must be finite and >= 0, got " ^ Real.toString diagShift))
        else ()
    in
      case ncsr of
        CsrReal {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (lRp, lCi, aLowV, diagA) = extractLowerCsrReal (n, rp, ci, vals)
              val lNnz = RealVector.length aLowV
              (* Build lower-triangle CSC once for column-oriented right-looking IC(0)/MIC(0) *)
              val colCnt = Array.array (n, 0)
              val () =
                let
                  fun cnt k =
                    if k >= lNnz then ()
                    else
                      let val c = Vector.sub (lCi, k)
                      in Array.update (colCnt, c, Array.sub (colCnt, c) + 1); cnt (k + 1) end
                in cnt 0 end
              val cPtrArr = Array.array (n + 1, 0)
              val () =
                let
                  fun pref (c, acc) =
                    if c >= n then Array.update (cPtrArr, n, acc)
                    else (Array.update (cPtrArr, c, acc); pref (c + 1, acc + Array.sub (colCnt, c)))
                in pref (0, 0) end
              val cPtr = Array.vector cPtrArr
              val curPos = Array.tabulate (n, fn c => Vector.sub (cPtr, c))
              val rIdxArr = Array.array (lNnz, 0)
              val cscToCsrArr = Array.array (lNnz, 0)
              val cValInitArr = RealArray.array (lNnz, 0.0)
              val () =
                let
                  fun fillRow i =
                    if i >= n then ()
                    else
                      let
                        val s = Vector.sub (lRp, i)
                        val e = Vector.sub (lRp, i + 1)
                        fun lp k =
                          if k >= e then ()
                          else
                            let
                              val c = Vector.sub (lCi, k)
                              val p = Array.sub (curPos, c)
                            in
                              Array.update (curPos, c, p + 1);
                              Array.update (rIdxArr, p, i);
                              Array.update (cscToCsrArr, p, k);
                              RealArray.update (cValInitArr, p, RealVector.sub (aLowV, k));
                              lp (k + 1)
                            end
                      in lp s; fillRow (i + 1) end
                in fillRow 0 end
              val rIdx = Array.vector rIdxArr
              val cscToCsr = Array.vector cscToCsrArr
              val cValInit = RealArray.vector cValInitArr

              val cVal = RealArray.array (lNnz, 0.0)
              val lVal = RealArray.array (lNnz, 0.0)
              val diagWork = RealArray.array (n, 0.0)
              val lDiag = RealArray.array (n, 0.0)
              val colPos = Array.array (n, ~1)

              fun tryFactor (shift : real) : bool =
                let
                  val () = RealArray.copyVec {src = cValInit, dst = cVal, di = 0}
                  val () =
                    let
                      fun initD i =
                        if i >= n then ()
                        else
                          let val aii = RealVector.sub (diagA, i)
                          in
                            RealArray.update (diagWork, i, aii + shift * Real.max (1.0, Real.abs aii));
                            initD (i + 1)
                          end
                    in initD 0 end
                  fun colLoop c =
                    if c >= n then true
                    else
                      let
                        val dc = RealArray.sub (diagWork, c)
                      in
                        if not (Real.isFinite dc) orelse dc <= 1.0e~15 then false
                        else
                          let
                            val ld = Math.sqrt dc
                            val () = RealArray.update (lDiag, c, ld)
                            val cs = Vector.sub (cPtr, c)
                            val ce = Vector.sub (cPtr, c + 1)
                            fun scaleCol p =
                              if p >= ce then ()
                              else
                                let
                                  val i = Vector.sub (rIdx, p)
                                  val lic = RealArray.sub (cVal, p) / ld
                                in
                                  RealArray.update (cVal, p, lic);
                                  RealArray.update (diagWork, i, RealArray.sub (diagWork, i) - lic * lic);
                                  scaleCol (p + 1)
                                end
                            val () = scaleCol cs
                            fun outerP p =
                              if p >= ce then ()
                              else
                                let
                                  val j = Vector.sub (rIdx, p)
                                  val ljc = RealArray.sub (cVal, p)
                                  val js = Vector.sub (cPtr, j)
                                  val je = Vector.sub (cPtr, j + 1)
                                  fun markJ u =
                                    if u >= je then ()
                                    else (Array.update (colPos, Vector.sub (rIdx, u), u); markJ (u + 1))
                                  fun unmarkJ u =
                                    if u >= je then ()
                                    else (Array.update (colPos, Vector.sub (rIdx, u), ~1); unmarkJ (u + 1))
                                  val () = markJ js
                                  fun innerQ q =
                                    if q >= ce then ()
                                    else
                                      let
                                        val i = Vector.sub (rIdx, q)
                                        val prod = RealArray.sub (cVal, q) * ljc
                                        val pos = Array.sub (colPos, i)
                                      in
                                        if pos >= 0 then
                                          RealArray.update (cVal, pos, RealArray.sub (cVal, pos) - prod)
                                        else if isMic then
                                          (RealArray.update (diagWork, i, RealArray.sub (diagWork, i) - prod);
                                           RealArray.update (diagWork, j, RealArray.sub (diagWork, j) - prod))
                                        else ();
                                        innerQ (q + 1)
                                      end
                                in
                                  innerQ (p + 1);
                                  unmarkJ js;
                                  outerP (p + 1)
                                end
                          in
                            outerP cs;
                            colLoop (c + 1)
                          end
                      end
                in
                  if colLoop 0 then
                    let
                      fun scatterBack p =
                        if p >= lNnz then ()
                        else (RealArray.update (lVal, Vector.sub (cscToCsr, p), RealArray.sub (cVal, p));
                              scatterBack (p + 1))
                    in
                      scatterBack 0;
                      true
                    end
                  else false
                end

              fun factorWithShift (attempt, shift) =
                if tryFactor shift then ()
                else if attempt >= 24 then
                  E.fail (E.Breakdown, "SparsePrecond IC(0)/MIC: failed to find positive-definite diagonal shift")
                else
                  let
                    val nextS = if Real.== (shift, 0.0) then 1.0e~4 else shift * 2.0
                  in
                    factorWithShift (attempt + 1, nextS)
                  end
              val () = factorWithShift (0, diagShift)
              val lValV = RealArray.vector lVal
              val lDiagV = RealArray.vector lDiag
              fun apply rv = solveLowerSymReal (n, lRp, lCi, lValV, lDiagV, rv)
            in
              mkOpFromRealFns (dt, n, apply, apply)
            end
      | CsrCpx {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (lRp, lCi, aLowV, diagA) = extractLowerCsrCpx (n, rp, ci, vals)
              val lNnz = RealVector.length aLowV div 2
              val colCnt = Array.array (n, 0)
              val () =
                let
                  fun cnt k =
                    if k >= lNnz then ()
                    else
                      let val c = Vector.sub (lCi, k)
                      in Array.update (colCnt, c, Array.sub (colCnt, c) + 1); cnt (k + 1) end
                in cnt 0 end
              val cPtrArr = Array.array (n + 1, 0)
              val () =
                let
                  fun pref (c, acc) =
                    if c >= n then Array.update (cPtrArr, n, acc)
                    else (Array.update (cPtrArr, c, acc); pref (c + 1, acc + Array.sub (colCnt, c)))
                in pref (0, 0) end
              val cPtr = Array.vector cPtrArr
              val curPos = Array.tabulate (n, fn c => Vector.sub (cPtr, c))
              val rIdxArr = Array.array (lNnz, 0)
              val cscToCsrArr = Array.array (lNnz, 0)
              val cValInitArr = RealArray.array (2 * lNnz, 0.0)
              val () =
                let
                  fun fillRow i =
                    if i >= n then ()
                    else
                      let
                        val s = Vector.sub (lRp, i)
                        val e = Vector.sub (lRp, i + 1)
                        fun lp k =
                          if k >= e then ()
                          else
                            let
                              val c = Vector.sub (lCi, k)
                              val p = Array.sub (curPos, c)
                            in
                              Array.update (curPos, c, p + 1);
                              Array.update (rIdxArr, p, i);
                              Array.update (cscToCsrArr, p, k);
                              RealArray.update (cValInitArr, 2 * p, RealVector.sub (aLowV, 2 * k));
                              RealArray.update (cValInitArr, 2 * p + 1, RealVector.sub (aLowV, 2 * k + 1));
                              lp (k + 1)
                            end
                      in lp s; fillRow (i + 1) end
                in fillRow 0 end
              val rIdx = Array.vector rIdxArr
              val cscToCsr = Array.vector cscToCsrArr
              val cValInit = RealArray.vector cValInitArr

              val cVal = RealArray.array (2 * lNnz, 0.0)
              val lVal = RealArray.array (2 * lNnz, 0.0)
              val diagWork = RealArray.array (n, 0.0)
              val lDiag = RealArray.array (n, 0.0)
              val colPos = Array.array (n, ~1)

              fun tryFactor (shift : real) : bool =
                let
                  val () = RealArray.copyVec {src = cValInit, dst = cVal, di = 0}
                  val () =
                    let
                      fun initD i =
                        if i >= n then ()
                        else
                          let val aii = RealVector.sub (diagA, i)
                          in
                            RealArray.update (diagWork, i, aii + shift * Real.max (1.0, Real.abs aii));
                            initD (i + 1)
                          end
                    in initD 0 end
                  fun colLoop c =
                    if c >= n then true
                    else
                      let
                        val dc = RealArray.sub (diagWork, c)
                      in
                        if not (Real.isFinite dc) orelse dc <= 1.0e~15 then false
                        else
                          let
                            val ld = Math.sqrt dc
                            val () = RealArray.update (lDiag, c, ld)
                            val cs = Vector.sub (cPtr, c)
                            val ce = Vector.sub (cPtr, c + 1)
                            fun scaleCol p =
                              if p >= ce then ()
                              else
                                let
                                  val i = Vector.sub (rIdx, p)
                                  val lr = RealArray.sub (cVal, 2 * p) / ld
                                  val li = RealArray.sub (cVal, 2 * p + 1) / ld
                                in
                                  RealArray.update (cVal, 2 * p, lr);
                                  RealArray.update (cVal, 2 * p + 1, li);
                                  RealArray.update (diagWork, i, RealArray.sub (diagWork, i) - (lr * lr + li * li));
                                  scaleCol (p + 1)
                                end
                            val () = scaleCol cs
                            fun outerP p =
                              if p >= ce then ()
                              else
                                let
                                  val j = Vector.sub (rIdx, p)
                                  val ljcR = RealArray.sub (cVal, 2 * p)
                                  val ljcI = ~(RealArray.sub (cVal, 2 * p + 1)) (* conj(L_{j, c}) *)
                                  val js = Vector.sub (cPtr, j)
                                  val je = Vector.sub (cPtr, j + 1)
                                  fun markJ u =
                                    if u >= je then ()
                                    else (Array.update (colPos, Vector.sub (rIdx, u), u); markJ (u + 1))
                                  fun unmarkJ u =
                                    if u >= je then ()
                                    else (Array.update (colPos, Vector.sub (rIdx, u), ~1); unmarkJ (u + 1))
                                  val () = markJ js
                                  fun innerQ q =
                                    if q >= ce then ()
                                    else
                                      let
                                        val i = Vector.sub (rIdx, q)
                                        val licR = RealArray.sub (cVal, 2 * q)
                                        val licI = RealArray.sub (cVal, 2 * q + 1)
                                        val pr = licR * ljcR - licI * ljcI
                                        val pi = licR * ljcI + licI * ljcR
                                        val pos = Array.sub (colPos, i)
                                      in
                                        if pos >= 0 then
                                          (RealArray.update (cVal, 2 * pos, RealArray.sub (cVal, 2 * pos) - pr);
                                           RealArray.update (cVal, 2 * pos + 1, RealArray.sub (cVal, 2 * pos + 1) - pi))
                                        else if isMic then
                                          (RealArray.update (diagWork, i, RealArray.sub (diagWork, i) - pr);
                                           RealArray.update (diagWork, j, RealArray.sub (diagWork, j) - pr))
                                        else ();
                                        innerQ (q + 1)
                                      end
                                in
                                  innerQ (p + 1);
                                  unmarkJ js;
                                  outerP (p + 1)
                                end
                          in
                            outerP cs;
                            colLoop (c + 1)
                          end
                      end
                in
                  if colLoop 0 then
                    let
                      fun scatterBack p =
                        if p >= lNnz then ()
                        else
                          let val k = Vector.sub (cscToCsr, p)
                          in
                            RealArray.update (lVal, 2 * k, RealArray.sub (cVal, 2 * p));
                            RealArray.update (lVal, 2 * k + 1, RealArray.sub (cVal, 2 * p + 1));
                            scatterBack (p + 1)
                          end
                    in
                      scatterBack 0;
                      true
                    end
                  else false
                end

              fun factorWithShift (attempt, shift) =
                if tryFactor shift then ()
                else if attempt >= 24 then
                  E.fail (E.Breakdown, "SparsePrecond IC(0)/MIC: failed to find positive-definite diagonal shift")
                else
                  let
                    val nextS = if Real.== (shift, 0.0) then 1.0e~4 else shift * 2.0
                  in
                    factorWithShift (attempt + 1, nextS)
                  end
              val () = factorWithShift (0, diagShift)
              val lValV = RealArray.vector lVal
              val lDiagV = RealArray.vector lDiag
              fun apply rv = solveLowerSymCpx (n, lRp, lCi, lValV, lDiagV, rv)
            in
              mkOpFromCpxFns (dt, n, apply, apply)
            end
    end

  fun sortAscWithValsReal (arr : (int * real) array, len : int) : unit =
    if len > 1 then
      ArraySort.sortSlice (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) (arr, 0, len)
    else ()

  fun selectTopKByMag (items : (int * real) list, maxK : int) : (int * real) list =
    let
      val len = List.length items
    in
      if len <= maxK then items
      else
        let
          val arr = Array.fromList items
          val () = ArraySort.sort (fn ((_, av), (_, bv)) =>
            let
              val aa = Real.abs av
              val ab = Real.abs bv
            in
              if aa > ab then LESS else if aa < ab then GREATER else EQUAL
            end) arr
          val kept = Array.tabulate (maxK, fn i => Array.sub (arr, i))
          val () = sortAscWithValsReal (kept, maxK)
        in
          Array.foldr (op ::) [] kept
        end
    end

  fun selectTopKByMagCpx (items : (int * real * real) list, maxK : int) : (int * real * real) list =
    let
      val len = List.length items
    in
      if len <= maxK then items
      else
        let
          val arr = Array.fromList items
          val () = ArraySort.sort (fn ((_, ar, ai), (_, br, bi)) =>
            let
              val aa = cAbs (ar, ai)
              val ab = cAbs (br, bi)
            in
              if aa > ab then LESS else if aa < ab then GREATER else EQUAL
            end) arr
          val kept = Array.tabulate (maxK, fn i => Array.sub (arr, i))
          val () =
            if maxK > 1 then
              ArraySort.sortSlice (fn ((c1, _, _), (c2, _, _)) => Int.compare (c1, c2)) (kept, 0, maxK)
            else ()
        in
          Array.foldr (op ::) [] kept
        end
    end

  fun buildIct (dt : 'a D.dtype, dropTol : real, fillFactor : real, diagShift : real, ncsr : num_csr) : 'a LO.t =
    let
      val () =
        if not (Real.isFinite dropTol) orelse dropTol < 0.0 then
          E.fail (E.InvalidOption, ("PrecondIct: dropTol must be finite and >= 0, got " ^ Real.toString dropTol))
        else if not (Real.isFinite fillFactor) orelse fillFactor < 1.0 then
          E.fail (E.InvalidOption, ("PrecondIct: fillFactor must be finite and >= 1.0, got " ^ Real.toString fillFactor))
        else if not (Real.isFinite diagShift) orelse diagShift < 0.0 then
          E.fail (E.InvalidOption, ("PrecondIct: diagShift must be finite and >= 0, got " ^ Real.toString diagShift))
        else ()
    in
      case ncsr of
        CsrReal {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (aLowRp, aLowCi, aLowV, diagA) = extractLowerCsrReal (n, rp, ci, vals)
            in
              (* Clean Crout ICT using explicit colLists *)
              let
                fun runIct (shift : real) =
                  let
                    val lRows = Array.array (n, [] : (int * real) list)
                    val lCols = Array.array (n, [] : (int * real) list)
                    val lDiag = RealArray.array (n, 0.0)
                    val work = RealArray.array (n, 0.0)
                    val mark = Array.array (n, ~1)
                    val heapArr = Array.array (Int.max (n + 1, 16), 0)
                    val heapSz = ref 0
                    fun heapPush x =
                      let
                        val idx = !heapSz
                        val () = heapSz := idx + 1
                        fun siftUp pos =
                          if pos <= 0 then Array.update (heapArr, 0, x)
                          else
                            let
                              val par = (pos - 1) div 2
                              val pv = Array.sub (heapArr, par)
                            in
                              if pv > x then (Array.update (heapArr, pos, pv); siftUp par)
                              else Array.update (heapArr, pos, x)
                            end
                      in siftUp idx end
                    fun heapPop () =
                      let
                        val res = Array.sub (heapArr, 0)
                        val sz = !heapSz - 1
                        val () = heapSz := sz
                      in
                        if sz > 0 then
                          let
                            val last = Array.sub (heapArr, sz)
                            fun siftDown pos =
                              let
                                val l = 2 * pos + 1
                                val r = l + 1
                              in
                                if l >= sz then Array.update (heapArr, pos, last)
                                else
                                  let
                                    val best =
                                      if r < sz andalso Array.sub (heapArr, r) < Array.sub (heapArr, l)
                                      then r else l
                                    val bv = Array.sub (heapArr, best)
                                  in
                                    if bv < last then (Array.update (heapArr, pos, bv); siftDown best)
                                    else Array.update (heapArr, pos, last)
                                  end
                              end
                          in siftDown 0 end
                        else ();
                        res
                      end
                    fun touchAndPush (c, i) =
                      if Array.sub (mark, c) <> i then
                        (Array.update (mark, c, i);
                         RealArray.update (work, c, 0.0);
                         heapPush c)
                      else ()

                    fun rowLoop i =
                      if i >= n then true
                      else
                        let
                          val () = heapSz := 0
                          val s = Vector.sub (aLowRp, i)
                          val e = Vector.sub (aLowRp, i + 1)
                          val rawMax = fillFactor * Real.fromInt (Int.max (1, e - s))
                          val maxKeep = if rawMax >= Real.fromInt i then i else Real.ceil rawMax
                          fun loadA (k, normSq) =
                            if k >= e then Math.sqrt (normSq + RealVector.sub (diagA, i) * RealVector.sub (diagA, i))
                            else
                              let
                                val c = Vector.sub (aLowCi, k)
                                val v = RealVector.sub (aLowV, k)
                              in
                                touchAndPush (c, i);
                                RealArray.update (work, c, v);
                                loadA (k + 1, normSq + v * v)
                              end
                          val rowNorm = loadA (s, 0.0)
                          val thresh = dropTol * rowNorm
                          val candRev = ref ([] : (int * real) list)

                          fun drainHeap () =
                            if !heapSz = 0 then ()
                            else
                              let
                                val j = heapPop ()
                                val ljj = RealArray.sub (work, j) / RealArray.sub (lDiag, j)
                              in
                                if Real.abs ljj > thresh then
                                  (candRev := (j, ljj) :: !candRev;
                                   List.app (fn (r, lrj) =>
                                     if r < i then
                                       (touchAndPush (r, i);
                                        RealArray.update (work, r, RealArray.sub (work, r) - ljj * lrj))
                                     else ()) (Array.sub (lCols, j));
                                   drainHeap ())
                                else drainHeap ()
                              end
                          val () = drainHeap ()
                          val kept = selectTopKByMag (List.rev (!candRev), maxKeep)
                          val () = Array.update (lRows, i, kept)
                          val () = List.app (fn (j, lij) =>
                            Array.update (lCols, j, (i, lij) :: Array.sub (lCols, j))) kept
                          val sumSq = List.foldl (fn ((_, v), acc) => acc + v * v) 0.0 kept
                          val aii = RealVector.sub (diagA, i)
                          val d = aii + shift * Real.max (1.0, Real.abs aii) - sumSq
                        in
                          if not (Real.isFinite d) orelse d <= 1.0e~15 then false
                          else (RealArray.update (lDiag, i, Math.sqrt d); rowLoop (i + 1))
                        end
                  in
                    if rowLoop 0 then SOME (lRows, lDiag) else NONE
                  end

                fun loopShift (attempt, shift) =
                  case runIct shift of
                    SOME res => res
                  | NONE =>
                      if attempt >= 24 then
                        E.fail (E.Breakdown, "SparsePrecond ICT: failed to find positive-definite diagonal shift")
                      else loopShift (attempt + 1, if Real.== (shift, 0.0) then 1.0e~4 else shift * 2.0)

                val (lRows, lDiag) = loopShift (0, diagShift)
                val lRp = Array.array (n + 1, 0)
                val totalNnz = Array.foldl (fn (xs, acc) => acc + List.length xs) 0 lRows
                val lCi = Array.array (totalNnz, 0)
                val lVal = RealArray.array (totalNnz, 0.0)
                fun flatten (i, pos) =
                  if i >= n then Array.update (lRp, n, pos)
                  else
                    let
                      val () = Array.update (lRp, i, pos)
                      fun put ([], p) = p
                        | put ((c, v) :: rest, p) =
                            (Array.update (lCi, p, c);
                             RealArray.update (lVal, p, v);
                             put (rest, p + 1))
                      val p' = put (Array.sub (lRows, i), pos)
                    in
                      flatten (i + 1, p')
                    end
                val () = flatten (0, 0)
                val lRpV = Array.vector lRp
                val lCiV = Array.vector lCi
                val lValV = RealArray.vector lVal
                val lDiagV = RealArray.vector lDiag
                fun apply rv = solveLowerSymReal (n, lRpV, lCiV, lValV, lDiagV, rv)
              in
                mkOpFromRealFns (dt, n, apply, apply)
              end
            end
      | CsrCpx {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (aLowRp, aLowCi, aLowV, diagA) = extractLowerCsrCpx (n, rp, ci, vals)

              fun runIct (shift : real) =
                let
                  val lRows = Array.array (n, [] : (int * real * real) list)
                  val lCols = Array.array (n, [] : (int * real * real) list)
                  val lDiag = RealArray.array (n, 0.0)
                  val workR = RealArray.array (n, 0.0)
                  val workI = RealArray.array (n, 0.0)
                  val mark = Array.array (n, ~1)
                  val heapArr = Array.array (Int.max (n + 1, 16), 0)
                  val heapSz = ref 0
                  fun heapPush x =
                    let
                      val idx = !heapSz
                      val () = heapSz := idx + 1
                      fun siftUp pos =
                        if pos <= 0 then Array.update (heapArr, 0, x)
                        else
                          let
                            val par = (pos - 1) div 2
                            val pv = Array.sub (heapArr, par)
                          in
                            if pv > x then (Array.update (heapArr, pos, pv); siftUp par)
                            else Array.update (heapArr, pos, x)
                          end
                    in siftUp idx end
                  fun heapPop () =
                    let
                      val res = Array.sub (heapArr, 0)
                      val sz = !heapSz - 1
                      val () = heapSz := sz
                    in
                      if sz > 0 then
                        let
                          val last = Array.sub (heapArr, sz)
                          fun siftDown pos =
                            let
                              val l = 2 * pos + 1
                              val r = l + 1
                            in
                              if l >= sz then Array.update (heapArr, pos, last)
                              else
                                let
                                  val best =
                                    if r < sz andalso Array.sub (heapArr, r) < Array.sub (heapArr, l)
                                    then r else l
                                  val bv = Array.sub (heapArr, best)
                                in
                                  if bv < last then (Array.update (heapArr, pos, bv); siftDown best)
                                  else Array.update (heapArr, pos, last)
                                end
                            end
                        in siftDown 0 end
                      else ();
                      res
                    end
                  fun touchAndPush (c, i) =
                    if Array.sub (mark, c) <> i then
                      (Array.update (mark, c, i);
                       RealArray.update (workR, c, 0.0);
                       RealArray.update (workI, c, 0.0);
                       heapPush c)
                    else ()

                  fun rowLoop i =
                    if i >= n then true
                    else
                      let
                        val () = heapSz := 0
                        val s = Vector.sub (aLowRp, i)
                        val e = Vector.sub (aLowRp, i + 1)
                        val rawMax = fillFactor * Real.fromInt (Int.max (1, e - s))
                        val maxKeep = if rawMax >= Real.fromInt i then i else Real.ceil rawMax
                        fun loadA (k, normSq) =
                          if k >= e then Math.sqrt (normSq + RealVector.sub (diagA, i) * RealVector.sub (diagA, i))
                          else
                            let
                              val c = Vector.sub (aLowCi, k)
                              val vr = RealVector.sub (aLowV, 2 * k)
                              val vi = RealVector.sub (aLowV, 2 * k + 1)
                            in
                              touchAndPush (c, i);
                              RealArray.update (workR, c, vr);
                              RealArray.update (workI, c, vi);
                              loadA (k + 1, normSq + vr * vr + vi * vi)
                            end
                        val rowNorm = loadA (s, 0.0)
                        val thresh = dropTol * rowNorm
                        val candRev = ref ([] : (int * real * real) list)

                        fun drainHeap () =
                          if !heapSz = 0 then ()
                          else
                            let
                              val j = heapPop ()
                              val dj = RealArray.sub (lDiag, j)
                              val ljjR = RealArray.sub (workR, j) / dj
                              val ljjI = RealArray.sub (workI, j) / dj
                            in
                              if cAbs (ljjR, ljjI) > thresh then
                                (candRev := (j, ljjR, ljjI) :: !candRev;
                                 List.app (fn (r, lrjR, lrjI) =>
                                   if r < i then
                                     let
                                       (* L_{i, r} -= L_{i, j} * conj(L_{r, j}) *)
                                       val cr = lrjR
                                       val ci = ~lrjI
                                       val pr = ljjR * cr - ljjI * ci
                                       val pi = ljjR * ci + ljjI * cr
                                     in
                                       touchAndPush (r, i);
                                       RealArray.update (workR, r, RealArray.sub (workR, r) - pr);
                                       RealArray.update (workI, r, RealArray.sub (workI, r) - pi)
                                     end
                                   else ()) (Array.sub (lCols, j));
                                 drainHeap ())
                              else drainHeap ()
                            end
                        val () = drainHeap ()
                        val kept = selectTopKByMagCpx (List.rev (!candRev), maxKeep)
                        val () = Array.update (lRows, i, kept)
                        val () = List.app (fn (j, lijR, lijI) =>
                          Array.update (lCols, j, (i, lijR, lijI) :: Array.sub (lCols, j))) kept
                        val sumSq = List.foldl (fn ((_, vr, vi), acc) => acc + vr * vr + vi * vi) 0.0 kept
                        val aii = RealVector.sub (diagA, i)
                        val d = aii + shift * Real.max (1.0, Real.abs aii) - sumSq
                      in
                        if not (Real.isFinite d) orelse d <= 1.0e~15 then false
                        else (RealArray.update (lDiag, i, Math.sqrt d); rowLoop (i + 1))
                      end
                in
                  if rowLoop 0 then SOME (lRows, lDiag) else NONE
                end

              fun loopShift (attempt, shift) =
                case runIct shift of
                  SOME res => res
                | NONE =>
                    if attempt >= 24 then
                      E.fail (E.Breakdown, "SparsePrecond ICT: failed to find positive-definite diagonal shift")
                    else loopShift (attempt + 1, if Real.== (shift, 0.0) then 1.0e~4 else shift * 2.0)

              val (lRows, lDiag) = loopShift (0, diagShift)
              val lRp = Array.array (n + 1, 0)
              val totalNnz = Array.foldl (fn (xs, acc) => acc + List.length xs) 0 lRows
              val lCi = Array.array (totalNnz, 0)
              val lVal = RealArray.array (2 * totalNnz, 0.0)
              fun flatten (i, pos) =
                if i >= n then Array.update (lRp, n, pos)
                else
                  let
                    val () = Array.update (lRp, i, pos)
                    fun put ([], p) = p
                      | put ((c, vr, vi) :: rest, p) =
                          (Array.update (lCi, p, c);
                           RealArray.update (lVal, 2 * p, vr);
                           RealArray.update (lVal, 2 * p + 1, vi);
                           put (rest, p + 1))
                    val p' = put (Array.sub (lRows, i), pos)
                  in
                    flatten (i + 1, p')
                  end
              val () = flatten (0, 0)
              val lRpV = Array.vector lRp
              val lCiV = Array.vector lCi
              val lValV = RealArray.vector lVal
              val lDiagV = RealArray.vector lDiag
              fun apply rv = solveLowerSymCpx (n, lRpV, lCiV, lValV, lDiagV, rv)
            in
              mkOpFromCpxFns (dt, n, apply, apply)
            end
    end

  (* ---- Incomplete LU: ILU(0), ILU(k), ILUT, ILUTP ---- *)

  fun solveLuCsrReal (n : int, lRp : int vector, lCi : int vector, lVal : RealVector.vector,
                      uRp : int vector, uCi : int vector, uVal : RealVector.vector,
                      uDiag : RealVector.vector, colPerm : int vector option,
                      isT : bool, rv : RealVector.vector) : RealVector.vector =
    if not isT then
      let
        val y = RealArray.array (n, 0.0)
        fun fwd i =
          if i >= n then ()
          else
            let
              val s = Vector.sub (lRp, i)
              val e = Vector.sub (lRp, i + 1)
              fun sumL (k, acc) =
                if k >= e then acc
                else sumL (k + 1, acc + RealVector.sub (lVal, k) * RealArray.sub (y, Vector.sub (lCi, k)))
            in
              RealArray.update (y, i, RealVector.sub (rv, i) - sumL (s, 0.0));
              fwd (i + 1)
            end
        val () = fwd 0
        fun bwd i =
          if i < 0 then ()
          else
            let
              val s = Vector.sub (uRp, i)
              val e = Vector.sub (uRp, i + 1)
              fun sumU (k, acc) =
                if k >= e then acc
                else sumU (k + 1, acc + RealVector.sub (uVal, k) * RealArray.sub (y, Vector.sub (uCi, k)))
            in
              RealArray.update (y, i, (RealArray.sub (y, i) - sumU (s, 0.0)) / RealVector.sub (uDiag, i));
              bwd (i - 1)
            end
        val () = bwd (n - 1)
      in
        case colPerm of
          NONE => RealArray.vector y
        | SOME q =>
            let
              val out = RealArray.array (n, 0.0)
              fun perm i =
                if i >= n then ()
                else (RealArray.update (out, Vector.sub (q, i), RealArray.sub (y, i)); perm (i + 1))
              val () = perm 0
            in
              RealArray.vector out
            end
      end
    else
      let
        (* Solve Q^T U^T L^T x = b -> U^T z = Q b, L^T x = z *)
        val y = RealArray.array (n, 0.0)
        val () =
          case colPerm of
            NONE => RealArray.copyVec {src = rv, dst = y, di = 0}
          | SOME q =>
              let
                fun perm i =
                  if i >= n then ()
                  else (RealArray.update (y, i, RealVector.sub (rv, Vector.sub (q, i))); perm (i + 1))
              in
                perm 0
              end
        fun fwdUT i =
          if i >= n then ()
          else
            let
              val zi = RealArray.sub (y, i) / RealVector.sub (uDiag, i)
              val () = RealArray.update (y, i, zi)
              val s = Vector.sub (uRp, i)
              val e = Vector.sub (uRp, i + 1)
              fun upd k =
                if k >= e then ()
                else
                  let val c = Vector.sub (uCi, k)
                  in
                    RealArray.update (y, c, RealArray.sub (y, c) - RealVector.sub (uVal, k) * zi);
                    upd (k + 1)
                  end
            in
              upd s;
              fwdUT (i + 1)
            end
        val () = fwdUT 0
        fun bwdLT i =
          if i < 0 then ()
          else
            let
              val xi = RealArray.sub (y, i)
              val s = Vector.sub (lRp, i)
              val e = Vector.sub (lRp, i + 1)
              fun upd k =
                if k >= e then ()
                else
                  let val c = Vector.sub (lCi, k)
                  in
                    RealArray.update (y, c, RealArray.sub (y, c) - RealVector.sub (lVal, k) * xi);
                    upd (k + 1)
                  end
            in
              upd s;
              bwdLT (i - 1)
            end
        val () = bwdLT (n - 1)
      in
        RealArray.vector y
      end

  fun solveLuCsrCpx (n : int, lRp : int vector, lCi : int vector, lVal : RealVector.vector,
                     uRp : int vector, uCi : int vector, uVal : RealVector.vector,
                     uDiag : RealVector.vector, colPerm : int vector option,
                     isH : bool, rv : RealVector.vector) : RealVector.vector =
    if not isH then
      let
        val y = RealArray.array (2 * n, 0.0)
        fun fwd i =
          if i >= n then ()
          else
            let
              val s = Vector.sub (lRp, i)
              val e = Vector.sub (lRp, i + 1)
              fun sumL (k, ar, ai) =
                if k >= e then (ar, ai)
                else
                  let
                    val c = Vector.sub (lCi, k)
                    val lr = RealVector.sub (lVal, 2 * k)
                    val li = RealVector.sub (lVal, 2 * k + 1)
                    val yr = RealArray.sub (y, 2 * c)
                    val yi = RealArray.sub (y, 2 * c + 1)
                  in
                    sumL (k + 1, ar + lr * yr - li * yi, ai + lr * yi + li * yr)
                  end
              val (sr, si) = sumL (s, 0.0, 0.0)
            in
              RealArray.update (y, 2 * i, RealVector.sub (rv, 2 * i) - sr);
              RealArray.update (y, 2 * i + 1, RealVector.sub (rv, 2 * i + 1) - si);
              fwd (i + 1)
            end
        val () = fwd 0
        fun bwd i =
          if i < 0 then ()
          else
            let
              val s = Vector.sub (uRp, i)
              val e = Vector.sub (uRp, i + 1)
              fun sumU (k, ar, ai) =
                if k >= e then (ar, ai)
                else
                  let
                    val c = Vector.sub (uCi, k)
                    val ur = RealVector.sub (uVal, 2 * k)
                    val ui = RealVector.sub (uVal, 2 * k + 1)
                    val yr = RealArray.sub (y, 2 * c)
                    val yi = RealArray.sub (y, 2 * c + 1)
                  in
                    sumU (k + 1, ar + ur * yr - ui * yi, ai + ur * yi + ui * yr)
                  end
              val (sr, si) = sumU (s, 0.0, 0.0)
              val (qr, qi) = cDiv (RealArray.sub (y, 2 * i) - sr,
                                   RealArray.sub (y, 2 * i + 1) - si,
                                   RealVector.sub (uDiag, 2 * i),
                                   RealVector.sub (uDiag, 2 * i + 1))
            in
              RealArray.update (y, 2 * i, qr);
              RealArray.update (y, 2 * i + 1, qi);
              bwd (i - 1)
            end
        val () = bwd (n - 1)
      in
        case colPerm of
          NONE => RealArray.vector y
        | SOME q =>
            let
              val out = RealArray.array (2 * n, 0.0)
              fun perm i =
                if i >= n then ()
                else
                  let val qi = Vector.sub (q, i)
                  in
                    RealArray.update (out, 2 * qi, RealArray.sub (y, 2 * i));
                    RealArray.update (out, 2 * qi + 1, RealArray.sub (y, 2 * i + 1));
                    perm (i + 1)
                  end
              val () = perm 0
            in
              RealArray.vector out
            end
      end
    else
      let
        val y = RealArray.array (2 * n, 0.0)
        val () =
          case colPerm of
            NONE => RealArray.copyVec {src = rv, dst = y, di = 0}
          | SOME q =>
              let
                fun perm i =
                  if i >= n then ()
                  else
                    let val qi = Vector.sub (q, i)
                    in
                      RealArray.update (y, 2 * i, RealVector.sub (rv, 2 * qi));
                      RealArray.update (y, 2 * i + 1, RealVector.sub (rv, 2 * qi + 1));
                      perm (i + 1)
                    end
              in
                perm 0
              end
        fun fwdUH i =
          if i >= n then ()
          else
            let
              val (zr, zi) = cDiv (RealArray.sub (y, 2 * i), RealArray.sub (y, 2 * i + 1),
                                   RealVector.sub (uDiag, 2 * i), ~(RealVector.sub (uDiag, 2 * i + 1)))
              val () = RealArray.update (y, 2 * i, zr)
              val () = RealArray.update (y, 2 * i + 1, zi)
              val s = Vector.sub (uRp, i)
              val e = Vector.sub (uRp, i + 1)
              fun upd k =
                if k >= e then ()
                else
                  let
                    val c = Vector.sub (uCi, k)
                    val ur = RealVector.sub (uVal, 2 * k)
                    val ui = ~(RealVector.sub (uVal, 2 * k + 1))
                  in
                    RealArray.update (y, 2 * c, RealArray.sub (y, 2 * c) - (ur * zr - ui * zi));
                    RealArray.update (y, 2 * c + 1, RealArray.sub (y, 2 * c + 1) - (ur * zi + ui * zr));
                    upd (k + 1)
                  end
            in
              upd s;
              fwdUH (i + 1)
            end
        val () = fwdUH 0
        fun bwdLH i =
          if i < 0 then ()
          else
            let
              val xr = RealArray.sub (y, 2 * i)
              val xi = RealArray.sub (y, 2 * i + 1)
              val s = Vector.sub (lRp, i)
              val e = Vector.sub (lRp, i + 1)
              fun upd k =
                if k >= e then ()
                else
                  let
                    val c = Vector.sub (lCi, k)
                    val lr = RealVector.sub (lVal, 2 * k)
                    val li = ~(RealVector.sub (lVal, 2 * k + 1))
                  in
                    RealArray.update (y, 2 * c, RealArray.sub (y, 2 * c) - (lr * xr - li * xi));
                    RealArray.update (y, 2 * c + 1, RealArray.sub (y, 2 * c + 1) - (lr * xi + li * xr));
                    upd (k + 1)
                  end
            in
              upd s;
              bwdLH (i - 1)
            end
        val () = bwdLH (n - 1)
      in
        RealArray.vector y
      end

  fun factorPatternIluReal (n : int, lRp : int vector, lCi : int vector, lValInit : RealVector.vector,
                            uRp : int vector, uCi : int vector, uValInit : RealVector.vector,
                            uDiagInit : RealVector.vector) =
    let
      val lVal = RealArray.array (RealVector.length lValInit, 0.0)
      val uVal = RealArray.array (RealVector.length uValInit, 0.0)
      val uDiag = RealArray.array (n, 1.0)
      val () = RealArray.copyVec {src = lValInit, dst = lVal, di = 0}
      val () = RealArray.copyVec {src = uValInit, dst = uVal, di = 0}
      val () = RealArray.copyVec {src = uDiagInit, dst = uDiag, di = 0}
      val rowPos = Array.array (n, ~1) (* maps col -> index in row i (in lVal if < i, uVal if > i, ~2 if = i) *)

      fun rowLoop i =
        if i >= n then ()
        else
          let
            val ls = Vector.sub (lRp, i)
            val le = Vector.sub (lRp, i + 1)
            val us = Vector.sub (uRp, i)
            val ue = Vector.sub (uRp, i + 1)
            fun markL p =
              if p >= le then ()
              else (Array.update (rowPos, Vector.sub (lCi, p), p); markL (p + 1))
            fun markU p =
              if p >= ue then ()
              else (Array.update (rowPos, Vector.sub (uCi, p), p); markU (p + 1))
            val () = markL ls
            val () = markU us
            val () = Array.update (rowPos, i, ~2)

            fun elimL p =
              if p >= le then ()
              else
                let
                  val k = Vector.sub (lCi, p)
                  val dk = RealArray.sub (uDiag, k)
                  val lik = RealArray.sub (lVal, p) / dk
                  val () = RealArray.update (lVal, p, lik)
                  val uks = Vector.sub (uRp, k)
                  val uke = Vector.sub (uRp, k + 1)
                  fun updU q =
                    if q >= uke then ()
                    else
                      let
                        val j = Vector.sub (uCi, q)
                        val pos = Array.sub (rowPos, j)
                      in
                        if pos <> ~1 then
                          let val delta = lik * RealArray.sub (uVal, q)
                          in
                            if j < i then RealArray.update (lVal, pos, RealArray.sub (lVal, pos) - delta)
                            else if j = i then RealArray.update (uDiag, i, RealArray.sub (uDiag, i) - delta)
                            else RealArray.update (uVal, pos, RealArray.sub (uVal, pos) - delta)
                          end
                        else ();
                        updU (q + 1)
                      end
                in
                  updU uks;
                  elimL (p + 1)
                end
            val () = elimL ls
            val di = RealArray.sub (uDiag, i)
            val () =
              if Real.abs di <= 1.0e~15 then
                RealArray.update (uDiag, i, if di < 0.0 then ~1.0e~12 else 1.0e~12)
              else ()
            fun unmarkL p =
              if p >= le then ()
              else (Array.update (rowPos, Vector.sub (lCi, p), ~1); unmarkL (p + 1))
            fun unmarkU p =
              if p >= ue then ()
              else (Array.update (rowPos, Vector.sub (uCi, p), ~1); unmarkU (p + 1))
          in
            unmarkL ls;
            unmarkU us;
            Array.update (rowPos, i, ~1);
            rowLoop (i + 1)
          end
      val () = rowLoop 0
    in
      (RealArray.vector lVal, RealArray.vector uVal, RealArray.vector uDiag)
    end

  fun factorPatternIluCpx (n : int, lRp : int vector, lCi : int vector, lValInit : RealVector.vector,
                           uRp : int vector, uCi : int vector, uValInit : RealVector.vector,
                           uDiagInit : RealVector.vector) =
    let
      val lVal = RealArray.array (RealVector.length lValInit, 0.0)
      val uVal = RealArray.array (RealVector.length uValInit, 0.0)
      val uDiag = RealArray.array (2 * n, 0.0)
      val () = RealArray.copyVec {src = lValInit, dst = lVal, di = 0}
      val () = RealArray.copyVec {src = uValInit, dst = uVal, di = 0}
      val () = RealArray.copyVec {src = uDiagInit, dst = uDiag, di = 0}
      val rowPos = Array.array (n, ~1)

      fun rowLoop i =
        if i >= n then ()
        else
          let
            val ls = Vector.sub (lRp, i)
            val le = Vector.sub (lRp, i + 1)
            val us = Vector.sub (uRp, i)
            val ue = Vector.sub (uRp, i + 1)
            fun markL p =
              if p >= le then ()
              else (Array.update (rowPos, Vector.sub (lCi, p), p); markL (p + 1))
            fun markU p =
              if p >= ue then ()
              else (Array.update (rowPos, Vector.sub (uCi, p), p); markU (p + 1))
            val () = markL ls
            val () = markU us
            val () = Array.update (rowPos, i, ~2)

            fun elimL p =
              if p >= le then ()
              else
                let
                  val k = Vector.sub (lCi, p)
                  val dkr = RealArray.sub (uDiag, 2 * k)
                  val dki = RealArray.sub (uDiag, 2 * k + 1)
                  val (likR, likI) = cDiv (RealArray.sub (lVal, 2 * p), RealArray.sub (lVal, 2 * p + 1), dkr, dki)
                  val () = RealArray.update (lVal, 2 * p, likR)
                  val () = RealArray.update (lVal, 2 * p + 1, likI)
                  val uks = Vector.sub (uRp, k)
                  val uke = Vector.sub (uRp, k + 1)
                  fun updU q =
                    if q >= uke then ()
                    else
                      let
                        val j = Vector.sub (uCi, q)
                        val pos = Array.sub (rowPos, j)
                      in
                        if pos <> ~1 then
                          let
                            val ukr = RealArray.sub (uVal, 2 * q)
                            val uki = RealArray.sub (uVal, 2 * q + 1)
                            val dr = likR * ukr - likI * uki
                            val di = likR * uki + likI * ukr
                          in
                            if j < i then
                              (RealArray.update (lVal, 2 * pos, RealArray.sub (lVal, 2 * pos) - dr);
                               RealArray.update (lVal, 2 * pos + 1, RealArray.sub (lVal, 2 * pos + 1) - di))
                            else if j = i then
                              (RealArray.update (uDiag, 2 * i, RealArray.sub (uDiag, 2 * i) - dr);
                               RealArray.update (uDiag, 2 * i + 1, RealArray.sub (uDiag, 2 * i + 1) - di))
                            else
                              (RealArray.update (uVal, 2 * pos, RealArray.sub (uVal, 2 * pos) - dr);
                               RealArray.update (uVal, 2 * pos + 1, RealArray.sub (uVal, 2 * pos + 1) - di))
                          end
                        else ();
                        updU (q + 1)
                      end
                in
                  updU uks;
                  elimL (p + 1)
                end
            val () = elimL ls
            val dir = RealArray.sub (uDiag, 2 * i)
            val dii = RealArray.sub (uDiag, 2 * i + 1)
            val () =
              if cAbs (dir, dii) <= 1.0e~15 then
                (RealArray.update (uDiag, 2 * i, 1.0e~12);
                 RealArray.update (uDiag, 2 * i + 1, 0.0))
              else ()
            fun unmarkL p =
              if p >= le then ()
              else (Array.update (rowPos, Vector.sub (lCi, p), ~1); unmarkL (p + 1))
            fun unmarkU p =
              if p >= ue then ()
              else (Array.update (rowPos, Vector.sub (uCi, p), ~1); unmarkU (p + 1))
          in
            unmarkL ls;
            unmarkU us;
            Array.update (rowPos, i, ~1);
            rowLoop (i + 1)
          end
      val () = rowLoop 0
    in
      (RealArray.vector lVal, RealArray.vector uVal, RealArray.vector uDiag)
    end

  fun buildIluk (dt : 'a D.dtype, level : int, ncsr : num_csr) : 'a LO.t =
    let
      val () =
        if level < 0 then
          E.fail (E.InvalidOption, ("PrecondIluk: level must be >= 0, got " ^ Int.toString level))
        else ()
      (* Clean symbolic ILU(k) storing (col, lev) in uRowsLevs *)
      fun buildSym (n : int, rp : int vector, ci : int vector) =
        let
          val effLevel = Int.min (level, n)
          val maxFill = #maxFactorNnz L.default
          val totalFill = ref n
          val lCols = Array.array (n, [] : int list)
          val uCols = Array.array (n, [] : (int * int) list)
          val levArr = Array.array (n, effLevel + 1)
          val mark = Array.array (n, ~1)
          val heapArr = Array.array (Int.max (n + 1, 16), 0)
          val heapSz = ref 0
          fun heapPush x =
            let
              val idx = !heapSz
              val () = heapSz := idx + 1
              fun siftUp pos =
                if pos <= 0 then Array.update (heapArr, 0, x)
                else
                  let
                    val par = (pos - 1) div 2
                    val pv = Array.sub (heapArr, par)
                  in
                    if pv > x then (Array.update (heapArr, pos, pv); siftUp par)
                    else Array.update (heapArr, pos, x)
                  end
            in siftUp idx end
          fun heapPop () =
            let
              val res = Array.sub (heapArr, 0)
              val sz = !heapSz - 1
              val () = heapSz := sz
            in
              if sz > 0 then
                let
                  val last = Array.sub (heapArr, sz)
                  fun siftDown pos =
                    let
                      val l = 2 * pos + 1
                      val r = l + 1
                    in
                      if l >= sz then Array.update (heapArr, pos, last)
                      else
                        let
                          val best =
                            if r < sz andalso Array.sub (heapArr, r) < Array.sub (heapArr, l)
                            then r else l
                          val bv = Array.sub (heapArr, best)
                        in
                          if bv < last then (Array.update (heapArr, pos, bv); siftDown best)
                          else Array.update (heapArr, pos, last)
                        end
                    end
                in siftDown 0 end
              else ();
              res
            end
          fun rowLoop i =
            if i >= n then ()
            else
              let
                val () = heapSz := 0
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                val touchedU = ref ([] : int list)
                val keptL = ref ([] : int list)
                fun addInit p =
                  if p >= e then ()
                  else
                    let val c = Vector.sub (ci, p)
                    in
                      if Array.sub (mark, c) <> i then
                        (Array.update (mark, c, i);
                         Array.update (levArr, c, 0);
                         if c < i then heapPush c
                         else if c > i then touchedU := c :: !touchedU
                         else ())
                      else Array.update (levArr, c, 0);
                      addInit (p + 1)
                    end
                val () = addInit s
                fun drain () =
                  if !heapSz = 0 then ()
                  else
                    let
                      val k = heapPop ()
                      val likLev = Array.sub (levArr, k)
                    in
                      if likLev <= effLevel then
                        (keptL := k :: !keptL;
                         List.app (fn (j, lkj) =>
                           let val cand = likLev + lkj + 1
                           in
                             if cand <= effLevel then
                               if Array.sub (mark, j) <> i then
                                 (Array.update (mark, j, i);
                                  Array.update (levArr, j, cand);
                                  if j < i then heapPush j
                                  else if j > i then touchedU := j :: !touchedU
                                  else ())
                               else if cand < Array.sub (levArr, j) then
                                 Array.update (levArr, j, cand)
                               else ()
                             else ()
                           end) (Array.sub (uCols, k));
                         drain ())
                      else drain ()
                    end
                val () = drain ()
                val uList = List.map (fn c => (c, Array.sub (levArr, c))) (!touchedU)
                val uArr = Array.fromList uList
                val () = ArraySort.sort (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) uArr
                val lRow = List.rev (!keptL)
                val uRow = Array.foldr (op ::) [] uArr
                val () = totalFill := !totalFill + List.length lRow + List.length uRow
                val () =
                  if !totalFill > maxFill then
                    E.fail (E.FillLimitExceeded,
                      ("SparsePrecond ILU(k): fill-in exceeded maxFactorNnz " ^ Int.toString maxFill))
                  else ()
                val () = Array.update (lCols, i, lRow)
                val () = Array.update (uCols, i, uRow)
              in
                rowLoop (i + 1)
              end
          val () = rowLoop 0
        in
          (lCols, uCols)
        end
    in
      case ncsr of
        CsrReal {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (lCols, uCols) = buildSym (n, rp, ci)
              val lRp = Array.array (n + 1, 0)
              val uRp = Array.array (n + 1, 0)
              val lNnz = Array.foldl (fn (xs, a) => a + List.length xs) 0 lCols
              val uNnz = Array.foldl (fn (xs, a) => a + List.length xs) 0 uCols
              val lCi = Array.array (lNnz, 0)
              val lValInit = RealArray.array (lNnz, 0.0)
              val uCi = Array.array (uNnz, 0)
              val uValInit = RealArray.array (uNnz, 0.0)
              val uDiagInit = RealArray.array (n, 0.0)
              val work = RealArray.array (n, 0.0)
              val mark = Array.array (n, ~1)
              fun fillRow (i, lp, up) =
                if i >= n then (Array.update (lRp, n, lp); Array.update (uRp, n, up))
                else
                  let
                    val () = Array.update (lRp, i, lp)
                    val () = Array.update (uRp, i, up)
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun loadA k =
                      if k >= e then ()
                      else
                        let val c = Vector.sub (ci, k)
                        in Array.update (mark, c, i); RealArray.update (work, c, RealVector.sub (vals, k)); loadA (k + 1) end
                    val () = loadA s
                    val () =
                      if Array.sub (mark, i) = i then RealArray.update (uDiagInit, i, RealArray.sub (work, i))
                      else ()
                    fun putL ([], p) = p
                      | putL (c :: rest, p) =
                          (Array.update (lCi, p, c);
                           RealArray.update (lValInit, p, if Array.sub (mark, c) = i then RealArray.sub (work, c) else 0.0);
                           putL (rest, p + 1))
                    fun putU ([], p) = p
                      | putU ((c, _) :: rest, p) =
                          (Array.update (uCi, p, c);
                           RealArray.update (uValInit, p, if Array.sub (mark, c) = i then RealArray.sub (work, c) else 0.0);
                           putU (rest, p + 1))
                    val lp' = putL (Array.sub (lCols, i), lp)
                    val up' = putU (Array.sub (uCols, i), up)
                  in
                    fillRow (i + 1, lp', up')
                  end
              val () = fillRow (0, 0, 0)
              val lRpV = Array.vector lRp
              val lCiV = Array.vector lCi
              val uRpV = Array.vector uRp
              val uCiV = Array.vector uCi
              val (lValV, uValV, uDiagV) =
                factorPatternIluReal (n, lRpV, lCiV, RealArray.vector lValInit,
                                      uRpV, uCiV, RealArray.vector uValInit, RealArray.vector uDiagInit)
              fun apply isT rv = solveLuCsrReal (n, lRpV, lCiV, lValV, uRpV, uCiV, uValV, uDiagV, NONE, isT, rv)
            in
              mkOpFromRealFns (dt, n, apply false, apply true)
            end
      | CsrCpx {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val (lCols, uCols) = buildSym (n, rp, ci)
              val lRp = Array.array (n + 1, 0)
              val uRp = Array.array (n + 1, 0)
              val lNnz = Array.foldl (fn (xs, a) => a + List.length xs) 0 lCols
              val uNnz = Array.foldl (fn (xs, a) => a + List.length xs) 0 uCols
              val lCi = Array.array (lNnz, 0)
              val lValInit = RealArray.array (2 * lNnz, 0.0)
              val uCi = Array.array (uNnz, 0)
              val uValInit = RealArray.array (2 * uNnz, 0.0)
              val uDiagInit = RealArray.array (2 * n, 0.0)
              val workR = RealArray.array (n, 0.0)
              val workI = RealArray.array (n, 0.0)
              val mark = Array.array (n, ~1)
              fun fillRow (i, lp, up) =
                if i >= n then (Array.update (lRp, n, lp); Array.update (uRp, n, up))
                else
                  let
                    val () = Array.update (lRp, i, lp)
                    val () = Array.update (uRp, i, up)
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun loadA k =
                      if k >= e then ()
                      else
                        let val c = Vector.sub (ci, k)
                        in
                          Array.update (mark, c, i);
                          RealArray.update (workR, c, RealVector.sub (vals, 2 * k));
                          RealArray.update (workI, c, RealVector.sub (vals, 2 * k + 1));
                          loadA (k + 1)
                        end
                    val () = loadA s
                    val () =
                      if Array.sub (mark, i) = i then
                        (RealArray.update (uDiagInit, 2 * i, RealArray.sub (workR, i));
                         RealArray.update (uDiagInit, 2 * i + 1, RealArray.sub (workI, i)))
                      else ()
                    fun putL ([], p) = p
                      | putL (c :: rest, p) =
                          (Array.update (lCi, p, c);
                           if Array.sub (mark, c) = i then
                             (RealArray.update (lValInit, 2 * p, RealArray.sub (workR, c));
                              RealArray.update (lValInit, 2 * p + 1, RealArray.sub (workI, c)))
                           else ();
                           putL (rest, p + 1))
                    fun putU ([], p) = p
                      | putU ((c, _) :: rest, p) =
                          (Array.update (uCi, p, c);
                           if Array.sub (mark, c) = i then
                             (RealArray.update (uValInit, 2 * p, RealArray.sub (workR, c));
                              RealArray.update (uValInit, 2 * p + 1, RealArray.sub (workI, c)))
                           else ();
                           putU (rest, p + 1))
                    val lp' = putL (Array.sub (lCols, i), lp)
                    val up' = putU (Array.sub (uCols, i), up)
                  in
                    fillRow (i + 1, lp', up')
                  end
              val () = fillRow (0, 0, 0)
              val lRpV = Array.vector lRp
              val lCiV = Array.vector lCi
              val uRpV = Array.vector uRp
              val uCiV = Array.vector uCi
              val (lValV, uValV, uDiagV) =
                factorPatternIluCpx (n, lRpV, lCiV, RealArray.vector lValInit,
                                     uRpV, uCiV, RealArray.vector uValInit, RealArray.vector uDiagInit)
              fun apply isH rv = solveLuCsrCpx (n, lRpV, lCiV, lValV, uRpV, uCiV, uValV, uDiagV, NONE, isH, rv)
            in
              mkOpFromCpxFns (dt, n, apply false, apply true)
            end
    end

  fun buildIlutOrIlutp (dt : 'a D.dtype, dropTol : real, fillFactor : real, pivTolOpt : real option, ncsr : num_csr) : 'a LO.t =
    let
      val () =
        if not (Real.isFinite dropTol) orelse dropTol < 0.0 then
          E.fail (E.InvalidOption, ("PrecondIlut/Ilutp: dropTol must be >= 0, got " ^ Real.toString dropTol))
        else if not (Real.isFinite fillFactor) orelse fillFactor < 1.0 then
          E.fail (E.InvalidOption, ("PrecondIlut/Ilutp: fillFactor must be >= 1.0, got " ^ Real.toString fillFactor))
        else
          case pivTolOpt of
            SOME p =>
              if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
                E.fail (E.InvalidOption, ("PrecondIlutp: pivTol must be in [0, 1], got " ^ Real.toString p))
              else ()
          | NONE => ()
      val doPivot = Option.isSome pivTolOpt
      val pivTol = Option.getOpt (pivTolOpt, 0.0)
    in
      case ncsr of
        CsrReal {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val perm2 = Array.tabulate (n, fn i => i)
              val invPerm2 = Array.tabulate (n, fn i => i)
              val lRows2 = Array.array (n, [] : (int * real) list)
              val uRowsOrig2 = Array.array (n, [] : (int * real) list)
              val uDiag2 = RealArray.array (n, 1.0)
              val work2 = RealArray.array (n, 0.0)
              val mark2 = Array.array (n, ~1)
              val heapSz2 = ref 0
              val heapArr2 = Array.array (Int.max (n + 1, 16), 0)
              fun hPush x =
                let
                  val idx = !heapSz2
                  val () = heapSz2 := idx + 1
                  fun su pos =
                    if pos <= 0 then Array.update (heapArr2, 0, x)
                    else
                      let val par = (pos - 1) div 2; val pv = Array.sub (heapArr2, par)
                      in if pv > x then (Array.update (heapArr2, pos, pv); su par)
                         else Array.update (heapArr2, pos, x)
                      end
                in su idx end
              fun hPop () =
                let
                  val res = Array.sub (heapArr2, 0)
                  val sz = !heapSz2 - 1
                  val () = heapSz2 := sz
                in
                  if sz > 0 then
                    let
                      val last = Array.sub (heapArr2, sz)
                      fun sd pos =
                        let val l = 2 * pos + 1; val r = l + 1
                        in
                          if l >= sz then Array.update (heapArr2, pos, last)
                          else
                            let val best = if r < sz andalso Array.sub (heapArr2, r) < Array.sub (heapArr2, l) then r else l
                                val bv = Array.sub (heapArr2, best)
                            in if bv < last then (Array.update (heapArr2, pos, bv); sd best)
                               else Array.update (heapArr2, pos, last)
                            end
                        end
                    in sd 0 end
                  else ();
                  res
                end
              fun rLoop i =
                if i >= n then ()
                else
                  let
                    val () = heapSz2 := 0
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    val rawMax = fillFactor * Real.fromInt (Int.max (1, e - s))
                    val maxKeep = if rawMax >= Real.fromInt n then n else Real.ceil rawMax
                    val uCandOrigRev = ref ([] : int list)
                    fun loadA (k, normSq) =
                      if k >= e then Math.sqrt normSq
                      else
                        let
                          val origC = Vector.sub (ci, k)
                          val v = RealVector.sub (vals, k)
                        in
                          Array.update (mark2, origC, i);
                          RealArray.update (work2, origC, v);
                          let val nc = Array.sub (invPerm2, origC)
                          in
                            if nc < i then hPush nc else uCandOrigRev := origC :: !uCandOrigRev
                          end;
                          loadA (k + 1, normSq + v * v)
                        end
                    val rowNorm = loadA (s, 0.0)
                    val thresh = dropTol * rowNorm
                    val lCandRev = ref ([] : (int * real) list)
                    fun drain () =
                      if !heapSz2 = 0 then ()
                      else
                        let
                          val k = hPop ()
                          val origK = Array.sub (perm2, k)
                          val w = RealArray.sub (work2, origK)
                        in
                          if not (Real.== (w, 0.0)) then
                            let val lik = w / RealArray.sub (uDiag2, k)
                            in
                              if Real.abs lik > thresh then
                                (lCandRev := (k, lik) :: !lCandRev;
                                 List.app (fn (origJ, ukj) =>
                                   let
                                     val delta = lik * ukj
                                     val wasMarked = Array.sub (mark2, origJ) = i
                                     val nj = Array.sub (invPerm2, origJ)
                                   in
                                     if not wasMarked then
                                       (Array.update (mark2, origJ, i);
                                        RealArray.update (work2, origJ, ~delta);
                                        if nj < i then hPush nj
                                        else uCandOrigRev := origJ :: !uCandOrigRev)
                                     else RealArray.update (work2, origJ, RealArray.sub (work2, origJ) - delta)
                                   end) (Array.sub (uRowsOrig2, k)))
                              else ();
                              drain ()
                            end
                          else drain ()
                        end
                    val () = drain ()
                    val keptL = selectTopKByMag (List.rev (!lCandRev), maxKeep)
                    val () = Array.update (lRows2, i, keptL)
                    val diagOrig = Array.sub (perm2, i)
                    val diagVal =
                      if Array.sub (mark2, diagOrig) = i then RealArray.sub (work2, diagOrig) else 0.0
                    val uOff = List.mapPartial (fn origC =>
                      if Array.sub (invPerm2, origC) > i then
                        let val v = RealArray.sub (work2, origC)
                        in if Real.abs v > thresh then SOME (origC, v) else NONE end
                      else NONE) (!uCandOrigRev)
                    val (finalDiag, finalUOrig) =
                      if doPivot then
                        let
                          val (bestOrig, bestAbs, bestVal) =
                            List.foldl (fn ((oc, v), (bo, ba, bv)) =>
                              let val av = Real.abs v
                              in if av > ba then (oc, av, v) else (bo, ba, bv) end)
                              (diagOrig, Real.abs diagVal, diagVal) uOff
                        in
                          if bestOrig <> diagOrig andalso Real.abs diagVal < pivTol * bestAbs then
                            let
                              val j = Array.sub (invPerm2, bestOrig)
                              val () = Array.update (perm2, i, bestOrig)
                              val () = Array.update (perm2, j, diagOrig)
                              val () = Array.update (invPerm2, bestOrig, i)
                              val () = Array.update (invPerm2, diagOrig, j)
                              val uRest = List.mapPartial (fn (oc, v) =>
                                if oc = bestOrig then
                                  if Real.abs diagVal > thresh then SOME (diagOrig, diagVal) else NONE
                                else SOME (oc, v)) uOff
                            in
                              (bestVal, uRest)
                            end
                          else (diagVal, uOff)
                        end
                      else (diagVal, uOff)
                    val keptUOrig = selectTopKByMag (finalUOrig, maxKeep)
                    val () = Array.update (uRowsOrig2, i, keptUOrig)
                    val stabDiag =
                      if Real.abs finalDiag <= 1.0e~15 then
                        if finalDiag < 0.0 then ~1.0e~12 else 1.0e~12
                      else finalDiag
                    val () = RealArray.update (uDiag2, i, stabDiag)
                  in
                    rLoop (i + 1)
                  end
              val () = rLoop 0
              val lRp2 = Array.array (n + 1, 0)
              val uRp2 = Array.array (n + 1, 0)
              val lNnz2 = Array.foldl (fn (xs, a) => a + List.length xs) 0 lRows2
              val uNnz2 = Array.foldl (fn (xs, a) => a + List.length xs) 0 uRowsOrig2
              val lCi2 = Array.array (lNnz2, 0)
              val lVal2 = RealArray.array (lNnz2, 0.0)
              val uCi2 = Array.array (uNnz2, 0)
              val uVal2 = RealArray.array (uNnz2, 0.0)
              fun flat2 (i, lp, up) =
                if i >= n then (Array.update (lRp2, n, lp); Array.update (uRp2, n, up))
                else
                  let
                    val () = Array.update (lRp2, i, lp)
                    val () = Array.update (uRp2, i, up)
                    fun putL ([], p) = p
                      | putL ((c, v) :: rest, p) =
                          (Array.update (lCi2, p, c); RealArray.update (lVal2, p, v); putL (rest, p + 1))
                    val uMapped = List.map (fn (oc, v) => (Array.sub (invPerm2, oc), v)) (Array.sub (uRowsOrig2, i))
                    val uArr = Array.fromList uMapped
                    val () = sortAscWithValsReal (uArr, Array.length uArr)
                    fun putU (idx, p) =
                      if idx >= Array.length uArr then p
                      else
                        let val (c, v) = Array.sub (uArr, idx)
                        in Array.update (uCi2, p, c); RealArray.update (uVal2, p, v); putU (idx + 1, p + 1) end
                  in
                    flat2 (i + 1, putL (Array.sub (lRows2, i), lp), putU (0, up))
                  end
              val () = flat2 (0, 0, 0)
              val colPermOpt = if doPivot then SOME (Array.vector perm2) else NONE
              val lRpV = Array.vector lRp2
              val lCiV = Array.vector lCi2
              val lValV = RealArray.vector lVal2
              val uRpV = Array.vector uRp2
              val uCiV = Array.vector uCi2
              val uValV = RealArray.vector uVal2
              val uDiagV = RealArray.vector uDiag2
              fun apply isT rv =
                solveLuCsrReal (n, lRpV, lCiV, lValV, uRpV, uCiV, uValV, uDiagV, colPermOpt, isT, rv)
            in
              mkOpFromRealFns (dt, n, apply false, apply true)
            end
      | CsrCpx {n, rp, ci, vals} =>
          if n = 0 then LO.identity dt 0
          else
            let
              val perm2 = Array.tabulate (n, fn i => i)
              val invPerm2 = Array.tabulate (n, fn i => i)
              val lRows2 = Array.array (n, [] : (int * real * real) list)
              val uRowsOrig2 = Array.array (n, [] : (int * real * real) list)
              val uDiag2 = RealArray.array (2 * n, 0.0)
              val workR = RealArray.array (n, 0.0)
              val workI = RealArray.array (n, 0.0)
              val mark2 = Array.array (n, ~1)
              val heapSz2 = ref 0
              val heapArr2 = Array.array (Int.max (n + 1, 16), 0)
              fun hPush x =
                let
                  val idx = !heapSz2
                  val () = heapSz2 := idx + 1
                  fun su pos =
                    if pos <= 0 then Array.update (heapArr2, 0, x)
                    else
                      let val par = (pos - 1) div 2; val pv = Array.sub (heapArr2, par)
                      in if pv > x then (Array.update (heapArr2, pos, pv); su par)
                         else Array.update (heapArr2, pos, x)
                      end
                in su idx end
              fun hPop () =
                let
                  val res = Array.sub (heapArr2, 0)
                  val sz = !heapSz2 - 1
                  val () = heapSz2 := sz
                in
                  if sz > 0 then
                    let
                      val last = Array.sub (heapArr2, sz)
                      fun sd pos =
                        let val l = 2 * pos + 1; val r = l + 1
                        in
                          if l >= sz then Array.update (heapArr2, pos, last)
                          else
                            let val best = if r < sz andalso Array.sub (heapArr2, r) < Array.sub (heapArr2, l) then r else l
                                val bv = Array.sub (heapArr2, best)
                            in if bv < last then (Array.update (heapArr2, pos, bv); sd best)
                               else Array.update (heapArr2, pos, last)
                            end
                        end
                    in sd 0 end
                  else ();
                  res
                end
              fun rLoop i =
                if i >= n then ()
                else
                  let
                    val () = heapSz2 := 0
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    val rawMax = fillFactor * Real.fromInt (Int.max (1, e - s))
                    val maxKeep = if rawMax >= Real.fromInt n then n else Real.ceil rawMax
                    val uCandOrigRev = ref ([] : int list)
                    fun loadA (k, normSq) =
                      if k >= e then Math.sqrt normSq
                      else
                        let
                          val origC = Vector.sub (ci, k)
                          val vr = RealVector.sub (vals, 2 * k)
                          val vi = RealVector.sub (vals, 2 * k + 1)
                        in
                          Array.update (mark2, origC, i);
                          RealArray.update (workR, origC, vr);
                          RealArray.update (workI, origC, vi);
                          let val nc = Array.sub (invPerm2, origC)
                          in
                            if nc < i then hPush nc else uCandOrigRev := origC :: !uCandOrigRev
                          end;
                          loadA (k + 1, normSq + vr * vr + vi * vi)
                        end
                    val rowNorm = loadA (s, 0.0)
                    val thresh = dropTol * rowNorm
                    val lCandRev = ref ([] : (int * real * real) list)
                    fun drain () =
                      if !heapSz2 = 0 then ()
                      else
                        let
                          val k = hPop ()
                          val origK = Array.sub (perm2, k)
                          val wr = RealArray.sub (workR, origK)
                          val wi = RealArray.sub (workI, origK)
                        in
                          if not (Real.== (wr, 0.0) andalso Real.== (wi, 0.0)) then
                            let
                              val (likR, likI) = cDiv (wr, wi, RealArray.sub (uDiag2, 2 * k), RealArray.sub (uDiag2, 2 * k + 1))
                            in
                              if cAbs (likR, likI) > thresh then
                                (lCandRev := (k, likR, likI) :: !lCandRev;
                                 List.app (fn (origJ, ukr, uki) =>
                                   let
                                     val dr = likR * ukr - likI * uki
                                     val di = likR * uki + likI * ukr
                                     val wasMarked = Array.sub (mark2, origJ) = i
                                     val nj = Array.sub (invPerm2, origJ)
                                   in
                                     if not wasMarked then
                                       (Array.update (mark2, origJ, i);
                                        RealArray.update (workR, origJ, ~dr);
                                        RealArray.update (workI, origJ, ~di);
                                        if nj < i then hPush nj
                                        else uCandOrigRev := origJ :: !uCandOrigRev)
                                     else
                                       (RealArray.update (workR, origJ, RealArray.sub (workR, origJ) - dr);
                                        RealArray.update (workI, origJ, RealArray.sub (workI, origJ) - di))
                                   end) (Array.sub (uRowsOrig2, k)))
                              else ();
                              drain ()
                            end
                          else drain ()
                        end
                    val () = drain ()
                    val keptL = selectTopKByMagCpx (List.rev (!lCandRev), maxKeep)
                    val () = Array.update (lRows2, i, keptL)
                    val diagOrig = Array.sub (perm2, i)
                    val (diagR, diagI) =
                      if Array.sub (mark2, diagOrig) = i
                      then (RealArray.sub (workR, diagOrig), RealArray.sub (workI, diagOrig))
                      else (0.0, 0.0)
                    val uOff = List.mapPartial (fn origC =>
                      if Array.sub (invPerm2, origC) > i then
                        let
                          val vr = RealArray.sub (workR, origC)
                          val vi = RealArray.sub (workI, origC)
                        in if cAbs (vr, vi) > thresh then SOME (origC, vr, vi) else NONE end
                      else NONE) (!uCandOrigRev)
                    val (finalDR, finalDI, finalUOrig) =
                      if doPivot then
                        let
                          val (bestOrig, bestAbs, bestR, bestI) =
                            List.foldl (fn ((oc, vr, vi), (bo, ba, br, bi)) =>
                              let val av = cAbs (vr, vi)
                              in if av > ba then (oc, av, vr, vi) else (bo, ba, br, bi) end)
                              (diagOrig, cAbs (diagR, diagI), diagR, diagI) uOff
                        in
                          if bestOrig <> diagOrig andalso cAbs (diagR, diagI) < pivTol * bestAbs then
                            let
                              val j = Array.sub (invPerm2, bestOrig)
                              val () = Array.update (perm2, i, bestOrig)
                              val () = Array.update (perm2, j, diagOrig)
                              val () = Array.update (invPerm2, bestOrig, i)
                              val () = Array.update (invPerm2, diagOrig, j)
                              val uRest = List.mapPartial (fn (oc, vr, vi) =>
                                if oc = bestOrig then
                                  if cAbs (diagR, diagI) > thresh then SOME (diagOrig, diagR, diagI) else NONE
                                else SOME (oc, vr, vi)) uOff
                            in
                              (bestR, bestI, uRest)
                            end
                          else (diagR, diagI, uOff)
                        end
                      else (diagR, diagI, uOff)
                    val keptUOrig = selectTopKByMagCpx (finalUOrig, maxKeep)
                    val () = Array.update (uRowsOrig2, i, keptUOrig)
                    val (sDR, sDI) =
                      if cAbs (finalDR, finalDI) <= 1.0e~15 then (1.0e~12, 0.0) else (finalDR, finalDI)
                    val () = RealArray.update (uDiag2, 2 * i, sDR)
                    val () = RealArray.update (uDiag2, 2 * i + 1, sDI)
                  in
                    rLoop (i + 1)
                  end
              val () = rLoop 0
              val lRp2 = Array.array (n + 1, 0)
              val uRp2 = Array.array (n + 1, 0)
              val lNnz2 = Array.foldl (fn (xs, a) => a + List.length xs) 0 lRows2
              val uNnz2 = Array.foldl (fn (xs, a) => a + List.length xs) 0 uRowsOrig2
              val lCi2 = Array.array (lNnz2, 0)
              val lVal2 = RealArray.array (2 * lNnz2, 0.0)
              val uCi2 = Array.array (uNnz2, 0)
              val uVal2 = RealArray.array (2 * uNnz2, 0.0)
              fun flat2 (i, lp, up) =
                if i >= n then (Array.update (lRp2, n, lp); Array.update (uRp2, n, up))
                else
                  let
                    val () = Array.update (lRp2, i, lp)
                    val () = Array.update (uRp2, i, up)
                    fun putL ([], p) = p
                      | putL ((c, vr, vi) :: rest, p) =
                          (Array.update (lCi2, p, c);
                           RealArray.update (lVal2, 2 * p, vr);
                           RealArray.update (lVal2, 2 * p + 1, vi);
                           putL (rest, p + 1))
                    val uMapped = List.map (fn (oc, vr, vi) => (Array.sub (invPerm2, oc), vr, vi)) (Array.sub (uRowsOrig2, i))
                    val uArr = Array.fromList uMapped
                    val lenU = Array.length uArr
                    val () = ArraySort.sort (fn ((c1, _, _), (c2, _, _)) => Int.compare (c1, c2)) uArr
                    fun putU (idx, p) =
                      if idx >= lenU then p
                      else
                        let val (c, vr, vi) = Array.sub (uArr, idx)
                        in
                          Array.update (uCi2, p, c);
                          RealArray.update (uVal2, 2 * p, vr);
                          RealArray.update (uVal2, 2 * p + 1, vi);
                          putU (idx + 1, p + 1)
                        end
                  in
                    flat2 (i + 1, putL (Array.sub (lRows2, i), lp), putU (0, up))
                  end
              val () = flat2 (0, 0, 0)
              val colPermOpt = if doPivot then SOME (Array.vector perm2) else NONE
              val lRpV = Array.vector lRp2
              val lCiV = Array.vector lCi2
              val lValV = RealArray.vector lVal2
              val uRpV = Array.vector uRp2
              val uCiV = Array.vector uCi2
              val uValV = RealArray.vector uVal2
              val uDiagV = RealArray.vector uDiag2
              fun apply isH rv =
                solveLuCsrCpx (n, lRpV, lCiV, lValV, uRpV, uCiV, uValV, uDiagV, colPermOpt, isH, rv)
            in
              mkOpFromCpxFns (dt, n, apply false, apply true)
            end
    end

  (* ---- Chebyshev Polynomial Preconditioner ---- *)

  fun estimateSpectrum (op1 : 'a LO.t, steps : int) : real * real =
    let
      val dt = LO.dtype op1
      val n = LO.rows op1
    in
      if n = 0 then (1.0, 1.0)
      else
        let
          val isCpx = D.isComplex (D.id dt)
          val m = Int.min (steps, n)
          val rng = ref (Random.fromSeed (0wx9E3779B97F4A7C15 : Word64.word))
          fun mkInit () =
            if not isCpx then
              let
                val arr = RealArray.array (n, 0.0)
                fun fill i =
                  if i >= n then ()
                  else
                    let val (r, st') = S.rademacher (!rng)
                    in rng := st'; RealArray.update (arr, i, r); fill (i + 1) end
                val () = fill 0
                val t0 = fromF64Vec (dt, RealArray.vector arr)
                val nrm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} t0)
                val s = if nrm > 0.0 then 1.0 / nrm else 1.0
              in
                T.mul (T.scalar dt (T.item (T.cast dt (T.scalar D.f64 s))), t0)
              end
            else
              let
                val arr = RealArray.array (2 * n, 0.0)
                fun fill i =
                  if i >= n then ()
                  else
                    let val (r, st') = S.rademacher (!rng)
                    in rng := st'; RealArray.update (arr, 2 * i, r); fill (i + 1) end
                val () = fill 0
                val t0 = fromC128Interleaved (dt, RealArray.vector arr)
                val nrm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} t0)
                val s = if nrm > 0.0 then 1.0 / nrm else 1.0
              in
                T.mul (T.scalar dt (T.item (T.cast dt (T.scalar D.f64 s))), t0)
              end

          val q0 = mkInit ()
          val alphas = RealArray.array (m, 0.0)
          val betas = RealArray.array (m, 0.0)

          fun lanczos (j, qCur, qPrev, betaPrev, actualM) =
            if j >= m then actualM
            else
              let
                val w0 = LO.matvec (op1, qCur)
                val () = checkFiniteTensor (w0, "SparsePrecond.buildChebyshev")
                val w1 =
                  if j > 0 then
                    let val sb = T.item (T.cast dt (T.scalar D.f64 betaPrev))
                    in T.sub (w0, T.mul (T.scalar dt sb, qPrev)) end
                  else w0
                val aVal =
                  if not isCpx then
                    let
                      val d = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (qCur, w1)))
                    in
                      T.item (T.cast D.f64 (T.scalar dt d))
                    end
                  else
                    let
                      val d = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (T.conj qCur, w1)))
                      val dc = T.item (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.scalar dt d))))
                    in
                      #re dc
                    end
                val () = RealArray.update (alphas, j, aVal)
                val sa = T.item (T.cast dt (T.scalar D.f64 aVal))
                val w2 = T.sub (w1, T.mul (T.scalar dt sa, qCur))
                val beta = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} w2)
              in
                if beta <= 1.0e~13 orelse j + 1 >= m then j + 1
                else
                  let
                    val () = RealArray.update (betas, j, beta)
                    val invB = T.item (T.cast dt (T.scalar D.f64 (1.0 / beta)))
                    val qNext = T.mul (T.scalar dt invB, w2)
                  in
                    lanczos (j + 1, qNext, qCur, beta, j + 1)
                  end
              end
          val k = lanczos (0, q0, q0, 0.0, 0)
        in
          if k <= 0 then (1.0, 1.0)
          else
            let
              val tri = RealArray.array (k * k, 0.0)
              fun fill j =
                if j >= k then ()
                else
                  (RealArray.update (tri, j * k + j, RealArray.sub (alphas, j));
                   if j + 1 < k then
                     let val b = RealArray.sub (betas, j)
                     in
                       RealArray.update (tri, j * k + (j + 1), b);
                       RealArray.update (tri, (j + 1) * k + j, b)
                     end
                   else ();
                   fill (j + 1))
              val () = fill 0
              val evals = Lapack.eigvalsh {uplo = Lapack.Lower} (T.fromRealVector ([k, k], RealArray.vector tri))
              val ev = T.toRealVector evals
              val lMin = RealVector.sub (ev, 0)
              val lMax = RealVector.sub (ev, k - 1)
              val lMaxSafe = if lMax > 1.0e~12 then lMax * 1.05 else 1.0
              val lMinSafe =
                if lMin > 1.0e~12 then Real.max (lMin * 0.9, lMaxSafe / 50.0)
                else lMaxSafe / 30.0
            in
              (lMinSafe, lMaxSafe)
            end
        end
    end

  fun chebyshevApply (degree : int, lMin : real, lMax : real, opApply : 'a T.t -> 'a T.t, dt : 'a D.dtype, b : 'a T.t) : 'a T.t =
    let
      val c = 0.5 * (lMax - lMin)
      val d = 0.5 * (lMax + lMin)
      fun sc r = T.scalar dt (T.item (T.cast dt (T.scalar D.f64 r)))
    in
      if degree <= 0 then T.copy b
      else
        let
          val invD = 1.0 / d
          val x0 = T.mul (sc invD, b)
        in
          if degree = 1 then x0
          else if lMax - lMin <= 1.0e~14 * Real.max (1.0, Real.abs lMax) then
            let
              val invDSc = sc invD
              fun richardson (k, x) =
                if k >= degree then x
                else
                  let
                    val r = T.sub (b, opApply x)
                    val xNext = T.add (x, T.mul (invDSc, r))
                  in
                    richardson (k + 1, xNext)
                  end
            in
              richardson (1, x0)
            end
          else
            let
              val sigma = d / c
              fun loop (k, x, dx, rhoPrev) =
                if k >= degree then x
                else
                  let
                    val r = T.sub (b, opApply x)
                    val rhoCur = 1.0 / (2.0 * sigma - rhoPrev)
                    val beta = rhoPrev * rhoCur
                    val alpha = (2.0 * rhoCur) / c
                    val dxNext = T.add (T.mul (sc beta, dx), T.mul (sc alpha, r))
                    val xNext = T.add (x, dxNext)
                  in
                    loop (k + 1, xNext, dxNext, rhoCur)
                  end
            in
              loop (1, x0, x0, 1.0 / sigma)
            end
        end
    end

  fun buildChebyshev {degree : int, eigMin : real option, eigMax : real option} (op1 : 'a LO.t) : 'a LO.t =
    let
      val dt = LO.dtype op1
      val _ = checkSupportedDtype (dt, "SparsePrecond.buildChebyshev")
      val n = LO.rows op1
      val nc = LO.cols op1
      val () =
        if n <> nc then
          E.fail (E.NotSquare, ("buildChebyshev: expected square operator, got " ^ Int.toString n ^ " x " ^ Int.toString nc))
        else if degree < 1 then
          E.fail (E.InvalidOption, ("buildChebyshev: degree must be >= 1, got " ^ Int.toString degree))
        else ()
      val (estMin, estMax) =
        case (eigMin, eigMax) of
          (SOME mn, SOME mx) => (mn, mx)
        | _ => estimateSpectrum (op1, 15)
      val lMin = Option.getOpt (eigMin, estMin)
      val lMax = Option.getOpt (eigMax, estMax)
      val () =
        if not (Real.isFinite lMin) orelse not (Real.isFinite lMax) orelse lMin <= 0.0 orelse lMax < lMin then
          E.fail (E.InvalidOption,
            ("buildChebyshev: require 0 < eigMin <= eigMax, got ["
             ^ Real.toString lMin ^ ", " ^ Real.toString lMax ^ "]"))
        else ()
      val rmvOpt =
        SOME (fn y =>
          (checkFiniteTensor (y, "SparsePrecond.chebyshev");
           chebyshevApply (degree, lMin, lMax, fn z => LO.rmatvec (op1, z), dt, y)
           handle E.Error {code = E.UnsupportedOperation, ...} =>
             chebyshevApply (degree, lMin, lMax, fn z => LO.matvec (op1, z), dt, y)))
    in
      LO.fromFn dt {
        shape = (n, n),
        matvec = fn b => (checkFiniteTensor (b, "SparsePrecond.chebyshev");
                          chebyshevApply (degree, lMin, lMax, fn z => LO.matvec (op1, z), dt, b)),
        rmatvec = rmvOpt,
        matmat = NONE,
        rmatmat = NONE
      }
    end

  (* ---- SPAI (Sparse Approximate Inverse) ---- *)

  fun buildSpai (dt : 'a D.dtype, maxFill : int, eps : real, isCpx : bool, a : 'a M.t) : 'a LO.t =
    let
      val () =
        if maxFill < 1 then
          E.fail (E.InvalidOption, ("PrecondSpai: maxFill must be >= 1, got " ^ Int.toString maxFill))
        else if not (Real.isFinite eps) orelse eps < 0.0 then
          E.fail (E.InvalidOption, ("PrecondSpai: eps must be finite and >= 0, got " ^ Real.toString eps))
        else ()
      val n = checkSquareMat (a, "SparsePrecond.buildSpai")
      val csr = M.toCsr a
      val csc = M.toCsc csr
      val ncsr = extractNumCsr (isCpx, csr, "SparsePrecond.buildSpai")
      val ncsc = extractNumCsr (isCpx, M.transpose csc, "SparsePrecond.buildSpai")
    in
      if n = 0 then LO.identity dt 0
      else
        let
          val aCp = M.colPtr csc
          val aRi = M.rowIdx csc
          val aRp = M.rowPtr csr
          val aCi = M.colIdx csr
          val colNorms = RealArray.array (n, 0.0)
        in
          case (ncsr, ncsc) of
            (CsrReal {vals = rVals, ...}, CsrReal {vals = cVals, ...}) =>
              let
                fun initCN j =
                  if j >= n then ()
                  else
                    let
                      val s = Vector.sub (aCp, j)
                      val e = Vector.sub (aCp, j + 1)
                      fun sq (p, acc) =
                        if p >= e then Math.sqrt acc
                        else let val v = RealVector.sub (cVals, p) in sq (p + 1, acc + v * v) end
                    in
                      RealArray.update (colNorms, j, sq (s, 0.0));
                      initCN (j + 1)
                    end
                val () = initCN 0

                val entriesRev = ref ([] : (int * int * real) list)
                val rowMark = Array.array (n, 0)
                val colMark = Array.array (n, ~1)
                val rowToLoc = Array.array (n, ~1)
                val candMark = Array.array (n, 0)
                val candDot = RealArray.array (n, 0.0)
                val nextStamp = ref 0
                val nextCandStamp = ref 0

                fun solveCol k =
                  let
                    (* Initial column pattern J_k: row k entries of A (i.e. A^T col k) plus k *)
                    val jList = ref [k]
                    val jLen = ref 1
                    val () = Array.update (colMark, k, k)
                    val rs = Vector.sub (aRp, k)
                    val re = Vector.sub (aRp, k + 1)
                    fun addInit p =
                      if p >= re then ()
                      else
                        let val c = Vector.sub (aCi, p)
                        in
                          if Array.sub (colMark, c) <> k andalso !jLen < maxFill then
                            (Array.update (colMark, c, k);
                             jList := c :: !jList;
                             jLen := !jLen + 1)
                          else ();
                          addInit (p + 1)
                        end
                    val () = addInit rs

                    fun iterate (colsJ : int list, mJ : int) : (int * real) list =
                      let
                        (* Collect shadow rows I = union of row indices in A[:, j] for j in colsJ, plus k *)
                        val st = !nextStamp + 1
                        val () = nextStamp := st
                        val rowsIRev = ref [k]
                        val () = Array.update (rowMark, k, st)
                        val () = List.app (fn j =>
                          let
                            val cs = Vector.sub (aCp, j)
                            val ce = Vector.sub (aCp, j + 1)
                            fun scan p =
                              if p >= ce then ()
                              else
                                let val r = Vector.sub (aRi, p)
                                in
                                  if Array.sub (rowMark, r) <> st then
                                    (Array.update (rowMark, r, st); rowsIRev := r :: !rowsIRev)
                                  else ();
                                  scan (p + 1)
                                end
                          in scan cs end) colsJ
                        val rowsI = List.rev (!rowsIRev)
                        val mI = List.length rowsI
                        fun mapRows (_, []) = ()
                          | mapRows (idx, r :: rest) = (Array.update (rowToLoc, r, idx); mapRows (idx + 1, rest))
                        val () = mapRows (0, rowsI)
                        val subA = RealArray.array (mI * mJ, 0.0)
                        fun fillCol (_, []) = ()
                          | fillCol (jj, j :: rest) =
                              let
                                val cs = Vector.sub (aCp, j)
                                val ce = Vector.sub (aCp, j + 1)
                                fun scan p =
                                  if p >= ce then ()
                                  else
                                    let
                                      val r = Vector.sub (aRi, p)
                                      val li = Array.sub (rowToLoc, r)
                                    in
                                      if li >= 0 then
                                        RealArray.update (subA, li * mJ + jj, RealVector.sub (cVals, p))
                                      else ();
                                      scan (p + 1)
                                    end
                              in scan cs; fillCol (jj + 1, rest) end
                        val () = fillCol (0, colsJ)
                        val rhsArr = RealArray.array (mI, 0.0)
                        val () = RealArray.update (rhsArr, Array.sub (rowToLoc, k), 1.0)
                        val subATen = T.fromRealVector ([mI, mJ], RealArray.vector subA)
                        val rhsTen = T.fromRealVector ([mI], RealArray.vector rhsArr)
                        val {solution, ...} = Lapack.lstsq {rcond = SOME 1.0e~12} (subATen, rhsTen)
                        val solV = T.toRealVector (T.contiguous solution)
                        (* Residual r = A[:, J] * sol - e_k on rowsI *)
                        val res = RealArray.array (mI, 0.0)
                        val () = RealArray.update (res, Array.sub (rowToLoc, k), ~1.0)
                        fun compRes i =
                          if i >= mI then ()
                          else
                            let
                              fun dot (j, acc) =
                                if j >= mJ then acc
                                else dot (j + 1, acc + RealArray.sub (subA, i * mJ + j) * RealVector.sub (solV, j))
                            in
                              RealArray.update (res, i, RealArray.sub (res, i) + dot (0, 0.0));
                              compRes (i + 1)
                            end
                        val () = compRes 0
                        fun resNormSq (i, acc) =
                          if i >= mI then Math.sqrt acc
                          else let val v = RealArray.sub (res, i) in resNormSq (i + 1, acc + v * v) end
                        val rNorm = resNormSq (0, 0.0)
                        val nextColOpt =
                          if rNorm <= eps orelse mJ >= maxFill then NONE
                          else
                            (* Exact Grote-Huckle score: maximize |r^T A_{:, c}| / ||A_{:, c}||_2 *)
                            let
                              val cst = !nextCandStamp + 1
                              val () = nextCandStamp := cst
                              val cands = ref ([] : int list)
                              fun scanRows [] = ()
                                | scanRows (r :: rest) =
                                    let
                                      val rv = RealArray.sub (res, Array.sub (rowToLoc, r))
                                    in
                                      if Real.abs rv > 1.0e~15 then
                                        let
                                          val rrs = Vector.sub (aRp, r)
                                          val rre = Vector.sub (aRp, r + 1)
                                          fun scanC p =
                                            if p >= rre then ()
                                            else
                                              let val c = Vector.sub (aCi, p)
                                              in
                                                if Array.sub (colMark, c) <> k then
                                                  let val prod = rv * RealVector.sub (rVals, p)
                                                  in
                                                    if Array.sub (candMark, c) <> cst then
                                                      (Array.update (candMark, c, cst);
                                                       RealArray.update (candDot, c, prod);
                                                       cands := c :: !cands)
                                                    else
                                                      RealArray.update (candDot, c, RealArray.sub (candDot, c) + prod)
                                                  end
                                                else ();
                                                scanC (p + 1)
                                              end
                                        in scanC rrs end
                                      else ();
                                      scanRows rest
                                    end
                              val () = scanRows rowsI
                              fun pickBest ([], bj, _) = bj
                                | pickBest (c :: cs, bj, bSc) =
                                    let
                                      val cn = RealArray.sub (colNorms, c)
                                      val sc = if cn > 1.0e~15 then Real.abs (RealArray.sub (candDot, c)) / cn else 0.0
                                    in
                                      if sc > bSc then pickBest (cs, c, sc) else pickBest (cs, bj, bSc)
                                    end
                              val bestJ = pickBest (!cands, ~1, 0.0)
                            in
                              if bestJ < 0 then NONE else SOME bestJ
                            end
                        val () = List.app (fn r => Array.update (rowToLoc, r, ~1)) rowsI
                      in
                        case nextColOpt of
                          NONE =>
                            ListPair.zip (colsJ, List.tabulate (mJ, fn j => RealVector.sub (solV, j)))
                        | SOME bestJ =>
                            (Array.update (colMark, bestJ, k);
                             iterate (bestJ :: colsJ, mJ + 1))
                      end
                    val colEntries = iterate (!jList, !jLen)
                  in
                    List.app (fn (i, v) => entriesRev := (i, k, v) :: !entriesRev) colEntries
                  end
                fun allCols k = if k >= n then () else (solveCol k; allCols (k + 1))
                val () = allCols 0
                val mF64 = M.fromTriplets D.f64 {rows = n, cols = n, entries = List.rev (!entriesRev)}
                val mTyped = M.cast dt mF64
              in
                LO.fromSparse mTyped
              end
          | (CsrCpx {vals = rVals, ...}, CsrCpx {vals = cVals, ...}) =>
              let
                fun initCN j =
                  if j >= n then ()
                  else
                    let
                      val s = Vector.sub (aCp, j)
                      val e = Vector.sub (aCp, j + 1)
                      fun sq (p, acc) =
                        if p >= e then Math.sqrt acc
                        else
                          let
                            val vr = RealVector.sub (cVals, 2 * p)
                            val vi = RealVector.sub (cVals, 2 * p + 1)
                          in sq (p + 1, acc + vr * vr + vi * vi) end
                    in
                      RealArray.update (colNorms, j, sq (s, 0.0));
                      initCN (j + 1)
                    end
                val () = initCN 0

                val entriesRev = ref ([] : (int * int * D.complex128) list)
                val rowMark = Array.array (n, 0)
                val colMark = Array.array (n, ~1)
                val rowToLoc = Array.array (n, ~1)
                val candMark = Array.array (n, 0)
                val candDotR = RealArray.array (n, 0.0)
                val candDotI = RealArray.array (n, 0.0)
                val nextStamp = ref 0
                val nextCandStamp = ref 0

                fun solveCol k =
                  let
                    val jList = ref [k]
                    val jLen = ref 1
                    val () = Array.update (colMark, k, k)
                    val rs = Vector.sub (aRp, k)
                    val re = Vector.sub (aRp, k + 1)
                    fun addInit p =
                      if p >= re then ()
                      else
                        let val c = Vector.sub (aCi, p)
                        in
                          if Array.sub (colMark, c) <> k andalso !jLen < maxFill then
                            (Array.update (colMark, c, k);
                             jList := c :: !jList;
                             jLen := !jLen + 1)
                          else ();
                          addInit (p + 1)
                        end
                    val () = addInit rs

                    fun iterate (colsJ : int list, mJ : int) : (int * D.complex128) list =
                      let
                        val st = !nextStamp + 1
                        val () = nextStamp := st
                        val rowsIRev = ref [k]
                        val () = Array.update (rowMark, k, st)
                        val () = List.app (fn j =>
                          let
                            val cs = Vector.sub (aCp, j)
                            val ce = Vector.sub (aCp, j + 1)
                            fun scan p =
                              if p >= ce then ()
                              else
                                let val r = Vector.sub (aRi, p)
                                in
                                  if Array.sub (rowMark, r) <> st then
                                    (Array.update (rowMark, r, st); rowsIRev := r :: !rowsIRev)
                                  else ();
                                  scan (p + 1)
                                end
                          in scan cs end) colsJ
                        val rowsI = List.rev (!rowsIRev)
                        val mI = List.length rowsI
                        fun mapRows (_, []) = ()
                          | mapRows (idx, r :: rest) = (Array.update (rowToLoc, r, idx); mapRows (idx + 1, rest))
                        val () = mapRows (0, rowsI)
                        val subA = Array.array (mI * mJ, {re = 0.0, im = 0.0})
                        fun fillCol (_, []) = ()
                          | fillCol (jj, j :: rest) =
                              let
                                val cs = Vector.sub (aCp, j)
                                val ce = Vector.sub (aCp, j + 1)
                                fun scan p =
                                  if p >= ce then ()
                                  else
                                    let
                                      val r = Vector.sub (aRi, p)
                                      val li = Array.sub (rowToLoc, r)
                                    in
                                      if li >= 0 then
                                        Array.update (subA, li * mJ + jj,
                                          {re = RealVector.sub (cVals, 2 * p), im = RealVector.sub (cVals, 2 * p + 1)})
                                      else ();
                                      scan (p + 1)
                                    end
                              in scan cs; fillCol (jj + 1, rest) end
                        val () = fillCol (0, colsJ)
                        val rhsArr = Array.array (mI, {re = 0.0, im = 0.0})
                        val () = Array.update (rhsArr, Array.sub (rowToLoc, k), {re = 1.0, im = 0.0})
                        val subATen = T.fromVector D.c128 ([mI, mJ], Array.vector subA)
                        val rhsTen = T.fromVector D.c128 ([mI], Array.vector rhsArr)
                        val {solution, ...} = Lapack.lstsq {rcond = SOME 1.0e~12} (subATen, rhsTen)
                        val solV = T.toVector (T.contiguous solution)
                        val res = Array.array (mI, {re = 0.0, im = 0.0})
                        val () = Array.update (res, Array.sub (rowToLoc, k), {re = ~1.0, im = 0.0})
                        fun compRes i =
                          if i >= mI then ()
                          else
                            let
                              fun dot (j, ar, ai) =
                                if j >= mJ then (ar, ai)
                                else
                                  let
                                    val {re = xr, im = xi} = Array.sub (subA, i * mJ + j)
                                    val {re = yr, im = yi} = Vector.sub (solV, j)
                                  in dot (j + 1, ar + xr * yr - xi * yi, ai + xr * yi + xi * yr) end
                              val (dr, di) = dot (0, 0.0, 0.0)
                              val {re = r0, im = i0} = Array.sub (res, i)
                            in
                              Array.update (res, i, {re = r0 + dr, im = i0 + di});
                              compRes (i + 1)
                            end
                        val () = compRes 0
                        fun resNormSq (i, acc) =
                          if i >= mI then Math.sqrt acc
                          else
                            let val {re, im} = Array.sub (res, i)
                            in resNormSq (i + 1, acc + re * re + im * im) end
                        val rNorm = resNormSq (0, 0.0)
                        val nextColOpt =
                          if rNorm <= eps orelse mJ >= maxFill then NONE
                          else
                            let
                              val cst = !nextCandStamp + 1
                              val () = nextCandStamp := cst
                              val cands = ref ([] : int list)
                              fun scanRows [] = ()
                                | scanRows (r :: rest) =
                                    let
                                      val {re = rr, im = ri} = Array.sub (res, Array.sub (rowToLoc, r))
                                      val rmag = cAbs (rr, ri)
                                    in
                                      if rmag > 1.0e~15 then
                                        let
                                          val rrs = Vector.sub (aRp, r)
                                          val rre = Vector.sub (aRp, r + 1)
                                          fun scanC p =
                                            if p >= rre then ()
                                            else
                                              let val c = Vector.sub (aCi, p)
                                              in
                                                if Array.sub (colMark, c) <> k then
                                                  let
                                                    val ar = RealVector.sub (rVals, 2 * p)
                                                    val ai = RealVector.sub (rVals, 2 * p + 1)
                                                    (* conj(r) * A[r, c] *)
                                                    val pr = rr * ar + ri * ai
                                                    val pi = rr * ai - ri * ar
                                                  in
                                                    if Array.sub (candMark, c) <> cst then
                                                      (Array.update (candMark, c, cst);
                                                       RealArray.update (candDotR, c, pr);
                                                       RealArray.update (candDotI, c, pi);
                                                       cands := c :: !cands)
                                                    else
                                                      (RealArray.update (candDotR, c, RealArray.sub (candDotR, c) + pr);
                                                       RealArray.update (candDotI, c, RealArray.sub (candDotI, c) + pi))
                                                  end
                                                else ();
                                                scanC (p + 1)
                                              end
                                        in scanC rrs end
                                      else ();
                                      scanRows rest
                                    end
                              val () = scanRows rowsI
                              fun pickBest ([], bj, _) = bj
                                | pickBest (c :: cs, bj, bSc) =
                                    let
                                      val cn = RealArray.sub (colNorms, c)
                                      val dm = cAbs (RealArray.sub (candDotR, c), RealArray.sub (candDotI, c))
                                      val sc = if cn > 1.0e~15 then dm / cn else 0.0
                                    in
                                      if sc > bSc then pickBest (cs, c, sc) else pickBest (cs, bj, bSc)
                                    end
                              val bestJ = pickBest (!cands, ~1, 0.0)
                            in
                              if bestJ < 0 then NONE else SOME bestJ
                            end
                        val () = List.app (fn r => Array.update (rowToLoc, r, ~1)) rowsI
                      in
                        case nextColOpt of
                          NONE =>
                            ListPair.zip (colsJ, List.tabulate (mJ, fn j => Vector.sub (solV, j)))
                        | SOME bestJ =>
                            (Array.update (colMark, bestJ, k);
                             iterate (bestJ :: colsJ, mJ + 1))
                      end
                    val colEntries = iterate (!jList, !jLen)
                  in
                    List.app (fn (i, v) => entriesRev := (i, k, v) :: !entriesRev) colEntries
                  end
                fun allCols k = if k >= n then () else (solveCol k; allCols (k + 1))
                val () = allCols 0
                val mC128 = M.fromTriplets D.c128 {rows = n, cols = n, entries = List.rev (!entriesRev)}
                val mTyped = M.cast dt mC128
              in
                LO.fromSparse mTyped
              end
          | _ => E.fail (E.InvalidDtype, "SparsePrecond.buildSpai: internal dtype mismatch")
        end
    end

  (* ---- Algebraic Multigrid (Ruge-Stuben Classical & Smoothed Aggregation) ---- *)

  datatype level_data =
      LvlReal of {
        n : int,
        nnz : int,
        mat : M.f64,
        rp : int vector,
        ci : int vector,
        vals : RealVector.vector,
        diag : RealVector.vector,
        pMat : M.f64 option,
        rMat : M.f64 option,
        chebBounds : (real * real) option
      }
    | LvlCpx of {
        n : int,
        nnz : int,
        mat : M.c128,
        rp : int vector,
        ci : int vector,
        vals : RealVector.vector,
        diagRe : RealVector.vector,
        diagIm : RealVector.vector,
        pMat : M.c128 option,
        rMat : M.c128 option,
        chebBounds : (real * real) option
      }

  datatype coarse_solver =
      CoarseReal of RealVector.vector -> RealVector.vector
    | CoarseCpx of RealVector.vector -> RealVector.vector

  type 'a amg_hierarchy = {
    dtype : 'a D.dtype,
    isCpx : bool,
    opts : amg_options,
    levels : level_data vector,
    coarse : coarse_solver
  }

  fun validateAmgOptions (opts : amg_options) : unit =
    if not (Real.isFinite (#theta opts)) orelse #theta opts <= 0.0 orelse #theta opts >= 1.0 then
      E.fail (E.InvalidOption, ("setupAmg: theta must be in (0, 1), got " ^ Real.toString (#theta opts)))
    else if not (Real.isFinite (#omega opts)) orelse #omega opts <= 0.0 then
      E.fail (E.InvalidOption, ("setupAmg: omega must be > 0, got " ^ Real.toString (#omega opts)))
    else if #preSmooth opts < 0 orelse #postSmooth opts < 0 then
      E.fail (E.InvalidOption, "setupAmg: preSmooth and postSmooth must be >= 0")
    else if #maxLevels opts < 1 orelse #coarseSize opts < 1 then
      E.fail (E.InvalidOption, "setupAmg: maxLevels and coarseSize must be >= 1")
    else
      case #smoother opts of
        SmoothSsor w =>
          if not (Real.isFinite w) orelse w <= 0.0 orelse w >= 2.0 then
            E.fail (E.InvalidOption, ("setupAmg: SmoothSsor omega must be in (0, 2), got " ^ Real.toString w))
          else ()
      | SmoothChebyshev d =>
          if d < 1 then
            E.fail (E.InvalidOption, ("setupAmg: SmoothChebyshev degree must be >= 1, got " ^ Int.toString d))
          else ()
      | _ => ()

  fun extractDiagReal (n : int, rp : int vector, ci : int vector, vals : RealVector.vector) : RealVector.vector =
    let
      val d = RealArray.array (n, 1.0)
      fun row i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun scan k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c = i then
                    let val v = RealVector.sub (vals, k)
                    in if Real.abs v > 1.0e~15 then RealArray.update (d, i, v) else () end
                  else if c < i then scan (k + 1)
                  else ()
                end
          in scan s; row (i + 1) end
      val () = row 0
    in
      RealArray.vector d
    end

  fun extractDiagCpx (n : int, rp : int vector, ci : int vector, vals : RealVector.vector)
      : RealVector.vector * RealVector.vector =
    let
      val dr = RealArray.array (n, 1.0)
      val di = RealArray.array (n, 0.0)
      fun row i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun scan k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c = i then
                    let
                      val re = RealVector.sub (vals, 2 * k)
                      val im = RealVector.sub (vals, 2 * k + 1)
                    in
                      if cAbs (re, im) > 1.0e~15 then
                        (RealArray.update (dr, i, re); RealArray.update (di, i, im))
                      else ()
                    end
                  else if c < i then scan (k + 1)
                  else ()
                end
          in scan s; row (i + 1) end
      val () = row 0
    in
      (RealArray.vector dr, RealArray.vector di)
    end

  (* Ruge-Stuben Classical Coarsening + Direct/Classical Prolongator (Real F64) *)
  fun buildClassicalProlongReal (n : int, theta : real, rp : int vector, ci : int vector, vals : RealVector.vector)
      : M.f64 option =
    let
      (* 1. Build strong connection sets S_i and transpose S^T_j *)
      val sRows = Array.array (n, [] : int list)
      val sTRows = Array.array (n, [] : int list)
      val diagA = RealArray.array (n, 0.0)
      fun buildS i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun findMaxNeg (k, mxNeg, mxAbs) =
              if k >= e then (mxNeg, mxAbs)
              else
                let
                  val c = Vector.sub (ci, k)
                  val v = RealVector.sub (vals, k)
                in
                  if c = i then (RealArray.update (diagA, i, v); findMaxNeg (k + 1, mxNeg, mxAbs))
                  else findMaxNeg (k + 1, Real.max (mxNeg, ~v), Real.max (mxAbs, Real.abs v))
                end
            val (mxNeg, mxAbs) = findMaxNeg (s, 0.0, 0.0)
            val useNeg = mxNeg > 0.0
            val thresh = theta * (if useNeg then mxNeg else mxAbs)
            val strongRev = ref ([] : int list)
            fun collect k =
              if k >= e then ()
              else
                let
                  val c = Vector.sub (ci, k)
                  val v = RealVector.sub (vals, k)
                  val isStr =
                    c <> i andalso thresh > 0.0 andalso
                    (if useNeg then ~v >= thresh else Real.abs v >= thresh)
                in
                  if isStr then
                    (strongRev := c :: !strongRev;
                     Array.update (sTRows, c, i :: Array.sub (sTRows, c)))
                  else ();
                  collect (k + 1)
                end
            val () = collect s
            val () = Array.update (sRows, i, List.rev (!strongRev))
          in
            buildS (i + 1)
          end
      val () = buildS 0

      (* 2. Two-pass Ruge-Stuben C/F splitting: state 0=undecided, 1=C, 2=F *)
      val state = Array.array (n, 0)
      val lambda = Array.tabulate (n, fn i => List.length (Array.sub (sTRows, i)))
      val maxLam = Array.foldl Int.max 0 lambda
      val maxB = Int.max (maxLam + n + 4, 16)
      val buckets = Array.array (maxB, [] : int list)
      val () =
        let
          fun ins i =
            if i >= n then ()
            else
              let val l = Array.sub (lambda, i)
              in Array.update (buckets, l, i :: Array.sub (buckets, l)); ins (i + 1) end
        in ins 0 end
      val curMax = ref maxLam

      fun bumpLam (u : int, delta : int) =
        if Array.sub (state, u) <> 0 then ()
        else
          let
            val lNew = Int.max (0, Array.sub (lambda, u) + delta)
          in
            Array.update (lambda, u, lNew);
            if lNew < maxB then
              (Array.update (buckets, lNew, u :: Array.sub (buckets, lNew));
               if lNew > !curMax then curMax := lNew else ())
            else ()
          end

      fun popMax () =
        if !curMax < 0 then NONE
        else
          case Array.sub (buckets, !curMax) of
            [] => (curMax := !curMax - 1; popMax ())
          | u :: rest =>
              (Array.update (buckets, !curMax, rest);
               if Array.sub (state, u) = 0 andalso Array.sub (lambda, u) = !curMax then SOME u
               else popMax ())

      fun pass1 () =
        case popMax () of
          NONE => ()
        | SOME c =>
            let
              val () = Array.update (state, c, 1)
              val () = List.app (fn j =>
                if Array.sub (state, j) = 0 then
                  (Array.update (state, j, 2);
                   List.app (fn k => bumpLam (k, 1)) (Array.sub (sRows, j)))
                else ()) (Array.sub (sTRows, c))
              val () = List.app (fn k => bumpLam (k, ~1)) (Array.sub (sRows, c))
            in
              pass1 ()
            end
      val () = pass1 ()

      (* Pass 2: every F-F strong connection (i, j) must share a common C neighbor *)
      val cMark = Array.array (n, ~1)
      fun pass2 i =
        if i >= n then ()
        else if Array.sub (state, i) <> 2 then pass2 (i + 1)
        else
          let
            val sI = Array.sub (sRows, i)
            val () = List.app (fn c =>
              if Array.sub (state, c) = 1 then Array.update (cMark, c, i) else ()) sI
            val fUnresolved = ref ([] : int list)
            val () = List.app (fn j =>
              if Array.sub (state, j) = 2 then
                let
                  val hasCommon = List.exists (fn k => Array.sub (cMark, k) = i) (Array.sub (sRows, j))
                in
                  if not hasCommon then fUnresolved := j :: !fUnresolved else ()
                end
              else ()) sI
            val () =
              case !fUnresolved of
                [] => ()
              | j :: rest =>
                  (* Test if promoting j resolves all; if multiple, promote i instead *)
                  let
                    val () = Array.update (cMark, j, i)
                    val stillUnresolved =
                      List.exists (fn u => not (List.exists (fn k => Array.sub (cMark, k) = i) (Array.sub (sRows, u)))) rest
                  in
                    if stillUnresolved then Array.update (state, i, 1)
                    else Array.update (state, j, 1)
                  end
          in
            pass2 (i + 1)
          end
      val () = pass2 0

      (* Index C points *)
      val cIdxMap = Array.array (n, ~1)
      val nc = ref 0
      fun countC i =
        if i >= n then ()
        else (if Array.sub (state, i) = 1 then (Array.update (cIdxMap, i, !nc); nc := !nc + 1) else (); countC (i + 1))
      val () = countC 0
      val nCoarse = !nc
    in
      if nCoarse = 0 orelse nCoarse >= n then NONE
      else
        let
          (* 3. Classical Ruge-Stuben interpolation P : n x nCoarse *)
          val pEntries = ref ([] : (int * int * real) list)
          val strongCStamp = Array.array (n, ~1)
          val rowColVal = RealArray.array (n, 0.0)
          val rowColMark = Array.array (n, ~1)

          fun interpRow i =
            if i >= n then ()
            else if Array.sub (state, i) = 1 then
              (pEntries := (i, Array.sub (cIdxMap, i), 1.0) :: !pEntries;
               interpRow (i + 1))
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun loadRow k =
                  if k >= e then ()
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      Array.update (rowColMark, c, i);
                      RealArray.update (rowColVal, c, RealVector.sub (vals, k));
                      loadRow (k + 1)
                    end
                val () = loadRow s
                val sI = Array.sub (sRows, i)
                val cSet = List.filter (fn c => Array.sub (state, c) = 1) sI
                val () = List.app (fn c => Array.update (strongCStamp, c, i)) cSet
              in
                case cSet of
                  [] => interpRow (i + 1)
                | _ =>
                    let
                      val weakSum = ref 0.0
                      val () =
                        let
                          fun scanW k =
                            if k >= e then ()
                            else
                              let val c = Vector.sub (ci, k)
                              in
                                if c <> i andalso Array.sub (strongCStamp, c) <> i
                                   andalso not (List.exists (fn x => x = c) sI)
                                then weakSum := !weakSum + RealVector.sub (vals, k)
                                else ();
                                scanW (k + 1)
                              end
                        in scanW s end
                      val diagEffRef = ref (RealArray.sub (diagA, i) + (!weakSum))
                      val cAccum = RealArray.array (List.length cSet, 0.0)
                      val () =
                        let
                          fun initC (_, []) = ()
                            | initC (idx, c :: rest) =
                                (RealArray.update (cAccum, idx, RealArray.sub (rowColVal, c));
                                 initC (idx + 1, rest))
                        in initC (0, cSet) end
                      (* Distribute strong F-F connections *)
                      val () = List.app (fn f =>
                        if Array.sub (state, f) = 2 then
                          let
                            val aif = RealArray.sub (rowColVal, f)
                            val fs = Vector.sub (rp, f)
                            val fe = Vector.sub (rp, f + 1)
                            val cWeights = RealArray.array (List.length cSet, 0.0)
                            val wSum = ref 0.0
                            fun scanF k =
                              if k >= fe then ()
                              else
                                let val col = Vector.sub (ci, k)
                                in
                                  if Array.sub (strongCStamp, col) = i then
                                    let
                                      val afc = RealVector.sub (vals, k)
                                      fun addToC (_, []) = ()
                                        | addToC (idx, c :: rest) =
                                            if c = col then
                                              (RealArray.update (cWeights, idx, afc);
                                               wSum := !wSum + afc)
                                            else addToC (idx + 1, rest)
                                    in addToC (0, cSet) end
                                  else ();
                                  scanF (k + 1)
                                end
                            val () = scanF fs
                          in
                            if Real.abs (!wSum) > 1.0e~15 then
                              let
                                fun dist (_, []) = ()
                                  | dist (idx, _ :: rest) =
                                      let val w = RealArray.sub (cWeights, idx) / (!wSum)
                                      in
                                        RealArray.update (cAccum, idx, RealArray.sub (cAccum, idx) + aif * w);
                                        dist (idx + 1, rest)
                                      end
                              in dist (0, cSet) end
                            else diagEffRef := !diagEffRef + aif
                          end
                        else ()) sI
                      val diagEff = !diagEffRef
                      val () =
                        if Real.abs diagEff > 1.0e~15 then
                          let
                            fun emit (_, []) = ()
                              | emit (idx, c :: rest) =
                                  let val w = ~(RealArray.sub (cAccum, idx)) / diagEff
                                  in
                                    if Real.abs w > 1.0e~15 then
                                      pEntries := (i, Array.sub (cIdxMap, c), w) :: !pEntries
                                    else ();
                                    emit (idx + 1, rest)
                                  end
                          in emit (0, cSet) end
                        else ()
                    in
                      interpRow (i + 1)
                    end
              end
          val () = interpRow 0
        in
          SOME (M.fromTriplets D.f64 {rows = n, cols = nCoarse, entries = List.rev (!pEntries)})
        end
    end

  (* Smoothed Aggregation Prolongator (Real F64 / Complex C128) *)
  fun buildSaProlongReal (n : int, theta : real, omega : real,
                          mat : M.f64, rp : int vector, ci : int vector,
                          vals : RealVector.vector, diag : RealVector.vector) : M.f64 option =
    let
      (* 1. Symmetric strength of connection |a_ij| >= theta * sqrt(|a_ii| |a_jj|) *)
      val sRows = Array.array (n, [] : int list)
      fun buildS i =
        if i >= n then ()
        else
          let
            val aii = Real.abs (RealVector.sub (diag, i))
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            val str = ref ([] : int list)
            fun scan k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c <> i then
                    let
                      val ajj = Real.abs (RealVector.sub (diag, c))
                      val v = Real.abs (RealVector.sub (vals, k))
                    in
                      if v >= theta * Math.sqrt (aii * ajj) then str := c :: !str else ()
                    end
                  else ();
                  scan (k + 1)
                end
            val () = scan s
            val () = Array.update (sRows, i, List.rev (!str))
          in
            buildS (i + 1)
          end
      val () = buildS 0

      (* 2. Greedy two-pass aggregation *)
      val agg = Array.array (n, ~1)
      val numAgg = ref 0
      fun pass1 i =
        if i >= n then ()
        else if Array.sub (agg, i) <> ~1 then pass1 (i + 1)
        else
          let
            val nbrs = Array.sub (sRows, i)
            val allFree = List.all (fn j => Array.sub (agg, j) = ~1) nbrs
          in
            if allFree andalso not (null nbrs) then
              let val id = !numAgg
              in
                numAgg := id + 1;
                Array.update (agg, i, id);
                List.app (fn j => Array.update (agg, j, id)) nbrs
              end
            else ();
            pass1 (i + 1)
          end
      val () = pass1 0

      (* Pass 2: assign remaining nodes to strongest neighboring aggregate or new singleton *)
      fun pass2 i =
        if i >= n then ()
        else if Array.sub (agg, i) <> ~1 then pass2 (i + 1)
        else
          let
            val nbrs = Array.sub (sRows, i)
            val found = List.find (fn j => Array.sub (agg, j) >= 0) nbrs
          in
            (case found of
               SOME j => Array.update (agg, i, Array.sub (agg, j))
             | NONE =>
                 let val id = !numAgg
                 in numAgg := id + 1; Array.update (agg, i, id) end);
            pass2 (i + 1)
          end
      val () = pass2 0
      val nCoarse = !numAgg
    in
      if nCoarse = 0 orelse nCoarse >= n then NONE
      else
        let
          (* Tentative prolongator P_0: normalized constant per aggregate *)
          val counts = Array.array (nCoarse, 0)
          val () =
            let
              fun cnt i =
                if i >= n then ()
                else
                  let val g = Array.sub (agg, i)
                  in Array.update (counts, g, Array.sub (counts, g) + 1); cnt (i + 1) end
            in cnt 0 end
          val p0Entries = List.tabulate (n, fn i =>
            let
              val g = Array.sub (agg, i)
              val w = 1.0 / Math.sqrt (Real.fromInt (Int.max (1, Array.sub (counts, g))))
            in
              (i, g, w)
            end)
          val p0 = M.fromTriplets D.f64 {rows = n, cols = nCoarse, entries = p0Entries}

          (* Estimate spectral radius of D^-1 A via 12 power iterations from deterministic Rademacher vector *)
          val dInv = RealVector.tabulate (n, fn i => 1.0 / RealVector.sub (diag, i))
          val dInvTen = T.fromRealVector ([n], dInv)
          fun estRho () =
            let
              val rng = ref (Random.fromSeed (0wx9E3779B97F4A7C15 : Word64.word))
              val invSqrtN = 1.0 / Math.sqrt (Real.fromInt n)
              val v = RealArray.array (n, 0.0)
              fun fillInit i =
                if i >= n then ()
                else
                  let val (sg, st') = S.rademacher (!rng)
                  in rng := st'; RealArray.update (v, i, sg * invSqrtN); fillInit (i + 1) end
              val () = fillInit 0
              fun step (iter, curV, rho) =
                if iter >= 12 then rho
                else
                  let
                    val av = M.matVecReal (mat, curV)
                    val dav = RealVector.tabulate (n, fn i => RealVector.sub (dInv, i) * RealVector.sub (av, i))
                    fun normSq (i, acc) =
                      if i >= n then Math.sqrt acc
                      else let val x = RealVector.sub (dav, i) in normSq (i + 1, acc + x * x) end
                    val nrm = normSq (0, 0.0)
                  in
                    if nrm <= 1.0e~15 then 1.0
                    else
                      let val nextV = RealVector.tabulate (n, fn i => RealVector.sub (dav, i) / nrm)
                      in step (iter + 1, nextV, nrm) end
                  end
            in
              step (0, RealArray.vector v, 1.0)
            end
          val rho = Real.max (1.0e~6, estRho ())
          val wEff = omega / rho
          val dInvA = M.scaleRows (mat, dInvTen)
          val pSmoothed = M.axpby {alpha = 1.0, a = p0, beta = ~wEff, b = M.matMul (dInvA, p0)}
        in
          SOME pSmoothed
        end
    end

  fun buildSaProlongCpx (n : int, theta : real, omega : real,
                         mat : M.c128, rp : int vector, ci : int vector,
                         vals : RealVector.vector, diagRe : RealVector.vector,
                         diagIm : RealVector.vector) : M.c128 option =
    let
      val diagMag = RealVector.tabulate (n, fn i => cAbs (RealVector.sub (diagRe, i), RealVector.sub (diagIm, i)))
      val sRows = Array.array (n, [] : int list)
      fun buildS i =
        if i >= n then ()
        else
          let
            val aii = RealVector.sub (diagMag, i)
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            val str = ref ([] : int list)
            fun scan k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c <> i then
                    let
                      val ajj = RealVector.sub (diagMag, c)
                      val v = cAbs (RealVector.sub (vals, 2 * k), RealVector.sub (vals, 2 * k + 1))
                    in
                      if v >= theta * Math.sqrt (aii * ajj) then str := c :: !str else ()
                    end
                  else ();
                  scan (k + 1)
                end
            val () = scan s
            val () = Array.update (sRows, i, List.rev (!str))
          in
            buildS (i + 1)
          end
      val () = buildS 0

      val agg = Array.array (n, ~1)
      val numAgg = ref 0
      fun pass1 i =
        if i >= n then ()
        else if Array.sub (agg, i) <> ~1 then pass1 (i + 1)
        else
          let
            val nbrs = Array.sub (sRows, i)
            val allFree = List.all (fn j => Array.sub (agg, j) = ~1) nbrs
          in
            if allFree andalso not (null nbrs) then
              let val id = !numAgg
              in
                numAgg := id + 1;
                Array.update (agg, i, id);
                List.app (fn j => Array.update (agg, j, id)) nbrs
              end
            else ();
            pass1 (i + 1)
          end
      val () = pass1 0
      fun pass2 i =
        if i >= n then ()
        else if Array.sub (agg, i) <> ~1 then pass2 (i + 1)
        else
          let
            val nbrs = Array.sub (sRows, i)
            val found = List.find (fn j => Array.sub (agg, j) >= 0) nbrs
          in
            (case found of
               SOME j => Array.update (agg, i, Array.sub (agg, j))
             | NONE =>
                 let val id = !numAgg
                 in numAgg := id + 1; Array.update (agg, i, id) end);
            pass2 (i + 1)
          end
      val () = pass2 0
      val nCoarse = !numAgg
    in
      if nCoarse = 0 orelse nCoarse >= n then NONE
      else
        let
          val counts = Array.array (nCoarse, 0)
          val () =
            let
              fun cnt i =
                if i >= n then ()
                else
                  let val g = Array.sub (agg, i)
                  in Array.update (counts, g, Array.sub (counts, g) + 1); cnt (i + 1) end
            in cnt 0 end
          val p0Entries = List.tabulate (n, fn i =>
            let
              val g = Array.sub (agg, i)
              val w = 1.0 / Math.sqrt (Real.fromInt (Int.max (1, Array.sub (counts, g))))
            in
              (i, g, {re = w, im = 0.0})
            end)
          val p0 = M.fromTriplets D.c128 {rows = n, cols = nCoarse, entries = p0Entries}
          val dInvCv = Vector.tabulate (n, fn i =>
            let val (re, im) = cDiv (1.0, 0.0, RealVector.sub (diagRe, i), RealVector.sub (diagIm, i))
            in {re = re, im = im} end)
          val dInvTen = T.fromVector D.c128 ([n], dInvCv)
          fun estRho () =
            let
              val rng = ref (Random.fromSeed (0wx9E3779B97F4A7C15 : Word64.word))
              val invSqrtN = 1.0 / Math.sqrt (Real.fromInt n)
              val initCv = Vector.tabulate (n, fn _ =>
                let val (sg, st') = S.rademacher (!rng)
                in rng := st'; {re = sg * invSqrtN, im = 0.0} end)
              val initV = T.fromVector D.c128 ([n], initCv)
              fun step (iter, curV, rho) =
                if iter >= 12 then rho
                else
                  let
                    val dav = T.mul (dInvTen, M.matVec (mat, curV))
                    val nrm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} dav)
                  in
                    if nrm <= 1.0e~15 then 1.0
                    else step (iter + 1, T.mul (T.scalar D.c128 {re = 1.0 / nrm, im = 0.0}, dav), nrm)
                  end
            in
              step (0, initV, 1.0)
            end
          val rho = Real.max (1.0e~6, estRho ())
          val wEff = omega / rho
          val dInvA = M.scaleRows (mat, dInvTen)
          val pSmoothed = M.axpby {alpha = {re = 1.0, im = 0.0}, a = p0,
                                   beta = {re = ~wEff, im = 0.0}, b = M.matMul (dInvA, p0)}
        in
          SOME pSmoothed
        end
    end

  fun buildClassicalProlongCpx (n : int, theta : real, rp : int vector, ci : int vector, vals : RealVector.vector)
      : M.c128 option =
    let
      (* Use magnitude-based Ruge-Stuben C/F splitting + direct interpolation *)
      val sRows = Array.array (n, [] : int list)
      val sTRows = Array.array (n, [] : int list)
      val diagR = RealArray.array (n, 0.0)
      val diagI = RealArray.array (n, 0.0)
      fun buildS i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun findMx (k, mx) =
              if k >= e then mx
              else
                let
                  val c = Vector.sub (ci, k)
                  val vr = RealVector.sub (vals, 2 * k)
                  val vi = RealVector.sub (vals, 2 * k + 1)
                in
                  if c = i then (RealArray.update (diagR, i, vr); RealArray.update (diagI, i, vi); findMx (k + 1, mx))
                  else findMx (k + 1, Real.max (mx, cAbs (vr, vi)))
                end
            val thresh = theta * findMx (s, 0.0)
            val str = ref ([] : int list)
            fun collect k =
              if k >= e then ()
              else
                let
                  val c = Vector.sub (ci, k)
                  val mag = cAbs (RealVector.sub (vals, 2 * k), RealVector.sub (vals, 2 * k + 1))
                in
                  if c <> i andalso thresh > 0.0 andalso mag >= thresh then
                    (str := c :: !str; Array.update (sTRows, c, i :: Array.sub (sTRows, c)))
                  else ();
                  collect (k + 1)
                end
            val () = collect s
            val () = Array.update (sRows, i, List.rev (!str))
          in
            buildS (i + 1)
          end
      val () = buildS 0

      val state = Array.array (n, 0)
      val lambda = Array.tabulate (n, fn i => List.length (Array.sub (sTRows, i)))
      val maxLam = Array.foldl Int.max 0 lambda
      val maxB = Int.max (maxLam + n + 4, 16)
      val buckets = Array.array (maxB, [] : int list)
      val () =
        let fun ins i = if i >= n then () else (Array.update (buckets, Array.sub (lambda, i), i :: Array.sub (buckets, Array.sub (lambda, i))); ins (i + 1))
        in ins 0 end
      val curMax = ref maxLam
      fun bumpLam (u, delta) =
        if Array.sub (state, u) <> 0 then ()
        else
          let val lNew = Int.max (0, Array.sub (lambda, u) + delta)
          in
            Array.update (lambda, u, lNew);
            if lNew < maxB then (Array.update (buckets, lNew, u :: Array.sub (buckets, lNew)); if lNew > !curMax then curMax := lNew else ()) else ()
          end
      fun popMax () =
        if !curMax < 0 then NONE
        else case Array.sub (buckets, !curMax) of
               [] => (curMax := !curMax - 1; popMax ())
             | u :: rest =>
                 (Array.update (buckets, !curMax, rest);
                  if Array.sub (state, u) = 0 andalso Array.sub (lambda, u) = !curMax then SOME u else popMax ())
      fun pass1 () =
        case popMax () of
          NONE => ()
        | SOME c =>
            (Array.update (state, c, 1);
             List.app (fn j =>
               if Array.sub (state, j) = 0 then
                 (Array.update (state, j, 2);
                  List.app (fn k => bumpLam (k, 1)) (Array.sub (sRows, j)))
               else ()) (Array.sub (sTRows, c));
             List.app (fn k => bumpLam (k, ~1)) (Array.sub (sRows, c));
             pass1 ())
      val () = pass1 ()
      (* Pass 2: ensure every strong F-F connection shares a common C neighbor *)
      val cMark = Array.array (n, ~1)
      fun pass2 i =
        if i >= n then ()
        else if Array.sub (state, i) <> 2 then pass2 (i + 1)
        else
          let
            val sI = Array.sub (sRows, i)
            val () = List.app (fn c =>
              if Array.sub (state, c) = 1 then Array.update (cMark, c, i) else ()) sI
            val fUnresolved = ref ([] : int list)
            val () = List.app (fn j =>
              if Array.sub (state, j) = 2 then
                let val hasCommon = List.exists (fn k => Array.sub (cMark, k) = i) (Array.sub (sRows, j))
                in if not hasCommon then fUnresolved := j :: !fUnresolved else () end
              else ()) sI
            val () =
              case !fUnresolved of
                [] => ()
              | j :: rest =>
                  let
                    val () = Array.update (cMark, j, i)
                    val stillUnresolved =
                      List.exists (fn u => not (List.exists (fn k => Array.sub (cMark, k) = i) (Array.sub (sRows, u)))) rest
                  in
                    if stillUnresolved then Array.update (state, i, 1)
                    else Array.update (state, j, 1)
                  end
          in
            pass2 (i + 1)
          end
      val () = pass2 0

      val cIdxMap = Array.array (n, ~1)
      val nc = ref 0
      fun countC i =
        if i >= n then ()
        else (if Array.sub (state, i) = 1 then (Array.update (cIdxMap, i, !nc); nc := !nc + 1) else (); countC (i + 1))
      val () = countC 0
      val nCoarse = !nc
    in
      if nCoarse = 0 orelse nCoarse >= n then NONE
      else
        let
          val pEntries = ref ([] : (int * int * D.complex128) list)
          val strongCStamp = Array.array (n, ~1)
          val rowValR = RealArray.array (n, 0.0)
          val rowValI = RealArray.array (n, 0.0)
          fun interp i =
            if i >= n then ()
            else if Array.sub (state, i) = 1 then
              (pEntries := (i, Array.sub (cIdxMap, i), {re = 1.0, im = 0.0}) :: !pEntries; interp (i + 1))
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun loadRow k =
                  if k >= e then ()
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      RealArray.update (rowValR, c, RealVector.sub (vals, 2 * k));
                      RealArray.update (rowValI, c, RealVector.sub (vals, 2 * k + 1));
                      loadRow (k + 1)
                    end
                val () = loadRow s
                val sI = Array.sub (sRows, i)
                val cSet = List.filter (fn c => Array.sub (state, c) = 1) sI
                val () = List.app (fn c => Array.update (strongCStamp, c, i)) cSet
              in
                case cSet of
                  [] => interp (i + 1)
                | _ =>
                    let
                      val weakR = ref 0.0
                      val weakI = ref 0.0
                      fun scanW k =
                        if k >= e then ()
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c <> i andalso Array.sub (strongCStamp, c) <> i
                               andalso not (List.exists (fn x => x = c) sI)
                            then
                              (weakR := !weakR + RealVector.sub (vals, 2 * k);
                               weakI := !weakI + RealVector.sub (vals, 2 * k + 1))
                            else ();
                            scanW (k + 1)
                          end
                      val () = scanW s
                      val diagEffR = ref (RealArray.sub (diagR, i) + !weakR)
                      val diagEffI = ref (RealArray.sub (diagI, i) + !weakI)
                      val nC = List.length cSet
                      val cAccR = RealArray.array (nC, 0.0)
                      val cAccI = RealArray.array (nC, 0.0)
                      val () =
                        let
                          fun initC (_, []) = ()
                            | initC (idx, c :: rest) =
                                (RealArray.update (cAccR, idx, RealArray.sub (rowValR, c));
                                 RealArray.update (cAccI, idx, RealArray.sub (rowValI, c));
                                 initC (idx + 1, rest))
                        in initC (0, cSet) end
                      val () = List.app (fn f =>
                        if Array.sub (state, f) = 2 then
                          let
                            val aifR = RealArray.sub (rowValR, f)
                            val aifI = RealArray.sub (rowValI, f)
                            val fs = Vector.sub (rp, f)
                            val fe = Vector.sub (rp, f + 1)
                            val cwR = RealArray.array (nC, 0.0)
                            val cwI = RealArray.array (nC, 0.0)
                            val wsR = ref 0.0
                            val wsI = ref 0.0
                            fun scanF k =
                              if k >= fe then ()
                              else
                                let val col = Vector.sub (ci, k)
                                in
                                  if Array.sub (strongCStamp, col) = i then
                                    let
                                      val afcR = RealVector.sub (vals, 2 * k)
                                      val afcI = RealVector.sub (vals, 2 * k + 1)
                                      fun addToC (_, []) = ()
                                        | addToC (idx, c :: rest) =
                                            if c = col then
                                              (RealArray.update (cwR, idx, afcR);
                                               RealArray.update (cwI, idx, afcI);
                                               wsR := !wsR + afcR;
                                               wsI := !wsI + afcI)
                                            else addToC (idx + 1, rest)
                                    in addToC (0, cSet) end
                                  else ();
                                  scanF (k + 1)
                                end
                            val () = scanF fs
                          in
                            if cAbs (!wsR, !wsI) > 1.0e~15 then
                              let
                                fun dist (_, []) = ()
                                  | dist (idx, _ :: rest) =
                                      let
                                        val (wr, wi) = cDiv (RealArray.sub (cwR, idx), RealArray.sub (cwI, idx), !wsR, !wsI)
                                        val dr = aifR * wr - aifI * wi
                                        val di = aifR * wi + aifI * wr
                                      in
                                        RealArray.update (cAccR, idx, RealArray.sub (cAccR, idx) + dr);
                                        RealArray.update (cAccI, idx, RealArray.sub (cAccI, idx) + di);
                                        dist (idx + 1, rest)
                                      end
                              in dist (0, cSet) end
                            else
                              (diagEffR := !diagEffR + aifR; diagEffI := !diagEffI + aifI)
                          end
                        else ()) sI
                      val dr = !diagEffR
                      val di = !diagEffI
                      val () =
                        if cAbs (dr, di) > 1.0e~15 then
                          let
                            fun emit (_, []) = ()
                              | emit (idx, c :: rest) =
                                  let
                                    val (wr, wi) = cDiv (~(RealArray.sub (cAccR, idx)), ~(RealArray.sub (cAccI, idx)), dr, di)
                                  in
                                    if cAbs (wr, wi) > 1.0e~15 then
                                      pEntries := (i, Array.sub (cIdxMap, c), {re = wr, im = wi}) :: !pEntries
                                    else ();
                                    emit (idx + 1, rest)
                                  end
                          in emit (0, cSet) end
                        else ()
                    in
                      interp (i + 1)
                    end
              end
          val () = interp 0
        in
          SOME (M.fromTriplets D.c128 {rows = n, cols = nCoarse, entries = List.rev (!pEntries)})
        end
    end

  fun setupAmg (opts : amg_options) (a : 'a M.t) : 'a amg_hierarchy =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparsePrecond.setupAmg")
      val () = validateAmgOptions opts
      val n0 = checkSquareMat (a, "SparsePrecond.setupAmg")
      val csr = M.toCsr a
      val chebDegOpt =
        case #smoother opts of
          SmoothChebyshev d => SOME d
        | _ => NONE
    in
      if not isCpx then
        let
          val ncsr0 = extractNumCsr (false, csr, "SparsePrecond.setupAmg")
          val vals0 = case ncsr0 of CsrReal r => #vals r | _ => RealVector.fromList []
          val aF64 = M.fromCsrReal {rows = n0, cols = n0, rowPtr = M.rowPtr csr, colIdx = M.colIdx csr, values = vals0}

          fun buildLevels (lvlIdx, mat : M.f64, acc) =
            let
              val n = M.rows mat
              val nnz = M.nnz mat
              val rp = M.rowPtr mat
              val ci = M.colIdx mat
              val vals = M.valuesReal mat
              val diag = extractDiagReal (n, rp, ci, vals)
              val chebB =
                case chebDegOpt of
                  SOME _ =>
                    if n > 0 then SOME (estimateSpectrum (LO.fromSparse mat, 10)) else NONE
                | NONE => NONE
            in
              if lvlIdx + 1 >= #maxLevels opts orelse n <= #coarseSize opts orelse n <= 1 then
                let
                  val lvl = LvlReal {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                     diag = diag, pMat = NONE, rMat = NONE, chebBounds = chebB}
                in
                  (List.rev (lvl :: acc), mat)
                end
              else
                let
                  val pOpt =
                    case #method opts of
                      AmgClassical => buildClassicalProlongReal (n, #theta opts, rp, ci, vals)
                    | AmgSmoothedAggregation =>
                        buildSaProlongReal (n, #theta opts, #omega opts, mat, rp, ci, vals, diag)
                in
                  case pOpt of
                    NONE =>
                      let
                        val lvl = LvlReal {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                           diag = diag, pMat = NONE, rMat = NONE, chebBounds = chebB}
                      in
                        (List.rev (lvl :: acc), mat)
                      end
                  | SOME pMat =>
                      let
                        val nc = M.cols pMat
                      in
                        if Real.fromInt nc >= 0.85 * Real.fromInt n then
                          let
                            val lvl = LvlReal {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                               diag = diag, pMat = NONE, rMat = NONE, chebBounds = chebB}
                          in
                            (List.rev (lvl :: acc), mat)
                          end
                        else
                          let
                            val rMat = M.toCsr (M.transpose pMat)
                            val ac = M.toCsr (M.matMul (rMat, M.matMul (mat, pMat)))
                            val lvl = LvlReal {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                               diag = diag, pMat = SOME pMat, rMat = SOME rMat, chebBounds = chebB}
                          in
                            buildLevels (lvlIdx + 1, ac, lvl :: acc)
                          end
                      end
                end
            end

          val (lvlList, coarsestMat) = buildLevels (0, aF64, [])
          val nc = M.rows coarsestMat
          val coarseFn =
            if nc = 0 then (fn rv => rv)
            else
              let
                val dirOpts = {
                  method = SD.Auto, ordering = O.Amd, btf = true, equilibrate = true,
                  pivTol = 0.1, refineSteps = 0, limits = L.default
                }
                val fac =
                  SD.factorize dirOpts coarsestMat
                  handle exn as E.Error {code, ...} =>
                    if code = E.LimitExceeded orelse code = E.FillLimitExceeded then raise exn
                    else
                      let
                        val cScale = Real.max (1.0, M.normInf coarsestMat)
                        val reg = M.add (coarsestMat, M.scale (1.0e~12 * cScale, M.eye D.f64 nc))
                      in
                        SD.factorize {
                          method = SD.Lu, ordering = O.Amd, btf = true, equilibrate = true,
                          pivTol = 0.1, refineSteps = 0, limits = L.default
                        } reg
                      end
              in
                fn rv =>
                  let val sol = SD.solveWith (fac, T.fromRealVector ([nc], rv))
                  in T.toRealVector (T.contiguous sol) end
              end
        in
          {
            dtype = dt,
            isCpx = false,
            opts = opts,
            levels = Vector.fromList lvlList,
            coarse = CoarseReal coarseFn
          }
        end
      else
        let
          val ncsr0 = extractNumCsr (true, csr, "SparsePrecond.setupAmg")
          val vals0 = case ncsr0 of CsrCpx r => #vals r | _ => RealVector.fromList []
          val cVec0 = Vector.tabulate (RealVector.length vals0 div 2, fn i =>
            {re = RealVector.sub (vals0, 2 * i), im = RealVector.sub (vals0, 2 * i + 1)})
          val aC128 = M.fromCsr D.c128 {rows = n0, cols = n0, rowPtr = M.rowPtr csr, colIdx = M.colIdx csr, values = cVec0}

          fun buildLevels (lvlIdx, mat : M.c128, acc) =
            let
              val n = M.rows mat
              val nnz = M.nnz mat
              val rp = M.rowPtr mat
              val ci = M.colIdx mat
              val cVals = M.values mat
              val vals =
                let
                  val arr = RealArray.array (2 * nnz, 0.0)
                  fun cp i =
                    if i >= nnz then ()
                    else
                      let val {re, im} = Vector.sub (cVals, i)
                      in RealArray.update (arr, 2 * i, re); RealArray.update (arr, 2 * i + 1, im); cp (i + 1) end
                  val () = cp 0
                in RealArray.vector arr end
              val (diagRe, diagIm) = extractDiagCpx (n, rp, ci, vals)
              val chebB =
                case chebDegOpt of
                  SOME _ => if n > 0 then SOME (estimateSpectrum (LO.fromSparse mat, 10)) else NONE
                | NONE => NONE
            in
              if lvlIdx + 1 >= #maxLevels opts orelse n <= #coarseSize opts orelse n <= 1 then
                let
                  val lvl = LvlCpx {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                    diagRe = diagRe, diagIm = diagIm, pMat = NONE, rMat = NONE, chebBounds = chebB}
                in
                  (List.rev (lvl :: acc), mat)
                end
              else
                let
                  val pOpt =
                    case #method opts of
                      AmgClassical => buildClassicalProlongCpx (n, #theta opts, rp, ci, vals)
                    | AmgSmoothedAggregation =>
                        buildSaProlongCpx (n, #theta opts, #omega opts, mat, rp, ci, vals, diagRe, diagIm)
                in
                  case pOpt of
                    NONE =>
                      let
                        val lvl = LvlCpx {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                          diagRe = diagRe, diagIm = diagIm, pMat = NONE, rMat = NONE, chebBounds = chebB}
                      in
                        (List.rev (lvl :: acc), mat)
                      end
                  | SOME pMat =>
                      let val nc = M.cols pMat
                      in
                        if Real.fromInt nc >= 0.85 * Real.fromInt n then
                          let
                            val lvl = LvlCpx {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                              diagRe = diagRe, diagIm = diagIm, pMat = NONE, rMat = NONE, chebBounds = chebB}
                          in
                            (List.rev (lvl :: acc), mat)
                          end
                        else
                          let
                            val rMat = M.toCsr (M.adjoint pMat)
                            val ac = M.toCsr (M.matMul (rMat, M.matMul (mat, pMat)))
                            val lvl = LvlCpx {n = n, nnz = nnz, mat = mat, rp = rp, ci = ci, vals = vals,
                                              diagRe = diagRe, diagIm = diagIm, pMat = SOME pMat, rMat = SOME rMat, chebBounds = chebB}
                          in
                            buildLevels (lvlIdx + 1, ac, lvl :: acc)
                          end
                      end
                end
            end

          val (lvlList, coarsestMat) = buildLevels (0, aC128, [])
          val nc = M.rows coarsestMat
          val coarseFn =
            if nc = 0 then (fn rv => rv)
            else
              let
                val dirOpts = {
                  method = SD.Auto, ordering = O.Amd, btf = true, equilibrate = true,
                  pivTol = 0.1, refineSteps = 0, limits = L.default
                }
                val fac =
                  SD.factorize dirOpts coarsestMat
                  handle exn as E.Error {code, ...} =>
                    if code = E.LimitExceeded orelse code = E.FillLimitExceeded then raise exn
                    else
                      let
                        val cScale = Real.max (1.0, M.normInf coarsestMat)
                        val reg = M.add (coarsestMat, M.scale ({re = 1.0e~12 * cScale, im = 0.0}, M.eye D.c128 nc))
                      in
                        SD.factorize {
                          method = SD.Lu, ordering = O.Amd, btf = true, equilibrate = true,
                          pivTol = 0.1, refineSteps = 0, limits = L.default
                        } reg
                      end
              in
                fn rv =>
                  let
                    val cv = Vector.tabulate (nc, fn i => {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)})
                    val sol = SD.solveWith (fac, T.fromVector D.c128 ([nc], cv))
                    val solV = T.toVector (T.contiguous sol)
                    val out = RealArray.array (2 * nc, 0.0)
                    fun cp i =
                      if i >= nc then ()
                      else let val {re, im} = Vector.sub (solV, i)
                           in RealArray.update (out, 2 * i, re); RealArray.update (out, 2 * i + 1, im); cp (i + 1) end
                    val () = cp 0
                  in
                    RealArray.vector out
                  end
              end
        in
          {
            dtype = dt,
            isCpx = true,
            opts = opts,
            levels = Vector.fromList lvlList,
            coarse = CoarseCpx coarseFn
          }
        end
    end

  fun amgLevels (h : 'a amg_hierarchy) : int = Vector.length (#levels h)

  fun amgLevelSizes (h : 'a amg_hierarchy) : {rows : int, nnz : int} list =
    Vector.foldr (fn (lvl, acc) =>
      case lvl of
        LvlReal {n, nnz, ...} => {rows = n, nnz = nnz} :: acc
      | LvlCpx {n, nnz, ...} => {rows = n, nnz = nnz} :: acc) [] (#levels h)

  fun gridComplexity (h : 'a amg_hierarchy) : real =
    case amgLevelSizes h of
      [] => 0.0
    | {rows = r0, ...} :: _ =>
        if r0 = 0 then 0.0
        else
          let val tot = List.foldl (fn ({rows, ...}, a) => a + rows) 0 (amgLevelSizes h)
          in Real.fromInt tot / Real.fromInt r0 end

  fun operatorComplexity (h : 'a amg_hierarchy) : real =
    case amgLevelSizes h of
      [] => 0.0
    | {nnz = z0, ...} :: _ =>
        if z0 = 0 then 0.0
        else
          let val tot = List.foldl (fn ({nnz, ...}, a) => a + nnz) 0 (amgLevelSizes h)
          in Real.fromInt tot / Real.fromInt z0 end

  fun smoothStepReal (lvl, smoother : amg_smoother, omega : real, forward : bool, x : RealArray.array, b : RealVector.vector) : unit =
    case lvl of
      LvlReal {n, mat, rp, ci, vals, diag, chebBounds, ...} =>
        (case smoother of
           SmoothJacobi =>
             let
               val ax = M.matVecReal (mat, RealArray.vector x)
               fun loop i =
                 if i >= n then ()
                 else
                   let val xi = RealArray.sub (x, i) + omega * (RealVector.sub (b, i) - RealVector.sub (ax, i)) / RealVector.sub (diag, i)
                   in RealArray.update (x, i, xi); loop (i + 1) end
             in loop 0 end
         | SmoothGaussSeidel =>
             let
               val w = 1.0
               fun rowLoop i =
                 if (forward andalso i >= n) orelse (not forward andalso i < 0) then ()
                 else
                   let
                     val s = Vector.sub (rp, i)
                     val e = Vector.sub (rp, i + 1)
                     fun sumAx (k, acc) =
                       if k >= e then acc
                       else
                         let val c = Vector.sub (ci, k)
                         in
                           if c = i then sumAx (k + 1, acc)
                           else sumAx (k + 1, acc + RealVector.sub (vals, k) * RealArray.sub (x, c))
                         end
                     val rhs = RealVector.sub (b, i) - sumAx (s, 0.0)
                     val xi = (1.0 - w) * RealArray.sub (x, i) + w * rhs / RealVector.sub (diag, i)
                   in
                     RealArray.update (x, i, xi);
                     rowLoop (if forward then i + 1 else i - 1)
                   end
             in
               rowLoop (if forward then 0 else n - 1)
             end
         | SmoothSsor w =>
             let
               fun sweep isFwd =
                 let
                   fun rowLoop i =
                     if (isFwd andalso i >= n) orelse (not isFwd andalso i < 0) then ()
                     else
                       let
                         val s = Vector.sub (rp, i)
                         val e = Vector.sub (rp, i + 1)
                         fun sumAx (k, acc) =
                           if k >= e then acc
                           else
                             let val c = Vector.sub (ci, k)
                             in
                               if c = i then sumAx (k + 1, acc)
                               else sumAx (k + 1, acc + RealVector.sub (vals, k) * RealArray.sub (x, c))
                             end
                         val rhs = RealVector.sub (b, i) - sumAx (s, 0.0)
                         val xi = (1.0 - w) * RealArray.sub (x, i) + w * rhs / RealVector.sub (diag, i)
                       in
                         RealArray.update (x, i, xi);
                         rowLoop (if isFwd then i + 1 else i - 1)
                       end
                 in rowLoop (if isFwd then 0 else n - 1) end
             in
               if forward then (sweep true; sweep false)
               else (sweep false; sweep true)
             end
         | SmoothChebyshev deg =>
             let
               val (lMin, lMax) = Option.getOpt (chebBounds, (0.1, 2.0))
               val xv = RealArray.vector x
               val ax = M.matVecReal (mat, xv)
               val res = RealVector.tabulate (n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
               val corr = chebyshevApply (deg, lMin, lMax, fn t =>
                 T.fromRealVector ([n], M.matVecReal (mat, T.toRealVector (T.contiguous t))),
                 D.f64, T.fromRealVector ([n], res))
               val cv = T.toRealVector (T.contiguous corr)
               fun upd i =
                 if i >= n then ()
                 else (RealArray.update (x, i, RealArray.sub (x, i) + RealVector.sub (cv, i)); upd (i + 1))
             in upd 0 end)
    | LvlCpx _ => ()

  fun smoothStepCpx (lvl, smoother : amg_smoother, omega : real, forward : bool, x : RealArray.array, b : RealVector.vector) : unit =
    case lvl of
      LvlCpx {n, mat, rp, ci, vals, diagRe, diagIm, chebBounds, ...} =>
        let
          fun toTen rv =
            T.fromVector D.c128 ([n], Vector.tabulate (n, fn i =>
              {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)}))
          fun fromTen t =
            let
              val cv = T.toVector (T.contiguous t)
              val arr = RealArray.array (2 * n, 0.0)
              fun cp i =
                if i >= n then ()
                else let val {re, im} = Vector.sub (cv, i)
                     in RealArray.update (arr, 2 * i, re); RealArray.update (arr, 2 * i + 1, im); cp (i + 1) end
              val () = cp 0
            in RealArray.vector arr end
        in
          case smoother of
            SmoothJacobi =>
              let
                val ax = fromTen (M.matVec (mat, toTen (RealArray.vector x)))
                fun loop i =
                  if i >= n then ()
                  else
                    let
                      val rr = RealVector.sub (b, 2 * i) - RealVector.sub (ax, 2 * i)
                      val ri = RealVector.sub (b, 2 * i + 1) - RealVector.sub (ax, 2 * i + 1)
                      val (qr, qi) = cDiv (omega * rr, omega * ri, RealVector.sub (diagRe, i), RealVector.sub (diagIm, i))
                    in
                      RealArray.update (x, 2 * i, RealArray.sub (x, 2 * i) + qr);
                      RealArray.update (x, 2 * i + 1, RealArray.sub (x, 2 * i + 1) + qi);
                      loop (i + 1)
                    end
              in loop 0 end
          | SmoothGaussSeidel =>
              let
                fun rowLoop i =
                  if (forward andalso i >= n) orelse (not forward andalso i < 0) then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      fun sumAx (k, ar, ai) =
                        if k >= e then (ar, ai)
                        else
                          let val c = Vector.sub (ci, k)
                          in
                            if c = i then sumAx (k + 1, ar, ai)
                            else
                              let
                                val vr = RealVector.sub (vals, 2 * k)
                                val vi = RealVector.sub (vals, 2 * k + 1)
                                val xr = RealArray.sub (x, 2 * c)
                                val xi = RealArray.sub (x, 2 * c + 1)
                              in sumAx (k + 1, ar + vr * xr - vi * xi, ai + vr * xi + vi * xr) end
                          end
                      val (sr, si) = sumAx (s, 0.0, 0.0)
                      val (qr, qi) = cDiv (RealVector.sub (b, 2 * i) - sr, RealVector.sub (b, 2 * i + 1) - si,
                                           RealVector.sub (diagRe, i), RealVector.sub (diagIm, i))
                    in
                      RealArray.update (x, 2 * i, qr);
                      RealArray.update (x, 2 * i + 1, qi);
                      rowLoop (if forward then i + 1 else i - 1)
                    end
              in rowLoop (if forward then 0 else n - 1) end
          | SmoothSsor w =>
              let
                fun sweep isFwd =
                  let
                    fun rowLoop i =
                      if (isFwd andalso i >= n) orelse (not isFwd andalso i < 0) then ()
                      else
                        let
                          val s = Vector.sub (rp, i)
                          val e = Vector.sub (rp, i + 1)
                          fun sumAx (k, ar, ai) =
                            if k >= e then (ar, ai)
                            else
                              let val c = Vector.sub (ci, k)
                              in
                                if c = i then sumAx (k + 1, ar, ai)
                                else
                                  let
                                    val vr = RealVector.sub (vals, 2 * k)
                                    val vi = RealVector.sub (vals, 2 * k + 1)
                                    val xr = RealArray.sub (x, 2 * c)
                                    val xi = RealArray.sub (x, 2 * c + 1)
                                  in sumAx (k + 1, ar + vr * xr - vi * xi, ai + vr * xi + vi * xr) end
                              end
                          val (sr, si) = sumAx (s, 0.0, 0.0)
                          val (qr, qi) = cDiv (RealVector.sub (b, 2 * i) - sr, RealVector.sub (b, 2 * i + 1) - si,
                                               RealVector.sub (diagRe, i), RealVector.sub (diagIm, i))
                        in
                          RealArray.update (x, 2 * i, (1.0 - w) * RealArray.sub (x, 2 * i) + w * qr);
                          RealArray.update (x, 2 * i + 1, (1.0 - w) * RealArray.sub (x, 2 * i + 1) + w * qi);
                          rowLoop (if isFwd then i + 1 else i - 1)
                        end
                  in rowLoop (if isFwd then 0 else n - 1) end
              in
                if forward then (sweep true; sweep false) else (sweep false; sweep true)
              end
          | SmoothChebyshev deg =>
              let
                val (lMin, lMax) = Option.getOpt (chebBounds, (0.1, 2.0))
                val xv = RealArray.vector x
                val ax = fromTen (M.matVec (mat, toTen xv))
                val res = RealVector.tabulate (2 * n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
                val corr = chebyshevApply (deg, lMin, lMax, fn t => M.matVec (mat, t), D.c128, toTen res)
                val cv = fromTen corr
                fun upd i =
                  if i >= 2 * n then ()
                  else (RealArray.update (x, i, RealArray.sub (x, i) + RealVector.sub (cv, i)); upd (i + 1))
              in upd 0 end
        end
    | LvlReal _ => ()

  fun amgApplyInternal (h : 'a amg_hierarchy, bVec : RealVector.vector) : RealVector.vector =
    let
      val opts = #opts h
      val lvls = #levels h
      val numLvls = Vector.length lvls
      val cyc = #cycle opts
      val sm = #smoother opts
      val om = #omega opts
      val pre = #preSmooth opts
      val post = #postSmooth opts
    in
      if not (#isCpx h) then
        let
          val coarseSolve = case #coarse h of CoarseReal f => f | _ => (fn v => v)
          fun cycle (lvlIdx : int, cycKind : amg_cycle, b : RealVector.vector) : RealVector.vector =
            let
              val lvl = Vector.sub (lvls, lvlIdx)
            in
              case lvl of
                LvlCpx _ => E.fail (E.InvalidDtype, "internal")
              | LvlReal {n, mat, pMat, rMat, ...} =>
                  if lvlIdx + 1 >= numLvls orelse not (Option.isSome pMat) then
                    coarseSolve b
                  else
                    let
                      val x = RealArray.array (n, 0.0)
                      fun doPre k =
                        if k >= pre then ()
                        else (smoothStepReal (lvl, sm, om, true, x, b); doPre (k + 1))
                      val () = doPre 0
                      val pM = valOf pMat
                      val rM = valOf rMat
                      fun coarseVisit nextCyc =
                        let
                          val ax = M.matVecReal (mat, RealArray.vector x)
                          val r = RealVector.tabulate (n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
                          val rc = M.matVecReal (rM, r)
                          val ec = cycle (lvlIdx + 1, nextCyc, rc)
                          val pe = M.matVecReal (pM, ec)
                          fun addE i =
                            if i >= n then ()
                            else (RealArray.update (x, i, RealArray.sub (x, i) + RealVector.sub (pe, i)); addE (i + 1))
                        in addE 0 end
                      val () =
                        case cycKind of
                          VCycle => coarseVisit VCycle
                        | WCycle => (coarseVisit WCycle; coarseVisit WCycle)
                        | FCycle => (coarseVisit FCycle; coarseVisit VCycle)
                      fun doPost k =
                        if k >= post then ()
                        else (smoothStepReal (lvl, sm, om, false, x, b); doPost (k + 1))
                      val () = doPost 0
                    in
                      RealArray.vector x
                    end
            end
        in
          cycle (0, cyc, bVec)
        end
      else
        let
          val coarseSolve = case #coarse h of CoarseCpx f => f | _ => (fn v => v)
          fun toTen (n, rv) =
            T.fromVector D.c128 ([n], Vector.tabulate (n, fn i =>
              {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)}))
          fun fromTen (n, t) =
            let
              val cv = T.toVector (T.contiguous t)
              val arr = RealArray.array (2 * n, 0.0)
              fun cp i =
                if i >= n then ()
                else let val {re, im} = Vector.sub (cv, i)
                     in RealArray.update (arr, 2 * i, re); RealArray.update (arr, 2 * i + 1, im); cp (i + 1) end
              val () = cp 0
            in RealArray.vector arr end
          fun cycle (lvlIdx : int, cycKind : amg_cycle, b : RealVector.vector) : RealVector.vector =
            let
              val lvl = Vector.sub (lvls, lvlIdx)
            in
              case lvl of
                LvlReal _ => E.fail (E.InvalidDtype, "internal")
              | LvlCpx {n, mat, pMat, rMat, ...} =>
                  if lvlIdx + 1 >= numLvls orelse not (Option.isSome pMat) then
                    coarseSolve b
                  else
                    let
                      val x = RealArray.array (2 * n, 0.0)
                      fun doPre k =
                        if k >= pre then ()
                        else (smoothStepCpx (lvl, sm, om, true, x, b); doPre (k + 1))
                      val () = doPre 0
                      val pM = valOf pMat
                      val rM = valOf rMat
                      val nc = M.cols pM
                      fun coarseVisit nextCyc =
                        let
                          val ax = fromTen (n, M.matVec (mat, toTen (n, RealArray.vector x)))
                          val r = RealVector.tabulate (2 * n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
                          val rc = fromTen (nc, M.matVec (rM, toTen (n, r)))
                          val ec = cycle (lvlIdx + 1, nextCyc, rc)
                          val pe = fromTen (n, M.matVec (pM, toTen (nc, ec)))
                          fun addE i =
                            if i >= 2 * n then ()
                            else (RealArray.update (x, i, RealArray.sub (x, i) + RealVector.sub (pe, i)); addE (i + 1))
                        in addE 0 end
                      val () =
                        case cycKind of
                          VCycle => coarseVisit VCycle
                        | WCycle => (coarseVisit WCycle; coarseVisit WCycle)
                        | FCycle => (coarseVisit FCycle; coarseVisit VCycle)
                      fun doPost k =
                        if k >= post then ()
                        else (smoothStepCpx (lvl, sm, om, false, x, b); doPost (k + 1))
                      val () = doPost 0
                    in
                      RealArray.vector x
                    end
            end
        in
          cycle (0, cyc, bVec)
        end
    end

  fun amgSolve (h : 'a amg_hierarchy, b : 'a T.t) : 'a T.t =
    let
      val dt = #dtype h
      val () = S.checkSameDtype (dt, T.dtype b)
      val n =
        case Vector.sub (#levels h, 0) of
          LvlReal {n, ...} => n
        | LvlCpx {n, ...} => n
      val () =
        if T.rank b <> 1 orelse T.size b <> n then
          E.fail (E.DimensionMismatch,
            ("SparsePrecond.amgSolve: expected 1-D vector of length " ^ Int.toString n))
        else ()
      val () = checkFiniteTensor (b, "SparsePrecond.amgSolve")
    in
      if n = 0 then T.zeros dt [0]
      else if not (#isCpx h) then
        fromF64Vec (dt, amgApplyInternal (h, toF64Vec b))
      else
        fromC128Interleaved (dt, amgApplyInternal (h, toC128Interleaved b))
    end

  fun amgAsLinearOp (h : 'a amg_hierarchy) : 'a LO.t =
    let
      val dt = #dtype h
      val n =
        case Vector.sub (#levels h, 0) of
          LvlReal {n, ...} => n
        | LvlCpx {n, ...} => n
    in
      LO.fromFn dt {
        shape = (n, n),
        matvec = fn b => amgSolve (h, b),
        rmatvec = SOME (fn b => amgSolve (h, b)),
        matmat = NONE,
        rmatmat = NONE
      }
    end

  (* ---- Overlapping Additive / Restricted / Multiplicative Schwarz (`F11`) ---- *)

  type schwarz_subdomain = {
    ownedCount : int,
    extVerts : int vector,
    solve : RealVector.vector -> RealVector.vector,
    solveAdj : RealVector.vector -> RealVector.vector
  }

  type 'a schwarz_precond = {
    dtype : 'a D.dtype,
    isCpx : bool,
    n : int,
    variant : schwarz_variant,
    ncsr : num_csr,
    subdomains : schwarz_subdomain vector,
    ownerOf : int vector,
    coarseSolve : (RealVector.vector -> RealVector.vector) option,
    coarseSolveAdj : (RealVector.vector -> RealVector.vector) option
  }

  (* Symmetrized adjacency of A + A^T (excluding self-loops) stored in CSR format. *)
  fun buildSymAdj (n : int, rp : int vector, ci : int vector) : int vector * int vector =
    let
      val deg = Array.array (n, 0)
      fun countRow r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun lp k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c <> r then (
                    Array.update (deg, r, Array.sub (deg, r) + 1);
                    Array.update (deg, c, Array.sub (deg, c) + 1)
                  ) else ();
                  lp (k + 1)
                end
          in
            lp s; countRow (r + 1)
          end
      val () = countRow 0
      val rawPtr = Array.array (n + 1, 0)
      fun prefix (i, acc) =
        if i >= n then Array.update (rawPtr, n, acc)
        else (Array.update (rawPtr, i, acc); prefix (i + 1, acc + Array.sub (deg, i)))
      val () = prefix (0, 0)
      val total = Array.sub (rawPtr, n)
      val cur = Array.tabulate (n, fn i => Array.sub (rawPtr, i))
      val rawIdx = Array.array (total, 0)
      fun fillRow r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun lp k =
              if k >= e then ()
              else
                let val c = Vector.sub (ci, k)
                in
                  if c <> r then (
                    let val pr = Array.sub (cur, r)
                    in Array.update (rawIdx, pr, c); Array.update (cur, r, pr + 1) end;
                    let val pc = Array.sub (cur, c)
                    in Array.update (rawIdx, pc, r); Array.update (cur, c, pc + 1) end
                  ) else ();
                  lp (k + 1)
                end
          in
            lp s; fillRow (r + 1)
          end
      val () = fillRow 0
      (* Deduplicate each adjacency list with a stamp array. *)
      val stamp = Array.array (n, ~1)
      val adjPtr = Array.array (n + 1, 0)
      val uniqRev = ref ([] : int list)
      val uniqCount = ref 0
      fun dedupRow r =
        if r >= n then Array.update (adjPtr, n, !uniqCount)
        else
          let
            val () = Array.update (adjPtr, r, !uniqCount)
            val s = Array.sub (rawPtr, r)
            val e = Array.sub (rawPtr, r + 1)
            fun lp k =
              if k >= e then ()
              else
                let val v = Array.sub (rawIdx, k)
                in
                  if Array.sub (stamp, v) <> r then (
                    Array.update (stamp, v, r);
                    uniqRev := v :: !uniqRev;
                    uniqCount := !uniqCount + 1
                  ) else ();
                  lp (k + 1)
                end
          in
            lp s; dedupRow (r + 1)
          end
      val () = dedupRow 0
    in
      (Array.vector adjPtr, Vector.fromList (List.rev (!uniqRev)))
    end

  (* Partition vertices `verts` into `p` balanced, low-cut subdomains via recursive
     SparseOrder.rcmOrder level-set bisection on induced subgraphs. *)
  fun partitionGraph (n : int, adjPtr : int vector, adjIdx : int vector, p : int) : int vector list =
    let
      val g2l = Array.array (n, ~1)
      fun bisect (verts : int vector, k : int) : int vector list =
        let
          val m = Vector.length verts
        in
          if m = 0 then []
          else if k <= 1 orelse m <= 1 then [verts]
          else
            let
              fun mark i =
                if i >= m then ()
                else (Array.update (g2l, Vector.sub (verts, i), i); mark (i + 1))
              val () = mark 0
              (* Build induced binary CSR subgraph for SparseOrder.rcmOrder. *)
              val subRp = Array.array (m + 1, 0)
              val subCiRev = ref ([] : int list)
              val subNnz = ref 0
              fun buildSub i =
                if i >= m then Array.update (subRp, m, !subNnz)
                else
                  let
                    val u = Vector.sub (verts, i)
                    val () = Array.update (subRp, i, !subNnz)
                    val s = Vector.sub (adjPtr, u)
                    val e = Vector.sub (adjPtr, u + 1)
                    fun lp q =
                      if q >= e then ()
                      else
                        let val lv = Array.sub (g2l, Vector.sub (adjIdx, q))
                        in
                          if lv >= 0 then (
                            subCiRev := lv :: !subCiRev;
                            subNnz := !subNnz + 1
                          ) else ();
                          lp (q + 1)
                        end
                  in
                    lp s; buildSub (i + 1)
                  end
              val () = buildSub 0
              fun clear i =
                if i >= m then ()
                else (Array.update (g2l, Vector.sub (verts, i), ~1); clear (i + 1))
              val () = clear 0
              val subVals = RealVector.tabulate (!subNnz, fn _ => 1.0)
              val subMat = M.fromCsrReal {
                rows = m, cols = m,
                rowPtr = Array.vector subRp,
                colIdx = Vector.fromList (List.rev (!subCiRev)),
                values = subVals
              }
              val perm = O.rcmOrder subMat
              val k1 = k div 2
              val k2 = k - k1
              val m1 = Int.max (1, Int.min (m - 1, (m * k1 + k div 2) div k))
              val leftV = Vector.tabulate (m1, fn i => Vector.sub (verts, Vector.sub (perm, i)))
              val rightV = Vector.tabulate (m - m1, fn i => Vector.sub (verts, Vector.sub (perm, m1 + i)))
            in
              bisect (leftV, k1) @ bisect (rightV, k2)
            end
        end
      val allVerts = Vector.tabulate (n, fn i => i)
    in
      bisect (allVerts, Int.min (p, n))
    end

  fun factorLocalReal (localSolver : schwarz_local_solver, lim : L.t,
                       locMat : M.f64)
      : (RealVector.vector -> RealVector.vector) * (RealVector.vector -> RealVector.vector) =
    let
      val m = M.rows locMat
      val luOpts : SL.options = {
        ordering = O.Amd,
        btf = false,
        equilibrate = false,
        pivTol = 0.1,
        refineSteps = 0,
        limits = lim
      }
      fun makeLu () =
        let
          val fac = SL.factorize (SL.analyze luOpts locMat, locMat)
          fun slv rv = T.toRealVector (T.contiguous (SL.solveVec (fac, T.fromRealVector ([m], rv))))
          fun slvAdj rv = T.toRealVector (T.contiguous (SL.solveT (fac, T.fromRealVector ([m], rv))))
        in
          (slv, slvAdj)
        end
    in
      case localSolver of
        SchwarzLu => makeLu ()
      | SchwarzChol =>
          (let
             val cholOpts : SC.options = {
               ordering = O.Amd,
               supernodal = false,
               relaxMerge = 4,
               refineSteps = 0,
               limits = lim
             }
             val fac = SC.factorize (SC.analyze cholOpts locMat, locMat)
             fun slv rv = T.toRealVector (T.contiguous (SC.solveVec (fac, T.fromRealVector ([m], rv))))
           in
             (slv, slv)
           end
           handle E.Error {code = E.NotPositiveDefinite, ...} => makeLu ()
                | E.Error {code = E.NotSymmetric, ...} => makeLu ())
      | SchwarzIlu0 =>
          let
            val iluOp = buildIluk (D.f64, 0, extractNumCsr (false, locMat, "SparsePrecond.setupSchwarz"))
            fun slv rv = T.toRealVector (T.contiguous (LO.matvec (iluOp, T.fromRealVector ([m], rv))))
            fun slvAdj rv = T.toRealVector (T.contiguous (LO.rmatvec (iluOp, T.fromRealVector ([m], rv))))
          in
            (slv, slvAdj)
          end
    end

  fun factorLocalCpx (localSolver : schwarz_local_solver, lim : L.t,
                      locMat : M.c128)
      : (RealVector.vector -> RealVector.vector) * (RealVector.vector -> RealVector.vector) =
    let
      val m = M.rows locMat
      val luOpts : SL.options = {
        ordering = O.Amd,
        btf = false,
        equilibrate = false,
        pivTol = 0.1,
        refineSteps = 0,
        limits = lim
      }
      fun rvToC128 rv =
        T.fromVector D.c128 ([m], Vector.tabulate (m, fn i =>
          {re = RealVector.sub (rv, 2 * i), im = RealVector.sub (rv, 2 * i + 1)}))
      fun c128ToRv t = toC128Interleaved t
      fun makeLu () =
        let
          val fac = SL.factorize (SL.analyze luOpts locMat, locMat)
          fun slv rv = c128ToRv (SL.solveVec (fac, rvToC128 rv))
          fun slvAdj rv = c128ToRv (SL.solveH (fac, rvToC128 rv))
        in
          (slv, slvAdj)
        end
    in
      case localSolver of
        SchwarzLu => makeLu ()
      | SchwarzChol =>
          (let
             val cholOpts : SC.options = {
               ordering = O.Amd,
               supernodal = false,
               relaxMerge = 4,
               refineSteps = 0,
               limits = lim
             }
             val fac = SC.factorize (SC.analyze cholOpts locMat, locMat)
             fun slv rv = c128ToRv (SC.solveVec (fac, rvToC128 rv))
           in
             (slv, slv)
           end
           handle E.Error {code = E.NotPositiveDefinite, ...} => makeLu ()
                | E.Error {code = E.NotHermitian, ...} => makeLu ())
      | SchwarzIlu0 =>
          let
            val iluOp = buildIluk (D.c128, 0, extractNumCsr (true, locMat, "SparsePrecond.setupSchwarz"))
            fun slv rv = c128ToRv (LO.matvec (iluOp, rvToC128 rv))
            fun slvAdj rv = c128ToRv (LO.rmatvec (iluOp, rvToC128 rv))
          in
            (slv, slvAdj)
          end
    end

  fun setupSchwarz (opts : schwarz_options) (a : 'a M.t) : 'a schwarz_precond =
    let
      val who = "SparsePrecond.setupSchwarz"
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, who)
      val n = checkSquareMat (a, who)
      val lim = #limits opts
      val () = L.validate lim
      val pReq = #numSubdomains opts
      val ov = #overlap opts
      val () =
        if pReq < 1 then
          E.fail (E.InvalidOption, who ^ ": numSubdomains must be >= 1")
        else if ov < 0 then
          E.fail (E.InvalidOption, who ^ ": overlap must be >= 0")
        else if pReq > #maxDim lim orelse ov > #maxDim lim then
          E.fail (E.LimitExceeded, who ^ ": numSubdomains or overlap exceeds maxDim")
        else ()
      val ncsr = extractNumCsr (isCpx, a, who)
    in
      if n = 0 then
        {
          dtype = dt, isCpx = isCpx, n = 0, variant = #variant opts,
          ncsr = ncsr, subdomains = Vector.fromList [],
          ownerOf = Vector.fromList [],
          coarseSolve = NONE, coarseSolveAdj = NONE
        }
      else
        let
          val (rp, ci) =
            case ncsr of
              CsrReal {rp, ci, ...} => (rp, ci)
            | CsrCpx {rp, ci, ...} => (rp, ci)
          val (adjPtr, adjIdx) = buildSymAdj (n, rp, ci)
          val baseParts = partitionGraph (n, adjPtr, adjIdx, pReq)
          val p = List.length baseParts
          val ownerArr = Array.array (n, 0)
          fun assignOwners (k, []) = ()
            | assignOwners (k, vs :: rest) =
                (Vector.app (fn v => Array.update (ownerArr, v, k)) vs;
                 assignOwners (k + 1, rest))
          val () = assignOwners (0, baseParts)
          val ownerOf = Array.vector ownerArr

          (* Pre-check coarse matrix dense size against maxDenseBytes. *)
          val () =
            if #coarseCorrection opts andalso p > 1 then
              let
                val elemBytes = if isCpx then IntInf.fromInt 16 else IntInf.fromInt 8
                val pInf = IntInf.fromInt p
                val coarseBytes = IntInf.* (IntInf.* (pInf, pInf), elemBytes)
              in
                if IntInf.> (coarseBytes, #maxDenseBytes lim) then
                  E.fail (E.LimitExceeded,
                    who ^ ": coarse Galerkin operator exceeds maxDenseBytes")
                else ()
              end
            else ()

          (* Expand algebraic overlap and build local subdomain solvers. *)
          val stamp = Array.array (n, ~1)
          val g2l = Array.array (n, ~1)
          val totalExtRef = ref 0
          val totalLocNnzRef = ref 0
          val maxExtBudget = Int.min (#maxNnz lim, #maxFactorNnz lim)

          fun buildSub (k : int, ownedVec : int vector) : schwarz_subdomain =
            let
              val ownedCount = Vector.length ownedVec
              val extRev = ref ([] : int list)
              val frontier0 = ref ([] : int list)
              fun addOwned i =
                if i >= ownedCount then ()
                else
                  let val v = Vector.sub (ownedVec, i)
                  in
                    Array.update (stamp, v, k);
                    extRev := v :: !extRev;
                    frontier0 := v :: !frontier0;
                    addOwned (i + 1)
                  end
              val () = addOwned 0
              val extCount = ref ownedCount
              fun expandLayer (step, frontier) =
                if step >= ov orelse List.null frontier then ()
                else
                  let
                    val nextF = ref ([] : int list)
                    fun visit [] = ()
                      | visit (u :: us) =
                          let
                            val s = Vector.sub (adjPtr, u)
                            val e = Vector.sub (adjPtr, u + 1)
                            fun scan q =
                              if q >= e then ()
                              else
                                let val v = Vector.sub (adjIdx, q)
                                in
                                  if Array.sub (stamp, v) <> k then (
                                    Array.update (stamp, v, k);
                                    extRev := v :: !extRev;
                                    nextF := v :: !nextF;
                                    extCount := !extCount + 1;
                                    if !totalExtRef + !extCount > maxExtBudget then
                                      E.fail (E.LimitExceeded,
                                        who ^ ": overlapping subdomain sizes exceed limit")
                                    else ()
                                  ) else ();
                                  scan (q + 1)
                                end
                          in
                            scan s; visit us
                          end
                  in
                    visit frontier;
                    expandLayer (step + 1, !nextF)
                  end
              val () = expandLayer (0, !frontier0)
              val extVerts = Vector.fromList (List.rev (!extRev))
              val m = Vector.length extVerts
              val () = totalExtRef := !totalExtRef + m
              val () =
                if !totalExtRef > maxExtBudget then
                  E.fail (E.LimitExceeded, who ^ ": total extended subdomain vertices exceed limit")
                else ()
              (* Map global -> local indices for this subdomain. *)
              fun setMap i =
                if i >= m then ()
                else (Array.update (g2l, Vector.sub (extVerts, i), i); setMap (i + 1))
              val () = setMap 0
              fun clearMap i =
                if i >= m then ()
                else (Array.update (g2l, Vector.sub (extVerts, i), ~1); clearMap (i + 1))
            in
              case ncsr of
                CsrReal {vals, ...} =>
                  let
                    val lrp = Array.array (m + 1, 0)
                    val lciRev = ref ([] : int list)
                    val lvalRev = ref ([] : real list)
                    val lnnz = ref 0
                    fun extractRow li =
                      if li >= m then Array.update (lrp, m, !lnnz)
                      else
                        let
                          val gi = Vector.sub (extVerts, li)
                          val () = Array.update (lrp, li, !lnnz)
                          val s = Vector.sub (rp, gi)
                          val e = Vector.sub (rp, gi + 1)
                          fun scan q =
                            if q >= e then ()
                            else
                              let val lj = Array.sub (g2l, Vector.sub (ci, q))
                              in
                                if lj >= 0 then (
                                  lciRev := lj :: !lciRev;
                                  lvalRev := RealVector.sub (vals, q) :: !lvalRev;
                                  lnnz := !lnnz + 1;
                                  if !totalLocNnzRef + !lnnz > #maxFactorNnz lim then (
                                    clearMap 0;
                                    E.fail (E.LimitExceeded,
                                      who ^ ": subdomain non-zeros exceed maxFactorNnz")
                                  ) else ()
                                ) else ();
                                scan (q + 1)
                              end
                        in
                          scan s; extractRow (li + 1)
                        end
                    val () = extractRow 0
                    val () = clearMap 0
                    val () = totalLocNnzRef := !totalLocNnzRef + !lnnz
                    val locMat = M.canonicalize (M.fromCsrReal {
                      rows = m, cols = m,
                      rowPtr = Array.vector lrp,
                      colIdx = Vector.fromList (List.rev (!lciRev)),
                      values = RealVector.fromList (List.rev (!lvalRev))
                    })
                    val (slv, slvAdj) = factorLocalReal (#localSolver opts, lim, locMat)
                  in
                    {ownedCount = ownedCount, extVerts = extVerts, solve = slv, solveAdj = slvAdj}
                  end
              | CsrCpx {vals, ...} =>
                  let
                    val lrp = Array.array (m + 1, 0)
                    val lciRev = ref ([] : int list)
                    val lvalRev = ref ([] : D.complex128 list)
                    val lnnz = ref 0
                    fun extractRow li =
                      if li >= m then Array.update (lrp, m, !lnnz)
                      else
                        let
                          val gi = Vector.sub (extVerts, li)
                          val () = Array.update (lrp, li, !lnnz)
                          val s = Vector.sub (rp, gi)
                          val e = Vector.sub (rp, gi + 1)
                          fun scan q =
                            if q >= e then ()
                            else
                              let val lj = Array.sub (g2l, Vector.sub (ci, q))
                              in
                                if lj >= 0 then (
                                  lciRev := lj :: !lciRev;
                                  lvalRev := {re = RealVector.sub (vals, 2 * q),
                                              im = RealVector.sub (vals, 2 * q + 1)} :: !lvalRev;
                                  lnnz := !lnnz + 1;
                                  if !totalLocNnzRef + !lnnz > #maxFactorNnz lim then (
                                    clearMap 0;
                                    E.fail (E.LimitExceeded,
                                      who ^ ": subdomain non-zeros exceed maxFactorNnz")
                                  ) else ()
                                ) else ();
                                scan (q + 1)
                              end
                        in
                          scan s; extractRow (li + 1)
                        end
                    val () = extractRow 0
                    val () = clearMap 0
                    val () = totalLocNnzRef := !totalLocNnzRef + !lnnz
                    val locMat = M.canonicalize (M.fromCsr D.c128 {
                      rows = m, cols = m,
                      rowPtr = Array.vector lrp,
                      colIdx = Vector.fromList (List.rev (!lciRev)),
                      values = Vector.fromList (List.rev (!lvalRev))
                    })
                    val (slv, slvAdj) = factorLocalCpx (#localSolver opts, lim, locMat)
                  in
                    {ownedCount = ownedCount, extVerts = extVerts, solve = slv, solveAdj = slvAdj}
                  end
            end

          fun buildAll (k, [], acc) = Vector.fromList (List.rev acc)
            | buildAll (k, ovs :: rest, acc) =
                buildAll (k + 1, rest, buildSub (k, ovs) :: acc)
          val subs = buildAll (0, baseParts, [])

          (* Optional two-level Nicolaides/Galerkin coarse operator A_0 = P^T A P. *)
          val (coarseSolveOpt, coarseSolveAdjOpt) =
            if not (#coarseCorrection opts) orelse p <= 1 then (NONE, NONE)
            else
              case ncsr of
                CsrReal {vals, ...} =>
                  let
                    val cArr = RealArray.array (p * p, 0.0)
                    fun accumRow r =
                      if r >= n then ()
                      else
                        let
                          val pr = Vector.sub (ownerOf, r)
                          val s = Vector.sub (rp, r)
                          val e = Vector.sub (rp, r + 1)
                          fun lp q =
                            if q >= e then ()
                            else
                              let
                                val pc = Vector.sub (ownerOf, Vector.sub (ci, q))
                                val idx = pr * p + pc
                              in
                                RealArray.update (cArr, idx,
                                  RealArray.sub (cArr, idx) + RealVector.sub (vals, q));
                                lp (q + 1)
                              end
                        in
                          lp s; accumRow (r + 1)
                        end
                    val () = accumRow 0
                    val trips = ref ([] : (int * int * real) list)
                    fun collect (i, j) =
                      if i >= p then ()
                      else if j >= p then collect (i + 1, 0)
                      else
                        let val v = RealArray.sub (cArr, i * p + j)
                        in
                          if Real.abs v > 0.0 then trips := (i, j, v) :: !trips else ();
                          collect (i, j + 1)
                        end
                    val () = collect (0, 0)
                    val a0 = M.fromTripletsWithLimits lim D.f64 {rows = p, cols = p, entries = !trips}
                  in
                    (let
                       val (slv, slvAdj) = factorLocalReal (SchwarzLu, lim, a0)
                     in
                       (SOME slv, SOME slvAdj)
                     end
                     handle E.Error {code = E.SingularMatrix, ...} => (NONE, NONE))
                  end
              | CsrCpx {vals, ...} =>
                  let
                    val cArr = RealArray.array (2 * p * p, 0.0)
                    fun accumRow r =
                      if r >= n then ()
                      else
                        let
                          val pr = Vector.sub (ownerOf, r)
                          val s = Vector.sub (rp, r)
                          val e = Vector.sub (rp, r + 1)
                          fun lp q =
                            if q >= e then ()
                            else
                              let
                                val pc = Vector.sub (ownerOf, Vector.sub (ci, q))
                                val idx = 2 * (pr * p + pc)
                              in
                                RealArray.update (cArr, idx,
                                  RealArray.sub (cArr, idx) + RealVector.sub (vals, 2 * q));
                                RealArray.update (cArr, idx + 1,
                                  RealArray.sub (cArr, idx + 1) + RealVector.sub (vals, 2 * q + 1));
                                lp (q + 1)
                              end
                        in
                          lp s; accumRow (r + 1)
                        end
                    val () = accumRow 0
                    val trips = ref ([] : (int * int * D.complex128) list)
                    fun collect (i, j) =
                      if i >= p then ()
                      else if j >= p then collect (i + 1, 0)
                      else
                        let
                          val idx = 2 * (i * p + j)
                          val re = RealArray.sub (cArr, idx)
                          val im = RealArray.sub (cArr, idx + 1)
                        in
                          if Real.abs re > 0.0 orelse Real.abs im > 0.0 then
                            trips := (i, j, {re = re, im = im}) :: !trips
                          else ();
                          collect (i, j + 1)
                        end
                    val () = collect (0, 0)
                    val a0 = M.fromTripletsWithLimits lim D.c128 {rows = p, cols = p, entries = !trips}
                  in
                    (let
                       val (slv, slvAdj) = factorLocalCpx (SchwarzLu, lim, a0)
                     in
                       (SOME slv, SOME slvAdj)
                     end
                     handle E.Error {code = E.SingularMatrix, ...} => (NONE, NONE))
                  end
        in
          {
            dtype = dt, isCpx = isCpx, n = n, variant = #variant opts,
            ncsr = ncsr, subdomains = subs, ownerOf = ownerOf,
            coarseSolve = coarseSolveOpt, coarseSolveAdj = coarseSolveAdjOpt
          }
        end
    end

  fun schwarzSubdomains (sp : 'a schwarz_precond) : int =
    Vector.length (#subdomains sp)

  fun schwarzSubdomainSizes (sp : 'a schwarz_precond) : {owned : int, extended : int} list =
    List.tabulate (Vector.length (#subdomains sp), fn k =>
      let val sd = Vector.sub (#subdomains sp, k)
      in {owned = #ownedCount sd, extended = Vector.length (#extVerts sd)} end)

  fun schwarzSpMV (ncsr : num_csr, x : RealVector.vector) : RealVector.vector =
    case ncsr of
      CsrReal {n, rp, ci, vals} =>
        RealVector.tabulate (n, fn r =>
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun lp (q, acc) =
              if q >= e then acc
              else lp (q + 1, acc + RealVector.sub (vals, q) * RealVector.sub (x, Vector.sub (ci, q)))
          in
            lp (s, 0.0)
          end)
    | CsrCpx {n, rp, ci, vals} =>
        let
          val out = RealArray.array (2 * n, 0.0)
          fun row r =
            if r >= n then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun lp (q, sr, si) =
                  if q >= e then (sr, si)
                  else
                    let
                      val c = Vector.sub (ci, q)
                      val ar = RealVector.sub (vals, 2 * q)
                      val ai = RealVector.sub (vals, 2 * q + 1)
                      val xr = RealVector.sub (x, 2 * c)
                      val xi = RealVector.sub (x, 2 * c + 1)
                    in
                      lp (q + 1, sr + ar * xr - ai * xi, si + ar * xi + ai * xr)
                    end
                val (sr, si) = lp (s, 0.0, 0.0)
              in
                RealArray.update (out, 2 * r, sr);
                RealArray.update (out, 2 * r + 1, si);
                row (r + 1)
              end
          val () = row 0
        in
          RealArray.vector out
        end

  fun schwarzApplyInternal (sp : 'a schwarz_precond, adj : bool, b : RealVector.vector) : RealVector.vector =
    let
      val n = #n sp
      val isCpx = #isCpx sp
      val subs = #subdomains sp
      val p = Vector.length subs
      val ownerOf = #ownerOf sp
      val len = if isCpx then 2 * n else n
      val out = RealArray.array (len, 0.0)

      fun applyCoarse (slvC : RealVector.vector -> RealVector.vector, rVec : RealVector.vector)
          : RealVector.vector =
        if not isCpx then
          let
            val rc = RealArray.array (p, 0.0)
            fun restr i =
              if i >= n then ()
              else
                let val k = Vector.sub (ownerOf, i)
                in RealArray.update (rc, k, RealArray.sub (rc, k) + RealVector.sub (rVec, i)); restr (i + 1) end
            val () = restr 0
            val ec = slvC (RealArray.vector rc)
          in
            RealVector.tabulate (n, fn i => RealVector.sub (ec, Vector.sub (ownerOf, i)))
          end
        else
          let
            val rc = RealArray.array (2 * p, 0.0)
            fun restr i =
              if i >= n then ()
              else
                let val k = Vector.sub (ownerOf, i)
                in
                  RealArray.update (rc, 2 * k, RealArray.sub (rc, 2 * k) + RealVector.sub (rVec, 2 * i));
                  RealArray.update (rc, 2 * k + 1, RealArray.sub (rc, 2 * k + 1) + RealVector.sub (rVec, 2 * i + 1));
                  restr (i + 1)
                end
            val () = restr 0
            val ec = slvC (RealArray.vector rc)
            val y = RealArray.array (2 * n, 0.0)
            fun prol i =
              if i >= n then ()
              else
                let val k = Vector.sub (ownerOf, i)
                in
                  RealArray.update (y, 2 * i, RealVector.sub (ec, 2 * k));
                  RealArray.update (y, 2 * i + 1, RealVector.sub (ec, 2 * k + 1));
                  prol (i + 1)
                end
            val () = prol 0
          in
            RealArray.vector y
          end

      fun scatterAdd (extVerts : int vector, count : int, sol : RealVector.vector) : unit =
        if not isCpx then
          let
            fun lp j =
              if j >= count then ()
              else
                let val gi = Vector.sub (extVerts, j)
                in
                  RealArray.update (out, gi, RealArray.sub (out, gi) + RealVector.sub (sol, j));
                  lp (j + 1)
                end
          in lp 0 end
        else
          let
            fun lp j =
              if j >= count then ()
              else
                let val gi = Vector.sub (extVerts, j)
                in
                  RealArray.update (out, 2 * gi, RealArray.sub (out, 2 * gi) + RealVector.sub (sol, 2 * j));
                  RealArray.update (out, 2 * gi + 1, RealArray.sub (out, 2 * gi + 1) + RealVector.sub (sol, 2 * j + 1));
                  lp (j + 1)
                end
          in lp 0 end

      fun gather (extVerts : int vector, src : RealVector.vector) : RealVector.vector =
        let val m = Vector.length extVerts
        in
          if not isCpx then
            RealVector.tabulate (m, fn j => RealVector.sub (src, Vector.sub (extVerts, j)))
          else
            let
              val arr = RealArray.array (2 * m, 0.0)
              fun lp j =
                if j >= m then ()
                else
                  let val gi = Vector.sub (extVerts, j)
                  in
                    RealArray.update (arr, 2 * j, RealVector.sub (src, 2 * gi));
                    RealArray.update (arr, 2 * j + 1, RealVector.sub (src, 2 * gi + 1));
                    lp (j + 1)
                  end
              val () = lp 0
            in RealArray.vector arr end
        end

      val coarseOpt = if adj then #coarseSolveAdj sp else #coarseSolve sp
    in
      case #variant sp of
        SchwarzAdditive =>
          let
            val () =
              case coarseOpt of
                SOME slvC =>
                  let val y0 = applyCoarse (slvC, b)
                  in RealArray.copyVec {src = y0, dst = out, di = 0} end
              | NONE => ()
            fun loopSub k =
              if k >= p then ()
              else
                let
                  val sd = Vector.sub (subs, k)
                  val ev = #extVerts sd
                  val locRhs = gather (ev, b)
                  val locSol = (if adj then #solveAdj sd else #solve sd) locRhs
                in
                  scatterAdd (ev, Vector.length ev, locSol);
                  loopSub (k + 1)
                end
            val () = loopSub 0
          in
            RealArray.vector out
          end
      | SchwarzRestricted =>
          let
            (* Two-level multiplicative coarse correction when coarse solver is enabled. *)
            val rWork =
              case (coarseOpt, adj) of
                (SOME slvC, false) =>
                  let
                    val y0 = applyCoarse (slvC, b)
                    val () = RealArray.copyVec {src = y0, dst = out, di = 0}
                    val ay0 = schwarzSpMV (#ncsr sp, y0)
                  in
                    RealVector.tabulate (len, fn i => RealVector.sub (b, i) - RealVector.sub (ay0, i))
                  end
              | (SOME slvC, true) =>
                  let val y0 = applyCoarse (slvC, b)
                  in RealArray.copyVec {src = y0, dst = out, di = 0}; b end
              | (NONE, _) => b
            fun loopSub k =
              if k >= p then ()
              else
                let
                  val sd = Vector.sub (subs, k)
                  val ev = #extVerts sd
                  val locRhs = gather (ev, rWork)
                  val locSol = (if adj then #solveAdj sd else #solve sd) locRhs
                in
                  scatterAdd (ev, #ownedCount sd, locSol);
                  loopSub (k + 1)
                end
            val () = loopSub 0
          in
            RealArray.vector out
          end
      | SchwarzMultiplicative =>
          let
            val () =
              case coarseOpt of
                SOME slvC =>
                  let val y0 = applyCoarse (slvC, b)
                  in RealArray.copyVec {src = y0, dst = out, di = 0} end
              | NONE => ()
            fun localResid (ev : int vector) : RealVector.vector =
              let val m = Vector.length ev
              in
                case #ncsr sp of
                  CsrReal {rp, ci, vals, ...} =>
                    RealVector.tabulate (m, fn j =>
                      let
                        val gi = Vector.sub (ev, j)
                        val s = Vector.sub (rp, gi)
                        val e = Vector.sub (rp, gi + 1)
                        fun lp (q, acc) =
                          if q >= e then acc
                          else lp (q + 1, acc + RealVector.sub (vals, q) * RealArray.sub (out, Vector.sub (ci, q)))
                      in
                        RealVector.sub (b, gi) - lp (s, 0.0)
                      end)
                | CsrCpx {rp, ci, vals, ...} =>
                    let
                      val arr = RealArray.array (2 * m, 0.0)
                      fun lpJ j =
                        if j >= m then ()
                        else
                          let
                            val gi = Vector.sub (ev, j)
                            val s = Vector.sub (rp, gi)
                            val e = Vector.sub (rp, gi + 1)
                            fun lp (q, sr, si) =
                              if q >= e then (sr, si)
                              else
                                let
                                  val c = Vector.sub (ci, q)
                                  val ar = RealVector.sub (vals, 2 * q)
                                  val ai = RealVector.sub (vals, 2 * q + 1)
                                  val xr = RealArray.sub (out, 2 * c)
                                  val xi = RealArray.sub (out, 2 * c + 1)
                                in
                                  lp (q + 1, sr + ar * xr - ai * xi, si + ar * xi + ai * xr)
                                end
                            val (sr, si) = lp (s, 0.0, 0.0)
                          in
                            RealArray.update (arr, 2 * j, RealVector.sub (b, 2 * gi) - sr);
                            RealArray.update (arr, 2 * j + 1, RealVector.sub (b, 2 * gi + 1) - si);
                            lpJ (j + 1)
                          end
                      val () = lpJ 0
                    in RealArray.vector arr end
              end
            fun sweep k =
              if k >= p then ()
              else
                let
                  val idx = if adj then p - 1 - k else k
                  val sd = Vector.sub (subs, idx)
                  val ev = #extVerts sd
                  val locRhs = localResid ev
                  val locSol = (if adj then #solveAdj sd else #solve sd) locRhs
                in
                  scatterAdd (ev, Vector.length ev, locSol);
                  sweep (k + 1)
                end
            val () = sweep 0
          in
            RealArray.vector out
          end
    end

  fun schwarzSolve (sp : 'a schwarz_precond, b : 'a T.t) : 'a T.t =
    let
      val dt = #dtype sp
      val () = S.checkSameDtype (dt, T.dtype b)
      val n = #n sp
      val () =
        if T.rank b <> 1 orelse T.size b <> n then
          E.fail (E.DimensionMismatch,
            "SparsePrecond.schwarzSolve: expected 1-D vector of length " ^ Int.toString n)
        else ()
      val () = checkFiniteTensor (b, "SparsePrecond.schwarzSolve")
    in
      if n = 0 then T.zeros dt [0]
      else if not (#isCpx sp) then
        fromF64Vec (dt, schwarzApplyInternal (sp, false, toF64Vec b))
      else
        fromC128Interleaved (dt, schwarzApplyInternal (sp, false, toC128Interleaved b))
    end

  fun schwarzAsLinearOp (sp : 'a schwarz_precond) : 'a LO.t =
    let
      val dt = #dtype sp
      val n = #n sp
      fun applyAdj b =
        let
          val () = S.checkSameDtype (dt, T.dtype b)
          val () =
            if T.rank b <> 1 orelse T.size b <> n then
              E.fail (E.DimensionMismatch,
                "SparsePrecond.schwarzAsLinearOp: expected 1-D vector of length " ^ Int.toString n)
            else ()
          val () = checkFiniteTensor (b, "SparsePrecond.schwarzAsLinearOp")
        in
          if n = 0 then T.zeros dt [0]
          else if not (#isCpx sp) then
            fromF64Vec (dt, schwarzApplyInternal (sp, true, toF64Vec b))
          else
            fromC128Interleaved (dt, schwarzApplyInternal (sp, true, toC128Interleaved b))
        end
    in
      LO.fromFn dt {
        shape = (n, n),
        matvec = fn b => schwarzSolve (sp, b),
        rmatvec = SOME applyAdj,
        matmat = NONE,
        rmatmat = NONE
      }
    end

  (* ---- Unified Preconditioner Builder ---- *)

  fun build (spec : precond_spec) (a : 'a M.t) : 'a LO.t =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype (dt, "SparsePrecond.build")
      val n = checkSquareMat (a, "SparsePrecond.build")
    in
      case spec of
        PrecondNone =>
          let val _ = extractNumCsr (isCpx, a, "SparsePrecond.build")
          in LO.identity dt n end
      | PrecondJacobi =>
          buildJacobi (dt, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondBlockJacobi bsz =>
          buildBlockJacobi (dt, bsz, isCpx, a)
      | PrecondSor w =>
          buildSorOrSsor (dt, false, w, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondSsor w =>
          buildSorOrSsor (dt, true, w, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIc0 =>
          buildIc0OrMic (dt, false, 0.0, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondMic {diagShift} =>
          buildIc0OrMic (dt, true, diagShift, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIct {dropTol, fillFactor, diagShift} =>
          buildIct (dt, dropTol, fillFactor, diagShift, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIlu0 =>
          buildIluk (dt, 0, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIluk {level} =>
          buildIluk (dt, level, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIlut {dropTol, fillFactor} =>
          buildIlutOrIlutp (dt, dropTol, fillFactor, NONE, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondIlutp {dropTol, fillFactor, pivTol} =>
          buildIlutOrIlutp (dt, dropTol, fillFactor, SOME pivTol, extractNumCsr (isCpx, a, "SparsePrecond.build"))
      | PrecondChebyshev opts =>
          let val _ = extractNumCsr (isCpx, a, "SparsePrecond.build")
          in buildChebyshev opts (LO.fromSparse a) end
      | PrecondSpai {maxFill, eps} =>
          buildSpai (dt, maxFill, eps, isCpx, a)
      | PrecondAmg opts =>
          amgAsLinearOp (setupAmg opts a)
      | PrecondSchwarz opts =>
          schwarzAsLinearOp (setupSchwarz opts a)
    end
end
