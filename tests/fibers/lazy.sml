(* Lazy ML's suspensions, which never go under evaluation (docs/ir.md,
   Suspensions; the haskell98 roadmap's D57), forced by more than one fiber
   (D55): the fiber that runs one's code as it gives the worker away holds
   it, and another that forces it waits for its value, so that the body runs
   once; forced from inside by its own fiber it runs again, as in a program
   of one fiber; and where a raise leaves the body, one of those that wait
   runs it again, as a later force does. *)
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
val out : string list ref = ref []
fun say s = out := s :: !out
fun showl l = String.concatWith "," (List.map Int.toString l)
fun forced s = showl (L.force s) handle Boom n => "Boom " ^ Int.toString n | e => "raised " ^ General.exnName e
fun drained f = (Fiber.drain (); f ())
fun waited () = Int.toString (Fiber.stat Fiber.waits)
fun churn (0, acc) = acc | churn (n, acc) = churn (n - 1, n :: acc)
fun spin n = let fun go (0, s) = s | go (i, s) = go (i - 1, s + length (churn (300, []))) in ignore (go (n, 0)) end
(* four fibers; the body gives way *)
val runs = ref 0
val t1 = L.delay (fn () => (runs := !runs + 1; Fiber.yield (); spin 3; Fiber.yield (); [!runs, 2]))
val rs = Array.array (4, "none")
fun all a = String.concatWith " " (Array.foldr op :: [] a)
val _ = List.tabulate (4, fn i => Fiber.spawn (fn () => Array.update (rs, i, forced t1)))
val () = drained (fn () => say ("four: " ^ all rs ^ ", the body ran " ^ Int.toString (!runs) ^ ", waited " ^ waited ()))
(* the body raises the first two times it runs, each time after it gave way *)
val runs2 = ref 0
val t2 = L.delay (fn () => (runs2 := !runs2 + 1; Fiber.yield (); if !runs2 < 3 then raise Boom (!runs2) else [!runs2]))
val rs2 = Array.array (5, "none")
val _ = List.tabulate (5, fn i => Fiber.spawn (fn () => Array.update (rs2, i, forced t2)))
val () = drained (fn () => say ("raises twice: " ^ all rs2 ^ ", the body ran " ^ Int.toString (!runs2) ^ ", waited " ^ waited ()))
(* forced from inside, while two wait: the inner run gives them its value, and the outer, which updates again,
   the later forces its own (tests/thunks/k_outlive.sml) *)
val cell : int list L.susp option ref = ref NONE
val runs3 = ref 0
val keep = ref ([] : int list)
val t3 =
  L.make (fn () =>
    let
      val v =
        (runs3 := !runs3 + 1;
         Fiber.yield ();
         if !runs3 = 1 then
           let val inner = L.force (valOf (!cell))
           in keep := inner; Fiber.yield (); spin 4; 100 :: inner end
         else [7, 8])
      val () = L.update v
    in v end)
val () = cell := SOME t3
val rs3 = Array.array (3, "none")
val _ = List.tabulate (3, fn i => Fiber.spawn (fn () => Array.update (rs3, i, forced t3)))
val () = drained (fn () => say ("from inside: " ^ all rs3 ^ ", later " ^ forced t3 ^ ", kept " ^ showl (!keep) ^ ", the body ran " ^ Int.toString (!runs3)
                                ^ ", waited " ^ waited ()))
(* a suspension of a suspension, the outer's body and the inner's each giving way *)
val runs4 = ref 0
val t4 : int list L.susp L.susp =
  L.delay (fn () => (Fiber.yield (); runs4 := !runs4 + 1; L.delay (fn () => (Fiber.yield (); runs4 := !runs4 + 10; [5]))))
val rs4 = Array.array (3, "none")
val _ = List.tabulate (3, fn i => Fiber.spawn (fn () => Array.update (rs4, i, forced (L.force t4))))
val () = drained (fn () => say ("two deep: " ^ all rs4 ^ ", the bodies ran " ^ Int.toString (!runs4) ^ ", waited " ^ waited ()))
(* held where its fiber gave way, and the body then left by a raise with nobody waiting: the next force runs it *)
val runs5 = ref 0
val t5 = L.delay (fn () => (runs5 := !runs5 + 1; Fiber.yield (); if !runs5 = 1 then raise Boom 5 else [55]))
val r5 = ref "none"
val _ = Fiber.spawn (fn () => r5 := forced t5)
val () = drained (fn () => say ("left: " ^ !r5 ^ ", then " ^ forced t5 ^ ", live " ^ Int.toString (Fiber.stat Fiber.live)))
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!out))
