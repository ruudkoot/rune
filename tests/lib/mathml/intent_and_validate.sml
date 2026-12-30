(* libraries: test/unit xml mathml *)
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

  fun testIntentAndValidationHardening () =
    let
      (* Chained intent calls f()()()... enforce maxIntentDepth *)
      val tightLim : MathmlLimits.limits = {
        maxDepth = 16, maxNodes = 64, maxTokenChars = 128,
        maxShareExpansions = 16, maxTableCells = 64, maxMstackCells = 64,
        maxIntentDepth = 4, maxEvalSteps = 256
      }
      val chainedBlocked =
        (ignore (MathmlIntent.parseWith tightLim "f()()()()()()"); false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true
             | _ => false

      (* Trailing comma in intent application rejected *)
      val trailingCommaBlocked =
        (ignore (MathmlIntent.parse "power($x, )"); false)
        handle MathmlError.Error {kind = MathmlError.IntentError, ...} => true
             | _ => false

      (* Head-attached properties (:infix, @infix, :postfix, :prefix, :silent) honored by toSpeech *)
      val infixDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mrow intent=\"plus:infix($a, $b)\"><mi arg=\"a\">x</mi><mo>+</mo><mi arg=\"b\">y</mi></mrow></math>"
      )
      val atHintDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mrow intent=\"times@infix($a, $b)\"><mi arg=\"a\">x</mi><mo>*</mo><mi arg=\"b\">y</mi></mrow></math>"
      )
      val postDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mrow intent=\"factorial:postfix($n)\"><mi arg=\"n\">n</mi><mo>!</mo></mrow></math>"
      )
      val silentDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mrow intent=\"group:silent($a, $b)\"><mi arg=\"a\">x</mi><mi arg=\"b\">y</mi></mrow></math>"
      )
      val spInfix = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} infixDoc
      val spAtHint = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} atHintDoc
      val spPost = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} postDoc
      val spSilent = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} silentDoc

      (* Bare no-namespace <math><mfrac><mi>onlyOne</mi></mfrac></math> arity bug caught by validate! *)
      val bareBadArity = MathmlXml.parse "<math><mfrac><mi>onlyOne</mi></mfrac></math>"
      val bareArityRejected = not (MathmlValidate.isValid MathmlTypes.MathmlCore bareBadArity)

      (* Obfuscated control-char javascript: href & href on <math> and inside <mtable> rejected *)
      val obfHref = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mi href=\"java&#9;script:alert(1)\">x</mi></math>"
      val rootHref = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" href=\"javascript:alert(1)\"><mi>x</mi></math>"
      val tblHref = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mtable><mtr><mtd><mi href=\"vbscript:x\">x</mi></mtd></mtr></mtable></math>"

      (* Nested intent validation does not duplicate diagnostics *)
      val nestedBadIntent = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mrow intent=\"outer($a)\"><mrow arg=\"a\" intent=\"inner($missing)\"><mi>x</mi></mrow></mrow></math>"
      )
      val nestedErrs = List.filter (fn d => #code d = "MML-INTENT") (MathmlValidate.validate MathmlTypes.Mathml4 nestedBadIntent)

      (* Strict Content rejects pragmatic <cn type="rational"> *)
      val pragRat = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><cn type=\"rational\">1<sep/>2</cn></math>"
      val strictRatRejected = not (MathmlValidate.isValid MathmlTypes.Mathml3StrictContent pragRat)
    in
      check ("Chained intent calls f()()() enforce maxIntentDepth", chainedBlocked);
      check ("Trailing comma in intent argument list rejected", trailingCommaBlocked);
      check ("Head-attached intent properties (:infix, @infix, :postfix, :silent) work in speech",
             spInfix = "x plus y" andalso spAtHint = "x times y"
             andalso spPost = "n factorial" andalso spSilent = "x y");
      check ("Bare un-namespaced <math><mfrac> arity error rejected by MathmlValidate.validate",
             bareArityRejected);
      check ("Control-char obfuscated href, root <math href>, and <mtable> href all rejected",
             not (MathmlValidate.isValid MathmlTypes.Mathml3Full obfHref)
             andalso not (MathmlValidate.isValid MathmlTypes.Mathml3Full rootHref)
             andalso not (MathmlValidate.isValid MathmlTypes.Mathml3Full tblHref));
      check ("Nested intent error reported exactly once (no O(D*N) duplicates)",
             length nestedErrs = 1);
      check ("Pragmatic <cn type=\"rational\"> rejected in Mathml3StrictContent",
             strictRatRejected)
    end

  val tests =
    Test.describe "mathml/intent_and_validate"
      [Test.it "mathml4-intent-and-speech" testIntentAndSpeech,
       Test.it "multi-profile-relaxng-validation" testMultiProfileValidation,
       Test.it "intent-and-validation-hardening" testIntentAndValidationHardening]
end

structure MathmlIntentValidateMain = Main (struct val name = "mathml/intent_and_validate" val tests = MathmlIntentValidateTests.tests end)
val () = MathmlIntentValidateMain.main ()
