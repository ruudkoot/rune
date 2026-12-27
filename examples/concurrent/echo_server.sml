(* A server that says back what it is told, over TCP, with a fiber for each
   connection.

   What to look at: `echo` reads and writes as if there were no other connection.
   Where nothing has come yet `recvVec` waits, its fiber alone, and the others go
   on. So nothing here asks which connection is ready.

   A fiber takes one connection, begins the one that takes the next, and serves
   its own. So a connection is never handed from fiber to fiber, and whoever has
   it closes it (`closing`), however its fiber ends: when the other side has said
   all, when the connection breaks, or when the server is stopped, which raises
   `SML90.Interrupt` where the fiber waits.

   The server is what is in a scope. To stop it is to cancel the scope. *)
structure EchoServer =
struct
  type listener = Socket.passive INetSock.stream_sock
  type connection = Socket.active INetSock.stream_sock

  fun loopback port = INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), port)

  (* a socket that this machine alone can connect to, and the port that the
     system chose for it *)
  fun listen () : listener * int =
    let val listener = INetSock.TCP.socket ()
    in
      Socket.bind (listener, loopback 0);
      Socket.listen (listener, 1024);
      (listener, #2 (INetSock.fromAddr (Socket.Ctl.getSockName listener)))
    end

  fun closing (connection, f) =
    let val x = f connection handle e => (Socket.close connection; raise e)
    in Socket.close connection; x end

  (* a send may take a part of what it is given *)
  fun sendAll (connection, bytes) =
    if Word8VectorSlice.isEmpty bytes then ()
    else sendAll (connection, Word8VectorSlice.subslice (bytes, Socket.sendVec (connection, bytes), NONE))

  (* what comes goes back, until nothing more will come *)
  fun echo connection =
    let val bytes = Socket.recvVec (connection, 4096)
    in
      if Word8Vector.length bytes = 0 then ()
      else (sendAll (connection, Word8VectorSlice.full bytes); echo connection)
    end

  (* begins the server in the scope, which goes on until that is cancelled. A
     connection that breaks is no matter to the others. *)
  fun serve (scope, listener : listener) =
    let
      fun one () =
        closing (#1 (Socket.accept listener), fn connection =>
          (Scope.fork (scope, one); echo connection handle OS.SysErr _ => ()))
    in Scope.fork (scope, one) end
end
