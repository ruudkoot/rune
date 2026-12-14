(* Pure-Library Hybrid Relation API over --experimental-records (V9 / M12B).
   Preserves V7-compatible ergonomics (#lab, _ordHash, {r with ...},
   {r where ...}, r \ {l}, r1 ++ r2) while eliminating V7's O(N^2) cliffs
   with O(N) bulk hash/merge construction, O(1)/O(log N) persistent HAMT/AVL
   OLTP mutations, binary-search rangeLookup/asofJoin, and O(N) sliding windows. *)
signature V9_REL =
sig
  datatype index_policy = EagerAvl | EagerHash | LazyMemo
  datatype keep_mode = KeepFirst | KeepLast
  datatype asof_direction = Backward | Forward | Nearest

  exception KeyConflict of string
  exception InvalidKeySpec of string
  exception MissingColumn of string
  exception SizeMismatch of string
  exception EmptyRelation of string
  exception NaNKey

  type 'k dict = {
    compare : 'k * 'k -> order,
    hash : 'k -> word,
    show : 'k -> string
  }

  type ('r, 'k) key
  type 'r any_key

  type 'r col_desc = {
    name : string,
    ty : string,
    toCell : 'r -> ParityHarness.cell,
    toText : 'r -> string option,
    toReal : ('r -> real option) option,
    toSql : 'r -> SqliteValue.value
  }

  type 'r spec = {
    name : string option,
    policy : index_policy,
    keys : 'r any_key list,
    rowEqual : ('r * 'r -> bool) option,
    columns : 'r col_desc list,
    fds : (string list * string list) list
  }

  type 'r rel
  type 'r ordered

  type describe_row = {
    column : string,
    count : int,
    nullCount : int,
    mean : real option,
    std : real option,
    min : real option,
    q25 : real option,
    median : real option,
    q75 : real option,
    max : real option
  }

  (* ---- Key & Column Descriptors ---- *)
  val key : string -> string list -> ('r -> 'k) -> 'k dict -> ('r, 'k) key
  val uniqueKey : string -> string list -> ('r -> 'k) -> 'k dict -> ('r, 'k) key
  val secondaryKey : string -> string list -> ('r -> 'k) -> 'k dict -> ('r, 'k) key
  val anyKey : ('r, 'k) key -> 'r any_key
  val keyName : ('r, 'k) key -> string
  val keyAttrs : ('r, 'k) key -> string list
  val guardNaN : ('k * 'k -> order) -> ('k * 'k -> order)
  val strictRealDict : real dict

  structure Col :
  sig
    val int : string * ('r -> int) -> 'r col_desc
    val intOpt : string * ('r -> int option) -> 'r col_desc
    val int64 : string * ('r -> Int64.int) -> 'r col_desc
    val word : string * ('r -> word) -> 'r col_desc
    val real : string * ('r -> real) -> 'r col_desc
    val realOpt : string * ('r -> real option) -> 'r col_desc
    val bool : string * ('r -> bool) -> 'r col_desc
    val string : string * ('r -> string) -> 'r col_desc
    val stringOpt : string * ('r -> string option) -> 'r col_desc
    val custom : {
      name : string,
      ty : string,
      toCell : 'r -> ParityHarness.cell,
      toText : 'r -> string option,
      toReal : ('r -> real option) option,
      toSql : 'r -> SqliteValue.value
    } -> 'r col_desc
  end

  (* ---- Core Constructors & Inspection ---- *)
  val makeSpec : {
    name : string option,
    policy : index_policy,
    keys : 'r any_key list,
    rowEqual : ('r * 'r -> bool) option,
    columns : 'r col_desc list,
    fds : (string list * string list) list
  } -> 'r spec

  val empty : 'r spec -> 'r rel
  val singleton : 'r spec -> 'r -> 'r rel
  val fromList : 'r spec -> 'r list -> 'r rel
  val fromVector : 'r spec -> 'r vector -> 'r rel
  val toList : 'r rel -> 'r list
  val toVector : 'r rel -> 'r vector
  val toSortedList : 'r rel -> 'r list
  val size : 'r rel -> int
  val isEmpty : 'r rel -> bool
  val specOf : 'r rel -> 'r spec
  val fdsOf : 'r rel -> FdSet.t
  val candidateKeys : 'r rel -> string list list
  val verifyFds : ('r * string -> string) -> 'r rel -> (FdSet.fd * 'r * 'r) option
  val memoBuilds : 'r rel -> int

  (* ---- D6 Conflict Policies & O(1)/O(log N) Indexed OLTP ---- *)
  val insert : 'r -> 'r rel -> 'r rel
  val upsert : 'r -> 'r rel -> 'r rel
  val insertWith : ('r * 'r -> 'r) -> 'r -> 'r rel -> 'r rel
  val delete : ('r -> bool) -> 'r rel -> 'r rel
  val deleteByKey : ('r, 'k) key -> 'k -> 'r rel -> 'r rel
  val lookup : ('r, 'k) key -> 'k -> 'r rel -> 'r list
  val rangeLookup : ('r, 'k) key -> 'k option -> 'k option -> 'r rel -> 'r list

  (* ---- Relational Algebra ---- *)
  val select : ('r -> bool) -> 'r rel -> 'r rel
  val selectWithFds : FdSet.select_hint list -> ('r -> bool) -> 'r rel -> 'r rel
  val project : {
    keep : string list,
    spec : 'r2 spec option,
    proj : 'r -> 'r2
  } -> 'r rel -> 'r2 rel
  val extend : {
    newAttr : string,
    deps : string list,
    spec : 'r2 spec,
    f : 'r -> 'r2
  } -> 'r rel -> 'r2 rel
  val rename : {
    mapping : (string * string) list,
    spec : 'r2 spec,
    f : 'r -> 'r2
  } -> 'r rel -> 'r2 rel
  val update : ('r -> 'r) -> 'r rel -> 'r rel

  val union : 'r rel * 'r rel -> 'r rel
  val difference : 'r rel * 'r rel -> 'r rel
  val intersect : 'r rel * 'r rel -> 'r rel
  val product : 'r3 spec -> ('r1 * 'r2 -> 'r3) -> 'r1 rel * 'r2 rel -> 'r3 rel

  val equijoinOn : {
    leftKey : 'r1 -> 'k,
    rightKey : 'r2 -> 'k,
    dict : 'k dict,
    eqPairs : (string * string) list,
    spec : 'r3 spec,
    merge : 'r1 * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel

  val naturalJoin : {
    leftKey : 'r1 -> 'k,
    rightKey : 'r2 -> 'k,
    dict : 'k dict,
    commonAttrs : string list,
    spec : 'r3 spec,
    merge : 'r1 * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel

  val thetaJoin : ('r1 * 'r2 -> bool) -> 'r3 spec -> ('r1 * 'r2 -> 'r3) -> 'r1 rel * 'r2 rel -> 'r3 rel
  val semijoin : ('r1 -> 'k) -> ('r2 -> 'k) -> 'k dict -> 'r1 rel * 'r2 rel -> 'r1 rel
  val antijoin : ('r1 -> 'k) -> ('r2 -> 'k) -> 'k dict -> 'r1 rel * 'r2 rel -> 'r1 rel
  val leftJoin : {
    leftKey : 'r1 -> 'k,
    rightKey : 'r2 -> 'k,
    dict : 'k dict,
    spec : 'r3 spec,
    onMatch : 'r1 * 'r2 -> 'r3,
    onLeftOnly : 'r1 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val rightJoin : {
    leftKey : 'r1 -> 'k,
    rightKey : 'r2 -> 'k,
    dict : 'k dict,
    spec : 'r3 spec,
    onMatch : 'r1 * 'r2 -> 'r3,
    onRightOnly : 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val fullJoin : {
    leftKey : 'r1 -> 'k,
    rightKey : 'r2 -> 'k,
    dict : 'k dict,
    spec : 'r3 spec,
    onMatch : 'r1 * 'r2 -> 'r3,
    onLeftOnly : 'r1 -> 'r3,
    onRightOnly : 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel

  val divide : {
    groupKey : 'r1 -> 'g,
    groupDict : 'g dict,
    matchKey : 'r1 -> 'm,
    divKey : 'r2 -> 'm,
    matchDict : 'm dict,
    spec : 'r3 spec,
    mkRow : 'r1 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel

  (* ---- Grouping & Aggregates ---- *)
  structure Agg :
  sig
    type ('r, 'a) t
    val count : ('r, int) t
    val countDistinct : ('r -> 'k) -> 'k dict -> ('r, int) t
    val sumInt : ('r -> int) -> ('r, int) t
    val sumReal : ('r -> real) -> ('r, real) t
    val mean : ('r -> real) -> ('r, real) t
    val minBy : ('r -> 'k) -> 'k dict -> ('r, 'k) t
    val maxBy : ('r -> 'k) -> 'k dict -> ('r, 'k) t
    val minReal : ('r -> real) -> ('r, real) t
    val maxReal : ('r -> real) -> ('r, real) t
    val variance : ('r -> real) -> ('r, real) t
    val std : ('r -> real) -> ('r, real) t
    val median : ('r -> real) -> ('r, real) t
    val quantile : real -> ('r -> real) -> ('r, real) t
    val stats : ('r -> real) -> ('r, {
      count : int,
      sum : real,
      mean : real,
      variance : real,
      std : real,
      min : real,
      max : real
    }) t
    val collect : ('r -> 'a) -> ('r, 'a list) t
    val map : ('a -> 'b) -> ('r, 'a) t -> ('r, 'b) t
    val custom : ('r list -> 'a) -> ('r, 'a) t
    val run : ('r, 'a) t -> 'r list -> 'a
  end

  val groupBy : {
    by : 'r -> 'k,
    byAttrs : string list,
    aggAttrs : string list,
    dict : 'k dict,
    spec : 'out spec,
    build : 'k * 'r list -> 'out
  } -> 'r rel -> 'out rel

  (* ---- DataFrame Convenience ---- *)
  val pivot : {
    rowKey : 'r -> 'k,
    rowDict : 'k dict,
    colSelector : 'r -> 'c,
    colValues : ('c * 'c -> bool) * 'c list,
    agg : ('r, 'v) Agg.t,
    spec : 'out spec,
    build : 'k * 'v list -> 'out
  } -> 'r rel -> 'out rel

  val melt : {
    spec : 'out spec,
    cols : (string * ('r -> 'v)) list,
    build : 'r * string * 'v -> 'out
  } -> 'r rel -> 'out rel

  val explode : {
    spec : 'out spec,
    items : 'r -> 'v list,
    build : 'r * 'v -> 'out
  } -> 'r rel -> 'out rel

  val describe : 'r rel -> describe_row list
  val sample : {n : int, seed : word} -> 'r rel -> 'r rel
  val dropDuplicates : ('r -> 'k) -> 'k dict -> keep_mode -> 'r rel -> 'r rel
  val fillMissing : ('r -> 'r) -> 'r rel -> 'r rel
  val dropMissing : ('r -> bool) -> 'r rel -> 'r rel

  (* ---- Tier 2 Ordered & Window Layer ---- *)
  val orderBy : ('r -> 'k) -> 'k dict -> 'r rel -> 'r ordered
  val orderByDesc : ('r -> 'k) -> 'k dict -> 'r rel -> 'r ordered
  val orderByCmp : ('r * 'r -> order) -> 'r rel -> 'r ordered
  val orderedFromList : 'r spec -> 'r list -> 'r ordered
  val orderedToList : 'r ordered -> 'r list
  val orderedToVector : 'r ordered -> 'r vector
  val orderedLength : 'r ordered -> int
  val orderedSlice : int * int -> 'r ordered -> 'r ordered
  val head : int -> 'r ordered -> 'r ordered
  val tail : int -> 'r ordered -> 'r ordered
  val toRel : 'r spec -> 'r ordered -> 'r rel

  val partitionBy : ('r -> 'k) -> 'k dict -> 'r ordered -> ('k * 'r ordered) list
  val window : int * int -> ('r list * 'r * 'r list -> 'a) -> 'r ordered -> 'a list
  val windowPartitioned : ('r -> 'k) -> 'k dict -> int * int -> ('r list * 'r * 'r list -> 'a) -> 'r ordered -> ('r * 'a) list
  val rolling : int -> ('r list -> 'a) -> 'r ordered -> 'a list
  val rollingRange : ('r -> real) -> real -> ('r list -> 'a) -> 'r ordered -> 'a list
  val rollingMean : {window : int, minPeriods : int, get : 'r -> real} -> 'r ordered -> real option list
  val rollingSum : {window : int, minPeriods : int, get : 'r -> real} -> 'r ordered -> real option list
  val rollingStd : {window : int, minPeriods : int, get : 'r -> real} -> 'r ordered -> real option list
  val rowNumber : 'r ordered -> int list
  val rank : ('r -> 'k) -> 'k dict -> 'r ordered -> int list
  val denseRank : ('r -> 'k) -> 'k dict -> 'r ordered -> int list
  val lag : int -> ('r -> 'a) -> 'r ordered -> 'a option list
  val lead : int -> ('r -> 'a) -> 'r ordered -> 'a option list
  val cumsum : ('r -> real) -> 'r ordered -> real list
  val cumprod : ('r -> real) -> 'r ordered -> real list
  val cummin : ('r -> real) -> 'r ordered -> real list
  val cummax : ('r -> real) -> 'r ordered -> real list

  val asofJoin : {
    direction : asof_direction,
    byLeft : 'r1 -> 'g,
    byRight : 'r2 -> 'g,
    groupDict : 'g dict,
    timeLeft : 'r1 -> real,
    timeRight : 'r2 -> real,
    tolerance : real option,
    spec : 'r3 spec,
    merge : 'r1 * 'r2 option -> 'r3
  } -> 'r1 ordered * 'r2 ordered -> 'r3 ordered

  (* ---- I/O, Formatting, REPL, Parity ---- *)
  val fromCsv : {config : Csv.config, spec : 'r spec, parseRow : string list * string list -> 'r} -> string -> 'r rel
  val fromCsvFile : {config : Csv.config, spec : 'r spec, parseRow : string list * string list -> 'r} -> string -> 'r rel
  val toCsv : Csv.config -> 'r rel -> string
  val writeCsv : Csv.config -> string -> 'r rel -> unit
  val fromJson : {spec : 'r spec, parseRow : Json.value list -> 'r} -> Json.value -> 'r rel
  val fromJsonString : {spec : 'r spec, parseRow : Json.value list -> 'r} -> string -> 'r rel
  val toJson : 'r rel -> Json.value
  val toJsonString : 'r rel -> string
  val fromSqlite : {db : Sqlite.db, sql : string, params : SqliteValue.value list, spec : 'r spec, parseRow : Sqlite.row -> 'r, counter : SqliteBridge.step_counter option} -> 'r rel
  val toSqlite : Sqlite.db -> {table : string, dropIfExists : bool, rowValues : 'r -> SqliteValue.value list} -> 'r rel -> unit
  val toSqliteAuto : Sqlite.db -> {table : string, dropIfExists : bool} -> 'r rel -> unit
  val toTableFmtInput : 'r rel -> TableFmt.input
  val toDoc : TableFmt.config -> 'r rel -> TableFmt.role Pretty.doc
  val format : TableFmt.config -> 'r rel -> string
  val toCanonical : {workload : string} -> 'r rel -> ParityHarness.table
  val installPrinters : unit -> unit
end
