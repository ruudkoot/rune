(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XQuery 3.1 prologs, library modules, %public/%private
   visibility, mutual recursion, circular variable detection, external
   variables, context item declarations, and output:* serialization options
   (docs/plans/lib/xml-part2.md, M8). *)
structure XQueryModulesTests =
struct
  val check = Expect.that

  fun evalStrCfg (cfg, dc, src) =
    let
      val q = XQuery.compile cfg src
      val res = XQuery.evaluate dc q
    in
      XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value res)
    end

  fun expectError (label, cfg, dc, src, expectedCode) =
    let
      val got =
        (ignore (XQuery.evaluate dc (XQuery.compile cfg src)); NONE)
        handle XQuery.XQueryError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME expectedCode)
    end

  fun testPrologAndMutualRecursion () =
    let
      val qMutual =
        "xquery version \"3.1\"; " ^
        "declare function local:even($n as xs:integer) as xs:boolean { if ($n eq 0) then true() else local:odd($n - 1) }; " ^
        "declare function local:odd($n as xs:integer) as xs:boolean { if ($n eq 0) then false() else local:even($n - 1) }; " ^
        "local:even(10) || ',' || local:odd(7) || ',' || local:even(5)"

      val qForwardVar =
        "declare variable $a := $b + 10; " ^
        "declare variable $b := 32; " ^
        "$a"

      val qExtVar =
        "declare variable $x as xs:integer external; " ^
        "declare variable $y as xs:integer external := 5; " ^
        "$x + $y"

      val dcExt =
        XPath.withVariable ({uri = NONE, localName = "x", prefix = NONE},
          Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "37"))))
          XPath.defaultDynamic

      val qCtxItem =
        "declare context item as element() := <doc><v>99</v></doc>; " ^
        "string(./v)"

      val qBaseUri =
        "declare base-uri \"https://example.org/app/query.xq\"; " ^
        "string(static-base-uri())"

      val qDefFuncNs =
        "declare default function namespace \"http://www.w3.org/2005/xpath-functions/math\"; " ^
        "fn:string(fn:floor(pi() * 100))"
    in
      check ("mutually recursive prolog functions",
        evalStrCfg (XQuery.defaultConfig, XPath.defaultDynamic, qMutual) = "true,true,false");
      check ("forward variable reference in prolog",
        evalStrCfg (XQuery.defaultConfig, XPath.defaultDynamic, qForwardVar) = "42");
      check ("external variable with supplied value and default fallback",
        evalStrCfg (XQuery.defaultConfig, dcExt, qExtVar) = "42");
      check ("declare context item default value",
        evalStrCfg (XQuery.defaultConfig, XPath.defaultDynamic, qCtxItem) = "99");
      check ("declare base-uri exposes static-base-uri()",
        evalStrCfg (XQuery.defaultConfig, XPath.defaultDynamic, qBaseUri) = "https://example.org/app/query.xq");
      check ("declare default function namespace",
        evalStrCfg (XQuery.defaultConfig, XPath.defaultDynamic, qDefFuncNs) = "314");
      expectError ("unsupported xquery version raises XQST0031",
        XQuery.defaultConfig, XPath.defaultDynamic, "xquery version \"9.9\"; 1", "XQST0031");
      expectError ("circular variable dependency raises XQDY0054",
        XQuery.defaultConfig, XPath.defaultDynamic, "declare variable $a := $b; declare variable $b := $a; $a", "XQDY0054");
      expectError ("duplicate variable declaration raises XQST0049",
        XQuery.defaultConfig, XPath.defaultDynamic, "declare variable $x := 1; declare variable $x := 2; $x", "XQST0049");
      expectError ("duplicate function declaration raises XQST0034",
        XQuery.defaultConfig, XPath.defaultDynamic, "declare function local:f($x) { $x }; declare function local:f($y) { $y }; local:f(1)", "XQST0034")
    end

  fun testLibraryModulesAndVisibility () =
    let
      val mathModSrc =
        "xquery version \"3.1\"; " ^
        "module namespace m = \"urn:demo:math\"; " ^
        "declare %public variable $m:factor as xs:integer := 3; " ^
        "declare %private variable $m:secret := 999; " ^
        "declare %private function m:helper($x as xs:integer) as xs:integer { $x + 1 }; " ^
        "declare %public function m:triple-plus($x as xs:integer) as xs:integer { m:helper($x) * $m:factor }; "

      val badNsModSrc =
        "module namespace b = \"urn:demo:bad\"; " ^
        "declare function local:oops() { 1 };"

      fun resolver (targetNs, hints) =
        let val _ = hints in
          if targetNs = "urn:demo:math" then SOME mathModSrc
          else if targetNs = "urn:demo:bad" then SOME badNsModSrc
          else NONE
        end

      val cfg = XQuery.withModuleResolver resolver XQuery.defaultConfig

      val qUse =
        "import module namespace mm = \"urn:demo:math\" at \"math.xqm\"; " ^
        "mm:triple-plus(13) || ',' || $mm:factor"

      val qCallPrivate =
        "import module namespace mm = \"urn:demo:math\"; " ^
        "mm:helper(1)"

      val qReadPrivate =
        "import module namespace mm = \"urn:demo:math\"; " ^
        "$mm:secret"
    in
      check ("imported library module public function and variable",
        evalStrCfg (cfg, XPath.defaultDynamic, qUse) = "42,3");
      expectError ("private imported function is hidden (XPST0017)",
        cfg, XPath.defaultDynamic, qCallPrivate, "XPST0017");
      expectError ("private imported variable is hidden (XPST0008)",
        cfg, XPath.defaultDynamic, qReadPrivate, "XPST0008");
      expectError ("missing module raises XQST0059",
        cfg, XPath.defaultDynamic, "import module namespace z = \"urn:missing\"; 1", "XQST0059");
      expectError ("library module member outside target namespace raises XQST0048",
        cfg, XPath.defaultDynamic, "import module namespace b = \"urn:demo:bad\"; 1", "XQST0048")
    end

  fun testSerializationOptions () =
    let
      val qJson =
        "declare option output:method \"json\"; " ^
        "map { \"a\" : 1, \"b\" : [true(), ()] }"
      val cqJson = XQuery.compile XQuery.defaultConfig qJson
      val serJson = XdmSerialize.serializeString (XQuery.serializationParams cqJson) (#value (XQuery.evaluate XPath.defaultDynamic cqJson))

      val qXml =
        "declare option output:method \"xml\"; " ^
        "declare option output:omit-xml-declaration \"yes\"; " ^
        "declare option output:item-separator \"|\"; " ^
        "(<a/>, <b/>)"
      val cqXml = XQuery.compile XQuery.defaultConfig qXml
      val serXml = XdmSerialize.serializeString (XQuery.serializationParams cqXml) (#value (XQuery.evaluate XPath.defaultDynamic cqXml))
    in
      check ("declare option output:method json serializes via serializationParams",
        serJson = "{\"a\":1,\"b\":[true,null]}");
      check ("declare option output:omit-xml-declaration and item-separator",
        serXml = "<a/>|<b/>")
    end

  val tests =
    Test.describe "xquery/modules"
      [Test.it "prolog-and-mutual-recursion" testPrologAndMutualRecursion,
       Test.it "library-modules-and-visibility" testLibraryModulesAndVisibility,
       Test.it "serialization-options" testSerializationOptions]
end

structure XQueryModulesTestsMain = Main (struct val name = "xquery/modules" val tests = XQueryModulesTests.tests end)
val () = XQueryModulesTestsMain.main ()
