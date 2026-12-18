(* The addresses of the ends of sockets: an IP address with a port, and for
   IPv6 a flow label and a zone (RFC 3493, `sockaddr_in6`), or the name of a
   Unix socket in the file system or in Linux's abstract namespace.

   Area: Networking and protocols

   See also: `IP_ADDR`, `HOST_PORT` *)
signature SOCK_ADDR =
sig
  (* An address: an IP address and port, the path of a Unix socket, or a
     name of Linux's abstract namespace.

     `Ip` holds an address of either version with a port of 0 to 65535;
     `flow` (the flow information) and `scope` (the zone's interface
     number, 0 for none) are those of IPv6 and are 0 for IPv4. `Unix` holds
     a path, and `UnixAbstract` a name of the abstract namespace, without
     its first NUL. *)
  datatype t =
      Ip of {addr : IpAddr.t, port : int, flow : Word32.word, scope : Word32.word}
    | Unix of string
    | UnixAbstract of string

  (* `ip (a, port)` is `Ip {addr = a, port = port, flow = 0w0, scope = 0w0}`.

     Raises: `Domain` when `port` is not in 0 .. 65535.

     Example: `toString (ip (IpAddr.loopbackV4, 8080)) = "127.0.0.1:8080"` *)
  val ip : IpAddr.t * int -> t

  (* `addr s` is the IP address of `s`, and `NONE` for a Unix socket.

     Example: `addr (ip (IpAddr.loopbackV6, 80)) = SOME IpAddr.loopbackV6 andalso addr (Unix "/run/x") = NONE` *)
  val addr : t -> IpAddr.t option

  (* `port s` is the port of `s`, and `NONE` for a Unix socket.

     Example: `port (ip (IpAddr.loopbackV6, 80)) = SOME 80` *)
  val port : t -> int option

  (* `withPort (s, p)` is `s` with the port `p`, and a Unix socket's `s`
     itself.

     Raises: `Domain` when `p` is not in 0 .. 65535.

     Example: `withPort (ip (IpAddr.loopbackV4, 0), 443) = ip (IpAddr.loopbackV4, 443)` *)
  val withPort : t * int -> t

  (* `toString s` is the text of `s`.

     It is `192.0.2.1:80` for IPv4 and `[2001:db8::1]:80` for IPv6, with
     the zone's number after `%` when it is not 0, as in `[fe80::1%3]:80`;
     the flow is not written, nor is a zone of IPv4. A path is `unix:`
     followed by the path, as `unix:/run/x.sock`, and an abstract name is
     `unix:@` followed by the name.

     Example: `toString (Ip {addr = valOf (IpAddr.fromString "fe80::1"), port = 80, flow = 0w0, scope = 0w3}) = "[fe80::1%3]:80"`

     Example: `toString (UnixAbstract "name") = "unix:@name"` *)
  val toString : t -> string

  (* `fromString s` is the address that the whole of `s` writes in the
     forms of `toString`, and `NONE` when it writes none.

     The address is read as `IpAddr.fromString` reads it, the port is
     decimal digits with a value up to 65535, and the zone is a number
     below 2^32 written in decimal.

     Law: `Option.map toString (fromString (toString (ip (IpAddr.fromWord32 w, 80)))) = SOME (toString (ip (IpAddr.fromWord32 w, 80)))`

     Example: `fromString "[2001:db8::1]:443" = SOME (ip (valOf (IpAddr.fromString "2001:db8::1"), 443))`

     Example: `fromString "2001:db8::1:443" = NONE andalso fromString "192.0.2.1" = NONE` *)
  val fromString : string -> t option

  (* `fromStringWith zone s` is `fromString s`, but reads a zone that is
     not a number as the name of an interface.

     The number of the interface is what `zone` gives for its name, and
     the address is `NONE` when `zone` gives none.

     Example: `fromStringWith (fn "eth0" => SOME 0w2 | _ => NONE) "[fe80::1%eth0]:80" = fromString "[fe80::1%2]:80"` *)
  val fromStringWith : (string -> Word32.word option) -> string -> t option

  (* `compare (s, t)` puts the IP addresses first, then the paths, then the
     abstract names.

     IP addresses are ordered by address, port, flow and zone, and paths
     and names as `String.compare` orders them.

     Example: `compare (ip (IpAddr.loopbackV4, 80), Unix "/run/x") = LESS` *)
  val compare : t * t -> order
end
