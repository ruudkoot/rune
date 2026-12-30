# signature HTTP_COOKIE

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_COOKIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_cookie\_sig.sml](../../../../lib/http/http_cookie_sig.sml) |

## Synopsis

```sml
signature HTTP_COOKIE
structure HttpCookie :> HTTP_COOKIE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpCookie`](../str/HttpCookie.md) | HttpCookie: RFC 6265bis Set-Cookie / Cookie codecs and Secure/Domain/Path/ SameSite/\_\_Host-/\_\_Secure- cookie jar (docs/plans/lib/http.md, M4). | [lib/http/http\_cookie.sml](../../../../lib/http/http_cookie.sml) |

RFC 6265bis HTTP `Set-Cookie` and `Cookie` codecs plus a scope-enforcing
cookie jar (`Secure`, [`Domain`](../../basis/sig/GENERAL.md#exn-domain), `Path`, `SameSite`, and expiration).

## Interface

<pre>
signature HTTP_COOKIE =
sig
  datatype <a href="#type-same_site">same_site</a> = <a href="#con-strict">Strict</a> | <a href="#con-lax">Lax</a> | <a href="#con-nonesite">NoneSite</a>
  type <a href="#type-cookie">cookie</a> = {
    <a href="#fld-cookie.name">name</a> : string,
    <a href="#fld-cookie.value">value</a> : string,
    <a href="#fld-cookie.domain">domain</a> : string option,
    <a href="#fld-cookie.hostonly">hostOnly</a> : bool,
    <a href="#fld-cookie.path">path</a> : string option,
    <a href="#fld-cookie.expires">expires</a> : DateTime.instant option,
    <a href="#fld-cookie.maxage">maxAge</a> : int option,
    <a href="#fld-cookie.secure">secure</a> : bool,
    <a href="#fld-cookie.httponly">httpOnly</a> : bool,
    <a href="#fld-cookie.samesite">sameSite</a> : same_site option
  }
  type <a href="#type-jar">jar</a>
  val <a href="#val-parsesetcookie">parseSetCookie</a> : string -&gt; cookie option
  val <a href="#val-formatsetcookie">formatSetCookie</a> : cookie -&gt; string
  val <a href="#val-parsecookieheader">parseCookieHeader</a> : string -&gt; (string * string) list
  val <a href="#val-formatcookieheader">formatCookieHeader</a> : (string * string) list -&gt; string
  val <a href="#val-newjar">newJar</a> : unit -&gt; jar
  val <a href="#val-store">store</a> : jar * {<a href="#fld-store.requesturl">requestUrl</a> : string, <a href="#fld-store.now">now</a> : DateTime.instant, <a href="#fld-store.setcookieheaders">setCookieHeaders</a> : string list} -&gt; unit
  val <a href="#val-cookiesforurl">cookiesForUrl</a> : jar * {<a href="#fld-cookiesforurl.url">url</a> : string, <a href="#fld-cookiesforurl.now">now</a> : DateTime.instant} -&gt; (string * string) list
  val <a href="#val-clearexpired">clearExpired</a> : jar * DateTime.instant -&gt; unit
  val <a href="#val-allcookies">allCookies</a> : jar -&gt; cookie list
end
</pre>

### <a name="type-same_site"></a>`same_site`

```sml
datatype same_site = Strict | Lax | NoneSite
```

RFC 6265bis `SameSite` attribute policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-lax"></a>`Lax` |  |  |
| <a name="con-nonesite"></a>`NoneSite` |  |  |

### <a name="type-cookie"></a>`cookie`

```sml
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
```

Parsed HTTP cookie with attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cookie.name"></a>`name` | `string` |  |
| <a name="fld-cookie.value"></a>`value` | `string` |  |
| <a name="fld-cookie.domain"></a>`domain` | `string option` |  |
| <a name="fld-cookie.hostonly"></a>`hostOnly` | `bool` |  |
| <a name="fld-cookie.path"></a>`path` | `string option` |  |
| <a name="fld-cookie.expires"></a>`expires` | `DateTime.instant option` |  |
| <a name="fld-cookie.maxage"></a>`maxAge` | `int option` |  |
| <a name="fld-cookie.secure"></a>`secure` | `bool` |  |
| <a name="fld-cookie.httponly"></a>`httpOnly` | `bool` |  |
| <a name="fld-cookie.samesite"></a>`sameSite` | `same_site option` |  |

### <a name="type-jar"></a>`jar`

```sml
type jar
```

Mutable per-client cookie jar storing cookies across requests.

### <a name="val-parsesetcookie"></a>`parseSetCookie`

```sml
val parseSetCookie : string -> cookie option
```

`parseSetCookie s` parses a `Set-Cookie` response header value into a [`cookie`](#type-cookie), returning [`NONE`](../../net/sig/NET_DEADLINE.md#val-never) if malformed.

### <a name="val-formatsetcookie"></a>`formatSetCookie`

```sml
val formatSetCookie : cookie -> string
```

`formatSetCookie c` formats `c` as an RFC 6265bis `Set-Cookie` response header value.

### <a name="val-parsecookieheader"></a>`parseCookieHeader`

```sml
val parseCookieHeader : string -> (string * string) list
```

`parseCookieHeader s` parses a `Cookie` request header into `(name, value)` pairs.

**Example** `HttpCookie.parseCookieHeader "a=1; b=two" = [("a", "1"), ("b", "two")]`

### <a name="val-formatcookieheader"></a>`formatCookieHeader`

```sml
val formatCookieHeader : (string * string) list -> string
```

`formatCookieHeader pairs` formats `(name, value)` pairs as a `Cookie` request header value.

**Example** `HttpCookie.formatCookieHeader [("a", "1"), ("b", "2")] = "a=1; b=2"`

### <a name="val-newjar"></a>`newJar`

```sml
val newJar : unit -> jar
```

`newJar ()` allocates an empty mutable cookie jar.

### <a name="val-store"></a>`store`

```sml
val store : jar * {requestUrl : string, now : DateTime.instant, setCookieHeaders : string list} -> unit
```

`store (jar, {requestUrl, now, setCookieHeaders})` parses `Set-Cookie` headers for `requestUrl` at `now` and updates `jar`, enforcing domain/suffix and expiry rules.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-store.requesturl"></a>`requestUrl` | `string` |  |
| <a name="fld-store.now"></a>`now` | `DateTime.instant` |  |
| <a name="fld-store.setcookieheaders"></a>`setCookieHeaders` | `string list` |  |

### <a name="val-cookiesforurl"></a>`cookiesForUrl`

```sml
val cookiesForUrl : jar * {url : string, now : DateTime.instant} -> (string * string) list
```

`cookiesForUrl (jar, {url, now})` returns all non-expired `(name, value)` pairs matching `url`'s scheme (`Secure`), host ([`Domain`](../../basis/sig/GENERAL.md#exn-domain)/`hostOnly`), and path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cookiesforurl.url"></a>`url` | `string` |  |
| <a name="fld-cookiesforurl.now"></a>`now` | `DateTime.instant` |  |

### <a name="val-clearexpired"></a>`clearExpired`

```sml
val clearExpired : jar * DateTime.instant -> unit
```

`clearExpired (jar, now)` evicts expired cookies from `jar`.

### <a name="val-allcookies"></a>`allCookies`

```sml
val allCookies : jar -> cookie list
```

`allCookies jar` returns all currently stored cookies in `jar`.

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md)

---

<sub>Generated by runedoc from lib/http/http\_cookie\_sig.sml; do not edit.</sub>
