(* The interfaces of the machine: their names, indexes, flags, MTUs,
   hardware addresses and addresses with the lengths of their prefixes, as
   the current driver sees them (getifaddrs; GetAdaptersAddresses on
   Windows, whose names are the ones Windows shows).

   Area: Networking and protocols

   See also: `SOCK_ADDR`, `UDP` *)
signature NET_INTERFACE =
sig
  (* An interface of the machine.

     That is its name, its index, whether it is up and running, a loopback,
     able to multicast, point-to-point or able to broadcast, its MTU where
     known, its hardware address, and its addresses with the lengths of their
     prefixes. *)
  type t = {name : string, index : int, up : bool, running : bool, loopback : bool,
            multicast : bool, pointToPoint : bool, broadcast : bool, mtu : int option,
            hardware : MacAddr.t option, addresses : {addr : IpAddr.t, prefixLength : int} list}

  (* `list ()` is the machine's interfaces.

     Raises: `NetError.Error` where the system will not say. *)
  val list : unit -> t list

  (* `index name` is the index of the interface `name`, as a zone of
     `SockAddr.fromStringWith` wants it. *)
  val index : string -> Word32.word option

  (* `name i` is the name of the interface of index `i`. *)
  val name : int -> string option

  (* `loopback ()` is the first loopback interface, if any. *)
  val loopback : unit -> t option
end
