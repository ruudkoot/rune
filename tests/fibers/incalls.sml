(* Suspensions that go under evaluation, each forced by one fiber while
   another evaluates it, inside a callback from C: the fiber cannot wait
   there, and its worker asks for the value again and again until it is there
   (runtime/fiber.c, Suspensions among several workers), in each step that the
   evaluator's update takes. The bodies are of a length that differs, so that
   they end at any moment of the other's. A build without the foreign
   functions, or without a libc.so.6, forces them outside a callback. *)
structure Fiber =
struct
  exception Blocked
  fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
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
val add = _prim "atomic_add" : int ref * int -> int
val get = _prim "atomic_get" : int ref -> int
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
(* f done in a comparison of C's qsort *)
val libc = if RuneForeign.available () then SOME (RuneForeign.openLibrary "libc.so.6") handle _ => NONE else NONE
fun called f =
  case libc of
    NONE => f ()
  | SOME libc =>
      let
        open RuneForeign
        val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
        val callback = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (f (); Signed 0)}
        val space = allocate 0w8
        val () = write (space, 0w0, word32 1 ^ word32 2)
      in ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME callback)])) end
val rounds = 200 and n = 40
fun spin 0 = 0 | spin k = spin (k - 1)
val begun = ref 0
val s = Vector.tabulate (rounds, fn r => Vector.tabulate (n, fn i => D.delay (fn () => (ignore (add (begun, 1)); spin (300 + (i * 37 + r) mod 200) + i))))
(* the other begins a round as the callback says so, and the callback comes after it once it evaluates the first *)
val turn = ref 0 and right = ref 0 and over = ref 0
fun until (r, k, 0) = (Fiber.yield (); until (r, k, 200))
  | until (r, k, j) = if get r >= k then () else until (r, k, j - 1)
(* in the callback, which gives nobody else the worker: for so many looks, since one worker alone would look for ever *)
fun soon (_, _, 0) = ()
  | soon (r, k, j) = if get r >= k then () else soon (r, k, j - 1)
fun all v = Vector.foldli (fn (i, x, ok) => if D.force x = i then ok + 1 else ok) 0 v
val _ = Fiber.spawn (fn () => (Vector.appi (fn (r, v) => (until (turn, r + 1, 200); ignore (add (right, all v)))) s; ignore (add (over, 1))))
val () = called (fn () => Vector.app (fn v => (ignore (add (turn, 1)); soon (begun, n * (get turn - 1) + 1, 20000); ignore (add (right, all v)))) s)
val () = until (over, 1, 200)
val () = print (Int.toString (get right) ^ " of " ^ Int.toString (2 * rounds * n) ^ "\n")
