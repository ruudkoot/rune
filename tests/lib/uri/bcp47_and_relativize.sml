(* libraries: test/unit uri xml *)
(* Unit tests for M1 cross-library refactors: Bcp47 (RFC 5646 / RFC 4647),
   Uri.relativize, and Xml.canonicalNodes / Xml.inScopeNamespaces
   (docs/plans/lib/rdf.md, M1). *)
structure Bcp47AndRelativizeTests =
struct
  val check = Expect.that

  fun testBcp47 () =
    (check ("Bcp47 parses and canonicalizes full RFC 5646 tags",
            Bcp47.canonicalize "ZH-hans-cn" = SOME "zh-Hans-CN"
            andalso Bcp47.canonicalize "de-CH-1901" = SOME "de-CH-1901"
            andalso Bcp47.canonicalize "sl-rozaj-biske" = SOME "sl-rozaj-biske"
            andalso Bcp47.canonicalize "en-US-u-ca-gregory-x-foo" = SOME "en-US-u-ca-gregory-x-foo"
            andalso Bcp47.canonicalize "x-default" = SOME "x-default"
            andalso Bcp47.isValid "i-klingon");
     check ("Bcp47 rejects malformed tags and duplicate extensions/variants",
            not (Bcp47.isValid "")
            andalso not (Bcp47.isValid "en-")
            andalso not (Bcp47.isValid "a-b")
            andalso not (Bcp47.isValid "en-u-a-u-b")
            andalso not (Bcp47.isValid "de-1901-1901"));
     check ("Bcp47 RFC 4647 Basic & Extended language-range matching",
            Bcp47.matchBasic {tag = "en-US", range = "en"}
            andalso Bcp47.matchBasic {tag = "fr-CA", range = "*"}
            andalso not (Bcp47.matchBasic {tag = "en-US", range = "en-GB"})
            andalso Bcp47.matchExtended {tag = "de-Latn-DE-1996", range = "de-*-DE"}
            andalso Bcp47.matchExtended {tag = "zh-Hant-TW", range = "*-Hant"}
            andalso not (Bcp47.matchExtended {tag = "de-x-DE", range = "de-DE"})))

  fun testUriRelativizeAndXmlCanonicalNodes () =
    let
      val base = Uri.parse (Uri.Rfc3987, "http://example.org/a/b/c")
      val targets = [
        "http://example.org/a/b/d",
        "http://example.org/a/x/y?q=1#frag",
        "http://example.org/a/b/c#here",
        "http://example.org/a/b/c",
        "http://other.org/z"
      ]
      val rtOk = List.all (fn s =>
        let
          val t = Uri.parse (Uri.Rfc3987, s)
          val rel = Uri.relativize {base = base, target = t}
          val back = Uri.resolve {base = base, reference = rel}
        in Uri.toString back = Uri.toString t end) targets

      val xmlDoc = Xml.parse "<rdf:Description xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://example.org/\" xmlns:unused=\"http://unused/\"><ex:p>hello <ex:b z=\"2\" a=\"1\"/><!--drop--></ex:p></rdf:Description>"
      val rootNs = Xml.inScopeNamespaces ([], #root xmlDoc)
      val propEl = hd (Xml.childElements (#root xmlDoc))
      val propNs = Xml.inScopeNamespaces (rootNs, propEl)
      val c14n = Xml.canonicalNodes (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, propNs) (#children propEl)
    in
      check ("Uri.relativize is a left inverse of Uri.resolve",
             rtOk andalso Uri.toString (Uri.relativize {base = base, target = Uri.parse (Uri.Rfc3987, "http://example.org/a/x/y")}) = "../x/y");
      check ("Xml.canonicalNodes applies Exclusive C14N 1.0 to mixed node lists without unused prefixes",
             c14n = "hello <ex:b xmlns:ex=\"http://example.org/\" a=\"1\" z=\"2\"></ex:b>")
    end

  val tests =
    Test.describe "uri/bcp47_and_relativize"
      [Test.it "bcp47" testBcp47,
       Test.it "uri-relativize-and-xml-canonical-nodes" testUriRelativizeAndXmlCanonicalNodes]
end

structure Bcp47AndRelativizeMain = Main (struct val name = "uri/bcp47_and_relativize" val tests = Bcp47AndRelativizeTests.tests end)
val () = Bcp47AndRelativizeMain.main ()
