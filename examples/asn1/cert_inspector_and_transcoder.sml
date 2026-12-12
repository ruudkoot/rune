(* Standalone RuneOnly example: compile an RFC 5280 certificate .asn schema,
   build & encode a DER/PEM certificate, inspect via Value Notation, and
   transcode across DER, UPER, COER, XER (lib/xml), and JER (lib/json). *)
structure CertInspectorAndTranscoder =
struct
  val certSchema =
    "MiniPKIX DEFINITIONS EXPLICIT TAGS ::= BEGIN\n" ^
    "  Certificate ::= SEQUENCE {\n" ^
    "    tbsCertificate     TBSCertificate,\n" ^
    "    signatureAlgorithm OBJECT IDENTIFIER,\n" ^
    "    signatureValue     BIT STRING\n" ^
    "  }\n" ^
    "  TBSCertificate ::= SEQUENCE {\n" ^
    "    version      [0] EXPLICIT INTEGER { v1(0), v2(1), v3(2) } DEFAULT v1,\n" ^
    "    serialNumber INTEGER,\n" ^
    "    subject      PrintableString,\n" ^
    "    notBefore    UTCTime,\n" ^
    "    notAfter     UTCTime\n" ^
    "  }\n" ^
    "END\n"

  fun main () =
    let
      val schema = Asn1Schema.compileString Asn1Config.der certSchema
      val tgt = {schema = schema, typeName = "Certificate"}
      val t0 = DateTime.instantFromUtcPlain
                 (DateTime.makePlain (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, TimeOfDay.midnight))
      val t1 = DateTime.instantFromUtcPlain
                 (DateTime.makePlain (CivilDate.fromYmd {year = 2027, month = 1, day = 1}, TimeOfDay.midnight))
      val cert = Asn1Codec.VSequence {
        fields = [
          ("tbsCertificate", Asn1Codec.VSequence {
            fields = [
              ("version", Asn1Codec.VInt (IntInf.fromInt 2)),
              ("serialNumber", Asn1Codec.VInt (IntInf.fromInt 20261212)),
              ("subject", Asn1Codec.VString "CN=rune.example"),
              ("notBefore", Asn1Codec.VUtcTime (Asn1Time.utcTimeFromInstant t0)),
              ("notAfter", Asn1Codec.VUtcTime (Asn1Time.utcTimeFromInstant t1))
            ],
            unknownExtensions = []}),
          ("signatureAlgorithm", Asn1Codec.VOid (Asn1Oid.parse "1.2.840.113549.1.1.11")),
          ("signatureValue", Asn1Codec.VBitString {bytes = valOf (Hex.decodeBytes "A1B2C3D4"), unusedBits = 0})
        ],
        unknownExtensions = []
      }
      val der = Asn1Codec.encodeDer tgt cert
      val pem = Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = der}
      val uper = Asn1Codec.transcode {target = tgt, from = Asn1Config.der, to = Asn1Config.forRule Asn1Config.Uper, bytes = der}
      val coer = Asn1Codec.transcode {target = tgt, from = Asn1Config.der, to = Asn1Config.forRule Asn1Config.Coer, bytes = der}
      val jer = Json.encode (Asn1Codec.toJson tgt cert)
      val xer = Xml.toString (Asn1Codec.toCanonicalXml tgt cert)
      val back = Asn1Codec.decodeDer tgt (Asn1Codec.transcode {
        target = tgt, from = Asn1Config.forRule Asn1Config.Uper, to = Asn1Config.der, bytes = uper})
    in
      if Asn1Codec.equal (back, cert) andalso Word8Vector.length uper < Word8Vector.length der
         andalso String.isSubstring "-----BEGIN CERTIFICATE-----" pem
         andalso String.isSubstring "CN=rune.example" jer
         andalso String.isSubstring "<Certificate>" xer
      then
        print ("OK cert_inspector_and_transcoder: der=" ^ Int.toString (Word8Vector.length der)
               ^ " uper=" ^ Int.toString (Word8Vector.length uper)
               ^ " coer=" ^ Int.toString (Word8Vector.length coer) ^ "\n")
      else (print "FAIL cert_inspector_and_transcoder\n"; OS.Process.exit OS.Process.failure)
    end
end

val () = CertInspectorAndTranscoder.main ()
