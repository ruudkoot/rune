# signature HTTP

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_sig.sml](../../../../lib/http/http_sig.sml) |

## Synopsis

```sml
signature HTTP
structure Http :> HTTP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Http`](../str/Http.md) | Http: Ergonomic one-shot client and server facade (docs/plans/lib/http.md, M9). | [lib/http/http.sml](../../../../lib/http/http.sml) |

Ergonomic one-shot HTTP/1.1, HTTP/2, HTTP/3, and HTTPS client and server
facade.

## Interface

<pre>
signature HTTP =
sig
  val <a href="#val-get">get</a> : string -&gt; HttpTypes.response
  val <a href="#val-head">head</a> : string -&gt; HttpTypes.response
  val <a href="#val-delete">delete</a> : string -&gt; HttpTypes.response
  val <a href="#val-post">post</a> : {<a href="#fld-post.url">url</a> : string, <a href="#fld-post.contenttype">contentType</a> : string, <a href="#fld-post.body">body</a> : HttpTypes.body} -&gt; HttpTypes.response
  val <a href="#val-put">put</a> : {<a href="#fld-put.url">url</a> : string, <a href="#fld-put.contenttype">contentType</a> : string, <a href="#fld-put.body">body</a> : HttpTypes.body} -&gt; HttpTypes.response
  val <a href="#val-request">request</a> : HttpTypes.request -&gt; HttpTypes.response
  val <a href="#val-serve">serve</a> : {<a href="#fld-serve.addr">addr</a> : SockAddr.t, <a href="#fld-serve.handler">handler</a> : HttpServer.handler} -&gt; unit
  val <a href="#val-servetls">serveTls</a> : {<a href="#fld-servetls.addr">addr</a> : SockAddr.t, <a href="#fld-servetls.tls">tls</a> : TlsConfig.server_config, <a href="#fld-servetls.handler">handler</a> : HttpServer.handler} -&gt; unit
  val <a href="#val-serveall">serveAll</a> : {<a href="#fld-serveall.addr">addr</a> : SockAddr.t, <a href="#fld-serveall.tls">tls</a> : TlsConfig.server_config, <a href="#fld-serveall.handler">handler</a> : HttpServer.handler} -&gt; unit
end
</pre>

### <a name="val-get"></a>`get`

```sml
val get : string -> HttpTypes.response
```

`get url` sends an HTTP(S) `GET` request using default client settings.

### <a name="val-head"></a>`head`

```sml
val head : string -> HttpTypes.response
```

`head url` sends an HTTP(S) `HEAD` request using default client settings.

### <a name="val-delete"></a>`delete`

```sml
val delete : string -> HttpTypes.response
```

`delete url` sends an HTTP(S) `DELETE` request using default client settings.

### <a name="val-post"></a>`post`

```sml
val post : {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response
```

`post {url, contentType, body}` sends an HTTP(S) `POST` request using default client settings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-post.url"></a>`url` | `string` |  |
| <a name="fld-post.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-post.body"></a>`body` | `HttpTypes.body` |  |

### <a name="val-put"></a>`put`

```sml
val put : {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response
```

`put {url, contentType, body}` sends an HTTP(S) `PUT` request using default client settings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-put.url"></a>`url` | `string` |  |
| <a name="fld-put.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-put.body"></a>`body` | `HttpTypes.body` |  |

### <a name="val-request"></a>`request`

```sml
val request : HttpTypes.request -> HttpTypes.response
```

`request req` executes an arbitrary [`HttpTypes.request`](../sig/HTTP_TYPES.md#type-request) using default client settings.

### <a name="val-serve"></a>`serve`

```sml
val serve : {addr : SockAddr.t, handler : HttpServer.handler} -> unit
```

`serve {addr, handler}` runs a blocking cleartext HTTP/1.1 + `h2c` server on `addr` until interrupted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serve.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-serve.handler"></a>`handler` | `HttpServer.handler` |  |

### <a name="val-servetls"></a>`serveTls`

```sml
val serveTls : {addr : SockAddr.t, tls : TlsConfig.server_config, handler : HttpServer.handler} -> unit
```

`serveTls {addr, tls, handler}` runs a blocking HTTPS (HTTP/1.1 + HTTP/2) server on `addr` until interrupted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-servetls.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-servetls.tls"></a>`tls` | `TlsConfig.server_config` |  |
| <a name="fld-servetls.handler"></a>`handler` | `HttpServer.handler` |  |

### <a name="val-serveall"></a>`serveAll`

```sml
val serveAll : {addr : SockAddr.t, tls : TlsConfig.server_config, handler : HttpServer.handler} -> unit
```

`serveAll {addr, tls, handler}` runs a blocking dual-stack HTTPS (TCP HTTP/1.1 + HTTP/2) + HTTP/3 (UDP QUIC) server on `addr` with automatic `Alt-Svc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serveall.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-serveall.tls"></a>`tls` | `TlsConfig.server_config` |  |
| <a name="fld-serveall.handler"></a>`handler` | `HttpServer.handler` |  |

## See also

[`HTTP_CLIENT`](../sig/HTTP_CLIENT.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md), [`HTTP_ROUTER`](../sig/HTTP_ROUTER.md), [`HTTP_TYPES`](../sig/HTTP_TYPES.md)

---

<sub>Generated by runedoc from lib/http/http\_sig.sml; do not edit.</sub>
