(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A (mid-proposals M5), a loop in a loop: cols, lifted out of rows,
   is called once, from rows, and rows once, from grid; each is put where it
   is called, cols first, in rows as rows is simplified, then rows, with
   cols in it, in grid (j2, j3). Where the inner loop ends, what follows its
   call jumps back to the outer loop. *)
fun rows (i, n, acc) =
  if i >= n then acc
  else let fun cols (j, s) = if j >= i then s else cols (j + 1, s + i * j)
           val c = cols (0, i)
       in rows (i + 1, n, acc + c * c - i) end
fun grid n =
  let val a = n + 1 val b = n * 2 val c = a * b - n
      val s = rows (0, a, b)
  in s * a + b * n - c * s + a * c end
val r = (grid 3, grid 4)
