(* Pure-Library Relation Engine built over --experimental-records (V7 / M8).
   Uses compiler-synthesized _ordHash dictionaries, first-class #lab
   selectors, record extension/update/restriction/merge, persistent AVL/HAMT
   indexing, D6 key-conflict & NaN policies, Darwen FD propagation, Tier-2
   ordered/window/asofJoin operations, DataFrame convenience, and I/O bridges. *)
structure V7Rel :> V7_REL =
struct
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

  (* ---- Keys & Dictionaries ---- *)

  fun guardNaN (cmp : 'k * 'k -> order) (a : 'k, b : 'k) : order =
    cmp (a, b) handle OrdHash.NaNKey => raise NaNKey

  val strictRealDict : real dict = {
    compare = guardNaN (#compare OrdHash.realStrict),
    hash = fn r => (#hash OrdHash.realStrict r) handle OrdHash.NaNKey => raise NaNKey,
    show = #show OrdHash.realStrict
  }

  datatype 'r any_key = AnyKey of {
    name : string,
    attrs : string list,
    keyId : int,
    hashRow : 'r -> word,
    cmpExn : exn * exn -> order,
    toExn : 'r -> exn,
    showRow : 'r -> string
  }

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

  fun key (name : string) (attrs : string list) (get : 'r -> 'k) (d : 'k dict) : ('r, 'k) key =
    let
      val kid = !nextKeyId
      val () = nextKeyId := kid + 1
      exception Box of 'k
      fun unbox (Box x) = x
        | unbox _ = raise Fail "V7Rel: mismatched key box"
      fun cmpE (a, b) = (#compare d (unbox a, unbox b)) handle OrdHash.NaNKey => raise NaNKey
      fun hRow r = (#hash d (get r)) handle OrdHash.NaNKey => raise NaNKey
      fun sRow r = #show d (get r)
      val ak = AnyKey {
        name = name,
        attrs = attrs,
        keyId = kid,
        hashRow = hRow,
        cmpExn = cmpE,
        toExn = fn r => Box (get r),
        showRow = sRow
      }
    in
      {name = name, attrs = attrs, keyId = kid, get = get, dict = d, boxKey = Box, any = ak}
    end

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

  (* ---- Spec & Persistent Indexing ---- *)

  type 'r spec = {
    name : string option,
    policy : index_policy,
    keys : 'r any_key list,
    rowEqual : ('r * 'r -> bool) option,
    columns : 'r col_desc list,
    fds : (string list * string list) list
  }

  fun makeSpec x = x

  structure ExnKey =
  struct
    type ord_key = {cmp : exn * exn -> order, value : exn}
    fun compare (a : ord_key, b : ord_key) : order = (#cmp a) (#value a, #value b)
  end
  structure AvlMap = OrdMapFn (ExnKey)

  datatype ('k, 'v) hamt =
      HEmpty
    | HLeaf of word * ('k * 'v) list
    | HColl of ('k * 'v) list
    | HNode of word * ('k, 'v) hamt vector

  fun popcount (w : word) : int =
    let
      fun go (0w0, acc) = acc
        | go (x, acc) = go (Word.andb (x, x - 0w1), acc + 1)
    in
      go (w, 0)
    end

  fun hamtChunk (h : word, depth : int) : int =
    Word.toInt (Word.andb (Word.>> (h, Word.fromInt (depth * 4)), 0wxF))

  fun vecReplace (v, idx, x) = Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))
  fun vecInsert (v, idx, x) =
    Vector.tabulate (Vector.length v + 1, fn i =>
      if i < idx then Vector.sub (v, i) else if i = idx then x else Vector.sub (v, i - 1))

  fun hamtFind (eq, hash) (root, k) =
    let
      val h = hash k
      fun findB [] = NONE
        | findB ((k', v) :: rest) = if eq (k, k') then SOME v else findB rest
      fun go (d, node) =
        case node of
          HEmpty => NONE
        | HLeaf (lh, b) => if lh = h then findB b else NONE
        | HColl b => findB b
        | HNode (bmp, arr) =>
            let val bit = Word.<< (0w1, Word.fromInt (hamtChunk (h, d)))
            in if Word.andb (bmp, bit) = 0w0 then NONE
               else go (d + 1, Vector.sub (arr, popcount (Word.andb (bmp, bit - 0w1))))
            end
    in
      go (0, root)
    end

  fun hamtInsert (eq, hash) (root, k, v) =
    let
      val h = hash k
      fun putB [] = ([(k, v)], true)
        | putB ((k', v') :: rest) =
            if eq (k, k') then ((k, v) :: rest, false)
            else let val (r, a) = putB rest in ((k', v') :: r, a) end
      fun go (d, node) =
        case node of
          HEmpty => (HLeaf (h, [(k, v)]), true)
        | HLeaf (lh, b) =>
            if lh = h then
              let val (b', a) = putB b in (HLeaf (lh, b'), a) end
            else if d >= 7 then
              (HColl ((k, v) :: b), true)
            else
              let
                val c1 = hamtChunk (lh, d)
                val c2 = hamtChunk (h, d)
              in
                if c1 = c2 then
                  let val (child, _) = go (d + 1, node)
                      val bit = Word.<< (0w1, Word.fromInt c1)
                  in (HNode (bit, Vector.fromList [child]), true) end
                else
                  let
                    val b1 = Word.<< (0w1, Word.fromInt c1)
                    val b2 = Word.<< (0w1, Word.fromInt c2)
                    val n2 = HLeaf (h, [(k, v)])
                    val arr = if c1 < c2 then Vector.fromList [node, n2] else Vector.fromList [n2, node]
                  in (HNode (Word.orb (b1, b2), arr), true) end
              end
        | HColl b => let val (b', a) = putB b in (HColl b', a) end
        | HNode (bmp, arr) =>
            let
              val c = hamtChunk (h, d)
              val bit = Word.<< (0w1, Word.fromInt c)
              val slot = popcount (Word.andb (bmp, bit - 0w1))
            in
              if Word.andb (bmp, bit) = 0w0 then
                (HNode (Word.orb (bmp, bit), vecInsert (arr, slot, HLeaf (h, [(k, v)]))), true)
              else
                let val (child', a) = go (d + 1, Vector.sub (arr, slot))
                in (HNode (bmp, vecReplace (arr, slot, child')), a) end
            end
    in
      #1 (go (0, root))
    end

  fun hamtToList node =
    let
      fun go (HEmpty, acc) = acc
        | go (HLeaf (_, b), acc) = List.foldr (fn ((_, v), a) => v :: a) acc b
        | go (HColl b, acc) = List.foldr (fn ((_, v), a) => v :: a) acc b
        | go (HNode (_, arr), acc) = Vector.foldr (fn (ch, a) => go (ch, a)) acc arr
    in
      go (node, [])
    end

  datatype 'r index_store =
      AvlStore of ('r list) AvlMap.map
    | HashStore of (exn * ('r any_key), 'r list) hamt

  datatype 'r rel = Rel of {
    spec : 'r spec,
    rows : 'r list,
    primary : 'r index_store,
    secondary : (int * 'r index_store) list ref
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

  fun validateSpec (s : 'r spec) : unit =
    case #keys s of
      [] => raise InvalidKeySpec "V7Rel: relation spec requires at least one key"
    | _ => ()

  fun rowsEqual (s : 'r spec) (a : 'r, b : 'r) : bool =
    case #rowEqual s of
      SOME eq => eq (a, b)
    | NONE =>
        (case #columns s of
           [] => false
         | cols =>
             List.all (fn c => ParityHarness.compareCell (#toCell c a, #toCell c b) = EQUAL) cols)

  fun keyMismatchMsg (AnyKey ak : 'r any_key, r : 'r) : string =
    "KeyConflict on " ^ #name ak ^ ": " ^ #showRow ak r

  fun buildIndex (pol : index_policy, ak as AnyKey k : 'r any_key, rows : 'r list) : 'r index_store =
    case pol of
      EagerAvl =>
        let
          val m =
            List.foldl (fn (r, acc) =>
              let
                val ek : ExnKey.ord_key = {cmp = #cmpExn k, value = #toExn k r}
                val _ = #cmpExn k (#value ek, #value ek) (* trigger NaNKey if applicable *)
                val cur = getOpt (AvlMap.find (acc, ek), [])
              in
                AvlMap.insert (acc, ek, r :: cur)
              end) AvlMap.empty rows
        in
          AvlStore m
        end
    | _ =>
        let
          fun eqK ((e1, AnyKey k1), (e2, _)) = (#cmpExn k1 (e1, e2)) = EQUAL
          fun hK (e, AnyKey k1) =
            (* Note: hamtFind uses hash from row or precomputed *)
            0w0
          fun buildRoot ([], root) = root
            | buildRoot (r :: rest, root) =
                let
                  val kv = (#toExn k r, ak)
                  val h = #hashRow k r
                  val cur =
                    let
                      fun findIn (HEmpty) = []
                        | findIn (HLeaf (lh, b)) = if lh = h then
                            (case List.find (fn (k', _) => eqK (kv, k')) b of SOME (_, v) => v | NONE => [])
                          else []
                        | findIn (HColl b) =
                            (case List.find (fn (k', _) => eqK (kv, k')) b of SOME (_, v) => v | NONE => [])
                        | findIn (HNode (bmp, arr)) =
                            let
                              fun loop d (HNode (b, a)) =
                                    let val bit = Word.<< (0w1, Word.fromInt (hamtChunk (h, d)))
                                    in if Word.andb (b, bit) = 0w0 then []
                                       else loop (d + 1) (Vector.sub (a, popcount (Word.andb (b, bit - 0w1))))
                                    end
                                | loop _ n = findIn n
                            in loop 0 root end
                      val _ = #cmpExn k (#1 kv, #1 kv)
                    in findIn root end
                  val root' = hamtInsert (eqK, fn _ => h) (root, kv, r :: cur)
                in
                  buildRoot (rest, root')
                end
        in
          HashStore (buildRoot (rows, HEmpty))
        end

  fun lookupAny (ak as AnyKey k : 'r any_key, store : 'r index_store, probeExn : exn, probeHash : word) : 'r list =
    let
      val _ = #cmpExn k (probeExn, probeExn)
    in
      case store of
        AvlStore m => getOpt (AvlMap.find (m, {cmp = #cmpExn k, value = probeExn}), [])
      | HashStore root =>
          let
            fun eqE (e1, e2) = (#cmpExn k (e1, e2)) = EQUAL
            fun findB [] = []
              | findB (((e', _), v) :: rest) = if eqE (probeExn, e') then v else findB rest
            fun go (d, node) =
              case node of
                HEmpty => []
              | HLeaf (lh, b) => if lh = probeHash then findB b else []
              | HColl b => findB b
              | HNode (bmp, arr) =>
                  let val bit = Word.<< (0w1, Word.fromInt (hamtChunk (probeHash, d)))
                  in if Word.andb (bmp, bit) = 0w0 then []
                     else go (d + 1, Vector.sub (arr, popcount (Word.andb (bmp, bit - 0w1))))
                  end
          in
            go (0, root)
          end
    end

  fun specFds (s : 'r spec) : FdSet.t =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s))
      val keyFds =
        List.map (fn AnyKey ak =>
          {lhs = FdSet.setFromList (#attrs ak), rhs = univ}) (#keys s)
      val explicitFds =
        List.map (fn (l, r) => {lhs = FdSet.setFromList l, rhs = FdSet.setFromList r}) (#fds s)
    in
      FdSet.fromList (keyFds @ explicitFds)
    end

  fun empty (s : 'r spec) : 'r rel =
    let
      val () = validateSpec s
      val primaryKey = List.hd (#keys s)
      val primary = buildIndex (#policy s, primaryKey, [])
    in
      Rel {spec = s, rows = [], primary = primary, secondary = ref []}
    end

  datatype 'r insert_mode = ModeStrict | ModeUpsert | ModeCombine of ('r * 'r -> 'r)

  fun insertWithMode (mode : 'r insert_mode) (r : 'r) (Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
    let
      val () = validateSpec s
      (* Check every declared key for conflicts and NaN keys *)
      val conflicts =
        List.filter (fn ak as AnyKey k =>
          let
            val _ = #cmpExn k (#toExn k r, #toExn k r)
            val _ = #hashRow k r
          in
            List.exists (fn old => #cmpExn k (#toExn k old, #toExn k r) = EQUAL) rows
          end) (#keys s)
      val rows' =
        case conflicts of
          [] => rows @ [r]
        | (ak0 as AnyKey k0) :: _ =>
            (case mode of
               ModeStrict =>
                 let
                   val matching = List.filter (fn old => #cmpExn k0 (#toExn k0 old, #toExn k0 r) = EQUAL) rows
                 in
                   case matching of
                     [old] =>
                       if rowsEqual s (old, r) andalso List.length conflicts = 1 then rows
                       else if rowsEqual s (old, r) andalso
                               List.all (fn AnyKey ki =>
                                 let val ms = List.filter (fn o2 => #cmpExn ki (#toExn ki o2, #toExn ki r) = EQUAL) rows
                                 in List.length ms = 1 andalso rowsEqual s (List.hd ms, r) end) conflicts
                       then rows
                       else raise KeyConflict (keyMismatchMsg (ak0, r))
                   | _ => raise KeyConflict (keyMismatchMsg (ak0, r))
                 end
             | ModeUpsert =>
                 let
                   fun hitsAny old =
                     List.exists (fn AnyKey ki => #cmpExn ki (#toExn ki old, #toExn ki r) = EQUAL) (#keys s)
                   val kept = List.filter (not o hitsAny) rows
                 in
                   kept @ [r]
                 end
             | ModeCombine comb =>
                 let
                   fun hitsAny old =
                     List.exists (fn AnyKey ki => #cmpExn ki (#toExn ki old, #toExn ki r) = EQUAL) (#keys s)
                   val (matched, rest) = List.partition hitsAny rows
                 in
                   case matched of
                     [old] => rest @ [comb (old, r)]
                   | _ => raise KeyConflict (keyMismatchMsg (ak0, r))
                 end)
      val pk = List.hd (#keys s)
      val primary' = buildIndex (#policy s, pk, rows')
    in
      Rel {spec = s, rows = rows', primary = primary', secondary = ref []}
    end

  fun insert r rel = insertWithMode ModeStrict r rel
  fun upsert r rel = insertWithMode ModeUpsert r rel
  fun insertWith f r rel = insertWithMode (ModeCombine f) r rel

  fun singleton (s : 'r spec) (r : 'r) : 'r rel =
    insert r (empty s)

  fun fromList (s : 'r spec) (xs : 'r list) : 'r rel =
    List.foldl (fn (r, acc) => insert r acc) (empty s) xs

  fun toList (Rel {rows, ...} : 'r rel) : 'r list = rows

  fun toSortedList (Rel {spec = s, rows, ...} : 'r rel) : 'r list =
    case #keys s of
      [] => rows
    | AnyKey pk :: _ =>
        ListSort.sort (fn (a, b) => #cmpExn pk (#toExn pk a, #toExn pk b)) rows

  fun size (Rel {rows, ...} : 'r rel) : int = List.length rows
  fun isEmpty rel = size rel = 0
  fun specOf (Rel {spec, ...} : 'r rel) = spec
  fun fdsOf (Rel {spec, ...} : 'r rel) = specFds spec

  fun candidateKeys (Rel {spec = s, ...} : 'r rel) : string list list =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s))
      val fds = specFds s
      val cks = FdSet.candidateKeys {universe = univ, fds = fds, maxKeys = 16}
    in
      List.map FdSet.setToList cks
    end

  fun verifyFds (get : 'r * string -> string) (rel as Rel {rows, ...} : 'r rel) : (FdSet.fd * 'r * 'r) option =
    FdSet.verifyOnRows {fds = fdsOf rel, get = get} rows

  fun delete (pred : 'r -> bool) (Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
    let
      val rows' = List.filter (not o pred) rows
      val primary' = buildIndex (#policy s, List.hd (#keys s), rows')
    in
      Rel {spec = s, rows = rows', primary = primary', secondary = ref []}
    end

  fun lookup (k : ('r, 'k) key) (v : 'k) (Rel {spec = s, rows, primary, secondary} : 'r rel) : 'r list =
    let
      val AnyKey ak0 = List.hd (#keys s)
      val probeE = (#boxKey k) v
      val probeH = (#hash (#dict k) v) handle OrdHash.NaNKey => raise NaNKey
    in
      if #keyId k = #keyId ak0 then
        lookupAny (#any k, primary, probeE, probeH)
      else
        case List.find (fn (kid, _) => kid = #keyId k) (!secondary) of
          SOME (_, st) => lookupAny (#any k, st, probeE, probeH)
        | NONE =>
            let
              val st = buildIndex (#policy s, #any k, rows)
              val () = case #policy s of LazyMemo => secondary := (#keyId k, st) :: !secondary | _ => ()
            in
              lookupAny (#any k, st, probeE, probeH)
            end
    end

  fun rangeLookup (k : ('r, 'k) key) (lo : 'k option) (hi : 'k option) (Rel {rows, ...} : 'r rel) : 'r list =
    let
      val cmp = guardNaN (#compare (#dict k))
      val _ = Option.app (fn x => ignore (cmp (x, x))) lo
      val _ = Option.app (fn x => ignore (cmp (x, x))) hi
      fun inRange r =
        let
          val kv = #get k r
          val okLo = case lo of NONE => true | SOME a => cmp (kv, a) <> LESS
          val okHi = case hi of NONE => true | SOME b => cmp (kv, b) <> GREATER
        in
          okLo andalso okHi
        end
    in
      ListSort.sort (fn (a, b) => cmp (#get k a, #get k b)) (List.filter inRange rows)
    end

  (* ---- Relational Algebra with Darwen FD Propagation ---- *)

  fun select (pred : 'r -> bool) (Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
    let
      val rows' = List.filter pred rows
      val primary' = buildIndex (#policy s, List.hd (#keys s), rows')
    in
      Rel {spec = s, rows = rows', primary = primary', secondary = ref []}
    end

  fun selectWithFds (hints : FdSet.select_hint list) (pred : 'r -> bool) (rel as Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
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
      val rows' = List.filter pred rows
      val primary' = buildIndex (#policy s', List.hd (#keys s'), rows')
    in
      Rel {spec = s', rows = rows', primary = primary', secondary = ref []}
    end

  fun project {keep : string list, spec = sOpt : 'r2 spec option, proj : 'r -> 'r2} (rel as Rel {spec = s1, rows, ...} : 'r rel) : 'r2 rel =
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
      val () = if keyOk then () else raise InvalidKeySpec "V7Rel.project drops all candidate keys"
      val s2 =
        case sOpt of
          SOME sp =>
            let
              val mergedFds = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds sp
            in
              {name = #name sp, policy = #policy sp, keys = #keys sp, rowEqual = #rowEqual sp, columns = #columns sp, fds = mergedFds}
            end
        | NONE => raise InvalidKeySpec "V7Rel.project requires target spec"
      val rawRows = List.map proj rows
      (* Deduplicate identical projected rows *)
      val pk2 = List.hd (#keys s2)
      val acc0 = empty s2
    in
      List.foldl (fn (r, a) => insert r a) acc0 rawRows
    end

  fun extend {newAttr : string, deps : string list, spec = s2 : 'r2 spec, f : 'r -> 'r2} (Rel {spec = s1, rows, ...} : 'r rel) : 'r2 rel =
    let
      val prop = FdSet.propagateExtend {fds = specFds s1, deps = FdSet.setFromList deps, newAttr = newAttr}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s2
      val s2' : 'r2 spec = {
        name = #name s2, policy = #policy s2, keys = #keys s2,
        rowEqual = #rowEqual s2, columns = #columns s2, fds = fds'
      }
    in
      fromList s2' (List.map f rows)
    end

  fun rename {mapping : (string * string) list, spec = s2 : 'r2 spec, f : 'r -> 'r2} (Rel {spec = s1, rows, ...} : 'r rel) : 'r2 rel =
    let
      val prop = FdSet.propagateRename {fds = specFds s1, mapping = mapping}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s2
      val s2' : 'r2 spec = {
        name = #name s2, policy = #policy s2, keys = #keys s2,
        rowEqual = #rowEqual s2, columns = #columns s2, fds = fds'
      }
    in
      fromList s2' (List.map f rows)
    end

  fun update (f : 'r -> 'r) (Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
    fromList s (List.map f rows)

  fun containsRow (s : 'r spec, rows : 'r list, r : 'r) : bool =
    let val AnyKey pk = List.hd (#keys s)
    in List.exists (fn x => #cmpExn pk (#toExn pk x, #toExn pk r) = EQUAL) rows end

  fun union (r1 as Rel {spec = s1, rows = rows1, ...} : 'r rel, r2 as Rel {spec = s2, rows = rows2, ...} : 'r rel) : 'r rel =
    let
      val univ = FdSet.setFromList (List.map #name (#columns s1))
      val prop = FdSet.propagateUnion {universe = univ, left = fdsOf r1, right = fdsOf r2}
      val s' : 'r spec = {
        name = #name s1, policy = #policy s1, keys = #keys s1, rowEqual = #rowEqual s1,
        columns = #columns s1,
        fds = List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)
      }
    in
      fromList s' (rows1 @ rows2)
    end

  fun difference (Rel {spec = s1, rows = rows1, ...} : 'r rel, Rel {spec = s2, rows = rows2, ...} : 'r rel) : 'r rel =
    fromList s1 (List.filter (fn r => not (containsRow (s2, rows2, r))) rows1)

  fun intersect (Rel {spec = s1, rows = rows1, ...} : 'r rel, Rel {spec = s2, rows = rows2, ...} : 'r rel) : 'r rel =
    fromList s1 (List.filter (fn r => containsRow (s2, rows2, r)) rows1)

  fun product (s3 : 'r3 spec) (combine : 'r1 * 'r2 -> 'r3) (Rel {rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val pairs = List.concat (List.map (fn a => List.map (fn b => combine (a, b)) r2s) r1s)
    in
      fromList s3 pairs
    end

  fun buildJoinBuckets (rightKey : 'r2 -> 'k, d : 'k dict, rows2 : 'r2 list) =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
    in
      List.foldl (fn (r, root) =>
        let
          val k = rightKey r
          val _ = cmp (k, k)
          val cur = getOpt (hamtFind (eqK, hash) (root, k), [])
        in
          hamtInsert (eqK, hash) (root, k, cur @ [r])
        end) HEmpty rows2
    end

  fun equijoinOn {leftKey, rightKey, dict, eqPairs, spec = s3, merge}
                 (rel1 as Rel {rows = r1s, ...} : 'r1 rel, rel2 as Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val cmp = guardNaN (#compare dict)
      val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets = buildJoinBuckets (rightKey, dict, r2s)
      val joined =
        List.concat (List.map (fn l =>
          let
            val k = leftKey l
            val _ = cmp (k, k)
            val ms = getOpt (hamtFind (eqK, hash) (buckets, k), [])
          in
            List.map (fn r => merge (l, r)) ms
          end) r1s)
      val prop = FdSet.propagateJoin {left = fdsOf rel1, right = fdsOf rel2, eqPairs = eqPairs}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s3
      val s3' : 'r3 spec = {
        name = #name s3, policy = #policy s3, keys = #keys s3,
        rowEqual = #rowEqual s3, columns = #columns s3, fds = fds'
      }
    in
      fromList s3' joined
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
                (Rel {rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val matched =
        List.concat (List.map (fn a =>
          List.foldr (fn (b, acc) => if pred (a, b) then merge (a, b) :: acc else acc) [] r2s) r1s)
    in
      fromList s3 matched
    end

  fun semijoin (lk : 'r1 -> 'k) (rk : 'r2 -> 'k) (d : 'k dict)
               (Rel {spec = s1, rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r1 rel =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets = buildJoinBuckets (rk, d, r2s)
      val kept = List.filter (fn l => Option.isSome (hamtFind (eqK, hash) (buckets, lk l))) r1s
    in
      fromList s1 kept
    end

  fun antijoin (lk : 'r1 -> 'k) (rk : 'r2 -> 'k) (d : 'k dict)
               (Rel {spec = s1, rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r1 rel =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets = buildJoinBuckets (rk, d, r2s)
      val kept = List.filter (fn l => not (Option.isSome (hamtFind (eqK, hash) (buckets, lk l)))) r1s
    in
      fromList s1 kept
    end

  fun leftJoin {leftKey, rightKey, dict, spec = s3, onMatch, onLeftOnly}
               (rel1 as Rel {spec = s1, rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val cmp = guardNaN (#compare dict)
      val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets = buildJoinBuckets (rightKey, dict, r2s)
      val rows3 =
        List.concat (List.map (fn l =>
          case hamtFind (eqK, hash) (buckets, leftKey l) of
            SOME (r :: rs) => List.map (fn x => onMatch (l, x)) (r :: rs)
          | _ => [onLeftOnly l]) r1s)
      val leftAttrs = FdSet.setFromList (List.map #name (#columns s1))
      val prop = FdSet.propagateLeftJoin {left = fdsOf rel1, leftAttrs = leftAttrs}
      val fds' = (List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs)) (FdSet.toList prop)) @ #fds s3
      val s3' : 'r3 spec = {
        name = #name s3, policy = #policy s3, keys = #keys s3,
        rowEqual = #rowEqual s3, columns = #columns s3, fds = fds'
      }
    in
      fromList s3' rows3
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
               (Rel {rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val cmp = guardNaN (#compare dict)
      val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val rightBuckets = buildJoinBuckets (rightKey, dict, r2s)
      val leftBuckets = buildJoinBuckets (leftKey, dict, r1s)
      val leftAndMatch =
        List.concat (List.map (fn l =>
          case hamtFind (eqK, hash) (rightBuckets, leftKey l) of
            SOME (r :: rs) => List.map (fn x => onMatch (l, x)) (r :: rs)
          | _ => [onLeftOnly l]) r1s)
      val rightOnly =
        List.foldr (fn (r, acc) =>
          case hamtFind (eqK, hash) (leftBuckets, rightKey r) of
            NONE => onRightOnly r :: acc
          | _ => acc) [] r2s
    in
      fromList s3 (leftAndMatch @ rightOnly)
    end

  fun divide {groupKey, groupDict, matchKey, divKey, matchDict, spec = s3, mkRow}
             (Rel {rows = r1s, ...} : 'r1 rel, Rel {rows = r2s, ...} : 'r2 rel) : 'r3 rel =
    let
      val gCmp = guardNaN (#compare groupDict)
      val gHash = fn k => (#hash groupDict k) handle OrdHash.NaNKey => raise NaNKey
      val mCmp = guardNaN (#compare matchDict)
      val mHash = fn k => (#hash matchDict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqG (a, b) = gCmp (a, b) = EQUAL
      fun eqM (a, b) = mCmp (a, b) = EQUAL
      val reqKeys = List.map divKey r2s
      val buckets =
        List.foldl (fn (r, root) =>
          let
            val gk = groupKey r
            val cur = getOpt (hamtFind (eqG, gHash) (root, gk), [])
          in
            hamtInsert (eqG, gHash) (root, gk, cur @ [r])
          end) HEmpty r1s
      val groups = hamtToList buckets
      val winners =
        List.foldr (fn (grpRows, acc) =>
          case grpRows of
            [] => acc
          | rep :: _ =>
              let
                val grpMatches = List.map matchKey grpRows
                val ok = List.all (fn req => List.exists (fn m => eqM (m, req)) grpMatches) reqKeys
              in
                if ok then mkRow rep :: acc else acc
              end) [] groups
    in
      fromList s3 winners
    end

  (* ---- Aggregates & Grouping ---- *)

  structure Agg =
  struct
    type ('r, 'a) t = 'r list -> 'a

    val count : ('r, int) t = fn rs => List.length rs

    fun countDistinct (get : 'r -> 'k) (d : 'k dict) (rs : 'r list) : int =
      let
        val cmp = guardNaN (#compare d)
        val sorted = ListSort.sort cmp (List.map get rs)
        fun dedup [] = 0
          | dedup [x] = 1
          | dedup (x :: (rest as y :: _)) =
              if cmp (x, y) = EQUAL then dedup rest else 1 + dedup rest
      in
        dedup sorted
      end

    fun sumInt (get : 'r -> int) (rs : 'r list) : int =
      List.foldl (fn (r, s) => s + get r) 0 rs

    fun sumReal (get : 'r -> real) (rs : 'r list) : real =
      List.foldl (fn (r, s) => s + get r) 0.0 rs

    fun mean (get : 'r -> real) (rs : 'r list) : real =
      case rs of
        [] => raise EmptyRelation "Agg.mean: empty group"
      | _ => sumReal get rs / Real.fromInt (List.length rs)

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
      let val n = List.length rs
      in
        if n = 0 then raise EmptyRelation "Agg.variance: empty group"
        else if n = 1 then 0.0
        else
          let
            val m = mean get rs
            val ss = List.foldl (fn (r, a) => let val d = get r - m in a + d * d end) 0.0 rs
          in
            ss / Real.fromInt (n - 1)
          end
      end

    fun std (get : 'r -> real) (rs : 'r list) : real =
      Math.sqrt (variance get rs)

    fun quantile (q : real) (get : 'r -> real) (rs : 'r list) : real =
      case rs of
        [] => raise EmptyRelation "Agg.quantile: empty group"
      | _ =>
          let
            val xs = Vector.fromList (ListSort.sort Real.compare (List.map get rs))
            val n = Vector.length xs
            val pos = q * Real.fromInt (n - 1)
            val lo = Real.floor pos
            val hi = Real.ceil pos
            val frac = pos - Real.fromInt lo
            val vlo = Vector.sub (xs, lo)
            val vhi = Vector.sub (xs, hi)
          in
            vlo + frac * (vhi - vlo)
          end

    fun median get rs = quantile 0.5 get rs
    fun collect get rs = List.map get rs
    fun map f a rs = f (a rs)
    fun custom f = f
    fun run a rs = a rs
  end

  fun groupBy {by, byAttrs, aggAttrs, dict, spec = s2, build} (rel as Rel {spec = s1, rows, ...} : 'r rel) : 'out rel =
    let
      val cmp = guardNaN (#compare dict)
      val hash = fn k => (#hash dict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets =
        List.foldl (fn (r, root) =>
          let
            val k = by r
            val _ = cmp (k, k)
            val cur = getOpt (hamtFind (eqK, hash) (root, k), (k, []))
          in
            hamtInsert (eqK, hash) (root, k, (#1 cur, #2 cur @ [r]))
          end) HEmpty rows
      val groups = hamtToList buckets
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
            (Rel {rows, ...} : 'r rel) : 'out rel =
    let
      val cmp = guardNaN (#compare rowDict)
      val hash = fn k => (#hash rowDict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val buckets =
        List.foldl (fn (r, root) =>
          let
            val k = rowKey r
            val cur = getOpt (hamtFind (eqK, hash) (root, k), (k, []))
          in
            hamtInsert (eqK, hash) (root, k, (#1 cur, #2 cur @ [r]))
          end) HEmpty rows
      val outRows =
        List.map (fn (k, grp) =>
          let
            val cells =
              List.map (fn cv =>
                let val sub = List.filter (fn r => colEq (colSelector r, cv)) grp
                in agg sub end) colVals
          in
            build (k, cells)
          end) (hamtToList buckets)
    in
      fromList spec outRows
    end

  fun melt {spec, cols, build} (Rel {rows, ...} : 'r rel) : 'out rel =
    let
      val outRows =
        List.concat (List.map (fn r =>
          List.map (fn (name, get) => build (r, name, get r)) cols) rows)
    in
      fromList spec outRows
    end

  fun explode {spec, items, build} (Rel {rows, ...} : 'r rel) : 'out rel =
    let
      val outRows =
        List.concat (List.map (fn r =>
          List.map (fn item => build (r, item)) (items r)) rows)
    in
      fromList spec outRows
    end

  fun describe (rel as Rel {spec = s, rows, ...} : 'r rel) : describe_row list =
    let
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
                         val sorted = Vector.fromList (ListSort.sort Real.compare vals)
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
                             val vlo = Vector.sub (sorted, lo)
                             val vhi = Vector.sub (sorted, hi)
                           in vlo + frac * (vhi - vlo) end
                       in
                         {column = #name c, count = cnt, nullCount = nulls,
                          mean = SOME m, std = sd,
                          min = SOME (Vector.sub (sorted, 0)),
                          q25 = SOME (qAt 0.25),
                          median = SOME (qAt 0.5),
                          q75 = SOME (qAt 0.75),
                          max = SOME (Vector.sub (sorted, cnt - 1))}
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

  fun dropDuplicates (get : 'r -> 'k) (d : 'k dict) (mode : keep_mode) (Rel {spec = s, rows, ...} : 'r rel) : 'r rel =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val orderedInput = case mode of KeepFirst => rows | KeepLast => List.rev rows
      val (_, keptRev) =
        List.foldl (fn (r, (seen, acc)) =>
          let val k = get r
          in
            case hamtFind (eqK, hash) (seen, k) of
              SOME () => (seen, acc)
            | NONE => (hamtInsert (eqK, hash) (seen, k, ()), r :: acc)
          end) (HEmpty, []) orderedInput
      val outRows = case mode of KeepFirst => List.rev keptRev | KeepLast => keptRev
    in
      fromList s outRows
    end

  fun fillMissing f rel = update f rel
  fun dropMissing pred rel = select pred rel

  (* ---- Tier 2 Ordered & Window Layer ---- *)

  fun orderBy (get : 'r -> 'k) (d : 'k dict) (Rel {spec = s, rows, ...} : 'r rel) : 'r ordered =
    let
      val cmp = guardNaN (#compare d)
      val sorted = ListSort.sort (fn (a, b) => cmp (get a, get b)) rows
    in
      {spec = s, rows = Vector.fromList sorted}
    end

  fun orderByDesc (get : 'r -> 'k) (d : 'k dict) (Rel {spec = s, rows, ...} : 'r rel) : 'r ordered =
    let
      val cmp = guardNaN (#compare d)
      val sorted = ListSort.sort (fn (a, b) => cmp (get b, get a)) rows
    in
      {spec = s, rows = Vector.fromList sorted}
    end

  fun orderByCmp (cmp : 'r * 'r -> order) (Rel {spec = s, rows, ...} : 'r rel) : 'r ordered =
    {spec = s, rows = Vector.fromList (ListSort.sort cmp rows)}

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
    fromList s (Vector.foldr op:: [] rows)

  fun partitionBy (get : 'r -> 'k) (d : 'k dict) ({spec = s, rows} : 'r ordered) : ('k * 'r ordered) list =
    let
      val cmp = guardNaN (#compare d)
      val hash = fn k => (#hash d k) handle OrdHash.NaNKey => raise NaNKey
      fun eqK (a, b) = cmp (a, b) = EQUAL
      val (root, orderRev) =
        Vector.foldl (fn (r, (rt, ks)) =>
          let
            val k = get r
            val _ = cmp (k, k)
          in
            case hamtFind (eqK, hash) (rt, k) of
              NONE => (hamtInsert (eqK, hash) (rt, k, [r]), k :: ks)
            | SOME rs => (hamtInsert (eqK, hash) (rt, k, rs @ [r]), ks)
          end) (HEmpty, []) rows
      val ks = List.rev orderRev
    in
      List.map (fn k =>
        (k, {spec = s, rows = Vector.fromList (getOpt (hamtFind (eqK, hash) (root, k), []))})) ks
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
    in
      List.tabulate (n, fn i =>
        let
          val ti = time (Vector.sub (rows, i))
          fun collect j acc =
            if j < 0 then acc
            else
              let val r = Vector.sub (rows, j)
              in if ti - time r <= span then collect (j - 1) (r :: acc) else acc end
        in
          f (collect i [])
        end)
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
      val gCmp = guardNaN (#compare groupDict)
      val gHash = fn k => (#hash groupDict k) handle OrdHash.NaNKey => raise NaNKey
      fun eqG (a, b) = gCmp (a, b) = EQUAL
      val rBuckets =
        Vector.foldl (fn (r, rt) =>
          let
            val g = byRight r
            val cur = getOpt (hamtFind (eqG, gHash) (rt, g), [])
          in
            hamtInsert (eqG, gHash) (rt, g, cur @ [r])
          end) HEmpty rRows
      fun withinTol (tl : real, tr : real) : bool =
        case tolerance of
          NONE => true
        | SOME tol => Real.abs (tl - tr) <= tol
      fun pickMatch (l : 'r1, cand : 'r2 list) : 'r2 option =
        let val tl = timeLeft l
        in
          case direction of
            Backward =>
              let
                val eligible = List.filter (fn r => timeRight r <= tl andalso withinTol (tl, timeRight r)) cand
              in
                List.foldl (fn (r, best) =>
                  case best of
                    NONE => SOME r
                  | SOME b => if timeRight r >= timeRight b then SOME r else SOME b) NONE eligible
              end
          | Forward =>
              let
                val eligible = List.filter (fn r => timeRight r >= tl andalso withinTol (tl, timeRight r)) cand
              in
                List.foldl (fn (r, best) =>
                  case best of
                    NONE => SOME r
                  | SOME b => if timeRight r < timeRight b then SOME r else SOME b) NONE eligible
              end
          | Nearest =>
              let
                val eligible = List.filter (fn r => withinTol (tl, timeRight r)) cand
              in
                List.foldl (fn (r, best) =>
                  case best of
                    NONE => SOME r
                  | SOME b =>
                      if Real.abs (timeRight r - tl) < Real.abs (timeRight b - tl) then SOME r else SOME b) NONE eligible
              end
        end
      val outRows =
        Vector.tabulate (Vector.length lRows, fn i =>
          let
            val l = Vector.sub (lRows, i)
            val cand = getOpt (hamtFind (eqG, gHash) (rBuckets, byLeft l), [])
          in
            merge (l, pickMatch (l, cand))
          end)
    in
      {spec = spec, rows = outRows}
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
      val keyNames = List.map (fn AnyKey ak => "{" ^ #name ak ^ "}") (#keys s)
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
        variant = "V7",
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
