(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A (mid-proposals M5) at a call that is no tail call: count is put
   where steps calls it as a loop (j1), and what follows the call is given
   what it returns, here put where it returns, the one place; last, a
   polymorphic loop, likewise at the one type pick calls it at, its calls
   of itself at its own types. *)
fun count (i, n, acc) = if i >= n then acc else count (i + 1, n, acc + i)
fun steps (n, k) = let val a = n * 2 val b = k + 7 val m = count (a, b, 0) in m * a + b * k - n end
fun last (xs : 'a list, d : 'a) : 'a = case xs of [] => d | y :: r => last (r, y)
fun pick (xs, n) = let val a = n * 2 val b = n + 7 val m = last (xs, a) in m * a + b * n - a end
val r = (steps (10, 1), steps (20, 2), pick ([1, 2], 3), pick ([], 4))
