(* requires: NetSys Socket INetSock UnixSock Word8Array Word8ArraySlice Word8Vector Word8VectorSlice Byte OS Time List Posix Word SysWord Char String *)
(* NetSys (signature NET_SYS, Rune's own): results that carry their error,
   addresses in the layer's encoding, data in place, and waiting. Only Rune
   has it (lib/basis/netsys.sml is `host=no`). *)
structure TestNetSys =
struct
  val second = SOME (Time.fromSeconds 10)
  val loopback = "\004\000\000\127\000\000\001"
  fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun isDomain Domain = true | isDomain _ = false
  fun isSubscript Subscript = true | isSubscript _ = false
  fun isSysErr (OS.SysErr (_, SOME _)) = true | isSysErr _ = false

  val () = T.check ("NetSys.again/count", fn () => not (NetSys.again 0) andalso not (NetSys.again 7))
  val () = T.raises ("NetSys.error/count", isDomain, fn () => ignore (NetSys.error 0))
  val () = T.check ("NetSys.check/count", fn () => NetSys.check ("x", 5) = 5)
  val () = T.raises ("NetSys.check/failure", isSysErr, fn () => ignore (NetSys.check ("close", NetSys.close ~3)))
  val () = T.check ("NetSys.maxAddr/holds-a-path", fn () => NetSys.maxAddr >= 3 + 108)

  val () = T.check ("NetSys.addrAt/each-family", fn () =>
        let
          val six = "\006\000\080" ^ CharVector.tabulate (23, fn _ => #"\000") ^ "\001"
          val path = "\001\000\003/tm"
          val all = loopback ^ six ^ path ^ "\000"
          val a = Word8Array.fromList (map (Word8.fromInt o Char.ord) (explode all))
        in
          NetSys.addrAt (a, 0) = loopback andalso NetSys.addrAt (a, 7) = six
          andalso NetSys.addrAt (a, 34) = path andalso NetSys.addrAt (a, 40) = "\000"
        end)
  val () = T.raises ("NetSys.addrAt/Subscript-cut", isSubscript, fn () =>
        ignore (NetSys.addrAt (Word8Array.fromList [0w4, 0w0, 0w80], 0)))

  val () = T.check ("NetSys.recv/in-place-loopback", fn () =>
        let
          val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
          val buffer = Word8Array.array (10, 0wx2d)
          val _ = NetSys.check ("send", NetSys.send (a, bytes "abc", 0))
          val _ = NetSys.wait (b, NetSys.readable, second)
          val n = NetSys.check ("recv", NetSys.recv (b, Word8ArraySlice.slice (buffer, 3, SOME 5), 0))
          val nothing = NetSys.again (NetSys.recv (b, Word8ArraySlice.full buffer, 0))
        in
          List.app (ignore o NetSys.close) [a, b];
          n = 3 andalso nothing andalso Byte.bytesToString (Word8Array.vector buffer) = "---abc----"
        end)
  val () = T.raises ("NetSys.recv/Subscript-outside", isSubscript, fn () =>
        ignore (NetSys.recvFrom (0, Word8ArraySlice.full (Word8Array.array (4, 0w0)), 0, Word8Array.array (8, 0w0))))
  val () = T.raises ("NetSys.accept/Subscript-short-address", isSubscript, fn () =>
        ignore (NetSys.accept (0, false, Word8Array.array (8, 0w0))))

  val () = T.check ("NetSys.connect/tcp-loopback", fn () =>
        let
          val addr = Word8Array.array (NetSys.maxAddr, 0w0)
          val l = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, true))
          val _ = NetSys.check ("bind", NetSys.bind (l, loopback))
          val _ = NetSys.check ("listen", NetSys.listen (l, 4))
          val _ = NetSys.check ("localAddr", NetSys.localAddr (l, addr))
          val at = NetSys.addrAt (addr, 0)
          val c = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, true))
          val r = NetSys.connect (c, at)
          val w = NetSys.wait (c, NetSys.writable, second)
          val ok = NetSys.connectResult c
          val _ = NetSys.wait (l, NetSys.readable, second)
          val s = NetSys.check ("accept", NetSys.accept (l, true, addr))
        in
          List.app (ignore o NetSys.close) [c, s, l];
          (r = 0 orelse NetSys.again r) andalso w > 0 andalso ok = 0
        end)

  val () = T.check ("NetSys.connectResult/refused", fn () =>
        let
          val addr = Word8Array.array (NetSys.maxAddr, 0w0)
          val l = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, false))
          val _ = NetSys.check ("bind", NetSys.bind (l, loopback))
          val _ = NetSys.check ("localAddr", NetSys.localAddr (l, addr))
          val at = NetSys.addrAt (addr, 0)
          val _ = NetSys.close l      (* nobody listens there now *)
          val c = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, true))
          val r = NetSys.connect (c, at)
          val ended = r < 0 andalso not (NetSys.again r)
                      orelse (NetSys.wait (c, NetSys.writable, second) > 0 andalso NetSys.connectResult c < 0)
        in ignore (NetSys.close c); ended end)

  val () = T.check ("NetSys.Poller/two-backends", fn () =>
        List.all (fn portable =>
                    let
                      val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
                      val p = NetSys.check ("create", NetSys.Poller.create portable)
                      val records = Word8Array.array (16, 0w0)
                      val _ = NetSys.check ("control", NetSys.Poller.control (p, b, NetSys.readable, 5))
                      val none = NetSys.Poller.wait (p, records, SOME Time.zeroTime)
                      val _ = NetSys.check ("send", NetSys.send (a, bytes "x", 0))
                      val one = NetSys.Poller.wait (p, records, second)
                      val token = Word8.toInt (Word8Array.sub (records, 3))
                    in
                      ignore (NetSys.Poller.close p);
                      List.app (ignore o NetSys.close) [a, b];
                      none = 0 andalso one = 1 andalso token = 5
                    end)
                 [false, true])

  val () = T.check ("NetSys.resolve/numeric", fn () =>
        #address (hd (#results (NetSys.resolve {host = "127.0.0.1", service = "", family = 1, kind = 1, flags = 2})))
        = loopback)
  val () = T.raises ("NetSys.resolve/Resolver-name-for-number", fn NetSys.Resolver 1 => true | _ => false, fn () =>
        ignore (NetSys.resolve {host = "localhost", service = "", family = 0, kind = 0, flags = 2}))
  val () = T.check ("NetSys.interfaces/loopback", fn () =>
        List.exists (fn {flags, ...} => flags div 4 mod 2 = 1) (NetSys.interfaces ()))
  val () = T.check ("NetSys.fromSocket/same-handle", fn () =>
        let
          val s : INetSock.dgram_sock = INetSock.UDP.socket ()
          val ok = NetSys.getOpt (NetSys.fromSocket s, NetSys.Opt.kind) = NetSys.dgram
        in Socket.close s; ok end)

  (* ---- every member: the numbers, each call, each option *)
  val linux = List.exists (fn (k, v) => k = "sysname" andalso v = "Linux") (Posix.ProcEnv.uname ())
  val windows = List.exists (fn (k, v) => k = "sysname" andalso v = "Windows") (Posix.ProcEnv.uname ())
  fun errno name = valOf (OS.syserror name)
  fun failsWith (r, names) = r < 0 andalso List.exists (fn n => NetSys.error r = errno n) names
  fun noOption r = failsWith (r, ["noprotoopt"])
  fun bit x = x > 0 andalso Word.andb (Word.fromInt x, Word.fromInt x - 0w1) = 0w0
  fun distinct [] = true
    | distinct (x :: rest) = not (List.exists (fn y => y = x) rest) andalso distinct rest
  val flags = [NetSys.peek, NetSys.oob, NetSys.dontRoute, NetSys.waitAll, NetSys.dontWait]
  val events = [NetSys.readable, NetSys.writable, NetSys.priority, NetSys.hangup, NetSys.failed]
  fun with' (domain, kind) f =
    let val h = NetSys.check ("socket", NetSys.socket (domain, kind, 0, false))
    in (f h before ignore (NetSys.close h)) handle e => (ignore (NetSys.close h); raise e) end
  fun pair f =
    let val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, false)
    in (f (a, b) before List.app (ignore o NetSys.close) [a, b]) handle e => (List.app (ignore o NetSys.close) [a, b]; raise e) end
  fun tcp f = with' (NetSys.inet, NetSys.stream) f
  fun udp f = with' (NetSys.inet, NetSys.dgram) f
  (* a TCP connection over the loopback interface: listener, client, server *)
  fun connection f =
    let
      val addr = Word8Array.array (NetSys.maxAddr, 0w0)
      val l = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, false))
      val _ = NetSys.check ("bind", NetSys.bind (l, loopback))
      val _ = NetSys.check ("listen", NetSys.listen (l, 4))
      val _ = NetSys.check ("localAddr", NetSys.localAddr (l, addr))
      val c = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, false))
      val _ = NetSys.check ("connect", NetSys.connect (c, NetSys.addrAt (addr, 0)))
      val s = NetSys.check ("accept", NetSys.accept (l, false, addr))
      fun done () = List.app (ignore o NetSys.close) [c, s, l]
    in (f (l, c, s) before done ()) handle e => (done (); raise e) end
  fun roundTrip (h, opt, v) = NetSys.setOpt (h, opt, v) = 0 andalso NetSys.getOpt (h, opt) = v
  fun switch (h, opt) = NetSys.setOpt (h, opt, 1) = 0 andalso NetSys.getOpt (h, opt) <> 0
  fun text a n = Byte.unpackString (Word8ArraySlice.slice (a, 0, SOME n))
  (* whether this machine has IPv6 at all: a socket of the family opens *)
  val hasV6 = let val h = NetSys.socket (NetSys.inet6, NetSys.stream, 0, false)
              in h >= 0 andalso (ignore (NetSys.close h); true) end

  val () = T.check ("NetSys.inet/a-socket's-domain", fn () => tcp (fn h => NetSys.getOpt (h, NetSys.Opt.domain) = NetSys.inet))
  val () = T.skipUnless (hasV6, "no IPv6 on this machine") (fn () =>
        T.check ("NetSys.inet6/a-socket's-domain", fn () =>
          with' (NetSys.inet6, NetSys.stream) (fn h => NetSys.getOpt (h, NetSys.Opt.domain) = NetSys.inet6)))
  val () = T.check ("NetSys.unix/a-pair's-domain", fn () => pair (fn (a, _) => NetSys.getOpt (a, NetSys.Opt.domain) = NetSys.unix))
  val () = T.check ("NetSys.stream/a-socket's-kind", fn () => tcp (fn h => NetSys.getOpt (h, NetSys.Opt.kind) = NetSys.stream))
  val () = T.check ("NetSys.dgram/a-socket's-kind", fn () => udp (fn h => NetSys.getOpt (h, NetSys.Opt.kind) = NetSys.dgram))
  val () = T.check ("NetSys.raw/distinct", fn () => distinct [NetSys.stream, NetSys.dgram, NetSys.raw, NetSys.seqpacket])
  val () = T.skipUnless (linux, "Linux makes pairs of records") (fn () =>
        T.check ("NetSys.seqpacket/a-pair's-kind", fn () =>
          let val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.seqpacket, false)
              val k = NetSys.getOpt (a, NetSys.Opt.kind)
          in List.app (ignore o NetSys.close) [a, b]; k = NetSys.seqpacket end))
  val () = T.check ("NetSys.peek/the-bytes-stay", fn () =>
        pair (fn (a, b) =>
          let val buf = Word8Array.array (8, 0w0)
              val _ = NetSys.send (a, bytes "ab", 0)
              val first = NetSys.recv (b, Word8ArraySlice.full buf, NetSys.peek)
              val second = NetSys.recv (b, Word8ArraySlice.full buf, 0)
          in first = 2 andalso second = 2 andalso text buf 2 = "ab" end))
  val () = T.check ("NetSys.oob/a-flag-bit", fn () => bit NetSys.oob andalso distinct flags)
  val () = T.check ("NetSys.dontRoute/a-flag-bit", fn () => bit NetSys.dontRoute andalso distinct flags)
  val () = T.check ("NetSys.waitAll/the-whole", fn () =>
        pair (fn (a, b) =>
          let val buf = Word8Array.array (4, 0w0)
          in NetSys.send (a, bytes "wxyz", 0) = 4 andalso NetSys.recv (b, Word8ArraySlice.full buf, NetSys.waitAll) = 4 end))
  val () = T.check ("NetSys.dontWait/a-blocking-socket-does-not-wait", fn () =>
        pair (fn (_, b) => NetSys.again (NetSys.recv (b, Word8ArraySlice.full (Word8Array.array (4, 0w0)), NetSys.dontWait))))
  val () = T.check ("NetSys.readable/after-a-send", fn () =>
        pair (fn (a, b) => (ignore (NetSys.send (a, bytes "r", 0));
                            Word.andb (Word.fromInt (NetSys.wait (b, NetSys.readable, second)), Word.fromInt NetSys.readable) <> 0w0)))
  val () = T.check ("NetSys.writable/a-fresh-pair", fn () =>
        pair (fn (a, _) => NetSys.wait (a, NetSys.writable, second) = NetSys.writable))
  val () = T.check ("NetSys.priority/an-event-bit", fn () => bit NetSys.priority andalso distinct events)
  val () = T.check ("NetSys.hangup/the-peer-gone", fn () =>
        let val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, false)
            val _ = NetSys.close a
            val seen = NetSys.wait (b, NetSys.readable, second)
        in ignore (NetSys.close b);
           bit NetSys.hangup andalso Word.andb (Word.fromInt seen, Word.fromInt NetSys.readable) <> 0w0
        end)
  val () = T.check ("NetSys.failed/an-event-bit", fn () => bit NetSys.failed andalso distinct events)

  val () = T.check ("NetSys.socket/closed-on-exec", fn () =>
        tcp (fn h => case Posix.FileSys.iodToFD (NetSys.ioDesc h) of
                       SOME fd => windows orelse Posix.IO.FD.anySet (Posix.IO.FD.cloexec, Posix.IO.getfd fd)
                     | NONE => false))
  val () = T.check ("NetSys.socket/non-blocking-where-asked", fn () =>
        let val h = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, true))
            val m = NetSys.nonBlocking (h, NONE)
        in ignore (NetSys.close h); m = 1 end)
  val () = T.check ("NetSys.socketPair/connected", fn () =>
        pair (fn (a, b) => let val buf = Word8Array.array (4, 0w0)
                           in NetSys.send (b, bytes "ba", 0) = 2 andalso NetSys.recv (a, Word8ArraySlice.full buf, 0) = 2 end))
  val () = T.check ("NetSys.nonBlocking/what-it-was", fn () =>
        tcp (fn h => NetSys.nonBlocking (h, SOME true) = 0 andalso NetSys.nonBlocking (h, NONE) = 1
                     andalso NetSys.nonBlocking (h, SOME false) = 1 andalso NetSys.nonBlocking (h, NONE) = 0))
  val () = T.check ("NetSys.bind/address-in-use", fn () =>
        let val addr = Word8Array.array (NetSys.maxAddr, 0w0)
        in
          tcp (fn a =>
            (ignore (NetSys.check ("bind", NetSys.bind (a, loopback)));
             ignore (NetSys.check ("listen", NetSys.listen (a, 1)));
             ignore (NetSys.localAddr (a, addr));
             tcp (fn b => (if windows then ignore (NetSys.setOpt (b, NetSys.Opt.exclusiveAddrUse, 1)) else ();
                           failsWith (NetSys.bind (b, NetSys.addrAt (addr, 0)), ["addrinuse", "acces"])))))
        end)
  val () = T.check ("NetSys.listen/accepts-connections", fn () =>
        tcp (fn h => (ignore (NetSys.bind (h, loopback)); NetSys.listen (h, 2) = 0 andalso NetSys.getOpt (h, NetSys.Opt.acceptConn) = 1)))
  val () = T.check ("NetSys.send/the-peer-gone", fn () =>
        let val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, false)
            val _ = NetSys.close b
            fun go 0 = 0
              | go k = let val r = NetSys.send (a, bytes "lost", 0) in if r < 0 then r else go (k - 1) end
            val r = go 10
        in ignore (NetSys.close a); failsWith (r, ["pipe", "connreset", "connaborted", "notconn"]) end)
  val () = T.check ("NetSys.sendArr/from-an-array", fn () =>
        pair (fn (a, b) =>
          let val src = Word8Array.fromList [0w1, 0w2, 0w3, 0w4]
              val buf = Word8Array.array (4, 0w0)
          in NetSys.sendArr (a, Word8ArraySlice.slice (src, 1, SOME 2), 0) = 2
             andalso NetSys.recv (b, Word8ArraySlice.full buf, 0) = 2 andalso Word8Array.sub (buf, 1) = 0w3 end))
  val () = T.check ("NetSys.sendv/gathered", fn () =>
        pair (fn (a, b) =>
          let val buf = Word8Array.array (16, 0w0)
          in NetSys.sendv (a, [bytes "one ", bytes "", bytes "two"], 0) = 7
             andalso NetSys.recv (b, Word8ArraySlice.slice (buf, 0, SOME 7), NetSys.waitAll) = 7 andalso text buf 7 = "one two" end))
  (* a datagram socket bound to the loopback address, and its address *)
  fun bound f =
    udp (fn h => let val addr = Word8Array.array (NetSys.maxAddr, 0w0)
                 in ignore (NetSys.check ("bind", NetSys.bind (h, loopback)));
                    ignore (NetSys.localAddr (h, addr));
                    f (h, NetSys.addrAt (addr, 0)) end)
  val () = T.check ("NetSys.recvFrom/the-source", fn () =>
        bound (fn (r, at) => bound (fn (s, from) =>
          let val buf = Word8Array.array (16, 0w0)
              val src = Word8Array.array (NetSys.maxAddr, 0w0)
          in NetSys.sendTo (s, bytes "datagram", 0, at) = 8
             andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, src) = 8 andalso NetSys.addrAt (src, 0) = from end)))
  val () = T.check ("NetSys.sendTo/one-datagram", fn () =>
        bound (fn (r, at) => udp (fn s =>
          let val buf = Word8Array.array (16, 0w0)
          in NetSys.sendTo (s, bytes "abc", 0, at) = 3 andalso NetSys.sendTo (s, bytes "de", 0, at) = 2
             andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, Word8Array.array (NetSys.maxAddr, 0w0)) = 3 end)))
  val () = T.check ("NetSys.sendArrTo/from-an-array", fn () =>
        bound (fn (r, at) => udp (fn s =>
          let val buf = Word8Array.array (16, 0w0)
          in NetSys.sendArrTo (s, Word8ArraySlice.full (Word8Array.fromList [0w7, 0w8]), 0, at) = 2
             andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, Word8Array.array (NetSys.maxAddr, 0w0)) = 2
             andalso Word8Array.sub (buf, 1) = 0w8 end)))
  val () = T.check ("NetSys.recvMsg/the-source-in-meta", fn () =>
        bound (fn (r, at) => bound (fn (s, from) =>
          let val buf = Word8Array.array (16, 0w0)
              val meta = Word8Array.array (NetSys.maxAddr + 64, 0w0)
              val n = (ignore (NetSys.sendTo (s, bytes "msg", 0, at)); NetSys.recvMsg (r, Word8ArraySlice.full buf, 0, meta))
          in n = 3 andalso NetSys.addrAt (meta, 2) = from end)))
  val () = T.check ("NetSys.sendMsg/gathered-to-an-address", fn () =>
        bound (fn (r, at) => udp (fn s =>
          let val buf = Word8Array.array (16, 0w0)
          in NetSys.sendMsg (s, [bytes "two ", bytes "parts"], 0, at) = 9
             andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, Word8Array.array (NetSys.maxAddr, 0w0)) = 9
             andalso text buf 9 = "two parts" end)))
  val () = T.check ("NetSys.recvBatch/two-datagrams", fn () =>
        bound (fn (r, at) => udp (fn s =>
          let val buf = Word8Array.array (64, 0w0)
              val meta = Word8Array.array (2 * (5 + NetSys.maxAddr), 0w0)
              val _ = (NetSys.sendTo (s, bytes "first", 0, at), NetSys.sendTo (s, bytes "second", 0, at))
              val _ = NetSys.wait (r, NetSys.readable, second)
              val _ = NetSys.wait (r, NetSys.readable, SOME (Time.fromMilliseconds 20))
              val n = NetSys.recvBatch (r, buf, [(0, 32), (32, 32)], 0, meta)
          in n >= 1 andalso Byte.unpackString (Word8ArraySlice.slice (buf, 0, SOME 5)) = "first" end)))
  val () = T.check ("NetSys.sendBatch/each-to-its-address", fn () =>
        bound (fn (r, at) => udp (fn s =>
          let val buf = Word8Array.array (16, 0w0)
              val src = Word8Array.array (NetSys.maxAddr, 0w0)
              val n = NetSys.sendBatch (s, [(at, bytes "a"), (at, bytes "bb")], 0)
          in n = 2 andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, src) = 1
             andalso NetSys.recvFrom (r, Word8ArraySlice.full buf, 0, src) = 2 end)))
  val () = T.check ("NetSys.shutdown/the-end-for-the-peer", fn () =>
        pair (fn (a, b) => NetSys.shutdown (a, 1) = 0 andalso NetSys.recv (b, Word8ArraySlice.full (Word8Array.array (4, 0w0)), 0) = 0))
  val () = T.check ("NetSys.close/twice", fn () =>
        let val h = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, false))
        in NetSys.close h = 0 andalso NetSys.close h < 0 end)
  val () = T.check ("NetSys.localAddr/the-peer's-peerAddr", fn () =>
        connection (fn (_, c, s) =>
          let val a = Word8Array.array (NetSys.maxAddr, 0w0)
              val b = Word8Array.array (NetSys.maxAddr, 0w0)
          in NetSys.localAddr (c, a) = 7 andalso NetSys.peerAddr (s, b) = 7 andalso NetSys.addrAt (a, 0) = NetSys.addrAt (b, 0) end))
  val () = T.check ("NetSys.peerAddr/not-connected", fn () =>
        tcp (fn h => failsWith (NetSys.peerAddr (h, Word8Array.array (NetSys.maxAddr, 0w0)), ["notconn", "inval"])))
  val () = T.check ("NetSys.sendFile/the-bytes-or-ENOSYS", fn () =>
        let
          val name = "netsys-sendfile.txt"
          val out = TextIO.openOut name
          val () = (TextIO.output (out, "from the file"); TextIO.closeOut out)
          val fd = Posix.FileSys.openf (name, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
          val ok = pair (fn (a, b) =>
                     let val r = NetSys.sendFile (a, SysWord.toInt (Posix.FileSys.fdToWord fd), 5, 8)
                         val buf = Word8Array.array (16, 0w0)
                     in (r = 8 andalso NetSys.recv (b, Word8ArraySlice.slice (buf, 0, SOME 8), NetSys.waitAll) = 8 andalso text buf 8 = "the file")
                        orelse failsWith (r, ["nosys"]) end)
        in Posix.IO.close fd; OS.FileSys.remove name; ok end)

  val () = T.check ("NetSys.Opt.reuseAddr/set", fn () => tcp (fn h => switch (h, NetSys.Opt.reuseAddr)))
  val () = T.check ("NetSys.Opt.reusePort/set-or-none", fn () =>
        tcp (fn h => switch (h, NetSys.Opt.reusePort) orelse (not linux andalso noOption (NetSys.setOpt (h, NetSys.Opt.reusePort, 1)))))
  val () = T.check ("NetSys.Opt.keepAlive/set", fn () => tcp (fn h => switch (h, NetSys.Opt.keepAlive)))
  val () = T.check ("NetSys.Opt.keepIdle/seconds", fn () =>
        tcp (fn h => roundTrip (h, NetSys.Opt.keepIdle, 30) orelse (not linux andalso NetSys.setOpt (h, NetSys.Opt.keepIdle, 30) = 0)))
  val () = T.check ("NetSys.Opt.keepInterval/seconds", fn () =>
        tcp (fn h => roundTrip (h, NetSys.Opt.keepInterval, 5) orelse (not linux andalso NetSys.setOpt (h, NetSys.Opt.keepInterval, 5) = 0)))
  val () = T.check ("NetSys.Opt.keepCount/probes", fn () =>
        tcp (fn h => roundTrip (h, NetSys.Opt.keepCount, 4) orelse (not linux andalso NetSys.setOpt (h, NetSys.Opt.keepCount, 4) = 0)))
  val () = T.check ("NetSys.Opt.sendBuffer/at-least", fn () =>
        tcp (fn h => NetSys.setOpt (h, NetSys.Opt.sendBuffer, 65536) = 0 andalso NetSys.getOpt (h, NetSys.Opt.sendBuffer) >= 65536))
  val () = T.check ("NetSys.Opt.receiveBuffer/at-least", fn () =>
        tcp (fn h => NetSys.setOpt (h, NetSys.Opt.receiveBuffer, 65536) = 0 andalso NetSys.getOpt (h, NetSys.Opt.receiveBuffer) >= 65536))
  val () = T.check ("NetSys.Opt.broadcast/set", fn () => udp (fn h => switch (h, NetSys.Opt.broadcast)))
  val () = T.check ("NetSys.Opt.linger/seconds-plus-one", fn () =>
        tcp (fn h => NetSys.getOpt (h, NetSys.Opt.linger) = 0 andalso NetSys.setOpt (h, NetSys.Opt.linger, 3) = 0
                     andalso NetSys.getOpt (h, NetSys.Opt.linger) = 4 andalso NetSys.setOpt (h, NetSys.Opt.linger, ~1) = 0
                     andalso NetSys.getOpt (h, NetSys.Opt.linger) = 0))
  val () = T.check ("NetSys.Opt.error/none-waiting", fn () => tcp (fn h => NetSys.getOpt (h, NetSys.Opt.error) = 0))
  val () = T.check ("NetSys.Opt.kind/read-only", fn () => udp (fn h => NetSys.setOpt (h, NetSys.Opt.kind, 0) < 0))
  val () = T.check ("NetSys.Opt.bindToDevice/as-bytes", fn () =>
        udp (fn h => let val r = NetSys.setOptBytes (h, NetSys.Opt.bindToDevice, "lo")
                     in r = 0 orelse failsWith (r, ["perm", "acces", "noprotoopt", "nodev"]) end))
  val () = T.check ("NetSys.Opt.noDelay/set", fn () => tcp (fn h => switch (h, NetSys.Opt.noDelay)))
  val () = T.skipUnless (linux, "an option of Linux") (fn () =>
        (T.check ("NetSys.Opt.userTimeout/milliseconds", fn () => tcp (fn h => roundTrip (h, NetSys.Opt.userTimeout, 5000)));
         T.check ("NetSys.Opt.notSentLowWater/bytes", fn () => tcp (fn h => roundTrip (h, NetSys.Opt.notSentLowWater, 16384)));
         T.check ("NetSys.Opt.cork/set", fn () => tcp (fn h => switch (h, NetSys.Opt.cork)));
         T.check ("NetSys.Opt.udpSegment/bytes", fn () => udp (fn h => roundTrip (h, NetSys.Opt.udpSegment, 1000)));
         T.check ("NetSys.Opt.udpGro/set", fn () => udp (fn h => switch (h, NetSys.Opt.udpGro)));
         T.check ("NetSys.Opt.receiveLowWater/bytes", fn () => tcp (fn h => roundTrip (h, NetSys.Opt.receiveLowWater, 2)));
         T.check ("NetSys.Opt.peerCredentials/this-process", fn () =>
           pair (fn (a, _) =>
             let val out = Word8Array.array (12, 0w0)
                 fun u32 i = List.foldl (fn (k, n) => n * 256 + Word8.toInt (Word8Array.sub (out, i + k))) 0 [0, 1, 2, 3]
             in NetSys.getOptBytes (a, NetSys.Opt.peerCredentials, out) = 12
                andalso u32 0 = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())) end))))
  val () = T.check ("NetSys.Opt.fastOpen/a-listener's-queue", fn () =>
        tcp (fn h => let val r = NetSys.setOpt (h, NetSys.Opt.fastOpen, 5)
                     in r = 0 orelse (not linux andalso failsWith (r, ["noprotoopt", "opnotsupp", "inval"])) end))
  val () = T.skipUnless (hasV6, "no IPv6 on this machine") (fn () =>
        T.check ("NetSys.Opt.v6Only/both-ways", fn () =>
          with' (NetSys.inet6, NetSys.stream) (fn h => roundTrip (h, NetSys.Opt.v6Only, 1) andalso roundTrip (h, NetSys.Opt.v6Only, 0))))
  val () = T.check ("NetSys.Opt.ttl/hops", fn () => udp (fn h => roundTrip (h, NetSys.Opt.ttl, 7)))
  val () = T.check ("NetSys.Opt.trafficClass/with-ECN", fn () =>
        udp (fn h => NetSys.setOpt (h, NetSys.Opt.trafficClass, 0x22) = 0 andalso (not linux orelse NetSys.getOpt (h, NetSys.Opt.trafficClass) = 0x22)))
  val () = T.check ("NetSys.Opt.dontFragment/set-or-none", fn () =>
        udp (fn h => switch (h, NetSys.Opt.dontFragment) orelse (not linux andalso noOption (NetSys.setOpt (h, NetSys.Opt.dontFragment, 1)))))
  val () = T.check ("NetSys.Opt.mtu/of-a-connected-socket", fn () =>
        bound (fn (_, at) => udp (fn h =>
          (ignore (NetSys.connect (h, at));
           let val m = NetSys.getOpt (h, NetSys.Opt.mtu) in m >= 576 orelse (not linux andalso noOption m) end))))
  val () = T.check ("NetSys.Opt.multicastTtl/hops", fn () => udp (fn h => roundTrip (h, NetSys.Opt.multicastTtl, 3)))
  val () = T.check ("NetSys.Opt.multicastLoop/off", fn () => udp (fn h => roundTrip (h, NetSys.Opt.multicastLoop, 0)))
  val () = T.check ("NetSys.Opt.multicastInterface/the-default", fn () => udp (fn h => NetSys.setOpt (h, NetSys.Opt.multicastInterface, 0) = 0))
  (* a group of the administratively scoped range, on the default interface *)
  val group = "\000\000\000\000" ^ "\004\000\000\239\255\001\001" ^ "\000"
  val () = T.check ("NetSys.Opt.join/a-group", fn () =>
        udp (fn h => let val r = NetSys.setOptBytes (h, NetSys.Opt.join, group)
                     in r = 0 orelse failsWith (r, ["nodev", "addrnotavail", "netunreach"]) end))
  val () = T.check ("NetSys.Opt.leave/the-group-joined", fn () =>
        udp (fn h => if NetSys.setOptBytes (h, NetSys.Opt.join, group) = 0
                     then NetSys.setOptBytes (h, NetSys.Opt.leave, group) = 0
                     else failsWith (NetSys.setOptBytes (h, NetSys.Opt.leave, group), ["addrnotavail", "nodev", "inval", "netunreach", "noent"])))
  val () = T.check ("NetSys.Opt.receivePacketInfo/set", fn () => udp (fn h => switch (h, NetSys.Opt.receivePacketInfo)))
  val () = T.check ("NetSys.Opt.receiveTrafficClass/set-or-none", fn () =>
        udp (fn h => switch (h, NetSys.Opt.receiveTrafficClass) orelse (not linux andalso noOption (NetSys.setOpt (h, NetSys.Opt.receiveTrafficClass, 1)))))
  val () = T.check ("NetSys.Opt.receiveHopLimit/set", fn () => udp (fn h => switch (h, NetSys.Opt.receiveHopLimit)))
  val () = T.check ("NetSys.Opt.tcpInfo/of-a-connection", fn () =>
        connection (fn (_, c, _) =>
          let val out = Word8Array.array (64, 0w0)
              val n = NetSys.getOptBytes (c, NetSys.Opt.tcpInfo, out)
          in n >= 24 orelse (not linux andalso noOption n) end))
  val () = T.check ("NetSys.Opt.oobInline/set", fn () => tcp (fn h => switch (h, NetSys.Opt.oobInline)))
  val () = T.check ("NetSys.Opt.dontRoute/set", fn () => udp (fn h => switch (h, NetSys.Opt.dontRoute) orelse (windows andalso noOption (NetSys.setOpt (h, NetSys.Opt.dontRoute, 1)))))
  val () = T.check ("NetSys.Opt.debug/read", fn () => tcp (fn h => NetSys.getOpt (h, NetSys.Opt.debug) >= 0 orelse noOption (NetSys.getOpt (h, NetSys.Opt.debug))))
  val () = T.check ("NetSys.Opt.nread/what-waits", fn () =>
        pair (fn (a, b) => (ignore (NetSys.send (a, bytes "abc", 0)); ignore (NetSys.wait (b, NetSys.readable, second));
                            NetSys.getOpt (b, NetSys.Opt.nread) = 3)))
  val () = T.check ("NetSys.Opt.atMark/no-mark", fn () => connection (fn (_, c, _) => NetSys.getOpt (c, NetSys.Opt.atMark) = 0))
  val () = T.check ("NetSys.Opt.domain/read-only", fn () => tcp (fn h => NetSys.setOpt (h, NetSys.Opt.domain, 1) < 0))
  val () = T.check ("NetSys.Opt.exclusiveAddrUse/Windows'", fn () =>
        tcp (fn h => if windows then roundTrip (h, NetSys.Opt.exclusiveAddrUse, 1) else noOption (NetSys.setOpt (h, NetSys.Opt.exclusiveAddrUse, 1))))
  val () = T.check ("NetSys.Opt.acceptConn/not-yet", fn () => tcp (fn h => NetSys.getOpt (h, NetSys.Opt.acceptConn) = 0))

  val () = T.check ("NetSys.getOpt/an-unknown-option", fn () => tcp (fn h => NetSys.getOpt (h, 999) < 0))
  val () = T.check ("NetSys.setOpt/a-closed-socket", fn () =>
        let val h = NetSys.check ("socket", NetSys.socket (NetSys.inet, NetSys.stream, 0, false))
        in ignore (NetSys.close h); NetSys.setOpt (h, NetSys.Opt.noDelay, 1) < 0 end)
  val () = T.check ("NetSys.setOptBytes/not-a-record-option", fn () => udp (fn h => NetSys.setOptBytes (h, NetSys.Opt.ttl, "x") < 0))
  val () = T.check ("NetSys.getOptBytes/not-a-record-option", fn () => udp (fn h => NetSys.getOptBytes (h, NetSys.Opt.ttl, Word8Array.array (8, 0w0)) < 0))

  val () = T.check ("NetSys.wait/the-limit", fn () =>
        pair (fn (_, b) => NetSys.wait (b, NetSys.readable, SOME (Time.fromMilliseconds 10)) = 0))
  val () = T.check ("NetSys.Poller.create/a-set", fn () =>
        let val p = NetSys.Poller.create false in p >= 0 andalso NetSys.Poller.close p = 0 end)
  val () = T.check ("NetSys.Poller.control/forget", fn () =>
        pair (fn (a, b) =>
          let val p = NetSys.check ("create", NetSys.Poller.create false)
              val records = Word8Array.array (16, 0w0)
              val _ = NetSys.Poller.control (p, b, NetSys.readable, 1)
              val _ = NetSys.send (a, bytes "x", 0)
              val _ = NetSys.Poller.control (p, b, 0, 1)
              val n = NetSys.Poller.wait (p, records, SOME (Time.fromMilliseconds 10))
          in ignore (NetSys.Poller.close p); n = 0 end))
  val () = T.check ("NetSys.Poller.wait/level-triggered", fn () =>
        pair (fn (a, b) =>
          let val p = NetSys.check ("create", NetSys.Poller.create false)
              val records = Word8Array.array (16, 0w0)
              val _ = NetSys.Poller.control (p, b, NetSys.readable, 9)
              val _ = NetSys.send (a, bytes "x", 0)
              val one = NetSys.Poller.wait (p, records, second)
              val again = NetSys.Poller.wait (p, records, second)
          in ignore (NetSys.Poller.close p); one = 1 andalso again = 1 end))
  val () = T.check ("NetSys.Poller.close/twice", fn () =>
        let val p = NetSys.check ("create", NetSys.Poller.create true) in NetSys.Poller.close p = 0 andalso NetSys.Poller.close p < 0 end)
  val () = T.check ("NetSys.Poller.backend/a-name", fn () =>
        let val p = NetSys.check ("create", NetSys.Poller.create false)
            val q = NetSys.check ("create", NetSys.Poller.create true)
            val b = NetSys.Poller.backend p
            val c = NetSys.Poller.backend q
        in ignore (NetSys.Poller.close p); ignore (NetSys.Poller.close q);
           (if linux then b = "epoll" else if windows then b = "wsapoll" else b = "poll")
           andalso (if windows then c = "wsapoll" else c = "poll")
        end)
  val () = T.raises ("NetSys.Resolver/no-such-name", fn NetSys.Resolver k => k >= 1 andalso k <= 3 | _ => false, fn () =>
        ignore (NetSys.resolve {host = "no-such-host.invalid", service = "", family = 0, kind = 1, flags = 0}))
  val () = T.check ("NetSys.nameInfo/numeric", fn () => NetSys.nameInfo ("\004\000\080\127\000\000\001", 3) = ("127.0.0.1", "80"))
  val () = T.check ("NetSys.interfaceIndex/of-each-interface", fn () =>
        List.all (fn {name, index, ...} => NetSys.interfaceIndex name = index) (NetSys.interfaces ())
        andalso NetSys.interfaceIndex "no-such-interface0" = 0)
  val () = T.check ("NetSys.interfaceName/of-each-index", fn () =>
        List.all (fn {name, index, ...} => NetSys.interfaceName index = name) (NetSys.interfaces ())
        andalso NetSys.interfaceName 999999 = "")
  val () = T.check ("NetSys.icmpEcho/Windows'-or-ENOSYS", fn () =>
        let val out = Word8Array.array (5 + NetSys.maxAddr, 0w0)
            val r = NetSys.icmpEcho ("\004\000\000\127\000\000\001", "ping", second, out)
        in if windows then r > 5 else failsWith (r, ["nosys"]) end)
  val () = T.check ("NetSys.toSocket/fromSocket's-inverse", fn () =>
        let val s : INetSock.dgram_sock = INetSock.UDP.socket ()
            val h = NetSys.fromSocket s
            val s' : INetSock.dgram_sock = NetSys.toSocket h
        in NetSys.fromSocket s' = h before Socket.close s' end)
  val () = T.check ("NetSys.ioDesc/a-socket", fn () => tcp (fn h => OS.IO.kind (NetSys.ioDesc h) = OS.IO.Kind.socket))
  val () = T.check ("NetSys.stableBytes/positive-or-none", fn () => case NetSys.stableBytes () of NONE => true | SOME n => n > 0)
end
