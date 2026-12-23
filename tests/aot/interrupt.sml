(* The user's interrupt, raised at a poll of native code (D30): the
   program interrupts itself from functions the back end compiled -- SIGINT
   to its own process, which sets the flag before kill returns -- and the
   code after it runs until a poll raises SML90.Interrupt: for ever, were
   no poll to look. Once at a call, once at a loop's jump back; once in a
   loop that allocates on every pass, whose allocation's limit is its poll
   (D30 B), once in a loop that allocates on some passes only, whose jump
   back still polls: after the interrupt it never allocates again; once in a
   loop that calls a function on every pass, whose entry polls; once in a
   loop whose head raises before its allocation and goes on in the handler,
   whose jump back so polls; and once before a call through a closure whose
   room check is the next to see it, in a loop of jumps back and in one of
   tail calls between two functions; in a loop that keeps reals across
   a call, whose handler reads those its own frame kept (D27 B); and in a
   loop that is a switch, which goes on by a table of the code. *)
fun interrupt () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
fun spin (n : int) : int = if n < 0 then n else spin (n + 1)
fun run () = (interrupt (); "ran on: " ^ Int.toString (spin 0)) handle SML90.Interrupt => "interrupted"
fun count (n : int, acc : int) : int = if n = 0 then acc else (if n = 500000 then interrupt () else (); count (n - 1, acc + 1))
fun inLoop () = Int.toString (count (1000000, 0)) handle SML90.Interrupt => "interrupted in the loop"
fun build (n : int, l : int list) : int list = if n = 0 then l else (if n = 500000 then interrupt () else (); build (n - 1, n :: l))
fun inBuild () = Int.toString (length (build (1000000, []))) handle SML90.Interrupt => "interrupted in the loop that allocates"
fun some (n : int, l : int list) : int list =
  if n < 0 then l
  else if n < 10 then some (n + 1, n :: l)
  else (if n = 10 then interrupt () else (); some (n + 1, l))
fun inSome () = Int.toString (length (some (0, []))) handle SML90.Interrupt => "interrupted in the loop that allocates on some passes"
fun tick (n : int) : int = if n > 1000000000 then tick (n - 7) else n + 1
fun calls (n : int, acc : int) : int = if n = 0 then acc else (if n = 500000 then interrupt () else (); calls (n - 1, tick acc))
fun inCalls () = Int.toString (calls (1000000, 0)) handle SML90.Interrupt => "interrupted in the loop that calls"
val big = valOf Int.maxInt - length (CommandLine.arguments ())
fun raises (n : int, d : int, l : int list) : int list =
  let val l' = (let val q = n * d + d in [q, n] end) handle Overflow => l
  in
    if n < 0 then l'
    else (if n = 5 then interrupt () else (); raises (if n > 1000 then 10 else n + 1, if n < 4 then 1 else big, l'))
  end
fun inRaises () = Int.toString (length (raises (0, 1, []))) handle SML90.Interrupt => "interrupted in the loop that raises"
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
fun wave (n : int, x : real, y : real) : real =
  if n < 0 then x
  else
    let val () = if n = 5 then interrupt () else () val z = x * 0.5 + y val k = tick n
    in wave (if n > 1000 then 10 else k, z + real k * 0.0, y) end
fun inReals () =
  let val p = real (length (CommandLine.arguments ())) + 2.5 val q = p * 3.0
  in "ran on: " ^ Real.toString (wave (0, p, q)) handle SML90.Interrupt => "interrupted in the loop of reals: " ^ Real.toString (p + q) end
datatype turn = T0 | T1 | T2 | T3 | T4 | T5 | T6 | T7
fun turns (n : int, t : turn, l : int list) : int list =
  (if n = 5 then interrupt () else ();
   case t of
     T0 => turns (n + 1, T1, l)
   | T1 => turns (n + 1, T3, n :: l)
   | T2 => turns (n + 1, T4, l)
   | T3 => turns (n + 1, T2, l)
   | T4 => turns (n + 1, T5, tl l)
   | T5 => turns (n, T6, l)
   | T6 => if n < 0 then l else turns (if n > 1000 then 10 else n + 1, T0, l)
   | T7 => l)
fun inTurns () = Int.toString (length (turns (0, T0, []))) handle SML90.Interrupt => "interrupted in the loop of a switch"
val () = print ("caught: " ^ Bool.toString (Runtime.catchInterrupt ()) ^ "\n")
val () = print (run () ^ "\n")
val () = print (inLoop () ^ "\n")
val () = print (inBuild () ^ "\n")
val () = print (inSome () ^ "\n")
val () = print (inCalls () ^ "\n")
val () = print (inRaises () ^ "\n")
val () = print (inClosure () ^ "\n")
val () = print (inTails () ^ "\n")
val () = print (inReals () ^ "\n")
val () = print (inTurns () ^ "\n")
