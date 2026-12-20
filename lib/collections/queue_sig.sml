(* Persistent amortized O(1) two-list FIFO queues.

   Area: Data structures, binary, and I/O *)
signature QUEUE =
sig
  (* An immutable FIFO queue of `'a` elements. *)
  type 'a t

  (* The empty queue.

     Example: `Queue.isEmpty Queue.empty` *)
  val empty : 'a t

  (* `isEmpty q` is `true` iff `q` contains no elements. *)
  val isEmpty : 'a t -> bool

  (* `enqueue (q, x)` returns `q` with `x` added at the back.

     Example: `case Queue.dequeue (Queue.enqueue (Queue.empty, 3)) of SOME (3, q) => Queue.isEmpty q | _ => false` *)
  val enqueue : 'a t * 'a -> 'a t

  (* `dequeue q` removes and returns `(front, rest)` or `NONE` if `q` is empty. *)
  val dequeue : 'a t -> ('a * 'a t) option

  (* `peek q` returns `SOME front` without removing it, or `NONE` if empty. *)
  val peek : 'a t -> 'a option

  (* `fromList xs` builds a queue whose front is the head of `xs`. *)
  val fromList : 'a list -> 'a t

  (* `toList q` returns all queued elements from front to back. *)
  val toList : 'a t -> 'a list

  (* `length q` returns the number of elements in `q`. *)
  val length : 'a t -> int

  (* `size q` returns the number of elements in `q`. *)
  val size : 'a t -> int
end
