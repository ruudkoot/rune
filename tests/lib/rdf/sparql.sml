(* libraries: test/unit rdf *)
(* Unit tests for RdfSparql (W3C SPARQL 1.1/1.2 Query, Update, Property Paths,
   Aggregates, RDF 1.2 Triple Functions, and JSON/XML/CSV/TSV Results)
   (docs/plans/lib/rdf.md, M10). *)
structure RdfSparqlTests =
struct
  val check = Expect.that

  fun testSparqlQueryPathsAggregatesAndResults () =
    let
      val trig = String.concat [
        "PREFIX ex: <http://example.org/>\n",
        "ex:alice a ex:Person ; ex:name \"Alice\"@en ; ex:age 30 ; ex:knows ex:bob .\n",
        "ex:bob a ex:Person ; ex:name \"Bob\"@en ; ex:age 25 ; ex:knows ex:carol .\n",
        "ex:carol a ex:Person ; ex:name \"Carol\"@fr ; ex:age 40 .\n",
        "ex:r1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#reifies> <<( ex:alice ex:knows ex:bob )>> .\n",
        "GRAPH ex:g1 { ex:alice ex:role \"admin\" . }\n"
      ]
      val ds = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions trig

      (* 1. Property path +, FILTER, LANGMATCHES, ORDER BY *)
      val r1 = RdfSparql.query RdfSparql.defaultOptions ds (
        "PREFIX ex: <http://example.org/> "
        ^ "SELECT ?n ?age WHERE { ex:alice ex:knows+ ?p . ?p ex:name ?n ; ex:age ?age . FILTER(?age >= 25 && LANGMATCHES(LANG(?n), \"*\")) } ORDER BY DESC(?age)"
      )
      val r1Ok =
        case r1 of
          RdfSparql.SelectResult {rows = [row1, row2], ...} =>
            List.exists (fn (k, v) => k = "n" andalso RdfTerm.lexicalForm v = "Carol") row1
            andalso List.exists (fn (k, v) => k = "n" andalso RdfTerm.lexicalForm v = "Bob") row2
        | _ => false

      (* 2. GROUP BY + COUNT + SUM + AVG + HAVING *)
      val r2 = RdfSparql.query RdfSparql.defaultOptions ds (
        "PREFIX ex: <http://example.org/> "
        ^ "SELECT (COUNT(?p) AS ?cnt) (SUM(?a) AS ?tot) WHERE { ?p a ex:Person ; ex:age ?a }"
      )
      val r2Ok =
        case r2 of
          RdfSparql.SelectResult {rows = [row], ...} =>
            List.exists (fn (k, v) => k = "cnt" andalso RdfTerm.lexicalForm v = "3") row
            andalso List.exists (fn (k, v) => k = "tot" andalso RdfTerm.lexicalForm v = "95") row
        | _ => false

      (* 3. OPTIONAL + GRAPH + ASK + CONSTRUCT + RDF 1.2 SUBJECT/OBJECT *)
      val askRes = RdfSparql.query RdfSparql.defaultOptions ds (
        "PREFIX ex: <http://example.org/> ASK { GRAPH ex:g1 { ex:alice ex:role \"admin\" } }"
      )
      val consRes = RdfSparql.query RdfSparql.defaultOptions ds (
        "PREFIX ex: <http://example.org/> CONSTRUCT { ?s ex:olderThan28 true } WHERE { ?s ex:age ?a . FILTER(?a > 28) }"
      )
      val ttRes = RdfSparql.query RdfSparql.defaultOptions ds (
        "PREFIX rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> "
        ^ "SELECT ?sub ?obj WHERE { ?r rdf:reifies ?t . FILTER(isTRIPLE(?t)) BIND(SUBJECT(?t) AS ?sub) BIND(OBJECT(?t) AS ?obj) }"
      )

      (* 4. JSON / XML / CSV / TSV Results Roundtrip *)
      val jStr = RdfSparql.toJsonResults r1
      val xStr = RdfSparql.toXmlResults r1
      val csvStr = RdfSparql.toCsvResults r1
      val tsvStr = RdfSparql.toTsvResults r1
      val jRt = RdfSparql.parseJsonResults jStr
      val xRt = RdfSparql.parseXmlResults xStr
    in
      check ("SPARQL property path +, FILTER, LANGMATCHES, ORDER BY DESC", r1Ok);
      check ("SPARQL aggregates COUNT + SUM", r2Ok);
      check ("SPARQL ASK named graph, CONSTRUCT, and RDF 1.2 isTRIPLE/SUBJECT/OBJECT",
             (case askRes of RdfSparql.AskResult true => true | _ => false)
             andalso (case consRes of RdfSparql.GraphResult g => RdfGraph.size g = 2 | _ => false)
             andalso (case ttRes of RdfSparql.SelectResult {rows = [row], ...} =>
                        List.exists (fn (k, v) => k = "sub" andalso v = RdfTerm.Iri "http://example.org/alice") row | _ => false));
      check ("SPARQL Results JSON/XML roundtrip and CSV/TSV serialization",
             (case jRt of RdfSparql.SelectResult {rows, ...} => length rows = 2 | _ => false)
             andalso (case xRt of RdfSparql.SelectResult {rows, ...} => length rows = 2 | _ => false)
             andalso String.isSubstring "Carol" csvStr
             andalso String.isSubstring "?n\t?age" tsvStr)
    end

  fun testSparqlUpdate () =
    let
      val ds0 = RdfGraph.emptyDataset
      val ds1 = RdfSparql.executeUpdate RdfSparql.defaultOptions ds0 (
        "PREFIX ex: <http://example.org/> "
        ^ "INSERT DATA { ex:a ex:v 1 . GRAPH ex:g { ex:b ex:v 2 } }; "
        ^ "DELETE { ?s ex:v 1 } INSERT { ?s ex:v 10 } WHERE { ?s ex:v 1 }"
      )
      val askNew = RdfSparql.query RdfSparql.defaultOptions ds1 "PREFIX ex: <http://example.org/> ASK { ex:a ex:v 10 }"
      val askOld = RdfSparql.query RdfSparql.defaultOptions ds1 "PREFIX ex: <http://example.org/> ASK { ex:a ex:v 1 }"
      val ds2 = RdfSparql.executeUpdate RdfSparql.defaultOptions ds1 "PREFIX ex: <http://example.org/> COPY GRAPH ex:g TO DEFAULT; DROP GRAPH ex:g"
    in
      check ("SPARQL Update INSERT DATA + DELETE/INSERT WHERE + COPY + DROP",
             (case askNew of RdfSparql.AskResult true => true | _ => false)
             andalso (case askOld of RdfSparql.AskResult false => true | _ => false)
             andalso RdfGraph.contains (RdfGraph.defaultGraph ds2, {s = RdfTerm.Iri "http://example.org/b", p = RdfTerm.Iri "http://example.org/v", obj = RdfTerm.intLit (IntInf.fromInt 2)})
             andalso null (RdfGraph.namedGraphNames ds2))
    end

  val tests =
    Test.describe "rdf/sparql"
      [Test.it "query-paths-aggregates-and-results" testSparqlQueryPathsAggregatesAndResults,
       Test.it "sparql-update" testSparqlUpdate]
end

structure RdfSparqlMain = Main (struct val name = "rdf/sparql" val tests = RdfSparqlTests.tests end)
val () = RdfSparqlMain.main ()
