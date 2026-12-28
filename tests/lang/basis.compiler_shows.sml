(* RuneShow: the parts of a value that are shown are counted for each value
   (printNodes), whatever other values are shown while it is: here a printer
   shows another in the middle of its own. tests/fibers/shows.sml is the same
   by two fibers *)
val () = RuneCompiler.printNodes := 60
fun says (name, shown, ty) =
  let val text = RuneShow.flat shown
  in print (name ^ " : " ^ ty ^ ": " ^ (if String.isSubstring "..." text then "cut short" else "whole") ^ "\n") end
val () = RuneCompiler.echoHook := says
fun item within d (i : int) =
  (if i = 30 then within () else (); RuneShow.con1 d ("N", fn d => RuneShow.int d i))
fun shows (name, n, within) = RuneShow.echo (name, RuneShow.list (item within), List.tabulate (n, fn i => i), "n list")
fun nothing () = ()

(* the list is a part, and each item one *)
val () = shows ("59 items", 59, nothing)
val () = shows ("60 items", 60, nothing)
(* one that is shown within another leaves it neither fewer parts nor more *)
val () = shows ("40 around 60", 40, fn () => shows ("60 within", 60, nothing))
val () = shows ("75 around 1", 75, fn () => shows ("1 within", 1, nothing))
