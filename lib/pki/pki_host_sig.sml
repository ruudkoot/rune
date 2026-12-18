(* RFC 9525 / RFC 6125 hostname, IDN (`lib/idna`), IPv4/IPv6 SAN matching and
   RFC 5280 section 4.2.1.10 `NameConstraints` enforcement.

   Area: Cryptography and digests *)
signature PKI_HOST =
sig
  (* Normalized target service identity for TLS/HTTPS certificate verification. *)
  datatype host_id =
      DnsName of string          (* Lowercase ASCII / UTS #46 A-label domain name (no trailing dot). *)
    | IpV4 of Word8Vector.vector (* 4-byte IPv4 address. *)
    | IpV6 of Word8Vector.vector (* 16-byte IPv6 address. *)

  (* `fromIpAddr addr` converts a `lib/net/addr` `IpAddr.t` into an `IpV4` or `IpV6` `host_id`.

     Example: `PkiHost.fromIpAddr IpAddr.loopbackV4 = PkiHost.parseHostId "127.0.0.1"` *)
  val fromIpAddr : IpAddr.t -> host_id

  (* `parseHostId s` parses an IPv4 literal, IPv6 literal (with or without `[...]`), or normalizes a DNS/IDN name via `lib/idna` UTS #46 `toAscii`.

     Example: `PkiHost.parseHostId "Example.COM." = PkiHost.DnsName "example.com"` *)
  val parseHostId : string -> host_id

  (* `matchDnsPattern {pattern, host}` matches a certificate `dNSName` pattern against normalized `host` per RFC 9525 strict single-leftmost-label wildcard rules.

     Example: `PkiHost.matchDnsPattern {pattern = "*.example.com", host = "api.example.com"} andalso not (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "a.b.example.com"})` *)
  val matchDnsPattern : {pattern : string, host : string} -> bool

  (* `matchCertificate spec` checks whether `cert` authorizes `host` via SAN (checking Subject `CN` only if SAN is absent and fallback is enabled). *)
  val matchCertificate : {
    cert : X509.certificate,
    host : host_id,
    allowCommonNameFallback : bool
  } -> bool

  (* `checkNameConstraints spec` checks all SANs and Subject DN of `cert` against ancestor `NameConstraints`, returning `(true, NONE)` or `(false, SOME reason)`. *)
  val checkNameConstraints : {
    constraints : X509Ext.name_constraints list,
    cert : X509.certificate,
    maxChecks : int
  } -> bool * string option
end
