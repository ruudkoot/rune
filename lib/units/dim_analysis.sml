(* Exact `Rational.t` dimensional analysis engine (Buckingham Pi, scaling laws,
   formula homogeneity, rank, and change of basis).

   Implements: DIM_ANALYSIS *)
structure DimAnalysis :> DIM_ANALYSIS =
struct
  type var_spec = {
    name : string,
    dim : Dimension.t
  }

  type pi_group = {
    label : string,
    factors : (string * Rational.t) list
  }

  datatype scaling_solution =
      Unique of (string * Rational.t) list
    | Underdetermined of {
        particular : (string * Rational.t) list,
        nullspace : (string * Rational.t) list list
      }
    | Inconsistent of string

  datatype dim_expr =
      DimConst of Dimension.t
    | DimVar of string
    | DimAdd of dim_expr * dim_expr
    | DimSub of dim_expr * dim_expr
    | DimMul of dim_expr * dim_expr
    | DimDiv of dim_expr * dim_expr
    | DimPow of dim_expr * int
    | DimPowRat of dim_expr * Rational.t
    | DimUnaryDimless of string * dim_expr
    | DimTrig of string * dim_expr

  datatype check_result =
      Homogeneous of Dimension.t
    | Inhomogeneous of {
        message : string,
        expected : Dimension.t option,
        actual : Dimension.t option
      }

  (* ---- Exact Rational Matrix Helpers ---- *)

  fun collectBases (dims : Dimension.t list) : Dimension.base_dim list =
    let
      val all = List.concat (List.map (fn d => List.map #1 (Dimension.exponents d)) dims)
      val sorted = ListSort.sort Dimension.compareBase all
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: (rest as y :: _)) =
            if Dimension.compareBase (x, y) = EQUAL then dedup rest
            else x :: dedup rest
    in
      dedup sorted
    end

  fun buildMatrix (bases : Dimension.base_dim list, dims : Dimension.t list)
      : Rational.t array array =
    let
      val baseVec = Vector.fromList bases
      val m = Vector.length baseVec
      val dimVec = Vector.fromList dims
      val n = Vector.length dimVec
    in
      Array.tabulate (m, fn r =>
        let
          val b = Vector.sub (baseVec, r)
        in
          Array.tabulate (n, fn c => Dimension.exponentOf (Vector.sub (dimVec, c), b))
        end)
    end

  (* Performs exact RREF over the first nCols columns of an m x totalCols matrix.
     Returns (pivotColsList, pivotRowOfColOpt). *)
  fun rrefInPlace (mat : Rational.t array array, m : int, nCols : int, totalCols : int)
      : int list * int option array =
    let
      val pivRowOfCol = Array.array (nCols, NONE)
      fun swapRows (r1, r2) =
        if r1 = r2 then ()
        else
          let
            val row1 = Array.sub (mat, r1)
            val row2 = Array.sub (mat, r2)
          in
            Array.update (mat, r1, row2);
            Array.update (mat, r2, row1)
          end
      fun loop (row, col, pivAcc) =
        if row >= m orelse col >= nCols then (List.rev pivAcc, pivRowOfCol)
        else
          let
            fun findPivot r =
              if r >= m then NONE
              else if not (Rational.isZero (Array.sub (Array.sub (mat, r), col))) then SOME r
              else findPivot (r + 1)
          in
            case findPivot row of
              NONE => loop (row, col + 1, pivAcc)
            | SOME pRow =>
                let
                  val () = swapRows (row, pRow)
                  val pivRowArr = Array.sub (mat, row)
                  val pivVal = Array.sub (pivRowArr, col)
                  fun scaleCol c =
                    if c >= totalCols then ()
                    else
                      let
                        val cur = Array.sub (pivRowArr, c)
                      in
                        Array.update (pivRowArr, c, Rational./ (cur, pivVal));
                        scaleCol (c + 1)
                      end
                  val () = scaleCol col
                  fun elimRow r =
                    if r >= m then ()
                    else if r = row then elimRow (r + 1)
                    else
                      let
                        val rArr = Array.sub (mat, r)
                        val factor = Array.sub (rArr, col)
                      in
                        if not (Rational.isZero factor) then
                          let
                            fun subCol c =
                              if c >= totalCols then ()
                              else
                                let
                                  val v = Rational.- (Array.sub (rArr, c),
                                            Rational.* (factor, Array.sub (pivRowArr, c)))
                                in
                                  Array.update (rArr, c, v);
                                  subCol (c + 1)
                                end
                          in
                            subCol col
                          end
                        else ();
                        elimRow (r + 1)
                      end
                  val () = elimRow 0
                  val () = Array.update (pivRowOfCol, col, SOME row)
                in
                  loop (row + 1, col + 1, col :: pivAcc)
                end
          end
    in
      loop (0, 0, [])
    end

  fun clearDenominators (vec : Rational.t list, signFlipByFirstNonZero : bool) : Rational.t list =
    let
      val lcmDen =
        List.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) (IntInf.fromInt 1) vec
      val intVec = List.map (fn q => Rational.num (Rational.* (q, Rational.fromIntInf lcmDen))) vec
      val gcdNum =
        List.foldl (fn (x, acc) => Rational.gcd (acc, IntInf.abs x)) (IntInf.fromInt 0) intVec
      val divGcd = if gcdNum <= 0 then IntInf.fromInt 1 else gcdNum
      val reduced = List.map (fn x => IntInf.div (x, divGcd)) intVec
      val flip =
        if not signFlipByFirstNonZero then false
        else
          case List.find (fn x => x <> 0) reduced of
            SOME x => x < 0
          | NONE => false
    in
      List.map (fn x =>
        Rational.fromIntInf (if flip then IntInf.~ x else x)) reduced
    end

  fun validateVars (lim : UnitLimits.t, vars : var_spec list) : unit =
    let
      val () = UnitLimits.validate lim
      val () =
        if List.length vars > #maxPiVars lim then
          UnitError.fail (UnitError.LimitExceeded,
            "Number of variables exceeds maxPiVars (" ^ Int.toString (#maxPiVars lim) ^ ")")
        else ()
      fun checkDups ([], _) = ()
        | checkDups (v :: rest, seen) =
            let val nm = #name v
            in
              if nm = "" then
                UnitError.fail (UnitError.InvalidArgument, "Variable name cannot be empty")
              else if StringSet.member (seen, nm) then
                UnitError.fail (UnitError.InvalidArgument, "Duplicate variable name '" ^ nm ^ "'")
              else checkDups (rest, StringSet.add (seen, nm))
            end
    in
      checkDups (vars, StringSet.empty)
    end

  (* ---- Public Functions ---- *)

  fun buckinghamPiWith (lim : UnitLimits.t) (vars : var_spec list) : pi_group list =
    let
      val () = validateVars (lim, vars)
    in
      if List.null vars then []
      else
        let
          val dims = List.map #dim vars
          val bases = collectBases dims
          val m = List.length bases
          val n = List.length vars
          val mat = buildMatrix (bases, dims)
          val (_, pivRowOfCol) = rrefInPlace (mat, m, n, n)
          val varVec = Vector.fromList vars
          fun collectFreeCols (c, acc) =
            if c >= n then List.rev acc
            else
              case Array.sub (pivRowOfCol, c) of
                NONE => collectFreeCols (c + 1, c :: acc)
              | SOME _ => collectFreeCols (c + 1, acc)
          val freeCols = collectFreeCols (0, [])
          fun buildNullVec fCol =
            let
              val raw =
                List.tabulate (n, fn j =>
                  if j = fCol then Rational.one
                  else
                    case Array.sub (pivRowOfCol, j) of
                      SOME r => Rational.~ (Array.sub (Array.sub (mat, r), fCol))
                    | NONE => Rational.zero)
              val cleared = clearDenominators (raw, true)
            in
              List.mapPartial (fn (j, q) =>
                if Rational.isZero q then NONE
                else SOME (#name (Vector.sub (varVec, j)), q))
                (ListPair.zip (List.tabulate (n, fn i => i), cleared))
            end
          val groups = List.map buildNullVec freeCols
          fun mapi (_, []) = []
            | mapi (i, g :: gs) =
                {label = "Pi" ^ Int.toString (i + 1), factors = g} :: mapi (i + 1, gs)
        in
          mapi (0, groups)
        end
    end

  fun buckinghamPi (vars : var_spec list) : pi_group list =
    buckinghamPiWith UnitLimits.default vars

  fun dimensionRank (dims : Dimension.t list) : int =
    if List.null dims then 0
    else
      let
        val bases = collectBases dims
        val m = List.length bases
        val n = List.length dims
        val mat = buildMatrix (bases, dims)
        val (pivs, _) = rrefInPlace (mat, m, n, n)
      in
        List.length pivs
      end

  fun isIndependent (dims : Dimension.t list) : bool =
    dimensionRank dims = List.length dims

  fun buckinghamPiWithRepeating {vars : var_spec list, repeating : string list} : pi_group list =
    let
      val () = validateVars (UnitLimits.default, vars)
      val varMap =
        List.foldl (fn (v : var_spec, m) => StringMap.insert (m, #name v, v)) StringMap.empty vars
      fun lookupRep ([], seen, acc) = (List.rev acc, seen)
        | lookupRep (nm :: rest, seen, acc) =
            if StringSet.member (seen, nm) then
              UnitError.fail (UnitError.InvalidArgument, "Duplicate repeating variable '" ^ nm ^ "'")
            else
              case StringMap.find (varMap, nm) of
                NONE => UnitError.fail (UnitError.InvalidArgument, "Unknown repeating variable '" ^ nm ^ "'")
              | SOME v => lookupRep (rest, StringSet.add (seen, nm), v :: acc)
      val (repVars, repSet) = lookupRep (repeating, StringSet.empty, [])
      val nonRepVars = List.filter (fn v : var_spec => not (StringSet.member (repSet, #name v))) vars
      val fullRank = dimensionRank (List.map #dim vars)
      val repRank = dimensionRank (List.map #dim repVars)
      val () =
        if repRank < List.length repVars then
          UnitError.fail (UnitError.SingularSystem, "Repeating variables are dimensionally dependent")
        else if repRank < fullRank then
          UnitError.fail (UnitError.SingularSystem,
            "Repeating variables do not span the full dimensional space (rank "
            ^ Int.toString repRank ^ " < " ^ Int.toString fullRank ^ ")")
        else ()
      val orderedVars = repVars @ nonRepVars
      val nRep = List.length repVars
      val nTot = List.length orderedVars
      val dims = List.map #dim orderedVars
      val bases = collectBases dims
      val m = List.length bases
      val mat = buildMatrix (bases, dims)
      val (_, pivRowOfCol) = rrefInPlace (mat, m, nTot, nTot)
      val varVec = Vector.fromList orderedVars
      fun buildGroup (idx, fCol) =
        let
          val raw =
            List.tabulate (nTot, fn j =>
              if j = fCol then Rational.one
              else if j < nRep then
                case Array.sub (pivRowOfCol, j) of
                  SOME r => Rational.~ (Array.sub (Array.sub (mat, r), fCol))
                | NONE => Rational.zero
              else Rational.zero)
          val cleared = clearDenominators (raw, false)
          val facs =
            List.mapPartial (fn (j, q) =>
              if Rational.isZero q then NONE
              else SOME (#name (Vector.sub (varVec, j)), q))
              (ListPair.zip (List.tabulate (nTot, fn i => i), cleared))
        in
          {label = "Pi" ^ Int.toString (idx + 1), factors = facs}
        end
    in
      List.tabulate (nTot - nRep, fn k => buildGroup (k, nRep + k))
    end

  fun solveScaling {target : Dimension.t, vars : var_spec list} : scaling_solution =
    let
      val () = validateVars (UnitLimits.default, vars)
    in
      if List.null vars then
        if Dimension.isDimensionless target then Unique []
        else Inconsistent "No variables provided for non-dimensionless target"
      else
        let
          val dims = List.map #dim vars
          val bases = collectBases (target :: dims)
          val baseVec = Vector.fromList bases
          val m = Vector.length baseVec
          val n = List.length vars
          val varVec = Vector.fromList vars
          val aug = Array.tabulate (m, fn r =>
            let val b = Vector.sub (baseVec, r)
            in
              Array.tabulate (n + 1, fn c =>
                if c < n then Dimension.exponentOf (#dim (Vector.sub (varVec, c)), b)
                else Dimension.exponentOf (target, b))
            end)
          val (pivs, pivRowOfCol) = rrefInPlace (aug, m, n, n + 1)
          val rank = List.length pivs
          fun hasInconsistentRow r =
            if r >= m then false
            else if not (Rational.isZero (Array.sub (Array.sub (aug, r), n))) then true
            else hasInconsistentRow (r + 1)
        in
          if hasInconsistentRow rank then
            Inconsistent ("Target dimension " ^ Dimension.toString target
                          ^ " cannot be expressed in terms of provided variables")
          else
            let
              val particular =
                List.tabulate (n, fn c =>
                  let
                    val q =
                      case Array.sub (pivRowOfCol, c) of
                        SOME r => Array.sub (Array.sub (aug, r), n)
                      | NONE => Rational.zero
                  in
                    (#name (Vector.sub (varVec, c)), q)
                  end)
              fun collectFree (c, acc) =
                if c >= n then List.rev acc
                else
                  case Array.sub (pivRowOfCol, c) of
                    NONE => collectFree (c + 1, c :: acc)
                  | SOME _ => collectFree (c + 1, acc)
              val freeCols = collectFree (0, [])
            in
              case freeCols of
                [] => Unique particular
              | _ =>
                  let
                    val ns =
                      List.map (fn fCol =>
                        List.tabulate (n, fn j =>
                          let
                            val q =
                              if j = fCol then Rational.one
                              else
                                case Array.sub (pivRowOfCol, j) of
                                  SOME r => Rational.~ (Array.sub (Array.sub (aug, r), fCol))
                                | NONE => Rational.zero
                          in
                            (#name (Vector.sub (varVec, j)), q)
                          end)) freeCols
                  in
                    Underdetermined {particular = particular, nullspace = ns}
                  end
            end
        end
    end

  fun checkFormula {env : var_spec list, expr : dim_expr} : check_result =
    let
      datatype eval_res = Ok of Dimension.t | Err of check_result
      val envMap =
        List.foldl (fn (v : var_spec, m) => StringMap.insert (m, #name v, #dim v)) StringMap.empty env
      fun combineKindAdd (d1, d2) =
        if Dimension.kind d1 = Dimension.KindPlain then d2 else d1
      fun eval (e : dim_expr) : eval_res =
        case e of
          DimConst d => Ok d
        | DimVar nm =>
            (case StringMap.find (envMap, nm) of
              SOME d => Ok d
            | NONE => Err (Inhomogeneous {
                message = "Unbound variable '" ^ nm ^ "' in dimensional formula",
                expected = NONE,
                actual = NONE
              }))
        | DimAdd (a, b) =>
            (case (eval a, eval b) of
              (Err err, _) => Err err
            | (_, Err err) => Err err
            | (Ok d1, Ok d2) =>
                if Dimension.compatible (d1, d2) then Ok (combineKindAdd (d1, d2))
                else Err (Inhomogeneous {
                  message = "Incompatible dimensions in addition: "
                            ^ Dimension.toString d1 ^ " + " ^ Dimension.toString d2,
                  expected = SOME d1,
                  actual = SOME d2
                }))
        | DimSub (a, b) =>
            (case (eval a, eval b) of
              (Err err, _) => Err err
            | (_, Err err) => Err err
            | (Ok d1, Ok d2) =>
                if Dimension.compatible (d1, d2) then Ok (combineKindAdd (d1, d2))
                else Err (Inhomogeneous {
                  message = "Incompatible dimensions in subtraction: "
                            ^ Dimension.toString d1 ^ " - " ^ Dimension.toString d2,
                  expected = SOME d1,
                  actual = SOME d2
                }))
        | DimMul (a, b) =>
            (case (eval a, eval b) of
              (Err err, _) => Err err
            | (_, Err err) => Err err
            | (Ok d1, Ok d2) => Ok (Dimension.mul (d1, d2)))
        | DimDiv (a, b) =>
            (case (eval a, eval b) of
              (Err err, _) => Err err
            | (_, Err err) => Err err
            | (Ok d1, Ok d2) => Ok (Dimension.divOp (d1, d2)))
        | DimPow (a, n) =>
            (case eval a of
              Err err => Err err
            | Ok d =>
                (Ok (Dimension.pow (d, n))
                 handle UnitError.Error {message, ...} =>
                   Err (Inhomogeneous {message = message, expected = NONE, actual = SOME d})))
        | DimPowRat (a, q) =>
            (case eval a of
              Err err => Err err
            | Ok d =>
                (Ok (Dimension.powRat (d, q))
                 handle UnitError.Error {message, ...} =>
                   Err (Inhomogeneous {message = message, expected = NONE, actual = SOME d})))
        | DimUnaryDimless (fnName, a) =>
            (case eval a of
              Err err => Err err
            | Ok d =>
                if Dimension.isPlainDimensionless d then Ok Dimension.one
                else Err (Inhomogeneous {
                  message = "Function '" ^ fnName ^ "' requires plain dimensionless argument, got "
                            ^ Dimension.toString d,
                  expected = SOME Dimension.one,
                  actual = SOME d
                }))
        | DimTrig (fnName, a) =>
            (case eval a of
              Err err => Err err
            | Ok d =>
                if fnName = "asin" orelse fnName = "acos" orelse fnName = "atan" then
                  if Dimension.isPlainDimensionless d then Ok Dimension.angle
                  else Err (Inhomogeneous {
                    message = "Inverse trig '" ^ fnName ^ "' requires plain dimensionless argument, got "
                              ^ Dimension.toString d,
                    expected = SOME Dimension.one,
                    actual = SOME d
                  })
                else if Dimension.isAngle d then Ok Dimension.one
                else Err (Inhomogeneous {
                  message = "Trig function '" ^ fnName ^ "' requires angle or plain dimensionless argument, got "
                            ^ Dimension.toString d,
                  expected = SOME Dimension.angle,
                  actual = SOME d
                }))
    in
      case eval expr of
        Ok d => Homogeneous d
      | Err err => err
    end

  fun checkEquation {env : var_spec list, lhs : dim_expr, rhs : dim_expr} : check_result =
    case (checkFormula {env = env, expr = lhs}, checkFormula {env = env, expr = rhs}) of
      (Inhomogeneous e, _) => Inhomogeneous e
    | (_, Inhomogeneous e) => Inhomogeneous e
    | (Homogeneous dL, Homogeneous dR) =>
        if Dimension.compatible (dL, dR) then
          Homogeneous (if Dimension.kind dL = Dimension.KindPlain then dR else dL)
        else
          Inhomogeneous {
            message = "Equation LHS (" ^ Dimension.toString dL
                      ^ ") does not match RHS (" ^ Dimension.toString dR ^ ")",
            expected = SOME dL,
            actual = SOME dR
          }

  fun changeBasis {newBasis : var_spec list, target : Dimension.t} : (string * Rational.t) list =
    if List.null newBasis then
      UnitError.fail (UnitError.SingularSystem, "New basis cannot be empty")
    else
      let
        val () = validateVars (UnitLimits.default, newBasis)
        val () =
          if not (isIndependent (List.map #dim newBasis)) then
            UnitError.fail (UnitError.SingularSystem, "New basis vectors are not linearly independent")
          else ()
      in
        case solveScaling {target = target, vars = newBasis} of
          Unique sol => sol
        | Inconsistent msg => UnitError.fail (UnitError.SingularSystem, msg)
        | Underdetermined _ =>
            UnitError.fail (UnitError.SingularSystem, "New basis is underdetermined")
      end

  fun formatPiGroup (g : pi_group) : string =
    let
      val pos = List.filter (fn (_, q) => Rational.sign q > 0) (#factors g)
      val neg = List.filter (fn (_, q) => Rational.sign q < 0) (#factors g)
      fun fmtFac isDenom (nm, q) =
        let val e = if isDenom then Rational.~ q else q
        in
          if e = Rational.one then nm
          else if Rational.isInt e then nm ^ "^" ^ Rational.toString e
          else nm ^ "^(" ^ Rational.toString e ^ ")"
        end
      val numStr =
        case pos of
          [] => "1"
        | _ => String.concatWith " * " (List.map (fmtFac false) pos)
    in
      case neg of
        [] => #label g ^ " = " ^ numStr
      | [single] => #label g ^ " = " ^ numStr ^ " / " ^ fmtFac true single
      | _ => #label g ^ " = " ^ numStr ^ " / (" ^ String.concatWith " * " (List.map (fmtFac true) neg) ^ ")"
    end
end
