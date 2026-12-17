(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A (mid-proposals M5) at a call that is no tail call: count is put
   where steps calls it as a loop, and what follows the call is given what
   it returns, here put where it returns, the one place; last, a
   polymorphic loop, likewise at the one type pick calls it at, its calls
   of itself at its own types. Each carries a real. *)
fun count (i, n, acc : real) = if i >= n then acc else count (i + 1, n, acc + 0.5)
fun steps (n, k) =
  let val a = n * 2 val b = k + 7 val m = count (a, b, 0.25)
  in if m > 3.0 then a * b + k - n else b * k - n end
fun last (xs : 'a list, d : 'a, w : real) : 'a * real = case xs of [] => (d, w) | y :: r => last (r, y, w * 2.0)
fun pick (xs, n) =
  let val a = n * 2 val b = n + 7 val (m, w) = last (xs, a, 0.5)
  in if w > 1.0 then m * a + b * n - a else m - b end
val r = (steps (10, 1), steps (20, 2), pick ([1, 2], 3), pick ([], 4))
