# structure SqliteSql

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **SqliteSql**

|  |  |
| --- | --- |
| Signature | [`SQLITE_SQL`](../sig/SQLITE_SQL.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_sql.sml](../../../../lib/sqlite/sqlite_sql.sml) |

## Synopsis

```sml
structure SqliteSql : SQLITE_SQL
```

SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser,
typed Abstract Syntax Tree, and [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) formatter.

## Members

What each means is on [`SQLITE_SQL`](../sig/SQLITE_SQL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alter_action`](../sig/SQLITE_SQL.md#type-alter_action) | `AlterRenameTable` &#124; `AlterRenameColumn` &#124; `AlterAddColumn` &#124; `AlterDropColumn` |
| datatype | [`bin_op`](../sig/SQLITE_SQL.md#type-bin_op) | `OpConcat` &#124; `OpJsonExtract` &#124; `OpJsonExtractText` &#124; `OpMul` &#124; `OpDiv` &#124; `OpMod` &#124; `OpAdd` &#124; `OpSub` &#124; `OpShl` &#124; `OpShr` &#124; `OpBitAnd` &#124; `OpBitOr` &#124; `OpLt` &#124; `OpLe` &#124; `OpGt` &#124; `OpGe` &#124; `OpEq` &#124; `OpNe` &#124; `OpIs` &#124; `OpIsNot` &#124; `OpAnd` &#124; `OpOr` |
| datatype | [`bind_param`](../sig/SQLITE_SQL.md#type-bind_param) | `ParamAnon` &#124; `ParamNumbered` &#124; `ParamNamed` |
| datatype | [`col_constraint`](../sig/SQLITE_SQL.md#type-col_constraint) | `ColPrimaryKey` &#124; `ColNotNull` &#124; `ColUnique` &#124; `ColCheck` &#124; `ColDefault` &#124; `ColCollate` &#124; `ColForeignKey` &#124; `ColGenerated` |
| datatype | [`col_def`](../sig/SQLITE_SQL.md#type-col_def) | `ColDef` |
| datatype | [`compound_op`](../sig/SQLITE_SQL.md#type-compound_op) | `Union` &#124; `UnionAll` &#124; `Intersect` &#124; `Except` |
| datatype | [`conflict_action`](../sig/SQLITE_SQL.md#type-conflict_action) | `OnAbort` &#124; `OnFail` &#124; `OnIgnore` &#124; `OnReplace` &#124; `OnRollback` |
| datatype | [`cte`](../sig/SQLITE_SQL.md#type-cte) | `Cte` |
| datatype | [`expr`](../sig/SQLITE_SQL.md#type-expr) | `ELiteral` &#124; `EParam` &#124; `EColumn` &#124; `EUnary` &#124; `EBinary` &#124; `ECollate` &#124; `EBetween` &#124; `EInList` &#124; `EInSelect` &#124; `EInTable` &#124; `ELike` &#124; `EMatch` &#124; `EIsNull` &#124; `ECast` &#124; `ECase` &#124; `ECall` &#124; `ESubquery` &#124; `EExists` &#124; `ERaise` &#124; `ETuple` |
| datatype | [`fk_action`](../sig/SQLITE_SQL.md#type-fk_action) | `FkNoAction` &#124; `FkRestrict` &#124; `FkSetNull` &#124; `FkSetDefault` &#124; `FkCascade` |
| datatype | [`fk_clause`](../sig/SQLITE_SQL.md#type-fk_clause) | `FkClause` |
| datatype | [`frame_bound`](../sig/SQLITE_SQL.md#type-frame_bound) | `UnboundedPreceding` &#124; `Preceding` &#124; `CurrentRow` &#124; `Following` &#124; `UnboundedFollowing` |
| datatype | [`frame_exclude`](../sig/SQLITE_SQL.md#type-frame_exclude) | `ExcludeNoOthers` &#124; `ExcludeCurrentRow` &#124; `ExcludeGroup` &#124; `ExcludeTies` |
| datatype | [`frame_unit`](../sig/SQLITE_SQL.md#type-frame_unit) | `FrameRows` &#124; `FrameRange` &#124; `FrameGroups` |
| datatype | [`join_kind`](../sig/SQLITE_SQL.md#type-join_kind) | `JoinInner` &#124; `JoinLeft` &#124; `JoinRight` &#124; `JoinFull` &#124; `JoinCross` |
| datatype | [`nulls_order`](../sig/SQLITE_SQL.md#type-nulls_order) | `NullsFirst` &#124; `NullsLast` |
| datatype | [`order_term`](../sig/SQLITE_SQL.md#type-order_term) | `OrderTerm` |
| datatype | [`pragma_value`](../sig/SQLITE_SQL.md#type-pragma_value) | `PragmaIdent` &#124; `PragmaLiteral` |
| datatype | [`result_column`](../sig/SQLITE_SQL.md#type-result_column) | `ResAll` &#124; `ResTableAll` &#124; `ResExpr` |
| datatype | [`select_core`](../sig/SQLITE_SQL.md#type-select_core) | `SelectCore` &#124; `ValuesCore` |
| datatype | [`select_stmt`](../sig/SQLITE_SQL.md#type-select_stmt) | `SelectStmt` |
| datatype | [`sort_order`](../sig/SQLITE_SQL.md#type-sort_order) | `Asc` &#124; `Desc` |
| type | [`span`](../sig/SQLITE_SQL.md#type-span) | `int * int` |
| datatype | [`stmt`](../sig/SQLITE_SQL.md#type-stmt) | `SSelect` &#124; `SInsert` &#124; `SUpdate` &#124; `SDelete` &#124; `SCreateTable` &#124; `SCreateIndex` &#124; `SCreateView` &#124; `SCreateTrigger` &#124; `SCreateVirtualTable` &#124; `SAlterTable` &#124; `SDrop` &#124; `SBegin` &#124; `SCommit` &#124; `SRollback` &#124; `SSavepoint` &#124; `SRelease` &#124; `SPragma` &#124; `SAttach` &#124; `SDetach` &#124; `SVacuum` &#124; `SAnalyze` &#124; `SReindex` &#124; `SExplain` |
| datatype | [`table_constraint`](../sig/SQLITE_SQL.md#type-table_constraint) | `TblPrimaryKey` &#124; `TblUnique` &#124; `TblCheck` &#124; `TblForeignKey` |
| datatype | [`table_ref`](../sig/SQLITE_SQL.md#type-table_ref) | `FromTable` &#124; `FromSubquery` &#124; `FromJoin` |
| datatype | [`trigger_event`](../sig/SQLITE_SQL.md#type-trigger_event) | `TrigInsert` &#124; `TrigDelete` &#124; `TrigUpdate` |
| datatype | [`trigger_timing`](../sig/SQLITE_SQL.md#type-trigger_timing) | `Before` &#124; `After` &#124; `InsteadOf` |
| datatype | [`tx_kind`](../sig/SQLITE_SQL.md#type-tx_kind) | `TxDeferred` &#124; `TxImmediate` &#124; `TxExclusive` |
| datatype | [`un_op`](../sig/SQLITE_SQL.md#type-un_op) | `OpNeg` &#124; `OpPos` &#124; `OpBitNot` &#124; `OpNot` |
| datatype | [`upsert_clause`](../sig/SQLITE_SQL.md#type-upsert_clause) | `Upsert` |
| datatype | [`window_spec`](../sig/SQLITE_SQL.md#type-window_spec) | `WindowSpec` |
| exception | [`ParseError`](../sig/SQLITE_SQL.md#exn-parseerror) | `of {col : int, line : int, message : string, offset : int}` |
| val | [`formatStmt`](../sig/SQLITE_SQL.md#val-formatstmt) | `stmt -> string` |
| val | [`parse`](../sig/SQLITE_SQL.md#val-parse) | `string -> stmt list` |
| val | [`parseExpr`](../sig/SQLITE_SQL.md#val-parseexpr) | `string -> expr` |
| val | [`parseOne`](../sig/SQLITE_SQL.md#val-parseone) | `string -> stmt` |
| val | [`prettyExpr`](../sig/SQLITE_SQL.md#val-prettyexpr) | `expr -> unit Pretty.doc` |
| val | [`prettyStmt`](../sig/SQLITE_SQL.md#val-prettystmt) | `stmt -> unit Pretty.doc` |
| val | [`quoteIdent`](../sig/SQLITE_SQL.md#val-quoteident) | `string -> string` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_sql.sml; do not edit.</sub>
