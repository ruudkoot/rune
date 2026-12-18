(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* The guards of rule A for tier 2 (mid-proposals M5): count, a loop called
   once, from steps, has no real parameter, and stays a function, since
   tier 2 calls it cheaply and the loop put in steps would only make the
   code the JIT compiles larger; dot carries a real, but its general
   parameters and norm's are seven, more than tier 2's six general
   registers less two, and it stays a function too. *)
fun count (i, n, acc) = if i >= n then acc else count (i + 1, n, acc + i)
fun steps (n, k) = let val a = n * 2 val b = k + 7 val m = count (a, b, 0) in m * a + b * k - n end
fun dot (xs : int list, ys : int list, i, n, acc : real) =
  case (xs, ys) of
    (x :: xr, y :: yr) => if i >= n then acc else dot (xr, yr, i + 1, n, if x > y then acc * 2.0 else acc + 1.0)
  | _ => acc
fun norm (xs, ys, n) =
  let val a = n * 2 val b = n + 7 val d = dot (xs, ys, 0, a + b, 0.5)
  in if d > 4.0 then a * b - n else a + b * n end
val r = (steps (10, 1), steps (20, 2), norm ([1, 5, 2], [3, 1, 4], 2), norm ([2], [1], 9))
