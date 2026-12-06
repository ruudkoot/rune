(* a recursion deeper than --stack-size (its .vmargs: 1 MiB) holds: the VM
   stops there, with status 2, rather than growing its stack until the
   machine has no memory left (rt.deeprec_stack is the depth a program may
   use). A million frames, tens of MB, so that the run ends of itself where
   it is run without the limit. *)
fun down n = if n = 0 then 0 else 1 + down (n - 1)
val () = print (Int.toString (down 1000000) ^ "\n")
