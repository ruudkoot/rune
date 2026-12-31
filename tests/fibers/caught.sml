(* Handlers of a fiber whose stack has moved since they were set: each of
   several fibers sets one at every tenth call of a recursion, which grows its
   stack by copying, and waits at the bottom; woken, it raises, each handler
   looks at what its call had -- an integer, a real, a list -- waits itself,
   which grows the stack once more, and raises again; and the first of all,
   beneath them, is reached last. By the exception of the fiber itself, by an
   interrupt that finds it waiting, and by one that a primitive raises. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
exception Up of int and Cut and Blocked and Refused
structure Fiber =
struct
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  fun interrupt (f : fiber) = (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Cut)
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val ready = 1
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
val wrong = ref 0
val seen = ref 0
fun check b = (seen := !seen + 1; if b then () else wrong := !wrong + 1)
fun sum l = List.foldl op+ 0 l
fun deep k = if k = 0 then (Fiber.yield (); 0) else 1 + deep (k - 1)

(* what stops the fiber at the bottom, k calls down, each with something of
   its own that is read after the call *)
fun down (0, _, bottom) = bottom ()
  | down (k, x, bottom) =
      let
        val l = [k, k + 1, k + 2]
        val y = x * 0.5 + real k
      in
        if k mod 10 = 0 then
          (down (k - 1, y, bottom)
           handle e =>
             (check (sum l = 3 * k + 3); check (Real.== (y, x * 0.5 + real k));
              check (deep (5 * k) = 5 * k);
              check (Real.== (y, x * 0.5 + real k)); check (hd l = k);
              raise (case e of Up n => Up (n + 1) | e => e)))
        else down (k - 1, y, bottom) + sum l + (if y < 0.0 then 1 else 0)
      end

fun one (name, depth, bottom, stop) =
  let
    val said = ref "nothing" and at = ref (NONE : int Fiber.wait option)
    val f = Fiber.spawn (fn () =>
      said := (Int.toString (down (depth, real depth, bottom at)) handle Up n => "up " ^ Int.toString n | Cut => "cut" | Overflow => "overflow" | Subscript => "subscript"))
  in fn () => (stop (f, at), fn () => print (name ^ " " ^ Int.toString depth ^ ": " ^ !said ^ "\n")) end

fun parks at = let val w = Fiber.wait () in at := SOME w; Fiber.park w end
fun given (_, at) = check (Fiber.unpark (valOf (!at), 7))
val none = Array.fromList [1]
val all =
  List.concat (List.map (fn depth =>
    [one ("returns", depth, fn at => fn () => parks at, given),
     one ("raises", depth, fn at => fn () => raise Up (parks at), given),
     one ("cut", depth, fn at => fn () => parks at, fn (f, _) => Fiber.interrupt f),
     one ("overflow", depth, fn at => fn () => valOf Int.maxInt + parks at, given),
     one ("subscript", depth, fn at => fn () => Array.sub (none, parks at), given)]) [1, 10, 40, 150])
val () = Fiber.drain ()
val ends = List.map (fn f => f ()) all
val () = Fiber.drain ()
val () = List.app (fn (_, tell) => tell ()) ends
val () = print (Int.toString (!seen) ^ " looked at, " ^ Int.toString (!wrong) ^ " wrong\n")
