(* Parse Pragmatic Content MathML, rewrite to Strict Content MathML (section 4.6),
   symbolically differentiate, evaluate with 128-bit certified RealBall arithmetic,
   and render to Presentation MathML (ctop) and LaTeX. *)
structure ContentCasAndCtop =
struct
  fun main () =
    let
      val src =
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/>"
        ^ "<apply><power/><ci>x</ci><cn type=\"integer\">3</cn></apply>"
        ^ "<apply><sin/><ci>x</ci></apply>"
        ^ "</apply></math>"
      val doc = MathmlXml.parse src
      val strictDoc = MathmlContent.documentToStrict MathmlLimits.defaults doc
      val strictOk = MathmlValidate.isValid MathmlTypes.Mathml3StrictContent strictDoc
      val expr = hd (#body doc)
      val deriv = MathmlEval.diff {var = "x"} expr
      val ball = MathmlEval.evalBall {
        env = [("x", RealBall.fromRealExact 0.5)],
        precisionBits = 128,
        limits = MathmlLimits.defaults
      } deriv
      val mid = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid ball)
      val expected = 0.75 + Math.cos 0.5
      val presDoc = MathmlContent.documentToPresentation MathmlLimits.defaults (MathmlBuild.math MathmlTypes.Block [deriv])
      val latex = MathmlLatex.toLatex presDoc
    in
      if not strictOk orelse Real.abs (mid - expected) > 1e~12 then
        raise Fail "content_cas_and_ctop: verification failed"
      else
        print ("mathml/content_cas_and_ctop: strictOk=true d/dx(x^3+sin x)|_{0.5}="
               ^ Real.fmt (StringCvt.FIX (SOME 6)) mid
               ^ " latex=" ^ latex ^ "\n")
    end
end

val () = ContentCasAndCtop.main ()
