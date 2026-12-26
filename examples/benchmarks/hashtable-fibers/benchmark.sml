(* The table of shared/concurrent-hashtable.sml, a fiber for each worker and no
   lock: a bucket is an atomic cell, and a pair is added by a compare-and-set
   of the list that was read there. A worker lets the others run after every
   GRAIN operations, and now and then between its read of a bucket and its
   store, which then fails where another has added, and is tried again. *)
structure Benchmark =
struct
  val name = "hashtable-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val grain = Int.max (1, grain)
      val table : (int * int) list Atomic.Array.array = Atomic.Array.array (Hashtable.buckets, [])
      val failed = Atomic.new 0
      fun add (at, key, value, between) =
        let
          val k = Atomic.Array.ticket (table, at)
          val pairs = Atomic.value k
        in
          if isSome (Hashtable.find (pairs, key)) then 0
          else
            (if between then Fiber.yield () else ();
             if Atomic.Array.compareAndSet (table, at, k, (key, value) :: pairs) then 1
             else (ignore (Atomic.fetchAdd (failed, 1)); add (at, key, value, false)))
        end
      fun worker w =
        let
          fun go (i, added, found) =
            if i = size div fibers then (added, found)
            else
              (if i mod grain = 0 then Fiber.yield () else ();
               case Hashtable.operation (fibers, w, i) of
                 Hashtable.Add (key, value) =>
                   go (i + 1, added + add (Hashtable.index key, key, value, i mod (3 * grain + 1) = 0), found)
               | Hashtable.Find key =>
                   go (i + 1, added,
                       case Hashtable.find (Atomic.Array.get (table, Hashtable.index key), key) of
                         SOME v => (found + v) mod Concurrent.modulus
                       | NONE => found))
        in go (0, 0, 0) end
      val each = Fibers.each (fibers, worker)
      val entries = List.tabulate (Hashtable.buckets, fn at => List.length (Atomic.Array.get (table, at)))
    in
      Fibers.tell ("failed swaps", Atomic.get failed);
      Fibers.tell ("what the lookups found", List.foldl (fn ((_, a), b) => (a + b) mod Concurrent.modulus) 0 each);
      Hashtable.result (fibers, List.foldl (fn ((a, _), b) => a + b) 0 each, List.foldl op+ 0 entries)
    end
end
