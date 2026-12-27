(* The CAF tables (runtime/gc/caf.c), which a program with suspensions has: a
   full collection keeps a global only where code that may still run reads it,
   which for a frame is what its function reads from where it waits. A frame
   of native code waits at a number of its own among the pcs of its call's
   position, at which no instruction need begin: what it may read is all that
   its function reads. The program's own code, which makes a suspension, is
   no native code, and lets go what only a function that it has called for the
   last time reads. *)
val make = _prim "thunk_make" : (unit -> int) -> int _prim "susp"
val force = _prim "thunk_force" : int _prim "susp" -> int
val blackhole = _prim "thunk_blackhole" : unit -> unit
val update = _prim "thunk_self_update" : int -> unit
val seven = make (fn () => (blackhole (); update 7; 7))
val collect = _prim "rt_collect" : unit -> unit   (* (Runtime's has the program's own code reach more) *)
val sum = ref 0
fun note k = sum := !sum + k
fun count k = if k = 0 then 0 else (collect (); 1 + count (k - 1))
val late = ref (List.tabulate (3, fn i => i))   (* each read by the end of one function alone *)
val other = ref [SOME 7]
val words = ref ["one", "two"]
fun each k = (note k; note (count 2); note (length (!late)))
fun last k = (note k; note (count 1); note (case !other of [SOME m] => m | _ => 100))
fun least k = if k > 5 then k else (note k; note (count 3); size (concat (!words)))
val () = each 1
val () = each 2
val () = last 3
val () = last 4
val () = note (least 9)
val () = note (least 5)
val () = print (Int.toString (!sum) ^ " " ^ Int.toString (force seven) ^ "\n")
