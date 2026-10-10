(* An infinite stream.  fun lazy delays the body, so ones () returns a
   suspension at once and each Cons is built when take demands it; val rec
   lazy ties a cyclic stream through its own name; from n counts up.  take
   tests its count before it looks at the stream (the case), so that no
   element past the count is demanded, whatever order a match compiler
   examines the arguments in (reading Lazy.order). *)
datatype lazy 'a stream = Nil | Cons of 'a * 'a stream

fun lazy ones () = Cons (1, ones ())

fun take 0 _ = []
  | take n s = case s of Nil => [] | Cons (x, xs) => x :: take (n - 1) xs

fun showList [] = ""
  | showList [x] = Int.toString x
  | showList (x :: xs) = Int.toString x ^ " " ^ showList xs

val _ = print (showList (take 5 (ones ())) ^ "\n")

val rec lazy twos = Cons (2, twos)
val _ = print (showList (take 3 twos) ^ "\n")

fun lazy from n = Cons (n, from (n + 1))
val _ = print (showList (take 6 (from 10)) ^ "\n")
