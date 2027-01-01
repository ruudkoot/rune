(* Fibers that compute until another has done something, and never say that
   another may run: each has its turn all the same, its own ending at a poll
   (docs/runtime.md, Turns). They wait in the ways that a program polls: a jump
   back, a tail call of a function that is not known, a call and its return,
   the force of a suspension, and a tail call of a partial application; two in
   loops that do nothing else but allocate, or compute with reals. Without
   turns that end so the program never ends. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
exception Blocked
fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
type 'a susp = 'a _prim "susp"
val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
val force = _prim "thunk_force" : 'a susp -> 'a
val update = _prim "thunk_self_update" : 'a -> unit
fun delay f = make (fn () => let val v = f () val () = update v in v end)
val stage = ref 0
val turns = ref 0
fun reached n = (turns := !turns + 1; stage := Int.max (!stage, n))
fun loops n = while !stage < n do ()
fun jumps n =
  let
    val next : (int -> unit) ref = ref ignore
    fun look k = if !stage < n then !next (k + 1) else ()
  in next := look; look 0 end
fun calls n =
  let fun down k = if k = 0 then !stage else Int.max (!stage, down (k - 1))
  in if down 5 < n then calls n else () end
fun forces n = if force (delay (fn () => !stage)) < n then forces n else ()
(* nothing but applications, and not for ever: what tells that no turn ends *)
fun applies n =
  let
    val next : (int -> unit) ref = ref ignore
    fun look m k =
      if k = 100000000 then print "none had its turn\n"
      else if !stage < m then !next (k + 1) else ()
    val made : (int -> int -> unit) ref = ref look
  in next := !made n; !next 0 end
(* an allocation in every pass, and not for ever: what tells that no turn ends *)
fun makes n =
  let
    fun go (l, 0) = print "none had its turn\n"
      | go (l, k) = if !stage < n then go (case l of _ :: b :: _ => [b] | _ => !stage :: l, k - 1) else ()
  in go ([], 100000000) end
fun reals n = let fun go x = if !stage < n then go (x * 0.5 + 1.0) else () in go 1.0 end
val ways = [loops, jumps, calls, forces, applies]
(* the last is ready first, and waits for those behind it *)
fun each (_, []) = ()
  | each (k, wait :: rest) = (each (k + 1, rest); spawn (fn () => (wait k; reached (k + 1))))
(* twice, the second time by those that wait in the other ways *)
val () = each (1, ways @ [makes, reals])
val () = reached 1
val () = loops 8
val () = each (8, ways @ List.rev ways)
val () = calls 18
(* a program that no other could take the place of goes on as it was, with its turns *)
val () = Posix.Process.exec ("no/such/program", ["program"]) handle OS.SysErr _ => ()
val () = each (18, ways)
val () = loops 23
val () = print ("each had its turn: " ^ Int.toString (!turns) ^ ", " ^ Int.toString (!stage) ^ "\n")
