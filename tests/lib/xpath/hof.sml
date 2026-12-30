(* libraries: test/unit xml xdm uri *)
(* Unit tests for XPath 3.1 Higher-Order Functions: inline functions, closures,
   named function references, partial function application, arrow '=>', simple
   map '!', HOF built-ins, function coercion and recursion limits
   (docs/plans/lib/xml-part2.md, M6). *)
structure XPathHofTests =
struct
  val check = Expect.that

  val emptyDoc = Xdm.fromDocument (Xml.parse "<r/>")
  fun evalS expr = XPath.evalString emptyDoc expr
  fun evalB expr = XPath.evalBool emptyDoc expr

  fun expectError (label, codeExpected, f) =
    let
      val got =
        (ignore (f ()); NONE)
        handle XPath.XPathError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ codeExpected ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME codeExpected)
    end

  fun testInlineFunctionsAndClosures () =
    (
      check ("inline function with typed params and return",
        evalS "string((function($x as xs:integer, $y as xs:integer) as xs:integer { $x * $y })(6, 7))" = "42");
      check ("lexical closure captures let variable",
        evalS "let $k := 10, $addK := function($x) { $x + $k } return string($addK(32))" = "42");
      check ("inline function returning closure (currying)",
        evalS "let $mk := function($a) { function($b) { $a * 100 + $b } } return string($mk(4)(2))" = "402");
      check ("inline function clears context item (XPDY0002)",
        let
          val got =
            (ignore (XPath.eval emptyDoc "(function() { . })()"); NONE)
            handle XPath.XPathError {code, ...} => SOME (#localName code)
        in got = SOME "XPDY0002" end);
      expectError ("inline function parameter type mismatch raises XPTY0004", "XPTY0004",
        fn () => XPath.eval emptyDoc "(function($x as xs:integer) { $x })('not-an-int')");
      check ("recursive factorial via self-passing inline function",
        evalS ("let $fact := function($self, $n) { if ($n le 1) then 1 else $n * $self($self, $n - 1) } " ^
               "return string($fact($fact, 6))") = "720");
      check ("maxCallDepth stops recursive inline function even with maxSteps=NONE",
        let
          val dc = XPath.withLimits {maxSteps = NONE, maxCallDepth = SOME 20, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          val c = XPath.compile XPath.defaultStatic "let $loop := function($f, $n) { $f($f, $n + 1) } return $loop($loop, 0)"
        in
          (ignore (XPath.evaluate dc c); false)
          handle XPath.XPathError {code, message, ...} =>
            #localName code = "FOER0000" andalso String.isSubstring "maxCallDepth" message
        end);
      check ("maxCallDepth stops custom function invoked via fn:function-lookup",
        let
          val qRec = {uri = SOME "urn:test", localName = "rec", prefix = SOME "t"}
          val sc = XPath.withNamespace ("t", "urn:test") XPath.defaultStatic
          val c = XPath.compile sc "let $f := function-lookup(xs:QName('t:rec'), 1) return $f(0)"
          val cCall = XPath.compile sc "let $f := function-lookup(xs:QName('t:rec'), 1) return $f(1)"
          fun recImpl (d, _) = XPath.evaluate d cCall
          val dc =
            XPath.withLimits {maxSteps = NONE, maxCallDepth = SOME 10, maxRegexSteps = SOME 1000}
              (XPath.withCustomFunction (qRec, 1, recImpl) XPath.defaultDynamic)
        in
          (ignore (XPath.evaluate dc c); false)
          handle XPath.XPathError {code, message, ...} =>
            #localName code = "FOER0000" andalso String.isSubstring "maxCallDepth" message
        end)
    )

  fun testNamedRefsPartialAndArrow () =
    (
      check ("named function references (#arity) and inspection",
        evalS "let $f := fn:concat#3 return $f('a', 'b', 'c')" = "abc" andalso
        evalS "string(function-arity(concat#4))" = "4" andalso
        evalS "local-name-from-QName(function-name(math:sqrt#1))" = "sqrt" andalso
        evalB "empty(function-name(function($x) { $x }))" andalso
        evalS "string(function-lookup(xs:QName('math:pow'), 2)(2, 8))" = "256" andalso
        evalB "empty(function-lookup(xs:QName('fn:no-such-fn'), 1))");
      check ("partial function application with ?",
        evalS "let $f := concat(?, '-', ?) return $f('left', 'right')" = "left-right" andalso
        evalS "let $sub := substring('abcdef', ?, 3) return $sub(2)" = "bcd" andalso
        evalS "let $f := function($a, $b, $c) { $a + $b * $c }, $p := $f(?, 10, ?) return string($p(5, 3))" = "35");
      check ("arrow operator => chaining, $var target, (expr) target, and partial arrow",
        evalS "'  hello world  ' => normalize-space() => upper-case() => tokenize(' ') => reverse() => string-join('-')" = "WORLD-HELLO" andalso
        evalS "let $sq := function($x) { $x * $x } return string(5 => $sq())" = "25" andalso
        evalS "string(5 => (function($a, $b) { $a + $b })(37))" = "42" andalso
        evalS "let $g := 'hello' => concat(?, '!') return $g(' world')" = "hello world!");
      check ("simple map operator ! with position() and last()",
        evalS "string-join((10, 20, 30) ! (position() || '/' || last() || ':' || .), ',')" = "1/3:10,2/3:20,3/3:30");
      expectError ("partial arrow with non-function target raises XPTY0004 immediately", "XPTY0004",
        fn () => XPath.eval emptyDoc "1 => (42)(?)");
      expectError ("partial arrow with wrong arity raises XPTY0004 immediately", "XPTY0004",
        fn () => XPath.eval emptyDoc "let $f := function($x) { $x } return 1 => $f(?, ?)");
      check ("fn:function-lookup with negative or huge arity returns empty sequence",
        evalB "empty(function-lookup(xs:QName('fn:concat'), -1)) and empty(function-lookup(xs:QName('fn:concat'), 9999999999999999999999))")
    )

  fun testHofBuiltinsAndCoercion () =
    let
      val add1 = Xdm.makeFunc {
        name = NONE,
        arity = 1,
        call = fn [s] =>
          let
            val n = case XPathEval.atomize s of [{value = XdmAtomic.AInteger iv, ...}] => iv | _ => IntInf.fromInt 0
          in Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.+ (n, IntInf.fromInt 1))))) end
        | _ => Xdm.empty
      }
      val fnTy = XPathEval.parseSequenceType (fn _ => NONE, "function(xs:integer) as xs:integer")
      val coerced = XPathEval.coerceSequenceType (fnTy, Xdm.singleton (Xdm.Func add1))
      val coercedItem = valOf (Xdm.head coerced)
    in
      check ("fn:for-each, fn:filter, fn:fold-left, fn:fold-right, fn:for-each-pair",
        evalS "string-join(for-each(1 to 4, function($x){ $x * $x }) ! string(.), ',')" = "1,4,9,16" andalso
        evalS "string-join(filter(1 to 6, function($x){ $x mod 2 eq 1 }) ! string(.), ',')" = "1,3,5" andalso
        evalS "string(fold-left(1 to 5, 0, function($acc, $x){ $acc + $x }))" = "15" andalso
        evalS "fold-right(('a', 'b', 'c'), '', function($x, $acc){ '(' || $x || $acc || ')' })" = "(a(b(c)))" andalso
        evalS "string-join(for-each-pair((1, 2, 3), (10, 20), function($a, $b){ $a + $b }) ! string(.), ',')" = "11,22");
      check ("fn:sort default, collation, custom key function, and stability",
        evalS "string-join(sort((3, 1, 4, 1, 5)) ! string(.), ',')" = "1,1,3,4,5" andalso
        evalS "string-join(sort(('b', 'A', 'c', 'B'), 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive'), ',')" = "A,b,B,c" andalso
        evalS "string-join(sort(('bb', 'a', 'ccc', 'dd'), (), string-length#1), ',')" = "a,bb,dd,ccc");
      check ("fn:apply and arity mismatch FOAP0001",
        evalS "apply(concat#3, ['X', '-', 'Y'])" = "X-Y");
      expectError ("fn:apply arity mismatch raises FOAP0001", "FOAP0001",
        fn () => XPath.eval emptyDoc "apply(concat#2, ['a', 'b', 'c'])");
      check ("XPathEval.coerceSequenceType wraps function item and coerces untypedAtomic args",
        case coercedItem of
          Xdm.Func f =>
            let
              val res = Xdm.callFunc (f, [Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.UntypedAtomic, "41")))])
            in XPathEval.stringValueOfItem (valOf (Xdm.head res)) = "42" end
        | _ => false);
      expectError ("fn:filter rejects non-boolean predicate return with XPTY0004", "XPTY0004",
        fn () => XPath.eval emptyDoc "filter((1, 2), function($x) { 'yes' })");
      expectError ("array:filter rejects non-boolean predicate return with XPTY0004", "XPTY0004",
        fn () => XPath.eval emptyDoc "array:filter([1, 2], function($x) { 1 })");
      expectError ("fn:for-each checks function arity even on empty sequence", "XPTY0004",
        fn () => XPath.eval emptyDoc "for-each((), concat#3)");
      expectError ("fn:filter checks function arity even on empty sequence", "XPTY0004",
        fn () => XPath.eval emptyDoc "filter((), true#0)");
      check ("fn:fold-right on 2000 items runs tail-recursively",
        evalS "string(fold-right(1 to 2000, 0, function($x, $acc) { $x + $acc }))" = "2001000");
      check ("coerceSequenceType casts untypedAtomic to xs:numeric (double)",
        let
          val numTy = XPathEval.parseSequenceType (fn _ => NONE, "xs:numeric")
          val out = XPathEval.coerceSequenceType (numTy, Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.UntypedAtomic, "3.5"))))
        in
          XPathEval.stringValueOfItem (valOf (Xdm.head out)) = "3.5"
        end);
      expectError ("coerceSequenceType rejects untypedAtomic to xs:QName with XPTY0117", "XPTY0117",
        fn () =>
          let
            val qTy = XPathEval.parseSequenceType (fn _ => NONE, "xs:QName")
          in
            XPathEval.coerceSequenceType (qTy, Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.UntypedAtomic, "foo"))))
          end)
    end

  val tests =
    Test.describe "xpath/hof"
      [Test.it "inline-functions-and-closures" testInlineFunctionsAndClosures,
       Test.it "named-refs-partial-and-arrow" testNamedRefsPartialAndArrow,
       Test.it "hof-builtins-and-coercion" testHofBuiltinsAndCoercion]
end

structure XPathHofTestsMain = Main (struct val name = "xpath/hof" val tests = XPathHofTests.tests end)
val () = XPathHofTestsMain.main ()
