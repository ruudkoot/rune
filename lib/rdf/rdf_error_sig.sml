(* Structured error kinds, source positions, and exception helpers for `lib/rdf`.

   Area: XML and Web

   See also: `RDF_LIMITS`, `RDF_TERM` *)
signature RDF_ERROR =
sig
  (* Source position (1-based line and column, 0-based byte offset). *)
  type pos = {
    line : int,
    col : int,
    offset : int
  }

  (* Category of an RDF processing error. *)
  datatype kind =
      SyntaxError
    | IriError
    | LangTagError
    | DatatypeError
    | XmlError
    | JsonLdError
    | CanonError
    | SparqlError
    | ShaclError
    | ReasonError
    | LimitExceeded
    | IoError

  (* Detailed error record carried by `Error`. *)
  type error = {
    kind : kind,
    code : string,
    pos : pos option,
    message : string
  }

  (* Raised on any RDF parse, validation, canonicalization, query, or limit failure. *)
  exception Error of error

  (* `fail (kind, code, msg)` raises `Error` with `pos = NONE`. *)
  val fail : kind * string * string -> 'a

  (* `failAt (kind, code, pos, msg)` raises `Error` with explicit source position `pos`. *)
  val failAt : kind * string * pos option * string -> 'a

  (* `kindToString k` returns a short lowercase name for error kind `k`.

     Example: `RdfError.kindToString RdfError.SyntaxError = "syntax-error"` *)
  val kindToString : kind -> string

  (* `toString e` formats `e` as a concise single-line diagnostic string.

     Example: `RdfError.toString {kind = RdfError.IriError, code = "RDF-IRI-001", pos = NONE, message = "bad iri"} = "[RDF-IRI-001] bad iri"` *)
  val toString : error -> string
end
