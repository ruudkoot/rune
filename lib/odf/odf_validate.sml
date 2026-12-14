(* Three-tier ODF validator (Package + Semantic/Security + direct pure-SML
   lib/relaxng RELAX NG schema validation) (docs/plans/lib/odf.md, M10 & D6).

   Implements: ODF_VALIDATE *)
structure OdfValidate :> ODF_VALIDATE =
struct
  datatype severity = Error | Warning | Info

  type diagnostic = {
    severity : severity,
    code : string,
    entry : string option,
    message : string
  }

  type report = {
    valid : bool,
    diagnostics : diagnostic list
  }

  type security_audit = {
    isEncrypted : bool,
    hasMacros : bool,
    macroEntries : string list,
    externalLinks : string list,
    signatures : XmlDsig.verify_result list
  }

  fun mkDiag (sev, code, entry, msg) : diagnostic =
    {severity = sev, code = code, entry = entry, message = msg}

  fun validateCore (pkg : OdfPackage.package) : diagnostic list =
    let
      val diags = ref ([] : diagnostic list)
      fun add d = diags := d :: !diags

      (* Tier 1a: Entry-0 mimetype byte-offset-30 check (for ZIP packages) *)
      val () =
        if not (OdfPackage.isFlatXml pkg) andalso not (OdfPackage.mimetypeOffset30Ok pkg) then
          add (mkDiag (Error, "ODF-PKG-MIMETYPE", SOME "mimetype",
            "Entry 0 must be uncompressed 'mimetype' at byte offset 30 with zero extra fields and no Data Descriptor"))
        else ()

      val () =
        if OdfPackage.mimeType pkg = "" then
          add (mkDiag (Error, "ODF-PKG-MIMETYPE-EMPTY", SOME "mimetype", "Root ODF MIME type is empty"))
        else ()

      (* Tier 1b: Manifest consistency (every non-directory manifest entry exists in package) *)
      val mfEntries = OdfPackage.manifestEntries pkg
      val hasRootMf = List.exists (fn e => #fullPath e = "/") mfEntries
      val () =
        if not hasRootMf then
          add (mkDiag (Error, "ODF-MF-ROOT", SOME "META-INF/manifest.xml", "Missing root '/' file-entry in manifest"))
        else ()

      val () =
        List.app (fn e =>
          let val p = #fullPath e
          in
            if p <> "/" andalso not (String.isSuffix "/" p) andalso not (OdfPackage.hasEntry (pkg, p)) then
              add (mkDiag (Error, "ODF-MF-MISSING", SOME p, "Manifest entry '" ^ p ^ "' is missing from archive"))
            else ()
          end) mfEntries

      (* Tier 1c: content.xml presence & well-formedness *)
      val () =
        if not (OdfPackage.hasEntry (pkg, "content.xml")) then
          add (mkDiag (Error, "ODF-CONTENT-MISSING", SOME "content.xml", "Package is missing content.xml"))
        else
          (let
             val cDoc = OdfPackage.readEntryXml (pkg, "content.xml")
             val root = #root cDoc
             val loc = #localName (#name root)
             val () =
               if #uri (#name root) = SOME OdfNs.nsOffice andalso (loc = "document-content" orelse loc = "document") then ()
               else add (mkDiag (Error, "ODF-CONTENT-ROOT", SOME "content.xml", "Unexpected root element <" ^ loc ^ "> in content.xml"))
             val () =
               case Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
                 SOME _ => ()
               | NONE => add (mkDiag (Error, "ODF-CONTENT-BODY", SOME "content.xml", "Missing <office:body> in content.xml"))
           in () end
           handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} =>
             add (mkDiag (Info, "ODF-ENCRYPTED", SOME "content.xml", "content.xml is encrypted; supply password to validate body"))
                | OdfPackage.OdfError {message, ...} =>
             add (mkDiag (Error, "ODF-CONTENT-XML", SOME "content.xml", message)))

      (* Tier 1d: Verify any XMLDSig/XAdES document signatures *)
      val sigs = OdfPackage.verifySignatures pkg
      val () =
        List.app (fn sr =>
          case #status sr of
            XmlDsig.Valid => ()
          | XmlDsig.DigestMismatch {reference} =>
              add (mkDiag (Error, "ODF-SIG-DIGEST", SOME OdfSig.documentSignaturesPath,
                "Signature digest mismatch on reference '" ^ reference ^ "'"))
          | XmlDsig.SignatureInvalid msg =>
              add (mkDiag (Error, "ODF-SIG-INVALID", SOME OdfSig.documentSignaturesPath, msg))
          | XmlDsig.UnsupportedAlgorithm a =>
              add (mkDiag (Warning, "ODF-SIG-ALG", SOME OdfSig.documentSignaturesPath, "Unsupported algorithm: " ^ a))
          | XmlDsig.MalformedSignature msg =>
              add (mkDiag (Error, "ODF-SIG-MALFORMED", SOME OdfSig.documentSignaturesPath, msg))) sigs
    in
      List.rev (!diags)
    end

  fun validate (pkg : OdfPackage.package) : report =
    let
      val ds = validateCore pkg
      val ok = not (List.exists (fn d => #severity d = Error) ds)
    in {valid = ok, diagnostics = ds} end

  fun validateWithRelaxNg {contentSchema : RelaxNg.schema option, manifestSchema : RelaxNg.schema option}
                          (pkg : OdfPackage.package) : report =
    let
      val baseDiags = validateCore pkg
      val rngDiags = ref ([] : diagnostic list)
      fun checkPart (schemaOpt, entryPath) =
        case schemaOpt of
          NONE => ()
        | SOME sch =>
            if OdfPackage.hasEntry (pkg, entryPath) then
              (let
                 val doc = OdfPackage.readEntryXml (pkg, entryPath)
                 val vr = RelaxNg.validateDocument sch doc
               in
                 List.app (fn e =>
                   rngDiags := mkDiag (Error, "ODF-RNG-" ^ #code e, SOME entryPath, RelaxNg.formatError e) :: !rngDiags)
                   (#errors vr)
               end
               handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} => ()
                    | OdfPackage.OdfError {message, ...} =>
                        rngDiags := mkDiag (Error, "ODF-RNG-READ", SOME entryPath, message) :: !rngDiags)
            else ()
      val () = checkPart (contentSchema, "content.xml")
      val () = checkPart (manifestSchema, "META-INF/manifest.xml")
      val all = baseDiags @ List.rev (!rngDiags)
    in
      {valid = not (List.exists (fn d => #severity d = Error) all), diagnostics = all}
    end

  fun auditSecurity (pkg : OdfPackage.package) : security_audit =
    let
      val entries = OdfPackage.listEntries pkg
      val macros =
        List.filter (fn p =>
          String.isPrefix "Basic/" p orelse String.isPrefix "Scripts/" p
          orelse String.isPrefix "Dialogs/" p orelse p = OdfSig.macroSignaturesPath) entries
      val extLinksRev = ref ([] : string list)
      fun scanLinks (entryPath : string) =
        if not (OdfPackage.hasEntry (pkg, entryPath)) then ()
        else
          (let
             val doc = OdfPackage.readEntryXml (pkg, entryPath)
             fun walk (el : Xml.element) =
               (case Xml.attrValQ (el, {uri = SOME OdfNs.nsXlink, localName = "href"}) of
                  SOME href =>
                    if String.isPrefix "http://" href orelse String.isPrefix "https://" href
                       orelse String.isPrefix "ftp://" href orelse String.isPrefix "file://" href then
                      extLinksRev := href :: !extLinksRev
                    else ()
                | NONE => ();
                List.app walk (Xml.childElements el))
           in walk (#root doc) end
           handle _ => ())
      val () = scanLinks "content.xml"
      val () = scanLinks "styles.xml"
      val sigs = (OdfPackage.verifySignatures pkg) handle _ => []
    in
      {
        isEncrypted = OdfPackage.isEncrypted pkg,
        hasMacros = not (null macros),
        macroEntries = macros,
        externalLinks = List.rev (!extLinksRev),
        signatures = sigs
      }
    end
end
