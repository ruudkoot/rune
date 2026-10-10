(* A lazy pattern in a function clause.  A constructor pattern of the lazy
   datatype forces the argument when the clause is tried; a clause with a
   variable pattern forces nothing; and a suspension forced by one call is
   not evaluated again by the next (rule L4).  head Nil forces the
   suspension Nil twice, by the first clause and the second. *)
datatype lazy 'a stream = Nil | Cons of 'a * 'a stream

fun lazy from n = (print ("from " ^ Int.toString n ^ "\n"); Cons (n, from (n + 1)))

fun isEmpty Nil = true
  | isEmpty (Cons _) = false

fun head (Cons (x, _)) = x
  | head Nil = ~1

fun drop _ = 0

val s = from 5
val _ = print (Int.toString (drop s) ^ "\n")
val _ = print (if isEmpty s then "empty\n" else "not empty\n")
val _ = print (Int.toString (head s) ^ "\n")
val _ = print (Int.toString (head Nil) ^ "\n")
