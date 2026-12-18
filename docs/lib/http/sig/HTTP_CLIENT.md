# signature HTTP_CLIENT

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_CLIENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_client\_sig.sml](../../../../lib/http/http_client_sig.sml) |

## Synopsis

```sml
signature HTTP_CLIENT
structure HttpClient :> HTTP_CLIENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpClient`](../str/HttpClient.md) | HttpClient: Unified HTTP/1.1, HTTP/2 (h2/h2c), HTTP/3 (QUIC), and HTTPS client with Alt-Svc, safe cross-origin redirects, cookie jar, proxy/CONNECT tunnels, automatic decompression, and lib/pki revocation fetchers (docs/plans/lib/http.md, M8). | [lib/http/http\_client.sml](../../../../lib/http/http_client.sml) |

Full-featured HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3 (`h3` over QUIC), and
HTTPS client with Alt-Svc discovery, safe cross-origin redirect handling,
cookie jar, HTTP/HTTPS CONNECT proxies, automatic `gzip`/`deflate`/`br`/`zstd`
decompression, and `lib/pki` OCSP/CRL revocation fetchers.

## Interface

<pre>
signature HTTP_CLIENT =
sig
  datatype <a href="#type-protocol_policy">protocol_policy</a> =
      <a href="#con-auto">Auto</a>
    | <a href="#con-http1only">Http1Only</a>
    | <a href="#con-http2only">Http2Only</a>
    | <a href="#con-http3only">Http3Only</a>
    | <a href="#con-preferhttp3">PreferHttp3</a>
  datatype <a href="#type-proxy_config">proxy_config</a> =
      <a href="#con-noproxy">NoProxy</a>
    | <a href="#con-httpproxy">HttpProxy</a> of {<a href="#fld-httpproxy.host">host</a> : string, <a href="#fld-httpproxy.port">port</a> : int, <a href="#fld-httpproxy.auth">auth</a> : string option}
  type <a href="#type-client_config">client_config</a> = {
    <a href="#fld-client_config.tls">tls</a> : TlsConfig.client_config option,
    <a href="#fld-client_config.quicversion">quicVersion</a> : Word32.word,
    <a href="#fld-client_config.resolver">resolver</a> : NetResolver.resolver,
    <a href="#fld-client_config.protocolpolicy">protocolPolicy</a> : protocol_policy,
    <a href="#fld-client_config.enablealtsvc">enableAltSvc</a> : bool,
    <a href="#fld-client_config.cookiejar">cookieJar</a> : HttpCookie.jar option,
    <a href="#fld-client_config.proxy">proxy</a> : proxy_config,
    <a href="#fld-client_config.followredirects">followRedirects</a> : bool,
    <a href="#fld-client_config.maxredirects">maxRedirects</a> : int,
    <a href="#fld-client_config.autodecompress">autoDecompress</a> : bool,
    <a href="#fld-client_config.defaultheaders">defaultHeaders</a> : HttpTypes.headers,
    <a href="#fld-client_config.connecttimeout">connectTimeout</a> : Time.time,
    <a href="#fld-client_config.requesttimeout">requestTimeout</a> : Time.time,
    <a href="#fld-client_config.limits">limits</a> : HttpLimits.limits,
    <a href="#fld-client_config.clock">clock</a> : unit -&gt; DateTime.instant
  }
  type <a href="#type-client">client</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : unit -&gt; client_config
  val <a href="#val-new">new</a> : client_config -&gt; client
  val <a href="#val-send">send</a> : client * HttpTypes.request -&gt; HttpTypes.response
  val <a href="#val-sendwithredirectcheck">sendWithRedirectCheck</a> : client * (string -&gt; bool) * HttpTypes.request -&gt; HttpTypes.response
  val <a href="#val-get">get</a> : client * string -&gt; HttpTypes.response
  val <a href="#val-post">post</a> : client * {<a href="#fld-post.url">url</a> : string, <a href="#fld-post.contenttype">contentType</a> : string, <a href="#fld-post.body">body</a> : HttpTypes.body} -&gt; HttpTypes.response
  val <a href="#val-close">close</a> : client -&gt; unit
  val <a href="#val-makepkirevocationfetchers">makePkiRevocationFetchers</a> : client -&gt; {
    <a href="#fld-makepkirevocationfetchers.fetchcrl">fetchCrl</a> : string -&gt; Word8Vector.vector option,
    <a href="#fld-makepkirevocationfetchers.fetchocsp">fetchOcsp</a> : {url : string, requestDer : Word8Vector.vector} -&gt; Word8Vector.vector option
  }
end
</pre>

### <a name="type-protocol_policy"></a>`protocol_policy`

```sml
datatype protocol_policy =
    Auto
  | Http1Only
  | Http2Only
  | Http3Only
  | PreferHttp3
```

Wire protocol negotiation policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auto"></a>`Auto` |  |  |
| <a name="con-http1only"></a>`Http1Only` |  |  |
| <a name="con-http2only"></a>`Http2Only` |  |  |
| <a name="con-http3only"></a>`Http3Only` |  |  |
| <a name="con-preferhttp3"></a>`PreferHttp3` |  |  |

### <a name="type-proxy_config"></a>`proxy_config`

```sml
datatype proxy_config =
    NoProxy
  | HttpProxy of {host : string, port : int, auth : string option}
```

Optional HTTP forward proxy / HTTPS `CONNECT` tunnel configuration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noproxy"></a>`NoProxy` |  |  |
| <a name="con-httpproxy"></a>`HttpProxy` | `{host : string, port : int, auth : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-httpproxy.host"></a>`host` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-httpproxy.port"></a>`port` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-httpproxy.auth"></a>`auth` | `string option` |  |

### <a name="type-client_config"></a>`client_config`

```sml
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
```

Client configuration controlling TLS, QUIC, redirects, cookies, decompression, timeouts, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_config.tls"></a>`tls` | `TlsConfig.client_config option` |  |
| <a name="fld-client_config.quicversion"></a>`quicVersion` | `Word32.word` |  |
| <a name="fld-client_config.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-client_config.protocolpolicy"></a>`protocolPolicy` | `protocol_policy` |  |
| <a name="fld-client_config.enablealtsvc"></a>`enableAltSvc` | `bool` |  |
| <a name="fld-client_config.cookiejar"></a>`cookieJar` | `HttpCookie.jar option` |  |
| <a name="fld-client_config.proxy"></a>`proxy` | `proxy_config` |  |
| <a name="fld-client_config.followredirects"></a>`followRedirects` | `bool` |  |
| <a name="fld-client_config.maxredirects"></a>`maxRedirects` | `int` |  |
| <a name="fld-client_config.autodecompress"></a>`autoDecompress` | `bool` |  |
| <a name="fld-client_config.defaultheaders"></a>`defaultHeaders` | `HttpTypes.headers` |  |
| <a name="fld-client_config.connecttimeout"></a>`connectTimeout` | `Time.time` |  |
| <a name="fld-client_config.requesttimeout"></a>`requestTimeout` | `Time.time` |  |
| <a name="fld-client_config.limits"></a>`limits` | `HttpLimits.limits` |  |
| <a name="fld-client_config.clock"></a>`clock` | `unit -> DateTime.instant` |  |

### <a name="type-client"></a>`client`

```sml
type client
```

Reusable HTTP client holding Alt-Svc cache, cookie jar, and configuration.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : unit -> client_config
```

`defaultConfig ()` returns a safe default [`client_config`](#type-client_config) ([`Auto`](#con-auto) HTTP/1.1 + HTTP/2 + Alt-Svc HTTP/3, system trust store, redirects and auto-decompression on).

### <a name="val-new"></a>`new`

```sml
val new : client_config -> client
```

`new cfg` constructs a reusable [`client`](#type-client).

### <a name="val-send"></a>`send`

```sml
val send : client * HttpTypes.request -> HttpTypes.response
```

`send (cli, req)` executes `req` (following redirects, applying cookies, handling Alt-Svc upgrades and automatic decompression) and returns the final `response`.

### <a name="val-sendwithredirectcheck"></a>`sendWithRedirectCheck`

```sml
val sendWithRedirectCheck : client * (string -> bool) * HttpTypes.request -> HttpTypes.response
```

`sendWithRedirectCheck (cli, allowUrl, req)` executes `req` while validating `allowUrl` on the initial URL and every redirect hop before following it.

### <a name="val-get"></a>`get`

```sml
val get : client * string -> HttpTypes.response
```

`get (cli, url)` executes a `GET` request to `url`.

### <a name="val-post"></a>`post`

```sml
val post : client * {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response
```

`post (cli, {url, contentType, body})` executes a `POST` request to `url`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-post.url"></a>`url` | `string` |  |
| <a name="fld-post.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-post.body"></a>`body` | `HttpTypes.body` |  |

### <a name="val-close"></a>`close`

```sml
val close : client -> unit
```

`close cli` clears cached state associated with `cli`.

### <a name="val-makepkirevocationfetchers"></a>`makePkiRevocationFetchers`

```sml
val makePkiRevocationFetchers : client -> {
  fetchCrl : string -> Word8Vector.vector option,
  fetchOcsp : {url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option
}
```

`makePkiRevocationFetchers cli` builds HTTP `fetchCrl` and `fetchOcsp` callbacks ready to pass into `PkiVerify` revocation checks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepkirevocationfetchers.fetchcrl"></a>`fetchCrl` | `string -> Word8Vector.vector option` |  |
| <a name="fld-makepkirevocationfetchers.fetchocsp"></a>`fetchOcsp` | `{url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option` |  |

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_COOKIE`](../sig/HTTP_COOKIE.md), [`HTTP_BODY`](../sig/HTTP_BODY.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md), [`HTTP`](../sig/HTTP.md)

---

<sub>Generated by runedoc from lib/http/http\_client\_sig.sml; do not edit.</sub>
