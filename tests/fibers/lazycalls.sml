(* Suspensions forced in a function that C calls back, where no fiber can wait
   (docs/runtime.md, In C), while others force them. First in a program with
   suspensions of lazy ML's too, whose BLACKHOLE takes the scheduler's lock: a
   force there of one whose code is about to say BLACKHOLE is not another run
   of it. Then one whose code comes to call C itself, which waits for the call
   that the callback is in, and one whose code waits for what this fiber is to
   give it, when nobody else is left to: neither would go on, so the force
   raises Loop, as where one worker finds it under evaluation. A build without
   the foreign functions, or without a libc.so.6, forces the first in place,
   and has no Loop to show. *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
  (* lazy ML's *)
  fun again f = make (fn () => let val v = f () val () = update v in v end)
end
fun say s = print (s ^ "\n")
val add = _prim "atomic_add" : int ref * int -> int
fun count1 r = ignore (add (r, 1))
val libc = if RuneForeign.available () then SOME (RuneForeign.openLibrary "libc.so.6") handle _ => NONE else NONE
fun until f = if f () then () else (Fiber.yield (); until f)
fun churn (0, acc) = acc | churn (k, acc) = churn (k - 1, k :: acc)

(* f done in a comparison of C's qsort *)
val called =
  case libc of
    NONE => (fn f => f ())
  | SOME l =>
      let
        open RuneForeign
        val sort = prepare {symbol = symbol (l, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
        val space = allocate 0w8
        val () = write (space, 0w0, "bbbbaaaa")
        val todo = ref (fn () => ())
        val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (!todo (); Signed 0)}
      in fn f => (todo := f; ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)]))) end

val rounds = 400 and others = 3
val () =
  let
    val ran = ref 0 and right = ref 0 and lazily = ref 0
    val fresh = fn r => D.delay (fn () => (count1 ran; r + length (churn (r mod 20, [])) - r mod 20))
    val round = Atomic.new ~1 and over = Atomic.new 0
    val s = Vector.tabulate (rounds, fresh)
    val l = D.again (fn () => (count1 lazily; 5))
    fun one r = if D.force (Vector.sub (s, r)) = r then count1 right else ()
    fun other () =
      let
        fun go r =
          if r = rounds then ()
          else (until (fn () => Atomic.get round >= r); one r; ignore (Atomic.fetchAdd (over, 1)); go (r + 1))
      in go 0 end
    val () = List.app (fn _ => ignore (Fiber.spawn other)) (List.tabulate (others, fn i => i))
    fun go r =
      if r = rounds then ()
      else (called (fn () => (Atomic.set (round, r); one r)); until (fn () => Atomic.get over = (r + 1) * others); go (r + 1))
    val () = go 0
  in
    say (Int.toString (!ran) ^ " bodies, " ^ Int.toString (!right) ^ " values; and lazy ML's " ^ Int.toString (D.force l + D.force l) ^ ", "
         ^ Int.toString (!lazily) ^ " body")
  end

val () =
  let
    val began = Atomic.new false and inside = Atomic.new false
    val s = D.delay (fn () => (Atomic.set (began, true); until (fn () => Atomic.get inside); called (fn () => ()); 8))
    val seen = ref "Loop" and evaluates = ref ""
    fun forced () = Int.toString (D.force s) handle e => General.exnName e
    val f = Fiber.spawn (fn () => evaluates := forced ())
    val () = until (fn () => Atomic.get began)
    val () = if Option.isSome libc then called (fn () => (Atomic.set (inside, true); seen := forced ())) else Atomic.set (inside, true)
    val () = until (fn () => !evaluates <> "")
  in say ("in the callback: " ^ !seen ^ ", its evaluator " ^ !evaluates) end

val () =
  let
    val waits : int Fiber.wait option ref = ref NONE
    val began = Atomic.new false
    val s = D.delay (fn () => let val w = Fiber.wait () in waits := SOME w; Atomic.set (began, true); Fiber.park w end)
    val seen = ref "Loop" and evaluates = ref ""
    fun forced () = Int.toString (D.force s) handle e => General.exnName e
    val f = Fiber.spawn (fn () => evaluates := forced ())
    val () = until (fn () => Atomic.get began)
    val () = if Option.isSome libc then called (fn () => seen := forced ()) else ()
    val _ = Fiber.unpark (valOf (!waits), 9)
    val () = until (fn () => !evaluates <> "")
  in say ("where its evaluator waits for this fiber: " ^ !seen ^ ", that one " ^ !evaluates) end
