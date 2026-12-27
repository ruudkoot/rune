(* Portable 31-bit-safe Word32 FNV-1a and avalanche hash combinators.

   Implements: HASH *)
structure Hash :> HASH =
struct
  val seed : Word32.word = 0wx811C9DC5
  val fnvPrime : Word32.word = 0wx01000193
  val golden32 : Word32.word = 0wx9E3779B9

  val wideWord : bool = Word.wordSize > 32
  val allOnesWord : word = Word.notb 0w0
  val maxSafe30 : int = 1073741823

  fun fnvStep (h : Word32.word, b : Word32.word) : Word32.word =
    Word32.* (Word32.xorb (h, b), fnvPrime)

  fun word32 (w : Word32.word) : Word32.word =
    let
      val h1 = Word32.xorb (w, Word32.>> (w, 0w16))
      val h2 = Word32.* (h1, 0wx85EBCA6B)
      val h3 = Word32.xorb (h2, Word32.>> (h2, 0w13))
      val h4 = Word32.* (h3, 0wxC2B2AE35)
    in
      Word32.xorb (h4, Word32.>> (h4, 0w16))
    end

  fun combine (h1 : Word32.word, h2 : Word32.word) : Word32.word =
    let
      val spread = Word32.+ (Word32.<< (h1, 0w6), Word32.>> (h1, 0w2))
    in
      Word32.xorb (h1, Word32.+ (Word32.+ (h2, golden32), spread))
    end

  fun int (n : int) : Word32.word =
    let
      val lo = Word32.fromInt n
    in
      if not wideWord then
        word32 lo
      else
        let
          val w = Word.fromInt n
          val signBits = Word.~>> (w, 0w31)
        in
          if signBits = 0w0 orelse signBits = allOnesWord then
            word32 lo
          else
            let
              val hi = Word32.fromLarge (Word.toLarge (Word.~>> (w, 0w32)))
            in
              combine (word32 lo, word32 hi)
            end
        end
    end

  fun char (c : char) : Word32.word =
    fnvStep (seed, Word32.fromInt (Char.ord c))

  fun string (s : string) : Word32.word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then h
        else go (i + 1, fnvStep (h, Word32.fromInt (Char.ord (String.sub (s, i)))))
    in
      go (0, seed)
    end

  fun bytes (v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      fun go (i, h) =
        if i >= n then h
        else go (i + 1, fnvStep (h, Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))))
    in
      go (0, seed)
    end

  fun pair (hA, hB) (a, b) = combine (hA a, hB b)

  fun triple (hA, hB, hC) (a, b, c) = combine (combine (hA a, hB b), hC c)

  fun list h xs =
    let
      fun go ([], acc) = acc
        | go (x :: rest, acc) = go (rest, combine (acc, h x))
    in
      go (xs, seed)
    end

  fun vector h v =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, combine (acc, h (Vector.sub (v, i))))
    in
      go (0, seed)
    end

  fun toIndex (h : Word32.word, n : int) : int =
    if n <= 0 then
      raise Domain
    else if n <= maxSafe30 then
      Word32.toInt (Word32.mod (h, Word32.fromInt n))
    else
      Int.fromLarge (LargeInt.mod (Word32.toLargeInt h, Int.toLarge n))
end
