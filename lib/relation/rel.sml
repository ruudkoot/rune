(* Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
   (`Rel.t` unordered sets with Darwen FDs + `Rel.ordered` explicit sequence
   tier), relational-OLAP operators (`groupingSets`, `rollup`, `cube`, typed
   `pivot`), zero-box scalar lookups, single-pass windowing, and unboxed
   `asofJoin`.

   Implements: REL *)

(* Internal representation, zero-copy row handles, lazy index cache,
   and cross-module helpers shared across `lib/relation` without leaking into
   `exports`. *)
structure RelInternal :>
sig
  type t
  type ordered
  type row

  datatype pivot_agg =
      PivotSum
    | PivotMean
    | PivotCount
    | PivotMin
    | PivotMax
    | PivotFirst
    | PivotLast

  type describe_row = {
    col : string,
    count : int,
    nullCount : int,
    mean : real option,
    std : real option,
    minStr : string option,
    maxStr : string option
  }

  exception ColumnNotFound of string
  exception LengthMismatch of string
  exception KeyConflict of string
  exception NaNKey of string
  exception SchemaError of string
  exception ExecError of string

  (* ---- Public REL Operations ---- *)
  val empty : RelCol.any_col list -> t
  val emptyFromSpec : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
                       fds : FdSet.t, rejectNaN : bool} -> t
  val fromColumns : RelCol.col_data list -> t
  val fromColumnsWithKey : RelCol.any_col list -> RelCol.col_data list -> t
  val fromColumnsRaw : {columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> t
  val fromBackend : RelPlan.backend_source -> t
  val materialize : t -> t
  val materializeWith : RelPlan.opt_config -> t -> t

  val nrows : t -> int
  val ncols : t -> int
  val isEmpty : t -> bool
  val schema : t -> (string * RelCol.col_kind) list
  val colNames : t -> string list
  val hasCol : t * string -> bool
  val colKind : t * string -> RelCol.col_kind
  val colData : t * string -> RelCol.col_data
  val columns : t -> RelCol.col_data list
  val getCol : 'a RelCol.col -> t -> 'a vector
  val getColOpt : 'a RelCol.col -> t -> 'a option vector
  val rowAt : t * int -> row
  val rowGet : 'a RelCol.col -> row -> 'a
  val rowGetOpt : 'a RelCol.col -> row -> 'a option
  val limit : int -> t -> t
  val planOf : t -> RelPlan.plan
  val optimizePlan : t -> RelPlan.plan
  val explain : t -> string
  val lastTelemetry : t -> RelPlan.exec_telemetry

  val fds : t -> FdSet.t
  val keyCols : t -> string list list
  val addKey : RelCol.any_col list -> t -> t
  val withFds : FdSet.t -> t -> t
  val isSuperkey : RelCol.any_col list -> t -> bool
  val bcnfNormalize : t -> t list
  val rejectNaN : t -> bool
  val withRejectNaN : bool -> t -> t

  val select : bool RelExpr.t -> t -> t
  val filter : bool RelExpr.t -> t -> t
  val project : RelCol.any_col list -> t -> t
  val projectDroppingKeys : RelCol.any_col list -> t -> t
  val projectNames : string list -> t -> t
  val dropCols : string list -> t -> t
  val renameCols : (string * string) list -> t -> t
  val extend : 'a RelCol.col * 'a RelExpr.t -> t -> t
  val withCol : 'a RelCol.col * 'a RelExpr.t -> t -> t
  val withCols : RelPlan.proj_item list -> t -> t
  val equijoin : RelCol.any_col list -> t * t -> t
  val equijoinOn : (string * string) list -> t * t -> t
  val naturalJoin : t * t -> t
  val thetaJoin : bool RelExpr.t -> t * t -> t
  val leftJoin : RelCol.any_col list -> t * t -> t
  val rightJoin : RelCol.any_col list -> t * t -> t
  val fullJoin : RelCol.any_col list -> t * t -> t
  val semijoin : RelCol.any_col list -> t * t -> t
  val antijoin : RelCol.any_col list -> t * t -> t
  val product : t * t -> t
  val crossJoinWithSuffix : {leftSuffix : string, rightSuffix : string} -> t * t -> t
  val divide : t * t -> t
  val union : t * t -> t
  val unionAll : t * t -> t
  val intersect : t * t -> t
  val difference : t * t -> t
  val distinct : t -> t
  val distinctOn : RelCol.any_col list -> t -> t

  val groupBy : RelCol.any_col list -> RelExpr.agg list -> t -> t
  val aggAll : RelExpr.agg list -> t -> t
  val groupingSets : RelCol.any_col list list -> RelExpr.agg list -> t -> t
  val rollup : RelCol.any_col list -> RelExpr.agg list -> t -> t
  val cube : RelCol.any_col list -> RelExpr.agg list -> t -> t

  val lookup : 'k RelCol.col * 'k -> t -> t
  val lookupRow : 'k RelCol.col * 'k -> t -> row option
  val lookupRows : 'k RelCol.col * 'k -> t -> row list
  val lookupInt : int RelCol.col * int -> t -> row list
  val lookupReal : real RelCol.col * real -> t -> row list
  val lookupString : string RelCol.col * string -> t -> row list
  val lookupDate : CivilDate.t RelCol.col * CivilDate.t -> t -> row list
  val rangeLookup : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> t
  val rangeRows : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
  val rangeInt : int RelCol.col * int option * int option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
  val buildHashIndex : RelCol.any_col list -> t -> t
  val buildOrderedIndex : 'k RelCol.col -> t -> t
  val hasHashIndex : t * string list -> bool
  val hasOrderedIndex : t * string -> bool

  val orderBy : RelExpr.sort_spec list -> t -> ordered
  val toRel : ordered -> t
  val orderedNrows : ordered -> int
  val orderedNcols : ordered -> int
  val orderedColNames : ordered -> string list
  val orderedGetCol : 'a RelCol.col -> ordered -> 'a vector
  val orderedGetColOpt : 'a RelCol.col -> ordered -> 'a option vector
  val orderedHead : int -> ordered -> ordered
  val orderedTail : int -> ordered -> ordered
  val orderedSlice : int * int -> ordered -> ordered
  val window : RelCol.any_col list -> RelExpr.sort_spec list -> RelExpr.win_spec list -> t -> ordered
  val windowOrdered : RelCol.any_col list -> RelExpr.win_spec list -> ordered -> ordered
  val asofJoin : {by : RelCol.any_col list, on : 'k RelCol.col,
                  direction : 'k RelExpr.asof_dir} -> ordered * ordered -> ordered

  val fillMissing : 'a RelCol.col * 'a -> t -> t
  val dropMissing : t -> t
  val dropMissingIn : RelCol.any_col list -> t -> t
  val pivot : {index : RelCol.any_col list, columns : RelCol.any_col,
               values : RelCol.any_col, agg : pivot_agg} -> t -> t
  val melt : {idVars : RelCol.any_col list, valueVars : RelCol.any_col list,
              varName : string, valName : string} -> t -> t
  val explode : 'a list RelCol.col * 'a RelCol.col -> t -> t
  val explodeOuter : 'a list RelCol.col * 'a RelCol.col -> t -> t
  val describe : t -> describe_row list
  val sample : {n : int, seed : int} -> t -> t
  val concat : t list -> t
  val hstack : t list -> t
  val pipe : 'a * ('a -> 'b) -> 'b

  (* ---- Internal Cross-Module Helpers for M6-M11 ---- *)
  val fromMaterialized : {cols : RelCol.col_data list, fds : FdSet.t,
                          rejectNaN : bool, telemetry : RelPlan.exec_telemetry} -> t
  val fromPlan : {plan : RelPlanInternal.plan, fds : FdSet.t, rejectNaN : bool} -> t
  val columnsOf : t -> RelCol.col_data list
  val colVecOf : t -> RelCol.col_data vector
  val colAt : t * string -> RelCol.col_data
  val schemaOf : t -> (string * RelCol.col_kind) list
  val fdsOf : t -> FdSet.t
  val rejectNaNOf : t -> bool
  val telemetryOf : t -> RelPlan.exec_telemetry

  val rowCols : row -> RelCol.col_data vector
  val rowColMap : row -> int StringTable.table
  val rowIndex : row -> int
  val makeRow : RelCol.col_data vector * int StringTable.table * int -> row

  val orderedFromCols : {cols : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> ordered
  val orderedColumnsOf : ordered -> RelCol.col_data list
  val orderedColVecOf : ordered -> RelCol.col_data vector
  val orderedSchemaOf : ordered -> (string * RelCol.col_kind) list
  val orderedRowAt : ordered * int -> row
  val orderedFdsOf : ordered -> FdSet.t
  val orderedRejectNaNOf : ordered -> bool

  val translateExn : (unit -> 'a) -> 'a
end =
struct
  datatype pivot_agg =
      PivotSum
    | PivotMean
    | PivotCount
    | PivotMin
    | PivotMax
    | PivotFirst
    | PivotLast

  type describe_row = {
    col : string,
    count : int,
    nullCount : int,
    mean : real option,
    std : real option,
    minStr : string option,
    maxStr : string option
  }

  exception ColumnNotFound of string
  exception LengthMismatch of string
  exception KeyConflict of string
  exception NaNKey = OrdHash.NaNKey
  exception SchemaError of string
  exception ExecError of string

  (* ---- Exception Translation ---- *)

  fun translateExn (f : unit -> 'a) : 'a =
    f ()
    handle
      RelPlanInternal.ColumnNotFound s => raise ColumnNotFound s
    | RelPlanInternal.LengthMismatch s => raise LengthMismatch s
    | RelPlanInternal.KeyConflict s => raise KeyConflict s
    | RelPlanInternal.NaNKey s => raise NaNKey s
    | RelPlanInternal.SchemaViolation s => raise SchemaError s
    | RelPlanInternal.PlanError s => raise SchemaError s
    | RelPlanInternal.ExecViolation s => raise ExecError s

  (* ---- Index Cache Data Structures ---- *)

  datatype hash_index =
      HashInt of {slotKeys : int array, slotHead : int array, next : int array, mask : word}
    | HashDate of {slotKeys : int array, slotHead : int array, next : int array, mask : word}
    | HashReal of {slotKeys : real array, slotHead : int array, next : int array, mask : word}
    | HashStrFlat of int list StringTable.table
    | HashStrDict of {strToCode : int StringTable.table, buckets : int list array}
    | HashMulti of {cols : RelCol.col_data vector, tbl : int list IntTable.table}

  datatype ord_index =
      OrdInt of {keys : int vector, rowIds : int vector}
    | OrdDate of {keys : int vector, rowIds : int vector}
    | OrdReal of {keys : RealVector.vector, rowIds : int vector, hasNan : bool}
    | OrdGeneric of {colData : RelCol.col_data, rowIds : int vector}

  type index_cache = {
    hashIdxs : (string list * hash_index) list,
    ordIdxs : (string * ord_index) list
  }

  val emptyIndexCache : index_cache = {hashIdxs = [], ordIdxs = []}

  type row_ctx = RelCol.col_data vector * int StringTable.table

  datatype row = Row of row_ctx * int

  type mat_data = {
    cols : RelCol.col_data list,
    colVec : RelCol.col_data vector,
    colMap : int StringTable.table,
    rowCtx : row_ctx,
    nrows : int,
    fds : FdSet.t,
    rejectNaN : bool,
    telemetry : RelPlan.exec_telemetry,
    indexes : index_cache ref
  }

  datatype t =
      Lazy of {
        plan : RelPlanInternal.plan,
        schema : (string * RelCol.col_kind) list,
        fds : FdSet.t,
        rejectNaN : bool,
        cached : mat_data option ref
      }
    | Materialized of mat_data

  datatype ordered = Ordered of {
    cols : RelCol.col_data list,
    colVec : RelCol.col_data vector,
    colMap : int StringTable.table,
    rowCtx : row_ctx,
    nrows : int,
    fds : FdSet.t,
    rejectNaN : bool
  }

  (* ---- Low-Level Helpers ---- *)

  fun attrSetIsEmpty (s : FdSet.attr_set) : bool = List.null (FdSet.setToList s)

  fun buildColMeta (cols : RelCol.col_data list) : RelCol.col_data vector * int StringTable.table * int =
    let
      val colVec = Vector.fromList cols
      val nc = Vector.length colVec
      val tbl = StringTable.new (nc * 2 + 4)
      val lenOpt = ref (NONE : int option)
      val () =
        Vector.appi (fn (i, c) =>
          let
            val nm = RelCol.dataName c
            val n = RelCol.dataLen c
          in
            if StringTable.member (tbl, nm) then
              raise SchemaError ("Duplicate column name '" ^ nm ^ "'")
            else
              StringTable.insert (tbl, nm, i);
            case !lenOpt of
              NONE => lenOpt := SOME n
            | SOME n0 =>
                if n <> n0 then
                  raise LengthMismatch ("Column '" ^ nm ^ "' length " ^ Int.toString n
                                        ^ " differs from expected " ^ Int.toString n0)
                else ()
          end) colVec
    in
      (colVec, tbl, case !lenOpt of NONE => 0 | SOME n => n)
    end

  fun makeMatData {cols, fds, rejectNaN, telemetry} : mat_data =
    let
      val (colVec, colMap, nr) = buildColMeta cols
    in
      {
        cols = cols,
        colVec = colVec,
        colMap = colMap,
        rowCtx = (colVec, colMap),
        nrows = nr,
        fds = fds,
        rejectNaN = rejectNaN,
        telemetry = telemetry,
        indexes = ref emptyIndexCache
      }
    end

  fun fromMaterialized arg : t = Materialized (makeMatData arg)

  fun inferPlanSchemaStrict (p : RelPlanInternal.plan) : (string * RelCol.col_kind) list =
    let
      val raw = translateExn (fn () => RelPlanInternal.inferSchema p)
    in
      List.map (fn (nm, SOME k) => (nm, k)
                 | (nm, NONE) => raise SchemaError ("Unknown column kind for '" ^ nm ^ "'")) raw
    end

  fun fromPlan {plan, fds, rejectNaN} : t =
    Lazy {
      plan = plan,
      schema = inferPlanSchemaStrict plan,
      fds = fds,
      rejectNaN = rejectNaN,
      cached = ref NONE
    }

  fun ensureMat (r : t) : mat_data =
    case r of
      Materialized m => m
    | Lazy lr =>
        case !(#cached lr) of
          SOME m => m
        | NONE =>
            let
              val optP = translateExn (fn () => RelOptInternal.optimizeWith RelPlanInternal.defaultConfig (#plan lr))
              val res = translateExn (fn () => RelExec.exec optP)
              val m = makeMatData {
                cols = #cols res,
                fds = #fds res,
                rejectNaN = #rejectNaN lr,
                telemetry = #telemetry res
              }
            in
              #cached lr := SOME m;
              m
            end

  fun schemaOfLazyOrMat (r : t) : (string * RelCol.col_kind) list =
    case r of
      Materialized m => List.map (fn c => (RelCol.dataName c, RelCol.dataKind c)) (#cols m)
    | Lazy lr => #schema lr

  fun lookupSchemaKind (sch : (string * RelCol.col_kind) list, nm : string) : RelCol.col_kind =
    case List.find (fn (n, _) => n = nm) sch of
      SOME (_, k) => k
    | NONE => raise ColumnNotFound ("Column '" ^ nm ^ "' not found")

  fun hasSchemaName (sch : (string * RelCol.col_kind) list, nm : string) : bool =
    List.exists (fn (n, _) => n = nm) sch

  fun findColIdxInCtx ((colVec, colMap) : row_ctx, nm : string) : int =
    let val nc = Vector.length colVec
    in
      if nc <= 8 then
        let
          fun scan i =
            if i >= nc then raise ColumnNotFound ("Column '" ^ nm ^ "' not found")
            else if RelCol.dataName (Vector.sub (colVec, i)) = nm then i
            else scan (i + 1)
        in
          scan 0
        end
      else
        case StringTable.find (colMap, nm) of
          SOME idx => idx
        | NONE => raise ColumnNotFound ("Column '" ^ nm ^ "' not found")
    end

  fun findColDataInMat (m : mat_data, nm : string) : RelCol.col_data =
    Vector.sub (#colVec m, findColIdxInCtx (#rowCtx m, nm))

  fun findColDataInMatChecked (m : mat_data, c : 'a RelCol.col) : RelCol.col_data =
    let
      val d = findColDataInMat (m, RelCol.name c)
    in
      if RelCol.prismId c = RelColInternal.dataPrismId d then d
      else raise RelCol.TypeMismatch ("TypeMismatch on column '" ^ RelCol.name c ^ "'")
    end

  fun findColDataAnyChecked (m : mat_data, c : RelCol.any_col) : RelCol.col_data =
    let
      val d = findColDataInMat (m, RelCol.anyName c)
    in
      if RelColInternal.anyMatchesData (c, d) then d
      else raise RelCol.TypeMismatch ("TypeMismatch on column '" ^ RelCol.anyName c ^ "'")
    end

  (* ---- Hash & Equality Helpers ---- *)

  fun mixCombine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val s = Word64.+ (h1, 0wx9E3779B97F4A7C15)
      val s = Word64.+ (s, Word64.<< (h2, 0w6))
      val s = Word64.+ (s, Word64.>> (h2, 0w2))
    in
      Random.hash (Word64.xorb (h1, s))
    end

  fun rowHash (cols : RelCol.col_data vector, r : int) : int =
    let
      val nc = Vector.length cols
      fun loop (k, acc : Word64.word) =
        if k >= nc then
          Word.toIntX (Word.fromLarge (Word64.xorb (acc, Word64.>> (acc, 0w63))))
        else
          let val hw = Word.toLarge (RelColInternal.hashAt (Vector.sub (cols, k), r))
          in loop (k + 1, mixCombine64 (acc, hw)) end
    in
      loop (0, 0wx9E3779B97F4A7C15)
    end

  fun rowsEqual (cols : RelCol.col_data vector, r1 : int, r2 : int) : bool =
    let
      val nc = Vector.length cols
      fun loop k =
        if k >= nc then true
        else if RelColInternal.cmpAt (Vector.sub (cols, k), r1, r2) = EQUAL then loop (k + 1)
        else false
    in
      loop 0
    end

  fun distinctIndicesOn (keyCols : RelCol.col_data list, nrows : int) : int vector =
    if nrows = 0 then Vector.fromList []
    else if List.null keyCols then Vector.fromList [0]
    else
      let
        val kv = Vector.fromList keyCols
        val tbl : int list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
        val out = DynArray.new (Int.min (nrows, 64), 0)
        fun loop r =
          if r >= nrows then ()
          else
            let
              val h = rowHash (kv, r)
              val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
              val seen = List.exists (fn r0 => rowsEqual (kv, r0, r)) bucket
            in
              if seen then ()
              else (IntTable.insert (tbl, h, r :: bucket); DynArray.push (out, r));
              loop (r + 1)
            end
        val () = loop 0
      in
        DynArray.toVector out
      end

  fun groupRowIndices (keyCols : RelCol.col_data list, nrows : int, emptyZeroGroup : bool)
        : int vector vector * int vector =
    if List.null keyCols then
      if nrows = 0 then
        if emptyZeroGroup then (Vector.fromList [Vector.fromList []], Vector.fromList [])
        else (Vector.fromList [], Vector.fromList [])
      else
        (Vector.fromList [Vector.tabulate (nrows, fn i => i)], Vector.fromList [0])
    else if nrows = 0 then
      (Vector.fromList [], Vector.fromList [])
    else
      let
        val kv = Vector.fromList keyCols
        val tbl : (int * int) list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
        val reps = DynArray.new (Int.min (nrows, 64), 0)
        val groupLists = DynArray.new (Int.min (nrows, 64), [] : int list)
        fun loop r =
          if r >= nrows then ()
          else
            let
              val h = rowHash (kv, r)
              val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
            in
              (case List.find (fn (r0, _) => rowsEqual (kv, r0, r)) bucket of
                 SOME (_, gid) =>
                   DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
               | NONE =>
                   let val gid = DynArray.length reps
                   in
                     IntTable.insert (tbl, h, (r, gid) :: bucket);
                     DynArray.push (reps, r);
                     DynArray.push (groupLists, [r])
                   end);
              loop (r + 1)
            end
        val () = loop 0
        val ng = DynArray.length groupLists
        val groups =
          Vector.tabulate (ng, fn g => Vector.fromList (List.rev (DynArray.sub (groupLists, g))))
      in
        (groups, DynArray.toVector reps)
      end

  fun checkKeyUniqueness (keyData : RelCol.col_data list, nrows : int, rejectNaN : bool) : unit =
    let
      val () =
        if rejectNaN then
          List.app (fn d =>
            if RelColInternal.hasNan d then
              raise NaNKey ("NaN key encountered in column '" ^ RelCol.dataName d ^ "' with rejectNaN=true")
            else ()) keyData
        else ()
    in
      if nrows <= 1 then ()
      else if List.null keyData then
        raise KeyConflict "KeyConflict: empty candidate key allows at most 1 row"
      else if List.length keyData = 1 then
        let val d = hd keyData
        in
          case (#repr (RelColInternal.inspect d), RelCol.nullCount d) of
            (RelColInternal.RInt v, 0) =>
              let
                val tbl : unit IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
                fun loop r =
                  if r >= nrows then ()
                  else
                    let val k = Vector.sub (v, r)
                    in
                      if IntTable.member (tbl, k) then
                        raise KeyConflict ("KeyConflict: duplicate key in column '" ^ RelCol.dataName d ^ "'")
                      else (IntTable.insert (tbl, k, ()); loop (r + 1))
                    end
              in
                loop 0
              end
          | (RelColInternal.RDate v, 0) =>
              let
                val tbl : unit IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
                fun loop r =
                  if r >= nrows then ()
                  else
                    let val k = Vector.sub (v, r)
                    in
                      if IntTable.member (tbl, k) then
                        raise KeyConflict ("KeyConflict: duplicate key in column '" ^ RelCol.dataName d ^ "'")
                      else (IntTable.insert (tbl, k, ()); loop (r + 1))
                    end
              in
                loop 0
              end
          | (RelColInternal.RStrFlat v, 0) =>
              let
                val tbl : unit StringTable.table = StringTable.new (Int.min (nrows * 2, 65536) + 8)
                fun loop r =
                  if r >= nrows then ()
                  else
                    let val k = Vector.sub (v, r)
                    in
                      if StringTable.member (tbl, k) then
                        raise KeyConflict ("KeyConflict: duplicate key in column '" ^ RelCol.dataName d ^ "'")
                      else (StringTable.insert (tbl, k, ()); loop (r + 1))
                    end
              in
                loop 0
              end
          | _ =>
              let
                val kv = Vector.fromList [d]
                val tbl : int list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
                fun loop r =
                  if r >= nrows then ()
                  else
                    let
                      val h = rowHash (kv, r)
                      val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
                    in
                      if List.exists (fn r0 => rowsEqual (kv, r0, r)) bucket then
                        raise KeyConflict ("KeyConflict: duplicate key in column '" ^ RelCol.dataName d ^ "'")
                      else (IntTable.insert (tbl, h, r :: bucket); loop (r + 1))
                    end
              in
                loop 0
              end
        end
      else
        let
          val kv = Vector.fromList keyData
          val tbl : int list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
          fun loop r =
            if r >= nrows then ()
            else
              let
                val h = rowHash (kv, r)
                val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
              in
                if List.exists (fn r0 => rowsEqual (kv, r0, r)) bucket then
                  raise KeyConflict "KeyConflict: duplicate composite candidate key"
                else (IntTable.insert (tbl, h, r :: bucket); loop (r + 1))
              end
        in
          loop 0
        end
    end

  (* ---- Construction & Materialization ---- *)

  fun empty (cols : RelCol.any_col list) : t =
    let
      val seen = StringTable.new (List.length cols * 2 + 4)
      val () =
        List.app (fn c =>
          let val nm = RelCol.anyName c
          in
            if StringTable.member (seen, nm) then
              raise SchemaError ("empty: duplicate column name '" ^ nm ^ "'")
            else StringTable.insert (seen, nm, ())
          end) cols
      val colDatas = List.map (fn c => RelColInternal.makeAllNull (c, 0)) cols
    in
      fromMaterialized {
        cols = colDatas,
        fds = FdSet.empty,
        rejectNaN = false,
        telemetry = RelPlanInternal.emptyTelemetry
      }
    end

  fun emptyFromSpec {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
                     fds : FdSet.t, rejectNaN : bool} : t =
    let
      val seen = StringTable.new (List.length cols * 2 + 4)
      val () =
        List.app (fn c =>
          let val nm = RelCol.anyName c
          in
            if StringTable.member (seen, nm) then
              raise SchemaError ("emptyFromSpec: duplicate column name '" ^ nm ^ "'")
            else StringTable.insert (seen, nm, c)
          end) cols
      val () =
        List.app (fn kc =>
          let val nm = RelCol.anyName kc
          in
            case StringTable.find (seen, nm) of
              NONE => raise ColumnNotFound ("emptyFromSpec: key column '" ^ nm ^ "' not found")
            | SOME c =>
                if RelCol.anyPrismId c <> RelCol.anyPrismId kc then
                  raise RelCol.TypeMismatch ("emptyFromSpec: key column '" ^ nm ^ "' type mismatch")
                else ()
          end) keyCols
      val colDatas = List.map (fn c => RelColInternal.makeAllNull (c, 0)) cols
      val universe = FdSet.setFromList (List.map RelCol.anyName cols)
      val combinedFds =
        if List.null keyCols then fds
        else
          let
            val keySet = FdSet.setFromList (List.map RelCol.anyName keyCols)
            val keyFds = FdSet.fromKeys {universe = universe, keys = [keySet]}
          in
            FdSet.fromList (FdSet.toList fds @ FdSet.toList keyFds)
          end
    in
      fromMaterialized {
        cols = colDatas,
        fds = combinedFds,
        rejectNaN = rejectNaN,
        telemetry = RelPlanInternal.emptyTelemetry
      }
    end

  fun fromColumns (cols : RelCol.col_data list) : t =
    fromMaterialized {
      cols = cols,
      fds = FdSet.empty,
      rejectNaN = false,
      telemetry = RelPlanInternal.emptyTelemetry
    }

  fun fromColumnsRaw {columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} : t =
    fromMaterialized {
      cols = columns,
      fds = fds,
      rejectNaN = rejectNaN,
      telemetry = RelPlanInternal.emptyTelemetry
    }

  fun fromColumnsWithKey (keys : RelCol.any_col list) (cols : RelCol.col_data list) : t =
    let
      val m = makeMatData {
        cols = cols,
        fds = FdSet.empty,
        rejectNaN = true,
        telemetry = RelPlanInternal.emptyTelemetry
      }
      val keySeen = StringTable.new (List.length keys * 2 + 4)
      val keyDatas =
        List.map (fn k =>
          let
            val nm = RelCol.anyName k
            val () =
              if StringTable.member (keySeen, nm) then
                raise SchemaError ("fromColumnsWithKey: duplicate key column '" ^ nm ^ "'")
              else StringTable.insert (keySeen, nm, ())
          in
            findColDataAnyChecked (m, k)
          end) keys
      val () = checkKeyUniqueness (keyDatas, #nrows m, true)
      val universe = FdSet.setFromList (List.map RelCol.dataName cols)
      val keySet = FdSet.setFromList (List.map RelCol.anyName keys)
      val keyFds = FdSet.fromKeys {universe = universe, keys = [keySet]}
    in
      Materialized {
        cols = #cols m,
        colVec = #colVec m,
        colMap = #colMap m,
        rowCtx = #rowCtx m,
        nrows = #nrows m,
        fds = keyFds,
        rejectNaN = true,
        telemetry = #telemetry m,
        indexes = #indexes m
      }
    end

  fun fromBackend (src : RelPlan.backend_source) : t =
    fromPlan {
      plan = RelPlanInternal.ExternalScan src,
      fds = FdSet.empty,
      rejectNaN = false
    }

  fun materialize (r : t) : t =
    case r of
      Materialized _ => r
    | Lazy _ => Materialized (ensureMat r)

  fun materializeWith (cfg : RelPlan.opt_config) (r : t) : t =
    case r of
      Materialized m => Materialized m
    | Lazy lr =>
        let
          val optP = translateExn (fn () => RelOptInternal.optimizeWith cfg (#plan lr))
          val res = translateExn (fn () => RelExec.exec optP)
        in
          fromMaterialized {
            cols = #cols res,
            fds = #fds res,
            rejectNaN = #rejectNaN lr,
            telemetry = #telemetry res
          }
        end

  (* ---- Inspection, Row Access & Plan Diagnostics ---- *)

  fun nrows (r : t) : int = #nrows (ensureMat r)

  fun ncols (r : t) : int = List.length (schemaOfLazyOrMat r)

  fun isEmpty (r : t) : bool = nrows r = 0

  fun schema (r : t) : (string * RelCol.col_kind) list = schemaOfLazyOrMat r

  fun colNames (r : t) : string list = List.map #1 (schemaOfLazyOrMat r)

  fun hasCol (r : t, name : string) : bool =
    case r of
      Materialized m => StringTable.member (#colMap m, name)
    | Lazy lr => hasSchemaName (#schema lr, name)

  fun colKind (r : t, name : string) : RelCol.col_kind =
    lookupSchemaKind (schemaOfLazyOrMat r, name)

  fun colData (r : t, name : string) : RelCol.col_data =
    findColDataInMat (ensureMat r, name)

  fun columns (r : t) : RelCol.col_data list = #cols (ensureMat r)

  fun getCol (c : 'a RelCol.col) (r : t) : 'a vector =
    let
      val m = ensureMat r
      val d = findColDataInMat (m, RelCol.name c)
    in
      RelCol.toVector c d
    end

  fun getColOpt (c : 'a RelCol.col) (r : t) : 'a option vector =
    let
      val m = ensureMat r
      val d = findColDataInMat (m, RelCol.name c)
    in
      RelCol.toOptVector c d
    end

  fun rowAt (r : t, i : int) : row =
    let
      val m = ensureMat r
    in
      if i < 0 orelse i >= #nrows m then raise Subscript
      else Row (#rowCtx m, i)
    end

  fun rowGet (c : 'a RelCol.col) (Row (ctx, idx) : row) : 'a =
    let
      val colIdx = findColIdxInCtx (ctx, RelCol.name c)
      val d = Vector.sub (#1 ctx, colIdx)
    in
      RelCol.get c (d, idx)
    end

  fun rowGetOpt (c : 'a RelCol.col) (Row (ctx, idx) : row) : 'a option =
    let
      val colIdx = findColIdxInCtx (ctx, RelCol.name c)
      val d = Vector.sub (#1 ctx, colIdx)
    in
      RelCol.getOpt c (d, idx)
    end

  fun planOf (r : t) : RelPlan.plan =
    case r of
      Lazy lr => #plan lr
    | Materialized m => RelPlanInternal.Scan {cols = #cols m, fds = #fds m, rejectNaN = #rejectNaN m}

  fun optimizePlan (r : t) : RelPlan.plan =
    translateExn (fn () => RelOptInternal.optimize (planOf r))

  fun explain (r : t) : string =
    RelPlanInternal.toString (optimizePlan r)

  fun lastTelemetry (r : t) : RelPlan.exec_telemetry =
    case r of
      Materialized m => #telemetry m
    | Lazy lr =>
        case !(#cached lr) of
          SOME m => #telemetry m
        | NONE => RelPlanInternal.emptyTelemetry

  fun fds (r : t) : FdSet.t =
    case r of
      Materialized m => #fds m
    | Lazy lr => #fds lr

  fun rejectNaN (r : t) : bool =
    case r of
      Materialized m => #rejectNaN m
    | Lazy lr => #rejectNaN lr

  fun limit (n : int) (r : t) : t =
    if n < 0 then raise ExecError ("limit: negative limit " ^ Int.toString n)
    else
      fromPlan {
        plan = RelPlanInternal.Limit (n, planOf r),
        fds = fds r,
        rejectNaN = rejectNaN r
      }

  (* ---- Functional Dependencies, Candidate Keys & Normalization ---- *)

  fun keyCols (r : t) : string list list =
    let
      val u = FdSet.setFromList (colNames r)
      val keys = FdSet.candidateKeys {universe = u, fds = fds r, maxKeys = 64}
    in
      List.map FdSet.setToList keys
    end

  fun addKey (ks : RelCol.any_col list) (r : t) : t =
    let
      val m = ensureMat r
      val keyDatas = List.map (fn k => findColDataAnyChecked (m, k)) ks
      val () = checkKeyUniqueness (keyDatas, #nrows m, #rejectNaN m)
      val universe = FdSet.setFromList (List.map RelCol.dataName (#cols m))
      val keySet = FdSet.setFromList (List.map RelCol.anyName ks)
      val keyFds = FdSet.fromKeys {universe = universe, keys = [keySet]}
      val newFds = FdSet.fromList (FdSet.toList (#fds m) @ FdSet.toList keyFds)
    in
      Materialized {
        cols = #cols m,
        colVec = #colVec m,
        colMap = #colMap m,
        rowCtx = #rowCtx m,
        nrows = #nrows m,
        fds = newFds,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m,
        indexes = ref (!(#indexes m))
      }
    end

  fun withFds (f : FdSet.t) (r : t) : t =
    let
      val m = ensureMat r
      val nr = #nrows m
      val () =
        List.app (fn {lhs, rhs} =>
          let
            val lhsCols = List.map (fn nm => findColDataInMat (m, nm)) (FdSet.setToList lhs)
            val rhsCols = List.map (fn nm => findColDataInMat (m, nm)) (FdSet.setToList rhs)
          in
            if nr <= 1 orelse List.null rhsCols then ()
            else if List.null lhsCols then
              let
                val rVec = Vector.fromList rhsCols
                fun checkRow i =
                  if i >= nr then ()
                  else if rowsEqual (rVec, 0, i) then checkRow (i + 1)
                  else raise KeyConflict "withFds: FD with empty LHS violated"
              in
                checkRow 1
              end
            else
              let
                val lVec = Vector.fromList lhsCols
                val rVec = Vector.fromList rhsCols
                val tbl : int list IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
                fun loop i =
                  if i >= nr then ()
                  else
                    let
                      val h = rowHash (lVec, i)
                      val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
                    in
                      case List.find (fn r0 => rowsEqual (lVec, r0, i)) bucket of
                        SOME r0 =>
                          if rowsEqual (rVec, r0, i) then loop (i + 1)
                          else raise KeyConflict "withFds: functional dependency violated by data"
                      | NONE => (IntTable.insert (tbl, h, i :: bucket); loop (i + 1))
                    end
              in
                loop 0
              end
          end) (FdSet.toList f)
    in
      Materialized {
        cols = #cols m,
        colVec = #colVec m,
        colMap = #colMap m,
        rowCtx = #rowCtx m,
        nrows = nr,
        fds = f,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m,
        indexes = ref (!(#indexes m))
      }
    end

  fun isSuperkey (ks : RelCol.any_col list) (r : t) : bool =
    let
      val sch = schemaOfLazyOrMat r
      val () =
        List.app (fn c =>
          let val k = lookupSchemaKind (sch, RelCol.anyName c)
          in
            if k = RelCol.anyKind c then ()
            else raise RelCol.TypeMismatch ("isSuperkey: type mismatch on '" ^ RelCol.anyName c ^ "'")
          end) ks
      val universe = FdSet.setFromList (List.map #1 sch)
      val cand = FdSet.setFromList (List.map RelCol.anyName ks)
    in
      FdSet.isSuperkey ({universe = universe, fds = fds r}, cand)
    end

  fun bcnfNormalize (r : t) : t list =
    let
      val m = ensureMat r
      val allCols = #cols m
      val u = FdSet.setFromList (List.map RelCol.dataName allCols)
      val f = #fds m
    in
      if FdSet.isEmpty f orelse FdSet.isBcnf {universe = u, fds = f} then
        [Materialized m]
      else
        let
          fun decompose (attrs : FdSet.attr_set, relFds : FdSet.t) : (FdSet.attr_set * FdSet.t) list =
            let
              val fdList = FdSet.toList relFds
              fun findViolation [] = NONE
                | findViolation ({lhs, rhs} :: rest) =
                    let
                      val lhs' = FdSet.setInter (lhs, attrs)
                      val clos = FdSet.setInter (FdSet.closure (relFds, lhs'), attrs)
                      val dep = FdSet.setDiff (clos, lhs')
                    in
                      if not (attrSetIsEmpty dep)
                         andalso not (FdSet.setSubset (attrs, clos)) then
                        SOME (lhs', dep)
                      else
                        findViolation rest
                    end
            in
              case findViolation fdList of
                NONE => [(attrs, relFds)]
              | SOME (x, y) =>
                  let
                    val r1Attrs = FdSet.setUnion (x, y)
                    val r2Attrs = FdSet.setDiff (attrs, y)
                    val r1Fds = FdSet.propagateProject {universe = attrs, keep = r1Attrs, fds = relFds}
                    val r2Fds = FdSet.propagateProject {universe = attrs, keep = r2Attrs, fds = relFds}
                  in
                    decompose (r1Attrs, r1Fds) @ decompose (r2Attrs, r2Fds)
                  end
            end

          val f0 =
            let
              val allFdAttrs =
                List.foldl (fn ({lhs, rhs}, acc) => FdSet.setUnion (FdSet.setUnion (lhs, rhs), acc))
                  FdSet.setEmpty (FdSet.toList f)
            in
              if FdSet.setSubset (allFdAttrs, u) then f
              else FdSet.propagateProject {universe = FdSet.setUnion (u, allFdAttrs), keep = u, fds = f}
            end
          val pieces = decompose (u, f0)
          val nr = #nrows m
        in
          List.map (fn (leafAttrs, leafFds) =>
            let
              val projCols = List.filter (fn c => FdSet.setMember (leafAttrs, RelCol.dataName c)) allCols
              val idxs = distinctIndicesOn (projCols, nr)
              val gathered = List.map (fn c => RelColInternal.gather (c, idxs)) projCols
            in
              fromMaterialized {
                cols = gathered,
                fds = leafFds,
                rejectNaN = #rejectNaN m,
                telemetry = #telemetry m
              }
            end) pieces
        end
    end

  fun withRejectNaN (flag : bool) (r : t) : t =
    case r of
      Materialized m =>
        Materialized {
          cols = #cols m,
          colVec = #colVec m,
          colMap = #colMap m,
          rowCtx = #rowCtx m,
          nrows = #nrows m,
          fds = #fds m,
          rejectNaN = flag,
          telemetry = #telemetry m,
          indexes =
            if flag andalso not (#rejectNaN m) then ref emptyIndexCache
            else ref (!(#indexes m))
        }
    | Lazy lr =>
        Lazy {
          plan = #plan lr,
          schema = #schema lr,
          fds = #fds lr,
          rejectNaN = flag,
          cached = ref NONE
        }

  (* ---- Tier-1 Unordered Relational Algebra ---- *)

  fun select (pred : bool RelExpr.t) (r : t) : t =
    let
      val d = RelExprInternal.exprDepth pred
      val () =
        if d > RelPlanInternal.maxExprDepth then
          raise ExecError ("select: expression depth exceeds maxExprDepth")
        else ()
      val newFds = FdSet.propagateSelect (fds r, RelExprInternal.selectHints pred)
    in
      fromPlan {
        plan = RelPlanInternal.Select (pred, planOf r),
        fds = newFds,
        rejectNaN = rejectNaN r
      }
    end

  val filter = select

  fun project (cols : RelCol.any_col list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val seen = StringTable.new (List.length cols * 2 + 4)
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val () =
              if StringTable.member (seen, nm) then
                raise SchemaError ("project: duplicate column '" ^ nm ^ "'")
              else StringTable.insert (seen, nm, ())
            val k = lookupSchemaKind (sch, nm)
          in
            if k = RelCol.anyKind c then ()
            else raise RelCol.TypeMismatch ("project: type mismatch on column '" ^ nm ^ "'")
          end) cols
      val universe = FdSet.setFromList (List.map #1 sch)
      val keep = FdSet.setFromList (List.map RelCol.anyName cols)
      val curFds = fds r
      val () =
        if not (FdSet.isEmpty curFds) then
          if not (FdSet.isSuperkey ({universe = universe, fds = curFds}, keep)) then
            raise SchemaError ("project: projection drops all candidate keys without an implied surviving key (use projectDroppingKeys)")
          else ()
        else ()
      val outFds = FdSet.propagateProject {universe = universe, keep = keep, fds = curFds}
    in
      fromPlan {
        plan = RelPlanInternal.Project {cols = cols, dropKeys = false, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun projectDroppingKeys (cols : RelCol.any_col list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val seen = StringTable.new (List.length cols * 2 + 4)
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val () =
              if StringTable.member (seen, nm) then
                raise SchemaError ("projectDroppingKeys: duplicate column '" ^ nm ^ "'")
              else StringTable.insert (seen, nm, ())
            val k = lookupSchemaKind (sch, nm)
          in
            if k = RelCol.anyKind c then ()
            else raise RelCol.TypeMismatch ("projectDroppingKeys: type mismatch on column '" ^ nm ^ "'")
          end) cols
    in
      fromPlan {
        plan = RelPlanInternal.Project {cols = cols, dropKeys = true, input = planOf r},
        fds = FdSet.empty,
        rejectNaN = rejectNaN r
      }
    end

  fun projectNames (names : string list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val seen = StringTable.new (List.length names * 2 + 4)
      val () =
        List.app (fn nm =>
          let
            val () =
              if StringTable.member (seen, nm) then
                raise SchemaError ("projectNames: duplicate column '" ^ nm ^ "'")
              else StringTable.insert (seen, nm, ())
            val _ = lookupSchemaKind (sch, nm)
          in
            ()
          end) names
      val universe = FdSet.setFromList (List.map #1 sch)
      val keep = FdSet.setFromList names
      val curFds = fds r
      val () =
        if not (FdSet.isEmpty curFds) then
          if not (FdSet.isSuperkey ({universe = universe, fds = curFds}, keep)) then
            raise SchemaError ("projectNames: projection drops all candidate keys without an implied surviving key (use projectDroppingKeys)")
          else ()
        else ()
      val outFds = FdSet.propagateProject {universe = universe, keep = keep, fds = curFds}
    in
      fromPlan {
        plan = RelPlanInternal.ProjectNames {names = names, dropKeys = false, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun dropCols (names : string list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val () = List.app (fn nm => ignore (lookupSchemaKind (sch, nm))) names
      val dropSet = FdSet.setFromList names
      val universe = FdSet.setFromList (List.map #1 sch)
      val keep = FdSet.setDiff (universe, dropSet)
      val curFds = fds r
      val () =
        if not (FdSet.isEmpty curFds) then
          if not (FdSet.isSuperkey ({universe = universe, fds = curFds}, keep)) then
            raise SchemaError ("dropCols: dropping columns removes all candidate keys without an implied surviving key (use projectDroppingKeys)")
          else ()
        else ()
      val outFds = FdSet.propagateProject {universe = universe, keep = keep, fds = curFds}
    in
      fromPlan {
        plan = RelPlanInternal.DropCols {names = names, dropKeys = false, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun renameCols (mapping : (string * string) list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val () = List.app (fn (oldN, _) => ignore (lookupSchemaKind (sch, oldN))) mapping
      val tbl = StringTable.new (List.length mapping * 2 + 4)
      val () =
        List.app (fn (oldN, newN) =>
          if StringTable.member (tbl, oldN) then
            raise SchemaError ("renameCols: duplicate source column '" ^ oldN ^ "' in mapping")
          else StringTable.insert (tbl, oldN, newN)) mapping
      val seen = StringTable.new (List.length sch * 2 + 4)
      val () =
        List.app (fn (nm, _) =>
          let
            val nm' = case StringTable.find (tbl, nm) of SOME x => x | NONE => nm
          in
            if StringTable.member (seen, nm') then
              raise SchemaError ("renameCols: duplicate resulting column '" ^ nm' ^ "'")
            else StringTable.insert (seen, nm', ())
          end) sch
      val outFds = FdSet.propagateRename {fds = fds r, mapping = mapping}
    in
      fromPlan {
        plan = RelPlanInternal.Rename (mapping, planOf r),
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun extend (c : 'a RelCol.col, e : 'a RelExpr.t) (r : t) : t =
    let
      val outNm = RelCol.name c
      val sch = schemaOfLazyOrMat r
      val () =
        if hasSchemaName (sch, outNm) then
          raise SchemaError ("extend: column '" ^ outNm ^ "' already exists (use withCol to overwrite)")
        else ()
      val item = RelPlanInternal.colAssign c e
      val outFds = FdSet.propagateExtend {fds = fds r, deps = RelExpr.deps e, newAttr = outNm}
    in
      fromPlan {
        plan = RelPlanInternal.Extend {item = item, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun withCols (items : RelPlan.proj_item list) (r : t) : t =
    let
      val seen = StringTable.new (List.length items * 2 + 4)
      val writtenList =
        List.map (fn RelPlanInternal.ProjItem ir =>
          let val nm = RelCol.anyName (#outCol ir)
          in
            if StringTable.member (seen, nm) then
              raise SchemaError ("withCols: duplicate target column '" ^ nm ^ "'")
            else StringTable.insert (seen, nm, ());
            (nm, #deps ir)
          end) items
      val overwrittenSet = FdSet.setFromList (List.map #1 writtenList)
      val curFds = fds r
      val survivingFds =
        List.foldr (fn ({lhs, rhs}, acc) =>
          if not (attrSetIsEmpty (FdSet.setInter (lhs, overwrittenSet))) then acc
          else
            let val rhs' = FdSet.setDiff (rhs, overwrittenSet)
            in if attrSetIsEmpty rhs' then acc else {lhs = lhs, rhs = rhs'} :: acc end)
          [] (FdSet.toList curFds)
      val addedFds =
        List.foldr (fn ((nm, ds), acc) =>
          if attrSetIsEmpty (FdSet.setInter (ds, overwrittenSet)) then
            {lhs = ds, rhs = FdSet.setFromList [nm]} :: acc
          else acc) [] writtenList
      val outFds = FdSet.fromList (survivingFds @ addedFds)
    in
      fromPlan {
        plan = RelPlanInternal.WithCols {items = items, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun withCol (c : 'a RelCol.col, e : 'a RelExpr.t) (r : t) : t =
    withCols [RelPlanInternal.colAssign c e] r

  fun checkJoinSchemas (kind : RelPlanInternal.join_kind, on : (string * string) list,
                        lSch : (string * RelCol.col_kind) list,
                        rSch : (string * RelCol.col_kind) list) : unit =
    let
      val () =
        List.app (fn (lc, rc) =>
          let
            val lk = lookupSchemaKind (lSch, lc)
            val rk = lookupSchemaKind (rSch, rc)
          in
            if lk = rk then ()
            else raise RelCol.TypeMismatch ("Join key type mismatch between '" ^ lc ^ "' and '" ^ rc ^ "'")
          end) on
    in
      case kind of
        RelPlanInternal.JoinSemi => ()
      | RelPlanInternal.JoinAnti => ()
      | _ =>
          let
            val droppedRight =
              List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
          in
            List.app (fn (rn, _) =>
              if not (List.exists (fn d => d = rn) droppedRight) andalso hasSchemaName (lSch, rn) then
                raise SchemaError ("join: duplicate non-unified column '" ^ rn ^ "'")
              else ()) rSch
          end
    end

  fun joinWithKind (kind : RelPlanInternal.join_kind, on : (string * string) list, l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () = checkJoinSchemas (kind, on, lSch, rSch)
      val outFds =
        case kind of
          RelPlanInternal.JoinSemi => fds l
        | RelPlanInternal.JoinAnti => fds l
        | RelPlanInternal.JoinInner =>
            let
              val droppedRight =
                List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
              val rKept = List.filter (fn (rn, _) => not (List.exists (fn d => d = rn) droppedRight)) rSch
              val outNames = FdSet.setFromList (List.map #1 lSch @ List.map #1 rKept)
              val rAllNames = FdSet.setFromList (List.map #1 rSch)
              val joined = FdSet.propagateJoin {left = fds l, right = fds r, eqPairs = on}
            in
              FdSet.propagateProject {
                universe = FdSet.setUnion (outNames, rAllNames),
                keep = outNames,
                fds = joined
              }
            end
        | RelPlanInternal.JoinLeft =>
            FdSet.propagateLeftJoin {left = fds l, leftAttrs = FdSet.setFromList (List.map #1 lSch)}
        | RelPlanInternal.JoinRight =>
            let
              val droppedRight =
                List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
              val rKept = List.filter (fn (rn, _) => not (List.exists (fn d => d = rn) droppedRight)) rSch
            in
              FdSet.propagateLeftJoin {left = fds r, leftAttrs = FdSet.setFromList (List.map #1 rKept)}
            end
        | RelPlanInternal.JoinFull => FdSet.empty
    in
      fromPlan {
        plan = RelPlanInternal.Join {kind = kind, on = on, left = planOf l, right = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN l orelse rejectNaN r
      }
    end

  fun equijoin (keys : RelCol.any_col list) (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val lk = lookupSchemaKind (lSch, nm)
            val rk = lookupSchemaKind (rSch, nm)
          in
            if lk <> RelCol.anyKind c orelse rk <> RelCol.anyKind c then
              raise RelCol.TypeMismatch ("equijoin: key type mismatch on '" ^ nm ^ "'")
            else ()
          end) keys
      val on = List.map (fn c => let val nm = RelCol.anyName c in (nm, nm) end) keys
    in
      joinWithKind (RelPlanInternal.JoinInner, on, l, r)
    end

  fun equijoinOn (pairs : (string * string) list) (l : t, r : t) : t =
    joinWithKind (RelPlanInternal.JoinInner, pairs, l, r)

  fun naturalJoin (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val shared =
        List.foldr (fn ((ln, lk), acc) =>
          case List.find (fn (rn, _) => rn = ln) rSch of
            NONE => acc
          | SOME (_, rk) =>
              if lk = rk then (ln, ln) :: acc
              else raise RelCol.TypeMismatch ("naturalJoin: type mismatch on shared column '" ^ ln ^ "'"))
          [] lSch
    in
      joinWithKind (RelPlanInternal.JoinInner, shared, l, r)
    end

  fun thetaJoin (pred : bool RelExpr.t) (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () =
        List.app (fn (rn, _) =>
          if hasSchemaName (lSch, rn) then
            raise SchemaError ("thetaJoin: duplicate column '" ^ rn ^ "'")
          else ()) rSch
      val baseFds = FdSet.propagateJoin {left = fds l, right = fds r, eqPairs = []}
      val outFds = FdSet.propagateSelect (baseFds, RelExprInternal.selectHints pred)
    in
      fromPlan {
        plan = RelPlanInternal.ThetaJoin {pred = pred, left = planOf l, right = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN l orelse rejectNaN r
      }
    end

  fun joinKeysByKind (kind : RelPlanInternal.join_kind) (keys : RelCol.any_col list) (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val lk = lookupSchemaKind (lSch, nm)
            val rk = lookupSchemaKind (rSch, nm)
          in
            if lk <> RelCol.anyKind c orelse rk <> RelCol.anyKind c then
              raise RelCol.TypeMismatch ("join: key type mismatch on '" ^ nm ^ "'")
            else ()
          end) keys
      val on = List.map (fn c => let val nm = RelCol.anyName c in (nm, nm) end) keys
    in
      joinWithKind (kind, on, l, r)
    end

  val leftJoin = joinKeysByKind RelPlanInternal.JoinLeft
  val rightJoin = joinKeysByKind RelPlanInternal.JoinRight
  val fullJoin = joinKeysByKind RelPlanInternal.JoinFull
  val semijoin = joinKeysByKind RelPlanInternal.JoinSemi
  val antijoin = joinKeysByKind RelPlanInternal.JoinAnti

  fun product (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () =
        List.app (fn (rn, _) =>
          if hasSchemaName (lSch, rn) then
            raise SchemaError ("product: overlapping column '" ^ rn ^ "' (use crossJoinWithSuffix)")
          else ()) rSch
      val outFds = FdSet.propagateJoin {left = fds l, right = fds r, eqPairs = []}
    in
      fromPlan {
        plan = RelPlanInternal.Product {left = planOf l, right = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN l orelse rejectNaN r
      }
    end

  fun crossJoinWithSuffix {leftSuffix : string, rightSuffix : string} (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val lMap =
        List.foldr (fn ((ln, _), acc) =>
          if hasSchemaName (rSch, ln) then (ln, ln ^ leftSuffix) :: acc else acc) [] lSch
      val rMap =
        List.foldr (fn ((rn, _), acc) =>
          if hasSchemaName (lSch, rn) then (rn, rn ^ rightSuffix) :: acc else acc) [] rSch
      val lNames' =
        List.map (fn (ln, _) => if hasSchemaName (rSch, ln) then ln ^ leftSuffix else ln) lSch
      val rNames' =
        List.map (fn (rn, _) => if hasSchemaName (lSch, rn) then rn ^ rightSuffix else rn) rSch
      val seen = StringTable.new ((List.length lNames' + List.length rNames') * 2 + 4)
      val () =
        List.app (fn nm =>
          if StringTable.member (seen, nm) then
            raise SchemaError ("crossJoinWithSuffix: column collision '" ^ nm ^ "' after suffixing")
          else StringTable.insert (seen, nm, ())) (lNames' @ rNames')
      val fdsL' = FdSet.propagateRename {fds = fds l, mapping = lMap}
      val fdsR' = FdSet.propagateRename {fds = fds r, mapping = rMap}
      val outFds = FdSet.propagateJoin {left = fdsL', right = fdsR', eqPairs = []}
    in
      fromPlan {
        plan = RelPlanInternal.CrossJoinWithSuffix {
          leftSuffix = leftSuffix, rightSuffix = rightSuffix,
          left = planOf l, right = planOf r
        },
        fds = outFds,
        rejectNaN = rejectNaN l orelse rejectNaN r
      }
    end

  fun divide (r : t, s : t) : t =
    let
      val lSch = schemaOfLazyOrMat r
      val rSch = schemaOfLazyOrMat s
      val () =
        List.app (fn (rn, rk) =>
          let val lk = lookupSchemaKind (lSch, rn)
          in
            if lk = rk then ()
            else raise RelCol.TypeMismatch ("divide: column type mismatch on '" ^ rn ^ "'")
          end) rSch
      val remCols = List.filter (fn (ln, _) => not (hasSchemaName (rSch, ln))) lSch
      val () =
        if List.null remCols then
          raise SchemaError "divide: left relation has no attributes outside right relation"
        else ()
    in
      fromPlan {
        plan = RelPlanInternal.Divide {left = planOf r, right = planOf s},
        fds = FdSet.empty,
        rejectNaN = rejectNaN r
      }
    end

  fun setOpRel (opS : RelPlanInternal.set_op, outFds : FdSet.t) (l : t, r : t) : t =
    let
      val lSch = schemaOfLazyOrMat l
      val rSch = schemaOfLazyOrMat r
      val () =
        if List.length lSch <> List.length rSch then
          raise SchemaError "SetOp: left and right schemas have different column counts"
        else ()
      val () =
        List.app (fn (ln, lk) =>
          let val rk = lookupSchemaKind (rSch, ln)
          in
            if lk = rk then ()
            else raise RelCol.TypeMismatch ("SetOp: type mismatch on column '" ^ ln ^ "'")
          end) lSch
    in
      fromPlan {
        plan = RelPlanInternal.SetOp {setOp = opS, left = planOf l, right = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN l orelse rejectNaN r
      }
    end

  fun union (l, r) = setOpRel (RelPlanInternal.SetUnion, FdSet.empty) (l, r)
  fun unionAll (l, r) = setOpRel (RelPlanInternal.SetUnionAll, FdSet.empty) (l, r)
  fun intersect (l, r) = setOpRel (RelPlanInternal.SetIntersect, fds l) (l, r)
  fun difference (l, r) = setOpRel (RelPlanInternal.SetDiff, fds l) (l, r)

  fun distinct (r : t) : t =
    fromPlan {
      plan = RelPlanInternal.Distinct (planOf r),
      fds = fds r,
      rejectNaN = rejectNaN r
    }

  fun distinctOn (cols : RelCol.any_col list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val () =
        List.app (fn c =>
          let val k = lookupSchemaKind (sch, RelCol.anyName c)
          in
            if k = RelCol.anyKind c then ()
            else raise RelCol.TypeMismatch ("distinctOn: type mismatch on '" ^ RelCol.anyName c ^ "'")
          end) cols
    in
      fromPlan {
        plan = RelPlanInternal.DistinctOn (cols, planOf r),
        fds = FdSet.empty,
        rejectNaN = rejectNaN r
      }
    end

  (* ---- Grouping & Relational-OLAP Substrate ---- *)

  fun groupBy (keys : RelCol.any_col list) (aggs : RelExpr.agg list) (r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val seenOut = StringTable.new ((List.length keys + List.length aggs) * 2 + 4)
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val k = lookupSchemaKind (sch, nm)
          in
            if k <> RelCol.anyKind c then
              raise RelCol.TypeMismatch ("groupBy: type mismatch on '" ^ nm ^ "'")
            else ();
            if StringTable.member (seenOut, nm) then
              raise SchemaError ("groupBy: duplicate key column '" ^ nm ^ "'")
            else StringTable.insert (seenOut, nm, ())
          end) keys
      val () =
        List.app (fn a =>
          let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
          in
            if StringTable.member (seenOut, nm) then
              raise SchemaError ("groupBy: duplicate output column '" ^ nm ^ "'")
            else StringTable.insert (seenOut, nm, ())
          end) aggs
      val universe = FdSet.setFromList (List.map #1 sch)
      val byNames = FdSet.setFromList (List.map RelCol.anyName keys)
      val aggNames = FdSet.setFromList (List.map (fn a => RelCol.anyName (RelExprInternal.Agg.outCol a)) aggs)
      val outFds = FdSet.propagateGroup {universe = universe, by = byNames, aggs = aggNames, fds = fds r}
    in
      fromPlan {
        plan = RelPlanInternal.GroupBy {by = keys, aggs = aggs, input = planOf r},
        fds = outFds,
        rejectNaN = rejectNaN r
      }
    end

  fun aggAll (aggs : RelExpr.agg list) (r : t) : t =
    let
      val seenOut = StringTable.new (List.length aggs * 2 + 4)
      val () =
        List.app (fn a =>
          let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
          in
            if StringTable.member (seenOut, nm) then
              raise SchemaError ("aggAll: duplicate output column '" ^ nm ^ "'")
            else StringTable.insert (seenOut, nm, ())
          end) aggs
    in
      fromPlan {
        plan = RelPlanInternal.AggAll {aggs = aggs, input = planOf r},
        fds = FdSet.empty,
        rejectNaN = rejectNaN r
      }
    end

  fun makeGroupingSetsPlan (sets : RelCol.any_col list list, aggs : RelExpr.agg list, isCube : bool, r : t) : t =
    let
      val sch = schemaOfLazyOrMat r
      val allKeyCols = translateExn (fn () => RelPlanInternal.collectUniqueGroupingCols sets)
      val () =
        if List.length sets > RelPlanInternal.maxCubeCuboids then
          raise ExecError ("GroupingSets: cuboid count " ^ Int.toString (List.length sets)
                           ^ " exceeds maxCubeCuboids = " ^ Int.toString RelPlanInternal.maxCubeCuboids)
        else if isCube andalso List.length allKeyCols > RelPlanInternal.maxCubeDims then
          raise ExecError ("cube: dimension count " ^ Int.toString (List.length allKeyCols)
                           ^ " exceeds maxCubeDims = " ^ Int.toString RelPlanInternal.maxCubeDims)
        else ()
      val seenOut = StringTable.new ((List.length allKeyCols + List.length aggs) * 2 + 4)
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.anyName c
            val k = lookupSchemaKind (sch, nm)
          in
            if k <> RelCol.anyKind c then
              raise RelCol.TypeMismatch ("GroupingSets: type mismatch on '" ^ nm ^ "'")
            else ();
            StringTable.insert (seenOut, nm, ())
          end) allKeyCols
      val () =
        List.app (fn a =>
          let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
          in
            if StringTable.member (seenOut, nm) then
              raise SchemaError ("GroupingSets: duplicate output column '" ^ nm ^ "'")
            else StringTable.insert (seenOut, nm, ())
          end) aggs
    in
      fromPlan {
        plan = RelPlanInternal.GroupingSets {
          sets = sets,
          aggs = aggs,
          isCube = isCube,
          lattice = NONE,
          input = planOf r
        },
        fds = FdSet.empty,
        rejectNaN = rejectNaN r
      }
    end

  fun groupingSets (sets : RelCol.any_col list list) (aggs : RelExpr.agg list) (r : t) : t =
    makeGroupingSetsPlan (sets, aggs, false, r)

  fun checkUniqueGroupingArg (ctx : string, cols : RelCol.any_col list) : unit =
    let
      val seen = StringTable.new (List.length cols * 2 + 4)
    in
      List.app (fn c =>
        let val nm = RelCol.anyName c
        in
          if StringTable.member (seen, nm) then
            raise SchemaError (ctx ^ ": duplicate grouping column '" ^ nm ^ "'")
          else StringTable.insert (seen, nm, ())
        end) cols
    end

  fun rollup (cols : RelCol.any_col list) (aggs : RelExpr.agg list) (r : t) : t =
    let
      val () = checkUniqueGroupingArg ("rollup", cols)
      val k = List.length cols
      val sets = List.tabulate (k + 1, fn i => List.take (cols, k - i))
    in
      makeGroupingSetsPlan (sets, aggs, false, r)
    end

  fun cube (cols : RelCol.any_col list) (aggs : RelExpr.agg list) (r : t) : t =
    let
      val () = checkUniqueGroupingArg ("cube", cols)
      val k = List.length cols
      val () =
        if k > RelPlanInternal.maxCubeDims then
          raise ExecError ("cube: dimension count " ^ Int.toString k
                           ^ " exceeds maxCubeDims = " ^ Int.toString RelPlanInternal.maxCubeDims)
        else ()
      fun subsets [] = [[]]
        | subsets (x :: xs) =
            let val rest = subsets xs
            in List.map (fn s => x :: s) rest @ rest end
    in
      makeGroupingSetsPlan (subsets cols, aggs, true, r)
    end

  (* ---- Zero-Box Scalar Lookups & Adaptive Memoized Indexes ---- *)

  fun nextPow2AtLeast (minCap : int) : int =
    let
      fun go p = if p >= minCap then p else go (p * 2)
    in
      go (if minCap <= 1 then 1 else 2)
    end

  fun hashIntFast (k : int) : word =
    let
      val w = Word.fromInt k
      val knuthPrime = Word.fromLarge (0wx9E3779B1 : Word64.word)
      val h = Word.* (w, knuthPrime)
    in
      Word.xorb (h, Word.>> (h, 0w16))
    end

  fun eqRealTotal (x : real, y : real) : bool =
    if Real.isNan x then Real.isNan y else Real.== (x, y)

  fun checkProbeNan (c : 'k RelCol.col, v : 'k, rej : bool) : unit =
    if not rej then ()
    else
      case RelColInternal.toSqlLitFn c of
        SOME toLit =>
          (case toLit v of
             RelColInternal.SLReal x =>
               if Real.isNan x then
                 raise NaNKey ("NaN key probe on column '" ^ RelCol.name c ^ "' with rejectNaN=true")
               else ()
           | _ => ())
      | NONE => ()

  fun buildHashIntIndex (v : int vector, d : RelCol.col_data, nr : int)
        : {slotKeys : int array, slotHead : int array, next : int array, mask : word} =
    if nr = 0 orelse RelCol.nullCount d = nr then
      {slotKeys = Array.array (1, 0), slotHead = Array.array (1, ~1), next = Array.array (0, ~1), mask = 0w0}
    else
      let
        val cap = nextPow2AtLeast (nr * 2 + 4)
        val maskInt = cap - 1
        val mask = Word.fromInt maskInt
        val slotKeys = Array.array (cap, 0)
        val slotHead = Array.array (cap, ~1)
        val next = Array.array (nr, ~1)
        val hasNulls = RelCol.nullCount d > 0
        fun insertRow (r, k) =
          let
            val s0 = Word.toInt (Word.andb (hashIntFast k, mask))
            fun probe s =
              let val h = Array.sub (slotHead, s)
              in
                if h < 0 then
                  (Array.update (slotKeys, s, k);
                   Array.update (slotHead, s, r))
                else if Array.sub (slotKeys, s) = k then
                  (Array.update (next, r, h);
                   Array.update (slotHead, s, r))
                else
                  let val s1 = s + 1
                  in probe (if s1 > maskInt then 0 else s1) end
              end
          in
            probe s0
          end
        fun build r =
          if r >= nr then ()
          else
            (if hasNulls andalso RelCol.isNullAt (d, r) then ()
             else insertRow (r, Vector.sub (v, r));
             build (r + 1))
        val () = build 0
      in
        {slotKeys = slotKeys, slotHead = slotHead, next = next, mask = mask}
      end

  fun buildHashRealIndex (v : RealVector.vector, d : RelCol.col_data, nr : int, rej : bool)
        : {slotKeys : real array, slotHead : int array, next : int array, mask : word} =
    let
      val () =
        if rej andalso RelColInternal.hasNan d then
          raise NaNKey ("NaN key in column '" ^ RelCol.dataName d ^ "' with rejectNaN=true")
        else ()
    in
      if nr = 0 orelse RelCol.nullCount d = nr then
        {slotKeys = Array.array (1, 0.0), slotHead = Array.array (1, ~1), next = Array.array (0, ~1), mask = 0w0}
      else
        let
          val cap = nextPow2AtLeast (nr * 2 + 4)
          val mask = Word.fromInt (cap - 1)
          val slotKeys = Array.array (cap, 0.0)
          val slotHead = Array.array (cap, ~1)
          val next = Array.array (nr, ~1)
          val hasNulls = RelCol.nullCount d > 0
          val hashR = #hash OrdHash.realTotal
          fun insertRow (r, x) =
            let
              val s0 = Word.toInt (Word.andb (hashR x, mask))
              fun probe s =
                let val h = Array.sub (slotHead, s)
                in
                  if h < 0 then
                    (Array.update (slotKeys, s, x);
                     Array.update (slotHead, s, r))
                  else if eqRealTotal (Array.sub (slotKeys, s), x) then
                    (Array.update (next, r, h);
                     Array.update (slotHead, s, r))
                  else
                    probe (Word.toInt (Word.andb (Word.fromInt (s + 1), mask)))
                end
            in
              probe s0
            end
          fun build r =
            if r >= nr then ()
            else
              (if hasNulls andalso RelCol.isNullAt (d, r) then ()
               else insertRow (r, RealVector.sub (v, r));
               build (r + 1))
          val () = build 0
        in
          {slotKeys = slotKeys, slotHead = slotHead, next = next, mask = mask}
        end
    end

  fun buildSingleHashIndex (m : mat_data, d : RelCol.col_data) : hash_index =
    let
      val nm = RelCol.dataName d
      val cache = !(#indexes m)
    in
      case List.find (fn (nms, _) => nms = [nm]) (#hashIdxs cache) of
        SOME (_, idx) => idx
      | NONE =>
          let
            val nr = #nrows m
            val idx =
              case #repr (RelColInternal.inspect d) of
                RelColInternal.RInt v => HashInt (buildHashIntIndex (v, d, nr))
              | RelColInternal.RDate v => HashDate (buildHashIntIndex (v, d, nr))
              | RelColInternal.RReal v => HashReal (buildHashRealIndex (v, d, nr, #rejectNaN m))
              | RelColInternal.RStrDict {dict, codes} =>
                  let
                    val nd = Vector.length dict
                    val strToCode = StringTable.new (nd * 2 + 4)
                    val () = Vector.appi (fn (code, s) => StringTable.insert (strToCode, s, code)) dict
                    val buckets = Array.array (nd, [] : int list)
                    val hasNulls = RelCol.nullCount d > 0
                    fun build r =
                      if r < 0 then ()
                      else
                        (if hasNulls andalso RelCol.isNullAt (d, r) then ()
                         else
                           let val c = Vector.sub (codes, r)
                           in Array.update (buckets, c, r :: Array.sub (buckets, c)) end;
                         build (r - 1))
                    val () = build (nr - 1)
                  in
                    HashStrDict {strToCode = strToCode, buckets = buckets}
                  end
              | RelColInternal.RStrFlat v =>
                  let
                    val tbl : int list StringTable.table = StringTable.new (Int.min (nr * 2, 65536) + 8)
                    val hasNulls = RelCol.nullCount d > 0
                    fun build r =
                      if r < 0 then ()
                      else
                        (if hasNulls andalso RelCol.isNullAt (d, r) then ()
                         else
                           let
                             val s = Vector.sub (v, r)
                             val prev = case StringTable.find (tbl, s) of SOME xs => xs | NONE => []
                           in
                             StringTable.insert (tbl, s, r :: prev)
                           end;
                         build (r - 1))
                    val () = build (nr - 1)
                  in
                    HashStrFlat tbl
                  end
              | _ =>
                  let
                    val kv = Vector.fromList [d]
                    val tbl : int list IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
                    val hasNulls = RelCol.nullCount d > 0
                    fun build r =
                      if r < 0 then ()
                      else
                        (if hasNulls andalso RelCol.isNullAt (d, r) then ()
                         else
                           let
                             val h = Word.toIntX (RelColInternal.hashAt (d, r))
                             val prev = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                           in
                             IntTable.insert (tbl, h, r :: prev)
                           end;
                         build (r - 1))
                    val () = build (nr - 1)
                  in
                    HashMulti {cols = kv, tbl = tbl}
                  end
            val () =
              #indexes m := {
                hashIdxs = ([nm], idx) :: #hashIdxs cache,
                ordIdxs = #ordIdxs cache
              }
          in
            idx
          end
    end

  fun probeHashIntRaw ({slotKeys, slotHead, next, mask}, k : int) : int list =
    let
      val maskInt = Word.toInt mask
      val s0 = Word.toInt (Word.andb (hashIntFast k, mask))
      fun probe s =
        let val h = Array.sub (slotHead, s)
        in
          if h < 0 then []
          else if Array.sub (slotKeys, s) = k then
            let
              fun collect (cur, acc) =
                if cur < 0 then acc
                else collect (Array.sub (next, cur), cur :: acc)
            in
              collect (h, [])
            end
          else
            let val s1 = s + 1
            in probe (if s1 > maskInt then 0 else s1) end
        end
    in
      probe s0
    end

  fun probeHashIntRows ({slotKeys, slotHead, next, mask}, ctx : row_ctx, k : int) : row list =
    let
      val maskInt = Word.toInt mask
      val s0 = Word.toInt (Word.andb (hashIntFast k, mask))
      fun probe s =
        let val h = Array.sub (slotHead, s)
        in
          if h < 0 then []
          else if Array.sub (slotKeys, s) = k then
            let
              fun collect (cur, acc) =
                if cur < 0 then acc
                else collect (Array.sub (next, cur), Row (ctx, cur) :: acc)
            in
              collect (h, [])
            end
          else
            let val s1 = s + 1
            in probe (if s1 > maskInt then 0 else s1) end
        end
    in
      probe s0
    end

  fun probeHashRealRows ({slotKeys, slotHead, next, mask}, ctx : row_ctx, k : real) : row list =
    let
      val hashR = #hash OrdHash.realTotal
      val s0 = Word.toInt (Word.andb (hashR k, mask))
      fun probe s =
        let val h = Array.sub (slotHead, s)
        in
          if h < 0 then []
          else if eqRealTotal (Array.sub (slotKeys, s), k) then
            let
              fun collect (cur, acc) =
                if cur < 0 then acc
                else collect (Array.sub (next, cur), Row (ctx, cur) :: acc)
            in
              collect (h, [])
            end
          else
            probe (Word.toInt (Word.andb (Word.fromInt (s + 1), mask)))
        end
    in
      probe s0
    end

  fun probeHashRealRaw ({slotKeys, slotHead, next, mask}, k : real) : int list =
    let
      val hashR = #hash OrdHash.realTotal
      val s0 = Word.toInt (Word.andb (hashR k, mask))
      fun probe s =
        let val h = Array.sub (slotHead, s)
        in
          if h < 0 then []
          else if eqRealTotal (Array.sub (slotKeys, s), k) then
            let
              fun collect (cur, acc) =
                if cur < 0 then acc
                else collect (Array.sub (next, cur), cur :: acc)
            in
              collect (h, [])
            end
          else
            probe (Word.toInt (Word.andb (Word.fromInt (s + 1), mask)))
        end
    in
      probe s0
    end

  fun lookupInt (c : int RelCol.col, k : int) (r : t) : row list =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
    in
      case buildSingleHashIndex (m, d) of
        HashInt h => probeHashIntRows (h, #rowCtx m, k)
      | _ => []
    end

  fun lookupReal (c : real RelCol.col, k : real) (r : t) : row list =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val () =
        if #rejectNaN m andalso Real.isNan k then
          raise NaNKey ("NaN key probe on column '" ^ RelCol.name c ^ "' with rejectNaN=true")
        else ()
    in
      case buildSingleHashIndex (m, d) of
        HashReal h => probeHashRealRows (h, #rowCtx m, k)
      | _ => []
    end

  fun lookupString (c : string RelCol.col, k : string) (r : t) : row list =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val ctx = #rowCtx m
    in
      case buildSingleHashIndex (m, d) of
        HashStrDict {strToCode, buckets} =>
          (case StringTable.find (strToCode, k) of
             NONE => []
           | SOME code => List.map (fn idx => Row (ctx, idx)) (Array.sub (buckets, code)))
      | HashStrFlat tbl =>
          (case StringTable.find (tbl, k) of
             NONE => []
           | SOME idxs => List.map (fn idx => Row (ctx, idx)) idxs)
      | _ => []
    end

  fun lookupDate (c : CivilDate.t RelCol.col, k : CivilDate.t) (r : t) : row list =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val rd = CivilDate.toRataDie k
    in
      case buildSingleHashIndex (m, d) of
        HashDate h => probeHashIntRows (h, #rowCtx m, rd)
      | _ => []
    end

  fun lookupRawIndices (c : 'k RelCol.col, v : 'k, m : mat_data) : int list =
    let
      val d = findColDataInMatChecked (m, c)
      val () = checkProbeNan (c, v, #rejectNaN m)
    in
      case buildSingleHashIndex (m, d) of
        HashInt h =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of RelColInternal.SLInt k => probeHashIntRaw (h, k) | _ => [])
           | NONE => [])
      | HashDate h =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of RelColInternal.SLDate dt => probeHashIntRaw (h, CivilDate.toRataDie dt) | _ => [])
           | NONE => [])
      | HashReal h =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of RelColInternal.SLReal x => probeHashRealRaw (h, x) | _ => [])
           | NONE => [])
      | HashStrDict {strToCode, buckets} =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of
                  RelColInternal.SLStr s =>
                    (case StringTable.find (strToCode, s) of
                       NONE => []
                     | SOME code => Array.sub (buckets, code))
                | _ => [])
           | NONE => [])
      | HashStrFlat tbl =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of
                  RelColInternal.SLStr s =>
                    (case StringTable.find (tbl, s) of NONE => [] | SOME xs => xs)
                | _ => [])
           | NONE => [])
      | HashMulti {tbl, ...} =>
          let
            val oh = RelCol.ordHash c
            val h = Word.toIntX (#hash oh v)
            val cmp = #compare oh
            val getV = RelCol.get c
          in
            case IntTable.find (tbl, h) of
              NONE => []
            | SOME bucket => List.filter (fn idx => cmp (getV (d, idx), v) = EQUAL) bucket
          end
    end

  fun lookupRows (c : 'k RelCol.col, v : 'k) (r : t) : row list =
    let
      val m = ensureMat r
      val idxs = lookupRawIndices (c, v, m)
      val ctx = #rowCtx m
    in
      List.map (fn i => Row (ctx, i)) idxs
    end

  fun lookupRow (c : 'k RelCol.col, v : 'k) (r : t) : row option =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val () = checkProbeNan (c, v, #rejectNaN m)
      val ctx = #rowCtx m
    in
      case buildSingleHashIndex (m, d) of
        HashInt {slotKeys, slotHead, next, mask} =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               (case toLit v of
                  RelColInternal.SLInt k =>
                    let
                      val s0 = Word.toInt (Word.andb (hashIntFast k, mask))
                      fun probe s =
                        let val h = Array.sub (slotHead, s)
                        in
                          if h < 0 then NONE
                          else if Array.sub (slotKeys, s) = k then
                            let
                              fun lastInChain cur =
                                let val nx = Array.sub (next, cur)
                                in if nx < 0 then cur else lastInChain nx end
                            in
                              SOME (Row (ctx, lastInChain h))
                            end
                          else probe (Word.toInt (Word.andb (Word.fromInt (s + 1), mask)))
                        end
                    in
                      probe s0
                    end
                | _ => NONE)
           | NONE => NONE)
      | _ =>
          (case lookupRawIndices (c, v, m) of
             [] => NONE
           | i :: _ => SOME (Row (ctx, i)))
    end

  fun lookup (c : 'k RelCol.col, v : 'k) (r : t) : t =
    let
      val m = ensureMat r
      val idxs = lookupRawIndices (c, v, m)
      val idxVec = Vector.fromList idxs
      val gathered = List.map (fn col => RelColInternal.gather (col, idxVec)) (#cols m)
    in
      fromMaterialized {
        cols = gathered,
        fds = #fds m,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m
      }
    end

  (* ---- Ordered Indexes & Range Probes (`B4`) ---- *)

  fun sortIntPairs (keysArr : int array, rowIdsArr : int array, n : int) : unit =
    let
      fun swap (i, j) =
        let
          val tk = Array.sub (keysArr, i)
          val tr = Array.sub (rowIdsArr, i)
        in
          Array.update (keysArr, i, Array.sub (keysArr, j));
          Array.update (rowIdsArr, i, Array.sub (rowIdsArr, j));
          Array.update (keysArr, j, tk);
          Array.update (rowIdsArr, j, tr)
        end

      fun ltIdx (i : int, j : int) : bool =
        let
          val k1 = Array.sub (keysArr, i)
          val k2 = Array.sub (keysArr, j)
        in
          k1 < k2 orelse (k1 = k2 andalso Array.sub (rowIdsArr, i) < Array.sub (rowIdsArr, j))
        end

      fun insSort (lo, hi) =
        let
          fun outer i =
            if i >= hi then ()
            else
              let
                val k = Array.sub (keysArr, i)
                val r = Array.sub (rowIdsArr, i)
                fun inner j =
                  if j <= lo then j
                  else
                    let val kj = Array.sub (keysArr, j - 1)
                    in
                      if k < kj orelse (k = kj andalso r < Array.sub (rowIdsArr, j - 1)) then
                        (Array.update (keysArr, j, kj);
                         Array.update (rowIdsArr, j, Array.sub (rowIdsArr, j - 1));
                         inner (j - 1))
                      else j
                    end
                val pos = inner i
              in
                Array.update (keysArr, pos, k);
                Array.update (rowIdsArr, pos, r);
                outer (i + 1)
              end
        in
          outer (lo + 1)
        end

      fun heapSort (lo, hi) =
        let
          val len = hi - lo
          fun siftDown (root, heapLen) =
            let
              val child = 2 * root + 1
            in
              if child >= heapLen then ()
              else
                let
                  val right = child + 1
                  val best =
                    if right < heapLen andalso ltIdx (lo + child, lo + right)
                    then right else child
                in
                  if ltIdx (lo + root, lo + best) then
                    (swap (lo + root, lo + best);
                     siftDown (best, heapLen))
                  else ()
                end
            end
          fun heapify i =
            if i < 0 then ()
            else (siftDown (i, len); heapify (i - 1))
          fun popAll endIdx =
            if endIdx <= 0 then ()
            else (swap (lo, lo + endIdx); siftDown (0, endIdx); popAll (endIdx - 1))
        in
          heapify (len div 2 - 1);
          popAll (len - 1)
        end

      fun introSort (lo, hi, depth) =
        if hi - lo <= 16 then insSort (lo, hi)
        else if depth <= 0 then heapSort (lo, hi)
        else
          let
            val mid = lo + (hi - lo) div 2
            val hi1 = hi - 1
            val () = if ltIdx (mid, lo) then swap (lo, mid) else ()
            val () = if ltIdx (hi1, lo) then swap (lo, hi1) else ()
            val () = if ltIdx (hi1, mid) then swap (mid, hi1) else ()
            val pk = Array.sub (keysArr, mid)
            val pr = Array.sub (rowIdsArr, mid)
            fun scanL i =
              let val ki = Array.sub (keysArr, i)
              in
                if ki < pk orelse (ki = pk andalso Array.sub (rowIdsArr, i) < pr) then scanL (i + 1) else i
              end
            fun scanR j =
              let val kj = Array.sub (keysArr, j)
              in
                if pk < kj orelse (pk = kj andalso pr < Array.sub (rowIdsArr, j)) then scanR (j - 1) else j
              end
            fun part (i, j) =
              let
                val i' = scanL i
                val j' = scanR j
              in
                if i' >= j' then j'
                else (swap (i', j'); part (i' + 1, j' - 1))
              end
            val split = part (lo, hi1)
          in
            introSort (lo, split + 1, depth - 1);
            introSort (split + 1, hi, depth - 1)
          end

      fun maxDepth (m, acc) = if m <= 1 then acc else maxDepth (m div 2, acc + 2)
    in
      if n > 1 then introSort (0, n, maxDepth (n, 0)) else ()
    end

  fun sortRealPairs (keysArr : RealArray.array, rowIdsArr : int array, n : int) : unit =
    let
      fun swap (i, j) =
        let
          val tk = RealArray.sub (keysArr, i)
          val tr = Array.sub (rowIdsArr, i)
        in
          RealArray.update (keysArr, i, RealArray.sub (keysArr, j));
          Array.update (rowIdsArr, i, Array.sub (rowIdsArr, j));
          RealArray.update (keysArr, j, tk);
          Array.update (rowIdsArr, j, tr)
        end

      fun lt (k1 : real, r1 : int, k2 : real, r2 : int) : bool =
        k1 < k2 orelse (Real.== (k1, k2) andalso r1 < r2)

      fun insSort (lo, hi) =
        let
          fun outer i =
            if i >= hi then ()
            else
              let
                val k = RealArray.sub (keysArr, i)
                val r = Array.sub (rowIdsArr, i)
                fun inner j =
                  if j <= lo then j
                  else
                    let
                      val kj = RealArray.sub (keysArr, j - 1)
                      val rj = Array.sub (rowIdsArr, j - 1)
                    in
                      if lt (k, r, kj, rj) then
                        (RealArray.update (keysArr, j, kj);
                         Array.update (rowIdsArr, j, rj);
                         inner (j - 1))
                      else j
                    end
                val pos = inner i
              in
                RealArray.update (keysArr, pos, k);
                Array.update (rowIdsArr, pos, r);
                outer (i + 1)
              end
        in
          outer (lo + 1)
        end

      fun heapSort (lo, hi) =
        let
          val len = hi - lo
          fun siftDown (root, heapLen) =
            let
              val child = 2 * root + 1
            in
              if child >= heapLen then ()
              else
                let
                  val right = child + 1
                  val best =
                    if right < heapLen
                       andalso lt (RealArray.sub (keysArr, lo + child), Array.sub (rowIdsArr, lo + child),
                                   RealArray.sub (keysArr, lo + right), Array.sub (rowIdsArr, lo + right))
                    then right else child
                in
                  if lt (RealArray.sub (keysArr, lo + root), Array.sub (rowIdsArr, lo + root),
                         RealArray.sub (keysArr, lo + best), Array.sub (rowIdsArr, lo + best)) then
                    (swap (lo + root, lo + best);
                     siftDown (best, heapLen))
                  else ()
                end
            end
          fun heapify i =
            if i < 0 then ()
            else (siftDown (i, len); heapify (i - 1))
          fun popAll endIdx =
            if endIdx <= 0 then ()
            else (swap (lo, lo + endIdx); siftDown (0, endIdx); popAll (endIdx - 1))
        in
          heapify (len div 2 - 1);
          popAll (len - 1)
        end

      fun introSort (lo, hi, depth) =
        if hi - lo <= 16 then insSort (lo, hi)
        else if depth <= 0 then heapSort (lo, hi)
        else
          let
            val mid = lo + (hi - lo) div 2
            val hi1 = hi - 1
            val () =
              if lt (RealArray.sub (keysArr, mid), Array.sub (rowIdsArr, mid),
                     RealArray.sub (keysArr, lo), Array.sub (rowIdsArr, lo)) then swap (lo, mid) else ()
            val () =
              if lt (RealArray.sub (keysArr, hi1), Array.sub (rowIdsArr, hi1),
                     RealArray.sub (keysArr, lo), Array.sub (rowIdsArr, lo)) then swap (lo, hi1) else ()
            val () =
              if lt (RealArray.sub (keysArr, hi1), Array.sub (rowIdsArr, hi1),
                     RealArray.sub (keysArr, mid), Array.sub (rowIdsArr, mid)) then swap (mid, hi1) else ()
            val pk = RealArray.sub (keysArr, mid)
            val pr = Array.sub (rowIdsArr, mid)
            fun scanL i =
              if lt (RealArray.sub (keysArr, i), Array.sub (rowIdsArr, i), pk, pr) then scanL (i + 1) else i
            fun scanR j =
              if lt (pk, pr, RealArray.sub (keysArr, j), Array.sub (rowIdsArr, j)) then scanR (j - 1) else j
            fun part (i, j) =
              let
                val i' = scanL i
                val j' = scanR j
              in
                if i' >= j' then j'
                else (swap (i', j'); part (i' + 1, j' - 1))
              end
            val split = part (lo, hi1)
          in
            introSort (lo, split + 1, depth - 1);
            introSort (split + 1, hi, depth - 1)
          end

      fun maxDepth (m, acc) = if m <= 1 then acc else maxDepth (m div 2, acc + 2)
    in
      if n > 1 then introSort (0, n, maxDepth (n, 0)) else ()
    end

  fun buildOrdInt (v : int vector, d : RelCol.col_data, nr : int) : {keys : int vector, rowIds : int vector} =
    let
      val nc = RelCol.nullCount d
    in
      if nr = 0 orelse nc = nr then
        {keys = Vector.fromList [], rowIds = Vector.fromList []}
      else if nc = 0 then
        let
          val x0 = Vector.sub (v, 0)
          fun scan (i, sorted, minV, maxV) =
            if i >= nr then (sorted, minV, maxV)
            else
              let
                val x = Vector.sub (v, i)
                val s' = sorted andalso Vector.sub (v, i - 1) <= x
                val mn' = if x < minV then x else minV
                val mx' = if x > maxV then x else maxV
              in
                scan (i + 1, s', mn', mx')
              end
          val (isSorted, minV, maxV) = scan (1, true, x0, x0)
        in
          if nr <= 1 orelse isSorted then
            {keys = v, rowIds = Vector.tabulate (nr, fn i => i)}
          else
            let
              val span64 = Int64.- (Int64.fromInt maxV, Int64.fromInt minV)
              val limit64 = Int64.fromInt (4 * nr + 1024)
            in
              if Int64.>= (span64, 0) andalso Int64.<= (span64, limit64) then
                let
                  val span = Int64.toInt span64 + 1
                  val counts = Array.array (span, 0)
                  fun countLoop i =
                    if i >= nr then ()
                    else
                      let val b = Vector.sub (v, i) - minV
                      in Array.update (counts, b, Array.sub (counts, b) + 1); countLoop (i + 1) end
                  val () = countLoop 0
                  fun prefix (b, acc) =
                    if b >= span then ()
                    else
                      let val c = Array.sub (counts, b)
                      in Array.update (counts, b, acc); prefix (b + 1, acc + c) end
                  val () = prefix (0, 0)
                  val keysArr = Array.array (nr, 0)
                  val rowIdsArr = Array.array (nr, 0)
                  fun scatter i =
                    if i >= nr then ()
                    else
                      let
                        val x = Vector.sub (v, i)
                        val b = x - minV
                        val pos = Array.sub (counts, b)
                      in
                        Array.update (counts, b, pos + 1);
                        Array.update (keysArr, pos, x);
                        Array.update (rowIdsArr, pos, i);
                        scatter (i + 1)
                      end
                  val () = scatter 0
                in
                  {keys = Array.vector keysArr, rowIds = Array.vector rowIdsArr}
                end
              else
                let
                  val keysArr = Array.tabulate (nr, fn i => Vector.sub (v, i))
                  val rowIdsArr = Array.tabulate (nr, fn i => i)
                  val () = sortIntPairs (keysArr, rowIdsArr, nr)
                in
                  {keys = Array.vector keysArr, rowIds = Array.vector rowIdsArr}
                end
            end
        end
      else
        let
          val m = nr - nc
          val keysArr = Array.array (m, 0)
          val rowIdsArr = Array.array (m, 0)
          fun collect (r, k) =
            if r >= nr then ()
            else if RelCol.isNullAt (d, r) then collect (r + 1, k)
            else
              (Array.update (keysArr, k, Vector.sub (v, r));
               Array.update (rowIdsArr, k, r);
               collect (r + 1, k + 1))
          val () = collect (0, 0)
          val () = sortIntPairs (keysArr, rowIdsArr, m)
        in
          {keys = Array.vector keysArr, rowIds = Array.vector rowIdsArr}
        end
    end

  fun buildOrdReal (v : RealVector.vector, d : RelCol.col_data, nr : int, rej : bool)
        : {keys : RealVector.vector, rowIds : int vector, hasNan : bool} =
    let
      val hasNan = RelColInternal.hasNan d
      val () =
        if rej andalso hasNan then
          raise NaNKey ("NaN key in column '" ^ RelCol.dataName d ^ "' with rejectNaN=true")
        else ()
      val nc = RelCol.nullCount d
    in
      if nr = 0 orelse nc = nr then
        {keys = RealVector.fromList [], rowIds = Vector.fromList [], hasNan = false}
      else if nc = 0 then
        let
          val cmp =
            if hasNan then #compare OrdHash.realTotal
            else (fn (x : real, y : real) => if x < y then LESS else if x > y then GREATER else EQUAL)
          fun isSorted i =
            if i >= nr then true
            else if cmp (RealVector.sub (v, i - 1), RealVector.sub (v, i)) <> GREATER then isSorted (i + 1)
            else false
        in
          if nr <= 1 orelse isSorted 1 then
            {keys = v, rowIds = Vector.tabulate (nr, fn i => i), hasNan = hasNan}
          else if not hasNan then
            let
              val keysArr = RealArray.tabulate (nr, fn i => RealVector.sub (v, i))
              val rowIdsArr = Array.tabulate (nr, fn i => i)
              val () = sortRealPairs (keysArr, rowIdsArr, nr)
            in
              {keys = RealArray.vector keysArr, rowIds = Array.vector rowIdsArr, hasNan = false}
            end
          else
            let
              val arr = Array.tabulate (nr, fn i => i)
              val () = ArraySort.sort (fn (a, b) => cmp (RealVector.sub (v, a), RealVector.sub (v, b))) arr
              val keys = RealVector.tabulate (nr, fn i => RealVector.sub (v, Array.sub (arr, i)))
            in
              {keys = keys, rowIds = Array.vector arr, hasNan = true}
            end
        end
      else
        let
          val m = nr - nc
        in
          if not hasNan then
            let
              val keysArr = RealArray.array (m, 0.0)
              val rowIdsArr = Array.array (m, 0)
              fun collect (r, k) =
                if r >= nr then ()
                else if RelCol.isNullAt (d, r) then collect (r + 1, k)
                else
                  (RealArray.update (keysArr, k, RealVector.sub (v, r));
                   Array.update (rowIdsArr, k, r);
                   collect (r + 1, k + 1))
              val () = collect (0, 0)
              val () = sortRealPairs (keysArr, rowIdsArr, m)
            in
              {keys = RealArray.vector keysArr, rowIds = Array.vector rowIdsArr, hasNan = false}
            end
          else
            let
              val cmp = #compare OrdHash.realTotal
              val arr = Array.array (m, 0)
              fun collect (r, k) =
                if r >= nr then ()
                else if RelCol.isNullAt (d, r) then collect (r + 1, k)
                else (Array.update (arr, k, r); collect (r + 1, k + 1))
              val () = collect (0, 0)
              val () = ArraySort.sort (fn (a, b) => cmp (RealVector.sub (v, a), RealVector.sub (v, b))) arr
              val keys = RealVector.tabulate (m, fn i => RealVector.sub (v, Array.sub (arr, i)))
            in
              {keys = keys, rowIds = Array.vector arr, hasNan = true}
            end
        end
    end

  fun buildSingleOrdIndex (m : mat_data, d : RelCol.col_data) : ord_index =
    let
      val nm = RelCol.dataName d
      val cache = !(#indexes m)
    in
      case List.find (fn (n, _) => n = nm) (#ordIdxs cache) of
        SOME (_, idx) => idx
      | NONE =>
          let
            val nr = #nrows m
            val idx =
              case #repr (RelColInternal.inspect d) of
                RelColInternal.RInt v => OrdInt (buildOrdInt (v, d, nr))
              | RelColInternal.RDate v => OrdDate (buildOrdInt (v, d, nr))
              | RelColInternal.RReal v => OrdReal (buildOrdReal (v, d, nr, #rejectNaN m))
              | _ =>
                  let
                    val nc = RelCol.nullCount d
                    val len = nr - nc
                    val arr = Array.array (len, 0)
                    fun collect (r, k) =
                      if r >= nr then ()
                      else if RelCol.isNullAt (d, r) then collect (r + 1, k)
                      else (Array.update (arr, k, r); collect (r + 1, k + 1))
                    val () = collect (0, 0)
                    val () =
                      if len > 1 then
                        ArraySort.sort (fn (a, b) => RelColInternal.cmpAt (d, a, b)) arr
                      else ()
                  in
                    OrdGeneric {colData = d, rowIds = Array.vector arr}
                  end
            val () =
              #indexes m := {
                hashIdxs = #hashIdxs cache,
                ordIdxs = (nm, idx) :: #ordIdxs cache
              }
          in
            idx
          end
    end

  fun lowerBoundInt (keys : int vector, target : int) : int =
    let
      fun search (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if Vector.sub (keys, mid) < target then search (mid + 1, hi)
            else search (lo, mid)
          end
    in
      search (0, Vector.length keys)
    end

  fun upperBoundInt (keys : int vector, target : int) : int =
    let
      fun search (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if Vector.sub (keys, mid) <= target then search (mid + 1, hi)
            else search (lo, mid)
          end
    in
      search (0, Vector.length keys)
    end

  fun rangeBoundsInt ({keys, rowIds}, loOpt : int option, hiOpt : int option,
                      {inclusiveLo : bool, inclusiveHi : bool}) : int * int * int vector =
    let
      val n = Vector.length keys
      val loIdx =
        case loOpt of
          NONE => 0
        | SOME lo => if inclusiveLo then lowerBoundInt (keys, lo) else upperBoundInt (keys, lo)
      val hiIdx =
        case hiOpt of
          NONE => n
        | SOME hi => if inclusiveHi then upperBoundInt (keys, hi) else lowerBoundInt (keys, hi)
    in
      (loIdx, hiIdx, rowIds)
    end

  fun rangeInt (c : int RelCol.col, loOpt : int option, hiOpt : int option,
                bounds : {inclusiveLo : bool, inclusiveHi : bool}) (r : t) : row list =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val ctx = #rowCtx m
    in
      case buildSingleOrdIndex (m, d) of
        OrdInt oi =>
          let
            val (loIdx, hiIdx, rowIds) = rangeBoundsInt (oi, loOpt, hiOpt, bounds)
            fun collect (i, acc) =
              if i < loIdx then acc
              else collect (i - 1, Row (ctx, Vector.sub (rowIds, i)) :: acc)
          in
            if loIdx >= hiIdx then []
            else collect (hiIdx - 1, [])
          end
      | _ => []
    end

  fun rangeSliceOf (c : 'k RelCol.col, loOpt : 'k option, hiOpt : 'k option,
                    {inclusiveLo : bool, inclusiveHi : bool}, m : mat_data) : int * int * int vector =
    let
      val d = findColDataInMatChecked (m, c)
      val () =
        (case loOpt of SOME v => checkProbeNan (c, v, #rejectNaN m) | NONE => ();
         case hiOpt of SOME v => checkProbeNan (c, v, #rejectNaN m) | NONE => ())
    in
      case buildSingleOrdIndex (m, d) of
        OrdInt oi =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               let
                 fun unwrapOpt NONE = NONE
                   | unwrapOpt (SOME v) =
                       case toLit v of RelColInternal.SLInt x => SOME x | _ => NONE
               in
                 rangeBoundsInt (oi, unwrapOpt loOpt, unwrapOpt hiOpt,
                                 {inclusiveLo = inclusiveLo, inclusiveHi = inclusiveHi})
               end
           | NONE => (0, 0, Vector.fromList []))
      | OrdDate oi =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               let
                 fun unwrapOpt NONE = NONE
                   | unwrapOpt (SOME v) =
                       case toLit v of RelColInternal.SLDate dt => SOME (CivilDate.toRataDie dt) | _ => NONE
               in
                 rangeBoundsInt (oi, unwrapOpt loOpt, unwrapOpt hiOpt,
                                 {inclusiveLo = inclusiveLo, inclusiveHi = inclusiveHi})
               end
           | NONE => (0, 0, Vector.fromList []))
      | OrdReal {keys, rowIds, hasNan} =>
          (case RelColInternal.toSqlLitFn c of
             SOME toLit =>
               let
                 fun unwrapOpt NONE = NONE
                   | unwrapOpt (SOME v) =
                       case toLit v of RelColInternal.SLReal x => SOME x | _ => NONE
                 val loR = unwrapOpt loOpt
                 val hiR = unwrapOpt hiOpt
                 val anyNan =
                   hasNan
                   orelse (case loR of SOME x => Real.isNan x | NONE => false)
                   orelse (case hiR of SOME x => Real.isNan x | NONE => false)
                 val cmp =
                   if anyNan then #compare OrdHash.realTotal
                   else (fn (x : real, y : real) => if x < y then LESS else if x > y then GREATER else EQUAL)
                 val n = RealVector.length keys
                 fun lb target =
                   let
                     fun search (lo, hi) =
                       if lo >= hi then lo
                       else
                         let val mid = lo + (hi - lo) div 2
                         in if cmp (RealVector.sub (keys, mid), target) = LESS then search (mid + 1, hi) else search (lo, mid) end
                   in search (0, n) end
                 fun ub target =
                   let
                     fun search (lo, hi) =
                       if lo >= hi then lo
                       else
                         let val mid = lo + (hi - lo) div 2
                         in if cmp (RealVector.sub (keys, mid), target) <> GREATER then search (mid + 1, hi) else search (lo, mid) end
                   in search (0, n) end
                 val loIdx = case loR of NONE => 0 | SOME x => if inclusiveLo then lb x else ub x
                 val hiIdx = case hiR of NONE => n | SOME x => if inclusiveHi then ub x else lb x
               in
                 (loIdx, hiIdx, rowIds)
               end
           | NONE => (0, 0, Vector.fromList []))
      | OrdGeneric {colData, rowIds} =>
          let
            val cmp = #compare (RelCol.ordHash c)
            val getV = RelCol.get c
            val n = Vector.length rowIds
            fun lb target =
              let
                fun search (lo, hi) =
                  if lo >= hi then lo
                  else
                    let val mid = lo + (hi - lo) div 2
                    in
                      if cmp (getV (colData, Vector.sub (rowIds, mid)), target) = LESS then
                        search (mid + 1, hi)
                      else search (lo, mid)
                    end
              in search (0, n) end
            fun ub target =
              let
                fun search (lo, hi) =
                  if lo >= hi then lo
                  else
                    let val mid = lo + (hi - lo) div 2
                    in
                      if cmp (getV (colData, Vector.sub (rowIds, mid)), target) <> GREATER then
                        search (mid + 1, hi)
                      else search (lo, mid)
                    end
              in search (0, n) end
            val loIdx = case loOpt of NONE => 0 | SOME x => if inclusiveLo then lb x else ub x
            val hiIdx = case hiOpt of NONE => n | SOME x => if inclusiveHi then ub x else lb x
          in
            (loIdx, hiIdx, rowIds)
          end
    end

  fun rangeRows (c : 'k RelCol.col, loOpt : 'k option, hiOpt : 'k option,
                 bounds : {inclusiveLo : bool, inclusiveHi : bool}) (r : t) : row list =
    let
      val m = ensureMat r
      val (loIdx, hiIdx, rowIds) = rangeSliceOf (c, loOpt, hiOpt, bounds, m)
      val ctx = #rowCtx m
      fun collect (i, acc) =
        if i < loIdx then acc
        else collect (i - 1, Row (ctx, Vector.sub (rowIds, i)) :: acc)
    in
      if loIdx >= hiIdx then []
      else collect (hiIdx - 1, [])
    end

  fun rangeLookup (c : 'k RelCol.col, loOpt : 'k option, hiOpt : 'k option,
                   bounds : {inclusiveLo : bool, inclusiveHi : bool}) (r : t) : t =
    let
      val m = ensureMat r
      val (loIdx, hiIdx, rowIds) = rangeSliceOf (c, loOpt, hiOpt, bounds, m)
      val idxVec =
        if loIdx >= hiIdx then Vector.fromList []
        else Vector.tabulate (hiIdx - loIdx, fn k => Vector.sub (rowIds, loIdx + k))
      val gathered = List.map (fn col => RelColInternal.gather (col, idxVec)) (#cols m)
    in
      fromMaterialized {
        cols = gathered,
        fds = #fds m,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m
      }
    end

  fun buildHashIndex (cols : RelCol.any_col list) (r : t) : t =
    let
      val m = ensureMat r
      val colDatas = List.map (fn c => findColDataAnyChecked (m, c)) cols
      val names = List.map RelCol.anyName cols
      val cache = !(#indexes m)
      val () =
        case List.find (fn (nms, _) => nms = names) (#hashIdxs cache) of
          SOME _ => ()
        | NONE =>
            if List.length colDatas = 1 then
              ignore (buildSingleHashIndex (m, hd colDatas))
            else
              let
                val () =
                  if #rejectNaN m then
                    List.app (fn d =>
                      if RelColInternal.hasNan d then
                        raise NaNKey ("NaN key in column '" ^ RelCol.dataName d ^ "' with rejectNaN=true")
                      else ()) colDatas
                  else ()
                val kv = Vector.fromList colDatas
                val nKeys = Vector.length kv
                val nr = #nrows m
                val tbl : int list IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
                fun hasNullRow idx =
                  let
                    fun loop k =
                      if k >= nKeys then false
                      else if RelCol.isNullAt (Vector.sub (kv, k), idx) then true
                      else loop (k + 1)
                  in loop 0 end
                fun build i =
                  if i < 0 then ()
                  else
                    (if hasNullRow i then ()
                     else
                       let
                         val h = rowHash (kv, i)
                         val prev = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                       in
                         IntTable.insert (tbl, h, i :: prev)
                       end;
                     build (i - 1))
                val () = build (nr - 1)
                val cache' = !(#indexes m)
              in
                #indexes m := {
                  hashIdxs = (names, HashMulti {cols = kv, tbl = tbl}) :: #hashIdxs cache',
                  ordIdxs = #ordIdxs cache'
                }
              end
    in
      Materialized m
    end

  fun buildOrderedIndex (c : 'k RelCol.col) (r : t) : t =
    let
      val m = ensureMat r
      val d = findColDataInMatChecked (m, c)
      val _ = buildSingleOrdIndex (m, d)
    in
      Materialized m
    end

  fun hasHashIndex (r : t, names : string list) : bool =
    case r of
      Lazy lr =>
        (case !(#cached lr) of
           NONE => false
         | SOME m => List.exists (fn (nms, _) => nms = names) (#hashIdxs (!(#indexes m))))
    | Materialized m =>
        List.exists (fn (nms, _) => nms = names) (#hashIdxs (!(#indexes m)))

  fun hasOrderedIndex (r : t, name : string) : bool =
    case r of
      Lazy lr =>
        (case !(#cached lr) of
           NONE => false
         | SOME m => List.exists (fn (nm, _) => nm = name) (#ordIdxs (!(#indexes m))))
    | Materialized m =>
        List.exists (fn (nm, _) => nm = name) (#ordIdxs (!(#indexes m)))

  (* ---- Tier-2 Ordered Relation, Fused Windowing & Unboxed `asofJoin` ---- *)

  fun orderedFromCols {cols, fds, rejectNaN} : ordered =
    let
      val (colVec, colMap, nr) = buildColMeta cols
    in
      Ordered {
        cols = cols,
        colVec = colVec,
        colMap = colMap,
        rowCtx = (colVec, colMap),
        nrows = nr,
        fds = fds,
        rejectNaN = rejectNaN
      }
    end

  fun orderBy (specs : RelExpr.sort_spec list) (r : t) : ordered =
    let
      val sch = schemaOfLazyOrMat r
      val () =
        List.app (fn sp =>
          let
            val info = RelExprInternal.sortInfo sp
            val k = lookupSchemaKind (sch, RelCol.anyName (#col info))
          in
            if k = RelCol.anyKind (#col info) then ()
            else raise RelCol.TypeMismatch ("orderBy: type mismatch on '" ^ RelCol.anyName (#col info) ^ "'")
          end) specs
      val optP = translateExn (fn () =>
        RelOptInternal.optimizeWith RelPlanInternal.defaultConfig (RelPlanInternal.Sort (specs, planOf r)))
      val res = translateExn (fn () => RelExec.exec optP)
    in
      orderedFromCols {
        cols = #cols res,
        fds = #fds res,
        rejectNaN = rejectNaN r
      }
    end

  fun toRel (Ordered ord : ordered) : t =
    fromMaterialized {
      cols = #cols ord,
      fds = #fds ord,
      rejectNaN = #rejectNaN ord,
      telemetry = RelPlanInternal.emptyTelemetry
    }

  fun orderedNrows (Ordered ord : ordered) : int = #nrows ord
  fun orderedNcols (Ordered ord : ordered) : int = Vector.length (#colVec ord)
  fun orderedColNames (Ordered ord : ordered) : string list = List.map RelCol.dataName (#cols ord)

  fun orderedGetCol (c : 'a RelCol.col) (Ordered ord : ordered) : 'a vector =
    let
      val idx = findColIdxInCtx (#rowCtx ord, RelCol.name c)
    in
      RelCol.toVector c (Vector.sub (#colVec ord, idx))
    end

  fun orderedGetColOpt (c : 'a RelCol.col) (Ordered ord : ordered) : 'a option vector =
    let
      val idx = findColIdxInCtx (#rowCtx ord, RelCol.name c)
    in
      RelCol.toOptVector c (Vector.sub (#colVec ord, idx))
    end

  fun orderedSlice (start : int, len : int) (Ordered ord : ordered) : ordered =
    let
      val nr = #nrows ord
    in
      if start < 0 orelse len < 0 orelse start > nr orelse len > nr - start then raise Subscript
      else
        orderedFromCols {
          cols = List.map (fn c => RelColInternal.slice (c, start, len)) (#cols ord),
          fds = #fds ord,
          rejectNaN = #rejectNaN ord
        }
    end

  fun orderedHead (n : int) (ord as Ordered r : ordered) : ordered =
    if n < 0 then raise ExecError ("orderedHead: negative count " ^ Int.toString n)
    else orderedSlice (0, Int.min (n, #nrows r)) ord

  fun orderedTail (n : int) (ord as Ordered r : ordered) : ordered =
    if n < 0 then raise ExecError ("orderedTail: negative count " ^ Int.toString n)
    else
      let val k = Int.min (n, #nrows r)
      in orderedSlice (#nrows r - k, k) ord end

  fun mergeWinColumns (baseCols : RelCol.col_data list, winCols : RelCol.col_data list) : RelCol.col_data list =
    let
      val tbl = StringTable.new (List.length winCols * 2 + 4)
      val () = List.app (fn wc => StringTable.insert (tbl, RelCol.dataName wc, wc)) winCols
      val replaced =
        List.map (fn bc =>
          case StringTable.find (tbl, RelCol.dataName bc) of
            SOME wc => wc
          | NONE => bc) baseCols
      val added =
        List.filter (fn wc =>
          not (List.exists (fn bc => RelCol.dataName bc = RelCol.dataName wc) baseCols)) winCols
    in
      replaced @ added
    end

  fun validateWinSpecs (specs : RelExpr.win_spec list, colMap : int StringTable.table,
                        colVec : RelCol.col_data vector) : unit =
    let
      val seenOut = StringTable.new (List.length specs * 2 + 4)
    in
      List.app (fn sp =>
        let
          val outNm = RelCol.anyName (RelExprInternal.winOutCol sp)
          val () =
            if StringTable.member (seenOut, outNm) then
              raise SchemaError ("window: duplicate output column '" ^ outNm ^ "'")
            else StringTable.insert (seenOut, outNm, ())
          val deps = FdSet.setToList (RelExprInternal.winDeps sp)
        in
          List.app (fn depNm =>
            if StringTable.member (colMap, depNm) then ()
            else raise ColumnNotFound ("window: dependency column '" ^ depNm ^ "' not found")) deps;
          let
            fun checkSrc src =
              let
                val idx = findColIdxInCtx ((colVec, colMap), RelCol.anyName src)
                val d = Vector.sub (colVec, idx)
              in
                if RelColInternal.anyMatchesData (src, d) then ()
                else raise RelCol.TypeMismatch ("window: type mismatch on '" ^ RelCol.anyName src ^ "'")
              end
          in
            case RelExprInternal.winKind sp of
              RelExprInternal.WinLag {src, ...} => checkSrc src
            | RelExprInternal.WinLead {src, ...} => checkSrc src
            | RelExprInternal.WinCumsum src => checkSrc src
            | RelExprInternal.WinCumsumInt src => checkSrc src
            | RelExprInternal.WinCumprod src => checkSrc src
            | RelExprInternal.WinCummin src => checkSrc src
            | RelExprInternal.WinCummax src => checkSrc src
            | RelExprInternal.WinRolling {src, ...} => checkSrc src
            | RelExprInternal.WinRollingRange {src, by, ...} => (checkSrc src; checkSrc by)
            | _ => ()
          end
        end) specs
    end

  fun window (partBy : RelCol.any_col list) (orderSpecs : RelExpr.sort_spec list)
             (specs : RelExpr.win_spec list) (r : t) : ordered =
    let
      val m = ensureMat r
      val nr = #nrows m
      val partData = List.map (fn c => findColDataAnyChecked (m, c)) partBy
      val orderSpecCols =
        List.map (fn sp =>
          let
            val info = RelExprInternal.sortInfo sp
            val d = findColDataAnyChecked (m, #col info)
          in
            (d, #dir info, #nulls info)
          end) orderSpecs
      val () = validateWinSpecs (specs, #colMap m, #colVec m)

      val (Ordered ord, partRanges) =
        if nr = 0 then
          (orderedFromCols {cols = #cols m, fds = #fds m, rejectNaN = #rejectNaN m},
           Vector.fromList [])
        else if List.null partData then
          let
            val sorted =
              if List.null orderSpecs then
                orderedFromCols {cols = #cols m, fds = #fds m, rejectNaN = #rejectNaN m}
              else
                orderBy orderSpecs (Materialized m)
          in
            (sorted, Vector.fromList [(0, nr)])
          end
        else
          let
            val (groups, reps) = groupRowIndices (partData, nr, false)
            val ng = Vector.length groups
            fun cmpPartRow (r1, r2) =
              let
                fun loop [] = EQUAL
                  | loop (d :: rest) =
                      case RelColInternal.cmpAt (d, r1, r2) of
                        EQUAL => loop rest
                      | ord => ord
              in
                loop partData
              end
            val groupOrder = Array.tabulate (ng, fn g => g)
            val () =
              if ng > 1 then
                ArraySort.sort (fn (g1, g2) => cmpPartRow (Vector.sub (reps, g1), Vector.sub (reps, g2))) groupOrder
              else ()
            fun cmpOrderRow (r1, r2) =
              let
                fun loop [] = EQUAL
                  | loop ((d, dir, nulls) :: rest) =
                      let
                        val n1 = RelCol.isNullAt (d, r1)
                        val n2 = RelCol.isNullAt (d, r2)
                        val c =
                          case (n1, n2) of
                            (true, true) => EQUAL
                          | (true, false) =>
                              (case nulls of RelExprInternal.NullsFirst => LESS | RelExprInternal.NullsLast => GREATER)
                          | (false, true) =>
                              (case nulls of RelExprInternal.NullsFirst => GREATER | RelExprInternal.NullsLast => LESS)
                          | (false, false) =>
                              let val v = RelColInternal.cmpAt (d, r1, r2)
                              in
                                case dir of
                                  RelExprInternal.Asc => v
                                | RelExprInternal.Desc => (case v of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                              end
                      in
                        case c of EQUAL => loop rest | _ => c
                      end
              in
                loop orderSpecCols
              end
            val permArr = Array.array (nr, 0)
            val offset = ref 0
            val ranges =
              Vector.tabulate (ng, fn k =>
                let
                  val g = Array.sub (groupOrder, k)
                  val gIdxs = Vector.sub (groups, g)
                  val glen = Vector.length gIdxs
                  val start = !offset
                  fun copy i =
                    if i >= glen then ()
                    else (Array.update (permArr, start + i, Vector.sub (gIdxs, i)); copy (i + 1))
                in
                  copy 0;
                  if glen > 1 andalso not (List.null orderSpecCols) then
                    ArraySort.sortSlice cmpOrderRow (permArr, start, glen)
                  else ();
                  offset := start + glen;
                  (start, glen)
                end)
            val permVec = Array.vector permArr
            val gathered = List.map (fn c => RelColInternal.gather (c, permVec)) (#cols m)
          in
            (orderedFromCols {cols = gathered, fds = #fds m, rejectNaN = #rejectNaN m}, ranges)
          end

      val orderColInfos =
        List.map (fn sp =>
          let val info = RelExprInternal.sortInfo sp
          in Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, RelCol.anyName (#col info))) end)
          orderSpecs
      val isPeer : int * int -> bool =
        case orderColInfos of
          [] => (fn _ => true)
        | _ =>
            let val ov = Vector.fromList orderColInfos
            in fn (i, j) => rowsEqual (ov, i, j) end
      fun lookupFn nm = Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, nm))
      val winCols =
        List.map (fn sp => RelExprInternal.evalWinPartitions sp lookupFn nr partRanges isPeer) specs
      val outCols = mergeWinColumns (#cols ord, winCols)
    in
      orderedFromCols {cols = outCols, fds = FdSet.empty, rejectNaN = #rejectNaN ord}
    end

  fun windowOrdered (partBy : RelCol.any_col list) (specs : RelExpr.win_spec list)
                    (Ordered ord : ordered) : ordered =
    let
      val () =
        List.app (fn c =>
          let
            val d = Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, RelCol.anyName c))
          in
            if RelColInternal.anyMatchesData (c, d) then ()
            else raise RelCol.TypeMismatch ("windowOrdered: type mismatch on '" ^ RelCol.anyName c ^ "'")
          end) partBy
      val () = validateWinSpecs (specs, #colMap ord, #colVec ord)
      val nr = #nrows ord
      val partData =
        List.map (fn c =>
          Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, RelCol.anyName c))) partBy
      val winOutNames =
        FdSet.setFromList (List.map (fn sp => RelCol.anyName (RelExprInternal.winOutCol sp)) specs)
      val existingNames = FdSet.setFromList (List.map RelCol.dataName (#cols ord))
      val overwritten = FdSet.setInter (winOutNames, existingNames)
      val outFds =
        if attrSetIsEmpty overwritten then #fds ord
        else
          FdSet.fromList
            (List.foldr (fn ({lhs, rhs}, acc) =>
               if not (attrSetIsEmpty (FdSet.setInter (lhs, overwritten))) then acc
               else
                 let val rhs' = FdSet.setDiff (rhs, overwritten)
                 in if attrSetIsEmpty rhs' then acc else {lhs = lhs, rhs = rhs'} :: acc end)
               [] (FdSet.toList (#fds ord)))
      fun isPeer (i, j) = i = j
    in
      if nr = 0 orelse List.null partData then
        let
          val partRanges = if nr = 0 then Vector.fromList [] else Vector.fromList [(0, nr)]
          fun lookupFn nm = Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, nm))
          val winCols =
            List.map (fn sp => RelExprInternal.evalWinPartitions sp lookupFn nr partRanges isPeer) specs
          val outCols = mergeWinColumns (#cols ord, winCols)
        in
          orderedFromCols {cols = outCols, fds = outFds, rejectNaN = #rejectNaN ord}
        end
      else
        let
          (* Check if partitions are already contiguous in ord *)
          val pv = Vector.fromList partData
          val (groups, _) = groupRowIndices (partData, nr, false)
          val ng = Vector.length groups
          val permArr = Array.array (nr, 0)
          val partRanges =
            let
              val offset = ref 0
            in
              Vector.tabulate (ng, fn g =>
                let
                  val gIdxs = Vector.sub (groups, g)
                  val glen = Vector.length gIdxs
                  val start = !offset
                  fun copy k =
                    if k >= glen then ()
                    else (Array.update (permArr, start + k, Vector.sub (gIdxs, k)); copy (k + 1))
                in
                  copy 0;
                  offset := start + glen;
                  (start, glen)
                end)
            end
          val perm = Array.vector permArr
          val isIdentity =
            let
              fun check i =
                if i >= nr then true
                else if Vector.sub (perm, i) = i then check (i + 1)
                else false
            in
              check 0
            end
          val _ = pv
        in
          if isIdentity then
            let
              fun lookupFn nm = Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, nm))
              val winCols =
                List.map (fn sp => RelExprInternal.evalWinPartitions sp lookupFn nr partRanges isPeer) specs
              val outCols = mergeWinColumns (#cols ord, winCols)
            in
              orderedFromCols {cols = outCols, fds = outFds, rejectNaN = #rejectNaN ord}
            end
          else
            let
              val invPermArr = Array.array (nr, 0)
              val () = Vector.appi (fn (k, origRow) => Array.update (invPermArr, origRow, k)) perm
              val invPerm = Array.vector invPermArr
              val allDeps =
                List.foldl (fn (sp, acc) => FdSet.setUnion (RelExprInternal.winDeps sp, acc))
                  FdSet.setEmpty specs
              val permColTbl = StringTable.new (List.length (FdSet.setToList allDeps) * 2 + 4)
              val () =
                List.app (fn nm =>
                  let val d = Vector.sub (#colVec ord, findColIdxInCtx (#rowCtx ord, nm))
                  in StringTable.insert (permColTbl, nm, RelColInternal.gather (d, perm)) end)
                  (FdSet.setToList allDeps)
              fun lookupPerm nm =
                case StringTable.find (permColTbl, nm) of
                  SOME d => d
                | NONE => raise ColumnNotFound ("windowOrdered: column '" ^ nm ^ "' not found")
              val winColsPerm =
                List.map (fn sp => RelExprInternal.evalWinPartitions sp lookupPerm nr partRanges isPeer) specs
              val winCols =
                List.map (fn wc => RelColInternal.gather (wc, invPerm)) winColsPerm
              val outCols = mergeWinColumns (#cols ord, winCols)
            in
              orderedFromCols {cols = outCols, fds = outFds, rejectNaN = #rejectNaN ord}
            end
        end
    end

  (* ---- Unboxed Binary-Search `asofJoin` (`B9 < 450 ms` at 100k x 200k) ---- *)

  fun asofJoin {by : RelCol.any_col list, on : 'k RelCol.col,
                direction : 'k RelExpr.asof_dir}
               (Ordered leftOrd : ordered, Ordered rightOrd : ordered) : ordered =
    let
      val lN = #nrows leftOrd
      val rN = #nrows rightOrd
      val onName = RelCol.name on

      fun findOrdCol (ordCtx, nm) = Vector.sub (#1 ordCtx, findColIdxInCtx (ordCtx, nm))
      fun checkAnyCol (ordCtx, c) =
        let val d = findOrdCol (ordCtx, RelCol.anyName c)
        in
          if RelColInternal.anyMatchesData (c, d) then d
          else raise RelCol.TypeMismatch ("asofJoin: type mismatch on '" ^ RelCol.anyName c ^ "'")
        end
      fun checkTypedCol (ordCtx, c) =
        let val d = findOrdCol (ordCtx, RelCol.name c)
        in
          if RelCol.prismId c = RelColInternal.dataPrismId d then d
          else raise RelCol.TypeMismatch ("asofJoin: type mismatch on '" ^ RelCol.name c ^ "'")
        end

      val lByCols = List.map (fn c => checkAnyCol (#rowCtx leftOrd, c)) by
      val rByCols = List.map (fn c => checkAnyCol (#rowCtx rightOrd, c)) by
      val lOnCol = checkTypedCol (#rowCtx leftOrd, on)
      val rOnCol = checkTypedCol (#rowCtx rightOrd, on)

      val rejectNaNFlag = #rejectNaN leftOrd orelse #rejectNaN rightOrd
      val () =
        if rejectNaNFlag then
          List.app (fn d =>
            if RelColInternal.hasNan d then
              raise NaNKey ("asofJoin: NaN key in column '" ^ RelCol.dataName d ^ "' with rejectNaN=true")
            else ()) (lOnCol :: rOnCol :: (lByCols @ rByCols))
        else ()

      val droppedRightNames = onName :: List.map RelCol.anyName by
      val rKeptCols =
        List.filter (fn rc =>
          not (List.exists (fn d => d = RelCol.dataName rc) droppedRightNames)) (#cols rightOrd)
      val () =
        List.app (fn rc =>
          let val rn = RelCol.dataName rc
          in
            if List.exists (fn lc => RelCol.dataName lc = rn) (#cols leftOrd) then
              raise SchemaError ("asofJoin: duplicate non-key column '" ^ rn ^ "'")
            else ()
          end) rKeptCols

      val {kind = dirKind, tolerance = tolOpt} = RelExprInternal.asofInfo direction

      val matchArr = Array.array (lN, ~1)

      (* Build grouped right slices: map each left row to right bucket, or run flat when by = [] *)
      val () =
        if lN = 0 orelse rN = 0 then ()
        else if List.null by then
          (* Fast path: by = [], binary search directly over rightOrd's unboxed `on` column! *)
          let
            val lHasNull = RelCol.nullCount lOnCol > 0
            val rHasNull = RelCol.nullCount rOnCol > 0
            (* If rOnCol has nulls, build compact non-null right index/key slice *)
            fun runGeneric () =
              let
                val getL = RelCol.get on
                val getR = RelCol.get on
                val cmpK = #compare (RelCol.ordHash on)
                val rValidIdxs =
                  if not rHasNull then Vector.tabulate (rN, fn i => i)
                  else
                    let
                      val dyn = DynArray.new (rN, 0)
                      fun loop i =
                        if i >= rN then ()
                        else (if not (RelCol.isNullAt (rOnCol, i)) then DynArray.push (dyn, i) else (); loop (i + 1))
                      val () = loop 0
                    in DynArray.toVector dyn end
                val m = Vector.length rValidIdxs
                fun keyAt pos = getR (rOnCol, Vector.sub (rValidIdxs, pos))
                fun ub key =
                  let
                    fun bs (lo, hi) =
                      if lo >= hi then lo
                      else
                        let val mid = lo + (hi - lo) div 2
                        in if cmpK (keyAt mid, key) <> GREATER then bs (mid + 1, hi) else bs (lo, mid) end
                  in bs (0, m) end
                fun lb key =
                  let
                    fun bs (lo, hi) =
                      if lo >= hi then lo
                      else
                        let val mid = lo + (hi - lo) div 2
                        in if cmpK (keyAt mid, key) = LESS then bs (mid + 1, hi) else bs (lo, mid) end
                  in bs (0, m) end
                fun findPos lKey =
                  case dirKind of
                    RelExprInternal.AsofBackward =>
                      let val p = ub lKey - 1
                      in if p >= 0 then p else ~1 end
                  | RelExprInternal.AsofForward =>
                      let val p = lb lKey
                      in if p < m then p else ~1 end
                  | RelExprInternal.AsofNearest dist =>
                      let
                        val p1 = lb lKey
                        val p0 = p1 - 1
                      in
                        if p0 < 0 andalso p1 >= m then ~1
                        else if p0 < 0 then p1
                        else if p1 >= m then p0
                        else if dist (lKey, keyAt p0) <= dist (lKey, keyAt p1) then p0
                        else p1
                      end
                fun loop l =
                  if l >= lN then ()
                  else
                    (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                     else
                       let
                         val lk = getL (lOnCol, l)
                         val pos = findPos lk
                       in
                         if pos < 0 then ()
                         else
                           let
                             val rIdx = Vector.sub (rValidIdxs, pos)
                             val ok =
                               case tolOpt of
                                 NONE => true
                               | SOME tolFn => tolFn (lk, getR (rOnCol, rIdx))
                           in
                             if ok then Array.update (matchArr, l, rIdx) else ()
                           end
                       end;
                     loop (l + 1))
              in
                if m = 0 then () else loop 0
              end
          in
            case (#repr (RelColInternal.inspect lOnCol), #repr (RelColInternal.inspect rOnCol), rHasNull) of
              (RelColInternal.RInt lv, RelColInternal.RInt rv, false) =>
                (case (tolOpt, dirKind) of
                   (NONE, _) =>
                     let
                       fun ub (k : int) =
                         let
                           fun bs (lo, hi) =
                             if lo >= hi then lo
                             else let val mid = lo + (hi - lo) div 2
                                  in if Vector.sub (rv, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                         in bs (0, rN) end
                       fun lb (k : int) =
                         let
                           fun bs (lo, hi) =
                             if lo >= hi then lo
                             else let val mid = lo + (hi - lo) div 2
                                  in if Vector.sub (rv, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                         in bs (0, rN) end
                       val getL = RelCol.get on
                       val getR = RelCol.get on
                       fun loop l =
                         if l >= lN then ()
                         else
                           (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                            else
                              let
                                val k = Vector.sub (lv, l)
                                val rIdx =
                                  case dirKind of
                                    RelExprInternal.AsofBackward => ub k - 1
                                  | RelExprInternal.AsofForward => let val p = lb k in if p < rN then p else ~1 end
                                  | RelExprInternal.AsofNearest dist =>
                                      let
                                        val p1 = lb k
                                        val p0 = p1 - 1
                                      in
                                        if p0 < 0 andalso p1 >= rN then ~1
                                        else if p0 < 0 then p1
                                        else if p1 >= rN then p0
                                        else
                                          let val lk = getL (lOnCol, l)
                                          in if dist (lk, getR (rOnCol, p0)) <= dist (lk, getR (rOnCol, p1)) then p0 else p1 end
                                      end
                              in
                                if rIdx >= 0 then Array.update (matchArr, l, rIdx) else ()
                              end;
                            loop (l + 1))
                     in
                       loop 0
                     end
                 | (SOME tolFn, _) =>
                     let
                       val getL = RelCol.get on
                       val getR = RelCol.get on
                       fun ub (k : int) =
                         let
                           fun bs (lo, hi) =
                             if lo >= hi then lo
                             else let val mid = lo + (hi - lo) div 2
                                  in if Vector.sub (rv, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                         in bs (0, rN) end
                       fun lb (k : int) =
                         let
                           fun bs (lo, hi) =
                             if lo >= hi then lo
                             else let val mid = lo + (hi - lo) div 2
                                  in if Vector.sub (rv, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                         in bs (0, rN) end
                       fun loop l =
                         if l >= lN then ()
                         else
                           (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                            else
                              let
                                val k = Vector.sub (lv, l)
                                val lk = getL (lOnCol, l)
                                val rIdx =
                                  case dirKind of
                                    RelExprInternal.AsofBackward => ub k - 1
                                  | RelExprInternal.AsofForward => let val p = lb k in if p < rN then p else ~1 end
                                  | RelExprInternal.AsofNearest dist =>
                                      let
                                        val p1 = lb k
                                        val p0 = p1 - 1
                                      in
                                        if p0 < 0 andalso p1 >= rN then ~1
                                        else if p0 < 0 then p1
                                        else if p1 >= rN then p0
                                        else if dist (lk, getR (rOnCol, p0)) <= dist (lk, getR (rOnCol, p1)) then p0 else p1
                                      end
                              in
                                if rIdx >= 0 andalso tolFn (lk, getR (rOnCol, rIdx)) then
                                  Array.update (matchArr, l, rIdx)
                                else ()
                              end;
                            loop (l + 1))
                     in
                       loop 0
                     end)
            | (RelColInternal.RDate lv, RelColInternal.RDate rv, false) =>
                let
                  val getL = RelCol.get on
                  val getR = RelCol.get on
                  fun ub (k : int) =
                    let
                      fun bs (lo, hi) =
                        if lo >= hi then lo
                        else let val mid = lo + (hi - lo) div 2
                             in if Vector.sub (rv, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                    in bs (0, rN) end
                  fun lb (k : int) =
                    let
                      fun bs (lo, hi) =
                        if lo >= hi then lo
                        else let val mid = lo + (hi - lo) div 2
                             in if Vector.sub (rv, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                    in bs (0, rN) end
                  fun loop l =
                    if l >= lN then ()
                    else
                      (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                       else
                         let
                           val k = Vector.sub (lv, l)
                           val rIdx =
                             case dirKind of
                               RelExprInternal.AsofBackward => ub k - 1
                             | RelExprInternal.AsofForward => let val p = lb k in if p < rN then p else ~1 end
                             | RelExprInternal.AsofNearest dist =>
                                 let
                                   val p1 = lb k
                                   val p0 = p1 - 1
                                   val lk = getL (lOnCol, l)
                                 in
                                   if p0 < 0 andalso p1 >= rN then ~1
                                   else if p0 < 0 then p1
                                   else if p1 >= rN then p0
                                   else if dist (lk, getR (rOnCol, p0)) <= dist (lk, getR (rOnCol, p1)) then p0 else p1
                                 end
                         in
                           if rIdx >= 0 then
                             case tolOpt of
                               NONE => Array.update (matchArr, l, rIdx)
                             | SOME tolFn =>
                                 if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                   Array.update (matchArr, l, rIdx)
                                 else ()
                           else ()
                         end;
                       loop (l + 1))
                in
                  loop 0
                end
            | (RelColInternal.RReal lv, RelColInternal.RReal rv, false) =>
                let
                  val hasNanAny = RelColInternal.hasNan lOnCol orelse RelColInternal.hasNan rOnCol
                in
                  if hasNanAny then runGeneric ()
                  else
                    let
                      val getL = RelCol.get on
                      val getR = RelCol.get on
                      fun ub (k : real) =
                        let
                          fun bs (lo, hi) =
                            if lo >= hi then lo
                            else let val mid = lo + (hi - lo) div 2
                                 in if RealVector.sub (rv, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                        in bs (0, rN) end
                      fun lb (k : real) =
                        let
                          fun bs (lo, hi) =
                            if lo >= hi then lo
                            else let val mid = lo + (hi - lo) div 2
                                 in if RealVector.sub (rv, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                        in bs (0, rN) end
                      fun loop l =
                        if l >= lN then ()
                        else
                          (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                           else
                             let
                               val k = RealVector.sub (lv, l)
                               val rIdx =
                                 case dirKind of
                                   RelExprInternal.AsofBackward => ub k - 1
                                 | RelExprInternal.AsofForward => let val p = lb k in if p < rN then p else ~1 end
                                 | RelExprInternal.AsofNearest dist =>
                                     let
                                       val p1 = lb k
                                       val p0 = p1 - 1
                                       val lk = getL (lOnCol, l)
                                     in
                                       if p0 < 0 andalso p1 >= rN then ~1
                                       else if p0 < 0 then p1
                                       else if p1 >= rN then p0
                                       else if dist (lk, getR (rOnCol, p0)) <= dist (lk, getR (rOnCol, p1)) then p0 else p1
                                     end
                             in
                               if rIdx >= 0 then
                                 case tolOpt of
                                   NONE => Array.update (matchArr, l, rIdx)
                                 | SOME tolFn =>
                                     if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                       Array.update (matchArr, l, rIdx)
                                     else ()
                               else ()
                             end;
                           loop (l + 1))
                    in
                      loop 0
                    end
                end
            | (RelColInternal.RInt64 lv, RelColInternal.RInt64 rv, false) =>
                let
                  val getL = RelCol.get on
                  val getR = RelCol.get on
                  fun ub (k : Int64.int) =
                    let
                      fun bs (lo, hi) =
                        if lo >= hi then lo
                        else let val mid = lo + (hi - lo) div 2
                             in if Int64.<= (Int64Vector.sub (rv, mid), k) then bs (mid + 1, hi) else bs (lo, mid) end
                    in bs (0, rN) end
                  fun lb (k : Int64.int) =
                    let
                      fun bs (lo, hi) =
                        if lo >= hi then lo
                        else let val mid = lo + (hi - lo) div 2
                             in if Int64.< (Int64Vector.sub (rv, mid), k) then bs (mid + 1, hi) else bs (lo, mid) end
                    in bs (0, rN) end
                  fun loop l =
                    if l >= lN then ()
                    else
                      (if lHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                       else
                         let
                           val k = Int64Vector.sub (lv, l)
                           val rIdx =
                             case dirKind of
                               RelExprInternal.AsofBackward => ub k - 1
                             | RelExprInternal.AsofForward => let val p = lb k in if p < rN then p else ~1 end
                             | RelExprInternal.AsofNearest dist =>
                                 let
                                   val p1 = lb k
                                   val p0 = p1 - 1
                                   val lk = getL (lOnCol, l)
                                 in
                                   if p0 < 0 andalso p1 >= rN then ~1
                                   else if p0 < 0 then p1
                                   else if p1 >= rN then p0
                                   else if dist (lk, getR (rOnCol, p0)) <= dist (lk, getR (rOnCol, p1)) then p0 else p1
                                 end
                         in
                           if rIdx >= 0 then
                             case tolOpt of
                               NONE => Array.update (matchArr, l, rIdx)
                             | SOME tolFn =>
                                 if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                   Array.update (matchArr, l, rIdx)
                                 else ()
                           else ()
                         end;
                       loop (l + 1))
                in
                  loop 0
                end
            | _ => runGeneric ()
          end
        else
          (* Grouped by `by`: partition right rows into CSR contiguous spans `(start, endIdx)` *)
          let
            val rOnHasNull = RelCol.nullCount rOnCol > 0
            val lOnHasNull = RelCol.nullCount lOnCol > 0
            val lByVec = Vector.fromList lByCols
            val rByVec = Vector.fromList rByCols
            val nBy = Vector.length lByVec
            fun hasNullIn (kv, idx) =
              let
                fun loop k =
                  if k >= nBy then false
                  else if RelCol.isNullAt (Vector.sub (kv, k), idx) then true
                  else loop (k + 1)
              in loop 0 end
            fun byEqualCross (l, r) =
              let
                fun loop k =
                  if k >= nBy then true
                  else if RelColInternal.equalAt2v (Vector.sub (lByVec, k), l, Vector.sub (rByVec, k), r) then
                    loop (k + 1)
                  else false
              in loop 0 end

            (* Build group id per valid right row, and flatten each group's right row indices *)
            val groupLists = DynArray.new (Int.min (rN, 64), [] : int list)
            val findGroupForLeft : int -> int option =
              if nBy = 1 then
                let
                  val lb = hd lByCols
                  val rb = hd rByCols
                  val lBHasNull = RelCol.nullCount lb > 0
                  val rBHasNull = RelCol.nullCount rb > 0
                in
                  case (#repr (RelColInternal.inspect lb), #repr (RelColInternal.inspect rb)) of
                    (RelColInternal.RInt lbv, RelColInternal.RInt rbv) =>
                      let
                        val tbl : int IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                        fun build r =
                          if r >= rN then ()
                          else
                            (if (rOnHasNull andalso RelCol.isNullAt (rOnCol, r))
                                orelse (rBHasNull andalso RelCol.isNullAt (rb, r)) then ()
                             else
                               let val k = Vector.sub (rbv, r)
                               in
                                 case IntTable.find (tbl, k) of
                                   SOME gid => DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                                 | NONE =>
                                     let val gid = DynArray.length groupLists
                                     in IntTable.insert (tbl, k, gid); DynArray.push (groupLists, [r]) end
                               end;
                             build (r + 1))
                        val () = build 0
                      in
                        fn l =>
                          if lBHasNull andalso RelCol.isNullAt (lb, l) then NONE
                          else IntTable.find (tbl, Vector.sub (lbv, l))
                      end
                  | (RelColInternal.RStrDict {dict = ld, codes = lc},
                     RelColInternal.RStrDict {dict = rd, codes = rc}) =>
                      let
                        val tbl : int StringTable.table = StringTable.new (Vector.length rd * 2 + 8)
                        val rCodeToGid = Array.array (Vector.length rd, ~1)
                        fun build r =
                          if r >= rN then ()
                          else
                            (if (rOnHasNull andalso RelCol.isNullAt (rOnCol, r))
                                orelse (rBHasNull andalso RelCol.isNullAt (rb, r)) then ()
                             else
                               let
                                 val code = Vector.sub (rc, r)
                                 val gid = Array.sub (rCodeToGid, code)
                               in
                                 if gid >= 0 then
                                   DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                                 else
                                   let
                                     val newGid = DynArray.length groupLists
                                     val s = Vector.sub (rd, code)
                                   in
                                     Array.update (rCodeToGid, code, newGid);
                                     StringTable.insert (tbl, s, newGid);
                                     DynArray.push (groupLists, [r])
                                   end
                               end;
                             build (r + 1))
                        val () = build 0
                        val lCodeToGid =
                          Vector.tabulate (Vector.length ld, fn c =>
                            case StringTable.find (tbl, Vector.sub (ld, c)) of SOME g => g | NONE => ~1)
                      in
                        fn l =>
                          if lBHasNull andalso RelCol.isNullAt (lb, l) then NONE
                          else
                            let val gid = Vector.sub (lCodeToGid, Vector.sub (lc, l))
                            in if gid >= 0 then SOME gid else NONE end
                      end
                  | _ =>
                      let
                        val tbl : (int * int) list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                        fun build r =
                          if r >= rN then ()
                          else
                            (if (rOnHasNull andalso RelCol.isNullAt (rOnCol, r))
                                orelse hasNullIn (rByVec, r) then ()
                             else
                               let
                                 val h = rowHash (rByVec, r)
                                 val b = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                               in
                                 case List.find (fn (r0, _) => rowsEqual (rByVec, r0, r)) b of
                                   SOME (_, gid) => DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                                 | NONE =>
                                     let val gid = DynArray.length groupLists
                                     in IntTable.insert (tbl, h, (r, gid) :: b); DynArray.push (groupLists, [r]) end
                               end;
                             build (r + 1))
                        val () = build 0
                      in
                        fn l =>
                          if hasNullIn (lByVec, l) then NONE
                          else
                            let val h = rowHash (lByVec, l)
                            in
                              case IntTable.find (tbl, h) of
                                NONE => NONE
                              | SOME b =>
                                  (case List.find (fn (r0, _) => byEqualCross (l, r0)) b of
                                     SOME (_, gid) => SOME gid
                                   | NONE => NONE)
                            end
                      end
                end
              else
                let
                  val tbl : (int * int) list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  fun build r =
                    if r >= rN then ()
                    else
                      (if (rOnHasNull andalso RelCol.isNullAt (rOnCol, r))
                          orelse hasNullIn (rByVec, r) then ()
                       else
                         let
                           val h = rowHash (rByVec, r)
                           val b = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                         in
                           case List.find (fn (r0, _) => rowsEqual (rByVec, r0, r)) b of
                             SOME (_, gid) => DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                           | NONE =>
                               let val gid = DynArray.length groupLists
                               in IntTable.insert (tbl, h, (r, gid) :: b); DynArray.push (groupLists, [r]) end
                         end;
                       build (r + 1))
                  val () = build 0
                in
                  fn l =>
                    if hasNullIn (lByVec, l) then NONE
                    else
                      let val h = rowHash (lByVec, l)
                      in
                        case IntTable.find (tbl, h) of
                          NONE => NONE
                        | SOME b =>
                            (case List.find (fn (r0, _) => byEqualCross (l, r0)) b of
                               SOME (_, gid) => SOME gid
                             | NONE => NONE)
                      end
                end

            val ng = DynArray.length groupLists
            val groupSpans = Array.array (ng, (0, 0))
            val totalValidR =
              let
                fun sumLen (g, acc) =
                  if g >= ng then acc
                  else sumLen (g + 1, acc + List.length (DynArray.sub (groupLists, g)))
              in sumLen (0, 0) end
            val flatRIdxsArr = Array.array (totalValidR, 0)
            val () =
              let
                val cursor = ref 0
                fun fillGroup g =
                  if g >= ng then ()
                  else
                    let
                      val rs = List.rev (DynArray.sub (groupLists, g))
                      val start = !cursor
                      fun put [] = ()
                        | put (r :: rest) =
                            (Array.update (flatRIdxsArr, !cursor, r);
                             cursor := !cursor + 1;
                             put rest)
                    in
                      put rs;
                      Array.update (groupSpans, g, (start, !cursor));
                      fillGroup (g + 1)
                    end
              in
                fillGroup 0
              end
            val flatRIdxs = Array.vector flatRIdxsArr
          in
            if totalValidR = 0 then ()
            else
              case (#repr (RelColInternal.inspect lOnCol), #repr (RelColInternal.inspect rOnCol)) of
                (RelColInternal.RInt lv, RelColInternal.RInt rv) =>
                  let
                    val flatKeys = Vector.tabulate (totalValidR, fn i => Vector.sub (rv, Vector.sub (flatRIdxs, i)))
                    val getL = RelCol.get on
                    val getR = RelCol.get on
                    fun ub (lo0, hi0, k : int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Vector.sub (flatKeys, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun lb (lo0, hi0, k : int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Vector.sub (flatKeys, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun loop l =
                      if l >= lN then ()
                      else
                        (if lOnHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                         else
                           case findGroupForLeft l of
                             NONE => ()
                           | SOME gid =>
                               let
                                 val (gLo, gHi) = Array.sub (groupSpans, gid)
                                 val k = Vector.sub (lv, l)
                                 val pos =
                                   case dirKind of
                                     RelExprInternal.AsofBackward =>
                                       let val p = ub (gLo, gHi, k) - 1
                                       in if p >= gLo then p else ~1 end
                                   | RelExprInternal.AsofForward =>
                                       let val p = lb (gLo, gHi, k)
                                       in if p < gHi then p else ~1 end
                                   | RelExprInternal.AsofNearest dist =>
                                       let
                                         val p1 = lb (gLo, gHi, k)
                                         val p0 = p1 - 1
                                         val lk = getL (lOnCol, l)
                                       in
                                         if p0 < gLo andalso p1 >= gHi then ~1
                                         else if p0 < gLo then p1
                                         else if p1 >= gHi then p0
                                         else
                                           let
                                             val r0 = Vector.sub (flatRIdxs, p0)
                                             val r1 = Vector.sub (flatRIdxs, p1)
                                           in
                                             if dist (lk, getR (rOnCol, r0)) <= dist (lk, getR (rOnCol, r1)) then p0 else p1
                                           end
                                       end
                               in
                                 if pos >= 0 then
                                   let val rIdx = Vector.sub (flatRIdxs, pos)
                                   in
                                     case tolOpt of
                                       NONE => Array.update (matchArr, l, rIdx)
                                     | SOME tolFn =>
                                         if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                           Array.update (matchArr, l, rIdx)
                                         else ()
                                   end
                                 else ()
                               end;
                         loop (l + 1))
                  in
                    loop 0
                  end
              | (RelColInternal.RDate lv, RelColInternal.RDate rv) =>
                  let
                    val flatKeys = Vector.tabulate (totalValidR, fn i => Vector.sub (rv, Vector.sub (flatRIdxs, i)))
                    val getL = RelCol.get on
                    val getR = RelCol.get on
                    fun ub (lo0, hi0, k : int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Vector.sub (flatKeys, mid) <= k then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun lb (lo0, hi0, k : int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Vector.sub (flatKeys, mid) < k then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun loop l =
                      if l >= lN then ()
                      else
                        (if lOnHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                         else
                           case findGroupForLeft l of
                             NONE => ()
                           | SOME gid =>
                               let
                                 val (gLo, gHi) = Array.sub (groupSpans, gid)
                                 val k = Vector.sub (lv, l)
                                 val pos =
                                   case dirKind of
                                     RelExprInternal.AsofBackward =>
                                       let val p = ub (gLo, gHi, k) - 1
                                       in if p >= gLo then p else ~1 end
                                   | RelExprInternal.AsofForward =>
                                       let val p = lb (gLo, gHi, k)
                                       in if p < gHi then p else ~1 end
                                   | RelExprInternal.AsofNearest dist =>
                                       let
                                         val p1 = lb (gLo, gHi, k)
                                         val p0 = p1 - 1
                                         val lk = getL (lOnCol, l)
                                       in
                                         if p0 < gLo andalso p1 >= gHi then ~1
                                         else if p0 < gLo then p1
                                         else if p1 >= gHi then p0
                                         else
                                           let
                                             val r0 = Vector.sub (flatRIdxs, p0)
                                             val r1 = Vector.sub (flatRIdxs, p1)
                                           in
                                             if dist (lk, getR (rOnCol, r0)) <= dist (lk, getR (rOnCol, r1)) then p0 else p1
                                           end
                                       end
                               in
                                 if pos >= 0 then
                                   let val rIdx = Vector.sub (flatRIdxs, pos)
                                   in
                                     case tolOpt of
                                       NONE => Array.update (matchArr, l, rIdx)
                                     | SOME tolFn =>
                                         if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                           Array.update (matchArr, l, rIdx)
                                         else ()
                                   end
                                 else ()
                               end;
                         loop (l + 1))
                  in
                    loop 0
                  end
              | (RelColInternal.RReal lv, RelColInternal.RReal rv) =>
                  let
                    val hasNanAny = RelColInternal.hasNan lOnCol orelse RelColInternal.hasNan rOnCol
                    val flatKeys = RealVector.tabulate (totalValidR, fn i => RealVector.sub (rv, Vector.sub (flatRIdxs, i)))
                    val getL = RelCol.get on
                    val getR = RelCol.get on
                    val cmpR =
                      if hasNanAny then #compare OrdHash.realTotal
                      else (fn (x : real, y : real) => if x < y then LESS else if x > y then GREATER else EQUAL)
                    fun ub (lo0, hi0, k : real) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if cmpR (RealVector.sub (flatKeys, mid), k) <> GREATER then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun lb (lo0, hi0, k : real) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if cmpR (RealVector.sub (flatKeys, mid), k) = LESS then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun loop l =
                      if l >= lN then ()
                      else
                        (if lOnHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                         else
                           case findGroupForLeft l of
                             NONE => ()
                           | SOME gid =>
                               let
                                 val (gLo, gHi) = Array.sub (groupSpans, gid)
                                 val k = RealVector.sub (lv, l)
                                 val pos =
                                   case dirKind of
                                     RelExprInternal.AsofBackward =>
                                       let val p = ub (gLo, gHi, k) - 1
                                       in if p >= gLo then p else ~1 end
                                   | RelExprInternal.AsofForward =>
                                       let val p = lb (gLo, gHi, k)
                                       in if p < gHi then p else ~1 end
                                   | RelExprInternal.AsofNearest dist =>
                                       let
                                         val p1 = lb (gLo, gHi, k)
                                         val p0 = p1 - 1
                                         val lk = getL (lOnCol, l)
                                       in
                                         if p0 < gLo andalso p1 >= gHi then ~1
                                         else if p0 < gLo then p1
                                         else if p1 >= gHi then p0
                                         else
                                           let
                                             val r0 = Vector.sub (flatRIdxs, p0)
                                             val r1 = Vector.sub (flatRIdxs, p1)
                                           in
                                             if dist (lk, getR (rOnCol, r0)) <= dist (lk, getR (rOnCol, r1)) then p0 else p1
                                           end
                                       end
                               in
                                 if pos >= 0 then
                                   let val rIdx = Vector.sub (flatRIdxs, pos)
                                   in
                                     case tolOpt of
                                       NONE => Array.update (matchArr, l, rIdx)
                                     | SOME tolFn =>
                                         if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                           Array.update (matchArr, l, rIdx)
                                         else ()
                                   end
                                 else ()
                               end;
                         loop (l + 1))
                  in
                    loop 0
                  end
              | (RelColInternal.RInt64 lv, RelColInternal.RInt64 rv) =>
                  let
                    val flatKeys = Int64Vector.tabulate (totalValidR, fn i => Int64Vector.sub (rv, Vector.sub (flatRIdxs, i)))
                    val getL = RelCol.get on
                    val getR = RelCol.get on
                    fun ub (lo0, hi0, k : Int64.int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Int64.<= (Int64Vector.sub (flatKeys, mid), k) then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun lb (lo0, hi0, k : Int64.int) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if Int64.< (Int64Vector.sub (flatKeys, mid), k) then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun loop l =
                      if l >= lN then ()
                      else
                        (if lOnHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                         else
                           case findGroupForLeft l of
                             NONE => ()
                           | SOME gid =>
                               let
                                 val (gLo, gHi) = Array.sub (groupSpans, gid)
                                 val k = Int64Vector.sub (lv, l)
                                 val pos =
                                   case dirKind of
                                     RelExprInternal.AsofBackward =>
                                       let val p = ub (gLo, gHi, k) - 1
                                       in if p >= gLo then p else ~1 end
                                   | RelExprInternal.AsofForward =>
                                       let val p = lb (gLo, gHi, k)
                                       in if p < gHi then p else ~1 end
                                   | RelExprInternal.AsofNearest dist =>
                                       let
                                         val p1 = lb (gLo, gHi, k)
                                         val p0 = p1 - 1
                                         val lk = getL (lOnCol, l)
                                       in
                                         if p0 < gLo andalso p1 >= gHi then ~1
                                         else if p0 < gLo then p1
                                         else if p1 >= gHi then p0
                                         else
                                           let
                                             val r0 = Vector.sub (flatRIdxs, p0)
                                             val r1 = Vector.sub (flatRIdxs, p1)
                                           in
                                             if dist (lk, getR (rOnCol, r0)) <= dist (lk, getR (rOnCol, r1)) then p0 else p1
                                           end
                                       end
                               in
                                 if pos >= 0 then
                                   let val rIdx = Vector.sub (flatRIdxs, pos)
                                   in
                                     case tolOpt of
                                       NONE => Array.update (matchArr, l, rIdx)
                                     | SOME tolFn =>
                                         if tolFn (getL (lOnCol, l), getR (rOnCol, rIdx)) then
                                           Array.update (matchArr, l, rIdx)
                                         else ()
                                   end
                                 else ()
                               end;
                         loop (l + 1))
                  in
                    loop 0
                  end
              | _ =>
                  let
                    val getL = RelCol.get on
                    val getR = RelCol.get on
                    val cmpK = #compare (RelCol.ordHash on)
                    fun keyAt pos = getR (rOnCol, Vector.sub (flatRIdxs, pos))
                    fun ub (lo0, hi0, k) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if cmpK (keyAt mid, k) <> GREATER then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun lb (lo0, hi0, k) =
                      let
                        fun bs (lo, hi) =
                          if lo >= hi then lo
                          else let val mid = lo + (hi - lo) div 2
                               in if cmpK (keyAt mid, k) = LESS then bs (mid + 1, hi) else bs (lo, mid) end
                      in bs (lo0, hi0) end
                    fun loop l =
                      if l >= lN then ()
                      else
                        (if lOnHasNull andalso RelCol.isNullAt (lOnCol, l) then ()
                         else
                           case findGroupForLeft l of
                             NONE => ()
                           | SOME gid =>
                               let
                                 val (gLo, gHi) = Array.sub (groupSpans, gid)
                                 val lk = getL (lOnCol, l)
                                 val pos =
                                   case dirKind of
                                     RelExprInternal.AsofBackward =>
                                       let val p = ub (gLo, gHi, lk) - 1
                                       in if p >= gLo then p else ~1 end
                                   | RelExprInternal.AsofForward =>
                                       let val p = lb (gLo, gHi, lk)
                                       in if p < gHi then p else ~1 end
                                   | RelExprInternal.AsofNearest dist =>
                                       let
                                         val p1 = lb (gLo, gHi, lk)
                                         val p0 = p1 - 1
                                       in
                                         if p0 < gLo andalso p1 >= gHi then ~1
                                         else if p0 < gLo then p1
                                         else if p1 >= gHi then p0
                                         else if dist (lk, keyAt p0) <= dist (lk, keyAt p1) then p0 else p1
                                       end
                               in
                                 if pos >= 0 then
                                   let val rIdx = Vector.sub (flatRIdxs, pos)
                                   in
                                     case tolOpt of
                                       NONE => Array.update (matchArr, l, rIdx)
                                     | SOME tolFn =>
                                         if tolFn (lk, getR (rOnCol, rIdx)) then
                                           Array.update (matchArr, l, rIdx)
                                         else ()
                                   end
                                 else ()
                               end;
                         loop (l + 1))
                  in
                    loop 0
                  end
          end

      val matchVec = Array.vector matchArr
      val gatheredR = List.map (fn rc => RelColInternal.gather (rc, matchVec)) rKeptCols
    in
      orderedFromCols {
        cols = #cols leftOrd @ gatheredR,
        fds = #fds leftOrd,
        rejectNaN = rejectNaNFlag
      }
    end

  (* ---- DataFrame Wrangling ---- *)

  fun fillMissing (c : 'a RelCol.col, v : 'a) (r : t) : t =
    let
      val m = ensureMat r
      val targetD = findColDataInMatChecked (m, c)
    in
      if RelCol.nullCount targetD = 0 then Materialized m
      else
        let
          val nm = RelCol.name c
          val filled = RelColInternal.fillNullWithConst (c, v, targetD)
          val outCols =
            List.map (fn col => if RelCol.dataName col = nm then filled else col) (#cols m)
        in
          fromMaterialized {
            cols = outCols,
            fds = FdSet.empty,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
    end

  fun dropMissingIn (cols : RelCol.any_col list) (r : t) : t =
    let
      val m = ensureMat r
      val checkCols = List.map (fn c => findColDataAnyChecked (m, c)) cols
      val nr = #nrows m
    in
      if List.all (fn d => RelCol.nullCount d = 0) checkCols then
        Materialized m
      else
        let
          val cv = Vector.fromList checkCols
          val nc = Vector.length cv
          val keepDyn = DynArray.new (Int.min (nr, 64), 0)
          fun rowOk i =
            let
              fun loop k =
                if k >= nc then true
                else if RelCol.isNullAt (Vector.sub (cv, k), i) then false
                else loop (k + 1)
            in loop 0 end
          fun scan i =
            if i >= nr then ()
            else (if rowOk i then DynArray.push (keepDyn, i) else (); scan (i + 1))
          val () = scan 0
          val idxVec = DynArray.toVector keepDyn
          val outCols = List.map (fn col => RelColInternal.gather (col, idxVec)) (#cols m)
        in
          fromMaterialized {
            cols = outCols,
            fds = #fds m,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
    end

  fun dropMissing (r : t) : t =
    let
      val m = ensureMat r
      val nr = #nrows m
    in
      if List.all (fn d => RelCol.nullCount d = 0) (#cols m) then
        Materialized m
      else
        let
          val cv = #colVec m
          val nc = Vector.length cv
          val keepDyn = DynArray.new (Int.min (nr, 64), 0)
          fun rowOk i =
            let
              fun loop k =
                if k >= nc then true
                else if RelCol.isNullAt (Vector.sub (cv, k), i) then false
                else loop (k + 1)
            in loop 0 end
          fun scan i =
            if i >= nr then ()
            else (if rowOk i then DynArray.push (keepDyn, i) else (); scan (i + 1))
          val () = scan 0
          val idxVec = DynArray.toVector keepDyn
          val outCols = List.map (fn col => RelColInternal.gather (col, idxVec)) (#cols m)
        in
          fromMaterialized {
            cols = outCols,
            fds = #fds m,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
    end

  fun pivot {index : RelCol.any_col list, columns : RelCol.any_col,
             values : RelCol.any_col, agg : pivot_agg} (r : t) : t =
    let
      val m = ensureMat r
      val seenIdx = StringTable.new (List.length index * 2 + 4)
      val idxDatas =
        List.map (fn c =>
          let val nm = RelCol.anyName c
          in
            if StringTable.member (seenIdx, nm) then
              raise SchemaError ("pivot: duplicate index column '" ^ nm ^ "'")
            else StringTable.insert (seenIdx, nm, ());
            findColDataAnyChecked (m, c)
          end) index
      val pivColData = findColDataAnyChecked (m, columns)
      val valColData = findColDataAnyChecked (m, values)
      val nr = #nrows m

      (* Collect unique non-null pivot column values sorted deterministically *)
      val pivRepsDyn = DynArray.new (16, 0)
      val pivTbl : int list IntTable.table = IntTable.new 64
      val () =
        let
          fun scan i =
            if i >= nr then ()
            else
              (if RelCol.isNullAt (pivColData, i) then ()
               else
                 let
                   val h = Word.toIntX (RelColInternal.hashAt (pivColData, i))
                   val b = case IntTable.find (pivTbl, h) of SOME xs => xs | NONE => []
                 in
                   if List.exists (fn r0 => RelColInternal.cmpAt (pivColData, r0, i) = EQUAL) b then ()
                   else (IntTable.insert (pivTbl, h, i :: b); DynArray.push (pivRepsDyn, i))
                 end;
               scan (i + 1))
        in
          scan 0
        end
      val nPiv = DynArray.length pivRepsDyn
      val pivRepsArr = Array.tabulate (nPiv, fn i => DynArray.sub (pivRepsDyn, i))
      val () =
        if nPiv > 1 then
          ArraySort.sort (fn (a, b) => RelColInternal.cmpAt (pivColData, a, b)) pivRepsArr
        else ()
      val pivReps = Array.vector pivRepsArr
      val pivNames =
        Vector.tabulate (nPiv, fn p =>
          let
            val nm = RelCol.showAt (pivColData, Vector.sub (pivReps, p))
          in
            if StringTable.member (seenIdx, nm) then
              raise SchemaError ("pivot: pivoted column name '" ^ nm ^ "' collides with index column")
            else nm
          end)
      val pivNameSeen = StringTable.new (nPiv * 2 + 4)
      val () =
        Vector.app (fn nm =>
          if StringTable.member (pivNameSeen, nm) then
            raise SchemaError ("pivot: duplicate formatted pivot column name '" ^ nm ^ "'")
          else StringTable.insert (pivNameSeen, nm, ())) pivNames

      (* Map pivot value -> pivot index p in [0, nPiv - 1] *)
      val pivIdxTbl : int list IntTable.table = IntTable.new (nPiv * 2 + 8)
      val () =
        Vector.appi (fn (p, repRow) =>
          let
            val h = Word.toIntX (RelColInternal.hashAt (pivColData, repRow))
            val b = case IntTable.find (pivIdxTbl, h) of SOME xs => xs | NONE => []
          in
            IntTable.insert (pivIdxTbl, h, p :: b)
          end) pivReps
      fun findPivIdx rowI =
        if RelCol.isNullAt (pivColData, rowI) then ~1
        else
          let val h = Word.toIntX (RelColInternal.hashAt (pivColData, rowI))
          in
            case IntTable.find (pivIdxTbl, h) of
              NONE => ~1
            | SOME b =>
                case List.find (fn p => RelColInternal.cmpAt (pivColData, Vector.sub (pivReps, p), rowI) = EQUAL) b of
                  SOME p => p
                | NONE => ~1
          end

      val (groups, reps) = groupRowIndices (idxDatas, nr, false)
      val ng = Vector.length groups
      val outIdxCols = List.map (fn d => RelColInternal.gather (d, reps)) idxDatas

      (* Partition each group's rows into buckets[p] for p = 0 .. nPiv - 1 *)
      val rowToPiv = Array.tabulate (nr, findPivIdx)
      val buckets = Array.tabulate (nPiv, fn _ => Array.array (ng, [] : int list))
      val () =
        Vector.appi (fn (g, gIdxs) =>
          let
            val mLen = Vector.length gIdxs
            fun go k =
              if k < 0 then ()
              else
                let
                  val rowI = Vector.sub (gIdxs, k)
                  val p = Array.sub (rowToPiv, rowI)
                in
                  if p >= 0 then
                    let val arr = Array.sub (buckets, p)
                    in Array.update (arr, g, rowI :: Array.sub (arr, g)) end
                  else ();
                  go (k - 1)
                end
          in
            go (mLen - 1)
          end) groups

      val valKind = RelCol.dataKind valColData

      val () =
        case agg of
          PivotSum =>
            (case valKind of
               RelCol.KInt => () | RelCol.KInt64 => () | RelCol.KReal => ()
             | _ => raise RelCol.TypeMismatch ("pivot: PivotSum requires numeric column, got '" ^ RelCol.kindToString valKind ^ "'"))
        | PivotMean =>
            (case valKind of
               RelCol.KInt => () | RelCol.KInt64 => () | RelCol.KReal => ()
             | _ => raise RelCol.TypeMismatch ("pivot: PivotMean requires numeric column, got '" ^ RelCol.kindToString valKind ^ "'"))
        | _ => ()

      fun neumaierSum (getR : int -> real option, rows : int list) : real option =
        let
          fun go ([], sum, comp, nonFin, hasNonFin, c) =
                if c = 0 then NONE
                else if hasNonFin then SOME nonFin
                else SOME (sum + comp)
            | go (rowI :: rest, sum, comp, nonFin, hasNonFin, c) =
                case getR rowI of
                  NONE => go (rest, sum, comp, nonFin, hasNonFin, c)
                | SOME x =>
                    if hasNonFin then
                      go (rest, sum, comp, nonFin + x, true, c + 1)
                    else if not (Real.isFinite x) then
                      go (rest, sum, comp, (sum + comp) + x, true, c + 1)
                    else
                      let val t = sum + x
                      in
                        if not (Real.isFinite t) then
                          go (rest, sum, comp, t, true, c + 1)
                        else
                          let
                            val comp' =
                              if Real.abs sum >= Real.abs x then comp + ((sum - t) + x)
                              else comp + ((x - t) + sum)
                          in
                            go (rest, t, comp', nonFin, false, c + 1)
                          end
                      end
        in
          go (rows, 0.0, 0.0, 0.0, false, 0)
        end

      fun robustRealMean (getR : int -> real option, rows : int list) : real option =
        let
          fun welfordMean ([], meanV, c) =
                if c = 0 then NONE else SOME meanV
            | welfordMean (rowI :: rest, meanV, c) =
                case getR rowI of
                  NONE => welfordMean (rest, meanV, c)
                | SOME x =>
                    let
                      val c' = c + 1
                      val cf = Real.fromInt c'
                      val delta = x - meanV
                      val mean' =
                        if Real.isFinite delta then meanV + delta / cf
                        else meanV * (Real.fromInt (c' - 1) / cf) + x / cf
                    in
                      welfordMean (rest, mean', c')
                    end
          fun go ([], sum, comp, c, sawNan, sawPInf, sawNInf, overflowed) =
                if c = 0 then NONE
                else if sawNan orelse (sawPInf andalso sawNInf) then SOME (0.0 / 0.0)
                else if sawPInf then SOME (1.0 / 0.0)
                else if sawNInf then SOME (~1.0 / 0.0)
                else if overflowed then welfordMean (rows, 0.0, 0)
                else SOME ((sum + comp) / Real.fromInt c)
            | go (rowI :: rest, sum, comp, c, sawNan, sawPInf, sawNInf, overflowed) =
                case getR rowI of
                  NONE => go (rest, sum, comp, c, sawNan, sawPInf, sawNInf, overflowed)
                | SOME x =>
                    let val c' = c + 1
                    in
                      if Real.isNan x then
                        go (rest, sum, comp, c', true, sawPInf, sawNInf, overflowed)
                      else if not (Real.isFinite x) then
                        go (rest, sum, comp, c', sawNan, sawPInf orelse x > 0.0, sawNInf orelse x < 0.0, overflowed)
                      else if sawNan orelse sawPInf orelse sawNInf orelse overflowed then
                        go (rest, sum, comp, c', sawNan, sawPInf, sawNInf, overflowed)
                      else
                        let val t = sum + x
                        in
                          if not (Real.isFinite t) then
                            go (rest, sum, comp, c', false, false, false, true)
                          else
                            let
                              val comp' =
                                if Real.abs sum >= Real.abs x then comp + ((sum - t) + x)
                                else comp + ((x - t) + sum)
                            in
                              go (rest, t, comp', c', false, false, false, false)
                            end
                        end
                    end
        in
          go (rows, 0.0, 0.0, 0, false, false, false, false)
        end

      fun buildPivotCol (p : int) : RelCol.col_data =
        let
          val outNm = Vector.sub (pivNames, p)
          val gBuckets = Array.sub (buckets, p)
        in
          case agg of
            PivotCount =>
              RelCol.tabulate (RelCol.int outNm) ng (fn g =>
                let
                  fun cnt ([], acc) = acc
                    | cnt (rowI :: rest, acc) =
                        if RelCol.isNullAt (valColData, rowI) then cnt (rest, acc)
                        else cnt (rest, acc + 1)
                in
                  cnt (Array.sub (gBuckets, g), 0)
                end)
          | PivotSum =>
              (case valKind of
                 RelCol.KInt =>
                   let
                     val ic = RelCol.int (RelCol.dataName valColData)
                     val getI = RelColInternal.fastGetOpt ic valColData
                   in
                     RelCol.tabulateOpt (RelCol.int outNm) ng (fn g =>
                       let
                         fun go ([], acc, c) = if c = 0 then NONE else SOME acc
                           | go (rowI :: rest, acc, c) =
                               case getI rowI of
                                 NONE => go (rest, acc, c)
                               | SOME x => go (rest, acc + x, c + 1)
                       in
                         go (Array.sub (gBuckets, g), 0, 0)
                       end)
                   end
               | RelCol.KInt64 =>
                   let
                     val ic = RelCol.int64 (RelCol.dataName valColData)
                     val getI = RelColInternal.fastGetOpt ic valColData
                   in
                     RelCol.tabulateOpt (RelCol.int64 outNm) ng (fn g =>
                       let
                         fun go ([], acc : Int64.int, c) = if c = 0 then NONE else SOME acc
                           | go (rowI :: rest, acc, c) =
                               case getI rowI of
                                 NONE => go (rest, acc, c)
                               | SOME x => go (rest, Int64.+ (acc, x), c + 1)
                       in
                         go (Array.sub (gBuckets, g), 0 : Int64.int, 0)
                       end)
                   end
               | RelCol.KReal =>
                   let
                     val rc = RelCol.real (RelCol.dataName valColData)
                     val getR = RelColInternal.fastGetOpt rc valColData
                   in
                     RelCol.tabulateOpt (RelCol.real outNm) ng (fn g =>
                       neumaierSum (getR, Array.sub (gBuckets, g)))
                   end
               | _ => raise RelCol.TypeMismatch ("pivot: PivotSum requires numeric column, got '" ^ RelCol.kindToString valKind ^ "'"))
          | PivotMean =>
              (case valKind of
                 RelCol.KInt =>
                   let
                     val ic = RelCol.int (RelCol.dataName valColData)
                     val getI = RelColInternal.fastGetOpt ic valColData
                   in
                     RelCol.tabulateOpt (RelCol.real outNm) ng (fn g =>
                       let
                         fun go ([], acc, c) = if c = 0 then NONE else SOME (acc / Real.fromInt c)
                           | go (rowI :: rest, acc, c) =
                               case getI rowI of
                                 NONE => go (rest, acc, c)
                               | SOME x => go (rest, acc + Real.fromInt x, c + 1)
                       in
                         go (Array.sub (gBuckets, g), 0.0, 0)
                       end)
                   end
               | RelCol.KInt64 =>
                   let
                     val ic = RelCol.int64 (RelCol.dataName valColData)
                     val getI = RelColInternal.fastGetOpt ic valColData
                   in
                     RelCol.tabulateOpt (RelCol.real outNm) ng (fn g =>
                       let
                         fun go ([], acc, c) = if c = 0 then NONE else SOME (acc / Real.fromInt c)
                           | go (rowI :: rest, acc, c) =
                               case getI rowI of
                                 NONE => go (rest, acc, c)
                               | SOME x => go (rest, acc + Real.fromLargeInt (Int64.toLarge x), c + 1)
                       in
                         go (Array.sub (gBuckets, g), 0.0, 0)
                       end)
                   end
               | RelCol.KReal =>
                   let
                     val rc = RelCol.real (RelCol.dataName valColData)
                     val getR = RelColInternal.fastGetOpt rc valColData
                   in
                     RelCol.tabulateOpt (RelCol.real outNm) ng (fn g =>
                       robustRealMean (getR, Array.sub (gBuckets, g)))
                   end
               | _ => raise RelCol.TypeMismatch ("pivot: PivotMean requires numeric column, got '" ^ RelCol.kindToString valKind ^ "'"))
          | PivotMin =>
              let
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      fun scan ([], best) = best
                        | scan (rowI :: rest, best) =
                            if RelCol.isNullAt (valColData, rowI) then scan (rest, best)
                            else if best < 0 then scan (rest, rowI)
                            else if RelColInternal.cmpAt (valColData, rowI, best) = LESS then scan (rest, rowI)
                            else scan (rest, best)
                    in scan (Array.sub (gBuckets, g), ~1) end)
              in
                RelColInternal.renameData (RelColInternal.gather (valColData, picks), outNm)
              end
          | PivotMax =>
              let
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      fun scan ([], best) = best
                        | scan (rowI :: rest, best) =
                            if RelCol.isNullAt (valColData, rowI) then scan (rest, best)
                            else if best < 0 then scan (rest, rowI)
                            else if RelColInternal.cmpAt (valColData, rowI, best) = GREATER then scan (rest, rowI)
                            else scan (rest, best)
                    in scan (Array.sub (gBuckets, g), ~1) end)
              in
                RelColInternal.renameData (RelColInternal.gather (valColData, picks), outNm)
              end
          | PivotFirst =>
              let
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      fun scan [] = ~1
                        | scan (rowI :: rest) =
                            if RelCol.isNullAt (valColData, rowI) then scan rest else rowI
                    in scan (Array.sub (gBuckets, g)) end)
              in
                RelColInternal.renameData (RelColInternal.gather (valColData, picks), outNm)
              end
          | PivotLast =>
              let
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      fun scan ([], last) = last
                        | scan (rowI :: rest, last) =
                            if RelCol.isNullAt (valColData, rowI) then scan (rest, last)
                            else scan (rest, rowI)
                    in scan (Array.sub (gBuckets, g), ~1) end)
              in
                RelColInternal.renameData (RelColInternal.gather (valColData, picks), outNm)
              end
        end

      val outPivCols = List.tabulate (nPiv, buildPivotCol)
      val outCols = outIdxCols @ outPivCols
      val outFds =
        if List.null index then FdSet.empty
        else
          let
            val idxSet = FdSet.setFromList (List.map RelCol.anyName index)
            val universe = FdSet.setFromList (List.map RelCol.dataName outCols)
          in
            FdSet.fromKeys {universe = universe, keys = [idxSet]}
          end
    in
      fromMaterialized {
        cols = outCols,
        fds = outFds,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m
      }
    end

  fun melt {idVars : RelCol.any_col list, valueVars : RelCol.any_col list,
            varName : string, valName : string} (r : t) : t =
    let
      val m = ensureMat r
      val () =
        if varName = valName then
          raise SchemaError ("melt: varName and valName must be distinct ('" ^ varName ^ "')")
        else ()
      val seenId = StringTable.new (List.length idVars * 2 + 4)
      val idDatas =
        List.map (fn c =>
          let val nm = RelCol.anyName c
          in
            if nm = varName orelse nm = valName then
              raise SchemaError ("melt: idVar '" ^ nm ^ "' collides with varName/valName")
            else if StringTable.member (seenId, nm) then
              raise SchemaError ("melt: duplicate idVar '" ^ nm ^ "'")
            else StringTable.insert (seenId, nm, ());
            findColDataAnyChecked (m, c)
          end) idVars
      val valDatas = List.map (fn c => findColDataAnyChecked (m, c)) valueVars
      val () =
        case valDatas of
          [] => ()
        | d0 :: rest =>
            List.app (fn d =>
              if RelColInternal.dataMatches (d0, d) then ()
              else raise RelCol.TypeMismatch ("melt: valueVars column '" ^ RelCol.dataName d
                                              ^ "' type differs from '" ^ RelCol.dataName d0 ^ "'")) rest
      val nr = #nrows m
      val nv = List.length valDatas
    in
      if nv = 0 then
        let
          val emptyIds = List.map (fn d => RelColInternal.makeEmptyLike (d, RelCol.dataName d)) idDatas
          val emptyVar = RelCol.fromList (RelCol.string varName) []
          val emptyVal = RelCol.fromList (RelCol.string valName) []
        in
          fromMaterialized {
            cols = emptyIds @ [emptyVar, emptyVal],
            fds = FdSet.empty,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
      else
        let
          val totalOut = nr * nv
          val idIdxs = Vector.tabulate (totalOut, fn k => k mod nr)
          val outIds = List.map (fn d => RelColInternal.gather (d, idIdxs)) idDatas
          val varNamesVec = Vector.fromList (List.map RelCol.anyName valueVars)
          val outVar =
            if nr = 0 then RelCol.fromList (RelCol.string varName) []
            else RelCol.tabulate (RelCol.string varName) totalOut (fn k => Vector.sub (varNamesVec, k div nr))
          val outVal = RelColInternal.concat (valName, valDatas)
        in
          fromMaterialized {
            cols = outIds @ [outVar, outVal],
            fds = FdSet.empty,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
    end

  fun explodeImpl (outer : bool) (listCol : 'a list RelCol.col, outCol : 'a RelCol.col) (r : t) : t =
    let
      val m = ensureMat r
      val listNm = RelCol.name listCol
      val outNm = RelCol.name outCol
      val listData = findColDataInMatChecked (m, listCol)
      val () =
        if outNm <> listNm andalso StringTable.member (#colMap m, outNm) then
          raise SchemaError ("explode: output column '" ^ outNm ^ "' already exists")
        else ()
      val (parentIdxs, explodedData) = RelColInternal.makeExploder (listCol, outCol) (listData, outer)
      val outCols =
        if outNm = listNm then
          List.map (fn c =>
            if RelCol.dataName c = listNm then explodedData
            else RelColInternal.gather (c, parentIdxs)) (#cols m)
        else
          List.map (fn c => RelColInternal.gather (c, parentIdxs)) (#cols m) @ [explodedData]
    in
      fromMaterialized {
        cols = outCols,
        fds = FdSet.empty,
        rejectNaN = #rejectNaN m,
        telemetry = #telemetry m
      }
    end

  fun explode pair r = explodeImpl false pair r
  fun explodeOuter pair r = explodeImpl true pair r

  fun describe (r : t) : describe_row list =
    let
      val m = ensureMat r
      val nr = #nrows m
      fun describeCol (d : RelCol.col_data) : describe_row =
        let
          val nm = RelCol.dataName d
          val nc = RelCol.nullCount d
          val cnt = nr - nc
          val (minStrOpt, maxStrOpt) =
            if cnt = 0 then (NONE, NONE)
            else
              let
                fun findFirst i =
                  if i >= nr then ~1
                  else if RelCol.isNullAt (d, i) then findFirst (i + 1)
                  else i
                val i0 = findFirst 0
                fun scan (i, loIdx, hiIdx) =
                  if i >= nr then (loIdx, hiIdx)
                  else if RelCol.isNullAt (d, i) then scan (i + 1, loIdx, hiIdx)
                  else
                    let
                      val lo' = if RelColInternal.cmpAt (d, i, loIdx) = LESS then i else loIdx
                      val hi' = if RelColInternal.cmpAt (d, i, hiIdx) = GREATER then i else hiIdx
                    in
                      scan (i + 1, lo', hi')
                    end
                val (loI, hiI) = scan (i0 + 1, i0, i0)
              in
                (RelCol.showOptAt (d, loI), RelCol.showOptAt (d, hiI))
              end
          val (meanOpt, stdOpt) =
            if cnt = 0 then (NONE, NONE)
            else
              let
                val nanVal = 0.0 / 0.0
                val posInfVal = 1.0 / 0.0
                val negInfVal = ~1.0 / 0.0
                fun welford (getRealOpt : int -> real option) =
                  let
                    fun loop (i, c, meanV, m2, maxAbs, sawNan, sawPInf, sawNInf) =
                      if i >= nr then
                        if c = 0 then (NONE, NONE)
                        else if sawNan orelse (sawPInf andalso sawNInf) then
                          (SOME nanVal, if c < 2 then NONE else SOME nanVal)
                        else if sawPInf then
                          (SOME posInfVal, if c < 2 then NONE else SOME nanVal)
                        else if sawNInf then
                          (SOME negInfVal, if c < 2 then NONE else SOME nanVal)
                        else if c < 2 then
                          (SOME meanV, NONE)
                        else if Real.isFinite m2 then
                          (SOME meanV, SOME (Math.sqrt (if m2 < 0.0 then 0.0 else m2 / Real.fromInt (c - 1))))
                        else if maxAbs <= 0.0 then
                          (SOME meanV, SOME 0.0)
                        else
                          let
                            fun sumSq (k, acc) =
                              if k >= nr then acc
                              else
                                case getRealOpt k of
                                  NONE => sumSq (k + 1, acc)
                                | SOME x =>
                                    let val d = (x - meanV) / maxAbs
                                    in sumSq (k + 1, acc + d * d) end
                            val scaledSum = sumSq (0, 0.0)
                          in
                            (SOME meanV, SOME (maxAbs * Math.sqrt (scaledSum / Real.fromInt (c - 1))))
                          end
                      else
                        case getRealOpt i of
                          NONE => loop (i + 1, c, meanV, m2, maxAbs, sawNan, sawPInf, sawNInf)
                        | SOME x =>
                            let val c' = c + 1
                            in
                              if Real.isNan x then
                                loop (i + 1, c', meanV, m2, maxAbs, true, sawPInf, sawNInf)
                              else if not (Real.isFinite x) then
                                loop (i + 1, c', meanV, m2, maxAbs, sawNan,
                                      sawPInf orelse x > 0.0, sawNInf orelse x < 0.0)
                              else if sawNan orelse sawPInf orelse sawNInf then
                                loop (i + 1, c', meanV, m2, maxAbs, sawNan, sawPInf, sawNInf)
                              else
                                let
                                  val ax = Real.abs x
                                  val maxAbs' = if ax > maxAbs then ax else maxAbs
                                  val cf = Real.fromInt c'
                                  val delta = x - meanV
                                  val mean' =
                                    if Real.isFinite delta then meanV + delta / cf
                                    else meanV * (Real.fromInt (c' - 1) / cf) + x / cf
                                  val delta2 = x - mean'
                                in
                                  loop (i + 1, c', mean', m2 + delta * delta2, maxAbs', false, false, false)
                                end
                            end
                  in
                    loop (0, 0, 0.0, 0.0, 0.0, false, false, false)
                  end
              in
                case #repr (RelColInternal.inspect d) of
                  RelColInternal.RInt v =>
                    welford (fn i => if RelCol.isNullAt (d, i) then NONE else SOME (Real.fromInt (Vector.sub (v, i))))
                | RelColInternal.RInt64 v =>
                    welford (fn i => if RelCol.isNullAt (d, i) then NONE else SOME (Real.fromLargeInt (Int64.toLarge (Int64Vector.sub (v, i)))))
                | RelColInternal.RReal v =>
                    welford (fn i => if RelCol.isNullAt (d, i) then NONE else SOME (RealVector.sub (v, i)))
                | _ => (NONE, NONE)
              end
        in
          {
            col = nm,
            count = cnt,
            nullCount = nc,
            mean = meanOpt,
            std = stdOpt,
            minStr = minStrOpt,
            maxStr = maxStrOpt
          }
        end
    in
      List.map describeCol (#cols m)
    end

  fun sample {n : int, seed : int} (r : t) : t =
    let
      val () = if n < 0 then raise ExecError ("sample: negative size " ^ Int.toString n) else ()
      val m = ensureMat r
      val total = #nrows m
    in
      if n = 0 orelse total = 0 then
        fromMaterialized {
          cols = List.map (fn d => RelColInternal.makeEmptyLike (d, RelCol.dataName d)) (#cols m),
          fds = #fds m,
          rejectNaN = #rejectNaN m,
          telemetry = #telemetry m
        }
      else if n >= total then
        Materialized m
      else
        let
          (* Robert Floyd's O(n)-time, O(n)-space uniform subset sampling *)
          val chosen : unit IntTable.table = IntTable.new (n * 2 + 8)
          val out = Array.array (n, 0)
          val g0 = Random.fromSeed (Word64.fromInt seed)
          fun floyd (j, outIdx, g) =
            if outIdx >= n then ()
            else
              let
                val (tVal, g') = Random.int (0, j) g
                val pick = if IntTable.member (chosen, tVal) then j else tVal
              in
                IntTable.insert (chosen, pick, ());
                Array.update (out, outIdx, pick);
                floyd (j + 1, outIdx + 1, g')
              end
          val () = floyd (total - n, 0, g0)
          val idxVec = Array.vector out
          val outCols = List.map (fn d => RelColInternal.gather (d, idxVec)) (#cols m)
        in
          fromMaterialized {
            cols = outCols,
            fds = #fds m,
            rejectNaN = #rejectNaN m,
            telemetry = #telemetry m
          }
        end
    end

  fun concat (rs : t list) : t =
    case rs of
      [] => raise SchemaError "concat: empty relation list"
    | first :: rest =>
        let
          val m0 = ensureMat first
          val ms = m0 :: List.map ensureMat rest
          val cols0 = #cols m0
          val nc0 = List.length cols0
          val alignedPerRel =
            List.map (fn m =>
              let val colsM = #cols m
              in
                if List.length colsM <> nc0 then
                  raise SchemaError "concat: relations have different column counts"
                else ();
                List.map (fn c0 =>
                  let
                    val nm = RelCol.dataName c0
                    val cm = findColDataInMat (m, nm)
                  in
                    if RelColInternal.dataMatches (c0, cm) then cm
                    else raise RelCol.TypeMismatch ("concat: column '" ^ nm ^ "' type mismatch")
                  end) cols0
              end) ms
          val cols0Vec = Vector.fromList cols0
          val alignedVecs = List.map Vector.fromList alignedPerRel
          val outCols =
            List.tabulate (nc0, fn colIdx =>
              let val nm = RelCol.dataName (Vector.sub (cols0Vec, colIdx))
              in RelColInternal.concat (nm, List.map (fn v => Vector.sub (v, colIdx)) alignedVecs) end)
          val rej = List.exists #rejectNaN ms
        in
          fromMaterialized {
            cols = outCols,
            fds = FdSet.empty,
            rejectNaN = rej,
            telemetry = #telemetry m0
          }
        end

  fun hstack (rs : t list) : t =
    case rs of
      [] => raise SchemaError "hstack: empty relation list"
    | first :: rest =>
        let
          val m0 = ensureMat first
          val ms = m0 :: List.map ensureMat rest
          val nr0 = #nrows m0
          val () =
            List.app (fn m =>
              if #nrows m <> nr0 then
                raise LengthMismatch ("hstack: row count " ^ Int.toString (#nrows m)
                                      ^ " differs from expected " ^ Int.toString nr0)
              else ()) ms
          val allCols = List.concat (List.map #cols ms)
          val seen = StringTable.new (List.length allCols * 2 + 4)
          val () =
            List.app (fn d =>
              let val nm = RelCol.dataName d
              in
                if StringTable.member (seen, nm) then
                  raise SchemaError ("hstack: duplicate column name '" ^ nm ^ "'")
                else StringTable.insert (seen, nm, ())
              end) allCols
          val outFds = FdSet.fromList (List.concat (List.map (FdSet.toList o #fds) ms))
          val rej = List.exists #rejectNaN ms
        in
          fromMaterialized {
            cols = allCols,
            fds = outFds,
            rejectNaN = rej,
            telemetry = #telemetry m0
          }
        end

  fun pipe (x, f) = f x

  (* ---- Extra Internal Accessors for M6-M11 ---- *)

  fun columnsOf r = #cols (ensureMat r)
  fun colVecOf r = #colVec (ensureMat r)
  fun colAt (r, nm) = findColDataInMat (ensureMat r, nm)
  fun schemaOf r = schemaOfLazyOrMat r
  fun fdsOf r = fds r
  fun rejectNaNOf r = rejectNaN r
  fun telemetryOf r = lastTelemetry r

  fun rowCols (Row ((cv, _), _)) = cv
  fun rowColMap (Row ((_, cm), _)) = cm
  fun rowIndex (Row (_, idx)) = idx
  fun makeRow (cv, cm, idx) = Row ((cv, cm), idx)

  fun orderedColumnsOf (Ordered ord) = #cols ord
  fun orderedColVecOf (Ordered ord) = #colVec ord
  fun orderedSchemaOf (Ordered ord) = List.map (fn c => (RelCol.dataName c, RelCol.dataKind c)) (#cols ord)
  fun orderedRowAt (Ordered ord, i) =
    if i < 0 orelse i >= #nrows ord then raise Subscript
    else Row (#rowCtx ord, i)
  fun orderedFdsOf (Ordered ord) = #fds ord
  fun orderedRejectNaNOf (Ordered ord) = #rejectNaN ord
end

(* Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
   (`Rel.t` unordered sets with Darwen FDs + `Rel.ordered` explicit sequence
   tier), relational-OLAP operators (`groupingSets`, `rollup`, `cube`, typed
   `pivot`), zero-box scalar lookups, single-pass windowing, and unboxed
   `asofJoin`.

   Implements: REL *)
structure Rel : REL =
struct
  type t = RelInternal.t
  type ordered = RelInternal.ordered
  type row = RelInternal.row

  datatype pivot_agg = datatype RelInternal.pivot_agg
  type describe_row = RelInternal.describe_row

  exception ColumnNotFound = RelInternal.ColumnNotFound
  exception LengthMismatch = RelInternal.LengthMismatch
  exception KeyConflict = RelInternal.KeyConflict
  exception NaNKey = RelInternal.NaNKey
  exception SchemaError = RelInternal.SchemaError
  exception ExecError = RelInternal.ExecError

  val empty = RelInternal.empty
  val emptyFromSpec = RelInternal.emptyFromSpec
  val fromColumns = RelInternal.fromColumns
  val fromColumnsWithKey = RelInternal.fromColumnsWithKey
  val fromColumnsRaw = RelInternal.fromColumnsRaw
  val fromBackend = RelInternal.fromBackend
  val materialize = RelInternal.materialize
  val materializeWith = RelInternal.materializeWith

  val nrows = RelInternal.nrows
  val ncols = RelInternal.ncols
  val isEmpty = RelInternal.isEmpty
  val schema = RelInternal.schema
  val colNames = RelInternal.colNames
  val hasCol = RelInternal.hasCol
  val colKind = RelInternal.colKind
  val colData = RelInternal.colData
  val columns = RelInternal.columns
  val getCol = RelInternal.getCol
  val getColOpt = RelInternal.getColOpt
  val rowAt = RelInternal.rowAt
  val rowGet = RelInternal.rowGet
  val rowGetOpt = RelInternal.rowGetOpt
  val limit = RelInternal.limit
  val planOf = RelInternal.planOf
  val optimizePlan = RelInternal.optimizePlan
  val explain = RelInternal.explain
  val lastTelemetry = RelInternal.lastTelemetry

  val fds = RelInternal.fds
  val keyCols = RelInternal.keyCols
  val addKey = RelInternal.addKey
  val withFds = RelInternal.withFds
  val isSuperkey = RelInternal.isSuperkey
  val bcnfNormalize = RelInternal.bcnfNormalize
  val rejectNaN = RelInternal.rejectNaN
  val withRejectNaN = RelInternal.withRejectNaN

  val select = RelInternal.select
  val filter = RelInternal.filter
  val project = RelInternal.project
  val projectDroppingKeys = RelInternal.projectDroppingKeys
  val projectNames = RelInternal.projectNames
  val dropCols = RelInternal.dropCols
  val renameCols = RelInternal.renameCols
  val extend = RelInternal.extend
  val withCol = RelInternal.withCol
  val withCols = RelInternal.withCols
  val equijoin = RelInternal.equijoin
  val equijoinOn = RelInternal.equijoinOn
  val naturalJoin = RelInternal.naturalJoin
  val thetaJoin = RelInternal.thetaJoin
  val leftJoin = RelInternal.leftJoin
  val rightJoin = RelInternal.rightJoin
  val fullJoin = RelInternal.fullJoin
  val semijoin = RelInternal.semijoin
  val antijoin = RelInternal.antijoin
  val product = RelInternal.product
  val crossJoinWithSuffix = RelInternal.crossJoinWithSuffix
  val divide = RelInternal.divide
  val union = RelInternal.union
  val unionAll = RelInternal.unionAll
  val intersect = RelInternal.intersect
  val difference = RelInternal.difference
  val distinct = RelInternal.distinct
  val distinctOn = RelInternal.distinctOn

  val groupBy = RelInternal.groupBy
  val aggAll = RelInternal.aggAll
  val groupingSets = RelInternal.groupingSets
  val rollup = RelInternal.rollup
  val cube = RelInternal.cube

  val lookup = RelInternal.lookup
  val lookupRow = RelInternal.lookupRow
  val lookupRows = RelInternal.lookupRows
  val lookupInt = RelInternal.lookupInt
  val lookupReal = RelInternal.lookupReal
  val lookupString = RelInternal.lookupString
  val lookupDate = RelInternal.lookupDate
  val rangeLookup = RelInternal.rangeLookup
  val rangeRows = RelInternal.rangeRows
  val rangeInt = RelInternal.rangeInt
  val buildHashIndex = RelInternal.buildHashIndex
  val buildOrderedIndex = RelInternal.buildOrderedIndex
  val hasHashIndex = RelInternal.hasHashIndex
  val hasOrderedIndex = RelInternal.hasOrderedIndex

  val orderBy = RelInternal.orderBy
  val toRel = RelInternal.toRel
  val orderedNrows = RelInternal.orderedNrows
  val orderedNcols = RelInternal.orderedNcols
  val orderedColNames = RelInternal.orderedColNames
  val orderedGetCol = RelInternal.orderedGetCol
  val orderedGetColOpt = RelInternal.orderedGetColOpt
  val orderedHead = RelInternal.orderedHead
  val orderedTail = RelInternal.orderedTail
  val orderedSlice = RelInternal.orderedSlice
  val window = RelInternal.window
  val windowOrdered = RelInternal.windowOrdered
  val asofJoin = RelInternal.asofJoin

  val fillMissing = RelInternal.fillMissing
  val dropMissing = RelInternal.dropMissing
  val dropMissingIn = RelInternal.dropMissingIn
  val pivot = RelInternal.pivot
  val melt = RelInternal.melt
  val explode = RelInternal.explode
  val explodeOuter = RelInternal.explodeOuter
  val describe = RelInternal.describe
  val sample = RelInternal.sample
  val concat = RelInternal.concat
  val hstack = RelInternal.hstack
  val pipe = RelInternal.pipe
end
