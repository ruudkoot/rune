(* Three-tier OOXML validator:
   (1) OPC/MCE/security audit (XXE, external links, macros, signatures),
   (2) Office semantic constraint checker (matching Microsoft OpenXmlValidator),
   (3) Full ISO/IEC 29500-1/2/4 XSD schema validation via `lib/xsd`.

   Area: Data formats *)
signature OOXML_VALIDATE =
sig
  (* Which validation tier reported a finding. *)
  datatype tier = TierOpc | TierSemantic | TierXsd | TierSecurity

  (* Finding severity level. *)
  datatype severity = Error | Warning | Info

  (* One structured validation finding. *)
  type finding = {
    tier : tier,
    severity : severity,
    part : OpcUri.part_name option,
    path : string option,
    code : string,
    message : string
  }

  (* Aggregated validation report (`valid = true` iff zero `Error` findings). *)
  type report = {
    valid : bool,
    findings : finding list
  }

  (* Security audit summary for untrusted OOXML packages. *)
  type security_audit = {
    externalRelationships : (OpcUri.part_name option * Opc.relationship) list,
    hasMacros : bool,
    macroStreams : string list,
    hasActiveX : bool,
    hasExternalDataConnections : bool,
    signatures : OpcSig.verify_report list
  }

  (* Compiled ISO/IEC 29500 XSD schema bundle loaded via `lib/xsd`. *)
  type schema_set

  (* `loadSchemaDir dir` loads and compiles official ECMA-376 / ISO/IEC 29500 `.xsd`
     files from `dir` using `lib/xsd` (`Xsd.withXsdVersion1_0 true`). *)
  val loadSchemaDir : string -> schema_set

  (* `validate pkg` runs Tier 1 (OPC) + Tier 2 (Office semantic rules) validation. *)
  val validate : Opc.package -> report

  (* `validateWithSchemas schemas pkg` runs all three tiers including MCE-preprocessed
     ISO/IEC 29500 XSD validation via `lib/xsd`. *)
  val validateWithSchemas : schema_set -> Opc.package -> report

  (* `auditSecurity pkg` inspects external links, VBA macro streams (via `OpcCfb`),
     ActiveX controls, external data connections, and XMLDSig signatures. *)
  val auditSecurity : Opc.package -> security_audit
end
