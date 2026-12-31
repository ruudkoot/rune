(* Children of forks while other fibers run and, on several workers, compile:
   a child has the code that the program had at that moment and its tables
   whole, and compiles the rest itself, which is its own (docs/runtime.md, The
   child of a fork). Under --jit-stress what is compiled is taken away and
   made again all the while. *)
structure P = Posix.Process
val get = _prim "atomic_get" : int ref -> int
val add = _prim "atomic_add" : int ref * int -> int

(* functions enough, each called often enough to be compiled *)
fun fib n = if n < 2 then n else fib (n - 1) + fib (n - 2)
fun gcd (a, 0) = a | gcd (a, b) = gcd (b, a mod b)
fun gcds n = let fun go (0, s) = s | go (k, s) = go (k - 1, s + gcd (k, n)) in go (n, 0) end
fun insert (x : int, []) = [x] | insert (x, l as y :: ys) = if x <= y then x :: l else y :: insert (x, ys)
fun sorts n = List.foldl (fn (x, k) => (x * 7 + k) mod 1009) 0 (List.foldl insert [] (List.tabulate (n, fn i => i * 37 mod 101)))
fun words n = String.size (String.concatWith "," (List.map Int.toString (List.tabulate (n, fn i => i * i))))
fun reals n = let fun go (0, r) = r | go (k, r) = go (k - 1, r / 2.0 + real k) in Real.round (go (n, 0.0) * 1000.0) end
fun raises n = let fun go 0 = raise Fail "at the end" | go k = 1 + go (k - 1) in go n handle Fail s => n + String.size s end
fun array n = let val a = Array.tabulate (n, fn i => i) in Array.modifyi (fn (i, x) => x * i) a; Array.foldl op + 0 a end
val all = [fn () => fib 11, fn () => gcds 60, fn () => sorts 40, fn () => words 40, fn () => reals 50, fn () => raises 30, fn () => array 50]
fun figures () = List.map (fn f => f ()) all
val expected = figures ()
fun right () = figures () = expected

val stop = ref 0 and wrong = ref 0 and rounds = ref 0 and ended = ref 0
val others = 6
fun other () =
  if get stop = 1 then ignore (add (ended, 1))
  else (if right () then () else ignore (add (wrong, 1)); ignore (add (rounds, 1)); Fiber.yield (); other ())
val () = List.app (fn _ => ignore (Fiber.spawn other)) (List.tabulate (others, fn i => i))

(* a child: what its parent does, by its own fiber and by three that it makes *)
fun child () =
  let
    val good = ref 0
    fun one () = if right () andalso right () then ignore (add (good, 1)) else ()
    val () = List.app (fn _ => ignore (Fiber.spawn one)) [1, 2, 3]
    (* (half a minute, on a machine that others have as well) *)
    fun waits 0 = false | waits n = get good = 3 orelse (OS.Process.sleep (Time.fromMilliseconds 1); waits (n - 1))
  in
    P.exit (if right () andalso waits 30000 then 0w0 else 0w1)
  end
val children = 24
fun forks 0 = 0
  | forks n =
      case P.fork () of
        NONE => child ()
      | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 | _ => 0) + forks (n - 1)
val good = forks children
fun until f = if f () then () else (Fiber.yield (); until f)
val () = until (fn () => get rounds >= others)
val () = ignore (add (stop, 1))
val () = until (fn () => get ended = others)
val () = print (Int.toString good ^ " of " ^ Int.toString children ^ " children were right, and "
                ^ (if get wrong = 0 then "so was their parent" else "their parent was not") ^ "\n")
