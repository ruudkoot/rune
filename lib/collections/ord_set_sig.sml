(* Persistent AVL ordered sets with deterministic ascending order and O(1) cardinality.

   Area: Data structures, binary, and I/O *)
signature ORD_SET =
sig
  (* The element type stored in the set. *)
  type item

  (* An immutable finite set of `item` values. *)
  type set

  (* The empty set.

     Example: `StringSet.isEmpty StringSet.empty` *)
  val empty : set

  (* `isEmpty s` is `true` iff `s` has no elements. *)
  val isEmpty : set -> bool

  (* `singleton x` is the one-element set `{x}`. *)
  val singleton : item -> set

  (* `add (s, x)` returns `s` with `x` inserted.

     Example: `StringSet.member (StringSet.add (StringSet.empty, "x"), "x")` *)
  val add : set * item -> set

  (* `member (s, x)` is `true` iff `x` belongs to `s`. *)
  val member : set * item -> bool

  (* `remove (s, x)` removes `x` from `s` (unchanged if absent). *)
  val remove : set * item -> set

  (* `minView s` removes and returns the least element and remaining set, or `NONE`. *)
  val minView : set -> (item * set) option

  (* `maxView s` removes and returns the greatest element and remaining set, or `NONE`. *)
  val maxView : set -> (item * set) option

  (* `first s` returns the least element of `s`, or `NONE` if empty. *)
  val first : set -> item option

  (* `last s` returns the greatest element of `s`, or `NONE` if empty. *)
  val last : set -> item option

  (* `size s` returns the cardinality of `s` in O(1) time. *)
  val size : set -> int

  (* `union (s1, s2)` returns the set union of `s1` and `s2`. *)
  val union : set * set -> set

  (* `intersection (s1, s2)` returns the set intersection of `s1` and `s2`. *)
  val intersection : set * set -> set

  (* `difference (s1, s2)` returns elements of `s1` absent from `s2`. *)
  val difference : set * set -> set

  (* `isSubset (s1, s2)` is `true` iff every element of `s1` belongs to `s2`. *)
  val isSubset : set * set -> bool

  (* `foldl f init s` folds `f` over elements in ascending order. *)
  val foldl : (item * 'a -> 'a) -> 'a -> set -> 'a

  (* `foldr f init s` folds `f` over elements in descending order. *)
  val foldr : (item * 'a -> 'a) -> 'a -> set -> 'a

  (* `app f s` applies `f` to every element in ascending order. *)
  val app : (item -> unit) -> set -> unit

  (* `filter p s` retains elements of `s` satisfying `p`. *)
  val filter : (item -> bool) -> set -> set

  (* `toList s` returns all elements of `s` in ascending order. *)
  val toList : set -> item list

  (* `fromList xs` builds a set containing all elements of `xs`. *)
  val fromList : item list -> set

  (* `equal (s1, s2)` is `true` iff `s1` and `s2` contain the same elements. *)
  val equal : set * set -> bool

  (* `compare (s1, s2)` compares `s1` and `s2` lexicographically in ascending element order. *)
  val compare : set * set -> order

  (* `disjoint (s1, s2)` is `true` iff `s1` and `s2` have no elements in common. *)
  val disjoint : set * set -> bool

  (* `exists p s` is `true` iff `p x` holds for at least one element `x` in `s`. *)
  val exists : (item -> bool) -> set -> bool

  (* `all p s` is `true` iff `p x` holds for every element `x` in `s`. *)
  val all : (item -> bool) -> set -> bool
end
