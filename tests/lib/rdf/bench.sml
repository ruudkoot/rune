(* libraries: test/unit rdf *)
(* Deterministic micro-benchmark for lib/rdf: Turtle parse, RDF/XML convert,
   JSON-LD convert, RDFC-1.0 canonicalization, and SPARQL query
   (docs/plans/lib/rdf.md, M13). *)
structure RdfBench =
struct
  val check = Expect.that

  fun benchPipeline () =
    let
      val ttl = String.concat [
        "@prefix ex: <http://example.org/> .\n",
        "@prefix foaf: <http://xmlns.com/foaf/0.1/> .\n",
        "ex:alice a foaf:Person ; foaf:name \"Alice\" ; foaf:knows ex:bob, ex:carol .\n",
        "ex:bob a foaf:Person ; foaf:name \"Bob\" ; foaf:knows ex:carol .\n",
        "ex:carol a foaf:Person ; foaf:name \"Carol\" .\n"
      ]
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val g = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl
              val x = RdfXml.toString RdfXml.defaultWriteOptions g
              val g2 = RdfXml.parse RdfXml.defaultParseOptions x
              val h = RdfCanon.datasetHash RdfCanon.defaultConfig (RdfGraph.fromGraph g2)
              val res = RdfSparql.queryGraph RdfSparql.defaultOptions g2
                "PREFIX foaf: <http://xmlns.com/foaf/0.1/> SELECT ?n WHERE { ?p foaf:name ?n } ORDER BY ?n"
            in
              if String.size h <> 64 then ok := false else ();
              (case res of RdfSparql.SelectResult {rows, ...} => if length rows <> 3 then ok := false else () | _ => ok := false);
              lp (k - 1)
            end
      val () = lp 20
    in
      check ("20x Turtle -> RDF/XML -> RDFC-1.0 SHA-256 -> SPARQL ORDER BY pipeline", !ok)
    end

  val tests = Test.describe "rdf/bench" [Test.it "rdf-pipeline-20x" benchPipeline]
end

structure RdfBenchMain = Main (struct val name = "rdf/bench" val tests = RdfBench.tests end)
val () = RdfBenchMain.main ()
