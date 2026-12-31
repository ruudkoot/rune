(* An operation is a call: the naive fib of N makes 2 * fib (N + 1) - 1 of
   them, and an addition, a comparison and two subtractions for each two. *)
fun fib n = if n < 2 then n else fib (n - 1) + fib (n - 2)
val () =
  case List.mapPartial Int.fromString (CommandLine.arguments ()) of
    [n] => print ("fib " ^ Int.toString n ^ " " ^ Int.toString (fib n) ^ "\n")
  | _ => raise Fail "calls expects N"
