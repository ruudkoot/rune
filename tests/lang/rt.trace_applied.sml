(* A closure given more arguments than it has parameters: the VM calls it
   with the first of them and what it gives with the rest, by a function of
   its own whose frame is none of the program's (docs/bytecode.md, The
   general path), so no trace shows one. At -O0, where each argument is a
   call, there is none: what is expected here is what -O0 prints. A trace is
   shown as far as this file's top level. *)
fun show ([] : Runtime.frame list) = print "\n"
  | show ({function, line, ...} :: rest) =
      (print (function ^ ":" ^ Int.toString line ^ " "); show (if function = "<toplevel>" then [] else rest))
fun trace () = show (List.tl (Runtime.trace ()))
fun first (x : int) = (trace (); fn (y : int) => x * y)
fun add (x : int) (y : int) = (trace (); x + y)
fun apart (x : int) = (trace (); fn (y : int) => (trace (); fn (z : int) => (trace (); x * y + z)))
(* the functions called, which the compiler does not see *)
val two = ref [first, add]
val three = ref [apart]
fun one (f : int -> int -> int) : int = let val r = f 10 5 in r + 1 end
fun last (f : int -> int -> int) : int = f 10 5
fun one3 (f : int -> int -> int -> int) : int = let val r = f 10 5 1 in r + 1 end
fun last3 (f : int -> int -> int -> int) : int = f 10 5 1
fun each (_, []) = ()
  | each (g, f :: fs) = (print (Int.toString (g f) ^ "\n"); each (g, fs))
val () = each (one, !two)
val () = each (last, !two)
val () = each (one3, !three)
val () = each (last3, !three)
(* and under an exception that nothing handles *)
fun fails (_ : int) : int -> int = raise Fail "at the first"
val () = two := [fails]
val () = each (one, !two)
