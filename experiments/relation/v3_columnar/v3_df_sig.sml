(* Public signature for V3 closed-universe columnar ordered-bag DataFrame
   with lazy relational-algebra optimizer and SQLite pushdown. *)
signature V3_DF =
sig
  structure Col : sig
    type col_type = V3Col.col_type
    type col_data = V3Col.col_data
    type column = V3Col.column
    type scalar = V3Col.scalar
  end

  structure E : sig
    type t = V3Expr.expr
    val col : string -> V3Expr.expr
    val int : int -> V3Expr.expr
    val int64 : Int64.int -> V3Expr.expr
    val real : real -> V3Expr.expr
    val str : string -> V3Expr.expr
    val bool : bool -> V3Expr.expr
    val date : CivilDate.t -> V3Expr.expr
    val dateRd : int -> V3Expr.expr
    val null : V3Expr.expr
    val add : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val sub : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val mul : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val divide : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val modulo : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val neg : V3Expr.expr -> V3Expr.expr
    val abs : V3Expr.expr -> V3Expr.expr
    val gt : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val lt : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val ge : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val le : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val eq : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val neq : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val eqMissing : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val eq3 : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val neq3 : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val and3 : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val or3 : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val not3 : V3Expr.expr -> V3Expr.expr
    val andE : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val orE : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val notE : V3Expr.expr -> V3Expr.expr
    val isNull : V3Expr.expr -> V3Expr.expr
    val isNotNull : V3Expr.expr -> V3Expr.expr
    val fillNull : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val coalesce : V3Expr.expr list -> V3Expr.expr
    val ifElse : V3Expr.expr * V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val isIn : V3Expr.expr * V3Expr.lit list -> V3Expr.expr
    val between : V3Expr.expr * V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val alias : V3Expr.expr * string -> V3Expr.expr
    val strConcat : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val strContains : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val toLower : V3Expr.expr -> V3Expr.expr
    val toUpper : V3Expr.expr -> V3Expr.expr
    val strLen : V3Expr.expr -> V3Expr.expr
    val year : V3Expr.expr -> V3Expr.expr
    val month : V3Expr.expr -> V3Expr.expr
    val day : V3Expr.expr -> V3Expr.expr
    val cast : V3Col.col_type -> V3Expr.expr -> V3Expr.expr
    val udf : {name : string, retTy : V3Col.col_type,
               fnVal : V3Col.scalar list -> V3Col.scalar}
              -> V3Expr.expr list -> V3Expr.expr
    val +~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val -~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val *~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val /~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val >~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val <~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val >=~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val <=~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val =~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val <>~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val &&~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val ||~ : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val !~ : V3Expr.expr -> V3Expr.expr
    val and' : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val or' : V3Expr.expr * V3Expr.expr -> V3Expr.expr
    val not' : V3Expr.expr -> V3Expr.expr
  end

  structure A : sig
    type t = V3Expr.agg_spec
    val count : string -> V3Expr.agg_spec
    val countNonNull : string * V3Expr.expr -> V3Expr.agg_spec
    val countNull : string * V3Expr.expr -> V3Expr.agg_spec
    val sum : string * V3Expr.expr -> V3Expr.agg_spec
    val mean : string * V3Expr.expr -> V3Expr.agg_spec
    val min : string * V3Expr.expr -> V3Expr.agg_spec
    val max : string * V3Expr.expr -> V3Expr.agg_spec
    val std : string * V3Expr.expr -> V3Expr.agg_spec
    val var : string * V3Expr.expr -> V3Expr.agg_spec
    val median : string * V3Expr.expr -> V3Expr.agg_spec
    val quantile : string * V3Expr.expr * real -> V3Expr.agg_spec
    val first : string * V3Expr.expr -> V3Expr.agg_spec
    val last : string * V3Expr.expr -> V3Expr.agg_spec
    val collect : string * V3Expr.expr -> V3Expr.agg_spec
    val nUnique : string * V3Expr.expr -> V3Expr.agg_spec
  end

  type df = V3Exec.df
  type plan = V3Plan.plan
  type column = V3Col.column
  type expr = V3Expr.expr
  type agg = V3Expr.agg_spec
  type window_spec = V3Plan.window_spec

  datatype join_how = datatype V3Plan.join_how
  datatype sort_dir = datatype V3Plan.sort_dir
  datatype asof_dir = datatype V3Plan.asof_dir
  datatype window_op = datatype V3Plan.window_op
  datatype fill_strategy = datatype V3Exec.fill_strategy

  val empty : df
  val fromColumns : column list -> df
  val fromRows : {schema : (string * V3Col.col_type) list, rows : V3Col.scalar list list} -> df
  val withRejectNaN : bool -> df -> df

  val nrows : df -> int
  val ncols : df -> int
  val isEmpty : df -> bool
  val colNames : df -> string list
  val schema : df -> (string * V3Col.col_type) list
  val column : df * string -> column
  val cell : df * int * string -> V3Col.scalar

  val head : int -> df -> df
  val tail : int -> df -> df
  val slice : int * int -> df -> df

  (* Lazy plans & optimizer *)
  val lazy : df -> plan
  val scanTracked : {id : string, df : df, onReadCol : string -> unit} -> plan
  val fromSqliteTable : {db : Sqlite.db, table : string,
                         tracker : SqliteBridge.step_counter option} -> plan
  val optimize : plan -> plan
  val collect : plan -> df
  val collectUnoptimized : plan -> df
  val explain : plan -> TableFmt.role Pretty.doc
  val explainStr : plan -> string

  val filter : expr -> plan -> plan
  val select : string list -> plan -> plan
  val project : (string * expr) list -> plan -> plan
  val withColumn : string * expr -> plan -> plan
  val withColumns : (string * expr) list -> plan -> plan
  val rename : (string * string) list -> plan -> plan
  val drop : string list -> plan -> plan
  val join : {right : plan, on : string list, how : join_how} -> plan -> plan
  val joinOn : {right : plan, leftOn : string list, rightOn : string list,
                how : join_how, suffix : string} -> plan -> plan
  val groupBy : string list -> agg list -> plan -> plan
  val groupByOrdered : string list -> agg list -> plan -> plan
  val sort : (string * sort_dir) list -> plan -> plan
  val sortNullsLast : bool -> (string * sort_dir) list -> plan -> plan
  val window : {partitionBy : string list, orderBy : (string * sort_dir) list,
                specs : window_spec list} -> plan -> plan
  val limit : int -> plan -> plan
  val slicePlan : int * int -> plan -> plan
  val union : plan -> plan -> plan
  val unionAll : plan -> plan -> plan
  val distinct : string list option -> plan -> plan
  val dropDuplicates : {subset : string list option, keepFirst : bool} -> plan -> plan
  val asofJoin : {right : plan, by : string list, leftOn : string, rightOn : string,
                  direction : asof_dir, tolerance : V3Expr.lit option, suffix : string}
                 -> plan -> plan
  val explode : string -> plan -> plan
  val pivot : {index : string list, columns : string, values : string, agg : string} -> plan -> plan
  val melt : {idVars : string list, valueVars : string list option,
              varName : string, valueName : string} -> plan -> plan

  (* Eager DataFrame conveniences *)
  val filterDf : expr -> df -> df
  val selectDf : string list -> df -> df
  val projectDf : (string * expr) list -> df -> df
  val withColumnDf : string * expr -> df -> df
  val renameDf : (string * string) list -> df -> df
  val dropDf : string list -> df -> df
  val joinDf : {right : df, on : string list, how : join_how} -> df -> df
  val joinOnDf : {right : df, leftOn : string list, rightOn : string list,
                  how : join_how, suffix : string} -> df -> df
  val groupByDf : string list -> agg list -> df -> df
  val sortDf : (string * sort_dir) list -> df -> df
  val windowDf : {partitionBy : string list, orderBy : (string * sort_dir) list,
                  specs : window_spec list} -> df -> df
  val unionDf : df -> df -> df
  val unionAllDf : df -> df -> df
  val distinctDf : string list option -> df -> df
  val dropDuplicatesDf : {subset : string list option, keepFirst : bool} -> df -> df
  val asofJoinDf : {right : df, by : string list, leftOn : string, rightOn : string,
                    direction : asof_dir, tolerance : V3Expr.lit option, suffix : string}
                   -> df -> df
  val explodeDf : string -> df -> df
  val pivotDf : {index : string list, columns : string, values : string, agg : string} -> df -> df
  val meltDf : {idVars : string list, valueVars : string list option,
                varName : string, valueName : string} -> df -> df

  val fillMissing : fill_strategy -> string list -> df -> df
  val dropMissing : string list option -> df -> df
  val describe : df -> df
  val sample : {n : int option, frac : real option, seed : int, replace : bool} -> df -> df

  (* I/O bridges *)
  val fromCsvString : Csv.config -> string -> df
  val fromCsvFile : Csv.config -> string -> df
  val toCsvString : Csv.config -> df -> string
  val toCsvFile : Csv.config -> string -> df -> unit
  val fromJsonTable : JsonBridge.tabular -> df
  val toJsonTable : df -> JsonBridge.tabular
  val fromNdjson : string -> df
  val toNdjson : df -> string
  val fromSqliteQuery : {db : Sqlite.db, sql : string, params : SqliteValue.value list,
                         tracker : SqliteBridge.step_counter option} -> df
  val toSqliteTable : {db : Sqlite.db, table : string, dropIfExists : bool} -> df -> unit

  (* Formatting, REPL & Parity *)
  val toTableFmtInput : string option -> df -> TableFmt.input
  val formatDoc : TableFmt.config -> string option -> df -> TableFmt.role Pretty.doc
  val showTable : TableFmt.config -> string option -> df -> string
  val toReplPretty : TableFmt.config -> string option -> df -> Compiler.pretty
  val toCanonical : {workload : string, ordered : bool} -> df -> ParityHarness.table
  val pipe : 'a * ('a -> 'b) -> 'b
end
