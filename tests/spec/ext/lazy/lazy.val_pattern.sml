(* val lazy with a pattern.  The binding delays its right-hand side: a
   wildcard forces nothing, ever; a variable binds the suspension; a
   layered pattern binds it and, when its inner pattern is a constructor of
   the lazy datatype, forces it at the binding (rule L2 types the pattern
   at the suspension's type, L5 forces when the match reaches it). *)
datatype lazy 'a stream = Nil | Cons of 'a * 'a stream

fun lazy from n = (print ("from " ^ Int.toString n ^ "\n"); Cons (n, from (n + 1)))

val lazy _ = (print "never\n"; from 0)

val lazy s = (print "s delayed\n"; from 10)
val _ = print "bound s\n"

val lazy t as Cons (h, _) = (print "t forced at its binding\n"; from 20)
val _ = print ("h = " ^ Int.toString h ^ "\n")

val Cons (x, _) = s
val _ = print ("x = " ^ Int.toString x ^ "\n")

val Cons (y, _) = t
val _ = print ("y = " ^ Int.toString y ^ "\n")
