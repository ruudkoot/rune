(* = and the user's interrupt at the default level, where = of a datatype
   is a function of its own (docs/ir.md, equality): compiled code, which
   the VMs interrupt at a call's poll inside it, and which runeopt's
   native code, which does not poll, runs for its budget of 2^20 steps
   -- pairs of nodes -- before it gives the comparison to the runtime's
   walk, which reads the interrupt as it goes. Values of 2^22 - 1 pairs
   as a tree, more than the budget: on every engine SML90.Interrupt is
   raised inside the handler around =. Masked, the comparison runs to its
   end, and the mask going raises it. rt.equality_interrupt is the walk
   alone (ir-and-optimization M2). *)
fun interrupt () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
datatype tree = Leaf | Node of tree * tree
fun make 0 = Leaf | make n = let val t = make (n - 1) in Node (t, t) end
val left = make 21
val right = ref (make 21)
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
