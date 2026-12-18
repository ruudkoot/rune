(* Example: Create an ODF 1.3 document, sign with XMLDSig + ETSI XAdES-BES,
   encrypt an ODF 1.4 AEAD copy, and validate with OdfValidate (incl. pure-SML
   lib/relaxng schema validation). *)
structure InspectValidateAndSign =
struct
  fun main () =
    let
      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.appendHeading ed {level = 1, text = "Signed OASIS ODF 1.3 Report", styleName = NONE}
      val () = OdfOdt.appendParagraph ed {text = "Verified by pure-SML XMLDSig/XAdES and lib/relaxng.", styleName = NONE}
      val d = IntInf.fromInt 314159265
      val key = XmlDsig.PrivEc {curve = Ec.P256, d = d, pub = Ec.publicFromScalar Ec.P256 d}
      val cert = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune Example Signer", privateKey = key}
      val () = OdfPackage.signEditor (OdfOdt.packageEditor ed) {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = key, certificateDer = cert,
        signingTime = NONE, includeXades = true
      }
      val bytes = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed

      val pkg = OdfPackage.openBytes bytes
      val sum = Odf.summarize pkg
      val rep = OdfValidate.validate pkg
      val sec = OdfValidate.auditSecurity pkg
      val () = OdfPackage.close pkg
    in
      print ("kind=" ^ OdfNs.mimeTypeOf (#kind sum) ^
             " valid=" ^ Bool.toString (#valid rep) ^
             " sigs=" ^ Int.toString (length (#signatures sec)) ^ "\n")
    end
end
val () = InspectValidateAndSign.main ()
