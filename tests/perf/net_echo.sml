(* NetSys and Socket: round trips of 64 bytes over a pair of Unix stream
   sockets, through NetSys's recv into an array in place and its send of a
   vector slice, then through the Basis's Socket.recvArr and sendArr, which
   are written on the same primitives; and Word8ArraySlice.vector and copy,
   each one move of the bytes (E1 and F5 of docs/plans/lib/net.md). The
   budget holds a round trip to its instructions and to no allocation. The
   argument is the number of round trips. *)
val n = case CommandLine.arguments () of [a] => valOf (Int.fromString a) | _ => 5000
val out = Word8VectorSlice.full (Word8Vector.tabulate (64, fn i => Word8.fromInt i))
val buffer = Word8Array.array (64, 0w0)
val into = Word8ArraySlice.full buffer

fun check (what, r) = if r = 64 then () else raise Fail (what ^ ": " ^ Int.toString r)

val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, false)
fun netsys 0 = ()
  | netsys k =
      (check ("send", NetSys.send (a, out, 0));
       check ("recv", NetSys.recv (b, into, 0));
       check ("send back", NetSys.send (b, out, 0));
       check ("recv back", NetSys.recv (a, into, 0));
       netsys (k - 1))
val () = netsys n
val _ = (NetSys.close a, NetSys.close b)

val (s, t) : Socket.active UnixSock.stream_sock * Socket.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
val outArr = Word8ArraySlice.full (Word8Array.tabulate (64, fn i => Word8.fromInt (63 - i)))
fun basis 0 = ()
  | basis k =
      (check ("sendArr", Socket.sendArr (s, outArr));
       check ("recvArr", Socket.recvArr (t, into));
       check ("sendVec", Socket.sendVec (t, out));
       check ("recvArr back", Socket.recvArr (s, into));
       basis (k - 1))
val () = basis n
val () = (Socket.close s; Socket.close t)

val big = Word8Array.tabulate (65536, fn i => Word8.fromInt i)
fun slices (0, acc) = acc
  | slices (k, acc) =
      let
        val v = Word8ArraySlice.vector (Word8ArraySlice.slice (big, k mod 256, SOME 32768))
        val () = Word8ArraySlice.copy {src = Word8ArraySlice.slice (big, 1, SOME 32768), dst = big, di = 0}
      in slices (k - 1, acc + Word8.toInt (Word8Vector.sub (v, 100))) end
val sum = slices (n div 50, 0)
val () = print (Int.toString n ^ " round trips each way, " ^ Int.toString (Word8.toInt (Word8Array.sub (buffer, 0)))
                ^ " last, slices " ^ Int.toString sum ^ "\n")
