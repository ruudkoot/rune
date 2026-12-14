(* Implements: NET_INTERFACE *)
structure NetInterface :> NET_INTERFACE =
struct
  type t = {name : string, index : int, up : bool, running : bool, loopback : bool,
            multicast : bool, pointToPoint : bool, broadcast : bool, mtu : int option,
            hardware : MacAddr.t option, addresses : {addr : IpAddr.t, prefixLength : int} list}

  fun list () =
    List.map (fn {name, index, up, running, loopback, multicast, pointToPoint, broadcast, mtu, hardware, addresses} =>
                {name = name, index = index, up = up, running = running, loopback = loopback,
                 multicast = multicast, pointToPoint = pointToPoint, broadcast = broadcast, mtu = mtu,
                 hardware = MacAddr.fromBytes hardware, addresses = addresses} : t)
             (#interfaces (NetDriver.current ()) ())

  fun index n = Option.map Word32.fromInt (#interfaceIndex (NetDriver.current ()) n)
  fun name i = #interfaceName (NetDriver.current ()) i
  fun loopback () = List.find (fn (i : t) => #loopback i) (list ())
end
