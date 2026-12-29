(* file: lib/sqlite/sqlite_parser.sml *)
(* Internal SQLite 3.45 recursive-descent statement parser and Pratt
   expression parser producing the AST declared in SQLITE_SQL. *)
structure SqliteParser =
struct
  structure L = SqliteLexer

  exception ParseError of {offset : int, line : int, col : int, message : string}

  datatype conflict_action =
      OnAbort
    | OnFail
    | OnIgnore
    | OnReplace
    | OnRollback

  datatype sort_order =
      Asc
    | Desc

  datatype nulls_order =
      NullsFirst
    | NullsLast

  datatype join_kind =
      JoinInner
    | JoinLeft
    | JoinRight
    | JoinFull
    | JoinCross

  datatype tx_kind =
      TxDeferred
    | TxImmediate
    | TxExclusive

  datatype fk_action =
      FkNoAction
    | FkRestrict
    | FkSetNull
    | FkSetDefault
    | FkCascade

  datatype trigger_timing =
      Before
    | After
    | InsteadOf

  datatype trigger_event =
      TrigInsert
    | TrigDelete
    | TrigUpdate of string list option

  datatype bin_op =
      OpConcat
    | OpJsonExtract
    | OpJsonExtractText
    | OpMul
    | OpDiv
    | OpMod
    | OpAdd
    | OpSub
    | OpShl
    | OpShr
    | OpBitAnd
    | OpBitOr
    | OpLt
    | OpLe
    | OpGt
    | OpGe
    | OpEq
    | OpNe
    | OpIs
    | OpIsNot
    | OpAnd
    | OpOr

  datatype un_op =
      OpNeg
    | OpPos
    | OpBitNot
    | OpNot

  datatype frame_unit =
      FrameRows
    | FrameRange
    | FrameGroups

  datatype frame_bound =
      UnboundedPreceding
    | Preceding of expr
    | CurrentRow
    | Following of expr
    | UnboundedFollowing

  and frame_exclude =
      ExcludeNoOthers
    | ExcludeCurrentRow
    | ExcludeGroup
    | ExcludeTies

  and window_spec =
      WindowSpec of
        {baseName : string option,
         partitionBy : expr list,
         orderBy : order_term list,
         frame : {frameUnit : frame_unit,
                  start : frame_bound,
                  finish : frame_bound option,
                  exclude : frame_exclude} option}

  and bind_param =
      ParamAnon of int
    | ParamNumbered of int
    | ParamNamed of string

  and expr =
      ELiteral of SqliteValue.value
    | EParam of bind_param
    | EColumn of {schema : string option, table : string option, column : string}
    | EUnary of un_op * expr
    | EBinary of bin_op * expr * expr
    | ECollate of expr * string
    | EBetween of {value : expr, negated : bool, low : expr, high : expr}
    | EInList of {value : expr, negated : bool, items : expr list}
    | EInSelect of {value : expr, negated : bool, query : select_stmt}
    | EInTable of {value : expr, negated : bool, schema : string option, table : string, args : expr list option}
    | ELike of {value : expr, negated : bool, pattern : expr, escape : expr option, isGlob : bool}
    | EMatch of {value : expr, negated : bool, pattern : expr, matchOp : string}
    | EIsNull of {value : expr, negated : bool}
    | ECast of expr * string
    | ECase of {operand : expr option, whens : (expr * expr) list, elseExpr : expr option}
    | ECall of {name : string, distinct : bool, args : expr list, star : bool,
                filter : expr option, over : window_spec option}
    | ESubquery of select_stmt
    | EExists of {negated : bool, query : select_stmt}
    | ERaise of {action : conflict_action option, message : string option}
    | ETuple of expr list

  and order_term =
      OrderTerm of {expr : expr, order : sort_order, nulls : nulls_order option}

  and result_column =
      ResAll
    | ResTableAll of string
    | ResExpr of expr * string option

  and table_ref =
      FromTable of {schema : string option, name : string, args : expr list option,
                    alias : string option, indexedBy : string option, notIndexed : bool}
    | FromSubquery of {query : select_stmt, alias : string option}
    | FromJoin of {left : table_ref, kind : join_kind, natural : bool,
                   right : table_ref, on : expr option, using : string list option}

  and cte =
      Cte of {name : string, columns : string list option,
              materialized : bool option, query : select_stmt}

  and compound_op =
      Union
    | UnionAll
    | Intersect
    | Except

  and select_core =
      SelectCore of
        {distinct : bool,
         columns : result_column list,
         from : table_ref option,
         whereExpr : expr option,
         groupBy : expr list,
         having : expr option,
         windows : (string * window_spec) list}
    | ValuesCore of expr list list

  and select_stmt =
      SelectStmt of
        {recursive : bool,
         ctes : cte list,
         head : select_core,
         compounds : (compound_op * select_core) list,
         orderBy : order_term list,
         limit : {count : expr, offset : expr option} option}

  and fk_clause =
      FkClause of
        {table : string,
         columns : string list,
         onDelete : fk_action,
         onUpdate : fk_action,
         deferrable : bool,
         initiallyDeferred : bool}

  and col_constraint =
      ColPrimaryKey of {order : sort_order, conflict : conflict_action option, autoIncrement : bool}
    | ColNotNull of conflict_action option
    | ColUnique of conflict_action option
    | ColCheck of expr
    | ColDefault of expr
    | ColCollate of string
    | ColForeignKey of fk_clause
    | ColGenerated of {expr : expr, stored : bool}

  and table_constraint =
      TblPrimaryKey of {cols : order_term list, conflict : conflict_action option}
    | TblUnique of {cols : order_term list, conflict : conflict_action option}
    | TblCheck of expr
    | TblForeignKey of {columns : string list, fkRef : fk_clause}

  and col_def =
      ColDef of {name : string, typeName : string, constraints : col_constraint list}

  and upsert_clause =
      Upsert of
        {targetCols : order_term list option,
         targetWhere : expr option,
         doUpdate : {sets : (string list * expr) list, whereExpr : expr option} option}

  and alter_action =
      AlterRenameTable of string
    | AlterRenameColumn of string * string
    | AlterAddColumn of col_def
    | AlterDropColumn of string

  and pragma_value =
      PragmaIdent of string
    | PragmaLiteral of SqliteValue.value

  and stmt =
      SSelect of select_stmt
    | SInsert of
        {recursive : bool, ctes : cte list, conflict : conflict_action option,
         schema : string option, table : string, alias : string option,
         columns : string list option, source : select_stmt option,
         upserts : upsert_clause list, returning : result_column list}
    | SUpdate of
        {recursive : bool, ctes : cte list, conflict : conflict_action option,
         schema : string option, table : string, alias : string option,
         sets : (string list * expr) list, from : table_ref option,
         whereExpr : expr option, returning : result_column list,
         orderBy : order_term list, limit : {count : expr, offset : expr option} option}
    | SDelete of
        {recursive : bool, ctes : cte list, schema : string option, table : string,
         alias : string option, whereExpr : expr option, returning : result_column list,
         orderBy : order_term list, limit : {count : expr, offset : expr option} option}
    | SCreateTable of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         columns : col_def list, constraints : table_constraint list,
         withoutRowid : bool, strict : bool, asSelect : select_stmt option}
    | SCreateIndex of
        {unique : bool, ifNotExists : bool, schema : string option, name : string,
         table : string, columns : order_term list, whereExpr : expr option}
    | SCreateView of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         columns : string list option, query : select_stmt}
    | SCreateTrigger of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         timing : trigger_timing, event : trigger_event, table : string,
         whenExpr : expr option, body : stmt list}
    | SCreateVirtualTable of
        {ifNotExists : bool, schema : string option, name : string,
         moduleName : string, moduleArgs : string list}
    | SAlterTable of {schema : string option, table : string, action : alter_action}
    | SDrop of {kind : string, ifExists : bool, schema : string option, name : string}
    | SBegin of tx_kind
    | SCommit
    | SRollback of string option
    | SSavepoint of string
    | SRelease of string
    | SPragma of {schema : string option, name : string, value : pragma_value option}
    | SAttach of {expr : expr, schema : string}
    | SDetach of string
    | SVacuum of {schema : string option, into : expr option}
    | SAnalyze of {schema : string option, target : string option}
    | SReindex of {schema : string option, target : string option}
    | SExplain of {queryPlan : bool, stmt : stmt}

  val defaultMaxExprDepth : int = 1000

  val minInt64 : Int64.int =
    case Int64.minInt of
      SOME v => v
    | NONE => ~9223372036854775808 : Int64.int

  val maxInt64 : Int64.int =
    case Int64.maxInt of
      SOME v => v
    | NONE => 9223372036854775807 : Int64.int

  val maxInt64Inf : IntInf.int = Int64.toLarge maxInt64

  val strictKeywords : StringSet.set =
    StringSet.fromList
      ["ALL", "ALTER", "AND", "AS", "BETWEEN", "BY", "CASE", "CAST", "CHECK",
       "COLLATE", "COMMIT", "CONSTRAINT", "CREATE", "CROSS", "CURRENT_DATE",
       "CURRENT_TIME", "CURRENT_TIMESTAMP", "DEFAULT", "DEFERRABLE", "DELETE",
       "DISTINCT", "DROP", "ELSE", "END", "EXCEPT", "EXISTS", "FALSE",
       "FOREIGN", "FROM", "FULL", "GROUP", "HAVING", "IN", "INDEX", "INNER",
       "INSERT", "INTERSECT", "INTO", "IS", "ISNULL", "JOIN", "LEFT", "LIMIT",
       "NATURAL", "NOT", "NOTNULL", "NULL", "ON", "OR", "ORDER", "OUTER",
       "PRIMARY", "REFERENCES", "RIGHT", "ROLLBACK", "SELECT", "SET", "TABLE",
       "THEN", "TO", "TRANSACTION", "TRUE", "UNION", "UNIQUE", "UPDATE",
       "USING", "VALUES", "WHEN", "WHERE", "WITH"]

  val selectAliasStopKws : StringSet.set =
    StringSet.fromList
      ["FROM", "WHERE", "GROUP", "HAVING", "WINDOW", "UNION", "INTERSECT",
       "EXCEPT", "ORDER", "LIMIT", "INTO", "VALUES", "RETURNING", "SET", "ON",
       "END", "WHEN", "THEN", "ELSE", "AND", "OR"]

  val fromAliasStopKws : StringSet.set =
    StringSet.fromList
      ["WHERE", "GROUP", "HAVING", "WINDOW", "UNION", "INTERSECT", "EXCEPT",
       "ORDER", "LIMIT", "JOIN", "INNER", "LEFT", "RIGHT", "FULL", "CROSS",
       "NATURAL", "ON", "USING", "INDEXED", "NOT", "SET", "RETURNING",
       "VALUES", "FOR", "WHEN", "BEGIN", "END"]

  val colConstraintStartKws : StringSet.set =
    StringSet.fromList
      ["CONSTRAINT", "PRIMARY", "NOT", "NULL", "UNIQUE", "CHECK", "DEFAULT",
       "COLLATE", "REFERENCES", "GENERATED", "AS"]

  val precOr : int = 10
  val precAnd : int = 20
  val precNot : int = 30
  val precCmp : int = 40
  val precRel : int = 50
  val precBit : int = 60
  val precAdd : int = 70
  val precMul : int = 80
  val precConcat : int = 90
  val precCollate : int = 100
  val precUnary : int = 110

  fun errorAtPos (p : SourcePos.pos, msg : string) : 'a =
    raise ParseError
      {offset = IntInf.toInt (#byteOffset p), line = #line p, col = #column p, message = msg}

  fun errorAt (tok : L.token, msg : string) : 'a =
    errorAtPos (#startPos (#span tok), msg)

  fun parseHexInt64 (tok : L.token, s : string) : Int64.int =
    let
      val hexDigits = String.extract (s, 2, NONE)
      fun stripLeadingZeros (i, n) =
        if i < n andalso String.sub (hexDigits, i) = #"0" then
          stripLeadingZeros (i + 1, n)
        else String.extract (hexDigits, i, NONE)
      val trimmed = stripLeadingZeros (0, String.size hexDigits)
    in
      if String.size trimmed > 16 then
        errorAt (tok, "hexadecimal integer literal too big")
      else
        let
          fun loop (i, n, acc : Word64.word) =
            if i >= n then acc
            else
              case Hex.digitVal (String.sub (trimmed, i)) of
                SOME d => loop (i + 1, n, Word64.+ (Word64.<< (acc, 0w4), Word64.fromInt d))
              | NONE =>
                  errorAt (tok, "invalid hexadecimal literal")
          val w = loop (0, String.size trimmed, 0w0)
        in
          Int64.fromLarge (Word64.toLargeIntX w)
        end
    end

  fun parseRealLexeme (tok : L.token, s : string) : SqliteValue.value =
    let
      val n = String.size s
      fun findChar (c : char, i : int) =
        if i >= n then NONE
        else if String.sub (s, i) = c then SOME i
        else findChar (c, i + 1)
      val expPosOpt =
        case findChar (#"e", 0) of
          SOME i => SOME i
        | NONE => findChar (#"E", 0)
      val (mantRaw, expPart) =
        case expPosOpt of
          NONE => (s, "")
        | SOME idx => (String.substring (s, 0, idx), String.extract (s, idx + 1, NONE))
      val mantFixed =
        let
          val m0 =
            if String.size mantRaw > 0 andalso String.sub (mantRaw, 0) = #"." then
              "0" ^ mantRaw
            else mantRaw
          val ml = String.size m0
        in
          if ml > 0 andalso String.sub (m0, ml - 1) = #"." then m0 ^ "0" else m0
        end
      val expFixed =
        if expPart = "" then ""
        else if String.sub (expPart, 0) = #"-" then "E~" ^ String.extract (expPart, 1, NONE)
        else if String.sub (expPart, 0) = #"+" then "E" ^ String.extract (expPart, 1, NONE)
        else "E" ^ expPart
      val smlStr = mantFixed ^ expFixed
      val parsed =
        Real.fromString smlStr
        handle Overflow =>
          if String.size expPart > 0 andalso String.sub (expPart, 0) = #"-" then SOME 0.0
          else SOME Real.posInf
    in
      case parsed of
        SOME r => if Real.isNan r then SqliteValue.Null else SqliteValue.Real r
      | NONE => errorAt (tok, "invalid real literal")
    end

  fun isHexIntLexeme (s : string) : bool =
    String.size s >= 2 andalso String.sub (s, 0) = #"0"
    andalso (String.sub (s, 1) = #"x" orelse String.sub (s, 1) = #"X")

  fun stripLeadingZerosDec (s : string) : string =
    let
      val n = String.size s
      fun go i =
        if i + 1 < n andalso String.sub (s, i) = #"0" then go (i + 1)
        else if i = 0 then s
        else String.extract (s, i, NONE)
    in
      go 0
    end

  fun parseIntLexeme (tok : L.token, s : string) : SqliteValue.value =
    if isHexIntLexeme s then
      SqliteValue.Int (parseHexInt64 (tok, s))
    else
      let val trimmed = stripLeadingZerosDec s
      in
        if String.size trimmed > 19 then
          parseRealLexeme (tok, s)
        else
          case IntInf.fromString trimmed of
            SOME v =>
              if v <= maxInt64Inf then SqliteValue.Int (Int64.fromLarge v)
              else parseRealLexeme (tok, s)
          | NONE => errorAt (tok, "invalid integer literal")
      end

  fun isNegInt64Min (s : string) : bool =
    if isHexIntLexeme s then false
    else
      let val trimmed = stripLeadingZerosDec s
      in
        if String.size trimmed <> 19 then false
        else
          case IntInf.fromString trimmed of
            SOME v => v = IntInf.+ (maxInt64Inf, 1)
          | NONE => false
      end

  type parser_state =
    {src : string,
     tokens : L.token vector,
     pos : int ref,
     maxDepth : int}

  fun makeState (maxDepth : int, src : string, toks : L.token list) : parser_state =
    {src = src,
     tokens = Vector.fromList toks,
     pos = ref 0,
     maxDepth = maxDepth}

  fun tokAt (st : parser_state, idx : int) : L.token =
    let
      val len = Vector.length (#tokens st)
      val clamped = if idx < 0 then 0 else if idx >= len then len - 1 else idx
    in
      Vector.sub (#tokens st, clamped)
    end

  fun curTok (st : parser_state) : L.token =
    tokAt (st, !(#pos st))

  fun peek (st : parser_state) : L.tok_kind =
    #kind (curTok st)

  fun peekAt (st : parser_state, k : int) : L.tok_kind =
    #kind (tokAt (st, !(#pos st) + k))

  fun advance (st : parser_state) : unit =
    let
      val p = #pos st
      val len = Vector.length (#tokens st)
    in
      if !p + 1 < len then p := !p + 1 else ()
    end

  fun errorHere (st : parser_state, msg : string) : 'a =
    errorAt (curTok st, msg)

  fun isKwKind (k : L.tok_kind, kw : string) : bool =
    case k of
      L.TokIdent s => Ascii.eqIgnoreCase (s, kw)
    | _ => false

  fun isKw (st : parser_state, kw : string) : bool =
    isKwKind (peek st, kw)

  fun isKwAt (st : parser_state, offset : int, kw : string) : bool =
    isKwKind (peekAt (st, offset), kw)

  fun eatKw (st : parser_state, kw : string) : bool =
    if isKw (st, kw) then (advance st; true) else false

  fun expectKw (st : parser_state, kw : string) : unit =
    if eatKw (st, kw) then ()
    else errorHere (st, "expected keyword " ^ kw)

  fun eatLParen (st : parser_state) : bool =
    case peek st of L.TokLParen => (advance st; true) | _ => false

  fun eatRParen (st : parser_state) : bool =
    case peek st of L.TokRParen => (advance st; true) | _ => false

  fun eatComma (st : parser_state) : bool =
    case peek st of L.TokComma => (advance st; true) | _ => false

  fun eatSemi (st : parser_state) : bool =
    case peek st of L.TokSemi => (advance st; true) | _ => false

  fun eatDot (st : parser_state) : bool =
    case peek st of L.TokDot => (advance st; true) | _ => false

  fun eatEq (st : parser_state) : bool =
    case peek st of L.TokEq => (advance st; true) | _ => false

  fun expectLParen (st : parser_state) : unit =
    if eatLParen st then () else errorHere (st, "expected '('")

  fun expectRParen (st : parser_state) : unit =
    if eatRParen st then () else errorHere (st, "expected ')'")

  fun expectComma (st : parser_state) : unit =
    if eatComma st then () else errorHere (st, "expected ','")

  fun canBeIdent (s : string) : bool =
    not (StringSet.member (strictKeywords, Ascii.toUpper s))

  fun parseIdent (st : parser_state) : string =
    case peek st of
      L.TokQuotedIdent s => (advance st; s)
    | L.TokString s => (advance st; s)
    | L.TokIdent s =>
        if canBeIdent s then (advance st; s)
        else errorHere (st, "expected identifier, found keyword " ^ s)
    | _ => errorHere (st, "expected identifier")

  fun parseDotIdent (st : parser_state) : string =
    case peek st of
      L.TokQuotedIdent s => (advance st; s)
    | L.TokIdent s => (advance st; s)
    | _ => errorHere (st, "expected identifier after '.'")

  fun parseDdlDotIdent (st : parser_state) : string =
    case peek st of
      L.TokQuotedIdent s => (advance st; s)
    | L.TokString s => (advance st; s)
    | L.TokIdent s => (advance st; s)
    | _ => errorHere (st, "expected identifier after '.'")

  fun parseAliasIdent (st : parser_state) : string =
    case peek st of
      L.TokQuotedIdent s => (advance st; s)
    | L.TokString s => (advance st; s)
    | L.TokIdent s =>
        if canBeIdent s then (advance st; s)
        else errorHere (st, "expected alias identifier")
    | _ => errorHere (st, "expected alias identifier")

  fun parseImplicitAliasOpt (st : parser_state, stopKws : StringSet.set) : string option =
    case peek st of
      L.TokQuotedIdent s => (advance st; SOME s)
    | L.TokIdent s =>
        let val u = Ascii.toUpper s
        in
          if StringSet.member (stopKws, u) then NONE
          else if StringSet.member (strictKeywords, u) then NONE
          else (advance st; SOME s)
        end
    | _ => NONE

  fun parseSchemaAndName (st : parser_state) : string option * string =
    let val id1 = parseIdent st
    in
      if eatDot st then (SOME id1, parseDdlDotIdent st)
      else (NONE, id1)
    end

  fun parseCommaList (st : parser_state, p : parser_state -> 'a) : 'a list =
    let
      fun loop acc =
        let val item = p st
        in
          if eatComma st then loop (item :: acc)
          else List.rev (item :: acc)
        end
    in
      loop []
    end

  fun parseIdentList (st : parser_state) : string list =
    parseCommaList (st, parseIdent)

  fun checkDepth (st : parser_state, d : int) : unit =
    if d > #maxDepth st then
      errorHere (st, "expression depth limit exceeded")
    else ()

  fun isSelectStart (st : parser_state) : bool =
    isKw (st, "SELECT") orelse isKw (st, "VALUES") orelse isKw (st, "WITH")

  fun parseConflictAction (st : parser_state) : conflict_action =
    if eatKw (st, "ROLLBACK") then OnRollback
    else if eatKw (st, "ABORT") then OnAbort
    else if eatKw (st, "FAIL") then OnFail
    else if eatKw (st, "IGNORE") then OnIgnore
    else if eatKw (st, "REPLACE") then OnReplace
    else errorHere (st, "expected conflict action (ROLLBACK, ABORT, FAIL, IGNORE, REPLACE)")

  fun parseOptionalOnConflict (st : parser_state) : conflict_action option =
    if isKw (st, "ON") andalso isKwAt (st, 1, "CONFLICT") then
      (advance st; advance st; SOME (parseConflictAction st))
    else NONE

  fun parseSortOrderOpt (st : parser_state) : sort_order =
    if eatKw (st, "ASC") then Asc
    else if eatKw (st, "DESC") then Desc
    else Asc

  fun parseTypeName (st : parser_state) : string =
    let
      fun isStop () =
        case peek st of
          L.TokRParen => true
        | L.TokComma => true
        | L.TokSemi => true
        | L.TokEof => true
        | L.TokLParen => true
        | L.TokIdent s => StringSet.member (colConstraintStartKws, Ascii.toUpper s)
        | L.TokQuotedIdent _ => false
        | _ => true
      fun collectWords acc =
        if isStop () then List.rev acc
        else
          case peek st of
            L.TokIdent s => (advance st; collectWords (s :: acc))
          | L.TokQuotedIdent s => (advance st; collectWords (s :: acc))
          | _ => List.rev acc
      val words = collectWords []
      val base = String.concatWith " " words
      fun parseSignedInt () =
        let
          val signStr =
            case peek st of
              L.TokMinus => (advance st; "-")
            | L.TokPlus => (advance st; "+")
            | _ => ""
        in
          case peek st of
            L.TokInt s => (advance st; signStr ^ s)
          | L.TokReal s => (advance st; signStr ^ s)
          | _ => errorHere (st, "expected numeric type parameter")
        end
    in
      if base <> "" andalso eatLParen st then
        let
          val arg1 = parseSignedInt ()
          val argsStr =
            if eatComma st then arg1 ^ ", " ^ parseSignedInt ()
            else arg1
          val () = expectRParen st
        in
          base ^ "(" ^ argsStr ^ ")"
        end
      else base
    end

  fun parseExpr (st : parser_state, d : int) : expr =
    parseExprPrec (st, d, 0)

  and parseExprListOrEmpty (st : parser_state, d : int) : expr list =
    if eatRParen st then []
    else
      let
        val items = parseCommaList (st, fn s => parseExpr (s, d + 1))
        val () = expectRParen st
      in
        items
      end

  and parseOrderTerm (st : parser_state, d : int) : order_term =
    let
      val e = parseExpr (st, d + 1)
      val ord = parseSortOrderOpt st
      val nulls =
        if eatKw (st, "NULLS") then
          if eatKw (st, "FIRST") then SOME NullsFirst
          else if eatKw (st, "LAST") then SOME NullsLast
          else errorHere (st, "expected FIRST or LAST after NULLS")
        else NONE
    in
      OrderTerm {expr = e, order = ord, nulls = nulls}
    end

  and parseFrameBound (st : parser_state, d : int) : frame_bound =
    if eatKw (st, "UNBOUNDED") then
      if eatKw (st, "PRECEDING") then UnboundedPreceding
      else if eatKw (st, "FOLLOWING") then UnboundedFollowing
      else errorHere (st, "expected PRECEDING or FOLLOWING after UNBOUNDED")
    else if eatKw (st, "CURRENT") then
      (expectKw (st, "ROW"); CurrentRow)
    else
      let val e = parseExpr (st, d + 1)
      in
        if eatKw (st, "PRECEDING") then Preceding e
        else if eatKw (st, "FOLLOWING") then Following e
        else errorHere (st, "expected PRECEDING or FOLLOWING in window frame bound")
      end

  and parseWindowSpec (st : parser_state, d : int) : window_spec =
    let val () = checkDepth (st, d)
    in
      if not (eatLParen st) then
        WindowSpec
          {baseName = SOME (parseIdent st),
           partitionBy = [],
           orderBy = [],
           frame = NONE}
      else
        let
          val baseName =
            case peek st of
              L.TokRParen => NONE
            | L.TokIdent s =>
                let val u = Ascii.toUpper s
                in
                  if u = "PARTITION" orelse u = "ORDER" orelse u = "ROWS"
                     orelse u = "RANGE" orelse u = "GROUPS" then NONE
                  else (advance st; SOME s)
                end
            | L.TokQuotedIdent s => (advance st; SOME s)
            | _ => NONE
          val partitionBy =
            if eatKw (st, "PARTITION") then
              (expectKw (st, "BY");
               parseCommaList (st, fn s => parseExpr (s, d + 1)))
            else []
          val orderBy =
            if eatKw (st, "ORDER") then
              (expectKw (st, "BY");
               parseCommaList (st, fn s => parseOrderTerm (s, d)))
            else []
          val frame =
            let
              val unitOpt =
                if eatKw (st, "ROWS") then SOME FrameRows
                else if eatKw (st, "RANGE") then SOME FrameRange
                else if eatKw (st, "GROUPS") then SOME FrameGroups
                else NONE
            in
              case unitOpt of
                NONE => NONE
              | SOME u =>
                  let
                    val (startB, finishB) =
                      if eatKw (st, "BETWEEN") then
                        let
                          val b1 = parseFrameBound (st, d + 1)
                          val () = expectKw (st, "AND")
                          val b2 = parseFrameBound (st, d + 1)
                        in
                          (b1, SOME b2)
                        end
                      else
                        (parseFrameBound (st, d + 1), NONE)
                    val excl =
                      if eatKw (st, "EXCLUDE") then
                        if eatKw (st, "NO") then
                          (expectKw (st, "OTHERS"); ExcludeNoOthers)
                        else if eatKw (st, "CURRENT") then
                          (expectKw (st, "ROW"); ExcludeCurrentRow)
                        else if eatKw (st, "GROUP") then ExcludeGroup
                        else if eatKw (st, "TIES") then ExcludeTies
                        else errorHere (st, "expected NO OTHERS, CURRENT ROW, GROUP, or TIES")
                      else ExcludeNoOthers
                  in
                    SOME {frameUnit = u, start = startB, finish = finishB, exclude = excl}
                  end
            end
          val () = expectRParen st
        in
          WindowSpec
            {baseName = baseName,
             partitionBy = partitionBy,
             orderBy = orderBy,
             frame = frame}
        end
    end

  and parseExprPrefix (st : parser_state, d : int) : expr =
    let
      val () = checkDepth (st, d)
      val tok = curTok st
    in
      case #kind tok of
        L.TokInt s => (advance st; ELiteral (parseIntLexeme (tok, s)))
      | L.TokReal s => (advance st; ELiteral (parseRealLexeme (tok, s)))
      | L.TokString s => (advance st; ELiteral (SqliteValue.Text s))
      | L.TokBlob v => (advance st; ELiteral (SqliteValue.Blob v))
      | L.TokParam (L.TokParamAnon i) => (advance st; EParam (ParamAnon i))
      | L.TokParam (L.TokParamNumbered i) => (advance st; EParam (ParamNumbered i))
      | L.TokParam (L.TokParamNamed s) => (advance st; EParam (ParamNamed s))
      | L.TokMinus =>
          (advance st;
           case curTok st of
             nt as {kind = L.TokInt s, ...} =>
               (advance st;
                if isHexIntLexeme s then
                  let val i = parseHexInt64 (nt, s)
                  in
                    if i < (0 : Int64.int) then
                      errorAt (nt, "hexadecimal integer literal too big")
                    else ELiteral (SqliteValue.Int (Int64.~ i))
                  end
                else if isNegInt64Min s then ELiteral (SqliteValue.Int minInt64)
                else
                  case parseIntLexeme (nt, s) of
                    SqliteValue.Int i =>
                      if i >= (0 : Int64.int) then ELiteral (SqliteValue.Int (Int64.~ i))
                      else EUnary (OpNeg, ELiteral (SqliteValue.Int i))
                  | other => EUnary (OpNeg, ELiteral other))
           | nt as {kind = L.TokReal s, ...} =>
               (advance st; ELiteral (SqliteValue.negate (parseRealLexeme (nt, s))))
           | _ => EUnary (OpNeg, parseExprPrec (st, d + 1, precUnary)))
      | L.TokPlus =>
          (advance st; EUnary (OpPos, parseExprPrec (st, d + 1, precUnary)))
      | L.TokTilde =>
          (advance st; EUnary (OpBitNot, parseExprPrec (st, d + 1, precUnary)))
      | L.TokLParen =>
          (advance st;
           if isSelectStart st then
             let
               val q = parseSelectStmt (st, d + 1)
               val () = expectRParen st
             in
               ESubquery q
             end
           else
             let val first = parseExpr (st, d + 1)
             in
               if eatComma st then
                 let
                   val rest = parseCommaList (st, fn s => parseExpr (s, d + 1))
                   val () = expectRParen st
                 in
                   ETuple (first :: rest)
                 end
               else
                 (expectRParen st; first)
             end)
      | L.TokQuotedIdent s =>
          (advance st; parseIdentOrCall (st, d, s))
      | L.TokIdent s =>
          let val u = Ascii.toUpper s
          in
            if u = "NULL" then (advance st; ELiteral SqliteValue.Null)
            else if u = "TRUE" then (advance st; ELiteral (SqliteValue.Int (1 : Int64.int)))
            else if u = "FALSE" then (advance st; ELiteral (SqliteValue.Int (0 : Int64.int)))
            else if u = "CURRENT_TIME" orelse u = "CURRENT_DATE" orelse u = "CURRENT_TIMESTAMP" then
              (advance st;
               ECall {name = u, distinct = false, args = [], star = false, filter = NONE, over = NONE})
            else if u = "NOT" then
              (advance st;
               if isKw (st, "EXISTS") andalso peekAt (st, 1) = L.TokLParen then
                 (advance st; expectLParen st;
                  let
                    val q = parseSelectStmt (st, d + 1)
                    val () = expectRParen st
                  in
                    EExists {negated = true, query = q}
                  end)
               else
                 EUnary (OpNot, parseExprPrec (st, d + 1, precNot)))
            else if u = "EXISTS" then
              (advance st;
               expectLParen st;
               let
                 val q = parseSelectStmt (st, d + 1)
                 val () = expectRParen st
               in
                 EExists {negated = false, query = q}
               end)
            else if u = "CAST" then
              (advance st;
               expectLParen st;
               let
                 val inner = parseExpr (st, d + 1)
                 val () = expectKw (st, "AS")
                 val ty = parseTypeName st
                 val () = if ty = "" then errorHere (st, "expected type name in CAST") else ()
                 val () = expectRParen st
               in
                 ECast (inner, ty)
               end)
            else if u = "CASE" then
              (advance st;
               let
                 val operand =
                   if isKw (st, "WHEN") then NONE
                   else SOME (parseExpr (st, d + 1))
                 fun loopWhens acc =
                   if eatKw (st, "WHEN") then
                     let
                       val w = parseExpr (st, d + 1)
                       val () = expectKw (st, "THEN")
                       val t = parseExpr (st, d + 1)
                     in
                       loopWhens ((w, t) :: acc)
                     end
                   else List.rev acc
                 val whens = loopWhens []
                 val () = if List.null whens then errorHere (st, "expected WHEN in CASE expression") else ()
                 val elseExpr = if eatKw (st, "ELSE") then SOME (parseExpr (st, d + 1)) else NONE
                 val () = expectKw (st, "END")
               in
                 ECase {operand = operand, whens = whens, elseExpr = elseExpr}
               end)
            else if u = "RAISE" andalso peekAt (st, 1) = L.TokLParen then
              (advance st; expectLParen st;
               if eatKw (st, "IGNORE") then
                 (expectRParen st; ERaise {action = NONE, message = NONE})
               else
                 let
                   val act =
                     if eatKw (st, "ROLLBACK") then OnRollback
                     else if eatKw (st, "ABORT") then OnAbort
                     else if eatKw (st, "FAIL") then OnFail
                     else errorHere (st, "expected IGNORE, ROLLBACK, ABORT, or FAIL in RAISE")
                   val () = expectComma st
                   val msg =
                     case peek st of
                       L.TokString m => (advance st; m)
                     | _ => errorHere (st, "expected string error message in RAISE")
                   val () = expectRParen st
                 in
                   ERaise {action = SOME act, message = SOME msg}
                 end)
            else if peekAt (st, 1) = L.TokLParen andalso u <> "SELECT" andalso u <> "VALUES" andalso u <> "WITH" then
              (advance st; parseIdentOrCall (st, d, s))
            else if canBeIdent s then
              (advance st; parseIdentOrCall (st, d, s))
            else
              errorAt (tok, "unexpected keyword " ^ s ^ " in expression")
          end
      | _ => errorAt (tok, "expected expression")
    end

  and parseIdentOrCall (st : parser_state, d : int, name : string) : expr =
    if eatLParen st then
      let
        val (distinct, args, star) =
          case peek st of
            L.TokRParen => (advance st; (false, [], false))
          | L.TokStar => (advance st; expectRParen st; (false, [], true))
          | _ =>
              let
                val dist =
                  if eatKw (st, "DISTINCT") then true
                  else (ignore (eatKw (st, "ALL")); false)
                val items = parseCommaList (st, fn s => parseExpr (s, d + 1))
                val () = expectRParen st
              in
                (dist, items, false)
              end
        val filter =
          if eatKw (st, "FILTER") then
            (expectLParen st; expectKw (st, "WHERE");
             let
               val f = parseExpr (st, d + 1)
               val () = expectRParen st
             in
               SOME f
             end)
          else NONE
        val over =
          if eatKw (st, "OVER") then SOME (parseWindowSpec (st, d + 1))
          else NONE
      in
        ECall {name = name, distinct = distinct, args = args, star = star, filter = filter, over = over}
      end
    else if eatDot st then
      let val second = parseDotIdent st
      in
        if eatDot st then
          let val third = parseDotIdent st
          in EColumn {schema = SOME name, table = SOME second, column = third}
          end
        else
          EColumn {schema = NONE, table = SOME name, column = second}
      end
    else
      EColumn {schema = NONE, table = NONE, column = name}

  and parseInRhs (st : parser_state, d : int, lhs : expr, negated : bool) : expr =
    if eatLParen st then
      if eatRParen st then
        EInList {value = lhs, negated = negated, items = []}
      else if isSelectStart st then
        let
          val q = parseSelectStmt (st, d + 1)
          val () = expectRParen st
        in
          EInSelect {value = lhs, negated = negated, query = q}
        end
      else
        let
          val items = parseCommaList (st, fn s => parseExpr (s, d + 1))
          val () = expectRParen st
        in
          EInList {value = lhs, negated = negated, items = items}
        end
    else
      let
        val (schema, table) = parseSchemaAndName st
        val args =
          if eatLParen st then SOME (parseExprListOrEmpty (st, d + 1))
          else NONE
      in
        EInTable {value = lhs, negated = negated, schema = schema, table = table, args = args}
      end

  and parseBetweenRhs (st : parser_state, d : int, lhs : expr, negated : bool) : expr =
    let
      val low = parseExprPrec (st, d + 1, precAnd + 1)
      val () = expectKw (st, "AND")
      val high = parseExprPrec (st, d + 1, precCmp + 1)
    in
      EBetween {value = lhs, negated = negated, low = low, high = high}
    end

  and parseLikeRhs (st : parser_state, d : int, lhs : expr, negated : bool, isGlob : bool) : expr =
    let
      val pat = parseExprPrec (st, d + 1, precCmp + 1)
      val esc =
        if not isGlob andalso eatKw (st, "ESCAPE") then
          SOME (parseExprPrec (st, d + 1, precCmp + 1))
        else NONE
    in
      ELike {value = lhs, negated = negated, pattern = pat, escape = esc, isGlob = isGlob}
    end

  and parseMatchRhs (st : parser_state, d : int, lhs : expr, negated : bool, opName : string) : expr =
    let val pat = parseExprPrec (st, d + 1, precCmp + 1)
    in EMatch {value = lhs, negated = negated, pattern = pat, matchOp = opName}
    end

  and parseExprPrec (st : parser_state, d : int, minPrec : int) : expr =
    let
      val () = checkDepth (st, d)
      val lhs0 = parseExprPrefix (st, d)
      fun binStep (dCur, lhs, prec, opKind) =
        (checkDepth (st, dCur + 1);
         advance st;
         let val rhs = parseExprPrec (st, dCur + 1, prec + 1)
         in loop (dCur + 1, EBinary (opKind, lhs, rhs))
         end)
      and loop (dCur, lhs) =
        case peek st of
          L.TokConcat => if precConcat >= minPrec then binStep (dCur, lhs, precConcat, OpConcat) else lhs
        | L.TokArrow => if precConcat >= minPrec then binStep (dCur, lhs, precConcat, OpJsonExtract) else lhs
        | L.TokArrow2 => if precConcat >= minPrec then binStep (dCur, lhs, precConcat, OpJsonExtractText) else lhs
        | L.TokStar => if precMul >= minPrec then binStep (dCur, lhs, precMul, OpMul) else lhs
        | L.TokSlash => if precMul >= minPrec then binStep (dCur, lhs, precMul, OpDiv) else lhs
        | L.TokPercent => if precMul >= minPrec then binStep (dCur, lhs, precMul, OpMod) else lhs
        | L.TokPlus => if precAdd >= minPrec then binStep (dCur, lhs, precAdd, OpAdd) else lhs
        | L.TokMinus => if precAdd >= minPrec then binStep (dCur, lhs, precAdd, OpSub) else lhs
        | L.TokLShift => if precBit >= minPrec then binStep (dCur, lhs, precBit, OpShl) else lhs
        | L.TokRShift => if precBit >= minPrec then binStep (dCur, lhs, precBit, OpShr) else lhs
        | L.TokAmp => if precBit >= minPrec then binStep (dCur, lhs, precBit, OpBitAnd) else lhs
        | L.TokPipe => if precBit >= minPrec then binStep (dCur, lhs, precBit, OpBitOr) else lhs
        | L.TokLt => if precRel >= minPrec then binStep (dCur, lhs, precRel, OpLt) else lhs
        | L.TokLe => if precRel >= minPrec then binStep (dCur, lhs, precRel, OpLe) else lhs
        | L.TokGt => if precRel >= minPrec then binStep (dCur, lhs, precRel, OpGt) else lhs
        | L.TokGe => if precRel >= minPrec then binStep (dCur, lhs, precRel, OpGe) else lhs
        | L.TokEq => if precCmp >= minPrec then binStep (dCur, lhs, precCmp, OpEq) else lhs
        | L.TokNe => if precCmp >= minPrec then binStep (dCur, lhs, precCmp, OpNe) else lhs
        | L.TokIdent s =>
            let val u = Ascii.toUpper s
            in
              if u = "OR" andalso precOr >= minPrec then
                binStep (dCur, lhs, precOr, OpOr)
              else if u = "AND" andalso precAnd >= minPrec then
                binStep (dCur, lhs, precAnd, OpAnd)
              else if u = "COLLATE" andalso precCollate >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st;
                 loop (dCur + 1, ECollate (lhs, parseIdent st)))
              else if u = "ISNULL" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st;
                 loop (dCur + 1, EIsNull {value = lhs, negated = false}))
              else if u = "NOTNULL" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st;
                 loop (dCur + 1, EIsNull {value = lhs, negated = true}))
              else if u = "IS" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st;
                 if eatKw (st, "NOT") then
                   if eatKw (st, "DISTINCT") then
                     (expectKw (st, "FROM");
                      let val rhs = parseExprPrec (st, dCur + 1, precCmp + 1)
                      in loop (dCur + 1, EBinary (OpIs, lhs, rhs))
                      end)
                   else
                     let val rhs = parseExprPrec (st, dCur + 1, precCmp + 1)
                     in
                       case rhs of
                         ELiteral SqliteValue.Null =>
                           loop (dCur + 1, EIsNull {value = lhs, negated = true})
                       | _ => loop (dCur + 1, EBinary (OpIsNot, lhs, rhs))
                     end
                 else if eatKw (st, "DISTINCT") then
                   (expectKw (st, "FROM");
                    let val rhs = parseExprPrec (st, dCur + 1, precCmp + 1)
                    in loop (dCur + 1, EBinary (OpIsNot, lhs, rhs))
                    end)
                 else
                   let val rhs = parseExprPrec (st, dCur + 1, precCmp + 1)
                   in
                     case rhs of
                       ELiteral SqliteValue.Null =>
                         loop (dCur + 1, EIsNull {value = lhs, negated = false})
                     | _ => loop (dCur + 1, EBinary (OpIs, lhs, rhs))
                   end)
              else if u = "IN" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseInRhs (st, dCur, lhs, false)))
              else if u = "BETWEEN" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseBetweenRhs (st, dCur, lhs, false)))
              else if u = "LIKE" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseLikeRhs (st, dCur, lhs, false, false)))
              else if u = "GLOB" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseLikeRhs (st, dCur, lhs, false, true)))
              else if u = "MATCH" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseMatchRhs (st, dCur, lhs, false, "MATCH")))
              else if u = "REGEXP" andalso precCmp >= minPrec then
                (checkDepth (st, dCur + 1);
                 advance st; loop (dCur + 1, parseMatchRhs (st, dCur, lhs, false, "REGEXP")))
              else if u = "NOT" andalso precCmp >= minPrec then
                if isKwAt (st, 1, "NULL") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, EIsNull {value = lhs, negated = true}))
                else if isKwAt (st, 1, "IN") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseInRhs (st, dCur, lhs, true)))
                else if isKwAt (st, 1, "BETWEEN") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseBetweenRhs (st, dCur, lhs, true)))
                else if isKwAt (st, 1, "LIKE") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseLikeRhs (st, dCur, lhs, true, false)))
                else if isKwAt (st, 1, "GLOB") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseLikeRhs (st, dCur, lhs, true, true)))
                else if isKwAt (st, 1, "MATCH") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseMatchRhs (st, dCur, lhs, true, "MATCH")))
                else if isKwAt (st, 1, "REGEXP") then
                  (checkDepth (st, dCur + 1);
                   advance st; advance st; loop (dCur + 1, parseMatchRhs (st, dCur, lhs, true, "REGEXP")))
                else lhs
              else lhs
            end
        | _ => lhs
    in
      loop (d, lhs0)
    end

  and parseResultColumn (st : parser_state, d : int) : result_column =
    case peek st of
      L.TokStar => (advance st; ResAll)
    | L.TokIdent s =>
        if peekAt (st, 1) = L.TokDot andalso peekAt (st, 2) = L.TokStar andalso canBeIdent s then
          (advance st; advance st; advance st; ResTableAll s)
        else
          parseResultExpr (st, d)
    | L.TokQuotedIdent s =>
        if peekAt (st, 1) = L.TokDot andalso peekAt (st, 2) = L.TokStar then
          (advance st; advance st; advance st; ResTableAll s)
        else
          parseResultExpr (st, d)
    | _ => parseResultExpr (st, d)

  and parseResultExpr (st : parser_state, d : int) : result_column =
    let
      val e = parseExpr (st, d + 1)
      val alias =
        if eatKw (st, "AS") then SOME (parseAliasIdent st)
        else parseImplicitAliasOpt (st, selectAliasStopKws)
    in
      ResExpr (e, alias)
    end

  and isJoinStart (st : parser_state) : bool =
    isKw (st, "JOIN") orelse isKw (st, "NATURAL") orelse isKw (st, "INNER")
    orelse isKw (st, "LEFT") orelse isKw (st, "RIGHT") orelse isKw (st, "FULL")
    orelse isKw (st, "CROSS")

  and parseTableFactor (st : parser_state, d : int) : table_ref =
    let val () = checkDepth (st, d)
    in
      if eatLParen st then
        if isSelectStart st then
          let
            val q = parseSelectStmt (st, d + 1)
            val () = expectRParen st
            val alias =
              if eatKw (st, "AS") then SOME (parseAliasIdent st)
              else parseImplicitAliasOpt (st, fromAliasStopKws)
          in
            FromSubquery {query = q, alias = alias}
          end
        else
          let
            val inner = parseTableRef (st, d + 1)
            val () = expectRParen st
          in
            inner
          end
      else
        let
          val (schema, name) = parseSchemaAndName st
          val args =
            if eatLParen st then SOME (parseExprListOrEmpty (st, d + 1))
            else NONE
          val alias =
            if eatKw (st, "AS") then SOME (parseAliasIdent st)
            else parseImplicitAliasOpt (st, fromAliasStopKws)
          val (indexedBy, notIndexed) =
            if eatKw (st, "INDEXED") then
              (expectKw (st, "BY"); (SOME (parseIdent st), false))
            else if isKw (st, "NOT") andalso isKwAt (st, 1, "INDEXED") then
              (advance st; advance st; (NONE, true))
            else (NONE, false)
        in
          FromTable
            {schema = schema,
             name = name,
             args = args,
             alias = alias,
             indexedBy = indexedBy,
             notIndexed = notIndexed}
        end
    end

  and parseTableRef (st : parser_state, d : int) : table_ref =
    let
      val first = parseTableFactor (st, d)
      fun loop left =
        if eatComma st then
          let val right = parseTableFactor (st, d)
          in
            loop (FromJoin
              {left = left, kind = JoinCross, natural = false,
               right = right, on = NONE, using = NONE})
          end
        else if isJoinStart st then
          let
            val natural = eatKw (st, "NATURAL")
            val kind =
              if eatKw (st, "INNER") then (expectKw (st, "JOIN"); JoinInner)
              else if eatKw (st, "CROSS") then (expectKw (st, "JOIN"); JoinCross)
              else if eatKw (st, "LEFT") then
                (ignore (eatKw (st, "OUTER")); expectKw (st, "JOIN"); JoinLeft)
              else if eatKw (st, "RIGHT") then
                (ignore (eatKw (st, "OUTER")); expectKw (st, "JOIN"); JoinRight)
              else if eatKw (st, "FULL") then
                (ignore (eatKw (st, "OUTER")); expectKw (st, "JOIN"); JoinFull)
              else (expectKw (st, "JOIN"); JoinInner)
            val right = parseTableFactor (st, d)
            val (onOpt, usingOpt) =
              if eatKw (st, "ON") then (SOME (parseExpr (st, d + 1)), NONE)
              else if eatKw (st, "USING") then
                (expectLParen st;
                 let val cols = parseIdentList st
                 in expectRParen st; (NONE, SOME cols)
                 end)
              else (NONE, NONE)
          in
            loop (FromJoin
              {left = left, kind = kind, natural = natural,
               right = right, on = onOpt, using = usingOpt})
          end
        else left
    in
      loop first
    end

  and parseSelectCore (st : parser_state, d : int) : select_core =
    let val () = checkDepth (st, d)
    in
      if eatKw (st, "VALUES") then
        let
          fun parseRow s =
            (expectLParen s;
             let val es = parseCommaList (s, fn s2 => parseExpr (s2, d + 1))
             in expectRParen s; es
             end)
          val rows = parseCommaList (st, parseRow)
        in
          ValuesCore rows
        end
      else
        let
          val () = expectKw (st, "SELECT")
          val distinct =
            if eatKw (st, "DISTINCT") then true
            else (ignore (eatKw (st, "ALL")); false)
          val columns = parseCommaList (st, fn s => parseResultColumn (s, d))
          val from =
            if eatKw (st, "FROM") then SOME (parseTableRef (st, d))
            else NONE
          val whereExpr =
            if eatKw (st, "WHERE") then SOME (parseExpr (st, d + 1))
            else NONE
          val groupBy =
            if eatKw (st, "GROUP") then
              (expectKw (st, "BY");
               parseCommaList (st, fn s => parseExpr (s, d + 1)))
            else []
          val having =
            if eatKw (st, "HAVING") then SOME (parseExpr (st, d + 1))
            else NONE
          val windows =
            if eatKw (st, "WINDOW") then
              parseCommaList (st, fn s =>
                let
                  val wname = parseIdent s
                  val () = expectKw (s, "AS")
                  val wspec = parseWindowSpec (s, d + 1)
                in
                  (wname, wspec)
                end)
            else []
        in
          SelectCore
            {distinct = distinct,
             columns = columns,
             from = from,
             whereExpr = whereExpr,
             groupBy = groupBy,
             having = having,
             windows = windows}
        end
    end

  and parseWithClause (st : parser_state, d : int) : bool * cte list =
    let val () = checkDepth (st, d)
    in
      if not (eatKw (st, "WITH")) then (false, [])
      else
        let
          val recursive = eatKw (st, "RECURSIVE")
          fun parseCte s =
            let
              val name = parseIdent s
              val cols =
                if eatLParen s then
                  let val cs = parseIdentList s
                  in expectRParen s; SOME cs
                  end
                else NONE
              val () = expectKw (s, "AS")
              val mat =
                if eatKw (s, "NOT") then
                  (expectKw (s, "MATERIALIZED"); SOME false)
                else if eatKw (s, "MATERIALIZED") then SOME true
                else NONE
              val () = expectLParen s
              val query = parseSelectStmt (s, d + 1)
              val () = expectRParen s
            in
              Cte {name = name, columns = cols, materialized = mat, query = query}
            end
          val ctes = parseCommaList (st, parseCte)
        in
          (recursive, ctes)
        end
    end

  and parseOrderByOpt (st : parser_state, d : int) : order_term list =
    if eatKw (st, "ORDER") then
      (expectKw (st, "BY");
       parseCommaList (st, fn s => parseOrderTerm (s, d + 1)))
    else []

  and parseLimitOpt (st : parser_state, d : int) : {count : expr, offset : expr option} option =
    if eatKw (st, "LIMIT") then
      let val e1 = parseExpr (st, d + 1)
      in
        if eatKw (st, "OFFSET") then
          SOME {count = e1, offset = SOME (parseExpr (st, d + 1))}
        else if eatComma st then
          SOME {count = parseExpr (st, d + 1), offset = SOME e1}
        else
          SOME {count = e1, offset = NONE}
      end
    else NONE

  and parseSelectBody (st : parser_state, d : int, recursive : bool, ctes : cte list) : select_stmt =
    let
      val head = parseSelectCore (st, d)
      fun loopCompounds acc =
        if eatKw (st, "UNION") then
          let
            val opKind = if eatKw (st, "ALL") then UnionAll else Union
            val core = parseSelectCore (st, d)
          in
            loopCompounds ((opKind, core) :: acc)
          end
        else if eatKw (st, "INTERSECT") then
          let val core = parseSelectCore (st, d)
          in loopCompounds ((Intersect, core) :: acc)
          end
        else if eatKw (st, "EXCEPT") then
          let val core = parseSelectCore (st, d)
          in loopCompounds ((Except, core) :: acc)
          end
        else List.rev acc
      val compounds = loopCompounds []
      val orderBy = parseOrderByOpt (st, d)
      val limit = parseLimitOpt (st, d)
    in
      SelectStmt
        {recursive = recursive,
         ctes = ctes,
         head = head,
         compounds = compounds,
         orderBy = orderBy,
         limit = limit}
    end

  and parseSelectStmt (st : parser_state, d : int) : select_stmt =
    let val (recursive, ctes) = parseWithClause (st, d)
    in parseSelectBody (st, d, recursive, ctes)
    end

  fun parseReturningOpt (st : parser_state) : result_column list =
    if eatKw (st, "RETURNING") then
      parseCommaList (st, fn s => parseResultColumn (s, 0))
    else []

  fun parseSetClauses (st : parser_state) : (string list * expr) list =
    let
      fun parseOne s =
        let
          val cols =
            if eatLParen s then
              let val cs = parseIdentList s
              in expectRParen s; cs
              end
            else [parseIdent s]
          val () = if eatEq s then () else errorHere (s, "expected '=' in SET clause")
          val rhs = parseExpr (s, 1)
        in
          (cols, rhs)
        end
    in
      parseCommaList (st, parseOne)
    end

  fun parseUpserts (st : parser_state) : upsert_clause list =
    let
      fun loop acc =
        if isKw (st, "ON") andalso isKwAt (st, 1, "CONFLICT") then
          (advance st; advance st;
           let
             val (targetCols, targetWhere) =
               if eatLParen st then
                 let
                   val cols = parseCommaList (st, fn s => parseOrderTerm (s, 0))
                   val () = expectRParen st
                   val tw = if eatKw (st, "WHERE") then SOME (parseExpr (st, 1)) else NONE
                 in
                   (SOME cols, tw)
                 end
               else (NONE, NONE)
             val () = expectKw (st, "DO")
             val doUpdate =
               if eatKw (st, "NOTHING") then NONE
               else
                 (expectKw (st, "UPDATE");
                  expectKw (st, "SET");
                  let
                    val sets = parseSetClauses st
                    val w = if eatKw (st, "WHERE") then SOME (parseExpr (st, 1)) else NONE
                  in
                    SOME {sets = sets, whereExpr = w}
                  end)
             val u = Upsert {targetCols = targetCols, targetWhere = targetWhere, doUpdate = doUpdate}
           in
             loop (u :: acc)
           end)
        else List.rev acc
    in
      loop []
    end

  fun parseInsert (st : parser_state, recursive : bool, ctes : cte list, forcedConflict : conflict_action option) : stmt =
    let
      val conflict =
        case forcedConflict of
          SOME c => SOME c
        | NONE => if eatKw (st, "OR") then SOME (parseConflictAction st) else NONE
      val () = expectKw (st, "INTO")
      val (schema, table) = parseSchemaAndName st
      val alias = if eatKw (st, "AS") then SOME (parseAliasIdent st) else NONE
      val columns =
        if eatLParen st then
          let val cs = parseIdentList st
          in expectRParen st; SOME cs
          end
        else NONE
      val source =
        if eatKw (st, "DEFAULT") then
          (expectKw (st, "VALUES"); NONE)
        else
          SOME (parseSelectStmt (st, 0))
      val upserts = parseUpserts st
      val returning = parseReturningOpt st
    in
      SInsert
        {recursive = recursive,
         ctes = ctes,
         conflict = conflict,
         schema = schema,
         table = table,
         alias = alias,
         columns = columns,
         source = source,
         upserts = upserts,
         returning = returning}
    end

  fun parseUpdate (st : parser_state, recursive : bool, ctes : cte list) : stmt =
    let
      val () = expectKw (st, "UPDATE")
      val conflict = if eatKw (st, "OR") then SOME (parseConflictAction st) else NONE
      val (schema, table) = parseSchemaAndName st
      val alias =
        if eatKw (st, "AS") then SOME (parseAliasIdent st)
        else parseImplicitAliasOpt (st, fromAliasStopKws)
      val () = expectKw (st, "SET")
      val sets = parseSetClauses st
      val from = if eatKw (st, "FROM") then SOME (parseTableRef (st, 0)) else NONE
      val whereExpr = if eatKw (st, "WHERE") then SOME (parseExpr (st, 1)) else NONE
      val returning = parseReturningOpt st
      val orderBy = parseOrderByOpt (st, 0)
      val limit = parseLimitOpt (st, 0)
    in
      SUpdate
        {recursive = recursive,
         ctes = ctes,
         conflict = conflict,
         schema = schema,
         table = table,
         alias = alias,
         sets = sets,
         from = from,
         whereExpr = whereExpr,
         returning = returning,
         orderBy = orderBy,
         limit = limit}
    end

  fun parseDelete (st : parser_state, recursive : bool, ctes : cte list) : stmt =
    let
      val () = expectKw (st, "DELETE")
      val () = expectKw (st, "FROM")
      val (schema, table) = parseSchemaAndName st
      val alias =
        if eatKw (st, "AS") then SOME (parseAliasIdent st)
        else parseImplicitAliasOpt (st, fromAliasStopKws)
      val whereExpr = if eatKw (st, "WHERE") then SOME (parseExpr (st, 1)) else NONE
      val returning = parseReturningOpt st
      val orderBy = parseOrderByOpt (st, 0)
      val limit = parseLimitOpt (st, 0)
    in
      SDelete
        {recursive = recursive,
         ctes = ctes,
         schema = schema,
         table = table,
         alias = alias,
         whereExpr = whereExpr,
         returning = returning,
         orderBy = orderBy,
         limit = limit}
    end

  fun parseFkAction (st : parser_state) : fk_action =
    if eatKw (st, "SET") then
      if eatKw (st, "NULL") then FkSetNull
      else if eatKw (st, "DEFAULT") then FkSetDefault
      else errorHere (st, "expected NULL or DEFAULT after SET")
    else if eatKw (st, "CASCADE") then FkCascade
    else if eatKw (st, "RESTRICT") then FkRestrict
    else if eatKw (st, "NO") then (expectKw (st, "ACTION"); FkNoAction)
    else errorHere (st, "expected foreign key action")

  fun parseFkClause (st : parser_state) : fk_clause =
    let
      val () = expectKw (st, "REFERENCES")
      val table = parseIdent st
      val columns =
        if eatLParen st then
          let val cs = parseIdentList st
          in expectRParen st; cs
          end
        else []
      fun loopAttrs (onDel, onUpd, defb, initDef) =
        if eatKw (st, "ON") then
          if eatKw (st, "DELETE") then
            loopAttrs (parseFkAction st, onUpd, defb, initDef)
          else if eatKw (st, "UPDATE") then
            loopAttrs (onDel, parseFkAction st, defb, initDef)
          else errorHere (st, "expected DELETE or UPDATE after ON")
        else if eatKw (st, "MATCH") then
          (ignore (parseIdent st); loopAttrs (onDel, onUpd, defb, initDef))
        else if eatKw (st, "NOT") then
          if eatKw (st, "DEFERRABLE") then
            let
              val idf =
                if eatKw (st, "INITIALLY") then
                  if eatKw (st, "DEFERRED") then true
                  else if eatKw (st, "IMMEDIATE") then false
                  else errorHere (st, "expected DEFERRED or IMMEDIATE")
                else initDef
            in
              loopAttrs (onDel, onUpd, false, idf)
            end
          else errorHere (st, "expected DEFERRABLE after NOT")
        else if eatKw (st, "DEFERRABLE") then
          let
            val idf =
              if eatKw (st, "INITIALLY") then
                if eatKw (st, "DEFERRED") then true
                else if eatKw (st, "IMMEDIATE") then false
                else errorHere (st, "expected DEFERRED or IMMEDIATE")
              else initDef
          in
            loopAttrs (onDel, onUpd, true, idf)
          end
        else
          FkClause
            {table = table,
             columns = columns,
             onDelete = onDel,
             onUpdate = onUpd,
             deferrable = defb,
             initiallyDeferred = initDef}
    in
      loopAttrs (FkNoAction, FkNoAction, false, false)
    end

  fun parseDefaultExpr (st : parser_state) : expr =
    if eatLParen st then
      let val e = parseExpr (st, 1)
      in expectRParen st; e
      end
    else
      let val tok = curTok st
      in
        case #kind tok of
          L.TokInt s => (advance st; ELiteral (parseIntLexeme (tok, s)))
        | L.TokReal s => (advance st; ELiteral (parseRealLexeme (tok, s)))
        | L.TokString s => (advance st; ELiteral (SqliteValue.Text s))
        | L.TokBlob v => (advance st; ELiteral (SqliteValue.Blob v))
        | L.TokMinus =>
            (advance st;
             case curTok st of
               numTok as {kind = L.TokInt s, ...} =>
                 (advance st;
                  if isHexIntLexeme s then
                    let val i = parseHexInt64 (numTok, s)
                    in
                      if i < (0 : Int64.int) then
                        errorAt (numTok, "hexadecimal integer literal too big")
                      else ELiteral (SqliteValue.Int (Int64.~ i))
                    end
                  else if isNegInt64Min s then ELiteral (SqliteValue.Int minInt64)
                  else
                    case parseIntLexeme (numTok, s) of
                      SqliteValue.Int i =>
                        if i >= (0 : Int64.int) then ELiteral (SqliteValue.Int (Int64.~ i))
                        else EUnary (OpNeg, ELiteral (SqliteValue.Int i))
                    | other => EUnary (OpNeg, ELiteral other))
             | numTok as {kind = L.TokReal s, ...} =>
                 (advance st; ELiteral (SqliteValue.negate (parseRealLexeme (numTok, s))))
             | _ => errorHere (st, "expected number after '-' in DEFAULT"))
        | L.TokPlus =>
            (advance st;
             case curTok st of
               numTok as {kind = L.TokInt s, ...} =>
                 (advance st; EUnary (OpPos, ELiteral (parseIntLexeme (numTok, s))))
             | numTok as {kind = L.TokReal s, ...} =>
                 (advance st; EUnary (OpPos, ELiteral (parseRealLexeme (numTok, s))))
             | _ => errorHere (st, "expected number after '+' in DEFAULT"))
        | L.TokIdent s =>
            let val u = Ascii.toUpper s
            in
              if u = "NULL" then (advance st; ELiteral SqliteValue.Null)
              else if u = "TRUE" then (advance st; ELiteral (SqliteValue.Int (1 : Int64.int)))
              else if u = "FALSE" then (advance st; ELiteral (SqliteValue.Int (0 : Int64.int)))
              else if u = "CURRENT_TIME" orelse u = "CURRENT_DATE" orelse u = "CURRENT_TIMESTAMP" then
                (advance st;
                 ECall {name = u, distinct = false, args = [], star = false, filter = NONE, over = NONE})
              else errorHere (st, "invalid DEFAULT expression")
            end
        | _ => errorHere (st, "expected literal or parenthesized expression in DEFAULT")
      end

  fun isColConstraintStart (st : parser_state) : bool =
    case peek st of
      L.TokIdent s => StringSet.member (colConstraintStartKws, Ascii.toUpper s)
    | _ => false

  fun parseColDef (st : parser_state) : col_def =
    let
      val name = parseIdent st
      val typeName = parseTypeName st
      fun loopCons acc =
        if not (isColConstraintStart st) then List.rev acc
        else
          let
            val () = if eatKw (st, "CONSTRAINT") then ignore (parseIdent st) else ()
          in
            if eatKw (st, "PRIMARY") then
              (expectKw (st, "KEY");
               let
                 val ord = parseSortOrderOpt st
                 val conflict = parseOptionalOnConflict st
                 val autoInc = eatKw (st, "AUTOINCREMENT")
               in
                 loopCons (ColPrimaryKey {order = ord, conflict = conflict, autoIncrement = autoInc} :: acc)
               end)
            else if eatKw (st, "NOT") then
              (expectKw (st, "NULL");
               loopCons (ColNotNull (parseOptionalOnConflict st) :: acc))
            else if eatKw (st, "NULL") then
              loopCons acc
            else if eatKw (st, "UNIQUE") then
              loopCons (ColUnique (parseOptionalOnConflict st) :: acc)
            else if eatKw (st, "CHECK") then
              (expectLParen st;
               let val e = parseExpr (st, 1)
               in expectRParen st; loopCons (ColCheck e :: acc)
               end)
            else if eatKw (st, "DEFAULT") then
              loopCons (ColDefault (parseDefaultExpr st) :: acc)
            else if eatKw (st, "COLLATE") then
              loopCons (ColCollate (parseIdent st) :: acc)
            else if isKw (st, "REFERENCES") then
              loopCons (ColForeignKey (parseFkClause st) :: acc)
            else if eatKw (st, "GENERATED") then
              (expectKw (st, "ALWAYS"); expectKw (st, "AS"); expectLParen st;
               let
                 val e = parseExpr (st, 1)
                 val () = expectRParen st
                 val stored =
                   if eatKw (st, "STORED") then true
                   else (ignore (eatKw (st, "VIRTUAL")); false)
               in
                 loopCons (ColGenerated {expr = e, stored = stored} :: acc)
               end)
            else if eatKw (st, "AS") then
              (expectLParen st;
               let
                 val e = parseExpr (st, 1)
                 val () = expectRParen st
                 val stored =
                   if eatKw (st, "STORED") then true
                   else (ignore (eatKw (st, "VIRTUAL")); false)
               in
                 loopCons (ColGenerated {expr = e, stored = stored} :: acc)
               end)
            else errorHere (st, "invalid column constraint")
          end
      val constraints = loopCons []
    in
      ColDef {name = name, typeName = typeName, constraints = constraints}
    end

  fun isTableConstraintStart (st : parser_state) : bool =
    isKw (st, "CONSTRAINT") orelse isKw (st, "PRIMARY") orelse isKw (st, "UNIQUE")
    orelse isKw (st, "CHECK") orelse isKw (st, "FOREIGN")

  fun parseTableConstraint (st : parser_state) : table_constraint =
    let
      val () = if eatKw (st, "CONSTRAINT") then ignore (parseIdent st) else ()
    in
      if eatKw (st, "PRIMARY") then
        (expectKw (st, "KEY"); expectLParen st;
         let
           val cols = parseCommaList (st, fn s => parseOrderTerm (s, 0))
           val () = expectRParen st
           val conflict = parseOptionalOnConflict st
         in
           TblPrimaryKey {cols = cols, conflict = conflict}
         end)
      else if eatKw (st, "UNIQUE") then
        (expectLParen st;
         let
           val cols = parseCommaList (st, fn s => parseOrderTerm (s, 0))
           val () = expectRParen st
           val conflict = parseOptionalOnConflict st
         in
           TblUnique {cols = cols, conflict = conflict}
         end)
      else if eatKw (st, "CHECK") then
        (expectLParen st;
         let val e = parseExpr (st, 1)
         in expectRParen st; TblCheck e
         end)
      else if eatKw (st, "FOREIGN") then
        (expectKw (st, "KEY"); expectLParen st;
         let
           val cols = parseIdentList st
           val () = expectRParen st
           val fk = parseFkClause st
         in
           TblForeignKey {columns = cols, fkRef = fk}
         end)
      else errorHere (st, "expected table constraint")
    end

  fun parseIfNotExists (st : parser_state) : bool =
    if eatKw (st, "IF") then
      (expectKw (st, "NOT"); expectKw (st, "EXISTS"); true)
    else false

  fun parseIfExists (st : parser_state) : bool =
    if eatKw (st, "IF") then (expectKw (st, "EXISTS"); true) else false

  fun tokStartOff (t : L.token) : int =
    IntInf.toInt (#byteOffset (#startPos (#span t)))

  fun tokEndOff (t : L.token) : int =
    IntInf.toInt (#byteOffset (#endPos (#span t)))

  fun parseVtabArgs (st : parser_state) : string list =
    if not (eatLParen st) then []
    else if eatRParen st then []
    else
      let
        val src = #src st
        fun loop (argStartTokOpt : L.token option, parenDepth : int, prevEnd : int, acc : string list) =
          let val tok = curTok st
          in
            case #kind tok of
              L.TokEof => errorAt (tok, "unterminated virtual table argument list")
            | L.TokLParen =>
                let val startTok = case argStartTokOpt of SOME t => t | NONE => tok
                in advance st; loop (SOME startTok, parenDepth + 1, tokEndOff tok, acc)
                end
            | L.TokRParen =>
                if parenDepth = 0 then
                  let
                    val argStr =
                      case argStartTokOpt of
                        NONE => ""
                      | SOME startTok =>
                          let val sOff = tokStartOff startTok
                          in Ascii.trim (String.substring (src, sOff, prevEnd - sOff))
                          end
                    val nextAcc = if argStr = "" then acc else argStr :: acc
                  in
                    advance st;
                    List.rev nextAcc
                  end
                else
                  let val startTok = case argStartTokOpt of SOME t => t | NONE => tok
                  in advance st; loop (SOME startTok, parenDepth - 1, tokEndOff tok, acc)
                  end
            | L.TokComma =>
                if parenDepth = 0 then
                  let
                    val argStr =
                      case argStartTokOpt of
                        NONE => ""
                      | SOME startTok =>
                          let val sOff = tokStartOff startTok
                          in Ascii.trim (String.substring (src, sOff, prevEnd - sOff))
                          end
                    val () = if argStr = "" then errorAt (tok, "empty virtual table argument") else ()
                  in
                    advance st;
                    loop (NONE, 0, tokEndOff tok, argStr :: acc)
                  end
                else
                  let val startTok = case argStartTokOpt of SOME t => t | NONE => tok
                  in advance st; loop (SOME startTok, parenDepth, tokEndOff tok, acc)
                  end
            | _ =>
                let val startTok = case argStartTokOpt of SOME t => t | NONE => tok
                in advance st; loop (SOME startTok, parenDepth, tokEndOff tok, acc)
                end
          end
      in
        loop (NONE, 0, tokStartOff (curTok st), [])
      end

  fun parseCreate (st : parser_state) : stmt =
    let
      val () = expectKw (st, "CREATE")
      val temp = eatKw (st, "TEMP") orelse eatKw (st, "TEMPORARY")
    in
      if eatKw (st, "TABLE") then
        let
          val ifNotExists = parseIfNotExists st
          val (schema, name) = parseSchemaAndName st
        in
          if eatKw (st, "AS") then
            SCreateTable
              {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
               columns = [], constraints = [], withoutRowid = false, strict = false,
               asSelect = SOME (parseSelectStmt (st, 0))}
          else
            let
              val () = expectLParen st
              fun loopDefs (cols, cons) =
                if isTableConstraintStart st then
                  let val c = parseTableConstraint st
                  in
                    if eatComma st then loopDefs (cols, c :: cons)
                    else (List.rev cols, List.rev (c :: cons))
                  end
                else
                  let val col = parseColDef st
                  in
                    if eatComma st then loopDefs (col :: cols, cons)
                    else (List.rev (col :: cols), List.rev cons)
                  end
              val (columns, constraints) = loopDefs ([], [])
              val () = expectRParen st
              fun parseOneOption (wr, str) =
                if eatKw (st, "WITHOUT") then
                  (expectKw (st, "ROWID"); (true, str))
                else if eatKw (st, "STRICT") then
                  (wr, true)
                else
                  errorHere (st, "expected WITHOUT ROWID or STRICT table option")
              fun loopOptions (wr, str) =
                if isKw (st, "WITHOUT") orelse isKw (st, "STRICT") then
                  let
                    val (wr1, str1) = parseOneOption (wr, str)
                    fun loopMore (w, s) =
                      let val (w', s') = parseOneOption (w, s)
                      in if eatComma st then loopMore (w', s') else (w', s')
                      end
                  in
                    if eatComma st then loopMore (wr1, str1) else (wr1, str1)
                  end
                else (wr, str)
              val (withoutRowid, strict) = loopOptions (false, false)
            in
              SCreateTable
                {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
                 columns = columns, constraints = constraints,
                 withoutRowid = withoutRowid, strict = strict, asSelect = NONE}
            end
        end
      else if eatKw (st, "INDEX") orelse (isKw (st, "UNIQUE") andalso isKwAt (st, 1, "INDEX")) then
        let
          val () = if temp then errorHere (st, "INDEX cannot be TEMPORARY") else ()
          val unique = eatKw (st, "UNIQUE")
          val () = if unique then expectKw (st, "INDEX") else ()
          val ifNotExists = parseIfNotExists st
          val (schema, name) = parseSchemaAndName st
          val () = expectKw (st, "ON")
          val table = parseIdent st
          val () = expectLParen st
          val columns = parseCommaList (st, fn s => parseOrderTerm (s, 0))
          val () = expectRParen st
          val whereExpr = if eatKw (st, "WHERE") then SOME (parseExpr (st, 1)) else NONE
        in
          SCreateIndex
            {unique = unique, ifNotExists = ifNotExists, schema = schema,
             name = name, table = table, columns = columns, whereExpr = whereExpr}
        end
      else if eatKw (st, "VIEW") then
        let
          val ifNotExists = parseIfNotExists st
          val (schema, name) = parseSchemaAndName st
          val columns =
            if eatLParen st then
              let val cs = parseIdentList st
              in expectRParen st; SOME cs
              end
            else NONE
          val () = expectKw (st, "AS")
          val query = parseSelectStmt (st, 0)
        in
          SCreateView
            {temp = temp, ifNotExists = ifNotExists, schema = schema,
             name = name, columns = columns, query = query}
        end
      else if eatKw (st, "TRIGGER") then
        let
          val ifNotExists = parseIfNotExists st
          val (schema, name) = parseSchemaAndName st
          val timing =
            if eatKw (st, "BEFORE") then Before
            else if eatKw (st, "AFTER") then After
            else if eatKw (st, "INSTEAD") then (expectKw (st, "OF"); InsteadOf)
            else Before
          val event =
            if eatKw (st, "INSERT") then TrigInsert
            else if eatKw (st, "DELETE") then TrigDelete
            else if eatKw (st, "UPDATE") then
              if eatKw (st, "OF") then TrigUpdate (SOME (parseIdentList st))
              else TrigUpdate NONE
            else errorHere (st, "expected INSERT, DELETE, or UPDATE in trigger")
          val () = expectKw (st, "ON")
          val table = parseIdent st
          val () =
            if eatKw (st, "FOR") then (expectKw (st, "EACH"); expectKw (st, "ROW"))
            else ()
          val whenExpr = if eatKw (st, "WHEN") then SOME (parseExpr (st, 1)) else NONE
          val () = expectKw (st, "BEGIN")
          fun loopBody acc =
            if eatKw (st, "END") then
              if List.null acc then errorHere (st, "empty trigger body")
              else List.rev acc
            else
              let
                val s = parseTriggerStmt st
                val () = if eatSemi st then () else errorHere (st, "expected ';' after trigger body statement")
              in
                loopBody (s :: acc)
              end
          val body = loopBody []
        in
          SCreateTrigger
            {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
             timing = timing, event = event, table = table, whenExpr = whenExpr, body = body}
        end
      else if eatKw (st, "VIRTUAL") then
        let
          val () = if temp then errorHere (st, "VIRTUAL TABLE cannot be TEMPORARY") else ()
          val () = expectKw (st, "TABLE")
          val ifNotExists = parseIfNotExists st
          val (schema, name) = parseSchemaAndName st
          val () = expectKw (st, "USING")
          val moduleName = parseIdent st
          val moduleArgs = parseVtabArgs st
        in
          SCreateVirtualTable
            {ifNotExists = ifNotExists, schema = schema, name = name,
             moduleName = moduleName, moduleArgs = moduleArgs}
        end
      else errorHere (st, "expected TABLE, INDEX, VIEW, TRIGGER, or VIRTUAL TABLE after CREATE")
    end

  and parseTriggerStmt (st : parser_state) : stmt =
    if isKw (st, "WITH") then
      let val (recursive, ctes) = parseWithClause (st, 0)
      in
        if isSelectStart st then SSelect (parseSelectBody (st, 0, recursive, ctes))
        else if eatKw (st, "INSERT") then parseInsert (st, recursive, ctes, NONE)
        else if eatKw (st, "REPLACE") then parseInsert (st, recursive, ctes, SOME OnReplace)
        else if isKw (st, "UPDATE") then parseUpdate (st, recursive, ctes)
        else if isKw (st, "DELETE") then parseDelete (st, recursive, ctes)
        else errorHere (st, "expected SELECT, INSERT, UPDATE, or DELETE after WITH in trigger")
      end
    else if isSelectStart st then SSelect (parseSelectBody (st, 0, false, []))
    else if eatKw (st, "INSERT") then parseInsert (st, false, [], NONE)
    else if eatKw (st, "REPLACE") then parseInsert (st, false, [], SOME OnReplace)
    else if isKw (st, "UPDATE") then parseUpdate (st, false, [])
    else if isKw (st, "DELETE") then parseDelete (st, false, [])
    else errorHere (st, "only SELECT, INSERT, UPDATE, and DELETE are allowed in trigger bodies")

  and parsePragmaValue (st : parser_state) : pragma_value =
    let val tok = curTok st
    in
      case #kind tok of
        L.TokString s => (advance st; PragmaLiteral (SqliteValue.Text s))
      | L.TokInt s => (advance st; PragmaLiteral (parseIntLexeme (tok, s)))
      | L.TokReal s => (advance st; PragmaLiteral (parseRealLexeme (tok, s)))
      | L.TokBlob v => (advance st; PragmaLiteral (SqliteValue.Blob v))
      | L.TokMinus =>
          (advance st;
           case curTok st of
             nt as {kind = L.TokInt s, ...} =>
               (advance st;
                if isHexIntLexeme s then
                  let val i = parseHexInt64 (nt, s)
                  in
                    if i < (0 : Int64.int) then
                      errorAt (nt, "hexadecimal integer literal too big")
                    else PragmaLiteral (SqliteValue.Int (Int64.~ i))
                  end
                else if isNegInt64Min s then PragmaLiteral (SqliteValue.Int minInt64)
                else PragmaLiteral (SqliteValue.negate (parseIntLexeme (nt, s))))
           | nt as {kind = L.TokReal s, ...} =>
               (advance st; PragmaLiteral (SqliteValue.negate (parseRealLexeme (nt, s))))
           | _ => errorHere (st, "expected numeric literal after '-' in PRAGMA"))
      | L.TokPlus =>
          (advance st;
           case curTok st of
             nt as {kind = L.TokInt s, ...} =>
               (advance st; PragmaLiteral (parseIntLexeme (nt, s)))
           | nt as {kind = L.TokReal s, ...} =>
               (advance st; PragmaLiteral (parseRealLexeme (nt, s)))
           | _ => errorHere (st, "expected numeric literal after '+' in PRAGMA"))
      | L.TokQuotedIdent s => (advance st; PragmaIdent s)
      | L.TokIdent s =>
          if Ascii.eqIgnoreCase (s, "NULL") then
            (advance st; PragmaLiteral SqliteValue.Null)
          else (advance st; PragmaIdent s)
      | _ => errorHere (st, "expected PRAGMA value")
    end

  and parseStmtDepth (st : parser_state, d : int) : stmt =
    let val () = checkDepth (st, d)
    in
    if isKw (st, "WITH") then
      let val (recursive, ctes) = parseWithClause (st, 0)
      in
        if isSelectStart st then SSelect (parseSelectBody (st, 0, recursive, ctes))
        else if eatKw (st, "INSERT") then parseInsert (st, recursive, ctes, NONE)
        else if eatKw (st, "REPLACE") then parseInsert (st, recursive, ctes, SOME OnReplace)
        else if isKw (st, "UPDATE") then parseUpdate (st, recursive, ctes)
        else if isKw (st, "DELETE") then parseDelete (st, recursive, ctes)
        else errorHere (st, "expected SELECT, INSERT, UPDATE, or DELETE after WITH")
      end
    else if isSelectStart st then SSelect (parseSelectBody (st, 0, false, []))
    else if eatKw (st, "INSERT") then parseInsert (st, false, [], NONE)
    else if eatKw (st, "REPLACE") then parseInsert (st, false, [], SOME OnReplace)
    else if isKw (st, "UPDATE") then parseUpdate (st, false, [])
    else if isKw (st, "DELETE") then parseDelete (st, false, [])
    else if isKw (st, "CREATE") then parseCreate st
    else if eatKw (st, "ALTER") then
      (expectKw (st, "TABLE");
       let
         val (schema, table) = parseSchemaAndName st
         val action =
           if eatKw (st, "RENAME") then
             if eatKw (st, "TO") then AlterRenameTable (parseIdent st)
             else
               (ignore (eatKw (st, "COLUMN"));
                let
                  val oldCol = parseIdent st
                  val () = expectKw (st, "TO")
                  val newCol = parseIdent st
                in
                  AlterRenameColumn (oldCol, newCol)
                end)
           else if eatKw (st, "ADD") then
             (ignore (eatKw (st, "COLUMN"));
              AlterAddColumn (parseColDef st))
           else if eatKw (st, "DROP") then
             (ignore (eatKw (st, "COLUMN"));
              AlterDropColumn (parseIdent st))
           else errorHere (st, "expected RENAME, ADD, or DROP in ALTER TABLE")
       in
         SAlterTable {schema = schema, table = table, action = action}
       end)
    else if eatKw (st, "DROP") then
      let
        val kind =
          if eatKw (st, "TABLE") then "TABLE"
          else if eatKw (st, "INDEX") then "INDEX"
          else if eatKw (st, "VIEW") then "VIEW"
          else if eatKw (st, "TRIGGER") then "TRIGGER"
          else errorHere (st, "expected TABLE, INDEX, VIEW, or TRIGGER after DROP")
        val ifExists = parseIfExists st
        val (schema, name) = parseSchemaAndName st
      in
        SDrop {kind = kind, ifExists = ifExists, schema = schema, name = name}
      end
    else if eatKw (st, "BEGIN") then
      let
        val tk =
          if eatKw (st, "DEFERRED") then TxDeferred
          else if eatKw (st, "IMMEDIATE") then TxImmediate
          else if eatKw (st, "EXCLUSIVE") then TxExclusive
          else TxDeferred
        val () = ignore (eatKw (st, "TRANSACTION"))
      in
        SBegin tk
      end
    else if eatKw (st, "COMMIT") orelse eatKw (st, "END") then
      (ignore (eatKw (st, "TRANSACTION")); SCommit)
    else if eatKw (st, "ROLLBACK") then
      (ignore (eatKw (st, "TRANSACTION"));
       if eatKw (st, "TO") then
         (ignore (eatKw (st, "SAVEPOINT")); SRollback (SOME (parseIdent st)))
       else SRollback NONE)
    else if eatKw (st, "SAVEPOINT") then
      SSavepoint (parseIdent st)
    else if eatKw (st, "RELEASE") then
      (ignore (eatKw (st, "SAVEPOINT")); SRelease (parseIdent st))
    else if eatKw (st, "PRAGMA") then
      let
        val (schema, name) = parseSchemaAndName st
        val value =
          if eatEq st then SOME (parsePragmaValue st)
          else if eatLParen st then
            let val v = parsePragmaValue st
            in expectRParen st; SOME v
            end
          else NONE
      in
        SPragma {schema = schema, name = name, value = value}
      end
    else if eatKw (st, "ATTACH") then
      (ignore (eatKw (st, "DATABASE"));
       let
         val e = parseExpr (st, 1)
         val () = expectKw (st, "AS")
         val schema = parseIdent st
       in
         SAttach {expr = e, schema = schema}
       end)
    else if eatKw (st, "DETACH") then
      (ignore (eatKw (st, "DATABASE")); SDetach (parseIdent st))
    else if eatKw (st, "VACUUM") then
      let
        val schema =
          if isKw (st, "INTO") orelse peek st = L.TokSemi orelse peek st = L.TokEof then NONE
          else SOME (parseIdent st)
        val into = if eatKw (st, "INTO") then SOME (parseExpr (st, 1)) else NONE
      in
        SVacuum {schema = schema, into = into}
      end
    else if eatKw (st, "ANALYZE") then
      if peek st = L.TokSemi orelse peek st = L.TokEof then
        SAnalyze {schema = NONE, target = NONE}
      else
        let val id1 = parseIdent st
        in
          if eatDot st then SAnalyze {schema = SOME id1, target = SOME (parseDotIdent st)}
          else SAnalyze {schema = NONE, target = SOME id1}
        end
    else if eatKw (st, "REINDEX") then
      if peek st = L.TokSemi orelse peek st = L.TokEof then
        SReindex {schema = NONE, target = NONE}
      else
        let val id1 = parseIdent st
        in
          if eatDot st then SReindex {schema = SOME id1, target = SOME (parseDotIdent st)}
          else SReindex {schema = NONE, target = SOME id1}
        end
    else if eatKw (st, "EXPLAIN") then
      let
        val qp =
          if eatKw (st, "QUERY") then (expectKw (st, "PLAN"); true)
          else false
        val inner = parseStmtDepth (st, d + 1)
      in
        SExplain {queryPlan = qp, stmt = inner}
      end
    else
      errorHere (st, "unexpected token at start of SQL statement")
    end

  and parseStmt (st : parser_state) : stmt =
    parseStmtDepth (st, 0)

  fun tokenizeOrRaise (sql : string) : L.token list =
    L.tokenize sql
    handle L.LexError {pos, message} => errorAtPos (pos, message)

  fun parseWithDepth (maxDepth : int) (sql : string) : stmt list =
    let
      val toks = tokenizeOrRaise sql
      val st = makeState (maxDepth, sql, toks)
      fun skipSemis () =
        while eatSemi st do ()
      fun loop acc =
        (skipSemis ();
         case peek st of
           L.TokEof => List.rev acc
         | _ =>
             let val s = parseStmt st
             in
               case peek st of
                 L.TokSemi => loop (s :: acc)
               | L.TokEof => List.rev (s :: acc)
               | _ => errorHere (st, "expected ';' or end of input after statement")
             end)
    in
      loop []
    end

  fun parseOneWithDepth (maxDepth : int) (sql : string) : stmt =
    case parseWithDepth maxDepth sql of
      [s] => s
    | [] => errorAtPos (SourcePos.start, "empty SQL input")
    | _ :: _ => errorAtPos (SourcePos.start, "expected a single SQL statement")

  fun parseExprWithDepth (maxDepth : int) (sql : string) : expr =
    let
      val toks = tokenizeOrRaise sql
      val st = makeState (maxDepth, sql, toks)
      val e = parseExpr (st, 1)
    in
      case peek st of
        L.TokEof => e
      | _ => errorHere (st, "unexpected trailing tokens in expression")
    end

  val parseWithMaxDepth : int -> string -> stmt list = parseWithDepth
  val parseOneWithMaxDepth : int -> string -> stmt = parseOneWithDepth
  val parseExprWithMaxDepth : int -> string -> expr = parseExprWithDepth

  fun parse (sql : string) : stmt list =
    parseWithDepth defaultMaxExprDepth sql

  fun parseOne (sql : string) : stmt =
    parseOneWithDepth defaultMaxExprDepth sql

  fun parseExprOnly (sql : string) : expr =
    parseExprWithDepth defaultMaxExprDepth sql
end
