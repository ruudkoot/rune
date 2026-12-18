(* Immutable W3C RDF 1.1 and RDF 1.2 terms, triples, quads, XSD 1.1 literal
   validation/value-equality over `XdmAtomic` & `XsdDatatypes`, and
   `.well-known/genid/` Skolemization.

   Area: XML and Web

   See also: `RDF_VOCAB`, `RDF_GRAPH`, `RDF_CANON`, `XDM_ATOMIC` *)
signature RDF_TERM =
sig
  (* RDF specification version profile controlling RDF 1.2 triple terms and
     directional language-tagged strings. *)
  datatype profile =
      Rdf1_1
    | Rdf1_2

  (* Base text direction for RDF 1.2 directional language-tagged strings
     (`rdf:dirLangString`). *)
  datatype direction =
      Ltr
    | Rtl

  (* An RDF 1.1 / 1.2 literal carrying lexical form, datatypeIri IRI, optional
     BCP 47 language tag, and optional RDF 1.2 base direction. *)
  type literal = {
    lex : string,
    datatypeIri : string,
    lang : string option,
    dir : direction option
  }

  (* An RDF 1.1 / 1.2 term: IRI, Blank node, Literal, or RDF 1.2 Triple Term
     `TripleTerm (s, p, obj)`. Admits polymorphic equality (`=`). *)
  datatype term =
      Iri of string
    | Blank of string
    | Literal of literal
    | TripleTerm of term * term * term

  (* An RDF triple `(subject, predicate, object)`. *)
  type triple = {
    s : term,
    p : term,
    obj : term
  }

  (* Graph label of an RDF quad: the unnamed default graph or a named graph
     (IRI or Blank node). *)
  datatype graph_name =
      DefaultGraph
    | NamedGraph of term

  (* An RDF quad `(subject, predicate, object, graph)`. *)
  type quad = {
    s : term,
    p : term,
    obj : term,
    g : graph_name
  }

  (* ---- Constructors & Validation ---- *)

  (* `isValidIri s` returns `true` iff `s` is a valid RFC 3987 absolute/fragment IRI with a scheme.

     Example: `RdfTerm.isValidIri "https://example.org/a#b" andalso not (RdfTerm.isValidIri "relative/path")` *)
  val isValidIri : string -> bool

  (* `iri s` validates `s` as an RFC 3987 IRI with a scheme and returns `Iri s`.

     Raises: `RdfError.Error` (`IriError`) if `s` is not a valid IRI. *)
  val iri : string -> term

  (* `resolveIri {base, refIri}` resolves `refIri` against `base` per RFC 3986/3987.

     Raises: `RdfError.Error` (`IriError`) on invalid base or reference IRI. *)
  val resolveIri : {base : string, refIri : string} -> string

  (* `blank id` constructs `Blank id` after checking `id` is non-empty.

     Raises: `RdfError.Error` (`SyntaxError`) if `id` is empty. *)
  val blank : string -> term

  (* `stringLit s` constructs an `xsd:string` literal. *)
  val stringLit : string -> term

  (* `langLit (s, tag)` constructs an `rdf:langString` literal after validating `tag` with `Bcp47`.

     Raises: `RdfError.Error` (`LangTagError`) if `tag` is not a valid BCP 47 tag. *)
  val langLit : string * string -> term

  (* `dirLangLit (s, tag, dir)` constructs an RDF 1.2 `rdf:dirLangString` literal.

     Raises: `RdfError.Error` (`LangTagError`) if `tag` is not a valid BCP 47 tag. *)
  val dirLangLit : string * string * direction -> term

  (* `typedLit (lex, datatypeIri)` constructs a typed literal with validated `datatypeIri`.

     Raises: `RdfError.Error` (`IriError` or `DatatypeError`) on invalid IRI or `rdf:langString`/`rdf:dirLangString` without tag. *)
  val typedLit : string * string -> term

  (* `intLit n` constructs an `xsd:integer` literal. *)
  val intLit : IntInf.int -> term

  (* `decimalLit s` constructs an `xsd:decimal` literal. *)
  val decimalLit : string -> term

  (* `doubleLit x` constructs an `xsd:double` literal. *)
  val doubleLit : real -> term

  (* `boolLit b` constructs an `xsd:boolean` literal. *)
  val boolLit : bool -> term

  (* `xmlLit xmlFragment` constructs an `rdf:XMLLiteral` literal. *)
  val xmlLit : string -> term

  (* `jsonLit v` constructs an `rdf:JSON` literal canonicalized via RFC 8785 JCS (`Json.encodeCanonical`). *)
  val jsonLit : Json.value -> term

  (* `tripleTerm {s, p, obj}` constructs an RDF 1.2 `TripleTerm (s, p, obj)`. *)
  val tripleTerm : triple -> term

  (* `isWellFormedTriple {profile, generalized} t` checks whether `t` satisfies RDF 1.1/1.2 (or Generalized RDF) position rules.

     Example: `RdfTerm.isWellFormedTriple {profile = RdfTerm.Rdf1_1, generalized = false} {s = RdfTerm.Iri "http://a/s", p = RdfTerm.Iri "http://a/p", obj = RdfTerm.stringLit "hi"}` *)
  val isWellFormedTriple : {profile : profile, generalized : bool} -> triple -> bool

  (* `isWellFormedQuad {profile, generalized} q` checks whether `q` satisfies RDF 1.1/1.2 (or Generalized RDF) quad rules. *)
  val isWellFormedQuad : {profile : profile, generalized : bool} -> quad -> bool

  (* ---- XSD 1.1 & RDF Datatype Semantics ---- *)

  (* `isWellTypedLiteral lit` checks whether `lit` is valid in its datatype's lexical space.

     Validates XSD 1.1 built-in datatypes via `XdmAtomic`/`XsdDatatypes`, plus
     `rdf:JSON`, `rdf:XMLLiteral`, `rdf:langString`, and `rdf:dirLangString`.

     Example: `RdfTerm.isWellTypedLiteral {lex = "42", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE} andalso not (RdfTerm.isWellTypedLiteral {lex = "abc", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE})` *)
  val isWellTypedLiteral : literal -> bool

  (* `canonicalizeLiteral lit` maps `lit` to its canonical lexical representation.

     Applies `XdmAtomic.canonicalString` for XSD 1.1 types, RFC 8785 JCS for
     `rdf:JSON`, and lowercase BCP 47 tags for language-tagged strings. *)
  val canonicalizeLiteral : literal -> literal

  (* `literalToAtomic lit` converts an XSD 1.1 literal into an `XdmAtomic.atomic`, or `NONE` if not a recognized well-typed XSD datatype. *)
  val literalToAtomic : literal -> XdmAtomic.atomic option

  (* `literalValueEqual (l1, l2)` tests exact RDF D-entailment / XSD value-space equality (including case-insensitive language tags and exact numeric comparison).

     Example: `RdfTerm.literalValueEqual ({lex = "1.0", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}, {lex = "01.00", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE})` *)
  val literalValueEqual : literal * literal -> bool

  (* `sameTerm (t1, t2)` implements RDF term identity (exact lexical/datatypeIri match; case-insensitive language tag comparison per RDF 1.1/1.2). *)
  val sameTerm : term * term -> bool

  (* ---- Deterministic Total Ordering ---- *)

  (* `compareTerm (t1, t2)` defines a deterministic total order on RDF terms (`Iri < Blank < Literal < TripleTerm`). *)
  val compareTerm : term * term -> order

  (* `compareTriple (a, b)` compares two triples lexicographically `(s, p, obj)`. *)
  val compareTriple : triple * triple -> order

  (* `compareGraphName (g1, g2)` compares two graph names (`DefaultGraph < NamedGraph _`). *)
  val compareGraphName : graph_name * graph_name -> order

  (* `compareQuad (a, b)` compares two quads lexicographically `(g, s, p, o)`. *)
  val compareQuad : quad * quad -> order

  (* ---- Skolemization (RDF 1.1 Concepts section 3.5) ---- *)

  (* `skolemizeTerm {baseOrigin} t` replaces blank nodes inside `t` with `<baseOrigin>/.well-known/genid/<id>`. *)
  val skolemizeTerm : {baseOrigin : string} -> term -> term

  (* `deskolemizeTerm {baseOrigin} t` converts `<baseOrigin>/.well-known/genid/<id>` IRIs back to `Blank id`. *)
  val deskolemizeTerm : {baseOrigin : string} -> term -> term

  (* ---- Predicate & Formatting Helpers ---- *)

  (* `directionToString d` returns `"ltr"` or `"rtl"`. *)
  val directionToString : direction -> string

  (* `parseDirection s` parses `"ltr"` or `"rtl"` into `SOME Ltr` / `SOME Rtl`. *)
  val parseDirection : string -> direction option

  (* `isIri t` is `true` iff `t` is `Iri _`. *)
  val isIri : term -> bool

  (* `isBlank t` is `true` iff `t` is `Blank _`. *)
  val isBlank : term -> bool

  (* `isLiteral t` is `true` iff `t` is `Literal _`. *)
  val isLiteral : term -> bool

  (* `isTripleTerm t` is `true` iff `t` is `TripleTerm _`. *)
  val isTripleTerm : term -> bool

  (* `lexicalForm t` returns the string value of `t` (IRI string, blank id, or literal lexical form). *)
  val lexicalForm : term -> string
end
