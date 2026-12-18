(* Internal schema-driven ITU-T X.696 Basic & Canonical Octet Encoding Rules (OER / COER). *)
structure Asn1CodecOer =
struct
  structure P = Asn1Schema
  structure T = Asn1CodecTypes

  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1

  fun fail (code, msg) = T.codecFail (Asn1Pos.Oer, code, msg)

  (* ---- OER Length Determinant (X.696 section 8.6) ---- *)

  fun writeLen (buf, len) =
    if len < 0 then fail ("E_OER_LEN", "negative OER length")
    else if len < 128 then ByteBuf.pushIntByte (buf, len)
    else
      let
        val octs = Asn1Util.encodeIntInfUnsigned (IntInf.fromInt len)
        val n = Word8Vector.length octs
      in
        ByteBuf.pushByte (buf, Word8.orb (0wx80, Word8.fromInt n));
        ByteBuf.pushBytes (buf, octs)
      end

  fun readLen (canonical, maxLenOpt, bv, posRef) =
    let
      val n = Word8Vector.length bv
      val p = !posRef
      val () = if p >= n then fail ("E_OER_EOF", "unexpected EOF reading OER length") else ()
      val b0 = Word8Vector.sub (bv, p)
      val () = posRef := p + 1
      val len =
        if Word8.andb (b0, 0wx80) = 0wx00 then Word8.toInt b0
        else
          let
            val nOcts = Word8.toInt (Word8.andb (b0, 0wx7F))
            val () =
              if nOcts = 0 orelse nOcts > 8 then
                fail ("E_OER_LEN", "invalid OER long length octet count")
              else if p + 1 + nOcts > n then
                fail ("E_OER_EOF", "truncated OER long length")
              else ()
            val sl = Asn1Util.sliceBytes (bv, p + 1, nOcts)
            val () = posRef := p + 1 + nOcts
            val () =
              if canonical andalso Word8Vector.sub (sl, 0) = 0wx00 then
                fail ("E_COER_LEN", "non-minimal COER long length")
              else ()
            val v = Asn1Util.decodeIntInfUnsigned sl
            val () =
              if canonical andalso IntInf.< (v, IntInf.fromInt 128) then
                fail ("E_COER_LEN", "COER length < 128 encoded in long form")
              else if IntInf.> (v, IntInf.fromInt 1073741823) then
                T.codecFail (Asn1Pos.Limit, "E_MAX_LENGTH", "OER length exceeds supported limit")
              else ()
          in IntInf.toInt v end
      val () =
        case maxLenOpt of
            SOME lim => if len > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_LENGTH", "OER length exceeds maxLengthBytes") else ()
          | NONE => ()
    in len end

  (* OER quantity field for SEQUENCE OF / SET OF (X.696 section 17.2). *)
  fun writeQuantity (buf, count) =
    let
      val octs = Asn1Util.encodeIntInfUnsigned (IntInf.fromInt count)
    in
      writeLen (buf, Word8Vector.length octs);
      ByteBuf.pushBytes (buf, octs)
    end

  fun readQuantity (canonical, maxChildrenOpt, bv, posRef) =
    let
      val qLen = readLen (canonical, SOME 8, bv, posRef)
      val p = !posRef
      val () =
        if qLen = 0 orelse p + qLen > Word8Vector.length bv then
          fail ("E_OER_QTY", "truncated or zero-length OER quantity")
        else ()
      val sl = Asn1Util.sliceBytes (bv, p, qLen)
      val () = posRef := p + qLen
      val () =
        if canonical andalso qLen > 1 andalso Word8Vector.sub (sl, 0) = 0wx00 then
          fail ("E_COER_QTY", "non-minimal COER quantity")
        else ()
      val v = Asn1Util.decodeIntInfUnsigned sl
      val () =
        if IntInf.> (v, IntInf.fromInt 1073741823) then
          T.codecFail (Asn1Pos.Limit, "E_MAX_CHILDREN", "OER quantity overflow")
        else ()
      val cnt = IntInf.toInt v
      val () =
        case maxChildrenOpt of
            SOME lim => if cnt > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_CHILDREN", "OER collection count exceeds maxChildren") else ()
          | NONE => ()
    in cnt end

  (* ---- OER Fixed-Width Integer Classification (X.696 section 10) ---- *)

  datatype int_kind =
      UnsignedFixed of int (* 1, 2, 4, or 8 octets *)
    | SignedFixed of int   (* 1, 2, 4, or 8 octets *)
    | UnsignedVar
    | SignedVar

  val u8Max = IntInf.fromInt 255
  val u16Max = IntInf.fromInt 65535
  val u32Max = IntInf.- (IntInf.<< (one, 0w32), one)
  val u64Max = IntInf.- (IntInf.<< (one, 0w64), one)
  val s8Min = IntInf.fromInt ~128
  val s8Max = IntInf.fromInt 127
  val s16Min = IntInf.fromInt ~32768
  val s16Max = IntInf.fromInt 32767
  val s32Min = IntInf.~ (IntInf.<< (one, 0w31))
  val s32Max = IntInf.- (IntInf.<< (one, 0w31), one)
  val s64Min = IntInf.~ (IntInf.<< (one, 0w63))
  val s64Max = IntInf.- (IntInf.<< (one, 0w63), one)

  fun classifyInt (schema, ty) : int_kind =
    let val b = Asn1Schema.effectiveBounds (schema, ty)
    in
      if #extensible b then SignedVar
      else
        case (#lower b, #upper b) of
            (SOME lo, SOME hi) =>
              if IntInf.>= (lo, zero) then
                if IntInf.<= (hi, u8Max) then UnsignedFixed 1
                else if IntInf.<= (hi, u16Max) then UnsignedFixed 2
                else if IntInf.<= (hi, u32Max) then UnsignedFixed 4
                else if IntInf.<= (hi, u64Max) then UnsignedFixed 8
                else UnsignedVar
              else
                if IntInf.>= (lo, s8Min) andalso IntInf.<= (hi, s8Max) then SignedFixed 1
                else if IntInf.>= (lo, s16Min) andalso IntInf.<= (hi, s16Max) then SignedFixed 2
                else if IntInf.>= (lo, s32Min) andalso IntInf.<= (hi, s32Max) then SignedFixed 4
                else if IntInf.>= (lo, s64Min) andalso IntInf.<= (hi, s64Max) then SignedFixed 8
                else SignedVar
          | (SOME lo, NONE) => if IntInf.>= (lo, zero) then UnsignedVar else SignedVar
          | _ => SignedVar
    end

  fun writeFixedUnsigned (buf, k, width) =
    let
      val () = if IntInf.< (k, zero) then fail ("E_OER_INT_NEG", "negative value for unsigned OER integer") else ()
      val arr = Word8Array.array (width, 0wx00)
      fun fill i v =
        if i < 0 then ()
        else
          let val (q, r) = IntInf.quotRem (v, IntInf.fromInt 256)
          in Word8Array.update (arr, i, Word8.fromInt (IntInf.toInt r)); fill (i - 1) q end
      val () = fill (width - 1) k
    in
      ByteBuf.pushBytes (buf, Word8Array.vector arr)
    end

  fun writeFixedSigned (buf, k, width) =
    let
      val base = IntInf.<< (one, Word.fromInt (width * 8))
      val u = if IntInf.< (k, zero) then IntInf.+ (base, k) else k
    in
      writeFixedUnsigned (buf, u, width)
    end

  fun fixedSizeOpt (schema, ty) =
    let val b = Asn1Schema.effectiveBounds (schema, ty)
    in
      case (#lower b, #upper b, #extensible b) of
          (SOME lo, SOME hi, false) => if lo = hi then SOME (IntInf.toInt lo) else NONE
        | _ => NONE
    end

  (* OER CHOICE tag prefix (X.696 section 20). *)
  fun writeOerTag (buf, tg : Asn1Tag.tag) =
    let
      val clsBits =
        case #tagClass tg of
            Asn1Tag.Universal => 0wx00
          | Asn1Tag.Application => 0wx40
          | Asn1Tag.Context => 0wx80
          | Asn1Tag.Private => 0wxC0
      val num = #number tg
    in
      if IntInf.< (num, IntInf.fromInt 63) then
        ByteBuf.pushByte (buf, Word8.orb (clsBits, Word8.fromInt (IntInf.toInt num)))
      else
        let
          val () = ByteBuf.pushByte (buf, Word8.orb (clsBits, 0wx3F))
          fun split k acc =
            let
              val (q, r) = IntInf.quotRem (k, IntInf.fromInt 128)
              val w = Word8.fromInt (IntInf.toInt r)
              val acc' = if null acc then [w] else Word8.orb (0wx80, w) :: acc
            in if q = zero then acc' else split q acc' end
        in
          List.app (fn w => ByteBuf.pushByte (buf, w)) (split num [])
        end
    end

  fun readOerTag (bv, posRef) : Asn1Tag.tag =
    let
      val n = Word8Vector.length bv
      val p = !posRef
      val () = if p >= n then fail ("E_OER_EOF", "unexpected EOF reading OER CHOICE tag") else ()
      val b0 = Word8Vector.sub (bv, p)
      val () = posRef := p + 1
      val cls =
        case Word8.toInt (Word8.>> (b0, 0w6)) of
            0 => Asn1Tag.Universal | 1 => Asn1Tag.Application
          | 2 => Asn1Tag.Context | _ => Asn1Tag.Private
      val low = Word8.toInt (Word8.andb (b0, 0wx3F))
    in
      if low < 63 then {tagClass = cls, constructed = false, number = IntInf.fromInt low}
      else
        let
          fun lp acc octs =
            let val i = !posRef
            in
              if i >= n then fail ("E_OER_EOF", "truncated OER long CHOICE tag")
              else if octs > 16 then fail ("E_OER_TAG", "OER CHOICE tag too large")
              else
                let
                  val b = Word8Vector.sub (bv, i)
                  val () = posRef := i + 1
                  val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 128),
                                       IntInf.fromInt (Word8.toInt (Word8.andb (b, 0wx7F))))
                in
                  if Word8.andb (b, 0wx80) <> 0wx00 then lp acc' (octs + 1)
                  else {tagClass = cls, constructed = false, number = acc'}
                end
            end
        in lp zero 0 end
    end

  (* ---- OER / COER Encoder ---- *)

  fun encodeInto (canonical, schema, ty, v, buf) =
    let
      val ty0 = T.derefType (schema, ty)
      val base = T.stripConstraints (schema, ty0)
    in
      case base of
          P.TTagged {inner, ...} => encodeInto (canonical, schema, inner, v, buf)
        | P.TBoolean =>
            (case v of T.VBool b => ByteBuf.pushByte (buf, if b then 0wxFF else 0wx00)
                     | _ => fail ("E_OER_TYPE", "expected VBool"))
        | P.TInteger _ =>
            (case v of
                 T.VInt k =>
                   (case classifyInt (schema, ty0) of
                        UnsignedFixed w => writeFixedUnsigned (buf, k, w)
                      | SignedFixed w => writeFixedSigned (buf, k, w)
                      | UnsignedVar =>
                          let val octs = Asn1Util.encodeIntInfUnsigned k
                          in writeLen (buf, Word8Vector.length octs); ByteBuf.pushBytes (buf, octs) end
                      | SignedVar =>
                          let val octs = Asn1Util.encodeIntInfTwos k
                          in writeLen (buf, Word8Vector.length octs); ByteBuf.pushBytes (buf, octs) end)
               | _ => fail ("E_OER_TYPE", "expected VInt"))
        | P.TEnumerated _ =>
            (case v of
                 T.VEnum {value, ...} =>
                   if IntInf.>= (value, zero) andalso IntInf.<= (value, IntInf.fromInt 127) then
                     ByteBuf.pushIntByte (buf, IntInf.toInt value)
                   else
                     let val octs = Asn1Util.encodeIntInfTwos value
                     in
                       ByteBuf.pushByte (buf, Word8.orb (0wx80, Word8.fromInt (Word8Vector.length octs)));
                       ByteBuf.pushBytes (buf, octs)
                     end
               | _ => fail ("E_OER_TYPE", "expected VEnum"))
        | P.TBitString _ =>
            (case v of
                 T.VBitString bs =>
                   (case fixedSizeOpt (schema, ty0) of
                        SOME _ => ByteBuf.pushBytes (buf, #bytes bs)
                      | NONE =>
                          let
                            val raw = #bytes bs
                            val len = Word8Vector.length raw + 1
                          in
                            writeLen (buf, len);
                            ByteBuf.pushIntByte (buf, #unusedBits bs);
                            ByteBuf.pushBytes (buf, raw)
                          end)
               | _ => fail ("E_OER_TYPE", "expected VBitString"))
        | P.TOctetString =>
            (case v of
                 T.VOctetString bv =>
                   (case fixedSizeOpt (schema, ty0) of
                        SOME n =>
                          if Word8Vector.length bv = n then ByteBuf.pushBytes (buf, bv)
                          else fail ("E_OER_SIZE", "OCTET STRING does not match fixed SIZE")
                      | NONE => (writeLen (buf, Word8Vector.length bv); ByteBuf.pushBytes (buf, bv)))
               | _ => fail ("E_OER_TYPE", "expected VOctetString"))
        | P.TNull => ()
        | P.TOid =>
            (case v of
                 T.VOid o' =>
                   let val c = Asn1Oid.encodeContent o'
                   in writeLen (buf, Word8Vector.length c); ByteBuf.pushBytes (buf, c) end
               | _ => fail ("E_OER_TYPE", "expected VOid"))
        | P.TRelOid =>
            (case v of
                 T.VRelOid r =>
                   let val c = Asn1Oid.encodeRelContent r
                   in writeLen (buf, Word8Vector.length c); ByteBuf.pushBytes (buf, c) end
               | _ => fail ("E_OER_TYPE", "expected VRelOid"))
        | P.TReal =>
            (case v of
                 T.VReal r =>
                   let val c = case Asn1.toTlv Asn1Config.der (Asn1.Real r) of
                                   Asn1.TlvPrimitive {bytes, ...} => bytes
                                 | _ => Word8Vector.fromList []
                   in writeLen (buf, Word8Vector.length c); ByteBuf.pushBytes (buf, c) end
               | _ => fail ("E_OER_TYPE", "expected VReal"))
        | P.TString tg =>
            let
              val raw =
                case v of
                    T.VString s =>
                      if Asn1Tag.sameIdentity (tg, Asn1Tag.bmpStringTag) then Asn1Strings.encodeBmp (s, Asn1Pos.emptySpan)
                      else if Asn1Tag.sameIdentity (tg, Asn1Tag.universalStringTag) then Asn1Strings.encodeUniversal (s, Asn1Pos.emptySpan)
                      else Byte.stringToBytes s
                  | T.VRawString bv => bv
                  | _ => fail ("E_OER_TYPE", "expected string typed_value")
              val isFixed =
                case fixedSizeOpt (schema, ty0) of
                    SOME _ => not (Asn1Tag.sameIdentity (tg, Asn1Tag.utf8StringTag))
                  | NONE => false
            in
              if isFixed then ByteBuf.pushBytes (buf, raw)
              else (writeLen (buf, Word8Vector.length raw); ByteBuf.pushBytes (buf, raw))
            end
        | P.TUtcTime =>
            (case v of T.VUtcTime u =>
               let val b = Byte.stringToBytes (Asn1Time.formatUtcTimeDer u)
               in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end
                     | _ => fail ("E_OER_TYPE", "expected VUtcTime"))
        | P.TGeneralizedTime =>
            (case v of T.VGeneralizedTime g =>
               let val b = Byte.stringToBytes (Asn1Time.formatGeneralizedTimeDer g)
               in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end
                     | _ => fail ("E_OER_TYPE", "expected VGeneralizedTime"))
        | P.TDate => (case v of T.VDate d => let val b = Byte.stringToBytes (Asn1Time.formatDate d) in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end | _ => fail ("E_OER_TYPE", "expected VDate"))
        | P.TTimeOfDay => (case v of T.VTimeOfDay t => let val b = Byte.stringToBytes (Asn1Time.formatTimeOfDay t) in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end | _ => fail ("E_OER_TYPE", "expected VTimeOfDay"))
        | P.TDateTime => (case v of T.VDateTime p => let val b = Byte.stringToBytes (Asn1Time.formatDateTime p) in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end | _ => fail ("E_OER_TYPE", "expected VDateTime"))
        | P.TDuration => (case v of T.VDuration d => let val b = Byte.stringToBytes (Asn1Time.formatDuration d) in writeLen (buf, Word8Vector.length b); ByteBuf.pushBytes (buf, b) end | _ => fail ("E_OER_TYPE", "expected VDuration"))
        | P.TSequence {components, extensible} =>
            (case v of
                 T.VSequence {fields, unknownExtensions} =>
                   encodeSeqOrSet (canonical, schema, false, components, extensible, fields, unknownExtensions, buf)
               | _ => fail ("E_OER_TYPE", "expected VSequence"))
        | P.TSet {components, extensible} =>
            (case v of
                 T.VSet {fields, unknownExtensions} =>
                   encodeSeqOrSet (canonical, schema, true, components, extensible, fields, unknownExtensions, buf)
               | _ => fail ("E_OER_TYPE", "expected VSet"))
        | P.TSequenceOf {elemType, ...} =>
            (case v of
                 T.VSequenceOf xs =>
                   (writeQuantity (buf, length xs);
                    List.app (fn x => encodeInto (canonical, schema, elemType, x, buf)) xs)
               | _ => fail ("E_OER_TYPE", "expected VSequenceOf"))
        | P.TSetOf {elemType, ...} =>
            (case v of
                 T.VSetOf xs =>
                   let
                     val encodedElems = List.map (fn x =>
                       let val eb = ByteBuf.new 16
                       in encodeInto (canonical, schema, elemType, x, eb); ByteBuf.toVector eb end) xs
                     val ordered =
                       if canonical then ListSort.sort Asn1Util.compareBytes encodedElems
                       else encodedElems
                   in
                     writeQuantity (buf, length ordered);
                     List.app (fn bv => ByteBuf.pushBytes (buf, bv)) ordered
                   end
               | _ => fail ("E_OER_TYPE", "expected VSetOf"))
        | P.TChoice {alternatives, ...} =>
            (case v of
                 T.VChoice {alternative, value} =>
                   (case List.find (fn a => #name a = alternative) alternatives of
                        NONE => fail ("E_OER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'")
                      | SOME a =>
                          let val tg = T.canonicalTagOf (schema, #typ a)
                          in
                            writeOerTag (buf, tg);
                            if isSome (#extensionGroup a) then
                              let val eb = ByteBuf.new 32
                              in
                                encodeInto (canonical, schema, #typ a, value, eb);
                                let val raw = ByteBuf.toVector eb
                                in writeLen (buf, Word8Vector.length raw); ByteBuf.pushBytes (buf, raw) end
                              end
                            else encodeInto (canonical, schema, #typ a, value, buf)
                          end)
               | _ => fail ("E_OER_TYPE", "expected VChoice"))
        | _ =>
            (case v of
                 T.VOpen {raw, ...} => (writeLen (buf, Word8Vector.length raw); ByteBuf.pushBytes (buf, raw))
               | _ => fail ("E_OER_TYPE", "expected VOpen"))
    end

  and encodeSeqOrSet (canonical, schema, isSet, components, extensible, fields, unknownExtensions, buf) =
    let
      val rootComps0 = List.filter (fn c => not (isSome (#extensionGroup c))) components
      val rootComps =
        if isSet then
          ListSort.sort (fn (a, b) =>
            Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                      T.canonicalTagOf (schema, #typ b))) rootComps0
        else rootComps0
      val extComps = List.filter (fn c => isSome (#extensionGroup c)) components
      fun lookupPresent (c : P.component) =
        case List.find (fn (nm, _) => nm = #name c) fields of
            NONE => NONE
          | SOME (_, fv) =>
              let
                val omit =
                  canonical andalso
                  (case #defaultVal c of
                       SOME dv => T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv))
                     | NONE => false)
              in if omit then NONE else SOME fv end
      val extEncoded =
        List.map (fn c =>
          case lookupPresent c of
              NONE => NONE
            | SOME fv =>
                let val eb = ByteBuf.new 32
                in encodeInto (canonical, schema, #typ c, fv, eb); SOME (ByteBuf.toVector eb) end) extComps
        @ List.map SOME unknownExtensions
      val hasAnyExt = List.exists isSome extEncoded
      val optBits =
        List.mapPartial (fn c =>
          if #optional c orelse isSome (#defaultVal c) then SOME (isSome (lookupPresent c))
          else NONE) rootComps
      val preambleBits = (if extensible then [hasAnyExt] else []) @ optBits
      fun writeBitmap bits =
        if null bits then ()
        else
          let
            val nBits = length bits
            val nBytes = (nBits + 7) div 8
            val arr = Word8Array.array (nBytes, 0wx00)
            fun fill _ [] = ()
              | fill i (b :: rest) =
                  (if b then
                     let val bi = i div 8
                         val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
                     in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
                   else ();
                   fill (i + 1) rest)
            val () = fill 0 bits
          in ByteBuf.pushBytes (buf, Word8Array.vector arr) end
      val () = writeBitmap preambleBits
      val () =
        List.app (fn c =>
          case lookupPresent c of
              SOME fv => encodeInto (canonical, schema, #typ c, fv, buf)
            | NONE =>
                if #optional c orelse isSome (#defaultVal c) then ()
                else fail ("E_OER_MISSING", "missing required component '" ^ #name c ^ "'")) rootComps
      val () =
        if hasAnyExt then
          let
            val extBits = List.map isSome extEncoded
            val nb = length extBits
            val nBytes = (nb + 7) div 8
            val unused = nBytes * 8 - nb
            val arr = Word8Array.array (nBytes, 0wx00)
            fun fill _ [] = ()
              | fill i (b :: rest) =
                  (if b then
                     let val bi = i div 8
                         val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
                     in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
                   else ();
                   fill (i + 1) rest)
            val () = fill 0 extBits
          in
            writeLen (buf, nBytes + 1);
            ByteBuf.pushIntByte (buf, unused);
            ByteBuf.pushBytes (buf, Word8Array.vector arr);
            List.app (fn SOME raw => (writeLen (buf, Word8Vector.length raw); ByteBuf.pushBytes (buf, raw))
                       | NONE => ()) extEncoded
          end
        else ()
    in () end

  (* ---- OER / COER Decoder ---- *)

  fun takeBytes (bv, posRef, k) =
    let
      val p = !posRef
      val () = if k < 0 orelse p + k > Word8Vector.length bv then fail ("E_OER_EOF", "truncated OER payload") else ()
      val () = posRef := p + k
    in Asn1Util.sliceBytes (bv, p, k) end

  fun decodeFrom (cfg, canonical, schema, ty, bv, posRef, depth) : T.typed_value =
    let
      val () =
        case #maxDepth (Asn1Config.limitsOf cfg) of
            SOME lim => if depth > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_DEPTH", "OER nesting depth exceeded") else ()
          | NONE => ()
      val maxLen = #maxLengthBytes (Asn1Config.limitsOf cfg)
      val maxCh = #maxChildren (Asn1Config.limitsOf cfg)
      val ty0 = T.derefType (schema, ty)
      val base = T.stripConstraints (schema, ty0)
    in
      case base of
          P.TTagged {inner, ...} => decodeFrom (cfg, canonical, schema, inner, bv, posRef, depth)
        | P.TBoolean =>
            let val b = Word8Vector.sub (takeBytes (bv, posRef, 1), 0)
            in
              if b = 0wx00 then T.VBool false
              else if b = 0wxFF then T.VBool true
              else if canonical then fail ("E_COER_BOOL", "COER BOOLEAN TRUE must be 0xFF")
              else T.VBool true
            end
        | P.TInteger _ =>
            (case classifyInt (schema, ty0) of
                 UnsignedFixed w => T.VInt (Asn1Util.decodeIntInfUnsigned (takeBytes (bv, posRef, w)))
               | SignedFixed w => T.VInt (Asn1Util.decodeIntInfTwosRaw (takeBytes (bv, posRef, w)))
               | UnsignedVar =>
                   let val l = readLen (canonical, maxLen, bv, posRef)
                       val sl = takeBytes (bv, posRef, l)
                       val () = if l = 0 then fail ("E_OER_INT", "empty OER integer") else ()
                   in T.VInt (Asn1Util.decodeIntInfUnsigned sl) end
               | SignedVar =>
                   let val l = readLen (canonical, maxLen, bv, posRef)
                       val sl = takeBytes (bv, posRef, l)
                   in T.VInt (Asn1Util.decodeIntInfTwos (sl, Asn1Pos.emptySpan)) end)
        | P.TEnumerated {root, extensions, ...} =>
            let
              val b0 = Word8Vector.sub (takeBytes (bv, posRef, 1), 0)
              val k =
                if Word8.andb (b0, 0wx80) = 0wx00 then IntInf.fromInt (Word8.toInt b0)
                else
                  let val nOcts = Word8.toInt (Word8.andb (b0, 0wx7F))
                      val sl = takeBytes (bv, posRef, nOcts)
                  in Asn1Util.decodeIntInfTwos (sl, Asn1Pos.emptySpan) end
              val nm = Option.map #name (List.find (fn n => #value n = k) (root @ extensions))
            in T.VEnum {name = nm, value = k} end
        | P.TBitString _ =>
            (case fixedSizeOpt (schema, ty0) of
                 SOME bits =>
                   let val nBytes = (bits + 7) div 8
                       val unused = nBytes * 8 - bits
                       val raw = takeBytes (bv, posRef, nBytes)
                   in T.VBitString {bytes = raw, unusedBits = unused} end
               | NONE =>
                   let
                     val len = readLen (canonical, maxLen, bv, posRef)
                     val () = if len = 0 then fail ("E_OER_BITSTR", "empty variable OER BIT STRING") else ()
                     val unused = Word8.toInt (Word8Vector.sub (takeBytes (bv, posRef, 1), 0))
                     val () = if unused > 7 then fail ("E_OER_BITSTR", "invalid OER BIT STRING unusedBits") else ()
                     val raw = takeBytes (bv, posRef, len - 1)
                   in T.VBitString {bytes = raw, unusedBits = unused} end)
        | P.TOctetString =>
            (case fixedSizeOpt (schema, ty0) of
                 SOME n => T.VOctetString (takeBytes (bv, posRef, n))
               | NONE => T.VOctetString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))))
        | P.TNull => T.VNull
        | P.TOid =>
            let val sl = takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
            in T.VOid (Asn1Oid.decodeContentWith cfg sl) end
        | P.TRelOid =>
            let val sl = takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
            in T.VRelOid (Asn1Oid.decodeRelContentWith cfg sl) end
        | P.TReal =>
            let val sl = takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
            in
              case Asn1.fromTlv cfg (Asn1.TlvPrimitive {tag = Asn1Tag.realTag, bytes = sl}) of
                  Asn1.Real r => T.VReal r
                | _ => fail ("E_OER_REAL", "invalid REAL content")
            end
        | P.TString tg =>
            let
              val raw =
                case fixedSizeOpt (schema, ty0) of
                    SOME n =>
                      if Asn1Tag.sameIdentity (tg, Asn1Tag.utf8StringTag) then
                        takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
                      else if Asn1Tag.sameIdentity (tg, Asn1Tag.bmpStringTag) then takeBytes (bv, posRef, n * 2)
                      else if Asn1Tag.sameIdentity (tg, Asn1Tag.universalStringTag) then takeBytes (bv, posRef, n * 4)
                      else takeBytes (bv, posRef, n)
                  | NONE => takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
            in
              if Asn1Tag.sameIdentity (tg, Asn1Tag.bmpStringTag) then T.VString (Asn1Strings.decodeBmp (raw, Asn1Pos.emptySpan))
              else if Asn1Tag.sameIdentity (tg, Asn1Tag.universalStringTag) then T.VString (Asn1Strings.decodeUniversal (raw, Asn1Pos.emptySpan))
              else T.VString (Byte.bytesToString raw)
            end
        | P.TUtcTime =>
            T.VUtcTime (Asn1Time.parseUtcTime cfg (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TGeneralizedTime =>
            T.VGeneralizedTime (Asn1Time.parseGeneralizedTime cfg (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TDate => T.VDate (Asn1Time.parseDate (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TTimeOfDay => T.VTimeOfDay (Asn1Time.parseTimeOfDay (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TDateTime => T.VDateTime (Asn1Time.parseDateTime (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TDuration => T.VDuration (Asn1Time.parseDuration (Byte.bytesToString (takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef)))))
        | P.TSequence {components, extensible} =>
            let val (flds, exts) = decodeSeqOrSet (cfg, canonical, schema, false, components, extensible, bv, posRef, depth)
            in T.VSequence {fields = flds, unknownExtensions = exts} end
        | P.TSet {components, extensible} =>
            let val (flds, exts) = decodeSeqOrSet (cfg, canonical, schema, true, components, extensible, bv, posRef, depth)
            in T.VSet {fields = flds, unknownExtensions = exts} end
        | P.TSequenceOf {elemType, ...} =>
            let
              val cnt = readQuantity (canonical, maxCh, bv, posRef)
              fun lp 0 acc = T.VSequenceOf (List.rev acc)
                | lp k acc = lp (k - 1) (decodeFrom (cfg, canonical, schema, elemType, bv, posRef, depth + 1) :: acc)
            in lp cnt [] end
        | P.TSetOf {elemType, ...} =>
            let
              val cnt = readQuantity (canonical, maxCh, bv, posRef)
              fun lp 0 acc = T.VSetOf (List.rev acc)
                | lp k acc = lp (k - 1) (decodeFrom (cfg, canonical, schema, elemType, bv, posRef, depth + 1) :: acc)
            in lp cnt [] end
        | P.TChoice {alternatives, ...} =>
            let val tg = readOerTag (bv, posRef)
            in
              case List.find (fn a => T.tagMatchesExpected (schema, #typ a, tg)) alternatives of
                  NONE => fail ("E_OER_CHOICE", "unknown OER CHOICE tag " ^ Asn1Tag.toString tg)
                | SOME a =>
                    if isSome (#extensionGroup a) then
                      let
                        val extLen = readLen (canonical, maxLen, bv, posRef)
                        val extRaw = takeBytes (bv, posRef, extLen)
                        val subPos = ref 0
                      in T.VChoice {alternative = #name a,
                                    value = decodeFrom (cfg, canonical, schema, #typ a, extRaw, subPos, depth + 1)} end
                    else
                      T.VChoice {alternative = #name a,
                                 value = decodeFrom (cfg, canonical, schema, #typ a, bv, posRef, depth + 1)}
            end
        | _ =>
            let val sl = takeBytes (bv, posRef, readLen (canonical, maxLen, bv, posRef))
            in T.VOpen {resolved = NONE, raw = sl} end
    end

  and decodeSeqOrSet (cfg, canonical, schema, isSet, components, extensible, bv, posRef, depth) =
    let
      val maxLen = #maxLengthBytes (Asn1Config.limitsOf cfg)
      val rootComps0 = List.filter (fn c => not (isSome (#extensionGroup c))) components
      val rootComps =
        if isSet then
          ListSort.sort (fn (a, b) =>
            Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                      T.canonicalTagOf (schema, #typ b))) rootComps0
        else rootComps0
      val extComps = List.filter (fn c => isSome (#extensionGroup c)) components
      val optCount = length (List.filter (fn c => #optional c orelse isSome (#defaultVal c)) rootComps)
      val totalBits = (if extensible then 1 else 0) + optCount
      val preBytes = if totalBits = 0 then Word8Vector.fromList [] else takeBytes (bv, posRef, (totalBits + 7) div 8)
      fun preBit i =
        let val b = Word8Vector.sub (preBytes, i div 8)
        in Word8.andb (Word8.>> (b, Word.fromInt (7 - (i mod 8))), 0wx01) <> 0wx00 end
      val extPresent = extensible andalso preBit 0
      val bitIdx = ref (if extensible then 1 else 0)
      fun readRoots ([], accRev) = List.rev accRev
        | readRoots (c :: cs, accRev) =
            if #optional c orelse isSome (#defaultVal c) then
              let
                val present = preBit (!bitIdx)
                val () = bitIdx := !bitIdx + 1
              in
                if present then
                  let val fv = decodeFrom (cfg, canonical, schema, #typ c, bv, posRef, depth + 1)
                  in readRoots (cs, (#name c, fv) :: accRev) end
                else
                  case #defaultVal c of
                      SOME dv => readRoots (cs, (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: accRev)
                    | NONE => readRoots (cs, accRev)
              end
            else
              let val fv = decodeFrom (cfg, canonical, schema, #typ c, bv, posRef, depth + 1)
              in readRoots (cs, (#name c, fv) :: accRev) end
      val rootFields = readRoots (rootComps, [])
      val (extFields, unkExts) =
        if not extPresent then ([], [])
        else
          let
            val bmLen = readLen (canonical, maxLen, bv, posRef)
            val () = if bmLen = 0 then fail ("E_OER_EXT", "empty OER extension bitmap") else ()
            val unused = Word8.toInt (Word8Vector.sub (takeBytes (bv, posRef, 1), 0))
            val bmBytes = takeBytes (bv, posRef, bmLen - 1)
            val nBits = (bmLen - 1) * 8 - unused
            fun extBit i =
              let val b = Word8Vector.sub (bmBytes, i div 8)
              in Word8.andb (Word8.>> (b, Word.fromInt (7 - (i mod 8))), 0wx01) <> 0wx00 end
            fun readExts (i, comps, fRev, uRev) =
              if i >= nBits then (List.rev fRev, List.rev uRev)
              else if not (extBit i) then
                readExts (i + 1, case comps of [] => [] | _ :: cs => cs, fRev, uRev)
              else
                let
                  val rawLen = readLen (canonical, maxLen, bv, posRef)
                  val raw = takeBytes (bv, posRef, rawLen)
                in
                  case comps of
                      c :: cs =>
                        let val subPos = ref 0
                            val fv = decodeFrom (cfg, canonical, schema, #typ c, raw, subPos, depth + 1)
                        in readExts (i + 1, cs, (#name c, fv) :: fRev, uRev) end
                    | [] => readExts (i + 1, [], fRev, raw :: uRev)
                end
          in readExts (0, extComps, [], []) end
    in
      (rootFields @ extFields, unkExts)
    end

  fun encode (canonical, target as {schema, ...} : T.target, v) =
    let
      val buf = ByteBuf.new 64
      val () = encodeInto (canonical, schema, T.lookupRoot target, v, buf)
    in ByteBuf.toVector buf end

  fun decode (cfg, canonical, target as {schema, ...} : T.target, bytes) =
    let
      val posRef = ref 0
      val v = decodeFrom (cfg, canonical, schema, T.lookupRoot target, bytes, posRef, 0)
      val () =
        if Asn1Config.trailingOf cfg = Asn1Config.RejectTrailing andalso !posRef <> Word8Vector.length bytes then
          fail ("E_OER_TRAILING", "trailing bytes after OER value")
        else ()
    in v end
end
