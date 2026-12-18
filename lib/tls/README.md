# Transport Layer Security

<!-- Area: Networking and protocols -->

Pure Standard ML '97 Transport Layer Security (TLS 1.3 RFC 8446, TLS 1.2
PFS+AEAD RFC 5246/7627/5746, and QUIC-TLS RFC 9001/9369) library built over
`lib/crypto`, `lib/pki`, `lib/digest`, `lib/idna`, `lib/calendar`, `lib/net/addr`,
and `lib/net` with zero C TLS FFI dependencies.

A pure sans-I/O protocol state machine (`TlsEngine`) drives:

- direct-style `NetStream.stream` and TCP client/server connections (`Tls`),
- non-blocking concurrent event-loop connections over `NetLoop` (`TlsLoop`),
- RFC 9001 QUIC `CRYPTO`-frame handshakes and packet/header-protection key
  derivation (`TlsQuic`), and
- deterministic fault-injected testing over `lib/net/sim` (`SimNet`).

`lib/tls` is a Rune-only library (`AGENTS.md`).
