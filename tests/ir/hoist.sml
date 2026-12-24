(* dump: --with-passes=hoist --dump-after=hoist *)
(* What a loop reads each time round of a value it never changes, read once
   in the entry (hoist): in sum the fields of m, and those of its first,
   which are parameters of the head then, where m, which only the jump back
   would read, is none; in area the fields of a datatype of one constructor,
   after the loop's test. total gives m back at its end, and keeps it. *)
datatype rect = Rect of int * int
fun sum (m as ((a, b), k), i, s) = if i = 0 then s else sum (m, i - 1, s + a + b * k)
fun area (r, i, s) = if i = 0 then s else let val Rect (w, h) = r in area (r, i - 1, s + w * h) end
fun total (m as (a, b), i, s) = if i = 0 then (m, s) else total (m, i - 1, s + a + b)
val r = (sum (((1, 2), 3), 10, 0), area (Rect (2, 3), 10, 0), total ((1, 2), 10, 0))
