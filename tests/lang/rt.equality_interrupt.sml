(* = and the user's interrupt (docs/runtime.md, Interrupts): the walk is one
   primitive, and reads the interrupt as it goes. The program interrupts
   itself, as rt.interrupt_self does, then compares values of 2^21 - 1
   pairs as a tree: the walk raises SML90.Interrupt where it reads the flag,
   in the handler around it, not at the next poll after it. Masked, the walk
   runs to its end, and the mask going raises it. The right value is read
   from a ref after the interrupt, so that no compile moves the comparison
   before it. Compiled at -O1 without `equality` (its .cargs), where = is
   the runtime's walk: with it, = of a datatype is a function of its own
   (docs/ir.md, equality), compiled code, which the VMs interrupt at their
   next poll inside it and runeopt's native code did not interrupt at all
   (`not interrupted: true`). Not at -O0, as the other tests of = are: there
   runeopt's native code counts 14 instructions more than runevm-stack
   (ir-and-optimization M2). *)
fun interrupt () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
datatype tree = Leaf | Node of tree * tree
fun make 0 = Leaf | make n = let val t = make (n - 1) in Node (t, t) end
val left = make 20
val right = ref (make 20)
fun say s = print (s ^ "\n")

val () = say ("caught: " ^ Bool.toString (Runtime.catchInterrupt ()))
val () = say (case (interrupt (); SOME (left = !right)) handle SML90.Interrupt => NONE of
                NONE => "interrupted in ="
              | SOME b => "not interrupted: " ^ Bool.toString b)
val _ = Runtime.maskInterrupt true
val () = say (case (interrupt (); SOME (left = !right)) handle SML90.Interrupt => NONE of
                NONE => "interrupted while masked"
              | SOME b => "masked: " ^ Bool.toString b)
val () = say ((ignore (Runtime.maskInterrupt false); "missed") handle SML90.Interrupt => "raised as the mask went")
val () = say ("then nothing waits: " ^ Bool.toString (left = !right))
