(* A suspension that a raise leaves while another fiber waits for it, though
   nobody forces it later, which would tell the one that waits as well: who
   waits goes on, with Loop where the suspension is claimed, as lazy code's
   are, and running its code again where it is lazy ML's. The code goes on only
   when somebody waits, so that what is printed holds in every order of the
   turns. The raise is made in a function that the code calls, and its handler
   is of one that forces nothing itself: both have native code, where one that
   names a suspension's primitive has none (docs/native.md). *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val waits = 11
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
type 'a susp = 'a _prim "susp"
val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
val force = _prim "thunk_force" : 'a susp -> 'a
val blackhole = _prim "thunk_blackhole" : unit -> unit
val update = _prim "thunk_self_update" : 'a -> unit
fun claimed f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
fun held f = make (fn () => let val v = f () val () = update v in v end)

exception Boom
val none = Array.fromList [1]
(* n calls down, and what raises there *)
fun fails (0, by) = (case by of 0 => raise Boom | 1 => valOf Int.maxInt + by | _ => Array.sub (none, by))
  | fails (n, by) = fails (n - 1, by) + n
(* n calls down as well *)
fun forced (0, s) = force s
  | forced (n, s) = forced (n - 1, s) + n
fun waited since = if Fiber.stat Fiber.waits > since then () else (Fiber.yield (); waited since)

fun one (what, suspends, by) =
  let
    val since = Fiber.stat Fiber.waits
    val ran = ref 0
    val s = suspends (fn () => (ran := !ran + 1; if !ran = 1 then (waited since; fails (3, by)) else 10 * !ran))
    val exception' = ref "" and other = ref "one waits for ever"
    fun says "20" = other := "20" | says "Loop" = other := "Loop" | says t = exception' := !exception' ^ t
    fun reads () = says (Int.toString (forced (3, s) - 6) handle e => General.exnName e)
    val _ = Fiber.spawn reads
    val _ = Fiber.spawn reads
    val () = Fiber.drain ()
  in
    print (what ^ ": " ^ !exception' ^ ", " ^ !other ^ "; the code ran " ^ Int.toString (!ran) ^ "\n")
  end
val () = List.app (fn by => (one ("claimed", claimed, by); one ("held", held, by))) [0, 1, 2]
val () = print (Int.toString (Fiber.stat Fiber.live) ^ " fiber is left\n")
