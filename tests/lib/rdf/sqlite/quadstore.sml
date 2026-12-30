(* libraries: test/unit sqlite rdf rdf/sqlite *)
(* Unit tests for lib/rdf/sqlite: ACID B-tree quadstore (in-memory & file-backed),
   transactions/rollback, indexed matchQuads, and SPARQL Query/Update
   (docs/plans/lib/rdf.md, M11). *)
structure RdfSqliteTests =
struct
  val check = Expect.that

  fun testMemoryAndFileQuadstore () =
    let
      val ds = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions (String.concat [
        "PREFIX ex: <http://example.org/>\n",
        "ex:alice ex:name \"Alice\"@en ; ex:score 42 .\n",
        "ex:r1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#reifies> <<( ex:alice ex:score 42 )>> .\n",
        "GRAPH ex:g1 { ex:bob ex:name \"Bob\"@fr . }\n"
      ])
      val dbPath = OS.FileSys.tmpName () ^ ".sqlite"
      val () = OS.FileSys.remove dbPath handle _ => ()

      val st1 = RdfSqlite.openDb dbPath
      val () = RdfSqlite.loadDataset (st1, ds)
      (* Test rollback on exception inside withTransaction *)
      val () =
        (RdfSqlite.withTransaction st1 (fn s =>
           (RdfSqlite.addQuad (s, {s = RdfTerm.Iri "http://ex/tmp", p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.stringLit "rollback", g = RdfTerm.DefaultGraph});
            raise Fail "abort"))
         handle Fail _ => ())
      val () = RdfSqlite.sparqlUpdate RdfSparql.defaultOptions st1
        "PREFIX ex: <http://example.org/> INSERT DATA { ex:carol ex:name \"Carol\" }"
      val () = RdfSqlite.close st1

      (* Reopen from disk and verify persistence + SPARQL query *)
      val st2 = RdfSqlite.openDb dbPath
      val cnt = RdfSqlite.quadCount st2
      val mBob = RdfSqlite.matchQuads st2 {s = SOME (RdfTerm.Iri "http://example.org/bob"), p = NONE, obj = NONE, g = SOME (RdfTerm.NamedGraph (RdfTerm.Iri "http://example.org/g1"))}
      val qRes = RdfSparql.query RdfSparql.defaultOptions (RdfSqlite.dumpDataset st2)
        "PREFIX ex: <http://example.org/> SELECT ?n WHERE { ?s ex:name ?n } ORDER BY ?n"
      val () = RdfSqlite.close st2
      val () = OS.FileSys.remove dbPath handle _ => ()
    in
      check ("RdfSqlite persists RDF 1.2 quads (incl. triple terms), rolls back failed tx, and supports indexed matchQuads",
             cnt = 5 andalso length mBob = 1);
      check ("RdfSqlite SPARQL query after reopen returns updated triples",
             case qRes of RdfSparql.SelectResult {rows, ...} => length rows = 2 | _ => false)
    end

  fun testHardeningTransactionsAndFidelity () =
    let
      val st = RdfSqlite.openMemory ()
      val s1 = RdfTerm.Iri "http://example.org/s1"
      val p1 = RdfTerm.Iri "http://example.org/p1"
      val g1 = RdfTerm.NamedGraph (RdfTerm.Iri "http://example.org/g1")
      val gBlank = RdfTerm.NamedGraph (RdfTerm.Blank "g:weird.name")

      (* 1. Nested withTransaction savepoint rollback: outer commits qOuter, inner rolls back qInner *)
      val qOuter = {s = s1, p = p1, obj = RdfTerm.stringLit "outer", g = RdfTerm.DefaultGraph}
      val qInner = {s = s1, p = p1, obj = RdfTerm.stringLit "inner-aborted", g = RdfTerm.DefaultGraph}
      val () = RdfSqlite.withTransaction st (fn tx =>
        (RdfSqlite.addQuad (tx, qOuter);
         (RdfSqlite.withTransaction tx (fn tx2 =>
            (RdfSqlite.addQuad (tx2, qInner); raise Fail "inner-abort"))
          handle Fail _ => ())))
      val nestedTxOk =
        RdfSqlite.containsQuad (st, qOuter)
        andalso not (RdfSqlite.containsQuad (st, qInner))

      (* 2. SQL injection strings in literals, IRIs, and blank nodes stay harmless & exact *)
      val sqliLit = "'; DROP TABLE rdf_quads; --"
      val qSqli = {s = s1, p = p1, obj = RdfTerm.stringLit sqliLit, g = g1}
      val () = RdfSqlite.addQuad (st, qSqli)
      val sqliMatch = RdfSqlite.matchQuads st {s = NONE, p = NONE, obj = SOME (RdfTerm.stringLit sqliLit), g = SOME g1}
      val sqliOk =
        length sqliMatch = 1
        andalso #obj (hd sqliMatch) = RdfTerm.stringLit sqliLit

      (* 3. Special terms: empty string, NUL byte, escapes, mixed-case lang tag, rdf:dirLangString,
            tricky blank IDs, and nested RDF 1.2 triple terms *)
      val emptyLit = RdfTerm.stringLit ""
      val nulLit = RdfTerm.stringLit "a\000b\nc\"d\\e\t\r"
      val langUpper = RdfTerm.langLit ("Hello", "en-US")
      val langLower = RdfTerm.langLit ("Hello", "en-us")
      val dirLit = RdfTerm.dirLangLit ("shalom", "he-IL", RdfTerm.Rtl)
      val trickyBlank1 = RdfTerm.Blank "b:1"
      val trickyBlank2 = RdfTerm.Blank "trail."
      val trickyBlank3 = RdfTerm.Blank "-lead space\000id"
      val innerTt = RdfTerm.TripleTerm (trickyBlank1, p1, dirLit)
      val outerTt = RdfTerm.TripleTerm (trickyBlank2, p1, innerTt)

      val specialQuads = [
        {s = s1, p = p1, obj = emptyLit, g = RdfTerm.DefaultGraph},
        {s = s1, p = p1, obj = nulLit, g = RdfTerm.DefaultGraph},
        {s = s1, p = p1, obj = langUpper, g = RdfTerm.DefaultGraph},
        {s = s1, p = p1, obj = langLower, g = RdfTerm.DefaultGraph},
        {s = trickyBlank1, p = p1, obj = dirLit, g = gBlank},
        {s = trickyBlank3, p = p1, obj = outerTt, g = g1}
      ]
      val () = RdfSqlite.addQuads (st, [])
      val () = RdfSqlite.addQuads (st, specialQuads)
      (* Duplicate insert idempotence *)
      val countAfter1 = RdfSqlite.quadCount st
      val () = RdfSqlite.addQuads (st, specialQuads)
      val countAfter2 = RdfSqlite.quadCount st

      val dsDump = RdfSqlite.dumpDataset st
      val backEmpty = RdfSqlite.containsQuad (st, {s = s1, p = p1, obj = emptyLit, g = RdfTerm.DefaultGraph})
      val backNul =
        case RdfSqlite.matchQuads st {s = SOME s1, p = SOME p1, obj = SOME nulLit, g = SOME RdfTerm.DefaultGraph} of
          [q] => #obj q = nulLit
        | _ => false
      val backLang =
        RdfSqlite.containsQuad (st, {s = s1, p = p1, obj = langUpper, g = RdfTerm.DefaultGraph})
        andalso RdfSqlite.containsQuad (st, {s = s1, p = p1, obj = langLower, g = RdfTerm.DefaultGraph})
      val backDirAndBlankGraph =
        case RdfSqlite.matchQuads st {s = SOME trickyBlank1, p = NONE, obj = SOME dirLit, g = SOME gBlank} of
          [q] => #s q = trickyBlank1 andalso #g q = gBlank
                 andalso RdfTerm.sameTerm (#obj q, dirLit)
        | _ => false
      val backNestedTt =
        case RdfSqlite.matchQuads st {s = SOME trickyBlank3, p = NONE, obj = SOME outerTt, g = SOME g1} of
          [q] => #s q = trickyBlank3 andalso RdfTerm.sameTerm (#obj q, outerTt)
        | _ => false

      (* 4. Default vs named graph isolation *)
      val qIsoDef = {s = RdfTerm.Iri "http://ex/iso", p = p1, obj = RdfTerm.stringLit "same", g = RdfTerm.DefaultGraph}
      val qIsoG1 = {s = RdfTerm.Iri "http://ex/iso", p = p1, obj = RdfTerm.stringLit "same", g = g1}
      val () = RdfSqlite.addQuads (st, [qIsoDef, qIsoG1])
      val () = RdfSqlite.removeQuad (st, qIsoG1)
      val graphIsoOk =
        RdfSqlite.containsQuad (st, qIsoDef)
        andalso not (RdfSqlite.containsQuad (st, qIsoG1))

      val () = RdfSqlite.close st
    in
      check ("Nested withTransaction rolls back inner savepoint without aborting outer transaction", nestedTxOk);
      check ("Parameterized queries neutralize SQL injection payloads and round-trip them verbatim", sqliOk);
      check ("Empty string, NUL byte, case-insensitive langString, rdf:dirLangString, tricky blanks, and nested triple terms round-trip",
             backEmpty andalso backNul andalso backLang andalso backDirAndBlankGraph andalso backNestedTt
             andalso RdfGraph.quadCount dsDump = countAfter1);
      check ("Duplicate quad inserts (incl. lang-tag case variants) are idempotent",
             countAfter1 = countAfter2 andalso countAfter1 = 7);
      check ("Default graph and named graphs remain strictly isolated across add/remove", graphIsoOk)
    end

  val tests =
    Test.describe "rdf/sqlite/quadstore"
      [Test.it "memory-and-file-quadstore" testMemoryAndFileQuadstore,
       Test.it "hardening-transactions-and-fidelity" testHardeningTransactionsAndFidelity]
end

structure RdfSqliteMain = Main (struct val name = "rdf/sqlite/quadstore" val tests = RdfSqliteTests.tests end)
val () = RdfSqliteMain.main ()
