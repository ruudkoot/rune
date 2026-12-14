(* Implements: ICMP *)
structure Icmp :> ICMP =
struct
  type reply = {from : IpAddr.t, rtt : Time.time, hopLimit : int option, sequence : int}

  fun checksum v =
    let
      val n = Word8Vector.length v
      fun byte i = if i < n then Word8.toInt (Word8Vector.sub (v, i)) else 0
      fun sum (i, acc) = if i >= n then acc else sum (i + 2, acc + byte i * 256 + byte (i + 1))
      fun fold s = if s > 65535 then fold (s mod 65536 + s div 65536) else s
    in Word.fromInt (65535 - fold (sum (0, 0))) end

  val sequence = ref 0

  fun be16 n = [Word8.fromInt (n div 256 mod 256), Word8.fromInt (n mod 256)]

  fun bySocket (d : NetDriver.t, to, payload, deadline, seq) =
    let
      val v6 = IpAddr.version to = IpAddr.V6
      val domain = if v6 then NetDriver.Inet6 else NetDriver.Inet
      val protocol = if v6 then 58 else 1
      val requestType = if v6 then 128 else 8
      val replyType = if v6 then 129 else 0
      val unreachable = if v6 then 1 else 3
      val (h, raw) =
        (#socket d (domain, NetDriver.Dgram, protocol), false)
        handle NetError.Error {kind, ...} =>
          if kind = NetError.PermissionDenied orelse kind = NetError.Unsupported
          then (#socket d (domain, NetDriver.Raw, protocol), true)
          else NetError.raiseKind (kind, "echo", SOME (SockAddr.ip (to, 0)))
      val id = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())) mod 65536
      fun header sum = Word8Vector.fromList ([Word8.fromInt requestType, 0w0] @ be16 sum @ be16 id @ be16 seq)
      val sum = if v6 then 0 else Word.toInt (checksum (Word8Vector.concat [header 0, payload]))
      val message = Word8Vector.concat [header sum, payload]
      val () = SockOpt.apply (SockOpt.set (SockOpt.receiveHopLimit, true), d, h) handle NetError.Error _ => ()
      val start = NetDeadline.clock ()
      val buffer = Word8Array.array (65536, 0w0)
      fun receive () =
        let
          val (n, info : NetDriver.received) = #recvMsg d (h, Word8ArraySlice.full buffer, deadline)
          fun at i = if i < n then Word8.toInt (Word8Array.sub (buffer, i)) else ~1
          val offset = if raw andalso not v6 then (at 0 mod 16) * 4 else 0
          val t = at offset
          val got = at (offset + 6) * 256 + at (offset + 7)
          val gotId = at (offset + 4) * 256 + at (offset + 5)
        in
          if t = replyType andalso got = seq andalso (not raw orelse gotId = id) then
            {from = getOpt (SockAddr.addr (#source info), to), rtt = Time.- (NetDeadline.clock (), start),
             hopLimit = #hopLimit info, sequence = seq}
          else if t = unreachable then NetError.raiseKind (NetError.HostUnreachable, "echo", SOME (SockAddr.ip (to, 0)))
          else receive ()
        end
    in
      ((ignore (#sendTo d (h, SockAddr.ip (to, 0), Word8VectorSlice.full message, deadline));
        receive ()) before #close d h)
      handle e => (#close d h handle _ => (); raise e)
    end

  fun echo {to, payload, deadline} =
    let
      val d = NetDriver.current ()
      val seq = (sequence := (!sequence + 1) mod 65536; !sequence)
    in
      case #icmpEcho d (to, payload, deadline) of
        SOME {rtt, hopLimit, from} => {from = from, rtt = rtt, hopLimit = hopLimit, sequence = seq}
      | NONE => bySocket (d, to, payload, deadline, seq)
    end

  fun ping a =
    #rtt (echo {to = a, payload = Word8Vector.tabulate (56, fn i => Word8.fromInt i),
                deadline = NetDeadline.after (Time.fromSeconds 4)})
end
