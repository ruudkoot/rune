(* A force in a function that C calls back waits in place where another fiber
   evaluates the suspension, and one that never ends is the user's to stop: the
   interrupt, which is held back until C has returned (docs/ffi/callbacks.md),
   ends the wait with Loop and is raised after it. The evaluator sends it, once
   the callback has begun. On one worker the force is Loop at once, and the
   interrupt comes behind. A build without the foreign functions, or without a
   libc.so.6, has no callback to show. *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
fun until f = if f () then () else (Fiber.yield (); until f)
val libc = if RuneForeign.available () then SOME (RuneForeign.openLibrary "libc.so.6") handle _ => NONE else NONE
fun called (l, f) =
  let
    open RuneForeign
    val sort = prepare {symbol = symbol (l, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    val space = allocate 0w8
    val () = write (space, 0w0, "bbbbaaaa")
    val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (f (); Signed 0)}
  in ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)])) end
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
val catches = Runtime.catchInterrupt ()
val inside = Atomic.new false and over = Atomic.new false
val began = Atomic.new false
val s = D.delay (fn () =>
  (Atomic.set (began, true); until (fn () => Atomic.get inside);
   ignore (spawn ("/bin/sh", ["sh", "-c", "kill -INT $PPID"], [], 0, [~1, ~1, ~1])); until (fn () => Atomic.get over); 8))
val evaluates = ref ""
val _ = Fiber.spawn (fn () => evaluates := (Int.toString (D.force s) handle e => General.exnName e))
val () = until (fn () => Atomic.get began)
val seen = ref "Loop"
val ends =
  ((case libc of
      SOME l => called (l, fn () => (Atomic.set (inside, true); seen := (Int.toString (D.force s) handle e => General.exnName e)))
    | NONE => Atomic.set (inside, true));
   until (fn () => false); "WRONG")
  handle SML90.Interrupt => "interrupted"
val () = Atomic.set (over, true)
val () = until (fn () => !evaluates <> "")
val () = print ("catches: " ^ Bool.toString catches ^ "; in the callback " ^ !seen ^ ", and then " ^ ends ^ "; the evaluator " ^ !evaluates ^ "\n")
