(* Suspensions that many fibers force in the same moment, so that on several
   workers they come to one from several sides (docs/runtime.md, Fibers;
   runtime/fiber.c, Suspensions among several workers): at its entry, between
   that and its BLACKHOLE, as its value is written, and while others wait for
   it already. Many of the values are small integers, which look like the index
   of a function that field 0 held before. Each part is rounds of a few fibers
   that begin together and force the same suspensions in the same order, with
   bodies of a few instructions, or ones that make lists. What is printed
   holds in every order: each body runs once and each fiber reads its value; a
   body that raises gives one fiber its exception and every other Loop; of a
   ring each fiber has Loop; a list that is made as it is walked is made once,
   by whoever is first at each of its elements; and the fields of a pair are
   the pair's, whether its selector was entered, or found its pair evaluated. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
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
fun say s = print (s ^ "\n")
exception Boom of int
val fibers = 6
(* f for each of them, begun once all are there; and until all are over *)
fun together f =
  let
    val here = ref 0 and over = ref 0
    fun wait (r, n, 0) = (Fiber.yield (); wait (r, n, 200))
      | wait (r, n, k) = if get r < n then wait (r, n, k - 1) else ()
  in
    ignore (List.tabulate (fibers, fn i => Fiber.spawn (fn () =>
      (ignore (add (here, 1)); wait (here, fibers, 200); f i; ignore (add (over, 1))))));
    wait (over, fibers, 0)
  end
fun churn (0, acc) = acc | churn (k, acc) = churn (k - 1, k :: acc)

val ran = ref 0 and right = ref 0
fun values (rounds, n, body) =
  let
    fun round r =
      let
        val s = Vector.tabulate (n, fn i => D.delay (fn () => (ignore (add (ran, 1)); body (r + i))))
        fun go (i, ok) = if i = n then ok else go (i + 1, if D.force (Vector.sub (s, i)) = body (r + i) then ok + 1 else ok)
      in together (fn _ => ignore (add (right, go (0, 0)))) end
  in List.app round (List.tabulate (rounds, fn r => 1000 * r)) end
val () = values (30, 60, fn i => i)
val () = values (10, 40, fn i => length (churn (i mod 50, [])) + i)
val () = say ("the bodies ran " ^ Int.toString (!ran) ^ " times, the fibers read " ^ Int.toString (!right) ^ " values")

(* suspension i forces the one before it: as one is evaluated the others wait for it, and one of them in the evaluator's stead for the next *)
val () =
  let
    val n = 50
    val ran = ref 0 and right = ref 0
    fun round _ =
      let
        val s = Array.array (n, D.delay (fn () => 0))
        val () = Array.modifyi (fn (i, x) => if i = 0 then x else D.delay (fn () => (ignore (add (ran, 1)); D.force (Array.sub (s, i - 1)) + 1))) s
      in together (fn f => if D.force (Array.sub (s, n - 1 - f)) = n - 1 - f then ignore (add (right, 1)) else ()) end
    val () = List.app round (List.tabulate (20, fn r => r))
  in say ("a chain: " ^ Int.toString (!ran) ^ " bodies, " ^ Int.toString (!right) ^ " values") end

val () =
  let
    val n = 40
    val booms = ref 0 and loops = ref 0 and others = ref 0
    fun round _ =
      let
        val s = Vector.tabulate (n, fn i => D.delay (fn () => if length (churn (i mod 7, [])) = i mod 7 then raise Boom i else i))
        fun one x = ignore (add (if D.force x < 0 then others else others, 1))
                    handle Boom _ => ignore (add (booms, 1)) | e => ignore (add (if General.exnName e = "Loop" then loops else others, 1))
      in together (fn _ => Vector.app one s) end
    val () = List.app round (List.tabulate (15, fn r => r))
  in say ("raised: " ^ Int.toString (!booms) ^ " times, Loop " ^ Int.toString (!loops) ^ ", else " ^ Int.toString (!others)) end

(* fiber i begins at suspension i of a ring *)
val () =
  let
    val loops = ref 0 and others = ref 0
    fun round r =
      let
        val n = 2 + r mod (fibers - 1)
        val s = Array.array (n, D.delay (fn () => 0))
        val () = Array.modifyi (fn (i, _) => D.delay (fn () => D.force (Array.sub (s, (i + 1) mod n)) + 1)) s
        fun one f = ignore (add (if D.force (Array.sub (s, f mod n)) < 0 then others else others, 1))
                    handle e => ignore (add (if General.exnName e = "Loop" then loops else others, 1))
      in together one end
    val () = List.app round (List.tabulate (40, fn r => r))
  in say ("rings: Loop " ^ Int.toString (!loops) ^ ", else " ^ Int.toString (!others)) end

datatype list = Cons of int * list D.susp
val () =
  let
    val made = ref 0 and right = ref 0
    val n = 400
    fun from i = D.delay (fn () => (ignore (add (made, 1)); Cons (i, from (i + 1))))
    fun sum (s, 0, acc) = acc
      | sum (s, k, acc) = let val Cons (i, rest) = D.force s in sum (rest, k - 1, acc + i) end
    fun round r = let val s = from r in together (fn _ => if sum (s, n, 0) = n * r + n * (n - 1) div 2 then ignore (add (right, 1)) else ()) end
    val () = List.app round (List.tabulate (8, fn r => r))
  in say ("lists: " ^ Int.toString (!made) ^ " elements made, " ^ Int.toString (!right) ^ " sums") end

(* (a constructor's fields: a selector of a tuple is entered always, runtime/gc/gc.h, gc_select) *)
datatype both = Both of int * int
val () =
  let
    val mark = _prim "thunk_selector" : int D.susp * both D.susp * int -> unit
    val pairs = ref 0 and right = ref 0
    fun field (p, i) =
      let
        val a = if i = 0 then D.make (fn () => let val q = p val () = D.blackhole () val v = case D.force q of Both (x, _) => x val () = D.update v in v end)
                else D.make (fn () => let val q = p val () = D.blackhole () val v = case D.force q of Both (_, y) => y val () = D.update v in v end)
      in mark (a, p, i); a end
    fun round r =
      let
        val n = 20
        val s = Vector.tabulate (n, fn i =>
                  let val p = D.delay (fn () => (ignore (add (pairs, 1)); Both (r + i, length (churn (i, []))))) in (field (p, 0), field (p, 1)) end)
        fun one f = Vector.appi (fn (i, (a, b)) =>
                      let val (x, y) = if (f + i) mod 2 = 0 then (D.force a, D.force b) else let val y = D.force b in (D.force a, y) end
                      in if x = r + i andalso y = i then ignore (add (right, 1)) else () end) s
      in together one end
    val () = List.app round (List.tabulate (20, fn r => r))
  in say ("selectors: " ^ Int.toString (!pairs) ^ " pairs, " ^ Int.toString (!right) ^ " read") end
