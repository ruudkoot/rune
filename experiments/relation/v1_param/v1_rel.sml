(* V1 Pure SML '97 Parametric Record Relations (Tier 1 unordered set relations
   with explicit non-empty keysets, pluggable EagerAvl/EagerHash/LazyMemo indexes,
   D6 conflict/NaN policies, full RA, DataFrame convenience, and I/O bridges). *)
structure V1Rel :> V1_REL =
struct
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

  datatype 'r rel = Rel of {
    spec : 'r spec,
    store : 'r V1Index.store
  }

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

  fun withNanGuard (f : unit -> 'a) : 'a =
    f () handle OrdHash.NaNKey => raise NaNKey

  (* ---- Column Descriptor Builders ---- *)

  structure Col =
  struct
    fun int (name : string, get : 'r -> int) : 'r col_desc = {
      name = name,
      ty = "int",
      toCell = fn r => ParityHarness.CInt (IntInf.fromInt (get r)),
      toText = fn r => SOME (Int.toString (get r)),
      toReal = SOME (fn r => SOME (Real.fromInt (get r))),
      toSql = fn r => SqliteValue.Int (Int64.fromInt (get r))
    }

    fun intOpt (name : string, get : 'r -> int option) : 'r col_desc = {
      name = name,
      ty = "int",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME n => ParityHarness.CInt (IntInf.fromInt n)),
      toText = fn r => Option.map Int.toString (get r),
      toReal = SOME (fn r => Option.map Real.fromInt (get r)),
      toSql = fn r => (case get r of NONE => SqliteValue.Null
                                   | SOME n => SqliteValue.Int (Int64.fromInt n))
    }

    fun int64 (name : string, get : 'r -> Int64.int) : 'r col_desc = {
      name = name,
      ty = "int64",
      toCell = fn r => ParityHarness.CInt (Int64.toLarge (get r)),
      toText = fn r => SOME (Int64.toString (get r)),
      toReal = SOME (fn r => SOME (Real.fromLargeInt (Int64.toLarge (get r)))),
      toSql = fn r => SqliteValue.Int (get r)
    }

    fun int64Opt (name : string, get : 'r -> Int64.int option) : 'r col_desc = {
      name = name,
      ty = "int64",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME n => ParityHarness.CInt (Int64.toLarge n)),
      toText = fn r => Option.map Int64.toString (get r),
      toReal = SOME (fn r => Option.map (Real.fromLargeInt o Int64.toLarge) (get r)),
      toSql = fn r => (case get r of NONE => SqliteValue.Null
                                   | SOME n => SqliteValue.Int n)
    }

    fun fmtReal (x : real) : string =
      #show OrdHash.realTotal x

    fun real (name : string, get : 'r -> real) : 'r col_desc = {
      name = name,
      ty = "real",
      toCell = fn r => ParityHarness.CReal (get r),
      toText = fn r => SOME (fmtReal (get r)),
      toReal = SOME (fn r => SOME (get r)),
      toSql = fn r =>
        let val x = get r
        in if Real.isNan x then SqliteValue.Null else SqliteValue.Real x end
    }

    fun realOpt (name : string, get : 'r -> real option) : 'r col_desc = {
      name = name,
      ty = "real",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME x => ParityHarness.CReal x),
      toText = fn r => Option.map fmtReal (get r),
      toReal = SOME get,
      toSql = fn r =>
        case get r of
          NONE => SqliteValue.Null
        | SOME x => if Real.isNan x then SqliteValue.Null else SqliteValue.Real x
    }

    fun bool (name : string, get : 'r -> bool) : 'r col_desc = {
      name = name,
      ty = "bool",
      toCell = fn r => ParityHarness.CBool (get r),
      toText = fn r => SOME (Bool.toString (get r)),
      toReal = NONE,
      toSql = fn r => SqliteValue.Int (if get r then Int64.fromInt 1 else Int64.fromInt 0)
    }

    fun boolOpt (name : string, get : 'r -> bool option) : 'r col_desc = {
      name = name,
      ty = "bool",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME b => ParityHarness.CBool b),
      toText = fn r => Option.map Bool.toString (get r),
      toReal = NONE,
      toSql = fn r =>
        case get r of
          NONE => SqliteValue.Null
        | SOME b => SqliteValue.Int (if b then Int64.fromInt 1 else Int64.fromInt 0)
    }

    fun string (name : string, get : 'r -> string) : 'r col_desc = {
      name = name,
      ty = "string",
      toCell = fn r => ParityHarness.CStr (get r),
      toText = fn r => SOME (get r),
      toReal = NONE,
      toSql = fn r => SqliteValue.Text (get r)
    }

    fun stringOpt (name : string, get : 'r -> string option) : 'r col_desc = {
      name = name,
      ty = "string",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME s => ParityHarness.CStr s),
      toText = get,
      toReal = NONE,
      toSql = fn r => (case get r of NONE => SqliteValue.Null
                                   | SOME s => SqliteValue.Text s)
    }

    fun date (name : string, get : 'r -> CivilDate.t) : 'r col_desc = {
      name = name,
      ty = "date",
      toCell = fn r => ParityHarness.CDate (CivilDate.toRataDie (get r)),
      toText = fn r => SOME (CalendarFormat.toIsoDate (get r)),
      toReal = NONE,
      toSql = fn r => SqliteValue.Text (CalendarFormat.toIsoDate (get r))
    }

    fun dateOpt (name : string, get : 'r -> CivilDate.t option) : 'r col_desc = {
      name = name,
      ty = "date",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull
                                    | SOME d => ParityHarness.CDate (CivilDate.toRataDie d)),
      toText = fn r => Option.map CalendarFormat.toIsoDate (get r),
      toReal = NONE,
      toSql = fn r => (case get r of NONE => SqliteValue.Null
                                   | SOME d => SqliteValue.Text (CalendarFormat.toIsoDate d))
    }

    fun custom {name : string, ty : string, show : 'r -> string option} : 'r col_desc = {
      name = name,
      ty = ty,
      toCell = fn r => (case show r of NONE => ParityHarness.CNull
                                    | SOME s => ParityHarness.CStr s),
      toText = show,
      toReal = NONE,
      toSql = fn r => (case show r of NONE => SqliteValue.Null
                                   | SOME s => SqliteValue.Text s)
    }
  end

  (* ---- Aggregates ---- *)

  structure Agg =
  struct
    type ('r, 'a) agg = 'r list -> 'a

    val count : ('r, int) agg = List.length

    fun sumInt (get : 'r -> int) : ('r, int) agg =
      List.foldl (fn (r, acc) => acc + get r) 0

    fun sumReal (get : 'r -> real) : ('r, real) agg =
      List.foldl (fn (r, acc) => acc + get r) 0.0

    fun mean (get : 'r -> real) : ('r, real) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.mean: empty group"
        | _ =>
            let
              val vec = Vector.fromList (List.map get rows)
            in
              #mean (Stats.summarize vec)
            end

    fun minBy (get : 'r -> 'a, cmp : 'a * 'a -> order) : ('r, 'a option) agg =
      fn rows =>
        case rows of
          [] => NONE
        | r0 :: rest =>
            SOME (List.foldl (fn (r, best) =>
              let val x = get r
              in if cmp (x, best) = LESS then x else best end) (get r0) rest)

    fun maxBy (get : 'r -> 'a, cmp : 'a * 'a -> order) : ('r, 'a option) agg =
      fn rows =>
        case rows of
          [] => NONE
        | r0 :: rest =>
            SOME (List.foldl (fn (r, best) =>
              let val x = get r
              in if cmp (x, best) = GREATER then x else best end) (get r0) rest)

    fun minReal (get : 'r -> real) : ('r, real option) agg =
      minBy (get, #compare OrdHash.realTotal)

    fun maxReal (get : 'r -> real) : ('r, real option) agg =
      maxBy (get, #compare OrdHash.realTotal)

    fun var (get : 'r -> real) : ('r, real) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.var: empty group"
        | _ => #variance (Stats.summarize (Vector.fromList (List.map get rows)))

    fun varPop (get : 'r -> real) : ('r, real) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.varPop: empty group"
        | [_] => 0.0
        | _ =>
            let
              val vec = Vector.fromList (List.map get rows)
              val n = Real.fromInt (Vector.length vec)
              val v = #variance (Stats.summarize vec)
            in
              v * (n - 1.0) / n
            end

    fun std (get : 'r -> real) : ('r, real) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.std: empty group"
        | _ => #sd (Stats.summarize (Vector.fromList (List.map get rows)))

    fun stdPop (get : 'r -> real) : ('r, real) agg =
      fn rows => Math.sqrt (varPop get rows)

    fun quantile (qt : Stats.quantile_type) (p : real) (get : 'r -> real) : ('r, real) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.quantile: empty group"
        | _ => Stats.quantile qt (Vector.fromList (List.map get rows), p)

    fun median (get : 'r -> real) : ('r, real) agg =
      quantile Stats.R7 0.5 get

    fun first (get : 'r -> 'a) : ('r, 'a option) agg =
      fn [] => NONE | r :: _ => SOME (get r)

    fun last (get : 'r -> 'a) : ('r, 'a option) agg =
      fn rows =>
        let
          fun go (_, []) = NONE
            | go (_, [x]) = SOME (get x)
            | go (b, _ :: xs) = go (b, xs)
        in
          go ((), rows)
        end

    fun collect (get : 'r -> 'a) : ('r, 'a list) agg =
      List.map get

    fun the (get : 'r -> 'a, eq : 'a * 'a -> bool) : ('r, 'a) agg =
      fn rows =>
        case rows of
          [] => raise EmptyRelation "Agg.the: empty group"
        | r0 :: rest =>
            let
              val v0 = get r0
              fun check [] = v0
                | check (r :: rs) =
                    if eq (v0, get r) then check rs
                    else raise KeyConflict "Agg.the: non-unique value in group"
            in
              check rest
            end

    fun fold (init : 'b) (step : 'r * 'b -> 'b) (finish : 'b -> 'a) : ('r, 'a) agg =
      fn rows => finish (List.foldl step init rows)

    fun run (a : ('r, 'a) agg) (rows : 'r list) : 'a = a rows
  end

  (* ---- Key and Spec Builders ---- *)

  fun key args = V1Index.mkKey args

  fun uniqueKey {name, get, ordHash} =
    V1Index.mkKey {name = name, unique = true, get = get, ordHash = ordHash}

  fun secondaryKey {name, unique, get, ordHash} =
    V1Index.mkKey {name = name, unique = unique, get = get, ordHash = ordHash}

  fun realKey {name, unique, get, rejectNaN} =
    V1Index.mkKey {
      name = name,
      unique = unique,
      get = get,
      ordHash = if rejectNaN then OrdHash.realStrict else OrdHash.realTotal
    }

  fun anyKey k = V1Index.anyKey k

  fun spec (s : 'r spec) : 'r spec =
    case #keys s of
      [] => raise InvalidKeySpec "V1Rel.spec: key_spec list must be non-empty"
    | pk :: _ =>
        if not (#unique pk) then
          raise InvalidKeySpec ("V1Rel.spec: primary key '" ^ #name pk ^ "' must be unique")
        else
          s

  fun simpleSpec {policy, primary, rowEqual} =
    spec {
      name = NONE,
      policy = policy,
      keys = [primary],
      rowEqual = rowEqual,
      columns = [],
      fds = []
    }

  val describeKey : (describe_row, string) key =
    uniqueKey {name = "column", get = #column, ordHash = OrdHash.string}

  fun describeSpec (policy : index_policy) : describe_row spec =
    spec {
      name = SOME "describe",
      policy = policy,
      keys = [anyKey describeKey],
      rowEqual = SOME (fn (a, b) =>
        #column a = #column b andalso #count a = #count b andalso #nullCount a = #nullCount b),
      columns = [
        Col.string ("column", #column),
        Col.int ("count", #count),
        Col.int ("nullCount", #nullCount),
        Col.realOpt ("mean", #mean),
        Col.realOpt ("std", #std),
        Col.realOpt ("min", #min),
        Col.realOpt ("q25", #q25),
        Col.realOpt ("median", #median),
        Col.realOpt ("q75", #q75),
        Col.realOpt ("max", #max)
      ],
      fds = [(["column"], ["count", "nullCount", "mean", "std", "min", "q25", "median", "q75", "max"])]
    }

  (* ---- Core Set Operations & Indexing ---- *)

  fun empty (s : 'r spec) : 'r rel =
    let
      val valid = spec s
      val (pk, secs) =
        case #keys valid of
          k :: ks => (k, ks)
        | [] => raise InvalidKeySpec "empty"
    in
      Rel {
        spec = valid,
        store = V1Index.emptyStore {policy = #policy valid, primaryKey = pk, secKeys = secs}
      }
    end

  fun size (Rel {store, ...} : 'r rel) : int =
    V1Index.storeSize store

  fun isEmpty (r : 'r rel) : bool = size r = 0

  fun specOf (Rel {spec = s, ...} : 'r rel) : 'r spec = s

  fun policyOf (Rel {spec = s, ...} : 'r rel) : index_policy = #policy s

  fun memoBuilds (Rel {store, ...} : 'r rel) : int =
    V1Index.memoBuilds store

  fun withPolicy (p : index_policy) (Rel {spec = s, store} : 'r rel) : 'r rel =
    if #policy s = p then Rel {spec = s, store = store}
    else
      Rel {
        spec = {
          name = #name s,
          policy = p,
          keys = #keys s,
          rowEqual = #rowEqual s,
          columns = #columns s,
          fds = #fds s
        },
        store = V1Index.reindex p store
      }

  fun toList (Rel {store, ...} : 'r rel) : 'r list =
    V1Index.toListRows store

  fun toSortedList (Rel {store, ...} : 'r rel) : 'r list =
    V1Index.toSortedRows store

  fun rowsMatch (s : 'r spec) (a : 'r, b : 'r) : bool =
    case #rowEqual s of
      SOME eq => eq (a, b)
    | NONE => false

  fun insert (row : 'r) (rel as Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val kExn = #extract pk row
      in
        case V1Index.findPrimaryRaw (store, kExn) of
          SOME (_, oldRow) =>
            if rowsMatch s (oldRow, row) then rel
            else
              raise KeyConflict ("KeyConflict on primary key '" ^ #name pk
                                 ^ "' = " ^ #showExn pk kExn)
        | NONE =>
            (case V1Index.checkUniqueSecCollisions (store, NONE, row) of
               SOME secName =>
                 raise KeyConflict ("KeyConflict on unique secondary key '" ^ secName ^ "'")
             | NONE =>
                 Rel {spec = s, store = V1Index.insertNew (store, row, kExn)})
      end)

  fun upsert (row : 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val kExn = #extract pk row
      in
        case V1Index.findPrimaryRaw (store, kExn) of
          SOME (oldId, oldRow) =>
            (case V1Index.checkUniqueSecCollisions (store, SOME oldId, row) of
               SOME secName =>
                 raise KeyConflict ("KeyConflict on unique secondary key '" ^ secName ^ "'")
             | NONE =>
                 Rel {spec = s, store = V1Index.replaceExisting (store, oldId, oldRow, row, kExn)})
        | NONE =>
            (case V1Index.checkUniqueSecCollisions (store, NONE, row) of
               SOME secName =>
                 raise KeyConflict ("KeyConflict on unique secondary key '" ^ secName ^ "'")
             | NONE =>
                 Rel {spec = s, store = V1Index.insertNew (store, row, kExn)})
      end)

  fun insertWith (merge : 'r * 'r -> 'r) (row : 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val kExn = #extract pk row
      in
        case V1Index.findPrimaryRaw (store, kExn) of
          NONE =>
            (case V1Index.checkUniqueSecCollisions (store, NONE, row) of
               SOME secName =>
                 raise KeyConflict ("KeyConflict on unique secondary key '" ^ secName ^ "'")
             | NONE =>
                 Rel {spec = s, store = V1Index.insertNew (store, row, kExn)})
        | SOME (oldId, oldRow) =>
            let
              val merged = merge (oldRow, row)
              val kMerged = #extract pk merged
              val () = #validateExn pk kMerged
            in
              if #compareExn pk (kExn, kMerged) = EQUAL then
                (case V1Index.checkUniqueSecCollisions (store, SOME oldId, merged) of
                   SOME secName =>
                     raise KeyConflict ("KeyConflict on unique secondary key '" ^ secName ^ "'")
                 | NONE =>
                     Rel {spec = s, store = V1Index.replaceExisting (store, oldId, oldRow, merged, kMerged)})
              else
                let
                  val removed = V1Index.removeByPrimaryKey (store, kExn)
                in
                  insert merged (Rel {spec = s, store = removed})
                end
            end
      end)

  fun singleton (s : 'r spec) (r : 'r) : 'r rel =
    insert r (empty s)

  fun fromList (s : 'r spec) (rows : 'r list) : 'r rel =
    List.foldl (fn (r, acc) => insert r acc) (empty s) rows

  fun withSpec (s : 'r spec) (rel : 'r rel) : 'r rel =
    fromList s (toList rel)

  fun member (row : 'r) (Rel {spec = s, store} : 'r rel) : bool =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val kExn = #extract pk row
      in
        case V1Index.findPrimary (store, kExn) of
          NONE => false
        | SOME old =>
            (case #rowEqual s of
               SOME eq => eq (old, row)
             | NONE => true)
      end)

  fun memberKey (k : ('r, 'k) key) (kVal : 'k) (Rel {store, ...} : 'r rel) : bool =
    withNanGuard (fn () =>
      not (null (V1Index.findOnKey (store, V1Index.anyKey k, #pack k kVal))))

  fun lookup (k : ('r, 'k) key) (kVal : 'k) (Rel {store, ...} : 'r rel) : 'r option =
    withNanGuard (fn () =>
      case V1Index.findOnKey (store, V1Index.anyKey k, #pack k kVal) of
        [] => NONE
      | [r] => SOME r
      | r :: _ =>
          if #unique k then raise KeyConflict ("lookup: multiple rows for unique key '" ^ #name k ^ "'")
          else SOME r)

  fun lookupAll (k : ('r, 'k) key) (kVal : 'k) (Rel {store, ...} : 'r rel) : 'r list =
    withNanGuard (fn () =>
      V1Index.findOnKey (store, V1Index.anyKey k, #pack k kVal))

  fun rangeLookup (k : ('r, 'k) key) (lo : 'k, hi : 'k) (Rel {store, ...} : 'r rel) : 'r list =
    withNanGuard (fn () =>
      V1Index.rangeOnKey (store, V1Index.anyKey k, #pack k lo, #pack k hi))

  fun delete (k : ('r, 'k) key) (kVal : 'k) (rel as Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
      in
        if #id k = #id pk then
          Rel {spec = s, store = V1Index.removeByPrimaryKey (store, #pack k kVal)}
        else
          let
            val matches = lookupAll k kVal rel
            val store' =
              List.foldl (fn (r, st) => V1Index.removeByPrimaryKey (st, #extract pk r)) store matches
          in
            Rel {spec = s, store = store'}
          end
      end)

  fun deleteRow (row : 'r) (rel as Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val kExn = #extract pk row
      in
        case V1Index.findPrimary (store, kExn) of
          NONE => rel
        | SOME old =>
            let
              val shouldDelete =
                case #rowEqual s of
                  SOME eq => eq (old, row)
                | NONE => true
            in
              if shouldDelete then
                Rel {spec = s, store = V1Index.removeByPrimaryKey (store, kExn)}
              else rel
            end
      end)

  fun deleteWhere (pred : 'r -> bool) (Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val store' =
          V1Index.foldRows (fn (r, st) =>
            if pred r then V1Index.removeByPrimaryKey (st, #extract pk r) else st) store store
      in
        Rel {spec = s, store = store'}
      end)

  fun update (pred : 'r -> bool) (f : 'r -> 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    let
      val rows = V1Index.toListRows store
      val updated = List.map (fn r => if pred r then f r else r) rows
    in
      fromList s updated
    end

  (* ---- Relational Algebra ---- *)

  fun select (pred : 'r -> bool) (Rel {spec = s, store} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk = #primaryKey store
        val store' =
          V1Index.foldRows (fn (r, st) =>
            if pred r then st else V1Index.removeByPrimaryKey (st, #extract pk r)) store store
      in
        Rel {spec = s, store = store'}
      end)

  fun project {spec = s2 : 'r2 spec, map : 'r1 -> 'r2} (rel : 'r1 rel) : 'r2 rel =
    fromList s2 (List.map map (toList rel))

  fun rename {spec = s2 : 'r2 spec, map : 'r1 -> 'r2} (rel : 'r1 rel) : 'r2 rel =
    fromList s2 (List.map map (toList rel))

  fun extend {spec = s2 : 'r2 spec, map : 'r1 -> 'r2} (rel : 'r1 rel) : 'r2 rel =
    fromList s2 (List.map map (toList rel))

  fun union (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    List.foldl (fn (r, acc) => insert r acc) r1 (toList r2)

  fun unionWith (merge : 'r * 'r -> 'r) (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    List.foldl (fn (r, acc) => insertWith merge r acc) r1 (toList r2)

  fun difference (r1 as Rel {spec = s1, ...} : 'r rel, r2 as Rel {store = st2, ...} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk2 = #primaryKey st2
        fun keep r =
          case V1Index.findPrimary (st2, #extract pk2 r) of
            NONE => true
          | SOME r' =>
              (case #rowEqual s1 of
                 SOME eq => not (eq (r, r'))
               | NONE => false)
      in
        select keep r1
      end)

  fun intersect (r1 as Rel {spec = s1, ...} : 'r rel, Rel {store = st2, ...} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val pk2 = #primaryKey st2
        fun keep r =
          case V1Index.findPrimary (st2, #extract pk2 r) of
            NONE => false
          | SOME r' =>
              (case #rowEqual s1 of
                 SOME eq =>
                   if eq (r, r') then true
                   else
                     raise KeyConflict ("intersect: KeyConflict on key '" ^ #name pk2 ^ "'")
               | NONE => true)
      in
        select keep r1
      end)

  fun product {spec = s3 : 'r3 spec, combine : 'r1 * 'r2 -> 'r3} (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    let
      val xs = toList r1
      val ys = toList r2
      val out =
        List.foldl (fn (x, acc) =>
          List.foldl (fn (y, acc2) => insert (combine (x, y)) acc2) acc ys)
          (empty s3) xs
    in
      out
    end

  fun equijoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key,
                spec = s3 : 'r3 spec, combine : 'r1 * 'r2 -> 'r3}
               (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    withNanGuard (fn () =>
      let
        val xs = toList r1
      in
        List.foldl (fn (x, acc) =>
          let
            val k = #get leftKey x
            val matches = lookupAll rightKey k r2
          in
            List.foldl (fn (y, acc2) => insert (combine (x, y)) acc2) acc matches
          end) (empty s3) xs
      end)

  fun naturalJoin args = equijoin args

  fun thetaJoin {pred : 'r1 * 'r2 -> bool, spec = s3 : 'r3 spec, combine : 'r1 * 'r2 -> 'r3}
                (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    let
      val xs = toList r1
      val ys = toList r2
    in
      List.foldl (fn (x, acc) =>
        List.foldl (fn (y, acc2) =>
          if pred (x, y) then insert (combine (x, y)) acc2 else acc2) acc ys)
        (empty s3) xs
    end

  fun semijoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key}
               (r1 : 'r1 rel, r2 : 'r2 rel) : 'r1 rel =
    select (fn x => memberKey rightKey (#get leftKey x) r2) r1

  fun antijoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key}
               (r1 : 'r1 rel, r2 : 'r2 rel) : 'r1 rel =
    select (fn x => not (memberKey rightKey (#get leftKey x) r2)) r1

  fun leftJoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key,
                spec = s3 : 'r3 spec, combine : 'r1 * 'r2 option -> 'r3}
               (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    withNanGuard (fn () =>
      List.foldl (fn (x, acc) =>
        let
          val k = #get leftKey x
          val matches = lookupAll rightKey k r2
        in
          case matches of
            [] => insert (combine (x, NONE)) acc
          | _ => List.foldl (fn (y, acc2) => insert (combine (x, SOME y)) acc2) acc matches
        end) (empty s3) (toList r1))

  fun rightJoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key,
                 spec = s3 : 'r3 spec, combine : 'r1 option * 'r2 -> 'r3}
                (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    withNanGuard (fn () =>
      List.foldl (fn (y, acc) =>
        let
          val k = #get rightKey y
          val matches = lookupAll leftKey k r1
        in
          case matches of
            [] => insert (combine (NONE, y)) acc
          | _ => List.foldl (fn (x, acc2) => insert (combine (SOME x, y)) acc2) acc matches
        end) (empty s3) (toList r2))

  fun fullJoin {leftKey : ('r1, 'k) key, rightKey : ('r2, 'k) key,
                spec = s3 : 'r3 spec, combine : 'r1 option * 'r2 option -> 'r3}
               (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    withNanGuard (fn () =>
      let
        val leftPart =
          leftJoin {
            leftKey = leftKey,
            rightKey = rightKey,
            spec = s3,
            combine = combine o (fn (x, oy) => (SOME x, oy))
          } (r1, r2)
        val rightOnly =
          List.foldl (fn (y, acc) =>
            let
              val k = #get rightKey y
            in
              if memberKey leftKey k r1 then acc
              else insert (combine (NONE, SOME y)) acc
            end) leftPart (toList r2)
      in
        rightOnly
      end)

  fun groupRowsBy (get : 'r -> 'k, oh : 'k OrdHash.t) (rows : 'r list) : ('k * 'r list) list =
    withNanGuard (fn () =>
      let
        val cmp = #compare oh
        val hash = #hash oh
        val eq = fn (a, b) => cmp (a, b) = EQUAL
        fun step (r, (map, keysRev)) =
          let
            val k = get r
            val _ = hash k
            val _ = cmp (k, k)
          in
            case V1Index.hashFind (eq, hash) (map, k) of
              NONE =>
                (V1Index.hashInsertWith (eq, hash) (fn (_, x) => x) (map, k, [r]), k :: keysRev)
            | SOME _ =>
                (V1Index.hashInsertWith (eq, hash)
                   (fn (SOME xs, [nr]) => nr :: xs | (_, x) => x)
                   (map, k, [r]),
                 keysRev)
          end
        val (map, keysRev) = List.foldl step (V1Index.emptyHashMap, []) rows
      in
        List.map (fn k =>
          case V1Index.hashFind (eq, hash) (map, k) of
            SOME rs => (k, List.rev rs)
          | NONE => (k, [])) (List.rev keysRev)
      end)

  fun divide {divisorKey : ('r2, 'k) key,
              dividendDivisorKey : ('r1, 'k) key,
              quotientKey : ('r1, 'q) key,
              quotientOrdHash : 'q OrdHash.t,
              spec = s3 : 'r3 spec,
              makeRow : 'q -> 'r3}
             (dividend : 'r1 rel, divisor : 'r2 rel) : 'r3 rel =
    withNanGuard (fn () =>
      let
        val dOh = #ordHash divisorKey
        val dCmp = #compare dOh
        val dHash = #hash dOh
        val dEq = fn (a, b) => dCmp (a, b) = EQUAL
        val divSet =
          List.foldl (fn (r, m) =>
            let
              val k = #get divisorKey r
              val _ = dHash k
              val _ = dCmp (k, k)
            in
              V1Index.hashInsertWith (dEq, dHash) (fn (_, x) => x) (m, k, ())
            end) V1Index.emptyHashMap (toList divisor)
        val divCount = V1Index.hashSize divSet
        val groups = groupRowsBy (#get quotientKey, quotientOrdHash) (toList dividend)
        fun matchesAll (rs : 'r1 list) : bool =
          let
            val seen =
              List.foldl (fn (r, m) =>
                let
                  val dk = #get dividendDivisorKey r
                in
                  case V1Index.hashFind (dEq, dHash) (divSet, dk) of
                    SOME () => V1Index.hashInsertWith (dEq, dHash) (fn (_, x) => x) (m, dk, ())
                  | NONE => m
                end) V1Index.emptyHashMap rs
          in
            V1Index.hashSize seen = divCount
          end
      in
        List.foldl (fn ((q, rs), acc) =>
          if matchesAll rs then insert (makeRow q) acc else acc) (empty s3) groups
      end)

  fun groupBy {get : 'r1 -> 'k, ordHash : 'k OrdHash.t, spec = s2 : 'r2 spec, build : 'k * 'r1 list -> 'r2}
              (rel : 'r1 rel) : 'r2 rel =
    let
      val groups = groupRowsBy (get, ordHash) (toSortedList rel)
    in
      fromList s2 (List.map build groups)
    end

  fun groupByKey {key = k : ('r1, 'k) key, spec = s2 : 'r2 spec, build : 'k * 'r1 list -> 'r2}
                 (rel : 'r1 rel) : 'r2 rel =
    groupBy {get = #get k, ordHash = #ordHash k, spec = s2, build = build} rel

  fun groupByAll {spec = s2 : 'r2 spec, build : 'r1 list -> 'r2} (rel : 'r1 rel) : 'r2 rel =
    singleton s2 (build (toSortedList rel))

  (* ---- DataFrame Convenience ---- *)

  fun describe (rel as Rel {spec = s, ...} : 'r rel) : describe_row rel =
    let
      val rows = toSortedList rel
      val dSpec = describeSpec (#policy s)
      fun summarizeCol (c : 'r col_desc) : describe_row option =
        case #toReal c of
          NONE => NONE
        | SOME getR =>
            let
              fun collect ([], nulls, valsRev) = (nulls, List.rev valsRev)
                | collect (r :: rest, nulls, valsRev) =
                    case getR r of
                      NONE => collect (rest, nulls + 1, valsRev)
                    | SOME x =>
                        if Real.isFinite x then collect (rest, nulls, x :: valsRev)
                        else collect (rest, nulls + 1, valsRev)
              val (nulls, vals) = collect (rows, 0, [])
              val n = List.length vals
            in
              if n = 0 then
                SOME {
                  column = #name c,
                  count = 0,
                  nullCount = nulls,
                  mean = NONE,
                  std = NONE,
                  min = NONE,
                  q25 = NONE,
                  median = NONE,
                  q75 = NONE,
                  max = NONE
                }
              else
                let
                  val st = Stats.summarize (Vector.fromList vals)
                in
                  SOME {
                    column = #name c,
                    count = #n st,
                    nullCount = nulls,
                    mean = SOME (#mean st),
                    std = SOME (#sd st),
                    min = SOME (#min st),
                    q25 = SOME (#q25 st),
                    median = SOME (#median st),
                    q75 = SOME (#q75 st),
                    max = SOME (#max st)
                  }
                end
            end
      val descRows = List.mapPartial summarizeCol (#columns s)
    in
      fromList dSpec descRows
    end

  fun sampleList {n : int, seed : Word64.word, replace : bool} (rel : 'r rel) : 'r list =
    if n < 0 then raise SizeMismatch "V1Rel.sample: negative sample size"
    else
      let
        val vec = Vector.fromList (toSortedList rel)
        val total = Vector.length vec
      in
        if total = 0 orelse n = 0 then []
        else if replace then
          let
            val g0 = Random.fromSeed seed
            fun go (i, g, acc) =
              if i >= n then List.rev acc
              else
                let val (idx, g') = Random.int (0, total - 1) g
                in go (i + 1, g', Vector.sub (vec, idx) :: acc) end
          in
            go (0, g0, [])
          end
        else
          let
            val k = Int.min (n, total)
            val arr = Array.tabulate (total, fn i => Vector.sub (vec, i))
            val g0 = Random.fromSeed seed
            fun shuffle (i, g, acc) =
              if i >= k then List.rev acc
              else
                let
                  val (j, g') = Random.int (i, total - 1) g
                  val tmp = Array.sub (arr, i)
                  val picked = Array.sub (arr, j)
                in
                  Array.update (arr, j, tmp);
                  Array.update (arr, i, picked);
                  shuffle (i + 1, g', picked :: acc)
                end
          in
            shuffle (0, g0, [])
          end
      end

  fun sample args (rel as Rel {spec = s, ...} : 'r rel) : 'r rel =
    fromList s (sampleList args rel)

  fun pivot {rowKey : ('r1, 'k) key,
             colKey : 'r1 -> 'c,
             colOrdHash : 'c OrdHash.t,
             agg : 'r1 list -> 'v,
             spec = s2 : 'r2 spec,
             build : 'k * ('c -> 'v option) -> 'r2}
            (rel : 'r1 rel) : 'r2 rel =
    withNanGuard (fn () =>
      let
        val cCmp = #compare colOrdHash
        val cHash = #hash colOrdHash
        val cEq = fn (a, b) => cCmp (a, b) = EQUAL
        val rowGroups = groupRowsBy (#get rowKey, #ordHash rowKey) (toSortedList rel)
        fun buildRow (rk, rs) =
          let
            val colGroups = groupRowsBy (colKey, colOrdHash) rs
            val colMap =
              List.foldl (fn ((ck, crs), m) =>
                V1Index.hashInsertWith (cEq, cHash) (fn (_, x) => x) (m, ck, agg crs))
                V1Index.emptyHashMap colGroups
            fun getter c = V1Index.hashFind (cEq, cHash) (colMap, c)
          in
            build (rk, getter)
          end
      in
        fromList s2 (List.map buildRow rowGroups)
      end)

  fun melt {spec = s2 : 'r2 spec, unpivot : 'r1 -> 'r2 list} (rel : 'r1 rel) : 'r2 rel =
    fromList s2 (List.concat (List.map unpivot (toList rel)))

  fun explode {items : 'r1 -> 'a list, spec = s2 : 'r2 spec, makeRow : 'r1 * 'a -> 'r2}
              (rel : 'r1 rel) : 'r2 rel =
    let
      val rows =
        List.concat (List.map (fn r => List.map (fn item => makeRow (r, item)) (items r)) (toList rel))
    in
      fromList s2 rows
    end

  fun concat (rels : 'r rel list) : 'r rel =
    case rels of
      [] => raise EmptyRelation "V1Rel.concat: empty relation list"
    | r0 :: rest => List.foldl (fn (r, acc) => union (acc, r)) r0 rest

  fun concatWith (s : 'r spec) (rels : 'r rel list) : 'r rel =
    List.foldl (fn (r, acc) => union (acc, r)) (empty s) rels

  fun vstack (r1 : 'r rel, r2 : 'r rel) : 'r rel = union (r1, r2)

  fun hstack {spec = s3 : 'r3 spec, combine : 'r1 * 'r2 -> 'r3} (r1 : 'r1 rel, r2 : 'r2 rel) : 'r3 rel =
    if size r1 <> size r2 then
      raise SizeMismatch ("V1Rel.hstack: size mismatch (" ^ Int.toString (size r1)
                          ^ " vs " ^ Int.toString (size r2) ^ ")")
    else
      fromList s3 (ListPair.map combine (toSortedList r1, toSortedList r2))

  fun dropDuplicatesBy {get : 'r -> 'k, ordHash : 'k OrdHash.t, keep : keep_mode}
                       (rel as Rel {spec = s, ...} : 'r rel) : 'r rel =
    withNanGuard (fn () =>
      let
        val rows = toSortedList rel
        val ordered = case keep of KeepFirst => rows | KeepLast => List.rev rows
        val cmp = #compare ordHash
        val hash = #hash ordHash
        val eq = fn (a, b) => cmp (a, b) = EQUAL
        fun step (r, (seen, acc)) =
          let
            val k = get r
            val _ = hash k
            val _ = cmp (k, k)
          in
            case V1Index.hashFind (eq, hash) (seen, k) of
              SOME () => (seen, acc)
            | NONE =>
                (V1Index.hashInsertWith (eq, hash) (fn (_, x) => x) (seen, k, ()), r :: acc)
          end
        val (_, keptRev) = List.foldl step (V1Index.emptyHashMap, []) ordered
      in
        fromList s (List.rev keptRev)
      end)

  fun dropDuplicates {by : ('r, 'k) key, keep : keep_mode} (rel : 'r rel) : 'r rel =
    dropDuplicatesBy {get = #get by, ordHash = #ordHash by, keep = keep} rel

  fun fillMissing (f : 'r -> 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    fromList s (List.map f (V1Index.toListRows store))

  fun fillMissingWith (f : 'r rel -> 'r -> 'r) (rel as Rel {spec = s, ...} : 'r rel) : 'r rel =
    let val step = f rel
    in fromList s (List.map step (toList rel)) end

  fun dropMissing (isComplete : 'r -> bool) (rel : 'r rel) : 'r rel =
    select isComplete rel

  (* ---- I/O, Formatting, REPL, and Canonical Parity ---- *)

  fun fromCsv {config : Csv.config, spec = s : 'r spec, parseRow : string list * string list -> 'r}
              (csvText : string) : 'r rel =
    let
      val tab = Csv.parseString config csvText
      val headers = #headers tab
    in
      fromList s (List.map (fn row => parseRow (headers, row)) (#rows tab))
    end

  fun fromCsvFile {config : Csv.config, spec = s : 'r spec, parseRow : string list * string list -> 'r}
                  (path : string) : 'r rel =
    let
      val tab = Csv.parseFile config path
      val headers = #headers tab
    in
      fromList s (List.map (fn row => parseRow (headers, row)) (#rows tab))
    end

  fun requireColumns (s : 'r spec, who : string) : 'r col_desc list =
    case #columns s of
      [] => raise MissingColumn (who ^ ": relation spec has no column descriptors")
    | cols => cols

  fun toCsvTable (config : Csv.config) (rel as Rel {spec = s, ...} : 'r rel) : Csv.table =
    let
      val cols = requireColumns (s, "toCsv")
      val missingTok =
        case #missingTokens config of
          tok :: _ => tok
        | [] => ""
      val headers = List.map #name cols
      val rows =
        List.map (fn r =>
          List.map (fn c =>
            case #toText c r of
              NONE => missingTok
            | SOME txt => txt) cols) (toSortedList rel)
    in
      {headers = headers, rows = rows}
    end

  fun toCsv (config : Csv.config) (rel : 'r rel) : string =
    Csv.writeString config (toCsvTable config rel)

  fun writeCsv (config : Csv.config) (path : string) (rel : 'r rel) : unit =
    Csv.writeFile config path (toCsvTable config rel)

  fun fromJson {spec = s : 'r spec, parseRow : Json.value list -> 'r} (v : Json.value) : 'r rel =
    let
      val tab =
        case v of
          Json.Array _ => JsonBridge.fromJsonObjects v
        | _ => JsonBridge.fromJsonTable v
    in
      fromList s (List.map parseRow (#rows tab))
    end

  fun fromJsonString {spec = s : 'r spec, parseRow : Json.value list -> 'r} (txt : string) : 'r rel =
    fromJson {spec = s, parseRow = parseRow} (Json.decode txt)

  fun toJson (rel as Rel {spec = s, ...} : 'r rel) : Json.value =
    let
      val cols = requireColumns (s, "toJson")
      val tab : JsonBridge.tabular = {
        columns = List.map (fn c => (#name c, #ty c)) cols,
        rows = List.map (fn r =>
          List.map (fn c => ParityHarness.cellToJson (#toCell c r)) cols) (toSortedList rel)
      }
    in
      JsonBridge.toJsonTable tab
    end

  fun toJsonString (rel : 'r rel) : string =
    Json.encode (toJson rel)

  fun fromSqlite {db : Sqlite.db, sql : string, params : SqliteValue.value list,
                  spec = s : 'r spec, parseRow : Sqlite.row -> 'r,
                  counter : SqliteBridge.step_counter option} : 'r rel =
    let
      val rows =
        case counter of
          SOME cnt => SqliteBridge.queryCounted cnt (db, sql, params)
        | NONE =>
            Sqlite.withStmt (db, sql) (fn st =>
              (Sqlite.bindAll (st, params);
               Sqlite.stepAll st))
    in
      fromList s (List.map parseRow rows)
    end

  fun toSqlite (db : Sqlite.db)
               {table : string, dropIfExists : bool, rowValues : 'r -> SqliteValue.value list}
               (rel as Rel {spec = s, ...} : 'r rel) : unit =
    let
      val cols = requireColumns (s, "toSqlite")
      val sqlCols = List.map (fn c => (#name c, #ty c)) cols
      val rows = List.map rowValues (toSortedList rel)
    in
      SqliteBridge.writeTable db {
        table = table,
        columns = sqlCols,
        rows = rows,
        dropIfExists = dropIfExists
      }
    end

  fun toSqliteAuto (db : Sqlite.db) {table : string, dropIfExists : bool}
                   (rel as Rel {spec = s, ...} : 'r rel) : unit =
    let
      val cols = requireColumns (s, "toSqliteAuto")
    in
      toSqlite db {
        table = table,
        dropIfExists = dropIfExists,
        rowValues = fn r => List.map (fn c => #toSql c r) cols
      } rel
    end

  fun formatFd ((lhs, rhs) : string list * string list) : string =
    "{" ^ String.concatWith ", " lhs ^ "} -> {" ^ String.concatWith ", " rhs ^ "}"

  fun toTableFmtInput (rel as Rel {spec = s, ...} : 'r rel) : TableFmt.input =
    let
      val cols = #columns s
      val colMetas =
        List.map (fn c => {name = #name c, ty = #ty c, align = TableFmt.alignForType (#ty c)}) cols
      val rows = toSortedList rel
      val cellRows =
        List.map (fn r => List.map (fn c => #toText c r) cols) rows
      val keyNames = List.map (fn k => "{" ^ #name k ^ "}") (#keys s)
      val keySum =
        case keyNames of
          [] => NONE
        | _ => SOME (String.concatWith ", " keyNames)
    in
      {
        title = #name s,
        columns = colMetas,
        fds = List.map formatFd (#fds s),
        keySummary = keySum,
        nrows = SOME (size rel),
        rows = cellRows
      }
    end

  fun toDoc (cfg : TableFmt.config) (rel : 'r rel) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc cfg (toTableFmtInput rel)

  fun format (cfg : TableFmt.config) (rel : 'r rel) : string =
    TableFmt.formatString cfg (toTableFmtInput rel)

  fun toCanonical {workload : string} (rel as Rel {spec = s, ...} : 'r rel) : ParityHarness.table =
    let
      val cols = requireColumns (s, "toCanonical")
    in
      ParityHarness.canonicalize {
        variant = "V1",
        workload = workload,
        ordered = false,
        columns = List.map (fn c => (#name c, #ty c)) cols,
        rows = List.map (fn r => List.map (fn c => #toCell c r) cols) (toList rel)
      }
    end

  fun prettyRel (_ : int) () (r : 'a rel) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (toTableFmtInput r)

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyRel
end
