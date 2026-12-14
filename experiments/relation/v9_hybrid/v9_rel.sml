(* Pure-Library Hybrid Relation Engine over --experimental-records (V9 / M12B).
   Uses compiler-synthesized _ordHash dictionaries, #lab selectors,
   {r with ...}, {r where ...}, r \ {l}, and r1 ++ r2 while eliminating
   V7's O(N^2) cliffs via V9Oltp (O(N) bulk hash construction, O(1)/O(log N)
   persistent HAMT/AVL OLTP, O(log N + K) binary-search rangeLookup &
   asofJoin, O(N) array-chained equijoin/groupBy/partitionBy, and O(N)
   sliding-window rolling stats). *)
structure V9Rel :> V9_REL =
struct
  datatype index_policy = datatype V9Oltp.index_policy
  datatype keep_mode = KeepFirst | KeepLast
  datatype asof_direction = Backward | Forward | Nearest

  exception KeyConflict = V9Oltp.KeyConflict
  exception InvalidKeySpec of string
  exception MissingColumn of string
  exception SizeMismatch of string
  exception EmptyRelation of string
  exception NaNKey = V9Oltp.NaNKey

  type 'k dict = {
    compare : 'k * 'k -> order,
    hash : 'k -> word,
    show : 'k -> string
  }

  (* ---- Keys & Dictionaries ---- *)

  fun guardNaN (cmp : 'k * 'k -> order) (a : 'k, b : 'k) : order =
    cmp (a, b) handle OrdHash.NaNKey => raise NaNKey

  val strictRealDict : real dict = {
    compare = guardNaN (#compare OrdHash.realStrict),
    hash = fn r => (#hash OrdHash.realStrict r) handle OrdHash.NaNKey => raise NaNKey,
    show = #show OrdHash.realStrict
  }

  type 'r any_key = 'r V9Oltp.any_key

  type ('r, 'k) key = {
    name : string,
    attrs : string list,
    keyId : int,
    get : 'r -> 'k,
    dict : 'k dict,
    boxKey : 'k -> exn,
    any : 'r any_key
  }

  val nextKeyId = ref 0

  fun mkKey (isUnique : bool) (name : string) (attrs : string list) (get : 'r -> 'k) (d : 'k dict) : ('r, 'k) key =
    let
      val kid = !nextKeyId
      val () = nextKeyId := kid + 1
      exception Box of 'k
      fun unbox (Box x) = x
        | unbox _ = raise Fail "V9Rel: mismatched key box"
      fun cmpK (a, b) = (#compare d (a, b)) handle OrdHash.NaNKey => raise NaNKey
      fun hashK k = (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun validateK k = (ignore (hashK k); ignore (cmpK (k, k)))
      val ak = V9Oltp.AnyKey {
        name = name,
        attrs = attrs,
        keyId = kid,
        unique = isUnique,
        hashRow = fn r => hashK (get r),
        cmpRow = fn (a, b) => cmpK (get a, get b),
        validateRow = fn r => validateK (get r),
        cmpKeyRow = fn (e, r) => cmpK (unbox e, get r),
        cmpExn = fn (a, b) => cmpK (unbox a, unbox b),
        hashExn = fn e => hashK (unbox e),
        toExn = fn r => Box (get r),
        showRow = fn r => #show d (get r)
      }
    in
      {name = name, attrs = attrs, keyId = kid, get = get, dict = d, boxKey = Box, any = ak}
    end

  fun key name attrs get d = mkKey true name attrs get d
  fun uniqueKey name attrs get d = mkKey true name attrs get d
  fun secondaryKey name attrs get d = mkKey false name attrs get d

  fun anyKey (k : ('r, 'k) key) : 'r any_key = #any k
  fun keyName (k : ('r, 'k) key) : string = #name k
  fun keyAttrs (k : ('r, 'k) key) : string list = #attrs k

  (* ---- Column Descriptors ---- *)

  type 'r col_desc = {
    name : string,
    ty : string,
    toCell : 'r -> ParityHarness.cell,
    toText : 'r -> string option,
    toReal : ('r -> real option) option,
    toSql : 'r -> SqliteValue.value
  }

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
      toCell = fn r => (case get r of NONE => ParityHarness.CNull | SOME n => ParityHarness.CInt (IntInf.fromInt n)),
      toText = fn r => Option.map Int.toString (get r),
      toReal = SOME (fn r => Option.map Real.fromInt (get r)),
      toSql = fn r => (case get r of NONE => SqliteValue.Null | SOME n => SqliteValue.Int (Int64.fromInt n))
    }

    fun int64 (name : string, get : 'r -> Int64.int) : 'r col_desc = {
      name = name,
      ty = "int64",
      toCell = fn r => ParityHarness.CInt (Int64.toLarge (get r)),
      toText = fn r => SOME (Int64.toString (get r)),
      toReal = SOME (fn r => SOME (Real.fromLargeInt (Int64.toLarge (get r)))),
      toSql = fn r => SqliteValue.Int (get r)
    }

    fun word (name : string, get : 'r -> word) : 'r col_desc = {
      name = name,
      ty = "word",
      toCell = fn r => ParityHarness.CInt (Word.toLargeInt (get r)),
      toText = fn r => SOME ("0wx" ^ Word.toString (get r)),
      toReal = SOME (fn r => SOME (Real.fromLargeInt (Word.toLargeInt (get r)))),
      toSql = fn r => SqliteValue.Int (Int64.fromLarge (Word.toLargeInt (get r)))
    }

    fun real (name : string, get : 'r -> real) : 'r col_desc = {
      name = name,
      ty = "real",
      toCell = fn r => ParityHarness.CReal (get r),
      toText = fn r => SOME (Real.toString (get r)),
      toReal = SOME (fn r => SOME (get r)),
      toSql = fn r => SqliteValue.Real (get r)
    }

    fun realOpt (name : string, get : 'r -> real option) : 'r col_desc = {
      name = name,
      ty = "real",
      toCell = fn r => (case get r of NONE => ParityHarness.CNull | SOME x => ParityHarness.CReal x),
      toText = fn r => Option.map Real.toString (get r),
      toReal = SOME get,
      toSql = fn r => (case get r of NONE => SqliteValue.Null | SOME x => SqliteValue.Real x)
    }

    fun bool (name : string, get : 'r -> bool) : 'r col_desc = {
      name = name,
      ty = "bool",
      toCell = fn r => ParityHarness.CBool (get r),
      toText = fn r => SOME (if get r then "true" else "false"),
      toReal = NONE,
      toSql = fn r => SqliteValue.Int (if get r then 1 else 0)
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
      toCell = fn r => (case get r of NONE => ParityHarness.CNull | SOME s => ParityHarness.CStr s),
      toText = get,
      toReal = NONE,
      toSql = fn r => (case get r of NONE => SqliteValue.Null | SOME s => SqliteValue.Text s)
    }

    fun custom x = x
  end

  (* ---- Spec & Relation Representation ---- *)

  type 'r spec = {
    name : string option,
    policy : index_policy,
    keys : 'r any_key list,
    rowEqual : ('r * 'r -> bool) option,
    columns : 'r col_desc list,
    fds : (string list * string list) list
  }

  fun makeSpec x = x

  datatype 'r rel = Rel of {
    spec : 'r spec,
    store : 'r V9Oltp.store
  }

  type 'r ordered = {
    spec : 'r spec,
    rows : 'r vector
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

  fun splitSpecKeys (s : 'r spec) : 'r any_key * 'r any_key list =
    case #keys s of
      [] => raise InvalidKeySpec "V9Rel: relation spec requires at least one key"
    | ks =>
        let
          fun pickUnique ([], _) = raise InvalidKeySpec "V9Rel: relation spec requires at least one unique key"
            | pickUnique (k :: rest, acc) =
                if V9Oltp.keyUnique k then (k, List.rev acc @ rest)
                else pickUnique (rest, k :: acc)
        in
          pickUnique (ks, [])
        end

  fun rowsEqual (s : 'r spec) (a : 'r, b : 'r) : bool =
    case #rowEqual s of
      SOME eq => eq (a, b)
    | NONE =>
        (case #columns s of
           [] => false
         | cols =>
             List.all (fn c => ParityHarness.compareCell (#toCell c a, #toCell c b) = EQUAL) cols)

  fun specFds (s : 'r spec) : FdSet.t =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s))
      val keyFds =
        List.mapPartial (fn ak =>
          if V9Oltp.keyUnique ak then
            SOME {lhs = FdSet.setFromList (V9Oltp.keyAttrs ak), rhs = univ}
          else NONE) (#keys s)
      val explicitFds =
        List.map (fn (l, r) => {lhs = FdSet.setFromList l, rhs = FdSet.setFromList r}) (#fds s)
    in
      FdSet.fromList (keyFds @ explicitFds)
    end

  fun empty (s : 'r spec) : 'r rel =
    let
      val (pk, secKs) = splitSpecKeys s
      val st = V9Oltp.emptyStore {policy = #policy s, primaryKey = pk, secKeys = secKs}
    in
      Rel {spec = s, store = st}
    end

  fun fromList (s : 'r spec) (xs : 'r list) : 'r rel =
    let
      val (pk, secKs) = splitSpecKeys s
      val st =
        V9Oltp.fromListStore {
          policy = #policy s,
          primaryKey = pk,
          secKeys = secKs,
          rowsEqual = rowsEqual s
        } xs
    in
      Rel {spec = s, store = st}
    end

  fun fromVector (s : 'r spec) (v : 'r vector) : 'r rel =
    fromList s (Vector.foldr op:: [] v)

  fun singleton (s : 'r spec) (r : 'r) : 'r rel =
    fromList s [r]

  fun toList (Rel {store, ...} : 'r rel) : 'r list = V9Oltp.toListRows store
  fun toVector (Rel {store, ...} : 'r rel) : 'r vector = V9Oltp.toVectorRows store
  fun toSortedList (Rel {store, ...} : 'r rel) : 'r list = V9Oltp.toSortedRows store
  fun size (Rel {store, ...} : 'r rel) : int = V9Oltp.storeSize store
  fun isEmpty rel = size rel = 0
  fun specOf (Rel {spec, ...} : 'r rel) = spec
  fun fdsOf (Rel {spec, ...} : 'r rel) = specFds spec
  fun memoBuilds (Rel {store, ...} : 'r rel) : int = V9Oltp.memoBuilds store

  fun candidateKeys (Rel {spec = s, ...} : 'r rel) : string list list =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s))
      val fds = specFds s
      val cks = FdSet.candidateKeys {universe = univ, fds = fds, maxKeys = 16}
    in
      List.map FdSet.setToList cks
    end

  fun verifyFds (get : 'r * string -> string) (rel as Rel {store, ...} : 'r rel) : (FdSet.fd * 'r * 'r) option =
    FdSet.verifyOnRows {fds = fdsOf rel, get = get} (V9Oltp.toListRows store)

  (* ---- D6 Conflict Policies & O(1)/O(log N) Indexed OLTP ---- *)

  fun insert (r : 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    Rel {spec = s, store = V9Oltp.insertRow (rowsEqual s) V9Oltp.ModeStrict r store}

  fun upsert (r : 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    Rel {spec = s, store = V9Oltp.insertRow (rowsEqual s) V9Oltp.ModeUpsert r store}

  fun insertWith (f : 'r * 'r -> 'r) (r : 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    Rel {spec = s, store = V9Oltp.insertRow (rowsEqual s) (V9Oltp.ModeCombine f) r store}

  fun delete (pred : 'r -> bool) (Rel {spec = s, store} : 'r rel) : 'r rel =
    Rel {spec = s, store = V9Oltp.filterStore (not o pred) store}

  fun deleteByKey (k : ('r, 'k) key) (v : 'k) (Rel {spec = s, store} : 'r rel) : 'r rel =
    let
      val probeE = (#boxKey k) v
      val probeH = (#hash (#dict k) v) handle OrdHash.NaNKey => raise NaNKey
    in
      Rel {spec = s, store = V9Oltp.deleteByKey (#any k) probeE probeH store}
    end

  fun lookup (k : ('r, 'k) key) (v : 'k) (Rel {store, ...} : 'r rel) : 'r list =
    let
      val probeE = (#boxKey k) v
      val probeH = (#hash (#dict k) v) handle OrdHash.NaNKey => raise NaNKey
    in
      V9Oltp.lookupKey (#any k) probeE probeH store
    end

  fun rangeLookup (k : ('r, 'k) key) (lo : 'k option) (hi : 'k option) (Rel {store, ...} : 'r rel) : 'r list =
    let
      fun packOpt NONE = NONE
        | packOpt (SOME v) =
            let
              val e = (#boxKey k) v
              val h = (#hash (#dict k) v) handle OrdHash.NaNKey => raise NaNKey
            in
              SOME (e, h)
            end
    in
      V9Oltp.rangeLookupKey (#any k) (packOpt lo) (packOpt hi) store
    end

  (* ---- Relational Algebra with O(N) / O(N log N) Execution & Darwen FDs ---- *)

  fun select (pred : 'r -> bool) (Rel {spec = s, store} : 'r rel) : 'r rel =
    Rel {spec = s, store = V9Oltp.filterStore pred store}

  fun selectWithFds (hints : FdSet.select_hint list) (pred : 'r -> bool) (Rel {spec = s, store} : 'r rel) : 'r rel =
    let
      val prop = FdSet.propagateSelect (specFds s, hints)
      val fds' = List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)
      val s' : 'r spec = {
        name = #name s,
        policy = #policy s,
        keys = #keys s,
        rowEqual = #rowEqual s,
        columns = #columns s,
        fds = fds'
      }
    in
      Rel {spec = s', store = V9Oltp.filterStore pred store}
    end

  fun project {keep : string list, spec = sOpt : 'r2 spec option, proj : 'r -> 'r2}
              (Rel {spec = s1, store} : 'r rel) : 'r2 rel =
    let
      val univ1 = FdSet.setFromList (List.map #name (#columns s1))
      val keepSet = FdSet.setFromList keep
      val fds1 = specFds s1
      val cks = FdSet.candidateKeys {universe = univ1, fds = fds1, maxKeys = 16}
      val prop = FdSet.propagateProject {universe = univ1, keep = keepSet, fds = fds1}
      val keyOk =
        (not (List.null (#columns s1)) andalso
         List.exists (fn ck => FdSet.setSubset (ck, keepSet)) cks)
        orelse
        (case sOpt of SOME s2 => not (List.null (#keys s2)) | NONE => false)
      val () = if keyOk then () else raise InvalidKeySpec "V9Rel.project drops all candidate keys"
      val s2 =
        case sOpt of
          SOME sp =>
            let
              val mergedFds = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds sp
            in
              {name = #name sp, policy = #policy sp, keys = #keys sp, rowEqual = #rowEqual sp, columns = #columns sp, fds = mergedFds}
            end
        | NONE => raise InvalidKeySpec "V9Rel.project requires target spec"
      val vec1 = V9Oltp.toVectorRows store
      val n = Vector.length vec1
      val rawRows = List.tabulate (n, fn i => proj (Vector.sub (vec1, i)))
    in
      fromList s2 rawRows
    end

  fun extend {newAttr : string, deps : string list, spec = s2 : 'r2 spec, f : 'r -> 'r2}
             (Rel {spec = s1, store} : 'r rel) : 'r2 rel =
    let
      val prop = FdSet.propagateExtend {fds = specFds s1, deps = FdSet.setFromList deps, newAttr = newAttr}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s2
      val s2' : 'r2 spec = {
        name = #name s2, policy = #policy s2, keys = #keys s2,
        rowEqual = #rowEqual s2, columns = #columns s2, fds = fds'
      }
      val vec1 = V9Oltp.toVectorRows store
      val n = Vector.length vec1
    in
      fromList s2' (List.tabulate (n, fn i => f (Vector.sub (vec1, i))))
    end

  fun rename {mapping : (string * string) list, spec = s2 : 'r2 spec, f : 'r -> 'r2}
             (Rel {spec = s1, store} : 'r rel) : 'r2 rel =
    let
      val prop = FdSet.propagateRename {fds = specFds s1, mapping = mapping}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s2
      val s2' : 'r2 spec = {
        name = #name s2, policy = #policy s2, keys = #keys s2,
        rowEqual = #rowEqual s2, columns = #columns s2, fds = fds'
      }
      val vec1 = V9Oltp.toVectorRows store
      val n = Vector.length vec1
    in
      fromList s2' (List.tabulate (n, fn i => f (Vector.sub (vec1, i))))
    end

  fun update (f : 'r -> 'r) (Rel {spec = s, store} : 'r rel) : 'r rel =
    let
      val vec = V9Oltp.toVectorRows store
      val n = Vector.length vec
    in
      fromList s (List.tabulate (n, fn i => f (Vector.sub (vec, i))))
    end

  fun union (r1 as Rel {spec = s1, store = st1} : 'r rel, r2 as Rel {store = st2, ...} : 'r rel) : 'r rel =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s1))
      val prop = FdSet.propagateUnion {universe = univ, left = fdsOf r1, right = fdsOf r2}
      val s' : 'r spec = {
        name = #name s1, policy = #policy s1, keys = #keys s1, rowEqual = #rowEqual s1,
        columns = #columns s1,
        fds = List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)
      }
    in
      if V9Oltp.storeSize st1 = 0 then fromList s' (V9Oltp.toListRows st2)
      else if V9Oltp.storeSize st2 = 0 then Rel {spec = s', store = st1}
      else fromList s' (V9Oltp.toListRows st1 @ V9Oltp.toListRows st2)
    end

  fun containsInStore (pk2 as V9Oltp.AnyKey pko2 : 'r any_key, st2 : 'r V9Oltp.store) (r : 'r) : bool =
    let
      val e = #toExn pko2 r
      val h = #hashRow pko2 r
    in
      not (List.null (V9Oltp.lookupKey pk2 e h st2))
    end

  fun difference (Rel {spec = s1, store = st1} : 'r rel, Rel {spec = s2, store = st2} : 'r rel) : 'r rel =
    if V9Oltp.storeSize st1 = 0 orelse V9Oltp.storeSize st2 = 0 then
      Rel {spec = s1, store = st1}
    else
      let
        val (pk2, _) = splitSpecKeys s2
      in
        Rel {spec = s1, store = V9Oltp.filterStore (not o containsInStore (pk2, st2)) st1}
      end

  fun intersect (Rel {spec = s1, store = st1} : 'r rel, Rel {spec = s2, store = st2} : 'r rel) : 'r rel =
    if V9Oltp.storeSize st1 = 0 orelse V9Oltp.storeSize st2 = 0 then
      empty s1
    else
      let
        val (pk2, _) = splitSpecKeys s2
      in
        Rel {spec = s1, store = V9Oltp.filterStore (containsInStore (pk2, st2)) st1}
      end

  fun product (s3 : 'r3 spec) (combine : 'r1 * 'r2 -> 'r3)
              (Rel {store = st1, ...} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
    in
      if n1 = 0 orelse n2 = 0 then empty s3
      else
        let
          val dummy = combine (Vector.sub (v1, 0), Vector.sub (v2, 0))
          val out = DynArray.new (n1 * n2, dummy)
          fun go1 i =
            if i >= n1 then ()
            else
              let
                val a = Vector.sub (v1, i)
                fun go2 j =
                  if j >= n2 then ()
                  else (DynArray.push (out, combine (a, Vector.sub (v2, j))); go2 (j + 1))
              in
                go2 0; go1 (i + 1)
              end
          val () = go1 0
        in
          fromList s3 (DynArray.toList out)
        end
    end

  (* ---- O(N) Array-Chained Hash Join Kernel ---- *)

  fun buildJoinTable (getKey : 'r -> 'k, d : 'k dict, rows : 'r vector) =
    let
      val n = Vector.length rows
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      val cap = V9Oltp.nextPow2 (Int.max (16, n * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (n, ~1)
      val keys =
        if n = 0 then Array.fromList []
        else
          let
            val k0 = getKey (Vector.sub (rows, 0))
            val _ = cmp (k0, k0)
            val arr = Array.array (n, k0)
            fun fill i =
              if i < 0 then ()
              else
                let
                  val k = getKey (Vector.sub (rows, i))
                  val _ = cmp (k, k)
                  val slot = Word.toInt (Word.andb (hash k, mask))
                in
                  Array.update (arr, i, k);
                  Array.update (next, i, Array.sub (head, slot));
                  Array.update (head, slot, i);
                  fill (i - 1)
                end
            val () = fill (n - 1)
          in
            arr
          end
    in
      {rows = rows, head = head, next = next, keys = keys, mask = mask, cmp = cmp, hash = hash}
    end

  fun equijoinOn {leftKey, rightKey, dict, eqPairs, spec = s3, merge}
                 (rel1 as Rel {store = st1, ...} : 'r1 rel, rel2 as Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val prop = FdSet.propagateJoin {left = fdsOf rel1, right = fdsOf rel2, eqPairs = eqPairs}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s3
      val s3' : 'r3 spec = {
        name = #name s3, policy = #policy s3, keys = #keys s3,
        rowEqual = #rowEqual s3, columns = #columns s3, fds = fds'
      }
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
    in
      if n1 = 0 orelse n2 = 0 then empty s3'
      else
        let
          val cmp = guardNaN (#compare dict)
          val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
          val dummyOut = merge (Vector.sub (v1, 0), Vector.sub (v2, 0))
          val out = DynArray.new (Int.max (16, Int.max (n1, n2)), dummyOut)
        in
          if n2 <= n1 then
            let
              val tbl = buildJoinTable (rightKey, dict, v2)
              fun probeL i =
                if i >= n1 then ()
                else
                  let
                    val l = Vector.sub (v1, i)
                    val kl = leftKey l
                    val _ = cmp (kl, kl)
                    val slot = Word.toInt (Word.andb (hash kl, #mask tbl))
                    fun walk j =
                      if j < 0 then ()
                      else
                        (if cmp (kl, Array.sub (#keys tbl, j)) = EQUAL then
                           DynArray.push (out, merge (l, Vector.sub (v2, j)))
                         else ();
                         walk (Array.sub (#next tbl, j)))
                  in
                    walk (Array.sub (#head tbl, slot));
                    probeL (i + 1)
                  end
              val () = probeL 0
            in
              fromList s3' (DynArray.toList out)
            end
          else
            let
              val tbl = buildJoinTable (leftKey, dict, v1)
              fun probeR i =
                if i >= n2 then ()
                else
                  let
                    val r = Vector.sub (v2, i)
                    val kr = rightKey r
                    val _ = cmp (kr, kr)
                    val slot = Word.toInt (Word.andb (hash kr, #mask tbl))
                    fun walk j =
                      if j < 0 then ()
                      else
                        (if cmp (Array.sub (#keys tbl, j), kr) = EQUAL then
                           DynArray.push (out, merge (Vector.sub (v1, j), r))
                         else ();
                         walk (Array.sub (#next tbl, j)))
                  in
                    walk (Array.sub (#head tbl, slot));
                    probeR (i + 1)
                  end
              val () = probeR 0
            in
              fromList s3' (DynArray.toList out)
            end
        end
    end

  fun naturalJoin {leftKey, rightKey, dict, commonAttrs, spec, merge} pair =
    equijoinOn {
      leftKey = leftKey,
      rightKey = rightKey,
      dict = dict,
      eqPairs = List.map (fn a => (a, a)) commonAttrs,
      spec = spec,
      merge = merge
    } pair

  fun thetaJoin (pred : 'r1 * 'r2 -> bool) (s3 : 'r3 spec) (merge : 'r1 * 'r2 -> 'r3)
                (Rel {store = st1, ...} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
    in
      if n1 = 0 orelse n2 = 0 then empty s3
      else
        let
          val dummy = merge (Vector.sub (v1, 0), Vector.sub (v2, 0))
          val out = DynArray.new (16, dummy)
          fun go1 i =
            if i >= n1 then ()
            else
              let
                val a = Vector.sub (v1, i)
                fun go2 j =
                  if j >= n2 then ()
                  else
                    let val b = Vector.sub (v2, j)
                    in if pred (a, b) then DynArray.push (out, merge (a, b)) else (); go2 (j + 1) end
              in
                go2 0; go1 (i + 1)
              end
          val () = go1 0
        in
          fromList s3 (DynArray.toList out)
        end
    end

  fun semijoin (lk : 'r1 -> 'k) (rk : 'r2 -> 'k) (d : 'k dict)
               (Rel {spec = s1, store = st1} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r1 rel =
    let
      val v2 = V9Oltp.toVectorRows st2
    in
      if V9Oltp.storeSize st1 = 0 orelse Vector.length v2 = 0 then empty s1
      else
        let
          val tbl = buildJoinTable (rk, d, v2)
          val cmp = #cmp tbl
          val hash = #hash tbl
          fun hasMatch l =
            let
              val kl = lk l
              val _ = cmp (kl, kl)
              val slot = Word.toInt (Word.andb (hash kl, #mask tbl))
              fun walk j =
                if j < 0 then false
                else if cmp (kl, Array.sub (#keys tbl, j)) = EQUAL then true
                else walk (Array.sub (#next tbl, j))
            in
              walk (Array.sub (#head tbl, slot))
            end
        in
          Rel {spec = s1, store = V9Oltp.filterStore hasMatch st1}
        end
    end

  fun antijoin (lk : 'r1 -> 'k) (rk : 'r2 -> 'k) (d : 'k dict)
               (Rel {spec = s1, store = st1} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r1 rel =
    let
      val v2 = V9Oltp.toVectorRows st2
    in
      if V9Oltp.storeSize st1 = 0 orelse Vector.length v2 = 0 then
        Rel {spec = s1, store = st1}
      else
        let
          val tbl = buildJoinTable (rk, d, v2)
          val cmp = #cmp tbl
          val hash = #hash tbl
          fun noMatch l =
            let
              val kl = lk l
              val _ = cmp (kl, kl)
              val slot = Word.toInt (Word.andb (hash kl, #mask tbl))
              fun walk j =
                if j < 0 then true
                else if cmp (kl, Array.sub (#keys tbl, j)) = EQUAL then false
                else walk (Array.sub (#next tbl, j))
            in
              walk (Array.sub (#head tbl, slot))
            end
        in
          Rel {spec = s1, store = V9Oltp.filterStore noMatch st1}
        end
    end

  fun leftJoin {leftKey, rightKey, dict, spec = s3, onMatch, onLeftOnly}
               (rel1 as Rel {spec = s1, store = st1} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val leftAttrs = FdSet.setFromList (List.map #name (#columns s1))
      val prop = FdSet.propagateLeftJoin {left = fdsOf rel1, leftAttrs = leftAttrs}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s3
      val s3' : 'r3 spec = {
        name = #name s3, policy = #policy s3, keys = #keys s3,
        rowEqual = #rowEqual s3, columns = #columns s3, fds = fds'
      }
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
    in
      if n1 = 0 then empty s3'
      else if n2 = 0 then fromList s3' (List.tabulate (n1, fn i => onLeftOnly (Vector.sub (v1, i))))
      else
        let
          val tbl = buildJoinTable (rightKey, dict, v2)
          val cmp = #cmp tbl
          val hash = #hash tbl
          val dummy = onLeftOnly (Vector.sub (v1, 0))
          val out = DynArray.new (n1, dummy)
          fun go i =
            if i >= n1 then ()
            else
              let
                val l = Vector.sub (v1, i)
                val kl = leftKey l
                val _ = cmp (kl, kl)
                val slot = Word.toInt (Word.andb (hash kl, #mask tbl))
                fun walk (j, hit) =
                  if j < 0 then
                    if not hit then DynArray.push (out, onLeftOnly l) else ()
                  else if cmp (kl, Array.sub (#keys tbl, j)) = EQUAL then
                    (DynArray.push (out, onMatch (l, Vector.sub (v2, j)));
                     walk (Array.sub (#next tbl, j), true))
                  else
                    walk (Array.sub (#next tbl, j), hit)
              in
                walk (Array.sub (#head tbl, slot), false);
                go (i + 1)
              end
          val () = go 0
        in
          fromList s3' (DynArray.toList out)
        end
    end

  fun rightJoin {leftKey, rightKey, dict, spec, onMatch, onRightOnly} (r1, r2) =
    leftJoin {
      leftKey = rightKey,
      rightKey = leftKey,
      dict = dict,
      spec = spec,
      onMatch = fn (b, a) => onMatch (a, b),
      onLeftOnly = onRightOnly
    } (r2, r1)

  fun fullJoin {leftKey, rightKey, dict, spec = s3, onMatch, onLeftOnly, onRightOnly}
               (Rel {store = st1, ...} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
    in
      if n1 = 0 andalso n2 = 0 then empty s3
      else if n2 = 0 then fromList s3 (List.tabulate (n1, fn i => onLeftOnly (Vector.sub (v1, i))))
      else if n1 = 0 then fromList s3 (List.tabulate (n2, fn i => onRightOnly (Vector.sub (v2, i))))
      else
        let
          val tbl = buildJoinTable (rightKey, dict, v2)
          val cmp = #cmp tbl
          val hash = #hash tbl
          val matchedR = Array.array (n2, false)
          val dummy = onLeftOnly (Vector.sub (v1, 0))
          val out = DynArray.new (n1 + n2, dummy)
          fun goL i =
            if i >= n1 then ()
            else
              let
                val l = Vector.sub (v1, i)
                val kl = leftKey l
                val _ = cmp (kl, kl)
                val slot = Word.toInt (Word.andb (hash kl, #mask tbl))
                fun walk (j, hit) =
                  if j < 0 then
                    if not hit then DynArray.push (out, onLeftOnly l) else ()
                  else if cmp (kl, Array.sub (#keys tbl, j)) = EQUAL then
                    (Array.update (matchedR, j, true);
                     DynArray.push (out, onMatch (l, Vector.sub (v2, j)));
                     walk (Array.sub (#next tbl, j), true))
                  else
                    walk (Array.sub (#next tbl, j), hit)
              in
                walk (Array.sub (#head tbl, slot), false);
                goL (i + 1)
              end
          fun goR j =
            if j >= n2 then ()
            else
              (if Array.sub (matchedR, j) then ()
               else DynArray.push (out, onRightOnly (Vector.sub (v2, j)));
               goR (j + 1))
          val () = goL 0
          val () = goR 0
        in
          fromList s3 (DynArray.toList out)
        end
    end

  fun divide {groupKey, groupDict, matchKey, divKey, matchDict, spec = s3, mkRow}
             (Rel {store = st1, ...} : 'r1 rel, Rel {store = st2, ...} : 'r2 rel) : 'r3 rel =
    let
      val gCmp = guardNaN (#compare groupDict)
      val gHash = fn k => (#hash groupDict k) handle OrdHash.NaNKey => raise NaNKey
      val mCmp = guardNaN (#compare matchDict)
      val mHash = fn k => (#hash matchDict k) handle OrdHash.NaNKey => raise NaNKey
      val v1 = V9Oltp.toVectorRows st1
      val v2 = V9Oltp.toVectorRows st2
      val n2 = Vector.length v2
    in
      if Vector.length v1 = 0 then empty s3
      else
        let
          val groups = V9Oltp.groupRows groupKey (gCmp, gHash) v1
        in
          if n2 = 0 then
            fromList s3 (List.mapPartial (fn (_, []) => NONE | (_, rep :: _) => SOME (mkRow rep)) groups)
          else
            let
              (* Deduplicate required divisor keys and assign dense IDs 0..nReq-1 *)
              val reqGroups = V9Oltp.groupRows divKey (mCmp, mHash) v2
              val reqVec = Vector.fromList (List.map #1 reqGroups)
              val nReq = Vector.length reqVec
              val rCap = V9Oltp.nextPow2 (Int.max (16, nReq * 2))
              val rMask = Word.fromInt (rCap - 1)
              val rHead = Array.array (rCap, ~1)
              val rNext = Array.array (nReq, ~1)
              fun fillReq i =
                if i >= nReq then ()
                else
                  let
                    val k = Vector.sub (reqVec, i)
                    val slot = Word.toInt (Word.andb (mHash k, rMask))
                  in
                    Array.update (rNext, i, Array.sub (rHead, slot));
                    Array.update (rHead, slot, i);
                    fillReq (i + 1)
                  end
              val () = fillReq 0
              fun findReqId k =
                let
                  val slot = Word.toInt (Word.andb (mHash k, rMask))
                  fun walk j =
                    if j < 0 then ~1
                    else if mCmp (k, Vector.sub (reqVec, j)) = EQUAL then j
                    else walk (Array.sub (rNext, j))
                in
                  walk (Array.sub (rHead, slot))
                end
              val seenGen = Array.array (nReq, 0)
              fun checkGroup (gen, (_, [])) = (gen, NONE)
                | checkGroup (gen, (_, rep :: rest)) =
                    let
                      val hits = ref 0
                      fun mark r =
                        let val rid = findReqId (matchKey r)
                        in
                          if rid >= 0 andalso Array.sub (seenGen, rid) <> gen then
                            (Array.update (seenGen, rid, gen); hits := !hits + 1)
                          else ()
                        end
                      val () = mark rep
                      val () = List.app mark rest
                    in
                      if !hits = nReq then (gen + 1, SOME (mkRow rep))
                      else (gen + 1, NONE)
                    end
              fun collect (_, [], acc) = List.rev acc
                | collect (gen, g :: gs, acc) =
                    case checkGroup (gen, g) of
                      (gen', SOME row) => collect (gen', gs, row :: acc)
                    | (gen', NONE) => collect (gen', gs, acc)
            in
              fromList s3 (collect (1, groups, []))
            end
        end
    end

  (* ---- Aggregates & Grouping ---- *)

  structure Agg =
  struct
    type ('r, 'a) t = 'r list -> 'a

    val count : ('r, int) t = fn rs => List.length rs

    fun countDistinct (get : 'r -> 'k) (d : 'k dict) (rs : 'r list) : int =
      case rs of
        [] => 0
      | _ =>
          let
            val cmp = guardNaN (#compare d)
            val arr = Array.fromList (List.map get rs)
            val () = ArraySort.sort cmp arr
            val n = Array.length arr
            fun countUniq (i, prev, acc) =
              if i >= n then acc
              else
                let val cur = Array.sub (arr, i)
                in
                  if cmp (prev, cur) = EQUAL then countUniq (i + 1, prev, acc)
                  else countUniq (i + 1, cur, acc + 1)
                end
          in
            countUniq (1, Array.sub (arr, 0), 1)
          end

    fun sumInt (get : 'r -> int) (rs : 'r list) : int =
      List.foldl (fn (r, s) => s + get r) 0 rs

    fun sumReal (get : 'r -> real) (rs : 'r list) : real =
      List.foldl (fn (r, s) => s + get r) 0.0 rs

    fun mean (get : 'r -> real) (rs : 'r list) : real =
      case rs of
        [] => raise EmptyRelation "Agg.mean: empty group"
      | _ =>
          let
            val (s, n) = List.foldl (fn (r, (acc, c)) => (acc + get r, c + 1)) (0.0, 0) rs
          in
            s / Real.fromInt n
          end

    fun minBy (get : 'r -> 'k) (d : 'k dict) (rs : 'r list) : 'k =
      let val cmp = guardNaN (#compare d)
      in
        case rs of
          [] => raise EmptyRelation "Agg.minBy: empty group"
        | r0 :: rest =>
            List.foldl (fn (r, best) =>
              let val x = get r in if cmp (x, best) = LESS then x else best end) (get r0) rest
      end

    fun maxBy (get : 'r -> 'k) (d : 'k dict) (rs : 'r list) : 'k =
      let val cmp = guardNaN (#compare d)
      in
        case rs of
          [] => raise EmptyRelation "Agg.maxBy: empty group"
        | r0 :: rest =>
            List.foldl (fn (r, best) =>
              let val x = get r in if cmp (x, best) = GREATER then x else best end) (get r0) rest
      end

    fun minReal get rs = minBy get strictRealDict rs
    fun maxReal get rs = maxBy get strictRealDict rs

    fun variance (get : 'r -> real) (rs : 'r list) : real =
      case rs of
        [] => raise EmptyRelation "Agg.variance: empty group"
      | [_] => 0.0
      | _ =>
          let
            val (s, n) = List.foldl (fn (r, (acc, c)) => (acc + get r, c + 1)) (0.0, 0) rs
            val m = s / Real.fromInt n
            val ss = List.foldl (fn (r, a) => let val d = get r - m in a + d * d end) 0.0 rs
          in
            ss / Real.fromInt (n - 1)
          end

    fun std (get : 'r -> real) (rs : 'r list) : real =
      Math.sqrt (variance get rs)

    fun quantile (q : real) (get : 'r -> real) (rs : 'r list) : real =
      case rs of
        [] => raise EmptyRelation "Agg.quantile: empty group"
      | _ =>
          let
            val arr = Array.fromList (List.map get rs)
            val () = ArraySort.sort Real.compare arr
            val n = Array.length arr
            val pos = q * Real.fromInt (n - 1)
            val lo = Real.floor pos
            val hi = Real.ceil pos
            val frac = pos - Real.fromInt lo
            val vlo = Array.sub (arr, lo)
            val vhi = Array.sub (arr, hi)
          in
            vlo + frac * (vhi - vlo)
          end

    fun median get rs = quantile 0.5 get rs

    fun stats (get : 'r -> real) (rs : 'r list) =
      case rs of
        [] => raise EmptyRelation "Agg.stats: empty group"
      | r0 :: rest =>
          let
            val x0 = get r0
            val (cnt, sum, mn, mx) =
              List.foldl (fn (r, (c, s, lo, hi)) =>
                let val x = get r
                in (c + 1, s + x, Real.min (lo, x), Real.max (hi, x)) end)
                (1, x0, x0, x0) rest
            val m = sum / Real.fromInt cnt
            val v =
              if cnt <= 1 then 0.0
              else
                let val ss = List.foldl (fn (r, a) => let val d = get r - m in a + d * d end) 0.0 rs
                in ss / Real.fromInt (cnt - 1) end
          in
            {count = cnt, sum = sum, mean = m, variance = v, std = Math.sqrt v, min = mn, max = mx}
          end

    fun collect get rs = List.map get rs
    fun map f a rs = f (a rs)
    fun custom f = f
    fun run a rs = a rs
  end

  fun groupBy {by, byAttrs, aggAttrs, dict, spec = s2, build} (rel as Rel {spec = s1, store} : 'r rel) : 'out rel =
    let
      val cmp = guardNaN (#compare dict)
      val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
      val vec = V9Oltp.toVectorRows store
      val groups = V9Oltp.groupRows by (cmp, hash) vec
      val outRows = List.map build groups
      val univ1 = FdSet.setFromList (List.map #name (#columns s1))
      val prop = FdSet.propagateGroup {
        universe = univ1,
        by = FdSet.setFromList byAttrs,
        aggs = FdSet.setFromList aggAttrs,
        fds = fdsOf rel
      }
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s2
      val s2' : 'out spec = {
        name = #name s2, policy = #policy s2, keys = #keys s2,
        rowEqual = #rowEqual s2, columns = #columns s2, fds = fds'
      }
    in
      fromList s2' outRows
    end

  (* ---- DataFrame Convenience ---- *)

  fun pivot {rowKey, rowDict, colSelector, colValues = (colEq, colVals), agg, spec, build}
            (Rel {store, ...} : 'r rel) : 'out rel =
    let
      val cmp = guardNaN (#compare rowDict)
      val hash = fn k => (#hash rowDict k) handle OrdHash.NaNKey => raise NaNKey
      val groups = V9Oltp.groupRows rowKey (cmp, hash) (V9Oltp.toVectorRows store)
      val outRows =
        List.map (fn (k, grp) =>
          let
            val cells =
              List.map (fn cv =>
                let val sub = List.filter (fn r => colEq (colSelector r, cv)) grp
                in agg sub end) colVals
          in
            build (k, cells)
          end) groups
    in
      fromList spec outRows
    end

  fun melt {spec, cols, build} (Rel {store, ...} : 'r rel) : 'out rel =
    let
      val rows = V9Oltp.toListRows store
      val outRows =
        List.concat (List.map (fn r =>
          List.map (fn (name, get) => build (r, name, get r)) cols) rows)
    in
      fromList spec outRows
    end

  fun explode {spec, items, build} (Rel {store, ...} : 'r rel) : 'out rel =
    let
      val rows = V9Oltp.toListRows store
      val outRows =
        List.concat (List.map (fn r =>
          List.map (fn item => build (r, item)) (items r)) rows)
    in
      fromList spec outRows
    end

  fun describe (Rel {spec = s, store} : 'r rel) : describe_row list =
    let
      val rows = V9Oltp.toListRows store
      val n = List.length rows
      fun go [] = []
        | go (c :: cs) =
            (case #toReal c of
               NONE => go cs
             | SOME getR =>
                 let
                   val vals = List.mapPartial getR rows
                   val cnt = List.length vals
                   val nulls = n - cnt
                   val row : describe_row =
                     if cnt = 0 then
                       {column = #name c, count = 0, nullCount = nulls,
                        mean = NONE, std = NONE, min = NONE, q25 = NONE, median = NONE, q75 = NONE, max = NONE}
                     else
                       let
                         val arr = Array.fromList vals
                         val () = ArraySort.sort Real.compare arr
                         val sum = List.foldl op+ 0.0 vals
                         val m = sum / Real.fromInt cnt
                         val sd =
                           if cnt <= 1 then SOME 0.0
                           else
                             let val ss = List.foldl (fn (x, a) => let val d = x - m in a + d * d end) 0.0 vals
                             in SOME (Math.sqrt (ss / Real.fromInt (cnt - 1))) end
                         fun qAt q =
                           let
                             val pos = q * Real.fromInt (cnt - 1)
                             val lo = Real.floor pos
                             val hi = Real.ceil pos
                             val frac = pos - Real.fromInt lo
                             val vlo = Array.sub (arr, lo)
                             val vhi = Array.sub (arr, hi)
                           in vlo + frac * (vhi - vlo) end
                       in
                         {column = #name c, count = cnt, nullCount = nulls,
                          mean = SOME m, std = sd,
                          min = SOME (Array.sub (arr, 0)),
                          q25 = SOME (qAt 0.25),
                          median = SOME (qAt 0.5),
                          q75 = SOME (qAt 0.75),
                          max = SOME (Array.sub (arr, cnt - 1))}
                       end
                 in
                   row :: go cs
                 end)
    in
      go (#columns s)
    end

  fun sample {n : int, seed : word} (rel as Rel {spec = s, ...} : 'r rel) : 'r rel =
    let
      val sorted = toSortedList rel
      val arr = Array.fromList sorted
      val len = Array.length arr
      val k = Int.max (0, Int.min (n, len))
      fun step rng = Word.xorb (rng * 0w1103515245 + 0w12345, Word.>> (rng, 0w7))
      fun shuffle (i, rng) =
        if i >= k then ()
        else
          let
            val rng' = step rng
            val span = len - i
            val j = i + Word.toInt (Word.mod (rng', Word.fromInt span))
            val tmp = Array.sub (arr, i)
            val () = Array.update (arr, i, Array.sub (arr, j))
            val () = Array.update (arr, j, tmp)
          in
            shuffle (i + 1, rng')
          end
      val () = shuffle (0, if seed = 0w0 then 0w1 else seed)
      val chosen = List.tabulate (k, fn i => Array.sub (arr, i))
    in
      fromList s chosen
    end

  fun dropDuplicates (get : 'r -> 'k) (d : 'k dict) (mode : keep_mode) (Rel {spec = s, store} : 'r rel) : 'r rel =
    let
      val vec = V9Oltp.toVectorRows store
      val n = Vector.length vec
    in
      if n <= 1 then Rel {spec = s, store = store}
      else
        let
          val cmp = guardNaN (#compare d)
          val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
          val cap = V9Oltp.nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val slotHead = Array.array (cap, ~1)
          val next = Array.array (n, ~1)
          val keys = Array.array (n, get (Vector.sub (vec, 0)))
          val out = DynArray.new (n, Vector.sub (vec, 0))
          fun checkAndAdd i =
            let
              val r = Vector.sub (vec, i)
              val k = get r
              val _ = cmp (k, k)
              val slot = Word.toInt (Word.andb (hash k, mask))
              fun findDup j =
                if j < 0 then false
                else if cmp (Array.sub (keys, j), k) = EQUAL then true
                else findDup (Array.sub (next, j))
            in
              if findDup (Array.sub (slotHead, slot)) then ()
              else
                (Array.update (keys, i, k);
                 Array.update (next, i, Array.sub (slotHead, slot));
                 Array.update (slotHead, slot, i);
                 DynArray.push (out, r))
            end
          val () =
            case mode of
              KeepFirst =>
                let fun go i = if i >= n then () else (checkAndAdd i; go (i + 1))
                in go 0 end
            | KeepLast =>
                let fun go i = if i < 0 then () else (checkAndAdd i; go (i - 1))
                in go (n - 1) end
          val outVec =
            case mode of
              KeepFirst => DynArray.toVector out
            | KeepLast =>
                let
                  val m = DynArray.length out
                in
                  Vector.tabulate (m, fn i => DynArray.sub (out, m - 1 - i))
                end
          val (pk, secKs) = splitSpecKeys s
        in
          Rel {
            spec = s,
            store = V9Oltp.fromUniqueVector {policy = #policy s, primaryKey = pk, secKeys = secKs} outVec
          }
        end
    end

  fun fillMissing f rel = update f rel
  fun dropMissing pred rel = select pred rel

  (* ---- Tier 2 Ordered & Window Layer ---- *)

  fun sortVector (cmp : 'r * 'r -> order) (v : 'r vector) : 'r vector =
    let
      val n = Vector.length v
    in
      if n <= 1 then v
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
          val () = ArraySort.sort cmp arr
        in
          Array.vector arr
        end
    end

  fun orderBy (get : 'r -> 'k) (d : 'k dict) (Rel {spec = s, store} : 'r rel) : 'r ordered =
    let
      val cmp = guardNaN (#compare d)
      val v = V9Oltp.toVectorRows store
    in
      {spec = s, rows = sortVector (fn (a, b) => cmp (get a, get b)) v}
    end

  fun orderByDesc (get : 'r -> 'k) (d : 'k dict) (Rel {spec = s, store} : 'r rel) : 'r ordered =
    let
      val cmp = guardNaN (#compare d)
      val v = V9Oltp.toVectorRows store
    in
      {spec = s, rows = sortVector (fn (a, b) => cmp (get b, get a)) v}
    end

  fun orderByCmp (cmp : 'r * 'r -> order) (Rel {spec = s, store} : 'r rel) : 'r ordered =
    {spec = s, rows = sortVector cmp (V9Oltp.toVectorRows store)}

  fun orderedFromList s xs = {spec = s, rows = Vector.fromList xs}
  fun orderedToList ({rows, ...} : 'r ordered) = Vector.foldr op:: [] rows
  fun orderedToVector ({rows, ...} : 'r ordered) = rows
  fun orderedLength ({rows, ...} : 'r ordered) = Vector.length rows

  fun orderedSlice (start : int, len : int) ({spec = s, rows} : 'r ordered) : 'r ordered =
    let
      val total = Vector.length rows
      val s0 = Int.max (0, Int.min (start, total))
      val l0 = Int.max (0, Int.min (len, total - s0))
    in
      {spec = s, rows = Vector.tabulate (l0, fn i => Vector.sub (rows, s0 + i))}
    end

  fun head n ord = orderedSlice (0, Int.max (0, n)) ord
  fun tail n (ord as {rows, ...} : 'r ordered) =
    let
      val total = Vector.length rows
      val k = Int.max (0, Int.min (n, total))
    in
      orderedSlice (total - k, k) ord
    end

  fun toRel (s : 'r spec) ({rows, ...} : 'r ordered) : 'r rel =
    fromVector s rows

  fun partitionBy (get : 'r -> 'k) (d : 'k dict) ({spec = s, rows} : 'r ordered) : ('k * 'r ordered) list =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      val grps = V9Oltp.groupRows get (cmp, hash) rows
    in
      List.map (fn (k, rs) => (k, {spec = s, rows = Vector.fromList rs})) grps
    end

  fun window (back : int, fwd : int) (f : 'r list * 'r * 'r list -> 'a) ({rows, ...} : 'r ordered) : 'a list =
    let
      val n = Vector.length rows
      val b0 = Int.max (0, back)
      val f0 = Int.max (0, fwd)
      fun at i =
        let
          val lo = Int.max (0, i - b0)
          val hi = Int.min (n - 1, i + f0)
          val bef = List.tabulate (i - lo, fn j => Vector.sub (rows, lo + j))
          val cur = Vector.sub (rows, i)
          val aft = List.tabulate (hi - i, fn j => Vector.sub (rows, i + 1 + j))
        in
          f (bef, cur, aft)
        end
    in
      List.tabulate (n, at)
    end

  fun windowPartitioned (get : 'r -> 'k) (d : 'k dict) (bf : int * int)
                        (f : 'r list * 'r * 'r list -> 'a) (ord : 'r ordered) : ('r * 'a) list =
    let
      val parts = partitionBy get d ord
    in
      List.concat (List.map (fn (_, p) =>
        ListPair.zip (orderedToList p, window bf f p)) parts)
    end

  fun rolling (width : int) (f : 'r list -> 'a) ({rows, ...} : 'r ordered) : 'a list =
    let
      val n = Vector.length rows
      val w = Int.max (1, width)
    in
      List.tabulate (n, fn i =>
        let
          val lo = Int.max (0, i - w + 1)
          val slice = List.tabulate (i - lo + 1, fn j => Vector.sub (rows, lo + j))
        in
          f slice
        end)
    end

  fun rollingRange (time : 'r -> real) (span : real) (f : 'r list -> 'a) ({rows, ...} : 'r ordered) : 'a list =
    let
      val n = Vector.length rows
      fun go (i, lo, acc) =
        if i >= n then List.rev acc
        else
          let
            val ti = time (Vector.sub (rows, i))
            fun advLo l =
              if l <= i andalso ti - time (Vector.sub (rows, l)) > span then advLo (l + 1)
              else l
            val lo' = advLo lo
            val slice = List.tabulate (i - lo' + 1, fn j => Vector.sub (rows, lo' + j))
          in
            go (i + 1, lo', f slice :: acc)
          end
    in
      go (0, 0, [])
    end

  fun rollingSum {window : int, minPeriods : int, get : 'r -> real} ({rows, ...} : 'r ordered) : real option list =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
      val vals = Array.tabulate (n, fn i => get (Vector.sub (rows, i)))
      fun go (i, sum, acc) =
        if i >= n then List.rev acc
        else
          let
            val sum1 = sum + Array.sub (vals, i)
            val sum2 = if i >= w then sum1 - Array.sub (vals, i - w) else sum1
            val cnt = Int.min (i + 1, w)
            val v = if cnt >= mp then SOME sum2 else NONE
          in
            go (i + 1, sum2, v :: acc)
          end
    in
      go (0, 0.0, [])
    end

  fun rollingMean {window : int, minPeriods : int, get : 'r -> real} ({rows, ...} : 'r ordered) : real option list =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (1, minPeriods)
      val vals = Array.tabulate (n, fn i => get (Vector.sub (rows, i)))
      fun go (i, sum, acc) =
        if i >= n then List.rev acc
        else
          let
            val sum1 = sum + Array.sub (vals, i)
            val sum2 = if i >= w then sum1 - Array.sub (vals, i - w) else sum1
            val cnt = Int.min (i + 1, w)
            val v = if cnt >= mp then SOME (sum2 / Real.fromInt cnt) else NONE
          in
            go (i + 1, sum2, v :: acc)
          end
    in
      go (0, 0.0, [])
    end

  fun rollingStd {window : int, minPeriods : int, get : 'r -> real} ({rows, ...} : 'r ordered) : real option list =
    let
      val n = Vector.length rows
      val w = Int.max (1, window)
      val mp = Int.max (2, minPeriods)
      val vals = Array.tabulate (n, fn i => get (Vector.sub (rows, i)))
      fun go (i, sum, acc) =
        if i >= n then List.rev acc
        else
          let
            val sum1 = sum + Array.sub (vals, i)
            val sum2 = if i >= w then sum1 - Array.sub (vals, i - w) else sum1
            val lo = Int.max (0, i - w + 1)
            val cnt = i - lo + 1
            val v =
              if cnt < mp then NONE
              else
                let
                  val m = sum2 / Real.fromInt cnt
                  fun ssLoop (j, s) =
                    if j > i then s
                    else let val d = Array.sub (vals, j) - m in ssLoop (j + 1, s + d * d) end
                in
                  SOME (Math.sqrt (ssLoop (lo, 0.0) / Real.fromInt (cnt - 1)))
                end
          in
            go (i + 1, sum2, v :: acc)
          end
    in
      go (0, 0.0, [])
    end

  fun rowNumber ({rows, ...} : 'r ordered) : int list =
    List.tabulate (Vector.length rows, fn i => i + 1)

  fun rank (get : 'r -> 'k) (d : 'k dict) ({rows, ...} : 'r ordered) : int list =
    let
      val cmp = guardNaN (#compare d)
      val n = Vector.length rows
      fun go (i, prevOpt, lastRank, acc) =
        if i >= n then List.rev acc
        else
          let
            val cur = get (Vector.sub (rows, i))
            val rnk =
              case prevOpt of
                NONE => 1
              | SOME p => if cmp (p, cur) = EQUAL then lastRank else i + 1
          in
            go (i + 1, SOME cur, rnk, rnk :: acc)
          end
    in
      go (0, NONE, 1, [])
    end

  fun denseRank (get : 'r -> 'k) (d : 'k dict) ({rows, ...} : 'r ordered) : int list =
    let
      val cmp = guardNaN (#compare d)
      val n = Vector.length rows
      fun go (i, prevOpt, lastRank, acc) =
        if i >= n then List.rev acc
        else
          let
            val cur = get (Vector.sub (rows, i))
            val rnk =
              case prevOpt of
                NONE => 1
              | SOME p => if cmp (p, cur) = EQUAL then lastRank else lastRank + 1
          in
            go (i + 1, SOME cur, rnk, rnk :: acc)
          end
    in
      go (0, NONE, 1, [])
    end

  fun lag (k : int) (get : 'r -> 'a) ({rows, ...} : 'r ordered) : 'a option list =
    let val k0 = Int.max (0, k)
    in
      List.tabulate (Vector.length rows, fn i =>
        if i - k0 >= 0 then SOME (get (Vector.sub (rows, i - k0))) else NONE)
    end

  fun lead (k : int) (get : 'r -> 'a) ({rows, ...} : 'r ordered) : 'a option list =
    let
      val n = Vector.length rows
      val k0 = Int.max (0, k)
    in
      List.tabulate (n, fn i =>
        if i + k0 < n then SOME (get (Vector.sub (rows, i + k0))) else NONE)
    end

  fun cumsum (get : 'r -> real) ({rows, ...} : 'r ordered) : real list =
    let
      val (_, resRev) = Vector.foldl (fn (r, (s, acc)) => let val s' = s + get r in (s', s' :: acc) end) (0.0, []) rows
    in List.rev resRev end

  fun cumprod (get : 'r -> real) ({rows, ...} : 'r ordered) : real list =
    let
      val (_, resRev) = Vector.foldl (fn (r, (p, acc)) => let val p' = p * get r in (p', p' :: acc) end) (1.0, []) rows
    in List.rev resRev end

  fun cummin (get : 'r -> real) ({rows, ...} : 'r ordered) : real list =
    let
      val (_, resRev) =
        Vector.foldl (fn (r, (mOpt, acc)) =>
          let
            val x = get r
            val m' = case mOpt of NONE => x | SOME m => Real.min (m, x)
          in (SOME m', m' :: acc) end) (NONE, []) rows
    in List.rev resRev end

  fun cummax (get : 'r -> real) ({rows, ...} : 'r ordered) : real list =
    let
      val (_, resRev) =
        Vector.foldl (fn (r, (mOpt, acc)) =>
          let
            val x = get r
            val m' = case mOpt of NONE => x | SOME m => Real.max (m, x)
          in (SOME m', m' :: acc) end) (NONE, []) rows
    in List.rev resRev end

  fun asofJoin {direction, byLeft, byRight, groupDict, timeLeft, timeRight, tolerance, spec, merge}
               ({rows = lRows, ...} : 'r1 ordered, {rows = rRows, ...} : 'r2 ordered) : 'r3 ordered =
    let
      val nl = Vector.length lRows
      val nr = Vector.length rRows
    in
      if nl = 0 then {spec = spec, rows = Vector.fromList []}
      else if nr = 0 then
        {spec = spec, rows = Vector.tabulate (nl, fn i => merge (Vector.sub (lRows, i), NONE))}
      else
        let
          val gCmp = guardNaN (#compare groupDict)
          val gHash = fn k => (#hash groupDict k) handle OrdHash.NaNKey => raise NaNKey
          val rGroups = V9Oltp.groupRows byRight (gCmp, gHash) rRows
          fun ensureSortedVec rs =
            let
              val arr = Array.fromList rs
              val m = Array.length arr
              fun isMono i =
                if i >= m then true
                else if timeRight (Array.sub (arr, i - 1)) <= timeRight (Array.sub (arr, i)) then isMono (i + 1)
                else false
              val () =
                if isMono 1 then ()
                else ArraySort.sort (fn (a, b) => Real.compare (timeRight a, timeRight b)) arr
            in
              Array.vector arr
            end
          val grpPairs = List.map (fn (g, rs) => (g, ensureSortedVec rs)) rGroups
          val nGrps = List.length grpPairs
          val cap = V9Oltp.nextPow2 (Int.max (16, nGrps * 2))
          val mask = Word.fromInt (cap - 1)
          val head = Array.array (cap, ~1)
          val next = Array.array (nGrps, ~1)
          val grpVec = Vector.fromList grpPairs
          val () =
            let
              fun fill i =
                if i < 0 then ()
                else
                  let
                    val (g, _) = Vector.sub (grpVec, i)
                    val slot = Word.toInt (Word.andb (gHash g, mask))
                  in
                    Array.update (next, i, Array.sub (head, slot));
                    Array.update (head, slot, i);
                    fill (i - 1)
                  end
            in
              fill (nGrps - 1)
            end
          fun findGroup g =
            let
              val _ = gCmp (g, g)
              val slot = Word.toInt (Word.andb (gHash g, mask))
              fun walk j =
                if j < 0 then NONE
                else
                  let val (gk, v) = Vector.sub (grpVec, j)
                  in if gCmp (g, gk) = EQUAL then SOME v else walk (Array.sub (next, j)) end
            in
              walk (Array.sub (head, slot))
            end
          fun withinTol (tl : real, tr : real) : bool =
            case tolerance of
              NONE => true
            | SOME tol => Real.abs (tl - tr) <= tol
          fun pickMatch (tl : real, rVec : 'r2 vector) : 'r2 option =
            let
              val m = Vector.length rVec
              fun check r = if withinTol (tl, timeRight r) then SOME r else NONE
            in
              if m = 0 then NONE
              else
                case direction of
                  Backward =>
                    let
                      val idx = BinarySearch.partitionPoint (fn j => timeRight (Vector.sub (rVec, j)) <= tl) (0, m) - 1
                    in
                      if idx < 0 then NONE else check (Vector.sub (rVec, idx))
                    end
                | Forward =>
                    let
                      val idx = BinarySearch.partitionPoint (fn j => timeRight (Vector.sub (rVec, j)) < tl) (0, m)
                    in
                      if idx >= m then NONE else check (Vector.sub (rVec, idx))
                    end
                | Nearest =>
                    let
                      val hi = BinarySearch.partitionPoint (fn j => timeRight (Vector.sub (rVec, j)) < tl) (0, m)
                      val lo = hi - 1
                    in
                      if lo < 0 then check (Vector.sub (rVec, hi))
                      else if hi >= m then check (Vector.sub (rVec, lo))
                      else
                        let
                          val rLo = Vector.sub (rVec, lo)
                          val rHi = Vector.sub (rVec, hi)
                          val dLo = Real.abs (tl - timeRight rLo)
                          val dHi = Real.abs (timeRight rHi - tl)
                          val chosen = if dHi < dLo then rHi else rLo
                        in
                          check chosen
                        end
                    end
            end
          val outRows =
            Vector.tabulate (nl, fn i =>
              let
                val l = Vector.sub (lRows, i)
                val matchOpt =
                  case findGroup (byLeft l) of
                    NONE => NONE
                  | SOME rVec => pickMatch (timeLeft l, rVec)
              in
                merge (l, matchOpt)
              end)
        in
          {spec = spec, rows = outRows}
        end
    end

  (* ---- I/O, Formatting, REPL, Parity ---- *)

  fun requireColumns (s : 'r spec, who : string) : 'r col_desc list =
    case #columns s of
      [] => raise MissingColumn (who ^ ": relation spec has no column descriptors")
    | cols => cols

  fun fromCsv {config, spec, parseRow} txt =
    let val tab = Csv.parseString config txt
    in fromList spec (List.map (fn row => parseRow (#headers tab, row)) (#rows tab)) end

  fun fromCsvFile {config, spec, parseRow} path =
    let val tab = Csv.parseFile config path
    in fromList spec (List.map (fn row => parseRow (#headers tab, row)) (#rows tab)) end

  fun toCsvTable (config : Csv.config) (rel as Rel {spec = s, ...} : 'r rel) : Csv.table =
    let
      val cols = requireColumns (s, "toCsv")
      val missingTok = case #missingTokens config of tok :: _ => tok | [] => ""
    in
      {
        headers = List.map #name cols,
        rows = List.map (fn r => List.map (fn c => getOpt (#toText c r, missingTok)) cols) (toSortedList rel)
      }
    end

  fun toCsv config rel = Csv.writeString config (toCsvTable config rel)
  fun writeCsv config path rel = Csv.writeFile config path (toCsvTable config rel)

  fun fromJson {spec, parseRow} v =
    let
      val tab =
        case v of
          Json.Array _ => JsonBridge.fromJsonObjects v
        | _ => JsonBridge.fromJsonTable v
    in
      fromList spec (List.map parseRow (#rows tab))
    end

  fun fromJsonString {spec, parseRow} txt =
    fromJson {spec = spec, parseRow = parseRow} (Json.decode txt)

  fun toJson (rel as Rel {spec = s, ...} : 'r rel) : Json.value =
    let
      val cols = requireColumns (s, "toJson")
      val tab : JsonBridge.tabular = {
        columns = List.map (fn c => (#name c, #ty c)) cols,
        rows = List.map (fn r => List.map (fn c => ParityHarness.cellToJson (#toCell c r)) cols) (toSortedList rel)
      }
    in
      JsonBridge.toJsonTable tab
    end

  fun toJsonString rel = Json.encode (toJson rel)

  fun fromSqlite {db, sql, params, spec, parseRow, counter} =
    let
      val rows =
        case counter of
          SOME cnt => SqliteBridge.queryCounted cnt (db, sql, params)
        | NONE => Sqlite.withStmt (db, sql) (fn st => (Sqlite.bindAll (st, params); Sqlite.stepAll st))
    in
      fromList spec (List.map parseRow rows)
    end

  fun toSqlite db {table, dropIfExists, rowValues} (rel as Rel {spec = s, ...} : 'r rel) =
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

  fun toSqliteAuto db {table, dropIfExists} (rel as Rel {spec = s, ...} : 'r rel) =
    let val cols = requireColumns (s, "toSqliteAuto")
    in toSqlite db {table = table, dropIfExists = dropIfExists, rowValues = fn r => List.map (fn c => #toSql c r) cols} rel end

  fun formatFd ((lhs, rhs) : string list * string list) : string =
    "{" ^ String.concatWith ", " lhs ^ "} -> {" ^ String.concatWith ", " rhs ^ "}"

  fun toTableFmtInput (rel as Rel {spec = s, ...} : 'r rel) : TableFmt.input =
    let
      val cols = #columns s
      val colMetas = List.map (fn c => {name = #name c, ty = #ty c, align = TableFmt.alignForType (#ty c)}) cols
      val rows = toSortedList rel
      val cellRows = List.map (fn r => List.map (fn c => #toText c r) cols) rows
      val keyNames = List.map (fn ak => "{" ^ V9Oltp.keyName ak ^ "}") (#keys s)
      val keySum = case keyNames of [] => NONE | _ => SOME (String.concatWith ", " keyNames)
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

  fun toDoc cfg rel = TableFmt.formatDoc cfg (toTableFmtInput rel)
  fun format cfg rel = TableFmt.formatString cfg (toTableFmtInput rel)

  fun toCanonical {workload} (rel as Rel {spec = s, ...} : 'r rel) : ParityHarness.table =
    let val cols = requireColumns (s, "toCanonical")
    in
      ParityHarness.canonicalize {
        variant = "V9",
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
