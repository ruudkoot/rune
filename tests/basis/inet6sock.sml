(* requires: INet6Sock Socket Byte *)
(* uses: fn/sockets.sml *)
(* INet6Sock (signature INET6_SOCK, Rune's own): addresses of the Internet
   domain over IPv6 and its UDP and TCP sockets. The specification has no
   IPv6, so the expectations here are those of `INET_SOCK` read for 128-bit
   addresses, and the text forms are those of `inet_ntop` and `inet_pton`.
   A machine without IPv6 is not a failure: the checks that need a socket
   of the family are skipped (T.skipUnless) when none can be opened, and
   those that talk over it when the loopback address cannot be bound. *)
structure TestINet6Sock =
struct
  structure S = Sockets
  type tcp6 = Socket.active INet6Sock.stream_sock
  type listener6 = Socket.passive INet6Sock.stream_sock
  type udp6 = INet6Sock.dgram_sock
  val eqS = T.eq T.string
  val eqB = T.eq T.bool
  val eqO = T.eq (T.option T.string)
  fun addr6 s = valOf (INet6Sock.fromString s)
  fun parts a = let val (h, p) = INet6Sock.fromAddr a in INet6Sock.toString h ^ " " ^ Int.toString p end

  (* the error a probe below failed with, which the reason a check is
     skipped names: afnosupport on a machine without IPv6, nosys in the xc1
     configurations, where tests/basis/host/rune-prim.sml has no sockets *)
  fun why (OS.SysErr (m, SOME e)) = SOME (" (" ^ OS.errorName e ^ ": " ^ m ^ ")")
    | why (OS.SysErr (m, NONE)) = SOME (" (" ^ m ^ ")")
    | why e = SOME (" (" ^ exnName e ^ ")")

  (* the kernel has the family when a socket of it can be opened: NONE, or
     why not *)
  val opens = (S.withSocket INet6Sock.TCP.socket (fn (_ : tcp6) => NONE)) handle e => why e
  val noFamily = "no socket of the INET6 family can be opened here" ^ getOpt (opens, "")

  (* the machine has IPv6 when a socket can be bound to ::1: NONE, or why
     not *)
  val works =
    (S.withSocket INet6Sock.TCP.socket
       (fn (s : listener6) => (Socket.bind (s, INet6Sock.toAddr (addr6 "::1", 0)); NONE)))
    handle e => why e

  (*<< text *)
  (* the text of an address is what inet_ntop writes: the longest run of
     zeros as "::", the rest in lower-case hexadecimal *)
  val () = eqO ("INet6Sock.toString/loopback", SOME "::1", fn () => Option.map INet6Sock.toString (INet6Sock.fromString "::1"))
  val () = eqO ("INet6Sock.toString/canonical", SOME "::1",
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "0:0:0:0:0:0:0:1"))
  val () = eqO ("INet6Sock.toString/unspecified", SOME "::", fn () => Option.map INet6Sock.toString (INet6Sock.fromString "::"))
  val () = eqO ("INet6Sock.toString/full", SOME "fe80::1", fn () => Option.map INet6Sock.toString (INet6Sock.fromString "fe80:0:0:0:0:0:0:1"))
  (* a "::" that ends the address, as inet_ntop writes a trailing run of
     zeros: it was read as no "::" at all, and the address refused *)
  val () = eqO ("INet6Sock.fromString/trailing-double-colon", SOME "1:2:3::",
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "1:2:3::"))
  (* The text toString writes is read back as the same address: 40 addresses
     of eight random groups, a third of them zero so that runs of zeros are
     written `::` *)
  val () = T.seed 6
  val () = T.repeat (40, fn k =>
    let
      val groups = List.tabulate (8, fn _ => if T.range (0, 2) = 0 then 0 else T.range (0, 65535))
      val text = String.concatWith ":" (List.map (Int.fmt StringCvt.HEX) groups)
    in
      T.check ("INet6Sock.fromString/of-toString-random-" ^ Int.toString k,
               fn () => case INet6Sock.fromString text of
                          SOME a => INet6Sock.fromString (INet6Sock.toString a) = SOME a
                        | NONE => false)
    end)
  val () = eqB ("INet6Sock.fromString/same-address", true,
                fn () => INet6Sock.fromString "::1" = INet6Sock.fromString "0:0:0:0:0:0:0:1")
  val () = eqB ("INet6Sock.fromString/other-address", false,
                fn () => INet6Sock.fromString "::1" = INet6Sock.fromString "::2")
  (* an IPv4 address is no IPv6 address, but its mapped form is *)
  val () = eqO ("INet6Sock.fromString/not-an-IPv4-address", NONE,
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "127.0.0.1"))
  val () = eqO ("INet6Sock.fromString/mapped-IPv4", SOME "::ffff:127.0.0.1",
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "::ffff:127.0.0.1"))
  val () = eqO ("INet6Sock.fromString/a-leading-zero-in-the-dotted-tail", NONE,
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "::ffff:127.0.0.01"))
  val () = eqO ("INet6Sock.fromString/not-an-address", NONE,
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "not an address"))
  val () = eqO ("INet6Sock.fromString/trailing-text", NONE,
                fn () => Option.map INet6Sock.toString (INet6Sock.fromString "::1 and more"))
  (*>> text *)

  (*<< af *)
  (* the family's name is "INET6", and Socket.AF knows it *)
  val () = eqS ("INet6Sock.inet6AF/named-INET6", "INET6", fn () => Socket.AF.toString INet6Sock.inet6AF)
  val () = eqB ("INet6Sock.inet6AF/fromString-INET6", true,
                fn () => Socket.AF.fromString "INET6" = SOME INet6Sock.inet6AF)
  val () = eqB ("INet6Sock.inet6AF/in-the-list", true,
                fn () => List.exists (fn (n, af) => n = "INET6" andalso af = INet6Sock.inet6AF) (Socket.AF.list ()))
  (*>> af *)

  (*<< addresses *)
  (* toAddr, any and fromAddr build and read a sockaddr, which the system
     does; the text above is read and written here. *)
  (* an address is a host and a port, and taking it apart gives them back *)
  val () = eqS ("INet6Sock.toAddr/round-trip", "::1 8080", fn () => parts (INet6Sock.toAddr (addr6 "::1", 8080)))
  val () = eqS ("INet6Sock.fromAddr/host-and-port", "fe80::1 443",
                fn () => parts (INet6Sock.toAddr (addr6 "fe80::1", 443)))
  val () = eqS ("INet6Sock.any/no-host", ":: 0", fn () => parts (INet6Sock.any 0))
  val () = eqB ("INet6Sock.toAddr/family-is-INET6", true,
                fn () => Socket.familyOfAddr (INet6Sock.toAddr (addr6 "::1", 0)) = INet6Sock.inet6AF)
  (*>> addresses *)

  (*<< sockets *)
  (* a datagram to ourselves over the loopback interface, and a stream both
     ways, as in the tests of INetSock *)
  val () = T.skipUnless (not (isSome works), "no socket can be bound to ::1 here" ^ getOpt (works, "")) (fn () =>
   (eqS ("INet6Sock.UDP.socket/datagram-to-itself", "to myself",
         fn () => S.withSocket INet6Sock.UDP.socket (fn (s : udp6) =>
                    (Socket.bind (s, INet6Sock.toAddr (addr6 "::1", 0));
                     Socket.sendVecTo (s, Socket.Ctl.getSockName s, S.vslice "to myself");
                     if S.readable s then
                       case Socket.recvVecFromNB (s, 100) of SOME (v, _) => S.text v | NONE => "NONE"
                     else "nothing")));
    eqS ("INet6Sock.TCP.socket/stream-both-ways", "ping pong",
         fn () => S.withSocket INet6Sock.TCP.socket (fn (c : tcp6) =>
                    S.using (fn () => let val l : listener6 = INet6Sock.TCP.socket ()
                                      in Socket.bind (l, INet6Sock.toAddr (addr6 "::1", 0));
                                         Socket.listen (l, 4); l end,
                             S.quietly Socket.close) (fn l =>
                      (Socket.connect (c, Socket.Ctl.getSockName l);
                       S.using (fn () => #1 (Socket.accept l), S.quietly Socket.close) (fn s =>
                         (ignore (S.send (c, "ping")); ignore (S.send (s, "pong"));
                          S.recvAll (s, 4) ^ " " ^ S.recvAll (c, 4)))))))))
  val () = T.skipUnless (not (isSome opens), noFamily) (fn () =>
   (eqB ("INet6Sock.TCP.getNODELAY/off-by-default", true,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) => not (INet6Sock.TCP.getNODELAY s)));
    eqB ("INet6Sock.TCP.setNODELAY/takes", true,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) =>
                    (INet6Sock.TCP.setNODELAY (s, true); INet6Sock.TCP.getNODELAY s)));
    eqB ("INet6Sock.TCP.setNODELAY/takes-false-again", false,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) =>
                    (INet6Sock.TCP.setNODELAY (s, true); INet6Sock.TCP.setNODELAY (s, false);
                     INet6Sock.TCP.getNODELAY s)));
    (* the primed forms take a protocol of the system's numbering; 0 is the
       one the family would have chosen *)
    eqB ("INet6Sock.UDP.socket'/protocol-zero", true,
         fn () => S.withSocket (fn () => INet6Sock.UDP.socket' 0)
                    (fn (s : udp6) => Socket.Ctl.getTYPE s = Socket.SOCK.dgram));
    eqB ("INet6Sock.TCP.socket'/protocol-zero", true,
         fn () => S.withSocket (fn () => INet6Sock.TCP.socket' 0)
                    (fn (s : tcp6) => Socket.Ctl.getTYPE s = Socket.SOCK.stream));
    (* the types of the signature: a socket of this family is Socket's, and
       an address of it is Socket's too *)
    eqB ("INet6Sock.inet6/is-the-family-of-its-sockets", true,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) =>
                    let val a : INet6Sock.sock_addr = Socket.Ctl.getSockName s
                    in Socket.sameAddr (a, Socket.Ctl.getSockName s) end));
    eqB ("INet6Sock.sock/is-a-Socket.sock", true,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) =>
                    let val d = Socket.sockDesc s in Socket.sameDesc (d, d) end));
    eqB ("INet6Sock.stream_sock/is-a-stream", true,
         fn () => S.withSocket INet6Sock.TCP.socket (fn (s : tcp6) => Socket.Ctl.getTYPE s = Socket.SOCK.stream));
    eqB ("INet6Sock.dgram_sock/is-a-datagram", true,
         fn () => S.withSocket INet6Sock.UDP.socket (fn (s : udp6) => Socket.Ctl.getTYPE s = Socket.SOCK.dgram))))
  val () = eqB ("INet6Sock.sock_addr/is-a-Socket.sock_addr", true,
                fn () => Socket.sameAddr (INet6Sock.any 0, INet6Sock.any 0))
  val () = eqB ("INet6Sock.in6_addr/admits-equality", true, fn () => addr6 "::1" = addr6 "0:0:0:0:0:0:0:1")
  (*>> sockets *)
end
