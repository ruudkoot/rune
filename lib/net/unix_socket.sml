(* Implements: UNIX_SOCKET *)
structure UnixSocket :> UNIX_SOCKET =
struct
  type conn = NetConn.conn
  type listener = NetConn.listener
  type dgram = UdpImpl.socket

  fun connectTo a = Tcp.connect' {remote = a, source = NONE, deadline = NetDeadline.never, settings = []}
  fun connect path = connectTo (SockAddr.Unix path)
  fun connectAbstract name = connectTo (SockAddr.UnixAbstract name)
  fun listenAt a = Tcp.listen' {addr = a, backlog = 1024, settings = []}
  fun listen path = listenAt (SockAddr.Unix path)
  fun listenAbstract name = listenAt (SockAddr.UnixAbstract name)

  fun pair () =
    let
      val d = NetDriver.current ()
      val (a, b) = #socketPair d ()
    in (NetConnImpl.make (d, a, NONE), NetConnImpl.make (d, b, NONE)) end

  fun peerCredentials c =
    let
      val d = NetConnImpl.driverOf c
      val v = #getOptBytes d (NetConnImpl.handleOf (c, "peerCredentials"), NetSys.Opt.peerCredentials, 12)
      fun at i = Word8.toInt (Word8Vector.sub (v, i))
      fun u32 i = ((at i * 256 + at (i + 1)) * 256 + at (i + 2)) * 256 + at (i + 3)
    in if Word8Vector.length v < 12 then NONE else SOME {pid = u32 0, uid = u32 4, gid = u32 8} end
    handle NetError.Error {kind = NetError.Unsupported, ...} => NONE

  fun bindDgram path =
    let
      val d = NetDriver.current ()
      val h = #socket d (NetDriver.Local, NetDriver.Dgram, 0)
    in (#bind d (h, SockAddr.Unix path); UdpImpl.make (d, h)) handle e => (#close d h handle _ => (); raise e) end

  fun sendTo (s, path, sl) = UdpImpl.sendTo (s, SockAddr.Unix path, sl)
  fun recvFrom (s, sl) =
    case UdpImpl.recvFrom (s, sl) of
      (n, SockAddr.Unix path) => (n, path)
    | (n, SockAddr.UnixAbstract name) => (n, name)
    | (n, _) => (n, "")
  fun closeDgram s = UdpImpl.close s
end
