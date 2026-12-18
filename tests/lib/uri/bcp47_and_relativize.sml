(* libraries: test/unit uri xml *)
(* Unit tests for Uri.relativize and Xml.canonicalNodes / Xml.inScopeNamespaces
   (docs/plans/lib/rdf.md, M1). *)
structure Bcp47AndRelativizeTests =
struct
  val check = Expect.that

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
      [Test.it "uri-relativize-and-xml-canonical-nodes" testUriRelativizeAndXmlCanonicalNodes]
end

structure Bcp47AndRelativizeMain = Main (struct val name = "uri/bcp47_and_relativize" val tests = Bcp47AndRelativizeTests.tests end)
val () = Bcp47AndRelativizeMain.main ()
