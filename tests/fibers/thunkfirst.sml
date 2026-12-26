(* Suspensions that went under evaluation before the program's first spawn,
   when a suspension did not say who evaluates it (docs/ir.md, Suspensions):
   evaluates, the program evaluates one as it spawns, and a fiber that
   forces it waits for the program and gets the value; raises, the same, and
   the body raises: Loop to the fiber that waits, as to every later force;
   left, one was left by a raise before the spawn: Loop at once, since it is
   nobody's to wait for; ring, two fibers wait for each other's: no fiber can
   run, and the program ends so. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  fun park () = (_prim "fiber_park" : exn -> unit) Blocked
  val unpark : fiber * unit -> bool = _prim "fiber_unpark" : unit ref * unit -> bool
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val collected = 4 val waits = 10
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
exception Boom of int
val arg = case CommandLine.arguments () of [a] => a | _ => ""
fun forced s = Int.toString (D.force s) handle Boom n => "Boom " ^ Int.toString n | e => "raised " ^ General.exnName e
fun left () =
  let
    val t : int D.susp = D.delay (fn () => raise Boom 1)
    val a = forced t
    val r = ref "none"
    val _ = Fiber.spawn (fn () => r := forced t)
    val () = Fiber.drain ()
  in print ("left: " ^ a ^ ", " ^ !r ^ "; later: " ^ forced t ^ "\n") end
fun evaluates raises =
  let
    val cell : int D.susp option ref = ref NONE
    val r = ref "none"
    val outer : int D.susp option ref = ref NONE
    val r' = ref "none"
    val t : int D.susp =
      D.delay (fn () => (ignore (Fiber.spawn (fn () => r := forced (valOf (!cell))));
                         ignore (Fiber.spawn (fn () => r' := forced (valOf (!outer))));
                         Fiber.yield (); Fiber.yield ();
                         if raises then raise Boom 3 else 9))
    (* one evaluation below another as the first fiber is spawned *)
    val o' : int D.susp = D.delay (fn () => D.force t + 1)
    val () = (cell := SOME t; outer := SOME o')
    val v = forced o'
    val () = Fiber.drain ()
  in print ("evaluates: " ^ v ^ ", " ^ !r ^ " " ^ !r' ^ "; later: " ^ forced t ^ " " ^ forced o' ^ "\n") end
fun ring () =
  let
    val cell : int D.susp option ref = ref NONE
    val a : int D.susp = D.delay (fn () => (Fiber.yield (); D.force (valOf (!cell)) + 1))
    val b : int D.susp = D.delay (fn () => (Fiber.yield (); D.force a + 1))
    val () = cell := SOME b
    val _ = Fiber.spawn (fn () => print (forced a))
    val _ = Fiber.spawn (fn () => print (forced b))
    val () = Fiber.drain ()
  in print ("a ring: " ^ Int.toString (Fiber.stat Fiber.live) ^ " fibers\n"); print (forced a) end
val () = case arg of "left" => left () | "raises" => evaluates true | "ring" => ring () | _ => evaluates false
