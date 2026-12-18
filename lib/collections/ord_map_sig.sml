(* Persistent AVL ordered maps with deterministic ascending key order and O(1) size.

   Area: Data structures, binary, and I/O *)
signature ORD_MAP =
sig
  (* The map's key type. *)
  type key

  (* An immutable finite map from `key` to `'a`. *)
  type 'a map

  (* Raised by `lookup` when a key is absent. *)
  exception NotFound

  (* The empty map.

     Example: `StringMap.isEmpty StringMap.empty` *)
  val empty : 'a map

  (* `isEmpty m` is `true` iff `m` holds no bindings. *)
  val isEmpty : 'a map -> bool

  (* `singleton (k, v)` is the one-entry map binding `k` to `v`.

     Example: `StringMap.size (StringMap.singleton ("a", 1)) = 1` *)
  val singleton : key * 'a -> 'a map

  (* `insert (m, k, v)` binds `k` to `v` in `m`, replacing any prior binding.

     Example: `StringMap.find (StringMap.insert (StringMap.empty, "a", 2), "a") = SOME 2` *)
  val insert : 'a map * key * 'a -> 'a map

  (* `insertWith f (m, k, v)` binds `k` to `v` if absent, or `f (old, v)` if already bound. *)
  val insertWith : ('a * 'a -> 'a) -> 'a map * key * 'a -> 'a map

  (* `insertIfAbsent (m, k, v)` inserts `(k, v)` only when `k` is not yet in `m`. *)
  val insertIfAbsent : 'a map * key * 'a -> 'a map

  (* `find (m, k)` returns `SOME v` if `k` is bound to `v` in `m`, or `NONE`. *)
  val find : 'a map * key -> 'a option

  (* `lookup (m, k)` returns the value bound to `k` in `m`.

     Raises: `NotFound` if `k` is absent. *)
  val lookup : 'a map * key -> 'a

  (* `member (m, k)` is `true` iff `k` is bound in `m`. *)
  val member : 'a map * key -> bool

  (* `remove (m, k)` deletes `k` from `m` (returning `m` unchanged if absent). *)
  val remove : 'a map * key -> 'a map

  (* `minView m` removes and returns the least key-value binding and remaining map, or `NONE`. *)
  val minView : 'a map -> ((key * 'a) * 'a map) option

  (* `maxView m` removes and returns the greatest key-value binding and remaining map, or `NONE`. *)
  val maxView : 'a map -> ((key * 'a) * 'a map) option

  (* `firsti m` returns the least key-value binding of `m`, or `NONE` if empty. *)
  val firsti : 'a map -> (key * 'a) option

  (* `lasti m` returns the greatest key-value binding of `m`, or `NONE` if empty. *)
  val lasti : 'a map -> (key * 'a) option

  (* `firstNot p m` finds the least key where monotonic predicate `p` is `false` in O(log n). *)
  val firstNot : (key -> bool) -> 'a map -> key option

  (* `lastWhere p m` finds the greatest key where monotonic predicate `p` is `true` in O(log n). *)
  val lastWhere : (key -> bool) -> 'a map -> key option

  (* `size m` returns the number of bindings in `m` in O(1) time. *)
  val size : 'a map -> int

  (* `values m` returns all bound values in ascending key order. *)
  val values : 'a map -> 'a list

  (* `toList m` returns all `(key, value)` bindings in ascending key order. *)
  val toList : 'a map -> (key * 'a) list

  (* `keys m` returns all keys in ascending order. *)
  val keys : 'a map -> key list

  (* `foldl f init m` folds `f` over values from least to greatest key. *)
  val foldl : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldli f init m` folds `f` over `(key, value)` pairs in ascending key order. *)
  val foldli : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldr f init m` folds `f` over values from greatest to least key. *)
  val foldr : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldri f init m` folds `f` over `(key, value)` pairs in descending key order. *)
  val foldri : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldRange f init (lo, hi) m` folds ascending over keys satisfying `lo <= k < hi`. *)
  val foldRange : (key * 'a * 'b -> 'b) -> 'b -> key * key -> 'a map -> 'b

  (* `app f m` applies `f` to every value in ascending key order. *)
  val app : ('a -> unit) -> 'a map -> unit

  (* `appi f m` applies `f` to every `(key, value)` pair in ascending key order. *)
  val appi : (key * 'a -> unit) -> 'a map -> unit

  (* `map f m` replaces each bound value `v` with `f v`. *)
  val map : ('a -> 'b) -> 'a map -> 'b map

  (* `mapi f m` replaces each bound value `v` at `k` with `f (k, v)`. *)
  val mapi : (key * 'a -> 'b) -> 'a map -> 'b map

  (* `mapKeep changes f m` maps `f` over `m`, reusing untouched subtrees when `changes ()` is unchanged. *)
  val mapKeep : (unit -> word) -> ('a -> 'a) -> 'a map -> 'a map

  (* `filter p m` retains bindings whose values satisfy `p`. *)
  val filter : ('a -> bool) -> 'a map -> 'a map

  (* `filteri p m` retains bindings whose `(key, value)` pairs satisfy `p`. *)
  val filteri : (key * 'a -> bool) -> 'a map -> 'a map

  (* `unionWith f (m1, m2)` merges `m1` and `m2`, combining colliding values with `f (v1, v2)`. *)
  val unionWith : ('a * 'a -> 'a) -> 'a map * 'a map -> 'a map

  (* `interWith f (m1, m2)` intersects keys of `m1` and `m2`, combining values with `f (v1, v2)`. *)
  val interWith : ('a * 'b -> 'c) -> 'a map * 'b map -> 'c map

  (* `diff (m1, m2)` removes from `m1` every key present in `m2`. *)
  val diff : 'a map * 'b map -> 'a map

  (* `fromList kvs` builds a map from `kvs` with later duplicate keys overriding earlier ones. *)
  val fromList : (key * 'a) list -> 'a map

  (* `equal eqV (m1, m2)` is `true` iff `m1` and `m2` have the same keys and `eqV` holds on every pair of bound values. *)
  val equal : ('a * 'a -> bool) -> 'a map * 'a map -> bool

  (* `collate cmpV (m1, m2)` compares `m1` and `m2` lexicographically in ascending key order using `cmpV` on values. *)
  val collate : ('a * 'a -> order) -> 'a map * 'a map -> order

  (* `exists p m` is `true` iff `p v` holds for at least one bound value `v` in `m`. *)
  val exists : ('a -> bool) -> 'a map -> bool

  (* `all p m` is `true` iff `p v` holds for every bound value `v` in `m`. *)
  val all : ('a -> bool) -> 'a map -> bool
end
