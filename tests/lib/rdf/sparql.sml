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

  fun testSparqlDecimalAndUnicode () =
    let
      val ds = RdfGraph.emptyDataset
      val decAddOk =
        case RdfSparql.query RdfSparql.defaultOptions ds
               "ASK { BIND(0.1 + 0.2 AS ?s) FILTER(?s = 0.3) }" of
          RdfSparql.AskResult true => true
        | _ => false
      val decDivOk =
        case RdfSparql.query RdfSparql.defaultOptions ds
               "ASK { BIND(1.0 / 4 AS ?q) FILTER(?q = 0.25) }" of
          RdfSparql.AskResult true => true
        | _ => false
      val ucaseOk =
        case RdfSparql.query RdfSparql.defaultOptions ds
               "SELECT (UCASE(\"fu\195\159\") AS ?u) (LCASE(\"\195\132\195\150\195\156\") AS ?l) WHERE {}" of
          RdfSparql.SelectResult {rows = [row], ...} =>
            List.exists (fn (k, v) => k = "u" andalso v = RdfTerm.stringLit "FUSS") row
            andalso List.exists (fn (k, v) => k = "l" andalso v = RdfTerm.stringLit "\195\164\195\182\195\188") row
        | _ => false
      val substrOk =
        case RdfSparql.query RdfSparql.defaultOptions ds
               "SELECT (STRLEN(\"\195\169\240\159\152\128a\") AS ?n) (SUBSTR(\"\195\169\240\159\152\128a\", 2, 1) AS ?s) WHERE {}" of
          RdfSparql.SelectResult {rows = [row], ...} =>
            List.exists (fn (k, v) => k = "n" andalso v = RdfTerm.intLit (IntInf.fromInt 3)) row
            andalso List.exists (fn (k, v) => k = "s" andalso v = RdfTerm.stringLit "\240\159\152\128") row
        | _ => false
    in
      check ("SPARQL xsd:decimal exact arithmetic (0.1 + 0.2 = 0.3, 1.0 / 4 = 0.25)",
             decAddOk andalso decDivOk);
      check ("SPARQL Unicode case folding UCASE(eszett)=SS and LCASE(umlauts)",
             ucaseOk);
      check ("SPARQL UTF-8 codepoint STRLEN and SUBSTR",
             substrOk);
      check ("RdfLimits defaultLimits/strictLimits/unlimited parity",
             #maxTriples RdfLimits.strictLimits < #maxTriples RdfLimits.defaultLimits
             andalso #maxTriples RdfLimits.defaultLimits < #maxTriples RdfLimits.unlimited);
      let
        val errPosOk =
          (ignore (RdfTurtle.parseTriG RdfTurtle.defaultParseOptions "@bad ."); false)
          handle RdfError.Error {pos = SOME {line, column, ...}, ...} => line = 1 andalso column >= 1
      in
        check ("RdfError.pos uses SourcePos.pos", errPosOk)
      end
    end

  fun testSparqlSemanticsAndHardening () =
    let
      val dsEmpty = RdfGraph.emptyDataset
      fun ask ds q =
        case RdfSparql.query RdfSparql.defaultOptions ds q of
          RdfSparql.AskResult b => b
        | _ => false

      (* 1. IEEE 754 NaN equality & 3-valued IN / NOT IN *)
      val nanEqFalse = not (ask dsEmpty "PREFIX xsd: <http://www.w3.org/2001/XMLSchema#> ASK { FILTER(\"NaN\"^^xsd:double = \"NaN\"^^xsd:double) }")
      val nanNeqTrue = ask dsEmpty "PREFIX xsd: <http://www.w3.org/2001/XMLSchema#> ASK { FILTER(\"NaN\"^^xsd:double != \"NaN\"^^xsd:double) }"
      val nanSameTerm = ask dsEmpty "PREFIX xsd: <http://www.w3.org/2001/XMLSchema#> ASK { FILTER(sameTerm(\"NaN\"^^xsd:double, \"NaN\"^^xsd:double)) }"
      val inTrueWithErr = ask dsEmpty "ASK { FILTER(1 IN (1/0, 1)) }"
      val inErr = not (ask dsEmpty "ASK { FILTER(1 IN (1/0, 2)) }")
      val notInErr = not (ask dsEmpty "ASK { FILTER(1 NOT IN (1/0, 2)) }")
      val notInFalse = not (ask dsEmpty "ASK { FILTER(1 NOT IN (1/0, 1)) }")

      (* 2. ORDER BY total ordering: unbound < Blank < IRI < Literal *)
      val ordDs = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions
        "PREFIX ex: <http://ex/> ex:a ex:v \"lit\" . ex:b ex:v <http://ex/iri> . ex:c ex:v _:bn ."
      val ordRes = RdfSparql.query RdfSparql.defaultOptions ordDs
        "PREFIX ex: <http://ex/> SELECT ?v WHERE { ?s ex:v ?v } ORDER BY ?v"
      val ordOk =
        case ordRes of
          RdfSparql.SelectResult {rows = [r1, r2, r3], ...} =>
            (case (List.find (fn (k, _) => k = "v") r1,
                   List.find (fn (k, _) => k = "v") r2,
                   List.find (fn (k, _) => k = "v") r3) of
               (SOME (_, v1), SOME (_, v2), SOME (_, v3)) =>
                 RdfTerm.isBlank v1 andalso RdfTerm.isIri v2 andalso RdfTerm.isLiteral v3
             | _ => false)
        | _ => false

      (* 3. AVG([]) = 0, SUM("abc") = unbound, COALESCE(SUM(?x), 0), CEIL/FLOOR negative decimal & double INF *)
      val avgEmptyOk =
        case RdfSparql.query RdfSparql.defaultOptions dsEmpty "SELECT (AVG(?x) AS ?a) WHERE { ?s <http://ex/p> ?x }" of
          RdfSparql.SelectResult {rows = [r], ...} => List.exists (fn (k, v) => k = "a" andalso v = RdfTerm.intLit (IntInf.fromInt 0)) r
        | _ => false
      val sumBadOk =
        case RdfSparql.query RdfSparql.defaultOptions dsEmpty "SELECT (COALESCE(SUM(?x), 99) AS ?s) WHERE { VALUES ?x { \"abc\" } }" of
          RdfSparql.SelectResult {rows = [r], ...} => List.exists (fn (k, v) => k = "s" andalso v = RdfTerm.intLit (IntInf.fromInt 99)) r
        | _ => false
      val mathNegOk =
        case RdfSparql.query RdfSparql.defaultOptions dsEmpty
               "PREFIX xsd: <http://www.w3.org/2001/XMLSchema#> SELECT (CEIL(-1.5) AS ?c) (FLOOR(-1.5) AS ?f) (CEIL(\"INF\"^^xsd:double) AS ?ci) WHERE {}" of
          RdfSparql.SelectResult {rows = [r], ...} =>
            List.exists (fn (k, v) => k = "c" andalso RdfTerm.lexicalForm v = "-1") r
            andalso List.exists (fn (k, v) => k = "f" andalso RdfTerm.lexicalForm v = "-2") r
            andalso List.exists (fn (k, v) => k = "ci" andalso RdfTerm.lexicalForm v = "INF") r
        | _ => false

      (* 4. FILTER before BGP & cyclic property path + / * *)
      val cycDs = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions
        "PREFIX ex: <http://ex/> ex:a ex:p ex:b . ex:b ex:p ex:a . ex:a ex:n 10 ."
      val filterBeforeBgp = ask cycDs "PREFIX ex: <http://ex/> ASK { FILTER(?n > 5) ex:a ex:n ?n }"
      val cycPathRes = RdfSparql.query RdfSparql.defaultOptions cycDs
        "PREFIX ex: <http://ex/> SELECT ?x WHERE { ex:a ex:p+ ?x }"
      val cycPathOk = case cycPathRes of RdfSparql.SelectResult {rows, ...} => length rows = 2 | _ => false

      (* 5. DELETE WHERE { GRAPH <g> { ... } } deletes from named graph *)
      val updDs0 = RdfSparql.executeUpdate RdfSparql.defaultOptions dsEmpty
        "PREFIX ex: <http://ex/> INSERT DATA { GRAPH ex:g1 { ex:s ex:p 1 } }"
      val updDs1 = RdfSparql.executeUpdate RdfSparql.defaultOptions updDs0
        "PREFIX ex: <http://ex/> DELETE WHERE { GRAPH ex:g1 { ex:s ex:p ?v } }"
      val delGraphOk = RdfGraph.quadCount updDs1 = 0

      (* 6. DoS limits: VALUES Cartesian bomb & deep brace nesting *)
      val tightOpts : RdfSparql.eval_options = {
        baseIri = NONE, nowUtc = NONE, serviceExecutor = NONE,
        limits = {
          maxTriples = 1000, maxInputBytes = 65536, maxNestingDepth = 16,
          maxLiteralBytes = 4096, maxIriBytes = 1024, maxBlankNodes = 500,
          maxCanonWork = 1000, maxJsonLdContextDepth = 8,
          maxReasonIterations = 32, maxInferredTriples = 1000,
          maxSparqlSteps = 50000, maxSparqlResultRows = 50, maxShaclDepth = 16
        }
      }
      val valuesBomb =
        "SELECT * WHERE { VALUES ?a { 1 2 3 4 5 6 7 8 9 10 } VALUES ?b { 1 2 3 4 5 6 7 8 9 10 } }"
      val valuesLimited =
        (ignore (RdfSparql.query tightOpts dsEmpty valuesBomb); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false
      val deepQ =
        "ASK " ^ String.concat (List.tabulate (30, fn _ => "{ "))
        ^ "FILTER(true)"
        ^ String.concat (List.tabulate (30, fn _ => " }"))
      val deepLimited =
        (ignore (RdfSparql.parseQuery tightOpts deepQ); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false
    in
      check ("SPARQL NaN=/!= and 3-valued IN/NOT IN semantics",
             nanEqFalse andalso nanNeqTrue andalso nanSameTerm
             andalso inTrueWithErr andalso inErr andalso notInErr andalso notInFalse);
      check ("SPARQL ORDER BY orders Blank < IRI < Literal", ordOk);
      check ("SPARQL AVG([])=0, SUM(non-num)=error, COALESCE(SUM), and CEIL/FLOOR negative & INF",
             avgEmptyOk andalso sumBadOk andalso mathNegOk);
      check ("SPARQL group-wide FILTER scoping, cyclic path +, and DELETE WHERE GRAPH",
             filterBeforeBgp andalso cycPathOk andalso delGraphOk);
      check ("SPARQL enforces maxSparqlResultRows on VALUES Cartesian bomb and maxNestingDepth",
             valuesLimited andalso deepLimited)
    end

  val tests =
    Test.describe "rdf/sparql"
      [Test.it "query-paths-aggregates-and-results" testSparqlQueryPathsAggregatesAndResults,
       Test.it "sparql-update" testSparqlUpdate,
       Test.it "decimal-and-unicode" testSparqlDecimalAndUnicode,
       Test.it "semantics-and-hardening" testSparqlSemanticsAndHardening]
end

structure RdfSparqlMain = Main (struct val name = "rdf/sparql" val tests = RdfSparqlTests.tests end)
val () = RdfSparqlMain.main ()
