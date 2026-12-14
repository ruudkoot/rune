(* OASIS TR 9401:1997 (SGML Open Catalog) parser and resolver, ISO 8879
   Clause 10.2.2 Formal Public Identifier (FPI) parser/validator, and offline
   ISO 8879 entity-set bridge over `lib/entities`.

   Area: XML and Web *)
signature SGML_CATALOG =
sig
  (* Owner identifier class of a Formal Public Identifier (ISO 8879 10.2.2). *)
  datatype owner_kind = IsoOwner | RegisteredOwner | UnregisteredOwner

  (* Parsed Formal Public Identifier components. *)
  type fpi = {
    ownerKind : owner_kind,
    ownerId : string,
    textClass : string,
    unavailable : bool,
    description : string,
    language : string,
    displayVersion : string option
  }

  (* `parseFpi s` validates and splits `s` per ISO 8879 Clause 10.2.2, or
     returns `NONE` if `s` is not a valid Formal Public Identifier.

     Example: `isSome (SgmlCatalog.parseFpi "-//W3C//DTD HTML 4.01//EN")` *)
  val parseFpi : string -> fpi option

  (* `normalizePublicId s` collapses ASCII whitespace runs and trims `s` per
     OASIS TR 9401 Clause 5.1.

     Example: `SgmlCatalog.normalizePublicId "  -//W3C//DTD\n  HTML  4.01//EN " = "-//W3C//DTD HTML 4.01//EN"` *)
  val normalizePublicId : string -> string

  (* `formatFpi f` formats `f` back into canonical FPI string form. *)
  val formatFpi : fpi -> string

  (* A single OASIS TR 9401:1997 catalog entry. *)
  datatype entry =
      Public of string * string
    | System of string * string
    | Entity of string * string
    | Doctype of string * string
    | Linktype of string * string
    | Notation of string * string
    | SgmlDecl of string
    | DtdDecl of string * string
    | Document of string
    | Catalog of string
    | Delegate of string * string
    | Base of string
    | Override of bool

  (* An immutable parsed SGML Open Catalog. *)
  type catalog

  (* The empty catalog with no entries. *)
  val empty : catalog

  (* `parse {baseUri} text` parses an OASIS TR 9401 catalog from `text`. *)
  val parse : {baseUri : string option} -> string -> catalog

  (* `parseFile path` reads and parses an OASIS TR 9401 catalog file (following
     nested `CATALOG` entries safely up to cycle/depth bounds). *)
  val parseFile : string -> catalog

  (* `merge cats` combines `cats` in search priority order. *)
  val merge : catalog list -> catalog

  (* `entries cat` lists the parsed entries of `cat` in document order. *)
  val entries : catalog -> entry list

  (* Kind of catalog query. *)
  datatype lookup_kind =
      LookupPublic of string
    | LookupSystem of string
    | LookupEntity of string
    | LookupDoctype of string
    | LookupLinktype of string
    | LookupNotation of string
    | LookupSgmlDecl
    | LookupDtdDecl of string
    | LookupDocument

  (* `resolve cat q` resolves `q` according to OASIS TR 9401 precedence,
     `OVERRIDE`, `BASE`, and `DELEGATE` rules. *)
  val resolve : catalog -> {
    publicId : string option,
    systemId : string option,
    kind : lookup_kind
  } -> string option

  (* `resolveIsoEntities pubId` matches an ISO 8879 / W3C character entity
     public identifier to an offline `lib/entities` set.

     Example: `SgmlCatalog.resolveIsoEntities "ISO 8879:1986//ENTITIES Added Latin 1//EN" = SOME Entities.IsoLat1` *)
  val resolveIsoEntities : string -> Entities.set option
end
