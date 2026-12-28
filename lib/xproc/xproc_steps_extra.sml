(* XProc 3.0 Standard Step Library: cross-library integration steps
   (p:xinclude, p:xslt, p:xquery, p:validate-with-xml-schema,
   p:validate-with-dtd), JSON steps, p:cast-content-type, text steps,
   crypto/encoding steps (p:hash, p:encode, p:decode), pluggable
   p:xsl-formatter hook (D7), and sandboxed I/O steps (D14)
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcStepsExtra =
struct
  open XProcAst
  open XProcUtil

  type step_ctx = XProcStepsXml.step_ctx

  fun mkContexts (ctx : step_ctx, docOpt : port_doc option, pos : int, sz : int) =
    XProcStepsXml.mkContexts (ctx, docOpt, pos, sz)

  (* ---- p:xinclude (with custom xpath() XPointer scheme handler) ---- *)

  fun stepXInclude (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:xinclude", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:xinclude", doc)
      val fixBase = optBool (#options ctx, "fixup-xml-base", false)
      val fixLang = optBool (#options ctx, "fixup-xml-lang", false)

      val xpathHandler : XInclude.scheme_handler = {
        scheme = "xpath",
        select = fn (targetDoc, nsBindings, exprStr) =>
          let
            val sc0 = XPath.defaultStatic
            val sc = List.foldl (fn ((p, u), acc) => XPath.withNamespace (p, u) acc) sc0 nsBindings
            val targetNode = Xdm.fromDocument targetDoc
            val dc = XPath.withContextItem (Xdm.Node targetNode) XPath.defaultDynamic
            val seq = evalXPath (sc, dc, exprStr)
          in
            List.concat (List.map (fn it =>
              case it of
                Xdm.Node n =>
                  if Xdm.nodeKind n = Xdm.DocumentNode then
                    List.mapPartial Xdm.toXmlNode (Xdm.children n)
                  else
                    (case Xdm.toXmlNode n of SOME xn => [xn] | NONE => [])
              | _ => []
            ) (Xdm.toList seq))
          end
      }

      val xiCfg0 =
        XInclude.withSchemeHandlers [xpathHandler]
          (XInclude.withBaseFixup fixBase
            (XInclude.withLangFixup fixLang XInclude.default))

      val xiCfg =
        case #resolver (#config ctx) of
          NONE => xiCfg0
        | SOME r =>
            XInclude.withResolver (fn req =>
              case #loadDoc r (#uri req) of
                SOME nd =>
                  (let
                     val xdoc = Xdm.toXmlDocument (ensureDocNode nd)
                     val bytes = stringToBytes (Xml.toString xdoc)
                   in
                     SOME (XInclude.XmlBytes {
                       bytes = bytes,
                       encoding = SOME Encoding.Utf8,
                       baseUri = SOME (#uri req)
                     })
                   end handle Domain => NONE)
              | NONE =>
                  (case #loadText r (#uri req, NONE) of
                     SOME txt =>
                       SOME (XInclude.TextBytes {
                         bytes = stringToBytes txt,
                         encoding = SOME Encoding.Utf8
                       })
                   | NONE => NONE)
            ) xiCfg0

      val inXmlDoc =
        safeToXmlDocument ("XC0029", "p:xinclude input document has no document element", rootN)
      val outXmlDoc =
        XInclude.process xiCfg inXmlDoc
        handle XInclude.XIncludeError {code, message, ...} =>
          fail ("XC0029", "XInclude error [" ^ code ^ "]: " ^ message)
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, Xdm.fromDocument outXmlDoc)])]
    end

  (* ---- p:xslt ---- *)

  fun inferContentTypeFromFormat (fmt : XdmSerialize.params, seq : Xdm.seq) : string =
    let
      val probeEl = Xdm.makeElement {
        name = plainQName "br",
        attributes = [],
        namespaces = [],
        children = [],
        baseUri = NONE
      }
      val probeSeq = Xdm.singleton (Xdm.Node probeEl)
      val probed = XdmSerialize.serializeString fmt probeSeq handle _ => "<br/>"
    in
      if probed = "" then "text/plain"
      else if String.isPrefix "\"" probed then "application/json"
      else if String.isSubstring "<br>" probed andalso not (String.isSubstring "<br/>" probed) then "text/html"
      else
        case Xdm.toList seq of
          [Xdm.Map _] => "application/json"
        | [Xdm.Array _] => "application/json"
        | _ => "application/xml"
    end

  fun xsltSeqToPortDoc (fmt : XdmSerialize.params, seq : Xdm.seq, baseUriOpt : string option) : port_doc =
    let
      val ct = inferContentTypeFromFormat (fmt, seq)
      val props = mkDefaultProps (ct, baseUriOpt)
      val items = Xdm.toList seq
    in
      if ct = "text/plain" then
        textDocWith (ct, props, XdmSerialize.serializeString fmt seq)
      else if ct = "application/json" then
        (case items of
           [Xdm.Map m] => jsonDocWith (ct, props, Xdm.Map m)
         | [Xdm.Array a] => jsonDocWith (ct, props, Xdm.Array a)
         | [Xdm.Atomic a] => jsonDocWith (ct, props, Xdm.Atomic a)
         | [] => jsonDocWith (ct, props, jsonNullItem)
         | _ => parseJsonToDoc (ct, props, XdmSerialize.serializeString fmt seq))
      else
        (case items of
           [Xdm.Node n] =>
             if Xdm.nodeKind n = Xdm.DocumentNode then
               let val hasElem = List.exists (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children n)
               in
                 if hasElem then xmlDocWith (ct, props, n)
                 else xmlDocWith (ct, props, n)
               end
             else xmlDocWith (ct, props, ensureDocNode n)
         | _ =>
             let
               val allNodes =
                 not (null items) andalso
                 List.all (fn Xdm.Node n =>
                   Xdm.nodeKind n <> Xdm.AttributeNode andalso Xdm.nodeKind n <> Xdm.NamespaceNode | _ => false) items
             in
               if allNodes then
                 let
                   val chs = List.concat (List.map (fn Xdm.Node n =>
                     if Xdm.nodeKind n = Xdm.DocumentNode then Xdm.children n else [n] | _ => []) items)
                   val bu = Option.mapPartial (fn s => SOME (Uri.parse (Uri.Rfc3987, s)) handle _ => NONE) baseUriOpt
                 in
                   xmlDocWith (ct, props, Xdm.makeDocument {baseUri = bu, children = chs})
                 end
               else
                 textDocWith ("text/plain", mkDefaultProps ("text/plain", baseUriOpt),
                              XdmSerialize.serializeString fmt seq)
             end)
    end

  fun stepXslt (ctx : step_ctx) =
    let
      val srcs = getPortDocs (#inputs ctx, "source")
      val xslDoc = reqSingleDoc ("p:xslt", #inputs ctx, "stylesheet")
      val xslNode = requireXmlNode ("p:xslt", xslDoc)
      val xslXml =
        safeToXmlDocument ("XC0093", "p:xslt stylesheet has no document element", xslNode)

      val ccfg0 = Xslt.defaultCompile
      val ccfg =
        case #importResolver (#config ctx) of
          SOME f => Xslt.withImportResolver f ccfg0
        | NONE =>
            (case #resolver (#config ctx) of
               SOME r =>
                 Xslt.withImportResolver (fn u =>
                   case #loadDoc r u of
                     SOME nd => (SOME (Xdm.toXmlDocument (ensureDocNode nd)) handle Domain => NONE)
                   | NONE => NONE
                 ) ccfg0
             | NONE => ccfg0)

      val ss =
        Xslt.compileStylesheet ccfg xslXml
        handle Xslt.XsltError {code, message, span} =>
          raise XProcError {code = code, message = "p:xslt compile error: " ^ message, span = span}

      val rcfg0 = Xslt.defaultRun
      val rcfg1 =
        case #resolver (#config ctx) of
          SOME r => Xslt.withResolver r rcfg0
        | NONE => rcfg0
      val rcfg2 =
        case optQName (#nsCtx ctx, #options ctx, "initial-mode") of
          SOME m => Xslt.withInitialMode m rcfg1
        | NONE => rcfg1
      val rcfg3 =
        case optQName (#nsCtx ctx, #options ctx, "template-name") of
          SOME t => Xslt.withInitialTemplate t rcfg2
        | NONE => rcfg2
      val rcfg =
        case optMap (#options ctx, "parameters") of
          NONE => rcfg3
        | SOME m =>
            List.foldl (fn ((kA, vSeq), rc) =>
              let
                val qn =
                  case #value kA of
                    XdmAtomic.AQName q => q
                  | _ => parseQNameNoDefault (#nsCtx ctx, XdmAtomic.canonicalString kA)
              in
                Xslt.withParam (qn, vSeq) rc
              end
            ) rcfg3 (Xdm.mapEntries m)

      val srcOpt : Xdm.node option =
        case srcs of
          [] => NONE
        | d :: _ =>
            (case #payload d of
               XmlPayload n => SOME (ensureDocNode n)
             | TextPayload s => SOME (Xdm.makeDocument {baseUri = NONE, children = if s = "" then [] else [Xdm.makeText s]})
             | _ => NONE)

      val outRes =
        Xslt.transform rcfg ss srcOpt
        handle Xslt.XsltError {code, message, span} =>
          raise XProcError {code = code, message = "p:xslt runtime error: " ^ message, span = span}

      val outBaseOpt = optString (#options ctx, "output-base-uri")
      val principalDocs =
        if Xdm.isEmpty (#principal outRes) then []
        else [xsltSeqToPortDoc (#principalFormat outRes, #principal outRes, outBaseOpt)]

      val secondaryDocs =
        List.map (fn (u, sSeq, sFmt) =>
          xsltSeqToPortDoc (sFmt, sSeq, SOME (Uri.toString u))
        ) (#secondary outRes)
    in
      [("result", principalDocs), ("secondary", secondaryDocs)]
    end

  (* ---- p:xquery ---- *)

  fun stepXQuery (ctx : step_ctx) =
    let
      val srcs = getPortDocs (#inputs ctx, "source")
      val qDoc = reqSingleDoc ("p:xquery", #inputs ctx, "query")
      val qcfg0 = XQuery.defaultConfig
      val qcfg =
        List.foldl (fn ((p, u), acc) =>
          if p = "" then acc else XQuery.withNamespace (p, u) acc
        ) qcfg0 (#nsCtx ctx)

      val compiled =
        (case #payload qDoc of
           TextPayload s => XQuery.compile qcfg s
         | XmlPayload n =>
             let
               val xdocOpt = (SOME (Xdm.toXmlDocument (ensureDocNode n)) handle Domain => NONE)
             in
               case xdocOpt of
                 SOME xdoc =>
                   if #uri (#name (#root xdoc)) = SOME xqxNs then
                     XQuery.compileXQueryX qcfg xdoc
                   else
                     XQuery.compile qcfg (Xdm.stringValue n)
               | NONE => XQuery.compile qcfg (Xdm.stringValue n)
             end
         | _ => fail ("XC0030", "p:xquery query port must be text or XML"))
        handle XQuery.XQueryError {code, message, span} =>
          raise XProcError {code = code, message = "p:xquery compile error: " ^ message, span = span}

      val colSeq = Xdm.fromList (List.map docToXdmItem srcs)
      val baseRes =
        case #resolver (#config ctx) of
          SOME r => {
            loadDoc = #loadDoc r,
            loadText = #loadText r,
            loadCollection = fn uOpt =>
              case uOpt of
                NONE => SOME colSeq
              | SOME _ => #loadCollection r uOpt
          }
        | NONE => {
            loadDoc = fn _ => NONE,
            loadText = fn _ => NONE,
            loadCollection = fn uOpt =>
              case uOpt of NONE => SOME colSeq | SOME _ => NONE
          }

      val dc0 = XPath.withResolver baseRes XPath.defaultDynamic
      val dc1 =
        case srcs of
          d :: _ => XPath.withContextItem (docToXdmItem d) dc0
        | [] => dc0
      val dc =
        case optMap (#options ctx, "parameters") of
          NONE => dc1
        | SOME m =>
            List.foldl (fn ((kA, vSeq), dAcc) =>
              let
                val qn =
                  case #value kA of
                    XdmAtomic.AQName q => q
                  | _ => parseQNameNoDefault (#nsCtx ctx, XdmAtomic.canonicalString kA)
              in
                XPath.withVariable (qn, vSeq) dAcc
              end
            ) dc1 (Xdm.mapEntries m)

      val res =
        XQuery.evaluate dc compiled
        handle XQuery.XQueryError {code, message, span} =>
          raise XProcError {code = code, message = "p:xquery eval error: " ^ message, span = span}

      val outDocs =
        List.map (fn it =>
          case it of
            Xdm.Node n =>
              if Xdm.nodeKind n = Xdm.TextNode then textDoc (Xdm.stringValue n)
              else xmlDoc (ensureDocNode n)
          | Xdm.Map _ => jsonDoc it
          | Xdm.Array _ => jsonDoc it
          | Xdm.Atomic a => textDoc (XdmAtomic.canonicalString a)
          | Xdm.Func _ => fail ("XD0016", "p:xquery cannot return a function item as a document")
        ) (Xdm.toList (#value res))
    in
      [("result", outDocs)]
    end

  (* ---- p:validate-with-xml-schema ---- *)

  fun makeXvrlReport (valid : bool, errors : {code : string, message : string, path : string} list) : port_doc =
    let
      fun xvrlQ loc = {uri = SOME xvrlNs, localName = loc, prefix = SOME "xvrl"}
      val metaValid = Xdm.makeElement {
        name = xvrlQ "valid",
        attributes = [],
        namespaces = [(SOME "xvrl", xvrlNs)],
        children = [Xdm.makeText (if valid then "true" else "false")],
        baseUri = NONE
      }
      val metaEl = Xdm.makeElement {
        name = xvrlQ "metadata",
        attributes = [],
        namespaces = [(SOME "xvrl", xvrlNs)],
        children = [metaValid],
        baseUri = NONE
      }
      val detections =
        List.map (fn e =>
          let
            val msgEl = Xdm.makeElement {
              name = xvrlQ "message",
              attributes = [],
              namespaces = [(SOME "xvrl", xvrlNs)],
              children = [Xdm.makeText (#message e)],
              baseUri = NONE
            }
            val attrs =
              [Xdm.makeAttribute {name = plainQName "severity", value = "error"},
               Xdm.makeAttribute {name = plainQName "code", value = #code e}] @
              (if #path e <> "" then [Xdm.makeAttribute {name = plainQName "path", value = #path e}] else [])
          in
            Xdm.makeElement {
              name = xvrlQ "detection",
              attributes = attrs,
              namespaces = [(SOME "xvrl", xvrlNs)],
              children = [msgEl],
              baseUri = NONE
            }
          end
        ) errors
      val repEl = Xdm.makeElement {
        name = xvrlQ "report",
        attributes = [],
        namespaces = [(SOME "xvrl", xvrlNs)],
        children = metaEl :: detections,
        baseUri = NONE
      }
    in
      xmlDoc (Xdm.makeDocument {baseUri = NONE, children = [repEl]})
    end

  fun stepValidateXmlSchema (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:validate-with-xml-schema", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:validate-with-xml-schema", doc)
      val schemaDocs = getPortDocs (#inputs ctx, "schema")
      val assertValid = optBool (#options ctx, "assert-valid", true)
      val modeStr = Option.getOpt (optString (#options ctx, "mode"), "strict")
      val verStr = Option.getOpt (optString (#options ctx, "version"), "1.1")
      val valMode =
        case toLowerAscii (trim modeStr) of
          "strict" => Xsd.Strict
        | "lax" => Xsd.Lax
        | other => fail ("XC0152", "Invalid validation mode '" ^ other ^ "'")

      val xsdCfg0 = Xsd.withXsdVersion1_0 (trim verStr = "1.0") Xsd.defaultConfig
      val xsdCfg =
        case #importResolver (#config ctx) of
          SOME f => Xsd.withSchemaResolver f xsdCfg0
        | NONE =>
            (case #resolver (#config ctx) of
               SOME r =>
                 Xsd.withSchemaResolver (fn u =>
                   case #loadDoc r u of
                     SOME nd => (SOME (Xdm.toXmlDocument (ensureDocNode nd)) handle Domain => NONE)
                   | NONE => NONE
                 ) xsdCfg0
             | NONE => xsdCfg0)

      val xmlSchemas =
        List.map (fn sd =>
          let val sn = requireXmlNode ("p:validate-with-xml-schema", sd)
          in
            safeToXmlDocument ("XC0152", "Schema document has no document element", sn)
          end
        ) schemaDocs

      val () =
        if null xmlSchemas then
          fail ("XC0152", "p:validate-with-xml-schema requires at least one schema document")
        else ()

      val schema =
        Xsd.compileDocuments xsdCfg xmlSchemas
        handle Xsd.SchemaError {code, message, span} =>
          raise XProcError {code = errQName "XC0152", message = "Schema compile error [" ^ code ^ "]: " ^ message, span = span}

      val vr = Xsd.validateNodeWithMode (schema, valMode, rootN)
      val errs = List.map (fn e => {code = #code e, message = #message e, path = #path e}) (#errors vr)
      val reportDoc = makeXvrlReport (#valid vr, errs)
    in
      if (not (#valid vr)) andalso assertValid then
        let
          val firstMsg =
            case #errors vr of
              e :: _ => "[" ^ #code e ^ "] " ^ #message e
            | [] => "XML Schema validation failed"
        in
          fail ("XC0155", "p:validate-with-xml-schema validation failed: " ^ firstMsg)
        end
      else
        [("result", [xmlDocWith (#contentType doc, #properties doc, #psvi vr)]),
         ("report", [reportDoc])]
    end

  (* ---- p:validate-with-dtd ---- *)

  fun stepValidateDtd (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:validate-with-dtd", #inputs ctx, "source")
      val assertValid = optBool (#options ctx, "assert-valid", true)

      val xmlCfg0 = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default
      val xmlCfg =
        case #resolver (#config ctx) of
          NONE => xmlCfg0
        | SOME r =>
            XmlConfig.withResolver (XmlConfig.Custom (fn {systemId, baseUri, ...} =>
              (let val u = resolveUriStr (baseUri, systemId)
               in
                 case #loadText r (u, NONE) of
                   SOME txt =>
                     SOME (XmlConfig.Bytes {
                       bytes = stringToBytes txt,
                       encoding = SOME Encoding.Utf8,
                       systemId = SOME (Uri.toString u)
                     })
                 | NONE => NONE
               end handle XProcError _ => NONE)
            )) xmlCfg0

      val xmlSrc =
        case #payload doc of
          TextPayload s => s
        | XmlPayload n =>
            let
              val xdoc = safeToXmlDocument ("XC0030", "p:validate-with-dtd XML document has no document element", n)
            in
              Xml.toString xdoc
            end
        | _ => fail ("XC0030", "p:validate-with-dtd requires XML or text source")

      val buOpt = getPropString (#properties doc, "base-uri")
      val xmlCfg1 = XmlConfig.withBaseUri buOpt xmlCfg

      val outcome =
        (let val parsed = Xml.parseWith xmlCfg1 xmlSrc
         in (true, SOME (Xdm.fromDocument parsed), []) end)
        handle XmlPos.XmlError e =>
          (false, NONE, [{code = #code e, message = XmlPos.formatError e, path = ""}])
    in
      case outcome of
        (true, SOME validNode, _) =>
          [("result", [xmlDocWith ("application/xml", #properties doc, validNode)]),
           ("report", [makeXvrlReport (true, [])])]
      | (false, _, errs) =>
          if assertValid then
            let val msg = case errs of e :: _ => #message e | [] => "DTD validation failed"
            in fail ("XC0155", "p:validate-with-dtd validation failed: " ^ msg) end
          else
            [("result", [doc]), ("report", [makeXvrlReport (false, errs)])]
      | _ => fail ("XC0155", "p:validate-with-dtd validation failed")
    end

  (* ---- p:validate-with-relax-ng ---- *)

  fun stepValidateRelaxNg (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:validate-with-relax-ng", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:validate-with-relax-ng", doc)
      val schemaDoc = reqSingleDoc ("p:validate-with-relax-ng", #inputs ctx, "schema")
      val assertValid = optBool (#options ctx, "assert-valid", true)
      val dtdAttrVals = optBool (#options ctx, "dtd-attribute-values", false)
      val dtdIdIdref = optBool (#options ctx, "dtd-id-idref-warnings", false)

      val rngCfg0 =
        RngConfig.withCheckIdIdref dtdIdIdref
          (RngConfig.withApplyDefaultValues dtdAttrVals RngConfig.default)
      val rngCfg1 =
        case getPropString (#properties schemaDoc, "base-uri") of
          SOME bu => RngConfig.withBaseUri (SOME bu) rngCfg0
        | NONE => rngCfg0
      val rngCfg =
        case #importResolver (#config ctx) of
          SOME f =>
            RngConfig.withSchemaResolver (fn uStr =>
              (let val u = Uri.parse (Uri.Rfc3987, uStr)
               in Option.map RngConfig.ResolvedXml (f u) end)
              handle Uri.InvalidUri _ => NONE) rngCfg1
        | NONE =>
            (case #resolver (#config ctx) of
               SOME r =>
                 RngConfig.withSchemaResolver (fn uStr =>
                   (let val u = Uri.parse (Uri.Rfc3987, uStr)
                    in
                      case #loadDoc r u of
                        SOME nd => (SOME (RngConfig.ResolvedXml (Xdm.toXmlDocument (ensureDocNode nd))) handle Domain => NONE)
                      | NONE =>
                          (case #loadText r (u, NONE) of
                             SOME txt => SOME (RngConfig.ResolvedCompact {source = txt, baseUri = SOME uStr})
                           | NONE => NONE)
                    end)
                   handle Uri.InvalidUri _ => NONE) rngCfg1
             | NONE => rngCfg1)

      val schema =
        (case #payload schemaDoc of
           XmlPayload sn =>
             let
               val xdoc =
                 Xdm.toXmlDocument (ensureDocNode sn)
                 handle Domain => fail ("XC0152", "RELAX NG schema document has no document element")
             in
               RelaxNg.compileXmlDocument rngCfg xdoc
             end
         | TextPayload txt => RelaxNg.compileCompactString rngCfg txt
         | BinaryPayload bv =>
             let
               val txt = Byte.bytesToString bv
               val ct = toLowerAscii (trim (#contentType schemaDoc))
             in
               if String.isSubstring "xml" ct then RelaxNg.compileXmlString rngCfg txt
               else RelaxNg.compileCompactString rngCfg txt
             end
         | _ => fail ("XC0152", "p:validate-with-relax-ng requires an XML (.rng) or text (.rnc) schema document"))
        handle RelaxNg.SchemaError {code, message, span} =>
          raise XProcError {
            code = errQName "XC0152",
            message = "RELAX NG schema error [" ^ code ^ "]: " ^ message,
            span = span
          }

      val xdoc =
        Xdm.toXmlDocument (ensureDocNode rootN)
        handle Domain => fail ("XC0030", "p:validate-with-relax-ng requires XML document source")
      val vr = RelaxNg.validateDocument schema xdoc
      val errs = List.map (fn e => {code = #code e, message = #message e, path = #path e}) (#errors vr)
      val reportDoc = makeXvrlReport (#valid vr, errs)
      val outNode =
        case #augmented vr of
          SOME augDoc => Xdm.fromDocument augDoc
        | NONE => rootN
    in
      if (not (#valid vr)) andalso assertValid then
        let
          val firstMsg =
            case #errors vr of
              e :: _ => RelaxNg.formatError e
            | [] => "RELAX NG validation failed"
        in
          fail ("XC0155", "p:validate-with-relax-ng validation failed: " ^ firstMsg)
        end
      else
        [("result", [xmlDocWith (#contentType doc, #properties doc, outNode)]),
         ("report", [reportDoc])]
    end

  (* ---- p:json-join and p:json-merge ---- *)

  fun stepJsonJoin (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val depthStr = Option.getOpt (optString (#options ctx, "flatten-to-depth"), "0")
      val maxUnboundedDepth = 1024
      val maxDepthLim : int =
        if toLowerAscii (trim depthStr) = "unbounded" then maxUnboundedDepth
        else
          case parseAsciiIntInf depthStr of
            SOME v =>
              if IntInf.< (v, IntInf.fromInt 0) then
                fail ("XD0036", "p:json-join flatten-to-depth must be non-negative, got: " ^ depthStr)
              else if IntInf.> (v, IntInf.fromInt maxUnboundedDepth) then maxUnboundedDepth
              else IntInf.toInt v
          | NONE => fail ("XD0036", "p:json-join invalid flatten-to-depth: " ^ depthStr)

      fun flattenItem (depth : int, s : Xdm.seq) : Xdm.seq list =
        case Xdm.toList s of
          [Xdm.Array a] =>
            if depth < maxDepthLim then
              List.concat (List.map (fn elem => flattenItem (depth + 1, elem)) (Xdm.arrayToList a))
            else [s]
        | _ => [s]

      val members =
        List.concat (List.map (fn d =>
          let
            val s =
              case #payload d of
                JsonPayload it => if isJsonNullItem it then Xdm.empty else Xdm.singleton it
              | TextPayload txt =>
                  if isJsonContentType (#contentType d) then docToXdmSeq (parseJsonToDoc (#contentType d, #properties d, txt))
                  else seqString txt
              | XmlPayload n => Xdm.singleton (Xdm.Node n)
              | BinaryPayload bv => seqString (base64Encode bv)
          in
            flattenItem (0, s)
          end
        ) docs)
    in
      [("result", [jsonDoc (Xdm.Array (Xdm.arrayFromList members))])]
    end

  fun stepJsonMerge (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val dups = Option.getOpt (optString (#options ctx, "duplicates"), "use-first")
      val keyExpr = Option.getOpt (optString (#options ctx, "key"), "concat('_', $p:index)")
      val () =
        if dups = "reject" orelse dups = "use-first" orelse dups = "use-last" orelse
           dups = "use-any" orelse dups = "combine" then ()
        else fail ("XC0107", "p:json-merge invalid duplicates option '" ^ dups ^ "'")

      val sz = List.length docs
      fun entriesOfDoc (d : port_doc, idx : int) : (XdmAtomic.atomic * Xdm.seq) list =
        let
          val itemSeq =
            case #payload d of
              JsonPayload it => if isJsonNullItem it then Xdm.empty else Xdm.singleton it
            | _ => docToXdmSeq d
        in
          case Xdm.toList itemSeq of
            [Xdm.Map m] => Xdm.mapEntries m
          | _ =>
              let
                val (sc, dc0) = mkContexts (ctx, SOME d, idx, sz)
                val dc = XPath.withVariable (pQName "index", seqInt idx) dc0
                val kStr = seqToSimpleString (evalXPath (sc, dc, keyExpr))
              in
                [(mkStringAtomic kStr, itemSeq)]
              end
        end

      val resultMap : Xdm.xdm_map =
        if dups = "combine" then
          let
            (* O(E log K) combine: preserve existing array values as nested elements when combined *)
            fun extractBucketId (s : Xdm.seq) : int =
              case Xdm.head s of
                SOME (Xdm.Atomic a) =>
                  (case #value a of XdmAtomic.AInteger n => IntInf.toInt n | _ => 0)
              | _ => 0
            fun addCombine ((k, v), (idxMap, buckets, nextId)) =
              case Xdm.mapGet (idxMap, k) of
                NONE =>
                  (Xdm.mapPut (idxMap, k, seqInt nextId),
                   IntMap.insert (buckets, nextId, (k, [v])),
                   nextId + 1)
              | SOME idSeq =>
                  let
                    val bid = extractBucketId idSeq
                    val buckets' =
                      case IntMap.find (buckets, bid) of
                        SOME (k0, vs) => IntMap.insert (buckets, bid, (k0, v :: vs))
                      | NONE => IntMap.insert (buckets, bid, (k, [v]))
                  in
                    (idxMap, buckets', nextId)
                  end
            fun loopComb ([], _, st) = st
              | loopComb (d :: ds, idx, st) =
                  loopComb (ds, idx + 1, List.foldl addCombine st (entriesOfDoc (d, idx)))
            val (_, buckets, _) = loopComb (docs, 1, (Xdm.mapEmpty, IntMap.empty, 0))
          in
            IntMap.foldl (fn ((k, revVs), accM) =>
              case revVs of
                [single] => Xdm.mapPut (accM, k, single)
              | _ => Xdm.mapPut (accM, k, Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.rev revVs))))
            ) Xdm.mapEmpty buckets
          end
        else
          let
            fun mergeEntry ((k, v), acc : Xdm.xdm_map) : Xdm.xdm_map =
              case Xdm.mapGet (acc, k) of
                NONE => Xdm.mapPut (acc, k, v)
              | SOME _ =>
                  (case dups of
                     "reject" =>
                       fail ("XC0108", "p:json-merge duplicate key '" ^ XdmAtomic.canonicalString k ^ "'")
                   | "use-first" => acc
                   | "use-last" => Xdm.mapPut (acc, k, v)
                   | "use-any" => Xdm.mapPut (acc, k, v)
                   | _ => acc)
            fun loop ([], _, acc) = acc
              | loop (d :: ds, idx, acc) =
                  loop (ds, idx + 1, List.foldl mergeEntry acc (entriesOfDoc (d, idx)))
          in
            loop (docs, 1, Xdm.mapEmpty)
          end
    in
      [("result", [jsonDoc (Xdm.Map resultMap)])]
    end

  (* ---- p:cast-content-type ---- *)

  fun serializeParamsFromMap (baseParams : XdmSerialize.params, mOpt : Xdm.xdm_map option) : XdmSerialize.params =
    let
      fun fmtQNameSeq (s : Xdm.seq) : string =
        let
          val atomics =
            XPathEval.atomize s
            handle XPath.XPathError {code, message, span} =>
              raise XProcError {code = code, message = message, span = span}
          fun fmt a =
            case #value a of
              XdmAtomic.AQName {uri = SOME u, localName, ...} => "Q{" ^ u ^ "}" ^ localName
            | XdmAtomic.AQName {uri = NONE, localName, ...} => localName
            | _ => XdmAtomic.canonicalString a
        in
          String.concatWith " " (List.map fmt atomics)
        end
      fun parseCharMap (cm : Xdm.xdm_map) : (int * string) list =
        List.mapPartial (fn (chA, replSeq) =>
          let val ks = XdmAtomic.canonicalString chA
          in
            case Utf8.decode (ks, 0) of
              SOME (cp, _) => SOME (cp, seqToSimpleString replSeq)
            | NONE => NONE
          end) (Xdm.mapEntries cm)
    in
      case mOpt of
        NONE => baseParams
      | SOME m =>
          List.foldl (fn ((kA, vSeq), p) =>
            let
              val k =
                case #value kA of
                  XdmAtomic.AQName q => #localName q
                | _ => XdmAtomic.canonicalString kA
            in
              if k = "use-character-maps" then
                (case Xdm.head vSeq of
                   SOME (Xdm.Map cm) => XdmSerialize.withCharacterMap (parseCharMap cm) p
                 | _ => p)
              else if Xdm.isEmpty vSeq then
                if k = "item-separator" then XdmSerialize.withItemSeparator NONE p
                else p
              else
                let
                  val v =
                    if k = "cdata-section-elements" orelse k = "suppress-indentation" then
                      fmtQNameSeq vSeq
                    else
                      seqToSimpleString vSeq
                in
                  XdmSerialize.applyParam ((k, v), p)
                  handle XdmSerialize.SerializationError {code, message} => fail (code, message)
                end
            end
          ) baseParams (Xdm.mapEntries m)
    end

  fun runSerializeString (sp : XdmSerialize.params, seq : Xdm.seq) : string =
    XdmSerialize.serializeString sp seq
    handle XdmSerialize.SerializationError {code, message} => fail (code, message)

  fun runSerializeBytes (sp : XdmSerialize.params, seq : Xdm.seq) : Word8Vector.vector =
    XdmSerialize.serializeBytes sp seq
    handle XdmSerialize.SerializationError {code, message} => fail (code, message)

  fun stepCastContentType (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:cast-content-type", #inputs ctx, "source")
      val targetCt = reqOptString ("p:cast-content-type", #options ctx, "content-type")
      val paramsOpt = optMap (#options ctx, "parameters")
      val props' = putStringProp (#properties doc, "content-type", targetCt)

      val targetXml = isXmlContentType targetCt
      val targetHtml = isHtmlContentType targetCt
      val targetJson = isJsonContentType targetCt
      val targetText = isTextContentType targetCt
      val targetBinary = not (targetXml orelse targetHtml orelse targetJson orelse targetText)

      fun xmlToJsonDoc (n : Xdm.node) : port_doc =
        let
          val dn = ensureDocNode n
          val rootElemOpt = List.find (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children dn)
          val isFnJsonXml =
            case rootElemOpt of
              SOME el =>
                (case Xdm.nodeName el of
                   SOME q => #uri q = SOME fnNs
                 | NONE => false)
            | NONE => false
        in
          if isFnJsonXml then
            let
              val sc = XPath.defaultStatic
              val dc = XPath.withContextItem (Xdm.Node dn) XPath.defaultDynamic
              val jsonStr = seqToSimpleString (evalXPath (sc, dc, "xml-to-json(.)"))
            in
              parseJsonToDoc (targetCt, props', jsonStr)
            end
          else
            parseJsonToDoc (targetCt, props', Xdm.stringValue dn)
        end

      fun jsonToXmlDoc (d : port_doc) : port_doc =
        let
          val jStr = xdmJsonToString d
          val sc = XPath.defaultStatic
          val dc =
            XPath.withVariable (plainQName "j", seqString jStr) XPath.defaultDynamic
          val seq = evalXPath (sc, dc, "json-to-xml($j)")
        in
          case Xdm.head seq of
            SOME (Xdm.Node n) => xmlDocWith (targetCt, props', ensureDocNode n)
          | _ => fail ("XC0071", "p:cast-content-type failed to convert JSON to XML")
        end

      fun isCDataBase64 (n : Xdm.node) : string option =
        let
          val dn = ensureDocNode n
          val rootElemOpt = List.find (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children dn)
        in
          case rootElemOpt of
            SOME el =>
              (case Xdm.nodeName el of
                 SOME q =>
                   if #uri q = SOME cNs andalso #localName q = "data" then
                     let
                       val encAttr =
                         List.find (fn a =>
                           case Xdm.nodeName a of
                             SOME aq => #uri aq = NONE andalso #localName aq = "encoding"
                           | NONE => false
                         ) (Xdm.attributes el)
                     in
                       case encAttr of
                         SOME a =>
                           if toLowerAscii (trim (Xdm.stringValue a)) = "base64" then
                             SOME (Xdm.stringValue el)
                           else NONE
                       | NONE => NONE
                     end
                   else NONE
               | NONE => NONE)
          | NONE => NONE
        end

      val outDoc : port_doc =
        case #payload doc of
          XmlPayload n =>
            let val dn = ensureDocNode n
            in
              if targetXml orelse isXhtmlContentType targetCt then
                xmlDocWith (targetCt, props', dn)
              else if targetHtml then
                let
                  val sp = serializeParamsFromMap (XdmSerialize.withMethod XdmSerialize.Html XdmSerialize.default, paramsOpt)
                  val htmlStr = runSerializeString (sp, Xdm.singleton (Xdm.Node dn))
                in
                  textDocWith (targetCt, props', htmlStr)
                end
              else if targetJson then
                xmlToJsonDoc dn
              else if targetText then
                let
                  val sp = serializeParamsFromMap
                    (XdmSerialize.withOmitXmlDecl true (XdmSerialize.withMethod XdmSerialize.Xml XdmSerialize.default), paramsOpt)
                  val txt = runSerializeString (sp, Xdm.singleton (Xdm.Node dn))
                in
                  textDocWith (targetCt, props', txt)
                end
              else (* targetBinary *)
                (case isCDataBase64 dn of
                   SOME b64 => binaryDocWith (targetCt, props', base64Decode b64)
                 | NONE =>
                     let
                       val sp = serializeParamsFromMap
                         (XdmSerialize.withOmitXmlDecl true (XdmSerialize.withMethod XdmSerialize.Xml XdmSerialize.default), paramsOpt)
                       val bv = runSerializeBytes (sp, Xdm.singleton (Xdm.Node dn))
                     in
                       binaryDocWith (targetCt, props', bv)
                     end)
            end

        | JsonPayload _ =>
            if targetJson then
              {contentType = targetCt, properties = props', payload = #payload doc}
            else if targetXml orelse isXhtmlContentType targetCt then
              jsonToXmlDoc doc
            else if targetText orelse targetHtml then
              let
                val sp = serializeParamsFromMap (XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default, paramsOpt)
                val txt = runSerializeString (sp, docToXdmSeq doc)
              in
                textDocWith (targetCt, props', txt)
              end
            else (* targetBinary *)
              let
                val sp = serializeParamsFromMap (XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default, paramsOpt)
                val bv = runSerializeBytes (sp, docToXdmSeq doc)
              in
                binaryDocWith (targetCt, props', bv)
              end

        | TextPayload s =>
            if targetXml orelse isXhtmlContentType targetCt then
              let
                val xdoc =
                  Xml.parse s
                  handle XmlPos.XmlError e =>
                    fail ("XC0071", "p:cast-content-type invalid XML: " ^ XmlPos.formatError e)
              in
                xmlDocWith (targetCt, props', Xdm.fromDocument xdoc)
              end
            else if targetJson then
              parseJsonToDoc (targetCt, props', s)
            else if targetText orelse targetHtml then
              textDocWith (targetCt, props', s)
            else (* targetBinary *)
              let
                val enc = Option.getOpt (charsetParam targetCt, Encoding.Utf8)
                val bv =
                  Encoding.encodeString (enc, s)
                  handle Encoding.EncodingError {message, ...} => fail ("XC0071", message)
              in
                binaryDocWith (targetCt, props', bv)
              end

        | BinaryPayload bv =>
            if targetBinary then
              binaryDocWith (targetCt, props', bv)
            else if targetXml orelse isXhtmlContentType targetCt then
              let
                val xCfg = XmlConfig.withEncoding (charsetParam (#contentType doc)) XmlConfig.default
                val xdoc =
                  Xml.parseBytes xCfg bv
                  handle XmlPos.XmlError e =>
                    fail ("XC0071", "p:cast-content-type binary to XML parse failed: " ^ XmlPos.formatError e)
              in
                xmlDocWith (targetCt, props', Xdm.fromDocument xdoc)
              end
            else if targetJson then
              let
                val enc = Option.getOpt (charsetParam (#contentType doc), Encoding.Utf8)
                val txt =
                  Encoding.decodeBytes (enc, bv)
                  handle Encoding.EncodingError {message, ...} => fail ("XC0071", message)
              in
                parseJsonToDoc (targetCt, props', txt)
              end
            else (* targetText or targetHtml *)
              let
                val enc = Option.getOpt (charsetParam targetCt, Option.getOpt (charsetParam (#contentType doc), Encoding.Utf8))
                val txt =
                  Encoding.decodeBytes (enc, bv)
                  handle Encoding.EncodingError {message, ...} => fail ("XC0071", message)
              in
                textDocWith (targetCt, props', txt)
              end
    in
      [("result", [outDoc])]
    end

  (* ---- Text steps: text-count, text-head, text-tail, text-join, text-replace, text-sort ---- *)

  fun stepTextCount (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:text-count", #inputs ctx, "source")
      val s = requireText ("p:text-count", doc)
      val lines = splitLines s
    in
      [("result", [cResultDoc (Int.toString (List.length lines))])]
    end

  fun stepTextHead (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:text-head", #inputs ctx, "source")
      val s = requireText ("p:text-head", doc)
      val cnt = optInt (#options ctx, "count", 0)
      val lines = splitLines s
      val n = List.length lines
      val kept =
        if cnt = 0 then []
        else if cnt > 0 then
          if cnt >= n then lines else List.take (lines, cnt)
        else
          let val keep = n + cnt
          in if keep <= 0 then [] else List.take (lines, keep) end
    in
      [("result", [textDocWith (#contentType doc, #properties doc, joinLines kept)])]
    end

  fun stepTextTail (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:text-tail", #inputs ctx, "source")
      val s = requireText ("p:text-tail", doc)
      val cnt = optInt (#options ctx, "count", 0)
      val lines = splitLines s
      val n = List.length lines
      val kept =
        if cnt = 0 then []
        else if cnt > 0 then
          if cnt >= n then lines else List.drop (lines, n - cnt)
        else
          if n + cnt <= 0 then [] else List.drop (lines, ~cnt)
    in
      [("result", [textDocWith (#contentType doc, #properties doc, joinLines kept)])]
    end

  fun stepTextJoin (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val sep = Option.getOpt (optString (#options ctx, "separator"), "")
      val pref = Option.getOpt (optString (#options ctx, "prefix"), "")
      val suff = Option.getOpt (optString (#options ctx, "suffix"), "")
      val ct = Option.getOpt (optString (#options ctx, "override-content-type"), "text/plain")
      val strs = List.map (fn d => requireText ("p:text-join", d)) docs
      val joined = pref ^ String.concatWith sep strs ^ suff
    in
      [("result", [textDocWith (ct, mkDefaultProps (ct, NONE), joined)])]
    end

  fun parseRegexFlags (flagStr : string) : Regex.flags =
    let
      fun step (c, fl : Regex.flags) : Regex.flags =
        case c of
          #"s" => {dotAll = true, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl,
                   ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
        | #"m" => {dotAll = #dotAll fl, multiLine = true, caseInsensitive = #caseInsensitive fl,
                   ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
        | #"i" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = true,
                   ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
        | #"x" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl,
                   ignoreWhitespace = true, literal = #literal fl}
        | #"q" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl,
                   ignoreWhitespace = #ignoreWhitespace fl, literal = true}
        | _ => fail ("FORX0001", "Invalid regex flag '" ^ str c ^ "' in p:text-replace")
    in
      List.foldl step Regex.defaultFlags (String.explode flagStr)
    end

  fun stepTextReplace (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:text-replace", #inputs ctx, "source")
      val s = requireText ("p:text-replace", doc)
      val pat = reqOptString ("p:text-replace", #options ctx, "pattern")
      val rep = reqOptString ("p:text-replace", #options ctx, "replacement")
      val flStr = Option.getOpt (optString (#options ctx, "flags"), "")
      val fl = parseRegexFlags flStr
      val re =
        Regex.compile {dialect = Regex.XPath3_1, flags = fl, maxSteps = NONE} pat
        handle Regex.RegexError {code, message, ...} => fail (code, message)
      val out =
        Regex.replace (re, s, rep)
        handle Regex.RegexError {code, message, ...} => fail (code, message)
    in
      [("result", [textDocWith (#contentType doc, #properties doc, out)])]
    end

  fun stepTextSort (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:text-sort", #inputs ctx, "source")
      val s = requireText ("p:text-sort", doc)
      val keyExpr = Option.getOpt (optString (#options ctx, "sort-key"), ".")
      val orderStr = toLowerAscii (trim (Option.getOpt (optString (#options ctx, "order"), "ascending")))
      val desc =
        if orderStr = "ascending" then false
        else if orderStr = "descending" then true
        else fail ("XD0036", "p:text-sort invalid order: " ^ orderStr)
      val collCmp =
        case optString (#options ctx, "collation") of
          NONE => String.compare
        | SOME uri =>
            (XPathEval.compareWithCollation uri
             handle XPath.XPathError {code, message, span} =>
               raise XProcError {code = code, message = message, span = span})
      val lines = splitLines s
      val (sc, dc0) = mkContexts (ctx, SOME doc, 1, 1)
      val keyed =
        List.map (fn line =>
          let
            val k =
              if keyExpr = "." then line
              else
                let val dc = XPath.withContextItem (Xdm.Atomic (mkStringAtomic line)) dc0
                in seqToSimpleString (evalXPath (sc, dc, keyExpr)) end
          in (k, line) end
        ) lines
      fun cmp ((k1, _), (k2, _)) =
        let val c = collCmp (k1, k2)
        in
          if desc then
            case c of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL
          else c
        end
      val sorted = List.map #2 (ListSort.sort cmp keyed)
    in
      [("result", [textDocWith (#contentType doc, #properties doc, joinLines sorted)])]
    end

  (* ---- Crypto / encoding steps: p:hash, p:encode, p:decode ---- *)

  fun stepHash (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:hash", #inputs ctx, "source")
      val value = reqOptString ("p:hash", #options ctx, "value")
      val alg = toLowerAscii (trim (reqOptString ("p:hash", #options ctx, "algorithm")))
      val verOpt = optString (#options ctx, "version")
      val paramsOpt = optMap (#options ctx, "parameters")
      val keyOpt =
        case paramsOpt of
          NONE => optString (#options ctx, "key")
        | SOME m =>
            (case getPropString (m, "key") of
               SOME k => SOME k
             | NONE => optString (#options ctx, "key"))

      val verNorm =
        case Option.map (fn v => toLowerAscii (trim v)) verOpt of
          SOME "" => NONE
        | other => other
      fun reqKey label =
        case keyOpt of
          SOME k => k
        | NONE => fail ("XC0036", "p:hash " ^ label ^ " requires 'key' in parameters map")
      fun checkVer (expected : string, label : string) =
        case verNorm of
          NONE => ()
        | SOME v =>
            if v = expected then ()
            else fail ("XC0036", "p:hash unsupported " ^ label ^ " version '" ^ v ^ "' (expected " ^ expected ^ ")")
      val digestHex =
        if alg = "hmac-md5" orelse
           (alg = "hmac" andalso verNorm = SOME "md5") orelse
           ((alg = "md5" orelse alg = "md") andalso isSome keyOpt) then
          (if alg = "md" orelse alg = "md5" then checkVer ("5", "MD") else ();
           Hex.encode (HmacMd5.macString {key = reqKey "HMAC-MD5", message = value}))
        else if alg = "md5" orelse alg = "md" then
          (checkVer ("5", "MD"); Hex.encode (Md5.digestString value))
        else if alg = "hmac-sha-1" orelse alg = "hmac-sha1" then
          (checkVer ("1", "HMAC-SHA-1");
           Hex.encode (HmacSha1.macString {key = reqKey "HMAC-SHA-1", message = value}))
        else if alg = "hmac-sha-224" orelse alg = "hmac-sha224" then
          (checkVer ("224", "HMAC-SHA-224");
           Hex.encode (HmacSha224.macString {key = reqKey "HMAC-SHA-224", message = value}))
        else if alg = "hmac-sha-256" orelse alg = "hmac-sha256" then
          (checkVer ("256", "HMAC-SHA-256");
           Hex.encode (HmacSha256.macString {key = reqKey "HMAC-SHA-256", message = value}))
        else if alg = "hmac-sha-384" orelse alg = "hmac-sha384" then
          (checkVer ("384", "HMAC-SHA-384");
           Hex.encode (HmacSha384.macString {key = reqKey "HMAC-SHA-384", message = value}))
        else if alg = "hmac-sha-512" orelse alg = "hmac-sha512" then
          (checkVer ("512", "HMAC-SHA-512");
           Hex.encode (HmacSha512.macString {key = reqKey "HMAC-SHA-512", message = value}))
        else if alg = "hmac" then
          let val k = reqKey "HMAC"
          in
            case verNorm of
              NONE => Hex.encode (HmacSha256.macString {key = k, message = value})
            | SOME "1" => Hex.encode (HmacSha1.macString {key = k, message = value})
            | SOME "sha-1" => Hex.encode (HmacSha1.macString {key = k, message = value})
            | SOME "sha1" => Hex.encode (HmacSha1.macString {key = k, message = value})
            | SOME "224" => Hex.encode (HmacSha224.macString {key = k, message = value})
            | SOME "sha-224" => Hex.encode (HmacSha224.macString {key = k, message = value})
            | SOME "256" => Hex.encode (HmacSha256.macString {key = k, message = value})
            | SOME "sha-256" => Hex.encode (HmacSha256.macString {key = k, message = value})
            | SOME "sha256" => Hex.encode (HmacSha256.macString {key = k, message = value})
            | SOME "384" => Hex.encode (HmacSha384.macString {key = k, message = value})
            | SOME "sha-384" => Hex.encode (HmacSha384.macString {key = k, message = value})
            | SOME "512" => Hex.encode (HmacSha512.macString {key = k, message = value})
            | SOME "sha-512" => Hex.encode (HmacSha512.macString {key = k, message = value})
            | SOME v => fail ("XC0036", "p:hash unsupported HMAC version '" ^ v ^ "'")
          end
        else if alg = "sha-1" orelse alg = "sha1" then
          (checkVer ("1", "SHA-1");
           case keyOpt of
             SOME k => Hex.encode (HmacSha1.macString {key = k, message = value})
           | NONE => Hex.encode (Sha1.digestString value))
        else if alg = "sha-224" orelse alg = "sha224" then
          (checkVer ("224", "SHA-224");
           case keyOpt of
             SOME k => Hex.encode (HmacSha224.macString {key = k, message = value})
           | NONE => Hex.encode (Sha224.digestString value))
        else if alg = "sha-256" orelse alg = "sha256" then
          (checkVer ("256", "SHA-256");
           case keyOpt of
             SOME k => Hex.encode (HmacSha256.macString {key = k, message = value})
           | NONE => Hex.encode (Sha256.digestString value))
        else if alg = "sha-384" orelse alg = "sha384" then
          (checkVer ("384", "SHA-384");
           case keyOpt of
             SOME k => Hex.encode (HmacSha384.macString {key = k, message = value})
           | NONE => Hex.encode (Sha384.digestString value))
        else if alg = "sha-512" orelse alg = "sha512" then
          (checkVer ("512", "SHA-512");
           case keyOpt of
             SOME k => Hex.encode (HmacSha512.macString {key = k, message = value})
           | NONE => Hex.encode (Sha512.digestString value))
        else if alg = "sha" then
          (case (verNorm, keyOpt) of
             (SOME "1", SOME k) => Hex.encode (HmacSha1.macString {key = k, message = value})
           | (SOME "1", NONE) => Hex.encode (Sha1.digestString value)
           | (SOME "224", SOME k) => Hex.encode (HmacSha224.macString {key = k, message = value})
           | (SOME "224", NONE) => Hex.encode (Sha224.digestString value)
           | (NONE, SOME k) => Hex.encode (HmacSha256.macString {key = k, message = value})
           | (NONE, NONE) => Hex.encode (Sha256.digestString value)
           | (SOME "256", SOME k) => Hex.encode (HmacSha256.macString {key = k, message = value})
           | (SOME "256", NONE) => Hex.encode (Sha256.digestString value)
           | (SOME "384", SOME k) => Hex.encode (HmacSha384.macString {key = k, message = value})
           | (SOME "384", NONE) => Hex.encode (Sha384.digestString value)
           | (SOME "512", SOME k) => Hex.encode (HmacSha512.macString {key = k, message = value})
           | (SOME "512", NONE) => Hex.encode (Sha512.digestString value)
           | (SOME v, _) => fail ("XC0036", "p:hash unsupported SHA version '" ^ v ^ "' (supported: 1, 224, 256, 384, 512)"))
        else
          fail ("XC0036", "p:hash unsupported algorithm '" ^ alg ^ "' (supported: md5, sha-1/224/256/384/512, hmac-md5, hmac-sha-1/224/256/384/512)")
    in
      case #payload doc of
        XmlPayload n =>
          let
            val rootN = ensureDocNode n
            val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
            val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
            val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
            val matchedSet = makeNodeSet matched
            fun xform (nd : Xdm.node) : Xdm.node list =
              if inNodeSet (nd, matchedSet) andalso Xdm.nodeKind nd <> Xdm.DocumentNode then
                [Xdm.makeText digestHex]
              else
                case Xdm.nodeKind nd of
                  Xdm.DocumentNode =>
                    [Xdm.makeDocument {
                       baseUri = Xdm.baseUri nd,
                       children = List.concat (List.map xform (Xdm.children nd))
                     }]
                | Xdm.ElementNode =>
                    let
                      val attrs' =
                        List.map (fn a =>
                          if inNodeSet (a, matchedSet) then
                            Xdm.makeAttribute {name = valOf (Xdm.nodeName a), value = digestHex}
                          else a
                        ) (Xdm.attributes nd)
                    in
                      [rebuildElement (nd, valOf (Xdm.nodeName nd), attrs', elemNamespacesNoXml nd,
                                       List.concat (List.map xform (Xdm.children nd)))]
                    end
                | _ => [nd]
            val resNode =
              case xform rootN of
                [r] => r
              | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
          in
            [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
          end
      | _ =>
          [("result", [textDoc digestHex])]
    end

  fun stepEncode (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:encode", #inputs ctx, "source")
      val enc = toLowerAscii (trim (Option.getOpt (optString (#options ctx, "encoding"), "base64")))
      val outCt = Option.getOpt (optString (#options ctx, "content-type"), "text/plain")
      val () =
        if enc = "base64" then ()
        else fail ("XC0071", "p:encode unsupported encoding '" ^ enc ^ "' (supported: base64)")
      val bytes =
        case #payload doc of
          BinaryPayload bv => bv
        | TextPayload s => stringToBytes s
        | XmlPayload n =>
            let val sp = XdmSerialize.withOmitXmlDecl true XdmSerialize.default
            in XdmSerialize.serializeBytes sp (Xdm.singleton (Xdm.Node (ensureDocNode n))) end
        | JsonPayload _ => stringToBytes (xdmJsonToString doc)
      val b64 = base64Encode bytes
    in
      [("result", [textDocWith (outCt, mkDefaultProps (outCt, NONE), b64)])]
    end

  fun stepDecode (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:decode", #inputs ctx, "source")
      val enc = toLowerAscii (trim (Option.getOpt (optString (#options ctx, "encoding"), "base64")))
      val outCt = Option.getOpt (optString (#options ctx, "content-type"), "application/octet-stream")
      val () =
        if enc = "base64" then ()
        else fail ("XC0071", "p:decode unsupported encoding '" ^ enc ^ "' (supported: base64)")
      val b64Str =
        case #payload doc of
          TextPayload s => s
        | XmlPayload n => Xdm.stringValue n
        | _ => fail ("XC0071", "p:decode requires Base64 text or XML document")
      val bv = base64Decode b64Str
      val props = mkDefaultProps (outCt, NONE)
      val outDoc =
        if isXmlLikeContentType outCt then
          let
            val xdoc =
              Xml.parseBytes XmlConfig.default bv
              handle XmlPos.XmlError e => fail ("XC0071", XmlPos.formatError e)
          in xmlDocWith (outCt, props, Xdm.fromDocument xdoc) end
        else if isJsonContentType outCt then
          let
            val txt =
              Encoding.decodeBytes (Encoding.Utf8, bv)
              handle Encoding.EncodingError {message, ...} => fail ("XC0071", message)
          in parseJsonToDoc (outCt, props, txt) end
        else if isTextContentType outCt orelse isHtmlContentType outCt then
          let
            val scheme = Option.getOpt (charsetParam outCt, Encoding.Utf8)
            val txt =
              Encoding.decodeBytes (scheme, bv)
              handle Encoding.EncodingError {message, ...} => fail ("XC0071", message)
          in textDocWith (outCt, props, txt) end
        else
          binaryDocWith (outCt, props, bv)
    in
      [("result", [outDoc])]
    end

  (* ---- p:xsl-formatter (pluggable D7 hook) ---- *)

  fun stepXslFormatter (ctx : step_ctx) =
    case #xslFormatter (#config ctx) of
      NONE =>
        fail ("XC0053", "p:xsl-formatter not configured; register one with XProc.withXslFormatter (XSL-FO deferred per D7)")
    | SOME formatter =>
        let
          val doc = reqSingleDoc ("p:xsl-formatter", #inputs ctx, "source")
          val out = formatter (doc, #options ctx)
        in
          [("result", [out])]
        end

  (* ---- Sandboxed I/O steps (D14): p:load, p:store, p:http-request, p:os-exec ---- *)

  fun loadDocumentWithResolver (cfg : config, baseOpt : string option, href : string, ctOpt : string option) : port_doc =
    let
      val uri = resolveUriStr (baseOpt, href)
      val uStr = Uri.toString uri
    in
      case #resolver cfg of
        NONE =>
          fail ("XC0011", "External resource loading denied by default sandbox policy: " ^ href)
      | SOME r =>
          let
            val pathLower = toLowerAscii (#path (Uri.components uri))
            val wantJson = case ctOpt of SOME ct => isJsonContentType ct | NONE => String.isSuffix ".json" pathLower
            val wantText = case ctOpt of SOME ct => isTextContentType ct | NONE => String.isSuffix ".txt" pathLower
            val wantBinary =
              case ctOpt of
                SOME ct => not (isXmlLikeContentType ct orelse isJsonContentType ct orelse isTextContentType ct orelse isHtmlContentType ct)
              | NONE => false
          in
            if wantJson then
              (case #loadText r (uri, NONE) of
                 SOME txt =>
                   let val ct = Option.getOpt (ctOpt, "application/json")
                   in parseJsonToDoc (ct, mkDefaultProps (ct, SOME uStr), txt) end
               | NONE => fail ("XC0011", "Resource not found: " ^ uStr))
            else if wantText then
              (case #loadText r (uri, NONE) of
                 SOME txt =>
                   let val ct = Option.getOpt (ctOpt, "text/plain")
                   in textDocWith (ct, mkDefaultProps (ct, SOME uStr), txt) end
               | NONE => fail ("XC0011", "Resource not found: " ^ uStr))
            else if wantBinary then
              (case #loadText r (uri, NONE) of
                 SOME txt =>
                   let val ct = Option.getOpt (ctOpt, "application/octet-stream")
                   in binaryDocWith (ct, mkDefaultProps (ct, SOME uStr), stringToBytes txt) end
               | NONE => fail ("XC0011", "Resource not found: " ^ uStr))
            else
              (case #loadDoc r uri of
                 SOME nd =>
                   let val ct = Option.getOpt (ctOpt, "application/xml")
                   in xmlDocWith (ct, mkDefaultProps (ct, SOME uStr), ensureDocNode nd) end
               | NONE =>
                   (case #loadText r (uri, NONE) of
                      SOME txt =>
                        let val ct = Option.getOpt (ctOpt, "text/plain")
                        in
                          if isXmlLikeContentType ct then
                            let val xdoc = Xml.parse txt handle XmlPos.XmlError e => fail ("XC0011", XmlPos.formatError e)
                            in xmlDocWith (ct, mkDefaultProps (ct, SOME uStr), Xdm.fromDocument xdoc) end
                          else if isJsonContentType ct then
                            parseJsonToDoc (ct, mkDefaultProps (ct, SOME uStr), txt)
                          else if isTextContentType ct orelse isHtmlContentType ct then
                            textDocWith (ct, mkDefaultProps (ct, SOME uStr), txt)
                          else
                            binaryDocWith (ct, mkDefaultProps (ct, SOME uStr), stringToBytes txt)
                        end
                    | NONE => fail ("XC0011", "Resource not found: " ^ uStr)))
          end
    end

  fun stepLoad (ctx : step_ctx) =
    let
      val href = reqOptString ("p:load", #options ctx, "href")
      val ctOpt = optString (#options ctx, "content-type")
      val doc = loadDocumentWithResolver (#config ctx, #baseUri ctx, href, ctOpt)
    in
      [("result", [doc])]
    end

  fun stepStore (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:store", #inputs ctx, "source")
      val href = reqOptString ("p:store", #options ctx, "href")
      val uri = resolveUriStr (#baseUri ctx, href)
    in
      case #outputSink (#config ctx) of
        NONE =>
          fail ("XC0050", "p:store denied by default sandbox policy; register a sink with XProc.withOutputSink")
      | SOME sink =>
          (sink (uri, doc);
           [("result", [doc]), ("result-uri", [cResultDoc (Uri.toString uri)])])
    end

  fun stepHttpRequest (_ : step_ctx) =
    fail ("XC0077", "p:http-request denied by default sandbox policy; register a handler with XProc.withCustomStep")

  fun stepOsExec (_ : step_ctx) =
    fail ("XC0064", "p:os-exec denied by default sandbox policy; register a handler with XProc.withCustomStep")

  fun dispatch (stepLocal : string, ctx : step_ctx) : (string * port_doc list) list option =
    case stepLocal of
      "xinclude" => SOME (stepXInclude ctx)
    | "xslt" => SOME (stepXslt ctx)
    | "xquery" => SOME (stepXQuery ctx)
    | "validate-with-xml-schema" => SOME (stepValidateXmlSchema ctx)
    | "validate-with-dtd" => SOME (stepValidateDtd ctx)
    | "validate-with-relax-ng" => SOME (stepValidateRelaxNg ctx)
    | "json-join" => SOME (stepJsonJoin ctx)
    | "json-merge" => SOME (stepJsonMerge ctx)
    | "cast-content-type" => SOME (stepCastContentType ctx)
    | "text-count" => SOME (stepTextCount ctx)
    | "text-head" => SOME (stepTextHead ctx)
    | "text-tail" => SOME (stepTextTail ctx)
    | "text-join" => SOME (stepTextJoin ctx)
    | "text-replace" => SOME (stepTextReplace ctx)
    | "text-sort" => SOME (stepTextSort ctx)
    | "hash" => SOME (stepHash ctx)
    | "encode" => SOME (stepEncode ctx)
    | "decode" => SOME (stepDecode ctx)
    | "xsl-formatter" => SOME (stepXslFormatter ctx)
    | "load" => SOME (stepLoad ctx)
    | "store" => SOME (stepStore ctx)
    | "http-request" => SOME (stepHttpRequest ctx)
    | "os-exec" => SOME (stepOsExec ctx)
    | _ => NONE
end
