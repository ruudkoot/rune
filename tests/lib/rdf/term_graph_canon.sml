(* libraries: test/unit uri json rdf *)
(* Unit tests for RdfTerm, RdfGraph, and RdfCanon (RDFC-1.0 & isomorphism)
   (docs/plans/lib/rdf.md, M2-M3). *)
structure RdfTermGraphCanonTests =
struct
  val check = Expect.that
  structure T = RdfTerm
  structure G = RdfGraph

  fun testTermsAndDatatypes () =
    let
      val lDec1 = {lex = "1.0", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}
      val lDec2 = {lex = "01.00", datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}
      val lInt1 = {lex = "+1", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE}
      val lBad  = {lex = "not-an-int", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE}
      val lJson = T.jsonLit (Json.Object [("b", Json.Number "1.00"), ("a", Json.Number "-0.0")])
      val lDir  = T.dirLangLit ("hello", "ar-EG", T.Rtl)
      val tt    = T.tripleTerm {s = T.Iri "http://ex/s", p = T.Iri "http://ex/p", obj = T.Iri "http://ex/o"}
      val sk    = T.skolemizeTerm {baseOrigin = "https://example.org"} (T.Blank "b42")
      val desk  = T.deskolemizeTerm {baseOrigin = "https://example.org"} sk
    in
      check ("XSD 1.1 literal validation and exact cross-numeric value equality",
             T.isWellTypedLiteral lDec1 andalso not (T.isWellTypedLiteral lBad)
             andalso T.literalValueEqual (lDec1, lDec2)
             andalso T.literalValueEqual (lDec1, lInt1));
      check ("rdf:JSON canonicalizes via RFC 8785 JCS",
             T.lexicalForm lJson = "{\"a\":0,\"b\":1}");
      check ("RDF 1.2 directional language string and triple term well-formedness",
             T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} {s = T.Blank "r", p = T.Iri RdfVocab.rdfReifies, obj = tt}
             andalso not (T.isWellFormedTriple {profile = T.Rdf1_1, generalized = false} {s = T.Blank "r", p = T.Iri RdfVocab.rdfReifies, obj = tt})
             andalso T.isWellFormedTriple {profile = T.Rdf1_2, generalized = false} {s = T.Iri "http://ex/s", p = T.Iri "http://ex/p", obj = lDir}
             andalso not (T.isWellFormedTriple {profile = T.Rdf1_1, generalized = false} {s = T.Iri "http://ex/s", p = T.Iri "http://ex/p", obj = lDir}));
      check ("Skolemization and deskolemization roundtrip",
             sk = T.Iri "https://example.org/.well-known/genid/b42"
             andalso desk = T.Blank "b42")
    end

  fun testGraphCanonAndIsomorphism () =
    let
      val p = T.Iri "http://ex/p"
      val q = T.Iri "http://ex/q"
      (* Two graphs with different blank node labels & symmetric structure *)
      val g1 = G.fromTriples [
        {s = T.Blank "e0", p = p, obj = T.Blank "e1"},
        {s = T.Blank "e1", p = q, obj = T.Blank "e2"},
        {s = T.Blank "e2", p = p, obj = T.Blank "e0"}
      ]
      val g2 = G.fromTriples [
        {s = T.Blank "x9", p = p, obj = T.Blank "x7"},
        {s = T.Blank "x7", p = q, obj = T.Blank "x5"},
        {s = T.Blank "x5", p = p, obj = T.Blank "x9"}
      ]
      val g3 = G.fromTriples [
        {s = T.Blank "e0", p = p, obj = T.Blank "e1"},
        {s = T.Blank "e1", p = p, obj = T.Blank "e2"},
        {s = T.Blank "e2", p = p, obj = T.Blank "e0"}
      ]
      val c256 = RdfCanon.canonicalGraph RdfCanon.defaultConfig g1
      val c384 = RdfCanon.canonicalGraph {hashAlg = RdfCanon.Sha384, limits = RdfLimits.defaults} g1
      val merged = G.merge (g1, g1)
    in
      check ("RDFC-1.0 blank-node isomorphism distinguishes isomorphic vs non-isomorphic cyclic graphs",
             RdfCanon.graphIsomorphic (g1, g2)
             andalso not (RdfCanon.graphIsomorphic (g1, g3)));
      check ("RDFC-1.0 produces deterministic _:c14nN labels for both SHA-256 and SHA-384",
             String.isSubstring "_:c14n0" (#nquads c256)
             andalso #nquads c256 = RdfCanon.canonicalNQuads (G.fromGraph g2)
             andalso String.isSubstring "_:c14n0" (#nquads c384));
      check ("G.merge renames colliding blank nodes apart (3 + 3 = 6 triples)",
             G.size merged = 6 andalso length (G.blankNodes merged) = 6)
    end

  fun testCanonHardeningAndGraphEdgeCases () =
    let
      val p = T.Iri "http://ex/p"
      (* Two disconnected identical blank nodes must both canonicalize to _:c14n0 / _:c14n1 *)
      val disc1 = G.fromTriples [
        {s = T.Blank "x", p = p, obj = T.stringLit "v"},
        {s = T.Blank "y", p = p, obj = T.stringLit "v"}
      ]
      val disc2 = G.fromTriples [
        {s = T.Blank "a", p = p, obj = T.stringLit "v"},
        {s = T.Blank "b", p = p, obj = T.stringLit "v"}
      ]
      val cDisc = RdfCanon.canonicalGraph RdfCanon.defaultConfig disc1

      (* Symmetric 3-cycle with identical first-degree hashes *)
      val cyc1 = G.fromTriples [
        {s = T.Blank "e0", p = p, obj = T.Blank "e1"},
        {s = T.Blank "e1", p = p, obj = T.Blank "e2"},
        {s = T.Blank "e2", p = p, obj = T.Blank "e0"}
      ]
      val cyc2 = G.fromTriples [
        {s = T.Blank "z9", p = p, obj = T.Blank "z2"},
        {s = T.Blank "z2", p = p, obj = T.Blank "z5"},
        {s = T.Blank "z5", p = p, obj = T.Blank "z9"}
      ]

      (* 10-clique symmetric blank node bomb must trip maxCanonWork without OOM *)
      val cliqueTs =
        List.concat (List.tabulate (10, fn i =>
          List.mapPartial (fn j =>
            if i = j then NONE
            else SOME {s = T.Blank ("k" ^ Int.toString i), p = p, obj = T.Blank ("k" ^ Int.toString j)})
            (List.tabulate (10, fn j => j))))
      val cliqueHitLimit =
        (ignore (RdfCanon.canonicalGraph {hashAlg = RdfCanon.Sha256, limits = RdfLimits.strict} (G.fromTriples cliqueTs)); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false

      (* readContainer rejects rdf:_0, rdf:_01 and handles huge indices without Overflow *)
      val bagNode = T.Iri "http://ex/bag"
      val bagG = G.fromTriples [
        {s = bagNode, p = T.Iri (RdfVocab.nsRdf ^ "_0"), obj = T.stringLit "zero"},
        {s = bagNode, p = T.Iri (RdfVocab.nsRdf ^ "_01"), obj = T.stringLit "leadzero"},
        {s = bagNode, p = T.Iri (RdfVocab.nsRdf ^ "_2"), obj = T.stringLit "two"},
        {s = bagNode, p = T.Iri (RdfVocab.nsRdf ^ "_1"), obj = T.stringLit "one"},
        {s = bagNode, p = T.Iri (RdfVocab.nsRdf ^ "_99999999999999999999999999"), obj = T.stringLit "huge"}
      ]
      val contItems = G.readContainer (bagG, bagNode)

      (* Large iterative buildList does not overflow stack *)
      val ctr = ref 0
      val (bigHead, bigTs) = G.buildList {freshBlank = fn () => let val k = !ctr in ctr := k + 1; "l" ^ Int.toString k end}
        (List.tabulate (1000, fn i => T.intLit (IntInf.fromInt i)))
      val bigG = G.fromTriples bigTs
      val bigRead = G.readList (bigG, bigHead)
    in
      check ("RDFC-1.0 canonicalizes identical disconnected blank nodes to _:c14n0 and _:c14n1",
             RdfCanon.graphIsomorphic (disc1, disc2)
             andalso String.isSubstring "_:c14n0" (#nquads cDisc)
             andalso String.isSubstring "_:c14n1" (#nquads cDisc));
      check ("RDFC-1.0 canonicalizes symmetric 3-cycle blank nodes isomorphically",
             RdfCanon.graphIsomorphic (cyc1, cyc2));
      check ("RDFC-1.0 10-clique symmetric bomb cleanly triggers LimitExceeded",
             cliqueHitLimit);
      check ("G.readContainer rejects _0/_01 and handles arbitrary-precision index without Overflow",
             contItems = [T.stringLit "one", T.stringLit "two", T.stringLit "huge"]);
      check ("G.buildList and G.readList handle 1000-element list cleanly",
             case bigRead of SOME xs => length xs = 1000 | NONE => false)
    end

  val tests =
    Test.describe "rdf/term_graph_canon"
      [Test.it "terms-and-datatypes" testTermsAndDatatypes,
       Test.it "graph-canon-and-isomorphism" testGraphCanonAndIsomorphism,
       Test.it "canon-hardening-and-graph-edges" testCanonHardeningAndGraphEdgeCases]
end

structure RdfTermGraphCanonMain = Main (struct val name = "rdf/term_graph_canon" val tests = RdfTermGraphCanonTests.tests end)
val () = RdfTermGraphCanonMain.main ()
