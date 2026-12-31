(* A connection that goes from fiber to fiber, and so from worker to worker:
   each that waits for it does so in the context of its own worker, and it is
   closed by one that has never used it (docs/runtime.md, Workers). *)
fun upto n = List.tabulate (n, fn i => i)
fun say s = print (s ^ "\n")
structure S = Socket
fun pair () =
  let
    val l : S.passive INetSock.stream_sock = INetSock.TCP.socket ()
    val () = (S.bind (l, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0)); S.listen (l, 4))
    val c : S.active INetSock.stream_sock = INetSock.TCP.socket ()
  in S.connect (c, S.Ctl.getSockName l); (c, #1 (S.accept l)) before S.close l end
fun send (s, text) = ignore (S.sendVec (s, Word8VectorSlice.full (Byte.stringToBytes text)))
fun recv s = Byte.bytesToString (S.recvVec (s, 100))
fun error f = (f () ; "nothing") handle OS.SysErr (_, SOME e) => OS.errorName e | OS.SysErr (_, NONE) => "an error"

(* eight in a ring, each of which reads what one end is sent once the last has
   read, and is asked for the next then *)
val fibers = 8 and rounds = 500
fun work (0, x) = x | work (n, x) = work (n - 1, (x * 31 + n) mod 65537)
fun ring (c, d) =
  let
    (* where each waits for its turn: its own wait, which it makes itself *)
    val turns = List.map (fn _ => Atomic.new (NONE : int Fiber.wait option)) (upto fibers)
    fun gives (k, n) = case Atomic.get (List.nth (turns, k mod fibers)) of SOME w => ignore (Fiber.unpark (w, n)) | NONE => (Fiber.yield (); gives (k, n))
    fun turn k =
      let
        val w = Fiber.wait () and mine = List.nth (turns, k)
        val () = Atomic.set (mine, SOME w)
      in Fiber.park w before Atomic.set (mine, NONE) end
    fun one (k, right) =
      let val n = turn k
      in
        if n >= rounds then (if n = rounds + fibers - 1 then () else gives (k + 1, n + 1); right)
        else
          let
            val came = recv d
            (* (work for the others to take, or one worker has them all) *)
            val () = List.app (fn i => ignore (Fiber.spawn (fn () => ignore (work (2000, i))))) (upto 3)
          in
            if n + 1 < rounds then send (c, Int.toString (n + 1)) else ();
            gives (k + 1, n + 1);
            one (k, right andalso came = Int.toString n)
          end
      end
    val left = Atomic.new fibers and right = Atomic.new 0
    val over : unit Fiber.wait = Fiber.wait ()
    fun ends r = (if r then ignore (Atomic.fetchAdd (right, 1)) else (); if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (over, ())) else ())
  in
    List.app (fn k => ignore (Fiber.spawn (fn () => ends (one (k, true))))) (upto fibers);
    send (c, "0");
    gives (0, 0);
    Fiber.park over;
    Atomic.get right
  end
val (c, d) = pair ()
val () = say (Int.toString (ring (c, d)) ^ " of " ^ Int.toString fibers ^ " had each what came")

(* one waits for more, and another that has not used it closes it; the next
   pair may have its numbers, and is another *)
fun closed (c, d) =
  let
    val said : string Fiber.wait = Fiber.wait ()
    val waiting = Atomic.new false
    val _ = Fiber.spawn (fn () => (Atomic.set (waiting, true); ignore (Fiber.unpark (said, error (fn () => ignore (recv d))))))
    fun until () = if Atomic.get waiting then () else (Fiber.yield (); until ())
    val () = (until (); OS.Process.sleep (Time.fromMilliseconds 2))
    val _ = Fiber.spawn (fn () => S.close d)
  in Fiber.park said before S.close c end
val first = closed (c, d)
fun again (0, right) = right
  | again (n, right) =
      let
        val (c, d) = pair ()
        val said : string Fiber.wait = Fiber.wait ()
        val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (said, recv d)))
        val () = send (c, "round " ^ Int.toString n)
        val came = Fiber.park said = "round " ^ Int.toString n
      in again (n - 1, if came andalso closed (c, d) = first then right + 1 else right) end
val () = say ("closed: " ^ first ^ ", and " ^ Int.toString (again (30, 0)) ^ " times of 30 again")
