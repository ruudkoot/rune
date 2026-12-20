(* file: lib/sqlite/sqlite_sql_sig.sml *)
(* SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser,
   typed Abstract Syntax Tree, and `Pretty.doc` formatter.

   Area: Databases *)
signature SQLITE_SQL =
sig
  (* Source span as 0-based byte offsets `(startOff, endOff)`. *)
  type span = int * int

  (* Raised on lexical or syntactic errors in SQL input. *)
  exception ParseError of {offset : int, line : int, col : int, message : string}

  (* Conflict resolution clause (`ON CONFLICT ...` / `INSERT OR ...`). *)
  datatype conflict_action =
      OnAbort
    | OnFail
    | OnIgnore
    | OnReplace
    | OnRollback

  (* Column or index sort direction. *)
  datatype sort_order =
      Asc
    | Desc

  (* Explicit `NULLS FIRST` / `NULLS LAST` placement. *)
  datatype nulls_order =
      NullsFirst
    | NullsLast

  (* SQL join operator kind. *)
  datatype join_kind =
      JoinInner
    | JoinLeft
    | JoinRight
    | JoinFull
    | JoinCross

  (* SQL transaction begin kind. *)
  datatype tx_kind =
      TxDeferred
    | TxImmediate
    | TxExclusive

  (* Foreign-key referential action. *)
  datatype fk_action =
      FkNoAction
    | FkRestrict
    | FkSetNull
    | FkSetDefault
    | FkCascade

  (* Trigger firing timing. *)
  datatype trigger_timing =
      Before
    | After
    | InsteadOf

  (* Trigger firing DML event. *)
  datatype trigger_event =
      TrigInsert
    | TrigDelete
    | TrigUpdate of string list option

  (* Binary SQL expression operator. *)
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

  (* Unary SQL expression operator. *)
  datatype un_op =
      OpNeg
    | OpPos
    | OpBitNot
    | OpNot

  (* Window frame unit (`ROWS`, `RANGE`, `GROUPS`). *)
  datatype frame_unit =
      FrameRows
    | FrameRange
    | FrameGroups

  (* Window frame boundary. *)
  datatype frame_bound =
      UnboundedPreceding
    | Preceding of expr
    | CurrentRow
    | Following of expr
    | UnboundedFollowing

  (* Window frame exclusion clause. *)
  and frame_exclude =
      ExcludeNoOthers
    | ExcludeCurrentRow
    | ExcludeGroup
    | ExcludeTies

  (* Inline or named window specification (`OVER (...)`). *)
  and window_spec =
      WindowSpec of
        {baseName : string option,
         partitionBy : expr list,
         orderBy : order_term list,
         frame : {frameUnit : frame_unit,
                  start : frame_bound,
                  finish : frame_bound option,
                  exclude : frame_exclude} option}

  (* Bind parameter syntax (`?`, `?NNN`, `:name`, `@name`, `$name`). *)
  and bind_param =
      ParamAnon of int
    | ParamNumbered of int
    | ParamNamed of string

  (* SQL expression AST. *)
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

  (* Single `ORDER BY` term. *)
  and order_term =
      OrderTerm of {expr : expr, order : sort_order, nulls : nulls_order option}

  (* Single `SELECT` projection item. *)
  and result_column =
      ResAll
    | ResTableAll of string
    | ResExpr of expr * string option

  (* `FROM` clause table source or join tree. *)
  and table_ref =
      FromTable of {schema : string option, name : string, args : expr list option,
                    alias : string option, indexedBy : string option, notIndexed : bool}
    | FromSubquery of {query : select_stmt, alias : string option}
    | FromJoin of {left : table_ref, kind : join_kind, natural : bool,
                   right : table_ref, on : expr option, using : string list option}

  (* Common Table Expression (`WITH [RECURSIVE] ...`). *)
  and cte =
      Cte of {name : string, columns : string list option,
              materialized : bool option, query : select_stmt}

  (* Compound `SELECT` combiner. *)
  and compound_op =
      Union
    | UnionAll
    | Intersect
    | Except

  (* Single `SELECT` core or `VALUES` clause. *)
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

  (* Complete `SELECT` statement with CTEs, compounds, `ORDER BY`, and `LIMIT`. *)
  and select_stmt =
      SelectStmt of
        {recursive : bool,
         ctes : cte list,
         head : select_core,
         compounds : (compound_op * select_core) list,
         orderBy : order_term list,
         limit : {count : expr, offset : expr option} option}

  (* Foreign-key reference specification. *)
  and fk_clause =
      FkClause of
        {table : string,
         columns : string list,
         onDelete : fk_action,
         onUpdate : fk_action,
         deferrable : bool,
         initiallyDeferred : bool}

  (* Column-level constraint in `CREATE TABLE`. *)
  and col_constraint =
      ColPrimaryKey of {order : sort_order, conflict : conflict_action option, autoIncrement : bool}
    | ColNotNull of conflict_action option
    | ColUnique of conflict_action option
    | ColCheck of expr
    | ColDefault of expr
    | ColCollate of string
    | ColForeignKey of fk_clause
    | ColGenerated of {expr : expr, stored : bool}

  (* Table-level constraint in `CREATE TABLE`. *)
  and table_constraint =
      TblPrimaryKey of {cols : order_term list, conflict : conflict_action option}
    | TblUnique of {cols : order_term list, conflict : conflict_action option}
    | TblCheck of expr
    | TblForeignKey of {columns : string list, fkRef : fk_clause}

  (* Column definition in `CREATE TABLE` or `ALTER TABLE ADD COLUMN`. *)
  and col_def =
      ColDef of {name : string, typeName : string, constraints : col_constraint list}

  (* `ON CONFLICT ... DO NOTHING / DO UPDATE` upsert clause. *)
  and upsert_clause =
      Upsert of
        {targetCols : order_term list option,
         targetWhere : expr option,
         doUpdate : {sets : (string list * expr) list, whereExpr : expr option} option}

  (* `ALTER TABLE` action. *)
  and alter_action =
      AlterRenameTable of string
    | AlterRenameColumn of string * string
    | AlterAddColumn of col_def
    | AlterDropColumn of string

  (* `PRAGMA` argument form. *)
  and pragma_value =
      PragmaIdent of string
    | PragmaLiteral of SqliteValue.value

  (* Top-level SQLite 3.45 SQL statement AST. *)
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

  (* `parse sql` parses zero or more semicolon-separated SQL statements.

     Raises `ParseError` on syntax errors.

     Example: `length (SqliteSql.parse "SELECT 1; SELECT 2;") = 2` *)
  val parse : string -> stmt list

  (* `parseOne sql` parses exactly one SQL statement.

     Raises `ParseError` if `sql` is empty, malformed, or contains extra statements. *)
  val parseOne : string -> stmt

  (* `parseExpr sql` parses a single standalone SQL expression. *)
  val parseExpr : string -> expr

  (* `prettyStmt s` lays out statement `s` as a `Pretty.doc`. *)
  val prettyStmt : stmt -> unit Pretty.doc

  (* `prettyExpr e` lays out expression `e` as a `Pretty.doc`. *)
  val prettyExpr : expr -> unit Pretty.doc

  (* `formatStmt s` renders `s` as canonical SQL text at width 80. *)
  val formatStmt : stmt -> string

  (* `quoteIdent s` quotes SQL identifier `s` in double quotes, doubling any
     embedded `"` characters.

     Example: `SqliteSql.quoteIdent "a\"b" = "\"a\"\"b\""` *)
  val quoteIdent : string -> string
end
