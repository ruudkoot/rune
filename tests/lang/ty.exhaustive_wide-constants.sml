(* a string constant is the one it spells, a letter raw or by its number *)
val f = fn ("é" : WideString.string) => 1 | "\u00E9" => 2 | _ => 3
val g = fn "a" => 1 | "\097" => 2 | _ => 3
val () = print (Int.toString (f "\u00E9" + g "\097") ^ "\n")
