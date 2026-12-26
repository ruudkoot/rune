(* A fiber that waits twice over: it has begun a wait (Fiber.wait) and handed
   it on, and then forces a suspension that another fiber is evaluating. What
   is given to its wait meanwhile is kept for it (runtime/fiber.h,
   FIBER_WAITS) and is not taken for the suspension's value: it gets that,
   and by Fiber.park the wait's. Whatever comes first, and between any two
   steps a list is made, and the second time a whole collection. *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val collected = 4 val waits = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun fresh k = List.tabulate (k, fn i => i)
fun total l = List.foldl op + 0 l
val collect = _prim "rt_collect" : unit -> unit   (* (the structure Runtime does more as it is loaded on Windows, and this counts) *)
val sink = ref (fresh 1)
val whole = ref false
fun between () = (sink := fresh 9; if !whole then (collect (); collect ()) else (); sink := fresh 9)
exception Lost
fun flag b = if b then "t" else "f"

(* one round: a fiber evaluates s and waits in it for `gate`; k others each
   begin a wait, tell of it, do `early`, force s and then do `late` with it.
   What the program does while they wait is `meanwhile`, given the waits, the
   first fiber's last; then the gate is opened, and `after` done. *)
fun round {k, body, early, late, meanwhile, after} =
  let
    val gate : int Fiber.wait option ref = ref NONE
    val s : int list D.susp = D.delay (fn () => let val g = Fiber.wait () in gate := SOME g; body (Fiber.park g) end)
    val told : int list Fiber.wait list ref = ref []
    val out = ref ([] : string list)
    fun one i =
      let
        val w = Fiber.wait ()
        val () = told := w :: !told
        val () = between ()
        val () = early w
        val forced = Int.toString (total (D.force s)) handle _ => "raised"
        val () = between ()
      in out := (Int.toString i ^ ": " ^ forced ^ " " ^ late (w, told)) :: !out end
    val old = stat waits
    val _ = Fiber.spawn (fn () => ignore (D.force s) handle Lost => ())
    val () = drain ()
    val () = List.app (fn i => (ignore (Fiber.spawn (fn () => one i)); drain (); between ())) (List.tabulate (k, fn i => i))
    val waited = stat waits - old
    val () = between ()
    val a = meanwhile (!told)
    val () = between ()
    val () = drain ()
    val none = List.null (!out)
    val () = between ()
    val () = ignore (Fiber.unpark (valOf (!gate), 6))
    val () = between ()
    val () = drain ()
    val b = after (!told)
    val () = between ()
    val () = drain ()
  in
    say ("  waited " ^ Int.toString waited ^ ", none went on " ^ flag none ^ ", " ^ a ^ ", " ^ b ^ "; "
         ^ String.concatWith ", " (List.rev (!out)))
  end
fun value n = fresh n
fun parks (w, _) = Int.toString (total (Fiber.park w))
fun give n ws = String.concat (List.map (fn w => (between (); flag (Fiber.unpark (w, value n)))) ws)
fun nothing _ = "-"

fun all () =
  (say "given while it waits for the suspension";
   round {k = 1, body = value, early = ignore, late = parks, meanwhile = give 11, after = nothing};
   say "three of them, and a second value refused";
   round {k = 3, body = value, early = ignore, late = parks, meanwhile = fn ws => give 11 ws ^ " " ^ give 12 ws, after = nothing};
   say "given before it forces";
   round {k = 2, body = value, early = fn w => ignore (Fiber.unpark (w, value 13)), late = parks, meanwhile = give 11, after = nothing};
   say "given once it has the suspension's value and parks";
   round {k = 2, body = value, early = ignore, late = parks, meanwhile = nothing, after = give 14};
   say "the first of three alone given meanwhile, the others after";
   round {k = 3, body = value, early = ignore, late = parks, meanwhile = fn ws => give 11 [List.last ws], after = give 14};
   say "the suspension's evaluator raises";
   round {k = 2, body = fn _ => raise Lost, early = ignore, late = parks, meanwhile = give 11, after = nothing};
   say "begun again after the suspension, the old one given nothing";
   round {k = 2, body = value, early = ignore,
          late = fn (w, told) => let val n = Fiber.wait () in told := !told @ [n]; between (); Int.toString (total (Fiber.park n)) end,
          meanwhile = nothing, after = give 15};
   say "begun again after the suspension, the old one given a value meanwhile";
   round {k = 2, body = value, early = ignore,
          late = fn (w, told) => let val n = Fiber.wait () in told := !told @ [n]; between (); Int.toString (total (Fiber.park n)) end,
          meanwhile = give 11, after = give 15};
   say "the old one parked on";
   round {k = 1, body = value, early = ignore,
          late = fn (w, _) => let val n = Fiber.wait () in ignore (Fiber.unpark (n, value 3)); (Int.toString (total (Fiber.park w)) handle Fail _ => "refused") ^ " " ^ Int.toString (total (Fiber.park n)) end,
          meanwhile = give 11, after = nothing})
val () = all ()
val () = (say "with collections"; whole := true; all ())

(* the program holds the wait alone, and by it the fiber, the suspension that
   it waits for and the fiber that evaluates that, which nothing can wake;
   none of them once it lets go of the wait, or gives it its value, after
   which a wait names its fiber no more *)
val held : int list Fiber.wait option ref = ref NONE
fun hold () =
  let
    val s : int D.susp = D.delay (fn () => total (Fiber.park (Fiber.wait ())))
    val _ = Fiber.spawn (fn () => ignore (D.force s))
    val () = drain ()
    val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in held := SOME w; ignore (D.force s); ignore (Fiber.park w) end)
  in drain () end
val () = (between (); between ())
val base = stat live
fun left () = (between (); between (); Int.toString (stat live - base))
val () = hold ()
val kept = left ()
val () = held := NONE
val let_go = left ()
val () = hold ()
val again = left ()
val given = Fiber.unpark (valOf (!held), value 5)
val () = say ("held by its wait: " ^ kept ^ ", let go: " ^ let_go ^ "; held: " ^ again ^ ", given " ^ flag given ^ ": " ^ left ())
