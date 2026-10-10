(* Take of a lazy stream: the paper's Figure 3, map and countdown in the
   even style, so that cutoff demands exactly the elements it returns.  The
   mapped function prints, to show which elements are computed: the element
   below the cut, which the odd style would compute (the paper's sqrt ~1),
   is never reached, and nothing is computed before the cut asks.  cutoff
   tests its count before it looks at the stream: written as the paper's
   three clauses, cutoff 0 xs = [] | cutoff n Nil = [] | ..., SML/NJ
   110.99.9 forces the stream in the first clause too and prints
   "computing 1" (lazy.take_stream.clausal.sml and its transcript under
   tests/out/spec/ext/lazy), where the rules, trying the clauses in order,
   do not (reading Lazy.order). *)
datatype lazy 'a stream = Nil | Cons of 'a * 'a stream

fun lazy map f Nil = Nil
       | map f (Cons (x, xs)) = Cons (f x, map f xs)

fun lazy countdown n = if n < 0 then Nil else Cons (n, countdown (n - 1))

fun cutoff 0 xs = []
  | cutoff n s = case s of Nil => [] | Cons (x, xs) => x :: cutoff (n - 1) xs

fun trace x = (print ("computing " ^ Int.toString x ^ "\n"); x * x)

val squares = map trace (countdown 4)
val _ = print "stream built\n"
val xs = cutoff 3 squares
val _ = print ("got " ^ Int.toString (length xs) ^ "\n")
val _ = app (fn x => print (Int.toString x ^ "\n")) xs
