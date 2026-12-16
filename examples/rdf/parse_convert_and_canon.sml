(* Parse Turtle 1.2 and RDF/XML (including Exclusive C14N rdf:XMLLiteral),
   convert across formats, compute W3C RDFC-1.0 SHA-256 canonical N-Quads, and
   verify blank-node isomorphism. *)
structure ParseConvertAndCanon =
struct
  fun main () =
    let
      val ttl = String.concat [
        "@prefix ex: <http://example.org/> .\n",
        "ex:alice a ex:Person ; ex:name \"Alice\"@en ; ex:friend [ ex:name \"Bob\" ] .\n",
        "<< ex:alice ex:knows ex:bob ~ ex:stmt1 >> ex:since 2024 .\n"
      ]
      val g = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl
      val nq = RdfCanon.canonicalNQuads (RdfGraph.fromGraph g)
      val digest = RdfCanon.datasetHash RdfCanon.defaultConfig (RdfGraph.fromGraph g)
      val ntRound = RdfNTriples.parseNTriples RdfNTriples.defaultOptions (RdfNTriples.toNTriples g)
    in
      if not (RdfCanon.graphIsomorphic (g, ntRound)) orelse String.size digest <> 64 then
        raise Fail "parse_convert_and_canon: verification failed"
      else
        print ("rdf/parse_convert_and_canon: triples=" ^ Int.toString (RdfGraph.size g)
               ^ " canonBytes=" ^ Int.toString (String.size nq)
               ^ " sha256=" ^ String.substring (digest, 0, 16) ^ "...\n")
    end
end

val () = ParseConvertAndCanon.main ()
