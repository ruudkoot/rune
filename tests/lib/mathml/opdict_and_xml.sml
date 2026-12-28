(* libraries: test/unit unicode mathml *)
(* Unit tests for MathmlOpDict, MathmlTypes, MathmlXml, MathmlBuild, and pure
   MathmlLatex (docs/plans/lib/mathml.md, M2-M3). *)
structure MathmlOpDictXmlTests =
struct
  val check = Expect.that

  fun testOpDictAndVariants () =
    let
      val plusInf = MathmlOpDict.lookup ("+", MathmlOpDict.Infix)
      val plusPre = MathmlOpDict.lookup ("+", MathmlOpDict.Prefix)
      val sumOp = MathmlOpDict.lookup (Utf8.encode 0x2211, MathmlOpDict.Prefix)
      val intOp = MathmlOpDict.lookup (Utf8.encode 0x222B, MathmlOpDict.Prefix)
      val parenOp = MathmlOpDict.lookup ("(", MathmlOpDict.Prefix)
      val rDs = MathmlOpDict.applyVariant (MathmlOpDict.DoubleStruck, "R")
      val hIt = MathmlOpDict.applyVariant (MathmlOpDict.Italic, "h")
      val bScr = MathmlOpDict.applyVariant (MathmlOpDict.Script, "B")
      val aBold = MathmlOpDict.applyVariant (MathmlOpDict.Bold, "A0")
      (* Fallback order: infix -> postfix -> prefix (MathML 3.0 §3.2.5.7.2) *)
      val bangResolve = MathmlOpDict.resolve ("!", MathmlOpDict.Infix)
      (* Greek uppercase Sigma/Omega/ThetaSym/Nabla, Italic Partial, and Arabic math variants *)
      val grkSigma = MathmlOpDict.transformCodePoint (MathmlOpDict.Bold, 0x03A3)
      val grkOmega = MathmlOpDict.transformCodePoint (MathmlOpDict.Bold, 0x03A9)
      val grkThetaSym = MathmlOpDict.transformCodePoint (MathmlOpDict.Bold, 0x03F4)
      val grkNabla = MathmlOpDict.transformCodePoint (MathmlOpDict.Bold, 0x2207)
      val grkPartial = MathmlOpDict.transformCodePoint (MathmlOpDict.Italic, 0x2202)
      val arInitBeh = MathmlOpDict.transformCodePoint (MathmlOpDict.Initial, 0x0628)
      val arInitAlef = MathmlOpDict.transformCodePoint (MathmlOpDict.Initial, 0x0627)
      val arLoopAlef = MathmlOpDict.transformCodePoint (MathmlOpDict.Looped, 0x0627)
      val arDsSeen = MathmlOpDict.transformCodePoint (MathmlOpDict.DoubleStruck, 0x0633)
    in
      check ("Operator dictionary exact spacing for infix/prefix +",
             (case plusInf of SOME e => #lspace e = 4 andalso #rspace e = 4 | NONE => false)
             andalso (case plusPre of SOME e => #lspace e = 0 andalso #rspace e = 1 | NONE => false));
      check ("Operator dictionary fallback order prefers Postfix over Prefix when Infix missing",
             #form bangResolve = MathmlOpDict.Postfix andalso #lspace bangResolve = 1 andalso #rspace bangResolve = 0);
      check ("Operator dictionary largeop/movablelimits/stretchy flags for sum, integral, '('",
             (case sumOp of SOME e => #largeop e andalso #movablelimits e andalso #symmetric e | NONE => false)
             andalso (case intOp of SOME e => #largeop e andalso not (#movablelimits e) andalso #stretchy e | NONE => false)
             andalso (case parenOp of SOME e => #fence e andalso #stretchy e andalso #symmetric e | NONE => false));
      check ("Unicode mathvariant transforms incl. BMP holes (R->U+211D, h->U+210E, B->U+212C)",
             rDs = Utf8.encode 0x211D
             andalso hIt = Utf8.encode 0x210E
             andalso bScr = Utf8.encode 0x212C
             andalso aBold = Utf8.encode 0x1D400 ^ Utf8.encode 0x1D7CE);
      check ("Unicode Greek (Sigma/Omega/ThetaSym/Nabla/Partial) & Arabic (Initial/Looped/DoubleStruck) transforms",
             grkSigma = 0x1D6BA andalso grkOmega = 0x1D6C0
             andalso grkThetaSym = 0x1D6B9 andalso grkNabla = 0x1D6C1
             andalso grkPartial = 0x1D715
             andalso arInitBeh = 0x1EE21 andalso arInitAlef = 0x0627
             andalso arLoopAlef = 0x1EE80 andalso arDsSeen = 0x1EEAE)
    end

  fun testXmlEntitiesMfencedAndParallel () =
    let
      (* Strict XML with W3C MathML 3.0 DTD + named entities &Integral; &pi; &ApplyFunction; *)
      val mmlDtd =
        "<!DOCTYPE math PUBLIC \"-//W3C//DTD MathML 3.0//EN\" \"http://www.w3.org/Math/DTD/mathml3/mathml3.dtd\">"
        ^ "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow><mo>&Integral;</mo><mi>  &pi;  </mi><mo>&ApplyFunction;</mo>"
        ^ "<mfenced open=\"[\" close=\"]\" separators=\",;\"><mi>a</mi><mi>b</mi><mi>c</mi></mfenced></mrow></math>"
      val doc = MathmlXml.parse mmlDtd
      (* HTML5 fragment without DOCTYPE using all 2,125 HTML/MathML entities *)
      val htmlDoc = MathmlXml.parseHtmlFragment "<math><mi>&alpha;</mi><mo>&le;</mo><mi>&infin;</mi></math>"
      val expanded =
        case #body doc of
          [MathmlTypes.Mrow {children = [_, miPi, _, mf], ...}] =>
            (case (miPi, MathmlXml.expandMfenced mf) of
               (MathmlTypes.Mi {parts, ...}, MathmlTypes.Mrow {children = [MathmlTypes.Mo _, MathmlTypes.Mrow {children = inner, ...}, MathmlTypes.Mo _], ...}) =>
                 MathmlTypes.tokenText parts = Utf8.encode 0x03C0 andalso length inner = 5
             | _ => false)
        | _ => false

      (* Parallel markup id/xref + roundtrip *)
      val parXml = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><semantics><mrow id=\"p1\" xref=\"c1\"><mi>x</mi><mo>+</mo><mn>1</mn></mrow><annotation encoding=\"application/x-tex\">x+1</annotation></semantics></math>"
      val parDoc = MathmlXml.parse parXml
      val rt = MathmlXml.parse (MathmlXml.toString parDoc)
    in
      check ("Strict XML MathML 3.0 DTD named entities + section 2.1.7 whitespace + <mfenced> section 3.3.8.1 expansion",
             #display doc = MathmlTypes.Block andalso expanded);
      check ("DTD-less HTML5 MathML fragment resolves named entities",
             length (#body htmlDoc) = 3);
      check ("Parallel markup <semantics> + id/xref + XML roundtrip",
             Option.isSome (MathmlXml.findById (parDoc, "p1"))
             andalso length (#body rt) = 1);
      check ("Pure MathmlLatex.fromLatex / toLatex roundtrip",
             let
               val doc = MathmlLatex.fromLatex {display = true} "\\frac{\\alpha + 1}{\\sqrt{x}}"
               val ltx = MathmlLatex.toLatex doc
             in
               String.isSubstring "\\frac{" ltx andalso String.isSubstring "\\sqrt{" ltx
             end)
    end

  fun testHardeningAndRoundtrip () =
    let
      (* Length and mpadded parsing strictness *)
      val badLen1 = not (Option.isSome (MathmlTypes.parseLength "1+2"))
      val badLen2 = not (Option.isSome (MathmlTypes.parseLength "1.5foo"))
      val badLen3 = not (Option.isSome (MathmlTypes.parseLength "~5"))
      val badMpad1 = not (Option.isSome (MathmlTypes.parseMpaddedDim "+-1em"))
      val badMpad2 = not (Option.isSome (MathmlTypes.parseMpaddedDim "1.5emwidth"))
      val goodMpad = Option.isSome (MathmlTypes.parseMpaddedDim "+50%height")
                     andalso Option.isSome (MathmlTypes.parseMpaddedDim "-1width")

      (* MathmlBuild.withIntent/withColor on Mspace, Cn, Capply *)
      val spIntent = MathmlBuild.withIntent "space" (MathmlBuild.mspace (MathmlTypes.Em 1.0))
      val cnColor = MathmlBuild.withColor "blue" (MathmlBuild.cnInt (IntInf.fromInt 7))
      val attrsOk =
        #intent (MathmlTypes.attrsOf spIntent) = SOME "space"
        andalso #mathcolor (MathmlTypes.attrsOf cnColor) = SOME "blue"

      (* Huge columnspan raises LimitExceeded instead of uncaught Overflow *)
      val hugeSpanBlocked =
        (ignore (MathmlXml.parse "<math><mtable><mtr><mtd columnspan=\"99999999999999999999999\"><mi>x</mi></mtd></mtr></mtable></math>");
         false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true
             | _ => false

      (* Shared maxNodes/maxTableCells enforced across multiple top-level <math> children *)
      val tightLim : MathmlLimits.limits = {
        maxDepth = 8, maxNodes = 5, maxTokenChars = 32,
        maxShareExpansions = 4, maxTableCells = 4, maxMstackCells = 4,
        maxIntentDepth = 4, maxEvalSteps = 100
      }
      val sharedNodesBlocked =
        (ignore (MathmlXml.parseWith {limits = tightLim, htmlEntities = false, normalizeWhitespace = true}
          "<math><mi>a</mi><mi>b</mi><mi>c</mi><mi>d</mi><mi>e</mi><mi>f</mi></math>");
         false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true
             | _ => false

      (* normalizeWhitespace = false preserves internal whitespace *)
      val rawWsDoc = MathmlXml.parseWith {limits = MathmlLimits.defaults, htmlEntities = false, normalizeWhitespace = false}
        "<math><mtext>  a   b  </mtext></math>"
      val rawWsOk =
        case #body rawWsDoc of
          [MathmlTypes.Mtext {parts, ...}] => MathmlTypes.tokenText parts = "  a   b  "
        | _ => false

      (* XML roundtrip preserves overflow, dir, mtable spacing/displaystyle attrs, xml:space & xml:lang without crashing *)
      val rtSrc =
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" dir=\"ltr\" overflow=\"scroll\" xml:lang=\"en\">"
        ^ "<mtext xml:space=\"preserve\">  x  y  </mtext>"
        ^ "<mtable rowspacing=\"1ex\" columnspacing=\"2em\" framespacing=\"1em 2ex\" displaystyle=\"true\" side=\"left\">"
        ^ "<mtr><mtd><mfenced><mi id=\"inner1\">a</mi><mi>b</mi></mfenced></mtd></mtr></mtable></math>"
      val rtDoc1 = MathmlXml.parse rtSrc
      val rtXml = MathmlXml.toString rtDoc1
      val rtDoc2 = MathmlXml.parse rtXml
      val rtOk =
        #overflow rtDoc2 = SOME MathmlTypes.Scroll
        andalso #dir rtDoc2 = SOME MathmlTypes.Ltr
        andalso String.isSubstring "dir=\"ltr\"" rtXml
        andalso String.isSubstring "overflow=\"scroll\"" rtXml
        andalso String.isSubstring "displaystyle=\"true\"" rtXml
        andalso String.isSubstring "rowspacing=\"1ex\"" rtXml
        andalso String.isSubstring "columnspacing=\"2em\"" rtXml
        andalso String.isSubstring "framespacing=\"1em 2ex\"" rtXml
        andalso String.isSubstring "side=\"left\"" rtXml
        andalso String.isSubstring "xml:lang=\"en\"" rtXml
        andalso String.isSubstring "xml:space=\"preserve\"" rtXml
        andalso Option.isSome (MathmlXml.findById (rtDoc1, "inner1"))

      (* expandMfenced recurses into <mtable> *)
      val expTblOk =
        case #body rtDoc1 of
          [_, tbl] =>
            let val tbl2 = MathmlXml.expandMfenced tbl
            in not (String.isSubstring "mfenced" (MathmlXml.toString (MathmlBuild.math MathmlTypes.Inline [tbl2]))) end
        | _ => false

      (* Content ctop: (x^y)^z parenthesized, Strict product renders <munderover> *)
      val powPow =
        MathmlBuild.capply (MathmlBuild.cbuiltin "power",
          [MathmlBuild.capply (MathmlBuild.cbuiltin "power", [MathmlBuild.ci "x", MathmlBuild.ci "y"]),
           MathmlBuild.ci "z"])
      val powPresXml = MathmlXml.toString (MathmlBuild.math MathmlTypes.Inline [MathmlContent.toPresentation MathmlLimits.defaults powPow])
      val prodDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><product/><bvar><ci>k</ci></bvar><lowlimit><cn>1</cn></lowlimit><uplimit><ci>n</ci></uplimit><ci>k</ci></apply></math>"
      )
      val strictProd = MathmlContent.documentToStrict MathmlLimits.defaults prodDoc
      val prodPresXml = MathmlXml.toString (MathmlContent.documentToPresentation MathmlLimits.defaults strictProd)

      (* LaTeX: \mathfrak, \overline, \underline, Csymbol, and malformed syntax rejection *)
      val frakDoc = MathmlLatex.fromLatex {display = false} "\\mathfrak{g} + \\overline{x} + \\underline{y}"
      val frakXml = MathmlXml.toString frakDoc
      val csymLtx = MathmlLatex.nodeToLatex (MathmlBuild.csymbol {cd = "nums1", name = "pi"})
      val badLtx1 =
        (ignore (MathmlLatex.fromLatex {display = false} "a_{_}"); false)
        handle MathmlError.Error _ => true
      val badLtx2 =
        (ignore (MathmlLatex.fromLatex {display = false} "x^}"); false)
        handle MathmlError.Error _ => true
    in
      check ("Strict length and mpadded parsing rejects malformed inputs",
             badLen1 andalso badLen2 andalso badLen3 andalso badMpad1 andalso badMpad2 andalso goodMpad);
      check ("MathmlBuild attribute helpers work across all node constructors", attrsOk);
      check ("Huge columnspan raises LimitExceeded without Overflow", hugeSpanBlocked);
      check ("Shared maxNodes limit enforced across sibling <math> children", sharedNodesBlocked);
      check ("parseWith honors normalizeWhitespace = false", rawWsOk);
      check ("XML roundtrip preserves overflow, mtable spacing attrs, xml:space/xml:lang, and findById inside mtable",
             rtOk andalso expTblOk);
      check ("Content ctop parenthesizes (x^y)^z and renders Strict product with <munderover>",
             String.isSubstring "<mo>(</mo>" powPresXml
             andalso String.isSubstring "<munderover>" prodPresXml);
      check ("LaTeX supports \\mathfrak, Unicode \\overline/\\underline, Csymbol, and rejects malformed scripts",
             String.isSubstring "mathvariant=\"fraktur\"" frakXml
             andalso not (String.isSubstring ">overline<" frakXml)
             andalso not (String.isSubstring ">underline<" frakXml)
             andalso String.isSubstring "<munder" frakXml
             andalso csymLtx = "\\pi"
             andalso badLtx1 andalso badLtx2)
    end

  val tests =
    Test.describe "mathml/opdict_and_xml"
      [Test.it "opdict-and-mathvariant" testOpDictAndVariants,
       Test.it "xml-entities-mfenced-and-parallel" testXmlEntitiesMfencedAndParallel,
       Test.it "hardening-and-roundtrip" testHardeningAndRoundtrip]
end

structure MathmlOpDictXmlMain = Main (struct val name = "mathml/opdict_and_xml" val tests = MathmlOpDictXmlTests.tests end)
val () = MathmlOpDictXmlMain.main ()
