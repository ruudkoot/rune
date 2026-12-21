(* dump: --passes=shake,lift,workers,simplify,inline,specialise,once --rounds=3 --dump-after=simplify *)
(* Inline-once over the copies specialisation makes (Simplify;
   ir-and-optimization M1, D12 B), psdes-random's shape: fold is copied for
   the lambda round gives it, and the lambda is made a function of the top
   level, in one group with the copy of fold's loop, which calls it once:
   it is put at its call, though it is too large to be put there for its
   size. *)
fun fold (start, stop, acc, f) =
  let fun loop (i, a) = if i = stop then a else loop (i + 1, f (i, a))
  in loop (start, acc) end
fun round (n, x : int, y : int, k : int) =
  fold (0, n, (x, y), fn (i, (l, r)) =>
    let
      val a = r * 3 + i
      val b = a * a - l
      val c = b + a * k
      val d = c * c - b * k
    in
      (r, (l + d - c * b) mod 1000)
    end)
val r = round (10, 1, 2, 3)
