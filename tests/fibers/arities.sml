(* Calls of closures whose number of parameters is not that of the arguments
   they are given -- fewer, which makes a partial application, more, and the
   call of what was made so -- by fibers of several workers, each of which
   collects while the others are about to make such a call: the closure and
   the arguments, made just before, are moved, and what is called is what was
   meant and has what it was given. *)
fun digits n = [n mod 10, n div 10 mod 10, n div 100 mod 10]
fun value [a, b, c] = a + 10 * b + 100 * c | value _ = ~1000000

(* taken from a vector, so that no call knows what it calls *)
fun three k = fn (x, xs) => fn ys => fn zs => k + x + value xs + 3 * value ys + 7 * value zs
fun all k (x, xs) ys zs = k + x + value xs + 3 * value ys + 7 * value zs
fun two k (x, xs) ys = let val r = k + x + value xs + 3 * value ys in fn zs => r + 7 * value zs end
val made = Vector.fromList [three, all, two, fn k => all k, fn k => fn p => two k p]

val fibers = 6 and rounds = 3000
val bad = Atomic.new 0 and ended = Atomic.new 0
fun add c = ignore (Atomic.fetchAdd (c, 1))
fun check (n, r) = if r = n mod 7 + 2 * (n mod 1000) + 3 * ((n + 1) mod 1000) + 7 * ((n + 2) mod 1000) then () else add bad
(* a call that is a function's last thing *)
fun last (f, n) = f (digits (n + 2))
fun one i =
  let
    fun go 0 = add ended
      | go n =
          let
            val m = n * fibers + i
            val f = Vector.sub (made, m mod Vector.length made)
            val x = m mod 1000
          in
            check (m, f (m mod 7) (x, digits m) (digits (m + 1)) (digits (m + 2)));
            let val g = f (m mod 7) val h = g (x, digits m)
            in check (m, h (digits (m + 1)) (digits (m + 2))); check (m, last (g (x, digits m) (digits (m + 1)), m)) end;
            go (n - 1)
          end
  in go rounds end
val () = List.app (fn i => ignore (Fiber.spawn (fn () => one i))) (List.tabulate (fibers, fn i => i))
fun until () = if Atomic.get ended = fibers then () else (Fiber.yield (); until ())
val () = until ()
val () = print (if Atomic.get bad = 0 then "every call was right\n" else Int.toString (Atomic.get bad) ^ " calls were WRONG\n")
