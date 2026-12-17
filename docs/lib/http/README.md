# HTTP

Pure Standard ML '97 unified HTTP/1.1 (RFC 9110 / RFC 9112), HTTP/2 (RFC 9113 /
HPACK RFC 7541), HTTP/3 (RFC 9114 / QPACK RFC 9204), HTTPS (via `lib/tls`),
WebSocket (RFC 6455 / RFC 8441), and Server-Sent Events client and server
library.

\#\# Modules

- [`HttpError`](str/HttpError.md) — structured HTTP, framing, header, redirect, decompression, and protocol errors.
- [`HttpLimits`](str/HttpLimits.md) — DoS, header, body, HPACK/QPACK, rapid-reset (CVE-2023-44487), and decompression bomb limits.
- [`HttpTypes`](str/HttpTypes.md) — unified `version`, `method`, `status`, RFC 9110 validated `headers`, streaming `body`, `request`, and `response`.
- [`HttpCookie`](str/HttpCookie.md) — RFC 6265bis `Set-Cookie`/`Cookie` codecs and `Secure`/`Domain`/`Path`/`SameSite` cookie jar.
- [`HttpBody`](str/HttpBody.md) — streaming `gzip`/`deflate`/`br`/`zstd` content-coding, URL query/form, `multipart/form-data`, SSE, Auth, preconditions, and `Range`.
- [`Http1`](str/Http1.md) — sans-I/O RFC 9112 HTTP/1.1 parser/serializer with strict request-smuggling defenses.
- [`HttpHpack`](str/HttpHpack.md) — complete RFC 7541 HPACK static/dynamic table + 257-symbol Huffman codec.
- [`Http2`](str/Http2.md) — sans-I/O RFC 9113 HTTP/2 connection and stream engine with flow control, `CONTINUATION`, and Rapid Reset flood protection.
- [`HttpQpack`](str/HttpQpack.md) — complete RFC 9204 QPACK 99-entry static table + dynamic table + encoder/decoder streams + Huffman codec.
- [`Http3`](str/Http3.md) — sans-I/O RFC 9114 HTTP/3 control/request/QPACK stream framing over `QuicConn`.
- [`HttpWs`](str/HttpWs.md) — RFC 6455 and RFC 8441 WebSocket framing, masking, fragmentation, and client/server handshake helpers.
- [`HttpClient`](str/HttpClient.md) — HTTP/1.1, HTTP/2, HTTP/3, HTTPS, Alt-Svc, redirect, cookie jar, proxy/CONNECT, retry, and `lib/pki` OCSP/CRL fetcher client.
- [`HttpServer`](str/HttpServer.md) — concurrent `NetLoop` server supporting `listenHttp`, `listenHttps` (h1+h2 ALPN), `listenHttp3` (QUIC UDP), and dual-stack `listenAll` (TCP h1+h2 + UDP h3 with automatic `Alt-Svc`).
- [`HttpRouter`](str/HttpRouter.md) — path parameter/wildcard router, middleware chain (`cors`, `compress`, `maxBodySize`, `basicAuth`, `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), and jailed `staticDir`.
- [`Http`](str/Http.md) — ergonomic one-shot `get`, `post`, `put`, `delete`, `head`, `request`, `serve`, `serveTls`, and `serveAll` facade.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [z](index/z.md)

## Protocols

| Signature |  |
| --- | --- |
| [`HTTP`](sig/HTTP.md) | Ergonomic one-shot HTTP/1.1, HTTP/2, HTTP/3, and HTTPS client and server facade. |
| [`HTTP1`](sig/HTTP1.md) | Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer with strict request-smuggling defenses (`CL+TE`, conflicting `Content-Length`, `obs-fold`, bare LF/CR, space before `:`) and 1-byte chunk invariance. |
| [`HTTP2`](sig/HTTP2.md) | Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with complete HPACK header compression, `CONTINUATION` assembly, connection/stream flow control, RFC 8441 Extended `CONNECT`, and CVE-2023-44487 Rapid Reset flood protection. |
| [`HTTP3`](sig/HTTP3.md) | Pure sans-I/O RFC 9114 HTTP/3 protocol engine over `QuicConn`: control stream (`SETTINGS`, `GOAWAY`), QPACK encoder/decoder unidirectional streams, request/response bidirectional stream `HEADERS`/`DATA`/trailers framing, and strict pseudo-header validation. |
| [`HTTP_BODY`](sig/HTTP_BODY.md) | HTTP content-coding (`gzip`, `deflate`, `br`, `zstd`), URL query and `application/x-www-form-urlencoded` codecs, `multipart/form-data`, Server-Sent Events (`text/event-stream`), HTTP `Basic`/`Bearer` auth helpers, RFC 9110 conditional preconditions, and `Range` slicing. |
| [`HTTP_CLIENT`](sig/HTTP_CLIENT.md) | Full-featured HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3 (`h3` over QUIC), and HTTPS client with Alt-Svc discovery, safe cross-origin redirect handling, cookie jar, HTTP/HTTPS CONNECT proxies, automatic `gzip`/`deflate`/`br`/`zstd` decompression, and `lib/pki` OCSP/CRL revocation fetchers. |
| [`HTTP_COOKIE`](sig/HTTP_COOKIE.md) | RFC 6265bis HTTP `Set-Cookie` and `Cookie` codecs plus a scope-enforcing cookie jar (`Secure`, `Domain`, `Path`, `SameSite`, and expiration). |
| [`HTTP_ERROR`](sig/HTTP_ERROR.md) | Structured HTTP/1.1, HTTP/2, HTTP/3, WebSocket, and client/server error classification. |
| [`HTTP_HPACK`](sig/HTTP_HPACK.md) | Complete RFC 7541 HPACK header compression (61-entry static table, dynamic FIFO table with size updates, 257-symbol Huffman codec, never-indexed sensitive fields, and header-bomb caps). |
| [`HTTP_LIMITS`](sig/HTTP_LIMITS.md) | Explicit memory, header, framing, decompression, and DoS bounds enforced across HTTP/1.1, HTTP/2, HTTP/3, WebSocket, client, and server engines. |
| [`HTTP_QPACK`](sig/HTTP_QPACK.md) | Complete RFC 9204 QPACK header compression for HTTP/3: 99-entry Appendix A static table, dynamic FIFO table with Required Insert Count / Delta Base, encoder and decoder stream instructions, RFC 7541 Huffman coding, and bounded blocked-stream support. |
| [`HTTP_ROUTER`](sig/HTTP_ROUTER.md) | Composable HTTP router (`:param` and `*wildcard` paths, route groups), middleware chain (`cors`, `compress`, `maxBodySize`, `basicAuth`, `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), and jail-checked static file server (`ETag`/`304`/`Range`/`206`). |
| [`HTTP_SERVER`](sig/HTTP_SERVER.md) | Concurrent single-threaded `NetLoop` HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3 (QUIC UDP), HTTPS (`TlsLoop`), and dual-stack TCP+UDP (`listenAll` with automatic `Alt-Svc`) server. |
| [`HTTP_TYPES`](sig/HTTP_TYPES.md) | Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, status, method, RFC 9110 validated headers, streaming bodies, and structured header helpers. |
| [`HTTP_WS`](sig/HTTP_WS.md) | RFC 6455 and RFC 8441 WebSocket wire framing, masking, fragmentation reassembly, and HTTP/1.1 `Upgrade` \+ HTTP/2 Extended `CONNECT` handshake helpers. |

---

<sub>Generated by runedoc; do not edit.</sub>
