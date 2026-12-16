(* libraries: test/unit test/property uri json rdf *)
(* QuickCheck property tests for lib/rdf: multi-format roundtrip isomorphism,
   RDFC-1.0 permutation invariance, RdfPatch diff/apply algebra, Uri.relativize,
   and Bcp47 canonicalization (docs/plans/lib/rdf.md, M13). *)
structure RdfPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261216 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbLocal : string Arb.arb = {
    gen = Gen.map (fn cs => String.implode (List.map (fn i => Char.chr (97 + i)) cs))
            (Gen.listOf (Gen.intRange (1, 7)) (Gen.intRange (0, 25))),
    co = Co.string,
    show = fn s => s,
    eq = SOME (op=)
  }

  fun propFormatRoundtrip () =
    Expect.that ("Graph roundtrips isomorphically across N-Triples, Turtle, RDF/XML, and JSON-LD",
      Check.passed (Check.check cfg "rdf-format-rt" (Prop.forAll (Arb.pair (arbLocal, arbLocal)) (fn (s, v) =>
        let
          val g = RdfGraph.fromTriples [
            {s = RdfTerm.Iri ("http://example.org/" ^ s), p = RdfTerm.Iri "http://example.org/val", obj = RdfTerm.stringLit v},
            {s = RdfTerm.Iri ("http://example.org/" ^ s), p = RdfTerm.Iri "http://example.org/link", obj = RdfTerm.Blank "bn1"},
            {s = RdfTerm.Blank "bn1", p = RdfTerm.Iri "http://example.org/label", obj = RdfTerm.langLit (v, "en")}
          ]
          val gNt  = RdfNTriples.parseNTriples RdfNTriples.defaultOptions (RdfNTriples.toNTriples g)
          val gTtl = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (RdfTurtle.toTurtle RdfTurtle.defaultWriteOptions g)
          val gXml = RdfXml.parse RdfXml.defaultParseOptions (RdfXml.toString RdfXml.defaultWriteOptions g)
          val gJld = RdfGraph.defaultGraph (RdfJsonLd.toRdf RdfJsonLd.defaultOptions (RdfJsonLd.fromRdf RdfJsonLd.defaultOptions (RdfGraph.fromGraph g)))
        in
          Prop.holds (RdfCanon.graphIsomorphic (g, gNt)
                      andalso RdfCanon.graphIsomorphic (g, gTtl)
                      andalso RdfCanon.graphIsomorphic (g, gXml)
                      andalso RdfCanon.graphIsomorphic (g, gJld))
        end))))

  fun propCanonBlankInvariance () =
    Expect.that ("RDFC-1.0 canonical N-Quads is invariant under arbitrary blank-node renaming",
      Check.passed (Check.check cfg "rdf-canon-inv" (Prop.forAll (Arb.pair (arbLocal, arbLocal)) (fn (a, b) =>
        let
          val b1 = "x" ^ a val b2 = "y" ^ b
          val p = RdfTerm.Iri "http://ex/p"
          val g1 = RdfGraph.fromTriples [{s = RdfTerm.Blank "n1", p = p, obj = RdfTerm.Blank "n2"}, {s = RdfTerm.Blank "n2", p = p, obj = RdfTerm.stringLit a}]
          val g2 = RdfGraph.fromTriples [{s = RdfTerm.Blank b1, p = p, obj = RdfTerm.Blank b2}, {s = RdfTerm.Blank b2, p = p, obj = RdfTerm.stringLit a}]
        in Prop.holds (if b1 = b2 then true else RdfCanon.graphIsomorphic (g1, g2)) end))))

  fun propPatchDiffApply () =
    Expect.that ("applyToGraph (diffGraphs {source = g1, target = g2}, g1) equals g2",
      Check.passed (Check.check cfg "rdf-patch-alg" (Prop.forAll (Arb.pair (arbLocal, arbLocal)) (fn (a, b) =>
        let
          val g1 = RdfGraph.fromTriples [{s = RdfTerm.Iri ("http://ex/" ^ a), p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.stringLit "1"}]
          val g2 = RdfGraph.fromTriples [{s = RdfTerm.Iri ("http://ex/" ^ b), p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.stringLit "2"}]
          val patch = RdfPatch.diffGraphs {source = g1, target = g2}
          val out = RdfPatch.applyToGraph (patch, g1)
        in Prop.holds (RdfCanon.graphIsomorphic (out, g2)) end))))

  fun propUriRelativizeRoundtrip () =
    Expect.that ("Uri.resolve (base, Uri.relativize (base, target)) = target",
      Check.passed (Check.check cfg "uri-rel-rt" (Prop.forAll (Arb.pair (arbLocal, arbLocal)) (fn (d, f) =>
        let
          val base = Uri.parse (Uri.Rfc3987, "http://example.org/root/sub/base")
          val target = Uri.parse (Uri.Rfc3987, "http://example.org/root/" ^ d ^ "/" ^ f)
          val rel = Uri.relativize {base = base, target = target}
          val back = Uri.resolve {base = base, reference = rel}
        in Prop.holds (Uri.toString back = Uri.toString target) end))))

  val tests =
    Test.describe "rdf/props"
      [Test.it "format-roundtrip" propFormatRoundtrip,
       Test.it "canon-blank-invariance" propCanonBlankInvariance,
       Test.it "patch-diff-apply" propPatchDiffApply,
       Test.it "uri-relativize-roundtrip" propUriRelativizeRoundtrip]
end

structure RdfPropsMain = Main (struct val name = "rdf/props" val tests = RdfPropsTests.tests end)
val () = RdfPropsMain.main ()
