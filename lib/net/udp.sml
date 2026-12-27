(* The datagram sockets, whole: the library's own (NetLoop and NetCompat
   take them apart); a program sees Udp, below. *)
structure UdpImpl =
struct
  datatype socket = Socket of {driver : NetDriver.t, sock : int ref,
                               readDeadline : NetDeadline.t ref, writeDeadline : NetDeadline.t ref,
                               onClose : (unit -> unit) list ref}
  type received = NetDriver.received
  type sending = NetDriver.sending

  fun make (driver, h) =
    Socket {driver = driver, sock = ref h, readDeadline = ref NetDeadline.never, writeDeadline = ref NetDeadline.never,
            onClose = ref []}
  fun whenClosed (Socket {onClose, ...}, f) = onClose := f :: !onClose
  fun readDeadlineOf (Socket {readDeadline, ...}) = !readDeadline
  fun writeDeadlineOf (Socket {writeDeadline, ...}) = !writeDeadline

  fun handleOf (Socket {sock, ...}, operation) =
    let val h = !sock in if h < 0 then NetError.raiseKind (NetError.Closed, operation, NONE) else h end
  fun driverOf (Socket {driver, ...}) = driver

  fun domainOf v = case v of IpAddr.V4 => NetDriver.Inet | IpAddr.V6 => NetDriver.Inet6
  fun versionOf (SockAddr.Ip {addr, ...}) = IpAddr.version addr
    | versionOf _ = NetError.raiseKind (NetError.Unsupported, "udp", NONE)

  fun unbound v =
    let val d = NetDriver.current ()
    in make (d, #socket d (domainOf v, NetDriver.Dgram, 17)) end

  fun bind' {addr = at, settings} =
    let
      val d = NetDriver.current ()
      val v = versionOf at
      val h = #socket d (domainOf v, NetDriver.Dgram, 17)
    in
      ((if (case at of SockAddr.Ip {addr, ...} => addr = IpAddr.anyV6 | _ => false)
        then SockOpt.apply (SockOpt.set (SockOpt.v6Only, false), d, h) handle NetError.Error _ => ()
        else ();
        List.app (fn s => SockOpt.apply (s, d, h)) settings;
        #bind d (h, at);
        make (d, h))
       handle e => (#close d h handle _ => (); raise e))
    end

  fun bind at = bind' {addr = at, settings = []}

  fun connect (s as Socket {driver, writeDeadline, ...}, a) =
    #connect driver (handleOf (s, "connect"), a, !writeDeadline)

  fun whole (sl, n, address) =
    if n < Word8VectorSlice.length sl
    then raise NetError.Error {kind = NetError.MessageTooLong, operation = "send", address = address, transferred = n}
    else ()

  fun sendTo (s as Socket {driver, writeDeadline, ...}, a, sl) =
    whole (sl, #sendTo driver (handleOf (s, "send"), a, sl, !writeDeadline), SOME a)
  fun send (s as Socket {driver, writeDeadline, ...}, sl) =
    whole (sl, #send driver (handleOf (s, "send"), [sl], !writeDeadline), NONE)
  fun recvFrom (s as Socket {driver, readDeadline, ...}, sl) = #recvFrom driver (handleOf (s, "receive"), sl, !readDeadline)
  fun recv (s as Socket {driver, readDeadline, ...}, sl) = #recv driver (handleOf (s, "receive"), sl, !readDeadline)
  fun recvMsg (s as Socket {driver, readDeadline, ...}, sl) = #recvMsg driver (handleOf (s, "receive"), sl, !readDeadline)
  fun sendMsg (s as Socket {driver, writeDeadline, ...}, sending : sending, slices) =
    let
      val n = #sendMsg driver (handleOf (s, "send"), sending, slices, !writeDeadline)
      val total = List.foldl (fn (sl, k) => k + Word8VectorSlice.length sl) 0 slices
    in
      if n < total
      then raise NetError.Error {kind = NetError.MessageTooLong, operation = "send", address = #destination sending, transferred = n}
      else ()
    end
  fun recvBatch (s as Socket {driver, readDeadline, ...}, slices) =
    if null slices then (ignore (handleOf (s, "receive")); [])
    else #recvBatch driver (handleOf (s, "receive"), slices, !readDeadline)
  fun sendBatch (s as Socket {driver, writeDeadline, ...}, datagrams) =
    if null datagrams then (ignore (handleOf (s, "send")); 0)
    else #sendBatch driver (handleOf (s, "send"), datagrams, !writeDeadline)

  fun membership (opt, s as Socket {driver, ...}, {group, interface, source}) =
    let
      val value = NetCodec.be32 (getOpt (interface, 0)) ^ NetCodec.encodeIp group
                  ^ (case source of SOME a => NetCodec.encodeIp a | NONE => NetCodec.none)
    in #setOptBytes driver (handleOf (s, "membership"), opt, value) end
  fun join (s, m) = membership (NetSys.Opt.join, s, m)
  fun leave (s, m) = membership (NetSys.Opt.leave, s, m)

  fun localAddr (s as Socket {driver, ...}) = #localAddr driver (handleOf (s, "localAddr"))
  val getReadDeadline = readDeadlineOf
  val getWriteDeadline = writeDeadlineOf
  fun setReadDeadline (Socket {readDeadline, ...}, d) = readDeadline := d
  fun setWriteDeadline (Socket {writeDeadline, ...}, d) = writeDeadline := d
  fun get (s as Socket {driver, ...}, k) = SockOpt.read (k, driver, handleOf (s, "get " ^ SockOpt.name k))
  fun set (s as Socket {driver, ...}, k, v) = SockOpt.apply (SockOpt.set (k, v), driver, handleOf (s, "set " ^ SockOpt.name k))
  fun close (Socket {driver, sock, onClose, ...}) =
    let val h = !sock
    in
      if h < 0 then ()
      else (sock := ~1;
            (let val fs = !onClose in onClose := []; List.app (fn f => f ()) fs end handle _ => ());
            #close driver h)
    end
  fun isClosed (Socket {sock, ...}) = !sock < 0
  fun release (s as Socket {sock, onClose, ...}) =
    let val h = handleOf (s, "release")
    in
      sock := ~1;
      (let val fs = !onClose in onClose := []; List.app (fn f => f ()) fs end handle _ => ());
      h
    end
end

(* Implements: UDP *)
structure Udp :> UDP where type socket = UdpImpl.socket = UdpImpl
