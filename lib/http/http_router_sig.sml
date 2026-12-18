(* Composable HTTP router (`:param` and `*wildcard` paths, route groups),
   middleware chain (`cors`, `compress`, `maxBodySize`, `basicAuth`,
   `bearerAuth`, `securityHeaders`, `accessLog`, `recover`), and jail-checked
   static file server (`ETag`/`304`/`Range`/`206`).

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_BODY`, `HTTP_SERVER`, `HTTP` *)
signature HTTP_ROUTER =
sig
  (* Request context passed to route handlers containing matched path parameters. *)
  type route_ctx = {
    req : HttpTypes.request,
    params : (string * string) list
  }

  (* Route handler receiving `route_ctx` and returning a unified `HttpTypes.response`. *)
  type route_handler = route_ctx -> HttpTypes.response

  (* Composable HTTP middleware transforming a `HttpServer.handler`. *)
  type middleware = HttpServer.handler -> HttpServer.handler

  (* Immutable HTTP router configuration. *)
  type router

  (* Empty router returning `404 Not Found` (or `405 Method Not Allowed` with `Allow` when a path matches another method). *)
  val empty : router

  (* `route (method, pattern, handler) r` registers `handler` for `method` and path `pattern` (supporting `:param` segments and trailing `*wildcard`). *)
  val route : HttpTypes.method * string * route_handler -> router -> router

  (* `get (pattern, handler) r` registers a `GET` route. *)
  val get : string * route_handler -> router -> router

  (* `post (pattern, handler) r` registers a `POST` route. *)
  val post : string * route_handler -> router -> router

  (* `put (pattern, handler) r` registers a `PUT` route. *)
  val put : string * route_handler -> router -> router

  (* `delete (pattern, handler) r` registers a `DELETE` route. *)
  val delete : string * route_handler -> router -> router

  (* `patch (pattern, handler) r` registers a `PATCH` route. *)
  val patch : string * route_handler -> router -> router

  (* `head (pattern, handler) r` registers a `HEAD` route. *)
  val head : string * route_handler -> router -> router

  (* `options (pattern, handler) r` registers an `OPTIONS` route. *)
  val options : string * route_handler -> router -> router

  (* `group (prefix, subRouter) r` mounts all routes of `subRouter` beneath `prefix`. *)
  val group : string * router -> router -> router

  (* `use mw r` wraps `r` with middleware `mw`. *)
  val use : middleware -> router -> router

  (* `toHandler r` compiles `r` into a unified `HttpServer.handler` usable across HTTP/1.1, HTTP/2, and HTTP/3. *)
  val toHandler : router -> HttpServer.handler

  (* `param (ctx, name)` looks up matched path parameter `name` in `ctx`. *)
  val param : route_ctx * string -> string option

  (* `queryParams req` parses the query string of `#target req` via `HttpBody.parseQuery`. *)
  val queryParams : HttpTypes.request -> (string * string) list

  (* ---- Built-In Middlewares ---- *)

  (* `cors spec` adds CORS response headers and answers `OPTIONS` preflight requests. *)
  val cors : {allowOrigin : string, allowMethods : string list, allowHeaders : string list} -> middleware

  (* `compress ()` negotiates `Accept-Encoding` (`br`/`zstd`/`gzip`/`deflate`) and compresses response bodies `>= 64` bytes with `Vary: Accept-Encoding`. *)
  val compress : unit -> middleware

  (* `maxBodySize limit` rejects requests whose known body length exceeds `limit` with `413 Content Too Large`. *)
  val maxBodySize : int -> middleware

  (* `basicAuth {realm, verify}` requires HTTP Basic authentication, replying `401 Unauthorized` with `WWW-Authenticate` on failure. *)
  val basicAuth : {realm : string, verify : {user : string, password : string} -> bool} -> middleware

  (* `bearerAuth verify` requires HTTP Bearer token authentication, replying `401 Unauthorized` on failure. *)
  val bearerAuth : (string -> bool) -> middleware

  (* `securityHeaders ()` injects `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, and `Referrer-Policy: no-referrer`. *)
  val securityHeaders : unit -> middleware

  (* `accessLog logFn` invokes `logFn` after every request with method, target, and response status. *)
  val accessLog : ({method : string, target : string, status : int} -> unit) -> middleware

  (* `recover onExn` catches uncaught handler exceptions, calls `onExn`, and returns `500 Internal Server Error`. *)
  val recover : (exn -> unit) -> middleware

  (* ---- Jail-Checked Static File Server ---- *)

  (* `staticDir {root, indexFile}` serves files safely jailed under `root` with MIME types, `ETag`/`304`, and `Range`/`206`/`416`.

     Strictly rejects `..`, backslashes, and NUL bytes with `403 Forbidden`. *)
  val staticDir : {root : string, indexFile : string option} -> route_handler
end
