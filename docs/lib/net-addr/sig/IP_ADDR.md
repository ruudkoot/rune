# signature IP_ADDR

[Network addresses](../README.md) &rsaquo; Networking and protocols &rsaquo; **IP_ADDR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/net/addr/ip\_addr\_sig.sml](../../../../lib/net/addr/ip_addr_sig.sml) |

## Synopsis

```sml
signature IP_ADDR
structure IpAddr :> IP_ADDR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IpAddr`](../str/IpAddr.md) | IpAddr: addresses of IPv4 as one 32-bit word and of IPv6 as four, with their text, their bytes and the IANA special-purpose registries. | [lib/net/addr/ip\_addr.sml](../../../../lib/net/addr/ip_addr.sml) |

Addresses of the Internet Protocol, versions 4 (RFC 791) and 6
(RFC 4291), as values: their text, their bytes, their order, and the
blocks that the IANA special-purpose registries set apart (RFC 6890).

An address keeps its version. An IPv4 address and the IPv6 address that
maps it, `::ffff:192.0.2.1`, are two addresses, which [`toMapped`](#val-tomapped) and
[`unmap`](#val-unmap) relate; nothing here turns one into the other behind a
program's back.

The text read by default is strict. An IPv4 address is four decimal
numbers of 0 to 255 without leading zeros (RFC 6943, section 3.1.1), so
that `"010.0.0.1"` is not read as one thing by one program and as
another by the next. An IPv6 address is any text of RFC 4291, section
2\.2, an IPv4 address in its last 32 bits included, with no zone: a zone
is a socket's business ([`SockAddr`](../str/SockAddr.md), [`HostPort`](../str/HostPort.md); RFC 4007, section 11).
[`fromStringLegacy`](#val-fromstringlegacy) reads the older forms of `inet_aton` as well.

The classification follows the IANA IPv4 and IPv6 Special-Purpose
Address Registries, transcribed in [`registry`](#val-registry) as they stood on
2026-12-08 (IPv4) and 2025-10-09 (IPv6).

## Contents

[Making and taking apart](#making-and-taking-apart) &middot;
[Text](#text) &middot;
[Well-known addresses](#well-known-addresses) &middot;
[IPv4 inside IPv6](#ipv4-inside-ipv6) &middot;
[The special-purpose registries](#the-special-purpose-registries) &middot;
[Order](#order)

## Interface

<pre>
signature IP_ADDR =
sig
  eqtype <a href="#type-t">t</a>
  datatype <a href="#type-version">version</a> = <a href="#con-v4">V4</a> | <a href="#con-v6">V6</a>
  val <a href="#val-version">version</a> : t -&gt; version
  val <a href="#val-v4">v4</a> : Word8.word * Word8.word * Word8.word * Word8.word -&gt; t
  val <a href="#val-fromword32">fromWord32</a> : Word32.word -&gt; t
  val <a href="#val-toword32">toWord32</a> : t -&gt; Word32.word option
  val <a href="#val-v6">v6</a> : Word32.word * Word32.word * Word32.word * Word32.word -&gt; t
  val <a href="#val-towords">toWords</a> : t -&gt; Word32.word * Word32.word * Word32.word * Word32.word
  val <a href="#val-frombytes">fromBytes</a> : Word8Vector.vector -&gt; t option
  val <a href="#val-tobytes">toBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
  val <a href="#val-scan">scan</a> : (char, 'a) StringCvt.reader -&gt; (t, 'a) StringCvt.reader
  val <a href="#val-fromstringlegacy">fromStringLegacy</a> : string -&gt; t option
  val <a href="#val-toexpandedstring">toExpandedString</a> : t -&gt; string
  val <a href="#val-toreversename">toReverseName</a> : t -&gt; string
  val <a href="#val-anyv4">anyV4</a> : t
  val <a href="#val-anyv6">anyV6</a> : t
  val <a href="#val-loopbackv4">loopbackV4</a> : t
  val <a href="#val-loopbackv6">loopbackV6</a> : t
  val <a href="#val-broadcast">broadcast</a> : t
  val <a href="#val-tomapped">toMapped</a> : t -&gt; t
  val <a href="#val-unmap">unmap</a> : t -&gt; t
  type <a href="#type-special">special</a> = {<a href="#fld-special.network">network</a> : t, <a href="#fld-special.length">length</a> : int, <a href="#fld-special.name">name</a> : string, <a href="#fld-special.rfc">rfc</a> : string,
                  <a href="#fld-special.allocated">allocated</a> : string, <a href="#fld-special.terminated">terminated</a> : string option,
                  <a href="#fld-special.source">source</a> : bool option, <a href="#fld-special.destination">destination</a> : bool option, <a href="#fld-special.forwardable">forwardable</a> : bool option,
                  <a href="#fld-special.globallyreachable">globallyReachable</a> : bool option, <a href="#fld-special.reservedbyprotocol">reservedByProtocol</a> : bool option}
  val <a href="#val-registry">registry</a> : special list
  val <a href="#val-special">special</a> : t -&gt; special option
  val <a href="#val-isunspecified">isUnspecified</a> : t -&gt; bool
  val <a href="#val-isloopback">isLoopback</a> : t -&gt; bool
  val <a href="#val-isprivate">isPrivate</a> : t -&gt; bool
  val <a href="#val-islinklocal">isLinkLocal</a> : t -&gt; bool
  val <a href="#val-issharedaddressspace">isSharedAddressSpace</a> : t -&gt; bool
  val <a href="#val-isdocumentation">isDocumentation</a> : t -&gt; bool
  val <a href="#val-isbenchmarking">isBenchmarking</a> : t -&gt; bool
  val <a href="#val-ismulticast">isMulticast</a> : t -&gt; bool
  val <a href="#val-isbroadcast">isBroadcast</a> : t -&gt; bool
  val <a href="#val-isreserved">isReserved</a> : t -&gt; bool
  val <a href="#val-isglobal">isGlobal</a> : t -&gt; bool
  val <a href="#val-multicastscope">multicastScope</a> : t -&gt; int option
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-hash">hash</a> : t -&gt; word
  val <a href="#val-succ">succ</a> : t -&gt; t option
  val <a href="#val-pred">pred</a> : t -&gt; t option
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

An address of one version. Two are equal when they are the same
address of the same version.

**Example** `fromString "::ffff:192.0.2.1" <> fromString "192.0.2.1"`

### <a name="type-version"></a>`version`

```sml
datatype version = V4 | V6
```

The versions of the protocol.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v4"></a>`V4` |  |  |
| <a name="con-v6"></a>`V6` |  |  |

### <a name="val-version"></a>`version`

```sml
val version : t -> version
```

`version a` is the version of `a`.

**Example** `version (valOf (fromString "2001:db8::1")) = V6`

## Making and taking apart

### <a name="val-v4"></a>`v4`

```sml
val v4 : Word8.word * Word8.word * Word8.word * Word8.word -> t
```

`v4 (a, b, c, d)` is the IPv4 address of the four bytes, the first
the most significant.

**Example** `toString (v4 (0w192, 0w0, 0w2, 0w1)) = "192.0.2.1"`

### <a name="val-fromword32"></a>`fromWord32`

```sml
val fromWord32 : Word32.word -> t
```

`fromWord32 w` is the IPv4 address whose 32 bits are `w`, the most
significant first.

**Law** `toWord32 (fromWord32 w) = SOME w` (for every `w : Word32.word`)

**Law** `Option.map toString (fromString (toString (fromWord32 w))) = SOME (toString (fromWord32 w))` (for every `w : Word32.word`)

**Example** `fromWord32 0wxC0000201 = v4 (0w192, 0w0, 0w2, 0w1)`

### <a name="val-toword32"></a>`toWord32`

```sml
val toWord32 : t -> Word32.word option
```

`toWord32 a` is the 32 bits of an IPv4 address `a`, and `NONE` for an
IPv6 one.

**Example** `toWord32 loopbackV4 = SOME 0wx7F000001 andalso toWord32 loopbackV6 = NONE`

### <a name="val-v6"></a>`v6`

```sml
val v6 : Word32.word * Word32.word * Word32.word * Word32.word -> t
```

`v6 (w0, w1, w2, w3)` is the IPv6 address of the four 32-bit words,
the most significant first.

**Example** `toString (v6 (0wx20010DB8, 0w0, 0w0, 0w1)) = "2001:db8::1"`

### <a name="val-towords"></a>`toWords`

```sml
val toWords : t -> Word32.word * Word32.word * Word32.word * Word32.word
```

`toWords a` is the four words of the IPv6 address `a`, the most
significant first; of an IPv4 address, those of `toMapped a`.

**Example** `toWords (v4 (0w192, 0w0, 0w2, 0w1)) = (0w0, 0w0, 0wxFFFF, 0wxC0000201)`

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : Word8Vector.vector -> t option
```

`fromBytes v` is the address of the 4 (IPv4) or 16 (IPv6) bytes of
`v` in network order, and `NONE` for any other length.

**Example** `fromBytes (Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]) = SOME loopbackV4`

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : t -> Word8Vector.vector
```

`toBytes a` is the 4 or 16 bytes of `a` in network order.

**Example** `Word8Vector.length (toBytes loopbackV6) = 16`

## Text

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString a` is the dotted quad of an IPv4 address and the text of
RFC 5952 of an IPv6 one.

RFC 5952 writes the groups in lower case without leading zeros, the
longest run of two or more zero groups as `::` (the first of the
longest), and never `::` for a single group. The last 32 bits are
written as a dotted quad for an IPv4-mapped address (`::ffff:0:0/96`)
and for an IPv4-compatible one (the first 96 bits zero, the next 16
not), and only there, as `inet_ntop` and [`INet6Sock.toString`](../../basis/sig/INET6_SOCK.md#val-tostring) write
them.

**Example** `toString (valOf (fromString "2001:DB8:0:0:1:0:0:1")) = "2001:db8::1:0:0:1"`

**Example** `toString (toMapped (v4 (0w192, 0w0, 0w2, 0w1))) = "::ffff:192.0.2.1"`

**Example** `toString (v6 (0w0, 0w0, 0w0, 0w2)) = "::2"`

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` is the address that the whole of `s` writes, and `NONE`
when it writes none.

An IPv4 address is four decimal numbers of 0 to 255 joined by dots,
each without a leading zero. An IPv6 address is eight groups of one to
four hexadecimal digits in either case, joined by colons, of which a
run of one or more zero groups may be `::` once, and whose last two may
be an IPv4 address written as above. Nothing else is read: no white
space, no zone after `%`, no brackets.

**Example** `fromString "192.0.2.1" = SOME (v4 (0w192, 0w0, 0w2, 0w1))`

**Example** `fromString "192.0.2.01" = NONE andalso fromString "1.2.3" = NONE`

**Example** `fromString "fe80::1%eth0" = NONE`

### <a name="val-scan"></a>`scan`

```sml
val scan : (char, 'a) StringCvt.reader -> (t, 'a) StringCvt.reader
```

`scan getc src` reads an address from the start of `src`, as
[`fromString`](#val-fromstring) reads one.

It reads the longest text that [`fromString`](#val-fromstring) reads and that does not
end inside a run of hexadecimal digits, and skips no white space.

**Example** `StringCvt.scanString scan "192.0.2.1:80" = SOME (v4 (0w192, 0w0, 0w2, 0w1))`

### <a name="val-fromstringlegacy"></a>`fromStringLegacy`

```sml
val fromStringLegacy : string -> t option
```

`fromStringLegacy s` is `fromString s`, and reads as well the forms of
IPv4 address that `inet_aton`, [`NetHostDB.fromString`](../../basis/sig/NET_HOST_DB.md#val-fromstring) and WHATWG's URL
host parser take.

These are one to four numbers joined by dots, each decimal, octal
after a leading `0` or hexadecimal after `0x`. Each number but the last
is a byte, and the last fills the bits the others leave: two numbers
are a byte and 24 bits. Text with a number past its bits is not read.

**Example** `fromStringLegacy "0x7f.1" = fromString "127.0.0.1"`

**Example** `fromStringLegacy "192.0.2.010" = fromString "192.0.2.8"`

### <a name="val-toexpandedstring"></a>`toExpandedString`

```sml
val toExpandedString : t -> string
```

`toExpandedString a` is the eight groups of four hexadecimal digits of
an IPv6 address, in lower case, and the dotted quad of an IPv4 one.

**Example** `toExpandedString loopbackV6 = "0000:0000:0000:0000:0000:0000:0000:0001"`

### <a name="val-toreversename"></a>`toReverseName`

```sml
val toReverseName : t -> string
```

`toReverseName a` is the domain name under which the DNS keeps the
name of `a`, with no final dot.

It is the bytes of an IPv4 address in reverse order under
"in-addr.arpa" (RFC 1035, section 3.5), and the hexadecimal digits of
an IPv6 one in reverse order under "ip6.arpa" (RFC 3596, section 2.5).

**Example** `toReverseName (v4 (0w192, 0w0, 0w2, 0w1)) = "1.2.0.192.in-addr.arpa"`

## Well-known addresses

### <a name="val-anyv4"></a>`anyV4`

```sml
val anyV4 : t
```

The IPv4 address that means none in particular, `0.0.0.0`.

### <a name="val-anyv6"></a>`anyV6`

```sml
val anyV6 : t
```

The IPv6 address that means none in particular, `::`.

### <a name="val-loopbackv4"></a>`loopbackV4`

```sml
val loopbackV4 : t
```

The IPv4 loopback address, `127.0.0.1`.

### <a name="val-loopbackv6"></a>`loopbackV6`

```sml
val loopbackV6 : t
```

The IPv6 loopback address, `::1`.

### <a name="val-broadcast"></a>`broadcast`

```sml
val broadcast : t
```

The IPv4 limited broadcast address, `255.255.255.255`.

## IPv4 inside IPv6

### <a name="val-tomapped"></a>`toMapped`

```sml
val toMapped : t -> t
```

`toMapped a` is the IPv4-mapped IPv6 address `::ffff:a.b.c.d` of an
IPv4 address `a` (RFC 4291, section 2.5.5.2), and `a` itself when it
is an IPv6 address.

**Example** `toMapped loopbackV4 = valOf (fromString "::ffff:127.0.0.1")`

### <a name="val-unmap"></a>`unmap`

```sml
val unmap : t -> t
```

`unmap a` is the IPv4 address that an IPv4-mapped `a` carries, and `a`
itself otherwise.

**Law** `toWord32 (unmap (toMapped (fromWord32 w))) = SOME w` (for every `w : Word32.word`)

**Example** `unmap (valOf (fromString "::ffff:192.0.2.1")) = v4 (0w192, 0w0, 0w2, 0w1)`

## The special-purpose registries

### <a name="type-special"></a>`special`

```sml
type special = {network : t, length : int, name : string, rfc : string,
                allocated : string, terminated : string option,
                source : bool option, destination : bool option, forwardable : bool option,
                globallyReachable : bool option, reservedByProtocol : bool option}
```

A row of an IANA special-purpose address registry: its block, name,
RFC, dates and its five columns.

The name and the RFC are as the registry writes them, and the dates
are when the block was made and when it ends. A column is `NONE` where the registry gives no value: "N/A" for
Teredo and 6to4, whose reach depends on the address inside, and
nothing for the blocks no longer in use. `source` and `destination` say
whether an address of the block is valid as the source or the
destination of a datagram that crosses two devices; `forwardable`
whether a router may forward one to it between external interfaces;
`globallyReachable` whether it may go beyond an administrative domain;
and `reservedByProtocol` whether IP itself treats the block specially.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-special.network"></a>`network` | `t` |  |
| <a name="fld-special.length"></a>`length` | `int` |  |
| <a name="fld-special.name"></a>`name` | `string` |  |
| <a name="fld-special.rfc"></a>`rfc` | `string` |  |
| <a name="fld-special.allocated"></a>`allocated` | `string` |  |
| <a name="fld-special.terminated"></a>`terminated` | `string option` |  |
| <a name="fld-special.source"></a>`source` | `bool option` |  |
| <a name="fld-special.destination"></a>`destination` | `bool option` |  |
| <a name="fld-special.forwardable"></a>`forwardable` | `bool option` |  |
| <a name="fld-special.globallyreachable"></a>`globallyReachable` | `bool option` |  |
| <a name="fld-special.reservedbyprotocol"></a>`reservedByProtocol` | `bool option` |  |

### <a name="val-registry"></a>`registry`

```sml
val registry : special list
```

The rows of the IPv4 registry, then those of the IPv6 one, in their
order.

The IPv4 registry is transcribed as it was updated on 2026-12-08, and
the IPv6 one as it was updated on 2025-10-09. The row of
"192.0.0.170/32, 192.0.0.171/32" is one entry for each block.

**Example** `length registry = 26 + 25`

### <a name="val-special"></a>`special`

```sml
val special : t -> special option
```

`special a` is the row of [`registry`](#val-registry) whose block holds `a` and is the
smallest such, and `NONE` when no block holds it.

**Example** `Option.map #name (special (v4 (0w192, 0w0, 0w2, 0w1))) = SOME "Documentation (TEST-NET-1)"`

### <a name="val-isunspecified"></a>`isUnspecified`

```sml
val isUnspecified : t -> bool
```

`isUnspecified a` is whether `a` is `0.0.0.0` or `::`.

**Example** `isUnspecified anyV6 andalso not (isUnspecified loopbackV6)`

### <a name="val-isloopback"></a>`isLoopback`

```sml
val isLoopback : t -> bool
```

`isLoopback a` is whether `a` is in `127.0.0.0/8` or is `::1`.

**Example** `isLoopback (v4 (0w127, 0w1, 0w2, 0w3)) andalso not (isLoopback (toMapped loopbackV4))`

### <a name="val-isprivate"></a>`isPrivate`

```sml
val isPrivate : t -> bool
```

`isPrivate a` is whether `a` is in a block of private use of RFC 1918,
or is a unique local address of RFC 4193.

The blocks are `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` and
`fc00::/7`. Shared, link-local and loopback addresses are not private
in this sense: [`isGlobal`](#val-isglobal) says what is not globally reachable.

**Example** `isPrivate (v4 (0w172, 0w31, 0w255, 0w255)) andalso not (isPrivate (v4 (0w172, 0w32, 0w0, 0w0)))`

### <a name="val-islinklocal"></a>`isLinkLocal`

```sml
val isLinkLocal : t -> bool
```

`isLinkLocal a` is whether `a` is a unicast address of the link:
`169.254.0.0/16` (RFC 3927) or `fe80::/10` (RFC 4291).

**Example** `isLinkLocal (valOf (fromString "fe80::1"))`

### <a name="val-issharedaddressspace"></a>`isSharedAddressSpace`

```sml
val isSharedAddressSpace : t -> bool
```

`isSharedAddressSpace a` is whether `a` is in `100.64.0.0/10`, the
addresses of carrier-grade NAT (RFC 6598).

**Example** `isSharedAddressSpace (v4 (0w100, 0w127, 0w0, 0w1))`

### <a name="val-isdocumentation"></a>`isDocumentation`

```sml
val isDocumentation : t -> bool
```

`isDocumentation a` is whether `a` is in a block kept for examples
and documentation.

The blocks are `192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`
(RFC 5737), `2001:db8::/32` (RFC 3849) and `3fff::/20` (RFC 9637).

**Example** `isDocumentation (valOf (fromString "3fff:fff::1"))`

### <a name="val-isbenchmarking"></a>`isBenchmarking`

```sml
val isBenchmarking : t -> bool
```

`isBenchmarking a` is whether `a` is in `198.18.0.0/15` (RFC 2544) or
`2001:2::/48` (RFC 5180).

**Example** `isBenchmarking (v4 (0w198, 0w19, 0w0, 0w1))`

### <a name="val-ismulticast"></a>`isMulticast`

```sml
val isMulticast : t -> bool
```

`isMulticast a` is whether `a` is in `224.0.0.0/4` (RFC 5771) or
`ff00::/8` (RFC 4291).

**Example** `isMulticast (valOf (fromString "ff02::1"))`

### <a name="val-isbroadcast"></a>`isBroadcast`

```sml
val isBroadcast : t -> bool
```

`isBroadcast a` is whether `a` is `255.255.255.255`.

**Example** `isBroadcast broadcast`

### <a name="val-isreserved"></a>`isReserved`

```sml
val isReserved : t -> bool
```

`isReserved a` is the registries' column Reserved-by-Protocol for `a`:
whether IP itself treats it specially.

The smallest block of [`registry`](#val-registry) that holds `a` and has a value
decides, and an address in none is not reserved. So the blocks of
"this network", loopback, link-local and NAT64 discovery, `240.0.0.0/4`,
the limited broadcast address, `::`, `::1` and the IPv4-mapped
addresses are reserved.

**Example** `isReserved (v4 (0w240, 0w0, 0w0, 0w1)) andalso not (isReserved (v4 (0w10, 0w0, 0w0, 0w1)))`

### <a name="val-isglobal"></a>`isGlobal`

```sml
val isGlobal : t -> bool
```

`isGlobal a` is the registries' column Globally Reachable for `a`:
whether a datagram to it may be forwarded beyond an administrative
domain.

The smallest block of [`registry`](#val-registry) that holds `a` and has a value
decides, so that `192.0.0.9` is globally reachable inside
`192.0.0.0/24`, which is not, and Teredo's `2001::/32` (N/A) takes the
value of `2001::/23`; an address in no block is globally reachable.
Multicast blocks are not in these registries: their reach is
[`multicastScope`](#val-multicastscope)'s. An IPv4-mapped address is not globally reachable;
a program that reads it as the IPv4 address asks `isGlobal (unmap a)`.

**Example** `isGlobal (v4 (0w8, 0w8, 0w8, 0w8)) andalso not (isGlobal (v4 (0w192, 0w168, 0w1, 0w1)))`

**Example** `isGlobal (v4 (0w192, 0w0, 0w0, 0w9)) andalso not (isGlobal (v4 (0w192, 0w0, 0w0, 0w8)))`

### <a name="val-multicastscope"></a>`multicastScope`

```sml
val multicastScope : t -> int option
```

`multicastScope a` is the scope of a multicast address `a`, as the
scope field of RFC 4291, section 2.7, numbers them, and `NONE` when
`a` is not a multicast address.

For IPv6 it is the field itself: 1 interface-local, 2 link-local,
3 realm-local, 4 admin-local, 5 site-local, 8 organization-local,
14 global. IPv4 has no such field, and its blocks are given the scope
that RFC 5771 and RFC 2365 give them: `224.0.0.0/24` link-local (2),
`239.255.0.0/16` site-local (5), `239.192.0.0/14` organization-local
(8), the rest of `239.0.0.0/8`, scoped by its administrators,
admin-local (4), and the rest of `224.0.0.0/4` global (14).

**Example** `multicastScope (valOf (fromString "ff05::2")) = SOME 5`

**Example** `multicastScope (v4 (0w224, 0w0, 0w0, 0w251)) = SOME 2 andalso multicastScope loopbackV4 = NONE`

## Order

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` puts IPv4 addresses before IPv6 ones, and orders the
addresses of a version as the numbers they are.

**Example** `compare (broadcast, anyV6) = LESS`

### <a name="val-hash"></a>`hash`

```sml
val hash : t -> word
```

`hash a` is a hash of `a`: equal addresses have equal hashes.

### <a name="val-succ"></a>`succ`

```sml
val succ : t -> t option
```

`succ a` is the address after `a` of its version, and `NONE` after
the last.

**Example** `succ (v4 (0w192, 0w0, 0w2, 0w255)) = SOME (v4 (0w192, 0w0, 0w3, 0w0)) andalso succ broadcast = NONE`

### <a name="val-pred"></a>`pred`

```sml
val pred : t -> t option
```

`pred a` is the address before `a` of its version, and `NONE` before
the first.

**Example** `pred loopbackV6 = SOME anyV6 andalso pred anyV6 = NONE`

## See also

[`IP_PREFIX`](../sig/IP_PREFIX.md), [`SOCK_ADDR`](../sig/SOCK_ADDR.md), [`HOST_PORT`](../sig/HOST_PORT.md)

---

<sub>Generated by runedoc from lib/net/addr/ip\_addr\_sig.sml; do not edit.</sub>
