(* libraries: test/unit binary calendar xml crypto pki *)
(* Unit and security regression tests for shared lib/xmldsig: RSA PKCS#1 v1.5,
   RSA-PSS, ECDSA P-256/P-384/P-521 raw r||s, Ed25519, X.509 DER roundtrip,
   W3C XMLDSig 1.1 verification, XSW defenses, enveloped transform sibling
   preservation, transform/cardinality caps, KeyInfo trust policies, and ETSI
   XAdES-BES QualifyingProperties (docs/plans/lib/odf.md, M1). *)
structure XmlDsigTests =
struct
  fun check msg b = Expect.that (msg, b)

  val now = CalendarFormat.fromRfc3339
    {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
    "2026-12-14T00:00:00Z"

  val tStart = CalendarFormat.fromRfc3339
    {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
    "2026-01-01T00:00:00Z"

  val tEnd = CalendarFormat.fromRfc3339
    {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
    "2036-01-01T00:00:00Z"

  fun testEcdsaAndXades () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "xmldsig-core-test")
      val kp = Ec.generateKey rng Ec.P256
      val key = PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp}
      val certDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune Test Signer", privateKey = key}
      val certInfo = XmlDsig.parseCertDer certDer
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

      (* True XAdES CertDigest mismatch: SignedProperties IS digested and signed by `key`,
         but SigningCertificate hashes `rsaCertDer` while KeyInfo holds `certDer`. *)
      val rsaKey = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537})
      val rsaCertDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "RSA Signer", privateKey = rsaKey}
      val rsaSig = XmlDsig.signBytes (PkiAlg.RsaPkcs1 PkiAlg.Sha256, rsaKey, payload)
      val rsaOk = XmlDsig.verifyBytes (PkiAlg.RsaPkcs1 PkiAlg.Sha256, PkiKey.publicOf rsaKey, payload, rsaSig)
      val (xadesWrongCert, spId2) = XmlDsig.buildXadesObject {
        signatureId = "sig2", signingTime = now, certificateDer = rsaCertDer, digestAlg = PkiAlg.Sha256
      }
      val spElem2 =
        case Xml.findChild (xadesWrongCert, {uri = SOME XmlDsig.nsXades, localName = "QualifyingProperties"}) of
          SOME qp => Option.valOf (Xml.findChild (qp, {uri = SOME XmlDsig.nsXades, localName = "SignedProperties"}))
        | NONE => raise Fail "missing QP2"
      val spDig2 = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256,
        Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, spInh) spElem2)))
      val siEl2 =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "content.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ],
          #node ds "Reference" [XmlBuild.attr ("URI", "#" ^ spId2)] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt spDig2]
          ]
        ]
      val siBytes2 = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, xadesInh) siEl2)
      val sigB64_2 = Base64.encode (XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, key, siBytes2))
      val badXadesSigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "sig2")] [
          Xml.Element siEl2,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64_2],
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
      check "tampered signature reports empty signedUris" (null (#signedUris resBad));
      check "RSA PKCS#1 v1.5 sign/verify roundtrip" rsaOk;
      check "XAdES CertDigest mismatch rejected with SignatureInvalid"
        (case #status resWrongXades of XmlDsig.SignatureInvalid msg => String.isSubstring "CertDigest" msg | _ => false);
      check "XmlDsig structured error classify/format"
        (#kind clsKey = XmlDsig.ErrMalformedKey andalso #kind clsRef = XmlDsig.ErrReference
         andalso String.isPrefix "[XMLDSIG-KEY/MalformedKey]" fmtKey andalso errCaught)
    end

  fun testXswDefensesAndMalformed () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "xmldsig-xsw-test")
      val kp = Ec.generateKey rng Ec.P256
      val key = PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp}
      val certDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "XSW Test Signer", privateKey = key}
      val ds = XmlBuild.ns {prefix = NONE, uri = XmlDsig.nsDs}
      val payload = Byte.stringToBytes "<doc>legit</doc>"
      val evilPayload = Byte.stringToBytes "<doc>injected</doc>"
      val pDig = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256, payload))
      val evilDig = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256, evilPayload))
      val baseInh = [(NONE, XmlDsig.nsDs)]
      val siEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "legit.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ]
        ]
      val siBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, baseInh) siEl)
      val sigB64 = Base64.encode (XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, key, siBytes))
      val kiNode = #node ds "KeyInfo" [] [#node ds "X509Data" [] [#node ds "X509Certificate" [] [XmlBuild.txt (Base64.encode certDer)]]]
      fun resolve "legit.xml" = SOME payload
        | resolve "evil.xml" = SOME evilPayload
        | resolve _ = NONE

      (* 1. XSW: unsigned <ds:Object><ds:Manifest> injected into valid Signature MUST NOT enter signedUris! *)
      val unsignedManifestObj =
        #node ds "Object" [XmlBuild.attr ("Id", "evilObj")] [
          #node ds "Manifest" [] [
            #node ds "Reference" [XmlBuild.attr ("URI", "evil.xml")] [
              #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
              #node ds "DigestValue" [] [XmlBuild.txt evilDig]
            ]
          ]
        ]
      val sigWithUnsignedManifest =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "sigA")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          kiNode,
          unsignedManifestObj
        ]
      val resUnsignedManifest = XmlDsig.verifySignatureElement {
        sigElem = sigWithUnsignedManifest, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 2. XSW: unsigned XAdES SignedProperties injected into valid Signature MUST be rejected! *)
      val (unreferencedXades, _) = XmlDsig.buildXadesObject {
        signatureId = "sigA", signingTime = now, certificateDer = certDer, digestAlg = PkiAlg.Sha256
      }
      val sigWithUnsignedXades =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "sigA")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          kiNode,
          Xml.Element unreferencedXades
        ]
      val resUnsignedXades = XmlDsig.verifySignatureElement {
        sigElem = sigWithUnsignedXades, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 3. XSW: duplicate Id attribute anywhere inside Signature MUST be rejected! *)
      val sigDupId =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "dup1")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          kiNode,
          #node ds "Object" [XmlBuild.attr ("Id", "dup1")] []
        ]
      val resDupId = XmlDsig.verifySignatureElement {
        sigElem = sigDupId, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 4. Missing CanonicalizationMethod MUST fail (never silently default to C14N 1.0!) *)
      val siNoC14n =
        #el ds "SignedInfo" [] [
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "legit.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ]
        ]
      val sigNoC14n =
        #el ds "Signature" [#decl ds] [
          Xml.Element siNoC14n,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          kiNode
        ]
      val resNoC14n = XmlDsig.verifySignatureElement {
        sigElem = sigNoC14n, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 5. Empty SignedInfo (0 References) MUST fail *)
      val siNoRefs =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] []
        ]
      val sigNoRefs =
        #el ds "Signature" [#decl ds] [
          Xml.Element siNoRefs,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          kiNode
        ]
      val resNoRefs = XmlDsig.verifySignatureElement {
        sigElem = sigNoRefs, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 6. HMAC + HMACOutputLength truncation (CVE-2009-0217) & unexpected SignatureMethod child params rejected *)
      val siHmac =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", "http://www.w3.org/2000/09/xmldsig#hmac-sha1")] [
            #node ds "HMACOutputLength" [] [XmlBuild.txt "8"]
          ],
          #node ds "Reference" [XmlBuild.attr ("URI", "legit.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ]
        ]
      val sigHmac =
        #el ds "Signature" [#decl ds] [Xml.Element siHmac, #node ds "SignatureValue" [] [XmlBuild.txt "AA=="], kiNode]
      val resHmac = XmlDsig.verifySignatureElement {
        sigElem = sigHmac, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      val siRsaExtraParam =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [
            #node ds "HMACOutputLength" [] [XmlBuild.txt "8"]
          ],
          #node ds "Reference" [XmlBuild.attr ("URI", "legit.xml")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ]
        ]
      val sigExtraParam =
        #el ds "Signature" [#decl ds] [Xml.Element siRsaExtraParam, #node ds "SignatureValue" [] [XmlBuild.txt sigB64], kiNode]
      val resExtraParam = XmlDsig.verifySignatureElement {
        sigElem = sigExtraParam, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 7. Excessive Transform chain DoS (>16 transforms) MUST be rejected *)
      val tooManyTransforms =
        List.tabulate (20, fn _ => #node ds "Transform" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [])
      val siManyTr =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "legit.xml")] [
            #node ds "Transforms" [] tooManyTransforms,
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pDig]
          ]
        ]
      val sigManyTr =
        #el ds "Signature" [#decl ds] [Xml.Element siManyTr, #node ds "SignatureValue" [] [XmlBuild.txt sigB64], kiNode]
      val resManyTr = XmlDsig.verifySignatureElement {
        sigElem = sigManyTr, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }

      (* 8. Duplicate SignedInfo rejected *)
      val sigDupSi =
        #el ds "Signature" [#decl ds] [
          Xml.Element siEl, Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64], kiNode
        ]
      val resDupSi = XmlDsig.verifySignatureElement {
        sigElem = sigDupSi, inheritedNs = [], resolveUri = resolve, customTransforms = []
      }
    in
      check "unsigned Manifest injection does NOT pollute signedUris"
        (#status resUnsignedManifest = XmlDsig.Valid andalso #signedUris resUnsignedManifest = ["legit.xml"]);
      check "unsigned XAdES SignedProperties rejected as MalformedSignature"
        (case #status resUnsignedXades of XmlDsig.MalformedSignature _ => true | _ => false);
      check "duplicate Id rejected as MalformedSignature"
        (case #status resDupId of XmlDsig.MalformedSignature _ => true | _ => false);
      check "missing CanonicalizationMethod rejected"
        (case #status resNoC14n of XmlDsig.MalformedSignature _ => true | _ => false);
      check "SignedInfo with zero References rejected"
        (case #status resNoRefs of XmlDsig.MalformedSignature _ => true | _ => false);
      check "HMAC + HMACOutputLength rejected as UnsupportedAlgorithm"
        (case #status resHmac of XmlDsig.UnsupportedAlgorithm _ => true | _ => false);
      check "unexpected child parameters inside SignatureMethod rejected"
        (case #status resExtraParam of XmlDsig.UnsupportedAlgorithm _ => true | _ => false);
      check "excessive Transform chain (>16) rejected"
        (case #status resManyTr of XmlDsig.MalformedSignature _ => true | _ => false);
      check "duplicate SignedInfo rejected"
        (case #status resDupSi of XmlDsig.MalformedSignature _ => true | _ => false)
    end

  fun testEnvelopedSiblingAndTrustPolicies () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "xmldsig-env-trust")
      val rootKp = Ec.generateKey rng Ec.P256
      val rootKey = PkiKey.PrivEc {curve = Ec.P256, d = #d rootKp, pub = #pub rootKp}
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=XmlDsig Test Root CA",
        notBefore = tStart, notAfter = tEnd,
        key = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        pathLenConstraint = SOME 1, extraExtensions = []
      }
      val leafKp = Ec.generateKey rng Ec.P256
      val leafKey = PkiKey.PrivEc {curve = Ec.P256, d = #d leafKp, pub = #pub leafKp}
      val leafCert = X509Builder.issue rng {
        serialNumber = SOME (IntInf.fromInt 42),
        issuer = #subject rootCert, issuerKey = rootKey, issuerCert = SOME rootCert,
        subject = PkiName.fromRfc4514 "CN=Trusted Signer",
        subjectPublicKey = PkiKey.publicOf leafKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, notBefore = tStart, notAfter = tEnd,
        extensions = []
      }
      val attackerKp = Ec.generateKey rng Ec.P256
      val attackerKey = PkiKey.PrivEc {curve = Ec.P256, d = #d attackerKp, pub = #pub attackerKp}
      val attackerCertDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "Attacker Self-Signed", privateKey = attackerKey}

      (* Enveloped signature preserving sibling <ds:Signature> and composing with Exc-C14N *)
      val ds = XmlBuild.ns {prefix = SOME "ds", uri = XmlDsig.nsDs}
      val siblingSig = #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "otherSig")] [
        #node ds "SignatureValue" [] [XmlBuild.txt "U0lCTElORw=="]
      ]
      val baseDocEl = XmlBuild.el "Root" [] [
        XmlBuild.node (XmlBuild.el "Body" [] [XmlBuild.txt "hello"]),
        Xml.Element siblingSig
      ]
      val baseDoc = XmlBuild.doc baseDocEl
      val excCanonBytes = Byte.stringToBytes (Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}) baseDoc)
      val docDig = Base64.encode (XmlDsig.digestBytes (PkiAlg.Sha256, excCanonBytes))
      val siEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriExcC14n)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri (PkiAlg.Ecdsa PkiAlg.Sha256))] [],
          #node ds "Reference" [XmlBuild.attr ("URI", "")] [
            #node ds "Transforms" [] [
              #node ds "Transform" [XmlBuild.attr ("Algorithm", "http://www.w3.org/2000/09/xmldsig#enveloped-signature")] [],
              #node ds "Transform" [XmlBuild.attr ("Algorithm", XmlDsig.uriExcC14n)] []
            ],
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", XmlDsig.digestUri PkiAlg.Sha256)] [],
            #node ds "DigestValue" [] [XmlBuild.txt docDig]
          ]
        ]
      val siInh = [(SOME "ds", XmlDsig.nsDs)]
      val siBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, siInh) siEl)
      val leafSigB64 = Base64.encode (XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, leafKey, siBytes))
      val sigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "mainSig")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt leafSigB64],
          #node ds "KeyInfo" [] [#node ds "X509Data" [] [#node ds "X509Certificate" [] [XmlBuild.txt (Base64.encode (#rawDer leafCert))]]]
        ]
      val envelopedDoc = XmlBuild.doc (XmlBuild.el "Root" [] [
        XmlBuild.node (XmlBuild.el "Body" [] [XmlBuild.txt "hello"]),
        Xml.Element siblingSig,
        Xml.Element sigEl
      ])
      val envBytes = Byte.stringToBytes (Xml.toString envelopedDoc)
      val tamperedSiblingDoc = XmlBuild.doc (XmlBuild.el "Root" [] [
        XmlBuild.node (XmlBuild.el "Body" [] [XmlBuild.txt "hello"]),
        Xml.Element (#el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "otherSig")] [
          #node ds "SignatureValue" [] [XmlBuild.txt "VEFNUEVSRUQ="]
        ]),
        Xml.Element sigEl
      ])
      val tamperedSiblingBytes = Byte.stringToBytes (Xml.toString tamperedSiblingDoc)

      val resEnvOk = XmlDsig.verifySignatureElement {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "" => SOME envBytes | _ => NONE,
        customTransforms = []
      }
      val resEnvTamperedSibling = XmlDsig.verifySignatureElement {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "" => SOME tamperedSiblingBytes | _ => NONE,
        customTransforms = []
      }

      (* TrustAnchors & ExplicitKey tests *)
      val trustStore = PkiTrustStore.fromCerts [rootCert]
      val resTrusted = XmlDsig.verifySignatureElementWith {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "" => SOME envBytes | _ => NONE,
        customTransforms = [],
        trustPolicy = XmlDsig.TrustAnchors {trustStore = trustStore, verifyTime = now}
      }
      val resExplicitOk = XmlDsig.verifySignatureElementWith {
        sigElem = sigEl, inheritedNs = [],
        resolveUri = fn "" => SOME envBytes | _ => NONE,
        customTransforms = [],
        trustPolicy = XmlDsig.ExplicitKey (PkiKey.publicOf leafKey)
      }
      (* Attacker re-signs with attacker's own self-signed cert in KeyInfo *)
      val attSigB64 = Base64.encode (XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, attackerKey, siBytes))
      val attSigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "mainSig")] [
          Xml.Element siEl,
          #node ds "SignatureValue" [] [XmlBuild.txt attSigB64],
          #node ds "KeyInfo" [] [#node ds "X509Data" [] [#node ds "X509Certificate" [] [XmlBuild.txt (Base64.encode attackerCertDer)]]]
        ]
      val attEnvBytes = Byte.stringToBytes (Xml.toString (XmlBuild.doc (XmlBuild.el "Root" [] [
        XmlBuild.node (XmlBuild.el "Body" [] [XmlBuild.txt "hello"]),
        Xml.Element siblingSig,
        Xml.Element attSigEl
      ])))
      val resAttackerTrustAnchor = XmlDsig.verifySignatureElementWith {
        sigElem = attSigEl, inheritedNs = [],
        resolveUri = fn "" => SOME attEnvBytes | _ => NONE,
        customTransforms = [],
        trustPolicy = XmlDsig.TrustAnchors {trustStore = trustStore, verifyTime = now}
      }
      val resAttackerExplicit = XmlDsig.verifySignatureElementWith {
        sigElem = attSigEl, inheritedNs = [],
        resolveUri = fn "" => SOME attEnvBytes | _ => NONE,
        customTransforms = [],
        trustPolicy = XmlDsig.ExplicitKey (PkiKey.publicOf leafKey)
      }

      (* Raw IEEE P1363 r||s ECDSA widths: P-256 = 64B, P-384 = 96B, P-521 = 132B + Ed25519 = 64B *)
      val msg = Byte.stringToBytes "xmldsig-ecdsa-width-check"
      val k256 = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val k384 = let val kp = Ec.generateKey rng Ec.P384 in PkiKey.PrivEc {curve = Ec.P384, d = #d kp, pub = #pub kp} end
      val k521 = let val kp = Ec.generateKey rng Ec.P521 in PkiKey.PrivEc {curve = Ec.P521, d = #d kp, pub = #pub kp} end
      val kEd  = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val s256 = XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha256, k256, msg)
      val s384 = XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha384, k384, msg)
      val s521 = XmlDsig.signBytes (PkiAlg.Ecdsa PkiAlg.Sha512, k521, msg)
      val sEd  = XmlDsig.signBytes (PkiAlg.Ed25519, kEd, msg)
    in
      check "enveloped-signature + exc-c14n preserves sibling Signature and verifies Valid"
        (#status resEnvOk = XmlDsig.Valid);
      check "tampering sibling Signature NOT stripped by enveloped transform -> DigestMismatch"
        (case #status resEnvTamperedSibling of XmlDsig.DigestMismatch {reference = ""} => true | _ => false);
      check "TrustAnchors accepts CA-issued certificate" (#status resTrusted = XmlDsig.Valid);
      check "ExplicitKey accepts matching caller key" (#status resExplicitOk = XmlDsig.Valid);
      check "TrustAnchors rejects attacker self-signed KeyInfo cert"
        (case #status resAttackerTrustAnchor of XmlDsig.SignatureInvalid _ => true | _ => false);
      check "ExplicitKey rejects attacker KeyInfo key substitution"
        (case #status resAttackerExplicit of XmlDsig.SignatureInvalid _ => true | _ => false);
      check "ECDSA P-256 raw r||s is 64 bytes and verifies"
        (Word8Vector.length s256 = 64 andalso XmlDsig.verifyBytes (PkiAlg.Ecdsa PkiAlg.Sha256, PkiKey.publicOf k256, msg, s256));
      check "ECDSA P-384 raw r||s is 96 bytes and verifies"
        (Word8Vector.length s384 = 96 andalso XmlDsig.verifyBytes (PkiAlg.Ecdsa PkiAlg.Sha384, PkiKey.publicOf k384, msg, s384));
      check "ECDSA P-521 raw r||s is 132 bytes and verifies"
        (Word8Vector.length s521 = 132 andalso XmlDsig.verifyBytes (PkiAlg.Ecdsa PkiAlg.Sha512, PkiKey.publicOf k521, msg, s521));
      check "Ed25519 signature is 64 bytes and verifies"
        (Word8Vector.length sEd = 64 andalso XmlDsig.verifyBytes (PkiAlg.Ed25519, PkiKey.publicOf kEd, msg, sEd))
    end

  val tests =
    Test.describe "xmldsig/core" [
      Test.it "ecdsa-and-xades" testEcdsaAndXades,
      Test.it "xsw-defenses-and-malformed" testXswDefensesAndMalformed,
      Test.it "enveloped-sibling-and-trust-policies" testEnvelopedSiblingAndTrustPolicies
    ]
end

structure XmlDsigTestsMain = Main (struct val name = "xmldsig/core" val tests = XmlDsigTests.tests end)
val () = XmlDsigTestsMain.main ()
