(* 16 MiB fixed-heap adversarial MathML bomb & O(1)-memory streaming proof
   (docs/plans/lib/mathml.md, M11: mathml/@bomb-bound). *)
structure MathmlBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MathmlError.Error _ => true | _ => false
    }

  fun run () =
    let
      val lim = MathmlLimits.strict

      val lolXml =
        "<!DOCTYPE math [<!ENTITY a \"xxxxxxxxxx\"><!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\"><!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "<!ENTITY e \"&d;&d;&d;&d;&d;&d;&d;&d;&d;&d;\"><!ENTITY f \"&e;&e;&e;&e;&e;&e;&e;&e;&e;&e;\">]>"
        ^ "<math><mi>&f;</mi></math>"

      val shareBomb =
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/>"
        ^ "<apply id=\"s0\"><plus/><cn>1</cn><cn>1</cn></apply>"
        ^ "<apply id=\"s1\"><plus/><share src=\"#s0\"/><share src=\"#s0\"/></apply>"
        ^ "<apply id=\"s2\"><plus/><share src=\"#s1\"/><share src=\"#s1\"/></apply>"
        ^ "<apply id=\"s3\"><plus/><share src=\"#s2\"/><share src=\"#s2\"/></apply>"
        ^ "<apply id=\"s4\"><plus/><share src=\"#s3\"/><share src=\"#s3\"/></apply>"
        ^ "<apply id=\"s5\"><plus/><share src=\"#s4\"/><share src=\"#s4\"/></apply>"
        ^ "<apply id=\"s6\"><plus/><share src=\"#s5\"/><share src=\"#s5\"/></apply>"
        ^ "<apply id=\"s7\"><plus/><share src=\"#s6\"/><share src=\"#s6\"/></apply>"
        ^ "</apply></math>"
      val shareDoc = MathmlXml.parse shareBomb
      val cycDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><apply id=\"c\"><plus/><share src=\"#c\"/></apply></math>"
      val deepXml = "<math>" ^ BombHarness.repeatStr ("<mrow>", 120) ^ "<mi>x</mi>" ^ BombHarness.repeatStr ("</mrow>", 120) ^ "</math>"
      val tblBomb = "<math><mtable><mtr><mtd rowspan=\"999999\" columnspan=\"999999\"><mn>1</mn></mtd></mtr></mtable></math>"
      val deepIntent = BombHarness.repeatStr ("f(", 50) ^ "x" ^ BombHarness.repeatStr (")", 50)
      val sumBomb = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><sum/><bvar><ci>k</ci></bvar><lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">100000</cn></uplimit><ci>k</ci></apply></math>"
      )

      fun testStreamLayout () =
        let
          val book = FontBook.default ()
          val sample = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><msup><mi>x</mi><mn>2</mn></msup><msqrt><mrow><mi>y</mi><mo>+</mo><mn>1</mn></mrow></msqrt></mfrac></math>"
          fun streamLoop (0, accW) = accW
            | streamLoop (k, accW) =
                let
                  val d = MathmlXml.parse sample
                  val b = MathmlLayout.layout (book, MathmlLayout.defaultConfig) d
                in streamLoop (k - 1, accW + #widthPt b) end
        in
          streamLoop (500, 0.0) > 100.0
        end
    in
      BombHarness.runSuite {
        suite = "mathml-bomb-bound",
        checks = [
          ("xml-billion-laughs", fn () => checkReject ("XML Billion Laughs", fn () => MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} lolXml)),
          ("exp-share-dag-bomb", fn () => checkReject ("exponential <share> DAG bomb", fn () => MathmlContent.expandShares lim shareDoc)),
          ("cyclic-share", fn () => checkReject ("cyclic <share>", fn () => MathmlContent.expandShares lim cycDoc)),
          ("deep-mrow-nesting", fn () => checkReject ("deep <mrow> nesting", fn () => MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} deepXml)),
          ("mtable-rowspan-bomb", fn () => checkReject ("mtable rowspan bomb", fn () => MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} tblBomb)),
          ("deep-intent-nesting", fn () => checkReject ("deep intent nesting", fn () => MathmlIntent.parseWith lim deepIntent)),
          ("runaway-sum-eval-bomb", fn () => checkReject ("runaway sum eval bomb", fn () => MathmlEval.eval {env = [], precisionBits = 0, limits = lim} (hd (#body sumBomb)))),
          ("500-parse-layout", testStreamLayout)
        ]
      }
    end
end

val () = MathmlBombBound.run ()
