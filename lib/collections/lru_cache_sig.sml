(* Mutable O(1) bounded Least-Recently-Used cache with entry and weight budgets (`lib/collections`).

   Replaces O(n) list-scan caches in `lib/font/font_raster.sml` and
   `lib/calendar/time_zone.sml`.

   Area: Data structures, binary, and I/O *)
signature LRU_CACHE =
sig
  (* The cache key type. *)
  type key

  (* A mutable O(1) LRU cache mapping `key` to `'a`. *)
  type 'a cache

  (* `new {maxEntries, maxWeight}` creates an LRU cache capped at `maxEntries` entries and optional `maxWeight` total weight.

     Raises: `Domain` if `maxEntries <= 0` or `maxWeight = SOME w` with `w <= 0`. *)
  val new : {maxEntries : int, maxWeight : int option} -> 'a cache

  (* `size c` returns the number of cached entries in `c`. *)
  val size : 'a cache -> int

  (* `isEmpty c` is `true` iff `c` contains no cached entries. *)
  val isEmpty : 'a cache -> bool

  (* `totalWeight c` returns the summed weight of cached entries in `c`. *)
  val totalWeight : 'a cache -> int

  (* `find (c, k)` looks up `k`, promoting it to most-recently-used on hit. *)
  val find : 'a cache * key -> 'a option

  (* `peek (c, k)` looks up `k` without updating recency order. *)
  val peek : 'a cache * key -> 'a option

  (* `insert (c, k, v)` inserts `(k, v)` with weight `1`, evicting least-recently-used entries as needed. *)
  val insert : 'a cache * key * 'a -> unit

  (* `insertWeighted (c, k, v, weight)` inserts `(k, v)` with non-negative `weight`, evicting until budgets hold.

     If `weight` exceeds `maxWeight`, any prior entry for `k` is removed and `(k, v)` is not cached
     without evicting other entries.

     Raises: `Domain` if `weight < 0`, and `Overflow` if the total weight would pass `Int.maxInt`:
     `c` then has no entry for `k`. *)
  val insertWeighted : 'a cache * key * 'a * int -> unit

  (* `remove (c, k)` removes `k` from `c` and returns its prior value, or `NONE`. *)
  val remove : 'a cache * key -> 'a option

  (* `clear c` removes all entries from `c`. *)
  val clear : 'a cache -> unit
end
