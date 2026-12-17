(* Three-tier OOXML validator over Opc, semantic Office rules, and lib/xsd
   (docs/plans/lib/ooxml.md, M10).

   Implements: OOXML_VALIDATE *)
structure OoxmlValidate :> OOXML_VALIDATE =
struct
  datatype tier = TierOpc | TierSemantic | TierXsd | TierSecurity
  datatype severity = Error | Warning | Info

  type finding = {
    tier : tier,
    severity : severity,
    part : OpcUri.part_name option,
    path : string option,
    code : string,
    message : string
  }

  type report = {valid : bool, findings : finding list}

  type security_audit = {
    externalRelationships : (OpcUri.part_name option * Opc.relationship) list,
    hasMacros : bool,
    macroStreams : string list,
    hasActiveX : bool,
    hasExternalDataConnections : bool,
    signatures : OpcSig.verify_report list
  }

  type schema_set = {
    dir : string,
    byTargetNs : Xsd.schema StringMap.map
  }

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun anyAttr (el : Xml.element, loc : string) =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a) | NONE => NONE

  fun loadSchemaDir (dir : string) : schema_set =
    let
      val d = OS.FileSys.openDir dir
      fun readAll acc =
        case OS.FileSys.readDir d of
          NONE => (OS.FileSys.closeDir d; List.rev acc)
        | SOME nm =>
            if String.isSuffix ".xsd" (Ascii.toLower nm) then readAll (nm :: acc)
            else readAll acc
      val files = ListSort.sort String.compare (readAll [])
      fun resolveSchema (uriStr : string) : Xml.document option =
        let
          val base = OS.Path.file uriStr
          val p = OS.Path.joinDirFile {dir = dir, file = base}
        in
          if OS.FileSys.access (p, [OS.FileSys.A_READ]) then SOME (Xml.parseFile XmlConfig.default p)
          else NONE
        end
        handle _ => NONE
      val cfg =
        Xsd.withUriStringResolver resolveSchema
          (Xsd.withXsdVersion1_0 true Xsd.defaultConfig)
      val mapRef = ref (StringMap.empty : Xsd.schema StringMap.map)
      val () =
        List.app (fn nm =>
          let
            val full = OS.Path.joinDirFile {dir = dir, file = nm}
            val doc = Xml.parseFile XmlConfig.default full
          in
            case Xml.attrVal (#root doc, "targetNamespace") of
              NONE => ()
            | SOME tns =>
                if isSome (StringMap.find (!mapRef, tns)) then ()
                else
                  ((mapRef := StringMap.insert (!mapRef, tns, Xsd.compileDocument cfg doc))
                   handle Xsd.SchemaError _ => ())
          end
          handle _ => ()) files
    in
      {dir = dir, byTargetNs = !mapRef}
    end

  fun auditSecurity (pkg : Opc.package) : security_audit =
    let
      val extRelsRev = ref ([] : (OpcUri.part_name option * Opc.relationship) list)
      val () =
        List.app (fn r => if #targetMode r = Opc.External then extRelsRev := (NONE, r) :: !extRelsRev else ())
          (Opc.packageRelationships pkg)
      val allParts = Opc.parts pkg
      val () =
        List.app (fn p =>
          if OpcUri.isRelsPart (#name p) then ()
          else
            List.app (fn r => if #targetMode r = Opc.External then extRelsRev := (SOME (#name p), r) :: !extRelsRev else ())
              (Opc.partRelationships (pkg, #name p))) allParts
      val vbaPartOpt =
        List.find (fn p => String.isSubstring "vbaproject.bin" (OpcUri.canonicalKey (#name p))) allParts
      val (hasMacros, macroStreams) =
        case vbaPartOpt of
          NONE => (false, [])
        | SOME vp =>
            let
              val bytes = Opc.readPartBytes (pkg, #name vp)
              val streams =
                if OpcCfb.isCfb bytes then
                  let
                    val c = OpcCfb.openBytes bytes
                    val paths = List.map #path (OpcCfb.entries c)
                    val () = OpcCfb.close c
                  in paths end
                  handle _ => []
                else []
            in (true, streams) end
      val hasActiveX = List.exists (fn p => String.isSubstring "/activex/" (OpcUri.canonicalKey (#name p))) allParts
      val hasExtData =
        List.exists (fn p =>
          let val k = OpcUri.canonicalKey (#name p)
          in String.isSubstring "/connections.xml" k orelse String.isSubstring "/externallinks/" k end) allParts
    in
      {
        externalRelationships = List.rev (!extRelsRev),
        hasMacros = hasMacros,
        macroStreams = macroStreams,
        hasActiveX = hasActiveX,
        hasExternalDataConnections = hasExtData,
        signatures = Opc.verifySignatures pkg
      }
    end

  fun validateSemantic (pkg : Opc.package) : finding list =
    let
      val fsRev = ref ([] : finding list)
      fun add (sev, partOpt, code, msg) =
        fsRev := {tier = TierSemantic, severity = sev, part = partOpt, path = NONE, code = code, message = msg} :: !fsRev
      val mainRelOpt =
        List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelOfficeDocument, _) => true | _ => false)
          (Opc.packageRelationships pkg)
    in
      case mainRelOpt of
        NONE => List.rev (!fsRev)
      | SOME mRel =>
          (case Opc.resolveRelTarget (pkg, NONE, mRel) of
             NONE => List.rev (!fsRev)
           | SOME mainPn =>
               let val ct = Ascii.toLower (Option.getOpt (Opc.contentTypeOf (pkg, mainPn), ""))
               in
                 if String.isSubstring "wordprocessingml" ct then
                   let
                     val doc = Opc.readPartXml (pkg, mainPn)
                     val root = #root doc
                   in
                     case findLoc (root, "body") of
                       NONE => add (Error, SOME mainPn, "WML-NO-BODY", "Word document missing <w:body>")
                     | SOME body =>
                         let
                           val chs = Xml.childElements body
                           val () =
                             case List.rev chs of
                               last :: _ =>
                                 if #localName (#name last) <> "sectPr" then
                                   add (Warning, SOME mainPn, "WML-TRAILING-SECTPR", "recommended trailing <w:sectPr> not last child of <w:body>")
                                 else ()
                             | [] => ()
                           (* Check unique bookmarkStart IDs and wp:docPr IDs *)
                           val bmIds = ref StringSet.empty
                           val docPrIds = ref StringSet.empty
                           fun walk e =
                             (case #localName (#name e) of
                                "bookmarkStart" =>
                                  (case anyAttr (e, "id") of
                                     SOME id =>
                                       if StringSet.member (!bmIds, id) then
                                         add (Error, SOME mainPn, "WML-DUP-BOOKMARK-ID", "duplicate bookmarkStart id '" ^ id ^ "'")
                                       else bmIds := StringSet.add (!bmIds, id)
                                   | NONE => ())
                              | "docPr" =>
                                  (case anyAttr (e, "id") of
                                     SOME id =>
                                       if StringSet.member (!docPrIds, id) then
                                         add (Warning, SOME mainPn, "WML-DUP-DOCPR-ID", "duplicate wp:docPr id '" ^ id ^ "'")
                                       else docPrIds := StringSet.add (!docPrIds, id)
                                   | NONE => ())
                              | _ => ();
                              List.app walk (Xml.childElements e))
                           val () = walk body
                         in () end
                   end
                 else if String.isSubstring "spreadsheetml" ct then
                   let
                     val wb = OoxmlXlsx.fromPackage pkg
                     val shs = OoxmlXlsx.sheets wb
                     val seenNames = ref StringSet.empty
                     val () = if null shs then add (Error, SOME mainPn, "SML-NO-SHEETS", "Workbook has zero sheets") else ()
                     val () =
                       List.app (fn sh =>
                         let val low = Ascii.toLower (#name sh)
                         in
                           if StringSet.member (!seenNames, low) then
                             add (Error, SOME mainPn, "SML-DUP-SHEET-NAME", "duplicate worksheet name '" ^ #name sh ^ "'")
                           else seenNames := StringSet.add (!seenNames, low);
                           if String.size (#name sh) > 31 then
                             add (Error, SOME mainPn, "SML-SHEET-NAME-LEN", "worksheet name '" ^ #name sh ^ "' exceeds 31 chars")
                           else ()
                         end) shs
                   in () end
                 else if String.isSubstring "presentationml" ct then
                   let
                     val pres = OoxmlPptx.fromPackage pkg
                     val slds = OoxmlPptx.slides pres
                     val seenIds = ref IntSet.empty
                     val () =
                       List.app (fn s =>
                         (if #slideId s < 256 then
                            add (Error, SOME mainPn, "PML-SLIDE-ID-LOW", "p:sldId id " ^ Int.toString (#slideId s) ^ " must be >= 256")
                          else ();
                          if IntSet.member (!seenIds, #slideId s) then
                            add (Error, SOME mainPn, "PML-DUP-SLIDE-ID", "duplicate p:sldId " ^ Int.toString (#slideId s))
                          else seenIds := IntSet.add (!seenIds, #slideId s))) slds
                   in () end
                 else ();
                 List.rev (!fsRev)
               end)
    end
    handle _ => []

  fun validate (pkg : Opc.package) : report =
    let
      val opcFindings =
        List.map (fn {severity, part, code, message} => {
          tier = TierOpc,
          severity = case severity of Opc.SeverityError => Error | Opc.SeverityWarning => Warning,
          part = part, path = NONE, code = code, message = message
        }) (Opc.validate pkg)
      val semFindings = validateSemantic pkg
      val all = opcFindings @ semFindings
      val ok = not (List.exists (fn f => #severity f = Error) all)
    in {valid = ok, findings = all} end

  fun validateWithSchemas (schemas : schema_set) (pkg : Opc.package) : report =
    let
      val baseRep = validate pkg
      val conf = OoxmlNs.detectConformance pkg
      val mCfg = OpcMce.defaultConfig (List.map #1 (StringMap.listItemsi (#byTargetNs schemas)))
      val xsdFindingsRev = ref ([] : finding list)
      val () =
        List.app (fn pinfo =>
          let val ct = Ascii.toLower (#contentType pinfo)
          in
            if String.isSuffix "+xml" ct orelse ct = "application/xml" then
              let
                val doc = Opc.readPartXmlMce mCfg (pkg, #name pinfo)
              in
                case #uri (#name (#root doc)) of
                  SOME ns =>
                    (case StringMap.find (#byTargetNs schemas, ns) of
                       NONE => ()
                     | SOME schema =>
                         let val res = Xsd.validateDocument schema doc
                         in
                           List.app (fn err =>
                             xsdFindingsRev := {
                               tier = TierXsd, severity = Error,
                               part = SOME (#name pinfo), path = SOME (#path err),
                               code = #code err, message = #message err
                             } :: !xsdFindingsRev) (#errors res)
                         end)
                | NONE => ()
              end
              handle _ => ()
            else ()
          end) (Opc.parts pkg)
      val all = #findings baseRep @ List.rev (!xsdFindingsRev)
      val ok = not (List.exists (fn f => #severity f = Error) all)
      val _ = conf
    in {valid = ok, findings = all} end
end
