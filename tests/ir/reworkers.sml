(* dump: --passes=workers,simplify,reworkers --dump-after=reworkers *)
(* Workers again, with the tuple a loop carries flattened
   (ir-and-optimization M8, D16 B: flat). `step` takes its pair apart and
   makes the next; `loop` passes the pair it is given whole to `step`, and
   returns it whole when it stops. The first run of workers flattens
   `step`'s parameter, not `loop`'s, which goes whole to `step`; reworkers
   flattens it too, since it goes whole only to a place whose worker takes
   it apart: `loop`'s worker carries the two ints, calls `step`'s worker
   with them, takes the pair it returns apart for the next round, and
   makes the pair once, where it returns. `scale` passes its pair to
   itself unchanged: the first run leaves it whole, reworkers carries its
   two fields round the loop. *)
fun step (a : int, b : int) = (b, a + b)
fun loop (n : int, p : int * int) = if n = 0 then p else loop (n - 1, step p)
fun scale (n : int, acc : int, q : int * int) = if n = 0 then acc + #1 q * #2 q else scale (n - 1, acc + #1 q, q)
val r = loop (10, (0, 1))
val s = scale (3, 0, (2, 5))
