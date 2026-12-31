(* a type variable's name from its first letter, whatever primes and
   underscores come before: Greek alpha and Cyrillic a *)
type '_αа t = '_αа
type ''_α u = ''_α
val x : int t = 1
val () = print (Int.toString x ^ "\n")
