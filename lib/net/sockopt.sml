(* Implements: SOCK_OPT *)
structure SockOpt :> SOCK_OPT =
struct
  datatype 'a key = Key of {name : string, get : NetDriver.t * int -> 'a, put : NetDriver.t * int * 'a -> unit}
  type setting = NetDriver.t * int -> unit

  fun set (Key {put, ...}, v) = fn (d, h) => put (d, h, v)
  fun name (Key {name, ...}) = name
  fun read (Key {get, ...}, d, h) = get (d, h)
  fun apply (s, d, h) = s (d, h)

  fun get' (d : NetDriver.t, h, opt) = #getOpt d (h, opt)
  fun put' (d : NetDriver.t, h, opt, v) = #setOpt d (h, opt, v)
  fun intKey (name, opt) = Key {name = name, get = fn (d, h) => get' (d, h, opt), put = fn (d, h, v) => put' (d, h, opt, v)}
  fun boolKey (name, opt) =
    Key {name = name, get = fn (d, h) => get' (d, h, opt) <> 0, put = fn (d, h, v) => put' (d, h, opt, if v then 1 else 0)}
  val maxCInt = IntInf.fromInt 2147483647
  fun clampCInt (lo : int, x : IntInf.int) : int =
    let
      val loI = IntInf.fromInt lo
      val clamped =
        if IntInf.< (x, loI) then loI
        else if IntInf.> (x, maxCInt) then maxCInt
        else x
    in IntInf.toInt clamped end
  fun seconds t =
    clampCInt (1, IntInf.div (IntInf.+ (Time.toMicroseconds t, IntInf.fromInt 999999), IntInf.fromInt 1000000))
  fun secondsKey (name, opt) =
    Key {name = name, get = fn (d, h) => Time.fromSeconds (IntInf.fromInt (get' (d, h, opt))),
         put = fn (d, h, v) => put' (d, h, opt, seconds v)}
  fun readOnly (name, get) =
    Key {name = name, get = get, put = fn _ => NetError.raiseKind (NetError.Unsupported, "set " ^ name, NONE)}

  val reuseAddress = boolKey ("reuseAddress", NetSys.Opt.reuseAddr)
  val reusePort = boolKey ("reusePort", NetSys.Opt.reusePort)
  val exclusiveAddress = boolKey ("exclusiveAddress", NetSys.Opt.exclusiveAddrUse)
  val keepAlive = boolKey ("keepAlive", NetSys.Opt.keepAlive)
  val keepAliveIdle = secondsKey ("keepAliveIdle", NetSys.Opt.keepIdle)
  val keepAliveInterval = secondsKey ("keepAliveInterval", NetSys.Opt.keepInterval)
  val keepAliveCount = intKey ("keepAliveCount", NetSys.Opt.keepCount)
  val sendBuffer = intKey ("sendBuffer", NetSys.Opt.sendBuffer)
  val receiveBuffer = intKey ("receiveBuffer", NetSys.Opt.receiveBuffer)
  val linger =
    Key {name = "linger",
         get = fn (d, h) => (case get' (d, h, NetSys.Opt.linger) of
                               0 => NONE
                             | n => SOME (Time.fromSeconds (IntInf.fromInt (n - 1)))),
         put = fn (d, h, v) => put' (d, h, NetSys.Opt.linger,
                                     case v of
                                       NONE => ~1
                                     | SOME t => clampCInt (0, Time.toSeconds t))}
  val broadcast = boolKey ("broadcast", NetSys.Opt.broadcast)
  val bindDevice =
    Key {name = "bindDevice",
         get = fn _ => NetError.raiseKind (NetError.Unsupported, "get bindDevice", NONE),
         put = fn (d : NetDriver.t, h, v) => #setOptBytes d (h, NetSys.Opt.bindToDevice, v)}
  val noDelay = boolKey ("noDelay", NetSys.Opt.noDelay)
  val userTimeout =
    Key {name = "userTimeout",
         get = fn (d, h) => Time.fromMilliseconds (IntInf.fromInt (get' (d, h, NetSys.Opt.userTimeout))),
         put = fn (d, h, v) => put' (d, h, NetSys.Opt.userTimeout, clampCInt (0, Time.toMilliseconds v))}
  val notSentLowWater = intKey ("notSentLowWater", NetSys.Opt.notSentLowWater)
  val cork = boolKey ("cork", NetSys.Opt.cork)
  val fastOpen = intKey ("fastOpen", NetSys.Opt.fastOpen)
  val v6Only = boolKey ("v6Only", NetSys.Opt.v6Only)
  val ttl = intKey ("ttl", NetSys.Opt.ttl)
  val trafficClass = intKey ("trafficClass", NetSys.Opt.trafficClass)
  val dontFragment = boolKey ("dontFragment", NetSys.Opt.dontFragment)
  val pathMtu = readOnly ("pathMtu", fn (d, h) => get' (d, h, NetSys.Opt.mtu))
  val multicastTtl = intKey ("multicastTtl", NetSys.Opt.multicastTtl)
  val multicastLoop = boolKey ("multicastLoop", NetSys.Opt.multicastLoop)
  val multicastInterface = intKey ("multicastInterface", NetSys.Opt.multicastInterface)
  val receivePacketInfo = boolKey ("receivePacketInfo", NetSys.Opt.receivePacketInfo)
  val receiveTrafficClass = boolKey ("receiveTrafficClass", NetSys.Opt.receiveTrafficClass)
  val receiveHopLimit = boolKey ("receiveHopLimit", NetSys.Opt.receiveHopLimit)
  val udpSegment = intKey ("udpSegment", NetSys.Opt.udpSegment)
  val udpGro = boolKey ("udpGro", NetSys.Opt.udpGro)
  val pendingError =
    readOnly ("pendingError", fn (d, h) =>
                case get' (d, h, NetSys.Opt.error) of
                  0 => NONE
                | e => SOME (NetError.fromSysError (NetSys.error (~e))))
end
