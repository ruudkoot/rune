(* Uniform Resource Identifiers (RFC 3986) and Internationalized Resource
   Identifiers (RFC 3987): strict parsing, component inspection, relative
   reference resolution and IRI-to-URI mapping.

   `parse` validates the full generic grammar of RFC 3986 (ASCII URI
   references) or RFC 3987 (UTF-8 IRI references, admitting `ucschar` in
   authority, path, query and fragment and `iprivate` in query only).
   `resolve` implements RFC 3986 section 5.2 relative reference resolution
   with dot-segment removal, as required by XML Base (`xml:base`) and
   external entity `SYSTEM` identifier resolution.

   Area: Protocols *)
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
end
