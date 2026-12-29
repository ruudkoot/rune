(* file: lib/sqlite/sqlite_planner.sml *)
(* Internal cost-based SQLite query planner: ANALYZE / sqlite_stat1 support,
   access-path selection (RowidSeek, IndexScan, IndexRangeSeek, CoveringIndexScan,
   IN-list multi-seek, OR union-by-rowid, VtabScan), ORDER BY index elimination,
   DP (<= 8 tables) and greedy (> 8 tables) join ordering, HashJoin / NestedLoopJoin,
   predicate pushdown, LEFT->INNER NULL-rejection, view expansion, CTE/compound
   planning, parameter collection, EXPLAIN QUERY PLAN, and native EXPLAIN steps. *)
structure SqlitePlanner =
struct
  structure S = SqliteSchemaInternal
  structure Q = SqliteSql

  exception PlanError of string

  type eqp_row =
    {id : int,
     parent : int,
     notused : int,
     detail : string}

  type plan_step =
    {addr : int,
     opcode : string,
     p1 : int,
     p2 : int,
     p3 : int,
     p4 : string,
     p5 : int,
     comment : string}

  type stat1_entry =
    {table : string,
     index : string option,
     stat : string}

  datatype scan_dir =
      ScanAsc
    | ScanDesc

  datatype bound_kind =
      BoundIncl
    | BoundExcl

  type range_bound =
    {expr : Q.expr,
     kind : bound_kind,
     affinity : SqliteValue.affinity option,
     collation : string}

  datatype eq_kind =
      EqNormal
    | EqIs

  type eq_key_term =
    {colPos : int,
     expr : Q.expr,
     eqKind : eq_kind,
     affinity : SqliteValue.affinity option,
     collation : string}

  type index_range_spec =
    {eqPrefix : eq_key_term list,
     rangeCol : int option,
     lowBound : range_bound option,
     highBound : range_bound option,
     desc : bool}

  type rowid_range_spec =
    {lowBound : range_bound option,
     highBound : range_bound option,
     desc : bool}

  datatype compound_kind =
      CompUnion
    | CompUnionAll
    | CompIntersect
    | CompExcept

  datatype agg_kind =
      AggCountStar
    | AggCount
    | AggSum
    | AggTotal
    | AggAvg
    | AggMin
    | AggMax
    | AggGroupConcat
    | AggCustom of string

  type agg_call_spec =
    {name : string,
     kind : agg_kind,
     args : Q.expr list,
     distinct : bool,
     filter : Q.expr option}

  type sort_key =
    {expr : Q.expr,
     order : Q.sort_order,
     nulls : Q.nulls_order option,
     collation : string}

  type out_col =
    {schema : string option,
     table : string option,
     origTable : string option,
     name : string,
     affinity : SqliteValue.affinity option,
     collation : string option,
     isRowid : bool,
     hidden : bool}

  type dml_cursor_ops =
    {step : unit -> SqliteValue.value vector option,
     reset : unit -> unit,
     close : unit -> unit}

  datatype phys_op =
      Empty of {cols : out_col list}
    | OneRow of {cols : out_col list}
    | ValuesScan of {cols : out_col list, rows : Q.expr list list}
    | TableScan of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         dir : scan_dir,
         residual : Q.expr option,
         cols : out_col list}
    | RowidSeek of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         keyExpr : Q.expr,
         residual : Q.expr option,
         cols : out_col list}
    | RowidRangeSeek of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         range : rowid_range_spec,
         residual : Q.expr option,
         cols : out_col list}
    | RowidInSeek of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         items : Q.expr list,
         residual : Q.expr option,
         cols : out_col list}
    | IndexScan of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         index : S.index_info,
         dir : scan_dir,
         residual : Q.expr option,
         cols : out_col list}
    | IndexRangeSeek of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         index : S.index_info,
         range : index_range_spec,
         residual : Q.expr option,
         cols : out_col list}
    | CoveringIndexScan of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         index : S.index_info,
         rangeOpt : index_range_spec option,
         dir : scan_dir,
         residual : Q.expr option,
         cols : out_col list}
    | IndexInSeek of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         index : S.index_info,
         eqPrefix : eq_key_term list,
         inColPos : int,
         items : Q.expr list,
         covering : bool,
         residual : Q.expr option,
         cols : out_col list}
    | OrUnionByRowid of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         branches : phys_op list,
         residual : Q.expr option,
         cols : out_col list}
    | VtabScan of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         args : Q.expr list,
         idxNum : int,
         idxStr : string,
         argExprs : Q.expr list,
         residual : Q.expr option,
         cols : out_col list}
    | Filter of
        {child : phys_op,
         pred : Q.expr,
         cols : out_col list}
    | Project of
        {child : phys_op,
         exprs : (Q.expr * out_col) list,
         cols : out_col list}
    | NestedLoopJoin of
        {left : phys_op,
         right : phys_op,
         kind : Q.join_kind,
         onExpr : Q.expr option,
         cols : out_col list}
    | HashJoin of
        {left : phys_op,
         right : phys_op,
         kind : Q.join_kind,
         leftKeys : Q.expr list,
         rightKeys : Q.expr list,
         keyAffs : SqliteValue.affinity option list,
         keyColls : string list,
         residual : Q.expr option,
         cols : out_col list}
    | Sort of
        {child : phys_op,
         keys : sort_key list,
         cols : out_col list}
    | TopN of
        {child : phys_op,
         keys : sort_key list,
         limitExpr : Q.expr,
         offsetExpr : Q.expr option,
         cols : out_col list}
    | HashAggregate of
        {child : phys_op,
         groupBy : Q.expr list,
         groupColls : string list,
         aggs : agg_call_spec list,
         having : Q.expr option,
         postExprs : (Q.expr * out_col) list,
         cols : out_col list}
    | StreamAggregate of
        {child : phys_op,
         groupBy : Q.expr list,
         groupColls : string list,
         aggs : agg_call_spec list,
         having : Q.expr option,
         postExprs : (Q.expr * out_col) list,
         cols : out_col list}
    | Distinct of
        {child : phys_op,
         cols : out_col list}
    | Compound of
        {kind : compound_kind,
         left : phys_op,
         right : phys_op,
         cols : out_col list}
    | LimitOffset of
        {child : phys_op,
         limitExpr : Q.expr,
         offsetExpr : Q.expr option,
         cols : out_col list}
    | CteMaterialize of
        {name : string,
         colNames : string list option,
         query : phys_op,
         body : phys_op,
         cols : out_col list}
    | RecursiveCte of
        {name : string,
         unionAll : bool,
         baseOp : phys_op,
         stepOp : phys_op,
         body : phys_op,
         orderBy : sort_key list,
         limit : {count : Q.expr, offset : Q.expr option} option,
         cols : out_col list}
    | CteScan of
        {name : string,
         alias : string option,
         cols : out_col list}
    | WindowEval of
        {child : phys_op,
         specs : (string * Q.window_spec) list,
         exprs : (Q.expr * out_col) list,
         cols : out_col list}
    | DmlPlan of
        {tag : string,
         cols : out_col list,
         mkCursor : unit -> dml_cursor_ops}

  type compiled_plan =
    {rootOp : phys_op,
     colNames : string list,
     paramCount : int,
     namedParams : int StringMap.map,
     readOnly : bool,
     eqp : eqp_row list,
     steps : plan_step list}

  type vtab_best_index_fn =
    string * string list * SqliteVtab.index_info -> SqliteVtab.index_plan

  type plan_ctx =
    {catalog : S.catalog,
     catalogLookup : (string option -> S.catalog) option,
     stat1 : stat1_entry list,
     vtabBestIndex : vtab_best_index_fn option}

  fun defaultPlanCtx (cat : S.catalog) : plan_ctx =
    {catalog = cat,
     catalogLookup = NONE,
     stat1 = [],
     vtabBestIndex = NONE}

  val norm = SqliteUtil.norm

  fun isRowidName (s : string) : bool =
    let val u = norm s
    in u = "rowid" orelse u = "_rowid_" orelse u = "oid"
    end

  fun opCols (node : phys_op) : out_col list =
    case node of
      Empty r => #cols r
    | OneRow r => #cols r
    | ValuesScan r => #cols r
    | TableScan r => #cols r
    | RowidSeek r => #cols r
    | RowidRangeSeek r => #cols r
    | RowidInSeek r => #cols r
    | IndexScan r => #cols r
    | IndexRangeSeek r => #cols r
    | CoveringIndexScan r => #cols r
    | IndexInSeek r => #cols r
    | OrUnionByRowid r => #cols r
    | VtabScan r => #cols r
    | Filter r => #cols r
    | Project r => #cols r
    | NestedLoopJoin r => #cols r
    | HashJoin r => #cols r
    | Sort r => #cols r
    | TopN r => #cols r
    | HashAggregate r => #cols r
    | StreamAggregate r => #cols r
    | Distinct r => #cols r
    | Compound r => #cols r
    | LimitOffset r => #cols r
    | CteMaterialize r => #cols r
    | RecursiveCte r => #cols r
    | CteScan r => #cols r
    | WindowEval r => #cols r
    | DmlPlan r => #cols r

  fun visibleCols (cs : out_col list) : out_col list =
    List.filter (fn c => not (#hidden c)) cs

  fun retagSubqueryOp (node : phys_op, newCols : out_col list) : phys_op =
    let
      val oldCols = opCols node
      fun wrapProj () =
        let
          val visOld = visibleCols oldCols
          val pairs =
            ListPair.map (fn (oc : out_col, nc : out_col) =>
              (Q.EColumn {schema = #schema oc, table = #table oc, column = #name oc}, nc))
              (visOld, newCols)
        in
          Project {child = node, exprs = pairs, cols = newCols}
        end
    in
      if List.length oldCols <> List.length newCols then wrapProj ()
      else
        case node of
          Empty _ => Empty {cols = newCols}
        | OneRow _ => OneRow {cols = newCols}
        | ValuesScan {rows, ...} => ValuesScan {cols = newCols, rows = rows}
        | Project {child, exprs, ...} =>
            Project
              {child = child,
               exprs = ListPair.map (fn ((e, _), nc) => (e, nc)) (exprs, newCols),
               cols = newCols}
        | Sort {child, keys, ...} => Sort {child = child, keys = keys, cols = newCols}
        | TopN {child, keys, limitExpr, offsetExpr, ...} =>
            TopN {child = child, keys = keys, limitExpr = limitExpr,
                  offsetExpr = offsetExpr, cols = newCols}
        | HashAggregate {child, groupBy, groupColls, aggs, having, postExprs, ...} =>
            HashAggregate
              {child = child, groupBy = groupBy, groupColls = groupColls, aggs = aggs,
               having = having,
               postExprs = ListPair.map (fn ((e, _), nc) => (e, nc)) (postExprs, newCols),
               cols = newCols}
        | StreamAggregate {child, groupBy, groupColls, aggs, having, postExprs, ...} =>
            StreamAggregate
              {child = child, groupBy = groupBy, groupColls = groupColls, aggs = aggs,
               having = having,
               postExprs = ListPair.map (fn ((e, _), nc) => (e, nc)) (postExprs, newCols),
               cols = newCols}
        | Distinct {child, ...} => Distinct {child = child, cols = newCols}
        | Compound {kind, left, right, ...} =>
            Compound {kind = kind, left = left, right = right, cols = newCols}
        | LimitOffset {child, limitExpr, offsetExpr, ...} =>
            LimitOffset {child = child, limitExpr = limitExpr, offsetExpr = offsetExpr, cols = newCols}
        | CteMaterialize {name, colNames, query, body, ...} =>
            CteMaterialize {name = name, colNames = colNames, query = query, body = body, cols = newCols}
        | RecursiveCte {name, unionAll, baseOp, stepOp, body, orderBy, limit, ...} =>
            RecursiveCte {name = name, unionAll = unionAll, baseOp = baseOp, stepOp = stepOp,
                          body = body, orderBy = orderBy, limit = limit, cols = newCols}
        | CteScan {name, alias, ...} => CteScan {name = name, alias = alias, cols = newCols}
        | WindowEval {child, specs, exprs, ...} =>
            WindowEval
              {child = child, specs = specs,
               exprs = ListPair.map (fn ((e, _), nc) => (e, nc)) (exprs, newCols),
               cols = newCols}
        | _ => wrapProj ()
    end

  (* ====================================================================== *)
  (* sqlite_stat1 & ANALYZE                                                 *)
  (* ====================================================================== *)

  fun parseStat1Ints (s : string) : Int64.int list =
    let
      val parts = List.filter (fn p => p <> "") (String.fields Char.isSpace s)
    in
      List.mapPartial (fn p =>
        (Int64.fromString p handle Overflow => NONE)) parts
    end

  type table_stats =
    {rowCount : real,
     hasExplicitTableCount : bool,
     idxStats : real list StringMap.map}

  fun buildStatsMap (entries : stat1_entry list) : table_stats StringMap.map =
    List.foldl (fn (e : stat1_entry, acc) =>
      let
        val tk = norm (#table e)
        val nums = List.map (fn n => Real.fromLargeInt (Int64.toLarge n)) (parseStat1Ints (#stat e))
        val prev : table_stats =
          case StringMap.find (acc, tk) of
            SOME ts => ts
          | NONE => {rowCount = 1000.0, hasExplicitTableCount = false, idxStats = StringMap.empty}
        val (rc, hasExp) =
          case (nums, #index e) of
            (n0 :: _, NONE) => (if n0 > 0.0 then n0 else 1.0, true)
          | (n0 :: _, SOME _) =>
              if #hasExplicitTableCount prev then (#rowCount prev, true)
              else
                let val n = if n0 > 0.0 then n0 else 1.0
                in
                  if StringMap.isEmpty (#idxStats prev) then (n, false)
                  else (Real.max (#rowCount prev, n), false)
                end
          | ([], _) => (#rowCount prev, #hasExplicitTableCount prev)
        val im =
          case #index e of
            NONE => #idxStats prev
          | SOME ixName => StringMap.insert (#idxStats prev, norm ixName, nums)
      in
        StringMap.insert (acc, tk, {rowCount = rc, hasExplicitTableCount = hasExp, idxStats = im})
      end) StringMap.empty entries

  fun loadStat1 (bt : SqliteBtree.btree, cat : S.catalog) : stat1_entry list =
    case S.findTable (cat, "sqlite_stat1") of
      NONE => []
    | SOME stTbl =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withReadTx (p, fn () =>
            let
              val cur = SqliteBtree.openCursor
                {tree = bt, root = #rootPage stTbl, kind = SqliteBtree.TableTree,
                 cmp = NONE, writable = false}
              fun collect acc =
                let
                  val acc' =
                    case SqliteBtree.currentRecord cur of
                      [SqliteValue.Text tbl, idxVal, SqliteValue.Text statStr] =>
                        let
                          val idxOpt =
                            case idxVal of
                              SqliteValue.Text ix => SOME ix
                            | _ => NONE
                        in
                          {table = tbl, index = idxOpt, stat = statStr} :: acc
                        end
                    | _ => acc
                in
                  if SqliteBtree.next cur then collect acc'
                  else List.rev acc'
                end
              val rows = if SqliteBtree.first cur then collect [] else []
              val () = SqliteBtree.closeCursor cur
            in
              rows
            end)
        end

  fun defaultCollation (name : string) : SqliteValue.collation =
    case Ascii.toUpper name of
      "BINARY" => SqliteValue.binaryCollation
    | "NOCASE" => SqliteValue.nocaseCollation
    | "RTRIM" => SqliteValue.rtrimCollation
    | _ => SqliteValue.binaryCollation

  fun analyzeIndex (bt : SqliteBtree.btree, tbl : S.table_info, idx : S.index_info) : stat1_entry option =
    let
      val k = List.length (#cols idx)
    in
      if k = 0 orelse #rootPage idx = 0w0 then NONE
      else
        let
          val cmp = S.indexKeyCmp (tbl, idx, defaultCollation)
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage idx, kind = SqliteBtree.IndexTree,
             cmp = SOME cmp, writable = false}
        in
          if not (SqliteBtree.first cur) then
            (SqliteBtree.closeCursor cur; NONE)
          else
            let
              val colls = Vector.fromList (List.map (fn ic => defaultCollation (#collation ic)) (#cols idx))
              val distincts = Array.array (k, 0 : Int64.int)
              val prevOpt : SqliteValue.value list option ref = ref NONE
              val totalRows : Int64.int ref = ref 0

              fun firstDiffPos (xs, ys, i) =
                if i >= k then k
                else
                  case (xs, ys) of
                    (x :: xr, y :: yr) =>
                      if SqliteValue.compareWith (Vector.sub (colls, i)) (x, y) = EQUAL then
                        firstDiffPos (xr, yr, i + 1)
                      else i
                  | _ => i

              fun loop () =
                let
                  val recVals = SqliteBtree.currentRecord cur
                  val () = totalRows := !totalRows + 1
                  val diffAt =
                    case !prevOpt of
                      NONE => 0
                    | SOME pv => firstDiffPos (pv, recVals, 0)
                  fun incFrom j =
                    if j >= k then ()
                    else (Array.update (distincts, j, Array.sub (distincts, j) + 1);
                          incFrom (j + 1))
                  val () = incFrom diffAt
                  val () = prevOpt := SOME recVals
                in
                  if SqliteBtree.next cur then loop () else ()
                end

              val () = loop ()
              val () = SqliteBtree.closeCursor cur
              val n = !totalRows
            in
              if n <= 0 then NONE
              else
                let
                  fun avgAt j =
                    let
                      val d = Array.sub (distincts, j)
                      val dPos = if d <= 0 then (1 : Int64.int) else d
                      val q = (n + dPos div 2) div dPos
                    in
                      if q < 1 then (1 : Int64.int) else q
                    end
                  val avgs = List.tabulate (k, avgAt)
                  val statStr = String.concatWith " " (List.map Int64.toString (n :: avgs))
                in
                  SOME {table = #name tbl, index = SOME (#name idx), stat = statStr}
                end
            end
        end
    end

  fun analyzeToStat1 (bt : SqliteBtree.btree, cat : S.catalog, targetOpt : string option)
      : stat1_entry list =
    let
      val p = SqliteBtree.pager bt
      fun isTargetTable (t : S.table_info) =
        not (S.isReservedSqliteName (#name t)) andalso not (Option.isSome (#virtualModule t))
      val tbls =
        case targetOpt of
          NONE => List.filter isTargetTable (S.tables cat)
        | SOME name =>
            (case S.findTable (cat, name) of
               SOME t => if isTargetTable t then [t] else []
             | NONE =>
                 (case S.findIndex (cat, name) of
                    SOME ix =>
                      (case S.findTable (cat, #tableName ix) of
                         SOME t => [t]
                       | NONE => [])
                  | NONE => []))
    in
      S.withReadTx (p, fn () =>
        List.foldr (fn (tbl : S.table_info, acc) =>
          let
            val idxEntries =
              case targetOpt of
                SOME tName =>
                  (case S.findIndex (cat, tName) of
                     SOME ix =>
                       (case analyzeIndex (bt, tbl, ix) of
                          SOME e => [e]
                        | NONE => [])
                   | NONE => List.mapPartial (fn ix => analyzeIndex (bt, tbl, ix)) (#indexes tbl))
              | NONE => List.mapPartial (fn ix => analyzeIndex (bt, tbl, ix)) (#indexes tbl)
          in
            if not (List.null idxEntries) then idxEntries @ acc
            else if #rootPage tbl <> 0w0 then
              let
                val cnt = SqliteBtree.countEntries (bt, #rootPage tbl)
              in
                if cnt > 0 then
                  {table = #name tbl, index = NONE, stat = Int64.toString cnt} :: acc
                else acc
              end
            else acc
          end) [] tbls)
    end

  (* ====================================================================== *)
  (* Bind parameter collection                                              *)
  (* ====================================================================== *)

  fun collectParamsInExpr (e : Q.expr, maxIdx : int ref, named : int StringMap.map ref) : unit =
    let
      fun noteIdx n = if n > !maxIdx then maxIdx := n else ()
      fun visit ex =
        case ex of
          Q.ELiteral _ => ()
        | Q.EParam bp =>
            (case bp of
               Q.ParamAnon i => noteIdx i
             | Q.ParamNumbered i => noteIdx i
             | Q.ParamNamed s =>
                 (case StringMap.find (!named, s) of
                    SOME _ => ()
                  | NONE =>
                      let val next = !maxIdx + 1
                      in maxIdx := next;
                         named := StringMap.insert (!named, s, next)
                      end))
        | Q.EColumn _ => ()
        | Q.EUnary (_, x) => visit x
        | Q.EBinary (_, l, r) => (visit l; visit r)
        | Q.ECollate (x, _) => visit x
        | Q.EBetween {value, low, high, ...} => (visit value; visit low; visit high)
        | Q.EInList {value, items, ...} => (visit value; List.app visit items)
        | Q.EInSelect {value, query, ...} => (visit value; collectParamsInSelect (query, maxIdx, named))
        | Q.EInTable {value, args, ...} => (visit value; Option.app (List.app visit) args)
        | Q.ELike {value, pattern, escape, ...} =>
            (visit value; visit pattern; Option.app visit escape)
        | Q.EMatch {value, pattern, ...} => (visit value; visit pattern)
        | Q.EIsNull {value, ...} => visit value
        | Q.ECast (x, _) => visit x
        | Q.ECase {operand, whens, elseExpr} =>
            (Option.app visit operand;
             List.app (fn (w, t) => (visit w; visit t)) whens;
             Option.app visit elseExpr)
        | Q.ECall {args, filter, over, ...} =>
            (List.app visit args;
             Option.app visit filter;
             Option.app (fn ws => collectParamsInWin (ws, maxIdx, named)) over)
        | Q.ESubquery q => collectParamsInSelect (q, maxIdx, named)
        | Q.EExists {query, ...} => collectParamsInSelect (query, maxIdx, named)
        | Q.ERaise _ => ()
        | Q.ETuple xs => List.app visit xs
    in
      visit e
    end

  and collectParamsInWin (Q.WindowSpec {partitionBy, orderBy, frame, ...},
                          maxIdx : int ref, named : int StringMap.map ref) : unit =
    let
      fun visitBound b =
        case b of
          Q.Preceding e => collectParamsInExpr (e, maxIdx, named)
        | Q.Following e => collectParamsInExpr (e, maxIdx, named)
        | _ => ()
    in
      List.app (fn e => collectParamsInExpr (e, maxIdx, named)) partitionBy;
      List.app (fn Q.OrderTerm {expr, ...} => collectParamsInExpr (expr, maxIdx, named)) orderBy;
      Option.app (fn fr => (visitBound (#start fr); Option.app visitBound (#finish fr))) frame
    end

  and collectParamsInTableRef (tr : Q.table_ref, maxIdx : int ref, named : int StringMap.map ref) : unit =
    case tr of
      Q.FromTable {args, ...} =>
        Option.app (List.app (fn e => collectParamsInExpr (e, maxIdx, named))) args
    | Q.FromSubquery {query, ...} => collectParamsInSelect (query, maxIdx, named)
    | Q.FromJoin {left, right, on, ...} =>
        (collectParamsInTableRef (left, maxIdx, named);
         collectParamsInTableRef (right, maxIdx, named);
         Option.app (fn e => collectParamsInExpr (e, maxIdx, named)) on)

  and collectParamsInCore (sc : Q.select_core, maxIdx : int ref, named : int StringMap.map ref) : unit =
    case sc of
      Q.ValuesCore rows =>
        List.app (List.app (fn e => collectParamsInExpr (e, maxIdx, named))) rows
    | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
        (List.app (fn rc =>
           case rc of
             Q.ResExpr (e, _) => collectParamsInExpr (e, maxIdx, named)
           | _ => ()) columns;
         Option.app (fn f => collectParamsInTableRef (f, maxIdx, named)) from;
         Option.app (fn w => collectParamsInExpr (w, maxIdx, named)) whereExpr;
         List.app (fn e => collectParamsInExpr (e, maxIdx, named)) groupBy;
         Option.app (fn h => collectParamsInExpr (h, maxIdx, named)) having;
         List.app (fn (_, ws) => collectParamsInWin (ws, maxIdx, named)) windows)

  and collectParamsInSelect (Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...},
                             maxIdx : int ref, named : int StringMap.map ref) : unit =
    (List.app (fn Q.Cte {query, ...} => collectParamsInSelect (query, maxIdx, named)) ctes;
     collectParamsInCore (head, maxIdx, named);
     List.app (fn (_, c) => collectParamsInCore (c, maxIdx, named)) compounds;
     List.app (fn Q.OrderTerm {expr, ...} => collectParamsInExpr (expr, maxIdx, named)) orderBy;
     Option.app (fn {count, offset} =>
       (collectParamsInExpr (count, maxIdx, named);
        Option.app (fn e => collectParamsInExpr (e, maxIdx, named)) offset)) limit)

  (* Pre-scan numbered/anonymous params first so named params get indices after max numbered *)
  fun collectAllParams (sel : Q.select_stmt) : int * int StringMap.map =
    let
      val maxIdx = ref 0
      val named = ref StringMap.empty
      fun scanMax e =
        case e of
          Q.ELiteral _ => ()
        | Q.EParam (Q.ParamAnon i) => if i > !maxIdx then maxIdx := i else ()
        | Q.EParam (Q.ParamNumbered i) => if i > !maxIdx then maxIdx := i else ()
        | Q.EParam (Q.ParamNamed _) => ()
        | Q.EColumn _ => ()
        | Q.EUnary (_, x) => scanMax x
        | Q.EBinary (_, l, r) => (scanMax l; scanMax r)
        | Q.ECollate (x, _) => scanMax x
        | Q.EBetween {value, low, high, ...} => (scanMax value; scanMax low; scanMax high)
        | Q.EInList {value, items, ...} => (scanMax value; List.app scanMax items)
        | Q.EInSelect {value, query, ...} => (scanMax value; scanMaxSel query)
        | Q.EInTable {value, args, ...} => (scanMax value; Option.app (List.app scanMax) args)
        | Q.ELike {value, pattern, escape, ...} => (scanMax value; scanMax pattern; Option.app scanMax escape)
        | Q.EMatch {value, pattern, ...} => (scanMax value; scanMax pattern)
        | Q.EIsNull {value, ...} => scanMax value
        | Q.ECast (x, _) => scanMax x
        | Q.ECase {operand, whens, elseExpr} =>
            (Option.app scanMax operand;
             List.app (fn (w, t) => (scanMax w; scanMax t)) whens;
             Option.app scanMax elseExpr)
        | Q.ECall {args, filter, over, ...} =>
            (List.app scanMax args;
             Option.app scanMax filter;
             Option.app (fn Q.WindowSpec {partitionBy, orderBy, frame, ...} =>
               (List.app scanMax partitionBy;
                List.app (fn Q.OrderTerm {expr, ...} => scanMax expr) orderBy;
                Option.app (fn fr =>
                  (case #start fr of Q.Preceding x => scanMax x | Q.Following x => scanMax x | _ => ();
                   case #finish fr of
                     SOME (Q.Preceding x) => scanMax x
                   | SOME (Q.Following x) => scanMax x
                   | _ => ())) frame)) over)
        | Q.ESubquery q => scanMaxSel q
        | Q.EExists {query, ...} => scanMaxSel query
        | Q.ERaise _ => ()
        | Q.ETuple xs => List.app scanMax xs
      and scanMaxTr tr =
        case tr of
          Q.FromTable {args, ...} => Option.app (List.app scanMax) args
        | Q.FromSubquery {query, ...} => scanMaxSel query
        | Q.FromJoin {left, right, on, ...} => (scanMaxTr left; scanMaxTr right; Option.app scanMax on)
      and scanMaxCore sc =
        case sc of
          Q.ValuesCore rows => List.app (List.app scanMax) rows
        | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
            (List.app (fn Q.ResExpr (e, _) => scanMax e | _ => ()) columns;
             Option.app scanMaxTr from;
             Option.app scanMax whereExpr;
             List.app scanMax groupBy;
             Option.app scanMax having;
             List.app (fn (_, Q.WindowSpec {partitionBy, orderBy, ...}) =>
               (List.app scanMax partitionBy;
                List.app (fn Q.OrderTerm {expr, ...} => scanMax expr) orderBy)) windows)
      and scanMaxSel (Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) =
        (List.app (fn Q.Cte {query, ...} => scanMaxSel query) ctes;
         scanMaxCore head;
         List.app (fn (_, c) => scanMaxCore c) compounds;
         List.app (fn Q.OrderTerm {expr, ...} => scanMax expr) orderBy;
         Option.app (fn {count, offset} => (scanMax count; Option.app scanMax offset)) limit)
    in
      scanMaxSel sel;
      collectParamsInSelect (sel, maxIdx, named);
      (!maxIdx, !named)
    end

  (* ====================================================================== *)
  (* Predicate analysis, splitting, column references & NULL rejection      *)
  (* ====================================================================== *)

  fun splitConjuncts (e : Q.expr) : Q.expr list =
    case e of
      Q.EBinary (Q.OpAnd, l, r) => splitConjuncts l @ splitConjuncts r
    | _ => [e]

  fun combineConjuncts (es : Q.expr list) : Q.expr option =
    case es of
      [] => NONE
    | x :: xs => SOME (List.foldl (fn (e, acc) => Q.EBinary (Q.OpAnd, acc, e)) x xs)

  fun splitDisjuncts (e : Q.expr) : Q.expr list =
    case e of
      Q.EBinary (Q.OpOr, l, r) => splitDisjuncts l @ splitDisjuncts r
    | _ => [e]

  fun exprColRefsWithCat (catOpt : S.catalog option, e : Q.expr)
      : {schema : string option, table : string option, column : string} list =
    let
      val acc = ref []
      fun collectFrom (tr : Q.table_ref, aliases : StringSet.set, colNames : StringSet.set)
          : StringSet.set * StringSet.set =
        case tr of
          Q.FromTable {name, alias, ...} =>
            let
              val al = StringSet.add (StringSet.add (aliases, norm name),
                                      norm (Option.getOpt (alias, name)))
              val cns =
                case catOpt of
                  NONE => colNames
                | SOME cat =>
                    (case S.findTable (cat, name) of
                       SOME tbl =>
                         List.foldl (fn (c : S.column_info, s) => StringSet.add (s, norm (#name c)))
                           colNames (#columns tbl)
                     | NONE => colNames)
            in
              (al, cns)
            end
        | Q.FromSubquery {alias, ...} =>
            (case alias of
               NONE => (aliases, colNames)
             | SOME a => (StringSet.add (aliases, norm a), colNames))
        | Q.FromJoin {left, right, ...} =>
            let val (a1, c1) = collectFrom (left, aliases, colNames)
            in collectFrom (right, a1, c1)
            end

      fun frameBoundExprs (b : Q.frame_bound) : Q.expr list =
        case b of
          Q.Preceding x => [x]
        | Q.Following x => [x]
        | _ => []

      fun windowSpecExprs (Q.WindowSpec {partitionBy, orderBy, frame, ...}) : Q.expr list =
        partitionBy @
        List.map (fn Q.OrderTerm {expr, ...} => expr) orderBy @
        (case frame of
           NONE => []
         | SOME {start, finish, ...} =>
             frameBoundExprs start @
             (case finish of NONE => [] | SOME f => frameBoundExprs f))

      fun freeRefsInSelect (Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) =
            let
              val cteFree = List.concat (List.map (fn Q.Cte {query, ...} => freeRefsInSelect query) ctes)
              val headFree = freeRefsInCore head
              val compFree = List.concat (List.map (fn (_, c) => freeRefsInCore c) compounds)
              val orderFree =
                if List.null orderBy then []
                else
                  let
                    val (headAliases, headCols) =
                      case head of
                        Q.ValuesCore _ => (StringSet.empty, StringSet.empty)
                      | Q.SelectCore {columns, from, ...} =>
                          let
                            val (al, cs) =
                              case from of
                                NONE => (StringSet.empty, StringSet.empty)
                              | SOME tr => collectFrom (tr, StringSet.empty, StringSet.empty)
                            val cs' =
                              List.foldl (fn (rc, s) =>
                                case rc of
                                  Q.ResExpr (_, SOME a) => StringSet.add (s, norm a)
                                | Q.ResExpr (Q.EColumn {column, ...}, NONE) => StringSet.add (s, norm column)
                                | _ => s) cs columns
                          in
                            (al, cs')
                          end
                    val rawOrdRefs =
                      List.concat (List.map (fn Q.OrderTerm {expr, ...} =>
                        exprColRefsWithCat (catOpt, expr)) orderBy)
                    fun isBoundHead {schema = _, table, column} =
                      case table of
                        SOME t => StringSet.member (headAliases, norm t)
                      | NONE => StringSet.member (headCols, norm column)
                  in
                    List.filter (fn cr => not (isBoundHead cr)) rawOrdRefs
                  end
              val limitFree =
                case limit of
                  NONE => []
                | SOME {count, offset} =>
                    exprColRefsWithCat (catOpt, count) @
                    (case offset of NONE => [] | SOME oe => exprColRefsWithCat (catOpt, oe))
            in
              cteFree @ headFree @ compFree @ orderFree @ limitFree
            end
      and freeRefsInCore (sc : Q.select_core) =
            case sc of
              Q.ValuesCore rows =>
                List.concat (List.map (fn r => List.concat (List.map (fn ex => exprColRefsWithCat (catOpt, ex)) r)) rows)
            | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
                let
                  val (localAliases, localCols) =
                    case from of
                      NONE => (StringSet.empty, StringSet.empty)
                    | SOME tr => collectFrom (tr, StringSet.empty, StringSet.empty)
                  fun refsOfFrom tr =
                    case tr of
                      Q.FromTable {args, ...} =>
                        (case args of
                           NONE => []
                         | SOME xs => List.concat (List.map (fn ex => exprColRefsWithCat (catOpt, ex)) xs))
                    | Q.FromSubquery {query, ...} => freeRefsInSelect query
                    | Q.FromJoin {left, right, on, ...} =>
                        refsOfFrom left @ refsOfFrom right @
                        (case on of NONE => [] | SOME oe => exprColRefsWithCat (catOpt, oe))
                  val winExprs =
                    List.concat (List.map (fn (_, ws) => windowSpecExprs ws) windows)
                  val allCoreExprs =
                    (List.concat (List.map (fn rc =>
                      case rc of Q.ResExpr (ex, _) => [ex] | _ => []) columns)) @
                    (case whereExpr of NONE => [] | SOME w => [w]) @
                    groupBy @
                    (case having of NONE => [] | SOME h => [h]) @
                    winExprs
                  val rawRefs =
                    (case from of NONE => [] | SOME tr => refsOfFrom tr) @
                    List.concat (List.map (fn ex => exprColRefsWithCat (catOpt, ex)) allCoreExprs)
                  fun isBoundLocal {schema = _, table, column} =
                    case table of
                      SOME t => StringSet.member (localAliases, norm t)
                    | NONE => StringSet.member (localCols, norm column)
                in
                  List.filter (fn cr => not (isBoundLocal cr)) rawRefs
                end

      fun visit ex =
        case ex of
          Q.ELiteral _ => ()
        | Q.EParam _ => ()
        | Q.EColumn cr => acc := cr :: !acc
        | Q.EUnary (_, x) => visit x
        | Q.EBinary (_, l, r) => (visit l; visit r)
        | Q.ECollate (x, _) => visit x
        | Q.EBetween {value, low, high, ...} => (visit value; visit low; visit high)
        | Q.EInList {value, items, ...} => (visit value; List.app visit items)
        | Q.EInSelect {value, query, ...} =>
            (visit value;
             List.app (fn cr => acc := cr :: !acc) (freeRefsInSelect query))
        | Q.EInTable {value, args, ...} => (visit value; Option.app (List.app visit) args)
        | Q.ELike {value, pattern, escape, ...} => (visit value; visit pattern; Option.app visit escape)
        | Q.EMatch {value, pattern, ...} => (visit value; visit pattern)
        | Q.EIsNull {value, ...} => visit value
        | Q.ECast (x, _) => visit x
        | Q.ECase {operand, whens, elseExpr} =>
            (Option.app visit operand;
             List.app (fn (w, t) => (visit w; visit t)) whens;
             Option.app visit elseExpr)
        | Q.ECall {args, filter, over, ...} =>
            (List.app visit args;
             Option.app visit filter;
             Option.app (fn ws => List.app visit (windowSpecExprs ws)) over)
        | Q.ESubquery query =>
            List.app (fn cr => acc := cr :: !acc) (freeRefsInSelect query)
        | Q.EExists {query, ...} =>
            List.app (fn cr => acc := cr :: !acc) (freeRefsInSelect query)
        | Q.ERaise _ => ()
        | Q.ETuple xs => List.app visit xs
    in
      visit e;
      List.rev (!acc)
    end

  fun exprColRefs (e : Q.expr) : {schema : string option, table : string option, column : string} list =
    exprColRefsWithCat (NONE, e)

  fun exprContainsSubqueryOrNonDet (e : Q.expr) : bool =
    case e of
      Q.ELiteral _ => false
    | Q.EParam _ => false
    | Q.EColumn _ => false
    | Q.EUnary (_, x) => exprContainsSubqueryOrNonDet x
    | Q.EBinary (_, l, r) => exprContainsSubqueryOrNonDet l orelse exprContainsSubqueryOrNonDet r
    | Q.ECollate (x, _) => exprContainsSubqueryOrNonDet x
    | Q.EBetween {value, low, high, ...} =>
        exprContainsSubqueryOrNonDet value orelse exprContainsSubqueryOrNonDet low orelse exprContainsSubqueryOrNonDet high
    | Q.EInList {value, items, ...} =>
        exprContainsSubqueryOrNonDet value orelse List.exists exprContainsSubqueryOrNonDet items
    | Q.EInSelect _ => true
    | Q.EInTable _ => true
    | Q.ELike {value, pattern, escape, ...} =>
        exprContainsSubqueryOrNonDet value orelse exprContainsSubqueryOrNonDet pattern orelse
        (case escape of SOME es => exprContainsSubqueryOrNonDet es | NONE => false)
    | Q.EMatch {value, pattern, ...} =>
        exprContainsSubqueryOrNonDet value orelse exprContainsSubqueryOrNonDet pattern
    | Q.EIsNull {value, ...} => exprContainsSubqueryOrNonDet value
    | Q.ECast (x, _) => exprContainsSubqueryOrNonDet x
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of SOME oe => exprContainsSubqueryOrNonDet oe | NONE => false) orelse
        List.exists (fn (w, t) => exprContainsSubqueryOrNonDet w orelse exprContainsSubqueryOrNonDet t) whens orelse
        (case elseExpr of SOME ee => exprContainsSubqueryOrNonDet ee | NONE => false)
    | Q.ECall {name, args, filter, over, ...} =>
        let
          val ln = norm name
          val isNonDetFn =
            ln = "random" orelse ln = "randomblob" orelse
            ln = "changes" orelse ln = "total_changes" orelse
            ln = "last_insert_rowid" orelse
            ((ln = "date" orelse ln = "time" orelse ln = "datetime" orelse
              ln = "julianday" orelse ln = "unixepoch" orelse ln = "strftime") andalso
             let
               val timeArgs =
                 if ln = "strftime" then
                   (case args of _ :: rest => rest | [] => [])
                 else args
             in
               List.null timeArgs orelse
               (case timeArgs of
                  Q.ELiteral (SqliteValue.Text s) :: _ => norm s = "now"
                | _ => false)
             end)
        in
          isNonDetFn orelse Option.isSome over orelse
          List.exists exprContainsSubqueryOrNonDet args orelse
          (case filter of SOME f => exprContainsSubqueryOrNonDet f | NONE => false)
        end
    | Q.ESubquery _ => true
    | Q.EExists _ => true
    | Q.ERaise _ => true
    | Q.ETuple xs => List.exists exprContainsSubqueryOrNonDet xs

  fun isTupleExpr (ex : Q.expr) : bool =
    case ex of
      Q.ETuple _ => true
    | Q.ECollate (x, _) => isTupleExpr x
    | _ => false

  (* Check if expression `e` rejects NULLs on a given set of table aliases:
     i.e., if every column belonging to `aliases` evaluates to NULL, `e` MUST
     evaluate to FALSE or NULL (never TRUE / non-zero). *)
  fun exprRejectsAllNulls (e : Q.expr, aliases : StringSet.set, colsMap : StringSet.set,
                           leftCols : StringSet.set) : bool =
    let
      fun isRightCol {schema = _, table, column} =
        case table of
          SOME t => StringSet.member (aliases, norm t)
        | NONE =>
            let val cn = norm column
            in StringSet.member (colsMap, cn) andalso not (StringSet.member (leftCols, cn))
            end

      fun evalsToNullWhenRightNull ex =
        case ex of
          Q.EColumn cr => isRightCol cr
        | Q.ECollate (x, _) => evalsToNullWhenRightNull x
        | Q.EUnary (Q.OpPos, x) => evalsToNullWhenRightNull x
        | Q.EUnary (Q.OpNeg, x) => evalsToNullWhenRightNull x
        | Q.EUnary (Q.OpBitNot, x) => evalsToNullWhenRightNull x
        | Q.ECast (x, _) => evalsToNullWhenRightNull x
        | Q.EBinary (bop, l, r) =>
            (case bop of
               Q.OpIs => false
             | Q.OpIsNot => false
             | Q.OpAnd => false
             | Q.OpOr => false
             | _ =>
                 if isTupleExpr l orelse isTupleExpr r then false
                 else evalsToNullWhenRightNull l orelse evalsToNullWhenRightNull r)
        | _ => false

      fun rejects ex =
        case ex of
          Q.EBinary (Q.OpAnd, l, r) => rejects l orelse rejects r
        | Q.EBinary (Q.OpOr, l, r) => rejects l andalso rejects r
        | Q.EBinary (Q.OpIs, _, _) => false
        | Q.EBinary (Q.OpIsNot, _, _) => false
        | Q.EBinary (_, l, r) =>
            if isTupleExpr l orelse isTupleExpr r then false
            else evalsToNullWhenRightNull l orelse evalsToNullWhenRightNull r
        | Q.EIsNull {value, negated = true} => evalsToNullWhenRightNull value
        | Q.EIsNull {negated = false, ...} => false
        | Q.EBetween {value, negated = false, low, high} =>
            not (isTupleExpr value) andalso
            (evalsToNullWhenRightNull value orelse evalsToNullWhenRightNull low orelse evalsToNullWhenRightNull high)
        | Q.EInList {value, negated = false, items} =>
            (not (List.null items)) andalso not (isTupleExpr value) andalso evalsToNullWhenRightNull value
        | Q.ELike {value, negated = false, pattern, ...} =>
            evalsToNullWhenRightNull value orelse evalsToNullWhenRightNull pattern
        | Q.EMatch {value, negated = false, pattern, ...} =>
            evalsToNullWhenRightNull value orelse evalsToNullWhenRightNull pattern
        | _ => evalsToNullWhenRightNull ex
    in
      rejects e
    end

  fun resolveColInList (cs : out_col list, {schema, table, column} : {schema : string option, table : string option, column : string})
      : int option =
    let
      val ck = norm column
      fun matches (c : out_col) =
        let
          val scOk =
            case (schema, #schema c) of
              (NONE, _) => true
            | (SOME s1, SOME s2) => norm s1 = norm s2
            | (SOME _, NONE) => true
          val tblOk =
            case table of
              NONE => true
            | SOME t =>
                (case #table c of SOME ct => norm t = norm ct | NONE => false) orelse
                (case #origTable c of SOME ot => norm t = norm ot | NONE => false)
        in
          scOk andalso tblOk andalso norm (#name c) = ck
        end
      fun loop (xs, i) =
        case xs of
          [] => NONE
        | c :: rest => if matches c then SOME i else loop (rest, i + 1)
    in
      case loop (cs, 0) of
        SOME i => SOME i
      | NONE =>
          if isRowidName column then
            let
              fun findRid (xs, i) =
                case xs of
                  [] => NONE
                | c :: rest =>
                    let
                      val tblOk =
                        case table of
                          NONE => true
                        | SOME t =>
                            (case #table c of SOME ct => norm t = norm ct | NONE => false) orelse
                            (case #origTable c of SOME ot => norm t = norm ot | NONE => false)
                    in
                      if #isRowid c andalso tblOk then SOME i else findRid (rest, i + 1)
                    end
            in
              findRid (cs, 0)
            end
          else NONE
    end

  (* ====================================================================== *)
  (* Table / Relation Abstraction & Access-Path Selection                   *)
  (* ====================================================================== *)

  datatype rel_source =
      SrcBase of
        {schema : string option,
         table : S.table_info,
         alias : string option,
         indexedBy : string option,
         notIndexed : bool,
         vtabArgs : Q.expr list}
    | SrcOp of
        {alias : string option,
         subOp : phys_op,
         estRows : real,
         estCost : real}

  type rel_entry =
    {relId : int,
     alias : string option,
     origName : string option,
     cols : out_col list,
     source : rel_source}

  fun tableOutCols (schemaOpt : string option, tbl : S.table_info, aliasOpt : string option) : out_col list =
    let
      val effAlias = Option.getOpt (aliasOpt, #name tbl)
      val baseCols =
        List.map (fn (c : S.column_info) =>
          {schema = schemaOpt,
           table = SOME effAlias,
           origTable = SOME (#name tbl),
           name = #name c,
           affinity = SOME (#affinity c),
           collation = SOME (#collation c),
           isRowid = false,
           hidden = #hidden c}) (#columns tbl)
      val needExtraRowid = not (#withoutRowid tbl)
    in
      if needExtraRowid then
        baseCols @
        [{schema = schemaOpt,
          table = SOME effAlias,
          origTable = SOME (#name tbl),
          name = "__rowid__",
          affinity = SOME SqliteValue.AffinityInteger,
          collation = SOME "BINARY",
          isRowid = true,
          hidden = true}]
      else baseCols
    end

  fun colBelongsToRel (rel : rel_entry, cr : {schema : string option, table : string option, column : string}) : bool =
    Option.isSome (resolveColInList (#cols rel, cr))

  fun exprOnlyRefsRelsWithCat (catOpt : S.catalog option, e : Q.expr,
                               rels : rel_entry list, allRels : rel_entry list) : bool =
    let
      val refs = exprColRefsWithCat (catOpt, e)
      fun resolvesInGroup cr = List.exists (fn r => colBelongsToRel (r, cr)) rels
      fun resolvesAnywhere cr = List.exists (fn r => colBelongsToRel (r, cr)) allRels
    in
      List.all (fn cr => resolvesInGroup cr orelse not (resolvesAnywhere cr)) refs
    end

  fun exprOnlyRefsRels (e : Q.expr, rels : rel_entry list, allRels : rel_entry list) : bool =
    exprOnlyRefsRelsWithCat (NONE, e, rels, allRels)

  fun exprRefsRelWithCat (catOpt : S.catalog option, e : Q.expr, rel : rel_entry) : bool =
    List.exists (fn cr => colBelongsToRel (rel, cr)) (exprColRefsWithCat (catOpt, e))

  fun exprRefsRel (e : Q.expr, rel : rel_entry) : bool =
    exprRefsRelWithCat (NONE, e, rel)

  fun stripCollate (e : Q.expr) : Q.expr * string option =
    case e of
      Q.ECollate (inner, c) =>
        let val (b, _) = stripCollate inner
        in (b, SOME c)
        end
    | _ => (e, NONE)

  fun resolveTableColIdx (rel : rel_entry, tbl : S.table_info, e : Q.expr) : int option * string option =
    let
      val (base, explColl) = stripCollate e
    in
      case base of
        Q.EColumn cr =>
          if colBelongsToRel (rel, cr) then
            let
              val cNorm = norm (#column cr)
              fun findIdx (cs, i) =
                case cs of
                  [] => NONE
                | (c : S.column_info) :: rest =>
                    if norm (#name c) = cNorm then SOME (i, Option.getOpt (explColl, #collation c))
                    else findIdx (rest, i + 1)
            in
              case findIdx (#columns tbl, 0) of
                SOME (i, coll) => (SOME i, SOME coll)
              | NONE =>
                  if (isRowidName (#column cr) orelse cNorm = "__rowid__")
                     andalso not (#withoutRowid tbl) then
                    (SOME ~1, SOME "BINARY") (* ~1 denotes implicit rowid *)
                  else (NONE, NONE)
            end
          else (NONE, NONE)
      | _ => (NONE, NONE)
    end

  fun exprEqIgnoringAlias (a : Q.expr, b : Q.expr) : bool =
    case (a, b) of
      (Q.EColumn c1, Q.EColumn c2) => norm (#column c1) = norm (#column c2)
    | (Q.ELiteral v1, Q.ELiteral v2) =>
        SqliteValue.storageClass v1 = SqliteValue.storageClass v2 andalso
        SqliteValue.compare (v1, v2) = EQUAL
    | (Q.EParam p1, Q.EParam p2) => p1 = p2
    | (Q.ECollate (x1, c1), Q.ECollate (x2, c2)) =>
        Ascii.toUpper c1 = Ascii.toUpper c2 andalso exprEqIgnoringAlias (x1, x2)
    | (Q.ECall {name = n1, args = args1, star = s1, distinct = d1, filter = f1, over = o1},
       Q.ECall {name = n2, args = args2, star = s2, distinct = d2, filter = f2, over = o2}) =>
        norm n1 = norm n2 andalso s1 = s2 andalso d1 = d2 andalso
        not (Option.isSome f1) andalso not (Option.isSome f2) andalso
        not (Option.isSome o1) andalso not (Option.isSome o2) andalso
        List.length args1 = List.length args2 andalso
        ListPair.all exprEqIgnoringAlias (args1, args2)
    | (Q.EBinary (op1, l1, r1), Q.EBinary (op2, l2, r2)) =>
        op1 = op2 andalso exprEqIgnoringAlias (l1, l2) andalso exprEqIgnoringAlias (r1, r2)
    | (Q.EUnary (u1, x1), Q.EUnary (u2, x2)) =>
        u1 = u2 andalso exprEqIgnoringAlias (x1, x2)
    | (Q.ECast (x1, t1), Q.ECast (x2, t2)) =>
        Ascii.toUpper t1 = Ascii.toUpper t2 andalso exprEqIgnoringAlias (x1, x2)
    | (Q.EMatch {value = v1, negated = n1, pattern = p1, matchOp = m1},
       Q.EMatch {value = v2, negated = n2, pattern = p2, matchOp = m2}) =>
        n1 = n2 andalso Ascii.toUpper m1 = Ascii.toUpper m2 andalso
        exprEqIgnoringAlias (v1, v2) andalso exprEqIgnoringAlias (p1, p2)
    | (Q.ELike {value = v1, negated = n1, pattern = p1, escape = e1, isGlob = g1},
       Q.ELike {value = v2, negated = n2, pattern = p2, escape = e2, isGlob = g2}) =>
        n1 = n2 andalso g1 = g2 andalso
        exprEqIgnoringAlias (v1, v2) andalso exprEqIgnoringAlias (p1, p2) andalso
        (case (e1, e2) of
           (NONE, NONE) => true
         | (SOME x1, SOME x2) => exprEqIgnoringAlias (x1, x2)
         | _ => false)
    | (Q.EBetween {value = v1, negated = n1, low = l1, high = h1},
       Q.EBetween {value = v2, negated = n2, low = l2, high = h2}) =>
        n1 = n2 andalso exprEqIgnoringAlias (v1, v2) andalso
        exprEqIgnoringAlias (l1, l2) andalso exprEqIgnoringAlias (h1, h2)
    | (Q.EIsNull {value = v1, negated = n1}, Q.EIsNull {value = v2, negated = n2}) =>
        n1 = n2 andalso exprEqIgnoringAlias (v1, v2)
    | (Q.EInList {value = v1, negated = n1, items = it1},
       Q.EInList {value = v2, negated = n2, items = it2}) =>
        n1 = n2 andalso List.length it1 = List.length it2 andalso
        exprEqIgnoringAlias (v1, v2) andalso ListPair.all exprEqIgnoringAlias (it1, it2)
    | (Q.ETuple xs1, Q.ETuple xs2) =>
        List.length xs1 = List.length xs2 andalso ListPair.all exprEqIgnoringAlias (xs1, xs2)
    | _ => false

  fun exprMatchesIndexCol (rel : rel_entry, tbl : S.table_info, ic : S.index_col_info, e : Q.expr)
      : (string * SqliteValue.affinity option) option =
    let
      val (base, explColl) = stripCollate e
      val effColl = Option.getOpt (explColl, #collation ic)
    in
      case #colIdx ic of
        SOME ci =>
          let
            val col = Option.valOf (SqliteUtil.listNthOpt (#columns tbl, ci))
            val (gotIdx, gotCollOpt) = resolveTableColIdx (rel, tbl, base)
            val actualColl = Option.getOpt (explColl, Option.getOpt (gotCollOpt, #collation col))
          in
            if gotIdx = SOME ci andalso Ascii.toUpper actualColl = Ascii.toUpper (#collation ic) then
              SOME (#collation ic, SOME (#affinity col))
            else NONE
          end
      | NONE =>
          (case #expr ic of
             SOME ixExpr =>
               let
                 val (ixBase, _) = stripCollate ixExpr
                 val refsBelong = List.all (fn cr => colBelongsToRel (rel, cr)) (exprColRefs base)
               in
                 if refsBelong andalso exprEqIgnoringAlias (base, ixBase) andalso
                    Ascii.toUpper effColl = Ascii.toUpper (#collation ic) then
                   SOME (#collation ic, NONE)
                 else NONE
               end
           | NONE => NONE)
    end

  fun canUsePartialIndex (rel : rel_entry, idx : S.index_info, usablePreds : Q.expr list) : bool =
    case #partialWhere idx of
      NONE => true
    | SOME pw =>
        let
          val pwConjs = splitConjuncts pw
        in
          List.all (fn pc =>
            List.exists (fn up =>
              List.all (fn cr => colBelongsToRel (rel, cr)) (exprColRefs up) andalso
              exprEqIgnoringAlias (pc, up)) usablePreds) pwConjs
        end

  fun flipBinCmp (bop : Q.bin_op) : Q.bin_op =
    case bop of
      Q.OpLt => Q.OpGt
    | Q.OpLe => Q.OpGe
    | Q.OpGt => Q.OpLt
    | Q.OpGe => Q.OpLe
    | other => other

  (* Extract candidate atomic conditions from a list of conjunctive predicates *)
  datatype atomic_cond =
      AtomEq of {lhs : Q.expr, rhs : Q.expr, eqKind : eq_kind}
    | AtomRange of {lhs : Q.expr, bop : Q.bin_op, rhs : Q.expr}
    | AtomInList of {lhs : Q.expr, items : Q.expr list}
    | AtomMatch of {lhs : Q.expr, rhs : Q.expr, cOp : SqliteVtab.constraint_op}

  fun isVtabMatchOnRel (rel : rel_entry, lhs : Q.expr) : bool =
    case (#source rel, lhs) of
      (SrcBase {table, ...}, Q.EColumn {table = NONE, column, ...}) =>
        Option.isSome (#virtualModule table) andalso
        (norm column = norm (#name table) orelse
         (case #alias rel of SOME a => norm column = norm a | NONE => false))
    | _ => false

  fun extractAtomicConds (rel : rel_entry, availOuterRels : rel_entry list,
                          allRels : rel_entry list, preds : Q.expr list) : (atomic_cond * Q.expr) list =
    let
      val allowed = rel :: availOuterRels
      fun rhsAllowed rhs =
        not (exprRefsRel (rhs, rel)) andalso
        not (exprContainsSubqueryOrNonDet rhs) andalso
        exprOnlyRefsRels (rhs, availOuterRels, allRels)
      fun lhsIsRelCol lhs =
        exprRefsRel (lhs, rel) andalso exprOnlyRefsRels (lhs, [rel], allRels)
      fun onePred (p : Q.expr) : (atomic_cond * Q.expr) list =
        case p of
          Q.EBinary (bop, l, r) =>
            (case bop of
               Q.OpEq =>
                 if lhsIsRelCol l andalso rhsAllowed r then
                   [(AtomEq {lhs = l, rhs = r, eqKind = EqNormal}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then
                   [(AtomEq {lhs = r, rhs = l, eqKind = EqNormal}, p)]
                 else []
             | Q.OpIs =>
                 if lhsIsRelCol l andalso rhsAllowed r then
                   [(AtomEq {lhs = l, rhs = r, eqKind = EqIs}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then
                   [(AtomEq {lhs = r, rhs = l, eqKind = EqIs}, p)]
                 else []
             | Q.OpLt =>
                 if lhsIsRelCol l andalso rhsAllowed r then [(AtomRange {lhs = l, bop = Q.OpLt, rhs = r}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then [(AtomRange {lhs = r, bop = Q.OpGt, rhs = l}, p)]
                 else []
             | Q.OpLe =>
                 if lhsIsRelCol l andalso rhsAllowed r then [(AtomRange {lhs = l, bop = Q.OpLe, rhs = r}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then [(AtomRange {lhs = r, bop = Q.OpGe, rhs = l}, p)]
                 else []
             | Q.OpGt =>
                 if lhsIsRelCol l andalso rhsAllowed r then [(AtomRange {lhs = l, bop = Q.OpGt, rhs = r}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then [(AtomRange {lhs = r, bop = Q.OpLt, rhs = l}, p)]
                 else []
             | Q.OpGe =>
                 if lhsIsRelCol l andalso rhsAllowed r then [(AtomRange {lhs = l, bop = Q.OpGe, rhs = r}, p)]
                 else if lhsIsRelCol r andalso rhsAllowed l then [(AtomRange {lhs = r, bop = Q.OpLe, rhs = l}, p)]
                 else []
             | _ => [])
        | Q.EIsNull {value, negated = false} =>
            if lhsIsRelCol value then
              [(AtomEq {lhs = value, rhs = Q.ELiteral SqliteValue.Null, eqKind = EqIs}, p)]
            else []
        | Q.EBetween {value, negated = false, low, high} =>
            if lhsIsRelCol value andalso rhsAllowed low andalso rhsAllowed high then
              [(AtomRange {lhs = value, bop = Q.OpGe, rhs = low}, p),
               (AtomRange {lhs = value, bop = Q.OpLe, rhs = high}, p)]
            else []
        | Q.EInList {value, negated = false, items} =>
            if (not (List.null items)) andalso lhsIsRelCol value andalso
               List.all (fn it => not (exprRefsRel (it, rel)) andalso
                                  not (exprContainsSubqueryOrNonDet it) andalso
                                  exprOnlyRefsRels (it, allowed, allRels)) items
            then
              [(AtomInList {lhs = value, items = items}, p)]
            else []
        | Q.EMatch {value, negated = false, pattern, matchOp} =>
            let val uOp = Ascii.toUpper matchOp
            in
              if uOp = "MATCH" andalso rhsAllowed pattern andalso
                 (lhsIsRelCol value orelse isVtabMatchOnRel (rel, value))
              then
                [(AtomMatch {lhs = value, rhs = pattern, cOp = SqliteVtab.Match}, p)]
              else if uOp = "REGEXP" andalso rhsAllowed pattern andalso lhsIsRelCol value then
                [(AtomMatch {lhs = value, rhs = pattern, cOp = SqliteVtab.Regexp}, p)]
              else []
            end
        | Q.ELike {value, negated = false, pattern, escape = NONE, isGlob} =>
            if rhsAllowed pattern andalso lhsIsRelCol value then
              [(AtomMatch {lhs = value, rhs = pattern,
                           cOp = if isGlob then SqliteVtab.Glob else SqliteVtab.Like}, p)]
            else []
        | _ => []
    in
      List.concat (List.map onePred preds)
    end

  fun isTableRowidExpr (rel : rel_entry, tbl : S.table_info, e : Q.expr) : bool =
    if #withoutRowid tbl then false
    else
      case resolveTableColIdx (rel, tbl, e) of
        (SOME ~1, _) => true
      | (SOME ci, _) => #integerPkCol tbl = SOME ci
      | (NONE, _) => false

  fun eqpTableName (tbl : S.table_info, aliasOpt : string option) : string =
    case aliasOpt of
      NONE => #name tbl
    | SOME al =>
        if norm al = norm (#name tbl) then #name tbl
        else #name tbl ^ " AS " ^ al

  fun condDescForRange (colNames : string list, range : index_range_spec) : string =
    let
      val colVec = Vector.fromList colNames
      val nCols = Vector.length colVec
      val eqParts =
        List.map (fn (t : eq_key_term) =>
          let
            val cn = if #colPos t < nCols then Vector.sub (colVec, #colPos t) else "?"
            val opS = case #eqKind t of EqNormal => "=?" | EqIs => " IS ?"
          in
            cn ^ opS
          end) (#eqPrefix range)
      val rangeParts =
        case #rangeCol range of
          NONE => []
        | SOME rc =>
            let
              val cn = if rc < nCols then Vector.sub (colVec, rc) else "?"
              val lPart =
                case #lowBound range of
                  NONE => []
                | SOME b => [cn ^ (case #kind b of BoundIncl => ">=?" | BoundExcl => ">?")]
              val hPart =
                case #highBound range of
                  NONE => []
                | SOME b => [cn ^ (case #kind b of BoundIncl => "<=?" | BoundExcl => "<?")]
            in
              lPart @ hPart
            end
    in
      String.concatWith " AND " (eqParts @ rangeParts)
    end

  fun condDescForRowidRange (colName : string, r : rowid_range_spec) : string =
    let
      val lPart =
        case #lowBound r of
          NONE => []
        | SOME b => [colName ^ (case #kind b of BoundIncl => ">=?" | BoundExcl => ">?")]
      val hPart =
        case #highBound r of
          NONE => []
        | SOME b => [colName ^ (case #kind b of BoundIncl => "<=?" | BoundExcl => "<?")]
    in
      String.concatWith " AND " (lPart @ hPart)
    end

  fun indexColNames (tbl : S.table_info, idx : S.index_info) : string list =
    let val colVec = Vector.fromList (#columns tbl)
    in
      List.map (fn (ic : S.index_col_info) =>
        case #colIdx ic of
          SOME ci => #name (Vector.sub (colVec, ci))
        | NONE => "<expr>") (#cols idx)
    end

  fun indexCanSatisfyOrder (rel : rel_entry, tbl : S.table_info, idx : S.index_info,
                            eqPrefixLen : int, orderTerms : sort_key list)
      : scan_dir option =
    if List.null orderTerms then SOME ScanAsc
    else
      let
        (* Skip leading index columns fixed by equality *)
        val remIdxCols = List.drop (#cols idx, Int.min (eqPrefixLen, List.length (#cols idx)))
        fun check (dir : scan_dir, icList : S.index_col_info list, okList : sort_key list) : bool =
          case okList of
            [] => true
          | sk :: okRest =>
              (case icList of
                 [] =>
                   (* If only 1 remaining order term and it's rowid for rowid table *)
                   (case (okRest, not (#withoutRowid tbl) andalso isTableRowidExpr (rel, tbl, #expr sk)) of
                      ([], true) =>
                        let
                          val wantDesc = (#order sk = Q.Desc)
                          val dirIsDesc = (dir = ScanDesc)
                        in
                          wantDesc = dirIsDesc
                        end
                    | _ => false)
               | ic :: icRest =>
                   (case exprMatchesIndexCol (rel, tbl, ic, #expr sk) of
                      NONE => false
                    | SOME (coll, _) =>
                        if Ascii.toUpper coll <> Ascii.toUpper (#collation sk) then false
                        else
                          let
                            val icDesc = (#order ic = Q.Desc)
                            val effDesc = if dir = ScanDesc then not icDesc else icDesc
                            val wantDesc = (#order sk = Q.Desc)
                            val nullsOk =
                              case #nulls sk of
                                NONE => true
                              | SOME Q.NullsFirst => not wantDesc
                              | SOME Q.NullsLast => wantDesc
                          in
                            effDesc = wantDesc andalso nullsOk andalso check (dir, icRest, okRest)
                          end))
      in
        if check (ScanAsc, remIdxCols, orderTerms) then SOME ScanAsc
        else if check (ScanDesc, remIdxCols, orderTerms) then SOME ScanDesc
        else NONE
      end

  fun rowidCanSatisfyOrder (rel : rel_entry, tbl : S.table_info, orderTerms : sort_key list)
      : scan_dir option =
    if #withoutRowid tbl orelse List.null orderTerms then NONE
    else
      case orderTerms of
        [sk] =>
          if isTableRowidExpr (rel, tbl, #expr sk) then
            let
              val wantDesc = (#order sk = Q.Desc)
              val nullsOk =
                case #nulls sk of
                  NONE => true
                | SOME Q.NullsFirst => not wantDesc
                | SOME Q.NullsLast => wantDesc
            in
              if nullsOk then SOME (if wantDesc then ScanDesc else ScanAsc) else NONE
            end
          else NONE
      | _ => NONE

  fun indexIsCovering (rel : rel_entry, tbl : S.table_info, idx : S.index_info,
                       neededCols : int list) : bool =
    if #withoutRowid tbl andalso #isPrimaryKey idx then true
    else
      let
        val _ = rel
        fun colCovered (ci : int) : bool =
          if not (#withoutRowid tbl) andalso #integerPkCol tbl = SOME ci then true
          else if #withoutRowid tbl andalso
                  List.exists (fn (pkc, _, _) => pkc = ci) (S.tablePrimaryKeyCols tbl) then true
          else
            List.exists (fn (ic : S.index_col_info) => #colIdx ic = SOME ci) (#cols idx)
      in
        List.all colCovered neededCols
      end

  type access_candidate =
    {planOp : phys_op,
     cost : real,
     estRows : real,
     orderSatisfied : bool,
     eqpDetail : string,
     eqpChildren : string list}

  fun tableRowEstimate (statsMap : table_stats StringMap.map, tbl : S.table_info) : real =
    case StringMap.find (statsMap, norm (#name tbl)) of
      SOME ts => #rowCount ts
    | NONE => 1000.0

  fun indexPrefixEstimate (statsMap : table_stats StringMap.map,
                           tbl : S.table_info, idx : S.index_info, prefixLen : int, totalRows : real) : real =
    let
      val fallback =
        if prefixLen <= 0 then totalRows
        else if #unique idx andalso prefixLen >= List.length (#cols idx) then 1.0
        else Real.max (2.0, totalRows / Math.pow (10.0, Real.fromInt prefixLen))
    in
      case StringMap.find (statsMap, norm (#name tbl)) of
        NONE => fallback
      | SOME ts =>
          (case StringMap.find (#idxStats ts, norm (#name idx)) of
             SOME nums =>
               if prefixLen <= 0 then totalRows
               else Option.getOpt (SqliteUtil.listNthOpt (nums, prefixLen), fallback)
           | NONE => fallback)
    end

  fun bestAccessPathForTableInner
        (allowOrUnion : bool,
         {ctx : plan_ctx,
          statsMap : table_stats StringMap.map,
          rel : rel_entry,
          schema : string option,
          tbl : S.table_info,
          alias : string option,
          indexedBy : string option,
          notIndexed : bool,
          vtabArgs : Q.expr list,
          availOuterRels : rel_entry list,
          allRels : rel_entry list,
          usablePreds : Q.expr list,
          neededTableCols : int list,
          orderTerms : sort_key list})
      : access_candidate =
    let
      val cols = #cols rel
      val residualAll = combineConjuncts usablePreds
      val totalRows = tableRowEstimate (statsMap, tbl)
      val dispName = eqpTableName (tbl, alias)
    in
      (* Virtual Table Scan *)
      case #virtualModule tbl of
        SOME (modName, modArgs) =>
          let
            val (idxNum, idxStr, argExprs, estCost, estRows, ordOk, resOpt) =
              case #vtabBestIndex ctx of
                NONE => (0, "", vtabArgs, totalRows, totalRows, false, residualAll)
              | SOME bestIdxFn =>
                  let
                    val atomics = extractAtomicConds (rel, availOuterRels, allRels, usablePreds)
                    fun cOpOf (AtomEq {eqKind = EqNormal, ...}) = SOME SqliteVtab.Eq
                      | cOpOf (AtomEq {eqKind = EqIs, rhs = Q.ELiteral SqliteValue.Null, ...}) = SOME SqliteVtab.IsNull
                      | cOpOf (AtomEq {eqKind = EqIs, ...}) = SOME SqliteVtab.Is
                      | cOpOf (AtomRange {bop = Q.OpGt, ...}) = SOME SqliteVtab.Gt
                      | cOpOf (AtomRange {bop = Q.OpGe, ...}) = SOME SqliteVtab.Ge
                      | cOpOf (AtomRange {bop = Q.OpLt, ...}) = SOME SqliteVtab.Lt
                      | cOpOf (AtomRange {bop = Q.OpLe, ...}) = SOME SqliteVtab.Le
                      | cOpOf (AtomMatch {cOp, ...}) = SOME cOp
                      | cOpOf _ = NONE
                    val hiddenColIndices : int list =
                      let
                        fun lp ([], _, acc) = List.rev acc
                          | lp ((c : S.column_info) :: cr, i, acc) =
                              lp (cr, i + 1, if #hidden c then i :: acc else acc)
                      in
                        lp (#columns tbl, 0, [])
                      end
                    fun colIdxOfExpr ex =
                      case resolveTableColIdx (rel, tbl, ex) of
                        (SOME ci, _) => SOME ci
                      | (NONE, _) =>
                          if isVtabMatchOnRel (rel, ex) then
                            case hiddenColIndices of
                              h :: _ => SOME h
                            | [] => SOME 0
                          else NONE
                    val vtabArgCs =
                      let
                        fun argUsable argE =
                          not (exprRefsRel (argE, rel)) andalso
                          not (exprContainsSubqueryOrNonDet argE) andalso
                          exprOnlyRefsRelsWithCat (SOME (#catalog ctx), argE, availOuterRels, allRels)
                        fun mapArgs ([], _) = []
                          | mapArgs (_, []) = []
                          | mapArgs (ae :: ar, hci :: hr) =
                              ({col = hci, cOp = SqliteVtab.Eq, usable = argUsable ae},
                               ae, NONE : Q.expr option) :: mapArgs (ar, hr)
                      in
                        mapArgs (vtabArgs, hiddenColIndices)
                      end
                    val whereCs =
                      List.mapPartial (fn (ac, origP) =>
                        case (ac, cOpOf ac) of
                          (AtomEq {lhs, rhs, ...}, SOME cop) =>
                            (case colIdxOfExpr lhs of
                               SOME ci => SOME ({col = ci, cOp = cop, usable = true}, rhs, SOME origP)
                             | NONE => NONE)
                        | (AtomRange {lhs, rhs, ...}, SOME cop) =>
                            (case colIdxOfExpr lhs of
                               SOME ci => SOME ({col = ci, cOp = cop, usable = true}, rhs, SOME origP)
                             | NONE => NONE)
                        | (AtomMatch {lhs, rhs, ...}, SOME cop) =>
                            (case colIdxOfExpr lhs of
                               SOME ci => SOME ({col = ci, cOp = cop, usable = true}, rhs, SOME origP)
                             | NONE => NONE)
                        | _ => NONE) atomics
                    val mappedCs = vtabArgCs @ whereCs
                    val vOrd =
                      List.mapPartial (fn (sk : sort_key) =>
                        case colIdxOfExpr (#expr sk) of
                          SOME ci => SOME {col = ci, desc = (#order sk = Q.Desc)}
                        | NONE => NONE) orderTerms
                    val ordCons =
                      if List.length vOrd = List.length orderTerms andalso not (List.null vOrd) then vOrd
                      else []
                    val colMask =
                      List.foldl (fn (ci, w) =>
                        if ci >= 0 andalso ci < 63 then Word64.orb (w, Word64.<< (0w1, Word.fromInt ci))
                        else Word64.orb (w, Word64.<< (0w1, 0w63))) 0w0 neededTableCols
                    val info : SqliteVtab.index_info =
                      {constraints = List.map #1 mappedCs,
                       orderBy = ordCons,
                       colUsed = colMask}
                    val planRes = bestIdxFn (modName, modArgs, info)
                    val paired = ListPair.zip (mappedCs, #usage planRes)
                    val argvItems =
                      List.mapPartial (fn ((_, rhs, _), u : SqliteVtab.constraint_usage) =>
                        case #argvIndex u of
                          SOME ai => SOME (ai, rhs)
                        | NONE => NONE) paired
                    val sortedArgv =
                      ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) argvItems
                    val omittedPreds =
                      List.mapPartial (fn ((_, _, origPOpt), u : SqliteVtab.constraint_usage) =>
                        if #omit u then origPOpt else NONE) paired
                    val remPreds =
                      List.filter (fn p => not (List.exists (fn opP => exprEqIgnoringAlias (p, opP)) omittedPreds))
                        usablePreds
                  in
                    (#idxNum planRes,
                     #idxStr planRes,
                     List.map #2 sortedArgv,
                     #estimatedCost planRes,
                     Real.max (1.0, Real.fromLargeInt (Int64.toLarge (#estimatedRows planRes))),
                     #orderByConsumed planRes andalso (List.length vOrd = List.length orderTerms),
                     combineConjuncts remPreds)
                  end
          in
            {planOp = VtabScan
               {schema = schema, table = tbl, alias = alias, args = vtabArgs,
                idxNum = idxNum, idxStr = idxStr, argExprs = argExprs,
                residual = resOpt, cols = cols},
             cost = estCost,
             estRows = estRows,
             orderSatisfied = ordOk,
             eqpDetail = "SCAN " ^ dispName ^ " VIRTUAL TABLE INDEX " ^
                         Int.toString idxNum ^ ":" ^ idxStr,
             eqpChildren = []}
          end
      | NONE =>
      let
        val atomics = extractAtomicConds (rel, availOuterRels, allRels, usablePreds)

        (* 1. Candidate: Full TableScan (respecting WITHOUT ROWID or TableTree) *)
        val tableScanCand : access_candidate option =
          if Option.isSome indexedBy then NONE
          else
            let
              val ordDirOpt = rowidCanSatisfyOrder (rel, tbl, orderTerms)
              val dir = Option.getOpt (ordDirOpt, ScanAsc)
              val ordSat = Option.isSome ordDirOpt
              val sel = if List.null usablePreds then 1.0 else 0.5
            in
              SOME
                {planOp = TableScan
                   {schema = schema, table = tbl, alias = alias, dir = dir,
                    residual = residualAll, cols = cols},
                 cost = totalRows,
                 estRows = Real.max (1.0, totalRows * sel),
                 orderSatisfied = ordSat,
                 eqpDetail = "SCAN " ^ dispName,
                 eqpChildren = []}
            end

        (* 2. Candidate: RowidSeek / RowidRangeSeek / RowidInSeek *)
        val rowidCands : access_candidate list =
          if #withoutRowid tbl orelse Option.isSome indexedBy then []
          else
            let
              val rowidLabel =
                case #integerPkCol tbl of
                  SOME ci => #name (Option.valOf (SqliteUtil.listNthOpt (#columns tbl, ci)))
                | NONE => "rowid"
              val eqTerms =
                List.mapPartial (fn (ac, origP) =>
                  case ac of
                    AtomEq {lhs, rhs, eqKind = EqNormal} =>
                      if isTableRowidExpr (rel, tbl, lhs) then SOME (rhs, origP) else NONE
                  | _ => NONE) atomics
              val rangeTerms =
                List.mapPartial (fn (ac, origP) =>
                  case ac of
                    AtomRange {lhs, bop, rhs} =>
                      if isTableRowidExpr (rel, tbl, lhs) then SOME (bop, rhs, origP) else NONE
                  | _ => NONE) atomics
              val inTerms =
                List.mapPartial (fn (ac, origP) =>
                  case ac of
                    AtomInList {lhs, items} =>
                      if isTableRowidExpr (rel, tbl, lhs) then SOME (items, origP) else NONE
                  | _ => NONE) atomics

              val seekCand =
                case eqTerms of
                  (keyE, _) :: _ =>
                    [ {planOp = RowidSeek
                         {schema = schema, table = tbl, alias = alias,
                          keyExpr = keyE, residual = residualAll, cols = cols},
                       cost = 2.0,
                       estRows = 1.0,
                       orderSatisfied = true,
                       eqpDetail = "SEARCH " ^ dispName ^ " USING INTEGER PRIMARY KEY (" ^
                                   rowidLabel ^ "=?)",
                       eqpChildren = []} ]
                | [] => []

              val rangeCand =
                if List.null rangeTerms then []
                else
                  let
                    val lowOpt =
                      List.foldl (fn ((bop, rhs, _), acc) =>
                        case bop of
                          Q.OpGt => SOME {expr = rhs, kind = BoundExcl, affinity = SOME SqliteValue.AffinityInteger, collation = "BINARY"}
                        | Q.OpGe => SOME {expr = rhs, kind = BoundIncl, affinity = SOME SqliteValue.AffinityInteger, collation = "BINARY"}
                        | _ => acc) NONE rangeTerms
                    val highOpt =
                      List.foldl (fn ((bop, rhs, _), acc) =>
                        case bop of
                          Q.OpLt => SOME {expr = rhs, kind = BoundExcl, affinity = SOME SqliteValue.AffinityInteger, collation = "BINARY"}
                        | Q.OpLe => SOME {expr = rhs, kind = BoundIncl, affinity = SOME SqliteValue.AffinityInteger, collation = "BINARY"}
                        | _ => acc) NONE rangeTerms
                    val ordDirOpt = rowidCanSatisfyOrder (rel, tbl, orderTerms)
                    val dir = Option.getOpt (ordDirOpt, ScanAsc)
                    val rng : rowid_range_spec =
                      {lowBound = lowOpt, highBound = highOpt, desc = (dir = ScanDesc)}
                    val sel =
                      case (lowOpt, highOpt) of
                        (SOME _, SOME _) => 0.10
                      | _ => 0.25
                    val estR = Real.max (1.0, totalRows * sel)
                  in
                    [ {planOp = RowidRangeSeek
                         {schema = schema, table = tbl, alias = alias,
                          range = rng, residual = residualAll, cols = cols},
                       cost = 4.0 + estR,
                       estRows = estR,
                       orderSatisfied = Option.isSome ordDirOpt orelse List.null orderTerms,
                       eqpDetail = "SEARCH " ^ dispName ^ " USING INTEGER PRIMARY KEY (" ^
                                   condDescForRowidRange (rowidLabel, rng) ^ ")",
                       eqpChildren = []} ]
                  end

              val inCand =
                case inTerms of
                  (items, _) :: _ =>
                    let val k = Real.fromInt (List.length items)
                    in
                      [ {planOp = RowidInSeek
                           {schema = schema, table = tbl, alias = alias,
                            items = items, residual = residualAll, cols = cols},
                         cost = 2.0 * k,
                         estRows = k,
                         orderSatisfied = false,
                         eqpDetail = "SEARCH " ^ dispName ^ " USING INTEGER PRIMARY KEY (" ^
                                     rowidLabel ^ "=?)",
                         eqpChildren = []} ]
                    end
                | [] => []
            in
              seekCand @ rangeCand @ inCand
            end

        (* 3. Candidates: Indexes (Covering, Range/Equality, IN-list, Full Index Scan for ORDER BY) *)
        val eligibleIndexes : S.index_info list =
          if notIndexed then
            if Option.isSome indexedBy then raise PlanError "cannot combine INDEXED BY and NOT INDEXED"
            else []
          else
            case indexedBy of
              SOME ixName =>
                (case List.find (fn (ix : S.index_info) => norm (#name ix) = norm ixName) (#indexes tbl) of
                   NONE => raise PlanError ("no such index: " ^ ixName)
                 | SOME ix =>
                     if canUsePartialIndex (rel, ix, usablePreds) then [ix]
                     else raise PlanError ("cannot use index: " ^ ixName))
            | NONE =>
                List.filter (fn ix => canUsePartialIndex (rel, ix, usablePreds)) (#indexes tbl)

        fun candsForIndex (idx : S.index_info) : access_candidate list =
          let
            val idxCols = #cols idx
            val k = List.length idxCols
            val colNames = indexColNames (tbl, idx)
            val colNameVec = Vector.fromList colNames
            val idxColVec = Vector.fromList idxCols
            val covering = indexIsCovering (rel, tbl, idx, neededTableCols)

            (* Match contiguous equality prefix from col 0 *)
            fun matchEqPrefix (pos : int, acc : eq_key_term list) : eq_key_term list =
              if pos >= k then List.rev acc
              else
                let
                  val ic = Vector.sub (idxColVec, pos)
                  fun findEq [] = NONE
                    | findEq ((AtomEq {lhs, rhs, eqKind}, _) :: rest) =
                        (case exprMatchesIndexCol (rel, tbl, ic, lhs) of
                           SOME (coll, aff) =>
                             SOME {colPos = pos, expr = rhs, eqKind = eqKind,
                                   affinity = aff, collation = coll}
                         | NONE => findEq rest)
                    | findEq (_ :: rest) = findEq rest
                in
                  case findEq atomics of
                    SOME term => matchEqPrefix (pos + 1, term :: acc)
                  | NONE => List.rev acc
                end

            val eqPrefix = matchEqPrefix (0, [])
            val eqLen = List.length eqPrefix

            (* Check for range bound on column eqLen *)
            val rangeBoundsOpt : (int * range_bound option * range_bound option) option =
              if eqLen >= k then NONE
              else
                let
                  val ic = Vector.sub (idxColVec, eqLen)
                  val matches =
                    List.mapPartial (fn (ac, _) =>
                      case ac of
                        AtomRange {lhs, bop, rhs} =>
                          (case exprMatchesIndexCol (rel, tbl, ic, lhs) of
                             SOME (coll, aff) => SOME (bop, rhs, coll, aff)
                           | NONE => NONE)
                      | _ => NONE) atomics
                in
                  if List.null matches then NONE
                  else
                    let
                      val lowOpt =
                        List.foldl (fn ((bop, rhs, coll, aff), acc) =>
                          case bop of
                            Q.OpGt => SOME {expr = rhs, kind = BoundExcl, affinity = aff, collation = coll}
                          | Q.OpGe => SOME {expr = rhs, kind = BoundIncl, affinity = aff, collation = coll}
                          | _ => acc) NONE matches
                      val highOpt =
                        List.foldl (fn ((bop, rhs, coll, aff), acc) =>
                          case bop of
                            Q.OpLt => SOME {expr = rhs, kind = BoundExcl, affinity = aff, collation = coll}
                          | Q.OpLe => SOME {expr = rhs, kind = BoundIncl, affinity = aff, collation = coll}
                          | _ => acc) NONE matches
                    in
                      if Option.isSome lowOpt orelse Option.isSome highOpt then
                        SOME (eqLen, lowOpt, highOpt)
                      else NONE
                    end
                end

            (* Check for IN-list on column eqLen *)
            val inListOpt : (int * Q.expr list) option =
              if eqLen >= k then NONE
              else
                let
                  val ic = Vector.sub (idxColVec, eqLen)
                  fun findIn [] = NONE
                    | findIn ((AtomInList {lhs, items}, _) :: rest) =
                        if Option.isSome (exprMatchesIndexCol (rel, tbl, ic, lhs)) then SOME (eqLen, items)
                        else findIn rest
                    | findIn (_ :: rest) = findIn rest
                in
                  findIn atomics
                end

            val ordDirOpt = indexCanSatisfyOrder (rel, tbl, idx, eqLen, orderTerms)
            val ordSat = Option.isSome ordDirOpt
            val dir = Option.getOpt (ordDirOpt, ScanAsc)

            val rangeCand =
              if eqLen = 0 andalso not (Option.isSome rangeBoundsOpt) then []
              else
                let
                  val (rcOpt, lowO, highO) =
                    case rangeBoundsOpt of
                      SOME (c, l, h) => (SOME c, l, h)
                    | NONE => (NONE, NONE, NONE)
                  val rng : index_range_spec =
                    {eqPrefix = eqPrefix,
                     rangeCol = rcOpt,
                     lowBound = lowO,
                     highBound = highO,
                     desc = (dir = ScanDesc)}
                  val baseEst = indexPrefixEstimate (statsMap, tbl, idx, eqLen, totalRows)
                  val estR =
                    case (lowO, highO) of
                      (SOME _, SOME _) => Real.max (1.0, baseEst * 0.10)
                    | (SOME _, NONE) => Real.max (1.0, baseEst * 0.25)
                    | (NONE, SOME _) => Real.max (1.0, baseEst * 0.25)
                    | (NONE, NONE) => baseEst
                  val scanCost =
                    if covering then 2.0 + estR * 0.6
                    else 3.0 + estR * 1.5
                  val cdesc = condDescForRange (colNames, rng)
                  val physOp =
                    if covering then
                      CoveringIndexScan
                        {schema = schema, table = tbl, alias = alias, index = idx,
                         rangeOpt = SOME rng, dir = dir, residual = residualAll, cols = cols}
                    else
                      IndexRangeSeek
                        {schema = schema, table = tbl, alias = alias, index = idx,
                         range = rng, residual = residualAll, cols = cols}
                  val eqpTxt =
                    if covering then
                      "SEARCH " ^ dispName ^ " USING COVERING INDEX " ^ #name idx ^ " (" ^ cdesc ^ ")"
                    else
                      "SEARCH " ^ dispName ^ " USING INDEX " ^ #name idx ^ " (" ^ cdesc ^ ")"
                in
                  [{planOp = physOp,
                    cost = scanCost,
                    estRows = estR,
                    orderSatisfied = ordSat orelse (#unique idx andalso eqLen >= k andalso not (Option.isSome rcOpt)),
                    eqpDetail = eqpTxt,
                    eqpChildren = []}]
                end

            val inCand =
              case inListOpt of
                NONE => []
              | SOME (inCol, items) =>
                  let
                    val perEst = indexPrefixEstimate (statsMap, tbl, idx, eqLen + 1, totalRows)
                    val kItems = Real.fromInt (List.length items)
                    val estR = Real.max (1.0, kItems * perEst)
                    val scanCost =
                      if covering then kItems * (2.0 + perEst * 0.6)
                      else kItems * (3.0 + perEst * 1.5)
                    val icName = Vector.sub (colNameVec, inCol)
                    val prefixNames = List.map (fn t => Vector.sub (colNameVec, #colPos t) ^ "=?") eqPrefix
                    val cdesc = String.concatWith " AND " (prefixNames @ [icName ^ "=?"])
                    val eqpTxt =
                      if covering then
                        "SEARCH " ^ dispName ^ " USING COVERING INDEX " ^ #name idx ^ " (" ^ cdesc ^ ")"
                      else
                        "SEARCH " ^ dispName ^ " USING INDEX " ^ #name idx ^ " (" ^ cdesc ^ ")"
                  in
                    [{planOp = IndexInSeek
                        {schema = schema, table = tbl, alias = alias, index = idx,
                         eqPrefix = eqPrefix, inColPos = inCol, items = items,
                         covering = covering, residual = residualAll, cols = cols},
                      cost = scanCost,
                      estRows = estR,
                      orderSatisfied = false,
                      eqpDetail = eqpTxt,
                      eqpChildren = []}]
                  end

            val fullIdxCand =
              if covering orelse (ordSat andalso not (List.null orderTerms)) then
                let
                  val scanCost =
                    if covering then totalRows * 0.65
                    else totalRows * 1.5
                  val physOp =
                    if covering then
                      CoveringIndexScan
                        {schema = schema, table = tbl, alias = alias, index = idx,
                         rangeOpt = NONE, dir = dir, residual = residualAll, cols = cols}
                    else
                      IndexScan
                        {schema = schema, table = tbl, alias = alias, index = idx,
                         dir = dir, residual = residualAll, cols = cols}
                  val eqpTxt =
                    if covering then
                      "SCAN " ^ dispName ^ " USING COVERING INDEX " ^ #name idx
                    else
                      "SCAN " ^ dispName ^ " USING INDEX " ^ #name idx
                in
                  [{planOp = physOp,
                    cost = scanCost,
                    estRows = totalRows,
                    orderSatisfied = ordSat,
                    eqpDetail = eqpTxt,
                    eqpChildren = []}]
                end
              else []
          in
            rangeCand @ inCand @ fullIdxCand
          end

        val idxCands = List.concat (List.map candsForIndex eligibleIndexes)

        (* 4. Candidate: OR union-by-rowid *)
        val orUnionCands : access_candidate list =
          if not allowOrUnion orelse #withoutRowid tbl orelse Option.isSome indexedBy orelse notIndexed then []
          else
            let
              val orPreds =
                List.filter (fn p =>
                  case p of Q.EBinary (Q.OpOr, _, _) => true | _ => false) usablePreds
            in
              case orPreds of
                [] => []
              | orP :: _ =>
                  let
                    val branches = splitDisjuncts orP
                    val branchCands =
                      List.map (fn br =>
                        bestAccessPathForTableInner
                          (false,
                           {ctx = ctx, statsMap = statsMap, rel = rel, schema = schema,
                            tbl = tbl, alias = alias, indexedBy = NONE, notIndexed = false,
                            vtabArgs = [], availOuterRels = availOuterRels, allRels = allRels,
                            usablePreds = splitConjuncts br, neededTableCols = neededTableCols,
                            orderTerms = []})) branches
                    val allIndexed =
                      List.all (fn c =>
                        case #planOp c of
                          TableScan _ => false
                        | _ => true) branchCands
                  in
                    if allIndexed andalso List.length branches >= 2 then
                      let
                        val sumCost = List.foldl (fn (c, a) => a + #cost c) 0.0 branchCands
                        val sumRows = List.foldl (fn (c, a) => a + #estRows c) 0.0 branchCands
                      in
                        if sumCost < totalRows * 0.85 then
                          [{planOp = OrUnionByRowid
                              {schema = schema, table = tbl, alias = alias,
                               branches = List.map #planOp branchCands,
                               residual = residualAll, cols = cols},
                            cost = sumCost + 0.5 * sumRows,
                            estRows = Real.min (totalRows, sumRows),
                            orderSatisfied = false,
                            eqpDetail = "MULTI-INDEX OR",
                            eqpChildren = List.map #eqpDetail branchCands}]
                        else []
                      end
                    else []
                  end
            end

        val allCands =
          (case tableScanCand of SOME c => [c] | NONE => []) @
          rowidCands @ idxCands @ orUnionCands
        (* Account for sort penalty if ORDER BY is NOT satisfied *)
        fun effectiveCost (c : access_candidate) : real =
          if List.null orderTerms orelse #orderSatisfied c then #cost c
          else #cost c + #estRows c * Math.ln (Real.max (2.0, #estRows c)) * 0.25
      in
        case allCands of
          [] =>
            if Option.isSome indexedBy then
              raise PlanError ("cannot use index: " ^ Option.valOf indexedBy)
            else
              {planOp = TableScan
                 {schema = schema, table = tbl, alias = alias, dir = ScanAsc,
                  residual = residualAll, cols = cols},
               cost = totalRows,
               estRows = totalRows,
               orderSatisfied = false,
               eqpDetail = "SCAN " ^ dispName,
               eqpChildren = []}
        | c0 :: cr =>
            List.foldl (fn (c, best) =>
              if effectiveCost c < effectiveCost best then c else best) c0 cr
      end
    end

  and bestAccessPathForTable arg = bestAccessPathForTableInner (true, arg)

  and bestAccessPathForRel
        {ctx : plan_ctx,
         statsMap : table_stats StringMap.map,
         rel : rel_entry,
         availOuterRels : rel_entry list,
         allRels : rel_entry list,
         usablePreds : Q.expr list,
         neededCols : int list,
         orderTerms : sort_key list} : access_candidate =
    case #source rel of
      SrcBase {schema, table, alias, indexedBy, notIndexed, vtabArgs} =>
        bestAccessPathForTable
          {ctx = ctx, statsMap = statsMap, rel = rel, schema = schema, tbl = table,
           alias = alias, indexedBy = indexedBy, notIndexed = notIndexed,
           vtabArgs = vtabArgs, availOuterRels = availOuterRels, allRels = allRels,
           usablePreds = usablePreds, neededTableCols = neededCols,
           orderTerms = orderTerms}
    | SrcOp {subOp, estRows, estCost, ...} =>
        let
          val taggedSub = retagSubqueryOp (subOp, #cols rel)
          val resOpt = combineConjuncts usablePreds
          val baseOp =
            case resOpt of
              NONE => taggedSub
            | SOME p => Filter {child = taggedSub, pred = p, cols = #cols rel}
          val eqpTxt =
            case taggedSub of
              CteScan {name, ...} => "SCAN " ^ name
            | _ => "SCAN SUBQUERY"
        in
          {planOp = baseOp,
           cost = estCost,
           estRows = estRows,
           orderSatisfied = false,
           eqpDetail = eqpTxt,
           eqpChildren = []}
        end

  (* ====================================================================== *)
  (* Join Tree Flattening, Predicate Pushdown, DP (<= 8) & Greedy (> 8)     *)
  (* ====================================================================== *)

  datatype join_tree =
      JtLeaf of rel_entry
    | JtJoin of
        {left : join_tree,
         right : join_tree,
         kind : Q.join_kind,
         onPreds : Q.expr list}

  fun collectTreeRels (jt : join_tree) : rel_entry list =
    case jt of
      JtLeaf r => [r]
    | JtJoin {left, right, ...} => collectTreeRels left @ collectTreeRels right

  fun collectTreeAliases (jt : join_tree) : StringSet.set * StringSet.set =
    let
      val rels = collectTreeRels jt
      val alSet =
        List.foldl (fn (r, s) =>
          let
            val s1 = case #alias r of SOME a => StringSet.add (s, norm a) | NONE => s
            val s2 = case #origName r of SOME oN => StringSet.add (s1, norm oN) | NONE => s1
          in s2
          end) StringSet.empty rels
      val colSet =
        List.foldl (fn (r, s) =>
          List.foldl (fn (c : out_col, cs) => StringSet.add (cs, norm (#name c))) s (#cols r))
          StringSet.empty rels
    in
      (alSet, colSet)
    end

  (* Flatten nested INNER / CROSS join tree into a list of inner-joinable subtrees + predicates *)
  fun flattenInnerGroup (jt : join_tree) : join_tree list * Q.expr list =
    case jt of
      JtJoin {left, right, kind, onPreds} =>
        if kind = Q.JoinInner orelse kind = Q.JoinCross then
          let
            val (lNodes, lPreds) = flattenInnerGroup left
            val (rNodes, rPreds) = flattenInnerGroup right
          in
            (lNodes @ rNodes, lPreds @ rPreds @ onPreds)
          end
        else ([jt], [])
    | _ => ([jt], [])

  fun findEquiJoinKeys (preds : Q.expr list, leftRels : rel_entry list,
                        rightRels : rel_entry list, allRels : rel_entry list)
      : (Q.expr list * Q.expr list * SqliteValue.affinity option list * string list * Q.expr list) =
    let
      fun checkOne (p : Q.expr) =
        case p of
          Q.EBinary (Q.OpEq, l, r) =>
            if isTupleExpr l orelse isTupleExpr r then NONE
            else
              let
                val lInLeft = exprOnlyRefsRels (l, leftRels, allRels) andalso
                              not (List.null (exprColRefs l)) andalso
                              not (exprContainsSubqueryOrNonDet l)
                val rInRight = exprOnlyRefsRels (r, rightRels, allRels) andalso
                               not (List.null (exprColRefs r)) andalso
                               not (exprContainsSubqueryOrNonDet r)
                val rInLeft = exprOnlyRefsRels (r, leftRels, allRels) andalso
                              not (List.null (exprColRefs r)) andalso
                              not (exprContainsSubqueryOrNonDet r)
                val lInRight = exprOnlyRefsRels (l, rightRels, allRels) andalso
                               not (List.null (exprColRefs l)) andalso
                               not (exprContainsSubqueryOrNonDet l)
              in
                if lInLeft andalso rInRight then SOME (l, r, false)
                else if rInLeft andalso lInRight then SOME (r, l, true)
                else NONE
              end
        | _ => NONE

      fun colInfoFor (rels : rel_entry list, e : Q.expr)
          : SqliteValue.affinity option * string option * string option =
        let
          fun stripPos ex =
            case ex of
              Q.EUnary (Q.OpPos, inner) => stripPos inner
            | _ => ex
          val (b0, explColl) = stripCollate e
          val b = stripPos b0
          fun findColImpl cr =
            let
              fun findC [] = (NONE, NONE)
                | findC (rel :: rest) =
                    case resolveColInList (#cols rel, cr) of
                      SOME i =>
                        let val c = Option.valOf (SqliteUtil.listNthOpt (#cols rel, i))
                        in (#affinity c, #collation c)
                        end
                    | NONE => findC rest
            in
              findC rels
            end
        in
          case b0 of
            Q.EColumn cr =>
              let val (aff, implColl) = findColImpl cr
              in (aff, explColl, implColl)
              end
          | Q.ECast (_, ty) => (SOME (SqliteValue.affinityFromTypeName ty), explColl, NONE)
          | _ =>
              (case b of
                 Q.EColumn cr =>
                   let val (_, implColl) = findColImpl cr
                   in (NONE, explColl, implColl)
                   end
               | _ => (NONE, explColl, NONE))
        end

      fun isNumAff a =
        a = SqliteValue.AffinityInteger orelse a = SqliteValue.AffinityReal orelse
        a = SqliteValue.AffinityNumeric

      fun cmpAff (a1Opt, a2Opt) =
        case (a1Opt, a2Opt) of
          (SOME a1, NONE) => SOME a1
        | (NONE, SOME a2) => SOME a2
        | (SOME a1, SOME a2) =>
            if a1 = a2 then SOME a1
            else if isNumAff a1 andalso not (isNumAff a2) then SOME a1
            else if isNumAff a2 andalso not (isNumAff a1) then SOME a2
            else NONE
        | (NONE, NONE) => NONE

      fun loop (ps, lk, rk, affs, colls, rem) =
        case ps of
          [] => (List.rev lk, List.rev rk, List.rev affs, List.rev colls, List.rev rem)
        | p :: pr =>
            (case checkOne p of
               SOME (le, re, swapped) =>
                 let
                   val (la, lExpl, lImpl) = colInfoFor (leftRels, le)
                   val (ra, rExpl, rImpl) = colInfoFor (rightRels, re)
                   val aff = cmpAff (la, ra)
                   val (origLExpl, origLImpl) = if swapped then (rExpl, rImpl) else (lExpl, lImpl)
                   val (origRExpl, origRImpl) = if swapped then (lExpl, lImpl) else (rExpl, rImpl)
                   val coll =
                     case (origLExpl, origRExpl, origLImpl, origRImpl) of
                       (SOME c, _, _, _) => c
                     | (NONE, SOME c, _, _) => c
                     | (NONE, NONE, SOME c, _) => c
                     | (NONE, NONE, NONE, SOME c) => c
                     | (NONE, NONE, NONE, NONE) => "BINARY"
                 in
                   loop (pr, le :: lk, re :: rk, aff :: affs, coll :: colls, rem)
                 end
             | NONE => loop (pr, lk, rk, affs, colls, p :: rem))
    in
      loop (preds, [], [], [], [], [])
    end

  fun planJoinTree
        {ctx : plan_ctx,
         statsMap : table_stats StringMap.map,
         jt : join_tree,
         allRels : rel_entry list,
         wherePreds : Q.expr list,
         neededColsForRel : int -> int list,
         orderTerms : sort_key list}
      : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} =
    let
      val catOpt = SOME (#catalog ctx)
      fun predRefsOnlyRels (p : Q.expr, rels : rel_entry list) : bool =
        case p of
          Q.EMatch {value, negated = false, pattern, matchOp} =>
            if Ascii.toUpper matchOp = "MATCH" andalso
               List.exists (fn r => isVtabMatchOnRel (r, value)) rels
            then exprOnlyRefsRelsWithCat (catOpt, pattern, rels, allRels)
            else exprOnlyRefsRelsWithCat (catOpt, p, rels, allRels)
        | _ => exprOnlyRefsRelsWithCat (catOpt, p, rels, allRels)

      (* Push WHERE predicates into inner joins and convert LEFT JOIN -> INNER JOIN if WHERE rejects NULLs *)
      fun pushWhere (node : join_tree, preds : Q.expr list) : join_tree * Q.expr list =
        case node of
          JtLeaf _ => (node, preds)
        | JtJoin {left, right, kind, onPreds} =>
            let
              val (effKind, effOn) =
                if kind = Q.JoinLeft then
                  let
                    val (_, lCol) = collectTreeAliases left
                    val (rAl, rCol) = collectTreeAliases right
                    val converts =
                      List.exists (fn p => exprRejectsAllNulls (p, rAl, rCol, lCol)) preds
                  in
                    if converts then (Q.JoinInner, onPreds)
                    else (kind, onPreds)
                  end
                else if kind = Q.JoinInner orelse kind = Q.JoinCross then
                  (kind, onPreds)
                else (kind, onPreds)
            in
              if effKind = Q.JoinInner orelse effKind = Q.JoinCross then
                let
                  val lRels = collectTreeRels left
                  val rRels = collectTreeRels right
                  val (lPreds, rest1) = List.partition (fn p => predRefsOnlyRels (p, lRels)) preds
                  val (rPreds, rem) = List.partition (fn p => predRefsOnlyRels (p, rRels)) rest1
                  val (left', lRem) = pushWhere (left, lPreds)
                  val (right', rRem) = pushWhere (right, rPreds)
                in
                  (JtJoin {left = left', right = right', kind = effKind, onPreds = effOn @ lRem @ rRem}, rem)
                end
              else
                let
                  (* For outer joins, ON predicates belonging solely to right side can be pushed into right *)
                  val rRels = collectTreeRels right
                  val (rOnPreds, keepOn) =
                    if effKind = Q.JoinLeft then
                      List.partition (fn p => exprOnlyRefsRelsWithCat (catOpt, p, rRels, allRels)) effOn
                    else ([], effOn)
                  val (right', rRem) = pushWhere (right, rOnPreds)
                  val (left', lRem) = pushWhere (left, [])
                  val _ = lRem
                in
                  (JtJoin {left = left', right = right', kind = effKind, onPreds = keepOn @ rRem}, preds)
                end
            end

      val (jtPushed, topRemPreds) = pushWhere (jt, wherePreds)

      fun planNode (node : join_tree, availPreds : Q.expr list, ord : sort_key list)
          : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} =
        case node of
          JtLeaf rel =>
            let
              val rRels = [rel]
              val myPreds = List.filter (fn p => exprOnlyRefsRelsWithCat (catOpt, p, rRels, allRels)) availPreds
              val cand = bestAccessPathForRel
                {ctx = ctx, statsMap = statsMap, rel = rel,
                 availOuterRels = [], allRels = allRels,
                 usablePreds = myPreds,
                 neededCols = neededColsForRel (#relId rel),
                 orderTerms = ord}
            in
              {planOp = #planOp cand, cost = #cost cand, estRows = #estRows cand,
               orderSatisfied = #orderSatisfied cand}
            end
        | JtJoin {kind, ...} =>
            if kind = Q.JoinInner orelse kind = Q.JoinCross then
              let
                val (subTrees, groupOnPreds) = flattenInnerGroup node
                val allGroupPreds = groupOnPreds @ availPreds
                val k = List.length subTrees
              in
                if k = 1 then
                  planNode (List.hd subTrees, allGroupPreds, ord)
                else
                  planInnerGroup (Vector.fromList subTrees, allGroupPreds, ord)
              end
            else
              planOuterJoin (node, availPreds, ord)

      and planOuterJoin (JtJoin {left, right, kind, onPreds}, availPreds : Q.expr list, ord : sort_key list)
          : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} =
            let
              val lRels = collectTreeRels left
              val rRels = collectTreeRels right
              val lrRels = lRels @ rRels
              val lPlan = planNode (left, [], if kind = Q.JoinLeft then ord else [])
              val rPlan = planNode (right, [], [])
              val (lk, rk, affs, colls, remOn) = findEquiJoinKeys (onPreds, lRels, rRels, allRels)
              val combinedCols = opCols (#planOp lPlan) @ opCols (#planOp rPlan)
              val postPreds = List.filter (fn p => exprOnlyRefsRelsWithCat (catOpt, p, lrRels, allRels)) availPreds
              val joinOp =
                if not (List.null lk) andalso (kind = Q.JoinLeft orelse kind = Q.JoinRight orelse kind = Q.JoinFull) then
                  HashJoin
                    {left = #planOp lPlan,
                     right = #planOp rPlan,
                     kind = kind,
                     leftKeys = lk,
                     rightKeys = rk,
                     keyAffs = affs,
                     keyColls = colls,
                     residual = combineConjuncts remOn,
                     cols = combinedCols}
                else
                  NestedLoopJoin
                    {left = #planOp lPlan,
                     right = #planOp rPlan,
                     kind = kind,
                     onExpr = combineConjuncts onPreds,
                     cols = combinedCols}
              val withPost =
                case combineConjuncts postPreds of
                  NONE => joinOp
                | SOME fp => Filter {child = joinOp, pred = fp, cols = combinedCols}
            in
              {planOp = withPost,
               cost = #cost lPlan + 100.0,
               estRows = Real.max (1.0, #estRows lPlan),
               orderSatisfied = false}
            end
        | planOuterJoin (JtLeaf _, _, _) = raise PlanError "internal join error"

      and planInnerGroup (nodes : join_tree vector, allPreds : Q.expr list, ord : sort_key list)
          : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} =
        let
          val n = Vector.length nodes
          val relsVec = Vector.tabulate (n, fn i => collectTreeRels (Vector.sub (nodes, i)))

          fun relsForMask (mask : Word.word) : rel_entry list =
            let
              fun loop (i, acc) =
                if i >= n then acc
                else if Word.andb (mask, Word.<< (0w1, Word.fromInt i)) <> 0w0 then
                  loop (i + 1, acc @ Vector.sub (relsVec, i))
                else loop (i + 1, acc)
            in
              loop (0, [])
            end

          (* Single-table plan with given outer rels already bound *)
          fun planSingleNode (i : int, outerRels : rel_entry list, ordHere : sort_key list) =
            let
              val jtI = Vector.sub (nodes, i)
            in
              case jtI of
                JtLeaf rel =>
                  let
                    val myAndOuter = rel :: outerRels
                    val candPreds =
                      List.filter (fn p =>
                        (exprRefsRelWithCat (catOpt, p, rel) orelse
                         (case p of
                            Q.EMatch {value, negated = false, pattern, matchOp} =>
                              Ascii.toUpper matchOp = "MATCH" andalso
                              isVtabMatchOnRel (rel, value) andalso
                              exprOnlyRefsRelsWithCat (catOpt, pattern, myAndOuter, allRels)
                          | _ => false)) andalso
                        exprOnlyRefsRelsWithCat (catOpt, p, myAndOuter, allRels)) allPreds
                    val cand = bestAccessPathForRel
                      {ctx = ctx, statsMap = statsMap, rel = rel,
                       availOuterRels = outerRels, allRels = allRels,
                       usablePreds = candPreds,
                       neededCols = neededColsForRel (#relId rel),
                       orderTerms = ordHere}
                  in
                    ({planOp = #planOp cand, cost = #cost cand, estRows = #estRows cand,
                      orderSatisfied = #orderSatisfied cand}, candPreds)
                  end
              | _ =>
                  let
                    val rSet = Vector.sub (relsVec, i)
                    val myPreds = List.filter (fn p => exprOnlyRefsRelsWithCat (catOpt, p, rSet, allRels)) allPreds
                  in
                    (planNode (jtI, myPreds, ordHere), myPreds)
                  end
            end

          fun combinePlans (leftP : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool},
                            leftRels : rel_entry list,
                            rightIdx : int)
              : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} =
            let
              val rightRels = Vector.sub (relsVec, rightIdx)
              val lrRels = leftRels @ rightRels
              (* Predicates linking leftRels and rightRels *)
              val joinPreds =
                List.filter (fn p =>
                  not (exprOnlyRefsRelsWithCat (catOpt, p, leftRels, allRels)) andalso
                  not (exprOnlyRefsRelsWithCat (catOpt, p, rightRels, allRels)) andalso
                  exprOnlyRefsRelsWithCat (catOpt, p, lrRels, allRels)) allPreds
              (* Option A: Index Nested Loop Join (right uses leftRels as outer) *)
              val (rIdxP, consumedPreds) = planSingleNode (rightIdx, leftRels, [])
              val remNljPreds =
                List.filter (fn p =>
                  not (List.exists (fn cp => exprEqIgnoringAlias (p, cp)) consumedPreds)) joinPreds
              val nljCols = opCols (#planOp leftP) @ opCols (#planOp rIdxP)
              val nljCost = #cost leftP + #estRows leftP * #cost rIdxP
              val nljRows = Real.max (1.0, #estRows leftP * #estRows rIdxP *
                                           (if List.null remNljPreds then 1.0 else 0.25))
              val nljOp = NestedLoopJoin
                {left = #planOp leftP,
                 right = #planOp rIdxP,
                 kind = Q.JoinInner,
                 onExpr = combineConjuncts remNljPreds,
                 cols = nljCols}
              val nljCand =
                {planOp = nljOp, cost = nljCost, estRows = nljRows,
                 orderSatisfied = #orderSatisfied leftP}

              (* Option B: Hash Join if equi-join predicates exist *)
              val (rScanP, _) = planSingleNode (rightIdx, [], [])
              val (lk, rk, affs, colls, remHashPreds) =
                findEquiJoinKeys (joinPreds, leftRels, rightRels, allRels)
            in
              if List.null lk then nljCand
              else
                let
                  val hjCols = opCols (#planOp leftP) @ opCols (#planOp rScanP)
                  val hjCost = #cost leftP + #cost rScanP + (#estRows leftP + #estRows rScanP) * 0.5
                  val hjRows = Real.max (1.0, Real.min (#estRows leftP, #estRows rScanP))
                  val hjOp = HashJoin
                    {left = #planOp leftP,
                     right = #planOp rScanP,
                     kind = Q.JoinInner,
                     leftKeys = lk,
                     rightKeys = rk,
                     keyAffs = affs,
                     keyColls = colls,
                     residual = combineConjuncts remHashPreds,
                     cols = hjCols}
                  val hjCand =
                    {planOp = hjOp, cost = hjCost, estRows = hjRows, orderSatisfied = false}
                in
                  if #cost hjCand < #cost nljCand then hjCand else nljCand
                end
            end

          fun predTouchesRel (p : Q.expr, r : rel_entry) : bool =
            exprRefsRelWithCat (catOpt, p, r) orelse
            (case p of
               Q.EMatch {value, negated = false, matchOp, ...} =>
                 Ascii.toUpper matchOp = "MATCH" andalso isVtabMatchOnRel (r, value)
             | _ => false)

          val groupRels = List.concat (List.tabulate (n, fn i => Vector.sub (relsVec, i)))
          val constPreds =
            List.filter (fn p => not (List.exists (fn r => predTouchesRel (p, r)) groupRels)) allPreds

          val baseRes =
            if n <= 8 then
              (* Dynamic Programming over bitmasks 1 .. (2^n - 1) *)
              let
                val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt n))
                val dp : {planOp : phys_op, cost : real, estRows : real, orderSatisfied : bool} option array =
                  Array.array (totalMasks, NONE)
                fun initSingles i =
                  if i >= n then ()
                  else
                    let
                      val m = Word.toInt (Word.<< (0w1, Word.fromInt i))
                      val (p0, _) = planSingleNode (i, [], ord)
                    in
                      Array.update (dp, m, SOME p0);
                      initSingles (i + 1)
                    end
                val () = initSingles 0

                fun fillSize (sz : int) : unit =
                  if sz > n then ()
                  else
                    let
                      fun loopMask (m : int) : unit =
                        if m >= totalMasks then ()
                        else
                          let
                            fun popCnt (w : Word.word, c : int) =
                              if w = 0w0 then c
                              else popCnt (Word.andb (w, Word.- (w, 0w1)), c + 1)
                            val mw = Word.fromInt m
                          in
                            if popCnt (mw, 0) <> sz then loopMask (m + 1)
                            else
                              let
                                fun trySplit (j : int) =
                                  if j >= n then ()
                                  else
                                    let val bit = Word.<< (0w1, Word.fromInt j)
                                    in
                                      if Word.andb (mw, bit) = 0w0 then trySplit (j + 1)
                                      else
                                        let
                                          val prevMask = Word.andb (mw, Word.notb bit)
                                        in
                                          case Array.sub (dp, Word.toInt prevMask) of
                                            NONE => trySplit (j + 1)
                                          | SOME prevP =>
                                              let
                                                val cand = combinePlans (prevP, relsForMask prevMask, j)
                                              in
                                                case Array.sub (dp, m) of
                                                  NONE => Array.update (dp, m, SOME cand)
                                                | SOME cur =>
                                                    if #cost cand < #cost cur then
                                                      Array.update (dp, m, SOME cand)
                                                    else ();
                                                trySplit (j + 1)
                                              end
                                        end
                                    end
                              in
                                trySplit 0;
                                loopMask (m + 1)
                              end
                          end
                    in
                      loopMask 1;
                      fillSize (sz + 1)
                    end
                val () = fillSize 2
              in
                case Array.sub (dp, totalMasks - 1) of
                  SOME p => p
                | NONE => raise PlanError "DP join planner produced no plan"
              end
            else
              (* Greedy minimum-cost expansion for > 8 tables *)
              let
                fun relsForUsed (used : bool list) : rel_entry list =
                  let
                    fun loop (xs, i, acc) =
                      case xs of
                        [] => acc
                      | u :: rest =>
                          if u then loop (rest, i + 1, acc @ Vector.sub (relsVec, i))
                          else loop (rest, i + 1, acc)
                  in
                    loop (used, 0, [])
                  end
                val singles = List.tabulate (n, fn i => (i, #1 (planSingleNode (i, [], ord))))
                val (bestFirstIdx, bestFirstPlan) =
                  List.foldl (fn ((i, p), (bi, bp)) =>
                    if #cost p < #cost bp then (i, p) else (bi, bp))
                    (List.hd singles) (List.tl singles)
                val initUsed = List.tabulate (n, fn i => i = bestFirstIdx)
                fun greedyStep (curPlan, used : bool list) =
                  let
                    val remIndices =
                      let
                        fun loop (xs, i, acc) =
                          case xs of
                            [] => List.rev acc
                          | u :: rest => if u then loop (rest, i + 1, acc) else loop (rest, i + 1, i :: acc)
                      in
                        loop (used, 0, [])
                      end
                  in
                    case remIndices of
                      [] => curPlan
                    | _ =>
                        let
                          val curRels = relsForUsed used
                          val cands = List.map (fn j => (j, combinePlans (curPlan, curRels, j))) remIndices
                          val (bestJ, bestP) =
                            List.foldl (fn ((j, p), (bj, bp)) =>
                              if #cost p < #cost bp then (j, p) else (bj, bp))
                              (List.hd cands) (List.tl cands)
                          val nextUsed =
                            List.map (fn (i, u) => u orelse i = bestJ)
                              (ListPair.zip (List.tabulate (n, fn i => i), used))
                        in
                          greedyStep (bestP, nextUsed)
                        end
                  end
              in
                greedyStep (bestFirstPlan, initUsed)
              end
        in
          case combineConjuncts constPreds of
            NONE => baseRes
          | SOME cp =>
              {planOp = Filter {child = #planOp baseRes, pred = cp, cols = opCols (#planOp baseRes)},
               cost = #cost baseRes,
               estRows = #estRows baseRes * 0.5,
               orderSatisfied = #orderSatisfied baseRes}
        end

      val topRes = planNode (jtPushed, topRemPreds, orderTerms)
      (* Verify any top-level predicates referencing non-table/outer expressions *)
      val finalOp =
        let
          val remaining =
            List.filter (fn p => not (exprOnlyRefsRelsWithCat (catOpt, p, allRels, allRels))) topRemPreds
        in
          case combineConjuncts remaining of
            NONE => #planOp topRes
          | SOME fp => Filter {child = #planOp topRes, pred = fp, cols = opCols (#planOp topRes)}
        end
    in
      {planOp = finalOp,
       cost = #cost topRes,
       estRows = #estRows topRes,
       orderSatisfied = #orderSatisfied topRes}
    end

  (* ====================================================================== *)
  (* SELECT Compilation (CTEs, Views, Joins, Aggs, Windows, Order, Limit)   *)
  (* ====================================================================== *)

  datatype cte_entry =
      CteMat of
        {name : string,
         cols : out_col list,
         isRecursive : bool}
    | CteInline of
        {name : string,
         colNames : string list option,
         query : Q.select_stmt}

  type scope_env =
    {cteMap : cte_entry StringMap.map,
     cteDefs : (bool * Q.cte) list,
     outerCols : out_col list,
     viewStack : StringSet.set,
     isAggFn : (string -> bool) option}

  fun isAggregateFnNameWith (isAggFnOpt : (string -> bool) option, name : string, nArgs : int, star : bool) : bool =
    case norm name of
      "count" => true
    | "sum" => true
    | "total" => true
    | "avg" => true
    | "group_concat" => true
    | "string_agg" => true
    | "json_group_array" => true
    | "json_group_object" => true
    | "min" => (nArgs = 1 andalso not star)
    | "max" => (nArgs = 1 andalso not star)
    | _ =>
        case isAggFnOpt of
          SOME f => f name
        | NONE => false

  fun isAggregateFnName (name : string, nArgs : int, star : bool) : bool =
    isAggregateFnNameWith (NONE, name, nArgs, star)

  fun exprHasAggWith (isAggFnOpt : (string -> bool) option) (e : Q.expr) : bool =
    case e of
      Q.ELiteral _ => false
    | Q.EParam _ => false
    | Q.EColumn _ => false
    | Q.EUnary (_, x) => exprHasAggWith isAggFnOpt x
    | Q.EBinary (_, l, r) => exprHasAggWith isAggFnOpt l orelse exprHasAggWith isAggFnOpt r
    | Q.ECollate (x, _) => exprHasAggWith isAggFnOpt x
    | Q.EBetween {value, low, high, ...} =>
        exprHasAggWith isAggFnOpt value orelse exprHasAggWith isAggFnOpt low orelse exprHasAggWith isAggFnOpt high
    | Q.EInList {value, items, ...} =>
        exprHasAggWith isAggFnOpt value orelse List.exists (exprHasAggWith isAggFnOpt) items
    | Q.EInSelect {value, ...} => exprHasAggWith isAggFnOpt value
    | Q.EInTable {value, ...} => exprHasAggWith isAggFnOpt value
    | Q.ELike {value, pattern, escape, ...} =>
        exprHasAggWith isAggFnOpt value orelse exprHasAggWith isAggFnOpt pattern orelse
        (case escape of SOME es => exprHasAggWith isAggFnOpt es | NONE => false)
    | Q.EMatch {value, pattern, ...} => exprHasAggWith isAggFnOpt value orelse exprHasAggWith isAggFnOpt pattern
    | Q.EIsNull {value, ...} => exprHasAggWith isAggFnOpt value
    | Q.ECast (x, _) => exprHasAggWith isAggFnOpt x
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of SOME x => exprHasAggWith isAggFnOpt x | NONE => false) orelse
        List.exists (fn (w, t) => exprHasAggWith isAggFnOpt w orelse exprHasAggWith isAggFnOpt t) whens orelse
        (case elseExpr of SOME x => exprHasAggWith isAggFnOpt x | NONE => false)
    | Q.ECall {name, args, star, filter, over, ...} =>
        (case over of
           SOME (Q.WindowSpec {partitionBy, orderBy, frame, ...}) =>
             List.exists (exprHasAggWith isAggFnOpt) args orelse
             (case filter of SOME f => exprHasAggWith isAggFnOpt f | NONE => false) orelse
             List.exists (exprHasAggWith isAggFnOpt) partitionBy orelse
             List.exists (fn Q.OrderTerm {expr, ...} => exprHasAggWith isAggFnOpt expr) orderBy orelse
             (case frame of
                NONE => false
              | SOME fr =>
                  let
                    fun fbHas (Q.Preceding x) = exprHasAggWith isAggFnOpt x
                      | fbHas (Q.Following x) = exprHasAggWith isAggFnOpt x
                      | fbHas _ = false
                  in
                    fbHas (#start fr) orelse (case #finish fr of SOME f => fbHas f | NONE => false)
                  end)
         | NONE =>
             isAggregateFnNameWith (isAggFnOpt, name, List.length args, star) orelse
             Option.isSome filter orelse
             List.exists (exprHasAggWith isAggFnOpt) args)
    | Q.ESubquery _ => false
    | Q.EExists _ => false
    | Q.ERaise _ => false
    | Q.ETuple xs => List.exists (exprHasAggWith isAggFnOpt) xs

  fun exprHasAgg (e : Q.expr) : bool = exprHasAggWith NONE e

  fun exprHasWindow (e : Q.expr) : bool =
    case e of
      Q.ELiteral _ => false
    | Q.EParam _ => false
    | Q.EColumn _ => false
    | Q.EUnary (_, x) => exprHasWindow x
    | Q.EBinary (_, l, r) => exprHasWindow l orelse exprHasWindow r
    | Q.ECollate (x, _) => exprHasWindow x
    | Q.EBetween {value, low, high, ...} => exprHasWindow value orelse exprHasWindow low orelse exprHasWindow high
    | Q.EInList {value, items, ...} => exprHasWindow value orelse List.exists exprHasWindow items
    | Q.EInSelect {value, ...} => exprHasWindow value
    | Q.EInTable {value, ...} => exprHasWindow value
    | Q.ELike {value, pattern, escape, ...} =>
        exprHasWindow value orelse exprHasWindow pattern orelse
        (case escape of SOME es => exprHasWindow es | NONE => false)
    | Q.EMatch {value, pattern, ...} => exprHasWindow value orelse exprHasWindow pattern
    | Q.EIsNull {value, ...} => exprHasWindow value
    | Q.ECast (x, _) => exprHasWindow x
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of SOME x => exprHasWindow x | NONE => false) orelse
        List.exists (fn (w, t) => exprHasWindow w orelse exprHasWindow t) whens orelse
        (case elseExpr of SOME x => exprHasWindow x | NONE => false)
    | Q.ECall {args, filter, over, ...} =>
        Option.isSome over orelse List.exists exprHasWindow args orelse
        (case filter of SOME f => exprHasWindow f | NONE => false)
    | Q.ESubquery _ => false
    | Q.EExists _ => false
    | Q.ERaise _ => false
    | Q.ETuple xs => List.exists exprHasWindow xs

  fun classifyAggKind (name : string, star : bool) : agg_kind =
    case norm name of
      "count" => if star then AggCountStar else AggCount
    | "sum" => AggSum
    | "total" => AggTotal
    | "avg" => AggAvg
    | "min" => AggMin
    | "max" => AggMax
    | "group_concat" => AggGroupConcat
    | "string_agg" => AggGroupConcat
    | _ => AggCustom name

  fun extractAggsAndRewriteWith (isAggFnOpt : (string -> bool) option, e : Q.expr,
                                  aggsRev : agg_call_spec list ref, counter : int ref) : Q.expr =
    let
      fun rew x = extractAggsAndRewriteWith (isAggFnOpt, x, aggsRev, counter)
    in
    case e of
      Q.ELiteral _ => e
    | Q.EParam _ => e
    | Q.EColumn _ => e
    | Q.EUnary (u, x) => Q.EUnary (u, rew x)
    | Q.EBinary (b, l, r) => Q.EBinary (b, rew l, rew r)
    | Q.ECollate (x, c) => Q.ECollate (rew x, c)
    | Q.EBetween {value, negated, low, high} =>
        Q.EBetween {value = rew value, negated = negated, low = rew low, high = rew high}
    | Q.EInList {value, negated, items} =>
        Q.EInList {value = rew value, negated = negated, items = List.map rew items}
    | Q.EInSelect {value, negated, query} =>
        Q.EInSelect {value = rew value, negated = negated, query = query}
    | Q.EInTable {value, negated, schema, table, args} =>
        Q.EInTable {value = rew value, negated = negated, schema = schema, table = table, args = args}
    | Q.ELike {value, negated, pattern, escape, isGlob} =>
        Q.ELike {value = rew value, negated = negated, pattern = rew pattern,
                 escape = Option.map rew escape, isGlob = isGlob}
    | Q.EMatch {value, negated, pattern, matchOp} =>
        Q.EMatch {value = rew value, negated = negated, pattern = rew pattern, matchOp = matchOp}
    | Q.EIsNull {value, negated} => Q.EIsNull {value = rew value, negated = negated}
    | Q.ECast (x, t) => Q.ECast (rew x, t)
    | Q.ECase {operand, whens, elseExpr} =>
        Q.ECase {operand = Option.map rew operand,
                 whens = List.map (fn (w, t) => (rew w, rew t)) whens,
                 elseExpr = Option.map rew elseExpr}
    | Q.ECall {name, distinct, args, star, filter, over} =>
        if not (Option.isSome over) andalso
           (Option.isSome filter orelse isAggregateFnNameWith (isAggFnOpt, name, List.length args, star))
        then
          let
            val ln = norm name
            val nArgs = List.length args
            val () =
              if ln = "string_agg" andalso (star orelse nArgs <> 2) then
                raise PlanError "wrong number of arguments to function string_agg()"
              else if ln = "group_concat" andalso (star orelse (nArgs <> 1 andalso nArgs <> 2)) then
                raise PlanError "wrong number of arguments to function group_concat()"
              else ()
            val idx = !counter
            val () = counter := idx + 1
            val spec : agg_call_spec =
              {name = name,
               kind = classifyAggKind (name, star),
               args = args,
               distinct = distinct,
               filter = filter}
            val () = aggsRev := spec :: !aggsRev
          in
            Q.EColumn {schema = NONE, table = SOME "__sqlite_agg", column = "__agg_" ^ Int.toString idx}
          end
        else
          let
            fun rewBound b =
              case b of
                Q.Preceding x => Q.Preceding (rew x)
              | Q.Following x => Q.Following (rew x)
              | _ => b
            fun rewWin (Q.WindowSpec {baseName, partitionBy, orderBy, frame}) =
              Q.WindowSpec
                {baseName = baseName,
                 partitionBy = List.map rew partitionBy,
                 orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                   Q.OrderTerm {expr = rew expr, order = order, nulls = nulls}) orderBy,
                 frame = Option.map (fn fr =>
                   {frameUnit = #frameUnit fr,
                    start = rewBound (#start fr),
                    finish = Option.map rewBound (#finish fr),
                    exclude = #exclude fr}) frame}
          in
            Q.ECall {name = name, distinct = distinct,
                     args = List.map rew args,
                     star = star,
                     filter = Option.map rew filter,
                     over = Option.map rewWin over}
          end
    | Q.ESubquery _ => e
    | Q.EExists _ => e
    | Q.ERaise _ => e
    | Q.ETuple xs => Q.ETuple (List.map rew xs)
    end

  fun extractAggsAndRewrite (e : Q.expr, aggsRev : agg_call_spec list ref, counter : int ref) : Q.expr =
    extractAggsAndRewriteWith (NONE, e, aggsRev, counter)

  fun inferOutColName (rc : Q.result_column) : string =
    case rc of
      Q.ResExpr (_, SOME al) => al
    | Q.ResExpr (Q.EColumn {column, ...}, NONE) => column
    | Q.ResExpr (e, NONE) => Pretty.render 80 (SqliteSql.prettyExpr e)
    | Q.ResAll => "*"
    | Q.ResTableAll t => t ^ ".*"

  fun expandResultColumnsWithStarItems
        (rcs : Q.result_column list, starItems : (Q.expr * out_col) list,
         tableStarCols : out_col list, inputCols : out_col list)
      : (Q.expr * out_col) list =
    let
      fun mkColOut (name : string, tblOpt : string option, affOpt : SqliteValue.affinity option,
                    collOpt : string option) : out_col =
        {schema = NONE, table = tblOpt, origTable = NONE, name = name,
         affinity = affOpt, collation = collOpt, isRowid = false, hidden = false}

      fun expandOne (rc : Q.result_column) : (Q.expr * out_col) list =
        case rc of
          Q.ResAll =>
            if List.null starItems then raise PlanError "no tables specified for *"
            else
              List.map (fn (e, c : out_col) =>
                (e, mkColOut (#name c, #table c, #affinity c, #collation c))) starItems
        | Q.ResTableAll tblName =>
            let
              val tk = norm tblName
              val vis =
                List.filter (fn (c : out_col) =>
                  not (#hidden c) andalso
                  (case #table c of SOME t => norm t = tk | NONE => false)) tableStarCols
            in
              if List.null vis then raise PlanError ("no such table: " ^ tblName)
              else
                List.map (fn (c : out_col) =>
                  let
                    val e = Q.EColumn {schema = #schema c, table = #table c, column = #name c}
                  in
                    (e, mkColOut (#name c, #table c, #affinity c, #collation c))
                  end) vis
            end
        | Q.ResExpr (e, aliasOpt) =>
            let
              val (aff, coll, tblO) =
                case e of
                  Q.EColumn cr =>
                    (case resolveColInList (inputCols, cr) of
                       SOME idx =>
                         let val c = Option.valOf (SqliteUtil.listNthOpt (inputCols, idx))
                         in (#affinity c, #collation c, #table c)
                         end
                     | NONE => (NONE, NONE, NONE))
                | Q.ECast (_, ty) => (SOME (SqliteValue.affinityFromTypeName ty), NONE, NONE)
                | Q.ECollate (_, colName) => (NONE, SOME colName, NONE)
                | _ => (NONE, NONE, NONE)
              val nm =
                case aliasOpt of
                  SOME a => a
                | NONE => inferOutColName rc
            in
              [(e, mkColOut (nm, tblO, aff, coll))]
            end
    in
      List.concat (List.map expandOne rcs)
    end

  fun expandResultColumnsWithStar
        (rcs : Q.result_column list, starCols : out_col list, inputCols : out_col list)
      : (Q.expr * out_col) list =
    let
      val starItems =
        List.map (fn (c : out_col) =>
          (Q.EColumn {schema = #schema c, table = #table c, column = #name c}, c))
          (visibleCols starCols)
    in
      expandResultColumnsWithStarItems (rcs, starItems, starCols, inputCols)
    end

  fun expandResultColumns (rcs : Q.result_column list, inputCols : out_col list)
      : (Q.expr * out_col) list =
    expandResultColumnsWithStar (rcs, inputCols, inputCols)

  fun countOutName (cols : out_col list, nm : string) : int =
    let val nk = norm nm
    in List.foldl (fn (c, acc) => if norm (#name c) = nk then acc + 1 else acc) 0 cols
    end

  fun substOrderAliases (e : Q.expr, projPairs : (Q.expr * out_col) list, fromCols : out_col list) : Q.expr =
    let
      val outCols = List.map #2 projPairs
      fun go ex =
        case ex of
          Q.ELiteral _ => ex
        | Q.EParam _ => ex
        | Q.EColumn (cr as {schema = NONE, table = NONE, column = _}) =>
            (case resolveColInList (fromCols, cr) of
               SOME _ => ex
             | NONE =>
                 (case resolveColInList (outCols, cr) of
                    SOME idx => #1 (Option.valOf (SqliteUtil.listNthOpt (projPairs, idx)))
                  | NONE => ex))
        | Q.EColumn _ => ex
        | Q.EUnary (u, x) => Q.EUnary (u, go x)
        | Q.EBinary (b, l, r) => Q.EBinary (b, go l, go r)
        | Q.ECollate (x, c) => Q.ECollate (go x, c)
        | Q.EBetween {value, negated, low, high} =>
            Q.EBetween {value = go value, negated = negated, low = go low, high = go high}
        | Q.EInList {value, negated, items} =>
            Q.EInList {value = go value, negated = negated, items = List.map go items}
        | Q.EInSelect {value, negated, query} =>
            Q.EInSelect {value = go value, negated = negated, query = query}
        | Q.EInTable {value, negated, schema, table, args} =>
            Q.EInTable {value = go value, negated = negated, schema = schema, table = table,
                        args = Option.map (List.map go) args}
        | Q.ELike {value, negated, pattern, escape, isGlob} =>
            Q.ELike {value = go value, negated = negated, pattern = go pattern,
                     escape = Option.map go escape, isGlob = isGlob}
        | Q.EMatch {value, negated, pattern, matchOp} =>
            Q.EMatch {value = go value, negated = negated, pattern = go pattern, matchOp = matchOp}
        | Q.EIsNull {value, negated} => Q.EIsNull {value = go value, negated = negated}
        | Q.ECast (x, t) => Q.ECast (go x, t)
        | Q.ECase {operand, whens, elseExpr} =>
            Q.ECase {operand = Option.map go operand,
                     whens = List.map (fn (w, t) => (go w, go t)) whens,
                     elseExpr = Option.map go elseExpr}
        | Q.ECall {name, distinct, args, star, filter, over} =>
            Q.ECall {name = name, distinct = distinct, args = List.map go args,
                     star = star, filter = Option.map go filter, over = over}
        | Q.ESubquery _ => ex
        | Q.EExists _ => ex
        | Q.ERaise _ => ex
        | Q.ETuple xs => Q.ETuple (List.map go xs)
    in
      go e
    end

  fun resolveOrderForScan (orderTerms : Q.order_term list, projPairs : (Q.expr * out_col) list,
                           fromCols : out_col list) : sort_key list =
    let
      val outCols = List.map #2 projPairs
      val n = List.length projPairs
      val n64 = Int64.fromInt n
    in
      List.map (fn (Q.OrderTerm {expr, order, nulls}) =>
        let
          val (base, explColl) = stripCollate expr
          val (resolvedExpr, coll) =
            case base of
              Q.ELiteral (SqliteValue.Int idx64) =>
                if idx64 >= 1 andalso idx64 <= n64 then
                  let
                    val idx = Int64.toInt idx64 - 1
                    val (pe, pc) = Option.valOf (SqliteUtil.listNthOpt (projPairs, idx))
                    val (peBase, peColl) = stripCollate pe
                    val c = Option.getOpt (explColl, Option.getOpt (peColl, Option.getOpt (#collation pc, "BINARY")))
                  in
                    (peBase, c)
                  end
                else
                  raise PlanError ("ORDER BY term out of range - should be between 1 and " ^ Int.toString n)
            | Q.EColumn (cr as {schema = NONE, table = NONE, column = _}) =>
                (case resolveColInList (outCols, cr) of
                   SOME idx =>
                     let
                       val (pe, pc) = Option.valOf (SqliteUtil.listNthOpt (projPairs, idx))
                       val (peBase, peColl) = stripCollate pe
                       val c = Option.getOpt (explColl, Option.getOpt (peColl, Option.getOpt (#collation pc, "BINARY")))
                     in
                       (peBase, c)
                     end
                 | NONE =>
                     let
                       val collO =
                         case resolveColInList (fromCols, cr) of
                           SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                         | NONE => NONE
                     in
                       (base, Option.getOpt (explColl, Option.getOpt (collO, "BINARY")))
                     end)
            | Q.EColumn cr =>
                let
                  val collO =
                    case resolveColInList (fromCols, cr) of
                      SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                    | NONE => NONE
                in
                  (base, Option.getOpt (explColl, Option.getOpt (collO, "BINARY")))
                end
            | _ =>
                (substOrderAliases (base, projPairs, fromCols), Option.getOpt (explColl, "BINARY"))
        in
          {expr = resolvedExpr, order = order, nulls = nulls, collation = coll}
        end) orderTerms
    end

  fun resolveOrderTerms (orderTerms : Q.order_term list, projCols : out_col list,
                       fromCols : out_col list) : sort_key list =
    let
      val n = List.length projCols
      val n64 = Int64.fromInt n
    in
      List.map (fn (Q.OrderTerm {expr, order, nulls}) =>
        let
          val (base, explColl) = stripCollate expr
          val (resolvedExpr, coll) =
            case base of
              Q.ELiteral (SqliteValue.Int idx64) =>
                if idx64 >= 1 andalso idx64 <= n64 then
                  let
                    val idx = Int64.toInt idx64
                    val c = Option.valOf (SqliteUtil.listNthOpt (projCols, idx - 1))
                    val e' = Q.EColumn {schema = NONE, table = NONE, column = #name c}
                  in
                    (e', Option.getOpt (explColl, Option.getOpt (#collation c, "BINARY")))
                  end
                else
                  raise PlanError ("ORDER BY term out of range - should be between 1 and " ^ Int.toString n)
            | Q.EColumn (cr as {schema = NONE, table = NONE, column = _}) =>
                let
                  val collO =
                    case resolveColInList (projCols, cr) of
                      SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (projCols, i))
                    | NONE =>
                        (case resolveColInList (fromCols, cr) of
                           SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                         | NONE => NONE)
                in
                  (base, Option.getOpt (explColl, Option.getOpt (collO, "BINARY")))
                end
            | Q.EColumn cr =>
                let
                  val collO =
                    case resolveColInList (fromCols, cr) of
                      SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                    | NONE =>
                        (case resolveColInList (projCols, cr) of
                           SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (projCols, i))
                         | NONE => NONE)
                in
                  (base, Option.getOpt (explColl, Option.getOpt (collO, "BINARY")))
                end
            | _ => (base, Option.getOpt (explColl, "BINARY"))
        in
          {expr = resolvedExpr, order = order, nulls = nulls, collation = coll}
        end) orderTerms
    end

  fun planOrderPost
        (orderTerms : Q.order_term list,
         projPairs : (Q.expr * out_col) list,
         fromCols : out_col list,
         rewriteExpr : Q.expr -> Q.expr)
      : (Q.expr * out_col) list * out_col list * sort_key list * bool =
    let
      val outCols = List.map #2 projPairs
      val n = List.length projPairs
      val n64 = Int64.fromInt n
      datatype ord_target =
          DirectOut of int
        | ExtraCol of string * Q.expr
      val extraCnt = ref 0
      val hasDupDirect = ref false
      val extraRev : (Q.expr * out_col) list ref = ref []

      fun addExtra (ex : Q.expr, coll : string) : string =
        let
          val nm = "__ord_" ^ Int.toString (!extraCnt)
          val () = extraCnt := !extraCnt + 1
          val colDef : out_col =
            {schema = NONE, table = NONE, origTable = NONE,
             name = nm, affinity = NONE,
             collation = SOME coll,
             isRowid = false, hidden = true}
        in
          extraRev := (ex, colDef) :: !extraRev;
          nm
        end

      val planned =
        List.map (fn (Q.OrderTerm {expr, order, nulls}) =>
          let
            val (base, explColl) = stripCollate expr
            val (tgt, coll) =
              case base of
                Q.ELiteral (SqliteValue.Int idx64) =>
                  if idx64 >= 1 andalso idx64 <= n64 then
                    let
                      val idx = Int64.toInt idx64 - 1
                      val (_, pc) = Option.valOf (SqliteUtil.listNthOpt (projPairs, idx))
                      val c = Option.getOpt (explColl, Option.getOpt (#collation pc, "BINARY"))
                      val () = if countOutName (outCols, #name pc) > 1 then hasDupDirect := true else ()
                    in
                      (DirectOut idx, c)
                    end
                  else
                    raise PlanError ("ORDER BY term out of range - should be between 1 and " ^ Int.toString n)
              | Q.EColumn (cr as {schema = NONE, table = NONE, column = _}) =>
                  (case resolveColInList (outCols, cr) of
                     SOME idx =>
                       let
                         val (_, pc) = Option.valOf (SqliteUtil.listNthOpt (projPairs, idx))
                         val c = Option.getOpt (explColl, Option.getOpt (#collation pc, "BINARY"))
                         val () = if countOutName (outCols, #name pc) > 1 then hasDupDirect := true else ()
                       in
                         (DirectOut idx, c)
                       end
                   | NONE =>
                       let
                         val collO =
                           case resolveColInList (fromCols, cr) of
                             SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                           | NONE => NONE
                         val c = Option.getOpt (explColl, Option.getOpt (collO, "BINARY"))
                         val ex' = rewriteExpr base
                         val nm = addExtra (ex', c)
                       in
                         (ExtraCol (nm, ex'), c)
                       end)
              | Q.EColumn cr =>
                  let
                    val collO =
                      case resolveColInList (fromCols, cr) of
                        SOME i => Option.mapPartial #collation (SqliteUtil.listNthOpt (fromCols, i))
                      | NONE => NONE
                    val c = Option.getOpt (explColl, Option.getOpt (collO, "BINARY"))
                    val ex' = rewriteExpr base
                    val nm = addExtra (ex', c)
                  in
                    (ExtraCol (nm, ex'), c)
                  end
              | _ =>
                  let
                    val c = Option.getOpt (explColl, "BINARY")
                    val ex' = rewriteExpr (substOrderAliases (base, projPairs, fromCols))
                    val nm = addExtra (ex', c)
                  in
                    (ExtraCol (nm, ex'), c)
                  end
          in
            (tgt, order, nulls, coll)
          end) orderTerms

      val extraPairs = List.rev (!extraRev)
      val needRename = (not (List.null extraPairs)) orelse (!hasDupDirect)
      val outColVec = Vector.fromList outCols

      val allPairs =
        if not needRename then projPairs
        else
          let
            fun renameList (ps, i, acc) =
              case ps of
                [] => List.rev acc
              | (e, c : out_col) :: rest =>
                  let
                    val c' : out_col =
                      {schema = NONE, table = NONE, origTable = #origTable c,
                       name = "__p_" ^ Int.toString i,
                       affinity = #affinity c, collation = #collation c,
                       isRowid = false, hidden = false}
                  in
                    renameList (rest, i + 1, (e, c') :: acc)
                  end
          in
            renameList (projPairs, 0, []) @ extraPairs
          end

      val sortKeys : sort_key list =
        List.map (fn (tgt, order, nulls, coll) =>
          let
            val colName =
              case tgt of
                DirectOut idx =>
                  if needRename then "__p_" ^ Int.toString idx
                  else #name (Vector.sub (outColVec, idx))
              | ExtraCol (nm, _) => nm
          in
            {expr = Q.EColumn {schema = NONE, table = NONE, column = colName},
             order = order, nulls = nulls, collation = coll}
          end) planned
    in
      (allPairs, List.map #2 allPairs, sortKeys, needRename)
    end

  fun tableRefRefsName (target : string, tr : Q.table_ref) : bool =
    case tr of
      Q.FromTable {schema = NONE, name, args, ...} =>
        norm name = target orelse
        (case args of NONE => false | SOME xs => List.exists (fn e => exprRefsTableName (target, e)) xs)
    | Q.FromTable {args, ...} =>
        (case args of NONE => false | SOME xs => List.exists (fn e => exprRefsTableName (target, e)) xs)
    | Q.FromSubquery {query, ...} => selectStmtRefsName (target, query)
    | Q.FromJoin {left, right, on, ...} =>
        tableRefRefsName (target, left) orelse tableRefRefsName (target, right) orelse
        (case on of NONE => false | SOME e => exprRefsTableName (target, e))

  and exprRefsTableName (target : string, e : Q.expr) : bool =
    case e of
      Q.ELiteral _ => false
    | Q.EParam _ => false
    | Q.EColumn _ => false
    | Q.EUnary (_, x) => exprRefsTableName (target, x)
    | Q.EBinary (_, l, r) => exprRefsTableName (target, l) orelse exprRefsTableName (target, r)
    | Q.ECollate (x, _) => exprRefsTableName (target, x)
    | Q.EBetween {value, low, high, ...} =>
        exprRefsTableName (target, value) orelse exprRefsTableName (target, low) orelse exprRefsTableName (target, high)
    | Q.EInList {value, items, ...} =>
        exprRefsTableName (target, value) orelse List.exists (fn it => exprRefsTableName (target, it)) items
    | Q.EInSelect {value, query, ...} =>
        exprRefsTableName (target, value) orelse selectStmtRefsName (target, query)
    | Q.EInTable {value, schema, table, args, ...} =>
        exprRefsTableName (target, value) orelse
        (schema = NONE andalso norm table = target) orelse
        (case args of NONE => false | SOME xs => List.exists (fn a => exprRefsTableName (target, a)) xs)
    | Q.ELike {value, pattern, escape, ...} =>
        exprRefsTableName (target, value) orelse exprRefsTableName (target, pattern) orelse
        (case escape of NONE => false | SOME es => exprRefsTableName (target, es))
    | Q.EMatch {value, pattern, ...} =>
        exprRefsTableName (target, value) orelse exprRefsTableName (target, pattern)
    | Q.EIsNull {value, ...} => exprRefsTableName (target, value)
    | Q.ECast (x, _) => exprRefsTableName (target, x)
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of NONE => false | SOME oe => exprRefsTableName (target, oe)) orelse
        List.exists (fn (w, t) => exprRefsTableName (target, w) orelse exprRefsTableName (target, t)) whens orelse
        (case elseExpr of NONE => false | SOME ee => exprRefsTableName (target, ee))
    | Q.ECall {args, filter, over, ...} =>
        List.exists (fn a => exprRefsTableName (target, a)) args orelse
        (case filter of NONE => false | SOME f => exprRefsTableName (target, f)) orelse
        (case over of
           NONE => false
         | SOME (Q.WindowSpec {partitionBy, orderBy, ...}) =>
             List.exists (fn p => exprRefsTableName (target, p)) partitionBy orelse
             List.exists (fn Q.OrderTerm {expr, ...} => exprRefsTableName (target, expr)) orderBy)
    | Q.ESubquery q => selectStmtRefsName (target, q)
    | Q.EExists {query, ...} => selectStmtRefsName (target, query)
    | Q.ERaise _ => false
    | Q.ETuple xs => List.exists (fn x => exprRefsTableName (target, x)) xs

  and selectCoreRefsName (target : string, sc : Q.select_core) : bool =
    case sc of
      Q.ValuesCore rows =>
        List.exists (List.exists (fn e => exprRefsTableName (target, e))) rows
    | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
        List.exists (fn rc =>
          case rc of Q.ResExpr (e, _) => exprRefsTableName (target, e) | _ => false) columns orelse
        (case from of NONE => false | SOME tr => tableRefRefsName (target, tr)) orelse
        (case whereExpr of NONE => false | SOME w => exprRefsTableName (target, w)) orelse
        List.exists (fn g => exprRefsTableName (target, g)) groupBy orelse
        (case having of NONE => false | SOME h => exprRefsTableName (target, h)) orelse
        List.exists (fn (_, Q.WindowSpec {partitionBy, orderBy, ...}) =>
          List.exists (fn p => exprRefsTableName (target, p)) partitionBy orelse
          List.exists (fn Q.OrderTerm {expr, ...} => exprRefsTableName (target, expr)) orderBy) windows

  and selectStmtRefsName (target : string, Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) : bool =
    let
      val shadowed = List.exists (fn Q.Cte {name, ...} => norm name = target) ctes
      val inCtes = List.exists (fn Q.Cte {query, ...} => selectStmtRefsName (target, query)) ctes
    in
      inCtes orelse
      (not shadowed andalso
       (selectCoreRefsName (target, head) orelse
        List.exists (fn (_, c) => selectCoreRefsName (target, c)) compounds orelse
        List.exists (fn Q.OrderTerm {expr, ...} => exprRefsTableName (target, expr)) orderBy orelse
        (case limit of
           NONE => false
         | SOME {count, offset} =>
             exprRefsTableName (target, count) orelse
             (case offset of NONE => false | SOME oe => exprRefsTableName (target, oe)))))
    end

  fun sumInt (f : 'a -> int) (xs : 'a list) : int =
    List.foldl (fn (x, acc) => acc + f x) 0 xs

  fun tableRefCountName (target : string, tr : Q.table_ref) : int =
    case tr of
      Q.FromTable {schema = NONE, name, args, ...} =>
        (if norm name = target then 1 else 0) +
        (case args of NONE => 0 | SOME xs => sumInt (fn e => exprCountTableName (target, e)) xs)
    | Q.FromTable {args, ...} =>
        (case args of NONE => 0 | SOME xs => sumInt (fn e => exprCountTableName (target, e)) xs)
    | Q.FromSubquery {query, ...} => selectStmtCountName (target, query)
    | Q.FromJoin {left, right, on, ...} =>
        tableRefCountName (target, left) + tableRefCountName (target, right) +
        (case on of NONE => 0 | SOME e => exprCountTableName (target, e))

  and exprCountTableName (target : string, e : Q.expr) : int =
    case e of
      Q.ELiteral _ => 0
    | Q.EParam _ => 0
    | Q.EColumn _ => 0
    | Q.EUnary (_, x) => exprCountTableName (target, x)
    | Q.EBinary (_, l, r) => exprCountTableName (target, l) + exprCountTableName (target, r)
    | Q.ECollate (x, _) => exprCountTableName (target, x)
    | Q.EBetween {value, low, high, ...} =>
        exprCountTableName (target, value) + exprCountTableName (target, low) + exprCountTableName (target, high)
    | Q.EInList {value, items, ...} =>
        exprCountTableName (target, value) + sumInt (fn it => exprCountTableName (target, it)) items
    | Q.EInSelect {value, query, ...} =>
        exprCountTableName (target, value) + selectStmtCountName (target, query)
    | Q.EInTable {value, schema, table, args, ...} =>
        exprCountTableName (target, value) +
        (if schema = NONE andalso norm table = target then 1 else 0) +
        (case args of NONE => 0 | SOME xs => sumInt (fn a => exprCountTableName (target, a)) xs)
    | Q.ELike {value, pattern, escape, ...} =>
        exprCountTableName (target, value) + exprCountTableName (target, pattern) +
        (case escape of NONE => 0 | SOME es => exprCountTableName (target, es))
    | Q.EMatch {value, pattern, ...} =>
        exprCountTableName (target, value) + exprCountTableName (target, pattern)
    | Q.EIsNull {value, ...} => exprCountTableName (target, value)
    | Q.ECast (x, _) => exprCountTableName (target, x)
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of NONE => 0 | SOME oe => exprCountTableName (target, oe)) +
        sumInt (fn (w, t) => exprCountTableName (target, w) + exprCountTableName (target, t)) whens +
        (case elseExpr of NONE => 0 | SOME ee => exprCountTableName (target, ee))
    | Q.ECall {args, filter, over, ...} =>
        sumInt (fn a => exprCountTableName (target, a)) args +
        (case filter of NONE => 0 | SOME f => exprCountTableName (target, f)) +
        (case over of
           NONE => 0
         | SOME (Q.WindowSpec {partitionBy, orderBy, ...}) =>
             sumInt (fn p => exprCountTableName (target, p)) partitionBy +
             sumInt (fn Q.OrderTerm {expr, ...} => exprCountTableName (target, expr)) orderBy)
    | Q.ESubquery q => selectStmtCountName (target, q)
    | Q.EExists {query, ...} => selectStmtCountName (target, query)
    | Q.ERaise _ => 0
    | Q.ETuple xs => sumInt (fn x => exprCountTableName (target, x)) xs

  and selectCoreCountName (target : string, sc : Q.select_core) : int =
    case sc of
      Q.ValuesCore rows =>
        sumInt (sumInt (fn e => exprCountTableName (target, e))) rows
    | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
        sumInt (fn rc =>
          case rc of Q.ResExpr (e, _) => exprCountTableName (target, e) | _ => 0) columns +
        (case from of NONE => 0 | SOME tr => tableRefCountName (target, tr)) +
        (case whereExpr of NONE => 0 | SOME w => exprCountTableName (target, w)) +
        sumInt (fn g => exprCountTableName (target, g)) groupBy +
        (case having of NONE => 0 | SOME h => exprCountTableName (target, h)) +
        sumInt (fn (_, Q.WindowSpec {partitionBy, orderBy, ...}) =>
          sumInt (fn p => exprCountTableName (target, p)) partitionBy +
          sumInt (fn Q.OrderTerm {expr, ...} => exprCountTableName (target, expr)) orderBy) windows

  and selectStmtCountName (target : string, Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) : int =
    let
      val shadowed = List.exists (fn Q.Cte {name, ...} => norm name = target) ctes
      val inCtes = sumInt (fn Q.Cte {query, ...} => selectStmtCountName (target, query)) ctes
    in
      inCtes +
      (if shadowed then 0
       else
         selectCoreCountName (target, head) +
         sumInt (fn (_, c) => selectCoreCountName (target, c)) compounds +
         sumInt (fn Q.OrderTerm {expr, ...} => exprCountTableName (target, expr)) orderBy +
         (case limit of
            NONE => 0
          | SOME {count, offset} =>
              exprCountTableName (target, count) +
              (case offset of NONE => 0 | SOME oe => exprCountTableName (target, oe))))
    end

  fun tableRefExprs (tr : Q.table_ref) : Q.expr list =
    case tr of
      Q.FromTable {args, ...} => Option.getOpt (args, [])
    | Q.FromSubquery _ => []
    | Q.FromJoin {left, right, on, ...} =>
        tableRefExprs left @ tableRefExprs right @ (case on of NONE => [] | SOME e => [e])

  fun selectCoreHasAgg (isAggFnOpt : (string -> bool) option, sc : Q.select_core) : bool =
    case sc of
      Q.ValuesCore rows => List.exists (List.exists (exprHasAggWith isAggFnOpt)) rows
    | Q.SelectCore {columns, from, whereExpr, groupBy, having, ...} =>
        not (List.null groupBy) orelse
        Option.isSome having orelse
        List.exists (fn rc =>
          case rc of Q.ResExpr (e, _) => exprHasAggWith isAggFnOpt e | _ => false) columns orelse
        (case from of NONE => false | SOME tr => List.exists (exprHasAggWith isAggFnOpt) (tableRefExprs tr)) orelse
        (case whereExpr of NONE => false | SOME w => exprHasAggWith isAggFnOpt w)

  fun selectCoreHasWindow (sc : Q.select_core) : bool =
    case sc of
      Q.ValuesCore rows => List.exists (List.exists exprHasWindow) rows
    | Q.SelectCore {columns, from, whereExpr, groupBy, having, ...} =>
        List.exists (fn rc =>
          case rc of Q.ResExpr (e, _) => exprHasWindow e | _ => false) columns orelse
        (case from of NONE => false | SOME tr => List.exists exprHasWindow (tableRefExprs tr)) orelse
        (case whereExpr of NONE => false | SOME w => exprHasWindow w) orelse
        List.exists exprHasWindow groupBy orelse
        (case having of NONE => false | SOME h => exprHasWindow h)

  fun attachOuterCtesToSelect (cteDefs : (bool * Q.cte) list, sel : Q.select_stmt) : Q.select_stmt =
    if List.null cteDefs then sel
    else
      let
        val Q.SelectStmt {recursive, ctes, head, compounds, orderBy, limit} = sel
        val ownNames =
          List.foldl (fn (Q.Cte {name, ...}, s) => StringSet.add (s, norm name)) StringSet.empty ctes
        fun pickNeeded (revDefs : (bool * Q.cte) list, baseSel : Q.select_stmt, acc : (bool * Q.cte) list) =
          case revDefs of
            [] => acc
          | (isRec, c as Q.Cte {name, query, ...}) :: rest =>
              let val k = norm name
              in
                if StringSet.member (ownNames, k) then pickNeeded (rest, baseSel, acc)
                else if selectStmtRefsName (k, baseSel) orelse
                        List.exists (fn (_, Q.Cte {query = aq, ...}) => selectStmtRefsName (k, aq)) acc
                then pickNeeded (rest, baseSel, (isRec, c) :: acc)
                else pickNeeded (rest, baseSel, acc)
              end
        val added = pickNeeded (List.rev cteDefs, sel, [])
      in
        if List.null added then sel
        else
          Q.SelectStmt
            {recursive = recursive orelse List.exists #1 added,
             ctes = List.map #2 added @ ctes,
             head = head,
             compounds = compounds,
             orderBy = orderBy,
             limit = limit}
      end

  fun attachOuterCtesToExpr (cteDefs : (bool * Q.cte) list, e : Q.expr) : Q.expr =
    if List.null cteDefs then e
    else
      case e of
        Q.ELiteral _ => e
      | Q.EParam _ => e
      | Q.EColumn _ => e
      | Q.EUnary (u, x) => Q.EUnary (u, attachOuterCtesToExpr (cteDefs, x))
      | Q.EBinary (b, l, r) =>
          Q.EBinary (b, attachOuterCtesToExpr (cteDefs, l), attachOuterCtesToExpr (cteDefs, r))
      | Q.ECollate (x, c) => Q.ECollate (attachOuterCtesToExpr (cteDefs, x), c)
      | Q.EBetween {value, negated, low, high} =>
          Q.EBetween {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                      low = attachOuterCtesToExpr (cteDefs, low),
                      high = attachOuterCtesToExpr (cteDefs, high)}
      | Q.EInList {value, negated, items} =>
          Q.EInList {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                     items = List.map (fn it => attachOuterCtesToExpr (cteDefs, it)) items}
      | Q.EInSelect {value, negated, query} =>
          Q.EInSelect {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                       query = attachOuterCtesToSelect (cteDefs, query)}
      | Q.EInTable {value, negated, schema, table, args} =>
          Q.EInTable {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                      schema = schema, table = table,
                      args = Option.map (List.map (fn a => attachOuterCtesToExpr (cteDefs, a))) args}
      | Q.ELike {value, negated, pattern, escape, isGlob} =>
          Q.ELike {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                   pattern = attachOuterCtesToExpr (cteDefs, pattern),
                   escape = Option.map (fn x => attachOuterCtesToExpr (cteDefs, x)) escape,
                   isGlob = isGlob}
      | Q.EMatch {value, negated, pattern, matchOp} =>
          Q.EMatch {value = attachOuterCtesToExpr (cteDefs, value), negated = negated,
                    pattern = attachOuterCtesToExpr (cteDefs, pattern), matchOp = matchOp}
      | Q.EIsNull {value, negated} =>
          Q.EIsNull {value = attachOuterCtesToExpr (cteDefs, value), negated = negated}
      | Q.ECast (x, t) => Q.ECast (attachOuterCtesToExpr (cteDefs, x), t)
      | Q.ECase {operand, whens, elseExpr} =>
          Q.ECase {operand = Option.map (fn x => attachOuterCtesToExpr (cteDefs, x)) operand,
                   whens = List.map (fn (w, t) =>
                     (attachOuterCtesToExpr (cteDefs, w), attachOuterCtesToExpr (cteDefs, t))) whens,
                   elseExpr = Option.map (fn x => attachOuterCtesToExpr (cteDefs, x)) elseExpr}
      | Q.ECall {name, distinct, args, star, filter, over} =>
          let
            fun mapB b =
              case b of
                Q.Preceding x => Q.Preceding (attachOuterCtesToExpr (cteDefs, x))
              | Q.Following x => Q.Following (attachOuterCtesToExpr (cteDefs, x))
              | _ => b
            fun mapW (Q.WindowSpec {baseName, partitionBy, orderBy, frame}) =
              Q.WindowSpec
                {baseName = baseName,
                 partitionBy = List.map (fn p => attachOuterCtesToExpr (cteDefs, p)) partitionBy,
                 orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                   Q.OrderTerm {expr = attachOuterCtesToExpr (cteDefs, expr),
                                order = order, nulls = nulls}) orderBy,
                 frame = Option.map (fn fr =>
                   {frameUnit = #frameUnit fr,
                    start = mapB (#start fr),
                    finish = Option.map mapB (#finish fr),
                    exclude = #exclude fr}) frame}
          in
            Q.ECall {name = name, distinct = distinct,
                     args = List.map (fn a => attachOuterCtesToExpr (cteDefs, a)) args,
                     star = star,
                     filter = Option.map (fn f => attachOuterCtesToExpr (cteDefs, f)) filter,
                     over = Option.map mapW over}
          end
      | Q.ESubquery q => Q.ESubquery (attachOuterCtesToSelect (cteDefs, q))
      | Q.EExists {negated, query} =>
          Q.EExists {negated = negated, query = attachOuterCtesToSelect (cteDefs, query)}
      | Q.ERaise _ => e
      | Q.ETuple xs => Q.ETuple (List.map (fn x => attachOuterCtesToExpr (cteDefs, x)) xs)

  fun planSelectInternal (ctx : plan_ctx, statsMap : table_stats StringMap.map,
                          scope : scope_env, sel : Q.select_stmt) : phys_op * real * real =
    let
      val Q.SelectStmt {recursive, ctes, head, compounds, orderBy, limit} = sel

      (* 1. Register CTEs into scope *)
      fun buildCteScope (cList : Q.cte list, sc : scope_env)
          : scope_env * (phys_op -> phys_op) =
        case cList of
          [] => (sc, fn bodyOp => bodyOp)
        | (cteItem as Q.Cte {name, columns, materialized, query}) :: rest =>
            let
              val k = norm name
              val Q.SelectStmt {head = cHead, compounds = cCompounds, orderBy = cOrderBy, limit = cLimit, ...} = query
              fun splitRec (cs, prefixRev) =
                case cs of
                  [] => NONE
                | (opC, coreC) :: cr =>
                    if selectCoreRefsName (k, coreC) then
                      SOME (List.rev prefixRev, opC, coreC, cr)
                    else
                      splitRec (cr, (opC, coreC) :: prefixRev)
              val recSplitOpt =
                if not (List.null cCompounds) then
                  splitRec (cCompounds, [])
                else NONE
            in
              case recSplitOpt of
                SOME (baseCompounds, combOp, stepCore, trailingCompounds) =>
                let
                  val () =
                    if combOp <> Q.Union andalso combOp <> Q.UnionAll then
                      raise PlanError ("circular reference: " ^ name)
                    else if not (List.null trailingCompounds) then
                      raise PlanError "recursive query cannot have compound clauses after recursive step"
                    else ()
                  val unionAll = (combOp = Q.UnionAll)
                  val baseSel = Q.SelectStmt
                    {recursive = false, ctes = [], head = cHead, compounds = baseCompounds,
                     orderBy = [], limit = NONE}
                  val (baseOp, bRows, bCost) = planSelectInternal (ctx, statsMap, sc, baseSel)
                  val bVis = visibleCols (opCols baseOp)
                  val nBVis = List.length bVis
                  val baseCols =
                    case columns of
                      NONE => bVis
                    | SOME cNames =>
                        if List.length cNames <> nBVis then
                          raise PlanError ("table " ^ name ^ " has " ^ Int.toString nBVis ^
                                           " values for " ^ Int.toString (List.length cNames) ^ " columns")
                        else
                          let
                            val bVisVec = Vector.fromList bVis
                            fun loop (_, [], acc) = List.rev acc
                              | loop (i, cname :: rest, acc) =
                                  let
                                    val c = Vector.sub (bVisVec, i)
                                    val col =
                                      {schema = NONE, table = SOME name, origTable = SOME name,
                                       name = cname, affinity = #affinity c,
                                       collation = #collation c, isRowid = false, hidden = false}
                                  in
                                    loop (i + 1, rest, col :: acc)
                                  end
                          in
                            loop (0, cNames, [])
                          end
                  val cteEntry = CteMat {name = name, cols = baseCols, isRecursive = true}
                  val scRec =
                    {cteMap = StringMap.insert (#cteMap sc, k, cteEntry),
                     cteDefs = #cteDefs sc @ [(true, cteItem)],
                     outerCols = #outerCols sc,
                     viewStack = #viewStack sc,
                     isAggFn = #isAggFn sc}
                  val () =
                    if selectCoreHasAgg (#isAggFn sc, stepCore) then
                      raise PlanError "recursive aggregate queries not supported"
                    else if selectCoreHasWindow stepCore then
                      raise PlanError "cannot use window functions in recursive queries"
                    else if selectCoreCountName (k, stepCore) > 1 then
                      raise PlanError ("multiple references to recursive table: " ^ name)
                    else ()
                  val stepSel = Q.SelectStmt
                    {recursive = false, ctes = [], head = stepCore, compounds = [],
                     orderBy = [], limit = NONE}
                  val (stepOp, _, _) = planSelectInternal (ctx, statsMap, scRec, stepSel)
                  val () =
                    if List.length (visibleCols (opCols stepOp)) <> nBVis then
                      raise PlanError "SELECTs to the left and right of compound do not have the same number of result columns"
                    else ()
                  val cOrderKeys =
                    if List.null cOrderBy then []
                    else resolveOrderTerms (cOrderBy, baseCols, baseCols)
                  val (scFinal, wrapRest) = buildCteScope (rest, scRec)
                  val _ = (bRows, bCost)
                  fun wrapBody bodyOp =
                    let val wrapped = wrapRest bodyOp
                    in
                      RecursiveCte
                        {name = name, unionAll = unionAll, baseOp = baseOp,
                         stepOp = stepOp, body = wrapped,
                         orderBy = cOrderKeys, limit = cLimit,
                         cols = opCols wrapped}
                    end
                in
                  (scFinal, wrapBody)
                end
              | NONE =>
              if materialized = SOME false then
                let
                  val scNext =
                    {cteMap = StringMap.insert (#cteMap sc, k,
                       CteInline {name = name, colNames = columns, query = query}),
                     cteDefs = #cteDefs sc @ [(false, cteItem)],
                     outerCols = #outerCols sc,
                     viewStack = #viewStack sc,
                     isAggFn = #isAggFn sc}
                in
                  buildCteScope (rest, scNext)
                end
              else
                let
                  val (cteOp, _, _) = planSelectInternal (ctx, statsMap, sc, query)
                  val rawVis = visibleCols (opCols cteOp)
                  val nRawVis = List.length rawVis
                  val cteCols =
                    case columns of
                      NONE =>
                        List.map (fn c =>
                          {schema = NONE, table = SOME name, origTable = SOME name,
                           name = #name c, affinity = #affinity c, collation = #collation c,
                           isRowid = false, hidden = false}) rawVis
                    | SOME cNames =>
                        if List.length cNames <> nRawVis then
                          raise PlanError ("table " ^ name ^ " has " ^ Int.toString nRawVis ^
                                           " values for " ^ Int.toString (List.length cNames) ^ " columns")
                        else
                          let
                            val rawVisVec = Vector.fromList rawVis
                            fun loop (_, [], acc) = List.rev acc
                              | loop (i, cname :: rest, acc) =
                                  let
                                    val baseC = Vector.sub (rawVisVec, i)
                                    val col =
                                      {schema = NONE, table = SOME name, origTable = SOME name,
                                       name = cname,
                                       affinity = #affinity baseC,
                                       collation = #collation baseC,
                                       isRowid = false, hidden = false}
                                  in
                                    loop (i + 1, rest, col :: acc)
                                  end
                          in
                            loop (0, cNames, [])
                          end
                  val scNext =
                    {cteMap = StringMap.insert (#cteMap sc, k,
                       CteMat {name = name, cols = cteCols, isRecursive = false}),
                     cteDefs = #cteDefs sc @ [(false, cteItem)],
                     outerCols = #outerCols sc,
                     viewStack = #viewStack sc,
                     isAggFn = #isAggFn sc}
                  val (scFinal, wrapRest) = buildCteScope (rest, scNext)
                  fun wrapBody bodyOp =
                    let val wrapped = wrapRest bodyOp
                    in
                      CteMaterialize
                        {name = name, colNames = columns, query = cteOp,
                         body = wrapped, cols = opCols wrapped}
                    end
                in
                  (scFinal, wrapBody)
                end
            end

      val (effScope, wrapCtes) = buildCteScope (ctes, scope)

      (* 2. Plan a single select_core *)
      fun planCore (sc : Q.select_core, topOrder : Q.order_term list, topLimit : {count : Q.expr, offset : Q.expr option} option)
          : phys_op * real * real * bool =
        case sc of
          Q.ValuesCore rows =>
            let
              val ncols = case rows of [] => 0 | r :: _ => List.length r
              val cols = List.tabulate (ncols, fn i =>
                {schema = NONE, table = NONE, origTable = NONE,
                 name = "column" ^ Int.toString (i + 1),
                 affinity = NONE, collation = NONE, isRowid = false, hidden = false})
              val nr = Real.fromInt (List.length rows)
            in
              (ValuesScan {cols = cols, rows = rows}, nr, nr, false)
            end
        | Q.SelectCore {distinct, columns = columns0, from, whereExpr = whereExpr0, groupBy = groupBy0, having = having0, windows = windows0} =>
            let
              val cteDefs = #cteDefs effScope
              val columns =
                if List.null cteDefs then columns0
                else List.map (fn rc =>
                  case rc of
                    Q.ResExpr (e, al) => Q.ResExpr (attachOuterCtesToExpr (cteDefs, e), al)
                  | _ => rc) columns0
              val whereExpr = Option.map (fn w => attachOuterCtesToExpr (cteDefs, w)) whereExpr0
              val groupBy = List.map (fn g => attachOuterCtesToExpr (cteDefs, g)) groupBy0
              val having = Option.map (fn h => attachOuterCtesToExpr (cteDefs, h)) having0
              val windows =
                List.map (fn (wn, Q.WindowSpec {baseName, partitionBy, orderBy = wOrd, frame}) =>
                  (wn, Q.WindowSpec
                    {baseName = baseName,
                     partitionBy = List.map (fn p => attachOuterCtesToExpr (cteDefs, p)) partitionBy,
                     orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                       Q.OrderTerm {expr = attachOuterCtesToExpr (cteDefs, expr),
                                    order = order, nulls = nulls}) wOrd,
                     frame = frame})) windows0
              val topOrder =
                if List.null cteDefs then topOrder
                else List.map (fn Q.OrderTerm {expr, order, nulls} =>
                  Q.OrderTerm {expr = attachOuterCtesToExpr (cteDefs, expr),
                               order = order, nulls = nulls}) topOrder
              val () =
                (case whereExpr of
                   SOME w => if exprHasWindow w then raise PlanError "misuse of window function" else ()
                 | NONE => ();
                 if List.exists exprHasWindow groupBy then
                   raise PlanError "misuse of window function"
                 else ();
                 case having of
                   SOME h => if exprHasWindow h then raise PlanError "misuse of window function" else ()
                 | NONE => ())
              val nextRelId = ref 0
              fun freshId () = let val i = !nextRelId in nextRelId := i + 1; i end

              fun lookupCat schemaOpt =
                case #catalogLookup ctx of
                  SOME f => f schemaOpt
                | NONE => #catalog ctx

              fun renameSubqueryCols (cols : out_col list, aliasOpt : string option,
                                      colNamesOpt : string list option) : out_col list =
                let val vis = visibleCols cols
                in
                  case colNamesOpt of
                    NONE =>
                      List.map (fn c =>
                        {schema = NONE, table = aliasOpt, origTable = #origTable c,
                         name = #name c, affinity = #affinity c, collation = #collation c,
                         isRowid = false, hidden = false}) vis
                  | SOME cns =>
                      let
                        val visVec = Vector.fromList vis
                        val nVis = Vector.length visVec
                        val () =
                          if List.length cns <> nVis then
                            raise PlanError ("table " ^ Option.getOpt (aliasOpt, "subquery") ^
                                             " has " ^ Int.toString nVis ^
                                             " values for " ^ Int.toString (List.length cns) ^ " columns")
                          else ()
                        fun loop (_, [], acc) = List.rev acc
                          | loop (i, cn :: rest, acc) =
                              let
                                val c = Vector.sub (visVec, i)
                                val col =
                                  {schema = NONE, table = aliasOpt, origTable = aliasOpt,
                                   name = cn,
                                   affinity = #affinity c,
                                   collation = #collation c,
                                   isRowid = false, hidden = false}
                              in
                                loop (i + 1, rest, col :: acc)
                              end
                      in
                        loop (0, cns, [])
                      end
                end

              fun leafStars (rel : rel_entry) : (Q.expr * out_col) list =
                List.map (fn (c : out_col) =>
                  (Q.EColumn {schema = #schema c, table = #table c, column = #name c}, c))
                  (visibleCols (#cols rel))

              fun buildJoinTree (tr : Q.table_ref) : join_tree * (Q.expr * out_col) list =
                case tr of
                  Q.FromTable {schema, name, args, alias, indexedBy, notIndexed} =>
                    let val k = norm name
                    in
                      (* 1. CTE? *)
                      case (schema, StringMap.find (#cteMap effScope, k)) of
                        (NONE, SOME (CteMat {name = cteN, cols = cteCols, ...})) =>
                          let
                            val effAlias = Option.getOpt (alias, cteN)
                            val renamed = renameSubqueryCols (cteCols, SOME effAlias, NONE)
                            val rel : rel_entry =
                              {relId = freshId (), alias = SOME effAlias, origName = SOME cteN,
                               cols = renamed,
                               source = SrcOp {alias = SOME effAlias,
                                               subOp = CteScan {name = cteN, alias = SOME effAlias, cols = renamed},
                                               estRows = 100.0, estCost = 100.0}}
                          in
                            (JtLeaf rel, leafStars rel)
                          end
                      | (NONE, SOME (CteInline {name = cteN, colNames, query})) =>
                          let
                            val (subOp, sr, scost) = planSelectInternal (ctx, statsMap, effScope, query)
                            val effAlias = Option.getOpt (alias, cteN)
                            val renamed = renameSubqueryCols (opCols subOp, SOME effAlias, colNames)
                            val subOp' = retagSubqueryOp (subOp, renamed)
                            val rel : rel_entry =
                              {relId = freshId (), alias = SOME effAlias, origName = SOME cteN,
                               cols = renamed,
                               source = SrcOp {alias = SOME effAlias, subOp = subOp',
                                               estRows = sr, estCost = scost}}
                          in
                            (JtLeaf rel, leafStars rel)
                          end
                      | _ =>
                          let
                            val cat = lookupCat schema
                          in
                            (* 2. Table? *)
                            case S.findTable (cat, name) of
                              SOME tbl =>
                                let
                                  val cols = tableOutCols (schema, tbl, alias)
                                  val effAlias = Option.getOpt (alias, #name tbl)
                                  val rel : rel_entry =
                                    {relId = freshId (), alias = SOME effAlias,
                                     origName = SOME (#name tbl), cols = cols,
                                     source = SrcBase
                                       {schema = schema, table = tbl, alias = alias,
                                        indexedBy = indexedBy, notIndexed = notIndexed,
                                        vtabArgs = Option.getOpt (args, [])}}
                                in
                                  (JtLeaf rel, leafStars rel)
                                end
                            | NONE =>
                                (* 3. View? *)
                                (case S.findView (cat, name) of
                                   SOME vw =>
                                     if StringSet.member (#viewStack effScope, k) then
                                       raise PlanError ("view " ^ #name vw ^ " is circularly defined")
                                     else
                                       let
                                         val subScope =
                                           {cteMap = #cteMap effScope,
                                            cteDefs = #cteDefs effScope,
                                            outerCols = #outerCols effScope,
                                            viewStack = StringSet.add (#viewStack effScope, k),
                                            isAggFn = #isAggFn effScope}
                                         val (subOp, sr, scost) =
                                           planSelectInternal (ctx, statsMap, subScope, #query vw)
                                         val effAlias = Option.getOpt (alias, #name vw)
                                         val renamed =
                                           renameSubqueryCols (opCols subOp, SOME effAlias, #colNames vw)
                                         val subOp' = retagSubqueryOp (subOp, renamed)
                                         val rel : rel_entry =
                                           {relId = freshId (), alias = SOME effAlias,
                                            origName = SOME (#name vw), cols = renamed,
                                            source = SrcOp {alias = SOME effAlias, subOp = subOp',
                                                            estRows = sr, estCost = scost}}
                                       in
                                         (JtLeaf rel, leafStars rel)
                                       end
                                 | NONE =>
                                     (* 4. Eponymous virtual table? (like json_each/json_tree) *)
                                     (case #vtabBestIndex ctx of
                                        SOME _ =>
                                          if norm name = "json_each" orelse norm name = "json_tree" then
                                            let
                                              val synTbl : S.table_info =
                                                {name = name, rootPage = 0w0,
                                                 columns =
                                                   List.map (fn cn =>
                                                     {name = cn, typeName = "", affinity = SqliteValue.AffinityBlob,
                                                      notNull = false, defaultExpr = NONE, primaryKeyOrder = 0,
                                                      collation = "BINARY", generated = NONE, hidden = false})
                                                     ["key", "value", "type", "atom", "id", "parent", "fullkey", "path"] @
                                                   List.map (fn cn =>
                                                     {name = cn, typeName = "", affinity = SqliteValue.AffinityBlob,
                                                      notNull = false, defaultExpr = NONE, primaryKeyOrder = 0,
                                                      collation = "BINARY", generated = NONE, hidden = true})
                                                     ["root", "path"],
                                                 integerPkCol = NONE, autoIncrement = false,
                                                 withoutRowid = false, strict = false, checkExprs = [],
                                                 foreignKeys = [], indexes = [],
                                                 virtualModule = SOME (name, []), sql = ""}
                                              val cols = tableOutCols (schema, synTbl, alias)
                                              val effAlias = Option.getOpt (alias, name)
                                              val rel : rel_entry =
                                                {relId = freshId (), alias = SOME effAlias,
                                                 origName = SOME name, cols = cols,
                                                 source = SrcBase
                                                   {schema = schema, table = synTbl, alias = alias,
                                                    indexedBy = indexedBy, notIndexed = notIndexed,
                                                    vtabArgs = Option.getOpt (args, [])}}
                                            in
                                              (JtLeaf rel, leafStars rel)
                                            end
                                          else raise PlanError ("no such table: " ^ name)
                                      | NONE => raise PlanError ("no such table: " ^ name)))
                          end
                    end
                | Q.FromSubquery {query, alias} =>
                    let
                      val (subOp, sr, scost) = planSelectInternal (ctx, statsMap, effScope, query)
                      val effAlias = Option.getOpt (alias, "_sub")
                      val renamed = renameSubqueryCols (opCols subOp, SOME effAlias, NONE)
                      val subOp' = retagSubqueryOp (subOp, renamed)
                      val rel : rel_entry =
                        {relId = freshId (), alias = alias, origName = NONE, cols = renamed,
                         source = SrcOp {alias = alias, subOp = subOp', estRows = sr, estCost = scost}}
                    in
                      (JtLeaf rel, leafStars rel)
                    end
                | Q.FromJoin {left, kind, natural, right, on, using} =>
                    let
                      val (lTree, lStars) = buildJoinTree left
                      val (rTree, rStars) = buildJoinTree right
                      val joinColsNames : string list =
                        if natural then
                          let
                            val (_, revNames) =
                              List.foldl (fn ((_, lc : out_col), (seen, acc)) =>
                                let val lk = norm (#name lc)
                                in
                                  if StringSet.member (seen, lk) then (seen, acc)
                                  else if List.exists (fn (_, rc : out_col) => norm (#name rc) = lk) rStars then
                                    (StringSet.add (seen, lk), #name lc :: acc)
                                  else (seen, acc)
                                end) (StringSet.empty, []) lStars
                          in
                            List.rev revNames
                          end
                        else Option.getOpt (using, [])
                      val naturalOrUsingOn : Q.expr list =
                        List.map (fn cn =>
                          let
                            val lcOpt = List.find (fn (_, c : out_col) => norm (#name c) = norm cn) lStars
                            val rcOpt = List.find (fn (_, c : out_col) => norm (#name c) = norm cn) rStars
                          in
                            case (lcOpt, rcOpt) of
                              (SOME (le, _), SOME (re, _)) => Q.EBinary (Q.OpEq, le, re)
                            | _ => raise PlanError ("cannot join using column " ^ cn)
                          end) joinColsNames
                      val explicitOn =
                        case on of
                          NONE => []
                        | SOME oe => splitConjuncts oe
                      val mergedStars =
                        if List.null joinColsNames then lStars @ rStars
                        else
                          let
                            val joinColSet =
                              List.foldl (fn (cn, s) => StringSet.add (s, norm cn)) StringSet.empty joinColsNames
                            val needCoalesce = (kind = Q.JoinRight orelse kind = Q.JoinFull)
                            val lStars' =
                              if not needCoalesce then lStars
                              else
                                List.map (fn (le, lc : out_col) =>
                                  let val lk = norm (#name lc)
                                  in
                                    if StringSet.member (joinColSet, lk) then
                                      case List.find (fn (_, rc : out_col) => norm (#name rc) = lk) rStars of
                                        SOME (re, _) =>
                                          (Q.ECall {name = "coalesce", distinct = false,
                                                    args = [le, re], star = false,
                                                    filter = NONE, over = NONE},
                                           {schema = NONE, table = NONE, origTable = NONE,
                                            name = #name lc, affinity = #affinity lc,
                                            collation = #collation lc, isRowid = false,
                                            hidden = false})
                                      | NONE => (le, lc)
                                    else (le, lc)
                                  end) lStars
                            val rStars' =
                              List.filter (fn (_, rc : out_col) =>
                                not (StringSet.member (joinColSet, norm (#name rc)))) rStars
                          in
                            lStars' @ rStars'
                          end
                    in
                      (JtJoin {left = lTree, right = rTree, kind = kind,
                               onPreds = naturalOrUsingOn @ explicitOn},
                       mergedStars)
                    end

              val (jtOpt, allRels, rawCols, starItems) =
                case from of
                  NONE => (NONE, [], [], [])
                | SOME tr =>
                    let
                      val (jt, stars) = buildJoinTree tr
                      val rels = collectTreeRels jt
                      val rCols = List.concat (List.map #cols rels)
                    in
                      (SOME jt, rels, rCols, stars)
                    end

              val isAggFnOpt = #isAggFn effScope
              val projPairsInit = expandResultColumnsWithStarItems (columns, starItems, rawCols, rawCols)
              val projOutColsInit = List.map #2 projPairsInit
              val nProjInit64 = Int64.fromInt (List.length projPairsInit)

              fun resolveGroupByTerm (g : Q.expr) : Q.expr =
                let
                  val (base, explColl) = stripCollate g
                  fun wrapColl e =
                    case explColl of
                      NONE => e
                    | SOME c => Q.ECollate (e, c)
                in
                  case base of
                    Q.ELiteral (SqliteValue.Int idx64) =>
                      if idx64 >= 1 andalso idx64 <= nProjInit64 then
                        let
                          val idx = Int64.toInt idx64 - 1
                          val (pe, _) = Option.valOf (SqliteUtil.listNthOpt (projPairsInit, idx))
                        in
                          if exprHasAggWith isAggFnOpt pe then
                            raise PlanError "misuse of aggregate function in GROUP BY"
                          else if exprHasWindow pe then
                            raise PlanError "misuse of window function in GROUP BY"
                          else wrapColl pe
                        end
                      else
                        raise PlanError ("GROUP BY term out of range - should be between 1 and " ^
                                         Int.toString (List.length projPairsInit))
                  | Q.EColumn (cr as {schema = NONE, table = NONE, column = _}) =>
                      (case resolveColInList (rawCols, cr) of
                         SOME _ => g
                       | NONE =>
                           (case resolveColInList (projOutColsInit, cr) of
                              SOME idx =>
                                let val (pe, _) = Option.valOf (SqliteUtil.listNthOpt (projPairsInit, idx))
                                in
                                  if exprHasAggWith isAggFnOpt pe orelse exprHasWindow pe then g
                                  else wrapColl pe
                                end
                            | NONE => g))
                  | _ => g
                end

              val groupBy = List.map resolveGroupByTerm groupBy

              val (basePlan, baseEstRows, baseCost, scanCols, ordSatisfiedByScan) =
                case jtOpt of
                  NONE =>
                    let
                      val one = OneRow {cols = []}
                      val filtered =
                        case whereExpr of
                          NONE => one
                        | SOME w => Filter {child = one, pred = w, cols = []}
                    in
                      (filtered, 1.0, 1.0, [], List.null topOrder)
                    end
                | SOME jt =>
                    let
                      fun collectJoinTreeExprs (t : join_tree) : Q.expr list =
                        case t of
                          JtLeaf rel =>
                            (case #source rel of
                               SrcBase {vtabArgs, ...} => vtabArgs
                             | _ => [])
                        | JtJoin {left, right, onPreds, ...} =>
                            onPreds @ collectJoinTreeExprs left @ collectJoinTreeExprs right

                      fun frameBoundExprs (b : Q.frame_bound) : Q.expr list =
                        case b of
                          Q.Preceding x => [x]
                        | Q.Following x => [x]
                        | _ => []

                      (* Determine needed table column indices for covering index detection *)
                      val winScopeExprs =
                        List.concat (List.map (fn (_, Q.WindowSpec {partitionBy, orderBy = wOrd, frame, ...}) =>
                          partitionBy @
                          List.map (fn Q.OrderTerm {expr, ...} => expr) wOrd @
                          (case frame of
                             NONE => []
                           | SOME {start, finish, ...} =>
                               frameBoundExprs start @
                               (case finish of NONE => [] | SOME f => frameBoundExprs f))) windows)
                      val allNeededExprs =
                        collectJoinTreeExprs jt @
                        (case whereExpr of NONE => [] | SOME w => [w]) @
                        groupBy @
                        (case having of NONE => [] | SOME h => [h]) @
                        winScopeExprs @
                        (List.map (fn Q.OrderTerm {expr, ...} => expr) topOrder) @
                        (List.concat (List.map (fn rc =>
                          case rc of Q.ResExpr (e, _) => [e] | _ => []) columns))
                      val allNeededRefs =
                        List.concat (List.map (fn ex => exprColRefsWithCat (SOME (#catalog ctx), ex)) allNeededExprs)
                      val hasGlobalStar =
                        List.exists (fn rc => case rc of Q.ResAll => true | _ => false) columns
                      val tableStarSet =
                        List.foldl (fn (rc, s) =>
                          case rc of Q.ResTableAll t => StringSet.add (s, norm t) | _ => s)
                          StringSet.empty columns

                      fun neededForRelId (rid : int) : int list =
                        case List.find (fn (r : rel_entry) => #relId r = rid) allRels of
                          NONE => []
                        | SOME rel =>
                            case #source rel of
                              SrcBase {table, ...} =>
                                let
                                  val needsAll =
                                    hasGlobalStar orelse
                                    (case #alias rel of SOME a => StringSet.member (tableStarSet, norm a) | NONE => false) orelse
                                    (case #origName rel of SOME n => StringSet.member (tableStarSet, norm n) | NONE => false)
                                in
                                  if needsAll then
                                    List.tabulate (List.length (#columns table), fn i => i)
                                  else
                                    let
                                      val acc = ref []
                                    in
                                      List.app (fn cr =>
                                        case resolveTableColIdx (rel, table, Q.EColumn cr) of
                                          (SOME ci, _) => if ci >= 0 then acc := ci :: !acc else ()
                                        | _ => ()) allNeededRefs;
                                      !acc
                                    end
                                end
                            | _ => []

                      val hasWinAny =
                        List.exists (fn rc =>
                          case rc of Q.ResExpr (e, _) => exprHasWindow e | _ => false) columns orelse
                        List.exists (fn Q.OrderTerm {expr, ...} => exprHasWindow expr) topOrder
                      val isAggOrWin =
                        not (List.null groupBy) orelse Option.isSome having orelse
                        hasWinAny orelse
                        List.exists (fn rc =>
                          case rc of
                            Q.ResExpr (e, _) => exprHasAggWith isAggFnOpt e
                          | _ => false) columns
                      val preSortKeys =
                        if not isAggOrWin andalso not (List.null topOrder) then
                          resolveOrderForScan (topOrder, projPairsInit, rawCols)
                        else if not (List.null groupBy) andalso not hasWinAny then
                          List.map (fn g =>
                            let
                              val (base, explColl) = stripCollate g
                              val coll =
                                case explColl of
                                  SOME c => c
                                | NONE =>
                                    (case base of
                                       Q.EColumn cr =>
                                         (case resolveColInList (rawCols, cr) of
                                            SOME i =>
                                              Option.getOpt
                                                (Option.mapPartial #collation (SqliteUtil.listNthOpt (rawCols, i)), "BINARY")
                                          | NONE => "BINARY")
                                     | _ => "BINARY")
                            in
                              {expr = g, order = Q.Asc, nulls = NONE, collation = coll}
                            end) groupBy
                        else []

                      val wPreds = case whereExpr of NONE => [] | SOME w => splitConjuncts w
                      val joined = planJoinTree
                        {ctx = ctx, statsMap = statsMap, jt = jt, allRels = allRels,
                         wherePreds = wPreds, neededColsForRel = neededForRelId,
                         orderTerms = preSortKeys}
                    in
                      (#planOp joined, #estRows joined, #cost joined,
                       opCols (#planOp joined), #orderSatisfied joined)
                    end

              (* 3. Check aggregates / GROUP BY / HAVING / WINDOW / ORDER BY *)
              val hasAggInCols =
                List.exists (fn rc =>
                  case rc of Q.ResExpr (e, _) => exprHasAggWith isAggFnOpt e | _ => false) columns
              val hasAggInOrder =
                List.exists (fn Q.OrderTerm {expr, ...} => exprHasAggWith isAggFnOpt expr) topOrder
              val hasAggInWinSpecs =
                List.exists (fn (_, Q.WindowSpec {partitionBy, orderBy = wOrd, ...}) =>
                  List.exists (exprHasAggWith isAggFnOpt) partitionBy orelse
                  List.exists (fn Q.OrderTerm {expr, ...} => exprHasAggWith isAggFnOpt expr) wOrd) windows
              val isAgg =
                not (List.null groupBy) orelse Option.isSome having orelse
                hasAggInCols orelse hasAggInOrder orelse hasAggInWinSpecs
              val hasWin =
                List.exists (fn rc =>
                  case rc of Q.ResExpr (e, _) => exprHasWindow e | _ => false) columns orelse
                List.exists (fn Q.OrderTerm {expr, ...} => exprHasWindow expr) topOrder

              (* Detect if basePlan already streams rows ordered by groupBy *)
              fun baseMatchesGroupBy (planNode : phys_op, grpExprs : Q.expr list) : string list option =
                if List.null grpExprs then NONE
                else
                  let
                    fun checkIdx (tbl : S.table_info, aliasOpt : string option,
                                  idx : S.index_info, eqLen : int, hasRange : bool) =
                      if hasRange then NONE
                      else
                        let
                          val effAlias = Option.getOpt (aliasOpt, #name tbl)
                          val relDummy : rel_entry =
                            {relId = 0, alias = SOME effAlias, origName = SOME (#name tbl),
                             cols = tableOutCols (NONE, tbl, aliasOpt),
                             source = SrcBase {schema = NONE, table = tbl, alias = aliasOpt,
                                               indexedBy = NONE, notIndexed = false, vtabArgs = []}}
                          val remCols = List.drop (#cols idx, Int.min (eqLen, List.length (#cols idx)))
                          fun matchList (gs : Q.expr list, ics : S.index_col_info list, collsRev : string list) =
                            case gs of
                              [] => SOME (List.rev collsRev)
                            | g :: gr =>
                                (case ics of
                                   [] => NONE
                                 | ic :: icr =>
                                     (case exprMatchesIndexCol (relDummy, tbl, ic, g) of
                                        SOME (coll, _) => matchList (gr, icr, coll :: collsRev)
                                      | NONE => NONE))
                        in
                          matchList (grpExprs, remCols, [])
                        end
                  in
                    case planNode of
                      IndexScan {table, alias, index, ...} =>
                        checkIdx (table, alias, index, 0, false)
                    | IndexRangeSeek {table, alias, index, range, ...} =>
                        checkIdx (table, alias, index, List.length (#eqPrefix range),
                                  Option.isSome (#rangeCol range))
                    | CoveringIndexScan {table, alias, index, rangeOpt, ...} =>
                        (case rangeOpt of
                           NONE => checkIdx (table, alias, index, 0, false)
                         | SOME rng =>
                             checkIdx (table, alias, index, List.length (#eqPrefix rng),
                                       Option.isSome (#rangeCol rng)))
                    | _ => NONE
                  end

              val (postAggOp, postAggCols, aggRows, aggOrdSat, sortPlanOpt) =
                if isAgg then
                  let
                    val projPairs = expandResultColumnsWithStarItems (columns, starItems, rawCols, scanCols)
                    val aggsRev = ref []
                    val aggCounter = ref 0
                    val havingRewritten =
                      Option.map (fn h => extractAggsAndRewriteWith (isAggFnOpt, h, aggsRev, aggCounter)) having
                    val windowsRewritten =
                      if not hasWin then windows
                      else
                        let
                          fun rewWinBound b =
                            case b of
                              Q.Preceding x => Q.Preceding (extractAggsAndRewriteWith (isAggFnOpt, x, aggsRev, aggCounter))
                            | Q.Following x => Q.Following (extractAggsAndRewriteWith (isAggFnOpt, x, aggsRev, aggCounter))
                            | _ => b
                        in
                          List.map (fn (wn, Q.WindowSpec {baseName, partitionBy, orderBy = wOrd, frame}) =>
                            (wn, Q.WindowSpec
                              {baseName = baseName,
                               partitionBy = List.map (fn p => extractAggsAndRewriteWith (isAggFnOpt, p, aggsRev, aggCounter)) partitionBy,
                               orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                                 Q.OrderTerm {expr = extractAggsAndRewriteWith (isAggFnOpt, expr, aggsRev, aggCounter),
                                              order = order, nulls = nulls}) wOrd,
                               frame = Option.map (fn fr =>
                                 {frameUnit = #frameUnit fr,
                                  start = rewWinBound (#start fr),
                                  finish = Option.map rewWinBound (#finish fr),
                                  exclude = #exclude fr}) frame})) windows
                        end
                    val projRewritten =
                      List.map (fn (e, c) => (extractAggsAndRewriteWith (isAggFnOpt, e, aggsRev, aggCounter), c)) projPairs
                    val outCols = List.map #2 projRewritten
                    val (allProjRewritten, allOutCols, sortKeys, needRename) =
                      if List.null topOrder then (projRewritten, outCols, [], false)
                      else
                        planOrderPost
                          (topOrder, projRewritten, scanCols,
                           fn ex => extractAggsAndRewriteWith (isAggFnOpt, ex, aggsRev, aggCounter))
                    val aggSpecs = List.rev (!aggsRev)
                    val (aggPostExprs, aggOutCols) =
                      if not hasWin then (allProjRewritten, allOutCols)
                      else
                        let
                          val basePass =
                            List.map (fn (c : out_col) =>
                              let val colNm = if #isRowid c then "rowid" else #name c
                              in (Q.EColumn {schema = #schema c, table = #table c, column = colNm}, c)
                              end) scanCols
                          val aggPass =
                            List.tabulate (List.length aggSpecs, fn i =>
                              let
                                val nm = "__agg_" ^ Int.toString i
                                val colDef : out_col =
                                  {schema = NONE, table = SOME "__sqlite_agg", origTable = NONE,
                                   name = nm, affinity = NONE, collation = NONE,
                                   isRowid = false, hidden = true}
                              in
                                (Q.EColumn {schema = NONE, table = SOME "__sqlite_agg", column = nm}, colDef)
                              end)
                          val combined = basePass @ aggPass
                        in
                          (combined, List.map #2 combined)
                        end
                    val aggOp =
                      case baseMatchesGroupBy (basePlan, groupBy) of
                        SOME gColls =>
                          StreamAggregate
                            {child = basePlan,
                             groupBy = groupBy,
                             groupColls = gColls,
                             aggs = aggSpecs,
                             having = havingRewritten,
                             postExprs = aggPostExprs,
                             cols = aggOutCols}
                      | NONE =>
                          let
                            val gColls =
                              List.map (fn g =>
                                let
                                  val (base, explColl) = stripCollate g
                                in
                                  case explColl of
                                    SOME c => c
                                  | NONE =>
                                      (case base of
                                         Q.EColumn cr =>
                                           (case resolveColInList (scanCols, cr) of
                                              SOME i =>
                                                Option.getOpt
                                                  (Option.mapPartial #collation (SqliteUtil.listNthOpt (scanCols, i)), "BINARY")
                                            | NONE =>
                                                (case resolveColInList (outCols, cr) of
                                                   SOME i =>
                                                     Option.getOpt
                                                       (Option.mapPartial #collation (SqliteUtil.listNthOpt (outCols, i)), "BINARY")
                                                 | NONE => "BINARY"))
                                       | _ => "BINARY")
                                end) groupBy
                          in
                            HashAggregate
                              {child = basePlan,
                               groupBy = groupBy,
                               groupColls = gColls,
                               aggs = aggSpecs,
                               having = havingRewritten,
                               postExprs = aggPostExprs,
                               cols = aggOutCols}
                          end
                    val finalAggOrWinOp =
                      if hasWin then
                        WindowEval {child = aggOp, specs = windowsRewritten, exprs = allProjRewritten, cols = allOutCols}
                      else
                        aggOp
                  in
                    (finalAggOrWinOp, outCols, Real.max (1.0, baseEstRows * 0.2), false,
                     if List.null sortKeys then NONE else SOME (sortKeys, allOutCols, needRename))
                  end
                else
                  let
                    val projPairs = expandResultColumnsWithStarItems (columns, starItems, rawCols, scanCols)
                    val outCols = List.map #2 projPairs
                    val willSort = not (List.null topOrder) andalso (not ordSatisfiedByScan orelse distinct)
                    val (allPairs, allOutCols, sortKeys, needRename) =
                      if not willSort then (projPairs, outCols, [], false)
                      else planOrderPost (topOrder, projPairs, scanCols, fn ex => ex)
                    val opNode =
                      if hasWin then
                        WindowEval {child = basePlan, specs = windows, exprs = allPairs, cols = allOutCols}
                      else
                        Project {child = basePlan, exprs = allPairs, cols = allOutCols}
                  in
                    (opNode, outCols, baseEstRows, ordSatisfiedByScan,
                     if not willSort then NONE else SOME (sortKeys, allOutCols, needRename))
                  end

              (* 4. DISTINCT, ORDER BY & LIMIT/OFFSET (if top-level single core) *)
              fun trimToPostAgg (node : phys_op, needRename : bool) : phys_op =
                if not needRename then node
                else
                  let
                    fun mkPairs (cs, i, acc) =
                      case cs of
                        [] => List.rev acc
                      | c :: rest =>
                          mkPairs (rest, i + 1,
                            (Q.EColumn {schema = NONE, table = NONE, column = "__p_" ^ Int.toString i}, c) :: acc)
                  in
                    Project {child = node, exprs = mkPairs (postAggCols, 0, []), cols = postAggCols}
                  end

              fun wrapLimit (node : phys_op) : phys_op =
                case topLimit of
                  NONE => node
                | SOME {count, offset} =>
                    LimitOffset {child = node, limitExpr = count, offsetExpr = offset, cols = postAggCols}

              val finalCoreOp =
                case sortPlanOpt of
                  NONE =>
                    let
                      val dOp =
                        if distinct then Distinct {child = postAggOp, cols = postAggCols}
                        else postAggOp
                    in
                      wrapLimit dOp
                    end
                | SOME (sortKeys, fullCols, needRename) =>
                    if distinct andalso needRename then
                      let
                        val sortedOp = Sort {child = postAggOp, keys = sortKeys, cols = fullCols}
                        val trimmedOp = trimToPostAgg (sortedOp, true)
                        val distOp = Distinct {child = trimmedOp, cols = postAggCols}
                      in
                        wrapLimit distOp
                      end
                    else if distinct then
                      let
                        val distOp = Distinct {child = postAggOp, cols = postAggCols}
                      in
                        case topLimit of
                          NONE => Sort {child = distOp, keys = sortKeys, cols = postAggCols}
                        | SOME {count, offset} =>
                            TopN {child = distOp, keys = sortKeys,
                                  limitExpr = count, offsetExpr = offset, cols = postAggCols}
                      end
                    else
                      let
                        val sortedOp =
                          case topLimit of
                            NONE => Sort {child = postAggOp, keys = sortKeys, cols = fullCols}
                          | SOME {count, offset} =>
                              TopN {child = postAggOp, keys = sortKeys,
                                    limitExpr = count, offsetExpr = offset, cols = fullCols}
                      in
                        trimToPostAgg (sortedOp, needRename)
                      end
            in
              (finalCoreOp, aggRows, baseCost, aggOrdSat)
            end

      val (rootOp, estR, estC) =
        if List.null compounds then
          let val (op0, r0, c0, _) = planCore (head, orderBy, limit)
          in (wrapCtes op0, r0, c0)
          end
        else
          let
            val (headOp, r0, c0, _) = planCore (head, [], NONE)
            val headCols = opCols headOp
            fun mkComp cOp =
              case cOp of
                Q.Union => CompUnion
              | Q.UnionAll => CompUnionAll
              | Q.Intersect => CompIntersect
              | Q.Except => CompExcept
            val compOp =
              List.foldl (fn ((cKind, core), accOp) =>
                let val (rOp, _, _, _) = planCore (core, [], NONE)
                in
                  if List.length (opCols rOp) <> List.length headCols then
                    raise PlanError "SELECTs to the left and right of compound do not have the same number of result columns"
                  else
                    Compound {kind = mkComp cKind, left = accOp, right = rOp, cols = headCols}
                end) headOp compounds
            val withOrder =
              if List.null orderBy then
                case limit of
                  NONE => compOp
                | SOME {count, offset} =>
                    LimitOffset {child = compOp, limitExpr = count, offsetExpr = offset, cols = headCols}
              else
                let val sks = resolveOrderTerms (orderBy, headCols, headCols)
                in
                  case limit of
                    NONE => Sort {child = compOp, keys = sks, cols = headCols}
                  | SOME {count, offset} =>
                      TopN {child = compOp, keys = sks, limitExpr = count, offsetExpr = offset, cols = headCols}
                end
          in
            (wrapCtes withOrder, r0, c0)
          end
    in
      (rootOp, estR, estC)
    end

  (* ====================================================================== *)
  (* EXPLAIN QUERY PLAN (eqp_row) & Native EXPLAIN (plan_step) & Pretty     *)
  (* ====================================================================== *)

  fun buildEqp (rootOp : phys_op) : eqp_row list =
    let
      val nextId = ref 1
      val rows = ref []
      fun emit (parent : int, detail : string) : int =
        let val id = !nextId
        in nextId := id + 1;
           rows := {id = id, parent = parent, notused = 0, detail = detail} :: !rows;
           id
        end
      fun visit (parent : int, node : phys_op) : unit =
        case node of
          Empty _ => ()
        | OneRow _ => ()
        | ValuesScan _ => ignore (emit (parent, "SCAN CONSTANT ROW"))
        | TableScan {table, alias, ...} =>
            ignore (emit (parent, "SCAN " ^ eqpTableName (table, alias)))
        | RowidSeek {table, alias, ...} =>
            let val pkCol =
                  case #integerPkCol table of
                    SOME ci => #name (Option.valOf (SqliteUtil.listNthOpt (#columns table, ci)))
                  | NONE => "rowid"
            in
              ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                    " USING INTEGER PRIMARY KEY (" ^ pkCol ^ "=?)"))
            end
        | RowidRangeSeek {table, alias, range, ...} =>
            let val pkCol =
                  case #integerPkCol table of
                    SOME ci => #name (Option.valOf (SqliteUtil.listNthOpt (#columns table, ci)))
                  | NONE => "rowid"
            in
              ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                    " USING INTEGER PRIMARY KEY (" ^
                                    condDescForRowidRange (pkCol, range) ^ ")"))
            end
        | RowidInSeek {table, alias, ...} =>
            let val pkCol =
                  case #integerPkCol table of
                    SOME ci => #name (Option.valOf (SqliteUtil.listNthOpt (#columns table, ci)))
                  | NONE => "rowid"
            in
              ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                    " USING INTEGER PRIMARY KEY (" ^ pkCol ^ "=?)"))
            end
        | IndexScan {table, alias, index, ...} =>
            ignore (emit (parent, "SCAN " ^ eqpTableName (table, alias) ^
                                  " USING INDEX " ^ #name index))
        | IndexRangeSeek {table, alias, index, range, ...} =>
            let val cdesc = condDescForRange (indexColNames (table, index), range)
            in
              ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                    " USING INDEX " ^ #name index ^ " (" ^ cdesc ^ ")"))
            end
        | CoveringIndexScan {table, alias, index, rangeOpt, ...} =>
            (case rangeOpt of
               NONE =>
                 ignore (emit (parent, "SCAN " ^ eqpTableName (table, alias) ^
                                       " USING COVERING INDEX " ^ #name index))
             | SOME range =>
                 let val cdesc = condDescForRange (indexColNames (table, index), range)
                 in
                   ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                         " USING COVERING INDEX " ^ #name index ^ " (" ^ cdesc ^ ")"))
                 end)
        | IndexInSeek {table, alias, index, eqPrefix, inColPos, covering, ...} =>
            let
              val colVec = Vector.fromList (indexColNames (table, index))
              val pNames = List.map (fn (t : eq_key_term) => Vector.sub (colVec, #colPos t) ^ "=?") eqPrefix
              val icName = Vector.sub (colVec, inColPos) ^ "=?"
              val cdesc = String.concatWith " AND " (pNames @ [icName])
              val kw = if covering then "COVERING INDEX " else "INDEX "
            in
              ignore (emit (parent, "SEARCH " ^ eqpTableName (table, alias) ^
                                    " USING " ^ kw ^ #name index ^ " (" ^ cdesc ^ ")"))
            end
        | OrUnionByRowid {branches, ...} =>
            let val pid = emit (parent, "MULTI-INDEX OR")
            in List.app (fn br => visit (pid, br)) branches
            end
        | VtabScan {table, alias, idxNum, idxStr, ...} =>
            ignore (emit (parent, "SCAN " ^ eqpTableName (table, alias) ^
                                  " VIRTUAL TABLE INDEX " ^ Int.toString idxNum ^ ":" ^ idxStr))
        | Filter {child, ...} => visit (parent, child)
        | Project {child, ...} => visit (parent, child)
        | NestedLoopJoin {left, right, ...} =>
            (visit (parent, left); visit (parent, right))
        | HashJoin {left, right, ...} =>
            (visit (parent, left);
             let val bid = emit (parent, "BLOOM FILTER / HASH TABLE")
             in visit (bid, right)
             end)
        | Sort {child, ...} =>
            (visit (parent, child);
             ignore (emit (parent, "USE TEMP B-TREE FOR ORDER BY")))
        | TopN {child, ...} =>
            (visit (parent, child);
             ignore (emit (parent, "USE TEMP B-TREE FOR ORDER BY")))
        | HashAggregate {child, groupBy, ...} =>
            (visit (parent, child);
             if not (List.null groupBy) then
               ignore (emit (parent, "USE TEMP B-TREE FOR GROUP BY"))
             else ())
        | StreamAggregate {child, ...} =>
            visit (parent, child)
        | Distinct {child, ...} =>
            (visit (parent, child);
             ignore (emit (parent, "USE TEMP B-TREE FOR DISTINCT")))
        | Compound {kind, left, right, ...} =>
            let
              val kw =
                case kind of
                  CompUnion => "UNION USING TEMP B-TREE"
                | CompUnionAll => "UNION ALL"
                | CompIntersect => "INTERSECT USING TEMP B-TREE"
                | CompExcept => "EXCEPT USING TEMP B-TREE"
              val cid = emit (parent, "COMPOUND QUERY")
              val lid = emit (cid, "LEFT-MOST SUBQUERY")
              val () = visit (lid, left)
              val rid = emit (cid, kw)
            in
              visit (rid, right)
            end
        | LimitOffset {child, ...} => visit (parent, child)
        | CteMaterialize {name, query, body, ...} =>
            let
              val mid = emit (parent, "MATERIALIZE " ^ name)
              val () = visit (mid, query)
            in
              visit (parent, body)
            end
        | RecursiveCte {name, baseOp, stepOp, body, ...} =>
            let
              val mid = emit (parent, "MATERIALIZE " ^ name)
              val () = visit (mid, baseOp)
              val () = visit (mid, stepOp)
            in
              visit (parent, body)
            end
        | CteScan {name, ...} => ignore (emit (parent, "SCAN " ^ name))
        | WindowEval {child, ...} =>
            (visit (parent, child);
             ignore (emit (parent, "CO-ROUTINE WINDOW")))
        | DmlPlan {tag, ...} => ignore (emit (parent, tag))
    in
      visit (0, rootOp);
      List.rev (!rows)
    end

  fun buildExplainSteps (rootOp : phys_op) : plan_step list =
    let
      val addr = ref 0
      val steps = ref []
      fun emit (opcode : string, p1 : int, p2 : int, p3 : int, p4 : string, p5 : int, comment : string) : unit =
        let val a = !addr
        in addr := a + 1;
           steps := {addr = a, opcode = opcode, p1 = p1, p2 = p2, p3 = p3,
                     p4 = p4, p5 = p5, comment = comment} :: !steps
        end
      val curId = ref 0
      fun nextCur () = let val c = !curId in curId := c + 1; c end
      fun walk (node : phys_op) : unit =
        case node of
          Empty _ => emit ("Null", 0, 0, 0, "", 0, "empty")
        | OneRow _ => emit ("Once", 0, 0, 0, "", 0, "single constant row")
        | ValuesScan {rows, ...} =>
            emit ("Values", 0, List.length rows, 0, "", 0, "constant rows")
        | TableScan {table, dir, ...} =>
            let val c = nextCur ()
            in emit ("OpenRead", c, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "table " ^ #name table);
               emit (if dir = ScanDesc then "Last" else "Rewind", c, 0, 0, "", 0, "");
               emit (if dir = ScanDesc then "Prev" else "Next", c, 0, 0, "", 0, "")
            end
        | RowidSeek {table, ...} =>
            let val c = nextCur ()
            in emit ("OpenRead", c, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "rowid seek");
               emit ("SeekRowid", c, 0, 0, "", 0, #name table)
            end
        | RowidRangeSeek {table, range, ...} =>
            let val c = nextCur ()
            in emit ("OpenRead", c, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "rowid range");
               emit (if #desc range then "SeekLE" else "SeekGE", c, 0, 0, "", 0, "");
               emit (if #desc range then "Prev" else "Next", c, 0, 0, "", 0, "")
            end
        | RowidInSeek {table, items, ...} =>
            let val c = nextCur ()
            in emit ("OpenRead", c, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "rowid IN (" ^ Int.toString (List.length items) ^ ")");
               emit ("SeekRowid", c, 0, 0, "", 0, "loop IN")
            end
        | IndexScan {table, index, dir, ...} =>
            let val ic = nextCur () val tc = nextCur ()
            in emit ("OpenRead", ic, Word32.toInt (#rootPage index), List.length (#cols index),
                     #name index, 0, "index " ^ #name index);
               emit ("OpenRead", tc, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "");
               emit (if dir = ScanDesc then "Last" else "Rewind", ic, 0, 0, "", 0, "");
               emit ("IdxRowid", ic, 0, 0, "", 0, "");
               emit ("SeekRowid", tc, 0, 0, "", 0, "");
               emit (if dir = ScanDesc then "Prev" else "Next", ic, 0, 0, "", 0, "")
            end
        | IndexRangeSeek {table, index, range, ...} =>
            let val ic = nextCur () val tc = nextCur ()
            in emit ("OpenRead", ic, Word32.toInt (#rootPage index), List.length (#cols index),
                     #name index, 0, "index range");
               emit ("OpenRead", tc, Word32.toInt (#rootPage table), List.length (#columns table),
                     #name table, 0, "");
               emit (if #desc range then "SeekLE" else "SeekGE", ic, 0, 0, "", 0, "");
               emit ("IdxRowid", ic, 0, 0, "", 0, "");
               emit ("SeekRowid", tc, 0, 0, "", 0, "");
               emit (if #desc range then "Prev" else "Next", ic, 0, 0, "", 0, "")
            end
        | CoveringIndexScan {index, dir, ...} =>
            let val ic = nextCur ()
            in emit ("OpenRead", ic, Word32.toInt (#rootPage index), List.length (#cols index),
                     #name index, 0, "covering index");
               emit (if dir = ScanDesc then "Last" else "Rewind", ic, 0, 0, "", 0, "");
               emit ("Column", ic, 0, 0, "", 0, "covering");
               emit (if dir = ScanDesc then "Prev" else "Next", ic, 0, 0, "", 0, "")
            end
        | IndexInSeek {index, items, covering, ...} =>
            let val ic = nextCur ()
            in emit ("OpenRead", ic, Word32.toInt (#rootPage index), List.length (#cols index),
                     #name index, 0, "index IN (" ^ Int.toString (List.length items) ^ ")");
               if not covering then emit ("IdxRowid", ic, 0, 0, "", 0, "") else ()
            end
        | OrUnionByRowid {branches, ...} =>
            (emit ("RowSetAdd", 0, 0, 0, "", 0, "OR union");
             List.app walk branches;
             emit ("RowSetRead", 0, 0, 0, "", 0, ""))
        | VtabScan {table, idxNum, idxStr, ...} =>
            let val c = nextCur ()
            in emit ("VOpen", c, 0, 0, #name table, 0, "");
               emit ("VFilter", c, idxNum, 0, idxStr, 0, "");
               emit ("VNext", c, 0, 0, "", 0, "")
            end
        | Filter {child, ...} => (walk child; emit ("Filter", 0, 0, 0, "", 0, ""))
        | Project {child, exprs, ...} =>
            (walk child; emit ("ResultRow", 0, List.length exprs, 0, "", 0, ""))
        | NestedLoopJoin {left, right, ...} => (walk left; walk right)
        | HashJoin {left, right, ...} =>
            (walk right;
             emit ("HashBuild", 0, 0, 0, "", 0, "");
             walk left;
             emit ("HashProbe", 0, 0, 0, "", 0, ""))
        | Sort {child, keys, ...} =>
            (walk child;
             emit ("SorterOpen", 0, List.length keys, 0, "", 0, "");
             emit ("SorterSort", 0, 0, 0, "", 0, ""))
        | TopN {child, keys, ...} =>
            (walk child;
             emit ("TopN", 0, List.length keys, 0, "", 0, "bounded heap"))
        | HashAggregate {child, aggs, ...} =>
            (walk child;
             emit ("AggStep", 0, List.length aggs, 0, "", 0, "");
             emit ("AggFinal", 0, List.length aggs, 0, "", 0, ""))
        | StreamAggregate {child, aggs, ...} =>
            (walk child;
             emit ("AggStep", 0, List.length aggs, 0, "", 0, "streaming");
             emit ("AggFinal", 0, List.length aggs, 0, "", 0, ""))
        | Distinct {child, ...} =>
            (walk child; emit ("HashDistinct", 0, 0, 0, "", 0, ""))
        | Compound {kind, left, right, ...} =>
            let val nm =
                  case kind of
                    CompUnion => "Union"
                  | CompUnionAll => "UnionAll"
                  | CompIntersect => "Intersect"
                  | CompExcept => "Except"
            in walk left; walk right; emit (nm, 0, 0, 0, "", 0, "")
            end
        | LimitOffset {child, ...} => (walk child; emit ("Limit", 0, 0, 0, "", 0, ""))
        | CteMaterialize {name, query, body, ...} =>
            (emit ("BeginSub", 0, 0, 0, name, 0, ""); walk query; walk body)
        | RecursiveCte {name, baseOp, stepOp, body, ...} =>
            (emit ("BeginRecCte", 0, 0, 0, name, 0, ""); walk baseOp; walk stepOp; walk body)
        | CteScan {name, ...} => emit ("ScanCte", 0, 0, 0, name, 0, "")
        | WindowEval {child, ...} => (walk child; emit ("WindowEval", 0, 0, 0, "", 0, ""))
        | DmlPlan {tag, ...} => emit ("Dml", 0, 0, 0, tag, 0, "")
    in
      emit ("Init", 0, 0, 0, "", 0, "Start");
      walk rootOp;
      emit ("Halt", 0, 0, 0, "", 0, "");
      List.rev (!steps)
    end

  fun prettyOp (node : phys_op) : unit Pretty.doc =
    let
      fun wrap (hdr : string, children : unit Pretty.doc list) : unit Pretty.doc =
        if List.null children then Pretty.text hdr
        else
          Pretty.concat
            [Pretty.text hdr,
             Pretty.nest 2 (Pretty.concat (List.map (fn d => Pretty.concat [Pretty.line, d]) children))]
    in
      case node of
        Empty _ => Pretty.text "Empty"
      | OneRow _ => Pretty.text "OneRow"
      | ValuesScan {rows, ...} => Pretty.text ("ValuesScan(" ^ Int.toString (List.length rows) ^ ")")
      | TableScan {table, dir, ...} =>
          Pretty.text ("TableScan(" ^ #name table ^ (if dir = ScanDesc then " DESC" else "") ^ ")")
      | RowidSeek {table, ...} => Pretty.text ("RowidSeek(" ^ #name table ^ ")")
      | RowidRangeSeek {table, ...} => Pretty.text ("RowidRangeSeek(" ^ #name table ^ ")")
      | RowidInSeek {table, items, ...} =>
          Pretty.text ("RowidInSeek(" ^ #name table ^ ", " ^ Int.toString (List.length items) ^ ")")
      | IndexScan {table, index, dir, ...} =>
          Pretty.text ("IndexScan(" ^ #name table ^ "." ^ #name index ^
                       (if dir = ScanDesc then " DESC" else "") ^ ")")
      | IndexRangeSeek {table, index, ...} =>
          Pretty.text ("IndexRangeSeek(" ^ #name table ^ "." ^ #name index ^ ")")
      | CoveringIndexScan {table, index, ...} =>
          Pretty.text ("CoveringIndexScan(" ^ #name table ^ "." ^ #name index ^ ")")
      | IndexInSeek {table, index, covering, ...} =>
          Pretty.text ((if covering then "Covering" else "") ^ "IndexInSeek(" ^
                       #name table ^ "." ^ #name index ^ ")")
      | OrUnionByRowid {table, branches, ...} =>
          wrap ("OrUnionByRowid(" ^ #name table ^ ")", List.map prettyOp branches)
      | VtabScan {table, idxNum, idxStr, ...} =>
          Pretty.text ("VtabScan(" ^ #name table ^ ", " ^ Int.toString idxNum ^ ":" ^ idxStr ^ ")")
      | Filter {child, ...} => wrap ("Filter", [prettyOp child])
      | Project {child, ...} => wrap ("Project", [prettyOp child])
      | NestedLoopJoin {left, right, ...} => wrap ("NestedLoopJoin", [prettyOp left, prettyOp right])
      | HashJoin {left, right, ...} => wrap ("HashJoin", [prettyOp left, prettyOp right])
      | Sort {child, ...} => wrap ("Sort", [prettyOp child])
      | TopN {child, ...} => wrap ("TopN", [prettyOp child])
      | HashAggregate {child, ...} => wrap ("HashAggregate", [prettyOp child])
      | StreamAggregate {child, ...} => wrap ("StreamAggregate", [prettyOp child])
      | Distinct {child, ...} => wrap ("Distinct", [prettyOp child])
      | Compound {kind, left, right, ...} =>
          let val nm =
                case kind of
                  CompUnion => "Union"
                | CompUnionAll => "UnionAll"
                | CompIntersect => "Intersect"
                | CompExcept => "Except"
          in wrap (nm, [prettyOp left, prettyOp right])
          end
      | LimitOffset {child, ...} => wrap ("LimitOffset", [prettyOp child])
      | CteMaterialize {name, query, body, ...} =>
          wrap ("CteMaterialize(" ^ name ^ ")", [prettyOp query, prettyOp body])
      | RecursiveCte {name, baseOp, stepOp, body, ...} =>
          wrap ("RecursiveCte(" ^ name ^ ")", [prettyOp baseOp, prettyOp stepOp, prettyOp body])
      | CteScan {name, ...} => Pretty.text ("CteScan(" ^ name ^ ")")
      | WindowEval {child, ...} => wrap ("WindowEval", [prettyOp child])
      | DmlPlan {tag, ...} => Pretty.text ("DmlPlan(" ^ tag ^ ")")
    end

  fun compileSelectWithAgg {ctx : plan_ctx, query : Q.select_stmt,
                          isAggregateFn : (string -> bool) option} : compiled_plan =
    let
      val statsMap = buildStatsMap (#stat1 ctx)
      val (pCount, nParams) = collectAllParams query
      val emptyScope : scope_env =
        {cteMap = StringMap.empty, cteDefs = [], outerCols = [],
         viewStack = StringSet.empty, isAggFn = isAggregateFn}
      val (rootOp, _, _) = planSelectInternal (ctx, statsMap, emptyScope, query)
      val cNames = List.map #name (visibleCols (opCols rootOp))
    in
      {rootOp = rootOp,
       colNames = cNames,
       paramCount = pCount,
       namedParams = nParams,
       readOnly = true,
       eqp = buildEqp rootOp,
       steps = buildExplainSteps rootOp}
    end

  fun compileSelect {ctx : plan_ctx, query : Q.select_stmt} : compiled_plan =
    compileSelectWithAgg {ctx = ctx, query = query, isAggregateFn = NONE}
end
