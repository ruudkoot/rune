(* Internal pure-SML IEEE 754-2008 binary16 (`Float16`) and brain floating
   point 16 (`BFloat16`) conversions with zero-allocation single-step
   round-to-nearest-even (RNE) directly from binary64 via `Real.toManExp`. *)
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
  val negZero : real = Real.copySign (0.0, ~1.0)
  val posNan : real = Real.copySign (0.0 / 0.0, 1.0)
  val negNan : real = Real.copySign (0.0 / 0.0, ~1.0)

  fun pow2 (e : int) : real =
    Real.fromManExp {man = 0.5, exp = e + 1}

  (* Exact power-of-2 tables for zero-allocation widening and subnormal scaling. *)
  val f16Scale : RealVector.vector =
    RealVector.tabulate (31, fn e => if e = 0 then pow2 ~24 else pow2 (e - 25))

  val f16SubScale : RealVector.vector =
    RealVector.tabulate (10, fn i => pow2 (i + 1))

  val bf16Scale : RealVector.vector =
    RealVector.tabulate (255, fn e => if e = 0 then pow2 ~133 else pow2 (e - 134))

  val bf16SubScale : RealVector.vector =
    RealVector.tabulate (7, fn i => pow2 (i + 1))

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
        val neg = Word16.andb (x, 0wx8000) <> 0w0
        val exp16 = Word16.toInt (Word16.andb (Word16.>> (x, 0w10), 0wx1F))
        val frac16 = Word16.toInt (Word16.andb (x, 0wx03FF))
      in
        if exp16 = 31 then
          if frac16 = 0 then
            (if neg then Real.negInf else Real.posInf)
          else
            (if neg then negNan else posNan)
        else if exp16 = 0 then
          if frac16 = 0 then
            (if neg then negZero else 0.0)
          else
            let
              val mag = Real.fromInt frac16 * RealVector.sub (f16Scale, 0)
            in
              if neg then ~mag else mag
            end
        else
          let
            val mag = Real.fromInt (1024 + frac16) * RealVector.sub (f16Scale, exp16)
          in
            if neg then ~mag else mag
          end
      end

    fun fromReal (x : real) : t =
      let
        val sign16 : Word16.word = if Real.signBit x then 0wx8000 else 0w0
      in
        if Real.isNan x then Word16.orb (sign16, 0wx7E00)
        else if not (Real.isFinite x) then Word16.orb (sign16, 0wx7C00)
        else if Real.== (x, 0.0) then sign16
        else
          let
            val {man, exp} = Real.toManExp (Real.abs x)
            val e = exp - 1
          in
            if e < ~25 then
              (* Sub-half-LSB of smallest f16 subnormal (2^-25) *)
              sign16
            else if e = ~25 then
              (* Exact midpoint 2^-25 rounds to even 0; > 2^-25 rounds up to 0x0001 *)
              if Real.== (man, 0.5) then sign16 else Word16.orb (sign16, 0w1)
            else if e > 15 then
              Word16.orb (sign16, 0wx7C00)
            else if e >= ~14 then
              let
                val mReal = man * 2048.0
                val q = Real.trunc mReal
                val rem = mReal - Real.fromInt q
                val roundUp =
                  rem > 0.5 orelse (Real.== (rem, 0.5) andalso q mod 2 <> 0)
                val m = if roundUp then q + 1 else q
              in
                if m = 2048 then
                  let
                    val exp16 = e + 16
                  in
                    if exp16 >= 31 then Word16.orb (sign16, 0wx7C00)
                    else Word16.orb (sign16, Word16.<< (Word16.fromInt exp16, 0w10))
                  end
                else
                  let
                    val exp16 = e + 15
                    val f10 = Word16.fromInt (m - 1024)
                  in
                    Word16.orb (sign16, Word16.orb (Word16.<< (Word16.fromInt exp16, 0w10), f10))
                  end
              end
            else
              let
                (* Subnormal binary16: -24 <= e <= -15 *)
                val mReal = man * RealVector.sub (f16SubScale, e + 24)
                val q = Real.trunc mReal
                val rem = mReal - Real.fromInt q
                val roundUp =
                  rem > 0.5 orelse (Real.== (rem, 0.5) andalso q mod 2 <> 0)
                val m = if roundUp then q + 1 else q
              in
                Word16.orb (sign16, Word16.fromInt m)
              end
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
        val neg = Word16.andb (x, 0wx8000) <> 0w0
        val exp8 = Word16.toInt (Word16.andb (Word16.>> (x, 0w7), 0wxFF))
        val frac7 = Word16.toInt (Word16.andb (x, 0wx007F))
      in
        if exp8 = 255 then
          if frac7 = 0 then
            (if neg then Real.negInf else Real.posInf)
          else
            (if neg then negNan else posNan)
        else if exp8 = 0 then
          if frac7 = 0 then
            (if neg then negZero else 0.0)
          else
            let
              val mag = Real.fromInt frac7 * RealVector.sub (bf16Scale, 0)
            in
              if neg then ~mag else mag
            end
        else
          let
            val mag = Real.fromInt (128 + frac7) * RealVector.sub (bf16Scale, exp8)
          in
            if neg then ~mag else mag
          end
      end

    fun fromReal (x : real) : t =
      let
        val sign16 : Word16.word = if Real.signBit x then 0wx8000 else 0w0
      in
        if Real.isNan x then Word16.orb (sign16, 0wx7FC0)
        else if not (Real.isFinite x) then Word16.orb (sign16, 0wx7F80)
        else if Real.== (x, 0.0) then sign16
        else
          let
            val {man, exp} = Real.toManExp (Real.abs x)
            val e = exp - 1
          in
            if e < ~134 then
              sign16
            else if e = ~134 then
              if Real.== (man, 0.5) then sign16 else Word16.orb (sign16, 0w1)
            else if e > 127 then
              Word16.orb (sign16, 0wx7F80)
            else if e >= ~126 then
              let
                val mReal = man * 256.0
                val q = Real.trunc mReal
                val rem = mReal - Real.fromInt q
                val roundUp =
                  rem > 0.5 orelse (Real.== (rem, 0.5) andalso q mod 2 <> 0)
                val m = if roundUp then q + 1 else q
              in
                if m = 256 then
                  let
                    val exp16 = e + 128
                  in
                    if exp16 >= 255 then Word16.orb (sign16, 0wx7F80)
                    else Word16.orb (sign16, Word16.<< (Word16.fromInt exp16, 0w7))
                  end
                else
                  let
                    val exp16 = e + 127
                    val f7 = Word16.fromInt (m - 128)
                  in
                    Word16.orb (sign16, Word16.orb (Word16.<< (Word16.fromInt exp16, 0w7), f7))
                  end
              end
            else
              let
                (* Subnormal bfloat16: -133 <= e <= -127 *)
                val mReal = man * RealVector.sub (bf16SubScale, e + 133)
                val q = Real.trunc mReal
                val rem = mReal - Real.fromInt q
                val roundUp =
                  rem > 0.5 orelse (Real.== (rem, 0.5) andalso q mod 2 <> 0)
                val m = if roundUp then q + 1 else q
              in
                Word16.orb (sign16, Word16.fromInt m)
              end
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
