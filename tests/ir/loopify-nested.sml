(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A (mid-proposals M5), a loop in a loop: cols, lifted out of rows,
   is called once, from rows, and rows once, from grid; each is put where it
   is called, cols first, in rows as rows is simplified, then rows, with
   cols in it, in grid. Where the inner loop ends, what follows its call
   jumps back to the outer loop. Each carries a real; cols has two general
   parameters, i among them, and rows two. *)
fun rows (i, n, acc : real) =
  if i >= n then acc
  else let fun cols (j, s : real) = if j >= i then s else cols (j + 1, s * 0.5 + 1.0)
           val c = cols (0, acc)
       in rows (i + 1, n, acc + c * c) end
fun grid n =
  let val a = n + 1 val b = n * 2 val c = a * b - n
      val s = rows (0, a + b - c, 0.25)
  in if s > 1.0 then a * c - b + n * n else b * c + a - n * a end
val r = (grid 3, grid 4)
