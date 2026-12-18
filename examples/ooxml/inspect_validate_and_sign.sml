(* Example: Inspecting, validating, encrypting (Agile AES-256-CBC/SHA-512),
   and digitally signing (ECDSA-SHA256 XMLDSig + X.509) an OOXML package. *)
structure InspectValidateAndSign =
struct
  fun run () =
    let
      val ed = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph ed (OoxmlDocx.simpleParagraph "Signed & Encrypted OOXML Demo")
      val () = Opc.setCoreProperties (OoxmlDocx.opcEditorOf ed) {
        category = SOME "Demo", contentStatus = NONE, created = SOME DateTime.unixEpochInstant,
        creator = SOME "Rune", description = NONE, identifier = NONE, keywords = SOME "ooxml",
        language = SOME "en-US", lastModifiedBy = SOME "Rune", lastPrinted = NONE,
        modified = SOME DateTime.unixEpochInstant, revision = SOME "1", subject = NONE,
        title = SOME "Signed Document", version = NONE
      }
      val d = IntInf.fromInt 20261213
      val key = OpcSig.PrivEc {curve = Ec.P256, d = d, pub = Ec.publicFromScalar Ec.P256 d}
      val certDer = OpcSig.makeSelfSignedCertDer {subjectCn = "Rune Example Signer", privateKey = key}
      val () = Opc.signEditor (OoxmlDocx.opcEditorOf ed) {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = key,
        certificateDer = certDer, signingTime = SOME DateTime.unixEpochInstant
      }
      val signedBytes = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlDocx.closeEditor ed

      val encBytes = OpcCrypto.encryptBytes {
        scheme = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 50},
        rngSeed = SOME 0w42
      } {packageBytes = signedBytes, password = "rune-password"}
      val pkg = Opc.openEncryptedBytes Opc.defaultReadOptions {data = encBytes, password = "rune-password"}
      val rep = OoxmlValidate.validate pkg
      val sum = Ooxml.summarize pkg
      val sigs = Opc.verifySignatures pkg
      val sigOk = case sigs of [{status = OpcSig.Valid, ...}] => true | _ => false
      val () = Opc.close pkg
    in
      if #valid rep andalso #signed sum andalso sigOk then
        print ("OK inspect_validate_and_sign: " ^ Ooxml.kindName (#kind sum) ^ " valid+signed+encrypted\n")
      else (print "FAIL inspect_validate_and_sign\n"; Posix.Process.exit 0w1)
    end
end

val () = InspectValidateAndSign.run ()
