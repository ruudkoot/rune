# signature HTTP_SERVER

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_SERVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_server\_sig.sml](../../../../lib/http/http_server_sig.sml) |

## Synopsis

```sml
signature HTTP_SERVER
structure HttpServer :> HTTP_SERVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpServer`](../str/HttpServer.md) | HttpServer: Concurrent NetLoop server for HTTP/1.1, HTTP/2 (h2 &amp; h2c), HTTP/3 (QUIC), HTTPS (TlsLoop), and dual-stack TCP+UDP listenAll with automatic Alt-Svc (docs/plans/lib/http.md, M8-M9). | [lib/http/http\_server.sml](../../../../lib/http/http_server.sml) |

Concurrent single-threaded [`NetLoop`](../../net/str/NetLoop.md) HTTP/1.1, HTTP/2 (`h2`/`h2c`), HTTP/3
(QUIC UDP), HTTPS ([`TlsLoop`](../../tls/str/TlsLoop.md)), and dual-stack TCP+UDP ([`listenAll`](#val-listenall) with
automatic `Alt-Svc`) server.

## Interface

<pre>
signature HTTP_SERVER =
sig
  type <a href="#type-handler">handler</a> = HttpTypes.request -&gt; HttpTypes.response
  type <a href="#type-server_config">server_config</a> = {
    <a href="#fld-server_config.tls">tls</a> : TlsConfig.server_config option,
    <a href="#fld-server_config.enablehttp1">enableHttp1</a> : bool,
    <a href="#fld-server_config.enablehttp2">enableHttp2</a> : bool,
    <a href="#fld-server_config.enablehttp3">enableHttp3</a> : bool,
    <a href="#fld-server_config.advertisealtsvc">advertiseAltSvc</a> : bool,
    <a href="#fld-server_config.autocompress">autoCompress</a> : bool,
    <a href="#fld-server_config.requirequicretry">requireQuicRetry</a> : bool,
    <a href="#fld-server_config.limits">limits</a> : HttpLimits.limits,
    <a href="#fld-server_config.clock">clock</a> : unit -&gt; DateTime.instant
  }
  type <a href="#type-server">server</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : unit -&gt; server_config
  val <a href="#val-listenhttp">listenHttp</a> : NetLoop.loop * {<a href="#fld-listenhttp.addr">addr</a> : SockAddr.t, <a href="#fld-listenhttp.config">config</a> : server_config, <a href="#fld-listenhttp.handler">handler</a> : handler} -&gt; server
  val <a href="#val-listenhttps">listenHttps</a> : NetLoop.loop * {<a href="#fld-listenhttps.addr">addr</a> : SockAddr.t, <a href="#fld-listenhttps.config">config</a> : server_config, <a href="#fld-listenhttps.handler">handler</a> : handler} -&gt; server
  val <a href="#val-listenhttp3">listenHttp3</a> : NetLoop.loop * {<a href="#fld-listenhttp3.addr">addr</a> : SockAddr.t, <a href="#fld-listenhttp3.config">config</a> : server_config, <a href="#fld-listenhttp3.handler">handler</a> : handler} -&gt; server
  val <a href="#val-listenall">listenAll</a> : NetLoop.loop * {<a href="#fld-listenall.addr">addr</a> : SockAddr.t, <a href="#fld-listenall.config">config</a> : server_config, <a href="#fld-listenall.handler">handler</a> : handler} -&gt; server
  val <a href="#val-tcpaddr">tcpAddr</a> : server -&gt; SockAddr.t option
  val <a href="#val-udpaddr">udpAddr</a> : server -&gt; SockAddr.t option
  val <a href="#val-shutdown">shutdown</a> : server -&gt; unit
end
</pre>

### <a name="type-handler"></a>`handler`

```sml
type handler = HttpTypes.request -> HttpTypes.response
```

Unified request handler invoked across HTTP/1.1, HTTP/2, and HTTP/3.

### <a name="type-server_config"></a>`server_config`

```sml
type server_config = {
  tls : TlsConfig.server_config option,
  enableHttp1 : bool,
  enableHttp2 : bool,
  enableHttp3 : bool,
  advertiseAltSvc : bool,
  autoCompress : bool,
  requireQuicRetry : bool,
  limits : HttpLimits.limits,
  clock : unit -> DateTime.instant
}
```

Server configuration controlling TLS, enabled protocols, `Alt-Svc` advertisement, compression, limits, and wall clock.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_config.tls"></a>`tls` | `TlsConfig.server_config option` |  |
| <a name="fld-server_config.enablehttp1"></a>`enableHttp1` | `bool` |  |
| <a name="fld-server_config.enablehttp2"></a>`enableHttp2` | `bool` |  |
| <a name="fld-server_config.enablehttp3"></a>`enableHttp3` | `bool` |  |
| <a name="fld-server_config.advertisealtsvc"></a>`advertiseAltSvc` | `bool` |  |
| <a name="fld-server_config.autocompress"></a>`autoCompress` | `bool` |  |
| <a name="fld-server_config.requirequicretry"></a>`requireQuicRetry` | `bool` |  |
| <a name="fld-server_config.limits"></a>`limits` | `HttpLimits.limits` |  |
| <a name="fld-server_config.clock"></a>`clock` | `unit -> DateTime.instant` |  |

### <a name="type-server"></a>`server`

```sml
type server
```

Running HTTP/HTTPS/HTTP3 server bound to a [`NetLoop.loop`](../../net/sig/NET_LOOP.md#type-loop).

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : unit -> server_config
```

`defaultConfig ()` returns a safe default [`server_config`](#type-server_config) (`enableHttp1 = true`, `enableHttp2 = true`, `enableHttp3 = true`, `advertiseAltSvc = true`).

### <a name="val-listenhttp"></a>`listenHttp`

```sml
val listenHttp : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server
```

`listenHttp (lp, {addr, config, handler})` starts a cleartext TCP server supporting HTTP/1.1 keep-alive and HTTP/2 cleartext prior-knowledge (`h2c`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listenhttp.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listenhttp.config"></a>`config` | `server_config` |  |
| <a name="fld-listenhttp.handler"></a>`handler` | `handler` |  |

### <a name="val-listenhttps"></a>`listenHttps`

```sml
val listenHttps : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server
```

`listenHttps (lp, {addr, config, handler})` starts a TLS TCP server ([`TlsLoop`](../../tls/str/TlsLoop.md)) negotiating `h2` and `http/1.1` via ALPN.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`Unsupported`) if `#tls config` is [`NONE`](../../net/sig/NET_DEADLINE.md#val-never).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listenhttps.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listenhttps.config"></a>`config` | `server_config` |  |
| <a name="fld-listenhttps.handler"></a>`handler` | `handler` |  |

### <a name="val-listenhttp3"></a>`listenHttp3`

```sml
val listenHttp3 : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server
```

`listenHttp3 (lp, {addr, config, handler})` starts a QUIC UDP HTTP/3 server ([`Quic.listen`](../../quic/sig/QUIC.md#val-listen) with ALPN `["h3"]`).

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`Unsupported`) if `#tls config` is [`NONE`](../../net/sig/NET_DEADLINE.md#val-never).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listenhttp3.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listenhttp3.config"></a>`config` | `server_config` |  |
| <a name="fld-listenhttp3.handler"></a>`handler` | `handler` |  |

### <a name="val-listenall"></a>`listenAll`

```sml
val listenAll : NetLoop.loop * {addr : SockAddr.t, config : server_config, handler : handler} -> server
```

`listenAll (lp, {addr, config, handler})` binds TCP HTTPS (HTTP/1.1 + HTTP/2) and UDP QUIC (HTTP/3) on the same port in `lp`.

Automatically injects `Alt-Svc: h3=":port"; ma=86400` on TCP responses when `#advertiseAltSvc config` is `true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listenall.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listenall.config"></a>`config` | `server_config` |  |
| <a name="fld-listenall.handler"></a>`handler` | `handler` |  |

### <a name="val-tcpaddr"></a>`tcpAddr`

```sml
val tcpAddr : server -> SockAddr.t option
```

`tcpAddr srv` returns the bound TCP socket address of `srv`, if TCP is active.

### <a name="val-udpaddr"></a>`udpAddr`

```sml
val udpAddr : server -> SockAddr.t option
```

`udpAddr srv` returns the bound UDP QUIC socket address of `srv`, if HTTP/3 is active.

### <a name="val-shutdown"></a>`shutdown`

```sml
val shutdown : server -> unit
```

`shutdown srv` cancels all acceptors/listeners and closes underlying sockets.

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_ROUTER`](../sig/HTTP_ROUTER.md), [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md), [`HTTP`](../sig/HTTP.md), `NET_LOOP`

---

<sub>Generated by runedoc from lib/http/http\_server\_sig.sml; do not edit.</sub>
