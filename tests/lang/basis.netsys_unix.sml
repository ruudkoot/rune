(* NetSys: sockets of the file system: a connected pair, whose ends have no
   name, and a listener at a path in the directory of temporary files,
   whose address is that path. *)
fun check (what, r) = NetSys.check (what, r)
fun show (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val second = SOME (Time.fromSeconds 10)
val addr = Word8Array.array (NetSys.maxAddr, 0w0)
val buffer = Word8Array.array (32, 0w0)
fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
fun received n = Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME n))

val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, false)
val _ = check ("send", NetSys.send (a, bytes "across", 0))
val () = print ("the pair carries: " ^ received (check ("recv", NetSys.recv (b, Word8ArraySlice.full buffer, 0))) ^ "\n")
val _ = check ("send", NetSys.send (b, bytes "back", 0))
val () = print ("and back: " ^ received (check ("recv", NetSys.recv (a, Word8ArraySlice.full buffer, 0))) ^ "\n")
val _ = check ("localAddr", NetSys.localAddr (a, addr))
val () = print ("an end has no name: " ^ String.toString (NetSys.addrAt (addr, 0)) ^ "\n")
val () = show ("of the Unix domain", NetSys.getOpt (a, NetSys.Opt.domain) = NetSys.unix)
val () = show ("blocking", NetSys.nonBlocking (a, NONE) = 0)
val _ = check ("close", NetSys.close a)
val () = print ("after the other end closes: " ^ Int.toString (NetSys.recv (b, Word8ArraySlice.full buffer, 0)) ^ "\n")
val _ = check ("close", NetSys.close b)

fun encode path =
  let val n = size path
  in "\001" ^ String.implode [Char.chr (n div 256), Char.chr (n mod 256)] ^ path end
val path = OS.FileSys.tmpName ()
val () = OS.FileSys.remove path handle OS.SysErr _ => ()
val listener = check ("socket", NetSys.socket (NetSys.unix, NetSys.stream, 0, false))
val _ = check ("bind", NetSys.bind (listener, encode path))
val _ = check ("listen", NetSys.listen (listener, 4))
val _ = check ("localAddr", NetSys.localAddr (listener, addr))
val () = show ("the listener's address is its path", NetSys.addrAt (addr, 0) = encode path)
val client = check ("socket", NetSys.socket (NetSys.unix, NetSys.stream, 0, false))
val _ = check ("connect", NetSys.connect (client, encode path))
val server = check ("accept", NetSys.accept (listener, false, addr))
val _ = check ("send", NetSys.send (client, bytes "by path", 0))
val () = print ("the connection carries: " ^ received (check ("recv", NetSys.recv (server, Word8ArraySlice.full buffer, 0))) ^ "\n")
val _ = check ("peerAddr", NetSys.peerAddr (client, addr))
val () = show ("the client's peer is the path", NetSys.addrAt (addr, 0) = encode path)
val () = List.app (fn h => ignore (check ("close", NetSys.close h))) [client, server, listener]
val () = OS.FileSys.remove path handle OS.SysErr _ => ()
val () = show ("a path with a NUL is refused",
               NetSys.bind (check ("socket", NetSys.socket (NetSys.unix, NetSys.stream, 0, false)), encode "a\000b") < 0)
