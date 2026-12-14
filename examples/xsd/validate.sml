(* XSD 1.1 validator printing span-located diagnostics and PSVI typed-value
   summaries, exercising <xs:alternative> and <xs:assert>.

   Usage:
     validate                  -- run built-in XSD 1.1 valid + invalid demo
     validate SCHEMA.xsd FILE  -- validate XML FILE against SCHEMA.xsd *)
structure XsdValidateExample =
struct
  val demoSchemaXml =
    "<xs:schema xmlns:xs='http://www.w3.org/2001/XMLSchema'>\n" ^
    "  <xs:complexType name='RangeType'>\n" ^
    "    <xs:sequence>\n" ^
    "      <xs:element name='min' type='xs:integer'/>\n" ^
    "      <xs:element name='max' type='xs:integer'/>\n" ^
    "    </xs:sequence>\n" ^
    "    <xs:attribute name='kind' type='xs:string' use='required'/>\n" ^
    "    <xs:assert test='min le max'/>\n" ^
    "  </xs:complexType>\n" ^
    "  <xs:complexType name='SingleType'>\n" ^
    "    <xs:sequence>\n" ^
    "      <xs:element name='value' type='xs:decimal'/>\n" ^
    "    </xs:sequence>\n" ^
    "    <xs:attribute name='kind' type='xs:string' use='required'/>\n" ^
    "  </xs:complexType>\n" ^
    "  <xs:element name='measurement'>\n" ^
    "    <xs:alternative test='@kind eq \"range\"' type='RangeType'/>\n" ^
    "    <xs:alternative type='SingleType'/>\n" ^
    "  </xs:element>\n" ^
    "</xs:schema>"

  val validInstance =
    "<measurement kind='range'><min>10</min><max>25</max></measurement>"

  val invalidInstance =
    "<measurement kind='range'><min>40</min><max>12</max></measurement>"

  fun reportResult (label, res : Xsd.validation_result) =
    if #valid res then
      let
        val rootElem =
          case Xdm.children (#psvi res) of
            e :: _ => e
          | [] => #psvi res
      in
        print (label ^ ": VALID (type=" ^ #localName (Xdm.typeName rootElem) ^ ")\n")
      end
    else
      (print (label ^ ": INVALID (" ^ Int.toString (List.length (#errors res)) ^ " error(s))\n");
       List.app
         (fn e =>
           let
             val loc =
               case #span e of
                 SOME sp => XmlPos.formatPos (#startPos sp) ^ " "
               | NONE => ""
           in
             print ("  " ^ loc ^ "[" ^ #code e ^ "] " ^ #path e ^ ": " ^ #message e ^ "\n")
           end)
         (#errors res))

  fun runDemo () =
    let
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse demoSchemaXml)
      val r1 = Xsd.validateStream schema (XmlStream.fromString XmlConfig.default validInstance)
      val r2 = Xsd.validateStream schema (XmlStream.fromString XmlConfig.default invalidInstance)
    in
      reportResult ("valid-range", r1);
      reportResult ("invalid-range", r2)
    end

  fun main () =
    case CommandLine.arguments () of
      [] => runDemo ()
    | [schemaPath, xmlPath] =>
        let
          val schemaDoc = Xml.parseFile XmlConfig.default schemaPath
          val schema = Xsd.compileDocument Xsd.defaultConfig schemaDoc
          val ins = BinIO.openIn xmlPath
          val res =
            Xsd.validateStream schema (XmlStream.fromBinStream XmlConfig.default ins)
            handle ex => (BinIO.closeIn ins; raise ex)
          val () = BinIO.closeIn ins
        in
          reportResult (xmlPath, res);
          if #valid res then () else OS.Process.exit OS.Process.failure
        end
    | _ => print "usage: validate [SCHEMA.xsd FILE.xml]\n"
end

val () = XsdValidateExample.main ()
