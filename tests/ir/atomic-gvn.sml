(* dump: --allow-prim --passes=shake,gvn --dump-after=gvn *)
(* The value numbering on Low makes no atomic operation the value of
   another (docs/ir.md, What fibers share): f reads the cell for each get
   and for each ticket, and the array's element for each, though all of them
   have the same operands. What is no operation on a cell is shared across
   them: the value of the ticket k is taken once, and the index i * i is
   worked out once. *)
val get = _prim "atomic_get" : int ref -> int
val sub = _prim "atomic_array_get" : int array * int -> int
val ticket = _prim "atomic_ticket" : int ref -> int _prim "ticket"
val value = _prim "ticket_value" : int _prim "ticket" -> int
fun f (c : int ref, a : int array, i : int) =
  let
    val x = get c + get c
    val y = sub (a, i * i) + sub (a, i * i)
    val k = ticket c
    val l = ticket c
  in
    (x, y, value k + value k, value l)
  end
val r = f (ref 1, (_prim "array_new" : int * int -> int array) (3, 4), 1)
