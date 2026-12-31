(* Fork and join: fib SIZE, a task for one of the two calls above GRAIN.
   Tasks share nothing: an int comes back. *)
structure Program =
struct
  fun run (fibers, grain, size) =
    let
      val () = Task.limit fibers
      fun calls n = if n < 2 then n else calls (n - 1) + calls (n - 2)
      fun fib n =
        if n < 2 orelse n <= grain then calls n
        else let val (a, b) = Task.par (fn () => fib (n - 1), fn () => fib (n - 2)) in a + b end
    in "fib " ^ Int.toString size ^ " = " ^ Int.toString (fib size) end
end
