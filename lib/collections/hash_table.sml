(* Mutable resizing separate-chaining hash tables omitting bucket-order iteration.

   Implements: HASH_TABLE *)
functor HashTableFn (Key : HASH_KEY) :> HASH_TABLE where type key = Key.hash_key =
struct
  type key = Key.hash_key

  datatype 'a bucket = Nil | Cons of Word32.word * key * 'a * 'a bucket

  type 'a table = {buckets : 'a bucket array ref, count : int ref}

  exception NotFound

  val minCap : int = 16

  val maxCap : int =
    let
      val limit = Int.min (Array.maxLen, 1073741823)
      fun go p = if p <= limit div 2 then go (p * 2) else p
    in
      go minCap
    end

  fun capForHint (hint : int) : int =
    if hint <= 0 then
      minCap
    else
      let
        fun go cap =
          if cap >= maxCap orelse cap - cap div 4 >= hint then cap
          else go (cap * 2)
      in
        go minCap
      end

  fun bucketIndex (h : Word32.word, cap : int) : int =
    let
      val mixed = Word32.xorb (h, Word32.>> (h, 0w16))
      val mask = Word32.fromInt (cap - 1)
    in
      Word32.toInt (Word32.andb (mixed, mask))
    end

  fun create hint =
    {buckets = ref (Array.array (capForHint hint, Nil)), count = ref 0}

  fun size ({count, ...} : 'a table) = !count

  fun isEmpty ({count, ...} : 'a table) = !count = 0

  fun findInBucket (h, k, bucket) =
    case bucket of
      Nil => NONE
    | Cons (h', k', v', rest) =>
        if h = h' andalso Key.same (k, k') then SOME v'
        else findInBucket (h, k, rest)

  fun find ({buckets, ...} : 'a table, k) =
    let
      val arr = !buckets
      val h = Key.hash k
      val idx = bucketIndex (h, Array.length arr)
    in
      findInBucket (h, k, Array.sub (arr, idx))
    end

  fun lookup (t, k) =
    case find (t, k) of
      SOME v => v
    | NONE => raise NotFound

  fun member (t, k) =
    case find (t, k) of
      SOME _ => true
    | NONE => false

  fun grow ({buckets, ...} : 'a table) =
    let
      val oldArr = !buckets
      val oldCap = Array.length oldArr
    in
      if oldCap >= maxCap then
        ()
      else
        let
          val newCap = oldCap * 2
          val newArr = Array.array (newCap, Nil)
          fun rehashBucket Nil = ()
            | rehashBucket (Cons (h, k, v, rest)) =
                let
                  val idx = bucketIndex (h, newCap)
                in
                  Array.update (newArr, idx, Cons (h, k, v, Array.sub (newArr, idx)));
                  rehashBucket rest
                end
          fun loop i =
            if i >= oldCap then ()
            else (rehashBucket (Array.sub (oldArr, i)); loop (i + 1))
        in
          loop 0;
          buckets := newArr
        end
    end

  fun rebuildBucket ([], tail) = tail
    | rebuildBucket ((rh, rk, rv) :: rs, tail) = rebuildBucket (rs, Cons (rh, rk, rv, tail))

  fun replaceInBucket (h, k, v, bucket) =
    let
      fun go (Nil, _) = (false, bucket)
        | go (Cons (h', k', v', rest), acc) =
            if h = h' andalso Key.same (k, k') then
              (true, rebuildBucket (acc, Cons (h, k, v, rest)))
            else
              go (rest, (h', k', v') :: acc)
    in
      go (bucket, [])
    end

  fun insert (t as {buckets, count} : 'a table, k, v) =
    let
      val arr = !buckets
      val cap = Array.length arr
      val h = Key.hash k
      val idx = bucketIndex (h, cap)
      val b = Array.sub (arr, idx)
      val (replaced, b') = replaceInBucket (h, k, v, b)
    in
      if replaced then
        Array.update (arr, idx, b')
      else
        let
          val n = !count + 1
        in
          Array.update (arr, idx, Cons (h, k, v, b));
          count := n;
          if n > cap - cap div 4 then grow t else ()
        end
    end

  fun update (t as {buckets, count} : 'a table, k, f) =
    let
      val arr = !buckets
      val cap = Array.length arr
      val h = Key.hash k
      val idx = bucketIndex (h, cap)
      val b = Array.sub (arr, idx)
      val oldOpt = findInBucket (h, k, b)
      val v = f oldOpt
    in
      if !buckets = arr then
        let
          val cur = Array.sub (arr, idx)
          val (replaced, b') = replaceInBucket (h, k, v, cur)
        in
          if replaced then
            Array.update (arr, idx, b')
          else
            let
              val n = !count + 1
            in
              Array.update (arr, idx, Cons (h, k, v, cur));
              count := n;
              if n > cap - cap div 4 then grow t else ()
            end
        end
      else
        insert (t, k, v)
    end

  fun remove ({buckets, count} : 'a table, k) =
    let
      val arr = !buckets
      val h = Key.hash k
      val idx = bucketIndex (h, Array.length arr)
      fun go (Nil, _) = NONE
        | go (Cons (h', k', v', rest), acc) =
            if h = h' andalso Key.same (k, k') then
              (Array.update (arr, idx, rebuildBucket (acc, rest));
               count := !count - 1;
               SOME v')
            else
              go (rest, (h', k', v') :: acc)
    in
      go (Array.sub (arr, idx), [])
    end

  fun clear ({buckets, count} : 'a table) =
    let
      val arr = !buckets
      val cap = Array.length arr
    in
      if cap > 256 then
        buckets := Array.array (minCap, Nil)
      else
        let
          fun loop i =
            if i >= cap then ()
            else (Array.update (arr, i, Nil); loop (i + 1))
        in
          loop 0
        end;
      count := 0
    end

  fun copy ({buckets, count} : 'a table) =
    let
      val arr = !buckets
      val cap = Array.length arr
      val cloned = Array.tabulate (cap, fn i => Array.sub (arr, i))
    in
      {buckets = ref cloned, count = ref (!count)}
    end
end

(* Mutable resizing hash tables keyed by `string`.

   Implements: HASH_TABLE where type key = string *)
structure StringTable :> HASH_TABLE where type key = string =
  HashTableFn (struct type hash_key = string val hash = Hash.string fun same (a, b) = a = b end)

(* Mutable resizing hash tables keyed by `int`.

   Implements: HASH_TABLE where type key = int *)
structure IntTable :> HASH_TABLE where type key = int =
  HashTableFn (struct type hash_key = int val hash = Hash.int fun same (a, b) = a = b end)
