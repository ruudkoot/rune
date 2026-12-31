(* dump: --allow-prim --passes=shake --dump-after=shake *)
(* Tree shaking keeps an atomic operation whose value nothing uses, a read
   too (docs/ir.md, What fibers share): of the bindings that nothing reads,
   the plain read and the value of a ticket go, and the read, the ticket,
   the exchange and the failed swap of the cell c stay, in their order. *)
val c = ref 1
val plain = !c
val read = (_prim "atomic_get" : int ref -> int) c
val ticket = (_prim "atomic_ticket" : int ref -> int _prim "ticket") c
val value = (_prim "ticket_value" : int _prim "ticket" -> int) ticket
val old = (_prim "atomic_exchange" : int ref * int -> int) (c, 2)
val done = (_prim "atomic_swap" : int ref * int _prim "ticket" * int -> bool) (c, ticket, 3)
