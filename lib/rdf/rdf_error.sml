(* Structured errors for lib/rdf (docs/plans/lib/rdf.md, M2).

   Implements: RDF_ERROR *)
structure RdfError :> RDF_ERROR =
struct
  type pos = {line : int, col : int, offset : int}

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

  type error = {
    kind : kind,
    code : string,
    pos : pos option,
    message : string
  }

  exception Error of error

  fun fail (kind, code, message) =
    raise Error {kind = kind, code = code, pos = NONE, message = message}

  fun failAt (kind, code, pos, message) =
    raise Error {kind = kind, code = code, pos = pos, message = message}

  fun kindToString k =
    case k of
      SyntaxError => "syntax-error"
    | IriError => "iri-error"
    | LangTagError => "lang-tag-error"
    | DatatypeError => "datatypeIri-error"
    | XmlError => "xml-error"
    | JsonLdError => "jsonld-error"
    | CanonError => "canon-error"
    | SparqlError => "sparql-error"
    | ShaclError => "shacl-error"
    | ReasonError => "reason-error"
    | LimitExceeded => "limit-exceeded"
    | IoError => "io-error"

  fun toString ({code, pos, message, ...} : error) : string =
    let
      val loc =
        case pos of
          NONE => ""
        | SOME {line, col, ...} => " (line " ^ Int.toString line ^ ", col " ^ Int.toString col ^ ")"
    in
      "[" ^ code ^ "]" ^ loc ^ " " ^ message
    end
end
