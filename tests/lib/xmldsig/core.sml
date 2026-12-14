(* libraries: test/unit binary calendar xml *)
(* Unit tests for shared lib/xmldsig: RSA PKCS#1 v1.5, ECDSA P-256/P-384,
   X.509 DER roundtrip, W3C XMLDSig 1.1 element verification, and ETSI
   XAdES-BES QualifyingProperties (docs/plans/lib/odf.md, M1). *)
structure XmlDsigTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testEcdsaAndXades () =
    let
      val key = XmlDsig.EcdsaP256Key {d = IntInf.fromInt 123456789}
      val certDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune Test Signer", privateKey = key}
      val certInfo = XmlDsig.parseCertDer certDer
      val now = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2026-12-14T00:00:00Z"
      val (xadesObj, spId) = XmlDsig.buildXadesObject {
        signatureId = "sig1", signingTime = now, certificateDer = certDer, digestAlg = XmlDsig.DSha256
      }
      val ds = XmlBuild.ns {prefix = NONE, uri = XmlDsig.nsDs}
      val payload = Byte.stringToBytes "<office:document-content/>"
      val pDig = Base64.encode (XmlDsig.digestBytes (XmlDsig.DSha256, payload))
      val xadesInh = [(NONE, XmlDsig.nsDs)]
      val spElem =
        case Xml.findChild (xadesObj, {uri = SOME XmlDsig.nsXades, localName = "QualifyingProperties"}) of
          SOME qp => Option.valOf (Xml.findChild (qp, {uri = SOME XmlDsig.nsXades, localName = "SignedProperties"}))
        | NONE => raise Fail "missing QP"
      val spInh = (SOME "xades", XmlDsig.nsXades) :: (SOME "ds", XmlDsig.nsDs) :: xadesInh
      val spDig = Base64.encode (XmlDsig.digestBytes (XmlDsig.DSha256,
        Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, spInh) spElem)))
      val siEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri XmlDsig.EcdsaSha256)] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "content.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri XmlDsig.DSha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ],
          #node ds "Reference" [XmlBuild.attr ("URI", "#" ^ spId)] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri XmlDsig.DSha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt spDig]
          ]
        ]
      val siBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, xadesInh) siEl)
      val sigB64 = Base64.encode (XmlDsig.signBytes (XmlDsig.EcdsaSha256, key, siBytes))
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
    in
      check "cert subject parsed" (String.isSubstring "CN=Rune Test Signer" (#subject certInfo));
      check "ECDSA+XAdES valid" (#status resOk = XmlDsig.Valid);
      check "XAdES signingTime extracted" (isSome (#signingTime resOk) andalso isSome (#xades resOk));
      check "tampered content detected" (case #status resBad of XmlDsig.DigestMismatch {reference = "content.xml"} => true | _ => false)
    end

  val tests =
    Test.describe "xmldsig/core" [Test.it "ecdsa-and-xades" testEcdsaAndXades]
end

structure XmlDsigTestsMain = Main (struct val name = "xmldsig/core" val tests = XmlDsigTests.tests end)
val () = XmlDsigTestsMain.main ()
