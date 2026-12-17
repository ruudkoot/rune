(* Three-tier OASIS ODF validator:
   - Tier 1: Package (`mimetype` offset 30, `META-INF/manifest.xml`, encryption, XMLDSig/XAdES)
   - Tier 2: Semantic & security audit (external `xlink:href` links, StarBasic/Python macros, event listeners)
   - Tier 3: Direct pure-SML OASIS ODF RELAX NG schema validation via `lib/relaxng` (`RelaxNg.schema`)

   Area: Data formats *)
signature ODF_VALIDATE =
sig
  (* Diagnostic severity. *)
  datatype severity = Error | Warning | Info

  (* One validation diagnostic. *)
  type diagnostic = {
    severity : severity,
    code : string,
    entry : string option,
    message : string
  }

  (* Full validation report. *)
  type report = {
    valid : bool,
    diagnostics : diagnostic list
  }

  (* Security audit summary of an ODF package. *)
  type security_audit = {
    isEncrypted : bool,
    hasMacros : bool,
    macroEntries : string list,
    externalLinks : string list,
    signatures : XmlDsig.verify_result list
  }

  (* `validate pkg` runs Tier 1 (package/manifest/signatures) and Tier 2 (semantic) validation on `pkg`. *)
  val validate : OdfPackage.package -> report

  (* `validateWithRelaxNg {contentSchema, manifestSchema} pkg` runs Tiers 1 & 2
     plus Tier 3 direct pure-SML RELAX NG schema validation via `lib/relaxng`. *)
  val validateWithRelaxNg : {
    contentSchema : RelaxNg.schema option,
    manifestSchema : RelaxNg.schema option
  } -> OdfPackage.package -> report

  (* `auditSecurity pkg` inspects encryption, embedded `Basic/`/`Scripts/` macros, external `xlink:href` links, and XMLDSig/XAdES signatures. *)
  val auditSecurity : OdfPackage.package -> security_audit
end
