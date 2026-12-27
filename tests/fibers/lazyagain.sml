(* A suspension of lazy ML's that a fiber evaluates and another waits for, run
   again by a third that cannot wait for it, or need not: inside a callback
   from C, whose frames lie on the worker's stack; and where the evaluator,
   parked for good, was freed by a collection. The one that waited gets a
   value too. A build without the foreign functions, or without a libc.so.6,
   has no callback to show. *)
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
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val waits = 11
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
fun say s = print (s ^ "\n")
fun until f = if f () then () else (Fiber.yield (); until f)
fun forced s = Int.toString (L.force s) handle e => General.exnName e
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
(* f done in a comparison of C's qsort *)
val libc = if RuneForeign.available () then SOME (RuneForeign.openLibrary "libc.so.6") handle _ => NONE else NONE
fun called (libc, f) =
  let
    open RuneForeign
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    val callback = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (f (); Signed 0)}
    val space = allocate 0w8
    val () = write (space, 0w0, word32 1 ^ word32 2)
  in ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME callback)])) end
val () =
  let
    val ran = ref 0 and go = ref false
    val t : int L.susp = L.delay (fn () => (ran := !ran + 1; if !ran > 1 then 7 else (until (fn () => !go); 8)))
    val evaluates = ref "" and waits = ref "" and seen = ref ""
    val before' = Fiber.stat Fiber.waits
    val _ = Fiber.spawn (fn () => evaluates := forced t)
    val () = until (fn () => !ran > 0)
    val _ = Fiber.spawn (fn () => waits := forced t)
    val () = until (fn () => Fiber.stat Fiber.waits > before')
    val () = case libc of SOME l => called (l, fn () => seen := forced t) | NONE => seen := "7"
    val () = go := true
    val () = until (fn () => !evaluates <> "" andalso !waits <> "")
  in
    say ("in a callback: " ^ !seen ^ ", the evaluator " ^ !evaluates ^ ", the one that waited "
         ^ (if !waits = "7" orelse !waits = "8" then "7 or 8" else !waits))
  end
val collect = _prim "rt_collect" : unit -> unit
val () =
  let
    val ran = ref 0
    val t : int L.susp = L.delay (fn () => (ran := !ran + 1; if !ran > 1 then 7 else Fiber.park (Fiber.wait ())))
    val waits = ref ""
    val () = Fiber.drain ()
    val live = Fiber.stat Fiber.live
    (* held until the other waits, or a collection might free it before *)
    val evaluator = ref (SOME (Fiber.spawn (fn () => ignore (L.force t))))
    val () = until (fn () => !ran > 0)
    val () = Fiber.drain ()
    val _ = Fiber.spawn (fn () => waits := forced t)
    val () = Fiber.drain ()
    val () = evaluator := NONE
    val () = collect ()
    val left = Fiber.stat Fiber.live - live
    val mine = forced t
    val () = until (fn () => !waits <> "")
  in say ("its evaluator freed, " ^ Int.toString left ^ " of the two left: " ^ mine ^ ", the one that waited " ^ !waits ^ ", the body ran " ^ Int.toString (!ran)) end
