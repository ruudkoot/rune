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
          fun at i = Word8.toInt (Word8Array.sub (buffer, i))
          fun u16 i = at i * 256 + at (i + 1)
          val offsetOpt =
            if raw andalso not v6 then
              if n < 20 then NONE
              else
                let val ihl = (at 0 mod 16) * 4
                in if ihl < 20 orelse n - ihl < 8 then NONE else SOME ihl end
            else if n < 8 then NONE
            else SOME 0
        in
          case offsetOpt of
            NONE => receive ()
          | SOME offset =>
              let
                val t = at offset
                val code = at (offset + 1)
                val gotId = u16 (offset + 4)
                val got = u16 (offset + 6)
                fun matchesQuoted () =
                  let
                    val qStart = offset + 8
                  in
                    if not raw then true
                    else if v6 then
                      (* Quoted IPv6 header (40 bytes) + 8 bytes of original ICMPv6 request *)
                      n - qStart >= 48
                      andalso at (qStart + 40) = requestType
                      andalso u16 (qStart + 44) = id
                      andalso u16 (qStart + 46) = seq
                    else
                      if n - qStart < 20 then false
                      else
                        let val qIhl = (at qStart mod 16) * 4
                        in
                          qIhl >= 20
                          andalso n - qStart - qIhl >= 8
                          andalso at (qStart + qIhl) = requestType
                          andalso u16 (qStart + qIhl + 4) = id
                          andalso u16 (qStart + qIhl + 6) = seq
                        end
                  end
              in
                if t = replyType andalso code = 0 andalso got = seq andalso (not raw orelse gotId = id) then
                  let
                    val now = NetDeadline.clock ()
                    val rtt = if Time.< (now, start) then Time.zeroTime else Time.- (now, start)
                  in
                    {from = getOpt (SockAddr.addr (#source info), to), rtt = rtt,
                     hopLimit = #hopLimit info, sequence = seq}
                  end
                else if t = unreachable andalso matchesQuoted () then
                  let val kind = if code = 0 then NetError.NetworkUnreachable else NetError.HostUnreachable
                  in NetError.raiseKind (kind, "echo", SOME (SockAddr.ip (to, 0))) end
                else receive ()
              end
        end
    in
      ((ignore (#sendTo d (h, SockAddr.ip (to, 0), Word8VectorSlice.full message, deadline));
        receive ()) before #close d h)
      handle e => (#close d h handle _ => (); raise e)
    end

  fun echo {to, payload, deadline} =
    if NetDeadline.expired deadline then
      NetError.raiseKind (NetError.TimedOut, "echo", SOME (SockAddr.ip (to, 0)))
    else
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
