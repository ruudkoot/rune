(* MODE N [K]: N operations of the libraries of lib/concurrent, each in a loop of
   its own, whose price is part of its. A figure that no schedule moves goes to
   standard output, and which mode ran, to standard error. *)
val (mode, n, k) =
  case List.mapPartial Int.fromString (tl (CommandLine.arguments ())) of
    [n] => (hd (CommandLine.arguments ()), n, 0)
  | [n, k] => (hd (CommandLine.arguments ()), n, k)
  | _ => raise Fail "concurrent expects MODE N [K]"
fun out v = print (Int.toString v ^ "\n")
fun range (i, n) = List.tabulate (n, fn j => i + j)
fun total f = let fun go (i, sum) = if i = n then sum else go (i + 1, (sum + f i) mod 1000003) in go (0, 0) end
(* f 0, ..., f (n - 1) *)
fun each (n, f) = let fun go i = if i = n then () else (f i : unit; go (i + 1)) in go 0 end
fun forEver f = (f () : unit; forEver f)
fun spawn f = ignore (Fiber.spawn f)

(* n round trips of an int between this fiber and another *)
fun pingPong (new, send, receive) =
  let val there = new () and back = new ()
  in spawn (fn () => forEver (fn () => send (back, receive there + 1))); out (total (fn i => (send (there, i); receive back))) end

(* n items through a buffer of 16, k fibers on each side *)
fun buffered k =
  let
    val b = Buffer.new 16 and over = Atomic.new 0 and sum = Atomic.new 0
    fun side f = each (k, fn _ => spawn (fn () => (each (n div k, f); ignore (Atomic.fetchAdd (over, 1)))))
    fun wait () = if Atomic.get over = 2 * k then () else (Fiber.yield (); wait ())
  in side (fn i => Buffer.send (b, i)); side (fn _ => ignore (Atomic.fetchAdd (sum, Buffer.receive b))); wait (); out (Atomic.get sum mod 1000003) end

(* a place for one item, a mutex and two conditions *)
fun monitor () =
  let
    val m = Mutex.new () and full = Condition.new () and empty = Condition.new () and place = ref NONE
    fun put x =
      (Mutex.lock m;
       let fun go () = case !place of NONE => place := SOME x | SOME _ => (Condition.wait (empty, m); go ()) in go () end;
       Condition.signal full; Mutex.unlock m)
    fun get () =
      let
        val () = Mutex.lock m
        fun go () = case !place of SOME x => (place := NONE; x) | NONE => (Condition.wait (full, m); go ())
        val x = go ()
      in Condition.signal empty; Mutex.unlock m; x end
  in spawn (fn () => each (n, put)); out (total (fn _ => get ())) end

fun transfers () =
  let
    val accounts = Vector.tabulate (64, fn _ => Stm.new 1000)
    fun account i = Vector.sub (accounts, i mod 64)
    fun move (i, j) = Stm.atomically (fn t => (Stm.write (t, i, Stm.read (t, i) - 1); Stm.write (t, j, Stm.read (t, j) + 1)))
  in
    ignore (total (fn i => (move (account (i * 7), account (i * 5 + 1)); 0)));
    out (Stm.atomically (fn t => Vector.foldl (fn (v, sum) => sum + Stm.read (t, v)) 0 accounts))
  end

val () =
  case mode of
    "channel" => pingPong (Channel.new, Channel.send, Channel.receive)
  | "mailbox" => pingPong (Mailbox.new, Mailbox.send, Mailbox.receive)
  | "ring" =>    (* n hops of a token round k fibers *)
      let
        val first = Channel.new ()
        fun link (0, last) = last
          | link (i, from) =
              let val to = Channel.new () in spawn (fn () => forEver (fn () => Channel.send (to, Channel.receive from + 1))); link (i - 1, to) end
        val last = link (k - 1, first)
        fun go token = if token >= n then out token else (Channel.send (first, token); go (Channel.receive last + 1))
      in go 0 end
  | "buffer" => buffered k
  | "choice" =>  (* a value of whichever of k channels has one, by an event that is made once *)
      let
        val channels = List.tabulate (k, fn _ => Channel.new ())
        val whichever = Event.choose (List.map (fn c => Event.wrap (Event.receive c, fn x => x + 1)) channels)
      in
        List.app (fn (i, c) => spawn (fn () => forEver (fn () => Channel.send (c, i)))) (ListPair.zip (range (1, k), channels));
        ignore (total (fn _ => Event.sync whichever));
        out n
      end
  | "fork" => out (total (fn i => Task.join (Task.fork (fn () => i))))
  | "par" => out (total (fn i => let val (a, b) = Task.par (fn () => i, fn () => 1) in a + b end))
  | "promise" => out (total (fn i => Promise.await (Promise.async (fn () => i))))
  | "mutex" => let val m = Mutex.new () and r = ref 0 in ignore (total (fn _ => (Mutex.lock m; r := !r + 1; Mutex.unlock m; 0))); out (!r) end
  | "protect" => let val m = Mutex.new () and r = ref 0 in ignore (total (fn _ => (Mutex.protect (m, fn () => r := !r + 1); 0))); out (!r) end
  | "mvar" => let val m = MVar.empty () in spawn (fn () => each (n, fn i => MVar.put (m, i))); out (total (fn _ => MVar.take m)) end
  | "monitor" => monitor ()
  | "scope" =>   (* a scope of k fibers *)
      let val sum = ref 0
      in ignore (total (fn _ => (Scope.run (fn s => List.app (fn i => Scope.fork (s, fn () => sum := !sum + i)) (range (0, k))); 0))); out (!sum mod 1000003) end
  | "actor" =>
      let
        val me = Actor.self ()
        val other = Actor.spawn (fn self => forEver (fn () => Actor.send (me, Actor.receive self + 1)))
      in out (total (fn i => (Actor.send (other, i); Actor.receive me))) end
  | "transaction" => transfers ()
  | "look" => let val v = Stm.new 7 in out (total (fn _ => Stm.atomically (fn t => Stm.read (t, v)))) end
  | _ => raise Fail ("concurrent: no mode " ^ mode)
val () = TextIO.output (TextIO.stdErr, mode ^ "\n")
