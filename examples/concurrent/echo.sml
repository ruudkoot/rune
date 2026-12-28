(* The server of echo_server.sml and its clients.

       echo          twenty clients in fibers and one in a process of its own,
                     then a stop with three connections still open
       echo serve    the server alone, on a port that it prints, until Ctrl-C *)
structure Echo =
struct
  fun connect port : EchoServer.connection =
    let val connection = INetSock.TCP.socket ()
    in Socket.connect (connection, EchoServer.loopback port); connection end

  (* whether the line comes back *)
  fun ask (connection, line) =
    let
      fun receive 0 = []
        | receive n =
            let val part = Socket.recvVec (connection, n)
            in if Word8Vector.length part = 0 then [] else part :: receive (n - Word8Vector.length part) end
    in
      EchoServer.sendAll (connection, Word8VectorSlice.full (Byte.stringToBytes line));
      Byte.bytesToString (Word8Vector.concat (receive (size line))) = line
    end

  (* a client says ten lines, one after the other *)
  fun client (port, name) =
    EchoServer.closing (connect port, fn connection =>
      List.all (fn i => ask (connection, name ^ " says " ^ Int.toString i ^ "\n")) (List.tabulate (10, fn i => i)))

  (* A process that does f, which says whether it went well; `ended` waits for
     that. It has a copy of what this one has open, so it is made while there
     is no connection. *)
  fun process f =
    case Posix.Process.fork () of
      NONE => Posix.Process.exit (if f () handle _ => false then 0w0 else 0w1)
    | child => child
  fun ended (SOME child) =
        if #2 (Posix.Process.waitpid (Posix.Process.W_CHILD child, [])) = Posix.Process.W_EXITED then "answered" else "not answered"
    | ended NONE = "there is none"

  fun demonstrate () =
    let
      val (listener, port) = EchoServer.listen ()
      (* an executable for Windows cannot make one *)
      val child = process (fn () => client (port, "the child")) handle OS.SysErr _ => NONE
      val answered = Atomic.new 0
      fun one i = if client (port, "client " ^ Int.toString i) then ignore (Atomic.fetchAdd (answered, 1)) else ()
      val quiet =
        Scope.run (fn server =>
          let
            val () = EchoServer.serve (server, listener)
            (* they say a line, and nothing after that: so there are fibers of the
               server that wait for more as it is stopped *)
            val quiet = List.tabulate (3, fn _ => connect port)
            val heard = List.all (fn connection => ask (connection, "hello\n")) quiet
          in
            Scope.run (fn clients => List.app (fn i => Scope.fork (clients, fn () => one i)) (List.tabulate (20, fn i => i)));
            print ("clients answered: " ^ Int.toString (Atomic.get answered) ^ " of 20\n");
            print ("the client in a process of its own: " ^ ended child ^ "\n");
            print ("three say hello and no more: " ^ (if heard then "answered" else "not answered") ^ "\n");
            Scope.cancel server;
            quiet
          end)
      (* every fiber of the server has ended, and closed what it had *)
      fun over connection = Word8Vector.length (Socket.recvVec (connection, 1)) = 0 before Socket.close connection
    in
      Socket.close listener;
      print ("the server is stopped, and the three are told: " ^ Bool.toString (List.all over quiet) ^ "\n")
    end

  fun serve () =
    let val (listener, port) = EchoServer.listen ()
    in
      ignore (Runtime.catchInterrupt ());
      TextIO.print ("listening on port " ^ Int.toString port ^ "\n");   (* at once, which print does not promise *)
      Scope.run (fn server => EchoServer.serve (server, listener)) handle SML90.Interrupt => print "stopped\n"
    end

  val () = case CommandLine.arguments () of ["serve"] => serve () | _ => demonstrate ()
end
