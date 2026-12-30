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

  val fail = PkiAsn1.fail
  val oidTlv = PkiAsn1.oidTlv
  val octTlv = PkiAsn1.octTlv
  val intTlv = PkiAsn1.intTlv
  val intInfTlv = PkiAsn1.intInfTlv
  val boolTlv = PkiAsn1.boolTlv
  val seqTlv = PkiAsn1.seqTlv
  val ctxTlv = PkiAsn1.ctxTlv
  val expectSeq = PkiAsn1.expectSeq

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun isNullTlv (Asn1.TlvPrimitive {tag, bytes}) =
        #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 5 andalso Word8Vector.length bytes = 0
    | isNullTlv _ = false

  fun decodeNonNegInt (code : string, t : Asn1.tlv) : int =
    case Asn1.fromTlv Asn1Config.der t of
      Asn1.Integer n =>
        let val k = PkiAsn1.intInfToInt (PkiConfig.MalformedDer, code, "integer out of range", n)
        in if k < 0 then fail (PkiConfig.MalformedDer, code, "negative integer in X.509 extension") else k end
    | _ => fail (PkiConfig.MalformedDer, code, "expected INTEGER")

  fun decodeImplicitInt (bs : Word8Vector.vector) : IntInf.int =
    case Asn1.fromTlv Asn1Config.der (Asn1.TlvPrimitive {tag = Asn1Tag.integerTag, bytes = bs}) of
      Asn1.Integer n => n
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-INT", "invalid implicit INTEGER")

  fun decodeImplicitNonNegInt (code : string, bs : Word8Vector.vector) : int =
    let
      val n = decodeImplicitInt bs
      val k = PkiAsn1.intInfToInt (PkiConfig.MalformedDer, code, "implicit integer out of range", n)
    in
      if k < 0 then fail (PkiConfig.MalformedDer, code, "negative integer in X.509 extension") else k
    end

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
    case expectSeq ("PKI-EXT-BC", "BasicConstraints must be SEQUENCE") (Asn1.parseTlvDer bs) of
      [] => {isCa = false, pathLenConstraint = NONE}
    | [c1] =>
        (case Asn1.fromTlv Asn1Config.der c1 of
           Asn1.Bool b => {isCa = b, pathLenConstraint = NONE}
         | Asn1.Integer n =>
             let val k = PkiAsn1.intInfToInt (PkiConfig.MalformedDer, "PKI-EXT-BC", "pathLenConstraint out of range", n)
             in if k < 0 then fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "negative pathLenConstraint") else {isCa = false, pathLenConstraint = SOME k} end
         | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "invalid BasicConstraints field"))
    | [c1, c2] =>
        (case (Asn1.fromTlv Asn1Config.der c1, Asn1.fromTlv Asn1Config.der c2) of
           (Asn1.Bool b, Asn1.Integer n) =>
             let val k = PkiAsn1.intInfToInt (PkiConfig.MalformedDer, "PKI-EXT-BC", "pathLenConstraint out of range", n)
             in if k < 0 then fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "negative pathLenConstraint") else {isCa = b, pathLenConstraint = SOME k} end
         | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "invalid BasicConstraints"))
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-BC", "BasicConstraints has too many fields")

  fun encodeBasicConstraints ({isCa, pathLenConstraint} : basic_constraints) : Word8Vector.vector =
    let
      val caPart = if isCa then [boolTlv true] else []
      val plPart = case pathLenConstraint of SOME k => [intTlv k] | NONE => []
    in Asn1.encodeTlvDer (seqTlv (caPart @ plPart)) end

  fun parseSubtree (tlv : Asn1.tlv) : general_subtree =
    case expectSeq ("PKI-EXT-NC", "GeneralSubtree must be SEQUENCE") tlv of
      baseTlv :: rest =>
        let
          val base = PkiName.parseGeneralName baseTlv
          val minRef = ref 0
          val maxRef = ref (NONE : int option)
          val () = List.app (fn t =>
            case t of
              Asn1.TlvPrimitive {tag, bytes} =>
                if #tagClass tag = Asn1Tag.Context then
                  case PkiAsn1.tagNumber tag of
                    SOME 0 => minRef := decodeImplicitNonNegInt ("PKI-EXT-NC", bytes)
                  | SOME 1 => maxRef := SOME (decodeImplicitNonNegInt ("PKI-EXT-NC", bytes))
                  | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "unexpected GeneralSubtree field")
                else fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "unexpected GeneralSubtree field")
            | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "malformed GeneralSubtree field")) rest
          val () =
            case !maxRef of
              SOME mx => if mx < !minRef then fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "GeneralSubtree maximum < minimum") else ()
            | NONE => ()
        in {base = base, minimum = !minRef, maximum = !maxRef} end
    | [] => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "empty GeneralSubtree")

  fun encodeSubtree ({base, minimum, maximum} : general_subtree) : Asn1.tlv =
    let
      fun implInt (n, v) =
        case intTlv v of
          Asn1.TlvPrimitive {bytes, ...} => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, n), bytes = bytes}
        | t => t
      val minFs = if minimum = 0 then [] else [implInt (0, minimum)]
      val maxFs = case maximum of NONE => [] | SOME m => [implInt (1, m)]
    in seqTlv (PkiName.encodeGeneralName base :: minFs @ maxFs) end

  fun parseNameConstraints (bs : Word8Vector.vector) : name_constraints =
    let
      val children = expectSeq ("PKI-EXT-NC", "NameConstraints must be SEQUENCE") (Asn1.parseTlvDer bs)
      val perm = ref ([] : general_subtree list)
      val excl = ref ([] : general_subtree list)
      val sawPerm = ref false
      val sawExcl = ref false
      val () = List.app (fn ch =>
        case ch of
          Asn1.TlvConstructed {tag, children = subs} =>
            if #tagClass tag = Asn1Tag.Context then
              case PkiAsn1.tagNumber tag of
                SOME 0 =>
                  if !sawPerm orelse null subs then fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "duplicate or empty permittedSubtrees")
                  else (sawPerm := true; perm := List.map parseSubtree subs)
              | SOME 1 =>
                  if !sawExcl orelse null subs then fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "duplicate or empty excludedSubtrees")
                  else (sawExcl := true; excl := List.map parseSubtree subs)
              | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "unexpected NameConstraints field")
            else fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "unexpected NameConstraints field")
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "malformed NameConstraints field")) children
    in
      if not (!sawPerm) andalso not (!sawExcl) then
        fail (PkiConfig.MalformedDer, "PKI-EXT-NC", "NameConstraints must specify permittedSubtrees or excludedSubtrees")
      else {permitted = !perm, excluded = !excl}
    end

  fun encodeNameConstraints ({permitted, excluded} : name_constraints) : Word8Vector.vector =
    let
      val pPart = if null permitted then [] else [ctxTlv (0, List.map encodeSubtree permitted)]
      val ePart = if null excluded then [] else [ctxTlv (1, List.map encodeSubtree excluded)]
    in Asn1.encodeTlvDer (seqTlv (pPart @ ePart)) end

  fun parseAki (bs : Word8Vector.vector) : authority_key_id =
    let
      val children = expectSeq ("PKI-EXT-AKI", "AuthorityKeyIdentifier must be SEQUENCE") (Asn1.parseTlvDer bs)
      val kid = ref (NONE : Word8Vector.vector option)
      val iss = ref ([] : PkiName.general_name list)
      val ser = ref (NONE : IntInf.int option)
      val () = List.app (fn ch =>
        case ch of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #tagClass tag = Asn1Tag.Context then
              case PkiAsn1.tagNumber tag of
                SOME 0 => kid := SOME bytes
              | SOME 2 => ser := SOME (decodeImplicitInt bytes)
              | _ => ()
            else ()
        | Asn1.TlvConstructed {tag, children = gns} =>
            if #tagClass tag = Asn1Tag.Context andalso PkiAsn1.tagNumber tag = SOME 1 then
              iss := List.map PkiName.parseGeneralName gns
            else ()
      ) children
    in {keyIdentifier = !kid, authorityCertIssuer = !iss, authorityCertSerialNumber = !ser} end

  fun encodeAki ({keyIdentifier, authorityCertIssuer, authorityCertSerialNumber} : authority_key_id) : Word8Vector.vector =
    let
      val p0 = case keyIdentifier of SOME b => [Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = b}] | NONE => []
      val p1 = if null authorityCertIssuer then [] else [ctxTlv (1, List.map PkiName.encodeGeneralName authorityCertIssuer)]
      val p2 =
        case authorityCertSerialNumber of
          NONE => []
        | SOME s =>
            (case intInfTlv s of
               Asn1.TlvPrimitive {bytes, ...} => [Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 2), bytes = bytes}]
             | _ => [])
    in Asn1.encodeTlvDer (seqTlv (p0 @ p1 @ p2)) end

  fun parseCrlDistPoints (bs : Word8Vector.vector) : dist_point list =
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
                    case PkiAsn1.tagNumber tag of
                      SOME 0 =>
                        (case chs of
                           [Asn1.TlvConstructed {tag = nt, children = gns}] =>
                             if #tagClass nt = Asn1Tag.Context andalso PkiAsn1.tagNumber nt = SOME 0 then
                               fns := List.map PkiName.parseGeneralName gns
                             else ()
                         | _ => ())
                    | SOME 2 => cis := List.map PkiName.parseGeneralName chs
                    | _ => ()
                  else ()
              | _ => ()) fs
          in {fullNames = !fns, crlIssuer = !cis} end
      | _ => {fullNames = [], crlIssuer = []})
      (expectSeq ("PKI-EXT-CDP", "CRLDistributionPoints must be SEQUENCE") (Asn1.parseTlvDer bs))

  fun encodeCrlDistPoints (dps : dist_point list) : Word8Vector.vector =
    Asn1.encodeTlvDer (seqTlv (List.map (fn {fullNames, crlIssuer} =>
      let
        val p0 =
          if null fullNames then []
          else [ctxTlv (0, [ctxTlv (0, List.map PkiName.encodeGeneralName fullNames)])]
        val p2 =
          if null crlIssuer then []
          else [ctxTlv (2, List.map PkiName.encodeGeneralName crlIssuer)]
      in seqTlv (p0 @ p2) end) dps))

  fun parseAia (bs : Word8Vector.vector) : access_desc list =
    List.mapPartial (fn ad =>
      case ad of
        Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, locTlv], ...} =>
          if isOidTag ot then
            SOME {accessMethod = PkiAsn1.decodeOid ("PKI-EXT-AIA", ob), accessLocation = PkiName.parseGeneralName locTlv}
          else NONE
      | _ => NONE)
      (expectSeq ("PKI-EXT-AIA", "AuthorityInfoAccess must be SEQUENCE") (Asn1.parseTlvDer bs))

  fun encodeAia (ads : access_desc list) : Word8Vector.vector =
    Asn1.encodeTlvDer (seqTlv (List.map (fn {accessMethod, accessLocation} =>
      seqTlv [oidTlv accessMethod, PkiName.encodeGeneralName accessLocation]) ads))

  fun parseValue (oid : Asn1Oid.oid, raw : Word8Vector.vector) : ext_value =
    (if oid = PkiOid.extBasicConstraints then ExtBasicConstraints (parseBasicConstraints raw)
     else if oid = PkiOid.extKeyUsage then ExtKeyUsage (parseKeyUsage raw)
     else if oid = PkiOid.extExtKeyUsage then
       let
         val children = expectSeq ("PKI-EXT-EKU", "EKU must be SEQUENCE") (Asn1.parseTlvDer raw)
         val () = if null children then fail (PkiConfig.MalformedDer, "PKI-EXT-EKU", "EKU SEQUENCE must be non-empty") else ()
       in
         ExtExtKeyUsage (List.map (fn Asn1.TlvPrimitive {tag = ot, bytes} =>
             if isOidTag ot then PkiAsn1.decodeOid ("PKI-EXT-EKU", bytes)
             else fail (PkiConfig.MalformedDer, "PKI-EXT-EKU", "expected OID in EKU")
           | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-EKU", "expected OID in EKU")) children)
       end
     else if oid = PkiOid.extSubjectAltName then ExtSubjectAltName (PkiName.parseGeneralNames (Asn1.parseTlvDer raw))
     else if oid = PkiOid.extIssuerAltName then ExtIssuerAltName (PkiName.parseGeneralNames (Asn1.parseTlvDer raw))
     else if oid = PkiOid.extSubjectKeyId then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvPrimitive {tag, bytes} =>
            if isOctTag tag then ExtSubjectKeyId bytes
            else fail (PkiConfig.MalformedDer, "PKI-EXT-SKI", "SKI must be OCTET STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-SKI", "SKI must be OCTET STRING"))
     else if oid = PkiOid.extAuthorityKeyId then ExtAuthorityKeyId (parseAki raw)
     else if oid = PkiOid.extNameConstraints then ExtNameConstraints (parseNameConstraints raw)
     else if oid = PkiOid.extCertificatePolicies then
       let
         val children = expectSeq ("PKI-EXT-POL", "CertificatePolicies must be SEQUENCE") (Asn1.parseTlvDer raw)
       in
         ExtCertificatePolicies (List.map (fn ch =>
           case expectSeq ("PKI-EXT-POL", "PolicyInformation must be SEQUENCE") ch of
             Asn1.TlvPrimitive {tag = ot, bytes} :: _ =>
               if isOidTag ot then PkiAsn1.decodeOid ("PKI-EXT-POL", bytes)
               else fail (PkiConfig.MalformedDer, "PKI-EXT-POL", "policyIdentifier must be OID")
           | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-POL", "malformed PolicyInformation")) children)
       end
     else if oid = PkiOid.extPolicyMappings then
       let
         val children = expectSeq ("PKI-EXT-PM", "PolicyMappings must be SEQUENCE") (Asn1.parseTlvDer raw)
       in
         ExtPolicyMappings (List.map (fn ch =>
           case expectSeq ("PKI-EXT-PM", "PolicyMapping must be SEQUENCE") ch of
             [Asn1.TlvPrimitive {tag = ta, bytes = a}, Asn1.TlvPrimitive {tag = tb, bytes = b}] =>
               if isOidTag ta andalso isOidTag tb then
                 (PkiAsn1.decodeOid ("PKI-EXT-PM", a), PkiAsn1.decodeOid ("PKI-EXT-PM", b))
               else fail (PkiConfig.MalformedDer, "PKI-EXT-PM", "PolicyMapping must contain two OIDs")
           | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PM", "malformed PolicyMapping")) children)
       end
     else if oid = PkiOid.extPolicyConstraints then
       let
         val children = expectSeq ("PKI-EXT-PC", "PolicyConstraints must be SEQUENCE") (Asn1.parseTlvDer raw)
         val req = ref (NONE : int option) val inh = ref (NONE : int option)
         val () = List.app (fn ch =>
           case ch of
             Asn1.TlvPrimitive {tag, bytes} =>
               if #tagClass tag = Asn1Tag.Context then
                 case PkiAsn1.tagNumber tag of
                   SOME 0 => req := SOME (decodeImplicitNonNegInt ("PKI-EXT-PC", bytes))
                 | SOME 1 => inh := SOME (decodeImplicitNonNegInt ("PKI-EXT-PC", bytes))
                 | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PC", "unexpected PolicyConstraints field")
               else fail (PkiConfig.MalformedDer, "PKI-EXT-PC", "unexpected PolicyConstraints field")
           | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-PC", "malformed PolicyConstraints field")) children
       in ExtPolicyConstraints {requireExplicitPolicy = !req, inhibitPolicyMapping = !inh} end
     else if oid = PkiOid.extInhibitAnyPolicy then
       ExtInhibitAnyPolicy (decodeNonNegInt ("PKI-EXT-IAP", Asn1.parseTlvDer raw))
     else if oid = PkiOid.extCrlDistPoints then ExtCrlDistPoints (parseCrlDistPoints raw)
     else if oid = PkiOid.extFreshestCrl then ExtFreshestCrl (parseCrlDistPoints raw)
     else if oid = PkiOid.extAuthorityInfoAccess then ExtAuthorityInfoAccess (parseAia raw)
     else if oid = PkiOid.extSubjectInfoAccess then ExtSubjectInfoAccess (parseAia raw)
     else if oid = PkiOid.extOcspNoCheck then
       if isNullTlv (Asn1.parseTlvDer raw) then ExtOcspNoCheck
       else fail (PkiConfig.MalformedDer, "PKI-EXT-NOCHECK", "id-pkix-ocsp-nocheck must be NULL")
     else if oid = PkiOid.extTlsFeature then
       let
         val children = expectSeq ("PKI-EXT-TLSF", "TLSFeature must be SEQUENCE") (Asn1.parseTlvDer raw)
       in
         ExtTlsFeature (List.map (fn t => decodeNonNegInt ("PKI-EXT-TLSF", t)) children)
       end
     else if oid = PkiOid.extCtPrecertScts then
       (case Asn1.parseTlvDer raw of
          Asn1.TlvPrimitive {tag, bytes} =>
            if isOctTag tag then ExtCtPrecertScts bytes
            else fail (PkiConfig.MalformedDer, "PKI-EXT-CTSCT", "CT SCT extension must wrap OCTET STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-CTSCT", "CT SCT extension must wrap OCTET STRING"))
     else if oid = PkiOid.extCtPrecertPoison then
       if isNullTlv (Asn1.parseTlvDer raw) then ExtCtPrecertPoison
       else fail (PkiConfig.MalformedDer, "PKI-EXT-POISON", "CT precertificate poison extension must be NULL")
     else ExtUnknown raw)
    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EXT-VAL", "malformed extension " ^ Asn1Oid.toString oid ^ ": " ^ message)

  fun oidAndRawOf (v : ext_value) : Asn1Oid.oid * Word8Vector.vector =
    case v of
      ExtBasicConstraints bc => (PkiOid.extBasicConstraints, encodeBasicConstraints bc)
    | ExtKeyUsage ku => (PkiOid.extKeyUsage, encodeKeyUsage ku)
    | ExtExtKeyUsage oids => (PkiOid.extExtKeyUsage, Asn1.encodeTlvDer (seqTlv (List.map oidTlv oids)))
    | ExtSubjectAltName gns => (PkiOid.extSubjectAltName, Asn1.encodeTlvDer (PkiName.encodeGeneralNames gns))
    | ExtIssuerAltName gns => (PkiOid.extIssuerAltName, Asn1.encodeTlvDer (PkiName.encodeGeneralNames gns))
    | ExtSubjectKeyId bs => (PkiOid.extSubjectKeyId, Asn1.encodeTlvDer (octTlv bs))
    | ExtAuthorityKeyId aki => (PkiOid.extAuthorityKeyId, encodeAki aki)
    | ExtNameConstraints nc => (PkiOid.extNameConstraints, encodeNameConstraints nc)
    | ExtCertificatePolicies oids =>
        (PkiOid.extCertificatePolicies,
         Asn1.encodeTlvDer (seqTlv (List.map (fn o' => seqTlv [oidTlv o']) oids)))
    | ExtPolicyMappings pairs =>
        (PkiOid.extPolicyMappings,
         Asn1.encodeTlvDer (seqTlv (List.map (fn (a, b) => seqTlv [oidTlv a, oidTlv b]) pairs)))
    | ExtPolicyConstraints {requireExplicitPolicy, inhibitPolicyMapping} =>
        let
          fun impl (n, x) = case intTlv x of Asn1.TlvPrimitive {bytes, ...} => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, n), bytes = bytes} | t => t
          val p0 = case requireExplicitPolicy of SOME k => [impl (0, k)] | NONE => []
          val p1 = case inhibitPolicyMapping of SOME k => [impl (1, k)] | NONE => []
        in (PkiOid.extPolicyConstraints, Asn1.encodeTlvDer (seqTlv (p0 @ p1))) end
    | ExtInhibitAnyPolicy k => (PkiOid.extInhibitAnyPolicy, Asn1.encodeTlvDer (intTlv k))
    | ExtCrlDistPoints dps => (PkiOid.extCrlDistPoints, encodeCrlDistPoints dps)
    | ExtFreshestCrl dps => (PkiOid.extFreshestCrl, encodeCrlDistPoints dps)
    | ExtAuthorityInfoAccess ads => (PkiOid.extAuthorityInfoAccess, encodeAia ads)
    | ExtSubjectInfoAccess ads => (PkiOid.extSubjectInfoAccess, encodeAia ads)
    | ExtOcspNoCheck => (PkiOid.extOcspNoCheck, Asn1.encodeTlvDer PkiAsn1.nullTlv)
    | ExtTlsFeature fs => (PkiOid.extTlsFeature, Asn1.encodeTlvDer (seqTlv (List.map intTlv fs)))
    | ExtCtPrecertScts bs => (PkiOid.extCtPrecertScts, Asn1.encodeTlvDer (octTlv bs))
    | ExtCtPrecertPoison => (PkiOid.extCtPrecertPoison, Asn1.encodeTlvDer PkiAsn1.nullTlv)
    | ExtUnknown _ => fail (PkiConfig.MalformedDer, "PKI-EXT-MAKE", "cannot call X509Ext.make on ExtUnknown without an OID")

  fun make {critical, value} =
    let val (oid, raw) = oidAndRawOf value
    in {oid = oid, critical = critical, rawValue = raw, parsed = value} end

  fun parseExtension (tlv : Asn1.tlv) : extension =
    case expectSeq ("PKI-EXT", "Extension must be SEQUENCE") tlv of
      [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvPrimitive {tag = vt, bytes = raw}] =>
        if isOidTag ot andalso isOctTag vt then
          let val oid = PkiAsn1.decodeOid ("PKI-EXT-OID", ob)
          in {oid = oid, critical = false, rawValue = raw, parsed = parseValue (oid, raw)} end
        else fail (PkiConfig.MalformedDer, "PKI-EXT", "malformed X.509 Extension fields")
    | [Asn1.TlvPrimitive {tag = ot, bytes = ob}, cTlv, Asn1.TlvPrimitive {tag = vt, bytes = raw}] =>
        if isOidTag ot andalso isOctTag vt then
          let
            val oid = PkiAsn1.decodeOid ("PKI-EXT-OID", ob)
            val crit =
              case (Asn1.fromTlv Asn1Config.der cTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EXT-CRIT", message)) of
                Asn1.Bool b => b
              | _ => fail (PkiConfig.MalformedDer, "PKI-EXT-CRIT", "extension critical flag must be BOOLEAN")
          in {oid = oid, critical = crit, rawValue = raw, parsed = parseValue (oid, raw)} end
        else fail (PkiConfig.MalformedDer, "PKI-EXT", "malformed X.509 Extension fields")
    | _ => fail (PkiConfig.MalformedDer, "PKI-EXT", "malformed X.509 Extension")

  fun encodeExtension ({oid, critical, rawValue, ...} : extension) : Asn1.tlv =
    let val cPart = if critical then [boolTlv true] else []
    in seqTlv (oidTlv oid :: cPart @ [octTlv rawValue]) end

  fun parseExtensions {maxExtensions} (tlv : Asn1.tlv) : extension list =
    let
      val children = expectSeq ("PKI-EXTS", "Extensions must be SEQUENCE") tlv
      val () =
        if null children then
          fail (PkiConfig.MalformedDer, "PKI-EXTS-EMPTY", "Extensions SEQUENCE must contain at least one extension")
        else if length children > maxExtensions then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-EXTS-LIMIT", "certificate extension count exceeds maxExtensions")
        else ()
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

  fun encodeExtensions exts = seqTlv (List.map encodeExtension exts)
end
