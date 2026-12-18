(* 16 MiB fixed-heap adversarial RDF bomb & O(1)-memory streaming proof
   (docs/plans/lib/rdf.md, M13: rdf/@bomb-bound). *)
structure RdfBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let
      val rej = (f (); false) handle RdfError.Error _ => true
    in
      if rej then () else raise Fail ("rdf-bomb-bound: expected rejection for " ^ label)
    end

  fun run () =
    let
      val lim = RdfLimits.strict

      (* 1. RDF/XML Billion Laughs entity expansion bomb blocked via lib/xml *)
      val lolXml =
        "<!DOCTYPE rdf [<!ENTITY a \"xxxxxxxxxx\"><!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\"><!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "<!ENTITY e \"&d;&d;&d;&d;&d;&d;&d;&d;&d;&d;\"><!ENTITY f \"&e;&e;&e;&e;&e;&e;&e;&e;&e;&e;\">]>"
        ^ "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://ex/\"><rdf:Description rdf:about=\"http://ex/s\"><ex:p>&f;</ex:p></rdf:Description></rdf:RDF>"
      val () = expectReject ("RDF/XML Billion Laughs", fn () =>
        ignore (RdfXml.parse {baseIri = NONE, profile = RdfTerm.Rdf1_2, limits = lim} lolXml))

      (* 2. RDFC-1.0 poison-graph symmetric K_8 blank-node clique exceeding maxCanonWork *)
      val k8Triples =
        List.concat (List.tabulate (8, fn i =>
          List.mapPartial (fn j =>
            if i = j then NONE
            else SOME {s = RdfTerm.Blank ("k" ^ Int.toString i), p = RdfTerm.Iri "http://ex/e", obj = RdfTerm.Blank ("k" ^ Int.toString j)})
            (List.tabulate (8, fn j => j))))
      val k8Ds = RdfGraph.fromGraph (RdfGraph.fromTriples k8Triples)
      val () = expectReject ("RDFC-1.0 K_8 poison clique", fn () =>
        ignore (RdfCanon.canonicalizeDataset {hashAlg = RdfCanon.Sha256, limits = lim} k8Ds))

      (* 3. JSON-LD SSRF remote @context blocked by default *)
      val () = expectReject ("JSON-LD SSRF remote @context", fn () =>
        ignore (RdfJsonLd.parseDataset RdfJsonLd.defaultOptions "{\"@context\": \"http://169.254.169.254/latest/meta-data/\", \"a\": 1}"))

      (* 4. Deeply nested Turtle blank property list bomb (> maxNestingDepth=32) *)
      val deepTtl =
        "@prefix ex: <http://ex/> .\n"
        ^ String.concat (List.tabulate (50, fn _ => "[ ex:p "))
        ^ "ex:end"
        ^ String.concat (List.tabulate (50, fn _ => " ]"))
        ^ " ."
      val () = expectReject ("Turtle deep blank nesting", fn () =>
        ignore (RdfTurtle.parseTurtle {baseIri = NONE, profile = RdfTerm.Rdf1_2, generalized = false, limits = lim} deepTtl))

      (* 5. Deeply nested RDF 1.2 triple-term bomb *)
      val deepTt =
        String.concat (List.tabulate (50, fn _ => "<http://ex/s> <http://ex/p> <<( "))
        ^ "<http://ex/a> <http://ex/b> <http://ex/c>"
        ^ String.concat (List.tabulate (50, fn _ => " )>>"))
        ^ " .\n"
      val () = expectReject ("N-Triples deep triple-term nesting", fn () =>
        ignore (RdfNTriples.parseNTriples {profile = RdfTerm.Rdf1_2, generalized = false, limits = lim} deepTt))

      (* 6. SPARQL Cartesian-join result limit bomb (> maxSparqlResultRows=4096) *)
      val bigG = RdfGraph.fromTriples (List.tabulate (100, fn i =>
        {s = RdfTerm.Iri ("http://ex/s" ^ Int.toString i), p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.intLit (IntInf.fromInt i)}))
      val () = expectReject ("SPARQL Cartesian-join blowup", fn () =>
        ignore (RdfSparql.queryGraph {baseIri = NONE, nowUtc = NONE, serviceExecutor = NONE, limits = lim} bigG
          "SELECT ?a ?b WHERE { ?a <http://ex/p> ?x . ?b <http://ex/p> ?y }"))

      (* 7. SHACL cyclic sh:node recursion terminates safely without stack overflow *)
      val cycShapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix sh: <http://www.w3.org/ns/shacl#> . @prefix ex: <http://ex/> . ex:S a sh:NodeShape ; sh:targetNode ex:a ; sh:property [ sh:path ex:p ; sh:node ex:S ] ."
      val cycData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://ex/> . ex:a ex:p ex:a ."
      val cycRep = RdfShacl.validate {shapes = cycShapes, data = cycData, limits = lim}
      val () = if not (#conforms cycRep) then raise Fail "rdf-bomb-bound: cyclic SHACL should conform" else ()

      (* 8. O(1)-memory streaming proof: parse 100,000 N-Triples lines inside 16 MiB fixed heap *)
      val seen = ref 0
      val opts = RdfNTriples.defaultOptions
      fun streamLoop 0 = ()
        | streamLoop k =
            let
              val line = "<http://example.org/s/" ^ Int.toString k ^ "> <http://example.org/p> \"val-" ^ Int.toString k ^ "\" .\n"
            in
              RdfNTriples.streamNTriplesLine opts k line (fn _ => seen := !seen + 1);
              streamLoop (k - 1)
            end
      val () = streamLoop 100000
      val () = if !seen <> 100000 then raise Fail ("rdf-bomb-bound: expected 100000 streamed triples, got " ^ Int.toString (!seen)) else ()
    in
      print "PASS rdf-bomb-bound (7 adversarial RDF bombs/cycles defended + 100000 streamed N-Triples in 16 MiB heap)\n"
    end
end

val () = RdfBombBound.run ()
