(* The user's interrupt, raised at a poll of native code (D30 A): the
   program interrupts itself from functions the back end compiled -- SIGINT
   to its own process, which sets the flag before kill returns -- and the
   code after it runs until a poll raises SML90.Interrupt: for ever, were
   no poll to look. Once at a call, once at a loop's jump back, and once
   before a call through a closure whose room check is the next to see it,
   in a loop of jumps back and in one of tail calls between two
   functions. *)
fun interrupt () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
fun spin (n : int) : int = if n < 0 then n else spin (n + 1)
fun run () = (interrupt (); "ran on: " ^ Int.toString (spin 0)) handle SML90.Interrupt => "interrupted"
fun count (n : int, acc : int) : int = if n = 0 then acc else (if n = 500000 then interrupt () else (); count (n - 1, acc + 1))
fun inLoop () = Int.toString (count (1000000, 0)) handle SML90.Interrupt => "interrupted in the loop"
fun tick (n : int) : int = if n > 1000000000 then tick (n - 7) else n + 1
val steps : (int -> int) list = [fn n => if n > 1000 then 10 else n, fn n => if n > 2000 then 20 else n + 1]
val step = List.nth (steps, length (CommandLine.arguments ()))
fun closure (n : int, acc : int, h : int -> int) : int =
  if n < 0 then acc else (if n = 5 then interrupt () else (); let val m = h n in closure (m + 1, tick acc, h) end)
fun inClosure () = Int.toString (closure (0, 0, step)) handle SML90.Interrupt => "interrupted in the loop that calls a closure"
fun there (n : int, m : int, h : int -> int) : int =
  if n < 0 then m
  else (if n = 5 then interrupt () else (); if m = ~7 then back (n + 2, m - 1, h) else back (h n, m, h))
and back (n : int, m : int, h : int -> int) : int =
  if n = ~3 then m + 1 else if m = ~9 then there (n + 3, m - 2, h) else there (n + 1, m, h)
fun inTails () = Int.toString (there (0, 0, step)) handle SML90.Interrupt => "interrupted in the loop of tail calls"
val () = print ("caught: " ^ Bool.toString (Runtime.catchInterrupt ()) ^ "\n")
val () = print (run () ^ "\n")
val () = print (inLoop () ^ "\n")
val () = print (inClosure () ^ "\n")
val () = print (inTails () ^ "\n")
