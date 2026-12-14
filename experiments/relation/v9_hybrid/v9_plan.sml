(* Lazy relational query planner, optimizer, SQLite SQL pushdown engine,
   and compact unboxed columnar execution layer for V9Plan (M12B).
   Integrates seamlessly with V9Rel and --experimental-records via fromRel,
   toRel, toOrdered, and streaming Sqlite.step decoding. *)
structure V9Plan =
struct
  exception PlanError of string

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

  (* ---- Compact Unboxed Columnar Storage ---- *)

  datatype col_data =
      IntVec of int vector
    | Int64Vec of Int64.int vector
    | RealVec of RealVector.vector
    | BoolBits of {len : int, bits : Word8Vector.vector}
    | StrVec of string vector
    | DateVec of int vector

  type column = {
    name : string,
    data : col_data,
    validity : Word8Vector.vector option
  }

  type df = {
    nrows : int,
    cols : column list,
    rejectNaN : bool
  }

  fun colLen (d : col_data) : int =
    case d of
      IntVec v => Vector.length v
    | Int64Vec v => Vector.length v
    | RealVec v => RealVector.length v
    | BoolBits {len, ...} => len
    | StrVec v => Vector.length v
    | DateVec v => Vector.length v

  fun colTypeOf (d : col_data) : V9Expr.col_type =
    case d of
      IntVec _ => V9Expr.TInt
    | Int64Vec _ => V9Expr.TInt64
    | RealVec _ => V9Expr.TReal
    | BoolBits _ => V9Expr.TBool
    | StrVec _ => V9Expr.TStr
    | DateVec _ => V9Expr.TDate

  fun getBit (bits : Word8Vector.vector, i : int) : bool =
    let
      val byte = Word8Vector.sub (bits, i div 8)
      val mask = Word8.<< (0w1, Word.fromInt (i mod 8))
    in
      Word8.andb (byte, mask) <> 0w0
    end

  fun isValid (NONE, _) : bool = true
    | isValid (SOME bits, i) = getBit (bits, i)

  fun packBits (n : int, f : int -> bool) : Word8Vector.vector =
    let
      val nBytes = (n + 7) div 8
      val arr = Array.array (nBytes, 0w0 : Word8.word)
      fun go i =
        if i >= n then ()
        else
          (if f i then
             let
               val bIdx = i div 8
               val mask = Word8.<< (0w1, Word.fromInt (i mod 8))
             in
               Array.update (arr, bIdx, Word8.orb (Array.sub (arr, bIdx), mask))
             end
           else ();
           go (i + 1))
      val () = go 0
    in
      Word8Vector.tabulate (nBytes, fn b => Array.sub (arr, b))
    end

  fun getScalar (c : column, i : int) : V9Expr.scalar =
    if not (isValid (#validity c, i)) then V9Expr.SNull
    else
      case #data c of
        IntVec v => V9Expr.SInt (Vector.sub (v, i))
      | Int64Vec v => V9Expr.SInt64 (Vector.sub (v, i))
      | RealVec v => V9Expr.SReal (RealVector.sub (v, i))
      | BoolBits {bits, ...} => V9Expr.SBool (getBit (bits, i))
      | StrVec v => V9Expr.SStr (Vector.sub (v, i))
      | DateVec v => V9Expr.SDate (Vector.sub (v, i))

  fun emptyCol (name : string, ty : V9Expr.col_type) : column =
    let
      val data =
        case ty of
          V9Expr.TInt => IntVec (Vector.fromList [])
        | V9Expr.TInt64 => Int64Vec (Vector.fromList [])
        | V9Expr.TReal => RealVec (RealVector.fromList [])
        | V9Expr.TBool => BoolBits {len = 0, bits = Word8Vector.fromList []}
        | V9Expr.TStr => StrVec (Vector.fromList [])
        | V9Expr.TDate => DateVec (Vector.fromList [])
    in
      {name = name, data = data, validity = NONE}
    end

  fun takeCol (c : column, idxs : int vector) : column =
    let
      val n = Vector.length idxs
      val valOpt' =
        case #validity c of
          NONE => NONE
        | SOME bits =>
            let
              val hasNull = ref false
              val bits' = packBits (n, fn i =>
                let val ok = getBit (bits, Vector.sub (idxs, i))
                in if not ok then hasNull := true else (); ok end)
            in
              if !hasNull then SOME bits' else NONE
            end
      val data' =
        case #data c of
          IntVec v => IntVec (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | Int64Vec v => Int64Vec (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | RealVec v => RealVec (RealVector.tabulate (n, fn i => RealVector.sub (v, Vector.sub (idxs, i))))
        | BoolBits {bits, ...} => BoolBits {len = n, bits = packBits (n, fn i => getBit (bits, Vector.sub (idxs, i)))}
        | StrVec v => StrVec (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | DateVec v => DateVec (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
    in
      {name = #name c, data = data', validity = valOpt'}
    end

  fun fromScalars (name : string, ty : V9Expr.col_type, xs : V9Expr.scalar list) : column =
    let
      val n = List.length xs
      val hasNull = List.exists (fn V9Expr.SNull => true | _ => false) xs
      val valOpt =
        if not hasNull then NONE
        else
          let
            val arr = Array.fromList xs
          in
            SOME (packBits (n, fn i => case Array.sub (arr, i) of V9Expr.SNull => false | _ => true))
          end
      val data =
        case ty of
          V9Expr.TInt =>
            IntVec (Vector.fromList (List.map (fn V9Expr.SInt k => k | V9Expr.SInt64 k => Int64.toInt k | _ => 0) xs))
        | V9Expr.TInt64 =>
            Int64Vec (Vector.fromList (List.map (fn V9Expr.SInt64 k => k | V9Expr.SInt k => Int64.fromInt k | _ => 0) xs))
        | V9Expr.TReal =>
            RealVec (RealVector.fromList (List.map (fn V9Expr.SReal r => r
                                                     | V9Expr.SInt k => Real.fromInt k
                                                     | V9Expr.SInt64 k => Real.fromLargeInt (Int64.toLarge k)
                                                     | _ => 0.0) xs))
        | V9Expr.TBool =>
            let val arr = Array.fromList xs
            in
              BoolBits {
                len = n,
                bits = packBits (n, fn i => case Array.sub (arr, i) of V9Expr.SBool b => b | V9Expr.SInt k => k <> 0 | _ => false)
              }
            end
        | V9Expr.TStr =>
            StrVec (Vector.fromList (List.map (fn V9Expr.SStr s => s
                                                 | V9Expr.SInt k => Int.toString k
                                                 | V9Expr.SReal r => Real.toString r
                                                 | _ => "") xs))
        | V9Expr.TDate =>
            DateVec (Vector.fromList (List.map (fn V9Expr.SDate rd => rd | V9Expr.SInt rd => rd | _ => 0) xs))
    in
      {name = name, data = data, validity = valOpt}
    end

  fun compareAt (rejectNaN : bool) (c1 : column, i1 : int, c2 : column, i2 : int) : order =
    let
      val v1 = isValid (#validity c1, i1)
      val v2 = isValid (#validity c2, i2)
    in
      if not v1 andalso not v2 then EQUAL
      else if not v1 then LESS
      else if not v2 then GREATER
      else
        case (#data c1, #data c2) of
          (IntVec a, IntVec b) => Int.compare (Vector.sub (a, i1), Vector.sub (b, i2))
        | (Int64Vec a, Int64Vec b) => Int64.compare (Vector.sub (a, i1), Vector.sub (b, i2))
        | (RealVec a, RealVec b) =>
            let
              val x = RealVector.sub (a, i1)
              val y = RealVector.sub (b, i2)
            in
              if rejectNaN andalso (Real.isNan x orelse Real.isNan y) then raise OrdHash.NaNKey
              else #compare OrdHash.realTotal (x, y)
            end
        | (BoolBits {bits = a, ...}, BoolBits {bits = b, ...}) =>
            #compare OrdHash.bool (getBit (a, i1), getBit (b, i2))
        | (StrVec a, StrVec b) => String.compare (Vector.sub (a, i1), Vector.sub (b, i2))
        | (DateVec a, DateVec b) => Int.compare (Vector.sub (a, i1), Vector.sub (b, i2))
        | _ => raise PlanError "compareAt: column type mismatch"
    end

  fun hashAt (rejectNaN : bool) (c : column, i : int) : word =
    if not (isValid (#validity c, i)) then 0wx9e3779b9
    else
      case #data c of
        IntVec a => V9Oltp.hashInt (Vector.sub (a, i))
      | Int64Vec a => #hash OrdHash.int64 (Vector.sub (a, i))
      | RealVec a =>
          let val x = RealVector.sub (a, i)
          in
            if rejectNaN andalso Real.isNan x then raise OrdHash.NaNKey
            else #hash OrdHash.realTotal x
          end
      | BoolBits {bits, ...} => if getBit (bits, i) then 0w1 else 0w0
      | StrVec a => #hash OrdHash.string (Vector.sub (a, i))
      | DateVec a => V9Oltp.hashInt (Vector.sub (a, i))

  (* ---- Logical / Physical Plan AST ---- *)

  type scan_source = {
    id : string,
    schema : (string * V9Expr.col_type) list,
    nrows : int,
    columns : column list,
    onReadCol : (string -> unit) option,
    rejectNaN : bool
  }

  type sqlite_join_clause = {
    how : join_how,
    rightTable : string,
    rightAlias : string,
    on : (string * string) list,
    onPredsSql : string list
  }

  type sqlite_scan = {
    db : Sqlite.db,
    table : string,
    alias : string,
    schema : (string * V9Expr.col_type option) list,
    tracker : SqliteBridge.step_counter option,
    colSql : (string * string) list,
    selectCols : (string * V9Expr.expr) list option,
    wherePreds : V9Expr.expr list,
    joins : sqlite_join_clause list,
    groupBy : string list option,
    aggs : V9Expr.agg_spec list,
    orderBy : (sort_key * bool) list,
    limit : int option,
    offset : int option,
    distinct : bool,
    rejectNaN : bool
  }

  datatype plan =
      Scan of scan_source * string list option
    | SqliteScan of sqlite_scan
    | Filter of plan * V9Expr.expr
    | Project of plan * (string * V9Expr.expr) list
    | WithCols of plan * (string * V9Expr.expr) list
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
        aggs : V9Expr.agg_spec list,
        maintainOrder : bool
      }
    | Sort of {
        input : plan,
        keys : sort_key list,
        nullsLast : bool
      }
    | Limit of {
        input : plan,
        offset : int,
        len : int
      }
    | Distinct of {
        input : plan,
        subset : string list option,
        keepFirst : bool
      }

  (* ---- Plan Construction Helpers ---- *)

  fun pipe (x : 'a, f : 'a -> 'b) : 'b = f x

  fun scanColumns {id : string, cols : column list, onReadCol : (string -> unit) option} : plan =
    let
      val n = case cols of [] => 0 | c :: _ => colLen (#data c)
      val sch = List.map (fn c => (#name c, colTypeOf (#data c))) cols
    in
      Scan ({id = id, schema = sch, nrows = n, columns = cols, onReadCol = onReadCol, rejectNaN = false}, NONE)
    end

  fun scanSqlite {db : Sqlite.db,
                  table : string,
                  schema : (string * V9Expr.col_type) list,
                  tracker : SqliteBridge.step_counter option} : plan =
    let
      val alias = "t0"
      val colSql = List.map (fn (n, _) =>
        (n, SqliteBridge.quoteIdent alias ^ "." ^ SqliteBridge.quoteIdent n)) schema
    in
      SqliteScan {
        db = db,
        table = table,
        alias = alias,
        schema = List.map (fn (n, t) => (n, SOME t)) schema,
        tracker = tracker,
        colSql = colSql,
        selectCols = NONE,
        wherePreds = [],
        joins = [],
        groupBy = NONE,
        aggs = [],
        orderBy = [],
        limit = NONE,
        offset = NONE,
        distinct = false,
        rejectNaN = false
      }
    end

  fun inferSqlTypeName (tStr : string) : V9Expr.col_type option =
    let
      val up = String.map Char.toUpper tStr
    in
      if String.isSubstring "INT" up then SOME V9Expr.TInt
      else if String.isSubstring "REAL" up orelse String.isSubstring "FLOA" up orelse String.isSubstring "DOUB" up then
        SOME V9Expr.TReal
      else if String.isSubstring "BOOL" up then SOME V9Expr.TBool
      else if String.isSubstring "DATE" up then SOME V9Expr.TDate
      else if String.isSubstring "TEXT" up orelse String.isSubstring "CHAR" up orelse String.isSubstring "STR" up then
        SOME V9Expr.TStr
      else NONE
    end

  fun fromSqliteTable {db : Sqlite.db, table : string, tracker : SqliteBridge.step_counter option} : plan =
    let
      val rows = Sqlite.query (db, "PRAGMA table_info(" ^ SqliteBridge.quoteIdent table ^ ")", [])
      val sch =
        List.map (fn r =>
          let
            val nm = Sqlite.colText (r, 1)
            val ty = Sqlite.colText (r, 2)
          in
            (nm, inferSqlTypeName ty)
          end) rows
      val alias = "t0"
      val colSql = List.map (fn (n, _) =>
        (n, SqliteBridge.quoteIdent alias ^ "." ^ SqliteBridge.quoteIdent n)) sch
    in
      SqliteScan {
        db = db,
        table = table,
        alias = alias,
        schema = sch,
        tracker = tracker,
        colSql = colSql,
        selectCols = NONE,
        wherePreds = [],
        joins = [],
        groupBy = NONE,
        aggs = [],
        orderBy = [],
        limit = NONE,
        offset = NONE,
        distinct = false,
        rejectNaN = false
      }
    end

  fun filter (e : V9Expr.expr) (p : plan) : plan = Filter (p, e)
  fun project (projs : (string * V9Expr.expr) list) (p : plan) : plan = Project (p, projs)
  fun selectCols (cols : string list) (p : plan) : plan =
    Project (p, List.map (fn c => (c, V9Expr.Col c)) cols)
  fun withColumns (defs : (string * V9Expr.expr) list) (p : plan) : plan = WithCols (p, defs)
  fun withColumn (n : string, e : V9Expr.expr) (p : plan) : plan = WithCols (p, [(n, e)])
  fun join {right : plan, leftOn : string list, rightOn : string list, how : join_how, suffix : string} (left : plan) : plan =
    Join {left = left, right = right, leftOn = leftOn, rightOn = rightOn, how = how, suffix = suffix, strategy = AutoJoin}
  fun groupBy (keys : string list) (aggs : V9Expr.agg_spec list) (p : plan) : plan =
    GroupBy {input = p, keys = keys, aggs = aggs, maintainOrder = false}
  fun sort (keys : sort_key list) (p : plan) : plan =
    Sort {input = p, keys = keys, nullsLast = true}
  fun limit (len : int) (p : plan) : plan = Limit {input = p, offset = 0, len = len}
  fun distinct (subset : string list option) (p : plan) : plan =
    Distinct {input = p, subset = subset, keepFirst = true}

  (* ---- Schema Inference & SQL Codegen ---- *)

  fun memStr (x : string, xs : string list) : bool = List.exists (fn y => y = x) xs

  fun unionStrs (a : string list, b : string list) : string list =
    let
      fun add (x, (seen, acc)) =
        if StringSet.member (seen, x) then (seen, acc)
        else (StringSet.add (seen, x), x :: acc)
      val (s1, acc1) = List.foldl add (StringSet.empty, []) a
      val (_, acc2) = List.foldl add (s1, acc1) b
    in
      List.rev acc2
    end

  fun diffStrs (a : string list, b : string list) : string list =
    List.filter (fn x => not (memStr (x, b))) a

  fun inferExprType (env : (string * V9Expr.col_type option) list) (e : V9Expr.expr)
                    : V9Expr.col_type option =
    let
      fun lookup s =
        case List.find (fn (k, _) => k = s) env of SOME (_, ty) => ty | NONE => NONE
      fun numUnify (t1, t2) =
        case (t1, t2) of
          (SOME V9Expr.TReal, _) => SOME V9Expr.TReal
        | (_, SOME V9Expr.TReal) => SOME V9Expr.TReal
        | (SOME V9Expr.TInt64, _) => SOME V9Expr.TInt64
        | (_, SOME V9Expr.TInt64) => SOME V9Expr.TInt64
        | (SOME V9Expr.TInt, SOME V9Expr.TInt) => SOME V9Expr.TInt
        | (SOME V9Expr.TDate, SOME V9Expr.TInt) => SOME V9Expr.TDate
        | _ => NONE
    in
      case e of
        V9Expr.Col s => lookup s
      | V9Expr.Lit l =>
          (case l of
             V9Expr.LNull => NONE
           | V9Expr.LInt _ => SOME V9Expr.TInt
           | V9Expr.LInt64 _ => SOME V9Expr.TInt64
           | V9Expr.LReal _ => SOME V9Expr.TReal
           | V9Expr.LBool _ => SOME V9Expr.TBool
           | V9Expr.LStr _ => SOME V9Expr.TStr
           | V9Expr.LDate _ => SOME V9Expr.TDate)
      | V9Expr.UnOp (u, a) =>
          (case u of
             V9Expr.UNeg => inferExprType env a
           | V9Expr.UAbs => inferExprType env a
           | V9Expr.UNot => SOME V9Expr.TBool
           | V9Expr.UNot3 => SOME V9Expr.TBool
           | V9Expr.UIsNull => SOME V9Expr.TBool
           | V9Expr.UIsNotNull => SOME V9Expr.TBool
           | V9Expr.UToLower => SOME V9Expr.TStr
           | V9Expr.UToUpper => SOME V9Expr.TStr
           | V9Expr.UStrLen => SOME V9Expr.TInt
           | V9Expr.UCast ty => SOME ty)
      | V9Expr.BinOp (b, a, x) =>
          (case b of
             V9Expr.BAdd => numUnify (inferExprType env a, inferExprType env x)
           | V9Expr.BSub => numUnify (inferExprType env a, inferExprType env x)
           | V9Expr.BMul => numUnify (inferExprType env a, inferExprType env x)
           | V9Expr.BDiv => SOME V9Expr.TReal
           | V9Expr.BMod => SOME V9Expr.TInt
           | V9Expr.BStrConcat => SOME V9Expr.TStr
           | _ => SOME V9Expr.TBool)
      | V9Expr.FillNull (a, d) =>
          (case inferExprType env a of SOME t => SOME t | NONE => inferExprType env d)
      | V9Expr.Coalesce es =>
          List.foldl (fn (x, acc) => case acc of SOME _ => acc | NONE => inferExprType env x) NONE es
      | V9Expr.IfElse (_, t, f) =>
          (case inferExprType env t of SOME ty => SOME ty | NONE => inferExprType env f)
      | V9Expr.IsIn _ => SOME V9Expr.TBool
      | V9Expr.Between _ => SOME V9Expr.TBool
      | V9Expr.Alias (a, _) => inferExprType env a
      | V9Expr.Udf {retTy, ...} => SOME retTy
    end

  fun inferAggType (env : (string * V9Expr.col_type option) list)
                   ({aggOp, ...} : V9Expr.agg_spec) : V9Expr.col_type option =
    case aggOp of
      V9Expr.AggCountAll => SOME V9Expr.TInt
    | V9Expr.AggCountNonNull _ => SOME V9Expr.TInt
    | V9Expr.AggCountNull _ => SOME V9Expr.TInt
    | V9Expr.AggSum e => inferExprType env e
    | V9Expr.AggMean _ => SOME V9Expr.TReal
    | V9Expr.AggMin e => inferExprType env e
    | V9Expr.AggMax e => inferExprType env e
    | V9Expr.AggStd _ => SOME V9Expr.TReal
    | V9Expr.AggVar _ => SOME V9Expr.TReal
    | V9Expr.AggNUnique _ => SOME V9Expr.TInt

  fun inferSchema (p : plan) : (string * V9Expr.col_type option) list =
    case p of
      Scan (src, NONE) => List.map (fn (n, t) => (n, SOME t)) (#schema src)
    | Scan (src, SOME keep) =>
        List.mapPartial (fn (n, t) => if memStr (n, keep) then SOME (n, SOME t) else NONE) (#schema src)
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
        in List.map (fn (outN, e) => (outN, inferExprType s e)) projs end
    | WithCols (inp, defs) =>
        let
          val base = inferSchema inp
          fun addOne ((n, e), acc) =
            let
              val ty = inferExprType acc e
              fun replace [] = [(n, ty)]
                | replace ((k, t) :: rest) =
                    if k = n then (n, ty) :: rest else (k, t) :: replace rest
            in
              replace acc
            end
        in
          List.foldl addOne base defs
        end
    | Join {left, right, rightOn, how, suffix, ...} =>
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
                       memStr (rn, rightOn) andalso memStr (rn, leftNames) then NONE
                    else
                      let val outN = if memStr (rn, leftNames) then rn ^ suffix else rn
                      in SOME (outN, rt) end) sr
              in
                sl @ rightKeep
              end
        end
    | GroupBy {input, keys, aggs, ...} =>
        let
          val s = inferSchema input
          val kCols = List.map (fn k =>
            case List.find (fn (n, _) => n = k) s of SOME pair => pair | NONE => (k, NONE)) keys
          val aCols = List.map (fn a => (#outName a, inferAggType s a)) aggs
        in
          kCols @ aCols
        end
    | Sort {input, ...} => inferSchema input
    | Limit {input, ...} => inferSchema input
    | Distinct {input, ...} => inferSchema input

  fun estimateRows (p : plan) : int option =
    case p of
      Scan (src, _) => SOME (#nrows src)
    | SqliteScan sq => #limit sq
    | Filter (inp, _) => Option.map (fn n => Int.max (1, n div 4)) (estimateRows inp)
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
    | GroupBy {input, ...} => Option.map (fn n => Int.max (1, n div 4)) (estimateRows input)
    | Sort {input, ...} => estimateRows input
    | Limit {input, len, ...} =>
        (case estimateRows input of SOME n => SOME (Int.min (n, len)) | NONE => SOME len)
    | Distinct {input, ...} => estimateRows input

  fun sortDirStr Asc = "ASC"
    | sortDirStr Desc = "DESC"

  fun joinHowStr h =
    case h of
      Inner => "Inner" | Left => "Left" | Right => "Right" | Full => "Full"
    | Semi => "Semi" | Anti => "Anti" | Cross => "Cross"

  fun sqlLit (l : V9Expr.lit) : string =
    case l of
      V9Expr.LNull => "NULL"
    | V9Expr.LInt n => SqliteValue.sqlQuote (SqliteValue.Int (Int64.fromInt n))
    | V9Expr.LInt64 n => SqliteValue.sqlQuote (SqliteValue.Int n)
    | V9Expr.LReal r => SqliteValue.sqlQuote (SqliteValue.Real r)
    | V9Expr.LBool b => if b then "1" else "0"
    | V9Expr.LStr s => SqliteValue.sqlQuote (SqliteValue.Text s)
    | V9Expr.LDate rd => Int.toString rd

  fun sqlOfExpr (colMap : (string * string) list) (e : V9Expr.expr) : string =
    let
      fun lookupCol s =
        case List.find (fn (k, _) => k = s) colMap of
          SOME (_, sqlRef) => sqlRef
        | NONE => SqliteBridge.quoteIdent s
      fun go ex =
        case ex of
          V9Expr.Col s => lookupCol s
        | V9Expr.Lit l => sqlLit l
        | V9Expr.Alias (a, _) => go a
        | V9Expr.UnOp (u, a) =>
            (case u of
               V9Expr.UNeg => "(-(" ^ go a ^ "))"
             | V9Expr.UAbs => "ABS(" ^ go a ^ ")"
             | V9Expr.UNot => "(NOT COALESCE(" ^ go a ^ ", 0))"
             | V9Expr.UNot3 => "(NOT (" ^ go a ^ "))"
             | V9Expr.UIsNull => "((" ^ go a ^ ") IS NULL)"
             | V9Expr.UIsNotNull => "((" ^ go a ^ ") IS NOT NULL)"
             | V9Expr.UToLower => "LOWER(" ^ go a ^ ")"
             | V9Expr.UToUpper => "UPPER(" ^ go a ^ ")"
             | V9Expr.UStrLen => "LENGTH(" ^ go a ^ ")"
             | V9Expr.UCast ty =>
                 (case ty of
                    V9Expr.TInt => "CAST(" ^ go a ^ " AS INTEGER)"
                  | V9Expr.TInt64 => "CAST(" ^ go a ^ " AS INTEGER)"
                  | V9Expr.TReal => "CAST(" ^ go a ^ " AS REAL)"
                  | V9Expr.TBool => "(CASE WHEN (" ^ go a ^ ") THEN 1 ELSE 0 END)"
                  | V9Expr.TStr => "CAST(" ^ go a ^ " AS TEXT)"
                  | V9Expr.TDate => "CAST(" ^ go a ^ " AS INTEGER)"))
        | V9Expr.BinOp (b, a, x) =>
            (case b of
               V9Expr.BAdd => "(" ^ go a ^ " + " ^ go x ^ ")"
             | V9Expr.BSub => "(" ^ go a ^ " - " ^ go x ^ ")"
             | V9Expr.BMul => "(" ^ go a ^ " * " ^ go x ^ ")"
             | V9Expr.BDiv => "(CAST(" ^ go a ^ " AS REAL) / " ^ go x ^ ")"
             | V9Expr.BMod => "(" ^ go a ^ " % " ^ go x ^ ")"
             | V9Expr.BGt => "(" ^ go a ^ " > " ^ go x ^ ")"
             | V9Expr.BLt => "(" ^ go a ^ " < " ^ go x ^ ")"
             | V9Expr.BGe => "(" ^ go a ^ " >= " ^ go x ^ ")"
             | V9Expr.BLe => "(" ^ go a ^ " <= " ^ go x ^ ")"
             | V9Expr.BEq => "(" ^ go a ^ " = " ^ go x ^ ")"
             | V9Expr.BNeq => "(" ^ go a ^ " <> " ^ go x ^ ")"
             | V9Expr.BEqMissing => "(" ^ go a ^ " IS " ^ go x ^ ")"
             | V9Expr.BEq3 => "(" ^ go a ^ " = " ^ go x ^ ")"
             | V9Expr.BNeq3 => "(" ^ go a ^ " <> " ^ go x ^ ")"
             | V9Expr.BAnd => "(COALESCE(" ^ go a ^ ", 0) AND COALESCE(" ^ go x ^ ", 0))"
             | V9Expr.BOr => "(COALESCE(" ^ go a ^ ", 0) OR COALESCE(" ^ go x ^ ", 0))"
             | V9Expr.BAnd3 => "(" ^ go a ^ " AND " ^ go x ^ ")"
             | V9Expr.BOr3 => "(" ^ go a ^ " OR " ^ go x ^ ")"
             | V9Expr.BStrConcat => "(" ^ go a ^ " || " ^ go x ^ ")"
             | V9Expr.BStrContains => "(INSTR(" ^ go a ^ ", " ^ go x ^ ") > 0)")
        | V9Expr.FillNull (a, d) => "COALESCE(" ^ go a ^ ", " ^ go d ^ ")"
        | V9Expr.Coalesce es => "COALESCE(" ^ String.concatWith ", " (List.map go es) ^ ")"
        | V9Expr.IfElse (c, t, f) => "(CASE WHEN " ^ go c ^ " THEN " ^ go t ^ " ELSE " ^ go f ^ " END)"
        | V9Expr.IsIn (a, ls) =>
            (case ls of [] => "0" | _ => "(" ^ go a ^ " IN (" ^ String.concatWith ", " (List.map sqlLit ls) ^ "))")
        | V9Expr.Between (a, lo, hi) => "(" ^ go a ^ " BETWEEN " ^ go lo ^ " AND " ^ go hi ^ ")"
        | V9Expr.Udf _ => raise PlanError "sqlOfExpr: UDF cannot be translated to SQL"
    in
      go e
    end

  fun sqlOfAgg (colMap : (string * string) list) ({outName, aggOp} : V9Expr.agg_spec) : string =
    let
      val exprSql =
        case aggOp of
          V9Expr.AggCountAll => "COUNT(*)"
        | V9Expr.AggCountNonNull e => "COUNT(" ^ sqlOfExpr colMap e ^ ")"
        | V9Expr.AggCountNull e => "SUM(CASE WHEN (" ^ sqlOfExpr colMap e ^ ") IS NULL THEN 1 ELSE 0 END)"
        | V9Expr.AggSum e => "SUM(" ^ sqlOfExpr colMap e ^ ")"
        | V9Expr.AggMean e => "AVG(" ^ sqlOfExpr colMap e ^ ")"
        | V9Expr.AggMin e => "MIN(" ^ sqlOfExpr colMap e ^ ")"
        | V9Expr.AggMax e => "MAX(" ^ sqlOfExpr colMap e ^ ")"
        | V9Expr.AggNUnique e => "COUNT(DISTINCT " ^ sqlOfExpr colMap e ^ ")"
        | _ => raise PlanError "sqlOfAgg: unsupported aggregate for SQLite pushdown"
    in
      exprSql ^ " AS " ^ SqliteBridge.quoteIdent outName
    end

  fun buildSqliteSql (sq : sqlite_scan) : string * (string * V9Expr.col_type option) list =
    let
      val outSchema = inferSchema (SqliteScan sq)
      val colMap = #colSql sq
      val selectItems =
        case #groupBy sq of
          SOME keys =>
            let
              val keyItems = List.map (fn k =>
                sqlOfExpr colMap (V9Expr.Col k) ^ " AS " ^ SqliteBridge.quoteIdent k) keys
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
                      sqlOfExpr colMap (V9Expr.Col n) ^ " AS " ^ SqliteBridge.quoteIdent n) cols)
             | SOME [] => ["1"]
             | SOME projs =>
                 List.map (fn (outN, e) => sqlOfExpr colMap e ^ " AS " ^ SqliteBridge.quoteIdent outN) projs)
      val distinctKw = if #distinct sq then "DISTINCT " else ""
      val fromClause =
        " FROM " ^ SqliteBridge.quoteIdent (#table sq) ^ " AS " ^ SqliteBridge.quoteIdent (#alias sq)
      val joinClauses =
        String.concat (List.map (fn jc =>
          let
            val kw = case #how jc of Left => " LEFT JOIN " | _ => " INNER JOIN "
            val onEqs = List.map (fn (l, r) => l ^ " = " ^ r) (#on jc)
            val onAll = onEqs @ #onPredsSql jc
            val onCond =
              case onAll of
                [] => "1 = 1"
              | _ => String.concatWith " AND " onAll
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
        | SOME ks => " GROUP BY " ^ String.concatWith ", " (List.map (fn k => sqlOfExpr colMap (V9Expr.Col k)) ks)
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
                  | (NONE, NONE) => sqlOfExpr colMap (V9Expr.Col k)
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

  (* ---- Optimizer: Fusion, Predicate Pushdown, SQLite Pushdown, Pruning ---- *)

  fun isNone opt = not (Option.isSome opt)

  fun sameSqliteDb (l : sqlite_scan, r : sqlite_scan) : bool =
    case (#tracker l, #tracker r) of
      (SOME t1, SOME t2) => t1 = t2
    | _ =>
        let
          fun dbMainPath db =
            case Sqlite.query (db, "PRAGMA database_list", []) of
              row :: _ =>
                (case Sqlite.columnValues row of
                   _ :: _ :: SqliteValue.Text p :: _ => p
                 | _ => "")
            | [] => ""
          val p1 = dbMainPath (#db l)
          val p2 = dbMainPath (#db r)
        in
          String.size p1 > 0 andalso p1 = p2
        end

  fun fuse (p : plan) : plan =
    case p of
      Scan _ => p
    | SqliteScan _ => p
    | Filter (inp, e) =>
        (case fuse inp of
           Filter (gchild, e1) => Filter (gchild, V9Expr.E.andE (e1, e))
         | child' =>
             (case e of
                V9Expr.Lit (V9Expr.LBool true) => child'
              | _ => Filter (child', e)))
    | Project (inp, projs) =>
        (case fuse inp of
           Project (gchild, p1s) =>
             if List.all (fn (_, e) => not (V9Expr.containsUdf e)) p1s then
               let
                 fun lookupP s =
                   case List.find (fn (n, _) => n = s) p1s of SOME (_, e) => SOME e | NONE => NONE
               in
                 Project (gchild, List.map (fn (n, e) => (n, V9Expr.substExpr lookupP e)) projs)
               end
             else Project (Project (gchild, p1s), projs)
         | child' => Project (child', projs))
    | WithCols (inp, defs) =>
        (case fuse inp of
           WithCols (gchild, d1s) =>
             if List.all (fn (_, e) => not (V9Expr.containsUdf e)) d1s then
               let
                 fun lookupD s =
                   case List.find (fn (n, _) => n = s) d1s of SOME (_, e) => SOME e | NONE => NONE
                 val defs' = List.map (fn (n, e) => (n, V9Expr.substExpr lookupD e)) defs
                 val overridden = List.map #1 defs'
                 val keptD1 = List.filter (fn (n, _) => not (memStr (n, overridden))) d1s
               in
                 WithCols (gchild, keptD1 @ defs')
               end
             else WithCols (WithCols (gchild, d1s), defs)
         | child' => WithCols (child', defs))
    | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        Join {left = fuse left, right = fuse right, leftOn = leftOn, rightOn = rightOn,
              how = how, suffix = suffix, strategy = strategy}
    | GroupBy {input, keys, aggs, maintainOrder} =>
        GroupBy {input = fuse input, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
    | Sort {input, keys, nullsLast} =>
        Sort {input = fuse input, keys = keys, nullsLast = nullsLast}
    | Limit {input, offset, len} =>
        (case fuse input of
           Limit {input = gchild, offset = o1, len = l1} =>
             Limit {input = gchild, offset = o1 + offset, len = Int.min (len, Int.max (0, l1 - offset))}
         | child' => Limit {input = child', offset = offset, len = len})
    | Distinct {input, subset, keepFirst} =>
        Distinct {input = fuse input, subset = subset, keepFirst = keepFirst}

  fun wrapFilter (p : plan, cs : V9Expr.expr list) : plan =
    case cs of [] => p | _ => Filter (p, V9Expr.combineConjuncts cs)

  fun pushPredsDown (cs : V9Expr.expr list) (p : plan) : plan =
    if List.null cs then pushPredicates p
    else
      case p of
        Scan _ => wrapFilter (p, cs)
      | SqliteScan sq =>
          if Option.isSome (#limit sq) orelse Option.isSome (#offset sq) orelse
             Option.isSome (#groupBy sq) orelse (#distinct sq) then
            wrapFilter (p, cs)
          else
            let
              val (sqlCs, smlCs) = List.partition V9Expr.isSqlTranslatable cs
              val (pushable, residual) =
                case #selectCols sq of
                  NONE => (sqlCs, smlCs)
                | SOME projs =>
                    let
                      fun lookupProj s =
                        case List.find (fn (n, _) => n = s) projs of SOME (_, e) => SOME e | NONE => NONE
                    in
                      if List.all (fn (_, e) => V9Expr.isSqlTranslatable e) projs then
                        (List.map (V9Expr.substExpr lookupProj) sqlCs, smlCs)
                      else ([], cs)
                    end
              val sq' = {
                db = #db sq, table = #table sq, alias = #alias sq,
                schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                selectCols = #selectCols sq,
                wherePreds = #wherePreds sq @ pushable,
                joins = #joins sq, groupBy = #groupBy sq, aggs = #aggs sq,
                orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                distinct = #distinct sq, rejectNaN = #rejectNaN sq
              }
            in
              wrapFilter (SqliteScan sq', residual)
            end
      | Filter (inp, e) => pushPredsDown (V9Expr.splitConjuncts e @ cs) inp
      | Sort {input, keys, nullsLast} =>
          Sort {input = pushPredsDown cs input, keys = keys, nullsLast = nullsLast}
      | Project (inp, projs) =>
          let
            fun lookupProj s =
              case List.find (fn (n, e) => n = s andalso not (V9Expr.containsUdf e)) projs of
                SOME (_, e) => SOME e | NONE => NONE
            fun canPush e =
              List.all (fn c =>
                case List.find (fn (n, _) => n = c) projs of
                  SOME (_, pe) => not (V9Expr.containsUdf pe) | NONE => false) (V9Expr.referencedCols e)
            val (pushable, keepAbove) = List.partition canPush cs
            val pushedExprs = List.map (V9Expr.substExpr lookupProj) pushable
          in
            wrapFilter (Project (pushPredsDown pushedExprs inp, projs), keepAbove)
          end
      | WithCols (inp, defs) =>
          let
            val defNames = List.map #1 defs
            fun indep e = List.all (fn c => not (memStr (c, defNames))) (V9Expr.referencedCols e)
            val (indepCs, depCs) = List.partition indep cs
            fun canSubstDep e =
              List.all (fn c =>
                case List.find (fn (n, _) => n = c) defs of
                  SOME (_, de) => not (V9Expr.containsUdf de) | NONE => true) (V9Expr.referencedCols e)
            fun lookupDef s =
              case List.find (fn (n, _) => n = s) defs of SOME (_, de) => SOME de | NONE => NONE
            val (substable, stayAbove) = List.partition canSubstDep depCs
            val subCs = List.map (V9Expr.substExpr lookupDef) substable
          in
            wrapFilter (WithCols (pushPredsDown (indepCs @ subCs) inp, defs), stayAbove)
          end
      | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          let
            val sl = List.map #1 (inferSchema left)
            val srRaw = List.map #1 (inferSchema right)
            val rightOutToRaw =
              case how of
                Semi => []
              | Anti => []
              | _ =>
                  List.mapPartial (fn rn =>
                    if (how = Inner orelse how = Left orelse how = Right)
                       andalso memStr (rn, rightOn) andalso memStr (rn, sl) then NONE
                    else
                      let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                      in SOME (outN, rn) end) srRaw
            val rightOutNames = List.map #1 rightOutToRaw
            fun onlyLeft e =
              List.all (fn c => memStr (c, sl) andalso not (memStr (c, rightOutNames))) (V9Expr.referencedCols e)
            fun onlyRight e =
              List.all (fn c => memStr (c, rightOutNames) andalso not (memStr (c, sl))) (V9Expr.referencedCols e)
            val (lCs, rCs, topCs) =
              case how of
                Inner =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                      val (rOnly, both) = List.partition onlyRight rest1
                  in (lOnly, List.map (V9Expr.renameExpr rightOutToRaw) rOnly, both) end
              | Cross =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                      val (rOnly, both) = List.partition onlyRight rest1
                  in (lOnly, List.map (V9Expr.renameExpr rightOutToRaw) rOnly, both) end
              | Left =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                  in (lOnly, [], rest1) end
              | Right =>
                  let val (rOnly, rest1) = List.partition onlyRight cs
                  in ([], List.map (V9Expr.renameExpr rightOutToRaw) rOnly, rest1) end
              | Semi => (cs, [], [])
              | Anti => (cs, [], [])
              | Full => ([], [], cs)
          in
            wrapFilter (Join {
              left = pushPredsDown lCs left,
              right = pushPredsDown rCs right,
              leftOn = leftOn, rightOn = rightOn,
              how = how, suffix = suffix, strategy = strategy
            }, topCs)
          end
      | GroupBy {input, keys, aggs, maintainOrder} =>
          let
            fun onlyKeys e = List.all (fn c => memStr (c, keys)) (V9Expr.referencedCols e)
            val (keyCs, aggCs) = List.partition onlyKeys cs
          in
            wrapFilter (GroupBy {
              input = pushPredsDown keyCs input,
              keys = keys, aggs = aggs, maintainOrder = maintainOrder
            }, aggCs)
          end
      | Distinct {input, subset, keepFirst} =>
          (case subset of
             NONE => Distinct {input = pushPredsDown cs input, subset = NONE, keepFirst = keepFirst}
           | SOME ks =>
               let
                 fun onlyKs e = List.all (fn c => memStr (c, ks)) (V9Expr.referencedCols e)
                 val (kCs, restCs) = List.partition onlyKs cs
               in
                 wrapFilter (Distinct {input = pushPredsDown kCs input, subset = SOME ks, keepFirst = keepFirst}, restCs)
               end)
      | _ => wrapFilter (pushPredicates p, cs)

  and pushPredicates (p : plan) : plan =
    case p of
      Scan _ => p
    | SqliteScan _ => p
    | Filter (inp, e) => pushPredsDown (V9Expr.splitConjuncts e) inp
    | Project (inp, projs) => Project (pushPredicates inp, projs)
    | WithCols (inp, defs) => WithCols (pushPredicates inp, defs)
    | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        Join {left = pushPredicates left, right = pushPredicates right,
              leftOn = leftOn, rightOn = rightOn, how = how, suffix = suffix, strategy = strategy}
    | GroupBy {input, keys, aggs, maintainOrder} =>
        GroupBy {input = pushPredicates input, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
    | Sort {input, keys, nullsLast} => Sort {input = pushPredicates input, keys = keys, nullsLast = nullsLast}
    | Limit {input, offset, len} => Limit {input = pushPredicates input, offset = offset, len = len}
    | Distinct {input, subset, keepFirst} =>
        Distinct {input = pushPredicates input, subset = subset, keepFirst = keepFirst}

  fun reAliasSqlRef (oldPrefix : string, newPrefix : string) (sqlRef : string) : string =
    let
      val qOld = SqliteBridge.quoteIdent oldPrefix ^ "."
      val qNew = SqliteBridge.quoteIdent newPrefix ^ "."
      val nOld = String.size qOld
    in
      if String.size sqlRef >= nOld andalso String.substring (sqlRef, 0, nOld) = qOld then
        qNew ^ String.extract (sqlRef, nOld, NONE)
      else sqlRef
    end

  fun pushToSqlite (underSort : bool) (p : plan) : plan =
    case p of
      Scan _ => p
    | SqliteScan _ => p
    | Filter (inp, e) =>
        (case pushToSqlite false inp of
           SqliteScan sq => pushPredsDown (V9Expr.splitConjuncts e) (SqliteScan sq)
         | child' => Filter (child', e))
    | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = pushToSqlite false left
          val r' = pushToSqlite false right
          (* Pull residual SML filters above Inner join so underlying SQLite scans still merge into SQL JOIN *)
          fun unwrapInnerResidual (Filter (SqliteScan sq, resPred)) = (SOME sq, SOME resPred)
            | unwrapInnerResidual (SqliteScan sq) = (SOME sq, NONE)
            | unwrapInnerResidual _ = (NONE, NONE)
          fun canMergeSql (lsq : sqlite_scan, rsq : sqlite_scan) =
            (how = Inner orelse how = Left) andalso
            sameSqliteDb (lsq, rsq) andalso
            isNone (#groupBy lsq) andalso isNone (#groupBy rsq) andalso
            isNone (#limit lsq) andalso isNone (#limit rsq) andalso
            isNone (#offset lsq) andalso isNone (#offset rsq) andalso
            not (#distinct lsq) andalso not (#distinct rsq) andalso
            List.null (#orderBy lsq) andalso List.null (#orderBy rsq) andalso
            isNone (#selectCols lsq) andalso isNone (#selectCols rsq) andalso
            List.null (#joins rsq)
          fun mergeSql (lsq : sqlite_scan, rsq : sqlite_scan) : sqlite_scan =
            let
              val newRightAlias = "t" ^ Int.toString (1 + List.length (#joins lsq))
              val rColSql' =
                List.map (fn (n, refS) => (n, reAliasSqlRef (#alias rsq, newRightAlias) refS)) (#colSql rsq)
              fun lookupSql (m, name) =
                case List.find (fn (k, _) => k = name) m of
                  SOME (_, refS) => refS | NONE => SqliteBridge.quoteIdent name
              val onPairs =
                ListPair.map (fn (ln, rn) => (lookupSql (#colSql lsq, ln), lookupSql (rColSql', rn)))
                  (leftOn, rightOn)
              val leftNames = List.map #1 (#schema lsq)
              val rightRenamePairs =
                List.mapPartial (fn (rn, rt) =>
                  if memStr (rn, rightOn) andalso memStr (rn, leftNames) then NONE
                  else
                    let val outN = if memStr (rn, leftNames) then rn ^ suffix else rn
                    in SOME (rn, outN, rt) end) (#schema rsq)
              val rightOutRename = List.map (fn (rn, outN, _) => (rn, outN)) rightRenamePairs
              val mergedSchema = #schema lsq @ List.map (fn (_, outN, rt) => (outN, rt)) rightRenamePairs
              val mergedColSql =
                #colSql lsq @ List.map (fn (rn, outN, _) => (outN, lookupSql (rColSql', rn))) rightRenamePairs
              val renameRightRef =
                V9Expr.substExpr (fn s =>
                  SOME (V9Expr.Col (
                    case List.find (fn (oldN, _) => oldN = s) rightOutRename of
                      SOME (_, newN) => newN
                    | NONE =>
                        let
                          fun findLeftKey ([], []) = s
                            | findLeftKey (lk :: lks, rk :: rks) = if rk = s then lk else findLeftKey (lks, rks)
                            | findLeftKey _ = s
                        in findLeftKey (leftOn, rightOn) end)))
              val (outerRWhere, onPredsSql) =
                case how of
                  Left => ([], List.map (sqlOfExpr rColSql') (#wherePreds rsq))
                | _ => (List.map renameRightRef (#wherePreds rsq), [])
              val joinClause : sqlite_join_clause = {
                how = how, rightTable = #table rsq, rightAlias = newRightAlias,
                on = onPairs, onPredsSql = onPredsSql
              }
            in
              {
                db = #db lsq, table = #table lsq, alias = #alias lsq,
                schema = mergedSchema,
                tracker = case #tracker lsq of SOME _ => #tracker lsq | NONE => #tracker rsq,
                colSql = mergedColSql, selectCols = NONE,
                wherePreds = #wherePreds lsq @ outerRWhere,
                joins = #joins lsq @ [joinClause],
                groupBy = NONE, aggs = [], orderBy = [], limit = NONE, offset = NONE,
                distinct = false, rejectNaN = #rejectNaN lsq orelse #rejectNaN rsq
              }
            end
        in
          case (l', r') of
            (SqliteScan lsq, SqliteScan rsq) =>
              if canMergeSql (lsq, rsq) then SqliteScan (mergeSql (lsq, rsq))
              else Join {left = l', right = r', leftOn = leftOn, rightOn = rightOn,
                         how = how, suffix = suffix, strategy = strategy}
          | _ =>
              if how = Inner then
                case (unwrapInnerResidual l', unwrapInnerResidual r') of
                  ((SOME lsq, resLOpt), (SOME rsq, resROpt)) =>
                    if canMergeSql (lsq, rsq) then
                      let
                        val merged = SqliteScan (mergeSql (lsq, rsq))
                        val leftNames = List.map #1 (#schema lsq)
                        val rightRenamedPred =
                          case resROpt of
                            NONE => NONE
                          | SOME rp =>
                              SOME (V9Expr.substExpr (fn s =>
                                if memStr (s, rightOn) andalso memStr (s, leftNames) then
                                  let
                                    fun fk ([], []) = NONE
                                      | fk (lk :: lks, rk :: rks) = if rk = s then SOME (V9Expr.Col lk) else fk (lks, rks)
                                      | fk _ = NONE
                                  in fk (leftOn, rightOn) end
                                else if memStr (s, leftNames) then SOME (V9Expr.Col (s ^ suffix))
                                else NONE) rp)
                        val residuals = List.mapPartial (fn x => x) [resLOpt, rightRenamedPred]
                      in
                        wrapFilter (merged, residuals)
                      end
                    else Join {left = l', right = r', leftOn = leftOn, rightOn = rightOn,
                               how = how, suffix = suffix, strategy = strategy}
                | _ => Join {left = l', right = r', leftOn = leftOn, rightOn = rightOn,
                             how = how, suffix = suffix, strategy = strategy}
              else Join {left = l', right = r', leftOn = leftOn, rightOn = rightOn,
                         how = how, suffix = suffix, strategy = strategy}
        end
    | Project (inp, projs) =>
        (case pushToSqlite underSort inp of
           SqliteScan sq =>
             if isNone (#groupBy sq) andalso isNone (#limit sq) andalso
                isNone (#offset sq) andalso List.null (#orderBy sq) andalso
                List.all (fn (_, e) => V9Expr.isSqlTranslatable e) projs then
               let
                 val projs' =
                   case #selectCols sq of
                     NONE => projs
                   | SOME prev =>
                       let
                         fun lookupPrev s =
                           case List.find (fn (n, _) => n = s) prev of SOME (_, e) => SOME e | NONE => NONE
                       in
                         List.map (fn (n, e) => (n, V9Expr.substExpr lookupPrev e)) projs
                       end
               in
                 SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = SOME projs',
                   wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = #groupBy sq, aggs = #aggs sq,
                   orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                   distinct = #distinct sq, rejectNaN = #rejectNaN sq
                 }
               end
             else Project (SqliteScan sq, projs)
         | child' => Project (child', projs))
    | GroupBy {input, keys, aggs, maintainOrder} =>
        (case pushToSqlite false input of
           SqliteScan sq =>
             let
               val orderSafe = (not maintainOrder) orelse underSort
               val canPush =
                 orderSafe andalso isNone (#groupBy sq) andalso
                 isNone (#limit sq) andalso isNone (#offset sq) andalso
                 not (#distinct sq) andalso List.null (#orderBy sq) andalso
                 List.all V9Expr.isAggSqlTranslatable aggs
               val (keysOk, keys', aggs') =
                 case #selectCols sq of
                   NONE => (true, keys, aggs)
                 | SOME prev =>
                     let
                       val allKeysSimple =
                         List.all (fn k =>
                           case List.find (fn (n, _) => n = k) prev of
                             SOME (_, V9Expr.Col _) => true | _ => false) keys
                       fun lookupPrev s =
                         case List.find (fn (n, _) => n = s) prev of SOME (_, e) => SOME e | NONE => NONE
                       val ks = List.map (fn k =>
                         case lookupPrev k of SOME (V9Expr.Col orig) => orig | _ => k) keys
                       val ags = List.map (V9Expr.mapAggExpr (V9Expr.substExpr lookupPrev)) aggs
                     in
                       (allKeysSimple, ks, ags)
                     end
             in
               if canPush andalso keysOk then
                 SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = NONE, wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = SOME keys', aggs = aggs',
                   orderBy = [], limit = NONE, offset = NONE,
                   distinct = false, rejectNaN = #rejectNaN sq
                 }
               else
                 GroupBy {input = SqliteScan sq, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
             end
         | child' => GroupBy {input = child', keys = keys, aggs = aggs, maintainOrder = maintainOrder})
    | Sort {input, keys, nullsLast} =>
        (case pushToSqlite true input of
           SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) andalso List.null (#orderBy sq) then
               SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq, wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = List.map (fn k => (k, nullsLast)) keys,
                 limit = #limit sq, offset = #offset sq,
                 distinct = #distinct sq, rejectNaN = #rejectNaN sq
               }
             else Sort {input = SqliteScan sq, keys = keys, nullsLast = nullsLast}
         | child' => Sort {input = child', keys = keys, nullsLast = nullsLast})
    | Limit {input, offset, len} =>
        (case pushToSqlite underSort input of
           SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) then
               SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq, wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq, orderBy = #orderBy sq,
                 limit = SOME len, offset = if offset <= 0 then NONE else SOME offset,
                 distinct = #distinct sq, rejectNaN = #rejectNaN sq
               }
             else Limit {input = SqliteScan sq, offset = offset, len = len}
         | child' => Limit {input = child', offset = offset, len = len})
    | Distinct {input, subset = NONE, keepFirst} =>
        (case pushToSqlite false input of
           SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) andalso isNone (#groupBy sq) then
               SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq, wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq, orderBy = #orderBy sq,
                 limit = #limit sq, offset = #offset sq, distinct = true, rejectNaN = #rejectNaN sq
               }
             else Distinct {input = SqliteScan sq, subset = NONE, keepFirst = keepFirst}
         | child' => Distinct {input = child', subset = NONE, keepFirst = keepFirst})
    | Distinct {input, subset, keepFirst} =>
        Distinct {input = pushToSqlite false input, subset = subset, keepFirst = keepFirst}
    | WithCols (inp, defs) => WithCols (pushToSqlite false inp, defs)

  fun prune (neededOpt : string list option) (p : plan) : plan =
    let
      fun allColsOf pl = List.map #1 (inferSchema pl)
      fun keepCols needed allNames = List.filter (fn n => memStr (n, needed)) allNames
    in
      case p of
        Scan (src, oldKeep) =>
          (case neededOpt of
             NONE => Scan (src, oldKeep)
           | SOME needed =>
               let
                 val schemaNames = List.map #1 (#schema src)
                 val baseNames =
                   case oldKeep of
                     NONE => schemaNames
                   | SOME ks => List.filter (fn n => memStr (n, ks)) schemaNames
               in
                 Scan (src, SOME (keepCols needed baseNames))
               end)
      | SqliteScan sq =>
          (case neededOpt of
             NONE => p
           | SOME needed =>
               if Option.isSome (#groupBy sq) orelse (#distinct sq) orelse
                  List.exists (fn ((k, _), _) => not (memStr (k, needed))) (#orderBy sq) then p
               else
                 let
                   val newSelect =
                     case #selectCols sq of
                       NONE =>
                         let val kept = List.filter (fn (n, _) => memStr (n, needed)) (#schema sq)
                         in SOME (List.map (fn (n, _) => (n, V9Expr.Col n)) kept) end
                     | SOME projs => SOME (List.filter (fn (n, _) => memStr (n, needed)) projs)
                 in
                   SqliteScan {
                     db = #db sq, table = #table sq, alias = #alias sq,
                     schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                     selectCols = newSelect, wherePreds = #wherePreds sq, joins = #joins sq,
                     groupBy = #groupBy sq, aggs = #aggs sq, orderBy = #orderBy sq,
                     limit = #limit sq, offset = #offset sq, distinct = #distinct sq,
                     rejectNaN = #rejectNaN sq
                   }
                 end)
      | Filter (inp, e) =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, V9Expr.referencedCols e))
          in
            Filter (prune inpNeed inp, e)
          end
      | Project (inp, projs) =>
          let
            val keptProjs =
              case neededOpt of
                NONE => projs
              | SOME needed => List.filter (fn (n, _) => memStr (n, needed)) projs
            val req = List.foldl (fn ((_, e), acc) => unionStrs (acc, V9Expr.referencedCols e)) [] keptProjs
          in
            Project (prune (SOME req) inp, keptProjs)
          end
      | WithCols (inp, defs) =>
          (case neededOpt of
             NONE =>
               let
                 val allInp = allColsOf inp
                 val defDeps = List.foldl (fn ((_, e), acc) => unionStrs (acc, V9Expr.referencedCols e)) [] defs
               in
                 WithCols (prune (SOME (unionStrs (allInp, defDeps))) inp, defs)
               end
           | SOME needed =>
               let
                 val keptDefs = List.filter (fn (n, _) => memStr (n, needed)) defs
                 val keptNames = List.map #1 keptDefs
                 val passthrough = diffStrs (needed, keptNames)
                 val defDeps = List.foldl (fn ((_, e), acc) => unionStrs (acc, V9Expr.referencedCols e)) [] keptDefs
                 val inpNeed = unionStrs (passthrough, defDeps)
                 val inp' = prune (SOME inpNeed) inp
               in
                 if List.null keptDefs then inp' else WithCols (inp', keptDefs)
               end)
      | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          (case neededOpt of
             NONE => Join {left = prune NONE left, right = prune NONE right,
                           leftOn = leftOn, rightOn = rightOn, how = how, suffix = suffix, strategy = strategy}
           | SOME needed =>
               let
                 val sl = allColsOf left
                 val sr = allColsOf right
                 val lUsed = List.filter (fn ln => memStr (ln, needed)) sl
                 val lNeed = unionStrs (lUsed, leftOn)
                 val rUsed =
                   case how of
                     Semi => []
                   | Anti => []
                   | _ =>
                       List.mapPartial (fn rn =>
                         if (how = Inner orelse how = Left orelse how = Right) andalso
                            memStr (rn, rightOn) andalso memStr (rn, sl) then
                           if memStr (rn, needed) then SOME rn else NONE
                         else
                           let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                           in if memStr (outN, needed) then SOME rn else NONE end) sr
                 val rNeed = unionStrs (rUsed, rightOn)
                 val left' = prune (SOME lNeed) left
                 val right' = prune (SOME rNeed) right
                 val joined' = Join {left = left', right = right',
                                     leftOn = leftOn, rightOn = rightOn, how = how, suffix = suffix, strategy = strategy}
                 val lPost = allColsOf left'
                 val rPost = allColsOf right'
               in
                 case how of
                   Semi => joined'
                 | Anti => joined'
                 | _ =>
                     let
                       val leftOutProjs =
                         List.mapPartial (fn ln =>
                           if memStr (ln, needed) then SOME (ln, V9Expr.Col ln) else NONE) lPost
                       fun mapRightCol (rn, (projsRev, changed)) =
                         let
                           val preDropped =
                             (how = Inner orelse how = Left orelse how = Right) andalso
                             memStr (rn, rightOn) andalso memStr (rn, sl)
                         in
                           if preDropped then (projsRev, changed)
                           else
                             let val preOut = if memStr (rn, sl) then rn ^ suffix else rn
                             in
                               if not (memStr (preOut, needed)) then (projsRev, changed)
                               else
                                 let val postOut = if memStr (rn, lPost) then rn ^ suffix else rn
                                 in
                                   ((preOut, V9Expr.Col postOut) :: projsRev, changed orelse preOut <> postOut)
                                 end
                             end
                         end
                       val (rOutRev, anyRenamed) = List.foldl mapRightCol ([], false) rPost
                     in
                       if anyRenamed then Project (joined', leftOutProjs @ List.rev rOutRev)
                       else joined'
                     end
               end)
      | GroupBy {input, keys, aggs, maintainOrder} =>
          let
            val keptAggs =
              case neededOpt of
                NONE => aggs
              | SOME needed => List.filter (fn a => memStr (#outName a, needed)) aggs
            val aggDeps = List.foldl (fn (a, acc) => unionStrs (acc, V9Expr.referencedColsAgg a)) [] keptAggs
            val inpNeed = unionStrs (keys, aggDeps)
          in
            GroupBy {input = prune (SOME inpNeed) input, keys = keys, aggs = keptAggs, maintainOrder = maintainOrder}
          end
      | Sort {input, keys, nullsLast} =>
          let
            val inpNeed =
              case neededOpt of NONE => NONE | SOME needed => SOME (unionStrs (needed, List.map #1 keys))
          in
            Sort {input = prune inpNeed input, keys = keys, nullsLast = nullsLast}
          end
      | Limit {input, offset, len} => Limit {input = prune neededOpt input, offset = offset, len = len}
      | Distinct {input, subset, keepFirst} =>
          let
            val inpNeed =
              case (neededOpt, subset) of
                (NONE, _) => NONE
              | (SOME _, NONE) => NONE
              | (SOME needed, SOME ks) => SOME (unionStrs (needed, ks))
          in
            Distinct {input = prune inpNeed input, subset = subset, keepFirst = keepFirst}
          end
    end

  fun chooseJoin (orderMatters : bool) (p : plan) : plan =
    case p of
      Scan _ => p
    | SqliteScan _ => p
    | Filter (inp, e) => Filter (chooseJoin orderMatters inp, e)
    | Project (inp, projs) => Project (chooseJoin orderMatters inp, projs)
    | WithCols (inp, defs) => WithCols (chooseJoin orderMatters inp, defs)
    | Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = chooseJoin orderMatters left
          val r' = chooseJoin false right
          val strat' =
            case strategy of
              AutoJoin =>
                if how = Cross then CrossJoin
                else
                  (case (estimateRows l', estimateRows r') of
                     (SOME nl, SOME nr) =>
                       if how = Inner andalso nl < nr andalso not orderMatters then HashJoinBuildLeft
                       else if how = Right then HashJoinBuildLeft
                       else HashJoinBuildRight
                   | _ => if how = Right then HashJoinBuildLeft else HashJoinBuildRight)
            | other => other
        in
          Join {left = l', right = r', leftOn = leftOn, rightOn = rightOn,
                how = how, suffix = suffix, strategy = strat'}
        end
    | GroupBy {input, keys, aggs, maintainOrder} =>
        GroupBy {input = chooseJoin maintainOrder input, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
    | Sort {input, keys, nullsLast} => Sort {input = chooseJoin false input, keys = keys, nullsLast = nullsLast}
    | Limit {input, offset, len} => Limit {input = chooseJoin true input, offset = offset, len = len}
    | Distinct {input, subset, keepFirst} =>
        Distinct {input = chooseJoin keepFirst input, subset = subset, keepFirst = keepFirst}

  fun optimize (p : plan) : plan =
    let
      val p1 = fuse p
      val p2 = pushPredicates p1
      val p3 = pushToSqlite false p2
      val p4 = pushPredicates p3
      val p5 = prune NONE p4
      val p6 = fuse p5
    in
      chooseJoin true p6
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
        Scan (src, NONE) => lineDoc ("Scan[" ^ #id src ^ "] cols=*", [])
      | Scan (src, SOME cols) => lineDoc ("Scan[" ^ #id src ^ "] cols=[" ^ String.concatWith ", " cols ^ "]", [])
      | SqliteScan sq =>
          let val (sql, _) = buildSqliteSql sq
          in lineDoc ("SqliteScan[" ^ #table sq ^ "] SQL=(" ^ sql ^ ")", []) end
      | Filter (inp, e) => lineDoc ("Filter(" ^ V9Expr.showExpr e ^ ")", [inp])
      | Project (inp, projs) =>
          lineDoc ("Project(" ^ String.concatWith ", " (List.map (fn (n, e) =>
            case e of V9Expr.Col s => if s = n then n else s ^ " AS " ^ n | _ => V9Expr.showExpr e ^ " AS " ^ n) projs) ^ ")", [inp])
      | WithCols (inp, defs) =>
          lineDoc ("WithCols(" ^ String.concatWith ", " (List.map (fn (n, e) => n ^ " = " ^ V9Expr.showExpr e) defs) ^ ")", [inp])
      | Join {left, right, leftOn, rightOn, how, ...} =>
          lineDoc ("Join[" ^ joinHowStr how ^ "] on (" ^ String.concatWith ", " leftOn ^ ") = ("
                   ^ String.concatWith ", " rightOn ^ ")", [left, right])
      | GroupBy {input, keys, aggs, ...} =>
          lineDoc ("GroupBy([" ^ String.concatWith ", " keys ^ "], ["
                   ^ String.concatWith ", " (List.map V9Expr.showAgg aggs) ^ "])", [input])
      | Sort {input, keys, ...} =>
          lineDoc ("Sort([" ^ String.concatWith ", " (List.map (fn (k, d) => k ^ " " ^ sortDirStr d) keys) ^ "])", [input])
      | Limit {input, offset, len} =>
          lineDoc ("Limit(offset=" ^ Int.toString offset ^ ", len=" ^ Int.toString len ^ ")", [input])
      | Distinct {input, subset, ...} =>
          let val sub = case subset of NONE => "*" | SOME ks => "[" ^ String.concatWith ", " ks ^ "]"
          in lineDoc ("Distinct(" ^ sub ^ ")", [input]) end
    end

  fun explain (p : plan) : TableFmt.role Pretty.doc =
    let val optP = optimize p
    in
      Pretty.concat [
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== V9 Logical Plan ==="),
        Pretty.hardline,
        toDoc p,
        Pretty.hardline,
        Pretty.hardline,
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== V9 Optimized Physical Plan ==="),
        Pretty.hardline,
        toDoc optP
      ]
    end

  fun explainString (p : plan) : string = Pretty.render 100 (explain p)

  (* ---- Columnar Execution Engine ---- *)

  fun findCol (d : df, name : string) : column =
    case List.find (fn c => #name c = name) (#cols d) of
      SOME c => c
    | NONE => raise PlanError ("missing column: " ^ name)

  fun takeDf (d : df, idxs : int vector) : df =
    {nrows = Vector.length idxs, cols = List.map (fn c => takeCol (c, idxs)) (#cols d), rejectNaN = #rejectNaN d}

  fun scalarBool2 s =
    case s of
      V9Expr.SBool b => b
    | V9Expr.SNull => false
    | V9Expr.SInt n => n <> 0
    | V9Expr.SInt64 n => n <> (0 : Int64.int)
    | _ => raise PlanError "expected boolean scalar"

  fun scalarToReal s =
    case s of
      V9Expr.SNull => NONE
    | V9Expr.SReal r => SOME r
    | V9Expr.SInt x => SOME (Real.fromInt x)
    | V9Expr.SInt64 x => SOME (Real.fromLargeInt (Int64.toLarge x))
    | V9Expr.SBool b => SOME (if b then 1.0 else 0.0)
    | _ => NONE

  fun scalarEq (rejectNaN : bool) (a : V9Expr.scalar, b : V9Expr.scalar) : bool =
    case (a, b) of
      (V9Expr.SNull, V9Expr.SNull) => true
    | (V9Expr.SNull, _) => false
    | (_, V9Expr.SNull) => false
    | (V9Expr.SInt x, V9Expr.SInt y) => x = y
    | (V9Expr.SInt64 x, V9Expr.SInt64 y) => x = y
    | (V9Expr.SInt x, V9Expr.SInt64 y) => Int64.fromInt x = y
    | (V9Expr.SInt64 x, V9Expr.SInt y) => x = Int64.fromInt y
    | (V9Expr.SReal x, V9Expr.SReal y) =>
        if rejectNaN andalso (Real.isNan x orelse Real.isNan y) then raise OrdHash.NaNKey
        else #compare OrdHash.realTotal (x, y) = EQUAL
    | (V9Expr.SBool x, V9Expr.SBool y) => x = y
    | (V9Expr.SStr x, V9Expr.SStr y) => x = y
    | (V9Expr.SDate x, V9Expr.SDate y) => x = y
    | _ => false

  fun scalarCmpNonNull (a : V9Expr.scalar, b : V9Expr.scalar) : order option =
    case (a, b) of
      (V9Expr.SInt x, V9Expr.SInt y) => SOME (Int.compare (x, y))
    | (V9Expr.SInt64 x, V9Expr.SInt64 y) => SOME (Int64.compare (x, y))
    | (V9Expr.SReal x, V9Expr.SReal y) => if Real.isNan x orelse Real.isNan y then NONE else SOME (Real.compare (x, y))
    | (V9Expr.SInt x, V9Expr.SReal y) => if Real.isNan y then NONE else SOME (Real.compare (Real.fromInt x, y))
    | (V9Expr.SReal x, V9Expr.SInt y) => if Real.isNan x then NONE else SOME (Real.compare (x, Real.fromInt y))
    | (V9Expr.SBool x, V9Expr.SBool y) => SOME (#compare OrdHash.bool (x, y))
    | (V9Expr.SStr x, V9Expr.SStr y) => SOME (String.compare (x, y))
    | (V9Expr.SDate x, V9Expr.SDate y) => SOME (Int.compare (x, y))
    | _ => NONE

  fun scalarOfLit l =
    case l of
      V9Expr.LNull => V9Expr.SNull
    | V9Expr.LInt n => V9Expr.SInt n
    | V9Expr.LInt64 n => V9Expr.SInt64 n
    | V9Expr.LReal r => V9Expr.SReal r
    | V9Expr.LBool b => V9Expr.SBool b
    | V9Expr.LStr s => V9Expr.SStr s
    | V9Expr.LDate rd => V9Expr.SDate rd

  fun inferColTyScalar (s : V9Expr.scalar) : V9Expr.col_type option =
    case s of
      V9Expr.SNull => NONE
    | V9Expr.SInt _ => SOME V9Expr.TInt
    | V9Expr.SInt64 _ => SOME V9Expr.TInt64
    | V9Expr.SReal _ => SOME V9Expr.TReal
    | V9Expr.SBool _ => SOME V9Expr.TBool
    | V9Expr.SStr _ => SOME V9Expr.TStr
    | V9Expr.SDate _ => SOME V9Expr.TDate

  fun compileExpr (d : df) (e : V9Expr.expr) : int -> V9Expr.scalar =
    let
      val rejectNaN = #rejectNaN d
      fun comp e0 : int -> V9Expr.scalar =
        case e0 of
          V9Expr.Col s =>
            let val c = findCol (d, s)
            in fn i => getScalar (c, i) end
        | V9Expr.Lit l =>
            let val sv = scalarOfLit l
            in fn _ => sv end
        | V9Expr.Alias (a, _) => comp a
        | V9Expr.UnOp (u, a) =>
            let val fa = comp a
            in
              fn i =>
                let val va = fa i
                in
                  case u of
                    V9Expr.UIsNull => V9Expr.SBool (case va of V9Expr.SNull => true | _ => false)
                  | V9Expr.UIsNotNull => V9Expr.SBool (case va of V9Expr.SNull => false | _ => true)
                  | V9Expr.UNot => V9Expr.SBool (not (scalarBool2 va))
                  | V9Expr.UNot3 => (case va of V9Expr.SNull => V9Expr.SNull | V9Expr.SBool b => V9Expr.SBool (not b) | _ => V9Expr.SNull)
                  | V9Expr.UNeg =>
                      (case va of
                         V9Expr.SInt x => V9Expr.SInt (~x)
                       | V9Expr.SInt64 x => V9Expr.SInt64 (Int64.~ x)
                       | V9Expr.SReal r => V9Expr.SReal (~r)
                       | _ => V9Expr.SNull)
                  | V9Expr.UAbs =>
                      (case va of
                         V9Expr.SInt x => V9Expr.SInt (Int.abs x)
                       | V9Expr.SInt64 x => V9Expr.SInt64 (Int64.abs x)
                       | V9Expr.SReal r => V9Expr.SReal (Real.abs r)
                       | _ => V9Expr.SNull)
                  | V9Expr.UToLower => (case va of V9Expr.SStr s => V9Expr.SStr (String.map Char.toLower s) | _ => V9Expr.SNull)
                  | V9Expr.UToUpper => (case va of V9Expr.SStr s => V9Expr.SStr (String.map Char.toUpper s) | _ => V9Expr.SNull)
                  | V9Expr.UStrLen => (case va of V9Expr.SStr s => V9Expr.SInt (String.size s) | _ => V9Expr.SNull)
                  | V9Expr.UCast ty =>
                      (case (va, ty) of
                         (V9Expr.SNull, _) => V9Expr.SNull
                       | (V9Expr.SInt x, V9Expr.TReal) => V9Expr.SReal (Real.fromInt x)
                       | (V9Expr.SReal r, V9Expr.TInt) => V9Expr.SInt (Real.trunc r)
                       | (V9Expr.SInt x, V9Expr.TStr) => V9Expr.SStr (Int.toString x)
                       | (V9Expr.SReal r, V9Expr.TStr) => V9Expr.SStr (Real.toString r)
                       | _ => va)
                end
            end
        | V9Expr.BinOp (b, a, x) =>
            let
              val fa = comp a
              val fx = comp x
            in
              fn i =>
                let
                  val va = fa i
                  val vx = fx i
                in
                  case b of
                    V9Expr.BEqMissing => V9Expr.SBool (scalarEq rejectNaN (va, vx))
                  | V9Expr.BAnd => V9Expr.SBool (scalarBool2 va andalso scalarBool2 vx)
                  | V9Expr.BOr => V9Expr.SBool (scalarBool2 va orelse scalarBool2 vx)
                  | V9Expr.BAnd3 =>
                      (case (va, vx) of
                         (V9Expr.SBool false, _) => V9Expr.SBool false
                       | (_, V9Expr.SBool false) => V9Expr.SBool false
                       | (V9Expr.SBool true, V9Expr.SBool true) => V9Expr.SBool true
                       | _ => V9Expr.SNull)
                  | V9Expr.BOr3 =>
                      (case (va, vx) of
                         (V9Expr.SBool true, _) => V9Expr.SBool true
                       | (_, V9Expr.SBool true) => V9Expr.SBool true
                       | (V9Expr.SBool false, V9Expr.SBool false) => V9Expr.SBool false
                       | _ => V9Expr.SNull)
                  | V9Expr.BEq =>
                      (case (va, vx) of
                         (V9Expr.SNull, _) => V9Expr.SNull
                       | (_, V9Expr.SNull) => V9Expr.SNull
                       | _ => V9Expr.SBool (scalarEq rejectNaN (va, vx)))
                  | V9Expr.BEq3 =>
                      (case (va, vx) of
                         (V9Expr.SNull, _) => V9Expr.SNull
                       | (_, V9Expr.SNull) => V9Expr.SNull
                       | _ => V9Expr.SBool (scalarEq rejectNaN (va, vx)))
                  | V9Expr.BNeq =>
                      (case (va, vx) of
                         (V9Expr.SNull, _) => V9Expr.SNull
                       | (_, V9Expr.SNull) => V9Expr.SNull
                       | _ => V9Expr.SBool (not (scalarEq rejectNaN (va, vx))))
                  | V9Expr.BNeq3 =>
                      (case (va, vx) of
                         (V9Expr.SNull, _) => V9Expr.SNull
                       | (_, V9Expr.SNull) => V9Expr.SNull
                       | _ => V9Expr.SBool (not (scalarEq rejectNaN (va, vx))))
                  | V9Expr.BGt => (case scalarCmpNonNull (va, vx) of SOME GREATER => V9Expr.SBool true | SOME _ => V9Expr.SBool false | NONE => V9Expr.SNull)
                  | V9Expr.BLt => (case scalarCmpNonNull (va, vx) of SOME LESS => V9Expr.SBool true | SOME _ => V9Expr.SBool false | NONE => V9Expr.SNull)
                  | V9Expr.BGe => (case scalarCmpNonNull (va, vx) of SOME LESS => V9Expr.SBool false | SOME _ => V9Expr.SBool true | NONE => V9Expr.SNull)
                  | V9Expr.BLe => (case scalarCmpNonNull (va, vx) of SOME GREATER => V9Expr.SBool false | SOME _ => V9Expr.SBool true | NONE => V9Expr.SNull)
                  | V9Expr.BAdd =>
                      (case (va, vx) of
                         (V9Expr.SInt p, V9Expr.SInt q) => V9Expr.SInt (p + q)
                       | (V9Expr.SInt64 p, V9Expr.SInt64 q) => V9Expr.SInt64 (Int64.+ (p, q))
                       | _ => case (scalarToReal va, scalarToReal vx) of (SOME p, SOME q) => V9Expr.SReal (p + q) | _ => V9Expr.SNull)
                  | V9Expr.BSub =>
                      (case (va, vx) of
                         (V9Expr.SInt p, V9Expr.SInt q) => V9Expr.SInt (p - q)
                       | (V9Expr.SInt64 p, V9Expr.SInt64 q) => V9Expr.SInt64 (Int64.- (p, q))
                       | _ => case (scalarToReal va, scalarToReal vx) of (SOME p, SOME q) => V9Expr.SReal (p - q) | _ => V9Expr.SNull)
                  | V9Expr.BMul =>
                      (case (va, vx) of
                         (V9Expr.SInt p, V9Expr.SInt q) => V9Expr.SInt (p * q)
                       | (V9Expr.SInt64 p, V9Expr.SInt64 q) => V9Expr.SInt64 (Int64.* (p, q))
                       | _ => case (scalarToReal va, scalarToReal vx) of (SOME p, SOME q) => V9Expr.SReal (p * q) | _ => V9Expr.SNull)
                  | V9Expr.BDiv =>
                      (case (scalarToReal va, scalarToReal vx) of
                         (SOME p, SOME q) => if Real.== (q, 0.0) then V9Expr.SNull else V9Expr.SReal (p / q)
                       | _ => V9Expr.SNull)
                  | V9Expr.BMod =>
                      (case (va, vx) of
                         (V9Expr.SInt p, V9Expr.SInt q) => if q = 0 then V9Expr.SNull else V9Expr.SInt (p mod q)
                       | _ => V9Expr.SNull)
                  | V9Expr.BStrConcat =>
                      (case (va, vx) of (V9Expr.SStr p, V9Expr.SStr q) => V9Expr.SStr (p ^ q) | _ => V9Expr.SNull)
                  | V9Expr.BStrContains =>
                      (case (va, vx) of (V9Expr.SStr p, V9Expr.SStr q) => V9Expr.SBool (String.isSubstring q p) | _ => V9Expr.SNull)
                end
            end
        | V9Expr.FillNull (a, dflt) =>
            let val fa = comp a val fd = comp dflt
            in fn i => case fa i of V9Expr.SNull => fd i | v => v end
        | V9Expr.Coalesce es =>
            let val fs = List.map comp es
            in
              fn i =>
                let
                  fun go [] = V9Expr.SNull
                    | go (f :: rest) = case f i of V9Expr.SNull => go rest | v => v
                in go fs end
            end
        | V9Expr.IfElse (c, t, f) =>
            let val fc = comp c val ft = comp t val ff = comp f
            in fn i => if scalarBool2 (fc i) then ft i else ff i end
        | V9Expr.IsIn (a, ls) =>
            let
              val fa = comp a
              val sls = List.map scalarOfLit ls
            in
              fn i =>
                let val v = fa i
                in V9Expr.SBool (List.exists (fn sv => scalarEq rejectNaN (v, sv)) sls) end
            end
        | V9Expr.Between (a, lo, hi) =>
            let val fa = comp a val flo = comp lo val fhi = comp hi
            in
              fn i =>
                let val v = fa i val vlo = flo i val vhi = fhi i
                in
                  case (scalarCmpNonNull (v, vlo), scalarCmpNonNull (v, vhi)) of
                    (SOME LESS, _) => V9Expr.SBool false
                  | (_, SOME GREATER) => V9Expr.SBool false
                  | (SOME _, SOME _) => V9Expr.SBool true
                  | _ => V9Expr.SNull
                end
            end
        | V9Expr.Udf {fnVal, args, ...} =>
            let val fargs = List.map comp args
            in fn i => fnVal (List.map (fn f => f i) fargs) end
    in
      comp e
    end

  fun evalExpr (d : df) (e : V9Expr.expr) : column =
    let
      val n = #nrows d
      val outName = V9Expr.inferOutName e
    in
      case e of
        V9Expr.Col s => findCol (d, s)
      | V9Expr.Alias (a, name) =>
          let val c = evalExpr d a
          in {name = name, data = #data c, validity = #validity c} end
      | _ =>
          let
            val f = compileExpr d e
            val env = List.map (fn c => (#name c, SOME (colTypeOf (#data c)))) (#cols d)
            val xs = List.tabulate (n, f)
            val ty =
              case inferExprType env e of
                SOME t => t
              | NONE =>
                  (case List.foldl (fn (x, acc) => case acc of SOME _ => acc | NONE => inferColTyScalar x) NONE xs of
                     SOME t => t
                   | NONE => V9Expr.TStr)
          in
            fromScalars (outName, ty, xs)
          end
    end

  (* ---- Streaming SQLite Reader (O(1) intermediate row overhead) ---- *)

  fun execSqliteScan (sq : sqlite_scan) : df =
    let
      val (sql, outSchema) = buildSqliteSql sq
    in
      Sqlite.withStmt (#db sq, sql) (fn st =>
        let
          val ncols = Sqlite.columnCount st
          val colNames = List.tabulate (ncols, fn i => Sqlite.columnName (st, i))
          fun resolveHint (ci, colName) =
            case List.find (fn (n, _) => n = colName) outSchema of
              SOME (_, SOME ty) => ty
            | _ =>
                if ci < List.length outSchema then
                  case #2 (List.nth (outSchema, ci)) of SOME ty => ty | NONE => V9Expr.TStr
                else V9Expr.TStr
          (* Stream into dynamic scalar buffers or typed DynArrays *)
          datatype col_buf =
              BufInt of int DynArray.t * bool DynArray.t * bool ref
            | BufReal of real DynArray.t * bool DynArray.t * bool ref
            | BufStr of string DynArray.t * bool DynArray.t * bool ref
            | BufDyn of SqliteValue.value DynArray.t
          val bufs =
            Vector.tabulate (ncols, fn ci =>
              let
                val cname = List.nth (colNames, ci)
                val hintOpt =
                  case List.find (fn (n, _) => n = cname) outSchema of
                    SOME (_, opt) => opt
                  | NONE => NONE
              in
                case hintOpt of
                  SOME V9Expr.TInt => BufInt (DynArray.new (32, 0), DynArray.new (32, true), ref false)
                | SOME V9Expr.TDate => BufInt (DynArray.new (32, 0), DynArray.new (32, true), ref false)
                | SOME V9Expr.TBool => BufInt (DynArray.new (32, 0), DynArray.new (32, true), ref false)
                | SOME V9Expr.TReal => BufReal (DynArray.new (32, 0.0), DynArray.new (32, true), ref false)
                | SOME V9Expr.TStr => BufStr (DynArray.new (32, ""), DynArray.new (32, true), ref false)
                | _ => BufDyn (DynArray.new (32, SqliteValue.Null))
              end)
          val nrowsRef = ref 0
          fun pushRow (row : Sqlite.row) : unit =
            let
              fun goCol ci =
                if ci >= ncols then ()
                else
                  let
                    val v = Sqlite.colValue (row, ci)
                    val () =
                      case Vector.sub (bufs, ci) of
                        BufInt (da, va, hasNull) =>
                          (case v of
                             SqliteValue.Null => (hasNull := true; DynArray.push (da, 0); DynArray.push (va, false))
                           | SqliteValue.Int k => (DynArray.push (da, Int64.toInt k); DynArray.push (va, true))
                           | SqliteValue.Real x => (DynArray.push (da, Real.trunc x); DynArray.push (va, true))
                           | _ => (DynArray.push (da, 0); DynArray.push (va, true)))
                      | BufReal (da, va, hasNull) =>
                          (case v of
                             SqliteValue.Null => (hasNull := true; DynArray.push (da, 0.0); DynArray.push (va, false))
                           | SqliteValue.Real x => (DynArray.push (da, x); DynArray.push (va, true))
                           | SqliteValue.Int k => (DynArray.push (da, Real.fromLargeInt (Int64.toLarge k)); DynArray.push (va, true))
                           | _ => (DynArray.push (da, 0.0); DynArray.push (va, true)))
                      | BufStr (da, va, hasNull) =>
                          (case v of
                             SqliteValue.Null => (hasNull := true; DynArray.push (da, ""); DynArray.push (va, false))
                           | SqliteValue.Text s => (DynArray.push (da, s); DynArray.push (va, true))
                           | SqliteValue.Int k => (DynArray.push (da, Int64.toString k); DynArray.push (va, true))
                           | SqliteValue.Real x => (DynArray.push (da, Real.toString x); DynArray.push (va, true))
                           | _ => (DynArray.push (da, ""); DynArray.push (va, true)))
                      | BufDyn da => DynArray.push (da, v)
                  in
                    goCol (ci + 1)
                  end
            in
              goCol 0;
              nrowsRef := !nrowsRef + 1
            end
          fun stepLoop () =
            let
              val rowOpt =
                case #tracker sq of
                  SOME cnt => SqliteBridge.stepCounted cnt st
                | NONE => Sqlite.step st
            in
              case rowOpt of
                NONE => ()
              | SOME row => (pushRow row; stepLoop ())
            end
          val () = stepLoop ()
          val nrows = !nrowsRef
          fun finalizeCol (ci, colName) : column =
            let
              val hintOpt =
                case List.find (fn (n, _) => n = colName) outSchema of
                  SOME (_, opt) => opt
                | NONE => NONE
            in
              case Vector.sub (bufs, ci) of
                BufInt (da, va, hasNull) =>
                  let
                    val valOpt = if !hasNull then SOME (packBits (nrows, fn i => DynArray.sub (va, i))) else NONE
                    val data =
                      case hintOpt of
                        SOME V9Expr.TBool => BoolBits {len = nrows, bits = packBits (nrows, fn i => DynArray.sub (da, i) <> 0)}
                      | SOME V9Expr.TDate => DateVec (DynArray.toVector da)
                      | _ => IntVec (DynArray.toVector da)
                  in
                    {name = colName, data = data, validity = valOpt}
                  end
              | BufReal (da, va, hasNull) =>
                  let
                    val valOpt = if !hasNull then SOME (packBits (nrows, fn i => DynArray.sub (va, i))) else NONE
                    val data = RealVec (RealVector.tabulate (nrows, fn i => DynArray.sub (da, i)))
                  in
                    {name = colName, data = data, validity = valOpt}
                  end
              | BufStr (da, va, hasNull) =>
                  let
                    val valOpt = if !hasNull then SOME (packBits (nrows, fn i => DynArray.sub (va, i))) else NONE
                  in
                    {name = colName, data = StrVec (DynArray.toVector da), validity = valOpt}
                  end
              | BufDyn da =>
                  let
                    val ty =
                      let
                        fun scan i =
                          if i >= nrows then resolveHint (ci, colName)
                          else
                            case DynArray.sub (da, i) of
                              SqliteValue.Null => scan (i + 1)
                            | SqliteValue.Int _ => V9Expr.TInt
                            | SqliteValue.Real _ => V9Expr.TReal
                            | SqliteValue.Text _ => V9Expr.TStr
                            | SqliteValue.Blob _ => V9Expr.TStr
                      in scan 0 end
                    val xs = List.tabulate (nrows, fn i =>
                      case DynArray.sub (da, i) of
                        SqliteValue.Null => V9Expr.SNull
                      | SqliteValue.Int k =>
                          (case ty of
                             V9Expr.TReal => V9Expr.SReal (Real.fromLargeInt (Int64.toLarge k))
                           | V9Expr.TBool => V9Expr.SBool (k <> (0 : Int64.int))
                           | V9Expr.TDate => V9Expr.SDate (Int64.toInt k)
                           | _ => V9Expr.SInt (Int64.toInt k))
                      | SqliteValue.Real x => V9Expr.SReal x
                      | SqliteValue.Text s => V9Expr.SStr s
                      | SqliteValue.Blob b => V9Expr.SStr (Byte.bytesToString b))
                  in
                    fromScalars (colName, ty, xs)
                  end
            end
          val cols = List.tabulate (ncols, fn ci => finalizeCol (ci, List.nth (colNames, ci)))
        in
          {nrows = nrows, cols = cols, rejectNaN = #rejectNaN sq}
        end)
    end

  fun hashMulti (rejectNaN : bool) (cols : column vector, i : int) : word =
    let
      val m = Vector.length cols
      fun go (j, acc) =
        if j >= m then acc
        else go (j + 1, Word.xorb (acc * 0w16777619, hashAt rejectNaN (Vector.sub (cols, j), i)))
    in
      go (0, 0w2166136261)
    end

  fun compareMulti (rejectNaN : bool) (colsA : column vector, ia : int, colsB : column vector, ib : int) : order =
    let
      val m = Vector.length colsA
      fun go j =
        if j >= m then EQUAL
        else
          case compareAt rejectNaN (Vector.sub (colsA, j), ia, Vector.sub (colsB, j), ib) of
            EQUAL => go (j + 1)
          | ord => ord
    in
      go 0
    end

  fun exec (p : plan) : df =
    case p of
      Scan (src, keepOpt) =>
        let
          val keptCols =
            case keepOpt of
              NONE => #columns src
            | SOME ks => List.filter (fn c => memStr (#name c, ks)) (#columns src)
          val () =
            case #onReadCol src of
              NONE => ()
            | SOME cb => List.app (fn c => cb (#name c)) keptCols
        in
          {nrows = #nrows src, cols = keptCols, rejectNaN = #rejectNaN src}
        end
    | SqliteScan sq => execSqliteScan sq
    | Filter (inp, pred) =>
        let
          val df0 = exec inp
          val n = #nrows df0
          val evalP = compileExpr df0 pred
          val arr : int DynArray.t = DynArray.new (Int.max (8, n div 4), 0)
          fun go i =
            if i >= n then ()
            else
              (if scalarBool2 (evalP i) then DynArray.push (arr, i) else ();
               go (i + 1))
          val () = go 0
        in
          takeDf (df0, DynArray.toVector arr)
        end
    | Project (inp, projs) =>
        let
          val df0 = exec inp
          val cols' = List.map (fn (outN, e) =>
            let val c = evalExpr df0 e
            in {name = outN, data = #data c, validity = #validity c} end) projs
        in
          {nrows = #nrows df0, cols = cols', rejectNaN = #rejectNaN df0}
        end
    | WithCols (inp, defs) =>
        let
          val df0 = exec inp
          fun addOne ((n, e), cur) =
            let
              val c0 = evalExpr cur e
              val c = {name = n, data = #data c0, validity = #validity c0}
              fun repl [] = [c]
                | repl (x :: xs) = if #name x = n then c :: xs else x :: repl xs
            in
              {nrows = #nrows cur, cols = repl (#cols cur), rejectNaN = #rejectNaN cur}
            end
        in
          List.foldl addOne df0 defs
        end
    | Join {left, right, leftOn, rightOn, how, suffix, ...} =>
        let
          val dl = exec left
          val dr = exec right
          val nl = #nrows dl
          val nr = #nrows dr
          val rej = #rejectNaN dl orelse #rejectNaN dr
          val lKeyCols = Vector.fromList (List.map (fn k => findCol (dl, k)) leftOn)
          val rKeyCols = Vector.fromList (List.map (fn k => findCol (dr, k)) rightOn)
          val cap = V9Oltp.nextPow2 (Int.max (16, nr * 2))
          val mask = Word.fromInt (cap - 1)
          val head = Array.array (cap, ~1)
          val next = Array.array (nr, ~1)
          fun rowHasNullKey (cols : column vector, i : int) : bool =
            let
              val m = Vector.length cols
              fun check k =
                if k >= m then false
                else if not (isValid (#validity (Vector.sub (cols, k)), i)) then true
                else check (k + 1)
            in
              check 0
            end
          val () =
            let
              fun fill j =
                if j < 0 then ()
                else if rowHasNullKey (rKeyCols, j) then fill (j - 1)
                else
                  let val slot = Word.toInt (Word.andb (hashMulti rej (rKeyCols, j), mask))
                  in
                    Array.update (next, j, Array.sub (head, slot));
                    Array.update (head, slot, j);
                    fill (j - 1)
                  end
            in
              fill (nr - 1)
            end
          val lIdx = DynArray.new (Int.max (16, nl), ~1)
          val rIdx = DynArray.new (Int.max (16, nl), ~1)
          val matchedR = Array.array (nr, false)
          fun probeL i =
            if i >= nl then ()
            else if how = Cross then
              let
                fun goC j =
                  if j >= nr then ()
                  else (DynArray.push (lIdx, i); DynArray.push (rIdx, j); goC (j + 1))
              in
                goC 0; probeL (i + 1)
              end
            else if rowHasNullKey (lKeyCols, i) then
              ((if how = Left orelse how = Full orelse how = Anti then
                  (DynArray.push (lIdx, i); DynArray.push (rIdx, ~1))
                else ());
               probeL (i + 1))
            else
              let
                val slot = Word.toInt (Word.andb (hashMulti rej (lKeyCols, i), mask))
                fun walk (j, hit) =
                  if j < 0 then
                    (if (not hit) andalso (how = Left orelse how = Full orelse how = Anti) then
                       (DynArray.push (lIdx, i); DynArray.push (rIdx, ~1))
                     else ())
                  else if compareMulti rej (lKeyCols, i, rKeyCols, j) = EQUAL then
                    (Array.update (matchedR, j, true);
                     case how of
                       Semi => (DynArray.push (lIdx, i); DynArray.push (rIdx, ~1))
                     | Anti => ()
                     | _ => (DynArray.push (lIdx, i); DynArray.push (rIdx, j); walk (Array.sub (next, j), true)))
                  else walk (Array.sub (next, j), hit)
              in
                walk (Array.sub (head, slot), false);
                probeL (i + 1)
              end
          val () = probeL 0
          val () =
            if how = Right orelse how = Full then
              let
                fun addUnmatchedR j =
                  if j >= nr then ()
                  else
                    (if Array.sub (matchedR, j) then ()
                     else (DynArray.push (lIdx, ~1); DynArray.push (rIdx, j));
                     addUnmatchedR (j + 1))
              in
                addUnmatchedR 0
              end
            else ()
          val lVec = DynArray.toVector lIdx
          val rVec = DynArray.toVector rIdx
          val nOut = Vector.length lVec
          val leftNames = List.map #name (#cols dl)
          fun takeOptCol (c : column, idxs : int vector) : column =
            let
              val xs = List.tabulate (nOut, fn k =>
                let val j = Vector.sub (idxs, k)
                in if j < 0 then V9Expr.SNull else getScalar (c, j) end)
            in
              fromScalars (#name c, colTypeOf (#data c), xs)
            end
          fun takeCoalescedCol (lc : column, rcOpt : column option) : column =
            let
              val xs = List.tabulate (nOut, fn k =>
                let val li = Vector.sub (lVec, k)
                in
                  if li >= 0 then getScalar (lc, li)
                  else
                    case rcOpt of
                      NONE => V9Expr.SNull
                    | SOME rc =>
                        let val ri = Vector.sub (rVec, k)
                        in if ri >= 0 then getScalar (rc, ri) else V9Expr.SNull end
                end)
            in
              fromScalars (#name lc, colTypeOf (#data lc), xs)
            end
          val keyPairs =
            let
              fun zipDrop ([], _) = []
                | zipDrop (_, []) = []
                | zipDrop (lk :: lks, rk :: rks) = (lk, rk) :: zipDrop (lks, rks)
            in
              zipDrop (leftOn, rightOn)
            end
          fun droppedRightKeyFor (ln : string) : column option =
            if not (how = Inner orelse how = Left orelse how = Right) then NONE
            else
              case List.find (fn (lk, rk) =>
                     lk = ln andalso memStr (rk, rightOn) andalso memStr (rk, leftNames)) keyPairs of
                NONE => NONE
              | SOME (_, rk) => SOME (findCol (dr, rk))
          val lColsOut =
            if how = Right orelse how = Full then
              List.map (fn c => takeCoalescedCol (c, droppedRightKeyFor (#name c))) (#cols dl)
            else List.map (fn c => takeCol (c, lVec)) (#cols dl)
          val rColsOut =
            case how of
              Semi => []
            | Anti => []
            | _ =>
                List.mapPartial (fn rc =>
                  let val rn = #name rc
                  in
                    if (how = Inner orelse how = Left orelse how = Right) andalso
                       memStr (rn, rightOn) andalso memStr (rn, leftNames) then NONE
                    else
                      let
                        val outN = if memStr (rn, leftNames) then rn ^ suffix else rn
                        val c = if how = Left orelse how = Full then takeOptCol (rc, rVec) else takeCol (rc, rVec)
                      in
                        SOME {name = outN, data = #data c, validity = #validity c}
                      end
                  end) (#cols dr)
        in
          {nrows = nOut, cols = lColsOut @ rColsOut, rejectNaN = rej}
        end
    | GroupBy {input, keys, aggs, ...} =>
        let
          val df0 = exec input
          val n = #nrows df0
          val rej = #rejectNaN df0
          val kCols = Vector.fromList (List.map (fn k => findCol (df0, k)) keys)
          val cap = V9Oltp.nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val slotHead = Array.array (cap, ~1)
          val rowNext = Array.array (n, ~1)
          val repRow = DynArray.new (Int.max (8, Int.min (n, 1024)), 0)
          val grpHead = DynArray.new (Int.max (8, Int.min (n, 1024)), 0)
          val grpNext = DynArray.new (Int.max (8, Int.min (n, 1024)), ~1)
          fun findGrp (g, i) =
            if g < 0 then ~1
            else if compareMulti rej (kCols, DynArray.sub (repRow, g), kCols, i) = EQUAL then g
            else findGrp (DynArray.sub (grpNext, g), i)
          fun go i =
            if i >= n then ()
            else
              let
                val slot = Word.toInt (Word.andb (hashMulti rej (kCols, i), mask))
                val g = findGrp (Array.sub (slotHead, slot), i)
              in
                if g >= 0 then
                  (Array.update (rowNext, i, DynArray.sub (grpHead, g));
                   DynArray.update (grpHead, g, i))
                else
                  let val newG = DynArray.length repRow
                  in
                    DynArray.push (repRow, i);
                    DynArray.push (grpHead, i);
                    DynArray.push (grpNext, Array.sub (slotHead, slot));
                    Array.update (slotHead, slot, newG)
                  end;
                go (i + 1)
              end
          val () = go 0
          val globalEmpty = n = 0 andalso List.null keys
          val nGrps = if globalEmpty then 1 else DynArray.length repRow
          fun groupIdxs g =
            let
              fun collect (j, acc) =
                if j < 0 then acc else collect (Array.sub (rowNext, j), j :: acc)
            in
              collect (DynArray.sub (grpHead, g), [])
            end
          val groups = if globalEmpty then [[]] else List.tabulate (nGrps, groupIdxs)
          val repVec = DynArray.toVector repRow
          val keyColsOut =
            if List.null keys then []
            else List.map (fn k => takeCol (findCol (df0, k), repVec)) keys
          fun varOfReals (rs : real list) : V9Expr.scalar =
            let val m = List.length rs
            in
              if m < 2 then V9Expr.SNull
              else
                let
                  val mu = List.foldl Real.+ 0.0 rs / Real.fromInt m
                  val ss = List.foldl (fn (x, acc) => let val d = x - mu in acc + d * d end) 0.0 rs
                in
                  V9Expr.SReal (ss / Real.fromInt (m - 1))
                end
            end
          fun minMaxGroup (isMin : bool) (c : column) (idxs : int list) : V9Expr.scalar =
            List.foldl (fn (i, best) =>
              let val cur = getScalar (c, i)
              in
                case (cur, best) of
                  (V9Expr.SNull, _) => best
                | (_, V9Expr.SNull) => cur
                | _ =>
                    case (isMin, scalarCmpNonNull (cur, best)) of
                      (true, SOME LESS) => cur
                    | (false, SOME GREATER) => cur
                    | _ => best
              end) V9Expr.SNull idxs
          fun evalAggSpec ({outName, aggOp} : V9Expr.agg_spec) : column =
            case aggOp of
              V9Expr.AggCountAll =>
                {name = outName, data = IntVec (Vector.fromList (List.map List.length groups)), validity = NONE}
            | V9Expr.AggSum e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (fn idxs =>
                    let
                      val rs = List.mapPartial (fn i => scalarToReal (getScalar (c, i))) idxs
                    in
                      case rs of [] => V9Expr.SNull | _ => V9Expr.SReal (List.foldl Real.+ 0.0 rs)
                    end) groups
                in
                  fromScalars (outName, V9Expr.TReal, xs)
                end
            | V9Expr.AggMean e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (fn idxs =>
                    let val rs = List.mapPartial (fn i => scalarToReal (getScalar (c, i))) idxs
                    in case rs of [] => V9Expr.SNull | _ => V9Expr.SReal (List.foldl Real.+ 0.0 rs / Real.fromInt (List.length rs)) end) groups
                in
                  fromScalars (outName, V9Expr.TReal, xs)
                end
            | V9Expr.AggVar e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (fn idxs =>
                    varOfReals (List.mapPartial (fn i => scalarToReal (getScalar (c, i))) idxs)) groups
                in
                  fromScalars (outName, V9Expr.TReal, xs)
                end
            | V9Expr.AggStd e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (fn idxs =>
                    case varOfReals (List.mapPartial (fn i => scalarToReal (getScalar (c, i))) idxs) of
                      V9Expr.SReal v => V9Expr.SReal (Math.sqrt v)
                    | _ => V9Expr.SNull) groups
                in
                  fromScalars (outName, V9Expr.TReal, xs)
                end
            | V9Expr.AggNUnique e =>
                let
                  val c = evalExpr df0 e
                  val cnts = List.map (fn idxs =>
                    let
                      val nonNull = List.filter (fn i => isValid (#validity c, i)) idxs
                    in
                      case nonNull of
                        [] => 0
                      | _ =>
                          let
                            val sorted = ListSort.sort (fn (a, b) => compareAt rej (c, a, c, b)) nonNull
                            fun countUniq (_, []) = 0
                              | countUniq (NONE, x :: xs) = 1 + countUniq (SOME x, xs)
                              | countUniq (SOME prev, x :: xs) =
                                  if compareAt rej (c, prev, c, x) = EQUAL then countUniq (SOME prev, xs)
                                  else 1 + countUniq (SOME x, xs)
                          in
                            countUniq (NONE, sorted)
                          end
                    end) groups
                in
                  {name = outName, data = IntVec (Vector.fromList cnts), validity = NONE}
                end
            | V9Expr.AggCountNonNull e =>
                let
                  val c = evalExpr df0 e
                  val cnts = List.map (fn idxs =>
                    List.foldl (fn (i, a) => if isValid (#validity c, i) then a + 1 else a) 0 idxs) groups
                in
                  {name = outName, data = IntVec (Vector.fromList cnts), validity = NONE}
                end
            | V9Expr.AggCountNull e =>
                let
                  val c = evalExpr df0 e
                  val cnts = List.map (fn idxs =>
                    List.foldl (fn (i, a) => if isValid (#validity c, i) then a else a + 1) 0 idxs) groups
                in
                  {name = outName, data = IntVec (Vector.fromList cnts), validity = NONE}
                end
            | V9Expr.AggMin e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (minMaxGroup true c) groups
                in
                  fromScalars (outName, colTypeOf (#data c), xs)
                end
            | V9Expr.AggMax e =>
                let
                  val c = evalExpr df0 e
                  val xs = List.map (minMaxGroup false c) groups
                in
                  fromScalars (outName, colTypeOf (#data c), xs)
                end
          val aggColsOut = List.map evalAggSpec aggs
        in
          {nrows = nGrps, cols = keyColsOut @ aggColsOut, rejectNaN = rej}
        end
    | Sort {input, keys, ...} =>
        let
          val df0 = exec input
          val n = #nrows df0
          val rej = #rejectNaN df0
          val sCols = List.map (fn (k, dir) => (findCol (df0, k), dir)) keys
          val arr = Array.tabulate (n, fn i => i)
          fun cmpRow (i, j) =
            let
              fun go [] = Int.compare (i, j)
                | go ((c, dir) :: rest) =
                    case compareAt rej (c, i, c, j) of
                      EQUAL => go rest
                    | ord => (case dir of Asc => ord | Desc => (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL))
            in
              go sCols
            end
          val () = ArraySort.sort cmpRow arr
        in
          takeDf (df0, Array.vector arr)
        end
    | Limit {input, offset, len} =>
        let
          val df0 = exec input
          val n = #nrows df0
          val s0 = Int.max (0, Int.min (offset, n))
          val l0 = Int.max (0, Int.min (len, n - s0))
        in
          takeDf (df0, Vector.tabulate (l0, fn i => s0 + i))
        end
    | Distinct {input, subset, ...} =>
        let
          val df0 = exec input
          val n = #nrows df0
          val rej = #rejectNaN df0
          val keyCols = Vector.fromList (case subset of NONE => #cols df0 | SOME ks => List.map (fn k => findCol (df0, k)) ks)
          val cap = V9Oltp.nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val head = Array.array (cap, ~1)
          val next = Array.array (n, ~1)
          val out = DynArray.new (n, 0)
          fun go i =
            if i >= n then ()
            else
              let
                val slot = Word.toInt (Word.andb (hashMulti rej (keyCols, i), mask))
                fun dup j =
                  if j < 0 then false
                  else if compareMulti rej (keyCols, j, keyCols, i) = EQUAL then true
                  else dup (Array.sub (next, j))
              in
                if dup (Array.sub (head, slot)) then ()
                else (Array.update (next, i, Array.sub (head, slot)); Array.update (head, slot, i); DynArray.push (out, i));
                go (i + 1)
              end
          val () = go 0
        in
          takeDf (df0, DynArray.toVector out)
        end

  fun collect (p : plan) : df = exec (optimize p)
  fun collectUnoptimized (p : plan) : df = exec p

  (* ---- Row View & V9Rel / --experimental-records Interop ---- *)

  type row_view = {
    df : df,
    row : int
  }

  fun rowScalar (rv : row_view, colName : string) : V9Expr.scalar =
    getScalar (findCol (#df rv, colName), #row rv)

  fun rowInt (rv : row_view, colName : string) : int =
    case rowScalar (rv, colName) of
      V9Expr.SInt n => n
    | V9Expr.SInt64 n => Int64.toInt n
    | V9Expr.SReal r => Real.trunc r
    | _ => raise PlanError ("rowInt: expected int in column " ^ colName)

  fun rowIntOpt (rv : row_view, colName : string) : int option =
    case rowScalar (rv, colName) of
      V9Expr.SNull => NONE
    | V9Expr.SInt n => SOME n
    | V9Expr.SInt64 n => SOME (Int64.toInt n)
    | _ => NONE

  fun rowReal (rv : row_view, colName : string) : real =
    case rowScalar (rv, colName) of
      V9Expr.SReal r => r
    | V9Expr.SInt n => Real.fromInt n
    | V9Expr.SInt64 n => Real.fromLargeInt (Int64.toLarge n)
    | _ => raise PlanError ("rowReal: expected real in column " ^ colName)

  fun rowRealOpt (rv : row_view, colName : string) : real option =
    case rowScalar (rv, colName) of
      V9Expr.SNull => NONE
    | V9Expr.SReal r => SOME r
    | V9Expr.SInt n => SOME (Real.fromInt n)
    | _ => NONE

  fun rowStr (rv : row_view, colName : string) : string =
    case rowScalar (rv, colName) of
      V9Expr.SStr s => s
    | _ => raise PlanError ("rowStr: expected string in column " ^ colName)

  fun rowStrOpt (rv : row_view, colName : string) : string option =
    case rowScalar (rv, colName) of
      V9Expr.SNull => NONE
    | V9Expr.SStr s => SOME s
    | _ => NONE

  fun rowBool (rv : row_view, colName : string) : bool =
    case rowScalar (rv, colName) of
      V9Expr.SBool b => b
    | V9Expr.SInt n => n <> 0
    | _ => raise PlanError ("rowBool: expected bool in column " ^ colName)

  fun dfToList (decode : row_view -> 'r) (d : df) : 'r list =
    List.tabulate (#nrows d, fn i => decode {df = d, row = i})

  fun toList (decode : row_view -> 'r) (p : plan) : 'r list =
    dfToList decode (collect p)

  fun toRel {spec : 'r V9Rel.spec, decode : row_view -> 'r} (p : plan) : 'r V9Rel.rel =
    V9Rel.fromList spec (toList decode p)

  fun toOrdered {spec : 'r V9Rel.spec, decode : row_view -> 'r} (p : plan) : 'r V9Rel.ordered =
    V9Rel.orderedFromList spec (toList decode p)

  fun fromRel (rel : 'r V9Rel.rel) : plan =
    let
      val sp = V9Rel.specOf rel
      val rows = V9Rel.toList rel
      val cols =
        List.map (fn cd : 'r V9Rel.col_desc =>
          let
            val cname = #name cd
            val cty =
              case #ty cd of
                "int" => V9Expr.TInt
              | "int64" => V9Expr.TInt64
              | "real" => V9Expr.TReal
              | "bool" => V9Expr.TBool
              | "date" => V9Expr.TDate
              | _ => V9Expr.TStr
            val scalars = List.map (fn r =>
              case #toCell cd r of
                ParityHarness.CNull => V9Expr.SNull
              | ParityHarness.CInt k =>
                  if cty = V9Expr.TInt64 then V9Expr.SInt64 (Int64.fromLarge k)
                  else V9Expr.SInt (IntInf.toInt k)
              | ParityHarness.CReal x => V9Expr.SReal x
              | ParityHarness.CBool b => V9Expr.SBool b
              | ParityHarness.CStr s => V9Expr.SStr s
              | ParityHarness.CDate rd => V9Expr.SDate rd) rows
          in
            fromScalars (cname, cty, scalars)
          end) (#columns sp)
    in
      scanColumns {id = getOpt (#name sp, "rel"), cols = cols, onReadCol = NONE}
    end
end
