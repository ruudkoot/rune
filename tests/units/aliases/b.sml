(* the names of the first unit's, called; and names of this unit's for the
   first's functions, one known at once and one once second is in place *)
fun say n = print (Int.toString n ^ "\n")
val () = say (direct 5 6)
val () = say (picked 5 6)
fun down (n : int) : int = trace (fn n => if n = 0 then 0 else 1 + down (n - 1)) n
val () = say (down 10)
val again = h
val learnt = second (1, h)
val chosen = pick (false, h, k)
fun loop f = let fun go (0, a) = a | go (n, a) = go (n - 1, f n a) in go end
val () = say (again 5 6)
val () = say (learnt 5 6)
val () = say (chosen 5 6)
val () = say (loop learnt (5, 1))
fun through n a = if n = 0 then a else through (n - 1) (learnt n a)
val () = say (through 5 1)
