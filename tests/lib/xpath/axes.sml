(* libraries: test/unit xml xdm uri *)
(* Unit tests for all 13 XPath 3.1 axes, reverse-axis predicate proximity
   numbering vs forward document order, //a[1] vs (//a)[1], kind tests,
   wildcards, namespaces, node comparisons and node combinators
   (docs/plans/lib/xml-part2.md, M6). *)
structure XPathAxesTests =
struct
  val check = Expect.that

  fun parseDoc s = Xdm.fromDocument (Xml.parse s)

  fun testAll13Axes () =
    let
      val doc = parseDoc
        ("<!--c0--><r xmlns:p=\"urn:p\" id=\"r0\">" ^
         "  <a id=\"a1\"><x id=\"x1\">t1</x><x id=\"x2\">t2</x></a>" ^
         "  <b id=\"b1\"><y id=\"y1\">t3</y><y id=\"y2\">t4</y></b>" ^
         "  <c id=\"c1\"><?pi data?><z id=\"z1\"/></c>" ^
         "</r>")
      fun evalS expr = XPath.evalString doc expr
    in
      check ("child axis",
        evalS "string-join(/r/child::*/@id, ',')" = "a1,b1,c1");
      check ("descendant axis",
        evalS "string-join(/r/descendant::*/@id, ',')" = "a1,x1,x2,b1,y1,y2,c1,z1");
      check ("descendant-or-self axis",
        evalS "string-join(/r/b/descendant-or-self::*/@id, ',')" = "b1,y1,y2");
      check ("attribute axis",
        evalS "string(/r/a/attribute::id)" = "a1");
      check ("self axis",
        evalS "string(/r/b/self::b/@id)" = "b1");
      check ("parent axis",
        evalS "string(//y[@id='y1']/parent::*/@id)" = "b1");
      check ("abbreviated .. with predicate",
        evalS "string(//y[@id='y1']/..[@id='b1']/@id)" = "b1");
      check ("following-sibling axis",
        evalS "string-join(/r/a/following-sibling::*/@id, ',')" = "b1,c1");
      check ("following axis",
        evalS "string-join(/r/a/following::*/@id, ',')" = "b1,y1,y2,c1,z1");
      check ("namespace axis contains xml and p",
        XPath.evalBool doc "exists(/r/namespace::p) and exists(/r/namespace::xml)");
      (* Reverse axes: step predicates use reverse proximity order, result is in forward doc order! *)
      check ("preceding-sibling::*[1] is immediately preceding sibling (b1 before c1)",
        evalS "string(/r/c/preceding-sibling::*[1]/@id)" = "b1");
      check ("preceding-sibling::*[2] is second preceding sibling (a1 before c1)",
        evalS "string(/r/c/preceding-sibling::*[2]/@id)" = "a1");
      check ("(preceding-sibling::*)[1] is first in forward doc order (a1)",
        evalS "string((/r/c/preceding-sibling::*)[1]/@id)" = "a1");
      check ("preceding-sibling::* returns forward document order (a1,b1)",
        evalS "string-join(/r/c/preceding-sibling::*/@id, ',')" = "a1,b1");
      check ("ancestor::*[1] is immediate parent (b1)",
        evalS "string(//y[@id='y2']/ancestor::*[1]/@id)" = "b1");
      check ("ancestor::*[2] is grandparent (r0)",
        evalS "string(//y[@id='y2']/ancestor::*[2]/@id)" = "r0");
      check ("(ancestor::*)[1] is outermost ancestor (r0)",
        evalS "string((//y[@id='y2']/ancestor::*)[1]/@id)" = "r0");
      check ("ancestor::* result in forward document order (r0,b1)",
        evalS "string-join(//y[@id='y2']/ancestor::*/@id, ',')" = "r0,b1");
      check ("ancestor-or-self::*[1] is self (y2)",
        evalS "string(//y[@id='y2']/ancestor-or-self::*[1]/@id)" = "y2");
      check ("preceding::*[1] is immediately preceding element (x2 before b1)",
        evalS "string(/r/b/preceding::*[1]/@id)" = "x2");
      check ("preceding::* excludes ancestors and returns forward doc order",
        evalS "string-join(/r/b/preceding::*/@id, ',')" = "a1,x1,x2");
      (* //x[1] vs (//x)[1] *)
      check ("//*/child::*[1] vs //y[1] vs (//y)[1]",
        evalS "string-join(//*[1]/@id, ',')" = "r0,a1,x1,y1,z1" andalso
        evalS "string((//*)[1]/@id)" = "r0")
    end

  fun testKindTestsAndNamespaces () =
    let
      val doc = parseDoc
        ("<!--top--><?proc hello?><root xmlns=\"urn:def\" xmlns:a=\"urn:a\">" ^
         "  <item a:k=\"1\" k=\"2\">txt<!--mid--><?target val?></item>" ^
         "  <a:item>ns-a</a:item>" ^
         "</root>")
      val sc =
        XPath.withNamespace ("nsA", "urn:a")
          (XPath.withDefaultElementNs (SOME "urn:def") XPath.defaultStatic)
      fun evalSc expr =
        XPathEval.stringValueOfItem
          (valOf (Xdm.head (XPath.evaluate (XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic) (XPath.compile sc expr))))
    in
      check ("comment() matches prolog and nested comments",
        XPath.evalString doc "string-join(//comment(), '|')" = "top|mid");
      check ("processing-instruction() and target filter (including whitespace-padded string)",
        XPath.evalString doc "string(//processing-instruction(target))" = "val" andalso
        XPath.evalString doc "string(//processing-instruction('  target  '))" = "val" andalso
        XPath.evalString doc "string(count(//processing-instruction()))" = "2");
      check ("text() matches text nodes",
        XPath.evalString doc "string(//*:item[1]/text())" = "txt");
      check ("document-node(element(*))",
        XPath.evalBool doc "(/) instance of document-node(element())");
      check ("defaultElementNs applies to elements, NOT to unprefixed @k",
        evalSc "string(/root/item/@k)" = "2" andalso
        evalSc "string(/root/item/@nsA:k)" = "1");
      check ("prefix:* wildcard and *:local wildcard",
        evalSc "string(/root/nsA:*)" = "ns-a" andalso
        XPath.evalString doc "string(count(//*:item))" = "2");
      check ("attribute(k) defaults to attribute axis",
        evalSc "string(/root/item/attribute(k))" = "2")
    end

  fun testNodeComparisonsAndCombinators () =
    let
      val doc = parseDoc "<r><a id='1'/><b id='2'/><c id='3'/><d id='4'/></r>"
    in
      check ("is node identity",
        XPath.evalBool doc "(/r/b is /r/*[2]) and not(/r/a is /r/b)");
      check ("<< and >> document order",
        XPath.evalBool doc "(/r/a << /r/c) and (/r/d >> /r/b) and not(/r/b << /r/b)");
      check ("union deduplicates and sorts in document order",
        XPath.evalString doc "string-join((/r/c | /r/a | /r/c)/@id, ',')" = "1,3");
      check ("intersect",
        XPath.evalString doc "string-join(((/r/a | /r/b | /r/c) intersect (/r/b | /r/c | /r/d))/@id, ',')" = "2,3");
      check ("except",
        XPath.evalString doc "string-join((/r/* except (/r/b | /r/d))/@id, ',')" = "1,3");
      check ("XPathEval.evaluateAxis reverse proximity order",
        let
          val r = List.hd (Xdm.children doc)
          val c = List.nth (Xdm.children r, 2)
          val prevs = XPathEval.evaluateAxis ("preceding-sibling", c)
        in
          List.map (fn n => #localName (valOf (Xdm.nodeName n))) prevs = ["b", "a"]
        end);
      check ("reverse axis with multiple predicates keeps proximity order across predicates",
        XPath.evalString doc "string(/r/d/preceding-sibling::*[position() <= 2][1]/@id)" = "3" andalso
        XPath.evalString doc "string(/r/d/preceding-sibling::*[position() <= 2][2]/@id)" = "2");
      check ("innermost/outermost with element and its own attribute",
        XPath.evalBool doc "count(innermost((/r/a, /r/a/@id))) eq 1 and (innermost((/r/a, /r/a/@id)) is /r/a/@id)" andalso
        XPath.evalBool doc "count(outermost((/r/a, /r/a/@id))) eq 1 and (outermost((/r/a, /r/a/@id)) is /r/a)");
      check ("innermost/outermost match W3C ancestor definitions across full tree",
        XPath.evalBool doc
          ("let $s := /r | /r/* | /r/*/@id " ^
           "return deep-equal(innermost($s), $s except $s/ancestor::node()) and " ^
           "       deep-equal(outermost($s), $s[not(ancestor::node() intersect $s)])"));
      check ("generate-id produces distinct valid NCNames across elements, attributes, and namespaces",
        XPath.evalBool doc
          ("let $nodes := (/ | /r | /r/* | /r/*/@id | /r/namespace::*) " ^
           "return count(distinct-values($nodes ! generate-id(.))) eq count($nodes)"));
      check ("fn:path on default namespace node emits valid XPath",
        let val nsDoc = parseDoc "<root xmlns=\"urn:def\"/>"
        in
          XPath.evalString nsDoc "path((/*[1]/namespace::*[not(local-name())])[1])" =
            "/Q{urn:def}root[1]/namespace::*[not(local-name())]"
        end);
      check ("following/preceding from attribute excludes parent element and attributes",
        XPath.evalString doc "string-join(/r/b/@id/following::*/@id, ',')" = "3,4" andalso
        XPath.evalString doc "string-join(/r/c/@id/preceding::*/@id, ',')" = "1,2");
      check ("union/intersect/except reject atomic items with XPTY0004",
        let
          fun raisesXpty expr =
            ((ignore (XPath.eval doc expr); false)
             handle XPath.XPathError {code, ...} => #localName code = "XPTY0004")
        in
          raisesXpty "1 | 2" andalso raisesXpty "/r/a intersect 1" andalso raisesXpty "/r/a except 'x'"
        end)
    end

  val tests =
    Test.describe "xpath/axes"
      [Test.it "all-13-axes-and-reverse-predicates" testAll13Axes,
       Test.it "kind-tests-and-namespaces" testKindTestsAndNamespaces,
       Test.it "node-comparisons-and-combinators" testNodeComparisonsAndCombinators]
end

structure XPathAxesTestsMain = Main (struct val name = "xpath/axes" val tests = XPathAxesTests.tests end)
val () = XPathAxesTestsMain.main ()
