(* Implements: ASN1_OID *)
structure Asn1Oid :> ASN1_OID =
struct
  type oid = IntInf.int list
  type rel_oid = IntInf.int list

  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val two = IntInf.fromInt 2
  val forty = IntInf.fromInt 40
  val eighty = IntInf.fromInt 80
  val base128 = IntInf.fromInt 128

  fun fail (cat, code, msg, off) =
    raise Asn1Pos.Asn1Error {
      category = cat,
      code = code,
      message = msg,
      span = Asn1Pos.byteSpan (NONE, off, 1),
      context = NONE
    }

  fun validateOid arcs =
    case arcs of
        a0 :: a1 :: rest =>
          if IntInf.< (a0, zero) orelse IntInf.> (a0, two) then
            fail (Asn1Pos.Content, "E_OID_ROOT", "first OID arc must be 0, 1, or 2", 0)
          else if IntInf.< (a1, zero) then
            fail (Asn1Pos.Content, "E_OID_NEG", "OID arc must be non-negative", 0)
          else if IntInf.< (a0, two) andalso IntInf.>= (a1, forty) then
            fail (Asn1Pos.Content, "E_OID_ARC1", "second OID arc must be 0..39 when first arc is 0 or 1", 0)
          else if List.exists (fn a => IntInf.< (a, zero)) rest then
            fail (Asn1Pos.Content, "E_OID_NEG", "OID arc must be non-negative", 0)
          else arcs
      | _ => fail (Asn1Pos.Content, "E_OID_SHORT", "OID must have at least 2 arcs", 0)

  fun fromIntInfs arcs = validateOid arcs
  fun fromInts arcs = validateOid (List.map IntInf.fromInt arcs)
  fun toArcs o' = o'

  fun relFromIntInfs arcs =
    if null arcs then
      fail (Asn1Pos.Content, "E_RELOID_EMPTY", "RELATIVE-OID must have at least 1 arc", 0)
    else if List.exists (fn a => IntInf.< (a, zero)) arcs then
      fail (Asn1Pos.Content, "E_RELOID_NEG", "RELATIVE-OID arc must be non-negative", 0)
    else arcs

  fun relToArcs r = r

  fun parseNonNegDec s =
    let
      val n = size s
      val () = if n = 0 then fail (Asn1Pos.Content, "E_OID_SYNTAX", "empty OID arc", 0) else ()
      val () =
        if n > 1 andalso String.sub (s, 0) = #"0" then
          fail (Asn1Pos.Content, "E_OID_SYNTAX", "leading zero in OID arc '" ^ s ^ "'", 0)
        else ()
      fun loop i acc =
        if i >= n then acc
        else
          let val c = String.sub (s, i)
          in
            if Ascii.isDigit c then
              loop (i + 1) (IntInf.+ (IntInf.* (acc, IntInf.fromInt 10),
                                      IntInf.fromInt (ord c - ord #"0")))
            else fail (Asn1Pos.Content, "E_OID_SYNTAX", "invalid character in OID arc '" ^ s ^ "'", 0)
          end
    in
      loop 0 zero
    end

  val three = IntInf.fromInt 3

  fun wellKnownBraceArc idx name =
    case (idx, name) of
        (0, "itu-t") => SOME zero
      | (0, "ccitt") => SOME zero
      | (0, "iso") => SOME one
      | (0, "joint-iso-itu-t") => SOME two
      | (0, "joint-iso-ccitt") => SOME two
      | (1, "recommendation") => SOME zero
      | (1, "question") => SOME one
      | (1, "administration") => SOME two
      | (1, "network-operator") => SOME three
      | (1, "standard") => SOME zero
      | (1, "member-body") => SOME two
      | (1, "identified-organization") => SOME three
      | _ => NONE

  fun parseBraceTokens isRel s =
    let
      val inner = Ascii.trim (String.substring (s, 1, size s - 2))
      val toks = String.tokens Ascii.isSpace inner
      fun parseTok (idx, tok) =
        let
          val n = size tok
          fun findLP i =
            if i >= n then NONE
            else if String.sub (tok, i) = #"(" then SOME i
            else findLP (i + 1)
        in
          case findLP 0 of
              SOME lp =>
                if String.sub (tok, n - 1) = #")" andalso lp > 0 then
                  parseNonNegDec (String.substring (tok, lp + 1, n - lp - 2))
                else fail (Asn1Pos.Content, "E_OID_SYNTAX", "malformed brace OID token '" ^ tok ^ "'", 0)
            | NONE =>
                if Ascii.isDigit (String.sub (tok, 0)) then parseNonNegDec tok
                else if not isRel then
                  (case wellKnownBraceArc idx tok of
                       SOME v => v
                     | NONE => fail (Asn1Pos.Content, "E_OID_SYNTAX", "unknown OID identifier '" ^ tok ^ "'", 0))
                else fail (Asn1Pos.Content, "E_OID_SYNTAX", "invalid RELATIVE-OID token '" ^ tok ^ "'", 0)
        end
      fun mapIdx _ [] = []
        | mapIdx i (t :: ts) = parseTok (i, t) :: mapIdx (i + 1) ts
    in
      mapIdx 0 toks
    end

  fun parse s =
    let
      val t = Ascii.trim s
      val n = size t
    in
      if n >= 2 andalso String.sub (t, 0) = #"{" andalso String.sub (t, n - 1) = #"}" then
        validateOid (parseBraceTokens false t)
      else
        let
          val parts = String.fields (fn c => c = #".") t
        in
          validateOid (List.map parseNonNegDec parts)
        end
    end

  fun parseRel s =
    let
      val t = Ascii.trim s
      val n = size t
    in
      if n >= 2 andalso String.sub (t, 0) = #"{" andalso String.sub (t, n - 1) = #"}" then
        relFromIntInfs (parseBraceTokens true t)
      else
        let
          val parts = String.fields (fn c => c = #".") t
        in
          relFromIntInfs (List.map parseNonNegDec parts)
        end
    end

  fun toString arcs = String.concatWith "." (List.map IntInf.toString arcs)
  fun toBraceNotation arcs = "{ " ^ String.concatWith " " (List.map IntInf.toString arcs) ^ " }"
  fun relToString arcs = String.concatWith "." (List.map IntInf.toString arcs)

  fun pushVlq (buf, v) =
    let
      fun split k acc =
        let
          val (q, r) = IntInf.quotRem (k, base128)
          val w = Word8.fromInt (IntInf.toInt r)
          val acc' = if null acc then [w] else Word8.orb (0wx80, w) :: acc
        in
          if q = zero then acc' else split q acc'
        end
    in
      List.app (fn w => ByteBuf.pushByte (buf, w)) (split v [])
    end

  fun encodeContent arcs =
    case arcs of
        a0 :: a1 :: rest =>
          let
            val buf = ByteBuf.new 16
            val () = pushVlq (buf, IntInf.+ (IntInf.* (a0, forty), a1))
            val () = List.app (fn a => pushVlq (buf, a)) rest
          in
            ByteBuf.toVector buf
          end
      | _ => fail (Asn1Pos.Content, "E_OID_SHORT", "OID must have at least 2 arcs", 0)

  fun encodeRelContent arcs =
    let
      val buf = ByteBuf.new 16
      val () = List.app (fn a => pushVlq (buf, a)) arcs
    in
      ByteBuf.toVector buf
    end

  fun decodeVlqs (maxArcsOpt, bytes) =
    let
      val n = Word8Vector.length bytes
      val () = if n = 0 then fail (Asn1Pos.Content, "E_OID_EMPTY", "empty OID content octets", 0) else ()
      fun checkCount cnt off =
        case maxArcsOpt of
            SOME lim =>
              if cnt > lim then
                fail (Asn1Pos.Limit, "E_OID_MAX_ARCS", "OID arc count exceeds maxOidArcs", off)
              else ()
          | NONE => ()
      fun readOne i =
        let
          val first = Word8Vector.sub (bytes, i)
          val () =
            if first = 0wx80 then
              fail (Asn1Pos.Content, "E_OID_NONMIN", "non-minimal OID subidentifier with leading 0x80", i)
            else ()
          fun step j acc octs =
            if j >= n then
              fail (Asn1Pos.Content, "E_OID_TRUNC", "truncated OID base-128 subidentifier", i)
            else if octs > 64 then
              fail (Asn1Pos.Limit, "E_OID_ARC_HUGE", "OID subidentifier exceeds 64 octets", j)
            else
              let
                val b = Word8Vector.sub (bytes, j)
                val v = Word8.toInt (Word8.andb (b, 0wx7F))
                val acc' = IntInf.+ (IntInf.* (acc, base128), IntInf.fromInt v)
              in
                if Word8.andb (b, 0wx80) <> 0wx00 then step (j + 1) acc' (octs + 1)
                else (acc', j + 1)
              end
        in
          step i zero 0
        end
      fun loop i cnt acc =
        if i >= n then List.rev acc
        else
          let
            val () = checkCount (cnt + 1) i
            val (v, nextI) = readOne i
          in
            loop nextI (cnt + 1) (v :: acc)
          end
    in
      loop 0 0 []
    end

  fun decodeContentWith cfg bytes =
    let
      val lim = #maxOidArcs (Asn1Config.limits cfg)
      val maxSub = Option.map (fn m => Int.max (1, m - 1)) lim
      val subs = decodeVlqs (maxSub, bytes)
    in
      case subs of
          [] => fail (Asn1Pos.Content, "E_OID_EMPTY", "empty OID content octets", 0)
        | first :: rest =>
            let
              val (a0, a1) =
                if IntInf.< (first, forty) then (zero, first)
                else if IntInf.< (first, eighty) then (one, IntInf.- (first, forty))
                else (two, IntInf.- (first, eighty))
            in
              a0 :: a1 :: rest
            end
    end

  fun decodeContent bytes = decodeContentWith Asn1Config.der bytes

  fun decodeRelContentWith cfg bytes =
    let
      val lim = #maxOidArcs (Asn1Config.limits cfg)
    in
      decodeVlqs (lim, bytes)
    end

  fun isPrefixOf ([], _) = true
    | isPrefixOf (_ :: _, []) = false
    | isPrefixOf (x :: xs, y :: ys) = x = y andalso isPrefixOf (xs, ys)

  fun appendRel (base, rel) = base @ rel

  fun compareArcs ([], []) = EQUAL
    | compareArcs ([], _ :: _) = LESS
    | compareArcs (_ :: _, []) = GREATER
    | compareArcs (x :: xs, y :: ys) =
        (case IntInf.compare (x, y) of
             EQUAL => compareArcs (xs, ys)
           | ord => ord)

  val compare = compareArcs
  val compareRel = compareArcs

  type registry = {
    byOid : string StringMap.map,
    byName : oid StringMap.map
  }

  val emptyRegistry : registry = {byOid = StringMap.empty, byName = StringMap.empty}

  fun register ({byOid, byName} : registry, o', name) : registry =
    {byOid = StringMap.insert (byOid, toString o', name),
     byName = StringMap.insert (byName, name, o')}

  fun lookupName ({byOid, ...} : registry, o') = StringMap.find (byOid, toString o')
  fun lookupOid ({byName, ...} : registry, name) = StringMap.find (byName, name)

  val standardRegistry : registry =
    List.foldl (fn ((s, name), reg) => register (reg, parse s, name)) emptyRegistry [
      ("2.5.4.3", "commonName"),
      ("2.5.4.4", "surname"),
      ("2.5.4.5", "serialNumber"),
      ("2.5.4.6", "countryName"),
      ("2.5.4.7", "localityName"),
      ("2.5.4.8", "stateOrProvinceName"),
      ("2.5.4.10", "organizationName"),
      ("2.5.4.11", "organizationalUnitName"),
      ("2.5.29.14", "subjectKeyIdentifier"),
      ("2.5.29.15", "keyUsage"),
      ("2.5.29.17", "subjectAltName"),
      ("2.5.29.19", "basicConstraints"),
      ("2.5.29.31", "cRLDistributionPoints"),
      ("2.5.29.32", "certificatePolicies"),
      ("2.5.29.35", "authorityKeyIdentifier"),
      ("2.5.29.37", "extKeyUsage"),
      ("1.2.840.113549.1.1.1", "rsaEncryption"),
      ("1.2.840.113549.1.1.5", "sha1WithRSAEncryption"),
      ("1.2.840.113549.1.1.10", "rsassaPss"),
      ("1.2.840.113549.1.1.11", "sha256WithRSAEncryption"),
      ("1.2.840.113549.1.1.12", "sha384WithRSAEncryption"),
      ("1.2.840.113549.1.1.13", "sha512WithRSAEncryption"),
      ("1.2.840.113549.1.7.1", "data"),
      ("1.2.840.113549.1.7.2", "signedData"),
      ("1.2.840.113549.1.9.1", "emailAddress"),
      ("1.2.840.10045.2.1", "ecPublicKey"),
      ("1.2.840.10045.3.1.7", "prime256v1"),
      ("1.2.840.10045.4.3.2", "ecdsaWithSHA256"),
      ("1.2.840.10045.4.3.3", "ecdsaWithSHA384"),
      ("1.3.101.110", "id-X25519"),
      ("1.3.101.112", "id-Ed25519"),
      ("1.3.132.0.34", "secp384r1"),
      ("1.3.14.3.2.26", "sha1"),
      ("2.16.840.1.101.3.4.2.1", "sha256"),
      ("2.16.840.1.101.3.4.2.2", "sha384"),
      ("2.16.840.1.101.3.4.2.3", "sha512"),
      ("1.3.6.1.5.5.7.1.1", "authorityInfoAccess"),
      ("1.3.6.1.5.5.7.3.1", "serverAuth"),
      ("1.3.6.1.5.5.7.3.2", "clientAuth"),
      ("1.3.6.1.5.5.7.3.3", "codeSigning"),
      ("1.3.6.1.5.5.7.3.4", "emailProtection"),
      ("1.3.6.1.5.5.7.3.8", "timeStamping")
    ]
end
