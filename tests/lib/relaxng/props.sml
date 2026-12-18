(* libraries: test/unit test/property xml *)
(* QuickCheck property tests for lib/relaxng invariants:
   - RngNameClass.overlap symmetry & witness soundness
   - RngNameClass.isInfinite monotonicity under choice
   - Bidirectional .rng -> .rnc -> .rng semantic equivalence
   - Tree vs 1-byte-chunked streaming parity with comments/PIs
   (docs/plans/lib/relaxng.md, M8). *)
structure RelaxNgPropTests =
struct
  val cfg = {
    tests = 100, maxSize = 16, maxDiscards = 400, maxShrinks = 30,
    seed = SOME (0w20261214 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  fun propOk (label, prop) =
    Expect.that (label, Check.passed (Check.check cfg label prop))

  structure NC = RngNameClass

  val uris = Vector.fromList ["", "urn:a", "urn:b", "urn:c"]
  val locs = Vector.fromList ["x", "y", "z", "w"]

  val uriGen = Gen.map (fn i => Vector.sub (uris, i)) (Gen.intRange (0, 3))
  val locGen = Gen.map (fn i => Vector.sub (locs, i)) (Gen.intRange (0, 3))

  fun ncGen (depth : int) : NC.name_class Gen.gen =
    if depth <= 0 then
      Gen.bind (Gen.intRange (0, 2)) (fn k =>
        if k = 0 then Gen.map (fn (u, l) => NC.NcName {uri = u, localName = l}) (Gen.pair (uriGen, locGen))
        else if k = 1 then Gen.map NC.NcNsName uriGen
        else Gen.return NC.NcAnyName)
    else
      Gen.bind (Gen.intRange (0, 4)) (fn k =>
        if k = 0 then Gen.map (fn (u, l) => NC.NcName {uri = u, localName = l}) (Gen.pair (uriGen, locGen))
        else if k = 1 then Gen.map NC.NcNsName uriGen
        else if k = 2 then Gen.map NC.NcChoice (Gen.pair (ncGen (depth - 1), ncGen (depth - 1)))
        else if k = 3 then Gen.map NC.NcAnyNameExcept (ncGen (depth - 1))
        else Gen.map NC.NcNsNameExcept (Gen.pair (uriGen, ncGen (depth - 1))))

  val ncArb : NC.name_class Arb.arb = {
    gen = ncGen 2,
    co = Co.string o NC.format,
    show = NC.format,
    eq = SOME NC.equal
  }

  val qArb : {uri : string, localName : string} Arb.arb = {
    gen = Gen.map (fn (u, l) => {uri = u, localName = l}) (Gen.pair (uriGen, locGen)),
    co = fn {uri, localName} => Co.string (uri ^ ":" ^ localName),
    show = fn {uri, localName} => "{" ^ uri ^ "}" ^ localName,
    eq = SOME (op=)
  }

  fun runProps () =
    let
      val () = propOk ("overlap symmetry",
        Prop.forAll (Arb.pair (ncArb, ncArb)) (fn (a, b) =>
          Prop.holds (NC.overlap (a, b) = NC.overlap (b, a))))

      val () = propOk ("overlap witness soundness",
        Prop.forAll (Arb.triple (ncArb, ncArb, qArb)) (fn (a, b, q) =>
          Prop.holds (not (NC.contains (a, q) andalso NC.contains (b, q)) orelse NC.overlap (a, b))))

      val () = propOk ("isInfinite monotonic under choice",
        Prop.forAll (Arb.pair (ncArb, ncArb)) (fn (a, b) =>
          Prop.holds (NC.isInfinite (NC.NcChoice (a, b)) = (NC.isInfinite a orelse NC.isInfinite b))))

      (* Tree vs 1-byte chunked streaming parity with arbitrary numbers + comments *)
      val s = RelaxNg.compileCompactString RngConfig.default
        "element log { (element entry { attribute k { xsd:int }, xsd:integer } | element note { text })* }"

      val listArb = {
        gen = Gen.listOf (Gen.intRange (0, 8)) (#gen (Arb.pair (Arb.intRange (~100, 100), Arb.bool))),
        co = Co.list (Co.pair (Co.int, Co.bool)),
        show = Show.list (Show.pair (Show.int, Show.bool)),
        eq = SOME (op=)
      }

      fun validateOneByteChunks (schema : RelaxNg.schema, xmlStr : string) : bool =
        let
          val bv = Byte.stringToBytes xmlStr
          val n = Word8Vector.length bv
          val pos = ref 0
          fun refill () =
            let val i = !pos
            in
              if i >= n then NONE
              else (pos := i + 1; SOME (Word8VectorSlice.slice (bv, i, SOME 1)))
            end
          val reader = XmlStream.fromChunks XmlConfig.default refill
        in
          #valid (RelaxNg.validateStream schema reader)
        end

      fun fmtInt n = if n < 0 then "-" ^ Int.toString (~n) else Int.toString n
      val () = propOk ("tree vs 1-byte chunked stream parity",
        Prop.forAll listArb (fn items =>
          let
            val body = String.concat (List.map (fn (k, isNote) =>
              if isNote then "<note>msg<!-- c -->" ^ fmtInt k ^ "</note>"
              else "<entry k='" ^ fmtInt k ^ "'>" ^ fmtInt (k * 2) ^ "<!-- x --></entry>") items)
            val xml = "<log>" ^ body ^ "</log>"
            val vDoc = #valid (RelaxNg.validateDocument s (Xml.parse xml))
            val vStream = validateOneByteChunks (s, xml)
          in
            Prop.holds (vDoc andalso vStream)
          end))

      (* .rnc -> .rng -> .rnc semantic round-trip on generated element/attribute schemas *)
      val nameIdxArb = Arb.pair (Arb.intRange (0, 3), Arb.intRange (0, 3))
      val () = propOk (".rnc -> .rng -> .rnc semantic equivalence",
        Prop.forAll nameIdxArb (fn (ni, ai) =>
          let
            val en = Vector.sub (locs, ni)
            val an = Vector.sub (locs, ai)
            val rnc1 = "element " ^ en ^ " { attribute " ^ an ^ " { xsd:int }, text }"
            val s1 = RelaxNg.compileCompactString RngConfig.default rnc1
            val rngDoc = RngCompact.compactToXml {baseUri = NONE} rnc1
            val rnc2 = RngCompact.xmlToCompact rngDoc
            val s2 = RelaxNg.compileCompactString RngConfig.default rnc2
            val good = "<" ^ en ^ " " ^ an ^ "='5'>ok</" ^ en ^ ">"
            val bad = "<" ^ en ^ " " ^ an ^ "='bad'>ok</" ^ en ^ ">"
          in
            Prop.holds (
              #valid (RelaxNg.validateString s1 good) = #valid (RelaxNg.validateString s2 good)
              andalso #valid (RelaxNg.validateString s1 bad) = #valid (RelaxNg.validateString s2 bad)
              andalso #valid (RelaxNg.validateString s1 good)
              andalso not (#valid (RelaxNg.validateString s1 bad)))
          end))
    in
      ()
    end

  val tests =
    Test.describe "relaxng/props"
      [Test.it "quickcheck-properties" runProps]
end

structure RelaxNgPropTestsMain = Main (struct val name = "relaxng/props" val tests = RelaxNgPropTests.tests end)
val () = RelaxNgPropTestsMain.main ()
