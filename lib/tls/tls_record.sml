(* TlsRecord: TLS 1.3 and TLS 1.2 AEAD record protection using pre-expanded
   CryptoAead.ctx plus bounded streaming deframer (docs/plans/lib/tls.md, M3).

   Implements: TLS_RECORD *)
structure TlsRecord :> TLS_RECORD =
struct
  val maxPlaintextLen = 16384
  val maxTls13CiphertextLen = 16384 + 256
  val maxTls12CiphertextLen = 16384 + 1024

  (* Safe AEAD key-update threshold (RFC 8446 section 5.5: 2^23 = 8,388,608 records, well below AES-GCM 2^24.5 limit) *)
  val softRecordLimit : Word64.word = 0w8388608
  val hardRecordLimit : Word64.word = 0wxFFFFFFFFFFFFFFFE

  datatype mode =
      Plain
    | Tls13 of {ctx : CryptoAead.ctx, iv12 : Word8Vector.vector}
    | Tls12Gcm of {ctx : CryptoAead.ctx, salt4 : Word8Vector.vector, explicitCtr : Word64.word ref}
    | Tls12ChaCha of {ctx : CryptoAead.ctx, iv12 : Word8Vector.vector}

  type cipher_state = {
    mode : mode,
    seq : Word64.word ref
  }

  type record = {
    contentType : TlsWire.content_type,
    legacyVersion : Word16.word,
    fragment : Word8Vector.vector
  }

  type deframer = {
    maxCtLen : int ref,
    headChunk : Word8Vector.vector option ref,
    chunks : Word8Vector.vector Queue.t ref,
    total : int ref,
    headOff : int ref
  }

  fun alertErr (a, code, msg) = TlsError.raiseError (TlsError.LocalAlert a, code, msg)

  fun plaintextState () : cipher_state = {mode = Plain, seq = ref 0w0}

  fun tls13State {aead, key, iv} : cipher_state =
    if Word8Vector.length iv <> 12 then
      TlsError.raiseError (TlsError.InvalidConfig "TLS 1.3 IV must be 12 bytes", "TLS-REC-IV", "TLS 1.3 IV must be 12 bytes")
    else {mode = Tls13 {ctx = CryptoAead.prepare (aead, key), iv12 = iv}, seq = ref 0w0}

  fun tls12AeadState {aead, key, implicitIv, explicitNonceStart} : cipher_state =
    case aead of
      CryptoAead.ChaCha20Poly1305 =>
        if Word8Vector.length implicitIv <> 12 then
          TlsError.raiseError (TlsError.InvalidConfig "TLS 1.2 ChaCha20 IV must be 12 bytes", "TLS-REC-IV", "TLS 1.2 ChaCha20 IV must be 12 bytes")
        else {mode = Tls12ChaCha {ctx = CryptoAead.prepare (aead, key), iv12 = implicitIv}, seq = ref 0w0}
    | _ =>
        if Word8Vector.length implicitIv <> 4 then
          TlsError.raiseError (TlsError.InvalidConfig "TLS 1.2 GCM salt must be 4 bytes", "TLS-REC-IV", "TLS 1.2 GCM salt must be 4 bytes")
        else {mode = Tls12Gcm {ctx = CryptoAead.prepare (aead, key), salt4 = implicitIv, explicitCtr = ref explicitNonceStart}, seq = ref 0w0}

  fun isEncrypted ({mode = Plain, ...} : cipher_state) = false
    | isEncrypted _ = true

  fun seqNum ({seq, ...} : cipher_state) = !seq

  fun needsKeyUpdate ({mode = Tls13 _, seq} : cipher_state) = !seq >= softRecordLimit
    | needsKeyUpdate _ = false

  fun bumpSeq (seq : Word64.word ref) : Word64.word =
    let val cur = !seq
    in
      if cur >= hardRecordLimit then
        alertErr (TlsError.InternalError, "TLS-SEQ-WRAP", "TLS 64-bit record sequence number exhausted")
      else (seq := Word64.+ (cur, 0w1); cur)
    end

  fun u64ToBytes (w : Word64.word) : Word8Vector.vector =
    Word8Vector.tabulate (8, fn i =>
      let val sh = Word.fromInt ((7 - i) * 8)
      in Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF))) end)

  (* RFC 8446 section 5.3 & RFC 7905: 12-byte nonce = iv12 XOR (0x00000000 || seq64BE) *)
  fun xorNonce12 (iv12 : Word8Vector.vector, seq : Word64.word) : Word8Vector.vector =
    let val sb = u64ToBytes seq
    in Word8Vector.tabulate (12, fn i =>
         if i < 4 then Word8Vector.sub (iv12, i)
         else Word8.xorb (Word8Vector.sub (iv12, i), Word8Vector.sub (sb, i - 4))) end

  fun makeRecordHeader (ctByte : Word8.word, ver : Word16.word, len : int) : Word8Vector.vector =
    Word8Vector.fromList [
      ctByte,
      Word8.fromInt (Word16.toInt ver div 256),
      Word8.fromInt (Word16.toInt ver mod 256),
      Word8.fromInt (len div 256),
      Word8.fromInt (len mod 256)
    ]

  fun makeTls12Aad (seq : Word64.word, ctByte : Word8.word, ver : Word16.word, ptLen : int) : Word8Vector.vector =
    Word8Vector.concat [u64ToBytes seq, makeRecordHeader (ctByte, ver, ptLen)]

  fun sealRecord {state = {mode, seq} : cipher_state, contentType, legacyVersion, plaintext, padLen} =
    let
      val ptLen = Word8Vector.length plaintext
      val () = if ptLen > maxPlaintextLen then alertErr (TlsError.RecordOverflow, "TLS-SEAL-LEN", "TLS plaintext fragment exceeds 16384 bytes") else ()
      val ctByte = TlsWire.contentTypeToByte contentType
    in
      case mode of
        Plain =>
          Word8Vector.concat [makeRecordHeader (ctByte, legacyVersion, ptLen), plaintext]
      | Tls13 {ctx, iv12} =>
          let
            val pad = Int.max (0, Int.min (padLen, maxPlaintextLen - ptLen))
            val inner = Word8Vector.tabulate (ptLen + 1 + pad, fn i =>
              if i < ptLen then Word8Vector.sub (plaintext, i)
              else if i = ptLen then ctByte
              else 0w0)
            val tagLen = CryptoAead.tagLen (CryptoAead.algOf ctx)
            val ctTotal = Word8Vector.length inner + tagLen
            val aad = makeRecordHeader (0w23, 0wx0303, ctTotal)
            val s = bumpSeq seq
            val nonce = xorNonce12 (iv12, s)
            val {ciphertext, tag} = CryptoAead.sealCtx (ctx, {nonce = nonce, aad = aad, plaintext = inner})
          in Word8Vector.concat [aad, ciphertext, tag] end
      | Tls12Gcm {ctx, salt4, explicitCtr} =>
          let
            val s = bumpSeq seq
            val expVal = !explicitCtr
            val () = explicitCtr := Word64.+ (expVal, 0w1)
            val expBytes = u64ToBytes expVal
            val nonce = Word8Vector.concat [salt4, expBytes]
            val aad = makeTls12Aad (s, ctByte, 0wx0303, ptLen)
            val {ciphertext, tag} = CryptoAead.sealCtx (ctx, {nonce = nonce, aad = aad, plaintext = plaintext})
            val payloadLen = 8 + Word8Vector.length ciphertext + Word8Vector.length tag
            val hdr = makeRecordHeader (ctByte, 0wx0303, payloadLen)
          in Word8Vector.concat [hdr, expBytes, ciphertext, tag] end
      | Tls12ChaCha {ctx, iv12} =>
          let
            val s = bumpSeq seq
            val nonce = xorNonce12 (iv12, s)
            val aad = makeTls12Aad (s, ctByte, 0wx0303, ptLen)
            val {ciphertext, tag} = CryptoAead.sealCtx (ctx, {nonce = nonce, aad = aad, plaintext = plaintext})
            val payloadLen = Word8Vector.length ciphertext + Word8Vector.length tag
            val hdr = makeRecordHeader (ctByte, 0wx0303, payloadLen)
          in Word8Vector.concat [hdr, ciphertext, tag] end
    end

  fun stripTls13Inner (inner : Word8Vector.vector, maxFragmentLen : int) : TlsWire.content_type * Word8Vector.vector =
    let
      val n = Word8Vector.length inner
      fun findNonZero i =
        if i < 0 then alertErr (TlsError.UnexpectedMessage, "TLS-INNER-ZERO", "TLS 1.3 inner plaintext contains no non-zero content type byte")
        else if Word8Vector.sub (inner, i) <> 0w0 then i
        else findNonZero (i - 1)
      val idx = findNonZero (n - 1)
      val realCt =
        case TlsWire.contentTypeFromByte (Word8Vector.sub (inner, idx)) of
          SOME ct => ct
        | NONE => alertErr (TlsError.UnexpectedMessage, "TLS-INNER-CT", "invalid TLS 1.3 inner ContentType")
      val () =
        if idx > maxFragmentLen orelse (maxFragmentLen < maxPlaintextLen andalso n > maxFragmentLen) then
          alertErr (TlsError.RecordOverflow, "TLS-INNER-OVERFLOW", "TLS 1.3 decrypted plaintext exceeds record_size_limit")
        else ()
      val content = Word8VectorSlice.vector (Word8VectorSlice.slice (inner, 0, SOME idx))
    in (realCt, content) end

  fun openRecord {state = {mode, seq} : cipher_state, maxFragmentLen, rawRecord = {contentType, legacyVersion, fragment}} =
    let val fragLen = Word8Vector.length fragment
    in
      case mode of
        Plain =>
          if fragLen > maxPlaintextLen then
            alertErr (TlsError.RecordOverflow, "TLS-PLAIN-OVERFLOW", "plaintext record exceeds 16384 bytes")
          else {contentType = contentType, legacyVersion = legacyVersion, fragment = fragment}
      | Tls13 {ctx, iv12} =>
          (* RFC 8446 section 5.2: outer record type MUST be ApplicationData (23); CCS is handled before calling openRecord! *)
          if contentType <> TlsWire.CtApplicationData then
            alertErr (TlsError.UnexpectedMessage, "TLS-13-OUTER-CT", "encrypted TLS 1.3 record must have outer type application_data(23)")
          else if fragLen > maxTls13CiphertextLen then
            alertErr (TlsError.RecordOverflow, "TLS-13-CT-OVERFLOW", "TLS 1.3 ciphertext record exceeds 16640 bytes")
          else
            let
              val tagLen = CryptoAead.tagLen (CryptoAead.algOf ctx)
            in
              if fragLen < tagLen + 1 then
                alertErr (TlsError.BadRecordMac, "TLS-13-SHORT", "TLS 1.3 ciphertext shorter than tag + content type")
              else
                let
                  val ctLen = fragLen - tagLen
                  val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, 0, SOME ctLen))
                  val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, ctLen, SOME tagLen))
                  val aad = makeRecordHeader (0w23, legacyVersion, fragLen)
                  val s = !seq
                  val () =
                    if s >= hardRecordLimit then
                      alertErr (TlsError.InternalError, "TLS-SEQ-WRAP", "TLS 64-bit record sequence number exhausted")
                    else ()
                  val nonce = xorNonce12 (iv12, s)
                in
                  case CryptoAead.openCtx (ctx, {nonce = nonce, aad = aad, ciphertext = ct, tag = tag}) of
                    NONE => alertErr (TlsError.BadRecordMac, "TLS-13-BAD-MAC", "TLS 1.3 record AEAD authentication failed")
                  | SOME inner =>
                      let
                        val () = seq := Word64.+ (s, 0w1)
                        val (realCt, pt) = stripTls13Inner (inner, maxFragmentLen)
                      in {contentType = realCt, legacyVersion = legacyVersion, fragment = pt} end
                end
            end
      | Tls12Gcm {ctx, salt4, ...} =>
          if fragLen > maxTls12CiphertextLen then
            alertErr (TlsError.RecordOverflow, "TLS-12-CT-OVERFLOW", "TLS 1.2 ciphertext exceeds 17408 bytes")
          else if fragLen < 8 + 16 then
            alertErr (TlsError.BadRecordMac, "TLS-12-SHORT", "TLS 1.2 AES-GCM record shorter than 24 bytes")
          else
            let
              val expNonce = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, 0, SOME 8))
              val ptLen = fragLen - 24
              val () = if ptLen > maxFragmentLen then alertErr (TlsError.RecordOverflow, "TLS-12-PT-OVERFLOW", "TLS 1.2 plaintext exceeds limit") else ()
              val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, 8, SOME ptLen))
              val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, 8 + ptLen, SOME 16))
              val s = bumpSeq seq
              val nonce = Word8Vector.concat [salt4, expNonce]
              val aad = makeTls12Aad (s, TlsWire.contentTypeToByte contentType, legacyVersion, ptLen)
            in
              case CryptoAead.openCtx (ctx, {nonce = nonce, aad = aad, ciphertext = ct, tag = tag}) of
                NONE => alertErr (TlsError.BadRecordMac, "TLS-12-BAD-MAC", "TLS 1.2 AES-GCM authentication failed")
              | SOME pt => {contentType = contentType, legacyVersion = legacyVersion, fragment = pt}
            end
      | Tls12ChaCha {ctx, iv12} =>
          if fragLen > maxTls12CiphertextLen then
            alertErr (TlsError.RecordOverflow, "TLS-12-CT-OVERFLOW", "TLS 1.2 ciphertext exceeds 17408 bytes")
          else if fragLen < 16 then
            alertErr (TlsError.BadRecordMac, "TLS-12-SHORT", "TLS 1.2 ChaCha20 record shorter than 16-byte tag")
          else
            let
              val ptLen = fragLen - 16
              val () = if ptLen > maxFragmentLen then alertErr (TlsError.RecordOverflow, "TLS-12-PT-OVERFLOW", "TLS 1.2 plaintext exceeds limit") else ()
              val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, 0, SOME ptLen))
              val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (fragment, ptLen, SOME 16))
              val s = bumpSeq seq
              val nonce = xorNonce12 (iv12, s)
              val aad = makeTls12Aad (s, TlsWire.contentTypeToByte contentType, legacyVersion, ptLen)
            in
              case CryptoAead.openCtx (ctx, {nonce = nonce, aad = aad, ciphertext = ct, tag = tag}) of
                NONE => alertErr (TlsError.BadRecordMac, "TLS-12-BAD-MAC", "TLS 1.2 ChaCha20-Poly1305 authentication failed")
              | SOME pt => {contentType = contentType, legacyVersion = legacyVersion, fragment = pt}
            end
    end

  (* ---- Bounded 1-byte Streaming Record Deframer ---- *)

  fun newDeframer {maxCiphertextLen} : deframer = {
    maxCtLen = ref (Int.max (64, maxCiphertextLen)),
    headChunk = ref NONE,
    chunks = ref Queue.empty,
    total = ref 0,
    headOff = ref 0
  }

  fun setMaxCiphertextLen ({maxCtLen, ...} : deframer, n) =
    maxCtLen := Int.max (64, n)

  fun bufferedBytes ({total, ...} : deframer) = !total

  fun feedDeframer ({headChunk, chunks, total, ...} : deframer, sl : Word8VectorSlice.slice) =
    let val n = Word8VectorSlice.length sl
    in
      if n = 0 then ()
      else
        let val v = Word8VectorSlice.vector sl
        in
          if isSome (!headChunk) then chunks := Queue.enqueue (!chunks, v)
          else headChunk := SOME v;
          total := !total + n
        end
    end

  fun peekBytes ({headChunk, chunks, headOff, ...} : deframer, count : int) : Word8Vector.vector =
    let
      val out = Word8Array.array (count, 0w0)
      fun copySlice (c, off, done) =
        let
          val avail = Word8Vector.length c - off
          val take = Int.min (avail, count - done)
          val () = Word8ArraySlice.copyVec {
            src = Word8VectorSlice.slice (c, off, SOME take),
            dst = out, di = done
          }
        in done + take end
      fun walkQ (q, done) =
        if done >= count then ()
        else
          case Queue.dequeue q of
            NONE => ()
          | SOME (c, rest) => walkQ (rest, copySlice (c, 0, done))
      val done0 =
        case !headChunk of
          NONE => 0
        | SOME c => copySlice (c, !headOff, 0)
    in walkQ (!chunks, done0); Word8Array.vector out end

  fun consumeBytes ({headChunk, chunks, total, headOff, ...} : deframer, count : int) =
    let
      fun drop (curHead, q, off, left) =
        if left = 0 then (curHead, q, off)
        else
          case curHead of
            SOME c =>
              let val avail = Word8Vector.length c - off
              in
                if left < avail then (SOME c, q, off + left)
                else
                  (case Queue.dequeue q of
                     NONE => (NONE, q, 0)
                   | SOME (nxt, rest) => drop (SOME nxt, rest, 0, left - avail))
              end
          | NONE => (NONE, q, 0)
      val (h', q', off') = drop (!headChunk, !chunks, !headOff, count)
    in headChunk := h'; chunks := q'; headOff := off'; total := !total - count end

  fun nextRecord (df as {maxCtLen, total, ...} : deframer) : record option =
    if !total < 5 then NONE
    else
      let
        val hdr = peekBytes (df, 5)
        val ctByte = Word8Vector.sub (hdr, 0)
        val maj = Word8.toInt (Word8Vector.sub (hdr, 1))
        val min = Word8.toInt (Word8Vector.sub (hdr, 2))
        val len = Word8.toInt (Word8Vector.sub (hdr, 3)) * 256 + Word8.toInt (Word8Vector.sub (hdr, 4))
        val ct =
          case TlsWire.contentTypeFromByte ctByte of
            SOME c => c
          | NONE => alertErr (TlsError.UnexpectedMessage, "TLS-REC-CT", "unknown TLS record content type " ^ Int.toString (Word8.toInt ctByte))
        val () =
          if maj <> 3 orelse min > 4 then
            alertErr (TlsError.ProtocolVersion, "TLS-REC-VER", "invalid TLS record legacy version")
          else ()
        val () =
          if len > !maxCtLen then
            alertErr (TlsError.RecordOverflow, "TLS-REC-OVERFLOW", "TLS record length " ^ Int.toString len ^ " exceeds maximum " ^ Int.toString (!maxCtLen))
          else ()
      in
        if !total < 5 + len then NONE
        else
          let
            val () = consumeBytes (df, 5)
            val frag = if len = 0 then Word8Vector.fromList [] else peekBytes (df, len)
            val () = if len > 0 then consumeBytes (df, len) else ()
            val ver = Word16.fromInt (maj * 256 + min)
          in SOME {contentType = ct, legacyVersion = ver, fragment = frag} end
      end
end
