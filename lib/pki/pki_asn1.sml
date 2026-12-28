(* Internal ASN.1 TLV helpers, safe integer/tag conversions, shared error helper,
   and RFC 7292 PKCS#12 KDF for lib/pki. Not exported outside lib/pki. *)
structure PkiAsn1 =
struct
  fun fail (k : PkiConfig.error_kind, c : string, m : string) =
    raise PkiConfig.PkiError {kind = k, code = c, message = m}

  val minIntInf : IntInf.int option = Option.map IntInf.fromInt Int.minInt
  val maxIntInf : IntInf.int option = Option.map IntInf.fromInt Int.maxInt

  fun intInfFitsInt (n : IntInf.int) : bool =
    (case minIntInf of NONE => true | SOME lo => IntInf.>= (n, lo))
    andalso (case maxIntInf of NONE => true | SOME hi => IntInf.<= (n, hi))

  fun tagNumber (tag : Asn1Tag.tag) : int option =
    let val n = #number tag
    in
      if IntInf.>= (n, IntInf.fromInt 0) andalso intInfFitsInt n then SOME (IntInf.toInt n)
      else NONE
    end

  fun intInfToInt (k : PkiConfig.error_kind, code : string, msg : string, n : IntInf.int) : int =
    if intInfFitsInt n then IntInf.toInt n
    else fail (k, code, msg)

  fun intInfToIntBounded (k : PkiConfig.error_kind, code : string, msg : string, lo : int, hi : int, n : IntInf.int) : int =
    if IntInf.< (n, IntInf.fromInt lo) orelse IntInf.> (n, IntInf.fromInt hi) then
      fail (k, code, msg)
    else IntInf.toInt n

  fun decodeOid (code : string, bytes : Word8Vector.vector) : Asn1Oid.oid =
    Asn1Oid.decodeContent bytes
    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, code, message)

  fun oidTlv (oid : Asn1Oid.oid) : Asn1.tlv =
    Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}

  fun octTlv (bs : Word8Vector.vector) : Asn1.tlv =
    Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}

  fun intInfTlv (n : IntInf.int) : Asn1.tlv =
    Asn1.toTlv Asn1Config.der (Asn1.Integer n)

  fun intTlv (n : int) : Asn1.tlv =
    intInfTlv (IntInf.fromInt n)

  fun boolTlv (b : bool) : Asn1.tlv =
    Asn1.TlvPrimitive {tag = Asn1Tag.boolTag, bytes = Word8Vector.fromList [if b then 0wxFF else 0w0]}

  val nullTlv : Asn1.tlv =
    Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}

  fun bitStringTlv (bs : Word8Vector.vector) : Asn1.tlv =
    Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], bs]}

  fun seqTlv (children : Asn1.tlv list) : Asn1.tlv =
    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = children}

  fun setTlv (children : Asn1.tlv list) : Asn1.tlv =
    Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = children}

  fun ctxTlv (n : int, children : Asn1.tlv list) : Asn1.tlv =
    Asn1.TlvConstructed {tag = Asn1Tag.context (true, n), children = children}

  fun expectSeq (code : string, msg : string) (tlv : Asn1.tlv) : Asn1.tlv list =
    case tlv of
      Asn1.TlvConstructed {tag, children} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then children
        else fail (PkiConfig.MalformedDer, code, msg)
    | _ => fail (PkiConfig.MalformedDer, code, msg)

  fun expectCtx (n : int, code : string, msg : string) (tlv : Asn1.tlv) : Asn1.tlv list =
    case tlv of
      Asn1.TlvConstructed {tag, children} =>
        if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt n then children
        else fail (PkiConfig.MalformedDer, code, msg)
    | _ => fail (PkiConfig.MalformedDer, code, msg)

  (* ---- RFC 7292 Appendix B PKCS#12 KDF ---- *)

  datatype pkcs12_id = Pkcs12Key | Pkcs12Iv | Pkcs12Mac

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val nulBmpBytes : Word8Vector.vector = Word8Vector.fromList [0w0, 0w0]

  (* RFC 7292 Appendix B.1 password encoding (UTF-16BE with surrogate pairs for
     supplementary code points >= 0x10000 and 2-byte NUL terminator; an empty
     password string encodes as two NUL bytes 0x00 0x00 per RFC 7292 B.1). *)
  fun encodeBmpPassword (pw : string) : Word8Vector.vector =
    if pw = "" then nulBmpBytes
    else if not (Utf8.isValid pw) then
      fail (PkiConfig.WrongPassword, "PKI-P12-PW", "PKCS#12 password is not valid UTF-8")
    else
      Word8Vector.concat [
        Encoding.encodeString (Encoding.Utf16BE, pw),
        nulBmpBytes
      ]

  fun pkcs12DeriveRawPw {hash : CryptoHash.alg, passwordBytes : Word8Vector.vector, salt : Word8Vector.vector,
                         iterations : int, id : pkcs12_id, dkLen : int} : Word8Vector.vector =
    if iterations < 1 orelse dkLen < 0 then
      fail (PkiConfig.PolicyViolation, "PKI-P12-KDF", "invalid PKCS#12 KDF parameters")
    else if dkLen = 0 then emptyBytes
    else
      let
        val u = CryptoHash.digestSize hash
        val v = CryptoHash.blockSize hash
        fun doHash d = CryptoHash.digest (hash, d)
        val idByte = case id of Pkcs12Key => 0w1 | Pkcs12Iv => 0w2 | Pkcs12Mac => 0w3
        val D = Word8Vector.tabulate (v, fn _ => idByte)
        fun tile (src : Word8Vector.vector) : Word8Vector.vector =
          let val len = Word8Vector.length src in
            if len = 0 then emptyBytes
            else
              let val padded = ((len + v - 1) div v) * v in
                Word8Vector.tabulate (padded, fn i => Word8Vector.sub (src, i mod len))
              end
          end
        val S = tile salt
        val P = tile passwordBytes
        val I = Word8Array.tabulate (Word8Vector.length S + Word8Vector.length P, fn i =>
          if i < Word8Vector.length S then Word8Vector.sub (S, i) else Word8Vector.sub (P, i - Word8Vector.length S))
        val c = (dkLen + u - 1) div u
        val out = ByteBuf.new (c * u)

        fun addOneBlock (bVec : Word8Vector.vector, blockOff : int) =
          let
            fun lp (k, carry) =
              if k < 0 then ()
              else
                let
                  val s = Word8.toInt (Word8Array.sub (I, blockOff + k)) + Word8.toInt (Word8Vector.sub (bVec, k)) + carry
                in
                  Word8Array.update (I, blockOff + k, Word8.fromInt (s mod 256));
                  lp (k - 1, s div 256)
                end
          in
            lp (v - 1, 1)
          end

        fun iterHash (0, cur) = cur
          | iterHash (k, cur) = iterHash (k - 1, doHash cur)

        fun step i =
          if i >= c then ()
          else
            let
              val ai = iterHash (iterations - 1, doHash (Word8Vector.concat [D, Word8Array.vector I]))
              val () = ByteBuf.pushBytes (out, ai)
              val () =
                if i + 1 < c then
                  let
                    val B = Word8Vector.tabulate (v, fn j => Word8Vector.sub (ai, j mod u))
                    val iLen = Word8Array.length I
                    fun upd off = if off >= iLen then () else (addOneBlock (B, off); upd (off + v))
                  in
                    upd 0
                  end
                else ()
            in
              step (i + 1)
            end
        val () = step 0
        val full = ByteBuf.toVector out
      in
        if Word8Vector.length full = dkLen then full
        else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME dkLen))
      end

  fun pkcs12Derive {hash, password, salt, iterations, id, dkLen} =
    pkcs12DeriveRawPw {
      hash = hash,
      passwordBytes = encodeBmpPassword password,
      salt = salt,
      iterations = iterations,
      id = id,
      dkLen = dkLen
    }
end
