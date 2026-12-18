(* Full-featured HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3 (`h3` over QUIC), and
   HTTPS client with Alt-Svc discovery, safe cross-origin redirect handling,
   cookie jar, HTTP/HTTPS CONNECT proxies, automatic `gzip`/`deflate`/`br`/`zstd`
   decompression, and `lib/pki` OCSP/CRL revocation fetchers.

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_COOKIE`, `HTTP_BODY`, `HTTP_SERVER`, `HTTP` *)
signature HTTP_CLIENT =
sig
  (* Wire protocol negotiation policy. *)
  datatype protocol_policy =
      Auto
    | Http1Only
    | Http2Only
    | Http3Only
    | PreferHttp3

  (* Optional HTTP forward proxy / HTTPS `CONNECT` tunnel configuration. *)
  datatype proxy_config =
      NoProxy
    | HttpProxy of {host : string, port : int, auth : string option}

  (* Client configuration controlling TLS, QUIC, redirects, cookies, decompression, timeouts, and limits. *)
  type client_config = {
    tls : TlsConfig.client_config option,
    quicVersion : Word32.word,
    resolver : NetResolver.resolver,
    protocolPolicy : protocol_policy,
    enableAltSvc : bool,
    cookieJar : HttpCookie.jar option,
    proxy : proxy_config,
    followRedirects : bool,
    maxRedirects : int,
    autoDecompress : bool,
    defaultHeaders : HttpTypes.headers,
    connectTimeout : Time.time,
    requestTimeout : Time.time,
    limits : HttpLimits.limits,
    clock : unit -> DateTime.instant
  }

  (* Reusable HTTP client holding Alt-Svc cache, cookie jar, and configuration. *)
  type client

  (* `defaultConfig ()` returns a safe default `client_config` (`Auto` HTTP/1.1 + HTTP/2 + Alt-Svc HTTP/3, system trust store, redirects and auto-decompression on). *)
  val defaultConfig : unit -> client_config

  (* `new cfg` constructs a reusable `client`. *)
  val new : client_config -> client

  (* `send (cli, req)` executes `req` (following redirects, applying cookies, handling Alt-Svc upgrades and automatic decompression) and returns the final `response`. *)
  val send : client * HttpTypes.request -> HttpTypes.response

  (* `sendWithRedirectCheck (cli, allowUrl, req)` executes `req` while validating `allowUrl` on the initial URL and every redirect hop before following it. *)
  val sendWithRedirectCheck : client * (string -> bool) * HttpTypes.request -> HttpTypes.response

  (* `get (cli, url)` executes a `GET` request to `url`. *)
  val get : client * string -> HttpTypes.response

  (* `post (cli, {url, contentType, body})` executes a `POST` request to `url`. *)
  val post : client * {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response

  (* `close cli` clears cached state associated with `cli`. *)
  val close : client -> unit

  (* `makePkiRevocationFetchers cli` builds HTTP `fetchCrl` and `fetchOcsp` callbacks ready to pass into `PkiVerify` revocation checks. *)
  val makePkiRevocationFetchers : client -> {
    fetchCrl : string -> Word8Vector.vector option,
    fetchOcsp : {url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option
  }
end
