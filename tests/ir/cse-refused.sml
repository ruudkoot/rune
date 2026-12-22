(* dump: --passes=shake,simplify,cse --dump-after=simplify *)
(* What Simplify's CSE (the part cse; ir-and-optimization M4, D10 B) does
   not share. In g: a read across a write -- !a after a := u is read
   again; a read across a call that may write -- !a after bump (), whose
   summary writes a ref (Effects), is read again; and a call that may
   write -- the second bump () is a call of its own. In h, a call of a
   function it does not know (k, a parameter) is made each time, and !a
   after it read again. *)
val r = ref 3
fun bump () = r := !r + 1
fun g (a : int ref) =
  let
    val u = !a
    val () = a := u + 1
    val v = !a
    val () = bump ()
    val w = !a
    val () = bump ()
  in
    u + v + w
  end
fun h (k : int -> int, a : int ref) =
  let
    val x = !a
    val y = k x
    val z = k x
  in
    x + y + z + !a
  end
val s = g (ref 1) + h (fn x => x + 1, ref 2)
