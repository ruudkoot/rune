(* Signature for V1 Pure SML '97 Parametric Record Relations (Tier 1 unordered
   set relations with explicit non-empty keysets, pluggable indexing, full
   relational algebra, DataFrame helpers, and I/O / REPL / parity bridges). *)
signature V1_REL =
sig
  datatype index_policy = datatype V1Index.index_policy

  exception KeyConflict of string
  exception InvalidKeySpec of string
  exception MissingColumn of string
  exception SizeMismatch of string
  exception EmptyRelation of string
  exception NaNKey

  type ('r, 'k) key = ('r, 'k) V1Index.key
  type 'r any_key = 'r V1Index.any_key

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

  datatype keep_mode = KeepFirst | KeepLast

  structure Col :
  sig
    val int : string * ('r -> int) -> 'r col_desc
    val intOpt : string * ('r -> int option) -> 'r col_desc
    val int64 : string * ('r -> Int64.int) -> 'r col_desc
    val int64Opt : string * ('r -> Int64.int option) -> 'r col_desc
    val real : string * ('r -> real) -> 'r col_desc
    val realOpt : string * ('r -> real option) -> 'r col_desc
    val bool : string * ('r -> bool) -> 'r col_desc
    val boolOpt : string * ('r -> bool option) -> 'r col_desc
    val string : string * ('r -> string) -> 'r col_desc
    val stringOpt : string * ('r -> string option) -> 'r col_desc
    val date : string * ('r -> CivilDate.t) -> 'r col_desc
    val dateOpt : string * ('r -> CivilDate.t option) -> 'r col_desc
    val custom : {name : string, ty : string, show : 'r -> string option} -> 'r col_desc
  end

  structure Agg :
  sig
    type ('r, 'a) agg

    val count : ('r, int) agg
    val sumInt : ('r -> int) -> ('r, int) agg
    val sumReal : ('r -> real) -> ('r, real) agg
    val mean : ('r -> real) -> ('r, real) agg
    val minBy : ('r -> 'a) * ('a * 'a -> order) -> ('r, 'a option) agg
    val maxBy : ('r -> 'a) * ('a * 'a -> order) -> ('r, 'a option) agg
    val minReal : ('r -> real) -> ('r, real option) agg
    val maxReal : ('r -> real) -> ('r, real option) agg
    val var : ('r -> real) -> ('r, real) agg
    val varPop : ('r -> real) -> ('r, real) agg
    val std : ('r -> real) -> ('r, real) agg
    val stdPop : ('r -> real) -> ('r, real) agg
    val median : ('r -> real) -> ('r, real) agg
    val quantile : Stats.quantile_type -> real -> ('r -> real) -> ('r, real) agg
    val first : ('r -> 'a) -> ('r, 'a option) agg
    val last : ('r -> 'a) -> ('r, 'a option) agg
    val collect : ('r -> 'a) -> ('r, 'a list) agg
    val the : ('r -> 'a) * ('a * 'a -> bool) -> ('r, 'a) agg
    val fold : 'b -> ('r * 'b -> 'b) -> ('b -> 'a) -> ('r, 'a) agg
    val run : ('r, 'a) agg -> 'r list -> 'a
  end

  (* Key and schema spec builders *)
  val key : {name : string, unique : bool, get : 'r -> 'k, ordHash : 'k OrdHash.t} -> ('r, 'k) key
  val uniqueKey : {name : string, get : 'r -> 'k, ordHash : 'k OrdHash.t} -> ('r, 'k) key
  val secondaryKey : {name : string, unique : bool, get : 'r -> 'k, ordHash : 'k OrdHash.t} -> ('r, 'k) key
  val realKey : {name : string, unique : bool, get : 'r -> real, rejectNaN : bool} -> ('r, real) key
  val anyKey : ('r, 'k) key -> 'r any_key

  val spec : {
    name : string option,
    policy : index_policy,
    keys : 'r any_key list,
    rowEqual : ('r * 'r -> bool) option,
    columns : 'r col_desc list,
    fds : (string list * string list) list
  } -> 'r spec

  val simpleSpec : {
    policy : index_policy,
    primary : 'r any_key,
    rowEqual : ('r * 'r -> bool) option
  } -> 'r spec

  val describeSpec : index_policy -> describe_row spec

  (* Constructors, metadata & point/range access *)
  val empty : 'r spec -> 'r rel
  val singleton : 'r spec -> 'r -> 'r rel
  val fromList : 'r spec -> 'r list -> 'r rel
  val toList : 'r rel -> 'r list
  val toSortedList : 'r rel -> 'r list
  val size : 'r rel -> int
  val isEmpty : 'r rel -> bool
  val specOf : 'r rel -> 'r spec
  val policyOf : 'r rel -> index_policy
  val withPolicy : index_policy -> 'r rel -> 'r rel
  val withSpec : 'r spec -> 'r rel -> 'r rel
  val memoBuilds : 'r rel -> int

  val member : 'r -> 'r rel -> bool
  val memberKey : ('r, 'k) key -> 'k -> 'r rel -> bool
  val lookup : ('r, 'k) key -> 'k -> 'r rel -> 'r option
  val lookupAll : ('r, 'k) key -> 'k -> 'r rel -> 'r list
  val rangeLookup : ('r, 'k) key -> 'k * 'k -> 'r rel -> 'r list

  (* Persistent updates with D6 conflict policy *)
  val insert : 'r -> 'r rel -> 'r rel
  val upsert : 'r -> 'r rel -> 'r rel
  val insertWith : ('r * 'r -> 'r) -> 'r -> 'r rel -> 'r rel
  val delete : ('r, 'k) key -> 'k -> 'r rel -> 'r rel
  val deleteRow : 'r -> 'r rel -> 'r rel
  val deleteWhere : ('r -> bool) -> 'r rel -> 'r rel
  val update : ('r -> bool) -> ('r -> 'r) -> 'r rel -> 'r rel

  (* Core Relational Algebra *)
  val select : ('r -> bool) -> 'r rel -> 'r rel
  val project : {spec : 'r2 spec, map : 'r1 -> 'r2} -> 'r1 rel -> 'r2 rel
  val rename : {spec : 'r2 spec, map : 'r1 -> 'r2} -> 'r1 rel -> 'r2 rel
  val extend : {spec : 'r2 spec, map : 'r1 -> 'r2} -> 'r1 rel -> 'r2 rel
  val union : 'r rel * 'r rel -> 'r rel
  val unionWith : ('r * 'r -> 'r) -> 'r rel * 'r rel -> 'r rel
  val difference : 'r rel * 'r rel -> 'r rel
  val intersect : 'r rel * 'r rel -> 'r rel
  val product : {spec : 'r3 spec, combine : 'r1 * 'r2 -> 'r3} -> 'r1 rel * 'r2 rel -> 'r3 rel
  val equijoin : {
    leftKey : ('r1, 'k) key,
    rightKey : ('r2, 'k) key,
    spec : 'r3 spec,
    combine : 'r1 * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val naturalJoin : {
    leftKey : ('r1, 'k) key,
    rightKey : ('r2, 'k) key,
    spec : 'r3 spec,
    combine : 'r1 * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val thetaJoin : {
    pred : 'r1 * 'r2 -> bool,
    spec : 'r3 spec,
    combine : 'r1 * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val semijoin : {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key} -> 'r1 rel * 'r2 rel -> 'r1 rel
  val antijoin : {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key} -> 'r1 rel * 'r2 rel -> 'r1 rel
  val leftJoin : {
    leftKey : ('r1, 'k) key,
    rightKey : ('r2, 'k) key,
    spec : 'r3 spec,
    combine : 'r1 * 'r2 option -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val rightJoin : {
    leftKey : ('r1, 'k) key,
    rightKey : ('r2, 'k) key,
    spec : 'r3 spec,
    combine : 'r1 option * 'r2 -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val fullJoin : {
    leftKey : ('r1, 'k) key,
    rightKey : ('r2, 'k) key,
    spec : 'r3 spec,
    combine : 'r1 option * 'r2 option -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val divide : {
    divisorKey : ('r2, 'k) key,
    dividendDivisorKey : ('r1, 'k) key,
    quotientKey : ('r1, 'q) key,
    quotientOrdHash : 'q OrdHash.t,
    spec : 'r3 spec,
    makeRow : 'q -> 'r3
  } -> 'r1 rel * 'r2 rel -> 'r3 rel
  val groupBy : {
    get : 'r1 -> 'k,
    ordHash : 'k OrdHash.t,
    spec : 'r2 spec,
    build : 'k * 'r1 list -> 'r2
  } -> 'r1 rel -> 'r2 rel
  val groupByKey : {
    key : ('r1, 'k) key,
    spec : 'r2 spec,
    build : 'k * 'r1 list -> 'r2
  } -> 'r1 rel -> 'r2 rel
  val groupByAll : {
    spec : 'r2 spec,
    build : 'r1 list -> 'r2
  } -> 'r1 rel -> 'r2 rel

  (* DataFrame convenience *)
  val describe : 'r rel -> describe_row rel
  val sample : {n : int, seed : Word64.word, replace : bool} -> 'r rel -> 'r rel
  val sampleList : {n : int, seed : Word64.word, replace : bool} -> 'r rel -> 'r list
  val pivot : {
    rowKey : ('r1, 'k) key,
    colKey : 'r1 -> 'c,
    colOrdHash : 'c OrdHash.t,
    agg : 'r1 list -> 'v,
    spec : 'r2 spec,
    build : 'k * ('c -> 'v option) -> 'r2
  } -> 'r1 rel -> 'r2 rel
  val melt : {spec : 'r2 spec, unpivot : 'r1 -> 'r2 list} -> 'r1 rel -> 'r2 rel
  val explode : {items : 'r1 -> 'a list, spec : 'r2 spec, makeRow : 'r1 * 'a -> 'r2} -> 'r1 rel -> 'r2 rel
  val concat : 'r rel list -> 'r rel
  val concatWith : 'r spec -> 'r rel list -> 'r rel
  val vstack : 'r rel * 'r rel -> 'r rel
  val hstack : {spec : 'r3 spec, combine : 'r1 * 'r2 -> 'r3} -> 'r1 rel * 'r2 rel -> 'r3 rel
  val dropDuplicates : {by : ('r, 'k) key, keep : keep_mode} -> 'r rel -> 'r rel
  val dropDuplicatesBy : {get : 'r -> 'k, ordHash : 'k OrdHash.t, keep : keep_mode} -> 'r rel -> 'r rel
  val fillMissing : ('r -> 'r) -> 'r rel -> 'r rel
  val fillMissingWith : ('r rel -> 'r -> 'r) -> 'r rel -> 'r rel
  val dropMissing : ('r -> bool) -> 'r rel -> 'r rel

  (* I/O, formatting, REPL, and parity bridges *)
  val fromCsv : {config : Csv.config, spec : 'r spec, parseRow : string list * string list -> 'r} -> string -> 'r rel
  val fromCsvFile : {config : Csv.config, spec : 'r spec, parseRow : string list * string list -> 'r} -> string -> 'r rel
  val toCsv : Csv.config -> 'r rel -> string
  val writeCsv : Csv.config -> string -> 'r rel -> unit
  val fromJson : {spec : 'r spec, parseRow : Json.value list -> 'r} -> Json.value -> 'r rel
  val fromJsonString : {spec : 'r spec, parseRow : Json.value list -> 'r} -> string -> 'r rel
  val toJson : 'r rel -> Json.value
  val toJsonString : 'r rel -> string
  val fromSqlite : {
    db : Sqlite.db,
    sql : string,
    params : SqliteValue.value list,
    spec : 'r spec,
    parseRow : Sqlite.row -> 'r,
    counter : SqliteBridge.step_counter option
  } -> 'r rel
  val toSqlite : Sqlite.db -> {
    table : string,
    dropIfExists : bool,
    rowValues : 'r -> SqliteValue.value list
  } -> 'r rel -> unit
  val toSqliteAuto : Sqlite.db -> {table : string, dropIfExists : bool} -> 'r rel -> unit
  val toTableFmtInput : 'r rel -> TableFmt.input
  val toDoc : TableFmt.config -> 'r rel -> TableFmt.role Pretty.doc
  val format : TableFmt.config -> 'r rel -> string
  val toCanonical : {workload : string} -> 'r rel -> ParityHarness.table
  val installPrinters : unit -> unit
end
