(* libraries: test/unit binary io protobuf *)
(* Black-box unit and adversarial tests for `lib/protobuf` (`ProtoWire`). *)
structure ProtoWireTest =
struct
  structure P = ProtoWire

  val check = Expect.that
  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val two : IntInf.int = IntInf.fromInt 2

  fun pow2 (n : word) : IntInf.int = IntInf.<< (one, n)

  val maxFieldNum : IntInf.int = IntInf.- (pow2 0w29, one) (* 536870911 = 2^29 - 1 *)
  val minI64 : IntInf.int = IntInf.~ (pow2 0w63)
  val maxI64 : IntInf.int = IntInf.- (pow2 0w63, one)
  val maxU64 : IntInf.int = IntInf.- (pow2 0w64, one)

  fun w32FromInf (x : IntInf.int) : Word32.word = Word32.fromLargeInt x
  fun w64FromInf (x : IntInf.int) : Word64.word = Word64.fromLargeInt x

  fun hasCode (expected : P.error_code) (ex : exn) : bool =
    case ex of
      P.Error {code, ...} => code = expected
    | _ => false

  fun raisesCode (label : string, code : P.error_code, f : unit -> 'a) : unit =
    Expect.raises (label, hasCode code, fn () => ignore (f ()))

  fun mustTag (lim : P.limits, c : P.cursor) : IntInf.int * P.wire_type * P.cursor =
    case P.readTag lim c of
      SOME t => t
    | NONE => Expect.fail "expected tag, got EOF"

  fun mustStreamTag (sc : P.stream_cursor) : IntInf.int * P.wire_type =
    case P.streamReadTag sc of
      SOME t => t
    | NONE => Expect.fail "expected stream tag, got EOF"

  fun withAllowGroups (lim : P.limits) (allow : bool) : P.limits =
    {maxBytes = #maxBytes lim,
     maxDepth = #maxDepth lim,
     maxFieldBytes = #maxFieldBytes lim,
     maxRepeated = #maxRepeated lim,
     allowGroups = allow}

  fun mkLimits {maxBytes, maxDepth, maxFieldBytes, maxRepeated, allowGroups} : P.limits =
    {maxBytes = maxBytes,
     maxDepth = maxDepth,
     maxFieldBytes = maxFieldBytes,
     maxRepeated = maxRepeated,
     allowGroups = allowGroups}

  fun testLimitsAndErrors () =
    let
      val lim = P.defaultLimits
      val strict = P.strictLimits
      val () = P.validateLimits lim
      val () = P.validateLimits strict
      val codes = [
        (P.InvalidVarint, "InvalidVarint"),
        (P.InvalidTag, "InvalidTag"),
        (P.InvalidWireType, "InvalidWireType"),
        (P.TruncatedInput, "TruncatedInput"),
        (P.TrailingBytes, "TrailingBytes"),
        (P.IntRangeOverflow, "IntRangeOverflow"),
        (P.UnsupportedGroup, "UnsupportedGroup"),
        (P.LimitExceeded, "LimitExceeded")
      ]
    in
      check ("defaultLimits and strictLimits are valid and disallow groups",
             not (#allowGroups lim) andalso not (#allowGroups strict));
      List.app (fn (c, name) =>
        (Expect.eq (fn s => s) ("codeToString " ^ name, name, fn () => P.codeToString c);
         Expect.eq (fn s => s) ("format " ^ name, "[" ^ name ^ "] msg",
           fn () => P.format {code = c, message = "msg"});
         raisesCode ("fail " ^ name, c, fn () => P.fail (c, "boom")))) codes;
      raisesCode ("maxBytes = 0 rejected", P.LimitExceeded,
        fn () => P.validateLimits (mkLimits {maxBytes = zero, maxDepth = 1, maxFieldBytes = one, maxRepeated = 1, allowGroups = false}));
      raisesCode ("maxDepth = 0 rejected", P.LimitExceeded,
        fn () => P.validateLimits (mkLimits {maxBytes = one, maxDepth = 0, maxFieldBytes = one, maxRepeated = 1, allowGroups = false}));
      raisesCode ("maxFieldBytes <= 0 rejected", P.LimitExceeded,
        fn () => P.validateLimits (mkLimits {maxBytes = one, maxDepth = 1, maxFieldBytes = IntInf.fromInt ~1, maxRepeated = 1, allowGroups = false}));
      raisesCode ("maxRepeated <= 0 rejected", P.LimitExceeded,
        fn () => P.validateLimits (mkLimits {maxBytes = one, maxDepth = 1, maxFieldBytes = one, maxRepeated = 0, allowGroups = false}))
    end

  fun testZigZag () =
    let
      val i32Max = IntInf.- (pow2 0w31, one)
      val i32Min = IntInf.~ (pow2 0w31)
      val u32Max = IntInf.- (pow2 0w32, one)
      val pairs = [
        (zero, zero),
        (IntInf.fromInt ~1, one),
        (one, two),
        (IntInf.fromInt ~2, IntInf.fromInt 3),
        (i32Max, IntInf.- (u32Max, one)),
        (i32Min, u32Max),
        (maxI64, IntInf.- (maxU64, one)),
        (minI64, maxU64)
      ]
    in
      List.app (fn (s, u) =>
        (Expect.eq IntInf.toString ("zigzagEncode", u, fn () => P.zigzagEncode s);
         Expect.eq IntInf.toString ("zigzagDecode", s, fn () => P.zigzagDecode u))) pairs
    end

  fun testAllWireTypesAndRoundtrip () =
    let
      val buf = ByteBuf.new 128
      val rawBytes = Word8Vector.fromList [0wx00, 0wx01, 0wx7F, 0wx80, 0wxFF]
      val u32 = w32FromInf (IntInf.+ (IntInf.<< (IntInf.fromInt 0x08123456, 0w4), IntInf.fromInt 7))
      val u32Max = w32FromInf (IntInf.- (pow2 0w32, one))
      val u64 = w64FromInf
        (IntInf.+ (IntInf.<< (IntInf.fromInt 0x01234567, 0w32),
                   IntInf.+ (IntInf.<< (IntInf.fromInt 0x089ABCDE, 0w4), IntInf.fromInt 15)))
      val u64Max = w64FromInf maxU64
      val () = P.pushFieldVarint (buf, IntInf.fromInt 1, IntInf.fromInt 150)
      val () = P.pushFieldSint64 (buf, IntInf.fromInt 2, IntInf.fromInt ~123456789)
      val () = P.pushFieldBool (buf, IntInf.fromInt 3, true)
      val () = P.pushFieldBool (buf, IntInf.fromInt 4, false)
      val () = P.pushFieldFixed32 (buf, IntInf.fromInt 5, u32)
      val () = P.pushFieldFixed32 (buf, IntInf.fromInt 6, u32Max)
      val () = P.pushFieldFixed64 (buf, IntInf.fromInt 7, u64)
      val () = P.pushFieldFixed64 (buf, IntInf.fromInt 8, u64Max)
      val () = P.pushFieldFloat32 (buf, IntInf.fromInt 9, ~1.5)
      val () = P.pushFieldFloat64 (buf, IntInf.fromInt 10, 3.141592653589793)
      val () = P.pushFieldBytes (buf, IntInf.fromInt 11, rawBytes)
      val () = P.pushFieldString (buf, IntInf.fromInt 12, "hello\000protobuf")

      val v = ByteBuf.toVector buf
      val lim = P.defaultLimits
      val c0 = P.fromVector lim v
      val _ = check ("initial remaining matches vector length", P.remaining c0 = Word8Vector.length v andalso not (P.isEmpty c0))

      fun expectTag (c, fnExpected, wtExpected) =
        case P.readTag lim c of
          SOME (fnGot, wtGot, c') =>
            (check ("tag fieldNum", fnGot = IntInf.fromInt fnExpected);
             check ("tag wireType", wtGot = wtExpected);
             c')
        | NONE => Expect.fail "unexpected EOF in expectTag"

      val c1 = expectTag (c0, 1, P.Varint)
      val (v1, c1) = P.readVarint c1
      val () = Expect.eq IntInf.toString ("field 1 varint", IntInf.fromInt 150, fn () => v1)

      val c2 = expectTag (c1, 2, P.Varint)
      val (v2, c2) = P.readSint64 c2
      val () = Expect.eq IntInf.toString ("field 2 sint64", IntInf.fromInt ~123456789, fn () => v2)

      val c3 = expectTag (c2, 3, P.Varint)
      val (v3, c3) = P.readBool c3
      val () = check ("field 3 bool true", v3 = true)

      val c4 = expectTag (c3, 4, P.Varint)
      val (v4, c4) = P.readBool c4
      val () = check ("field 4 bool false", v4 = false)

      val c5 = expectTag (c4, 5, P.Fixed32)
      val (v5, c5) = P.readFixed32 c5
      val () = check ("field 5 fixed32", v5 = u32)

      val c6 = expectTag (c5, 6, P.Fixed32)
      val (v6, c6) = P.readFixed32 c6
      val () = check ("field 6 fixed32 max", v6 = u32Max)

      val c7 = expectTag (c6, 7, P.Fixed64)
      val (v7, c7) = P.readFixed64 c7
      val () = check ("field 7 fixed64", v7 = u64)

      val c8 = expectTag (c7, 8, P.Fixed64)
      val (v8, c8) = P.readFixed64 c8
      val () = check ("field 8 fixed64 max", v8 = u64Max)

      val c9 = expectTag (c8, 9, P.Fixed32)
      val (v9, c9) = P.readFloat32 c9
      val () = Expect.equal (Real.==, Real.toString) ("field 9 float32", ~1.5, fn () => v9)

      val c10 = expectTag (c9, 10, P.Fixed64)
      val (v10, c10) = P.readFloat64 c10
      val () = Expect.equal (Real.==, Real.toString) ("field 10 float64", 3.141592653589793, fn () => v10)

      val c11 = expectTag (c10, 11, P.Bytes)
      val (v11Sl, c11) = P.readBytesSlice lim c11
      val () = check ("field 11 bytes", Word8VectorSlice.vector v11Sl = rawBytes)

      val c12 = expectTag (c11, 12, P.Bytes)
      val (v12, c12) = P.readString lim c12
      val () = Expect.eq (fn s => s) ("field 12 string", "hello\000protobuf", fn () => v12)

      (* Also verify fromSlice with non-zero offset *)
      val padded = Word8Vector.concat [Word8Vector.fromList [0wxAA, 0wxBB], v, Word8Vector.fromList [0wxCC]]
      val sl = Word8VectorSlice.slice (padded, 2, SOME (Word8Vector.length v))
      val sc = P.fromSlice lim sl
    in
      check ("cursor reaches EOF", P.isEmpty c12 andalso P.remaining c12 = 0 andalso not (Option.isSome (P.readTag lim c12)));
      case P.readTag lim sc of
        SOME (fn1, wt1, sc') =>
          let val (x1, _) = P.readVarint sc'
          in check ("fromSlice non-zero base offset", fn1 = one andalso wt1 = P.Varint andalso x1 = IntInf.fromInt 150) end
      | NONE => Expect.fail "fromSlice readTag failed"
    end

  fun testSignedRangesAndVarintErrors () =
    let
      val lim = P.defaultLimits
      fun encodeOneVarint u =
        let val b = ByteBuf.new 16
        in P.pushVarint (b, u); ByteBuf.toVector b end
      fun encodeTwoComp64 s =
        encodeOneVarint (if IntInf.>= (s, zero) then s else IntInf.+ (s, pow2 0w64))

      (* Signed64 boundaries *)
      val (sMin, _) = P.readSigned64 (P.fromVector lim (encodeTwoComp64 minI64))
      val (sMax, _) = P.readSigned64 (P.fromVector lim (encodeTwoComp64 maxI64))
      val (sNeg1, _) = P.readSigned64 (P.fromVector lim (encodeTwoComp64 (IntInf.fromInt ~1)))

      (* Signed32 boundaries: [-2^31, 2^31 - 1] *)
      val i32MinInf = IntInf.~ (pow2 0w31)
      val i32MaxInf = IntInf.- (pow2 0w31, one)
      val (r32Min, _) = P.readSigned32 (P.fromVector lim (encodeTwoComp64 i32MinInf))
      val (r32Max, _) = P.readSigned32 (P.fromVector lim (encodeTwoComp64 i32MaxInf))

      (* Malformed / truncated varints *)
      val trunc = Word8Vector.fromList [0wx80, 0wx80]
      val over10 = Word8Vector.fromList (List.tabulate (10, fn _ => 0wx80) @ [0wx00])
      val over10AtEof = Word8Vector.fromList (List.tabulate (10, fn _ => 0wx80))
      val overflow64 = Word8Vector.fromList (List.tabulate (9, fn _ => 0wxFF) @ [0wx02])
      val maxU64Vec = Word8Vector.fromList (List.tabulate (9, fn _ => 0wxFF) @ [0wx01])
      val (u64MaxDec, _) = P.readVarint (P.fromVector lim maxU64Vec)
    in
      Expect.eq IntInf.toString ("readSigned64 min", minI64, fn () => sMin);
      Expect.eq IntInf.toString ("readSigned64 max", maxI64, fn () => sMax);
      Expect.eq IntInf.toString ("readSigned64 -1", IntInf.fromInt ~1, fn () => sNeg1);
      check ("readSigned32 min", r32Min = Int32.fromLarge i32MinInf);
      check ("readSigned32 max", r32Max = Int32.fromLarge i32MaxInf);
      Expect.eq IntInf.toString ("readVarint maxU64", maxU64, fn () => u64MaxDec);

      raisesCode ("readSigned32 > 2^31-1", P.IntRangeOverflow,
        fn () => P.readSigned32 (P.fromVector lim (encodeTwoComp64 (IntInf.+ (i32MaxInf, one)))));
      raisesCode ("readSigned32 < -2^31", P.IntRangeOverflow,
        fn () => P.readSigned32 (P.fromVector lim (encodeTwoComp64 (IntInf.- (i32MinInf, one)))));

      raisesCode ("truncated varint", P.TruncatedInput,
        fn () => P.readVarint (P.fromVector lim trunc));
      raisesCode ("varint > 10 bytes", P.InvalidVarint,
        fn () => P.readVarint (P.fromVector lim over10));
      raisesCode ("10-byte varint with cont bit at EOF", P.InvalidVarint,
        fn () => P.readVarint (P.fromVector lim over10AtEof));
      raisesCode ("10th byte > 1 overflow", P.InvalidVarint,
        fn () => P.readVarint (P.fromVector lim overflow64));

      (* Truncated fixed widths *)
      raisesCode ("truncated fixed32", P.TruncatedInput,
        fn () => P.readFixed32 (P.fromVector lim (Word8Vector.fromList [0w1, 0w2, 0w3])));
      raisesCode ("truncated fixed64", P.TruncatedInput,
        fn () => P.readFixed64 (P.fromVector lim (Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7])));
      raisesCode ("truncated float32", P.TruncatedInput,
        fn () => P.readFloat32 (P.fromVector lim (Word8Vector.fromList [0w1, 0w2])));
      raisesCode ("truncated float64", P.TruncatedInput,
        fn () => P.readFloat64 (P.fromVector lim (Word8Vector.fromList [0w1, 0w2, 0w3, 0w4])));

      (* Encoder range checks *)
      raisesCode ("pushVarint negative", P.IntRangeOverflow,
        fn () => P.pushVarint (ByteBuf.new 8, IntInf.fromInt ~1));
      raisesCode ("pushVarint >= 2^64", P.IntRangeOverflow,
        fn () => P.pushVarint (ByteBuf.new 8, pow2 0w64));
      raisesCode ("pushFieldSint64 >= 2^63", P.IntRangeOverflow,
        fn () => P.pushFieldSint64 (ByteBuf.new 8, one, pow2 0w63));
      raisesCode ("pushFieldSint64 < -2^63", P.IntRangeOverflow,
        fn () => P.pushFieldSint64 (ByteBuf.new 8, one, IntInf.- (minI64, one)))
    end

  fun testPackedRepeated () =
    let
      val lim = P.defaultLimits
      (* Packed varints *)
      val pBuf = ByteBuf.new 32
      val vals = [zero, one, IntInf.fromInt 300, maxU64]
      val () = List.app (fn x => P.pushVarint (pBuf, x)) vals
      val msgBuf = ByteBuf.new 64
      val () = P.pushFieldBytes (msgBuf, IntInf.fromInt 1, ByteBuf.toVector pBuf)

      (* Packed float32 *)
      val f32Buf = ByteBuf.new 16
      val () = ByteBuf.pushF32LE (f32Buf, 1.5)
      val () = ByteBuf.pushF32LE (f32Buf, ~2.25)
      val () = P.pushFieldBytes (msgBuf, IntInf.fromInt 2, ByteBuf.toVector f32Buf)

      (* Packed float64 *)
      val f64Buf = ByteBuf.new 32
      val () = ByteBuf.pushF64LE (f64Buf, 0.125)
      val () = ByteBuf.pushF64LE (f64Buf, ~1024.5)
      val () = P.pushFieldBytes (msgBuf, IntInf.fromInt 3, ByteBuf.toVector f64Buf)

      val c0 = P.fromVector lim (ByteBuf.toVector msgBuf)
      val c1 = case P.readTag lim c0 of SOME (_, P.Bytes, x) => x | _ => Expect.fail "tag 1"
      val (gotVarints, c1') = P.readPackedVarints lim c1
      val c2 = case P.readTag lim c1' of SOME (_, P.Bytes, x) => x | _ => Expect.fail "tag 2"
      val (gotF32, c2') = P.readPackedFloat32 lim c2
      val c3 = case P.readTag lim c2' of SOME (_, P.Bytes, x) => x | _ => Expect.fail "tag 3"
      val (gotF64, c3') = P.readPackedFloat64 lim c3

      (* Misaligned packed floats *)
      val badF32 = ByteBuf.new 16
      val () = P.pushFieldBytes (badF32, one, Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5])
      val badF64 = ByteBuf.new 16
      val () = P.pushFieldBytes (badF64, one, Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8, 0w9])
    in
      check ("packed varints decoded", gotVarints = Vector.fromList vals);
      check ("packed float32 decoded",
             Vector.length gotF32 = 2
             andalso Real.== (Vector.sub (gotF32, 0), 1.5)
             andalso Real.== (Vector.sub (gotF32, 1), ~2.25));
      check ("packed float64 decoded",
             Vector.length gotF64 = 2
             andalso Real.== (Vector.sub (gotF64, 0), 0.125)
             andalso Real.== (Vector.sub (gotF64, 1), ~1024.5));
      check ("packed end empty", P.isEmpty c3');
      raisesCode ("misaligned packed float32", P.TruncatedInput,
        fn () =>
          let val (_, _, c) = mustTag (lim, P.fromVector lim (ByteBuf.toVector badF32))
          in P.readPackedFloat32 lim c end);
      raisesCode ("misaligned packed float64", P.TruncatedInput,
        fn () =>
          let val (_, _, c) = mustTag (lim, P.fromVector lim (ByteBuf.toVector badF64))
          in P.readPackedFloat64 lim c end)
    end

  fun testGroupsWire67And31BitFieldNums () =
    let
      val limNoGrp = P.defaultLimits
      val limGrp = withAllowGroups limNoGrp true

      (* High field numbers >= 2^27 up to 2^29 - 1 *)
      val highNums = [
        pow2 0w27,                 (* 134217728 *)
        pow2 0w28,                 (* 268435456 *)
        maxFieldNum                (* 536870911 = 2^29 - 1 *)
      ]
      val buf = ByteBuf.new 64
      val () = List.app (fn fnNum => P.pushFieldVarint (buf, fnNum, fnNum)) highNums
      val v = ByteBuf.toVector buf
      val c0 = P.fromVector limNoGrp v

      fun checkAll (c, []) = check ("high fieldNums consumed", P.isEmpty c)
        | checkAll (c, expected :: rest) =
            case P.readTag limNoGrp c of
              SOME (fnGot, P.Varint, c1) =>
                let val (valGot, c2) = P.readVarint c1
                in
                  Expect.eq IntInf.toString ("high fieldNum tag", expected, fn () => fnGot);
                  Expect.eq IntInf.toString ("high fieldNum val", expected, fn () => valGot);
                  checkAll (c2, rest)
                end
            | _ => Expect.fail "expected high fieldNum tag"

      (* Invalid field numbers in pushTag *)
      val () = raisesCode ("pushTag fieldNum = 0", P.InvalidTag,
                 fn () => P.pushTag (ByteBuf.new 8, zero, P.Varint))
      val () = raisesCode ("pushTag fieldNum < 0", P.InvalidTag,
                 fn () => P.pushTag (ByteBuf.new 8, IntInf.fromInt ~1, P.Varint))
      val () = raisesCode ("pushTag fieldNum = 2^29", P.InvalidTag,
                 fn () => P.pushTag (ByteBuf.new 8, pow2 0w29, P.Varint))

      (* Wire types 6 and 7 rejected upfront in readTag *)
      val wt6Buf = ByteBuf.new 8
      val () = Leb128.pushUnsigned (wt6Buf, IntInf.fromInt (1 * 8 + 6))
      val wt7Buf = ByteBuf.new 8
      val () = Leb128.pushUnsigned (wt7Buf, IntInf.fromInt (1 * 8 + 7))
      val tag0Buf = ByteBuf.new 8
      val () = Leb128.pushUnsigned (tag0Buf, zero)
      val tag7Buf = ByteBuf.new 8
      val () = Leb128.pushUnsigned (tag7Buf, IntInf.fromInt 7)
      val tagBigBuf = ByteBuf.new 8
      val () = Leb128.pushUnsigned (tagBigBuf, pow2 0w32)

      (* Groups: nested group + trailing field *)
      val grpBuf = ByteBuf.new 64
      val () = P.pushTag (grpBuf, IntInf.fromInt 1, P.StartGroup)
      val () = P.pushFieldVarint (grpBuf, IntInf.fromInt 2, IntInf.fromInt 42)
      val () = P.pushTag (grpBuf, IntInf.fromInt 3, P.StartGroup)
      val () = P.pushFieldString (grpBuf, IntInf.fromInt 4, "inner")
      val () = P.pushTag (grpBuf, IntInf.fromInt 3, P.EndGroup)
      val () = P.pushTag (grpBuf, IntInf.fromInt 1, P.EndGroup)
      val () = P.pushFieldVarint (grpBuf, IntInf.fromInt 9, IntInf.fromInt 777)
      val grpVec = ByteBuf.toVector grpBuf

      (* Unterminated group *)
      val untermBuf = ByteBuf.new 16
      val () = P.pushTag (untermBuf, one, P.StartGroup)
      val () = P.pushFieldVarint (untermBuf, two, IntInf.fromInt 5)
    in
      checkAll (c0, highNums);

      raisesCode ("readTag rejects wire type 6", P.InvalidWireType,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp (ByteBuf.toVector wt6Buf)));
      raisesCode ("readTag rejects wire type 7", P.InvalidWireType,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp (ByteBuf.toVector wt7Buf)));
      raisesCode ("readTag rejects tag 0", P.InvalidTag,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp (ByteBuf.toVector tag0Buf)));
      raisesCode ("readTag rejects fieldNum 0 (tag 7)", P.InvalidTag,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp (ByteBuf.toVector tag7Buf)));
      raisesCode ("readTag rejects tag >= 2^32", P.InvalidTag,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp (ByteBuf.toVector tagBigBuf)));

      (* allowGroups = false rejects StartGroup/EndGroup upfront *)
      raisesCode ("readTag disallows group when allowGroups=false", P.UnsupportedGroup,
        fn () => P.readTag limNoGrp (P.fromVector limNoGrp grpVec));
      raisesCode ("skipField disallows StartGroup when allowGroups=false", P.UnsupportedGroup,
        fn () => P.skipField (limNoGrp, 1, P.StartGroup, P.fromVector limNoGrp grpVec));

      (* allowGroups = true skips nested group cleanly and lands on field 9 *)
      let
        val (fn1, wt1, c1) = mustTag (limGrp, P.fromVector limGrp grpVec)
        val cAfter = P.skipField (limGrp, 1, wt1, c1)
        val (fn9, wt9, c2) = mustTag (limGrp, cAfter)
        val (v9, cEnd) = P.readVarint c2
      in
        check ("group skipped cleanly to field 9",
               fn1 = one andalso wt1 = P.StartGroup
               andalso fn9 = IntInf.fromInt 9 andalso wt9 = P.Varint
               andalso v9 = IntInf.fromInt 777 andalso P.isEmpty cEnd)
      end;

      raisesCode ("unterminated group raises TruncatedInput", P.TruncatedInput,
        fn () =>
          let val (_, wt, c1) = mustTag (limGrp, P.fromVector limGrp (ByteBuf.toVector untermBuf))
          in P.skipField (limGrp, 1, wt, c1) end)
    end

  fun testStreamingByteSource () =
    let
      (* Build a multi-field message with a > 8 KiB skipped payload and high fieldNum *)
      val bigPayload = Word8Vector.tabulate (10000, fn i => Word8.fromInt (i mod 251))
      val buf = ByteBuf.new 10240
      val () = P.pushFieldVarint (buf, one, IntInf.fromInt 11)
      val () = P.pushFieldBytes (buf, two, bigPayload)
      val () = P.pushFieldFixed64 (buf, IntInf.fromInt 3, w64FromInf (IntInf.fromInt 999))
      val () = P.pushFieldFixed32 (buf, IntInf.fromInt 4, w32FromInf (IntInf.fromInt 42))
      val () = P.pushTag (buf, IntInf.fromInt 5, P.StartGroup)
      val () = P.pushFieldVarint (buf, IntInf.fromInt 6, IntInf.fromInt 123)
      val () = P.pushTag (buf, IntInf.fromInt 5, P.EndGroup)
      val () = P.pushFieldBytes (buf, maxFieldNum, Word8Vector.fromList [0wxCA, 0wxFE, 0wxBA, 0wxBE])
      val vec = ByteBuf.toVector buf
      val totalLen = Word8Vector.length vec

      (* Custom ByteSource returning small chunks and tracking total bytes read via readAt *)
      val bytesFetched = ref 0
      val src = ByteSource.fromReader {
        size = IntInf.fromInt totalLen,
        readAt = fn (off, len) =>
          let
            val offI = IntInf.toInt off
            val take = Int.min (len, Int.min (13, totalLen - offI))
          in
            bytesFetched := !bytesFetched + take;
            Word8VectorSlice.vector (Word8VectorSlice.slice (vec, offI, SOME take))
          end,
        close = fn () => ()
      }
      val limGrp = withAllowGroups P.defaultLimits true
      val sc = P.openStream (limGrp, src)
      val () = check ("stream not at end initially", not (P.streamAtEnd sc))

      val (f1, wt1) = mustStreamTag sc
      val v1 = P.streamReadVarint sc
      val () = Expect.eq IntInf.toString ("stream field 1", IntInf.fromInt 11, fn () => v1)

      (* Skip the 10,000-byte field 2 without reading/buffering its body *)
      val (f2, wt2) = mustStreamTag sc
      val () = P.streamSkipField (sc, 1, wt2)

      (* Skip fixed64, fixed32, and group *)
      val (f3, wt3) = mustStreamTag sc
      val () = P.streamSkipField (sc, 1, wt3)
      val (f4, wt4) = mustStreamTag sc
      val () = P.streamSkipField (sc, 1, wt4)
      val (f5, wt5) = mustStreamTag sc
      val () = P.streamSkipField (sc, 1, wt5)

      (* Read final field with fieldNum = 2^29 - 1 *)
      val (fLast, wtLast) = mustStreamTag sc
      val lastBytes = P.streamReadBytes sc
    in
      check ("stream wire types match",
             wt1 = P.Varint andalso wt2 = P.Bytes andalso wt3 = P.Fixed64
             andalso wt4 = P.Fixed32 andalso wt5 = P.StartGroup andalso wtLast = P.Bytes);
      check ("stream field numbers match", f1 = one andalso f2 = two andalso f3 = IntInf.fromInt 3 andalso f4 = IntInf.fromInt 4 andalso f5 = IntInf.fromInt 5 andalso fLast = maxFieldNum);
      check ("stream final bytes match", lastBytes = Word8Vector.fromList [0wxCA, 0wxFE, 0wxBA, 0wxBE]);
      check ("stream at end", P.streamAtEnd sc andalso P.streamReadTag sc = NONE);
      (* O(1) skip verification: total fetched bytes must be strictly smaller than totalLen *)
      check ("streamSkipField avoided reading skipped 10KB payload", !bytesFetched < 4096);

      (* Stream wire type 6/7 rejection & group rejection *)
      let
        val wt6Buf = ByteBuf.new 4
        val () = Leb128.pushUnsigned (wt6Buf, IntInf.fromInt (1 * 8 + 6))
        val sc6 = P.openStream (P.defaultLimits, ByteSource.fromBytes (ByteBuf.toVector wt6Buf))
        val scNoGrp = P.openStream (P.defaultLimits, ByteSource.fromBytes vec)
      in
        raisesCode ("streamReadTag rejects wire type 6", P.InvalidWireType, fn () => P.streamReadTag sc6);
        ignore (P.streamReadTag scNoGrp);
        ignore (P.streamReadVarint scNoGrp);
        ignore (P.streamReadTag scNoGrp);
        P.streamSkipField (scNoGrp, 1, P.Bytes);
        ignore (P.streamReadTag scNoGrp);
        P.streamSkipField (scNoGrp, 1, P.Fixed64);
        ignore (P.streamReadTag scNoGrp);
        P.streamSkipField (scNoGrp, 1, P.Fixed32);
        raisesCode ("streamReadTag disallows groups when allowGroups=false", P.UnsupportedGroup,
          fn () => P.streamReadTag scNoGrp)
      end
    end

  fun testLimitBombs () =
    let
      (* 1. maxBytes bomb on fromVector / fromSlice / openStream *)
      val smallLim = mkLimits {
        maxBytes = IntInf.fromInt 16,
        maxDepth = 2,
        maxFieldBytes = IntInf.fromInt 8,
        maxRepeated = 3,
        allowGroups = true
      }
      val v17 = Word8Vector.tabulate (17, fn _ => 0w0)
      val () = raisesCode ("fromVector maxBytes bomb", P.LimitExceeded,
                 fn () => P.fromVector smallLim v17)
      val () = raisesCode ("fromSlice maxBytes bomb", P.LimitExceeded,
                 fn () => P.fromSlice smallLim (Word8VectorSlice.full v17))

      (* maxBytes bomb on stream *)
      val bStream = ByteBuf.new 32
      val () = P.pushFieldBytes (bStream, one, Word8Vector.tabulate (20, fn _ => 0w1))
      val limStream = mkLimits {
        maxBytes = IntInf.fromInt 16,
        maxDepth = 4,
        maxFieldBytes = IntInf.fromInt 100,
        maxRepeated = 10,
        allowGroups = false
      }
      val scBomb = P.openStream (limStream, ByteSource.fromBytes (ByteBuf.toVector bStream))
      val () = raisesCode ("stream maxBytes bomb", P.LimitExceeded,
                 fn () =>
                   let val _ = P.streamReadTag scBomb
                   in P.streamReadBytes scBomb end)

      (* 2. maxDepth bomb (cursor & stream) *)
      val depthBuf = ByteBuf.new 32
      val () = P.pushTag (depthBuf, one, P.StartGroup)
      val () = P.pushTag (depthBuf, two, P.StartGroup)
      val () = P.pushTag (depthBuf, IntInf.fromInt 3, P.StartGroup)
      val () = P.pushTag (depthBuf, IntInf.fromInt 3, P.EndGroup)
      val () = P.pushTag (depthBuf, two, P.EndGroup)
      val () = P.pushTag (depthBuf, one, P.EndGroup)
      val depthVec = ByteBuf.toVector depthBuf
      val () = raisesCode ("cursor maxDepth bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, wt, c1) = mustTag (smallLim, P.fromVector smallLim depthVec)
                   in P.skipField (smallLim, 1, wt, c1) end)
      val () = raisesCode ("stream maxDepth bomb", P.LimitExceeded,
                 fn () =>
                   let
                     val sc = P.openStream (smallLim, ByteSource.fromBytes depthVec)
                     val (_, wt) = mustStreamTag sc
                   in
                     P.streamSkipField (sc, 1, wt)
                   end)

      (* 3. maxFieldBytes pre-allocation bomb (fake huge varint length on tiny input!) *)
      val fakeHugeLenBuf = ByteBuf.new 16
      val () = P.pushTag (fakeHugeLenBuf, one, P.Bytes)
      val () = P.pushVarint (fakeHugeLenBuf, IntInf.fromInt 1000000000)
      val fakeHugeVec = ByteBuf.toVector fakeHugeLenBuf
      val () = raisesCode ("cursor maxFieldBytes bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, _, c1) = mustTag (smallLim, P.fromVector smallLim fakeHugeVec)
                   in P.readBytesSlice smallLim c1 end)
      val () = raisesCode ("cursor readString maxFieldBytes bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, _, c1) = mustTag (smallLim, P.fromVector smallLim fakeHugeVec)
                   in P.readString smallLim c1 end)
      val () = raisesCode ("stream maxFieldBytes bomb", P.LimitExceeded,
                 fn () =>
                   let
                     val sc = P.openStream (smallLim, ByteSource.fromBytes fakeHugeVec)
                     val _ = mustStreamTag sc
                   in
                     P.streamReadBytes sc
                   end)

      (* 4. maxRepeated bomb on packed varints, float32, float64 *)
      val repVarBuf = ByteBuf.new 16
      val () = P.pushFieldBytes (repVarBuf, one, Word8Vector.fromList [0w1, 0w2, 0w3, 0w4])
      val () = raisesCode ("readPackedVarints maxRepeated bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, _, c1) = mustTag (smallLim, P.fromVector smallLim (ByteBuf.toVector repVarBuf))
                   in P.readPackedVarints smallLim c1 end)

      val f32BombLim = mkLimits {
        maxBytes = IntInf.fromInt 64,
        maxDepth = 4,
        maxFieldBytes = IntInf.fromInt 64,
        maxRepeated = 2,
        allowGroups = false
      }
      val f32Bomb = ByteBuf.new 32
      val f32Inner = ByteBuf.new 16
      val () = (ByteBuf.pushF32LE (f32Inner, 1.0); ByteBuf.pushF32LE (f32Inner, 2.0); ByteBuf.pushF32LE (f32Inner, 3.0))
      val () = P.pushFieldBytes (f32Bomb, one, ByteBuf.toVector f32Inner)
      val () = raisesCode ("readPackedFloat32 maxRepeated bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, _, c1) = mustTag (f32BombLim, P.fromVector f32BombLim (ByteBuf.toVector f32Bomb))
                   in P.readPackedFloat32 f32BombLim c1 end)

      val f64Bomb = ByteBuf.new 40
      val f64Inner = ByteBuf.new 24
      val () = (ByteBuf.pushF64LE (f64Inner, 1.0); ByteBuf.pushF64LE (f64Inner, 2.0); ByteBuf.pushF64LE (f64Inner, 3.0))
      val () = P.pushFieldBytes (f64Bomb, one, ByteBuf.toVector f64Inner)
      val () = raisesCode ("readPackedFloat64 maxRepeated bomb", P.LimitExceeded,
                 fn () =>
                   let val (_, _, c1) = mustTag (f32BombLim, P.fromVector f32BombLim (ByteBuf.toVector f64Bomb))
                   in P.readPackedFloat64 f32BombLim c1 end)
    in
      raisesCode ("openStream rejects invalid limits", P.LimitExceeded,
        fn () => P.openStream (mkLimits {maxBytes = zero, maxDepth = 1, maxFieldBytes = one, maxRepeated = 1, allowGroups = false},
                               ByteSource.fromBytes (Word8Vector.fromList [])))
    end

  fun testAuditRegressions () =
    let
      val limGrp = withAllowGroups P.defaultLimits true

      (* 1. zigzagDecode rejects negative input *)
      val () = raisesCode ("zigzagDecode negative rejected", P.IntRangeOverflow,
                 fn () => P.zigzagDecode (IntInf.fromInt ~1))

      (* 2. Nested EndGroup field-number mismatch rejected in skipField and streamSkipField *)
      val badNestedGrp = ByteBuf.new 32
      val () = P.pushTag (badNestedGrp, one, P.StartGroup)
      val () = P.pushTag (badNestedGrp, IntInf.fromInt 3, P.StartGroup)
      val () = P.pushFieldVarint (badNestedGrp, IntInf.fromInt 4, IntInf.fromInt 10)
      val () = P.pushTag (badNestedGrp, IntInf.fromInt 99, P.EndGroup) (* mismatch: expected 3 *)
      val () = P.pushTag (badNestedGrp, one, P.EndGroup)
      val badNestedVec = ByteBuf.toVector badNestedGrp

      val () = raisesCode ("skipField rejects mismatched nested EndGroup", P.InvalidTag,
                 fn () =>
                   let val (_, wt, c1) = mustTag (limGrp, P.fromVector limGrp badNestedVec)
                   in P.skipField (limGrp, 1, wt, c1) end)
      val () = raisesCode ("streamSkipField rejects mismatched nested EndGroup", P.InvalidTag,
                 fn () =>
                   let
                     val sc = P.openStream (limGrp, ByteSource.fromBytes badNestedVec)
                     val (_, wt) = mustStreamTag sc
                   in
                     P.streamSkipField (sc, 1, wt)
                   end)

      (* 3. skipGroup / streamSkipGroup enforce outer EndGroup field number *)
      val badOuterGrp = ByteBuf.new 16
      val () = P.pushTag (badOuterGrp, one, P.StartGroup)
      val () = P.pushFieldVarint (badOuterGrp, two, IntInf.fromInt 7)
      val () = P.pushTag (badOuterGrp, IntInf.fromInt 5, P.EndGroup) (* mismatch: expected 1 *)
      val badOuterVec = ByteBuf.toVector badOuterGrp

      val () = raisesCode ("skipGroup rejects mismatched outer EndGroup", P.InvalidTag,
                 fn () =>
                   let val (fn1, _, c1) = mustTag (limGrp, P.fromVector limGrp badOuterVec)
                   in P.skipGroup (limGrp, 1, fn1, c1) end)
      val () = raisesCode ("streamSkipGroup rejects mismatched outer EndGroup", P.InvalidTag,
                 fn () =>
                   let
                     val sc = P.openStream (limGrp, ByteSource.fromBytes badOuterVec)
                     val (fn1, _) = mustStreamTag sc
                   in
                     P.streamSkipGroup (sc, 1, fn1)
                   end)

      val goodOuterGrp = ByteBuf.new 32
      val () = P.pushTag (goodOuterGrp, IntInf.fromInt 7, P.StartGroup)
      val () = P.pushFieldString (goodOuterGrp, IntInf.fromInt 8, "payload")
      val () = P.pushTag (goodOuterGrp, IntInf.fromInt 7, P.EndGroup)
      val () = P.pushFieldVarint (goodOuterGrp, IntInf.fromInt 9, IntInf.fromInt 42)
      val goodOuterVec = ByteBuf.toVector goodOuterGrp

      (* 4. Group at exact maxDepth containing scalar/bytes fields succeeds *)
      val depth1Lim = mkLimits {
        maxBytes = IntInf.fromInt 1024,
        maxDepth = 1,
        maxFieldBytes = IntInf.fromInt 128,
        maxRepeated = 16,
        allowGroups = true
      }
      val (fn7, wt7, cAfterTag7) = mustTag (depth1Lim, P.fromVector depth1Lim goodOuterVec)
      val cAfterGrp = P.skipGroup (depth1Lim, 1, fn7, cAfterTag7)
      val (fn9, wt9, cAfterTag9) = mustTag (depth1Lim, cAfterGrp)
      val (v9, cDone) = P.readVarint cAfterTag9

      val scD1 = P.openStream (depth1Lim, ByteSource.fromBytes goodOuterVec)
      val (sfn7, _) = mustStreamTag scD1
      val () = P.streamSkipGroup (scD1, 1, sfn7)
      val (sfn9, swt9) = mustStreamTag scD1
      val sv9 = P.streamReadVarint scD1

      (* 5. 10-byte non-canonical zero varint, 2^63 boundary, and stream varint errors *)
      val paddedZero10 = Word8Vector.fromList (List.tabulate (9, fn _ => 0wx80) @ [0wx00])
      val twoPow63Vec = Word8Vector.fromList (List.tabulate (9, fn _ => 0wx80) @ [0wx01])
      val twoPow63Minus1Vec = Word8Vector.fromList (List.tabulate (8, fn _ => 0wxFF) @ [0wx7F])
      val (zCur, _) = P.readVarint (P.fromVector P.defaultLimits paddedZero10)
      val (p63Cur, _) = P.readVarint (P.fromVector P.defaultLimits twoPow63Vec)
      val (p63m1Cur, _) = P.readVarint (P.fromVector P.defaultLimits twoPow63Minus1Vec)
      val zStr = P.streamReadVarint (P.openStream (P.defaultLimits, ByteSource.fromBytes paddedZero10))
      val p63Str = P.streamReadVarint (P.openStream (P.defaultLimits, ByteSource.fromBytes twoPow63Vec))
      val p63m1Str = P.streamReadVarint (P.openStream (P.defaultLimits, ByteSource.fromBytes twoPow63Minus1Vec))

      val over10Stream = Word8Vector.fromList (List.tabulate (10, fn _ => 0wx80))
      val ovf10Stream = Word8Vector.fromList (List.tabulate (9, fn _ => 0wxFF) @ [0wx02])

      (* 6. IEEE-754 special float roundtrip (inf, -inf, -0.0, NaN) *)
      val fBuf = ByteBuf.new 64
      val posInf = Real.posInf
      val negInf = Real.negInf
      val nanVal = Real.posInf + Real.negInf
      val () = P.pushFieldFloat32 (fBuf, one, posInf)
      val () = P.pushFieldFloat32 (fBuf, two, negInf)
      val () = P.pushFieldFloat32 (fBuf, IntInf.fromInt 3, nanVal)
      val () = P.pushFieldFloat64 (fBuf, IntInf.fromInt 4, posInf)
      val () = P.pushFieldFloat64 (fBuf, IntInf.fromInt 5, negInf)
      val () = P.pushFieldFloat64 (fBuf, IntInf.fromInt 6, nanVal)
      val fc0 = P.fromVector P.defaultLimits (ByteBuf.toVector fBuf)
      val (_, _, fc1) = mustTag (P.defaultLimits, fc0)
      val (rf1, fc1) = P.readFloat32 fc1
      val (_, _, fc2) = mustTag (P.defaultLimits, fc1)
      val (rf2, fc2) = P.readFloat32 fc2
      val (_, _, fc3) = mustTag (P.defaultLimits, fc2)
      val (rf3, fc3) = P.readFloat32 fc3
      val (_, _, fc4) = mustTag (P.defaultLimits, fc3)
      val (rf4, fc4) = P.readFloat64 fc4
      val (_, _, fc5) = mustTag (P.defaultLimits, fc4)
      val (rf5, fc5) = P.readFloat64 fc5
      val (_, _, fc6) = mustTag (P.defaultLimits, fc5)
      val (rf6, _) = P.readFloat64 fc6
    in
      check ("depth=maxDepth group with fields succeeds (cursor)",
             fn7 = IntInf.fromInt 7 andalso wt7 = P.StartGroup
             andalso fn9 = IntInf.fromInt 9 andalso wt9 = P.Varint
             andalso v9 = IntInf.fromInt 42 andalso P.isEmpty cDone);
      check ("depth=maxDepth group with fields succeeds (stream)",
             sfn7 = IntInf.fromInt 7 andalso sfn9 = IntInf.fromInt 9
             andalso swt9 = P.Varint andalso sv9 = IntInf.fromInt 42
             andalso P.streamAtEnd scD1);
      Expect.eq IntInf.toString ("10-byte padded 0 cursor", zero, fn () => zCur);
      Expect.eq IntInf.toString ("2^63 cursor", pow2 0w63, fn () => p63Cur);
      Expect.eq IntInf.toString ("2^63-1 cursor", IntInf.- (pow2 0w63, one), fn () => p63m1Cur);
      Expect.eq IntInf.toString ("10-byte padded 0 stream", zero, fn () => zStr);
      Expect.eq IntInf.toString ("2^63 stream", pow2 0w63, fn () => p63Str);
      Expect.eq IntInf.toString ("2^63-1 stream", IntInf.- (pow2 0w63, one), fn () => p63m1Str);
      raisesCode ("stream 10-byte cont-bit varint rejected", P.InvalidVarint,
        fn () => P.streamReadVarint (P.openStream (P.defaultLimits, ByteSource.fromBytes over10Stream)));
      raisesCode ("stream 10-byte overflow varint rejected", P.InvalidVarint,
        fn () => P.streamReadVarint (P.openStream (P.defaultLimits, ByteSource.fromBytes ovf10Stream)));
      check ("float32 special values",
             Real.== (rf1, posInf) andalso Real.== (rf2, negInf) andalso Real.isNan rf3);
      check ("float64 special values",
             Real.== (rf4, posInf) andalso Real.== (rf5, negInf) andalso Real.isNan rf6)
    end

  val tests =
    Test.describe "protobuf/proto_wire"
      [Test.it "limits-and-errors" testLimitsAndErrors,
       Test.it "zigzag" testZigZag,
       Test.it "wire-types-and-roundtrip" testAllWireTypesAndRoundtrip,
       Test.it "signed-ranges-and-varint-errors" testSignedRangesAndVarintErrors,
       Test.it "packed-repeated" testPackedRepeated,
       Test.it "groups-wire67-and-31bit-fieldnums" testGroupsWire67And31BitFieldNums,
       Test.it "streaming-bytesource" testStreamingByteSource,
       Test.it "limit-bombs" testLimitBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure ProtoWireTestMain = Main (struct val name = "protobuf/proto_wire" val tests = ProtoWireTest.tests end)
val () = ProtoWireTestMain.main ()
