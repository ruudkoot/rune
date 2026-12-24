(* and names for names of both *)
val third = second (0, learnt)
val fourth = again
val () = say (third 5 6)
val () = say (fourth 5 6)
val () = say (second (0, picked) 5 6)
fun over n a = if n = 0 then a else over (n - 1) (third n (fourth n a))
val () = say (over 5 1)
