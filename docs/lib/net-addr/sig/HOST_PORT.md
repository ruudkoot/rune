# signature HOST_PORT

[Network addresses](../README.md) &rsaquo; Networking and protocols &rsaquo; **HOST_PORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/net/addr/host\_port\_sig.sml](../../../../lib/net/addr/host_port_sig.sml) |

## Synopsis

```sml
signature HOST_PORT
structure HostPort :> HOST_PORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HostPort`](../str/HostPort.md) | HostPort: a host and maybe a port, and their text. | [lib/net/addr/host\_port.sml](../../../../lib/net/addr/host_port.sml) |

A host and maybe a port, as a program is told them: `"example.com"`,
`"example.com:443"`, `"192.0.2.1:80"`, `"[2001:db8::1]:443"`,
`"[fe80::1%eth0]:80"`. The host is a name, which a resolver has still to
look up, or an IP address, with an IPv6 address's zone kept as its text
for the program to resolve.

The text is that of the host and port of a URI's authority (RFC 3986,
section 3.2.2): an IPv6 address is in brackets, which a port may
follow, and its zone is in the brackets after `%`, as RFC 4007, section
11, writes it (not RFC 6874's `%25`). An IPv6 address without brackets
is read too, when no port follows it.

## Interface

<pre>
signature HOST_PORT =
sig
  datatype <a href="#type-host">host</a> =
      <a href="#con-name">Name</a> of string
    | <a href="#con-addr">Addr</a> of IpAddr.t * string option
  type <a href="#type-t">t</a> = {<a href="#fld-t.host">host</a> : host, <a href="#fld-t.port">port</a> : int option}
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-withdefaultport">withDefaultPort</a> : t * int -&gt; {<a href="#fld-withdefaultport.host">host</a> : host, <a href="#fld-withdefaultport.port">port</a> : int}
end
</pre>

### <a name="type-host"></a>`host`

```sml
datatype host =
    Name of string
  | Addr of IpAddr.t * string option
```

A host: a name, or an address with the zone that follows an IPv6
address, as its text.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-name"></a>`Name` | `string` |  |
| <a name="con-addr"></a>`Addr` | `IpAddr.t * string option` |  |

### <a name="type-t"></a>`t`

```sml
type t = {host : host, port : int option}
```

A host and its port, if one was given.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.host"></a>`host` | `host` |  |
| <a name="fld-t.port"></a>`port` | `int option` |  |

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` is the host and port that the whole of `s` writes, and
`NONE` when it writes none.

The text is a host, then maybe `:` and a port of decimal digits whose
value is at most 65535. The host is an IPv4 address as
[`IpAddr.fromString`](../sig/IP_ADDR.md#val-fromstring) reads it, an IPv6 address with maybe a `%` and a
zone, in brackets, or a name. Text with two or more colons and no
brackets is an IPv6 address with no port, since a port cannot be told
from its last group: `"::1"` is an address and `"2001:db8::1:80"` is
one too, never a port.

A name is not empty and is made of labels joined by dots, none of them
empty but for one after a final dot. It may hold any byte but the ASCII
ones that WHATWG's URL Standard forbids in a domain: the controls,
space, delete and `# % / : < > ? @ [ \ ] ^ |`. Bytes past ASCII are
taken as they are, for lib/idna to convert before the name is looked
up. A name whose last label is a number, decimal or after `0x`,
is refused, as WHATWG's URL Standard reads such text as an IPv4
address: `"192.0.2.01"`, `"1.2.3"` and `"0x7f.1"` are not names. A
zone is made of the bytes a name may hold, dots among them.

**Example** `fromString "example.com:443" = SOME {host = Name "example.com", port = SOME 443}`

**Example** `fromString "[fe80::1%eth0]:80" = SOME {host = Addr (valOf (IpAddr.fromString "fe80::1"), SOME "eth0"), port = SOME 80}`

**Example** `fromString "::1" = SOME {host = Addr (IpAddr.loopbackV6, NONE), port = NONE}`

**Example** `fromString "example.com:65536" = NONE andalso fromString ":80" = NONE andalso fromString "a..b" = NONE`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString hp` is the text of `hp` that [`fromString`](#val-fromstring) reads.

It is the name, the IPv4 address, or the IPv6 address in brackets with
its zone, then `:` and the port if there is one. A zone of an IPv4
address is not written.

**Example** `toString {host = Addr (IpAddr.loopbackV6, NONE), port = SOME 80} = "[::1]:80"`

**Example** `toString {host = Name "example.com", port = NONE} = "example.com"`

### <a name="val-withdefaultport"></a>`withDefaultPort`

```sml
val withDefaultPort : t * int -> {host : host, port : int}
```

`withDefaultPort (hp, p)` is the host of `hp` and its port, or `p` when
it has none.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `p` is not in 0 .. 65535.

**Example** `withDefaultPort (valOf (fromString "example.com"), 443) = {host = Name "example.com", port = 443}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withdefaultport.host"></a>`host` | `host` |  |
| <a name="fld-withdefaultport.port"></a>`port` | `int` |  |

## See also

[`SOCK_ADDR`](../sig/SOCK_ADDR.md), [`IP_ADDR`](../sig/IP_ADDR.md)

---

<sub>Generated by runedoc from lib/net/addr/host\_port\_sig.sml; do not edit.</sub>
