(* MODE N [K]: N operations between fibers (Fiber), by what the benchmark
   suite's programs have between them (examples/benchmarks/shared/fibers.sml,
   task-fibers.sml), each operation in a loop of its own, whose price is part
   of its. A figure that no schedule moves goes to standard output, and which
   mode ran, to standard error. *)
val (mode, n, k) =
  case List.mapPartial Int.fromString (tl (CommandLine.arguments ())) of
    [n] => (hd (CommandLine.arguments ()), n, 0)
  | [n, k] => (hd (CommandLine.arguments ()), n, k)
  | _ => raise Fail "fibers expects MODE N [K]"
fun out v = print (Int.toString v ^ "\n")

structure Channel = Fibers.Channel
structure Mailbox = Fibers.Mailbox

(* A value of whichever of the channels has one first. One wait is in line at
   each of them, so that whoever comes to one serves it, and to the others it
   is a wait that is over; where a sender is already in line the fiber serves
   itself, unless it has been served meanwhile. *)
fun receiveAny channels =
  let
    val w = Fiber.wait ()
    fun go [] = ()
      | go (Channel.Channel {lock, receivers, senders} :: rest) =
          (Fibers.Lock.acquire lock;
           case !(#front senders) @ List.rev (!(#back senders)) of
             (x, sender) :: others =>
               if Fiber.unpark (w, x) then
                 (#front senders := others; #back senders := []; Fibers.Lock.release lock; ignore (Fiber.unpark (sender, ())))
               else Fibers.Lock.release lock
           | [] => (Fibers.Line.add (receivers, w); Fibers.Lock.release lock; go rest))
  in go channels; Fiber.park w end

(* n round trips of an int between this fiber and another *)
fun pingPong (new, send, receive) =
  let
    val there = new () and back = new ()
    fun other () = (send (back, receive there + 1); other ())
    fun go (i, sum) = if i = n then sum else (send (there, i); go (i + 1, sum + receive back))
  in ignore (Fiber.spawn other); out (go (0, 0) mod 1000003) end

val () =
  case mode of
    "yield" =>    (* one of two fibers that let each other run *)
      let
        fun go i = if i = 0 then () else (Fiber.yield (); go (i - 1))
      in ignore (Fiber.spawn (fn () => go (n div 2))); go (n div 2); out n end
  | "wait" =>     (* a round trip over waits alone, no line and no lock *)
      let
        val here = ref (Fiber.wait ()) and there : int Fiber.wait ref = ref (Fiber.wait ())
        fun other w =
          let
            val x = Fiber.park w
            val w' = Fiber.wait ()
          in there := w'; ignore (Fiber.unpark (!here, x + 1)); other w' end
        val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in there := w; other w end)
        val () = Fiber.yield ()
        fun go (i, sum) =
          if i = n then sum
          else let val w = Fiber.wait () in here := w; ignore (Fiber.unpark (!there, i)); go (i + 1, sum + Fiber.park w) end
      in out (go (0, 0) mod 1000003) end
  | "channel" => pingPong (Channel.new, Channel.send, Channel.receive)
  | "mailbox" => pingPong (Mailbox.new, Mailbox.send, Mailbox.receive)
  | "ring" =>     (* a hop of a token round k members *)
      let
        fun member (inp, out) () = (Channel.send (out, Channel.receive inp + 1); member (inp, out) ())
        fun chain (i, inp) =
          if i = k then inp else let val out = Channel.new () in ignore (Fiber.spawn (member (inp, out))); chain (i + 1, out) end
        val first = Channel.new ()
        val last = chain (1, first)
        fun go (i, x) = if i = 0 then x else (Channel.send (first, x); go (i - 1, Channel.receive last))
      in out (go (n div k, 0)) end
  | "buffer" =>   (* an item through a buffer of k places *)
      let
        val buffer = Fibers.Buffer.new k
        fun put i = if i = n then () else (Fibers.Buffer.put (buffer, i); put (i + 1))
        fun take (i, sum) = if i = n then sum else take (i + 1, (sum + Fibers.Buffer.take buffer) mod 1000003)
      in ignore (Fiber.spawn (fn () => put 0)); out (take (0, 0)) end
  | "mutex" =>    (* r := !r + 1 in a mutex that none else wants *)
      let
        val m = Fibers.Mutex.new ()
        val r = ref 0
        fun go i = if i = n then () else (Fibers.Mutex.lock m; r := !r + 1; Fibers.Mutex.unlock m; go (i + 1))
      in go 0; out (!r) end
  | "choice" =>   (* a value of whichever of k channels has one *)
      let
        fun sender channel () = (Channel.send (channel, 1); sender channel ())
        val channels = List.tabulate (k, fn _ => Channel.new ())
        fun go (i, sum) = if i = n then sum else go (i + 1, sum + receiveAny channels)
      in List.app (fn c => ignore (Fiber.spawn (sender c))) channels; out (go (0, 0)) end
  | "fork" =>     (* a task forked and joined *)
      let
        val () = Task.limit n
        fun go (i, sum) = if i = n then sum else go (i + 1, (sum + Task.join (Task.fork (fn () => i))) mod 1000003)
      in out (go (0, 0)) end
  | "each" =>     (* one of the k fibers that `each` makes and waits for *)
      let
        fun go (i, sum) = if i = 0 then sum else go (i - 1, sum + List.length (Fibers.each (k, fn j => j)))
      in out (go (n div k, 0)) end
  | _ => raise Fail ("fibers has no mode " ^ mode)
val () = TextIO.output (TextIO.stdErr, mode ^ " " ^ Int.toString n ^ " done\n")
