(* What a fiber works with while others have their turns: reals, integers of
   64 bits, and pointers, more at once than there are
   registers, live across jumps back, calls, waits and turns that end in the
   middle of all these. Native code keeps some of them in no slot that a
   collector knows (docs/native.md, Fibers); a real and an integer of 64
   bits may be any 64 bits, those of a pointer among them. And what is read
   and written between two polls is one step: of two fibers that put their
   own in front of one list, a new pair each time, none loses any. What is
   printed is the same in every order of the turns. *)
exception Blocked and Refused and Odd of real * Int64.int
fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
type 'a wait = 'a ref
val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
val stat : int -> int = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (yield (); drain ()) else ()
val sink = ref ([] : int list)

(* twenty reals, each given on in another's place and a quarter more in every
   pass, so that none is only passed on; then four integers of 64 bits, a
   list and a real; both with nothing called *)
fun turned (n, a : real, b : real, c : real, d : real, e : real, f : real, g : real, h : real, i : real, j : real,
            k : real, l : real, m : real, o' : real, p : real, q : real, r : real, s : real, t : real, u : real) =
  if n = 0 then a - 2.0 * b + 3.0 * c - 4.0 * d + 5.0 * e - 6.0 * f + 7.0 * g - 8.0 * h + 9.0 * i - 10.0 * j
                + 11.0 * k - 12.0 * l + 13.0 * m - 14.0 * o' + 15.0 * p - 16.0 * q + 17.0 * r - 18.0 * s + 19.0 * t - 20.0 * u
  else turned (n - 1, b + 0.25, c + 0.25, d + 0.25, e + 0.25, f + 0.25, g + 0.25, h + 0.25, i + 0.25, j + 0.25, k + 0.25,
               l + 0.25, m + 0.25, o' + 0.25, p + 0.25, q + 0.25, r + 0.25, s + 0.25, t + 0.25, u + 0.25, a + 0.25)
val negative = Word64.fromLargeInt 0x7FFFFFFFFFFFFFFF
fun mixed (n, a : Word64.word, b : Word64.word, c : Word64.word, d : Word64.word, l : int list, x : real) =
  if n = 0 then (Word64.xorb (a, Word64.xorb (b, Word64.xorb (c, d))), length l, x)
  else mixed (n - 1, Word64.+ (b, 0wx9E3779B97F4A7C15), Word64.xorb (c, negative), Word64.* (d, 0w3), a, n :: (if n mod 40 = 0 then [] else l), x * 0.5 + 1.0)
(* gives way in a function that forces a suspension, which is the JIT's where
   its callers are native code *)
val make = _prim "thunk_make" : (unit -> int) -> int _prim "susp"
val force = _prim "thunk_force" : int _prim "susp" -> int
(* (it is a loop, or it would be a part of `deep`, which would be the JIT's as
   well; and one of eight passes, or none of its code would ever be compiled) *)
fun rests (0, k) = k
  | rests (n, k) = let val s = make (fn () => k + 1) in yield (); rests (n - 1, force s) end
(* the same across calls, waits, and an exception that passes them on *)
fun deep (0, x : real, y : Int64.int) = if x > 0.0 then raise Odd (x, y) else (x, y)
  | deep (k, x, y) =
      let
        val before' = x * 3.0 val whole = Int64.* (y, 7)
        val w = wait ()
        val () = if k mod 3 = 0 then (spawn (fn () => ignore (unpark (w, k))); sink := park w :: !sink) else if k mod 3 = 1 then yield () else ignore (rests (8, k))
        val (x', y') = deep (k - 1, x + 0.25, Int64.+ (y, 1)) handle Odd (x', y') => if k mod 5 = 0 then raise Odd (x' + before', Int64.+ (y', whole)) else (x', y')
      in (x' - before', Int64.- (y', whole)) end

val fibers = 6
val out = Array.array (fibers, "")
fun one i =
  let
    val z = real i
    val t = turned (40 + i, z, z + 0.5, 1.5, 2.25, ~3.0, 4.125, 12345.678, 1e~300, ~0.0, 7.0, 8.0, 9.5, z * z, 11.0, 12.0, 1.0 / 3.0, 14.0, 15.0, z / 7.0, 17.0)
    val (w, n, x) = mixed (80 + i, Word64.fromInt i, 0wxFFFFFFFFFFFFFFFF, 0wx8000000000000001, 0w5, [i], z)
    val (r, y) = deep (15 + i, z - 2.0, Int64.fromInt i) handle Odd (r, y) => (r, y)
  in
    Array.update (out, i, String.concatWith " " [Real.toString t, Word64.toString w, Int.toString n, Real.toString x, Real.toString r, Int64.toString y])
  end
val () = List.app (fn i => spawn (fn () => one i)) (List.tabulate (fibers, fn i => i))
val () = drain ()
val () = Array.app (fn s => print (s ^ "\n")) out
(* what it is where nobody else runs *)
val alone = Array.tabulate (fibers, fn i => Array.sub (out, i))
val () = List.app one (List.tabulate (fibers, fn i => i))
val () = print ("the same alone: " ^ Bool.toString (Array.foldli (fn (i, s, ok) => ok andalso s = Array.sub (alone, i)) true out) ^ "\n")

(* two that add to one list and to one count, a step each *)
val list = ref ([] : (int * int) list)
val count = ref 0
fun adds (i, 0) = ()
  | adds (i, k) = (list := (i, k) :: !list; count := !count + 1; adds (i, k - 1))
val () = (spawn (fn () => adds (0, 200)); spawn (fn () => adds (1, 200)); drain ())
fun of' i = List.filter (fn (j, _) => i = j) (!list)
fun inOrder l = ListPair.all (fn ((_, a), b) => a = b) (l, List.tabulate (200, fn k => k + 1)) andalso length l = 200
val () = print ("none lost: " ^ Bool.toString (inOrder (of' 0) andalso inOrder (of' 1)) ^ " " ^ Int.toString (!count) ^ "\n")
