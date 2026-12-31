(* The program of the test vm-files/hook: the debugger's primitives, its hook
   called at a raise. One that raises an exception of its own takes the place
   of what it was called at, and the next stop calls it again. *)
exception Escaped
exception Mine
val dbgHook = _prim "rt_debug_hook" : (int -> unit) -> bool
val dbgMode = _prim "rt_debug_mode" : int -> int
val mark = _prim "rt_raise_mark" : int -> int
val calls = ref 0
val escapes = ref true
fun hook (_ : int) = (calls := !calls + 1; if !escapes then raise Escaped else ())
fun user x = if x > 40 then raise Mine else x + 1
val held = ref (fn (x : int) => x)
val () = held := user   (* so that a call of what it holds is one *)
val _ = dbgHook hook
val _ = dbgMode 3   (* at every raise *)
fun try () = (ignore (mark ~1); ignore (!held 41); "nothing") handle Escaped => "escaped" | Mine => "mine"
fun say s = print (s ^ ", " ^ Int.toString (!calls) ^ (if !calls = 1 then " call\n" else " calls\n"))
val () = say (try ())
val () = escapes := false
val () = say (try ())
val () = say (try ())
