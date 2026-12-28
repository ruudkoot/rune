(* Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
   aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
   directions, and single-pass window specifications.

   Implements: REL_EXPR *)

(* Internal AST, pushdown/FD inspection, and vectorized/grouped evaluators
   shared across `RelPlan`, `RelOpt`, `RelExec`, `Rel`, and `RelSqlite`. *)
structure RelExprInternal :>
sig
  type 'a t
  type 'a expr = 'a t
  type agg
  type sort_spec
  type 'k asof_dir

  datatype rolling_op =
      RollSum
    | RollMean
    | RollMin
    | RollMax
    | RollStd

  type win_spec

  val col : 'a RelCol.col -> 'a t
  val lit : 'a -> 'a t
  val litTyped : 'a OrdHash.t * 'a -> 'a t
  val litForCol : 'a RelCol.col * 'a -> 'a t
  val litInt : int -> int t
  val litInt64 : Int64.int -> Int64.int t
  val litReal : real -> real t
  val litBool : bool -> bool t
  val litStr : string -> string t
  val litDate : CivilDate.t -> CivilDate.t t
  val litNull : unit -> 'a t
  val map : ('a -> 'b) -> 'a t -> 'b t
  val map2 : ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t
  val mapOpt : ('a option -> 'b option) -> 'a t -> 'b t
  val map2Opt : ('a option * 'b option -> 'c option) -> 'a t * 'b t -> 'c t
  val ifThenElse : bool t * 'a t * 'a t -> 'a t

  val add : real t * real t -> real t
  val sub : real t * real t -> real t
  val mul : real t * real t -> real t
  val divReal : real t * real t -> real t
  val neg : real t -> real t
  val abs : real t -> real t
  val addInt : int t * int t -> int t
  val subInt : int t * int t -> int t
  val mulInt : int t * int t -> int t
  val divInt : int t * int t -> int t
  val modInt : int t * int t -> int t
  val negInt : int t -> int t
  val absInt : int t -> int t
  val addInt64 : Int64.int t * Int64.int t -> Int64.int t
  val subInt64 : Int64.int t * Int64.int t -> Int64.int t
  val mulInt64 : Int64.int t * Int64.int t -> Int64.int t
  val divInt64 : Int64.int t * Int64.int t -> Int64.int t
  val toReal : int t -> real t
  val int64ToReal : Int64.int t -> real t
  val realToInt : real t -> int t
  val strConcat : string t * string t -> string t
  val strLen : string t -> int t
  val strUpper : string t -> string t
  val strLower : string t -> string t
  val strContains : string t * string -> bool t

  val eq : 'a t * 'a t -> bool t
  val ne : 'a t * 'a t -> bool t
  val lt : 'a t * 'a t -> bool t
  val le : 'a t * 'a t -> bool t
  val gt : 'a t * 'a t -> bool t
  val ge : 'a t * 'a t -> bool t
  val eqMissing : 'a t * 'a t -> bool t
  val andb : bool t * bool t -> bool t
  val orb : bool t * bool t -> bool t
  val notb : bool t -> bool t
  val isNull : 'a t -> bool t
  val isNotNull : 'a t -> bool t
  val coalesce : 'a t * 'a t -> 'a t
  val coalesceList : 'a t list -> 'a t
  val isIn : 'a t * 'a list -> bool t
  val between : 'a t * 'a t * 'a t -> bool t

  val eq3 : 'a t * 'a t -> bool t
  val ne3 : 'a t * 'a t -> bool t
  val lt3 : 'a t * 'a t -> bool t
  val le3 : 'a t * 'a t -> bool t
  val gt3 : 'a t * 'a t -> bool t
  val ge3 : 'a t * 'a t -> bool t
  val and3 : bool t * bool t -> bool t
  val or3 : bool t * bool t -> bool t
  val not3 : bool t -> bool t
  val isTrue : bool t -> bool t

  val deps : 'a t -> FdSet.attr_set
  val selectHints : bool t -> FdSet.select_hint list
  val isPushable : 'a t -> bool
  val showExpr : 'a t -> string

  structure Ops : sig
    val +~ : real t * real t -> real t
    val -~ : real t * real t -> real t
    val *~ : real t * real t -> real t
    val /~ : real t * real t -> real t
    val >~ : real t * real t -> bool t
    val <~ : real t * real t -> bool t
    val >=~ : real t * real t -> bool t
    val <=~ : real t * real t -> bool t
    val =~ : real t * real t -> bool t
    val <>~ : real t * real t -> bool t
    val &&~ : bool t * bool t -> bool t
    val ||~ : bool t * bool t -> bool t
    val !~ : bool t -> bool t
  end

  structure Agg : sig
    type spec = agg
    val outCol : spec -> RelCol.any_col
    val count : int RelCol.col -> spec
    val countNonNull : int RelCol.col * RelCol.any_col -> spec
    val countDistinct : int RelCol.col * RelCol.any_col -> spec
    val sum : real RelCol.col * real RelCol.col -> spec
    val sumInt : int RelCol.col * int RelCol.col -> spec
    val sumInt64 : Int64.int RelCol.col * Int64.int RelCol.col -> spec
    val sumExpr : real RelCol.col -> real expr -> spec
    val sumIntExpr : int RelCol.col -> int expr -> spec
    val mean : real RelCol.col * real RelCol.col -> spec
    val meanExpr : real RelCol.col -> real expr -> spec
    val min : 'a RelCol.col * 'a RelCol.col -> spec
    val max : 'a RelCol.col * 'a RelCol.col -> spec
    val std : real RelCol.col * real RelCol.col -> spec
    val var : real RelCol.col * real RelCol.col -> spec
    val median : real RelCol.col * real RelCol.col -> spec
    val quantile : real RelCol.col * real RelCol.col * real -> spec
    val first : 'a RelCol.col * 'a RelCol.col -> spec
    val last : 'a RelCol.col * 'a RelCol.col -> spec
    val collect : 'a list RelCol.col * 'a RelCol.col -> spec
    val the : 'a RelCol.col * 'a RelCol.col -> spec
    val fold : {out : 'b RelCol.col, src : 'a RelCol.col, init : 'b, step : 'a * 'b -> 'b} -> spec
    val foldExpr : {out : 'b RelCol.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} -> spec
    val filter : bool expr * spec -> spec
    val grouping : int RelCol.col * RelCol.any_col list -> spec
  end

  structure Order : sig
    type sort_spec = sort_spec
    type 'k asof_dir = 'k asof_dir
    val asc : 'a RelCol.col -> sort_spec
    val desc : 'a RelCol.col -> sort_spec
    val ascNullsLast : 'a RelCol.col -> sort_spec
    val descNullsFirst : 'a RelCol.col -> sort_spec
    val backward : 'k asof_dir
    val forward : 'k asof_dir
    val nearest : ('k * 'k -> real) -> 'k asof_dir
    val withTolerance : 'k asof_dir * ('k * 'k -> bool) -> 'k asof_dir
  end

  structure Win : sig
    datatype rolling_op = datatype rolling_op
    type spec = win_spec
    val rowNumber : int RelCol.col -> spec
    val rank : int RelCol.col -> spec
    val denseRank : int RelCol.col -> spec
    val ntile : int RelCol.col * int -> spec
    val percentRank : real RelCol.col -> spec
    val cumeDist : real RelCol.col -> spec
    val lag : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec
    val lead : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec
    val cumsum : real RelCol.col * real RelCol.col -> spec
    val cumsumInt : int RelCol.col * int RelCol.col -> spec
    val cumprod : real RelCol.col * real RelCol.col -> spec
    val cummin : 'a RelCol.col * 'a RelCol.col -> spec
    val cummax : 'a RelCol.col * 'a RelCol.col -> spec
    val rolling : {out : real RelCol.col, src : real RelCol.col, windowSize : int,
                   minPeriods : int, aggOp : rolling_op} -> spec
    val rollingRange : {out : real RelCol.col, src : real RelCol.col, by : 'k RelCol.col,
                        inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
  end

  (* ---- Internal AST & Evaluation Extensions ---- *)

  datatype cmp_op = CmpEq | CmpNe | CmpLt | CmpLe | CmpGt | CmpGe
  datatype arith_real_op = RAdd | RSub | RMul | RDiv
  datatype arith_int_op = IAdd | ISub | IMul | IDiv | IMod
  datatype arith_int64_op = I64Add | I64Sub | I64Mul | I64Div

  datatype expr_ast =
      ECol of {name : string, kind : RelCol.col_kind, prismId : int}
    | ELit of RelColInternal.sql_lit
    | EOpaqueLit of string
    | EIf of expr_ast * expr_ast * expr_ast
    | ERealBin of arith_real_op * expr_ast * expr_ast
    | ERealNeg of expr_ast
    | ERealAbs of expr_ast
    | EIntBin of arith_int_op * expr_ast * expr_ast
    | EIntNeg of expr_ast
    | EIntAbs of expr_ast
    | EInt64Bin of arith_int64_op * expr_ast * expr_ast
    | EIntToReal of expr_ast
    | EInt64ToReal of expr_ast
    | ERealToInt of expr_ast
    | EStrConcat of expr_ast * expr_ast
    | EStrLen of expr_ast
    | EStrUpper of expr_ast
    | EStrLower of expr_ast
    | EStrContains of expr_ast * string
    | ECmp2 of cmp_op * expr_ast * expr_ast
    | ECmp3 of cmp_op * expr_ast * expr_ast
    | EEqMissing of expr_ast * expr_ast
    | EAnd2 of expr_ast * expr_ast
    | EOr2 of expr_ast * expr_ast
    | ENot2 of expr_ast
    | EAnd3 of expr_ast * expr_ast
    | EOr3 of expr_ast * expr_ast
    | ENot3 of expr_ast
    | EIsTrue of expr_ast
    | EIsNull of expr_ast
    | EIsNotNull of expr_ast
    | ECoalesce of expr_ast list
    | EIn of expr_ast * RelColInternal.sql_lit list
    | EInOpaque of expr_ast * int
    | EBetween of expr_ast * expr_ast * expr_ast
    | EUdf of string * expr_ast list

  val astOf : 'a t -> expr_ast
  val exprDepth : 'a t -> int
  val splitAnd : bool t -> bool t list
  val joinAnd : bool t list -> bool t
  val renameExpr : (string * string) list -> 'a t -> 'a t

  val bind : 'a t -> (string -> RelCol.col_data) -> (int -> 'a option)
  val evalToColData : 'a RelCol.col -> 'a t -> (string -> RelCol.col_data) -> int -> RelCol.col_data
  val evalFilterIdxs : bool t -> (string -> RelCol.col_data) -> int -> int vector
  val evalBoolVec : bool t -> (string -> RelCol.col_data) -> int -> bool vector

  datatype agg_kind =
      AggCount
    | AggCountNonNull of RelCol.any_col
    | AggCountDistinct of RelCol.any_col
    | AggSum of RelCol.any_col
    | AggSumInt of RelCol.any_col
    | AggSumInt64 of RelCol.any_col
    | AggSumExpr of real expr
    | AggSumIntExpr of int expr
    | AggMean of RelCol.any_col
    | AggMeanExpr of real expr
    | AggMin of RelCol.any_col
    | AggMax of RelCol.any_col
    | AggStd of RelCol.any_col
    | AggVar of RelCol.any_col
    | AggMedian of RelCol.any_col
    | AggQuantile of RelCol.any_col * real
    | AggFirst of RelCol.any_col
    | AggLast of RelCol.any_col
    | AggCollect of RelCol.any_col
    | AggThe of RelCol.any_col
    | AggFold of RelCol.any_col
    | AggFoldExpr of FdSet.attr_set
    | AggFilter of bool expr * agg
    | AggGrouping of RelCol.any_col list

  val aggKind : agg -> agg_kind
  val aggDeps : agg -> FdSet.attr_set
  val aggIsPushable : agg -> bool
  val aggIsDecomposable : agg -> bool
  val showAgg : agg -> string
  val evalAgg : agg -> (string -> RelCol.col_data) -> int -> int vector vector -> FdSet.attr_set vector option -> RelCol.col_data
  val evalGroupingBitmask : RelCol.any_col list * FdSet.attr_set -> int

  datatype null_order = NullsFirst | NullsLast
  datatype sort_dir = Asc | Desc
  val sortInfo : sort_spec -> {col : RelCol.any_col, dir : sort_dir, nulls : null_order}
  val showSort : sort_spec -> string

  datatype 'k asof_kind =
      AsofBackward
    | AsofForward
    | AsofNearest of ('k * 'k -> real)
  val asofInfo : 'k asof_dir -> {kind : 'k asof_kind, tolerance : ('k * 'k -> bool) option}

  datatype win_kind =
      WinRowNumber
    | WinRank
    | WinDenseRank
    | WinNtile of int
    | WinPercentRank
    | WinCumeDist
    | WinLag of {src : RelCol.any_col, offset : int}
    | WinLead of {src : RelCol.any_col, offset : int}
    | WinCumsum of RelCol.any_col
    | WinCumsumInt of RelCol.any_col
    | WinCumprod of RelCol.any_col
    | WinCummin of RelCol.any_col
    | WinCummax of RelCol.any_col
    | WinRolling of {src : RelCol.any_col, windowSize : int, minPeriods : int, aggOp : rolling_op}
    | WinRollingRange of {src : RelCol.any_col, by : RelCol.any_col, aggOp : rolling_op}

  val winOutCol : win_spec -> RelCol.any_col
  val winKind : win_spec -> win_kind
  val winDeps : win_spec -> FdSet.attr_set
  val winNeedsOrder : win_spec -> bool
  val showWin : win_spec -> string
  val evalWinPartitions : win_spec -> (string -> RelCol.col_data) -> int -> (int * int) vector -> (int * int -> bool) -> RelCol.col_data
end =
struct
  datatype cmp_op = CmpEq | CmpNe | CmpLt | CmpLe | CmpGt | CmpGe
  datatype arith_real_op = RAdd | RSub | RMul | RDiv
  datatype arith_int_op = IAdd | ISub | IMul | IDiv | IMod
  datatype arith_int64_op = I64Add | I64Sub | I64Mul | I64Div

  datatype expr_ast =
      ECol of {name : string, kind : RelCol.col_kind, prismId : int}
    | ELit of RelColInternal.sql_lit
    | EOpaqueLit of string
    | EIf of expr_ast * expr_ast * expr_ast
    | ERealBin of arith_real_op * expr_ast * expr_ast
    | ERealNeg of expr_ast
    | ERealAbs of expr_ast
    | EIntBin of arith_int_op * expr_ast * expr_ast
    | EIntNeg of expr_ast
    | EIntAbs of expr_ast
    | EInt64Bin of arith_int64_op * expr_ast * expr_ast
    | EIntToReal of expr_ast
    | EInt64ToReal of expr_ast
    | ERealToInt of expr_ast
    | EStrConcat of expr_ast * expr_ast
    | EStrLen of expr_ast
    | EStrUpper of expr_ast
    | EStrLower of expr_ast
    | EStrContains of expr_ast * string
    | ECmp2 of cmp_op * expr_ast * expr_ast
    | ECmp3 of cmp_op * expr_ast * expr_ast
    | EEqMissing of expr_ast * expr_ast
    | EAnd2 of expr_ast * expr_ast
    | EOr2 of expr_ast * expr_ast
    | ENot2 of expr_ast
    | EAnd3 of expr_ast * expr_ast
    | EOr3 of expr_ast * expr_ast
    | ENot3 of expr_ast
    | EIsTrue of expr_ast
    | EIsNull of expr_ast
    | EIsNotNull of expr_ast
    | ECoalesce of expr_ast list
    | EIn of expr_ast * RelColInternal.sql_lit list
    | EInOpaque of expr_ast * int
    | EBetween of expr_ast * expr_ast * expr_ast
    | EUdf of string * expr_ast list

  type 'a t = {
    ast : expr_ast,
    depth : int,
    deps : FdSet.attr_set,
    pushable : bool,
    ordHash : 'a OrdHash.t option,
    toSqlLit : ('a -> RelColInternal.sql_lit) option,
    conjExn : exn option,
    compile : (string -> RelCol.col_data) -> (int -> 'a option)
  }

  exception ConjPairExn of bool t * bool t

  type 'a expr = 'a t

  (* ---- AST Inspection Helpers ---- *)

  fun astOf (e : 'a t) : expr_ast = #ast e

  fun exprDepth (e : 'a t) : int = #depth e

  fun deps (e : 'a t) : FdSet.attr_set = #deps e

  fun kindPushable (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KInt => true
    | RelCol.KInt64 => true
    | RelCol.KReal => true
    | RelCol.KBool => true
    | RelCol.KString => true
    | RelCol.KDate => true
    | RelCol.KInstant => false
    | RelCol.KRational => false
    | RelCol.KList _ => false
    | RelCol.KCustom _ => false

  fun isPushable (e : 'a t) : bool = #pushable e

  fun isNonNullLitAst (a : expr_ast) : bool =
    case a of
      ELit RelColInternal.SLNull => false
    | ELit _ => true
    | EOpaqueLit _ => true
    | _ => false

  fun astSelectHints (a : expr_ast) : FdSet.select_hint list =
    case a of
      EAnd2 (x, y) => astSelectHints x @ astSelectHints y
    | EAnd3 (x, y) => astSelectHints x @ astSelectHints y
    | EIsTrue x => astSelectHints x
    | ECmp2 (CmpEq, ECol {name = n1, ...}, ECol {name = n2, ...}) =>
        if n1 = n2 then [] else [FdSet.AttrEq (n1, n2)]
    | ECmp3 (CmpEq, ECol {name = n1, ...}, ECol {name = n2, ...}) =>
        if n1 = n2 then [] else [FdSet.AttrEq (n1, n2)]
    | ECmp2 (CmpEq, ECol {name, ...}, rhs) =>
        if isNonNullLitAst rhs then [FdSet.ConstEq name] else []
    | ECmp2 (CmpEq, lhs, ECol {name, ...}) =>
        if isNonNullLitAst lhs then [FdSet.ConstEq name] else []
    | ECmp3 (CmpEq, ECol {name, ...}, rhs) =>
        if isNonNullLitAst rhs then [FdSet.ConstEq name] else []
    | ECmp3 (CmpEq, lhs, ECol {name, ...}) =>
        if isNonNullLitAst lhs then [FdSet.ConstEq name] else []
    | EIn (ECol {name, ...}, [litVal]) =>
        (case litVal of
           RelColInternal.SLNull => []
         | _ => [FdSet.ConstEq name])
    | _ => []

  fun selectHints (e : bool t) : FdSet.select_hint list = astSelectHints (#ast e)

  fun showSqlLit (l : RelColInternal.sql_lit) : string =
    case l of
      RelColInternal.SLNull => "NULL"
    | RelColInternal.SLInt n => Int.toString n
    | RelColInternal.SLInt64 n => Int64.toString n
    | RelColInternal.SLReal r => #show OrdHash.realTotal r
    | RelColInternal.SLBool b => if b then "true" else "false"
    | RelColInternal.SLStr s => "\"" ^ String.toString s ^ "\""
    | RelColInternal.SLDate d => CalendarFormat.toIsoDate d

  fun showCmpOp (opC : cmp_op) : string =
    case opC of
      CmpEq => "="
    | CmpNe => "<>"
    | CmpLt => "<"
    | CmpLe => "<="
    | CmpGt => ">"
    | CmpGe => ">="

  fun showAst (a : expr_ast) : string =
    case a of
      ECol {name, ...} => name
    | ELit l => showSqlLit l
    | EOpaqueLit s => s
    | EIf (c, t, f) => "if " ^ showAst c ^ " then " ^ showAst t ^ " else " ^ showAst f
    | ERealBin (RAdd, x, y) => "(" ^ showAst x ^ " + " ^ showAst y ^ ")"
    | ERealBin (RSub, x, y) => "(" ^ showAst x ^ " - " ^ showAst y ^ ")"
    | ERealBin (RMul, x, y) => "(" ^ showAst x ^ " * " ^ showAst y ^ ")"
    | ERealBin (RDiv, x, y) => "(" ^ showAst x ^ " / " ^ showAst y ^ ")"
    | ERealNeg x => "(-" ^ showAst x ^ ")"
    | ERealAbs x => "abs(" ^ showAst x ^ ")"
    | EIntBin (IAdd, x, y) => "(" ^ showAst x ^ " + " ^ showAst y ^ ")"
    | EIntBin (ISub, x, y) => "(" ^ showAst x ^ " - " ^ showAst y ^ ")"
    | EIntBin (IMul, x, y) => "(" ^ showAst x ^ " * " ^ showAst y ^ ")"
    | EIntBin (IDiv, x, y) => "(" ^ showAst x ^ " div " ^ showAst y ^ ")"
    | EIntBin (IMod, x, y) => "(" ^ showAst x ^ " mod " ^ showAst y ^ ")"
    | EIntNeg x => "(-" ^ showAst x ^ ")"
    | EIntAbs x => "abs(" ^ showAst x ^ ")"
    | EInt64Bin (I64Add, x, y) => "(" ^ showAst x ^ " + " ^ showAst y ^ ")"
    | EInt64Bin (I64Sub, x, y) => "(" ^ showAst x ^ " - " ^ showAst y ^ ")"
    | EInt64Bin (I64Mul, x, y) => "(" ^ showAst x ^ " * " ^ showAst y ^ ")"
    | EInt64Bin (I64Div, x, y) => "(" ^ showAst x ^ " div " ^ showAst y ^ ")"
    | EIntToReal x => "real(" ^ showAst x ^ ")"
    | EInt64ToReal x => "real64(" ^ showAst x ^ ")"
    | ERealToInt x => "trunc(" ^ showAst x ^ ")"
    | EStrConcat (x, y) => "(" ^ showAst x ^ " ^ " ^ showAst y ^ ")"
    | EStrLen x => "len(" ^ showAst x ^ ")"
    | EStrUpper x => "upper(" ^ showAst x ^ ")"
    | EStrLower x => "lower(" ^ showAst x ^ ")"
    | EStrContains (x, s) => "contains(" ^ showAst x ^ ", \"" ^ String.toString s ^ "\")"
    | ECmp2 (c, x, y) => "(" ^ showAst x ^ " " ^ showCmpOp c ^ " " ^ showAst y ^ ")"
    | ECmp3 (c, x, y) => "(" ^ showAst x ^ " " ^ showCmpOp c ^ "3 " ^ showAst y ^ ")"
    | EEqMissing (x, y) => "(" ^ showAst x ^ " IS " ^ showAst y ^ ")"
    | EAnd2 (x, y) => "(" ^ showAst x ^ " AND " ^ showAst y ^ ")"
    | EOr2 (x, y) => "(" ^ showAst x ^ " OR " ^ showAst y ^ ")"
    | ENot2 x => "NOT(" ^ showAst x ^ ")"
    | EAnd3 (x, y) => "(" ^ showAst x ^ " AND3 " ^ showAst y ^ ")"
    | EOr3 (x, y) => "(" ^ showAst x ^ " OR3 " ^ showAst y ^ ")"
    | ENot3 x => "NOT3(" ^ showAst x ^ ")"
    | EIsTrue x => "isTrue(" ^ showAst x ^ ")"
    | EIsNull x => "(" ^ showAst x ^ " IS NULL)"
    | EIsNotNull x => "(" ^ showAst x ^ " IS NOT NULL)"
    | ECoalesce xs => "coalesce(" ^ String.concatWith ", " (List.map showAst xs) ^ ")"
    | EIn (x, ls) => "(" ^ showAst x ^ " IN [" ^ String.concatWith ", " (List.map showSqlLit ls) ^ "])"
    | EInOpaque (x, n) => "(" ^ showAst x ^ " IN <" ^ Int.toString n ^ ">)"
    | EBetween (x, lo, hi) => "(" ^ showAst x ^ " BETWEEN " ^ showAst lo ^ " AND " ^ showAst hi ^ ")"
    | EUdf (tag, xs) => tag ^ "(" ^ String.concatWith ", " (List.map showAst xs) ^ ")"

  fun showExpr (e : 'a t) : string = showAst (#ast e)

  fun renameAst (findName : string -> string) (a : expr_ast) : expr_ast =
    let
      val r = renameAst findName
    in
      case a of
        ECol {name, kind, prismId} => ECol {name = findName name, kind = kind, prismId = prismId}
      | ELit _ => a
      | EOpaqueLit _ => a
      | EIf (c, t, f) => EIf (r c, r t, r f)
      | ERealBin (opR, x, y) => ERealBin (opR, r x, r y)
      | ERealNeg x => ERealNeg (r x)
      | ERealAbs x => ERealAbs (r x)
      | EIntBin (opI, x, y) => EIntBin (opI, r x, r y)
      | EIntNeg x => EIntNeg (r x)
      | EIntAbs x => EIntAbs (r x)
      | EInt64Bin (opI, x, y) => EInt64Bin (opI, r x, r y)
      | EIntToReal x => EIntToReal (r x)
      | EInt64ToReal x => EInt64ToReal (r x)
      | ERealToInt x => ERealToInt (r x)
      | EStrConcat (x, y) => EStrConcat (r x, r y)
      | EStrLen x => EStrLen (r x)
      | EStrUpper x => EStrUpper (r x)
      | EStrLower x => EStrLower (r x)
      | EStrContains (x, s) => EStrContains (r x, s)
      | ECmp2 (opC, x, y) => ECmp2 (opC, r x, r y)
      | ECmp3 (opC, x, y) => ECmp3 (opC, r x, r y)
      | EEqMissing (x, y) => EEqMissing (r x, r y)
      | EAnd2 (x, y) => EAnd2 (r x, r y)
      | EOr2 (x, y) => EOr2 (r x, r y)
      | ENot2 x => ENot2 (r x)
      | EAnd3 (x, y) => EAnd3 (r x, r y)
      | EOr3 (x, y) => EOr3 (r x, r y)
      | ENot3 x => ENot3 (r x)
      | EIsTrue x => EIsTrue (r x)
      | EIsNull x => EIsNull (r x)
      | EIsNotNull x => EIsNotNull (r x)
      | ECoalesce xs => ECoalesce (List.map r xs)
      | EIn (x, ls) => EIn (r x, ls)
      | EInOpaque (x, n) => EInOpaque (r x, n)
      | EBetween (x, lo, hi) => EBetween (r x, r lo, r hi)
      | EUdf (tag, xs) => EUdf (tag, List.map r xs)
    end

  fun renameDepsSet (findFwd : string -> string, ds : FdSet.attr_set) : FdSet.attr_set =
    FdSet.setFromList (List.map findFwd (FdSet.setToList ds))

  fun renameBoolWith (findFwd : string -> string) (b : bool t) : bool t =
    {
      ast = renameAst findFwd (#ast b),
      depth = #depth b,
      deps = renameDepsSet (findFwd, #deps b),
      pushable = #pushable b,
      ordHash = #ordHash b,
      toSqlLit = #toSqlLit b,
      conjExn =
        (case #conjExn b of
           SOME (ConjPairExn (x, y)) =>
             SOME (ConjPairExn (renameBoolWith findFwd x, renameBoolWith findFwd y))
         | _ => NONE),
      compile = fn lookupCol => #compile b (fn nm => lookupCol (findFwd nm))
    }

  fun renameExpr (mapping : (string * string) list) (e : 'a t) : 'a t =
    if List.null mapping then e
    else
      let
        val fwd = StringTable.new (List.length mapping * 2 + 4)
        val () =
          List.app (fn (oldN, newN) => StringTable.insert (fwd, oldN, newN)) mapping
        fun findFwd nm = case StringTable.find (fwd, nm) of SOME x => x | NONE => nm
      in
        {
          ast = renameAst findFwd (#ast e),
          depth = #depth e,
          deps = renameDepsSet (findFwd, #deps e),
          pushable = #pushable e,
          ordHash = #ordHash e,
          toSqlLit = #toSqlLit e,
          conjExn =
            (case #conjExn e of
               SOME (ConjPairExn (a, b)) =>
                 SOME (ConjPairExn (renameBoolWith findFwd a, renameBoolWith findFwd b))
             | _ => NONE),
          compile = fn lookupCol => #compile e (fn nm => lookupCol (findFwd nm))
        }
      end

  (* ---- Constructors ---- *)

  fun col (c : 'a RelCol.col) : 'a t =
    {
      ast = ECol {name = RelCol.name c, kind = RelCol.kind c, prismId = RelCol.prismId c},
      depth = 1,
      deps = FdSet.setFromList [RelCol.name c],
      pushable = kindPushable (RelCol.kind c),
      ordHash = SOME (RelCol.ordHash c),
      toSqlLit = RelColInternal.toSqlLitFn c,
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val d = lookupCol (RelCol.name c)
        in
          RelColInternal.fastGetOpt c d
        end
    }

  fun lit (x : 'a) : 'a t =
    {
      ast = EOpaqueLit "<lit>",
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = false,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME x
    }

  fun litTyped (w : 'a OrdHash.t, x : 'a) : 'a t =
    {
      ast = EOpaqueLit (#show w x),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = false,
      ordHash = SOME w,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME x
    }

  fun litForCol (c : 'a RelCol.col, x : 'a) : 'a t =
    let
      val w = RelCol.ordHash c
      val sqlOpt = RelColInternal.toSqlLitFn c
      val ast =
        case sqlOpt of
          SOME f => ELit (f x)
        | NONE => EOpaqueLit (#show w x)
    in
      {
        ast = ast,
        depth = 1,
        deps = FdSet.setEmpty,
        pushable = Option.isSome sqlOpt,
        ordHash = SOME w,
        toSqlLit = sqlOpt,
        conjExn = NONE,
        compile = fn _ => fn _ => SOME x
      }
    end

  fun litInt (n : int) : int t =
    {
      ast = ELit (RelColInternal.SLInt n),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME n
    }

  fun litInt64 (n : Int64.int) : Int64.int t =
    {
      ast = ELit (RelColInternal.SLInt64 n),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.int64,
      toSqlLit = SOME RelColInternal.SLInt64,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME n
    }

  fun litReal (x : real) : real t =
    {
      ast = ELit (RelColInternal.SLReal x),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME x
    }

  fun litBool (b : bool) : bool t =
    {
      ast = ELit (RelColInternal.SLBool b),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME b
    }

  fun litStr (s : string) : string t =
    {
      ast = ELit (RelColInternal.SLStr s),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.string,
      toSqlLit = SOME RelColInternal.SLStr,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME s
    }

  fun litDate (d : CivilDate.t) : CivilDate.t t =
    {
      ast = ELit (RelColInternal.SLDate d),
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = SOME OrdHash.civilDate,
      toSqlLit = SOME RelColInternal.SLDate,
      conjExn = NONE,
      compile = fn _ => fn _ => SOME d
    }

  fun litNull () : 'a t =
    {
      ast = ELit RelColInternal.SLNull,
      depth = 1,
      deps = FdSet.setEmpty,
      pushable = true,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn _ => fn _ => NONE
    }

  fun map (f : 'a -> 'b) (e : 'a t) : 'b t =
    {
      ast = EUdf ("map", [#ast e]),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = false,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME x => SOME (f x) | NONE => NONE end
    }

  fun map2 (f : 'a * 'b -> 'c) (e1 : 'a t, e2 : 'b t) : 'c t =
    {
      ast = EUdf ("map2", [#ast e1, #ast e2]),
      depth = 1 + Int.max (#depth e1, #depth e2),
      deps = FdSet.setUnion (#deps e1, #deps e2),
      pushable = false,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev1 = #compile e1 lookupCol and ev2 = #compile e2 lookupCol
        in
          fn i =>
            case (ev1 i, ev2 i) of
              (SOME x, SOME y) => SOME (f (x, y))
            | _ => NONE
        end
    }

  fun mapOpt (f : 'a option -> 'b option) (e : 'a t) : 'b t =
    {
      ast = EUdf ("mapOpt", [#ast e]),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = false,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => f (ev i) end
    }

  fun map2Opt (f : 'a option * 'b option -> 'c option) (e1 : 'a t, e2 : 'b t) : 'c t =
    {
      ast = EUdf ("map2Opt", [#ast e1, #ast e2]),
      depth = 1 + Int.max (#depth e1, #depth e2),
      deps = FdSet.setUnion (#deps e1, #deps e2),
      pushable = false,
      ordHash = NONE,
      toSqlLit = NONE,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev1 = #compile e1 lookupCol and ev2 = #compile e2 lookupCol
        in fn i => f (ev1 i, ev2 i) end
    }

  fun pickOrd (a : 'a t, b : 'a t) : 'a OrdHash.t option =
    case #ordHash a of SOME w => SOME w | NONE => #ordHash b

  fun pickSql (a : 'a t, b : 'a t) : ('a -> RelColInternal.sql_lit) option =
    case #toSqlLit a of SOME f => SOME f | NONE => #toSqlLit b

  fun ifThenElse (cond : bool t, tExp : 'a t, fExp : 'a t) : 'a t =
    {
      ast = EIf (#ast cond, #ast tExp, #ast fExp),
      depth = 1 + Int.max (#depth cond, Int.max (#depth tExp, #depth fExp)),
      deps = FdSet.setUnion (#deps cond, FdSet.setUnion (#deps tExp, #deps fExp)),
      pushable = #pushable cond andalso #pushable tExp andalso #pushable fExp,
      ordHash = pickOrd (tExp, fExp),
      toSqlLit = pickSql (tExp, fExp),
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val ec = #compile cond lookupCol
          val et = #compile tExp lookupCol
          val ef = #compile fExp lookupCol
        in
          fn i =>
            case ec i of
              SOME true => et i
            | _ => ef i
        end
    }

  (* ---- Numeric, Cast & String Expressions ---- *)

  fun realBin (opR : arith_real_op, f : real * real -> real) (a : real t, b : real t) : real t =
    {
      ast = ERealBin (opR, #ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (f (x, y))
            | _ => NONE
        end
    }

  val add = realBin (RAdd, Real.+)
  val sub = realBin (RSub, Real.-)
  val mul = realBin (RMul, Real.*)
  val divReal = realBin (RDiv, Real./)

  fun neg (a : real t) : real t =
    {
      ast = ERealNeg (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME x => SOME (Real.~ x) | NONE => NONE end
    }

  fun abs (a : real t) : real t =
    {
      ast = ERealAbs (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME x => SOME (Real.abs x) | NONE => NONE end
    }

  fun intBin (opI : arith_int_op, f : int * int -> int) (a : int t, b : int t) : int t =
    {
      ast = EIntBin (opI, #ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (f (x, y))
            | _ => NONE
        end
    }

  val addInt = intBin (IAdd, Int.+)
  val subInt = intBin (ISub, Int.-)
  val mulInt = intBin (IMul, Int.*)
  val divInt = intBin (IDiv, op div)
  val modInt = intBin (IMod, op mod)

  fun negInt (a : int t) : int t =
    {
      ast = EIntNeg (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME x => SOME (Int.~ x) | NONE => NONE end
    }

  fun absInt (a : int t) : int t =
    {
      ast = EIntAbs (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME x => SOME (Int.abs x) | NONE => NONE end
    }

  fun int64Bin (opI : arith_int64_op, f : Int64.int * Int64.int -> Int64.int)
        (a : Int64.int t, b : Int64.int t) : Int64.int t =
    {
      ast = EInt64Bin (opI, #ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.int64,
      toSqlLit = SOME RelColInternal.SLInt64,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (f (x, y))
            | _ => NONE
        end
    }

  val addInt64 = int64Bin (I64Add, Int64.+)
  val subInt64 = int64Bin (I64Sub, Int64.-)
  val mulInt64 = int64Bin (I64Mul, Int64.*)
  val divInt64 = int64Bin (I64Div, Int64.div)

  fun toReal (e : int t) : real t =
    {
      ast = EIntToReal (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME n => SOME (Real.fromInt n) | NONE => NONE end
    }

  fun int64ToReal (e : Int64.int t) : real t =
    {
      ast = EInt64ToReal (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.realTotal,
      toSqlLit = SOME RelColInternal.SLReal,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME n => SOME (Real.fromLargeInt (Int64.toLarge n)) | NONE => NONE end
    }

  fun realToInt (e : real t) : int t =
    {
      ast = ERealToInt (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME x => SOME (Real.trunc x) | NONE => NONE end
    }

  fun strConcat (a : string t, b : string t) : string t =
    {
      ast = EStrConcat (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.string,
      toSqlLit = SOME RelColInternal.SLStr,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (x ^ y)
            | _ => NONE
        end
    }

  fun strLen (e : string t) : int t =
    {
      ast = EStrLen (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.int,
      toSqlLit = SOME RelColInternal.SLInt,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME s => SOME (String.size s) | NONE => NONE end
    }

  fun asciiUpperChar (c : char) : char =
    if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32) else c

  fun asciiLowerChar (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun strUpper (e : string t) : string t =
    {
      ast = EStrUpper (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.string,
      toSqlLit = SOME RelColInternal.SLStr,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME s => SOME (String.map asciiUpperChar s) | NONE => NONE end
    }

  fun strLower (e : string t) : string t =
    {
      ast = EStrLower (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.string,
      toSqlLit = SOME RelColInternal.SLStr,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME s => SOME (String.map asciiLowerChar s) | NONE => NONE end
    }

  fun strContains (e : string t, subStr : string) : bool t =
    {
      ast = EStrContains (#ast e, subStr),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of SOME s => SOME (String.isSubstring subStr s) | NONE => NONE end
    }

  (* ---- 2-Valued & 3-Valued Comparisons and Logic ---- *)

  fun evalCmpOp (opC : cmp_op, ord : order) : bool =
    case opC of
      CmpEq => ord = EQUAL
    | CmpNe => ord <> EQUAL
    | CmpLt => ord = LESS
    | CmpLe => ord <> GREATER
    | CmpGt => ord = GREATER
    | CmpGe => ord <> LESS

  fun requireOrd (a : 'a t, b : 'a t) : 'a * 'a -> order =
    case pickOrd (a, b) of
      SOME w => #compare w
    | NONE => fn _ => raise Fail "RelExpr: comparison requires an OrdHash witness (use col, litTyped, litForCol, or typed lit*)"

  fun cmp2 (opC : cmp_op) (a : 'a t, b : 'a t) : bool t =
    {
      ast = ECmp2 (opC, #ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val ea = #compile a lookupCol
          val eb = #compile b lookupCol
          val cmp = requireOrd (a, b)
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (evalCmpOp (opC, cmp (x, y)))
            | _ => SOME false
        end
    }

  fun cmp3 (opC : cmp_op) (a : 'a t, b : 'a t) : bool t =
    {
      ast = ECmp3 (opC, #ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val ea = #compile a lookupCol
          val eb = #compile b lookupCol
          val cmp = requireOrd (a, b)
        in
          fn i =>
            case (ea i, eb i) of
              (SOME x, SOME y) => SOME (evalCmpOp (opC, cmp (x, y)))
            | _ => NONE
        end
    }

  fun eq p = cmp2 CmpEq p
  fun ne p = cmp2 CmpNe p
  fun lt p = cmp2 CmpLt p
  fun le p = cmp2 CmpLe p
  fun gt p = cmp2 CmpGt p
  fun ge p = cmp2 CmpGe p

  fun eq3 p = cmp3 CmpEq p
  fun ne3 p = cmp3 CmpNe p
  fun lt3 p = cmp3 CmpLt p
  fun le3 p = cmp3 CmpLe p
  fun gt3 p = cmp3 CmpGt p
  fun ge3 p = cmp3 CmpGe p

  fun eqMissing (a : 'a t, b : 'a t) : bool t =
    {
      ast = EEqMissing (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val ea = #compile a lookupCol
          val eb = #compile b lookupCol
          val cmp = requireOrd (a, b)
        in
          fn i =>
            case (ea i, eb i) of
              (NONE, NONE) => SOME true
            | (SOME x, SOME y) => SOME (cmp (x, y) = EQUAL)
            | _ => SOME false
        end
    }

  fun andb (a : bool t, b : bool t) : bool t =
    {
      ast = EAnd2 (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = SOME (ConjPairExn (a, b)),
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case ea i of
              SOME true => (case eb i of SOME true => SOME true | _ => SOME false)
            | _ => SOME false
        end
    }

  fun orb (a : bool t, b : bool t) : bool t =
    {
      ast = EOr2 (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case ea i of
              SOME true => SOME true
            | _ => (case eb i of SOME true => SOME true | _ => SOME false)
        end
    }

  fun notb (a : bool t) : bool t =
    {
      ast = ENot2 (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME true => SOME false | _ => SOME true end
    }

  fun and3 (a : bool t, b : bool t) : bool t =
    {
      ast = EAnd3 (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = SOME (ConjPairExn (a, b)),
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case ea i of
              SOME false => SOME false
            | SOME true => eb i
            | NONE =>
                (case eb i of
                   SOME false => SOME false
                 | _ => NONE)
        end
    }

  fun or3 (a : bool t, b : bool t) : bool t =
    {
      ast = EOr3 (#ast a, #ast b),
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in
          fn i =>
            case ea i of
              SOME true => SOME true
            | SOME false => eb i
            | NONE =>
                (case eb i of
                   SOME true => SOME true
                 | _ => NONE)
        end
    }

  fun not3 (a : bool t) : bool t =
    {
      ast = ENot3 (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in
          fn i =>
            case ea i of
              SOME b => SOME (not b)
            | NONE => NONE
        end
    }

  fun isTrue (a : bool t) : bool t =
    {
      ast = EIsTrue (#ast a),
      depth = 1 + #depth a,
      deps = #deps a,
      pushable = #pushable a,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn =
        (case #conjExn a of
           SOME (ConjPairExn (x, y)) => SOME (ConjPairExn (isTrue x, isTrue y))
         | _ => NONE),
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol
        in fn i => case ea i of SOME true => SOME true | _ => SOME false end
    }

  fun isNull (e : 'a t) : bool t =
    {
      ast = EIsNull (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of NONE => SOME true | SOME _ => SOME false end
    }

  fun isNotNull (e : 'a t) : bool t =
    {
      ast = EIsNotNull (#ast e),
      depth = 1 + #depth e,
      deps = #deps e,
      pushable = #pushable e,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ev = #compile e lookupCol
        in fn i => case ev i of NONE => SOME false | SOME _ => SOME true end
    }

  fun coalesce (a : 'a t, b : 'a t) : 'a t =
    {
      ast = ECoalesce [#ast a, #ast b],
      depth = 1 + Int.max (#depth a, #depth b),
      deps = FdSet.setUnion (#deps a, #deps b),
      pushable = #pushable a andalso #pushable b,
      ordHash = pickOrd (a, b),
      toSqlLit = pickSql (a, b),
      conjExn = NONE,
      compile = fn lookupCol =>
        let val ea = #compile a lookupCol and eb = #compile b lookupCol
        in fn i => case ea i of SOME v => SOME v | NONE => eb i end
    }

  fun coalesceList (es : 'a t list) : 'a t =
    let
      fun findOrd [] = NONE
        | findOrd (e :: rest) = case #ordHash e of SOME w => SOME w | NONE => findOrd rest
      fun findSql [] = NONE
        | findSql (e :: rest) = case #toSqlLit e of SOME f => SOME f | NONE => findSql rest
    in
      {
        ast = ECoalesce (List.map #ast es),
        depth = 1 + List.foldl (fn (e, m) => Int.max (m, #depth e)) 0 es,
        deps = List.foldl (fn (e, acc) => FdSet.setUnion (#deps e, acc)) FdSet.setEmpty es,
        pushable = List.all #pushable es,
        ordHash = findOrd es,
        toSqlLit = findSql es,
        conjExn = NONE,
        compile = fn lookupCol =>
          let val evs = List.map (fn e => #compile e lookupCol) es
          in
            fn i =>
              let
                fun go [] = NONE
                  | go (ev :: rest) = case ev i of SOME v => SOME v | NONE => go rest
              in
                go evs
              end
          end
      }
    end

  fun isIn (e : 'a t, xs : 'a list) : bool t =
    let
      val (ast, pushable) =
        case #toSqlLit e of
          SOME f => (EIn (#ast e, List.map f xs), #pushable e)
        | NONE => (EInOpaque (#ast e, List.length xs), false)
    in
      {
        ast = ast,
        depth = 1 + #depth e,
        deps = #deps e,
        pushable = pushable,
        ordHash = SOME OrdHash.bool,
        toSqlLit = SOME RelColInternal.SLBool,
        conjExn = NONE,
        compile = fn lookupCol =>
          let
            val ev = #compile e lookupCol
          in
            if List.null xs then
              fn _ => SOME false
            else
              let
                val cmp =
                  case #ordHash e of
                    SOME w => #compare w
                  | NONE => fn _ => raise Fail "RelExpr.isIn: comparison requires an OrdHash witness"
                val m = List.length xs
              in
                if m > 8 then
                  let
                    val sortedVec = Vector.fromList (ListSort.sortUnique cmp xs)
                  in
                    fn i =>
                      case ev i of
                        NONE => SOME false
                      | SOME v => SOME (Option.isSome (BinarySearch.find cmp (sortedVec, v)))
                  end
                else
                  fn i =>
                    case ev i of
                      NONE => SOME false
                    | SOME v => SOME (List.exists (fn x => cmp (v, x) = EQUAL) xs)
              end
          end
      }
    end

  fun between (e : 'a t, lo : 'a t, hi : 'a t) : bool t =
    {
      ast = EBetween (#ast e, #ast lo, #ast hi),
      depth = 1 + Int.max (#depth e, Int.max (#depth lo, #depth hi)),
      deps = FdSet.setUnion (#deps e, FdSet.setUnion (#deps lo, #deps hi)),
      pushable = #pushable e andalso #pushable lo andalso #pushable hi,
      ordHash = SOME OrdHash.bool,
      toSqlLit = SOME RelColInternal.SLBool,
      conjExn = NONE,
      compile = fn lookupCol =>
        let
          val ev = #compile e lookupCol
          val elo = #compile lo lookupCol
          val ehi = #compile hi lookupCol
          val cmp =
            case #ordHash e of
              SOME w => #compare w
            | NONE =>
                case pickOrd (lo, hi) of
                  SOME w => #compare w
                | NONE => fn _ => raise Fail "RelExpr.between: comparison requires an OrdHash witness"
        in
          fn i =>
            case (ev i, elo i, ehi i) of
              (SOME v, SOME l, SOME h) =>
                SOME (cmp (v, l) <> LESS andalso cmp (v, h) <> GREATER)
            | _ => SOME false
        end
    }

  (* ---- Splitting & Evaluation ---- *)

  fun splitAnd (e : bool t) : bool t list =
    case #conjExn e of
      SOME (ConjPairExn (a, b)) => splitAnd a @ splitAnd b
    | _ => [e]

  fun bind (e : 'a t) (lookupCol : string -> RelCol.col_data) : int -> 'a option =
    #compile e lookupCol

  fun evalToColData (outCol : 'a RelCol.col) (e : 'a t)
        (lookupCol : string -> RelCol.col_data) (n : int) : RelCol.col_data =
    let
      val ev = #compile e lookupCol
    in
      RelCol.tabulateOpt outCol n ev
    end

  fun evalFilterIdxs (pred : bool t) (lookupCol : string -> RelCol.col_data) (n : int) : int vector =
    let
      val ev = #compile pred lookupCol
      val dyn = DynArray.new (Int.min (n, 64), 0)
      fun loop i =
        if i >= n then ()
        else
          (case ev i of
             SOME true => DynArray.push (dyn, i)
           | _ => ();
           loop (i + 1))
      val () = loop 0
    in
      DynArray.toVector dyn
    end

  fun evalBoolVec (pred : bool t) (lookupCol : string -> RelCol.col_data) (n : int) : bool vector =
    let
      val ev = #compile pred lookupCol
    in
      Vector.tabulate (n, fn i =>
        case ev i of
          SOME true => true
        | _ => false)
    end

  (* ---- Ops ---- *)

  structure Ops =
  struct
    val +~ = add
    val -~ = sub
    val *~ = mul
    val /~ = divReal
    val >~ = gt
    val <~ = lt
    val >=~ = ge
    val <=~ = le
    val =~ = eq
    val <>~ = ne
    val &&~ = andb
    val ||~ = orb
    val !~ = notb
  end

  (* ---- Aggregates ---- *)

  datatype agg_kind =
      AggCount
    | AggCountNonNull of RelCol.any_col
    | AggCountDistinct of RelCol.any_col
    | AggSum of RelCol.any_col
    | AggSumInt of RelCol.any_col
    | AggSumInt64 of RelCol.any_col
    | AggSumExpr of real expr
    | AggSumIntExpr of int expr
    | AggMean of RelCol.any_col
    | AggMeanExpr of real expr
    | AggMin of RelCol.any_col
    | AggMax of RelCol.any_col
    | AggStd of RelCol.any_col
    | AggVar of RelCol.any_col
    | AggMedian of RelCol.any_col
    | AggQuantile of RelCol.any_col * real
    | AggFirst of RelCol.any_col
    | AggLast of RelCol.any_col
    | AggCollect of RelCol.any_col
    | AggThe of RelCol.any_col
    | AggFold of RelCol.any_col
    | AggFoldExpr of FdSet.attr_set
    | AggFilter of bool expr * agg
    | AggGrouping of RelCol.any_col list

  and agg = AggSpec of {
    out : RelCol.any_col,
    kind : agg_kind,
    deps : FdSet.attr_set,
    pushable : bool,
    decomposable : bool,
    eval : (string -> RelCol.col_data) -> int -> int vector vector -> FdSet.attr_set vector option -> RelCol.col_data
  }

  fun aggKind (AggSpec r) = #kind r
  fun aggDeps (AggSpec r) = #deps r
  fun aggIsPushable (AggSpec r) = #pushable r
  fun aggIsDecomposable (AggSpec r) = #decomposable r
  fun evalAgg (AggSpec r) = #eval r

  fun evalGroupingBitmask (cols : RelCol.any_col list, active : FdSet.attr_set) : int =
    List.foldl
      (fn (c, acc) =>
         let val bit = if FdSet.setMember (active, RelCol.anyName c) then 0 else 1
         in acc * 2 + bit end)
      0
      cols

  fun showAgg (AggSpec r) : string =
    let
      val outName = RelCol.anyName (#out r)
      fun named opName s = outName ^ " := " ^ opName ^ "(" ^ s ^ ")"
    in
      case #kind r of
        AggCount => named "COUNT" "*"
      | AggCountNonNull c => named "COUNT" (RelCol.anyName c)
      | AggCountDistinct c => named "COUNT_DISTINCT" (RelCol.anyName c)
      | AggSum c => named "SUM" (RelCol.anyName c)
      | AggSumInt c => named "SUM_INT" (RelCol.anyName c)
      | AggSumInt64 c => named "SUM_INT64" (RelCol.anyName c)
      | AggSumExpr e => named "SUM" (showExpr e)
      | AggSumIntExpr e => named "SUM_INT" (showExpr e)
      | AggMean c => named "MEAN" (RelCol.anyName c)
      | AggMeanExpr e => named "MEAN" (showExpr e)
      | AggMin c => named "MIN" (RelCol.anyName c)
      | AggMax c => named "MAX" (RelCol.anyName c)
      | AggStd c => named "STD" (RelCol.anyName c)
      | AggVar c => named "VAR" (RelCol.anyName c)
      | AggMedian c => named "MEDIAN" (RelCol.anyName c)
      | AggQuantile (c, q) => named ("QUANTILE@" ^ Real.toString q) (RelCol.anyName c)
      | AggFirst c => named "FIRST" (RelCol.anyName c)
      | AggLast c => named "LAST" (RelCol.anyName c)
      | AggCollect c => named "COLLECT" (RelCol.anyName c)
      | AggThe c => named "THE" (RelCol.anyName c)
      | AggFold c => named "FOLD" (RelCol.anyName c)
      | AggFoldExpr _ => named "FOLD_EXPR" "<expr>"
      | AggFilter (p, inner) => showAgg inner ^ " FILTER(" ^ showExpr p ^ ")"
      | AggGrouping cs => named "GROUPING" (String.concatWith ", " (List.map RelCol.anyName cs))
    end

  (* ---- Aggregate Evaluators ---- *)

  fun countNonNullInGroup (d : RelCol.col_data, idxs : int vector) : int =
    let
      val m = Vector.length idxs
      fun loop (k, acc) =
        if k >= m then acc
        else
          let val r = Vector.sub (idxs, k)
          in loop (k + 1, if RelCol.isNullAt (d, r) then acc else acc + 1) end
    in
      loop (0, 0)
    end

  fun countDistinctInGroup (d : RelCol.col_data, idxs : int vector) : int =
    let
      val m = Vector.length idxs
      val dyn = DynArray.new (Int.min (m, 16), 0)
      fun collect k =
        if k >= m then ()
        else
          let val r = Vector.sub (idxs, k)
          in
            if RelCol.isNullAt (d, r) then () else DynArray.push (dyn, r);
            collect (k + 1)
          end
      val () = collect 0
      val kLen = DynArray.length dyn
    in
      if kLen <= 1 then kLen
      else
        let
          val arr = Array.tabulate (kLen, fn i => DynArray.sub (dyn, i))
          val () = ArraySort.sort (fn (r1, r2) => RelColInternal.cmpAt (d, r1, r2)) arr
          fun countUnique (i, acc) =
            if i >= kLen then acc
            else if RelColInternal.cmpAt (d, Array.sub (arr, i - 1), Array.sub (arr, i)) <> EQUAL then
              countUnique (i + 1, acc + 1)
            else
              countUnique (i + 1, acc)
        in
          countUnique (1, 1)
        end
    end

  fun evalPickExtremum (out : RelCol.any_col, src : RelCol.any_col, isMax : bool)
        (lookupCol : string -> RelCol.col_data) (_ : int) (groups : int vector vector)
        (_ : FdSet.attr_set vector option) : RelCol.col_data =
    let
      val d = lookupCol (RelCol.anyName src)
      val _ =
        if RelColInternal.anyMatchesData (src, d) then ()
        else raise RelCol.TypeMismatch ("TypeMismatch in min/max on column '" ^ RelCol.anyName src ^ "'")
      val ng = Vector.length groups
      val picks =
        Vector.tabulate (ng, fn g =>
          let
            val idxs = Vector.sub (groups, g)
            val m = Vector.length idxs
            fun findFirst k =
              if k >= m then ~1
              else
                let val r = Vector.sub (idxs, k)
                in if RelCol.isNullAt (d, r) then findFirst (k + 1) else r end
            val best0 = findFirst 0
          in
            if best0 < 0 then ~1
            else
              let
                fun scan (k, best) =
                  if k >= m then best
                  else
                    let val r = Vector.sub (idxs, k)
                    in
                      if RelCol.isNullAt (d, r) then scan (k + 1, best)
                      else
                        let val ord = RelColInternal.cmpAt (d, r, best)
                        in
                          if (isMax andalso ord = GREATER) orelse (not isMax andalso ord = LESS) then
                            scan (k + 1, r)
                          else
                            scan (k + 1, best)
                        end
                    end
              in
                scan (0, best0)
              end
          end)
    in
      RelColInternal.renameData (RelColInternal.gather (d, picks), RelCol.anyName out)
    end

  fun evalPickFirstLast (out : RelCol.any_col, src : RelCol.any_col, isLast : bool)
        (lookupCol : string -> RelCol.col_data) (_ : int) (groups : int vector vector)
        (_ : FdSet.attr_set vector option) : RelCol.col_data =
    let
      val d = lookupCol (RelCol.anyName src)
      val _ =
        if RelColInternal.anyMatchesData (src, d) then ()
        else raise RelCol.TypeMismatch ("TypeMismatch in first/last on column '" ^ RelCol.anyName src ^ "'")
      val ng = Vector.length groups
      val picks =
        Vector.tabulate (ng, fn g =>
          let
            val idxs = Vector.sub (groups, g)
            val m = Vector.length idxs
            fun fwd k =
              if k >= m then ~1
              else let val r = Vector.sub (idxs, k) in if RelCol.isNullAt (d, r) then fwd (k + 1) else r end
            fun bwd k =
              if k < 0 then ~1
              else let val r = Vector.sub (idxs, k) in if RelCol.isNullAt (d, r) then bwd (k - 1) else r end
          in
            if isLast then bwd (m - 1) else fwd 0
          end)
    in
      RelColInternal.renameData (RelColInternal.gather (d, picks), RelCol.anyName out)
    end

  fun evalTheCol (out : RelCol.any_col, src : RelCol.any_col)
        (lookupCol : string -> RelCol.col_data) (_ : int) (groups : int vector vector)
        (_ : FdSet.attr_set vector option) : RelCol.col_data =
    let
      val d = lookupCol (RelCol.anyName src)
      val _ =
        if RelColInternal.anyMatchesData (src, d) then ()
        else raise RelCol.TypeMismatch ("TypeMismatch in Agg.the on column '" ^ RelCol.anyName src ^ "'")
      val ng = Vector.length groups
      val picks =
        Vector.tabulate (ng, fn g =>
          let
            val idxs = Vector.sub (groups, g)
            val m = Vector.length idxs
            fun findFirstPair k =
              if k >= m then NONE
              else let val r = Vector.sub (idxs, k) in if RelCol.isNullAt (d, r) then findFirstPair (k + 1) else SOME (k, r) end
          in
            case findFirstPair 0 of
              NONE => ~1
            | SOME (k0, r0) =>
                let
                  fun check k =
                    if k >= m then r0
                    else
                      let val r = Vector.sub (idxs, k)
                      in
                        if RelCol.isNullAt (d, r) then check (k + 1)
                        else if RelColInternal.cmpAt (d, r0, r) = EQUAL then check (k + 1)
                        else raise Domain
                      end
                in
                  check (k0 + 1)
                end
          end)
    in
      RelColInternal.renameData (RelColInternal.gather (d, picks), RelCol.anyName out)
    end

  structure Agg =
  struct
    type spec = agg

    fun outCol (AggSpec r) : RelCol.any_col = #out r

    fun count (out : int RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggCount,
        deps = FdSet.setEmpty,
        pushable = true,
        decomposable = true,
        eval = fn _ => fn _ => fn groups => fn _ =>
          RelCol.tabulate out (Vector.length groups) (fn g => Vector.length (Vector.sub (groups, g)))
      }

    fun countNonNull (out : int RelCol.col, src : RelCol.any_col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggCountNonNull src,
        deps = FdSet.setFromList [RelCol.anyName src],
        pushable = kindPushable (RelCol.anyKind src),
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.anyName src)
            val _ =
              if RelColInternal.anyMatchesData (src, d) then ()
              else raise RelCol.TypeMismatch ("TypeMismatch in countNonNull on '" ^ RelCol.anyName src ^ "'")
          in
            RelCol.tabulate out (Vector.length groups) (fn g => countNonNullInGroup (d, Vector.sub (groups, g)))
          end
      }

    fun countDistinct (out : int RelCol.col, src : RelCol.any_col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggCountDistinct src,
        deps = FdSet.setFromList [RelCol.anyName src],
        pushable = kindPushable (RelCol.anyKind src),
        decomposable = false,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.anyName src)
            val _ =
              if RelColInternal.anyMatchesData (src, d) then ()
              else raise RelCol.TypeMismatch ("TypeMismatch in countDistinct on '" ^ RelCol.anyName src ^ "'")
          in
            RelCol.tabulate out (Vector.length groups) (fn g => countDistinctInGroup (d, Vector.sub (groups, g)))
          end
      }

    fun sum (out : real RelCol.col, src : real RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggSum (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = kindPushable (RelCol.kind src),
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getR = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME acc)
                  else
                    case getR (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0.0, 0)
              end)
          end
      }

    fun sumInt (out : int RelCol.col, src : int RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggSumInt (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = kindPushable (RelCol.kind src),
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getI = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME acc)
                  else
                    case getI (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0, 0)
              end)
          end
      }

    fun sumInt64 (out : Int64.int RelCol.col, src : Int64.int RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggSumInt64 (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = kindPushable (RelCol.kind src),
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getI = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc : Int64.int, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME acc)
                  else
                    case getI (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, Int64.+ (acc, x), cnt + 1)
              in
                go (0, 0 : Int64.int, 0)
              end)
          end
      }

    fun sumExpr (out : real RelCol.col) (e : real expr) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggSumExpr e,
        deps = deps e,
        pushable = isPushable e,
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val ev = bind e lookupCol
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME acc)
                  else
                    case ev (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0.0, 0)
              end)
          end
      }

    fun sumIntExpr (out : int RelCol.col) (e : int expr) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggSumIntExpr e,
        deps = deps e,
        pushable = isPushable e,
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val ev = bind e lookupCol
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME acc)
                  else
                    case ev (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0, 0)
              end)
          end
      }

    fun mean (out : real RelCol.col, src : real RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggMean (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = kindPushable (RelCol.kind src),
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getR = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME (acc / Real.fromInt cnt))
                  else
                    case getR (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0.0, 0)
              end)
          end
      }

    fun meanExpr (out : real RelCol.col) (e : real expr) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggMeanExpr e,
        deps = deps e,
        pushable = isPushable e,
        decomposable = true,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val ev = bind e lookupCol
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              let
                val idxs = Vector.sub (groups, g)
                val m = Vector.length idxs
                fun go (k, acc, cnt) =
                  if k >= m then (if cnt = 0 then NONE else SOME (acc / Real.fromInt cnt))
                  else
                    case ev (Vector.sub (idxs, k)) of
                      NONE => go (k + 1, acc, cnt)
                    | SOME x => go (k + 1, acc + x, cnt + 1)
              in
                go (0, 0.0, 0)
              end)
          end
      }

    fun min (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val outA = RelCol.any out
        val srcA = RelCol.any src
        val _ =
          if RelCol.anyPrismId outA <> RelCol.anyPrismId srcA then
            raise RelCol.TypeMismatch "Agg.min: output column type must match source column"
          else ()
      in
        AggSpec {
          out = outA,
          kind = AggMin srcA,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = kindPushable (RelCol.kind src),
          decomposable = true,
          eval = evalPickExtremum (outA, srcA, false)
        }
      end

    fun max (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val outA = RelCol.any out
        val srcA = RelCol.any src
        val _ =
          if RelCol.anyPrismId outA <> RelCol.anyPrismId srcA then
            raise RelCol.TypeMismatch "Agg.max: output column type must match source column"
          else ()
      in
        AggSpec {
          out = outA,
          kind = AggMax srcA,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = kindPushable (RelCol.kind src),
          decomposable = true,
          eval = evalPickExtremum (outA, srcA, true)
        }
      end

    fun welfordGroup (getR : int -> real option, idxs : int vector) : (int * real) option =
      let
        val m = Vector.length idxs
        fun go (k, cnt, meanV, m2) =
          if k >= m then (if cnt < 2 then NONE else SOME (cnt, m2 / Real.fromInt (cnt - 1)))
          else
            case getR (Vector.sub (idxs, k)) of
              NONE => go (k + 1, cnt, meanV, m2)
            | SOME x =>
                let
                  val cnt' = cnt + 1
                  val delta = x - meanV
                  val mean' = meanV + delta / Real.fromInt cnt'
                  val delta2 = x - mean'
                in
                  go (k + 1, cnt', mean', m2 + delta * delta2)
                end
      in
        go (0, 0, 0.0, 0.0)
      end

    fun var (out : real RelCol.col, src : real RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggVar (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = false,
        decomposable = false,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getR = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              case welfordGroup (getR, Vector.sub (groups, g)) of
                NONE => NONE
              | SOME (_, v) => SOME v)
          end
      }

    fun std (out : real RelCol.col, src : real RelCol.col) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggStd (RelCol.any src),
        deps = FdSet.setFromList [RelCol.name src],
        pushable = false,
        decomposable = false,
        eval = fn lookupCol => fn _ => fn groups => fn _ =>
          let
            val d = lookupCol (RelCol.name src)
            val getR = RelColInternal.fastGetOpt src d
          in
            RelCol.tabulateOpt out (Vector.length groups) (fn g =>
              case welfordGroup (getR, Vector.sub (groups, g)) of
                NONE => NONE
              | SOME (_, v) => SOME (if Real.isNan v then v else Math.sqrt (if v < 0.0 then 0.0 else v)))
          end
      }

    fun evalQuantileImpl (out : real RelCol.col, src : real RelCol.col, q : real, kindTag : agg_kind) : spec =
      let
        val _ = if q < 0.0 orelse q > 1.0 orelse Real.isNan q then raise Domain else ()
      in
        AggSpec {
          out = RelCol.any out,
          kind = kindTag,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = fn lookupCol => fn _ => fn groups => fn _ =>
            let
              val d = lookupCol (RelCol.name src)
              val getR = RelColInternal.fastGetOpt src d
              val cmpReal = #compare OrdHash.realTotal
            in
              RelCol.tabulateOpt out (Vector.length groups) (fn g =>
                let
                  val idxs = Vector.sub (groups, g)
                  val m = Vector.length idxs
                  val dyn = DynArray.new (Int.min (m, 16), 0.0)
                  fun fill k =
                    if k >= m then ()
                    else
                      (case getR (Vector.sub (idxs, k)) of
                         NONE => ()
                       | SOME x => DynArray.push (dyn, x);
                       fill (k + 1))
                  val () = fill 0
                  val n = DynArray.length dyn
                in
                  if n = 0 then NONE
                  else if n = 1 then SOME (DynArray.sub (dyn, 0))
                  else
                    let
                      val arr = Array.tabulate (n, fn i => DynArray.sub (dyn, i))
                      val () = ArraySort.sort cmpReal arr
                      val pos = q * Real.fromInt (n - 1)
                      val lo = Int.max (0, Int.min (n - 1, Real.floor pos))
                      val hi = Int.max (0, Int.min (n - 1, Real.ceil pos))
                    in
                      if lo = hi then SOME (Array.sub (arr, lo))
                      else
                        let
                          val vlo = Array.sub (arr, lo)
                          val vhi = Array.sub (arr, hi)
                          val frac = pos - Real.fromInt lo
                        in
                          if Real.== (vlo, vhi) then SOME vlo
                          else
                            let val diff = vhi - vlo
                            in
                              if Real.isFinite diff then SOME (vlo + frac * diff)
                              else SOME ((1.0 - frac) * vlo + frac * vhi)
                            end
                        end
                    end
                end)
            end
        }
      end

    fun quantile (out : real RelCol.col, src : real RelCol.col, q : real) : spec =
      evalQuantileImpl (out, src, q, AggQuantile (RelCol.any src, q))

    fun median (out : real RelCol.col, src : real RelCol.col) : spec =
      evalQuantileImpl (out, src, 0.5, AggMedian (RelCol.any src))

    fun first (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val outA = RelCol.any out
        val srcA = RelCol.any src
        val _ =
          if RelCol.anyPrismId outA <> RelCol.anyPrismId srcA then
            raise RelCol.TypeMismatch "Agg.first: output column type must match source column"
          else ()
      in
        AggSpec {
          out = outA,
          kind = AggFirst srcA,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = evalPickFirstLast (outA, srcA, false)
        }
      end

    fun last (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val outA = RelCol.any out
        val srcA = RelCol.any src
        val _ =
          if RelCol.anyPrismId outA <> RelCol.anyPrismId srcA then
            raise RelCol.TypeMismatch "Agg.last: output column type must match source column"
          else ()
      in
        AggSpec {
          out = outA,
          kind = AggLast srcA,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = evalPickFirstLast (outA, srcA, true)
        }
      end

    fun collect (out : 'a list RelCol.col, src : 'a RelCol.col) : spec =
      let
        val collector = RelColInternal.makeGroupCollector (out, src)
      in
        AggSpec {
          out = RelCol.any out,
          kind = AggCollect (RelCol.any src),
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = fn lookupCol => fn _ => fn groups => fn _ =>
            collector (lookupCol (RelCol.name src), groups)
        }
      end

    fun the (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val outA = RelCol.any out
        val srcA = RelCol.any src
        val _ =
          if RelCol.anyPrismId outA <> RelCol.anyPrismId srcA then
            raise RelCol.TypeMismatch "Agg.the: output column type must match source column"
          else ()
      in
        AggSpec {
          out = outA,
          kind = AggThe srcA,
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = evalTheCol (outA, srcA)
        }
      end

    fun fold {out : 'b RelCol.col, src : 'a RelCol.col, init : 'b, step : 'a * 'b -> 'b} : spec =
      let
        val folder = RelColInternal.makeGroupFolder {out = out, src = src, init = init, step = step}
      in
        AggSpec {
          out = RelCol.any out,
          kind = AggFold (RelCol.any src),
          deps = FdSet.setFromList [RelCol.name src],
          pushable = false,
          decomposable = false,
          eval = fn lookupCol => fn _ => fn groups => fn _ =>
            folder (lookupCol (RelCol.name src), groups)
        }
      end

    fun foldExpr {out : 'b RelCol.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} : spec =
      let
        val d = deps expr
      in
        AggSpec {
          out = RelCol.any out,
          kind = AggFoldExpr d,
          deps = d,
          pushable = false,
          decomposable = false,
          eval = fn lookupCol => fn _ => fn groups => fn _ =>
            let
              val ev = bind expr lookupCol
            in
              RelCol.tabulate out (Vector.length groups) (fn g =>
                let
                  val idxs = Vector.sub (groups, g)
                  val m = Vector.length idxs
                  fun go (k, acc) =
                    if k >= m then acc
                    else
                      case ev (Vector.sub (idxs, k)) of
                        NONE => go (k + 1, acc)
                      | SOME x => go (k + 1, step (x, acc))
                in
                  go (0, init)
                end)
            end
        }
      end

    fun filter (pred : bool expr, inner as AggSpec ir : spec) : spec =
      AggSpec {
        out = #out ir,
        kind = AggFilter (pred, inner),
        deps = FdSet.setUnion (deps pred, #deps ir),
        pushable = isPushable pred andalso #pushable ir,
        decomposable = #decomposable ir,
        eval = fn lookupCol => fn totalRows => fn groups => fn activeOpt =>
          let
            val mask = evalBoolVec pred lookupCol totalRows
            val filteredGroups =
              Vector.map (fn idxs =>
                let
                  val m = Vector.length idxs
                  val dyn = DynArray.new (Int.min (m, 16), 0)
                  fun loop k =
                    if k >= m then ()
                    else
                      let val r = Vector.sub (idxs, k)
                      in
                        if Vector.sub (mask, r) then DynArray.push (dyn, r) else ();
                        loop (k + 1)
                      end
                  val () = loop 0
                in
                  DynArray.toVector dyn
                end) groups
          in
            #eval ir lookupCol totalRows filteredGroups activeOpt
          end
      }

    fun grouping (out : int RelCol.col, cols : RelCol.any_col list) : spec =
      AggSpec {
        out = RelCol.any out,
        kind = AggGrouping cols,
        deps = FdSet.setEmpty,
        pushable = false,
        decomposable = false,
        eval = fn _ => fn _ => fn groups => fn activeOpt =>
          let
            val ng = Vector.length groups
          in
            case activeOpt of
              NONE => RelCol.tabulate out ng (fn _ => 0)
            | SOME activeVec =>
                RelCol.tabulate out ng (fn g =>
                  evalGroupingBitmask (cols, Vector.sub (activeVec, g)))
          end
      }
  end

  (* ---- Sort Orders & As-Of Directions ---- *)

  datatype null_order = NullsFirst | NullsLast
  datatype sort_dir = Asc | Desc

  type sort_spec = {
    col : RelCol.any_col,
    dir : sort_dir,
    nulls : null_order
  }

  datatype 'k asof_kind =
      AsofBackward
    | AsofForward
    | AsofNearest of ('k * 'k -> real)

  type 'k asof_dir = {
    kind : 'k asof_kind,
    tolerance : ('k * 'k -> bool) option
  }

  fun sortInfo (s : sort_spec) = s

  fun showSort (s : sort_spec) : string =
    let
      val dStr = case #dir s of Asc => "ASC" | Desc => "DESC"
      val nStr = case #nulls s of NullsFirst => "NULLS FIRST" | NullsLast => "NULLS LAST"
    in
      RelCol.anyName (#col s) ^ " " ^ dStr ^ " " ^ nStr
    end

  fun asofInfo (d : 'k asof_dir) = d

  structure Order =
  struct
    type sort_spec = sort_spec
    type 'k asof_dir = 'k asof_dir

    fun asc c = {col = RelCol.any c, dir = Asc, nulls = NullsFirst}
    fun desc c = {col = RelCol.any c, dir = Desc, nulls = NullsLast}
    fun ascNullsLast c = {col = RelCol.any c, dir = Asc, nulls = NullsLast}
    fun descNullsFirst c = {col = RelCol.any c, dir = Desc, nulls = NullsFirst}

    val backward : 'k asof_dir = {kind = AsofBackward, tolerance = NONE}
    val forward : 'k asof_dir = {kind = AsofForward, tolerance = NONE}
    fun nearest (dist : 'k * 'k -> real) : 'k asof_dir =
      {kind = AsofNearest dist, tolerance = NONE}
    fun withTolerance (dir : 'k asof_dir, ok : 'k * 'k -> bool) : 'k asof_dir =
      let
        val tol' =
          case #tolerance dir of
            NONE => SOME ok
          | SOME prev => SOME (fn p => prev p andalso ok p)
      in
        {kind = #kind dir, tolerance = tol'}
      end
  end

  (* ---- Single-Pass Window Specifications ---- *)

  datatype rolling_op =
      RollSum
    | RollMean
    | RollMin
    | RollMax
    | RollStd

  datatype win_kind =
      WinRowNumber
    | WinRank
    | WinDenseRank
    | WinNtile of int
    | WinPercentRank
    | WinCumeDist
    | WinLag of {src : RelCol.any_col, offset : int}
    | WinLead of {src : RelCol.any_col, offset : int}
    | WinCumsum of RelCol.any_col
    | WinCumsumInt of RelCol.any_col
    | WinCumprod of RelCol.any_col
    | WinCummin of RelCol.any_col
    | WinCummax of RelCol.any_col
    | WinRolling of {src : RelCol.any_col, windowSize : int, minPeriods : int, aggOp : rolling_op}
    | WinRollingRange of {src : RelCol.any_col, by : RelCol.any_col, aggOp : rolling_op}

  type win_spec = {
    out : RelCol.any_col,
    kind : win_kind,
    deps : FdSet.attr_set,
    needsOrder : bool,
    eval : (string -> RelCol.col_data) -> int -> (int * int) vector -> (int * int -> bool) -> RelCol.col_data
  }

  fun winOutCol (w : win_spec) : RelCol.any_col = #out w
  fun winKind (w : win_spec) : win_kind = #kind w
  fun winDeps (w : win_spec) : FdSet.attr_set = #deps w
  fun winNeedsOrder (w : win_spec) : bool = #needsOrder w
  fun evalWinPartitions (w : win_spec) = #eval w

  fun rollOpName (opR : rolling_op) : string =
    case opR of
      RollSum => "RollSum"
    | RollMean => "RollMean"
    | RollMin => "RollMin"
    | RollMax => "RollMax"
    | RollStd => "RollStd"

  fun showWin (w : win_spec) : string =
    let
      val outName = RelCol.anyName (#out w)
    in
      outName ^ " := " ^
      (case #kind w of
         WinRowNumber => "ROW_NUMBER()"
       | WinRank => "RANK()"
       | WinDenseRank => "DENSE_RANK()"
       | WinNtile b => "NTILE(" ^ Int.toString b ^ ")"
       | WinPercentRank => "PERCENT_RANK()"
       | WinCumeDist => "CUME_DIST()"
       | WinLag {src, offset} => "LAG(" ^ RelCol.anyName src ^ ", " ^ Int.toString offset ^ ")"
       | WinLead {src, offset} => "LEAD(" ^ RelCol.anyName src ^ ", " ^ Int.toString offset ^ ")"
       | WinCumsum c => "CUMSUM(" ^ RelCol.anyName c ^ ")"
       | WinCumsumInt c => "CUMSUM_INT(" ^ RelCol.anyName c ^ ")"
       | WinCumprod c => "CUMPROD(" ^ RelCol.anyName c ^ ")"
       | WinCummin c => "CUMMIN(" ^ RelCol.anyName c ^ ")"
       | WinCummax c => "CUMMAX(" ^ RelCol.anyName c ^ ")"
       | WinRolling {src, windowSize, minPeriods, aggOp} =>
           rollOpName aggOp ^ "(" ^ RelCol.anyName src ^ ", w=" ^ Int.toString windowSize
           ^ ", min=" ^ Int.toString minPeriods ^ ")"
       | WinRollingRange {src, by, aggOp} =>
           rollOpName aggOp ^ "_RANGE(" ^ RelCol.anyName src ^ " BY " ^ RelCol.anyName by ^ ")")
    end

  fun safeSqrt (v : real) : real =
    if Real.isNan v then v else Math.sqrt (if v < 0.0 then 0.0 else v)

  val realNanVal : real = Real.posInf - Real.posInf

  (* Two-stack sliding-window monoid queue (SWAG): O(1) amortized push/pop/query
     with zero subtraction (immune to +inf/-inf/NaN poisoning and cancellation). *)
  type 's swag_queue = {
    front : ('s * 's) list ref,
    back : ('s * 's) list ref,
    ident : 's,
    combine : 's * 's -> 's
  }

  fun swagNew (ident : 's, combine : 's * 's -> 's) : 's swag_queue =
    {front = ref [], back = ref [], ident = ident, combine = combine}

  fun swagPush (q : 's swag_queue, x : 's) : unit =
    let
      val b = !(#back q)
      val agg =
        case b of
          [] => x
        | (_, prevAgg) :: _ => #combine q (prevAgg, x)
    in
      #back q := (x, agg) :: b
    end

  fun swagPop (q : 's swag_queue) : unit =
    let
      fun flip ([], acc) = acc
        | flip ((v, _) :: rest, acc) =
            let
              val agg =
                case acc of
                  [] => v
                | (_, prevAgg) :: _ => #combine q (v, prevAgg)
            in
              flip (rest, (v, agg) :: acc)
            end
    in
      case !(#front q) of
        _ :: rest => #front q := rest
      | [] =>
          (case flip (!(#back q), []) of
             [] => ()
           | _ :: rest => (#back q := []; #front q := rest))
    end

  fun swagQuery (q : 's swag_queue) : 's =
    case (!(#front q), !(#back q)) of
      ([], []) => #ident q
    | ((_, fAgg) :: _, []) => fAgg
    | ([], (_, bAgg) :: _) => bAgg
    | ((_, fAgg) :: _, (_, bAgg) :: _) => #combine q (fAgg, bAgg)

  fun runSwagFixed (ident : 's, combine : 's * 's -> 's,
                    elemOf : real option -> 's, finalize : 's -> real option,
                    vals : real option vector, start : int, len : int,
                    windowSize : int, arr : real option array) : unit =
    let
      val q = swagNew (ident, combine)
      fun loop k =
        if k >= len then ()
        else
          let
            val i = start + k
          in
            swagPush (q, elemOf (Vector.sub (vals, i)));
            if k >= windowSize then swagPop q else ();
            Array.update (arr, i, finalize (swagQuery q));
            loop (k + 1)
          end
    in
      loop 0
    end

  fun runSwagRange (ident : 's, combine : 's * 's -> 's,
                    elemOf : real option -> 's, finalize : 's -> real option,
                    vals : real option vector, byD : RelCol.col_data,
                    inWin : int * int -> bool, start : int, len : int,
                    arr : real option array) : unit =
    let
      val q = swagNew (ident, combine)
      fun loop (k, leftPtr) =
        if k >= len then ()
        else
          let
            val i = start + k
            val byNull = RelCol.isNullAt (byD, i)
            val pushedVal = if byNull then NONE else Vector.sub (vals, i)
            val () = swagPush (q, elemOf pushedVal)
          in
            if byNull then
              (Array.update (arr, i, NONE);
               loop (k + 1, leftPtr))
            else
              let
                fun adv j =
                  if j > i then j
                  else if not (inWin (j, i)) then
                    (swagPop q; adv (j + 1))
                  else j
                val lo = adv leftPtr
                val res = if lo > i then NONE else finalize (swagQuery q)
              in
                Array.update (arr, i, res);
                loop (k + 1, lo)
              end
          end
    in
      loop (0, start)
    end

  fun combineSum ((c1, s1) : int * real, (c2, s2) : int * real) : int * real =
    (c1 + c2, s1 + s2)

  fun combineMin (a as (c1, m1) : int * real, b as (c2, m2) : int * real) : int * real =
    if c1 = 0 then b
    else if c2 = 0 then a
    else (c1 + c2, if #compare OrdHash.realTotal (m1, m2) = GREATER then m2 else m1)

  fun combineMax (a as (c1, m1) : int * real, b as (c2, m2) : int * real) : int * real =
    if c1 = 0 then b
    else if c2 = 0 then a
    else (c1 + c2, if #compare OrdHash.realTotal (m1, m2) = LESS then m2 else m1)

  fun combineVar (a as (na, ma, m2a) : int * real * real,
                  b as (nb, mb, m2b) : int * real * real) : int * real * real =
    if na = 0 then b
    else if nb = 0 then a
    else
      let
        val n = na + nb
      in
        if not (Real.isFinite ma) orelse not (Real.isFinite mb) then
          (n, realNanVal, realNanVal)
        else
          let
            val delta = mb - ma
            val rn = Real.fromInt n
            val rna = Real.fromInt na
            val rnb = Real.fromInt nb
            val m = ma + delta * (rnb / rn)
            val m2 = m2a + m2b + delta * delta * (rna * rnb / rn)
          in
            (n, m, m2)
          end
      end

  fun elemPair (NONE : real option) : int * real = (0, 0.0)
    | elemPair (SOME x) = (1, x)

  fun elemVar (NONE : real option) : int * real * real = (0, 0.0, 0.0)
    | elemVar (SOME x) = (1, x, 0.0)

  fun evalRollingPartition (aggOp : rolling_op, vals : real option vector,
                            start : int, len : int, windowSize : int, minP : int,
                            arr : real option array) : unit =
    if windowSize = 0 then
      let
        val res = if minP = 0 andalso aggOp = RollSum then SOME 0.0 else NONE
        fun fillZero k =
          if k >= len then ()
          else (Array.update (arr, start + k, res); fillZero (k + 1))
      in
        fillZero 0
      end
    else
      case aggOp of
        RollSum =>
          runSwagFixed ((0, 0.0), combineSum, elemPair,
            fn (c, s) =>
              if c < minP then NONE
              else if c = 0 then (if minP = 0 then SOME 0.0 else NONE)
              else SOME s,
            vals, start, len, windowSize, arr)
      | RollMean =>
          runSwagFixed ((0, 0.0), combineSum, elemPair,
            fn (c, s) =>
              if c < minP orelse c = 0 then NONE
              else SOME (s / Real.fromInt c),
            vals, start, len, windowSize, arr)
      | RollMin =>
          runSwagFixed ((0, 0.0), combineMin, elemPair,
            fn (c, m) => if c < minP orelse c = 0 then NONE else SOME m,
            vals, start, len, windowSize, arr)
      | RollMax =>
          runSwagFixed ((0, 0.0), combineMax, elemPair,
            fn (c, m) => if c < minP orelse c = 0 then NONE else SOME m,
            vals, start, len, windowSize, arr)
      | RollStd =>
          runSwagFixed ((0, 0.0, 0.0), combineVar, elemVar,
            fn (c, _, m2) =>
              if c < minP orelse c < 2 then NONE
              else SOME (safeSqrt (m2 / Real.fromInt (c - 1))),
            vals, start, len, windowSize, arr)

  fun evalRollingRangePartition (aggOp : rolling_op, vals : real option vector,
                                 byD : RelCol.col_data, inWin : int * int -> bool,
                                 start : int, len : int, arr : real option array) : unit =
    case aggOp of
      RollSum =>
        runSwagRange ((0, 0.0), combineSum, elemPair,
          fn (c, s) => if c < 1 then NONE else SOME s,
          vals, byD, inWin, start, len, arr)
    | RollMean =>
        runSwagRange ((0, 0.0), combineSum, elemPair,
          fn (c, s) => if c < 1 then NONE else SOME (s / Real.fromInt c),
          vals, byD, inWin, start, len, arr)
    | RollMin =>
        runSwagRange ((0, 0.0), combineMin, elemPair,
          fn (c, m) => if c < 1 then NONE else SOME m,
          vals, byD, inWin, start, len, arr)
    | RollMax =>
        runSwagRange ((0, 0.0), combineMax, elemPair,
          fn (c, m) => if c < 1 then NONE else SOME m,
          vals, byD, inWin, start, len, arr)
    | RollStd =>
        runSwagRange ((0, 0.0, 0.0), combineVar, elemVar,
          fn (c, _, m2) =>
            if c < 2 then NONE
            else SOME (safeSqrt (m2 / Real.fromInt (c - 1))),
          vals, byD, inWin, start, len, arr)

  structure Win =
  struct
    datatype rolling_op = datatype rolling_op
    type spec = win_spec

    fun rowNumber (out : int RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinRowNumber,
      deps = FdSet.setEmpty,
      needsOrder = false,
      eval = fn _ => fn totalRows => fn partRanges => fn _ =>
        let
          val arr = Array.array (totalRows, 0)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow k =
                  if k >= len then ()
                  else (Array.update (arr, start + k, k + 1); fillRow (k + 1))
              in
                fillRow 0;
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulate out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun rank (out : int RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinRank,
      deps = FdSet.setEmpty,
      needsOrder = true,
      eval = fn _ => fn totalRows => fn partRanges => fn isPeer =>
        let
          val arr = Array.array (totalRows, 1)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow (k, curRank) =
                  if k >= len then ()
                  else
                    let
                      val r =
                        if k = 0 then 1
                        else if isPeer (start + k - 1, start + k) then curRank
                        else k + 1
                    in
                      Array.update (arr, start + k, r);
                      fillRow (k + 1, r)
                    end
              in
                fillRow (0, 1);
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulate out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun denseRank (out : int RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinDenseRank,
      deps = FdSet.setEmpty,
      needsOrder = true,
      eval = fn _ => fn totalRows => fn partRanges => fn isPeer =>
        let
          val arr = Array.array (totalRows, 1)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow (k, curRank) =
                  if k >= len then ()
                  else
                    let
                      val r =
                        if k = 0 then 1
                        else if isPeer (start + k - 1, start + k) then curRank
                        else curRank + 1
                    in
                      Array.update (arr, start + k, r);
                      fillRow (k + 1, r)
                    end
              in
                fillRow (0, 1);
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulate out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun ntile (out : int RelCol.col, buckets : int) : spec =
      let
        val _ = if buckets <= 0 then raise Domain else ()
      in
        {
          out = RelCol.any out,
          kind = WinNtile buckets,
          deps = FdSet.setEmpty,
          needsOrder = false,
          eval = fn _ => fn totalRows => fn partRanges => fn _ =>
            let
              val arr = Array.array (totalRows, 1)
              val np = Vector.length partRanges
              fun fillPart p =
                if p >= np then ()
                else
                  let
                    val (start, len) = Vector.sub (partRanges, p)
                    val q = len div buckets
                    val rem = len mod buckets
                    val bigCount = rem * (q + 1)
                    fun fillRow k =
                      if k >= len then ()
                      else
                        let
                          val b =
                            if k < bigCount then (k div (q + 1)) + 1
                            else rem + ((k - bigCount) div q) + 1
                        in
                          Array.update (arr, start + k, b);
                          fillRow (k + 1)
                        end
                  in
                    fillRow 0;
                    fillPart (p + 1)
                  end
              val () = fillPart 0
            in
              RelCol.tabulate out totalRows (fn i => Array.sub (arr, i))
            end
        }
      end

    fun percentRank (out : real RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinPercentRank,
      deps = FdSet.setEmpty,
      needsOrder = true,
      eval = fn _ => fn totalRows => fn partRanges => fn isPeer =>
        let
          val arr = RealArray.array (totalRows, 0.0)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
              in
                if len <= 1 then
                  (if len = 1 then RealArray.update (arr, start, 0.0) else ();
                   fillPart (p + 1))
                else
                  let
                    val denom = Real.fromInt (len - 1)
                    fun fillRow (k, curRank) =
                      if k >= len then ()
                      else
                        let
                          val r =
                            if k = 0 then 1
                            else if isPeer (start + k - 1, start + k) then curRank
                            else k + 1
                          val pct = Real.fromInt (r - 1) / denom
                        in
                          RealArray.update (arr, start + k, pct);
                          fillRow (k + 1, r)
                        end
                  in
                    fillRow (0, 1);
                    fillPart (p + 1)
                  end
              end
          val () = fillPart 0
        in
          RelCol.fromRealVector out (RealArray.vector arr)
        end
    }

    fun cumeDist (out : real RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinCumeDist,
      deps = FdSet.setEmpty,
      needsOrder = true,
      eval = fn _ => fn totalRows => fn partRanges => fn isPeer =>
        let
          val arr = RealArray.array (totalRows, 1.0)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                val endIdx = start + len
                val denom = Real.fromInt len
                fun fillGroups gStart =
                  if gStart >= endIdx then ()
                  else
                    let
                      fun findGroupEnd j =
                        if j >= endIdx then j
                        else if isPeer (j - 1, j) then findGroupEnd (j + 1)
                        else j
                      val gEnd = findGroupEnd (gStart + 1)
                      val cd = Real.fromInt (gEnd - start) / denom
                      fun write j =
                        if j >= gEnd then ()
                        else (RealArray.update (arr, j, cd); write (j + 1))
                    in
                      write gStart;
                      fillGroups gEnd
                    end
              in
                fillGroups start;
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.fromRealVector out (RealArray.vector arr)
        end
    }

    fun lag {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} : spec =
      let
        val _ = if offset < 0 then raise Domain else ()
        val _ =
          if RelCol.prismId out <> RelCol.prismId src then
            raise RelCol.TypeMismatch "Win.lag: output column type must match source column"
          else ()
        val lagFn = RelColInternal.makeLagCol {out = out, src = src, offset = offset, default = default, isLead = false}
      in
        {
          out = RelCol.any out,
          kind = WinLag {src = RelCol.any src, offset = offset},
          deps = FdSet.setFromList [RelCol.name src],
          needsOrder = true,
          eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
            lagFn (lookupCol (RelCol.name src), partRanges, totalRows)
        }
      end

    fun lead {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} : spec =
      let
        val _ = if offset < 0 then raise Domain else ()
        val _ =
          if RelCol.prismId out <> RelCol.prismId src then
            raise RelCol.TypeMismatch "Win.lead: output column type must match source column"
          else ()
        val leadFn = RelColInternal.makeLagCol {out = out, src = src, offset = offset, default = default, isLead = true}
      in
        {
          out = RelCol.any out,
          kind = WinLead {src = RelCol.any src, offset = offset},
          deps = FdSet.setFromList [RelCol.name src],
          needsOrder = true,
          eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
            leadFn (lookupCol (RelCol.name src), partRanges, totalRows)
        }
      end

    fun cumsum (out : real RelCol.col, src : real RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinCumsum (RelCol.any src),
      deps = FdSet.setFromList [RelCol.name src],
      needsOrder = true,
      eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
        let
          val d = lookupCol (RelCol.name src)
          val getR = RelColInternal.fastGetOpt src d
          val arr = Array.array (totalRows, NONE : real option)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow (k, accOpt) =
                  if k >= len then ()
                  else
                    let
                      val i = start + k
                      val nextAcc =
                        case (accOpt, getR i) of
                          (NONE, NONE) => NONE
                        | (NONE, SOME x) => SOME x
                        | (SOME a, NONE) => SOME a
                        | (SOME a, SOME x) => SOME (a + x)
                    in
                      Array.update (arr, i, nextAcc);
                      fillRow (k + 1, nextAcc)
                    end
              in
                fillRow (0, NONE);
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulateOpt out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun cumsumInt (out : int RelCol.col, src : int RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinCumsumInt (RelCol.any src),
      deps = FdSet.setFromList [RelCol.name src],
      needsOrder = true,
      eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
        let
          val d = lookupCol (RelCol.name src)
          val getI = RelColInternal.fastGetOpt src d
          val arr = Array.array (totalRows, NONE : int option)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow (k, accOpt) =
                  if k >= len then ()
                  else
                    let
                      val i = start + k
                      val nextAcc =
                        case (accOpt, getI i) of
                          (NONE, NONE) => NONE
                        | (NONE, SOME x) => SOME x
                        | (SOME a, NONE) => SOME a
                        | (SOME a, SOME x) => SOME (a + x)
                    in
                      Array.update (arr, i, nextAcc);
                      fillRow (k + 1, nextAcc)
                    end
              in
                fillRow (0, NONE);
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulateOpt out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun cumprod (out : real RelCol.col, src : real RelCol.col) : spec = {
      out = RelCol.any out,
      kind = WinCumprod (RelCol.any src),
      deps = FdSet.setFromList [RelCol.name src],
      needsOrder = true,
      eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
        let
          val d = lookupCol (RelCol.name src)
          val getR = RelColInternal.fastGetOpt src d
          val arr = Array.array (totalRows, NONE : real option)
          val np = Vector.length partRanges
          fun fillPart p =
            if p >= np then ()
            else
              let
                val (start, len) = Vector.sub (partRanges, p)
                fun fillRow (k, accOpt) =
                  if k >= len then ()
                  else
                    let
                      val i = start + k
                      val nextAcc =
                        case (accOpt, getR i) of
                          (NONE, NONE) => NONE
                        | (NONE, SOME x) => SOME x
                        | (SOME a, NONE) => SOME a
                        | (SOME a, SOME x) => SOME (a * x)
                    in
                      Array.update (arr, i, nextAcc);
                      fillRow (k + 1, nextAcc)
                    end
              in
                fillRow (0, NONE);
                fillPart (p + 1)
              end
          val () = fillPart 0
        in
          RelCol.tabulateOpt out totalRows (fn i => Array.sub (arr, i))
        end
    }

    fun evalCumExtrema (out : 'a RelCol.col, src : 'a RelCol.col, isMax : bool)
          (lookupCol : string -> RelCol.col_data) (totalRows : int)
          (partRanges : (int * int) vector) (_ : int * int -> bool) : RelCol.col_data =
      let
        val d = lookupCol (RelCol.name src)
        val _ =
          if RelCol.prismId src <> RelColInternal.dataPrismId d then
            raise RelCol.TypeMismatch "Win.cummin/cummax: column type mismatch"
          else ()
        val picks = Array.array (totalRows, ~1)
        val np = Vector.length partRanges
        fun fillPart p =
          if p >= np then ()
          else
            let
              val (start, len) = Vector.sub (partRanges, p)
              fun fillRow (k, bestIdx) =
                if k >= len then ()
                else
                  let
                    val i = start + k
                    val nextBest =
                      if RelCol.isNullAt (d, i) then bestIdx
                      else if bestIdx < 0 then i
                      else
                        let val ord = RelColInternal.cmpAt (d, i, bestIdx)
                        in
                          if (isMax andalso ord = GREATER) orelse (not isMax andalso ord = LESS) then i
                          else bestIdx
                        end
                  in
                    Array.update (picks, i, nextBest);
                    fillRow (k + 1, nextBest)
                  end
            in
              fillRow (0, ~1);
              fillPart (p + 1)
            end
        val () = fillPart 0
      in
        RelColInternal.renameData (RelColInternal.gather (d, Array.vector picks), RelCol.name out)
      end

    fun cummin (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val _ =
          if RelCol.prismId out <> RelCol.prismId src then
            raise RelCol.TypeMismatch "Win.cummin: output column type must match source column"
          else ()
      in
        {
          out = RelCol.any out,
          kind = WinCummin (RelCol.any src),
          deps = FdSet.setFromList [RelCol.name src],
          needsOrder = true,
          eval = evalCumExtrema (out, src, false)
        }
      end

    fun cummax (out : 'a RelCol.col, src : 'a RelCol.col) : spec =
      let
        val _ =
          if RelCol.prismId out <> RelCol.prismId src then
            raise RelCol.TypeMismatch "Win.cummax: output column type must match source column"
          else ()
      in
        {
          out = RelCol.any out,
          kind = WinCummax (RelCol.any src),
          deps = FdSet.setFromList [RelCol.name src],
          needsOrder = true,
          eval = evalCumExtrema (out, src, true)
        }
      end

    fun rolling {out : real RelCol.col, src : real RelCol.col, windowSize : int,
                 minPeriods : int, aggOp : rolling_op} : spec =
      let
        val _ = if windowSize < 0 orelse minPeriods < 0 then raise Domain else ()
      in
        {
          out = RelCol.any out,
          kind = WinRolling {src = RelCol.any src, windowSize = windowSize,
                             minPeriods = minPeriods, aggOp = aggOp},
          deps = FdSet.setFromList [RelCol.name src],
          needsOrder = true,
          eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
            let
              val d = lookupCol (RelCol.name src)
              val vals = RelCol.toOptVector src d
              val arr = Array.array (totalRows, NONE : real option)
              val np = Vector.length partRanges
              fun fillPart p =
                if p >= np then ()
                else
                  let
                    val (start, len) = Vector.sub (partRanges, p)
                  in
                    evalRollingPartition (aggOp, vals, start, len, windowSize, minPeriods, arr);
                    fillPart (p + 1)
                  end
              val () = fillPart 0
            in
              RelCol.tabulateOpt out totalRows (fn i => Array.sub (arr, i))
            end
        }
      end

    fun rollingRange {out : real RelCol.col, src : real RelCol.col, by : 'k RelCol.col,
                      inWindow : 'k * 'k -> bool, aggOp : rolling_op} : spec =
      let
        val predMaker = RelColInternal.makeRollingRangePred (by, inWindow)
      in
        {
          out = RelCol.any out,
          kind = WinRollingRange {src = RelCol.any src, by = RelCol.any by, aggOp = aggOp},
          deps = FdSet.setFromList [RelCol.name src, RelCol.name by],
          needsOrder = true,
          eval = fn lookupCol => fn totalRows => fn partRanges => fn _ =>
            let
              val srcD = lookupCol (RelCol.name src)
              val byD = lookupCol (RelCol.name by)
              val vals = RelCol.toOptVector src srcD
              val inWin = predMaker byD
              val arr = Array.array (totalRows, NONE : real option)
              val np = Vector.length partRanges
              fun fillPart p =
                if p >= np then ()
                else
                  let
                    val (start, len) = Vector.sub (partRanges, p)
                  in
                    evalRollingRangePartition (aggOp, vals, byD, inWin, start, len, arr);
                    fillPart (p + 1)
                  end
              val () = fillPart 0
            in
              RelCol.tabulateOpt out totalRows (fn i => Array.sub (arr, i))
            end
        }
      end
  end

  fun joinAnd (es : bool t list) : bool t =
    case es of
      [] => litBool true
    | [p] => p
    | p :: rest => andb (p, joinAnd rest)
end

(* Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
   aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
   directions, and single-pass window specifications.

   Implements: REL_EXPR *)
structure RelExpr : REL_EXPR =
struct
  type 'a t = 'a RelExprInternal.t
  type 'a expr = 'a RelExprInternal.expr
  type agg = RelExprInternal.agg
  type sort_spec = RelExprInternal.sort_spec
  type 'k asof_dir = 'k RelExprInternal.asof_dir
  datatype rolling_op = datatype RelExprInternal.rolling_op
  type win_spec = RelExprInternal.win_spec

  val col = RelExprInternal.col
  val lit = RelExprInternal.lit
  val litTyped = RelExprInternal.litTyped
  val litForCol = RelExprInternal.litForCol
  val litInt = RelExprInternal.litInt
  val litInt64 = RelExprInternal.litInt64
  val litReal = RelExprInternal.litReal
  val litBool = RelExprInternal.litBool
  val litStr = RelExprInternal.litStr
  val litDate = RelExprInternal.litDate
  val litNull = RelExprInternal.litNull
  val map = RelExprInternal.map
  val map2 = RelExprInternal.map2
  val mapOpt = RelExprInternal.mapOpt
  val map2Opt = RelExprInternal.map2Opt
  val ifThenElse = RelExprInternal.ifThenElse

  val add = RelExprInternal.add
  val sub = RelExprInternal.sub
  val mul = RelExprInternal.mul
  val divReal = RelExprInternal.divReal
  val neg = RelExprInternal.neg
  val abs = RelExprInternal.abs
  val addInt = RelExprInternal.addInt
  val subInt = RelExprInternal.subInt
  val mulInt = RelExprInternal.mulInt
  val divInt = RelExprInternal.divInt
  val modInt = RelExprInternal.modInt
  val negInt = RelExprInternal.negInt
  val absInt = RelExprInternal.absInt
  val addInt64 = RelExprInternal.addInt64
  val subInt64 = RelExprInternal.subInt64
  val mulInt64 = RelExprInternal.mulInt64
  val divInt64 = RelExprInternal.divInt64
  val toReal = RelExprInternal.toReal
  val int64ToReal = RelExprInternal.int64ToReal
  val realToInt = RelExprInternal.realToInt
  val strConcat = RelExprInternal.strConcat
  val strLen = RelExprInternal.strLen
  val strUpper = RelExprInternal.strUpper
  val strLower = RelExprInternal.strLower
  val strContains = RelExprInternal.strContains

  val eq = RelExprInternal.eq
  val ne = RelExprInternal.ne
  val lt = RelExprInternal.lt
  val le = RelExprInternal.le
  val gt = RelExprInternal.gt
  val ge = RelExprInternal.ge
  val eqMissing = RelExprInternal.eqMissing
  val andb = RelExprInternal.andb
  val orb = RelExprInternal.orb
  val notb = RelExprInternal.notb
  val isNull = RelExprInternal.isNull
  val isNotNull = RelExprInternal.isNotNull
  val coalesce = RelExprInternal.coalesce
  val coalesceList = RelExprInternal.coalesceList
  val isIn = RelExprInternal.isIn
  val between = RelExprInternal.between

  val eq3 = RelExprInternal.eq3
  val ne3 = RelExprInternal.ne3
  val lt3 = RelExprInternal.lt3
  val le3 = RelExprInternal.le3
  val gt3 = RelExprInternal.gt3
  val ge3 = RelExprInternal.ge3
  val and3 = RelExprInternal.and3
  val or3 = RelExprInternal.or3
  val not3 = RelExprInternal.not3
  val isTrue = RelExprInternal.isTrue

  val deps = RelExprInternal.deps
  val selectHints = RelExprInternal.selectHints
  val isPushable = RelExprInternal.isPushable
  val showExpr = RelExprInternal.showExpr

  structure Ops = RelExprInternal.Ops
  structure Agg = RelExprInternal.Agg
  structure Order = RelExprInternal.Order
  structure Win = RelExprInternal.Win
end
