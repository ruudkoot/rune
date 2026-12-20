# signature SQLITE_SQL

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_SQL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_sql\_sig.sml](../../../../lib/sqlite/sqlite_sql_sig.sml) |

## Synopsis

```sml
signature SQLITE_SQL
structure SqliteSql : SQLITE_SQL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteSql`](../str/SqliteSql.md) | SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser, typed Abstract Syntax Tree, and `Pretty.doc` formatter. | [lib/sqlite/sqlite\_sql.sml](../../../../lib/sqlite/sqlite_sql.sml) |

SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser,
typed Abstract Syntax Tree, and [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) formatter.

## Interface

<pre>
signature SQLITE_SQL =
sig
  type <a href="#type-span">span</a> = int * int
  exception <a href="#exn-parseerror">ParseError</a> of {<a href="#fld-parseerror.offset">offset</a> : int, <a href="#fld-parseerror.line">line</a> : int, <a href="#fld-parseerror.col">col</a> : int, <a href="#fld-parseerror.message">message</a> : string}
  datatype <a href="#type-conflict_action">conflict_action</a> =
      <a href="#con-onabort">OnAbort</a>
    | <a href="#con-onfail">OnFail</a>
    | <a href="#con-onignore">OnIgnore</a>
    | <a href="#con-onreplace">OnReplace</a>
    | <a href="#con-onrollback">OnRollback</a>
  datatype <a href="#type-sort_order">sort_order</a> =
      <a href="#con-asc">Asc</a>
    | <a href="#con-desc">Desc</a>
  datatype <a href="#type-nulls_order">nulls_order</a> =
      <a href="#con-nullsfirst">NullsFirst</a>
    | <a href="#con-nullslast">NullsLast</a>
  datatype <a href="#type-join_kind">join_kind</a> =
      <a href="#con-joininner">JoinInner</a>
    | <a href="#con-joinleft">JoinLeft</a>
    | <a href="#con-joinright">JoinRight</a>
    | <a href="#con-joinfull">JoinFull</a>
    | <a href="#con-joincross">JoinCross</a>
  datatype <a href="#type-tx_kind">tx_kind</a> =
      <a href="#con-txdeferred">TxDeferred</a>
    | <a href="#con-tximmediate">TxImmediate</a>
    | <a href="#con-txexclusive">TxExclusive</a>
  datatype <a href="#type-fk_action">fk_action</a> =
      <a href="#con-fknoaction">FkNoAction</a>
    | <a href="#con-fkrestrict">FkRestrict</a>
    | <a href="#con-fksetnull">FkSetNull</a>
    | <a href="#con-fksetdefault">FkSetDefault</a>
    | <a href="#con-fkcascade">FkCascade</a>
  datatype <a href="#type-trigger_timing">trigger_timing</a> =
      <a href="#con-before">Before</a>
    | <a href="#con-after">After</a>
    | <a href="#con-insteadof">InsteadOf</a>
  datatype <a href="#type-trigger_event">trigger_event</a> =
      <a href="#con-triginsert">TrigInsert</a>
    | <a href="#con-trigdelete">TrigDelete</a>
    | <a href="#con-trigupdate">TrigUpdate</a> of string list option
  datatype <a href="#type-bin_op">bin_op</a> =
      <a href="#con-opconcat">OpConcat</a>
    | <a href="#con-opjsonextract">OpJsonExtract</a>
    | <a href="#con-opjsonextracttext">OpJsonExtractText</a>
    | <a href="#con-opmul">OpMul</a>
    | <a href="#con-opdiv">OpDiv</a>
    | <a href="#con-opmod">OpMod</a>
    | <a href="#con-opadd">OpAdd</a>
    | <a href="#con-opsub">OpSub</a>
    | <a href="#con-opshl">OpShl</a>
    | <a href="#con-opshr">OpShr</a>
    | <a href="#con-opbitand">OpBitAnd</a>
    | <a href="#con-opbitor">OpBitOr</a>
    | <a href="#con-oplt">OpLt</a>
    | <a href="#con-ople">OpLe</a>
    | <a href="#con-opgt">OpGt</a>
    | <a href="#con-opge">OpGe</a>
    | <a href="#con-opeq">OpEq</a>
    | <a href="#con-opne">OpNe</a>
    | <a href="#con-opis">OpIs</a>
    | <a href="#con-opisnot">OpIsNot</a>
    | <a href="#con-opand">OpAnd</a>
    | <a href="#con-opor">OpOr</a>
  datatype <a href="#type-un_op">un_op</a> =
      <a href="#con-opneg">OpNeg</a>
    | <a href="#con-oppos">OpPos</a>
    | <a href="#con-opbitnot">OpBitNot</a>
    | <a href="#con-opnot">OpNot</a>
  datatype <a href="#type-frame_unit">frame_unit</a> =
      <a href="#con-framerows">FrameRows</a>
    | <a href="#con-framerange">FrameRange</a>
    | <a href="#con-framegroups">FrameGroups</a>
  datatype <a href="#type-frame_bound">frame_bound</a> =
      <a href="#con-unboundedpreceding">UnboundedPreceding</a>
    | <a href="#con-preceding">Preceding</a> of expr
    | <a href="#con-currentrow">CurrentRow</a>
    | <a href="#con-following">Following</a> of expr
    | <a href="#con-unboundedfollowing">UnboundedFollowing</a>
  and <a href="#type-frame_exclude">frame_exclude</a> =
      <a href="#con-excludenoothers">ExcludeNoOthers</a>
    | <a href="#con-excludecurrentrow">ExcludeCurrentRow</a>
    | <a href="#con-excludegroup">ExcludeGroup</a>
    | <a href="#con-excludeties">ExcludeTies</a>
  and <a href="#type-window_spec">window_spec</a> =
      <a href="#con-windowspec">WindowSpec</a> of
        {<a href="#fld-windowspec.basename">baseName</a> : string option,
         <a href="#fld-windowspec.partitionby">partitionBy</a> : expr list,
         <a href="#fld-windowspec.orderby">orderBy</a> : order_term list,
         <a href="#fld-windowspec.frame">frame</a> : {frameUnit : frame_unit,
                  start : frame_bound,
                  finish : frame_bound option,
                  exclude : frame_exclude} option}
  and <a href="#type-bind_param">bind_param</a> =
      <a href="#con-paramanon">ParamAnon</a> of int
    | <a href="#con-paramnumbered">ParamNumbered</a> of int
    | <a href="#con-paramnamed">ParamNamed</a> of string
  and <a href="#type-expr">expr</a> =
      <a href="#con-eliteral">ELiteral</a> of SqliteValue.value
    | <a href="#con-eparam">EParam</a> of bind_param
    | <a href="#con-ecolumn">EColumn</a> of {<a href="#fld-ecolumn.schema">schema</a> : string option, <a href="#fld-ecolumn.table">table</a> : string option, <a href="#fld-ecolumn.column">column</a> : string}
    | <a href="#con-eunary">EUnary</a> of un_op * expr
    | <a href="#con-ebinary">EBinary</a> of bin_op * expr * expr
    | <a href="#con-ecollate">ECollate</a> of expr * string
    | <a href="#con-ebetween">EBetween</a> of {<a href="#fld-ebetween.value">value</a> : expr, <a href="#fld-ebetween.negated">negated</a> : bool, <a href="#fld-ebetween.low">low</a> : expr, <a href="#fld-ebetween.high">high</a> : expr}
    | <a href="#con-einlist">EInList</a> of {<a href="#fld-einlist.value">value</a> : expr, <a href="#fld-einlist.negated">negated</a> : bool, <a href="#fld-einlist.items">items</a> : expr list}
    | <a href="#con-einselect">EInSelect</a> of {<a href="#fld-einselect.value">value</a> : expr, <a href="#fld-einselect.negated">negated</a> : bool, <a href="#fld-einselect.query">query</a> : select_stmt}
    | <a href="#con-eintable">EInTable</a> of {<a href="#fld-eintable.value">value</a> : expr, <a href="#fld-eintable.negated">negated</a> : bool, <a href="#fld-eintable.schema">schema</a> : string option, <a href="#fld-eintable.table">table</a> : string, <a href="#fld-eintable.args">args</a> : expr list option}
    | <a href="#con-elike">ELike</a> of {<a href="#fld-elike.value">value</a> : expr, <a href="#fld-elike.negated">negated</a> : bool, <a href="#fld-elike.pattern">pattern</a> : expr, <a href="#fld-elike.escape">escape</a> : expr option, <a href="#fld-elike.isglob">isGlob</a> : bool}
    | <a href="#con-ematch">EMatch</a> of {<a href="#fld-ematch.value">value</a> : expr, <a href="#fld-ematch.negated">negated</a> : bool, <a href="#fld-ematch.pattern">pattern</a> : expr, <a href="#fld-ematch.matchop">matchOp</a> : string}
    | <a href="#con-eisnull">EIsNull</a> of {<a href="#fld-eisnull.value">value</a> : expr, <a href="#fld-eisnull.negated">negated</a> : bool}
    | <a href="#con-ecast">ECast</a> of expr * string
    | <a href="#con-ecase">ECase</a> of {<a href="#fld-ecase.operand">operand</a> : expr option, <a href="#fld-ecase.whens">whens</a> : (expr * expr) list, <a href="#fld-ecase.elseexpr">elseExpr</a> : expr option}
    | <a href="#con-ecall">ECall</a> of {<a href="#fld-ecall.name">name</a> : string, <a href="#fld-ecall.distinct">distinct</a> : bool, <a href="#fld-ecall.args">args</a> : expr list, <a href="#fld-ecall.star">star</a> : bool,
                <a href="#fld-ecall.filter">filter</a> : expr option, <a href="#fld-ecall.over">over</a> : window_spec option}
    | <a href="#con-esubquery">ESubquery</a> of select_stmt
    | <a href="#con-eexists">EExists</a> of {<a href="#fld-eexists.negated">negated</a> : bool, <a href="#fld-eexists.query">query</a> : select_stmt}
    | <a href="#con-eraise">ERaise</a> of {<a href="#fld-eraise.action">action</a> : conflict_action option, <a href="#fld-eraise.message">message</a> : string option}
    | <a href="#con-etuple">ETuple</a> of expr list
  and <a href="#type-order_term">order_term</a> =
      <a href="#con-orderterm">OrderTerm</a> of {<a href="#fld-orderterm.expr">expr</a> : expr, <a href="#fld-orderterm.order">order</a> : sort_order, <a href="#fld-orderterm.nulls">nulls</a> : nulls_order option}
  and <a href="#type-result_column">result_column</a> =
      <a href="#con-resall">ResAll</a>
    | <a href="#con-restableall">ResTableAll</a> of string
    | <a href="#con-resexpr">ResExpr</a> of expr * string option
  and <a href="#type-table_ref">table_ref</a> =
      <a href="#con-fromtable">FromTable</a> of {<a href="#fld-fromtable.schema">schema</a> : string option, <a href="#fld-fromtable.name">name</a> : string, <a href="#fld-fromtable.args">args</a> : expr list option,
                    <a href="#fld-fromtable.alias">alias</a> : string option, <a href="#fld-fromtable.indexedby">indexedBy</a> : string option, <a href="#fld-fromtable.notindexed">notIndexed</a> : bool}
    | <a href="#con-fromsubquery">FromSubquery</a> of {<a href="#fld-fromsubquery.query">query</a> : select_stmt, <a href="#fld-fromsubquery.alias">alias</a> : string option}
    | <a href="#con-fromjoin">FromJoin</a> of {<a href="#fld-fromjoin.left">left</a> : table_ref, <a href="#fld-fromjoin.kind">kind</a> : join_kind, <a href="#fld-fromjoin.natural">natural</a> : bool,
                   <a href="#fld-fromjoin.right">right</a> : table_ref, <a href="#fld-fromjoin.on">on</a> : expr option, <a href="#fld-fromjoin.using">using</a> : string list option}
  and <a href="#type-cte">cte</a> =
      <a href="#con-cte">Cte</a> of {<a href="#fld-cte.name">name</a> : string, <a href="#fld-cte.columns">columns</a> : string list option,
              <a href="#fld-cte.materialized">materialized</a> : bool option, <a href="#fld-cte.query">query</a> : select_stmt}
  and <a href="#type-compound_op">compound_op</a> =
      <a href="#con-union">Union</a>
    | <a href="#con-unionall">UnionAll</a>
    | <a href="#con-intersect">Intersect</a>
    | <a href="#con-except">Except</a>
  and <a href="#type-select_core">select_core</a> =
      <a href="#con-selectcore">SelectCore</a> of
        {<a href="#fld-selectcore.distinct">distinct</a> : bool,
         <a href="#fld-selectcore.columns">columns</a> : result_column list,
         <a href="#fld-selectcore.from">from</a> : table_ref option,
         <a href="#fld-selectcore.whereexpr">whereExpr</a> : expr option,
         <a href="#fld-selectcore.groupby">groupBy</a> : expr list,
         <a href="#fld-selectcore.having">having</a> : expr option,
         <a href="#fld-selectcore.windows">windows</a> : (string * window_spec) list}
    | <a href="#con-valuescore">ValuesCore</a> of expr list list
  and <a href="#type-select_stmt">select_stmt</a> =
      <a href="#con-selectstmt">SelectStmt</a> of
        {<a href="#fld-selectstmt.recursive">recursive</a> : bool,
         <a href="#fld-selectstmt.ctes">ctes</a> : cte list,
         <a href="#fld-selectstmt.head">head</a> : select_core,
         <a href="#fld-selectstmt.compounds">compounds</a> : (compound_op * select_core) list,
         <a href="#fld-selectstmt.orderby">orderBy</a> : order_term list,
         <a href="#fld-selectstmt.limit">limit</a> : {count : expr, offset : expr option} option}
  and <a href="#type-fk_clause">fk_clause</a> =
      <a href="#con-fkclause">FkClause</a> of
        {<a href="#fld-fkclause.table">table</a> : string,
         <a href="#fld-fkclause.columns">columns</a> : string list,
         <a href="#fld-fkclause.ondelete">onDelete</a> : fk_action,
         <a href="#fld-fkclause.onupdate">onUpdate</a> : fk_action,
         <a href="#fld-fkclause.deferrable">deferrable</a> : bool,
         <a href="#fld-fkclause.initiallydeferred">initiallyDeferred</a> : bool}
  and <a href="#type-col_constraint">col_constraint</a> =
      <a href="#con-colprimarykey">ColPrimaryKey</a> of {<a href="#fld-colprimarykey.order">order</a> : sort_order, <a href="#fld-colprimarykey.conflict">conflict</a> : conflict_action option, <a href="#fld-colprimarykey.autoincrement">autoIncrement</a> : bool}
    | <a href="#con-colnotnull">ColNotNull</a> of conflict_action option
    | <a href="#con-colunique">ColUnique</a> of conflict_action option
    | <a href="#con-colcheck">ColCheck</a> of expr
    | <a href="#con-coldefault">ColDefault</a> of expr
    | <a href="#con-colcollate">ColCollate</a> of string
    | <a href="#con-colforeignkey">ColForeignKey</a> of fk_clause
    | <a href="#con-colgenerated">ColGenerated</a> of {<a href="#fld-colgenerated.expr">expr</a> : expr, <a href="#fld-colgenerated.stored">stored</a> : bool}
  and <a href="#type-table_constraint">table_constraint</a> =
      <a href="#con-tblprimarykey">TblPrimaryKey</a> of {<a href="#fld-tblprimarykey.cols">cols</a> : order_term list, <a href="#fld-tblprimarykey.conflict">conflict</a> : conflict_action option}
    | <a href="#con-tblunique">TblUnique</a> of {<a href="#fld-tblunique.cols">cols</a> : order_term list, <a href="#fld-tblunique.conflict">conflict</a> : conflict_action option}
    | <a href="#con-tblcheck">TblCheck</a> of expr
    | <a href="#con-tblforeignkey">TblForeignKey</a> of {<a href="#fld-tblforeignkey.columns">columns</a> : string list, <a href="#fld-tblforeignkey.fkref">fkRef</a> : fk_clause}
  and <a href="#type-col_def">col_def</a> =
      <a href="#con-coldef">ColDef</a> of {<a href="#fld-coldef.name">name</a> : string, <a href="#fld-coldef.typename">typeName</a> : string, <a href="#fld-coldef.constraints">constraints</a> : col_constraint list}
  and <a href="#type-upsert_clause">upsert_clause</a> =
      <a href="#con-upsert">Upsert</a> of
        {<a href="#fld-upsert.targetcols">targetCols</a> : order_term list option,
         <a href="#fld-upsert.targetwhere">targetWhere</a> : expr option,
         <a href="#fld-upsert.doupdate">doUpdate</a> : {sets : (string list * expr) list, whereExpr : expr option} option}
  and <a href="#type-alter_action">alter_action</a> =
      <a href="#con-alterrenametable">AlterRenameTable</a> of string
    | <a href="#con-alterrenamecolumn">AlterRenameColumn</a> of string * string
    | <a href="#con-alteraddcolumn">AlterAddColumn</a> of col_def
    | <a href="#con-alterdropcolumn">AlterDropColumn</a> of string
  and <a href="#type-pragma_value">pragma_value</a> =
      <a href="#con-pragmaident">PragmaIdent</a> of string
    | <a href="#con-pragmaliteral">PragmaLiteral</a> of SqliteValue.value
  and <a href="#type-stmt">stmt</a> =
      <a href="#con-sselect">SSelect</a> of select_stmt
    | <a href="#con-sinsert">SInsert</a> of
        {<a href="#fld-sinsert.recursive">recursive</a> : bool, <a href="#fld-sinsert.ctes">ctes</a> : cte list, <a href="#fld-sinsert.conflict">conflict</a> : conflict_action option,
         <a href="#fld-sinsert.schema">schema</a> : string option, <a href="#fld-sinsert.table">table</a> : string, <a href="#fld-sinsert.alias">alias</a> : string option,
         <a href="#fld-sinsert.columns">columns</a> : string list option, <a href="#fld-sinsert.source">source</a> : select_stmt option,
         <a href="#fld-sinsert.upserts">upserts</a> : upsert_clause list, <a href="#fld-sinsert.returning">returning</a> : result_column list}
    | <a href="#con-supdate">SUpdate</a> of
        {<a href="#fld-supdate.recursive">recursive</a> : bool, <a href="#fld-supdate.ctes">ctes</a> : cte list, <a href="#fld-supdate.conflict">conflict</a> : conflict_action option,
         <a href="#fld-supdate.schema">schema</a> : string option, <a href="#fld-supdate.table">table</a> : string, <a href="#fld-supdate.alias">alias</a> : string option,
         <a href="#fld-supdate.sets">sets</a> : (string list * expr) list, <a href="#fld-supdate.from">from</a> : table_ref option,
         <a href="#fld-supdate.whereexpr">whereExpr</a> : expr option, <a href="#fld-supdate.returning">returning</a> : result_column list,
         <a href="#fld-supdate.orderby">orderBy</a> : order_term list, <a href="#fld-supdate.limit">limit</a> : {count : expr, offset : expr option} option}
    | <a href="#con-sdelete">SDelete</a> of
        {<a href="#fld-sdelete.recursive">recursive</a> : bool, <a href="#fld-sdelete.ctes">ctes</a> : cte list, <a href="#fld-sdelete.schema">schema</a> : string option, <a href="#fld-sdelete.table">table</a> : string,
         <a href="#fld-sdelete.alias">alias</a> : string option, <a href="#fld-sdelete.whereexpr">whereExpr</a> : expr option, <a href="#fld-sdelete.returning">returning</a> : result_column list,
         <a href="#fld-sdelete.orderby">orderBy</a> : order_term list, <a href="#fld-sdelete.limit">limit</a> : {count : expr, offset : expr option} option}
    | <a href="#con-screatetable">SCreateTable</a> of
        {<a href="#fld-screatetable.temp">temp</a> : bool, <a href="#fld-screatetable.ifnotexists">ifNotExists</a> : bool, <a href="#fld-screatetable.schema">schema</a> : string option, <a href="#fld-screatetable.name">name</a> : string,
         <a href="#fld-screatetable.columns">columns</a> : col_def list, <a href="#fld-screatetable.constraints">constraints</a> : table_constraint list,
         <a href="#fld-screatetable.withoutrowid">withoutRowid</a> : bool, <a href="#fld-screatetable.strict">strict</a> : bool, <a href="#fld-screatetable.asselect">asSelect</a> : select_stmt option}
    | <a href="#con-screateindex">SCreateIndex</a> of
        {<a href="#fld-screateindex.unique">unique</a> : bool, <a href="#fld-screateindex.ifnotexists">ifNotExists</a> : bool, <a href="#fld-screateindex.schema">schema</a> : string option, <a href="#fld-screateindex.name">name</a> : string,
         <a href="#fld-screateindex.table">table</a> : string, <a href="#fld-screateindex.columns">columns</a> : order_term list, <a href="#fld-screateindex.whereexpr">whereExpr</a> : expr option}
    | <a href="#con-screateview">SCreateView</a> of
        {<a href="#fld-screateview.temp">temp</a> : bool, <a href="#fld-screateview.ifnotexists">ifNotExists</a> : bool, <a href="#fld-screateview.schema">schema</a> : string option, <a href="#fld-screateview.name">name</a> : string,
         <a href="#fld-screateview.columns">columns</a> : string list option, <a href="#fld-screateview.query">query</a> : select_stmt}
    | <a href="#con-screatetrigger">SCreateTrigger</a> of
        {<a href="#fld-screatetrigger.temp">temp</a> : bool, <a href="#fld-screatetrigger.ifnotexists">ifNotExists</a> : bool, <a href="#fld-screatetrigger.schema">schema</a> : string option, <a href="#fld-screatetrigger.name">name</a> : string,
         <a href="#fld-screatetrigger.timing">timing</a> : trigger_timing, <a href="#fld-screatetrigger.event">event</a> : trigger_event, <a href="#fld-screatetrigger.table">table</a> : string,
         <a href="#fld-screatetrigger.whenexpr">whenExpr</a> : expr option, <a href="#fld-screatetrigger.body">body</a> : stmt list}
    | <a href="#con-screatevirtualtable">SCreateVirtualTable</a> of
        {<a href="#fld-screatevirtualtable.ifnotexists">ifNotExists</a> : bool, <a href="#fld-screatevirtualtable.schema">schema</a> : string option, <a href="#fld-screatevirtualtable.name">name</a> : string,
         <a href="#fld-screatevirtualtable.modulename">moduleName</a> : string, <a href="#fld-screatevirtualtable.moduleargs">moduleArgs</a> : string list}
    | <a href="#con-saltertable">SAlterTable</a> of {<a href="#fld-saltertable.schema">schema</a> : string option, <a href="#fld-saltertable.table">table</a> : string, <a href="#fld-saltertable.action">action</a> : alter_action}
    | <a href="#con-sdrop">SDrop</a> of {<a href="#fld-sdrop.kind">kind</a> : string, <a href="#fld-sdrop.ifexists">ifExists</a> : bool, <a href="#fld-sdrop.schema">schema</a> : string option, <a href="#fld-sdrop.name">name</a> : string}
    | <a href="#con-sbegin">SBegin</a> of tx_kind
    | <a href="#con-scommit">SCommit</a>
    | <a href="#con-srollback">SRollback</a> of string option
    | <a href="#con-ssavepoint">SSavepoint</a> of string
    | <a href="#con-srelease">SRelease</a> of string
    | <a href="#con-spragma">SPragma</a> of {<a href="#fld-spragma.schema">schema</a> : string option, <a href="#fld-spragma.name">name</a> : string, <a href="#fld-spragma.value">value</a> : pragma_value option}
    | <a href="#con-sattach">SAttach</a> of {<a href="#fld-sattach.expr">expr</a> : expr, <a href="#fld-sattach.schema">schema</a> : string}
    | <a href="#con-sdetach">SDetach</a> of string
    | <a href="#con-svacuum">SVacuum</a> of {<a href="#fld-svacuum.schema">schema</a> : string option, <a href="#fld-svacuum.into">into</a> : expr option}
    | <a href="#con-sanalyze">SAnalyze</a> of {<a href="#fld-sanalyze.schema">schema</a> : string option, <a href="#fld-sanalyze.target">target</a> : string option}
    | <a href="#con-sreindex">SReindex</a> of {<a href="#fld-sreindex.schema">schema</a> : string option, <a href="#fld-sreindex.target">target</a> : string option}
    | <a href="#con-sexplain">SExplain</a> of {<a href="#fld-sexplain.queryplan">queryPlan</a> : bool, <a href="#fld-sexplain.stmt">stmt</a> : stmt}
  val <a href="#val-parse">parse</a> : string -&gt; stmt list
  val <a href="#val-parseone">parseOne</a> : string -&gt; stmt
  val <a href="#val-parseexpr">parseExpr</a> : string -&gt; expr
  val <a href="#val-prettystmt">prettyStmt</a> : stmt -&gt; unit Pretty.doc
  val <a href="#val-prettyexpr">prettyExpr</a> : expr -&gt; unit Pretty.doc
  val <a href="#val-formatstmt">formatStmt</a> : stmt -&gt; string
  val <a href="#val-quoteident">quoteIdent</a> : string -&gt; string
end
</pre>

### <a name="type-span"></a>`span`

```sml
type span = int * int
```

Source span as 0-based byte offsets `(startOff, endOff)`.

### <a name="exn-parseerror"></a>`ParseError`

```sml
exception ParseError of {offset : int, line : int, col : int, message : string}
```

Raised on lexical or syntactic errors in SQL input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseerror.offset"></a>`offset` | `int` |  |
| <a name="fld-parseerror.line"></a>`line` | `int` |  |
| <a name="fld-parseerror.col"></a>`col` | `int` |  |
| <a name="fld-parseerror.message"></a>`message` | `string` |  |

### <a name="type-conflict_action"></a>`conflict_action`

```sml
datatype conflict_action =
    OnAbort
  | OnFail
  | OnIgnore
  | OnReplace
  | OnRollback
```

Conflict resolution clause (`ON CONFLICT ...` / `INSERT OR ...`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-onabort"></a>`OnAbort` |  |  |
| <a name="con-onfail"></a>`OnFail` |  |  |
| <a name="con-onignore"></a>`OnIgnore` |  |  |
| <a name="con-onreplace"></a>`OnReplace` |  |  |
| <a name="con-onrollback"></a>`OnRollback` |  |  |

### <a name="type-sort_order"></a>`sort_order`

```sml
datatype sort_order =
    Asc
  | Desc
```

Column or index sort direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-asc"></a>`Asc` |  |  |
| <a name="con-desc"></a>`Desc` |  |  |

### <a name="type-nulls_order"></a>`nulls_order`

```sml
datatype nulls_order =
    NullsFirst
  | NullsLast
```

Explicit `NULLS FIRST` / `NULLS LAST` placement.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullsfirst"></a>`NullsFirst` |  |  |
| <a name="con-nullslast"></a>`NullsLast` |  |  |

### <a name="type-join_kind"></a>`join_kind`

```sml
datatype join_kind =
    JoinInner
  | JoinLeft
  | JoinRight
  | JoinFull
  | JoinCross
```

SQL join operator kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-joininner"></a>`JoinInner` |  |  |
| <a name="con-joinleft"></a>`JoinLeft` |  |  |
| <a name="con-joinright"></a>`JoinRight` |  |  |
| <a name="con-joinfull"></a>`JoinFull` |  |  |
| <a name="con-joincross"></a>`JoinCross` |  |  |

### <a name="type-tx_kind"></a>`tx_kind`

```sml
datatype tx_kind =
    TxDeferred
  | TxImmediate
  | TxExclusive
```

SQL transaction begin kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-txdeferred"></a>`TxDeferred` |  |  |
| <a name="con-tximmediate"></a>`TxImmediate` |  |  |
| <a name="con-txexclusive"></a>`TxExclusive` |  |  |

### <a name="type-fk_action"></a>`fk_action`

```sml
datatype fk_action =
    FkNoAction
  | FkRestrict
  | FkSetNull
  | FkSetDefault
  | FkCascade
```

Foreign-key referential action.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fknoaction"></a>`FkNoAction` |  |  |
| <a name="con-fkrestrict"></a>`FkRestrict` |  |  |
| <a name="con-fksetnull"></a>`FkSetNull` |  |  |
| <a name="con-fksetdefault"></a>`FkSetDefault` |  |  |
| <a name="con-fkcascade"></a>`FkCascade` |  |  |

### <a name="type-trigger_timing"></a>`trigger_timing`

```sml
datatype trigger_timing =
    Before
  | After
  | InsteadOf
```

Trigger firing timing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-before"></a>`Before` |  |  |
| <a name="con-after"></a>`After` |  |  |
| <a name="con-insteadof"></a>`InsteadOf` |  |  |

### <a name="type-trigger_event"></a>`trigger_event`

```sml
datatype trigger_event =
    TrigInsert
  | TrigDelete
  | TrigUpdate of string list option
```

Trigger firing DML event.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-triginsert"></a>`TrigInsert` |  |  |
| <a name="con-trigdelete"></a>`TrigDelete` |  |  |
| <a name="con-trigupdate"></a>`TrigUpdate` | `string list option` |  |

### <a name="type-bin_op"></a>`bin_op`

```sml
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
```

Binary SQL expression operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-opconcat"></a>`OpConcat` |  |  |
| <a name="con-opjsonextract"></a>`OpJsonExtract` |  |  |
| <a name="con-opjsonextracttext"></a>`OpJsonExtractText` |  |  |
| <a name="con-opmul"></a>`OpMul` |  |  |
| <a name="con-opdiv"></a>`OpDiv` |  |  |
| <a name="con-opmod"></a>`OpMod` |  |  |
| <a name="con-opadd"></a>`OpAdd` |  |  |
| <a name="con-opsub"></a>`OpSub` |  |  |
| <a name="con-opshl"></a>`OpShl` |  |  |
| <a name="con-opshr"></a>`OpShr` |  |  |
| <a name="con-opbitand"></a>`OpBitAnd` |  |  |
| <a name="con-opbitor"></a>`OpBitOr` |  |  |
| <a name="con-oplt"></a>`OpLt` |  |  |
| <a name="con-ople"></a>`OpLe` |  |  |
| <a name="con-opgt"></a>`OpGt` |  |  |
| <a name="con-opge"></a>`OpGe` |  |  |
| <a name="con-opeq"></a>`OpEq` |  |  |
| <a name="con-opne"></a>`OpNe` |  |  |
| <a name="con-opis"></a>`OpIs` |  |  |
| <a name="con-opisnot"></a>`OpIsNot` |  |  |
| <a name="con-opand"></a>`OpAnd` |  |  |
| <a name="con-opor"></a>`OpOr` |  |  |

### <a name="type-un_op"></a>`un_op`

```sml
datatype un_op =
    OpNeg
  | OpPos
  | OpBitNot
  | OpNot
```

Unary SQL expression operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-opneg"></a>`OpNeg` |  |  |
| <a name="con-oppos"></a>`OpPos` |  |  |
| <a name="con-opbitnot"></a>`OpBitNot` |  |  |
| <a name="con-opnot"></a>`OpNot` |  |  |

### <a name="type-frame_unit"></a>`frame_unit`

```sml
datatype frame_unit =
    FrameRows
  | FrameRange
  | FrameGroups
```

Window frame unit (`ROWS`, `RANGE`, `GROUPS`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-framerows"></a>`FrameRows` |  |  |
| <a name="con-framerange"></a>`FrameRange` |  |  |
| <a name="con-framegroups"></a>`FrameGroups` |  |  |

### <a name="type-frame_bound"></a>`frame_bound`

```sml
datatype frame_bound =
    UnboundedPreceding
  | Preceding of expr
  | CurrentRow
  | Following of expr
  | UnboundedFollowing
```

Window frame boundary.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unboundedpreceding"></a>`UnboundedPreceding` |  |  |
| <a name="con-preceding"></a>`Preceding` | `expr` |  |
| <a name="con-currentrow"></a>`CurrentRow` |  |  |
| <a name="con-following"></a>`Following` | `expr` |  |
| <a name="con-unboundedfollowing"></a>`UnboundedFollowing` |  |  |

### <a name="type-frame_exclude"></a>`frame_exclude`

```sml
datatype frame_exclude =
    ExcludeNoOthers
  | ExcludeCurrentRow
  | ExcludeGroup
  | ExcludeTies
```

Window frame exclusion clause.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-excludenoothers"></a>`ExcludeNoOthers` |  |  |
| <a name="con-excludecurrentrow"></a>`ExcludeCurrentRow` |  |  |
| <a name="con-excludegroup"></a>`ExcludeGroup` |  |  |
| <a name="con-excludeties"></a>`ExcludeTies` |  |  |

### <a name="type-window_spec"></a>`window_spec`

```sml
datatype window_spec =
    WindowSpec of
      {baseName : string option,
       partitionBy : expr list,
       orderBy : order_term list,
       frame : {frameUnit : frame_unit,
                start : frame_bound,
                finish : frame_bound option,
                exclude : frame_exclude} option}
```

Inline or named window specification (`OVER (...)`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-windowspec"></a>`WindowSpec` | `{baseName : string option, partitionBy : expr list, orderBy : order_term list, frame : {frameUnit : frame_unit, start : frame_bound, finish : frame_bound option, exclude : frame_exclude} option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-windowspec.basename"></a>`baseName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-windowspec.partitionby"></a>`partitionBy` | `expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-windowspec.orderby"></a>`orderBy` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-windowspec.frame"></a>`frame` | `{frameUnit : frame_unit, start : frame_bound, finish : frame_bound option, exclude : frame_exclude} option` |  |

### <a name="type-bind_param"></a>`bind_param`

```sml
datatype bind_param =
    ParamAnon of int
  | ParamNumbered of int
  | ParamNamed of string
```

Bind parameter syntax (`?`, `?NNN`, `:name`, `@name`, `$name`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-paramanon"></a>`ParamAnon` | `int` |  |
| <a name="con-paramnumbered"></a>`ParamNumbered` | `int` |  |
| <a name="con-paramnamed"></a>`ParamNamed` | `string` |  |

### <a name="type-expr"></a>`expr`

```sml
datatype expr =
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
```

SQL expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eliteral"></a>`ELiteral` | `SqliteValue.value` |  |
| <a name="con-eparam"></a>`EParam` | `bind_param` |  |
| <a name="con-ecolumn"></a>`EColumn` | `{schema : string option, table : string option, column : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecolumn.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecolumn.table"></a>`table` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecolumn.column"></a>`column` | `string` |  |
| <a name="con-eunary"></a>`EUnary` | `un_op * expr` |  |
| <a name="con-ebinary"></a>`EBinary` | `bin_op * expr * expr` |  |
| <a name="con-ecollate"></a>`ECollate` | `expr * string` |  |
| <a name="con-ebetween"></a>`EBetween` | `{value : expr, negated : bool, low : expr, high : expr}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ebetween.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ebetween.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ebetween.low"></a>`low` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ebetween.high"></a>`high` | `expr` |  |
| <a name="con-einlist"></a>`EInList` | `{value : expr, negated : bool, items : expr list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einlist.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einlist.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einlist.items"></a>`items` | `expr list` |  |
| <a name="con-einselect"></a>`EInSelect` | `{value : expr, negated : bool, query : select_stmt}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einselect.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einselect.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-einselect.query"></a>`query` | `select_stmt` |  |
| <a name="con-eintable"></a>`EInTable` | `{value : expr, negated : bool, schema : string option, table : string, args : expr list option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eintable.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eintable.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eintable.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eintable.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eintable.args"></a>`args` | `expr list option` |  |
| <a name="con-elike"></a>`ELike` | `{value : expr, negated : bool, pattern : expr, escape : expr option, isGlob : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elike.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elike.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elike.pattern"></a>`pattern` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elike.escape"></a>`escape` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elike.isglob"></a>`isGlob` | `bool` |  |
| <a name="con-ematch"></a>`EMatch` | `{value : expr, negated : bool, pattern : expr, matchOp : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ematch.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ematch.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ematch.pattern"></a>`pattern` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ematch.matchop"></a>`matchOp` | `string` |  |
| <a name="con-eisnull"></a>`EIsNull` | `{value : expr, negated : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eisnull.value"></a>`value` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eisnull.negated"></a>`negated` | `bool` |  |
| <a name="con-ecast"></a>`ECast` | `expr * string` |  |
| <a name="con-ecase"></a>`ECase` | `{operand : expr option, whens : (expr * expr) list, elseExpr : expr option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecase.operand"></a>`operand` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecase.whens"></a>`whens` | `(expr * expr) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecase.elseexpr"></a>`elseExpr` | `expr option` |  |
| <a name="con-ecall"></a>`ECall` | `{name : string, distinct : bool, args : expr list, star : bool, filter : expr option, over : window_spec option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.distinct"></a>`distinct` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.args"></a>`args` | `expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.star"></a>`star` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.filter"></a>`filter` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ecall.over"></a>`over` | `window_spec option` |  |
| <a name="con-esubquery"></a>`ESubquery` | `select_stmt` |  |
| <a name="con-eexists"></a>`EExists` | `{negated : bool, query : select_stmt}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eexists.negated"></a>`negated` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eexists.query"></a>`query` | `select_stmt` |  |
| <a name="con-eraise"></a>`ERaise` | `{action : conflict_action option, message : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eraise.action"></a>`action` | `conflict_action option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eraise.message"></a>`message` | `string option` |  |
| <a name="con-etuple"></a>`ETuple` | `expr list` |  |

### <a name="type-order_term"></a>`order_term`

```sml
datatype order_term =
    OrderTerm of {expr : expr, order : sort_order, nulls : nulls_order option}
```

Single `ORDER BY` term.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orderterm"></a>`OrderTerm` | `{expr : expr, order : sort_order, nulls : nulls_order option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderterm.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderterm.order"></a>`order` | `sort_order` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderterm.nulls"></a>`nulls` | `nulls_order option` |  |

### <a name="type-result_column"></a>`result_column`

```sml
datatype result_column =
    ResAll
  | ResTableAll of string
  | ResExpr of expr * string option
```

Single `SELECT` projection item.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-resall"></a>`ResAll` |  |  |
| <a name="con-restableall"></a>`ResTableAll` | `string` |  |
| <a name="con-resexpr"></a>`ResExpr` | `expr * string option` |  |

### <a name="type-table_ref"></a>`table_ref`

```sml
datatype table_ref =
    FromTable of {schema : string option, name : string, args : expr list option,
                  alias : string option, indexedBy : string option, notIndexed : bool}
  | FromSubquery of {query : select_stmt, alias : string option}
  | FromJoin of {left : table_ref, kind : join_kind, natural : bool,
                 right : table_ref, on : expr option, using : string list option}
```

`FROM` clause table source or join tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fromtable"></a>`FromTable` | `{schema : string option, name : string, args : expr list option, alias : string option, indexedBy : string option, notIndexed : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.args"></a>`args` | `expr list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.indexedby"></a>`indexedBy` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromtable.notindexed"></a>`notIndexed` | `bool` |  |
| <a name="con-fromsubquery"></a>`FromSubquery` | `{query : select_stmt, alias : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromsubquery.query"></a>`query` | `select_stmt` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromsubquery.alias"></a>`alias` | `string option` |  |
| <a name="con-fromjoin"></a>`FromJoin` | `{left : table_ref, kind : join_kind, natural : bool, right : table_ref, on : expr option, using : string list option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.left"></a>`left` | `table_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.kind"></a>`kind` | `join_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.natural"></a>`natural` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.right"></a>`right` | `table_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.on"></a>`on` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fromjoin.using"></a>`using` | `string list option` |  |

### <a name="type-cte"></a>`cte`

```sml
datatype cte =
    Cte of {name : string, columns : string list option,
            materialized : bool option, query : select_stmt}
```

Common Table Expression (`WITH [RECURSIVE] ...`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cte"></a>`Cte` | `{name : string, columns : string list option, materialized : bool option, query : select_stmt}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cte.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cte.columns"></a>`columns` | `string list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cte.materialized"></a>`materialized` | `bool option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cte.query"></a>`query` | `select_stmt` |  |

### <a name="type-compound_op"></a>`compound_op`

```sml
datatype compound_op =
    Union
  | UnionAll
  | Intersect
  | Except
```

Compound `SELECT` combiner.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-union"></a>`Union` |  |  |
| <a name="con-unionall"></a>`UnionAll` |  |  |
| <a name="con-intersect"></a>`Intersect` |  |  |
| <a name="con-except"></a>`Except` |  |  |

### <a name="type-select_core"></a>`select_core`

```sml
datatype select_core =
    SelectCore of
      {distinct : bool,
       columns : result_column list,
       from : table_ref option,
       whereExpr : expr option,
       groupBy : expr list,
       having : expr option,
       windows : (string * window_spec) list}
  | ValuesCore of expr list list
```

Single `SELECT` core or `VALUES` clause.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectcore"></a>`SelectCore` | `{distinct : bool, columns : result_column list, from : table_ref option, whereExpr : expr option, groupBy : expr list, having : expr option, windows : (string * window_spec) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.distinct"></a>`distinct` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.columns"></a>`columns` | `result_column list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.from"></a>`from` | `table_ref option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.whereexpr"></a>`whereExpr` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.groupby"></a>`groupBy` | `expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.having"></a>`having` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectcore.windows"></a>`windows` | `(string * window_spec) list` |  |
| <a name="con-valuescore"></a>`ValuesCore` | `expr list list` |  |

### <a name="type-select_stmt"></a>`select_stmt`

```sml
datatype select_stmt =
    SelectStmt of
      {recursive : bool,
       ctes : cte list,
       head : select_core,
       compounds : (compound_op * select_core) list,
       orderBy : order_term list,
       limit : {count : expr, offset : expr option} option}
```

Complete `SELECT` statement with CTEs, compounds, `ORDER BY`, and `LIMIT`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectstmt"></a>`SelectStmt` | `{recursive : bool, ctes : cte list, head : select_core, compounds : (compound_op * select_core) list, orderBy : order_term list, limit : {count : expr, offset : expr option} option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.recursive"></a>`recursive` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.ctes"></a>`ctes` | `cte list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.head"></a>`head` | `select_core` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.compounds"></a>`compounds` | `(compound_op * select_core) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.orderby"></a>`orderBy` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectstmt.limit"></a>`limit` | `{count : expr, offset : expr option} option` |  |

### <a name="type-fk_clause"></a>`fk_clause`

```sml
datatype fk_clause =
    FkClause of
      {table : string,
       columns : string list,
       onDelete : fk_action,
       onUpdate : fk_action,
       deferrable : bool,
       initiallyDeferred : bool}
```

Foreign-key reference specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fkclause"></a>`FkClause` | `{table : string, columns : string list, onDelete : fk_action, onUpdate : fk_action, deferrable : bool, initiallyDeferred : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.columns"></a>`columns` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.ondelete"></a>`onDelete` | `fk_action` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.onupdate"></a>`onUpdate` | `fk_action` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.deferrable"></a>`deferrable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fkclause.initiallydeferred"></a>`initiallyDeferred` | `bool` |  |

### <a name="type-col_constraint"></a>`col_constraint`

```sml
datatype col_constraint =
    ColPrimaryKey of {order : sort_order, conflict : conflict_action option, autoIncrement : bool}
  | ColNotNull of conflict_action option
  | ColUnique of conflict_action option
  | ColCheck of expr
  | ColDefault of expr
  | ColCollate of string
  | ColForeignKey of fk_clause
  | ColGenerated of {expr : expr, stored : bool}
```

Column-level constraint in `CREATE TABLE`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-colprimarykey"></a>`ColPrimaryKey` | `{order : sort_order, conflict : conflict_action option, autoIncrement : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colprimarykey.order"></a>`order` | `sort_order` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colprimarykey.conflict"></a>`conflict` | `conflict_action option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colprimarykey.autoincrement"></a>`autoIncrement` | `bool` |  |
| <a name="con-colnotnull"></a>`ColNotNull` | `conflict_action option` |  |
| <a name="con-colunique"></a>`ColUnique` | `conflict_action option` |  |
| <a name="con-colcheck"></a>`ColCheck` | `expr` |  |
| <a name="con-coldefault"></a>`ColDefault` | `expr` |  |
| <a name="con-colcollate"></a>`ColCollate` | `string` |  |
| <a name="con-colforeignkey"></a>`ColForeignKey` | `fk_clause` |  |
| <a name="con-colgenerated"></a>`ColGenerated` | `{expr : expr, stored : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colgenerated.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colgenerated.stored"></a>`stored` | `bool` |  |

### <a name="type-table_constraint"></a>`table_constraint`

```sml
datatype table_constraint =
    TblPrimaryKey of {cols : order_term list, conflict : conflict_action option}
  | TblUnique of {cols : order_term list, conflict : conflict_action option}
  | TblCheck of expr
  | TblForeignKey of {columns : string list, fkRef : fk_clause}
```

Table-level constraint in `CREATE TABLE`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tblprimarykey"></a>`TblPrimaryKey` | `{cols : order_term list, conflict : conflict_action option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblprimarykey.cols"></a>`cols` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblprimarykey.conflict"></a>`conflict` | `conflict_action option` |  |
| <a name="con-tblunique"></a>`TblUnique` | `{cols : order_term list, conflict : conflict_action option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblunique.cols"></a>`cols` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblunique.conflict"></a>`conflict` | `conflict_action option` |  |
| <a name="con-tblcheck"></a>`TblCheck` | `expr` |  |
| <a name="con-tblforeignkey"></a>`TblForeignKey` | `{columns : string list, fkRef : fk_clause}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblforeignkey.columns"></a>`columns` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblforeignkey.fkref"></a>`fkRef` | `fk_clause` |  |

### <a name="type-col_def"></a>`col_def`

```sml
datatype col_def =
    ColDef of {name : string, typeName : string, constraints : col_constraint list}
```

Column definition in `CREATE TABLE` or `ALTER TABLE ADD COLUMN`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coldef"></a>`ColDef` | `{name : string, typeName : string, constraints : col_constraint list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-coldef.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-coldef.typename"></a>`typeName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-coldef.constraints"></a>`constraints` | `col_constraint list` |  |

### <a name="type-upsert_clause"></a>`upsert_clause`

```sml
datatype upsert_clause =
    Upsert of
      {targetCols : order_term list option,
       targetWhere : expr option,
       doUpdate : {sets : (string list * expr) list, whereExpr : expr option} option}
```

`ON CONFLICT ... DO NOTHING / DO UPDATE` upsert clause.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upsert"></a>`Upsert` | `{targetCols : order_term list option, targetWhere : expr option, doUpdate : {sets : (string list * expr) list, whereExpr : expr option} option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-upsert.targetcols"></a>`targetCols` | `order_term list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-upsert.targetwhere"></a>`targetWhere` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-upsert.doupdate"></a>`doUpdate` | `{sets : (string list * expr) list, whereExpr : expr option} option` |  |

### <a name="type-alter_action"></a>`alter_action`

```sml
datatype alter_action =
    AlterRenameTable of string
  | AlterRenameColumn of string * string
  | AlterAddColumn of col_def
  | AlterDropColumn of string
```

`ALTER TABLE` action.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alterrenametable"></a>`AlterRenameTable` | `string` |  |
| <a name="con-alterrenamecolumn"></a>`AlterRenameColumn` | `string * string` |  |
| <a name="con-alteraddcolumn"></a>`AlterAddColumn` | `col_def` |  |
| <a name="con-alterdropcolumn"></a>`AlterDropColumn` | `string` |  |

### <a name="type-pragma_value"></a>`pragma_value`

```sml
datatype pragma_value =
    PragmaIdent of string
  | PragmaLiteral of SqliteValue.value
```

`PRAGMA` argument form.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pragmaident"></a>`PragmaIdent` | `string` |  |
| <a name="con-pragmaliteral"></a>`PragmaLiteral` | `SqliteValue.value` |  |

### <a name="type-stmt"></a>`stmt`

```sml
datatype stmt =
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
```

Top-level SQLite 3.45 SQL statement AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sselect"></a>`SSelect` | `select_stmt` |  |
| <a name="con-sinsert"></a>`SInsert` | `{recursive : bool, ctes : cte list, conflict : conflict_action option, schema : string option, table : string, alias : string option, columns : string list option, source : select_stmt option, upserts : upsert_clause list, returning : result_column list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.recursive"></a>`recursive` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.ctes"></a>`ctes` | `cte list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.conflict"></a>`conflict` | `conflict_action option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.columns"></a>`columns` | `string list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.source"></a>`source` | `select_stmt option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.upserts"></a>`upserts` | `upsert_clause list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinsert.returning"></a>`returning` | `result_column list` |  |
| <a name="con-supdate"></a>`SUpdate` | `{recursive : bool, ctes : cte list, conflict : conflict_action option, schema : string option, table : string, alias : string option, sets : (string list * expr) list, from : table_ref option, whereExpr : expr option, returning : result_column list, orderBy : order_term list, limit : {count : expr, offset : expr option} option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.recursive"></a>`recursive` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.ctes"></a>`ctes` | `cte list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.conflict"></a>`conflict` | `conflict_action option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.sets"></a>`sets` | `(string list * expr) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.from"></a>`from` | `table_ref option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.whereexpr"></a>`whereExpr` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.returning"></a>`returning` | `result_column list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.orderby"></a>`orderBy` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supdate.limit"></a>`limit` | `{count : expr, offset : expr option} option` |  |
| <a name="con-sdelete"></a>`SDelete` | `{recursive : bool, ctes : cte list, schema : string option, table : string, alias : string option, whereExpr : expr option, returning : result_column list, orderBy : order_term list, limit : {count : expr, offset : expr option} option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.recursive"></a>`recursive` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.ctes"></a>`ctes` | `cte list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.whereexpr"></a>`whereExpr` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.returning"></a>`returning` | `result_column list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.orderby"></a>`orderBy` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdelete.limit"></a>`limit` | `{count : expr, offset : expr option} option` |  |
| <a name="con-screatetable"></a>`SCreateTable` | `{temp : bool, ifNotExists : bool, schema : string option, name : string, columns : col_def list, constraints : table_constraint list, withoutRowid : bool, strict : bool, asSelect : select_stmt option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.temp"></a>`temp` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.ifnotexists"></a>`ifNotExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.columns"></a>`columns` | `col_def list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.constraints"></a>`constraints` | `table_constraint list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.withoutrowid"></a>`withoutRowid` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.strict"></a>`strict` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetable.asselect"></a>`asSelect` | `select_stmt option` |  |
| <a name="con-screateindex"></a>`SCreateIndex` | `{unique : bool, ifNotExists : bool, schema : string option, name : string, table : string, columns : order_term list, whereExpr : expr option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.unique"></a>`unique` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.ifnotexists"></a>`ifNotExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.columns"></a>`columns` | `order_term list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateindex.whereexpr"></a>`whereExpr` | `expr option` |  |
| <a name="con-screateview"></a>`SCreateView` | `{temp : bool, ifNotExists : bool, schema : string option, name : string, columns : string list option, query : select_stmt}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.temp"></a>`temp` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.ifnotexists"></a>`ifNotExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.columns"></a>`columns` | `string list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screateview.query"></a>`query` | `select_stmt` |  |
| <a name="con-screatetrigger"></a>`SCreateTrigger` | `{temp : bool, ifNotExists : bool, schema : string option, name : string, timing : trigger_timing, event : trigger_event, table : string, whenExpr : expr option, body : stmt list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.temp"></a>`temp` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.ifnotexists"></a>`ifNotExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.timing"></a>`timing` | `trigger_timing` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.event"></a>`event` | `trigger_event` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.whenexpr"></a>`whenExpr` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatetrigger.body"></a>`body` | `stmt list` |  |
| <a name="con-screatevirtualtable"></a>`SCreateVirtualTable` | `{ifNotExists : bool, schema : string option, name : string, moduleName : string, moduleArgs : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatevirtualtable.ifnotexists"></a>`ifNotExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatevirtualtable.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatevirtualtable.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatevirtualtable.modulename"></a>`moduleName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-screatevirtualtable.moduleargs"></a>`moduleArgs` | `string list` |  |
| <a name="con-saltertable"></a>`SAlterTable` | `{schema : string option, table : string, action : alter_action}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-saltertable.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-saltertable.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-saltertable.action"></a>`action` | `alter_action` |  |
| <a name="con-sdrop"></a>`SDrop` | `{kind : string, ifExists : bool, schema : string option, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdrop.kind"></a>`kind` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdrop.ifexists"></a>`ifExists` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdrop.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdrop.name"></a>`name` | `string` |  |
| <a name="con-sbegin"></a>`SBegin` | `tx_kind` |  |
| <a name="con-scommit"></a>`SCommit` |  |  |
| <a name="con-srollback"></a>`SRollback` | `string option` |  |
| <a name="con-ssavepoint"></a>`SSavepoint` | `string` |  |
| <a name="con-srelease"></a>`SRelease` | `string` |  |
| <a name="con-spragma"></a>`SPragma` | `{schema : string option, name : string, value : pragma_value option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spragma.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spragma.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spragma.value"></a>`value` | `pragma_value option` |  |
| <a name="con-sattach"></a>`SAttach` | `{expr : expr, schema : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sattach.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sattach.schema"></a>`schema` | `string` |  |
| <a name="con-sdetach"></a>`SDetach` | `string` |  |
| <a name="con-svacuum"></a>`SVacuum` | `{schema : string option, into : expr option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svacuum.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svacuum.into"></a>`into` | `expr option` |  |
| <a name="con-sanalyze"></a>`SAnalyze` | `{schema : string option, target : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sanalyze.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sanalyze.target"></a>`target` | `string option` |  |
| <a name="con-sreindex"></a>`SReindex` | `{schema : string option, target : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sreindex.schema"></a>`schema` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sreindex.target"></a>`target` | `string option` |  |
| <a name="con-sexplain"></a>`SExplain` | `{queryPlan : bool, stmt : stmt}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sexplain.queryplan"></a>`queryPlan` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sexplain.stmt"></a>`stmt` | `stmt` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> stmt list
```

`parse sql` parses zero or more semicolon-separated SQL statements.

Raises [`ParseError`](#exn-parseerror) on syntax errors.

**Example** `length (SqliteSql.parse "SELECT 1; SELECT 2;") = 2`

### <a name="val-parseone"></a>`parseOne`

```sml
val parseOne : string -> stmt
```

`parseOne sql` parses exactly one SQL statement.

Raises [`ParseError`](#exn-parseerror) if `sql` is empty, malformed, or contains extra statements.

### <a name="val-parseexpr"></a>`parseExpr`

```sml
val parseExpr : string -> expr
```

`parseExpr sql` parses a single standalone SQL expression.

### <a name="val-prettystmt"></a>`prettyStmt`

```sml
val prettyStmt : stmt -> unit Pretty.doc
```

`prettyStmt s` lays out statement `s` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-prettyexpr"></a>`prettyExpr`

```sml
val prettyExpr : expr -> unit Pretty.doc
```

`prettyExpr e` lays out expression `e` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-formatstmt"></a>`formatStmt`

```sml
val formatStmt : stmt -> string
```

`formatStmt s` renders `s` as canonical SQL text at width 80.

### <a name="val-quoteident"></a>`quoteIdent`

```sml
val quoteIdent : string -> string
```

`quoteIdent s` quotes SQL identifier `s` in double quotes, doubling any
embedded `"` characters.

**Example** `SqliteSql.quoteIdent "a\"b" = "\"a\"\"b\""`

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_sql\_sig.sml; do not edit.</sub>
