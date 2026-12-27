(* Implements: TCP *)
structure Tcp :> TCP =
struct
  type conn = NetConn.conn
  type listener = NetConn.listener

  val defaultAttemptDelay = Time.fromMilliseconds 250

  fun domainOf (SockAddr.Ip {addr, ...}) =
        (case IpAddr.version addr of IpAddr.V4 => NetDriver.Inet | IpAddr.V6 => NetDriver.Inet6)
    | domainOf _ = NetDriver.Local
  fun protocolOf (SockAddr.Ip _) = 6
    | protocolOf _ = 0

  (* a socket of d, given the settings; closed where they fail *)
  fun newSocket (d : NetDriver.t, remote, settings) =
    let val h = #socket d (domainOf remote, NetDriver.Stream, protocolOf remote)
    in (List.app (fn s => SockOpt.apply (s, d, h)) settings; h) handle e => (#close d h handle _ => (); raise e) end

  fun connect' {remote, source, deadline, settings} =
    let
      val d = NetDriver.current ()
      val h = newSocket (d, remote, settings)
    in
      (case source of SOME s => #bind d (h, s) | NONE => ();
       #connect d (h, remote, deadline);
       NetConnImpl.make (d, h, SOME remote))
      handle e => (#close d h handle _ => (); raise e)
    end

  fun connect remote = connect' {remote = remote, source = NONE, deadline = NetDeadline.never, settings = []}

  (* the addresses interleaved by family, starting with the first's
     (RFC 8305, 4) *)
  fun interleave addrs =
    case addrs of
      [] => []
    | first :: _ =>
        let
          val v = IpAddr.version first
          val (same, other) = List.partition (fn a => IpAddr.version a = v) addrs
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) = x :: y :: merge (xs, ys)
        in merge (same, other) end

  fun clamp t =
    if Time.< (t, Time.fromMilliseconds 100) then Time.fromMilliseconds 100
    else if Time.> (t, Time.fromSeconds 2) then Time.fromSeconds 2
    else t

  datatype attempt_start = Connected of conn | Started | FailedAttempt

  fun connectHost' {host, port, resolver, family, deadline, attemptDelay, settings} =
    if NetDeadline.expired deadline then NetError.raiseKind (NetError.TimedOut, "connect " ^ host, NONE)
    else
      let
        val d = NetDriver.current ()
        val delay = clamp attemptDelay
        val addrs = interleave (NetResolver.lookup (resolver, {host = host, family = family, deadline = deadline}))
        val () = if NetDeadline.expired deadline then NetError.raiseKind (NetError.TimedOut, "connect " ^ host, NONE) else ()
        val poller = #poller d ()
        val pollerClosed = ref false
        (* the attempts in flight: (token, handle, address) *)
        val flying = ref []
        val serial = ref 0
        val lastError = ref NONE
        fun closeAll () =
          (List.app (fn (_, h, _) => (#update poller (h, 0, 0) handle _ => (); #close d h handle _ => ())) (!flying);
           flying := [];
           if not (!pollerClosed) then (pollerClosed := true; #close poller () handle _ => ()) else ())
        fun won (h, a) =
          let val others = List.filter (fn (_, h', _) => h' <> h) (!flying)
          in
            #update poller (h, 0, 0) handle _ => ();
            flying := others;
            closeAll ();
            NetConnImpl.make (d, h, SOME a)
          end
        (* begin an attempt: Connected where it connected at once, Started if in flight, FailedAttempt on immediate error *)
        fun start addr =
          let val a = SockAddr.ip (addr, port)
          in
            (let val h = newSocket (d, a, settings)
             in
               (if #startConnect d (h, a) then Connected (won (h, a))
                else
                  (serial := !serial + 1;
                   #update poller (h, NetDriver.writable, !serial);
                   flying := (!serial, h, a) :: !flying;
                   Started))
               handle NetError.Error e => (#close d h handle _ => (); lastError := SOME e; FailedAttempt)
             end)
            handle NetError.Error e => (lastError := SOME e; FailedAttempt)
          end
        fun failed () =
          case !lastError of
            SOME e => raise NetError.Error e
          | NONE => NetError.raiseKind (NetError.NameNotFound, "connect " ^ host, NONE)
        fun loop (pending, nextAt) =
          if NetDeadline.expired deadline then (closeAll (); NetError.raiseKind (NetError.TimedOut, "connect " ^ host, NONE))
          else if null (!flying) andalso null pending then (closeAll (); failed ())
          else if null (!flying) orelse (not (null pending) andalso NetDeadline.expired nextAt) then
            (case pending of
               addr :: rest =>
                 (case start addr of
                    Connected c => c
                  | Started => loop (rest, NetDeadline.after delay)
                  | FailedAttempt => loop (rest, NetDeadline.now ()))
             | [] => loop ([], NetDeadline.never))
          else
            let
              val until = if null pending then deadline else NetDeadline.earlier (deadline, nextAt)
              val ready = #wait poller (until, 16)
              fun finish ([], anyFailed) = (NONE, anyFailed)
                | finish ((token, _) :: rest, anyFailed) =
                    case List.find (fn (t, _, _) => t = token) (!flying) of
                      NONE => finish (rest, anyFailed)
                    | SOME (_, h, a) =>
                        ((#finishConnect d (h, a); (SOME (won (h, a)), anyFailed))
                         handle NetError.Error e =>
                           (#update poller (h, 0, 0) handle _ => ();
                            #close d h handle _ => ();
                            flying := List.filter (fn (_, h', _) => h' <> h) (!flying);
                            lastError := SOME e;
                            finish (rest, true)))
            in
              case finish (ready, false) of
                (SOME c, _) => c
              | (NONE, anyFailed) =>
                  (* a failure starts the next attempt at once (RFC 8305, 5) *)
                  if null (!flying) orelse anyFailed then loop (pending, NetDeadline.now ())
                  else loop (pending, nextAt)
            end
      in
        loop (addrs, NetDeadline.now ()) handle e => (closeAll () handle _ => (); raise e)
      end

  fun connectHost (host, port) =
    connectHost' {host = host, port = port, resolver = NetResolver.system, family = NetResolver.AnyFamily,
                  deadline = NetDeadline.never, attemptDelay = defaultAttemptDelay, settings = []}

  fun unspecifiedV6 (SockAddr.Ip {addr, ...}) = addr = IpAddr.anyV6
    | unspecifiedV6 _ = false

  fun bindListen (d : NetDriver.t, addr, backlog, settings) =
    let
      val h = #socket d (domainOf addr, NetDriver.Stream, protocolOf addr)
    in
      ((case addr of SockAddr.Ip _ => SockOpt.apply (SockOpt.set (SockOpt.reuseAddress, true), d, h) | _ => ();
        if unspecifiedV6 addr then SockOpt.apply (SockOpt.set (SockOpt.v6Only, false), d, h) else ();
        List.app (fn s => SockOpt.apply (s, d, h)) settings;
        #bind d (h, addr);
        #listen d (h, backlog);
        h)
       handle e => (#close d h handle _ => (); raise e))
    end

  fun listen' {addr, backlog, settings} =
    let
      val d = NetDriver.current ()
      val h = bindListen (d, addr, backlog, settings)
    in
      NetConnImpl.makeListener (d, [h], [#localAddr d h])
      handle e => (#close d h handle _ => (); raise e)
    end

  fun listen addr = listen' {addr = addr, backlog = 1024, settings = []}

  fun listenAny port =
    let
      val d = NetDriver.current ()
      fun v4 p = bindListen (d, SockAddr.ip (IpAddr.anyV4, p), 1024, [])
      fun v4Listener p =
        let val h4 = v4 p
        in
          NetConnImpl.makeListener (d, [h4], [#localAddr d h4])
          handle e => (#close d h4 handle _ => (); raise e)
        end
    in
      let
        val h6 = #socket d (NetDriver.Inet6, NetDriver.Stream, 6)
      in
        let
          val dual = (SockOpt.apply (SockOpt.set (SockOpt.v6Only, false), d, h6); true)
                     handle NetError.Error _ => (SockOpt.apply (SockOpt.set (SockOpt.v6Only, true), d, h6) handle _ => (); false)
          val () = SockOpt.apply (SockOpt.set (SockOpt.reuseAddress, true), d, h6)
          val () = #bind d (h6, SockAddr.ip (IpAddr.anyV6, port))
          val () = #listen d (h6, 1024)
          val addr6 = #localAddr d h6
        in
          if dual then NetConnImpl.makeListener (d, [h6], [addr6])
          else
            let
              val h4 = v4 (getOpt (SockAddr.port addr6, port))
              val addr4 = #localAddr d h4 handle e => (#close d h4 handle _ => (); raise e)
            in NetConnImpl.makeListener (d, [h6, h4], [addr6, addr4]) end
        end
        handle NetError.Error _ => (#close d h6 handle _ => (); v4Listener port)
      end
      handle NetError.Error {kind = NetError.Unsupported, ...} => v4Listener port
    end

  fun info c =
    let
      val d = NetConnImpl.driverOf c
      val v = #getOptBytes d (NetConnImpl.handleOf (c, "info"), NetSys.Opt.tcpInfo, 24)
      fun at i = Word8.toInt (Word8Vector.sub (v, i))
      fun u32 i = ((at i * 256 + at (i + 1)) * 256 + at (i + 2)) * 256 + at (i + 3)
      fun micros n = Time.fromMicroseconds (IntInf.fromInt n)
      fun cwnd () =
        let val hi = u32 8 and lo = u32 12
        in if hi >= 1073741824 then valOf Int.maxInt else hi * 4294967296 + lo end
    in
      if Word8Vector.length v < 24 then NONE
      else SOME {rtt = micros (u32 0), rttVariance = micros (u32 4),
                 congestionWindow = cwnd (), segmentSize = u32 16, retransmits = u32 20}
    end
    handle NetError.Error {kind = NetError.Unsupported, ...} => NONE
end
