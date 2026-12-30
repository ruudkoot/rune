(* libraries: test/unit unicode *)
(* Unit tests for Bcp47 (RFC 5646 / RFC 4647) in lib/unicode. *)
structure Bcp47Test =
struct
  val check = Expect.that

  fun testParseAndCanonicalize () =
    (check ("canonicalize full tags",
            Bcp47.canonicalize "ZH-hans-cn" = SOME "zh-Hans-CN"
            andalso Bcp47.canonicalize "de-CH-1901" = SOME "de-CH-1901"
            andalso Bcp47.canonicalize "sl-rozaj-biske" = SOME "sl-rozaj-biske"
            andalso Bcp47.canonicalize "en-US-u-ca-gregory-x-foo" = SOME "en-US-u-ca-gregory-x-foo"
            andalso Bcp47.canonicalize "x-default" = SOME "x-default"
            andalso Bcp47.isValid "i-klingon");
     check ("grandfathered RFC 5646 section 2.1.1 canonical casing",
            Bcp47.canonicalize "en-gb-oed" = SOME "en-GB-oed"
            andalso Bcp47.canonicalize "sgn-be-fr" = SOME "sgn-BE-FR"
            andalso Bcp47.canonicalize "sgn-be-nl" = SOME "sgn-BE-NL"
            andalso Bcp47.canonicalize "sgn-ch-de" = SOME "sgn-CH-DE"
            andalso Bcp47.canonicalize "I-KLINGON" = SOME "i-klingon");
     check ("parse components",
            case Bcp47.parse "zh-Hans-CN" of
              SOME t => #language t = "zh" andalso #script t = SOME "Hans" andalso #region t = SOME "CN"
            | NONE => false);
     check ("reject malformed tags and duplicates",
            not (Bcp47.isValid "")
            andalso not (Bcp47.isValid "en-")
            andalso not (Bcp47.isValid "a-b")
            andalso not (Bcp47.isValid "en-u-a-u-b")
            andalso not (Bcp47.isValid "de-1901-1901"));
     check ("isXsdLanguage",
            Bcp47.isXsdLanguage "en-US"
            andalso not (Bcp47.isXsdLanguage "123")
            andalso not (Bcp47.isXsdLanguage "")))

  fun testMatching () =
    check ("RFC 4647 Basic & Extended matching",
           Bcp47.matchBasic {tag = "en-US", range = "en"}
           andalso Bcp47.matchBasic {tag = "fr-CA", range = "*"}
           andalso not (Bcp47.matchBasic {tag = "", range = "*"})
           andalso not (Bcp47.matchBasic {tag = "en-US", range = "en-GB"})
           andalso Bcp47.matchExtended {tag = "de-DE", range = "de-*-DE"}
           andalso Bcp47.matchExtended {tag = "de-Latn-DE", range = "de-*-DE"}
           andalso Bcp47.matchExtended {tag = "de-Latn-DE-1996", range = "de-*-DE"}
           andalso Bcp47.matchExtended {tag = "zh-Hant-TW", range = "*-Hant"}
           andalso not (Bcp47.matchExtended {tag = "de", range = "de-*-DE"})
           andalso not (Bcp47.matchExtended {tag = "de-Deva", range = "de-*-DE"})
           andalso not (Bcp47.matchExtended {tag = "de-x-DE", range = "de-DE"}))

  val tests =
    Test.describe "unicode/bcp47"
      [Test.it "parse-and-canonicalize" testParseAndCanonicalize,
       Test.it "matching" testMatching]
end

structure Bcp47Main = Main (struct val name = "unicode/bcp47" val tests = Bcp47Test.tests end)
val () = Bcp47Main.main ()
