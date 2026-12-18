(* dump: --loopify=on --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A at --loopify=on (MidOptions; docs/ir.md, The optional
   optimisations' settings): wherever its shape allows, but for a static
   parameter of function type. count has no real parameter and bump has a
   ref parameter, which the default, auto, leaves functions (loopify-tier2,
   loopify-ref); go is called from a definition of the top level
   (loopify-top). At on each is put at its one call as a loop. walk passes
   its function on to its call of itself as it is, a static parameter, and
   stays a function at on too, for specialisation (loopify-static). *)
fun count (i, n, acc) = if i >= n then acc else count (i + 1, n, acc + i)
fun steps (n, k) = let val a = n * 2 val b = k + 7 val m = count (a, b, 0) in m * a + b * k - n end
fun bump (c : int ref, i, n) = if i > n then !c else (c := !c + i; bump (c, i + 1, n))
fun run n = let val c = ref (n * 2) val a = n + 3 val m = bump (c, a, n * 4) in m * a + n * n - a end
fun walk (f : int -> int, i, acc : real) = if i = 0 then acc else walk (f, i - 1, if f i > 3 then acc * 0.5 else acc + 1.0)
fun apply (g, n) =
  let val a = n * 3 val b = n + 7 val c = a * b - n
      val m = walk (g, a, 0.25)
  in if m > 1.0 then a - b + n * n - c + a * c else b * c - a end
val t = let fun go (i, a) = if i = 0 then a else go (i - 1, a * 2) in go (10, 1) end
val r = (steps (10, 1), steps (20, 2), run 3, run 4, apply (fn x => x + 1, 4), apply (fn x => x * 2, 5), t)
