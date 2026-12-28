(* PkiCt: RFC 6962 Certificate Transparency SCT list codec, precertificate TBS
   reconstruction, and cryptographic verifier (docs/plans/lib/pki.md, M9).

   Implements: PKI_CT *)
structure PkiCt :> PKI_CT =
struct
  type ct_log = {logId : Word8Vector.vector, publicKey : PkiKey.public_key}

  type sct = {
    version : int,
    logId : Word8Vector.vector,
    timestampMs : IntInf.int,
    extensions : Word8Vector.vector,
    hashAlgId : int,
    sigAlgId : int,
    sigBytes : Word8Vector.vector
  }

  datatype sct_origin =
      EmbeddedPrecert of {issuer : X509.certificate}
    | TlsOrOcsp

  val maxU64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

  fun makeLog pub = {logId = PkiKey.spkiSha256 pub, publicKey = pub}

  fun putU16BE (n : int) : Word8Vector.vector =
    let val a = Word8Array.array (2, 0w0)
    in Binary.setU16BE (a, 0, n); Word8Array.vector a end

  fun putU24BE (n : int) : Word8Vector.vector =
    let val a = Word8Array.array (3, 0w0)
    in Binary.setU24BE (a, 0, n); Word8Array.vector a end

  fun parseOneSct (v : Word8Vector.vector) : sct option =
    let val n = Word8Vector.length v
    in
      if n < 47 then NONE
      else
        let
          val ver = Word8.toInt (Word8Vector.sub (v, 0))
          val logId = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 1, SOME 32))
          val ts = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 33, SOME 8)))
          val extLen = Binary.getU16BE (v, 41)
          val sigHdrOff = 43 + extLen
        in
          if ver <> 0 orelse sigHdrOff + 4 > n then NONE
          else
            let
              val exts = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 43, SOME extLen))
              val hashAlg = Word8.toInt (Word8Vector.sub (v, sigHdrOff))
              val sigAlg = Word8.toInt (Word8Vector.sub (v, sigHdrOff + 1))
              val sigLen = Binary.getU16BE (v, sigHdrOff + 2)
            in
              if sigHdrOff + 4 + sigLen <> n then NONE
              else SOME {
                version = ver, logId = logId, timestampMs = ts, extensions = exts,
                hashAlgId = hashAlg, sigAlgId = sigAlg,
                sigBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (v, sigHdrOff + 4, SOME sigLen))
              }
            end
        end
    end

  fun parseSctList (raw : Word8Vector.vector) : sct list =
    let val n = Word8Vector.length raw
    in
      if n < 2 then []
      else
        let
          val listLen = Binary.getU16BE (raw, 0)
          fun lp (off, acc) =
            if off = n then List.rev acc
            else if off + 2 > n then []
            else
              let val itemLen = Binary.getU16BE (raw, off)
              in
                if itemLen = 0 orelse off + 2 + itemLen > n then []
                else
                  let val item = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, off + 2, SOME itemLen))
                  in
                    case parseOneSct item of
                      SOME s => lp (off + 2 + itemLen, s :: acc)
                    | NONE => lp (off + 2 + itemLen, acc)
                  end
              end
        in if 2 + listLen <> n then [] else lp (2, []) end
    end

  fun encodeOneSct (s : sct) : Word8Vector.vector =
    Word8Vector.concat [
      Word8Vector.fromList [Word8.fromInt (#version s)],
      #logId s,
      BigIntCrypto.i2osp (#timestampMs s, 8),
      putU16BE (Word8Vector.length (#extensions s)),
      #extensions s,
      Word8Vector.fromList [Word8.fromInt (#hashAlgId s), Word8.fromInt (#sigAlgId s)],
      putU16BE (Word8Vector.length (#sigBytes s)),
      #sigBytes s
    ]

  fun encodeSctList (scts : sct list) : Word8Vector.vector =
    let
      val items = List.map (fn s => let val b = encodeOneSct s in Word8Vector.concat [putU16BE (Word8Vector.length b), b] end) scts
      val body = Word8Vector.concat items
    in Word8Vector.concat [putU16BE (Word8Vector.length body), body] end

  fun extractEmbeddedScts (cert : X509.certificate) : sct list =
    case X509.findExtension (cert, PkiOid.extCtPrecertScts) of
      SOME {parsed = X509Ext.ExtCtPrecertScts raw, ...} => parseSctList raw
    | _ => []

  fun reconstructPrecertTbs (cert : X509.certificate) : Word8Vector.vector =
    (case Asn1.parseTlvWith Asn1Config.ber (#tbsDer cert) of
       Asn1.TlvConstructed {tag, children} =>
         let
           fun filterChild (Asn1.TlvConstructed {tag = et, children = [Asn1.TlvConstructed {tag = st, children = extList}]}) =
                 if #tagClass et = Asn1Tag.Context andalso #number et = IntInf.fromInt 3 then
                   let
                     val kept = List.filter (fn extTlv =>
                       case extTlv of
                         Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = ob, ...} :: _, ...} =>
                           (Asn1Oid.decodeContent ob <> PkiOid.extCtPrecertScts handle _ => true)
                       | _ => true) extList
                   in
                     if null kept then NONE
                     else SOME (Asn1.TlvConstructed {tag = et, children = [Asn1.TlvConstructed {tag = st, children = kept}]})
                   end
                 else SOME (Asn1.TlvConstructed {tag = et, children = [Asn1.TlvConstructed {tag = st, children = extList}]})
             | filterChild other = SOME other
         in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = tag, children = List.mapPartial filterChild children}) end
     | _ => #tbsDer cert)
    handle Asn1Pos.Asn1Error _ => #tbsDer cert

  fun buildSignedPayload (ver : int, tsMs : IntInf.int, exts : Word8Vector.vector, cert : X509.certificate, origin : sct_origin) : Word8Vector.vector =
    let
      val entryBytes =
        case origin of
          TlsOrOcsp =>
            Word8Vector.concat [Word8Vector.fromList [0w0, 0w0], putU24BE (Word8Vector.length (#rawDer cert)), #rawDer cert]
        | EmbeddedPrecert {issuer} =>
            let val tbs = reconstructPrecertTbs cert
            in Word8Vector.concat [Word8Vector.fromList [0w0, 0w1], X509.spkiSha256 issuer, putU24BE (Word8Vector.length tbs), tbs] end
    in
      Word8Vector.concat [
        Word8Vector.fromList [Word8.fromInt ver, 0w0], (* sct_version = v1(0), signature_type = certificate_timestamp(0) *)
        BigIntCrypto.i2osp (tsMs, 8),
        entryBytes,
        putU16BE (Word8Vector.length exts),
        exts
      ]
    end

  fun ctSigAlg (hashId : int, sigId : int) : PkiAlg.sig_alg option =
    let
      val hOpt =
        case hashId of
          4 => SOME PkiAlg.Sha256 | 5 => SOME PkiAlg.Sha384 | 6 => SOME PkiAlg.Sha512 | _ => NONE
    in
      case (sigId, hOpt) of
        (1, SOME h) => SOME (PkiAlg.RsaPkcs1 h)
      | (3, SOME h) => SOME (PkiAlg.Ecdsa h)
      | (7, _) => SOME PkiAlg.Ed25519
      | _ => NONE
    end

  fun verifySct {sct, cert, origin, logs} : bool =
    (if #version sct <> 0
        orelse IntInf.< (#timestampMs sct, IntInf.fromInt 0)
        orelse IntInf.>= (#timestampMs sct, maxU64)
     then false
     else
       case List.find (fn l => ConstantTime.equalBytes (#logId l, #logId sct)) logs of
         NONE => false
       | SOME log =>
           (case ctSigAlg (#hashAlgId sct, #sigAlgId sct) of
              NONE => false
            | SOME alg =>
                let val payload = buildSignedPayload (#version sct, #timestampMs sct, #extensions sct, cert, origin)
                in PkiKey.verify {key = #publicKey log, alg = alg, data = payload, sigBytes = #sigBytes sct} end))
    handle _ => false

  fun countValidScts {cert, issuerOpt, tlsSctList, logs} : int =
    let
      val seenLogs = ref StringSet.empty
      fun trySct (origin, s : sct) =
        let val lidHex = Hex.encode (#logId s)
        in
          if not (StringSet.member (!seenLogs, lidHex))
             andalso verifySct {sct = s, cert = cert, origin = origin, logs = logs} then
            seenLogs := StringSet.add (!seenLogs, lidHex)
          else ()
        end
      val () =
        case issuerOpt of
          SOME iss => List.app (fn s => trySct (EmbeddedPrecert {issuer = iss}, s)) (extractEmbeddedScts cert)
        | NONE => ()
      val () =
        case tlsSctList of
          SOME raw => List.app (fn s => trySct (TlsOrOcsp, s)) (parseSctList raw)
        | NONE => ()
    in length (StringSet.toList (!seenLogs)) end

  fun issueSct rng {logKey, cert, origin, timestampMs} : sct =
    let
      val pub = PkiKey.publicOf logKey
      val (hId, sId, alg) =
        case pub of
          PkiKey.PubEc _ => (4, 3, PkiAlg.Ecdsa PkiAlg.Sha256)
        | PkiKey.PubRsa _ => (4, 1, PkiAlg.RsaPkcs1 PkiAlg.Sha256)
        | PkiKey.PubEd25519 _ => (0, 7, PkiAlg.Ed25519)
        | _ => raise PkiConfig.PkiError {kind = PkiConfig.UnsupportedAlgorithm, code = "PKI-CT-KEY", message = "unsupported CT log key"}
      val exts = Word8Vector.fromList []
      val payload = buildSignedPayload (0, timestampMs, exts, cert, origin)
      val sigBytes = PkiKey.sign rng {key = logKey, alg = alg, data = payload}
    in
      {version = 0, logId = PkiKey.spkiSha256 pub, timestampMs = timestampMs,
       extensions = exts, hashAlgId = hId, sigAlgId = sId, sigBytes = sigBytes}
    end
end
