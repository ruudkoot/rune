# signature HTTP_ROUTER

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_ROUTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_router\_sig.sml](../../../../lib/http/http_router_sig.sml) |

## Synopsis

```sml
signature HTTP_ROUTER
structure HttpRouter :> HTTP_ROUTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpRouter`](../str/HttpRouter.md) | HttpRouter: Path-parameter and wildcard HTTP router, composable middleware chain, and jail-checked static file server (docs/plans/lib/http.md, M9). | [lib/http/http\_router.sml](../../../../lib/http/http_router.sml) |

Composable HTTP router (`:param` and `*wildcard` paths, route groups),
middleware chain ([`cors`](#val-cors), [`compress`](#val-compress), [`maxBodySize`](#val-maxbodysize), [`basicAuth`](#val-basicauth),
[`bearerAuth`](#val-bearerauth), [`securityHeaders`](#val-securityheaders), [`accessLog`](#val-accesslog), [`recover`](#val-recover)), and jail-checked
static file server (`ETag`/`304`/`Range`/`206`).

## Contents

[Built-In Middlewares](#built-in-middlewares) &middot;
[Jail-Checked Static File Server](#jail-checked-static-file-server)

## Interface

<pre>
signature HTTP_ROUTER =
sig
  type <a href="#type-route_ctx">route_ctx</a> = {
    <a href="#fld-route_ctx.req">req</a> : HttpTypes.request,
    <a href="#fld-route_ctx.params">params</a> : (string * string) list
  }
  type <a href="#type-route_handler">route_handler</a> = route_ctx -&gt; HttpTypes.response
  type <a href="#type-middleware">middleware</a> = HttpServer.handler -&gt; HttpServer.handler
  type <a href="#type-router">router</a>
  val <a href="#val-empty">empty</a> : router
  val <a href="#val-route">route</a> : HttpTypes.method * string * route_handler -&gt; router -&gt; router
  val <a href="#val-get">get</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-post">post</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-put">put</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-delete">delete</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-patch">patch</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-head">head</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-options">options</a> : string * route_handler -&gt; router -&gt; router
  val <a href="#val-group">group</a> : string * router -&gt; router -&gt; router
  val <a href="#val-use">use</a> : middleware -&gt; router -&gt; router
  val <a href="#val-tohandler">toHandler</a> : router -&gt; HttpServer.handler
  val <a href="#val-param">param</a> : route_ctx * string -&gt; string option
  val <a href="#val-queryparams">queryParams</a> : HttpTypes.request -&gt; (string * string) list
  val <a href="#val-cors">cors</a> : {<a href="#fld-cors.alloworigin">allowOrigin</a> : string, <a href="#fld-cors.allowmethods">allowMethods</a> : string list, <a href="#fld-cors.allowheaders">allowHeaders</a> : string list} -&gt; middleware
  val <a href="#val-compress">compress</a> : unit -&gt; middleware
  val <a href="#val-maxbodysize">maxBodySize</a> : int -&gt; middleware
  val <a href="#val-basicauth">basicAuth</a> : {<a href="#fld-basicauth.realm">realm</a> : string, <a href="#fld-basicauth.verify">verify</a> : {user : string, password : string} -&gt; bool} -&gt; middleware
  val <a href="#val-bearerauth">bearerAuth</a> : (string -&gt; bool) -&gt; middleware
  val <a href="#val-securityheaders">securityHeaders</a> : unit -&gt; middleware
  val <a href="#val-accesslog">accessLog</a> : ({<a href="#fld-accesslog.method">method</a> : string, <a href="#fld-accesslog.target">target</a> : string, <a href="#fld-accesslog.status">status</a> : int} -&gt; unit) -&gt; middleware
  val <a href="#val-recover">recover</a> : (exn -&gt; unit) -&gt; middleware
  val <a href="#val-staticdir">staticDir</a> : {<a href="#fld-staticdir.root">root</a> : string, <a href="#fld-staticdir.indexfile">indexFile</a> : string option} -&gt; route_handler
end
</pre>

### <a name="type-route_ctx"></a>`route_ctx`

```sml
type route_ctx = {
  req : HttpTypes.request,
  params : (string * string) list
}
```

Request context passed to route handlers containing matched path parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-route_ctx.req"></a>`req` | `HttpTypes.request` |  |
| <a name="fld-route_ctx.params"></a>`params` | `(string * string) list` |  |

### <a name="type-route_handler"></a>`route_handler`

```sml
type route_handler = route_ctx -> HttpTypes.response
```

Route handler receiving [`route_ctx`](#type-route_ctx) and returning a unified [`HttpTypes.response`](../sig/HTTP_TYPES.md#type-response).

### <a name="type-middleware"></a>`middleware`

```sml
type middleware = HttpServer.handler -> HttpServer.handler
```

Composable HTTP middleware transforming a [`HttpServer.handler`](../sig/HTTP_SERVER.md#type-handler).

### <a name="type-router"></a>`router`

```sml
type router
```

Immutable HTTP router configuration.

### <a name="val-empty"></a>`empty`

```sml
val empty : router
```

Empty router returning `404 Not Found` (or `405 Method Not Allowed` with `Allow` when a path matches another method).

### <a name="val-route"></a>`route`

```sml
val route : HttpTypes.method * string * route_handler -> router -> router
```

`route (method, pattern, handler) r` registers `handler` for `method` and path `pattern` (supporting `:param` segments and trailing `*wildcard`).

### <a name="val-get"></a>`get`

```sml
val get : string * route_handler -> router -> router
```

`get (pattern, handler) r` registers a `GET` route.

### <a name="val-post"></a>`post`

```sml
val post : string * route_handler -> router -> router
```

`post (pattern, handler) r` registers a `POST` route.

### <a name="val-put"></a>`put`

```sml
val put : string * route_handler -> router -> router
```

`put (pattern, handler) r` registers a `PUT` route.

### <a name="val-delete"></a>`delete`

```sml
val delete : string * route_handler -> router -> router
```

`delete (pattern, handler) r` registers a `DELETE` route.

### <a name="val-patch"></a>`patch`

```sml
val patch : string * route_handler -> router -> router
```

`patch (pattern, handler) r` registers a `PATCH` route.

### <a name="val-head"></a>`head`

```sml
val head : string * route_handler -> router -> router
```

`head (pattern, handler) r` registers a `HEAD` route.

### <a name="val-options"></a>`options`

```sml
val options : string * route_handler -> router -> router
```

`options (pattern, handler) r` registers an `OPTIONS` route.

### <a name="val-group"></a>`group`

```sml
val group : string * router -> router -> router
```

`group (prefix, subRouter) r` mounts all routes of `subRouter` beneath `prefix`.

### <a name="val-use"></a>`use`

```sml
val use : middleware -> router -> router
```

`use mw r` wraps `r` with middleware `mw`.

### <a name="val-tohandler"></a>`toHandler`

```sml
val toHandler : router -> HttpServer.handler
```

`toHandler r` compiles `r` into a unified [`HttpServer.handler`](../sig/HTTP_SERVER.md#type-handler) usable across HTTP/1.1, HTTP/2, and HTTP/3.

### <a name="val-param"></a>`param`

```sml
val param : route_ctx * string -> string option
```

`param (ctx, name)` looks up matched path parameter `name` in `ctx`.

### <a name="val-queryparams"></a>`queryParams`

```sml
val queryParams : HttpTypes.request -> (string * string) list
```

`queryParams req` parses the query string of `#target req` via [`HttpBody.parseQuery`](../sig/HTTP_BODY.md#val-parsequery).

## Built-In Middlewares

### <a name="val-cors"></a>`cors`

```sml
val cors : {allowOrigin : string, allowMethods : string list, allowHeaders : string list} -> middleware
```

`cors spec` adds CORS response headers and answers `OPTIONS` preflight requests.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cors.alloworigin"></a>`allowOrigin` | `string` |  |
| <a name="fld-cors.allowmethods"></a>`allowMethods` | `string list` |  |
| <a name="fld-cors.allowheaders"></a>`allowHeaders` | `string list` |  |

### <a name="val-compress"></a>`compress`

```sml
val compress : unit -> middleware
```

`compress ()` negotiates `Accept-Encoding` (`br`/`zstd`/`gzip`/`deflate`) and compresses response bodies `>= 64` bytes with `Vary: Accept-Encoding`.

### <a name="val-maxbodysize"></a>`maxBodySize`

```sml
val maxBodySize : int -> middleware
```

`maxBodySize limit` rejects requests whose known body length exceeds `limit` with `413 Content Too Large`.

### <a name="val-basicauth"></a>`basicAuth`

```sml
val basicAuth : {realm : string, verify : {user : string, password : string} -> bool} -> middleware
```

`basicAuth {realm, verify}` requires HTTP Basic authentication, replying `401 Unauthorized` with `WWW-Authenticate` on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basicauth.realm"></a>`realm` | `string` |  |
| <a name="fld-basicauth.verify"></a>`verify` | `{user : string, password : string} -> bool` |  |

### <a name="val-bearerauth"></a>`bearerAuth`

```sml
val bearerAuth : (string -> bool) -> middleware
```

`bearerAuth verify` requires HTTP Bearer token authentication, replying `401 Unauthorized` on failure.

### <a name="val-securityheaders"></a>`securityHeaders`

```sml
val securityHeaders : unit -> middleware
```

`securityHeaders ()` injects `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, and `Referrer-Policy: no-referrer`.

### <a name="val-accesslog"></a>`accessLog`

```sml
val accessLog : ({method : string, target : string, status : int} -> unit) -> middleware
```

`accessLog logFn` invokes `logFn` after every request with method, target, and response status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-accesslog.method"></a>`method` | `string` |  |
| <a name="fld-accesslog.target"></a>`target` | `string` |  |
| <a name="fld-accesslog.status"></a>`status` | `int` |  |

### <a name="val-recover"></a>`recover`

```sml
val recover : (exn -> unit) -> middleware
```

`recover onExn` catches uncaught handler exceptions, calls `onExn`, and returns `500 Internal Server Error`.

## Jail-Checked Static File Server

### <a name="val-staticdir"></a>`staticDir`

```sml
val staticDir : {root : string, indexFile : string option} -> route_handler
```

`staticDir {root, indexFile}` serves files safely jailed under `root` with MIME types, `ETag`/`304`, and `Range`/`206`/`416`.

Strictly rejects `..`, backslashes, and NUL bytes with `403 Forbidden`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-staticdir.root"></a>`root` | `string` |  |
| <a name="fld-staticdir.indexfile"></a>`indexFile` | `string option` |  |

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_BODY`](../sig/HTTP_BODY.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md), [`HTTP`](../sig/HTTP.md)

---

<sub>Generated by runedoc from lib/http/http\_router\_sig.sml; do not edit.</sub>
