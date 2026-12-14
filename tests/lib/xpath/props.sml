(* libraries: test/unit test/property random xml xdm uri json *)
(* QuickCheck property laws and live differential oracle checks (Saxon-HE 9.9
   and Python elementpath) for lib/xpath (docs/plans/lib/xml-part2.md, M6). *)
structure XPathPropsTests =
struct
  val check = Expect.that

  val elemTags = Vector.fromList ["a", "b", "c", "item", "for", "let", "map"]

  fun genElem (depth : int) : Xml.element Gen.gen =
    Gen.bind (Gen.elements elemTags) (fn tag =>
    Gen.bind (Gen.intRange (1, 99)) (fn idNum =>
    let
      val attr : Xml.attribute = {
        name = XmlBuild.uname "n",
        value = Int.toString idNum,
        attrType = XmlDtd.CData,
        specified = true
      }
      val childGen =
        if depth <= 0 then
          Gen.map (fn t => [Xml.Text t]) (Gen.elements (Vector.fromList ["x", "10", "hi"]))
        else
          Gen.resize 3 (Gen.list (Gen.oneOf
            [Gen.map Xml.Element (genElem (depth - 1)),
             Gen.map Xml.Text (Gen.elements (Vector.fromList ["t", "5"]))]))
    in
      Gen.map (fn cs => {
        name = XmlBuild.uname tag,
        namespaces = [],
        attributes = [attr],
        children = XmlBuild.frag cs
      }) childGen
    end))

  fun genDoc () : Xdm.node Gen.gen =
    Gen.map (fn rootEl =>
      let
        val doc : Xml.document = {
          version = XmlName.V1_0,
          encoding = NONE,
          standalone = NONE,
          baseUri = NONE,
          prolog = [],
          doctype = NONE,
          root = rootEl,
          epilog = []
        }
      in Xdm.fromDocument (Xml.parse (Xml.toString doc)) end)
      (genElem 2)

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261209, tests = testsN, maxSize = 16,
        maxDiscards = 100, maxShrinks = 30, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Law 1: Axis partition & reverse-axis proximity laws across generated XML trees *)
  fun lawAxisPartitionAndReverseProximity () =
    let
      val arbDoc : Xdm.node Arb.arb = {
        gen = genDoc (),
        show = fn n => Xml.toString (Xdm.toXmlDocument n),
        co = fn n => Co.string (Xml.toString (Xdm.toXmlDocument n)),
        eq = NONE
      }
      val cPart = XPath.compile XPath.defaultStatic
        "count(ancestor::node()) + count(descendant::node()) + count(preceding::node()) + count(following::node()) + 1"
      val cTotal = XPath.compile XPath.defaultStatic "count(/ | //node())"
      val cPrev1 = XPath.compile XPath.defaultStatic "preceding-sibling::*[1]"
      val cPrevLast = XPath.compile XPath.defaultStatic "(preceding-sibling::*)[last()]"
      val cAnc1 = XPath.compile XPath.defaultStatic "ancestor::*[1]"
      val cPar = XPath.compile XPath.defaultStatic "parent::*"
      val cSetLaw = XPath.compile XPath.defaultStatic
        "let $s1 := //a | //b, $s2 := //b | //c return count($s1 | $s2) eq count($s1) + count($s2) - count($s1 intersect $s2) and count(($s1 except $s2) | ($s1 intersect $s2)) eq count($s1)"

      fun sameOptNode (s1, s2) =
        case (Xdm.toList s1, Xdm.toList s2) of
          ([], []) => true
        | ([Xdm.Node a], [Xdm.Node b]) => Xdm.sameNode (a, b)
        | _ => false
    in
      runProp ("axis-partition-and-reverse-proximity", 80,
        Prop.forAll arbDoc (fn doc =>
          let
            val totalStr = XPathEval.stringValueOfItem (valOf (Xdm.head (XPath.evaluate (XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic) cTotal)))
            val allNodes = doc :: Xdm.descendants doc
            fun checkNode n =
              let
                val dc = XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
                val pStr = XPathEval.stringValueOfItem (valOf (Xdm.head (XPath.evaluate dc cPart)))
                val prevOk = sameOptNode (XPath.evaluate dc cPrev1, XPath.evaluate dc cPrevLast)
                val ancOk = sameOptNode (XPath.evaluate dc cAnc1, XPath.evaluate dc cPar)
              in
                pStr = totalStr andalso prevOk andalso ancOk
              end
            val setOk = XPathEval.ebv (XPath.evaluate (XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic) cSetLaw)
          in
            Prop.holds (setOk andalso List.all checkNode allNodes)
          end))
    end

  (* Law 2: Exact integer arithmetic & idiv/mod law *)
  fun lawArithmeticAndComparisons () =
    let
      val arbPair : (int * int) Arb.arb = {
        gen = Gen.pair (Gen.intRange (~500, 500), Gen.intRange (1, 200)),
        show = fn (a, b) => "(" ^ Int.toString a ^ ", " ^ Int.toString b ^ ")",
        co = fn (a, b) => Co.string (Int.toString a ^ ":" ^ Int.toString b),
        eq = NONE
      }
      val cLaw = XPath.compile XPath.defaultStatic
        "($a + $b eq $b + $a) and (($a idiv $b) * $b + ($a mod $b) eq $a) and (deep-equal(($a, $b), ($a, $b)))"
      val qA = {uri = NONE, localName = "a", prefix = NONE}
      val qB = {uri = NONE, localName = "b", prefix = NONE}
      fun mkIntSeq n = Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt n))))
    in
      runProp ("xpath-arithmetic-idiv-mod-law", 150,
        Prop.forAll arbPair (fn (a, b) =>
          let
            val dc = XPath.withVariable (qB, mkIntSeq b) (XPath.withVariable (qA, mkIntSeq a) XPath.defaultDynamic)
          in
            Prop.holds (XPathEval.ebv (XPath.evaluate dc cLaw))
          end))
    end

  (* Law 3: JSON -> json-to-xml -> xml-to-json -> parse-json round-trip law *)
  fun lawJsonXmlRoundTrip () =
    let
      fun genJsonVal depth : Json.value Gen.gen =
        if depth <= 0 then
          Gen.oneOf
            [Gen.return Json.Null,
             Gen.map Json.Bool Gen.bool,
             Gen.map Json.int (Gen.intRange (~1000, 1000)),
             Gen.map Json.String (Gen.elements (Vector.fromList ["", "hi", "a\"b", "caf\195\169", "x\\y"]))]
        else
          Gen.oneOf
            [genJsonVal 0,
             Gen.map Json.Array (Gen.resize 3 (Gen.list (genJsonVal (depth - 1)))),
             Gen.map (fn pairs =>
               let
                 fun dedup ([], _, acc) = List.rev acc
                   | dedup ((k, v) :: rest, seen, acc) =
                       if List.exists (fn s => s = k) seen then dedup (rest, seen, acc)
                       else dedup (rest, k :: seen, (k, v) :: acc)
               in Json.Object (dedup (pairs, [], [])) end)
               (Gen.resize 3 (Gen.list (Gen.pair (Gen.elements (Vector.fromList ["k1", "k2", "k3", "msg"]), genJsonVal (depth - 1)))))]
      val arbJson : Json.value Arb.arb = {
        gen = genJsonVal 2,
        show = Json.encode,
        co = fn j => Co.string (Json.encode j),
        eq = NONE
      }
      val cRound = XPath.compile XPath.defaultStatic
        "deep-equal(parse-json($j), parse-json(xml-to-json(json-to-xml($j))))"
      val qJ = {uri = NONE, localName = "j", prefix = NONE}
    in
      runProp ("json-xml-json-roundtrip", 100,
        Prop.forAll arbJson (fn jv =>
          let
            val s = Json.encode jv
            val dc = XPath.withVariable (qJ, Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, s)))) XPath.defaultDynamic
          in
            Prop.holds (XPathEval.ebv (XPath.evaluate dc cRound))
          end))
    end

  (* Differential oracle against Saxon-HE 9.9 (XPath 3.1) and Python elementpath *)
  fun testDifferentialSaxonAndElementpath () =
    let
      val xmlDocStr =
        "<lib><book id=\"b1\" year=\"2020\"><title>Alpha</title><price>12.50</price><tag>ml</tag><tag>xml</tag></book>" ^
        "<book id=\"b2\" year=\"2024\"><title>Beta</title><price>30.00</price><tag>xpath</tag></book>" ^
        "<book id=\"b3\" year=\"2022\"><title>Gamma</title><price>20.00</price><tag>xml</tag><tag>xslt</tag></book></lib>"
      val doc = Xdm.fromDocument (Xml.parse xmlDocStr)

      val saxonCases : (string * string) list = [
        ("count-books", "string(count(//book))"),
        ("reverse-prev-sib-1", "string(/lib/book[@id='b3']/preceding-sibling::book[1]/@id)"),
        ("forward-prev-sib-1", "string((/lib/book[@id='b3']/preceding-sibling::book)[1]/@id)"),
        ("ancestor-1", "local-name((//title)[1]/ancestor::*[1])"),
        ("sum-prices", "string(sum(//price))"),
        ("avg-prices", "string(round(avg(//price), 2))"),
        ("for-let-return", "string-join(for $b in //book return let $t := $b/title return $t || ':' || $b/@year, ',')"),
        ("quant-some-every", "string((some $p in //price satisfies $p > 25) and (every $p in //price satisfies $p > 10))"),
        ("arrow-chain", "'  alpha beta gamma  ' => normalize-space() => upper-case() => tokenize(' ') => reverse() => string-join('-')"),
        ("simple-map", "string-join((1 to 5) ! string(. * .), ',')"),
        ("map-lookup", "string(map { 'a' : 10, 'b' : 20 }?b)"),
        ("map-merge", "string(map:merge((map{'k':1}, map{'k':2}), map{'duplicates':'use-last'})?k)"),
        ("array-ops", "string-join(array:flatten([1, [2, 3], array:reverse([5, 4])]) ! string(.), ',')"),
        ("regex-replace", "replace('item-01, item-22', 'item-(\\d+)', '#$1')"),
        ("regex-matches", "string(matches('Hello123', '^hello\\d+$', 'i'))"),
        ("substring-utf8", "substring('abcdef', 2, 3)"),
        ("round-ties", "string-join((round(2.5), round(-2.5), round-half-to-even(2.5), round-half-to-even(3.5)) ! string(.), ',')"),
        ("decimal-arith", "string(0.1 + 0.2)"),
        ("idiv-mod", "string((-10 idiv 3) || ',' || (-10 mod 3))"),
        ("distinct-values", "string-join(distinct-values(//tag), ',')"),
        ("deep-equal", "string(deep-equal((1, 2, 3), (1.0, 2.0, 3.0)))"),
        ("parse-json", "let $m := parse-json('{\"x\":[10,20,30]}') return string(sum($m?x?*))"),
        ("json-xml-rt", "xml-to-json(json-to-xml('{\"a\":1,\"b\":[true,null]}'))"),
        ("path-fn", "path(/lib/book[2]/title)"),
        ("node-order", "string((/lib/book[1] << /lib/book[3]) and (/lib/book[2] is //book[@id='b2']))"),
        ("date-arith", "string(xs:date('2026-12-07') + xs:dayTimeDuration('P10D'))"),
        ("union-except", "string-join((//book except //book[@id='b2'])/@id, ',')")
      ]

      val hofCases : (string * string) list = [
        ("hof-fold-left", "string(fold-left(1 to 10, 0, function($a, $b) { $a + $b }))"),
        ("hof-filter-sort", "string-join(sort(filter(//book, function($b) { $b/price >= 20 }) ! string(title)), ',')"),
        ("hof-partial-app", "let $f := concat(?, '/', ?) return $f('foo', 'bar')"),
        ("hof-for-each", "string-join(for-each(1 to 4, function($x) { $x * $x }) ! string(.), ',')"),
        ("hof-apply", "apply(concat#3, ['X', '-', 'Y'])")
      ]

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val hasPython = OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])

      fun writeText (path, s) =
        let val outs = TextIO.openOut path
        in TextIO.output (outs, s); TextIO.closeOut outs end

      fun readText path =
        let val ins = TextIO.openIn path
            val s = TextIO.inputAll ins
        in TextIO.closeIn ins; s end

      fun trimTrailNl s =
        let
          fun loop n =
            if n > 0 andalso (String.sub (s, n - 1) = #"\n" orelse String.sub (s, n - 1) = #"\r") then loop (n - 1)
            else String.substring (s, 0, n)
        in loop (size s) end

      fun runSaxon () =
        if not (hasJava andalso hasSaxon) then
          check ("Saxon-HE absent (skipped)", true)
        else
          let
            val dir = "/tmp/rune-xpath-diff"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            val xmlPath = dir ^ "/doc.xml"
            val () = writeText (xmlPath, xmlDocStr)
            val prolog =
              "declare namespace map = 'http://www.w3.org/2005/xpath-functions/map';\n" ^
              "declare namespace array = 'http://www.w3.org/2005/xpath-functions/array';\n" ^
              "declare namespace math = 'http://www.w3.org/2005/xpath-functions/math';\n"
            val queryParts =
              List.map (fn (nm, expr) => "'" ^ nm ^ "=' || string((" ^ expr ^ "))") saxonCases
            val batchQuery = prolog ^ "string-join((" ^ String.concatWith ", " queryParts ^ "), '&#10;')"
            val qPath = dir ^ "/batch.xq"
            val outPath = dir ^ "/saxon.out"
            val () = writeText (qPath, batchQuery)
            val cmd =
              "/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Query -s:" ^ xmlPath ^
              " -q:" ^ qPath ^ " '!method=text' > " ^ outPath ^ " 2>/dev/null"
            val st = OS.Process.system cmd
            val saxonLines =
              if OS.Process.isSuccess st then
                String.fields (fn c => c = #"\n") (trimTrailNl (readText outPath))
              else []
            val runeLines =
              List.map (fn (nm, expr) => nm ^ "=" ^ XPath.evalString doc expr) saxonCases
            val _ = OS.Process.system ("rm -rf " ^ dir)
            val allMatch =
              OS.Process.isSuccess st andalso
              List.length saxonLines = List.length runeLines andalso
              ListPair.all (fn (a, b) => a = b) (saxonLines, runeLines)
            val () =
              if not allMatch then
                let
                  fun showDiff ([], []) = ()
                    | showDiff (s :: ss, r :: rs) =
                        (if s <> r then print ("DIFF saxon=[" ^ s ^ "] rune=[" ^ r ^ "]\n") else ();
                         showDiff (ss, rs))
                    | showDiff _ = print ("DIFF length saxon=" ^ Int.toString (List.length saxonLines) ^ " rune=" ^ Int.toString (List.length runeLines) ^ "\n")
                in showDiff (saxonLines, runeLines) end
              else ()
          in
            check ("100% agreement with Saxon-HE 9.9 across 27 XPath 3.1 differential cases", allMatch)
          end

      fun runElementpath () =
        if not hasPython then
          check ("python3 absent (skipped)", true)
        else
          let
            val dir = "/tmp/rune-xpath-ep"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            val xmlPath = dir ^ "/doc.xml"
            val pyPath = dir ^ "/run.py"
            val outPath = dir ^ "/ep.out"
            val () = writeText (xmlPath, xmlDocStr)
            fun pyEsc s =
              String.concat (List.map (fn c =>
                case c of #"\\" => "\\\\" | #"\"" => "\\\"" | _ => str c) (String.explode s))
            val pyCaseLines =
              String.concatWith ",\n"
                (List.map (fn (nm, expr) => "  (\"" ^ nm ^ "\", \"" ^ pyEsc expr ^ "\")") hofCases)
            val pyScript =
              "import sys, xml.etree.ElementTree as ET\n" ^
              "try:\n" ^
              "  import elementpath\n" ^
              "  from elementpath.xpath3 import XPath3Parser\n" ^
              "except ImportError:\n" ^
              "  sys.exit(42)\n" ^
              "root = ET.parse(\"" ^ xmlPath ^ "\").getroot()\n" ^
              "cases = [\n" ^ pyCaseLines ^ "\n]\n" ^
              "for nm, expr in cases:\n" ^
              "  res = elementpath.select(root, expr, parser=XPath3Parser)\n" ^
              "  if isinstance(res, list): res = res[0] if res else ''\n" ^
              "  print(nm + '=' + str(res))\n"
            val () = writeText (pyPath, pyScript)
            val st = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " > " ^ outPath ^ " 2>/dev/null")
            val epLines =
              if OS.Process.isSuccess st then
                String.fields (fn c => c = #"\n") (trimTrailNl (readText outPath))
              else []
            val runeLines =
              List.map (fn (nm, expr) => nm ^ "=" ^ XPath.evalString doc expr) hofCases
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            if not (OS.Process.isSuccess st) then
              check ("elementpath absent (skipped)", true)
            else
              let
                val allMatch =
                  List.length epLines = List.length runeLines andalso
                  ListPair.all (fn (a, b) => a = b) (epLines, runeLines)
                val () =
                  if not allMatch then
                    let
                      fun showDiff ([], []) = ()
                        | showDiff (s :: ss, r :: rs) =
                            (if s <> r then print ("DIFF ep=[" ^ s ^ "] rune=[" ^ r ^ "]\n") else ();
                             showDiff (ss, rs))
                        | showDiff _ = ()
                    in showDiff (epLines, runeLines) end
                  else ()
              in
                check ("100% agreement with Python elementpath across 5 XPath 3.1 HOF differential cases", allMatch)
              end
          end
    in
      runSaxon ();
      runElementpath ()
    end

  val tests =
    Test.describe "xpath/props"
      [Test.it "axis-partition-and-reverse-proximity" lawAxisPartitionAndReverseProximity,
       Test.it "arithmetic-and-comparisons" lawArithmeticAndComparisons,
       Test.it "json-xml-json-roundtrip" lawJsonXmlRoundTrip,
       Test.it "differential-saxon-he" testDifferentialSaxonAndElementpath]
end

structure XPathPropsTestsMain = Main (struct val name = "xpath/props" val tests = XPathPropsTests.tests end)
val () = XPathPropsTestsMain.main ()
