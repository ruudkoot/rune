(* libraries: test/unit test/property *)
(* QuickCheck round-trip and model-equivalence properties for lib/binary. *)
structure BinaryProps =
struct
  val byteGen : Word8.word Gen.gen =
    Gen.map Word8.fromInt (Gen.intRange (0, 255))

  val bytesGen : Word8Vector.vector Gen.gen =
    Gen.map Word8Vector.fromList (Gen.list byteGen)

  val w32Gen : Word32.word Gen.gen =
    Gen.map (fn (hi, lo) =>
      Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo))
      (Gen.pair (Gen.intRange (0, 65535), Gen.intRange (0, 65535)))

  val u64Gen : IntInf.int Gen.gen =
    let
      val pow32 = IntInf.* (IntInf.fromInt 65536, IntInf.fromInt 65536)
      fun w32ToInf w =
        IntInf.+ (
          IntInf.* (IntInf.fromInt (Word32.toInt (Word32.>> (w, 0w16))), IntInf.fromInt 65536),
          IntInf.fromInt (Word32.toInt (Word32.andb (w, 0wxFFFF))))
    in
      Gen.map (fn (hi, lo) => IntInf.+ (IntInf.* (w32ToInf hi, pow32), w32ToInf lo))
        (Gen.pair (w32Gen, w32Gen))
    end

  val orderGen : Binary.order Gen.gen =
    Gen.map (fn b => if b then Binary.BigEndian else Binary.LittleEndian) Gen.bool

  fun showBytes v = Hex.encode v
  fun showW32 w = "0x" ^ Word32.toString w
  fun showOrd Binary.BigEndian = "BE"
    | showOrd Binary.LittleEndian = "LE"

  fun revVec (v : Word8Vector.vector) : Word8Vector.vector =
    let val n = Word8Vector.length v
    in Word8Vector.tabulate (n, fn i => Word8Vector.sub (v, n - 1 - i)) end

  (* ---- Binary properties ---- *)

  fun propIntRoundTrip () =
    Prop.forAllGen (Gen.triple (orderGen, w32Gen, u64Gen),
                    fn (ord, w, u64) => showOrd ord ^ " " ^ showW32 w ^ " " ^ IntInf.toString u64)
      (fn (ord, w, u64) =>
        let
          val a = Word8Array.array (16, 0w0)
          val u16 = Word32.toInt (Word32.andb (w, 0wxFFFF))
          val () = Binary.setU16 ord (a, 0, u16)
          val () = Binary.setU32 ord (a, 2, w)
          val () = Binary.setU64 ord (a, 6, u64)
          val v = Word8Array.vector a
          val i32 = Binary.word32ToInt32 w
        in
          Prop.holds (
            Binary.getU16 ord (v, 0) = u16
            andalso Binary.getU32 ord (v, 2) = w
            andalso Binary.getI32 ord (v, 2) = i32
            andalso Binary.int32ToWord32 i32 = w
            andalso Binary.getU64 ord (v, 6) = u64
          )
        end)

  fun propSwapsAndBitRev () =
    Prop.forAllGen (bytesGen, showBytes) (fn v =>
      let
        val n = Word8Vector.length v
        val v2 = Word8Vector.tabulate ((n div 2) * 2, fn i => Word8Vector.sub (v, i))
        val v4 = Word8Vector.tabulate ((n div 4) * 4, fn i => Word8Vector.sub (v, i))
        val s2 = Binary.swap16 v2
        val s4 = Binary.swap32 v4
        val ok2 =
          Binary.swap16 s2 = v2
          andalso List.all (fn k =>
            Binary.getU16BE (s2, k * 2) = Binary.getU16LE (v2, k * 2))
            (List.tabulate (Word8Vector.length v2 div 2, fn k => k))
        val ok4 =
          Binary.swap32 s4 = v4
          andalso List.all (fn k =>
            Binary.getU32BE (s4, k * 4) = Binary.getU32LE (v4, k * 4))
            (List.tabulate (Word8Vector.length v4 div 4, fn k => k))
        val okRev = Binary.reverseBitsVec (Binary.reverseBitsVec v) = v
      in
        Prop.holds (ok2 andalso ok4 andalso okRev)
      end)

  (* ---- BinaryFloat bit-pattern round-trip properties ---- *)

  fun propF32BitsRoundTrip () =
    Prop.forAllGen (w32Gen, showW32) (fn w =>
      let
        val a = Word8Array.array (4, 0w0)
        val () = Binary.setU32BE (a, 0, w)
        val be = Word8Array.vector a
        val le = Binary.swap32 be
        val xBe = BinaryFloat.getF32BE (be, 0)
        val xLe = BinaryFloat.getF32LE (le, 0)
        val expBits = Word32.andb (Word32.>> (w, 0w23), 0wxFF)
        val fracBits = Word32.andb (w, 0wx7FFFFF)
        val isNanBits = expBits = 0wxFF andalso fracBits <> 0w0
        val negBit = Word32.andb (w, 0wx80000000) <> 0w0
      in
        if isNanBits then
          Prop.holds (
            Real.isNan xBe andalso Real.isNan xLe
            andalso Real.signBit xBe = negBit andalso Real.signBit xLe = negBit
          )
        else
          Prop.holds (
            Real.== (xBe, xLe)
            andalso Real.signBit xBe = negBit
            andalso BinaryFloat.encodeF32 (Binary.BigEndian, xBe) = be
            andalso BinaryFloat.encodeF32 (Binary.LittleEndian, xLe) = le
          )
      end)

  fun propF64BitsRoundTrip () =
    Prop.forAllGen (Gen.pair (w32Gen, w32Gen), fn (hi, lo) => showW32 hi ^ ":" ^ showW32 lo)
      (fn (hi, lo) =>
        let
          val a = Word8Array.array (8, 0w0)
          val () = Binary.setU32BE (a, 0, hi)
          val () = Binary.setU32BE (a, 4, lo)
          val be = Word8Array.vector a
          val le = revVec be
          val xBe = BinaryFloat.getF64BE (be, 0)
          val xLe = BinaryFloat.getF64LE (le, 0)
          val expBits = Word32.andb (Word32.>> (hi, 0w20), 0wx7FF)
          val fracZero = Word32.andb (hi, 0wxFFFFF) = 0w0 andalso lo = 0w0
          val isNanBits = expBits = 0wx7FF andalso not fracZero
          val negBit = Word32.andb (hi, 0wx80000000) <> 0w0
        in
          if isNanBits then
            Prop.holds (
              Real.isNan xBe andalso Real.isNan xLe
              andalso Real.signBit xBe = negBit andalso Real.signBit xLe = negBit
            )
          else
            Prop.holds (
              Real.== (xBe, xLe)
              andalso Real.signBit xBe = negBit
              andalso BinaryFloat.encodeF64 (Binary.BigEndian, xBe) = be
              andalso BinaryFloat.encodeF64 (Binary.LittleEndian, xLe) = le
            )
        end)

  fun propF32MonotoneAndEndian () =
    Prop.forAllGen (Gen.pair (Gen.real, Gen.real),
                    fn (x, y) => Real.toString x ^ ", " ^ Real.toString y)
      (fn (x, y) =>
        let
          val bxBe = BinaryFloat.encodeF32 (Binary.BigEndian, x)
          val bxLe = BinaryFloat.encodeF32 (Binary.LittleEndian, x)
          val endianOk = bxLe = Binary.swap32 bxBe
          val monoOk =
            if Real.isFinite x andalso Real.isFinite y andalso x <= y then
              let
                val rx = BinaryFloat.getF32BE (bxBe, 0)
                val ry = BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, y), 0)
              in
                rx <= ry
              end
            else true
        in
          Prop.holds (endianOk andalso monoOk)
        end)

  (* ---- ByteBuf model-equivalence property ---- *)

  datatype buf_op =
      OpByte of Word8.word
    | OpU16BE of int
    | OpU32LE of Word32.word
    | OpZeros of int
    | OpCopySelf of int * int
    | OpClear

  val opGen : buf_op Gen.gen =
    Gen.oneOf [
      Gen.map OpByte byteGen,
      Gen.map OpU16BE (Gen.intRange (0, 65535)),
      Gen.map OpU32LE w32Gen,
      Gen.map OpZeros (Gen.intRange (0, 12)),
      Gen.map OpCopySelf (Gen.pair (Gen.intRange (1, 16), Gen.intRange (0, 32))),
      Gen.return OpClear
    ]

  fun propByteBufModel () =
    Prop.forAllGen (Gen.list opGen, fn ops => Int.toString (List.length ops) ^ " ops")
      (fn ops =>
        let
          val b = ByteBuf.new 2
          fun step (oper, modelRev : Word8.word list) : Word8.word list =
            case oper of
              OpByte w => (ByteBuf.pushByte (b, w); w :: modelRev)
            | OpU16BE n => (
                ByteBuf.pushU16BE (b, n);
                Word8.fromInt (n mod 256) :: Word8.fromInt (n div 256) :: modelRev
              )
            | OpU32LE w =>
                let
                  val b0 = Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))
                  val b1 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)))
                  val b2 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)))
                  val b3 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))
                in
                  ByteBuf.pushU32LE (b, w);
                  b3 :: b2 :: b1 :: b0 :: modelRev
                end
            | OpZeros k => (
                ByteBuf.pushZeros (b, k);
                List.tabulate (k, fn _ => 0w0) @ modelRev
              )
            | OpCopySelf (d, count) =>
                let
                  val curLen = List.length modelRev
                in
                  if curLen = 0 then modelRev
                  else
                    let
                      val dist = ((d - 1) mod curLen) + 1
                      val () = ByteBuf.copySelf (b, dist, count)
                      val curVec = Vector.fromList (List.rev modelRev)
                      val period = Vector.tabulate (dist, fn k => Vector.sub (curVec, curLen - dist + k))
                      fun addK (k, acc) =
                        if k >= count then acc
                        else addK (k + 1, Vector.sub (period, k mod dist) :: acc)
                    in
                      addK (0, modelRev)
                    end
                end
            | OpClear => (ByteBuf.clear b; [])
          val finalRev = List.foldl step [] ops
          val expected = Word8Vector.fromList (List.rev finalRev)
          val actual = ByteBuf.toVector b
        in
          Prop.holds (actual = expected andalso ByteBuf.length b = Word8Vector.length expected)
        end)

  (* ---- Base64 properties ---- *)

  fun propBase64RoundTrip () =
    Prop.forAllGen (bytesGen, showBytes) (fn v =>
      let
        val eStd = Base64.encode v
        val eUrl = Base64.encodeWith {alphabet = Base64.UrlSafe, pad = false} v
        val eUrlPad = Base64.encodeWith {alphabet = Base64.UrlSafe, pad = true} v
        val eStdNoPad = Base64.encodeWith {alphabet = Base64.Standard, pad = false} v
        (* Insert whitespace every 5 chars to test MIME/XSD whitespace tolerance *)
        val spaced =
          String.concat (List.tabulate (String.size eStd, fn i =>
            let val c = String.str (String.sub (eStd, i))
            in if i mod 5 = 0 then " \t\n\r" ^ c else c end))
      in
        Prop.holds (
          Base64.decode eStd = SOME v
          andalso Base64.decode spaced = SOME v
          andalso Base64.decodeWith Base64.urlSafe eUrl = SOME v
          andalso Base64.decodeWith Base64.urlSafe eUrlPad = SOME v
          andalso Base64.decodeWith Base64.standardLenient eStdNoPad = SOME v
          andalso Base64.decodeWith Base64.standardLenient eUrl = SOME v
        )
      end)

  (* ---- Hex properties ---- *)

  fun propHexRoundTrip () =
    Prop.forAllGen (bytesGen, showBytes) (fn v =>
      let
        val s = Byte.bytesToString v
        val lo = Hex.encodeString s
        val hi = Hex.encodeStringUpper s
        val allDigits =
          List.all (fn i => Hex.isDigit (String.sub (lo, i)) andalso Hex.isDigit (String.sub (hi, i)))
            (List.tabulate (String.size lo, fn i => i))
      in
        Prop.holds (
          String.size lo = 2 * String.size s
          andalso String.size hi = 2 * String.size s
          andalso allDigits
          andalso Hex.encode v = lo
          andalso Hex.encodeUpper v = hi
          andalso Hex.decodeString lo = SOME s
          andalso Hex.decodeString hi = SOME s
          andalso Hex.decode lo = SOME v
          andalso Hex.decode hi = SOME v
        )
      end)

  fun propLeb128RoundTrip () =
    Prop.forAllGen
      (Gen.pair (Gen.intRange (0, 200000000), Gen.bool),
       fn (mag, neg) => (if neg then "-" else "") ^ Int.toString mag)
      (fn (mag, neg) =>
        let
          val hi = IntInf.fromInt mag
          val bigU = IntInf.+ (IntInf.<< (hi, 0w35), hi)
          val bigS = if neg then IntInf.~ bigU else bigU
          val encU = Leb128.encodeUnsigned bigU
          val encS = Leb128.encodeSigned bigS
          val lenU = Word8Vector.length encU
          val lenS = Word8Vector.length encS
        in
          Prop.holds (
            Leb128.unsignedLength bigU = lenU
            andalso Leb128.signedLength bigS = lenS
            andalso Leb128.decodeUnsigned (encU, 0) = SOME (bigU, lenU)
            andalso Leb128.decodeUnsignedBounded {maxBytes = 32, allowNonMinimal = false} (encU, 0) = SOME (bigU, lenU)
            andalso Leb128.decodeSigned (encS, 0) = SOME (bigS, lenS)
            andalso Leb128.decodeSignedBounded {maxBytes = 32, allowNonMinimal = false} (encS, 0) = SOME (bigS, lenS)
          )
        end)

  datatype bit_op =
      BitSingle of int
    | BitU32 of int * Word32.word
    | BitU64 of int * Word64.word
    | BitAlign

  val w64Gen : Word64.word Gen.gen =
    let
      val u16 = Gen.intRange (0, 65535)
    in
      Gen.map (fn ((a, b), (c, d)) =>
        Word64.orb (Word64.<< (Word64.fromInt a, 0w48),
        Word64.orb (Word64.<< (Word64.fromInt b, 0w32),
        Word64.orb (Word64.<< (Word64.fromInt c, 0w16),
                    Word64.fromInt d))))
        (Gen.pair (Gen.pair (u16, u16), Gen.pair (u16, u16)))
    end

  val bitOpGen : bit_op Gen.gen =
    Gen.oneOf [
      Gen.map BitSingle (Gen.intRange (0, 1)),
      Gen.map BitU32 (Gen.pair (Gen.intRange (0, 32), w32Gen)),
      Gen.map BitU64 (Gen.pair (Gen.intRange (0, 64), w64Gen)),
      Gen.return BitAlign
    ]

  val bitOrderGen : BitReader.bit_order Gen.gen =
    Gen.map (fn b => if b then BitReader.MsbFirst else BitReader.LsbFirst) Gen.bool

  fun propBitReaderWriterRoundTrip () =
    Prop.forAllGen
      (Gen.pair (bitOrderGen, Gen.list bitOpGen),
       fn (ord, ops) =>
         (case ord of BitReader.MsbFirst => "MSB " | BitReader.LsbFirst => "LSB ")
         ^ Int.toString (List.length ops) ^ " ops")
      (fn (ord, ops) =>
        let
          val w = BitWriter.new (ord, 8)
          val () = List.app (fn oper =>
            case oper of
              BitSingle b => BitWriter.writeBit (w, b)
            | BitU32 (n, v) => BitWriter.writeBits (w, n, v)
            | BitU64 (n, v) => BitWriter.writeBits64 (w, n, v)
            | BitAlign => BitWriter.alignToByte w) ops
          val bytes = BitWriter.finish w
          val r = BitReader.fromVector (ord, bytes)
          fun mask32 (n, v) =
            if n = 0 then 0w0
            else if n = 32 then v
            else Word32.andb (v, Word32.- (Word32.<< (0w1, Word.fromInt n), 0w1))
          fun mask64 (n, v) =
            if n = 0 then 0w0
            else if n = 64 then v
            else Word64.andb (v, Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1))
          val ok = List.all (fn oper =>
            case oper of
              BitSingle b => BitReader.readBit r = b
            | BitU32 (n, v) => BitReader.readBits (r, n) = mask32 (n, v)
            | BitU64 (n, v) => BitReader.readBits64 (r, n) = mask64 (n, v)
            | BitAlign => (BitReader.alignToByte r; true)) ops
        in
          Prop.holds ok
        end)

  fun propPemRoundTrip () =
    Prop.forAllGen (bytesGen, showBytes) (fn v =>
      let
        val pem = Pem.encode {label = "PROP TEST", headers = [("X-Key", "val")], bytes = v}
        val dec = Pem.decode pem
      in
        Prop.holds (
          #label dec = "PROP TEST"
          andalso #headers dec = [("X-Key", "val")]
          andalso #bytes dec = v
        )
      end)

  val tests =
    Test.describe "binary/props"
      [Test.property "binary-int-roundtrip" propIntRoundTrip,
       Test.property "binary-swaps-and-bitrev" propSwapsAndBitRev,
       Test.property "binary-float-f32-bits-roundtrip" propF32BitsRoundTrip,
       Test.property "binary-float-f64-bits-roundtrip" propF64BitsRoundTrip,
       Test.property "binary-float-f32-monotone-endian" propF32MonotoneAndEndian,
       Test.property "byte-buf-model-equivalence" propByteBufModel,
       Test.property "base64-roundtrip" propBase64RoundTrip,
       Test.property "hex-roundtrip" propHexRoundTrip,
       Test.property "leb128-roundtrip" propLeb128RoundTrip,
       Test.property "bit-reader-writer-roundtrip" propBitReaderWriterRoundTrip,
       Test.property "pem-roundtrip" propPemRoundTrip]
end

structure BinaryPropsMain = Main (struct val name = "binary/props" val tests = BinaryProps.tests end)
val () = BinaryPropsMain.main ()
