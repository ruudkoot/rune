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

  val maxWalkDepth = 512

  fun hasDrivePrefix (seg : string) : bool =
    String.size seg >= 2
    andalso String.sub (seg, 1) = #":"
    andalso Ascii.isAlpha (String.sub (seg, 0))

  fun hasEncodedDanger (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i + 2 >= n then false
        else if String.sub (s, i) = #"%" then
          let
            val c1 = Ascii.toLowerChar (String.sub (s, i + 1))
            val c2 = Ascii.toLowerChar (String.sub (s, i + 2))
          in
            if (c1 = #"2" andalso c2 = #"f")
               orelse (c1 = #"5" andalso c2 = #"c")
               orelse (c1 = #"0" andalso c2 = #"0") then true
            else lp (i + 1)
          end
        else lp (i + 1)
    in lp 0 end

  fun decodePercentSafe (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (s, i) = #"%" andalso i + 2 < n then
          case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
            (SOME hi, SOME lo) => lp (i + 3, String.str (Char.chr (hi * 16 + lo)) :: acc)
          | _ => lp (i + 1, "%" :: acc)
        else lp (i + 1, String.str (String.sub (s, i)) :: acc)
    in lp (0, []) end

  fun hasControlOrBackslash (s : string) : bool =
    CharVector.exists (fn c =>
      let val b = Char.ord c
      in b < 32 orelse b = 127 orelse c = #"\\" end) s

  fun hasTraversalSegment (s : string) : bool =
    List.exists (fn seg => seg = ".." orelse hasDrivePrefix seg) (String.fields (fn c => c = #"/") s)

  fun hasSchemePrefix (low : string) : bool =
    let
      val n = String.size low
      fun lp i =
        if i >= n then false
        else
          let val c = String.sub (low, i)
          in
            if c = #":" then i > 1
            else if Char.isAlphaNum c orelse c = #"+" orelse c = #"-" orelse c = #"." then lp (i + 1)
            else false
          end
    in
      n > 2 andalso Ascii.isAlpha (String.sub (low, 0)) andalso lp 1
    end

  fun isTraversalHref (raw : string) : bool =
    let
      val t = Ascii.trim raw
      val n = String.size t
    in
      if n = 0 then false
      else if hasControlOrBackslash t then true
      else if String.sub (t, 0) = #"#" then false
      else if String.sub (t, 0) = #"/" andalso not (String.isPrefix "//" t) then true
      else if hasEncodedDanger t then true
      else if hasTraversalSegment t orelse hasTraversalSegment (decodePercentSafe t) then true
      else false
    end

  fun isExternalLinkHref (raw : string) : bool =
    let
      val t = Ascii.trim raw
      val low = Ascii.toLower t
    in
      String.isPrefix "http://" low
      orelse String.isPrefix "https://" low
      orelse String.isPrefix "ftp://" low
      orelse String.isPrefix "ftps://" low
      orelse String.isPrefix "file:" low
      orelse String.isPrefix "smb://" low
      orelse String.isPrefix "dav://" low
      orelse String.isPrefix "davs://" low
      orelse String.isPrefix "ldap://" low
      orelse String.isPrefix "ldaps://" low
      orelse String.isPrefix "gopher://" low
      orelse String.isPrefix "javascript:" low
      orelse String.isPrefix "vbscript:" low
      orelse String.isPrefix "data:" low
      orelse String.isPrefix "vnd.sun.star.script:" low
      orelse String.isPrefix "//" t
      orelse String.isPrefix "\\\\" t
      orelse (hasSchemePrefix low andalso not (String.isPrefix "mailto:" low))
    end

  fun collectXmlEntries (pkg : OdfPackage.package) : string list =
    let
      val seen = ref StringSet.empty
      val accRev = ref ([] : string list)
      fun addIfPresent (p : string) =
        let val k = Ascii.toLower p
        in
          if StringSet.member (!seen, k) then ()
          else if OdfPackage.hasEntry (pkg, p) then
            (seen := StringSet.add (!seen, k); accRev := p :: !accRev)
          else ()
        end
      val () = addIfPresent "content.xml"
      val () = addIfPresent "styles.xml"
      val () = addIfPresent "meta.xml"
      val () =
        List.app (fn p =>
          let val low = Ascii.toLower p
          in
            if String.isSuffix ".xml" low andalso not (String.isPrefix "meta-inf/" low) then
              addIfPresent p
            else ()
          end) (OdfPackage.listEntries pkg)
    in
      List.rev (!accRev)
    end

  fun walkXmlElements (root : Xml.element, f : Xml.element -> unit) : unit =
    let
      fun lp (depth : int, el : Xml.element) =
        if depth >= maxWalkDepth then ()
        else (f el; List.app (fn ch => lp (depth + 1, ch)) (Xml.childElements el))
    in lp (0, root) end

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

      val pkgMime = OdfPackage.mimeType pkg
      val () =
        if pkgMime = "" then
          add (mkDiag (Error, "ODF-PKG-MIMETYPE-EMPTY", SOME "mimetype", "Root ODF MIME type is empty"))
        else ()

      (* Tier 1b: Manifest consistency (every non-directory manifest entry exists in package) *)
      val mfEntries = OdfPackage.manifestEntries pkg
      val rootMfOpt = List.find (fn e => #fullPath e = "/") mfEntries
      val () =
        case rootMfOpt of
          NONE =>
            add (mkDiag (Error, "ODF-MF-ROOT", SOME "META-INF/manifest.xml", "Missing root '/' file-entry in manifest"))
        | SOME rootMf =>
            if not (OdfPackage.isFlatXml pkg) andalso pkgMime <> "" andalso #mediaType rootMf <> ""
               andalso #mediaType rootMf <> pkgMime then
              add (mkDiag (Error, "ODF-MF-MIMETYPE-MISMATCH", SOME "META-INF/manifest.xml",
                "Root '/' manifest media-type '" ^ #mediaType rootMf ^ "' does not match mimetype '" ^ pkgMime ^ "'"))
            else ()

      val () =
        List.app (fn e =>
          let val p = #fullPath e
          in
            if p <> "/" andalso not (String.isSuffix "/" p) andalso not (OdfPackage.hasEntry (pkg, p)) then
              add (mkDiag (Error, "ODF-MF-MISSING", SOME p, "Manifest entry '" ^ p ^ "' is missing from archive"))
            else ()
          end) mfEntries

      fun checkHrefsInDoc (entryPath : string, doc : Xml.document) =
        walkXmlElements (#root doc, fn el =>
          case Xml.attrValQ (el, {uri = SOME OdfNs.nsXlink, localName = "href"}) of
            NONE => ()
          | SOME href =>
              if isTraversalHref href then
                add (mkDiag (Error, "ODF-SEC-XLINK-TRAVERSAL", SOME entryPath,
                  "Unsafe xlink:href path traversal or control characters: '" ^ href ^ "'"))
              else if String.isPrefix "file:" (Ascii.toLower (Ascii.trim href)) then
                add (mkDiag (Warning, "ODF-SEC-FILE-URI", SOME entryPath,
                  "Local file: URI in xlink:href: '" ^ href ^ "'"))
              else ())

      (* Tier 1c: content.xml, styles.xml, meta.xml, and embedded XML well-formedness & href hygiene *)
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
             val () = checkHrefsInDoc ("content.xml", cDoc)
           in () end
           handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} =>
             add (mkDiag (Info, "ODF-ENCRYPTED", SOME "content.xml", "content.xml is encrypted; supply password to validate body"))
                | OdfPackage.OdfError {message, ...} =>
             add (mkDiag (Error, "ODF-CONTENT-XML", SOME "content.xml", message)))

      val () =
        List.app (fn entryPath =>
          if entryPath = "content.xml" then ()
          else
            (let val doc = OdfPackage.readEntryXml (pkg, entryPath)
             in checkHrefsInDoc (entryPath, doc) end
             handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} => ()
                  | OdfPackage.OdfError {message, ...} =>
                      if entryPath = "styles.xml" orelse entryPath = "meta.xml" then
                        add (mkDiag (Error, "ODF-PART-XML", SOME entryPath, message))
                      else ()))
          (collectXmlEntries pkg)

      (* Tier 1d: Verify any XMLDSig/XAdES document signatures *)
      val sigs =
        (OdfPackage.verifySignatures pkg)
        handle OdfPackage.OdfError {message, ...} =>
          (add (mkDiag (Error, "ODF-SIG-READ", SOME OdfSig.documentSignaturesPath, message)); [])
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
      val macroSigLow = Ascii.toLower OdfSig.macroSignaturesPath
      val macroSeen = ref StringSet.empty
      val macroRev = ref ([] : string list)
      fun addMacro (s : string) =
        if StringSet.member (!macroSeen, s) then ()
        else (macroSeen := StringSet.add (!macroSeen, s); macroRev := s :: !macroRev)

      val () =
        List.app (fn p =>
          let val low = Ascii.toLower p
          in
            if String.isPrefix "basic/" low
               orelse String.isPrefix "scripts/" low
               orelse String.isPrefix "dialogs/" low
               orelse low = macroSigLow then
              addMacro p
            else ()
          end) entries

      val linkSeen = ref StringSet.empty
      val extLinksRev = ref ([] : string list)
      fun addLink (s : string) =
        if StringSet.member (!linkSeen, s) then ()
        else (linkSeen := StringSet.add (!linkSeen, s); extLinksRev := s :: !extLinksRev)

      fun scanXmlEntry (entryPath : string) =
        (let
           val doc = OdfPackage.readEntryXml (pkg, entryPath)
         in
           walkXmlElements (#root doc, fn el =>
             let
               val uri = Option.getOpt (#uri (#name el), "")
               val loc = #localName (#name el)
             in
               if uri = OdfNs.nsScript andalso loc = "event-listener" then
                 addMacro (entryPath ^ "#script:event-listener")
               else if uri = OdfNs.nsOffice andalso loc = "script" then
                 addMacro (entryPath ^ "#office:script")
               else ();
               case Xml.attrValQ (el, {uri = SOME OdfNs.nsXlink, localName = "href"}) of
                 SOME href =>
                   let val low = Ascii.toLower (Ascii.trim href)
                   in
                     if String.isPrefix "vnd.sun.star.script:" low then
                       addMacro (entryPath ^ "#vnd.sun.star.script")
                     else ();
                     if isExternalLinkHref href then addLink href else ()
                   end
               | NONE => ()
             end)
         end
         handle _ => ())

      val () = List.app scanXmlEntry (collectXmlEntries pkg)
      val sigs = (OdfPackage.verifySignatures pkg) handle _ => []
      val macros = List.rev (!macroRev)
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
