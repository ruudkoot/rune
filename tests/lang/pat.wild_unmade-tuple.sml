(* A tuple or a record that a wildcard takes, in a function made where it
   is called: nothing uses it, so no code makes it, and the closure must not
   hold what it would (x, u), beside what the function reads (z, w). At -O0,
   where no pass before Lower takes such a tuple away, the compiler mutant
   L10 captures them (Lower.free; the lint of Low: "env 0 is captured and
   never read"). *)
fun f (x : int, z : int) = fn (y : int) => let val _ = (x, y) in y + z end
fun g (u : string, w : string) = fn (v : string) => let val _ = {name = u, value = v} val _ = (u, u) in w ^ v end
fun h (x, u, z) = List.map (fn y => let val (_, k) = ((x, u), y + 1) val _ = (k, x) in k * z end)
val () = print (Int.toString (f (1, 2) 3) ^ "\n")
val () = print (g ("a", "b") "c" ^ "\n")
val () = print (String.concatWith " " (List.map Int.toString (h (true, #"u", 10) [1, 2, 3])) ^ "\n")
