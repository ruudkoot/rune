(* Fibers that wait for each other's suspensions in a ring (docs/ir.md,
   Suspensions; docs/plans/concurrent-runtime, M10): no value can come, so the
   fiber whose force closes the ring has Loop raised there, at once and
   whatever else runs, and the others by the rule of a suspension that a raise
   leaves. A fiber is busy all the while, so that a ring that nobody saw would
   be no deadlock but a program that does not end. What is printed holds in
   every order that the fibers run in. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked and Refused
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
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
val add = _prim "atomic_add" : int ref * int -> int   (* (the fibers of several workers count at once) *)
fun say s = print (s ^ "\n")
fun until f = if f () then () else (Fiber.yield (); until f)
fun forced s = Int.toString (D.force s) handle e => General.exnName e
(* what the array's elements are, sorted, each with how often *)
fun tally a =
  let
    fun put (s, []) = [(s, 1)]
      | put (s, (t, n) :: r) =
          case String.compare (s, t) of EQUAL => (t, n + 1) :: r | LESS => (s, 1) :: (t, n) :: r | GREATER => (t, n) :: put (s, r)
  in String.concatWith ", " (List.map (fn (s, n) => Int.toString n ^ " " ^ s) (Array.foldl put [] a)) end
(* n fibers, the i-th gives a's i-th element *)
fun fibers (n, f) =
  let
    val a = Array.array (n, "none")
    val over = ref 0
    val _ = List.tabulate (n, fn i => Fiber.spawn (fn () => (Array.update (a, i, f i); ignore (add (over, 1)))))
  in until (fn () => !over = n); a end

(* the first fiber's own, which it evaluates as it spawns the program's first other *)
val cell : int D.susp option ref = ref NONE
val got = ref ""
val mine : int D.susp =
  D.delay (fn () =>
    let
      val begun = ref false
      val other = D.delay (fn () => (begun := true; D.force (valOf (!cell)) + 1))
      val _ = Fiber.spawn (fn () => got := forced other)
    in until (fn () => !begun); D.force other + 1 end)
val () = cell := SOME mine
val first = forced mine
val () = until (fn () => !got <> "")
val () = say ("the first fiber: " ^ first ^ ", the other: " ^ !got)

val stop = ref false
val _ = Fiber.spawn (fn () => until (fn () => !stop))

(* a ring of n suspensions, each forced by a fiber of its own once all are under evaluation *)
fun ring (n, after) =
  let
    val cells : int D.susp option array = Array.array (n, NONE)
    val begun = ref 0
    fun next i = D.force (valOf (Array.sub (cells, (i + 1) mod n)))
    val () = Array.modifyi (fn (i, _) => SOME (D.delay (fn () => (ignore (add (begun, 1)); until (fn () => !begun = n); after (fn () => next i))))) cells
  in (fn i => valOf (Array.sub (cells, i)), begun) end
fun plain n =
  let
    val (s, _) = ring (n, fn next => next () + 1)
    val a = fibers (n, forced o s)
  in say ("a ring of " ^ Int.toString n ^ ": " ^ tally a ^ "; later: " ^ forced (s 0) ^ " " ^ forced (s (n - 1))) end
val () = List.app plain [1, 2, 3, 12]
(* five more wait for one that is in it *)
val () =
  let
    val (s, begun) = ring (3, fn next => next () + 1)
    val a = fibers (8, fn i => if i < 3 then forced (s i) else (until (fn () => !begun > 0); forced (s (i mod 2))))
  in say ("a ring of 3 and five that wait for it: " ^ tally a) end
(* every body handles it: the one that closed the ring goes on, and gives the others their values *)
val () =
  let
    val (s, _) = ring (4, fn next => next () + 1 handle e => if General.exnName e = "Loop" then 100 else raise e)
    val a = fibers (4, forced o s)
  in say ("handled: " ^ tally a) end
(* no ring: a chain, each waiting for the one before, whose first waits for something else; the last comes first and
   the first comes first *)
fun chain (n, order) =
  let
    val w : int Fiber.wait option ref = ref NONE
    val cells : int D.susp option array = Array.array (n, NONE)
    val begun = ref 0
    val turn = ref 0
    fun body 0 () = (ignore (add (begun, 1)); until (fn () => !begun = n); let val w' = Fiber.wait () in w := SOME w'; Fiber.park w' end)
      | body i () = (ignore (add (begun, 1)); until (fn () => !begun = n andalso !turn = order i); turn := !turn + 1;
                     D.force (valOf (Array.sub (cells, i - 1))) + 1)
    val () = Array.modifyi (fn (i, _) => SOME (D.delay (body i))) cells
    val _ = Fiber.spawn (fn () => (until (fn () => !turn = n - 1 andalso isSome (!w)); ignore (Fiber.unpark (valOf (!w), 1))))
  in tally (fibers (n, fn i => if forced (valOf (Array.sub (cells, i))) = Int.toString (i + 1) then "right" else "wrong")) end
val () = say ("a chain of 12: from its first on " ^ chain (12, fn i => i - 1) ^ ", from its last on " ^ chain (12, fn i => 11 - i))
val () = stop := true
