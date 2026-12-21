(* dump: --passes=shake,lift,workers,simplify,inline,specialise,fspec --dump-after=simplify *)
(* The part fspec of simplify (ir-and-optimization M3, D13 B), md5's
   shape: step does not call itself, and a call gives it a function of the
   top level, mix or swap, so it is copied for each, its call of f a call
   of mix or swap, which is put in place. Without fspec, specialisation
   copies only a function that calls itself, and step calls f through a
   closure. *)
fun step f (a, b, c, d) =
  let
    val x = f (a, b) + c * 3
    val y = x * x - d
    val z = y + a * 7
  in
    (z - x * b) mod 1000
  end
fun mix (x : int, y) = x * 5 + y
fun swap (x : int, y) = y - x
val r = step mix (1, 2, 3, 4) + step swap (5, 6, 7, 8)
