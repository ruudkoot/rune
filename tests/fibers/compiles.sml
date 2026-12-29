(* Every function here comes to its threshold on several workers at once: the
   fibers wait for each other before each, and then all call it. Whichever
   compiles it, it is compiled once, which concurrency/jit/N/compiles asks of
   --jit-stats; here is what they computed. *)
val get = _prim "atomic_get" : int ref -> int
val add = _prim "atomic_add" : int ref * int -> int
val fibers = 8

fun f0 n = if n = 0 then 1 else (f0 (n - 1) * 3 + 1) mod 1009
fun f1 (n, l) = if n = 0 then l else f1 (n - 1, (n * n) mod 17 :: l)
fun f2 [] = 0 | f2 (x :: xs) = x + 2 * f2 xs mod 2003
fun f3 (0, a : real) = a | f3 (n, a) = f3 (n - 1, a / 3.0 + real n)
fun f4 (0, s) = s | f4 (n, s) = f4 (n - 1, Char.toString (Char.chr (97 + n mod 26)) ^ s)
fun f5 n = if n < 3 then n else f5 (n - 1) - f5 (n - 3)
fun f6 (0, r) = !r | f6 (n, r) = (r := !r * 7 mod 1013 + n; f6 (n - 1, r))
fun f7 (a, 0) = Array.sub (a, 0) | f7 (a, n) = (Array.update (a, n - 1, Array.sub (a, n) + n); f7 (a, n - 1))
fun f8 n = (if n mod 3 = 0 then raise Fail "three" else if n < 2 then n else f8 (n - 2)) handle Fail _ => n + 1
fun f9 (w, 0) = Word.toInt (Word.andb (w, 0wxFFFF)) | f9 (w, n) = f9 (Word.xorb (Word.<< (w, 0w1), Word.fromInt n), n - 1)
datatype tree = Leaf | Node of tree * int * tree
fun f10 0 = Leaf | f10 n = Node (f10 (n - 1), n, f10 (n - 1))
fun f11 Leaf = 0 | f11 (Node (l, x, r)) = f11 l + x + f11 r
fun f12 (f, 0, a) = a | f12 (f, n, a) = f12 (f, n - 1, f (a, n) mod 4001)
fun f13 (0, a, b) = a + b | f13 (n, a, b) = f13 (n - 1, b, (a + b) mod 9973)

val all =
  [fn () => f0 30, fn () => f2 (f1 (30, [])), fn () => f2 [1, 2, 3, 4, 5], fn () => Real.round (f3 (30, 1.0) * 1000.0),
   fn () => String.size (f4 (30, "")), fn () => f5 9, fn () => f6 (30, ref 1), fn () => f7 (Array.array (31, 1), 30),
   fn () => f8 29, fn () => f9 (0w1, 30), fn () => f11 (f10 4), fn () => f12 (fn (x, y) => x * y + 1, 30, 1), fn () => f13 (30, 1, 1)]
val expected = List.map (fn f => f ()) all

val here = ref 0 and wrong = ref 0 and ended = ref 0
fun until f = if f () then () else (Fiber.yield (); until f)
fun times (0, _, _) = () | times (n, f, x : int) = (if f () = x then () else ignore (add (wrong, 1)); times (n - 1, f, x))
fun one () =
  let
    fun go (_, [], _) = () | go (_, _, []) = ()
      | go (k, f :: fs, x :: xs) =
          (ignore (add (here, 1)); until (fn () => get here >= k * fibers); times (60, f, x); go (k + 1, fs, xs))
  in go (1, all, expected); ignore (add (ended, 1)) end
val () = List.app (fn _ => ignore (Fiber.spawn one)) (List.tabulate (fibers, fn i => i))
val () = until (fn () => get ended = fibers)
val () = print (Int.toString (get wrong) ^ " wrong\n")
