(* libraries: test/unit test/property binary calendar asn1 crypto *)
(* QuickCheck properties for lib/pki invariants (docs/plans/lib/pki.md, M12). *)
structure PkiPropTests =
struct
  val cfg = {
    tests = 40, maxSize = 15, maxDiscards = 200, maxShrinks = 20,
    seed = SOME (0w20261214 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }
  fun propOk (label, prop) = Expect.that (label, Check.passed (Check.check cfg label prop))

  fun runProps () =
    let
      val labelAlpha = Vector.fromList (String.explode "abcdefghijklmnopqrstuvwxyz0123456789")
      val lblArb = {
        gen = Gen.map (fn idxs => String.implode (List.map (fn i => Vector.sub (labelAlpha, i)) idxs))
                (Gen.listOf (Gen.intRange (1, 10)) (Gen.intRange (0, 35))),
        co = Co.string,
        show = Show.string,
        eq = SOME (op=)
      }

      val () = propOk ("PkiName DER + RFC 4514 roundtrip",
        Prop.forAll lblArb (fn cn =>
          let
            val nm = PkiName.fromRfc4514 ("CN=" ^ cn ^ ",O=Rune")
            val rt = PkiName.parseDer (PkiName.encodeDer nm)
          in Prop.holds (PkiName.equal (nm, rt) andalso PkiName.commonNames rt = [cn]) end))

      val () = propOk ("PkiHost wildcard single-label soundness",
        Prop.forAll (Arb.pair (lblArb, lblArb)) (fn (a, b) =>
          let
            val pat = "*." ^ b ^ ".example"
            val good = a ^ "." ^ b ^ ".example"
            val tooDeep = "x." ^ good
          in
            Prop.holds (PkiHost.matchDnsPattern {pattern = pat, host = good}
                        andalso not (PkiHost.matchDnsPattern {pattern = pat, host = tooDeep})
                        andalso not (PkiHost.matchDnsPattern {pattern = pat, host = b ^ ".example"}))
          end))
    in () end

  val tests = Test.describe "pki/props" [Test.it "quickcheck-properties" runProps]
end

structure PkiPropMain = Main (struct val name = "pki/props" val tests = PkiPropTests.tests end)
val () = PkiPropMain.main ()
