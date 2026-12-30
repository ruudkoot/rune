(* Names to addresses. A resolver is a value: the system's (getaddrinfo),
   one of a table for tests, or one a DNS client makes of its own functions
   (`custom`), so that what connects by name (`Tcp.connectHost`) can be given
   any of them (docs/plans/lib/net.md, D9).

   Two rules hold before any resolver is asked: an address written as text
   is itself, and `localhost`, with any name under `.localhost`, is the
   loopback addresses (RFC 6761, 6.3) and goes to no resolver. Names are
   ASCII: an internationalized name is made ASCII first (`toAscii` of the library idna).

   Area: Networking and protocols

   See also: `TCP`, `NET_DRIVER` *)
signature NET_RESOLVER =
sig
  (* A resolver. *)
  type resolver

  (* The addresses a lookup asks for. *)
  datatype family = AnyFamily | OnlyV4 | OnlyV6

  (* A lookup: the name, the family, and the deadline a resolver that can
     keep one keeps. *)
  type query = {host : string, family : family, deadline : NetDeadline.t}

  (* The system's resolver, getaddrinfo (GetAddrInfoW on Windows), through
     the current driver.

     It gives the addresses of the families the machine has (AI_ADDRCONFIG),
     or of every family where that leaves none, in the system's order (RFC
     6724). It waits as the calling fiber alone (`Fiber`), and cannot keep a
     deadline. *)
  val system : resolver

  (* `lookup (r, q)` is the addresses of `#host q`, in the resolver's order,
     each once.

     Raises: `NetError.Error` with `NameNotFound` where there are none,
     `NameTemporary` where the answer may come later, `NameFailure`
     otherwise.

     Example: `lookup (system, {host = "192.0.2.1", family = AnyFamily, deadline = NetDeadline.never}) = [IpAddr.v4 (0w192, 0w0, 0w2, 0w1)]` *)
  val lookup : resolver * query -> IpAddr.t list

  (* `lookupHost name` is `lookup` of the system's resolver for any family,
     with no deadline. *)
  val lookupHost : string -> IpAddr.t list

  (* `reverse (r, a, deadline)` is the names of `a`; [] where it has none. *)
  val reverse : resolver * IpAddr.t * NetDeadline.t -> string list

  (* `custom {name, lookup, reverse}` is a resolver of the functions: a DNS
     client's, a cache's. The two rules above hold before `lookup` is asked. *)
  val custom : {name : string, lookup : query -> IpAddr.t list,
                reverse : IpAddr.t * NetDeadline.t -> string list} -> resolver

  (* `static table` answers from the table, names in any case; a name it
     does not have is `NameNotFound`.

     Example: `lookup (static [("db.test", [IpAddr.loopbackV4])], {host = "DB.test", family = AnyFamily, deadline = NetDeadline.never}) = [IpAddr.loopbackV4]` *)
  val static : (string * IpAddr.t list) list -> resolver

  (* `fallback (a, b)` asks `a`, and `b` where `a` has no such name. *)
  val fallback : resolver * resolver -> resolver

  (* `name r` is the resolver's name: "system", "static", or a custom one's.

     Example: `name system = "system"` *)
  val name : resolver -> string

  (* `isLocalhost name` is whether `name` is `localhost` or under
     `.localhost`, in any case, with or without a final dot.

     Example: `isLocalhost "api.LOCALHOST." = true` *)
  val isLocalhost : string -> bool

  (* `servicePort (service, {udp})` is the port of a service by name or
     number, from the services database.

     Example: `servicePort ("8080", {udp = false}) = SOME 8080` *)
  val servicePort : string * {udp : bool} -> int option

  (* `hostName ()` is the name of this machine. *)
  val hostName : unit -> string
end
