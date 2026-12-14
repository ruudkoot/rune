(* NetSys's names, without the network: numeric hosts and services as
   getaddrinfo reads them, a name refused where a number was asked for, the
   name of an address as numbers, the machine's interfaces (it has a
   loopback one), and the Basis's sockets as handles. *)
fun show (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val numericHost = 2
val numericService = 4
val {canonical, results} =
  NetSys.resolve {host = "127.0.0.1", service = "8080", family = 0, kind = 1, flags = numericHost + numericService}
val () = print ("answers: " ^ Int.toString (length results) ^ "\n")
val () = print ("the address: " ^ String.toString (#address (hd results)) ^ "\n")
val () = show ("a stream", #kind (hd results) = NetSys.stream)
val () = show ("no canonical name was asked for", not (isSome canonical))
val {results, ...} =
  NetSys.resolve {host = "::1", service = "", family = 2, kind = 2, flags = numericHost}
val () = print ("IPv6: " ^ Int.toString (size (#address (hd results))) ^ " bytes, a datagram: "
                ^ Bool.toString (#kind (hd results) = NetSys.dgram) ^ "\n")
val () = print ("a name where a number was asked for: "
                ^ ((ignore (NetSys.resolve {host = "localhost", service = "", family = 0, kind = 1, flags = numericHost}); "found")
                   handle NetSys.Resolver k => "Resolver " ^ Int.toString k) ^ "\n")
val () = print ("a NUL in the name: "
                ^ ((ignore (NetSys.resolve {host = "a\000b", service = "", family = 0, kind = 1, flags = 0}); "found")
                   handle NetSys.Resolver k => "Resolver " ^ Int.toString k) ^ "\n")
val {results, ...} = NetSys.resolve {host = "", service = "443", family = 1, kind = 1, flags = 1 + numericService}
val () = print ("passive, no host: " ^ String.toString (#address (hd results)) ^ "\n")
val (host, service) = NetSys.nameInfo ("\004\031\144\127\000\000\001", 1 + 2)
val () = print ("as numbers: " ^ host ^ " " ^ service ^ "\n")
val ifs = NetSys.interfaces ()
val loop = List.find (fn {flags, ...} => flags div 4 mod 2 = 1) ifs
val () = show ("a loopback interface", isSome loop)
val () = show ("it is up", case loop of SOME {flags, ...} => flags mod 2 = 1 | NONE => false)
val () = show ("it has the loopback address",
               case loop of
                 SOME {addresses, ...} => List.exists (fn (8, "\004\000\000\127\000\000\001") => true | _ => false) addresses
               | NONE => false)
val () = show ("its index has its name",
               case loop of
                 SOME {name, index, ...} => NetSys.interfaceName index = name andalso NetSys.interfaceIndex name = index
               | NONE => false)
val () = show ("no such interface", NetSys.interfaceIndex "no such interface" = 0 andalso NetSys.interfaceName 0 = "")
val s : INetSock.dgram_sock = INetSock.UDP.socket ()
val h = NetSys.fromSocket s
val () = show ("a socket of the Basis is a handle", NetSys.getOpt (h, NetSys.Opt.kind) = NetSys.dgram)
val () = show ("and back", Socket.sameDesc (Socket.sockDesc (NetSys.toSocket h : INetSock.dgram_sock), Socket.sockDesc s))
val () = Socket.close s
val () = show ("some byte arrays never move", case NetSys.stableBytes () of SOME n => n > 0 | NONE => true)
val () = show ("again of a count", not (NetSys.again 5))
val () = show ("error of a count", (ignore (NetSys.error 5); false) handle Domain => true)
val () = show ("check of a failure", (ignore (NetSys.check ("a call", NetSys.close ~5)); false) handle OS.SysErr (m, SOME _) => String.isPrefix "a call: " m)
