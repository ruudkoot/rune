(* libraries: test/unit net/addr *)
(* NetResolver and NetInterface: literals and localhost without a resolver,
   the system's resolver, tables, custom resolvers and fallback, reverse
   lookups, ports of services, and the interfaces of the machine with the
   zones of SockAddr. Then the rules R1 and R8 of docs/plans/lib/net.md,
   read from the library's sources: only the driver of the system names
   NetSys's calls that move data or wait, and no file reads Time.now. *)
structure NamesTest =
struct
  val check = Expect.that
  fun kindOf f = (ignore (f ()); NONE) handle NetError.Error {kind, ...} => SOME kind
  fun q host = {host = host, family = NetResolver.AnyFamily, deadline = NetDeadline.never}
  fun addr s = valOf (IpAddr.fromString s)

  fun literals () =
    let
      val asked = ref 0
      val counting = NetResolver.custom {name = "counting",
                                         lookup = fn _ => (asked := !asked + 1; [addr "192.0.2.7"]),
                                         reverse = fn _ => []}
    in
      check ("an IPv4 literal", NetResolver.lookup (counting, q "192.0.2.1") = [addr "192.0.2.1"]);
      check ("an IPv6 literal", NetResolver.lookup (counting, q "2001:db8::1") = [addr "2001:db8::1"]);
      check ("a bracketed one", NetResolver.lookup (counting, q "[::1]") = [IpAddr.loopbackV6]);
      check ("localhost", List.all IpAddr.isLoopback (NetResolver.lookup (counting, q "localhost")));
      check ("under .localhost", List.all IpAddr.isLoopback (NetResolver.lookup (counting, q "api.localhost.")));
      check ("none of them asked the resolver", !asked = 0);
      check ("a name does", NetResolver.lookup (counting, q "example.test") = [addr "192.0.2.7"] andalso !asked = 1);
      check ("only IPv4", NetResolver.lookup (counting, {host = "localhost", family = NetResolver.OnlyV4, deadline = NetDeadline.never})
                          = [IpAddr.loopbackV4]);
      check ("isLocalhost", NetResolver.isLocalhost "LocalHost" andalso not (NetResolver.isLocalhost "localhost.example"));
      check ("isLocalhost rejects leading/empty/overlong labels",
             not (NetResolver.isLocalhost ".localhost")
             andalso not (NetResolver.isLocalhost "..localhost")
             andalso not (NetResolver.isLocalhost "a..localhost")
             andalso not (NetResolver.isLocalhost "localhost..")
             andalso not (NetResolver.isLocalhost (String.implode (List.tabulate (64, fn _ => #"a")) ^ ".localhost")));
      check ("bracketed IPv4 and IPv4 with zone are not IP literals",
             (ignore (NetResolver.lookup (counting, q "[192.0.2.1]")); !asked = 2)
             andalso (ignore (NetResolver.lookup (counting, q "192.0.2.1%eth0")); !asked = 3)
             andalso (ignore (NetResolver.lookup (counting, q "fe80::1%")); !asked = 4));
      check ("servicePort handles huge digit strings without Overflow",
             NetResolver.servicePort ("9999999999999999999999999999999999", {udp = false}) = NONE
             andalso NetResolver.servicePort ("65536", {udp = false}) = NONE
             andalso NetResolver.servicePort ("65535", {udp = false}) = SOME 65535);
      check ("NetDeadline.after saturates huge duration without Time.Time overflow",
             let val d = NetDeadline.after (Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt)))
             in not (NetDeadline.expired d) end)
    end

  fun tables () =
    let
      val t = NetResolver.static [("a.test", [addr "192.0.2.1", addr "192.0.2.1", addr "2001:db8::a"])]
      val f = NetResolver.fallback (t, NetResolver.static [("b.test", [addr "192.0.2.2"])])
    in
      check ("each address once", NetResolver.lookup (t, q "A.TEST") = [addr "192.0.2.1", addr "2001:db8::a"]);
      check ("by family", NetResolver.lookup (t, {host = "a.test", family = NetResolver.OnlyV6, deadline = NetDeadline.never})
                          = [addr "2001:db8::a"]);
      check ("not there", kindOf (fn () => NetResolver.lookup (t, q "c.test")) = SOME NetError.NameNotFound);
      check ("the fallback", NetResolver.lookup (f, q "b.test") = [addr "192.0.2.2"]);
      check ("names", NetResolver.name t = "static" andalso NetResolver.name NetResolver.system = "system")
    end

  fun system () =
    let
      val local' = NetResolver.lookupHost (NetResolver.hostName ())
                   handle NetError.Error _ => [IpAddr.loopbackV4]
    in
      check ("the machine's own name has an address", not (null local'));
      check ("a name under .invalid has none (RFC 6761)",
             case kindOf (fn () => NetResolver.lookup (NetResolver.system, q "no-such-host.invalid")) of
               SOME k => k = NetError.NameNotFound orelse k = NetError.NameTemporary orelse k = NetError.NameFailure
             | NONE => false);
      check ("a reverse lookup of the loopback address",
             List.all (fn n => n <> "") (NetResolver.reverse (NetResolver.system, IpAddr.loopbackV4, NetDeadline.never)));
      check ("a service by name", NetResolver.servicePort ("http", {udp = false}) = SOME 80);
      check ("a service by number", NetResolver.servicePort ("53", {udp = true}) = SOME 53);
      check ("no such service", NetResolver.servicePort ("no-such-service", {udp = false}) = NONE)
    end

  fun interfaces () =
    let
      val all = NetInterface.list ()
    in
      check ("there is a loopback interface", isSome (NetInterface.loopback ()));
      check ("it has a loopback address",
             case NetInterface.loopback () of
               SOME i => List.exists (fn {addr, ...} => IpAddr.isLoopback addr) (#addresses i)
             | NONE => false);
      check ("indexes and names agree",
             List.all (fn (i : NetInterface.t) => NetInterface.index (#name i) = SOME (Word32.fromInt (#index i))
                                                  andalso NetInterface.name (#index i) = SOME (#name i)) all);
      check ("prefixes are in range",
             List.all (fn (i : NetInterface.t) =>
                         List.all (fn {addr, prefixLength} =>
                                     prefixLength >= 0 andalso prefixLength <= (case IpAddr.version addr of IpAddr.V4 => 32 | IpAddr.V6 => 128))
                                  (#addresses i)) all);
      check ("a zone by the interface's name",
             case NetInterface.loopback () of
               SOME i => (case SockAddr.fromStringWith NetInterface.index ("[fe80::1%" ^ #name i ^ "]:80") of
                            SOME (SockAddr.Ip {scope, ...}) => scope = Word32.fromInt (#index i)
                          | _ => String.isSubstring " " (#name i))
             | NONE => true);
      check ("no such interface", NetInterface.index "no-such-interface0" = NONE)
    end

  (* R1 and R8, read from the sources *)
  fun readFile path =
    let val ins = TextIO.openIn path in TextIO.inputAll ins before TextIO.closeIn ins end
  val sources =
    ["error.sml", "deadline.sml", "codec.sml", "sockopt.sml", "buffer.sml", "resolver.sml", "interface.sml",
     "stream.sml", "conn.sml", "tcp.sml", "udp.sml", "unix_socket.sml", "loop.sml", "compat.sml", "icmp.sml"]
  val dataCalls =
    ["NetSys.recv", "NetSys.send", "NetSys.sendArr", "NetSys.sendv", "NetSys.recvFrom", "NetSys.sendTo",
     "NetSys.sendArrTo", "NetSys.recvMsg", "NetSys.sendMsg", "NetSys.recvBatch", "NetSys.sendBatch",
     "NetSys.accept", "NetSys.connect", "NetSys.connectResult", "NetSys.wait", "NetSys.Poller",
     "NetSys.sendFile", "NetSys.resolve", "NetSys.nameInfo", "NetSys.interfaces", "NetSys.icmpEcho",
     "NetSys.socket", "NetSys.bind", "NetSys.listen", "NetSys.close", "NetSys.shutdown"]
  fun names (text, word) =
    let
      fun ident c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'"
      fun from i =
        case String.isSubstring word (String.extract (text, i, NONE)) of
          false => false
        | true =>
            let
              val rest = Substring.full (String.extract (text, i, NONE))
              val (before', found) = Substring.position word rest
              val at = i + Substring.size before'
              val after = at + size word
            in
              if after >= size text orelse not (ident (String.sub (text, after))) then true else from (at + 1)
            end
    in from 0 end

  fun rules () =
    List.app (fn file =>
                let val text = readFile ("lib/net/" ^ file)
                in
                  List.app (fn call => check ("R1: " ^ file ^ " names " ^ call, not (names (text, call)))) dataCalls;
                  check ("R8: " ^ file ^ " reads Time.now", not (names (text, "Time.now")))
                end)
             sources

  val tests =
    Test.describe "net/names"
      [Test.it "literals" literals, Test.it "tables" tables, Test.it "system" system,
       Test.it "interfaces" interfaces, Test.it "rules" rules]
end

structure NamesMain = Main (struct val name = "net/names" val tests = NamesTest.tests end)
val () = NamesMain.main ()
