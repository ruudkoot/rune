(* dump: --allow-prim --target=registers --native --dump-after=vmfuncs *)
(* The functions that the register VM would else add to a program that has
   native code (VmFuncs), which has code for them as for its others. The program
   has a closure of two parameters, and calls one with three arguments: so
   <apply K R> for K to 2 and R to 2, each of which gives its closure the
   first K arguments and what that returns the other R, and <apply return>; and
   since it spawns a fiber, the function that one begins in, which calls its
   closure and ends the fiber with what that returns. *)
val print = _prim "print" : string -> unit
val spawn = _prim "fiber_spawn" : (unit -> unit) * exn -> unit ref
val f = ref (fn a => fn b => (print "two\n"; fn c => a + b + c))
val _ = spawn (fn () => (), Match)
val _ = if !f 1 2 3 = 6 then print "six\n" else ()
