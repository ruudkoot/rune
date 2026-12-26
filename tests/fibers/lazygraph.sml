(* Lazy ML's suspensions of a graph forced by many fibers at once, where a fiber may
   give way at any call or jump back: on bin/runevm-turns, whose fibers do
   (runtime/fiber.h, fiber_turn), and on runevm, where the bodies give way
   by themselves now and then. What is printed is what holds in every order
   of the turns: each body runs once and each fiber reads the same values;
   and a body that raises three times runs four, three fibers having the
   exception and the others its value. *)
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
structure L =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val v = f () val () = update v in v end)
end
exception Boom of int
val n = 60
val fibers = 12
fun churn (0, acc) = acc | churn (k, acc) = churn (k - 1, k :: acc)
(* suspension i forces some of those below it, and makes calls, jumps back and objects as it goes *)
val ran = Array.array (n, 0)
val nodes : int L.susp vector ref = ref (Vector.fromList [])
fun node i = L.force (Vector.sub (!nodes, i))
fun body i =
  let
    val () = Array.update (ran, i, Array.sub (ran, i) + 1)
    fun go (k, s) = if k >= i then s else go (k + 1 + (i * 7 + k) mod 5, s + node k mod 1000 + length (churn (k mod 7, [])))
    val s = go (0, i)
    val () = if i mod 9 = 0 then Fiber.yield () else ()
  in s + length (churn (20, [])) end
val () = nodes := Vector.tabulate (n, fn i => L.delay (fn () => body i))
(* what they are, made by one fiber of plain calls *)
val plain = Array.array (n, 0)
val () = Array.modifyi (fn (i, _) =>
           let fun go (k, s) = if k >= i then s else go (k + 1 + (i * 7 + k) mod 5, s + Array.sub (plain, k) mod 1000 + k mod 7)
           in go (0, i) + 20 end) plain
val right = ref 0
fun reads f =
  let
    fun go 0 = true
      | go k = let val i = (k * (2 * f + 1) + f) mod n in node i = Array.sub (plain, i) andalso go (k - 1) end
  in if go n then right := !right + 1 else () end
val _ = List.tabulate (fibers, fn f => Fiber.spawn (fn () => reads f))
val () = Fiber.drain ()
val () = print (Int.toString (!right) ^ " of " ^ Int.toString fibers ^ " fibers read every value; the bodies ran "
                ^ Int.toString (Array.foldl op+ 0 ran) ^ " times for " ^ Int.toString n ^ " suspensions\n")
val m = 40
val times = Array.array (m, 0)
val bad = Vector.tabulate (m, fn i => L.delay (fn () =>
            (Array.update (times, i, Array.sub (times, i) + 1);
             if length (churn (i, [])) = i andalso Array.sub (times, i) < 4 then raise Boom i else i)))
val booms = ref 0
val values = ref 0
fun count f =
  let
    fun one i = if L.force (Vector.sub (bad, i)) = i then values := !values + 1 else ()
    fun go 0 = () | go k = (one ((k * (2 * f + 1)) mod m) handle Boom _ => booms := !booms + 1; go (k - 1))
  in go m end
val _ = List.tabulate (fibers, fn f => Fiber.spawn (fn () => count f))
val () = Fiber.drain ()
val () = print ("raised: the bodies ran " ^ Int.toString (Array.foldl op+ 0 times) ^ ", left " ^ Int.toString (!booms) ^ ", " ^ Int.toString (!values) ^ " values\n")
