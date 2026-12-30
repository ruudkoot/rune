(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XQuery Update Facility 3.0: all 5 update primitives,
   %updating functions, copy/modify/return, transform with, static
   classification (XUST0001, XUST0002), PUL conflict detection (XUDY0014-
   XUDY0021), functional immutable applyUpdates, adjacent text coalescing,
   namespace fixup, and XSD revalidation (docs/plans/lib/xml-part2.md, M9 / D5). *)
structure XQueryUpdateTests =
struct
  val check = Expect.that

  val updCfg = XQuery.withUpdate true XQuery.defaultConfig

  fun serXml seq =
    XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) seq

  fun evalXml (cfg, docOpt, src) =
    let
      val q = XQuery.compile cfg src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
    in
      serXml (#value (XQuery.evaluate dc q))
    end

  fun expectError (label, cfg, docOpt, src, expectedCode) =
    let
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
      val got =
        (let
           val q = XQuery.compile cfg src
           val res = XQuery.evaluate dc q
           val () =
             case (#updates res, docOpt) of
               (SOME p, SOME root) => ignore (XQuery.applyUpdates NONE p root)
             | _ => ()
         in NONE end)
        handle XQuery.XQueryError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME expectedCode)
    end

  fun testAllFivePrimitivesAndTransforms () =
    let
      val doc = Xdm.fromDocument (Xml.parse "<root><a id=\"1\">hello</a><b>world</b></root>")
      val origXml = Xml.toString (Xdm.toXmlDocument doc)

      val qCopy =
        "copy $c := /root " ^
        "modify ( " ^
        "  insert node <first/> as first into $c, " ^
        "  insert node <last/> as last into $c, " ^
        "  insert node <before-b/> before $c/b, " ^
        "  insert node <after-b/> after $c/b, " ^
        "  insert node attribute extra { 'yes' } into $c/b, " ^
        "  replace value of node $c/a with 'updated', " ^
        "  rename node $c/a as 'alpha', " ^
        "  delete node $c/a/@id " ^
        ") return $c"

      val qTransformWith =
        "/root transform with { " ^
        "  replace node b with <c>replaced</c>, " ^
        "  replace value of node a/@id with '99' " ^
        "}"

      val qUpdatingFunc =
        "declare %updating function local:tag($el as element(), $k as xs:string) { " ^
        "  insert node attribute tag { $k } into $el " ^
        "}; " ^
        "copy $c := <item><x/></item> modify local:tag($c/x, 'ok') return $c"
    in
      check ("copy/modify/return exercises all 5 primitives accurately",
        evalXml (updCfg, SOME doc, qCopy) =
          "<root><first/><alpha>updated</alpha><before-b/><b extra=\"yes\">world</b><after-b/><last/></root>");
      check ("transform with binds context item '.' to copied root",
        evalXml (updCfg, SOME doc, qTransformWith) =
          "<root><a id=\"99\">hello</a><c>replaced</c></root>");
      check ("%updating function invoked inside copy/modify/return",
        evalXml (updCfg, NONE, qUpdatingFunc) = "<item><x tag=\"ok\"/></item>");
      check ("original Xdm.node tree was NEVER mutated",
        Xml.toString (Xdm.toXmlDocument doc) = origXml)
    end

  fun testStandalonePulApplyUpdates () =
    let
      val doc = Xdm.fromDocument (Xml.parse "<doc><n>old</n><del/><a>x</a></doc>")
      val origStr = Xml.toString (Xdm.toXmlDocument doc)
      val q = XQuery.compile updCfg
        "(replace value of node /doc/n with 'new', delete node /doc/del, insert node <end/> as last into /doc)"
      val dc = XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic
      val res = XQuery.evaluate dc q
      val pul = Option.valOf (#updates res)
      val updated = XQuery.applyUpdates NONE pul doc
      val updatedStr = Xml.toString (Xdm.toXmlDocument updated)
    in
      check ("updating query produces SOME pul and empty sequence value",
        Xdm.isEmpty (#value res) andalso Option.isSome (#updates res));
      check ("applyUpdates returns new tree with updates applied",
        updatedStr = "<doc><n>new</n><a>x</a><end/></doc>");
      check ("applyUpdates preserves immutability of original tree",
        Xml.toString (Xdm.toXmlDocument doc) = origStr andalso not (Xdm.sameNode (doc, updated)))
    end

  fun testStaticClassificationErrors () =
    let
    in
      expectError ("updating expr in arithmetic raises XUST0001", updCfg, NONE,
        "1 + (delete node <a/>)", "XUST0001");
      expectError ("mixing updating and simple branches in if raises XUST0001", updCfg, NONE,
        "if (true()) then delete node <a/> else 42", "XUST0001");
      expectError ("updating expr in non-updating function raises XUST0001", updCfg, NONE,
        "declare function local:bad($x) { delete node $x }; local:bad(<a/>)", "XUST0001");
      expectError ("simple non-vacuous expr in %updating function raises XUST0002", updCfg, NONE,
        "declare %updating function local:bad($x) { 1 + 2 }; ()", "XUST0002");
      expectError ("simple non-vacuous expr in modify clause raises XUST0002", updCfg, NONE,
        "copy $c := <a/> modify (1 + 2) return $c", "XUST0002");
      expectError ("simple non-vacuous expr in transform with raises XUST0002", updCfg, NONE,
        "<a/> transform with { 'not updating' }", "XUST0002");
      check ("vacuous () in modify clause is allowed per XUF 3.0",
        evalXml (updCfg, NONE, "copy $c := <a/> modify () return $c") = "<a/>");
      expectError ("update syntax rejected when withUpdate is false", XQuery.defaultConfig, NONE,
        "delete node <a/>", "XPST0003")
    end

  fun testPulConflictDetection () =
    let
      val doc = Xdm.fromDocument (Xml.parse "<r><a k=\"1\"/></r>")
    in
      expectError ("XUDY0014: modifying non-copied node inside copy/modify/return", updCfg, SOME doc,
        "copy $c := /r modify (rename node /r/a as 'b') return $c", "XUDY0014");
      expectError ("XUDY0015: multiple renames on same target node", updCfg, SOME doc,
        "copy $c := /r modify (rename node $c/a as 'x', rename node $c/a as 'y') return $c", "XUDY0015");
      expectError ("XUDY0016: multiple replace nodes on same target node", updCfg, SOME doc,
        "copy $c := /r modify (replace node $c/a with <x/>, replace node $c/a with <y/>) return $c", "XUDY0016");
      expectError ("XUDY0017: multiple replace value on same target node", updCfg, SOME doc,
        "copy $c := /r modify (replace value of node $c/a with '1', replace value of node $c/a with '2') return $c", "XUDY0017");
      expectError ("XUDY0021: inserting duplicate attribute on same element", updCfg, SOME doc,
        "copy $c := /r modify (insert node attribute k { '2' } into $c/a) return $c", "XUDY0021")
    end

  fun testRevalidationAndCoalescing () =
    let
      val xsdDoc = Xml.parse
        ("<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
         "  <xs:element name=\"box\">" ^
         "    <xs:complexType><xs:sequence><xs:element name=\"count\" type=\"xs:integer\"/></xs:sequence></xs:complexType>" ^
         "  </xs:element>" ^
         "</xs:schema>")
      val schema = Xsd.compileDocument Xsd.defaultConfig xsdDoc
      val doc = Xdm.fromDocument (Xml.parse "<box><count>1</count></box>")
      val dc = XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic

      val qGood = XQuery.compile updCfg "replace value of node /box/count with '42'"
      val pulGood = Option.valOf (#updates (XQuery.evaluate dc qGood))
      val revalGood = XQuery.applyUpdates (SOME schema) pulGood doc

      val qBad = XQuery.compile updCfg "replace value of node /box/count with 'not-an-int'"
      val pulBad = Option.valOf (#updates (XQuery.evaluate dc qBad))
      val badRaised =
        (ignore (XQuery.applyUpdates (SOME schema) pulBad doc); false)
        handle XQuery.XQueryError {code, ...} => #localName code = "XQDY0027"

      val qCoalesce =
        "copy $c := <p>hello<b/>world</p> modify delete node $c/b return count($c/text()) || ':' || string($c)"
    in
      check ("applyUpdates with SOME schema succeeds and produces PSVI",
        Xdm.stringValue revalGood = "42");
      check ("applyUpdates with SOME schema rejects invalid update with XQDY0027",
        badRaised);
      check ("deleting element between text nodes coalesces adjacent text nodes",
        XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
          (#value (XQuery.evaluate XPath.defaultDynamic (XQuery.compile updCfg qCoalesce))) = "1:helloworld")
    end

  fun testUpdateHardeningAndSemantics () =
    let
      val qDynNamed =
        "declare %updating function local:u($x) { delete node $x }; " ^
        "let $f := local:u#1 return $f(<a/>)"
      val qDynInline =
        "let $f := %updating function($x) { delete node $x } return $f(<a/>)"
      val qDynPartial =
        "declare %updating function local:u($x) { delete node $x }; " ^
        "let $f := local:u(?) return $f(<a/>)"
      val qPartialSimple =
        "declare %updating function local:u($x) { delete node $x }; " ^
        "function-arity(local:u(?))"
      val qPhaseOrder =
        "copy $c := <r><a/></r> " ^
        "modify (replace node $c/a with <new/>, delete node $c/a) " ^
        "return $c"
      val qCopyLeftToRight =
        "copy $a := <x>hi</x>, $b := <y>{$a/text()}</y> " ^
        "modify (replace value of node $a with 'changed') " ^
        "return <out>{$a}{$b}</out>"
      val qLargePul =
        "copy $c := <r/> " ^
        "modify (for $i in 1 to 500 return insert node element item { $i } into $c) " ^
        "return count($c/item)"
    in
      expectError ("XUDY0038: dynamic call to %updating named function ref",
        updCfg, NONE, qDynNamed, "XUDY0038");
      expectError ("XUDY0038: dynamic call to %updating inline function",
        updCfg, NONE, qDynInline, "XUDY0038");
      expectError ("XUDY0038: dynamic call to partially applied %updating function",
        updCfg, NONE, qDynPartial, "XUDY0038");
      check ("creating partial application of %updating function is simple",
        evalXml (updCfg, NONE, qPartialSimple) = "1");
      check ("XUF 3.0 phase order: replace node (phase 4) runs before delete (phase 5)",
        evalXml (updCfg, NONE, qPhaseOrder) = "<r><new/></r>");
      check ("copy clause bindings evaluate left-to-right",
        evalXml (updCfg, NONE, qCopyLeftToRight) = "<out><x>changed</x><y>hi</y></out>");
      expectError ("UpdReplaceValue rejects '--' in comment (XQDY0072)", updCfg, NONE,
        "copy $c := <r><!-- ok --></r> modify (replace value of node $c/comment() with 'bad--comment') return $c", "XQDY0072");
      expectError ("UpdReplaceValue rejects '?>' in PI (XQDY0026)", updCfg, NONE,
        "copy $c := <r><?pi ok?></r> modify (replace value of node $c/processing-instruction() with 'bad?>pi') return $c", "XQDY0026");
      expectError ("UpdRename rejects xmlns namespace on element (XQDY0096)", updCfg, NONE,
        "copy $c := <r><a/></r> modify (rename node $c/a as QName('http://www.w3.org/2000/xmlns/', 'p:x')) return $c", "XQDY0096");
      expectError ("UpdRename rejects 'xmlns' attribute name (XQDY0044)", updCfg, NONE,
        "copy $c := <r><a k=\"1\"/></r> modify (rename node $c/a/@k as 'xmlns') return $c", "XQDY0044");
      expectError ("UpdRename rejects namespaced PI target (XQDY0064)", updCfg, NONE,
        "copy $c := <r><?pi ok?></r> modify (rename node $c/processing-instruction() as QName('urn:a', 'p:target')) return $c", "XQDY0064");
      check ("large 500-primitive PUL validates and applies cleanly",
        evalXml (updCfg, NONE, qLargePul) = "500")
    end

  val tests =
    Test.describe "xquery/update"
      [Test.it "five-primitives-and-transforms" testAllFivePrimitivesAndTransforms,
       Test.it "standalone-pul-apply-updates" testStandalonePulApplyUpdates,
       Test.it "static-classification-xust0001-xust0002" testStaticClassificationErrors,
       Test.it "pul-conflict-detection-xudy0014-xudy0021" testPulConflictDetection,
       Test.it "revalidation-and-text-coalescing" testRevalidationAndCoalescing,
       Test.it "update-hardening-and-semantics" testUpdateHardeningAndSemantics]
end

structure XQueryUpdateTestsMain = Main (struct val name = "xquery/update" val tests = XQueryUpdateTests.tests end)
val () = XQueryUpdateTestsMain.main ()
