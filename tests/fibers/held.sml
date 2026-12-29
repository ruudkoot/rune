(* Lazy ML's suspensions, which do not go under evaluation, each run by a
   fiber that gives way while a cycle of the low-pause collector marks, and
   forced by another, whose name takes the place of the suspension's code
   (runtime/fiber.c, waits). Each one's code reads a global that nothing else
   reads, once the cycle is over: where the cycle had begun and had not come to
   the suspension, only what the wait tells the collector keeps that global.
   Each round has one allocation more before it than the last, so that some
   of them fall there, whatever the cycle's steps are. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val ready = 1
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
fun cells (0, l) = length l | cells (n, l) = cells (n - 1, n :: l)
val g0 = ref 1 val s0 = L.delay (fn () => (Fiber.yield (); !g0))
val g1 = ref 2 val s1 = L.delay (fn () => (Fiber.yield (); !g1))
val g2 = ref 4 val s2 = L.delay (fn () => (Fiber.yield (); !g2))
val g3 = ref 8 val s3 = L.delay (fn () => (Fiber.yield (); !g3))
val g4 = ref 16 val s4 = L.delay (fn () => (Fiber.yield (); !g4))
val g5 = ref 32 val s5 = L.delay (fn () => (Fiber.yield (); !g5))
val g6 = ref 64 val s6 = L.delay (fn () => (Fiber.yield (); !g6))
val g7 = ref 128 val s7 = L.delay (fn () => (Fiber.yield (); !g7))
val g8 = ref 256 val s8 = L.delay (fn () => (Fiber.yield (); !g8))
val g9 = ref 512 val s9 = L.delay (fn () => (Fiber.yield (); !g9))
val g10 = ref 1024 val s10 = L.delay (fn () => (Fiber.yield (); !g10))
val g11 = ref 2048 val s11 = L.delay (fn () => (Fiber.yield (); !g11))
val g12 = ref 4096 val s12 = L.delay (fn () => (Fiber.yield (); !g12))
val g13 = ref 8192 val s13 = L.delay (fn () => (Fiber.yield (); !g13))
val g14 = ref 16384 val s14 = L.delay (fn () => (Fiber.yield (); !g14))
val g15 = ref 32768 val s15 = L.delay (fn () => (Fiber.yield (); !g15))
val left = ref [s0, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10, s11, s12, s13, s14, s15]
val got = Array.array (32, ~1) and made = ref 0
fun round k =
  case !left of
    [] => ()
  | s :: rest =>
      let
        fun forces i () = Array.update (got, 2 * k + i, L.force s)
      in
        left := rest;
        made := !made + cells (k, []);
        ignore (Fiber.spawn (forces 0));
        ignore (Fiber.spawn (forces 1));
        Fiber.yield ();
        made := !made + cells (100, []);
        Fiber.drain ();
        round (k + 1)
      end
val () = round 0
val () = print (Int.toString (Array.foldl (fn (v, n) => if v < 0 then n else n + 1) 0 got) ^ " forced, sum " ^ Int.toString (Array.foldl op + 0 got) ^ ", cells " ^ Int.toString (!made) ^ "\n")
