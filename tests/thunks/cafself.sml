(* A CAF that a frame's own closure alone reaches: loop reads text once,
   before a call in which a full collection comes, and then hands itself to
   map' as a value (the instruction SELF), which calls it from its start,
   where it reads text again. The table of the place where the frame waits
   (runtime/gc/caf.c) has therefore to hold all that the function's own code
   reads, and not only what comes after the call: else text is made unit
   and a list of no elements is walked. args: n
   tests/runner/thunks.sml runs it on every engine. *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
fun upto (0, acc) = acc
  | upto (n, acc) = upto (n - 1, n :: acc)
fun len ([], k) = k
  | len (_ :: r, k) = len (r, k + 1)
fun map' f [] = []
  | map' f (x :: r) = f x :: map' f r
fun sum ([], k) = k
  | sum (x :: r, k) = sum (r, k + x)
val text = D.delay (fn () => upto (64, []))
val collect = _prim "rt_collect" : unit -> unit
fun work 0 = (collect (); 0)
  | work n = 1 + work (n - 1)
fun make tag =
  let
    fun loop n =
      let val k = len (D.force text, 0)
      in
        if n <= 0 then k + tag
        else let val w = work 5 in sum (map' loop [n - 1, n - 2], k + w) end
      end
  in loop end
val n = valOf (Int.fromString (hd (CommandLine.arguments ())))
(* 64 for each of the calls, five of them at n = 2, and 5 for each of the two
   that go on *)
val () = print ("cafself " ^ Int.toString (make (n - 2) n) ^ "\n")
