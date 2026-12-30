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
    case Hex.decode h of
      SOME v => v
    | NONE => raise Fail ("bad test hex: " ^ h)

  fun vecToHex (v : Word8Vector.vector) : string =
    Hex.encode v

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
      val loHex = Hex.encodeString allBytesStr
      val hiHex = Hex.encodeStringUpper allBytesStr
      fun refHexVal c =
        if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
        else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
        else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
        else NONE
    in
      check ("Hex empty & KATs",
        Hex.encodeString "" = ""
        andalso Hex.encodeStringUpper "" = ""
        andalso Hex.decodeString "" = SOME ""
        andalso Hex.encode (vecFromHex "") = ""
        andalso Hex.decode "" = SOME (vecFromHex "")
        andalso Hex.encodeString "\000\001\127\128\255" = "00017f80ff"
        andalso Hex.encodeStringUpper "\000\001\127\128\255" = "00017F80FF"
        andalso Hex.decodeString "00017F80ff" = SOME "\000\001\127\128\255");
      check ("Hex 0..255 round-trip string & Word8Vector",
        String.size loHex = 512 andalso String.size hiHex = 512
        andalso Hex.encode allBytesVec = loHex
        andalso Hex.encodeUpper allBytesVec = hiHex
        andalso Hex.decodeString loHex = SOME allBytesStr
        andalso Hex.decodeString hiHex = SOME allBytesStr
        andalso Hex.decode loHex = SOME allBytesVec
        andalso Hex.decode hiHex = SOME allBytesVec);
      check ("Hex rejects odd/invalid inputs",
        Hex.decodeString "a" = NONE
        andalso Hex.decodeString "abc" = NONE
        andalso Hex.decodeString "zz" = NONE
        andalso Hex.decodeString "00zz" = NONE
        andalso Hex.decodeString "00 11" = NONE
        andalso Hex.decodeString "0g" = NONE
        andalso Hex.decodeString "0G" = NONE
        andalso Hex.decodeString "/0" = NONE
        andalso Hex.decodeString ":0" = NONE
        andalso Hex.decode "\000\000" = NONE
        andalso Hex.decode "\255\255" = NONE);
      check ("Hex.digitVal & Hex.isDigit exhaustive 0..255",
        List.all (fn code =>
          let val c = Char.chr code
          in Hex.digitVal c = refHexVal c andalso Hex.isDigit c = Option.isSome (refHexVal c) end)
          (List.tabulate (256, fn i => i)))
    end

  fun testBinaryM2Codecs () =
    let
      fun w64 s = valOf (StringCvt.scanString (Word64.scan StringCvt.HEX) s)
      fun iinf s = valOf (IntInf.fromString s)
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
      fun raisesSubscript f = (ignore (f ()); false) handle Subscript => true | _ => false

      val arr = Word8Array.array (16, 0w0)
      val w64Val = w64 "0123456789ABCDEF"
      val () = Binary.setU8 (arr, 0, 255)
      val () = Binary.setI8 (arr, 1, ~42)
      val () = Binary.setU16BE (arr, 2, 4660)
      val () = Binary.setU24BE (arr, 4, 11259375) (* 0xABCDEF *)
      val () = Binary.setI24LE (arr, 7, ~123456)
      val () = Binary.setI64BE (arr, 0, iinf "~123456789012345678")
      val i64Back = Binary.getI64BEArr (arr, 0)
      val () = Binary.setU64BEW (arr, 8, w64Val)
      val u64WArrBack = Binary.getU64BEWArr (arr, 8)
      val u64WVecBack = Binary.getU64BEW (Word8Array.vector arr, 8)
      val () = Binary.setU64LEW (arr, 8, w64Val)
      val u64WLEArrBack = Binary.getU64LEWArr (arr, 8)
      val () = Binary.setU24 Binary.BigEndian (arr, 0, 1193046) (* 0x123456 *)
      val () = Binary.setI24 Binary.LittleEndian (arr, 3, ~500000)
      val () = Binary.setI16 Binary.BigEndian (arr, 6, ~32000)
      val () = Binary.setI32 Binary.LittleEndian (arr, 8, Int32.fromInt ~1000000)
      val arrVec = Word8Array.vector arr

      val farr = Word8Array.array (16, 0w0)
      val () = BinaryFloat.setF32BE (farr, 0, 1.5)
      val () = BinaryFloat.setF32LE (farr, 4, ~2.25)
      val () = BinaryFloat.setF64 Binary.BigEndian (farr, 8, 3.125)

      val buf = ByteBuf.new 4
      val wasEmpty = ByteBuf.isEmpty buf
      val () = ByteBuf.ensure (buf, 64)
      val () = ByteBuf.pushFourcc (buf, "RIFF")
      val () = ByteBuf.pushU24 Binary.BigEndian (buf, 11259375)
      val () = ByteBuf.pushU64BEW (buf, w64Val)
      val () = ByteBuf.pushU64LEW (buf, w64Val)
      val () = ByteBuf.pushF32BE (buf, 1.5)
      val () = ByteBuf.pushF64LE (buf, ~2.25)
      val () = ByteBuf.pushArraySlice (buf, Word8ArraySlice.slice (arr, 0, SOME 4))
      val slStr = ByteBuf.toString buf
      val slLen = Word8VectorSlice.length (ByteBuf.toSlice buf)
      val () = ByteBuf.truncate (buf, 4)
      val fourccAfterTrunc = ByteBuf.toString buf
    in
      check ("Binary I64/U64W/I24/U24/set* vector & array getters",
             i64Back = iinf "~123456789012345678"
             andalso u64WArrBack = w64Val andalso u64WVecBack = w64Val
             andalso u64WLEArrBack = w64Val
             andalso Binary.getU24 Binary.BigEndian (arrVec, 0) = 1193046
             andalso Binary.getI24 Binary.LittleEndian (arrVec, 3) = ~500000
             andalso Binary.getI16 Binary.BigEndian (arrVec, 6) = ~32000
             andalso Binary.getI32 Binary.LittleEndian (arrVec, 8) = Int32.fromInt ~1000000
             andalso Binary.getI24BEArr (arr, 0) = 1193046
             andalso raisesSubscript (fn () => Binary.getU64BEWArr (arr, 10)));
      check ("BinaryFloat setF*/getF*Arr",
             Real.== (BinaryFloat.getF32BEArr (farr, 0), 1.5)
             andalso Real.== (BinaryFloat.getF32LEArr (farr, 4), ~2.25)
             andalso Real.== (BinaryFloat.getF64Arr Binary.BigEndian (farr, 8), 3.125));
      check ("ByteBuf M2 additions",
             wasEmpty andalso not (ByteBuf.isEmpty buf)
             andalso String.size slStr = 39 andalso slLen = 39
             andalso fourccAfterTrunc = "RIFF"
             andalso raisesDomain (fn () => ByteBuf.pushFourcc (buf, "BAD")))
    end

  fun testByteReader () =
    let
      fun w64 s = valOf (StringCvt.scanString (Word64.scan StringCvt.HEX) s)
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
      fun raisesTrunc f = (ignore (f ()); false) handle ByteReader.Truncated _ => true | _ => false
      val buf = ByteBuf.new 64
      val () = ByteBuf.pushByte (buf, 0wxAB)
      val () = ByteBuf.pushU16BE (buf, 4660)
      val () = ByteBuf.pushU16LE (buf, 22136)
      val () = ByteBuf.pushU32BE (buf, 0wx12345678)
      val () = ByteBuf.pushU32LE (buf, 0wx9ABCDEF0)
      val () = ByteBuf.pushU64BEW (buf, w64 "0102030405060708")
      val () = ByteBuf.pushU64LEW (buf, w64 "1112131415161718")
      val () = ByteBuf.pushF32BE (buf, 1.25)
      val () = ByteBuf.pushF64LE (buf, ~6.5)
      val () = ByteBuf.pushString (buf, "XYZ")
      val v = ByteBuf.toVector buf

      val r0 = ByteReader.fromVector v
      val (u8, r1) = ByteReader.readU8 r0
      val (u16b, r2) = ByteReader.readU16BE r1
      val (u16l, r3) = ByteReader.readU16LE r2
      val (u32b, r4) = ByteReader.readU32BE r3
      val (u32l, r5) = ByteReader.readU32LE r4
      val (u64b, r6) = ByteReader.readU64BE r5
      val (u64l, r7) = ByteReader.readU64LE r6
      val (f32b, r8) = ByteReader.readF32BE r7
      val (f64l, r9) = ByteReader.readF64LE r8
      val (sl, r10) = ByteReader.readSlice (r9, 2)
      val (bs, r11) = ByteReader.readBytes (r10, 1)
    in
      check ("ByteReader sequential reads",
             u8 = 171 andalso u16b = 4660 andalso u16l = 22136
             andalso u32b = 0wx12345678 andalso u32l = 0wx9ABCDEF0
             andalso u64b = w64 "0102030405060708" andalso u64l = w64 "1112131415161718"
             andalso Real.== (f32b, 1.25) andalso Real.== (f64l, ~6.5)
             andalso Byte.bytesToString (Word8VectorSlice.vector sl) = "XY"
             andalso Byte.bytesToString bs = "Z"
             andalso ByteReader.offset r11 = Word8Vector.length v
             andalso ByteReader.remaining r11 = 0
             andalso ByteReader.isEmpty r11);
      check ("ByteReader skip & Truncated/Domain",
             ByteReader.remaining (ByteReader.skip (r0, 5)) = Word8Vector.length v - 5
             andalso raisesDomain (fn () => ByteReader.skip (r0, ~1))
             andalso raisesTrunc (fn () => ByteReader.readU8 r11)
             andalso raisesTrunc (fn () => ByteReader.readBytes (r10, 2)))
    end

  fun testBitReaderWriter () =
    let
      fun w64 s = valOf (StringCvt.scanString (Word64.scan StringCvt.HEX) s)
      fun iinf s = valOf (IntInf.fromString s)
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
      fun raisesBitEof f = (ignore (f ()); false) handle BitReader.BitEof => true | _ => false

      (* MSB-first roundtrip *)
      val wm = BitWriter.new (BitReader.MsbFirst, 8)
      val () = BitWriter.writeBit (wm, 1)
      val () = BitWriter.writeBits (wm, 4, 0wx5)
      val () = BitWriter.alignToByte wm
      val () = BitWriter.writeBits64 (wm, 36, w64 "ABCDE1234")
      val () = BitWriter.writeBits (wm, 4, 0wxD) (* -3 in 4-bit signed *)
      val lenM = BitWriter.bitLength wm
      val bm = BitWriter.finish wm
      val bm2 = BitWriter.finish wm (* idempotent finish *)
      val rm = BitReader.fromVector (BitReader.MsbFirst, bm)
      val b0 = BitReader.readBit rm
      val b4 = BitReader.readBits (rm, 4)
      val () = BitReader.alignToByte rm
      val () = BitReader.alignToByte rm (* idempotent on byte boundary *)
      val b36 = BitReader.readBits64 (rm, 36)
      val s4 = BitReader.readSigned (rm, 4)

      (* LSB-first roundtrip *)
      val wl = BitWriter.new (BitReader.LsbFirst, 4)
      val () = BitWriter.writeBits (wl, 5, 0w19)
      val () = BitWriter.writeBits (wl, 3, 0w5)
      val () = BitWriter.writeBits (wl, 8, 0wxFF)
      val bl = BitWriter.finish wl
      val rl = BitReader.fromVector (BitReader.LsbFirst, bl)
      val l5 = BitReader.readBits (rl, 5)
      val l3 = BitReader.readBits (rl, 3)
      val s8 = BitReader.readSigned (rl, 8)

      (* Unaligned 0/32/64-bit, dirty high bits, and signed widths 1, 29, 30, 64 *)
      fun testOrder ord =
        let
          val w = BitWriter.new (ord, 32)
          val () = BitWriter.writeBits (w, 0, 0wxFFFFFFFF)
          val () = BitWriter.writeBits64 (w, 0, w64 "FFFFFFFFFFFFFFFF")
          val () = BitWriter.writeBits (w, 3, 0wxFFFFFFFD)  (* low 3 bits = 5 *)
          val () = BitWriter.writeBits (w, 32, 0wxDEADBEEF)
          val () = BitWriter.writeBits64 (w, 64, w64 "0123456789ABCDEF")
          val () = BitWriter.writeBits (w, 1, 0wxFFFFFFFF)  (* 1-bit signed = ~1 *)
          val () = BitWriter.writeBits (w, 1, 0w0)          (* 1-bit signed = 0 *)
          val () = BitWriter.writeBits (w, 29, 0wx10000000) (* 29-bit signed min = ~268435456 *)
          val () = BitWriter.writeBits (w, 29, 0wx0FFFFFFF) (* 29-bit signed max = 268435455 *)
          val () = BitWriter.writeBits (w, 30, 0wx20000000) (* 30-bit signed min = ~536870912 *)
          val () = BitWriter.writeBits (w, 30, 0wx1FFFFFFF) (* 30-bit signed max = 536870911 *)
          val () = BitWriter.writeBits64 (w, 64, w64 "8000000000000000") (* ~2^63 *)
          val () = BitWriter.writeBits64 (w, 64, w64 "7FFFFFFFFFFFFFFF") (* 2^63 - 1 *)
          val () = BitWriter.writeBits64 (w, 64, w64 "FFFFFFFFFFFFFFFF") (* ~1 *)
          val v = BitWriter.finish w
          (* Test fromSlice with non-zero base *)
          val padded = Word8Vector.concat [Word8Vector.fromList [0wxAA, 0wxBB], v, Word8Vector.fromList [0wxCC]]
          val r = BitReader.fromSlice (ord, Word8VectorSlice.slice (padded, 2, SOME (Word8Vector.length v)))
          val z0 = BitReader.readBits (r, 0)
          val z64 = BitReader.readBits64 (r, 0)
          val v3 = BitReader.readBits (r, 3)
          val v32 = BitReader.readBits (r, 32)
          val v64 = BitReader.readBits64 (r, 64)
          val sg1a = BitReader.readSigned (r, 1)
          val sg1b = BitReader.readSigned (r, 1)
          val sg29min = BitReader.readSigned (r, 29)
          val sg29max = BitReader.readSigned (r, 29)
          val sg30min = BitReader.readSigned (r, 30)
          val sg30max = BitReader.readSigned (r, 30)
          val sg64min = BitReader.readSigned (r, 64)
          val sg64max = BitReader.readSigned (r, 64)
          val sg64m1 = BitReader.readSigned (r, 64)
        in
          z0 = 0w0 andalso z64 = 0w0
          andalso v3 = 0w5 andalso v32 = 0wxDEADBEEF
          andalso v64 = w64 "0123456789ABCDEF"
          andalso sg1a = IntInf.fromInt ~1 andalso sg1b = IntInf.fromInt 0
          andalso sg29min = iinf "~268435456" andalso sg29max = iinf "268435455"
          andalso sg30min = iinf "~536870912" andalso sg30max = iinf "536870911"
          andalso sg64min = iinf "~9223372036854775808"
          andalso sg64max = iinf "9223372036854775807"
          andalso sg64m1 = IntInf.fromInt ~1
        end

      (* BitEof atomicity: failed over-read must not consume remaining bits *)
      val rAtom = BitReader.fromVector (BitReader.MsbFirst, Word8Vector.fromList [0wxA5])
      val hi4 = BitReader.readBits (rAtom, 4)
      val eof32 = raisesBitEof (fn () => BitReader.readBits (rAtom, 5))
      val eof64 = raisesBitEof (fn () => BitReader.readBits64 (rAtom, 5))
      val eofSg = raisesBitEof (fn () => BitReader.readSigned (rAtom, 5))
      val remAfterEof = BitReader.remainingBits rAtom
      val lo4 = BitReader.readBits (rAtom, 4)
      val zeroAtEof = BitReader.readBits (rAtom, 0) = 0w0 andalso BitReader.readBits64 (rAtom, 0) = 0w0
    in
      check ("BitWriter/BitReader MsbFirst",
             lenM = 48 andalso bm = bm2 andalso b0 = 1 andalso b4 = 0wx5
             andalso b36 = w64 "ABCDE1234"
             andalso s4 = IntInf.fromInt ~3
             andalso BitReader.bitPosition rm = 48 andalso BitReader.remainingBits rm = 0);
      check ("BitWriter/BitReader LsbFirst",
             l5 = 0w19 andalso l3 = 0w5 andalso s8 = IntInf.fromInt ~1);
      check ("BitWriter/BitReader 0/32/64-bit unaligned, dirty bits & signed boundaries",
             testOrder BitReader.MsbFirst andalso testOrder BitReader.LsbFirst);
      check ("BitReader Domain, BitEof atomicity & BitWriter Domain",
             hi4 = 0wxA andalso eof32 andalso eof64 andalso eofSg
             andalso remAfterEof = 4 andalso lo4 = 0wx5 andalso zeroAtEof
             andalso raisesDomain (fn () => BitReader.readBits (rm, ~1))
             andalso raisesDomain (fn () => BitReader.readBits (rm, 33))
             andalso raisesDomain (fn () => BitReader.readBits64 (rm, ~1))
             andalso raisesDomain (fn () => BitReader.readBits64 (rm, 65))
             andalso raisesDomain (fn () => BitReader.readSigned (rm, 0))
             andalso raisesDomain (fn () => BitReader.readSigned (rm, 65))
             andalso raisesDomain (fn () => BitWriter.writeBits (wm, ~1, 0w0))
             andalso raisesDomain (fn () => BitWriter.writeBits (wm, 33, 0w0))
             andalso raisesDomain (fn () => BitWriter.writeBits64 (wm, ~1, 0w0))
             andalso raisesDomain (fn () => BitWriter.writeBits64 (wm, 65, 0w0))
             andalso raisesBitEof (fn () => BitReader.readBit rm))
    end

  fun testPemAndLeb128 () =
    let
      fun iinf s = valOf (IntInf.fromString s)
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
      fun raisesPem f = (ignore (f ()); false) handle Pem.PemError _ => true | _ => false
      val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000

      val blk1 : Pem.block = {
        label = "CERTIFICATE",
        headers = [("Proc-Type", "4,ENCRYPTED"), ("DEK-Info", "AES-128-CBC,00")],
        bytes = Word8Vector.tabulate (70, fn i => Word8.fromInt ((i * 7) mod 256))
      }
      val blk2 : Pem.block = {
        label = "PRIVATE KEY",
        headers = [],
        bytes = Byte.stringToBytes "secret-key-bytes"
      }
      val blkEmpty : Pem.block = {
        label = "EMPTY",
        headers = [("X-Empty", ""), ("X-Tab", "a\tb")],
        bytes = Word8Vector.fromList []
      }
      val pemOne = Pem.encode blk1
      val pemCrlf = Pem.encodeWith {lineWidth = 32, crlf = true} blk1
      val pemAll = Pem.encodeAll [blk1, blk2]
      val dec1 = Pem.decode pemOne
      val decCrlf = Pem.decode pemCrlf
      val decAll = Pem.decodeAll pemAll
      val decEmpty = Pem.decode (Pem.encode blkEmpty)
      (* RFC 7468 bare CR line endings *)
      val decCr = Pem.decode "-----BEGIN TEST-----\rX-Key: val\r\rTWFu\r-----END TEST-----\r"

      val hugePos = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w600), iinf "12345678901234567890")
      val hugeNeg = IntInf.~ hugePos
      val uVals = [IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt 127, IntInf.fromInt 128,
                   IntInf.fromInt 16383, IntInf.fromInt 16384,
                   IntInf.fromInt 624485, iinf "268435455", iinf "268435456",
                   iinf "123456789012345678901234567890", hugePos]
      val sVals = [IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt ~1, IntInf.fromInt 63,
                   IntInf.fromInt 64, IntInf.fromInt ~64, IntInf.fromInt ~65,
                   IntInf.fromInt 8191, IntInf.fromInt 8192, IntInf.fromInt ~8192, IntInf.fromInt ~8193,
                   iinf "134217727", iinf "~134217728", iinf "134217728", iinf "~134217729",
                   iinf "9223372036854775807", iinf "~9223372036854775808",
                   iinf "~987654321098765432109876543210", hugePos, hugeNeg]
      val uOk = List.all (fn n =>
        let val enc = Leb128.encodeUnsigned n
        in
          Leb128.unsignedLength n = Word8Vector.length enc
          andalso Leb128.decodeUnsigned (enc, 0) = SOME (n, Word8Vector.length enc)
          andalso Leb128.decodeUnsignedBounded {maxBytes = Word8Vector.length enc, allowNonMinimal = false} (enc, 0)
                  = SOME (n, Word8Vector.length enc)
        end) uVals
      val sOk = List.all (fn n =>
        let val enc = Leb128.encodeSigned n
        in
          Leb128.signedLength n = Word8Vector.length enc
          andalso Leb128.decodeSigned (enc, 0) = SOME (n, Word8Vector.length enc)
          andalso Leb128.decodeSignedBounded {maxBytes = Word8Vector.length enc, allowNonMinimal = false} (enc, 0)
                  = SOME (n, Word8Vector.length enc)
        end) sVals
      val buf = ByteBuf.new 32
      val () = Leb128.pushUnsigned (buf, iinf "624485")
      val () = Leb128.pushSigned (buf, iinf "~123456")
      val pv = ByteBuf.toVector buf

      (* Bounded ByteBuf atomicity on pushUnsigned / pushSigned *)
      val capBuf = ByteBuf.newBounded {initial = 2, maxBytes = 2}
      val () = ByteBuf.pushByte (capBuf, 0wxAA)
      val pushUAtom = raisesExn (isCapExceeded, fn () => Leb128.pushUnsigned (capBuf, IntInf.fromInt 16384))
      val pushSAtom = raisesExn (isCapExceeded, fn () => Leb128.pushSigned (capBuf, IntInf.fromInt ~123456))

      (* Overlong & anti-DoS LEB128 cases *)
      val olU0 = Word8Vector.fromList [0wx80, 0wx00]
      val olS0 = Word8Vector.fromList [0wx80, 0wx00]
      val olS63 = Word8Vector.fromList [0wxBF, 0wx00]
      val minS64 = Word8Vector.fromList [0wxC0, 0wx00]
      val olS64 = Word8Vector.fromList [0wxC0, 0wx80, 0wx00]
      val olSM1 = Word8Vector.fromList [0wxFF, 0wx7F]
      val olSM64 = Word8Vector.fromList [0wxC0, 0wx7F]
      val minSM65 = Word8Vector.fromList [0wxBF, 0wx7F]
      val olSM65 = Word8Vector.fromList [0wxBF, 0wxFF, 0wx7F]
      val longZeroU = Word8Vector.tabulate (2000, fn i => if i = 1999 then 0wx00 else 0wx80)
      val longNegOneS = Word8Vector.tabulate (2000, fn i => if i = 1999 then 0wx7F else 0wxFF)
      val longTrunc = Word8Vector.tabulate (2000, fn _ => 0wx80)
    in
      check ("Pem roundtrip, headers, CRLF, bare CR, empty block, decodeAll",
             #label dec1 = "CERTIFICATE" andalso #headers dec1 = #headers blk1
             andalso #bytes dec1 = #bytes blk1
             andalso #bytes decCrlf = #bytes blk1
             andalso #label decEmpty = "EMPTY" andalso #headers decEmpty = #headers blkEmpty
             andalso Word8Vector.length (#bytes decEmpty) = 0
             andalso #label decCr = "TEST" andalso #headers decCr = [("X-Key", "val")]
             andalso Byte.bytesToString (#bytes decCr) = "Man"
             andalso List.length decAll = 2
             andalso #label (List.nth (decAll, 1)) = "PRIVATE KEY"
             andalso #bytes (List.nth (decAll, 1)) = #bytes blk2
             andalso null (Pem.decodeAll "just plain text"));
      check ("PemError on malformed input, header smuggling & header injection",
             raisesPem (fn () => Pem.decode "no markers here")
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\nAAAA\n-----END BAR-----\n")
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\n!!!\n-----END FOO-----\n")
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\nAAAA\n")
             (* Header smuggling after blank line must fail Base64 decode *)
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\nX-Ok: 1\n\nEvil: injected\nTWFu\n-----END FOO-----\n")
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\n\nEvil: injected\nTWFu\n-----END FOO-----\n")
             andalso raisesPem (fn () => Pem.decode "-----BEGIN FOO-----\nnot valid: 1\nTWFu\n-----END FOO-----\n")
             (* Header injection on encode must raise PemError *)
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("", "val")], bytes = Word8Vector.fromList []})
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("Bad:Name", "val")], bytes = Word8Vector.fromList []})
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("Bad Name", "val")], bytes = Word8Vector.fromList []})
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("X-Key", "ok\n-----END FOO-----")], bytes = Word8Vector.fromList []})
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("X-Key", "ok\r\nEvil: 1")], bytes = Word8Vector.fromList []})
             andalso raisesPem (fn () => Pem.encode {label = "FOO", headers = [("X-Key", "ok\000bad")], bytes = Word8Vector.fromList []}));
      check ("Leb128 unsigned & signed + lengths + ByteBuf atomic push",
             uOk andalso sOk
             andalso Leb128.encodeUnsigned (IntInf.fromInt 624485) = Word8Vector.fromList [0wxE5, 0wx8E, 0wx26]
             andalso Leb128.encodeSigned (IntInf.fromInt ~123456) = Word8Vector.fromList [0wxC0, 0wxBB, 0wx78]
             andalso (case Leb128.decodeUnsigned (pv, 0) of
                        SOME (v1, off1) => v1 = iinf "624485"
                                           andalso Leb128.decodeSigned (pv, off1) = SOME (iinf "~123456", Word8Vector.length pv)
                      | NONE => false)
             andalso pushUAtom andalso pushSAtom
             andalso ByteBuf.length capBuf = 1 andalso ByteBuf.toVector capBuf = Word8Vector.fromList [0wxAA]
             andalso raisesDomain (fn () => Leb128.unsignedLength (IntInf.fromInt ~1))
             andalso raisesDomain (fn () => Leb128.encodeUnsigned (IntInf.fromInt ~1))
             andalso Leb128.decodeUnsigned (Word8Vector.fromList [0wx80], 0) = NONE);
      check ("Leb128 bounded, canonical/non-minimal & long anti-DoS",
             Leb128.decodeUnsignedBounded {maxBytes = 5, allowNonMinimal = false} (olU0, 0) = NONE
             andalso Leb128.decodeUnsignedBounded {maxBytes = 5, allowNonMinimal = true} (olU0, 0) = SOME (IntInf.fromInt 0, 2)
             andalso Leb128.decodeUnsignedBounded {maxBytes = 1, allowNonMinimal = true} (olU0, 0) = NONE
             andalso Leb128.decodeUnsignedBounded {maxBytes = 0, allowNonMinimal = true} (olU0, 0) = NONE
             andalso Leb128.decodeUnsignedBounded {maxBytes = maxI, allowNonMinimal = true} (pv, 3) = SOME (iinf "1973696", Word8Vector.length pv)
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olS0, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olS63, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (minS64, 0) = SOME (IntInf.fromInt 64, 2)
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olS64, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = true} (olS64, 0) = SOME (IntInf.fromInt 64, 3)
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olSM1, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olSM64, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (minSM65, 0) = SOME (IntInf.fromInt ~65, 2)
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (olSM65, 0) = NONE
             andalso Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = true} (olSM65, 0) = SOME (IntInf.fromInt ~65, 3)
             andalso Leb128.decodeSignedBounded {maxBytes = maxI, allowNonMinimal = false} (pv, 3) = SOME (iinf "~123456", Word8Vector.length pv)
             andalso Leb128.decodeUnsigned (longZeroU, 0) = SOME (IntInf.fromInt 0, 2000)
             andalso Leb128.decodeSigned (longNegOneS, 0) = SOME (IntInf.fromInt ~1, 2000)
             andalso Leb128.decodeUnsigned (longTrunc, 0) = NONE
             andalso Leb128.decodeSigned (longTrunc, 0) = NONE)
    end

  val tests =
    Test.describe "binary"
      [Test.it "binary-ints" testBinaryInts,
       Test.it "binary-conversions-and-bits" testBinaryConversionsAndBits,
       Test.it "binary-float-32" testBinaryFloat32,
       Test.it "binary-float-64" testBinaryFloat64,
       Test.it "byte-buf" testByteBuf,
       Test.it "base64" testBase64,
       Test.it "hex" testHex,
       Test.it "binary-m2-codecs" testBinaryM2Codecs,
       Test.it "byte-reader" testByteReader,
       Test.it "bit-reader-writer" testBitReaderWriter,
       Test.it "pem-and-leb128" testPemAndLeb128]
end

structure BinaryMain = Main (struct val name = "binary" val tests = BinaryTest.tests end)
val () = BinaryMain.main ()
