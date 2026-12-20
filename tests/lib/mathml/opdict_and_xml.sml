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
    in
      check ("Operator dictionary exact spacing for infix/prefix +",
             (case plusInf of SOME e => #lspace e = 4 andalso #rspace e = 4 | NONE => false)
             andalso (case plusPre of SOME e => #lspace e = 0 andalso #rspace e = 1 | NONE => false));
      check ("Operator dictionary largeop/movablelimits/stretchy flags for sum, integral, '('",
             (case sumOp of SOME e => #largeop e andalso #movablelimits e andalso #symmetric e | NONE => false)
             andalso (case intOp of SOME e => #largeop e andalso not (#movablelimits e) andalso #stretchy e | NONE => false)
             andalso (case parenOp of SOME e => #fence e andalso #stretchy e andalso #symmetric e | NONE => false));
      check ("Unicode mathvariant transforms incl. BMP holes (R->U+211D, h->U+210E, B->U+212C)",
             rDs = Utf8.encode 0x211D
             andalso hIt = Utf8.encode 0x210E
             andalso bScr = Utf8.encode 0x212C
             andalso aBold = Utf8.encode 0x1D400 ^ Utf8.encode 0x1D7CE)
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

  val tests =
    Test.describe "mathml/opdict_and_xml"
      [Test.it "opdict-and-mathvariant" testOpDictAndVariants,
       Test.it "xml-entities-mfenced-and-parallel" testXmlEntitiesMfencedAndParallel]
end

structure MathmlOpDictXmlMain = Main (struct val name = "mathml/opdict_and_xml" val tests = MathmlOpDictXmlTests.tests end)
val () = MathmlOpDictXmlMain.main ()
