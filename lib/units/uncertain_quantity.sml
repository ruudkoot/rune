(* GUM linear Gaussian uncertainty propagation with full correlation tracking.

   Implements: UNCERTAIN_QUANTITY *)
structure UncertainQuantity :> UNCERTAIN_QUANTITY =
struct
  type var_id = int

  type sens_entry = var_id * string option * real

  type t = {
    value : real,
    unit : Unit.t,
    sens : sens_entry list
  }

  type point = {
    value : real,
    unit : Unit.t,
    sens : sens_entry list
  }

  val nextVarRef : int ref = ref 0

  fun freshVarId () : var_id =
    let
      val id = !nextVarRef + 1
      val () = nextVarRef := id
    in
      id
    end

  (* ---- Internal Validation & Sensitivity Algebra ---- *)

  fun isAffineNegScale (s : Unit.scale) : bool =
    case s of
      Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun isAffineLike (u : Unit.t) : bool =
    Unit.isAffine u orelse isAffineNegScale (Unit.scale u)

  fun ensureLinearUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " does not accept affine unit " ^ Unit.symbol u
          ^ "; use UncertainQuantity.point or Unit.deltaOf")
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " does not accept affine unit " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)

  fun ensureValidPointUnit (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ => ()
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then ()
        else UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept special non-linear unit " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " does not accept logarithmic unit " ^ Unit.symbol u)

  fun ensureFiniteReal (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  val radUnit = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}

  fun ensureAngleOrPlain (opName : string, d : Dimension.t) : unit =
    if Dimension.isAngle d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires angle or plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires angle operand, got " ^ Dimension.toString d)

  fun ensurePlainDimensionless (opName : string, d : Dimension.t) : unit =
    if Dimension.isPlainDimensionless d then ()
    else if Dimension.isDimensionless d then
      UnitError.fail (UnitError.KindMismatch,
        opName ^ " requires plain dimensionless operand, got " ^ Dimension.toString d)
    else
      UnitError.fail (UnitError.DimensionMismatch,
        opName ^ " requires dimensionless operand, got " ^ Dimension.toString d)

  fun mergeOptTag (NONE, t) = t
    | mergeOptTag (t, _) = t

  fun combineSens (k1 : real, s1 : sens_entry list, k2 : real, s2 : sens_entry list)
      : sens_entry list =
    let
      fun push (id, tag, c, acc) =
        let
          val _ = ensureFiniteReal ("UncertainQuantity sensitivity", c)
        in
          if Real.== (c, 0.0) then acc else (id, tag, c) :: acc
        end
      fun merge ([], [], acc) = List.rev acc
        | merge ((id, tag, c) :: xs, [], acc) =
            merge (xs, [], push (id, tag, k1 * c, acc))
        | merge ([], (id, tag, c) :: ys, acc) =
            merge ([], ys, push (id, tag, k2 * c, acc))
        | merge (xs as (id1, t1, c1) :: xr, ys as (id2, t2, c2) :: yr, acc) =
            case Int.compare (id1, id2) of
              LESS => merge (xr, ys, push (id1, t1, k1 * c1, acc))
            | GREATER => merge (xs, yr, push (id2, t2, k2 * c2, acc))
            | EQUAL =>
                merge (xr, yr, push (id1, mergeOptTag (t1, t2), k1 * c1 + k2 * c2, acc))
    in
      merge (s1, s2, [])
    end

  fun scaleSens (k : real, s : sens_entry list) : sens_entry list =
    if Real.== (k, 0.0) then []
    else
      List.mapPartial (fn (id, tag, c) =>
        let
          val c' = ensureFiniteReal ("UncertainQuantity.scaleSens", k * c)
        in
          if Real.== (c', 0.0) then NONE else SOME (id, tag, c')
        end) s

  fun dotSens (s1 : sens_entry list, s2 : sens_entry list) : real =
    let
      fun loop ([], [], acc) = acc
        | loop (_, [], acc) = acc
        | loop ([], _, acc) = acc
        | loop (xs as (id1, _, c1) :: xr, ys as (id2, _, c2) :: yr, acc) =
            case Int.compare (id1, id2) of
              LESS => loop (xr, ys, acc)
            | GREATER => loop (xs, yr, acc)
            | EQUAL => loop (xr, yr, acc + c1 * c2)
    in
      ensureFiniteReal ("UncertainQuantity.covariance", loop (s1, s2, 0.0))
    end

  fun norm2Sens ([] : sens_entry list) : real = 0.0
    | norm2Sens sens =
        let
          val maxC = List.foldl (fn ((_, _, c), m) => Real.max (m, Real.abs c)) 0.0 sens
        in
          if Real.== (maxC, 0.0) then 0.0
          else
            let
              val sumSq =
                List.foldl (fn ((_, _, c), acc) =>
                  let val r = c / maxC in acc + r * r end) 0.0 sens
            in
              ensureFiniteReal ("UncertainQuantity.stdUnc", maxC * Math.sqrt sumSq)
            end
        end

  (* ---- Construction & Correlated Inputs ---- *)

  fun exact (v : real, u : Unit.t) : t =
    let
      val _ = ensureFiniteReal ("UncertainQuantity.exact", v)
      val () = ensureLinearUnit ("UncertainQuantity.exact", u)
    in
      {value = v, unit = u, sens = []}
    end

  fun fromValUnc {value = v, stdUnc = uVal, unit = u, tag} : t =
    let
      val _ = ensureFiniteReal ("UncertainQuantity.fromValUnc", v)
      val _ = ensureFiniteReal ("UncertainQuantity.fromValUnc", uVal)
      val () = ensureLinearUnit ("UncertainQuantity.fromValUnc", u)
      val () =
        if uVal < 0.0 then
          UnitError.fail (UnitError.InvalidArgument,
            "Standard uncertainty must be non-negative")
        else ()
      val sens =
        if Real.== (uVal, 0.0) then []
        else [(freshVarId (), tag, uVal)]
    in
      {value = v, unit = u, sens = sens}
    end

  fun fromRelUnc {value = v, relUnc = rUnc, unit = u, tag} : t =
    let
      val _ = ensureFiniteReal ("UncertainQuantity.fromRelUnc", rUnc)
      val () =
        if rUnc < 0.0 then
          UnitError.fail (UnitError.InvalidArgument,
            "Relative uncertainty must be non-negative")
        else ()
      val stdU = ensureFiniteReal ("UncertainQuantity.fromRelUnc", Real.abs v * rUnc)
    in
      fromValUnc {value = v, stdUnc = stdU, unit = u, tag = tag}
    end

  fun fromCorrelated {means, covMatrix, units, tags} : t vector =
    let
      val n = Vector.length means
      val lim = UnitLimits.default
      val () =
        if n > #maxTerms lim then
          UnitError.fail (UnitError.LimitExceeded,
            "fromCorrelated dimension " ^ Int.toString n
            ^ " exceeds maxTerms (" ^ Int.toString (#maxTerms lim) ^ ")")
        else if Vector.length covMatrix <> n
                orelse Vector.length units <> n
                orelse Vector.length tags <> n then
          UnitError.fail (UnitError.InvalidArgument,
            "fromCorrelated input vectors must all have equal length")
        else ()
    in
      if n = 0 then Vector.fromList []
      else
        let
          val () =
            Vector.app (fn v => ignore (ensureFiniteReal ("fromCorrelated", v))) means
          val () =
            Vector.app (fn u => ensureLinearUnit ("fromCorrelated", u)) units
          val () =
            Vector.app (fn row =>
              if Vector.length row <> n then
                UnitError.fail (UnitError.InvalidArgument,
                  "fromCorrelated covMatrix must be square")
              else
                Vector.app (fn c => ignore (ensureFiniteReal ("fromCorrelated", c))) row)
              covMatrix

          (* Build mutable residual symmetric matrix R and L factor *)
          val rMat =
            Array.tabulate (n, fn i =>
              Array.tabulate (n, fn j =>
                let
                  val cij = Vector.sub (Vector.sub (covMatrix, i), j)
                  val cji = Vector.sub (Vector.sub (covMatrix, j), i)
                  val diff = Real.abs (cij - cji)
                  val scale = Real.max (Real.abs cij, Real.abs cji)
                in
                  if scale > 0.0 andalso diff > 1.0e~9 * scale then
                    UnitError.fail (UnitError.InvalidArgument,
                      "Covariance matrix is not symmetric")
                  else 0.5 * (cij + cji)
                end))

          val maxDiag =
            let
              fun loop (i, m) =
                if i >= n then m
                else loop (i + 1, Real.max (m, Real.abs (Array.sub (Array.sub (rMat, i), i))))
            in
              loop (0, 0.0)
            end
          val tol = 1.0e~12 * maxDiag

          val () =
            let
              fun checkDiag i =
                if i >= n then ()
                else if Array.sub (Array.sub (rMat, i), i) < ~tol then
                  UnitError.fail (UnitError.InvalidArgument,
                    "Covariance matrix has negative diagonal variance")
                else checkDiag (i + 1)
            in
              checkDiag 0
            end

          (* Pivoted PSD Cholesky: R = sum_{k < rank} L[:,k] L[:,k]^T *)
          val perm = Array.tabulate (n, fn i => i)
          val lMat = Array.tabulate (n, fn _ => Array.array (n, 0.0))

          fun factorStep (k : int) : int =
            if k >= n then n
            else
              let
                fun findPivot (i, bestIdx, bestDiag) =
                  if i >= n then (bestIdx, bestDiag)
                  else
                    let
                      val pi = Array.sub (perm, i)
                      val d = Array.sub (Array.sub (rMat, pi), pi)
                    in
                      if d > bestDiag then findPivot (i + 1, i, d)
                      else findPivot (i + 1, bestIdx, bestDiag)
                    end
                val (pIdx, pDiag) =
                  findPivot (k + 1, k,
                    Array.sub (Array.sub (rMat, Array.sub (perm, k)), Array.sub (perm, k)))
              in
                if pDiag <= tol then
                  let
                    (* Verify all remaining diagonal and off-diagonal residuals are non-negative / ~0 *)
                    fun checkRem i =
                      if i >= n then ()
                      else
                        let
                          val pi = Array.sub (perm, i)
                          val di = Array.sub (Array.sub (rMat, pi), pi)
                          val () =
                            if di < ~tol then
                              UnitError.fail (UnitError.InvalidArgument,
                                "Covariance matrix is not positive semidefinite (negative eigenvalue)")
                            else ()
                          fun checkOff j =
                            if j >= n then ()
                            else
                              let
                                val pj = Array.sub (perm, j)
                                val rij = Array.sub (Array.sub (rMat, pi), pj)
                              in
                                if Real.abs rij > 10.0 * tol then
                                  UnitError.fail (UnitError.InvalidArgument,
                                    "Covariance matrix is indefinite (not positive semidefinite)")
                                else checkOff (j + 1)
                              end
                          val () = checkOff i
                        in
                          checkRem (i + 1)
                        end
                    val () = checkRem k
                  in
                    k
                  end
                else
                  let
                    val tmp = Array.sub (perm, k)
                    val () = Array.update (perm, k, Array.sub (perm, pIdx))
                    val () = Array.update (perm, pIdx, tmp)
                    val pk = Array.sub (perm, k)
                    val s = Math.sqrt pDiag
                    val () = Array.update (Array.sub (lMat, pk), k, s)
                    fun setCol i =
                      if i >= n then ()
                      else
                        let
                          val pi = Array.sub (perm, i)
                          val rik = Array.sub (Array.sub (rMat, pi), pk)
                          val lik = rik / s
                          val () = Array.update (Array.sub (lMat, pi), k, lik)
                        in
                          setCol (i + 1)
                        end
                    val () = setCol (k + 1)
                    fun updateSchur i =
                      if i >= n then ()
                      else
                        let
                          val pi = Array.sub (perm, i)
                          val rowI = Array.sub (rMat, pi)
                          val lik = Array.sub (Array.sub (lMat, pi), k)
                          fun updJ j =
                            if j >= n then ()
                            else
                              let
                                val pj = Array.sub (perm, j)
                                val ljk = Array.sub (Array.sub (lMat, pj), k)
                                val v = Array.sub (rowI, pj) - lik * ljk
                              in
                                Array.update (rowI, pj, v);
                                updJ (j + 1)
                              end
                          val () = updJ (k + 1)
                          val dii = Array.sub (rowI, pi)
                        in
                          if dii < ~tol then
                            UnitError.fail (UnitError.InvalidArgument,
                              "Covariance matrix is not positive semidefinite")
                          else updateSchur (i + 1)
                        end
                    val () = updateSchur (k + 1)
                  in
                    factorStep (k + 1)
                  end
              end

          val rank = factorStep 0
          val colVars = Vector.tabulate (rank, fn _ => freshVarId ())
        in
          Vector.tabulate (n, fn i =>
            let
              val rowL = Array.sub (lMat, i)
              val tagI = Vector.sub (tags, i)
              fun buildSens (c, acc) =
                if c < 0 then acc
                else
                  let
                    val w = Array.sub (rowL, c)
                  in
                    if Real.== (w, 0.0) then buildSens (c - 1, acc)
                    else buildSens (c - 1, (Vector.sub (colVars, c), tagI, w) :: acc)
                  end
            in
              {
                value = Vector.sub (means, i),
                unit = Vector.sub (units, i),
                sens = buildSens (rank - 1, [])
              }
            end)
        end
    end

  fun fromQuantity (q : Quantity.t) : t =
    exact (Quantity.value q, Quantity.unit q)

  fun fromExact (q : ExactQuantity.t) : t =
    exact (Rational.toReal (ExactQuantity.value q), ExactQuantity.unit q)

  (* ---- Inspection & Statistics ---- *)

  fun value (q : t) : real = #value q

  fun stdUnc (q : t) : real = norm2Sens (#sens q)

  fun variance (q : t) : real =
    let
      val u = stdUnc q
    in
      ensureFiniteReal ("UncertainQuantity.variance", u * u)
    end

  fun relUnc (q : t) : real option =
    if Real.== (#value q, 0.0) then NONE
    else SOME (stdUnc q / Real.abs (#value q))

  fun unit (q : t) : Unit.t = #unit q

  fun dimension (q : t) : Dimension.t = Unit.dimension (#unit q)

  fun isExact (q : t) : bool =
    List.null (#sens q) orelse Real.== (stdUnc q, 0.0)

  fun toQuantity (q : t) : Quantity.t =
    Quantity.make (#value q, #unit q)

  fun contributions (q : t) : (var_id * string option * real) list = #sens q

  fun covariance (a : t, b : t) : real =
    dotSens (#sens a, #sens b)

  fun correlation (a : t, b : t) : real option =
    let
      val ua = stdUnc a
      val ub = stdUnc b
    in
      if Real.== (ua, 0.0) orelse Real.== (ub, 0.0) then NONE
      else
        let
          fun dotNorm ([], [], acc) = acc
            | dotNorm (_, [], acc) = acc
            | dotNorm ([], _, acc) = acc
            | dotNorm (xs as (id1, _, c1) :: xr, ys as (id2, _, c2) :: yr, acc) =
                case Int.compare (id1, id2) of
                  LESS => dotNorm (xr, ys, acc)
                | GREATER => dotNorm (xs, yr, acc)
                | EQUAL => dotNorm (xr, yr, acc + (c1 / ua) * (c2 / ub))
          val rho = dotNorm (#sens a, #sens b, 0.0)
          val clamped =
            if rho > 1.0 then 1.0
            else if rho < ~1.0 then ~1.0
            else rho
        in
          SOME clamped
        end
    end

  fun coverageInterval {k : real} (q : t) : real * real =
    if not (Real.isFinite k) orelse k <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "Coverage factor k must be finite and > 0")
    else
      let
        val halfW = ensureFiniteReal ("coverageInterval", k * stdUnc q)
      in
        (#value q - halfW, #value q + halfW)
      end

  (* ---- Conversions (Propagating Empirical Factor Uncertainties) ---- *)

  fun toWith (policy : UnitConvert.policy) (q : t, dst : Unit.t) : t =
    let
      val () = ensureLinearUnit ("UncertainQuantity.to", dst)
      val src = #unit q
    in
      if Unit.sameUnit (src, dst) then q
      else if Unit.sameMagnitude (src, dst) andalso Unit.isLinear src andalso Unit.isLinear dst then
        {value = #value q, unit = dst, sens = #sens q}
      else
        case UnitConvert.plan {src = src, dst = dst, policy = policy} of
          UnitConvert.ConvLinear {scale} =>
            let
              val sVal = Unit.factorToReal scale
              val sUnc = Unit.factorStdUnc scale
              val v' = ensureFiniteReal ("UncertainQuantity.to", sVal * #value q)
              val sensScaled = scaleSens (sVal, #sens q)
              val sens' =
                if sUnc > 0.0 andalso not (Real.== (#value q, 0.0)) then
                  let
                    val facSens = ensureFiniteReal ("UncertainQuantity.to", #value q * sUnc)
                    val facEntry = (freshVarId (), SOME "conversion_factor", facSens)
                  in
                    combineSens (1.0, sensScaled, 1.0, [facEntry])
                  end
                else sensScaled
            in
              {value = v', unit = dst, sens = sens'}
            end
        | UnitConvert.ConvAffine {scale, offset} =>
            let
              val sVal = Unit.factorToReal scale
              val oVal = Unit.factorToReal offset
              val v' = ensureFiniteReal ("UncertainQuantity.to", sVal * #value q + oVal)
            in
              {value = v', unit = dst, sens = scaleSens (sVal, #sens q)}
            end
        | UnitConvert.ConvNonLinear {forward, ...} =>
            let
              val x = #value q
              val v' = ensureFiniteReal ("UncertainQuantity.to", forward x)
              val sens' =
                if List.null (#sens q) then []
                else
                  let
                    val h = if Real.== (x, 0.0) then 1.0e~7 else 1.0e~6 * Real.abs x
                    val deriv =
                      let
                        val fp = forward (x + h)
                        val fm = forward (x - h)
                      in
                        (fp - fm) / (2.0 * h)
                      end
                      handle UnitError.Error _ =>
                        (forward (x + h) - v') / h
                  in
                    scaleSens (ensureFiniteReal ("UncertainQuantity.to", deriv), #sens q)
                  end
            in
              {value = v', unit = dst, sens = sens'}
            end
    end

  fun to (q : t, dst : Unit.t) : t =
    toWith UnitConvert.defaultPolicy (q, dst)

  fun toBase (reg : UnitRegistry.t, q : t) : t =
    to (q, UnitConvert.toBaseUnit (reg, #unit q))

  fun toCompact {binary : bool} (q : t) : t =
    let
      val {value = _, unit = compactU} =
        UnitConvert.toCompactPrefix {value = #value q, unit = #unit q, binary = binary}
    in
      if Unit.sameUnit (#unit q, compactU) then q
      else to (q, compactU)
    end

  (* ---- Correlated Arithmetic & Elementary Functions ---- *)

  fun add (a : t, b : t) : t =
    let
      val bInA = to (b, #unit a)
      val v' = ensureFiniteReal ("UncertainQuantity.add", #value a + #value bInA)
    in
      {
        value = v',
        unit = #unit a,
        sens = combineSens (1.0, #sens a, 1.0, #sens bInA)
      }
    end

  fun sub (a : t, b : t) : t =
    let
      val bInA = to (b, #unit a)
      val v' = ensureFiniteReal ("UncertainQuantity.sub", #value a - #value bInA)
    in
      {
        value = v',
        unit = #unit a,
        sens = combineSens (1.0, #sens a, ~1.0, #sens bInA)
      }
    end

  fun mul (a : t, b : t) : t =
    let
      val u' = Unit.mul (#unit a, #unit b)
      val v' = ensureFiniteReal ("UncertainQuantity.mul", #value a * #value b)
    in
      {
        value = v',
        unit = u',
        sens = combineSens (#value b, #sens a, #value a, #sens b)
      }
    end

  fun divOp (a : t, b : t) : t =
    if Real.== (#value b, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in UncertainQuantity.divOp")
    else
      let
        val u' = Unit.divOp (#unit a, #unit b)
        val vb = #value b
        val qVal = ensureFiniteReal ("UncertainQuantity.divOp", #value a / vb)
        val sens' =
          if List.null (#sens a) andalso List.null (#sens b) then []
          else
            let
              val da =
                if List.null (#sens a) then 0.0
                else ensureFiniteReal ("UncertainQuantity.divOp", 1.0 / vb)
              val db =
                if List.null (#sens b) then 0.0
                else ensureFiniteReal ("UncertainQuantity.divOp", ~(qVal / vb))
            in
              combineSens (da, #sens a, db, #sens b)
            end
      in
        {
          value = qVal,
          unit = u',
          sens = sens'
        }
      end

  fun scale (k : real, q : t) : t =
    let
      val _ = ensureFiniteReal ("UncertainQuantity.scale", k)
    in
      {
        value = ensureFiniteReal ("UncertainQuantity.scale", k * #value q),
        unit = #unit q,
        sens = scaleSens (k, #sens q)
      }
    end

  fun neg (q : t) : t =
    {
      value = ~(#value q),
      unit = #unit q,
      sens = scaleSens (~1.0, #sens q)
    }

  fun abs (q : t) : t =
    if #value q >= 0.0 then q else neg q

  fun inv (q : t) : t =
    if Real.== (#value q, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in UncertainQuantity.inv")
    else
      let
        val u' = Unit.inv (#unit q)
        val v = #value q
        val v' = ensureFiniteReal ("UncertainQuantity.inv", 1.0 / v)
        val sens' =
          if List.null (#sens q) then []
          else
            let
              val deriv = ensureFiniteReal ("UncertainQuantity.inv", ~(v' / v))
            in
              scaleSens (deriv, #sens q)
            end
      in
        {
          value = v',
          unit = u',
          sens = sens'
        }
      end

  fun pow (q : t, n : int) : t =
    if n = 0 then exact (1.0, Unit.dimensionless)
    else if n = 1 then q
    else if n < 0 andalso Real.== (#value q, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in UncertainQuantity.pow")
    else
      let
        val u' = Unit.pow (#unit q, n)
        val x = #value q
        val nf = Real.fromInt n
        val v' = ensureFiniteReal ("UncertainQuantity.pow", Math.pow (x, nf))
        val sens' =
          if List.null (#sens q) then []
          else
            let
              val deriv = ensureFiniteReal ("UncertainQuantity.pow", nf * Math.pow (x, Real.fromInt (n - 1)))
            in
              scaleSens (deriv, #sens q)
            end
      in
        {
          value = v',
          unit = u',
          sens = sens'
        }
      end

  fun powRat (q : t, r : Rational.t) : t =
    if Rational.isZero r then exact (1.0, Unit.dimensionless)
    else if Rational.isInt r then
      let
        val _ = Unit.powRat (#unit q, r)
      in
        pow (q, IntInf.toInt (Rational.num r))
      end
    else
      let
        val u' = Unit.powRat (#unit q, r)
        val x = #value q
        val p = Rational.toReal r
        val () =
          if Rational.sign r < 0 andalso Real.== (x, 0.0) then
            UnitError.fail (UnitError.Overflow, "Division by zero in UncertainQuantity.powRat")
          else if x < 0.0 then
            UnitError.fail (UnitError.InvalidArgument, "Fractional power of negative quantity")
          else ()
        val v' = ensureFiniteReal ("UncertainQuantity.powRat", Math.pow (x, p))
        val deriv =
          if Real.== (x, 0.0) then
            if p >= 1.0 then 0.0
            else if List.null (#sens q) then 0.0
            else UnitError.fail (UnitError.Overflow, "Infinite derivative at 0 in UncertainQuantity.powRat")
          else ensureFiniteReal ("UncertainQuantity.powRat", p * Math.pow (x, p - 1.0))
      in
        {
          value = v',
          unit = u',
          sens = scaleSens (deriv, #sens q)
        }
      end

  fun sqrt (q : t) : t =
    let
      val x = #value q
      val () =
        if x < 0.0 then
          UnitError.fail (UnitError.InvalidArgument, "Square root of negative quantity")
        else ()
      val u' = Unit.powRat (#unit q, Rational.make (1, 2))
      val v' = ensureFiniteReal ("UncertainQuantity.sqrt", Math.sqrt x)
      val deriv =
        if Real.== (x, 0.0) then
          if List.null (#sens q) then 0.0
          else UnitError.fail (UnitError.Overflow, "Infinite derivative at 0 in UncertainQuantity.sqrt")
        else ensureFiniteReal ("UncertainQuantity.sqrt", 0.5 / v')
    in
      {value = v', unit = u', sens = scaleSens (deriv, #sens q)}
    end

  fun cbrt (q : t) : t =
    let
      val x = #value q
      val u' = Unit.powRat (#unit q, Rational.make (1, 3))
      val v' =
        if Real.== (x, 0.0) then 0.0
        else if x > 0.0 then Math.pow (x, 1.0 / 3.0)
        else ~(Math.pow (~x, 1.0 / 3.0))
      val deriv =
        if Real.== (x, 0.0) then
          if List.null (#sens q) then 0.0
          else UnitError.fail (UnitError.Overflow, "Infinite derivative at 0 in UncertainQuantity.cbrt")
        else ensureFiniteReal ("UncertainQuantity.cbrt", 1.0 / (3.0 * v' * v'))
    in
      {value = v', unit = u', sens = scaleSens (deriv, #sens q)}
    end

  fun sin (q : t) : t =
    let
      val () = ensureAngleOrPlain ("UncertainQuantity.sin", dimension q)
      val qRad = to (q, radUnit)
      val x = #value qRad
      val v' = ensureFiniteReal ("UncertainQuantity.sin", Math.sin x)
      val deriv = ensureFiniteReal ("UncertainQuantity.sin", Math.cos x)
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (deriv, #sens qRad)}
    end

  fun cos (q : t) : t =
    let
      val () = ensureAngleOrPlain ("UncertainQuantity.cos", dimension q)
      val qRad = to (q, radUnit)
      val x = #value qRad
      val v' = ensureFiniteReal ("UncertainQuantity.cos", Math.cos x)
      val deriv = ensureFiniteReal ("UncertainQuantity.cos", ~(Math.sin x))
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (deriv, #sens qRad)}
    end

  fun tan (q : t) : t =
    let
      val () = ensureAngleOrPlain ("UncertainQuantity.tan", dimension q)
      val qRad = to (q, radUnit)
      val x = #value qRad
      val c = Math.cos x
      val v' = ensureFiniteReal ("UncertainQuantity.tan", Math.tan x)
      val deriv = ensureFiniteReal ("UncertainQuantity.tan", 1.0 / (c * c))
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (deriv, #sens qRad)}
    end

  fun exp (q : t) : t =
    let
      val () = ensurePlainDimensionless ("UncertainQuantity.exp", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val v' = ensureFiniteReal ("UncertainQuantity.exp", Math.exp (#value q1))
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (v', #sens q1)}
    end

  fun ln (q : t) : t =
    let
      val () = ensurePlainDimensionless ("UncertainQuantity.ln", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val x = #value q1
      val () =
        if x <= 0.0 then
          UnitError.fail (UnitError.InvalidArgument, "UncertainQuantity.ln requires strictly positive operand")
        else ()
      val v' = ensureFiniteReal ("UncertainQuantity.ln", Math.ln x)
      val deriv = ensureFiniteReal ("UncertainQuantity.ln", 1.0 / x)
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (deriv, #sens q1)}
    end

  fun log10 (q : t) : t =
    let
      val () = ensurePlainDimensionless ("UncertainQuantity.log10", dimension q)
      val q1 = to (q, Unit.dimensionless)
      val x = #value q1
      val () =
        if x <= 0.0 then
          UnitError.fail (UnitError.InvalidArgument, "UncertainQuantity.log10 requires strictly positive operand")
        else ()
      val v' = ensureFiniteReal ("UncertainQuantity.log10", Math.log10 x)
      val deriv = ensureFiniteReal ("UncertainQuantity.log10", 1.0 / (x * Math.ln 10.0))
    in
      {value = v', unit = Unit.dimensionless, sens = scaleSens (deriv, #sens q1)}
    end

  (* ---- Affine Uncertain Points ---- *)

  fun point {value = v, stdUnc = uVal, unit = u, tag} : point =
    let
      val _ = ensureFiniteReal ("UncertainQuantity.point", v)
      val _ = ensureFiniteReal ("UncertainQuantity.point", uVal)
      val () = ensureValidPointUnit ("UncertainQuantity.point", u)
      val () =
        if uVal < 0.0 then
          UnitError.fail (UnitError.InvalidArgument,
            "Standard uncertainty must be non-negative")
        else ()
      val sens = if Real.== (uVal, 0.0) then [] else [(freshVarId (), tag, uVal)]
    in
      {value = v, unit = u, sens = sens}
    end

  fun pointValue (p : point) : real = #value p

  fun pointStdUnc (p : point) : real = norm2Sens (#sens p)

  fun pointUnit (p : point) : Unit.t = #unit p

  fun pointTo (p : point, dst : Unit.t) : point =
    let
      val () = ensureValidPointUnit ("UncertainQuantity.pointTo", dst)
      val src = #unit p
    in
      if Unit.sameUnit (src, dst) then p
      else
        case UnitConvert.plan {src = src, dst = dst, policy = UnitConvert.defaultPolicy} of
          UnitConvert.ConvLinear {scale} =>
            let
              val sVal = Unit.factorToReal scale
              val v' = ensureFiniteReal ("UncertainQuantity.pointTo", sVal * #value p)
            in
              {value = v', unit = dst, sens = scaleSens (sVal, #sens p)}
            end
        | UnitConvert.ConvAffine {scale, offset} =>
            let
              val sVal = Unit.factorToReal scale
              val oVal = Unit.factorToReal offset
              val v' = ensureFiniteReal ("UncertainQuantity.pointTo", sVal * #value p + oVal)
            in
              {value = v', unit = dst, sens = scaleSens (sVal, #sens p)}
            end
        | UnitConvert.ConvNonLinear {forward, ...} =>
            let
              (* Affine points with negative net offset use ConvNonLinear with linear slope *)
              val x = #value p
              val v' = ensureFiniteReal ("UncertainQuantity.pointTo", forward x)
              val slope = ensureFiniteReal ("UncertainQuantity.pointTo", forward 1.0 - forward 0.0)
            in
              {value = v', unit = dst, sens = scaleSens (slope, #sens p)}
            end
    end

  fun pointAdd (p : point, d : t) : point =
    let
      val deltaU = Unit.deltaOf (#unit p)
      val dInDelta = to (d, deltaU)
      val v' = ensureFiniteReal ("UncertainQuantity.pointAdd", #value p + #value dInDelta)
    in
      {
        value = v',
        unit = #unit p,
        sens = combineSens (1.0, #sens p, 1.0, #sens dInDelta)
      }
    end

  fun pointSub (p1 : point, p2 : point) : t =
    let
      val u1 = #unit p1
      val deltaU = Unit.deltaOf u1
      val p2InU1 = pointTo (p2, u1)
      val v' = ensureFiniteReal ("UncertainQuantity.pointSub", #value p1 - #value p2InU1)
    in
      {
        value = v',
        unit = deltaU,
        sens = combineSens (1.0, #sens p1, ~1.0, #sens p2InU1)
      }
    end

  (* ---- Metrological Formatting ---- *)

  fun pow10Int (p : int) : real =
    Math.pow (10.0, Real.fromInt p)

  fun scaleByPow10 (x : real, exp10 : int) : real =
    if exp10 >= ~300 andalso exp10 <= 300 then x * pow10Int exp10
    else
      let
        val half = exp10 div 2
      in
        (x * pow10Int half) * pow10Int (exp10 - half)
      end

  fun padLeftZero (n : int, s : string) : string =
    let
      val d = n - String.size s
    in
      if d <= 0 then s else CharVector.tabulate (d, fn _ => #"0") ^ s
    end

  (* Format a non-negative real `x` rounded to `decPlaces >= 0` decimal places. *)
  fun fmtFixedRounded (negSign : bool, xAbs : real, decPlaces : int) : string =
    let
      val (usePlaces, extraZeros) =
        if decPlaces <= 200 then (decPlaces, 0)
        else (16, decPlaces - 16)
      val scale = pow10Int usePlaces
      val scaled = xAbs * scale
      val intStr =
        if Real.isFinite scaled andalso scaled < 1.0e15 then
          IntInf.toString (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
        else if Real.isFinite scaled then
          Real.fmt (StringCvt.FIX (SOME 0)) scaled
        else
          Real.fmt (StringCvt.FIX (SOME 0)) xAbs
      val body0 =
        if usePlaces <= 0 then intStr
        else
          let
            val padded = padLeftZero (usePlaces + 1, intStr)
            val splitAt = String.size padded - usePlaces
            val whole = String.substring (padded, 0, splitAt)
            val frac = String.substring (padded, splitAt, usePlaces)
          in
            whole ^ "." ^ frac
          end
      val body =
        if extraZeros <= 0 then body0
        else body0 ^ CharVector.tabulate (extraZeros, fn _ => #"0")
      fun allZeroStr s =
        CharVector.all (fn c => c = #"0" orelse c = #".") s
    in
      if negSign andalso not (allZeroStr body) then "-" ^ body
      else body
    end

  fun unitSuffix (u : Unit.t) : string =
    let
      val sym = Unit.symbol u
    in
      if sym = "1" andalso List.null (Unit.terms u) then ""
      else " " ^ sym
    end

  fun formatParen {uncDigits : int} (q : t) : string =
    if uncDigits < 1 orelse uncDigits > 15 then
      UnitError.fail (UnitError.InvalidArgument,
        "formatParen uncDigits must be in 1..15")
    else
      let
        val v = #value q
        val u = stdUnc q
        val suf = unitSuffix (#unit q)
      in
        if Real.== (u, 0.0) then
          let
            val vStr = Real.fmt (StringCvt.GEN (SOME 12)) v
            val cleanV = String.translate (fn #"~" => "-" | c => str c) vStr
          in
            cleanV ^ "(0)" ^ suf
          end
        else
          let
            val expU0 = Real.floor (Math.log10 u)
            val p0 = expU0 - uncDigits + 1
            val uncScaled0 = Real.toLargeInt IEEEReal.TO_NEAREST (scaleByPow10 (u, ~p0))
            val thresh = IntInf.pow (10, uncDigits)
            val (p, expU, uncInt) =
              if uncScaled0 >= thresh then
                (p0 + 1, expU0 + 1, Real.toLargeInt IEEEReal.TO_NEAREST (scaleByPow10 (u, ~(p0 + 1))))
              else (p0, expU0, uncScaled0)
            val uncStr = padLeftZero (uncDigits, IntInf.toString uncInt)
            val vAbs = Real.abs v
            val negSign = v < 0.0
            val expV =
              if Real.== (vAbs, 0.0) then p
              else Real.floor (Math.log10 vAbs)
            val useSci = p > 0 orelse expV < ~4 orelse expV >= 6 orelse ~p > 250
          in
            if not useSci then
              let
                val decPlaces = Int.max (0, ~p)
                val vStr = fmtFixedRounded (negSign, vAbs, decPlaces)
              in
                vStr ^ "(" ^ uncStr ^ ")" ^ suf
              end
            else
              let
                val scaleExp = Int.max (expV, expU)
                val mant = scaleByPow10 (vAbs, ~scaleExp)
                val decPlaces = Int.max (0, scaleExp - p)
                val mantStr = fmtFixedRounded (negSign, mant, decPlaces)
                val expStr =
                  if scaleExp < 0 then "-" ^ Int.toString (~scaleExp)
                  else Int.toString scaleExp
              in
                mantStr ^ "(" ^ uncStr ^ ")e" ^ expStr ^ suf
              end
          end
      end

  fun formatPlusMinus {ascii : bool, sigDigits : int} (q : t) : string =
    if sigDigits < 1 orelse sigDigits > 17 then
      UnitError.fail (UnitError.InvalidArgument,
        "formatPlusMinus sigDigits must be in 1..17")
    else
      let
        val pm = if ascii then " +/- " else " \194\177 "
        fun fmtR x =
          let
            val s = Real.fmt (StringCvt.GEN (SOME sigDigits)) x
          in
            String.translate (fn #"~" => "-" | c => str c) s
          end
      in
        fmtR (#value q) ^ pm ^ fmtR (stdUnc q) ^ unitSuffix (#unit q)
      end
end
