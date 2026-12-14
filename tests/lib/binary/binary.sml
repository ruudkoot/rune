(* libraries: test/unit *)
(* Unit tests and known-answer test vectors for lib/binary:
   Binary, BinaryFloat, ByteBuf, Base64, and Hex.
   100% 6-host portable (31-bit-safe literals, no PackReal*, Basis-only). *)
structure BinaryTest =
struct
  val check = Expect.that

  fun raisesExn (pred : exn -> bool, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle e => pred e

  fun isSubscript Subscript = true | isSubscript _ = false
  fun isSize Size = true | isSize _ = false
  fun isDomain Domain = true | isDomain _ = false
  fun isCapExceeded ByteBuf.CapacityExceeded = true | isCapExceeded _ = false

  fun vecFromHex (h : string) : Word8Vector.vector =
    case Hex.decodeBytes h of
      SOME v => v
    | NONE => raise Fail ("bad test hex: " ^ h)

  fun vecToHex (v : Word8Vector.vector) : string =
    Hex.encodeBytes v

  fun mkIntInf (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME n => n
    | NONE => raise Fail ("bad test IntInf: " ^ s)

  fun mkInt32 (s : string) : Int32.int =
    case Int32.fromString s of
      SOME n => n
    | NONE => raise Fail ("bad test Int32: " ^ s)

  val pow2_23 : real = 8388608.0
  val pow2_24 : real = 16777216.0
  val pow2_52 : real = 4503599627370496.0
  fun pow2Real (e : int) : real =
    let
      fun mul (x, k, f) = if k <= 0 then x else mul (x * f, k - 1, f)
    in
      if e >= 0 then mul (1.0, e, 2.0) else mul (1.0, ~e, 0.5)
    end

  (* ---- 1. Binary integer codecs, swaps, and bit reversal ---- *)

  fun testBinaryInts () =
    let
      val v = vecFromHex "007f80ff123456789abcdef0"
      val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
    in
      check ("getU8",
        Binary.getU8 (v, 0) = 0 andalso Binary.getU8 (v, 1) = 127
        andalso Binary.getU8 (v, 2) = 128 andalso Binary.getU8 (v, 3) = 255);
      check ("getI8",
        Binary.getI8 (v, 0) = 0 andalso Binary.getI8 (v, 1) = 127
        andalso Binary.getI8 (v, 2) = ~128 andalso Binary.getI8 (v, 3) = ~1);
      check ("getU16 BE/LE",
        Binary.getU16BE (v, 4) = 0x1234 andalso Binary.getU16LE (v, 4) = 0x3412
        andalso Binary.getU16 Binary.BigEndian (v, 4) = 0x1234
        andalso Binary.getU16 Binary.LittleEndian (v, 4) = 0x3412);
      check ("getI16 BE/LE",
        Binary.getI16BE (v, 1) = 0x7F80 andalso Binary.getI16BE (v, 2) = ~32513
        andalso Binary.getI16BE (vecFromHex "8000", 0) = ~32768
        andalso Binary.getI16BE (vecFromHex "ffff", 0) = ~1
        andalso Binary.getI16LE (vecFromHex "0080", 0) = ~32768
        andalso Binary.getI16 Binary.LittleEndian (vecFromHex "feff", 0) = ~2);
      check ("getU24BE",
        Binary.getU24BE (v, 4) = 0x123456
        andalso Binary.getU24BE (vecFromHex "ffffff", 0) = 16777215
        andalso Binary.getU24BE (vecFromHex "000000", 0) = 0);
      check ("getU32 BE/LE",
        Binary.getU32BE (v, 4) = (0wx12345678 : Word32.word)
        andalso Binary.getU32LE (v, 4) = (0wx78563412 : Word32.word)
        andalso Binary.getU32 Binary.BigEndian (v, 8) = (0wx9ABCDEF0 : Word32.word)
        andalso Binary.getU32 Binary.LittleEndian (v, 8) = (0wxF0DEBC9A : Word32.word));
      check ("getI32 BE/LE edges",
        Binary.getI32BE (vecFromHex "7fffffff", 0) = mkInt32 "2147483647"
        andalso Binary.getI32BE (vecFromHex "80000000", 0) = mkInt32 "~2147483648"
        andalso Binary.getI32BE (vecFromHex "ffffffff", 0) = mkInt32 "~1"
        andalso Binary.getI32LE (vecFromHex "00000080", 0) = mkInt32 "~2147483648"
        andalso Binary.getI32 Binary.LittleEndian (vecFromHex "ffffff7f", 0) = mkInt32 "2147483647");
      check ("getU64/getI64 BE/LE",
        Binary.getU64BE (v, 4) = mkIntInf "1311768467463790320"
        andalso Binary.getU64LE (v, 4) = mkIntInf "17356517385562371090"
        andalso Binary.getU64 Binary.BigEndian (vecFromHex "ffffffffffffffff", 0) = mkIntInf "18446744073709551615"
        andalso Binary.getI64BE (vecFromHex "7fffffffffffffff", 0) = mkIntInf "9223372036854775807"
        andalso Binary.getI64BE (vecFromHex "8000000000000000", 0) = mkIntInf "~9223372036854775808"
        andalso Binary.getI64BE (vecFromHex "ffffffffffffffff", 0) = mkIntInf "~1"
        andalso Binary.getI64LE (vecFromHex "0000000000000080", 0) = mkIntInf "~9223372036854775808"
        andalso Binary.getI64LE (vecFromHex "feffffffffffffff", 0) = mkIntInf "~2");
      check ("bounds checks on get*",
        raisesExn (isSubscript, fn () => Binary.getU8 (v, ~1))
        andalso raisesExn (isSubscript, fn () => Binary.getU8 (v, 12))
        andalso raisesExn (isSubscript, fn () => Binary.getU16BE (v, 11))
        andalso raisesExn (isSubscript, fn () => Binary.getU16LE (v, maxI))
        andalso raisesExn (isSubscript, fn () => Binary.getU24BE (v, 10))
        andalso raisesExn (isSubscript, fn () => Binary.getU32BE (v, 9))
        andalso raisesExn (isSubscript, fn () => Binary.getU32LE (v, maxI))
        andalso raisesExn (isSubscript, fn () => Binary.getU64BE (v, 5))
        andalso raisesExn (isSubscript, fn () => Binary.getI64LE (v, ~1))
        andalso raisesExn (isSubscript, fn () => Binary.getU64BE (v, maxI)));

      (* Writers & atomic bounds checks *)
      let
        val a = Word8Array.array (16, 0wxAA)
        val () = Binary.setU16BE (a, 0, 0x1234)
        val () = Binary.setU16LE (a, 2, ~2)
        val () = Binary.setU32BE (a, 4, 0wxDEADBEEF)
        val () = Binary.setU32LE (a, 8, 0wx01020304)
        val () = Binary.setU16 Binary.BigEndian (a, 12, 0xCAFE)
        val () = Binary.setU16 Binary.LittleEndian (a, 14, 0xBABE)
        val atomicFail =
          raisesExn (isSubscript, fn () => Binary.setU32BE (a, 14, 0wx11223344))
          andalso raisesExn (isSubscript, fn () => Binary.setU16BE (a, maxI, 0))
          andalso raisesExn (isSubscript, fn () => Binary.setU64BE (a, 10, IntInf.fromInt 1))
        val out = Word8Array.vector a
        val a64 = Word8Array.array (16, 0w0)
        val () = Binary.setU64BE (a64, 0, mkIntInf "~1")
        val () = Binary.setU64LE (a64, 8, mkIntInf "1311768467463790320")
        val a64b = Word8Array.array (16, 0w0)
        val () = Binary.setU64 Binary.BigEndian (a64b, 0, mkIntInf "~9223372036854775808")
        val () = Binary.setU64 Binary.LittleEndian (a64b, 8, mkIntInf "18446744073709551618")
      in
        check ("setU16/setU32 + atomic bounds",
          atomicFail andalso vecToHex out = "1234feffdeadbeef04030201cafebeba");
        check ("setU64 BE/LE negative & wrap",
          vecToHex (Word8Array.vector a64) = "fffffffffffffffff0debc9a78563412"
          andalso vecToHex (Word8Array.vector a64b) = "80000000000000000200000000000000")
      end
    end

  fun testBinaryConversionsAndBits () =
    let
      val u32Ok =
        Binary.u32ToInt (0w0 : Word32.word) = SOME 0
        andalso Binary.u32ToInt (0wx3FFFFFFF : Word32.word) = SOME 1073741823
        andalso (case Int.maxInt of
                   SOME m =>
                     if m = 1073741823 then
                       Binary.u32ToInt (0wx40000000 : Word32.word) = NONE
                       andalso Binary.u32ToInt (0wxFFFFFFFF : Word32.word) = NONE
                     else if m div 65536 < 65536 then
                       Binary.u32ToInt (0wx7FFFFFFF : Word32.word) = SOME m
                       andalso Binary.u32ToInt (0wx80000000 : Word32.word) = NONE
                       andalso Binary.u32ToInt (0wxFFFFFFFF : Word32.word) = NONE
                     else
                       Binary.u32ToInt (0wxFFFFFFFF : Word32.word) = SOME (65535 * 65536 + 65535)
                 | NONE => true)
      val i32Samples : (Word32.word * Int32.int) list = [
        (0wx00000000, mkInt32 "0"),
        (0wx00000001, mkInt32 "1"),
        (0wx0000FFFF, mkInt32 "65535"),
        (0wx00010000, mkInt32 "65536"),
        (0wx7FFFFFFF, mkInt32 "2147483647"),
        (0wx80000000, mkInt32 "~2147483648"),
        (0wx80000001, mkInt32 "~2147483647"),
        (0wxFFFF0000, mkInt32 "~65536"),
        (0wxFFFEFFFF, mkInt32 "~65537"),
        (0wxFFFFFFFF, mkInt32 "~1")
      ]
      fun refRevByte b =
        let
          fun go (8, _, acc) = Word8.fromInt acc
            | go (k, x, acc) = go (k + 1, x div 2, acc * 2 + (x mod 2))
        in go (0, b, 0) end
      val all256 = Word8Vector.tabulate (256, Word8.fromInt)
      val ref256 = Word8Vector.tabulate (256, refRevByte)
    in
      check ("u32ToInt", u32Ok);
      check ("word32 <-> int32 edges",
        List.all (fn (w, n) =>
          Binary.word32ToInt32 w = n andalso Binary.int32ToWord32 n = w) i32Samples);
      check ("word32ToReal exact",
        Real.== (Binary.word32ToReal 0w0, 0.0)
        andalso Real.== (Binary.word32ToReal 0wx7FFFFFFF, 2147483647.0)
        andalso Real.== (Binary.word32ToReal 0wx80000000, 2147483648.0)
        andalso Real.== (Binary.word32ToReal 0wxFFFFFFFF, 4294967295.0));
      check ("swap16",
        vecToHex (Binary.swap16 (vecFromHex "")) = ""
        andalso vecToHex (Binary.swap16 (vecFromHex "01020304")) = "02010403"
        andalso raisesExn (isSize, fn () => Binary.swap16 (vecFromHex "010203")));
      check ("swap32",
        vecToHex (Binary.swap32 (vecFromHex "")) = ""
        andalso vecToHex (Binary.swap32 (vecFromHex "01020304aabbccdd")) = "04030201ddccbbaa"
        andalso raisesExn (isSize, fn () => Binary.swap32 (vecFromHex "0102"))
        andalso raisesExn (isSize, fn () => Binary.swap32 (vecFromHex "0102030405")));
      check ("reverseBitsByte & reverseBitsVec exhaustive 0..255",
        List.all (fn b => Binary.reverseBitsByte (Word8.fromInt b) = refRevByte b) (List.tabulate (256, fn i => i))
        andalso Binary.reverseBitsVec all256 = ref256
        andalso Binary.reverseBitsVec ref256 = all256
        andalso Word8Vector.length (Binary.reverseBitsVec (vecFromHex "")) = 0)
    end

  (* ---- 2. BinaryFloat IEEE-754 binary32 & binary64 KATs ---- *)

  fun testBinaryFloat32 () =
    let
      fun rtBe hex = vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, BinaryFloat.getF32BE (vecFromHex hex, 0)))
      fun rtLe hex =
        let
          val leBytes = Binary.swap32 (vecFromHex hex)
          val x = BinaryFloat.getF32LE (leBytes, 0)
        in
          vecToHex (Binary.swap32 (BinaryFloat.encodeF32 (Binary.LittleEndian, x)))
        end
      val exactF32Hex = [
        "00000000", "80000000",
        "3f800000", "bf800000", "3fc00000", "c0200000", "3dcccccd",
        "7f800000", "ff800000",
        "00000001", "80000001", "00000002", "00000200",
        "00080000", "00100000", "00200000", "00400000", "007fffff", "807fffff",
        "00800000", "80800000", "7f7fffff", "ff7fffff"
      ]
      val maxF32 = (2.0 - 1.0 / pow2_23) * pow2Real 127
      val halfUlpMaxF32 = pow2Real 103
      val minSub32 = pow2Real ~149
      val halfMinSub32 = pow2Real ~150
      val minNorm32 = pow2Real ~126
      val pNan = BinaryFloat.getF32BE (vecFromHex "7f800001", 0)
      val nNan = BinaryFloat.getF32BE (vecFromHex "ff800001", 0)
      val negZ = BinaryFloat.getF32BE (vecFromHex "80000000", 0)
      val posZ = BinaryFloat.getF32BE (vecFromHex "00000000", 0)
      val posInf = BinaryFloat.getF32BE (vecFromHex "7f800000", 0)
      val negInf = BinaryFloat.getF32BE (vecFromHex "ff800000", 0)

      val a = Word8Array.array (8, 0wx55)
      val () = BinaryFloat.setF32BE (a, 0, 1.5)
      val () = BinaryFloat.setF32LE (a, 4, ~2.5)
    in
      check ("f32 bit-exact round-trip BE & LE",
        List.all (fn h => rtBe h = h andalso rtLe h = h) exactF32Hex);
      check ("f32 signed zero & infinities",
        Real.== (posZ, 0.0) andalso not (Real.signBit posZ)
        andalso Real.== (negZ, 0.0) andalso Real.signBit negZ
        andalso not (Real.isFinite posInf) andalso posInf > 0.0
        andalso not (Real.isFinite negInf) andalso negInf < 0.0);
      check ("f32 canonical NaN preserves sign",
        Real.isNan pNan andalso not (Real.signBit pNan)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pNan)) = "7fc00000"
        andalso Real.isNan nNan andalso Real.signBit nNan
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, nNan)) = "ffc00000");
      check ("f32 normal ties-to-even rounding",
        vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0 + 1.0 / pow2_24)) = "3f800000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0 + 3.0 / pow2_24)) = "3f800002"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0 + 1.0 / pow2_24 + 1.0 / pow2_52)) = "3f800001"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0 + 1.0 / pow2_24 - 1.0 / pow2_52)) = "3f800000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 2.0 - 1.0 / pow2_24)) = "40000000");
      check ("f32 overflow & maxFinite boundary",
        vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, maxF32)) = "7f7fffff"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, maxF32 + halfUlpMaxF32)) = "7f800000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, ~(maxF32 + halfUlpMaxF32))) = "ff800000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, maxF32 + halfUlpMaxF32 * (1.0 - 1.0 / pow2_24))) = "7f7fffff"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0E40)) = "7f800000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, ~1.0E40)) = "ff800000");
      check ("f32 subnormal ties, carry-to-normal & shift=53 underflow",
        (* Largest subnormal + 0.5 ulp carries into minNormal (0x00800000)! *)
        vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, minNorm32 - halfMinSub32)) = "00800000"
        (* Shift 30: e=~127 even tie vs odd tie *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 0.5 * minNorm32 + halfMinSub32)) = "00400000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 0.5 * minNorm32 + 3.0 * halfMinSub32)) = "00400002"
        (* Shift 32: e=~129 exact tie vs sticky bit *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pow2Real ~129 + halfMinSub32)) = "00100000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pow2Real ~129 + 3.0 * halfMinSub32)) = "00100002"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pow2Real ~129 + halfMinSub32 + pow2Real ~180)) = "00100001"
        (* Shift 33..52: e=~130 sticky in low 32 bits *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pow2Real ~130 + halfMinSub32)) = "00080000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, pow2Real ~130 + halfMinSub32 + pow2Real ~180)) = "00080001"
        (* Shift 52: e=~149 tie 1.5 * minSub32 -> 2 (even), 2.5 * minSub32 -> 2 (even) *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, minSub32 + halfMinSub32)) = "00000002"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 2.0 * minSub32 + halfMinSub32)) = "00000002"
        (* Shift 53: e=~150 exact half rounds to 0, just above half rounds to 1 *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, halfMinSub32)) = "00000000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, halfMinSub32 * (1.0 + 1.0 / pow2_52))) = "00000001"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, ~halfMinSub32)) = "80000000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, ~(halfMinSub32 * (1.0 + 1.0 / pow2_52)))) = "80000001"
        (* Deep underflow preserves sign *)
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, 1.0E~100)) = "00000000"
        andalso vecToHex (BinaryFloat.encodeF32 (Binary.BigEndian, ~1.0E~100)) = "80000000");
      check ("setF32BE/LE & getF32",
        vecToHex (Word8Array.vector a) = "3fc00000000020c0"
        andalso Real.== (BinaryFloat.getF32 Binary.BigEndian (Word8Array.vector a, 0), 1.5)
        andalso Real.== (BinaryFloat.getF32 Binary.LittleEndian (Word8Array.vector a, 4), ~2.5)
        andalso raisesExn (isSubscript, fn () => BinaryFloat.getF32BE (vecFromHex "010203", 0))
        andalso raisesExn (isSubscript, fn () => BinaryFloat.setF32BE (a, 5, 1.0)))
    end

  fun testBinaryFloat64 () =
    let
      fun revVec v =
        let val n = Word8Vector.length v
        in Word8Vector.tabulate (n, fn i => Word8Vector.sub (v, n - 1 - i)) end
      fun rtBe hex = vecToHex (BinaryFloat.encodeF64 (Binary.BigEndian, BinaryFloat.getF64BE (vecFromHex hex, 0)))
      fun rtLe hex =
        let
          val leBytes = revVec (vecFromHex hex)
          val x = BinaryFloat.getF64LE (leBytes, 0)
        in
          vecToHex (revVec (BinaryFloat.encodeF64 (Binary.LittleEndian, x)))
        end
      val exactF64Hex = [
        "0000000000000000", "8000000000000000",
        "3ff0000000000000", "bff0000000000000",
        "c002000000000000", "400921fb54442d18",
        "7ff0000000000000", "fff0000000000000",
        "0000000000000001", "8000000000000001",
        "0000000080000000", "0000000100000000",
        "0008000000000000", "000fffffffffffff", "800fffffffffffff",
        "0010000000000000", "8010000000000000",
        "7fefffffffffffff", "ffefffffffffffff"
      ]
      val pNan = BinaryFloat.getF64BE (vecFromHex "7ff0000000000001", 0)
      val nNan = BinaryFloat.getF64BE (vecFromHex "fff0000000000001", 0)
      val a = Word8Array.array (16, 0wxEE)
      val () = BinaryFloat.setF64BE (a, 0, 1.0)
      val () = BinaryFloat.setF64LE (a, 8, ~2.25)
      val atomicFail = raisesExn (isSubscript, fn () => BinaryFloat.setF64BE (a, 10, 1.0))
    in
      check ("f64 bit-exact round-trip BE & LE (normals, subnormals, edges)",
        List.all (fn h => rtBe h = h andalso rtLe h = h) exactF64Hex);
      check ("f64 known constants match Basis",
        Real.== (BinaryFloat.getF64BE (vecFromHex "0000000000000001", 0), Real.minPos)
        andalso Real.== (BinaryFloat.getF64BE (vecFromHex "0010000000000000", 0), Real.minNormalPos)
        andalso Real.== (BinaryFloat.getF64BE (vecFromHex "7fefffffffffffff", 0), Real.maxFinite)
        andalso Real.== (BinaryFloat.getF64BE (vecFromHex "3ff0000000000000", 0), 1.0));
      check ("f64 NaN preserves sign",
        Real.isNan pNan andalso not (Real.signBit pNan)
        andalso vecToHex (BinaryFloat.encodeF64 (Binary.BigEndian, pNan)) = "7ff8000000000000"
        andalso Real.isNan nNan andalso Real.signBit nNan
        andalso vecToHex (BinaryFloat.encodeF64 (Binary.BigEndian, nNan)) = "fff8000000000000");
      check ("setF64BE/LE, getF64, atomic bounds",
        atomicFail
        andalso vecToHex (Word8Array.vector a) = "3ff000000000000000000000000002c0"
        andalso Real.== (BinaryFloat.getF64 Binary.BigEndian (Word8Array.vector a, 0), 1.0)
        andalso Real.== (BinaryFloat.getF64 Binary.LittleEndian (Word8Array.vector a, 8), ~2.25)
        andalso raisesExn (isSubscript, fn () => BinaryFloat.getF64BE (vecFromHex "01020304050607", 0)))
    end

  (* ---- 3. ByteBuf ---- *)

  fun testByteBuf () =
    let
      val b = ByteBuf.new 0
      val () = ByteBuf.pushByte (b, 0wxAA)
      val () = ByteBuf.pushIntByte (b, ~1)
      val () = ByteBuf.pushU16BE (b, 0x1234)
      val () = ByteBuf.pushU16LE (b, 0x5678)
      val () = ByteBuf.pushU24BE (b, 0xABCDEF)
      val () = ByteBuf.pushU32BE (b, 0wx01020304)
      val () = ByteBuf.pushU32LE (b, 0wx05060708)
      val () = ByteBuf.pushU64BE (b, mkIntInf "1311768467463790320")
      val () = ByteBuf.pushU64LE (b, mkIntInf "~1")
      val () = ByteBuf.pushU16 Binary.BigEndian (b, 0xBEEF)
      val () = ByteBuf.pushU32 Binary.LittleEndian (b, 0wxCAFEBABE)
      val () = ByteBuf.pushU64 Binary.BigEndian (b, mkIntInf "1")
      val snap1 = ByteBuf.toVector b
      val () = ByteBuf.setU16BE (b, 2, 0x9988)
      val () = ByteBuf.setU16LE (b, 4, 0x7766)
      val () = ByteBuf.setU32BE (b, 9, 0wxDEADBEEF)
      val () = ByteBuf.setU32LE (b, 13, 0wx11223344)
      val () = ByteBuf.update (b, 0, 0wx11)
      val snap2 = ByteBuf.toVector b

      (* Clear + pushZeros must overwrite stale non-zero backing bytes! *)
      val () = ByteBuf.clear b
      val () = ByteBuf.pushZeros (b, 5)
      val () = ByteBuf.padAlign (b, 4)
      val snapZ = ByteBuf.toVector b

      (* pushBytes, pushSlice, pushString *)
      val () = ByteBuf.clear b
      val () = ByteBuf.pushString (b, "Hi")
      val () = ByteBuf.pushBytes (b, vecFromHex "21")
      val () = ByteBuf.pushSlice (b, Word8VectorSlice.slice (vecFromHex "0041424300", 1, SOME 3))
      val snapStr = Byte.bytesToString (ByteBuf.toVector b)

      (* copySelf: dist=1 RLE, non-overlap, small overlap, large doubling overlap *)
      val lz = ByteBuf.new 4
      val () = ByteBuf.pushString (lz, "A")
      val () = ByteBuf.copySelf (lz, 1, 5)          (* AAAAAA *)
      val () = ByteBuf.pushString (lz, "BC")         (* AAAAAABC *)
      val () = ByteBuf.copySelf (lz, 2, 6)          (* AAAAAABCBCBCBC *)
      val () = ByteBuf.copySelf (lz, 3, 25)         (* overlapping period 3 over >16 bytes *)
      val lzStr = Byte.bytesToString (ByteBuf.toVector lz)
      val expLz = "AAAAAABCBCBCBC" ^ "CBCCBCCBCCBCCBCCBCCBCCBCC"

      (* Bounded buffer cap & overflow safety *)
      val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
      val capB = ByteBuf.newBounded {initial = 1000, maxBytes = 6}
      val () = ByteBuf.pushU32BE (capB, 0wx01020304)
      val capChecks =
        ByteBuf.length capB = 4
        andalso raisesExn (isCapExceeded, fn () => ByteBuf.pushU32BE (capB, 0wx05060708))
        andalso ByteBuf.length capB = 4
        andalso raisesExn (isCapExceeded, fn () => ByteBuf.reserve (capB, maxI))
        andalso raisesExn (isCapExceeded, fn () => ByteBuf.copySelf (capB, 2, 3))
        andalso ByteBuf.length capB = 4
        andalso (ByteBuf.copySelf (capB, 2, 2); ByteBuf.length capB = 6)
        andalso vecToHex (ByteBuf.toVector capB) = "010203040304"
        andalso raisesExn (isCapExceeded, fn () => ByteBuf.pushByte (capB, 0w0))
        andalso raisesExn (isDomain, fn () => ByteBuf.newBounded {initial = 0, maxBytes = ~1})
        andalso raisesExn (isDomain, fn () => ByteBuf.padAlign (capB, 0))
        andalso raisesExn (isDomain, fn () => ByteBuf.copySelf (capB, 0, 1))
        andalso raisesExn (isDomain, fn () => ByteBuf.copySelf (capB, 7, 1))
        andalso raisesExn (isDomain, fn () => ByteBuf.copySelf (capB, 1, ~1))
        andalso raisesExn (isSubscript, fn () => ByteBuf.sub (capB, ~1))
        andalso raisesExn (isSubscript, fn () => ByteBuf.sub (capB, 6))
        andalso raisesExn (isSubscript, fn () => ByteBuf.update (capB, 6, 0w0))
        andalso raisesExn (isSubscript, fn () => ByteBuf.setU16BE (capB, 5, 0))
        andalso raisesExn (isSubscript, fn () => ByteBuf.setU32BE (capB, 3, 0w0))
    in
      check ("ByteBuf snapshot immutability & pushes",
        vecToHex snap1 = "aaff12347856abcdef0102030408070605123456789abcdef0ffffffffffffffffbeefbebafeca0000000000000001");
      check ("ByteBuf backpatch & update",
        vecToHex snap2 = "11ff99886677abcdefdeadbeef44332211123456789abcdef0ffffffffffffffffbeefbebafeca0000000000000001"
        andalso ByteBuf.sub (capB, 0) = 0wx01);
      check ("ByteBuf clear + pushZeros + padAlign",
        vecToHex snapZ = "0000000000000000");
      check ("ByteBuf pushString/pushBytes/pushSlice",
        snapStr = "Hi!ABC");
      check ("ByteBuf copySelf RLE & overlapping LZ77",
        lzStr = expLz);
      check ("ByteBuf bounded cap & exceptions", capChecks)
    end

  (* ---- 4. Base64 RFC 4648 KATs & strict/lenient modes ---- *)

  fun testBase64 () =
    let
      val rfc4648 = [
        ("", ""),
        ("f", "Zg=="),
        ("fo", "Zm8="),
        ("foo", "Zm9v"),
        ("foob", "Zm9vYg=="),
        ("fooba", "Zm9vYmE="),
        ("foobar", "Zm9vYmFy")
      ]
      val rfcUnpadded = [
        ("", ""),
        ("f", "Zg"),
        ("fo", "Zm8"),
        ("foo", "Zm9v"),
        ("foob", "Zm9vYg"),
        ("fooba", "Zm9vYmE"),
        ("foobar", "Zm9vYmFy")
      ]
      val specialBytes = vecFromHex "fbefff"
    in
      check ("RFC 4648 standard padded vectors",
        List.all (fn (raw, enc) =>
          Base64.encodeString raw = enc
          andalso Base64.decodeString enc = SOME raw) rfc4648);
      check ("RFC 4648 unpadded & URL-safe vectors",
        List.all (fn (raw, enc) =>
          Base64.encodeWith {alphabet = Base64.UrlSafe, pad = false} (Byte.stringToBytes raw) = enc
          andalso Option.map Byte.bytesToString (Base64.decodeWith Base64.urlSafe enc) = SOME raw) rfcUnpadded);
      check ("standard vs urlSafe 62/63 chars",
        Base64.encode specialBytes = "++//"
        andalso Base64.encodeWith {alphabet = Base64.UrlSafe, pad = false} specialBytes = "--__"
        andalso Base64.decode "++//" = SOME specialBytes
        andalso Base64.decode "--__" = NONE
        andalso Base64.decodeWith Base64.urlSafe "--__" = SOME specialBytes
        andalso Base64.decodeWith Base64.urlSafe "++//" = NONE
        andalso Base64.decodeWith Base64.standardLenient "+-/_" = SOME specialBytes);
      check ("standardStrict whitespace & validation",
        Base64.decodeString " \t\r\n S G V s \n b G 8 = \r\n " = SOME "Hello"
        andalso Base64.decodeString "T Q = =" = SOME "M"
        andalso Base64.decodeString "   \t\r\n  " = SOME ""
        andalso Base64.decode "TR==" = NONE       (* non-zero 4 pad bits *)
        andalso Base64.decode "TWF=" = NONE       (* non-zero 2 pad bits *)
        andalso Base64.decode "Zg" = NONE         (* missing padding *)
        andalso Base64.decode "Zm8" = NONE        (* missing padding *)
        andalso Base64.decode "A" = NONE          (* len mod 4 = 1 *)
        andalso Base64.decode "AAAAA" = NONE
        andalso Base64.decode "TQ=" = NONE        (* truncated padding *)
        andalso Base64.decode "TQ==TQ==" = NONE   (* mid-stream padding *)
        andalso Base64.decode "====" = NONE
        andalso Base64.decode "A===" = NONE
        andalso Base64.decode "TWF!" = NONE
        andalso Base64.decode "TW\000u" = NONE
        andalso Base64.decode "TW\128u" = NONE);
      check ("standardLenient & urlSafe modes",
        Option.map Byte.bytesToString (Base64.decodeWith Base64.standardLenient "TR==") = SOME "M"
        andalso Option.map Byte.bytesToString (Base64.decodeWith Base64.standardLenient "TWF=") = SOME "Ma"
        andalso Option.map Byte.bytesToString (Base64.decodeWith Base64.standardLenient "Zg") = SOME "f"
        andalso Option.map Byte.bytesToString (Base64.decodeWith Base64.standardLenient "Zm8") = SOME "fo"
        andalso Base64.decodeWith Base64.standardLenient "TQ=" = NONE
        andalso Base64.decodeWith Base64.standardLenient "A" = NONE
        andalso Base64.decodeWith Base64.urlSafe " TWFu " = NONE
        andalso Base64.decodeWith Base64.urlSafe "TR" = NONE
        andalso Base64.decodeWith Base64.urlSafe "TWF" = NONE
        andalso Option.map Byte.bytesToString (Base64.decodeWith Base64.urlSafe "Zg==") = SOME "f")
    end

  (* ---- 5. Hex ---- *)

  fun testHex () =
    let
      val allBytesStr = CharVector.tabulate (256, Char.chr)
      val allBytesVec = Byte.stringToBytes allBytesStr
      val loHex = Hex.fromBytes allBytesStr
      val hiHex = Hex.fromBytesUpper allBytesStr
      fun refHexVal c =
        if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
        else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
        else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
        else NONE
    in
      check ("Hex empty & KATs",
        Hex.fromBytes "" = ""
        andalso Hex.fromBytesUpper "" = ""
        andalso Hex.toBytes "" = SOME ""
        andalso Hex.encodeBytes (vecFromHex "") = ""
        andalso Hex.decodeBytes "" = SOME (vecFromHex "")
        andalso Hex.fromBytes "\000\001\127\128\255" = "00017f80ff"
        andalso Hex.fromBytesUpper "\000\001\127\128\255" = "00017F80FF"
        andalso Hex.toBytes "00017F80ff" = SOME "\000\001\127\128\255");
      check ("Hex 0..255 round-trip string & Word8Vector",
        String.size loHex = 512 andalso String.size hiHex = 512
        andalso Hex.encodeBytes allBytesVec = loHex
        andalso Hex.encodeBytesUpper allBytesVec = hiHex
        andalso Hex.toBytes loHex = SOME allBytesStr
        andalso Hex.toBytes hiHex = SOME allBytesStr
        andalso Hex.decodeBytes loHex = SOME allBytesVec
        andalso Hex.decodeBytes hiHex = SOME allBytesVec);
      check ("Hex rejects odd/invalid inputs",
        Hex.toBytes "a" = NONE
        andalso Hex.toBytes "abc" = NONE
        andalso Hex.toBytes "zz" = NONE
        andalso Hex.toBytes "00zz" = NONE
        andalso Hex.toBytes "00 11" = NONE
        andalso Hex.toBytes "0g" = NONE
        andalso Hex.toBytes "0G" = NONE
        andalso Hex.toBytes "/0" = NONE
        andalso Hex.toBytes ":0" = NONE
        andalso Hex.decodeBytes "\000\000" = NONE
        andalso Hex.decodeBytes "\255\255" = NONE);
      check ("Hex.digitVal & Hex.isDigit exhaustive 0..255",
        List.all (fn code =>
          let val c = Char.chr code
          in Hex.digitVal c = refHexVal c andalso Hex.isDigit c = Option.isSome (refHexVal c) end)
          (List.tabulate (256, fn i => i)))
    end

  val tests =
    Test.describe "binary"
      [Test.it "binary-ints" testBinaryInts,
       Test.it "binary-conversions-and-bits" testBinaryConversionsAndBits,
       Test.it "binary-float-32" testBinaryFloat32,
       Test.it "binary-float-64" testBinaryFloat64,
       Test.it "byte-buf" testByteBuf,
       Test.it "base64" testBase64,
       Test.it "hex" testHex]
end

structure BinaryMain = Main (struct val name = "binary" val tests = BinaryTest.tests end)
val () = BinaryMain.main ()
