(* TlsWire: Strict binary wire codecs for TLS 1.3 (RFC 8446) and TLS 1.2
   (RFC 5246) handshake messages and extensions (docs/plans/lib/tls.md, M3).

   Implements: TLS_WIRE *)
structure TlsWire :> TLS_WIRE =
struct
  datatype content_type =
      CtChangeCipherSpec
    | CtAlert
    | CtHandshake
    | CtApplicationData

  type raw_ext = {extType : Word16.word, data : Word8Vector.vector}
  type key_share_entry = {group : Word16.word, keyExchange : Word8Vector.vector}
  type psk_identity = {identity : Word8Vector.vector, obfuscatedTicketAge : Word32.word}

  type client_hello = {
    legacyVersion : Word16.word,
    random : Word8Vector.vector,
    legacySessionId : Word8Vector.vector,
    cipherSuites : Word16.word list,
    compressionMethods : Word8.word list,
    extensions : raw_ext list,
    pskBindersBytes : int option
  }

  type server_hello = {
    legacyVersion : Word16.word,
    random : Word8Vector.vector,
    legacySessionIdEcho : Word8Vector.vector,
    cipherSuite : Word16.word,
    compressionMethod : Word8.word,
    extensions : raw_ext list
  }

  type cert_entry13 = {certDer : Word8Vector.vector, extensions : raw_ext list}

  type new_session_ticket13 = {
    lifetimeSecs : Word32.word,
    ageAdd : Word32.word,
    nonce : Word8Vector.vector,
    ticket : Word8Vector.vector,
    extensions : raw_ext list
  }

  type new_session_ticket12 = {lifetimeHint : Word32.word, ticket : Word8Vector.vector}

  type server_key_exchange_ecdhe = {
    namedCurve : Word16.word,
    publicPoint : Word8Vector.vector,
    paramsBytes : Word8Vector.vector,
    sigScheme : Word16.word,
    sigBytes : Word8Vector.vector
  }

  type cert_request12 = {
    certTypes : Word8.word list,
    sigSchemes : Word16.word list,
    authorities : Word8Vector.vector list
  }

  type cert_request13 = {context : Word8Vector.vector, extensions : raw_ext list}

  val hrrMagic : Word8Vector.vector =
    Option.valOf (Hex.decode "cf21ad74e59a6111be1d8c021e65b891c2a211167abb8c5e079e09e2c8a8339c")

  val downgrade12Sentinel : Word8Vector.vector =
    Option.valOf (Hex.decode "444f574e47524401")

  val downgrade11Sentinel : Word8Vector.vector =
    Option.valOf (Hex.decode "444f574e47524400")

  val emptyRenegInfoScsv : Word16.word = 0wx00FF
  val fallbackScsv : Word16.word = 0wx5600

  val extServerName : Word16.word = 0wx0000
  val extStatusRequest : Word16.word = 0wx0005
  val extSupportedGroups : Word16.word = 0wx000A
  val extEcPointFormats : Word16.word = 0wx000B
  val extSignatureAlgorithms : Word16.word = 0wx000D
  val extAlpn : Word16.word = 0wx0010
  val extSct : Word16.word = 0wx0012
  val extExtendedMasterSecret : Word16.word = 0wx0017
  val extRecordSizeLimit : Word16.word = 0wx001C
  val extSessionTicket : Word16.word = 0wx0023
  val extPreSharedKey : Word16.word = 0wx0029
  val extEarlyData : Word16.word = 0wx002A
  val extSupportedVersions : Word16.word = 0wx002B
  val extCookie : Word16.word = 0wx002C
  val extPskKeyExchangeModes : Word16.word = 0wx002D
  val extCertificateAuthorities : Word16.word = 0wx002F
  val extPostHandshakeAuth : Word16.word = 0wx0031
  val extSignatureAlgorithmsCert : Word16.word = 0wx0032
  val extKeyShare : Word16.word = 0wx0033
  val extQuicTransportParams : Word16.word = 0wx0039
  val extRenegotiationInfo : Word16.word = 0wxFF01

  val hsClientHello : Word8.word = 0w1
  val hsServerHello : Word8.word = 0w2
  val hsNewSessionTicket : Word8.word = 0w4
  val hsEndOfEarlyData : Word8.word = 0w5
  val hsEncryptedExtensions : Word8.word = 0w8
  val hsCertificate : Word8.word = 0w11
  val hsServerKeyExchange : Word8.word = 0w12
  val hsCertificateRequest : Word8.word = 0w13
  val hsServerHelloDone : Word8.word = 0w14
  val hsCertificateVerify : Word8.word = 0w15
  val hsClientKeyExchange : Word8.word = 0w16
  val hsFinished : Word8.word = 0w20
  val hsCertificateStatus : Word8.word = 0w22
  val hsKeyUpdate : Word8.word = 0w24

  fun decodeErr msg = TlsError.raiseError (TlsError.LocalAlert TlsError.DecodeError, "TLS-DECODE", msg)
  fun illegalErr msg = TlsError.raiseError (TlsError.LocalAlert TlsError.IllegalParameter, "TLS-ILLEGAL", msg)
  fun limitErr msg = TlsError.raiseError (TlsError.LimitExceeded msg, "TLS-LIMIT", msg)

  (* ---- Low-level big-endian writer/reader ---- *)

  fun pushU8 (b, n) = ByteBuf.pushByte (b, Word8.fromInt n)
  fun pushU16 (b, n) =
    (ByteBuf.pushByte (b, Word8.fromInt ((n div 256) mod 256));
     ByteBuf.pushByte (b, Word8.fromInt (n mod 256)))
  fun pushW16 (b, w : Word16.word) = pushU16 (b, Word16.toInt w)
  fun pushU24 (b, n) =
    (ByteBuf.pushByte (b, Word8.fromInt ((n div 65536) mod 256));
     ByteBuf.pushByte (b, Word8.fromInt ((n div 256) mod 256));
     ByteBuf.pushByte (b, Word8.fromInt (n mod 256)))
  fun pushW32 (b, w : Word32.word) =
    (ByteBuf.pushByte (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))));
     ByteBuf.pushByte (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     ByteBuf.pushByte (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     ByteBuf.pushByte (b, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))))
  fun pushVec8 (b, v) = (pushU8 (b, Word8Vector.length v); ByteBuf.pushBytes (b, v))
  fun pushVec16 (b, v) = (pushU16 (b, Word8Vector.length v); ByteBuf.pushBytes (b, v))
  fun pushVec24 (b, v) = (pushU24 (b, Word8Vector.length v); ByteBuf.pushBytes (b, v))

  type rd = {vec : Word8Vector.vector, pos : int ref, lim : int}
  fun newRd v : rd = {vec = v, pos = ref 0, lim = Word8Vector.length v}
  fun rem ({pos, lim, ...} : rd) = lim - !pos
  fun checkEnd (r : rd, what) = if rem r <> 0 then decodeErr ("trailing bytes in " ^ what) else ()
  fun rdU8 (r as {vec, pos, ...} : rd) =
    if rem r < 1 then decodeErr "unexpected EOF reading u8"
    else let val b = Word8Vector.sub (vec, !pos) in pos := !pos + 1; b end
  fun rdU16 (r as {vec, pos, ...} : rd) =
    if rem r < 2 then decodeErr "unexpected EOF reading u16"
    else
      let
        val i = !pos
        val v = Word8.toInt (Word8Vector.sub (vec, i)) * 256 + Word8.toInt (Word8Vector.sub (vec, i + 1))
      in pos := i + 2; v end
  fun rdW16 r = Word16.fromInt (rdU16 r)
  fun rdU24 (r as {vec, pos, ...} : rd) =
    if rem r < 3 then decodeErr "unexpected EOF reading u24"
    else
      let
        val i = !pos
        val v = Word8.toInt (Word8Vector.sub (vec, i)) * 65536
                + Word8.toInt (Word8Vector.sub (vec, i + 1)) * 256
                + Word8.toInt (Word8Vector.sub (vec, i + 2))
      in pos := i + 3; v end
  fun rdW32 (r as {vec, pos, ...} : rd) =
    if rem r < 4 then decodeErr "unexpected EOF reading u32"
    else
      let
        val i = !pos
        fun bi k = Word32.fromInt (Word8.toInt (Word8Vector.sub (vec, i + k)))
        val w = Word32.orb (Word32.<< (bi 0, 0w24),
                Word32.orb (Word32.<< (bi 1, 0w16),
                Word32.orb (Word32.<< (bi 2, 0w8), bi 3)))
      in pos := i + 4; w end
  fun rdBytes (r as {vec, pos, ...} : rd, n) =
    if n < 0 orelse rem r < n then decodeErr "unexpected EOF reading bytes"
    else let val i = !pos val v = Word8VectorSlice.vector (Word8VectorSlice.slice (vec, i, SOME n)) in pos := i + n; v end
  fun rdVec8 r = rdBytes (r, Word8.toInt (rdU8 r))
  fun rdVec16 r = rdBytes (r, rdU16 r)
  fun rdVec24 r = rdBytes (r, rdU24 r)

  (* ---- Content Types, Alerts & Framing ---- *)

  fun contentTypeToByte CtChangeCipherSpec : Word8.word = 0w20
    | contentTypeToByte CtAlert = 0w21
    | contentTypeToByte CtHandshake = 0w22
    | contentTypeToByte CtApplicationData = 0w23

  fun contentTypeFromByte (0w20 : Word8.word) = SOME CtChangeCipherSpec
    | contentTypeFromByte 0w21 = SOME CtAlert
    | contentTypeFromByte 0w22 = SOME CtHandshake
    | contentTypeFromByte 0w23 = SOME CtApplicationData
    | contentTypeFromByte _ = NONE

  fun encodeAlert (lvl, desc) =
    Word8Vector.fromList [
      case lvl of TlsError.Warning => 0w1 | TlsError.Fatal => 0w2,
      TlsError.alertToByte desc
    ]

  fun decodeAlert v =
    if Word8Vector.length v <> 2 then NONE
    else
      let
        val lvOpt = case Word8.toInt (Word8Vector.sub (v, 0)) of 1 => SOME TlsError.Warning | 2 => SOME TlsError.Fatal | _ => NONE
      in
        Option.map (fn lv => (lv, TlsError.alertFromByte (Word8Vector.sub (v, 1)))) lvOpt
      end

  fun frameHandshake (t : Word8.word, body : Word8Vector.vector) =
    let
      val n = Word8Vector.length body
      val b = ByteBuf.new (4 + n)
      val () = ByteBuf.pushByte (b, t)
      val () = pushU24 (b, n)
      val () = ByteBuf.pushBytes (b, body)
    in ByteBuf.toVector b end

  (* ---- Extension Helpers ---- *)

  fun findExt (exts : raw_ext list, code : Word16.word) =
    Option.map #data (List.find (fn e => #extType e = code) exts)

  fun checkNoDuplicateExts (exts : raw_ext list) =
    let
      fun lp ([], _) = ()
        | lp ({extType, ...} :: rest, seen) =
            if List.exists (fn s => s = extType) seen then
              illegalErr ("duplicate TLS extension 0x" ^ Word16.toString extType)
            else lp (rest, extType :: seen)
    in lp (exts, []) end

  fun encodeExtsBlock (exts : raw_ext list) : Word8Vector.vector =
    let
      val inner = ByteBuf.new 64
      val () = List.app (fn {extType, data} => (pushW16 (inner, extType); pushVec16 (inner, data))) exts
      val iv = ByteBuf.toVector inner
      val out = ByteBuf.new (2 + Word8Vector.length iv)
      val () = pushVec16 (out, iv)
    in ByteBuf.toVector out end

  fun decodeExtsFrom (r : rd, allowAbsent : bool) : raw_ext list =
    if rem r = 0 then
      if allowAbsent then [] else decodeErr "missing extensions block"
    else
      let
        val raw = rdVec16 r
        val er = newRd raw
        fun lp acc =
          if rem er = 0 then List.rev acc
          else
            let
              val ty = rdW16 er
              val d = rdVec16 er
            in lp ({extType = ty, data = d} :: acc) end
        val exts = lp []
        val () = checkNoDuplicateExts exts
      in exts end

  (* ---- Individual Extension Codecs ---- *)

  (* RFC 6066 section 3: SNI host_name must be 1..255 ASCII DNS bytes, no trailing dot,
     no NUL/control/whitespace/non-ASCII chars, valid 1..63 byte labels, and never an IP literal. *)
  fun validateSniHostname (host : string) : unit =
    let
      val n = String.size host
      val () = if n < 1 orelse n > 255 then illegalErr "invalid SNI host_name length" else ()
      val () =
        if String.sub (host, 0) = #"." orelse String.sub (host, n - 1) = #"." then
          illegalErr "SNI host_name must not start or end with '.'"
        else ()
      fun isHostChar c =
        let val k = Char.ord c
        in (k >= 97 andalso k <= 122) orelse (k >= 65 andalso k <= 90)
           orelse (k >= 48 andalso k <= 57) orelse c = #"-" orelse c = #"_" orelse c = #"." end
      val () =
        if CharVector.exists (fn c => not (isHostChar c)) host then
          illegalErr "invalid character in SNI host_name"
        else ()
      val labels = String.fields (fn c => c = #".") host
      val () =
        if List.exists (fn l =>
             let val ln = String.size l
             in ln < 1 orelse ln > 63 orelse String.sub (l, 0) = #"-" orelse String.sub (l, ln - 1) = #"-" end) labels then
          illegalErr "invalid DNS label in SNI host_name"
        else ()
      val () =
        if isSome (IpAddr.fromString host) then
          illegalErr "IP literal is forbidden in SNI host_name"
        else ()
    in () end

  fun encodeSniClient host =
    let
      val () = validateSniHostname host
      val hb = Byte.stringToBytes host
      val entryLen = 1 + 2 + Word8Vector.length hb
      val b = ByteBuf.new (2 + entryLen)
      val () = pushU16 (b, entryLen)
      val () = pushU8 (b, 0) (* host_name = 0 *)
      val () = pushVec16 (b, hb)
    in ByteBuf.toVector b end

  fun decodeSniClient data =
    if Word8Vector.length data = 0 then decodeErr "empty server_name extension in ClientHello"
    else
      let
        val r = newRd data
        val listBytes = rdVec16 r
        val () = checkEnd (r, "server_name")
        val lr = newRd listBytes
        val () = if rem lr = 0 then decodeErr "empty server_name_list" else ()
        fun lp found =
          if rem lr = 0 then found
          else
            let
              val nt = Word8.toInt (rdU8 lr)
              val nm = rdVec16 lr
            in
              if nt = 0 then
                if Word8Vector.length nm = 0 then decodeErr "empty SNI host_name"
                else if isSome found then illegalErr "duplicate SNI host_name entry"
                else
                  let val s = Byte.bytesToString nm
                      val () = validateSniHostname s
                  in lp (SOME s) end
              else lp found
            end
      in lp NONE end

  fun encodeSupportedVersionsClient vs =
    let
      val b = ByteBuf.new (1 + 2 * length vs)
      val () = pushU8 (b, 2 * length vs)
      val () = List.app (fn v => pushW16 (b, v)) vs
    in ByteBuf.toVector b end

  fun decodeSupportedVersionsClient data =
    let
      val r = newRd data
      val inner = rdVec8 r
      val () = checkEnd (r, "supported_versions(CH)")
      val n = Word8Vector.length inner
      val () = if n < 2 orelse n mod 2 <> 0 then decodeErr "invalid supported_versions length" else ()
      val ir = newRd inner
      fun lp acc = if rem ir = 0 then List.rev acc else lp (rdW16 ir :: acc)
    in lp [] end

  fun encodeSupportedVersionsServer v =
    let val b = ByteBuf.new 2 in pushW16 (b, v); ByteBuf.toVector b end

  fun decodeSupportedVersionsServer data =
    let val r = newRd data val v = rdW16 r val () = checkEnd (r, "supported_versions(SH)") in v end

  fun encodeU16List xs =
    let
      val b = ByteBuf.new (2 + 2 * length xs)
      val () = pushU16 (b, 2 * length xs)
      val () = List.app (fn w => pushW16 (b, w)) xs
    in ByteBuf.toVector b end

  fun decodeU16List data =
    let
      val r = newRd data
      val inner = rdVec16 r
      val () = checkEnd (r, "u16 list extension")
      val n = Word8Vector.length inner
      val () = if n < 2 orelse n mod 2 <> 0 then decodeErr "invalid length in u16 list extension" else ()
      val ir = newRd inner
      fun lp acc = if rem ir = 0 then List.rev acc else lp (rdW16 ir :: acc)
    in lp [] end

  fun encodeAlpn protos =
    let
      val inner = ByteBuf.new 32
      val () = List.app (fn p =>
        let val pb = Byte.stringToBytes p
            val n = Word8Vector.length pb
        in if n < 1 orelse n > 255 then illegalErr "invalid ALPN protocol name length" else pushVec8 (inner, pb) end) protos
      val iv = ByteBuf.toVector inner
      val out = ByteBuf.new (2 + Word8Vector.length iv)
      val () = pushVec16 (out, iv)
    in ByteBuf.toVector out end

  fun decodeAlpn data =
    let
      val r = newRd data
      val inner = rdVec16 r
      val () = checkEnd (r, "alpn")
      val () = if Word8Vector.length inner = 0 then decodeErr "empty ALPN protocol list" else ()
      val ir = newRd inner
      fun lp acc =
        if rem ir = 0 then List.rev acc
        else
          let val pb = rdVec8 ir
          in if Word8Vector.length pb = 0 then decodeErr "empty ALPN protocol name" else lp (Byte.bytesToString pb :: acc) end
    in lp [] end

  fun encodeKeyShareClient entries =
    let
      val inner = ByteBuf.new 64
      val () = List.app (fn {group, keyExchange} => (pushW16 (inner, group); pushVec16 (inner, keyExchange))) entries
      val iv = ByteBuf.toVector inner
      val out = ByteBuf.new (2 + Word8Vector.length iv)
      val () = pushVec16 (out, iv)
    in ByteBuf.toVector out end

  fun decodeKeyShareClient data =
    let
      val r = newRd data
      val inner = rdVec16 r
      val () = checkEnd (r, "key_share(CH)")
      val ir = newRd inner
      fun lp (acc, seen) =
        if rem ir = 0 then List.rev acc
        else
          let
            val g = rdW16 ir
            val ke = rdVec16 ir
            val () = if Word8Vector.length ke = 0 then decodeErr "empty key_share entry" else ()
            val () = if List.exists (fn s => s = g) seen then illegalErr "duplicate group in key_share" else ()
          in lp ({group = g, keyExchange = ke} :: acc, g :: seen) end
    in lp ([], []) end

  fun encodeKeyShareServer ({group, keyExchange} : key_share_entry) =
    let val b = ByteBuf.new (4 + Word8Vector.length keyExchange) in pushW16 (b, group); pushVec16 (b, keyExchange); ByteBuf.toVector b end

  fun decodeKeyShareServer data =
    let
      val r = newRd data
      val g = rdW16 r
      val ke = rdVec16 r
      val () = checkEnd (r, "key_share(SH)")
      val () = if Word8Vector.length ke = 0 then decodeErr "empty ServerHello key_share" else ()
    in {group = g, keyExchange = ke} end

  fun encodeKeyShareHrr g =
    let val b = ByteBuf.new 2 in pushW16 (b, g); ByteBuf.toVector b end

  fun decodeKeyShareHrr data =
    let val r = newRd data val g = rdW16 r val () = checkEnd (r, "key_share(HRR)") in g end

  fun encodePskModes modes =
    let
      val b = ByteBuf.new (1 + length modes)
      val () = pushU8 (b, length modes)
      val () = List.app (fn m => ByteBuf.pushByte (b, m)) modes
    in ByteBuf.toVector b end

  fun decodePskModes data =
    let
      val r = newRd data
      val inner = rdVec8 r
      val () = checkEnd (r, "psk_key_exchange_modes")
      val () = if Word8Vector.length inner = 0 then decodeErr "empty psk_key_exchange_modes" else ()
    in Word8Vector.foldr (op ::) [] inner end

  fun encodePskClient {identities : psk_identity list, binders : Word8Vector.vector list} =
    let
      val idBuf = ByteBuf.new 64
      val () = List.app (fn {identity, obfuscatedTicketAge} => (pushVec16 (idBuf, identity); pushW32 (idBuf, obfuscatedTicketAge))) identities
      val bBuf = ByteBuf.new 64
      val () = List.app (fn bn => pushVec8 (bBuf, bn)) binders
      val out = ByteBuf.new 128
      val () = pushVec16 (out, ByteBuf.toVector idBuf)
      val () = pushVec16 (out, ByteBuf.toVector bBuf)
    in ByteBuf.toVector out end

  fun decodePskClient data =
    let
      val r = newRd data
      val idsRaw = rdVec16 r
      val bindersStart = !(#pos r)
      val bindersRaw = rdVec16 r
      val bindersTotalBytes = !(#pos r) - bindersStart
      val () = checkEnd (r, "pre_shared_key(CH)")
      val ir = newRd idsRaw
      fun lpIds (acc, cnt) =
        if rem ir = 0 then List.rev acc
        else if cnt >= 64 then limitErr "too many PSK identities in ClientHello"
        else
          let
            val id = rdVec16 ir
            val () = if Word8Vector.length id = 0 then decodeErr "empty PSK identity" else ()
            val age = rdW32 ir
          in lpIds ({identity = id, obfuscatedTicketAge = age} :: acc, cnt + 1) end
      val ids = lpIds ([], 0)
      val br = newRd bindersRaw
      fun lpB acc =
        if rem br = 0 then List.rev acc
        else
          let val bn = rdVec8 br
          in if Word8Vector.length bn < 32 then decodeErr "PSK binder too short" else lpB (bn :: acc) end
      val binders = lpB []
      val () = if null ids orelse length ids <> length binders then decodeErr "PSK identities/binders mismatch" else ()
    in {identities = ids, binders = binders, bindersTotalBytes = bindersTotalBytes} end

  fun encodePskServer idx =
    let val b = ByteBuf.new 2 in pushU16 (b, idx); ByteBuf.toVector b end

  fun decodePskServer data =
    let val r = newRd data val idx = rdU16 r val () = checkEnd (r, "pre_shared_key(SH)") in idx end

  fun encodeStatusRequestClient () = Word8Vector.fromList [0w1, 0w0, 0w0, 0w0, 0w0]

  fun encodeStatusRequestOcsp der =
    let val b = ByteBuf.new (4 + Word8Vector.length der) in pushU8 (b, 1); pushVec24 (b, der); ByteBuf.toVector b end

  fun decodeStatusRequestOcsp data =
    if Word8Vector.length data = 0 then NONE
    else
      let
        val r = newRd data
        val st = Word8.toInt (rdU8 r)
      in
        if st <> 1 then decodeErr "unsupported status_request status_type"
        else
          let val resp = rdVec24 r val () = checkEnd (r, "status_request(OCSP)")
          in if Word8Vector.length resp = 0 then NONE else SOME resp end
      end

  fun encodeCookie bs =
    let val b = ByteBuf.new (2 + Word8Vector.length bs) in pushVec16 (b, bs); ByteBuf.toVector b end

  fun decodeCookie data =
    let
      val r = newRd data
      val bs = rdVec16 r
      val () = checkEnd (r, "cookie")
      val () = if Word8Vector.length bs = 0 then decodeErr "empty cookie" else ()
    in bs end

  fun encodeRecordSizeLimit lim =
    let val b = ByteBuf.new 2 in pushU16 (b, lim); ByteBuf.toVector b end

  fun decodeRecordSizeLimit data =
    let
      val r = newRd data
      val lim = rdU16 r
      val () = checkEnd (r, "record_size_limit")
      val () = if lim < 64 then illegalErr "record_size_limit below 64" else ()
    in lim end

  fun encodeCertAuthorities names =
    let
      val inner = ByteBuf.new 64
      val () = List.app (fn nm => pushVec16 (inner, nm)) names
      val iv = ByteBuf.toVector inner
      val out = ByteBuf.new (2 + Word8Vector.length iv)
      val () = pushVec16 (out, iv)
    in ByteBuf.toVector out end

  fun decodeCertAuthorities data =
    let
      val r = newRd data
      val inner = rdVec16 r
      val () = checkEnd (r, "certificate_authorities")
      val ir = newRd inner
      fun lp acc =
        if rem ir = 0 then List.rev acc
        else
          let val nm = rdVec16 ir
          in if Word8Vector.length nm = 0 then decodeErr "empty DN in certificate_authorities" else lp (nm :: acc) end
    in lp [] end

  fun encodeEarlyDataNst maxBytes =
    let val b = ByteBuf.new 4 in pushW32 (b, Word32.fromInt (Int.max (0, maxBytes))); ByteBuf.toVector b end

  fun decodeEarlyDataNst data =
    let
      val r = newRd data
      val w = rdW32 r
      val () = checkEnd (r, "early_data(NST)")
    in
      if Word32.> (w, 0w1073741824) then 1073741824 else Word32.toInt w
    end

  fun encodeRenegInfo bs =
    let val b = ByteBuf.new (1 + Word8Vector.length bs) in pushVec8 (b, bs); ByteBuf.toVector b end

  fun decodeRenegInfo data =
    let val r = newRd data val bs = rdVec8 r val () = checkEnd (r, "renegotiation_info") in bs end

  fun encodeEcPointFormats () = Word8Vector.fromList [0w1, 0w0]

  (* ---- Handshake Message Codecs ---- *)

  fun encodeClientHelloBody (ch : client_hello) : Word8Vector.vector =
    let
      val b = ByteBuf.new 256
      val () = pushW16 (b, #legacyVersion ch)
      val () = ByteBuf.pushBytes (b, #random ch)
      val () = pushVec8 (b, #legacySessionId ch)
      val () = pushU16 (b, 2 * length (#cipherSuites ch))
      val () = List.app (fn cs => pushW16 (b, cs)) (#cipherSuites ch)
      val () = pushU8 (b, length (#compressionMethods ch))
      val () = List.app (fn cm => ByteBuf.pushByte (b, cm)) (#compressionMethods ch)
      val () = if null (#extensions ch) then () else ByteBuf.pushBytes (b, encodeExtsBlock (#extensions ch))
    in ByteBuf.toVector b end

  fun encodeClientHello ch = frameHandshake (hsClientHello, encodeClientHelloBody ch)

  fun encodeClientHelloWithPsk {base : client_hello, identities, binderLens, computeBinders} =
    let
      val zeroBinders = List.map (fn n => Word8Vector.tabulate (n, fn _ => 0w0)) binderLens
      val dummyPskData = encodePskClient {identities = identities, binders = zeroBinders}
      val bindersTotalBytes = 2 + List.foldl (fn (n, acc) => acc + 1 + n) 0 binderLens
      val nonPskExts = List.filter (fn e => #extType e <> extPreSharedKey) (#extensions base)
      val dummyCh : client_hello = {
        legacyVersion = #legacyVersion base,
        random = #random base,
        legacySessionId = #legacySessionId base,
        cipherSuites = #cipherSuites base,
        compressionMethods = #compressionMethods base,
        extensions = nonPskExts @ [{extType = extPreSharedKey, data = dummyPskData}],
        pskBindersBytes = SOME bindersTotalBytes
      }
      val dummyFramed = encodeClientHello dummyCh
      val truncLen = Word8Vector.length dummyFramed - bindersTotalBytes
      val truncBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (dummyFramed, 0, SOME truncLen))
      val realBinders = computeBinders truncBytes
      val () =
        if length realBinders <> length binderLens
           orelse not (ListPair.all (fn (bn, l) => Word8Vector.length bn = l) (realBinders, binderLens)) then
          illegalErr "computed PSK binder lengths do not match binderLens"
        else ()
      val realPskData = encodePskClient {identities = identities, binders = realBinders}
      val realCh : client_hello = {
        legacyVersion = #legacyVersion base,
        random = #random base,
        legacySessionId = #legacySessionId base,
        cipherSuites = #cipherSuites base,
        compressionMethods = #compressionMethods base,
        extensions = nonPskExts @ [{extType = extPreSharedKey, data = realPskData}],
        pskBindersBytes = SOME bindersTotalBytes
      }
    in encodeClientHello realCh end

  fun decodeClientHello body : client_hello =
    let
      val r = newRd body
      val legacyVer = rdW16 r
      val random = rdBytes (r, 32)
      val sid = rdVec8 r
      val () = if Word8Vector.length sid > 32 then decodeErr "ClientHello legacy_session_id > 32 bytes" else ()
      val csRaw = rdVec16 r
      val csLen = Word8Vector.length csRaw
      val () = if csLen < 2 orelse csLen mod 2 <> 0 then decodeErr "invalid ClientHello cipher_suites length" else ()
      val csr = newRd csRaw
      fun lpCs acc = if rem csr = 0 then List.rev acc else lpCs (rdW16 csr :: acc)
      val suites = lpCs []
      val cmRaw = rdVec8 r
      val () = if Word8Vector.length cmRaw = 0 then decodeErr "empty ClientHello compression_methods" else ()
      val comps = Word8Vector.foldr (op ::) [] cmRaw
      val exts = decodeExtsFrom (r, true)
      val () = checkEnd (r, "ClientHello")
      (* RFC 8446 section 4.2.11: pre_shared_key MUST be the LAST extension in ClientHello! *)
      val pskBindersBytes =
        let
          fun checkPos [] = NONE
            | checkPos [{extType, data}] =
                if extType = extPreSharedKey then SOME (#bindersTotalBytes (decodePskClient data))
                else NONE
            | checkPos ({extType, ...} :: rest) =
                if extType = extPreSharedKey then illegalErr "pre_shared_key extension MUST be last in ClientHello"
                else checkPos rest
        in checkPos exts end
    in {
      legacyVersion = legacyVer, random = random, legacySessionId = sid,
      cipherSuites = suites, compressionMethods = comps, extensions = exts,
      pskBindersBytes = pskBindersBytes
    } end

  fun encodeServerHello (sh : server_hello) =
    let
      val b = ByteBuf.new 128
      val () = pushW16 (b, #legacyVersion sh)
      val () = ByteBuf.pushBytes (b, #random sh)
      val () = pushVec8 (b, #legacySessionIdEcho sh)
      val () = pushW16 (b, #cipherSuite sh)
      val () = ByteBuf.pushByte (b, #compressionMethod sh)
      val () = if null (#extensions sh) then () else ByteBuf.pushBytes (b, encodeExtsBlock (#extensions sh))
    in frameHandshake (hsServerHello, ByteBuf.toVector b) end

  fun decodeServerHello body : server_hello =
    let
      val r = newRd body
      val legacyVer = rdW16 r
      val random = rdBytes (r, 32)
      val sid = rdVec8 r
      val () = if Word8Vector.length sid > 32 then decodeErr "ServerHello legacy_session_id_echo > 32 bytes" else ()
      val suite = rdW16 r
      val comp = rdU8 r
      val () = if comp <> 0w0 then illegalErr "ServerHello compression_method must be 0" else ()
      val exts = decodeExtsFrom (r, true)
      val () = checkEnd (r, "ServerHello")
    in {
      legacyVersion = legacyVer, random = random, legacySessionIdEcho = sid,
      cipherSuite = suite, compressionMethod = comp, extensions = exts
    } end

  fun encodeEncryptedExtensions exts = frameHandshake (hsEncryptedExtensions, encodeExtsBlock exts)

  fun decodeEncryptedExtensions body =
    let val r = newRd body val exts = decodeExtsFrom (r, false) val () = checkEnd (r, "EncryptedExtensions") in exts end

  fun encodeCertificate13 {context, entries : cert_entry13 list} =
    let
      val listBuf = ByteBuf.new 1024
      val () = List.app (fn {certDer, extensions} =>
        (pushVec24 (listBuf, certDer); ByteBuf.pushBytes (listBuf, encodeExtsBlock extensions))) entries
      val body = ByteBuf.new (4 + Word8Vector.length context + ByteBuf.length listBuf)
      val () = pushVec8 (body, context)
      val () = pushVec24 (body, ByteBuf.toVector listBuf)
    in frameHandshake (hsCertificate, ByteBuf.toVector body) end

  fun decodeCertificate13 {maxChainBytes, maxChainLen} body =
    let
      val () = if Word8Vector.length body > maxChainBytes + 2048 then limitErr "TLS 1.3 Certificate message exceeds maxCertChainBytes" else ()
      val r = newRd body
      val ctx = rdVec8 r
      val listBytes = rdVec24 r
      val () = checkEnd (r, "Certificate(1.3)")
      val () = if Word8Vector.length listBytes > maxChainBytes then limitErr "certificate_list exceeds maxCertChainBytes" else ()
      val lr = newRd listBytes
      fun lp (acc, cnt) =
        if rem lr = 0 then List.rev acc
        else if cnt >= maxChainLen then limitErr "certificate chain length exceeds maxCertChainLen"
        else
          let
            val der = rdVec24 lr
            val () = if Word8Vector.length der = 0 then decodeErr "empty cert_data in Certificate" else ()
            val exts = decodeExtsFrom (lr, false)
          in lp ({certDer = der, extensions = exts} :: acc, cnt + 1) end
    in {context = ctx, entries = lp ([], 0)} end

  fun encodeCertificate12 certs =
    let
      val listBuf = ByteBuf.new 1024
      val () = List.app (fn c => pushVec24 (listBuf, c)) certs
      val body = ByteBuf.new (3 + ByteBuf.length listBuf)
      val () = pushVec24 (body, ByteBuf.toVector listBuf)
    in frameHandshake (hsCertificate, ByteBuf.toVector body) end

  fun decodeCertificate12 {maxChainBytes, maxChainLen} body =
    let
      val () = if Word8Vector.length body > maxChainBytes + 16 then limitErr "TLS 1.2 Certificate message exceeds maxCertChainBytes" else ()
      val r = newRd body
      val listBytes = rdVec24 r
      val () = checkEnd (r, "Certificate(1.2)")
      val () = if Word8Vector.length listBytes > maxChainBytes then limitErr "certificate_list exceeds maxCertChainBytes" else ()
      val lr = newRd listBytes
      fun lp (acc, cnt) =
        if rem lr = 0 then List.rev acc
        else if cnt >= maxChainLen then limitErr "certificate chain length exceeds maxCertChainLen"
        else
          let val der = rdVec24 lr
          in if Word8Vector.length der = 0 then decodeErr "empty cert_data in TLS 1.2 Certificate" else lp (der :: acc, cnt + 1) end
    in lp ([], 0) end

  fun encodeCertificateVerify {sigScheme, sigBytes} =
    let val b = ByteBuf.new (4 + Word8Vector.length sigBytes)
    in pushW16 (b, sigScheme); pushVec16 (b, sigBytes); frameHandshake (hsCertificateVerify, ByteBuf.toVector b) end

  fun decodeCertificateVerify body =
    let
      val r = newRd body
      val sc = rdW16 r
      val sg = rdVec16 r
      val () = checkEnd (r, "CertificateVerify")
      val () = if Word8Vector.length sg = 0 then decodeErr "empty CertificateVerify signature" else ()
    in {sigScheme = sc, sigBytes = sg} end

  fun encodeCertificateRequest13 ({context, extensions} : cert_request13) =
    let
      val b = ByteBuf.new 64
      val () = pushVec8 (b, context)
      val () = ByteBuf.pushBytes (b, encodeExtsBlock extensions)
    in frameHandshake (hsCertificateRequest, ByteBuf.toVector b) end

  fun decodeCertificateRequest13 body : cert_request13 =
    let
      val r = newRd body
      val ctx = rdVec8 r
      val exts = decodeExtsFrom (r, false)
      val () = checkEnd (r, "CertificateRequest(1.3)")
    in {context = ctx, extensions = exts} end

  fun encodeCertificateRequest12 ({certTypes, sigSchemes, authorities} : cert_request12) =
    let
      val b = ByteBuf.new 128
      val () = pushU8 (b, length certTypes)
      val () = List.app (fn t => ByteBuf.pushByte (b, t)) certTypes
      val () = pushU16 (b, 2 * length sigSchemes)
      val () = List.app (fn s => pushW16 (b, s)) sigSchemes
      val aBuf = ByteBuf.new 64
      val () = List.app (fn dn => pushVec16 (aBuf, dn)) authorities
      val () = pushVec16 (b, ByteBuf.toVector aBuf)
    in frameHandshake (hsCertificateRequest, ByteBuf.toVector b) end

  fun decodeCertificateRequest12 body : cert_request12 =
    let
      val r = newRd body
      val ctRaw = rdVec8 r
      val () = if Word8Vector.length ctRaw = 0 then decodeErr "empty certificate_types in TLS 1.2 CertificateRequest" else ()
      val certTypes = Word8Vector.foldr (op ::) [] ctRaw
      val ssRaw = rdVec16 r
      val () = if Word8Vector.length ssRaw < 2 orelse Word8Vector.length ssRaw mod 2 <> 0 then decodeErr "invalid supported_signature_algorithms" else ()
      val ssr = newRd ssRaw
      fun lpSs acc = if rem ssr = 0 then List.rev acc else lpSs (rdW16 ssr :: acc)
      val sigSchemes = lpSs []
      val auRaw = rdVec16 r
      val () = checkEnd (r, "CertificateRequest(1.2)")
      val aur = newRd auRaw
      fun lpAu acc =
        if rem aur = 0 then List.rev acc
        else
          let val dn = rdVec16 aur
          in if Word8Vector.length dn = 0 then decodeErr "empty DN in TLS 1.2 CertificateRequest" else lpAu (dn :: acc) end
    in {certTypes = certTypes, sigSchemes = sigSchemes, authorities = lpAu []} end

  fun encodeServerKeyExchangeEcdhe {namedCurve, publicPoint, sigScheme, sigBytes} =
    let
      val b = ByteBuf.new (8 + Word8Vector.length publicPoint + Word8Vector.length sigBytes)
      val () = pushU8 (b, 3) (* named_curve *)
      val () = pushW16 (b, namedCurve)
      val () = pushVec8 (b, publicPoint)
      val () = pushW16 (b, sigScheme)
      val () = pushVec16 (b, sigBytes)
    in frameHandshake (hsServerKeyExchange, ByteBuf.toVector b) end

  fun decodeServerKeyExchangeEcdhe body : server_key_exchange_ecdhe =
    let
      val r = newRd body
      val curveType = Word8.toInt (rdU8 r)
      val () = if curveType <> 3 then illegalErr "unsupported ServerKeyExchange EC curve_type (only named_curve=3)" else ()
      val namedCurve = rdW16 r
      val publicPoint = rdVec8 r
      val () = if Word8Vector.length publicPoint = 0 then decodeErr "empty ECDHE public point" else ()
      val paramsEnd = !(#pos r)
      val paramsBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (body, 0, SOME paramsEnd))
      val sigScheme = rdW16 r
      val sg = rdVec16 r
      val () = checkEnd (r, "ServerKeyExchange")
      val () = if Word8Vector.length sg = 0 then decodeErr "empty ServerKeyExchange signature" else ()
    in {namedCurve = namedCurve, publicPoint = publicPoint, paramsBytes = paramsBytes, sigScheme = sigScheme, sigBytes = sg} end

  fun encodeClientKeyExchangeEcdhe point =
    let val b = ByteBuf.new (1 + Word8Vector.length point)
    in pushVec8 (b, point); frameHandshake (hsClientKeyExchange, ByteBuf.toVector b) end

  fun decodeClientKeyExchangeEcdhe body =
    let
      val r = newRd body
      val pt = rdVec8 r
      val () = checkEnd (r, "ClientKeyExchange")
      val () = if Word8Vector.length pt = 0 then decodeErr "empty ClientKeyExchange ECDHE point" else ()
    in pt end

  fun encodeCertificateStatus12 ocspDer =
    frameHandshake (hsCertificateStatus, encodeStatusRequestOcsp ocspDer)

  fun decodeCertificateStatus12 body =
    case decodeStatusRequestOcsp body of
      SOME der => der
    | NONE => decodeErr "empty CertificateStatus OCSP response"

  fun encodeNewSessionTicket13 (nst : new_session_ticket13) =
    let
      val b = ByteBuf.new (32 + Word8Vector.length (#ticket nst))
      val () = pushW32 (b, #lifetimeSecs nst)
      val () = pushW32 (b, #ageAdd nst)
      val () = pushVec8 (b, #nonce nst)
      val () = pushVec16 (b, #ticket nst)
      val () = ByteBuf.pushBytes (b, encodeExtsBlock (#extensions nst))
    in frameHandshake (hsNewSessionTicket, ByteBuf.toVector b) end

  fun decodeNewSessionTicket13 body : new_session_ticket13 =
    let
      val r = newRd body
      val life = rdW32 r
      val ageAdd = rdW32 r
      val nonce = rdVec8 r
      val ticket = rdVec16 r
      val () = if Word8Vector.length ticket = 0 then decodeErr "empty NewSessionTicket ticket" else ()
      val exts = decodeExtsFrom (r, false)
      val () = checkEnd (r, "NewSessionTicket(1.3)")
    in {lifetimeSecs = life, ageAdd = ageAdd, nonce = nonce, ticket = ticket, extensions = exts} end

  fun encodeNewSessionTicket12 ({lifetimeHint, ticket} : new_session_ticket12) =
    let
      val b = ByteBuf.new (6 + Word8Vector.length ticket)
      val () = pushW32 (b, lifetimeHint)
      val () = pushVec16 (b, ticket)
    in frameHandshake (hsNewSessionTicket, ByteBuf.toVector b) end

  fun decodeNewSessionTicket12 body : new_session_ticket12 =
    let
      val r = newRd body
      val life = rdW32 r
      val ticket = rdVec16 r
      val () = checkEnd (r, "NewSessionTicket(1.2)")
    in {lifetimeHint = life, ticket = ticket} end

  fun encodeFinished verifyData = frameHandshake (hsFinished, verifyData)

  fun encodeKeyUpdate req =
    frameHandshake (hsKeyUpdate, Word8Vector.fromList [if req then 0w1 else 0w0])

  fun decodeKeyUpdate body =
    if Word8Vector.length body <> 1 then decodeErr "KeyUpdate length must be 1"
    else
      case Word8.toInt (Word8Vector.sub (body, 0)) of
        0 => false
      | 1 => true
      | _ => illegalErr "invalid KeyUpdate request_update value"
end
