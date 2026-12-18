(* Pure Standard ML ARJ Standard Garble, GOST-40, and GOST-256 / GOST-256-Long
   (ARJCRYPT) encryption and decryption codecs (docs/plans/lib/arj.md, M5).

   Implements: ARJ_CRYPTO *)
structure ArjCrypto :> ARJ_CRYPTO =
struct
  exception CryptoError of {code : string, message : string}

  type init_params = {
    mode : ArjFormat.encryption,
    password : string,
    passwordModifier : Word8.word,
    rawMtime : Word32.word
  }

  (* Exact GOST 28147-89 8x16 S-boxes from open-source ARJ 3.10.22 (gost_t.c) *)
  val gostSeed : int vector vector = Vector.fromList [
    Vector.fromList [0x01, 0x0F, 0x0D, 0x00, 0x05, 0x07, 0x0A, 0x04, 0x09, 0x02, 0x03, 0x0E, 0x06, 0x0B, 0x08, 0x0C],
    Vector.fromList [0x0D, 0x0B, 0x04, 0x01, 0x03, 0x0F, 0x05, 0x09, 0x00, 0x0A, 0x0E, 0x07, 0x06, 0x08, 0x02, 0x0C],
    Vector.fromList [0x04, 0x0B, 0x0A, 0x00, 0x07, 0x02, 0x01, 0x0D, 0x03, 0x06, 0x08, 0x05, 0x09, 0x0C, 0x0F, 0x0E],
    Vector.fromList [0x06, 0x0C, 0x07, 0x01, 0x05, 0x0F, 0x0D, 0x08, 0x04, 0x0A, 0x09, 0x0E, 0x00, 0x03, 0x0B, 0x02],
    Vector.fromList [0x07, 0x0D, 0x0A, 0x01, 0x00, 0x08, 0x09, 0x0F, 0x0E, 0x04, 0x06, 0x0C, 0x0B, 0x02, 0x05, 0x03],
    Vector.fromList [0x05, 0x08, 0x01, 0x0D, 0x0A, 0x03, 0x04, 0x02, 0x0E, 0x0F, 0x0C, 0x07, 0x06, 0x00, 0x09, 0x0B],
    Vector.fromList [0x0E, 0x0B, 0x04, 0x0C, 0x06, 0x0D, 0x0F, 0x0A, 0x02, 0x03, 0x08, 0x01, 0x00, 0x07, 0x05, 0x09],
    Vector.fromList [0x04, 0x0A, 0x09, 0x02, 0x0D, 0x08, 0x00, 0x0E, 0x06, 0x0B, 0x01, 0x0C, 0x07, 0x0F, 0x05, 0x03]
  ]

  fun mkPat (rowHi, rowLo) : Word32.word vector =
    let
      val rHi = Vector.sub (gostSeed, rowHi)
      val rLo = Vector.sub (gostSeed, rowLo)
    in
      Vector.tabulate (256, fn i =>
        let
          val hi = Vector.sub (rHi, i div 16)
          val lo = Vector.sub (rLo, i mod 16)
        in
          Word32.fromInt (hi * 16 + lo)
        end)
    end

  val pat0 = mkPat (0, 1)
  val pat1 = mkPat (2, 3)
  val pat2 = mkPat (4, 5)
  val pat3 = mkPat (6, 7)

  val defaultKey : Word32.word vector =
    Vector.fromList [0w3, 0w10, 0w6, 0w12, 0w5, 0w9, 0w0, 0w7]

  fun gostTerm (data : Word32.word) : Word32.word =
    let
      val b0 = Word32.toInt (Word32.andb (data, 0wxFF))
      val b1 = Word32.toInt (Word32.andb (Word32.>> (data, 0w8), 0wxFF))
      val b2 = Word32.toInt (Word32.andb (Word32.>> (data, 0w16), 0wxFF))
      val b3 = Word32.toInt (Word32.andb (Word32.>> (data, 0w24), 0wxFF))
      val p1 = Word32.orb (Word32.<< (Vector.sub (pat0, b3), 0w8), Vector.sub (pat1, b2))
      val p2 = Word32.orb (Word32.<< (Vector.sub (pat2, b1), 0w8), Vector.sub (pat3, b0))
      val w = Word32.orb (Word32.<< (p1, 0w16), p2)
    in
      Word32.orb (Word32.<< (w, 0w11), Word32.>> (w, 0w21))
    end

  fun gostLoop (s0 : Word32.word, s1 : Word32.word, key : Word32.word vector) : Word32.word * Word32.word =
    let
      val k0 = Vector.sub (key, 0)
      val k1 = Vector.sub (key, 1)
      val k2 = Vector.sub (key, 2)
      val k3 = Vector.sub (key, 3)
      val k4 = Vector.sub (key, 4)
      val k5 = Vector.sub (key, 5)
      val k6 = Vector.sub (key, 6)
      val k7 = Vector.sub (key, 7)
      fun fwdRound (m1, m2) =
        let
          val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k0)))
          val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k1)))
          val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k2)))
          val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k3)))
          val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k4)))
          val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k5)))
          val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k6)))
          val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k7)))
        in
          (m1, m2)
        end
      val (m1, m2) = fwdRound (fwdRound (fwdRound (s0, s1)))
      val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k7)))
      val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k6)))
      val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k5)))
      val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k4)))
      val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k3)))
      val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k2)))
      val m2 = Word32.xorb (m2, gostTerm (Word32.+ (m1, k1)))
      val m1 = Word32.xorb (m1, gostTerm (Word32.+ (m2, k0)))
    in
      (m2, m1)
    end

  fun getU32LEArr (a : Word8Array.array, off : int) : Word32.word =
    let
      val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off)))
      val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 1)))
      val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 2)))
      val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 3)))
    in
      Word32.orb (b0,
      Word32.orb (Word32.<< (b1, 0w8),
      Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24))))
    end

  fun putU32LEArr (a : Word8Array.array, off : int, w : Word32.word) : unit =
    (Word8Array.update (a, off, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
     Word8Array.update (a, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     Word8Array.update (a, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     Word8Array.update (a, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))))

  fun bytesToKey8 (a : Word8Array.array, off : int) : Word32.word vector =
    Vector.tabulate (8, fn i => getU32LEArr (a, off + 4 * i))

  fun signExtendByte (b : Word8.word) : Word32.word =
    let val n = Word8.toInt b
    in
      if n >= 128 then Word32.orb (0wxFFFFFF00, Word32.fromInt n)
      else Word32.fromInt n
    end

  (* Encrypt 8 u32s (32 bytes) in place via CFB for KEYGEN_ITERATIONS = 2048 rounds *)
  fun runKdfPass (tmpKey : Word32.word array, bc : Word32.word * Word32.word, encKey : Word32.word vector)
      : Word32.word * Word32.word =
    let
      fun iter (r, b0, b1) =
        if r >= 2048 then (b0, b1)
        else
          let
            fun blk (j, x0, x1) =
              if j >= 8 then (x0, x1)
              else
                let
                  val (g0, g1) = gostLoop (x0, x1, encKey)
                  val c0 = Word32.xorb (Array.sub (tmpKey, j), g0)
                  val c1 = Word32.xorb (Array.sub (tmpKey, j + 1), g1)
                in
                  Array.update (tmpKey, j, c0);
                  Array.update (tmpKey, j + 1, c1);
                  blk (j + 2, c0, c1)
                end
            val (n0, n1) = blk (0, b0, b1)
          in
            iter (r + 1, n0, n1)
          end
    in
      iter (0, #1 bc, #2 bc)
    end

  fun deriveGostKey (mode : ArjFormat.encryption, pw : string, modByte : Word8.word, rawMtime : Word32.word)
      : Word32.word vector * Word8Array.array =
    let
      val pwLen = String.size pw
      val () = if pwLen = 0 then raise CryptoError {code = "EMPTY-PASSWORD", message = "empty ARJ encryption password"} else ()
      val mod0 = rawMtime
      val mod1 = signExtendByte modByte
      val keyBytes = Word8Array.array (64, 0w0)
      val () =
        case mode of
          ArjFormat.Gost40 =>
            let
              fun fold (ckey, pi) =
                if ckey >= 64 then ()
                else
                  let
                    val ch = Char.ord (String.sub (pw, pi))
                    val idx = ckey mod 5
                    val sh = Word.fromInt (ckey mod 7)
                    val add = Word.toInt (Word.andb (Word.<< (Word.fromInt ch, sh), 0wxFF))
                    val cur = Word8.toInt (Word8Array.sub (keyBytes, idx))
                    val () = Word8Array.update (keyBytes, idx, Word8.fromInt ((cur + add) mod 256))
                    val pi' = if pi + 1 >= pwLen then 0 else pi + 1
                  in
                    fold (ckey + 1, pi')
                  end
            in
              fold (0, 0)
            end
        | _ =>
            let
              val cap = case mode of ArjFormat.Gost256 => 32 | _ => 64
              val take = Int.min (cap, pwLen)
              fun cp i =
                if i >= take then ()
                else (Word8Array.update (keyBytes, i, Word8.fromInt (Char.ord (String.sub (pw, i)))); cp (i + 1))
            in
              cp 0
            end
      val k1 = bytesToKey8 (keyBytes, 0)
      val tmpKey = Array.tabulate (8, fn i => Vector.sub (k1, i))
      val bc0 = gostLoop (mod0, mod1, defaultKey)
      val bc1 = runKdfPass (tmpKey, bc0, k1)
      val _ =
        case mode of
          ArjFormat.Gost256Long =>
            if pwLen > 32 then
              let val k2 = bytesToKey8 (keyBytes, 32)
              in runKdfPass (tmpKey, bc1, k2) end
            else bc1
        | _ => bc1
      val finalKey = Array.vector tmpKey
      val (iv0, iv1) = gostLoop (mod0, mod1, finalKey)
      val bcArr = Word8Array.array (8, 0w0)
      val () = putU32LEArr (bcArr, 0, iv0)
      val () = putU32LEArr (bcArr, 4, iv1)
    in
      (finalKey, bcArr)
    end

  datatype state =
      StateGarble of {
        pw : Word8Vector.vector,
        modifier : int,
        idx : int ref
      }
    | StateGost of {
        key : Word32.word vector,
        backCode : Word8Array.array,
        pos : int ref,
        encrypting : bool
      }

  fun initState (encrypting : bool) (params : init_params) : state =
    let
      val pw = #password params
      val () = if String.size pw = 0 then raise CryptoError {code = "EMPTY-PASSWORD", message = "empty ARJ encryption password"} else ()
    in
      case #mode params of
        ArjFormat.StandardGarble =>
          StateGarble {
            pw = Byte.stringToBytes pw,
            modifier = Word8.toInt (#passwordModifier params),
            idx = ref 0
          }
      | ArjFormat.Gost40 =>
          let val (key, bc) = deriveGostKey (ArjFormat.Gost40, pw, #passwordModifier params, #rawMtime params)
          in StateGost {key = key, backCode = bc, pos = ref 0, encrypting = encrypting} end
      | ArjFormat.Gost256 =>
          let val (key, bc) = deriveGostKey (ArjFormat.Gost256, pw, #passwordModifier params, #rawMtime params)
          in StateGost {key = key, backCode = bc, pos = ref 0, encrypting = encrypting} end
      | ArjFormat.Gost256Long =>
          let val (key, bc) = deriveGostKey (ArjFormat.Gost256Long, pw, #passwordModifier params, #rawMtime params)
          in StateGost {key = key, backCode = bc, pos = ref 0, encrypting = encrypting} end
      | ArjFormat.NoEncryption => raise CryptoError {code = "UNSUPPORTED-MODE", message = "NoEncryption passed to ArjCrypto"}
      | ArjFormat.UnknownEncryption n => raise CryptoError {code = "UNSUPPORTED-MODE", message = "unsupported ARJ encryption version " ^ Int.toString n}
    end

  val initEncrypt = initState true
  val initDecrypt = initState false

  fun transformSlice (st : state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val n = Word8VectorSlice.length sl
    in
      case st of
        StateGarble {pw, modifier, idx} =>
          let
            val pwLen = Word8Vector.length pw
            val out = Word8Array.array (n, 0w0)
            fun loop i =
              if i >= n then ()
              else
                let
                  val pi = !idx
                  val pByte = Word8.toInt (Word8Vector.sub (pw, pi))
                  val kByte = Word8.fromInt ((modifier + pByte) mod 256)
                  val b = Word8VectorSlice.sub (sl, i)
                in
                  Word8Array.update (out, i, Word8.xorb (b, kByte));
                  idx := (if pi + 1 >= pwLen then 0 else pi + 1);
                  loop (i + 1)
                end
            val () = loop 0
          in
            Word8Array.vector out
          end
      | StateGost {key, backCode, pos, encrypting} =>
          let
            val out = Word8Array.array (n, 0w0)
            fun loop i =
              if i >= n then ()
              else
                let
                  val p = !pos
                  val () =
                    if p = 0 then
                      let
                        val b0 = getU32LEArr (backCode, 0)
                        val b1 = getU32LEArr (backCode, 4)
                        val (g0, g1) = gostLoop (b0, b1, key)
                      in
                        putU32LEArr (backCode, 0, g0);
                        putU32LEArr (backCode, 4, g1)
                      end
                    else ()
                  val x = Word8VectorSlice.sub (sl, i)
                  val y = Word8.xorb (x, Word8Array.sub (backCode, p))
                  val () = Word8Array.update (out, i, y)
                  val () = Word8Array.update (backCode, p, if encrypting then y else x)
                  val p' = p + 1
                in
                  pos := (if p' >= 8 then 0 else p');
                  loop (i + 1)
                end
            val () = loop 0
          in
            Word8Array.vector out
          end
    end

  fun encryptBytes (params : init_params) (data : Word8Vector.vector) : Word8Vector.vector =
    transformSlice (initEncrypt params, Word8VectorSlice.full data)

  fun decryptBytes (params : init_params) (data : Word8Vector.vector) : Word8Vector.vector =
    transformSlice (initDecrypt params, Word8VectorSlice.full data)
end
