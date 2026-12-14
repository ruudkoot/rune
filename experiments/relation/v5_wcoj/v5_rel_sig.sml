(* Signature for V5 (WCOJ / Leapfrog Triejoin & Datalog) full D6 + D7 parity adapter. *)
signature V5_REL =
sig
  datatype cell =
      CNull
    | CInt of IntInf.int
    | CReal of real
    | CBool of bool
    | CStr of string
    | CDate of int
    | CList of cell list
    | CCustom of {
        typeId : int,
        cmp : (exn * exn -> order) option,
        hash : (exn -> word) option,
        show : exn -> string,
        value : exn
      }

  type row = cell list

  type 'a custom_ty = {
    typeId : int,
    tyName : string,
    wrap : 'a -> cell,
    unwrap : cell -> 'a
  }

  type 'r codec = {
    columns : (string * string) list,
    encode : 'r -> cell list,
    decode : cell list -> 'r
  }

  datatype nan_policy = TotalOrder | RejectNaN

  type 'r rel
  type 'r ordered

  datatype repl_rel = ReplRel of row rel
  datatype repl_ordered = ReplOrdered of row ordered

  exception KeyConflict of string
  exception NaNKey
  exception SchemaError of string
  exception EmptyRelation

  datatype agg_spec =
      AggCount
    | AggSum of string
    | AggMean of string
    | AggMin of string
    | AggMax of string
    | AggStd of string
    | AggVar of string
    | AggMedian of string
    | AggQuantile of string * real
    | AggFirst of string
    | AggLast of string
    | AggCollect of string
    | AggThe of string
    | AggCustom of string * (row list -> cell)

  datatype win_op =
      WinRowNumber
    | WinRank of string
    | WinDenseRank of string
    | WinLag of {col : string, offset : int, default : cell}
    | WinLead of {col : string, offset : int, default : cell}
    | WinCumSum of string
    | WinCumProd of string
    | WinCumMin of string
    | WinCumMax of string
    | WinRollingCount of {col : string, window : int, stat : string}
    | WinRollingRange of {col : string, keyCol : string, span : real, stat : string}

  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  (* Cell & custom type helpers *)
  val mkCustomTy : string -> 'a OrdHash.t -> 'a custom_ty
  val mkOpaqueTy : string -> ('a -> string) -> 'a custom_ty
  val cellOrdHash : nan_policy -> cell OrdHash.t
  val showCell : cell -> string
  val cellToParity : cell -> ParityHarness.cell
  val cellFromParity : ParityHarness.cell -> cell
  val rowCodec : (string * string) list -> row codec

  (* Constructors & basic accessors *)
  val empty : {codec : 'r codec, keys : string list list, nanPolicy : nan_policy} -> 'r rel
  val singleton : {codec : 'r codec, keys : string list list, nanPolicy : nan_policy} -> 'r -> 'r rel
  val fromList : {codec : 'r codec, keys : string list list, nanPolicy : nan_policy} -> 'r list -> 'r rel
  val fromRows : {columns : (string * string) list, keys : string list list, nanPolicy : nan_policy}
                 -> row list -> row rel
  val toList : 'r rel -> 'r list
  val toRows : 'r rel -> row list
  val toTrie : 'r rel -> cell TrieRel.t
  val fromTrie : {codec : 'r codec, keys : string list list, nanPolicy : nan_policy}
                 -> cell TrieRel.t -> 'r rel
  val size : 'r rel -> int
  val isEmpty : 'r rel -> bool
  val columns : 'r rel -> (string * string) list
  val colNames : 'r rel -> string list
  val keys : 'r rel -> string list list
  val nanPolicy : 'r rel -> nan_policy
  val member : 'r -> 'r rel -> bool

  (* Point/range lookups and persistent updates (D6 conflict & NaN rules) *)
  val lookup : string list -> cell list -> 'r rel -> 'r list
  val lookupOne : string list -> cell list -> 'r rel -> 'r option
  val rangeLookup : string -> cell * cell -> 'r rel -> 'r list
  val insert : 'r -> 'r rel -> 'r rel
  val upsert : 'r -> 'r rel -> 'r rel
  val insertWith : ('r * 'r -> 'r) -> 'r -> 'r rel -> 'r rel
  val delete : ('r -> bool) -> 'r rel -> 'r rel
  val deleteByKey : string list -> cell list -> 'r rel -> 'r rel
  val update : ('r -> bool) -> ('r -> 'r) -> 'r rel -> 'r rel

  (* Core relational algebra *)
  val select : ('r -> bool) -> 'r rel -> 'r rel
  val project : {cols : string list, codec : 'b codec, mapRow : 'r -> 'b, keys : string list list}
                -> 'r rel -> 'b rel
  val projectCols : string list -> 'r rel -> row rel
  val rename : (string * string) list -> 'r rel -> 'r rel
  val extend : {newCols : (string * string) list, codec : 'b codec, mapRow : 'r -> 'b, keys : string list list}
               -> 'r rel -> 'b rel
  val extendCol : (string * string) * ('r -> cell) -> 'r rel -> row rel
  val union : 'r rel * 'r rel -> 'r rel
  val unionWith : ('r * 'r -> 'r) -> 'r rel * 'r rel -> 'r rel
  val difference : 'r rel * 'r rel -> 'r rel
  val intersect : 'r rel * 'r rel -> 'r rel
  val product : {codec : 'c codec, combine : 'a * 'b -> 'c, keys : string list list}
                -> 'a rel * 'b rel -> 'c rel
  val equijoin : {leftCols : string list, rightCols : string list,
                  codec : 'c codec, combine : 'a * 'b -> 'c, keys : string list list}
                 -> 'a rel * 'b rel -> 'c rel
  val equijoinRows : {leftCols : string list, rightCols : string list}
                     -> 'a rel * 'b rel -> row rel
  val naturalJoin : 'a rel * 'b rel -> row rel
  val naturalJoinWith : {codec : 'c codec, combine : 'a * 'b -> 'c, keys : string list list}
                        -> 'a rel * 'b rel -> 'c rel
  val thetaJoin : {pred : 'a * 'b -> bool, codec : 'c codec, combine : 'a * 'b -> 'c, keys : string list list}
                  -> 'a rel * 'b rel -> 'c rel
  val semijoin : {leftCols : string list, rightCols : string list} -> 'a rel * 'b rel -> 'a rel
  val antijoin : {leftCols : string list, rightCols : string list} -> 'a rel * 'b rel -> 'a rel
  val leftJoin : {leftCols : string list, rightCols : string list,
                  codec : 'c codec, combine : 'a * 'b option -> 'c, keys : string list list}
                 -> 'a rel * 'b rel -> 'c rel
  val rightJoin : {leftCols : string list, rightCols : string list,
                   codec : 'c codec, combine : 'a option * 'b -> 'c, keys : string list list}
                  -> 'a rel * 'b rel -> 'c rel
  val fullJoin : {leftCols : string list, rightCols : string list,
                  codec : 'c codec, combine : 'a option * 'b option -> 'c, keys : string list list}
                 -> 'a rel * 'b rel -> 'c rel
  val divide : 'a rel * 'b rel -> row rel

  (* WCOJ / Leapfrog Triejoin directly on V5 relations *)
  val wcoj : {vars : string list, atoms : (row rel * string list) list} -> row rel
  val wcojTyped : {vars : string list, atoms : (cell TrieRel.t * string list) list,
                   codec : 'r codec, keys : string list list} -> 'r rel

  (* Grouping & aggregates *)
  val groupBy : {by : string list, codec : 'b codec, agg : cell list * 'r list -> 'b, keys : string list list}
                -> 'r rel -> 'b rel
  val groupByAggs : string list -> (string * agg_spec) list -> 'r rel -> row rel

  (* Tier-2 ordered layer & window / time-series operations *)
  val orderBy : ('r * 'r -> order) -> 'r rel -> 'r ordered
  val orderByCols : (string * bool) list -> 'r rel -> row ordered
  val orderedFromList : {codec : 'r codec, keys : string list list, nanPolicy : nan_policy}
                        -> 'r list -> 'r ordered
  val orderedToList : 'r ordered -> 'r list
  val orderedToRel : 'r ordered -> 'r rel
  val orderedSize : 'r ordered -> int
  val orderedColumns : 'r ordered -> (string * string) list
  val head : int -> 'r ordered -> 'r ordered
  val tail : int -> 'r ordered -> 'r ordered
  val slice : int * int -> 'r ordered -> 'r ordered
  val distinct : 'r ordered -> 'r ordered
  val dropDuplicates : string list -> 'r ordered -> 'r ordered
  val concatOrdered : 'r ordered list -> 'r ordered
  val vstack : 'r rel list -> 'r rel
  val hstack : 'a rel * 'b rel -> row rel
  val hstackOrdered : 'a ordered * 'b ordered -> row ordered
  val fillMissingConst : string -> cell -> 'r ordered -> row ordered
  val fillMissingForward : string -> 'r ordered -> row ordered
  val fillMissingBackward : string -> 'r ordered -> row ordered
  val fillMissingGroupMean : string list -> string -> 'r rel -> row rel
  val dropMissing : string list option -> 'r rel -> 'r rel
  val dropMissingOrdered : string list option -> 'r ordered -> 'r ordered

  val window : {partitionBy : string list, orderBy : (string * bool) list,
                specs : (string * win_op) list} -> 'r ordered -> row ordered
  val windowMap : {partitionBy : ('r -> cell list), orderBy : ('r * 'r -> order),
                   apply : 'r list -> 'b list, codec : 'b codec, keys : string list list}
                  -> 'r ordered -> 'b ordered

  val asofJoin : {by : ('a -> cell list) * ('b -> cell list),
                  key : ('a -> real) * ('b -> real),
                  dir : asof_dir,
                  tol : real option,
                  codec : 'c codec,
                  combine : 'a * 'b option -> 'c,
                  keys : string list list}
                 -> 'a ordered * 'b ordered -> 'c ordered
  val asofJoinCols : {by : string list, leftKey : string, rightKey : string,
                      dir : asof_dir, tol : real option}
                     -> row ordered * row ordered -> row ordered

  (* Reshaping, summary, sampling *)
  val pivot : {index : string list, pivotCol : string, valueCol : string,
               pivotVals : cell list option, agg : cell list -> cell, fill : cell}
              -> 'r rel -> row rel
  val melt : {idCols : string list, valueCols : string list,
              varName : string, valueName : string}
             -> 'r rel -> row rel
  val explode : string -> 'r rel -> row rel
  val describe : 'r rel -> row rel
  val sample : {n : int, seed : Word64.word, replace : bool} -> 'r rel -> 'r rel

  (* I/O bridges, TableFmt, REPL printers, ParityHarness *)
  val fromCsv : Csv.config -> string -> row rel
  val fromCsvString : Csv.config -> string -> row rel
  val toCsvString : Csv.config -> 'r rel -> string
  val toCsvFile : Csv.config -> string -> 'r rel -> unit
  val fromJsonTable : JsonBridge.tabular -> row rel
  val toJsonTable : 'r rel -> JsonBridge.tabular
  val fromSqliteTable : Sqlite.db -> string -> row rel
  val fromSqliteQuery : Sqlite.db * string * SqliteValue.value list -> row rel
  val fromSqliteQueryCounted : SqliteBridge.step_counter
                               -> Sqlite.db * string * SqliteValue.value list -> row rel
  val toSqliteTable : Sqlite.db -> {table : string, dropIfExists : bool} -> 'r rel -> unit

  val formatDoc : TableFmt.config -> 'r rel -> TableFmt.role Pretty.doc
  val formatString : TableFmt.config -> 'r rel -> string
  val formatOrderedString : TableFmt.config -> 'r ordered -> string
  val installPrinters : unit -> unit

  val toCanonical : {workload : string} -> 'r rel -> ParityHarness.table
  val orderedToCanonical : {workload : string} -> 'r ordered -> ParityHarness.table
end
