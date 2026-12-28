(* RuneShow: the parts of a value that are shown are counted for each value,
   though another fiber shows one meanwhile: every item gives way to the other,
   so that the two are shown side by side, each with fewer parts than
   printNodes and both together with more *)
val () = RuneCompiler.printNodes := 60
fun item d (i : int) = (Fiber.yield (); RuneShow.con1 d ("N", fn d => RuneShow.int d i))
(* what is said of each, put down until both are over: either may be the first *)
val said = Array.array (2, "")
fun says (name, shown, ty) =
  Array.update (said, valOf (Int.fromString name),
                name ^ " : " ^ ty ^ ": " ^ (if String.isSubstring "..." (RuneShow.flat shown) then "cut short" else "whole") ^ "\n")
val () = RuneCompiler.echoHook := says
val left = Atomic.new 2
val both = Fiber.wait ()
fun shows (name, n) () =
  (RuneShow.echo (name, RuneShow.list item, List.tabulate (n, fn i => i), "n list");
   if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (both, ())) else ())

val () = ignore (Fiber.spawn (shows ("0", 59)))
val () = ignore (Fiber.spawn (shows ("1", 40)))
val () = Fiber.park both
val () = Array.app print said
