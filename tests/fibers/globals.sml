(* What the code of a fiber still reads of the program's globals is kept while
   another worker runs it, wherever a collection stops it: also where it is
   about to begin a function, whose globals no code but that one's names
   (docs/runtime.md, CAF tables; runtime/gc/fibers.c). The tables are of
   programs with suspensions, and of this one by --caf-tables=on
   (tests/runner/workers.sml).
     Each application has globals of its own, which nothing reads but its
   fibers, one function after another: who lost one reads what is there
   since. *)
val add = _prim "atomic_add" : int ref * int -> int
val get = _prim "atomic_get" : int ref -> int
fun yield () = (_prim "fiber_yield" : exn -> unit) (Fail "blocked")
fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Fail "blocked"))
val fibers = 4
val over = ref 0 and right = ref 0
fun until n = if get over < n then (yield (); until n) else ()
functor Round (val n : int) =
struct
  exception One of int and Two of int and Three of int
  val one = List.tabulate (20, fn i => ref (i + n))
  val two = Array.tabulate (20, fn i => [i, n])
  val three = List.tabulate (20, fn i => (i, Int.toString n))
  fun third (0, sum) = ((raise Three sum) handle Three s => if s = 14 * (190 + 20 * n) + 7 * 190 then ignore (add (right, 1)) else ())
    | third (k, sum) = third (k - 1, List.foldl (fn ((i, s), a) => if s = Int.toString n then a + i else a) sum three)
  fun second (0, sum) = ((raise Two sum) handle Two s => third (7, s))
    | second (k, sum) = second (k - 1, Array.foldl (fn (l, a) => List.foldl op+ a l) sum two)
  fun first (0, sum) = ((raise One sum) handle One s => second (7, s))
    | first (k, sum) = first (k - 1, List.foldl (fn (r, a) => a + !r) sum one)
  val () = List.app (fn _ => spawn (fn () => (first (7, 0); ignore (add (over, 1))) handle _ => ignore (add (over, 1)))) (List.tabulate (fibers, fn i => i))
end
structure A = Round (val n = 1)
structure B = Round (val n = 2)
structure C = Round (val n = 3)
structure D = Round (val n = 4)
val () = until (4 * fibers)
structure E = Round (val n = 5)
structure F = Round (val n = 6)
structure G = Round (val n = 7)
structure H = Round (val n = 8)
val () = until (8 * fibers)
structure I = Round (val n = 9)
structure J = Round (val n = 10)
structure K = Round (val n = 11)
structure L = Round (val n = 12)
val () = until (12 * fibers)
val () = print (Int.toString (get right) ^ " fibers of " ^ Int.toString (get over) ^ " read what they had\n")
