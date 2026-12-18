(* Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to
   `MdxAst.statement` / `MdxAst.select_query` without string interpolation.

   Area: Databases *)
signature CUBE_QUERY =
sig
  (* Typed MDX set expression wrapper. *)
  type set_expr

  (* Typed MDX member or tuple coordinate expression wrapper. *)
  type member_expr

  (* Typed MDX scalar numeric/value expression wrapper. *)
  type val_expr

  (* Typed MDX boolean predicate expression wrapper. *)
  type bool_expr

  (* Incremental query builder state. *)
  type query

  (* Sort direction for `order` / `orderBreak`. *)
  datatype sort_dir =
      Asc         (* Hierarchical ascending (`ASC`). *)
    | Desc        (* Hierarchical descending (`DESC`). *)
    | BAsc        (* Hierarchy-breaking ascending (`BASC`). *)
    | BDesc       (* Hierarchy-breaking descending (`BDESC`). *)

  (* Descendants flag for `descendants`. *)
  datatype desc_flag =
      Self
    | After
    | Before
    | BeforeAndAfter
    | SelfAndAfter
    | SelfAndBefore
    | SelfBeforeAfter
    | Leaves

  (* ---- References & Literals ---- *)

  (* `member path` references a member by segment list (e.g., `["Measures", "Sales"]`). *)
  val member : string list -> member_expr

  (* `memberKey (prefix, key)` references a member by natural key (`[prefix].&[key]`). *)
  val memberKey : string list * string -> member_expr

  (* `measure name` is shorthand for `member ["Measures", name]`. *)
  val measure : string -> member_expr

  (* `currentMember hierPath` produces `[hierPath].CurrentMember`. *)
  val currentMember : string list -> member_expr

  (* `tuple ms` builds a tuple coordinate `(m1, m2, ...)`. *)
  val tuple : member_expr list -> member_expr

  (* `litReal x` lifts a `real` constant into `val_expr`. *)
  val litReal : real -> val_expr

  (* `litRational q` lifts an exact `Rational.t` constant into `val_expr`. *)
  val litRational : Rational.t -> val_expr

  (* `litInt n` lifts an integer constant into `val_expr`. *)
  val litInt : int -> val_expr

  (* `litString s` lifts a string constant into `val_expr`. *)
  val litString : string -> val_expr

  (* `cellOf m` evaluates the cell value at member/tuple `m`. *)
  val cellOf : member_expr -> val_expr

  (* ---- Hierarchy Navigation & Time Intelligence ---- *)

  (* `members path` produces `[path].Members`. *)
  val members : string list -> set_expr

  (* `allMembers path` produces `[path].AllMembers` (including calculated members). *)
  val allMembers : string list -> set_expr

  (* `children m` produces the MDX `.Children` set of `m`. *)
  val children : member_expr -> set_expr

  (* `parent m` produces the MDX `.Parent` member of `m`. *)
  val parent : member_expr -> member_expr

  (* `siblings m` produces the MDX `.Siblings` set of `m`. *)
  val siblings : member_expr -> set_expr

  (* `lag (m, n)` produces `m.Lag(n)`. *)
  val lag : member_expr * int -> member_expr

  (* `lead (m, n)` produces `m.Lead(n)`. *)
  val lead : member_expr * int -> member_expr

  (* `descendants (m, levelOpt, flag)` produces `Descendants(m, level, flag)`. *)
  val descendants : member_expr * string list option * desc_flag -> set_expr

  (* `ytd mOpt` produces `YTD([m])`. *)
  val ytd : member_expr option -> set_expr

  (* `qtd mOpt` produces `QTD([m])`. *)
  val qtd : member_expr option -> set_expr

  (* `mtd mOpt` produces `MTD([m])`. *)
  val mtd : member_expr option -> set_expr

  (* `wtd mOpt` produces `WTD([m])`. *)
  val wtd : member_expr option -> set_expr

  (* `periodsToDate (levelPath, mOpt)` produces `PeriodsToDate([levelPath], [m])`. *)
  val periodsToDate : string list * member_expr option -> set_expr

  (* `parallelPeriod (levelPath, n, mOpt)` produces `ParallelPeriod([levelPath], n, [m])`. *)
  val parallelPeriod : string list * int * member_expr option -> member_expr

  (* `lastPeriods (n, mOpt)` produces `LastPeriods(n, [m])`. *)
  val lastPeriods : int * member_expr option -> set_expr

  (* ---- Set Combinators ---- *)

  (* `setOf ms` builds `{m1, m2, ...}`. *)
  val setOf : member_expr list -> set_expr

  (* `range (m1, m2)` builds `m1 : m2`. *)
  val range : member_expr * member_expr -> set_expr

  (* `crossJoin (s1, s2)` builds `CrossJoin(s1, s2)`. *)
  val crossJoin : set_expr * set_expr -> set_expr

  (* `nonEmpty (s, measureSetOpt)` builds `NonEmpty(s [, measureSet])`. *)
  val nonEmpty : set_expr * set_expr option -> set_expr

  (* `filter (s, pred)` builds `Filter(s, pred)`. *)
  val filter : set_expr * bool_expr -> set_expr

  (* `order (s, byExpr, dir)` builds `Order(s, byExpr, dir)`. *)
  val order : set_expr * val_expr * sort_dir -> set_expr

  (* `hierarchize s` builds `Hierarchize(s)`. *)
  val hierarchize : set_expr -> set_expr

  (* `union (s1, s2)` builds `Union(s1, s2)`. *)
  val union : set_expr * set_expr -> set_expr

  (* `intersect (s1, s2)` builds `Intersect(s1, s2)`. *)
  val intersect : set_expr * set_expr -> set_expr

  (* `except (s1, s2)` builds `Except(s1, s2)`. *)
  val except : set_expr * set_expr -> set_expr

  (* `topCount (s, n, byExpr)` builds `TopCount(s, n, byExpr)`. *)
  val topCount : set_expr * int * val_expr -> set_expr

  (* `bottomCount (s, n, byExpr)` builds `BottomCount(s, n, byExpr)`. *)
  val bottomCount : set_expr * int * val_expr -> set_expr

  (* `topPercent (s, pct, byExpr)` builds `TopPercent(s, pct, byExpr)`. *)
  val topPercent : set_expr * real * val_expr -> set_expr

  (* `head (s, n)` builds `Head(s, n)`. *)
  val head : set_expr * int -> set_expr

  (* `tail (s, n)` builds `Tail(s, n)`. *)
  val tail : set_expr * int -> set_expr

  (* `visualTotals s` builds `VisualTotals(s)`. *)
  val visualTotals : set_expr -> set_expr

  (* ---- Numeric, Aggregate & Logical Expressions ---- *)

  (* `add (a, b)` builds `a + b`. *)
  val add : val_expr * val_expr -> val_expr

  (* `sub (a, b)` builds `a - b`. *)
  val sub : val_expr * val_expr -> val_expr

  (* `mul (a, b)` builds `a * b`. *)
  val mul : val_expr * val_expr -> val_expr

  (* `divide (a, b)` builds `a / b`. *)
  val divide : val_expr * val_expr -> val_expr

  (* `sum (s, vOpt)` builds `Sum(s [, v])`. *)
  val sum : set_expr * val_expr option -> val_expr

  (* `avg (s, vOpt)` builds `Avg(s [, v])`. *)
  val avg : set_expr * val_expr option -> val_expr

  (* `min (s, vOpt)` builds `Min(s [, v])`. *)
  val min : set_expr * val_expr option -> val_expr

  (* `max (s, vOpt)` builds `Max(s [, v])`. *)
  val max : set_expr * val_expr option -> val_expr

  (* `count (s, excludeEmpty)` builds `Count(s, EXCLUDEEMPTY | INCLUDEEMPTY)`. *)
  val count : set_expr * bool -> val_expr

  (* `median (s, vOpt)` builds `Median(s [, v])`. *)
  val median : set_expr * val_expr option -> val_expr

  (* `stddev (s, vOpt)` builds `Stddev(s [, v])`. *)
  val stddev : set_expr * val_expr option -> val_expr

  (* `percentile (s, v, pct)` builds `Percentile(s, v, pct)`. *)
  val percentile : set_expr * val_expr * real -> val_expr

  (* `rank (m, s, byOpt)` builds `Rank(m, s [, by])`. *)
  val rank : member_expr * set_expr * val_expr option -> val_expr

  (* `iif (cond, tExpr, fExpr)` builds `IIf(cond, tExpr, fExpr)`. *)
  val iif : bool_expr * val_expr * val_expr -> val_expr

  (* `isEmpty v` builds `IsEmpty(v)`. *)
  val isEmpty : val_expr -> bool_expr

  (* `eq (a, b)` builds `a = b`. *)
  val eq : val_expr * val_expr -> bool_expr

  (* `gt (a, b)` builds `a > b`. *)
  val gt : val_expr * val_expr -> bool_expr

  (* `ge (a, b)` builds `a >= b`. *)
  val ge : val_expr * val_expr -> bool_expr

  (* `lt (a, b)` builds `a < b`. *)
  val lt : val_expr * val_expr -> bool_expr

  (* `le (a, b)` builds `a <= b`. *)
  val le : val_expr * val_expr -> bool_expr

  (* `andb (a, b)` builds `a AND b`. *)
  val andb : bool_expr * bool_expr -> bool_expr

  (* `orb (a, b)` builds `a OR b`. *)
  val orb : bool_expr * bool_expr -> bool_expr

  (* `notb a` builds `NOT a`. *)
  val notb : bool_expr -> bool_expr

  (* ---- Query Assembly & Lowering to `MdxAst` ---- *)

  (* `fromCube name` starts a query targeting cube `name`. *)
  val fromCube : string -> query

  (* `fromSubselect sub` starts a query over nested subselect `sub`. *)
  val fromSubselect : query -> query

  (* `withMember {mun, expr, solveOrder, formatString} q` adds a calculated member to `q`. *)
  val withMember : {
    mun : string list,
    expr : val_expr,
    solveOrder : int option,
    formatString : string option
  } -> query -> query

  (* `withSet {name, expr} q` adds a named set to `q`. *)
  val withSet : {name : string, expr : set_expr} -> query -> query

  (* `onAxis {axis, nonEmpty, expr, having} q` attaches axis `axis` to `q`. *)
  val onAxis : {
    axis : MdxAst.axis_id,
    nonEmpty : bool,
    expr : set_expr,
    having : bool_expr option
  } -> query -> query

  (* `onColumns (nonEmpty, s) q` attaches `s` on `AxisColumns`. *)
  val onColumns : bool * set_expr -> query -> query

  (* `onRows (nonEmpty, s) q` attaches `s` on `AxisRows`. *)
  val onRows : bool * set_expr -> query -> query

  (* `onPages (nonEmpty, s) q` attaches `s` on `AxisPages`. *)
  val onPages : bool * set_expr -> query -> query

  (* `whereSlicer m q` sets the `WHERE` slicer tuple/member `m` on `q`. *)
  val whereSlicer : member_expr -> query -> query

  (* `toSelectQuery q` lowers `q` to an exact `MdxAst.select_query`. *)
  val toSelectQuery : query -> MdxAst.select_query

  (* `toMdxString q` renders `q` as canonical MDX text. *)
  val toMdxString : query -> string
end
