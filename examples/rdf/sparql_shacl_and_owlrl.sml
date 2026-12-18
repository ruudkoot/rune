(* Load a knowledge graph, materialize RDFS + OWL 2 RL inferences, validate with
   SHACL Core, and query via SPARQL 1.1/1.2 outputting JSON and TSV results. *)
structure SparqlShaclAndOwlRl =
struct
  fun main () =
    let
      val kb = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (String.concat [
        "@prefix ex: <http://example.org/> .\n",
        "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n",
        "@prefix owl: <http://www.w3.org/2002/07/owl#> .\n",
        "ex:Researcher rdfs:subClassOf ex:Person .\n",
        "ex:collaborates a owl:SymmetricProperty .\n",
        "ex:ada a ex:Researcher ; ex:name \"Ada\" ; ex:collaborates ex:charles .\n",
        "ex:charles a ex:Person ; ex:name \"Charles\" .\n"
      ])
      val mat = RdfReason.materialize {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} kb
      val shapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix sh: <http://www.w3.org/ns/shacl#> . @prefix ex: <http://example.org/> .\n"
        ^ "ex:PersonShape a sh:NodeShape ; sh:targetClass ex:Person ; sh:property [ sh:path ex:name ; sh:minCount 1 ] ."
      )
      val rep = RdfShacl.validate {shapes = shapes, data = #graph mat, limits = RdfLimits.defaults}
      val qRes = RdfSparql.queryGraph RdfSparql.defaultOptions (#graph mat)
        "PREFIX ex: <http://example.org/> SELECT ?n WHERE { ex:charles ex:collaborates ?p . ?p ex:name ?n }"
      val jsonOut = RdfSparql.toJsonResults qRes
    in
      if not (#consistent mat) orelse not (#conforms rep) orelse not (String.isSubstring "Ada" jsonOut) then
        raise Fail "sparql_shacl_and_owlrl: check failed"
      else
        print ("rdf/sparql_shacl_and_owlrl: inferred=" ^ Int.toString (RdfGraph.size (#graph mat))
               ^ " shaclConforms=true json=" ^ jsonOut ^ "\n")
    end
end

val () = SparqlShaclAndOwlRl.main ()
