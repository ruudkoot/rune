(* INetSock.TCP.getNODELAY and setNODELAY: the option of TCP read and set,
   and OS.SysErr where the system fails, as on a socket that is closed (F8
   of docs/plans/lib/net.md); and the addresses of INetSock and UnixSock
   built and taken apart in SML: a port modulo 65536, and a path that begins
   with a NUL as it is. *)
val s : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
val () = print ("off at first: " ^ Bool.toString (not (INetSock.TCP.getNODELAY s)) ^ "\n")
val () = INetSock.TCP.setNODELAY (s, true)
val () = print ("set: " ^ Bool.toString (INetSock.TCP.getNODELAY s) ^ "\n")
val () = Socket.close s
fun failure f = (ignore (f ()); "no error") handle OS.SysErr _ => "OS.SysErr"
val () = print ("setNODELAY when closed: " ^ failure (fn () => INetSock.TCP.setNODELAY (s, false)) ^ "\n")
val () = print ("getNODELAY when closed: " ^ failure (fn () => INetSock.TCP.getNODELAY s) ^ "\n")

val lo = valOf (NetHostDB.fromString "127.0.0.1")
fun port a = #2 (INetSock.fromAddr a)
val () = print ("ports: " ^ String.concatWith " " (map (fn p => Int.toString (port (INetSock.toAddr (lo, p)))) [0, 80, 65535, 65536, 65617, ~1]) ^ "\n")
val () = print ("an abstract name: " ^ String.toString (UnixSock.fromAddr (UnixSock.toAddr "\000name")) ^ "\n")
val () = print ("an empty path: \"" ^ UnixSock.fromAddr (UnixSock.toAddr "") ^ "\"\n")
