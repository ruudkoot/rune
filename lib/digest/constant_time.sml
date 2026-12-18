(* ConstantTime: constant-time byte-sequence equality and branchless selection
   primitives (docs/plans/lib/pki.md, M1).

   Implements: CONSTANT_TIME *)
structure ConstantTime :> CONSTANT_TIME =
struct
  fun equal (a : string, b : string) : bool =
    let
      val n = String.size a
    in
      n = String.size b
      andalso
        let
          fun go (i, acc) =
            if i = n then acc = 0w0
            else
              let
                val x = Word.fromInt (Char.ord (String.sub (a, i)))
                val y = Word.fromInt (Char.ord (String.sub (b, i)))
              in
                go (i + 1, Word.orb (acc, Word.xorb (x, y)))
              end
        in
          go (0, 0w0)
        end
    end

  fun equalBytes (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
    in
      n = Word8Vector.length b
      andalso
        let
          fun go (i, acc) =
            if i = n then acc = 0w0
            else
              let
                val x = Word8Vector.sub (a, i)
                val y = Word8Vector.sub (b, i)
              in
                go (i + 1, Word8.orb (acc, Word8.xorb (x, y)))
              end
        in
          go (0, 0w0)
        end
    end

  fun isZeroByte (b : Word8.word) : Word8.word =
    let
      val w = Word32.fromInt (Word8.toInt b)
      val nz = Word32.>> (Word32.orb (w, Word32.- (0w0, w)), 0w31)
    in
      Word8.fromInt (Word32.toInt (Word32.xorb (nz, 0w1)))
    end

  fun isZeroInt (n : int) : int =
    let
      val w = Word64.fromInt n
      val nz = Word64.>> (Word64.orb (w, Word64.- (0w0, w)), 0w63)
    in
      Word64.toInt (Word64.xorb (nz, 0w1))
    end

  fun isNonZeroInt (n : int) : int =
    let
      val w = Word64.fromInt n
      val nz = Word64.>> (Word64.orb (w, Word64.- (0w0, w)), 0w63)
    in
      Word64.toInt nz
    end

  fun selectByte (cond : Word8.word, a : Word8.word, b : Word8.word) : Word8.word =
    let
      val mask = Word8.- (0w0, Word8.andb (cond, 0w1))
    in
      Word8.xorb (b, Word8.andb (mask, Word8.xorb (a, b)))
    end

  fun selectWord32 (cond : Word32.word, a : Word32.word, b : Word32.word) : Word32.word =
    let
      val mask = Word32.- (0w0, Word32.andb (cond, 0w1))
    in
      Word32.xorb (b, Word32.andb (mask, Word32.xorb (a, b)))
    end

  fun selectWord64 (cond : Word64.word, a : Word64.word, b : Word64.word) : Word64.word =
    let
      val mask = Word64.- (0w0, Word64.andb (cond, 0w1))
    in
      Word64.xorb (b, Word64.andb (mask, Word64.xorb (a, b)))
    end

  fun lessThanU32 (a : Word32.word, b : Word32.word) : Word32.word =
    let
      (* (a < b) iff MSB of (a ^ ((a ^ b) | ((a - b) ^ b))) is 1 *)
      val xab = Word32.xorb (a, b)
      val sub = Word32.- (a, b)
      val t = Word32.xorb (a, Word32.orb (xab, Word32.xorb (sub, b)))
    in
      Word32.>> (t, 0w31)
    end
end
