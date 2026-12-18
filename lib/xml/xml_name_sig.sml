(* XML character classes, names and expanded QNames for XML 1.0 (Fifth
   Edition), XML 1.1 (Second Edition) and Namespaces in XML 1.0 / 1.1.

   XML 1.0 Fifth Edition unified `NameStartChar` and `NameChar` with XML 1.1,
   so both versions share one 24-range name grammar while differing in `Char`
   and `RestrictedChar`.

   Area: XML and Web *)
signature XML_NAME =
sig
  (* XML specification version. *)
  datatype version = V1_0 | V1_1

  (* An Infoset / XDM expanded name retaining its lexical prefix.

     Two expanded names identify the same element or attribute when their
     `uri` and `localName` agree (`equalExpanded`). *)
  type qname = {
    uri : string option,
    localName : string,
    prefix : string option
  }

  (* The reserved namespace URI bound to the `xml` prefix.

     Example: `xmlNamespace = "http://www.w3.org/XML/1998/namespace"` *)
  val xmlNamespace : string

  (* The reserved namespace URI associated with the `xmlns` prefix.

     Example: `xmlnsNamespace = "http://www.w3.org/2000/xmlns/"` *)
  val xmlnsNamespace : string

  (* `isChar (v, cp)` is whether scalar value `cp` matches production `[2] Char`
     of version `v`.

     Example: `not (isChar (V1_0, 1)) andalso isChar (V1_1, 1) andalso not (isChar (V1_1, 0))` *)
  val isChar : version * int -> bool

  (* `isRestrictedChar (v, cp)` is whether `cp` is a `[2a] RestrictedChar`
     of version `v`.

     Always `false` in `V1_0`; in `V1_1`, C0 and C1 controls excluding TAB,
     LF, CR and NEL, which may appear only via character references.

     Example: `not (isRestrictedChar (V1_0, 0x80)) andalso isRestrictedChar (V1_1, 0x80) andalso not (isRestrictedChar (V1_1, 0x85))` *)
  val isRestrictedChar : version * int -> bool

  (* `isWhitespace cp` is whether `cp` matches XML `[3] S` (`#x20`, `#x9`,
     `#xD`, `#xA`).

     Example: `isWhitespace 0x20 andalso isWhitespace 0x09 andalso not (isWhitespace 0x0C)` *)
  val isWhitespace : int -> bool

  (* `isNameStartChar cp` is whether `cp` matches XML 1.0 5e / 1.1 2e
     `[4] NameStartChar`.

     Example: `isNameStartChar 0x3A andalso isNameStartChar 0x5F andalso not (isNameStartChar 0x30)` *)
  val isNameStartChar : int -> bool

  (* `isNameChar cp` is whether `cp` matches XML 1.0 5e / 1.1 2e `[4a] NameChar`.

     Example: `isNameChar 0x30 andalso isNameChar 0x2D andalso isNameChar 0xB7` *)
  val isNameChar : int -> bool

  (* `isName s` is whether UTF-8 string `s` matches XML `[5] Name`.

     Example: `isName "a:b-1" andalso not (isName "1abc") andalso not (isName "")` *)
  val isName : string -> bool

  (* `isNmtoken s` is whether UTF-8 string `s` matches XML `[7] Nmtoken`.

     Example: `isNmtoken "123-abc" andalso not (isNmtoken "")` *)
  val isNmtoken : string -> bool

  (* `isNCName s` is whether UTF-8 string `s` is a valid Namespaces `NCName`
     (a `Name` containing no `':'`).

     Example: `isNCName "item_1" andalso not (isNCName "p:item")` *)
  val isNCName : string -> bool

  (* `splitQName s` splits a valid Namespaces `QName` into
     `SOME (prefixOpt, localName)`, or returns `NONE` if `s` is not a valid
     `QName`.

     Example: `splitQName "svg:rect" = SOME (SOME "svg", "rect") andalso splitQName "rect" = SOME (NONE, "rect") andalso splitQName "a:b:c" = NONE` *)
  val splitQName : string -> (string option * string) option

  (* `equalExpanded (a, b)` is whether `a` and `b` have the same namespace URI
     and local name, ignoring `prefix`.

     Example: `equalExpanded ({uri = SOME "u", localName = "x", prefix = SOME "a"}, {uri = SOME "u", localName = "x", prefix = SOME "b"})` *)
  val equalExpanded : qname * qname -> bool

  (* `compareExpanded (a, b)` orders `a` and `b` by `(uri, localName)`,
     ignoring `prefix`. *)
  val compareExpanded : qname * qname -> order

  (* `qualifiedName q` is `"prefix:localName"` when `prefix = SOME p`, or
     `localName` when `prefix = NONE`.

     Example: `qualifiedName {uri = SOME "u", localName = "rect", prefix = SOME "svg"} = "svg:rect"` *)
  val qualifiedName : qname -> string
end
