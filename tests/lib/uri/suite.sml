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

  fun percentCodingChecks () =
    let
      fun expectedUnreserved b =
        (b >= 0x41 andalso b <= 0x5A)
        orelse (b >= 0x61 andalso b <= 0x7A)
        orelse (b >= 0x30 andalso b <= 0x39)
        orelse b = Char.ord #"-"
        orelse b = Char.ord #"."
        orelse b = Char.ord #"_"
        orelse b = Char.ord #"~"
      fun checkAllBytes b =
        if b > 255 then true
        else Uri.isUnreserved (Char.chr b) = expectedUnreserved b andalso checkAllBytes (b + 1)
    in
      check ("isUnreserved exact on all 256 bytes", checkAllBytes 0);
      (* percentEncode *)
      check ("percentEncode empty", Uri.percentEncode Uri.isUnreserved "" = "");
      check ("percentEncode fast path unchanged",
             Uri.percentEncode Uri.isUnreserved "AZaz09-._~" = "AZaz09-._~");
      check ("percentEncode custom keep predicate",
             Uri.percentEncode (fn c => Uri.isUnreserved c orelse c = #"/") "/a b/c?d=1"
             = "/a%20b/c%3Fd%3D1");
      check ("percentEncode NUL and 0xFF uppercase hex",
             Uri.percentEncode Uri.isUnreserved "\000\010\127\255" = "%00%0A%7F%FF");
      (* percentDecode *)
      check ("percentDecode empty", Uri.percentDecode "" = SOME "");
      check ("percentDecode plain unchanged", Uri.percentDecode "a+b/c" = SOME "a+b/c");
      check ("percentDecode mixed case hex",
             Uri.percentDecode "caf%c3%A9%20%2f%00%fF" = SOME "caf\195\169 /\000\255");
      check ("percentDecode rejects bare %", Uri.percentDecode "%" = NONE);
      check ("percentDecode rejects truncated %A", Uri.percentDecode "abc%A" = NONE);
      check ("percentDecode rejects non-hex hi", Uri.percentDecode "%G0" = NONE);
      check ("percentDecode rejects non-hex lo", Uri.percentDecode "%0g" = NONE);
      check ("percentDecode rejects trailing bad escape", Uri.percentDecode "ok%20bad%2" = NONE);
      (* W3C F&O 3.1 section 5.4.5 fn:encode-for-uri examples *)
      check ("F&O 3.1 encodeForUri full URL",
             Uri.encodeForUri "http://www.example.com/00/Weather/CA/Los%20Angeles#ocean"
             = "http%3A%2F%2Fwww.example.com%2F00%2FWeather%2FCA%2FLos%2520Angeles%23ocean");
      check ("F&O 3.1 encodeForUri non-ASCII UTF-8",
             Uri.encodeForUri "~b\195\169b\195\169" = "~b%C3%A9b%C3%A9");
      check ("F&O 3.1 encodeForUri percent and space",
             Uri.encodeForUri "100% organic" = "100%25%20organic");
      check ("encodeForUri round-trips through percentDecode",
             Uri.percentDecode (Uri.encodeForUri "a/b?c=1&d=caf\195\169\240\159\152\128")
             = SOME "a/b?c=1&d=caf\195\169\240\159\152\128");
      (* W3C F&O 3.1 section 5.4.7 fn:escape-html-uri examples *)
      check ("F&O 3.1 escapeHtmlUri keeps printable ASCII including space",
             Uri.escapeHtmlUri "http://www.example.com/00/Weather/CA/Los Angeles#ocean"
             = "http://www.example.com/00/Weather/CA/Los Angeles#ocean");
      check ("F&O 3.1 escapeHtmlUri encodes UTF-8 and preserves JS/ASCII",
             Uri.escapeHtmlUri "javascript:if (navigator.browserLanguage == 'fr') window.open('http://www.example.com/~b\195\169b\195\169');"
             = "javascript:if (navigator.browserLanguage == 'fr') window.open('http://www.example.com/~b%C3%A9b%C3%A9');");
      check ("escapeHtmlUri encodes control chars 0x00..0x1F and 0x7F, keeps 0x20 and 0x7E",
             Uri.escapeHtmlUri "\000\009\010\031 ~!\127\128" = "%00%09%0A%1F ~!%7F%80")
    end

  fun authorityAndIdnaChecks () =
    let
      val a1 = Uri.parseAuthority (Uri.Rfc3986, "alice:pw@example.org:8443")
      val a2 = Uri.parseAuthority (Uri.Rfc3986, "[2001:DB8::1]:443")
      val a3 = Uri.parseAuthority (Uri.Rfc3986, "192.0.2.1")
      val a4 = Uri.parseAuthority (Uri.Rfc3986, "[v1.fe80::a+en1]")
      val a5 = Uri.parseAuthority (Uri.Rfc3986, "example.org:")
      val uNoAuth = Uri.parse (Uri.Rfc3986, "urn:isbn:0451450523")
      val uFile = Uri.parse (Uri.Rfc3987, "file:///tmp/caf\195\169.txt")
      val iri = Uri.parse (Uri.Rfc3987, "https://B\195\188cher.de:8443/caf\195\169?q=1#s")
      val asciiUri = Uri.iriToAsciiUri iri
      val pctHostIri = Uri.parse (Uri.Rfc3986, "https://b%C3%BCcher.de/path")
      val spoofUri = Uri.parse (Uri.Rfc3986, "https://xn--pypal-4ve.com/login")
      val v6Uri = Uri.parse (Uri.Rfc3987, "https://[2001:DB8::1]:8443/caf\195\169")
    in
      check ("parseAuthority regname + userinfo + port",
             #userinfo a1 = SOME "alice:pw" andalso #host a1 = Uri.RegName "example.org" andalso #port a1 = SOME 8443);
      check ("parseAuthority IPv6 + port",
             #userinfo a2 = NONE andalso #host a2 = Uri.IPv6 "2001:DB8::1" andalso #port a2 = SOME 443);
      check ("parseAuthority IPv4",
             #host a3 = Uri.IPv4 "192.0.2.1" andalso #port a3 = NONE);
      check ("parseAuthority IPvFuture",
             #host a4 = Uri.IPvFuture "v1.fe80::a+en1");
      check ("parseAuthority empty port",
             #host a5 = Uri.RegName "example.org" andalso #port a5 = NONE);
      raisesInvalid ("parseAuthority port > 65535 rejected", fn () =>
        Uri.parseAuthority (Uri.Rfc3986, "example.org:70000"));
      check ("authority NONE for urn", Uri.authority uNoAuth = NONE);
      check ("authority SOME for https",
             Uri.authority iri = SOME {userinfo = NONE, host = Uri.RegName "B\195\188cher.de", port = SOME 8443});
      check ("iriToAsciiUri converts IDNA host and percent-encodes path",
             Uri.toString asciiUri = "https://xn--bcher-kva.de:8443/caf%C3%A9?q=1#s"
             andalso Uri.isValid (Uri.Rfc3986, Uri.toString asciiUri));
      check ("iriToAsciiUri decodes percent-encoded UTF-8 host to IDNA",
             Uri.toString (Uri.iriToAsciiUri pctHostIri) = "https://xn--bcher-kva.de/path");
      check ("iriToAsciiUri keeps empty host on file:/// URI",
             Uri.toString (Uri.iriToAsciiUri uFile) = "file:///tmp/caf%C3%A9.txt");
      check ("iriToAsciiUri lowercases IPv6 literal and preserves port",
             Uri.toString (Uri.iriToAsciiUri v6Uri) = "https://[2001:db8::1]:8443/caf%C3%A9");
      raisesInvalid ("iriToAsciiUri rejects invalid IDNA host", fn () =>
        Uri.iriToAsciiUri (Uri.parse (Uri.Rfc3987, "https://-bad.example/")));
      check ("uriToDisplayIri renders safe IDN in Unicode",
             Uri.toString (Uri.uriToDisplayIri asciiUri) = "https://b\195\188cher.de:8443/caf%C3%A9?q=1#s");
      check ("uriToDisplayIri keeps Punycode fallback on Cyrillic homograph",
             Uri.toString (Uri.uriToDisplayIri spoofUri) = "https://xn--pypal-4ve.com/login");
      check ("normalizeHost handles IDN, IPv6, IPv4, empty",
             Uri.normalizeHost "B\195\188cher.de" = "xn--bcher-kva.de"
             andalso Uri.normalizeHost "[2001:DB8::1]" = "[2001:db8::1]"
             andalso Uri.normalizeHost "192.0.2.1" = "192.0.2.1"
             andalso Uri.normalizeHost "" = "");
      check ("IPv4 leading zero parses as RegName, strict IPv4 as IPv4",
             #host (Uri.parseAuthority (Uri.Rfc3986, "010.0.0.1")) = Uri.RegName "010.0.0.1"
             andalso #host (Uri.parseAuthority (Uri.Rfc3986, "0.0.0.0")) = Uri.IPv4 "0.0.0.0"
             andalso #host (Uri.parseAuthority (Uri.Rfc3986, "255.255.255.255")) = Uri.IPv4 "255.255.255.255");
      check ("IPv6 edge forms via IpAddr",
             Uri.isValid (Uri.Rfc3986, "http://[::]/")
             andalso Uri.isValid (Uri.Rfc3986, "http://[1:2:3:4:5:6:192.0.2.1]/")
             andalso not (Uri.isValid (Uri.Rfc3986, "http://[:::1]/"))
             andalso not (Uri.isValid (Uri.Rfc3986, "http://[::ffff:010.0.0.1]/"))
             andalso not (Uri.isValid (Uri.Rfc3986, "http://[fe80::1%eth0]/")))
    end

  fun resolveSchemelessChecks () =
    let
      val parse = fn s => Uri.parse (Uri.Rfc3987, s)
      val res = fn (b, r) => Uri.toString (Uri.resolveSchemeless {base = parse b, reference = parse r})
    in
      check ("schemed base delegates to resolve",
             res ("https://example.org/root/sub/", "../top.xml") = "https://example.org/root/top.xml");
      check ("schemeless base + schemed reference returns reference",
             res ("sub/nested/file.xml", "https://cdn.example/a/") = "https://cdn.example/a/");
      check ("schemeless relative dot-dot",
             res ("sub/nested/file.xml", "../top.xml") = "sub/top.xml");
      check ("schemeless relative subdir",
             res ("sub/nested/file.xml", "img/") = "sub/nested/img/");
      check ("schemeless empty reference inherits base path and query",
             res ("sub/file.xml?a=1", "") = "sub/file.xml?a=1");
      check ("schemeless query and fragment override",
             res ("sub/file.xml?a=1#old", "?b=2#new") = "sub/file.xml?b=2#new");
      check ("schemeless absolute path",
             res ("sub/file.xml", "/abs/../out.xml") = "/out.xml");
      check ("schemeless reference authority",
             res ("sub/file.xml", "//other/a/../b") = "//other/b");
      check ("schemeless base with authority and empty path",
             res ("//host", "b") = "//host/b");
      check ("schemeless base + schemed reference normalizes dot segments",
             res ("sub/file.xml", "https://cdn.example/a/../b") = "https://cdn.example/b");
      check ("schemeless relative colon guard prevents scheme hijacking",
             let
               val u1 = Uri.resolveSchemeless {base = parse "", reference = parse "./foo:bar"}
               val u2 = Uri.resolveSchemeless {base = parse "", reference = parse "./1:2"}
             in
               Uri.toString u1 = "./foo:bar"
               andalso #scheme (Uri.components u1) = NONE
               andalso Uri.toString u2 = "./1:2"
               andalso Uri.isValid (Uri.Rfc3986, Uri.toString u2)
             end)
    end

  fun securityAndEdgeCaseChecks () =
    let
      val parse86 = fn s => Uri.parse (Uri.Rfc3986, s)
      val parse87 = fn s => Uri.parse (Uri.Rfc3987, s)
      (* Authority confusion via RFC 3986 Errata 4547: authority-less path starting with "//" *)
      val r1 = Uri.resolve {base = parse86 "http:a/b", reference = parse86 "/.//evil.com/path"}
      val r1Reparsed = parse86 (Uri.toString r1)
      val r2 = Uri.resolve {base = parse86 "http://a/", reference = parse86 "foo:/.//evil.com"}
      val r2Reparsed = parse86 (Uri.toString r2)
      (* Empty path + query / empty fragment edge cases *)
      val rQueryEmpty = Uri.resolve {base = parse86 "http://a", reference = parse86 "?y"}
      val rPathEmpty = Uri.resolve {base = parse86 "http://a", reference = parse86 "g"}
      val rEmptyFrag = Uri.resolve {base = parse86 "http://a/b?q#f", reference = parse86 "#"}
      (* RFC 3986 section 5.2.4 classic dot-segment example *)
      val rMidDots = Uri.resolve {base = parse86 "http://a/", reference = parse86 "a/b/c/./../../g"}
      (* O(n) dot-segment removal on large path *)
      val manySegs = String.concat (List.tabulate (2000, fn _ => "/a/..")) ^ "/end"
      val rMany = Uri.resolve {base = parse86 "http://a/", reference = parse86 manySegs}
      (* UTS #46 fullwidth authority injection defense in uriToDisplayIri *)
      val fwSlash = parse87 "https://evil.com\239\188\143good.com/path"
      val fwSlashDisp = Uri.uriToDisplayIri fwSlash
      val fwAt = parse87 "https://good.com\239\188\160evil.com/path"
      val fwAtDisp = Uri.uriToDisplayIri fwAt
      val fwColon = parse87 "https://evil.com\239\188\15480/path"
      val fwColonDisp = Uri.uriToDisplayIri fwColon
      (* Overlong hostname (> 4096 bytes) must not vanish in uriToDisplayIri *)
      val longHost = CharVector.tabulate (4200, fn _ => #"a")
      val longUri = parse86 ("https://" ^ longHost ^ "/ok")
      val longDisp = Uri.uriToDisplayIri longUri
      (* Relativize edge cases: query drop, dot-colon first seg, double slash, unnormalized base, empty base path *)
      val relCases = [
        ("http://a/b/c?q=1", "http://a/b/c",         "c"),
        ("http://a/b/?q=1",  "http://a/b/",          "./"),
        ("http://a/b/c",     "http://a/b/.foo:bar",  "./.foo:bar"),
        ("http://a/b/c",     "http://a/b//d",        ".//d"),
        ("http://a/b/../c",  "http://a/b/d",         "http://a/b/d"),
        ("http://a",         "http://a/x/y",         "x/y")
      ]
      (* Unnormalized dot target: relativize falls back to target (since RFC 3986 resolve normalizes dot segments) *)
      val dotTargetRel = Uri.relativize {base = parse86 "http://a/b/c", target = parse86 "http://a/b/."}
      val dotTargetRes = Uri.resolve {base = parse86 "http://a/b/c", reference = dotTargetRel}
    in
      check ("backslash open-redirect authority rejected",
             not (Uri.isValid (Uri.Rfc3986, "http://evil.com\\@good.com")));
      check ("control characters rejected in URI",
             not (Uri.isValid (Uri.Rfc3986, "http://example.org/a\r\nb"))
             andalso not (Uri.isValid (Uri.Rfc3986, "http://example.org/a\000b"))
             andalso not (Uri.isValid (Uri.Rfc3986, "http://example.org/\t")));
      check ("multiple @ in authority rejected",
             not (Uri.isValid (Uri.Rfc3986, "http://a@b@c/")));
      check ("authority-less path cannot turn into authority on resolve",
             #authority (Uri.components r1) = NONE
             andalso Uri.toString r1 = "http:/.//evil.com/path"
             andalso #authority (Uri.components r1Reparsed) = NONE
             andalso #path (Uri.components r1Reparsed) = "/.//evil.com/path");
      check ("schemed reference with authority-less //. path guarded",
             #authority (Uri.components r2) = NONE
             andalso Uri.toString r2 = "foo:/.//evil.com"
             andalso #authority (Uri.components r2Reparsed) = NONE);
      check ("query on empty path, path on empty base path, empty fragment preserved",
             Uri.toString rQueryEmpty = "http://a?y"
             andalso Uri.toString rPathEmpty = "http://a/g"
             andalso Uri.toString rEmptyFrag = "http://a/b?q#");
      check ("a/b/c/./../../g resolves to /a/g",
             Uri.toString rMidDots = "http://a/a/g");
      check ("O(n) removeDotSegments handles thousands of dot segments",
             Uri.toString rMany = "http://a/end");
      check ("uriToDisplayIri blocks fullwidth slash/at/colon authority injection",
             Uri.toString fwSlashDisp = Uri.toString fwSlash
             andalso Uri.components (parse87 (Uri.toString fwSlashDisp)) = Uri.components fwSlashDisp
             andalso Uri.toString fwAtDisp = Uri.toString fwAt
             andalso Uri.toString fwColonDisp = Uri.toString fwColon);
      check ("uriToDisplayIri preserves overlong host > 4096 bytes",
             Uri.toString longDisp = Uri.toString longUri
             andalso #authority (Uri.components longDisp) = SOME longHost);
      List.app (fn (bStr, tStr, expStr) =>
        let
          val b = parse86 bStr
          val t = parse86 tStr
          val rel = Uri.relativize {base = b, target = t}
          val back = Uri.resolve {base = b, reference = rel}
        in
          Expect.eq (fn s => s) ("relativize " ^ bStr ^ " -> " ^ tStr, expStr, fn () => Uri.toString rel);
          Expect.eq (fn s => s) ("relativize round-trip " ^ tStr, tStr, fn () => Uri.toString back);
          check ("relativize output parses validly: " ^ expStr, Uri.isValid (Uri.Rfc3986, Uri.toString rel))
        end) relCases;
      check ("relativize falls back to unnormalized dot target while resolve normalizes per RFC 3986",
             Uri.toString dotTargetRel = "http://a/b/."
             andalso Uri.toString dotTargetRes = "http://a/b/")
    end

  val tests =
    Test.describe "uri/suite"
      [Test.it "rfc3986-resolution" rfc3986Resolution,
       Test.it "components-and-syntax" componentAndSyntaxChecks,
       Test.it "rfc3987-iri" iriChecks,
       Test.it "percent-encoding" percentCodingChecks,
       Test.it "authority-and-idna" authorityAndIdnaChecks,
       Test.it "resolve-schemeless" resolveSchemelessChecks,
       Test.it "security-and-edge-cases" securityAndEdgeCaseChecks]
end

structure UriSuiteMain = Main (struct val name = "uri/suite" val tests = UriSuite.tests end)
val () = UriSuiteMain.main ()
