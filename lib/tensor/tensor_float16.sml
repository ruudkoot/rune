(* Internal pure-SML IEEE 754-2008 binary16 (`Float16`) and brain floating
   point 16 (`BFloat16`) conversions with single-step round-to-nearest-even
   (RNE) directly from binary64 via `BinaryFloat.encodeF64`. *)
structure TensorFloat16 :>
sig
  structure Float16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end

  structure BFloat16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end
end =
struct
  fun encodeRealBits64 (x : real) : Word64.word =
    Binary.getU64LEW (BinaryFloat.encodeF64 (Binary.LittleEndian, x), 0)

  fun decodeRealBits64 (w : Word64.word) : real =
    let
      val a = Word8Array.array (8, 0w0)
      val () = Binary.setU64LEW (a, 0, w)
    in
      BinaryFloat.getF64LE (Word8Array.vector a, 0)
    end

  fun highestBit10 (x : Word16.word) : int =
    let
      fun loop k =
        if k <= 0 then 0
        else if Word16.andb (x, Word16.<< (0w1, Word.fromInt k)) <> 0w0 then k
        else loop (k - 1)
    in
      loop 9
    end

  structure Float16 =
  struct
    type t = Word16.word

    val zero : t = 0w0
    val one : t = 0wx3C00

    fun fromBits (w : Word16.word) : t = w
    fun toBits (x : t) : Word16.word = x

    fun isNan (x : t) : bool =
      Word16.andb (x, 0wx7C00) = 0wx7C00 andalso Word16.andb (x, 0wx03FF) <> 0w0

    fun isFinite (x : t) : bool =
      Word16.andb (x, 0wx7C00) <> 0wx7C00

    fun toReal (x : t) : real =
      let
        val sign64 : Word64.word =
          if Word16.andb (x, 0wx8000) <> 0w0 then 0wx8000000000000000 else 0w0
        val exp16 = Word16.toInt (Word16.andb (Word16.>> (x, 0w10), 0wx1F))
        val fracW = Word16.andb (x, 0wx03FF)
        val frac16 = Word16.toInt fracW
      in
        if exp16 = 31 then
          if frac16 = 0 then
            decodeRealBits64 (Word64.orb (sign64, 0wx7FF0000000000000))
          else
            let
              val payload = Word64.<< (Word64.fromInt frac16, 0w42)
            in
              decodeRealBits64 (Word64.orb (sign64, Word64.orb (0wx7FF8000000000000, payload)))
            end
        else if exp16 = 0 then
          if frac16 = 0 then
            decodeRealBits64 sign64
          else
            let
              val k = highestBit10 fracW
              val shift = 10 - k
              val normFrac = Word16.toInt (Word16.andb (Word16.<< (fracW, Word.fromInt shift), 0wx03FF))
              val exp64 = Word64.fromInt (999 + k)
              val bits =
                Word64.orb (sign64,
                  Word64.orb (Word64.<< (exp64, 0w52),
                              Word64.<< (Word64.fromInt normFrac, 0w42)))
            in
              decodeRealBits64 bits
            end
        else
          let
            val exp64 = Word64.fromInt (exp16 + 1008)
            val bits =
              Word64.orb (sign64,
                Word64.orb (Word64.<< (exp64, 0w52),
                            Word64.<< (Word64.fromInt frac16, 0w42)))
          in
            decodeRealBits64 bits
          end
      end

    fun fromReal (x : real) : t =
      let
        val w = encodeRealBits64 x
        val sign16 : Word16.word =
          if Word64.andb (w, 0wx8000000000000000) <> 0w0 then 0wx8000 else 0w0
        val exp64 = Word64.toInt (Word64.andb (Word64.>> (w, 0w52), 0wx7FF))
        val frac64 = Word64.andb (w, 0wx000FFFFFFFFFFFFF)
      in
        if exp64 = 2047 then
          if frac64 = 0w0 then Word16.orb (sign16, 0wx7C00)
          else
            let
              val payload = Word16.fromInt (Word64.toInt (Word64.>> (frac64, 0w42)))
            in
              Word16.orb (sign16, Word16.orb (0wx7E00, payload))
            end
        else if exp64 = 0 andalso frac64 = 0w0 then
          sign16
        else if exp64 < 998 then
          (* Sub-half-LSB of smallest f16 subnormal (2^-25) *)
          sign16
        else if exp64 = 998 then
          (* Exact midpoint 2^-25 rounds to even 0; > 2^-25 rounds up to 0x0001 *)
          if frac64 = 0w0 then sign16 else Word16.orb (sign16, 0w1)
        else if exp64 > 1038 then
          Word16.orb (sign16, 0wx7C00)
        else if exp64 >= 1009 then
          let
            val sig53 = Word64.orb (0wx0010000000000000, frac64)
            val q = Word64.>> (sig53, 0w42)
            val rem = Word64.andb (sig53, 0wx000003FFFFFFFFFF)
            val half : Word64.word = 0wx0000020000000000
            val roundUp =
              Word64.> (rem, half)
              orelse (rem = half andalso Word64.andb (q, 0w1) <> 0w0)
            val m = if roundUp then Word64.+ (q, 0w1) else q
            val e = exp64 - 1023
          in
            if m = 0w2048 then
              let
                val exp16 = e + 1 + 15
              in
                if exp16 >= 31 then Word16.orb (sign16, 0wx7C00)
                else Word16.orb (sign16, Word16.<< (Word16.fromInt exp16, 0w10))
              end
            else
              let
                val exp16 = e + 15
                val f10 = Word16.fromInt (Word64.toInt (Word64.andb (m, 0wx3FF)))
              in
                Word16.orb (sign16, Word16.orb (Word16.<< (Word16.fromInt exp16, 0w10), f10))
              end
          end
        else
          let
            (* Subnormal binary16: -24 <= e <= -15, shift in 43..52 *)
            val e = exp64 - 1023
            val shift = 28 - e
            val sh = Word.fromInt shift
            val sig53 = Word64.orb (0wx0010000000000000, frac64)
            val q = Word64.>> (sig53, sh)
            val half = Word64.<< (0w1 : Word64.word, Word.fromInt (shift - 1))
            val mask = Word64.- (Word64.<< (0w1 : Word64.word, sh), 0w1)
            val rem = Word64.andb (sig53, mask)
            val roundUp =
              Word64.> (rem, half)
              orelse (rem = half andalso Word64.andb (q, 0w1) <> 0w0)
            val m = if roundUp then Word64.+ (q, 0w1) else q
          in
            Word16.orb (sign16, Word16.fromInt (Word64.toInt m))
          end
      end

    fun fromReal32 (x : Real32.real) : t =
      fromReal (Real32.toLarge x)

    fun toReal32 (x : t) : Real32.real =
      Real32.fromLarge IEEEReal.TO_NEAREST (toReal x)

    fun toString (x : t) : string =
      if isNan x then "nan" else Real.toString (toReal x)
  end

  structure BFloat16 =
  struct
    type t = Word16.word

    val zero : t = 0w0
    val one : t = 0wx3F80

    fun fromBits (w : Word16.word) : t = w
    fun toBits (x : t) : Word16.word = x

    fun isNan (x : t) : bool =
      Word16.andb (x, 0wx7F80) = 0wx7F80 andalso Word16.andb (x, 0wx007F) <> 0w0

    fun isFinite (x : t) : bool =
      Word16.andb (x, 0wx7F80) <> 0wx7F80

    fun toReal (x : t) : real =
      let
        val a = Word8Array.array (4, 0w0)
        val () = Binary.setU16LE (a, 2, Word16.toInt x)
      in
        BinaryFloat.getF32LE (Word8Array.vector a, 0)
      end

    fun fromReal (x : real) : t =
      let
        val w = encodeRealBits64 x
        val sign16 : Word16.word =
          if Word64.andb (w, 0wx8000000000000000) <> 0w0 then 0wx8000 else 0w0
        val exp64 = Word64.toInt (Word64.andb (Word64.>> (w, 0w52), 0wx7FF))
        val frac64 = Word64.andb (w, 0wx000FFFFFFFFFFFFF)
      in
        if exp64 = 2047 then
          if frac64 = 0w0 then Word16.orb (sign16, 0wx7F80)
          else
            let
              val payload = Word16.fromInt (Word64.toInt (Word64.>> (frac64, 0w45)))
            in
              Word16.orb (sign16, Word16.orb (0wx7FC0, payload))
            end
        else if exp64 = 0 andalso frac64 = 0w0 then
          sign16
        else if exp64 < 889 then
          sign16
        else if exp64 = 889 then
          if frac64 = 0w0 then sign16 else Word16.orb (sign16, 0w1)
        else if exp64 > 1150 then
          Word16.orb (sign16, 0wx7F80)
        else if exp64 >= 897 then
          let
            val sig53 = Word64.orb (0wx0010000000000000, frac64)
            val q = Word64.>> (sig53, 0w45)
            val rem = Word64.andb (sig53, 0wx00001FFFFFFFFFFF)
            val half : Word64.word = 0wx0000100000000000
            val roundUp =
              Word64.> (rem, half)
              orelse (rem = half andalso Word64.andb (q, 0w1) <> 0w0)
            val m = if roundUp then Word64.+ (q, 0w1) else q
            val e = exp64 - 1023
          in
            if m = 0w256 then
              let
                val exp16 = e + 1 + 127
              in
                if exp16 >= 255 then Word16.orb (sign16, 0wx7F80)
                else Word16.orb (sign16, Word16.<< (Word16.fromInt exp16, 0w7))
              end
            else
              let
                val exp16 = e + 127
                val f7 = Word16.fromInt (Word64.toInt (Word64.andb (m, 0wx7F)))
              in
                Word16.orb (sign16, Word16.orb (Word16.<< (Word16.fromInt exp16, 0w7), f7))
              end
          end
        else
          let
            (* Subnormal bfloat16: -133 <= e <= -127, shift in 46..52 *)
            val e = exp64 - 1023
            val shift = ~81 - e
            val sh = Word.fromInt shift
            val sig53 = Word64.orb (0wx0010000000000000, frac64)
            val q = Word64.>> (sig53, sh)
            val half = Word64.<< (0w1 : Word64.word, Word.fromInt (shift - 1))
            val mask = Word64.- (Word64.<< (0w1 : Word64.word, sh), 0w1)
            val rem = Word64.andb (sig53, mask)
            val roundUp =
              Word64.> (rem, half)
              orelse (rem = half andalso Word64.andb (q, 0w1) <> 0w0)
            val m = if roundUp then Word64.+ (q, 0w1) else q
          in
            Word16.orb (sign16, Word16.fromInt (Word64.toInt m))
          end
      end

    fun fromReal32 (x : Real32.real) : t =
      fromReal (Real32.toLarge x)

    fun toReal32 (x : t) : Real32.real =
      Real32.fromLarge IEEEReal.TO_NEAREST (toReal x)

    fun toString (x : t) : string =
      if isNan x then "nan" else Real.toString (toReal x)
  end
end
