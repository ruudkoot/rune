(* Each function is on a line of its own, for positions/@functions of
   tests/runner/oracles.sml, which holds every copy of it that the passes
   make to beginning on that line. Most are curried and test their last
   argument first: that test is before the first mark of the body, and so is
   where the function is declared (docs/ir.md, Positions). *)
val first = Int.toString (length (CommandLine.arguments ()))
fun fold f b [] = b | fold f b (x :: xs) = fold f (f (x, b)) xs
val between = size first
fun pair (a, b) k = if k = 0 then a + between else pair (b, a + k) (k - 1)
fun count r 0 = !r | count r n = (r := !r + n; count r (n - 1))
fun same (x, _) [] = false | same (x, k) (y :: ys) = x = y orelse same (x, k + 1) ys
fun outer m = let val c = m * 2
  fun inner a 0 = a | inner a b = inner (a + b * c) (b - 1)
  in inner 0 5 + inner 1 m end
functor Twice (X : sig val step : int -> int end) = struct
  fun twice a 0 = a | twice a b = twice (X.step a) (b - 1)
end
structure T = Twice (struct fun step x = x + 3 end)
val () = print (Int.toString (fold (fn (x, a) => x + a) 0 [1, 2, 3]) ^ "\n")
val () = print (Int.toString (fold (fn (x, a) => size x + a) 0 ["a", "bc"]) ^ "\n")
val () = print (Int.toString (pair (1, 2) 5 + count (ref 1) 4 + outer 7 + T.twice 1 9) ^ "\n")
val () = print (Bool.toString (same (3, 0) [1, 2, 3] andalso same ("a", 0) ["b"]) ^ "\n")
