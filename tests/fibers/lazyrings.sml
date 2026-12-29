(* A ring of fibers that wait for each other's suspensions (rings.sml), of
   lazy ML's, which do not go under evaluation: forced from inside one runs
   again (lazy.sml), and so it does in the fiber whose force closes a ring, as
   if one fiber had forced them all. A fiber is busy from the second ring on.
   What is printed holds in every order that the fibers run in. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
end
structure L =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val v = f () val () = update v in v end)
  (* Haskell's *)
  fun once f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val add = _prim "atomic_add" : int ref * int -> int   (* (the fibers of several workers count at once) *)
fun say s = print (s ^ "\n")
fun until f = if f () then () else (Fiber.yield (); until f)
fun showl l = String.concatWith "," (List.map Int.toString l)
fun sorted [] = []
  | sorted (x :: r) = let val (a, b) = List.partition (fn y => y < x) r in sorted a @ x :: sorted b end
(* n of them, the i-th's body forcing the next the first time that it runs; alone, or each in a fiber of its own once
   all run, the first in this one, so that where nobody else is busy a ring that nobody saw is a deadlock *)
fun ring (n, alone) =
  let
    val cells : int list L.susp option array = Array.array (n, NONE)
    val ran = Array.array (n, 0)
    fun total () = Array.foldl op + 0 ran
    fun begun () = Array.foldl (fn (k, m) => if k > 0 then m + 1 else m) 0 ran = n
    fun cell i = valOf (Array.sub (cells, i mod n))
    fun body i () =
      (Array.update (ran, i, Array.sub (ran, i) + 1);
       if Array.sub (ran, i) > 1 then [i] else (if alone then () else until begun; i :: L.force (cell (i + 1))))
    val () = Array.modifyi (fn (i, _) => SOME (L.delay (body i))) cells
    val lengths = Array.array (n, 0)
    val over = ref 0
    fun force i = (Array.update (lengths, i, length (L.force (cell i))); ignore (add (over, 1)))
  in
    if alone then ignore (List.tabulate (n, force)) else (ignore (List.tabulate (n - 1, fn i => Fiber.spawn (fn () => force (i + 1)))); force 0; until (fn () => !over = n));
    "the bodies ran " ^ Int.toString (total ()) ^ " times and gave lists of " ^ showl (sorted (Array.foldr op :: [] lengths))
  end
fun both n =
  (say (Int.toString n ^ " in one fiber: " ^ ring (n, true)); say (Int.toString n ^ " in a ring: " ^ ring (n, false)))
val () = both 2
val stop = ref false
val _ = Fiber.spawn (fn () => until (fn () => !stop))
val () = List.app both [3, 8]
(* a ring of one of each kind: Haskell's is under evaluation, so where the other's body closes the ring it is Loop
   there, which leaves that one to run again *)
val () =
  let
    val a : int L.susp option ref = ref NONE
    val b : int L.susp option ref = ref NONE
    val begun = ref 0
    val ran = ref 0
    fun all () = (ignore (add (begun, 1)); until (fn () => !begun >= 2))
    val () = a := SOME (L.once (fn () => (all (); L.force (valOf (!b)) + 1)))
    val () = b := SOME (L.delay (fn () => (ran := !ran + 1; if !ran > 1 then 7 else (all (); L.force (valOf (!a)) + 10))))
    val ra = ref "" and rb = ref ""
    fun forced s = Int.toString (L.force s) handle e => General.exnName e
    val _ = Fiber.spawn (fn () => ra := forced (valOf (!a)))
    val _ = Fiber.spawn (fn () => rb := forced (valOf (!b)))
    val () = until (fn () => !ra <> "" andalso !rb <> "")
  in say ("one of each: " ^ !ra ^ ", and " ^ (if !rb = "Loop" orelse !rb = "18" then "Loop or 18" else !rb)) end
val () = stop := true
