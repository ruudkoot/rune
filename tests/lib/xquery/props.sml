(* libraries: test/unit test/property random xml xdm xpath xsd uri json *)
(* QuickCheck property laws (XQuery <-> XQueryX round-trip law and XUF 3.0
   PUL snapshot immutability & commutativity law) plus live differential
   oracle checks against Saxon-HE and BaseX for XQuery 3.1, Update 3.0, and
   Full Text 3.0 (docs/plans/lib/xml-part2.md, M8-M9). *)
structure XQueryPropsTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261210, tests = testsN, maxSize = 16,
        maxDiscards = 100, maxShrinks = 30, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Law 1: XQuery <-> XQueryX <-> Surface round-trip law over generated queries *)
  fun lawXQueryXRoundTrip () =
    let
      fun genArith (depth : int) : string Gen.gen =
        if depth <= 0 then
          Gen.oneOf [
            Gen.map (fn n => Int.toString n) (Gen.intRange (1, 50)),
            Gen.return "10"
          ]
        else
          Gen.oneOf [
            genArith 0,
            Gen.bind (genArith (depth - 1)) (fn a =>
            Gen.bind (genArith (depth - 1)) (fn b =>
            Gen.map (fn oper => "(" ^ a ^ " " ^ oper ^ " " ^ b ^ ")")
              (Gen.elements (Vector.fromList ["+", "-", "*"])))),
            Gen.bind (Gen.intRange (1, 5)) (fn hi =>
            Gen.map (fn mult => "(sum(for $i in 1 to " ^ Int.toString hi ^ " return $i * " ^ Int.toString mult ^ "))")
              (Gen.intRange (1, 5))),
            Gen.bind (genArith (depth - 1)) (fn v =>
              Gen.return ("(let $x := " ^ v ^ " return if ($x > 10) then $x - 5 else $x + 5)")),
            Gen.bind (Gen.intRange (1, 9)) (fn n =>
              Gen.return ("(map { 'k' : [" ^ Int.toString n ^ ", " ^ Int.toString (n + 1) ^ "] }?k?2)"))
          ]

      val arbQuery : string Arb.arb = {
        gen = genArith 2,
        show = fn s => s,
        co = Co.string,
        eq = NONE
      }

      fun evalNorm src =
        let val q = XQuery.compile XQuery.defaultConfig src
        in XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
             (#value (XQuery.evaluate XPath.defaultDynamic q)) end
    in
      runProp ("xquery-xqueryx-surface-roundtrip", 100,
        Prop.forAll arbQuery (fn src =>
          let
            val q1 = XQuery.compile XQuery.defaultConfig src
            val xqxXml = Xml.toString (XQuery.toXQueryX q1)
            val q2 = XQuery.compileXQueryX XQuery.defaultConfig (Xml.parse xqxXml)
            val surf = XQuery.toXQuerySurface q2
            val q3 = XQuery.compile XQuery.defaultConfig surf
            val r1 = evalNorm src
            val r2 = XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
                       (#value (XQuery.evaluate XPath.defaultDynamic q2))
            val r3 = XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
                       (#value (XQuery.evaluate XPath.defaultDynamic q3))
          in
            Prop.holds (r1 = r2 andalso r1 = r3)
          end))
    end

  (* Law 2: XUF 3.0 PUL snapshot immutability & commutativity law *)
  fun lawPulImmutabilityAndCommutativity () =
    let
      val genSpec : (int * int * string) Gen.gen =
        Gen.bind (Gen.intRange (1, 100)) (fn v1 =>
        Gen.bind (Gen.intRange (1, 100)) (fn v2 =>
        Gen.map (fn tag => (v1, v2, tag)) (Gen.elements (Vector.fromList ["x", "y", "z", "item"]))))

      val arbSpec : (int * int * string) Arb.arb = {
        gen = genSpec,
        show = fn (a, b, t) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ t ^ ")",
        co = fn (a, b, t) => Co.string (Int.toString a ^ ":" ^ Int.toString b ^ ":" ^ t),
        eq = NONE
      }
      val updCfg = XQuery.withUpdate true XQuery.defaultConfig
    in
      runProp ("pul-immutability-and-commutativity", 80,
        Prop.forAll arbSpec (fn (v1, v2, newTag) =>
          let
            val doc = Xdm.fromDocument (Xml.parse
              ("<root><a>" ^ Int.toString v1 ^ "</a><b>" ^ Int.toString v2 ^ "</b><c/></root>"))
            val origXml = Xml.toString (Xdm.toXmlDocument doc)
            val dc = XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic
            val u1 = "replace value of node /root/a with '" ^ Int.toString (v1 + 10) ^ "'"
            val u2 = "rename node /root/b as '" ^ newTag ^ "'"
            val u3 = "delete node /root/c"
            val p1 = Option.valOf (#updates (XQuery.evaluate dc (XQuery.compile updCfg ("(" ^ u1 ^ ", " ^ u2 ^ ", " ^ u3 ^ ")"))))
            val p2 = Option.valOf (#updates (XQuery.evaluate dc (XQuery.compile updCfg ("(" ^ u3 ^ ", " ^ u1 ^ ", " ^ u2 ^ ")"))))
            val out1 = XQuery.applyUpdates NONE p1 doc
            val out2 = XQuery.applyUpdates NONE p2 doc
            val afterOrig = Xml.toString (Xdm.toXmlDocument doc)
          in
            Prop.holds (
              afterOrig = origXml andalso
              not (Xdm.sameNode (doc, out1)) andalso
              Xml.canonical Xml.JamesClarkXmlTest (Xdm.toXmlDocument out1) =
              Xml.canonical Xml.JamesClarkXmlTest (Xdm.toXmlDocument out2))
          end))
    end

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

  (* Live differential oracle against Saxon-HE (XQuery 3.1) and BaseX (XQuery 3.1 + Update 3.0 + Full Text 3.0) *)
  fun testDifferentialSaxonAndBaseX () =
    let
      val xmlDocStr =
        "<store>" ^
        "<item dept=\"books\" price=\"12\">Alpha XML Guide</item>" ^
        "<item dept=\"music\" price=\"25\">Beta Jazz Classics</item>" ^
        "<item dept=\"books\" price=\"18\">Gamma XQuery Reference</item>" ^
        "<item dept=\"games\" price=\"40\">Delta Strategy Board</item>" ^
        "</store>"
      val doc = Xdm.fromDocument (Xml.parse xmlDocStr)
      val dc = XPath.withContextItem (Xdm.Node doc) XPath.defaultDynamic

      val xq31Cases : (string * string) list = [
        ("flwor-group-by",
         "string-join(for $i in /store/item let $p := xs:integer($i/@price) group by $d := string($i/@dept) order by $d return $d || '=' || sum($p), ',')"),
        ("tumbling-window",
         "string-join(for tumbling window $w in 1 to 7 start at $s when $s mod 3 eq 1 end at $e when $e - $s eq 2 return string(sum($w)), ',')"),
        ("sliding-window",
         "string-join(for sliding window $w in 1 to 4 start at $s when true() only end at $e when $e - $s eq 1 return string(sum($w)), ',')"),
        ("count-allowing-empty",
         "string-join(for $k in (1, 2) for $v allowing empty at $p in (if ($k eq 1) then () else 9) count $c return $c || ':' || $p || ':' || string($v), ';')"),
        ("switch-typeswitch",
         "typeswitch (42) case $n as xs:integer return switch ($n) case 42 return 'forty-two' default return 'other' default return 'none'"),
        ("try-catch",
         "try { 1 idiv 0 } catch err:FOAR0001 { local-name-from-QName($err:code) }"),
        ("direct-computed-ctor",
         "serialize(<out n=\"{count(/store/item)}\">{ for $i in /store/item where xs:integer($i/@price) >= 20 order by string($i/@dept) return element p { attribute d { $i/@dept }, string($i/@price) } }</out>, map{'omit-xml-declaration':true()})"),
        ("string-ctor",
         "let $x := 'ok' return ``[res=`{$x}`]``"),
        ("map-array-arrow",
         "let $m := map { 'v' : [2, 4, 6] } return string(sum($m?v?*) => concat('!'))")
      ]

      val baseXUpdFtCases : (string * string) list = [
        ("upd-copy-modify",
         "serialize(copy $c := /store modify (delete node $c/item[@dept='games'], insert node <item dept=\"tech\" price=\"50\">New</item> as last into $c, replace value of node $c/item[1]/@price with '15', rename node $c/item[2] as 'album') return $c, map{'omit-xml-declaration':true()})"),
        ("upd-transform-with",
         "serialize(<r><a id=\"1\"/><b/></r> transform with { delete node a/@id, insert node <c/> before b, replace value of node b with 'hi' }, map{'omit-xml-declaration':true()})"),
        ("ft-basic-and-not",
         "string(('The quick brown fox' contains text 'quick' ftand 'fox' ordered window 3 words) and ('alpha beta' contains text 'alpha' ftand ftnot 'gamma'))"),
        ("ft-distance-words",
         "('one two three four' contains text 'one' ftand 'four' distance exactly 2 words) || ',' || ('one two three four' contains text 'one' ftand 'four' distance from 0 to 1 words)"),
        ("ft-same-diff-sent",
         "string(('Hello world. Goodbye moon.' contains text 'hello' ftand 'world' same sentence) and ('Hello world. Goodbye moon.' contains text 'hello' ftand 'moon' different sentence))"),
        ("ft-wildcards",
         "string(('running fast' contains text 'run.+' using wildcards) and ('color' contains text 'colou.?r' using wildcards))"),
        ("ft-diacritics-case",
         "string(('Caf\195\169' contains text 'cafe') and not('Cafe' contains text 'cafe' using case sensitive))"),
        ("ft-any-all-start-end",
         "string(('red green blue' contains text { ('blue', 'red') } all) and ('hello world' contains text 'hello' at start) and ('hello world' contains text 'world' at end))")
      ]

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val hasBaseX = OS.FileSys.access ("/usr/bin/basex", [OS.FileSys.A_EXEC])

      fun evalRune (cfg, src) =
        XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
          (#value (XQuery.evaluate dc (XQuery.compile cfg src)))

      fun runSaxon () =
        if not (hasJava andalso hasSaxon) then
          check ("Saxon-HE absent (skipped)", true)
        else
          let
            val dir = "/tmp/rune-xquery-saxon"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            val xmlPath = dir ^ "/doc.xml"
            val qPath = dir ^ "/batch.xq"
            val outPath = dir ^ "/saxon.out"
            val () = writeText (xmlPath, xmlDocStr)
            val parts = List.map (fn (nm, e) => "'" ^ nm ^ "=' || string((" ^ e ^ "))") xq31Cases
            val batch = "string-join((" ^ String.concatWith ", " parts ^ "), '&#10;')"
            val () = writeText (qPath, batch)
            val st = OS.Process.system
              ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Query -s:" ^ xmlPath ^
               " -q:" ^ qPath ^ " '!method=text' > " ^ outPath ^ " 2>/dev/null")
            val saxonLines =
              if OS.Process.isSuccess st then
                String.fields (fn c => c = #"\n") (trimTrailNl (readText outPath))
              else []
            val runeLines = List.map (fn (nm, e) => nm ^ "=" ^ evalRune (XQuery.defaultConfig, e)) xq31Cases
            val _ = OS.Process.system ("rm -rf " ^ dir)
            val ok =
              OS.Process.isSuccess st andalso
              List.length saxonLines = List.length runeLines andalso
              ListPair.all (fn (a, b) => a = b) (saxonLines, runeLines)
            val () =
              if not ok then
                ListPair.app (fn (s, r) =>
                  if s <> r then print ("SAXON DIFF saxon=[" ^ s ^ "] rune=[" ^ r ^ "]\n") else ())
                  (saxonLines, runeLines)
              else ()
          in
            check ("100% agreement with Saxon-HE across 9 XQuery 3.1 differential cases", ok)
          end

      fun runBaseX () =
        if not hasBaseX then
          check ("BaseX absent (skipped)", true)
        else
          let
            val dir = "/tmp/rune-xquery-basex"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            val xmlPath = dir ^ "/doc.xml"
            val qPath = dir ^ "/batch.xq"
            val outPath = dir ^ "/basex.out"
            val () = writeText (xmlPath, xmlDocStr)
            val allCases = xq31Cases @ baseXUpdFtCases
            val parts = List.map (fn (nm, e) => "'" ^ nm ^ "=' || string((" ^ e ^ "))") allCases
            val batch = "string-join((" ^ String.concatWith ", " parts ^ "), '&#10;')"
            val () = writeText (qPath, batch)
            val st = OS.Process.system
              ("HOME=" ^ dir ^ " /usr/bin/basex -i " ^ xmlPath ^ " " ^ qPath ^ " > " ^ outPath ^ " 2>/dev/null")
            val bxLines =
              if OS.Process.isSuccess st then
                String.fields (fn c => c = #"\n") (trimTrailNl (readText outPath))
              else []
            val fullCfg = XQuery.withFullText true (XQuery.withUpdate true XQuery.defaultConfig)
            val runeLines = List.map (fn (nm, e) => nm ^ "=" ^ evalRune (fullCfg, e)) allCases
            val _ = OS.Process.system ("rm -rf " ^ dir)
            val ok =
              OS.Process.isSuccess st andalso
              List.length bxLines = List.length runeLines andalso
              ListPair.all (fn (a, b) => a = b) (bxLines, runeLines)
            val () =
              if not ok then
                (print ("BASEX status=" ^ (if OS.Process.isSuccess st then "ok" else "fail") ^
                        " bxLen=" ^ Int.toString (List.length bxLines) ^
                        " runeLen=" ^ Int.toString (List.length runeLines) ^ "\n");
                 ListPair.app (fn (s, r) =>
                   if s <> r then print ("BASEX DIFF basex=[" ^ s ^ "] rune=[" ^ r ^ "]\n") else ())
                   (bxLines, runeLines))
              else ()
          in
            check ("100% agreement with BaseX across 17 XQuery 3.1 + Update 3.0 + Full Text 3.0 cases", ok)
          end
    in
      runSaxon ();
      runBaseX ()
    end

  val tests =
    Test.describe "xquery/props"
      [Test.it "xquery-xqueryx-roundtrip-law" lawXQueryXRoundTrip,
       Test.it "pul-immutability-and-commutativity-law" lawPulImmutabilityAndCommutativity,
       Test.it "differential-saxon-and-basex" testDifferentialSaxonAndBaseX]
end

structure XQueryPropsTestsMain = Main (struct val name = "xquery/props" val tests = XQueryPropsTests.tests end)
val () = XQueryPropsTestsMain.main ()
