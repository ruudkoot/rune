(* libraries: test/unit binary collections unicode encoding uri entities pretty xml relaxng color geom2d css opentype image font draw svg rational math realinf logic mathml *)
(* Unit tests for MathML 4.0 intent/arg/speech (MathmlIntent) and multi-profile
   RELAX NG + semantic validation (MathmlValidate) (docs/plans/lib/mathml.md, M6-M7). *)
structure MathmlIntentValidateTests =
struct
  val check = Expect.that

  fun testIntentAndSpeech () =
    let
      val doc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<msup intent=\"transpose($M)\"><mi arg=\"M\">A</mi><mo>T</mo></msup></math>"
      )
      val sp = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} doc
      val iv = MathmlIntent.validateNode MathmlLimits.defaults (hd (#body doc))

      val badIntentDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<msup intent=\"power($missing, 2)\"><mi arg=\"x\">x</mi><mn>2</mn></msup></math>"
      )
      val badErrs = MathmlIntent.validateNode MathmlLimits.defaults (hd (#body badIntentDoc))

      val fracDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mi>a</mi><mi>b</mi></mfrac></math>"
      val spSimple = MathmlIntent.documentToSpeech {style = MathmlIntent.SimpleSpeak} fracDoc
      val spClear  = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} fracDoc
    in
      check ("MathML 4.0 intent=\"transpose($M)\" resolves arg and speaks 'A transpose'",
             null iv andalso sp = "A transpose");
      check ("Unresolved $arg reference in intent reported", not (null badErrs));
      check ("SimpleSpeak vs ClearSpeak presentation speech",
             spSimple = "a over b"
             andalso spClear = "the fraction with numerator a and denominator b")
    end

  fun testMultiProfileValidation () =
    let
      val coreValid = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><msup><mi>x</mi><mn>2</mn></msup><msqrt><mi>y</mi></msqrt></mfrac></math>"
      val badArity = Xml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mi>onlyOne</mi></mfrac></math>"
      val fencedDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfenced><mi>x</mi></mfenced></math>"
      val unsafeHref = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mi href=\"javascript:alert(1)\">x</mi></math>"
    in
      check ("Valid MathML Core passes MathmlCore and Mathml4 RELAX NG + semantics",
             MathmlValidate.isValid MathmlTypes.MathmlCore coreValid
             andalso MathmlValidate.isValid MathmlTypes.Mathml4 coreValid);
      check ("Illegal <mfrac> arity (1 child) rejected by RELAX NG",
             not (null (MathmlValidate.validateXml MathmlTypes.MathmlCore badArity)));
      check ("<mfenced> rejected in MathmlCore but accepted in Mathml3Full",
             not (MathmlValidate.isValid MathmlTypes.MathmlCore fencedDoc)
             andalso MathmlValidate.isValid MathmlTypes.Mathml3Full fencedDoc);
      check ("Unsafe javascript: href rejected by validator",
             not (MathmlValidate.isValid MathmlTypes.Mathml3Full unsafeHref))
    end

  val tests =
    Test.describe "mathml/intent_and_validate"
      [Test.it "mathml4-intent-and-speech" testIntentAndSpeech,
       Test.it "multi-profile-relaxng-validation" testMultiProfileValidation]
end

structure MathmlIntentValidateMain = Main (struct val name = "mathml/intent_and_validate" val tests = MathmlIntentValidateTests.tests end)
val () = MathmlIntentValidateMain.main ()
