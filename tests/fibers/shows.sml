(* RuneShow: the parts of a value that are shown are counted for each value,
   though another fiber shows one meanwhile: every item gives way to the other,
   so that the two are shown side by side, each with fewer parts than
   printNodes and both together with more *)
val () = RuneCompiler.printNodes := 60
fun item d (i : int) = (Fiber.yield (); RuneShow.con1 d ("N", fn d => RuneShow.int d i))
fun says (name, shown, ty) =
  let val text = RuneShow.flat shown
  in print (name ^ " : " ^ ty ^ ": " ^ (if String.isSubstring "..." text then "cut short" else "whole") ^ "\n") end
val () = RuneCompiler.echoHook := says
val over = ref 0
fun shows (name, n) () =
  (RuneShow.echo (name, RuneShow.list item, List.tabulate (n, fn i => i), "n list"); over := !over + 1)
fun waits n = if !over = n then () else (Fiber.yield (); waits n)

val () = ignore (Fiber.spawn (shows ("the first", 59)))
val () = ignore (Fiber.spawn (shows ("the second", 40)))
val () = waits 2
