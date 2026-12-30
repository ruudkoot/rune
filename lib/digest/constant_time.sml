(* ConstantTime: constant-time byte-sequence equality and branchless selection
   primitives (docs/plans/lib/pki.md, M1).

   Implements: CONSTANT_TIME *)
structure ConstantTime :> CONSTANT_TIME =
struct
  fun equal (a : string, b : string) : bool =
    let
      val na = String.size a
      val nb = String.size b
      val (src, initAcc) =
        if na = nb then (a, 0w0 : Word.word)
        else (b, 0w1 : Word.word)
      fun go (i, acc) =
        if i = nb then acc = 0w0
        else
          let
            val x = Word.fromInt (Char.ord (String.sub (src, i)))
            val y = Word.fromInt (Char.ord (String.sub (b, i)))
          in
            go (i + 1, Word.orb (acc, Word.xorb (x, y)))
          end
    in
      go (0, initAcc)
    end

  fun equalBytes (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val na = Word8Vector.length a
      val nb = Word8Vector.length b
      val (src, initAcc) =
        if na = nb then (a, 0w0 : Word8.word)
        else (b, 0w1 : Word8.word)
      fun go (i, acc) =
        if i = nb then acc = 0w0
        else
          let
            val x = Word8Vector.sub (src, i)
            val y = Word8Vector.sub (b, i)
          in
            go (i + 1, Word8.orb (acc, Word8.xorb (x, y)))
          end
    in
      go (0, initAcc)
    end

  fun isZeroByte (b : Word8.word) : Word8.word =
    let
      val nz = Word8.>> (Word8.orb (b, Word8.- (0w0, b)), 0w7)
    in
      Word8.xorb (nz, 0w1)
    end

  val isZeroInt : int -> int =
    case Int.precision of
      SOME p =>
        if p <= 64 then
          (fn n =>
            let
              val w = Word64.fromInt n
              val nz = Word64.>> (Word64.orb (w, Word64.- (0w0, w)), 0w63)
            in
              Word64.toInt (Word64.xorb (nz, 0w1))
            end)
        else (fn n => if n = 0 then 1 else 0)
    | NONE => (fn n => if n = 0 then 1 else 0)

  val isNonZeroInt : int -> int =
    case Int.precision of
      SOME p =>
        if p <= 64 then
          (fn n =>
            let
              val w = Word64.fromInt n
              val nz = Word64.>> (Word64.orb (w, Word64.- (0w0, w)), 0w63)
            in
              Word64.toInt nz
            end)
        else (fn n => if n = 0 then 0 else 1)
    | NONE => (fn n => if n = 0 then 0 else 1)

  fun selectByte (cond : Word8.word, a : Word8.word, b : Word8.word) : Word8.word =
    let
      val nz = Word8.>> (Word8.orb (cond, Word8.- (0w0, cond)), 0w7)
      val mask = Word8.- (0w0, nz)
    in
      Word8.xorb (b, Word8.andb (mask, Word8.xorb (a, b)))
    end

  fun selectWord32 (cond : Word32.word, a : Word32.word, b : Word32.word) : Word32.word =
    let
      val nz = Word32.>> (Word32.orb (cond, Word32.- (0w0, cond)), 0w31)
      val mask = Word32.- (0w0, nz)
    in
      Word32.xorb (b, Word32.andb (mask, Word32.xorb (a, b)))
    end

  fun selectWord64 (cond : Word64.word, a : Word64.word, b : Word64.word) : Word64.word =
    let
      val nz = Word64.>> (Word64.orb (cond, Word64.- (0w0, cond)), 0w63)
      val mask = Word64.- (0w0, nz)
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
