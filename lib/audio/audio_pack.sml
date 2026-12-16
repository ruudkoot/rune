(* Internal unboxed sample packing/unpacking, speaker masks, and overflow-safe
   bounds helpers for lib/audio (docs/plans/lib/audio.md, M2-M4). *)
structure AudioPack =
struct
  datatype sample_format =
      U8
    | S8
    | S16
    | S24
    | S24In32
    | S32
    | F32
    | F64

  datatype packing = Interleaved | Planar

  datatype speaker =
      FrontLeft
    | FrontRight
    | FrontCenter
    | LowFrequency
    | BackLeft
    | BackRight
    | FrontLeftOfCenter
    | FrontRightOfCenter
    | BackCenter
    | SideLeft
    | SideRight
    | TopCenter
    | TopFrontLeft
    | TopFrontCenter
    | TopFrontRight
    | TopBackLeft
    | TopBackCenter
    | TopBackRight
    | UnknownSpeaker

  datatype channel_layout =
      Mono
    | Stereo
    | Quad
    | Surround51
    | Surround51Side
    | Surround71
    | CustomSpeakers of speaker list
    | Discrete of int

  datatype scale_mode = AsymmetricFullScale | Symmetric

  fun bytesPerSample U8 = 1
    | bytesPerSample S8 = 1
    | bytesPerSample S16 = 2
    | bytesPerSample S24 = 3
    | bytesPerSample S24In32 = 4
    | bytesPerSample S32 = 4
    | bytesPerSample F32 = 4
    | bytesPerSample F64 = 8

  fun isFloatFormat F32 = true
    | isFloatFormat F64 = true
    | isFloatFormat _ = false

  fun bitsPerSample U8 = 8
    | bitsPerSample S8 = 8
    | bitsPerSample S16 = 16
    | bitsPerSample S24 = 24
    | bitsPerSample S24In32 = 24
    | bitsPerSample S32 = 32
    | bitsPerSample F32 = 32
    | bitsPerSample F64 = 64

  fun speakersOf Mono = [FrontCenter]
    | speakersOf Stereo = [FrontLeft, FrontRight]
    | speakersOf Quad = [FrontLeft, FrontRight, BackLeft, BackRight]
    | speakersOf Surround51 = [FrontLeft, FrontRight, FrontCenter, LowFrequency, BackLeft, BackRight]
    | speakersOf Surround51Side = [FrontLeft, FrontRight, FrontCenter, LowFrequency, SideLeft, SideRight]
    | speakersOf Surround71 = [FrontLeft, FrontRight, FrontCenter, LowFrequency, BackLeft, BackRight, SideLeft, SideRight]
    | speakersOf (CustomSpeakers ss) = ss
    | speakersOf (Discrete n) = List.tabulate (Int.max (0, n), fn _ => UnknownSpeaker)

  fun channelCount Mono = 1
    | channelCount Stereo = 2
    | channelCount Quad = 4
    | channelCount Surround51 = 6
    | channelCount Surround51Side = 6
    | channelCount Surround71 = 8
    | channelCount (CustomSpeakers ss) = length ss
    | channelCount (Discrete n) = n

  fun speakerBit FrontLeft : Word32.word = 0wx00001
    | speakerBit FrontRight = 0wx00002
    | speakerBit FrontCenter = 0wx00004
    | speakerBit LowFrequency = 0wx00008
    | speakerBit BackLeft = 0wx00010
    | speakerBit BackRight = 0wx00020
    | speakerBit FrontLeftOfCenter = 0wx00040
    | speakerBit FrontRightOfCenter = 0wx00080
    | speakerBit BackCenter = 0wx00100
    | speakerBit SideLeft = 0wx00200
    | speakerBit SideRight = 0wx00400
    | speakerBit TopCenter = 0wx00800
    | speakerBit TopFrontLeft = 0wx01000
    | speakerBit TopFrontCenter = 0wx02000
    | speakerBit TopFrontRight = 0wx04000
    | speakerBit TopBackLeft = 0wx08000
    | speakerBit TopBackCenter = 0wx10000
    | speakerBit TopBackRight = 0wx20000
    | speakerBit UnknownSpeaker = 0w0

  val allSpeakersOrdered = [
    FrontLeft, FrontRight, FrontCenter, LowFrequency,
    BackLeft, BackRight, FrontLeftOfCenter, FrontRightOfCenter,
    BackCenter, SideLeft, SideRight, TopCenter,
    TopFrontLeft, TopFrontCenter, TopFrontRight,
    TopBackLeft, TopBackCenter, TopBackRight
  ]

  fun speakerMask (lay : channel_layout) : Word32.word =
    case lay of
      Discrete _ => 0w0
    | _ => List.foldl (fn (sp, acc) => Word32.orb (acc, speakerBit sp)) 0w0 (speakersOf lay)

  fun layoutFromMask (channels : int, mask : Word32.word) : channel_layout =
    if mask = 0w0 then
      case channels of
        1 => Mono
      | 2 => Stereo
      | _ => Discrete channels
    else
      let
        val matched =
          List.filter (fn sp => Word32.andb (mask, speakerBit sp) <> 0w0) allSpeakersOrdered
      in
        if length matched <> channels then Discrete channels
        else if matched = speakersOf Mono then Mono
        else if matched = speakersOf Stereo then Stereo
        else if matched = speakersOf Quad then Quad
        else if matched = speakersOf Surround51 then Surround51
        else if matched = speakersOf Surround51Side then Surround51Side
        else if matched = speakersOf Surround71 then Surround71
        else CustomSpeakers matched
      end

  fun clampReal (lo : real, hi : real, x : real) : real =
    if Real.isNan x then 0.0
    else if x < lo then lo
    else if x > hi then hi
    else x

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  (* ---- Sample decoders from Word8Vector / Word8Array ---- *)

  fun readSampleF64Vec (fmt : sample_format, v : Word8Vector.vector, off : int) : real =
    case fmt of
      U8 => (Real.fromInt (Word8.toInt (Word8Vector.sub (v, off))) - 128.0) / 128.0
    | S8 => Real.fromInt (Binary.getI8 (v, off)) / 128.0
    | S16 => Real.fromInt (Binary.getI16LE (v, off)) / 32768.0
    | S24 => Real.fromInt (Binary.getI24LE (v, off)) / 8388608.0
    | S24In32 => Real.fromInt (Binary.getI24LE (v, off + 1)) / 8388608.0
    | S32 => Real.fromLargeInt (Int32.toLarge (Binary.getI32LE (v, off))) / 2147483648.0
    | F32 => BinaryFloat.getF32LE (v, off)
    | F64 => BinaryFloat.getF64LE (v, off)

  fun arrGetI8 (a : Word8Array.array, off : int) : int =
    let val u = Word8.toInt (Word8Array.sub (a, off))
    in if u >= 128 then u - 256 else u end

  fun arrGetI16LE (a : Word8Array.array, off : int) : int =
    let val u = Word8.toInt (Word8Array.sub (a, off)) + Word8.toInt (Word8Array.sub (a, off + 1)) * 256
    in if u >= 32768 then u - 65536 else u end

  fun arrGetI24LE (a : Word8Array.array, off : int) : int =
    let
      val u =
        Word8.toInt (Word8Array.sub (a, off))
        + Word8.toInt (Word8Array.sub (a, off + 1)) * 256
        + Word8.toInt (Word8Array.sub (a, off + 2)) * 65536
    in if u >= 8388608 then u - 16777216 else u end

  fun arrSubVec (a : Word8Array.array, off : int, n : int) : Word8Vector.vector =
    Word8ArraySlice.vector (Word8ArraySlice.slice (a, off, SOME n))

  fun readSampleF64Arr (fmt : sample_format, a : Word8Array.array, off : int) : real =
    case fmt of
      U8 => (Real.fromInt (Word8.toInt (Word8Array.sub (a, off))) - 128.0) / 128.0
    | S8 => Real.fromInt (arrGetI8 (a, off)) / 128.0
    | S16 => Real.fromInt (arrGetI16LE (a, off)) / 32768.0
    | S24 => Real.fromInt (arrGetI24LE (a, off)) / 8388608.0
    | S24In32 => Real.fromInt (arrGetI24LE (a, off + 1)) / 8388608.0
    | S32 => Real.fromLargeInt (Int32.toLarge (Binary.getI32LE (arrSubVec (a, off, 4), 0))) / 2147483648.0
    | F32 => BinaryFloat.getF32LE (arrSubVec (a, off, 4), 0)
    | F64 => BinaryFloat.getF64LE (arrSubVec (a, off, 8), 0)

  val minI32Inf = IntInf.fromString "~2147483648"
  val maxI32Inf = IntInf.fromString "2147483647"
  val minI32 = Option.valOf minI32Inf
  val maxI32 = Option.valOf maxI32Inf
  val pow32Inf = IntInf.pow (IntInf.fromInt 2, 32)

  fun roundToInt (x : real) : int =
    if Real.isNan x then 0
    else Real.round x handle Overflow => if x < 0.0 then ~1073741824 else 1073741823

  fun writeSampleF64ArrWith (scale : scale_mode, fmt : sample_format, a : Word8Array.array, off : int, x : real, ditherLsb : real, truncate : bool) : unit =
    let
      fun qInt (scaled : real) : int =
        let val s = scaled + ditherLsb
        in
          if truncate then Real.trunc s handle Overflow => if s < 0.0 then ~1073741824 else 1073741823
          else roundToInt s
        end
    in
      case fmt of
        U8 =>
          let
            val k = case scale of AsymmetricFullScale => 128.0 | Symmetric => 127.0
            val c = clampReal (~1.0, 1.0, x)
            val u = clampInt (0, 255, qInt (128.0 + c * k))
          in Word8Array.update (a, off, Word8.fromInt u) end
      | S8 =>
          let
            val (k, lo) = case scale of AsymmetricFullScale => (128.0, ~128) | Symmetric => (127.0, ~127)
            val s = clampInt (lo, 127, qInt (clampReal (~1.0, 1.0, x) * k))
          in Word8Array.update (a, off, Word8.fromInt (if s < 0 then s + 256 else s)) end
      | S16 =>
          let
            val (k, lo) = case scale of AsymmetricFullScale => (32768.0, ~32768) | Symmetric => (32767.0, ~32767)
            val s = clampInt (lo, 32767, qInt (clampReal (~1.0, 1.0, x) * k))
          in Binary.setU16LE (a, off, s) end
      | S24 =>
          let
            val (k, lo) = case scale of AsymmetricFullScale => (8388608.0, ~8388608) | Symmetric => (8388607.0, ~8388607)
            val s = clampInt (lo, 8388607, qInt (clampReal (~1.0, 1.0, x) * k))
          in Binary.setU24LE (a, off, s) end
      | S24In32 =>
          let
            val (k, lo) = case scale of AsymmetricFullScale => (8388608.0, ~8388608) | Symmetric => (8388607.0, ~8388607)
            val s = clampInt (lo, 8388607, qInt (clampReal (~1.0, 1.0, x) * k))
          in
            Word8Array.update (a, off, 0w0);
            Binary.setU24LE (a, off + 1, s)
          end
      | S32 =>
          let
            val (k, lo) =
              case scale of
                AsymmetricFullScale => (2147483648.0, minI32)
              | Symmetric => (2147483647.0, IntInf.~ maxI32)
            val scaled = clampReal (~1.0, 1.0, x) * k + ditherLsb
            val mode = if truncate then IEEEReal.TO_ZERO else IEEEReal.TO_NEAREST
            val vInf =
              if Real.isNan scaled then IntInf.fromInt 0
              else Real.toLargeInt mode scaled
            val clamped =
              if IntInf.< (vInf, lo) then lo
              else if IntInf.> (vInf, maxI32) then maxI32
              else vInf
            val uInf = if IntInf.< (clamped, IntInf.fromInt 0) then IntInf.+ (clamped, pow32Inf) else clamped
            val w = Word32.fromLargeInt uInf
          in Binary.setU32LE (a, off, w) end
      | F32 => BinaryFloat.setF32LE (a, off, x)
      | F64 => BinaryFloat.setF64LE (a, off, x)
    end

  fun writeSampleF64Arr (fmt, a, off, x) =
    writeSampleF64ArrWith (AsymmetricFullScale, fmt, a, off, x, 0.0, false)

  fun writeSilenceArr (fmt : sample_format, a : Word8Array.array, start : int, byteLen : int) : unit =
    let
      val fillB = case fmt of U8 => 0wx80 | _ => 0wx00
      val stop = start + byteLen
      fun lp i = if i >= stop then () else (Word8Array.update (a, i, fillB); lp (i + 1))
    in lp start end

  fun safeMul (a : int, b : int) : int option =
    if a < 0 orelse b < 0 then NONE
    else
      let val p = IntInf.* (IntInf.fromInt a, IntInf.fromInt b)
          val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
      in if IntInf.> (p, maxI) then NONE else SOME (IntInf.toInt p) end
end
