(* Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
   aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
   directions, and single-pass window specifications.

   Area: Databases *)
signature REL_EXPR =
sig
  (* ---- Types ---- *)

  (* Typed reified row expression evaluating to `'a option` per row and inspectable by `RelPlan` for SQL pushdown and Darwen FD hints. *)
  type 'a t

  (* Alias for `'a t`. *)
  type 'a expr = 'a t

  (* Aggregate specification for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`. *)
  type agg

  (* Sort specification for `orderBy` and `window`. *)
  type sort_spec

  (* As-of join alignment direction over ordered key type `'k`. *)
  type 'k asof_dir

  (* Rolling window aggregation operator. *)
  datatype rolling_op =
      RollSum     (* Window sum. *)
    | RollMean    (* Window arithmetic mean. *)
    | RollMin     (* Window minimum. *)
    | RollMax     (* Window maximum. *)
    | RollStd     (* Window sample standard deviation. *)

  (* Partitioned window computation specification for `window` and `windowOrdered`. *)
  type win_spec

  (* ---- Column References, Literals & Host UDF Escapes ---- *)

  (* `col c` references column `c` in a relation. *)
  val col : 'a RelCol.col -> 'a t

  (* `lit x` lifts an arbitrary constant `x` into an expression. *)
  val lit : 'a -> 'a t

  (* `litTyped (w, x)` lifts constant `x` together with its `OrdHash` witness `w` for polymorphic comparisons. *)
  val litTyped : 'a OrdHash.t * 'a -> 'a t

  (* `litForCol (c, x)` lifts constant `x` carrying `c`'s `OrdHash` witness. *)
  val litForCol : 'a RelCol.col * 'a -> 'a t

  (* `litInt n` is a SQL-pushable `int` literal. *)
  val litInt : int -> int t

  (* `litInt64 n` is a SQL-pushable `Int64.int` literal. *)
  val litInt64 : Int64.int -> Int64.int t

  (* `litReal x` is a SQL-pushable `real` literal. *)
  val litReal : real -> real t

  (* `litBool b` is a SQL-pushable `bool` literal. *)
  val litBool : bool -> bool t

  (* `litStr s` is a SQL-pushable `string` literal. *)
  val litStr : string -> string t

  (* `litDate d` is a SQL-pushable `CivilDate.t` literal. *)
  val litDate : CivilDate.t -> CivilDate.t t

  (* `litNull ()` is a typed null literal. *)
  val litNull : unit -> 'a t

  (* `map f e` lifts an arbitrary non-null SML function `f` over `e` (evaluated locally as a hybrid residual when backed by SQL). *)
  val map : ('a -> 'b) -> 'a t -> 'b t

  (* `map2 f (e1, e2)` lifts a binary non-null SML function `f` over `(e1, e2)`. *)
  val map2 : ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t

  (* `mapOpt f e` lifts an option-aware SML function `f` over `e`. *)
  val mapOpt : ('a option -> 'b option) -> 'a t -> 'b t

  (* `map2Opt f (e1, e2)` lifts a binary option-aware SML function `f` over `(e1, e2)`. *)
  val map2Opt : ('a option * 'b option -> 'c option) -> 'a t * 'b t -> 'c t

  (* `ifThenElse (cond, tExp, fExp)` evaluates `tExp` when `cond` is `SOME true`, else `fExp`. *)
  val ifThenElse : bool t * 'a t * 'a t -> 'a t

  (* ---- Numeric, Cast & String Expressions ---- *)

  (* `add (a, b)` computes `a + b` on `real` expressions. *)
  val add : real t * real t -> real t

  (* `sub (a, b)` computes `a - b` on `real` expressions. *)
  val sub : real t * real t -> real t

  (* `mul (a, b)` computes `a * b` on `real` expressions. *)
  val mul : real t * real t -> real t

  (* `divReal (a, b)` computes `a / b` on `real` expressions. *)
  val divReal : real t * real t -> real t

  (* `neg a` negates `real` expression `a`. *)
  val neg : real t -> real t

  (* `abs a` computes `|a|` on `real` expression `a`. *)
  val abs : real t -> real t

  (* `addInt (a, b)` computes `a + b` on `int` expressions. *)
  val addInt : int t * int t -> int t

  (* `subInt (a, b)` computes `a - b` on `int` expressions. *)
  val subInt : int t * int t -> int t

  (* `mulInt (a, b)` computes `a * b` on `int` expressions. *)
  val mulInt : int t * int t -> int t

  (* `divInt (a, b)` computes integer division on `int` expressions. *)
  val divInt : int t * int t -> int t

  (* `modInt (a, b)` computes integer remainder on `int` expressions. *)
  val modInt : int t * int t -> int t

  (* `negInt a` negates `int` expression `a`. *)
  val negInt : int t -> int t

  (* `absInt a` computes `|a|` on `int` expression `a`. *)
  val absInt : int t -> int t

  (* `addInt64 (a, b)` computes `a + b` on `Int64.int` expressions. *)
  val addInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `subInt64 (a, b)` computes `a - b` on `Int64.int` expressions. *)
  val subInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `mulInt64 (a, b)` computes `a * b` on `Int64.int` expressions. *)
  val mulInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `divInt64 (a, b)` computes integer division on `Int64.int` expressions. *)
  val divInt64 : Int64.int t * Int64.int t -> Int64.int t

  (* `toReal e` widens an `int` expression to `real`. *)
  val toReal : int t -> real t

  (* `int64ToReal e` converts an `Int64.int` expression to `real`. *)
  val int64ToReal : Int64.int t -> real t

  (* `realToInt e` truncates a `real` expression to `int`. *)
  val realToInt : real t -> int t

  (* `strConcat (a, b)` concatenates two `string` expressions. *)
  val strConcat : string t * string t -> string t

  (* `strLen e` computes the byte length of `string` expression `e`. *)
  val strLen : string t -> int t

  (* `strUpper e` converts ASCII letters in `e` to uppercase. *)
  val strUpper : string t -> string t

  (* `strLower e` converts ASCII letters in `e` to lowercase. *)
  val strLower : string t -> string t

  (* `strContains (e, sub)` is `true` iff `sub` occurs as a substring of `e`. *)
  val strContains : string t * string -> bool t

  (* ---- 2-Valued & 3-Valued Kleene Comparisons ---- *)

  (* `eq (a, b)` compares `a` and `b` using 2-valued equality (nulls return `false`; use `eqMissing` for `NULL = NULL`). *)
  val eq : 'a t * 'a t -> bool t

  (* `ne (a, b)` is the 2-valued inequality `a <> b`. *)
  val ne : 'a t * 'a t -> bool t

  (* `lt (a, b)` is the 2-valued ordering test `a < b`. *)
  val lt : 'a t * 'a t -> bool t

  (* `le (a, b)` is the 2-valued ordering test `a <= b`. *)
  val le : 'a t * 'a t -> bool t

  (* `gt (a, b)` is the 2-valued ordering test `a > b`. *)
  val gt : 'a t * 'a t -> bool t

  (* `ge (a, b)` is the 2-valued ordering test `a >= b`. *)
  val ge : 'a t * 'a t -> bool t

  (* `eqMissing (a, b)` is SQL `IS` / SML `option` equality where `NULL = NULL` is `true`. *)
  val eqMissing : 'a t * 'a t -> bool t

  (* `andb (a, b)` is 2-valued conjunction (null treated as `false`). *)
  val andb : bool t * bool t -> bool t

  (* `orb (a, b)` is 2-valued disjunction (null treated as `false`). *)
  val orb : bool t * bool t -> bool t

  (* `notb a` is 2-valued negation. *)
  val notb : bool t -> bool t

  (* `isNull e` is `true` iff `e` evaluates to missing. *)
  val isNull : 'a t -> bool t

  (* `isNotNull e` is `true` iff `e` evaluates to a non-null value. *)
  val isNotNull : 'a t -> bool t

  (* `coalesce (a, b)` returns `a` when non-null, otherwise `b`. *)
  val coalesce : 'a t * 'a t -> 'a t

  (* `coalesceList es` returns the first non-null expression in `es`. *)
  val coalesceList : 'a t list -> 'a t

  (* `isIn (e, xs)` tests whether `e` equals any element of `xs`. *)
  val isIn : 'a t * 'a list -> bool t

  (* `between (e, lo, hi)` tests `lo <= e <= hi`. *)
  val between : 'a t * 'a t * 'a t -> bool t

  (* `eq3 (a, b)` is 3-valued Kleene equality (null operand yields null). *)
  val eq3 : 'a t * 'a t -> bool t

  (* `ne3 (a, b)` is 3-valued Kleene inequality. *)
  val ne3 : 'a t * 'a t -> bool t

  (* `lt3 (a, b)` is 3-valued Kleene less-than. *)
  val lt3 : 'a t * 'a t -> bool t

  (* `le3 (a, b)` is 3-valued Kleene less-or-equal. *)
  val le3 : 'a t * 'a t -> bool t

  (* `gt3 (a, b)` is 3-valued Kleene greater-than. *)
  val gt3 : 'a t * 'a t -> bool t

  (* `ge3 (a, b)` is 3-valued Kleene greater-or-equal. *)
  val ge3 : 'a t * 'a t -> bool t

  (* `and3 (a, b)` is 3-valued Kleene conjunction (`false AND NULL = false`). *)
  val and3 : bool t * bool t -> bool t

  (* `or3 (a, b)` is 3-valued Kleene disjunction (`true OR NULL = true`). *)
  val or3 : bool t * bool t -> bool t

  (* `not3 a` is 3-valued Kleene negation (`NOT NULL = NULL`). *)
  val not3 : bool t -> bool t

  (* `isTrue e` coerces a 3-valued boolean expression to strict 2-valued `bool` (`NONE -> false`). *)
  val isTrue : bool t -> bool t

  (* ---- Expression Inspection & Symbolic Operators ---- *)

  (* `deps e` returns the set of column names referenced by `e` (used for projection pruning and Darwen FD propagation). *)
  val deps : 'a t -> FdSet.attr_set

  (* `selectHints e` extracts `ConstEq` and `AttrEq` Darwen FD hints from predicate `e`. *)
  val selectHints : bool t -> FdSet.select_hint list

  (* `isPushable e` is `true` iff `e` contains only pure SQL-translatable AST nodes (no host `map`/`mapOpt` closures). *)
  val isPushable : 'a t -> bool

  (* `showExpr e` formats `e` as a human-readable string for `explain` plans. *)
  val showExpr : 'a t -> string

  (* Symbolic expression operators for callers defining local infix fixities. *)
  structure Ops : sig
    (* `+~ (a, b)` is `add (a, b)`. *)
    val +~ : real t * real t -> real t
    (* `-~ (a, b)` is `sub (a, b)`. *)
    val -~ : real t * real t -> real t
    (* `*~ (a, b)` is `mul (a, b)`. *)
    val *~ : real t * real t -> real t
    (* `/~ (a, b)` is `divReal (a, b)`. *)
    val /~ : real t * real t -> real t
    (* `>~ (a, b)` is `gt (a, b)`. *)
    val >~ : real t * real t -> bool t
    (* `<~ (a, b)` is `lt (a, b)`. *)
    val <~ : real t * real t -> bool t
    (* `>=~ (a, b)` is `ge (a, b)`. *)
    val >=~ : real t * real t -> bool t
    (* `<=~ (a, b)` is `le (a, b)`. *)
    val <=~ : real t * real t -> bool t
    (* `=~ (a, b)` is `eq (a, b)`. *)
    val =~ : real t * real t -> bool t
    (* `<>~ (a, b)` is `ne (a, b)`. *)
    val <>~ : real t * real t -> bool t
    (* `&&~ (a, b)` is `andb (a, b)`. *)
    val &&~ : bool t * bool t -> bool t
    (* `||~ (a, b)` is `orb (a, b)`. *)
    val ||~ : bool t * bool t -> bool t
    (* `!~ a` is `notb a`. *)
    val !~ : bool t -> bool t
  end

  (* ---- Aggregates (Including Relational-OLAP `FILTER` & `GROUPING`) ---- *)

  (* Aggregate combinators for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`. *)
  structure Agg : sig
    (* Aggregate specification type (shared with `RelExpr.agg`). *)
    type spec = agg

    (* `outCol a` returns the output column witness produced by aggregate `a`. *)
    val outCol : spec -> RelCol.any_col

    (* `count out` counts all rows in each group into `int` column `out`. *)
    val count : int RelCol.col -> spec

    (* `countNonNull (out, src)` counts non-null values of `src` into `out`. *)
    val countNonNull : int RelCol.col * RelCol.any_col -> spec

    (* `countDistinct (out, src)` counts distinct non-null values of `src` into `out`. *)
    val countDistinct : int RelCol.col * RelCol.any_col -> spec

    (* `sum (out, src)` sums `real` column `src` into `out`. *)
    val sum : real RelCol.col * real RelCol.col -> spec

    (* `sumInt (out, src)` sums `int` column `src` into `out`. *)
    val sumInt : int RelCol.col * int RelCol.col -> spec

    (* `sumInt64 (out, src)` sums `Int64.int` column `src` into `out`. *)
    val sumInt64 : Int64.int RelCol.col * Int64.int RelCol.col -> spec

    (* `sumExpr out e` sums `real` expression `e` into `out`. *)
    val sumExpr : real RelCol.col -> real expr -> spec

    (* `sumIntExpr out e` sums `int` expression `e` into `out`. *)
    val sumIntExpr : int RelCol.col -> int expr -> spec

    (* `mean (out, src)` computes the arithmetic mean of `real` column `src` into `out`. *)
    val mean : real RelCol.col * real RelCol.col -> spec

    (* `meanExpr out e` computes the arithmetic mean of `real` expression `e` into `out`. *)
    val meanExpr : real RelCol.col -> real expr -> spec

    (* `min (out, src)` computes the minimum value of `src` into `out`. *)
    val min : 'a RelCol.col * 'a RelCol.col -> spec

    (* `max (out, src)` computes the maximum value of `src` into `out`. *)
    val max : 'a RelCol.col * 'a RelCol.col -> spec

    (* `std (out, src)` computes the sample standard deviation of `src` into `out`. *)
    val std : real RelCol.col * real RelCol.col -> spec

    (* `var (out, src)` computes the sample variance of `src` into `out`. *)
    val var : real RelCol.col * real RelCol.col -> spec

    (* `median (out, src)` computes the median of `src` into `out`. *)
    val median : real RelCol.col * real RelCol.col -> spec

    (* `quantile (out, src, q)` computes the `q`-quantile (`0.0 <= q <= 1.0`) of `src` into `out`. *)
    val quantile : real RelCol.col * real RelCol.col * real -> spec

    (* `first (out, src)` picks the first non-null value of `src` in the group. *)
    val first : 'a RelCol.col * 'a RelCol.col -> spec

    (* `last (out, src)` picks the last non-null value of `src` in the group. *)
    val last : 'a RelCol.col * 'a RelCol.col -> spec

    (* `collect (out, src)` collects non-null values of `src` into a list column `out`. *)
    val collect : 'a list RelCol.col * 'a RelCol.col -> spec

    (* `the (out, src)` asserts every non-null value in the group is identical and returns it, raising `Domain` otherwise. *)
    val the : 'a RelCol.col * 'a RelCol.col -> spec

    (* `fold {out, src, init, step}` reduces non-null values of `src` using custom SML accumulator `step`. *)
    val fold : {out : 'b RelCol.col, src : 'a RelCol.col, init : 'b, step : 'a * 'b -> 'b} -> spec

    (* `foldExpr {out, expr, init, step}` reduces non-null values of expression `expr` using `step`. *)
    val foldExpr : {out : 'b RelCol.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} -> spec

    (* `filter (pred, a)` evaluates aggregate `a` only over rows in each group satisfying `pred` (SQL `FILTER (WHERE ...)`). *)
    val filter : bool expr * spec -> spec

    (* `grouping (out, cols)` emits the SQL `GROUPING` subtotal bitmask into `out` (`1` where rolled up, `0` where active). *)
    val grouping : int RelCol.col * RelCol.any_col list -> spec
  end

  (* ---- Sort Orders & As-Of Directions ---- *)

  (* Sort and as-of join direction combinators. *)
  structure Order : sig
    (* Sort order specification (shared with `RelExpr.sort_spec`). *)
    type sort_spec = sort_spec

    (* As-of join direction (shared with `RelExpr.asof_dir`). *)
    type 'k asof_dir = 'k asof_dir

    (* `asc c` sorts column `c` ascending with nulls first. *)
    val asc : 'a RelCol.col -> sort_spec

    (* `desc c` sorts column `c` descending with nulls last. *)
    val desc : 'a RelCol.col -> sort_spec

    (* `ascNullsLast c` sorts column `c` ascending with nulls last. *)
    val ascNullsLast : 'a RelCol.col -> sort_spec

    (* `descNullsFirst c` sorts column `c` descending with nulls first. *)
    val descNullsFirst : 'a RelCol.col -> sort_spec

    (* Matches the greatest right key `<=` left key. *)
    val backward : 'k asof_dir

    (* Matches the least right key `>=` left key. *)
    val forward : 'k asof_dir

    (* `nearest dist` matches the closest right key under distance metric `dist`. *)
    val nearest : ('k * 'k -> real) -> 'k asof_dir

    (* `withTolerance (dir, ok)` restricts as-of matches to key pairs satisfying `ok (leftKey, rightKey)`. *)
    val withTolerance : 'k asof_dir * ('k * 'k -> bool) -> 'k asof_dir
  end

  (* ---- Single-Pass Window Specifications ---- *)

  (* Partitioned window function combinators evaluated in a single pass per partition. *)
  structure Win : sig
    (* Rolling operator tag (shared with `RelExpr.rolling_op`). *)
    datatype rolling_op = datatype rolling_op

    (* Window specification (shared with `RelExpr.win_spec`). *)
    type spec = win_spec

    (* `rowNumber out` assigns 1-based row numbers within each partition. *)
    val rowNumber : int RelCol.col -> spec

    (* `rank out` assigns standard competition ranks with gaps on ties. *)
    val rank : int RelCol.col -> spec

    (* `denseRank out` assigns dense ranks without gaps on ties. *)
    val denseRank : int RelCol.col -> spec

    (* `ntile (out, buckets)` divides each partition into `buckets` nearly equal 1-based tiles. *)
    val ntile : int RelCol.col * int -> spec

    (* `percentRank out` computes `(rank - 1) / (n - 1)` in `[0.0, 1.0]`. *)
    val percentRank : real RelCol.col -> spec

    (* `cumeDist out` computes cumulative distribution `peers_up_to_row / n`. *)
    val cumeDist : real RelCol.col -> spec

    (* `lag {out, src, offset, default}` reads `src` from `offset` rows earlier in the partition. *)
    val lag : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec

    (* `lead {out, src, offset, default}` reads `src` from `offset` rows later in the partition. *)
    val lead : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec

    (* `cumsum (out, src)` computes the cumulative sum of `real` column `src`. *)
    val cumsum : real RelCol.col * real RelCol.col -> spec

    (* `cumsumInt (out, src)` computes the cumulative sum of `int` column `src`. *)
    val cumsumInt : int RelCol.col * int RelCol.col -> spec

    (* `cumprod (out, src)` computes the cumulative product of `real` column `src`. *)
    val cumprod : real RelCol.col * real RelCol.col -> spec

    (* `cummin (out, src)` computes the running minimum of `src`. *)
    val cummin : 'a RelCol.col * 'a RelCol.col -> spec

    (* `cummax (out, src)` computes the running maximum of `src`. *)
    val cummax : 'a RelCol.col * 'a RelCol.col -> spec

    (* `rolling {out, src, windowSize, minPeriods, aggOp}` computes a trailing count-based rolling aggregate. *)
    val rolling : {out : real RelCol.col, src : real RelCol.col, windowSize : int,
                   minPeriods : int, aggOp : rolling_op} -> spec

    (* `rollingRange {out, src, by, inWindow, aggOp}` computes a trailing range-based rolling aggregate over monotonic key `by`. *)
    val rollingRange : {out : real RelCol.col, src : real RelCol.col, by : 'k RelCol.col,
                        inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
  end
end
