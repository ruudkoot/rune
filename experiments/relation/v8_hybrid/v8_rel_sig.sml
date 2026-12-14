(* v8_rel_sig.sml -- Signature V8_REL for the V8 Pure SML '97 Hybrid Relation Engine *)

signature V8_REL =
sig
  structure Col : sig
    datatype col_kind = datatype V8Col.col_kind
    type 'a col = 'a V8Col.col
    type any_col = V8Col.any_col
    type col_data = V8Col.col_data

    val int : string -> int col
    val int64 : string -> Int64.int col
    val real : string -> real col
    val bool : string -> bool col
    val string : string -> string col
    val date : string -> CivilDate.t col
    val rational : string -> Rational.t col
    val instant : string -> DateTime.instant col
    val listOf : string * 'a col -> 'a list col
    val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col
    val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col

    val rename : 'a col * string -> 'a col
    val renameAny : any_col * string -> any_col
    val any : 'a col -> any_col
    val name : 'a col -> string
    val anyName : any_col -> string
    val kind : 'a col -> col_kind
    val anyKind : any_col -> col_kind
    val kindToString : col_kind -> string
    val ordHash : 'a col -> 'a OrdHash.t
    val id : 'a col -> int
    val anyId : any_col -> int
    val prismId : 'a col -> int
    val anyPrismId : any_col -> int

    val tabulate : 'a col -> int -> (int -> 'a) -> col_data
    val tabulateOpt : 'a col -> int -> (int -> 'a option) -> col_data
    val fromVector : 'a col -> 'a vector -> col_data
    val fromOptVector : 'a col -> 'a option vector -> col_data
    val fromList : 'a col -> 'a list -> col_data
    val fromOptList : 'a col -> 'a option list -> col_data

    val dataName : col_data -> string
    val dataKind : col_data -> col_kind
    val dataLen : col_data -> int
    val isNullAt : col_data * int -> bool
    val hasNulls : col_data -> bool
    val nullCount : col_data -> int
    val get : 'a col -> col_data * int -> 'a
    val getOpt : 'a col -> col_data * int -> 'a option
    val toVector : 'a col -> col_data -> 'a vector
    val toOptVector : 'a col -> col_data -> 'a option vector
    val toList : 'a col -> col_data -> 'a list
    val toOptList : 'a col -> col_data -> 'a option list
    val showAt : col_data * int -> string
    val showOptAt : col_data * int -> string option
    val boxExn : 'a col -> 'a -> exn
    val unboxExn : 'a col -> exn -> 'a
  end

  structure Expr : sig
    type 'a t = 'a V8Expr.t
    type 'a expr = 'a V8Expr.t

    val col : 'a Col.col -> 'a t
    val lit : 'a -> 'a t
    val litTyped : 'a OrdHash.t * 'a -> 'a t
    val litForCol : 'a Col.col * 'a -> 'a t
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
    val div : real t * real t -> real t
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

    val cmpBy : ('a * 'a -> order) -> 'a t * 'a t -> order t
    val eqBy : ('a * 'a -> bool) -> 'a t * 'a t -> bool t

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
  end

  structure Agg : sig
    type spec = V8Expr.Agg.spec

    val outCol : spec -> Col.any_col
    val count : int Col.col -> spec
    val countNonNull : int Col.col * Col.any_col -> spec
    val countDistinct : int Col.col * Col.any_col -> spec
    val sum : real Col.col * real Col.col -> spec
    val sumInt : int Col.col * int Col.col -> spec
    val sumInt64 : Int64.int Col.col * Int64.int Col.col -> spec
    val sumExpr : real Col.col -> real Expr.t -> spec
    val sumIntExpr : int Col.col -> int Expr.t -> spec
    val mean : real Col.col * real Col.col -> spec
    val meanExpr : real Col.col -> real Expr.t -> spec
    val min : 'a Col.col * 'a Col.col -> spec
    val max : 'a Col.col * 'a Col.col -> spec
    val std : real Col.col * real Col.col -> spec
    val var : real Col.col * real Col.col -> spec
    val median : real Col.col * real Col.col -> spec
    val quantile : real Col.col * real Col.col * real -> spec
    val first : 'a Col.col * 'a Col.col -> spec
    val last : 'a Col.col * 'a Col.col -> spec
    val collect : 'a list Col.col * 'a Col.col -> spec
    val the : 'a Col.col * 'a Col.col -> spec
    val fold : {out : 'b Col.col, src : 'a Col.col, init : 'b, step : 'a * 'b -> 'b} -> spec
    val foldExpr : {out : 'b Col.col, expr : 'a Expr.t, init : 'b, step : 'a * 'b -> 'b} -> spec
  end

  structure Order : sig
    type sort_spec = V8Plan.sort_spec
    val asc : 'a Col.col -> sort_spec
    val desc : 'a Col.col -> sort_spec
    val ascNullsLast : 'a Col.col -> sort_spec
    val descNullsFirst : 'a Col.col -> sort_spec

    type 'k asof_dir = 'k V8Plan.asof_dir
    val backward : 'k asof_dir
    val forward : 'k asof_dir
    val nearest : ('k * 'k -> real) -> 'k asof_dir
  end

  structure Win : sig
    datatype rolling_op = datatype V8Plan.Win.rolling_op
    type spec = V8Plan.Win.spec

    val rowNumber : int Col.col -> spec
    val rank : int Col.col -> spec
    val denseRank : int Col.col -> spec
    val lag : {out : 'a Col.col, src : 'a Col.col, offset : int, default : 'a option} -> spec
    val lead : {out : 'a Col.col, src : 'a Col.col, offset : int, default : 'a option} -> spec
    val cumsum : real Col.col * real Col.col -> spec
    val cumsumInt : int Col.col * int Col.col -> spec
    val cumprod : real Col.col * real Col.col -> spec
    val cummin : 'a Col.col * 'a Col.col -> spec
    val cummax : 'a Col.col * 'a Col.col -> spec
    val rolling : {out : real Col.col, src : real Col.col, windowSize : int,
                   minPeriods : int, aggOp : rolling_op} -> spec
    val rollingRange : {out : real Col.col, src : real Col.col, by : 'k Col.col,
                        inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
  end

  structure Plan : sig
    type plan = V8Plan.plan
    type proj_item = V8Plan.proj_item
    val inferSchema : plan -> (string * Col.col_kind option) list
    val toString : plan -> string
  end

  structure Oltp : sig
    type t = V8Oltp.t
    val emptyFromSpec : {cols : Col.any_col list, keyCols : Col.any_col list,
                         fds : FdSet.t, rejectNaN : bool} -> t
    val size : t -> int
    val isEmpty : t -> bool
    val schema : t -> (string * string) list
    val lookup : Col.col_data list -> t -> exn option vector option
    val lookupInt : int -> t -> exn option vector option
    val insert : Col.col_data list -> t -> t
    val upsert : Col.col_data list -> t -> t
    val delete : Col.col_data list -> t -> t
    val deleteInt : int -> t -> t
    val rangeLookup : {lo : Col.col_data option, hi : Col.col_data option,
                       inclusiveLo : bool, inclusiveHi : bool} -> t -> exn option vector list
    val fromColumns : {cols : Col.col_data list, nrows : int, keyCols : string list,
                       fds : FdSet.t, rejectNaN : bool} -> t
    val toColumns : t -> Col.col_data list * int * FdSet.t * bool
  end

  structure Wcoj : sig
    type 'v atom = 'v V8Wcoj.atom
    val atom : 'v V8Wcoj.Trie.t * string list -> 'v atom
    val wcoj : {vars : string list, atoms : 'v atom list} -> 'v V8Wcoj.Trie.t
    val wcojCount : {vars : string list, atoms : 'v atom list} -> int
    val wcojInt : {vars : string list, atoms : (int vector list * int * string list) list} -> Col.col_data list * int
    val wcojColumns : {vars : string list, atoms : (Col.col_data list * int * string list) list} -> Col.col_data list * int
  end

  structure Ivm : sig
    type 'a rel = 'a V8Ivm.rel
    val empty : 'a OrdHash.t -> 'a rel
    val fromList : 'a OrdHash.t -> 'a list -> 'a rel
    val fromWeightedList : 'a OrdHash.t -> ('a * int) list -> 'a rel
    val toWeightedList : 'a rel -> ('a * int) list
    val support : 'a rel -> 'a list
    val weight : 'a rel -> 'a -> int
    val add : 'a rel * 'a rel -> 'a rel
    val sub : 'a rel * 'a rel -> 'a rel
    val select : ('a -> bool) -> 'a rel -> 'a rel
    val map : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel
    val distinct : 'a rel -> 'a rel
    val equijoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                    combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t} -> 'a rel * 'b rel -> 'c rel
    val initJoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                    combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t} -> 'a rel * 'b rel -> ('a, 'b, 'k, 'c) V8Ivm.join_state * 'c rel
    val stepJoin : ('a, 'b, 'k, 'c) V8Ivm.join_state * 'a rel * 'b rel -> ('a, 'b, 'k, 'c) V8Ivm.join_state * 'c rel
    val initGroupSum : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> int,
                        combine : 'k * int -> 'c, outOrd : 'c OrdHash.t} -> 'a rel -> ('a, 'k, 'c) V8Ivm.group_sum_state * 'c rel
    val groupSumDelta : ('a, 'k, 'c) V8Ivm.group_sum_state * 'a rel -> ('a, 'k, 'c) V8Ivm.group_sum_state * 'c rel
    val initGroupSumReal : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> real,
                            combine : 'k * real -> 'c, outOrd : 'c OrdHash.t} -> 'a rel -> ('a, 'k, 'c) V8Ivm.group_sum_real_state * 'c rel
    val groupSumRealDelta : ('a, 'k, 'c) V8Ivm.group_sum_real_state * 'a rel -> ('a, 'k, 'c) V8Ivm.group_sum_real_state * 'c rel
  end

  structure Record : sig
    type 'r field
    val field : 'a Col.col -> ('r -> 'a) -> 'r field
    val fieldOpt : 'a Col.col -> ('r -> 'a option) -> 'r field
    val fromRecords : 'r field list -> 'r list -> Col.col_data list * int
    val get : 'a Col.col -> Col.col_data list * int -> 'a
    val getOpt : 'a Col.col -> Col.col_data list * int -> 'a option
    val toRows : (Col.col_data list * int -> 'r) -> Col.col_data list * int -> 'r list
  end

  exception ColumnNotFound of string
  exception TypeMismatch of string
  exception NullValue of string
  exception LengthMismatch of string
  exception KeyConflict of string
  exception NaNKey of string
  exception SchemaError of string
  exception ExecError of string

  type t
  type ordered
  type 'a expr = 'a Expr.t
  type agg = Agg.spec
  type win_spec = Win.spec

  type describe_row = {
    col : string,
    count : int,
    nullCount : int,
    mean : real option,
    std : real option,
    minStr : string option,
    maxStr : string option
  }

  type sqlite_telemetry = {
    rowsFetched : int,
    pushedFilter : bool,
    pushedJoin : bool,
    pushedCols : string list,
    pushedLimit : int option,
    sqlText : string
  }

  (* Construction *)
  val empty : Col.any_col list -> t
  val emptyFromSpec : {cols : Col.any_col list, keyCols : Col.any_col list,
                       fds : FdSet.t, rejectNaN : bool} -> t
  val fromColumns : Col.col_data list -> t
  val fromColumnsWithKey : Col.any_col list -> Col.col_data list -> t
  val fromColumnsRaw : {columns : Col.col_data list, fds : FdSet.t, rejectNaN : bool} -> t
  val fromRecords : 'r Record.field list -> 'r list -> t
  val fromRecordsWithKey : Col.any_col list -> 'r Record.field list -> 'r list -> t
  val toRecords : (Col.col_data list * int -> 'r) -> t -> 'r list
  val toRecordsOrdered : (Col.col_data list * int -> 'r) -> ordered -> 'r list

  (* SQLite / CSV / JSON I/O *)
  val scanSqlite : Sqlite.db * string * Col.any_col list -> t
  val fromSqlite : Sqlite.db * string * Col.any_col list -> t
  val fromSqliteQuery : Sqlite.db * string * Col.any_col list -> t
  val toSqlite : Sqlite.db * string * t -> unit

  val fromCsvString : {schema : Col.any_col list, hasHeader : bool, delim : char} -> string -> t
  val fromCsvFile : {schema : Col.any_col list, hasHeader : bool, delim : char} -> string -> t
  val toCsvString : {header : bool, delim : char} -> t -> string
  val toCsvFile : {header : bool, delim : char} -> string -> t -> unit

  val fromJson : Col.any_col list -> Json.value -> t
  val fromJsonString : Col.any_col list -> string -> t
  val toJson : t -> Json.value
  val toJsonString : t -> string

  (* Inspection & Plan / Telemetry *)
  val nrows : t -> int
  val ncols : t -> int
  val isEmpty : t -> bool
  val schema : t -> (string * Col.col_kind) list
  val colNames : t -> string list
  val hasCol : t * string -> bool
  val colKind : t * string -> Col.col_kind
  val colData : t * string -> Col.col_data
  val columns : t -> Col.col_data list
  val getCol : 'a Col.col -> t -> 'a vector
  val getColOpt : 'a Col.col -> t -> 'a option vector
  val head : int -> t -> t
  val tail : int -> t -> t
  val takeRows : int -> t -> t
  val slice : int * int -> t -> t
  val limit : int -> t -> t
  val materialize : t -> t

  val planOf : t -> Plan.plan
  val optimizePlan : t -> Plan.plan
  val explain : t -> string
  val explainDoc : t -> TableFmt.role Pretty.doc
  val lastTelemetry : t -> sqlite_telemetry
  val lastSql : t -> string

  (* Darwen D6 Keys & Functional Dependencies *)
  val fds : t -> FdSet.t
  val keyCols : t -> string list list
  val addKey : Col.any_col list -> t -> t
  val withFds : FdSet.t -> t -> t
  val isSuperkey : Col.any_col list -> t -> bool
  val bcnfNormalize : t -> t list
  val rejectNaN : t -> bool
  val withRejectNaN : bool -> t -> t

  (* Tier-1 Unordered Relational Algebra *)
  val select : bool Expr.t -> t -> t
  val filter : bool Expr.t -> t -> t
  val project : Col.any_col list -> t -> t
  val projectNames : string list -> t -> t
  val dropCols : string list -> t -> t
  val renameCols : (string * string) list -> t -> t
  val extend : 'a Col.col * 'a Expr.t -> t -> t
  val withCol : 'a Col.col * 'a Expr.t -> t -> t
  val colAssign : 'a Col.col -> 'a Expr.t -> Plan.proj_item
  val withCols : Plan.proj_item list -> t -> t

  val equijoin : Col.any_col list -> t * t -> t
  val equijoinOn : (string * string) list -> t * t -> t
  val leftJoin : Col.any_col list -> t * t -> t
  val rightJoin : Col.any_col list -> t * t -> t
  val fullJoin : Col.any_col list -> t * t -> t
  val semijoin : Col.any_col list -> t * t -> t
  val antijoin : Col.any_col list -> t * t -> t
  val crossJoin : t * t -> t
  val divide : t * t -> t

  val union : t * t -> t
  val unionAll : t * t -> t
  val intersect : t * t -> t
  val difference : t * t -> t

  val groupBy : Col.any_col list -> Agg.spec list -> t -> t
  val aggAll : Agg.spec list -> t -> t
  val distinct : t -> t
  val distinctOn : Col.any_col list -> t -> t

  (* Adaptive Lazy Memoized Indexes (Hash + Persistent Ordered) *)
  val lookup : 'k Col.col * 'k -> t -> t
  val lookupMulti : (Col.any_col * exn) list -> t -> t
  val rangeLookup : 'k Col.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> t
  val hasHashIndex : t * string list -> bool
  val hasOrderedIndex : t * string -> bool
  val buildHashIndex : Col.any_col list -> t -> t
  val buildOrderedIndex : 'k Col.col -> t -> t

  (* Tier-2 Ordered Relation, Windowing, and AsofJoin *)
  val orderBy : Order.sort_spec list -> t -> ordered
  val toRel : ordered -> t
  val orderedNrows : ordered -> int
  val orderedNcols : ordered -> int
  val orderedColNames : ordered -> string list
  val orderedColData : ordered * string -> Col.col_data
  val orderedGetCol : 'a Col.col -> ordered -> 'a vector
  val orderedGetColOpt : 'a Col.col -> ordered -> 'a option vector
  val orderedTake : int -> ordered -> ordered
  val orderedHead : int -> ordered -> ordered
  val orderedTail : int -> ordered -> ordered
  val orderedSlice : int * int -> ordered -> ordered
  val window : Col.any_col list -> Order.sort_spec list -> Win.spec list -> t -> ordered
  val windowOrdered : Col.any_col list -> Win.spec list -> ordered -> ordered
  val asofJoin : {by : Col.any_col list, on : 'k Col.col, direction : 'k Order.asof_dir} -> ordered * ordered -> ordered

  (* DataFrame Wrangling *)
  val fillMissing : 'a Col.col * 'a -> t -> t
  val dropMissing : t -> t
  val dropMissingIn : Col.any_col list -> t -> t
  val pivot : {index : Col.any_col list, columns : Col.any_col,
               values : Col.any_col, agg : string} -> t -> t
  val melt : {idVars : Col.any_col list, valueVars : Col.any_col list,
              varName : string, valName : string} -> t -> t
  val explode : 'a list Col.col * 'a Col.col -> t -> t
  val explodeOuter : 'a list Col.col * 'a Col.col -> t -> t
  val describe : t -> describe_row list
  val sample : {n : int, seed : int} -> t -> t
  val concat : t list -> t
  val hstack : t list -> t

  (* Integrated Specialized Engines *)
  val toOltp : Col.any_col list -> t -> Oltp.t
  val fromOltp : Oltp.t -> t
  val wcojRel : {atoms : (string list * t) list, varOrder : string list} -> t

  (* Formatting, REPL & Parity Bridges *)
  val toDoc : t -> TableFmt.role Pretty.doc
  val toString : t -> string
  val orderedToDoc : ordered -> TableFmt.role Pretty.doc
  val orderedToString : ordered -> string
  val toReplDoc : int -> t -> Compiler.pretty
  val orderedToReplDoc : int -> ordered -> Compiler.pretty
  val toCanonical : string * string -> t -> ParityHarness.table
  val toCanonicalOrdered : string * string -> ordered -> ParityHarness.table
  val pipe : 'a * ('a -> 'b) -> 'b
end
