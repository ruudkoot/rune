(* file: lib/sqlite/sqlite_exec.sml *)
(* Internal resumable Volcano pull-iterator query executor (`openCursor` /
   `step` / `reset` / `close`): streaming O(1)-memory table/index/covering/vtab
   scans, NestedLoopJoin, HashJoin, TopN bounded heap, ArraySort + external
   chunk-spill Sort, HashAggregate & StreamAggregate with DISTINCT/FILTER,
   Distinct, Compound, LimitOffset, CteMaterialize, RecursiveCte, and progress/
   interrupt checking. *)
structure SqliteExec =
struct
  structure S = SqliteSchemaInternal
  structure Q = SqliteSql
  structure P = SqlitePlanner

  exception ExecError of string
  exception ExecInterrupted

  type agg_acc =
    {step : SqliteValue.value list -> unit,
     final : unit -> SqliteValue.value}

  type tagged_agg_acc =
    {step : (SqliteValue.value * bool) list -> unit,
     final : unit -> SqliteValue.value}

  type exec_ctx =
    {btree : SqliteBtree.btree,
     btreeLookup : (string option -> SqliteBtree.btree) option,
     catalog : S.catalog,
     catalogLookup : (string option -> S.catalog) option,
     vtabLookup : (string -> SqliteVtab.vtab option) option,
     vtabRegistry : SqliteVtabRegistry.registry option,
     bindValues : SqliteValue.value vector,
     namedParams : int StringMap.map,
     exprHooks : SqliteExpr.eval_hooks,
     mkAggregate : (string -> (unit -> agg_acc) option) option,
     mkAggregateWithSubtypes : (string -> (unit -> tagged_agg_acc) option) option,
     progressCheck : (unit -> bool) option,
     caseSensitiveLike : bool,
     maxSortRows : int}

  type cursor_impl =
    {step : unit -> SqliteValue.value vector option,
     reset : unit -> unit,
     close : unit -> unit}

  fun norm (s : string) : string = Ascii.toLower s

  (* ====================================================================== *)
  (* Canonical Hashing & Key Table                                          *)
  (* ====================================================================== *)

  fun rtrimSpaces (s : string) : string =
    let
      fun idx i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = #" " then idx (i - 1)
        else i
      val len = idx (String.size s)
    in
      if len = String.size s then s else String.substring (s, 0, len)
    end

  fun canonicalizeValue (collName : string, v : SqliteValue.value) : SqliteValue.value =
    case v of
      SqliteValue.Real r =>
        if Real.isNan r then SqliteValue.Null
        else if Real.== (r, 0.0) then SqliteValue.Int 0
        else if Real.isFinite r andalso r >= ~9223372036854775808.0 andalso
                r < 9223372036854775808.0 andalso Real.== (Real.realTrunc r, r) then
          let val i = Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
          in if Real.== (Real.fromLargeInt (Int64.toLarge i), r) then SqliteValue.Int i
             else SqliteValue.Real r
          end
        else SqliteValue.Real r
    | SqliteValue.Text s =>
        (case Ascii.toUpper collName of
           "NOCASE" => SqliteValue.Text (Ascii.toLower s)
         | "RTRIM" => SqliteValue.Text (rtrimSpaces s)
         | _ => SqliteValue.Text s)
    | _ => v

  fun hashValue (v : SqliteValue.value) : Word32.word =
    case v of
      SqliteValue.Null => 0wx13572468
    | SqliteValue.Int i =>
        let
          val hi = Word32.fromLargeInt (Int64.toLarge (Int64.div (i, 4294967296)))
          val lo = Word32.fromLargeInt (Int64.toLarge (Int64.mod (i, 4294967296)))
        in
          Hash.combine (0wx11, Hash.combine (Hash.word32 hi, Hash.word32 lo))
        end
    | SqliteValue.Real r =>
        let val bs = PackReal64Big.toBytes r
        in Hash.combine (0wx22, Hash.bytes bs)
        end
    | SqliteValue.Text s => Hash.combine (0wx33, Hash.string s)
    | SqliteValue.Blob b => Hash.combine (0wx44, Hash.bytes b)

  structure CanonKey : HASH_KEY =
  struct
    type hash_key = SqliteValue.value vector
    fun hash (vec : hash_key) : Word32.word =
      Vector.foldl (fn (v, h) => Hash.combine (h, hashValue v)) Hash.seed vec
    fun same (a : hash_key, b : hash_key) : bool =
      let
        val n = Vector.length a
        fun loop i =
          if i >= n then true
          else if SqliteValue.compare (Vector.sub (a, i), Vector.sub (b, i)) = EQUAL then
            loop (i + 1)
          else false
      in
        n = Vector.length b andalso loop 0
      end
  end

  structure CanonTable = HashTableFn (CanonKey)

  structure Int64Key : ORD_KEY =
  struct
    type ord_key = Int64.int
    val compare = Int64.compare
  end

  structure Int64Set = OrdSetFn (Int64Key)

  (* ====================================================================== *)
  (* Environment & Expression Evaluation Helpers                            *)
  (* ====================================================================== *)

  datatype cte_source =
      CteList of SqliteValue.value vector list ref
    | CteLazy of
        {getAt : int -> SqliteValue.value vector option}

  type cte_store = cte_source StringMap.map ref

  fun makeExprHooks (ctx : exec_ctx,
                     runSubquery : Q.select_stmt * SqliteExpr.env option -> SqliteValue.value list list)
      : SqliteExpr.eval_hooks =
    let
      val base = #exprHooks ctx
      fun getParam bp =
        let
          val idxOpt =
            case bp of
              Q.ParamAnon i => SOME i
            | Q.ParamNumbered i => SOME i
            | Q.ParamNamed nm => StringMap.find (#namedParams ctx, nm)
        in
          case idxOpt of
            SOME i =>
              if i >= 1 andalso i <= Vector.length (#bindValues ctx) then
                Vector.sub (#bindValues ctx, i - 1)
              else SqliteValue.Null
          | NONE => #getParam base bp
        end
    in
      {callFn = #callFn base,
       callFnWithSubtypes = #callFnWithSubtypes base,
       evalSubquery = fn (sel, env) => runSubquery (sel, SOME env),
       evalMatch = #evalMatch base,
       evalJsonArrow = #evalJsonArrow base,
       evalJsonArrowWithSubtype = #evalJsonArrowWithSubtype base,
       getCollation = #getCollation base,
       getParam = getParam,
       getLimits = #getLimits base}
    end

  fun buildRowEnv (cols : P.out_col list, row : SqliteValue.value vector,
                   outer : SqliteExpr.env option, caseSensLike : bool,
                   aggValsOpt : SqliteValue.value vector option) : SqliteExpr.env =
    let
      val colVec = Vector.fromList cols
      val nCols = Vector.length colVec
      fun findIdx ({schema, table, column} : SqliteExpr.col_ref) : int option =
        let
          val ck = norm column
          fun matches (c : P.out_col) =
            let
              val scOk =
                case (schema, #schema c) of
                  (NONE, _) => true
                | (SOME s1, SOME s2) => norm s1 = norm s2
                | (SOME _, NONE) => true
              val tblOk =
                case table of
                  NONE => true
                | SOME t =>
                    (case #table c of SOME ct => norm t = norm ct | NONE => false) orelse
                    (case #origTable c of SOME ot => norm t = norm ot | NONE => false)
            in
              scOk andalso tblOk andalso norm (#name c) = ck
            end
          fun loop i =
            if i >= nCols then NONE
            else if matches (Vector.sub (colVec, i)) then SOME i
            else loop (i + 1)
        in
          case loop 0 of
            SOME i => SOME i
          | NONE =>
              if P.isRowidName column then
                let
                  fun loopR i =
                    if i >= nCols then NONE
                    else
                      let
                        val c = Vector.sub (colVec, i)
                        val tblOk =
                          case table of
                            NONE => true
                          | SOME t =>
                              (case #table c of SOME ct => norm t = norm ct | NONE => false) orelse
                              (case #origTable c of SOME ot => norm t = norm ot | NONE => false)
                      in
                        if #isRowid c andalso tblOk then SOME i else loopR (i + 1)
                      end
                in
                  loopR 0
                end
              else NONE
        end

      fun lookupAgg ({schema = NONE, table = SOME "__sqlite_agg", column} : SqliteExpr.col_ref) =
            (case aggValsOpt of
               NONE => NONE
             | SOME av =>
                 if String.isPrefix "__agg_" column then
                   let val numS = String.extract (column, 6, NONE)
                   in
                     case Int.fromString numS of
                       SOME idx =>
                         if idx >= 0 andalso idx < Vector.length av then
                           SOME (Vector.sub (av, idx))
                         else NONE
                     | NONE => NONE
                   end
                 else NONE)
        | lookupAgg _ = NONE
    in
      SqliteExpr.Env
        {lookupCol = fn cr =>
           (case lookupAgg cr of
              SOME v => SOME v
            | NONE =>
                case findIdx cr of
                  SOME i =>
                    if i < Vector.length row then SOME (Vector.sub (row, i))
                    else SOME SqliteValue.Null
                | NONE => NONE),
         lookupAffinity = fn cr =>
           (case findIdx cr of
              SOME i => #affinity (Vector.sub (colVec, i))
            | NONE => NONE),
         lookupCollation = fn cr =>
           (case findIdx cr of
              SOME i => #collation (Vector.sub (colVec, i))
            | NONE => NONE),
         caseSensitiveLike = caseSensLike,
         outer = outer}
    end

  (* ====================================================================== *)
  (* Table / Index Row Decoding                                             *)
  (* ====================================================================== *)

  fun makeRealAffinityMask (tbl : S.table_info) : bool vector =
    Vector.fromList
      (List.map (fn (c : S.column_info) =>
        case #generated c of
          SOME (_, S.GenVirtual) => false
        | _ => #affinity c = SqliteValue.AffinityReal) (#columns tbl))

  fun applyColRealAffinity (isRealCol : bool, v : SqliteValue.value) : SqliteValue.value =
    if isRealCol then
      case v of
        SqliteValue.Int n => SqliteValue.Real (Real.fromLargeInt (Int64.toLarge n))
      | _ => v
    else v

  fun makeTableDecoder (hooks : SqliteExpr.eval_hooks, tbl : S.table_info)
      : (Int64.int option * SqliteValue.value list -> SqliteValue.value vector) =
    let
      val cols = #columns tbl
      val nCols = List.length cols
      val colVec = Vector.fromList cols
      val realCols = makeRealAffinityMask tbl
      val physIndices = Vector.fromList (S.physicalColIndices tbl)
      val hasVirtualGen =
        List.exists (fn (c : S.column_info) =>
          case #generated c of SOME (_, S.GenVirtual) => true | _ => false) cols
      val defaultVals =
        Vector.tabulate (nCols, fn i =>
          let val c = Vector.sub (colVec, i)
          in
            case #defaultExpr c of
              NONE => SqliteValue.Null
            | SOME de =>
                SqliteValue.applyAffinity (#affinity c, SqliteExpr.evalDefaultExpr hooks (SOME de))
          end)
    in
      if #withoutRowid tbl then
        let
          val storageOrder = Vector.fromList (S.withoutRowidStorageOrder tbl)
          val ordLen = Vector.length storageOrder
        in
          fn (_, recVals : SqliteValue.value list) =>
            let
              val arr = Array.array (nCols, SqliteValue.Null)
              val recVec = Vector.fromList recVals
              val rLen = Vector.length recVec
              fun fill i =
                if i >= ordLen then ()
                else
                  let
                    val logIdx = Vector.sub (storageOrder, i)
                    val rawV =
                      if i < rLen then Vector.sub (recVec, i)
                      else Vector.sub (defaultVals, logIdx)
                    val v = applyColRealAffinity (Vector.sub (realCols, logIdx), rawV)
                  in
                    Array.update (arr, logIdx, v);
                    fill (i + 1)
                  end
              val () = fill 0
              val baseList = Array.foldr (fn (x, acc) => x :: acc) [] arr
              val finalList =
                if hasVirtualGen then SqliteExpr.evalGeneratedColumns hooks (tbl, NONE, baseList)
                else baseList
            in
              Vector.fromList finalList
            end
        end
      else
        fn (rowidOpt : Int64.int option, recVals : SqliteValue.value list) =>
          let
            val rowid = Option.getOpt (rowidOpt, 0)
            val recVec = Vector.fromList recVals
            val rLen = Vector.length recVec
            val baseList =
              List.tabulate (nCols, fn i =>
                let
                  val rawV =
                    if #integerPkCol tbl = SOME i then SqliteValue.Int rowid
                    else
                      case Vector.sub (physIndices, i) of
                        NONE => SqliteValue.Null
                      | SOME pi =>
                          if pi < rLen then Vector.sub (recVec, pi)
                          else Vector.sub (defaultVals, i)
                in
                  applyColRealAffinity (Vector.sub (realCols, i), rawV)
                end)
            val finalList =
              if hasVirtualGen then SqliteExpr.evalGeneratedColumns hooks (tbl, SOME rowid, baseList)
              else baseList
          in
            Vector.fromList (finalList @ [SqliteValue.Int rowid])
          end
    end

  fun makeCoveringDecoder (hooks : SqliteExpr.eval_hooks, tbl : S.table_info, idx : S.index_info)
      : (SqliteValue.value list -> SqliteValue.value vector) =
    if #withoutRowid tbl andalso #isPrimaryKey idx then
      let val tDec = makeTableDecoder (hooks, tbl)
      in fn recVals => tDec (NONE, recVals)
      end
    else
    let
      val nCols = List.length (#columns tbl)
      val realCols = makeRealAffinityMask tbl
      val idxCols = Vector.fromList (#cols idx)
      val k = Vector.length idxCols
    in
      if #withoutRowid tbl then
        let
          val pkCols = Vector.fromList (List.map #1 (S.tablePrimaryKeyCols tbl))
          val p = Vector.length pkCols
        in
          fn (idxRec : SqliteValue.value list) =>
            let
              val arr = Array.array (nCols, SqliteValue.Null)
              val rv = Vector.fromList idxRec
              val rLen = Vector.length rv
              fun fillIdx i =
                if i >= k orelse i >= rLen then ()
                else
                  (case #colIdx (Vector.sub (idxCols, i)) of
                     SOME ci =>
                       Array.update (arr, ci, applyColRealAffinity (Vector.sub (realCols, ci), Vector.sub (rv, i)))
                   | NONE => ();
                   fillIdx (i + 1))
              fun fillPk j =
                if j >= p orelse (k + j) >= rLen then ()
                else
                  let val ci = Vector.sub (pkCols, j)
                  in
                    Array.update (arr, ci, applyColRealAffinity (Vector.sub (realCols, ci), Vector.sub (rv, k + j)));
                    fillPk (j + 1)
                  end
            in
              fillIdx 0;
              fillPk 0;
              Array.vector arr
            end
        end
      else
        fn (idxRec : SqliteValue.value list) =>
          let
            val arr = Array.array (nCols + 1, SqliteValue.Null)
            val rv = Vector.fromList idxRec
            val rLen = Vector.length rv
            fun fillIdx i =
              if i >= k orelse i >= rLen then ()
              else
                (case #colIdx (Vector.sub (idxCols, i)) of
                   SOME ci =>
                     Array.update (arr, ci, applyColRealAffinity (Vector.sub (realCols, ci), Vector.sub (rv, i)))
                 | NONE => ();
                 fillIdx (i + 1))
            val rowidVal =
              if rLen > k then Vector.sub (rv, rLen - 1)
              else SqliteValue.Null
          in
            fillIdx 0;
            (case #integerPkCol tbl of
               SOME pkCi => Array.update (arr, pkCi, rowidVal)
             | NONE => ());
            Array.update (arr, nCols, rowidVal);
            Array.vector arr
          end
    end

  (* ====================================================================== *)
  (* Index Prefix Seek Comparator                                           *)
  (* ====================================================================== *)

  fun makePrefixSeekCmp (tbl : S.table_info, idx : S.index_info,
                         getColl : string -> SqliteValue.collation,
                         seekAfterRef : bool ref) : SqliteBtree.key_cmp =
    let
      val keySpecs : (SqliteValue.collation * Q.sort_order) list =
        List.map (fn (c : S.index_col_info) => (getColl (#collation c), #order c)) (#cols idx)
      val isWithoutRowidPk = (#withoutRowid tbl) andalso (#isPrimaryKey idx)
      val tailSpecs : (SqliteValue.collation * Q.sort_order) list =
        if isWithoutRowidPk then []
        else if #withoutRowid tbl then
          List.map (fn (_, ord, coll) => (getColl coll, ord)) (S.tablePrimaryKeyCols tbl)
        else
          [(SqliteValue.binaryCollation, Q.Asc)]
      val allSpecs = keySpecs @ tailSpecs
      val fullKeyLen = List.length allSpecs
      fun flipOrder LESS = GREATER
        | flipOrder GREATER = LESS
        | flipOrder EQUAL = EQUAL
      fun cmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
        let
          fun loop (xs, ys, specs, pos) =
            if pos >= fullKeyLen then EQUAL
            else
              case (xs, ys, specs) of
                ([], [], _) => EQUAL
              | ([], _, _) => LESS
              | (_, [], _) =>
                  if !seekAfterRef then LESS else GREATER
              | (x :: xr, y :: yr, (coll, dir) :: sr) =>
                  let
                    val ord0 = SqliteValue.compareWith coll (x, y)
                    val ord = case dir of Q.Asc => ord0 | Q.Desc => flipOrder ord0
                  in
                    case ord of
                      EQUAL => loop (xr, yr, sr, pos + 1)
                    | _ => ord
                  end
              | (x :: xr, y :: yr, []) =>
                  (case SqliteValue.compare (x, y) of
                     EQUAL => loop (xr, yr, [], pos + 1)
                   | ord => ord)
        in
          loop (a, b, allSpecs, 0)
        end
    in
      cmp
    end

  (* ====================================================================== *)
  (* Built-in Aggregate Accumulators                                        *)
  (* ====================================================================== *)

  fun makeBuiltinTaggedAgg
        (hooks : SqliteExpr.eval_hooks, spec : P.agg_call_spec,
         customMkOpt : (string -> (unit -> agg_acc) option) option,
         customTaggedMkOpt : (string -> (unit -> tagged_agg_acc) option) option) : tagged_agg_acc =
    let
      val distinctSeen : unit CanonTable.table option =
        if #distinct spec then SOME (CanonTable.create 16) else NONE

      fun isNewDistinct (vs : (SqliteValue.value * bool) list) : bool =
        case distinctSeen of
          NONE => true
        | SOME tbl =>
            let
              val key = Vector.fromList (List.map (fn (v, _) => canonicalizeValue ("BINARY", v)) vs)
            in
              if CanonTable.member (tbl, key) then false
              else (CanonTable.insert (tbl, key, ()); true)
            end

      fun wrapDistinct (acc : tagged_agg_acc) : tagged_agg_acc =
        case distinctSeen of
          NONE => acc
        | SOME _ =>
            {step = fn vs =>
               case vs of
                 [(v, _)] =>
                   if SqliteValue.isNull v then ()
                   else if isNewDistinct vs then (#step acc) vs
                   else ()
               | _ => if isNewDistinct vs then (#step acc) vs else (),
             final = #final acc}

      fun liftUntagged (a : agg_acc) : tagged_agg_acc =
        {step = fn vs => (#step a) (List.map #1 vs),
         final = #final a}

      val baseAcc : tagged_agg_acc =
        case #kind spec of
          P.AggCountStar =>
            let val cnt = ref (0 : Int64.int)
            in {step = fn _ => cnt := !cnt + 1,
                final = fn () => SqliteValue.Int (!cnt)}
            end
        | P.AggCount =>
            let val cnt = ref (0 : Int64.int)
            in {step = fn vs =>
                  case vs of
                    (v, _) :: _ => if SqliteValue.isNull v then () else cnt := !cnt + 1
                  | [] => (),
                final = fn () => SqliteValue.Int (!cnt)}
            end
        | P.AggSum =>
            let
              fun builtinSum () =
                let
                  val sawNonNull = ref false
                  val intSum = ref (0 : Int64.int)
                  val isReal = ref false
                  val realSum = ref 0.0
                  fun addVal v =
                    case v of
                      SqliteValue.Null => ()
                    | SqliteValue.Int i =>
                        (sawNonNull := true;
                         if !isReal then realSum := !realSum + Real.fromLargeInt (Int64.toLarge i)
                         else
                           intSum := !intSum + i
                           handle Overflow => raise ExecError "integer overflow")
                    | SqliteValue.Real r =>
                        if Real.isNan r then ()
                        else
                          (sawNonNull := true;
                           if not (!isReal) then
                             (isReal := true;
                              realSum := Real.fromLargeInt (Int64.toLarge (!intSum)) + r)
                           else realSum := !realSum + r)
                    | other =>
                        let
                          val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, other)
                        in
                          case num of
                            SqliteValue.Int _ => addVal num
                          | SqliteValue.Real _ => addVal num
                          | _ => addVal (SqliteValue.Real (SqliteValue.toReal other))
                        end
                in
                  liftUntagged
                    {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
                     final = fn () =>
                       if not (!sawNonNull) then SqliteValue.Null
                       else if !isReal then
                         if Real.isNan (!realSum) then SqliteValue.Null else SqliteValue.Real (!realSum)
                       else SqliteValue.Int (!intSum)}
                end
            in
              case customTaggedMkOpt of
                SOME mk =>
                  (case mk "sum" of
                     SOME accFn => accFn ()
                   | NONE => builtinSum ())
              | NONE =>
                  (case customMkOpt of
                     SOME mk =>
                       (case mk "sum" of
                          SOME accFn => liftUntagged (accFn ())
                        | NONE => builtinSum ())
                   | NONE => builtinSum ())
            end
        | P.AggTotal =>
            let
              val sum = ref 0.0
              fun addVal v =
                case v of
                  SqliteValue.Null => ()
                | _ =>
                    let val r = SqliteValue.toReal v
                    in if Real.isNan r then () else sum := !sum + r
                    end
            in
              {step = fn vs => (case vs of (v, _) :: _ => addVal v | [] => ()),
               final = fn () => SqliteValue.Real (!sum)}
            end
        | P.AggAvg =>
            let
              val cnt = ref (0 : Int64.int)
              val sum = ref 0.0
              fun addVal v =
                case v of
                  SqliteValue.Null => ()
                | _ =>
                    let val r = SqliteValue.toReal v
                    in if Real.isNan r then ()
                       else (cnt := !cnt + 1; sum := !sum + r)
                    end
            in
              {step = fn vs => (case vs of (v, _) :: _ => addVal v | [] => ()),
               final = fn () =>
                 if !cnt = 0 then SqliteValue.Null
                 else SqliteValue.Real (!sum / Real.fromLargeInt (Int64.toLarge (!cnt)))}
            end
        | P.AggMin =>
            let
              val best : SqliteValue.value option ref = ref NONE
              val coll = #getCollation hooks "BINARY"
            in
              {step = fn vs =>
                 case vs of
                   (v, _) :: _ =>
                     if SqliteValue.isNull v then ()
                     else
                       (case !best of
                          NONE => best := SOME v
                        | SOME b =>
                            if SqliteValue.compareWith coll (v, b) = LESS then best := SOME v
                            else ())
                 | [] => (),
               final = fn () => Option.getOpt (!best, SqliteValue.Null)}
            end
        | P.AggMax =>
            let
              val best : SqliteValue.value option ref = ref NONE
              val coll = #getCollation hooks "BINARY"
            in
              {step = fn vs =>
                 case vs of
                   (v, _) :: _ =>
                     if SqliteValue.isNull v then ()
                     else
                       (case !best of
                          NONE => best := SOME v
                        | SOME b =>
                            if SqliteValue.compareWith coll (v, b) = GREATER then best := SOME v
                            else ())
                 | [] => (),
               final = fn () => Option.getOpt (!best, SqliteValue.Null)}
            end
        | P.AggGroupConcat =>
            let
              fun builtinGroupConcat () =
                let
                  val itemsRev : string list ref = ref []
                  val sepRef = ref ","
                in
                  liftUntagged
                    {step = fn vs =>
                       (case vs of
                          [v] =>
                            if SqliteValue.isNull v then ()
                            else itemsRev := SqliteValue.toText v :: !itemsRev
                        | [v, sepV] =>
                            if SqliteValue.isNull v then ()
                            else
                              (sepRef := (if SqliteValue.isNull sepV then "" else SqliteValue.toText sepV);
                               itemsRev := SqliteValue.toText v :: !itemsRev)
                        | _ => ()),
                     final = fn () =>
                       if List.null (!itemsRev) then SqliteValue.Null
                       else SqliteValue.Text (String.concatWith (!sepRef) (List.rev (!itemsRev)))}
                end
            in
              case customTaggedMkOpt of
                SOME mk =>
                  (case mk "group_concat" of
                     SOME accFn => accFn ()
                   | NONE => builtinGroupConcat ())
              | NONE =>
                  (case customMkOpt of
                     SOME mk =>
                       (case mk "group_concat" of
                          SOME accFn => liftUntagged (accFn ())
                        | NONE => builtinGroupConcat ())
                   | NONE => builtinGroupConcat ())
            end
        | P.AggCustom fnName =>
            let
              fun toJson v =
                case v of
                  SqliteValue.Null => Json.Null
                | SqliteValue.Int i => Json.Number (SqliteValue.toText (SqliteValue.Int i))
                | SqliteValue.Real r =>
                    if Real.isNan r then Json.Null
                    else if not (Real.isFinite r) then
                      if r < 0.0 then Json.Number "-9e999" else Json.Number "9e999"
                    else Json.Number (SqliteValue.toText (SqliteValue.Real r))
                | SqliteValue.Text s => Json.String s
                | SqliteValue.Blob _ => raise ExecError "JSON cannot hold BLOB values"
              fun toJsonTagged (v : SqliteValue.value, isJson : bool) : Json.value =
                if isJson then
                  case v of
                    SqliteValue.Null => Json.Null
                  | SqliteValue.Text s => (Json.decode s handle _ => Json.String s)
                  | _ => toJson v
                else toJson v
              fun builtinJsonFallback () =
                case norm fnName of
                  "json_group_array" =>
                    let
                      val itemsRev : Json.value list ref = ref []
                    in
                      {step = fn vs =>
                         (case vs of
                            (v, isJson) :: _ => itemsRev := toJsonTagged (v, isJson) :: !itemsRev
                          | [] => ()),
                       final = fn () =>
                         SqliteValue.Text (Json.encode (Json.Array (List.rev (!itemsRev))))}
                    end
                | "json_group_object" =>
                    let
                      val pairsRev : (string * Json.value) list ref = ref []
                    in
                      {step = fn vs =>
                         (case vs of
                            [(kV, _), (vV, isJson)] =>
                              (case kV of
                                 SqliteValue.Null => ()
                               | SqliteValue.Blob _ =>
                                   raise ExecError "json_group_object() labels must be TEXT"
                               | _ => pairsRev := (SqliteValue.toText kV, toJsonTagged (vV, isJson)) :: !pairsRev)
                          | _ => ()),
                       final = fn () =>
                         SqliteValue.Text (Json.encode (Json.Object (List.rev (!pairsRev))))}
                    end
                | _ => raise ExecError ("no such aggregate function: " ^ fnName)
            in
              case customTaggedMkOpt of
                SOME mk =>
                  (case mk fnName of
                     SOME accFn => accFn ()
                   | NONE =>
                       (case customMkOpt of
                          SOME mk2 =>
                            (case mk2 fnName of
                               SOME accFn => liftUntagged (accFn ())
                             | NONE => builtinJsonFallback ())
                        | NONE => builtinJsonFallback ()))
              | NONE =>
                  (case customMkOpt of
                     SOME mk =>
                       (case mk fnName of
                          SOME accFn => liftUntagged (accFn ())
                        | NONE => builtinJsonFallback ())
                   | NONE => builtinJsonFallback ())
            end
    in
      wrapDistinct baseAcc
    end

  fun makeBuiltinAgg (hooks : SqliteExpr.eval_hooks, spec : P.agg_call_spec,
                      customMkOpt : (string -> (unit -> agg_acc) option) option) : agg_acc =
    let
      val tAcc = makeBuiltinTaggedAgg (hooks, spec, customMkOpt, NONE)
    in
      {step = fn vs => (#step tAcc) (List.map (fn v => (v, false)) vs),
       final = #final tAcc}
    end

  (* ====================================================================== *)
  (* Sort Key Comparison & Bounded TopN / External Spill Sort               *)
  (* ====================================================================== *)

  fun makeSortKeyComparator (hooks : SqliteExpr.eval_hooks, keys : P.sort_key list)
      : (SqliteValue.value vector * SqliteValue.value vector -> order) =
    let
      val keySpecs = Vector.fromList (List.map (fn (sk : P.sort_key) =>
        (#order sk,
         Option.getOpt (#nulls sk,
           case #order sk of Q.Asc => Q.NullsFirst | Q.Desc => Q.NullsLast),
         #getCollation hooks (#collation sk))) keys)
      val n = Vector.length keySpecs
      fun cmp (ka : SqliteValue.value vector, kb : SqliteValue.value vector) : order =
        let
          fun loop i =
            if i >= n then EQUAL
            else
              let
                val (ordDir, nullsOrd, coll) = Vector.sub (keySpecs, i)
                val va = Vector.sub (ka, i)
                val vb = Vector.sub (kb, i)
                val aNull = SqliteValue.isNull va
                val bNull = SqliteValue.isNull vb
                val res =
                  if aNull andalso bNull then EQUAL
                  else if aNull then
                    (case nullsOrd of Q.NullsFirst => LESS | Q.NullsLast => GREATER)
                  else if bNull then
                    (case nullsOrd of Q.NullsFirst => GREATER | Q.NullsLast => LESS)
                  else
                    let val c = SqliteValue.compareWith coll (va, vb)
                    in
                      case ordDir of
                        Q.Asc => c
                      | Q.Desc => (case c of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                    end
              in
                case res of
                  EQUAL => loop (i + 1)
                | _ => res
              end
        in
          loop 0
        end
    in
      cmp
    end

  fun writeSortSpillChunk (rows : (SqliteValue.value vector * SqliteValue.value vector) array, len : int)
      : string =
    let
      val path = OS.FileSys.tmpName ()
      val out = BinIO.openOut path
      fun writeU32 (n : int) =
        let
          val w = Word32.fromInt n
          val b0 = Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w24)))
          val b1 = Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w16)))
          val b2 = Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w8)))
          val b3 = Word8.fromLargeWord (Word32.toLarge w)
        in
          BinIO.output (out, Word8Vector.fromList [b0, b1, b2, b3])
        end
      fun writeVec (v : SqliteValue.value vector) =
        let
          val enc = SqliteFormat.encodeRecord (SqliteValue.Utf8, Vector.foldr (op ::) [] v)
        in
          writeU32 (Word8Vector.length enc);
          BinIO.output (out, enc)
        end
      fun loop i =
        if i >= len then ()
        else
          let val (keysV, rowV) = Array.sub (rows, i)
          in
            writeVec keysV;
            writeVec rowV;
            loop (i + 1)
          end
    in
      (loop 0; BinIO.closeOut out; path)
      handle ex => (BinIO.closeOut out handle _ => (); OS.FileSys.remove path handle _ => (); raise ex)
    end

  fun openSpillReader (path : string) :
      {next : unit -> (SqliteValue.value vector * SqliteValue.value vector) option,
       close : unit -> unit} =
    let
      val inp = BinIO.openIn path
      val closed = ref false
      fun readU32 () : int option =
        let val v = BinIO.inputN (inp, 4)
        in
          if Word8Vector.length v < 4 then NONE
          else
            let
              val b0 = Word8.toInt (Word8Vector.sub (v, 0))
              val b1 = Word8.toInt (Word8Vector.sub (v, 1))
              val b2 = Word8.toInt (Word8Vector.sub (v, 2))
              val b3 = Word8.toInt (Word8Vector.sub (v, 3))
            in
              SOME (b0 * 16777216 + b1 * 65536 + b2 * 256 + b3)
            end
        end
      fun readRec () : SqliteValue.value vector option =
        case readU32 () of
          NONE => NONE
        | SOME len =>
            let val bytes = BinIO.inputN (inp, len)
            in
              if Word8Vector.length bytes < len then NONE
              else SOME (Vector.fromList (SqliteFormat.decodeRecord (SqliteValue.Utf8, bytes)))
            end
      fun next () =
        if !closed then NONE
        else
          case readRec () of
            NONE => NONE
          | SOME kv =>
              (case readRec () of
                 NONE => NONE
               | SOME rv => SOME (kv, rv))
      fun close () =
        if !closed then ()
        else (closed := true;
              BinIO.closeIn inp handle _ => ();
              OS.FileSys.remove path handle _ => ())
    in
      {next = next, close = close}
    end

  (* ====================================================================== *)
  (* Volcano Pull-Cursor Instantiation                                      *)
  (* ====================================================================== *)

  fun openOpWith (ctx : exec_ctx, outerEnv : SqliteExpr.env option,
                  cteStore : cte_store,
                  mkWindowOpt : (string -> (unit -> SqliteWindow.window_acc) option) option,
                  node : P.phys_op) : cursor_impl =
    let
      fun openOp (c, oe, cs, nd) = openOpWith (c, oe, cs, mkWindowOpt, nd)
      fun checkProg () : unit =
        case #progressCheck ctx of
          NONE => ()
        | SOME f => if f () then raise ExecInterrupted else ()

      fun resolveBtree (schemaOpt : string option) : SqliteBtree.btree =
        case #btreeLookup ctx of
          SOME f => f schemaOpt
        | NONE => #btree ctx

      fun evalSubqueryFn (sel : Q.select_stmt, envOpt : SqliteExpr.env option)
          : SqliteValue.value list list =
        let
          val cat =
            case #catalogLookup ctx of
              SOME f => f NONE
            | NONE => #catalog ctx
          val vtabBestIdxOpt : P.vtab_best_index_fn option =
            case #vtabRegistry ctx of
              NONE => NONE
            | SOME reg => SOME (fn (modName, modArgs, info) =>
                case SqliteVtabRegistry.find (reg, modName) of
                  NONE => raise ExecError ("no such module: " ^ modName)
                | SOME m =>
                    let
                      val execSqlFn : SqliteVtab.exec_sql = fn _ => []
                      val vt = #connect m (execSqlFn, "main", modName, modArgs)
                      val res = #bestIndex vt info
                    in
                      #disconnect vt () handle _ => ();
                      res
                    end)
          val pCtx : P.plan_ctx =
            {catalog = cat, catalogLookup = #catalogLookup ctx,
             stat1 = [], vtabBestIndex = vtabBestIdxOpt}
          val compiled = P.compileSelect {ctx = pCtx, query = sel}
          val subCur = openOpWith (ctx, envOpt, cteStore, mkWindowOpt, #rootOp compiled)
          fun collect acc =
            (checkProg ();
             case #step subCur () of
               NONE => List.rev acc
             | SOME vec => collect (Vector.foldr (op ::) [] vec :: acc))
          val res =
            collect []
            handle ex => (#close subCur (); raise ex)
        in
          #close subCur ();
          res
        end

      val effHooks = makeExprHooks (ctx, evalSubqueryFn)
      val getColl = #getCollation effHooks

      fun evalRowPred (predOpt : Q.expr option, cols : P.out_col list, row : SqliteValue.value vector) : bool =
        case predOpt of
          NONE => true
        | SOME p =>
            let val env = buildRowEnv (cols, row, outerEnv, #caseSensitiveLike ctx, NONE)
            in SqliteExpr.isTrue effHooks env p
            end

      fun evalExprOutside (e : Q.expr) : SqliteValue.value =
        let val env = Option.getOpt (outerEnv, SqliteExpr.emptyEnv)
        in SqliteExpr.eval effHooks env e
        end

      fun evalLimitInt (e : Q.expr) : Int64.int =
        SqliteValue.toInt64 (evalExprOutside e)

      (* Open table cursor for lookup by rowid or WITHOUT ROWID PK *)
      fun openTableLookup (bt : SqliteBtree.btree, tbl : S.table_info) =
        if #withoutRowid tbl then
          let
            val pkIdx =
              case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
                SOME ix => ix
              | NONE => raise ExecError ("WITHOUT ROWID table missing primary key: " ^ #name tbl)
            val pkCmp = S.indexKeyCmp (tbl, pkIdx, getColl)
            val tCur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
               cmp = SOME pkCmp, writable = false}
            val decode = makeTableDecoder (effHooks, tbl)
          in
            (tCur, fn (pkVals : SqliteValue.value list) =>
              case SqliteBtree.seekIndex (tCur, pkVals) of
                SqliteBtree.Exact => SOME (decode (NONE, SqliteBtree.currentRecord tCur))
              | _ => NONE)
          end
        else
          let
            val tCur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            val decode = makeTableDecoder (effHooks, tbl)
          in
            (tCur, fn (keyVals : SqliteValue.value list) =>
              case keyVals of
                [SqliteValue.Int rid] =>
                  (case SqliteBtree.seekRowid (tCur, rid) of
                     SqliteBtree.Exact => SOME (decode (SOME rid, SqliteBtree.currentRecord tCur))
                   | _ => NONE)
              | _ => NONE)
          end

      fun extractTableKeyFromIndexRecord (tbl : S.table_info, idx : S.index_info,
                                          idxRec : SqliteValue.value list) : SqliteValue.value list =
        let val k = List.length (#cols idx)
        in
          if #withoutRowid tbl then List.drop (idxRec, k)
          else [List.nth (idxRec, k)]
        end

      (* Open index range cursor helper used by IndexRangeSeek and CoveringIndexScan *)
      fun openIndexRange (bt : SqliteBtree.btree, tbl : S.table_info, idx : S.index_info,
                          rangeOpt : P.index_range_spec option, dir : P.scan_dir,
                          covering : bool, residual : Q.expr option, cols : P.out_col list) : cursor_impl =
        let
          val seekAfterRef = ref false
          val cmp = makePrefixSeekCmp (tbl, idx, getColl, seekAfterRef)
          val iCur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage idx, kind = SqliteBtree.IndexTree,
             cmp = SOME cmp, writable = false}
          val isWithoutRowidPk = (#withoutRowid tbl) andalso (#isPrimaryKey idx)
          val (tCurOpt, lookupRowOpt) =
            if covering orelse isWithoutRowidPk then (NONE, NONE)
            else
              let val (tc, lf) = openTableLookup (bt, tbl)
              in (SOME tc, SOME lf)
              end
          val covDecode = makeCoveringDecoder (effHooks, tbl, idx)
          val idxColsVec = Vector.fromList (#cols idx)

          val initialized = ref false
          val doneFlag = ref false
          val scanDirRef = ref dir
          val eqValsRef : (SqliteValue.value * P.eq_kind * SqliteValue.collation) list ref = ref []
          val lowValRef : (SqliteValue.value * P.bound_kind * SqliteValue.collation) option ref = ref NONE
          val highValRef : (SqliteValue.value * P.bound_kind * SqliteValue.collation) option ref = ref NONE
          val rangeColRef : (int * Q.sort_order) option ref = ref NONE

          fun evalBound (b : P.range_bound) : (SqliteValue.value * P.bound_kind * SqliteValue.collation) option =
            let
              val v0 = evalExprOutside (#expr b)
              val v =
                case #affinity b of
                  NONE => v0
                | SOME aff => SqliteValue.applyAffinity (aff, v0)
            in
              if SqliteValue.isNull v then NONE
              else SOME (v, #kind b, getColl (#collation b))
            end

          fun init () : unit =
            (initialized := true;
             doneFlag := false;
             case rangeOpt of
               NONE =>
                 let
                   val ok =
                     if dir = P.ScanDesc then SqliteBtree.last iCur
                     else SqliteBtree.first iCur
                 in
                   if not ok then doneFlag := true else ()
                 end
             | SOME rng =>
                 let
                   val sd = if #desc rng then P.ScanDesc else P.ScanAsc
                   val () = scanDirRef := sd
                   val eqEvaluated =
                     List.map (fn (t : P.eq_key_term) =>
                       let
                         val v0 = evalExprOutside (#expr t)
                         val v =
                           case #affinity t of
                             NONE => v0
                           | SOME aff => SqliteValue.applyAffinity (aff, v0)
                       in
                         (v, #eqKind t, getColl (#collation t))
                       end) (#eqPrefix rng)
                   val eqBadNull =
                     List.exists (fn (v, ek, _) =>
                       ek = P.EqNormal andalso SqliteValue.isNull v) eqEvaluated
                 in
                   if eqBadNull then doneFlag := true
                   else
                     let
                       val lowEval =
                         case #lowBound rng of
                           NONE => (false, NONE)
                         | SOME lb =>
                             (case evalBound lb of
                                NONE => (true, NONE)
                              | SOME b => (false, SOME b))
                       val highEval =
                         case #highBound rng of
                           NONE => (false, NONE)
                         | SOME hb =>
                             (case evalBound hb of
                                NONE => (true, NONE)
                              | SOME b => (false, SOME b))
                     in
                       if #1 lowEval orelse #1 highEval then doneFlag := true
                       else
                         let
                           val () = eqValsRef := eqEvaluated
                           val () = lowValRef := #2 lowEval
                           val () = highValRef := #2 highEval
                           val eqRawVals = List.map #1 eqEvaluated
                           val () =
                             case #rangeCol rng of
                               NONE => rangeColRef := NONE
                             | SOME rc =>
                                 rangeColRef := SOME (rc, #order (Vector.sub (idxColsVec, rc)))
                           fun posAscStart () =
                             case rangeColRef of
                               ref NONE =>
                                 if List.null eqRawVals then SqliteBtree.first iCur
                                 else
                                   (seekAfterRef := false;
                                    case SqliteBtree.seekIndex (iCur, eqRawVals) of
                                      SqliteBtree.Empty => false
                                    | SqliteBtree.Exact => true
                                    | SqliteBtree.After => true
                                    | SqliteBtree.Before => SqliteBtree.next iCur)
                             | ref (SOME (_, colOrd)) =>
                                 let
                                   val startBound =
                                     case colOrd of
                                       Q.Asc => !lowValRef
                                     | Q.Desc => !highValRef
                                 in
                                   case startBound of
                                     SOME (bv, bk, _) =>
                                       let
                                         val skey = eqRawVals @ [bv]
                                         val isFull = List.length skey = List.length (#cols idx) andalso
                                                      (#withoutRowid tbl) andalso (#isPrimaryKey idx)
                                       in
                                         if bk = P.BoundIncl then
                                           (seekAfterRef := false;
                                            case SqliteBtree.seekIndex (iCur, skey) of
                                              SqliteBtree.Empty => false
                                            | SqliteBtree.Exact => true
                                            | SqliteBtree.After => true
                                            | SqliteBtree.Before => SqliteBtree.next iCur)
                                         else
                                           (seekAfterRef := true;
                                            case SqliteBtree.seekIndex (iCur, skey) of
                                              SqliteBtree.Empty => false
                                            | SqliteBtree.Exact =>
                                                if isFull then SqliteBtree.next iCur else true
                                            | SqliteBtree.After => true
                                            | SqliteBtree.Before => SqliteBtree.next iCur)
                                       end
                                   | NONE =>
                                       if colOrd = Q.Asc then
                                         (* Skip NULLs in ASC scan *)
                                         (seekAfterRef := true;
                                          case SqliteBtree.seekIndex (iCur, eqRawVals @ [SqliteValue.Null]) of
                                            SqliteBtree.Empty => false
                                          | SqliteBtree.Exact => SqliteBtree.next iCur
                                          | SqliteBtree.After => true
                                          | SqliteBtree.Before => SqliteBtree.next iCur)
                                       else if List.null eqRawVals then
                                         SqliteBtree.first iCur
                                       else
                                         (seekAfterRef := false;
                                          case SqliteBtree.seekIndex (iCur, eqRawVals) of
                                            SqliteBtree.Empty => false
                                          | SqliteBtree.Exact => true
                                          | SqliteBtree.After => true
                                          | SqliteBtree.Before => SqliteBtree.next iCur)
                                 end
                           fun posDescStart () =
                             case rangeColRef of
                               ref NONE =>
                                 if List.null eqRawVals then SqliteBtree.last iCur
                                 else
                                   (seekAfterRef := true;
                                    case SqliteBtree.seekIndex (iCur, eqRawVals) of
                                      SqliteBtree.Empty => false
                                    | SqliteBtree.Exact => true
                                    | SqliteBtree.Before => true
                                    | SqliteBtree.After => SqliteBtree.prev iCur)
                             | ref (SOME (_, colOrd)) =>
                                 let
                                   val startBound =
                                     case colOrd of
                                       Q.Asc => !highValRef
                                     | Q.Desc => !lowValRef
                                 in
                                   case startBound of
                                     SOME (bv, bk, _) =>
                                       let
                                         val skey = eqRawVals @ [bv]
                                         val isFull = List.length skey = List.length (#cols idx) andalso
                                                      (#withoutRowid tbl) andalso (#isPrimaryKey idx)
                                       in
                                         if bk = P.BoundIncl then
                                           (seekAfterRef := true;
                                            case SqliteBtree.seekIndex (iCur, skey) of
                                              SqliteBtree.Empty => false
                                            | SqliteBtree.Exact => true
                                            | SqliteBtree.Before => true
                                            | SqliteBtree.After => SqliteBtree.prev iCur)
                                         else
                                           (seekAfterRef := false;
                                            case SqliteBtree.seekIndex (iCur, skey) of
                                              SqliteBtree.Empty => false
                                            | SqliteBtree.Exact =>
                                                if isFull then SqliteBtree.prev iCur else true
                                            | SqliteBtree.Before => true
                                            | SqliteBtree.After => SqliteBtree.prev iCur)
                                       end
                                   | NONE =>
                                       if List.null eqRawVals then
                                         SqliteBtree.last iCur
                                       else
                                         (seekAfterRef := true;
                                          case SqliteBtree.seekIndex (iCur, eqRawVals) of
                                            SqliteBtree.Empty => false
                                          | SqliteBtree.Exact => true
                                          | SqliteBtree.Before => true
                                          | SqliteBtree.After => SqliteBtree.prev iCur)
                                 end
                           val ok =
                             if sd = P.ScanDesc then posDescStart () else posAscStart ()
                         in
                           if not ok then doneFlag := true else ()
                         end
                     end
                 end)

          fun advance () : bool =
            if !scanDirRef = P.ScanDesc then SqliteBtree.prev iCur
            else SqliteBtree.next iCur

          fun checkEntry (idxRec : SqliteValue.value list) : {inRange : bool, pastStop : bool} =
            let
              fun eqOk ([], _) = true
                | eqOk ((ev, _, coll) :: er, rv :: rr) =
                    SqliteValue.compareWith coll (rv, ev) = EQUAL andalso eqOk (er, rr)
                | eqOk _ = false
            in
              if not (eqOk (!eqValsRef, idxRec)) then
                {inRange = false, pastStop = true}
              else
                case !rangeColRef of
                  NONE => {inRange = true, pastStop = false}
                | SOME (rc, colOrd) =>
                    let
                      val rv = List.nth (idxRec, rc)
                    in
                      if SqliteValue.isNull rv then
                        let
                          val stopOnNull =
                            (colOrd = Q.Asc andalso !scanDirRef = P.ScanDesc) orelse
                            (colOrd = Q.Desc andalso !scanDirRef = P.ScanAsc)
                        in
                          {inRange = false, pastStop = stopOnNull}
                        end
                      else
                        let
                          val lowOk =
                            case !lowValRef of
                              NONE => true
                            | SOME (lv, lk, coll) =>
                                let val c = SqliteValue.compareWith coll (rv, lv)
                                in case lk of P.BoundIncl => c <> LESS | P.BoundExcl => c = GREATER
                                end
                          val highOk =
                            case !highValRef of
                              NONE => true
                            | SOME (hv, hk, coll) =>
                                let val c = SqliteValue.compareWith coll (rv, hv)
                                in case hk of P.BoundIncl => c <> GREATER | P.BoundExcl => c = LESS
                                end
                          val pastStop =
                            case (!scanDirRef, colOrd) of
                              (P.ScanAsc, Q.Asc) => not highOk
                            | (P.ScanDesc, Q.Desc) => not highOk
                            | (P.ScanDesc, Q.Asc) => not lowOk
                            | (P.ScanAsc, Q.Desc) => not lowOk
                        in
                          {inRange = lowOk andalso highOk, pastStop = pastStop}
                        end
                    end
            end

          fun step () : SqliteValue.value vector option =
            (if not (!initialized) then init () else ();
             let
               fun loop () =
                 (checkProg ();
                  if !doneFlag then NONE
                  else
                    let
                      val idxRec = SqliteBtree.currentRecord iCur
                      val {inRange, pastStop} = checkEntry idxRec
                    in
                      if pastStop then (doneFlag := true; NONE)
                      else if not inRange then
                        (if advance () then loop () else (doneFlag := true; NONE))
                      else
                        let
                          val rowOpt =
                            case lookupRowOpt of
                              NONE => SOME (covDecode idxRec)
                            | SOME lf => lf (extractTableKeyFromIndexRecord (tbl, idx, idxRec))
                          val hasMore = advance ()
                          val () = if not hasMore then doneFlag := true else ()
                        in
                          case rowOpt of
                            NONE => loop ()
                          | SOME row =>
                              if evalRowPred (residual, cols, row) then SOME row
                              else loop ()
                        end
                    end)
             in
               loop ()
             end)

          fun reset () : unit =
            (initialized := false; doneFlag := false)

          fun close () : unit =
            (doneFlag := true;
             SqliteBtree.closeCursor iCur handle _ => ();
             Option.app (fn tc => SqliteBtree.closeCursor tc handle _ => ()) tCurOpt)
        in
          {step = step, reset = reset, close = close}
        end
    in
      case node of
        P.Empty _ =>
          {step = fn () => NONE, reset = fn () => (), close = fn () => ()}

      | P.OneRow _ =>
          let val emitted = ref false
          in
            {step = fn () =>
               (checkProg ();
                if !emitted then NONE else (emitted := true; SOME (Vector.fromList []))),
             reset = fn () => emitted := false,
             close = fn () => ()}
          end

      | P.ValuesScan {rows, ...} =>
          let
            val pos = ref rows
          in
            {step = fn () =>
               (checkProg ();
                case !pos of
                  [] => NONE
                | r :: rest =>
                    (pos := rest;
                     SOME (Vector.fromList (List.map evalExprOutside r)))),
             reset = fn () => pos := rows,
             close = fn () => ()}
          end

      | P.TableScan {schema, table, dir, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val decode = makeTableDecoder (effHooks, table)
            val cur =
              if #withoutRowid table then
                let
                  val pkIdx =
                    case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes table) of
                      SOME ix => ix
                    | NONE => raise ExecError ("WITHOUT ROWID table missing primary key: " ^ #name table)
                in
                  SqliteBtree.openCursor
                    {tree = bt, root = #rootPage table, kind = SqliteBtree.IndexTree,
                     cmp = SOME (S.indexKeyCmp (table, pkIdx, getColl)), writable = false}
                end
              else
                SqliteBtree.openCursor
                  {tree = bt, root = #rootPage table, kind = SqliteBtree.TableTree,
                   cmp = NONE, writable = false}
            val init = ref false
            val finished = ref false
            fun start () =
              (init := true;
               finished := false;
               let
                 val ok = if dir = P.ScanDesc then SqliteBtree.last cur else SqliteBtree.first cur
               in
                 if not ok then finished := true else ()
               end)
            fun step () =
              (if not (!init) then start () else ();
               let
                 fun loop () =
                   (checkProg ();
                    if !finished then NONE
                    else
                      let
                        val row =
                          if #withoutRowid table then
                            decode (NONE, SqliteBtree.currentRecord cur)
                          else
                            decode (SOME (SqliteBtree.currentRowid cur), SqliteBtree.currentRecord cur)
                        val more =
                          if dir = P.ScanDesc then SqliteBtree.prev cur else SqliteBtree.next cur
                        val () = if not more then finished := true else ()
                      in
                        if evalRowPred (residual, cols, row) then SOME row
                        else loop ()
                      end)
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (init := false; finished := false),
             close = fn () => (finished := true; SqliteBtree.closeCursor cur handle _ => ())}
          end

      | P.RowidSeek {schema, table, keyExpr, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val decode = makeTableDecoder (effHooks, table)
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage table, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            val probed = ref false
            fun step () =
              (checkProg ();
               if !probed then NONE
               else
                 (probed := true;
                  let
                    val kv = SqliteValue.applyAffinity (SqliteValue.AffinityInteger, evalExprOutside keyExpr)
                  in
                    case kv of
                      SqliteValue.Int rid =>
                        (case SqliteBtree.seekRowid (cur, rid) of
                           SqliteBtree.Exact =>
                             let val row = decode (SOME rid, SqliteBtree.currentRecord cur)
                             in if evalRowPred (residual, cols, row) then SOME row else NONE
                             end
                         | _ => NONE)
                    | _ => NONE
                  end))
          in
            {step = step,
             reset = fn () => probed := false,
             close = fn () => SqliteBtree.closeCursor cur handle _ => ()}
          end

      | P.RowidRangeSeek {schema, table, range, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val decode = makeTableDecoder (effHooks, table)
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage table, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            val init = ref false
            val finished = ref false
            val lowOptRef : (Int64.int * P.bound_kind) option ref = ref NONE
            val highOptRef : (Int64.int * P.bound_kind) option ref = ref NONE

            fun evalRidBound (b : P.range_bound) : (Int64.int * P.bound_kind) option =
              let val v = evalExprOutside (#expr b)
              in
                if SqliteValue.isNull v then NONE
                else
                  let
                    val i64 = SqliteValue.toInt64 v
                    val iv = SqliteValue.Int i64
                    (* Adjust exclusive real bounds cleanly *)
                    val c = SqliteValue.compare (v, iv)
                  in
                    case (#kind b, c) of
                      (P.BoundExcl, GREATER) =>
                        if i64 < Option.valOf Int64.maxInt then SOME (i64 + 1, P.BoundIncl)
                        else SOME (i64, P.BoundExcl)
                    | (P.BoundExcl, LESS) =>
                        if i64 > Option.valOf Int64.minInt then SOME (i64 - 1, P.BoundIncl)
                        else SOME (i64, P.BoundExcl)
                    | _ => SOME (i64, #kind b)
                  end
              end

            fun initRange () =
              (init := true;
               finished := false;
               let
                 val lowBad =
                   case #lowBound range of
                     NONE => (lowOptRef := NONE; false)
                   | SOME lb =>
                       (case evalRidBound lb of
                          NONE => true
                        | SOME x => (lowOptRef := SOME x; false))
                 val highBad =
                   case #highBound range of
                     NONE => (highOptRef := NONE; false)
                   | SOME hb =>
                       (case evalRidBound hb of
                          NONE => true
                        | SOME x => (highOptRef := SOME x; false))
               in
                 if lowBad orelse highBad then finished := true
                 else if #desc range then
                   let
                     val ok =
                       case !highOptRef of
                         NONE => SqliteBtree.last cur
                       | SOME (hi, bk) =>
                           (case SqliteBtree.seekRowid (cur, hi) of
                              SqliteBtree.Empty => false
                            | SqliteBtree.Exact =>
                                if bk = P.BoundIncl then true else SqliteBtree.prev cur
                            | SqliteBtree.Before => true
                            | SqliteBtree.After => SqliteBtree.prev cur)
                   in
                     if not ok then finished := true else ()
                   end
                 else
                   let
                     val ok =
                       case !lowOptRef of
                         NONE => SqliteBtree.first cur
                       | SOME (lo, bk) =>
                           (case SqliteBtree.seekRowid (cur, lo) of
                              SqliteBtree.Empty => false
                            | SqliteBtree.Exact =>
                                if bk = P.BoundIncl then true else SqliteBtree.next cur
                            | SqliteBtree.After => true
                            | SqliteBtree.Before => SqliteBtree.next cur)
                   in
                     if not ok then finished := true else ()
                   end
               end)

            fun step () =
              (if not (!init) then initRange () else ();
               let
                 fun loop () =
                   (checkProg ();
                    if !finished then NONE
                    else
                      let
                        val rid = SqliteBtree.currentRowid cur
                        val lowOk =
                          case !lowOptRef of
                            NONE => true
                          | SOME (lo, P.BoundIncl) => rid >= lo
                          | SOME (lo, P.BoundExcl) => rid > lo
                        val highOk =
                          case !highOptRef of
                            NONE => true
                          | SOME (hi, P.BoundIncl) => rid <= hi
                          | SOME (hi, P.BoundExcl) => rid < hi
                        val pastStop =
                          if #desc range then not lowOk else not highOk
                      in
                        if pastStop then (finished := true; NONE)
                        else
                          let
                            val row = decode (SOME rid, SqliteBtree.currentRecord cur)
                            val more = if #desc range then SqliteBtree.prev cur else SqliteBtree.next cur
                            val () = if not more then finished := true else ()
                          in
                            if lowOk andalso highOk andalso evalRowPred (residual, cols, row) then SOME row
                            else loop ()
                          end
                      end)
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (init := false; finished := false),
             close = fn () => (finished := true; SqliteBtree.closeCursor cur handle _ => ())}
          end

      | P.RowidInSeek {schema, table, items, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val decode = makeTableDecoder (effHooks, table)
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage table, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            val init = ref false
            val remKeys : Int64.int list ref = ref []
            fun initKeys () =
              (init := true;
               let
                 val s =
                   List.foldl (fn (it, acc) =>
                     case SqliteValue.applyAffinity (SqliteValue.AffinityInteger, evalExprOutside it) of
                       SqliteValue.Int rid => Int64Set.add (acc, rid)
                     | _ => acc) Int64Set.empty items
               in
                 remKeys := Int64Set.toList s
               end)
            fun step () =
              (if not (!init) then initKeys () else ();
               let
                 fun loop () =
                   (checkProg ();
                    case !remKeys of
                      [] => NONE
                    | rid :: rest =>
                        (remKeys := rest;
                         case SqliteBtree.seekRowid (cur, rid) of
                           SqliteBtree.Exact =>
                             let val row = decode (SOME rid, SqliteBtree.currentRecord cur)
                             in if evalRowPred (residual, cols, row) then SOME row else loop ()
                             end
                         | _ => loop ()))
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (init := false; remKeys := []),
             close = fn () => SqliteBtree.closeCursor cur handle _ => ()}
          end

      | P.IndexScan {schema, table, index, dir, residual, cols, ...} =>
          openIndexRange (resolveBtree schema, table, index, NONE, dir, false, residual, cols)

      | P.IndexRangeSeek {schema, table, index, range, residual, cols, ...} =>
          openIndexRange (resolveBtree schema, table, index, SOME range,
                          if #desc range then P.ScanDesc else P.ScanAsc, false, residual, cols)

      | P.CoveringIndexScan {schema, table, index, rangeOpt, dir, residual, cols, ...} =>
          openIndexRange (resolveBtree schema, table, index, rangeOpt, dir, true, residual, cols)

      | P.IndexInSeek {schema, table, index, eqPrefix, inColPos, items, covering, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val ic = List.nth (#cols index, inColPos)
            val inAff =
              case #colIdx ic of
                SOME ci => SOME (#affinity (List.nth (#columns table, ci)))
              | NONE => NONE
            val inColl = #collation ic
            val init = ref false
            val remItems : SqliteValue.value list ref = ref []
            val curSub : cursor_impl option ref = ref NONE

            fun closeSub () =
              case !curSub of
                NONE => ()
              | SOME c => (#close c (); curSub := NONE)

            fun initIn () =
              (init := true;
               closeSub ();
               let
                 val tbl = CanonTable.create 16
                 val dedupRev = ref []
               in
                 List.app (fn it =>
                   let
                     val v0 = evalExprOutside it
                     val v =
                       case inAff of
                         NONE => v0
                       | SOME aff => SqliteValue.applyAffinity (aff, v0)
                   in
                     if SqliteValue.isNull v then ()
                     else
                       let val ck = Vector.fromList [canonicalizeValue (inColl, v)]
                       in
                         if CanonTable.member (tbl, ck) then ()
                         else (CanonTable.insert (tbl, ck, ()); dedupRev := v :: !dedupRev)
                       end
                   end) items;
                 remItems := List.rev (!dedupRev)
               end)

            fun step () =
              (if not (!init) then initIn () else ();
               let
                 fun loop () =
                   (checkProg ();
                    case !curSub of
                      SOME c =>
                        (case #step c () of
                           SOME r => SOME r
                         | NONE => (closeSub (); loop ()))
                    | NONE =>
                        (case !remItems of
                           [] => NONE
                         | v :: rest =>
                             (remItems := rest;
                              let
                                val term : P.eq_key_term =
                                  {colPos = inColPos, expr = Q.ELiteral v,
                                   eqKind = P.EqNormal, affinity = inAff, collation = inColl}
                                val rng : P.index_range_spec =
                                  {eqPrefix = eqPrefix @ [term],
                                   rangeCol = NONE, lowBound = NONE, highBound = NONE,
                                   desc = false}
                                val c = openIndexRange (bt, table, index, SOME rng, P.ScanAsc,
                                                        covering, residual, cols)
                              in
                                curSub := SOME c;
                                loop ()
                              end)))
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (closeSub (); init := false; remItems := []),
             close = fn () => (closeSub (); remItems := [])}
          end

      | P.OrUnionByRowid {schema, table, branches, residual, cols, ...} =>
          let
            val bt = resolveBtree schema
            val (tCur, lookupRow) = openTableLookup (bt, table)
            val rowidPos =
              let
                fun findR (cs, i) =
                  case cs of
                    [] => ~1
                  | (c : P.out_col) :: rest =>
                      if #isRowid c then i else findR (rest, i + 1)
              in
                case #integerPkCol table of
                  SOME pkCi => pkCi
                | NONE => findR (cols, 0)
              end
            val seen = ref Int64Set.empty
            val remBranches = ref branches
            val activeCur : cursor_impl option ref = ref NONE

            fun closeActive () =
              case !activeCur of
                NONE => ()
              | SOME c => (#close c (); activeCur := NONE)

            fun step () =
              let
                fun loop () =
                  (checkProg ();
                   case !activeCur of
                     SOME c =>
                       (case #step c () of
                          NONE => (closeActive (); loop ())
                        | SOME row =>
                            if rowidPos >= 0 andalso rowidPos < Vector.length row then
                              case Vector.sub (row, rowidPos) of
                                SqliteValue.Int rid =>
                                  if Int64Set.member (!seen, rid) then loop ()
                                  else
                                    (seen := Int64Set.add (!seen, rid);
                                     case lookupRow [SqliteValue.Int rid] of
                                       NONE => loop ()
                                     | SOME fullRow =>
                                         if evalRowPred (residual, cols, fullRow) then SOME fullRow
                                         else loop ())
                              | _ => loop ()
                            else loop ())
                   | NONE =>
                       (case !remBranches of
                          [] => NONE
                        | br :: rest =>
                            (remBranches := rest;
                             activeCur := SOME (openOp (ctx, outerEnv, cteStore, br));
                             loop ())))
              in
                loop ()
              end
          in
            {step = step,
             reset = fn () => (closeActive (); seen := Int64Set.empty; remBranches := branches),
             close = fn () => (closeActive (); SqliteBtree.closeCursor tCur handle _ => ())}
          end

      | P.VtabScan {table, args, idxNum, idxStr, argExprs, residual, cols, ...} =>
          let
            val vtOpt =
              case #vtabLookup ctx of
                SOME f => f (#name table)
              | NONE => NONE
            val vt =
              case vtOpt of
                SOME v => v
              | NONE => raise ExecError ("virtual table not connected: " ^ #name table)
            val vCur = (#openCursor vt) ()
            val init = ref false
            val finished = ref false
            val nCols = List.length (#columns table)
            val evalExprs =
              if List.null argExprs andalso not (List.null args) then args
              else argExprs
            fun start () =
              (init := true;
               finished := false;
               let
                 val argVals = List.map evalExprOutside evalExprs
               in
                 (#filter vCur) (idxNum, idxStr, argVals)
               end)
            fun step () =
              (if not (!init) then start () else ();
               let
                 fun loop () =
                   (checkProg ();
                    if !finished orelse (#eof vCur) () then (finished := true; NONE)
                    else
                      let
                        val colVals = List.tabulate (nCols, fn i => (#column vCur) i)
                        val vals =
                          if #withoutRowid table then colVals
                          else colVals @ [SqliteValue.Int ((#rowid vCur) ())]
                        val row = Vector.fromList vals
                        val () = (#next vCur) ()
                      in
                        if evalRowPred (residual, cols, row) then SOME row
                        else loop ()
                      end)
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (init := false; finished := false),
             close = fn () => (finished := true; (#close vCur) () handle _ => ())}
          end

      | P.Filter {child, pred, cols} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            fun step () =
              let
                fun loop () =
                  (checkProg ();
                   case #step ch () of
                     NONE => NONE
                   | SOME row =>
                       let val env = buildRowEnv (cols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                       in
                         if SqliteExpr.isTrue effHooks env pred then SOME row
                         else loop ()
                       end)
              in
                loop ()
              end
          in
            {step = step, reset = #reset ch, close = #close ch}
          end

      | P.Project {child, exprs, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val projExprs = Vector.fromList (List.map #1 exprs)
            val n = Vector.length projExprs
            fun step () =
              (checkProg ();
               case #step ch () of
                 NONE => NONE
               | SOME row =>
                   let
                     val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                   in
                     SOME (Vector.tabulate (n, fn i =>
                       SqliteExpr.eval effHooks env (Vector.sub (projExprs, i))))
                   end)
          in
            {step = step, reset = #reset ch, close = #close ch}
          end

      | P.NestedLoopJoin {left, right, kind, onExpr, ...} =>
          let
            val lCols = P.opCols left
            val rCols = P.opCols right
            val nLeft = List.length lCols
            val nRight = List.length rCols
            val nullLeftVec = Vector.tabulate (nLeft, fn _ => SqliteValue.Null)
            val nullRightVec = Vector.tabulate (nRight, fn _ => SqliteValue.Null)
            val combinedCols = lCols @ rCols
            val trackRight = (kind = Q.JoinRight orelse kind = Q.JoinFull)

            val lCur = openOp (ctx, outerEnv, cteStore, left)
            val rCurOpt : cursor_impl option ref = ref NONE
            val curLeftRow : SqliteValue.value vector option ref = ref NONE
            val leftMatched = ref false
            val eofLeft = ref false

            (* State used when trackRight = true (JoinRight / JoinFull) *)
            val rightBuilt = ref false
            val rightRows : SqliteValue.value vector vector ref = ref (Vector.fromList [])
            val matchedRight : bool array ref = ref (Array.fromList [])
            val rightIdx = ref 0
            val drainingRight = ref false
            val emitRightPos = ref 0

            fun closeRight () =
              case !rCurOpt of
                NONE => ()
              | SOME rc => (#close rc (); rCurOpt := NONE)

            fun concatVecs (a : SqliteValue.value vector, b : SqliteValue.value vector) =
              Vector.concat [a, b]

            fun openRightForLeft (lRow : SqliteValue.value vector) =
              let
                val lEnv = buildRowEnv (lCols, lRow, outerEnv, #caseSensitiveLike ctx, NONE)
                val rc = openOp (ctx, SOME lEnv, cteStore, right)
              in
                closeRight ();
                rCurOpt := SOME rc
              end

            fun ensureRightRows () =
              if !rightBuilt then ()
              else
                let
                  val rc = openOp (ctx, outerEnv, cteStore, right)
                  val buf = DynArray.new (32, Vector.fromList [])
                  fun pull () =
                    (checkProg ();
                     case #step rc () of
                       NONE => ()
                     | SOME r => (DynArray.push (buf, r); pull ()))
                in
                  (pull ();
                   #close rc ();
                   let val vec = Vector.tabulate (DynArray.length buf, fn i => DynArray.sub (buf, i))
                   in
                     rightRows := vec;
                     matchedRight := Array.array (Vector.length vec, false);
                     rightBuilt := true
                   end)
                  handle ex => (#close rc () handle _ => (); raise ex)
                end

            fun evalJoinOn (combined : SqliteValue.value vector) : bool =
              case onExpr of
                NONE => true
              | SOME oe =>
                  let val env = buildRowEnv (combinedCols, combined, outerEnv,
                                             #caseSensitiveLike ctx, NONE)
                  in SqliteExpr.isTrue effHooks env oe
                  end

            fun step () =
              let
                fun loopTracked () =
                  (checkProg ();
                   if not (!rightBuilt) then ensureRightRows () else ();
                   if !drainingRight then
                     let
                       val vec = !rightRows
                       val nR = Vector.length vec
                       fun drain () =
                         if !emitRightPos >= nR then NONE
                         else
                           let val i = !emitRightPos
                           in
                             emitRightPos := i + 1;
                             if not (Array.sub (!matchedRight, i)) then
                               SOME (concatVecs (nullLeftVec, Vector.sub (vec, i)))
                             else drain ()
                           end
                     in
                       drain ()
                     end
                   else
                     case !curLeftRow of
                       NONE =>
                         (case #step lCur () of
                            NONE =>
                              (eofLeft := true;
                               drainingRight := true;
                               emitRightPos := 0;
                               loopTracked ())
                          | SOME lRow =>
                              (curLeftRow := SOME lRow;
                               leftMatched := false;
                               rightIdx := 0;
                               loopTracked ()))
                     | SOME lRow =>
                         let
                           val vec = !rightRows
                           val nR = Vector.length vec
                         in
                           if !rightIdx >= nR then
                             let
                               val emitLeftNull = (kind = Q.JoinFull) andalso not (!leftMatched)
                             in
                               curLeftRow := NONE;
                               if emitLeftNull then SOME (concatVecs (lRow, nullRightVec))
                               else loopTracked ()
                             end
                           else
                             let
                               val ri = !rightIdx
                               val () = rightIdx := ri + 1
                               val rRow = Vector.sub (vec, ri)
                               val combined = concatVecs (lRow, rRow)
                             in
                               if evalJoinOn combined then
                                 (leftMatched := true;
                                  Array.update (!matchedRight, ri, true);
                                  SOME combined)
                               else loopTracked ()
                             end
                         end)

                fun loop () =
                  (checkProg ();
                   case !curLeftRow of
                     NONE =>
                       if !eofLeft then NONE
                       else
                         (case #step lCur () of
                            NONE => (eofLeft := true; closeRight (); NONE)
                          | SOME lRow =>
                              (curLeftRow := SOME lRow;
                               leftMatched := false;
                               openRightForLeft lRow;
                               loop ()))
                   | SOME lRow =>
                       (case !rCurOpt of
                          NONE => (curLeftRow := NONE; loop ())
                        | SOME rc =>
                            (case #step rc () of
                               NONE =>
                                 let val emitLeftNull = (kind = Q.JoinLeft) andalso not (!leftMatched)
                                 in
                                   curLeftRow := NONE;
                                   if emitLeftNull then SOME (concatVecs (lRow, nullRightVec))
                                   else loop ()
                                 end
                             | SOME rRow =>
                                 let
                                   val combined = concatVecs (lRow, rRow)
                                 in
                                   if evalJoinOn combined then (leftMatched := true; SOME combined)
                                   else loop ()
                                 end)))
              in
                if trackRight then loopTracked () else loop ()
              end
          in
            {step = step,
             reset = fn () =>
               (closeRight ();
                #reset lCur ();
                curLeftRow := NONE;
                eofLeft := false;
                leftMatched := false;
                rightBuilt := false;
                rightRows := Vector.fromList [];
                matchedRight := Array.fromList [];
                rightIdx := 0;
                drainingRight := false;
                emitRightPos := 0),
             close = fn () =>
               (closeRight ();
                #close lCur ();
                rightRows := Vector.fromList [];
                matchedRight := Array.fromList [])}
          end

      | P.HashJoin {left, right, kind, leftKeys, rightKeys, keyAffs, keyColls, residual, ...} =>
          let
            val lCols = P.opCols left
            val rCols = P.opCols right
            val nLeft = List.length lCols
            val nRight = List.length rCols
            val nullLeftVec = Vector.tabulate (nLeft, fn _ => SqliteValue.Null)
            val nullRightVec = Vector.tabulate (nRight, fn _ => SqliteValue.Null)
            val combinedCols = lCols @ rCols

            val lkVec = Vector.fromList leftKeys
            val rkVec = Vector.fromList rightKeys
            val affVec = Vector.fromList keyAffs
            val collVec = Vector.fromList keyColls
            val nKeys = Vector.length lkVec

            fun evalJoinKey (exprVec, cols, row) : SqliteValue.value vector option =
              let
                val env = buildRowEnv (cols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                fun build (i, acc) =
                  if i >= nKeys then SOME (Vector.fromList (List.rev acc))
                  else
                    let
                      val v0 = SqliteExpr.eval effHooks env (Vector.sub (exprVec, i))
                      val v1 =
                        case Vector.sub (affVec, i) of
                          NONE => v0
                        | SOME aff => SqliteValue.applyAffinity (aff, v0)
                    in
                      if SqliteValue.isNull v1 then NONE
                      else build (i + 1, canonicalizeValue (Vector.sub (collVec, i), v1) :: acc)
                    end
              in
                build (0, [])
              end

            val lCur = openOp (ctx, outerEnv, cteStore, left)
            val rCur = openOp (ctx, outerEnv, cteStore, right)

            type build_entry =
              {row : SqliteValue.value vector,
               matched : bool ref}

            val built = ref false
            val hashTbl : build_entry list CanonTable.table = CanonTable.create 64
            val buildEntriesRev : build_entry list ref = ref []
            val curLeftRow : SqliteValue.value vector option ref = ref NONE
            val curMatches : build_entry list ref = ref []
            val leftMatched = ref false
            val probingDone = ref false
            val unmatchedRight : build_entry list ref = ref []

            fun buildHash () =
              (built := true;
               CanonTable.clear hashTbl;
               buildEntriesRev := [];
               let
                 fun loop () =
                   (checkProg ();
                    case #step rCur () of
                      NONE => ()
                    | SOME rRow =>
                        let
                          val entry : build_entry = {row = rRow, matched = ref false}
                          val () =
                            if kind = Q.JoinRight orelse kind = Q.JoinFull then
                              buildEntriesRev := entry :: !buildEntriesRev
                            else ()
                          val () =
                            case evalJoinKey (rkVec, rCols, rRow) of
                              NONE => ()
                            | SOME kv =>
                                CanonTable.update (hashTbl, kv, fn prev =>
                                  case prev of
                                    NONE => [entry]
                                  | SOME xs => entry :: xs)
                        in
                          loop ()
                        end)
               in
                 loop ();
                 unmatchedRight := List.rev (!buildEntriesRev)
               end)

            fun step () =
              (if not (!built) then buildHash () else ();
               let
                 fun loop () =
                   (checkProg ();
                    if not (!probingDone) then
                      case !curLeftRow of
                        NONE =>
                          (case #step lCur () of
                             NONE => (probingDone := true; loop ())
                           | SOME lRow =>
                               let
                                 val ms =
                                   case evalJoinKey (lkVec, lCols, lRow) of
                                     NONE => []
                                   | SOME kv => List.rev (Option.getOpt (CanonTable.find (hashTbl, kv), []))
                               in
                                 curLeftRow := SOME lRow;
                                 curMatches := ms;
                                 leftMatched := false;
                                 loop ()
                               end)
                      | SOME lRow =>
                          (case !curMatches of
                             [] =>
                               let val emitLeftNull =
                                     (kind = Q.JoinLeft orelse kind = Q.JoinFull) andalso
                                     not (!leftMatched)
                               in
                                 curLeftRow := NONE;
                                 if emitLeftNull then SOME (Vector.concat [lRow, nullRightVec])
                                 else loop ()
                               end
                           | entry :: rest =>
                               (curMatches := rest;
                                let
                                  val combined = Vector.concat [lRow, #row entry]
                                  val ok = evalRowPred (residual, combinedCols, combined)
                                in
                                  if ok then
                                    (leftMatched := true;
                                     #matched entry := true;
                                     SOME combined)
                                  else loop ()
                                end))
                    else
                      case !unmatchedRight of
                        [] => NONE
                      | entry :: rest =>
                          (unmatchedRight := rest;
                           if not (!(#matched entry)) then
                             SOME (Vector.concat [nullLeftVec, #row entry])
                           else loop ()))
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () =>
               (#reset lCur (); #reset rCur ();
                built := false; CanonTable.clear hashTbl;
                buildEntriesRev := []; curLeftRow := NONE;
                curMatches := []; leftMatched := false;
                probingDone := false; unmatchedRight := []),
             close = fn () =>
               (CanonTable.clear hashTbl; #close lCur (); #close rCur ())}
          end

      | P.Sort {child, keys, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val keyExprs = Vector.fromList (List.map (fn (sk : P.sort_key) => #expr sk) keys)
            val nKeys = Vector.length keyExprs
            val keyCmp = makeSortKeyComparator (effHooks, keys)
            fun pairCmp ((ka, _), (kb, _)) = keyCmp (ka, kb)
            val maxInMem = Int.max (16, #maxSortRows ctx)

            val sorted : (SqliteValue.value vector * SqliteValue.value vector) array option ref = ref NONE
            val memPos = ref 0
            val spillPaths : string list ref = ref []
            val mergeReaders : {next : unit -> (SqliteValue.value vector * SqliteValue.value vector) option,
                                close : unit -> unit} list ref = ref []
            val mergeHead : (int * SqliteValue.value vector * SqliteValue.value vector) list ref = ref []
            val built = ref false

            fun closeSpills () =
              (List.app (fn r => #close r ()) (!mergeReaders);
               mergeReaders := [];
               List.app (fn p => OS.FileSys.remove p handle _ => ()) (!spillPaths);
               spillPaths := [];
               mergeHead := [])

            fun evalSortKeys (row : SqliteValue.value vector) : SqliteValue.value vector =
              let val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
              in Vector.tabulate (nKeys, fn i => SqliteExpr.eval effHooks env (Vector.sub (keyExprs, i)))
              end

            fun build () =
              (built := true;
               closeSpills ();
               sorted := NONE;
               memPos := 0;
               let
                 val buf = DynArray.new (64, (Vector.fromList [], Vector.fromList []))
                 fun flushChunk () =
                   let
                     val len = DynArray.length buf
                     val arr = Array.tabulate (len, fn i => DynArray.sub (buf, i))
                     val () = ArraySort.sort pairCmp arr
                     val path = writeSortSpillChunk (arr, len)
                   in
                     spillPaths := path :: !spillPaths;
                     DynArray.clear buf
                   end
                 fun pullAll () =
                   (checkProg ();
                    case #step ch () of
                      NONE => ()
                    | SOME row =>
                        (DynArray.push (buf, (evalSortKeys row, row));
                         if DynArray.length buf >= maxInMem then flushChunk () else ();
                         pullAll ()))
                 val () = pullAll ()
               in
                 if List.null (!spillPaths) then
                   let
                     val len = DynArray.length buf
                     val arr = Array.tabulate (len, fn i => DynArray.sub (buf, i))
                   in
                     ArraySort.sort pairCmp arr;
                     sorted := SOME arr
                   end
                 else
                   let
                     val () = if DynArray.length buf > 0 then flushChunk () else ()
                     val paths = List.rev (!spillPaths)
                     val () = spillPaths := paths
                     val readers = List.map openSpillReader paths
                     val () = mergeReaders := readers
                     fun seedRuns (rs, i, acc) =
                       case rs of
                         [] => acc
                       | r :: rest =>
                           (case #next r () of
                              NONE => seedRuns (rest, i + 1, acc)
                            | SOME (kv, rv) => seedRuns (rest, i + 1, (i, kv, rv) :: acc))
                   in
                     mergeHead := seedRuns (readers, 0, [])
                   end
               end)

            fun step () =
              (if not (!built) then build () else ();
               checkProg ();
               case !sorted of
                 SOME arr =>
                   if !memPos >= Array.length arr then NONE
                   else
                     let val (_, rv) = Array.sub (arr, !memPos)
                     in memPos := !memPos + 1; SOME rv
                     end
               | NONE =>
                   case !mergeHead of
                     [] => NONE
                   | x0 :: xr =>
                       let
                         val (bestI, bestK, bestR) =
                           List.foldl (fn ((i, k, r), (bi, bk, br)) =>
                             if keyCmp (k, bk) = LESS then (i, k, r) else (bi, bk, br)) x0 xr
                         val restHeads = List.filter (fn (i, _, _) => i <> bestI) (!mergeHead)
                         val reader = List.nth (!mergeReaders, bestI)
                       in
                         case #next reader () of
                           NONE => mergeHead := restHeads
                         | SOME (nk, nr) => mergeHead := (bestI, nk, nr) :: restHeads;
                         SOME bestR
                       end)
          in
            {step = step,
             reset = fn () => (closeSpills (); sorted := NONE; memPos := 0; built := false; #reset ch ()),
             close = fn () => (closeSpills (); sorted := NONE; #close ch ())}
          end

      | P.TopN {child, keys, limitExpr, offsetExpr, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val keyExprs = Vector.fromList (List.map (fn (sk : P.sort_key) => #expr sk) keys)
            val nKeys = Vector.length keyExprs
            val keyCmp = makeSortKeyComparator (effHooks, keys)
            fun pairCmp ((ka, _), (kb, _)) = keyCmp (ka, kb)

            val built = ref false
            val outArr : SqliteValue.value vector array ref = ref (Array.fromList [])
            val outPos = ref 0

            fun evalSortKeys (row : SqliteValue.value vector) : SqliteValue.value vector =
              let val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
              in Vector.tabulate (nKeys, fn i => SqliteExpr.eval effHooks env (Vector.sub (keyExprs, i)))
              end

            fun build () =
              (built := true;
               outPos := 0;
               let
                 val lim64 = evalLimitInt limitExpr
                 val off64 = case offsetExpr of NONE => 0 | SOME oe => Int64.max (0, evalLimitInt oe)
               in
                 if lim64 = 0 then
                   outArr := Array.fromList []
                 else if lim64 < 0 then
                   (* Negative LIMIT in SQLite means unbounded *)
                   let
                     val buf = DynArray.new (32, (Vector.fromList [], Vector.fromList []))
                     fun pullAll () =
                       (checkProg ();
                        case #step ch () of
                          NONE => ()
                        | SOME row => (DynArray.push (buf, (evalSortKeys row, row)); pullAll ()))
                     val () = pullAll ()
                     val len = DynArray.length buf
                     val arr = Array.tabulate (len, fn i => DynArray.sub (buf, i))
                     val () = ArraySort.sort pairCmp arr
                     val offInt = Int64.toInt (Int64.min (off64, Int64.fromInt len))
                     val remLen = Int.max (0, len - offInt)
                   in
                     outArr := Array.tabulate (remLen, fn i => #2 (Array.sub (arr, offInt + i)))
                   end
                 else
                   let
                     val cap64 =
                       if off64 >= 1048576 orelse lim64 >= 1048576 - off64 then 1048576
                       else lim64 + off64
                     val cap = Int64.toInt cap64
                     (* Bounded max-heap of size cap *)
                     val heap = Array.array (Int.max (1, cap), (Vector.fromList [], Vector.fromList []))
                     val sz = ref 0
                     fun siftUp i =
                       if i <= 0 then ()
                       else
                         let
                           val p = (i - 1) div 2
                           val ci = Array.sub (heap, i)
                           val cp = Array.sub (heap, p)
                         in
                           if pairCmp (ci, cp) = GREATER then
                             (Array.update (heap, i, cp);
                              Array.update (heap, p, ci);
                              siftUp p)
                           else ()
                         end
                     fun siftDown i n =
                       let
                         val l = 2 * i + 1
                         val r = 2 * i + 2
                         val best1 =
                           if l < n andalso pairCmp (Array.sub (heap, l), Array.sub (heap, i)) = GREATER then l
                           else i
                         val best =
                           if r < n andalso pairCmp (Array.sub (heap, r), Array.sub (heap, best1)) = GREATER then r
                           else best1
                       in
                         if best <> i then
                           let
                             val tmp = Array.sub (heap, i)
                           in
                             Array.update (heap, i, Array.sub (heap, best));
                             Array.update (heap, best, tmp);
                             siftDown best n
                           end
                         else ()
                       end
                     fun pull () =
                       (checkProg ();
                        case #step ch () of
                          NONE => ()
                        | SOME row =>
                            let
                              val entry = (evalSortKeys row, row)
                              val n = !sz
                            in
                              if n < cap then
                                (Array.update (heap, n, entry);
                                 sz := n + 1;
                                 siftUp n)
                              else if cap > 0 andalso pairCmp (entry, Array.sub (heap, 0)) = LESS then
                                (Array.update (heap, 0, entry);
                                 siftDown 0 cap)
                              else ();
                              pull ()
                            end)
                     val () = pull ()
                     val n = !sz
                     val kept = Array.tabulate (n, fn i => Array.sub (heap, i))
                     val () = ArraySort.sort pairCmp kept
                     val offInt = Int64.toInt (Int64.min (off64, Int64.fromInt n))
                     val remLen = Int.max (0, n - offInt)
                   in
                     outArr := Array.tabulate (remLen, fn i => #2 (Array.sub (kept, offInt + i)))
                   end
               end)

            fun step () =
              (if not (!built) then build () else ();
               checkProg ();
               if !outPos >= Array.length (!outArr) then NONE
               else
                 let val r = Array.sub (!outArr, !outPos)
                 in outPos := !outPos + 1; SOME r
                 end)
          in
            {step = step,
             reset = fn () => (built := false; outArr := Array.fromList []; outPos := 0; #reset ch ()),
             close = fn () => (outArr := Array.fromList []; #close ch ())}
          end

      | P.HashAggregate {child, groupBy, groupColls, aggs, having, postExprs, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val grpExprs = Vector.fromList groupBy
            val grpColls = Vector.fromList groupColls
            val nGrp = Vector.length grpExprs
            val hasCustomColl =
              List.exists (fn c =>
                let val u = Ascii.toUpper c
                in u <> "BINARY" andalso u <> "NOCASE" andalso u <> "RTRIM"
                end) groupColls
            val aggVec = Vector.fromList aggs
            val nAgg = Vector.length aggVec
            val postVec = Vector.fromList (List.map #1 postExprs)
            val nPost = Vector.length postVec

            type group_state =
              {repRow : SqliteValue.value vector,
               keyVals : SqliteValue.value vector,
               accs : tagged_agg_acc vector}

            val groupTbl : group_state CanonTable.table = CanonTable.create 32
            val groupsRev : group_state list ref = ref []
            val built = ref false
            val outRows : group_state list ref = ref []

            fun mkGroupState (repRow : SqliteValue.value vector, keyVals : SqliteValue.value vector) : group_state =
              {repRow = repRow,
               keyVals = keyVals,
               accs = Vector.tabulate (nAgg, fn i =>
                 makeBuiltinTaggedAgg (effHooks, Vector.sub (aggVec, i), #mkAggregate ctx, #mkAggregateWithSubtypes ctx))}

            fun stepGroup (st : group_state, env : SqliteExpr.env) : unit =
              let
                fun loop i =
                  if i >= nAgg then ()
                  else
                    let
                      val spec = Vector.sub (aggVec, i)
                      val acc = Vector.sub (#accs st, i)
                      val passFilter =
                        case #filter spec of
                          NONE => true
                        | SOME fExpr => SqliteExpr.isTrue effHooks env fExpr
                    in
                      if passFilter then
                        let val argVals = List.map (SqliteExpr.evalWithSubtypes effHooks env) (#args spec)
                        in (#step acc) argVals
                        end
                      else ();
                      loop (i + 1)
                    end
              in
                loop 0
              end

            fun build () =
              (built := true;
               CanonTable.clear groupTbl;
               groupsRev := [];
               let
                 fun keyColl i =
                   if i < Vector.length grpColls then Vector.sub (grpColls, i)
                   else "BINARY"
                 fun sameKeyCustom (kA : SqliteValue.value vector, kB : SqliteValue.value vector) : bool =
                   let
                     fun loop i =
                       if i >= nGrp then true
                       else
                         let
                           val c = keyColl i
                           val a = Vector.sub (kA, i)
                           val b = Vector.sub (kB, i)
                         in
                           if SqliteValue.isNull a andalso SqliteValue.isNull b then loop (i + 1)
                           else if SqliteValue.isNull a orelse SqliteValue.isNull b then false
                           else if SqliteValue.compareWith (getColl c) (a, b) = EQUAL then loop (i + 1)
                           else false
                         end
                   in
                     loop 0
                   end
                 fun pull () =
                   (checkProg ();
                    case #step ch () of
                      NONE => ()
                    | SOME row =>
                        let
                          val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                          val rawKey =
                            Vector.tabulate (nGrp, fn i =>
                              SqliteExpr.eval effHooks env (Vector.sub (grpExprs, i)))
                          val grpKey =
                            Vector.tabulate (nGrp, fn i =>
                              canonicalizeValue (keyColl i, Vector.sub (rawKey, i)))
                          val stOpt =
                            if not hasCustomColl then CanonTable.find (groupTbl, grpKey)
                            else List.find (fn (gs : group_state) => sameKeyCustom (#keyVals gs, rawKey)) (!groupsRev)
                          val st =
                            case stOpt of
                              SOME s => s
                            | NONE =>
                                let val s = mkGroupState (row, rawKey)
                                in if not hasCustomColl then CanonTable.insert (groupTbl, grpKey, s) else ();
                                   groupsRev := s :: !groupsRev;
                                   s
                                end
                        in
                          stepGroup (st, env);
                          pull ()
                        end)
                 val () = pull ()
               in
                 if List.null (!groupsRev) andalso nGrp = 0 then
                   let val emptyRep = Vector.tabulate (List.length inCols, fn _ => SqliteValue.Null)
                   in outRows := [mkGroupState (emptyRep, Vector.fromList [])]
                   end
                 else
                   outRows := List.rev (!groupsRev)
               end)

            fun step () =
              (if not (!built) then build () else ();
               let
                 fun loop () =
                   (checkProg ();
                    case !outRows of
                      [] => NONE
                    | st :: rest =>
                        (outRows := rest;
                         let
                           val aggVals = Vector.map (fn acc => (#final acc) ()) (#accs st)
                           val env = buildRowEnv (inCols, #repRow st, outerEnv,
                                                  #caseSensitiveLike ctx, SOME aggVals)
                           val passHaving =
                             case having of
                               NONE => true
                             | SOME h => SqliteExpr.isTrue effHooks env h
                         in
                           if passHaving then
                             SOME (Vector.tabulate (nPost, fn i =>
                               SqliteExpr.eval effHooks env (Vector.sub (postVec, i))))
                           else loop ()
                         end))
               in
                 loop ()
               end)
          in
            {step = step,
             reset = fn () => (built := false; CanonTable.clear groupTbl; groupsRev := []; outRows := []; #reset ch ()),
             close = fn () => (CanonTable.clear groupTbl; groupsRev := []; outRows := []; #close ch ())}
          end

      | P.StreamAggregate {child, groupBy, groupColls, aggs, having, postExprs, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val grpExprs = Vector.fromList groupBy
            val grpColls = Vector.fromList groupColls
            val nGrp = Vector.length grpExprs
            val aggVec = Vector.fromList aggs
            val nAgg = Vector.length aggVec
            val postVec = Vector.fromList (List.map #1 postExprs)
            val nPost = Vector.length postVec

            val curKey : SqliteValue.value vector option ref = ref NONE
            val curRep : SqliteValue.value vector option ref = ref NONE
            val curAccs : tagged_agg_acc vector option ref = ref NONE
            val pendingRow : (SqliteValue.value vector * SqliteValue.value vector) option ref = ref NONE
            val eofChild = ref false
            val emittedEmpty = ref false

            fun freshAccs () =
              Vector.tabulate (nAgg, fn i =>
                makeBuiltinTaggedAgg (effHooks, Vector.sub (aggVec, i), #mkAggregate ctx, #mkAggregateWithSubtypes ctx))

            fun evalGroupKey (env : SqliteExpr.env) : SqliteValue.value vector =
              Vector.tabulate (nGrp, fn i =>
                let
                  val coll = if i < Vector.length grpColls then Vector.sub (grpColls, i) else "BINARY"
                in
                  canonicalizeValue (coll, SqliteExpr.eval effHooks env (Vector.sub (grpExprs, i)))
                end)

            fun stepAccs (accs : tagged_agg_acc vector, env : SqliteExpr.env) : unit =
              let
                fun loop i =
                  if i >= nAgg then ()
                  else
                    let
                      val spec = Vector.sub (aggVec, i)
                      val acc = Vector.sub (accs, i)
                      val passFilter =
                        case #filter spec of
                          NONE => true
                        | SOME fExpr => SqliteExpr.isTrue effHooks env fExpr
                    in
                      if passFilter then
                        (#step acc) (List.map (SqliteExpr.evalWithSubtypes effHooks env) (#args spec))
                      else ();
                      loop (i + 1)
                    end
              in
                loop 0
              end

            fun finalizeGroup (rep : SqliteValue.value vector, accs : tagged_agg_acc vector)
                : SqliteValue.value vector option =
              let
                val aggVals = Vector.map (fn acc => (#final acc) ()) accs
                val env = buildRowEnv (inCols, rep, outerEnv, #caseSensitiveLike ctx, SOME aggVals)
                val passHaving =
                  case having of
                    NONE => true
                  | SOME h => SqliteExpr.isTrue effHooks env h
              in
                if passHaving then
                  SOME (Vector.tabulate (nPost, fn i =>
                    SqliteExpr.eval effHooks env (Vector.sub (postVec, i))))
                else NONE
              end

            fun step () =
              let
                fun loop () =
                  (checkProg ();
                   case !pendingRow of
                     SOME (gk, row) =>
                       (pendingRow := NONE;
                        let
                          val accs = freshAccs ()
                          val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                        in
                          curKey := SOME gk;
                          curRep := SOME row;
                          curAccs := SOME accs;
                          stepAccs (accs, env);
                          loop ()
                        end)
                   | NONE =>
                       if !eofChild then
                         case (!curRep, !curAccs) of
                           (SOME rep, SOME accs) =>
                             (curRep := NONE; curAccs := NONE; curKey := NONE;
                              case finalizeGroup (rep, accs) of
                                SOME out => SOME out
                              | NONE => NONE)
                         | _ =>
                             if nGrp = 0 andalso not (!emittedEmpty) then
                               let
                                 val () = emittedEmpty := true
                                 val rep = Vector.tabulate (List.length inCols, fn _ => SqliteValue.Null)
                               in
                                 finalizeGroup (rep, freshAccs ())
                               end
                             else NONE
                       else
                         case #step ch () of
                           NONE => (eofChild := true; loop ())
                         | SOME row =>
                             let
                               val env = buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
                               val gk = evalGroupKey env
                             in
                               case (!curKey, !curRep, !curAccs) of
                                 (NONE, _, _) =>
                                   let val accs = freshAccs ()
                                   in
                                     curKey := SOME gk;
                                     curRep := SOME row;
                                     curAccs := SOME accs;
                                     stepAccs (accs, env);
                                     loop ()
                                   end
                               | (SOME ck, SOME rep, SOME accs) =>
                                   if CanonKey.same (ck, gk) then
                                     (stepAccs (accs, env); loop ())
                                   else
                                     (pendingRow := SOME (gk, row);
                                      curKey := NONE; curRep := NONE; curAccs := NONE;
                                      case finalizeGroup (rep, accs) of
                                        SOME out => SOME out
                                      | NONE => loop ())
                               | _ => loop ()
                             end)
              in
                loop ()
              end
          in
            {step = step,
             reset = fn () =>
               (curKey := NONE; curRep := NONE; curAccs := NONE;
                pendingRow := NONE; eofChild := false; emittedEmpty := false; #reset ch ()),
             close = #close ch}
          end

      | P.Distinct {child, cols} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val seen : unit CanonTable.table = CanonTable.create 64
            val colls = Vector.fromList (List.map (fn (c : P.out_col) =>
              Option.getOpt (#collation c, "BINARY")) cols)
            fun canonRow (r : SqliteValue.value vector) : SqliteValue.value vector =
              Vector.tabulate (Vector.length r, fn i =>
                let val coll = if i < Vector.length colls then Vector.sub (colls, i) else "BINARY"
                in canonicalizeValue (coll, Vector.sub (r, i))
                end)
            fun step () =
              let
                fun loop () =
                  (checkProg ();
                   case #step ch () of
                     NONE => NONE
                   | SOME row =>
                       let val ck = canonRow row
                       in
                         if CanonTable.member (seen, ck) then loop ()
                         else (CanonTable.insert (seen, ck, ()); SOME row)
                       end)
              in
                loop ()
              end
          in
            {step = step,
             reset = fn () => (CanonTable.clear seen; #reset ch ()),
             close = fn () => (CanonTable.clear seen; #close ch ())}
          end

      | P.Compound {kind, left, right, cols} =>
          let
            val lCur = openOp (ctx, outerEnv, cteStore, left)
            val rCur = openOp (ctx, outerEnv, cteStore, right)
            val seen : unit CanonTable.table = CanonTable.create 64
            val rightSet : unit CanonTable.table = CanonTable.create 64
            val builtRight = ref false
            val onRight = ref false
            val colls = Vector.fromList (List.map (fn (c : P.out_col) =>
              Option.getOpt (#collation c, "BINARY")) cols)
            fun canonRow r =
              Vector.tabulate (Vector.length r, fn i =>
                let val coll = if i < Vector.length colls then Vector.sub (colls, i) else "BINARY"
                in canonicalizeValue (coll, Vector.sub (r, i))
                end)

            fun buildRightSet () =
              (builtRight := true;
               CanonTable.clear rightSet;
               let
                 fun pull () =
                   (checkProg ();
                    case #step rCur () of
                      NONE => ()
                    | SOME row => (CanonTable.insert (rightSet, canonRow row, ()); pull ()))
               in
                 pull ()
               end)

            fun step () =
              (checkProg ();
               case kind of
                 P.CompUnionAll =>
                   if not (!onRight) then
                     (case #step lCur () of
                        SOME r => SOME r
                      | NONE => (onRight := true; #step rCur ()))
                   else #step rCur ()
               | P.CompUnion =>
                   let
                     fun loop () =
                       (checkProg ();
                        let
                          val nextOpt =
                            if not (!onRight) then
                              (case #step lCur () of
                                 SOME r => SOME r
                               | NONE => (onRight := true; #step rCur ()))
                            else #step rCur ()
                        in
                          case nextOpt of
                            NONE => NONE
                          | SOME row =>
                              let val ck = canonRow row
                              in
                                if CanonTable.member (seen, ck) then loop ()
                                else (CanonTable.insert (seen, ck, ()); SOME row)
                              end
                        end)
                   in
                     loop ()
                   end
               | P.CompIntersect =>
                   (if not (!builtRight) then buildRightSet () else ();
                    let
                      fun loop () =
                        (checkProg ();
                         case #step lCur () of
                           NONE => NONE
                         | SOME row =>
                             let val ck = canonRow row
                             in
                               if CanonTable.member (rightSet, ck) andalso
                                  not (CanonTable.member (seen, ck))
                               then (CanonTable.insert (seen, ck, ()); SOME row)
                               else loop ()
                             end)
                    in
                      loop ()
                    end)
               | P.CompExcept =>
                   (if not (!builtRight) then buildRightSet () else ();
                    let
                      fun loop () =
                        (checkProg ();
                         case #step lCur () of
                           NONE => NONE
                         | SOME row =>
                             let val ck = canonRow row
                             in
                               if not (CanonTable.member (rightSet, ck)) andalso
                                  not (CanonTable.member (seen, ck))
                               then (CanonTable.insert (seen, ck, ()); SOME row)
                               else loop ()
                             end)
                    in
                      loop ()
                    end))
          in
            {step = step,
             reset = fn () =>
               (onRight := false; builtRight := false;
                CanonTable.clear seen; CanonTable.clear rightSet;
                #reset lCur (); #reset rCur ()),
             close = fn () =>
               (CanonTable.clear seen; CanonTable.clear rightSet;
                #close lCur (); #close rCur ())}
          end

      | P.LimitOffset {child, limitExpr, offsetExpr, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val init = ref false
            val remLimit : Int64.int ref = ref 0
            val remOffset : Int64.int ref = ref 0

            fun initLimits () =
              (init := true;
               remLimit := evalLimitInt limitExpr;
               remOffset := (case offsetExpr of NONE => 0 | SOME oe => Int64.max (0, evalLimitInt oe)))

            fun step () =
              (if not (!init) then initLimits () else ();
               if !remLimit = 0 then NONE
               else
                 let
                   fun skipLoop () =
                     (checkProg ();
                      if !remOffset <= 0 then #step ch ()
                      else
                        case #step ch () of
                          NONE => NONE
                        | SOME _ => (remOffset := !remOffset - 1; skipLoop ()))
                 in
                   case skipLoop () of
                     NONE => NONE
                   | SOME r =>
                       (if !remLimit > 0 then remLimit := !remLimit - 1 else ();
                        SOME r)
                 end)
          in
            {step = step,
             reset = fn () => (init := false; #reset ch ()),
             close = #close ch}
          end

      | P.CteMaterialize {name, query, body, ...} =>
          let
            val k = norm name
            val cache = DynArray.new (32, Vector.fromList [])
            val pullDone = ref false
            val qCur = openOp (ctx, outerEnv, cteStore, query)
            fun getAt (idx : int) : SqliteValue.value vector option =
              let
                fun ensure () =
                  if idx < DynArray.length cache then
                    SOME (DynArray.sub (cache, idx))
                  else if !pullDone then NONE
                  else
                    (checkProg ();
                     case #step qCur () of
                       NONE => (pullDone := true; NONE)
                     | SOME r => (DynArray.push (cache, r); ensure ()))
              in
                ensure ()
              end
            val localStore : cte_store =
              ref (StringMap.insert (!cteStore, k, CteLazy {getAt = getAt}))
            val bCur = openOp (ctx, outerEnv, localStore, body)
          in
            {step = fn () => #step bCur (),
             reset = fn () =>
               (DynArray.clear cache; pullDone := false; #reset qCur (); #reset bCur ()),
             close = fn () =>
               (DynArray.clear cache; pullDone := true; #close qCur (); #close bCur ())}
          end

      | P.RecursiveCte {name, unionAll, baseOp, stepOp, body, orderBy, limit, ...} =>
          let
            val k = norm name
            val stepWorkRef : SqliteValue.value vector list ref = ref []
            val stepStore : cte_store =
              ref (StringMap.insert (!cteStore, k, CteList stepWorkRef))
            val bCur = openOp (ctx, outerEnv, stepStore, baseOp)
            val sCur = openOp (ctx, outerEnv, stepStore, stepOp)

            val seen : unit CanonTable.table = CanonTable.create 64
            val cache = DynArray.new (32, Vector.fromList [])
            val workRev : SqliteValue.value vector list ref = ref []
            (* phase: 0 = pulling base, 1 = pulling step, 2 = done *)
            val phase = ref 0
            val pullDone = ref false
            val limitsInit = ref false
            val remLimit : Int64.int ref = ref ~1
            val remOffset : Int64.int ref = ref 0

            val pq : (SqliteValue.value vector * SqliteValue.value vector) list ref = ref []
            val pqInit = ref false
            val baseCols = P.visibleCols (P.opCols baseOp)
            val keyExprs = Vector.fromList (List.map (fn (sk : P.sort_key) => #expr sk) orderBy)
            val nKeys = Vector.length keyExprs
            val keyCmp = makeSortKeyComparator (effHooks, orderBy)

            fun evalSortKeys (row : SqliteValue.value vector) : SqliteValue.value vector =
              let val env = buildRowEnv (baseCols, row, outerEnv, #caseSensitiveLike ctx, NONE)
              in Vector.tabulate (nKeys, fn i => SqliteExpr.eval effHooks env (Vector.sub (keyExprs, i)))
              end

            fun insertPq (item as (ks, _), xs) =
              case xs of
                [] => [item]
              | (x as (xk, _)) :: xr =>
                  if keyCmp (ks, xk) = LESS then item :: xs
                  else x :: insertPq (item, xr)

            fun canonRow r = Vector.map (fn v => canonicalizeValue ("BINARY", v)) r

            fun acceptUnique (r : SqliteValue.value vector) : bool =
              if unionAll then true
              else
                let val ck = canonRow r
                in
                  if CanonTable.member (seen, ck) then false
                  else (CanonTable.insert (seen, ck, ()); true)
                end

            fun ensureLimits () =
              if !limitsInit then ()
              else
                (limitsInit := true;
                 case limit of
                   NONE => (remLimit := ~1; remOffset := 0)
                 | SOME {count, offset} =>
                     (remLimit := evalLimitInt count;
                      remOffset := (case offset of NONE => 0 | SOME oe => Int64.max (0, evalLimitInt oe))))

            fun pullNextBfs () : SqliteValue.value vector option =
              let
                fun loop () =
                  (checkProg ();
                   ensureLimits ();
                   if !remLimit = 0 then (pullDone := true; phase := 2; NONE)
                   else if !phase = 2 then (pullDone := true; NONE)
                   else if !phase = 0 then
                     (case #step bCur () of
                        SOME r =>
                          if acceptUnique r then
                            (workRev := r :: !workRev;
                             if !remOffset > 0 then (remOffset := !remOffset - 1; loop ())
                             else
                               (if !remLimit > 0 then remLimit := !remLimit - 1 else ();
                                SOME r))
                          else loop ()
                      | NONE =>
                          let val wk = List.rev (!workRev)
                          in
                            workRev := [];
                            if List.null wk then (phase := 2; pullDone := true; NONE)
                            else (stepWorkRef := wk; #reset sCur (); phase := 1; loop ())
                          end)
                   else
                     (case #step sCur () of
                        SOME r =>
                          if acceptUnique r then
                            (workRev := r :: !workRev;
                             if !remOffset > 0 then (remOffset := !remOffset - 1; loop ())
                             else
                               (if !remLimit > 0 then remLimit := !remLimit - 1 else ();
                                SOME r))
                          else loop ()
                      | NONE =>
                          let val wk = List.rev (!workRev)
                          in
                            workRev := [];
                            if List.null wk then (phase := 2; pullDone := true; NONE)
                            else (stepWorkRef := wk; #reset sCur (); loop ())
                          end))
              in
                loop ()
              end

            fun pullNextOrdered () : SqliteValue.value vector option =
              let
                fun seedBase () =
                  (pqInit := true;
                   let
                     fun pullB () =
                       (checkProg ();
                        case #step bCur () of
                          NONE => ()
                        | SOME r =>
                            (if acceptUnique r then
                               pq := insertPq ((evalSortKeys r, r), !pq)
                             else ();
                             pullB ()))
                   in
                     pullB ()
                   end)
                fun loop () =
                  (checkProg ();
                   ensureLimits ();
                   if not (!pqInit) then seedBase () else ();
                   if !remLimit = 0 then (pullDone := true; NONE)
                   else
                     case !pq of
                       [] => (pullDone := true; NONE)
                     | (_, r) :: rest =>
                         (pq := rest;
                          stepWorkRef := [r];
                          #reset sCur ();
                          let
                            fun pullChildren () =
                              (checkProg ();
                               case #step sCur () of
                                 NONE => ()
                               | SOME chR =>
                                   (if acceptUnique chR then
                                      pq := insertPq ((evalSortKeys chR, chR), !pq)
                                    else ();
                                    pullChildren ()))
                          in
                            pullChildren ()
                          end;
                          if !remOffset > 0 then (remOffset := !remOffset - 1; loop ())
                          else
                            (if !remLimit > 0 then remLimit := !remLimit - 1 else ();
                             SOME r)))
              in
                loop ()
              end

            fun getAt (idx : int) : SqliteValue.value vector option =
              let
                fun ensure () =
                  if idx < DynArray.length cache then
                    SOME (DynArray.sub (cache, idx))
                  else if !pullDone then NONE
                  else
                    let
                      val nextOpt =
                        if List.null orderBy then pullNextBfs ()
                        else pullNextOrdered ()
                    in
                      case nextOpt of
                        NONE => NONE
                      | SOME r => (DynArray.push (cache, r); ensure ())
                    end
              in
                ensure ()
              end

            val localStore : cte_store =
              ref (StringMap.insert (!cteStore, k, CteLazy {getAt = getAt}))
            val bodyCur = openOp (ctx, outerEnv, localStore, body)
          in
            {step = fn () => #step bodyCur (),
             reset = fn () =>
               (DynArray.clear cache; CanonTable.clear seen;
                stepWorkRef := []; workRev := []; phase := 0;
                pullDone := false; limitsInit := false; remLimit := ~1; remOffset := 0;
                pq := []; pqInit := false;
                #reset bCur (); #reset sCur (); #reset bodyCur ()),
             close = fn () =>
               (DynArray.clear cache; CanonTable.clear seen;
                stepWorkRef := []; workRev := []; pq := []; pullDone := true;
                #close bCur (); #close sCur (); #close bodyCur ())}
          end

      | P.CteScan {name, ...} =>
          let
            val k = norm name
            val posList : SqliteValue.value vector list option ref = ref NONE
            val posIdx = ref 0
            fun step () =
              (checkProg ();
               case StringMap.find (!cteStore, k) of
                 NONE => raise ExecError ("missing CTE state: " ^ name)
               | SOME (CteList listRef) =>
                   let
                     val xs =
                       case !posList of
                         SOME lst => lst
                       | NONE => !listRef
                   in
                     case xs of
                       [] => (posList := SOME []; NONE)
                     | r :: rest => (posList := SOME rest; SOME r)
                   end
               | SOME (CteLazy {getAt}) =>
                   let val i = !posIdx
                   in
                     case getAt i of
                       NONE => NONE
                     | SOME r => (posIdx := i + 1; SOME r)
                   end)
          in
            {step = step,
             reset = fn () => (posList := NONE; posIdx := 0),
             close = fn () => (posList := NONE; posIdx := 0)}
          end

      | P.WindowEval {child, specs, exprs, ...} =>
          let
            val ch = openOp (ctx, outerEnv, cteStore, child)
            val inCols = P.opCols child
            val projExprs = List.map #1 exprs
            val built = ref false
            val outRows : SqliteValue.value vector list ref = ref []
            val mkAggOpt : (string -> (unit -> SqliteWindow.agg_acc) option) option =
              case #mkAggregate ctx of
                NONE => NONE
              | SOME f => SOME (fn nm =>
                  case f nm of
                    NONE => NONE
                  | SOME mk => SOME (fn () =>
                      let val a = mk ()
                      in {step = #step a, final = #final a}
                      end))
            val mkAggTaggedOpt : (string -> (unit -> SqliteWindow.tagged_agg_acc) option) option =
              case #mkAggregateWithSubtypes ctx of
                NONE => NONE
              | SOME f => SOME (fn nm =>
                  case f nm of
                    NONE => NONE
                  | SOME mk => SOME (fn () =>
                      let val a = mk ()
                      in {step = #step a, final = #final a}
                      end))
            fun materialize () =
              (built := true;
               let
                 fun pullAll acc =
                   (checkProg ();
                    case #step ch () of
                      NONE => List.rev acc
                    | SOME r => pullAll (r :: acc))
                 val inRows = pullAll []
                 val winCtx : SqliteWindow.eval_ctx =
                   {hooks = effHooks,
                    mkRowEnv = fn row => buildRowEnv (inCols, row, outerEnv, #caseSensitiveLike ctx, NONE),
                    mkWindow = mkWindowOpt,
                    mkAggregate = mkAggOpt,
                    mkAggregateWithSubtypes = mkAggTaggedOpt,
                    progressCheck = checkProg}
               in
                 outRows :=
                   (SqliteWindow.evalWindowQuery
                      {ctx = winCtx,
                       namedWindows = specs,
                       exprs = projExprs,
                       rows = inRows}
                    handle SqliteWindow.WindowError msg => raise ExecError msg)
               end)
            fun step () =
              (if not (!built) then materialize () else ();
               checkProg ();
               case !outRows of
                 [] => NONE
               | r :: rest => (outRows := rest; SOME r))
          in
            {step = step,
             reset = fn () => (built := false; outRows := []; #reset ch ()),
             close = fn () => (outRows := []; #close ch ())}
          end

      | P.DmlPlan {mkCursor, ...} =>
          mkCursor ()
    end

  fun openOp (ctx : exec_ctx, outerEnv : SqliteExpr.env option,
              cteStore : cte_store, node : P.phys_op) : cursor_impl =
    openOpWith (ctx, outerEnv, cteStore, NONE, node)

  fun openPlanCursorWithWindow
        {ctx : exec_ctx,
         plan : P.compiled_plan,
         mkWindow : (string -> (unit -> SqliteWindow.window_acc) option) option} : cursor_impl =
    let
      val cteStore : cte_store = ref StringMap.empty
    in
      openOpWith (ctx, NONE, cteStore, mkWindow, #rootOp plan)
    end

  fun openPlanCursor {ctx : exec_ctx, plan : P.compiled_plan} : cursor_impl =
    openPlanCursorWithWindow {ctx = ctx, plan = plan, mkWindow = NONE}
end
