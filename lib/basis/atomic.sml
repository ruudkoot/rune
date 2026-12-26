(* Cells whose every operation is one step, by the VM's primitives for them
   (docs/bytecode.md, Cells that fibers share): a cell is laid out as a
   `ref` and an array of them as an array, so that what the collector does
   with those it does with these, and what makes and measures those makes
   and measures these. The operations are primitives of their own, which the
   compiler keeps in their place (docs/ir.md, What fibers share). A ticket
   is the word a cell held.

   Implements: ATOMIC

   Status: extension *)
structure Atomic =
struct
  type 'a t = 'a ref
  type 'a ticket = 'a _prim "ticket"

  val new = _prim "ref_new" : 'a -> 'a ref
  val get = _prim "atomic_get" : 'a ref -> 'a
  val set = _prim "atomic_set" : 'a ref * 'a -> unit
  val exchange = _prim "atomic_exchange" : 'a ref * 'a -> 'a
  val ticket = _prim "atomic_ticket" : 'a ref -> 'a ticket
  val value = _prim "ticket_value" : 'a ticket -> 'a
  val compareAndSet = _prim "atomic_swap" : 'a ref * 'a ticket * 'a -> bool
  val fetchAdd = _prim "atomic_add" : int ref * int -> int

  structure Array =
  struct
    type 'a array = 'a array

    val array = _prim "array_new" : int * 'a -> 'a array
    val length = _prim "array_length" : 'a array -> int
    val get = _prim "atomic_array_get" : 'a array * int -> 'a
    val set = _prim "atomic_array_set" : 'a array * int * 'a -> unit
    val exchange = _prim "atomic_array_exchange" : 'a array * int * 'a -> 'a
    val ticket = _prim "atomic_array_ticket" : 'a array * int -> 'a ticket
    val compareAndSet = _prim "atomic_array_swap" : 'a array * int * 'a ticket * 'a -> bool
  end
end
