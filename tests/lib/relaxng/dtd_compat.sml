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

  fun testHardeningAndEdgeCases () =
    let
      val ns = "xmlns='http://relaxng.org/ns/structure/1.0' xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'"
      val defCfg = RngConfig.withApplyDefaultValues true RngConfig.default
      fun rejectsDef rng =
        (ignore (RelaxNg.compileXmlString defCfg rng); false)
        handle RelaxNg.SchemaError _ => true
      (* 1. Competing element definition omitting a:defaultValue rejected per OASIS §3 *)
      val competingOmitRng =
        "<element name='root' " ^ ns ^ "><choice>" ^
        "  <element name='item'><optional><attribute name='k' a:defaultValue='v'><text/></attribute></optional></element>" ^
        "  <element name='item'><empty/></element>" ^
        "</choice></element>"
      (* 2. Exact Thompson-NFA <list> a:defaultValue validation *)
      fun listDefRng dv =
        "<element name='x' " ^ ns ^ "><optional><attribute name='pairs' a:defaultValue='" ^ dv ^ "'>" ^
        "  <list><oneOrMore><group><data type='integer'/><data type='boolean'/></group></oneOrMore></list>" ^
        "</attribute></optional></element>"
      val goodListOk =
        (ignore (RelaxNg.compileXmlString defCfg (listDefRng "1 true 2 false")); true)
        handle RelaxNg.SchemaError _ => false
      (* 3. maxIdEntries enforced on IDREFS bomb *)
      val baseLim = RngConfig.defaultLimits
      val smallIdLim = {
        maxIncludeDepth = #maxIncludeDepth baseLim,
        maxPatternNodes = #maxPatternNodes baseLim,
        maxMemoEntries = #maxMemoEntries baseLim,
        maxListTokens = #maxListTokens baseLim,
        maxTextBytes = #maxTextBytes baseLim,
        maxIdEntries = 3,
        maxErrors = #maxErrors baseLim
      }
      val idCfg = RngConfig.withLimits smallIdLim (RngConfig.withCheckIdIdref true RngConfig.default)
      val idRng =
        "<element name='g' " ^ ns ^ "><element name='n'>" ^
        "  <attribute name='id'><data type='ID'/></attribute>" ^
        "  <attribute name='links'><data type='IDREFS'/></attribute>" ^
        "</element></element>"
      val sId = RelaxNg.compileXmlString idCfg idRng
      val rIdBomb = RelaxNg.validateString sId "<g><n id='a' links='r1 r2 r3 r4 r5'/></g>"
      (* 4. augmentDocument avoids colliding with existing xmlns:rngns1 and reuses fresh prefix *)
      val nsAttrRng =
        "<element name='r' " ^ ns ^ ">" ^
        "  <optional><attribute name='p' ns='urn:extra' a:defaultValue='1'><text/></attribute></optional>" ^
        "  <optional><attribute name='q' ns='urn:extra' a:defaultValue='2'><text/></attribute></optional>" ^
        "</element>"
      val sNsAttr = RelaxNg.compileXmlString defCfg nsAttrRng
      val vrNs = RelaxNg.validateDocument sNsAttr (Xml.parse "<r xmlns:rngns1='urn:keep'/>")
      val augNsStr =
        case #augmented vrNs of
          SOME d => Xml.toString d
        | NONE => ""
    in
      check "competing element omitting a:defaultValue rejected" (rejectsDef competingOmitRng);
      check "list oneOrMore(group(int,bool)) accepts valid default" goodListOk;
      check "list oneOrMore(group(int,bool)) rejects bad token" (rejectsDef (listDefRng "1 nope"));
      check "list oneOrMore(group(int,bool)) rejects odd token count" (rejectsDef (listDefRng "1 true 2"));
      check "IDREFS bomb hits maxIdEntries (RNG-LIMIT-IDS)"
        (not (#valid rIdBomb) andalso List.exists (fn e => #code e = "RNG-LIMIT-IDS") (#errors rIdBomb));
      check "augmentDocument preserves existing rngns1 binding"
        (#valid vrNs andalso String.isSubstring "xmlns:rngns1=\"urn:keep\"" augNsStr);
      check "augmentDocument allocates non-colliding rngns2 for urn:extra"
        (String.isSubstring "xmlns:rngns2=\"urn:extra\"" augNsStr
         andalso String.isSubstring "rngns2:p=\"1\"" augNsStr
         andalso String.isSubstring "rngns2:q=\"2\"" augNsStr)
    end

  val tests =
    Test.describe "relaxng/dtd-compat"
      [Test.it "default-value-augmentation" testDefaultValueAugmentation,
       Test.it "id-idref-runtime-and-static" testIdIdrefRuntimeAndStatic,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure RelaxNgDtdCompatTestsMain = Main (struct val name = "relaxng/dtd-compat" val tests = RelaxNgDtdCompatTests.tests end)
val () = RelaxNgDtdCompatTestsMain.main ()
