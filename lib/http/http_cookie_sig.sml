(* RFC 6265bis HTTP `Set-Cookie` and `Cookie` codecs plus a scope-enforcing
   cookie jar (`Secure`, `Domain`, `Path`, `SameSite`, and expiration).

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_CLIENT` *)
signature HTTP_COOKIE =
sig
  (* RFC 6265bis `SameSite` attribute policy. *)
  datatype same_site = Strict | Lax | NoneSite

  (* Parsed HTTP cookie with attributes. *)
  type cookie = {
    name : string,
    value : string,
    domain : string option,
    hostOnly : bool,
    path : string option,
    expires : DateTime.instant option,
    maxAge : int option,
    secure : bool,
    httpOnly : bool,
    sameSite : same_site option
  }

  (* Mutable per-client cookie jar storing cookies across requests. *)
  type jar

  (* `parseSetCookie s` parses a `Set-Cookie` response header value into a `cookie`, returning `NONE` if malformed. *)
  val parseSetCookie : string -> cookie option

  (* `formatSetCookie c` formats `c` as an RFC 6265bis `Set-Cookie` response header value. *)
  val formatSetCookie : cookie -> string

  (* `parseCookieHeader s` parses a `Cookie` request header into `(name, value)` pairs.

     Example: `HttpCookie.parseCookieHeader "a=1; b=two" = [("a", "1"), ("b", "two")]` *)
  val parseCookieHeader : string -> (string * string) list

  (* `formatCookieHeader pairs` formats `(name, value)` pairs as a `Cookie` request header value.

     Example: `HttpCookie.formatCookieHeader [("a", "1"), ("b", "2")] = "a=1; b=2"` *)
  val formatCookieHeader : (string * string) list -> string

  (* `newJar ()` allocates an empty mutable cookie jar. *)
  val newJar : unit -> jar

  (* `store (jar, {requestUrl, now, setCookieHeaders})` parses `Set-Cookie` headers for `requestUrl` at `now` and updates `jar`, enforcing domain/suffix and expiry rules. *)
  val store : jar * {requestUrl : string, now : DateTime.instant, setCookieHeaders : string list} -> unit

  (* `cookiesForUrl (jar, {url, now})` returns all non-expired `(name, value)` pairs matching `url`'s scheme (`Secure`), host (`Domain`/`hostOnly`), and path. *)
  val cookiesForUrl : jar * {url : string, now : DateTime.instant} -> (string * string) list

  (* `clearExpired (jar, now)` evicts expired cookies from `jar`. *)
  val clearExpired : jar * DateTime.instant -> unit

  (* `allCookies jar` returns all currently stored cookies in `jar`. *)
  val allCookies : jar -> cookie list
end
