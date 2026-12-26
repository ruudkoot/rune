(* Suspensions of a graph forced by many fibers at once, where a fiber may
   give way at any call or jump back: on bin/runevm-turns, whose fibers do
   (runtime/fiber.h, fiber_turn), and on runevm, where the bodies give way
   by themselves now and then. What is printed is what holds in every order
   of the turns: each body runs once and each fiber reads the same values;
   of a suspension whose body raises, one fiber has the exception and every
   other Loop. *)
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
val n = 60
val fibers = 12
fun churn (0, acc) = acc | churn (k, acc) = churn (k - 1, k :: acc)
(* suspension i forces some of those below it, and makes calls, jumps back and objects as it goes *)
val ran = Array.array (n, 0)
val nodes : int D.susp vector ref = ref (Vector.fromList [])
fun node i = D.force (Vector.sub (!nodes, i))
fun body i =
  let
    val () = Array.update (ran, i, Array.sub (ran, i) + 1)
    fun go (k, s) = if k >= i then s else go (k + 1 + (i * 7 + k) mod 5, s + node k mod 1000 + length (churn (k mod 7, [])))
    val s = go (0, i)
    val () = if i mod 9 = 0 then Fiber.yield () else ()
  in s + length (churn (20, [])) end
val () = nodes := Vector.tabulate (n, fn i => D.delay (fn () => body i))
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
(* those that raise *)
val m = 40
val began = ref 0
val bad = Vector.tabulate (m, fn i => D.delay (fn () => (began := !began + 1; if length (churn (i, [])) = i then raise Boom i else i)))
val booms = ref 0
val loops = ref 0
val others = ref 0
fun count f =
  let
    fun one i = (ignore (D.force (Vector.sub (bad, i))); others := !others + 1)
                handle Boom _ => booms := !booms + 1 | e => if General.exnName e = "Loop" then loops := !loops + 1 else others := !others + 1
    fun go 0 = () | go k = (one ((k * (2 * f + 1)) mod m); go (k - 1))
  in go m end
val _ = List.tabulate (fibers, fn f => Fiber.spawn (fn () => count f))
val () = Fiber.drain ()
val () = print ("raised: began " ^ Int.toString (!began) ^ ", left " ^ Int.toString (!booms) ^ ", " ^ (if !booms + !loops = m * fibers then "every other force a loop" else "wrong") ^ "\n")
(* selectors: the fields of pairs that others may be evaluating *)
val mark = _prim "thunk_selector" : int D.susp * (int * int) D.susp * int -> unit
val pairs = ref 0
val sums = ref 0
fun selects (g : int) =
  let
    val p = D.delay (fn () => (pairs := !pairs + 1; let val l = churn (30, []) in (g, length l) end))
    val a = D.make (fn () => let val q = p val () = D.blackhole () val v = #1 (D.force q) val () = D.update v in v end)
    val b = D.make (fn () => let val q = p val () = D.blackhole () val v = #2 (D.force q) val () = D.update v in v end)
    val () = (mark (a, p, 0); mark (b, p, 1))
  in List.app (fn s => ignore (Fiber.spawn (fn () => sums := (let val v = D.force s in !sums + v end)))) [a, b, a, b] end
val () = List.app selects [1, 2, 3, 4, 5, 6, 7, 8]
val () = Fiber.drain ()
val () = print ("selectors: the pairs' bodies ran " ^ Int.toString (!pairs) ^ ", the fields' sum " ^ Int.toString (!sums) ^ "\n")
