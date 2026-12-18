# signature PKI_HOST

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_HOST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_host\_sig.sml](../../../../lib/pki/pki_host_sig.sml) |

## Synopsis

```sml
signature PKI_HOST
structure PkiHost :> PKI_HOST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiHost`](../str/PkiHost.md) | PkiHost: RFC 9525 / RFC 6125 strict hostname, IDN (lib/idna), IPv4/IPv6 matching and RFC 5280 section 4.2.1.10 NameConstraints enforcement (docs/plans/lib/pki.md, M8). | [lib/pki/pki\_host.sml](../../../../lib/pki/pki_host.sml) |

RFC 9525 / RFC 6125 hostname, IDN (`lib/idna`), IPv4/IPv6 SAN matching and
RFC 5280 section 4.2.1.10 `NameConstraints` enforcement.

## Interface

<pre>
signature PKI_HOST =
sig
  datatype <a href="#type-host_id">host_id</a> =
      <a href="#con-dnsname">DnsName</a> of string
    | <a href="#con-ipv4">IpV4</a> of Word8Vector.vector
    | <a href="#con-ipv6">IpV6</a> of Word8Vector.vector
  val <a href="#val-fromipaddr">fromIpAddr</a> : IpAddr.t -&gt; host_id
  val <a href="#val-parsehostid">parseHostId</a> : string -&gt; host_id
  val <a href="#val-matchdnspattern">matchDnsPattern</a> : {<a href="#fld-matchdnspattern.pattern">pattern</a> : string, <a href="#fld-matchdnspattern.host">host</a> : string} -&gt; bool
  val <a href="#val-matchcertificate">matchCertificate</a> : {
    <a href="#fld-matchcertificate.cert">cert</a> : X509.certificate,
    <a href="#fld-matchcertificate.host">host</a> : host_id,
    <a href="#fld-matchcertificate.allowcommonnamefallback">allowCommonNameFallback</a> : bool
  } -&gt; bool
  val <a href="#val-checknameconstraints">checkNameConstraints</a> : {
    <a href="#fld-checknameconstraints.constraints">constraints</a> : X509Ext.name_constraints list,
    <a href="#fld-checknameconstraints.cert">cert</a> : X509.certificate,
    <a href="#fld-checknameconstraints.maxchecks">maxChecks</a> : int
  } -&gt; bool * string option
end
</pre>

### <a name="type-host_id"></a>`host_id`

```sml
datatype host_id =
    DnsName of string
  | IpV4 of Word8Vector.vector
  | IpV6 of Word8Vector.vector
```

Normalized target service identity for TLS/HTTPS certificate verification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dnsname"></a>`DnsName` | `string` | Lowercase ASCII / UTS \#46 A-label domain name (no trailing dot). |
| <a name="con-ipv4"></a>`IpV4` | `Word8Vector.vector` | 4-byte IPv4 address. |
| <a name="con-ipv6"></a>`IpV6` | `Word8Vector.vector` | 16-byte IPv6 address. |

### <a name="val-fromipaddr"></a>`fromIpAddr`

```sml
val fromIpAddr : IpAddr.t -> host_id
```

`fromIpAddr addr` converts a `lib/net/addr` [`IpAddr.t`](../../net-addr/sig/IP_ADDR.md#type-t) into an [`IpV4`](#con-ipv4) or [`IpV6`](#con-ipv6) [`host_id`](#type-host_id).

**Example** `PkiHost.fromIpAddr IpAddr.loopbackV4 = PkiHost.parseHostId "127.0.0.1"`

### <a name="val-parsehostid"></a>`parseHostId`

```sml
val parseHostId : string -> host_id
```

`parseHostId s` parses an IPv4 literal, IPv6 literal (with or without `[...]`), or normalizes a DNS/IDN name via `lib/idna` UTS \#46 `toAscii`.

**Example** `PkiHost.parseHostId "Example.COM." = PkiHost.DnsName "example.com"`

### <a name="val-matchdnspattern"></a>`matchDnsPattern`

```sml
val matchDnsPattern : {pattern : string, host : string} -> bool
```

`matchDnsPattern {pattern, host}` matches a certificate `dNSName` pattern against normalized `host` per RFC 9525 strict single-leftmost-label wildcard rules.

**Example** `PkiHost.matchDnsPattern {pattern = "*.example.com", host = "api.example.com"} andalso not (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "a.b.example.com"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchdnspattern.pattern"></a>`pattern` | `string` |  |
| <a name="fld-matchdnspattern.host"></a>`host` | `string` |  |

### <a name="val-matchcertificate"></a>`matchCertificate`

```sml
val matchCertificate : {
  cert : X509.certificate,
  host : host_id,
  allowCommonNameFallback : bool
} -> bool
```

`matchCertificate spec` checks whether `cert` authorizes `host` via SAN (checking Subject `CN` only if SAN is absent and fallback is enabled).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchcertificate.cert"></a>`cert` | `X509.certificate` |  |
| <a name="fld-matchcertificate.host"></a>`host` | `host_id` |  |
| <a name="fld-matchcertificate.allowcommonnamefallback"></a>`allowCommonNameFallback` | `bool` |  |

### <a name="val-checknameconstraints"></a>`checkNameConstraints`

```sml
val checkNameConstraints : {
  constraints : X509Ext.name_constraints list,
  cert : X509.certificate,
  maxChecks : int
} -> bool * string option
```

`checkNameConstraints spec` checks all SANs and Subject DN of `cert` against ancestor `NameConstraints`, returning `(true, NONE)` or `(false, SOME reason)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checknameconstraints.constraints"></a>`constraints` | `X509Ext.name_constraints list` |  |
| <a name="fld-checknameconstraints.cert"></a>`cert` | `X509.certificate` |  |
| <a name="fld-checknameconstraints.maxchecks"></a>`maxChecks` | `int` |  |

---

<sub>Generated by runedoc from lib/pki/pki\_host\_sig.sml; do not edit.</sub>
