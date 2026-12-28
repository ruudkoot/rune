(* Waits (runtime/fiber.h, fiber_wait), by the structure Fiber: what one
   takes and refuses while its fiber runs, waits, has begun another and has
   ended; and what the collectors make of one, which is all that a parked
   fiber lives by, and which a fiber alone holds until it parks. *)
val stat = _prim "fiber_stat" : int -> int
val collect = _prim "rt_collect" : unit -> unit
val live = 0 val ready = 1 val collected = 4
(* until every fiber but this one waits or is over *)
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun fresh k = List.tabulate (k, fn i => i)   (* made where it is called, so that a collection moves it *)
fun total l = List.foldl op + 0 l
fun raised f = (ignore (f ()); "no exception") handle Fail s => s
val () = say (Bool.toString (stat live = 1) ^ ", and " ^ Bool.toString ((Fiber.spawn (fn () => ()); true) handle Fail _ => false))
val () = drain ()

(* another fiber has said which wait it is at: on one worker as soon as it had a turn *)
fun begun its = (Fiber.yield (); if isSome (!its) then () else begun its)
(* given while its fiber runs, as it waits, and by itself; again each time *)
fun one (name, runs) =
  let
    val out : int Fiber.wait = Fiber.wait ()
    val its : int list Fiber.wait option ref = ref NONE
    val _ = Fiber.spawn (fn () =>
              let val w = Fiber.wait ()
              in its := SOME w; if runs then Fiber.yield () else (); ignore (Fiber.unpark (out, total (Fiber.park w))) end)
    val () = begun its
    val w = valOf (!its)
    val a = Fiber.unpark (w, fresh 10)
    val b = Fiber.unpark (w, fresh 11)
    val () = Fiber.yield ()
    val c = Fiber.unpark (w, fresh 12)
    val got = Fiber.park out
  in say (name ^ ": " ^ String.concatWith " " (List.map Bool.toString [a, b, c]) ^ " " ^ Int.toString got) end
val () = one ("to one that runs", true)
val () = one ("to one that waits", false)

(* a wait of a fiber that ended is nobody's, though its struct is another
   fiber's now, which waits on a wait of its own *)
val gone : string Fiber.wait option ref = ref NONE
val _ = Fiber.spawn (fn () => gone := SOME (Fiber.wait ()))
val () = drain ()
val got = ref "nothing" and its : string Fiber.wait option ref = ref NONE
val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in its := SOME w; got := Fiber.park w end)
val () = drain ()
val a = Fiber.unpark (valOf (!gone), "another's")
val () = drain ()
val () = say ("of one that ended: " ^ Bool.toString a ^ ", " ^ !got)
val b = Fiber.unpark (valOf (!its), "its own")
val () = drain ()
val () = say ("of the next: " ^ Bool.toString b ^ ", " ^ !got)
(* ... and one that ended with a value it had been given and not taken *)
val () = gone := NONE
val given = ref false
val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in gone := SOME w; while not (!given) do Fiber.yield () end)
val () = begun gone
val a = Fiber.unpark (valOf (!gone), "not taken")
val () = given := true
val () = drain ()
val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in its := SOME w; got := Fiber.park w end)
val () = drain ()
val b = Fiber.unpark (valOf (!its), "its own again")
val () = drain ()
val () = say ("after one not taken: " ^ Bool.toString a ^ ", " ^ Bool.toString b ^ ", " ^ !got)

(* another fiber's wait, one of its own that is over, and a wait begun while
   an older one is still held where somebody will serve it *)
val mine : int Fiber.wait = Fiber.wait ()
val _ = Fiber.spawn (fn () => say (raised (fn () => Fiber.park mine)))
val () = drain ()
val stale = Fiber.wait ()
val out : int Fiber.wait = Fiber.wait ()
val () = say (raised (fn () => Fiber.park stale))
val _ = Fiber.spawn (fn () => say ("the old one: " ^ Bool.toString (Fiber.unpark (stale, 1)) ^ ", the new: " ^ Bool.toString (Fiber.unpark (out, 2))))
val two = Fiber.park out
val () = drain ()
val () = say (Int.toString two)
val () = say (raised (fn () => Fiber.park out))

(* what a wait was given and its fiber did not take is gone with it: the park
   on the next one is not done until that has a value, of its own type *)
val untaken = Fiber.wait ()
val a = Fiber.unpark (untaken, "of the old one")
val next : int Fiber.wait = Fiber.wait ()
val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (next, 3)))
val () = say ("given and not taken: " ^ Bool.toString a ^ ", then " ^ Int.toString (Fiber.park next))

(* fibers of which nothing but their waits is held, through collections and
   more fibers; what is given to each is made after the last of them *)
val sum = Atomic.new 0
val held : int list Fiber.wait option array = Array.array (21, NONE)
fun waits (0, _) = ()
  | waits (n, keep) =
      (ignore (Fiber.spawn (fn () =>
         let val w = Fiber.wait () val l = fresh n
         in if keep then Array.update (held, n, SOME w) else (); ignore (fresh 5); let val given = total (Fiber.park w) in ignore (Atomic.fetchAdd (sum, given + total l)) end end));
       waits (n - 1, keep))
val () = (waits (20, true); drain (); collect ())
val alive = stat live
val dropped = stat collected
val () = (waits (30, false); drain (); collect ())
val () = say ("held " ^ Int.toString (alive - 1) ^ ", then " ^ Int.toString (stat live - 1) ^ ", collected " ^ Int.toString (stat collected - dropped))
val () = Array.app (fn SOME w => ignore (Fiber.unpark (w, fresh 6)) | NONE => ()) held
val () = drain ()
val () = say ("sum " ^ Int.toString (Atomic.get sum) ^ ", left " ^ Int.toString (stat live - 1))

(* a value of each representation, through a wait and a collection *)
fun each (name, same, x) =
  let
    val out = Fiber.wait ()
    val w = ref NONE
    val _ = Fiber.spawn (fn () => let val mine = Fiber.wait () in w := SOME mine; ignore (Fiber.unpark (out, Fiber.park mine)) end)
    val () = drain ()
    val () = ignore (Fiber.unpark (valOf (!w), x ()))
    val () = ignore (fresh 3)
  in print (name ^ (if same (Fiber.park out, x ()) then " " else " DIFFERS ")) end
val () = each ("int", op =, fn () => valOf Int.maxInt)
val () = each ("unit", op =, fn () => ())
val () = each ("nil", op =, fn () => [] : int list)
val () = each ("real", Real.==, fn () => 0.1)
val () = each ("boxed", Real.==, fn () => 1.0E300)
val () = each ("string", op =, fn () => "a " ^ "string")
val () = each ("pair", op =, fn () => (fresh 2, "b"))
val () = each ("function", fn (f, g) => f 2 = 7 andalso g 2 = 7, fn () => let val l = fresh 3 in fn x => x + length l + 2 end)
val () = print "\n"

(* two that ask and answer by one wait a message, each a new one *)
val there : (int * int Fiber.wait) Fiber.wait option ref = ref NONE
fun server () =
  let
    val w = Fiber.wait ()
    val () = there := SOME w
    val (n, answer) = Fiber.park w
  in ignore (Fiber.unpark (answer, n * n)); server () end
val _ = Fiber.spawn server
fun ask n =
  case !there of
    SOME w => let val mine = Fiber.wait () in if Fiber.unpark (w, (n, mine)) then Fiber.park mine else (Fiber.yield (); ask n) end
  | NONE => (Fiber.yield (); ask n)
val () = say (Int.toString (total (List.map ask (fresh 40))))
