(* the second unit *)
fun show (above, parent) =
  let val {name, attrs} = Lang.fix ({name = "p", attrs = []}, above, parent)
  in name ^ String.concat (List.map (fn (k, v) => " " ^ k ^ "=" ^ v) attrs) ^ "\n" end
val () = List.app (print o show) [(SOME "EN", SOME "en"), (SOME "en", SOME "nl"), (NONE, SOME "en"), (SOME "nl", NONE), (NONE, NONE)]
