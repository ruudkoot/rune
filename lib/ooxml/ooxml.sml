(* Unified high-level OOXML facade (docs/plans/lib/ooxml.md, M10).

   Implements: OOXML *)
structure Ooxml :> OOXML =
struct
  datatype doc_kind =
      WordDocument | WordMacroDocument | WordTemplate | WordMacroTemplate
    | ExcelWorkbook | ExcelMacroWorkbook | ExcelTemplate | ExcelMacroTemplate
    | PowerPointPresentation | PowerPointMacroPresentation | PowerPointTemplate | PowerPointSlideshow
    | OtherOpc of string

  type summary = {
    kind : doc_kind,
    conformance : OoxmlNs.conformance,
    hasMacros : bool,
    signed : bool,
    partCount : int,
    coreProperties : OpcProps.core_properties option,
    appProperties : OpcProps.app_properties option
  }

  fun kindName k =
    case k of
      WordDocument => "WordprocessingML Document (.docx)"
    | WordMacroDocument => "WordprocessingML Macro-Enabled Document (.docm)"
    | WordTemplate => "WordprocessingML Template (.dotx)"
    | WordMacroTemplate => "WordprocessingML Macro-Enabled Template (.dotm)"
    | ExcelWorkbook => "SpreadsheetML Workbook (.xlsx)"
    | ExcelMacroWorkbook => "SpreadsheetML Macro-Enabled Workbook (.xlsm)"
    | ExcelTemplate => "SpreadsheetML Template (.xltx)"
    | ExcelMacroTemplate => "SpreadsheetML Macro-Enabled Template (.xltm)"
    | PowerPointPresentation => "PresentationML Presentation (.pptx)"
    | PowerPointMacroPresentation => "PresentationML Macro-Enabled Presentation (.pptm)"
    | PowerPointTemplate => "PresentationML Template (.potx)"
    | PowerPointSlideshow => "PresentationML Slideshow (.ppsx)"
    | OtherOpc ct => "OPC Package (" ^ ct ^ ")"

  fun detectKind (pkg : Opc.package) : doc_kind =
    let
      val pkgRels = (Opc.packageRelationships pkg handle Opc.OpcError _ => [])
      val mainRel =
        List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelOfficeDocument, _) => true | _ => false)
          pkgRels
    in
      case Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, NONE, r)) mainRel of
        NONE => OtherOpc "unknown"
      | SOME pn =>
          let val ct = Ascii.toLower (Option.getOpt (Opc.contentTypeOf (pkg, pn), ""))
          in
            if String.isSubstring "wordprocessingml.document.main" ct then WordDocument
            else if String.isSubstring "word.document.macroenabled" ct then WordMacroDocument
            else if String.isSubstring "wordprocessingml.template.main" ct then WordTemplate
            else if String.isSubstring "word.template.macroenabled" ct then WordMacroTemplate
            else if String.isSubstring "spreadsheetml.sheet.main" ct then ExcelWorkbook
            else if String.isSubstring "excel.sheet.macroenabled" ct then ExcelMacroWorkbook
            else if String.isSubstring "spreadsheetml.template.main" ct then ExcelTemplate
            else if String.isSubstring "excel.template.macroenabled" ct then ExcelMacroTemplate
            else if String.isSubstring "presentationml.presentation.main" ct then PowerPointPresentation
            else if String.isSubstring "powerpoint.presentation.macroenabled" ct
                    orelse String.isSubstring "powerpoint.template.macroenabled" ct
                    orelse String.isSubstring "powerpoint.slideshow.macroenabled" ct then PowerPointMacroPresentation
            else if String.isSubstring "presentationml.template.main" ct then PowerPointTemplate
            else if String.isSubstring "presentationml.slideshow.main" ct then PowerPointSlideshow
            else OtherOpc ct
          end
    end

  fun summarize (pkg : Opc.package) : summary =
    let val audit = OoxmlValidate.auditSecurity pkg
    in
      {
        kind = detectKind pkg,
        conformance = OoxmlNs.detectConformance pkg,
        hasMacros = #hasMacros audit,
        signed = not (null (#signatures audit)),
        partCount = length (Opc.parts pkg),
        coreProperties = Opc.coreProperties pkg,
        appProperties = Opc.appProperties pkg
      }
    end

  fun extractXlsxText (pkg : Opc.package) : string =
    let val wb = OoxmlXlsx.fromPackage pkg
    in
      String.concatWith "\n\n" (List.map (fn sh =>
        "[" ^ #name sh ^ "]\n" ^ String.concatWith "\n" (List.map (OoxmlXlsx.formatCell wb) (OoxmlXlsx.readSheetCells (wb, sh)))) (OoxmlXlsx.sheets wb))
    end

  fun extractText (pkg : Opc.package) : string =
    case detectKind pkg of
      WordDocument => OoxmlDocx.extractText (OoxmlDocx.fromPackage pkg)
    | WordMacroDocument => OoxmlDocx.extractText (OoxmlDocx.fromPackage pkg)
    | WordTemplate => OoxmlDocx.extractText (OoxmlDocx.fromPackage pkg)
    | WordMacroTemplate => OoxmlDocx.extractText (OoxmlDocx.fromPackage pkg)
    | ExcelWorkbook => extractXlsxText pkg
    | ExcelMacroWorkbook => extractXlsxText pkg
    | ExcelTemplate => extractXlsxText pkg
    | ExcelMacroTemplate => extractXlsxText pkg
    | PowerPointPresentation => OoxmlPptx.extractText (OoxmlPptx.fromPackage pkg)
    | PowerPointMacroPresentation => OoxmlPptx.extractText (OoxmlPptx.fromPackage pkg)
    | PowerPointTemplate => OoxmlPptx.extractText (OoxmlPptx.fromPackage pkg)
    | PowerPointSlideshow => OoxmlPptx.extractText (OoxmlPptx.fromPackage pkg)
    | OtherOpc _ => ""

  fun isXmlContentType (ct : string) : bool =
    let val low = Ascii.toLower (Ascii.trim ct)
    in String.isSuffix "+xml" low orelse low = "application/xml" orelse low = "text/xml" end

  fun convertConformance (target : OoxmlNs.conformance) (pkg : Opc.package) : Word8Vector.vector =
    let
      val ed = Opc.editPackage pkg
      fun convRel (r : Opc.relationship) : Opc.relationship =
        case OoxmlNs.classifyRel (#relType r) of
          SOME (rk, SOME _) => {id = #id r, relType = OoxmlNs.relUri (target, rk), target = #target r, targetMode = #targetMode r}
        | _ => r
      fun run () =
        (List.app (fn r => Opc.setPackageRel ed (convRel r)) (Opc.packageRelationships pkg);
         List.app (fn pinfo =>
           let val pn = #name pinfo
               val ct = #contentType pinfo
           in
             if OpcUri.isRelsPart pn then ()
             else
               (List.app (fn r => Opc.setPartRel ed (pn, convRel r)) (Opc.partRelationships (pkg, pn));
                if isXmlContentType ct then
                  let val doc = OoxmlNs.convertXmlConformance target (Opc.readPartXml (pkg, pn))
                  in Opc.setPartXml ed {name = pn, contentType = ct, doc = doc} end
                else ())
           end) (Opc.parts pkg);
         Opc.commitToBytes Opc.defaultWriteOptions ed)
    in
      (run () before Opc.closeEditor ed)
      handle exn => (Opc.closeEditor ed; raise exn)
    end

  fun toPretty (pkg : Opc.package) : unit Pretty.doc =
    let
      val s = summarize pkg
      val hdr = Pretty.text (kindName (#kind s) ^ " ["
                             ^ (case #conformance s of OoxmlNs.Strict => "Strict" | OoxmlNs.Transitional => "Transitional")
                             ^ ", " ^ Int.toString (#partCount s) ^ " parts"
                             ^ (if #hasMacros s then ", macros" else "")
                             ^ (if #signed s then ", signed" else "") ^ "]")
    in Pretty.concat [hdr, Pretty.hardline, Opc.toPretty pkg] end
end
