(* Ergonomic one-shot HTTP/1.1, HTTP/2, HTTP/3, and HTTPS client and server
   facade.

   Area: Networking and protocols

   See also: `HTTP_CLIENT`, `HTTP_SERVER`, `HTTP_ROUTER`, `HTTP_TYPES` *)
signature HTTP =
sig
  (* `get url` sends an HTTP(S) `GET` request using default client settings. *)
  val get : string -> HttpTypes.response

  (* `head url` sends an HTTP(S) `HEAD` request using default client settings. *)
  val head : string -> HttpTypes.response

  (* `delete url` sends an HTTP(S) `DELETE` request using default client settings. *)
  val delete : string -> HttpTypes.response

  (* `post {url, contentType, body}` sends an HTTP(S) `POST` request using default client settings. *)
  val post : {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response

  (* `put {url, contentType, body}` sends an HTTP(S) `PUT` request using default client settings. *)
  val put : {url : string, contentType : string, body : HttpTypes.body} -> HttpTypes.response

  (* `request req` executes an arbitrary `HttpTypes.request` using default client settings. *)
  val request : HttpTypes.request -> HttpTypes.response

  (* `serve {addr, handler}` runs a blocking cleartext HTTP/1.1 + `h2c` server on `addr` until interrupted. *)
  val serve : {addr : SockAddr.t, handler : HttpServer.handler} -> unit

  (* `serveTls {addr, tls, handler}` runs a blocking HTTPS (HTTP/1.1 + HTTP/2) server on `addr` until interrupted. *)
  val serveTls : {addr : SockAddr.t, tls : TlsConfig.server_config, handler : HttpServer.handler} -> unit

  (* `serveAll {addr, tls, handler}` runs a blocking dual-stack HTTPS (TCP HTTP/1.1 + HTTP/2) + HTTP/3 (UDP QUIC) server on `addr` with automatic `Alt-Svc`. *)
  val serveAll : {addr : SockAddr.t, tls : TlsConfig.server_config, handler : HttpServer.handler} -> unit
end
