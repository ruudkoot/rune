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

  val maxValDepth = 256

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun anyAttr (el : Xml.element, loc : string) =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a) | NONE => NONE
  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun isXmlMediaType (ct : string) : bool =
    let val low = Ascii.toLower (Ascii.trim ct)
    in String.isSuffix "+xml" low orelse low = "application/xml" orelse low = "text/xml" end

  fun isSafeXsdBasename (base : string) : bool =
    String.size base > 4
    andalso base <> "." andalso base <> ".."
    andalso String.isSuffix ".xsd" (Ascii.toLower base)
    andalso not (CharVector.exists (fn c => c = #"/" orelse c = #"\\" orelse c = #"\000") base)

  fun loadSchemaDir (dir : string) : schema_set =
    let
      val d = OS.FileSys.openDir dir
      fun readAll acc =
        case OS.FileSys.readDir d of
          NONE => List.rev acc
        | SOME nm =>
            if isSafeXsdBasename nm then readAll (nm :: acc)
            else readAll acc
      val files =
        ListSort.sort String.compare
          ((readAll [] before OS.FileSys.closeDir d)
           handle exn => (OS.FileSys.closeDir d; raise exn))
      fun resolveSchema (uriStr : string) : Xml.document option =
        let
          val base = OS.Path.file uriStr
        in
          if not (isSafeXsdBasename base) then NONE
          else
            let val p = OS.Path.joinDirFile {dir = dir, file = base}
            in
              if OS.FileSys.access (p, [OS.FileSys.A_READ]) then SOME (Xml.parseFile XmlConfig.default p)
              else NONE
            end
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
      val hasVbaRel = ref false
      val hasActiveXRel = ref false
      val hasExtDataRel = ref false
      val vbaTargetsRev = ref ([] : OpcUri.part_name list)
      fun inspectRel (srcOpt : OpcUri.part_name option, r : Opc.relationship) =
        let val lowType = Ascii.toLower (#relType r)
        in
          if #targetMode r = Opc.External then
            (extRelsRev := (srcOpt, r) :: !extRelsRev;
             if String.isSubstring "externallink" lowType
                orelse String.isSubstring "oleobject" lowType
                orelse String.isSubstring "attachedtemplate" lowType
             then hasExtDataRel := true else ())
          else ();
          (case OoxmlNs.classifyRel (#relType r) of
             SOME (OoxmlNs.RelVbaProject, _) =>
               (hasVbaRel := true;
                case Opc.resolveRelTarget (pkg, srcOpt, r) of
                  SOME pn => vbaTargetsRev := pn :: !vbaTargetsRev
                | NONE => ())
           | SOME (OoxmlNs.RelExternalLink, _) => hasExtDataRel := true
           | _ =>
               (if String.isSubstring "vbaproject" lowType then hasVbaRel := true else ();
                if String.isSubstring "activex" lowType orelse String.isSuffix "/control" lowType then
                  hasActiveXRel := true
                else ()))
        end
      val pkgRels = (Opc.packageRelationships pkg handle Opc.OpcError _ => [])
      val () = List.app (fn r => inspectRel (NONE, r)) pkgRels
      val allParts = Opc.parts pkg
      val () =
        List.app (fn p =>
          if OpcUri.isRelsPart (#name p) then ()
          else
            let val rels = (Opc.partRelationships (pkg, #name p) handle Opc.OpcError _ => [])
            in List.app (fn r => inspectRel (SOME (#name p), r)) rels end) allParts
      val vbaSeen = ref StringSet.empty
      val vbaPartsRev = ref ([] : OpcUri.part_name list)
      fun addVbaPart (pn : OpcUri.part_name) =
        let val k = OpcUri.canonicalKey pn
        in
          if StringSet.member (!vbaSeen, k) then ()
          else (vbaSeen := StringSet.add (!vbaSeen, k); vbaPartsRev := pn :: !vbaPartsRev)
        end
      val () = List.app addVbaPart (List.rev (!vbaTargetsRev))
      val hasMacroCt = ref false
      val () =
        List.app (fn p =>
          let
            val k = OpcUri.canonicalKey (#name p)
            val ct = Ascii.toLower (#contentType p)
          in
            if String.isSubstring "vbaproject" k orelse String.isSubstring "vbaproject" ct then
              addVbaPart (#name p)
            else ();
            if String.isSubstring "macroenabled" ct then hasMacroCt := true else ()
          end) allParts
      val vbaParts = List.rev (!vbaPartsRev)
      val macroStreams =
        List.concat (List.map (fn pn =>
          if not (Opc.hasPart (pkg, pn)) then []
          else
            (let
               val bytes = Opc.readPartBytes (pkg, pn)
             in
               if OpcCfb.isCfb bytes then
                 let
                   val c = OpcCfb.openBytesWith OpcCfb.defaultLimits bytes
                 in
                   (List.map #path (OpcCfb.entries c) before OpcCfb.close c)
                   handle exn => (OpcCfb.close c; raise exn)
                 end
               else []
             end
             handle _ => [])) vbaParts)
      val hasMacros = not (null vbaParts) orelse !hasVbaRel orelse !hasMacroCt
      val hasActiveX =
        !hasActiveXRel
        orelse List.exists (fn p =>
          let val k = OpcUri.canonicalKey (#name p)
              val ct = Ascii.toLower (#contentType p)
          in String.isSubstring "/activex/" k orelse String.isSubstring "activex" ct end) allParts
      val hasExtData =
        !hasExtDataRel
        orelse List.exists (fn p =>
          let val k = OpcUri.canonicalKey (#name p)
          in String.isSubstring "/connections.xml" k
             orelse String.isSubstring "/externallinks/" k
             orelse String.isSubstring "/querytables/" k end) allParts
      val sigs = (Opc.verifySignatures pkg handle _ => [])
    in
      {
        externalRelationships = List.rev (!extRelsRev),
        hasMacros = hasMacros,
        macroStreams = macroStreams,
        hasActiveX = hasActiveX,
        hasExternalDataConnections = hasExtData,
        signatures = sigs
      }
    end

  fun opcErrorToFinding (fallbackPart : OpcUri.part_name option, kind : Opc.error_kind, message : string) : finding =
    case kind of
      Opc.ForbiddenDoctype _ =>
        {tier = TierSecurity, severity = Error, part = fallbackPart, path = NONE, code = "SEC-DOCTYPE", message = message}
    | Opc.SecurityLimitExceeded =>
        {tier = TierSecurity, severity = Error, part = fallbackPart, path = NONE, code = "SEC-LIMIT", message = message}
    | Opc.XmlError _ =>
        {tier = TierOpc, severity = Error, part = fallbackPart, path = NONE, code = "XML-MALFORMED", message = message}
    | Opc.MceError _ =>
        {tier = TierOpc, severity = Error, part = fallbackPart, path = NONE, code = "MCE-ERROR", message = message}
    | _ =>
        {tier = TierOpc, severity = Error, part = fallbackPart, path = NONE, code = "OPC-PART-ERROR", message = message}

  fun validateXmlParts (pkg : Opc.package) : finding list =
    let
      val fsRev = ref ([] : finding list)
      val () =
        List.app (fn pinfo =>
          let val pn = #name pinfo
          in
            if OpcUri.isRelsPart pn orelse not (isXmlMediaType (#contentType pinfo)) then ()
            else
              (let val doc = Opc.readPartXml (pkg, pn)
               in
                 if isSome (#doctype doc) then
                   fsRev := {
                     tier = TierSecurity, severity = Error, part = SOME pn, path = NONE,
                     code = "SEC-DOCTYPE",
                     message = "ISO/IEC 29500-2 section 9.1.4 forbids <!DOCTYPE> in OPC XML part '" ^ OpcUri.toString pn ^ "'"
                   } :: !fsRev
                 else ()
               end
               handle Opc.OpcError {kind, message, ...} =>
                 fsRev := opcErrorToFinding (SOME pn, kind, message) :: !fsRev)
          end) (Opc.parts pkg)
    in List.rev (!fsRev) end

  fun checkWordStyleCycles (pkg : Opc.package, mainPn : OpcUri.part_name,
                            add : severity * OpcUri.part_name option * string * string -> unit) =
    let
      val rels = (Opc.partRelationships (pkg, mainPn) handle Opc.OpcError _ => [])
      val stRelOpt =
        List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelStyles, _) => true | _ => false) rels
    in
      case Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, SOME mainPn, r)) stRelOpt of
        NONE => ()
      | SOME spn =>
          if not (Opc.hasPart (pkg, spn)) then ()
          else
            (let
               val doc = Opc.readPartXml (pkg, spn)
               val parentMap =
                 List.foldl (fn (st, m) =>
                   case (anyAttr (st, "styleId"),
                         Option.mapPartial (fn b => anyAttr (b, "val")) (findLoc (st, "basedOn"))) of
                     (SOME sid, SOME parent) => StringMap.insert (m, sid, parent)
                   | _ => m) StringMap.empty (findLocs (#root doc, "style"))
               val doneSet = ref StringSet.empty
               val reported = ref StringSet.empty
               fun checkCycle (sid, seen) =
                 if StringSet.member (!doneSet, sid) then ()
                 else if StringSet.member (seen, sid) then
                   if not (StringSet.member (!reported, sid)) then
                     (reported := StringSet.add (!reported, sid);
                      add (Error, SOME spn, "WML-STYLE-CYCLE", "cyclic basedOn style inheritance involving '" ^ sid ^ "'"))
                   else ()
                 else
                   (case StringMap.find (parentMap, sid) of
                      NONE => ()
                    | SOME parent => checkCycle (parent, StringSet.add (seen, sid));
                    doneSet := StringSet.add (!doneSet, sid))
             in
               List.app (fn (sid, _) => checkCycle (sid, StringSet.empty)) (StringMap.toList parentMap)
             end
             handle Opc.OpcError _ => ())
    end

  fun validateSemantic (pkg : Opc.package) : finding list =
    let
      val fsRev = ref ([] : finding list)
      fun add (sev, partOpt, code, msg) =
        fsRev := {tier = TierSemantic, severity = sev, part = partOpt, path = NONE, code = code, message = msg} :: !fsRev
      val pkgRels = (Opc.packageRelationships pkg handle Opc.OpcError _ => [])
      val mainRelOpt =
        List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelOfficeDocument, _) => true | _ => false) pkgRels
    in
      case mainRelOpt of
        NONE => List.rev (!fsRev)
      | SOME mRel =>
          (case Opc.resolveRelTarget (pkg, NONE, mRel) of
             NONE => List.rev (!fsRev)
           | SOME mainPn =>
               let val ct = Ascii.toLower (Option.getOpt (Opc.contentTypeOf (pkg, mainPn), ""))
               in
                 ((if String.isSubstring "wordprocessingml" ct orelse String.isSubstring "ms-word." ct then
                    let
                      val doc = Opc.readPartXml (pkg, mainPn)
                      val root = #root doc
                      val () = checkWordStyleCycles (pkg, mainPn, add)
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
                            fun walk (depth : int, e : Xml.element) =
                              if depth <= 0 then ()
                              else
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
                                 List.app (fn ch => walk (depth - 1, ch)) (Xml.childElements e))
                            val () = walk (maxValDepth, body)
                          in () end
                    end
                  else if String.isSubstring "spreadsheetml" ct orelse String.isSubstring "ms-excel." ct then
                    let
                      val wb = OoxmlXlsx.fromPackage pkg
                      val shs = OoxmlXlsx.sheets wb
                      val seenNames = ref StringSet.empty
                      fun hasBadSheetChar s =
                        CharVector.exists (fn c => c = #"[" orelse c = #"]" orelse c = #":" orelse c = #"*"
                                                   orelse c = #"?" orelse c = #"/" orelse c = #"\\") s
                      val () = if null shs then add (Error, SOME mainPn, "SML-NO-SHEETS", "Workbook has zero sheets") else ()
                      val () =
                        List.app (fn sh =>
                          let val low = Ascii.toLower (#name sh)
                          in
                            if String.size (#name sh) = 0 then
                              add (Error, SOME mainPn, "SML-SHEET-NAME-EMPTY", "worksheet name cannot be empty")
                            else ();
                            if StringSet.member (!seenNames, low) then
                              add (Error, SOME mainPn, "SML-DUP-SHEET-NAME", "duplicate worksheet name '" ^ #name sh ^ "'")
                            else seenNames := StringSet.add (!seenNames, low);
                            if String.size (#name sh) > 31 then
                              add (Error, SOME mainPn, "SML-SHEET-NAME-LEN", "worksheet name '" ^ #name sh ^ "' exceeds 31 chars")
                            else ();
                            if hasBadSheetChar (#name sh) then
                              add (Error, SOME mainPn, "SML-SHEET-NAME-CHAR", "worksheet name '" ^ #name sh ^ "' contains forbidden character")
                            else ()
                          end) shs
                    in () end
                  else if String.isSubstring "presentationml" ct orelse String.isSubstring "ms-powerpoint." ct then
                    let
                      val pres = OoxmlPptx.fromPackage pkg
                      val slds = OoxmlPptx.slides pres
                      val seenIds = ref IntSet.empty
                      val () =
                        List.app (fn s =>
                          (if #slideId s < 256 then
                             add (Error, SOME mainPn, "PML-SLIDE-ID-LOW", "p:sldId id " ^ fmtInt (#slideId s) ^ " must be >= 256")
                           else ();
                           if IntSet.member (!seenIds, #slideId s) then
                             add (Error, SOME mainPn, "PML-DUP-SLIDE-ID", "duplicate p:sldId " ^ fmtInt (#slideId s))
                           else seenIds := IntSet.add (!seenIds, #slideId s))) slds
                    in () end
                  else ())
                 handle Opc.OpcError {kind, message, ...} =>
                   fsRev := opcErrorToFinding (SOME mainPn, kind, message) :: !fsRev);
                 List.rev (!fsRev)
               end)
    end

  fun validate (pkg : Opc.package) : report =
    let
      val opcFindings =
        List.map (fn {severity, part, code, message} => {
          tier = TierOpc,
          severity = case severity of Opc.SeverityError => Error | Opc.SeverityWarning => Warning,
          part = part, path = NONE, code = code, message = message
        }) (Opc.validate pkg)
      val xmlFindings = validateXmlParts pkg
      val semFindings = validateSemantic pkg
      (* Deduplicate identical (part, code, message) if main part already failed in validateXmlParts *)
      val seen = ref StringSet.empty
      fun dedupKey (f : finding) =
        Option.getOpt (Option.map OpcUri.canonicalKey (#part f), "") ^ "|" ^ #code f ^ "|" ^ #message f
      val all =
        List.filter (fn f =>
          let val k = dedupKey f
          in
            if StringSet.member (!seen, k) then false
            else (seen := StringSet.add (!seen, k); true)
          end) (opcFindings @ xmlFindings @ semFindings)
      val ok = not (List.exists (fn f => #severity f = Error) all)
    in {valid = ok, findings = all} end

  fun validateWithSchemas (schemas : schema_set) (pkg : Opc.package) : report =
    let
      val baseRep = validate pkg
      val mCfg = OpcMce.defaultConfig (List.map #1 (StringMap.toList (#byTargetNs schemas)))
      val xsdFindingsRev = ref ([] : finding list)
      val () =
        List.app (fn pinfo =>
          let val pn = #name pinfo
          in
            if OpcUri.isRelsPart pn orelse not (isXmlMediaType (#contentType pinfo)) then ()
            else
              (let
                 val doc = Opc.readPartXmlMce mCfg (pkg, pn)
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
                                part = SOME pn, path = SOME (#path err),
                                code = #code err, message = #message err
                              } :: !xsdFindingsRev) (#errors res)
                          end)
                 | NONE => ()
               end
               handle Opc.OpcError {kind = Opc.MceError _, message, ...} =>
                 xsdFindingsRev := {
                   tier = TierXsd, severity = Error, part = SOME pn, path = NONE,
                   code = "MCE-ERROR", message = message
                 } :: !xsdFindingsRev
               | Opc.OpcError {kind, message, ...} =>
                 (* Already reported by validateXmlParts for XML/DOCTYPE errors, record if new *)
                 (case kind of
                    Opc.ForbiddenDoctype _ => ()
                  | Opc.XmlError _ => ()
                  | Opc.SecurityLimitExceeded => ()
                  | _ => xsdFindingsRev := opcErrorToFinding (SOME pn, kind, message) :: !xsdFindingsRev))
          end) (Opc.parts pkg)
      val all = #findings baseRep @ List.rev (!xsdFindingsRev)
      val ok = not (List.exists (fn f => #severity f = Error) all)
    in {valid = ok, findings = all} end
end
