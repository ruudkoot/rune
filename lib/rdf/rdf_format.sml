(* Unified W3C RDF format detection, parsing, serialization, and conversion
   facade (docs/plans/lib/rdf.md, M10).

   Implements: RDF_FORMAT *)
structure RdfFormat :> RDF_FORMAT =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  datatype format =
      NTriples
    | NQuads
    | Turtle
    | TriG
    | RdfXml
    | JsonLd
    | Rdfa

  fun mimeType NTriples = "application/n-triples"
    | mimeType NQuads   = "application/n-quads"
    | mimeType Turtle   = "text/turtle"
    | mimeType TriG     = "application/trig"
    | mimeType RdfXml   = "application/rdf+xml"
    | mimeType JsonLd   = "application/ld+json"
    | mimeType Rdfa     = "application/xhtml+xml"

  fun stripParams s =
    let val base = case String.fields (fn c => c = #";") s of x :: _ => x | [] => s
    in Ascii.toLower (Ascii.trim base) end

  fun fromMimeType ct =
    case stripParams ct of
      "application/n-triples" => SOME NTriples
    | "application/n-quads"   => SOME NQuads
    | "text/turtle"           => SOME Turtle
    | "application/x-turtle"  => SOME Turtle
    | "application/trig"      => SOME TriG
    | "application/rdf+xml"   => SOME RdfXml
    | "application/ld+json"   => SOME JsonLd
    | "application/xhtml+xml" => SOME Rdfa
    | "text/html"             => SOME Rdfa
    | _ => NONE

  fun fromFilename path =
    let val low = Ascii.toLower path
    in
      if String.isSuffix ".nt" low then SOME NTriples
      else if String.isSuffix ".nq" low then SOME NQuads
      else if String.isSuffix ".ttl" low then SOME Turtle
      else if String.isSuffix ".trig" low then SOME TriG
      else if String.isSuffix ".rdf" low orelse String.isSuffix ".owl" low orelse String.isSuffix ".xml" low then SOME RdfXml
      else if String.isSuffix ".jsonld" low orelse String.isSuffix ".json" low then SOME JsonLd
      else if String.isSuffix ".xhtml" low orelse String.isSuffix ".html" low then SOME Rdfa
      else NONE
    end

  fun parseDataset {format, baseIri, profile, limits} s =
    case format of
      NTriples => G.fromGraph (RdfNTriples.parseNTriples {profile = profile, generalized = false, limits = limits} s)
    | NQuads => RdfNTriples.parseNQuads {profile = profile, generalized = false, limits = limits} s
    | Turtle => G.fromGraph (RdfTurtle.parseTurtle {baseIri = baseIri, profile = profile, generalized = false, limits = limits} s)
    | TriG => RdfTurtle.parseTriG {baseIri = baseIri, profile = profile, generalized = false, limits = limits} s
    | RdfXml => G.fromGraph (RdfXml.parse {baseIri = baseIri, profile = profile, limits = limits} s)
    | JsonLd =>
        RdfJsonLd.parseDataset {
          baseIri = baseIri, expandContext = NONE, documentLoader = NONE,
          rdfDirection = NONE, useNativeTypes = false, useRdfType = false,
          produceGeneralizedRdf = false, limits = limits
        } s
    | Rdfa => G.fromGraph (RdfRdfa.extractString {baseIri = Option.getOpt (baseIri, "http://example.org/"), defaultVocab = NONE, limits = limits} s)

  fun parseGraph cfg s = G.defaultGraph (parseDataset cfg s)

  fun serializeDataset {format, baseIri, prefixes} ds =
    case format of
      NTriples => RdfNTriples.toNTriples (G.defaultGraph ds)
    | NQuads => RdfNTriples.toNQuads ds
    | Turtle => RdfTurtle.toTurtle {baseIri = baseIri, prefixes = prefixes, width = 80} (G.defaultGraph ds)
    | TriG => RdfTurtle.toTriG {baseIri = baseIri, prefixes = prefixes, width = 80} ds
    | RdfXml => RdfXml.toString {baseIri = baseIri, prefixes = prefixes} (G.defaultGraph ds)
    | JsonLd =>
        RdfJsonLd.toString {
          baseIri = baseIri, expandContext = NONE, documentLoader = NONE,
          rdfDirection = NONE, useNativeTypes = false, useRdfType = false,
          produceGeneralizedRdf = false, limits = RdfLimits.defaults
        } ds
    | Rdfa => RdfXml.toString {baseIri = baseIri, prefixes = prefixes} (G.defaultGraph ds)

  fun convert {from, to, baseIri, prefixes, profile, limits} s =
    serializeDataset {format = to, baseIri = baseIri, prefixes = prefixes}
      (parseDataset {format = from, baseIri = baseIri, profile = profile, limits = limits} s)
end
