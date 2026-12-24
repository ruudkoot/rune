(* dump: --dump-after=simplify *)
(* A function too large to be put where it is called (12 nodes at -O1), but
   of no more than twice that, is where it calls a parameter that the call
   gives a local function for (inline; ir-and-optimization M22): ends in
   use, whose lambda is called no more through its closure, which is not
   made. In pass and less, given only gives its parameter on, to loop, and
   stays a call (of two callers, since once puts what one calls); and ends
   does in other, which gives it a function that it does not know, its own
   parameter. *)
fun ends (n, f) = let val a = f 0 val b = f (n - 1) in if a < b then (a, b, a * n + b) else (b, a, b * n - a * 2 + n) end
fun loop (f, i, s) = if i = 0 then s else loop (f, i - 1, s + f i * i)
fun given (n, f) = let val a = loop (f, n, 0) in if a < n then (a, n, a * n + 1) else (n, a - 1, a * n - a * 2 + 3 - n * n) end
fun use (k, n) = ends (n, fn i => i * k)
fun pass (k, n) = given (n, fn i => i * k)
fun less (k, n) = given (n, fn i => i - k)
fun other (n, f : int -> int) = ends (n + 1, f)
val r = [use (2, 10), pass (3, 10), use (4, 5), pass (5, 6), less (2, 7), less (1, 9), other (3, fn i => i)]
