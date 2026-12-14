(* Persistent indexing engines for V9 Hybrid Relations:
   - V9Oltp.Avl: Height-balanced persistent AVL tree with O(N) bottom-up
     fromSortedArray and O(log N + K) foldRangeBy.
   - V9Oltp.Hamt: Persistent 16-way Hash Array Mapped Trie.
   - Open-addressing hash builders for O(N) bulk ingest, equijoin, and groupBy.
   - Hybrid FlatBase + Persistent HAMT Overlay for O(1)/O(log N) OLTP
     mutations with O(N) bulk construction and lazy memoized secondary/range
     indexes. *)
structure V9Oltp =
struct
  datatype index_policy = EagerAvl | EagerHash | LazyMemo
  datatype 'r insert_mode = ModeStrict | ModeUpsert | ModeCombine of ('r * 'r -> 'r)

  exception KeyConflict of string
  exception NaNKey

  (* ---- Bitwise & Hashing Helpers ---- *)

  fun nextPow2 (n : int) : int =
    let
      fun go p = if p >= n then p else go (p * 2)
    in
      go 8
    end

  fun hashInt (x : int) : word =
    let
      val w = Word.fromInt x
      val w1 = Word.xorb (w, Word.>> (w, 0w16))
      val w2 = Word.* (w1, 0wx45d9f3b)
    in
      Word.xorb (w2, Word.>> (w2, 0w16))
    end

  (* ---- Persistent Height-Balanced AVL Tree ---- *)

  structure Avl =
  struct
    datatype ('k, 'v) tree =
        E
      | N of int * int * ('k, 'v) tree * 'k * 'v * ('k, 'v) tree

    val empty : ('k, 'v) tree = E

    fun isEmpty E = true
      | isEmpty (N _) = false

    fun height E = 0
      | height (N (h, _, _, _, _, _)) = h

    fun numItems E = 0
      | numItems (N (_, sz, _, _, _, _)) = sz

    fun mk (l, k, v, r) =
      N (1 + Int.max (height l, height r),
         1 + numItems l + numItems r,
         l, k, v, r)

    fun rotLeft (l, k, v, N (_, _, rl, rk, rv, rr)) =
          mk (mk (l, k, v, rl), rk, rv, rr)
      | rotLeft (l, k, v, E) = mk (l, k, v, E)

    fun rotRight (N (_, _, ll, lk, lv, lr), k, v, r) =
          mk (ll, lk, lv, mk (lr, k, v, r))
      | rotRight (E, k, v, r) = mk (E, k, v, r)

    fun balance (l, k, v, r) =
      let
        val hl = height l
        val hr = height r
      in
        if hl > hr + 1 then
          case l of
            N (_, _, ll, lk, lv, lr) =>
              if height ll >= height lr then rotRight (l, k, v, r)
              else rotRight (rotLeft (ll, lk, lv, lr), k, v, r)
          | E => mk (l, k, v, r)
        else if hr > hl + 1 then
          case r of
            N (_, _, rl, rk, rv, rr) =>
              if height rr >= height rl then rotLeft (l, k, v, r)
              else rotLeft (l, k, v, rotRight (rl, rk, rv, rr))
          | E => mk (l, k, v, r)
        else mk (l, k, v, r)
      end

    fun find (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : 'v option =
      case t of
        E => NONE
      | N (_, _, l, tk, tv, r) =>
          case cmp (k, tk) of
            LESS => find cmp (l, k)
          | EQUAL => SOME tv
          | GREATER => find cmp (r, k)

    (* probeCmp tk = compare (target, tk): LESS => go left, EQUAL => hit, GREATER => go right *)
    fun findBy (probeCmp : 'k -> order) (t : ('k, 'v) tree) : ('k * 'v) option =
      case t of
        E => NONE
      | N (_, _, l, tk, tv, r) =>
          case probeCmp tk of
            LESS => findBy probeCmp l
          | EQUAL => SOME (tk, tv)
          | GREATER => findBy probeCmp r

    fun insert (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
      case t of
        E => mk (E, k, v, E)
      | N (_, _, l, tk, tv, r) =>
          case cmp (k, tk) of
            LESS => balance (insert cmp (l, k, v), tk, tv, r)
          | EQUAL => mk (l, k, v, r)
          | GREATER => balance (l, tk, tv, insert cmp (r, k, v))

    fun insertWith (cmp : 'k * 'k -> order) (f : 'v * 'v -> 'v)
                   (t : ('k, 'v) tree, k : 'k, v : 'v) : ('k, 'v) tree =
      case t of
        E => mk (E, k, v, E)
      | N (_, _, l, tk, tv, r) =>
          case cmp (k, tk) of
            LESS => balance (insertWith cmp f (l, k, v), tk, tv, r)
          | EQUAL => mk (l, k, f (tv, v), r)
          | GREATER => balance (l, tk, tv, insertWith cmp f (r, k, v))

    fun minView E = NONE
      | minView (N (_, _, E, k, v, r)) = SOME ((k, v), r)
      | minView (N (_, _, l, k, v, r)) =
          case minView l of
            NONE => SOME ((k, v), r)
          | SOME (kv, l') => SOME (kv, balance (l', k, v, r))

    fun remove (cmp : 'k * 'k -> order) (t : ('k, 'v) tree, k : 'k) : ('k, 'v) tree =
      case t of
        E => E
      | N (_, _, l, tk, tv, r) =>
          case cmp (k, tk) of
            LESS => balance (remove cmp (l, k), tk, tv, r)
          | GREATER => balance (l, tk, tv, remove cmp (r, k))
          | EQUAL =>
              case minView r of
                NONE => l
              | SOME ((rk, rv), r') => balance (l, rk, rv, r')

    fun removeBy (probeCmp : 'k -> order) (t : ('k, 'v) tree) : ('k, 'v) tree * ('k * 'v) option =
      case t of
        E => (E, NONE)
      | N (_, _, l, tk, tv, r) =>
          case probeCmp tk of
            LESS =>
              let val (l', removed) = removeBy probeCmp l
              in case removed of NONE => (t, NONE) | SOME _ => (balance (l', tk, tv, r), removed) end
          | GREATER =>
              let val (r', removed) = removeBy probeCmp r
              in case removed of NONE => (t, NONE) | SOME _ => (balance (l, tk, tv, r'), removed) end
          | EQUAL =>
              let
                val next =
                  case minView r of
                    NONE => l
                  | SOME ((rk, rv), r') => balance (l, rk, rv, r')
              in
                (next, SOME (tk, tv))
              end

    fun foldl (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
      case t of
        E => acc
      | N (_, _, l, k, v, r) =>
          let
            val acc1 = foldl f acc l
            val acc2 = f (k, v, acc1)
          in
            foldl f acc2 r
          end

    fun foldr (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
      case t of
        E => acc
      | N (_, _, l, k, v, r) =>
          let
            val acc1 = foldr f acc r
            val acc2 = f (k, v, acc1)
          in
            foldr f acc2 l
          end

    (* loCmp tk = compare (lo, tk); hiCmp tk = compare (hi, tk) *)
    fun foldRangeBy (loCmp : 'k -> order, hiCmp : 'k -> order)
                    (f : 'k * 'v * 'acc -> 'acc) (acc : 'acc) (t : ('k, 'v) tree) : 'acc =
      case t of
        E => acc
      | N (_, _, l, k, v, r) =>
          case loCmp k of
            GREATER => foldRangeBy (loCmp, hiCmp) f acc r
          | _ =>
              let
                val acc1 = foldRangeBy (loCmp, hiCmp) f acc l
              in
                case hiCmp k of
                  LESS => acc1
                | _ => foldRangeBy (loCmp, hiCmp) f (f (k, v, acc1)) r
              end

    fun fromSortedArray (arr : ('k * 'v) array, len : int) : ('k, 'v) tree =
      let
        fun build (lo, hi) =
          if lo >= hi then E
          else
            let
              val mid = lo + (hi - lo) div 2
              val (k, v) = Array.sub (arr, mid)
              val l = build (lo, mid)
              val r = build (mid + 1, hi)
            in
              mk (l, k, v, r)
            end
      in
        build (0, len)
      end

    fun toListi (t : ('k, 'v) tree) : ('k * 'v) list =
      foldr (fn (k, v, acc) => (k, v) :: acc) [] t

    fun toKeys (t : ('k, 'v) tree) : 'k list =
      foldr (fn (k, _, acc) => k :: acc) [] t
  end

  (* ---- Persistent 16-way HAMT ---- *)

  structure Hamt =
  struct
    datatype ('k, 'v) hamt =
        HEmpty
      | HLeaf of word * ('k * 'v) list
      | HColl of ('k * 'v) list
      | HNode of word * ('k, 'v) hamt vector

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
      let val n = Vector.length v
      in
        Vector.tabulate (n + 1, fn i =>
          if i < idx then Vector.sub (v, i)
          else if i = idx then x
          else Vector.sub (v, i - 1))
      end

    fun vecRemove (v : 'a vector, idx : int) : 'a vector =
      let val n = Vector.length v
      in
        Vector.tabulate (n - 1, fn i =>
          if i < idx then Vector.sub (v, i) else Vector.sub (v, i + 1))
      end

    val empty : ('k, 'v) hamt = HEmpty

    fun findHashed (h : word, pred : 'k -> bool) (root : ('k, 'v) hamt) : ('k * 'v) option =
      let
        fun findB [] = NONE
          | findB ((kv as (k', _)) :: rest) = if pred k' then SOME kv else findB rest
        fun go (d, node) =
          case node of
            HEmpty => NONE
          | HLeaf (lh, b) => if lh = h then findB b else NONE
          | HColl b => findB b
          | HNode (bmp, arr) =>
              let val bit = hamtBit (hamtChunk (h, d))
              in
                if Word.andb (bmp, bit) = 0w0 then NONE
                else go (d + 1, Vector.sub (arr, hamtSlot (bmp, bit)))
              end
      in
        go (0, root)
      end

    fun find (eq : 'k * 'k -> bool, hash : 'k -> word) (root : ('k, 'v) hamt, k : 'k) : 'v option =
      case findHashed (hash k, fn k' => eq (k, k')) root of
        SOME (_, v) => SOME v
      | NONE => NONE

    fun insertHashed (h : word, eq : 'k * 'k -> bool)
                     (combine : 'v option * 'v -> 'v)
                     (root : ('k, 'v) hamt, k : 'k, v : 'v) : ('k, 'v) hamt * bool =
      let
        fun insB [] = ([(k, combine (NONE, v))], true)
          | insB ((k', v') :: rest) =
              if eq (k, k') then ((k, combine (SOME v', v)) :: rest, false)
              else
                let val (r', added) = insB rest
                in ((k', v') :: r', added) end
        fun mergeTwo (d, h1, b1, h2, k2, v2) =
          if d >= hamtMaxDepth then
            HColl ((k2, combine (NONE, v2)) :: b1)
          else
            let
              val c1 = hamtChunk (h1, d)
              val c2 = hamtChunk (h2, d)
              val bit1 = hamtBit c1
              val bit2 = hamtBit c2
            in
              if c1 = c2 then
                HNode (bit1, Vector.fromList [mergeTwo (d + 1, h1, b1, h2, k2, v2)])
              else
                let
                  val n1 = HLeaf (h1, b1)
                  val n2 = HLeaf (h2, [(k2, combine (NONE, v2))])
                  val arr = if c1 < c2 then Vector.fromList [n1, n2] else Vector.fromList [n2, n1]
                in
                  HNode (Word.orb (bit1, bit2), arr)
                end
            end
        fun go (d, node) =
          case node of
            HEmpty => (HLeaf (h, [(k, combine (NONE, v))]), true)
          | HLeaf (lh, b) =>
              if lh = h then
                let val (b', added) = insB b in (HLeaf (lh, b'), added) end
              else
                (mergeTwo (d, lh, b, h, k, v), true)
          | HColl b =>
              let val (b', added) = insB b in (HColl b', added) end
          | HNode (bmp, arr) =>
              let
                val c = hamtChunk (h, d)
                val bit = hamtBit c
                val slot = hamtSlot (bmp, bit)
              in
                if Word.andb (bmp, bit) = 0w0 then
                  (HNode (Word.orb (bmp, bit), vecInsert (arr, slot, HLeaf (h, [(k, combine (NONE, v))]))), true)
                else
                  let val (child', added) = go (d + 1, Vector.sub (arr, slot))
                  in (HNode (bmp, vecReplace (arr, slot, child')), added) end
              end
      in
        go (0, root)
      end

    fun insertWith (eq : 'k * 'k -> bool, hash : 'k -> word)
                   (combine : 'v option * 'v -> 'v)
                   (root : ('k, 'v) hamt, k : 'k, v : 'v) : ('k, 'v) hamt =
      #1 (insertHashed (hash k, eq) combine (root, k, v))

    fun removeHashed (h : word, pred : 'k -> bool) (root : ('k, 'v) hamt) : ('k, 'v) hamt * ('k * 'v) option =
      let
        fun remB [] = ([], NONE)
          | remB ((kv as (k', _)) :: rest) =
              if pred k' then (rest, SOME kv)
              else
                let val (r', rem) = remB rest
                in (kv :: r', rem) end
        fun go (d, node) =
          case node of
            HEmpty => (HEmpty, NONE)
          | HLeaf (lh, b) =>
              if lh <> h then (node, NONE)
              else
                let val (b', rem) = remB b
                in
                  case rem of
                    NONE => (node, NONE)
                  | SOME _ => (if List.null b' then HEmpty else HLeaf (lh, b'), rem)
                end
          | HColl b =>
              let val (b', rem) = remB b
              in
                case rem of
                  NONE => (node, NONE)
                | SOME _ => (if List.null b' then HEmpty else HColl b', rem)
              end
          | HNode (bmp, arr) =>
              let
                val bit = hamtBit (hamtChunk (h, d))
              in
                if Word.andb (bmp, bit) = 0w0 then (node, NONE)
                else
                  let
                    val slot = hamtSlot (bmp, bit)
                    val (child', rem) = go (d + 1, Vector.sub (arr, slot))
                  in
                    case rem of
                      NONE => (node, NONE)
                    | SOME _ =>
                        (case child' of
                           HEmpty =>
                             let
                               val bmp' = Word.andb (bmp, Word.notb bit)
                               val arr' = vecRemove (arr, slot)
                               val res =
                                 if Vector.length arr' = 0 then HEmpty
                                 else if Vector.length arr' = 1 then
                                   case Vector.sub (arr', 0) of
                                     (s as HLeaf _) => s
                                   | (s as HColl _) => s
                                   | _ => HNode (bmp', arr')
                                 else HNode (bmp', arr')
                             in
                               (res, rem)
                             end
                         | _ => (HNode (bmp, vecReplace (arr, slot, child')), rem))
                  end
              end
      in
        go (0, root)
      end

    fun fold (f : 'k * 'v * 'a -> 'a) (init : 'a) (node : ('k, 'v) hamt) : 'a =
      case node of
        HEmpty => init
      | HLeaf (_, b) => List.foldl (fn ((k, v), acc) => f (k, v, acc)) init b
      | HColl b => List.foldl (fn ((k, v), acc) => f (k, v, acc)) init b
      | HNode (_, arr) => Vector.foldl (fn (ch, acc) => fold f acc ch) init arr

    fun toList (node : ('k, 'v) hamt) : 'v list =
      let
        fun go (HEmpty, acc) = acc
          | go (HLeaf (_, b), acc) = List.foldr (fn ((_, v), a) => v :: a) acc b
          | go (HColl b, acc) = List.foldr (fn ((_, v), a) => v :: a) acc b
          | go (HNode (_, arr), acc) = Vector.foldr (fn (ch, a) => go (ch, a)) acc arr
      in
        go (node, [])
      end
  end

  (* ---- O(N) Array-Backed Grouping & Hash Chaining ---- *)

  fun groupRows (keyFn : 'r -> 'k)
                (cmp : 'k * 'k -> order, hash : 'k -> word)
                (rows : 'r vector) : ('k * 'r list) list =
    let
      val n = Vector.length rows
    in
      if n = 0 then []
      else
        let
          val cap = nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val slotHead = Array.array (cap, ~1)
          val rowNext = Array.array (n, ~1)
          val r0 = Vector.sub (rows, 0)
          val k0 = keyFn r0
          val _ = cmp (k0, k0)
          val grpKeys = DynArray.new (Int.max (8, Int.min (n, 1024)), k0)
          val grpHead = DynArray.new (Int.max (8, Int.min (n, 1024)), 0)
          val grpNext = DynArray.new (Int.max (8, Int.min (n, 1024)), ~1)
          fun findGrp (g, k) =
            if g < 0 then ~1
            else if cmp (DynArray.sub (grpKeys, g), k) = EQUAL then g
            else findGrp (DynArray.sub (grpNext, g), k)
          fun loop i =
            if i >= n then ()
            else
              let
                val k = keyFn (Vector.sub (rows, i))
                val _ = cmp (k, k)
                val h = hash k
                val slot = Word.toInt (Word.andb (h, mask))
                val g = findGrp (Array.sub (slotHead, slot), k)
              in
                if g >= 0 then
                  (Array.update (rowNext, i, DynArray.sub (grpHead, g));
                   DynArray.update (grpHead, g, i))
                else
                  let
                    val newG = DynArray.length grpKeys
                  in
                    DynArray.push (grpKeys, k);
                    DynArray.push (grpHead, i);
                    DynArray.push (grpNext, Array.sub (slotHead, slot));
                    Array.update (slotHead, slot, newG)
                  end;
                loop (i + 1)
              end
          val () = loop 0
          val nGrps = DynArray.length grpKeys
          fun collectChain (j, acc) =
            if j < 0 then acc
            else collectChain (Array.sub (rowNext, j), Vector.sub (rows, j) :: acc)
        in
          List.tabulate (nGrps, fn g =>
            (DynArray.sub (grpKeys, g), collectChain (DynArray.sub (grpHead, g), [])))
        end
    end

  (* ---- Keys & Multi-Index Persistent Store ---- *)

  datatype 'r any_key = AnyKey of {
    name : string,
    attrs : string list,
    keyId : int,
    unique : bool,
    hashRow : 'r -> word,
    cmpRow : 'r * 'r -> order,
    validateRow : 'r -> unit,
    cmpKeyRow : exn * 'r -> order,
    cmpExn : exn * exn -> order,
    hashExn : exn -> word,
    toExn : 'r -> exn,
    showRow : 'r -> string
  }

  fun keyId (AnyKey ak) = #keyId ak
  fun keyName (AnyKey ak) = #name ak
  fun keyAttrs (AnyKey ak) = #attrs ak
  fun keyUnique (AnyKey ak) = #unique ak

  datatype 'r flat_hash = FlatHash of {
    rows : 'r vector,
    head : int vector,
    next : int vector,
    mask : word
  }

  fun buildFlatHash (AnyKey k : 'r any_key, rows : 'r vector) : 'r flat_hash =
    let
      val n = Vector.length rows
    in
      if n = 0 then
        FlatHash {rows = rows, head = Vector.fromList [], next = Vector.fromList [], mask = 0w0}
      else
        let
          val cap = nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val headArr = Array.array (cap, ~1)
          val nextArr = Array.array (n, ~1)
          fun go i =
            if i < 0 then ()
            else
              let
                val r = Vector.sub (rows, i)
                val () = #validateRow k r
                val slot = Word.toInt (Word.andb (#hashRow k r, mask))
              in
                Array.update (nextArr, i, Array.sub (headArr, slot));
                Array.update (headArr, slot, i);
                go (i - 1)
              end
          val () = go (n - 1)
        in
          FlatHash {
            rows = rows,
            head = Array.vector headArr,
            next = Array.vector nextArr,
            mask = mask
          }
        end
    end

  fun lookupFlatHash (AnyKey k : 'r any_key, FlatHash fh, probeExn : exn, probeHash : word) : 'r list =
    let
      val n = Vector.length (#rows fh)
    in
      if n = 0 then []
      else
        let
          val slot = Word.toInt (Word.andb (probeHash, #mask fh))
          fun walk (j, acc) =
            if j < 0 then List.rev acc
            else
              let val r = Vector.sub (#rows fh, j)
              in
                if #cmpKeyRow k (probeExn, r) = EQUAL then
                  walk (Vector.sub (#next fh, j), r :: acc)
                else
                  walk (Vector.sub (#next fh, j), acc)
              end
        in
          walk (Vector.sub (#head fh, slot), [])
        end
    end

  (* Persistent secondary index store for EagerAvl / EagerHash *)
  datatype 'r slot_val =
      UniqueSlot of int * 'r
    | MultiSlot of (int * 'r) list

  datatype 'r sec_index =
      SecAvl of 'r any_key * (exn, 'r slot_val) Avl.tree
    | SecHash of 'r any_key * (exn, 'r slot_val) Hamt.hamt

  datatype 'r memo_entry =
      MemoHash of int * 'r flat_hash
    | MemoSorted of int * 'r vector

  type 'r memo_cache = {
    entries : 'r memo_entry list ref,
    builds : int ref
  }

  datatype 'r ov_entry =
      OvRow of int option * int * 'r
    | OvTomb of int

  datatype 'r primary_store =
      AvlPrimary of ('r, int * 'r) Avl.tree
    | HashPrimary of {
        baseRows : 'r vector,
        baseBuckets : int vector,
        baseMask : word,
        ovMap : (exn, 'r ov_entry) Hamt.hamt,
        ovCount : int,
        baseShadow : (int, unit) Hamt.hamt,
        liveCount : int
      }

  type 'r store = {
    policy : index_policy,
    primaryKey : 'r any_key,
    primary : 'r primary_store,
    secKeys : 'r any_key list,
    eagerSecs : 'r sec_index list,
    memo : 'r memo_cache,
    nextId : int
  }

  fun newMemo () : 'r memo_cache = {entries = ref [], builds = ref 0}

  fun memoBuilds (st : 'r store) : int = !(#builds (#memo st))

  fun storeSize (st : 'r store) : int =
    case #primary st of
      AvlPrimary t => Avl.numItems t
    | HashPrimary {liveCount, ...} => liveCount

  fun keyConflictMsg (AnyKey k : 'r any_key, r : 'r) : string =
    "KeyConflict on " ^ #name k ^ ": " ^ #showRow k r

  fun buildOpenAddrBuckets (AnyKey pk : 'r any_key, rows : 'r vector) : int vector * word =
    let
      val n = Vector.length rows
    in
      if n = 0 then (Vector.fromList [], 0w0)
      else
        let
          val cap = nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val buckets = Array.array (cap, ~1)
          fun go i =
            if i >= n then ()
            else
              let
                val r = Vector.sub (rows, i)
                val h = #hashRow pk r
                fun probe slot =
                  if Array.sub (buckets, slot) < 0 then Array.update (buckets, slot, i)
                  else probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), mask)))
              in
                probe (Word.toInt (Word.andb (h, mask)));
                go (i + 1)
              end
          val () = go 0
        in
          (Array.vector buckets, mask)
        end
    end

  fun buildEagerSec (pol : index_policy, ak as AnyKey k : 'r any_key, rows : 'r vector) : 'r sec_index =
    case pol of
      EagerAvl =>
        let
          val n = Vector.length rows
          val t =
            if n = 0 then Avl.empty
            else
              let
                val tmp = Array.tabulate (n, fn i => (i, Vector.sub (rows, i)))
                val () = ArraySort.sort (fn ((_, a), (_, b)) => #cmpRow k (a, b)) tmp
                val grouped = DynArray.new (Int.max (8, n div 2), (#toExn k (#2 (Array.sub (tmp, 0))), UniqueSlot (0, #2 (Array.sub (tmp, 0)))))
                fun pack i =
                  if i >= n then ()
                  else
                    let
                      val (rid0, r0) = Array.sub (tmp, i)
                      fun scanSame (j, acc) =
                        if j >= n then (j, acc)
                        else
                          let val (ridJ, rJ) = Array.sub (tmp, j)
                          in
                            if #cmpRow k (r0, rJ) = EQUAL then scanSame (j + 1, (ridJ, rJ) :: acc)
                            else (j, acc)
                          end
                      val (nextI, grp) = scanSame (i + 1, [(rid0, r0)])
                      val sv =
                        if #unique k then
                          case grp of
                            [p] => UniqueSlot p
                          | _ => raise KeyConflict (keyConflictMsg (ak, r0))
                        else MultiSlot (List.rev grp)
                    in
                      DynArray.push (grouped, (#toExn k r0, sv));
                      pack nextI
                    end
                val () = pack 0
                val gLen = DynArray.length grouped
                val gArr = Array.tabulate (gLen, fn idx => DynArray.sub (grouped, idx))
              in
                Avl.fromSortedArray (gArr, gLen)
              end
        in
          SecAvl (ak, t)
        end
    | _ =>
        let
          val m =
            Vector.foldli (fn (i, r, acc) =>
              let
                val rid = i + 1
                val ek = #toExn k r
                val h = #hashRow k r
                val comb =
                  if #unique k then
                    (fn (NONE, v) => v
                      | (SOME _, _) => raise KeyConflict (keyConflictMsg (ak, r)))
                  else
                    (fn (NONE, v) => v
                      | (SOME (MultiSlot xs), MultiSlot [p]) => MultiSlot (p :: xs)
                      | (SOME _, v) => v)
                val v0 = if #unique k then UniqueSlot (rid, r) else MultiSlot [(rid, r)]
              in
                #1 (Hamt.insertHashed (h, fn (a, b) => #cmpExn k (a, b) = EQUAL) comb (acc, ek, v0))
              end) Hamt.empty rows
        in
          SecHash (ak, m)
        end

  fun buildPrimaryAndRows (pol : index_policy, pk as AnyKey k : 'r any_key, rows : 'r vector) : 'r primary_store =
    case pol of
      EagerAvl =>
        let
          val n = Vector.length rows
          val arr = Array.tabulate (n, fn i => let val r = Vector.sub (rows, i) in (r, (i + 1, r)) end)
          val () = ArraySort.sort (fn ((a, _), (b, _)) => #cmpRow k (a, b)) arr
        in
          AvlPrimary (Avl.fromSortedArray (arr, n))
        end
    | _ =>
        let
          val (buckets, mask) = buildOpenAddrBuckets (pk, rows)
        in
          HashPrimary {
            baseRows = rows,
            baseBuckets = buckets,
            baseMask = mask,
            ovMap = Hamt.empty,
            ovCount = 0,
            baseShadow = Hamt.empty,
            liveCount = Vector.length rows
          }
        end

  fun emptyStore {policy : index_policy, primaryKey : 'r any_key, secKeys : 'r any_key list} : 'r store =
    let
      val prim =
        case policy of
          EagerAvl => AvlPrimary Avl.empty
        | _ =>
            HashPrimary {
              baseRows = Vector.fromList [],
              baseBuckets = Vector.fromList [],
              baseMask = 0w0,
              ovMap = Hamt.empty,
              ovCount = 0,
              baseShadow = Hamt.empty,
              liveCount = 0
            }
      val eagerSecs =
        case policy of
          LazyMemo => []
        | EagerAvl => List.map (fn ak => SecAvl (ak, Avl.empty)) secKeys
        | EagerHash => List.map (fn ak => SecHash (ak, Hamt.empty)) secKeys
    in
      {
        policy = policy,
        primaryKey = primaryKey,
        primary = prim,
        secKeys = secKeys,
        eagerSecs = eagerSecs,
        memo = newMemo (),
        nextId = 1
      }
    end

  fun dedupVector (pk as AnyKey k : 'r any_key,
                   secKeys : 'r any_key list,
                   rowsEq : 'r * 'r -> bool,
                   raw : 'r list) : 'r vector =
    case raw of
      [] => Vector.fromList []
    | _ =>
        let
          val arr = Array.fromList raw
          val n = Array.length arr
          val cap = nextPow2 (Int.max (16, n * 2))
          val mask = Word.fromInt (cap - 1)
          val buckets = Array.array (cap, ~1)
          val outLen = ref 0
          fun checkRow i =
            if i >= n then ()
            else
              let
                val r = Array.sub (arr, i)
                val () = #validateRow k r
                val h = #hashRow k r
                fun probe slot =
                  let val j = Array.sub (buckets, slot)
                  in
                    if j < 0 then
                      let val idx = !outLen
                      in
                        if idx <> i then Array.update (arr, idx, r) else ();
                        Array.update (buckets, slot, idx);
                        outLen := idx + 1
                      end
                    else
                      let val old = Array.sub (arr, j)
                      in
                        if #cmpRow k (old, r) = EQUAL then
                          if rowsEq (old, r) then ()
                          else raise KeyConflict (keyConflictMsg (pk, r))
                        else
                          probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), mask)))
                      end
                  end
              in
                probe (Word.toInt (Word.andb (h, mask)));
                checkRow (i + 1)
              end
          val () = checkRow 0
          val uniqueN = !outLen
          val vec =
            if uniqueN = n then Array.vector arr
            else Vector.tabulate (uniqueN, fn i => Array.sub (arr, i))
          val () =
            List.app (fn ak as AnyKey sk =>
              let
                fun validateAll i =
                  if i >= uniqueN then ()
                  else (#validateRow sk (Vector.sub (vec, i)); validateAll (i + 1))
                val () = validateAll 0
              in
                if not (#unique sk) then ()
                else
                  let
                    val sBuckets = Array.array (cap, ~1)
                    fun checkSec i =
                      if i >= uniqueN then ()
                      else
                        let
                          val r = Vector.sub (vec, i)
                          val h = #hashRow sk r
                          fun probe slot =
                            let val j = Array.sub (sBuckets, slot)
                            in
                              if j < 0 then Array.update (sBuckets, slot, i)
                              else if #cmpRow sk (Vector.sub (vec, j), r) = EQUAL then
                                raise KeyConflict (keyConflictMsg (ak, r))
                              else probe (Word.toInt (Word.andb (Word.fromInt (slot + 1), mask)))
                            end
                        in
                          probe (Word.toInt (Word.andb (h, mask)));
                          checkSec (i + 1)
                        end
                  in
                    checkSec 0
                  end
              end) secKeys
        in
          vec
        end

  fun fromListStore {policy : index_policy,
                     primaryKey : 'r any_key,
                     secKeys : 'r any_key list,
                     rowsEqual : 'r * 'r -> bool}
                    (raw : 'r list) : 'r store =
    let
      val vec = dedupVector (primaryKey, secKeys, rowsEqual, raw)
      val n = Vector.length vec
      val prim = buildPrimaryAndRows (policy, primaryKey, vec)
      val eagerSecs =
        case policy of
          LazyMemo => []
        | _ => List.map (fn ak => buildEagerSec (policy, ak, vec)) secKeys
    in
      {
        policy = policy,
        primaryKey = primaryKey,
        primary = prim,
        secKeys = secKeys,
        eagerSecs = eagerSecs,
        memo = newMemo (),
        nextId = n + 1
      }
    end

  fun fromUniqueVector {policy : index_policy,
                        primaryKey : 'r any_key,
                        secKeys : 'r any_key list}
                       (vec : 'r vector) : 'r store =
    let
      val n = Vector.length vec
      val prim = buildPrimaryAndRows (policy, primaryKey, vec)
      val eagerSecs =
        case policy of
          LazyMemo => []
        | _ => List.map (fn ak => buildEagerSec (policy, ak, vec)) secKeys
    in
      {
        policy = policy,
        primaryKey = primaryKey,
        primary = prim,
        secKeys = secKeys,
        eagerSecs = eagerSecs,
        memo = newMemo (),
        nextId = n + 1
      }
    end

  fun toVectorRows (st : 'r store) : 'r vector =
    case #primary st of
      AvlPrimary t =>
        let
          val n = Avl.numItems t
        in
          if n = 0 then Vector.fromList []
          else
            let
              val arr = Array.array (n, #2 (#2 (valOf (Avl.findBy (fn _ => EQUAL) t))))
              val idx = ref 0
              val () = Avl.foldl (fn (_, (_, r), ()) =>
                (Array.update (arr, !idx, r); idx := !idx + 1)) () t
            in
              Array.vector arr
            end
        end
    | HashPrimary {baseRows, ovMap, ovCount, baseShadow, liveCount, ...} =>
        if ovCount = 0 then baseRows
        else if liveCount = 0 then Vector.fromList []
        else
          let
            val nBase = Vector.length baseRows
            val dummy =
              if nBase > 0 then Vector.sub (baseRows, 0)
              else case Hamt.fold (fn (_, OvRow (_, _, r), _) => SOME r | (_, _, acc) => acc) NONE ovMap of
                     SOME r => r
                   | NONE => raise Fail "V9Oltp.toVectorRows: empty"
            val out = DynArray.new (liveCount, dummy)
            fun addBase i =
              if i >= nBase then ()
              else
                (case Hamt.findHashed (hashInt i, fn x => x = i) baseShadow of
                   SOME _ => ()
                 | NONE => DynArray.push (out, Vector.sub (baseRows, i));
                 addBase (i + 1))
            val () = addBase 0
            val () = Hamt.fold (fn (_, OvRow (_, _, r), ()) => DynArray.push (out, r)
                                  | (_, OvTomb _, ()) => ()) () ovMap
          in
            DynArray.toVector out
          end

  fun toListRows (st : 'r store) : 'r list =
    case #primary st of
      AvlPrimary t => Avl.foldr (fn (_, (_, r), acc) => r :: acc) [] t
    | HashPrimary {ovCount = 0, baseRows, ...} => Vector.foldr op:: [] baseRows
    | _ =>
        let val v = toVectorRows st
        in Vector.foldr op:: [] v end

  fun toSortedRows (st : 'r store) : 'r list =
    let
      val AnyKey pk = #primaryKey st
    in
      case #primary st of
        AvlPrimary t => Avl.foldr (fn (_, (_, r), acc) => r :: acc) [] t
      | _ => ListSort.sort (#cmpRow pk) (toListRows st)
    end

  (* ---- Primary Probe & Secondary Index Maintenance ---- *)

  fun probeBase (AnyKey pk : 'r any_key, baseRows : 'r vector, buckets : int vector, mask : word, probeExn : exn, probeHash : word) : (int * 'r) option =
    if Vector.length baseRows = 0 then NONE
    else
      let
        fun go slot =
          let val j = Vector.sub (buckets, slot)
          in
            if j < 0 then NONE
            else
              let val r = Vector.sub (baseRows, j)
              in
                if #cmpKeyRow pk (probeExn, r) = EQUAL then SOME (j, r)
                else go (Word.toInt (Word.andb (Word.fromInt (slot + 1), mask)))
              end
          end
      in
        go (Word.toInt (Word.andb (probeHash, mask)))
      end

  fun insertSecIdx (rid : int, row : 'r) (sec : 'r sec_index) : 'r sec_index =
    case sec of
      SecAvl (ak as AnyKey k, t) =>
        let
          val ek = #toExn k row
          val () = #validateRow k row
          val t' =
            if #unique k then
              Avl.insert (#cmpExn k) (t, ek, UniqueSlot (rid, row))
            else
              Avl.insertWith (#cmpExn k)
                (fn (MultiSlot xs, MultiSlot [p]) => MultiSlot (p :: xs) | (_, v) => v)
                (t, ek, MultiSlot [(rid, row)])
        in
          SecAvl (ak, t')
        end
    | SecHash (ak as AnyKey k, m) =>
        let
          val ek = #toExn k row
          val () = #validateRow k row
          val h = #hashRow k row
          val eq = fn (a, b) => #cmpExn k (a, b) = EQUAL
          val comb =
            if #unique k then (fn (_, v) => v)
            else (fn (NONE, v) => v
                   | (SOME (MultiSlot xs), MultiSlot [p]) => MultiSlot (p :: xs)
                   | (SOME _, v) => v)
          val v0 = if #unique k then UniqueSlot (rid, row) else MultiSlot [(rid, row)]
        in
          SecHash (ak, #1 (Hamt.insertHashed (h, eq) comb (m, ek, v0)))
        end

  fun removeSecIdx (rid : int, row : 'r) (sec : 'r sec_index) : 'r sec_index =
    case sec of
      SecAvl (ak as AnyKey k, t) =>
        let
          val ek = #toExn k row
        in
          if #unique k then
            case Avl.find (#cmpExn k) (t, ek) of
              SOME (UniqueSlot (id0, _)) =>
                if id0 = rid then SecAvl (ak, Avl.remove (#cmpExn k) (t, ek)) else sec
            | _ => sec
          else
            case Avl.find (#cmpExn k) (t, ek) of
              SOME (MultiSlot xs) =>
                let val xs' = List.filter (fn (id0, _) => id0 <> rid) xs
                in
                  if List.null xs' then SecAvl (ak, Avl.remove (#cmpExn k) (t, ek))
                  else SecAvl (ak, Avl.insert (#cmpExn k) (t, ek, MultiSlot xs'))
                end
            | _ => sec
        end
    | SecHash (ak as AnyKey k, m) =>
        let
          val ek = #toExn k row
          val h = #hashRow k row
          val eq = fn (a, b) => #cmpExn k (a, b) = EQUAL
          val pred = fn e' => #cmpExn k (ek, e') = EQUAL
        in
          if #unique k then
            case Hamt.findHashed (h, pred) m of
              SOME (_, UniqueSlot (id0, _)) =>
                if id0 = rid then SecHash (ak, #1 (Hamt.removeHashed (h, pred) m)) else sec
            | _ => sec
          else
            case Hamt.findHashed (h, pred) m of
              SOME (_, MultiSlot xs) =>
                let val xs' = List.filter (fn (id0, _) => id0 <> rid) xs
                in
                  if List.null xs' then SecHash (ak, #1 (Hamt.removeHashed (h, pred) m))
                  else SecHash (ak, #1 (Hamt.insertHashed (h, eq) (fn (_, v) => v) (m, ek, MultiSlot xs')))
                end
            | _ => sec
        end

  fun checkSecCollision (st : 'r store, skipRid : int option, row : 'r) : ('r any_key) option =
    let
      fun findInSec (ak as AnyKey k) =
        if not (#unique k) then NONE
        else
          let
            val () = #validateRow k row
            val ek = #toExn k row
            val h = #hashRow k row
            val pred = fn e' => #cmpExn k (ek, e') = EQUAL
            val hitId =
              case List.find (fn SecAvl (a, _) => keyId a = keyId ak | SecHash (a, _) => keyId a = keyId ak) (#eagerSecs st) of
                SOME (SecAvl (_, t)) =>
                  (case Avl.find (#cmpExn k) (t, ek) of SOME (UniqueSlot (id0, _)) => SOME id0 | _ => NONE)
              | SOME (SecHash (_, m)) =>
                  (case Hamt.findHashed (h, pred) m of SOME (_, UniqueSlot (id0, _)) => SOME id0 | _ => NONE)
              | NONE =>
                  (* Lazy check against memo or rows *)
                  let
                    val fh =
                      case List.find (fn MemoHash (kid, _) => kid = keyId ak | _ => false) (!(#entries (#memo st))) of
                        SOME (MemoHash (_, fh)) => fh
                      | _ =>
                          let
                            val fhNew = buildFlatHash (ak, toVectorRows st)
                            val () = #builds (#memo st) := !(#builds (#memo st)) + 1
                            val () = #entries (#memo st) := MemoHash (keyId ak, fhNew) :: !(#entries (#memo st))
                          in
                            fhNew
                          end
                    val hits = lookupFlatHash (ak, fh, ek, h)
                  in
                    case hits of
                      [] => NONE
                    | oldR :: _ =>
                        (* Any match is a collision unless same primary key *)
                        let val AnyKey pk = #primaryKey st
                        in if #cmpRow pk (oldR, row) = EQUAL then skipRid else SOME ~1 end
                  end
          in
            case (hitId, skipRid) of
              (SOME id0, SOME sk) => if id0 = sk then NONE else SOME ak
            | (SOME _, NONE) => SOME ak
            | (NONE, _) => NONE
          end
      fun loop [] = NONE
        | loop (ak :: rest) =
            case findInSec ak of
              SOME hit => SOME hit
            | NONE => loop rest
    in
      loop (#secKeys st)
    end

  fun compactIfNeeded (st : 'r store) : 'r store =
    case #primary st of
      HashPrimary {baseRows, ovCount, ...} =>
        if ovCount > 4096 andalso ovCount * 2 > Vector.length baseRows then
          let
            val vec = toVectorRows st
            val prim' = buildPrimaryAndRows (#policy st, #primaryKey st, vec)
            val secs' =
              case #policy st of
                LazyMemo => []
              | _ => List.map (fn ak => buildEagerSec (#policy st, ak, vec)) (#secKeys st)
          in
            {
              policy = #policy st,
              primaryKey = #primaryKey st,
              primary = prim',
              secKeys = #secKeys st,
              eagerSecs = secs',
              memo = newMemo (),
              nextId = Vector.length vec + 1
            }
          end
        else st
    | _ => st

  fun insertRow (rowsEq : 'r * 'r -> bool) (mode : 'r insert_mode) (r : 'r) (st : 'r store) : 'r store =
    let
      val pk as AnyKey pko = #primaryKey st
      val () = #validateRow pko r
      val probeExn = #toExn pko r
      val probeHash = #hashRow pko r
      val eqExn = fn (a, b) => #cmpExn pko (a, b) = EQUAL
    in
      case #primary st of
        AvlPrimary t =>
          let
            val existing = Avl.findBy (fn oldR => #cmpRow pko (r, oldR)) t
          in
            case existing of
              NONE =>
                (case checkSecCollision (st, NONE, r) of
                   SOME badAk => raise KeyConflict (keyConflictMsg (badAk, r))
                 | NONE =>
                     let
                       val rid = #nextId st
                       val t' = Avl.insert (#cmpRow pko) (t, r, (rid, r))
                       val secs' = List.map (insertSecIdx (rid, r)) (#eagerSecs st)
                     in
                       {
                         policy = #policy st, primaryKey = pk, primary = AvlPrimary t',
                         secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = rid + 1
                       }
                     end)
            | SOME (_, (oldId, oldR)) =>
                (case mode of
                   ModeStrict =>
                     if rowsEq (oldR, r) then st
                     else raise KeyConflict (keyConflictMsg (pk, r))
                 | ModeUpsert =>
                     (case checkSecCollision (st, SOME oldId, r) of
                        SOME badAk => raise KeyConflict (keyConflictMsg (badAk, r))
                      | NONE =>
                          let
                            val newId = #nextId st
                            val t' = Avl.insert (#cmpRow pko) (t, r, (newId, r))
                            val secs' = List.map (fn s => insertSecIdx (newId, r) (removeSecIdx (oldId, oldR) s)) (#eagerSecs st)
                          in
                            {
                              policy = #policy st, primaryKey = pk, primary = AvlPrimary t',
                              secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = newId + 1
                            }
                          end)
                 | ModeCombine comb =>
                     let
                       val combined = comb (oldR, r)
                       val () = #validateRow pko combined
                     in
                       if #cmpRow pko (combined, oldR) <> EQUAL then
                         raise KeyConflict (keyConflictMsg (pk, r))
                       else
                         case checkSecCollision (st, SOME oldId, combined) of
                           SOME badAk => raise KeyConflict (keyConflictMsg (badAk, combined))
                         | NONE =>
                             let
                               val newId = #nextId st
                               val t' = Avl.insert (#cmpRow pko) (t, combined, (newId, combined))
                               val secs' = List.map (fn s => insertSecIdx (newId, combined) (removeSecIdx (oldId, oldR) s)) (#eagerSecs st)
                             in
                               {
                                 policy = #policy st, primaryKey = pk, primary = AvlPrimary t',
                                 secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = newId + 1
                               }
                             end
                     end)
          end
      | HashPrimary {baseRows, baseBuckets, baseMask, ovMap, ovCount, baseShadow, liveCount} =>
          let
            val ovHit = Hamt.findHashed (probeHash, fn e => #cmpExn pko (probeExn, e) = EQUAL) ovMap
            fun finishNew (baseIdxOpt, shadow', liveDelta) =
              case checkSecCollision (st, NONE, r) of
                SOME badAk => raise KeyConflict (keyConflictMsg (badAk, r))
              | NONE =>
                  let
                    val rid = #nextId st
                    val (ovMap', added) = Hamt.insertHashed (probeHash, eqExn) (fn (_, v) => v) (ovMap, probeExn, OvRow (baseIdxOpt, rid, r))
                    val ovCount' = if added then ovCount + 1 else ovCount
                    val secs' = List.map (insertSecIdx (rid, r)) (#eagerSecs st)
                  in
                    compactIfNeeded {
                      policy = #policy st,
                      primaryKey = pk,
                      primary = HashPrimary {
                        baseRows = baseRows,
                        baseBuckets = baseBuckets,
                        baseMask = baseMask,
                        ovMap = ovMap',
                        ovCount = ovCount',
                        baseShadow = shadow',
                        liveCount = liveCount + liveDelta
                      },
                      secKeys = #secKeys st,
                      eagerSecs = secs',
                      memo = newMemo (),
                      nextId = rid + 1
                    }
                  end
            fun finishReplace (baseIdxOpt, oldRid, oldR, newR, shadow') =
              case checkSecCollision (st, SOME oldRid, newR) of
                SOME badAk => raise KeyConflict (keyConflictMsg (badAk, newR))
              | NONE =>
                  let
                    val newId = #nextId st
                    val newExn = #toExn pko newR
                    val (ovMap', added) = Hamt.insertHashed (probeHash, eqExn) (fn (_, v) => v) (ovMap, newExn, OvRow (baseIdxOpt, newId, newR))
                    val ovCount' = if added then ovCount + 1 else ovCount
                    val secs' = List.map (fn s => insertSecIdx (newId, newR) (removeSecIdx (oldRid, oldR) s)) (#eagerSecs st)
                  in
                    compactIfNeeded {
                      policy = #policy st,
                      primaryKey = pk,
                      primary = HashPrimary {
                        baseRows = baseRows,
                        baseBuckets = baseBuckets,
                        baseMask = baseMask,
                        ovMap = ovMap',
                        ovCount = ovCount',
                        baseShadow = shadow',
                        liveCount = liveCount
                      },
                      secKeys = #secKeys st,
                      eagerSecs = secs',
                      memo = newMemo (),
                      nextId = newId + 1
                    }
                  end
          in
            case ovHit of
              SOME (_, OvRow (bOpt, oldRid, oldR)) =>
                (case mode of
                   ModeStrict =>
                     if rowsEq (oldR, r) then st
                     else raise KeyConflict (keyConflictMsg (pk, r))
                 | ModeUpsert => finishReplace (bOpt, oldRid, oldR, r, baseShadow)
                 | ModeCombine comb =>
                     let val c = comb (oldR, r)
                         val () = #validateRow pko c
                     in
                       if #cmpRow pko (c, oldR) <> EQUAL then raise KeyConflict (keyConflictMsg (pk, r))
                       else finishReplace (bOpt, oldRid, oldR, c, baseShadow)
                     end)
            | SOME (_, OvTomb bIdx) =>
                finishNew (SOME bIdx, baseShadow, 1)
            | NONE =>
                (case probeBase (pk, baseRows, baseBuckets, baseMask, probeExn, probeHash) of
                   NONE => finishNew (NONE, baseShadow, 1)
                 | SOME (bIdx, oldR) =>
                     let
                       val shadow' = #1 (Hamt.insertHashed (hashInt bIdx, fn (a, b) => a = b) (fn (_, v) => v) (baseShadow, bIdx, ()))
                     in
                       case mode of
                         ModeStrict =>
                           if rowsEq (oldR, r) then st
                           else raise KeyConflict (keyConflictMsg (pk, r))
                       | ModeUpsert => finishReplace (SOME bIdx, bIdx + 1, oldR, r, shadow')
                       | ModeCombine comb =>
                           let val c = comb (oldR, r)
                               val () = #validateRow pko c
                           in
                             if #cmpRow pko (c, oldR) <> EQUAL then raise KeyConflict (keyConflictMsg (pk, r))
                             else finishReplace (SOME bIdx, bIdx + 1, oldR, c, shadow')
                           end
                     end)
          end
    end

  fun deleteByKey (ak as AnyKey k : 'r any_key) (probeExn : exn) (probeHash : word) (st : 'r store) : 'r store =
    let
      val () = ignore (#cmpExn k (probeExn, probeExn))
      val pk as AnyKey pko = #primaryKey st
    in
      if keyId ak = keyId pk then
        case #primary st of
          AvlPrimary t =>
            let
              val (t', rem) = Avl.removeBy (fn oldR => #cmpKeyRow pko (probeExn, oldR)) t
            in
              case rem of
                NONE => st
              | SOME (_, (oldId, oldR)) =>
                  let val secs' = List.map (removeSecIdx (oldId, oldR)) (#eagerSecs st)
                  in
                    {
                      policy = #policy st, primaryKey = pk, primary = AvlPrimary t',
                      secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = #nextId st
                    }
                  end
            end
        | HashPrimary {baseRows, baseBuckets, baseMask, ovMap, ovCount, baseShadow, liveCount} =>
            let
              val eqPred = fn e => #cmpExn pko (probeExn, e) = EQUAL
              val eqExn = fn (a, b) => #cmpExn pko (a, b) = EQUAL
            in
              case Hamt.findHashed (probeHash, eqPred) ovMap of
                SOME (_, OvTomb _) => st
              | SOME (_, OvRow (SOME bIdx, oldRid, oldR)) =>
                  let
                    val (ovMap', _) = Hamt.insertHashed (probeHash, eqExn) (fn (_, v) => v) (ovMap, probeExn, OvTomb bIdx)
                    val secs' = List.map (removeSecIdx (oldRid, oldR)) (#eagerSecs st)
                  in
                    {
                      policy = #policy st, primaryKey = pk,
                      primary = HashPrimary {
                        baseRows = baseRows, baseBuckets = baseBuckets, baseMask = baseMask,
                        ovMap = ovMap', ovCount = ovCount, baseShadow = baseShadow, liveCount = liveCount - 1
                      },
                      secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = #nextId st
                    }
                  end
              | SOME (_, OvRow (NONE, oldRid, oldR)) =>
                  let
                    val (ovMap', _) = Hamt.removeHashed (probeHash, eqPred) ovMap
                    val secs' = List.map (removeSecIdx (oldRid, oldR)) (#eagerSecs st)
                  in
                    {
                      policy = #policy st, primaryKey = pk,
                      primary = HashPrimary {
                        baseRows = baseRows, baseBuckets = baseBuckets, baseMask = baseMask,
                        ovMap = ovMap', ovCount = Int.max (0, ovCount - 1), baseShadow = baseShadow, liveCount = liveCount - 1
                      },
                      secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = #nextId st
                    }
                  end
              | NONE =>
                  (case probeBase (pk, baseRows, baseBuckets, baseMask, probeExn, probeHash) of
                     NONE => st
                   | SOME (bIdx, oldR) =>
                       let
                         val (ovMap', added) = Hamt.insertHashed (probeHash, eqExn) (fn (_, v) => v) (ovMap, probeExn, OvTomb bIdx)
                         val shadow' = #1 (Hamt.insertHashed (hashInt bIdx, fn (a, b) => a = b) (fn (_, v) => v) (baseShadow, bIdx, ()))
                         val secs' = List.map (removeSecIdx (bIdx + 1, oldR)) (#eagerSecs st)
                       in
                         {
                           policy = #policy st, primaryKey = pk,
                           primary = HashPrimary {
                             baseRows = baseRows, baseBuckets = baseBuckets, baseMask = baseMask,
                             ovMap = ovMap', ovCount = if added then ovCount + 1 else ovCount,
                             baseShadow = shadow', liveCount = liveCount - 1
                           },
                           secKeys = #secKeys st, eagerSecs = secs', memo = newMemo (), nextId = #nextId st
                         }
                       end)
            end
      else
        (* Delete matching secondary key via filter *)
        let
          val vec = toVectorRows st
          val n = Vector.length vec
          val kept = DynArray.new (Int.max (8, n), if n > 0 then Vector.sub (vec, 0) else raise Fail "unreachable")
          fun go i =
            if i >= n then ()
            else
              let val r = Vector.sub (vec, i)
              in
                if #cmpKeyRow k (probeExn, r) = EQUAL then () else DynArray.push (kept, r);
                go (i + 1)
              end
          val () = if n > 0 then go 0 else ()
        in
          if n = 0 then st
          else fromUniqueVector {policy = #policy st, primaryKey = pk, secKeys = #secKeys st} (DynArray.toVector kept)
        end
    end

  fun filterStore (pred : 'r -> bool) (st : 'r store) : 'r store =
    let
      val n = storeSize st
    in
      if n = 0 then st
      else
        let
          val vec = toVectorRows st
          val nv = Vector.length vec
          val out = DynArray.new (Int.max (8, nv div 2), Vector.sub (vec, 0))
          fun go i =
            if i >= nv then ()
            else
              let val r = Vector.sub (vec, i)
              in if pred r then DynArray.push (out, r) else (); go (i + 1) end
          val () = go 0
        in
          fromUniqueVector {policy = #policy st, primaryKey = #primaryKey st, secKeys = #secKeys st} (DynArray.toVector out)
        end
    end

  fun lookupKey (ak as AnyKey k : 'r any_key) (probeExn : exn) (probeHash : word) (st : 'r store) : 'r list =
    let
      val () = ignore (#cmpExn k (probeExn, probeExn))
      val pk as AnyKey pko = #primaryKey st
    in
      if keyId ak = keyId pk then
        case #primary st of
          AvlPrimary t =>
            (case Avl.findBy (fn r => #cmpKeyRow pko (probeExn, r)) t of
               SOME (_, (_, r)) => [r]
             | NONE => [])
        | HashPrimary {baseRows, baseBuckets, baseMask, ovMap, ...} =>
            (case Hamt.findHashed (probeHash, fn e => #cmpExn pko (probeExn, e) = EQUAL) ovMap of
               SOME (_, OvRow (_, _, r)) => [r]
             | SOME (_, OvTomb _) => []
             | NONE =>
                 case probeBase (pk, baseRows, baseBuckets, baseMask, probeExn, probeHash) of
                   SOME (_, r) => [r]
                 | NONE => [])
      else
        case List.find (fn SecAvl (a, _) => keyId a = keyId ak | SecHash (a, _) => keyId a = keyId ak) (#eagerSecs st) of
          SOME (SecAvl (_, t)) =>
            (case Avl.find (#cmpExn k) (t, probeExn) of
               SOME (UniqueSlot (_, r)) => [r]
             | SOME (MultiSlot xs) => List.map #2 xs
             | NONE => [])
        | SOME (SecHash (_, m)) =>
            (case Hamt.findHashed (probeHash, fn e => #cmpExn k (probeExn, e) = EQUAL) m of
               SOME (_, UniqueSlot (_, r)) => [r]
             | SOME (_, MultiSlot xs) => List.map #2 xs
             | NONE => [])
        | NONE =>
            let
              val fh =
                case List.find (fn MemoHash (kid, _) => kid = keyId ak | _ => false) (!(#entries (#memo st))) of
                  SOME (MemoHash (_, fh)) => fh
                | _ =>
                    let
                      val fhNew = buildFlatHash (ak, toVectorRows st)
                      val () = #builds (#memo st) := !(#builds (#memo st)) + 1
                      val () = #entries (#memo st) := MemoHash (keyId ak, fhNew) :: !(#entries (#memo st))
                    in
                      fhNew
                    end
            in
              lookupFlatHash (ak, fh, probeExn, probeHash)
            end
    end

  fun getOrBuildSorted (ak as AnyKey k : 'r any_key, st : 'r store) : 'r vector =
    case List.find (fn MemoSorted (kid, _) => kid = keyId ak | _ => false) (!(#entries (#memo st))) of
      SOME (MemoSorted (_, v)) => v
    | _ =>
        let
          val raw = toVectorRows st
          val n = Vector.length raw
          val sortedVec =
            if n <= 1 then raw
            else
              let
                val arr = Array.tabulate (n, fn i => Vector.sub (raw, i))
                val () = ArraySort.sort (#cmpRow k) arr
              in
                Array.vector arr
              end
          val () = #builds (#memo st) := !(#builds (#memo st)) + 1
          val () = #entries (#memo st) := MemoSorted (keyId ak, sortedVec) :: !(#entries (#memo st))
        in
          sortedVec
        end

  fun rangeLookupKey (ak as AnyKey k : 'r any_key)
                     (loOpt : (exn * word) option)
                     (hiOpt : (exn * word) option)
                     (st : 'r store) : 'r list =
    let
      val () = Option.app (fn (e, _) => ignore (#cmpExn k (e, e))) loOpt
      val () = Option.app (fn (e, _) => ignore (#cmpExn k (e, e))) hiOpt
      val emptyRange =
        case (loOpt, hiOpt) of
          (SOME (le, _), SOME (he, _)) => #cmpExn k (le, he) = GREATER
        | _ => false
    in
      if emptyRange orelse storeSize st = 0 then []
      else
        let
          val pk = #primaryKey st
          fun avlRangeRows t =
            let
              val loCmp = case loOpt of NONE => (fn _ => LESS) | SOME (le, _) => (fn r => #cmpKeyRow k (le, r))
              val hiCmp = case hiOpt of NONE => (fn _ => GREATER) | SOME (he, _) => (fn r => #cmpKeyRow k (he, r))
              val rev = Avl.foldRangeBy (loCmp, hiCmp) (fn (_, (_, r), acc) => r :: acc) [] t
            in
              List.rev rev
            end
          fun avlSecRangeRows t =
            let
              val loCmp = case loOpt of NONE => (fn _ => LESS) | SOME (le, _) => (fn e => #cmpExn k (le, e))
              val hiCmp = case hiOpt of NONE => (fn _ => GREATER) | SOME (he, _) => (fn e => #cmpExn k (he, e))
              val rev =
                Avl.foldRangeBy (loCmp, hiCmp)
                  (fn (_, UniqueSlot (_, r), acc) => r :: acc
                    | (_, MultiSlot xs, acc) => List.foldl (fn ((_, r), a) => r :: a) acc xs)
                  [] t
            in
              List.rev rev
            end
        in
          case (keyId ak = keyId pk, #primary st) of
            (true, AvlPrimary t) => avlRangeRows t
          | _ =>
              case List.find (fn SecAvl (a, _) => keyId a = keyId ak | _ => false) (#eagerSecs st) of
                SOME (SecAvl (_, t)) => avlSecRangeRows t
              | _ =>
                  let
                    val vec = getOrBuildSorted (ak, st)
                    val n = Vector.length vec
                    val loIdx =
                      case loOpt of
                        NONE => 0
                      | SOME (le, _) =>
                          BinarySearch.partitionPoint (fn i => #cmpKeyRow k (le, Vector.sub (vec, i)) = GREATER) (0, n)
                    val hiIdx =
                      case hiOpt of
                        NONE => n
                      | SOME (he, _) =>
                          BinarySearch.partitionPoint (fn i => #cmpKeyRow k (he, Vector.sub (vec, i)) <> LESS) (loIdx, n)
                    fun collect (i, acc) =
                      if i < loIdx then acc
                      else collect (i - 1, Vector.sub (vec, i) :: acc)
                  in
                    collect (hiIdx - 1, [])
                  end
        end
    end
end
