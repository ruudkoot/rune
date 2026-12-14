(* Pluggable persistent indexing engines for V1 Parametric Record Relations:
   EagerAvl (OrdMapFn), EagerHash (16-way persistent HAMT), and LazyMemo
   (primary index + on-demand ref-memoized secondary indexes). *)
structure V1Index =
struct
  datatype index_policy = EagerAvl | EagerHash | LazyMemo

  fun policyToString (p : index_policy) : string =
    case p of
      EagerAvl => "EagerAvl"
    | EagerHash => "EagerHash"
    | LazyMemo => "LazyMemo"

  (* ---- Ordered AVL map over universal keys via lib/collections OrdMapFn ---- *)

  structure AvlKey =
  struct
    type ord_key = {
      id : int,
      cmp : exn * exn -> order,
      value : exn
    }

    fun compare (a : ord_key, b : ord_key) : order =
      if #id a = #id b then (#cmp a) (#value a, #value b)
      else Int.compare (#id a, #id b)
  end

  structure AvlMap = OrdMapFn (AvlKey)

  (* ---- 16-way persistent Hash Array Mapped Trie (HAMT) ---- *)

  datatype ('k, 'v) hamt =
      HEmpty
    | HLeaf of word * ('k * 'v) list
    | HColl of ('k * 'v) list
    | HNode of word * ('k, 'v) hamt vector

  type ('k, 'v) hash_map = {
    size : int,
    root : ('k, 'v) hamt
  }

  val hamtMaxDepth = 7

  fun popcount (w : word) : int =
    let
      fun go (0w0, acc) = acc
        | go (x, acc) = go (Word.andb (x, x - 0w1), acc + 1)
    in
      go (w, 0)
    end

  fun hamtChunk (h : word, depth : int) : int =
    Word.toInt (Word.andb (Word.>> (h, Word.fromInt (depth * 4)), 0wxF))

  fun hamtBit (idx : int) : word =
    Word.<< (0w1, Word.fromInt idx)

  fun hamtSlot (bmp : word, bit : word) : int =
    popcount (Word.andb (bmp, bit - 0w1))

  fun vecReplace (v : 'a vector, idx : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))

  fun vecInsert (v : 'a vector, idx : int, x : 'a) : 'a vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n + 1, fn i =>
        if i < idx then Vector.sub (v, i)
        else if i = idx then x
        else Vector.sub (v, i - 1))
    end

  fun vecRemove (v : 'a vector, idx : int) : 'a vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n - 1, fn i =>
        if i < idx then Vector.sub (v, i)
        else Vector.sub (v, i + 1))
    end

  val emptyHashMap : ('k, 'v) hash_map = {size = 0, root = HEmpty}

  fun hashSize (m : ('k, 'v) hash_map) : int = #size m

  fun hashFind (eq : 'k * 'k -> bool, hash : 'k -> word)
               (m : ('k, 'v) hash_map, k : 'k) : 'v option =
    let
      val h = hash k
      fun findBucket [] = NONE
        | findBucket ((k', v) :: rest) =
            if eq (k, k') then SOME v else findBucket rest
      fun go (depth, node) =
        case node of
          HEmpty => NONE
        | HLeaf (lh, bucket) =>
            if lh = h then findBucket bucket else NONE
        | HColl bucket => findBucket bucket
        | HNode (bmp, children) =>
            let
              val bit = hamtBit (hamtChunk (h, depth))
            in
              if Word.andb (bmp, bit) = 0w0 then NONE
              else go (depth + 1, Vector.sub (children, hamtSlot (bmp, bit)))
            end
    in
      go (0, #root m)
    end

  fun hashInsertWith (eq : 'k * 'k -> bool, hash : 'k -> word)
                     (combine : 'v option * 'v -> 'v)
                     (m : ('k, 'v) hash_map, k : 'k, v : 'v) : ('k, 'v) hash_map =
    let
      val h = hash k
      fun insBucket [] = ([(k, combine (NONE, v))], true)
        | insBucket ((k', v') :: rest) =
            if eq (k, k') then
              ((k', combine (SOME v', v)) :: rest, false)
            else
              let
                val (rest', added) = insBucket rest
              in
                ((k', v') :: rest', added)
              end
      fun mergeTwo (depth, h1, b1, h2, k2, v2) =
        if depth >= hamtMaxDepth then
          HColl ((k2, combine (NONE, v2)) :: b1)
        else
          let
            val idx1 = hamtChunk (h1, depth)
            val idx2 = hamtChunk (h2, depth)
            val bit1 = hamtBit idx1
            val bit2 = hamtBit idx2
          in
            if idx1 = idx2 then
              let
                val child = mergeTwo (depth + 1, h1, b1, h2, k2, v2)
              in
                HNode (bit1, Vector.fromList [child])
              end
            else
              let
                val leaf1 = HLeaf (h1, b1)
                val leaf2 = HLeaf (h2, [(k2, combine (NONE, v2))])
                val children =
                  if idx1 < idx2 then Vector.fromList [leaf1, leaf2]
                  else Vector.fromList [leaf2, leaf1]
              in
                HNode (Word.orb (bit1, bit2), children)
              end
          end
      fun go (depth, node) =
        case node of
          HEmpty => (HLeaf (h, [(k, combine (NONE, v))]), true)
        | HLeaf (lh, bucket) =>
            if lh = h then
              let val (b', added) = insBucket bucket
              in (HLeaf (lh, b'), added) end
            else
              (mergeTwo (depth, lh, bucket, h, k, v), true)
        | HColl bucket =>
            let val (b', added) = insBucket bucket
            in (HColl b', added) end
        | HNode (bmp, children) =>
            let
              val idx = hamtChunk (h, depth)
              val bit = hamtBit idx
              val slot = hamtSlot (bmp, bit)
            in
              if Word.andb (bmp, bit) = 0w0 then
                let
                  val leaf = HLeaf (h, [(k, combine (NONE, v))])
                in
                  (HNode (Word.orb (bmp, bit), vecInsert (children, slot, leaf)), true)
                end
              else
                let
                  val (child', added) = go (depth + 1, Vector.sub (children, slot))
                in
                  (HNode (bmp, vecReplace (children, slot, child')), added)
                end
            end
      val (root', added) = go (0, #root m)
    in
      {size = if added then #size m + 1 else #size m, root = root'}
    end

  fun hashRemove (eq : 'k * 'k -> bool, hash : 'k -> word)
                 (m : ('k, 'v) hash_map, k : 'k) : ('k, 'v) hash_map =
    let
      val h = hash k
      fun remBucket [] = ([], false)
        | remBucket ((k', v') :: rest) =
            if eq (k, k') then (rest, true)
            else
              let val (rest', removed) = remBucket rest
              in ((k', v') :: rest', removed) end
      fun go (depth, node) =
        case node of
          HEmpty => (HEmpty, false)
        | HLeaf (lh, bucket) =>
            if lh <> h then (node, false)
            else
              let val (b', removed) = remBucket bucket
              in
                if not removed then (node, false)
                else if null b' then (HEmpty, true)
                else (HLeaf (lh, b'), true)
              end
        | HColl bucket =>
            let val (b', removed) = remBucket bucket
            in
              if not removed then (node, false)
              else if null b' then (HEmpty, true)
              else (HColl b', true)
            end
        | HNode (bmp, children) =>
            let
              val idx = hamtChunk (h, depth)
              val bit = hamtBit idx
            in
              if Word.andb (bmp, bit) = 0w0 then (node, false)
              else
                let
                  val slot = hamtSlot (bmp, bit)
                  val (child', removed) = go (depth + 1, Vector.sub (children, slot))
                in
                  if not removed then (node, false)
                  else
                    case child' of
                      HEmpty =>
                        let
                          val bmp' = Word.andb (bmp, Word.notb bit)
                          val children' = vecRemove (children, slot)
                        in
                          if Vector.length children' = 0 then (HEmpty, true)
                          else if Vector.length children' = 1 then
                            (case Vector.sub (children', 0) of
                               (single as HLeaf _) => (single, true)
                             | (single as HColl _) => (single, true)
                             | _ => (HNode (bmp', children'), true))
                          else (HNode (bmp', children'), true)
                        end
                    | _ => (HNode (bmp, vecReplace (children, slot, child')), true)
                end
            end
      val (root', removed) = go (0, #root m)
    in
      if not removed then m
      else {size = #size m - 1, root = root'}
    end

  fun hashFold (f : 'k * 'v * 'a -> 'a) (init : 'a) (m : ('k, 'v) hash_map) : 'a =
    let
      fun foldBucket ([], acc) = acc
        | foldBucket ((k, v) :: rest, acc) = foldBucket (rest, f (k, v, acc))
      fun go (node, acc) =
        case node of
          HEmpty => acc
        | HLeaf (_, bucket) => foldBucket (bucket, acc)
        | HColl bucket => foldBucket (bucket, acc)
        | HNode (_, children) =>
            Vector.foldl (fn (ch, a) => go (ch, a)) acc children
    in
      go (#root m, init)
    end

  (* ---- Key Descriptors (typed + existentially erased) ---- *)

  val nextKeyId : int ref = ref 1

  fun freshKeyId () : int =
    let val id = !nextKeyId
    in nextKeyId := id + 1; id end

  type ('r, 'k) key = {
    id : int,
    name : string,
    unique : bool,
    get : 'r -> 'k,
    ordHash : 'k OrdHash.t,
    pack : 'k -> exn,
    unpack : exn -> 'k option
  }

  type 'r any_key = {
    id : int,
    name : string,
    unique : bool,
    extract : 'r -> exn,
    compareExn : exn * exn -> order,
    hashExn : exn -> word,
    showExn : exn -> string,
    validateExn : exn -> unit
  }

  fun mkKey {name : string, unique : bool, get : 'r -> 'k, ordHash : 'k OrdHash.t} : ('r, 'k) key =
    let
      exception Box of 'k
      fun pack k = Box k
      fun unpack (Box k) = SOME k
        | unpack _ = NONE
    in
      {
        id = freshKeyId (),
        name = name,
        unique = unique,
        get = get,
        ordHash = ordHash,
        pack = pack,
        unpack = unpack
      }
    end

  fun anyKey (k : ('r, 'k) key) : 'r any_key =
    let
      fun unbox (e : exn) : 'k =
        case #unpack k e of
          SOME v => v
        | NONE => raise Fail ("V1Index: key type mismatch on key '" ^ #name k ^ "'")
      fun cmp (e1, e2) = #compare (#ordHash k) (unbox e1, unbox e2)
      fun h e = #hash (#ordHash k) (unbox e)
      fun sh e = #show (#ordHash k) (unbox e)
      fun validate e =
        let
          val v = unbox e
          val _ = #hash (#ordHash k) v
          val _ = #compare (#ordHash k) (v, v)
        in
          ()
        end
    in
      {
        id = #id k,
        name = #name k,
        unique = #unique k,
        extract = fn r => #pack k (#get k r),
        compareExn = cmp,
        hashExn = h,
        showExn = sh,
        validateExn = validate
      }
    end

  (* ---- Unified Persistent Index Engine (AVL or HAMT) ---- *)

  datatype 'v engine =
      AvlEng of {
        keyId : int,
        cmp : exn * exn -> order,
        map : 'v AvlMap.map
      }
    | HashEng of {
        keyId : int,
        cmp : exn * exn -> order,
        eq : exn * exn -> bool,
        hash : exn -> word,
        map : (exn, 'v) hash_map
      }

  fun mkAvl (ak : 'r any_key) : 'v engine =
    AvlEng {
      keyId = #id ak,
      cmp = #compareExn ak,
      map = AvlMap.empty
    }

  fun mkHash (ak : 'r any_key) : 'v engine =
    let
      val cmp = #compareExn ak
    in
      HashEng {
        keyId = #id ak,
        cmp = cmp,
        eq = fn (a, b) => cmp (a, b) = EQUAL,
        hash = #hashExn ak,
        map = emptyHashMap
      }
    end

  fun mkEngine (policy : index_policy) (ak : 'r any_key) : 'v engine =
    case policy of
      EagerAvl => mkAvl ak
    | EagerHash => mkHash ak
    | LazyMemo => mkHash ak

  fun engSize (e : 'v engine) : int =
    case e of
      AvlEng {map, ...} => AvlMap.numItems map
    | HashEng {map, ...} => hashSize map

  fun engFind (e : 'v engine, k : exn) : 'v option =
    case e of
      AvlEng {keyId, cmp, map} =>
        AvlMap.find (map, {id = keyId, cmp = cmp, value = k})
    | HashEng {eq, hash, map, ...} =>
        hashFind (eq, hash) (map, k)

  fun engInsertWith (combine : 'v option * 'v -> 'v)
                    (e : 'v engine, k : exn, v : 'v) : 'v engine =
    case e of
      AvlEng {keyId, cmp, map} =>
        let
          val ak = {id = keyId, cmp = cmp, value = k}
          val v' = combine (AvlMap.find (map, ak), v)
        in
          AvlEng {keyId = keyId, cmp = cmp, map = AvlMap.insert (map, ak, v')}
        end
    | HashEng {keyId, cmp, eq, hash, map} =>
        HashEng {
          keyId = keyId,
          cmp = cmp,
          eq = eq,
          hash = hash,
          map = hashInsertWith (eq, hash) combine (map, k, v)
        }

  fun engRemove (e : 'v engine, k : exn) : 'v engine =
    case e of
      AvlEng {keyId, cmp, map} =>
        AvlEng {
          keyId = keyId,
          cmp = cmp,
          map = AvlMap.remove (map, {id = keyId, cmp = cmp, value = k})
        }
    | HashEng {keyId, cmp, eq, hash, map} =>
        HashEng {
          keyId = keyId,
          cmp = cmp,
          eq = eq,
          hash = hash,
          map = hashRemove (eq, hash) (map, k)
        }

  fun engFold (f : exn * 'v * 'a -> 'a) (init : 'a) (e : 'v engine) : 'a =
    case e of
      AvlEng {map, ...} =>
        AvlMap.foldli (fn (ak, v, acc) => f (#value ak, v, acc)) init map
    | HashEng {map, ...} =>
        hashFold f init map

  (* Inclusive [lo, hi] range query returning values sorted ascending by key. *)
  fun engRange (e : 'v engine, lo : exn, hi : exn) : (exn * 'v) list =
    case e of
      AvlEng {keyId, cmp, map} =>
        (case cmp (lo, hi) of
           GREATER => []
         | EQUAL =>
             (case AvlMap.find (map, {id = keyId, cmp = cmp, value = lo}) of
                SOME v => [(lo, v)]
              | NONE => [])
         | LESS =>
             let
               val loKey = {id = keyId, cmp = cmp, value = lo}
               val hiKey = {id = keyId, cmp = cmp, value = hi}
               val revLess =
                 AvlMap.foldRange (fn (ak, v, acc) => (#value ak, v) :: acc) [] (loKey, hiKey) map
               val withHi =
                 case AvlMap.find (map, hiKey) of
                   SOME v => (hi, v) :: revLess
                 | NONE => revLess
             in
               List.rev withHi
             end)
    | HashEng {cmp, map, ...} =>
        (case cmp (lo, hi) of
           GREATER => []
         | _ =>
             let
               val matches =
                 hashFold (fn (k, v, acc) =>
                   if cmp (k, lo) <> LESS andalso cmp (k, hi) <> GREATER then
                     (k, v) :: acc
                   else acc) [] map
             in
               ListSort.sort (fn ((k1, _), (k2, _)) => cmp (k1, k2)) matches
             end)

  (* ---- Primary + Secondary + LazyMemo Index Store ---- *)

  datatype 'r slot_value =
      UniqueEntry of int * 'r
    | MultiEntry of (int * 'r) list

  type 'r sec_entry = {
    key : 'r any_key,
    ordered : bool,
    engine : 'r slot_value engine
  }

  type 'r memo_cache = {
    entries : 'r sec_entry list ref,
    builds : int ref
  }

  datatype 'r sec_store =
      EagerSec of 'r sec_entry list
    | LazySec of 'r memo_cache

  type 'r store = {
    policy : index_policy,
    primaryKey : 'r any_key,
    primary : (int * 'r) engine,
    secKeys : 'r any_key list,
    secondary : 'r sec_store,
    nextId : int
  }

  fun newMemoCache () : 'r memo_cache =
    {entries = ref [], builds = ref 0}

  fun cloneMemoForMutation (_ : 'r memo_cache) : 'r memo_cache =
    {entries = ref [], builds = ref 0}

  fun emptyStore {policy : index_policy, primaryKey : 'r any_key, secKeys : 'r any_key list} : 'r store =
    let
      val prim = mkEngine policy primaryKey
      val secStore =
        case policy of
          LazyMemo => LazySec (newMemoCache ())
        | EagerAvl =>
            EagerSec (List.map (fn ak => {key = ak, ordered = true, engine = mkAvl ak}) secKeys)
        | EagerHash =>
            EagerSec (List.map (fn ak => {key = ak, ordered = false, engine = mkHash ak}) secKeys)
    in
      {
        policy = policy,
        primaryKey = primaryKey,
        primary = prim,
        secKeys = secKeys,
        secondary = secStore,
        nextId = 1
      }
    end

  fun buildSecEntry (ordered : bool, ak : 'r any_key, prim : (int * 'r) engine) : 'r sec_entry =
    let
      val base = if ordered then mkAvl ak else mkHash ak
      fun addRow (_, (rid, row), eng) =
        let
          val k = #extract ak row
          val () = #validateExn ak k
        in
          if #unique ak then
            engInsertWith (fn (_, x) => x) (eng, k, UniqueEntry (rid, row))
          else
            engInsertWith (fn (NONE, x) => x
                            | (SOME (MultiEntry xs), MultiEntry [p]) => MultiEntry (p :: xs)
                            | (SOME _, x) => x)
              (eng, k, MultiEntry [(rid, row)])
        end
    in
      {
        key = ak,
        ordered = ordered,
        engine = engFold addRow base prim
      }
    end

  fun insertSecEntry (rid : int, row : 'r) (entry : 'r sec_entry) : 'r sec_entry =
    let
      val ak = #key entry
      val k = #extract ak row
      val () = #validateExn ak k
      val eng' =
        if #unique ak then
          engInsertWith (fn (_, x) => x) (#engine entry, k, UniqueEntry (rid, row))
        else
          engInsertWith (fn (NONE, x) => x
                          | (SOME (MultiEntry xs), MultiEntry [p]) => MultiEntry (p :: xs)
                          | (SOME _, x) => x)
            (#engine entry, k, MultiEntry [(rid, row)])
    in
      {key = ak, ordered = #ordered entry, engine = eng'}
    end

  fun removeSecEntry (rid : int, row : 'r) (entry : 'r sec_entry) : 'r sec_entry =
    let
      val ak = #key entry
      val k = #extract ak row
      val eng' =
        if #unique ak then
          case engFind (#engine entry, k) of
            SOME (UniqueEntry (id0, _)) =>
              if id0 = rid then engRemove (#engine entry, k) else #engine entry
          | _ => #engine entry
        else
          case engFind (#engine entry, k) of
            SOME (MultiEntry xs) =>
              let
                val xs' = List.filter (fn (id0, _) => id0 <> rid) xs
              in
                if null xs' then engRemove (#engine entry, k)
                else engInsertWith (fn (_, x) => x) (#engine entry, k, MultiEntry xs')
              end
          | _ => #engine entry
    in
      {key = ak, ordered = #ordered entry, engine = eng'}
    end

  fun storeSize (st : 'r store) : int =
    engSize (#primary st)

  fun findPrimaryRaw (st : 'r store, k : exn) : (int * 'r) option =
    let val () = #validateExn (#primaryKey st) k
    in engFind (#primary st, k) end

  fun findPrimary (st : 'r store, k : exn) : 'r option =
    Option.map #2 (findPrimaryRaw (st, k))

  fun getOrBuildLazyEntry (st : 'r store, ak : 'r any_key, needOrdered : bool) : 'r sec_entry =
    case #secondary st of
      EagerSec entries =>
        (case List.find (fn e => #id (#key e) = #id ak andalso (not needOrdered orelse #ordered e)) entries of
           SOME e => e
         | NONE => buildSecEntry (needOrdered, ak, #primary st))
    | LazySec cache =>
        let
          fun matchEntry (e : 'r sec_entry) =
            #id (#key e) = #id ak andalso (not needOrdered orelse #ordered e)
        in
          case List.find matchEntry (!(#entries cache)) of
            SOME e => e
          | NONE =>
              let
                val built = buildSecEntry (needOrdered, ak, #primary st)
                val () = #builds cache := !(#builds cache) + 1
                val () = #entries cache := built :: !(#entries cache)
              in
                built
              end
        end

  fun findOnKey (st : 'r store, ak : 'r any_key, k : exn) : 'r list =
    let
      val () = #validateExn ak k
    in
      if #id ak = #id (#primaryKey st) then
        (case engFind (#primary st, k) of
           SOME (_, r) => [r]
         | NONE => [])
      else
        let
          val entry = getOrBuildLazyEntry (st, ak, false)
        in
          case engFind (#engine entry, k) of
            SOME (UniqueEntry (_, r)) => [r]
          | SOME (MultiEntry xs) => List.map #2 xs
          | NONE => []
        end
    end

  fun rangeOnKey (st : 'r store, ak : 'r any_key, lo : exn, hi : exn) : 'r list =
    let
      val () = #validateExn ak lo
      val () = #validateExn ak hi
    in
      if #id ak = #id (#primaryKey st) then
        (case #primary st of
           AvlEng _ => List.map (#2 o #2) (engRange (#primary st, lo, hi))
         | HashEng _ =>
             (case #policy st of
                LazyMemo =>
                  let
                    val entry = getOrBuildLazyEntry (st, ak, true)
                    val pairs = engRange (#engine entry, lo, hi)
                  in
                    List.concat (List.map (fn (_, UniqueEntry (_, r)) => [r]
                                            | (_, MultiEntry xs) => List.map #2 xs) pairs)
                  end
              | _ => List.map (#2 o #2) (engRange (#primary st, lo, hi))))
      else
        let
          val needOrd = case #policy st of LazyMemo => true | EagerAvl => true | EagerHash => false
          val entry = getOrBuildLazyEntry (st, ak, needOrd)
          val pairs = engRange (#engine entry, lo, hi)
        in
          List.concat (List.map (fn (_, UniqueEntry (_, r)) => [r]
                                  | (_, MultiEntry xs) => List.map #2 xs) pairs)
        end
    end

  fun checkUniqueSecCollisions (st : 'r store, skipRid : int option, row : 'r) : string option =
    let
      fun checkOne ak =
        if not (#unique ak) then NONE
        else
          let
            val k = #extract ak row
            val () = #validateExn ak k
            val existing =
              case #secondary st of
                EagerSec entries =>
                  (case List.find (fn e => #id (#key e) = #id ak) entries of
                     SOME e =>
                       (case engFind (#engine e, k) of
                          SOME (UniqueEntry (id0, _)) => SOME id0
                        | _ => NONE)
                   | NONE => NONE)
              | LazySec _ =>
                  (* Lazily verify uniqueness against primary store if not indexed yet *)
                  let
                    val entry = getOrBuildLazyEntry (st, ak, false)
                  in
                    case engFind (#engine entry, k) of
                      SOME (UniqueEntry (id0, _)) => SOME id0
                    | _ => NONE
                  end
          in
            case (existing, skipRid) of
              (SOME id0, SOME skip) =>
                if id0 = skip then NONE else SOME (#name ak)
            | (SOME _, NONE) => SOME (#name ak)
            | (NONE, _) => NONE
          end
      fun go [] = NONE
        | go (ak :: rest) =
            case checkOne ak of
              SOME nm => SOME nm
            | NONE => go rest
    in
      go (#secKeys st)
    end

  fun insertNew (st : 'r store, row : 'r, pk : exn) : 'r store =
    let
      val rid = #nextId st
      val prim' = engInsertWith (fn (_, x) => x) (#primary st, pk, (rid, row))
      val sec' =
        case #secondary st of
          EagerSec entries => EagerSec (List.map (insertSecEntry (rid, row)) entries)
        | LazySec cache => LazySec (cloneMemoForMutation cache)
    in
      {
        policy = #policy st,
        primaryKey = #primaryKey st,
        primary = prim',
        secKeys = #secKeys st,
        secondary = sec',
        nextId = rid + 1
      }
    end

  fun replaceExisting (st : 'r store, oldId : int, oldRow : 'r, newRow : 'r, pk : exn) : 'r store =
    let
      val newId = #nextId st
      val prim' = engInsertWith (fn (_, x) => x) (#primary st, pk, (newId, newRow))
      val sec' =
        case #secondary st of
          EagerSec entries =>
            EagerSec (List.map (fn e => insertSecEntry (newId, newRow) (removeSecEntry (oldId, oldRow) e)) entries)
        | LazySec cache => LazySec (cloneMemoForMutation cache)
    in
      {
        policy = #policy st,
        primaryKey = #primaryKey st,
        primary = prim',
        secKeys = #secKeys st,
        secondary = sec',
        nextId = newId + 1
      }
    end

  fun removeByPrimaryKey (st : 'r store, pk : exn) : 'r store =
    let
      val () = #validateExn (#primaryKey st) pk
    in
      case engFind (#primary st, pk) of
        NONE => st
      | SOME (oldId, oldRow) =>
          let
            val prim' = engRemove (#primary st, pk)
            val sec' =
              case #secondary st of
                EagerSec entries => EagerSec (List.map (removeSecEntry (oldId, oldRow)) entries)
              | LazySec cache => LazySec (cloneMemoForMutation cache)
          in
            {
              policy = #policy st,
              primaryKey = #primaryKey st,
              primary = prim',
              secKeys = #secKeys st,
              secondary = sec',
              nextId = #nextId st
            }
          end
    end

  fun foldRows (f : 'r * 'a -> 'a) (init : 'a) (st : 'r store) : 'a =
    engFold (fn (_, (_, r), acc) => f (r, acc)) init (#primary st)

  fun toListRows (st : 'r store) : 'r list =
    foldRows (fn (r, acc) => r :: acc) [] st

  fun toSortedRows (st : 'r store) : 'r list =
    let
      val pk = #primaryKey st
      val cmp = #compareExn pk
      val pairs = engFold (fn (k, (_, r), acc) => (k, r) :: acc) [] (#primary st)
    in
      case #primary st of
        AvlEng _ => List.rev (List.map #2 pairs)
      | HashEng _ => List.map #2 (ListSort.sort (fn ((k1, _), (k2, _)) => cmp (k1, k2)) pairs)
    end

  fun memoBuilds (st : 'r store) : int =
    case #secondary st of
      EagerSec _ => 0
    | LazySec cache => !(#builds cache)

  fun reindex (newPolicy : index_policy) (st : 'r store) : 'r store =
    let
      val base = emptyStore {
        policy = newPolicy,
        primaryKey = #primaryKey st,
        secKeys = #secKeys st
      }
      val pk = #primaryKey st
    in
      foldRows (fn (r, acc) => insertNew (acc, r, #extract pk r)) base st
    end
end
