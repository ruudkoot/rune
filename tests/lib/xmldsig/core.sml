(* libraries: test/unit binary calendar xml crypto pki *)
(* Unit tests for shared lib/xmldsig: RSA PKCS#1 v1.5, ECDSA P-256/P-384,
   X.509 DER roundtrip, W3C XMLDSig 1.1 element verification, and ETSI
   XAdES-BES QualifyingProperties (docs/plans/lib/odf.md, M1). *)
structure XmlDsigTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testEcdsaAndXades () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "xmldsig-core-test")
      val kp = Ec.generateKey rng Ec.P256
      val key = PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp}
      val certDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune Test Signer", privateKey = key}
      val certInfo = XmlDsig.parseCertDer certDer
      val now = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2026-12-14T00:00:00Z"
      val (xadesObj, spId) = XmlDsig.buildXadesObject {
        signatureId = "sig1", signingTime = now, certificateDer = certDer, digestAlg = PkiAlg.Sha256
      }
      val ds = XmlBuild.ns {prefix = NONE, uri = XmlDsig.nsDs}
      val payload = Byte.stringToBytes "<office:document-content/>"
      val pDig = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256, payload))
      val xadesInh = [(NONE, XmlDsig.nsDs)]
      val spElem =
        case Xml.findChild (xadesObj, {uri = SOME XmlDsig.nsXades, localName = "QualifyingProperties"}) of
          SOME qp => Option.valOf (Xml.findChild (qp, {uri = SOME XmlDsig.nsXades, localName = "SignedProperties"}))
        | NONE => raise Fail "missing QP"
      val spInh = (SOME "xades", XmlDsig.nsXades) :: (SOME "ds", XmlDsig.nsDs) :: xadesInh
      val spDig = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256,
        Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, spInh) spElem)))
      val siEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "content.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ],
          #node ds "Reference" [XmlBuild.attr ("URI", "#" ^ spId)] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt spDig]
          ]
        ]
      val siBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, xadesInh) siEl)
      val sigB64 = Base64.encode (XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, key, siBytes))
      val sigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "sig1")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          #node ds "KeyInfo" [] [#node ds "X509Data" [] [#node ds "X509Certificate" [] [XmlBuild.txt (Base64.encode certDer)]]],
          Xml.Element xadesObj
        ]
      val resOk = XmlDsig.verifySignatureElement {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "content.xml" => SOME payload | _ => NONE,
        customTransforms = []
      }
      val resBad = XmlDsig.verifySignatureElement {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "content.xml" => SOME (Byte.stringToBytes "<tampered/>") | _ => NONE,
        customTransforms = []
      }

      (* Bug #9 regression: RSA PKCS#1 v1.5 signing/verification + XAdES cert-mismatch rejection *)
      val rsaKey = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537})
      val rsaCertDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "RSA Signer", privateKey = rsaKey}
      val rsaSig = XmlDsig.signBytes (PkiAlg.RsaPkcs1 PkiAlg.Sha256, rsaKey, payload)
      val rsaOk = XmlDsig.verifyBytes (PkiAlg.RsaPkcs1 PkiAlg.Sha256, PkiKey.publicOf rsaKey, payload, rsaSig)
      val (xadesWrongCert, _) = XmlDsig.buildXadesObject {
        signatureId = "sig2", signingTime = now, certificateDer = rsaCertDer, digestAlg = PkiAlg.Sha256
      }
      val badXadesSigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "sig2")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          #node ds "KeyInfo" [] [#node ds "X509Data" [] [#node ds "X509Certificate" [] [XmlBuild.txt (Base64.encode certDer)]]],
          Xml.Element xadesWrongCert
        ]
      val resWrongXades = XmlDsig.verifySignatureElement {
        sigElem = badXadesSigEl, inheritedNs = [],
        resolveUri = fn "content.xml" => SOME payload | _ => NONE,
        customTransforms = []
      }
      val clsKey = XmlDsig.classifyError "unsupported PKCS#8 PEM key"
      val clsRef = XmlDsig.classifyError "missing URI reference"
      val fmtKey = XmlDsig.formatError clsKey
      val errCaught =
        (raise XmlDsig.XmlDsigError {kind = XmlDsig.ErrMalformedDer, code = "XMLDSIG-DER", message = "bad der"}; false)
        handle XmlDsig.XmlDsigError {kind = XmlDsig.ErrMalformedDer, ...} => true
    in
      check "cert subject parsed" (String.isSubstring "CN=Rune Test Signer" (PkiName.toRfc4514 (#subject certInfo)));
      check "ECDSA+XAdES valid" (#status resOk = XmlDsig.Valid);
      check "XAdES signingTime extracted" (isSome (#signingTime resOk) andalso isSome (#xades resOk));
      check "tampered content detected" (case #status resBad of XmlDsig.DigestMismatch {reference = "content.xml"} => true | _ => false);
      check "RSA PKCS#1 v1.5 sign/verify roundtrip" rsaOk;
      check "XAdES CertDigest mismatch rejected" (#status resWrongXades <> XmlDsig.Valid);
      check "XmlDsig structured error classify/format"
        (#kind clsKey = XmlDsig.ErrMalformedKey andalso #kind clsRef = XmlDsig.ErrReference
         andalso String.isPrefix "[XMLDSIG-KEY/MalformedKey]" fmtKey andalso errCaught)
    end

  val tests =
    Test.describe "xmldsig/core" [Test.it "ecdsa-and-xades" testEcdsaAndXades]
end

structure XmlDsigTestsMain = Main (struct val name = "xmldsig/core" val tests = XmlDsigTests.tests end)
val () = XmlDsigTestsMain.main ()
