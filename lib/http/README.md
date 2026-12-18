# HTTP

<!-- Area: Networking and protocols -->

Pure Standard ML '97 unified HTTP/1.1 (RFC 9110 / RFC 9112), HTTP/2 (RFC 9113 /
HPACK RFC 7541), HTTP/3 (RFC 9114 / QPACK RFC 9204), HTTPS (via `lib/tls`),
WebSocket (RFC 6455 / RFC 8441), and Server-Sent Events client and server
library.

## Modules

- `HttpError` — structured HTTP, framing, header, redirect, decompression, and protocol errors.
- `HttpLimits` — DoS, header, body, HPACK/QPACK, rapid-reset (CVE-2023-44487), and decompression bomb limits.
- `HttpTypes` — unified `version`, `method`, `status`, RFC 9110 validated `headers`, streaming `body`, `request`, and `response`.
- `HttpCookie` — RFC 6265bis `Set-Cookie`/`Cookie` codecs and `Secure`/`Domain`/`Path`/`SameSite` cookie jar.
- `HttpBody` — streaming `gzip`/`deflate`/`br`/`zstd` content-coding, URL query/form, `multipart/form-data`, SSE, Auth, preconditions, and `Range`.
- `Http1` — sans-I/O RFC 9112 HTTP/1.1 parser/serializer with strict request-smuggling defenses.
- `HttpHpack` — complete RFC 7541 HPACK static/dynamic table + 257-symbol Huffman codec.
- `Http2` — sans-I/O RFC 9113 HTTP/2 connection and stream engine with flow control, `CONTINUATION`, and Rapid Reset flood protection.
- `HttpQpack` — complete RFC 9204 QPACK 99-entry static table + dynamic table + encoder/decoder streams + Huffman codec.
- `Http3` — sans-I/O RFC 9114 HTTP/3 control/request/QPACK stream framing over `QuicConn`.
- `HttpWs` — RFC 6455 and RFC 8441 WebSocket framing, masking, fragmentation, and client/server handshake helpers.
- `HttpClient` — HTTP/1.1, HTTP/2, HTTP/3, HTTPS, Alt-Svc, redirect, cookie jar, proxy/CONNECT, retry, and `lib/pki` OCSP/CRL fetcher client.
- `HttpServer` — concurrent `NetLoop` server supporting `listenHttp`, `listenHttps` (h1+h2 ALPN), `listenHttp3` (QUIC UDP), and dual-stack `listenAll` (TCP h1+h2 + UDP h3 with automatic `Alt-Svc`).
- `HttpRouter` — path parameter/wildcard router, middleware chain (`cors`, `compress`, `maxBodySize`, `basicAuth`, `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), and jailed `staticDir`.
- `Http` — ergonomic one-shot `get`, `post`, `put`, `delete`, `head`, `request`, `serve`, `serveTls`, and `serveAll` facade.
