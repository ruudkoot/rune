(* Mutable O(1) bounded Least-Recently-Used cache with entry and weight budgets.

   Implements: LRU_CACHE *)
functor LruCacheFn (Key : HASH_KEY) :> LRU_CACHE where type key = Key.hash_key =
struct
  structure Table = HashTableFn (Key)

  type key = Key.hash_key

  datatype 'a node = Node of {
    key : key,
    value : 'a,
    weight : int,
    prev : 'a node option ref,
    next : 'a node option ref
  }

  type 'a cache = {
    maxEntries : int,
    maxWeight : int option,
    totalW : int ref,
    table : 'a node Table.table,
    head : 'a node option ref,
    tail : 'a node option ref
  }

  fun new {maxEntries, maxWeight} =
    let
      val () =
        if maxEntries <= 0 then raise Domain
        else
          case maxWeight of
            SOME w => if w <= 0 then raise Domain else ()
          | NONE => ()
      val hint = Int.min (maxEntries, 64)
    in
      {maxEntries = maxEntries,
       maxWeight = maxWeight,
       totalW = ref 0,
       table = Table.new hint,
       head = ref NONE,
       tail = ref NONE}
    end

  fun size ({table, ...} : 'a cache) = Table.size table

  fun isEmpty ({table, ...} : 'a cache) = Table.isEmpty table

  fun totalWeight ({totalW, ...} : 'a cache) = !totalW

  fun linkHead ({head, tail, ...} : 'a cache, node as Node r) =
    let
      val oldHead = !head
    in
      #prev r := NONE;
      #next r := oldHead;
      (case oldHead of
         SOME (Node hr) => #prev hr := SOME node
       | NONE => tail := SOME node);
      head := SOME node
    end

  fun unlink ({head, tail, ...} : 'a cache, Node r) =
    let
      val p = !(#prev r)
      val n = !(#next r)
    in
      (case p of
         SOME (Node pr) => #next pr := n
       | NONE => head := n);
      (case n of
         SOME (Node nr) => #prev nr := p
       | NONE => tail := p);
      #prev r := NONE;
      #next r := NONE
    end

  fun promote (c, node as Node r) =
    case !(#prev r) of
      NONE => ()
    | SOME _ => (unlink (c, node); linkHead (c, node))

  fun find (c as {table, ...} : 'a cache, k) =
    case Table.find (table, k) of
      NONE => NONE
    | SOME (node as Node r) => (promote (c, node); SOME (#value r))

  fun peek ({table, ...} : 'a cache, k) =
    case Table.find (table, k) of
      NONE => NONE
    | SOME (Node r) => SOME (#value r)

  fun remove (c as {table, totalW, ...} : 'a cache, k) =
    case Table.remove (table, k) of
      NONE => NONE
    | SOME (node as Node r) =>
        (unlink (c, node);
         totalW := !totalW - #weight r;
         SOME (#value r))

  fun clear ({table, totalW, head, tail, ...} : 'a cache) =
    (Table.clear table;
     totalW := 0;
     head := NONE;
     tail := NONE)

  fun evictLru (c as {table, totalW, tail, ...} : 'a cache) =
    case !tail of
      NONE => false
    | SOME (node as Node r) =>
        (unlink (c, node);
         ignore (Table.remove (table, #key r));
         totalW := !totalW - #weight r;
         true)

  fun insertWeighted (c as {maxEntries, maxWeight, totalW, table, ...} : 'a cache, k, v, weight) =
    if weight < 0 then
      raise Domain
    else
      let
        val _ = remove (c, k)
        val overSingle =
          case maxWeight of
            SOME mw => weight > mw
          | NONE => false
      in
        if overSingle then
          ()
        else
          let
            fun needEvict () =
              Table.size table >= maxEntries
              orelse (case maxWeight of
                        SOME mw => !totalW > mw - weight
                      | NONE => false)
            fun evictLoop () =
              if needEvict () andalso evictLru c then evictLoop () else ()
            val () = evictLoop ()
            (* before the entry is made, so that an Overflow leaves none *)
            val total = !totalW + weight
            val node = Node {
              key = k,
              value = v,
              weight = weight,
              prev = ref NONE,
              next = ref NONE
            }
          in
            linkHead (c, node);
            Table.insert (table, k, node);
            totalW := total
          end
      end

  fun insert (c, k, v) = insertWeighted (c, k, v, 1)
end
