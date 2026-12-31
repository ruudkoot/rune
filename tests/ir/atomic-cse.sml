(* dump: --allow-prim --passes=shake,simplify,cse --dump-after=simplify *)
(* Atomic operations under Simplify and its CSE (docs/ir.md, What fibers
   share). In reads, both reads of c are made, and a third whose value
   nothing uses. In plain, !r is read again after an atomic read of another
   cell -- the second !r, with nothing between, is the first's -- and again
   after a swap that may have failed. The summary of get2 holds what it does
   (Effects): in calls its two calls stay two, and so does a third that
   nothing uses, while !r before them is read again after. In tickets, two
   reads for a ticket are two, and the value of one ticket, taken twice, is
   taken once. *)
val get = _prim "atomic_get" : int ref -> int
val swap = _prim "atomic_swap" : int ref * int _prim "ticket" * int -> bool
fun reads (c : int ref) = let val a = get c val _ = get c in a + get c end
fun plain (r : int ref, c : int ref, k : int _prim "ticket") =
  let
    val a = !r + !r
    val b = get c
    val d = !r
    val e = swap (c, k, 1)
  in
    (a, b, d, e, !r)
  end
fun get2 (c : int ref, n : int) = if n = 0 then get c else get c + n
fun calls (r : int ref, c : int ref) =
  let
    val a = !r
    val b = get2 (c, a) + get2 (c, a)
    val _ = get2 (c, 0)
  in
    a + b + !r
  end
fun tickets (c : int ref) =
  let
    val k = (_prim "atomic_ticket" : int ref -> int _prim "ticket") c
    val l = (_prim "atomic_ticket" : int ref -> int _prim "ticket") c
    val value = _prim "ticket_value" : int _prim "ticket" -> int
  in
    (k, l, value k + value k)
  end
val r = ref 1
val (k, _, _) = tickets r
val s = (reads r, plain (r, ref 2, k), calls (r, r))
