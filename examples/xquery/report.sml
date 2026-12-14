(* XQuery 3.1 FLWOR group-by and tumbling-window analytics report emitting HTML5
   and JSON summaries, plus --xqueryx round-trip inspection and --update
   functional XML patching.

   Usage:
     report                -- run full demo (HTML5 + JSON + XQueryX + Update)
     report --xqueryx      -- print XQueryX 3.1 XML AST of the report query
     report --update       -- demonstrate functional XQuery Update 3.0 patching *)
structure XQueryReportExample =
struct
  val sampleData =
    "<sales>\n" ^
    "  <sale region='EMEA' amount='120'/>\n" ^
    "  <sale region='AMER' amount='250'/>\n" ^
    "  <sale region='EMEA' amount='180'/>\n" ^
    "  <sale region='APAC' amount='90'/>\n" ^
    "</sales>"

  val reportQuerySrc =
    "declare option output:method 'html';\n" ^
    "declare option output:html-version '5.0';\n" ^
    "<section><h1>Regional Sales</h1><ul>{\n" ^
    "  for $s in /sales/sale\n" ^
    "  let $r := string($s/@region)\n" ^
    "  group by $r\n" ^
    "  order by $r\n" ^
    "  return <li>{$r}: {sum($s/@amount/xs:integer(.))}</li>\n" ^
    "}</ul></section>"

  val jsonSummarySrc =
    "map:merge(\n" ^
    "  for $s in /sales/sale\n" ^
    "  let $r := string($s/@region)\n" ^
    "  group by $r\n" ^
    "  return map:entry($r, sum($s/@amount/xs:integer(.)))\n" ^
    ")"

  val windowQuerySrc =
    "for tumbling window $w in (10, 20, 30, 40)\n" ^
    "start at $s when $s mod 2 eq 1\n" ^
    "end at $e when $e - $s eq 1\n" ^
    "return sum($w)"

  val updateQuerySrc =
    ". transform with {\n" ^
    "  insert node <sale region='EMEA' amount='50'/> into /sales,\n" ^
    "  replace value of node /sales/sale[@region='APAC']/@amount with '110'\n" ^
    "}"

  fun ctx () =
    XPath.withContextItem (Xdm.Node (Xdm.fromDocument (Xml.parse sampleData))) XPath.defaultDynamic

  fun showXQueryX () =
    let
      val q = XQuery.compile XQuery.defaultConfig reportQuerySrc
      val xqx = XQuery.toXQueryX q
      val roundTripped = XQuery.compileXQueryX XQuery.defaultConfig xqx
      val r1 = #value (XQuery.evaluate (ctx ()) q)
      val r2 = #value (XQuery.evaluate (ctx ()) roundTripped)
      val ok = XPathEval.deepEqual String.compare (r1, r2)
    in
      print ("xqueryx-roundtrip-ok: " ^ Bool.toString ok ^ "\n");
      print (Xml.toString xqx ^ "\n")
    end

  fun showUpdate () =
    let
      val cfg = XQuery.withUpdate true XQuery.defaultConfig
      val q = XQuery.compile cfg updateQuerySrc
      val res = XQuery.evaluate (ctx ()) q
      val xmlOut = XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (#value res)
    in
      print ("updated-xml: " ^ xmlOut ^ "\n")
    end

  fun runDemo () =
    let
      val dc = ctx ()
      val qHtml = XQuery.compile XQuery.defaultConfig reportQuerySrc
      val htmlRes = XQuery.evaluate dc qHtml
      val htmlStr = XdmSerialize.serializeString (XQuery.serializationParams qHtml) (#value htmlRes)
      val qJson = XQuery.compile XQuery.defaultConfig jsonSummarySrc
      val jsonStr =
        XdmSerialize.serializeString
          (XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default)
          (#value (XQuery.evaluate dc qJson))
      val qWin = XQuery.compile XQuery.defaultConfig windowQuerySrc
      val winStr =
        XdmSerialize.serializeString
          (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default)
          (#value (XQuery.evaluate dc qWin))
    in
      print ("html5: " ^ htmlStr ^ "\n");
      print ("json:  " ^ jsonStr ^ "\n");
      print ("windows: " ^ winStr ^ "\n");
      showUpdate ()
    end

  fun main () =
    case CommandLine.arguments () of
      [] => runDemo ()
    | ["--xqueryx"] => showXQueryX ()
    | ["--update"] => showUpdate ()
    | _ => print "usage: report [--xqueryx|--update]\n"
end

val () = XQueryReportExample.main ()
