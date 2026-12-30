(* Canonical Reduced Ordered Binary Decision Diagram (ROBDD) engine
   (docs/plans/language/prolog.md, M2).

   Each registered variable owns an intrusive singly-linked unique table so
   adjacent-level swaps in Rudell's dynamic sifting run in O(|level_k|) time
   and update nodes in place without changing any live node handle. Only
   externally returned handles are pinned across sifting; unreachable internal
   sub-nodes from intermediate operations are garbage-collected before and
   during sifting. *)

(* Implements: BDD *)
structure Bdd :> BDD =
struct
  type var = int
  type node = int * int

  exception NodeLimit

  val nextMgrId : int ref = ref 1

  fun sortUniqueInts xs = ListSort.sortUnique Int.compare xs

  fun sortedDiff ([], _) = []
    | sortedDiff (xs, []) = xs
    | sortedDiff (x :: xs, y :: ys) =
        (case Int.compare (x, y) of
           LESS => x :: sortedDiff (xs, y :: ys)
         | EQUAL => sortedDiff (xs, ys)
         | GREATER => sortedDiff (x :: xs, ys))

  fun checkVar v =
    if v < 0 then raise Domain else ()

  fun checkVars vs =
    List.app checkVar vs

  (* ---- Word hashing (31-bit safe constants, no Overflow) ---- *)

  fun mix2 (a : int, b : int) : word =
    let
      val x = Word.fromInt a
      val y = Word.fromInt b
      val h = Word.xorb (Word.* (x, 0w1640531527), Word.* (y, 0w1103515245))
    in
      Word.xorb (h, Word.>> (h, 0w15))
    end

  fun mix3 (a : int, b : int, c : int) : word =
    let
      val x = Word.fromInt a
      val y = Word.fromInt b
      val z = Word.fromInt c
      val h1 = Word.xorb (Word.* (x, 0w1640531527), Word.* (y, 0w1103515245))
      val h2 = Word.xorb (Word.* (h1, 0w668265263), Word.* (z, 0w134775813))
    in
      Word.xorb (h2, Word.>> (h2, 0w15))
    end

  fun bucketIdx (cap : int, h : word) : int =
    Word.toInt (Word.andb (h, Word.fromInt (cap - 1)))

  fun extLookup (m : int IntTable.table, extV : int) : int =
    case IntTable.find (m, extV) of
      SOME vi => vi
    | NONE => ~1

  (* ---- 4-way associative ITE cache ---- *)

  val iteMaxCap = 262144

  type ite_cache = {
    k1 : int array ref,
    k2 : int array ref,
    k3 : int array ref,
    res : int array ref,
    used : int ref,
    evict : int ref
  }

  fun iteCacheCreate () : ite_cache =
    let val cap = 64
    in
      {k1 = ref (Array.array (cap, ~1)),
       k2 = ref (Array.array (cap, 0)),
       k3 = ref (Array.array (cap, 0)),
       res = ref (Array.array (cap, 0)),
       used = ref 0,
       evict = ref 0}
    end

  fun iteCacheClear ({k1, used, evict, ...} : ite_cache) : unit =
    (Array.modify (fn _ => ~1) (!k1);
     used := 0;
     evict := 0)

  fun iteCacheLookup ({k1, k2, k3, res, ...} : ite_cache, f : int, g : int, h : int) : int =
    let
      val a1 = !k1
      val a2 = !k2
      val a3 = !k3
      val ar = !res
      val cap = Array.length a1
      val mask = Word.fromInt (cap - 1)
      val base = bucketIdx (cap, mix3 (f, g, h))
      fun probe d =
        if d = 4 then ~1
        else
          let
            val idx = Word.toInt (Word.andb (Word.fromInt (base + d), mask))
            val c1 = Array.sub (a1, idx)
          in
            if c1 = f andalso Array.sub (a2, idx) = g andalso Array.sub (a3, idx) = h then
              Array.sub (ar, idx)
            else if c1 = ~1 then ~1
            else probe (d + 1)
          end
    in
      probe 0
    end

  fun iteCacheGrow ({k1, k2, k3, res, used, evict} : ite_cache) : unit =
    let
      val o1 = !k1
      val o2 = !k2
      val o3 = !k3
      val or = !res
      val oldCap = Array.length o1
      val newCap = oldCap * 2
      val n1 = Array.array (newCap, ~1)
      val n2 = Array.array (newCap, 0)
      val n3 = Array.array (newCap, 0)
      val nr = Array.array (newCap, 0)
      val mask = Word.fromInt (newCap - 1)
      val newUsed = ref 0
      fun reinsert (f, g, h, r) =
        let
          val base = bucketIdx (newCap, mix3 (f, g, h))
          fun probe d =
            if d = 4 then
              (Array.update (n1, base, f);
               Array.update (n2, base, g);
               Array.update (n3, base, h);
               Array.update (nr, base, r))
            else
              let val idx = Word.toInt (Word.andb (Word.fromInt (base + d), mask))
              in
                if Array.sub (n1, idx) = ~1 then
                  (Array.update (n1, idx, f);
                   Array.update (n2, idx, g);
                   Array.update (n3, idx, h);
                   Array.update (nr, idx, r);
                   newUsed := !newUsed + 1)
                else probe (d + 1)
              end
        in
          probe 0
        end
      fun loop i =
        if i = oldCap then ()
        else
          let val f = Array.sub (o1, i)
          in
            if f <> ~1 then reinsert (f, Array.sub (o2, i), Array.sub (o3, i), Array.sub (or, i))
            else ();
            loop (i + 1)
          end
    in
      loop 0;
      k1 := n1;
      k2 := n2;
      k3 := n3;
      res := nr;
      used := !newUsed;
      evict := 0
    end

  fun iteCacheStore (c as {k1, k2, k3, res, used, evict} : ite_cache, f : int, g : int, h : int, r : int) : unit =
    let
      val cap = Array.length (!k1)
      val () = if (!used) * 2 >= cap andalso cap < iteMaxCap then iteCacheGrow c else ()
      val a1 = !k1
      val a2 = !k2
      val a3 = !k3
      val ar = !res
      val cap = Array.length a1
      val mask = Word.fromInt (cap - 1)
      val base = bucketIdx (cap, mix3 (f, g, h))
      fun probe d =
        if d = 4 then
          let
            val slot = !evict
            val idx = Word.toInt (Word.andb (Word.fromInt (base + slot), mask))
          in
            evict := Word.toInt (Word.andb (Word.fromInt (slot + 1), 0w3));
            Array.update (a1, idx, f);
            Array.update (a2, idx, g);
            Array.update (a3, idx, h);
            Array.update (ar, idx, r)
          end
        else
          let
            val idx = Word.toInt (Word.andb (Word.fromInt (base + d), mask))
            val c1 = Array.sub (a1, idx)
          in
            if c1 = ~1 then
              (Array.update (a1, idx, f);
               Array.update (a2, idx, g);
               Array.update (a3, idx, h);
               Array.update (ar, idx, r);
               used := !used + 1)
            else if c1 = f andalso Array.sub (a2, idx) = g andalso Array.sub (a3, idx) = h then
              Array.update (ar, idx, r)
            else probe (d + 1)
          end
    in
      probe 0
    end

  (* ---- Per-variable intrusive unique table ---- *)

  type var_table = {
    buckets : int array ref,
    count : int ref
  }

  fun vtCreate () : var_table =
    {buckets = ref (Array.array (4, ~1)),
     count = ref 0}

  (* ---- Manager ---- *)

  type manager = {
    mgrId : int,
    nodeVar : int array ref,
    nodeLow : int array ref,
    nodeHigh : int array ref,
    nodeNext : int array ref,
    nodeNeg : int array ref,
    nodeExported : bool array ref,
    nextId : int ref,
    liveNodes : int ref,
    maxNodes : int option,
    freeIds : int list ref,
    numVars : int ref,
    varToLevel : int array ref,
    levelToVar : int array ref,
    varIdxToExt : int array ref,
    varTables : var_table array ref,
    extMap : int IntTable.table,
    reordered : bool ref,
    iteCache : ite_cache
  }

  fun createInternal (limitOpt : int option) : manager =
    let
      val initNodes = 32
      val initVars = 8
      val nLow = Array.array (initNodes, 0)
      val nHigh = Array.array (initNodes, 0)
      val nNeg = Array.array (initNodes, ~1)
      val () = Array.update (nLow, 1, 1)
      val () = Array.update (nHigh, 1, 1)
      val () = Array.update (nNeg, 0, 1)
      val () = Array.update (nNeg, 1, 0)
      val mid = !nextMgrId
      val () = nextMgrId := mid + 1
      val dummyVt = vtCreate ()
    in
      {mgrId = mid,
       nodeVar = ref (Array.array (initNodes, ~1)),
       nodeLow = ref nLow,
       nodeHigh = ref nHigh,
       nodeNext = ref (Array.array (initNodes, ~1)),
       nodeNeg = ref nNeg,
       nodeExported = ref (Array.array (initNodes, false)),
       nextId = ref 2,
       liveNodes = ref 2,
       maxNodes = limitOpt,
       freeIds = ref [],
       numVars = ref 0,
       varToLevel = ref (Array.array (initVars, 0)),
       levelToVar = ref (Array.array (initVars, 0)),
       varIdxToExt = ref (Array.array (initVars, 0)),
       varTables = ref (Array.array (initVars, dummyVt)),
       extMap = IntTable.new 16,
       reordered = ref false,
       iteCache = iteCacheCreate ()}
    end

  fun create () : manager = createInternal NONE

  fun createWithLimit ({maxNodes} : {maxNodes : int}) : manager =
    if maxNodes < 2 then raise Domain
    else createInternal (SOME maxNodes)

  fun nodeCount (mgr : manager) : int = !(#liveNodes mgr)

  fun isValid (mgr : manager, (mid, id) : node) : bool =
    mid = #mgrId mgr
    andalso (id = 0 orelse id = 1
             orelse (id >= 2 andalso id < !(#nextId mgr)
                     andalso Array.sub (!(#nodeVar mgr), id) <> ~1))

  fun unwrapNode (mgr : manager, n as (_, id) : node) : int =
    if isValid (mgr, n) then id else raise Domain

  fun growArray (arrRef : 'a array ref, default : 'a) : unit =
    let
      val old = !arrRef
      val oldLen = Array.length old
      val newArr = Array.array (oldLen * 2, default)
      val () = Array.copy {src = old, dst = newArr, di = 0}
    in
      arrRef := newArr
    end

  fun growNodes (mgr : manager) : unit =
    (growArray (#nodeVar mgr, ~1);
     growArray (#nodeLow mgr, 0);
     growArray (#nodeHigh mgr, 0);
     growArray (#nodeNext mgr, ~1);
     growArray (#nodeNeg mgr, ~1);
     growArray (#nodeExported mgr, false))

  fun growVars (mgr : manager) : unit =
    let
      val oldVt = !(#varTables mgr)
      val oldLen = Array.length oldVt
      val dummyVt = vtCreate ()
      val newVt = Array.tabulate (oldLen * 2, fn i => if i < oldLen then Array.sub (oldVt, i) else dummyVt)
    in
      growArray (#varToLevel mgr, 0);
      growArray (#levelToVar mgr, 0);
      growArray (#varIdxToExt mgr, 0);
      #varTables mgr := newVt
    end

  fun exportNode (mgr : manager, id : int) : node =
    (if id >= 2 then Array.update (!(#nodeExported mgr), id, true) else ();
     (#mgrId mgr, id))

  (* ---- Unique table operations ---- *)

  fun vtLookup (mgr : manager, {buckets, ...} : var_table, lo : int, hi : int) : int =
    let
      val bs = !buckets
      val cap = Array.length bs
      val nLow = !(#nodeLow mgr)
      val nHigh = !(#nodeHigh mgr)
      val nNext = !(#nodeNext mgr)
      fun walk id =
        if id = ~1 then ~1
        else if Array.sub (nLow, id) = lo andalso Array.sub (nHigh, id) = hi then id
        else walk (Array.sub (nNext, id))
    in
      walk (Array.sub (bs, bucketIdx (cap, mix2 (lo, hi))))
    end

  fun vtResize (mgr : manager, {buckets, ...} : var_table) : unit =
    let
      val oldBs = !buckets
      val oldCap = Array.length oldBs
      val newCap = oldCap * 2
      val newBs = Array.array (newCap, ~1)
      val nLow = !(#nodeLow mgr)
      val nHigh = !(#nodeHigh mgr)
      val nNext = !(#nodeNext mgr)
      fun moveChain id =
        if id = ~1 then ()
        else
          let
            val next = Array.sub (nNext, id)
            val idx = bucketIdx (newCap, mix2 (Array.sub (nLow, id), Array.sub (nHigh, id)))
          in
            Array.update (nNext, id, Array.sub (newBs, idx));
            Array.update (newBs, idx, id);
            moveChain next
          end
      fun loop i =
        if i = oldCap then ()
        else (moveChain (Array.sub (oldBs, i)); loop (i + 1))
    in
      loop 0;
      buckets := newBs
    end

  fun vtInsert (mgr : manager, vt as {buckets, count} : var_table, id : int) : unit =
    let
      val cap = Array.length (!buckets)
      val () = if !count + 1 > 2 * cap then vtResize (mgr, vt) else ()
      val bs = !buckets
      val cap = Array.length bs
      val lo = Array.sub (!(#nodeLow mgr), id)
      val hi = Array.sub (!(#nodeHigh mgr), id)
      val idx = bucketIdx (cap, mix2 (lo, hi))
    in
      Array.update (!(#nodeNext mgr), id, Array.sub (bs, idx));
      Array.update (bs, idx, id);
      count := !count + 1
    end

  fun vtDelete (mgr : manager, {buckets, count} : var_table, id : int) : unit =
    let
      val bs = !buckets
      val cap = Array.length bs
      val lo = Array.sub (!(#nodeLow mgr), id)
      val hi = Array.sub (!(#nodeHigh mgr), id)
      val idx = bucketIdx (cap, mix2 (lo, hi))
      val nNext = !(#nodeNext mgr)
      fun unlink (prev, cur) =
        if cur = ~1 then ()
        else if cur = id then
          let val next = Array.sub (nNext, cur)
          in
            if prev = ~1 then Array.update (bs, idx, next)
            else Array.update (nNext, prev, next);
            Array.update (nNext, cur, ~1);
            count := !count - 1
          end
        else unlink (cur, Array.sub (nNext, cur))
    in
      unlink (~1, Array.sub (bs, idx))
    end

  fun vtDrain (mgr : manager, {buckets, count} : var_table) : int list =
    let
      val bs = !buckets
      val cap = Array.length bs
      val nNext = !(#nodeNext mgr)
      fun drainChain (id, acc) =
        if id = ~1 then acc
        else
          let val next = Array.sub (nNext, id)
          in
            Array.update (nNext, id, ~1);
            drainChain (next, id :: acc)
          end
      fun loop (i, acc) =
        if i = cap then acc
        else
          let val head = Array.sub (bs, i)
          in
            if head = ~1 then loop (i + 1, acc)
            else
              (Array.update (bs, i, ~1);
               loop (i + 1, drainChain (head, acc)))
          end
      val nodes = loop (0, [])
    in
      count := 0;
      nodes
    end

  (* ---- Node and variable allocation ---- *)

  fun allocNode (mgr : manager, vi : int, lo : int, hi : int) : int =
    let
      val curLive = !(#liveNodes mgr)
      val () =
        case #maxNodes mgr of
          SOME lim => if curLive >= lim then raise NodeLimit else ()
        | NONE => ()
      val id =
        case !(#freeIds mgr) of
          x :: rest => (#freeIds mgr := rest; x)
        | [] =>
            let
              val nid = !(#nextId mgr)
              val () = if nid >= Array.length (!(#nodeVar mgr)) then growNodes mgr else ()
            in
              #nextId mgr := nid + 1;
              nid
            end
    in
      #liveNodes mgr := curLive + 1;
      Array.update (!(#nodeVar mgr), id, vi);
      Array.update (!(#nodeLow mgr), id, lo);
      Array.update (!(#nodeHigh mgr), id, hi);
      Array.update (!(#nodeNext mgr), id, ~1);
      Array.update (!(#nodeNeg mgr), id, ~1);
      Array.update (!(#nodeExported mgr), id, false);
      id
    end

  fun mk (mgr : manager, vi : int, lo : int, hi : int) : int =
    if lo = hi then lo
    else
      let
        val vt = Array.sub (!(#varTables mgr), vi)
        val existing = vtLookup (mgr, vt, lo, hi)
      in
        if existing >= 2 then existing
        else
          let val id = allocNode (mgr, vi, lo, hi)
          in
            vtInsert (mgr, vt, id);
            id
          end
      end

  fun ensureVar (mgr : manager, extV : var) : int =
    let
      val () = checkVar extV
      val existing = extLookup (#extMap mgr, extV)
    in
      if existing >= 0 then existing
      else
        let
          val vi = !(#numVars mgr)
          val () = if vi >= Array.length (!(#varToLevel mgr)) then growVars mgr else ()
          val () = #numVars mgr := vi + 1
          val l2v = !(#levelToVar mgr)
          val v2l = !(#varToLevel mgr)
          val v2e = !(#varIdxToExt mgr)
          val () = Array.update (v2e, vi, extV)
          val () = Array.update (!(#varTables mgr), vi, vtCreate ())
          val () = IntTable.insert (#extMap mgr, extV, vi)
        in
          if !(#reordered mgr) orelse vi = 0
             orelse Array.sub (v2e, Array.sub (l2v, vi - 1)) < extV then
            (Array.update (l2v, vi, vi);
             Array.update (v2l, vi, vi))
          else
            let
              fun shift lvl =
                if lvl = 0 then
                  (Array.update (l2v, 0, vi);
                   Array.update (v2l, vi, 0))
                else
                  let val prevV = Array.sub (l2v, lvl - 1)
                  in
                    if Array.sub (v2e, prevV) > extV then
                      (Array.update (l2v, lvl, prevV);
                       Array.update (v2l, prevV, lvl);
                       shift (lvl - 1))
                    else
                      (Array.update (l2v, lvl, vi);
                       Array.update (v2l, vi, lvl))
                  end
            in
              shift vi
            end;
          vi
        end
    end

  (* ---- Basic constructors and identity ---- *)

  fun zero (mgr : manager) : node = (#mgrId mgr, 0)
  fun one (mgr : manager) : node = (#mgrId mgr, 1)

  fun var (mgr : manager, extV : var) : node =
    let
      val () = checkVar extV
      val existing = extLookup (#extMap mgr, extV)
    in
      if existing >= 0 then
        exportNode (mgr, mk (mgr, existing, 0, 1))
      else
        (case #maxNodes mgr of
           SOME lim => if !(#liveNodes mgr) >= lim then raise NodeLimit else ()
         | NONE => ();
         let val vi = ensureVar (mgr, extV)
         in exportNode (mgr, mk (mgr, vi, 0, 1)) end)
    end

  fun same (a : node, b : node) : bool = a = b
  fun compare ((m1, i1) : node, (m2, i2) : node) : order =
    case Int.compare (m1, m2) of
      EQUAL => Int.compare (i1, i2)
    | ord => ord
  fun hash ((m, i) : node) : Word32.word = Hash.combine (Hash.int m, Hash.int i)
  fun isZero (mgr : manager, f : node) : bool = unwrapNode (mgr, f) = 0
  fun isOne (mgr : manager, f : node) : bool = unwrapNode (mgr, f) = 1

  fun inspect (mgr : manager, f : node) : (var * node * node) option =
    let
      val id = unwrapNode (mgr, f)
    in
      if id <= 1 then NONE
      else
        let
          val vi = Array.sub (!(#nodeVar mgr), id)
          val extV = Array.sub (!(#varIdxToExt mgr), vi)
          val lo = exportNode (mgr, Array.sub (!(#nodeLow mgr), id))
          val hi = exportNode (mgr, Array.sub (!(#nodeHigh mgr), id))
        in
          SOME (extV, lo, hi)
        end
    end

  (* ---- Internal negation and ITE ---- *)

  fun negRec (mgr : manager, f : int) : int =
    if f = 0 then 1
    else if f = 1 then 0
    else
      let val cached = Array.sub (!(#nodeNeg mgr), f)
      in
        if cached >= 0 then cached
        else
          let
            val vi = Array.sub (!(#nodeVar mgr), f)
            val lo = negRec (mgr, Array.sub (!(#nodeLow mgr), f))
            val hi = negRec (mgr, Array.sub (!(#nodeHigh mgr), f))
            val r = mk (mgr, vi, lo, hi)
          in
            Array.update (!(#nodeNeg mgr), f, r);
            Array.update (!(#nodeNeg mgr), r, f);
            r
          end
      end

  fun iteRec (mgr : manager, f : int, g : int, h : int) : int =
    if f = 1 then g
    else if f = 0 then h
    else if g = h then g
    else if g = 1 andalso h = 0 then f
    else if g = 0 andalso h = 1 then negRec (mgr, f)
    else
      let
        val nf = Array.sub (!(#nodeNeg mgr), f)
        val g = if g = f then 1 else if nf = g then 0 else g
        val h = if h = f then 0 else if nf = h then 1 else h
      in
        if g = h then g
        else if g = 1 andalso h = 0 then f
        else if g = 0 andalso h = 1 then negRec (mgr, f)
        else
          let
            val (f, g, h) =
              if g = 1 andalso f > h then (h, 1, f)
              else if h = 0 andalso f > g then (g, f, 0)
              else (f, g, h)
            val cached = iteCacheLookup (#iteCache mgr, f, g, h)
          in
            if cached >= 0 then cached
            else
              let
                val nVar = !(#nodeVar mgr)
                val v2l = !(#varToLevel mgr)
                val fv = Array.sub (nVar, f)
                val fl = Array.sub (v2l, fv)
                val (topV, topL) =
                  if g >= 2 then
                    let
                      val gv = Array.sub (nVar, g)
                      val gl = Array.sub (v2l, gv)
                    in
                      if gl < fl then (gv, gl) else (fv, fl)
                    end
                  else (fv, fl)
                val topV =
                  if h >= 2 then
                    let
                      val hv = Array.sub (nVar, h)
                      val hl = Array.sub (v2l, hv)
                    in
                      if hl < topL then hv else topV
                    end
                  else topV
                val nLow = !(#nodeLow mgr)
                val nHigh = !(#nodeHigh mgr)
                val (f0, f1) = if fv = topV then (Array.sub (nLow, f), Array.sub (nHigh, f)) else (f, f)
                val (g0, g1) =
                  if g >= 2 andalso Array.sub (nVar, g) = topV then
                    (Array.sub (nLow, g), Array.sub (nHigh, g))
                  else (g, g)
                val (h0, h1) =
                  if h >= 2 andalso Array.sub (nVar, h) = topV then
                    (Array.sub (nLow, h), Array.sub (nHigh, h))
                  else (h, h)
                val lo = iteRec (mgr, f0, g0, h0)
                val hi = iteRec (mgr, f1, g1, h1)
                val r = mk (mgr, topV, lo, hi)
              in
                iteCacheStore (#iteCache mgr, f, g, h, r);
                r
              end
          end
      end

  fun neg (mgr : manager, f : node) : node =
    exportNode (mgr, negRec (mgr, unwrapNode (mgr, f)))
  fun ite (mgr : manager, f : node, g : node, h : node) : node =
    exportNode (mgr, iteRec (mgr, unwrapNode (mgr, f), unwrapNode (mgr, g), unwrapNode (mgr, h)))
  fun conj (mgr : manager, f : node, g : node) : node =
    exportNode (mgr, iteRec (mgr, unwrapNode (mgr, f), unwrapNode (mgr, g), 0))
  fun disj (mgr : manager, f : node, g : node) : node =
    exportNode (mgr, iteRec (mgr, unwrapNode (mgr, f), 1, unwrapNode (mgr, g)))
  fun imp (mgr : manager, f : node, g : node) : node =
    exportNode (mgr, iteRec (mgr, unwrapNode (mgr, f), unwrapNode (mgr, g), 1))

  fun xor (mgr : manager, f0 : node, g0 : node) : node =
    let
      val f = unwrapNode (mgr, f0)
      val g = unwrapNode (mgr, g0)
    in
      exportNode (mgr,
        if f = g then 0
        else if f = 0 then g
        else if f = 1 then negRec (mgr, g)
        else if g = 0 then f
        else if g = 1 then negRec (mgr, f)
        else iteRec (mgr, f, negRec (mgr, g), g))
    end

  fun iff (mgr : manager, f0 : node, g0 : node) : node =
    let
      val f = unwrapNode (mgr, f0)
      val g = unwrapNode (mgr, g0)
    in
      exportNode (mgr,
        if f = g then 1
        else if f = 0 then negRec (mgr, g)
        else if f = 1 then g
        else if g = 0 then negRec (mgr, f)
        else if g = 1 then f
        else iteRec (mgr, f, g, negRec (mgr, g)))
    end

  (* ---- Cardinality constraint via bottom-up DP ---- *)

  fun card (mgr : manager, ranges : (int * int) list, nodes0 : node list) : node =
    let
      val nodes = List.map (fn u => unwrapNode (mgr, u)) nodes0
      fun strip ([], ones, acc) = (ones, acc)
        | strip (u :: rest, ones, acc) =
            if u = 0 then strip (rest, ones, acc)
            else if u = 1 then strip (rest, ones + 1, acc)
            else strip (rest, ones, u :: acc)
      val (baseOnes, nonConst) = strip (nodes, 0, [])
      val m = List.length nonConst
      fun inRanges k =
        List.exists (fn (lo, hi) => lo <= k andalso k <= hi) ranges
      val allowed = Array.tabulate (m + 1, fn s => inRanges (s + baseOnes))
      fun checkAll (i, allT, allF) =
        if i > m then (allT, allF)
        else
          let val a = Array.sub (allowed, i)
          in checkAll (i + 1, allT andalso a, allF andalso not a) end
      val (allT, allF) = checkAll (0, true, true)
    in
      if allT then one mgr
      else if allF then zero mgr
      else
        let
          val nVar = !(#nodeVar mgr)
          val v2l = !(#varToLevel mgr)
          fun cmpNode (a, b) =
            let
              val la = Array.sub (v2l, Array.sub (nVar, a))
              val lb = Array.sub (v2l, Array.sub (nVar, b))
            in
              case Int.compare (la, lb) of
                EQUAL => Int.compare (a, b)
              | ord => ord
            end
          val sorted = Vector.fromList (ListSort.sort cmpNode nonConst)
          val dp = Array.tabulate (m + 1, fn s => if Array.sub (allowed, s) then 1 else 0)
          fun outer i =
            if i < 0 then ()
            else
              let
                val e = Vector.sub (sorted, i)
                fun inner s =
                  if s > i then ()
                  else
                    let val r = iteRec (mgr, e, Array.sub (dp, s + 1), Array.sub (dp, s))
                    in
                      Array.update (dp, s, r);
                      inner (s + 1)
                    end
              in
                inner 0;
                outer (i - 1)
              end
        in
          outer (m - 1);
          exportNode (mgr, Array.sub (dp, 0))
        end
    end

  (* ---- Restriction and quantification ---- *)

  fun restrict (mgr : manager, f0 : node, extV : var, b : bool) : node =
    let
      val f = unwrapNode (mgr, f0)
      val () = checkVar extV
      val vi = extLookup (#extMap mgr, extV)
    in
      if vi < 0 orelse f <= 1 then f0
      else
        let
          val targetLvl = Array.sub (!(#varToLevel mgr), vi)
          val memo : int IntTable.table = IntTable.new 16
          fun go u =
            if u <= 1 then u
            else
              let
                val uv = Array.sub (!(#nodeVar mgr), u)
                val ul = Array.sub (!(#varToLevel mgr), uv)
              in
                if ul > targetLvl then u
                else if uv = vi then
                  if b then Array.sub (!(#nodeHigh mgr), u) else Array.sub (!(#nodeLow mgr), u)
                else
                  case IntTable.find (memo, u) of
                    SOME r => r
                  | NONE =>
                      let
                        val lo = go (Array.sub (!(#nodeLow mgr), u))
                        val hi = go (Array.sub (!(#nodeHigh mgr), u))
                        val r = mk (mgr, uv, lo, hi)
                      in
                        IntTable.insert (memo, u, r);
                        r
                      end
              end
        in
          exportNode (mgr, go f)
        end
    end

  fun quantifyRec (mgr : manager, isExists : bool, vars : var list, f : int) : int =
    let
      val () = checkVars vars
    in
      if f <= 1 then f
      else
        let
          val nVars = !(#numVars mgr)
          val inSet = Array.array (nVars, false)
          val maxLvl = ref ~1
          val v2l = !(#varToLevel mgr)
          fun mark [] = ()
            | mark (v :: rest) =
                let val vi = extLookup (#extMap mgr, v)
                in
                  if vi >= 0 then
                    let val lvl = Array.sub (v2l, vi)
                    in
                      Array.update (inSet, vi, true);
                      if lvl > !maxLvl then maxLvl := lvl else ()
                    end
                  else ();
                  mark rest
                end
          val () = mark vars
          val stopLvl = !maxLvl
        in
          if stopLvl < 0 then f
          else
            let
              val memo : int IntTable.table = IntTable.new 16
              fun go u =
                if u <= 1 then u
                else
                  let
                    val uv = Array.sub (!(#nodeVar mgr), u)
                    val ul = Array.sub (!(#varToLevel mgr), uv)
                  in
                    if ul > stopLvl then u
                    else
                      case IntTable.find (memo, u) of
                        SOME r => r
                      | NONE =>
                          let
                            val rawLo = Array.sub (!(#nodeLow mgr), u)
                            val rawHi = Array.sub (!(#nodeHigh mgr), u)
                            val r =
                              if Array.sub (inSet, uv) then
                                let val lo = go rawLo
                                in
                                  if isExists then
                                    if lo = 1 then 1 else iteRec (mgr, lo, 1, go rawHi)
                                  else
                                    if lo = 0 then 0 else iteRec (mgr, lo, go rawHi, 0)
                                end
                              else
                                let
                                  val lo = go rawLo
                                  val hi = go rawHi
                                in
                                  mk (mgr, uv, lo, hi)
                                end
                          in
                            IntTable.insert (memo, u, r);
                            r
                          end
                  end
            in
              go f
            end
        end
    end

  fun exists (mgr : manager, vars : var list, f : node) : node =
    exportNode (mgr, quantifyRec (mgr, true, vars, unwrapNode (mgr, f)))

  fun forall (mgr : manager, vars : var list, f : node) : node =
    exportNode (mgr, quantifyRec (mgr, false, vars, unwrapNode (mgr, f)))

  (* ---- Support and linear-time implied units ---- *)

  fun supportInternal (mgr : manager, f : int) : var list =
    if f <= 1 then []
    else
      let
        val nVars = !(#numVars mgr)
        val seenVar = Array.array (nVars, false)
        val visited : unit IntTable.table = IntTable.new 16
        val nVar = !(#nodeVar mgr)
        val nLow = !(#nodeLow mgr)
        val nHigh = !(#nodeHigh mgr)
        fun dfs u =
          if u <= 1 then ()
          else if IntTable.member (visited, u) then ()
          else
            (IntTable.insert (visited, u, ());
             Array.update (seenVar, Array.sub (nVar, u), true);
             dfs (Array.sub (nLow, u));
             dfs (Array.sub (nHigh, u)))
        val () = dfs f
        val v2e = !(#varIdxToExt mgr)
        fun collect (i, acc) =
          if i = nVars then acc
          else if Array.sub (seenVar, i) then collect (i + 1, Array.sub (v2e, i) :: acc)
          else collect (i + 1, acc)
      in
        ListSort.sort Int.compare (collect (0, []))
      end

  fun support (mgr : manager, f : node) : var list =
    supportInternal (mgr, unwrapNode (mgr, f))

  fun impliedUnits (mgr : manager, f0 : node) : (var * bool) list =
    let
      val f = unwrapNode (mgr, f0)
    in
      if f <= 1 then []
    else
      let
        val nVars = !(#numVars mgr)
        val nVar = !(#nodeVar mgr)
        val nLow = !(#nodeLow mgr)
        val nHigh = !(#nodeHigh mgr)
        val v2l = !(#varToLevel mgr)
        val l2v = !(#levelToVar mgr)
        val v2e = !(#varIdxToExt mgr)
        val fl = Array.sub (v2l, Array.sub (nVar, f))
        val skipDiff = Array.array (nVars + 1, 0)
        val hasLow = Array.array (nVars, false)
        val hasHigh = Array.array (nVars, false)
        val visited : unit IntTable.table = IntTable.new 16
        fun childLevel c =
          if c = 1 then nVars else Array.sub (v2l, Array.sub (nVar, c))
        fun addSkip (ul, cl) =
          if ul + 1 < cl then
            (Array.update (skipDiff, ul + 1, Array.sub (skipDiff, ul + 1) + 1);
             Array.update (skipDiff, cl, Array.sub (skipDiff, cl) - 1))
          else ()
        fun dfs u =
          if u <= 1 then ()
          else if IntTable.member (visited, u) then ()
          else
            let
              val () = IntTable.insert (visited, u, ())
              val ul = Array.sub (v2l, Array.sub (nVar, u))
              val lo = Array.sub (nLow, u)
              val hi = Array.sub (nHigh, u)
            in
              if lo <> 0 then
                (Array.update (hasLow, ul, true);
                 addSkip (ul, childLevel lo);
                 if lo >= 2 then dfs lo else ())
              else ();
              if hi <> 0 then
                (Array.update (hasHigh, ul, true);
                 addSkip (ul, childLevel hi);
                 if hi >= 2 then dfs hi else ())
              else ()
            end
        val () = dfs f
        fun sweep (lvl, active, acc) =
          if lvl = nVars then acc
          else
            let
              val active' = active + Array.sub (skipDiff, lvl)
              val acc' =
                if active' = 0 then
                  let
                    val lo = Array.sub (hasLow, lvl)
                    val hi = Array.sub (hasHigh, lvl)
                  in
                    if lo andalso not hi then
                      (Array.sub (v2e, Array.sub (l2v, lvl)), false) :: acc
                    else if hi andalso not lo then
                      (Array.sub (v2e, Array.sub (l2v, lvl)), true) :: acc
                    else acc
                  end
                else acc
            in
              sweep (lvl + 1, active', acc')
            end
        val units = sweep (fl, 0, [])
      in
        ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) units
      end
    end

  (* ---- Satisfiability, exact counting, weighted max, and model folding ---- *)

  fun satOne (mgr : manager, f0 : node) : (var * bool) list option =
    let
      val f = unwrapNode (mgr, f0)
    in
      if f = 0 then NONE
      else if f = 1 then SOME []
      else
        let
          val nVar = !(#nodeVar mgr)
          val nLow = !(#nodeLow mgr)
          val nHigh = !(#nodeHigh mgr)
          val v2e = !(#varIdxToExt mgr)
          fun walk (u, acc) =
            if u = 1 then acc
            else
              let
                val v = Array.sub (v2e, Array.sub (nVar, u))
                val lo = Array.sub (nLow, u)
              in
                if lo <> 0 then walk (lo, (v, false) :: acc)
                else walk (Array.sub (nHigh, u), (v, true) :: acc)
              end
          val path = walk (f, [])
        in
          SOME (ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) path)
        end
    end

  fun pow2 (k : int) : IntInf.int =
    IntInf.<< (IntInf.fromInt 1, Word.fromInt k)

  fun satCount (mgr : manager, vars : var list, f0 : node) : IntInf.int =
    let
      val f = unwrapNode (mgr, f0)
      val () = checkVars vars
      val uniqVars = sortUniqueInts vars
    in
      if f = 0 then IntInf.fromInt 0
      else if f = 1 then pow2 (List.length uniqVars)
      else
        let
          val extra = sortedDiff (supportInternal (mgr, f), uniqVars)
          val f' = if List.null extra then f else quantifyRec (mgr, true, extra, f)
        in
          if f' = 0 then IntInf.fromInt 0
          else if f' = 1 then pow2 (List.length uniqVars)
          else
            let
              val nVars = !(#numVars mgr)
              val v2l = !(#varToLevel mgr)
              val nVar = !(#nodeVar mgr)
              val nLow = !(#nodeLow mgr)
              val nHigh = !(#nodeHigh mgr)
              val inLevel = Array.array (nVars, false)
              fun classify ([], unreg) = unreg
                | classify (v :: rest, unreg) =
                    let val vi = extLookup (#extMap mgr, v)
                    in
                      if vi >= 0 then
                        (Array.update (inLevel, Array.sub (v2l, vi), true);
                         classify (rest, unreg))
                      else classify (rest, unreg + 1)
                    end
              val unregCount = classify (uniqVars, 0)
              val prefix = Array.array (nVars + 1, 0)
              fun buildPrefix i =
                if i = nVars then ()
                else
                  let val prev = Array.sub (prefix, i)
                  in
                    Array.update (prefix, i + 1, prev + (if Array.sub (inLevel, i) then 1 else 0));
                    buildPrefix (i + 1)
                  end
              val () = buildPrefix 0
              fun lvlOf u =
                if u = 1 then nVars else Array.sub (v2l, Array.sub (nVar, u))
              val zeroInf = IntInf.fromInt 0
              val oneInf = IntInf.fromInt 1
              val memo : IntInf.int IntTable.table = IntTable.new 16
              fun count u =
                if u = 0 then zeroInf
                else if u = 1 then oneInf
                else
                  case IntTable.find (memo, u) of
                    SOME c => c
                  | NONE =>
                      let
                        val ul = Array.sub (v2l, Array.sub (nVar, u))
                        val nextPref = Array.sub (prefix, ul + 1)
                        val lo = Array.sub (nLow, u)
                        val hi = Array.sub (nHigh, u)
                        val cLo =
                          if lo = 0 then zeroInf
                          else IntInf.<< (count lo, Word.fromInt (Array.sub (prefix, lvlOf lo) - nextPref))
                        val cHi =
                          if hi = 0 then zeroInf
                          else IntInf.<< (count hi, Word.fromInt (Array.sub (prefix, lvlOf hi) - nextPref))
                        val res = IntInf.+ (cLo, cHi)
                      in
                        IntTable.insert (memo, u, res);
                        res
                      end
              val fl = Array.sub (v2l, Array.sub (nVar, f'))
              val rootSkipped = Array.sub (prefix, fl) + unregCount
            in
              IntInf.<< (count f', Word.fromInt rootSkipped)
            end
        end
    end

  fun consolidateWeights (weights : (var * IntInf.int) list) : (var * IntInf.int) list =
    let
      val () = List.app (fn (v, _) => checkVar v) weights
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) weights
      fun combine [] = []
        | combine [x] = [x]
        | combine ((v1, w1) :: (v2, w2) :: rest) =
            if v1 = v2 then combine ((v1, IntInf.+ (w1, w2)) :: rest)
            else (v1, w1) :: combine ((v2, w2) :: rest)
    in
      combine sorted
    end

  fun weightedMax (mgr : manager, weights : (var * IntInf.int) list, f0 : node)
      : (IntInf.int * (var * bool) list) option =
    let
      val f = unwrapNode (mgr, f0)
      val uniqWeights = consolidateWeights weights
      val zeroInf = IntInf.fromInt 0
    in
      if f = 0 then NONE
      else if f = 1 then
        let
          fun eval ([], total, acc) = (total, List.rev acc)
            | eval ((v, w) :: rest, total, acc) =
                if IntInf.> (w, zeroInf) then
                  eval (rest, IntInf.+ (total, w), (v, true) :: acc)
                else
                  eval (rest, total, (v, false) :: acc)
        in
          SOME (eval (uniqWeights, zeroInf, []))
        end
      else
        let
          val nVars = !(#numVars mgr)
          val v2l = !(#varToLevel mgr)
          val nVar = !(#nodeVar mgr)
          val nLow = !(#nodeLow mgr)
          val nHigh = !(#nodeHigh mgr)
          val varWeight = Array.array (nVars, zeroInf)
          fun assignWeights ([], unregSum) = unregSum
            | assignWeights ((v, w) :: rest, unregSum) =
                let val vi = extLookup (#extMap mgr, v)
                in
                  if vi >= 0 then
                    (Array.update (varWeight, Array.sub (v2l, vi), w);
                     assignWeights (rest, unregSum))
                  else if IntInf.> (w, zeroInf) then
                    assignWeights (rest, IntInf.+ (unregSum, w))
                  else assignWeights (rest, unregSum)
                end
          val unregSum = assignWeights (uniqWeights, zeroInf)
          val posPrefix = Array.array (nVars + 1, zeroInf)
          fun buildPos i =
            if i = nVars then ()
            else
              let
                val prev = Array.sub (posPrefix, i)
                val w = Array.sub (varWeight, i)
                val next = if IntInf.> (w, zeroInf) then IntInf.+ (prev, w) else prev
              in
                Array.update (posPrefix, i + 1, next);
                buildPos (i + 1)
              end
          val () = buildPos 0
          fun lvlOf u =
            if u = 1 then nVars else Array.sub (v2l, Array.sub (nVar, u))
          fun skipGain (fromLvl, toLvl) =
            IntInf.- (Array.sub (posPrefix, toLvl), Array.sub (posPrefix, fromLvl))
          val memo : (IntInf.int * bool) IntTable.table = IntTable.new 16
          fun best u =
            if u = 1 then (zeroInf, false)
            else
              case IntTable.find (memo, u) of
                SOME r => r
              | NONE =>
                  let
                    val ul = Array.sub (v2l, Array.sub (nVar, u))
                    val w = Array.sub (varWeight, ul)
                    val lo = Array.sub (nLow, u)
                    val hi = Array.sub (nHigh, u)
                    val res =
                      if lo = 0 then
                        let
                          val (bh, _) = best hi
                          val vh = IntInf.+ (w, IntInf.+ (bh, skipGain (ul + 1, lvlOf hi)))
                        in
                          (vh, true)
                        end
                      else if hi = 0 then
                        let
                          val (bl, _) = best lo
                          val vl = IntInf.+ (bl, skipGain (ul + 1, lvlOf lo))
                        in
                          (vl, false)
                        end
                      else
                        let
                          val (bl, _) = best lo
                          val (bh, _) = best hi
                          val vl = IntInf.+ (bl, skipGain (ul + 1, lvlOf lo))
                          val vh = IntInf.+ (w, IntInf.+ (bh, skipGain (ul + 1, lvlOf hi)))
                        in
                          if IntInf.> (vh, vl) then (vh, true) else (vl, false)
                        end
                  in
                    IntTable.insert (memo, u, res);
                    res
                  end
          val (rootBest, _) = best f
          val fl = Array.sub (v2l, Array.sub (nVar, f))
          val total = IntInf.+ (Array.sub (posPrefix, fl), IntInf.+ (rootBest, unregSum))
          val assignByLvl = Array.tabulate (nVars, fn lvl => IntInf.> (Array.sub (varWeight, lvl), zeroInf))
          fun trace u =
            if u = 1 then ()
            else
              let
                val ul = Array.sub (v2l, Array.sub (nVar, u))
                val (_, tookHi) =
                  case IntTable.find (memo, u) of
                    SOME r => r
                  | NONE => (zeroInf, false)
              in
                Array.update (assignByLvl, ul, tookHi);
                trace (if tookHi then Array.sub (nHigh, u) else Array.sub (nLow, u))
              end
          val () = trace f
          val assignment =
            List.map
              (fn (v, w) =>
                 let val vi = extLookup (#extMap mgr, v)
                 in
                   if vi >= 0 then (v, Array.sub (assignByLvl, Array.sub (v2l, vi)))
                   else (v, IntInf.> (w, zeroInf))
                 end)
              uniqWeights
        in
          SOME (total, assignment)
        end
    end

  fun foldModels (mgr : manager, vars : var list, f0 : node)
      (step : (var * bool) list * 'a -> 'a) (init : 'a) : 'a =
    let
      val f = unwrapNode (mgr, f0)
      val () = checkVars vars
      val uniqVars = sortUniqueInts vars
    in
      if f = 0 then init
      else
        let
          val extra = sortedDiff (supportInternal (mgr, f), uniqVars)
          val f' = if List.null extra then f else quantifyRec (mgr, true, extra, f)
        in
          if f' = 0 then init
          else
            let
              val sortedVars = Vector.fromList uniqVars
              val numUniq = Vector.length sortedVars
              val nVars = !(#numVars mgr)
              val v2l = !(#varToLevel mgr)
              val nVar = !(#nodeVar mgr)
              val nLow = !(#nodeLow mgr)
              val nHigh = !(#nodeHigh mgr)
              val tagged =
                List.tabulate (numUniq, fn pos =>
                  let
                    val extV = Vector.sub (sortedVars, pos)
                    val vi = extLookup (#extMap mgr, extV)
                  in
                    if vi >= 0 then (SOME vi, Array.sub (v2l, vi), pos)
                    else (NONE, nVars + pos, pos)
                  end)
              val ordered =
                Vector.fromList
                  (List.map (fn (viOpt, _, pos) => (viOpt, pos))
                     (ListSort.sort (fn ((_, l1, _), (_, l2, _)) => Int.compare (l1, l2)) tagged))
              val snapVar = ref (Array.array (16, ~1))
              val snapLow = ref (Array.array (16, 0))
              val snapHigh = ref (Array.array (16, 0))
              val snapNext = ref 2
              val snapMap : int IntTable.table = IntTable.new 16
              fun snapNode u =
                if u <= 1 then u
                else
                  case IntTable.find (snapMap, u) of
                    SOME sid => sid
                  | NONE =>
                      let
                        val sid = !snapNext
                        val () = snapNext := sid + 1
                        val () =
                          if sid >= Array.length (!snapVar) then
                            (growArray (snapVar, ~1);
                             growArray (snapLow, 0);
                             growArray (snapHigh, 0))
                          else ()
                        val () = IntTable.insert (snapMap, u, sid)
                        val vi = Array.sub (nVar, u)
                        val lo = snapNode (Array.sub (nLow, u))
                        val hi = snapNode (Array.sub (nHigh, u))
                      in
                        Array.update (!snapVar, sid, vi);
                        Array.update (!snapLow, sid, lo);
                        Array.update (!snapHigh, sid, hi);
                        sid
                      end
              val rootSnap = snapNode f'
              val sVar = !snapVar
              val sLow = !snapLow
              val sHigh = !snapHigh
              val vals = Array.array (numUniq, false)
              fun buildModel () =
                List.tabulate (numUniq, fn i => (Vector.sub (sortedVars, i), Array.sub (vals, i)))
              fun go (idx, u, acc) =
                if u = 0 then acc
                else if idx = numUniq then step (buildModel (), acc)
                else
                  let
                    val (viOpt, pos) = Vector.sub (ordered, idx)
                    val (lo, hi) =
                      case viOpt of
                        SOME vi =>
                          if u >= 2 andalso Array.sub (sVar, u) = vi then
                            (Array.sub (sLow, u), Array.sub (sHigh, u))
                          else (u, u)
                      | NONE => (u, u)
                    val () = Array.update (vals, pos, false)
                    val acc1 = go (idx + 1, lo, acc)
                    val () = Array.update (vals, pos, true)
                  in
                    go (idx + 1, hi, acc1)
                  end
            in
              go (0, rootSnap, init)
            end
        end
    end

  (* ---- Rudell dynamic variable sifting ---- *)

  fun reorderSift (mgr : manager, roots0 : node list) : unit =
    let
      val roots = sortUniqueInts (List.map (fn r => unwrapNode (mgr, r)) roots0)
      val nVars = !(#numVars mgr)
    in
      if nVars <= 1 orelse List.null roots then ()
      else
        let
          val () = List.app (fn r => ignore (exportNode (mgr, r))) roots
          val initCap = Array.length (!(#nodeVar mgr))
          val allRef = ref (Array.array (initCap, 0))
          val rootRef = ref (Array.array (initCap, 0))
          val totalSize = ref 0
          val liveSize = ref 0

          fun ensureRefCap (id : int) : unit =
            let
              fun grow () =
                if id < Array.length (!allRef) then ()
                else
                  (growArray (allRef, 0);
                   growArray (rootRef, 0);
                   grow ())
            in
              grow ()
            end

          fun incAllRef id =
            if id <= 1 then ()
            else
              let
                val a = !allRef
                val r = Array.sub (a, id)
              in
                Array.update (a, id, r + 1);
                if r = 0 then
                  (totalSize := !totalSize + 1;
                   incAllRef (Array.sub (!(#nodeLow mgr), id));
                   incAllRef (Array.sub (!(#nodeHigh mgr), id)))
                else ()
              end

          fun incRootRef id =
            if id <= 1 then ()
            else
              let
                val rr = !rootRef
                val r = Array.sub (rr, id)
              in
                Array.update (rr, id, r + 1);
                if r = 0 then
                  (liveSize := !liveSize + 1;
                   incRootRef (Array.sub (!(#nodeLow mgr), id));
                   incRootRef (Array.sub (!(#nodeHigh mgr), id)))
                else ()
              end

          fun decRootRef id =
            if id <= 1 then ()
            else
              let
                val rr = !rootRef
                val r = Array.sub (rr, id) - 1
              in
                Array.update (rr, id, r);
                if r = 0 then
                  (liveSize := !liveSize - 1;
                   decRootRef (Array.sub (!(#nodeLow mgr), id));
                   decRootRef (Array.sub (!(#nodeHigh mgr), id)))
                else ()
              end

          fun decAllRef (id : int) : unit =
            if id <= 1 then ()
            else
              let
                val a = !allRef
                val r = Array.sub (a, id) - 1
              in
                Array.update (a, id, r);
                if r = 0 then
                  let
                    val vi = Array.sub (!(#nodeVar mgr), id)
                    val lo = Array.sub (!(#nodeLow mgr), id)
                    val hi = Array.sub (!(#nodeHigh mgr), id)
                    val () = totalSize := !totalSize - 1
                    val () =
                      if vi >= 0 then vtDelete (mgr, Array.sub (!(#varTables mgr), vi), id)
                      else ()
                    val () = Array.update (!(#nodeVar mgr), id, ~1)
                    val () = Array.update (!(#nodeNeg mgr), id, ~1)
                    val () = Array.update (!(#nodeExported mgr), id, false)
                    val () = #freeIds mgr := id :: !(#freeIds mgr)
                    val () = #liveNodes mgr := !(#liveNodes mgr) - 1
                  in
                    decAllRef lo;
                    decAllRef hi
                  end
                else ()
              end

          (* Pin only externally returned handles and collect unreachable
             internal sub-nodes before sifting. *)
          val nExisting = !(#nextId mgr)
          fun markExported id =
            if id = nExisting then ()
            else
              (if Array.sub (!(#nodeVar mgr), id) <> ~1
                  andalso Array.sub (!(#nodeExported mgr), id) then
                 incAllRef id
               else ();
               markExported (id + 1))
          val () = markExported 2

          fun sweepDead id =
            if id = nExisting then ()
            else
              let val vi = Array.sub (!(#nodeVar mgr), id)
              in
                if vi <> ~1 andalso Array.sub (!allRef, id) = 0 then
                  (vtDelete (mgr, Array.sub (!(#varTables mgr), vi), id);
                   Array.update (!(#nodeVar mgr), id, ~1);
                   Array.update (!(#nodeNeg mgr), id, ~1);
                   Array.update (!(#nodeExported mgr), id, false);
                   #freeIds mgr := id :: !(#freeIds mgr);
                   #liveNodes mgr := !(#liveNodes mgr) - 1)
                else ();
                sweepDead (id + 1)
              end
          val () = sweepDead 2

          (* Initialize root reachability reference counts and liveSize *)
          val () = List.app incRootRef roots

          (* Collect variables that have live nodes in roots, sorted by
             descending reachable node count (tie-broken by external var). *)
          val countByVar = Array.array (nVars, 0)
          fun countLive id =
            if id = nExisting then ()
            else
              (if Array.sub (!rootRef, id) > 0 then
                 let val vi = Array.sub (!(#nodeVar mgr), id)
                 in Array.update (countByVar, vi, Array.sub (countByVar, vi) + 1) end
               else ();
               countLive (id + 1))
          val () = countLive 2

          val v2e = !(#varIdxToExt mgr)
          fun activeVars (vi, acc) =
            if vi = nVars then acc
            else
              let val c = Array.sub (countByVar, vi)
              in
                if c > 0 then activeVars (vi + 1, (vi, c, Array.sub (v2e, vi)) :: acc)
                else activeVars (vi + 1, acc)
              end
          val varsToSift =
            List.map #1
              (ListSort.sort
                 (fn ((_, c1, e1), (_, c2, e2)) =>
                    case Int.compare (c2, c1) of
                      EQUAL => Int.compare (e1, e2)
                    | ord => ord)
                 (activeVars (0, [])))

          (* Swap adjacent levels k and k + 1 in place, returning false without
             mutating state if maxNodes would be exceeded by the worst-case
             allocation of this swap. *)
          fun swapLevels k : bool =
            let
              val l2v = !(#levelToVar mgr)
              val v2l = !(#varToLevel mgr)
              val x = Array.sub (l2v, k)
              val y = Array.sub (l2v, k + 1)
              val vts = !(#varTables mgr)
              val vtX = Array.sub (vts, x)
              val vtY = Array.sub (vts, y)
              fun isVarY u = u >= 2 andalso Array.sub (!(#nodeVar mgr), u) = y
              val canDo =
                case #maxNodes mgr of
                  NONE => true
                | SOME lim =>
                    if !(#count vtX) = 0 then true
                    else
                      let
                        val bs = !(#buckets vtX)
                        val cap = Array.length bs
                        val nLow = !(#nodeLow mgr)
                        val nHigh = !(#nodeHigh mgr)
                        val nNext = !(#nodeNext mgr)
                        fun countChain (id, acc) =
                          if id = ~1 then acc
                          else
                            let
                              val acc' =
                                if isVarY (Array.sub (nLow, id)) orelse isVarY (Array.sub (nHigh, id))
                                then acc + 1
                                else acc
                            in
                              countChain (Array.sub (nNext, id), acc')
                            end
                        fun countBuckets (i, acc) =
                          if i = cap then acc
                          else countBuckets (i + 1, countChain (Array.sub (bs, i), acc))
                        val moveYCount = countBuckets (0, 0)
                      in
                        !(#liveNodes mgr) + 2 * moveYCount <= lim
                      end
            in
              if not canDo then false
              else
                let
                  val () = Array.update (l2v, k, y)
                  val () = Array.update (l2v, k + 1, x)
                  val () = Array.update (v2l, y, k)
                  val () = Array.update (v2l, x, k + 1)
                in
                  if !(#count vtX) = 0 then true
                  else
                    let
                      val xNodes = vtDrain (mgr, vtX)

                      fun partition ([], stayX, moveY) = (stayX, moveY)
                        | partition (u :: rest, stayX, moveY) =
                            let
                              val lo = Array.sub (!(#nodeLow mgr), u)
                              val hi = Array.sub (!(#nodeHigh mgr), u)
                            in
                              if isVarY lo orelse isVarY hi then partition (rest, stayX, u :: moveY)
                              else partition (rest, u :: stayX, moveY)
                            end
                      val (stayX, moveY) = partition (xNodes, [], [])

                      val () = List.app (fn u => vtInsert (mgr, vtX, u)) stayX

                      fun findOrCreateX (lo, hi) =
                        if lo = hi then lo
                        else
                          let val found = vtLookup (mgr, vtX, lo, hi)
                          in
                            if found >= 2 then found
                            else
                              let val id = allocNode (mgr, x, lo, hi)
                              in
                                vtInsert (mgr, vtX, id);
                                ensureRefCap id;
                                Array.update (!allRef, id, 0);
                                Array.update (!rootRef, id, 0);
                                id
                              end
                          end

                      fun processMoveY u =
                        let
                          val oldLo = Array.sub (!(#nodeLow mgr), u)
                          val oldHi = Array.sub (!(#nodeHigh mgr), u)
                          val (f00, f01) =
                            if isVarY oldLo then
                              (Array.sub (!(#nodeLow mgr), oldLo), Array.sub (!(#nodeHigh mgr), oldLo))
                            else (oldLo, oldLo)
                          val (f10, f11) =
                            if isVarY oldHi then
                              (Array.sub (!(#nodeLow mgr), oldHi), Array.sub (!(#nodeHigh mgr), oldHi))
                            else (oldHi, oldHi)
                          val newLo = findOrCreateX (f00, f10)
                          val newHi = findOrCreateX (f01, f11)
                          val reachable = Array.sub (!rootRef, u) > 0
                        in
                          incAllRef newLo;
                          incAllRef newHi;
                          if reachable then (incRootRef newLo; incRootRef newHi) else ();
                          Array.update (!(#nodeVar mgr), u, y);
                          Array.update (!(#nodeLow mgr), u, newLo);
                          Array.update (!(#nodeHigh mgr), u, newHi);
                          Array.update (!(#nodeNeg mgr), u, ~1);
                          vtInsert (mgr, vtY, u);
                          if reachable then (decRootRef oldLo; decRootRef oldHi) else ();
                          decAllRef oldLo;
                          decAllRef oldHi
                        end
                    in
                      List.app processMoveY moveY;
                      true
                    end
                end
            end

          fun siftVar vi =
            let
              val startLvl = Array.sub (!(#varToLevel mgr), vi)
              val curLvl = ref startLvl
              val bestLvl = ref startLvl
              val bestSize = ref (!liveSize)
              val maxLive = !liveSize + (!liveSize div 2) + 64
              val maxTotal = !totalSize + (!totalSize div 5) + 128

              fun withinBudget () =
                !liveSize <= maxLive andalso !totalSize <= maxTotal

              fun recordBest () =
                if !liveSize < !bestSize then
                  (bestSize := !liveSize;
                   bestLvl := !curLvl)
                else ()

              fun moveUp checkLimit =
                if !curLvl > 0
                   andalso (not checkLimit orelse !curLvl > startLvl orelse withinBudget ())
                   andalso swapLevels (!curLvl - 1) then
                  (curLvl := !curLvl - 1;
                   recordBest ();
                   moveUp checkLimit)
                else ()

              fun moveDown checkLimit =
                if !curLvl < nVars - 1
                   andalso (not checkLimit orelse !curLvl < startLvl orelse withinBudget ())
                   andalso swapLevels (!curLvl) then
                  (curLvl := !curLvl + 1;
                   recordBest ();
                   moveDown checkLimit)
                else ()

              fun moveTo target =
                if !curLvl > target then
                  if swapLevels (!curLvl - 1) then
                    (curLvl := !curLvl - 1;
                     moveTo target)
                  else ()
                else if !curLvl < target then
                  if swapLevels (!curLvl) then
                    (curLvl := !curLvl + 1;
                     moveTo target)
                  else ()
                else ()
            in
              if startLvl < nVars div 2 then
                (moveUp true;
                 moveDown true;
                 moveTo (!bestLvl))
              else
                (moveDown true;
                 moveUp true;
                 moveTo (!bestLvl))
            end

          val () = List.app siftVar varsToSift

          (* Clear operation caches and negation cache after reordering *)
          val l2vFinal = !(#levelToVar mgr)
          fun isExtSorted lvl =
            if lvl + 1 >= nVars then true
            else
              Array.sub (v2e, Array.sub (l2vFinal, lvl)) < Array.sub (v2e, Array.sub (l2vFinal, lvl + 1))
              andalso isExtSorted (lvl + 1)
          val () = #reordered mgr := not (isExtSorted 0)
          val () = iteCacheClear (#iteCache mgr)
          val nNeg = !(#nodeNeg mgr)
          val limit = !(#nextId mgr)
          fun clearNeg i =
            if i = limit then ()
            else (Array.update (nNeg, i, ~1); clearNeg (i + 1))
        in
          clearNeg 2
        end
    end
end
