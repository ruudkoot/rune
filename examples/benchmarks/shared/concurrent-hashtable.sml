(* A hash table that FIBERS workers fill and read, SIZE operations in all: what
   does not depend on how they are run. The table is a vector of refs, each to
   an immutable list of pairs, so that a pair is added by one store. Of four
   operations of a worker one adds a key of its own, one adds a key that all
   want (the first to come wins), one looks up a key that the next worker added
   earlier, and one looks up a key that all want. *)
structure Hashtable =
struct
  datatype operation = Add of int * int | Find of int
  type table = (int * int) list ref vector

  val buckets = 1024
  fun table () : table = Vector.tabulate (buckets, fn _ => ref [])
  fun index key = Word32.toInt (Word32.andb (Word32.>> (Word32.fromInt key * 0w2654435761, 0w12), 0w1023))
  fun bucket (table : table, key) = Vector.sub (table, index key)
  fun find ([], _) = NONE
    | find ((k', v) :: r, k : int) = if k = k' then SOME (v : int) else find (r, k)

  val shared = 4096
  (* operation i of worker w *)
  fun operation (workers, w, i) =
    case i mod 4 of
      0 => Add (w * 1000000 + i, i)
    | 1 => Add (~(i mod shared) - 1, w)
    | 2 => let val j = i * 7919 mod (i + 1) in Find ((w + 1) mod workers * 1000000 + (j - j mod 4)) end
    | _ => Find (~((i - 2) mod shared) - 1)
  fun entries (table : table) = Vector.foldl (fn (b, n) => n + List.length (!b)) 0 table
  (* what the lookups found depends on the schedule: it goes to standard error *)
  fun result (workers, added, entries) =
    "hashtable: " ^ Int.toString workers ^ " fibers, added " ^ Int.toString added ^ " entries " ^ Int.toString entries
end
