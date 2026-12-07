(* libraries: test/unit unicode *)
(* Uri: RFC 3986 section 5.4 normal and abnormal reference resolution vectors,
   IPv6/IPv4/authority syntax, percent-encoding validation, RFC 3987 IRIs and
   iriToUri conversion. *)
structure UriSuite =
struct
  val check = Expect.that

  fun raisesInvalid (label, f) =
    Expect.raises (label, fn Uri.InvalidUri _ => true | _ => false, f)

  (* All 22 normal examples + 19 abnormal examples from RFC 3986 section 5.4 *)
  fun rfc3986Resolution () =
    let
      val base = Uri.parse (Uri.Rfc3986, "http://a/b/c/d;p?q")
      val cases = [
        (* Section 5.4.1 Normal Examples *)
        ("g:h",           "g:h"),
        ("g",             "http://a/b/c/g"),
        ("./g",           "http://a/b/c/g"),
        ("g/",            "http://a/b/c/g/"),
        ("/g",            "http://a/g"),
        ("//g",           "http://g"),
        ("?y",            "http://a/b/c/d;p?y"),
        ("g?y",           "http://a/b/c/g?y"),
        ("#s",            "http://a/b/c/d;p?q#s"),
        ("g#s",           "http://a/b/c/g#s"),
        ("g?y#s",         "http://a/b/c/g?y#s"),
        (";x",            "http://a/b/c/;x"),
        ("g;x",           "http://a/b/c/g;x"),
        ("g;x?y#s",       "http://a/b/c/g;x?y#s"),
        ("",              "http://a/b/c/d;p?q"),
        (".",             "http://a/b/c/"),
        ("./",            "http://a/b/c/"),
        ("..",            "http://a/b/"),
        ("../",           "http://a/b/"),
        ("../g",          "http://a/b/g"),
        ("../..",         "http://a/"),
        ("../../",        "http://a/"),
        ("../../g",       "http://a/g"),
        (* Section 5.4.2 Abnormal Examples *)
        ("../../../g",    "http://a/g"),
        ("../../../../g", "http://a/g"),
        ("/./g",          "http://a/g"),
        ("/../g",         "http://a/g"),
        ("g.",            "http://a/b/c/g."),
        (".g",            "http://a/b/c/.g"),
        ("g..",           "http://a/b/c/g.."),
        ("..g",           "http://a/b/c/..g"),
        ("./../g",        "http://a/b/g"),
        ("./g/.",         "http://a/b/c/g/"),
        ("g/./h",         "http://a/b/c/g/h"),
        ("g/../h",        "http://a/b/c/h"),
        ("g;x=1/./y",     "http://a/b/c/g;x=1/y"),
        ("g;x=1/../y",    "http://a/b/c/y"),
        ("g?y/./x",       "http://a/b/c/g?y/./x"),
        ("g?y/../x",      "http://a/b/c/g?y/../x"),
        ("g#s/./x",       "http://a/b/c/g#s/./x"),
        ("g#s/../x",      "http://a/b/c/g#s/../x"),
        ("http:g",        "http:g")
      ]
    in
      List.app (fn (refStr, expected) =>
        let
          val refUri = Uri.parse (Uri.Rfc3986, refStr)
          val got = Uri.toString (Uri.resolve {base = base, reference = refUri})
        in
          Expect.eq (fn s => s) ("resolve " ^ refStr, expected, fn () => got)
        end) cases;
      raisesInvalid ("resolve without base scheme", fn () =>
        Uri.resolve {base = Uri.parse (Uri.Rfc3986, "/relative/base"),
                     reference = Uri.parse (Uri.Rfc3986, "a")})
    end

  fun componentAndSyntaxChecks () =
    let
      val u = Uri.parse (Uri.Rfc3986, "https://user:pass@[2001:db8::1]:8443/path/to/doc?a=1&b=2#sec")
      val c = Uri.components u
    in
      check ("scheme", #scheme c = SOME "https");
      check ("authority", #authority c = SOME "user:pass@[2001:db8::1]:8443");
      check ("path", #path c = "/path/to/doc");
      check ("query", #query c = SOME "a=1&b=2");
      check ("fragment", #fragment c = SOME "sec");
      check ("hasScheme / isAbsolute", Uri.hasScheme u andalso not (Uri.isAbsolute u));
      check ("absolute without fragment", Uri.isAbsolute (Uri.parse (Uri.Rfc3986, "urn:isbn:0451450523")));
      check ("ipv6 mixed v4", Uri.isValid (Uri.Rfc3986, "http://[::ffff:192.0.2.128]/"));
      check ("ipv6 loopback", Uri.isValid (Uri.Rfc3986, "http://[::1]/"));
      check ("ipvfuture", Uri.isValid (Uri.Rfc3986, "http://[v1.fe80::a+en1]/"));
      check ("relative path with colon after slash", Uri.isValid (Uri.Rfc3986, "./a:b"));
      check ("empty relative uri", Uri.isValid (Uri.Rfc3986, ""));
      check ("bad space", not (Uri.isValid (Uri.Rfc3986, "http://example.org/a b")));
      check ("bad pct", not (Uri.isValid (Uri.Rfc3986, "http://example.org/%2")));
      check ("bad pct hex", not (Uri.isValid (Uri.Rfc3986, "http://example.org/%ZZ")));
      check ("bad scheme digit start", not (Uri.isValid (Uri.Rfc3986, "1http://a")));
      check ("bad colon in first relative segment", not (Uri.isValid (Uri.Rfc3986, "a_b:c")));
      check ("bad ipv6 double ::", not (Uri.isValid (Uri.Rfc3986, "http://[2001::db8::1]/")));
      check ("bad ipv6 too many groups", not (Uri.isValid (Uri.Rfc3986, "http://[1:2:3:4:5:6:7::8]/")));
      check ("bad port", not (Uri.isValid (Uri.Rfc3986, "http://example.org:abc/")));
      check ("non-ascii rejected in rfc3986", not (Uri.isValid (Uri.Rfc3986, "http://example.org/caf\195\169")))
    end

  fun iriChecks () =
    let
      val iri = Uri.parse (Uri.Rfc3987, "http://example.org/caf\195\169?q=\238\128\128#f")
      (* U+E000 is iprivate: allowed in iquery, forbidden in ipath / ifragment *)
      val asUri = Uri.iriToUri iri
    in
      check ("iri valid with ucschar and iprivate in query", Uri.toString iri = "http://example.org/caf\195\169?q=\238\128\128#f");
      check ("iriToUri percent-encodes non-ascii",
             Uri.toString asUri = "http://example.org/caf%C3%A9?q=%EE%80%80#f");
      check ("iriToUri produces valid rfc3986", Uri.isValid (Uri.Rfc3986, Uri.toString asUri));
      check ("iprivate rejected in path", not (Uri.isValid (Uri.Rfc3987, "http://example.org/\238\128\128")));
      check ("iprivate rejected in fragment", not (Uri.isValid (Uri.Rfc3987, "http://example.org/#\238\128\128")));
      check ("invalid utf-8 rejected in iri", not (Uri.isValid (Uri.Rfc3987, "http://example.org/\255")));
      check ("resolve relative iri",
             Uri.toString (Uri.resolve {base = Uri.parse (Uri.Rfc3987, "http://example.org/a/b/"),
                                        reference = Uri.parse (Uri.Rfc3987, "../caf\195\169")})
             = "http://example.org/a/caf\195\169")
    end

  val tests =
    Test.describe "uri/suite"
      [Test.it "rfc3986-resolution" rfc3986Resolution,
       Test.it "components-and-syntax" componentAndSyntaxChecks,
       Test.it "rfc3987-iri" iriChecks]
end

structure UriSuiteMain = Main (struct val name = "uri/suite" val tests = UriSuite.tests end)
val () = UriSuiteMain.main ()
