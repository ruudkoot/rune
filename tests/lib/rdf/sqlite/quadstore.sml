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

  val tests =
    Test.describe "rdf/sqlite/quadstore"
      [Test.it "memory-and-file-quadstore" testMemoryAndFileQuadstore]
end

structure RdfSqliteMain = Main (struct val name = "rdf/sqlite/quadstore" val tests = RdfSqliteTests.tests end)
val () = RdfSqliteMain.main ()
