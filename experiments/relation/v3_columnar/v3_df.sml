(* V3: Closed-Universe Columnar Ordered-Bag DataFrame + Lazy Optimizer. *)
structure V3 : V3_DF =
struct
  structure Col = V3Col
  structure E = V3Expr.E
  structure A = V3Expr.A

  type df = V3Exec.df
  type plan = V3Plan.plan
  type column = V3Col.column
  type expr = V3Expr.expr
  type agg = V3Expr.agg_spec
  type window_spec = V3Plan.window_spec

  datatype join_how = datatype V3Plan.join_how
  datatype sort_dir = datatype V3Plan.sort_dir
  datatype asof_dir = datatype V3Plan.asof_dir
  datatype window_op = datatype V3Plan.window_op
  datatype fill_strategy = datatype V3Exec.fill_strategy

  val empty : df = {nrows = 0, cols = [], rejectNaN = false}

  fun fromColumns (cols : column list) : df =
    case cols of
      [] => empty
    | c0 :: _ => V3Exec.makeDf (V3Col.length c0, cols, false)

  fun fromRows {schema : (string * V3Col.col_type) list, rows : V3Col.scalar list list} : df =
    let
      val nrows = List.length rows
      val rowArr = Array.fromList (List.map Array.fromList rows)
      val cols =
        List.tabulate (List.length schema, fn ci =>
          let
            val (name, ty) = List.nth (schema, ci)
            val xs = List.tabulate (nrows, fn r => Array.sub (Array.sub (rowArr, r), ci))
          in
            if nrows = 0 then V3Col.emptyOf (name, ty)
            else V3Col.fromScalars (name, ty, xs)
          end)
    in
      V3Exec.makeDf (nrows, cols, false)
    end

  fun withRejectNaN (flag : bool) (d : df) : df =
    {nrows = #nrows d, cols = #cols d, rejectNaN = flag}

  fun nrows (d : df) : int = #nrows d
  fun ncols (d : df) : int = List.length (#cols d)
  fun isEmpty (d : df) : bool = #nrows d = 0
  fun colNames (d : df) : string list = V3Exec.colNames d
  fun schema (d : df) : (string * V3Col.col_type) list = V3Exec.schema d
  fun column (d : df, name : string) : column = V3Exec.findCol (d, name)
  fun cell (d : df, row : int, name : string) : V3Col.scalar =
    V3Col.getScalar (V3Exec.findCol (d, name), row)

  fun slice (off : int, len : int) (d : df) : df =
    let
      val n = #nrows d
      val o0 = Int.max (0, Int.min (n, off))
      val actual = Int.max (0, Int.min (len, n - o0))
    in
      {
        nrows = actual,
        cols = List.map (fn c => V3Col.slice (c, o0, actual)) (#cols d),
        rejectNaN = #rejectNaN d
      }
    end

  fun head (k : int) (d : df) : df = slice (0, k) d
  fun tail (k : int) (d : df) : df =
    let val n = #nrows d
        val actual = Int.max (0, Int.min (k, n))
    in slice (n - actual, actual) d
    end

  (* ---- Lazy Plan Builders & Optimizer ---- *)

  fun lazy (d : df) : plan =
    V3Plan.Scan ({
      id = "mem",
      schema = schema d,
      nrows = #nrows d,
      columns = #cols d,
      onReadCol = NONE,
      rejectNaN = #rejectNaN d
    }, NONE)

  fun scanTracked {id : string, df = d : df, onReadCol : string -> unit} : plan =
    V3Plan.Scan ({
      id = id,
      schema = schema d,
      nrows = #nrows d,
      columns = #cols d,
      onReadCol = SOME onReadCol,
      rejectNaN = #rejectNaN d
    }, NONE)

  fun colTypeFromSqliteInfo (ci : SqliteSchema.column_info) : V3Col.col_type option =
    let
      val upper = String.map Char.toUpper (#typeName ci)
    in
      if String.isSubstring "DATE" upper then SOME V3Col.TDate
      else if String.isSubstring "BOOL" upper then SOME V3Col.TBool
      else
        case #affinity ci of
          SqliteValue.AffinityInteger => SOME V3Col.TInt
        | SqliteValue.AffinityReal => SOME V3Col.TReal
        | SqliteValue.AffinityText => SOME V3Col.TStr
        | SqliteValue.AffinityNumeric => SOME V3Col.TReal
        | SqliteValue.AffinityBlob => SOME V3Col.TStr
    end

  fun fromSqliteTable {db : Sqlite.db, table : string,
                       tracker : SqliteBridge.step_counter option} : plan =
    let
      val cat = Sqlite.schema db
      val colsSchema : (string * V3Col.col_type option) list =
        case SqliteSchema.findTable (cat, table) of
          SOME tbl =>
            List.map (fn ci => (#name ci, colTypeFromSqliteInfo ci)) (#columns tbl)
        | NONE =>
            raise V3Exec.ExecError ("SQLite table not found: " ^ table)
      val qAlias = SqliteBridge.quoteIdent "t0"
      val colSql = List.map (fn (n, _) => (n, qAlias ^ "." ^ SqliteBridge.quoteIdent n)) colsSchema
    in
      V3Plan.SqliteScan {
        db = db,
        table = table,
        alias = "t0",
        schema = colsSchema,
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

  val optimize : plan -> plan = V3Opt.optimize
  fun collect (p : plan) : df = V3Exec.exec (V3Opt.optimize p)
  fun collectUnoptimized (p : plan) : df = V3Exec.exec p
  val explain : plan -> TableFmt.role Pretty.doc = V3Opt.explain
  fun explainStr (p : plan) : string = Pretty.render 100 (explain p)

  fun filter (e : expr) (p : plan) : plan = V3Plan.Filter (p, e)

  fun select (cols : string list) (p : plan) : plan =
    V3Plan.Project (p, List.map (fn c => (c, V3Expr.Col c)) cols)

  fun project (projs : (string * expr) list) (p : plan) : plan =
    V3Plan.Project (p, projs)

  fun withColumn (name : string, e : expr) (p : plan) : plan =
    V3Plan.WithCols (p, [(name, e)])

  fun withColumns (defs : (string * expr) list) (p : plan) : plan =
    V3Plan.WithCols (p, defs)

  fun rename (mapping : (string * string) list) (p : plan) : plan =
    let
      val sch = V3Plan.inferSchema p
      val projs = List.map (fn (oldN, _) =>
        let
          val newN =
            case List.find (fn (o0, _) => o0 = oldN) mapping of
              SOME (_, n0) => n0
            | NONE => oldN
        in
          (newN, V3Expr.Col oldN)
        end) sch
    in
      V3Plan.Project (p, projs)
    end

  fun drop (cols : string list) (p : plan) : plan =
    let
      val sch = V3Plan.inferSchema p
      val keep = List.mapPartial (fn (n, _) =>
        if List.exists (fn c => c = n) cols then NONE else SOME (n, V3Expr.Col n)) sch
    in
      V3Plan.Project (p, keep)
    end

  fun join {right : plan, on : string list, how : join_how} (left : plan) : plan =
    V3Plan.Join {
      left = left, right = right,
      leftOn = on, rightOn = on,
      how = how, suffix = "_right", strategy = V3Plan.AutoJoin
    }

  fun joinOn {right : plan, leftOn : string list, rightOn : string list,
              how : join_how, suffix : string} (left : plan) : plan =
    V3Plan.Join {
      left = left, right = right,
      leftOn = leftOn, rightOn = rightOn,
      how = how, suffix = suffix, strategy = V3Plan.AutoJoin
    }

  fun groupBy (keys : string list) (aggs : agg list) (p : plan) : plan =
    V3Plan.GroupBy {input = p, keys = keys, aggs = aggs, maintainOrder = false}

  fun groupByOrdered (keys : string list) (aggs : agg list) (p : plan) : plan =
    V3Plan.GroupBy {input = p, keys = keys, aggs = aggs, maintainOrder = true}

  fun sort (keys : (string * sort_dir) list) (p : plan) : plan =
    V3Plan.Sort {input = p, keys = keys, nullsLast = true}

  fun sortNullsLast (nl : bool) (keys : (string * sort_dir) list) (p : plan) : plan =
    V3Plan.Sort {input = p, keys = keys, nullsLast = nl}

  fun window {partitionBy : string list, orderBy : (string * sort_dir) list,
              specs : window_spec list} (p : plan) : plan =
    V3Plan.Window {input = p, partitionBy = partitionBy, orderBy = orderBy, specs = specs}

  fun limit (k : int) (p : plan) : plan =
    V3Plan.Limit {input = p, offset = 0, len = k}

  fun slicePlan (off : int, len : int) (p : plan) : plan =
    V3Plan.Limit {input = p, offset = off, len = len}

  fun union (right : plan) (left : plan) : plan =
    V3Plan.Union {left = left, right = right, all = false}

  fun unionAll (right : plan) (left : plan) : plan =
    V3Plan.Union {left = left, right = right, all = true}

  fun distinct (subset : string list option) (p : plan) : plan =
    V3Plan.Distinct {input = p, subset = subset, keepFirst = true}

  fun dropDuplicates {subset : string list option, keepFirst : bool} (p : plan) : plan =
    V3Plan.Distinct {input = p, subset = subset, keepFirst = keepFirst}

  fun asofJoin {right : plan, by : string list, leftOn : string, rightOn : string,
                direction : asof_dir, tolerance : V3Expr.lit option, suffix : string}
               (left : plan) : plan =
    V3Plan.AsofJoin {
      left = left, right = right, by = by,
      leftOn = leftOn, rightOn = rightOn,
      direction = direction, tolerance = tolerance, suffix = suffix
    }

  fun explode (col : string) (p : plan) : plan =
    V3Plan.Explode {input = p, col = col}

  fun pivot {index : string list, columns : string, values : string, agg : string} (p : plan) : plan =
    V3Plan.Pivot {input = p, index = index, columns = columns, values = values, agg = agg}

  fun melt {idVars : string list, valueVars : string list option,
            varName : string, valueName : string} (p : plan) : plan =
    V3Plan.Melt {
      input = p, idVars = idVars, valueVars = valueVars,
      varName = varName, valueName = valueName
    }

  (* ---- Eager DataFrame Operations ---- *)

  fun filterDf e d = collect (filter e (lazy d))
  fun selectDf cols d = collect (select cols (lazy d))
  fun projectDf projs d = collect (project projs (lazy d))
  fun withColumnDf def d = collect (withColumn def (lazy d))
  fun renameDf m d = collect (rename m (lazy d))
  fun dropDf cols d = collect (drop cols (lazy d))
  fun joinDf {right, on, how} left =
    collect (join {right = lazy right, on = on, how = how} (lazy left))
  fun joinOnDf {right, leftOn, rightOn, how, suffix} left =
    collect (joinOn {right = lazy right, leftOn = leftOn, rightOn = rightOn,
                     how = how, suffix = suffix} (lazy left))
  fun groupByDf keys aggs d = collect (groupBy keys aggs (lazy d))
  fun sortDf keys d = collect (sort keys (lazy d))
  fun windowDf spec d = collect (window spec (lazy d))
  fun unionDf right left = collect (union (lazy right) (lazy left))
  fun unionAllDf right left = collect (unionAll (lazy right) (lazy left))
  fun distinctDf sub d = collect (distinct sub (lazy d))
  fun dropDuplicatesDf spec d = collect (dropDuplicates spec (lazy d))
  fun asofJoinDf {right, by, leftOn, rightOn, direction, tolerance, suffix} left =
    collect (asofJoin {right = lazy right, by = by, leftOn = leftOn, rightOn = rightOn,
                       direction = direction, tolerance = tolerance, suffix = suffix} (lazy left))
  fun explodeDf col d = collect (explode col (lazy d))
  fun pivotDf spec d = collect (pivot spec (lazy d))
  fun meltDf spec d = collect (melt spec (lazy d))

  val fillMissing = V3Exec.fillMissing
  val dropMissing = V3Exec.dropMissing
  val describe = V3Exec.describe
  val sample = V3Exec.sample

  (* ---- CSV / JSON / SQLite I/O Bridges ---- *)

  fun parseSmlReal (s : string) : real option =
    let
      val asciiS = String.map (fn #"-" => #"~" | c => c) s
    in
      Real.fromString asciiS
    end

  fun parseSmlInt (s : string) : int option =
    let
      val asciiS = String.map (fn #"-" => #"~" | c => c) s
    in
      Int.fromString asciiS
    end

  fun fromCsvTable (cfg : Csv.config) (tbl : Csv.table) : df =
    let
      val schemas = Csv.inferSchema cfg tbl
      val nrows = List.length (#rows tbl)
      val rowArr = Array.fromList (List.map Array.fromList (#rows tbl))
      fun isMissing s = List.exists (fn tok => tok = s) (#missingTokens cfg)
      fun cellStr (r, ci) =
        let val row = Array.sub (rowArr, r)
        in if ci < Array.length row then Array.sub (row, ci) else ""
        end
      val cols = List.tabulate (List.length schemas, fn ci =>
        let
          val {name, ty, ...} = List.nth (schemas, ci)
        in
          case ty of
            Csv.TInt =>
              V3Col.fromIntOpts (name, List.tabulate (nrows, fn r =>
                let val s = cellStr (r, ci)
                in if isMissing s then NONE else parseSmlInt s
                end))
          | Csv.TReal =>
              V3Col.fromRealOpts (name, List.tabulate (nrows, fn r =>
                let val s = cellStr (r, ci)
                in if isMissing s then NONE else parseSmlReal s
                end))
          | Csv.TBool =>
              V3Col.fromBoolOpts (name, List.tabulate (nrows, fn r =>
                let val s = cellStr (r, ci)
                    val l = String.map Char.toLower s
                in if isMissing s then NONE
                   else if l = "true" orelse l = "1" then SOME true
                   else SOME false
                end))
          | Csv.TDate =>
              V3Col.fromDateOpts (name, List.tabulate (nrows, fn r =>
                let val s = cellStr (r, ci)
                in if isMissing s then NONE
                   else SOME (CivilDate.toRataDie (CalendarFormat.fromIsoDate s))
                end))
          | Csv.TString =>
              V3Col.fromStrOpts (name, List.tabulate (nrows, fn r =>
                let val s = cellStr (r, ci)
                in if isMissing s then NONE else SOME s
                end))
        end)
    in
      V3Exec.makeDf (nrows, cols, false)
    end

  fun fromCsvString (cfg : Csv.config) (s : string) : df =
    fromCsvTable cfg (Csv.parseString cfg s)

  fun fromCsvFile (cfg : Csv.config) (path : string) : df =
    fromCsvTable cfg (Csv.parseFile cfg path)

  fun toCsvTable (cfg : Csv.config) (d : df) : Csv.table =
    let
      val headers = colNames d
      val missingTok =
        case #missingTokens cfg of
          tok :: _ => tok
        | [] => ""
      val rows = List.tabulate (#nrows d, fn r =>
        List.map (fn c =>
          case V3Col.formatCell (c, r) of
            NONE => missingTok
          | SOME s => s) (#cols d))
    in
      {headers = headers, rows = rows}
    end

  fun toCsvString (cfg : Csv.config) (d : df) : string =
    Csv.writeString cfg (toCsvTable cfg d)

  fun toCsvFile (cfg : Csv.config) (path : string) (d : df) : unit =
    Csv.writeFile cfg path (toCsvTable cfg d)

  fun fromJsonTable (tab : JsonBridge.tabular) : df =
    let
      val nrows = List.length (#rows tab)
      val rowArr = Array.fromList (List.map Array.fromList (#rows tab))
      fun colTypeOf (name, tyS) =
        if tyS = "int" then V3Col.TInt
        else if tyS = "int64" then V3Col.TInt64
        else if tyS = "real" then V3Col.TReal
        else if tyS = "bool" then V3Col.TBool
        else if tyS = "date" then V3Col.TDate
        else
          let
            fun scan r =
              if r >= nrows then V3Col.TStr
              else
                let
                  fun idxOf [] _ = ~1
                    | idxOf ((n, _) :: xs) i = if n = name then i else idxOf xs (i + 1)
                  val ci = idxOf (#columns tab) 0
                in
                  case Array.sub (Array.sub (rowArr, r), ci) of
                    Json.Null => scan (r + 1)
                  | Json.Bool _ => V3Col.TBool
                  | Json.Number ns =>
                      if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") ns
                      then V3Col.TReal else V3Col.TInt
                  | Json.String _ => V3Col.TStr
                  | _ => V3Col.TStr
                end
          in
            scan 0
          end
      fun jsonToScalar ty j =
        case j of
          Json.Null => V3Col.SNull
        | Json.Bool b => V3Col.SBool b
        | Json.Number ns =>
            (case ty of
               V3Col.TReal =>
                 (case parseSmlReal ns of SOME r => V3Col.SReal r | NONE => V3Col.SNull)
             | V3Col.TInt64 =>
                 (case Int64.fromString (String.map (fn #"-" => #"~" | c => c) ns) of
                    SOME n => V3Col.SInt64 n | NONE => V3Col.SNull)
             | _ =>
                 (case parseSmlInt ns of
                    SOME n => V3Col.SInt n
                  | NONE =>
                      case parseSmlReal ns of SOME r => V3Col.SReal r | NONE => V3Col.SNull))
        | Json.String s =>
            (case ty of
               V3Col.TDate => V3Col.SDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate s))
             | _ => V3Col.SStr s)
        | _ => V3Col.SStr (Json.encode j)
      val cols = List.tabulate (List.length (#columns tab), fn ci =>
        let
          val (name, tyS) = List.nth (#columns tab, ci)
          val ty = colTypeOf (name, tyS)
          val xs = List.tabulate (nrows, fn r =>
            jsonToScalar ty (Array.sub (Array.sub (rowArr, r), ci)))
        in
          if nrows = 0 then V3Col.emptyOf (name, ty)
          else V3Col.fromScalars (name, ty, xs)
        end)
    in
      V3Exec.makeDf (nrows, cols, false)
    end

  fun toJsonTable (d : df) : JsonBridge.tabular =
    {
      columns = List.map (fn c => (#name c, V3Col.typeName (V3Col.colType c))) (#cols d),
      rows = List.tabulate (#nrows d, fn r =>
        List.map (fn c => V3Col.toJsonValue (c, r)) (#cols d))
    }

  fun fromNdjson (s : string) : df =
    fromJsonTable (JsonBridge.decodeNdjson s)

  fun toNdjson (d : df) : string =
    JsonBridge.encodeNdjson (toJsonTable d)

  fun fromSqliteQuery {db : Sqlite.db, sql : string, params : SqliteValue.value list,
                       tracker : SqliteBridge.step_counter option} : df =
    let
      val sqlTbl =
        case tracker of
          SOME tr => SqliteBridge.queryTableCounted tr (db, sql, params)
        | NONE => SqliteBridge.queryTable (db, sql, params)
    in
      V3Exec.decodeSqliteTable (sqlTbl, [], false)
    end

  fun toSqliteTable {db : Sqlite.db, table : string, dropIfExists : bool} (d : df) : unit =
    let
      val cols = List.map (fn c => (#name c, V3Col.typeName (V3Col.colType c))) (#cols d)
      val rows = List.tabulate (#nrows d, fn r =>
        List.map (fn c => V3Col.toSqliteValue (c, r)) (#cols d))
    in
      SqliteBridge.writeTable db {
        table = table,
        columns = cols,
        rows = rows,
        dropIfExists = dropIfExists
      }
    end

  (* ---- Formatting, REPL & Canonical Parity ---- *)

  fun toTableFmtInput (title : string option) (d : df) : TableFmt.input =
    {
      title = title,
      columns = List.map (fn c =>
        let val tyS = V3Col.typeName (V3Col.colType c)
        in {name = #name c, ty = tyS, align = TableFmt.alignForType tyS}
        end) (#cols d),
      fds = [],
      keySummary = NONE,
      nrows = SOME (#nrows d),
      rows = List.tabulate (#nrows d, fn r =>
        List.map (fn c => V3Col.formatCell (c, r)) (#cols d))
    }

  fun formatDoc (cfg : TableFmt.config) (title : string option) (d : df) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc cfg (toTableFmtInput title d)

  fun showTable (cfg : TableFmt.config) (title : string option) (d : df) : string =
    TableFmt.formatString cfg (toTableFmtInput title d)

  fun toReplPretty (cfg : TableFmt.config) (title : string option) (d : df) : Compiler.pretty =
    RelReplPrinter.formatTable cfg (toTableFmtInput title d)

  fun toCanonical {workload : string, ordered : bool} (d : df) : ParityHarness.table =
    {
      variant = "V3",
      workload = workload,
      ordered = ordered,
      columns = List.map (fn c => (#name c, V3Col.typeName (V3Col.colType c))) (#cols d),
      rows = List.tabulate (#nrows d, fn r =>
        List.map (fn c => V3Col.toParityCell (c, r)) (#cols d))
    }

  fun pipe (x : 'a, f : 'a -> 'b) : 'b = f x
end
