(* CryptoRandom: fail-closed OS CSPRNG over Runtime.randomBytes and NIST
   SP 800-90A HMAC_DRBG(SHA-256) (docs/plans/lib/pki.md, M2).

   Implements: CRYPTO_RANDOM *)
structure CryptoRandom :> CRYPTO_RANDOM =
struct
  type drbg = {
    k : Word8Vector.vector ref,
    v : Word8Vector.vector ref,
    reseedCounter : Word64.word ref
  }

  (* NIST SP 800-90A Table 2: HMAC_DRBG reseed interval = 2^48 requests. *)
  val maxReseedCounter : Word64.word = 0wx0001000000000000

  datatype source =
      OsRandom
    | Drbg of drbg

  exception EntropyUnavailable of string

  val zero1 = Word8Vector.fromList [0w0]
  val one1 = Word8Vector.fromList [0w1]

  fun osBytes (n : int) : Word8Vector.vector =
    if n < 0 then raise Size
    else if n = 0 then Word8Vector.fromList []
    else
      let
        val s = Runtime.randomBytes n
      in
        if String.size s <> n then
          raise EntropyUnavailable ("operating system failed to provide " ^ Int.toString n ^ " cryptographic random bytes")
        else Byte.stringToBytes s
      end

  fun hmac (key : Word8Vector.vector, parts : Word8Vector.vector list) : Word8Vector.vector =
    HmacSha256.macParts {key = key, parts = parts}

  (* NIST SP 800-90A section 10.1.2.2 HMAC_DRBG_Update *)
  fun drbgUpdate (d : drbg, provided : Word8Vector.vector list) : unit =
    let
      val nonEmpty = List.exists (fn bv => Word8Vector.length bv > 0) provided
      val k1 = hmac (!(#k d), !(#v d) :: zero1 :: provided)
      val v1 = hmac (k1, [!(#v d)])
    in
      if not nonEmpty then
        (#k d := k1; #v d := v1)
      else
        let
          val k2 = hmac (k1, v1 :: one1 :: provided)
          val v2 = hmac (k2, [v1])
        in
          #k d := k2;
          #v d := v2
        end
    end

  fun newHmacDrbg {entropy, nonce, personalization} : drbg =
    if Word8Vector.length entropy < 16 then raise Size
    else
      let
        val d : drbg = {
          k = ref (Word8Vector.tabulate (32, fn _ => 0w0)),
          v = ref (Word8Vector.tabulate (32, fn _ => 0w1)),
          reseedCounter = ref 0w1
        }
        val () = drbgUpdate (d, [entropy, nonce, personalization])
      in
        d
      end

  fun drbgFromSeed (seed : Word8Vector.vector) : source =
    let
      val ent = if Word8Vector.length seed >= 32 then seed else Sha256.digest seed
    in
      Drbg (newHmacDrbg {entropy = ent, nonce = Word8Vector.fromList [], personalization = Byte.stringToBytes "RuneCryptoDRBG"})
    end

  fun reseedDrbg (d : drbg, entropy : Word8Vector.vector, additional : Word8Vector.vector) : unit =
    if Word8Vector.length entropy < 16 then raise Size
    else
      (drbgUpdate (d, [entropy, additional]);
       #reseedCounter d := 0w1)

  fun drbgGenerate (d : drbg, n : int) : Word8Vector.vector =
    if n < 0 then raise Size
    else if Word64.> (!(#reseedCounter d), maxReseedCounter) then
      raise EntropyUnavailable "HMAC_DRBG reseed interval exceeded"
    else if n = 0 then Word8Vector.fromList []
    else
      let
        val chunks = (n + 31) div 32
        fun loop (0, accRev) =
              let
                val () = drbgUpdate (d, [])
                val () = #reseedCounter d := Word64.+ (!(#reseedCounter d), 0w1)
                val full = Word8Vector.concat (List.rev accRev)
              in
                if Word8Vector.length full = n then full
                else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME n))
              end
          | loop (rem, accRev) =
              let
                val v' = hmac (!(#k d), [!(#v d)])
                val () = #v d := v'
              in
                loop (rem - 1, v' :: accRev)
              end
      in
        loop (chunks, [])
      end

  fun bytes (src : source) (n : int) : Word8Vector.vector =
    case src of
      OsRandom => osBytes n
    | Drbg d => drbgGenerate (d, n)

  fun bitLen (n : IntInf.int) : int =
    if IntInf.<= (n, IntInf.fromInt 0) then 0
    else IntInf.log2 n + 1

  fun bytesToIntInf (bv : Word8Vector.vector) : IntInf.int =
    Word8Vector.foldl (fn (b, acc) =>
      IntInf.+ (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt b))) (IntInf.fromInt 0) bv

  fun intInfBelow (src : source) (bound : IntInf.int) : IntInf.int =
    let
      val z = IntInf.fromInt 0
      val one = IntInf.fromInt 1
    in
      if IntInf.<= (bound, z) then raise Domain
      else if bound = one then z
      else
        let
          val bits = bitLen (IntInf.- (bound, one))
          val nBytes = (bits + 7) div 8
          val excessBits = nBytes * 8 - bits
          val topMask = Word8.>> (0wxFF, Word.fromInt excessBits)
          fun sample () =
            let
              val raw = bytes src nBytes
              val masked = Word8Vector.tabulate (nBytes, fn i =>
                if i = 0 then Word8.andb (Word8Vector.sub (raw, 0), topMask)
                else Word8Vector.sub (raw, i))
              val x = bytesToIntInf masked
            in
              if IntInf.< (x, bound) then x else sample ()
            end
        in
          sample ()
        end
    end

  fun intInfRange (src : source) (lo : IntInf.int, hi : IntInf.int) : IntInf.int =
    if IntInf.> (lo, hi) then raise Domain
    else IntInf.+ (lo, intInfBelow src (IntInf.+ (IntInf.- (hi, lo), IntInf.fromInt 1)))

  fun wipeArray (arr : Word8Array.array) : unit =
    let
      val n = Word8Array.length arr
      fun lp i = if i >= n then () else (Word8Array.update (arr, i, 0w0); lp (i + 1))
    in lp 0 end
end
