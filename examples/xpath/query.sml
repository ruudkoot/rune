(* CLI XPath 3.1 query runner over XML and JSON inputs with Serialization 3.1
   adaptive, json, or xml output.

   Usage:
     query                              -- run built-in XML + JSON demo
     query [--adaptive|--json|--xml] EXPR [FILE] *)
structure XPathQueryExample =
struct
  val sampleXml =
    "<ledger currency='USD'>\n" ^
    "  <entry id='e1' dept='eng'>1200.50</entry>\n" ^
    "  <entry id='e2' dept='ops'>450.25</entry>\n" ^
    "  <entry id='e3' dept='eng'>799.50</entry>\n" ^
    "</ledger>"

  val sampleJson =
    "{\"project\":\"rune\",\"scores\":[95,88,100],\"active\":true}"

  fun serializeOut (mode, seq) =
    let
      val base = XdmSerialize.withOmitXmlDecl true XdmSerialize.default
      val params =
        case mode of
          "json" => XdmSerialize.withMethod XdmSerialize.Json base
        | "xml" => XdmSerialize.withMethod XdmSerialize.Xml base
        | _ => XdmSerialize.withMethod XdmSerialize.Adaptive base
    in
      XdmSerialize.serializeString params seq
    end

  fun runExpr (mode, expr, nodeOpt) =
    let
      val ce = XPath.compile XPath.defaultStatic expr
      val dc =
        case nodeOpt of
          SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
        | NONE => XPath.defaultDynamic
      val res = XPath.evaluate dc ce
    in
      print (serializeOut (mode, res) ^ "\n")
    end

  fun runDemo () =
    let
      val doc = Xdm.fromDocument (Xml.parse sampleXml)
      val engSum = XPath.eval doc "sum(/ledger/entry[@dept eq 'eng']/xs:decimal(.))"
      val byDept =
        XPath.eval doc
          "map { 'eng': sum(/ledger/entry[@dept='eng']/xs:decimal(.)), 'ops': sum(/ledger/entry[@dept='ops']/xs:decimal(.)) }"
      val jsonExpr =
        "parse-json('" ^ sampleJson ^ "')?scores => array:flatten() => avg()"
      val jsonAvg = XPath.evaluate XPath.defaultDynamic (XPath.compile XPath.defaultStatic jsonExpr)
    in
      print ("eng-total: " ^ serializeOut ("adaptive", engSum) ^ "\n");
      print ("dept-json: " ^ serializeOut ("json", byDept) ^ "\n");
      print ("json-avg:  " ^ serializeOut ("adaptive", jsonAvg) ^ "\n")
    end

  fun main () =
    case CommandLine.arguments () of
      [] => runDemo ()
    | ["--json", expr] => runExpr ("json", expr, NONE)
    | ["--xml", expr] => runExpr ("xml", expr, NONE)
    | ["--adaptive", expr] => runExpr ("adaptive", expr, NONE)
    | ["--json", expr, path] => runExpr ("json", expr, SOME (Xdm.fromDocument (Xml.parseFile XmlConfig.default path)))
    | ["--xml", expr, path] => runExpr ("xml", expr, SOME (Xdm.fromDocument (Xml.parseFile XmlConfig.default path)))
    | ["--adaptive", expr, path] => runExpr ("adaptive", expr, SOME (Xdm.fromDocument (Xml.parseFile XmlConfig.default path)))
    | [expr] => runExpr ("adaptive", expr, NONE)
    | [expr, path] => runExpr ("adaptive", expr, SOME (Xdm.fromDocument (Xml.parseFile XmlConfig.default path)))
    | _ => print "usage: query [--adaptive|--json|--xml] EXPR [FILE]\n"
end

val () = XPathQueryExample.main ()
