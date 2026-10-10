(* fun lazy in mutual recursion: lazy is per member of the and-chain (the
   paper's section 2.3).  evens and odds are lazy producers of each other's
   tail, and take is a strict member of the same declaration.  Each body
   prints when it runs: only when its suspension is forced, and once. *)
datatype lazy 'a stream = Nil | Cons of 'a * 'a stream

fun lazy evens n = (print ("evens " ^ Int.toString n ^ "\n"); Cons (n, odds (n + 1)))
and lazy odds n = (print ("odds " ^ Int.toString n ^ "\n"); Cons (n, evens (n + 1)))
and take 0 _ = []
  | take n s = case s of Nil => [] | Cons (x, xs) => x :: take (n - 1) xs

val s = evens 0
val _ = print "built\n"
val xs = take 4 s
val _ = print "taken\n"
val _ = app (fn x => print (Int.toString x ^ "\n")) xs
val ys = take 2 s
val _ = print (Int.toString (length ys) ^ "\n")
