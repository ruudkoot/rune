(* TlsSession: Client/server session ticket caches, stateless AES-256-GCM
   ticket key rings, and 0-RTT anti-replay filter (docs/plans/lib/tls.md, M2).

   Implements: TLS_SESSION *)
structure TlsSession :> TLS_SESSION =
struct
  type client_ticket = {
    version : TlsTypes.version,
    cipherSuite : TlsTypes.cipher_suite,
    ticket : Word8Vector.vector,
    sessionId : Word8Vector.vector,
    secret : Word8Vector.vector,
    ageAdd : Word32.word,
    lifetimeSecs : int,
    issuedMonotonic : Time.time,
    issuedWall : DateTime.instant,
    maxEarlyData : int,
    alpnProtocol : string option,
    serverName : string option,
    extendedMasterSecret : bool,
    peerCertificates : X509.certificate list
  }

  type ticket_state = {
    version : TlsTypes.version,
    cipherSuite : TlsTypes.cipher_suite,
    secret : Word8Vector.vector,
    issuedEpochSecs : IntInf.int,
    lifetimeSecs : int,
    ageAdd : Word32.word,
    maxEarlyData : int,
    alpnProtocol : string option,
    serverName : string option,
    extendedMasterSecret : bool,
    clientCertDer : Word8Vector.vector option
  }

  type client_cache = {
    get : string -> client_ticket option,
    put : string * client_ticket -> unit,
    remove : string -> unit
  }

  structure StrKey =
  struct
    type hash_key = string
    val hash = Hash.string
    fun same (a : string, b : string) = a = b
  end

  structure StrLru = LruCacheFn (StrKey)

  type key_entry = {
    name16 : Word8Vector.vector,
    ctx : CryptoAead.ctx
  }

  type ticket_key_ring = {
    current : key_entry,
    all : key_entry list
  }

  type anti_replay = {
    windowSecs : int,
    maxEntries : int,
    seen : Time.time StringTable.table,
    order : (string * Time.time) Queue.t ref
  }

  type server_session_cache = {
    maxEntries : int,
    ttlSecs : int,
    cache : ticket_state StrLru.cache
  }

  fun inMemoryClientCache {maxEntries} : client_cache =
    let
      val cap = Int.max (1, maxEntries)
      (* Each key maps to a FIFO queue of tickets so TLS 1.3 multi-ticket servers work cleanly *)
      val cache : client_ticket list StrLru.cache = StrLru.new {maxEntries = cap, maxWeight = SOME cap}
      fun get key =
        case StrLru.find (cache, key) of
          NONE => NONE
        | SOME [] => (ignore (StrLru.remove (cache, key)); NONE)
        | SOME (t :: more) =>
            ((case #version t of
                TlsTypes.Tls13 =>
                  if null more then ignore (StrLru.remove (cache, key))
                  else StrLru.insertWeighted (cache, key, more, length more)
              | TlsTypes.Tls12 => ());
             SOME t)
      fun put (key, ticket) =
        let
          val maxPrev = Int.min (cap - 1, 3)
          val prevTs =
            case StrLru.peek (cache, key) of
              SOME ts => List.take (ts, Int.min (maxPrev, length ts))
            | NONE => []
          val nextTs = ticket :: prevTs
        in StrLru.insertWeighted (cache, key, nextTs, length nextTs) end
      fun remove key = ignore (StrLru.remove (cache, key))
    in {get = get, put = put, remove = remove} end

  fun makeKeyEntry (rawKey : Word8Vector.vector) : key_entry =
    if Word8Vector.length rawKey <> 32 then
      TlsError.raiseError (TlsError.InvalidConfig "ticket key must be 32 bytes", "TLS-TICKET-KEY", "ticket key must be 32 bytes")
    else
      let
        val h = Sha256.digest (Word8Vector.concat [Byte.stringToBytes "rune-tls-ticket-key-name-v1", rawKey])
        val name16 = Word8VectorSlice.vector (Word8VectorSlice.slice (h, 0, SOME 16))
        val ctx = CryptoAead.prepare (CryptoAead.Aes256Gcm, rawKey)
      in {name16 = name16, ctx = ctx} end

  fun newTicketKeyRing rng : ticket_key_ring =
    let val ke = makeKeyEntry (CryptoRandom.bytes rng 32)
    in {current = ke, all = [ke]} end

  fun fromTicketKeys {current, previous} : ticket_key_ring =
    let
      val c = makeKeyEntry current
      val ps = List.map makeKeyEntry previous
    in {current = c, all = c :: ps} end

  fun rotateTicketKey (rng, ring : ticket_key_ring) : ticket_key_ring =
    let
      val ke = makeKeyEntry (CryptoRandom.bytes rng 32)
      val kept = List.take (#all ring, Int.min (7, length (#all ring)))
    in {current = ke, all = ke :: kept} end

  (* Binary encoding for ticket_state *)
  fun pushU16 (buf, n) =
    (ByteBuf.pushByte (buf, Word8.fromInt ((n div 256) mod 256));
     ByteBuf.pushByte (buf, Word8.fromInt (n mod 256)))

  fun pushU32 (buf, w : Word32.word) =
    (ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))));
     ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))))

  fun pushI64 (buf, n : IntInf.int) =
    let
      val base = IntInf.fromInt 256
      fun byteAt shift =
        let val v = IntInf.andb (IntInf.~>> (n, Word.fromInt shift), IntInf.fromInt 255)
        in Word8.fromInt (IntInf.toInt v) end
      val _ = base
    in
      ByteBuf.pushByte (buf, byteAt 56);
      ByteBuf.pushByte (buf, byteAt 48);
      ByteBuf.pushByte (buf, byteAt 40);
      ByteBuf.pushByte (buf, byteAt 32);
      ByteBuf.pushByte (buf, byteAt 24);
      ByteBuf.pushByte (buf, byteAt 16);
      ByteBuf.pushByte (buf, byteAt 8);
      ByteBuf.pushByte (buf, byteAt 0)
    end

  fun pushVec16 (buf, v : Word8Vector.vector) =
    (pushU16 (buf, Word8Vector.length v); ByteBuf.pushBytes (buf, v))

  fun pushOptVec16 (buf, NONE) = ByteBuf.pushByte (buf, 0w0)
    | pushOptVec16 (buf, SOME v) = (ByteBuf.pushByte (buf, 0w1); pushVec16 (buf, v))

  fun encodeTicketState (st : ticket_state) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      val () = ByteBuf.pushByte (buf, 0w1) (* format v1 *)
      val () = pushU16 (buf, Word16.toInt (TlsTypes.versionCode (#version st)))
      val () = pushU16 (buf, Word16.toInt (TlsTypes.suiteCode (#cipherSuite st)))
      val () = pushVec16 (buf, #secret st)
      val () = pushI64 (buf, #issuedEpochSecs st)
      val () = pushU32 (buf, Word32.fromInt (Int.max (0, #lifetimeSecs st)))
      val () = pushU32 (buf, #ageAdd st)
      val () = pushU32 (buf, Word32.fromInt (Int.max (0, #maxEarlyData st)))
      val () = ByteBuf.pushByte (buf, if #extendedMasterSecret st then 0w1 else 0w0)
      val () = pushOptVec16 (buf, Option.map Byte.stringToBytes (#alpnProtocol st))
      val () = pushOptVec16 (buf, Option.map Byte.stringToBytes (#serverName st))
      val () = pushOptVec16 (buf, #clientCertDer st)
    in ByteBuf.toVector buf end

  fun decodeTicketState (v : Word8Vector.vector) : ticket_state option =
    let
      val n = Word8Vector.length v
      fun b i = Word8.toInt (Word8Vector.sub (v, i))
      fun rdU16 i = if i + 2 > n then NONE else SOME (b i * 256 + b (i + 1), i + 2)
      fun rdU32 i =
        if i + 4 > n then NONE
        else
          let
            val w = Word32.orb (Word32.<< (Word32.fromInt (b i), 0w24),
                    Word32.orb (Word32.<< (Word32.fromInt (b (i + 1)), 0w16),
                    Word32.orb (Word32.<< (Word32.fromInt (b (i + 2)), 0w8),
                                Word32.fromInt (b (i + 3)))))
          in SOME (w, i + 4) end
      fun rdI64 i =
        if i + 8 > n then NONE
        else
          let
            fun lp (k, acc) =
              if k = 8 then acc
              else lp (k + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), IntInf.fromInt (b (i + k))))
            val raw = lp (0, IntInf.fromInt 0)
            val signBit = IntInf.<< (IntInf.fromInt 1, 0w63)
            val full64 = IntInf.<< (IntInf.fromInt 1, 0w64)
            val signed = if IntInf.>= (raw, signBit) then IntInf.- (raw, full64) else raw
          in SOME (signed, i + 8) end
      fun w32ToIntClamped (w : Word32.word, hi : int) : int =
        let val hiW = Word32.fromInt hi
        in if Word32.> (w, hiW) then hi else Word32.toInt w end
      fun rdVec16 i =
        case rdU16 i of
          NONE => NONE
        | SOME (len, i1) =>
            if i1 + len > n then NONE
            else SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (v, i1, SOME len)), i1 + len)
      fun rdOptVec16 i =
        if i >= n then NONE
        else if b i = 0 then SOME (NONE, i + 1)
        else if b i = 1 then
          (case rdVec16 (i + 1) of SOME (bv, i2) => SOME (SOME bv, i2) | NONE => NONE)
        else NONE
    in
      if n < 2 orelse b 0 <> 1 then NONE
      else
        case rdU16 1 of
          NONE => NONE
        | SOME (vCode, p1) =>
          (case (TlsTypes.versionFromCode (Word16.fromInt vCode), rdU16 p1) of
             (SOME ver, SOME (sCode, p2)) =>
               (case (TlsTypes.suiteFromCode (Word16.fromInt sCode), rdVec16 p2) of
                  (SOME suite, SOME (secret, p3)) =>
                    (case rdI64 p3 of
                       SOME (issuedEpochSecs, p4) =>
                         (case rdU32 p4 of
                            SOME (lifeW, p5) =>
                              (case rdU32 p5 of
                                 SOME (ageAdd, p6) =>
                                   (case rdU32 p6 of
                                      SOME (earlyW, p7) =>
                                        if p7 >= n then NONE
                                        else
                                          let val ems = (b p7 <> 0)
                                          in
                                            case rdOptVec16 (p7 + 1) of
                                              SOME (alpnOpt, p8) =>
                                                (case rdOptVec16 p8 of
                                                   SOME (sniOpt, p9) =>
                                                     (case rdOptVec16 p9 of
                                                        SOME (certOpt, p10) =>
                                                          if p10 <> n then NONE
                                                          else SOME {
                                                            version = ver,
                                                            cipherSuite = suite,
                                                            secret = secret,
                                                            issuedEpochSecs = issuedEpochSecs,
                                                            lifetimeSecs = w32ToIntClamped (lifeW, 604800),
                                                            ageAdd = ageAdd,
                                                            maxEarlyData = w32ToIntClamped (earlyW, 1073741824),
                                                            alpnProtocol = Option.map Byte.bytesToString alpnOpt,
                                                            serverName = Option.map Byte.bytesToString sniOpt,
                                                            extendedMasterSecret = ems,
                                                            clientCertDer = certOpt
                                                          }
                                                      | NONE => NONE)
                                                 | NONE => NONE)
                                            | NONE => NONE
                                          end
                                    | NONE => NONE)
                               | NONE => NONE)
                          | NONE => NONE)
                     | NONE => NONE)
                | _ => NONE)
           | _ => NONE)
    end

  val ticketAadPrefix = Byte.stringToBytes "rune-tls-ticket-v1"

  fun sealTicket (rng, ring : ticket_key_ring, st : ticket_state) : Word8Vector.vector =
    let
      val ke = #current ring
      val nonce12 = CryptoRandom.bytes rng 12
      val aad = Word8Vector.concat [ticketAadPrefix, #name16 ke]
      val pt = encodeTicketState st
      val {ciphertext, tag} = CryptoAead.sealCtx (#ctx ke, {nonce = nonce12, aad = aad, plaintext = pt})
    in Word8Vector.concat [#name16 ke, nonce12, ciphertext, tag] end

  fun openTicket (ring : ticket_key_ring, raw : Word8Vector.vector, nowEpochSecs : IntInf.int) : ticket_state option =
    let val len = Word8Vector.length raw
    in
      if len < 16 + 12 + 16 then NONE
      else
        let
          val name16 = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME 16))
          val nonce12 = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 16, SOME 12))
          val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 28, SOME (len - 44)))
          val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, len - 16, SOME 16))
          val aad = Word8Vector.concat [ticketAadPrefix, name16]
        in
          case List.find (fn ke => ConstantTime.equalBytes (#name16 ke, name16)) (#all ring) of
            NONE => NONE
          | SOME ke =>
              (case CryptoAead.openCtx (#ctx ke, {nonce = nonce12, aad = aad, ciphertext = ct, tag = tag}) of
                 NONE => NONE
               | SOME pt =>
                   (case decodeTicketState pt of
                      NONE => NONE
                    | SOME st =>
                        let
                          val age = IntInf.- (nowEpochSecs, #issuedEpochSecs st)
                          val maxLife = IntInf.fromInt (Int.min (604800, Int.max (0, #lifetimeSecs st)))
                        in
                          if IntInf.< (age, IntInf.fromInt ~60) orelse IntInf.> (age, maxLife) then NONE
                          else SOME st
                        end))
        end
    end

  fun newAntiReplay {windowSecs, maxEntries} : anti_replay =
    {windowSecs = Int.max (1, windowSecs),
     maxEntries = Int.max (16, maxEntries),
     seen = StringTable.new 64,
     order = ref Queue.empty}

  fun checkAndRecordReplay ({windowSecs, maxEntries, seen, order} : anti_replay, key : Word8Vector.vector, nowMono : Time.time) : bool =
    let
      val hexKey = Hex.encode key
      val win = Time.fromSeconds (LargeInt.fromInt windowSecs)
      val cutoff = if Time.> (nowMono, win) then Time.- (nowMono, win) else Time.zeroTime
      fun evictExpired () =
        case Queue.peek (!order) of
          NONE => ()
        | SOME (k, t) =>
            if Time.< (t, cutoff) then
              (order := #2 (Option.valOf (Queue.dequeue (!order)));
               (case StringTable.find (seen, k) of
                  SOME t0 => if t0 = t then ignore (StringTable.remove (seen, k)) else ()
                | NONE => ());
               evictExpired ())
            else ()
      val () = evictExpired ()
      fun evictCap () =
        if StringTable.size seen < maxEntries then ()
        else
          case Queue.dequeue (!order) of
            NONE => ()
          | SOME ((k, t), rest) =>
              (order := rest;
               (case StringTable.find (seen, k) of
                  SOME t0 => if t0 = t then ignore (StringTable.remove (seen, k)) else ()
                | NONE => ());
               evictCap ())
    in
      case StringTable.find (seen, hexKey) of
        SOME _ => false
      | NONE =>
          (evictCap ();
           StringTable.insert (seen, hexKey, nowMono);
           order := Queue.enqueue (!order, (hexKey, nowMono));
           true)
    end

  fun inMemoryServerSessionCache {maxEntries, ttlSecs} : server_session_cache =
    let val cap = Int.max (1, maxEntries)
    in {maxEntries = cap, ttlSecs = Int.max (1, ttlSecs), cache = StrLru.new {maxEntries = cap, maxWeight = NONE}} end

  fun serverCachePut ({cache, ...} : server_session_cache, sid : Word8Vector.vector, st : ticket_state) =
    StrLru.insert (cache, Hex.encode sid, st)

  fun serverCacheGet ({ttlSecs, cache, ...} : server_session_cache, sid : Word8Vector.vector, nowEpochSecs : IntInf.int) =
    let
      val k = Hex.encode sid
      val maxTtl = IntInf.fromInt ttlSecs
      fun valid st =
        let
          val age = IntInf.- (nowEpochSecs, #issuedEpochSecs st)
          val life = IntInf.fromInt (Int.min (ttlSecs, #lifetimeSecs st))
        in
          not (IntInf.< (age, IntInf.fromInt ~60)) andalso not (IntInf.> (age, life)) andalso not (IntInf.> (age, maxTtl))
        end
    in
      case StrLru.find (cache, k) of
        NONE => NONE
      | SOME st =>
          if valid st then SOME st
          else (ignore (StrLru.remove (cache, k)); NONE)
    end

  fun serverCacheRemove ({cache, ...} : server_session_cache, sid : Word8Vector.vector) =
    ignore (StrLru.remove (cache, Hex.encode sid))
end
