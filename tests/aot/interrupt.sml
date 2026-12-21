(* The user's interrupt, raised at a poll of native code (D30 A): the
   program interrupts itself from functions the back end compiled -- SIGINT
   to its own process, which sets the flag before kill returns -- and the
   code after it runs until a poll raises SML90.Interrupt: for ever, were
   no poll to look. Once at a call, once at a loop's jump back. *)
fun interrupt () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
fun spin (n : int) : int = if n < 0 then n else spin (n + 1)
fun run () = (interrupt (); "ran on: " ^ Int.toString (spin 0)) handle SML90.Interrupt => "interrupted"
fun count (n : int, acc : int) : int = if n = 0 then acc else (if n = 500000 then interrupt () else (); count (n - 1, acc + 1))
fun inLoop () = Int.toString (count (1000000, 0)) handle SML90.Interrupt => "interrupted in the loop"
val () = print ("caught: " ^ Bool.toString (Runtime.catchInterrupt ()) ^ "\n")
val () = print (run () ^ "\n")
val () = print (inLoop () ^ "\n")
