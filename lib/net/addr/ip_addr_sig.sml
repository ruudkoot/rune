(* Addresses of the Internet Protocol, versions 4 (RFC 791) and 6
   (RFC 4291), as values: their text, their bytes, their order, and the
   blocks that the IANA special-purpose registries set apart (RFC 6890).

   An address keeps its version. An IPv4 address and the IPv6 address that
   maps it, `::ffff:192.0.2.1`, are two addresses, which `toMapped` and
   `unmap` relate; nothing here turns one into the other behind a
   program's back.

   The text read by default is strict. An IPv4 address is four decimal
   numbers of 0 to 255 without leading zeros (RFC 6943, section 3.1.1), so
   that `"010.0.0.1"` is not read as one thing by one program and as
   another by the next. An IPv6 address is any text of RFC 4291, section
   2.2, an IPv4 address in its last 32 bits included, with no zone: a zone
   is a socket's business (`SockAddr`, `HostPort`; RFC 4007, section 11).
   `fromStringLegacy` reads the older forms of `inet_aton` as well.

   The classification follows the IANA IPv4 and IPv6 Special-Purpose
   Address Registries, transcribed in `registry` as they stood on
   2026-12-08 (IPv4) and 2025-10-09 (IPv6).

   Area: Networking and protocols

   See also: `IP_PREFIX`, `SOCK_ADDR`, `HOST_PORT` *)
signature IP_ADDR =
sig
  (* An address of one version. Two are equal when they are the same
     address of the same version.

     Example: `fromString "::ffff:192.0.2.1" <> fromString "192.0.2.1"` *)
  eqtype t

  (* The versions of the protocol. *)
  datatype version = V4 | V6

  (* `version a` is the version of `a`.

     Example: `version (valOf (fromString "2001:db8::1")) = V6` *)
  val version : t -> version

  (* ---- Making and taking apart ---- *)

  (* `v4 (a, b, c, d)` is the IPv4 address of the four bytes, the first
     the most significant.

     Example: `toString (v4 (0w192, 0w0, 0w2, 0w1)) = "192.0.2.1"` *)
  val v4 : Word8.word * Word8.word * Word8.word * Word8.word -> t

  (* `fromWord32 w` is the IPv4 address whose 32 bits are `w`, the most
     significant first.

     Law: `toWord32 (fromWord32 w) = SOME w`

     Law: `Option.map toString (fromString (toString (fromWord32 w))) = SOME (toString (fromWord32 w))`

     Example: `fromWord32 0wxC0000201 = v4 (0w192, 0w0, 0w2, 0w1)` *)
  val fromWord32 : Word32.word -> t

  (* `toWord32 a` is the 32 bits of an IPv4 address `a`, and `NONE` for an
     IPv6 one.

     Example: `toWord32 loopbackV4 = SOME 0wx7F000001 andalso toWord32 loopbackV6 = NONE` *)
  val toWord32 : t -> Word32.word option

  (* `v6 (w0, w1, w2, w3)` is the IPv6 address of the four 32-bit words,
     the most significant first.

     Example: `toString (v6 (0wx20010DB8, 0w0, 0w0, 0w1)) = "2001:db8::1"` *)
  val v6 : Word32.word * Word32.word * Word32.word * Word32.word -> t

  (* `toWords a` is the four words of the IPv6 address `a`, the most
     significant first; of an IPv4 address, those of `toMapped a`.

     Example: `toWords (v4 (0w192, 0w0, 0w2, 0w1)) = (0w0, 0w0, 0wxFFFF, 0wxC0000201)` *)
  val toWords : t -> Word32.word * Word32.word * Word32.word * Word32.word

  (* `fromBytes v` is the address of the 4 (IPv4) or 16 (IPv6) bytes of
     `v` in network order, and `NONE` for any other length.

     Example: `fromBytes (Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]) = SOME loopbackV4` *)
  val fromBytes : Word8Vector.vector -> t option

  (* `toBytes a` is the 4 or 16 bytes of `a` in network order.

     Example: `Word8Vector.length (toBytes loopbackV6) = 16` *)
  val toBytes : t -> Word8Vector.vector

  (* ---- Text ---- *)

  (* `toString a` is the dotted quad of an IPv4 address and the text of
     RFC 5952 of an IPv6 one.

     RFC 5952 writes the groups in lower case without leading zeros, the
     longest run of two or more zero groups as `::` (the first of the
     longest), and never `::` for a single group. The last 32 bits are
     written as a dotted quad for an IPv4-mapped address (`::ffff:0:0/96`)
     and for an IPv4-compatible one (the first 96 bits zero, the next 16
     not), and only there, as `inet_ntop` and `INet6Sock.toString` write
     them.

     Example: `toString (valOf (fromString "2001:DB8:0:0:1:0:0:1")) = "2001:db8::1:0:0:1"`

     Example: `toString (toMapped (v4 (0w192, 0w0, 0w2, 0w1))) = "::ffff:192.0.2.1"`

     Example: `toString (v6 (0w0, 0w0, 0w0, 0w2)) = "::2"` *)
  val toString : t -> string

  (* `fromString s` is the address that the whole of `s` writes, and `NONE`
     when it writes none.

     An IPv4 address is four decimal numbers of 0 to 255 joined by dots,
     each without a leading zero. An IPv6 address is eight groups of one to
     four hexadecimal digits in either case, joined by colons, of which a
     run of one or more zero groups may be `::` once, and whose last two may
     be an IPv4 address written as above. Nothing else is read: no white
     space, no zone after `%`, no brackets.

     Example: `fromString "192.0.2.1" = SOME (v4 (0w192, 0w0, 0w2, 0w1))`

     Example: `fromString "192.0.2.01" = NONE andalso fromString "1.2.3" = NONE`

     Example: `fromString "fe80::1%eth0" = NONE` *)
  val fromString : string -> t option

  (* `scan getc src` reads an address from the start of `src`, as
     `fromString` reads one.

     It reads the longest text that `fromString` reads and that does not
     end inside a run of hexadecimal digits, and skips no white space.

     Example: `StringCvt.scanString scan "192.0.2.1:80" = SOME (v4 (0w192, 0w0, 0w2, 0w1))` *)
  val scan : (char, 'a) StringCvt.reader -> (t, 'a) StringCvt.reader

  (* `fromStringLegacy s` is `fromString s`, and reads as well the forms of
     IPv4 address that `inet_aton`, `NetHostDB.fromString` and WHATWG's URL
     host parser take.

     These are one to four numbers joined by dots, each decimal, octal
     after a leading `0` or hexadecimal after `0x`. Each number but the last
     is a byte, and the last fills the bits the others leave: two numbers
     are a byte and 24 bits. Text with a number past its bits is not read.

     Example: `fromStringLegacy "0x7f.1" = fromString "127.0.0.1"`

     Example: `fromStringLegacy "192.0.2.010" = fromString "192.0.2.8"` *)
  val fromStringLegacy : string -> t option

  (* `toExpandedString a` is the eight groups of four hexadecimal digits of
     an IPv6 address, in lower case, and the dotted quad of an IPv4 one.

     Example: `toExpandedString loopbackV6 = "0000:0000:0000:0000:0000:0000:0000:0001"` *)
  val toExpandedString : t -> string

  (* `toReverseName a` is the domain name under which the DNS keeps the
     name of `a`, with no final dot.

     It is the bytes of an IPv4 address in reverse order under
     "in-addr.arpa" (RFC 1035, section 3.5), and the hexadecimal digits of
     an IPv6 one in reverse order under "ip6.arpa" (RFC 3596, section 2.5).

     Example: `toReverseName (v4 (0w192, 0w0, 0w2, 0w1)) = "1.2.0.192.in-addr.arpa"` *)
  val toReverseName : t -> string

  (* ---- Well-known addresses ---- *)

  (* The IPv4 address that means none in particular, `0.0.0.0`. *)
  val anyV4 : t

  (* The IPv6 address that means none in particular, `::`. *)
  val anyV6 : t

  (* The IPv4 loopback address, `127.0.0.1`. *)
  val loopbackV4 : t

  (* The IPv6 loopback address, `::1`. *)
  val loopbackV6 : t

  (* The IPv4 limited broadcast address, `255.255.255.255`. *)
  val broadcast : t

  (* ---- IPv4 inside IPv6 ---- *)

  (* `toMapped a` is the IPv4-mapped IPv6 address `::ffff:a.b.c.d` of an
     IPv4 address `a` (RFC 4291, section 2.5.5.2), and `a` itself when it
     is an IPv6 address.

     Example: `toMapped loopbackV4 = valOf (fromString "::ffff:127.0.0.1")` *)
  val toMapped : t -> t

  (* `unmap a` is the IPv4 address that an IPv4-mapped `a` carries, and `a`
     itself otherwise.

     Law: `toWord32 (unmap (toMapped (fromWord32 w))) = SOME w`

     Example: `unmap (valOf (fromString "::ffff:192.0.2.1")) = v4 (0w192, 0w0, 0w2, 0w1)` *)
  val unmap : t -> t

  (* ---- The special-purpose registries ---- *)

  (* A row of an IANA special-purpose address registry: its block, name,
     RFC, dates and its five columns.

     The name and the RFC are as the registry writes them, and the dates
     are when the block was made and when it ends. A column is `NONE` where the registry gives no value: "N/A" for
     Teredo and 6to4, whose reach depends on the address inside, and
     nothing for the blocks no longer in use. `source` and `destination` say
     whether an address of the block is valid as the source or the
     destination of a datagram that crosses two devices; `forwardable`
     whether a router may forward one to it between external interfaces;
     `globallyReachable` whether it may go beyond an administrative domain;
     and `reservedByProtocol` whether IP itself treats the block specially. *)
  type special = {network : t, length : int, name : string, rfc : string,
                  allocated : string, terminated : string option,
                  source : bool option, destination : bool option, forwardable : bool option,
                  globallyReachable : bool option, reservedByProtocol : bool option}

  (* The rows of the IPv4 registry, then those of the IPv6 one, in their
     order.

     The IPv4 registry is transcribed as it was updated on 2026-12-08, and
     the IPv6 one as it was updated on 2025-10-09. The row of
     "192.0.0.170/32, 192.0.0.171/32" is one entry for each block.

     Example: `length registry = 26 + 25` *)
  val registry : special list

  (* `special a` is the row of `registry` whose block holds `a` and is the
     smallest such, and `NONE` when no block holds it.

     Example: `Option.map #name (special (v4 (0w192, 0w0, 0w2, 0w1))) = SOME "Documentation (TEST-NET-1)"` *)
  val special : t -> special option

  (* `isUnspecified a` is whether `a` is `0.0.0.0` or `::`.

     Example: `isUnspecified anyV6 andalso not (isUnspecified loopbackV6)` *)
  val isUnspecified : t -> bool

  (* `isLoopback a` is whether `a` is in `127.0.0.0/8` or is `::1`.

     Example: `isLoopback (v4 (0w127, 0w1, 0w2, 0w3)) andalso not (isLoopback (toMapped loopbackV4))` *)
  val isLoopback : t -> bool

  (* `isPrivate a` is whether `a` is in a block of private use of RFC 1918,
     or is a unique local address of RFC 4193.

     The blocks are `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` and
     `fc00::/7`. Shared, link-local and loopback addresses are not private
     in this sense: `isGlobal` says what is not globally reachable.

     Example: `isPrivate (v4 (0w172, 0w31, 0w255, 0w255)) andalso not (isPrivate (v4 (0w172, 0w32, 0w0, 0w0)))` *)
  val isPrivate : t -> bool

  (* `isLinkLocal a` is whether `a` is a unicast address of the link:
     `169.254.0.0/16` (RFC 3927) or `fe80::/10` (RFC 4291).

     Example: `isLinkLocal (valOf (fromString "fe80::1"))` *)
  val isLinkLocal : t -> bool

  (* `isSharedAddressSpace a` is whether `a` is in `100.64.0.0/10`, the
     addresses of carrier-grade NAT (RFC 6598).

     Example: `isSharedAddressSpace (v4 (0w100, 0w127, 0w0, 0w1))` *)
  val isSharedAddressSpace : t -> bool

  (* `isDocumentation a` is whether `a` is in a block kept for examples
     and documentation.

     The blocks are `192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`
     (RFC 5737), `2001:db8::/32` (RFC 3849) and `3fff::/20` (RFC 9637).

     Example: `isDocumentation (valOf (fromString "3fff:fff::1"))` *)
  val isDocumentation : t -> bool

  (* `isBenchmarking a` is whether `a` is in `198.18.0.0/15` (RFC 2544) or
     `2001:2::/48` (RFC 5180).

     Example: `isBenchmarking (v4 (0w198, 0w19, 0w0, 0w1))` *)
  val isBenchmarking : t -> bool

  (* `isMulticast a` is whether `a` is in `224.0.0.0/4` (RFC 5771) or
     `ff00::/8` (RFC 4291).

     Example: `isMulticast (valOf (fromString "ff02::1"))` *)
  val isMulticast : t -> bool

  (* `isBroadcast a` is whether `a` is `255.255.255.255`.

     Example: `isBroadcast broadcast` *)
  val isBroadcast : t -> bool

  (* `isReserved a` is the registries' column Reserved-by-Protocol for `a`:
     whether IP itself treats it specially.

     The smallest block of `registry` that holds `a` and has a value
     decides, and an address in none is not reserved. So the blocks of
     "this network", loopback, link-local and NAT64 discovery, `240.0.0.0/4`,
     the limited broadcast address, `::`, `::1` and the IPv4-mapped
     addresses are reserved.

     Example: `isReserved (v4 (0w240, 0w0, 0w0, 0w1)) andalso not (isReserved (v4 (0w10, 0w0, 0w0, 0w1)))` *)
  val isReserved : t -> bool

  (* `isGlobal a` is the registries' column Globally Reachable for `a`:
     whether a datagram to it may be forwarded beyond an administrative
     domain.

     The smallest block of `registry` that holds `a` and has a value
     decides, so that `192.0.0.9` is globally reachable inside
     `192.0.0.0/24`, which is not, and Teredo's `2001::/32` (N/A) takes the
     value of `2001::/23`; an address in no block is globally reachable.
     Multicast blocks are not in these registries: their reach is
     `multicastScope`'s. An IPv4-mapped address is not globally reachable;
     a program that reads it as the IPv4 address asks `isGlobal (unmap a)`.

     Example: `isGlobal (v4 (0w8, 0w8, 0w8, 0w8)) andalso not (isGlobal (v4 (0w192, 0w168, 0w1, 0w1)))`

     Example: `isGlobal (v4 (0w192, 0w0, 0w0, 0w9)) andalso not (isGlobal (v4 (0w192, 0w0, 0w0, 0w8)))` *)
  val isGlobal : t -> bool

  (* `multicastScope a` is the scope of a multicast address `a`, as the
     scope field of RFC 4291, section 2.7, numbers them, and `NONE` when
     `a` is not a multicast address.

     For IPv6 it is the field itself: 1 interface-local, 2 link-local,
     3 realm-local, 4 admin-local, 5 site-local, 8 organization-local,
     14 global. IPv4 has no such field, and its blocks are given the scope
     that RFC 5771 and RFC 2365 give them: `224.0.0.0/24` link-local (2),
     `239.255.0.0/16` site-local (5), `239.192.0.0/14` organization-local
     (8), the rest of `239.0.0.0/8`, scoped by its administrators,
     admin-local (4), and the rest of `224.0.0.0/4` global (14).

     Example: `multicastScope (valOf (fromString "ff05::2")) = SOME 5`

     Example: `multicastScope (v4 (0w224, 0w0, 0w0, 0w251)) = SOME 2 andalso multicastScope loopbackV4 = NONE` *)
  val multicastScope : t -> int option

  (* ---- Order ---- *)

  (* `compare (a, b)` puts IPv4 addresses before IPv6 ones, and orders the
     addresses of a version as the numbers they are.

     Example: `compare (broadcast, anyV6) = LESS` *)
  val compare : t * t -> order

  (* `hash a` is a hash of `a`: equal addresses have equal hashes. *)
  val hash : t -> word

  (* `succ a` is the address after `a` of its version, and `NONE` after
     the last.

     Example: `succ (v4 (0w192, 0w0, 0w2, 0w255)) = SOME (v4 (0w192, 0w0, 0w3, 0w0)) andalso succ broadcast = NONE` *)
  val succ : t -> t option

  (* `pred a` is the address before `a` of its version, and `NONE` before
     the first.

     Example: `pred loopbackV6 = SOME anyV6 andalso pred anyV6 = NONE` *)
  val pred : t -> t option
end
