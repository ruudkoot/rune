(* Point-in-time market environment separating forward bumpable quotes and
   calibrated curves/surfaces from immutable historical fixings, paired with
   PSD correlation matrices (Higham 2002 repair), Sha256 component fingerprints,
   and selective incremental recalibration on factor bumps
   (docs/plans/lib/finance.md, M4). *)

(* Implements: MARKET *)
structure Market :> MARKET =
struct
  (* ---- Persistent Ordered Maps (lib/collections) ---- *)

  structure CcyMap = FinanceUtil.CurrencyMap
  structure CcySet = FinanceUtil.CurrencySet

  type ccy_pair = Money.currency * Money.currency

  structure CcyPairMap = OrdMapFn (
    struct
      type ord_key = ccy_pair
      fun compare ((a1, b1), (a2, b2)) =
        case Money.compareCurrency (a1, a2) of
          EQUAL => Money.compareCurrency (b1, b2)
        | ord => ord
    end)

  structure FixingKeyMap = OrdMapFn (
    struct
      type ord_key = string * CivilDate.t
      fun compare ((id1, d1), (id2, d2)) =
        case String.compare (id1, id2) of
          EQUAL => CivilDate.compare (d1, d2)
        | ord => ord
    end)

  (* ---- Public Types ---- *)

  type default_info = {defaultDate : CivilDate.t, realizedRecovery : real}

  type fixings = {
    rates : real FixingKeyMap.map,
    defaults : default_info StringMap.map
  }

  type correlation_matrix = {
    factors : string vector,
    indexMap : int StringMap.map,
    mat : Tensor.f64,
    chol : Tensor.f64,
    digest : string
  }

  type discrete_dividend = {exDate : CivilDate.t, cashAmount : real}

  type equity_data = {
    ticker : string,
    currency : Money.currency,
    spot : real,
    dividendYield : real,
    discreteDividends : discrete_dividend list,
    discountCurveId : string,
    volSurfaceId : string
  }

  datatype bump_value =
      ShiftAbsolute of real
    | ShiftRelative of real
    | OverrideValue of real

  datatype yield_recipe =
      DiscountRecipe of {
        id : string,
        currency : Money.currency,
        dayCount : BusinessCalendar.day_count,
        interp : YieldCurve.interp_kind,
        helpers : YieldCurve.rate_helper list
      }
    | ProjectionRecipe of {
        id : string,
        currency : Money.currency,
        dayCount : BusinessCalendar.day_count,
        interp : YieldCurve.interp_kind,
        discountCurveId : string,
        helpers : YieldCurve.rate_helper list
      }

  type credit_recipe = {
    entityId : string,
    currency : Money.currency,
    recoveryRate : real,
    discountCurveId : string,
    quotes : CreditCurve.cds_quote list
  }

  type fx_entry = {
    base : Money.currency,
    quote : Money.currency,
    rate : real
  }

  type t = {
    asOf : CivilDate.t,
    yieldCurves : YieldCurve.t StringMap.map,
    yieldRecipes : yield_recipe StringMap.map,
    ccyDiscCurves : string CcyMap.map,
    fxSpots : fx_entry CcyPairMap.map,
    equities : equity_data StringMap.map,
    volSurfaces : VolSurface.t StringMap.map,
    volDigests : string StringMap.map,
    creditCurves : CreditCurve.t StringMap.map,
    creditRecipes : credit_recipe StringMap.map,
    corr : correlation_matrix
  }

  (* ---- Constants & Basic Validation ---- *)

  val maxCorrDim : int = 512
  val maxHighamIters : int = 10000

  fun failExn (whereName : string, msg : string) : exn =
    let val full = "Market." ^ whereName ^ ": " ^ msg
    in FinanceError.Error {code = FinanceUtil.classifyCode (FinanceError.InvalidAmount, full), message = full} end

  fun fail (whereName : string, msg : string) : 'a =
    raise (failExn (whereName, msg))

  val checkFinite = FinanceUtil.checkFinite failExn
  val checkPosFinite = FinanceUtil.checkPosFinite failExn
  val checkNonEmpty = FinanceUtil.checkNonEmpty failExn
  val clamp = FinanceUtil.clamp
  val fmtDateIso = CalendarFormat.toIsoDate

  fun fmtCanonReal (v : real) : string =
    let
      val clean = if Real.== (v, 0.0) then 0.0 else v
    in
      Real.fmt (StringCvt.SCI (SOME 16)) clean
    end

  val sha256Parts = FinanceUtil.sha256Parts

  fun canonCcyPair (b : Money.currency, q : Money.currency) : ccy_pair =
    case Money.compareCurrency (b, q) of
      GREATER => (q, b)
    | _ => (b, q)

  (* ---- Historical Fixings ---- *)

  val emptyFixings : fixings = {
    rates = FixingKeyMap.empty,
    defaults = StringMap.empty
  }

  fun addFixing (fx : fixings, indexId : string, date : CivilDate.t, value : real) : fixings =
    let
      val _ = checkNonEmpty ("addFixing", "indexId", indexId)
      val v = checkFinite ("addFixing", "value", value)
    in
      {
        rates = FixingKeyMap.insert (#rates fx, (indexId, date), v),
        defaults = #defaults fx
      }
    end

  fun addFixings (fx : fixings, indexId : string, rows : (CivilDate.t * real) list) : fixings =
    let
      val _ = checkNonEmpty ("addFixings", "indexId", indexId)
    in
      List.foldl (fn ((d, v), acc) => addFixing (acc, indexId, d, v)) fx rows
    end

  fun lookupFixing (fx : fixings, indexId : string, date : CivilDate.t) : real option =
    FixingKeyMap.find (#rates fx, (indexId, date))

  fun requireFixing (fx : fixings, indexId : string, date : CivilDate.t) : real =
    case lookupFixing (fx, indexId, date) of
      SOME v => v
    | NONE => fail ("requireFixing", "missing historical fixing for " ^ indexId ^ " on " ^ fmtDateIso date)

  fun recordDefault (
      fx : fixings,
      entityId : string,
      info as {defaultDate, realizedRecovery} : default_info
    ) : fixings =
    let
      val _ = checkNonEmpty ("recordDefault", "entityId", entityId)
      val _ = checkFinite ("recordDefault", "realizedRecovery", realizedRecovery)
      val () =
        if realizedRecovery < 0.0 orelse realizedRecovery > 1.0 then
          fail ("recordDefault", "realizedRecovery must be in [0.0, 1.0]")
        else ()
    in
      {
        rates = #rates fx,
        defaults = StringMap.insert (#defaults fx, entityId, {defaultDate = defaultDate, realizedRecovery = realizedRecovery})
      }
    end

  fun lookupDefault (fx : fixings, entityId : string) : default_info option =
    StringMap.find (#defaults fx, entityId)

  (* ---- Correlation Matrix: Lapack.eigh, Higham (2002), Lapack.cholesky / LQ PSD factor ---- *)

  fun buildFactorIndexMap (whereName : string, factors : string vector) : int StringMap.map =
    let
      val n = Vector.length factors
      val () =
        if n > maxCorrDim then
          fail (whereName, "factor count " ^ Int.toString n ^ " exceeds maxCorrDim (" ^ Int.toString maxCorrDim ^ ")")
        else ()
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val f = checkNonEmpty (whereName, "factor", Vector.sub (factors, i))
          in
            case StringMap.find (acc, f) of
              SOME _ => fail (whereName, "duplicate factor name: " ^ f)
            | NONE => go (i + 1, StringMap.insert (acc, f, i))
          end
    in
      go (0, StringMap.empty)
    end

  fun hashCorrelation (factors : string vector, mat : Tensor.f64) : string =
    let
      val n = Vector.length factors
      fun collectFactors (i, acc) =
        if i >= n then acc
        else collectFactors (i + 1, "|" :: Vector.sub (factors, i) :: acc)
      fun collectMat (i, j, acc) =
        if i >= n then acc
        else if j >= n then collectMat (i + 1, 0, acc)
        else collectMat (i, j + 1, "," :: fmtCanonReal (Tensor.get (mat, [i, j])) :: acc)
      val parts = List.rev (collectMat (0, 0, collectFactors (0, ["CM|", Int.toString n])))
    in
      sha256Parts parts
    end

  fun psdLowerFactor (mat : Tensor.f64) : Tensor.f64 =
    let
      val n = Tensor.dim (mat, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        Lapack.cholesky {uplo = Lapack.Lower} mat
        handle TensorError.TensorError _ =>
          let
            val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} mat
            val sqrts = Tensor.sqrt (Tensor.maximum (values, Tensor.scalar TensorDtype.f64 0.0))
            val b = Tensor.mul (vectors, Tensor.reshape (sqrts, [1, n]))
            val {l, ...} = Lapack.lq {mode = Lapack.QrROnly} b
          in
            Tensor.tril (l, 0)
          end
    end

  fun makeCorrObject (factors : string vector, idxMap : int StringMap.map, mat : Tensor.f64) : correlation_matrix =
    let
      val chol = psdLowerFactor mat
      val digest = hashCorrelation (factors, mat)
    in
      {
        factors = factors,
        indexMap = idxMap,
        mat = mat,
        chol = chol,
        digest = digest
      }
    end

  fun identityCorrelation (factors : string vector) : correlation_matrix =
    let
      val idxMap = buildFactorIndexMap ("identityCorrelation", factors)
      val n = Vector.length factors
      val mat = Tensor.identity TensorDtype.f64 n
      val digest = hashCorrelation (factors, mat)
    in
      {
        factors = factors,
        indexMap = idxMap,
        mat = mat,
        chol = mat,
        digest = digest
      }
    end

  fun correlationFromMatrix (factors : string vector, mat : Tensor.f64) : correlation_matrix =
    let
      val whereName = "correlationFromMatrix"
      val n = Vector.length factors
      val idxMap = buildFactorIndexMap (whereName, factors)
      val () =
        if Tensor.shape mat <> [n, n] then
          fail (whereName, "matrix dimensions do not match factor vector length")
        else ()
    in
      if n = 0 then identityCorrelation factors
      else
        let
          val sArr : real Array.array = Array.array (n * n, 0.0)
          fun validateAndCopy (i, j) =
            if i >= n then ()
            else if j >= n then validateAndCopy (i + 1, 0)
            else
              let
                val aij = checkFinite (whereName, "entry", Tensor.get (mat, [i, j]))
              in
                if i = j then
                  if Real.abs (aij - 1.0) > 1.0e~10 then
                    fail (whereName, "diagonal entry must equal 1.0")
                  else (Array.update (sArr, i * n + i, 1.0); validateAndCopy (i, j + 1))
                else if j > i then
                  let
                    val aji = checkFinite (whereName, "entry", Tensor.get (mat, [j, i]))
                  in
                    if Real.abs (aij - aji) > 1.0e~10 then
                      fail (whereName, "correlation matrix must be symmetric")
                    else if Real.abs aij > 1.0 + 1.0e~10 orelse Real.abs aji > 1.0 + 1.0e~10 then
                      fail (whereName, "correlation entries must lie in [-1.0, 1.0]")
                    else
                      let
                        val sym = clamp (0.5 * (aij + aji), ~1.0, 1.0)
                      in
                        Array.update (sArr, i * n + j, sym);
                        Array.update (sArr, j * n + i, sym);
                        validateAndCopy (i, j + 1)
                      end
                  end
                else validateAndCopy (i, j + 1)
              end
          val () = validateAndCopy (0, 0)
          val symMat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array.sub (sArr, i * n + j) | _ => 0.0)
          val {values = vals, ...} = Lapack.eigh {uplo = Lapack.Lower} symMat
          val minEig = Tensor.get (vals, [0])
          val () =
            if not (Real.isFinite minEig) orelse minEig < ~1.0e~10 then
              fail (whereName, "correlation matrix is not positive semidefinite (min eigenvalue " ^ fmtCanonReal minEig ^ ")")
            else ()
        in
          makeCorrObject (factors, idxMap, symMat)
        end
    end

  fun nearestCorrelationMatrix
      ({maxIters, tol} : {maxIters : int, tol : real})
      (factors : string vector, mat : Tensor.f64) : correlation_matrix =
    let
      val whereName = "nearestCorrelationMatrix"
      val n = Vector.length factors
      val idxMap = buildFactorIndexMap (whereName, factors)
      val () =
        if maxIters < 1 orelse maxIters > maxHighamIters then
          fail (whereName, "maxIters must be in 1.." ^ Int.toString maxHighamIters)
        else if not (Real.isFinite tol) orelse tol <= 0.0 then
          fail (whereName, "tol must be finite and strictly positive")
        else if Tensor.shape mat <> [n, n] then
          fail (whereName, "matrix dimensions do not match factor vector length")
        else ()
    in
      if n = 0 then identityCorrelation factors
      else if n = 1 then
        let
          val _ = checkFinite (whereName, "entry", Tensor.get (mat, [0, 0]))
        in
          identityCorrelation factors
        end
      else
        let
          (* Symmetrize input matrix A0 = 0.5 * (A + A^T) and verify all entries are finite. *)
          val yArr : real Array.array = Array.array (n * n, 0.0)
          fun initY (i, j) =
            if i >= n then ()
            else if j >= n then initY (i + 1, 0)
            else
              let
                val aij = checkFinite (whereName, "entry", Tensor.get (mat, [i, j]))
                val aji = checkFinite (whereName, "entry", Tensor.get (mat, [j, i]))
                val s = 0.5 * (aij + aji)
              in
                Array.update (yArr, i * n + j, s);
                initY (i, j + 1)
              end
          val () = initY (0, 0)

          val dsArr : real Array.array = Array.array (n * n, 0.0)
          val rArr : real Array.array = Array.array (n * n, 0.0)
          val xArr : real Array.array = Array.array (n * n, 0.0)

          (* Higham (2002) Dykstra-corrected alternating projections. *)
          fun highamLoop iter =
            if iter >= maxIters then ()
            else
              let
                (* R = symmetrize(Y - dS) *)
                fun buildR (i, j) =
                  if i >= n then ()
                  else if j >= n then buildR (i + 1, 0)
                  else
                    let
                      val ij = i * n + j
                      val ji = j * n + i
                      val v1 = Array.sub (yArr, ij) - Array.sub (dsArr, ij)
                      val v2 = Array.sub (yArr, ji) - Array.sub (dsArr, ji)
                      val sym = 0.5 * (v1 + v2)
                    in
                      Array.update (rArr, ij, sym);
                      Array.update (rArr, ji, sym);
                      buildR (i, j + 1)
                    end
                val () = buildR (0, 0)

                (* X = P_S(R) = V * diag(max(lambda, 0)) * V^T *)
                val rMat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array.sub (rArr, i * n + j) | _ => 0.0)
                val {values = vals, vectors = vMat} = Lapack.eigh {uplo = Lapack.Lower} rMat
                val posVals = Vector.tabulate (n, fn k => Real.max (0.0, Tensor.get (vals, [k])))
                fun buildX (i, j) =
                  if i >= n then ()
                  else if j >= n then buildX (i + 1, i + 1)
                  else
                    let
                      fun dot (k, acc) =
                        if k >= n then acc
                        else
                          let
                            val wk = Vector.sub (posVals, k)
                          in
                            if Real.== (wk, 0.0) then dot (k + 1, acc)
                            else
                              dot (k + 1, acc + Tensor.get (vMat, [i, k]) * wk * Tensor.get (vMat, [j, k]))
                          end
                      val xij = dot (0, 0.0)
                    in
                      Array.update (xArr, i * n + j, xij);
                      Array.update (xArr, j * n + i, xij);
                      buildX (i, j + 1)
                    end
                val () = buildX (0, 0)

                (* dS = X - R, Y_new = P_U(X), track convergence norms *)
                fun updateDsAndY (i, j, maxDiff, maxDiagErr) =
                  if i >= n then (maxDiff, maxDiagErr)
                  else if j >= n then updateDsAndY (i + 1, 0, maxDiff, maxDiagErr)
                  else
                    let
                      val idx = i * n + j
                      val xij = Array.sub (xArr, idx)
                      val rij = Array.sub (rArr, idx)
                      val yOld = Array.sub (yArr, idx)
                      val yNew = if i = j then 1.0 else xij
                      val dErr = if i = j then Real.max (maxDiagErr, Real.abs (xij - 1.0)) else maxDiagErr
                      val mDiff = Real.max (maxDiff, Real.abs (yNew - yOld))
                    in
                      Array.update (dsArr, idx, xij - rij);
                      Array.update (yArr, idx, yNew);
                      updateDsAndY (i, j + 1, mDiff, dErr)
                    end
                val (diffInf, diagErr) = updateDsAndY (0, 0, 0.0, 0.0)
              in
                if diffInf <= tol andalso diagErr <= Real.max (tol, 1.0e~12) then ()
                else highamLoop (iter + 1)
              end
          val () = highamLoop 0

          (* Guarantee exact symmetry, unit diagonal, and PSD via minimal convex shrinkage if needed. *)
          fun cleanSym (i, j) =
            if i >= n then ()
            else if j >= n then cleanSym (i + 1, i + 1)
            else if i = j then (Array.update (yArr, i * n + i, 1.0); cleanSym (i, j + 1))
            else
              let
                val v = clamp (0.5 * (Array.sub (yArr, i * n + j) + Array.sub (yArr, j * n + i)), ~1.0, 1.0)
              in
                Array.update (yArr, i * n + j, v);
                Array.update (yArr, j * n + i, v);
                cleanSym (i, j + 1)
              end
          val () = cleanSym (0, 0)

          val yMat0 = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array.sub (yArr, i * n + j) | _ => 0.0)
          val {values = finalVals, ...} = Lapack.eigh {uplo = Lapack.Lower} yMat0
          val minEig = Tensor.get (finalVals, [0])
          val finalMat =
            if minEig < ~1.0e~14 then
              let
                val alpha = clamp ((~minEig + 1.0e~13) / (1.0 - minEig), 0.0, 1.0)
                val oneMinusA = 1.0 - alpha
              in
                Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] =>
                  if i = j then 1.0 else oneMinusA * Array.sub (yArr, i * n + j) | _ => 0.0)
              end
            else yMat0
        in
          makeCorrObject (factors, idxMap, finalMat)
        end
    end

  fun correlationFactors (cm : correlation_matrix) : string vector = #factors cm
  fun correlationMatrix (cm : correlation_matrix) : Tensor.f64 = #mat cm
  fun choleskyFactor (cm : correlation_matrix) : Tensor.f64 = #chol cm

  fun parseFxFactor (f : string) : (string * string) option =
    if not (String.isPrefix "FX:" f) then NONE
    else
      let
        val body = String.extract (f, 3, NONE)
        val parts = String.fields (fn c => c = #"/") body
      in
        case parts of
          [b, q] =>
            if String.size b > 0 andalso String.size q > 0 andalso b <> q then SOME (b, q)
            else NONE
        | _ => NONE
      end

  fun isFxInverse (a : string, b : string) : bool =
    case (parseFxFactor a, parseFxFactor b) of
      (SOME (b1, q1), SOME (b2, q2)) => b1 = q2 andalso q1 = b2
    | _ => false

  fun resolveFactorIndex (idxMap : int StringMap.map, f : string) : (int * real) option =
    case StringMap.find (idxMap, f) of
      SOME i => SOME (i, 1.0)
    | NONE =>
        (case parseFxFactor f of
           SOME (b, q) =>
             (case StringMap.find (idxMap, "FX:" ^ q ^ "/" ^ b) of
                SOME i => SOME (i, ~1.0)
              | NONE => NONE)
         | NONE =>
             if String.isPrefix "EQ:" f then
               (case StringMap.find (idxMap, String.extract (f, 3, NONE)) of
                  SOME i => SOME (i, 1.0)
                | NONE => NONE)
             else if String.isPrefix "CR:" f then
               (case StringMap.find (idxMap, String.extract (f, 3, NONE)) of
                  SOME i => SOME (i, 1.0)
                | NONE => NONE)
             else
               (case StringMap.find (idxMap, "EQ:" ^ f) of
                  SOME i => SOME (i, 1.0)
                | NONE =>
                    (case StringMap.find (idxMap, "CR:" ^ f) of
                       SOME i => SOME (i, 1.0)
                     | NONE => NONE)))

  fun correlationOf (cm : correlation_matrix, factorA : string, factorB : string) : real =
    if factorA = factorB then 1.0
    else if isFxInverse (factorA, factorB) then ~1.0
    else
      case (resolveFactorIndex (#indexMap cm, factorA), resolveFactorIndex (#indexMap cm, factorB)) of
        (SOME (i, sA), SOME (j, sB)) =>
          if i = j then sA * sB
          else sA * sB * Tensor.get (#mat cm, [i, j])
      | _ => 0.0

  (* ---- Canonical Fingerprinting Helpers ---- *)

  fun dayCountTag (dc : BusinessCalendar.day_count) : string =
    case dc of
      BusinessCalendar.Act360 => "Act360"
    | BusinessCalendar.Act365Fixed => "Act365Fixed"
    | BusinessCalendar.ActActIsda => "ActActIsda"
    | BusinessCalendar.ActActIcma {frequency, refStart, refEnd} =>
        "ActActIcma:" ^ Int.toString frequency ^ ":" ^ Int.toString (CivilDate.toRataDie refStart)
        ^ ":" ^ Int.toString (CivilDate.toRataDie refEnd)
    | BusinessCalendar.Thirty360Us => "Thirty360Us"
    | BusinessCalendar.ThirtyE360Eurobond => "ThirtyE360Eurobond"
    | BusinessCalendar.ThirtyE360Isda {isMaturity} =>
        if isMaturity then "ThirtyE360Isda:T" else "ThirtyE360Isda:F"
    | BusinessCalendar.Bus252 cal => "Bus252:" ^ BusinessCalendar.name cal

  fun interpTag (ik : YieldCurve.interp_kind) : string =
    case ik of
      YieldCurve.LogLinearDiscount => "LogLinearDiscount"
    | YieldCurve.MonotonePchipZero => "MonotonePchipZero"
    | YieldCurve.LogCubicDiscount => "LogCubicDiscount"

  fun quoteTypeTag (qt : VolSurface.vol_quote_type) : string =
    case qt of
      VolSurface.LognormalBlack => "LognormalBlack"
    | VolSurface.NormalBachelier => "NormalBachelier"

  fun hashYieldCurve (c : YieldCurve.t) : string =
    let
      val pil = YieldCurve.pillars c
      val n = Vector.length pil
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val (d, df) = Vector.sub (pil, i)
          in collect (i + 1, ";" :: fmtCanonReal df :: ":" :: Int.toString (CivilDate.toRataDie d) :: acc) end
      val head = [
        "YC|", YieldCurve.id c, "|", Money.currencyCode (YieldCurve.currency c), "|",
        Int.toString (CivilDate.toRataDie (YieldCurve.asOf c)), "|",
        dayCountTag (YieldCurve.dayCount c), "|", interpTag (YieldCurve.interp c), "|",
        Int.toString n, "|"
      ]
    in
      sha256Parts (head @ List.rev (collect (0, [])))
    end

  fun hashCreditCurve (cc : CreditCurve.t) : string =
    let
      val ks = CreditCurve.knots cc
      val n = Vector.length ks
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val (d, lam) = Vector.sub (ks, i)
          in collect (i + 1, ";" :: fmtCanonReal lam :: ":" :: Int.toString (CivilDate.toRataDie d) :: acc) end
      val head = [
        "CC|", CreditCurve.entityId cc, "|", Money.currencyCode (CreditCurve.currency cc), "|",
        Int.toString (CivilDate.toRataDie (CreditCurve.asOf cc)), "|",
        fmtCanonReal (CreditCurve.recoveryRate cc), "|", Int.toString n, "|"
      ]
    in
      sha256Parts (head @ List.rev (collect (0, [])))
    end

  val blackProbeExpiries : real list = [0.08333333333333333, 0.25, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0, 7.0, 10.0]
  val blackProbeK : real list = [~0.5, ~0.25, ~0.1, ~0.05, 0.0, 0.05, 0.1, 0.25, 0.5]
  val normalProbeExpiries : real list = [0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0]
  val normalProbeOffsets : real list = [~0.01, ~0.005, 0.0, 0.005, 0.01]

  fun hashVolSurface (s : VolSurface.t) : string =
    let
      val qt = VolSurface.quoteType s
      val head = [
        "VS|", VolSurface.id s, "|",
        Int.toString (CivilDate.toRataDie (VolSurface.asOf s)), "|",
        dayCountTag (VolSurface.dayCount s), "|", quoteTypeTag qt, "|"
      ]
      val samplesRev =
        case qt of
          VolSurface.LognormalBlack =>
            List.foldl (fn (t, accT) =>
              List.foldl (fn (k, accK) =>
                let
                  val v = VolSurface.impliedVolBlack s {expiry = t, forward = 1.0, strike = Math.exp k}
                in
                  "," :: fmtCanonReal v :: accK
                end) accT blackProbeK) [] blackProbeExpiries
        | VolSurface.NormalBachelier =>
            List.foldl (fn (t, accT) =>
              List.foldl (fn (dk, accK) =>
                let
                  val v =
                    (VolSurface.impliedVolNormal s {expiry = t, forward = 0.05, strike = 0.05 + dk})
                    handle FinanceError.Error _ =>
                      VolSurface.impliedVolNormal s {expiry = t, forward = 0.05, strike = 0.05}
                in
                  "," :: fmtCanonReal v :: accK
                end) accT normalProbeOffsets) [] normalProbeExpiries
    in
      sha256Parts (head @ List.rev samplesRev)
    end

  fun sortDividends (ds : discrete_dividend list) : discrete_dividend list =
    ListSort.sort (fn (a, b) =>
      case CivilDate.compare (#exDate a, #exDate b) of
        EQUAL => Real.compare (#cashAmount a, #cashAmount b)
      | ord => ord) ds

  fun hashDividends (ticker : string, divYield : real, divs : discrete_dividend list) : string =
    let
      val sorted = sortDividends divs
      val parts = List.foldl (fn ({exDate, cashAmount}, acc) =>
        ";" :: fmtCanonReal cashAmount :: ":" :: Int.toString (CivilDate.toRataDie exDate) :: acc)
        [] sorted
    in
      sha256Parts (["DIV|", ticker, "|", fmtCanonReal divYield, "|"] @ List.rev parts)
    end

  fun hashEquity (eq : equity_data) : string =
    let
      val sorted = sortDividends (#discreteDividends eq)
      val divParts = List.foldl (fn ({exDate, cashAmount}, acc) =>
        ";" :: fmtCanonReal cashAmount :: ":" :: Int.toString (CivilDate.toRataDie exDate) :: acc)
        [] sorted
    in
      sha256Parts ([
        "EQ|", #ticker eq, "|", Money.currencyCode (#currency eq), "|",
        fmtCanonReal (#spot eq), "|", fmtCanonReal (#dividendYield eq), "|",
        #discountCurveId eq, "|", #volSurfaceId eq, "|"
      ] @ List.rev divParts)
    end

  (* ---- Market Construction & Accessors ---- *)

  val emptyCorr : correlation_matrix = identityCorrelation (Vector.fromList [])

  fun empty (anchor : CivilDate.t) : t = {
    asOf = anchor,
    yieldCurves = StringMap.empty,
    yieldRecipes = StringMap.empty,
    ccyDiscCurves = CcyMap.empty,
    fxSpots = CcyPairMap.empty,
    equities = StringMap.empty,
    volSurfaces = StringMap.empty,
    volDigests = StringMap.empty,
    creditCurves = StringMap.empty,
    creditRecipes = StringMap.empty,
    corr = emptyCorr
  }

  fun asOf (m : t) : CivilDate.t = #asOf m

  fun withYieldCurve (m : t, curve : YieldCurve.t) : t =
    let
      val cid = checkNonEmpty ("withYieldCurve", "curveId", YieldCurve.id curve)
    in
      {
        asOf = #asOf m,
        yieldCurves = StringMap.insert (#yieldCurves m, cid, curve),
        yieldRecipes = StringMap.remove (#yieldRecipes m, cid),
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun yieldCurve (m : t, curveId : string) : YieldCurve.t =
    case StringMap.find (#yieldCurves m, curveId) of
      SOME c => c
    | NONE => fail ("yieldCurve", "yield curve not found: " ^ curveId)

  fun withBootstrappedDiscountCurve (
      m : t,
      spec as {id, currency, dayCount, interp, helpers} : {
        id : string,
        currency : Money.currency,
        dayCount : BusinessCalendar.day_count,
        interp : YieldCurve.interp_kind,
        helpers : YieldCurve.rate_helper list
      }
    ) : t =
    let
      val cid = checkNonEmpty ("withBootstrappedDiscountCurve", "id", id)
      val curve = YieldCurve.bootstrapDiscount {
        id = cid,
        currency = currency,
        asOf = #asOf m,
        dayCount = dayCount,
        interp = interp,
        helpers = helpers
      }
      val recipe = DiscountRecipe spec
    in
      {
        asOf = #asOf m,
        yieldCurves = StringMap.insert (#yieldCurves m, cid, curve),
        yieldRecipes = StringMap.insert (#yieldRecipes m, cid, recipe),
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun checkNoCurveCycle (recipes : yield_recipe StringMap.map, targetId : string, parentId : string) : unit =
    let
      val maxSteps = StringMap.size recipes + 2
      fun walk (cur : string, steps : int) : unit =
        if cur = targetId then
          fail ("withBootstrappedProjectionCurve", "dependency cycle detected involving yield curve " ^ targetId)
        else if steps > maxSteps then
          fail ("withBootstrappedProjectionCurve", "dependency cycle detected involving yield curve " ^ targetId)
        else
          case StringMap.find (recipes, cur) of
            SOME (ProjectionRecipe r) => walk (#discountCurveId r, steps + 1)
          | _ => ()
    in
      walk (parentId, 0)
    end

  fun withBootstrappedProjectionCurve (
      m : t,
      spec as {id, currency, dayCount, interp, discountCurveId, helpers} : {
        id : string,
        currency : Money.currency,
        dayCount : BusinessCalendar.day_count,
        interp : YieldCurve.interp_kind,
        discountCurveId : string,
        helpers : YieldCurve.rate_helper list
      }
    ) : t =
    let
      val cid = checkNonEmpty ("withBootstrappedProjectionCurve", "id", id)
      val discCurve =
        case StringMap.find (#yieldCurves m, discountCurveId) of
          SOME c => c
        | NONE => fail ("withBootstrappedProjectionCurve", "missing discount curve: " ^ discountCurveId)
      val () = checkNoCurveCycle (#yieldRecipes m, cid, discountCurveId)
      val curve = YieldCurve.bootstrapProjection {
        id = cid,
        currency = currency,
        asOf = #asOf m,
        dayCount = dayCount,
        interp = interp,
        discountCurve = discCurve,
        helpers = helpers
      }
      val recipe = ProjectionRecipe spec
    in
      {
        asOf = #asOf m,
        yieldCurves = StringMap.insert (#yieldCurves m, cid, curve),
        yieldRecipes = StringMap.insert (#yieldRecipes m, cid, recipe),
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun withCurrencyDiscountCurve (m : t, ccy : Money.currency, curveId : string) : t =
    let
      val _ =
        case StringMap.find (#yieldCurves m, curveId) of
          SOME _ => ()
        | NONE => fail ("withCurrencyDiscountCurve", "yield curve not found: " ^ curveId)
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = CcyMap.insert (#ccyDiscCurves m, ccy, curveId),
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun discountCurveForCurrency (m : t, ccy : Money.currency) : YieldCurve.t =
    case CcyMap.find (#ccyDiscCurves m, ccy) of
      SOME cid => yieldCurve (m, cid)
    | NONE => fail ("discountCurveForCurrency", "no default discount curve registered for " ^ Money.currencyCode ccy)

  (* ---- FX Spot Graph & Forward ---- *)

  fun withFxSpot (m : t, base : Money.currency, quote : Money.currency, rate : real) : t =
    let
      val () =
        if base = quote then
          fail ("withFxSpot", "base and quote currency must differ (" ^ Money.currencyCode base ^ ")")
        else ()
      val r = checkPosFinite ("withFxSpot", "rate", rate)
      val key = canonCcyPair (base, quote)
      val entry : fx_entry = {base = base, quote = quote, rate = r}
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = CcyPairMap.insert (#fxSpots m, key, entry),
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun hubRank (c : Money.currency) : int =
    let val code = Money.currencyCode c
    in
      if code = "USD" then 0
      else if code = "EUR" then 1
      else 2
    end

  fun cmpHubCcy (a : Money.currency, b : Money.currency) : order =
    case Int.compare (hubRank a, hubRank b) of
      EQUAL => Money.compareCurrency (a, b)
    | ord => ord

  fun fxSpot (m : t, base : Money.currency, quote : Money.currency) : real =
    if base = quote then 1.0
    else
      case CcyPairMap.find (#fxSpots m, canonCcyPair (base, quote)) of
        SOME {base = b, quote = _, rate = r} =>
          if b = base then r else 1.0 / r
      | NONE =>
          let
            (* Build adjacency list sorted by deterministic hub preference (USD, EUR, lexicographic). *)
            val edges = CcyPairMap.toList (#fxSpots m)
            fun addAdj (adj, fromC, toC, mult) =
              let
                val cur = case CcyMap.find (adj, fromC) of SOME xs => xs | NONE => []
              in
                CcyMap.insert (adj, fromC, (toC, mult) :: cur)
              end
            val adjRaw =
              List.foldl (fn ((_, {base = b, quote = q, rate = r}), acc) =>
                addAdj (addAdj (acc, b, q, r), q, b, 1.0 / r)) CcyMap.empty edges
            fun neighborsOf c =
              case CcyMap.find (adjRaw, c) of
                NONE => []
              | SOME xs => ListSort.sort (fn ((c1, _), (c2, _)) => cmpHubCcy (c1, c2)) xs

            fun bfs (q : (Money.currency * real) Queue.t, visited : CcySet.set) : real =
              case Queue.dequeue q of
                NONE =>
                  fail ("fxSpot", "no FX path connecting " ^ Money.currencyCode base ^ " and " ^ Money.currencyCode quote)
              | SOME ((curC, curRate), restQ) =>
                  if curC = quote then curRate
                  else
                    let
                      val nbrs = neighborsOf curC
                      val (q', vis') =
                        List.foldl (fn ((nxt, mult), (qAcc, vAcc)) =>
                          if CcySet.member (vAcc, nxt) then (qAcc, vAcc)
                          else (Queue.enqueue (qAcc, (nxt, curRate * mult)), CcySet.add (vAcc, nxt)))
                          (restQ, visited) nbrs
                    in
                      bfs (q', vis')
                    end
            val startVis = CcySet.singleton base
            val startQ = Queue.enqueue (Queue.empty, (base, 1.0))
          in
            checkPosFinite ("fxSpot", "crossRate", bfs (startQ, startVis))
          end

  fun fxForward (m : t, base : Money.currency, quote : Money.currency, maturity : CivilDate.t) : real =
    if base = quote then 1.0
    else
      let
        val s = fxSpot (m, base, quote)
      in
        if CivilDate.compare (maturity, #asOf m) <> GREATER then s
        else
          let
            val pBase = YieldCurve.discount (discountCurveForCurrency (m, base), maturity)
            val pQuote = YieldCurve.discount (discountCurveForCurrency (m, quote), maturity)
          in
            checkPosFinite ("fxForward", "forward", s * pBase / pQuote)
          end
      end

  (* ---- Equity & Forward ---- *)

  fun withEquity (m : t, eq : equity_data) : t =
    let
      val tkr = checkNonEmpty ("withEquity", "ticker", #ticker eq)
      val _ = checkPosFinite ("withEquity", "spot", #spot eq)
      val _ = checkFinite ("withEquity", "dividendYield", #dividendYield eq)
      val () =
        List.app (fn {cashAmount, ...} =>
          let val a = checkFinite ("withEquity", "discreteDividend.cashAmount", cashAmount)
          in if a < 0.0 then fail ("withEquity", "discrete dividend cashAmount must be >= 0.0") else () end)
          (#discreteDividends eq)
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = StringMap.insert (#equities m, tkr, eq),
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun equity (m : t, ticker : string) : equity_data =
    case StringMap.find (#equities m, ticker) of
      SOME eq => eq
    | NONE => fail ("equity", "equity not found: " ^ ticker)

  fun equityForward (m : t, ticker : string, maturity : CivilDate.t) : real =
    let
      val eq = equity (m, ticker)
    in
      if CivilDate.compare (maturity, #asOf m) <> GREATER then #spot eq
      else
        let
          val disc = yieldCurve (m, #discountCurveId eq)
          val t = YieldCurve.yearFrac (disc, maturity)
          val pT = YieldCurve.discount (disc, maturity)
          val anchor = #asOf m
          val pvDivs =
            List.foldl (fn ({exDate, cashAmount}, acc) =>
              if CivilDate.compare (exDate, anchor) = GREATER
                 andalso CivilDate.compare (exDate, maturity) <> GREATER
              then acc + cashAmount * YieldCurve.discount (disc, exDate)
              else acc) 0.0 (#discreteDividends eq)
          val fwd = (#spot eq * Math.exp (~(#dividendYield eq) * t) - pvDivs) / pT
        in
          checkPosFinite ("equityForward", "forward", fwd)
        end
    end

  (* ---- Volatility Surfaces ---- *)

  fun withVolSurface (m : t, surf : VolSurface.t) : t =
    let
      val sid = checkNonEmpty ("withVolSurface", "surfaceId", VolSurface.id surf)
      val dig = hashVolSurface surf
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = StringMap.insert (#volSurfaces m, sid, surf),
        volDigests = StringMap.insert (#volDigests m, sid, dig),
        creditCurves = #creditCurves m,
        creditRecipes = #creditRecipes m,
        corr = #corr m
      }
    end

  fun volSurface (m : t, surfaceId : string) : VolSurface.t =
    case StringMap.find (#volSurfaces m, surfaceId) of
      SOME s => s
    | NONE => fail ("volSurface", "vol surface not found: " ^ surfaceId)

  (* ---- Credit Curves ---- *)

  fun withCreditCurve (m : t, cc : CreditCurve.t) : t =
    let
      val eid = checkNonEmpty ("withCreditCurve", "entityId", CreditCurve.entityId cc)
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = StringMap.insert (#creditCurves m, eid, cc),
        creditRecipes = StringMap.remove (#creditRecipes m, eid),
        corr = #corr m
      }
    end

  fun withBootstrappedCreditCurve (
      m : t,
      spec as {entityId, currency, recoveryRate, discountCurveId, quotes} : credit_recipe
    ) : t =
    let
      val eid = checkNonEmpty ("withBootstrappedCreditCurve", "entityId", entityId)
      val disc =
        case StringMap.find (#yieldCurves m, discountCurveId) of
          SOME c => c
        | NONE => fail ("withBootstrappedCreditCurve", "missing discount curve: " ^ discountCurveId)
      val cc = CreditCurve.bootstrapCds {
        entityId = eid,
        currency = currency,
        asOf = #asOf m,
        recoveryRate = recoveryRate,
        discountCurve = disc,
        quotes = quotes
      }
    in
      {
        asOf = #asOf m,
        yieldCurves = #yieldCurves m,
        yieldRecipes = #yieldRecipes m,
        ccyDiscCurves = #ccyDiscCurves m,
        fxSpots = #fxSpots m,
        equities = #equities m,
        volSurfaces = #volSurfaces m,
        volDigests = #volDigests m,
        creditCurves = StringMap.insert (#creditCurves m, eid, cc),
        creditRecipes = StringMap.insert (#creditRecipes m, eid, spec),
        corr = #corr m
      }
    end

  fun creditCurve (m : t, entityId : string) : CreditCurve.t =
    case StringMap.find (#creditCurves m, entityId) of
      SOME cc => cc
    | NONE => fail ("creditCurve", "credit curve not found: " ^ entityId)

  (* ---- Correlations on Market ---- *)

  fun withCorrelations (m : t, cm : correlation_matrix) : t = {
    asOf = #asOf m,
    yieldCurves = #yieldCurves m,
    yieldRecipes = #yieldRecipes m,
    ccyDiscCurves = #ccyDiscCurves m,
    fxSpots = #fxSpots m,
    equities = #equities m,
    volSurfaces = #volSurfaces m,
    volDigests = #volDigests m,
    creditCurves = #creditCurves m,
    creditRecipes = #creditRecipes m,
    corr = cm
  }

  fun correlations (m : t) : correlation_matrix = #corr m

  (* ---- Risk Factors Enumeration ---- *)

  fun helperTenorLabel (h : YieldCurve.rate_helper) : string =
    case h of
      YieldCurve.DepositHelper r => #tenorLabel r
    | YieldCurve.FraHelper r => #tenorLabel r
    | YieldCurve.OisSwapHelper r => #tenorLabel r
    | YieldCurve.IborSwapHelper r => #tenorLabel r
    | YieldCurve.ZeroBondHelper r => #tenorLabel r
    | YieldCurve.CouponBondHelper r => #tenorLabel r

  fun riskFactors (m : t) : Money.risk_factor_key list =
    let
      val rateFactors =
        StringMap.foldli (fn (cid, _, acc) =>
          case StringMap.find (#yieldRecipes m, cid) of
            SOME (DiscountRecipe r) =>
              List.foldl (fn (h, a) => Money.RatePillar {curveId = cid, tenor = helperTenorLabel h} :: a)
                acc (#helpers r)
          | SOME (ProjectionRecipe r) =>
              List.foldl (fn (h, a) => Money.RatePillar {curveId = cid, tenor = helperTenorLabel h} :: a)
                acc (#helpers r)
          | NONE => Money.RatePillar {curveId = cid, tenor = "ALL"} :: acc)
          [] (#yieldCurves m)

      val fxFactors =
        CcyPairMap.foldli (fn (_, {base, quote, ...}, acc) =>
          Money.FxSpotFactor {base = base, quote = quote} :: acc)
          rateFactors (#fxSpots m)

      val eqFactors =
        StringMap.foldli (fn (tkr, _, acc) =>
          Money.EquitySpotFactor {ticker = tkr} :: Money.DividendFactor {ticker = tkr} :: acc)
          fxFactors (#equities m)

      val volFactors =
        StringMap.foldli (fn (sid, _, acc) =>
          Money.VolFactor {surfaceId = sid, expiry = "ALL", strikeOrDelta = "ALL"} :: acc)
          eqFactors (#volSurfaces m)

      val creditFactors =
        StringMap.foldli (fn (eid, _, acc) =>
          case StringMap.find (#creditRecipes m, eid) of
            SOME r =>
              List.foldl (fn (q, a) => Money.CreditPillar {entityId = eid, tenor = #tenorLabel q} :: a)
                acc (#quotes r)
          | NONE => Money.CreditPillar {entityId = eid, tenor = "ALL"} :: acc)
          volFactors (#creditCurves m)

      val fs = #factors (#corr m)
      val nCorr = Vector.length fs
      fun addCorrPairs (i, j, acc) =
        if i >= nCorr then acc
        else if j >= nCorr then addCorrPairs (i + 1, i + 2, acc)
        else
          addCorrPairs (i, j + 1,
            Money.CorrelationFactor {factorA = Vector.sub (fs, i), factorB = Vector.sub (fs, j)} :: acc)
      val allFactors = addCorrPairs (0, 1, creditFactors)
    in
      ListSort.sortUnique Money.compareRiskFactor allFactors
    end

  (* ---- Sha256 Fingerprints ---- *)

  fun componentFingerprint (m : t, id : Money.market_id) : string =
    case id of
      Money.YieldCurveId cid =>
        (case StringMap.find (#yieldCurves m, cid) of
           SOME c => hashYieldCurve c
         | NONE => sha256Parts ["YC|MISSING|", cid])
    | Money.CreditCurveId eid =>
        (case StringMap.find (#creditCurves m, eid) of
           SOME cc => hashCreditCurve cc
         | NONE => sha256Parts ["CC|MISSING|", eid])
    | Money.VolSurfaceId sid =>
        (case StringMap.find (#volDigests m, sid) of
           SOME dig => dig
         | NONE => sha256Parts ["VS|MISSING|", sid])
    | Money.FxSpotId (b, q) =>
        if b = q then sha256Parts ["FX|SAME|", Money.currencyCode b]
        else
          let
            val rateOpt = (SOME (fxSpot (m, b, q))) handle FinanceError.Error _ => NONE
          in
            case rateOpt of
              SOME r => sha256Parts ["FX|", Money.currencyCode b, "/", Money.currencyCode q, "|", fmtCanonReal r]
            | NONE => sha256Parts ["FX|MISSING|", Money.currencyCode b, "/", Money.currencyCode q]
          end
    | Money.EquitySpotId tkr =>
        (case StringMap.find (#equities m, tkr) of
           SOME eq => hashEquity eq
         | NONE => sha256Parts ["EQ|MISSING|", tkr])
    | Money.DividendCurveId tkr =>
        (case StringMap.find (#equities m, tkr) of
           SOME eq => hashDividends (tkr, #dividendYield eq, #discreteDividends eq)
         | NONE => sha256Parts ["DIV|MISSING|", tkr])
    | Money.CorrelationMatrixId => #digest (#corr m)

  fun fingerprint (m : t) : string =
    let
      val ccyParts =
        List.rev (CcyMap.foldli (fn (ccy, cid, acc) =>
          ";" :: cid :: "=" :: Money.currencyCode ccy :: acc) [] (#ccyDiscCurves m))
      val ycParts =
        List.rev (StringMap.foldli (fn (cid, c, acc) =>
          ";" :: hashYieldCurve c :: "=" :: cid :: acc) [] (#yieldCurves m))
      val fxParts =
        List.rev (CcyPairMap.foldli (fn (_, {base, quote, rate}, acc) =>
          ";" :: fmtCanonReal rate :: "=" :: Money.currencyCode quote :: "/" :: Money.currencyCode base :: acc)
          [] (#fxSpots m))
      val eqParts =
        List.rev (StringMap.foldli (fn (tkr, eq, acc) =>
          ";" :: hashEquity eq :: "=" :: tkr :: acc) [] (#equities m))
      val vsParts =
        List.rev (StringMap.foldli (fn (sid, dig, acc) =>
          ";" :: dig :: "=" :: sid :: acc) [] (#volDigests m))
      val ccParts =
        List.rev (StringMap.foldli (fn (eid, cc, acc) =>
          ";" :: hashCreditCurve cc :: "=" :: eid :: acc) [] (#creditCurves m))
    in
      sha256Parts (
        ["MKT|", Int.toString (CivilDate.toRataDie (#asOf m)), "|CCY|"]
        @ ccyParts
        @ ["|YC|"] @ ycParts
        @ ["|FX|"] @ fxParts
        @ ["|EQ|"] @ eqParts
        @ ["|VS|"] @ vsParts
        @ ["|CC|"] @ ccParts
        @ ["|CM|", #digest (#corr m)]
      )
    end

  (* ---- Selective Bumping & Dependency Propagation ---- *)

  fun isParallelTag (s : string) : bool =
    s = "ALL" orelse s = "PARALLEL" orelse s = "*"

  fun applyScalarBump (whereName : string, cur : real, bump : bump_value) : real =
    case bump of
      ShiftAbsolute dx => checkFinite (whereName, "bumpedValue", cur + checkFinite (whereName, "ShiftAbsolute", dx))
    | ShiftRelative rel =>
        let val r = checkFinite (whereName, "ShiftRelative", rel)
        in checkFinite (whereName, "bumpedValue", cur * (1.0 + r)) end
    | OverrideValue v => checkFinite (whereName, "OverrideValue", v)

  fun bumpRateHelper (whereName : string, h : YieldCurve.rate_helper, bump : bump_value) : YieldCurve.rate_helper =
    case h of
      YieldCurve.DepositHelper {tenorLabel, startDate, maturity, rate, dayCount} =>
        YieldCurve.DepositHelper {
          tenorLabel = tenorLabel,
          startDate = startDate,
          maturity = maturity,
          rate = applyScalarBump (whereName, rate, bump),
          dayCount = dayCount
        }
    | YieldCurve.FraHelper {tenorLabel, startDate, endDate, rate, dayCount} =>
        YieldCurve.FraHelper {
          tenorLabel = tenorLabel,
          startDate = startDate,
          endDate = endDate,
          rate = applyScalarBump (whereName, rate, bump),
          dayCount = dayCount
        }
    | YieldCurve.OisSwapHelper {tenorLabel, schedule, fixedRate, fixedDayCount, floatDayCount} =>
        YieldCurve.OisSwapHelper {
          tenorLabel = tenorLabel,
          schedule = schedule,
          fixedRate = applyScalarBump (whereName, fixedRate, bump),
          fixedDayCount = fixedDayCount,
          floatDayCount = floatDayCount
        }
    | YieldCurve.IborSwapHelper {tenorLabel, fixedSchedule, floatSchedule, fixedRate, fixedDayCount, floatDayCount} =>
        YieldCurve.IborSwapHelper {
          tenorLabel = tenorLabel,
          fixedSchedule = fixedSchedule,
          floatSchedule = floatSchedule,
          fixedRate = applyScalarBump (whereName, fixedRate, bump),
          fixedDayCount = fixedDayCount,
          floatDayCount = floatDayCount
        }
    | YieldCurve.ZeroBondHelper {tenorLabel, maturity, pricePct} =>
        YieldCurve.ZeroBondHelper {
          tenorLabel = tenorLabel,
          maturity = maturity,
          pricePct = checkPosFinite (whereName, "pricePct", applyScalarBump (whereName, pricePct, bump))
        }
    | YieldCurve.CouponBondHelper {tenorLabel, schedule, couponRate, dirtyPricePct, dayCount} =>
        YieldCurve.CouponBondHelper {
          tenorLabel = tenorLabel,
          schedule = schedule,
          couponRate = couponRate,
          dirtyPricePct = checkPosFinite (whereName, "dirtyPricePct", applyScalarBump (whereName, dirtyPricePct, bump)),
          dayCount = dayCount
        }

  fun hasBondHelper (hs : YieldCurve.rate_helper list) : bool =
    List.exists (fn h =>
      case h of
        YieldCurve.ZeroBondHelper _ => true
      | YieldCurve.CouponBondHelper _ => true
      | _ => false) hs

  fun bumpPrebuiltYieldCurve (c : YieldCurve.t, bump : bump_value) : YieldCurve.t =
    case bump of
      ShiftAbsolute dx =>
        YieldCurve.parallelShiftBps (c, checkFinite ("applyBump", "ShiftAbsolute", dx) * 10000.0)
    | ShiftRelative rel =>
        let
          val r = checkFinite ("applyBump", "ShiftRelative", rel)
          val pil = YieldCurve.pillars c
          val newPil = Vector.map (fn (d, df) =>
            let
              val t = YieldCurve.yearFrac (c, d)
              val z = YieldCurve.zeroRateAtTime (c, t)
              val zNew = z * (1.0 + r)
              val dfNew = checkPosFinite ("applyBump", "discountFactor", Math.exp (~zNew * t))
            in
              (d, dfNew)
            end) pil
        in
          YieldCurve.fromDiscountFactors {
            id = YieldCurve.id c,
            currency = YieldCurve.currency c,
            asOf = YieldCurve.asOf c,
            dayCount = YieldCurve.dayCount c,
            interp = YieldCurve.interp c,
            pillars = newPil
          }
        end
    | OverrideValue v =>
        YieldCurve.flat {
          id = YieldCurve.id c,
          currency = YieldCurve.currency c,
          asOf = YieldCurve.asOf c,
          continuousRate = checkFinite ("applyBump", "OverrideValue", v),
          dayCount = YieldCurve.dayCount c
        }

  fun propagateYieldCurveDirty (
      anchor : CivilDate.t,
      ycs0 : YieldCurve.t StringMap.map,
      yRecs : yield_recipe StringMap.map,
      ccs0 : CreditCurve.t StringMap.map,
      cRecs : credit_recipe StringMap.map,
      initialDirtyYield : string
    ) : YieldCurve.t StringMap.map * CreditCurve.t StringMap.map * Money.market_id_set =
    let
      val dirtyY0 = StringSet.singleton initialDirtyYield
      val rebuilt0 = StringSet.singleton initialDirtyYield
      val maxWaves = StringMap.size yRecs + 1

      fun propagateProj (wave, ycs, dirtyY, rebuilt) =
        if wave > maxWaves then (ycs, dirtyY)
        else
          let
            val (ycsNext, dirtyNext, rebuiltNext, changed) =
              StringMap.foldli (fn (cid, recp, (ym, dm, rm, chg)) =>
                case recp of
                  DiscountRecipe _ => (ym, dm, rm, chg)
                | ProjectionRecipe {id, currency, dayCount, interp, discountCurveId, helpers} =>
                    let
                      val parentDirty = StringSet.member (dm, discountCurveId)
                      val alreadyDone = StringSet.member (rm, cid)
                    in
                      if parentDirty andalso not alreadyDone then
                        let
                          val discCurve =
                            case StringMap.find (ym, discountCurveId) of
                              SOME c => c
                            | NONE => fail ("applyBump", "missing discount curve " ^ discountCurveId)
                          val newProj = YieldCurve.bootstrapProjection {
                            id = id,
                            currency = currency,
                            asOf = anchor,
                            dayCount = dayCount,
                            interp = interp,
                            discountCurve = discCurve,
                            helpers = helpers
                          }
                        in
                          (StringMap.insert (ym, cid, newProj),
                           StringSet.add (dm, cid),
                           StringSet.add (rm, cid),
                           true)
                        end
                      else (ym, dm, rm, chg)
                    end) (ycs, dirtyY, rebuilt, false) yRecs
          in
            if changed then propagateProj (wave + 1, ycsNext, dirtyNext, rebuiltNext)
            else (ycsNext, dirtyNext)
          end

      val (ycsFinal, dirtyYFinal) = propagateProj (0, ycs0, dirtyY0, rebuilt0)

      val (ccsFinal, dirtyCreditIds) =
        StringMap.foldli (fn (eid, {entityId, currency, recoveryRate, discountCurveId, quotes}, (cm, idAcc)) =>
          if not (StringSet.member (dirtyYFinal, discountCurveId)) then (cm, idAcc)
          else
            let
              val discCurve =
                case StringMap.find (ycsFinal, discountCurveId) of
                  SOME c => c
                | NONE => fail ("applyBump", "missing discount curve " ^ discountCurveId)
              val newCc = CreditCurve.bootstrapCds {
                entityId = entityId,
                currency = currency,
                asOf = anchor,
                recoveryRate = recoveryRate,
                discountCurve = discCurve,
                quotes = quotes
              }
            in
              (StringMap.insert (cm, eid, newCc),
               Money.CreditCurveId eid :: idAcc)
            end) (ccs0, []) cRecs

      val dirtyYieldIds =
        StringSet.foldl (fn (cid, acc) => Money.YieldCurveId cid :: acc) dirtyCreditIds dirtyYFinal
    in
      (ycsFinal, ccsFinal, Money.idsFromList dirtyYieldIds)
    end

  fun parseExpiryYears (s : string) : real option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val last = String.sub (s, n - 1)
          val prefix = String.substring (s, 0, n - 1)
        in
          case last of
            #"Y" => (case Real.fromString prefix of SOME v => if Real.isFinite v andalso v > 0.0 then SOME v else NONE | NONE => NONE)
          | #"M" => (case Real.fromString prefix of SOME v => if Real.isFinite v andalso v > 0.0 then SOME (v / 12.0) else NONE | NONE => NONE)
          | #"W" => (case Real.fromString prefix of SOME v => if Real.isFinite v andalso v > 0.0 then SOME (v / 52.0) else NONE | NONE => NONE)
          | #"D" => (case Real.fromString prefix of SOME v => if Real.isFinite v andalso v > 0.0 then SOME (v / 365.0) else NONE | NONE => NONE)
          | _ =>
              (case Real.fromString s of
                 SOME v => if Real.isFinite v andalso v > 0.0 then SOME v else NONE
               | NONE => NONE)
        end
    end

  fun parseStrikeCoord (isBlack : bool, s : string) : real option =
    if s = "ATM" then SOME 0.0
    else if s = "25P" orelse s = "-25D" then SOME (if isBlack then ~0.10 else ~0.005)
    else if s = "25C" orelse s = "25D" then SOME (if isBlack then 0.10 else 0.005)
    else if s = "10P" orelse s = "-10D" then SOME (if isBlack then ~0.20 else ~0.01)
    else if s = "10C" orelse s = "10D" then SOME (if isBlack then 0.20 else 0.01)
    else
      case Real.fromString s of
        SOME v =>
          if Real.isFinite v andalso (not isBlack orelse Real.abs v <= 20.0) then SOME v
          else NONE
      | NONE => NONE

  fun insertSortedUniqueReal (x : real, xs : real list) : real list =
    case xs of
      [] => [x]
    | h :: t =>
        if Real.abs (x - h) <= 1.0e~9 then h :: t
        else if x < h then x :: h :: t
        else h :: insertSortedUniqueReal (x, t)

  fun rebuildVolGrid (
      s : VolSurface.t,
      newAsOf : CivilDate.t,
      expList : real list,
      coordList : real list,
      transform : real * real * real -> real
    ) : VolSurface.t =
    let
      val qt = VolSurface.quoteType s
      val expVec = Vector.fromList expList
      val coordVec = Vector.fromList coordList
      val nT = Vector.length expVec
      val nK = Vector.length coordVec
    in
      case qt of
        VolSurface.LognormalBlack =>
          let
            val fwdVec = Vector.tabulate (nT, fn _ => 1.0)
            val strikeVec = Vector.map Math.exp coordVec
            val volsVec = Vector.tabulate (nT, fn i =>
              let val ti = Vector.sub (expVec, i)
              in
                Vector.tabulate (nK, fn j =>
                  let
                    val kj = Vector.sub (coordVec, j)
                    val st = Vector.sub (strikeVec, j)
                    val v0 = VolSurface.impliedVolBlack s {expiry = ti, forward = 1.0, strike = st}
                  in
                    Real.max (1.0e~4, transform (ti, kj, v0))
                  end)
              end)
          in
            VolSurface.fromStrikeGrid {
              id = VolSurface.id s,
              asOf = newAsOf,
              dayCount = VolSurface.dayCount s,
              quoteType = VolSurface.LognormalBlack,
              expiries = expVec,
              forwards = fwdVec,
              strikes = strikeVec,
              vols = volsVec
            }
          end
      | VolSurface.NormalBachelier =>
          let
            val refFwd = 0.05
            val fwdVec = Vector.tabulate (nT, fn _ => refFwd)
            val strikeVec = Vector.map (fn dk => refFwd + dk) coordVec
            val volsVec = Vector.tabulate (nT, fn i =>
              let val ti = Vector.sub (expVec, i)
              in
                Vector.tabulate (nK, fn j =>
                  let
                    val dk = Vector.sub (coordVec, j)
                    val st = Vector.sub (strikeVec, j)
                    val v0 =
                      (VolSurface.impliedVolNormal s {expiry = ti, forward = refFwd, strike = st})
                      handle FinanceError.Error _ =>
                        VolSurface.impliedVolNormal s {expiry = ti, forward = refFwd, strike = refFwd}
                  in
                    Real.max (1.0e~4, transform (ti, dk, v0))
                  end)
              end)
          in
            VolSurface.fromStrikeGrid {
              id = VolSurface.id s,
              asOf = newAsOf,
              dayCount = VolSurface.dayCount s,
              quoteType = VolSurface.NormalBachelier,
              expiries = expVec,
              forwards = fwdVec,
              strikes = strikeVec,
              vols = volsVec
            }
          end
    end

  fun bumpVolSurface (s : VolSurface.t, expiry : string, strikeOrDelta : string, bump : bump_value) : VolSurface.t =
    let
      val expPar = isParallelTag expiry
      val strPar = isParallelTag strikeOrDelta
    in
      if expPar andalso strPar then
        case bump of
          ShiftAbsolute dv =>
            VolSurface.parallelShiftVol (s, checkFinite ("applyBump", "volShift", dv))
        | OverrideValue v =>
            let val vPos = checkPosFinite ("applyBump", "volOverride", v)
            in
              case VolSurface.quoteType s of
                VolSurface.LognormalBlack =>
                  VolSurface.flatBlack {id = VolSurface.id s, asOf = VolSurface.asOf s, dayCount = VolSurface.dayCount s, vol = vPos}
              | VolSurface.NormalBachelier =>
                  VolSurface.flatNormal {id = VolSurface.id s, asOf = VolSurface.asOf s, dayCount = VolSurface.dayCount s, normalVol = vPos}
            end
        | ShiftRelative rel =>
            let
              val r = checkFinite ("applyBump", "ShiftRelative", rel)
              val () = if 1.0 + r <= 0.0 then fail ("applyBump", "relative vol bump makes vol non-positive") else ()
              val (exps, coords) =
                case VolSurface.quoteType s of
                  VolSurface.LognormalBlack =>
                    ([0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0],
                     [~0.6, ~0.4, ~0.25, ~0.15, ~0.075, 0.0, 0.075, 0.15, 0.25, 0.4, 0.6])
                | VolSurface.NormalBachelier =>
                    ([0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0],
                     [~0.015, ~0.01, ~0.005, 0.0, 0.005, 0.01, 0.015])
            in
              rebuildVolGrid (s, VolSurface.asOf s, exps, coords, fn (_, _, v0) => v0 * (1.0 + r))
            end
      else
        let
          val () =
            case bump of
              ShiftRelative rel =>
                let val r = checkFinite ("applyBump", "ShiftRelative", rel)
                in if 1.0 + r <= 0.0 then fail ("applyBump", "relative vol bump makes vol non-positive") else () end
            | _ => ()
          val isBlack =
            case VolSurface.quoteType s of
              VolSurface.LognormalBlack => true
            | VolSurface.NormalBachelier => false
          val targetTOpt =
            if expPar then NONE
            else
              case parseExpiryYears expiry of
                SOME t => SOME t
              | NONE => fail ("applyBump", "invalid vol expiry selector: " ^ expiry)
          val targetCoordOpt =
            if strPar then NONE
            else
              case parseStrikeCoord (isBlack, strikeOrDelta) of
                SOME c => SOME c
              | NONE => fail ("applyBump", "invalid vol strikeOrDelta selector: " ^ strikeOrDelta)
          val baseExps = [0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0]
          val baseCoords =
            if isBlack then [~0.6, ~0.4, ~0.25, ~0.15, ~0.075, 0.0, 0.075, 0.15, 0.25, 0.4, 0.6]
            else [~0.015, ~0.01, ~0.005, 0.0, 0.005, 0.01, 0.015]
          val exps =
            case targetTOpt of
              NONE => baseExps
            | SOME t => insertSortedUniqueReal (t, baseExps)
          val coords =
            case targetCoordOpt of
              NONE => baseCoords
            | SOME c => insertSortedUniqueReal (c, baseCoords)
          fun matchesT ti =
            case targetTOpt of
              NONE => true
            | SOME t => Real.abs (ti - t) <= 1.0e~9
          fun matchesC ci =
            case targetCoordOpt of
              NONE => true
            | SOME c => Real.abs (ci - c) <= 1.0e~9
        in
          rebuildVolGrid (s, VolSurface.asOf s, exps, coords, fn (ti, ci, v0) =>
            if matchesT ti andalso matchesC ci then
              let val vNew = applyScalarBump ("applyBump", v0, bump)
              in
                case bump of
                  OverrideValue _ => checkPosFinite ("applyBump", "volOverride", vNew)
                | _ => Real.max (1.0e~4, vNew)
              end
            else v0)
        end
    end

  fun bumpCdsSpreadBps (spreadBps : real, bump : bump_value) : real =
    let
      val bumped =
        case bump of
          ShiftAbsolute dx => spreadBps + checkFinite ("applyBump", "ShiftAbsolute", dx) * 10000.0
        | ShiftRelative rel => spreadBps * (1.0 + checkFinite ("applyBump", "ShiftRelative", rel))
        | OverrideValue v => checkFinite ("applyBump", "OverrideValue", v) * 10000.0
    in
      checkPosFinite ("applyBump", "cdsParSpreadBps", bumped)
    end

  fun collectFxCurrencies (fxMap : fx_entry CcyPairMap.map) : Money.currency list =
    let
      val raw = CcyPairMap.foldli (fn (_, {base, quote, ...}, acc) => base :: quote :: acc) [] fxMap
    in
      ListSort.sortUnique Money.compareCurrency raw
    end

  fun applyBump (m : t, (factor : Money.risk_factor_key, bump : bump_value)) : t * Money.market_id_set =
    case factor of
      Money.RatePillar {curveId, tenor} =>
        let
          val oldCurve =
            case StringMap.find (#yieldCurves m, curveId) of
              SOME c => c
            | NONE => fail ("applyBump", "unknown yield curve: " ^ curveId)
          val (newCurve, newYRecs) =
            if isParallelTag tenor then
              case StringMap.find (#yieldRecipes m, curveId) of
                NONE => (bumpPrebuiltYieldCurve (oldCurve, bump), #yieldRecipes m)
              | SOME (DiscountRecipe r) =>
                  if hasBondHelper (#helpers r) then
                    (bumpPrebuiltYieldCurve (oldCurve, bump), #yieldRecipes m)
                  else
                    let
                      val bumpedHelpers = List.map (fn h => bumpRateHelper ("applyBump", h, bump)) (#helpers r)
                      val c' = YieldCurve.bootstrapDiscount {
                        id = #id r,
                        currency = #currency r,
                        asOf = #asOf m,
                        dayCount = #dayCount r,
                        interp = #interp r,
                        helpers = bumpedHelpers
                      }
                      val r' = DiscountRecipe {
                        id = #id r,
                        currency = #currency r,
                        dayCount = #dayCount r,
                        interp = #interp r,
                        helpers = bumpedHelpers
                      }
                    in
                      (c', StringMap.insert (#yieldRecipes m, curveId, r'))
                    end
              | SOME (ProjectionRecipe r) =>
                  if hasBondHelper (#helpers r) then
                    (bumpPrebuiltYieldCurve (oldCurve, bump), #yieldRecipes m)
                  else
                    let
                      val discCurve = yieldCurve (m, #discountCurveId r)
                      val bumpedHelpers = List.map (fn h => bumpRateHelper ("applyBump", h, bump)) (#helpers r)
                      val c' = YieldCurve.bootstrapProjection {
                        id = #id r,
                        currency = #currency r,
                        asOf = #asOf m,
                        dayCount = #dayCount r,
                        interp = #interp r,
                        discountCurve = discCurve,
                        helpers = bumpedHelpers
                      }
                      val r' = ProjectionRecipe {
                        id = #id r,
                        currency = #currency r,
                        dayCount = #dayCount r,
                        interp = #interp r,
                        discountCurveId = #discountCurveId r,
                        helpers = bumpedHelpers
                      }
                    in
                      (c', StringMap.insert (#yieldRecipes m, curveId, r'))
                    end
            else
              case StringMap.find (#yieldRecipes m, curveId) of
                NONE => fail ("applyBump", "no calibration recipe for pillar " ^ tenor ^ " on yield curve " ^ curveId)
              | SOME (DiscountRecipe r) =>
                  let
                    val (matched, bumpedHelpersRev) =
                      List.foldl (fn (h, (hit, acc)) =>
                        if helperTenorLabel h = tenor then
                          (true, bumpRateHelper ("applyBump", h, bump) :: acc)
                        else (hit, h :: acc)) (false, []) (#helpers r)
                    val () =
                      if not matched then
                        fail ("applyBump", "unknown rate pillar " ^ tenor ^ " on curve " ^ curveId)
                      else ()
                    val bumpedHelpers = List.rev bumpedHelpersRev
                    val c' = YieldCurve.bootstrapDiscount {
                      id = #id r,
                      currency = #currency r,
                      asOf = #asOf m,
                      dayCount = #dayCount r,
                      interp = #interp r,
                      helpers = bumpedHelpers
                    }
                    val r' = DiscountRecipe {
                      id = #id r,
                      currency = #currency r,
                      dayCount = #dayCount r,
                      interp = #interp r,
                      helpers = bumpedHelpers
                    }
                  in
                    (c', StringMap.insert (#yieldRecipes m, curveId, r'))
                  end
              | SOME (ProjectionRecipe r) =>
                  let
                    val (matched, bumpedHelpersRev) =
                      List.foldl (fn (h, (hit, acc)) =>
                        if helperTenorLabel h = tenor then
                          (true, bumpRateHelper ("applyBump", h, bump) :: acc)
                        else (hit, h :: acc)) (false, []) (#helpers r)
                    val () =
                      if not matched then
                        fail ("applyBump", "unknown rate pillar " ^ tenor ^ " on curve " ^ curveId)
                      else ()
                    val bumpedHelpers = List.rev bumpedHelpersRev
                    val discCurve = yieldCurve (m, #discountCurveId r)
                    val c' = YieldCurve.bootstrapProjection {
                      id = #id r,
                      currency = #currency r,
                      asOf = #asOf m,
                      dayCount = #dayCount r,
                      interp = #interp r,
                      discountCurve = discCurve,
                      helpers = bumpedHelpers
                    }
                    val r' = ProjectionRecipe {
                      id = #id r,
                      currency = #currency r,
                      dayCount = #dayCount r,
                      interp = #interp r,
                      discountCurveId = #discountCurveId r,
                      helpers = bumpedHelpers
                    }
                  in
                    (c', StringMap.insert (#yieldRecipes m, curveId, r'))
                  end

          val ycs1 = StringMap.insert (#yieldCurves m, curveId, newCurve)
          val (ycsFinal, ccsFinal, dirtyIds) =
            propagateYieldCurveDirty (#asOf m, ycs1, newYRecs, #creditCurves m, #creditRecipes m, curveId)
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = ycsFinal,
            yieldRecipes = newYRecs,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = #equities m,
            volSurfaces = #volSurfaces m,
            volDigests = #volDigests m,
            creditCurves = ccsFinal,
            creditRecipes = #creditRecipes m,
            corr = #corr m
          }
        in
          (m', dirtyIds)
        end

    | Money.FxSpotFactor {base, quote} =>
        let
          val () =
            if base = quote then
              fail ("applyBump", "FX spot bump requires distinct currencies")
            else ()
          val key = canonCcyPair (base, quote)
          val entry =
            case CcyPairMap.find (#fxSpots m, key) of
              SOME e => e
            | NONE => fail ("applyBump", "FX spot pair not registered: " ^ Money.currencyCode base ^ "/" ^ Money.currencyCode quote)
          val curRate = if #base entry = base then #rate entry else 1.0 / #rate entry
          val bumpedRate = checkPosFinite ("applyBump", "fxSpot", applyScalarBump ("applyBump", curRate, bump))
          val storedRate = if #base entry = base then bumpedRate else 1.0 / bumpedRate
          val newEntry : fx_entry = {base = #base entry, quote = #quote entry, rate = storedRate}
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = #yieldCurves m,
            yieldRecipes = #yieldRecipes m,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = CcyPairMap.insert (#fxSpots m, key, newEntry),
            equities = #equities m,
            volSurfaces = #volSurfaces m,
            volDigests = #volDigests m,
            creditCurves = #creditCurves m,
            creditRecipes = #creditRecipes m,
            corr = #corr m
          }
          val ccys = collectFxCurrencies (#fxSpots m)
          val dirtyList =
            if List.length ccys <= 32 then
              List.foldl (fn (c1, acc1) =>
                List.foldl (fn (c2, acc2) =>
                  if c1 = c2 then acc2
                  else
                    let
                      val rOld = (SOME (fxSpot (m, c1, c2))) handle FinanceError.Error _ => NONE
                      val rNew = (SOME (fxSpot (m', c1, c2))) handle FinanceError.Error _ => NONE
                    in
                      case (rOld, rNew) of
                        (SOME a, SOME b) =>
                          if Real.abs (a - b) > 1.0e~15 * Real.max (1.0, Real.abs a) then
                            Money.FxSpotId (c1, c2) :: acc2
                          else acc2
                      | _ => acc2
                    end) acc1 ccys)
                [Money.FxSpotId (base, quote), Money.FxSpotId (quote, base)] ccys
            else [Money.FxSpotId (base, quote), Money.FxSpotId (quote, base)]
        in
          (m', Money.idsFromList dirtyList)
        end

    | Money.EquitySpotFactor {ticker} =>
        let
          val eq =
            case StringMap.find (#equities m, ticker) of
              SOME e => e
            | NONE => fail ("applyBump", "unknown equity ticker: " ^ ticker)
          val newSpot = checkPosFinite ("applyBump", "equitySpot", applyScalarBump ("applyBump", #spot eq, bump))
          val eq' : equity_data = {
            ticker = #ticker eq,
            currency = #currency eq,
            spot = newSpot,
            dividendYield = #dividendYield eq,
            discreteDividends = #discreteDividends eq,
            discountCurveId = #discountCurveId eq,
            volSurfaceId = #volSurfaceId eq
          }
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = #yieldCurves m,
            yieldRecipes = #yieldRecipes m,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = StringMap.insert (#equities m, ticker, eq'),
            volSurfaces = #volSurfaces m,
            volDigests = #volDigests m,
            creditCurves = #creditCurves m,
            creditRecipes = #creditRecipes m,
            corr = #corr m
          }
        in
          (m', Money.singleId (Money.EquitySpotId ticker))
        end

    | Money.DividendFactor {ticker} =>
        let
          val eq =
            case StringMap.find (#equities m, ticker) of
              SOME e => e
            | NONE => fail ("applyBump", "unknown equity ticker: " ^ ticker)
          val newDiv = applyScalarBump ("applyBump", #dividendYield eq, bump)
          val eq' : equity_data = {
            ticker = #ticker eq,
            currency = #currency eq,
            spot = #spot eq,
            dividendYield = newDiv,
            discreteDividends = #discreteDividends eq,
            discountCurveId = #discountCurveId eq,
            volSurfaceId = #volSurfaceId eq
          }
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = #yieldCurves m,
            yieldRecipes = #yieldRecipes m,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = StringMap.insert (#equities m, ticker, eq'),
            volSurfaces = #volSurfaces m,
            volDigests = #volDigests m,
            creditCurves = #creditCurves m,
            creditRecipes = #creditRecipes m,
            corr = #corr m
          }
        in
          (m', Money.idsFromList [Money.EquitySpotId ticker, Money.DividendCurveId ticker])
        end

    | Money.VolFactor {surfaceId, expiry, strikeOrDelta} =>
        let
          val s =
            case StringMap.find (#volSurfaces m, surfaceId) of
              SOME surf => surf
            | NONE => fail ("applyBump", "unknown vol surface: " ^ surfaceId)
          val s' = bumpVolSurface (s, expiry, strikeOrDelta, bump)
          val dig' = hashVolSurface s'
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = #yieldCurves m,
            yieldRecipes = #yieldRecipes m,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = #equities m,
            volSurfaces = StringMap.insert (#volSurfaces m, surfaceId, s'),
            volDigests = StringMap.insert (#volDigests m, surfaceId, dig'),
            creditCurves = #creditCurves m,
            creditRecipes = #creditRecipes m,
            corr = #corr m
          }
        in
          (m', Money.singleId (Money.VolSurfaceId surfaceId))
        end

    | Money.CreditPillar {entityId, tenor} =>
        let
          val oldCc =
            case StringMap.find (#creditCurves m, entityId) of
              SOME cc => cc
            | NONE => fail ("applyBump", "unknown credit curve: " ^ entityId)
          fun bumpQuote (q : CreditCurve.cds_quote) : CreditCurve.cds_quote = {
            tenorLabel = #tenorLabel q,
            maturity = #maturity q,
            parSpreadBps = bumpCdsSpreadBps (#parSpreadBps q, bump),
            runningCouponBps = #runningCouponBps q,
            paymentTenor = #paymentTenor q,
            calendar = #calendar q,
            roll = #roll q,
            dayCount = #dayCount q,
            accruedOnDefault = #accruedOnDefault q
          }
          val (newCc, newCRecs) =
            if isParallelTag tenor then
              case StringMap.find (#creditRecipes m, entityId) of
                SOME r =>
                  let
                    val disc = yieldCurve (m, #discountCurveId r)
                    val bumpedQs = List.map bumpQuote (#quotes r)
                    val cc' = CreditCurve.bootstrapCds {
                      entityId = #entityId r,
                      currency = #currency r,
                      asOf = #asOf m,
                      recoveryRate = #recoveryRate r,
                      discountCurve = disc,
                      quotes = bumpedQs
                    }
                    val r' : credit_recipe = {
                      entityId = #entityId r,
                      currency = #currency r,
                      recoveryRate = #recoveryRate r,
                      discountCurveId = #discountCurveId r,
                      quotes = bumpedQs
                    }
                  in
                    (cc', StringMap.insert (#creditRecipes m, entityId, r'))
                  end
              | NONE =>
                  let
                    val cc' =
                      case bump of
                        ShiftAbsolute dx =>
                          CreditCurve.shiftHazardBps (oldCc, checkFinite ("applyBump", "ShiftAbsolute", dx) * 10000.0)
                      | ShiftRelative rel =>
                          let
                            val r = checkFinite ("applyBump", "ShiftRelative", rel)
                            val () = if 1.0 + r < 0.0 then fail ("applyBump", "negative hazard rate") else ()
                            val ks = Vector.map (fn (d, lam) => (d, Real.max (0.0, lam * (1.0 + r)))) (CreditCurve.knots oldCc)
                          in
                            CreditCurve.fromPiecewiseHazard {
                              entityId = CreditCurve.entityId oldCc,
                              currency = CreditCurve.currency oldCc,
                              asOf = CreditCurve.asOf oldCc,
                              recoveryRate = CreditCurve.recoveryRate oldCc,
                              dayCount = BusinessCalendar.Act365Fixed,
                              knots = ks
                            }
                          end
                      | OverrideValue v =>
                          let
                            val lam = checkFinite ("applyBump", "OverrideValue", v)
                            val () = if lam < 0.0 then fail ("applyBump", "negative hazard override") else ()
                          in
                            CreditCurve.flat {
                              entityId = CreditCurve.entityId oldCc,
                              currency = CreditCurve.currency oldCc,
                              asOf = CreditCurve.asOf oldCc,
                              hazardRate = lam,
                              recoveryRate = CreditCurve.recoveryRate oldCc,
                              dayCount = BusinessCalendar.Act365Fixed
                            }
                          end
                  in
                    (cc', #creditRecipes m)
                  end
            else
              case StringMap.find (#creditRecipes m, entityId) of
                NONE => fail ("applyBump", "no CDS recipe for pillar " ^ tenor ^ " on credit curve " ^ entityId)
              | SOME r =>
                  let
                    val (matched, bumpedQsRev) =
                      List.foldl (fn (q, (hit, acc)) =>
                        if #tenorLabel q = tenor then (true, bumpQuote q :: acc)
                        else (hit, q :: acc)) (false, []) (#quotes r)
                    val () =
                      if not matched then
                        fail ("applyBump", "unknown CDS pillar " ^ tenor ^ " on credit curve " ^ entityId)
                      else ()
                    val bumpedQs = List.rev bumpedQsRev
                    val disc = yieldCurve (m, #discountCurveId r)
                    val cc' = CreditCurve.bootstrapCds {
                      entityId = #entityId r,
                      currency = #currency r,
                      asOf = #asOf m,
                      recoveryRate = #recoveryRate r,
                      discountCurve = disc,
                      quotes = bumpedQs
                    }
                    val r' : credit_recipe = {
                      entityId = #entityId r,
                      currency = #currency r,
                      recoveryRate = #recoveryRate r,
                      discountCurveId = #discountCurveId r,
                      quotes = bumpedQs
                    }
                  in
                    (cc', StringMap.insert (#creditRecipes m, entityId, r'))
                  end
          val m' : t = {
            asOf = #asOf m,
            yieldCurves = #yieldCurves m,
            yieldRecipes = #yieldRecipes m,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = #equities m,
            volSurfaces = #volSurfaces m,
            volDigests = #volDigests m,
            creditCurves = StringMap.insert (#creditCurves m, entityId, newCc),
            creditRecipes = newCRecs,
            corr = #corr m
          }
        in
          (m', Money.singleId (Money.CreditCurveId entityId))
        end

    | Money.CorrelationFactor {factorA, factorB} =>
        let
          val cm = #corr m
          val (i, sA) =
            case resolveFactorIndex (#indexMap cm, factorA) of
              SOME res => res
            | NONE => fail ("applyBump", "unknown correlation factor: " ^ factorA)
          val (j, sB) =
            case resolveFactorIndex (#indexMap cm, factorB) of
              SOME res => res
            | NONE => fail ("applyBump", "unknown correlation factor: " ^ factorB)
          val () =
            if i = j then fail ("applyBump", "cannot bump diagonal/self correlation factor")
            else ()
          val oldMat = #mat cm
          val curCorr = sA * sB * Tensor.get (oldMat, [i, j])
          val rawNew = applyScalarBump ("applyBump", curCorr, bump)
          val bumpedCorr =
            case bump of
              OverrideValue _ =>
                if Real.abs rawNew > 1.0 then
                  fail ("applyBump", "correlation override outside [-1.0, 1.0]")
                else rawNew
            | _ => clamp (rawNew, ~0.999999, 0.999999)
          val storedVal = sA * sB * bumpedCorr
          val n = Vector.length (#factors cm)
          val mat' = Tensor.tabulate TensorDtype.f64 ([n, n], fn [r, c] =>
            if (r = i andalso c = j) orelse (r = j andalso c = i) then storedVal
            else Tensor.get (oldMat, [r, c]) | _ => 0.0)
          val cm' =
            (correlationFromMatrix (#factors cm, mat'))
            handle FinanceError.Error _ =>
              nearestCorrelationMatrix {maxIters = 200, tol = 1.0e~12} (#factors cm, mat')
          val m' = withCorrelations (m, cm')
        in
          (m', Money.singleId Money.CorrelationMatrixId)
        end

  (* ---- Roll Valuation Date Forward (Theta) ---- *)

  fun shiftSchedule (sched : BusinessCalendar.schedule_spec, deltaDays : int) : BusinessCalendar.schedule_spec = {
    effective = CivilDate.addDays (#effective sched, deltaDays),
    termination = CivilDate.addDays (#termination sched, deltaDays),
    tenor = #tenor sched,
    calendar = #calendar sched,
    roll = #roll sched,
    stub = #stub sched,
    endOfMonth = #endOfMonth sched,
    maxPeriods = #maxPeriods sched
  }

  fun shiftHelper (h : YieldCurve.rate_helper, deltaDays : int) : YieldCurve.rate_helper =
    case h of
      YieldCurve.DepositHelper {tenorLabel, startDate, maturity, rate, dayCount} =>
        YieldCurve.DepositHelper {
          tenorLabel = tenorLabel,
          startDate = CivilDate.addDays (startDate, deltaDays),
          maturity = CivilDate.addDays (maturity, deltaDays),
          rate = rate,
          dayCount = dayCount
        }
    | YieldCurve.FraHelper {tenorLabel, startDate, endDate, rate, dayCount} =>
        YieldCurve.FraHelper {
          tenorLabel = tenorLabel,
          startDate = CivilDate.addDays (startDate, deltaDays),
          endDate = CivilDate.addDays (endDate, deltaDays),
          rate = rate,
          dayCount = dayCount
        }
    | YieldCurve.OisSwapHelper {tenorLabel, schedule, fixedRate, fixedDayCount, floatDayCount} =>
        YieldCurve.OisSwapHelper {
          tenorLabel = tenorLabel,
          schedule = shiftSchedule (schedule, deltaDays),
          fixedRate = fixedRate,
          fixedDayCount = fixedDayCount,
          floatDayCount = floatDayCount
        }
    | YieldCurve.IborSwapHelper {tenorLabel, fixedSchedule, floatSchedule, fixedRate, fixedDayCount, floatDayCount} =>
        YieldCurve.IborSwapHelper {
          tenorLabel = tenorLabel,
          fixedSchedule = shiftSchedule (fixedSchedule, deltaDays),
          floatSchedule = shiftSchedule (floatSchedule, deltaDays),
          fixedRate = fixedRate,
          fixedDayCount = fixedDayCount,
          floatDayCount = floatDayCount
        }
    | YieldCurve.ZeroBondHelper {tenorLabel, maturity, pricePct} =>
        YieldCurve.ZeroBondHelper {
          tenorLabel = tenorLabel,
          maturity = CivilDate.addDays (maturity, deltaDays),
          pricePct = pricePct
        }
    | YieldCurve.CouponBondHelper {tenorLabel, schedule, couponRate, dirtyPricePct, dayCount} =>
        YieldCurve.CouponBondHelper {
          tenorLabel = tenorLabel,
          schedule = shiftSchedule (schedule, deltaDays),
          couponRate = couponRate,
          dirtyPricePct = dirtyPricePct,
          dayCount = dayCount
        }

  fun rollVolSurface (s : VolSurface.t, newAsOf : CivilDate.t) : VolSurface.t =
    case VolSurface.quoteType s of
      VolSurface.LognormalBlack =>
        let
          val vRef = VolSurface.impliedVolBlack s {expiry = 1.0, forward = 1.0, strike = 1.0}
          val isFlat =
            List.all (fn t =>
              List.all (fn k =>
                Real.abs (VolSurface.impliedVolBlack s {expiry = t, forward = 1.0, strike = Math.exp k} - vRef) < 1.0e~14)
                [~0.3, 0.0, 0.3])
              [0.25, 1.0, 5.0]
        in
          if isFlat then
            VolSurface.flatBlack {id = VolSurface.id s, asOf = newAsOf, dayCount = VolSurface.dayCount s, vol = vRef}
          else
            rebuildVolGrid (
              s, newAsOf,
              [0.08333333333333333, 0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0],
              [~0.8, ~0.6, ~0.45, ~0.3, ~0.2, ~0.12, ~0.06, 0.0, 0.06, 0.12, 0.2, 0.3, 0.45, 0.6, 0.8],
              fn (_, _, v) => v
            )
        end
    | VolSurface.NormalBachelier =>
        let
          val vRef = VolSurface.impliedVolNormal s {expiry = 1.0, forward = 0.05, strike = 0.05}
          val isFlat =
            List.all (fn t =>
              List.all (fn dk =>
                let
                  val v =
                    (VolSurface.impliedVolNormal s {expiry = t, forward = 0.05, strike = 0.05 + dk})
                    handle FinanceError.Error _ => vRef
                in
                  Real.abs (v - vRef) < 1.0e~14
                end)
                [~0.01, 0.0, 0.01])
              [0.25, 1.0, 5.0]
        in
          if isFlat then
            VolSurface.flatNormal {id = VolSurface.id s, asOf = newAsOf, dayCount = VolSurface.dayCount s, normalVol = vRef}
          else
            rebuildVolGrid (
              s, newAsOf,
              [0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0],
              [~0.02, ~0.01, ~0.005, 0.0, 0.005, 0.01, 0.02],
              fn (_, _, v) => v
            )
        end

  fun rollAsOf (m : t, newAsOf : CivilDate.t) : t =
    case CivilDate.compare (newAsOf, #asOf m) of
      LESS => fail ("rollAsOf", "newAsOf (" ^ fmtDateIso newAsOf ^ ") precedes current asOf (" ^ fmtDateIso (#asOf m) ^ ")")
    | EQUAL => m
    | GREATER =>
        let
          val deltaDays = CivilDate.diffDays (#asOf m, newAsOf)

          val rolledYcs =
            StringMap.map (fn c =>
              let
                val dc = YieldCurve.dayCount c
                val pil = YieldCurve.pillars c
                val newPil = Vector.map (fn (d, _) =>
                  let
                    val tOld = YieldCurve.yearFrac (c, d)
                    val z = YieldCurve.zeroRateAtTime (c, tOld)
                    val dNew = CivilDate.addDays (d, deltaDays)
                    val tNew =
                      (BusinessCalendar.yearFraction dc (newAsOf, dNew))
                      handle CivilDate.CalendarError msg => fail ("rollAsOf", msg)
                    val dfNew = checkPosFinite ("rollAsOf", "discountFactor", Math.exp (~z * tNew))
                  in
                    (dNew, dfNew)
                  end) pil
              in
                YieldCurve.fromDiscountFactors {
                  id = YieldCurve.id c,
                  currency = YieldCurve.currency c,
                  asOf = newAsOf,
                  dayCount = dc,
                  interp = YieldCurve.interp c,
                  pillars = newPil
                }
              end) (#yieldCurves m)

          val rolledYRecs =
            StringMap.map (fn r =>
              case r of
                DiscountRecipe {id, currency, dayCount, interp, helpers} =>
                  DiscountRecipe {
                    id = id, currency = currency, dayCount = dayCount, interp = interp,
                    helpers = List.map (fn h => shiftHelper (h, deltaDays)) helpers
                  }
              | ProjectionRecipe {id, currency, dayCount, interp, discountCurveId, helpers} =>
                  ProjectionRecipe {
                    id = id, currency = currency, dayCount = dayCount, interp = interp,
                    discountCurveId = discountCurveId,
                    helpers = List.map (fn h => shiftHelper (h, deltaDays)) helpers
                  }) (#yieldRecipes m)

          val rolledCcs =
            StringMap.mapi (fn (eid, cc) =>
              let
                val dc =
                  case StringMap.find (#creditRecipes m, eid) of
                    SOME r =>
                      (case StringMap.find (#yieldCurves m, #discountCurveId r) of
                         SOME yc => YieldCurve.dayCount yc
                       | NONE => BusinessCalendar.Act365Fixed)
                  | NONE => BusinessCalendar.Act365Fixed
                val ks = Vector.map (fn (d, lam) => (CivilDate.addDays (d, deltaDays), lam)) (CreditCurve.knots cc)
              in
                CreditCurve.fromPiecewiseHazard {
                  entityId = CreditCurve.entityId cc,
                  currency = CreditCurve.currency cc,
                  asOf = newAsOf,
                  recoveryRate = CreditCurve.recoveryRate cc,
                  dayCount = dc,
                  knots = ks
                }
              end) (#creditCurves m)

          val rolledCRecs =
            StringMap.map (fn (r : credit_recipe) =>
              let
                val qsNew = List.map (fn (q : CreditCurve.cds_quote) => {
                  tenorLabel = #tenorLabel q,
                  maturity = CivilDate.addDays (#maturity q, deltaDays),
                  parSpreadBps = #parSpreadBps q,
                  runningCouponBps = #runningCouponBps q,
                  paymentTenor = #paymentTenor q,
                  calendar = #calendar q,
                  roll = #roll q,
                  dayCount = #dayCount q,
                  accruedOnDefault = #accruedOnDefault q
                }) (#quotes r)
              in
                {
                  entityId = #entityId r,
                  currency = #currency r,
                  recoveryRate = #recoveryRate r,
                  discountCurveId = #discountCurveId r,
                  quotes = qsNew
                }
              end) (#creditRecipes m)

          val (rolledVols, rolledVolDigs) =
            StringMap.foldli (fn (sid, s, (vm, dm)) =>
              let
                val sNew = rollVolSurface (s, newAsOf)
                val digNew = hashVolSurface sNew
              in
                (StringMap.insert (vm, sid, sNew),
                 StringMap.insert (dm, sid, digNew))
              end) (StringMap.empty, StringMap.empty) (#volSurfaces m)
        in
          {
            asOf = newAsOf,
            yieldCurves = rolledYcs,
            yieldRecipes = rolledYRecs,
            ccyDiscCurves = #ccyDiscCurves m,
            fxSpots = #fxSpots m,
            equities = #equities m,
            volSurfaces = rolledVols,
            volDigests = rolledVolDigs,
            creditCurves = rolledCcs,
            creditRecipes = rolledCRecs,
            corr = #corr m
          }
        end
end
