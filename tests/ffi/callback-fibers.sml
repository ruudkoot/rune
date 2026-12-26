(* Fibers and foreign callbacks (docs/runtime.md, Fibers): the C frames of a
   callback are the worker's own stack, so that nothing in one may give the
   worker away. In a callback fiber_yield, and a fiber_park that would wait,
   raise the exception they are given; a park whose value is there, a spawn,
   an unpark and a collection do what they do anywhere. The call is made by
   the program's first fiber and by another, with fibers that wait. Compiled
   with --allow-prim. *)
exception Blocked
fun spawn f = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
val self = _prim "fiber_self" : unit -> unit ref
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
fun park () : string = (_prim "fiber_park" : exn -> string) Blocked
val unpark = _prim "fiber_unpark" : unit ref * string -> bool
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (yield (); drain ()) else ()
fun check (name, condition) = if condition then () else raise Fail name

(* a VM with one fiber: each primitive that would switch raises, and that is all *)
val one = (ignore (spawn (fn () => ())); false) handle Blocked => true

val library = RuneForeign.openLibrary (hd (CommandLine.arguments ()))
val symbol = RuneForeign.symbol (library, "rf_cb_apply")
val apply = RuneForeign.prepare {symbol = symbol, abi = 0, result = RuneForeign.SInt32,
                                 arguments = [RuneForeign.Pointer, RuneForeign.Pointer, RuneForeign.SInt32]}
val log : string list ref = ref []
fun say s = log := s :: !log
val waiting : unit ref list ref = ref []
fun waiter name () = (waiting := self () :: !waiting; say (name ^ " got " ^ park ()))
val body : (unit -> unit) ref = ref (fn () => ())
val entries = ref 0
val callback =
  RuneForeign.callback {abi = 0, result = RuneForeign.SInt32, arguments = [RuneForeign.Pointer, RuneForeign.SInt32],
                        failure = RuneForeign.Default (RuneForeign.Signed ~1),
                        function = fn _ => (entries := !entries + 1; !body (); RuneForeign.Signed 42)}
fun call () =
  ignore (RuneForeign.invoke (apply, [RuneForeign.Address (SOME callback), RuneForeign.Address NONE, RuneForeign.Signed 0]))
fun raised f = (ignore (f ()); false) handle Blocked => true

fun inside () =
  let
    val me = self ()
    val l = List.tabulate (50, Int.toString)
    val ready = stat 1
  in
    check ("a yield in a callback raises", raised yield);
    check ("a park that would wait raises", raised park);
    check ("a value given is there", unpark (me, "itself") andalso park () = "itself");
    check ("the waiting fibers are there", stat 0 = 4);
    ignore (spawn (fn () => say "spawned in a callback"));
    check ("and none has run", stat 1 = ready + 1);
    List.app (fn f => check ("given in a callback", unpark (f, String.concat l))) (!waiting);
    waiting := [];
    Runtime.collect ();
    check ("the callback is where it was", String.size (String.concat l) = 90)
  end

val () =
  if one then
    (body := (fn () => (check ("a yield in a callback raises", raised yield); check ("a park raises", raised park)));
     call ();
     check ("called", !entries = 1))
  else
    let
      val a = spawn (waiter "a") and b = spawn (waiter "b")
      val done = ref 0
      fun round () =
        let val had = !entries
        in body := inside; call (); check ("called", !entries = had + 1); done := !done + 1 end
      (* the first fiber calls, with three others waiting *)
      val hold = spawn (fn () => ignore (park ()))
      val () = drain ()
      val () = round ()
      val () = drain ()
      (* another calls *)
      val a = spawn (waiter "a") and b = spawn (waiter "b")
      val () = drain ()
      val () = ignore (unpark (hold, ""))
      val () = drain ()
      val _ = spawn round
      val () = drain ()
    in
      check ("both calls ended", !done = 2);
      check ("what each did, in its order",
             List.map (fn s => String.substring (s, 0, Int.min (size s, 7))) (List.rev (!log)) =
               ["spawned", "b got 0", "a got 0", "spawned", "b got 0", "a got 0"])
    end
val () = List.app RuneForeign.release [apply, symbol, callback, library]
val () = print ("PASS fibers in callbacks: " ^ (if one then "one fiber" else "many") ^ "\n")
