(* X509Ext: RFC 5280, CA/B Forum WebPKI, RFC 6962 CT, and RFC 7633 TLS Feature
   X.509 v3 extension codecs (docs/plans/lib/pki.md, M7).

   Implements: X509_EXT *)
structure X509Ext :> X509_EXT =
struct
  type key_usage = {
    digitalSignature : bool, contentCommitment : bool, keyEncipherment : bool,
    dataEncipherment : bool, keyAgreement : bool, keyCertSign : bool,
    cRLSign : bool, encipherOnly : bool, decipherOnly : bool
  }

  val emptyKeyUsage : key_usage = {
    digitalSignature = false, contentCommitment = false, keyEncipherment = false,
    dataEncipherment = false, keyAgreement = false, keyCertSign = false,
    cRLSign = false, encipherOnly = false, decipherOnly = false
  }

  type basic_constraints = {isCa : bool, pathLenConstraint : int option}
  type general_subtree = {base : PkiName.general_name, minimum : int, maximum : int option}
  type name_constraints = {permitted : general_subtree list, excluded : general_subtree list}
  type authority_key_id = {
    keyIdentifier : Word8Vector.vector option,
    authorityCertIssuer : PkiName.general_name list,
    authorityCertSerialNumber : IntInf.int option
  }
  type access_desc = {accessMethod : Asn1Oid.oid, accessLocation : PkiName.general_name}
  type dist_point = {fullNames : PkiName.general_name list, crlIssuer : PkiName.general_name list}
  type policy_constraints = {requireExplicitPolicy : int option, inhibitPolicyMapping : int option}

  datatype ext_value =
      ExtBasicConstraints of basic_constraints
    | ExtKeyUsage of key_usage
    | ExtExtKeyUsage of Asn1Oid.oid list
    | ExtSubjectAltName of PkiName.general_name list
    | ExtIssuerAltName of PkiName.general_name list
    | ExtSubjectKeyId of Word8Vector.vector
    | ExtAuthorityKeyId of authority_key_id
    | ExtNameConstraints of name_constraints
    | ExtCertificatePolicies of Asn1Oid.oid list
    | ExtPolicyMappings of (Asn1Oid.oid * Asn1Oid.oid) list
    | ExtPolicyConstraints of policy_constraints
    | ExtInhibitAnyPolicy of int
    | ExtCrlDistPoints of dist_point list
    | ExtFreshestCrl of dist_point list
    | ExtAuthorityInfoAccess of access_desc list
    | ExtSubjectInfoAccess of access_desc list
    | ExtOcspNoCheck
    | ExtTlsFeature of int list
    | ExtCtPrecertScts of Word8Vector.vector
    | ExtCtPrecertPoison
    | ExtUnknown of Word8Vector.vector

  type extension = {
    oid : Asn1Oid.oid,
    critical : bool,
    rawValue : Word8Vector.vector,
    parsed : ext_value
  }

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}
  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  fun octTlv bs = Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun intTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt n))
  fun intInfTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer n)
  fun boolTlv b = Asn1.TlvPrimitive {tag = Asn1Tag.boolTag, bytes = Word8Vector.fromList [if b then 0wxFF else 0w0]}

  fun decodeInt (t : Asn1.tlv) : int =
    case Asn1.fromTlv Asn1Config.der t of
      Asn1.Integer n => IntInf.toInt n
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-INT", "expected INTEGER")

  fun decodeImplicitInt (bs : Word8Vector.vector) : IntInf.int =
    case Asn1.fromTlv Asn1Config.der (Asn1.TlvPrimitive {tag = Asn1Tag.integerTag, bytes = bs}) of
      Asn1.Integer n => n
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-INT", "invalid implicit INTEGER")

  fun parseKeyUsage (bs : Word8Vector.vector) : key_usage =
    case Asn1.fromTlv Asn1Config.der (Asn1.parseTlvDer bs) of
      Asn1.BitString bstr =>
        let fun bit i = i < Asn1.bitLength bstr andalso Asn1.getBit (bstr, i)
        in {
          digitalSignature = bit 0, contentCommitment = bit 1, keyEncipherment = bit 2,
          dataEncipherment = bit 3, keyAgreement = bit 4, keyCertSign = bit 5,
          cRLSign = bit 6, encipherOnly = bit 7, decipherOnly = bit 8
        } end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-KU", "KeyUsage must be BIT STRING")

  fun encodeKeyUsage (ku : key_usage) : Word8Vector.vector =
    let
      val flags = Vector.fromList [
        #digitalSignature ku, #contentCommitment ku, #keyEncipherment ku,
        #dataEncipherment ku, #keyAgreement ku, #keyCertSign ku,
        #cRLSign ku, #encipherOnly ku, #decipherOnly ku]
      fun lastSet i = if i < 0 then ~1 else if Vector.sub (flags, i) then i else lastSet (i - 1)
      val hi = lastSet 8
    in
      if hi < 0 then Asn1.encodeDer (Asn1.BitString {bytes = Word8Vector.fromList [], unusedBits = 0})
      else
        let
          val nBits = hi + 1
          val nBytes = (nBits + 7) div 8
          val unused = nBytes * 8 - nBits
          val arr = Word8Array.array (nBytes, 0w0)
          fun setB i =
            if i >= nBits then ()
            else
              (if Vector.sub (flags, i) then
                 let val bIdx = i div 8 val bitOff = 7 - (i mod 8)
                 in Word8Array.update (arr, bIdx, Word8.orb (Word8Array.sub (arr, bIdx), Word8.<< (0w1, Word.fromInt bitOff))) end
               else ();
               setB (i + 1))
          val () = setB 0
        in Asn1.encodeDer (Asn1.BitString {bytes = Word8Array.vector arr, unusedBits = unused}) end
    end

  fun parseBasicConstraints (bs : Word8Vector.vector) : basic_constraints =
    case Asn1.parseTlvDer bs of
      Asn1.TlvConstructed {children = [], ...} => {isCa = false, pathLenConstraint = NONE}
    | Asn1.TlvConstructed {children = [c1], ...} =>
        (case Asn1.fromTlv Asn1Config.der c1 of
           Asn1.Bool b => {isCa = b, pathLenConstraint = NONE}
         | Asn1.Integer n =>
             let val k = IntInf.toInt n
             in if k < 0 then fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "negative pathLenConstraint") else {isCa = false, pathLenConstraint = SOME k} end
         | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "invalid BasicConstraints field"))
    | Asn1.TlvConstructed {children = [c1, c2], ...} =>
        (case (Asn1.fromTlv Asn1Config.der c1, Asn1.fromTlv Asn1Config.der c2) of
           (Asn1.Bool b, Asn1.Integer n) =>
             let val k = IntInf.toInt n
             in if k < 0 then fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "negative pathLenConstraint") else {isCa = b, pathLenConstraint = SOME k} end
         | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "invalid BasicConstraints"))
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "BasicConstraints must be SEQUENCE")

  fun encodeBasicConstraints ({isCa, pathLenConstraint} : basic_constraints) : Word8Vector.vector =
    let
      val caPart = if isCa then [boolTlv true] else []
      val plPart = case pathLenConstraint of SOME k => [intTlv k] | NONE => []
    in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = caPart @ plPart}) end

  fun parseSubtree (Asn1.TlvConstructed {children = baseTlv :: rest, ...}) : general_subtree =
        let
          val base = PkiName.parseGeneralName baseTlv
          val minRef = ref 0
          val maxRef = ref (NONE : int option)
          val () = List.app (fn t =>
            case t of
              Asn1.TlvPrimitive {tag, bytes} =>
                if #tagClass tag = Asn1Tag.Context then
                  case IntInf.toInt (#number tag) of
                    0 => minRef := IntInf.toInt (decodeImplicitInt bytes)
                  | 1 => maxRef := SOME (IntInf.toInt (decodeImplicitInt bytes))
                  | _ => ()
                else ()
            | _ => ()) rest
        in {base = base, minimum = !minRef, maximum = !maxRef} end
    | parseSubtree _ = fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "malformed GeneralSubtree")

  fun encodeSubtree ({base, minimum, maximum} : general_subtree) : Asn1.tlv =
    let
      fun implInt (n, v) =
        case intTlv v of
          Asn1.TlvPrimitive {bytes, ...} => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, n), bytes = bytes}
        | t => t
      val minFs = if minimum = 0 then [] else [implInt (0, minimum)]
      val maxFs = case maximum of NONE => [] | SOME m => [implInt (1, m)]
    in Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = PkiName.encodeGeneralName base :: minFs @ maxFs} end

  fun parseNameConstraints (bs : Word8Vector.vector) : name_constraints =
    case Asn1.parseTlvDer bs of
      Asn1.TlvConstructed {children, ...} =>
        let
          val perm = ref ([] : general_subtree list)
          val excl = ref ([] : general_subtree list)
          val () = List.app (fn ch =>
            case ch of
              Asn1.TlvConstructed {tag, children = subs} =>
                if #tagClass tag = Asn1Tag.Context then
                  case IntInf.toInt (#number tag) of
                    0 => perm := List.map parseSubtree subs
                  | 1 => excl := List.map parseSubtree subs
                  | _ => ()
                else ()
            | _ => ()) children
        in {permitted = !perm, excluded = !excl} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "NameConstraints must be SEQUENCE")

  fun encodeNameConstraints ({permitted, excluded} : name_constraints) : Word8Vector.vector =
    let
      val pPart = if null permitted then [] else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = List.map encodeSubtree permitted}]
      val ePart = if null excluded then [] else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 1), children = List.map encodeSubtree excluded}]
    in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = pPart @ ePart}) end

  fun parseAki (bs : Word8Vector.vector) : authority_key_id =
    case Asn1.parseTlvDer bs of
      Asn1.TlvConstructed {children, ...} =>
        let
          val kid = ref (NONE : Word8Vector.vector option)
          val iss = ref ([] : PkiName.general_name list)
          val ser = ref (NONE : IntInf.int option)
          val () = List.app (fn ch =>
            case ch of
              Asn1.TlvPrimitive {tag, bytes} =>
                if #tagClass tag = Asn1Tag.Context then
                  case IntInf.toInt (#number tag) of
                    0 => kid := SOME bytes
                  | 2 => ser := SOME (decodeImplicitInt bytes)
                  | _ => ()
                else ()
            | Asn1.TlvConstructed {tag, children = gns} =>
                if #tagClass tag = Asn1Tag.Context andalso IntInf.toInt (#number tag) = 1 then
                  iss := List.map PkiName.parseGeneralName gns
                else ()
          ) children
        in {keyIdentifier = !kid, authorityCertIssuer = !iss, authorityCertSerialNumber = !ser} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-AKI", "AuthorityKeyIdentifier must be SEQUENCE")

  fun encodeAki ({keyIdentifier, authorityCertIssuer, authorityCertSerialNumber} : authority_key_id) : Word8Vector.vector =
    let
      val p0 = case keyIdentifier of SOME b => [Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = b}] | NONE => []
      val p1 = if null authorityCertIssuer then [] else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 1), children = List.map PkiName.encodeGeneralName authorityCertIssuer}]
      val p2 =
        case authorityCertSerialNumber of
          NONE => []
        | SOME s =>
            (case intInfTlv s of
               Asn1.TlvPrimitive {bytes, ...} => [Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 2), bytes = bytes}]
             | _ => [])
    in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = p0 @ p1 @ p2}) end

  fun parseCrlDistPoints (bs : Word8Vector.vector) : dist_point list =
    case Asn1.parseTlvDer bs of
      Asn1.TlvConstructed {children, ...} =>
        List.map (fn dp =>
          case dp of
            Asn1.TlvConstructed {children = fs, ...} =>
              let
                val fns = ref ([] : PkiName.general_name list)
                val cis = ref ([] : PkiName.general_name list)
                val () = List.app (fn f =>
                  case f of
                    Asn1.TlvConstructed {tag, children = chs} =>
                      if #tagClass tag = Asn1Tag.Context then
                        case IntInf.toInt (#number tag) of
                          0 =>
                            (case chs of
                               [Asn1.TlvConstructed {tag = nt, children = gns}] =>
                                 if #tagClass nt = Asn1Tag.Context andalso IntInf.toInt (#number nt) = 0 then
                                   fns := List.map PkiName.parseGeneralName gns
                                 else ()
                             | _ => ())
                        | 2 => cis := List.map PkiName.parseGeneralName chs
                        | _ => ()
                      else ()
                  | _ => ()) fs
              in {fullNames = !fns, crlIssuer = !cis} end
          | _ => {fullNames = [], crlIssuer = []}) children
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-CDP", "CRLDistributionPoints must be SEQUENCE")

  fun encodeCrlDistPoints (dps : dist_point list) : Word8Vector.vector =
    Asn1.encodeTlvDer (Asn1.TlvConstructed {
      tag = Asn1Tag.sequenceTag,
      children = List.map (fn {fullNames, crlIssuer} =>
        let
          val p0 =
            if null fullNames then []
            else [Asn1.TlvConstructed {
              tag = Asn1Tag.context (true, 0),
              children = [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = List.map PkiName.encodeGeneralName fullNames}]
            }]
          val p2 =
            if null crlIssuer then []
            else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 2), children = List.map PkiName.encodeGeneralName crlIssuer}]
        in Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = p0 @ p2} end) dps
    })

  fun parseAia (bs : Word8Vector.vector) : access_desc list =
    case Asn1.parseTlvDer bs of
      Asn1.TlvConstructed {children, ...} =>
        List.mapPartial (fn ad =>
          case ad of
            Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, locTlv], ...} =>
              SOME {accessMethod = Asn1Oid.decodeContent ob, accessLocation = PkiName.parseGeneralName locTlv}
          | _ => NONE) children
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-AIA", "AuthorityInfoAccess must be SEQUENCE")

  fun encodeAia (ads : access_desc list) : Word8Vector.vector =
    Asn1.encodeTlvDer (Asn1.TlvConstructed {
      tag = Asn1Tag.sequenceTag,
      children = List.map (fn {accessMethod, accessLocation} =>
        Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv accessMethod, PkiName.encodeGeneralName accessLocation]}) ads
    })

  fun parseValue (oid : Asn1Oid.oid, raw : Word8Vector.vector) : ext_value =
    (if oid = PkiOid.extBasicConstraints then ExtBasicConstraints (parseBasicConstraints raw)
     else if oid = PkiOid.extKeyUsage then ExtKeyUsage (parseKeyUsage raw)
     else if oid = PkiOid.extExtKeyUsage then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvConstructed {children, ...} =>
            ExtExtKeyUsage (List.map (fn Asn1.TlvPrimitive {bytes, ...} => Asn1Oid.decodeContent bytes | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-EKU", "expected OID")) children)
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-EKU", "EKU must be SEQUENCE"))
     else if oid = PkiOid.extSubjectAltName then ExtSubjectAltName (PkiName.parseGeneralNames (Asn1.parseTlvDer raw))
     else if oid = PkiOid.extIssuerAltName then ExtIssuerAltName (PkiName.parseGeneralNames (Asn1.parseTlvDer raw))
     else if oid = PkiOid.extSubjectKeyId then
       (case Asn1.parseTlvDer raw of Asn1.TlvPrimitive {bytes, ...} => ExtSubjectKeyId bytes | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-SKI", "SKI must be OCTET STRING"))
     else if oid = PkiOid.extAuthorityKeyId then ExtAuthorityKeyId (parseAki raw)
     else if oid = PkiOid.extNameConstraints then ExtNameConstraints (parseNameConstraints raw)
     else if oid = PkiOid.extCertificatePolicies then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvConstructed {children, ...} =>
            ExtCertificatePolicies (List.mapPartial (fn Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes, ...} :: _, ...} => SOME (Asn1Oid.decodeContent bytes) | _ => NONE) children)
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-POL", "CertificatePolicies must be SEQUENCE"))
     else if oid = PkiOid.extPolicyMappings then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvConstructed {children, ...} =>
            ExtPolicyMappings (List.map (fn Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = a, ...}, Asn1.TlvPrimitive {bytes = b, ...}], ...} =>
              (Asn1Oid.decodeContent a, Asn1Oid.decodeContent b)
            | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PM", "malformed PolicyMapping")) children)
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PM", "PolicyMappings must be SEQUENCE"))
     else if oid = PkiOid.extPolicyConstraints then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvConstructed {children, ...} =>
            let
              val req = ref (NONE : int option) val inh = ref (NONE : int option)
              val () = List.app (fn Asn1.TlvPrimitive {tag, bytes} =>
                if #tagClass tag = Asn1Tag.Context then
                  case IntInf.toInt (#number tag) of
                    0 => req := SOME (IntInf.toInt (decodeImplicitInt bytes))
                  | 1 => inh := SOME (IntInf.toInt (decodeImplicitInt bytes))
                  | _ => ()
                else () | _ => ()) children
            in ExtPolicyConstraints {requireExplicitPolicy = !req, inhibitPolicyMapping = !inh} end
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PC", "PolicyConstraints must be SEQUENCE"))
     else if oid = PkiOid.extInhibitAnyPolicy then ExtInhibitAnyPolicy (decodeInt (Asn1.parseTlvDer raw))
     else if oid = PkiOid.extCrlDistPoints then ExtCrlDistPoints (parseCrlDistPoints raw)
     else if oid = PkiOid.extFreshestCrl then ExtFreshestCrl (parseCrlDistPoints raw)
     else if oid = PkiOid.extAuthorityInfoAccess then ExtAuthorityInfoAccess (parseAia raw)
     else if oid = PkiOid.extSubjectInfoAccess then ExtSubjectInfoAccess (parseAia raw)
     else if oid = PkiOid.extOcspNoCheck then ExtOcspNoCheck
     else if oid = PkiOid.extTlsFeature then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvConstructed {children, ...} => ExtTlsFeature (List.map decodeInt children)
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-TLSF", "TLSFeature must be SEQUENCE"))
     else if oid = PkiOid.extCtPrecertScts then
       (case Asn1.parseTlvDer raw of Asn1.TlvPrimitive {bytes, ...} => ExtCtPrecertScts bytes | _ => ExtCtPrecertScts raw)
     else if oid = PkiOid.extCtPrecertPoison then ExtCtPrecertPoison
     else ExtUnknown raw)
    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EXT-VAL", "malformed extension " ^ Asn1Oid.toString oid ^ ": " ^ message)

  fun oidAndRawOf (v : ext_value) : Asn1Oid.oid * Word8Vector.vector =
    case v of
      ExtBasicConstraints bc => (PkiOid.extBasicConstraints, encodeBasicConstraints bc)
    | ExtKeyUsage ku => (PkiOid.extKeyUsage, encodeKeyUsage ku)
    | ExtExtKeyUsage oids => (PkiOid.extExtKeyUsage, Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map oidTlv oids}))
    | ExtSubjectAltName gns => (PkiOid.extSubjectAltName, Asn1.encodeTlvDer (PkiName.encodeGeneralNames gns))
    | ExtIssuerAltName gns => (PkiOid.extIssuerAltName, Asn1.encodeTlvDer (PkiName.encodeGeneralNames gns))
    | ExtSubjectKeyId bs => (PkiOid.extSubjectKeyId, Asn1.encodeTlvDer (octTlv bs))
    | ExtAuthorityKeyId aki => (PkiOid.extAuthorityKeyId, encodeAki aki)
    | ExtNameConstraints nc => (PkiOid.extNameConstraints, encodeNameConstraints nc)
    | ExtCertificatePolicies oids =>
        (PkiOid.extCertificatePolicies,
         Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag,
           children = List.map (fn o' => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv o']}) oids}))
    | ExtPolicyMappings pairs =>
        (PkiOid.extPolicyMappings,
         Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag,
           children = List.map (fn (a, b) => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv a, oidTlv b]}) pairs}))
    | ExtPolicyConstraints {requireExplicitPolicy, inhibitPolicyMapping} =>
        let
          fun impl (n, x) = case intTlv x of Asn1.TlvPrimitive {bytes, ...} => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, n), bytes = bytes} | t => t
          val p0 = case requireExplicitPolicy of SOME k => [impl (0, k)] | NONE => []
          val p1 = case inhibitPolicyMapping of SOME k => [impl (1, k)] | NONE => []
        in (PkiOid.extPolicyConstraints, Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = p0 @ p1})) end
    | ExtInhibitAnyPolicy k => (PkiOid.extInhibitAnyPolicy, Asn1.encodeTlvDer (intTlv k))
    | ExtCrlDistPoints dps => (PkiOid.extCrlDistPoints, encodeCrlDistPoints dps)
    | ExtFreshestCrl dps => (PkiOid.extFreshestCrl, encodeCrlDistPoints dps)
    | ExtAuthorityInfoAccess ads => (PkiOid.extAuthorityInfoAccess, encodeAia ads)
    | ExtSubjectInfoAccess ads => (PkiOid.extSubjectInfoAccess, encodeAia ads)
    | ExtOcspNoCheck => (PkiOid.extOcspNoCheck, Asn1.encodeTlvDer (Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}))
    | ExtTlsFeature fs => (PkiOid.extTlsFeature, Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map intTlv fs}))
    | ExtCtPrecertScts bs => (PkiOid.extCtPrecertScts, Asn1.encodeTlvDer (octTlv bs))
    | ExtCtPrecertPoison => (PkiOid.extCtPrecertPoison, Asn1.encodeTlvDer (Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}))
    | ExtUnknown _ => fail (PkiConfig.MalformedDer, "PKI-EXT-MAKE", "cannot call X509Ext.make on ExtUnknown without an OID")

  fun make {critical, value} =
    let val (oid, raw) = oidAndRawOf value
    in {oid = oid, critical = critical, rawValue = raw, parsed = value} end

  fun parseExtension (tlv : Asn1.tlv) : extension =
    case tlv of
      Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvPrimitive {tag = vt, bytes = raw}], ...} =>
        if #tagClass vt = Asn1Tag.Universal andalso #number vt = IntInf.fromInt 4 then
          let val oid = Asn1Oid.decodeContent ob
          in {oid = oid, critical = false, rawValue = raw, parsed = parseValue (oid, raw)} end
        else fail (PkiConfig.MalformedDer, "PKI-EXT", "extension extnValue must be OCTET STRING")
    | Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, cTlv, Asn1.TlvPrimitive {tag = vt, bytes = raw}], ...} =>
        if #tagClass vt = Asn1Tag.Universal andalso #number vt = IntInf.fromInt 4 then
          let
            val oid = Asn1Oid.decodeContent ob
            val crit =
              case Asn1.fromTlv Asn1Config.der cTlv of
                Asn1.Bool b => b
              | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-CRIT", "extension critical flag must be BOOLEAN")
          in {oid = oid, critical = crit, rawValue = raw, parsed = parseValue (oid, raw)} end
        else fail (PkiConfig.MalformedDer, "PKI-EXT", "extension extnValue must be OCTET STRING")
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT", "malformed X.509 Extension")

  fun encodeExtension ({oid, critical, rawValue, ...} : extension) : Asn1.tlv =
    let val cPart = if critical then [boolTlv true] else []
    in Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = oidTlv oid :: cPart @ [octTlv rawValue]} end

  fun parseExtensions {maxExtensions} (tlv : Asn1.tlv) : extension list =
    case tlv of
      Asn1.TlvConstructed {tag, children} =>
        if #tagClass tag <> Asn1Tag.Universal orelse #number tag <> IntInf.fromInt 16 then
          fail (PkiConfig.MalformedDer, "PKI-EXTS", "Extensions must be SEQUENCE")
        else if length children > maxExtensions then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-EXTS-LIMIT", "certificate extension count exceeds maxExtensions")
        else
          let
            val seen = ref StringSet.empty
            fun step ch =
              let
                val ext = parseExtension ch
                val k = Asn1Oid.toString (#oid ext)
              in
                if StringSet.member (!seen, k) then
                  fail (PkiConfig.MalformedDer, "PKI-EXT-DUP", "duplicate X.509 extension OID " ^ k)
                else (seen := StringSet.add (!seen, k); ext)
              end
          in List.map step children end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXTS", "Extensions must be constructed SEQUENCE")

  fun encodeExtensions exts =
    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map encodeExtension exts}
end
