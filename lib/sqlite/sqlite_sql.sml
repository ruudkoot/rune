(* file: lib/sqlite/sqlite_sql.sml *)
(* SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser,
   typed Abstract Syntax Tree, and `Pretty.doc` formatter.

   Implements: SQLITE_SQL *)
structure SqliteSql : SQLITE_SQL =
struct
  structure P = SqliteParser
  structure L = SqliteLexer

  type span = int * int

  exception ParseError = P.ParseError

  datatype conflict_action = datatype P.conflict_action
  datatype sort_order = datatype P.sort_order
  datatype nulls_order = datatype P.nulls_order
  datatype join_kind = datatype P.join_kind
  datatype tx_kind = datatype P.tx_kind
  datatype fk_action = datatype P.fk_action
  datatype trigger_timing = datatype P.trigger_timing
  datatype trigger_event = datatype P.trigger_event
  datatype bin_op = datatype P.bin_op
  datatype un_op = datatype P.un_op
  datatype frame_unit = datatype P.frame_unit
  datatype frame_bound = datatype P.frame_bound
  datatype frame_exclude = datatype P.frame_exclude
  datatype window_spec = datatype P.window_spec
  datatype bind_param = datatype P.bind_param
  datatype expr = datatype P.expr
  datatype order_term = datatype P.order_term
  datatype result_column = datatype P.result_column
  datatype table_ref = datatype P.table_ref
  datatype cte = datatype P.cte
  datatype compound_op = datatype P.compound_op
  datatype select_core = datatype P.select_core
  datatype select_stmt = datatype P.select_stmt
  datatype fk_clause = datatype P.fk_clause
  datatype col_constraint = datatype P.col_constraint
  datatype table_constraint = datatype P.table_constraint
  datatype col_def = datatype P.col_def
  datatype upsert_clause = datatype P.upsert_clause
  datatype alter_action = datatype P.alter_action
  datatype pragma_value = datatype P.pragma_value
  datatype stmt = datatype P.stmt

  val parse = P.parse
  val parseOne = P.parseOne
  val parseExpr = P.parseExprOnly

  val funcQuoteKws : StringSet.set =
    StringSet.fromList
      ["SELECT", "VALUES", "WITH", "CAST", "CASE", "EXISTS", "NOT", "RAISE",
       "NULL", "TRUE", "FALSE", "CURRENT_TIME", "CURRENT_DATE", "CURRENT_TIMESTAMP"]

  fun quoteIdent (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 2)
      val () = CharBuf.pushChar (buf, #"\"")
      val () = CharVector.app (fn c =>
        if c = #"\"" then CharBuf.pushString (buf, "\"\"")
        else CharBuf.pushChar (buf, c)) s
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun isSimpleUnquotedIdent (s : string) : bool =
    let val n = String.size s
    in
      if n = 0 then false
      else
        let
          val c0 = String.sub (s, 0)
          fun restOk i =
            if i >= n then true
            else
              let val c = String.sub (s, i)
              in
                (Ascii.isAlphaNum c orelse c = #"_" orelse c = #"$")
                andalso restOk (i + 1)
              end
        in
          (Ascii.isAlpha c0 orelse c0 = #"_") andalso restOk 1
        end
    end

  fun prettyIdent (s : string) : unit Pretty.doc =
    if isSimpleUnquotedIdent s andalso not (L.isKeyword s) then
      Pretty.text s
    else
      Pretty.text (quoteIdent s)

  fun prettyFuncName (s : string) : unit Pretty.doc =
    if isSimpleUnquotedIdent s andalso not (StringSet.member (funcQuoteKws, Ascii.toUpper s)) then
      Pretty.text s
    else
      Pretty.text (quoteIdent s)

  fun prettySchemaName (schemaOpt : string option, name : string) : unit Pretty.doc =
    case schemaOpt of
      NONE => prettyIdent name
    | SOME sc => Pretty.concat [prettyIdent sc, Pretty.text ".", prettyIdent name]

  fun spaceJoin (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest =>
        Pretty.concat (d :: List.map (fn x => Pretty.concat [Pretty.text " ", x]) rest)

  fun commaSep (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | d :: rest =>
        Pretty.concat (d :: List.map (fn x => Pretty.concat [Pretty.text ",", Pretty.line, x]) rest)

  fun commaInline (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | d :: rest =>
        Pretty.concat (d :: List.map (fn x => Pretty.concat [Pretty.text ", ", x]) rest)

  fun parens (d : unit Pretty.doc) : unit Pretty.doc =
    Pretty.concat [Pretty.text "(", d, Pretty.text ")"]

  fun formatInt64 (i : Int64.int) : string =
    let val s = Int64.toString i
    in
      if String.size s > 0 andalso String.sub (s, 0) = #"~" then
        "-" ^ String.extract (s, 1, NONE)
      else s
    end

  fun formatRealSql (r : real) : string =
    if Real.isNan r then "NULL"
    else if not (Real.isFinite r) then
      if r < 0.0 then "-9e999" else "9e999"
    else if Real.== (r, 0.0) then
      if Real.signBit r then "-0.0" else "0.0"
    else
      let
        fun fmtWith (digits : int) : string =
          let
            val raw = Real.fmt (StringCvt.GEN (SOME digits)) r
            fun splitE i n =
              if i >= n then (raw, NONE)
              else if String.sub (raw, i) = #"E" then
                (String.substring (raw, 0, i), SOME (String.extract (raw, i + 1, NONE)))
              else splitE (i + 1) n
            val (mantRaw, expOpt) = splitE 0 (String.size raw)
            val mantAscii = String.map (fn c => if c = #"~" then #"-" else c) mantRaw
            val hasDot = CharVector.exists (fn c => c = #".") mantAscii
          in
            case expOpt of
              NONE => if hasDot then mantAscii else mantAscii ^ ".0"
            | SOME expRaw =>
                let
                  val expAscii = String.map (fn c => if c = #"~" then #"-" else c) expRaw
                in
                  mantAscii ^ "e" ^ expAscii
                end
          end
        val s15 = fmtWith 15
        val smlCheck = String.map (fn c => if c = #"-" then #"~" else c) s15
      in
        case Real.fromString smlCheck of
          SOME r2 => if Real.== (r, r2) then s15 else fmtWith 17
        | NONE => fmtWith 17
      end

  fun formatValue (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Null => "NULL"
    | SqliteValue.Int i => formatInt64 i
    | SqliteValue.Real r => formatRealSql r
    | SqliteValue.Text _ => SqliteValue.sqlQuote v
    | SqliteValue.Blob _ => SqliteValue.sqlQuote v

  fun conflictStr (c : conflict_action) : string =
    case c of
      OnAbort => "ABORT"
    | OnFail => "FAIL"
    | OnIgnore => "IGNORE"
    | OnReplace => "REPLACE"
    | OnRollback => "ROLLBACK"

  fun sortOrderStr (s : sort_order) : string =
    case s of Asc => "ASC" | Desc => "DESC"

  fun fkActionStr (a : fk_action) : string =
    case a of
      FkNoAction => "NO ACTION"
    | FkRestrict => "RESTRICT"
    | FkSetNull => "SET NULL"
    | FkSetDefault => "SET DEFAULT"
    | FkCascade => "CASCADE"

  fun binOpPrec (b : bin_op) : int =
    case b of
      OpOr => 10
    | OpAnd => 20
    | OpEq => 40
    | OpNe => 40
    | OpIs => 40
    | OpIsNot => 40
    | OpLt => 50
    | OpLe => 50
    | OpGt => 50
    | OpGe => 50
    | OpBitAnd => 60
    | OpBitOr => 60
    | OpShl => 60
    | OpShr => 60
    | OpAdd => 70
    | OpSub => 70
    | OpMul => 80
    | OpDiv => 80
    | OpMod => 80
    | OpConcat => 90
    | OpJsonExtract => 90
    | OpJsonExtractText => 90

  fun binOpStr (b : bin_op) : string =
    case b of
      OpConcat => "||"
    | OpJsonExtract => "->"
    | OpJsonExtractText => "->>"
    | OpMul => "*"
    | OpDiv => "/"
    | OpMod => "%"
    | OpAdd => "+"
    | OpSub => "-"
    | OpShl => "<<"
    | OpShr => ">>"
    | OpBitAnd => "&"
    | OpBitOr => "|"
    | OpLt => "<"
    | OpLe => "<="
    | OpGt => ">"
    | OpGe => ">="
    | OpEq => "="
    | OpNe => "<>"
    | OpIs => "IS"
    | OpIsNot => "IS NOT"
    | OpAnd => "AND"
    | OpOr => "OR"

  fun exprPrec (e : expr) : int =
    case e of
      ELiteral _ => 1000
    | EParam _ => 1000
    | EColumn _ => 1000
    | ECast _ => 1000
    | ECase _ => 1000
    | ECall _ => 1000
    | ESubquery _ => 1000
    | EExists _ => 1000
    | ERaise _ => 1000
    | ETuple _ => 1000
    | EUnary (OpNot, _) => 30
    | EUnary _ => 110
    | ECollate _ => 100
    | EBetween _ => 40
    | EInList _ => 40
    | EInSelect _ => 40
    | EInTable _ => 40
    | ELike _ => 40
    | EMatch _ => 40
    | EIsNull _ => 40
    | EBinary (b, _, _) => binOpPrec b

  fun isNiladicTimeCall (name : string, distinct : bool, args : expr list, star : bool,
                         filter : expr option, over : window_spec option) : bool =
    not distinct andalso List.null args andalso not star
    andalso not (Option.isSome filter) andalso not (Option.isSome over)
    andalso (let val u = Ascii.toUpper name
             in u = "CURRENT_TIME" orelse u = "CURRENT_DATE" orelse u = "CURRENT_TIMESTAMP"
             end)

  fun prettyExpr (e : expr) : unit Pretty.doc =
    case e of
      ELiteral v => Pretty.text (formatValue v)
    | EParam (ParamAnon _) => Pretty.text "?"
    | EParam (ParamNumbered n) => Pretty.text ("?" ^ Int.toString n)
    | EParam (ParamNamed s) => Pretty.text s
    | EColumn {schema, table, column} =>
        (case (schema, table) of
           (NONE, NONE) => prettyIdent column
         | (NONE, SOME t) => Pretty.concat [prettyIdent t, Pretty.text ".", prettyIdent column]
         | (SOME s, SOME t) =>
             Pretty.concat [prettyIdent s, Pretty.text ".", prettyIdent t, Pretty.text ".", prettyIdent column]
         | (SOME s, NONE) =>
             Pretty.concat [prettyIdent s, Pretty.text ".", prettyIdent column])
    | EUnary (OpNeg, inner) =>
        let
          val needParens =
            exprPrec inner < 110
            orelse (case inner of
                      EUnary (OpNeg, _) => true
                    | ELiteral (SqliteValue.Int i) => i < (0 : Int64.int)
                    | ELiteral (SqliteValue.Real r) => Real.signBit r
                    | _ => false)
          val innerDoc = if needParens then parens (prettyExpr inner) else prettyExpr inner
        in
          Pretty.concat [Pretty.text "-", innerDoc]
        end
    | EUnary (OpPos, inner) =>
        let
          val needParens =
            exprPrec inner < 110
            orelse (case inner of
                      EUnary (OpPos, _) => true
                    | ELiteral (SqliteValue.Int i) => i < (0 : Int64.int)
                    | ELiteral (SqliteValue.Real r) => Real.signBit r
                    | _ => false)
          val innerDoc = if needParens then parens (prettyExpr inner) else prettyExpr inner
        in
          Pretty.concat [Pretty.text "+", innerDoc]
        end
    | EUnary (OpBitNot, inner) =>
        let val innerDoc = if exprPrec inner < 110 then parens (prettyExpr inner) else prettyExpr inner
        in Pretty.concat [Pretty.text "~", innerDoc]
        end
    | EUnary (OpNot, inner) =>
        let
          val needParens =
            exprPrec inner < 30
            orelse (case inner of EExists {negated = false, ...} => true | _ => false)
          val innerDoc = if needParens then parens (prettyExpr inner) else prettyExpr inner
        in
          Pretty.concat [Pretty.text "NOT ", innerDoc]
        end
    | EBinary (b, l, r) =>
        let
          val p = binOpPrec b
          val lDoc = if exprPrec l < p then parens (prettyExpr l) else prettyExpr l
          val rDoc = if exprPrec r <= p then parens (prettyExpr r) else prettyExpr r
        in
          Pretty.group (Pretty.concat [lDoc, Pretty.text (" " ^ binOpStr b), Pretty.line, rDoc])
        end
    | ECollate (inner, coll) =>
        let val d = if exprPrec inner < 100 then parens (prettyExpr inner) else prettyExpr inner
        in Pretty.concat [d, Pretty.text " COLLATE ", prettyIdent coll]
        end
    | EBetween {value, negated, low, high} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val lDoc = if exprPrec low <= 40 then parens (prettyExpr low) else prettyExpr low
          val hDoc = if exprPrec high <= 40 then parens (prettyExpr high) else prettyExpr high
          val kw = if negated then " NOT BETWEEN " else " BETWEEN "
        in
          Pretty.concat [vDoc, Pretty.text kw, lDoc, Pretty.text " AND ", hDoc]
        end
    | EInList {value, negated, items} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val kw = if negated then " NOT IN " else " IN "
        in
          Pretty.concat [vDoc, Pretty.text kw, parens (commaInline (List.map prettyExpr items))]
        end
    | EInSelect {value, negated, query} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val kw = if negated then " NOT IN " else " IN "
        in
          Pretty.concat [vDoc, Pretty.text kw, parens (prettySelectStmt query)]
        end
    | EInTable {value, negated, schema, table, args} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val kw = if negated then " NOT IN " else " IN "
          val tblDoc = prettySchemaName (schema, table)
          val argsDoc =
            case args of
              NONE => Pretty.empty
            | SOME es => parens (commaInline (List.map prettyExpr es))
        in
          Pretty.concat [vDoc, Pretty.text kw, tblDoc, argsDoc]
        end
    | ELike {value, negated, pattern, escape, isGlob} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val pDoc = if exprPrec pattern <= 40 then parens (prettyExpr pattern) else prettyExpr pattern
          val opWord =
            if isGlob then (if negated then " NOT GLOB " else " GLOB ")
            else (if negated then " NOT LIKE " else " LIKE ")
          val escDoc =
            case escape of
              NONE => Pretty.empty
            | SOME esc =>
                let val eDoc = if exprPrec esc <= 40 then parens (prettyExpr esc) else prettyExpr esc
                in Pretty.concat [Pretty.text " ESCAPE ", eDoc]
                end
        in
          Pretty.concat [vDoc, Pretty.text opWord, pDoc, escDoc]
        end
    | EMatch {value, negated, pattern, matchOp} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val pDoc = if exprPrec pattern <= 40 then parens (prettyExpr pattern) else prettyExpr pattern
          val opWord = if negated then " NOT " ^ matchOp ^ " " else " " ^ matchOp ^ " "
        in
          Pretty.concat [vDoc, Pretty.text opWord, pDoc]
        end
    | EIsNull {value, negated} =>
        let
          val vDoc = if exprPrec value <= 40 then parens (prettyExpr value) else prettyExpr value
          val kw = if negated then " IS NOT NULL" else " IS NULL"
        in
          Pretty.concat [vDoc, Pretty.text kw]
        end
    | ECast (inner, ty) =>
        Pretty.concat [Pretty.text "CAST(", prettyExpr inner, Pretty.text (" AS " ^ ty ^ ")")]
    | ECase {operand, whens, elseExpr} =>
        let
          val opDoc =
            case operand of
              NONE => Pretty.empty
            | SOME oe => Pretty.concat [Pretty.text " ", prettyExpr oe]
          val whenDocs =
            List.map (fn (w, t) =>
              Pretty.concat [Pretty.text " WHEN ", prettyExpr w, Pretty.text " THEN ", prettyExpr t])
              whens
          val elseDoc =
            case elseExpr of
              NONE => Pretty.empty
            | SOME ee => Pretty.concat [Pretty.text " ELSE ", prettyExpr ee]
        in
          Pretty.concat ([Pretty.text "CASE", opDoc] @ whenDocs @ [elseDoc, Pretty.text " END"])
        end
    | ECall {name, distinct, args, star, filter, over} =>
        if isNiladicTimeCall (name, distinct, args, star, filter, over) then
          Pretty.text (Ascii.toUpper name)
        else
          let
            val argBody =
              if star then Pretty.text "*"
              else
                let
                  val distDoc = if distinct then Pretty.text "DISTINCT " else Pretty.empty
                  val argsDoc = commaInline (List.map prettyExpr args)
                in
                  Pretty.concat [distDoc, argsDoc]
                end
            val filterDoc =
              case filter of
                NONE => Pretty.empty
              | SOME f => Pretty.concat [Pretty.text " FILTER (WHERE ", prettyExpr f, Pretty.text ")"]
            val overDoc =
              case over of
                NONE => Pretty.empty
              | SOME ws => Pretty.concat [Pretty.text " OVER ", prettyWindowSpec ws]
          in
            Pretty.concat [prettyFuncName name, parens argBody, filterDoc, overDoc]
          end
    | ESubquery q => parens (prettySelectStmt q)
    | EExists {negated, query} =>
        Pretty.concat
          [Pretty.text (if negated then "NOT EXISTS " else "EXISTS "),
           parens (prettySelectStmt query)]
    | ERaise {action, message} =>
        (case (action, message) of
           (NONE, _) => Pretty.text "RAISE(IGNORE)"
         | (SOME act, SOME msg) =>
             Pretty.text ("RAISE(" ^ conflictStr act ^ ", " ^ SqliteValue.sqlQuote (SqliteValue.Text msg) ^ ")")
         | (SOME act, NONE) => Pretty.text ("RAISE(" ^ conflictStr act ^ ", '')"))
    | ETuple items => parens (commaInline (List.map prettyExpr items))

  and prettyOrderTerm (OrderTerm {expr = e, order, nulls}) : unit Pretty.doc =
    let
      val ordDoc = case order of Asc => Pretty.empty | Desc => Pretty.text " DESC"
      val nullsDoc =
        case nulls of
          NONE => Pretty.empty
        | SOME NullsFirst => Pretty.text " NULLS FIRST"
        | SOME NullsLast => Pretty.text " NULLS LAST"
    in
      Pretty.concat [prettyExpr e, ordDoc, nullsDoc]
    end

  and prettyFrameBound (b : frame_bound) : unit Pretty.doc =
    case b of
      UnboundedPreceding => Pretty.text "UNBOUNDED PRECEDING"
    | Preceding e => Pretty.concat [prettyExpr e, Pretty.text " PRECEDING"]
    | CurrentRow => Pretty.text "CURRENT ROW"
    | Following e => Pretty.concat [prettyExpr e, Pretty.text " FOLLOWING"]
    | UnboundedFollowing => Pretty.text "UNBOUNDED FOLLOWING"

  and prettyWindowSpec (WindowSpec {baseName, partitionBy, orderBy, frame}) : unit Pretty.doc =
    case (baseName, partitionBy, orderBy, frame) of
      (SOME bn, [], [], NONE) => prettyIdent bn
    | _ =>
        let
          val basePart = case baseName of NONE => [] | SOME bn => [prettyIdent bn]
          val partPart =
            if List.null partitionBy then []
            else [Pretty.concat [Pretty.text "PARTITION BY ", commaInline (List.map prettyExpr partitionBy)]]
          val ordPart =
            if List.null orderBy then []
            else [Pretty.concat [Pretty.text "ORDER BY ", commaInline (List.map prettyOrderTerm orderBy)]]
          val framePart =
            case frame of
              NONE => []
            | SOME {frameUnit, start, finish, exclude} =>
                let
                  val uStr =
                    case frameUnit of
                      FrameRows => "ROWS"
                    | FrameRange => "RANGE"
                    | FrameGroups => "GROUPS"
                  val boundDoc =
                    case finish of
                      NONE => prettyFrameBound start
                    | SOME fin =>
                        Pretty.concat
                          [Pretty.text "BETWEEN ", prettyFrameBound start,
                           Pretty.text " AND ", prettyFrameBound fin]
                  val exclDoc =
                    case exclude of
                      ExcludeNoOthers => Pretty.empty
                    | ExcludeCurrentRow => Pretty.text " EXCLUDE CURRENT ROW"
                    | ExcludeGroup => Pretty.text " EXCLUDE GROUP"
                    | ExcludeTies => Pretty.text " EXCLUDE TIES"
                in
                  [Pretty.concat [Pretty.text (uStr ^ " "), boundDoc, exclDoc]]
                end
        in
          parens (spaceJoin (basePart @ partPart @ ordPart @ framePart))
        end

  and prettyResultColumn (rc : result_column) : unit Pretty.doc =
    case rc of
      ResAll => Pretty.text "*"
    | ResTableAll t => Pretty.concat [prettyIdent t, Pretty.text ".*"]
    | ResExpr (e, NONE) => prettyExpr e
    | ResExpr (e, SOME alias) => Pretty.concat [prettyExpr e, Pretty.text " AS ", prettyIdent alias]

  and prettyTableRef (tr : table_ref) : unit Pretty.doc =
    case tr of
      FromTable {schema, name, args, alias, indexedBy, notIndexed} =>
        let
          val nameDoc = prettySchemaName (schema, name)
          val argsDoc =
            case args of
              NONE => Pretty.empty
            | SOME es => parens (commaInline (List.map prettyExpr es))
          val aliasDoc =
            case alias of
              NONE => Pretty.empty
            | SOME a => Pretty.concat [Pretty.text " AS ", prettyIdent a]
          val idxDoc =
            if notIndexed then Pretty.text " NOT INDEXED"
            else
              case indexedBy of
                NONE => Pretty.empty
              | SOME idx => Pretty.concat [Pretty.text " INDEXED BY ", prettyIdent idx]
        in
          Pretty.concat [nameDoc, argsDoc, aliasDoc, idxDoc]
        end
    | FromSubquery {query, alias} =>
        let
          val aliasDoc =
            case alias of
              NONE => Pretty.empty
            | SOME a => Pretty.concat [Pretty.text " AS ", prettyIdent a]
        in
          Pretty.concat [parens (prettySelectStmt query), aliasDoc]
        end
    | FromJoin {left, kind, natural, right, on, using} =>
        let
          val natStr = if natural then "NATURAL " else ""
          val kindStr =
            case kind of
              JoinInner => "JOIN"
            | JoinLeft => "LEFT JOIN"
            | JoinRight => "RIGHT JOIN"
            | JoinFull => "FULL JOIN"
            | JoinCross => "CROSS JOIN"
          val rightDoc =
            case right of
              FromJoin _ => parens (prettyTableRef right)
            | _ => prettyTableRef right
          val condDoc =
            case (on, using) of
              (SOME e, _) => Pretty.concat [Pretty.text " ON ", prettyExpr e]
            | (_, SOME cols) =>
                Pretty.concat [Pretty.text " USING ", parens (commaInline (List.map prettyIdent cols))]
            | (NONE, NONE) => Pretty.empty
        in
          Pretty.concat
            [prettyTableRef left, Pretty.line, Pretty.text (natStr ^ kindStr ^ " "), rightDoc, condDoc]
        end

  and prettyCte (Cte {name, columns, materialized, query}) : unit Pretty.doc =
    let
      val colsDoc =
        case columns of
          NONE => Pretty.empty
        | SOME cs => parens (commaInline (List.map prettyIdent cs))
      val matDoc =
        case materialized of
          NONE => Pretty.empty
        | SOME true => Pretty.text " MATERIALIZED"
        | SOME false => Pretty.text " NOT MATERIALIZED"
    in
      Pretty.concat [prettyIdent name, colsDoc, Pretty.text " AS", matDoc, Pretty.text " ", parens (prettySelectStmt query)]
    end

  and prettyWith (recursive : bool, ctes : cte list) : unit Pretty.doc =
    if List.null ctes then Pretty.empty
    else
      Pretty.concat
        [Pretty.text (if recursive then "WITH RECURSIVE " else "WITH "),
         commaSep (List.map prettyCte ctes), Pretty.line]

  and prettySelectCore (sc : select_core) : unit Pretty.doc =
    case sc of
      ValuesCore rows =>
        let
          val rowDocs = List.map (fn r => parens (commaInline (List.map prettyExpr r))) rows
        in
          Pretty.concat [Pretty.text "VALUES ", commaInline rowDocs]
        end
    | SelectCore {distinct, columns, from, whereExpr, groupBy, having, windows} =>
        let
          val selPart =
            Pretty.concat
              [Pretty.text (if distinct then "SELECT DISTINCT " else "SELECT "),
               Pretty.nest 2 (commaSep (List.map prettyResultColumn columns))]
          val fromPart =
            case from of
              NONE => []
            | SOME f => [Pretty.concat [Pretty.text "FROM ", Pretty.nest 2 (prettyTableRef f)]]
          val wherePart =
            case whereExpr of
              NONE => []
            | SOME w => [Pretty.concat [Pretty.text "WHERE ", prettyExpr w]]
          val groupPart =
            if List.null groupBy then []
            else [Pretty.concat [Pretty.text "GROUP BY ", commaInline (List.map prettyExpr groupBy)]]
          val havingPart =
            case having of
              NONE => []
            | SOME h => [Pretty.concat [Pretty.text "HAVING ", prettyExpr h]]
          val winPart =
            if List.null windows then []
            else
              [Pretty.concat
                 [Pretty.text "WINDOW ",
                  commaInline (List.map (fn (wn, ws) =>
                    Pretty.concat [prettyIdent wn, Pretty.text " AS ", prettyWindowSpec ws]) windows)]]
        in
          Pretty.group (spaceJoin (selPart :: (fromPart @ wherePart @ groupPart @ havingPart @ winPart)))
        end

  and prettyOrderBy (terms : order_term list) : unit Pretty.doc list =
    if List.null terms then []
    else [Pretty.concat [Pretty.text "ORDER BY ", commaInline (List.map prettyOrderTerm terms)]]

  and prettyLimit (limOpt : {count : expr, offset : expr option} option) : unit Pretty.doc list =
    case limOpt of
      NONE => []
    | SOME {count, offset} =>
        let
          val offDoc =
            case offset of
              NONE => Pretty.empty
            | SOME oe => Pretty.concat [Pretty.text " OFFSET ", prettyExpr oe]
        in
          [Pretty.concat [Pretty.text "LIMIT ", prettyExpr count, offDoc]]
        end

  and prettySelectStmt (SelectStmt {recursive, ctes, head, compounds, orderBy, limit}) : unit Pretty.doc =
    let
      val withDoc = prettyWith (recursive, ctes)
      val headDoc = prettySelectCore head
      val compDocs =
        List.map (fn (opKind, core) =>
          let
            val opStr =
              case opKind of
                Union => "UNION"
              | UnionAll => "UNION ALL"
              | Intersect => "INTERSECT"
              | Except => "EXCEPT"
          in
            Pretty.concat [Pretty.text (opStr ^ " "), prettySelectCore core]
          end) compounds
      val tailDocs = prettyOrderBy orderBy @ prettyLimit limit
    in
      Pretty.group (Pretty.concat [withDoc, spaceJoin (headDoc :: compDocs @ tailDocs)])
    end

  fun prettyFkClause (FkClause {table, columns, onDelete, onUpdate, deferrable, initiallyDeferred}) : unit Pretty.doc =
    let
      val colsDoc =
        if List.null columns then Pretty.empty
        else Pretty.concat [Pretty.text " ", parens (commaInline (List.map prettyIdent columns))]
      val delDoc =
        case onDelete of
          FkNoAction => Pretty.empty
        | _ => Pretty.text (" ON DELETE " ^ fkActionStr onDelete)
      val updDoc =
        case onUpdate of
          FkNoAction => Pretty.empty
        | _ => Pretty.text (" ON UPDATE " ^ fkActionStr onUpdate)
      val defDoc =
        if deferrable then
          Pretty.text (if initiallyDeferred then " DEFERRABLE INITIALLY DEFERRED" else " DEFERRABLE INITIALLY IMMEDIATE")
        else if initiallyDeferred then Pretty.text " NOT DEFERRABLE INITIALLY DEFERRED"
        else Pretty.empty
    in
      Pretty.concat [Pretty.text "REFERENCES ", prettyIdent table, colsDoc, delDoc, updDoc, defDoc]
    end

  fun isSimpleDefaultExpr (e : expr) : bool =
    case e of
      ELiteral _ => true
    | EUnary (OpNeg, ELiteral (SqliteValue.Int _)) => true
    | EUnary (OpNeg, ELiteral (SqliteValue.Real _)) => true
    | EUnary (OpPos, ELiteral (SqliteValue.Int _)) => true
    | EUnary (OpPos, ELiteral (SqliteValue.Real _)) => true
    | ECall {name, distinct, args, star, filter, over} =>
        isNiladicTimeCall (name, distinct, args, star, filter, over)
    | _ => false

  fun prettyColConstraint (cc : col_constraint) : unit Pretty.doc =
    case cc of
      ColPrimaryKey {order, conflict, autoIncrement} =>
        let
          val ordDoc = case order of Asc => Pretty.empty | Desc => Pretty.text " DESC"
          val confDoc = case conflict of NONE => Pretty.empty | SOME c => Pretty.text (" ON CONFLICT " ^ conflictStr c)
          val aiDoc = if autoIncrement then Pretty.text " AUTOINCREMENT" else Pretty.empty
        in
          Pretty.concat [Pretty.text "PRIMARY KEY", ordDoc, confDoc, aiDoc]
        end
    | ColNotNull conflict =>
        let val confDoc = case conflict of NONE => Pretty.empty | SOME c => Pretty.text (" ON CONFLICT " ^ conflictStr c)
        in Pretty.concat [Pretty.text "NOT NULL", confDoc]
        end
    | ColUnique conflict =>
        let val confDoc = case conflict of NONE => Pretty.empty | SOME c => Pretty.text (" ON CONFLICT " ^ conflictStr c)
        in Pretty.concat [Pretty.text "UNIQUE", confDoc]
        end
    | ColCheck e => Pretty.concat [Pretty.text "CHECK ", parens (prettyExpr e)]
    | ColDefault e =>
        if isSimpleDefaultExpr e then Pretty.concat [Pretty.text "DEFAULT ", prettyExpr e]
        else Pretty.concat [Pretty.text "DEFAULT ", parens (prettyExpr e)]
    | ColCollate c => Pretty.concat [Pretty.text "COLLATE ", prettyIdent c]
    | ColForeignKey fk => prettyFkClause fk
    | ColGenerated {expr = e, stored} =>
        Pretty.concat
          [Pretty.text "GENERATED ALWAYS AS ", parens (prettyExpr e),
           Pretty.text (if stored then " STORED" else " VIRTUAL")]

  fun prettyColDef (ColDef {name, typeName, constraints}) : unit Pretty.doc =
    let
      val tyDoc = if typeName = "" then [] else [Pretty.text typeName]
      val conDocs = List.map prettyColConstraint constraints
    in
      spaceJoin (prettyIdent name :: (tyDoc @ conDocs))
    end

  fun prettyTableConstraint (tc : table_constraint) : unit Pretty.doc =
    case tc of
      TblPrimaryKey {cols, conflict} =>
        let val confDoc = case conflict of NONE => Pretty.empty | SOME c => Pretty.text (" ON CONFLICT " ^ conflictStr c)
        in Pretty.concat [Pretty.text "PRIMARY KEY ", parens (commaInline (List.map prettyOrderTerm cols)), confDoc]
        end
    | TblUnique {cols, conflict} =>
        let val confDoc = case conflict of NONE => Pretty.empty | SOME c => Pretty.text (" ON CONFLICT " ^ conflictStr c)
        in Pretty.concat [Pretty.text "UNIQUE ", parens (commaInline (List.map prettyOrderTerm cols)), confDoc]
        end
    | TblCheck e => Pretty.concat [Pretty.text "CHECK ", parens (prettyExpr e)]
    | TblForeignKey {columns, fkRef} =>
        Pretty.concat [Pretty.text "FOREIGN KEY ", parens (commaInline (List.map prettyIdent columns)),
                       Pretty.text " ", prettyFkClause fkRef]

  fun prettySetClauses (sets : (string list * expr) list) : unit Pretty.doc =
    commaInline (List.map (fn (cols, rhs) =>
      let
        val lhsDoc =
          case cols of
            [c] => prettyIdent c
          | _ => parens (commaInline (List.map prettyIdent cols))
      in
        Pretty.concat [lhsDoc, Pretty.text " = ", prettyExpr rhs]
      end) sets)

  fun prettyUpsert (Upsert {targetCols, targetWhere, doUpdate}) : unit Pretty.doc =
    let
      val targDoc =
        case targetCols of
          NONE => Pretty.empty
        | SOME cols =>
            let
              val twDoc =
                case targetWhere of
                  NONE => Pretty.empty
                | SOME w => Pretty.concat [Pretty.text " WHERE ", prettyExpr w]
            in
              Pretty.concat [Pretty.text " ", parens (commaInline (List.map prettyOrderTerm cols)), twDoc]
            end
      val doDoc =
        case doUpdate of
          NONE => Pretty.text " DO NOTHING"
        | SOME {sets, whereExpr} =>
            let
              val wDoc =
                case whereExpr of
                  NONE => Pretty.empty
                | SOME w => Pretty.concat [Pretty.text " WHERE ", prettyExpr w]
            in
              Pretty.concat [Pretty.text " DO UPDATE SET ", prettySetClauses sets, wDoc]
            end
    in
      Pretty.concat [Pretty.text "ON CONFLICT", targDoc, doDoc]
    end

  fun prettyReturning (ret : result_column list) : unit Pretty.doc list =
    if List.null ret then []
    else [Pretty.concat [Pretty.text "RETURNING ", commaInline (List.map prettyResultColumn ret)]]

  fun prettyPragmaValue (pv : pragma_value) : unit Pretty.doc =
    case pv of
      PragmaIdent s => prettyIdent s
    | PragmaLiteral v => Pretty.text (formatValue v)

  fun prettyStmt (s : stmt) : unit Pretty.doc =
    case s of
      SSelect sel => prettySelectStmt sel
    | SInsert {recursive, ctes, conflict, schema, table, alias, columns, source, upserts, returning} =>
        let
          val withDoc = prettyWith (recursive, ctes)
          val confStr = case conflict of NONE => "" | SOME c => " OR " ^ conflictStr c
          val aliasDoc = case alias of NONE => Pretty.empty | SOME a => Pretty.concat [Pretty.text " AS ", prettyIdent a]
          val colsDoc =
            case columns of
              NONE => Pretty.empty
            | SOME cs => Pretty.concat [Pretty.text " ", parens (commaInline (List.map prettyIdent cs))]
          val srcDoc =
            case source of
              NONE => Pretty.text " DEFAULT VALUES"
            | SOME sel => Pretty.concat [Pretty.text " ", prettySelectStmt sel]
          val upDocs = List.map prettyUpsert upserts
          val retDocs = prettyReturning returning
          val headDoc =
            Pretty.concat
              [Pretty.text ("INSERT" ^ confStr ^ " INTO "),
               prettySchemaName (schema, table), aliasDoc, colsDoc, srcDoc]
        in
          Pretty.group (Pretty.concat [withDoc, spaceJoin (headDoc :: (upDocs @ retDocs))])
        end
    | SUpdate {recursive, ctes, conflict, schema, table, alias, sets, from, whereExpr, returning, orderBy, limit} =>
        let
          val withDoc = prettyWith (recursive, ctes)
          val confStr = case conflict of NONE => "" | SOME c => " OR " ^ conflictStr c
          val aliasDoc = case alias of NONE => Pretty.empty | SOME a => Pretty.concat [Pretty.text " AS ", prettyIdent a]
          val headDoc =
            Pretty.concat
              [Pretty.text ("UPDATE" ^ confStr ^ " "), prettySchemaName (schema, table),
               aliasDoc, Pretty.text " SET ", prettySetClauses sets]
          val fromPart = case from of NONE => [] | SOME f => [Pretty.concat [Pretty.text "FROM ", prettyTableRef f]]
          val wherePart = case whereExpr of NONE => [] | SOME w => [Pretty.concat [Pretty.text "WHERE ", prettyExpr w]]
          val tail = fromPart @ wherePart @ prettyReturning returning @ prettyOrderBy orderBy @ prettyLimit limit
        in
          Pretty.group (Pretty.concat [withDoc, spaceJoin (headDoc :: tail)])
        end
    | SDelete {recursive, ctes, schema, table, alias, whereExpr, returning, orderBy, limit} =>
        let
          val withDoc = prettyWith (recursive, ctes)
          val aliasDoc = case alias of NONE => Pretty.empty | SOME a => Pretty.concat [Pretty.text " AS ", prettyIdent a]
          val headDoc = Pretty.concat [Pretty.text "DELETE FROM ", prettySchemaName (schema, table), aliasDoc]
          val wherePart = case whereExpr of NONE => [] | SOME w => [Pretty.concat [Pretty.text "WHERE ", prettyExpr w]]
          val tail = wherePart @ prettyReturning returning @ prettyOrderBy orderBy @ prettyLimit limit
        in
          Pretty.group (Pretty.concat [withDoc, spaceJoin (headDoc :: tail)])
        end
    | SCreateTable {temp, ifNotExists, schema, name, columns, constraints, withoutRowid, strict, asSelect} =>
        let
          val kw = "CREATE " ^ (if temp then "TEMP " else "") ^ "TABLE "
                   ^ (if ifNotExists then "IF NOT EXISTS " else "")
          val nameDoc = prettySchemaName (schema, name)
        in
          case asSelect of
            SOME sel =>
              Pretty.group (Pretty.concat [Pretty.text kw, nameDoc, Pretty.text " AS ", prettySelectStmt sel])
          | NONE =>
              let
                val items = List.map prettyColDef columns @ List.map prettyTableConstraint constraints
                val opts =
                  (if withoutRowid then ["WITHOUT ROWID"] else [])
                  @ (if strict then ["STRICT"] else [])
                val optDoc =
                  if List.null opts then Pretty.empty
                  else Pretty.text (" " ^ String.concatWith ", " opts)
              in
                Pretty.group (Pretty.concat [Pretty.text kw, nameDoc, Pretty.text " ", parens (commaSep items), optDoc])
              end
        end
    | SCreateIndex {unique, ifNotExists, schema, name, table, columns, whereExpr} =>
        let
          val kw = "CREATE " ^ (if unique then "UNIQUE " else "") ^ "INDEX "
                   ^ (if ifNotExists then "IF NOT EXISTS " else "")
          val whereDoc = case whereExpr of NONE => Pretty.empty | SOME w => Pretty.concat [Pretty.text " WHERE ", prettyExpr w]
        in
          Pretty.group (Pretty.concat
            [Pretty.text kw, prettySchemaName (schema, name), Pretty.text " ON ",
             prettyIdent table, Pretty.text " ", parens (commaInline (List.map prettyOrderTerm columns)), whereDoc])
        end
    | SCreateView {temp, ifNotExists, schema, name, columns, query} =>
        let
          val kw = "CREATE " ^ (if temp then "TEMP " else "") ^ "VIEW "
                   ^ (if ifNotExists then "IF NOT EXISTS " else "")
          val colsDoc =
            case columns of
              NONE => Pretty.empty
            | SOME cs => Pretty.concat [Pretty.text " ", parens (commaInline (List.map prettyIdent cs))]
        in
          Pretty.group (Pretty.concat
            [Pretty.text kw, prettySchemaName (schema, name), colsDoc, Pretty.text " AS ", prettySelectStmt query])
        end
    | SCreateTrigger {temp, ifNotExists, schema, name, timing, event, table, whenExpr, body} =>
        let
          val kw = "CREATE " ^ (if temp then "TEMP " else "") ^ "TRIGGER "
                   ^ (if ifNotExists then "IF NOT EXISTS " else "")
          val timStr =
            case timing of
              Before => "BEFORE"
            | After => "AFTER"
            | InsteadOf => "INSTEAD OF"
          val evDoc =
            case event of
              TrigInsert => Pretty.text "INSERT"
            | TrigDelete => Pretty.text "DELETE"
            | TrigUpdate NONE => Pretty.text "UPDATE"
            | TrigUpdate (SOME cs) =>
                Pretty.concat [Pretty.text "UPDATE OF ", commaInline (List.map prettyIdent cs)]
          val whenDoc =
            case whenExpr of
              NONE => Pretty.empty
            | SOME w => Pretty.concat [Pretty.text " WHEN ", prettyExpr w]
          val bodyDocs =
            List.map (fn b => Pretty.concat [prettyStmt b, Pretty.text ";"]) body
        in
          Pretty.group (Pretty.concat
            [Pretty.text kw, prettySchemaName (schema, name), Pretty.text (" " ^ timStr ^ " "),
             evDoc, Pretty.text " ON ", prettyIdent table, whenDoc,
             Pretty.text " BEGIN ", spaceJoin bodyDocs, Pretty.text " END"])
        end
    | SCreateVirtualTable {ifNotExists, schema, name, moduleName, moduleArgs} =>
        let
          val kw = "CREATE VIRTUAL TABLE " ^ (if ifNotExists then "IF NOT EXISTS " else "")
          val argsDoc =
            if List.null moduleArgs then Pretty.empty
            else parens (commaInline (List.map Pretty.text moduleArgs))
        in
          Pretty.group (Pretty.concat
            [Pretty.text kw, prettySchemaName (schema, name),
             Pretty.text " USING ", prettyIdent moduleName, argsDoc])
        end
    | SAlterTable {schema, table, action} =>
        let
          val actDoc =
            case action of
              AlterRenameTable newName => Pretty.concat [Pretty.text "RENAME TO ", prettyIdent newName]
            | AlterRenameColumn (oldCol, newCol) =>
                Pretty.concat [Pretty.text "RENAME COLUMN ", prettyIdent oldCol, Pretty.text " TO ", prettyIdent newCol]
            | AlterAddColumn cd => Pretty.concat [Pretty.text "ADD COLUMN ", prettyColDef cd]
            | AlterDropColumn col => Pretty.concat [Pretty.text "DROP COLUMN ", prettyIdent col]
        in
          Pretty.concat [Pretty.text "ALTER TABLE ", prettySchemaName (schema, table), Pretty.text " ", actDoc]
        end
    | SDrop {kind, ifExists, schema, name} =>
        Pretty.concat
          [Pretty.text ("DROP " ^ Ascii.toUpper kind ^ " " ^ (if ifExists then "IF EXISTS " else "")),
           prettySchemaName (schema, name)]
    | SBegin tk =>
        (case tk of
           TxDeferred => Pretty.text "BEGIN DEFERRED"
         | TxImmediate => Pretty.text "BEGIN IMMEDIATE"
         | TxExclusive => Pretty.text "BEGIN EXCLUSIVE")
    | SCommit => Pretty.text "COMMIT"
    | SRollback NONE => Pretty.text "ROLLBACK"
    | SRollback (SOME sp) => Pretty.concat [Pretty.text "ROLLBACK TO SAVEPOINT ", prettyIdent sp]
    | SSavepoint sp => Pretty.concat [Pretty.text "SAVEPOINT ", prettyIdent sp]
    | SRelease sp => Pretty.concat [Pretty.text "RELEASE SAVEPOINT ", prettyIdent sp]
    | SPragma {schema, name, value} =>
        let
          val valDoc =
            case value of
              NONE => Pretty.empty
            | SOME pv => Pretty.concat [Pretty.text " = ", prettyPragmaValue pv]
        in
          Pretty.concat [Pretty.text "PRAGMA ", prettySchemaName (schema, name), valDoc]
        end
    | SAttach {expr = e, schema} =>
        Pretty.concat [Pretty.text "ATTACH ", prettyExpr e, Pretty.text " AS ", prettyIdent schema]
    | SDetach schema =>
        Pretty.concat [Pretty.text "DETACH ", prettyIdent schema]
    | SVacuum {schema, into} =>
        let
          val scDoc = case schema of NONE => Pretty.empty | SOME sc => Pretty.concat [Pretty.text " ", prettyIdent sc]
          val intoDoc = case into of NONE => Pretty.empty | SOME e => Pretty.concat [Pretty.text " INTO ", prettyExpr e]
        in
          Pretty.concat [Pretty.text "VACUUM", scDoc, intoDoc]
        end
    | SAnalyze {schema, target} =>
        (case (schema, target) of
           (NONE, NONE) => Pretty.text "ANALYZE"
         | (SOME sc, NONE) => Pretty.concat [Pretty.text "ANALYZE ", prettyIdent sc]
         | (NONE, SOME t) => Pretty.concat [Pretty.text "ANALYZE ", prettyIdent t]
         | (SOME sc, SOME t) => Pretty.concat [Pretty.text "ANALYZE ", prettyIdent sc, Pretty.text ".", prettyIdent t])
    | SReindex {schema, target} =>
        (case (schema, target) of
           (NONE, NONE) => Pretty.text "REINDEX"
         | (SOME sc, NONE) => Pretty.concat [Pretty.text "REINDEX ", prettyIdent sc]
         | (NONE, SOME t) => Pretty.concat [Pretty.text "REINDEX ", prettyIdent t]
         | (SOME sc, SOME t) => Pretty.concat [Pretty.text "REINDEX ", prettyIdent sc, Pretty.text ".", prettyIdent t])
    | SExplain {queryPlan, stmt = inner} =>
        Pretty.concat
          [Pretty.text (if queryPlan then "EXPLAIN QUERY PLAN " else "EXPLAIN "),
           prettyStmt inner]

  fun formatStmt (s : stmt) : string =
    Pretty.render 80 (prettyStmt s)
end
