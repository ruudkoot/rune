(* Persistent amortized O(1) two-list FIFO queues.

   Implements: QUEUE *)
structure Queue :> QUEUE =
struct
  (* Invariant: front = [] implies rearRev = [] and len = 0. *)
  datatype 'a t = Q of int * 'a list * 'a list

  val empty : 'a t = Q (0, [], [])

  fun isEmpty (Q (n, _, _)) = n = 0

  fun length (Q (n, _, _)) = n

  fun size (Q (n, _, _)) = n

  fun enqueue (Q (0, _, _), x) = Q (1, [x], [])
    | enqueue (Q (n, front, rearRev), x) = Q (n + 1, front, x :: rearRev)

  fun dequeue (Q (_, [], _)) = NONE
    | dequeue (Q (n, [x], rearRev)) = SOME (x, Q (n - 1, List.rev rearRev, []))
    | dequeue (Q (n, x :: xs, rearRev)) = SOME (x, Q (n - 1, xs, rearRev))

  fun peek (Q (_, [], _)) = NONE
    | peek (Q (_, x :: _, _)) = SOME x

  fun fromList xs = Q (List.length xs, xs, [])

  fun revAppend ([], acc) = acc
    | revAppend (x :: xs, acc) = revAppend (xs, x :: acc)

  fun toList (Q (_, front, [])) = front
    | toList (Q (_, front, rearRev)) = revAppend (List.rev front, List.rev rearRev)
end
