(* OASIS ODF Part 2 sections 3.5 and 5 Digital Signatures
   (`META-INF/documentsignatures.xml` and `META-INF/macrosignatures.xml`)
   with ETSI XAdES-BES over `lib/xmldsig`.

   Area: Data formats *)
signature ODF_SIG =
sig
  (* Standard path of document signatures (`"META-INF/documentsignatures.xml"`).

     Example: `documentSignaturesPath = "META-INF/documentsignatures.xml"` *)
  val documentSignaturesPath : string

  (* Standard path of macro signatures (`"META-INF/macrosignatures.xml"`).

     Example: `macroSignaturesPath = "META-INF/macrosignatures.xml"` *)
  val macroSignaturesPath : string

  (* `parseAndVerify {sigDoc, readEntry}` verifies every `<ds:Signature>` inside
     an ODF `<document-signatures>` document against `readEntry`. *)
  val parseAndVerify : {
    sigDoc : Xml.document,
    readEntry : string -> Word8Vector.vector option
  } -> XmlDsig.verify_result list

  (* `createDocumentSignatures spec` builds a compliant ODF Part 2
     `<document-signatures>` XML document with optional ETSI XAdES-BES. *)
  val createDocumentSignatures : {
    version : OdfNs.odf_version,
    algorithm : XmlDsig.sig_alg,
    privateKey : XmlDsig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    includeXades : bool,
    entries : (string * Word8Vector.vector) list
  } -> Xml.document
end
