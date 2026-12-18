(* libraries: test/unit xml *)
(* OASIS RELAX NG DTD Compatibility 1.0 tests: a:defaultValue static checks and
   XmlCursor Infoset augmentation, plus ID/IDREF/IDREFS static and runtime
   checks in both tree and streaming modes (docs/plans/lib/relaxng.md, M6, M8). *)
structure RelaxNgDtdCompatTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testDefaultValueAugmentation () =
    let
      val rng =
        "<element name='cfg' xmlns='http://relaxng.org/ns/structure/1.0' xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "  <optional><attribute name='mode' a:defaultValue='strict'><choice><value>strict</value><value>lax</value></choice></attribute></optional>" ^
        "  <oneOrMore>" ^
        "    <element name='entry'>" ^
        "      <optional><attribute name='enabled' a:defaultValue='true'><data type='boolean'/></attribute></optional>" ^
        "      <text/>" ^
        "    </element>" ^
        "  </oneOrMore>" ^
        "</element>"
      val cfg = RngConfig.withApplyDefaultValues true RngConfig.default
      val s = RelaxNg.compileXmlString cfg rng
      val doc = Xml.parse "<cfg><entry>a</entry><entry enabled='false'>b</entry></cfg>"
      val vr = RelaxNg.validateDocument s doc
      val augStr =
        case #augmented vr of
          SOME d => Xml.toString d
        | NONE => ""
      val badDefaultRng =
        "<element name='x' xmlns='http://relaxng.org/ns/structure/1.0' xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "  <optional><attribute name='n' a:defaultValue='not-an-int'><data type='integer'/></attribute></optional>" ^
        "</element>"
      val badDefaultRejected =
        (ignore (RelaxNg.compileXmlString cfg badDefaultRng); false)
        handle RelaxNg.SchemaError _ => true
    in
      check "validates cleanly" (#valid vr);
      check "root default inserted" (String.isSubstring "mode=\"strict\"" augStr);
      check "first entry default inserted" (String.isSubstring "<entry enabled=\"true\">a</entry>" augStr);
      check "explicit attr preserved" (String.isSubstring "<entry enabled=\"false\">b</entry>" augStr);
      check "invalid a:defaultValue rejected statically" badDefaultRejected
    end

  fun testIdIdrefRuntimeAndStatic () =
    let
      val rng =
        "<element name='graph' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "  <oneOrMore>" ^
        "    <element name='node'>" ^
        "      <attribute name='id'><data type='ID'/></attribute>" ^
        "      <optional><attribute name='next'><data type='IDREF'/></attribute></optional>" ^
        "      <optional><attribute name='links'><data type='IDREFS'/></attribute></optional>" ^
        "    </element>" ^
        "  </oneOrMore>" ^
        "</element>"
      val cfg = RngConfig.withCheckIdIdref true RngConfig.default
      val s = RelaxNg.compileXmlString cfg rng
      val okXml = "<graph><node id='a' next='b' links='a b'/><node id='b' next='a'/></graph>"
      val dupXml = "<graph><node id='a'/><node id='a'/></graph>"
      val danglingRef = "<graph><node id='a' next='z'/></graph>"
      val danglingRefs = "<graph><node id='a' links='a missing'/></graph>"
      val badStaticRng =
        "<element name='a' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><data type='ID'/></element>"
      val badStaticRejected =
        (ignore (RelaxNg.compileXmlString cfg badStaticRng); false)
        handle RelaxNg.SchemaError _ => true
    in
      check "valid ID/IDREF/IDREFS passes (stream)" (#valid (RelaxNg.validateString s okXml));
      check "valid ID/IDREF/IDREFS passes (doc)" (#valid (RelaxNg.validateDocument s (Xml.parse okXml)));
      check "duplicate ID rejected" (not (#valid (RelaxNg.validateString s dupXml)));
      check "dangling IDREF rejected" (not (#valid (RelaxNg.validateString s danglingRef)));
      check "dangling IDREFS token rejected" (not (#valid (RelaxNg.validateString s danglingRefs)));
      check "ID in element content rejected statically" badStaticRejected
    end

  val tests =
    Test.describe "relaxng/dtd-compat"
      [Test.it "default-value-augmentation" testDefaultValueAugmentation,
       Test.it "id-idref-runtime-and-static" testIdIdrefRuntimeAndStatic]
end

structure RelaxNgDtdCompatTestsMain = Main (struct val name = "relaxng/dtd-compat" val tests = RelaxNgDtdCompatTests.tests end)
val () = RelaxNgDtdCompatTestsMain.main ()
