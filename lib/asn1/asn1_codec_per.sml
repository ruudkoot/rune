(* Internal schema-driven ITU-T X.691 Packed Encoding Rules (UPER, CUPER,
   APER, CAPER) with PER-visible constraints, FROM alphabet remapping,
   extension additions, and 16K/32K/48K/64K fragmentation. *)
structure Asn1CodecPer =
struct
  structure P = Asn1Schema
  structure T = Asn1CodecTypes

  structure B =
  struct
    val zeroInf = IntInf.fromInt 0
    val oneInf = IntInf.fromInt 1
    val mask24 = IntInf.fromInt 16777215
    val maxSmallRange = IntInf.fromInt 1073741823
    val mask24Table = Vector.tabulate (25, fn n => IntInf.- (IntInf.<< (oneInf, Word.fromInt n), oneInf))

    fun perFail (code, msg, byteOff, bitOff) =
      raise Asn1Pos.Asn1Error {
        category = Asn1Pos.Per, code = code, message = msg,
        span = Asn1Pos.bitSpan (NONE, byteOff, bitOff), context = NONE
      }

    type writer = {
      buf : ByteBuf.t,
      acc : Word32.word ref,
      cnt : int ref
    }

    fun newWriter cap : writer =
      {buf = ByteBuf.new cap, acc = ref 0w0, cnt = ref 0}

    fun writeBit ({buf, acc, cnt} : writer, b : bool) : unit =
      let
        val a = Word32.orb (Word32.<< (!acc, 0w1), if b then 0w1 else 0w0)
        val c = !cnt + 1
      in
        if c = 8 then
          (ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt a));
           acc := 0w0;
           cnt := 0)
        else
          (acc := a; cnt := c)
      end

    fun writeBitsWord32 ({buf, acc, cnt} : writer, nBits : int, v : Word32.word) : unit =
      if nBits <= 0 then ()
      else
        let
          val mask = Word32.- (Word32.<< (0w1, Word.fromInt nBits), 0w1)
          val masked = Word32.andb (v, mask)
          val a0 = Word32.orb (Word32.<< (!acc, Word.fromInt nBits), masked)
          val c0 = !cnt + nBits
          fun flush (a, c) =
            if c >= 8 then
              let
                val c' = c - 8
                val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (a, Word.fromInt c'), 0wxFF)))
              in
                ByteBuf.pushByte (buf, b);
                flush (a, c')
              end
            else
              let
                val remMask = if c = 0 then 0w0 else Word32.- (Word32.<< (0w1, Word.fromInt c), 0w1)
              in
                acc := Word32.andb (a, remMask);
                cnt := c
              end
        in
          flush (a0, c0)
        end

    fun writeBitsIntInf (w : writer, v : IntInf.int, nBits : int) : unit =
      if nBits <= 0 then ()
      else if nBits <= 24 then
        let
          val mask = Vector.sub (mask24Table, nBits)
          val low = IntInf.toInt (IntInf.andb (v, mask))
        in
          writeBitsWord32 (w, nBits, Word32.fromInt low)
        end
      else
        let
          val hiBits = nBits - 24
          val hiVal = IntInf.~>> (v, 0w24)
          val loVal = IntInf.toInt (IntInf.andb (v, mask24))
        in
          writeBitsIntInf (w, hiVal, hiBits);
          writeBitsWord32 (w, 24, Word32.fromInt loVal)
        end

    fun writeBitsInt (w : writer, v : int, nBits : int) : unit =
      if nBits <= 0 then ()
      else if nBits <= 24 andalso v >= 0 then writeBitsWord32 (w, nBits, Word32.fromInt v)
      else writeBitsIntInf (w, IntInf.fromInt v, nBits)

    fun alignWrite ({buf, acc, cnt} : writer) : unit =
      let val c = !cnt
      in
        if c = 0 then ()
        else
          let val b = Word8.fromInt (Word32.toInt (Word32.<< (!acc, Word.fromInt (8 - c))))
          in
            ByteBuf.pushByte (buf, b);
            acc := 0w0;
            cnt := 0
          end
      end

    fun writeBytes ({buf, acc, cnt} : writer, bv : Word8Vector.vector) : unit =
      let val c = !cnt
      in
        if c = 0 then ByteBuf.pushBytes (buf, bv)
        else
          let
            val sh = Word.fromInt c
            val remMask = Word32.- (Word32.<< (0w1, sh), 0w1)
            val n = Word8Vector.length bv
            fun lp (i, a) =
              if i >= n then acc := a
              else
                let
                  val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (bv, i)))
                  val a' = Word32.orb (Word32.<< (a, 0w8), b)
                  val out = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (a', sh), 0wxFF)))
                in
                  ByteBuf.pushByte (buf, out);
                  lp (i + 1, Word32.andb (a', remMask))
                end
          in
            lp (0, !acc)
          end
      end

    fun finishWriter (w : writer) =
      let
        val () = alignWrite w
        val v = ByteBuf.toVector (#buf w)
      in
        (* ITU-T X.691 section 10.1.3: empty outer PDU is padded to one zero octet. *)
        if Word8Vector.length v = 0 then Word8Vector.fromList [0wx00]
        else v
      end

    fun finishInnerWriter (w : writer) =
      (alignWrite w; ByteBuf.toVector (#buf w))

    type reader = {
      vec : Word8Vector.vector,
      len : int,
      bytePos : int ref,
      acc : Word32.word ref,
      cnt : int ref
    }

    fun newReader bv : reader =
      {vec = bv, len = Word8Vector.length bv, bytePos = ref 0, acc = ref 0w0, cnt = ref 0}

    fun bitPos (r : reader) = !(#bytePos r) * 8 - !(#cnt r)
    fun remainingBits (r : reader) = (#len r - !(#bytePos r)) * 8 + !(#cnt r)

    fun readBit ({vec, len, bytePos, acc, cnt} : reader) : bool =
      let val c = !cnt
      in
        if c = 0 then
          let val bp = !bytePos
          in
            if bp >= len then
              perFail ("E_PER_EOF", "unexpected end of PER bit stream", bp, 0)
            else
              let val b = Word8.toInt (Word8Vector.sub (vec, bp))
              in
                bytePos := bp + 1;
                acc := Word32.fromInt (b mod 128);
                cnt := 7;
                b >= 128
              end
          end
        else
          let
            val c' = c - 1
            val a = !acc
            val res =
              if c' = 0 then (acc := 0w0; Word32.andb (a, 0w1) <> 0w0)
              else
                let
                  val remMask = Word32.- (Word32.<< (0w1, Word.fromInt c'), 0w1)
                  val bit = Word32.andb (Word32.>> (a, Word.fromInt c'), 0w1) <> 0w0
                in
                  acc := Word32.andb (a, remMask);
                  bit
                end
          in
            cnt := c';
            res
          end
      end

    fun readBitsWord32 (r as {vec, len, bytePos, acc, cnt} : reader, nBits : int) : Word32.word =
      if nBits <= 0 then 0w0
      else if (len - !bytePos) * 8 + !cnt < nBits then
        let val p = bitPos r
        in perFail ("E_PER_EOF", "truncated PER bit stream", p div 8, p mod 8) end
      else
        let
          fun refill (a, c, bp) =
            if c >= nBits then (a, c, bp)
            else
              let val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (vec, bp)))
              in refill (Word32.orb (Word32.<< (a, 0w8), b), c + 8, bp + 1) end
          val (a, c, bp) = refill (!acc, !cnt, !bytePos)
          val c' = c - nBits
          val mask = Word32.- (Word32.<< (0w1, Word.fromInt nBits), 0w1)
          val res = Word32.andb (if c' = 0 then a else Word32.>> (a, Word.fromInt c'), mask)
          val remMask = if c' = 0 then 0w0 else Word32.- (Word32.<< (0w1, Word.fromInt c'), 0w1)
        in
          bytePos := bp;
          acc := Word32.andb (a, remMask);
          cnt := c';
          res
        end

    fun readBitsIntInf (r : reader, nBits : int) : IntInf.int =
      if nBits <= 0 then zeroInf
      else if nBits <= 24 then IntInf.fromInt (Word32.toInt (readBitsWord32 (r, nBits)))
      else
        let
          fun loop k acc =
            if k <= 0 then acc
            else
              let
                val chunk = Int.min (24, k)
                val w = readBitsWord32 (r, chunk)
                val b = IntInf.fromInt (Word32.toInt w)
              in
                loop (k - chunk) (IntInf.+ (IntInf.<< (acc, Word.fromInt chunk), b))
              end
        in
          loop nBits zeroInf
        end

    fun readBitsInt (r : reader, nBits) =
      if nBits <= 0 then 0
      else if nBits <= 24 then Word32.toInt (readBitsWord32 (r, nBits))
      else IntInf.toInt (readBitsIntInf (r, nBits))

    fun alignRead (canonical : bool, r as {acc, cnt, ...} : reader) =
      let val c = !cnt
      in
        if c = 0 then ()
        else
          let val pad = !acc
          in
            if canonical andalso pad <> 0w0 then
              let val p = bitPos r
              in perFail ("E_CPER_PAD", "non-zero canonical PER alignment padding bits", p div 8, p mod 8) end
            else
              (acc := 0w0; cnt := 0)
          end
      end

    fun readBytes (r as {vec, len, bytePos, acc, cnt} : reader, nBytes : int) =
      if nBytes < 0 then
        let val p = bitPos r
        in perFail ("E_PER_LEN", "negative PER byte read", p div 8, p mod 8) end
      else if nBytes = 0 then Word8Vector.fromList []
      else if nBytes > ((len - !bytePos) * 8 + !cnt) div 8 then
        let val p = bitPos r
        in perFail ("E_PER_EOF", "truncated PER octet sequence", p div 8, p mod 8) end
      else if !cnt = 0 then
        let val bp = !bytePos
        in
          bytePos := bp + nBytes;
          Asn1Util.sliceBytes (vec, bp, nBytes)
        end
      else
        let
          val bp0 = !bytePos
          val sh = Word.fromInt (!cnt)
          val remMask = Word32.- (Word32.<< (0w1, sh), 0w1)
          val arr = Word8Array.array (nBytes, 0w0)
          fun lp (i, a) =
            if i >= nBytes then (bytePos := bp0 + nBytes; acc := a; Word8Array.vector arr)
            else
              let
                val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (vec, bp0 + i)))
                val a' = Word32.orb (Word32.<< (a, 0w8), b)
                val out = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (a', sh), 0wxFF)))
              in
                Word8Array.update (arr, i, out);
                lp (i + 1, Word32.andb (a', remMask))
              end
        in
          lp (0, !acc)
        end

    fun bitsForRange (range : IntInf.int) : int =
      if IntInf.<= (range, oneInf) then 0
      else if IntInf.<= (range, maxSmallRange) then
        let
          val m = IntInf.toInt range - 1
          fun lp k acc = if k = 0 then acc else lp (k div 2) (acc + 1)
        in lp m 0 end
      else
        let
          val m = IntInf.- (range, oneInf)
          fun lp k acc =
            if k = zeroInf then acc
            else lp (IntInf.~>> (k, 0w1)) (acc + 1)
        in lp m 0 end

    fun octetsForUnsigned (maxVal : IntInf.int) : int =
      if IntInf.<= (maxVal, zeroInf) then 1
      else
        let
          fun lp k acc =
            if k = zeroInf then acc
            else lp (IntInf.~>> (k, 0w8)) (acc + 1)
        in lp maxVal 0 end
  end

  type per_mode = {aligned : bool, canonical : bool}

  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val c64 = IntInf.fromInt 64
  val c128 = IntInf.fromInt 128
  val c256 = IntInf.fromInt 256
  val c16384 = IntInf.fromInt 16384
  val c65536 = IntInf.fromInt 65536

  fun fail (code, msg) = T.codecFail (Asn1Pos.Per, code, msg)

  (* ---- Constrained, Semi-Constrained, Unconstrained & Normally-Small Whole Numbers ---- *)

  fun writeConstrainedWhole ({aligned, ...} : per_mode, w, v : IntInf.int, lo : IntInf.int, hi : IntInf.int) =
    let
      val () =
        if IntInf.< (v, lo) orelse IntInf.> (v, hi) then
          fail ("E_PER_RANGE", "integer value outside PER constrained bounds")
        else ()
      val range = IntInf.+ (IntInf.- (hi, lo), one)
      val delta = IntInf.- (v, lo)
    in
      if range = one then ()
      else if not aligned then
        B.writeBitsIntInf (w, delta, B.bitsForRange range)
      else if IntInf.< (range, c256) then
        B.writeBitsIntInf (w, delta, B.bitsForRange range)
      else if range = c256 then
        (B.alignWrite w; B.writeBitsIntInf (w, delta, 8))
      else if IntInf.<= (range, c65536) then
        (B.alignWrite w; B.writeBitsIntInf (w, delta, 16))
      else
        let
          val maxOcts = B.octetsForUnsigned (IntInf.- (range, one))
          val octs = Asn1Util.encodeIntInfUnsigned delta
          val nOcts = Word8Vector.length octs
        in
          writeConstrainedWhole ({aligned = aligned, canonical = false}, w,
                                 IntInf.fromInt nOcts, one, IntInf.fromInt maxOcts);
          B.alignWrite w;
          B.writeBytes (w, octs)
        end
    end

  fun readConstrainedWhole ({aligned, canonical} : per_mode, r, lo : IntInf.int, hi : IntInf.int) : IntInf.int =
    let
      val range = IntInf.+ (IntInf.- (hi, lo), one)
      val delta =
        if range = one then zero
        else if not aligned then
          B.readBitsIntInf (r, B.bitsForRange range)
        else if IntInf.< (range, c256) then
          B.readBitsIntInf (r, B.bitsForRange range)
        else if range = c256 then
          (B.alignRead (canonical, r); B.readBitsIntInf (r, 8))
        else if IntInf.<= (range, c65536) then
          (B.alignRead (canonical, r); B.readBitsIntInf (r, 16))
        else
          let
            val maxOcts = B.octetsForUnsigned (IntInf.- (range, one))
            val nOcts = IntInf.toInt (readConstrainedWhole ({aligned = aligned, canonical = canonical},
                                                            r, one, IntInf.fromInt maxOcts))
            val () = B.alignRead (canonical, r)
            val octs = B.readBytes (r, nOcts)
          in Asn1Util.decodeIntInfUnsigned octs end
      val v = IntInf.+ (lo, delta)
      val () =
        if IntInf.> (v, hi) then fail ("E_PER_RANGE", "decoded PER integer exceeds upper bound")
        else ()
    in v end

  fun writeUnconstrainedLenHeader ({aligned, ...} : per_mode, w, n : int) =
    let val () = if aligned then B.alignWrite w else ()
    in
      if n < 128 then
        (B.writeBit (w, false); B.writeBitsInt (w, n, 7))
      else if n < 16384 then
        (B.writeBit (w, true); B.writeBit (w, false); B.writeBitsInt (w, n, 14))
      else
        fail ("E_PER_LEN_FRAG", "length >= 16384 must use PER fragmentation")
    end

  (* Returns `(count, isFragmented)`. *)
  fun readUnconstrainedLenHeader ({aligned, canonical} : per_mode, r) : int * bool =
    let
      val () = if aligned then B.alignRead (canonical, r) else ()
    in
      if not (B.readBit r) then (B.readBitsInt (r, 7), false)
      else if not (B.readBit r) then (B.readBitsInt (r, 14), false)
      else
        let
          val mult = B.readBitsInt (r, 6)
        in
          if mult < 1 orelse mult > 4 then
            fail ("E_PER_FRAG_MULT", "invalid PER fragmentation multiplier (expected 1..4)")
          else (mult * 16384, true)
        end
    end

  fun writeSemiConstrainedWhole (mode as {aligned, ...}, w, v : IntInf.int, lo : IntInf.int) =
    let
      val () = if IntInf.< (v, lo) then fail ("E_PER_RANGE", "integer below semi-constrained lower bound") else ()
      val octs = Asn1Util.encodeIntInfUnsigned (IntInf.- (v, lo))
    in
      writeUnconstrainedLenHeader (mode, w, Word8Vector.length octs);
      if aligned then B.alignWrite w else ();
      B.writeBytes (w, octs)
    end

  fun readSemiConstrainedWhole (mode as {aligned, canonical}, r, lo : IntInf.int) =
    let
      val (len, isFrag) = readUnconstrainedLenHeader (mode, r)
      val () = if isFrag orelse len = 0 then fail ("E_PER_INT", "invalid semi-constrained integer length") else ()
      val () = if aligned then B.alignRead (canonical, r) else ()
      val octs = B.readBytes (r, len)
    in IntInf.+ (lo, Asn1Util.decodeIntInfUnsigned octs) end

  fun writeUnconstrainedWhole (mode as {aligned, ...}, w, v : IntInf.int) =
    let val octs = Asn1Util.encodeIntInfTwos v
    in
      writeUnconstrainedLenHeader (mode, w, Word8Vector.length octs);
      if aligned then B.alignWrite w else ();
      B.writeBytes (w, octs)
    end

  fun readUnconstrainedWhole (mode as {aligned, canonical}, r) =
    let
      val (len, isFrag) = readUnconstrainedLenHeader (mode, r)
      val () = if isFrag orelse len = 0 then fail ("E_PER_INT", "invalid unconstrained integer length") else ()
      val () = if aligned then B.alignRead (canonical, r) else ()
      val octs = B.readBytes (r, len)
    in Asn1Util.decodeIntInfTwos (octs, Asn1Pos.emptySpan) end

  (* ITU-T X.691 section 11.6: Normally small non-negative whole number. *)
  fun writeNormallySmall (mode, w, v : IntInf.int) =
    if IntInf.< (v, zero) then fail ("E_PER_SMALL", "negative normally-small whole number")
    else if IntInf.< (v, c64) then
      (B.writeBit (w, false); B.writeBitsIntInf (w, v, 6))
    else
      (B.writeBit (w, true); writeSemiConstrainedWhole (mode, w, v, zero))

  fun readNormallySmall (mode, r) : IntInf.int =
    if not (B.readBit r) then B.readBitsIntInf (r, 6)
    else readSemiConstrainedWhole (mode, r, zero)

  (* ---- Fragmented Octets & Open Types (X.691 section 11.9.3.8) ---- *)

  fun writeFragmentedOctets (mode as {aligned, ...}, w, bv : Word8Vector.vector) =
    let
      val total = Word8Vector.length bv
      fun loop off =
        let val rem = total - off
        in
          if rem < 16384 then
            (writeUnconstrainedLenHeader (mode, w, rem);
             if aligned andalso rem > 0 then B.alignWrite w else ();
             if rem > 0 then B.writeBytes (w, Asn1Util.sliceBytes (bv, off, rem)) else ())
          else
            let
              val m = Int.min (4, rem div 16384)
              val chunkLen = m * 16384
              val () = if aligned then B.alignWrite w else ()
              val () = (B.writeBit (w, true); B.writeBit (w, true); B.writeBitsInt (w, m, 6))
              val () = if aligned then B.alignWrite w else ()
              val () = B.writeBytes (w, Asn1Util.sliceBytes (bv, off, chunkLen))
            in loop (off + chunkLen) end
        end
    in loop 0 end

  fun readFragmentedOctets (cfg, mode as {aligned, canonical}, r) =
    let
      val maxFrags = #maxFragments (Asn1Config.limitsOf cfg)
      val maxLen = #maxLengthBytes (Asn1Config.limitsOf cfg)
      fun loop (accRev, totalBytes, frags) =
        let
          val () =
            case maxFrags of
                SOME lim => if frags > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_FRAGMENTS", "PER fragments exceed maxFragments") else ()
              | NONE => ()
          val (len, isFrag) = readUnconstrainedLenHeader (mode, r)
          val total' = totalBytes + len
          val () =
            case maxLen of
                SOME lim => if total' > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_LENGTH", "PER fragmented octet length exceeds maxLengthBytes") else ()
              | NONE => ()
          val () = if aligned andalso len > 0 then B.alignRead (canonical, r) else ()
          val chunk = if len > 0 then B.readBytes (r, len) else Word8Vector.fromList []
        in
          if isFrag then loop (chunk :: accRev, total', frags + 1)
          else Word8Vector.concat (List.rev (chunk :: accRev))
        end
    in loop ([], 0, 0) end

  fun writeOpenType (mode, w, raw : Word8Vector.vector) =
    let val bv = if Word8Vector.length raw = 0 then Word8Vector.fromList [0wx00] else raw
    in writeFragmentedOctets (mode, w, bv) end

  fun readOpenType (cfg, mode, r) = readFragmentedOctets (cfg, mode, r)

  (* ---- Known-Multiplier Character Strings & Alphabet Remapping (X.691 section 30) ---- *)

  val numericChars = [32, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57]
  val printableChars =
    let
      fun range (a, b) = if a > b then [] else a :: range (a + 1, b)
    in
      ListSort.sortUnique Int.compare
        ([32, 39, 40, 41, 43, 44, 45, 46, 47, 58, 61, 63]
         @ range (48, 57) @ range (65, 90) @ range (97, 122))
    end

  fun baseAlphabetInfo (tg : Asn1Tag.tag) : (int list option * int * bool) =
    (* (sorted base codepoints or NONE if contiguous range, bitsPerChar, isKnownMultiplier) *)
    if Asn1Tag.sameIdentity (tg, Asn1Tag.numericStringTag) then
      (SOME numericChars, 4, true)
    else if Asn1Tag.sameIdentity (tg, Asn1Tag.printableStringTag) then
      (SOME printableChars, 7, true)
    else if Asn1Tag.sameIdentity (tg, Asn1Tag.visibleStringTag) then
      (NONE, 7, true)
    else if Asn1Tag.sameIdentity (tg, Asn1Tag.ia5StringTag) then
      (NONE, 7, true)
    else if Asn1Tag.sameIdentity (tg, Asn1Tag.bmpStringTag) then
      (NONE, 16, true)
    else if Asn1Tag.sameIdentity (tg, Asn1Tag.universalStringTag) then
      (NONE, 32, true)
    else (NONE, 8, false)

  fun nextPow2 b =
    if b <= 1 then 1 else if b <= 2 then 2 else if b <= 4 then 4
    else if b <= 8 then 8 else if b <= 16 then 16 else 32

  fun knownMultParams (aligned, schema, ty, tg) =
    let
      val (baseOpt, baseBits, isKM) = baseAlphabetInfo tg
      val fromOpt = T.effectivePermittedAlphabet (schema, ty)
      val effAlph =
        case fromOpt of
            SOME cs => SOME cs
          | NONE => baseOpt
      val rawBits =
        case effAlph of
            SOME cs => B.bitsForRange (IntInf.fromInt (length cs))
          | NONE => baseBits
      val b = if aligned then nextPow2 rawBits else rawBits
      (* X.691 section 30.5.3: use raw code point if max char fits in b bits and no FROM restriction narrows below it *)
      val useTable =
        case effAlph of
            NONE => false
          | SOME cs =>
              let val maxCp = List.foldl Int.max 0 cs
                  val limit = IntInf.<< (one, Word.fromInt b)
              in IntInf.>= (IntInf.fromInt maxCp, limit) end
    in
      (isKM, effAlph, b, useTable)
    end

  fun findIndexInSorted (x, xs) =
    let
      fun lp _ [] = NONE
        | lp i (y :: ys) = if x = y then SOME i else lp (i + 1) ys
    in lp 0 xs end

  (* ---- PER Encoder ---- *)

  fun encodeInto (mode as {aligned, canonical}, schema, ty, v, w) =
    let
      val ty0 = T.derefType (schema, ty)
      val base = T.stripConstraints (schema, ty0)
    in
      case base of
          P.TTagged {inner, ...} => encodeInto (mode, schema, inner, v, w)
        | P.TBoolean => (case v of T.VBool b => B.writeBit (w, b) | _ => fail ("E_PER_TYPE", "expected VBool"))
        | P.TNull => ()
        | P.TInteger _ =>
            (case v of
                 T.VInt k =>
                   let val b = Asn1Schema.effectiveBounds (schema, ty0)
                   in
                     if #extensible b then
                       let
                         val inRoot =
                           (case #lower b of SOME lo => IntInf.>= (k, lo) | NONE => true)
                           andalso (case #upper b of SOME hi => IntInf.<= (k, hi) | NONE => true)
                       in
                         B.writeBit (w, not inRoot);
                         if inRoot then
                           (case (#lower b, #upper b) of
                                (SOME lo, SOME hi) => writeConstrainedWhole (mode, w, k, lo, hi)
                              | (SOME lo, NONE) => writeSemiConstrainedWhole (mode, w, k, lo)
                              | _ => writeUnconstrainedWhole (mode, w, k))
                         else writeUnconstrainedWhole (mode, w, k)
                       end
                     else
                       case (#lower b, #upper b) of
                           (SOME lo, SOME hi) => writeConstrainedWhole (mode, w, k, lo, hi)
                         | (SOME lo, NONE) => writeSemiConstrainedWhole (mode, w, k, lo)
                         | _ => writeUnconstrainedWhole (mode, w, k)
                   end
               | _ => fail ("E_PER_TYPE", "expected VInt"))
        | P.TEnumerated {root, extensible, extensions} =>
            (case v of
                 T.VEnum {value, ...} =>
                   let
                     val sortedRoot = ListSort.sort (fn (a, b) => IntInf.compare (#value a, #value b)) root
                     fun findIdx _ [] = NONE
                       | findIdx i (n :: ns) = if #value n = value then SOME i else findIdx (i + 1) ns
                   in
                     case findIdx 0 sortedRoot of
                         SOME idx =>
                           (if extensible then B.writeBit (w, false) else ();
                            writeConstrainedWhole (mode, w, IntInf.fromInt idx, zero, IntInf.fromInt (length sortedRoot - 1)))
                       | NONE =>
                           if not extensible then fail ("E_PER_ENUM", "ENUMERATED value outside root")
                           else
                             (case findIdx 0 extensions of
                                  SOME eIdx =>
                                    (B.writeBit (w, true);
                                     writeNormallySmall (mode, w, IntInf.fromInt eIdx))
                                | NONE => fail ("E_PER_ENUM", "unknown ENUMERATED extension value"))
                   end
               | _ => fail ("E_PER_TYPE", "expected VEnum"))
        | P.TBitString _ =>
            (case v of
                 T.VBitString bs =>
                   let
                     val nb = Asn1.bitLength bs
                     val b = Asn1Schema.effectiveBounds (schema, ty0)
                     fun writeBitsOf () =
                       let fun lp i = if i >= nb then () else (B.writeBit (w, Asn1.getBit (bs, i)); lp (i + 1))
                       in lp 0 end
                     val inRoot =
                       not (#extensible b) orelse
                       ((case #lower b of SOME lo => IntInf.>= (IntInf.fromInt nb, lo) | NONE => true)
                        andalso (case #upper b of SOME hi => IntInf.<= (IntInf.fromInt nb, hi) | NONE => true))
                     val () = if #extensible b then B.writeBit (w, not inRoot) else ()
                   in
                     if inRoot then
                       case (#lower b, #upper b) of
                           (SOME lo, SOME hi) =>
                             if lo = hi andalso IntInf.< (hi, c65536) then
                               (if aligned andalso IntInf.> (hi, IntInf.fromInt 16) then B.alignWrite w else ();
                                writeBitsOf ())
                             else if IntInf.< (hi, c65536) then
                               (writeConstrainedWhole (mode, w, IntInf.fromInt nb, lo, hi);
                                if aligned andalso nb > 0 then B.alignWrite w else ();
                                writeBitsOf ())
                             else writeFragmentedBits (mode, w, bs)
                         | _ => writeFragmentedBits (mode, w, bs)
                     else writeFragmentedBits (mode, w, bs)
                   end
               | _ => fail ("E_PER_TYPE", "expected VBitString"))
        | P.TOctetString =>
            (case v of
                 T.VOctetString bv =>
                   let
                     val n = Word8Vector.length bv
                     val b = Asn1Schema.effectiveBounds (schema, ty0)
                     val inRoot =
                       not (#extensible b) orelse
                       ((case #lower b of SOME lo => IntInf.>= (IntInf.fromInt n, lo) | NONE => true)
                        andalso (case #upper b of SOME hi => IntInf.<= (IntInf.fromInt n, hi) | NONE => true))
                     val () = if #extensible b then B.writeBit (w, not inRoot) else ()
                   in
                     if inRoot then
                       case (#lower b, #upper b) of
                           (SOME lo, SOME hi) =>
                             if lo = hi andalso IntInf.< (hi, c65536) then
                               (if aligned andalso n > 2 then B.alignWrite w else ();
                                B.writeBytes (w, bv))
                             else if IntInf.< (hi, c65536) then
                               (writeConstrainedWhole (mode, w, IntInf.fromInt n, lo, hi);
                                if aligned andalso n > 0 then B.alignWrite w else ();
                                B.writeBytes (w, bv))
                             else writeFragmentedOctets (mode, w, bv)
                         | _ => writeFragmentedOctets (mode, w, bv)
                     else writeFragmentedOctets (mode, w, bv)
                   end
               | _ => fail ("E_PER_TYPE", "expected VOctetString"))
        | P.TOid =>
            (case v of T.VOid o' => writeFragmentedOctets (mode, w, Asn1Oid.encodeContent o')
                     | _ => fail ("E_PER_TYPE", "expected VOid"))
        | P.TRelOid =>
            (case v of T.VRelOid r => writeFragmentedOctets (mode, w, Asn1Oid.encodeRelContent r)
                     | _ => fail ("E_PER_TYPE", "expected VRelOid"))
        | P.TReal =>
            (case v of
                 T.VReal r =>
                   let val c = case Asn1.toTlv Asn1Config.der (Asn1.Real r) of
                                   Asn1.TlvPrimitive {bytes, ...} => bytes
                                 | _ => Word8Vector.fromList []
                   in writeFragmentedOctets (mode, w, c) end
               | _ => fail ("E_PER_TYPE", "expected VReal"))
        | P.TString tg =>
            let
              val (isKM, alphOpt, bpc, useTable) = knownMultParams (aligned, schema, ty0, tg)
            in
              if not isKM then
                let val raw = case v of T.VString s => Byte.stringToBytes s
                                      | T.VRawString bv => bv
                                      | _ => fail ("E_PER_TYPE", "expected string")
                in writeFragmentedOctets (mode, w, raw) end
              else
                let
                  val s = case v of T.VString s => s | _ => fail ("E_PER_TYPE", "expected VString")
                  val cps = Utf8.explode s
                  val n = length cps
                  val b = Asn1Schema.effectiveBounds (schema, ty0)
                  val inRoot =
                    not (#extensible b) orelse
                    ((case #lower b of SOME lo => IntInf.>= (IntInf.fromInt n, lo) | NONE => true)
                     andalso (case #upper b of SOME hi => IntInf.<= (IntInf.fromInt n, hi) | NONE => true))
                  val () = if #extensible b then B.writeBit (w, not inRoot) else ()
                  fun emitChars () =
                    List.app (fn cp =>
                      if useTable then
                        case alphOpt of
                            SOME cs =>
                              (case findIndexInSorted (cp, cs) of
                                   SOME idx => B.writeBitsInt (w, idx, bpc)
                                 | NONE => fail ("E_PER_CHAR", "character outside PER permitted alphabet"))
                          | NONE => B.writeBitsInt (w, cp, bpc)
                      else B.writeBitsInt (w, cp, bpc)) cps
                in
                  if inRoot then
                    case (#lower b, #upper b) of
                        (SOME lo, SOME hi) =>
                          if lo = hi andalso IntInf.< (hi, c65536) then
                            (if aligned andalso IntInf.toInt hi * bpc >= 16 then B.alignWrite w else ();
                             emitChars ())
                          else if IntInf.< (hi, c65536) then
                            (writeConstrainedWhole (mode, w, IntInf.fromInt n, lo, hi);
                             if aligned andalso IntInf.toInt hi * bpc >= 16 then B.alignWrite w else ();
                             emitChars ())
                          else (writeUnconstrainedLenHeader (mode, w, n);
                                if aligned andalso n > 0 then B.alignWrite w else ();
                                emitChars ())
                      | _ =>
                          (writeUnconstrainedLenHeader (mode, w, n);
                           if aligned andalso n > 0 then B.alignWrite w else ();
                           emitChars ())
                  else
                    (writeUnconstrainedLenHeader (mode, w, n);
                     if aligned andalso n > 0 then B.alignWrite w else ();
                     emitChars ())
                end
            end
        | P.TUtcTime =>
            (case v of T.VUtcTime u => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatUtcTimeDer u))
                     | _ => fail ("E_PER_TYPE", "expected VUtcTime"))
        | P.TGeneralizedTime =>
            (case v of T.VGeneralizedTime g => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatGeneralizedTimeDer g))
                     | _ => fail ("E_PER_TYPE", "expected VGeneralizedTime"))
        | P.TDate => (case v of T.VDate d => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatDate d)) | _ => fail ("E_PER_TYPE", "expected VDate"))
        | P.TTimeOfDay => (case v of T.VTimeOfDay t => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatTimeOfDay t)) | _ => fail ("E_PER_TYPE", "expected VTimeOfDay"))
        | P.TDateTime => (case v of T.VDateTime p => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatDateTime p)) | _ => fail ("E_PER_TYPE", "expected VDateTime"))
        | P.TDuration => (case v of T.VDuration d => writeFragmentedOctets (mode, w, Byte.stringToBytes (Asn1Time.formatDuration d)) | _ => fail ("E_PER_TYPE", "expected VDuration"))
        | P.TSequence {components, extensible} =>
            (case v of T.VSequence {fields, unknownExtensions} =>
               encodeSeqOrSet (mode, schema, false, components, extensible, fields, unknownExtensions, w)
                     | _ => fail ("E_PER_TYPE", "expected VSequence"))
        | P.TSet {components, extensible} =>
            (case v of T.VSet {fields, unknownExtensions} =>
               encodeSeqOrSet (mode, schema, true, components, extensible, fields, unknownExtensions, w)
                     | _ => fail ("E_PER_TYPE", "expected VSet"))
        | P.TSequenceOf {elemType, ...} =>
            (case v of T.VSequenceOf xs => encodeListOf (mode, schema, ty0, elemType, false, xs, w)
                     | _ => fail ("E_PER_TYPE", "expected VSequenceOf"))
        | P.TSetOf {elemType, ...} =>
            (case v of T.VSetOf xs => encodeListOf (mode, schema, ty0, elemType, canonical, xs, w)
                     | _ => fail ("E_PER_TYPE", "expected VSetOf"))
        | P.TChoice {alternatives, extensible} =>
            (case v of
                 T.VChoice {alternative, value} =>
                   let
                     val rootAlts0 = List.filter (fn a => not (isSome (#extensionGroup a))) alternatives
                     val rootAlts = ListSort.sort (fn (a, b) =>
                       Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                                 T.canonicalTagOf (schema, #typ b))) rootAlts0
                     val extAlts = List.filter (fn a => isSome (#extensionGroup a)) alternatives
                     fun findAlt _ [] = NONE
                       | findAlt i (a :: rest) = if #name a = alternative then SOME (i, a) else findAlt (i + 1) rest
                   in
                     case findAlt 0 rootAlts of
                         SOME (idx, a) =>
                           (if extensible then B.writeBit (w, false) else ();
                            if length rootAlts > 1 then
                              writeConstrainedWhole (mode, w, IntInf.fromInt idx, zero, IntInf.fromInt (length rootAlts - 1))
                            else ();
                            encodeInto (mode, schema, #typ a, value, w))
                       | NONE =>
                           if not extensible then fail ("E_PER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'")
                           else
                             (case findAlt 0 extAlts of
                                  SOME (eIdx, a) =>
                                    let
                                      val () = B.writeBit (w, true)
                                      val () = writeNormallySmall (mode, w, IntInf.fromInt eIdx)
                                      val subW = B.newWriter 32
                                      val () = encodeInto (mode, schema, #typ a, value, subW)
                                      val raw = B.finishWriter subW
                                    in writeOpenType (mode, w, raw) end
                                | NONE => fail ("E_PER_CHOICE", "unknown CHOICE extension '" ^ alternative ^ "'"))
                   end
               | _ => fail ("E_PER_TYPE", "expected VChoice"))
        | _ =>
            (case v of T.VOpen {raw, ...} => writeOpenType (mode, w, raw)
                     | _ => fail ("E_PER_TYPE", "expected VOpen"))
    end

  and writeFragmentedBits (mode as {aligned, ...}, w, bs : Asn1.bit_string) =
    let
      val total = Asn1.bitLength bs
      fun emitSlice (off, cnt) =
        let fun lp i = if i >= cnt then () else (B.writeBit (w, Asn1.getBit (bs, off + i)); lp (i + 1))
        in lp 0 end
      fun loop off =
        let val rem = total - off
        in
          if rem < 16384 then
            (writeUnconstrainedLenHeader (mode, w, rem);
             if aligned andalso rem > 0 then B.alignWrite w else ();
             emitSlice (off, rem))
          else
            let
              val m = Int.min (4, rem div 16384)
              val chunkBits = m * 16384
              val () = if aligned then B.alignWrite w else ()
              val () = (B.writeBit (w, true); B.writeBit (w, true); B.writeBitsInt (w, m, 6))
              val () = if aligned then B.alignWrite w else ()
              val () = emitSlice (off, chunkBits)
            in loop (off + chunkBits) end
        end
    in loop 0 end

  and encodeSeqOrSet (mode as {canonical, ...}, schema, isSet, components, extensible, fields, unknownExtensions, w) =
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
                let val sw = B.newWriter 32
                in encodeInto (mode, schema, #typ c, fv, sw); SOME (B.finishWriter sw) end) extComps
        @ List.map SOME unknownExtensions
      val hasExt = List.exists isSome extEncoded
      val () = if extensible then B.writeBit (w, hasExt) else ()
      val () =
        List.app (fn c =>
          if #optional c orelse isSome (#defaultVal c) then
            B.writeBit (w, isSome (lookupPresent c))
          else ()) rootComps
      val () =
        List.app (fn c =>
          case lookupPresent c of
              SOME fv => encodeInto (mode, schema, #typ c, fv, w)
            | NONE =>
                if #optional c orelse isSome (#defaultVal c) then ()
                else fail ("E_PER_MISSING", "missing required component '" ^ #name c ^ "'")) rootComps
      val () =
        if hasExt then
          let
            val nExt = length extEncoded
            val () = writeNormallySmall (mode, w, IntInf.fromInt (nExt - 1))
            val () = List.app (fn optRaw => B.writeBit (w, isSome optRaw)) extEncoded
            val () = List.app (fn SOME raw => writeOpenType (mode, w, raw) | NONE => ()) extEncoded
          in () end
        else ()
    in () end

  and encodeListOf (mode, schema, ty0, elemType, sortCanon, xs, w) =
    let
      val items =
        if sortCanon then
          let
            val pairs = List.map (fn x =>
              let val sw = B.newWriter 16
              in encodeInto (mode, schema, elemType, x, sw); (x, B.finishInnerWriter sw) end) xs
          in List.map #1 (ListSort.sort (fn ((_, a), (_, b)) => Asn1Util.compareBytes (a, b)) pairs) end
        else xs
      val n = length items
      val b = Asn1Schema.effectiveBounds (schema, ty0)
      val inRoot =
        not (#extensible b) orelse
        ((case #lower b of SOME lo => IntInf.>= (IntInf.fromInt n, lo) | NONE => true)
         andalso (case #upper b of SOME hi => IntInf.<= (IntInf.fromInt n, hi) | NONE => true))
      val () = if #extensible b then B.writeBit (w, not inRoot) else ()
    in
      if inRoot then
        case (#lower b, #upper b) of
            (SOME lo, SOME hi) =>
              if lo = hi andalso IntInf.< (hi, c65536) then
                List.app (fn x => encodeInto (mode, schema, elemType, x, w)) items
              else if IntInf.< (hi, c65536) then
                (writeConstrainedWhole (mode, w, IntInf.fromInt n, lo, hi);
                 List.app (fn x => encodeInto (mode, schema, elemType, x, w)) items)
              else (writeUnconstrainedLenHeader (mode, w, n);
                    List.app (fn x => encodeInto (mode, schema, elemType, x, w)) items)
          | _ =>
              (writeUnconstrainedLenHeader (mode, w, n);
               List.app (fn x => encodeInto (mode, schema, elemType, x, w)) items)
      else
        (writeUnconstrainedLenHeader (mode, w, n);
         List.app (fn x => encodeInto (mode, schema, elemType, x, w)) items)
    end

  (* ---- PER Decoder ---- *)

  fun readBitsAsBitString (r, nb) : Asn1.bit_string =
    let
      val nBytes = (nb + 7) div 8
      val unused = if nb = 0 then 0 else nBytes * 8 - nb
      val arr = Word8Array.array (nBytes, 0wx00)
      fun lp i =
        if i >= nb then ()
        else
          (if B.readBit r then
             let val bi = i div 8
                 val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
             in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
           else ();
           lp (i + 1))
      val () = lp 0
    in {bytes = Word8Array.vector arr, unusedBits = unused} end

  fun readFragmentedBits (cfg, mode as {aligned, canonical}, r) : Asn1.bit_string =
    let
      val maxFrags = #maxFragments (Asn1Config.limitsOf cfg)
      val maxLen = #maxLengthBytes (Asn1Config.limitsOf cfg)
      fun loop (bitsRev, totalBits, frags) =
        let
          val () =
            case maxFrags of
                SOME lim => if frags > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_FRAGMENTS", "PER bit fragments exceed maxFragments") else ()
              | NONE => ()
          val (len, isFrag) = readUnconstrainedLenHeader (mode, r)
          val total' = totalBits + len
          val () =
            case maxLen of
                SOME lim => if total' > lim * 8 then T.codecFail (Asn1Pos.Limit, "E_MAX_LENGTH", "PER bit string exceeds maxLengthBytes") else ()
              | NONE => ()
          val () = if aligned andalso len > 0 then B.alignRead (canonical, r) else ()
          fun grab 0 acc = acc
            | grab k acc = grab (k - 1) (B.readBit r :: acc)
          val bitsRev' = grab len bitsRev
        in
          if isFrag then loop (bitsRev', total', frags + 1)
          else
            let
              val bits = List.rev bitsRev'
            in
              case Asn1Build.bitStringFromBools bits of
                  Asn1.BitString bs => bs
                | _ => {bytes = Word8Vector.fromList [], unusedBits = 0}
            end
        end
    in loop ([], 0, 0) end

  fun decodeFrom (cfg, mode as {aligned, canonical}, schema, ty, r, depth) : T.typed_value =
    let
      val () =
        case #maxDepth (Asn1Config.limitsOf cfg) of
            SOME lim => if depth > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_DEPTH", "PER nesting depth exceeded") else ()
          | NONE => ()
      val ty0 = T.derefType (schema, ty)
      val base = T.stripConstraints (schema, ty0)
    in
      case base of
          P.TTagged {inner, ...} => decodeFrom (cfg, mode, schema, inner, r, depth)
        | P.TBoolean => T.VBool (B.readBit r)
        | P.TNull => T.VNull
        | P.TInteger _ =>
            let val b = Asn1Schema.effectiveBounds (schema, ty0)
            in
              if #extensible b then
                if B.readBit r then T.VInt (readUnconstrainedWhole (mode, r))
                else
                  case (#lower b, #upper b) of
                      (SOME lo, SOME hi) => T.VInt (readConstrainedWhole (mode, r, lo, hi))
                    | (SOME lo, NONE) => T.VInt (readSemiConstrainedWhole (mode, r, lo))
                    | _ => T.VInt (readUnconstrainedWhole (mode, r))
              else
                case (#lower b, #upper b) of
                    (SOME lo, SOME hi) => T.VInt (readConstrainedWhole (mode, r, lo, hi))
                  | (SOME lo, NONE) => T.VInt (readSemiConstrainedWhole (mode, r, lo))
                  | _ => T.VInt (readUnconstrainedWhole (mode, r))
            end
        | P.TEnumerated {root, extensible, extensions} =>
            let
              val sortedRoot = ListSort.sort (fn (a, b) => IntInf.compare (#value a, #value b)) root
              val isExt = extensible andalso B.readBit r
            in
              if not isExt then
                let
                  val idx = IntInf.toInt (readConstrainedWhole (mode, r, zero, IntInf.fromInt (length sortedRoot - 1)))
                  val item = List.nth (sortedRoot, idx)
                in T.VEnum {name = SOME (#name item), value = #value item} end
              else
                let
                  val eIdx = IntInf.toInt (readNormallySmall (mode, r))
                in
                  if eIdx < length extensions then
                    let val item = List.nth (extensions, eIdx)
                    in T.VEnum {name = SOME (#name item), value = #value item} end
                  else T.VEnum {name = NONE, value = IntInf.fromInt eIdx}
                end
            end
        | P.TBitString _ =>
            let
              val b = Asn1Schema.effectiveBounds (schema, ty0)
              val isExt = #extensible b andalso B.readBit r
            in
              if isExt then T.VBitString (readFragmentedBits (cfg, mode, r))
              else
                case (#lower b, #upper b) of
                    (SOME lo, SOME hi) =>
                      if lo = hi andalso IntInf.< (hi, c65536) then
                        let val nb = IntInf.toInt hi
                        in
                          if aligned andalso nb > 16 then B.alignRead (canonical, r) else ();
                          T.VBitString (readBitsAsBitString (r, nb))
                        end
                      else if IntInf.< (hi, c65536) then
                        let val nb = IntInf.toInt (readConstrainedWhole (mode, r, lo, hi))
                        in
                          if aligned andalso nb > 0 then B.alignRead (canonical, r) else ();
                          T.VBitString (readBitsAsBitString (r, nb))
                        end
                      else T.VBitString (readFragmentedBits (cfg, mode, r))
                  | _ => T.VBitString (readFragmentedBits (cfg, mode, r))
            end
        | P.TOctetString =>
            let
              val b = Asn1Schema.effectiveBounds (schema, ty0)
              val isExt = #extensible b andalso B.readBit r
            in
              if isExt then T.VOctetString (readFragmentedOctets (cfg, mode, r))
              else
                case (#lower b, #upper b) of
                    (SOME lo, SOME hi) =>
                      if lo = hi andalso IntInf.< (hi, c65536) then
                        let val n = IntInf.toInt hi
                        in
                          if aligned andalso n > 2 then B.alignRead (canonical, r) else ();
                          T.VOctetString (B.readBytes (r, n))
                        end
                      else if IntInf.< (hi, c65536) then
                        let val n = IntInf.toInt (readConstrainedWhole (mode, r, lo, hi))
                        in
                          if aligned andalso n > 0 then B.alignRead (canonical, r) else ();
                          T.VOctetString (B.readBytes (r, n))
                        end
                      else T.VOctetString (readFragmentedOctets (cfg, mode, r))
                  | _ => T.VOctetString (readFragmentedOctets (cfg, mode, r))
            end
        | P.TOid => T.VOid (Asn1Oid.decodeContentWith cfg (readFragmentedOctets (cfg, mode, r)))
        | P.TRelOid => T.VRelOid (Asn1Oid.decodeRelContentWith cfg (readFragmentedOctets (cfg, mode, r)))
        | P.TReal =>
            let val sl = readFragmentedOctets (cfg, mode, r)
            in
              case Asn1.fromTlv cfg (Asn1.TlvPrimitive {tag = Asn1Tag.realTag, bytes = sl}) of
                  Asn1.Real r' => T.VReal r'
                | _ => fail ("E_PER_REAL", "invalid REAL content")
            end
        | P.TString tg =>
            let val (isKM, alphOpt, bpc, useTable) = knownMultParams (aligned, schema, ty0, tg)
            in
              if not isKM then
                T.VString (Byte.bytesToString (readFragmentedOctets (cfg, mode, r)))
              else
                let
                  val b = Asn1Schema.effectiveBounds (schema, ty0)
                  val isExt = #extensible b andalso B.readBit r
                  fun readChars n =
                    let
                      val buf = CharBuf.new n
                      fun lp 0 = CharBuf.toString buf
                        | lp k =
                            let
                              val raw = B.readBitsInt (r, bpc)
                              val cp =
                                if useTable then
                                  case alphOpt of
                                      SOME cs =>
                                        if raw < length cs then List.nth (cs, raw)
                                        else fail ("E_PER_CHAR", "PER alphabet index out of range")
                                    | NONE => raw
                                else raw
                            in
                              if cp < 128 then CharBuf.pushChar (buf, Char.chr cp)
                              else CharBuf.pushString (buf, Utf8.encode cp);
                              lp (k - 1)
                            end
                    in lp n end
                  val n =
                    if isExt then
                      let val (l, _) = readUnconstrainedLenHeader (mode, r)
                      in if aligned andalso l > 0 then B.alignRead (canonical, r) else (); l end
                    else
                      case (#lower b, #upper b) of
                          (SOME lo, SOME hi) =>
                            if lo = hi andalso IntInf.< (hi, c65536) then
                              (if aligned andalso IntInf.toInt hi * bpc >= 16 then B.alignRead (canonical, r) else ();
                               IntInf.toInt hi)
                            else if IntInf.< (hi, c65536) then
                              let val l = IntInf.toInt (readConstrainedWhole (mode, r, lo, hi))
                              in if aligned andalso IntInf.toInt hi * bpc >= 16 then B.alignRead (canonical, r) else (); l end
                            else
                              let val (l, _) = readUnconstrainedLenHeader (mode, r)
                              in if aligned andalso l > 0 then B.alignRead (canonical, r) else (); l end
                        | _ =>
                            let val (l, _) = readUnconstrainedLenHeader (mode, r)
                            in if aligned andalso l > 0 then B.alignRead (canonical, r) else (); l end
                in T.VString (readChars n) end
            end
        | P.TUtcTime => T.VUtcTime (Asn1Time.parseUtcTime cfg (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TGeneralizedTime => T.VGeneralizedTime (Asn1Time.parseGeneralizedTime cfg (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TDate => T.VDate (Asn1Time.parseDate (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TTimeOfDay => T.VTimeOfDay (Asn1Time.parseTimeOfDay (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TDateTime => T.VDateTime (Asn1Time.parseDateTime (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TDuration => T.VDuration (Asn1Time.parseDuration (Byte.bytesToString (readFragmentedOctets (cfg, mode, r))))
        | P.TSequence {components, extensible} =>
            let val (flds, exts) = decodeSeqOrSet (cfg, mode, schema, false, components, extensible, r, depth)
            in T.VSequence {fields = flds, unknownExtensions = exts} end
        | P.TSet {components, extensible} =>
            let val (flds, exts) = decodeSeqOrSet (cfg, mode, schema, true, components, extensible, r, depth)
            in T.VSet {fields = flds, unknownExtensions = exts} end
        | P.TSequenceOf {elemType, ...} =>
            T.VSequenceOf (decodeListOf (cfg, mode, schema, ty0, elemType, r, depth))
        | P.TSetOf {elemType, ...} =>
            T.VSetOf (decodeListOf (cfg, mode, schema, ty0, elemType, r, depth))
        | P.TChoice {alternatives, extensible} =>
            let
              val rootAlts0 = List.filter (fn a => not (isSome (#extensionGroup a))) alternatives
              val rootAlts = ListSort.sort (fn (a, b) =>
                Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                          T.canonicalTagOf (schema, #typ b))) rootAlts0
              val extAlts = List.filter (fn a => isSome (#extensionGroup a)) alternatives
              val isExt = extensible andalso B.readBit r
            in
              if not isExt then
                let
                  val idx =
                    if length rootAlts <= 1 then 0
                    else IntInf.toInt (readConstrainedWhole (mode, r, zero, IntInf.fromInt (length rootAlts - 1)))
                  val a = List.nth (rootAlts, idx)
                in T.VChoice {alternative = #name a, value = decodeFrom (cfg, mode, schema, #typ a, r, depth + 1)} end
              else
                let
                  val eIdx = IntInf.toInt (readNormallySmall (mode, r))
                  val raw = readOpenType (cfg, mode, r)
                in
                  if eIdx < length extAlts then
                    let
                      val a = List.nth (extAlts, eIdx)
                      val subR = B.newReader raw
                    in T.VChoice {alternative = #name a, value = decodeFrom (cfg, mode, schema, #typ a, subR, depth + 1)} end
                  else fail ("E_PER_CHOICE_EXT", "unknown CHOICE extension index")
                end
            end
        | _ => T.VOpen {resolved = NONE, raw = readOpenType (cfg, mode, r)}
    end

  and decodeSeqOrSet (cfg, mode, schema, isSet, components, extensible, r, depth) =
    let
      val rootComps0 = List.filter (fn c => not (isSome (#extensionGroup c))) components
      val rootComps =
        if isSet then
          ListSort.sort (fn (a, b) =>
            Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                      T.canonicalTagOf (schema, #typ b))) rootComps0
        else rootComps0
      val extComps = List.filter (fn c => isSome (#extensionGroup c)) components
      val hasExt = extensible andalso B.readBit r
      val optMap =
        List.map (fn c =>
          if #optional c orelse isSome (#defaultVal c) then B.readBit r
          else true) rootComps
      fun readRoots ([], _, accRev) = List.rev accRev
        | readRoots (c :: cs, present :: ps, accRev) =
            if present then
              let val fv = decodeFrom (cfg, mode, schema, #typ c, r, depth + 1)
              in readRoots (cs, ps, (#name c, fv) :: accRev) end
            else
              (case #defaultVal c of
                   SOME dv => readRoots (cs, ps, (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: accRev)
                 | NONE => readRoots (cs, ps, accRev))
        | readRoots _ = []
      val rootFields = readRoots (rootComps, optMap, [])
      val (extFields, unkExts) =
        if not hasExt then ([], [])
        else
          let
            val nExt = IntInf.toInt (readNormallySmall (mode, r)) + 1
            fun readFlags 0 acc = List.rev acc
              | readFlags k acc = readFlags (k - 1) (B.readBit r :: acc)
            val flags = readFlags nExt []
            fun readExts ([], _, fRev, uRev) = (List.rev fRev, List.rev uRev)
              | readExts (false :: fs, comps, fRev, uRev) =
                  readExts (fs, case comps of [] => [] | _ :: cs => cs, fRev, uRev)
              | readExts (true :: fs, comps, fRev, uRev) =
                  let val raw = readOpenType (cfg, mode, r)
                  in
                    case comps of
                        c :: cs =>
                          let val subR = B.newReader raw
                              val fv = decodeFrom (cfg, mode, schema, #typ c, subR, depth + 1)
                          in readExts (fs, cs, (#name c, fv) :: fRev, uRev) end
                      | [] => readExts (fs, [], fRev, raw :: uRev)
                  end
          in readExts (flags, extComps, [], []) end
    in (rootFields @ extFields, unkExts) end

  and decodeListOf (cfg, mode, schema, ty0, elemType, r, depth) =
    let
      val maxCh = #maxChildren (Asn1Config.limitsOf cfg)
      val b = Asn1Schema.effectiveBounds (schema, ty0)
      val isExt = #extensible b andalso B.readBit r
      val cnt =
        if isExt then #1 (readUnconstrainedLenHeader (mode, r))
        else
          case (#lower b, #upper b) of
              (SOME lo, SOME hi) =>
                if lo = hi andalso IntInf.< (hi, c65536) then IntInf.toInt hi
                else if IntInf.< (hi, c65536) then IntInf.toInt (readConstrainedWhole (mode, r, lo, hi))
                else #1 (readUnconstrainedLenHeader (mode, r))
            | _ => #1 (readUnconstrainedLenHeader (mode, r))
      val () =
        case maxCh of
            SOME lim => if cnt > lim then T.codecFail (Asn1Pos.Limit, "E_MAX_CHILDREN", "PER list count exceeds maxChildren") else ()
          | NONE => ()
      fun lp 0 acc = List.rev acc
        | lp k acc = lp (k - 1) (decodeFrom (cfg, mode, schema, elemType, r, depth + 1) :: acc)
    in lp cnt [] end

  fun encode (mode, target as {schema, ...} : T.target, v) =
    let
      val w = B.newWriter 64
      val () = encodeInto (mode, schema, T.lookupRoot target, v, w)
    in B.finishWriter w end

  fun decode (cfg, mode as {canonical, ...}, target as {schema, ...} : T.target, bytes) =
    let
      val () = if Word8Vector.length bytes = 0 then fail ("E_PER_EMPTY", "empty PER input") else ()
      val r = B.newReader bytes
      val v = decodeFrom (cfg, mode, schema, T.lookupRoot target, r, 0)
      val () = B.alignRead (canonical, r)
      val () =
        if Asn1Config.trailingOf cfg = Asn1Config.RejectTrailing andalso B.remainingBits r > 0 then
          (* Allow single 0x00 padding byte for 0-bit outer PDUs like NULL *)
          if B.bitPos r = 0 andalso Word8Vector.length bytes = 1 andalso Word8Vector.sub (bytes, 0) = 0wx00 then ()
          else fail ("E_PER_TRAILING", "trailing bytes after PER value")
        else ()
    in v end
end
