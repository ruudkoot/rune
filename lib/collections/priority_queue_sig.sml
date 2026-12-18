(* Mutable dynamically resizing binary min-heap priority queue (`lib/collections`).

   Replaces hand-rolled binary heaps in graph topological sort, `lib/net/loop.sml`,
   and `lib/sqlite/sqlite_exec.sml`.

   Area: Data structures, binary, and I/O *)
signature PRIORITY_QUEUE =
sig
  (* A mutable binary min-heap ordered by caller comparator `cmp`. *)
  type 'a t

  (* `new cmp` allocates an empty priority queue ordered by `cmp` (least element popped first).

     Example: `let val q = PriorityQueue.new Int.compare in PriorityQueue.push (q, 3); PriorityQueue.push (q, 1); PriorityQueue.pop q = SOME 1 end` *)
  val new : ('a * 'a -> order) -> 'a t

  (* `size q` returns the number of elements in `q`. *)
  val size : 'a t -> int

  (* `isEmpty q` is `true` iff `size q = 0`. *)
  val isEmpty : 'a t -> bool

  (* `peek q` returns `SOME minElem` without removing it, or `NONE` if empty. *)
  val peek : 'a t -> 'a option

  (* `push (q, x)` inserts `x` into `q` in O(log n) time. *)
  val push : 'a t * 'a -> unit

  (* `pop q` removes and returns the least element of `q` in O(log n) time, or `NONE`. *)
  val pop : 'a t -> 'a option

  (* `replaceTop (q, x)` replaces the minimum element with `x` and restores heap order in one sift.

     Returns the previous minimum, or inserts `x` and returns `NONE` if `q` was empty. *)
  val replaceTop : 'a t * 'a -> 'a option

  (* `clear q` removes all elements from `q`. *)
  val clear : 'a t -> unit

  (* `toSortedList q` drains `q` into ascending sorted order. *)
  val toSortedList : 'a t -> 'a list
end
