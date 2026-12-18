(* Reified SSAS 2005+ / Mondrian 3/4 MDX abstract syntax tree covering
   multi-axis `SELECT` (with subselects, `NON EMPTY`, `HAVING`, `WHERE`),
   `WITH MEMBER` / `WITH SET` / `WITH CELL CALCULATION`, pass-based
   `SCOPE`/`FREEZE`/`THIS` scripts, `DRILLTHROUGH`, and `UPDATE CUBE`
   writeback statements, plus lossless canonical formatting.

   Area: Databases *)
signature MDX_AST =
sig
  (* ---- Identifiers, Axes & Operators ---- *)

  (* One segment of a bracketed or unbracketed MDX unique name (including `&[key]` key references). *)
  datatype mun_segment =
      SegName of string           (* Named segment such as `[Geography]` or `[USA]`. *)
    | SegKey of string list       (* Key-based lookup segment such as `&[2026]` or composite `&[2026]&[1]`. *)

  (* Query axis identifier (`COLUMNS` = 0, `ROWS` = 1, `PAGES` = 2, `CHAPTERS` = 3, `SECTIONS` = 4, or `AXIS(n)`). *)
  datatype axis_id =
      AxisColumns                 (* Axis 0 (`ON COLUMNS`). *)
    | AxisRows                    (* Axis 1 (`ON ROWS`). *)
    | AxisPages                   (* Axis 2 (`ON PAGES`). *)
    | AxisChapters                (* Axis 3 (`ON CHAPTERS`). *)
    | AxisSections                (* Axis 4 (`ON SECTIONS`). *)
    | AxisNum of int              (* General axis `AXIS(n)` (`n >= 0`). *)

  (* Unary MDX expression operator. *)
  datatype un_op =
      UnNeg                       (* Unary `-`. *)
    | UnPos                       (* Unary `+`. *)
    | UnNot                       (* Logical `NOT`. *)

  (* Binary MDX expression operator. *)
  datatype bin_op =
      BinAdd | BinSub | BinMul | BinDiv | BinPow
    | BinConcat                   (* String concatenation `+` / `||`. *)
    | BinEq | BinNe | BinLt | BinLe | BinGt | BinGe | BinIs
    | BinAnd | BinOr | BinXor
    | BinCrossJoin                (* `*` set crossjoin operator. *)
    | BinRange                    (* `:` member range operator. *)

  (* Writeback allocation policy for `UPDATE CUBE`. *)
  datatype alloc_mode =
      UseEqualAllocation          (* `USE_EQUAL_ALLOCATION`: divide target evenly across leaves. *)
    | UseEqualIncrement           (* `USE_EQUAL_INCREMENT`: add delta evenly across leaves. *)
    | UseWeightedAllocation       (* `USE_WEIGHTED_ALLOCATION [BY expr]`: allocate target proportionally. *)
    | UseWeightedIncrement        (* `USE_WEIGHTED_INCREMENT [BY expr]`: distribute delta proportionally. *)

  (* ---- Expressions, Clauses & Statements ---- *)

  (* MDX value, member, tuple, or set expression. *)
  datatype expr =
      LitVal of CubeVal.cell_val                      (* Literal numeric, string, bool, date, or `Empty`. *)
    | MunRef of mun_segment list                      (* Qualified or unqualified identifier / MUN path. *)
    | TupleExpr of expr list                          (* Explicit tuple `(e1, e2, ...)`. *)
    | SetExpr of expr list                            (* Explicit set `{e1, e2, ...}`. *)
    | UnOp of un_op * expr                            (* Unary operator application. *)
    | BinOp of bin_op * expr * expr                   (* Binary operator application. *)
    | DotProp of expr * string                        (* Postfix property access `e.Children`, `e.Parent`, `e.Members`. *)
    | MethodCall of expr * string * expr list         (* Postfix method call `e.Lag(1)`, `e.Properties("Key")`. *)
    | FuncCall of string * expr list                  (* Standard or user function call `TopCount(...)`, `YTD(...)`. *)
    | IIfExpr of expr * expr * expr                   (* `IIf(cond, thenExpr, elseExpr)`. *)
    | CaseSimple of expr * (expr * expr) list * expr option    (* `CASE e WHEN v THEN r ... ELSE d END`. *)
    | CaseSearched of (expr * expr) list * expr option         (* `CASE WHEN p THEN r ... ELSE d END`. *)
    | ThisRef                                         (* `THIS` subcube cell reference inside `SCOPE` scripts. *)

  (* `WITH` clause item (calculated member, named set, or cell calculation). *)
  datatype with_item =
      WithMember of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option,
        nonEmptyBehavior : string list,
        props : (string * expr) list
      }
    | WithSet of {
        name : mun_segment list,
        expr : expr
      }
    | WithCellCalc of {
        name : string,
        subcube : expr list,
        expr : expr,
        solveOrder : int option,
        calcPassNumber : int option,
        calcPassDepth : int option,
        condition : expr option,
        formatString : string option
      }

  (* Single query axis clause (`[NON EMPTY] <setExpr> [HAVING <pred>] [DIMENSION PROPERTIES ...] ON <axis>`). *)
  type axis_spec = {
    axis : axis_id,
    nonEmpty : bool,
    expr : expr,
    having : expr option,
    dimProps : mun_segment list list
  }

  (* `FROM` target: named cube or nested MDX subselect `FROM (SELECT ...)`. *)
  datatype cube_source =
      FromCube of string
    | FromSubselect of select_query

  (* Complete MDX `SELECT` query. *)
  and select_query = SelectQuery of {
    withItems : with_item list,
    axes : axis_spec list,
    from : cube_source,
    whereSlicer : expr option,
    cellProps : string list
  }

  (* Single cell assignment inside `UPDATE CUBE`. *)
  type writeback_assign = {
    tuple : expr,
    value : expr,
    alloc : alloc_mode,
    weightExpr : expr option
  }

  (* Top-level executable MDX statement (`SELECT`, `DRILLTHROUGH`, or `UPDATE CUBE`). *)
  datatype statement =
      SelectStmt of select_query
    | DrillthroughStmt of {
        maxRows : int option,
        firstRowset : int option,
        query : select_query,
        returnCols : mun_segment list list
      }
    | UpdateCubeStmt of {
        cubeName : string,
        assignments : writeback_assign list
      }

  (* Statement inside a pass-based MDX cube script (`CALCULATE`, `SCOPE`, `FREEZE`, `CREATE MEMBER`/`SET`). *)
  datatype script_stmt =
      CalculateStmt
    | ScopeStmt of {subcube : expr list, body : script_stmt list}
    | AssignStmt of {target : expr option, expr : expr}
    | FreezeStmt of expr list
    | CreateMemberStmt of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option
      }
    | CreateSetStmt of {
        name : mun_segment list,
        expr : expr
      }

  (* ---- Helpers & Canonical Formatting ---- *)

  (* `axisOrdinal a` returns the 0-based integer ordinal of axis `a`. *)
  val axisOrdinal : axis_id -> int

  (* `axisFromOrdinal n` maps `0..4` to named axes and `n >= 5` to `AxisNum n`. *)
  val axisFromOrdinal : int -> axis_id

  (* `munToString segs` formats `segs` as canonical bracketed MDX `[a].[b].&[k]`. *)
  val munToString : mun_segment list -> string

  (* `exprToString e` formats MDX expression `e` canonically. *)
  val exprToString : expr -> string

  (* `queryToString q` formats `select_query` `q` as valid round-trippable MDX text. *)
  val queryToString : select_query -> string

  (* `stmtToString s` formats any `statement` (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`) as MDX text. *)
  val stmtToString : statement -> string

  (* `scriptToString stmts` formats a pass-based MDX cube script as MDX text. *)
  val scriptToString : script_stmt list -> string

  (* `stmtToDoc s` lays out statement `s` as an indented `unit Pretty.doc`. *)
  val stmtToDoc : statement -> unit Pretty.doc
end
