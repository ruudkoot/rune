(* Expand, compact, frame JSON-LD 1.1 (with RFC 8785 JCS @json), convert to/from
   RDF datasets, and extract RDFa 1.1 Core triples from XHTML. *)
structure JsonLdFramingAndRdfa =
struct
  fun main () =
    let
      val jld = Json.decode (
        "{\"@context\":{\"@vocab\":\"https://schema.org/\",\"meta\":{\"@id\":\"https://schema.org/meta\",\"@type\":\"@json\"}},"
        ^ "\"@id\":\"https://example.org/book/1\",\"@type\":\"Book\",\"name\":\"Standard ML\","
        ^ "\"meta\":{\"z\":1.0,\"a\":-0.0}}"
      )
      val ds = RdfJsonLd.toRdf RdfJsonLd.defaultOptions jld
      val framed = RdfJsonLd.frame RdfJsonLd.defaultOptions {
        document = jld,
        frame = Json.decode "{\"@context\":{\"@vocab\":\"https://schema.org/\"},\"@type\":\"Book\",\"@explicit\":true,\"name\":{}}"
      }
      val xhtml =
        "<html xmlns=\"http://www.w3.org/1999/xhtml\" vocab=\"https://schema.org/\">"
        ^ "<body about=\"https://example.org/book/1\" typeof=\"Book\"><h1 property=\"name\">Standard ML</h1></body></html>"
      val rdfaG = RdfRdfa.extractString {baseIri = "https://example.org/", defaultVocab = NONE, limits = RdfLimits.defaults} xhtml
    in
      if RdfGraph.quadCount ds < 3 orelse RdfGraph.size rdfaG < 2 then
        raise Fail "jsonld_framing_and_rdfa: unexpected counts"
      else
        print ("rdf/jsonld_framing_and_rdfa: jsonldQuads=" ^ Int.toString (RdfGraph.quadCount ds)
               ^ " rdfaTriples=" ^ Int.toString (RdfGraph.size rdfaG)
               ^ " framed=" ^ Json.encode framed ^ "\n")
    end
end

val () = JsonLdFramingAndRdfa.main ()
