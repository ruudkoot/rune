# signature URI

[URIs and IRIs](../README.md) &rsaquo; XML and Web &rsaquo; **URI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/uri/uri\_sig.sml](../../../../lib/uri/uri_sig.sml) |

## Synopsis

```sml
signature URI
structure Uri :> URI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Uri`](../str/Uri.md) |  | [lib/uri/uri.sml](../../../../lib/uri/uri.sml) |

Uniform Resource Identifiers (RFC 3986) and Internationalized Resource
Identifiers (RFC 3987): strict parsing, component inspection, relative
reference resolution and IRI-to-URI mapping.

[`parse`](#val-parse) validates the full generic grammar of RFC 3986 (ASCII URI
references) or RFC 3987 (UTF-8 IRI references, admitting `ucschar` in
authority, path, query and fragment and `iprivate` in query only).
[`resolve`](#val-resolve) implements RFC 3986 section 5.2 relative reference resolution
with dot-segment removal, as required by XML Base (`xml:base`) and
external entity `SYSTEM` identifier resolution.

## Contents

[Authority parsing and IDNA host conversions](#authority-parsing-and-idna-host-conversions)

## Interface

<pre>
signature URI =
sig
  datatype <a href="#type-syntax">syntax</a> = <a href="#con-rfc3986">Rfc3986</a> | <a href="#con-rfc3987">Rfc3987</a>
  eqtype <a href="#type-t">t</a>
  type <a href="#type-components">components</a> = {
    <a href="#fld-components.scheme">scheme</a> : string option,
    <a href="#fld-components.authority">authority</a> : string option,
    <a href="#fld-components.path">path</a> : string,
    <a href="#fld-components.query">query</a> : string option,
    <a href="#fld-components.fragment">fragment</a> : string option
  }
  exception <a href="#exn-invaliduri">InvalidUri</a> of int * string
  val <a href="#val-parse">parse</a> : syntax * string -&gt; t
  val <a href="#val-isvalid">isValid</a> : syntax * string -&gt; bool
  val <a href="#val-hasscheme">hasScheme</a> : t -&gt; bool
  val <a href="#val-isabsolute">isAbsolute</a> : t -&gt; bool
  val <a href="#val-components">components</a> : t -&gt; components
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-resolve">resolve</a> : {<a href="#fld-resolve.base">base</a> : t, <a href="#fld-resolve.reference">reference</a> : t} -&gt; t
  val <a href="#val-resolveschemeless">resolveSchemeless</a> : {<a href="#fld-resolveschemeless.base">base</a> : t, <a href="#fld-resolveschemeless.reference">reference</a> : t} -&gt; t
  val <a href="#val-relativize">relativize</a> : {<a href="#fld-relativize.base">base</a> : t, <a href="#fld-relativize.target">target</a> : t} -&gt; t
  val <a href="#val-iritouri">iriToUri</a> : t -&gt; t
  val <a href="#val-isunreserved">isUnreserved</a> : char -&gt; bool
  val <a href="#val-percentencode">percentEncode</a> : (char -&gt; bool) -&gt; string -&gt; string
  val <a href="#val-percentdecode">percentDecode</a> : string -&gt; string option
  val <a href="#val-encodeforuri">encodeForUri</a> : string -&gt; string
  val <a href="#val-escapehtmluri">escapeHtmlUri</a> : string -&gt; string
  datatype <a href="#type-host">host</a> =
      <a href="#con-regname">RegName</a> of string
    | <a href="#con-ipv4">IPv4</a> of string
    | <a href="#con-ipv6">IPv6</a> of string
    | <a href="#con-ipvfuture">IPvFuture</a> of string
  type <a href="#type-authority_parts">authority_parts</a> = {
    <a href="#fld-authority_parts.userinfo">userinfo</a> : string option,
    <a href="#fld-authority_parts.host">host</a> : host,
    <a href="#fld-authority_parts.port">port</a> : int option
  }
  val <a href="#val-parseauthority">parseAuthority</a> : syntax * string -&gt; authority_parts
  val <a href="#val-authority">authority</a> : t -&gt; authority_parts option
  val <a href="#val-iritoasciiuri">iriToAsciiUri</a> : t -&gt; t
  val <a href="#val-uritodisplayiri">uriToDisplayIri</a> : t -&gt; t
  val <a href="#val-normalizehost">normalizeHost</a> : string -&gt; string
end
</pre>

### <a name="type-syntax"></a>`syntax`

```sml
datatype syntax = Rfc3986 | Rfc3987
```

Grammar mode: RFC 3986 ASCII URI references or RFC 3987 UTF-8 IRI
references.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rfc3986"></a>`Rfc3986` |  |  |
| <a name="con-rfc3987"></a>`Rfc3987` |  |  |

### <a name="type-t"></a>`t`

```sml
eqtype t
```

A validated URI or IRI reference. Two values are equal when they have
the same source text and components.

### <a name="type-components"></a>`components`

```sml
type components = {
  scheme : string option,
  authority : string option,
  path : string,
  query : string option,
  fragment : string option
}
```

The five generic syntax components of RFC 3986 section 3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-components.scheme"></a>`scheme` | `string option` |  |
| <a name="fld-components.authority"></a>`authority` | `string option` |  |
| <a name="fld-components.path"></a>`path` | `string` |  |
| <a name="fld-components.query"></a>`query` | `string option` |  |
| <a name="fld-components.fragment"></a>`fragment` | `string option` |  |

### <a name="exn-invaliduri"></a>`InvalidUri`

```sml
exception InvalidUri of int * string
```

Raised by [`parse`](#val-parse) and [`resolve`](#val-resolve): the byte offset where validation failed
and a short diagnostic message.

### <a name="val-parse"></a>`parse`

```sml
val parse : syntax * string -> t
```

`parse (syntax, s)` validates and parses the URI or IRI reference `s`
according to `syntax`.

**Raises** [`InvalidUri`](#exn-invaliduri) if `s` violates the grammar of `syntax`.

**Example** `#scheme (components (parse (Rfc3986, "https://example.org/a?q=1#f"))) = SOME "https"`

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : syntax * string -> bool
```

`isValid (syntax, s)` is whether `s` is a valid reference under `syntax`.

**Example** `isValid (Rfc3986, "urn:example:animal:ferret:nose") andalso not (isValid (Rfc3986, "http://ex ample/"))`

### <a name="val-hasscheme"></a>`hasScheme`

```sml
val hasScheme : t -> bool
```

`hasScheme u` is whether `u` specifies a scheme component.

**Example** `hasScheme (parse (Rfc3986, "http://a/b#c")) andalso not (hasScheme (parse (Rfc3986, "/a/b")))`

### <a name="val-isabsolute"></a>`isAbsolute`

```sml
val isAbsolute : t -> bool
```

`isAbsolute u` is whether `u` is an absolute URI/IRI per RFC 3986
section 4.3 (has a scheme and no fragment).

**Example** `isAbsolute (parse (Rfc3986, "http://a/b")) andalso not (isAbsolute (parse (Rfc3986, "http://a/b#c")))`

### <a name="val-components"></a>`components`

```sml
val components : t -> components
```

`components u` returns the five RFC 3986 components of `u`.

**Example** `#path (components (parse (Rfc3986, "file:///tmp/a.xml"))) = "/tmp/a.xml"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString u` is the serialized text of `u`.

**Example** `toString (parse (Rfc3986, "http://a/b?c#d")) = "http://a/b?c#d"`

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : {base : t, reference : t} -> t
```

`resolve {base, reference}` resolves `reference` against `base` per
RFC 3986 section 5.2 (including dot-segment removal).

**Raises** [`InvalidUri`](#exn-invaliduri) if `base` has no scheme.

**Example** `toString (resolve {base = parse (Rfc3986, "http://a/b/c/d;p?q"), reference = parse (Rfc3986, "../g")}) = "http://a/b/g"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolve.base"></a>`base` | `t` |  |
| <a name="fld-resolve.reference"></a>`reference` | `t` |  |

### <a name="val-resolveschemeless"></a>`resolveSchemeless`

```sml
val resolveSchemeless : {base : t, reference : t} -> t
```

`resolveSchemeless {base, reference}` resolves `reference` against `base`
per RFC 3986 section 5.2, also permitting a schemeless `base` (such as a
relative `xml:base`).

**Example** `toString (resolveSchemeless {base = parse (Rfc3987, "sub/nested/file.xml"), reference = parse (Rfc3987, "../top.xml")}) = "sub/top.xml"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolveschemeless.base"></a>`base` | `t` |  |
| <a name="fld-resolveschemeless.reference"></a>`reference` | `t` |  |

### <a name="val-relativize"></a>`relativize`

```sml
val relativize : {base : t, target : t} -> t
```

`relativize {base, target}` computes a relative URI/IRI reference from
`base` to `target` when scheme and authority match, else returns `target`.

**Example** `toString (relativize {base = parse (Rfc3986, "http://a/b/c/d"), target = parse (Rfc3986, "http://a/b/e/f")}) = "../e/f"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relativize.base"></a>`base` | `t` |  |
| <a name="fld-relativize.target"></a>`target` | `t` |  |

### <a name="val-iritouri"></a>`iriToUri`

```sml
val iriToUri : t -> t
```

`iriToUri u` converts an IRI reference to an RFC 3986 ASCII URI
reference by percent-encoding every non-ASCII UTF-8 byte per RFC 3987
section 3.1.

**Example** `toString (iriToUri (parse (Rfc3987, "http://example.org/caf\195\169"))) = "http://example.org/caf%C3%A9"`

### <a name="val-isunreserved"></a>`isUnreserved`

```sml
val isUnreserved : char -> bool
```

`isUnreserved c` is `true` for RFC 3986 unreserved characters (`A-Z`, `a-z`, `0-9`, `-`, `.`, `_`, `~`).

**Example** `isUnreserved #"~" andalso not (isUnreserved #"/")`

### <a name="val-percentencode"></a>`percentEncode`

```sml
val percentEncode : (char -> bool) -> string -> string
```

`percentEncode keep s` percent-encodes every byte of `s` where `keep c` is `false` using uppercase `%HH`.

**Example** `percentEncode isUnreserved "a b" = "a%20b"`

### <a name="val-percentdecode"></a>`percentDecode`

```sml
val percentDecode : string -> string option
```

`percentDecode s` decodes `%HH` escapes in `s`, returning `NONE` on malformed escapes.

**Example** `percentDecode "caf%c3%a9" = SOME "caf\195\169" andalso percentDecode "%2" = NONE`

### <a name="val-encodeforuri"></a>`encodeForUri`

```sml
val encodeForUri : string -> string
```

`encodeForUri s` implements F&amp;O 3.1 `fn:encode-for-uri` (keeps RFC 3986 unreserved characters only).

**Example** `encodeForUri "100% organic" = "100%25%20organic"`

### <a name="val-escapehtmluri"></a>`escapeHtmlUri`

```sml
val escapeHtmlUri : string -> string
```

`escapeHtmlUri s` implements F&amp;O 3.1 `fn:escape-html-uri` (keeps printable ASCII `0x20..0x7E`).

**Example** `escapeHtmlUri "a b\195\169" = "a b%C3%A9"`

## Authority parsing and IDNA host conversions

### <a name="type-host"></a>`host`

```sml
datatype host =
    RegName of string
  | IPv4 of string
  | IPv6 of string
  | IPvFuture of string
```

Parsed RFC 3986 / RFC 3987 authority host kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-regname"></a>`RegName` | `string` |  |
| <a name="con-ipv4"></a>`IPv4` | `string` |  |
| <a name="con-ipv6"></a>`IPv6` | `string` |  |
| <a name="con-ipvfuture"></a>`IPvFuture` | `string` |  |

### <a name="type-authority_parts"></a>`authority_parts`

```sml
type authority_parts = {
  userinfo : string option,
  host : host,
  port : int option
}
```

Structured RFC 3986 section 3.2 authority components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-authority_parts.userinfo"></a>`userinfo` | `string option` |  |
| <a name="fld-authority_parts.host"></a>`host` | `host` |  |
| <a name="fld-authority_parts.port"></a>`port` | `int option` |  |

### <a name="val-parseauthority"></a>`parseAuthority`

```sml
val parseAuthority : syntax * string -> authority_parts
```

`parseAuthority (syntax, s)` parses a validated authority string into
its `userinfo`, [`host`](#type-host), and numeric `port` components.

**Raises** [`InvalidUri`](#exn-invaliduri) if `s` violates the authority grammar of `syntax`
or specifies a port outside `0..65535`.

**Example** `#host (parseAuthority (Rfc3986, "user@[::1]:8443")) = IPv6 "::1"`

### <a name="val-authority"></a>`authority`

```sml
val authority : t -> authority_parts option
```

`authority u` returns the parsed authority of `u`, or `NONE` if `u` has
no authority component.

**Raises** [`InvalidUri`](#exn-invaliduri) if the authority specifies a port outside `0..65535`.

**Example** `Option.map #port (authority (parse (Rfc3986, "https://example.org:8443/"))) = SOME (SOME 8443)`

### <a name="val-iritoasciiuri"></a>`iriToAsciiUri`

```sml
val iriToAsciiUri : t -> t
```

`iriToAsciiUri u` converts `u` to an RFC 3986 ASCII URI with IDNA host
conversion and RFC 3987 percent-encoding.

A non-empty [`RegName`](#con-regname) host is percent-decoded (when valid UTF-8) and
converted via UTS \#46 Nontransitional [`Idna.toAscii`](../../idna/sig/IDNA.md#val-toascii), IP literals and
ports are preserved, and non-ASCII bytes in userinfo, path, query, and
fragment are percent-encoded per RFC 3987 sections 3.1 and 3.2.

**Raises** [`InvalidUri`](#exn-invaliduri) if the [`RegName`](#con-regname) host is not a valid IDNA domain.

**Example** `toString (iriToAsciiUri (parse (Rfc3987, "https://B\195\188cher.de/caf\195\169"))) = "https://xn--bcher-kva.de/caf%C3%A9"`

### <a name="val-uritodisplayiri"></a>`uriToDisplayIri`

```sml
val uriToDisplayIri : t -> t
```

`uriToDisplayIri u` converts a URI's [`RegName`](#con-regname) host from Punycode to
safe Unicode for display using UTS \#39 homograph protection.

Suspicious labels fall back to Punycode while IP literals and all other
components remain intact.

**Example** `toString (uriToDisplayIri (parse (Rfc3986, "https://xn--bcher-kva.de/"))) = "https://b\195\188cher.de/"`

### <a name="val-normalizehost"></a>`normalizeHost`

```sml
val normalizeHost : string -> string
```

`normalizeHost s` normalizes a URI or IRI host string to canonical ASCII.

Lowercases IPv6 and IPvFuture literals, preserves IPv4, and converts a
non-empty [`RegName`](#con-regname) via UTS \#46 [`Idna.toAscii`](../../idna/sig/IDNA.md#val-toascii).

**Raises** [`InvalidUri`](#exn-invaliduri) if `s` is not a valid host or IDNA domain.

**Example** `normalizeHost "B\195\188cher.de" = "xn--bcher-kva.de" andalso normalizeHost "[2001:DB8::1]" = "[2001:db8::1]"`

---

<sub>Generated by runedoc from lib/uri/uri\_sig.sml; do not edit.</sub>
