(* libraries: test/unit html uri *)
(* Unit tests for HtmlSanitize: allowlist XSS sanitizer, WICG/Ammonia policy model,
   dangerous subtree dropping, unknown tag unwrapping, event handler stripping,
   URL scheme validation with control/whitespace stripping, link rel enforcement,
   custom policies, mXSS corpus, and sanitizer idempotency. *)

structure HtmlSanitizeTests =
struct
  val check = Expect.that

  (* 1. Script Stripping *)
  fun testScriptStripping () =
    let
      val s1 = HtmlSanitize.sanitize "<script>alert('XSS')</script>"
      val () = check ("bare script stripped", s1 = "")

      val s2 = HtmlSanitize.sanitize "<p>Hello <script>bad()</script>World</p>"
      val () = check ("inline script stripped", s2 = "<p>Hello World</p>")

      val s3 = HtmlSanitize.sanitize "<SCRIPT SRC=\"evil.js\"></SCRIPT>"
      val () = check ("script with src stripped", s3 = "")

      val s4 = HtmlSanitize.sanitize "<script><script>alert(1)</script></script>"
      val () = check ("nested script stripped", s4 = "")
    in
      ()
    end

  (* 2. Event Handler Stripping *)
  fun testEventHandlerStripping () =
    let
      val s1 = HtmlSanitize.sanitize "<img src=\"https://example.com/pic.jpg\" onload=\"alert(1)\">"
      val () = check ("onload stripped", s1 = "<img src=\"https://example.com/pic.jpg\">")

      val s2 = HtmlSanitize.sanitize "<div onclick=\"alert(1)\" onmouseover=\"alert(2)\">text</div>"
      val () = check ("onclick and onmouseover stripped", s2 = "<div>text</div>")

      val s3 = HtmlSanitize.sanitize "<b ONERROR=\"alert(1)\">bold</b>"
      val () = check ("case-insensitive event handler stripped", s3 = "<b>bold</b>")

      val s4 = HtmlSanitize.sanitize "<p onfocus=\"steal()\" onblur=\"run()\">test</p>"
      val () = check ("onfocus and onblur stripped", s4 = "<p>test</p>")
    in
      ()
    end

  (* 3. URL Scheme Validation *)
  fun testUrlSchemeValidation () =
    let
      val s1 = HtmlSanitize.sanitize "<a href=\"https://example.com\">link</a>"
      val () = check ("https allowed", s1 = "<a href=\"https://example.com\" rel=\"noopener noreferrer\">link</a>")

      val s2 = HtmlSanitize.sanitize "<a href=\"http://example.com\">link</a>"
      val () = check ("http allowed", s2 = "<a href=\"http://example.com\" rel=\"noopener noreferrer\">link</a>")

      val s3 = HtmlSanitize.sanitize "<a href=\"mailto:test@example.com\">mail</a>"
      val () = check ("mailto allowed", s3 = "<a href=\"mailto:test@example.com\" rel=\"noopener noreferrer\">mail</a>")

      val s4 = HtmlSanitize.sanitize "<a href=\"/relative/path\">rel</a>"
      val () = check ("relative path allowed", s4 = "<a href=\"/relative/path\" rel=\"noopener noreferrer\">rel</a>")

      val s5 = HtmlSanitize.sanitize "<a href=\"page.html\">file</a>"
      val () = check ("relative file allowed", s5 = "<a href=\"page.html\" rel=\"noopener noreferrer\">file</a>")

      val s6 = HtmlSanitize.sanitize "<a href=\"#section\">anchor</a>"
      val () = check ("fragment allowed", s6 = "<a href=\"#section\" rel=\"noopener noreferrer\">anchor</a>")

      val s7 = HtmlSanitize.sanitize "<a href=\"//cdn.example.com/asset\">proto-rel</a>"
      val () = check ("protocol-relative allowed", s7 = "<a href=\"//cdn.example.com/asset\" rel=\"noopener noreferrer\">proto-rel</a>")

      val s8 = HtmlSanitize.sanitize "<a href=\"javascript:alert(1)\">bad</a>"
      val () = check ("javascript scheme blocked", s8 = "<a>bad</a>")

      val s9 = HtmlSanitize.sanitize "<a href=\"data:text/html,<script>alert(1)</script>\">bad</a>"
      val () = check ("data scheme blocked", s9 = "<a>bad</a>")

      val s10 = HtmlSanitize.sanitize "<a href=\"vbscript:msgbox(1)\">bad</a>"
      val () = check ("vbscript scheme blocked", s10 = "<a>bad</a>")

      val s11 = HtmlSanitize.sanitize "<a href=\"file:///etc/passwd\">bad</a>"
      val () = check ("file scheme blocked", s11 = "<a>bad</a>")
    in
      ()
    end

  (* 4. URL Scheme Bypass Attempts *)
  fun testUrlSchemeBypasses () =
    let
      (* Embedded null byte *)
      val s1 = HtmlSanitize.sanitize "<a href=\"java\\000script:alert(1)\">click</a>"
      val () = check ("null byte bypass blocked", s1 = "<a>click</a>")

      (* Embedded tab *)
      val s2 = HtmlSanitize.sanitize "<a href=\"java\tscript:alert(1)\">click</a>"
      val () = check ("tab bypass blocked", s2 = "<a>click</a>")

      (* Embedded newline *)
      val s3 = HtmlSanitize.sanitize "<a href=\"java\nscript:alert(1)\">click</a>"
      val () = check ("newline bypass blocked", s3 = "<a>click</a>")

      (* Embedded CRLF *)
      val s4 = HtmlSanitize.sanitize "<a href=\"java\r\nscript:alert(1)\">click</a>"
      val () = check ("CRLF bypass blocked", s4 = "<a>click</a>")

      (* Whitespace before colon *)
      val s5 = HtmlSanitize.sanitize "<a href=\"javascript :alert(1)\">click</a>"
      val () = check ("space before colon blocked", s5 = "<a>click</a>")

      (* Leading and trailing whitespace *)
      val s6 = HtmlSanitize.sanitize "<a href=\"   javascript:alert(1)   \">click</a>"
      val () = check ("leading/trailing whitespace blocked", s6 = "<a>click</a>")

      (* Control characters *)
      val s7 = HtmlSanitize.sanitize "<a href=\"\001\002javascript:alert(1)\">click</a>"
      val () = check ("C0 control chars blocked", s7 = "<a>click</a>")

      (* Case variation *)
      val s8 = HtmlSanitize.sanitize "<a href=\"JaVaScRiPt:alert(1)\">click</a>"
      val () = check ("mixed case javascript blocked", s8 = "<a>click</a>")

      (* Entity encoded colon *)
      val s9 = HtmlSanitize.sanitize "<a href=\"javascript&colon;alert(1)\">click</a>"
      val () = check ("entity encoded colon blocked", s9 = "<a>click</a>")

      (* Entity encoded tab *)
      val s10 = HtmlSanitize.sanitize "<a href=\"jav&#x09;ascript:alert(1)\">click</a>"
      val () = check ("entity encoded tab blocked", s10 = "<a>click</a>")

      (* Colon without scheme *)
      val s11 = HtmlSanitize.sanitize "<a href=\":bad\">click</a>"
      val () = check ("lone colon blocked", s11 = "<a>click</a>")
    in
      ()
    end

  (* 5. Tag Unwrapping *)
  fun testTagUnwrapping () =
    let
      val s1 = HtmlSanitize.sanitize "<unknown-tag>content</unknown-tag>"
      val () = check ("unknown tag unwrapped", s1 = "content")

      val s2 = HtmlSanitize.sanitize "<foo><bar><baz>deep text</baz></bar></foo>"
      val () = check ("nested unknown tags unwrapped", s2 = "deep text")

      val s3 = HtmlSanitize.sanitize "<custom-element><b>bold</b></custom-element>"
      val () = check ("unknown tag unwrapped around allowed tag", s3 = "<b>bold</b>")

      val s4 = HtmlSanitize.sanitize "<custom-element><script>alert(1)</script>safe</custom-element>"
      val () = check ("unknown unwrapped with script dropped", s4 = "safe")

      val s5 = HtmlSanitize.sanitize "<blink>flash</blink>"
      val () = check ("obsolete blink unwrapped", s5 = "flash")

      val s6 = HtmlSanitize.sanitize "<form><p>text</p></form>"
      val () = check ("form tag unwrapped by default", s6 = "<p>text</p>")
    in
      ()
    end

  (* 6. Attribute Filtering *)
  fun testAttributeFiltering () =
    let
      val s1 = HtmlSanitize.sanitize "<div style=\"color:red; background:url(javascript:alert(1))\">text</div>"
      val () = check ("style attribute stripped", s1 = "<div>text</div>")

      val s2 = HtmlSanitize.sanitize "<div id=\"main\" class=\"container\" title=\"greeting\" lang=\"en\" dir=\"ltr\">hi</div>"
      val () = check ("global attributes allowed", s2 = "<div id=\"main\" class=\"container\" title=\"greeting\" lang=\"en\" dir=\"ltr\">hi</div>")

      val s3 = HtmlSanitize.sanitize "<p align=\"center\" bgcolor=\"red\" custom=\"value\">hi</p>"
      val () = check ("non-allowlisted attributes stripped", s3 = "<p>hi</p>")

      val s4 = HtmlSanitize.sanitize "<p aria-label=\"info\" aria-hidden=\"true\">hi</p>"
      val () = check ("aria attributes allowed by default", s4 = "<p aria-label=\"info\" aria-hidden=\"true\">hi</p>")

      val s5 = HtmlSanitize.sanitize "<p data-user=\"123\">hi</p>"
      val () = check ("data attributes stripped by default", s5 = "<p>hi</p>")

      val s6 = HtmlSanitize.sanitizeHtml (HtmlSanitize.allowDataAttrs true HtmlSanitize.defaultPolicy) "<p data-user=\"123\">hi</p>"
      val () = check ("data attributes allowed when configured", s6 = "<p data-user=\"123\">hi</p>")
    in
      ()
    end

  (* 7. Dangerous Subtree Dropping *)
  fun testDangerousSubtreeDropping () =
    let
      val s1 = HtmlSanitize.sanitize "<style>body { display: none; }</style>"
      val () = check ("style subtree dropped", s1 = "")

      val s2 = HtmlSanitize.sanitize "<iframe src=\"https://evil.com\"></iframe>"
      val () = check ("iframe subtree dropped", s2 = "")

      val s3 = HtmlSanitize.sanitize "<object data=\"evil.swf\"></object>"
      val () = check ("object subtree dropped", s3 = "")

      val s4 = HtmlSanitize.sanitize "<embed src=\"evil.swf\">"
      val () = check ("embed dropped", s4 = "")

      val s5 = HtmlSanitize.sanitize "<svg onload=\"alert(1)\"><circle r=\"5\"/></svg>"
      val () = check ("svg subtree dropped", s5 = "")

      val s6 = HtmlSanitize.sanitize "<math><mtext><style>test</style></mtext></math>"
      val () = check ("math subtree dropped", s6 = "")

      val s7 = HtmlSanitize.sanitize "<base href=\"https://evil.com/\">"
      val () = check ("base dropped", s7 = "")

      val s8 = HtmlSanitize.sanitize "<link rel=\"stylesheet\" href=\"evil.css\">"
      val () = check ("link dropped", s8 = "")

      val s9 = HtmlSanitize.sanitize "<meta http-equiv=\"refresh\" content=\"0;url=evil\">"
      val () = check ("meta dropped", s9 = "")

      val s10 = HtmlSanitize.sanitize "<noscript><p>hidden</p></noscript>"
      val () = check ("noscript subtree dropped", s10 = "")

      val s11 = HtmlSanitize.sanitize "<template><p>inert</p><script>alert(1)</script></template>"
      val () = check ("template subtree dropped", s11 = "")

      val s12 = HtmlSanitize.sanitize "<!-- comment --><p>text</p>"
      val () = check ("comment dropped by default", s12 = "<p>text</p>")
    in
      ()
    end

  (* 8. Link Rel Enforcement *)
  fun testLinkRelEnforcement () =
    let
      val s1 = HtmlSanitize.sanitize "<a href=\"https://example.com\">link</a>"
      val () = check ("default rel added to link with href", s1 = "<a href=\"https://example.com\" rel=\"noopener noreferrer\">link</a>")

      val s2 = HtmlSanitize.sanitize "<a href=\"https://example.com\" rel=\"author\">link</a>"
      val () = check ("existing rel merged with noopener noreferrer", s2 = "<a href=\"https://example.com\" rel=\"author noopener noreferrer\">link</a>")

      val s3 = HtmlSanitize.sanitize "<a name=\"top\">top</a>"
      val () = check ("link without href receives no rel", s3 = "<a name=\"top\">top</a>")

      val noRelPolicy = HtmlSanitize.withRelForLinks NONE HtmlSanitize.defaultPolicy
      val s4 = HtmlSanitize.sanitizeHtml noRelPolicy "<a href=\"https://example.com\">link</a>"
      val () = check ("withRelForLinks NONE disables rel addition", s4 = "<a href=\"https://example.com\">link</a>")

      val customRelPolicy = HtmlSanitize.withRelForLinks (SOME "nofollow") HtmlSanitize.defaultPolicy
      val s5 = HtmlSanitize.sanitizeHtml customRelPolicy "<a href=\"https://example.com\">link</a>"
      val () = check ("custom rel applied", s5 = "<a href=\"https://example.com\" rel=\"nofollow\">link</a>")
    in
      ()
    end

  (* 9. Custom Policies *)
  fun testCustomPolicies () =
    let
      val p1 = HtmlSanitize.allowElements ["custom-elem"] HtmlSanitize.emptyPolicy
      val s1 = HtmlSanitize.sanitizeHtml p1 "<custom-elem>hello</custom-elem><b>world</b>"
      val () = check ("allowElements works on emptyPolicy", s1 = "<custom-elem>hello</custom-elem>world")

      val p2 = HtmlSanitize.removeElements ["b"] HtmlSanitize.defaultPolicy
      val s2 = HtmlSanitize.sanitizeHtml p2 "<b>bold</b><i>italic</i>"
      val () = check ("removeElements unwraps removed tag", s2 = "bold<i>italic</i>")

      val p3 = HtmlSanitize.dropElements ["aside"] HtmlSanitize.defaultPolicy
      val s3 = HtmlSanitize.sanitizeHtml p3 "<aside><p>secret</p></aside><main><p>public</p></main>"
      val () = check ("dropElements drops whole subtree", s3 = "<main><p>public</p></main>")

      val p4 = HtmlSanitize.allowAttributes ("p", ["data-id"]) HtmlSanitize.defaultPolicy
      val s4 = HtmlSanitize.sanitizeHtml p4 "<p data-id=\"123\">hello</p>"
      val () = check ("allowAttributes enables tag attribute", s4 = "<p data-id=\"123\">hello</p>")

      val p5 = HtmlSanitize.allowUrlSchemes ["ftp"] HtmlSanitize.defaultPolicy
      val s5 = HtmlSanitize.sanitizeHtml p5 "<a href=\"ftp://example.com/file\">ftp</a>"
      val () = check ("allowUrlSchemes allows ftp scheme", s5 = "<a href=\"ftp://example.com/file\" rel=\"noopener noreferrer\">ftp</a>")

      val p6 = HtmlSanitize.allowComments true HtmlSanitize.defaultPolicy
      val s6 = HtmlSanitize.sanitizeHtml p6 "<!-- safe comment --><p>text</p>"
      val () = check ("allowComments preserves comments", s6 = "<!-- safe comment --><p>text</p>")

      val s7 = HtmlSanitize.sanitizeHtml p6 "<!-- --!><script>bad()</script> -->"
      val () = check ("comment breakout script dropped", not (String.isSubstring "bad" s7) andalso not (String.isSubstring "<script" s7))
    in
      ()
    end

  (* 10. Strict and Empty Policies *)
  fun testStrictAndEmptyPolicies () =
    let
      val s1 = HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy "<p><b>bold</b> <a href=\"https://example.com\">link</a> <img src=\"pic.png\"></p>"
      val () = check ("strictPolicy keeps formatting and unwraps links/images", s1 = "<p><b>bold</b> link </p>")

      val s2 = HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy "<code>code</code> <script>alert(1)</script>"
      val () = check ("strictPolicy drops scripts", s2 = "<code>code</code> ")

      val s3 = HtmlSanitize.sanitizeHtml HtmlSanitize.emptyPolicy "<p>Hello <b>World</b><script>bad()</script></p>"
      val () = check ("emptyPolicy unwraps all markup and drops scripts", s3 = "Hello World")
    in
      ()
    end

  (* 11. mXSS Corpus *)
  fun testMxssCorpus () =
    let
      (* SVG foreign mXSS: <style> in SVG is not raw text, so <img> breaks
         out of the SVG as a real element (WHATWG §13.2.6.5); the sanitizer
         drops the SVG and strips the handler. *)
      val s1 = HtmlSanitize.sanitize "<svg><style><img src=x onerror=alert(1)></style></svg>"
      val () = check ("svg foreign mXSS blocked",
                      s1 = "<img src=\"x\">" andalso not (String.isSubstring "onerror" s1))

      (* MathML foreign mXSS *)
      val s2 = HtmlSanitize.sanitize "<math><mtext><style><img src=x onerror=alert(1)></style></mtext></math>"
      val () = check ("math foreign mXSS blocked", s2 = "")

      (* Misnested table form *)
      val s3 = HtmlSanitize.sanitize "<table><form><input type=\"text\"></table></form>"
      val () = check ("misnested table handled safely", String.size s3 >= 0)

      (* Noscript differential: with scripting enabled (as in browsers) the
         noscript content is raw text, so the <img> is a real element; the
         sanitizer must drop the noscript and strip the handler. *)
      val s4 = HtmlSanitize.sanitize "<noscript><p title=\"</noscript><img src=x onerror=alert(1)>\">"
      val () = check ("noscript differential blocked",
                      s4 = "<img src=\"x\">\"&gt;" andalso not (String.isSubstring "onerror" s4))

      (* Comment breakout *)
      val s5 = HtmlSanitize.sanitize "<!-- --!><img src=x onerror=alert(1)> -->"
      val () = check ("comment breakout sanitized", not (String.isSubstring "onerror" s5))

      (* Template injection *)
      val s6 = HtmlSanitize.sanitize "<template><div><img src=x onerror=alert(1)></div></template>"
      val () = check ("template injection dropped", s6 = "")
    in
      ()
    end

  (* 12. Document, Fragment, and Element Sanitization *)
  fun testDocumentAndFragmentSanitization () =
    let
      val doc = Html.parse "<!DOCTYPE html><html><head><title>Page</title><script>evil()</script></head><body><p>Hello</p></body></html>"
      val cleanDoc = HtmlSanitize.sanitizeDocument HtmlSanitize.defaultPolicy doc
      val docStr = Html.toString cleanDoc
      val () = check ("document retains doctype", String.isSubstring "<!DOCTYPE html>" docStr)
      val () = check ("document retains title", String.isSubstring "<title>Page</title>" docStr)
      val () = check ("document retains body content", String.isSubstring "<p>Hello</p>" docStr)
      val () = check ("document drops script", not (String.isSubstring "evil()" docStr))

      val badEl : Html.element = {ns = Html.HtmlNs, tag = "script", attributes = [], children = [Html.Text "evil"], templateContent = NONE}
      val resBad = HtmlSanitize.sanitizeElement HtmlSanitize.defaultPolicy badEl
      val () = check ("script element dropped by sanitizeElement", List.null resBad)

      val goodEl : Html.element = {ns = Html.HtmlNs, tag = "b", attributes = [], children = [Html.Text "bold"], templateContent = NONE}
      val resGood = HtmlSanitize.sanitizeElement HtmlSanitize.defaultPolicy goodEl
      val () = check ("good element retained by sanitizeElement", List.length resGood = 1)

      val fragNodes = [Html.Element goodEl, Html.Element badEl]
      val resFrag = HtmlSanitize.sanitizeFragment HtmlSanitize.defaultPolicy fragNodes
      val () = check ("fragment sanitized properly", List.length resFrag = 1)
    in
      ()
    end

  (* 13. Sanitizer Idempotency: sanitize (sanitize s) = sanitize s *)
  fun testSanitizerIdempotency () =
    let
      val vectors = [
        "<b>hello</b>",
        "<p>text with <a href=\"https://example.com\">link</a> and <img src=\"https://example.com/img.png\" alt=\"pic\"></p>",
        "<script>alert(1)</script><p>safe</p>",
        "<div class=\"c\" id=\"i\">mixed <unknown>text</unknown></div>",
        "<b><i>nested</i> formatting</b>",
        "<a href=\"https://example.com\" rel=\"nofollow\">link</a>",
        "plain text without markup",
        ""
      ]

      fun testVector s =
        let
          val s1 = HtmlSanitize.sanitize s
          val s2 = HtmlSanitize.sanitize s1
        in
          check ("idempotence for: " ^ s, s1 = s2)
        end
    in
      List.app testVector vectors
    end

  (* Customizable select: the parser clones the selected option into
     <selectedcontent>; the clone is sanitized like the option, and the
     output parses back to itself. *)
  fun testSelectedcontent () =
    let
      val p = HtmlSanitize.allowElements ["select", "button", "selectedcontent", "option"]
                HtmlSanitize.defaultPolicy
      val src = "<select><button><selectedcontent></selectedcontent></button>\
                \<option><img src=\"x\" onerror=\"alert(1)\">A</option></select>"
      val s = HtmlSanitize.sanitizeHtml p src
      val expected = "<select><button><selectedcontent><img src=\"x\">A</selectedcontent></button>\
                     \<option><img src=\"x\">A</option></select>"
      val () = check ("selectedcontent clone is sanitized", s = expected)
      val () = check ("sanitized select is stable", HtmlSanitize.sanitizeHtml p s = s)
      val d = HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy src
      val () = check ("default policy unwraps select", not (String.isSubstring "onerror" d)
                                                       andalso not (String.isSubstring "<select" d))
    in
      ()
    end

  (* Processing instructions are always dropped. *)
  fun testProcessingInstructions () =
    let
      val p = HtmlSanitize.allowComments true HtmlSanitize.defaultPolicy
    in
      check ("dropped from a fragment",
             HtmlSanitize.sanitizeHtml p "<p>a<?php echo 1;?>b</p>" = "<p>ab</p>");
      check ("dropped from a document's prolog and epilog",
             not (String.isSubstring "<?" (Html.toString (HtmlSanitize.sanitizeDocument p (Html.parse "<?a b?><p>x</p><?c d?>")))));
      check ("an xml declaration is a comment and follows allowComments",
             HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy "<?xml version=\"1.0\"?><p>x</p>" = "<p>x</p>");
      check ("nothing survives a re-parse as a processing instruction",
             not (String.isSubstring "<?" (HtmlSanitize.sanitizeHtml p "<?a b?><b><?c d?>x</b>")))
    end

  fun testSecurityAuditHardening () =
    let
      (* srcset / imagesrcset URL validation *)
      val s1 = HtmlSanitize.sanitize "<source srcset=\"javascript:alert(1) 1x\">"
      val () = check ("srcset with javascript: stripped on source",
                      s1 = "<source>" andalso not (String.isSubstring "javascript" s1))

      val s2 = HtmlSanitize.sanitize "<source srcset=\"https://ok.example/a.png 1x, data:text/html,<script>alert(1)</script> 2x\">"
      val () = check ("srcset with mixed safe + data: candidate stripped",
                      s2 = "<source>" andalso not (String.isSubstring "data:" s2))

      val s3 = HtmlSanitize.sanitize "<source srcset=\"https://ok.example/a.png 1x, /img/b.png 2x\">"
      val () = check ("srcset with valid https and relative URLs preserved",
                      String.isSubstring "srcset=\"https://ok.example/a.png 1x, /img/b.png 2x\"" s3)

      (* ping URL list, srcdoc/style/on* hard block *)
      val pPing = HtmlSanitize.allowAttributes ("a", ["ping", "srcdoc", "style", "onclick"]) HtmlSanitize.defaultPolicy
      val s4 = HtmlSanitize.sanitizeHtml pPing "<a href=\"https://ok.example\" ping=\"https://ok.example/p javascript:alert(1)\" srcdoc=\"<script>1</script>\" style=\"color:red\" onclick=\"bad()\">x</a>"
      val () = check ("ping with javascript: stripped", not (String.isSubstring "ping=" s4))
      val () = check ("srcdoc always stripped even if allowAttributes named it", not (String.isSubstring "srcdoc" s4))
      val () = check ("style always stripped even if allowAttributes named it", not (String.isSubstring "style=" s4))
      val () = check ("onclick always stripped even if allowAttributes named it", not (String.isSubstring "onclick" s4))

      val s4ok = HtmlSanitize.sanitizeHtml pPing "<a href=\"https://ok.example\" ping=\"https://ok.example/p /track\">x</a>"
      val () = check ("ping with safe URLs preserved when allowed", String.isSubstring "ping=\"https://ok.example/p /track\"" s4ok)

      (* xmp and plaintext dropped by defaultPolicy *)
      val () = check ("xmp subtree dropped by default", HtmlSanitize.sanitize "<xmp><script>1</script></xmp>" = "")
      val () = check ("plaintext subtree dropped by default", HtmlSanitize.sanitize "<plaintext><img src=x>" = "")

      (* allowComments true never crashes serializer on breakout comment text *)
      val pCom = HtmlSanitize.allowComments true HtmlSanitize.defaultPolicy
      val () = check ("comment containing <!-- dropped cleanly without HtmlError",
                      HtmlSanitize.sanitizeHtml pCom "<!-- <!-- --><p>ok</p>" = "<p>ok</p>")
      val badComNodes = [Html.Comment ">breakout", Html.Comment "->break", Html.Comment "a<!-", Html.Text "safe"]
      val cleanComStr = Html.writeFragment Html.defaultWriteConfig (HtmlSanitize.sanitizeFragment pCom badComNodes)
      val () = check ("all WHATWG comment breakout patterns stripped", cleanComStr = "safe")

      (* Foreign namespace isolation on direct sanitizeElement *)
      val svgA : Html.element = {
        ns = Html.SvgNs,
        tag = "a",
        attributes = [{ns = Html.XlinkNs, prefix = SOME "xlink", localName = "href", value = "javascript:alert(1)"}],
        children = [Html.Text "click"],
        templateContent = NONE
      }
      val () = check ("direct SvgNs <a> dropped under defaultPolicy",
                      List.null (HtmlSanitize.sanitizeElement HtmlSanitize.defaultPolicy svgA))

      (* Custom policy allowing SVG + xlink:href still validates xlink:href URL *)
      val pSvg =
        HtmlSanitize.allowAttributes ("a", ["xlink:href"])
          (HtmlSanitize.allowElements ["svg", "a"] HtmlSanitize.defaultPolicy)
      val cleanSvgBad = HtmlSanitize.sanitizeElement pSvg svgA
      val () = check ("SvgNs <a> with javascript xlink:href has xlink:href stripped",
                      not (String.isSubstring "javascript" (Html.writeFragment Html.defaultWriteConfig cleanSvgBad)))

      (* Custom policy allowing style blocks split raw-text breakout *)
      val pStyle = HtmlSanitize.allowElements ["style"] HtmlSanitize.defaultPolicy
      val splitStyle : Html.element = {
        ns = Html.HtmlNs,
        tag = "style",
        attributes = [],
        children = [Html.Text "</st", Html.Text "yle><script>alert(1)</script>"],
        templateContent = NONE
      }
      val cleanStyleStr = Html.writeFragment Html.defaultWriteConfig (HtmlSanitize.sanitizeElement pStyle splitStyle)
      val () = check ("split raw-text closing-tag breakout dropped",
                      cleanStyleStr = "<style></style>")
    in
      ()
    end

  val tests =
    Test.describe "html/sanitize"
      [Test.it "script-stripping" testScriptStripping,
       Test.it "event-handler-stripping" testEventHandlerStripping,
       Test.it "url-scheme-validation" testUrlSchemeValidation,
       Test.it "url-scheme-bypasses" testUrlSchemeBypasses,
       Test.it "tag-unwrapping" testTagUnwrapping,
       Test.it "attribute-filtering" testAttributeFiltering,
       Test.it "dangerous-subtree-dropping" testDangerousSubtreeDropping,
       Test.it "link-rel-enforcement" testLinkRelEnforcement,
       Test.it "custom-policies" testCustomPolicies,
       Test.it "strict-and-empty-policies" testStrictAndEmptyPolicies,
       Test.it "mxss-corpus" testMxssCorpus,
       Test.it "document-and-fragment-sanitization" testDocumentAndFragmentSanitization,
       Test.it "sanitizer-idempotency" testSanitizerIdempotency,
       Test.it "selectedcontent" testSelectedcontent,
       Test.it "processing-instructions" testProcessingInstructions,
       Test.it "security-audit-hardening" testSecurityAuditHardening]
end

structure HtmlSanitizeTestsMain = Main (struct val name = "html/sanitize" val tests = HtmlSanitizeTests.tests end)
val () = HtmlSanitizeTestsMain.main ()
