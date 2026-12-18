# signature SOCK_ADDR

[Network addresses](../README.md) &rsaquo; Networking and protocols &rsaquo; **SOCK_ADDR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/net/addr/sock\_addr\_sig.sml](../../../../lib/net/addr/sock_addr_sig.sml) |

## Synopsis

```sml
signature SOCK_ADDR
structure SockAddr :> SOCK_ADDR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SockAddr`](../str/SockAddr.md) | SockAddr: the addresses of the ends of sockets and their text. | [lib/net/addr/sock\_addr.sml](../../../../lib/net/addr/sock_addr.sml) |

The addresses of the ends of sockets: an IP address with a port, and for
IPv6 a flow label and a zone (RFC 3493, `sockaddr_in6`), or the name of a
Unix socket in the file system or in Linux's abstract namespace.

## Interface

<pre>
signature SOCK_ADDR =
sig
  datatype <a href="#type-t">t</a> =
      <a href="#con-ip">Ip</a> of {<a href="#fld-ip.addr">addr</a> : IpAddr.t, <a href="#fld-ip.port">port</a> : int, <a href="#fld-ip.flow">flow</a> : Word32.word, <a href="#fld-ip.scope">scope</a> : Word32.word}
    | <a href="#con-unix">Unix</a> of string
    | <a href="#con-unixabstract">UnixAbstract</a> of string
  val <a href="#val-ip">ip</a> : IpAddr.t * int -&gt; t
  val <a href="#val-addr">addr</a> : t -&gt; IpAddr.t option
  val <a href="#val-port">port</a> : t -&gt; int option
  val <a href="#val-withport">withPort</a> : t * int -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
  val <a href="#val-fromstringwith">fromStringWith</a> : (string -&gt; Word32.word option) -&gt; string -&gt; t option
  val <a href="#val-compare">compare</a> : t * t -&gt; order
end
</pre>

### <a name="type-t"></a>`t`

```sml
datatype t =
    Ip of {addr : IpAddr.t, port : int, flow : Word32.word, scope : Word32.word}
  | Unix of string
  | UnixAbstract of string
```

An address: an IP address and port, the path of a Unix socket, or a
name of Linux's abstract namespace.

[`Ip`](#con-ip) holds an address of either version with a port of 0 to 65535;
`flow` (the flow information) and `scope` (the zone's interface
number, 0 for none) are those of IPv6 and are 0 for IPv4. [`Unix`](#con-unix) holds
a path, and [`UnixAbstract`](#con-unixabstract) a name of the abstract namespace, without
its first NUL.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ip"></a>`Ip` | `{addr : IpAddr.t, port : int, flow : Word32.word, scope : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ip.addr"></a>`addr` | `IpAddr.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ip.port"></a>`port` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ip.flow"></a>`flow` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ip.scope"></a>`scope` | `Word32.word` |  |
| <a name="con-unix"></a>`Unix` | `string` |  |
| <a name="con-unixabstract"></a>`UnixAbstract` | `string` |  |

### <a name="val-ip"></a>`ip`

```sml
val ip : IpAddr.t * int -> t
```

`ip (a, port)` is `Ip {addr = a, port = port, flow = 0w0, scope = 0w0}`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `port` is not in 0 .. 65535.

**Example** `toString (ip (IpAddr.loopbackV4, 8080)) = "127.0.0.1:8080"`

### <a name="val-addr"></a>`addr`

```sml
val addr : t -> IpAddr.t option
```

`addr s` is the IP address of `s`, and `NONE` for a Unix socket.

**Example** `addr (ip (IpAddr.loopbackV6, 80)) = SOME IpAddr.loopbackV6 andalso addr (Unix "/run/x") = NONE`

### <a name="val-port"></a>`port`

```sml
val port : t -> int option
```

`port s` is the port of `s`, and `NONE` for a Unix socket.

**Example** `port (ip (IpAddr.loopbackV6, 80)) = SOME 80`

### <a name="val-withport"></a>`withPort`

```sml
val withPort : t * int -> t
```

`withPort (s, p)` is `s` with the port `p`, and a Unix socket's `s`
itself.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `p` is not in 0 .. 65535.

**Example** `withPort (ip (IpAddr.loopbackV4, 0), 443) = ip (IpAddr.loopbackV4, 443)`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString s` is the text of `s`.

It is `192.0.2.1:80` for IPv4 and `[2001:db8::1]:80` for IPv6, with
the zone's number after `%` when it is not 0, as in `[fe80::1%3]:80`;
the flow is not written, nor is a zone of IPv4. A path is `unix:`
followed by the path, as `unix:/run/x.sock`, and an abstract name is
`unix:@` followed by the name.

**Example** `toString (Ip {addr = valOf (IpAddr.fromString "fe80::1"), port = 80, flow = 0w0, scope = 0w3}) = "[fe80::1%3]:80"`

**Example** `toString (UnixAbstract "name") = "unix:@name"`

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` is the address that the whole of `s` writes in the
forms of [`toString`](#val-tostring), and `NONE` when it writes none.

The address is read as [`IpAddr.fromString`](../sig/IP_ADDR.md#val-fromstring) reads it, the port is
decimal digits with a value up to 65535, and the zone is a number
below 2^32 written in decimal.

**Law** `Option.map toString (fromString (toString (ip (IpAddr.fromWord32 w, 80)))) = SOME (toString (ip (IpAddr.fromWord32 w, 80)))` (for every `w : Word32.word`)

**Example** `fromString "[2001:db8::1]:443" = SOME (ip (valOf (IpAddr.fromString "2001:db8::1"), 443))`

**Example** `fromString "2001:db8::1:443" = NONE andalso fromString "192.0.2.1" = NONE`

### <a name="val-fromstringwith"></a>`fromStringWith`

```sml
val fromStringWith : (string -> Word32.word option) -> string -> t option
```

`fromStringWith zone s` is `fromString s`, but reads a zone that is
not a number as the name of an interface.

The number of the interface is what `zone` gives for its name, and
the address is `NONE` when `zone` gives none.

**Example** `fromStringWith (fn "eth0" => SOME 0w2 | _ => NONE) "[fe80::1%eth0]:80" = fromString "[fe80::1%2]:80"`

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (s, t)` puts the IP addresses first, then the paths, then the
abstract names.

IP addresses are ordered by address, port, flow and zone, and paths
and names as [`String.compare`](../../basis/sig/STRING.md#val-compare) orders them.

**Example** `compare (ip (IpAddr.loopbackV4, 80), Unix "/run/x") = LESS`

## See also

[`IP_ADDR`](../sig/IP_ADDR.md), [`HOST_PORT`](../sig/HOST_PORT.md)

---

<sub>Generated by runedoc from lib/net/addr/sock\_addr\_sig.sml; do not edit.</sub>
