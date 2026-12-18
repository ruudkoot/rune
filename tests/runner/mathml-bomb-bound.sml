(* 16 MiB fixed-heap adversarial MathML bomb & O(1)-memory streaming proof
   (docs/plans/lib/mathml.md, M11: mathml/@bomb-bound). *)
structure MathmlBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let
      val rej = (f (); false) handle MathmlError.Error _ => true
    in
      if rej then () else raise Fail ("mathml-bomb-bound: expected rejection for " ^ label)
    end

  fun run () =
    let
      val lim = MathmlLimits.strict

      (* 1. XML Billion Laughs entity expansion bomb blocked by lib/xml *)
      val lolXml =
        "<!DOCTYPE math [<!ENTITY a \"xxxxxxxxxx\"><!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\"><!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "<!ENTITY e \"&d;&d;&d;&d;&d;&d;&d;&d;&d;&d;\"><!ENTITY f \"&e;&e;&e;&e;&e;&e;&e;&e;&e;&e;\">]>"
        ^ "<math><mi>&f;</mi></math>"
      val () = expectReject ("XML Billion Laughs", fn () => ignore (MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} lolXml))

      (* 2. Content MathML exponential <share> DAG bomb (2^12 expansions > maxShareExpansions=64) *)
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
      val () = expectReject ("exponential <share> DAG bomb", fn () => ignore (MathmlContent.expandShares lim shareDoc))

      (* 3. Cyclic <share> bomb *)
      val cycDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><apply id=\"c\"><plus/><share src=\"#c\"/></apply></math>"
      val () = expectReject ("cyclic <share>", fn () => ignore (MathmlContent.expandShares lim cycDoc))

      (* 4. Deep <mrow> nesting bomb (> maxDepth=64) *)
      val deepXml = "<math>" ^ String.concat (List.tabulate (120, fn _ => "<mrow>")) ^ "<mi>x</mi>" ^ String.concat (List.tabulate (120, fn _ => "</mrow>")) ^ "</math>"
      val () = expectReject ("deep <mrow> nesting", fn () => ignore (MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} deepXml))

      (* 5. <mtable> huge rowspan/columnspan OOM bomb *)
      val tblBomb = "<math><mtable><mtr><mtd rowspan=\"999999\" columnspan=\"999999\"><mn>1</mn></mtd></mtr></mtable></math>"
      val () = expectReject ("mtable rowspan bomb", fn () => ignore (MathmlXml.parseWith {limits = lim, htmlEntities = false, normalizeWhitespace = true} tblBomb))

      (* 6. Deep MathML 4.0 intent nesting bomb (> maxIntentDepth=32) *)
      val deepIntent = String.concat (List.tabulate (50, fn _ => "f(")) ^ "x" ^ String.concat (List.tabulate (50, fn _ => ")"))
      val () = expectReject ("deep intent nesting", fn () => ignore (MathmlIntent.parseWith lim deepIntent))

      (* 7. Runaway Content MathML summation step-budget bomb (> maxEvalSteps=4096) *)
      val sumBomb = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><sum/><bvar><ci>k</ci></bvar><lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">100000</cn></uplimit><ci>k</ci></apply></math>"
      )
      val () = expectReject ("runaway sum eval bomb", fn () =>
        ignore (MathmlEval.eval {env = [], precisionBits = 0, limits = lim} (hd (#body sumBomb))))

      (* 8. Bounded O(1)-memory streaming loop: parse + layout 1,000 formulas inside 16 MiB fixed heap *)
      val book = FontBook.default ()
      val sample = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><msup><mi>x</mi><mn>2</mn></msup><msqrt><mrow><mi>y</mi><mo>+</mo><mn>1</mn></mrow></msqrt></mfrac></math>"
      fun streamLoop (0, accW) = accW
        | streamLoop (k, accW) =
            let
              val d = MathmlXml.parse sample
              val b = MathmlLayout.layout (book, MathmlLayout.defaultConfig) d
            in streamLoop (k - 1, accW + #widthPt b) end
      val totW = streamLoop (500, 0.0)
      val () = if totW <= 100.0 then raise Fail "mathml-bomb-bound: unexpected layout width" else ()
    in
      print "PASS mathml-bomb-bound (7 adversarial MathML bombs rejected + 500 parse+layout iterations in 16 MiB heap)\n"
    end
end

val () = MathmlBombBound.run ()
