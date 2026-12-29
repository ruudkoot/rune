(* Relational DataFrame bridge between `lib/relation` (`Rel.t`),
   `lib/calendar` (`CalendarSeries`), and `lib/stats`: Wilkinson formula
   materialization, chronological time-series extraction, formula-driven
   model wrappers, and `broom`-style `tidy`, `glance`, and `augment` tables.

   Implements: STATS_REL *)
structure StatsRel :> STATS_REL =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure SF = StatsFormula

  datatype na_action = DropNa | FailNa

  (* ---- Boundary Error Translation & Validation Helpers ---- *)

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | Rel.ColumnNotFound msg => StatsError.fail (StatsError.InvalidInput, msg)
         | Rel.LengthMismatch msg => StatsError.fail (StatsError.ShapeMismatch, msg)
         | Rel.KeyConflict msg => StatsError.fail (StatsError.InvalidInput, msg)
         | Rel.NaNKey msg => StatsError.fail (StatsError.NonFiniteInput, msg)
         | Rel.SchemaError msg => StatsError.fail (StatsError.InvalidInput, msg)
         | Rel.ExecError msg => StatsError.fail (StatsError.InvalidInput, msg)
         | RelCol.TypeMismatch msg => StatsError.fail (StatsError.InvalidInput, msg)
         | RelCol.NullValue msg => StatsError.fail (StatsError.NonFiniteInput, msg)
         | CivilDate.CalendarError msg => StatsError.fail (StatsError.InvalidInput, msg)
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")
         | Overflow => StatsError.fail (StatsError.LimitExceeded, "integer overflow")

  fun checkSampleLimit (nr : int) : unit =
    if nr <= 0 then
      StatsError.fail (StatsError.EmptyData, "relation has 0 rows")
    else if nr > #maxSamples StatsLimits.default then
      StatsError.fail (StatsError.LimitExceeded, "relation row count exceeds maxSamples")
    else ()

  fun checkFeatureLimit (p : int) : unit =
    if p > #maxFeatures StatsLimits.default then
      StatsError.fail (StatsError.LimitExceeded, "feature count exceeds maxFeatures")
    else ()

  fun checkMatrixBytes (nr : int, p : int) : unit =
    let
      val elemsInf = IntInf.* (IntInf.fromInt nr, IntInf.fromInt p)
      val bytesInf = IntInf.* (elemsInf, IntInf.fromInt 8)
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
    in
      if IntInf.> (elemsInf, maxIntInf)
         orelse IntInf.> (elemsInf, IntInf.fromInt RealArray.maxLen)
         orelse IntInf.> (bytesInf, #maxBytes StatsLimits.default) then
        StatsError.fail (StatsError.LimitExceeded, "materialized matrix exceeds maxBytes")
      else ()
    end

  fun requireColData (mRel : Rel.t, colName : string) : RelCol.col_data =
    if Rel.hasCol (mRel, colName) then Rel.colData (mRel, colName)
    else StatsError.fail (StatsError.InvalidInput, "column '" ^ colName ^ "' not found in relation")

  fun isNumericOrBoolKind (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KReal => true
    | RelCol.KInt => true
    | RelCol.KInt64 => true
    | RelCol.KBool => true
    | _ => false

  fun dedupStrings (xs : string list) : string list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (x :: rest, seen, acc) =
            if StringMap.member (seen, x) then lp (rest, seen, acc)
            else lp (rest, StringMap.insert (seen, x, ()), x :: acc)
    in
      lp (xs, StringMap.empty, [])
    end

  (* ---- Formula Variable Collection & Wildcard Expansion ---- *)

  fun lhsVars (l : SF.lhs) : string list =
    case l of
      SF.LhsVar v => [v]
    | SF.LhsTransform (_, v) => [v]
    | SF.LhsSurv {time, event} => [time, event]
    | SF.LhsSurvInterval {startCol, stopCol, event} => [startCol, stopCol, event]
    | SF.LhsNone => []

  fun collectIdentExprVars (e : SF.ident_expr, acc : string list) : string list =
    case e of
      SF.ExprVar v => v :: acc
    | SF.ExprConst _ => acc
    | SF.ExprNeg a => collectIdentExprVars (a, acc)
    | SF.ExprAdd (a, b) => collectIdentExprVars (a, collectIdentExprVars (b, acc))
    | SF.ExprSub (a, b) => collectIdentExprVars (a, collectIdentExprVars (b, acc))
    | SF.ExprMul (a, b) => collectIdentExprVars (a, collectIdentExprVars (b, acc))
    | SF.ExprDiv (a, b) => collectIdentExprVars (a, collectIdentExprVars (b, acc))
    | SF.ExprPow (a, b) => collectIdentExprVars (a, collectIdentExprVars (b, acc))
    | SF.ExprCall (_, a) => collectIdentExprVars (a, acc)

  fun collectFactorVars (f : SF.term_factor, acc : string list) : string list =
    case f of
      SF.FactorVar v => if v = "." then acc else v :: acc
    | SF.FactorTransform (_, v) => v :: acc
    | SF.FactorIdent (_, e) => collectIdentExprVars (e, acc)
    | SF.FactorContrast (v, _) => v :: acc
    | SF.FactorPoly {var, ...} => var :: acc
    | SF.FactorBspline {var, ...} => var :: acc
    | SF.FactorNatSpline {var, ...} => var :: acc
    | SF.FactorSmooth {var, ...} => var :: acc

  fun collectRandomVars (rt : SF.random_term, acc : string list) : string list =
    case rt of
      SF.RandomTerm {slopes, group, ...} => slopes @ group @ acc

  fun factorToKey (f : SF.term_factor) : string =
    case f of
      SF.FactorVar v => "V:" ^ v
    | SF.FactorTransform (fnm, v) => "T:" ^ fnm ^ "(" ^ v ^ ")"
    | SF.FactorIdent (raw, _) => "I:" ^ raw
    | SF.FactorContrast (v, _) => "C:" ^ v
    | SF.FactorPoly {var, degree, orthogonal} =>
        "P:" ^ var ^ ":" ^ Int.toString degree ^ ":" ^ Bool.toString orthogonal
    | SF.FactorBspline {var, df, degree} =>
        "B:" ^ var ^ ":" ^ Int.toString df ^ ":" ^ Int.toString degree
    | SF.FactorNatSpline {var, df} => "N:" ^ var ^ ":" ^ Int.toString df
    | SF.FactorSmooth {var, kind = _, df} => "S:" ^ var ^ ":" ^ Int.toString df

  fun termToKey (fs : SF.term_factor list) : string =
    String.concatWith "*" (List.map factorToKey fs)

  fun expandDotTerms (mRel : Rel.t, f : SF.formula, extraExcluded : string list)
      : SF.term_factor list list =
    let
      val rawTerms = SF.fixedTerms f
    in
      if not (SF.hasDot f) then rawTerms
      else
        let
          val excl =
            lhsVars (SF.lhsOf f)
            @ (case SF.offsetVar f of SOME oV => [oV] | NONE => [])
            @ (List.map #var (SF.smoothTerms f))
            @ (List.foldl collectRandomVars [] (SF.randomTerms f))
            @ extraExcluded
          val exclMap = List.foldl (fn (v, mp) => StringMap.insert (mp, v, ())) StringMap.empty excl
          val dotCols = List.filter (fn c => not (StringMap.member (exclMap, c))) (Rel.colNames mRel)
          val () =
            if List.null dotCols then
              StatsError.fail (StatsError.InvalidFormula, "'.' wildcard matched 0 predictor columns")
            else ()
          val maxT = #maxFormulaTerms StatsLimits.default
          fun expandTerm (fs : SF.term_factor list) : SF.term_factor list list =
            case fs of
              [] => [[]]
            | SF.FactorVar "." :: rest =>
                let
                  val tails = expandTerm rest
                in
                  List.concat (List.map (fn c =>
                    List.map (fn t => SF.FactorVar c :: t) tails) dotCols)
                end
            | fac :: rest =>
                List.map (fn t => fac :: t) (expandTerm rest)
          fun dedupTerms ([], _, _, acc) = List.rev acc
            | dedupTerms (t :: ts, seen, cnt, acc) =
                let
                  val k = termToKey t
                in
                  if StringMap.member (seen, k) then dedupTerms (ts, seen, cnt, acc)
                  else if cnt + 1 > maxT then
                    StatsError.fail (StatsError.LimitExceeded, "expanded '.' terms exceed maxFormulaTerms")
                  else dedupTerms (ts, StringMap.insert (seen, k, ()), cnt + 1, t :: acc)
                end
          val expanded = List.concat (List.map expandTerm rawTerms)
        in
          dedupTerms (expanded, StringMap.empty, 0, [])
        end
    end

  fun referencedFormulaCols (mRel : Rel.t, f : SF.formula, expandedTerms : SF.term_factor list list,
                             includeRandom : bool, includeSmooth : bool, extraCols : string list)
      : string list =
    let
      val v1 = lhsVars (SF.lhsOf f)
      val v2 = case SF.offsetVar f of SOME oV => oV :: v1 | NONE => v1
      val v3 = List.foldl (fn (t, acc) => List.foldl collectFactorVars acc t) v2 expandedTerms
      val v4 =
        if includeRandom then List.foldl collectRandomVars v3 (SF.randomTerms f)
        else v3
      val v5 =
        if includeSmooth then List.foldl (fn (s, acc) => #var s :: acc) v4 (SF.smoothTerms f)
        else v4
      val _ = mRel
    in
      dedupStrings (v5 @ extraCols)
    end

  (* ---- NA Scanning & Kept Row Computation ---- *)

  fun buildKeptRows (mRel : Rel.t, refCols : string list, naAction : na_action)
      : int * int vector * bool =
    let
      val nr = Rel.nrows mRel
      val () = checkSampleLimit nr
      val badArr = Array.array (nr, false)
      val anyBad = ref false
      fun scanCol colName =
        let
          val cd = requireColData (mRel, colName)
          val kind = RelCol.dataKind cd
          val hasN = RelCol.hasNulls cd
        in
          case kind of
            RelCol.KReal =>
              if not hasN then
                let
                  val rv = RelCol.toRealVector (RelCol.real colName) cd
                  fun lp i =
                    if i >= nr then ()
                    else
                      let val v = RealVector.sub (rv, i)
                      in
                        if Real.isNan v then
                          (Array.update (badArr, i, true); anyBad := true; lp (i + 1))
                        else if not (Real.isFinite v) then
                          StatsError.fail (StatsError.NonFiniteInput,
                            "column '" ^ colName ^ "' contains Inf")
                        else lp (i + 1)
                      end
                in lp 0 end
              else
                let
                  val optV = RelCol.toOptVector (RelCol.real colName) cd
                  fun lp i =
                    if i >= nr then ()
                    else
                      (case Vector.sub (optV, i) of
                         NONE => (Array.update (badArr, i, true); anyBad := true)
                       | SOME v =>
                           if Real.isNan v then
                             (Array.update (badArr, i, true); anyBad := true)
                           else if not (Real.isFinite v) then
                             StatsError.fail (StatsError.NonFiniteInput,
                               "column '" ^ colName ^ "' contains Inf")
                           else ();
                       lp (i + 1))
                in lp 0 end
          | _ =>
              if hasN then
                let
                  fun lp i =
                    if i >= nr then ()
                    else
                      (if RelCol.isNullAt (cd, i) then
                         (Array.update (badArr, i, true); anyBad := true)
                       else ();
                       lp (i + 1))
                in lp 0 end
              else ()
        end
      val () = List.app scanCol refCols
    in
      if not (!anyBad) then
        (nr, Vector.tabulate (nr, fn i => i), true)
      else
        case naAction of
          FailNa =>
            StatsError.fail (StatsError.NonFiniteInput,
              "missing or NaN values encountered with FailNa")
        | DropNa =>
            let
              fun collect (i, acc) =
                if i >= nr then List.rev acc
                else if Array.sub (badArr, i) then collect (i + 1, acc)
                else collect (i + 1, i :: acc)
              val keptList = collect (0, [])
              val nKept = List.length keptList
              val () =
                if nKept = 0 then
                  StatsError.fail (StatsError.EmptyData, "all rows dropped by DropNa")
                else ()
            in
              (nKept, Vector.fromList keptList, false)
            end
    end

  fun keptRowsTensor (kept : int vector) : Tensor.i64 =
    T.fromVector D.i64 ([Vector.length kept], Vector.map Int64.fromInt kept)

  (* ---- Typed Column Extraction Over `keptRows` (Zero-Copy Fast Path) ---- *)

  fun extractNumericRealVec (mRel : Rel.t, colName : string, nKept : int,
                             kept : int vector, allKept : bool) : RealVector.vector =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
      val hasN = RelCol.hasNulls cd
    in
      case kind of
        RelCol.KReal =>
          if allKept andalso not hasN then
            (* Zero-copy O(1) fast path when all rows are kept and KReal has no nulls. *)
            RelCol.toRealVector (RelCol.real colName) cd
          else if not hasN then
            let val rv = RelCol.toRealVector (RelCol.real colName) cd
            in RealVector.tabulate (nKept, fn i => RealVector.sub (rv, Vector.sub (kept, i))) end
          else
            let val c = RelCol.real colName
            in
              RealVector.tabulate (nKept, fn i =>
                RelCol.get c (cd, Vector.sub (kept, i)))
            end
      | RelCol.KInt =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int colName) cd
            in RealVector.tabulate (nKept, fn i => Real.fromInt (Vector.sub (iv, Vector.sub (kept, i)))) end
          else
            let val c = RelCol.int colName
            in RealVector.tabulate (nKept, fn i => Real.fromInt (RelCol.get c (cd, Vector.sub (kept, i)))) end
      | RelCol.KInt64 =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int64 colName) cd
            in RealVector.tabulate (nKept, fn i => Real.fromLargeInt (Int64.toLarge (Vector.sub (iv, Vector.sub (kept, i))))) end
          else
            let val c = RelCol.int64 colName
            in RealVector.tabulate (nKept, fn i => Real.fromLargeInt (Int64.toLarge (RelCol.get c (cd, Vector.sub (kept, i))))) end
      | RelCol.KBool =>
          if not hasN then
            let val bv = RelCol.toVector (RelCol.bool colName) cd
            in RealVector.tabulate (nKept, fn i => if Vector.sub (bv, Vector.sub (kept, i)) then 1.0 else 0.0) end
          else
            let val c = RelCol.bool colName
            in RealVector.tabulate (nKept, fn i => if RelCol.get c (cd, Vector.sub (kept, i)) then 1.0 else 0.0) end
      | _ =>
          StatsError.fail (StatsError.InvalidInput,
            "expected numeric/boolean column for '" ^ colName ^ "', got " ^ RelCol.kindToString kind)
    end

  fun extractInt64IdVec (mRel : Rel.t, colName : string, nKept : int, kept : int vector)
      : Int64.int vector =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
      val hasN = RelCol.hasNulls cd
    in
      case kind of
        RelCol.KInt =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int colName) cd
            in Vector.tabulate (nKept, fn i => Int64.fromInt (Vector.sub (iv, Vector.sub (kept, i)))) end
          else
            let val c = RelCol.int colName
            in Vector.tabulate (nKept, fn i => Int64.fromInt (RelCol.get c (cd, Vector.sub (kept, i)))) end
      | RelCol.KInt64 =>
          if not hasN then
            let val iv = RelCol.toVector (RelCol.int64 colName) cd
            in Vector.tabulate (nKept, fn i => Vector.sub (iv, Vector.sub (kept, i))) end
          else
            let val c = RelCol.int64 colName
            in Vector.tabulate (nKept, fn i => RelCol.get c (cd, Vector.sub (kept, i))) end
      | RelCol.KBool =>
          if not hasN then
            let val bv = RelCol.toVector (RelCol.bool colName) cd
            in Vector.tabulate (nKept, fn i => if Vector.sub (bv, Vector.sub (kept, i)) then 1 else 0) end
          else
            let val c = RelCol.bool colName
            in Vector.tabulate (nKept, fn i => if RelCol.get c (cd, Vector.sub (kept, i)) then 1 else 0) end
      | RelCol.KReal =>
          let
            val c = RelCol.real colName
          in
            Vector.tabulate (nKept, fn i =>
              let
                val v = RelCol.get c (cd, Vector.sub (kept, i))
                val r = Real.realRound v
              in
                if Real.isFinite v andalso Real.abs (v - r) <= 1.0e~9 then
                  Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST r)
                else
                  StatsError.fail (StatsError.InvalidInput,
                    "column '" ^ colName ^ "' must contain integer values")
              end)
          end
      | _ =>
          StatsError.fail (StatsError.InvalidInput,
            "expected integer/boolean column for '" ^ colName ^ "', got " ^ RelCol.kindToString kind)
    end

  fun encodeGroupColumn (mRel : Rel.t, colName : string, nKept : int, kept : int vector)
      : Tensor.i64 * string vector =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
      val rawStrs = Vector.tabulate (nKept, fn i => RelCol.showAt (cd, Vector.sub (kept, i)))
      val _ = kind
      val arr = Array.tabulate (nKept, fn i => Vector.sub (rawStrs, i))
      val () = ArraySort.sort String.compare arr
      fun buildUniq (i, prevOpt, idx, mp, acc) =
        if i >= nKept then (mp, Vector.fromList (List.rev acc))
        else
          let val s = Array.sub (arr, i)
          in
            case prevOpt of
              SOME p =>
                if s = p then buildUniq (i + 1, prevOpt, idx, mp, acc)
                else buildUniq (i + 1, SOME s, idx + 1, StringMap.insert (mp, s, idx), s :: acc)
            | NONE =>
                buildUniq (i + 1, SOME s, idx + 1, StringMap.insert (mp, s, idx), s :: acc)
          end
      val (mp, labels) = buildUniq (0, NONE, 0, StringMap.empty, [])
      val ids = Vector.tabulate (nKept, fn i =>
        case StringMap.find (mp, Vector.sub (rawStrs, i)) of
          SOME g => Int64.fromInt g
        | NONE => 0)
    in
      (T.fromVector D.i64 ([nKept], ids), labels)
    end

  (* ---- Unary Transform & `I(...)` Arithmetic Evaluators ---- *)

  fun applyUnaryMath (fnName : string, x : real) : real =
    let
      val y =
        case fnName of
          "log" => if x <= 0.0 then StatsError.fail (StatsError.InvalidInput, "log domain error (x <= 0)") else Math.ln x
        | "ln" => if x <= 0.0 then StatsError.fail (StatsError.InvalidInput, "ln domain error (x <= 0)") else Math.ln x
        | "log1p" => if x <= ~1.0 then StatsError.fail (StatsError.InvalidInput, "log1p domain error (x <= -1)") else Special.log1p x
        | "log10" => if x <= 0.0 then StatsError.fail (StatsError.InvalidInput, "log10 domain error (x <= 0)") else Math.log10 x
        | "log2" => if x <= 0.0 then StatsError.fail (StatsError.InvalidInput, "log2 domain error (x <= 0)") else Math.ln x / Math.ln 2.0
        | "exp" => Math.exp x
        | "expm1" => Special.expm1 x
        | "sqrt" => if x < 0.0 then StatsError.fail (StatsError.InvalidInput, "sqrt domain error (x < 0)") else Math.sqrt x
        | "abs" => Real.abs x
        | "sin" => Math.sin x
        | "cos" => Math.cos x
        | "tan" => Math.tan x
        | "asin" => Math.asin x
        | "acos" => Math.acos x
        | "atan" => Math.atan x
        | "sinh" => Math.sinh x
        | "cosh" => Math.cosh x
        | "tanh" => Math.tanh x
        | "floor" => Real.realFloor x
        | "ceil" => Real.realCeil x
        | "round" => Real.realRound x
        | "logit" => if x <= 0.0 orelse x >= 1.0 then StatsError.fail (StatsError.InvalidInput, "logit domain error") else Special.logit x
        | "expit" => Special.expit x
        | _ => StatsError.fail (StatsError.InvalidFormula, "unsupported transform function: " ^ fnName)
    in
      if Real.isFinite y then y
      else StatsError.fail (StatsError.NonFiniteInput, "non-finite result in '" ^ fnName ^ "' transform")
    end

  fun evalIdentExprCol (mRel : Rel.t, nKept : int, kept : int vector, allKept : bool,
                        cacheRef : RealVector.vector StringMap.map ref,
                        expr : SF.ident_expr) : RealVector.vector =
    let
      fun getVar v =
        case StringMap.find (!cacheRef, v) of
          SOME rv => rv
        | NONE =>
            let val rv = extractNumericRealVec (mRel, v, nKept, kept, allKept)
            in cacheRef := StringMap.insert (!cacheRef, v, rv); rv end
      fun eval e : RealVector.vector =
        case e of
          SF.ExprVar v => getVar v
        | SF.ExprConst c =>
            if Real.isFinite c then RealVector.tabulate (nKept, fn _ => c)
            else StatsError.fail (StatsError.NonFiniteInput, "non-finite constant in I(...)")
        | SF.ExprNeg a => RealVector.map (fn x => ~x) (eval a)
        | SF.ExprAdd (a, b) =>
            let val va = eval a val vb = eval b
            in RealVector.tabulate (nKept, fn i => RealVector.sub (va, i) + RealVector.sub (vb, i)) end
        | SF.ExprSub (a, b) =>
            let val va = eval a val vb = eval b
            in RealVector.tabulate (nKept, fn i => RealVector.sub (va, i) - RealVector.sub (vb, i)) end
        | SF.ExprMul (a, b) =>
            let val va = eval a val vb = eval b
            in RealVector.tabulate (nKept, fn i => RealVector.sub (va, i) * RealVector.sub (vb, i)) end
        | SF.ExprDiv (a, b) =>
            let val va = eval a val vb = eval b
            in
              RealVector.tabulate (nKept, fn i =>
                let val den = RealVector.sub (vb, i)
                in
                  if Real.== (den, 0.0) then
                    StatsError.fail (StatsError.InvalidInput, "division by zero in I(...)")
                  else
                    let val q = RealVector.sub (va, i) / den
                    in
                      if Real.isFinite q then q
                      else StatsError.fail (StatsError.NonFiniteInput, "non-finite division result in I(...)")
                    end
                end)
            end
        | SF.ExprPow (a, b) =>
            let val va = eval a val vb = eval b
            in
              RealVector.tabulate (nKept, fn i =>
                let val p = Math.pow (RealVector.sub (va, i), RealVector.sub (vb, i))
                in
                  if Real.isFinite p then p
                  else StatsError.fail (StatsError.NonFiniteInput, "non-finite power result in I(...)")
                end)
            end
        | SF.ExprCall (fnm, a) =>
            RealVector.map (fn x => applyUnaryMath (fnm, x)) (eval a)
      val out = eval expr
      val () =
        RealVector.app (fn v =>
          if Real.isFinite v then ()
          else StatsError.fail (StatsError.NonFiniteInput, "non-finite result in I(...)")) out
    in
      out
    end

  (* ---- Categorical Factor Encoding ---- *)

  fun fmtRealLevel (x : real) : string =
    let val nx = if Real.== (x, 0.0) then 0.0 else x
    in String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 17)) nx) end

  fun isAllAsciiDigits (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then n > 0
        else
          let val c = String.sub (s, i)
          in c >= #"0" andalso c <= #"9" andalso lp (i + 1) end
    in
      lp 0
    end

  fun extractFactorLevelsAndCodes (mRel : Rel.t, colName : string, nKept : int, kept : int vector)
      : string vector * int vector =
    let
      val cd = requireColData (mRel, colName)
      val kind = RelCol.dataKind cd
      val strs =
        case kind of
          RelCol.KString =>
            let val ov = RelCol.toOptVector (RelCol.string colName) cd
            in Vector.tabulate (nKept, fn i => Option.valOf (Vector.sub (ov, Vector.sub (kept, i)))) end
        | RelCol.KReal =>
            let val c = RelCol.real colName
            in Vector.tabulate (nKept, fn i => fmtRealLevel (RelCol.get c (cd, Vector.sub (kept, i)))) end
        | _ =>
            Vector.tabulate (nKept, fn i => RelCol.showAt (cd, Vector.sub (kept, i)))
      val arr = Array.tabulate (nKept, fn i => Vector.sub (strs, i))
      val () =
        case kind of
          RelCol.KReal =>
            let
              val c = RelCol.real colName
              val pairs = Array.tabulate (nKept, fn i =>
                let
                  val v = RelCol.get c (cd, Vector.sub (kept, i))
                  val nv = if Real.== (v, 0.0) then 0.0 else v
                in
                  (nv, Vector.sub (strs, i))
                end)
              val () = ArraySort.sort (fn ((a, _), (b, _)) => Real.compare (a, b)) pairs
            in
              Array.modifyi (fn (i, _) => #2 (Array.sub (pairs, i))) arr
            end
        | RelCol.KInt =>
            let
              val c = RelCol.int colName
              val pairs = Array.tabulate (nKept, fn i =>
                (RelCol.get c (cd, Vector.sub (kept, i)), Vector.sub (strs, i)))
              val () = ArraySort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) pairs
            in
              Array.modifyi (fn (i, _) => #2 (Array.sub (pairs, i))) arr
            end
        | RelCol.KInt64 =>
            let
              val c = RelCol.int64 colName
              val pairs = Array.tabulate (nKept, fn i =>
                (RelCol.get c (cd, Vector.sub (kept, i)), Vector.sub (strs, i)))
              val () = ArraySort.sort (fn ((a, _), (b, _)) => Int64.compare (a, b)) pairs
            in
              Array.modifyi (fn (i, _) => #2 (Array.sub (pairs, i))) arr
            end
        | RelCol.KBool =>
            let
              val c = RelCol.bool colName
              val pairs = Array.tabulate (nKept, fn i =>
                (RelCol.get c (cd, Vector.sub (kept, i)), Vector.sub (strs, i)))
              val () = ArraySort.sort (fn ((a, _), (b, _)) =>
                case (a, b) of (false, true) => LESS | (true, false) => GREATER | _ => EQUAL) pairs
            in
              Array.modifyi (fn (i, _) => #2 (Array.sub (pairs, i))) arr
            end
        | _ => ArraySort.sort String.compare arr
      fun buildLevels (i, prevOpt, idx, mp, acc) =
        if i >= nKept then (mp, Vector.fromList (List.rev acc))
        else
          let val s = Array.sub (arr, i)
          in
            case prevOpt of
              SOME p =>
                if s = p then buildLevels (i + 1, prevOpt, idx, mp, acc)
                else buildLevels (i + 1, SOME s, idx + 1, StringMap.insert (mp, s, idx), s :: acc)
            | NONE =>
                buildLevels (i + 1, SOME s, idx + 1, StringMap.insert (mp, s, idx), s :: acc)
          end
      val (mp, levels) = buildLevels (0, NONE, 0, StringMap.empty, [])
      val k = Vector.length levels
      val () = checkFeatureLimit k
      val codes = Vector.tabulate (nKept, fn i =>
        case StringMap.find (mp, Vector.sub (strs, i)) of
          SOME c => c
        | NONE => 0)
    in
      (levels, codes)
    end

  fun encodeCategoricalFactor (mRel : Rel.t, colName : string, nKept : int, kept : int vector,
                               ck : SF.contrast_kind, fullRank : bool)
      : RealVector.vector list * string list =
    let
      val (levels, codes) = extractFactorLevelsAndCodes (mRel, colName, nKept, kept)
      val k = Vector.length levels
    in
      if fullRank then
        let
          val cols = List.tabulate (k, fn j =>
            RealVector.tabulate (nKept, fn i => if Vector.sub (codes, i) = j then 1.0 else 0.0))
          val names = List.tabulate (k, fn j => colName ^ "_" ^ Vector.sub (levels, j))
        in
          (cols, names)
        end
      else
        let
          val () =
            if k < 2 then
              StatsError.fail (StatsError.InvalidInput,
                "categorical factor '" ^ colName ^ "' requires at least 2 levels for contrasts")
            else ()
          val (resolvedCk, baseIdxOpt) =
            case ck of
              SF.ContrastTreatment (SOME baseLbl) =>
                let
                  fun findLvl j =
                    if j >= k then NONE
                    else if Vector.sub (levels, j) = baseLbl then SOME j
                    else findLvl (j + 1)
                in
                  case findLvl 0 of
                    SOME idx => (SF.ContrastTreatment (SOME (Int.toString idx)), SOME idx)
                  | NONE =>
                      if isAllAsciiDigits baseLbl then
                        (case Int.fromString baseLbl of
                           SOME idx =>
                             if idx >= 0 andalso idx < k then
                               (SF.ContrastTreatment (SOME (Int.toString idx)), SOME idx)
                             else
                               StatsError.fail (StatsError.InvalidInput,
                                 "unknown contrast base level '" ^ baseLbl ^ "' for column '" ^ colName ^ "'")
                         | NONE =>
                             StatsError.fail (StatsError.InvalidInput,
                               "unknown contrast base level '" ^ baseLbl ^ "' for column '" ^ colName ^ "'"))
                      else
                        StatsError.fail (StatsError.InvalidInput,
                          "unknown contrast base level '" ^ baseLbl ^ "' for column '" ^ colName ^ "'")
                end
            | SF.ContrastTreatment NONE => (ck, SOME 0)
            | _ => (ck, NONE)
          val cMat = SF.contrastMatrix resolvedCk k
          val km1 = k - 1
          val cols = List.tabulate (km1, fn j =>
            RealVector.tabulate (nKept, fn i =>
              T.get (cMat, [Vector.sub (codes, i), j])))
          val names =
            case baseIdxOpt of
              SOME baseIdx =>
                let
                  fun nonBase (j, acc) =
                    if j >= k then List.rev acc
                    else if j = baseIdx then nonBase (j + 1, acc)
                    else nonBase (j + 1, (colName ^ "_" ^ Vector.sub (levels, j)) :: acc)
                in nonBase (0, []) end
            | NONE =>
                let
                  val pfx =
                    case ck of
                      SF.ContrastSum => "_S"
                    | SF.ContrastHelmert => "_H"
                    | SF.ContrastPoly => "_P"
                    | SF.ContrastDiff => "_D"
                    | SF.ContrastTreatment _ => "_"
                in
                  List.tabulate (km1, fn j => colName ^ pfx ^ Int.toString (j + 1))
                end
        in
          (cols, names)
        end
    end

  fun splitTensorColumns (mat : T.f64, nr : int, p : int, prefix : string)
      : RealVector.vector list * string list =
    let
      val rv = T.toRealVector (T.contiguous mat)
      val cols = List.tabulate (p, fn j =>
        RealVector.tabulate (nr, fn i => RealVector.sub (rv, i * p + j)))
      val names = List.tabulate (p, fn j => prefix ^ "." ^ Int.toString (j + 1))
    in
      (cols, names)
    end

  (* ---- Formula Design Matrix Construction ---- *)

  fun buildFormulaComponents (mRel : Rel.t, f : SF.formula,
                              contrasts : (string * SF.contrast_kind) list,
                              naAction : na_action,
                              includeRandom : bool, includeSmooth : bool,
                              extraCols : string list)
      : {
          y : Tensor.f64 option,
          x : Tensor.f64,
          offset : Tensor.f64 option,
          featureNames : string vector,
          kept : int vector,
          nKept : int,
          allKept : bool
        } =
    let
      val expandedTerms = expandDotTerms (mRel, f, extraCols)
      val refCols = referencedFormulaCols (mRel, f, expandedTerms, includeRandom, includeSmooth, extraCols)
      val (nKept, kept, allKept) = buildKeptRows (mRel, refCols, naAction)

      val contrastMap =
        List.foldl (fn ((v, ck), mp) =>
          if StringMap.member (mp, v) then
            StatsError.fail (StatsError.InvalidConfig, "duplicate contrast entry for column '" ^ v ^ "'")
          else StringMap.insert (mp, v, ck)) StringMap.empty contrasts
      val numericCache : RealVector.vector StringMap.map ref = ref StringMap.empty

      fun lookupContrast v =
        case StringMap.find (contrastMap, v) of
          SOME ck => ck
        | NONE => SF.ContrastTreatment NONE

      (* Response y *)
      val yOpt : T.f64 option =
        case SF.lhsOf f of
          SF.LhsNone => NONE
        | SF.LhsVar v =>
            let val rv = extractNumericRealVec (mRel, v, nKept, kept, allKept)
            in SOME (T.fromRealVector ([nKept], rv)) end
        | SF.LhsTransform (fnm, v) =>
            let
              val rv = extractNumericRealVec (mRel, v, nKept, kept, allKept)
              val tv = RealVector.map (fn x => applyUnaryMath (fnm, x)) rv
            in
              SOME (T.fromRealVector ([nKept], tv))
            end
        | SF.LhsSurv _ => NONE
        | SF.LhsSurvInterval _ => NONE

      (* Offset *)
      val offOpt : T.f64 option =
        case SF.offsetVar f of
          NONE => NONE
        | SOME oV =>
            let val rv = extractNumericRealVec (mRel, oV, nKept, kept, allKept)
            in SOME (T.fromRealVector ([nKept], rv)) end

      (* Chambers-Hastie Wilkinson-Rogers sub-term span tracking for full-rank vs contrast coding *)
      val hasIc = SF.hasIntercept f
      val spannedRef : StringSet.set ref =
        ref (if hasIc then StringSet.singleton "" else StringSet.empty)

      fun canonicalFactorKey (fac : SF.term_factor) : string =
        case fac of
          SF.FactorVar v => "V:" ^ v
        | SF.FactorContrast (v, _) => "V:" ^ v
        | SF.FactorTransform ("factor", v) => "V:" ^ v
        | SF.FactorTransform ("as.factor", v) => "V:" ^ v
        | _ => factorToKey fac

      fun subTermKey (keys : string list) : string =
        String.concatWith "\000" (ListSort.sort String.compare keys)

      fun isCategoricalFactor (fac : SF.term_factor) : bool =
        case fac of
          SF.FactorVar v =>
            RelCol.dataKind (requireColData (mRel, v)) = RelCol.KString
        | SF.FactorContrast _ => true
        | SF.FactorTransform ("factor", _) => true
        | SF.FactorTransform ("as.factor", _) => true
        | _ => false

      fun encodeFactor (fullRank : bool, fac : SF.term_factor)
          : RealVector.vector list * string list =
        case fac of
          SF.FactorVar v =>
            let
              val cd = requireColData (mRel, v)
            in
              if RelCol.dataKind cd = RelCol.KString then
                encodeCategoricalFactor (mRel, v, nKept, kept, lookupContrast v, fullRank)
              else if isNumericOrBoolKind (RelCol.dataKind cd) then
                ([extractNumericRealVec (mRel, v, nKept, kept, allKept)], [v])
              else
                StatsError.fail (StatsError.InvalidInput,
                  "unsupported column kind " ^ RelCol.kindToString (RelCol.dataKind cd)
                  ^ " for formula variable '" ^ v ^ "'")
            end
        | SF.FactorContrast (v, ck) =>
            encodeCategoricalFactor (mRel, v, nKept, kept, ck, fullRank)
        | SF.FactorTransform ("factor", v) =>
            encodeCategoricalFactor (mRel, v, nKept, kept, lookupContrast v, fullRank)
        | SF.FactorTransform ("as.factor", v) =>
            encodeCategoricalFactor (mRel, v, nKept, kept, lookupContrast v, fullRank)
        | SF.FactorTransform (fnm, v) =>
            let
              val rv = extractNumericRealVec (mRel, v, nKept, kept, allKept)
              val tv = RealVector.map (fn x => applyUnaryMath (fnm, x)) rv
            in
              ([tv], [fnm ^ "(" ^ v ^ ")"])
            end
        | SF.FactorIdent (raw, expr) =>
            ([evalIdentExprCol (mRel, nKept, kept, allKept, numericCache, expr)],
             ["I(" ^ raw ^ ")"])
        | SF.FactorPoly {var, degree, orthogonal} =>
            let
              val rv = extractNumericRealVec (mRel, var, nKept, kept, allKept)
              val mat = SF.polyBasis {degree = degree, orthogonal = orthogonal}
                          (T.fromRealVector ([nKept], rv))
            in
              splitTensorColumns (mat, nKept, degree, "poly(" ^ var ^ ", " ^ Int.toString degree ^ ")")
            end
        | SF.FactorBspline {var, df, degree} =>
            let
              val rv = extractNumericRealVec (mRel, var, nKept, kept, allKept)
              val mat = SF.bsplineBasis {df = df, degree = degree, knots = NONE}
                          (T.fromRealVector ([nKept], rv))
            in
              splitTensorColumns (mat, nKept, df, "bs(" ^ var ^ ", df=" ^ Int.toString df ^ ")")
            end
        | SF.FactorNatSpline {var, df} =>
            let
              val rv = extractNumericRealVec (mRel, var, nKept, kept, allKept)
              val mat = SF.naturalSplineBasis {df = df, knots = NONE}
                          (T.fromRealVector ([nKept], rv))
            in
              splitTensorColumns (mat, nKept, df, "ns(" ^ var ^ ", df=" ^ Int.toString df ^ ")")
            end
        | SF.FactorSmooth {var, ...} =>
            ([extractNumericRealVec (mRel, var, nKept, kept, allKept)], [var])

      fun combineInteraction ((colsA, namesA), (colsB, namesB))
          : RealVector.vector list * string list =
        let
          val wA = List.length colsA
          val wB = List.length colsB
          val prodInf = IntInf.* (IntInf.fromInt wA, IntInf.fromInt wB)
          val () =
            if IntInf.> (prodInf, IntInf.fromInt (#maxFeatures StatsLimits.default)) then
              StatsError.fail (StatsError.LimitExceeded, "interaction feature count exceeds maxFeatures")
            else ()
          val prod = IntInf.toInt prodInf
          val () = checkMatrixBytes (nKept, prod)
          val pairs =
            List.concat (List.map (fn (ca, na) =>
              List.map (fn (cb, nb) =>
                (RealVector.tabulate (nKept, fn i =>
                   RealVector.sub (ca, i) * RealVector.sub (cb, i)),
                 na ^ ":" ^ nb))
              (ListPair.zip (colsB, namesB)))
            (ListPair.zip (colsA, namesA)))
        in
          (List.map #1 pairs, List.map #2 pairs)
        end

      fun recordSpanned (nonFullKeys : string list, fullKeys : string list) : unit =
        let
          fun addSubsets ([], chosen) =
                spannedRef := StringSet.add (!spannedRef, subTermKey (nonFullKeys @ chosen))
            | addSubsets (k :: ks, chosen) =
                (addSubsets (ks, chosen);
                 addSubsets (ks, k :: chosen))
        in
          if List.length fullKeys <= 8 then
            addSubsets (fullKeys, [])
          else
            spannedRef := StringSet.add (!spannedRef, subTermKey (nonFullKeys @ fullKeys))
        end

      fun encodeTerm (factors : SF.term_factor list) : RealVector.vector list * string list =
        case factors of
          [] => ([], [])
        | _ =>
            let
              val fKeys = List.map canonicalFactorKey factors
              fun dropAt (idx : int, xs : string list) : string list =
                let
                  fun lp (_, [], acc) = List.rev acc
                    | lp (i, y :: ys, acc) =
                        if i = idx then lp (i + 1, ys, acc)
                        else lp (i + 1, ys, y :: acc)
                in
                  lp (0, xs, [])
                end
              fun encodeAll (_, [], _, fullRev, nonFullRev, encRev) =
                    (List.rev fullRev, List.rev nonFullRev, List.rev encRev)
                | encodeAll (i, fac :: fs, k :: ks, fullRev, nonFullRev, encRev) =
                    let
                      val isCat = isCategoricalFactor fac
                      val fullRank =
                        isCat andalso not (StringSet.member (!spannedRef, subTermKey (dropAt (i, fKeys))))
                      val enc = encodeFactor (fullRank, fac)
                    in
                      if fullRank then
                        encodeAll (i + 1, fs, ks, k :: fullRev, nonFullRev, enc :: encRev)
                      else
                        encodeAll (i + 1, fs, ks, fullRev, k :: nonFullRev, enc :: encRev)
                    end
                | encodeAll (_, _, _, fullRev, nonFullRev, encRev) =
                    (List.rev fullRev, List.rev nonFullRev, List.rev encRev)
              val (fullKeys, nonFullKeys, encodedList) = encodeAll (0, factors, fKeys, [], [], [])
              val combined =
                case encodedList of
                  [] => ([], [])
                | e0 :: es => List.foldl (fn (eNext, acc) => combineInteraction (acc, eNext)) e0 es
              val () = recordSpanned (nonFullKeys, fullKeys)
            in
              combined
            end

      val termOutputs = List.map encodeTerm expandedTerms
      val icCols =
        if hasIc then ([RealVector.tabulate (nKept, fn _ => 1.0)], ["(Intercept)"])
        else ([], [])
      val allCols = #1 icCols @ List.concat (List.map #1 termOutputs)
      val allNames = #2 icCols @ List.concat (List.map #2 termOutputs)
      val p = List.length allCols
      val () = checkFeatureLimit p
      val () = checkMatrixBytes (nKept, p)

      val xMat =
        case allCols of
          [] => T.zeros D.f64 [nKept, 0]
        | [singleCol] =>
            (* Zero-copy O(1) wrap when single numeric column matches allKept KReal! *)
            T.fromRealVector ([nKept, 1], singleCol)
        | _ =>
            let
              val colVec = Vector.fromList allCols
              val out = RealArray.array (nKept * p, 0.0)
              fun fillRow r =
                if r >= nKept then ()
                else
                  let
                    val base = r * p
                    fun fillCol j =
                      if j >= p then ()
                      else
                        (RealArray.update (out, base + j, RealVector.sub (Vector.sub (colVec, j), r));
                         fillCol (j + 1))
                  in
                    fillCol 0;
                    fillRow (r + 1)
                  end
              val () = fillRow 0
            in
              T.fromRealVector ([nKept, p], RealArray.vector out)
            end
    in
      {
        y = yOpt,
        x = xMat,
        offset = offOpt,
        featureNames = Vector.fromList allNames,
        kept = kept,
        nKept = nKept,
        allKept = allKept
      }
    end

  fun modelMatrix {formula, contrasts, naAction} (rel : Rel.t) =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, [])
      in
        {
          y = #y res,
          x = #x res,
          offset = #offset res,
          featureNames = #featureNames res,
          keptRows = keptRowsTensor (#kept res)
        }
      end)

  (* ---- Specialized Extractors ---- *)

  fun buildRandomSpecs (mRel : Rel.t, rTerms : SF.random_term list,
                        nKept : int, kept : int vector, allKept : bool)
      : MixedEffects.random_spec list =
    let
      fun buildOne (SF.RandomTerm {intercept, slopes, group, correlated}) =
        let
          val covSt = if correlated then MixedEffects.CovUnstructured else MixedEffects.CovDiag
          val hasZ = not (List.null slopes) orelse not intercept
          fun makeZ () : T.f64 * string vector =
            let
              val slopeCols =
                List.map (fn s => extractNumericRealVec (mRel, s, nKept, kept, allKept)) slopes
              val allCols =
                if intercept then RealVector.tabulate (nKept, fn _ => 1.0) :: slopeCols
                else slopeCols
              val allNames =
                if intercept then "(Intercept)" :: slopes else slopes
              val q = List.length allCols
              val () =
                if q <= 0 then
                  StatsError.fail (StatsError.InvalidFormula, "random term must have intercept or slopes")
                else checkMatrixBytes (nKept, q)
              val colVec = Vector.fromList allCols
              val arr = RealArray.array (nKept * q, 0.0)
              fun fillRow r =
                if r >= nKept then ()
                else
                  let
                    val base = r * q
                    fun fillCol j =
                      if j >= q then ()
                      else (RealArray.update (arr, base + j, RealVector.sub (Vector.sub (colVec, j), r)); fillCol (j + 1))
                  in fillCol 0; fillRow (r + 1) end
              val () = fillRow 0
            in
              (T.fromRealVector ([nKept, q], RealArray.vector arr), Vector.fromList allNames)
            end
        in
          case group of
            [] => StatsError.fail (StatsError.InvalidFormula, "empty grouping factor in random term")
          | [g] =>
              let val (gIds, _) = encodeGroupColumn (mRel, g, nKept, kept)
              in
                if not hasZ then
                  MixedEffects.RandomIntercept {name = g, group = gIds}
                else
                  let val (zMat, zNames) = makeZ ()
                  in
                    MixedEffects.RandomSlope {
                      name = g,
                      group = gIds,
                      z = zMat,
                      covStruct = covSt,
                      slopeNames = SOME zNames
                    }
                  end
              end
          | gs =>
              let
                val grpIds = List.map (fn g => #1 (encodeGroupColumn (mRel, g, nKept, kept))) gs
                val nm = String.concatWith "/" gs
              in
                if not hasZ then
                  MixedEffects.Nested {
                    name = nm,
                    groups = grpIds,
                    z = NONE,
                    covStruct = covSt,
                    slopeNames = NONE
                  }
                else
                  let val (zMat, zNames) = makeZ ()
                  in
                    MixedEffects.Nested {
                      name = nm,
                      groups = grpIds,
                      z = SOME zMat,
                      covStruct = covSt,
                      slopeNames = SOME zNames
                    }
                  end
              end
        end
    in
      List.map buildOne rTerms
    end

  fun mixedModelData {formula, contrasts, naAction} (rel : Rel.t) =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val rTerms = SF.randomTerms formula
        val () =
          if List.null rTerms then
            StatsError.fail (StatsError.InvalidFormula,
              "mixedModelData requires at least one random-effect term '(... | ...)'")
          else ()
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, true, false, [])
        val randoms = buildRandomSpecs (mRel, rTerms, #nKept res, #kept res, #allKept res)
      in
        {
          y = #y res,
          x = #x res,
          offset = #offset res,
          random = randoms,
          featureNames = #featureNames res,
          keptRows = keptRowsTensor (#kept res)
        }
      end)

  fun survivalData {formula, contrasts, naAction} (rel : Rel.t) =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val (startColOpt, timeCol, eventCol) =
          case SF.lhsOf formula of
            SF.LhsSurv {time, event} => (NONE, time, event)
          | SF.LhsSurvInterval {startCol, stopCol, event} => (SOME startCol, stopCol, event)
          | _ =>
              StatsError.fail (StatsError.InvalidFormula,
                "survivalData requires Surv(time, event) or Surv(start, stop, event) on LHS")
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, [])
        val nKept = #nKept res
        val kept = #kept res
        val allKept = #allKept res
        val startOpt =
          case startColOpt of
            NONE => NONE
          | SOME sc => SOME (T.fromRealVector ([nKept], extractNumericRealVec (mRel, sc, nKept, kept, allKept)))
        val timeT = T.fromRealVector ([nKept], extractNumericRealVec (mRel, timeCol, nKept, kept, allKept))
        val eventT = T.fromVector D.i64 ([nKept], extractInt64IdVec (mRel, eventCol, nKept, kept))
      in
        {
          startTime = startOpt,
          time = timeT,
          event = eventT,
          x = #x res,
          offset = #offset res,
          featureNames = #featureNames res,
          keptRows = keptRowsTensor kept
        }
      end)

  fun extractTimeIds (mRel : Rel.t, timeCol : string, nKept : int, kept : int vector) : Tensor.i64 =
    let
      val cd = requireColData (mRel, timeCol)
      val kind = RelCol.dataKind cd
    in
      case kind of
        RelCol.KInt =>
          T.fromVector D.i64 ([nKept], extractInt64IdVec (mRel, timeCol, nKept, kept))
      | RelCol.KInt64 =>
          T.fromVector D.i64 ([nKept], extractInt64IdVec (mRel, timeCol, nKept, kept))
      | RelCol.KDate =>
          let
            val c = RelCol.date timeCol
            val ids = Vector.tabulate (nKept, fn i =>
              Int64.fromInt (CivilDate.toRataDie (RelCol.get c (cd, Vector.sub (kept, i)))))
          in
            T.fromVector D.i64 ([nKept], ids)
          end
      | RelCol.KInstant =>
          let
            val c = RelCol.instant timeCol
            val arr = Array.tabulate (nKept, fn i => (i, RelCol.get c (cd, Vector.sub (kept, i))))
            val () = ArraySort.sort (fn ((_, a), (_, b)) => DateTime.compareInstant (a, b)) arr
            val rankArr = Array.array (nKept, Int64.fromInt 0)
            fun assign (k, prevOpt, r) =
              if k >= nKept then ()
              else
                let val (origIdx, inst) = Array.sub (arr, k)
                in
                  case prevOpt of
                    NONE =>
                      (Array.update (rankArr, origIdx, Int64.fromInt r);
                       assign (k + 1, SOME inst, r))
                  | SOME prev =>
                      let
                        val r' = if DateTime.compareInstant (prev, inst) = EQUAL then r else r + 1
                      in
                        Array.update (rankArr, origIdx, Int64.fromInt r');
                        assign (k + 1, SOME inst, r')
                      end
                end
            val () = assign (0, NONE, 0)
          in
            T.fromVector D.i64 ([nKept], Vector.tabulate (nKept, fn i => Array.sub (rankArr, i)))
          end
      | RelCol.KReal =>
          let
            val c = RelCol.real timeCol
            val arr = Array.tabulate (nKept, fn i => (i, RelCol.get c (cd, Vector.sub (kept, i))))
            val () = ArraySort.sort (fn ((_, a), (_, b)) => Real.compare (a, b)) arr
            val rankArr = Array.array (nKept, Int64.fromInt 0)
            fun assign (k, prevOpt, r) =
              if k >= nKept then ()
              else
                let val (origIdx, v) = Array.sub (arr, k)
                in
                  case prevOpt of
                    NONE =>
                      (Array.update (rankArr, origIdx, Int64.fromInt r);
                       assign (k + 1, SOME v, r))
                  | SOME prev =>
                      let
                        val r' = if Real.== (prev, v) then r else r + 1
                      in
                        Array.update (rankArr, origIdx, Int64.fromInt r');
                        assign (k + 1, SOME v, r')
                      end
                end
            val () = assign (0, NONE, 0)
          in
            T.fromVector D.i64 ([nKept], Vector.tabulate (nKept, fn i => Array.sub (rankArr, i)))
          end
      | RelCol.KString =>
          #1 (encodeGroupColumn (mRel, timeCol, nKept, kept))
      | _ =>
          StatsError.fail (StatsError.InvalidInput,
            "unsupported panel time column kind " ^ RelCol.kindToString kind ^ " for '" ^ timeCol ^ "'")
    end

  fun panelData {formula, entityCol, timeCol, contrasts, naAction} (rel : Rel.t) =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val extra =
          case timeCol of
            NONE => [entityCol]
          | SOME tc => [entityCol, tc]
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, extra)
        val nKept = #nKept res
        val kept = #kept res
        val (entIds, entLabels) = encodeGroupColumn (mRel, entityCol, nKept, kept)
        val tIdsOpt =
          case timeCol of
            NONE => NONE
          | SOME tc => SOME (extractTimeIds (mRel, tc, nKept, kept))
      in
        {
          y = #y res,
          x = #x res,
          entityIds = entIds,
          timeIds = tIdsOpt,
          entityLabels = entLabels,
          featureNames = #featureNames res,
          keptRows = keptRowsTensor kept
        }
      end)

  (* ---- Chronological Time-Series Extraction & `CalendarSeries` Integration ---- *)

  fun timeSeriesColumn {timeCol, valueCol, naAction} (rel : Rel.t) =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val tCd = requireColData (mRel, timeCol)
        val vCd = requireColData (mRel, valueCol)
        val tKind = RelCol.dataKind tCd
        val vKind = RelCol.dataKind vCd
        val () =
          if not (isNumericOrBoolKind vKind) then
            StatsError.fail (StatsError.InvalidInput,
              "timeSeriesColumn valueCol '" ^ valueCol ^ "' must be numeric or boolean")
          else ()
        val (nKept, kept, allKept) = buildKeptRows (mRel, [timeCol, valueCol], naAction)
        val rawVals = extractNumericRealVec (mRel, valueCol, nKept, kept, allKept)

        fun sortOrder (cmp : int * int -> order) : int vector =
          let
            val arr = Array.tabulate (nKept, fn i => i)
            val () = ArraySort.sort (fn (i, j) =>
              case cmp (i, j) of
                EQUAL => Int.compare (i, j)
              | ord => ord) arr
          in
            Vector.tabulate (nKept, fn i => Array.sub (arr, i))
          end

        fun buildOutput (perm : int vector, timedOpt : real CalendarSeries.timed vector option) =
          let
            val ordTensor = T.fromVector D.i64 ([nKept],
              Vector.tabulate (nKept, fn i => Int64.fromInt (Vector.sub (kept, Vector.sub (perm, i)))))
            val valTensor = T.fromRealVector ([nKept],
              RealVector.tabulate (nKept, fn i => RealVector.sub (rawVals, Vector.sub (perm, i))))
          in
            {values = valTensor, order = ordTensor, timed = timedOpt}
          end
      in
        case tKind of
          RelCol.KDate =>
            let
              val c = RelCol.date timeCol
              val dates = Vector.tabulate (nKept, fn i => RelCol.get c (tCd, Vector.sub (kept, i)))
              val perm = sortOrder (fn (i, j) => CivilDate.compare (Vector.sub (dates, i), Vector.sub (dates, j)))
              val timedVec = Vector.tabulate (nKept, fn i =>
                let val k = Vector.sub (perm, i)
                in {date = Vector.sub (dates, k), value = RealVector.sub (rawVals, k)} end)
            in
              buildOutput (perm, SOME timedVec)
            end
        | RelCol.KInstant =>
            let
              val c = RelCol.instant timeCol
              val insts = Vector.tabulate (nKept, fn i => RelCol.get c (tCd, Vector.sub (kept, i)))
              val perm = sortOrder (fn (i, j) => DateTime.compareInstant (Vector.sub (insts, i), Vector.sub (insts, j)))
              val timedVec = Vector.tabulate (nKept, fn i =>
                let
                  val k = Vector.sub (perm, i)
                  val d = DateTime.plainDate (DateTime.instantToUtcPlain (Vector.sub (insts, k)))
                in
                  {date = d, value = RealVector.sub (rawVals, k)}
                end)
            in
              buildOutput (perm, SOME timedVec)
            end
        | RelCol.KInt =>
            let
              val c = RelCol.int timeCol
              val keys = Vector.tabulate (nKept, fn i => RelCol.get c (tCd, Vector.sub (kept, i)))
              val perm = sortOrder (fn (i, j) => Int.compare (Vector.sub (keys, i), Vector.sub (keys, j)))
            in
              buildOutput (perm, NONE)
            end
        | RelCol.KInt64 =>
            let
              val c = RelCol.int64 timeCol
              val keys = Vector.tabulate (nKept, fn i => RelCol.get c (tCd, Vector.sub (kept, i)))
              val perm = sortOrder (fn (i, j) => Int64.compare (Vector.sub (keys, i), Vector.sub (keys, j)))
            in
              buildOutput (perm, NONE)
            end
        | RelCol.KReal =>
            let
              val keys = extractNumericRealVec (mRel, timeCol, nKept, kept, allKept)
              val perm = sortOrder (fn (i, j) => Real.compare (RealVector.sub (keys, i), RealVector.sub (keys, j)))
            in
              buildOutput (perm, NONE)
            end
        | _ =>
            StatsError.fail (StatsError.InvalidInput,
              "timeSeriesColumn unsupported timeCol kind " ^ RelCol.kindToString tKind ^ " for '" ^ timeCol ^ "'")
      end)

  fun fromCalendarTimed {dateCol, valueCol} (xs : real CalendarSeries.timed vector) : Rel.t =
    translateBoundary (fn () =>
      let
        val () =
          if dateCol = "" orelse valueCol = "" then
            StatsError.fail (StatsError.InvalidConfig, "dateCol and valueCol must be non-empty")
          else if dateCol = valueCol then
            StatsError.fail (StatsError.InvalidConfig, "dateCol and valueCol must be distinct")
          else ()
        val n = Vector.length xs
        val () = checkSampleLimit n
        val dates = Vector.tabulate (n, fn i => #date (Vector.sub (xs, i)))
        val vals = RealVector.tabulate (n, fn i =>
          let val v = #value (Vector.sub (xs, i))
          in
            if Real.isFinite v then v
            else StatsError.fail (StatsError.NonFiniteInput, "non-finite value in CalendarSeries.timed")
          end)
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.date dateCol) dates,
          RelCol.fromRealVector (RelCol.real valueCol) vals
        ]
      end)

  (* ---- Formula-Driven Model Wrappers ---- *)

  fun requireResponseY (yOpt : T.f64 option) : T.f64 =
    case yOpt of
      SOME y => y
    | NONE => StatsError.fail (StatsError.InvalidFormula, "formula must specify a response variable on LHS")

  fun extractOptRealTensor (mRel : Rel.t, colOpt : string option, nKept : int,
                            kept : int vector, allKept : bool) : T.f64 option =
    case colOpt of
      NONE => NONE
    | SOME colName =>
        SOME (T.fromRealVector ([nKept], extractNumericRealVec (mRel, colName, nKept, kept, allKept)))

  fun lmRel {formula, contrasts, naAction, weights, covType, alpha} (rel : Rel.t) : Regression.ols_fit =
    translateBoundary (fn () =>
      let
        val () =
          if Option.isSome (SF.offsetVar formula) then
            StatsError.fail (StatsError.InvalidFormula,
              "lmRel does not support offset(...) terms; use glmRel with FamGaussian")
          else ()
        val mRel = Rel.materialize rel
        val extra = case weights of SOME w => [w] | NONE => []
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, extra)
        val y = requireResponseY (#y res)
        val wOpt = extractOptRealTensor (mRel, weights, #nKept res, #kept res, #allKept res)
      in
        Regression.fitOls {
          x = #x res,
          y = y,
          weights = wOpt,
          featureNames = SOME (#featureNames res),
          covType = covType,
          alpha = alpha
        }
      end)

  fun glmRel {formula, family, link, contrasts, naAction, trials, weights, covType, maxIter, tol, alpha}
             (rel : Rel.t) : Glm.glm_fit =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val extra =
          (case trials of SOME t => [t] | NONE => [])
          @ (case weights of SOME w => [w] | NONE => [])
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, extra)
        val y = requireResponseY (#y res)
        val trOpt = extractOptRealTensor (mRel, trials, #nKept res, #kept res, #allKept res)
        val wOpt = extractOptRealTensor (mRel, weights, #nKept res, #kept res, #allKept res)
      in
        Glm.fit {
          family = family,
          link = link,
          x = #x res,
          y = y,
          trials = trOpt,
          weights = wOpt,
          offset = #offset res,
          xInflate = NONE,
          featureNames = SOME (#featureNames res),
          covType = covType,
          maxIter = maxIter,
          tol = tol,
          alpha = alpha
        }
      end)

  fun gamRel {formula, family, link, contrasts, naAction, weights, criterion, maxIter, tol, alpha}
             (rel : Rel.t) : Gam.gam_fit =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val sTerms = SF.smoothTerms formula
        val () =
          if List.null sTerms then
            StatsError.fail (StatsError.InvalidFormula, "gamRel requires at least one s(...) smooth term")
          else ()
        val extra = case weights of SOME w => [w] | NONE => []
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, true, extra)
        val y = requireResponseY (#y res)
        val nKept = #nKept res
        val kept = #kept res
        val allKept = #allKept res
        val wOpt = extractOptRealTensor (mRel, weights, nKept, kept, allKept)
        val smoothSpecs =
          List.map (fn {var, kind, df} =>
            let
              val xv = T.fromRealVector ([nKept], extractNumericRealVec (mRel, var, nKept, kept, allKept))
              val sName = "s(" ^ var ^ ")"
            in
              case kind of
                SF.SmoothBspline =>
                  Gam.Bspline {name = sName, x = xv, k = df, degree = 3, penaltyOrder = 2}
              | SF.SmoothCubic =>
                  Gam.Cubic {name = sName, x = xv, k = df}
              | SF.SmoothNatural =>
                  Gam.Natural {name = sName, x = xv, k = df}
              | SF.SmoothThinPlate =>
                  Gam.ThinPlate {name = sName, x = xv, k = df, m = NONE}
            end) sTerms
        val pCols = Vector.length (#featureNames res)
        val (xParamOpt, pNamesOpt) =
          if pCols > 0 then (SOME (#x res), SOME (#featureNames res))
          else (NONE, NONE)
      in
        Gam.fitGam {
          family = family,
          link = link,
          y = y,
          xParametric = xParamOpt,
          parametricNames = pNamesOpt,
          smooths = smoothSpecs,
          weights = wOpt,
          offset = #offset res,
          criterion = criterion,
          fixedLambda = NONE,
          maxIter = maxIter,
          tol = tol,
          alpha = alpha
        }
      end)

  fun lmerRel {formula, contrasts, naAction, reml, weights, maxIter, tol, alpha}
              (rel : Rel.t) : MixedEffects.lmer_fit =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val rTerms = SF.randomTerms formula
        val () =
          if List.null rTerms then
            StatsError.fail (StatsError.InvalidFormula,
              "lmerRel requires at least one random-effect term '(... | ...)'")
          else ()
        val extra = case weights of SOME w => [w] | NONE => []
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, true, false, extra)
        val y = requireResponseY (#y res)
        val nKept = #nKept res
        val kept = #kept res
        val allKept = #allKept res
        val randoms = buildRandomSpecs (mRel, rTerms, nKept, kept, allKept)
        val wOpt = extractOptRealTensor (mRel, weights, nKept, kept, allKept)
      in
        MixedEffects.fitLmer {
          reml = reml,
          x = #x res,
          y = y,
          random = randoms,
          weights = wOpt,
          offset = #offset res,
          featureNames = SOME (#featureNames res),
          maxIter = maxIter,
          tol = tol,
          alpha = alpha
        }
      end)

  fun glmerRel {formula, family, link, nAgq, contrasts, naAction, trials, weights, maxIter, tol, alpha}
               (rel : Rel.t) : MixedEffects.glmer_fit =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val rTerms = SF.randomTerms formula
        val () =
          if List.null rTerms then
            StatsError.fail (StatsError.InvalidFormula,
              "glmerRel requires at least one random-effect term '(... | ...)'")
          else ()
        val extra =
          (case trials of SOME t => [t] | NONE => [])
          @ (case weights of SOME w => [w] | NONE => [])
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, true, false, extra)
        val y = requireResponseY (#y res)
        val nKept = #nKept res
        val kept = #kept res
        val allKept = #allKept res
        val randoms = buildRandomSpecs (mRel, rTerms, nKept, kept, allKept)
        val trOpt = extractOptRealTensor (mRel, trials, nKept, kept, allKept)
        val wOpt = extractOptRealTensor (mRel, weights, nKept, kept, allKept)
      in
        MixedEffects.fitGlmer {
          family = family,
          link = link,
          nAgq = nAgq,
          x = #x res,
          y = y,
          trials = trOpt,
          weights = wOpt,
          offset = #offset res,
          random = randoms,
          featureNames = SOME (#featureNames res),
          maxIter = maxIter,
          tol = tol,
          alpha = alpha
        }
      end)

  fun stripInterceptFromDesign (x : T.f64, names : string vector) : T.f64 * string vector =
    let
      val p = Vector.length names
    in
      if p > 0 andalso Vector.sub (names, 0) = "(Intercept)" then
        let
          val xNoIc = T.contiguous (T.slice (x, [T.All, T.Range {start = SOME 1, stop = NONE, step = NONE}]))
          val namesNoIc = Vector.tabulate (p - 1, fn j => Vector.sub (names, j + 1))
        in
          (xNoIc, namesNoIc)
        end
      else
        (x, names)
    end

  fun coxPhRel {formula, contrasts, naAction, strata, weights, cluster, robust,
                tieMethod, ridge, alpha, maxIter, tol} (rel : Rel.t) : Survival.cox_fit =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val (startColOpt, timeCol, eventCol) =
          case SF.lhsOf formula of
            SF.LhsSurv {time, event} => (NONE, time, event)
          | SF.LhsSurvInterval {startCol, stopCol, event} => (SOME startCol, stopCol, event)
          | _ =>
              StatsError.fail (StatsError.InvalidFormula,
                "coxPhRel requires Surv(time, event) or Surv(start, stop, event) on LHS")
        val extra =
          (case strata of SOME s => [s] | NONE => [])
          @ (case weights of SOME w => [w] | NONE => [])
          @ (case cluster of SOME c => [c] | NONE => [])
        val res = buildFormulaComponents (mRel, formula, contrasts, naAction, false, false, extra)
        val nKept = #nKept res
        val kept = #kept res
        val allKept = #allKept res
        val (xCov, featCov) = stripInterceptFromDesign (#x res, #featureNames res)
        val () =
          if Vector.length featCov = 0 then
            StatsError.fail (StatsError.InvalidFormula, "coxPhRel requires at least one covariate")
          else ()
        val startOpt =
          case startColOpt of
            NONE => NONE
          | SOME sc => SOME (T.fromRealVector ([nKept], extractNumericRealVec (mRel, sc, nKept, kept, allKept)))
        val timeT = T.fromRealVector ([nKept], extractNumericRealVec (mRel, timeCol, nKept, kept, allKept))
        val eventT = T.fromVector D.i64 ([nKept], extractInt64IdVec (mRel, eventCol, nKept, kept))
        val strataOpt =
          case strata of
            NONE => NONE
          | SOME sc => SOME (#1 (encodeGroupColumn (mRel, sc, nKept, kept)))
        val clusterOpt =
          case cluster of
            NONE => NONE
          | SOME cc => SOME (#1 (encodeGroupColumn (mRel, cc, nKept, kept)))
        val wOpt = extractOptRealTensor (mRel, weights, nKept, kept, allKept)
      in
        Survival.fitCoxPh {
          time = timeT,
          event = eventT,
          x = xCov,
          startTime = startOpt,
          strata = strataOpt,
          offset = #offset res,
          weights = wOpt,
          cluster = clusterOpt,
          robust = robust,
          tieMethod = tieMethod,
          ridge = ridge,
          featureNames = SOME featCov,
          alpha = alpha,
          maxIter = maxIter,
          tol = tol
        }
      end)

  fun kmRel {formula, naAction, weights, confLevel} (rel : Rel.t) : (string * Survival.km_fit) vector =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val (startColOpt, timeCol, eventCol) =
          case SF.lhsOf formula of
            SF.LhsSurv {time, event} => (NONE, time, event)
          | SF.LhsSurvInterval {startCol, stopCol, event} => (SOME startCol, stopCol, event)
          | _ =>
              StatsError.fail (StatsError.InvalidFormula,
                "kmRel requires Surv(time, event) or Surv(start, stop, event) on LHS")
        val expandedTerms = expandDotTerms (mRel, formula, [])
        val groupVars =
          List.concat (List.map (fn fs =>
            List.map (fn fac =>
              case fac of
                SF.FactorVar v => v
              | SF.FactorContrast (v, _) => v
              | SF.FactorTransform ("factor", v) => v
              | SF.FactorTransform ("as.factor", v) => v
              | _ =>
                  StatsError.fail (StatsError.InvalidFormula,
                    "kmRel RHS supports only categorical/grouping variables or '~ 1'")) fs) expandedTerms)
        val groupVars = dedupStrings groupVars
        val extra = (case weights of SOME w => [w] | NONE => []) @ groupVars
        val refCols = referencedFormulaCols (mRel, formula, expandedTerms, false, false, extra)
        val (nKept, kept, allKept) = buildKeptRows (mRel, refCols, naAction)
        val timeRv = extractNumericRealVec (mRel, timeCol, nKept, kept, allKept)
        val eventIv = extractInt64IdVec (mRel, eventCol, nKept, kept)
        val startRvOpt =
          case startColOpt of
            NONE => NONE
          | SOME sc => SOME (extractNumericRealVec (mRel, sc, nKept, kept, allKept))
        val wRvOpt =
          case weights of
            NONE => NONE
          | SOME wc => SOME (extractNumericRealVec (mRel, wc, nKept, kept, allKept))
      in
        if List.null groupVars then
          let
            val fit = Survival.kaplanMeier {
              time = T.fromRealVector ([nKept], timeRv),
              event = T.fromVector D.i64 ([nKept], eventIv),
              entry = Option.map (fn rv => T.fromRealVector ([nKept], rv)) startRvOpt,
              weights = Option.map (fn rv => T.fromRealVector ([nKept], rv)) wRvOpt,
              confLevel = confLevel
            }
          in
            Vector.fromList [("overall", fit)]
          end
        else
          let
            val groupColDatas = List.map (fn v => (v, requireColData (mRel, v))) groupVars
            val rowKeysAndLabels = Vector.tabulate (nKept, fn i =>
              let
                val origR = Vector.sub (kept, i)
                val vals = List.map (fn (v, cd) => (v, RelCol.showAt (cd, origR))) groupColDatas
                val key = String.concat (List.map (fn (_, s) => Int.toString (String.size s) ^ ":" ^ s) vals)
                val lbl = String.concatWith ", " (List.map (fn (v, s) => v ^ "=" ^ s) vals)
              in
                (key, lbl)
              end)
            val buckets =
              let
                fun addRow (i, mp) =
                  let
                    val (key, lbl) = Vector.sub (rowKeysAndLabels, i)
                    val cur = case StringMap.find (mp, key) of SOME (_, xs) => xs | NONE => []
                  in
                    StringMap.insert (mp, key, (lbl, i :: cur))
                  end
                fun lp (i, mp) =
                  if i >= nKept then mp else lp (i + 1, addRow (i, mp))
                val raw = StringMap.toList (lp (0, StringMap.empty))
                val sorted =
                  ListSort.sort (fn ((k1, (l1, _)), (k2, (l2, _))) =>
                    case String.compare (l1, l2) of
                      EQUAL => String.compare (k1, k2)
                    | ord => ord) raw
              in
                List.map #2 sorted
              end
            fun fitGroup (lbl, revIdxs) =
              let
                val idxs = Vector.fromList (List.rev revIdxs)
                val m = Vector.length idxs
                val tVec = RealVector.tabulate (m, fn k => RealVector.sub (timeRv, Vector.sub (idxs, k)))
                val eVec = Vector.tabulate (m, fn k => Vector.sub (eventIv, Vector.sub (idxs, k)))
                val sOpt = Option.map (fn rv =>
                  T.fromRealVector ([m], RealVector.tabulate (m, fn k => RealVector.sub (rv, Vector.sub (idxs, k)))))
                  startRvOpt
                val wOpt = Option.map (fn rv =>
                  T.fromRealVector ([m], RealVector.tabulate (m, fn k => RealVector.sub (rv, Vector.sub (idxs, k)))))
                  wRvOpt
                val fit = Survival.kaplanMeier {
                  time = T.fromRealVector ([m], tVec),
                  event = T.fromVector D.i64 ([m], eVec),
                  entry = sOpt,
                  weights = wOpt,
                  confLevel = confLevel
                }
              in
                (lbl, fit)
              end
          in
            Vector.fromList (List.map fitGroup buckets)
          end
      end)

  (* ---- `broom`-Style Tidy Tables ---- *)

  fun coefRowsToRel (rows : Regression.coef_row vector, includeAliased : bool) : Rel.t =
    let
      val terms = Vector.map #name rows
      val ests = RealVector.tabulate (Vector.length rows, fn i => #estimate (Vector.sub (rows, i)))
      val ses = RealVector.tabulate (Vector.length rows, fn i => #se (Vector.sub (rows, i)))
      val stats = RealVector.tabulate (Vector.length rows, fn i => #stat (Vector.sub (rows, i)))
      val pvals = RealVector.tabulate (Vector.length rows, fn i => #pValue (Vector.sub (rows, i)))
      val ciLos = RealVector.tabulate (Vector.length rows, fn i => #ciLo (Vector.sub (rows, i)))
      val ciHis = RealVector.tabulate (Vector.length rows, fn i => #ciHi (Vector.sub (rows, i)))
      val baseCols = [
        RelCol.fromVector (RelCol.string "term") terms,
        RelCol.fromRealVector (RelCol.real "estimate") ests,
        RelCol.fromRealVector (RelCol.real "std_error") ses,
        RelCol.fromRealVector (RelCol.real "statistic") stats,
        RelCol.fromRealVector (RelCol.real "p_value") pvals,
        RelCol.fromRealVector (RelCol.real "conf_low") ciLos,
        RelCol.fromRealVector (RelCol.real "conf_high") ciHis
      ]
      val cols =
        if includeAliased then
          baseCols @ [RelCol.fromVector (RelCol.bool "aliased") (Vector.map #aliased rows)]
        else baseCols
    in
      Rel.fromColumns cols
    end

  fun tidyOls (fit : Regression.ols_fit) : Rel.t =
    translateBoundary (fn () => coefRowsToRel (Regression.coefTable fit, true))

  fun tidyGlm (fit : Glm.glm_fit) : Rel.t =
    translateBoundary (fn () => coefRowsToRel (Glm.coefTable fit, true))

  fun tidyGam (fit : Gam.gam_fit) : Rel.t =
    translateBoundary (fn () =>
      let
        val pRows = Gam.coefTable fit
        val sRows = Gam.smoothTable fit
        val np = Vector.length pRows
        val ns = Vector.length sRows
        val nTot = np + ns
        val kinds = Vector.tabulate (nTot, fn i => if i < np then "parametric" else "smooth")
        val terms = Vector.tabulate (nTot, fn i =>
          if i < np then #name (Vector.sub (pRows, i))
          else #name (Vector.sub (sRows, i - np)))
        val ests = Vector.tabulate (nTot, fn i =>
          if i < np then SOME (#estimate (Vector.sub (pRows, i))) else NONE)
        val ses = Vector.tabulate (nTot, fn i =>
          if i < np then SOME (#se (Vector.sub (pRows, i))) else NONE)
        val edfs = Vector.tabulate (nTot, fn i =>
          if i < np then SOME 1.0 else SOME (#edf (Vector.sub (sRows, i - np))))
        val refDfs = Vector.tabulate (nTot, fn i =>
          if i < np then SOME 1.0 else SOME (#refDf (Vector.sub (sRows, i - np))))
        val stats = RealVector.tabulate (nTot, fn i =>
          if i < np then #stat (Vector.sub (pRows, i))
          else #stat (Vector.sub (sRows, i - np)))
        val pvals = RealVector.tabulate (nTot, fn i =>
          if i < np then #pValue (Vector.sub (pRows, i))
          else #pValue (Vector.sub (sRows, i - np)))
        val ciLos = Vector.tabulate (nTot, fn i =>
          if i < np then SOME (#ciLo (Vector.sub (pRows, i))) else NONE)
        val ciHis = Vector.tabulate (nTot, fn i =>
          if i < np then SOME (#ciHi (Vector.sub (pRows, i))) else NONE)
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.string "kind") kinds,
          RelCol.fromVector (RelCol.string "term") terms,
          RelCol.fromOptVector (RelCol.real "estimate") ests,
          RelCol.fromOptVector (RelCol.real "std_error") ses,
          RelCol.fromOptVector (RelCol.real "edf") edfs,
          RelCol.fromOptVector (RelCol.real "ref_df") refDfs,
          RelCol.fromRealVector (RelCol.real "statistic") stats,
          RelCol.fromRealVector (RelCol.real "p_value") pvals,
          RelCol.fromOptVector (RelCol.real "conf_low") ciLos,
          RelCol.fromOptVector (RelCol.real "conf_high") ciHis
        ]
      end)

  fun tidyLmer (dfMethod : MixedEffects.df_method) (fit : MixedEffects.lmer_fit) : Rel.t =
    translateBoundary (fn () =>
      let
        val feRows = MixedEffects.fixedEffects dfMethod fit
        val vcRows = MixedEffects.varianceComponents fit
        val feList = List.tabulate (Vector.length feRows, fn i =>
          let val r = Vector.sub (feRows, i)
          in {
            effect = "fixed",
            group = NONE : string option,
            term = #name r,
            estimate = #estimate r,
            se = SOME (#se r),
            df = #df r,
            stat = SOME (#stat r),
            pValue = SOME (#pValue r),
            ciLo = SOME (#ciLo r),
            ciHi = SOME (#ciHi r)
          } end)
        val vcList =
          List.concat (List.tabulate (Vector.length vcRows, fn idx =>
            let
              val vc = Vector.sub (vcRows, idx)
              val tName = #termName vc
              val cNames = #colNames vc
              val q = Vector.length cNames
              val sdRows = List.tabulate (q, fn j =>
                {
                  effect = "ran_pars",
                  group = SOME tName,
                  term = "sd__" ^ Vector.sub (cNames, j),
                  estimate = T.get (#sd vc, [j]),
                  se = NONE,
                  df = NONE,
                  stat = NONE,
                  pValue = NONE,
                  ciLo = NONE,
                  ciHi = NONE
                })
              val corrRows =
                List.concat (List.tabulate (q, fn i =>
                  List.tabulate (Int.max (0, q - i - 1), fn off =>
                    let val j = i + 1 + off
                    in {
                      effect = "ran_pars",
                      group = SOME tName,
                      term = "cor__" ^ Vector.sub (cNames, i) ^ "." ^ Vector.sub (cNames, j),
                      estimate = T.get (#corr vc, [i, j]),
                      se = NONE,
                      df = NONE,
                      stat = NONE,
                      pValue = NONE,
                      ciLo = NONE,
                      ciHi = NONE
                    } end)))
            in
              sdRows @ corrRows
            end))
        val all = Vector.fromList (feList @ vcList)
        val n = Vector.length all
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.string "effect") (Vector.map #effect all),
          RelCol.fromOptVector (RelCol.string "group") (Vector.map #group all),
          RelCol.fromVector (RelCol.string "term") (Vector.map #term all),
          RelCol.fromRealVector (RelCol.real "estimate") (RealVector.tabulate (n, fn i => #estimate (Vector.sub (all, i)))),
          RelCol.fromOptVector (RelCol.real "std_error") (Vector.map #se all),
          RelCol.fromOptVector (RelCol.real "df") (Vector.map #df all),
          RelCol.fromOptVector (RelCol.real "statistic") (Vector.map #stat all),
          RelCol.fromOptVector (RelCol.real "p_value") (Vector.map #pValue all),
          RelCol.fromOptVector (RelCol.real "conf_low") (Vector.map #ciLo all),
          RelCol.fromOptVector (RelCol.real "conf_high") (Vector.map #ciHi all)
        ]
      end)

  fun tidyCoxPh (fit : Survival.cox_fit) : Rel.t =
    translateBoundary (fn () =>
      let
        val rows = Survival.coxCoefTable fit
        val n = Vector.length rows
        val hrs = RealVector.tabulate (n, fn i => Math.exp (#estimate (Vector.sub (rows, i))))
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.string "term") (Vector.map #name rows),
          RelCol.fromRealVector (RelCol.real "estimate") (RealVector.tabulate (n, fn i => #estimate (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "std_error") (RealVector.tabulate (n, fn i => #se (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "statistic") (RealVector.tabulate (n, fn i => #stat (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "p_value") (RealVector.tabulate (n, fn i => #pValue (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "conf_low") (RealVector.tabulate (n, fn i => #ciLo (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "conf_high") (RealVector.tabulate (n, fn i => #ciHi (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "hazard_ratio") hrs,
          RelCol.fromVector (RelCol.bool "aliased") (Vector.map #aliased rows)
        ]
      end)

  fun tidyAft (fit : Survival.aft_fit) : Rel.t =
    translateBoundary (fn () => coefRowsToRel (Survival.aftCoefTable fit, true))

  fun tidyArima (fit : TimeSeries.arima_fit) : Rel.t =
    translateBoundary (fn () => coefRowsToRel (TimeSeries.arimaCoefTable fit, false))

  fun tidyGarch (fit : TimeSeries.garch_fit) : Rel.t =
    translateBoundary (fn () =>
      let
        val rows = TimeSeries.garchCoefTable fit
        val qmlRows = TimeSeries.garchQmlCoefTable fit
        val n = Vector.length rows
        val qmlSes = RealVector.tabulate (n, fn i => #se (Vector.sub (qmlRows, i)))
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.string "term") (Vector.map #name rows),
          RelCol.fromRealVector (RelCol.real "estimate") (RealVector.tabulate (n, fn i => #estimate (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "std_error") (RealVector.tabulate (n, fn i => #se (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "qml_std_error") qmlSes,
          RelCol.fromRealVector (RelCol.real "statistic") (RealVector.tabulate (n, fn i => #stat (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "p_value") (RealVector.tabulate (n, fn i => #pValue (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "conf_low") (RealVector.tabulate (n, fn i => #ciLo (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "conf_high") (RealVector.tabulate (n, fn i => #ciHi (Vector.sub (rows, i))))
        ]
      end)

  fun tidyMcmc {hdiProb} (idata : Mcmc.inference_data) : Rel.t =
    translateBoundary (fn () =>
      let
        val rows = McmcDiag.summarize {hdiProb = hdiProb} idata
        val n = Vector.length rows
      in
        Rel.fromColumns [
          RelCol.fromVector (RelCol.string "term") (Vector.map #name rows),
          RelCol.fromRealVector (RelCol.real "estimate") (RealVector.tabulate (n, fn i => #mean (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "std_error") (RealVector.tabulate (n, fn i => #sd (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "hdi_low") (RealVector.tabulate (n, fn i => #hdiLo (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "hdi_high") (RealVector.tabulate (n, fn i => #hdiHi (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "q05") (RealVector.tabulate (n, fn i => #q05 (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "median") (RealVector.tabulate (n, fn i => #median (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "q95") (RealVector.tabulate (n, fn i => #q95 (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "mcse_mean") (RealVector.tabulate (n, fn i => #mcseMean (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "mcse_sd") (RealVector.tabulate (n, fn i => #mcseSd (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "ess_bulk") (RealVector.tabulate (n, fn i => #essBulk (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "ess_tail") (RealVector.tabulate (n, fn i => #essTail (Vector.sub (rows, i)))),
          RelCol.fromRealVector (RelCol.real "r_hat") (RealVector.tabulate (n, fn i => #rHat (Vector.sub (rows, i))))
        ]
      end)

  (* ---- `broom`-Style Glance Tables ---- *)

  fun colReal1 (nm : string, v : real) : RelCol.col_data =
    RelCol.fromRealVector (RelCol.real nm) (RealVector.fromList [v])

  fun colInt1 (nm : string, v : int) : RelCol.col_data =
    RelCol.fromList (RelCol.int nm) [v]

  fun colBool1 (nm : string, v : bool) : RelCol.col_data =
    RelCol.fromList (RelCol.bool nm) [v]

  fun glanceOls (fit : Regression.ols_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = Regression.summary fit
      in
        Rel.fromColumns [
          colReal1 ("r_squared", #rSquared s),
          colReal1 ("adj_r_squared", #adjRSquared s),
          colReal1 ("sigma", #sigma s),
          colReal1 ("statistic", #fStat s),
          colReal1 ("p_value", #fPValue s),
          colInt1 ("df", #dfModel s),
          colInt1 ("df_residual", #dfResid s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("aic", #aic s),
          colReal1 ("aicc", #aicc s),
          colReal1 ("bic", #bic s),
          colInt1 ("nobs", #n s),
          colInt1 ("rank", #rank s)
        ]
      end)

  fun glanceGlm (fit : Glm.glm_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = Glm.summary fit
      in
        Rel.fromColumns [
          colReal1 ("null_deviance", #nullDeviance s),
          colInt1 ("df_null", #dfNull s),
          colReal1 ("deviance", #deviance s),
          colInt1 ("df_residual", #dfResid s),
          colReal1 ("pearson_chi2", #pearsonChi2 s),
          colReal1 ("dispersion", #dispersion s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("aic", #aic s),
          colReal1 ("aicc", #aicc s),
          colReal1 ("bic", #bic s),
          colReal1 ("mcfadden_r2", #pseudoR2McFadden s),
          colReal1 ("nagelkerke_r2", #pseudoR2Nagelkerke s),
          colInt1 ("nobs", #n s),
          colInt1 ("iterations", #iterations s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceGam (fit : Gam.gam_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = Gam.summary fit
      in
        Rel.fromColumns [
          colReal1 ("edf", #edf s),
          colReal1 ("df_residual", #dfResid s),
          colReal1 ("deviance", #deviance s),
          colReal1 ("null_deviance", #nullDeviance s),
          colReal1 ("deviance_explained", #devianceExplained s),
          colReal1 ("scale", #scale s),
          colReal1 ("gcv", #gcv s),
          colReal1 ("ubre", #ubre s),
          colReal1 ("reml", #reml s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("aic", #aic s),
          colReal1 ("bic", #bic s),
          colInt1 ("nobs", #n s),
          colInt1 ("iterations", #iterations s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceLmer (fit : MixedEffects.lmer_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = MixedEffects.summaryLmer fit
      in
        Rel.fromColumns [
          colInt1 ("nobs", #n s),
          colInt1 ("n_params", #p s),
          colInt1 ("n_random", #q s),
          colBool1 ("reml", #reml s),
          colReal1 ("sigma", #sigma s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("deviance", #deviance s),
          colReal1 ("aic", #aic s),
          colReal1 ("bic", #bic s),
          colReal1 ("reml_grad_norm", #remlGradientNorm s),
          colInt1 ("iterations", #iterations s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceCoxPh (fit : Survival.cox_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = Survival.coxSummary fit
      in
        Rel.fromColumns [
          colInt1 ("nobs", #n s),
          colInt1 ("n_events", #nEvents s),
          colInt1 ("rank", #rank s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("null_log_lik", #nullLogLik s),
          colReal1 ("lrt_stat", #lrtStat s),
          colReal1 ("lrt_p_value", #lrtPValue s),
          colReal1 ("score_stat", #scoreStat s),
          colReal1 ("score_p_value", #scorePValue s),
          colReal1 ("wald_stat", #waldStat s),
          colReal1 ("wald_p_value", #waldPValue s),
          colReal1 ("concordance", #concordance s),
          colReal1 ("concordance_se", #concordanceSe s),
          colInt1 ("iterations", #iterations s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceAft (fit : Survival.aft_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = Survival.aftSummary fit
      in
        Rel.fromColumns [
          colInt1 ("nobs", #n s),
          colInt1 ("n_events", #nEvents s),
          colReal1 ("scale", #scale s),
          colReal1 ("scale_se", #scaleSe s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("null_log_lik", #nullLogLik s),
          colReal1 ("lrt_stat", #lrtStat s),
          colReal1 ("lrt_p_value", #lrtPValue s),
          colReal1 ("aic", #aic s),
          colReal1 ("bic", #bic s),
          colInt1 ("iterations", #iterations s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceArima (fit : TimeSeries.arima_fit) : Rel.t =
    translateBoundary (fn () =>
      let
        val s = TimeSeries.arimaSummary fit
        val ord = #order s
        val seas = #seasonal s
      in
        Rel.fromColumns [
          colInt1 ("p", #p ord),
          colInt1 ("d", #d ord),
          colInt1 ("q", #q ord),
          colInt1 ("seasonal_p", #P seas),
          colInt1 ("seasonal_d", #D seas),
          colInt1 ("seasonal_q", #Q seas),
          colInt1 ("period", #s seas),
          colInt1 ("nobs", #n s),
          colInt1 ("n_eff", #nEff s),
          colReal1 ("sigma2", #sigma2 s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("aic", #aic s),
          colReal1 ("aicc", #aicc s),
          colReal1 ("bic", #bic s),
          colBool1 ("converged", #converged s)
        ]
      end)

  fun glanceGarch (fit : TimeSeries.garch_fit) : Rel.t =
    translateBoundary (fn () =>
      let val s = TimeSeries.garchSummary fit
      in
        Rel.fromColumns [
          colInt1 ("p", #p s),
          colInt1 ("q", #q s),
          colInt1 ("nobs", #n s),
          colReal1 ("log_lik", #logLik s),
          colReal1 ("aic", #aic s),
          colReal1 ("bic", #bic s),
          colReal1 ("persistence", #persistence s),
          colBool1 ("converged", #converged s)
        ]
      end)

  (* ---- `broom`-Style Augment Columns ---- *)

  fun replaceOrAppendCols (rel : Rel.t, newCols : RelCol.col_data list) : Rel.t =
    let
      val mRel = Rel.materialize rel
      val existing = Rel.columns mRel
      val replaceMap =
        List.foldl (fn (cd, mp) => StringMap.insert (mp, RelCol.dataName cd, cd))
          StringMap.empty newCols
      val existingSet =
        List.foldl (fn (cd, mp) => StringMap.insert (mp, RelCol.dataName cd, ()))
          StringMap.empty existing
      val updatedExisting =
        List.map (fn cd =>
          case StringMap.find (replaceMap, RelCol.dataName cd) of
            SOME newCd => newCd
          | NONE => cd) existing
      val appended =
        List.filter (fn cd => not (StringMap.member (existingSet, RelCol.dataName cd))) newCols
      val outCols = updatedExisting @ appended
      val overwrittenNames =
        List.foldr (fn (cd, acc) =>
          let val nm = RelCol.dataName cd
          in if StringMap.member (existingSet, nm) then nm :: acc else acc end)
          [] newCols
      val outFds =
        if List.null overwrittenNames then Rel.fds mRel
        else
          let
            val overSet = FdSet.setFromList overwrittenNames
            val surviving =
              List.foldr (fn ({lhs, rhs}, acc) =>
                if not (List.null (FdSet.setToList (FdSet.setInter (lhs, overSet)))) then acc
                else
                  let val rhs' = FdSet.setDiff (rhs, overSet)
                  in if List.null (FdSet.setToList rhs') then acc else {lhs = lhs, rhs = rhs'} :: acc end)
                [] (FdSet.toList (Rel.fds mRel))
          in
            FdSet.fromList surviving
          end
    in
      Rel.fromColumnsRaw {
        columns = outCols,
        fds = outFds,
        rejectNaN = Rel.rejectNaN mRel
      }
    end

  fun makeRealCol (colName : string, t : T.f64) : RelCol.col_data =
    RelCol.fromRealVector (RelCol.real colName) (T.toRealVector (T.contiguous t))

  fun checkAugmentNrows (ctx : string, nr : int, nFit : int) : unit =
    if nr <> nFit then
      StatsError.fail (StatsError.ShapeMismatch,
        ctx ^ ": relation row count (" ^ Int.toString nr ^
        ") does not match fitted model n (" ^ Int.toString nFit ^ ")")
    else ()

  fun augmentOls (fit : Regression.ols_fit) (rel : Rel.t) : Rel.t =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val s = Regression.summary fit
        val () = checkAugmentNrows ("augmentOls", Rel.nrows mRel, #n s)
        val baseCols = [
          makeRealCol (".fitted", Regression.fittedValues fit),
          makeRealCol (".resid", Regression.residuals fit)
        ]
        val extraCols =
          if #dfResid s >= 1 then
            let val d = Regression.diagnostics fit
            in
              [
                makeRealCol (".hat", #leverage d),
                makeRealCol (".cooksd", #cooksD d),
                makeRealCol (".std_resid", #studentizedResid d)
              ]
            end
          else []
      in
        replaceOrAppendCols (mRel, baseCols @ extraCols)
      end)

  fun augmentGlm (fit : Glm.glm_fit) (rel : Rel.t) : Rel.t =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val s = Glm.summary fit
        val () = checkAugmentNrows ("augmentGlm", Rel.nrows mRel, #n s)
        val cols = [
          makeRealCol (".resid", Glm.residuals Glm.ResidResponse fit),
          makeRealCol (".pearson_resid", Glm.residuals Glm.ResidPearson fit),
          makeRealCol (".deviance_resid", Glm.residuals Glm.ResidDeviance fit),
          makeRealCol (".working_resid", Glm.residuals Glm.ResidWorking fit)
        ]
      in
        replaceOrAppendCols (mRel, cols)
      end)

  fun augmentLmer (fit : MixedEffects.lmer_fit) (rel : Rel.t) : Rel.t =
    translateBoundary (fn () =>
      let
        val mRel = Rel.materialize rel
        val s = MixedEffects.summaryLmer fit
        val () = checkAugmentNrows ("augmentLmer", Rel.nrows mRel, #n s)
        val cols = [
          makeRealCol (".fitted", MixedEffects.lmerFitted fit),
          makeRealCol (".resid", MixedEffects.lmerResiduals fit)
        ]
      in
        replaceOrAppendCols (mRel, cols)
      end)
end
