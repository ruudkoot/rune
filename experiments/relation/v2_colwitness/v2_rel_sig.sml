(* Signature for V2: Pure SML '97 extensible typed-column witness relations
   (two-tier unordered set relation + explicit Tier 2 ordered/windowed layer,
   Darwen FdSet propagation, lazy memoized indexes, and D6/D7 parity surface). *)
signature V2_REL =
sig
  structure Col :
  sig
    datatype col_kind =
        KInt
      | KInt64
      | KReal
      | KBool
      | KString
      | KDate
      | KCustom of string

    type 'a col
    type any_col
    type col_data

    exception ColumnNotFound of string
    exception TypeMismatch of string
    exception NullValue of string
    exception LengthMismatch of string
    exception SchemaError of string

    val int : string -> int col
    val int64 : string -> Int64.int col
    val real : string -> real col
    val bool : string -> bool col
    val string : string -> string col
    val date : string -> CivilDate.t col
    val rational : string -> Rational.t col
    val instant : string -> DateTime.instant col
    val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col
    val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col
    val rename : 'a col * string -> 'a col

    val any : 'a col -> any_col
    val name : 'a col -> string
    val anyName : any_col -> string
    val kind : 'a col -> col_kind
    val anyKind : any_col -> col_kind
    val kindToString : col_kind -> string
    val ordHash : 'a col -> 'a OrdHash.t

    val fromList : 'a col -> 'a list -> col_data
    val fromOptList : 'a col -> 'a option list -> col_data
    val fromVector : 'a col -> 'a vector -> col_data
    val fromOptVector : 'a col -> 'a option vector -> col_data
    val ofIntVector : string -> int vector -> col_data
    val ofInt64Vector : string -> Int64Vector.vector -> col_data
    val ofRealVector : string -> RealVector.vector -> col_data
    val ofDateVector : string -> CivilDate.t vector -> col_data

    val get : 'a col -> col_data * int -> 'a
    val getOpt : 'a col -> col_data * int -> 'a option
    val toList : 'a col -> col_data -> 'a list
    val toOptList : 'a col -> col_data -> 'a option list
    val toVector : 'a col -> col_data -> 'a vector
    val toOptVector : 'a col -> col_data -> 'a option vector
    val getRealVector : col_data -> RealVector.vector option
    val getIntVector : col_data -> int vector option

    val dataName : col_data -> string
    val dataKind : col_data -> col_kind
    val dataLen : col_data -> int
    val isNullAt : col_data * int -> bool
    val hasNulls : col_data -> bool
    val nullCount : col_data -> int
    val showAt : col_data * int -> string
    val showOptAt : col_data * int -> string option
  end

  structure Expr :
  sig
    type 'a expr

    val col : 'a Col.col -> 'a expr
    val lit : 'a -> 'a expr
    val litTyped : 'a OrdHash.t * 'a -> 'a expr
    val litInt : int -> int expr
    val litInt64 : Int64.int -> Int64.int expr
    val litReal : real -> real expr
    val litBool : bool -> bool expr
    val litStr : string -> string expr
    val litDate : CivilDate.t -> CivilDate.t expr
    val litNull : unit -> 'a expr

    val map : ('a -> 'b) -> 'a expr -> 'b expr
    val mapWith : 'b OrdHash.t -> ('a -> 'b) -> 'a expr -> 'b expr
    val map2 : ('a * 'b -> 'c) -> 'a expr * 'b expr -> 'c expr
    val map2With : 'c OrdHash.t -> ('a * 'b -> 'c) -> 'a expr * 'b expr -> 'c expr
    val mapOpt : ('a option -> 'b option) -> 'a expr -> 'b expr
    val map2Opt : ('a option * 'b option -> 'c option) -> 'a expr * 'b expr -> 'c expr
    val ifThenElse : bool expr * 'a expr * 'a expr -> 'a expr

    val add : real expr * real expr -> real expr
    val sub : real expr * real expr -> real expr
    val mul : real expr * real expr -> real expr
    val op div : real expr * real expr -> real expr
    val divReal : real expr * real expr -> real expr
    val neg : real expr -> real expr
    val abs : real expr -> real expr

    val addInt : int expr * int expr -> int expr
    val subInt : int expr * int expr -> int expr
    val mulInt : int expr * int expr -> int expr
    val divInt : int expr * int expr -> int expr
    val modInt : int expr * int expr -> int expr
    val negInt : int expr -> int expr
    val absInt : int expr -> int expr

    val addInt64 : Int64.int expr * Int64.int expr -> Int64.int expr
    val subInt64 : Int64.int expr * Int64.int expr -> Int64.int expr
    val mulInt64 : Int64.int expr * Int64.int expr -> Int64.int expr
    val divInt64 : Int64.int expr * Int64.int expr -> Int64.int expr

    val toReal : int expr -> real expr
    val int64ToReal : Int64.int expr -> real expr
    val realToInt : real expr -> int expr

    val strConcat : string expr * string expr -> string expr
    val strLen : string expr -> int expr
    val strUpper : string expr -> string expr
    val strLower : string expr -> string expr
    val strContains : string expr * string -> bool expr

    val eq : 'a expr * 'a expr -> bool expr
    val ne : 'a expr * 'a expr -> bool expr
    val lt : 'a expr * 'a expr -> bool expr
    val le : 'a expr * 'a expr -> bool expr
    val gt : 'a expr * 'a expr -> bool expr
    val ge : 'a expr * 'a expr -> bool expr
    val eqMissing : 'a expr * 'a expr -> bool expr
    val eqBy : ('a * 'a -> bool) -> 'a expr * 'a expr -> bool expr
    val cmpBy : ('a * 'a -> order) -> 'a expr * 'a expr -> order expr

    val andb : bool expr * bool expr -> bool expr
    val orb : bool expr * bool expr -> bool expr
    val notb : bool expr -> bool expr
    val isNull : 'a expr -> bool expr
    val isNotNull : 'a expr -> bool expr
    val coalesce : 'a expr * 'a expr -> 'a expr
    val coalesceList : 'a expr list -> 'a expr
    val isIn : 'a expr * 'a list -> bool expr

    val eq3 : 'a expr * 'a expr -> bool expr
    val ne3 : 'a expr * 'a expr -> bool expr
    val lt3 : 'a expr * 'a expr -> bool expr
    val le3 : 'a expr * 'a expr -> bool expr
    val gt3 : 'a expr * 'a expr -> bool expr
    val ge3 : 'a expr * 'a expr -> bool expr
    val and3 : bool expr * bool expr -> bool expr
    val or3 : bool expr * bool expr -> bool expr
    val not3 : bool expr -> bool expr
    val isTrue : bool expr -> bool expr

    val deps : 'a expr -> string list
    val selectHints : bool expr -> FdSet.select_hint list
  end

  structure Agg :
  sig
    type spec
    val outCol : spec -> Col.any_col
    val deps : spec -> string list

    val count : int Col.col -> spec
    val countNonNull : int Col.col * Col.any_col -> spec
    val countDistinct : int Col.col * Col.any_col -> spec
    val sum : real Col.col * real Col.col -> spec
    val sumInt : int Col.col * int Col.col -> spec
    val sumInt64 : Int64.int Col.col * Int64.int Col.col -> spec
    val sumExpr : real Col.col -> real Expr.expr -> spec
    val sumIntExpr : int Col.col -> int Expr.expr -> spec
    val mean : real Col.col * real Col.col -> spec
    val meanExpr : real Col.col -> real Expr.expr -> spec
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
    val foldExpr : {out : 'b Col.col, expr : 'a Expr.expr, init : 'b, step : 'a * 'b -> 'b} -> spec
  end

  structure Order :
  sig
    type spec
    val asc : Col.any_col -> spec
    val desc : Col.any_col -> spec
    val byNameAsc : string -> spec
    val byNameDesc : string -> spec
    val nullsFirst : spec -> spec
    val nullsLast : spec -> spec
  end

  structure Win :
  sig
    datatype rolling_op = RollMean | RollSum | RollMin | RollMax | RollStd
    type spec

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
    val rolling : {out : real Col.col, src : real Col.col, windowSize : int, minPeriods : int, aggOp : rolling_op} -> spec
    val rollingRange : {out : real Col.col, src : real Col.col, by : 'k Col.col, inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
  end

  type t
  type ordered
  type row
  type cell_val
  type assign

  exception KeyConflict of string

  datatype fill_strategy =
      FillConst of cell_val
    | FillForward
    | FillBackward
    | FillGroupMean of Col.any_col list

  datatype 'k asof_dir =
      Backward
    | Forward
    | Nearest of ('k * 'k -> real)

  datatype pivot_agg =
      PivotFirst
    | PivotSum
    | PivotMean
    | PivotCount
    | PivotMin
    | PivotMax

  (* Construction & row/cell helpers *)
  val empty : Col.any_col list -> t
  val emptyWithFds : Col.any_col list * FdSet.t -> t
  val emptyWithKey : Col.any_col list * Col.any_col list -> t
  val fromColumns : Col.col_data list -> t
  val fromColumnsWithFds : Col.col_data list * FdSet.t -> t
  val fromColumnsWithKey : Col.col_data list * Col.any_col list -> t
  val singleton : cell_val list -> t

  val bind : 'a Col.col * 'a -> cell_val
  val bindOpt : 'a Col.col * 'a option -> cell_val
  val assign : 'a Col.col * 'a Expr.expr -> assign

  val get : 'a Col.col * row -> 'a
  val getOpt : 'a Col.col * row -> 'a option
  val rows : t -> row list
  val orderedRows : ordered -> row list

  (* Metadata & FD algebra *)
  val size : t -> int
  val nrows : t -> int
  val ncols : t -> int
  val isEmpty : t -> bool
  val schema : t -> (string * string) list
  val columnNames : t -> string list
  val hasColumn : t * string -> bool
  val colData : t * string -> Col.col_data
  val colDataOpt : t * string -> Col.col_data option
  val fds : t -> FdSet.t
  val withFds : FdSet.t -> t -> t
  val withKey : Col.any_col list -> t -> t
  val candidateKeys : t -> FdSet.attr_set list
  val isBcnf : t -> bool
  val is3nf : t -> bool
  val rejectNaN : bool -> t -> t
  val isRejectNaN : t -> bool

  (* Lazy memoized index control *)
  val buildIndex : t * string list -> t
  val buildOrderedIndex : t * string list -> t
  val cachedIndexes : t -> string list list

  (* OLTP point/range lookup & D6 conflict-aware mutation *)
  val member : cell_val list -> t -> bool
  val lookup : cell_val list -> t -> t
  val lookupOne : cell_val list -> t -> row option
  val rangeLookup : {col : Col.any_col, lo : cell_val option, hi : cell_val option,
                     inclusiveLo : bool, inclusiveHi : bool} -> t -> t
  val insertRow : cell_val list -> t -> t
  val insert : t * t -> t
  val upsertRow : cell_val list -> t -> t
  val upsert : t * t -> t
  val insertWith : (row * row -> cell_val list) -> cell_val list -> t -> t
  val delete : bool Expr.expr -> t -> t
  val deleteByKey : cell_val list -> t -> t
  val update : bool Expr.expr * assign list -> t -> t

  (* Core Relational Algebra (Tier 1 unordered set + Darwen FdSet propagation) *)
  val select : bool Expr.expr -> t -> t
  val selectFn : (row -> bool) -> t -> t
  val project : Col.any_col list -> t -> t
  val projectNames : string list -> t -> t
  val rename : (string * string) list -> t -> t
  val extend : 'a Col.col * 'a Expr.expr -> t -> t
  val extendMany : assign list -> t -> t
  val withColumn : 'a Col.col * 'a Expr.expr -> t -> t
  val dropColumns : string list -> t -> t

  val union : t * t -> t
  val difference : t * t -> t
  val intersect : t * t -> t
  val product : t * t -> t
  val equijoin : (string * string) list -> t * t -> t
  val naturalJoin : t * t -> t
  val thetaJoin : (row * row -> bool) -> t * t -> t
  val semijoin : t * t -> t
  val antijoin : t * t -> t
  val leftJoin : (string * string) list -> t * t -> t
  val rightJoin : (string * string) list -> t * t -> t
  val fullJoin : (string * string) list -> t * t -> t
  val divide : t * t -> t
  val groupBy : Col.any_col list -> Agg.spec list -> t -> t

  (* Tier 2 Ordered & Windowed Layer *)
  val orderBy : Order.spec list -> t -> ordered
  val toRel : ordered -> t
  val orderedSize : ordered -> int
  val orderedSchema : ordered -> (string * string) list
  val orderedColData : ordered * string -> Col.col_data
  val head : int -> ordered -> ordered
  val tail : int -> ordered -> ordered
  val slice : int * int -> ordered -> ordered
  val window : {partitionBy : Col.any_col list, orderBy : Order.spec list, funcs : Win.spec list} -> t -> ordered
  val windowOrdered : {partitionBy : Col.any_col list, funcs : Win.spec list} -> ordered -> ordered
  val asofJoin : {by : Col.any_col list, leftOn : 'k Col.col, rightOn : 'k Col.col,
                  direction : 'k asof_dir, tolerance : ('k * 'k -> bool) option} -> ordered * ordered -> ordered

  (* DataFrame wrangling & reshaping *)
  val distinct : t -> t
  val dropDuplicates : Col.any_col list -> t -> t
  val fillMissing : Col.any_col * fill_strategy -> t -> t
  val fillMissingOrdered : Col.any_col * fill_strategy -> ordered -> ordered
  val dropMissing : Col.any_col list -> t -> t
  val pivot : {index : Col.any_col list, columns : string, values : string, agg : pivot_agg} -> t -> t
  val melt : {idVars : Col.any_col list, valueVars : string list, varName : string, valueName : string} -> t -> t
  val explode : 'a list Col.col * 'a Col.col -> t -> t
  val explodeOuter : 'a list Col.col * 'a Col.col -> t -> t
  val describe : t -> t
  val sample : {n : int, seed : Word64.word, replace : bool} -> t -> t
  val concat : t list -> t
  val hstack : t * t -> t
  val hstackOrdered : ordered * ordered -> ordered

  (* Shared I/O Bridges, Pretty-Printing & Parity *)
  val fromCsv : Csv.config -> string -> t
  val fromCsvString : Csv.config -> string -> t
  val toCsvString : Csv.config -> t -> string
  val toCsvFile : Csv.config -> string -> t -> unit

  val fromJsonTable : JsonBridge.tabular -> t
  val fromJson : Json.value -> t
  val toJsonTable : t -> JsonBridge.tabular
  val toJson : t -> Json.value

  val fromSqlite : Sqlite.db * string -> t
  val fromSqliteQuery : Sqlite.db * string * SqliteValue.value list -> t
  val toSqlite : Sqlite.db * string * bool -> t -> unit

  val toTableFmtInput : t -> TableFmt.input
  val toTableFmtInputOrdered : ordered -> TableFmt.input
  val formatDoc : TableFmt.config -> t -> TableFmt.role Pretty.doc
  val formatString : TableFmt.config -> t -> string
  val formatOrderedString : TableFmt.config -> ordered -> string
  val installPrinters : unit -> unit

  val toCanonical : string -> t -> ParityHarness.table
  val toCanonicalOrdered : string -> ordered -> ParityHarness.table
end
