(* PkiName: RFC 5280 X.500 Name / RDNSequence, RFC 4514 formatting & parsing,
   RFC 4518 canonical matching, OpenSSL X509_NAME_hash, and GeneralName codecs
   (docs/plans/lib/pki.md, M5).

   Implements: PKI_NAME *)
structure PkiName :> PKI_NAME =
struct
  datatype string_tag = Utf8 | Printable | Ia5 | Teletex | Bmp | Universal | Numeric

  type atv = {oid : Asn1Oid.oid, tag : string_tag, value : string}
  type rdn = atv list
  type name = {rdns : rdn list, rawDer : Word8Vector.vector option}

  datatype general_name =
      GnOtherName of {typeId : Asn1Oid.oid, value : Asn1.tlv}
    | GnRfc822Name of string
    | GnDnsName of string
    | GnX400Address of Asn1.tlv
    | GnDirectoryName of name
    | GnEdiPartyName of Asn1.tlv
    | GnUri of string
    | GnIpAddress of Word8Vector.vector
    | GnRegisteredId of Asn1Oid.oid

  fun fail (k, code, msg) = raise PkiConfig.PkiError {kind = k, code = code, message = msg}

  val empty : name = {rdns = [], rawDer = NONE}
  fun make rdns : name = {rdns = rdns, rawDer = NONE}
  fun fromCommonName cn = make [[{oid = PkiOid.commonName, tag = Utf8, value = cn}]]

  fun decodeStringTlv (tlv : Asn1.tlv) : string_tag * string =
    case tlv of
      Asn1.TlvPrimitive {tag, bytes} =>
        if #tagClass tag = Asn1Tag.Universal then
          case IntInf.toInt (#number tag) of
            12 => (Utf8, Byte.bytesToString bytes)
          | 19 => (Printable, Byte.bytesToString bytes)
          | 22 => (Ia5, Byte.bytesToString bytes)
          | 20 => (Teletex, Encoding.decodeBytes (Encoding.Iso8859_1, bytes))
          | 30 => (Bmp, Encoding.decodeBytes (Encoding.Utf16BE, bytes))
          | 28 => (Universal, Encoding.decodeBytes (Encoding.Utf32BE, bytes))
          | 18 => (Numeric, Byte.bytesToString bytes)
          | _ => (Utf8, Byte.bytesToString bytes)
        else (Utf8, Byte.bytesToString bytes)
    | _ => fail (PkiConfig.MalformedDer, "PKI-NAME-STR", "non-primitive attribute value in RDN")

  fun encodeStringTlv (tag : string_tag, value : string) : Asn1.tlv =
    let
      val (num, bs) =
        case tag of
          Utf8      => (12, Byte.stringToBytes value)
        | Printable => (19, Byte.stringToBytes value)
        | Ia5       => (22, Byte.stringToBytes value)
        | Teletex   => (20, Byte.stringToBytes value)
        | Bmp       => (30, Encoding.encodeString (Encoding.Utf16BE, value))
        | Universal => (28, Encoding.encodeString (Encoding.Utf32BE, value))
        | Numeric   => (18, Byte.stringToBytes value)
    in
      Asn1.TlvPrimitive {tag = Asn1Tag.make (Asn1Tag.Universal, false, num), bytes = bs}
    end

  fun parseAtvTlv (tlv : Asn1.tlv) : atv =
    case tlv of
      Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = oidTag, bytes = oidBytes}, valTlv]} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16
           andalso #tagClass oidTag = Asn1Tag.Universal andalso #number oidTag = IntInf.fromInt 6 then
          let
            val oid = Asn1Oid.decodeContent oidBytes
              handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-NAME-OID", message)
            val (st, s) = decodeStringTlv valTlv
          in {oid = oid, tag = st, value = s} end
        else fail (PkiConfig.MalformedDer, "PKI-NAME-ATV", "malformed AttributeTypeAndValue")
    | _ => fail (PkiConfig.MalformedDer, "PKI-NAME-ATV", "expected SEQUENCE { OID, value } in RDN")

  fun parseTlv (tlv : Asn1.tlv, rawDerOpt : Word8Vector.vector option) : name =
    case tlv of
      Asn1.TlvConstructed {tag, children} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then
          let
            val rdns = List.map (fn rdnTlv =>
              case rdnTlv of
                Asn1.TlvConstructed {tag = rTag, children = atvs} =>
                  if #tagClass rTag = Asn1Tag.Universal andalso #number rTag = IntInf.fromInt 17 then
                    List.map parseAtvTlv atvs
                  else fail (PkiConfig.MalformedDer, "PKI-NAME-RDN", "expected SET for RelativeDistinguishedName")
              | _ => fail (PkiConfig.MalformedDer, "PKI-NAME-RDN", "expected constructed SET for RDN")) children
          in {rdns = rdns, rawDer = rawDerOpt} end
        else fail (PkiConfig.MalformedDer, "PKI-NAME-SEQ", "expected SEQUENCE for X.500 Name")
    | _ => fail (PkiConfig.MalformedDer, "PKI-NAME-SEQ", "expected constructed SEQUENCE for X.500 Name")

  fun parseDer (der : Word8Vector.vector) : name =
    let val t = Asn1.parseTlvDer der
          handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-NAME-DER", message)
    in parseTlv (t, SOME der) end

  fun encodeAtvTlv ({oid, tag, value} : atv) : Asn1.tlv =
    Asn1.TlvConstructed {
      tag = Asn1Tag.sequenceTag,
      children = [
        Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid},
        encodeStringTlv (tag, value)
      ]
    }

  fun toTlv ({rdns, ...} : name) : Asn1.tlv =
    Asn1.TlvConstructed {
      tag = Asn1Tag.sequenceTag,
      children = List.map (fn rdn =>
        let
          val encoded = List.map (fn a => let val t = encodeAtvTlv a in (Asn1.encodeTlvDer t, t) end) rdn
          val sorted = ListSort.sort (fn ((b1, _), (b2, _)) => Word8Vector.collate Word8.compare (b1, b2)) encoded
        in Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = List.map #2 sorted} end) rdns
    }

  fun encodeDer (nm as {rawDer = SOME b, ...} : name) = b
    | encodeDer nm = Asn1.encodeTlvDer (toTlv nm)

  (* ---- RFC 4514 String Formatting & Parsing ---- *)

  fun escapeRfc4514 (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      fun isSpecial c =
        c = #"," orelse c = #"+" orelse c = #"\"" orelse c = #"\\"
        orelse c = #"<" orelse c = #">" orelse c = #";"
      fun lp i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i)
          in
            if isSpecial c orelse (i = 0 andalso (c = #" " orelse c = #"#")) orelse (i = n - 1 andalso c = #" ") then
              (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, c))
            else CharBuf.pushChar (buf, c);
            lp (i + 1)
          end
    in lp 0 end

  fun atvTypeName (oid : Asn1Oid.oid) : string =
    case PkiOid.shortName oid of
      SOME n => n
    | NONE => Asn1Oid.toString oid

  fun toRfc4514 ({rdns, ...} : name) : string =
    String.concatWith "," (List.map (fn rdn =>
      String.concatWith "+" (List.map (fn a => atvTypeName (#oid a) ^ "=" ^ escapeRfc4514 (#value a)) rdn))
      (List.rev rdns))

  fun lookupShortOid (k : string) : Asn1Oid.oid =
    case Ascii.toUpper (Ascii.trim k) of
      "CN" => PkiOid.commonName
    | "SN" => PkiOid.surname
    | "SERIALNUMBER" => PkiOid.serialNumber
    | "C" => PkiOid.countryName
    | "L" => PkiOid.localityName
    | "ST" => PkiOid.stateOrProvinceName
    | "STREET" => PkiOid.streetAddress
    | "O" => PkiOid.organizationName
    | "OU" => PkiOid.organizationalUnitName
    | "TITLE" => PkiOid.title
    | "EMAILADDRESS" => PkiOid.emailAddress
    | "E" => PkiOid.emailAddress
    | "DC" => PkiOid.domainComponent
    | "UID" => PkiOid.userId
    | other =>
        (Asn1Oid.parse other
         handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-RFC4514", "unknown DN attribute '" ^ k ^ "': " ^ message))

  fun splitUnescaped (sep : char, s : string) : string list =
    let
      val n = String.size s
      val cur = CharBuf.new 32
      fun lp (i, esc, acc) =
        if i >= n then List.rev (CharBuf.contents cur :: acc)
        else
          let val c = String.sub (s, i)
          in
            if esc then (CharBuf.pushChar (cur, #"\\"); CharBuf.pushChar (cur, c); lp (i + 1, false, acc))
            else if c = #"\\" then lp (i + 1, true, acc)
            else if c = sep then
              let val piece = CharBuf.contents cur val () = CharBuf.clear cur
              in lp (i + 1, false, piece :: acc) end
            else (CharBuf.pushChar (cur, c); lp (i + 1, false, acc))
          end
    in if n = 0 then [] else lp (0, false, []) end

  fun unescapeRfc4514 (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
      val buf = CharBuf.new n
      fun lp (i, esc) =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (t, i)
          in
            if esc then (CharBuf.pushChar (buf, c); lp (i + 1, false))
            else if c = #"\\" then lp (i + 1, true)
            else (CharBuf.pushChar (buf, c); lp (i + 1, false))
          end
    in lp (0, false) end

  fun fromRfc4514 (s : string) : name =
    let
      val t = Ascii.trim s
    in
      if t = "" then empty
      else
        let
          val rdnStrs = splitUnescaped (#",", t)
          val rdns = List.map (fn rs =>
            List.map (fn avStr =>
              case splitUnescaped (#"=", avStr) of
                k :: rest =>
                  let
                    val oid = lookupShortOid k
                    val v = unescapeRfc4514 (String.concatWith "=" rest)
                    val tag = if oid = PkiOid.countryName then Printable
                              else if oid = PkiOid.emailAddress orelse oid = PkiOid.domainComponent then Ia5
                              else Utf8
                  in {oid = oid, tag = tag, value = v} end
              | [] => fail (PkiConfig.MalformedDer, "PKI-RFC4514", "malformed RDN component"))
            (splitUnescaped (#"+", rs))) rdnStrs
        in make (List.rev rdns) end
    end

  fun commonNames ({rdns, ...} : name) : string list =
    List.concat (List.map (fn rdn =>
      List.mapPartial (fn a => if #oid a = PkiOid.commonName then SOME (#value a) else NONE) rdn) rdns)

  (* ---- RFC 4518 Canonical Normalization & Matching ---- *)

  fun normalizeRfc4518 (s : string) : string =
    let
      val folded = CaseFold.foldString s
      val n = String.size folded
      val buf = CharBuf.new n
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun skipLeading i = if i < n andalso isSp (String.sub (folded, i)) then skipLeading (i + 1) else i
      fun trimTrailing i = if i > 0 andalso isSp (String.sub (folded, i - 1)) then trimTrailing (i - 1) else i
      val lo = skipLeading 0
      val hi = trimTrailing n
      fun lp (i, prevSp) =
        if i >= hi then CharBuf.contents buf
        else
          let val c = String.sub (folded, i)
          in
            if isSp c then (if not prevSp then CharBuf.pushChar (buf, #" ") else (); lp (i + 1, true))
            else (CharBuf.pushChar (buf, c); lp (i + 1, false))
          end
    in lp (lo, false) end

  fun canonicalRdn (rdn : rdn) : string =
    let
      val parts = List.map (fn a => Asn1Oid.toString (#oid a) ^ "=" ^ normalizeRfc4518 (#value a)) rdn
      val sorted = ListSort.sort String.compare parts
    in String.concatWith "+" sorted end

  fun canonicalKey ({rdns, ...} : name) : string =
    String.concatWith "/" (List.map canonicalRdn rdns)

  fun equal (a : name, b : name) : bool = canonicalKey a = canonicalKey b

  fun isPrefixOf ({rdns = pre, ...} : name, {rdns = full, ...} : name) : bool =
    let
      fun lp ([], _) = true
        | lp (_, []) = false
        | lp (p :: ps, f :: fs) = canonicalRdn p = canonicalRdn f andalso lp (ps, fs)
    in lp (pre, full) end

  (* OpenSSL 1.0+/3.x X509_NAME_hash: canonical DER of RDNSequence contents (UTF8String lowercased/trimmed/collapsed),
     SHA-1 digest, first 4 bytes interpreted as little-endian uint32 formatted as 8 lowercase hex chars! *)
  fun opensslSubjectHash ({rdns, ...} : name) : string =
    let
      val canonRdnTlvs = List.map (fn rdn =>
        let
          val encoded = List.map (fn a =>
            let
              val t = Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [
                  Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent (#oid a)},
                  Asn1.TlvPrimitive {tag = Asn1Tag.utf8StringTag, bytes = Byte.stringToBytes (normalizeRfc4518 (#value a))}
                ]
              }
            in (Asn1.encodeTlvDer t, t) end) rdn
          val sorted = ListSort.sort (fn ((b1, _), (b2, _)) => Word8Vector.collate Word8.compare (b1, b2)) encoded
        in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = List.map #2 sorted}) end) rdns
      (* OpenSSL hashes the concatenation of canonical SET encodings WITHOUT the outer SEQUENCE wrapper! *)
      val sha = Sha1.digestBytes (Word8Vector.concat canonRdnTlvs)
      val hBytes = Word8Vector.fromList [
        Word8Vector.sub (sha, 3), Word8Vector.sub (sha, 2), Word8Vector.sub (sha, 1), Word8Vector.sub (sha, 0)]
    in Hex.fromBytes (Byte.bytesToString hBytes) end

  (* ---- RFC 5280 GeneralName Codecs ---- *)

  fun parseGeneralName (tlv : Asn1.tlv) : general_name =
    let
      val tag = case tlv of Asn1.TlvPrimitive {tag, ...} => tag | Asn1.TlvConstructed {tag, ...} => tag
    in
      if #tagClass tag <> Asn1Tag.Context then
        fail (PkiConfig.MalformedDer, "PKI-GN-TAG", "GeneralName must be context-specific")
      else
        case (IntInf.toInt (#number tag), tlv) of
          (0, Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = oidB, ...}, vTlv], ...}) =>
            GnOtherName {typeId = Asn1Oid.decodeContent oidB, value = vTlv}
        | (1, Asn1.TlvPrimitive {bytes, ...}) => GnRfc822Name (Byte.bytesToString bytes)
        | (2, Asn1.TlvPrimitive {bytes, ...}) => GnDnsName (Byte.bytesToString bytes)
        | (3, t) => GnX400Address t
        | (4, Asn1.TlvConstructed {children = [inner], ...}) =>
            GnDirectoryName (parseTlv (inner, SOME (Asn1.encodeTlvDer inner)))
        | (5, t) => GnEdiPartyName t
        | (6, Asn1.TlvPrimitive {bytes, ...}) => GnUri (Byte.bytesToString bytes)
        | (7, Asn1.TlvPrimitive {bytes, ...}) => GnIpAddress bytes
        | (8, Asn1.TlvPrimitive {bytes, ...}) => GnRegisteredId (Asn1Oid.decodeContent bytes)
        | _ => fail (PkiConfig.MalformedDer, "PKI-GN-TAG", "invalid or unknown GeneralName choice")
    end

  fun encodeGeneralName (gn : general_name) : Asn1.tlv =
    case gn of
      GnOtherName {typeId, value} =>
        Asn1.TlvConstructed {
          tag = Asn1Tag.context (true, 0),
          children = [Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent typeId}, value]
        }
    | GnRfc822Name s => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 1), bytes = Byte.stringToBytes s}
    | GnDnsName s => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 2), bytes = Byte.stringToBytes s}
    | GnX400Address t => t
    | GnDirectoryName nm => Asn1.TlvConstructed {tag = Asn1Tag.context (true, 4), children = [toTlv nm]}
    | GnEdiPartyName t => t
    | GnUri s => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 6), bytes = Byte.stringToBytes s}
    | GnIpAddress bs => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 7), bytes = bs}
    | GnRegisteredId oid => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 8), bytes = Asn1Oid.encodeContent oid}

  fun parseGeneralNames (tlv : Asn1.tlv) : general_name list =
    case tlv of
      Asn1.TlvConstructed {tag, children} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then
          List.map parseGeneralName children
        else fail (PkiConfig.MalformedDer, "PKI-GNS", "expected SEQUENCE for GeneralNames")
    | _ => fail (PkiConfig.MalformedDer, "PKI-GNS", "expected constructed SEQUENCE for GeneralNames")

  fun encodeGeneralNames (gns : general_name list) : Asn1.tlv =
    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map encodeGeneralName gns}
end
