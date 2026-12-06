(* The stack's limit is caught once (Runtime.catchStackLimit): a program
   that does not arm it again after its exception ends the run at the next
   overflow with "stack overflow" and status 2, as without the call. Its
   .vmargs: 1 MiB of stack; a million frames, tens of MB, so that the run
   ends of itself without it. *)
exception Overflowed
fun deep n = if n = 0 then 0 else 1 + deep (n - 1)
val armed = Runtime.catchStackLimit Overflowed
val first = (Int.toString (deep 1000000)) handle Overflowed => "caught"
val () = print (Bool.toString armed ^ " " ^ first ^ "\n")
val second = (Int.toString (deep 1000000)) handle Overflowed => "caught again"
val () = print (second ^ "\n")
