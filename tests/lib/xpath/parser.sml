(* libraries: test/unit xml xdm uri *)
(* Unit tests for XPath 3.1 context-sensitive lexer, parser, SequenceType
   parsing, operator precedence, EQNames, nested comments, leading-lone-slash,
   and static errors (docs/plans/lib/xml-part2.md, M6). *)
structure XPathParserTests =
struct
  val check = Expect.that

  fun parseDoc s = Xdm.fromDocument (Xml.parse s)

  fun expectErrorCode (label : string, expectedCode : string, thunk : unit -> 'a) =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle XPath.XPathError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME expectedCode)
    end

  fun testUnreservedKeywords () =
    let
      val doc = parseDoc
        ("<root>" ^
         "  <for><let><return><if>42</if><then>42</then><child>ok</child><map>ok</map></return></let></for>" ^
         "  <div><mod><and><or><eq><ne><lt><le><gt><ge><is><to><union><intersect><except>hit</except></intersect></union></to></is></ge></gt></le></lt></ne></eq></or></and></mod></div>" ^
         "  <element><attribute><node><text><comment><function><map><array><item>deep</item></array></map></function></comment></text></node></attribute></element>" ^
         "</root>")
    in
      check ("//for/let/return[if eq then and child eq map]",
        XPath.evalString doc "string(//for/let/return[if eq then and child eq map]/if)" = "42");
      check ("chain of 15 operator keywords as element names",
        XPath.evalString doc "string(/root/div/mod/and/or/eq/ne/lt/le/gt/ge/is/to/union/intersect/except)" = "hit");
      check ("chain of kind/type keywords as element names",
        XPath.evalString doc "string(/root/element/attribute/node/text/comment/function/map/array/item)" = "deep");
      check ("for $for in for return $for",
        XPath.evalString doc "string(/root ! (for $for in for return $for/let/return/child))" = "ok");
      check ("let $let := let return $let",
        XPath.evalString doc "string(/root/for ! (let $let := let return $let/return/map))" = "ok");
      check ("if (if) then then else else",
        XPath.evalString doc "string(//return ! (if (if) then then else else))" = "42");
      check ("some/every with keyword variable names",
        XPath.evalBool doc "//return ! ((some $some in if satisfies $some eq then) and (every $every in map satisfies $every eq child))");
      check ("map constructor with keyword keys and element values",
        XPath.evalString doc "string(//return ! (map { 'map' : string(map), 'if' : string(if) }?map))" = "ok");
      check ("lookup with keyword NCName ?for",
        XPath.evalString doc "string(map { 'for' : 'yes', 'return' : 'ok' }?for)" = "yes")
    end

  fun testEQNamesAndComments () =
    let
      val doc = parseDoc "<r xmlns:p=\"urn:test\"><p:item>hello</p:item><plain>world</plain></r>"
    in
      check ("EQName element step Q{urn:test}item",
        XPath.evalString doc "string(/r/Q{urn:test}item)" = "hello");
      check ("EQName no-namespace Q{}plain",
        XPath.evalString doc "string(/r/Q{}plain)" = "world");
      check ("EQName wildcard Q{urn:test}*",
        XPath.evalString doc "string(/r/Q{urn:test}*)" = "hello");
      check ("EQName function call Q{fn}concat",
        XPath.evalString doc "Q{http://www.w3.org/2005/xpath-functions}concat('a', '-', 'b')" = "a-b");
      check ("nested (: ... :) comments everywhere",
        XPath.evalString doc "(: outer (: inner (: deepest :) still :) done :) 10 (: mid :) + (: end :) 32" = "42");
      check ("comment between function name and '('",
        XPath.evalString doc "concat (: comment :) ('x', 'y')" = "xy");
      check ("doubled quotes in string literals",
        XPath.evalString doc "'it''s' || \" \" || \"a\"\"b\"" = "it's a\"b")
    end

  fun testLeadingLoneSlashAndPrecedence () =
    let
      val doc = parseDoc "<r>5</r>"
    in
      check ("lone / returns document node",
        XPath.evalBool doc "(/) instance of document-node()");
      expectErrorCode ("/ instance of fails leading-lone-slash (per XPath 3.1)", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "/ instance of document-node()");
      check ("/ + 1 treats / as lone root",
        XPath.evalString doc "/ + 1" = "6");
      check ("/ | /r parses lone / with union",
        XPath.evalString doc "string(count(/ | /r))" = "2");
      check ("/* selects root element",
        XPath.evalString doc "local-name(/*)" = "r");
      check ("(/ ) * 2 multiplies root value",
        XPath.evalString doc "(/) * 2" = "10");
      expectErrorCode ("/ * 2 fails leading-lone-slash", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "/ * 2");
      check ("arithmetic precedence",
        XPath.evalString doc "string(1 + 2 * 3 - 4 div 2)" = "5");
      check ("unary minus binds tighter than arrow",
        XPath.evalString doc "string(-5 => abs())" = "5");
      check ("decimal and double literals (.5, 1., 1e2)",
        XPath.evalBool doc "(.5 instance of xs:decimal) and (1. instance of xs:decimal) and (1e2 instance of xs:double) and (.5 + 1. eq 1.5)");
      check ("string concat || binds tighter than comparison",
        XPath.evalBool doc "'a' || 'b' eq 'ab' and 1 || 2 = '12'");
      check ("range 'to' precedence",
        XPath.evalString doc "string-join((1 + 1 to 2 * 2) ! string(.), ',')" = "2,3,4");
      check ("instance of / treat as / castable as / cast as",
        XPath.evalBool doc "('42' castable as xs:integer) and (('42' cast as xs:integer) instance of xs:integer) and ((1, 2) treat as xs:integer+)[2] eq 2");
      expectErrorCode ("treat as mismatch raises XPDY0050", "XPDY0050",
        fn () => XPath.eval doc "'abc' treat as xs:integer")
    end

  fun testStaticErrors () =
    let
      val doc = parseDoc "<r/>"
    in
      expectErrorCode ("unterminated comment", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "1 + (: unclosed");
      expectErrorCode ("unterminated string", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "'unterminated");
      expectErrorCode ("non-delimited numeric literal 10div 2", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "10div 2");
      expectErrorCode ("chained comparisons 1 < 2 < 3", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "1 < 2 < 3");
      expectErrorCode ("trailing slash a/", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "a/");
      expectErrorCode ("unbound prefix XPST0081", "XPST0081",
        fn () => XPath.compile XPath.defaultStatic "//nosuch:elem");
      expectErrorCode ("duplicate inline function param XQST0039", "XQST0039",
        fn () => XPath.compile XPath.defaultStatic "function($x, $x) { $x }");
      expectErrorCode ("unknown function XPST0017", "XPST0017",
        fn () => XPath.eval doc "fn:does-not-exist(1)");
      expectErrorCode ("unbound variable XPST0008", "XPST0008",
        fn () => XPath.eval doc "$missing");
      expectErrorCode ("cast to abstract xs:anyAtomicType XPST0080", "XPST0080",
        fn () => XPath.eval doc "'x' cast as xs:anyAtomicType");
      expectErrorCode ("castable as abstract xs:NOTATION XPST0080", "XPST0080",
        fn () => XPath.eval doc "'x' castable as xs:NOTATION");
      expectErrorCode ("reserved function name if#1", "XPST0003",
        fn () => XPath.compile XPath.defaultStatic "if#1")
    end

  fun testSequenceTypeParser () =
    let
      fun resNs "my" = SOME "urn:my"
        | resNs _ = NONE
      val st0 = XPathEval.parseSequenceType (resNs, "empty-sequence()")
      val st1 = XPathEval.parseSequenceType (resNs, "xs:integer*")
      val st2 = XPathEval.parseSequenceType (resNs, "element(my:item, xs:string?)?")
      val st3 = XPathEval.parseSequenceType (resNs, "function(xs:integer, xs:string) as xs:boolean")
      val st4 = XPathEval.parseSequenceType (resNs, "map(xs:string, xs:integer+)")
      val st5 = XPathEval.parseSequenceType (resNs, "array(xs:string*)")
    in
      check ("empty-sequence()", #2 st0 = XPathEval.OccZero);
      check ("xs:integer*", #2 st1 = XPathEval.OccStar andalso XPathEval.matchSequenceType (st1, Xdm.empty));
      check ("element(my:item, xs:string?)?",
        case st2 of
          (XPathEval.ItemKind (XPathEval.ElementKind {name = SOME {uri = SOME "urn:my", localName = "item", ...}, nillable = true, ...}), XPathEval.OccOpt) => true
        | _ => false);
      check ("function(xs:integer, xs:string) as xs:boolean",
        case st3 of
          (XPathEval.ItemFunction {params = [_, _], ret = (_, XPathEval.OccOne)}, XPathEval.OccOne) => true
        | _ => false);
      check ("map(xs:string, xs:integer+)",
        case st4 of
          (XPathEval.ItemMap {key = {localName = "string", ...}, value = (_, XPathEval.OccPlus)}, XPathEval.OccOne) => true
        | _ => false);
      check ("array(xs:string*)",
        case st5 of
          (XPathEval.ItemArray (_, XPathEval.OccStar), XPathEval.OccOne) => true
        | _ => false)
    end

  val tests =
    Test.describe "xpath/parser"
      [Test.it "unreserved-keywords" testUnreservedKeywords,
       Test.it "eqnames-and-comments" testEQNamesAndComments,
       Test.it "leading-lone-slash-and-precedence" testLeadingLoneSlashAndPrecedence,
       Test.it "static-errors" testStaticErrors,
       Test.it "sequence-type-parser" testSequenceTypeParser]
end

structure XPathParserTestsMain = Main (struct val name = "xpath/parser" val tests = XPathParserTests.tests end)
val () = XPathParserTestsMain.main ()
