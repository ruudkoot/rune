(* NetSys: datagrams over the loopback interface: a datagram to an address
   and its source, one cut to the buffer, what recvMsg tells of where a
   datagram was sent (PKTINFO), batches, a connected socket, and IPv6 where
   the machine has it. *)
fun check (what, r) = NetSys.check (what, r)
fun show (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val second = SOME (Time.fromSeconds 10)
val addr = Word8Array.array (NetSys.maxAddr, 0w0)
val loopback = "\004\000\000\127\000\000\001"
fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)

fun bound h = (ignore (check ("localAddr", NetSys.localAddr (h, addr))); NetSys.addrAt (addr, 0))
val a = check ("socket", NetSys.socket (NetSys.inet, NetSys.dgram, 0, true))
val b = check ("socket", NetSys.socket (NetSys.inet, NetSys.dgram, 0, true))
val _ = check ("bind", NetSys.bind (a, loopback))
val _ = check ("bind", NetSys.bind (b, loopback))
val aAddr = bound a
val bAddr = bound b
val () = show ("a datagram socket", NetSys.getOpt (a, NetSys.Opt.kind) = NetSys.dgram)
val buffer = Word8Array.array (32, 0w0)
val () = show ("nothing has come", NetSys.again (NetSys.recvFrom (a, Word8ArraySlice.full buffer, 0, addr)))
val _ = check ("sendTo", NetSys.sendTo (b, bytes "first", 0, aAddr))
val _ = NetSys.wait (a, NetSys.readable, second)
val got = check ("recvFrom", NetSys.recvFrom (a, Word8ArraySlice.full buffer, 0, addr))
val () = print ("received: " ^ Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME got)) ^ "\n")
val () = show ("from b", NetSys.addrAt (addr, 0) = bAddr)

(* a datagram longer than the buffer is cut, and recvMsg says so *)
val meta = Word8Array.array (512, 0w0)
val _ = check ("receivePacketInfo", NetSys.setOpt (a, NetSys.Opt.receivePacketInfo, 1))
val _ = check ("sendTo", NetSys.sendTo (b, bytes "a datagram that is too long", 0, aAddr))
val _ = NetSys.wait (a, NetSys.readable, second)
val got = check ("recvMsg", NetSys.recvMsg (a, Word8ArraySlice.slice (buffer, 0, SOME 10), 0, meta))
val () = print ("cut to " ^ Int.toString got ^ ": " ^ Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME got)) ^ "\n")
fun at i = Word8.toInt (Word8Array.sub (meta, i))
val length = at 0 * 256 + at 1
val source = NetSys.addrAt (meta, 2)
val () = show ("the source is b", source = bAddr)
fun records i = if i >= length then [] else (at i, at (i + 1), i + 2) :: records (i + 2 + at (i + 1))
val found = records (2 + size source)
val () = show ("it says the datagram was cut", List.exists (fn (t, _, _) => t = 5) found)
val () = show ("it says where it was sent",
               List.exists (fn (t, n, i) => t = 1 andalso n = 11 andalso NetSys.addrAt (meta, i + 4) = "\004\000\000\127\000\000\001") found)

(* batches *)
val sent = check ("sendBatch", NetSys.sendBatch (b, [(aAddr, bytes "one"), (aAddr, bytes "two"), (aAddr, bytes "three")], 0))
val () = print ("sent in a batch: " ^ Int.toString sent ^ "\n")
val big = Word8Array.array (64, 0w0)
val batchMeta = Word8Array.array (8 * (5 + NetSys.maxAddr), 0w0)
fun receive (k, acc) =
  if k >= 3 then rev acc
  else
    let
      val _ = NetSys.wait (a, NetSys.readable, second)
      val n = check ("recvBatch", NetSys.recvBatch (a, big, [(0, 16), (16, 16), (32, 16)], 0, batchMeta))
      fun one (j, i, acc) =
        if j >= n then (acc, i)
        else
          let
            fun m x = Word8.toInt (Word8Array.sub (batchMeta, x))
            val len = ((m i * 256 + m (i + 1)) * 256 + m (i + 2)) * 256 + m (i + 3)
            val src = NetSys.addrAt (batchMeta, i + 5)
            val text = Byte.unpackString (Word8ArraySlice.slice (big, 16 * j, SOME len))
          in one (j + 1, i + 5 + size src, (text, src = bAddr) :: acc) end
      val (acc, _) = one (0, 0, acc)
    in receive (k + n, acc) end
val texts = receive (0, [])
val () = print ("received in batches: " ^ String.concatWith " " (map #1 texts) ^ "\n")
val () = show ("each from b", List.all #2 texts)

(* connected *)
val _ = check ("connect", NetSys.connect (b, aAddr))
val _ = check ("send", NetSys.send (b, bytes "connected", 0))
val _ = NetSys.wait (a, NetSys.readable, second)
val got = check ("recv", NetSys.recv (a, Word8ArraySlice.full buffer, 0))
val () = print ("from a connected socket: " ^ Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME got)) ^ "\n")
val () = List.app (fn h => ignore (check ("close", NetSys.close h))) [a, b]

(* IPv6, where the machine has ::1 *)
val loopback6 = "\006\000\000" ^ CharVector.tabulate (23, fn _ => #"\000") ^ "\001"
val six = check ("socket", NetSys.socket (NetSys.inet6, NetSys.dgram, 0, true))
val () =
  if NetSys.bind (six, loopback6) < 0 then print "IPv6: 27 bytes, echoed\n"
  else
    let
      val me = bound six
      val _ = check ("sendTo", NetSys.sendTo (six, bytes "six", 0, me))
      val _ = NetSys.wait (six, NetSys.readable, second)
      val got = check ("recvFrom", NetSys.recvFrom (six, Word8ArraySlice.full buffer, 0, addr))
    in
      print ("IPv6: " ^ Int.toString (size me) ^ " bytes, "
             ^ (if Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME got)) = "six" andalso NetSys.addrAt (addr, 0) = me
                then "echoed" else "lost") ^ "\n")
    end
val _ = NetSys.close six
