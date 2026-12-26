(* The program of prompt.script: it asks by print, which flushes nothing
   itself, and reads the answer. *)
fun ask n =
  (print ("name " ^ Int.toString n ^ "? ");
   case TextIO.inputLine TextIO.stdIn of
     SOME name => (print ("hello " ^ name); if n < 2 then ask (n + 1) else ())
   | NONE => print "nobody\n")
val () = ask 1
