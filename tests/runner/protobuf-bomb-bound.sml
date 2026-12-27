(* Permanent 16 MiB capped-heap DoS bomb-resistance proof for `lib/protobuf`
   (`ProtoWire`, `B13`, `B14`), verifying 31-bit-safe field tags >= 2^27,
   upfront wire-type validation, deep recursive group nesting (`maxDepth`),
   huge varint length-delimited payload bombs, and O(1) streaming under:
     bin/runevm --heap-size 16777216 --heap-limit 16777216 *)
structure ProtobufBombBound =
struct
  structure P = ProtoWire

  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val oneMiB = IntInf.<< (one, 0w20)

  fun pow2 (w : word) : IntInf.int = IntInf.<< (one, w)

  fun expectCode (name : string, codeExpected : P.error_code, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn P.Error {code, ...} => code = codeExpected | _ => false
    }

  fun expectCodes (name : string, codes : P.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn P.Error {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  fun encodeVarint (u : IntInf.int) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 16
    in
      P.pushVarint (buf, u);
      ByteBuf.toVector buf
    end

  fun allowGroupsLim (lim : P.limits) : P.limits = {
    maxBytes = #maxBytes lim,
    maxDepth = #maxDepth lim,
    maxFieldBytes = #maxFieldBytes lim,
    maxRepeated = #maxRepeated lim,
    allowGroups = true
  }

  (* ---- 1. 31-bit tag field-number safety & invalid tag/wire-type bombs (B13, B14) ---- *)

  fun test31BitTagsAndWireTypes () : bool =
    let
      val lim = P.strictLimits
      (* Legal Protobuf field numbers >= 2^27 whose tagVal = fieldNum * 8 + wt exceeds 2^30 - 1 *)
      val fn27 = pow2 0w27                   (* 134,217,728; tag*8 = 2^30 *)
      val fn28 = pow2 0w28                   (* 268,435,456; tag*8 = 2^31 *)
      val fnMax29 = IntInf.- (pow2 0w29, one) (* 536,870,911; tag*8+5 = 2^32 - 3 *)
      val buf = ByteBuf.new 64
      val () = P.pushFieldVarint (buf, fn27, IntInf.fromInt 11)
      val () = P.pushFieldFixed32 (buf, fn28, 0w42)
      val () = P.pushFieldString (buf, fnMax29, "ok")
      val wireBytes = ByteBuf.toVector buf

      val c0 = P.fromVector lim wireBytes
      val roundtripSliceOk =
        case P.readTag lim c0 of
          SOME (f1, P.Varint, c1) =>
            let
              val (v1, c1') = P.readVarint c1
            in
              f1 = fn27 andalso v1 = IntInf.fromInt 11
              andalso (case P.readTag lim c1' of
                         SOME (f2, P.Fixed32, c2) =>
                           let
                             val (v2, c2') = P.readFixed32 c2
                           in
                             f2 = fn28 andalso v2 = 0w42
                             andalso (case P.readTag lim c2' of
                                        SOME (f3, P.Bytes, c3) =>
                                          let val (s3, c3') = P.readString lim c3
                                          in f3 = fnMax29 andalso s3 = "ok" andalso P.isEmpty c3' end
                                      | _ => false)
                           end
                       | _ => false)
            end
        | _ => false

      val src = ByteSource.fromBytes wireBytes
      val sc = P.openStream (lim, src)
      val roundtripStreamOk =
        (case P.streamReadTag sc of
           SOME (f1, P.Varint) =>
             P.streamReadVarint sc = IntInf.fromInt 11
             andalso (case P.streamReadTag sc of
                        SOME (f2, P.Fixed32) =>
                          (P.streamSkipField (sc, 0, P.Fixed32);
                           case P.streamReadTag sc of
                             SOME (f3, P.Bytes) =>
                               Byte.bytesToString (P.streamReadBytes sc) = "ok"
                               andalso P.streamAtEnd sc
                           | _ => false)
                      | _ => false)
         | _ => false)
        before ByteSource.close src

      val tagZero = encodeVarint zero
      val tagFnZero = encodeVarint (IntInf.fromInt 2) (* fieldNum = 0, wireType = 2 *)
      val tagOver32 = encodeVarint (pow2 0w32)
      val tagMax64 = encodeVarint (IntInf.- (pow2 0w64, one))
      val wt6 = encodeVarint (IntInf.fromInt (8 + 6))
      val wt7 = encodeVarint (IntInf.fromInt (8 + 7))
      val wt3Group = encodeVarint (IntInf.fromInt (8 + 3))
      val wt4Group = encodeVarint (IntInf.fromInt (8 + 4))
      val varint11Bytes = Word8Vector.fromList (List.tabulate (10, fn _ => 0wx80) @ [0wx00])
      val varintOverflow64 = Word8Vector.fromList (List.tabulate (9, fn _ => 0wxFF) @ [0wx02])

      fun streamTagCheck (label, bytes, codeExpected) =
        expectCode (label, codeExpected, fn () =>
          let
            val s = ByteSource.fromBytes bytes
            val st = P.openStream (lim, s)
          in
            (ignore (P.streamReadTag st); ByteSource.close s)
            handle ex => (ByteSource.close s; raise ex)
          end)
    in
      roundtripSliceOk
      andalso roundtripStreamOk
      andalso expectCode ("pushTag-field-0", P.InvalidTag, fn () =>
        P.pushTag (ByteBuf.new 8, zero, P.Varint))
      andalso expectCode ("pushTag-field-neg", P.InvalidTag, fn () =>
        P.pushTag (ByteBuf.new 8, IntInf.fromInt ~1, P.Varint))
      andalso expectCode ("pushTag-field-2pow29", P.InvalidTag, fn () =>
        P.pushTag (ByteBuf.new 8, pow2 0w29, P.Varint))
      andalso expectCode ("pushTag-field-2pow31", P.InvalidTag, fn () =>
        P.pushTag (ByteBuf.new 8, pow2 0w31, P.Varint))
      andalso expectCode ("pushTag-field-2pow60", P.InvalidTag, fn () =>
        P.pushTag (ByteBuf.new 8, pow2 0w60, P.Varint))
      andalso expectCode ("readTag-zero", P.InvalidTag, fn () =>
        P.readTag lim (P.fromVector lim tagZero))
      andalso expectCode ("readTag-fieldnum-0", P.InvalidTag, fn () =>
        P.readTag lim (P.fromVector lim tagFnZero))
      andalso expectCode ("readTag-over-32bit", P.InvalidTag, fn () =>
        P.readTag lim (P.fromVector lim tagOver32))
      andalso expectCode ("readTag-max-64bit", P.InvalidTag, fn () =>
        P.readTag lim (P.fromVector lim tagMax64))
      andalso expectCode ("readTag-wiretype-6", P.InvalidWireType, fn () =>
        P.readTag lim (P.fromVector lim wt6))
      andalso expectCode ("readTag-wiretype-7", P.InvalidWireType, fn () =>
        P.readTag lim (P.fromVector lim wt7))
      andalso expectCode ("readTag-group3-disallowed", P.UnsupportedGroup, fn () =>
        P.readTag lim (P.fromVector lim wt3Group))
      andalso expectCode ("readTag-group4-disallowed", P.UnsupportedGroup, fn () =>
        P.readTag lim (P.fromVector lim wt4Group))
      andalso expectCode ("readVarint-11bytes", P.InvalidVarint, fn () =>
        P.readVarint (P.fromVector lim varint11Bytes))
      andalso expectCode ("readVarint-64bit-overflow", P.InvalidVarint, fn () =>
        P.readVarint (P.fromVector lim varintOverflow64))
      andalso streamTagCheck ("streamReadTag-over-32bit", tagOver32, P.InvalidTag)
      andalso streamTagCheck ("streamReadTag-wiretype-6", wt6, P.InvalidWireType)
      andalso streamTagCheck ("streamReadTag-wiretype-7", wt7, P.InvalidWireType)
      andalso streamTagCheck ("streamReadTag-group3-disallowed", wt3Group, P.UnsupportedGroup)
    end

  (* ---- 2. Deep recursive nesting (`maxDepth`) & limit validation bombs (B14) ---- *)

  fun testDepthNestingAndLimits () : bool =
    let
      fun mkNestedGroups (depth : int) : Word8Vector.vector =
        let
          val buf = ByteBuf.new (2 * depth + 8)
          fun openLoop 0 = ()
            | openLoop k = (P.pushTag (buf, one, P.StartGroup); openLoop (k - 1))
          fun closeLoop 0 = ()
            | closeLoop k = (P.pushTag (buf, one, P.EndGroup); closeLoop (k - 1))
        in
          openLoop depth;
          P.pushFieldVarint (buf, IntInf.fromInt 2, IntInf.fromInt 7);
          closeLoop depth;
          ByteBuf.toVector buf
        end

      val limStrictGrp = allowGroupsLim P.strictLimits   (* maxDepth = 16 *)
      val limDefaultGrp = allowGroupsLim P.defaultLimits (* maxDepth = 64 *)
      val nest20 = mkNestedGroups 20
      val nest70 = mkNestedGroups 70
      val nest10000 = mkNestedGroups 10000

      fun skipAllSlice (lim, bytes) =
        let
          val c0 = P.fromVector lim bytes
        in
          case P.readTag lim c0 of
            SOME (_, wt, c1) => ignore (P.skipField (lim, 0, wt, c1))
          | NONE => ()
        end

      fun skipAllStream (lim, bytes) =
        let
          val s = ByteSource.fromBytes bytes
          val sc = P.openStream (lim, s)
        in
          (case P.streamReadTag sc of
             SOME (_, wt) => P.streamSkipField (sc, 0, wt)
           | NONE => ();
           ByteSource.close s)
          handle ex => (ByteSource.close s; raise ex)
        end

      val badZeroBytes : P.limits = {
        maxBytes = zero, maxDepth = 8, maxFieldBytes = one, maxRepeated = 8, allowGroups = false
      }
      val badNegDepth : P.limits = {
        maxBytes = one, maxDepth = ~1, maxFieldBytes = one, maxRepeated = 8, allowGroups = false
      }
      val badZeroField : P.limits = {
        maxBytes = one, maxDepth = 8, maxFieldBytes = zero, maxRepeated = 8, allowGroups = false
      }
      val badZeroRep : P.limits = {
        maxBytes = one, maxDepth = 8, maxFieldBytes = one, maxRepeated = 0, allowGroups = false
      }
    in
      expectCode ("skipField-depth-20-strict16", P.LimitExceeded, fn () =>
        skipAllSlice (limStrictGrp, nest20))
      andalso expectCode ("streamSkipField-depth-20-strict16", P.LimitExceeded, fn () =>
        skipAllStream (limStrictGrp, nest20))
      andalso expectCode ("skipField-depth-70-default64", P.LimitExceeded, fn () =>
        skipAllSlice (limDefaultGrp, nest70))
      andalso expectCode ("streamSkipField-depth-10000-default64", P.LimitExceeded, fn () =>
        skipAllStream (limDefaultGrp, nest10000))
      andalso expectCode ("skipField-negative-depth", P.LimitExceeded, fn () =>
        let
          val c0 = P.fromVector limStrictGrp nest20
        in
          case P.readTag limStrictGrp c0 of
            SOME (_, wt, c1) => ignore (P.skipField (limStrictGrp, ~1, wt, c1))
          | NONE => ()
        end)
      andalso expectCode ("validateLimits-zero-maxBytes", P.LimitExceeded, fn () =>
        P.validateLimits badZeroBytes)
      andalso expectCode ("validateLimits-neg-maxDepth", P.LimitExceeded, fn () =>
        P.validateLimits badNegDepth)
      andalso expectCode ("validateLimits-zero-maxFieldBytes", P.LimitExceeded, fn () =>
        P.validateLimits badZeroField)
      andalso expectCode ("validateLimits-zero-maxRepeated", P.LimitExceeded, fn () =>
        P.validateLimits badZeroRep)
    end

  (* ---- 3. Huge varint length-delimited payload bombs & 64 MiB streaming ---- *)

  fun testHugeLengthDelimitedBombs () : bool =
    let
      val lim = P.strictLimits
      fun mkLenBomb (lenVal : IntInf.int) : Word8Vector.vector =
        let
          val buf = ByteBuf.new 16
        in
          P.pushTag (buf, one, P.Bytes);
          P.pushVarint (buf, lenVal);
          ByteBuf.toVector buf
        end

      val len2Pow30 = mkLenBomb (pow2 0w30)
      val len2Pow32 = mkLenBomb (pow2 0w32)
      val lenMaxU64 = mkLenBomb (IntInf.- (pow2 0w64, one))
      val lenOverStrict = mkLenBomb (IntInf.+ (#maxFieldBytes lim, one))

      val tinyPacked =
        let
          val buf = ByteBuf.new 64
          val inner = ByteBuf.new 32
          fun addVs 0 = ()
            | addVs k = (P.pushVarint (inner, IntInf.fromInt k); addVs (k - 1))
        in
          addVs 20;
          P.pushFieldBytes (buf, one, ByteBuf.toVector inner);
          ByteBuf.toVector buf
        end
      val tinyRepLim : P.limits = {
        maxBytes = #maxBytes lim,
        maxDepth = #maxDepth lim,
        maxFieldBytes = #maxFieldBytes lim,
        maxRepeated = 5,
        allowGroups = false
      }

      fun withPayloadCursor (bytes, f) =
        let val c0 = P.fromVector lim bytes
        in
          case P.readTag lim c0 of
            SOME (_, P.Bytes, c1) => f c1
          | _ => raise Fail "expected Bytes tag"
        end

      fun streamBytesBomb (bytes) =
        let
          val s = ByteSource.fromBytes bytes
          val sc = P.openStream (lim, s)
        in
          (case P.streamReadTag sc of
             SOME (_, P.Bytes) => ignore (P.streamReadBytes sc)
           | _ => ();
           ByteSource.close s)
          handle ex => (ByteSource.close s; raise ex)
        end

      (* Virtual 64 MiB Protobuf ByteSource (> 16 MiB heap) where only tags/headers
         are read and a 32 MiB length-delimited field is skipped in O(1) memory. *)
      val bigLen = IntInf.fromInt (32 * 1024 * 1024)
      val bigHeader =
        let
          val b = ByteBuf.new 16
        in
          P.pushTag (b, one, P.Bytes);
          P.pushVarint (b, bigLen);
          ByteBuf.toVector b
        end
      val bigHdrLen = Word8Vector.length bigHeader
      val tailField =
        let
          val b = ByteBuf.new 16
        in
          P.pushFieldVarint (b, IntInf.fromInt 2, IntInf.fromInt 99);
          ByteBuf.toVector b
        end
      val tailStart = IntInf.+ (IntInf.fromInt bigHdrLen, bigLen)
      val totalVirtual = IntInf.+ (tailStart, IntInf.fromInt (Word8Vector.length tailField))

      val vSrc = ByteSource.fromReader {
        size = totalVirtual,
        readAt = fn (off, n) =>
          if IntInf.< (off, IntInf.fromInt bigHdrLen) then
            let
              val rel = IntInf.toInt off
              val avail = Int.min (n, bigHdrLen - rel)
            in
              Word8VectorSlice.vector (Word8VectorSlice.slice (bigHeader, rel, SOME avail))
            end
          else if IntInf.>= (off, tailStart) then
            let
              val rel = IntInf.toInt (IntInf.- (off, tailStart))
              val avail = Int.max (0, Int.min (n, Word8Vector.length tailField - rel))
            in
              if avail <= 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (tailField, rel, SOME avail))
            end
          else
            raise Fail "streamSkipField attempted to materialize 32 MiB payload!",
        close = fn () => ()
      }
      val scBig = P.openStream (P.defaultLimits, vSrc)
      val bigSkipOk =
        (case P.streamReadTag scBig of
           SOME (f1, P.Bytes) =>
             (P.streamSkipField (scBig, 0, P.Bytes);
              case P.streamReadTag scBig of
                SOME (f2, P.Varint) =>
                  f1 = one andalso f2 = IntInf.fromInt 2
                  andalso P.streamReadVarint scBig = IntInf.fromInt 99
                  andalso P.streamAtEnd scBig
              | _ => false)
         | _ => false)
        before ByteSource.close vSrc
    in
      bigSkipOk
      andalso expectCodes ("readBytesSlice-2pow30-bomb", [P.LimitExceeded, P.TruncatedInput], fn () =>
        withPayloadCursor (len2Pow30, fn c => ignore (P.readBytesSlice lim c)))
      andalso expectCode ("readBytesSlice-2pow32-bomb", P.LimitExceeded, fn () =>
        withPayloadCursor (len2Pow32, fn c => ignore (P.readBytesSlice lim c)))
      andalso expectCode ("readBytesSlice-maxU64-bomb", P.LimitExceeded, fn () =>
        withPayloadCursor (lenMaxU64, fn c => ignore (P.readBytesSlice lim c)))
      andalso expectCode ("readString-over-maxFieldBytes", P.LimitExceeded, fn () =>
        withPayloadCursor (lenOverStrict, fn c => ignore (P.readString lim c)))
      andalso expectCode ("streamReadBytes-2pow32-bomb", P.LimitExceeded, fn () =>
        streamBytesBomb len2Pow32)
      andalso expectCode ("streamReadBytes-maxU64-bomb", P.LimitExceeded, fn () =>
        streamBytesBomb lenMaxU64)
      andalso expectCode ("readPackedVarints-maxRepeated", P.LimitExceeded, fn () =>
        let val c0 = P.fromVector tinyRepLim tinyPacked
        in
          case P.readTag tinyRepLim c0 of
            SOME (_, P.Bytes, c1) => ignore (P.readPackedVarints tinyRepLim c1)
          | _ => ()
        end)
      andalso expectCode ("fromVector-exceeds-maxBytes", P.LimitExceeded, fn () =>
        P.fromVector {
          maxBytes = IntInf.fromInt 4, maxDepth = 8, maxFieldBytes = oneMiB,
          maxRepeated = 10, allowGroups = false
        } tinyPacked)
      andalso expectCode ("stream-open-64mib-exceeds-strict-maxBytes", P.LimitExceeded, fn () =>
        let
          val s = ByteSource.fromReader {
            size = totalVirtual,
            readAt = fn (off, n) =>
              if IntInf.< (off, IntInf.fromInt bigHdrLen) then
                Word8VectorSlice.vector (Word8VectorSlice.slice (bigHeader, IntInf.toInt off,
                  SOME (Int.min (n, bigHdrLen - IntInf.toInt off))))
              else Word8Vector.fromList [],
            close = fn () => ()
          }
          val sc = P.openStream (lim, s)
        in
          (ignore (P.streamReadTag sc); P.streamSkipField (sc, 0, P.Bytes); ByteSource.close s)
          handle ex => (ByteSource.close s; raise ex)
        end)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "protobuf-bomb-bound",
      checks = [
        ("31bit-tags-and-wiretypes", test31BitTagsAndWireTypes),
        ("depth-nesting-and-limits", testDepthNestingAndLimits),
        ("huge-length-delimited-and-streaming", testHugeLengthDelimitedBombs)
      ]
    }
end

val () = ProtobufBombBound.main ()
