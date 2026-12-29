(* X509Csr: RFC 2986 PKCS#10 Certificate Signing Request codec, PoP verifier,
   and creator (docs/plans/lib/pki.md, M6).

   Implements: X509_CSR *)
structure X509Csr :> X509_CSR =
struct
  type csr = {
    version : int,
    subject : PkiName.name,
    publicKey : PkiKey.public_key,
    requestedExtensions : X509Ext.extension list,
    signatureAlgorithm : PkiAlg.sig_alg,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    criDer : Word8Vector.vector
  }

  val fail = PkiAsn1.fail

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun parseDerWith (policy, lim) der =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes lim then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-CSR-SIZE", "CSR exceeds maxCertBytes")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (policy, lim)
      val doc = Asn1Doc.parseBytes cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CSR-DER", message)
      val (criTlv, algTlv, sigTlv) =
        case Asn1Doc.toTlv doc of
          Asn1.TlvConstructed {tag, children = [c0, c1, c2]} =>
            if isSeqTag tag then (c0, c1, c2)
            else fail (PkiConfig.MalformedDer, "PKI-CSR", "CertificationRequest must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CSR", "CertificationRequest must be SEQUENCE of 3 items")
      val criDer = Option.getOpt (Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]), Asn1.encodeTlvDer criTlv)
      val sigAlg = PkiAlg.parseSigAlgId policy algTlv
      val sigBytes =
        case sigTlv of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 3
               andalso Word8Vector.length bytes >= 1 andalso Word8Vector.sub (bytes, 0) = 0w0 then
              Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.MalformedDer, "PKI-CSR-SIG", "malformed CSR signature BIT STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CSR-SIG", "expected primitive BIT STRING")
      val (ver, subj, pub, reqExts) =
        case criTlv of
          Asn1.TlvConstructed {tag, children = vTlv :: sTlv :: spkiTlv :: attrOpt} =>
            if not (isSeqTag tag) then fail (PkiConfig.MalformedDer, "PKI-CSR-CRI", "CertificationRequestInfo must be SEQUENCE")
            else
            let
              val v =
                case (Asn1.fromTlv cfg vTlv
                      handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CSR-VER", message)) of
                  Asn1.Integer x => PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-CSR-VER", "PKCS#10 CSR version must be 0", 0, 0, x)
                | _ => fail (PkiConfig.MalformedDer, "PKI-CSR-VER", "bad version")
              val subj = PkiName.parseTlv (sTlv, Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0, Asn1Path.Index 1]))
              val pub = PkiKey.parseSpkiTlv lim spkiTlv
              val exts =
                case attrOpt of
                  [] => []
                | [Asn1.TlvConstructed {tag = at, children = attrs}] =>
                    if #tagClass at = Asn1Tag.Context andalso #number at = IntInf.fromInt 0 then
                      let
                        val foundExtReq = ref false
                        val all = List.concat (List.mapPartial (fn a =>
                          case a of
                            Asn1.TlvConstructed {tag = sqt, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {tag = st, children = extsSeq :: _}]} =>
                              if isSeqTag sqt andalso isOidTag ot andalso #tagClass st = Asn1Tag.Universal andalso #number st = IntInf.fromInt 17 then
                                if PkiAsn1.decodeOid ("PKI-CSR-ATTR", ob) = PkiOid.attrExtensionRequest then
                                  if !foundExtReq then
                                    fail (PkiConfig.MalformedDer, "PKI-CSR-EXT-DUP", "duplicate extensionRequest attribute in CSR")
                                  else (foundExtReq := true; SOME (X509Ext.parseExtensions {maxExtensions = #maxExtensions lim} extsSeq))
                                else NONE
                              else fail (PkiConfig.MalformedDer, "PKI-CSR-ATTR", "malformed CSR attribute")
                          | _ => fail (PkiConfig.MalformedDer, "PKI-CSR-ATTR", "malformed CSR attribute")) attrs)
                      in all end
                    else fail (PkiConfig.MalformedDer, "PKI-CSR-ATTR", "expected [0] attributes in CertificationRequestInfo")
                | _ => fail (PkiConfig.MalformedDer, "PKI-CSR-CRI", "unexpected trailing fields in CertificationRequestInfo")
            in (v, subj, pub, exts) end
        | _ => fail (PkiConfig.MalformedDer, "PKI-CSR-CRI", "malformed CertificationRequestInfo")
    in
      {version = ver, subject = subj, publicKey = pub, requestedExtensions = reqExts,
       signatureAlgorithm = sigAlg, signatureBytes = sigBytes, rawDer = der, criDer = criDer}
    end

  fun parseDer der = parseDerWith (PkiConfig.StrictDer, PkiConfig.defaultLimits) der

  fun parsePem pem =
    let
      val pemCfg = Asn1Config.withPemMode Asn1Config.PemLenient (PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits))
      val blk = Asn1.parsePemWith pemCfg pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-CSR-PEM", message)
    in
      if #label blk = "CERTIFICATE REQUEST" orelse #label blk = "NEW CERTIFICATE REQUEST" then parseDer (#bytes blk)
      else fail (PkiConfig.MalformedPem, "PKI-CSR-PEM", "unexpected CSR PEM label '" ^ #label blk ^ "'")
    end

  fun encodePem (c : csr) = Asn1.encodePem {label = "CERTIFICATE REQUEST", headers = [], bytes = #rawDer c}

  fun verifyPop (c : csr) : bool =
    PkiKey.verify {key = #publicKey c, alg = #signatureAlgorithm c, data = #criDer c, sigBytes = #signatureBytes c}

  fun create rng {subject, key, sigAlg, sans, extensions} : csr =
    let
      val pub = PkiKey.publicOf key
      val sanExt = if null sans then [] else [X509Ext.make {critical = false, value = X509Ext.ExtSubjectAltName sans}]
      val allExts = sanExt @ extensions
      val attrs =
        if null allExts then []
        else [Asn1.TlvConstructed {
          tag = Asn1Tag.sequenceTag,
          children = [
            Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent PkiOid.attrExtensionRequest},
            Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [X509Ext.encodeExtensions allExts]}
          ]
        }]
      val criTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt 0)),
          PkiName.toTlv subject,
          PkiKey.encodeSpkiTlv pub,
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = attrs}
        ]
      }
      val criDer = Asn1.encodeTlvDer criTlv
      val sigBytes = PkiKey.sign rng {key = key, alg = sigAlg, data = criDer}
      val rawDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          criTlv,
          PkiAlg.encodeSigAlgId sigAlg,
          Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], sigBytes]}
        ]
      })
    in
      {version = 0, subject = subject, publicKey = pub, requestedExtensions = allExts,
       signatureAlgorithm = sigAlg, signatureBytes = sigBytes, rawDer = rawDer, criDer = criDer}
    end
end
