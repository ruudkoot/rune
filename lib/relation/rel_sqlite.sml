(* Demand-loaded `lib/sqlite` backend implementing `RelPlan.backend_source`
   with full SQL query pushdown (`WHERE`, `INNER`/`LEFT JOIN`, `GROUP BY`,
   `HAVING`, `ORDER BY`, `LIMIT`, `DISTINCT`), hybrid SQL+UDF predicate
   splitting, and bidirectional table export/import.

   Implements: REL_SQLITE *)
structure RelSqlite :> REL_SQLITE =
struct
  (* ---- Monotonic Identifiers & Handoff Probe for Same-Backend Joins ---- *)

  local
    val nextConnId = ref 1
    val nextAliasId = ref 1
  in
    fun allocConnId () : int =
      let val id = !nextConnId
      in nextConnId := id + 1; id end

    fun freshAlias () : string =
      let val id = !nextAliasId
      in nextAliasId := id + 1; "_t" ^ Int.toString id end
  end

  val probePrefix : string = "\000__REL_SQLITE_PROBE__"
  val maxPushParams : int = 999

  (* ---- SQL Quoting & Column Kind Validation ---- *)

  fun hasNulByte (s : string) : bool =
    CharVector.exists (fn c => c = #"\000") s

  fun validateIdent (ctx : string, what : string, s : string) : unit =
    if s = "" then
      raise Rel.SchemaError (ctx ^ ": " ^ what ^ " cannot be empty")
    else if hasNulByte s then
      raise Rel.SchemaError (ctx ^ ": " ^ what ^ " cannot contain NUL byte")
    else ()

  fun quoteIdent (s : string) : string =
    if s = "" orelse hasNulByte s then
      raise Rel.SchemaError "RelSqlite: SQL identifier cannot be empty or contain NUL byte"
    else
      SqliteSql.quoteIdent s

  fun kindSupported (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KInt => true
    | RelCol.KInt64 => true
    | RelCol.KReal => true
    | RelCol.KBool => true
    | RelCol.KString => true
    | RelCol.KDate => true
    | _ => false

  fun sqlTypeOfKind (k : RelCol.col_kind) : string =
    case k of
      RelCol.KInt => "INTEGER"
    | RelCol.KInt64 => "INTEGER"
    | RelCol.KReal => "REAL"
    | RelCol.KBool => "INTEGER"
    | RelCol.KString => "TEXT"
    | RelCol.KDate => "TEXT"
    | _ => raise Rel.SchemaError ("RelSqlite: unsupported SQL column type '" ^ RelCol.kindToString k ^ "'")

  fun anyColOfKind (name : string, k : RelCol.col_kind) : RelCol.any_col =
    case k of
      RelCol.KInt => RelCol.any (RelCol.int name)
    | RelCol.KInt64 => RelCol.any (RelCol.int64 name)
    | RelCol.KReal => RelCol.any (RelCol.real name)
    | RelCol.KBool => RelCol.any (RelCol.bool name)
    | RelCol.KString => RelCol.any (RelCol.string name)
    | RelCol.KDate => RelCol.any (RelCol.date name)
    | _ => raise Rel.SchemaError ("RelSqlite: unsupported SQL column type '" ^ RelCol.kindToString k ^ "'")

  fun validateCols (ctx : string, cols : RelCol.any_col list) : (string * RelCol.col_kind) list =
    let
      val () =
        if List.null cols then
          raise Rel.SchemaError (ctx ^ ": column list cannot be empty")
        else ()
      val seen = StringTable.new (List.length cols * 2 + 4)
    in
      List.map (fn c =>
        let
          val nm = RelCol.anyName c
          val k = RelCol.anyKind c
        in
          validateIdent (ctx, "column name", nm);
          if StringTable.member (seen, nm) then
            raise Rel.SchemaError (ctx ^ ": duplicate column '" ^ nm ^ "'")
          else StringTable.insert (seen, nm, ());
          if not (kindSupported k) then
            raise Rel.SchemaError (ctx ^ ": unsupported SQL column type '" ^ RelCol.kindToString k ^ "' on '" ^ nm ^ "'")
          else (nm, k)
        end) cols
    end

  fun stripTrailingSemicolon (sql : string) : string =
    let
      fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      val n = String.size sql
      fun trimEnd i =
        if i <= 0 then 0
        else
          let val c = String.sub (sql, i - 1)
          in if isSpace c orelse c = #";" then trimEnd (i - 1) else i end
      fun trimStart i len =
        if i >= len then len
        else if isSpace (String.sub (sql, i)) then trimStart (i + 1) len
        else i
      val e = trimEnd n
      val s = trimStart 0 e
    in
      String.substring (sql, s, e - s)
    end

  type sql_frag = string * SqliteValue.value list

  fun sqlLitToFrag (l : RelColInternal.sql_lit) : sql_frag option =
    case l of
      RelColInternal.SLNull => SOME ("NULL", [])
    | RelColInternal.SLInt n => SOME ("?", [SqliteValue.Int (Int64.fromInt n)])
    | RelColInternal.SLInt64 n => SOME ("?", [SqliteValue.Int n])
    | RelColInternal.SLReal r =>
        if not (Real.isFinite r) then NONE
        else SOME ("?", [SqliteValue.Real r])
    | RelColInternal.SLBool b => SOME (if b then "1" else "0", [])
    | RelColInternal.SLStr s => SOME ("?", [SqliteValue.Text s])
    | RelColInternal.SLDate d => SOME ("?", [SqliteValue.Text (CalendarFormat.toIsoDate d)])

  (* ---- Connection Identity (`backendId`) ---- *)

  fun backendIdOfDb (db : Sqlite.db) : string =
    let
      fun fallbackId () =
        let
          val idStr = Int.toString (allocConnId ())
          val rows = (Sqlite.query (db, "PRAGMA database_list", [])) handle Sqlite.SqliteError _ => []
          val mainFile =
            case List.find (fn r => (Sqlite.colText (r, 1) handle _ => "") = "main") rows of
              SOME r => (Sqlite.colText (r, 2) handle _ => "")
            | NONE => ""
        in
          if mainFile <> "" andalso mainFile <> ":memory:" then
            "sqlite:file:" ^ mainFile
          else
            "sqlite:mem:" ^ idStr
        end
    in
      case Sqlite.queryOne (db, "SELECT _rel_sqlite_conn_id()", []) of
        SOME r => "sqlite:conn:" ^ Sqlite.colText (r, 0)
      | NONE => fallbackId ()
    end
    handle Sqlite.SqliteError _ =>
      let
        val idStr = Int.toString (allocConnId ())
      in
        (Sqlite.createScalarFn
           (db, {name = "_rel_sqlite_conn_id", arity = SOME 0, deterministic = true},
            fn _ => SqliteValue.Text idStr);
         case Sqlite.queryOne (db, "SELECT _rel_sqlite_conn_id()", []) of
           SOME r => "sqlite:conn:" ^ Sqlite.colText (r, 0)
         | NONE => "sqlite:conn:" ^ idStr)
        handle Sqlite.SqliteError _ =>
          let
            val rows = (Sqlite.query (db, "PRAGMA database_list", [])) handle Sqlite.SqliteError _ => []
            val mainFile =
              case List.find (fn r => (Sqlite.colText (r, 1) handle _ => "") = "main") rows of
                SOME r => (Sqlite.colText (r, 2) handle _ => "")
              | NONE => ""
          in
            if mainFile <> "" andalso mainFile <> ":memory:" then
              "sqlite:file:" ^ mainFile
            else
              "sqlite:mem:" ^ idStr
          end
      end

  (* ---- Internal Query AST & SQL Renderer ---- *)

  datatype from_node =
      FTable of {table : string, alias : string}
    | FSubquery of {sql : string, params : SqliteValue.value list, alias : string}
    | FJoin of {kind : RelPlanInternal.join_kind, left : from_node, right : from_node,
                on : (sql_frag * sql_frag) list}

  type col_binding = {
    outName : string,
    sqlExpr : string,
    params : SqliteValue.value list,
    kind : RelCol.col_kind
  }

  type sort_item = {
    expr : string,
    params : SqliteValue.value list,
    dir : RelExprInternal.sort_dir,
    nulls : RelExprInternal.null_order
  }

  type sql_query = {
    from : from_node,
    cols : col_binding list,
    whereSqls : sql_frag list,
    groupBy : sql_frag list option,
    distinct : bool,
    orderBy : sort_item list,
    limit : int option,
    pushedFilter : bool,
    pushedJoin : bool,
    pushedGroupBy : bool,
    pushedCols : string list,
    pushedLimit : int option
  }

  local
    val handoffRef : sql_query option ref = ref NONE
  in
    fun setHandoff (q : sql_query) : unit = handoffRef := SOME q
    fun clearHandoff () : unit = handoffRef := NONE
    fun takeHandoff () : sql_query option =
      let val res = !handoffRef
      in handoffRef := NONE; res end
  end

  fun aliasesOfFrom (f : from_node) : string list =
    case f of
      FTable {alias, ...} => [alias]
    | FSubquery {alias, ...} => [alias]
    | FJoin {left, right, ...} => aliasesOfFrom left @ aliasesOfFrom right

  fun aliasesOverlap (a1 : string list, a2 : string list) : bool =
    List.exists (fn x => List.exists (fn y => x = y) a2) a1

  fun renderFrom (f : from_node) : sql_frag =
    case f of
      FTable {table, alias} => (quoteIdent table ^ " AS " ^ quoteIdent alias, [])
    | FSubquery {sql, params, alias} => ("(" ^ sql ^ ") AS " ^ quoteIdent alias, params)
    | FJoin {kind, left, right, on} =>
        let
          val kw =
            case kind of
              RelPlanInternal.JoinInner => " INNER JOIN "
            | RelPlanInternal.JoinLeft => " LEFT JOIN "
            | _ => " INNER JOIN "
          val (lSql, lParams) = renderFrom left
          val (rSqlRaw, rParams) = renderFrom right
          val rSql =
            case right of
              FJoin _ => "(" ^ rSqlRaw ^ ")"
            | _ => rSqlRaw
          val (onClause, onParams) =
            case on of
              [] => ("1 = 1", [])
            | _ =>
                let
                  val parts = List.map (fn ((le, _), (re, _)) => "(" ^ le ^ " = " ^ re ^ ")") on
                  val ps = List.concat (List.map (fn ((_, lp), (_, rp)) => lp @ rp) on)
                in
                  (String.concatWith " AND " parts, ps)
                end
        in
          (lSql ^ kw ^ rSql ^ " ON (" ^ onClause ^ ")", lParams @ rParams @ onParams)
        end

  fun renderSortItem ({expr, dir, nulls, ...} : sort_item) : string =
    let
      val dStr = case dir of RelExprInternal.Asc => "ASC" | RelExprInternal.Desc => "DESC"
      val nStr = case nulls of RelExprInternal.NullsFirst => "NULLS FIRST" | RelExprInternal.NullsLast => "NULLS LAST"
    in
      expr ^ " " ^ dStr ^ " " ^ nStr
    end

  fun renderSqlWithAliases (q : sql_query, aliasMap : (string * string) option) : sql_frag =
    let
      val selKw = if #distinct q then "SELECT DISTINCT " else "SELECT "
      fun colAlias (i, outName) =
        case aliasMap of
          NONE => outName
        | SOME (pfx, _) => pfx ^ "_c" ^ Int.toString i
      fun mapCols (_, []) = []
        | mapCols (i, {outName, sqlExpr, ...} :: rest) =
            (sqlExpr ^ " AS " ^ quoteIdent (colAlias (i, outName))) :: mapCols (i + 1, rest)
      val projStr = String.concatWith ", " (mapCols (0, #cols q))
      val colParams = List.concat (List.map #params (#cols q))
      val (fromSql, fromParams) = renderFrom (#from q)
      val fromStr = " FROM " ^ fromSql
      val (whereStr, whereParams) =
        case #whereSqls q of
          [] => ("", [])
        | ws =>
            (" WHERE " ^ String.concatWith " AND " (List.map (fn (w, _) => "(" ^ w ^ ")") ws),
             List.concat (List.map #2 ws))
      val (groupStr, groupParams) =
        case #groupBy q of
          NONE => ("", [])
        | SOME [] => ("", [])
        | SOME ks =>
            (" GROUP BY " ^ String.concatWith ", " (List.map #1 ks),
             List.concat (List.map #2 ks))
      val (orderStr, orderParams) =
        case #orderBy q of
          [] => ("", [])
        | os =>
            (" ORDER BY " ^ String.concatWith ", " (List.map renderSortItem os),
             List.concat (List.map #params os))
      val limitStr =
        case #limit q of
          NONE => ""
        | SOME n => " LIMIT " ^ Int.toString n
    in
      (selKw ^ projStr ^ fromStr ^ whereStr ^ groupStr ^ orderStr ^ limitStr,
       colParams @ fromParams @ whereParams @ groupParams @ orderParams)
    end

  fun renderSql (q : sql_query) : sql_frag = renderSqlWithAliases (q, NONE)

  fun wrapSubquery (q : sql_query) : sql_query =
    let
      val alias = freshAlias ()
      val aliasQ = quoteIdent alias
      val (sql, params) = renderSql q
      val cols' =
        List.map (fn {outName, kind, ...} =>
          {outName = outName, sqlExpr = aliasQ ^ "." ^ quoteIdent outName, params = [], kind = kind}) (#cols q)
    in
      {
        from = FSubquery {sql = sql, params = params, alias = alias},
        cols = cols',
        whereSqls = [],
        groupBy = NONE,
        distinct = false,
        orderBy = [],
        limit = NONE,
        pushedFilter = #pushedFilter q,
        pushedJoin = #pushedJoin q,
        pushedGroupBy = #pushedGroupBy q,
        pushedCols = #pushedCols q,
        pushedLimit = #pushedLimit q
      }
    end

  fun wrapSubqueryForJoin (q : sql_query) : sql_query =
    let
      val alias = freshAlias ()
      val aliasQ = quoteIdent alias
      val (sql, params) = renderSqlWithAliases (q, SOME (alias, alias))
      fun mkCols (_, []) = []
        | mkCols (i, {outName, kind, ...} :: rest) =
            {outName = outName,
             sqlExpr = aliasQ ^ "." ^ quoteIdent (alias ^ "_c" ^ Int.toString i),
             params = [],
             kind = kind}
            :: mkCols (i + 1, rest)
    in
      {
        from = FSubquery {sql = sql, params = params, alias = alias},
        cols = mkCols (0, #cols q),
        whereSqls = [],
        groupBy = NONE,
        distinct = false,
        orderBy = [],
        limit = NONE,
        pushedFilter = #pushedFilter q,
        pushedJoin = #pushedJoin q,
        pushedGroupBy = #pushedGroupBy q,
        pushedCols = #pushedCols q,
        pushedLimit = #pushedLimit q
      }
    end

  fun fromContainsSubquery (f : from_node) : bool =
    case f of
      FTable _ => false
    | FSubquery _ => true
    | FJoin {left, right, ...} => fromContainsSubquery left orelse fromContainsSubquery right

  fun findColBinding (cols : col_binding list, nm : string) : col_binding option =
    List.find (fn c => #outName c = nm) cols

  (* ---- Expression & Aggregate Translation to SQLite SQL ---- *)

  fun cmpOpSql (c : RelExprInternal.cmp_op) : string =
    case c of
      RelExprInternal.CmpEq => "="
    | RelExprInternal.CmpNe => "<>"
    | RelExprInternal.CmpLt => "<"
    | RelExprInternal.CmpLe => "<="
    | RelExprInternal.CmpGt => ">"
    | RelExprInternal.CmpGe => ">="

  fun exprToSql (colLookup : string -> col_binding option) (inPred : bool) (ast : RelExprInternal.expr_ast) : sql_frag option =
    let
      fun goVal a = exprToSql colLookup false a
      fun goPred a = exprToSql colLookup true a
      fun wrap2Val (s, ps) = if inPred then (s, ps) else ("COALESCE((" ^ s ^ "), 0)", ps)
    in
      case ast of
        RelExprInternal.ECol {name, kind, ...} =>
          if not (kindSupported kind) then NONE
          else
            (case colLookup name of
               SOME b => if #kind b = kind then SOME (#sqlExpr b, #params b) else NONE
             | NONE => NONE)
      | RelExprInternal.ELit l => sqlLitToFrag l
      | RelExprInternal.EOpaqueLit _ => NONE
      | RelExprInternal.EIf (c, t, f) =>
          (case (goVal c, goVal t, goVal f) of
             (SOME (cs, cp), SOME (ts, tp), SOME (fs, fp)) =>
               SOME ("(CASE WHEN COALESCE((" ^ cs ^ "), 0) <> 0 THEN (" ^ ts ^ ") ELSE (" ^ fs ^ ") END)",
                     cp @ tp @ fp)
           | _ => NONE)
      | RelExprInternal.ERealBin (opR, x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) =>
               let
                 val sym =
                   case opR of
                     RelExprInternal.RAdd => "+"
                   | RelExprInternal.RSub => "-"
                   | RelExprInternal.RMul => "*"
                   | RelExprInternal.RDiv => "/"
               in
                 case opR of
                   RelExprInternal.RDiv => SOME ("(CAST((" ^ xs ^ ") AS REAL) / (" ^ ys ^ "))", xp @ yp)
                 | _ => SOME ("((" ^ xs ^ ") " ^ sym ^ " (" ^ ys ^ "))", xp @ yp)
               end
           | _ => NONE)
      | RelExprInternal.ERealNeg x =>
          Option.map (fn (xs, xp) => ("(-(" ^ xs ^ "))", xp)) (goVal x)
      | RelExprInternal.ERealAbs x =>
          Option.map (fn (xs, xp) => ("ABS(" ^ xs ^ ")", xp)) (goVal x)
      | RelExprInternal.EIntBin (opI, x, y) =>
          (case opI of
             RelExprInternal.IDiv => NONE
           | RelExprInternal.IMod => NONE
           | _ =>
               (case (goVal x, goVal y) of
                  (SOME (xs, xp), SOME (ys, yp)) =>
                    let
                      val sym =
                        case opI of
                          RelExprInternal.IAdd => "+"
                        | RelExprInternal.ISub => "-"
                        | RelExprInternal.IMul => "*"
                        | RelExprInternal.IDiv => "/"
                        | RelExprInternal.IMod => "%"
                    in
                      SOME ("((" ^ xs ^ ") " ^ sym ^ " (" ^ ys ^ "))", xp @ yp)
                    end
                | _ => NONE))
      | RelExprInternal.EIntNeg x =>
          Option.map (fn (xs, xp) => ("(-(" ^ xs ^ "))", xp)) (goVal x)
      | RelExprInternal.EIntAbs x =>
          Option.map (fn (xs, xp) => ("ABS(" ^ xs ^ ")", xp)) (goVal x)
      | RelExprInternal.EInt64Bin (opI, x, y) =>
          (case opI of
             RelExprInternal.I64Div => NONE
           | _ =>
               (case (goVal x, goVal y) of
                  (SOME (xs, xp), SOME (ys, yp)) =>
                    let
                      val sym =
                        case opI of
                          RelExprInternal.I64Add => "+"
                        | RelExprInternal.I64Sub => "-"
                        | RelExprInternal.I64Mul => "*"
                        | RelExprInternal.I64Div => "/"
                    in
                      SOME ("((" ^ xs ^ ") " ^ sym ^ " (" ^ ys ^ "))", xp @ yp)
                    end
                | _ => NONE))
      | RelExprInternal.EIntToReal x =>
          Option.map (fn (xs, xp) => ("CAST((" ^ xs ^ ") AS REAL)", xp)) (goVal x)
      | RelExprInternal.EInt64ToReal x =>
          Option.map (fn (xs, xp) => ("CAST((" ^ xs ^ ") AS REAL)", xp)) (goVal x)
      | RelExprInternal.ERealToInt x =>
          Option.map (fn (xs, xp) => ("CAST((" ^ xs ^ ") AS INTEGER)", xp)) (goVal x)
      | RelExprInternal.EStrConcat (x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) => SOME ("((" ^ xs ^ ") || (" ^ ys ^ "))", xp @ yp)
           | _ => NONE)
      | RelExprInternal.EStrLen x =>
          Option.map (fn (xs, xp) => ("OCTET_LENGTH(" ^ xs ^ ")", xp)) (goVal x)
      | RelExprInternal.EStrUpper x =>
          Option.map (fn (xs, xp) => ("UPPER(" ^ xs ^ ")", xp)) (goVal x)
      | RelExprInternal.EStrLower x =>
          Option.map (fn (xs, xp) => ("LOWER(" ^ xs ^ ")", xp)) (goVal x)
      | RelExprInternal.EStrContains (x, s) =>
          Option.map (fn (xs, xp) =>
            wrap2Val ("INSTR(" ^ xs ^ ", ?) > 0", xp @ [SqliteValue.Text s]))
            (goVal x)
      | RelExprInternal.ECmp2 (c, x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) =>
               SOME (wrap2Val ("(" ^ xs ^ ") " ^ cmpOpSql c ^ " (" ^ ys ^ ")", xp @ yp))
           | _ => NONE)
      | RelExprInternal.ECmp3 (c, x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) =>
               SOME ("((" ^ xs ^ ") " ^ cmpOpSql c ^ " (" ^ ys ^ "))", xp @ yp)
           | _ => NONE)
      | RelExprInternal.EEqMissing (x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) =>
               SOME ("((" ^ xs ^ ") IS (" ^ ys ^ "))", xp @ yp)
           | _ => NONE)
      | RelExprInternal.EAnd2 (x, y) =>
          if inPred then
            (case (goPred x, goPred y) of
               (SOME (xs, xp), SOME (ys, yp)) => SOME ("((" ^ xs ^ ") AND (" ^ ys ^ "))", xp @ yp)
             | _ => NONE)
          else
            (case (goVal x, goVal y) of
               (SOME (xs, xp), SOME (ys, yp)) =>
                 SOME ("(COALESCE((" ^ xs ^ "), 0) <> 0 AND COALESCE((" ^ ys ^ "), 0) <> 0)", xp @ yp)
             | _ => NONE)
      | RelExprInternal.EOr2 (x, y) =>
          if inPred then
            (case (goPred x, goPred y) of
               (SOME (xs, xp), SOME (ys, yp)) => SOME ("((" ^ xs ^ ") OR (" ^ ys ^ "))", xp @ yp)
             | _ => NONE)
          else
            (case (goVal x, goVal y) of
               (SOME (xs, xp), SOME (ys, yp)) =>
                 SOME ("(COALESCE((" ^ xs ^ "), 0) <> 0 OR COALESCE((" ^ ys ^ "), 0) <> 0)", xp @ yp)
             | _ => NONE)
      | RelExprInternal.ENot2 x =>
          Option.map (fn (xs, xp) => ("(NOT (COALESCE((" ^ xs ^ "), 0) <> 0))", xp)) (goVal x)
      | RelExprInternal.EAnd3 (x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) => SOME ("((" ^ xs ^ ") AND (" ^ ys ^ "))", xp @ yp)
           | _ => NONE)
      | RelExprInternal.EOr3 (x, y) =>
          (case (goVal x, goVal y) of
             (SOME (xs, xp), SOME (ys, yp)) => SOME ("((" ^ xs ^ ") OR (" ^ ys ^ "))", xp @ yp)
           | _ => NONE)
      | RelExprInternal.ENot3 x =>
          Option.map (fn (xs, xp) => ("(NOT (" ^ xs ^ "))", xp)) (goVal x)
      | RelExprInternal.EIsTrue x =>
          if inPred then goPred x
          else Option.map (fn (xs, xp) => ("(COALESCE((" ^ xs ^ "), 0) <> 0)", xp)) (goVal x)
      | RelExprInternal.EIsNull x =>
          Option.map (fn (xs, xp) => ("((" ^ xs ^ ") IS NULL)", xp)) (goVal x)
      | RelExprInternal.EIsNotNull x =>
          Option.map (fn (xs, xp) => ("((" ^ xs ^ ") IS NOT NULL)", xp)) (goVal x)
      | RelExprInternal.ECoalesce xs =>
          let
            fun mapOpts [] acc = SOME (List.rev acc)
              | mapOpts (e :: rest) acc =
                  case goVal e of
                    SOME f => mapOpts rest (f :: acc)
                  | NONE => NONE
          in
            case xs of
              [] => SOME ("NULL", [])
            | [e] => goVal e
            | _ =>
                Option.map (fn fs =>
                  ("COALESCE(" ^ String.concatWith ", " (List.map #1 fs) ^ ")",
                   List.concat (List.map #2 fs))) (mapOpts xs [])
          end
      | RelExprInternal.EIn (x, ls) =>
          if List.null ls then SOME ("0", [])
          else if List.length ls > maxPushParams then NONE
          else
            (case goVal x of
               NONE => NONE
             | SOME (xs, xp) =>
                 let
                   fun mapLits [] acc = SOME (List.rev acc)
                     | mapLits (l :: rest) acc =
                         case sqlLitToFrag l of
                           SOME f => mapLits rest (f :: acc)
                         | NONE => NONE
                 in
                   Option.map (fn lits =>
                     wrap2Val ("(" ^ xs ^ ") IN (" ^ String.concatWith ", " (List.map #1 lits) ^ ")",
                               xp @ List.concat (List.map #2 lits)))
                     (mapLits ls [])
                 end)
      | RelExprInternal.EInOpaque _ => NONE
      | RelExprInternal.EBetween (x, lo, hi) =>
          (case (goVal x, goVal lo, goVal hi) of
             (SOME (xs, xp), SOME (ls, lp), SOME (hs, hp)) =>
               SOME (wrap2Val ("(" ^ xs ^ ") BETWEEN (" ^ ls ^ ") AND (" ^ hs ^ ")", xp @ lp @ hp))
           | _ => NONE)
      | RelExprInternal.EUdf _ => NONE
    end

  fun aggToSql (colLookup : string -> col_binding option) (a : RelExpr.agg) : col_binding option =
    let
      val outCol = RelExprInternal.Agg.outCol a
      val outName = RelCol.anyName outCol
      val outKind = RelCol.anyKind outCol
      fun checkSrc src =
        case colLookup (RelCol.anyName src) of
          SOME b =>
            if #kind b = RelCol.anyKind src andalso kindSupported (#kind b) then
              SOME (#sqlExpr b, #params b)
            else NONE
        | NONE => NONE

      fun trans (ag, filterAcc : sql_frag list) : sql_frag option =
        let
          fun wrapFilter (baseSql, baseParams) =
            case filterAcc of
              [] => (baseSql, baseParams)
            | fsRev =>
                let val fs = List.rev fsRev
                in
                  (baseSql ^ " FILTER (WHERE "
                   ^ String.concatWith " AND " (List.map (fn (f, _) => "(" ^ f ^ ")") fs) ^ ")",
                   baseParams @ List.concat (List.map #2 fs))
                end
        in
          case RelExprInternal.aggKind ag of
            RelExprInternal.AggCount => SOME (wrapFilter ("COUNT(*)", []))
          | RelExprInternal.AggCountNonNull src =>
              Option.map (fn (s, ps) => wrapFilter ("COUNT(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggCountDistinct src =>
              Option.map (fn (s, ps) => wrapFilter ("COUNT(DISTINCT " ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggSum src =>
              Option.map (fn (s, ps) => wrapFilter ("SUM(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggSumInt src =>
              Option.map (fn (s, ps) => wrapFilter ("SUM(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggSumInt64 src =>
              Option.map (fn (s, ps) => wrapFilter ("SUM(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggSumExpr e =>
              Option.map (fn (s, ps) => wrapFilter ("SUM(" ^ s ^ ")", ps))
                (exprToSql colLookup false (RelExprInternal.astOf e))
          | RelExprInternal.AggSumIntExpr e =>
              Option.map (fn (s, ps) => wrapFilter ("SUM(" ^ s ^ ")", ps))
                (exprToSql colLookup false (RelExprInternal.astOf e))
          | RelExprInternal.AggMean src =>
              Option.map (fn (s, ps) => wrapFilter ("AVG(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggMeanExpr e =>
              Option.map (fn (s, ps) => wrapFilter ("AVG(" ^ s ^ ")", ps))
                (exprToSql colLookup false (RelExprInternal.astOf e))
          | RelExprInternal.AggMin src =>
              Option.map (fn (s, ps) => wrapFilter ("MIN(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggMax src =>
              Option.map (fn (s, ps) => wrapFilter ("MAX(" ^ s ^ ")", ps)) (checkSrc src)
          | RelExprInternal.AggFilter (pred, inner) =>
              (case exprToSql colLookup true (RelExprInternal.astOf pred) of
                 NONE => NONE
               | SOME pf => trans (inner, pf :: filterAcc))
          | _ => NONE
        end
    in
      if not (kindSupported outKind) orelse outName = "" orelse hasNulByte outName then NONE
      else
        Option.map (fn (sql, ps) => {outName = outName, sqlExpr = sql, params = ps, kind = outKind})
          (trans (a, []))
    end

  (* ---- Streaming Columnar Execution (`< 5 MiB` live heap under 16 MiB) ---- *)

  datatype col_buf =
      BInt of int array ref
    | BInt64 of Int64Array.array ref
    | BReal of RealArray.array ref
    | BBool of Word8Array.array ref
    | BStr of string array ref
    | BDate of int array ref

  type col_builder = {
    name : string,
    kind : RelCol.col_kind,
    cap : int ref,
    len : int ref,
    nulls : int ref,
    bm : Word8Array.array option ref,
    buf : col_buf
  }

  val initCap : int = 16

  fun newBuilder (name : string, kind : RelCol.col_kind) : col_builder =
    let
      val buf =
        case kind of
          RelCol.KInt => BInt (ref (Array.array (initCap, 0)))
        | RelCol.KInt64 => BInt64 (ref (Int64Array.array (initCap, 0 : Int64.int)))
        | RelCol.KReal => BReal (ref (RealArray.array (initCap, 0.0)))
        | RelCol.KBool => BBool (ref (Word8Array.array (initCap div 8, 0w0)))
        | RelCol.KString => BStr (ref (Array.array (initCap, "")))
        | RelCol.KDate => BDate (ref (Array.array (initCap, 0)))
        | _ => raise Rel.SchemaError ("RelSqlite: unsupported column kind '" ^ RelCol.kindToString kind ^ "'")
    in
      {
        name = name,
        kind = kind,
        cap = ref initCap,
        len = ref 0,
        nulls = ref 0,
        bm = ref NONE,
        buf = buf
      }
    end

  fun growBuilder (b : col_builder) : unit =
    let
      val oldCap = !(#cap b)
      val newCap = oldCap * 2
      val () =
        case #buf b of
          BInt r =>
            let val dst = Array.array (newCap, 0)
            in Array.copy {src = !r, dst = dst, di = 0}; r := dst end
        | BInt64 r =>
            let val dst = Int64Array.array (newCap, 0 : Int64.int)
            in Int64Array.copy {src = !r, dst = dst, di = 0}; r := dst end
        | BReal r =>
            let val dst = RealArray.array (newCap, 0.0)
            in RealArray.copy {src = !r, dst = dst, di = 0}; r := dst end
        | BBool r =>
            let val dst = Word8Array.array (newCap div 8, 0w0)
            in Word8Array.copy {src = !r, dst = dst, di = 0}; r := dst end
        | BStr r =>
            let val dst = Array.array (newCap, "")
            in Array.copy {src = !r, dst = dst, di = 0}; r := dst end
        | BDate r =>
            let val dst = Array.array (newCap, 0)
            in Array.copy {src = !r, dst = dst, di = 0}; r := dst end
      val () =
        case !(#bm b) of
          NONE => ()
        | SOME oldBm =>
            let val newBm = Word8Array.array (newCap div 8, 0w0)
            in
              Word8Array.copy {src = oldBm, dst = newBm, di = 0};
              #bm b := SOME newBm
            end
    in
      #cap b := newCap
    end

  fun markNull (b : col_builder, idx : int) : unit =
    let
      val () = #nulls b := !(#nulls b) + 1
    in
      case !(#bm b) of
        SOME _ => ()
      | NONE =>
          let
            val bmArr = Word8Array.array (!(#cap b) div 8, 0w0)
            val fullBytes = idx div 8
            val rem = idx mod 8
            fun fillFull bi =
              if bi >= fullBytes then ()
              else (Word8Array.update (bmArr, bi, 0wxFF); fillFull (bi + 1))
            val () = fillFull 0
            val () =
              if rem > 0 then
                Word8Array.update (bmArr, fullBytes, Word8.- (Word8.<< (0w1, Word.fromInt rem), 0w1))
              else ()
          in
            #bm b := SOME bmArr
          end
    end

  fun setValidBit (bmArr : Word8Array.array, idx : int) : unit =
    let
      val bi = Word.toInt (Word.>> (Word.fromInt idx, 0w3))
      val mask = Word8.<< (0w1, Word.andb (Word.fromInt idx, 0w7))
    in
      Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
    end

  fun appendCell (b : col_builder, row : Sqlite.row, colIdx : int, rowIdx : int) : unit =
    let
      val () = if rowIdx >= !(#cap b) then growBuilder b else ()
      val v = Sqlite.colValue (row, colIdx)
    in
      if SqliteValue.isNull v then
        markNull (b, rowIdx)
      else
        (case !(#bm b) of
           NONE => ()
         | SOME bmArr => setValidBit (bmArr, rowIdx);
         case #buf b of
           BInt r => Array.update (!r, rowIdx, Sqlite.colInt (row, colIdx))
         | BInt64 r => Int64Array.update (!r, rowIdx, Sqlite.colInt64 (row, colIdx))
         | BReal r => RealArray.update (!r, rowIdx, Sqlite.colReal (row, colIdx))
         | BBool r =>
             let
               val bv =
                 case v of
                   SqliteValue.Int n => n <> (0 : Int64.int)
                 | SqliteValue.Real x => not (Real.== (x, 0.0))
                 | SqliteValue.Text s =>
                     let val l = String.map Char.toLower s
                     in l <> "" andalso l <> "0" andalso l <> "false" end
                 | _ => SqliteValue.isTruthy v
             in
               if bv then setValidBit (!r, rowIdx) else ()
             end
         | BStr r => Array.update (!r, rowIdx, Sqlite.colText (row, colIdx))
         | BDate r =>
             let
               val dt =
                 case v of
                   SqliteValue.Text s =>
                     (CalendarFormat.fromIsoDate s
                      handle CivilDate.CalendarError _ =>
                        if String.size s >= 10 then
                          (CalendarFormat.fromIsoDate (String.substring (s, 0, 10))
                           handle CivilDate.CalendarError _ =>
                             raise Rel.ExecError ("RelSqlite: invalid date '" ^ s ^ "' in column '" ^ #name b ^ "'"))
                        else
                          raise Rel.ExecError ("RelSqlite: invalid date '" ^ s ^ "' in column '" ^ #name b ^ "'"))
                 | SqliteValue.Int rd =>
                     (let
                        val big = Int64.toLarge rd
                        val rdi = Int.fromLarge big
                      in
                        CivilDate.fromRataDie rdi
                      end
                      handle Overflow =>
                        raise Rel.ExecError ("RelSqlite: date Rata Die overflow in column '" ^ #name b ^ "'")
                           | CivilDate.CalendarError _ =>
                        raise Rel.ExecError ("RelSqlite: invalid date Rata Die in column '" ^ #name b ^ "'"))
                 | _ => raise Rel.ExecError ("RelSqlite: expected date value in column '" ^ #name b ^ "'")
             in
               Array.update (!r, rowIdx, CivilDate.toRataDie dt)
             end);
      #len b := rowIdx + 1
    end

  fun finishBuilder (b : col_builder) : RelCol.col_data =
    let
      val n = !(#len b)
      val nc = !(#nulls b)
      val nm = #name b
      val k = #kind b
    in
      if nc = n andalso n > 0 then
        RelColInternal.makeAllNull (anyColOfKind (nm, k), n)
      else
        let
          val bmOpt =
            if nc = 0 then NONE
            else
              case !(#bm b) of
                NONE => NONE
              | SOME bmArr =>
                  let val nBytes = (n + 7) div 8
                  in SOME (Word8Vector.tabulate (nBytes, fn bi => Word8Array.sub (bmArr, bi))) end
          val colD =
            case #buf b of
              BInt r =>
                let
                  val arr = !r
                  val vec = Vector.tabulate (n, fn i => Array.sub (arr, i))
                in
                  r := Array.array (0, 0);
                  RelColInternal.fromIntVecOpt (nm, vec, bmOpt, nc)
                end
            | BInt64 r =>
                let
                  val arr = !r
                  val vec = Int64Vector.tabulate (n, fn i => Int64Array.sub (arr, i))
                in
                  r := Int64Array.array (0, 0 : Int64.int);
                  RelColInternal.fromInt64VecOpt (nm, vec, bmOpt, nc)
                end
            | BReal r =>
                let
                  val arr = !r
                  val vec = RealVector.tabulate (n, fn i => RealArray.sub (arr, i))
                in
                  r := RealArray.array (0, 0.0);
                  RelColInternal.fromRealVecOpt (nm, vec, bmOpt, nc)
                end
            | BBool r =>
                let
                  val arr = !r
                  val nBytes = (n + 7) div 8
                  val vec = Word8Vector.tabulate (nBytes, fn bi => Word8Array.sub (arr, bi))
                in
                  r := Word8Array.array (0, 0w0);
                  RelColInternal.fromBoolBytesOpt (nm, vec, n, bmOpt, nc)
                end
            | BStr r =>
                let
                  val arr = !r
                  val vec = Vector.tabulate (n, fn i => Array.sub (arr, i))
                in
                  r := Array.array (0, "");
                  RelColInternal.fromStringVecOpt (nm, vec, bmOpt, nc)
                end
            | BDate r =>
                let
                  val arr = !r
                  val vec = Vector.tabulate (n, fn i => Array.sub (arr, i))
                in
                  r := Array.array (0, 0);
                  RelColInternal.fromDateVecOpt (nm, vec, bmOpt, nc)
                end
        in
          #bm b := NONE;
          colD
        end
    end

  fun streamSqlWithCols (db : Sqlite.db, sql : string, params : SqliteValue.value list,
                         colSpecs : (string * RelCol.col_kind) list,
                         resolveIndices : Sqlite.stmt -> int vector) : RelCol.col_data list * int =
    let
      val builders = Vector.fromList (List.map newBuilder colSpecs)
      val nCols = Vector.length builders
      val nrows =
        Sqlite.withStmt (db, sql) (fn st =>
          let
            val () = if List.null params then () else Sqlite.bindAll (st, params)
            val colIdxs = resolveIndices st
            fun stepLoop rIdx =
              case Sqlite.step st of
                NONE => rIdx
              | SOME row =>
                  let
                    fun colLoop j =
                      if j >= nCols then ()
                      else
                        (appendCell (Vector.sub (builders, j), row, Vector.sub (colIdxs, j), rIdx);
                         colLoop (j + 1))
                  in
                    colLoop 0;
                    stepLoop (rIdx + 1)
                  end
          in
            stepLoop 0
          end)
      val colDatas = List.tabulate (nCols, fn j => finishBuilder (Vector.sub (builders, j)))
    in
      (colDatas, nrows)
    end

  (* ---- BackendSource Pushdown Machine ---- *)

  val sqliteCaps : RelPlan.backend_caps = {
    pushFilter = true,
    pushProject = true,
    pushJoin = true,
    pushGroupBy = true,
    pushGroupingSets = false,
    pushSort = true,
    pushLimit = true,
    pushDistinct = true
  }

  fun makeBackendSource (db : Sqlite.db, bId : string, q : sql_query) : RelPlan.backend_source =
    let
      val schemaList = List.map (fn c => (#outName c, #kind c)) (#cols q)

      fun finishPush (q' : sql_query) : RelPlan.backend_source option =
        let
          val (_, ps) = renderSql q'
        in
          if List.length ps > maxPushParams then NONE
          else SOME (makeBackendSource (db, bId, q'))
        end

      fun tryPush (opP : RelPlan.push_op) : RelPlan.backend_source option =
        case opP of
          RelPlan.PushProject [nm] =>
            if nm = probePrefix then
              (setHandoff q; NONE)
            else
              tryPushProject [nm]
        | RelPlan.PushProject keepNames => tryPushProject keepNames
        | RelPlan.PushFilter pred =>
            let
              val qBase =
                if Option.isSome (#groupBy q) orelse Option.isSome (#limit q) then
                  wrapSubquery q
                else
                  q
              fun lookup nm = findColBinding (#cols qBase, nm)
            in
              case exprToSql lookup true (RelExprInternal.astOf pred) of
                NONE => NONE
              | SOME predFrag =>
                  finishPush {
                    from = #from qBase,
                    cols = #cols qBase,
                    whereSqls = #whereSqls qBase @ [predFrag],
                    groupBy = #groupBy qBase,
                    distinct = #distinct qBase,
                    orderBy = #orderBy qBase,
                    limit = #limit qBase,
                    pushedFilter = true,
                    pushedJoin = #pushedJoin qBase,
                    pushedGroupBy = #pushedGroupBy qBase,
                    pushedCols = #pushedCols qBase,
                    pushedLimit = #pushedLimit qBase
                  }
            end
        | RelPlan.PushJoin {kind, right = RelPlan.BackendSource rSrc, on} =>
            if (kind <> RelPlanInternal.JoinInner andalso kind <> RelPlanInternal.JoinLeft)
               orelse #backendId rSrc <> bId then
              NONE
            else
              let
                val rQueryOpt =
                  (let
                     val () = clearHandoff ()
                     val _ = #tryPush rSrc (RelPlan.PushProject [probePrefix])
                   in
                     takeHandoff ()
                   end
                   handle ex => (clearHandoff (); raise ex))
              in
                case rQueryOpt of
                  NONE => NONE
                | SOME rQuery => tryPushJoin (kind, rQuery, on)
              end
        | RelPlan.PushGroupBy {by, aggs} =>
            if List.null by andalso List.null aggs then NONE
            else
              let
                val qBase =
                  if Option.isSome (#groupBy q) orelse #distinct q
                     orelse Option.isSome (#limit q) orelse not (List.null (#orderBy q)) then
                    wrapSubquery q
                  else
                    q
                fun lookup nm = findColBinding (#cols qBase, nm)
                val byBindingsOpt =
                  let
                    fun go [] acc = SOME (List.rev acc)
                      | go (c :: rest) acc =
                          let val nm = RelCol.anyName c
                          in
                            case lookup nm of
                              SOME b =>
                                if #kind b = RelCol.anyKind c andalso kindSupported (#kind b) then
                                  go rest (b :: acc)
                                else NONE
                            | NONE => NONE
                          end
                  in
                    go by []
                  end
                val aggBindingsOpt =
                  let
                    fun go [] acc = SOME (List.rev acc)
                      | go (a :: rest) acc =
                          case aggToSql lookup a of
                            SOME b => go rest (b :: acc)
                          | NONE => NONE
                  in
                    go aggs []
                  end
              in
                case (byBindingsOpt, aggBindingsOpt) of
                  (SOME byBindings, SOME aggBindings) =>
                    let
                      val outBindings = byBindings @ aggBindings
                      val seen = StringTable.new (List.length outBindings * 2 + 4)
                      val unique =
                        List.all (fn b =>
                          if StringTable.member (seen, #outName b) then false
                          else (StringTable.insert (seen, #outName b, ()); true)) outBindings
                    in
                      if not unique then NONE
                      else
                        finishPush {
                          from = #from qBase,
                          cols = outBindings,
                          whereSqls = #whereSqls qBase,
                          groupBy = SOME (List.map (fn b => (#sqlExpr b, #params b)) byBindings),
                          distinct = false,
                          orderBy = [],
                          limit = NONE,
                          pushedFilter = #pushedFilter qBase,
                          pushedJoin = #pushedJoin qBase,
                          pushedGroupBy = true,
                          pushedCols = List.map #outName outBindings,
                          pushedLimit = #pushedLimit qBase
                        }
                    end
                | _ => NONE
              end
        | RelPlan.PushSort specs =>
            if List.null specs then SOME (makeBackendSource (db, bId, q))
            else
              let
                val qBase =
                  if Option.isSome (#limit q) then wrapSubquery q else q
                val isGrouped = Option.isSome (#groupBy qBase)
                fun findPos nm =
                  let
                    fun loop (_, []) = NONE
                      | loop (idx, c :: rest) =
                          if #outName c = nm then SOME (idx, c) else loop (idx + 1, rest)
                  in
                    loop (1, #cols qBase)
                  end
                fun transSpecs [] acc = SOME (List.rev acc)
                  | transSpecs (sp :: rest) acc =
                      let
                        val info = RelExprInternal.sortInfo sp
                        val nm = RelCol.anyName (#col info)
                        val k = RelCol.anyKind (#col info)
                      in
                        if not (kindSupported k) then NONE
                        else
                          case findPos nm of
                            NONE => NONE
                          | SOME (pos1, b) =>
                              if #kind b <> k then NONE
                              else
                                let
                                  val (exprStr, exprParams) =
                                    if isGrouped then (Int.toString pos1, []) else (#sqlExpr b, #params b)
                                  val item : sort_item = {
                                    expr = exprStr,
                                    params = exprParams,
                                    dir = #dir info,
                                    nulls = #nulls info
                                  }
                                in
                                  transSpecs rest (item :: acc)
                                end
                      end
              in
                case transSpecs specs [] of
                  NONE => NONE
                | SOME items =>
                    finishPush {
                      from = #from qBase,
                      cols = #cols qBase,
                      whereSqls = #whereSqls qBase,
                      groupBy = #groupBy qBase,
                      distinct = #distinct qBase,
                      orderBy = items,
                      limit = NONE,
                      pushedFilter = #pushedFilter qBase,
                      pushedJoin = #pushedJoin qBase,
                      pushedGroupBy = #pushedGroupBy qBase,
                      pushedCols = #pushedCols qBase,
                      pushedLimit = #pushedLimit qBase
                    }
              end
        | RelPlan.PushLimit n =>
            if n < 0 then NONE
            else
              let
                val lim' =
                  case #limit q of
                    NONE => n
                  | SOME prev => Int.min (prev, n)
              in
                finishPush {
                  from = #from q,
                  cols = #cols q,
                  whereSqls = #whereSqls q,
                  groupBy = #groupBy q,
                  distinct = #distinct q,
                  orderBy = #orderBy q,
                  limit = SOME lim',
                  pushedFilter = #pushedFilter q,
                  pushedJoin = #pushedJoin q,
                  pushedGroupBy = #pushedGroupBy q,
                  pushedCols = #pushedCols q,
                  pushedLimit = SOME lim'
                }
              end
        | RelPlan.PushDistinct =>
            let
              val qBase =
                if Option.isSome (#limit q) then wrapSubquery q else q
            in
              finishPush {
                from = #from qBase,
                cols = #cols qBase,
                whereSqls = #whereSqls qBase,
                groupBy = #groupBy qBase,
                distinct = true,
                orderBy = #orderBy qBase,
                limit = NONE,
                pushedFilter = #pushedFilter qBase,
                pushedJoin = #pushedJoin qBase,
                pushedGroupBy = #pushedGroupBy qBase,
                pushedCols = #pushedCols qBase,
                pushedLimit = #pushedLimit qBase
              }
            end

      and tryPushProject (keepNames : string list) : RelPlan.backend_source option =
        if List.null keepNames then NONE
        else
          let
            val qBase =
              if #distinct q orelse Option.isSome (#limit q) orelse not (List.null (#orderBy q)) then
                wrapSubquery q
              else
                q
            val seen = StringTable.new (List.length keepNames * 2 + 4)
            fun lookupAll [] acc = SOME (List.rev acc)
              | lookupAll (nm :: rest) acc =
                  if StringTable.member (seen, nm) then NONE
                  else
                    case findColBinding (#cols qBase, nm) of
                      NONE => NONE
                    | SOME b =>
                        (StringTable.insert (seen, nm, ());
                         lookupAll rest (b :: acc))
          in
            case lookupAll keepNames [] of
              NONE => NONE
            | SOME keptCols =>
                finishPush {
                  from = #from qBase,
                  cols = keptCols,
                  whereSqls = #whereSqls qBase,
                  groupBy = #groupBy qBase,
                  distinct = false,
                  orderBy = [],
                  limit = NONE,
                  pushedFilter = #pushedFilter qBase,
                  pushedJoin = #pushedJoin qBase,
                  pushedGroupBy = #pushedGroupBy qBase,
                  pushedCols = keepNames,
                  pushedLimit = #pushedLimit qBase
                }
          end

      and tryPushJoin (kind : RelPlanInternal.join_kind, rQuery : sql_query,
                       on : (string * string) list) : RelPlan.backend_source option =
        let
          val canInlineLeft =
            not (Option.isSome (#groupBy q))
            andalso not (#distinct q)
            andalso not (Option.isSome (#limit q))
            andalso List.null (#orderBy q)
            andalso not (fromContainsSubquery (#from q))
          val lBase = if canInlineLeft then q else wrapSubqueryForJoin q

          val lAliases = aliasesOfFrom (#from lBase)
          val rAliases = aliasesOfFrom (#from rQuery)
          val canInlineRight =
            (kind = RelPlanInternal.JoinInner orelse List.null (#whereSqls rQuery))
            andalso not (Option.isSome (#groupBy rQuery))
            andalso not (#distinct rQuery)
            andalso not (Option.isSome (#limit rQuery))
            andalso List.null (#orderBy rQuery)
            andalso not (fromContainsSubquery (#from rQuery))
            andalso not (aliasesOverlap (lAliases, rAliases))
          val rBase = if canInlineRight then rQuery else wrapSubqueryForJoin rQuery

          val lCols = #cols lBase
          val rCols = #cols rBase

          val onResolvedOpt =
            let
              fun go [] acc = SOME (List.rev acc)
                | go ((lc, rc) :: rest) acc =
                    case (findColBinding (lCols, lc), findColBinding (rCols, rc)) of
                      (SOME lb, SOME rb) =>
                        if #kind lb = #kind rb
                           andalso kindSupported (#kind lb) then
                          go rest (((#sqlExpr lb, #params lb), (#sqlExpr rb, #params rb)) :: acc)
                        else NONE
                    | _ => NONE
            in
              go on []
            end
        in
          case onResolvedOpt of
            NONE => NONE
          | SOME onSqlPairs =>
              let
                val droppedRight =
                  List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
                val rKept =
                  List.filter (fn c => not (List.exists (fn d => d = #outName c) droppedRight)) rCols
                val hasDup =
                  List.exists (fn rc =>
                    List.exists (fn lc => #outName lc = #outName rc) lCols) rKept
              in
                if hasDup then NONE
                else
                  let
                    val outCols = lCols @ rKept
                    val joinedFrom = FJoin {
                      kind = kind,
                      left = #from lBase,
                      right = #from rBase,
                      on = onSqlPairs
                    }
                  in
                    finishPush {
                      from = joinedFrom,
                      cols = outCols,
                      whereSqls = #whereSqls lBase @ #whereSqls rBase,
                      groupBy = NONE,
                      distinct = false,
                      orderBy = [],
                      limit = NONE,
                      pushedFilter = #pushedFilter lBase orelse #pushedFilter rBase,
                      pushedJoin = true,
                      pushedGroupBy = #pushedGroupBy lBase orelse #pushedGroupBy rBase,
                      pushedCols = List.map #outName outCols,
                      pushedLimit = NONE
                    }
                  end
              end
        end

      fun execute () : RelCol.col_data list * int * RelPlan.exec_telemetry =
        let
          val (sql, params) = renderSql q
          val nCols = List.length schemaList
          val (colDatas, nrows) =
            streamSqlWithCols (db, sql, params, schemaList, fn _ => Vector.tabulate (nCols, fn i => i))
          val tel : RelPlan.exec_telemetry = {
            rowsFetched = nrows,
            pushedFilter = #pushedFilter q,
            pushedJoin = #pushedJoin q,
            pushedGroupBy = #pushedGroupBy q,
            pushedCols = #pushedCols q,
            pushedLimit = #pushedLimit q,
            backendDetail = sql
          }
        in
          (colDatas, nrows, tel)
        end

      fun describe () : string =
        let val (sql, _) = renderSql q
        in "Sqlite(" ^ sql ^ ")" end
    in
      RelPlan.BackendSource {
        backendId = bId,
        schema = schemaList,
        caps = sqliteCaps,
        tryPush = tryPush,
        execute = execute,
        describe = describe
      }
    end

  fun makeInitialQuery (fromNode : from_node, alias : string,
                        colSpecs : (string * RelCol.col_kind) list) : sql_query =
    let
      val aliasQ = quoteIdent alias
      val cols =
        List.map (fn (nm, k) =>
          {outName = nm, sqlExpr = aliasQ ^ "." ^ quoteIdent nm, params = [], kind = k}) colSpecs
    in
      {
        from = fromNode,
        cols = cols,
        whereSqls = [],
        groupBy = NONE,
        distinct = false,
        orderBy = [],
        limit = NONE,
        pushedFilter = false,
        pushedJoin = false,
        pushedGroupBy = false,
        pushedCols = List.map #1 colSpecs,
        pushedLimit = NONE
      }
    end

  (* ---- Public REL_SQLITE Entry Points ---- *)

  fun backendSource (db : Sqlite.db, tableName : string, cols : RelCol.any_col list) : RelPlan.backend_source =
    let
      val () = validateIdent ("RelSqlite.backendSource", "table name", tableName)
      val colSpecs = validateCols ("RelSqlite.backendSource", cols)
      val bId = backendIdOfDb db
      val alias = freshAlias ()
      val q = makeInitialQuery (FTable {table = tableName, alias = alias}, alias, colSpecs)
    in
      makeBackendSource (db, bId, q)
    end

  fun scanTable (db : Sqlite.db, tableName : string, cols : RelCol.any_col list) : Rel.t =
    Rel.fromBackend (backendSource (db, tableName, cols))

  fun scanQuery (db : Sqlite.db, sql : string, cols : RelCol.any_col list) : Rel.t =
    let
      val colSpecs = validateCols ("RelSqlite.scanQuery", cols)
      val cleanSql = stripTrailingSemicolon sql
      val () =
        if cleanSql = "" then
          raise Rel.ExecError "RelSqlite.scanQuery: empty SQL query"
        else ()
      val bId = backendIdOfDb db
      val alias = freshAlias ()
      val aliasQ = quoteIdent alias
      val subCols =
        List.map (fn (nm, k) =>
          {outName = nm, sqlExpr = aliasQ ^ "." ^ quoteIdent nm, params = [], kind = k}) colSpecs
      val q = {
        from = FSubquery {sql = cleanSql, params = [], alias = alias},
        cols = subCols,
        whereSqls = [],
        groupBy = NONE,
        distinct = false,
        orderBy = [],
        limit = NONE,
        pushedFilter = false,
        pushedJoin = false,
        pushedGroupBy = false,
        pushedCols = List.map #1 colSpecs,
        pushedLimit = NONE
      }
    in
      Rel.fromBackend (makeBackendSource (db, bId, q))
    end

  fun fromTable (db : Sqlite.db, tableName : string, cols : RelCol.any_col list) : Rel.t =
    let
      val () = validateIdent ("RelSqlite.fromTable", "table name", tableName)
      val colSpecs = validateCols ("RelSqlite.fromTable", cols)
      val selCols = String.concatWith ", " (List.map (fn (nm, _) => quoteIdent nm) colSpecs)
      val sql = "SELECT " ^ selCols ^ " FROM " ^ quoteIdent tableName
      val nCols = List.length colSpecs
      val (colDatas, nrows) =
        streamSqlWithCols (db, sql, [], colSpecs, fn _ => Vector.tabulate (nCols, fn i => i))
      val tel : RelPlan.exec_telemetry = {
        rowsFetched = nrows,
        pushedFilter = false,
        pushedJoin = false,
        pushedGroupBy = false,
        pushedCols = List.map #1 colSpecs,
        pushedLimit = NONE,
        backendDetail = sql
      }
    in
      RelInternal.fromMaterialized {
        cols = colDatas,
        fds = FdSet.empty,
        rejectNaN = false,
        telemetry = tel
      }
    end

  fun fromQuery (db : Sqlite.db, sql : string, cols : RelCol.any_col list) : Rel.t =
    let
      val colSpecs = validateCols ("RelSqlite.fromQuery", cols)
      val cleanSql = stripTrailingSemicolon sql
      val () =
        if cleanSql = "" then
          raise Rel.ExecError "RelSqlite.fromQuery: empty SQL query"
        else ()
      fun resolveIndices (st : Sqlite.stmt) : int vector =
        let
          val nRes = Sqlite.columnCount st
          val exactTbl = StringTable.new (nRes * 2 + 4)
          val lowerTbl = StringTable.new (nRes * 2 + 4)
          fun fill i =
            if i >= nRes then ()
            else
              let
                val cn = Sqlite.columnName (st, i)
                val cl = String.map Char.toLower cn
              in
                if StringTable.member (exactTbl, cn) then () else StringTable.insert (exactTbl, cn, i);
                if StringTable.member (lowerTbl, cl) then () else StringTable.insert (lowerTbl, cl, i);
                fill (i + 1)
              end
          val () = fill 0
        in
          Vector.fromList (List.map (fn (nm, _) =>
            case StringTable.find (exactTbl, nm) of
              SOME idx => idx
            | NONE =>
                (case StringTable.find (lowerTbl, String.map Char.toLower nm) of
                   SOME idx => idx
                 | NONE => raise Rel.ColumnNotFound ("RelSqlite.fromQuery: column '" ^ nm ^ "' not found in query result")))
            colSpecs)
        end
      val (colDatas, nrows) = streamSqlWithCols (db, cleanSql, [], colSpecs, resolveIndices)
      val tel : RelPlan.exec_telemetry = {
        rowsFetched = nrows,
        pushedFilter = false,
        pushedJoin = false,
        pushedGroupBy = false,
        pushedCols = List.map #1 colSpecs,
        pushedLimit = NONE,
        backendDetail = cleanSql
      }
    in
      RelInternal.fromMaterialized {
        cols = colDatas,
        fds = FdSet.empty,
        rejectNaN = false,
        telemetry = tel
      }
    end

  fun toTable (db : Sqlite.db, tableName : string, r : Rel.t) : unit =
    let
      val () = validateIdent ("RelSqlite.toTable", "table name", tableName)
      val cols = RelInternal.columnsOf r
      val nrows = Rel.nrows r
      val () =
        if List.null cols then
          raise Rel.SchemaError "RelSqlite.toTable: relation has no columns"
        else ()
      val () = List.app (fn c => validateIdent ("RelSqlite.toTable", "column name", RelCol.dataName c)) cols
      val colDefsSql =
        String.concatWith ", "
          (List.map (fn c =>
            quoteIdent (RelCol.dataName c) ^ " " ^ sqlTypeOfKind (RelCol.dataKind c)) cols)
      val tblQ = quoteIdent tableName
      val dropSql = "DROP TABLE IF EXISTS " ^ tblQ
      val createSql = "CREATE TABLE " ^ tblQ ^ " (" ^ colDefsSql ^ ")"
      val placeholders = String.concatWith ", " (List.map (fn _ => "?") cols)
      val insertSql = "INSERT INTO " ^ tblQ ^ " VALUES (" ^ placeholders ^ ")"
      val inspected = Vector.fromList (List.map RelColInternal.inspect cols)
      val nCols = Vector.length inspected
    in
      Sqlite.withTransaction db SqliteSql.TxImmediate (fn txDb =>
        (Sqlite.exec (txDb, dropSql);
         Sqlite.exec (txDb, createSql);
         if nrows = 0 then ()
         else
           Sqlite.withStmt (txDb, insertSql) (fn st =>
             let
               fun bindCell (j : int, rIdx : int) : unit =
                 let
                   val info = Vector.sub (inspected, j)
                   val isNull =
                     if #nullCount info = 0 then false
                     else if #nullCount info = #len info then true
                     else
                       case #bitmap info of
                         NONE => false
                       | SOME bm => not (RelColInternal.bitTest (bm, rIdx))
                   val paramIdx = j + 1
                 in
                   if isNull then Sqlite.bindNull (st, paramIdx)
                   else
                     case #repr info of
                       RelColInternal.RInt v => Sqlite.bindInt (st, paramIdx, Vector.sub (v, rIdx))
                     | RelColInternal.RInt64 v => Sqlite.bindInt64 (st, paramIdx, Int64Vector.sub (v, rIdx))
                     | RelColInternal.RReal v => Sqlite.bindReal (st, paramIdx, RealVector.sub (v, rIdx))
                     | RelColInternal.RBool v =>
                         Sqlite.bindInt (st, paramIdx, if RelColInternal.bitTest (v, rIdx) then 1 else 0)
                     | RelColInternal.RStrFlat v => Sqlite.bindText (st, paramIdx, Vector.sub (v, rIdx))
                     | RelColInternal.RStrDict {dict, codes} =>
                         Sqlite.bindText (st, paramIdx, Vector.sub (dict, Vector.sub (codes, rIdx)))
                     | RelColInternal.RDate v =>
                         Sqlite.bindText (st, paramIdx,
                           CalendarFormat.toIsoDate (CivilDate.fromRataDie (Vector.sub (v, rIdx))))
                     | RelColInternal.RAllNull => Sqlite.bindNull (st, paramIdx)
                     | _ =>
                         raise Rel.SchemaError ("RelSqlite.toTable: unsupported column kind '"
                                                ^ RelCol.kindToString (#kind info) ^ "'")
                 end
               fun rowLoop rIdx =
                 if rIdx >= nrows then ()
                 else
                   let
                     fun colLoop j =
                       if j >= nCols then ()
                       else (bindCell (j, rIdx); colLoop (j + 1))
                   in
                     Sqlite.reset st;
                     colLoop 0;
                     ignore (Sqlite.step st);
                     rowLoop (rIdx + 1)
                   end
             in
               rowLoop 0
             end)))
    end

  fun lastSql (r : Rel.t) : string =
    #backendDetail (Rel.lastTelemetry r)
end
