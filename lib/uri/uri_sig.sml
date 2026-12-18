(* Uniform Resource Identifiers (RFC 3986) and Internationalized Resource
   Identifiers (RFC 3987): strict parsing, component inspection, relative
   reference resolution and IRI-to-URI mapping.

   `parse` validates the full generic grammar of RFC 3986 (ASCII URI
   references) or RFC 3987 (UTF-8 IRI references, admitting `ucschar` in
   authority, path, query and fragment and `iprivate` in query only).
   `resolve` implements RFC 3986 section 5.2 relative reference resolution
   with dot-segment removal, as required by XML Base (`xml:base`) and
   external entity `SYSTEM` identifier resolution.

   Area: XML and Web *)
signature URI =
sig
  (* Grammar mode: RFC 3986 ASCII URI references or RFC 3987 UTF-8 IRI
     references. *)
  datatype syntax = Rfc3986 | Rfc3987

  (* A validated URI or IRI reference. Two values are equal when they have
     the same source text and components. *)
  eqtype t

  (* The five generic syntax components of RFC 3986 section 3. *)
  type components = {
    scheme : string option,
    authority : string option,
    path : string,
    query : string option,
    fragment : string option
  }

  (* Raised by `parse` and `resolve`: the byte offset where validation failed
     and a short diagnostic message. *)
  exception InvalidUri of int * string

  (* `parse (syntax, s)` validates and parses the URI or IRI reference `s`
     according to `syntax`.

     Raises: `InvalidUri` if `s` violates the grammar of `syntax`.

     Example: `#scheme (components (parse (Rfc3986, "https://example.org/a?q=1#f"))) = SOME "https"` *)
  val parse : syntax * string -> t

  (* `isValid (syntax, s)` is whether `s` is a valid reference under `syntax`.

     Example: `isValid (Rfc3986, "urn:example:animal:ferret:nose") andalso not (isValid (Rfc3986, "http://ex ample/"))` *)
  val isValid : syntax * string -> bool

  (* `hasScheme u` is whether `u` specifies a scheme component.

     Example: `hasScheme (parse (Rfc3986, "http://a/b#c")) andalso not (hasScheme (parse (Rfc3986, "/a/b")))` *)
  val hasScheme : t -> bool

  (* `isAbsolute u` is whether `u` is an absolute URI/IRI per RFC 3986
     section 4.3 (has a scheme and no fragment).

     Example: `isAbsolute (parse (Rfc3986, "http://a/b")) andalso not (isAbsolute (parse (Rfc3986, "http://a/b#c")))` *)
  val isAbsolute : t -> bool

  (* `components u` returns the five RFC 3986 components of `u`.

     Example: `#path (components (parse (Rfc3986, "file:///tmp/a.xml"))) = "/tmp/a.xml"` *)
  val components : t -> components

  (* `toString u` is the serialized text of `u`.

     Example: `toString (parse (Rfc3986, "http://a/b?c#d")) = "http://a/b?c#d"` *)
  val toString : t -> string

  (* `resolve {base, reference}` resolves `reference` against `base` per
     RFC 3986 section 5.2 (including dot-segment removal).

     Raises: `InvalidUri` if `base` has no scheme.

     Example: `toString (resolve {base = parse (Rfc3986, "http://a/b/c/d;p?q"), reference = parse (Rfc3986, "../g")}) = "http://a/b/g"` *)
  val resolve : {base : t, reference : t} -> t

  (* `resolveSchemeless {base, reference}` resolves `reference` against `base`
     per RFC 3986 section 5.2, also permitting a schemeless `base` (such as a
     relative `xml:base`).

     Example: `toString (resolveSchemeless {base = parse (Rfc3987, "sub/nested/file.xml"), reference = parse (Rfc3987, "../top.xml")}) = "sub/top.xml"` *)
  val resolveSchemeless : {base : t, reference : t} -> t

  (* `relativize {base, target}` computes a relative URI/IRI reference from
     `base` to `target` when scheme and authority match, else returns `target`.

     Example: `toString (relativize {base = parse (Rfc3986, "http://a/b/c/d"), target = parse (Rfc3986, "http://a/b/e/f")}) = "../e/f"` *)
  val relativize : {base : t, target : t} -> t

  (* `iriToUri u` converts an IRI reference to an RFC 3986 ASCII URI
     reference by percent-encoding every non-ASCII UTF-8 byte per RFC 3987
     section 3.1.

     Example: `toString (iriToUri (parse (Rfc3987, "http://example.org/caf\195\169"))) = "http://example.org/caf%C3%A9"` *)
  val iriToUri : t -> t

  (* `isUnreserved c` is `true` for RFC 3986 unreserved characters (`A-Z`, `a-z`, `0-9`, `-`, `.`, `_`, `~`).

     Example: `isUnreserved #"~" andalso not (isUnreserved #"/")` *)
  val isUnreserved : char -> bool

  (* `percentEncode keep s` percent-encodes every byte of `s` where `keep c` is `false` using uppercase `%HH`.

     Example: `percentEncode isUnreserved "a b" = "a%20b"` *)
  val percentEncode : (char -> bool) -> string -> string

  (* `percentDecode s` decodes `%HH` escapes in `s`, returning `NONE` on malformed escapes.

     Example: `percentDecode "caf%c3%a9" = SOME "caf\195\169" andalso percentDecode "%2" = NONE` *)
  val percentDecode : string -> string option

  (* `encodeForUri s` implements F&O 3.1 `fn:encode-for-uri` (keeps RFC 3986 unreserved characters only).

     Example: `encodeForUri "100% organic" = "100%25%20organic"` *)
  val encodeForUri : string -> string

  (* `escapeHtmlUri s` implements F&O 3.1 `fn:escape-html-uri` (keeps printable ASCII `0x20..0x7E`).

     Example: `escapeHtmlUri "a b\195\169" = "a b%C3%A9"` *)
  val escapeHtmlUri : string -> string

  (* ---- Authority parsing and IDNA host conversions ---- *)

  (* Parsed RFC 3986 / RFC 3987 authority host kind. *)
  datatype host =
      RegName of string
    | IPv4 of string
    | IPv6 of string
    | IPvFuture of string

  (* Structured RFC 3986 section 3.2 authority components. *)
  type authority_parts = {
    userinfo : string option,
    host : host,
    port : int option
  }

  (* `parseAuthority (syntax, s)` parses a validated authority string into
     its `userinfo`, `host`, and numeric `port` components.

     Raises: `InvalidUri` if `s` violates the authority grammar of `syntax`
     or specifies a port outside `0..65535`.

     Example: `#host (parseAuthority (Rfc3986, "user@[::1]:8443")) = IPv6 "::1"` *)
  val parseAuthority : syntax * string -> authority_parts

  (* `authority u` returns the parsed authority of `u`, or `NONE` if `u` has
     no authority component.

     Raises: `InvalidUri` if the authority specifies a port outside `0..65535`.

     Example: `Option.map #port (authority (parse (Rfc3986, "https://example.org:8443/"))) = SOME (SOME 8443)` *)
  val authority : t -> authority_parts option

  (* `iriToAsciiUri u` converts `u` to an RFC 3986 ASCII URI with IDNA host
     conversion and RFC 3987 percent-encoding.

     A non-empty `RegName` host is percent-decoded (when valid UTF-8) and
     converted via UTS #46 Nontransitional `Idna.toAscii`, IP literals and
     ports are preserved, and non-ASCII bytes in userinfo, path, query, and
     fragment are percent-encoded per RFC 3987 sections 3.1 and 3.2.

     Raises: `InvalidUri` if the `RegName` host is not a valid IDNA domain.

     Example: `toString (iriToAsciiUri (parse (Rfc3987, "https://B\195\188cher.de/caf\195\169"))) = "https://xn--bcher-kva.de/caf%C3%A9"` *)
  val iriToAsciiUri : t -> t

  (* `uriToDisplayIri u` converts a URI's `RegName` host from Punycode to
     safe Unicode for display using UTS #39 homograph protection.

     Suspicious labels fall back to Punycode while IP literals and all other
     components remain intact.

     Example: `toString (uriToDisplayIri (parse (Rfc3986, "https://xn--bcher-kva.de/"))) = "https://b\195\188cher.de/"` *)
  val uriToDisplayIri : t -> t

  (* `normalizeHost s` normalizes a URI or IRI host string to canonical ASCII.

     Lowercases IPv6 and IPvFuture literals, preserves IPv4, and converts a
     non-empty `RegName` via UTS #46 `Idna.toAscii`.

     Raises: `InvalidUri` if `s` is not a valid host or IDNA domain.

     Example: `normalizeHost "B\195\188cher.de" = "xn--bcher-kva.de" andalso normalizeHost "[2001:DB8::1]" = "[2001:db8::1]"` *)
  val normalizeHost : string -> string
end
