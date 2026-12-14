(* Lazy logical and physical query plan AST, schema inference, SQL codegen
   for SqliteScan pushdown, and Pretty.doc plan formatting for V3. *)
structure V3Plan =
struct
  datatype join_how =
      Inner
    | Left
    | Right
    | Full
    | Semi
    | Anti
    | Cross

  datatype join_strategy =
      AutoJoin
    | HashJoinBuildLeft
    | HashJoinBuildRight
    | SortMergeJoin
    | CrossJoin

  datatype sort_dir = Asc | Desc

  type sort_key = string * sort_dir

  datatype window_op =
      WinRowNumber
    | WinRank
    | WinDenseRank
    | WinLag of {col : string, offset : int, default : V3Expr.lit option}
    | WinLead of {col : string, offset : int, default : V3Expr.lit option}
    | WinCumSum of string
    | WinCumMax of string
    | WinCumMin of string
    | WinRollingMean of {col : string, window : int, minPeriods : int}
    | WinRollingSum of {col : string, window : int, minPeriods : int}
    | WinRollingStd of {col : string, window : int, minPeriods : int}

  type window_spec = {
    outName : string,
    winOp : window_op
  }

  datatype asof_dir = Backward | Forward | Nearest

  type scan_source = {
    id : string,
    schema : (string * V3Col.col_type) list,
    nrows : int,
    columns : V3Col.column list,
    onReadCol : (string -> unit) option,
    rejectNaN : bool
  }

  type sqlite_join_clause = {
    how : join_how,
    rightTable : string,
    rightAlias : string,
    on : (string * string) list,  (* qualified SQL column refs (lhsSql, rhsSql) *)
    onPreds : string list         (* additional right-alias ON predicates for LEFT JOIN *)
  }

  type sqlite_scan = {
    db : Sqlite.db,
    table : string,
    alias : string,
    schema : (string * V3Col.col_type option) list,
    tracker : SqliteBridge.step_counter option,
    colSql : (string * string) list,   (* output/visible col name -> qualified SQL ref *)
    selectCols : (string * V3Expr.expr) list option,
    wherePreds : V3Expr.expr list,
    joins : sqlite_join_clause list,
    groupBy : string list option,
    aggs : V3Expr.agg_spec list,
    orderBy : (sort_key * bool) list,  (* (key, nullsLast) *)
    limit : int option,
    offset : int option,
    distinct : bool,
    rejectNaN : bool
  }

  datatype plan =
      Scan of scan_source * string list option
    | SqliteScan of sqlite_scan
    | Filter of plan * V3Expr.expr
    | Project of plan * (string * V3Expr.expr) list
    | WithCols of plan * (string * V3Expr.expr) list
    | Join of {
        left : plan,
        right : plan,
        leftOn : string list,
        rightOn : string list,
        how : join_how,
        suffix : string,
        strategy : join_strategy
      }
    | GroupBy of {
        input : plan,
        keys : string list,
        aggs : V3Expr.agg_spec list,
        maintainOrder : bool
      }
    | Sort of {
        input : plan,
        keys : sort_key list,
        nullsLast : bool
      }
    | Window of {
        input : plan,
        partitionBy : string list,
        orderBy : sort_key list,
        specs : window_spec list
      }
    | Limit of {
        input : plan,
        offset : int,
        len : int
      }
    | Union of {
        left : plan,
        right : plan,
        all : bool
      }
    | Distinct of {
        input : plan,
        subset : string list option,
        keepFirst : bool
      }
    | AsofJoin of {
        left : plan,
        right : plan,
        by : string list,
        leftOn : string,
        rightOn : string,
        direction : asof_dir,
        tolerance : V3Expr.lit option,
        suffix : string
      }
    | Explode of {
        input : plan,
        col : string
      }
    | Pivot of {
        input : plan,
        index : string list,
        columns : string,
        values : string,
        agg : string
      }
    | Melt of {
        input : plan,
        idVars : string list,
        valueVars : string list option,
        varName : string,
        valueName : string
      }

  fun dedupPairs (xs : (string * 'a) list) : (string * 'a) list =
    let
      fun go ([], _, acc) = List.rev acc
        | go ((k, v) :: rest, seen, acc) =
            if StringSet.member (seen, k) then go (rest, seen, acc)
            else go (rest, StringSet.add (seen, k), (k, v) :: acc)
    in
      go (xs, StringSet.empty, [])
    end

  fun joinHowStr (h : join_how) : string =
    case h of
      Inner => "Inner"
    | Left => "Left"
    | Right => "Right"
    | Full => "Full"
    | Semi => "Semi"
    | Anti => "Anti"
    | Cross => "Cross"

  fun joinStrategyStr (s : join_strategy) : string =
    case s of
      AutoJoin => "Auto"
    | HashJoinBuildLeft => "Hash[build=left]"
    | HashJoinBuildRight => "Hash[build=right]"
    | SortMergeJoin => "SortMerge"
    | CrossJoin => "Cross"

  fun sortDirStr (d : sort_dir) : string =
    case d of
      Asc => "ASC"
    | Desc => "DESC"

  fun inferExprType (env : (string * V3Col.col_type option) list) (e : V3Expr.expr)
                    : V3Col.col_type option =
    let
      fun lookup s =
        case List.find (fn (k, _) => k = s) env of
          SOME (_, ty) => ty
        | NONE => NONE
      fun numUnify (t1, t2) =
        case (t1, t2) of
          (SOME V3Col.TReal, _) => SOME V3Col.TReal
        | (_, SOME V3Col.TReal) => SOME V3Col.TReal
        | (SOME V3Col.TInt64, _) => SOME V3Col.TInt64
        | (_, SOME V3Col.TInt64) => SOME V3Col.TInt64
        | (SOME V3Col.TInt, SOME V3Col.TInt) => SOME V3Col.TInt
        | (SOME V3Col.TDate, SOME V3Col.TInt) => SOME V3Col.TDate
        | _ => NONE
    in
      case e of
        V3Expr.Col s => lookup s
      | V3Expr.Lit l =>
          (case l of
             V3Expr.LNull => NONE
           | V3Expr.LInt _ => SOME V3Col.TInt
           | V3Expr.LInt64 _ => SOME V3Col.TInt64
           | V3Expr.LReal _ => SOME V3Col.TReal
           | V3Expr.LBool _ => SOME V3Col.TBool
           | V3Expr.LStr _ => SOME V3Col.TStr
           | V3Expr.LDate _ => SOME V3Col.TDate)
      | V3Expr.UnOp (u, a) =>
          (case u of
             V3Expr.UNeg => inferExprType env a
           | V3Expr.UAbs => inferExprType env a
           | V3Expr.UNot => SOME V3Col.TBool
           | V3Expr.UNot3 => SOME V3Col.TBool
           | V3Expr.UIsNull => SOME V3Col.TBool
           | V3Expr.UIsNotNull => SOME V3Col.TBool
           | V3Expr.UToLower => SOME V3Col.TStr
           | V3Expr.UToUpper => SOME V3Col.TStr
           | V3Expr.UStrLen => SOME V3Col.TInt
           | V3Expr.UDateYear => SOME V3Col.TInt
           | V3Expr.UDateMonth => SOME V3Col.TInt
           | V3Expr.UDateDay => SOME V3Col.TInt
           | V3Expr.UCast ty => SOME ty)
      | V3Expr.BinOp (b, a, x) =>
          (case b of
             V3Expr.BAdd => numUnify (inferExprType env a, inferExprType env x)
           | V3Expr.BSub => numUnify (inferExprType env a, inferExprType env x)
           | V3Expr.BMul => numUnify (inferExprType env a, inferExprType env x)
           | V3Expr.BDiv => SOME V3Col.TReal
           | V3Expr.BMod => SOME V3Col.TInt
           | V3Expr.BGt => SOME V3Col.TBool
           | V3Expr.BLt => SOME V3Col.TBool
           | V3Expr.BGe => SOME V3Col.TBool
           | V3Expr.BLe => SOME V3Col.TBool
           | V3Expr.BEq => SOME V3Col.TBool
           | V3Expr.BNeq => SOME V3Col.TBool
           | V3Expr.BEqMissing => SOME V3Col.TBool
           | V3Expr.BEq3 => SOME V3Col.TBool
           | V3Expr.BNeq3 => SOME V3Col.TBool
           | V3Expr.BAnd => SOME V3Col.TBool
           | V3Expr.BOr => SOME V3Col.TBool
           | V3Expr.BAnd3 => SOME V3Col.TBool
           | V3Expr.BOr3 => SOME V3Col.TBool
           | V3Expr.BStrConcat => SOME V3Col.TStr
           | V3Expr.BStrContains => SOME V3Col.TBool)
      | V3Expr.FillNull (a, d) =>
          (case inferExprType env a of SOME t => SOME t | NONE => inferExprType env d)
      | V3Expr.Coalesce es =>
          List.foldl (fn (x, acc) => case acc of SOME _ => acc | NONE => inferExprType env x) NONE es
      | V3Expr.IfElse (_, t, f) =>
          (case inferExprType env t of SOME ty => SOME ty | NONE => inferExprType env f)
      | V3Expr.IsIn _ => SOME V3Col.TBool
      | V3Expr.Between _ => SOME V3Col.TBool
      | V3Expr.Alias (a, _) => inferExprType env a
      | V3Expr.Udf {retTy, ...} => SOME retTy
    end

  fun inferAggType (env : (string * V3Col.col_type option) list)
                   ({aggOp, ...} : V3Expr.agg_spec) : V3Col.col_type option =
    case aggOp of
      V3Expr.AggCountAll => SOME V3Col.TInt
    | V3Expr.AggCountNonNull _ => SOME V3Col.TInt
    | V3Expr.AggCountNull _ => SOME V3Col.TInt
    | V3Expr.AggSum e => inferExprType env e
    | V3Expr.AggMean _ => SOME V3Col.TReal
    | V3Expr.AggMin e => inferExprType env e
    | V3Expr.AggMax e => inferExprType env e
    | V3Expr.AggStd _ => SOME V3Col.TReal
    | V3Expr.AggVar _ => SOME V3Col.TReal
    | V3Expr.AggMedian _ => SOME V3Col.TReal
    | V3Expr.AggQuantile _ => SOME V3Col.TReal
    | V3Expr.AggFirst e => inferExprType env e
    | V3Expr.AggLast e => inferExprType env e
    | V3Expr.AggCollect e =>
        (case inferExprType env e of
           SOME t => SOME (V3Col.TList t)
         | NONE => SOME (V3Col.TList V3Col.TStr))
    | V3Expr.AggNUnique _ => SOME V3Col.TInt

  fun inferSchema (p : plan) : (string * V3Col.col_type option) list =
    case p of
      Scan (src, NONE) => List.map (fn (n, t) => (n, SOME t)) (#schema src)
    | Scan (src, SOME keep) =>
        List.mapPartial (fn (n, t) =>
          if List.exists (fn k => k = n) keep then SOME (n, SOME t) else NONE) (#schema src)
    | SqliteScan sq =>
        (case #groupBy sq of
           SOME ks =>
             let
               val keyCols = List.map (fn k =>
                 case List.find (fn (n, _) => n = k) (#schema sq) of
                   SOME pair => pair
                 | NONE => (k, NONE)) ks
               val aggCols = List.map (fn a => (#outName a, inferAggType (#schema sq) a)) (#aggs sq)
             in
               keyCols @ aggCols
             end
         | NONE =>
             (case #selectCols sq of
                NONE => #schema sq
              | SOME projs =>
                  List.map (fn (outN, e) => (outN, inferExprType (#schema sq) e)) projs))
    | Filter (inp, _) => inferSchema inp
    | Project (inp, projs) =>
        let val s = inferSchema inp
        in List.map (fn (outN, e) => (outN, inferExprType s e)) projs
        end
    | WithCols (inp, defs) =>
        let
          val base = inferSchema inp
          fun addOne ((n, e), acc) =
            let
              val ty = inferExprType acc e
              fun replace [] = [(n, ty)]
                | replace ((k, t) :: rest) =
                    if k = n then (n, ty) :: rest
                    else (k, t) :: replace rest
            in
              replace acc
            end
        in
          List.foldl addOne base defs
        end
    | Join {left, right, leftOn = _, rightOn, how, suffix, strategy = _} =>
        let
          val sl = inferSchema left
          val sr = inferSchema right
        in
          case how of
            Semi => sl
          | Anti => sl
          | _ =>
              let
                val leftNames = List.map #1 sl
                val rightKeep =
                  List.mapPartial (fn (rn, rt) =>
                    if (how = Inner orelse how = Left orelse how = Right) andalso
                       List.exists (fn k => k = rn) rightOn andalso
                       List.exists (fn ln => ln = rn) leftNames then
                      NONE
                    else
                      let
                        val outName =
                          if List.exists (fn ln => ln = rn) leftNames then rn ^ suffix
                          else rn
                      in
                        SOME (outName, rt)
                      end) sr
              in
                sl @ rightKeep
              end
        end
    | GroupBy {input, keys, aggs, ...} =>
        let
          val s = inferSchema input
          val kCols = List.map (fn k =>
            case List.find (fn (n, _) => n = k) s of
              SOME pair => pair
            | NONE => (k, NONE)) keys
          val aCols = List.map (fn a => (#outName a, inferAggType s a)) aggs
        in
          kCols @ aCols
        end
    | Sort {input, ...} => inferSchema input
    | Window {input, specs, ...} =>
        let
          val base = inferSchema input
          fun winTy op0 =
            case op0 of
              WinRowNumber => SOME V3Col.TInt
            | WinRank => SOME V3Col.TInt
            | WinDenseRank => SOME V3Col.TInt
            | WinLag {col, ...} =>
                (case List.find (fn (n, _) => n = col) base of SOME (_, t) => t | NONE => NONE)
            | WinLead {col, ...} =>
                (case List.find (fn (n, _) => n = col) base of SOME (_, t) => t | NONE => NONE)
            | WinCumSum col =>
                (case List.find (fn (n, _) => n = col) base of SOME (_, t) => t | NONE => NONE)
            | WinCumMax col =>
                (case List.find (fn (n, _) => n = col) base of SOME (_, t) => t | NONE => NONE)
            | WinCumMin col =>
                (case List.find (fn (n, _) => n = col) base of SOME (_, t) => t | NONE => NONE)
            | WinRollingMean _ => SOME V3Col.TReal
            | WinRollingSum _ => SOME V3Col.TReal
            | WinRollingStd _ => SOME V3Col.TReal
          fun addSpec (sp : window_spec, acc) =
            let
              val n = #outName sp
              val ty = winTy (#winOp sp)
              fun replace [] = [(n, ty)]
                | replace ((k, t) :: rest) =
                    if k = n then (n, ty) :: rest
                    else (k, t) :: replace rest
            in
              replace acc
            end
        in
          List.foldl addSpec base specs
        end
    | Limit {input, ...} => inferSchema input
    | Union {left, ...} => inferSchema left
    | Distinct {input, ...} => inferSchema input
    | AsofJoin {left, right, by = _, leftOn = _, rightOn = _, direction = _, tolerance = _, suffix} =>
        let
          val sl = inferSchema left
          val sr = inferSchema right
          val leftNames = List.map #1 sl
          val rightKeep =
            List.map (fn (rn, rt) =>
              if List.exists (fn ln => ln = rn) leftNames then (rn ^ suffix, rt)
              else (rn, rt)) sr
        in
          sl @ rightKeep
        end
    | Explode {input, col} =>
        List.map (fn (n, t) =>
          if n = col then
            case t of
              SOME (V3Col.TList et) => (n, SOME et)
            | _ => (n, NONE)
          else (n, t)) (inferSchema input)
    | Pivot {input, index, ...} =>
        let
          val s = inferSchema input
        in
          List.map (fn k =>
            case List.find (fn (n, _) => n = k) s of
              SOME pair => pair
            | NONE => (k, NONE)) index
        end
    | Melt {input, idVars, valueVars = _, varName, valueName} =>
        let
          val s = inferSchema input
          val idCols = List.map (fn k =>
            case List.find (fn (n, _) => n = k) s of
              SOME pair => pair
            | NONE => (k, NONE)) idVars
        in
          idCols @ [(varName, SOME V3Col.TStr), (valueName, NONE)]
        end

  fun estimateRows (p : plan) : int option =
    case p of
      Scan (src, _) => SOME (#nrows src)
    | SqliteScan sq =>
        (case #limit sq of
           SOME k => SOME k
         | NONE => NONE)
    | Filter (inp, _) =>
        (case estimateRows inp of
           SOME n => SOME (Int.max (1, n div 4))
         | NONE => NONE)
    | Project (inp, _) => estimateRows inp
    | WithCols (inp, _) => estimateRows inp
    | Join {left, right, how, ...} =>
        (case (estimateRows left, estimateRows right) of
           (SOME nl, SOME nr) =>
             (case how of
                Semi => SOME (Int.min (nl, nr))
              | Anti => SOME nl
              | Left => SOME nl
              | Right => SOME nr
              | Cross => SOME (nl * nr)
              | _ => SOME (Int.min (nl, nr)))
         | (SOME nl, NONE) => SOME nl
         | (NONE, SOME nr) => SOME nr
         | _ => NONE)
    | GroupBy {input, ...} =>
        (case estimateRows input of
           SOME n => SOME (Int.max (1, n div 4))
         | NONE => NONE)
    | Sort {input, ...} => estimateRows input
    | Window {input, ...} => estimateRows input
    | Limit {input, len, ...} =>
        (case estimateRows input of
           SOME n => SOME (Int.min (n, len))
         | NONE => SOME len)
    | Union {left, right, ...} =>
        (case (estimateRows left, estimateRows right) of
           (SOME nl, SOME nr) => SOME (nl + nr)
         | _ => NONE)
    | Distinct {input, ...} => estimateRows input
    | AsofJoin {left, ...} => estimateRows left
    | Explode {input, ...} => estimateRows input
    | Pivot {input, ...} => estimateRows input
    | Melt {input, valueVars, ...} =>
        (case (estimateRows input, valueVars) of
           (SOME n, SOME vs) => SOME (n * List.length vs)
         | _ => NONE)

  (* ---- SQLite SQL Generation for SqliteScan ---- *)

  fun sqlLit (l : V3Expr.lit) : string =
    case l of
      V3Expr.LNull => "NULL"
    | V3Expr.LInt n => SqliteValue.sqlQuote (SqliteValue.Int (Int64.fromInt n))
    | V3Expr.LInt64 n => SqliteValue.sqlQuote (SqliteValue.Int n)
    | V3Expr.LReal r => SqliteValue.sqlQuote (SqliteValue.Real r)
    | V3Expr.LBool b => if b then "1" else "0"
    | V3Expr.LStr s => SqliteValue.sqlQuote (SqliteValue.Text s)
    | V3Expr.LDate rd => Int.toString rd

  fun sqlOfExpr (colMap : (string * string) list) (e : V3Expr.expr) : string =
    let
      fun lookupCol s =
        case List.find (fn (k, _) => k = s) colMap of
          SOME (_, sqlRef) => sqlRef
        | NONE => SqliteBridge.quoteIdent s
      fun go ex =
        case ex of
          V3Expr.Col s => lookupCol s
        | V3Expr.Lit l => sqlLit l
        | V3Expr.Alias (a, _) => go a
        | V3Expr.UnOp (u, a) =>
            (case u of
               V3Expr.UNeg => "(-(" ^ go a ^ "))"
             | V3Expr.UAbs => "ABS(" ^ go a ^ ")"
             | V3Expr.UNot => "(NOT COALESCE(" ^ go a ^ ", 0))"
             | V3Expr.UNot3 => "(NOT (" ^ go a ^ "))"
             | V3Expr.UIsNull => "((" ^ go a ^ ") IS NULL)"
             | V3Expr.UIsNotNull => "((" ^ go a ^ ") IS NOT NULL)"
             | V3Expr.UToLower => "LOWER(" ^ go a ^ ")"
             | V3Expr.UToUpper => "UPPER(" ^ go a ^ ")"
             | V3Expr.UStrLen => "LENGTH(" ^ go a ^ ")"
             | V3Expr.UCast ty =>
                 (case ty of
                    V3Col.TInt => "CAST(" ^ go a ^ " AS INTEGER)"
                  | V3Col.TInt64 => "CAST(" ^ go a ^ " AS INTEGER)"
                  | V3Col.TReal => "CAST(" ^ go a ^ " AS REAL)"
                  | V3Col.TBool => "(CASE WHEN (" ^ go a ^ ") THEN 1 ELSE 0 END)"
                  | V3Col.TStr => "CAST(" ^ go a ^ " AS TEXT)"
                  | _ => go a)
             | _ => raise Fail "sqlOfExpr: unsupported unary op")
        | V3Expr.BinOp (b, a, x) =>
            (case b of
               V3Expr.BAdd => "(" ^ go a ^ " + " ^ go x ^ ")"
             | V3Expr.BSub => "(" ^ go a ^ " - " ^ go x ^ ")"
             | V3Expr.BMul => "(" ^ go a ^ " * " ^ go x ^ ")"
             | V3Expr.BDiv => "(CAST(" ^ go a ^ " AS REAL) / " ^ go x ^ ")"
             | V3Expr.BMod => "(" ^ go a ^ " % " ^ go x ^ ")"
             | V3Expr.BGt => "(" ^ go a ^ " > " ^ go x ^ ")"
             | V3Expr.BLt => "(" ^ go a ^ " < " ^ go x ^ ")"
             | V3Expr.BGe => "(" ^ go a ^ " >= " ^ go x ^ ")"
             | V3Expr.BLe => "(" ^ go a ^ " <= " ^ go x ^ ")"
             | V3Expr.BEq => "(" ^ go a ^ " = " ^ go x ^ ")"
             | V3Expr.BNeq => "(" ^ go a ^ " <> " ^ go x ^ ")"
             | V3Expr.BEqMissing => "(" ^ go a ^ " IS " ^ go x ^ ")"
             | V3Expr.BEq3 => "(" ^ go a ^ " = " ^ go x ^ ")"
             | V3Expr.BNeq3 => "(" ^ go a ^ " <> " ^ go x ^ ")"
             | V3Expr.BAnd => "(COALESCE(" ^ go a ^ ", 0) AND COALESCE(" ^ go x ^ ", 0))"
             | V3Expr.BOr => "(COALESCE(" ^ go a ^ ", 0) OR COALESCE(" ^ go x ^ ", 0))"
             | V3Expr.BAnd3 => "(" ^ go a ^ " AND " ^ go x ^ ")"
             | V3Expr.BOr3 => "(" ^ go a ^ " OR " ^ go x ^ ")"
             | V3Expr.BStrConcat => "(" ^ go a ^ " || " ^ go x ^ ")"
             | V3Expr.BStrContains => "(INSTR(" ^ go a ^ ", " ^ go x ^ ") > 0)")
        | V3Expr.FillNull (a, d) => "COALESCE(" ^ go a ^ ", " ^ go d ^ ")"
        | V3Expr.Coalesce es => "COALESCE(" ^ String.concatWith ", " (List.map go es) ^ ")"
        | V3Expr.IfElse (c, t, f) =>
            "(CASE WHEN " ^ go c ^ " THEN " ^ go t ^ " ELSE " ^ go f ^ " END)"
        | V3Expr.IsIn (a, ls) =>
            (case ls of
               [] => "0"
             | _ => "(" ^ go a ^ " IN (" ^ String.concatWith ", " (List.map sqlLit ls) ^ "))")
        | V3Expr.Between (a, lo, hi) =>
            "(" ^ go a ^ " BETWEEN " ^ go lo ^ " AND " ^ go hi ^ ")"
        | V3Expr.Udf _ => raise Fail "sqlOfExpr: UDF cannot be translated to SQL"
    in
      go e
    end

  fun sqlOfAgg (colMap : (string * string) list) ({outName, aggOp} : V3Expr.agg_spec) : string =
    let
      val exprSql =
        case aggOp of
          V3Expr.AggCountAll => "COUNT(*)"
        | V3Expr.AggCountNonNull e => "COUNT(" ^ sqlOfExpr colMap e ^ ")"
        | V3Expr.AggCountNull e =>
            "SUM(CASE WHEN (" ^ sqlOfExpr colMap e ^ ") IS NULL THEN 1 ELSE 0 END)"
        | V3Expr.AggSum e => "SUM(" ^ sqlOfExpr colMap e ^ ")"
        | V3Expr.AggMean e => "AVG(" ^ sqlOfExpr colMap e ^ ")"
        | V3Expr.AggMin e => "MIN(" ^ sqlOfExpr colMap e ^ ")"
        | V3Expr.AggMax e => "MAX(" ^ sqlOfExpr colMap e ^ ")"
        | V3Expr.AggNUnique e => "COUNT(DISTINCT " ^ sqlOfExpr colMap e ^ ")"
        | _ => raise Fail "sqlOfAgg: unsupported aggregate for SQLite pushdown"
    in
      exprSql ^ " AS " ^ SqliteBridge.quoteIdent outName
    end

  fun buildSqliteSql (sq : sqlite_scan) : string * (string * V3Col.col_type option) list =
    let
      val outSchema = inferSchema (SqliteScan sq)
      val colMap = #colSql sq
      val selectItems =
        case #groupBy sq of
          SOME keys =>
            let
              val keyItems = List.map (fn k =>
                sqlOfExpr colMap (V3Expr.Col k) ^ " AS " ^ SqliteBridge.quoteIdent k) keys
              val aggItems = List.map (sqlOfAgg colMap) (#aggs sq)
            in
              keyItems @ aggItems
            end
        | NONE =>
            (case #selectCols sq of
               NONE =>
                 (case #schema sq of
                    [] => ["1"]
                  | cols => List.map (fn (n, _) =>
                      sqlOfExpr colMap (V3Expr.Col n) ^ " AS " ^ SqliteBridge.quoteIdent n) cols)
             | SOME [] => ["1"]
             | SOME projs =>
                 List.map (fn (outN, e) =>
                   sqlOfExpr colMap e ^ " AS " ^ SqliteBridge.quoteIdent outN) projs)
      val distinctKw = if #distinct sq then "DISTINCT " else ""
      val fromClause =
        " FROM " ^ SqliteBridge.quoteIdent (#table sq) ^ " AS " ^ SqliteBridge.quoteIdent (#alias sq)
      val joinClauses =
        String.concat (List.map (fn jc =>
          let
            val kw =
              case #how jc of
                Left => " LEFT JOIN "
              | _ => " INNER JOIN "
            val eqParts = List.map (fn (l, r) => l ^ " = " ^ r) (#on jc)
            val allParts = eqParts @ (#onPreds jc)
            val onCond =
              case allParts of
                [] => "1 = 1"
              | ps => String.concatWith " AND " ps
          in
            kw ^ SqliteBridge.quoteIdent (#rightTable jc) ^ " AS "
            ^ SqliteBridge.quoteIdent (#rightAlias jc) ^ " ON " ^ onCond
          end) (#joins sq))
      val whereClause =
        case #wherePreds sq of
          [] => ""
        | ps => " WHERE " ^ String.concatWith " AND " (List.map (sqlOfExpr colMap) ps)
      val groupClause =
        case #groupBy sq of
          NONE => ""
        | SOME [] => ""
        | SOME ks => " GROUP BY " ^ String.concatWith ", " (List.map (fn k => sqlOfExpr colMap (V3Expr.Col k)) ks)
      val orderClause =
        case #orderBy sq of
          [] => ""
        | ks =>
            " ORDER BY " ^ String.concatWith ", " (List.map (fn ((k, dir), nl) =>
              let
                val kRef =
                  case (#groupBy sq, #selectCols sq) of
                    (SOME _, _) => SqliteBridge.quoteIdent k
                  | (NONE, SOME _) => SqliteBridge.quoteIdent k
                  | (NONE, NONE) => sqlOfExpr colMap (V3Expr.Col k)
              in
                kRef ^ " " ^ sortDirStr dir ^ (if nl then " NULLS LAST" else " NULLS FIRST")
              end) ks)
      val limitClause =
        case (#limit sq, #offset sq) of
          (NONE, NONE) => ""
        | (SOME l, NONE) => " LIMIT " ^ Int.toString l
        | (SOME l, SOME off) => " LIMIT " ^ Int.toString l ^ " OFFSET " ^ Int.toString off
        | (NONE, SOME off) => " LIMIT -1 OFFSET " ^ Int.toString off
      val sql =
        "SELECT " ^ distinctKw ^ String.concatWith ", " selectItems
        ^ fromClause ^ joinClauses ^ whereClause ^ groupClause ^ orderClause ^ limitClause
    in
      (sql, outSchema)
    end

  fun toDoc (p : plan) : TableFmt.role Pretty.doc =
    let
      fun lineDoc (s : string, children : plan list) : TableFmt.role Pretty.doc =
        case children of
          [] => Pretty.annotate (TableFmt.RoleText, Pretty.text s)
        | _ =>
            Pretty.concat [
              Pretty.annotate (TableFmt.RoleHeader, Pretty.text s),
              Pretty.nest 2 (Pretty.concat (List.map (fn ch =>
                Pretty.concat [Pretty.hardline, Pretty.text "+- ", toDoc ch]) children))
            ]
    in
      case p of
        Scan (src, NONE) =>
          lineDoc ("Scan[" ^ #id src ^ "] cols=* (" ^ Int.toString (#nrows src) ^ " rows)", [])
      | Scan (src, SOME cols) =>
          lineDoc ("Scan[" ^ #id src ^ "] cols=[" ^ String.concatWith ", " cols ^ "] ("
                   ^ Int.toString (#nrows src) ^ " rows)", [])
      | SqliteScan sq =>
          let val (sql, _) = buildSqliteSql sq
          in lineDoc ("SqliteScan[" ^ #table sq ^ "] SQL=(" ^ sql ^ ")", [])
          end
      | Filter (inp, e) =>
          lineDoc ("Filter(" ^ V3Expr.showExpr e ^ ")", [inp])
      | Project (inp, projs) =>
          lineDoc ("Project(" ^ String.concatWith ", " (List.map (fn (n, e) =>
            case e of
              V3Expr.Col s => if s = n then n else s ^ " AS " ^ n
            | _ => V3Expr.showExpr e ^ " AS " ^ n) projs) ^ ")", [inp])
      | WithCols (inp, defs) =>
          lineDoc ("WithCols(" ^ String.concatWith ", " (List.map (fn (n, e) =>
            n ^ " = " ^ V3Expr.showExpr e) defs) ^ ")", [inp])
      | Join {left, right, leftOn, rightOn, how, strategy, ...} =>
          lineDoc ("Join[" ^ joinHowStr how ^ ", " ^ joinStrategyStr strategy
                   ^ "] on (" ^ String.concatWith ", " leftOn ^ ") = ("
                   ^ String.concatWith ", " rightOn ^ ")", [left, right])
      | GroupBy {input, keys, aggs, ...} =>
          lineDoc ("GroupBy([" ^ String.concatWith ", " keys ^ "], ["
                   ^ String.concatWith ", " (List.map V3Expr.showAgg aggs) ^ "])", [input])
      | Sort {input, keys, ...} =>
          lineDoc ("Sort([" ^ String.concatWith ", " (List.map (fn (k, d) =>
            k ^ " " ^ sortDirStr d) keys) ^ "])", [input])
      | Window {input, partitionBy, orderBy, specs} =>
          lineDoc ("Window(over=[" ^ String.concatWith ", " partitionBy ^ "], order=["
                   ^ String.concatWith ", " (List.map (fn (k, d) => k ^ " " ^ sortDirStr d) orderBy)
                   ^ "], specs=" ^ Int.toString (List.length specs) ^ ")", [input])
      | Limit {input, offset, len} =>
          lineDoc ("Limit(offset=" ^ Int.toString offset ^ ", len=" ^ Int.toString len ^ ")", [input])
      | Union {left, right, all} =>
          lineDoc (if all then "UnionAll" else "UnionDistinct", [left, right])
      | Distinct {input, subset, ...} =>
          let
            val sub = case subset of NONE => "*" | SOME ks => "[" ^ String.concatWith ", " ks ^ "]"
          in
            lineDoc ("Distinct(" ^ sub ^ ")", [input])
          end
      | AsofJoin {left, right, by, leftOn, rightOn, direction, ...} =>
          let
            val dirS = case direction of Backward => "backward" | Forward => "forward" | Nearest => "nearest"
          in
            lineDoc ("AsofJoin[" ^ dirS ^ "] by=[" ^ String.concatWith ", " by ^ "] "
                     ^ leftOn ^ " ~ " ^ rightOn, [left, right])
          end
      | Explode {input, col} => lineDoc ("Explode(" ^ col ^ ")", [input])
      | Pivot {input, index, columns, values, agg} =>
          lineDoc ("Pivot(index=[" ^ String.concatWith ", " index ^ "], cols=" ^ columns
                   ^ ", vals=" ^ values ^ ", agg=" ^ agg ^ ")", [input])
      | Melt {input, idVars, varName, valueName, ...} =>
          lineDoc ("Melt(id=[" ^ String.concatWith ", " idVars ^ "], "
                   ^ varName ^ "/" ^ valueName ^ ")", [input])
    end

  fun toString (p : plan) : string =
    Pretty.render 100 (toDoc p)
end
