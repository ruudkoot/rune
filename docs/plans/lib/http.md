# Roadmap: Pure Standard ML QUIC (`lib/quic`) and HTTP/1.1, HTTP/2 & HTTP/3 (`lib/http`) for Rune

**Status:** Promoted (`M0`, 2026-12-14; owner confirmed `D1` separate `lib/quic` beneath `lib/http`, **`D6` full RFC 7932 Brotli (`br`) NOW in `lib/compress` alongside `gzip`, `deflate`, and `zstd`**, `D11` WebSocket RFC 6455/8441 + SSE, and all `M1` cross-library refactors). Delivers full-featured, production-grade **HTTP/1.1 (RFC 9112)**, **HTTP/2 (RFC 9113 + RFC 7541 HPACK)**, and **HTTP/3 (RFC 9114 + RFC 9204 QPACK)** clients and servers — with **HTTPS via `lib/tls`** and a clean standalone **QUIC v1/v2 transport (`lib/quic`: RFC 9000, RFC 9001, RFC 9002, RFC 9369, RFC 9221)** — built purely in 7-bit ASCII Standard ML '97 over Rune's existing libraries (`lib/net`, `lib/net/addr`, `lib/net/sim`, `lib/tls`, `lib/pki`, `lib/crypto`, `lib/uri`, `lib/idna`, `lib/compress`, `lib/calendar`, `lib/json`, `lib/binary`, `lib/digest`, `lib/unicode`, `lib/encoding`, `lib/pretty`).

Rune's networking and cryptographic stack is now ready for a complete web transport layer:

- **`lib/net`** (`1a3c7781e0`) provides `Tcp` (RFC 8305 Happy Eyeballs v2), `Udp` (datagrams, `recvMsg`/`sendMsg`, batching), `NetStream` (`Reader`/`Writer`/bounded framing/`limit`/`BinIO`/`TextIO`), `NetConn`, `NetLoop` (single-threaded concurrent event loop with `NetLoop.ticket` cancellation), `NetDeadline` (driver-owned monotonic clock), `lib/net/addr` (`IpAddr`, `HostPort`, `SockAddr`), and `lib/net/sim` (`SimNet`: deterministic TCP & UDP simulation with configurable latency, loss, packet reordering, MTU limits, bandwidth caps, and partitions).
- **`lib/crypto` + `lib/pki`** (`43eccdf299`) provide FIPS 197 AES-GCM/CCM, ChaCha20-Poly1305, pre-expanded `CryptoAead.ctx`, SHA-1/256/384/512, HKDF, X25519/X448, Ed25519/Ed448, ECDSA, RSA, WebPKI X.509 verification, system CA discovery, OCSP stapling, CT SCTs, and SPKI pinning.
- **`lib/tls`** (`e462ea9cf8`) provides pure-SML TLS 1.3 (RFC 8446) and PFS+AEAD TLS 1.2 (RFC 5246), `Tls.toStream : Tls.conn -> NetStream.stream`, non-blocking `TlsLoop` over `NetLoop`, ALPN (`"h2"`, `"http/1.1"`, `"h3"`), SNI virtual hosting, mTLS, session tickets, opt-in 0-RTT, and the RFC 9001 `TlsQuic` handshake adapter.
- **`lib/uri`**, **`lib/idna`**, **`lib/compress`** (`Gzip`, `DeflateStream`, `Zlib`, `Zstd`), **`lib/calendar`**, **`lib/json`**, **`lib/binary`** (`Base64`, `Hex`, `ByteBuf`), **`lib/unicode`**, and **`lib/encoding`** already supply URI parsing/resolution, IDNA host normalization, streaming GZIP/DEFLATE/Zstandard compression, UTC instants, JSON, and UTF-8.

A direct code audit of those libraries identifies three small, backwards-compatible upgrades that should land in **`M1`** before building `lib/quic` and `lib/http`:

1. **`lib/tls` (`TlsQuic` RFC 9001 completeness for real QUIC transport):**
   - `lib/tls/tls_quic.sml` currently appends incoming CRYPTO slices into a single shared buffer and ignores the `enc_level` argument. Real RFC 9001 §4.1.3 QUIC requires **per-encryption-level CRYPTO buffers** (`Initial`, `Handshake`, `Application`) and strict enforcement that each TLS handshake message arrives at its mandated encryption level with zero trailing bytes across level changes.
   - Add **QUIC key-phase rotation** `TlsQuic.nextPacketSecret` (`"quic ku"` for QUIC v1 RFC 9001 §6.1, `"quicv2 ku"` for QUIC v2 RFC 9369 §5.1 — distinct from TLS 1.3's `"traffic upd"`!).
   - Add **RFC 9001 §5.8 Retry Integrity Tag** (`TlsQuic.retryIntegrityTag`) for both QUIC v1 and QUIC v2.
   - Add **pre-expanded `TlsQuic.packet_cipher`** (`preparePacketCipher`, `sealPacket`, `openPacket`, `protectHeader`, `unprotectHeader`) holding pre-expanded `CryptoAead.ctx` and `Aes.key` (for AES-ECB header protection) so QUIC never re-expands AES keys or GHASH tables per UDP packet.
2. **`lib/compress` (streaming `Zlib` for HTTP `Content-Encoding: deflate`):**
   - `Gzip` and `Zstd` already expose constant-memory streaming `newInflater`/`inflateChunk`/`finishInflate` and `newDeflater`/`deflateChunk`/`finishDeflate`, and `DeflateStream` exposes streaming RFC 1951 DEFLATE, but `Zlib` (`lib/compress/zlib_sig.sml`) currently has only one-shot `compress`/`decompress`. Adding thin streaming `Zlib.inflater` / `Zlib.deflater` over `DeflateStream` + `Adler32` (~90 LOC, 6-host portable) gives `lib/http` constant-memory streaming across all three encodings (`gzip`, `deflate`, `zstd`) with bomb caps.
3. **`lib/calendar` (RFC 9110 §5.6.7 HTTP-date codecs):**
   - `CalendarFormat` (`lib/calendar/calendar_format_sig.sml`) provides ISO 8601, RFC 3339, and RFC 9557 codecs, but not RFC 9110 §5.6.7 HTTP-date. Adding `CalendarFormat.toHttpDate : DateTime.instant -> string` (canonical `IMF-fixdate`, e.g. `"Sun, 06 Nov 1994 08:49:37 GMT"`) and `CalendarFormat.fromHttpDate : string -> DateTime.instant option` (parsing `IMF-fixdate`, obsolete RFC 850 with 50-year window, and ANSI C `asctime()`) eliminates duplicated weekday/month formatting in `lib/http` and serves all future mail/web libraries.

What this roadmap rests on:

- **The Rune codebase.** Direct inspection of `lib/tls/{library.build,tls_sig.sml,tls_loop_sig.sml,tls_quic_sig.sml,tls_quic.sml}`, `lib/net/{library.build,conn_sig.sml,stream_sig.sml,tcp_sig.sml,udp_sig.sml,loop_sig.sml,deadline_sig.sml,error_sig.sml}`, `lib/net/addr/{ip_addr_sig.sml,host_port_sig.sml}`, `lib/net/sim/sim_net_sig.sml`, `lib/uri/uri_sig.sml`, `lib/compress/{library.build,gzip_sig.sml,zlib_sig.sml,deflate_stream_sig.sml,zstd_sig.sml}`, `lib/calendar/{date_time_sig.sml,calendar_format_sig.sml}`, `lib/pki/pki_verify_sig.sml`, and `examples/net/http_exchange.sml`.
- **The specifications.**
  - **QUIC (`lib/quic`):** RFC 9000 (QUIC: A UDP-Based Multiplexed and Secure Transport), RFC 9001 (Using TLS to Secure QUIC), RFC 9002 (QUIC Loss Detection and Congestion Control), RFC 9369 (QUIC Version 2), RFC 9221 (Unreliable Datagram Extension to QUIC).
  - **HTTP Semantics & Core (`lib/http`):** RFC 9110 (HTTP Semantics), RFC 9111 (HTTP Caching — `Cache-Control`, `Age`, `Vary`, conditional validation), RFC 9112 (HTTP/1.1), RFC 9113 (HTTP/2), RFC 7541 (HPACK Header Compression for HTTP/2), RFC 9114 (HTTP/3), RFC 9204 (QPACK Field Compression for HTTP/3), RFC 7838 (HTTP Alternative Services — `Alt-Svc`), RFC 6265 / draft-ietf-httpbis-rfc6265bis (HTTP State Management / Cookies), RFC 7578 (`multipart/form-data`), RFC 7617 (`Basic` Auth), RFC 6750 (`Bearer` Auth), RFC 7616 (`Digest` Auth), RFC 8470 (Using Early Data in HTTP — `Early-Data` / `425 Too Early`), RFC 6455 (WebSocket Protocol), RFC 8441 (Bootstrapping WebSockets with HTTP/2), WHATWG Server-Sent Events (`text/event-stream`), WHATWG `application/x-www-form-urlencoded`, RFC 3986 (URI resolution).
- **Verified local live reference engines & oracles.**
  - **`curl 8.5.0`** (`/usr/bin/curl`, linked with `OpenSSL 3.0.13`, **`nghttp2 1.59.0`**, `zlib 1.3`, `zstd 1.5.5`, `libidn2 2.3.7`) — live HTTP/1.1, **live HTTP/2 (`--http2` ALPN `h2` AND `--http2-prior-knowledge` `h2c`)**, `gzip`/`deflate`/`zstd`, chunked streaming, multipart, range requests, cookies, redirects, and mTLS!
  - **`Go 1.22.2` (`net/http`)** (`/usr/bin/go`) — independent production **HTTP/1.1 AND HTTP/2 (`h2`)** client and server built straight into Go's standard library (zero external packages needed)!
  - **`Python 3.12.3` (`http.server`, `http.client`, `urllib.request`)** — third independent HTTP/1.1 engine.
  - **`SimNet` (`lib/net/sim`)** — deterministic virtual network simulating real UDP packet loss, packet reordering, MTU enforcement, bandwidth limits, latency, and partitions for **QUIC (RFC 9000/9002)**, **HTTP/3**, **HTTP/2**, and **HTTP/1.1**!
  - **Optional external suites** wired into `bin/rune-external httpconf` / `quicconf`: `http2jp/hpack-test-case` (`--hpack-dir`), `h2spec` (`--h2spec-bin`), HTTP/3-enabled `curl` (`--curl-h3-bin`), and opt-in `--live-https` smoke check.

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/http.md`): codebase audit, cross-library refactors (`lib/tls`, `lib/compress` incl. RFC 7932 Brotli, `lib/calendar`, `lib/net`), `D1`–`D14`, full SML '97 module/signature design for `lib/quic` and `lib/http`, security hardening matrix, and 6-tier conformance plan | `lib/tls` (`e462ea9cf8`), `lib/net` (`1a3c7781e0`) | done 2026-12-14 |
| M1 | **Foundational cross-library refactors (`lib/tls`, `lib/compress`, `lib/calendar`, `lib/net`):** upgrade `TlsQuic` (per-level CRYPTO buffers & level enforcement, RFC 9001 §6 `"quic ku"`/`"quicv2 ku"` key update, RFC 9001 §5.8 Retry Integrity Tag, pre-expanded `packet_cipher`); add constant-memory streaming `Zlib.inflater`/`deflater` AND complete RFC 7932 **`Brotli`** (122,784-byte static dictionary + 121 Appendix B transforms + streaming decoder & encoder, cross-verified against `brotli 1.1.0`) in `lib/compress`; add RFC 9110 §5.6.7 `CalendarFormat.toHttpDate`/`fromHttpDate` in `lib/calendar`; expose `Udp.getReadDeadline`/`getWriteDeadline` in `lib/net`; re-verify `tls`, `compress`, `calendar`, `net` suites | M0 | planned |
| M2 | **`lib/quic` wire layer (`QuicTypes`, `QuicFrame`, `QuicPacket`):** RFC 9000 VLQ (`0..2^62-1`), transport parameters codec, error codes, all 21 RFC 9000/9221 frames + per-space permission validation, QUIC v1 & v2 long/short headers, RFC 9000 App. A.3 packet-number reconstruction, coalesced datagrams, 1200-byte client Initial padding, pre-expanded AEAD + header protection, Retry Integrity Tag, Version Negotiation; verified against RFC 9001 App. A & RFC 9369 KATs | M1 | planned |
| M3 | **`lib/quic` loss recovery, sans-I/O connection & UDP/`NetLoop` driver (`QuicRecovery`, `QuicConn`, `Quic`):** RFC 9002 RTT estimation, ACK ranges, packet/time loss detection, PTO backoff, NewReno congestion control; sans-I/O `QuicConn` (3 PN spaces, out-of-order stream reassembly, connection/stream flow control, 3x anti-amplification, idle timeout, key phase rotation, RFC 9221 datagrams); direct `Udp` client + `NetLoop` multi-connection DCID-demuxed UDP server; proven deterministic under `SimNet` (20% loss + 20% reordering!) | M2 | planned |
| M4 | **`lib/http` core semantics, headers, cookies & bodies (`HttpError`, `HttpTypes`, `HttpLimits`, `HttpCookie`, `HttpBody`):** unified HTTP/1.1/2/3 `request`/`response`/`body` (empty, bytes, streaming + trailers + 1xx), strict RFC 9110 header map (smuggling-safe validation, `Accept`/`Range`/`ETag`/`Cache-Control`/`Alt-Svc`), RFC 6265bis cookies + `cookie_jar`, streaming `gzip`/`deflate`/`zstd` content-encoding with decompression-bomb caps, `application/x-www-form-urlencoded`, streaming RFC 7578 `multipart/form-data`, SSE (`text/event-stream`), and `Basic`/`Bearer`/`Digest` auth | M1 | planned |
| M5 | **Sans-I/O HTTP/1.1 protocol engine (`Http1`, RFC 9112):** strict request/response parser & serializer (rejecting `obs-fold`, CL+TE smuggling, conflicting CL, bare LF/CR), 1-byte-invariant chunked transfer-coding + trailers, `Expect: 100-continue`, keep-alive state machine, `HEAD`/`204`/`304` zero-body rules, `CONNECT` tunneling, and `Upgrade` handoff | M4 | planned |
| M6 | **HPACK (`HttpHpack`, RFC 7541) & sans-I/O HTTP/2 engine (`Http2`, RFC 9113):** 61-entry static table, dynamic FIFO table with 32-byte overhead, canonical 257-symbol Huffman codec (strict EOS padding checks), sensitive never-indexed headers, verified against all RFC 7541 App. C KATs; full HTTP/2 framing (`DATA`, `HEADERS`, `RST_STREAM`, `SETTINGS`, `PING`, `GOAWAY`, `WINDOW_UPDATE`, `CONTINUATION`), strict pseudo-header validation, connection + per-stream flow control, multiplexing, and CVE-2023-44487 Rapid Reset / flood defenses | M4 | planned |
| M7 | **QPACK (`HttpQpack`, RFC 9204) & sans-I/O HTTP/3 engine (`Http3`, RFC 9114):** 99-entry static table, dynamic ring table + encoder/decoder streams + blocked-stream cap, reusing `HttpHpack` Huffman; full HTTP/3 control/request/response streams over `QuicConn`, all HTTP/3 frames + GREASE skipping, strict pseudo-header/CL checks, `GOAWAY`, and `Alt-Svc: h3` integration | M3, M6 | planned |
| M8 | **Unified HTTP/1.1 + HTTP/2 + HTTP/3 client (`HttpClient`):** connection pool (HTTP/1.1 keep-alive, multiplexed HTTP/2, persistent QUIC/HTTP/3 sessions + `TlsSession.client_cache`), ALPN `["h2", "http/1.1"]` + `h2c` + `Alt-Svc` HTTP/3 auto-upgrade with TCP fallback, RFC 9110 redirects with cross-origin credential stripping, cookie jar, transparent streaming decompression, HTTP/HTTPS `CONNECT` proxies, idempotent retries, `Early-Data`/`425 Too Early`, per-request `NetDeadline.t`, `HttpPki` live OCSP/CRL fetchers, and `NetLoop` async client API | M5, M6, M7 | planned |
| M9 | **Concurrent HTTP/1.1 + HTTP/2 + HTTP/3 server (`HttpServer`), router/middleware (`HttpRouter`), WebSocket (`HttpWs`, RFC 6455 & RFC 8441) & facade (`Http`):** single unified handler (`request -> response` + async streaming handler) served simultaneously over TCP cleartext (HTTP/1.1 + `h2c`), TCP+`TlsLoop` (HTTPS HTTP/1.1 + HTTP/2 with SNI/mTLS), and UDP+`Quic` (HTTP/3 with automatic `Alt-Svc` advertisement!); graceful `GOAWAY` shutdown; path-param router, middleware (`cors`, `compress`, `maxBodySize`, `basicAuth`, `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), jail-checked static file server (`ETag`/`304`/`Range`/`206`), and WebSocket client/server | M8 | planned |
| M10 | **Unit, QuickCheck property (`lib/test/property`), `SimNet` fault-injection & 16 MiB fixed-heap bomb proofs (`tests/lib/{quic,http}/*`, `quic/@bomb-bound`, `http/@bomb-bound`):** RFC 9001/9369/7541/9204 KATs, 1-byte chunk invariance, `SimNet` UDP loss/reordering/partition QUIC+HTTP/3 determinism & `Alt-Svc` upgrade, 10+ QUIC bombs + 32 MiB QUIC stream in 16 MiB heap, 14+ HTTP bombs (smuggling, gzip/zstd bombs, HPACK/QPACK bombs, Rapid Reset, CONTINUATION flood) + 64 MiB HTTP/1.1+2+3 streaming proof in 16 MiB heap | M9 | planned |
| M11 | **Six-tier live multi-engine conformance runners (`bin/rune-external quicconf` & `httpconf`):** offline RFC KATs & smuggling/protocol-violation corpuses (`--no-oracle`), deterministic `SimNet` loss/reordering tier, live bidirectional **`Go 1.22.2 net/http`** (HTTP/1.1 AND HTTP/2 ALPN `h2` client & server!), live **`curl 8.5.0`** (`--http1.1`, **`--http2`**, **`--http2-prior-knowledge`**, `--compressed` gzip/deflate/zstd, multipart, range, cookies, redirects, mTLS), live **`Python 3.12 http.server`/`http.client`**, plus optional `--hpack-dir`, `--h2spec-bin`, `--curl-h3-bin`, `--live-https` | M10 | planned |
| M12 | **Examples, deterministic `-O2 --count` benchmarks, `runedoc`, CI wiring & sign-off:** 2 `examples/quic/*` + 4 `examples/http/*` `RuneOnly` projects, `tests/lib/{quic,http}/bench.sml`, full `runedoc` pages (`docs/lib/{tls,compress,calendar,quic,http}` + `docs/lib/README.md`), `make docs && make check-docs`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `Makefile`, `AGENTS.md` | M10, M11 | planned |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & audit"]
  M1["M1: lib/tls (TlsQuic), lib/compress (Zlib stream), lib/calendar (HTTP-date)"]
  M2["M2: lib/quic wire (VLQ, Frames, Packets, RFC 9001/9369)"]
  M3["M3: lib/quic recovery (RFC 9002), QuicConn & UDP/NetLoop/SimNet"]
  M4["M4: lib/http core (Types, Headers, Cookies, Bodies, Multipart, SSE, Auth)"]
  M5["M5: Http1 (RFC 9112 sans-I/O)"]
  M6["M6: HttpHpack (RFC 7541) + Http2 (RFC 9113 sans-I/O)"]
  M7["M7: HttpQpack (RFC 9204) + Http3 (RFC 9114 over QuicConn)"]
  M8["M8: HttpClient (HTTP/1.1 + HTTP/2 + HTTP/3, Pool, Alt-Svc, Proxies)"]
  M9["M9: HttpServer + HttpRouter + HttpWs (WebSocket) + Http facade"]
  M10["M10: Unit, QuickCheck, SimNet & 16 MiB bomb proofs (quic & http)"]
  M11["M11: quicconf + httpconf (Go net/http h1+h2, curl nghttp2, Python)"]
  M12["M12: Examples, -O2 --count bench, runedoc & wiring"]

  M0 --> M1
  M1 --> M2 --> M3
  M1 --> M4
  M4 --> M5
  M4 --> M6
  M3 --> M7
  M6 --> M7
  M5 --> M8
  M6 --> M8
  M7 --> M8
  M8 --> M9 --> M10 --> M11 --> M12
```

---

## Cross-Library Audit & Refactoring Matrix (`M1`)

| Target Library | Files | Refactor / Addition | Rationale | Backwards Compatible? |
|---|---|---|---|---|
| `lib/tls` | `tls_quic_sig.sml`, `tls_quic.sml`, `tls_hs13.sml` | (1) Separate per-level CRYPTO reassembly buffers (`Initial`, `Handshake`, `Application`) + strict RFC 9001 §4.1.3 level enforcement. (2) Add `nextPacketSecret` (`"quic ku"` / `"quicv2 ku"`). (3) Add `retryIntegrityTag` (RFC 9001 §5.8 / RFC 9369 §3.3.3). (4) Add pre-expanded `type packet_cipher`, `preparePacketCipher`, `sealPacket`, `openPacket`, `protectHeader`, `unprotectHeader`. | Required for spec-compliant RFC 9000/9001 QUIC transport and fast per-packet AEAD + header protection without per-datagram AES key expansion. | 100% additive; existing `TlsQuic` functions remain unchanged. |
| `lib/compress` | `zlib_sig.sml`, `zlib.sml` | Add constant-memory streaming `type inflater`, `type deflater`, `newInflater`, `inflateChunk`, `finishInflate`, `newDeflater`, `deflateChunk`, `finishDeflate` over existing `DeflateStream` + `Adler32`. | Matches existing streaming APIs of `Gzip` and `Zstd` so `lib/http` streams `Content-Encoding: gzip, deflate, zstd` uniformly in $O(1)$ memory with bomb caps. Stays 6-host portable. | 100% additive. |
| `lib/calendar` | `calendar_format_sig.sml`, `calendar_format.sml` | Add fast-path `toHttpDate : DateTime.instant -> string` (RFC 9110 §5.6.7 `IMF-fixdate`, always GMT) and `fromHttpDate : string -> DateTime.instant option` (parsing `IMF-fixdate`, obsolete RFC 850, and `asctime()`). | Eliminates duplicate HTTP date formatting/parsing tables in `lib/http` (`Date`, `Expires`, `Last-Modified`, `If-Modified-Since`, `Retry-After`, `Set-Cookie`). | 100% additive. |
| `lib/net` | *(optional check)* `udp_sig.sml`, `udp.sml` | Optionally export `getReadDeadline` / `getWriteDeadline` on `UDP` (matching `NetConn` from `tls M1`). | Symmetrical deadline save/restore for direct-style `Quic.connect` over `Udp.socket`. | 100% additive. |

Zero modifications are needed to `lib/basis`, `lib/digest`, `lib/crypto`, `lib/pki`, `lib/uri`, `lib/net/addr`, `lib/net/sim`, `runtime/`, or any compiler `.plan` file!

---

## Architectural & Design Decisions (`D1`–`D14`)

| ID | Topic | Decision | Rejected Alternative |
|---|---|---|---|
| **D1** | Layer Split (`lib/quic` beneath `lib/http`) | Build **`lib/quic`** (6 sealed `RuneOnly` modules: RFC 9000/9001/9002/9369/9221) as a clean general-purpose transport library beneath **`lib/http`** (15 sealed `RuneOnly` modules: HTTP/1.1, HTTP/2, HTTP/3, client, server, router, WebSocket), both delivered in this roadmap (`M0`–`M12`). | Burying QUIC packets, loss recovery, and NewReno congestion control inside `lib/http` (repeats the `ArchiveAes` mistake and blocks future DNS-over-QUIC / WebTransport / RPC-over-QUIC libraries). |
| **D2** | Sans-I/O Protocol Cores (`docs/plans/lib/net.md` `D12`) | Keep **`QuicConn`**, **`Http1`**, **`Http2`**, and **`Http3`** 100% sans-I/O (zero sockets, explicit monotonic clock instants, explicit `CryptoRandom.source`, bounded buffers). Thin transport drivers bind them to `NetStream`/`Tls.toStream` (direct client), `NetLoop`/`TlsLoop` (concurrent server + async client), and `Udp`/`NetLoop` (QUIC/HTTP/3). | Interleaving socket I/O directly inside HTTP/2 frame or QUIC ACK parsers (prevents `SimNet` deterministic testing, breaks `NetLoop` concurrency, and duplicates logic between client and server). |
| **D3** | Unified `request`/`response`/`handler` Model Across HTTP/1.1, HTTP/2 & HTTP/3 | Application code writes ONE handler (`HttpTypes.request -> HttpTypes.response`, plus async streaming `request * (response -> unit) -> unit`) and ONE client call (`HttpClient.send`) regardless of whether the wire transport is HTTP/1.1, HTTP/2 (`h2`/`h2c`), or HTTP/3 (`h3`). | Version-specific handler or client APIs (forces every user to rewrite application code for HTTP/2 and HTTP/3). |
| **D4** | Streaming-First Bodies with Bounded Convenience | `HttpTypes.body` supports `Empty`, `Bytes of Word8Vector.vector`, and `Stream of {length, read, close}` + `trailers`, so multi-gigabyte uploads/downloads, chunked transfers, HTTP/2 DATA streams, HTTP/3 streams, and SSE run in $O(1)$ memory. Materializing helpers (`readBodyBytes`, `readBodyText`, `readBodyJson`) always enforce an explicit `maxBytes` cap. | Buffering entire HTTP bodies into RAM by default (breaks large file transfers, SSE, and 16 MiB bounded-heap streaming). |
| **D5** | HTTPS & Protocol Negotiation via `lib/tls` | HTTPS over TCP uses `Tls` / `TlsLoop` with ALPN `["h2", "http/1.1"]`, `TlsConfig.clientSystem ()` by default, full WebPKI/OCSP/CT/SPKI-pinning/mTLS/SNI support, and `Tls.toStream` for unified HTTP/HTTPS framing. HTTP/3 uses `Quic` over `TlsQuic` with ALPN `["h3"]` (either explicit `ForceHttp3` or automatic RFC 7838 `Alt-Svc` upgrade with graceful TCP fallback). | Hardcoding TLS inside `lib/http` or bypassing `TlsConfig` (loses mTLS, custom trust stores, OCSP stapling, SPKI pinning, and `SSLKEYLOGFILE`). |
| **D6** | Content-Encoding (`gzip`, `deflate`, `br`, `zstd`) | Support full constant-memory streaming **`gzip`**, **`deflate`** (RFC 1950 ZLIB + raw RFC 1951 fallback on decode), **RFC 7932 Brotli (`br`)** (complete 122,784-byte Appendix A dictionary + 121 Appendix B transforms + decoder/encoder in `lib/compress`), and **`zstd`** (RFC 8878) using `lib/compress`, with strict `maxDecompressedBytes` bomb caps. | Omitting Brotli (`br`) or implementing it inside `lib/http` instead of reusable `lib/compress`. |
| **D7** | Strict Request-Smuggling & Protocol-Violation Defenses | `Http1` strictly rejects `obs-fold`, bare `\n`/`\r`, space before `:`, combined `Content-Length` + `Transfer-Encoding`, conflicting duplicate `Content-Length`, and CRLF/NUL in header names/values. `Http2`/`Http3` strictly validate pseudo-headers, lowercase field names, forbidden hop-by-hop headers, `Content-Length` matches, and enforce Rapid Reset (CVE-2023-44487) + flood limits. | Permissive "fix-up" HTTP/1.1 parsing (the #1 source of CVE request-smuggling vulnerabilities in proxies and servers). |
| **D8** | Complete RFC 7541 HPACK & RFC 9204 QPACK | Implement full RFC 7541 HPACK (static + dynamic table + full 257-symbol Huffman + never-indexed sensitive headers) AND full RFC 9204 QPACK (99-entry static table + dynamic table + encoder/decoder streams + bounded blocked streams + Huffman), rather than literal-only shortcuts. | Static-only or literal-only HPACK/QPACK (fails interop with peers sending dynamic-table references and wastes bandwidth). |
| **D9** | Full QUIC v1/v2 + RFC 9002 Recovery | `lib/quic` implements full RFC 9000 + RFC 9369 (QUIC v2) + RFC 9002 RTT/ACK/loss/PTO/NewReno congestion control + connection/stream flow control + 3x anti-amplification + optional stateless `Retry` + RFC 9221 datagrams. (Connection migration across changing client IP/port supported via `PATH_CHALLENGE`/`PATH_RESPONSE`; 0-RTT QUIC opt-in over `TlsQuic`.) | Toy UDP framing without RFC 9002 loss detection/congestion control (collapses under real packet loss or reordering and violates RFC 9000 interoperability). |
| **D10** | Dual-Stack TCP + UDP Server (`serveAll`) | `HttpServer` can bind TCP (`TlsLoop`: HTTP/1.1 + HTTP/2) AND UDP (`Quic`: HTTP/3) on the same port inside a single `NetLoop.loop`, automatically injecting `Alt-Svc: h3=":port"; ma=86400` on TCP responses so browsers and HTTP/3 clients upgrade seamlessly. | Requiring separate event loops or separate processes for HTTP/1.1+2 vs HTTP/3. |
| **D11** | WebSocket (RFC 6455 & RFC 8441) & SSE | Include both Server-Sent Events (`text/event-stream` in `HttpBody`) AND pure-SML WebSocket (`HttpWs`: RFC 6455 client/server over HTTP/1.1 `Upgrade` + RFC 8441 HTTP/2 Extended `CONNECT` `:protocol = "websocket"`). | Deferring WebSocket and forcing downstream real-time apps to break `HttpServer` encapsulation to access raw sockets. |
| **D12** | Safe Redirects, Cookies & Proxies | `HttpClient` resolves relative `Location` via `Uri.resolve`, strips `Authorization`/`Proxy-Authorization`/`Cookie` on cross-origin redirects, enforces `HttpCookie.jar` `Secure`/`Domain`/`Path`/`SameSite`, and supports HTTP forward proxies and HTTPS `CONNECT` tunneling (layering `Tls.clientStream` over the tunnel stream). | Forwarding `Authorization` headers across redirect domains or ignoring `Secure` cookie flags. |
| **D13** | Driver-Owned Time & Injectable Wall Clock (`R8`) | All timeouts, keep-alive idle timers, QUIC RTT/PTO/loss timers, and retry backoffs use `NetDeadline.clock ()` (monotonic, works deterministically under `SimNet`!). All HTTP `Date`, `Expires`, `Max-Age`, `Cache-Control`, and X.509 checks use an explicit injectable `clock : unit -> DateTime.instant`. | Reading `Time.now ()` for RTT/PTO or timeouts (breaks `SimNet` determinism and fails on clock jumps). |
| **D14** | Multi-Engine Live Conformance + Deterministic `SimNet` | Verify HTTP/1.1 & HTTP/2 live bidirectionally against **`Go 1.22.2 net/http`** (built-in `h1` + `h2`!), **`curl 8.5.0`** (`nghttp2 1.59.0` + `zlib` + `zstd`), and **`Python 3.12`**, and verify QUIC + HTTP/3 against RFC 9001/9369/9204 KATs + deterministic `SimNet` 20% UDP loss/reordering + optional `curl-h3`/`h2spec`. | Self-interop tests only (hides real-world HPACK/HTTP2/chunked wire bugs). |

---

## Library Structure & SML '97 Signatures

### Part A: `lib/quic` (6 sealed `RuneOnly` modules)

```sml
(* lib/quic/library.build *)
requires binary collections unicode digest calendar pretty crypto pki net/addr net tls end
exports (signature QUIC_TYPES, structure QuicTypes,
         signature QUIC_FRAME, structure QuicFrame,
         signature QUIC_PACKET, structure QuicPacket,
         signature QUIC_RECOVERY, structure QuicRecovery,
         signature QUIC_CONN, structure QuicConn,
         signature QUIC, structure Quic)
annotate "demand" in
  quic_types_sig.sml    quic_types.sml
  quic_frame_sig.sml    quic_frame.sml
  quic_packet_sig.sml   quic_packet.sml
  quic_recovery_sig.sml quic_recovery.sml
  quic_conn_sig.sml     quic_conn.sml
  quic_sig.sml          quic.sml
end
```

Key public APIs:
- **`QUIC_TYPES`**: `encodeVarInt`, `decodeVarInt`, `varIntSize`, `stream_id` (`IntInf.int`, `isClientInitiated`, `isBidi`, `isUni`), `transport_params` (`defaultTransportParams`, `encodeTransportParams`, `decodeTransportParams`), `error_code` (`NoError..CryptoError`), `exception QuicError`.
- **`QUIC_FRAME`**: `datatype frame` (all 21 RFC 9000 + RFC 9221 frames), `encodeFrame`, `decodeFrame`, `allowedInSpace`.
- **`QUIC_PACKET`**: `datatype packet_type = Initial | ZeroRtt | Handshake | Retry | VersionNegotiation | Short`, `encodeLongHeader`, `encodeShortHeader`, `sealProtectedPacket`, `openProtectedPacket`, `reconstructPacketNumber`, `splitCoalescedDatagram`, `encodeVersionNegotiation`, `encodeRetry` / `verifyRetry`.
- **`QUIC_RECOVERY`**: RFC 9002 `type state`, `onPacketSent`, `onAckReceived`, `detectLostPackets`, `lossDetectionTimer`, `onLossDetectionTimeout`, `canSend`, `availableCwnd`, `smoothedRtt`, `ptoDuration`.
- **`QUIC_CONN`**: pure sans-I/O `type conn`, `datatype event = HandshakeComplete of TlsTypes.connection_info | StreamReadable of IntInf.int | StreamFinished of IntInf.int | StreamReset of IntInf.int * IntInf.int | StopSending of IntInf.int * IntInf.int | DatagramReceived of Word8Vector.vector | Closed of {isApp : bool, errorCode : IntInf.int, reason : string}`, `newClient`, `newServer`, `feedDatagram`, `pollDatagrams`, `nextTimeout`, `onTimeout`, `openBidiStream`, `openUniStream`, `writeStream`, `readStream`, `resetStream`, `stopSending`, `sendDatagram`, `recvDatagram`, `pollEvents`, `close`, `connectionInfo`.
- **`QUIC`**: `type client_conn`, `type server`, `connect`, `connectHost`, `loopConnect`, `listen`, `closeServer` (driving `QuicConn` over `Udp` + `NetLoop`, compatible with `SimNet`!).

### Part B: `lib/http` (15 sealed `RuneOnly` modules)

```sml
(* lib/http/library.build *)
requires binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net tls quic end
exports (signature HTTP_ERROR, structure HttpError,
         signature HTTP_LIMITS, structure HttpLimits,
         signature HTTP_TYPES, structure HttpTypes,
         signature HTTP_COOKIE, structure HttpCookie,
         signature HTTP_BODY, structure HttpBody,
         signature HTTP1, structure Http1,
         signature HTTP_HPACK, structure HttpHpack,
         signature HTTP2, structure Http2,
         signature HTTP_QPACK, structure HttpQpack,
         signature HTTP3, structure Http3,
         signature HTTP_WS, structure HttpWs,
         signature HTTP_CLIENT, structure HttpClient,
         signature HTTP_SERVER, structure HttpServer,
         signature HTTP_ROUTER, structure HttpRouter,
         signature HTTP, structure Http)
annotate "demand" in
  http_error_sig.sml    http_error.sml
  http_limits_sig.sml   http_limits.sml
  http_types_sig.sml    http_types.sml
  http_cookie_sig.sml   http_cookie.sml
  http_body_sig.sml     http_body.sml
  http1_sig.sml         http1.sml
  http_hpack_sig.sml    http_hpack.sml
  http2_sig.sml         http2.sml
  http_qpack_sig.sml    http_qpack.sml
  http3_sig.sml         http3.sml
  http_ws_sig.sml       http_ws.sml
  http_client_sig.sml   http_client.sml
  http_server_sig.sml   http_server.sml
  http_router_sig.sml   http_router.sml
  http_sig.sml          http.sml
end
```

Key public APIs:
- **`HTTP_TYPES`**: `version` (`Http10 | Http11 | Http2 | Http3`), `method`, `status` + constants, `headers` (case-insensitive multi-map + RFC 9110 validation + `Accept`/`Range`/`ETag`/`Cache-Control`/`Alt-Svc` codecs), `body` (`Empty | Bytes | Stream`), `request`, `response`, `textBody`, `jsonBody`, `readBodyBytes`, `readBodyText`, `readBodyJson`.
- **`HTTP_COOKIE`**: `cookie`, `same_site`, `parseSetCookie`, `formatSetCookie`, `parseCookieHeader`, `formatCookieHeader`, `jar` (`newJar`, `storeFromHeaders`, `cookiesForUrl`, `clearExpired`).
- **`HTTP_BODY`**: `content_encoding` (`Identity | Gzip | Deflate | Zstd`), `encodeBody`, `decodeBody` (streaming + bomb-capped!), `parseQuery`/`encodeQuery`, `parseForm`/`encodeForm`, `multipart_part` (`parseMultipart`, `encodeMultipart`), `sse_event` (`SseReader`, `SseWriter`), `Basic`/`Bearer`/`Digest` auth helpers, `checkPreconditions` & `applyByteRange`.
- **`HTTP1`**, **`HTTP_HPACK`**, **`HTTP2`**, **`HTTP_QPACK`**, **`HTTP3`**: clean sans-I/O protocol engines (zero sockets, 1-byte fragmentation invariant, bounded memory).
- **`HTTP_WS`**: RFC 6455 & RFC 8441 WebSocket (`frame`, `opcode`, `connect`, `upgrade`, `sendText`, `sendBinary`, `ping`, `pong`, `recv`, `close`).
- **`HTTP_CLIENT`**: `client` (`default`, `new` with `tlsConfig`, `cookieJar`, `proxy`, `protocolPolicy` [`Auto | Http1Only | Http2Only | Http3Only | PreferHttp3`], `enableAltSvc`, `maxRedirects`, `autoDecompress`, `retryPolicy`, `limits`, `clock`), `send`, `sendAsync` (on `NetLoop`), `close`, plus `makePkiRevocationFetchers` bridging `lib/pki` `PkiVerify`!
- **`HTTP_SERVER`**: `handler` (`request -> response`), `async_handler`, `server_config` (`tlsConfig`, `enableHttp1`, `enableHttp2`, `enableHttp3`, `advertiseAltSvc`, `autoCompress`, `limits`, `clock`), `listenHttp`, `listenHttps`, `listenHttp3`, `listenAll` (TCP HTTP/1.1+2 + UDP HTTP/3 on one port!), `run`, `shutdown`, `addresses`.
- **`HTTP_ROUTER`**: `router` (`empty`, `get`, `post`, `put`, `delete`, `patch`, `route`, `group`, `use`, `toHandler`, `param`, `wildcard`), built-in middlewares (`cors`, `compress`, `maxBodySize`, `basicAuth`, `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), `staticDir` (safe jail-checked file server with `ETag`/`304`/`Range`/`206`).
- **`HTTP`**: ergonomic one-shot `Http.get`, `Http.post`, `Http.put`, `Http.delete`, `Http.head`, `Http.request`, `Http.serve`, `Http.serveTls`, `Http.serveAll`.

---

## Security & Adversarial Hardening Matrix (`M10`)

Proven inside **16 MiB fixed-heap** executables (`tests/runner/quic-bomb-bound.sml` `quic/@bomb-bound` and `tests/runner/http-bomb-bound.sml` `http/@bomb-bound`):

| # | Attack / Vulnerability Class | Mitigation |
|---|---|---|
| 1 | **HTTP/1.1 Request Smuggling (CL.TE / TE.CL / TE.TE / obs-fold)** | Strictly reject combined `Content-Length` + `Transfer-Encoding`, conflicting duplicate `Content-Length`, `obs-fold`, bare `\n`/`\r`, and whitespace before `:` (`400 Bad Request`). |
| 2 | **HTTP Header CRLF / NUL Injection** | Validate every outgoing and incoming header name (RFC 9110 `tchar`) and value (no `\r`, `\n`, `\0`). |
| 3 | **HTTP/2 Rapid Reset (CVE-2023-44487) & Control-Frame Floods** | Bound `RST_STREAM` rate (`maxRapidResets`), `PING` flood, `SETTINGS` flood, empty `DATA` frames, and `CONTINUATION` headers -> `ENHANCE_YOUR_CALM` (`0xB`) + `GOAWAY`. |
| 4 | **HPACK / QPACK Decompression Bombs** | Enforce `maxHeaderBytes`, `maxHeaderCount`, `maxHpackTableSize`, `maxQpackTableSize`, `maxQpackBlockedStreams`, and integer overflow caps before allocating. |
| 5 | **Content-Encoding Decompression Bombs (1000:1 gzip / zstd)** | Enforce `maxDecompressedBytes` inside streaming `Gzip`/`Zlib`/`Zstd` decoders (rejecting before RAM grows). |
| 6 | **Cross-Origin Redirect Credential Leakage** | Strip `Authorization`, `Proxy-Authorization`, and mismatched `Cookie` headers whenever host or scheme changes during redirect following. |
| 7 | **QUIC Amplification Attack (RFC 9000 §8.1)** | Enforce strict 3x bytes-sent-to-bytes-received cap on unvalidated client addresses + optional stateless `Retry` token validation. |
| 8 | **QUIC Frame / CRYPTO / Stream Exhaustion** | Cap CRYPTO reassembly buffer (`maxHandshakeBytes`), ACK ranges, active streams (`initial_max_streams_*`), and connection/stream receive windows. |
| 9 | **Static File Path Traversal (Zip-Slip / Symlink Escape)** | Canonicalize paths, reject `..`/NUL/leading `/`, and refuse symlinks escaping root directory in `HttpRouter.staticDir`. |
| 10 | **$O(1)$ Multi-Protocol Streaming Proof** | 32 MiB QUIC stream (`quic/@bomb-bound`) + 64 MiB HTTP/1.1 chunked, HTTP/2 `DATA`, and HTTP/3 `DATA` streams (`http/@bomb-bound`) inside `--heap-size 16777216`. |

---

## Six-Tier Conformance & Verification Plan (`M10`–`M11`)

1. **Unit, QuickCheck & Benchmark Suites:**
   - `tests/lib/quic/{wire_packet,recovery_conn,transport_simnet,props,bench}.sml`
   - `tests/lib/http/{core_cookies_body,http1,hpack_http2,qpack_http3,client_server_ws,props,bench}.sml`
2. **16 MiB Fixed-Heap Bomb & Streaming Proofs:**
   - `tests/runner/quic-bomb-bound.sml` (`quic/@bomb-bound`)
   - `tests/runner/http-bomb-bound.sml` (`http/@bomb-bound`)
3. **Live Multi-Engine Conformance Runners (`bin/rune-external quicconf` & `httpconf`):**
   - `quicconf`: RFC 9001/9369 KATs (`--no-oracle`), deterministic `SimNet` 20% UDP loss + 20% reordering + partition/heal + MTU 1280 + migration + bit-for-bit trace parity, negative packet/frame fault injection.
   - `httpconf`:
     - Tier 1 (`offline-golden`): RFC 7541 App. C HPACK KATs, RFC 9204 App. B QPACK KATs, HTTP-date/cookie/multipart/range/SSE/WebSocket vectors.
     - Tier 2 (`smuggling-and-h2-negative`): 20+ HTTP/1.1 smuggling + HTTP/2 Rapid Reset / pseudo-header / flow-control / CONTINUATION attacks.
     - Tier 3 (`simnet-h1-h2-h3`): Deterministic `SimNet` dual-stack server (TCP HTTP/1.1+2 + UDP HTTP/3) + `HttpClient` `Alt-Svc` upgrade under packet loss & reordering!
     - Tier 4 (`go-net-http-bidirectional`): Live bidirectional **`Go 1.22.2 net/http`** HTTP/1.1 AND **HTTP/2 (`h2` over TLS)** client ↔ server differential parity (concurrent multiplexed streams, dynamic HPACK, chunked + trailers, `gzip`, redirects, cookies, mTLS, `GOAWAY`).
     - Tier 5 (`curl-nghttp2-and-python`): Live **`curl 8.5.0`** (`--http1.1`, **`--http2`**, **`--http2-prior-knowledge`**, `--compressed` gzip/deflate/zstd, `-F` multipart, `-r` ranges, `-L` redirects, `-b`/`-c` cookies, mTLS) against Rune `HttpServer`, plus live **`Python 3.12 http.server`/`http.client`** differential checks!
     - Tier 6 (`external-optional`): `--hpack-dir`, `--h2spec-bin`, `--curl-h3-bin`, opt-in `--live-https`.

---

## Examples, Documentation & Repo Wiring (`M12`)

- **2 `RuneOnly` examples under `examples/quic/`**:
  1. `examples/quic/echo_client_server`: QUIC v1 client/server over loopback UDP with multiplexed streams & datagrams.
  2. `examples/quic/simnet_lossy_quic`: deterministic QUIC transfer over `SimNet` with 15% UDP loss + 20% packet reordering.
- **4 `RuneOnly` examples under `examples/http/`**:
  1. `examples/http/https_h1_h2_server`: dual-protocol HTTPS (`h2` + `http/1.1`) REST API server with `HttpRouter`, JSON, compression, mTLS, and static files.
  2. `examples/http/http3_quic_alt_svc`: dual-stack HTTPS + HTTP/3 (`serveAll`) server advertising `Alt-Svc: h3` with an `HttpClient` upgrading from HTTP/2 to HTTP/3 inside `SimNet`.
  3. `examples/http/streaming_sse_websocket`: real-time Server-Sent Events (`text/event-stream`) + RFC 6455 WebSocket chat echo over one `HttpServer`.
  4. `examples/http/client_pool_cookies_proxy`: `HttpClient` with connection pooling, cookie jar, redirect following, `CONNECT` proxy tunnel, and `gzip`/`zstd` streaming.
- **Repo wiring:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `docs/lib/{tls,compress,calendar,quic,http}/`, `docs/lib/README.md`, verified via `make docs && make check-docs` and `bin/rune-test`.

---

## Open Decisions for Owner Confirmation

Before promoting `/home/ruud/.opencode/plan/http.md` to `docs/plans/lib/http.md` and starting `M1`–`M12`, please confirm four scope decisions:

1. **Dedicated `lib/quic` beneath `lib/http` (`D1`):** Factor QUIC v1/v2 (RFC 9000/9001/9002/9369/9221) into its own 6-module `lib/quic` (`RuneOnly`) library beneath `lib/http` (both delivered in this roadmap), rather than burying QUIC inside `lib/http`? *(Recommended: separate `lib/quic` beneath `lib/http`.)*
2. **Content-Encoding scope (`D6`):** Ship streaming `gzip`, `deflate` (adding streaming `Zlib` to `lib/compress`), and `zstd` now, and defer **Brotli (`br`, RFC 7932)** (122 KiB static dictionary + ~2.5k LOC codec) to a dedicated `lib/compress` follow-up — or include Brotli in this roadmap? *(Recommended: `gzip` + `deflate` + `zstd` now; Brotli later in `lib/compress`.)*
3. **WebSocket (`HttpWs`, RFC 6455 & RFC 8441) & SSE (`D11`):** Include both Server-Sent Events (`text/event-stream`) and pure-SML WebSocket (`HttpWs` over HTTP/1.1 Upgrade & HTTP/2 Extended `CONNECT`), or defer WebSocket? *(Recommended: include both.)*
4. **Cross-library refactors (`M1`):** Confirm proceeding with all three backwards-compatible `M1` additions (`lib/tls` `TlsQuic` per-level CRYPTO buffers, `"quic ku"` key update, Retry Integrity Tag, and pre-expanded `packet_cipher`; `lib/compress` streaming `Zlib`; `lib/calendar` `CalendarFormat.toHttpDate`/`fromHttpDate`).
