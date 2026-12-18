(* Implements: ASN1_CODEC *)
structure Asn1Codec :> ASN1_CODEC =
struct
  datatype typed_value = datatype Asn1CodecTypes.typed_value
  type target = Asn1CodecTypes.target

  fun decode cfg target bytes =
    case Asn1Config.ruleOf cfg of
        Asn1Config.Der => Asn1CodecX690.decode (cfg, target, bytes)
      | Asn1Config.Ber => Asn1CodecX690.decode (cfg, target, bytes)
      | Asn1Config.Cer => Asn1CodecX690.decode (cfg, target, bytes)
      | Asn1Config.Oer => Asn1CodecOer.decode (cfg, false, target, bytes)
      | Asn1Config.Coer => Asn1CodecOer.decode (cfg, true, target, bytes)
      | Asn1Config.Uper => Asn1CodecPer.decode (cfg, {aligned = false, canonical = false}, target, bytes)
      | Asn1Config.Cuper => Asn1CodecPer.decode (cfg, {aligned = false, canonical = true}, target, bytes)
      | Asn1Config.Aper => Asn1CodecPer.decode (cfg, {aligned = true, canonical = false}, target, bytes)
      | Asn1Config.Caper => Asn1CodecPer.decode (cfg, {aligned = true, canonical = true}, target, bytes)
      | Asn1Config.Xer => Asn1CodecTypes.codecFail (Asn1Pos.Xer, "E_CODEC_SPLIT", "XER codec moved to lib/asn1/xer (use Asn1Xer.decode)")
      | Asn1Config.Cxer => Asn1CodecTypes.codecFail (Asn1Pos.Xer, "E_CODEC_SPLIT", "CXER codec moved to lib/asn1/xer (use Asn1Xer.decode)")
      | Asn1Config.Jer => Asn1CodecTypes.codecFail (Asn1Pos.Jer, "E_CODEC_SPLIT", "JER codec moved to lib/asn1/jer (use Asn1Jer.decode)")

  fun encode cfg target v =
    case Asn1Config.ruleOf cfg of
        Asn1Config.Der => Asn1CodecX690.encode (cfg, target, v)
      | Asn1Config.Ber => Asn1CodecX690.encode (cfg, target, v)
      | Asn1Config.Cer => Asn1CodecX690.encode (cfg, target, v)
      | Asn1Config.Oer => Asn1CodecOer.encode (false, target, v)
      | Asn1Config.Coer => Asn1CodecOer.encode (true, target, v)
      | Asn1Config.Uper => Asn1CodecPer.encode ({aligned = false, canonical = false}, target, v)
      | Asn1Config.Cuper => Asn1CodecPer.encode ({aligned = false, canonical = true}, target, v)
      | Asn1Config.Aper => Asn1CodecPer.encode ({aligned = true, canonical = false}, target, v)
      | Asn1Config.Caper => Asn1CodecPer.encode ({aligned = true, canonical = true}, target, v)
      | Asn1Config.Xer => Asn1CodecTypes.codecFail (Asn1Pos.Xer, "E_CODEC_SPLIT", "XER codec moved to lib/asn1/xer (use Asn1Xer.encode)")
      | Asn1Config.Cxer => Asn1CodecTypes.codecFail (Asn1Pos.Xer, "E_CODEC_SPLIT", "CXER codec moved to lib/asn1/xer (use Asn1Xer.encodeCanonical)")
      | Asn1Config.Jer => Asn1CodecTypes.codecFail (Asn1Pos.Jer, "E_CODEC_SPLIT", "JER codec moved to lib/asn1/jer (use Asn1Jer.encode)")

  fun decodeDer t b = decode Asn1Config.der t b
  fun encodeDer t v = encode Asn1Config.der t v
  fun decodeBer t b = decode Asn1Config.ber t b
  fun encodeBer t v = encode Asn1Config.ber t v
  fun decodeCer t b = decode Asn1Config.cer t b
  fun encodeCer t v = encode Asn1Config.cer t v

  fun decodeOer t b = decode (Asn1Config.forRule Asn1Config.Oer) t b
  fun encodeOer t v = encode (Asn1Config.forRule Asn1Config.Oer) t v
  fun decodeCoer t b = decode (Asn1Config.forRule Asn1Config.Coer) t b
  fun encodeCoer t v = encode (Asn1Config.forRule Asn1Config.Coer) t v

  fun decodeUper t b = decode (Asn1Config.forRule Asn1Config.Uper) t b
  fun encodeUper t v = encode (Asn1Config.forRule Asn1Config.Uper) t v
  fun decodeCuper t b = decode (Asn1Config.forRule Asn1Config.Cuper) t b
  fun encodeCuper t v = encode (Asn1Config.forRule Asn1Config.Cuper) t v
  fun decodeAper t b = decode (Asn1Config.forRule Asn1Config.Aper) t b
  fun encodeAper t v = encode (Asn1Config.forRule Asn1Config.Aper) t v
  fun decodeCaper t b = decode (Asn1Config.forRule Asn1Config.Caper) t b
  fun encodeCaper t v = encode (Asn1Config.forRule Asn1Config.Caper) t v

  fun transcode {target, from, to, bytes} =
    encode to target (decode from target bytes)

  val toValueNotation = Asn1CodecTypes.toValueNotation
  val parseValueNotation = Asn1CodecTypes.parseValueNotation
  val equal = Asn1CodecTypes.equal
end
