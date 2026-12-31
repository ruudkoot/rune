# signature NET_RESOLVER

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_RESOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/net/resolver\_sig.sml](../../../../lib/net/resolver_sig.sml) |

## Synopsis

```sml
signature NET_RESOLVER
structure NetResolver :> NET_RESOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetResolver`](../str/NetResolver.md) |  | [lib/net/resolver.sml](../../../../lib/net/resolver.sml) |

Names to addresses. A resolver is a value: the system's (getaddrinfo),
one of a table for tests, or one a DNS client makes of its own functions
([`custom`](#val-custom)), so that what connects by name ([`Tcp.connectHost`](../sig/TCP.md#val-connecthost)) can be given
any of them (docs/plans/lib/net.md, D9).

Two rules hold before any resolver is asked: an address written as text
is itself, and `localhost`, with any name under `.localhost`, is the
loopback addresses (RFC 6761, 6.3) and goes to no resolver. Names are
ASCII: an internationalized name is made ASCII first (`toAscii` of the library idna).

## Interface

<pre>
signature NET_RESOLVER =
sig
  type <a href="#type-resolver">resolver</a>
  datatype <a href="#type-family">family</a> = <a href="#con-anyfamily">AnyFamily</a> | <a href="#con-onlyv4">OnlyV4</a> | <a href="#con-onlyv6">OnlyV6</a>
  type <a href="#type-query">query</a> = {<a href="#fld-query.host">host</a> : string, <a href="#fld-query.family">family</a> : family, <a href="#fld-query.deadline">deadline</a> : NetDeadline.t}
  val <a href="#val-system">system</a> : resolver
  val <a href="#val-lookup">lookup</a> : resolver * query -&gt; IpAddr.t list
  val <a href="#val-lookuphost">lookupHost</a> : string -&gt; IpAddr.t list
  val <a href="#val-reverse">reverse</a> : resolver * IpAddr.t * NetDeadline.t -&gt; string list
  val <a href="#val-custom">custom</a> : {<a href="#fld-custom.name">name</a> : string, <a href="#fld-custom.lookup">lookup</a> : query -&gt; IpAddr.t list,
                <a href="#fld-custom.reverse">reverse</a> : IpAddr.t * NetDeadline.t -&gt; string list} -&gt; resolver
  val <a href="#val-static">static</a> : (string * IpAddr.t list) list -&gt; resolver
  val <a href="#val-fallback">fallback</a> : resolver * resolver -&gt; resolver
  val <a href="#val-name">name</a> : resolver -&gt; string
  val <a href="#val-islocalhost">isLocalhost</a> : string -&gt; bool
  val <a href="#val-serviceport">servicePort</a> : string * {<a href="#fld-serviceport.udp">udp</a> : bool} -&gt; int option
  val <a href="#val-hostname">hostName</a> : unit -&gt; string
end
</pre>

### <a name="type-resolver"></a>`resolver`

```sml
type resolver
```

A resolver.

### <a name="type-family"></a>`family`

```sml
datatype family = AnyFamily | OnlyV4 | OnlyV6
```

The addresses a lookup asks for.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anyfamily"></a>`AnyFamily` |  |  |
| <a name="con-onlyv4"></a>`OnlyV4` |  |  |
| <a name="con-onlyv6"></a>`OnlyV6` |  |  |

### <a name="type-query"></a>`query`

```sml
type query = {host : string, family : family, deadline : NetDeadline.t}
```

A lookup: the name, the family, and the deadline a resolver that can
keep one keeps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-query.host"></a>`host` | `string` |  |
| <a name="fld-query.family"></a>`family` | `family` |  |
| <a name="fld-query.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-system"></a>`system`

```sml
val system : resolver
```

The system's resolver, getaddrinfo (GetAddrInfoW on Windows), through
the current driver.

It gives the addresses of the families the machine has (AI\_ADDRCONFIG),
or of every family where that leaves none, in the system's order (RFC
6724\). It waits as the calling fiber alone ([`Fiber`](../../basis/str/Fiber.md)), and cannot keep a
deadline.

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : resolver * query -> IpAddr.t list
```

`lookup (r, q)` is the addresses of `#host q`, in the resolver's order,
each once.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `NameNotFound` where there are none,
`NameTemporary` where the answer may come later, `NameFailure`
otherwise.

**Example** `lookup (system, {host = "192.0.2.1", family = AnyFamily, deadline = NetDeadline.never}) = [IpAddr.v4 (0w192, 0w0, 0w2, 0w1)]`

### <a name="val-lookuphost"></a>`lookupHost`

```sml
val lookupHost : string -> IpAddr.t list
```

`lookupHost name` is [`lookup`](#val-lookup) of the system's resolver for any family,
with no deadline.

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : resolver * IpAddr.t * NetDeadline.t -> string list
```

`reverse (r, a, deadline)` is the names of `a`; \[\] where it has none.

### <a name="val-custom"></a>`custom`

```sml
val custom : {name : string, lookup : query -> IpAddr.t list,
              reverse : IpAddr.t * NetDeadline.t -> string list} -> resolver
```

`custom {name, lookup, reverse}` is a resolver of the functions: a DNS
client's, a cache's. The two rules above hold before `lookup` is asked.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custom.name"></a>`name` | `string` |  |
| <a name="fld-custom.lookup"></a>`lookup` | `query -> IpAddr.t list` |  |
| <a name="fld-custom.reverse"></a>`reverse` | `IpAddr.t * NetDeadline.t -> string list` |  |

### <a name="val-static"></a>`static`

```sml
val static : (string * IpAddr.t list) list -> resolver
```

`static table` answers from the table, names in any case; a name it
does not have is `NameNotFound`.

**Example** `lookup (static [("db.test", [IpAddr.loopbackV4])], {host = "DB.test", family = AnyFamily, deadline = NetDeadline.never}) = [IpAddr.loopbackV4]`

### <a name="val-fallback"></a>`fallback`

```sml
val fallback : resolver * resolver -> resolver
```

`fallback (a, b)` asks `a`, and `b` where `a` has no such name.

### <a name="val-name"></a>`name`

```sml
val name : resolver -> string
```

`name r` is the resolver's name: "system", "static", or a custom one's.

**Example** `name system = "system"`

### <a name="val-islocalhost"></a>`isLocalhost`

```sml
val isLocalhost : string -> bool
```

`isLocalhost name` is whether `name` is `localhost` or under
`.localhost`, in any case, with or without a final dot.

**Example** `isLocalhost "api.LOCALHOST." = true`

### <a name="val-serviceport"></a>`servicePort`

```sml
val servicePort : string * {udp : bool} -> int option
```

`servicePort (service, {udp})` is the port of a service by name or
number, from the services database.

**Example** `servicePort ("8080", {udp = false}) = SOME 8080`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serviceport.udp"></a>`udp` | `bool` |  |

### <a name="val-hostname"></a>`hostName`

```sml
val hostName : unit -> string
```

`hostName ()` is the name of this machine.

## See also

[`TCP`](../sig/TCP.md), [`NET_DRIVER`](../sig/NET_DRIVER.md)

---

<sub>Generated by runedoc from lib/net/resolver\_sig.sml; do not edit.</sub>
