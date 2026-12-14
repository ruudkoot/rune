(* Signatures for KRelFn, SignedKRelFn, DBSP Z-sets (ZRel), aggregate/window
   helpers, and functorized static-schema SchemaTableFn. *)

signature K_REL =
sig
  type weight
  type 'r rel

  val empty : 'r OrdHash.t -> 'r rel
  val singleton : 'r OrdHash.t -> 'r * weight -> 'r rel
  val singletonOne : 'r OrdHash.t -> 'r -> 'r rel
  val fromWeightedList : 'r OrdHash.t -> ('r * weight) list -> 'r rel
  val fromList : 'r OrdHash.t -> 'r list -> 'r rel
  val toWeightedList : 'r rel -> ('r * weight) list
  val support : 'r rel -> 'r list
  val supportSize : 'r rel -> int
  val isEmpty : 'r rel -> bool
  val weight : 'r rel -> 'r -> weight
  val member : 'r rel -> 'r -> bool
  val equal : 'r rel * 'r rel -> bool
  val ordOf : 'r rel -> 'r OrdHash.t
  val totalWeight : 'r rel -> weight

  val add : 'r rel * 'r rel -> 'r rel
  val union : 'r rel * 'r rel -> 'r rel
  val scale : weight -> 'r rel -> 'r rel
  val filter : ('r -> bool) -> 'r rel -> 'r rel
  val select : ('r -> bool) -> 'r rel -> 'r rel
  val map : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
  val project : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
  val extend : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
  val rename : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
  val product : 'c OrdHash.t -> ('a * 'b -> 'c) -> 'a rel * 'b rel -> 'c rel
  val equijoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val naturalJoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val thetaJoin : {
    pred : 'a * 'b -> bool,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val semijoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t
  } -> 'a rel * 'b rel -> 'a rel
  val semijoinWeighted : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t
  } -> 'a rel * 'b rel -> 'a rel
  val antijoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t
  } -> 'a rel * 'b rel -> 'a rel
  val leftJoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineSome : 'a * 'b -> 'c,
    combineNone : 'a -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val rightJoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineSome : 'a * 'b -> 'c,
    combineNone : 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val fullJoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineBoth : 'a * 'b -> 'c,
    combineLeft : 'a -> 'c,
    combineRight : 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> 'c rel
  val divide : {
    projA : 'a -> 'ka,
    projB : 'a -> 'kb,
    keyAOrd : 'ka OrdHash.t,
    keyBOrd : 'kb OrdHash.t
  } -> 'a rel * 'kb rel -> 'ka rel
  val groupBy : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    agg : 'k * ('a * weight) list -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> 'c rel
  val groupSumWith : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    weightToInt : weight -> int,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> 'c rel
  val distinctSupport : 'a rel -> 'a rel
  val differenceSupport : 'a rel * 'a rel -> 'a rel
  val intersect : 'a rel * 'a rel -> 'a rel
  val intersectWith : (weight * weight -> weight) -> 'a rel * 'a rel -> 'a rel
  val explode : 'c OrdHash.t -> ('a -> 'b list) -> ('a * 'b -> 'c) -> 'a rel -> 'c rel
  val foldl : ('a * weight * 'acc -> 'acc) -> 'acc -> 'a rel -> 'acc
  val app : ('a * weight -> unit) -> 'a rel -> unit
end

signature SIGNED_K_REL =
sig
  include K_REL
  val negate : 'a rel -> 'a rel
  val sub : 'a rel * 'a rel -> 'a rel
end

signature DBSP_REL =
sig
  include SIGNED_K_REL where type weight = int

  val distinct : 'a rel -> 'a rel
  val groupSum : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> 'c rel
  val groupSumReal : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> real,
    combine : 'k * real -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> 'c rel

  val selectDelta : ('a -> bool) -> 'a rel -> 'a rel
  val projectDelta : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
  val joinDelta : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'a rel * 'b rel * 'b rel -> 'c rel

  type ('a, 'b, 'k, 'c) join_state
  val initJoin : {
    leftKey : 'a -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : 'a * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel * 'b rel -> ('a, 'b, 'k, 'c) join_state * 'c rel
  val stepJoin : ('a, 'b, 'k, 'c) join_state * 'a rel * 'b rel
                 -> ('a, 'b, 'k, 'c) join_state * 'c rel

  type ('a, 'k, 'c) group_sum_state
  val initGroupSum : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> int,
    combine : 'k * int -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> ('a, 'k, 'c) group_sum_state * 'c rel
  val groupSumDelta : ('a, 'k, 'c) group_sum_state * 'a rel
                      -> ('a, 'k, 'c) group_sum_state * 'c rel

  type ('a, 'k, 'c) group_sum_real_state
  val initGroupSumReal : {
    key : 'a -> 'k,
    keyOrd : 'k OrdHash.t,
    value : 'a -> real,
    combine : 'k * real -> 'c,
    outOrd : 'c OrdHash.t
  } -> 'a rel -> ('a, 'k, 'c) group_sum_real_state * 'c rel
  val groupSumRealDelta : ('a, 'k, 'c) group_sum_real_state * 'a rel
                          -> ('a, 'k, 'c) group_sum_real_state * 'c rel

  type 'a distinct_state
  val initDistinct : 'a OrdHash.t -> 'a rel -> 'a distinct_state * 'a rel
  val distinctDelta : 'a distinct_state * 'a rel -> 'a distinct_state * 'a rel
end

signature V4_AGG =
sig
  val count : ('a * 'w) list -> int
  val countWeighted : ('a * int) list -> int
  val sumInt : ('a -> int) -> ('a * 'w) list -> int
  val sumWeightedInt : ('a -> int) -> ('a * int) list -> int
  val sumReal : ('a -> real) -> ('a * 'w) list -> real
  val sumWeightedReal : ('a -> real) -> ('a * int) list -> real
  val mean : ('a -> real) -> ('a * 'w) list -> real
  val minBy : ('a -> 'v) -> ('v * 'v -> order) -> ('a * 'w) list -> 'v option
  val maxBy : ('a -> 'v) -> ('v * 'v -> order) -> ('a * 'w) list -> 'v option
  val std : ('a -> real) -> ('a * 'w) list -> real
  val variance : ('a -> real) -> ('a * 'w) list -> real
  val median : ('a -> real) -> ('a * 'w) list -> real
  val quantile : Stats.quantile_type -> ('a -> real) -> real -> ('a * 'w) list -> real
  val first : ('a * 'w) list -> 'a option
  val last : ('a * 'w) list -> 'a option
  val collect : ('a * 'w) list -> 'a list
  val the : ('a -> 'v) -> ('v * 'v -> bool) -> ('a * 'w) list -> 'v
  val foldRows : ('a * 'b -> 'b) -> 'b -> ('a * 'w) list -> 'b
end

signature V4_WINDOW =
sig
  datatype rolling_agg = RollMean | RollSum | RollMin | RollMax | RollStd
  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  val orderBy : ('a * 'a -> order) -> 'a list -> 'a list
  val orderByList : ('a * 'a -> order) list -> 'a list -> 'a list
  val head : int -> 'a list -> 'a list
  val tail : int -> 'a list -> 'a list
  val slice : int * int -> 'a list -> 'a list
  val dropDuplicates : ('k OrdHash.t * ('a -> 'k)) -> 'a list -> 'a list
  val sampleList : {n : int, seed : Word64.word, replace : bool} -> 'a list -> 'a list

  val rowNumber : {partitionBy : 'a -> 'p, partOrd : 'p OrdHash.t} -> 'a list -> ('a * int) list
  val rank : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    orderBy : 'a * 'a -> order
  } -> 'a list -> ('a * int) list
  val denseRank : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    orderBy : 'a * 'a -> order
  } -> 'a list -> ('a * int) list
  val lag : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    offset : int,
    get : 'a -> 'v
  } -> 'a list -> ('a * 'v option) list
  val lead : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    offset : int,
    get : 'a -> 'v
  } -> 'a list -> ('a * 'v option) list
  val cumsum : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> real
  } -> 'a list -> ('a * real) list
  val cumprod : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> real
  } -> 'a list -> ('a * real) list
  val cummin : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> real
  } -> 'a list -> ('a * real) list
  val cummax : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> real
  } -> 'a list -> ('a * real) list
  val rollingCount : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    window : int,
    minPeriods : int,
    agg : rolling_agg,
    get : 'a -> real
  } -> 'a list -> ('a * real option) list
  val rollingRange : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    time : 'a -> real,
    windowSpan : real,
    minPeriods : int,
    agg : rolling_agg,
    get : 'a -> real
  } -> 'a list -> ('a * real option) list
  val asofJoin : {
    leftPart : 'a -> 'p,
    rightPart : 'b -> 'p,
    partOrd : 'p OrdHash.t,
    leftTime : 'a -> real,
    rightTime : 'b -> real,
    direction : asof_dir,
    tolerance : real option,
    combine : 'a * 'b option -> 'c
  } -> 'a list * 'b list -> 'c list
  val ffill : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> 'v option,
    set : 'a * 'v option -> 'a
  } -> 'a list -> 'a list
  val bfill : {
    partitionBy : 'a -> 'p,
    partOrd : 'p OrdHash.t,
    get : 'a -> 'v option,
    set : 'a * 'v option -> 'a
  } -> 'a list -> 'a list
  val hstack : ('a * 'b -> 'c) -> 'a list * 'b list -> 'c list
  val toCanonical : {
    workload : string,
    ordered : bool,
    columns : (string * string) list,
    toCells : 'a -> ParityHarness.cell list
  } -> 'a list -> ParityHarness.table
end

signature SCHEMA_KEY =
sig
  type 'r key_spec = {
    name : string,
    compare : 'r * 'r -> order,
    hasNaN : 'r -> bool,
    show : 'r -> string
  }

  val make : {name : string, get : 'r -> 'k, ord : 'k OrdHash.t} -> 'r key_spec
  val makeReal : {name : string, get : 'r -> real} -> 'r key_spec
  val makeWithNaN : {
    name : string,
    get : 'r -> 'k,
    ord : 'k OrdHash.t,
    hasNaN : 'k -> bool
  } -> 'r key_spec
end

signature SCHEMA =
sig
  type row
  type key_spec = {
    name : string,
    compare : row * row -> order,
    hasNaN : row -> bool,
    show : row -> string
  }

  val tableName : string
  val rowOrd : row OrdHash.t
  val columns : (string * string) list
  val keys : key_spec list
  val toCells : row -> ParityHarness.cell list
  val fromCells : ParityHarness.cell list -> row option
end

signature SCHEMA_TABLE =
sig
  type row
  type t
  type ordered
  type 'a bool_rel

  datatype rolling_agg = RollMean | RollSum | RollMin | RollMax | RollStd
  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  exception KeyConflict of {keyName : string, existing : string, incoming : string}
  exception NaNKey
  exception MissingKey of string
  exception SchemaMismatch of string

  val empty : t
  val emptyStrict : t
  val withRejectNaN : bool -> t -> t
  val rejectNaN : t -> bool
  val singleton : row -> t
  val fromList : row list -> t
  val fromListStrict : row list -> t
  val toList : t -> row list
  val toBoolRel : t -> row bool_rel
  val fromBoolRel : row bool_rel -> t
  val fromBoolRelStrict : row bool_rel -> t
  val size : t -> int
  val isEmpty : t -> bool
  val member : row * t -> bool

  val insert : row * t -> t
  val upsert : row * t -> t
  val insertWith : (row * row -> row) -> row * t -> t
  val delete : row * t -> t
  val update : (row -> bool) -> (row -> row) -> t -> t
  val lookupKey : string -> (row -> order) -> t -> row option
  val lookupLike : string -> row -> t -> row option
  val rangeLookup : string -> (row -> order) * (row -> order) -> t -> row list

  val select : (row -> bool) -> t -> t
  val union : t * t -> t
  val difference : t * t -> t
  val intersect : t * t -> t
  val semijoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t
  } -> t * 'b bool_rel -> t
  val antijoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t
  } -> t * 'b bool_rel -> t

  val project : 'b OrdHash.t -> (row -> 'b) -> t -> 'b bool_rel
  val extend : 'b OrdHash.t -> (row -> 'b) -> t -> 'b bool_rel
  val rename : 'b OrdHash.t -> (row -> 'b) -> t -> 'b bool_rel
  val product : 'c OrdHash.t -> (row * 'b -> 'c) -> t * 'b bool_rel -> 'c bool_rel
  val equijoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : row * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val naturalJoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combine : row * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val thetaJoin : {
    pred : row * 'b -> bool,
    combine : row * 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val leftJoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineSome : row * 'b -> 'c,
    combineNone : row -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val rightJoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineSome : row * 'b -> 'c,
    combineNone : 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val fullJoin : {
    leftKey : row -> 'k,
    rightKey : 'b -> 'k,
    keyOrd : 'k OrdHash.t,
    combineBoth : row * 'b -> 'c,
    combineLeft : row -> 'c,
    combineRight : 'b -> 'c,
    outOrd : 'c OrdHash.t
  } -> t * 'b bool_rel -> 'c bool_rel
  val divide : {
    projA : row -> 'ka,
    projB : row -> 'kb,
    keyAOrd : 'ka OrdHash.t,
    keyBOrd : 'kb OrdHash.t
  } -> t * 'kb bool_rel -> 'ka bool_rel
  val groupBy : {
    key : row -> 'k,
    keyOrd : 'k OrdHash.t,
    agg : 'k * (row * bool) list -> 'c,
    outOrd : 'c OrdHash.t
  } -> t -> 'c bool_rel

  val orderBy : (row * row -> order) -> t -> ordered
  val orderByList : (row * row -> order) list -> t -> ordered
  val orderedFromList : row list -> ordered
  val orderedToList : ordered -> row list
  val orderedSize : ordered -> int
  val toUnordered : ordered -> t
  val head : int -> ordered -> ordered
  val tail : int -> ordered -> ordered
  val slice : int * int -> ordered -> ordered
  val orderedConcat : ordered * ordered -> ordered
  val dropDuplicates : ('k OrdHash.t * (row -> 'k)) -> ordered -> ordered
  val rowNumber : {partitionBy : row -> 'p, partOrd : 'p OrdHash.t} -> ordered -> (row * int) list
  val rank : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    orderBy : row * row -> order
  } -> ordered -> (row * int) list
  val denseRank : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    orderBy : row * row -> order
  } -> ordered -> (row * int) list
  val lag : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    offset : int,
    get : row -> 'v
  } -> ordered -> (row * 'v option) list
  val lead : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    offset : int,
    get : row -> 'v
  } -> ordered -> (row * 'v option) list
  val cumsum : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    get : row -> real
  } -> ordered -> (row * real) list
  val cumprod : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    get : row -> real
  } -> ordered -> (row * real) list
  val cummin : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    get : row -> real
  } -> ordered -> (row * real) list
  val cummax : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    get : row -> real
  } -> ordered -> (row * real) list
  val rollingCount : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    window : int,
    minPeriods : int,
    agg : rolling_agg,
    get : row -> real
  } -> ordered -> (row * real option) list
  val rollingRange : {
    partitionBy : row -> 'p,
    partOrd : 'p OrdHash.t,
    time : row -> real,
    windowSpan : real,
    minPeriods : int,
    agg : rolling_agg,
    get : row -> real
  } -> ordered -> (row * real option) list
  val asofJoin : {
    leftPart : row -> 'p,
    rightPart : 'b -> 'p,
    partOrd : 'p OrdHash.t,
    leftTime : row -> real,
    rightTime : 'b -> real,
    direction : asof_dir,
    tolerance : real option,
    combine : row * 'b option -> 'c
  } -> ordered * 'b list -> 'c list

  val sample : {n : int, seed : Word64.word, replace : bool} -> t -> t
  val describe : t -> {
    column : string,
    count : int,
    nullCount : int,
    mean : real,
    sd : real,
    min : real,
    q25 : real,
    median : real,
    q75 : real,
    max : real
  } list
  val describeCanonical : string -> t -> ParityHarness.table
  val pivotDynamic : {
    workload : string,
    index : row -> 'k,
    indexOrd : 'k OrdHash.t,
    indexCols : (string * string) list,
    indexCells : 'k -> ParityHarness.cell list,
    colKey : row -> string,
    value : row -> ParityHarness.cell,
    agg : ParityHarness.cell list -> ParityHarness.cell
  } -> t -> ParityHarness.table
  val pivotStatic : {
    index : row -> 'k,
    indexOrd : 'k OrdHash.t,
    colKey : row -> string,
    value : row -> 'v,
    build : 'k * (string -> 'v list) -> 'c,
    outOrd : 'c OrdHash.t
  } -> t -> 'c bool_rel
  val melt : {
    unpivot : row -> ('var * 'val) list,
    combine : row * 'var * 'val -> 'c,
    outOrd : 'c OrdHash.t
  } -> t -> 'c bool_rel
  val explode : {
    extract : row -> 'v list,
    combine : row * 'v -> 'c,
    outOrd : 'c OrdHash.t
  } -> t -> 'c bool_rel
  val fillMissingRows : (row -> row) -> t -> t
  val dropMissingRows : (row -> bool) -> t -> t

  val toCanonical : string -> t -> ParityHarness.table
  val orderedToCanonical : string -> ordered -> ParityHarness.table
  val toCsvString : Csv.config -> t -> string
  val writeCsvFile : Csv.config -> string -> t -> unit
  val fromCsvString : Csv.config -> string -> t
  val fromCsvFile : Csv.config -> string -> t
  val toJson : t -> Json.value
  val toJsonString : t -> string
  val fromJson : Json.value -> t
  val writeSqlite : Sqlite.db -> {table : string, dropIfExists : bool} -> t -> unit
  val loadSqlite : Sqlite.db -> string -> t
  val loadSqliteCounted : SqliteBridge.step_counter -> Sqlite.db -> string -> t
  val querySqlite : Sqlite.db * string * SqliteValue.value list -> t
  val querySqliteCounted : SqliteBridge.step_counter -> Sqlite.db * string * SqliteValue.value list -> t
  val toTableFmtInput : string option -> t -> TableFmt.input
  val orderedToTableFmtInput : string option -> ordered -> TableFmt.input
  val format : TableFmt.config -> string option -> t -> string
  val formatOrdered : TableFmt.config -> string option -> ordered -> string
  val replPretty : t -> Compiler.pretty
  val replOrderedPretty : ordered -> Compiler.pretty
  val installPrinters : unit -> unit
end
