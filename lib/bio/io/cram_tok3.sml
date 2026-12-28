(* Pure-SML CRAM v3.1 read-name tokenizer (`method=8`, `tok3`) encoder and decoder.

   Tokenizes read names into typed column streams (`N_TYPE`, `N_ALPHA`, `N_CHAR`,
   `N_DIGITS0`, `N_DZLEN`, `N_DUP`, `N_DIFF`, `N_DIGITS`, `N_DDELTA`,
   `N_DDELTA0`, `N_MATCH`, `N_NOP`, `N_END`) compressed via `CramRans16` or
   `CramArith`. Enforces `maxOut` before allocating output buffers.
   Internal to `BioCram`. *)
structure CramTok3 =
struct
  val tokType = 0
  val tokAlpha = 1
  val tokChar = 2
  val tokDigits0 = 3
  val tokDzlen = 4
  val tokDup = 5
  val tokDiff = 6
  val tokDigits = 7
  val tokDdelta = 8
  val tokDdelta0 = 9
  val tokMatch = 10
  val tokNop = 11
  val tokEnd = 12

  fun failCodec (code, msg) =
    raise BioError.BioError {
      kind = BioError.Codec,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failLimit (code, msg) =
    raise BioError.BioError {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  type stream_cursor = {
    vec : Word8Vector.vector,
    pos : int ref
  }

  type col_streams = {
    streams : stream_cursor option array,
    defaultTok : int option ref
  }

  datatype tok_val =
      TokNone
    | TokText of string
    | TokNum of Word32.word * int (* value, dzlen (0 = unpadded) *)

  fun newCol () : col_streams =
    {
      streams = Array.array (13, NONE),
      defaultTok = ref NONE
    }

  fun readStreamU8 (cur : stream_cursor) : int =
    let val p = !(#pos cur)
    in
      if p >= Word8Vector.length (#vec cur) then
        failCodec ("CRAM-TOK3-TRUNC", "tok3 substream truncated (u8)")
      else
        (#pos cur := p + 1;
         Word8.toInt (Word8Vector.sub (#vec cur, p)))
    end

  fun readStreamU32Le (cur : stream_cursor) : Word32.word =
    let
      val p = !(#pos cur)
      val v = #vec cur
    in
      if p + 4 > Word8Vector.length v then
        failCodec ("CRAM-TOK3-TRUNC", "tok3 substream truncated (u32)")
      else
        let val (w, p') = CramVarint.readU32Le (v, p)
        in #pos cur := p'; w
        end
    end

  fun readStreamCstr (cur : stream_cursor) : string =
    let
      val p0 = !(#pos cur)
      val v = #vec cur
      val n = Word8Vector.length v
      fun findZero i =
        if i >= n then failCodec ("CRAM-TOK3-TRUNC", "unterminated tok3 string")
        else if Word8.toInt (Word8Vector.sub (v, i)) = 0 then i
        else findZero (i + 1)
      val pEnd = findZero p0
      val s = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p0, SOME (pEnd - p0))))
    in
      #pos cur := pEnd + 1;
      s
    end

  fun formatDigits (w : Word32.word, dzlen : int) : string =
    let
      val s = LargeInt.toString (Word32.toLargeInt w)
      val len = String.size s
    in
      if dzlen <= len then s
      else String.implode (List.tabulate (dzlen - len, fn _ => #"0")) ^ s
    end

  fun decode (maxOut : int) (v : Word8Vector.vector) : string vector =
    let
      val vLen = Word8Vector.length v
      val () =
        if vLen < 9 then
          failCodec ("CRAM-TOK3-HDR", "CRAM 3.1 tok3 header too short")
        else ()
      val (uszW, p1) = CramVarint.readU32Le (v, 0)
      val (nReadsW, p2) = CramVarint.readU32Le (v, p1)
      val useArith = Word8.toInt (Word8Vector.sub (v, p2)) <> 0
      val usz =
        Word32.toInt uszW
        handle Overflow => failLimit ("CRAM-TOK3-LIMIT", "tok3 uncompressed size overflow")
      val nReads =
        Word32.toInt nReadsW
        handle Overflow => failLimit ("CRAM-TOK3-LIMIT", "tok3 read count overflow")
      val () =
        if usz < 0 orelse usz > maxOut then
          failLimit ("CRAM-TOK3-LIMIT", "tok3 uncompressed size exceeds limit")
        else if nReads < 0 orelse nReads > usz then
          failLimit ("CRAM-TOK3-LIMIT", "tok3 read count exceeds uncompressed size")
        else ()
    in
      if nReads = 0 then Vector.fromList []
      else
        let
          val maxTok3Cols = 1024
          val maxSubTotal =
            IntInf.max (IntInf.fromInt 65536, IntInf.* (IntInf.fromInt maxOut, IntInf.fromInt 6))
          val totalSubBytesRef = ref (IntInf.fromInt 0)
          val colsDyn = DynArray.new (16, newCol ())
          fun ensureCol c =
            if DynArray.length colsDyn > c then ()
            else (DynArray.push (colsDyn, newCol ()); ensureCol c)
          fun parseSubstreams (p, curCol) =
            if p >= vLen then ()
            else
              let
                val tt = Word8.toInt (Word8Vector.sub (v, p))
                val newColFlag = (tt div 128) = 1
                val isDupFlag = ((tt div 64) mod 2) = 1
                val tp = tt mod 64
                val () =
                  if tp >= 13 then failCodec ("CRAM-TOK3-TYPE", "invalid tok3 token type") else ()
                val c = if newColFlag then curCol + 1 else curCol
                val () =
                  if c < 0 then
                    failCodec ("CRAM-TOK3-COL", "tok3 stream missing initial new-column flag")
                  else if c >= maxTok3Cols then
                    failLimit ("CRAM-TOK3-COLS", "tok3 column count exceeds limit")
                  else ()
                val () = ensureCol c
                val colObj = DynArray.sub (colsDyn, c)
              in
                if isDupFlag then
                  let
                    val (srcCol, pA) = CramVarint.readU7 (v, p + 1)
                    val (srcType, pB) = CramVarint.readU7 (v, pA)
                    val () =
                      if srcCol < 0 orelse srcCol >= DynArray.length colsDyn orelse srcType < 0 orelse srcType >= 13 then
                        failCodec ("CRAM-TOK3-DUP", "invalid tok3 duplicate stream reference")
                      else ()
                    val srcObj = DynArray.sub (colsDyn, srcCol)
                  in
                    case Array.sub (#streams srcObj, srcType) of
                        NONE => failCodec ("CRAM-TOK3-DUP", "missing source tok3 stream")
                      | SOME srcCur =>
                          (Array.update (#streams colObj, tp, SOME { vec = #vec srcCur, pos = ref 0 });
                           if tp <> tokType andalso tp <> tokDzlen andalso !(#defaultTok colObj) = NONE then
                             #defaultTok colObj := SOME tp
                           else ();
                           parseSubstreams (pB, c))
                  end
                else
                  let
                    val (slen, pA) = CramVarint.readU7 (v, p + 1)
                    val () =
                      if slen < 0 orelse slen > vLen - pA then
                        failCodec ("CRAM-TOK3-TRUNC", "truncated tok3 compressed substream")
                      else ()
                    val remSubInf = IntInf.- (maxSubTotal, !totalSubBytesRef)
                    val remSub =
                      if IntInf.<= (remSubInf, IntInf.fromInt 0) then 0
                      else IntInf.toInt (IntInf.min (IntInf.fromInt maxOut, remSubInf))
                    val subSlice = Word8VectorSlice.vector (Word8VectorSlice.slice (v, pA, SOME slen))
                    val rawSub =
                      if useArith then CramArith.decode remSub subSlice
                      else CramRans16.decode remSub subSlice
                    val () =
                      totalSubBytesRef := IntInf.+ (!totalSubBytesRef, IntInf.fromInt (Word8Vector.length rawSub))
                    val () =
                      if IntInf.> (!totalSubBytesRef, maxSubTotal) then
                        failLimit ("CRAM-TOK3-LIMIT", "tok3 cumulative substream bytes exceed limit")
                      else ()
                  in
                    Array.update (#streams colObj, tp, SOME { vec = rawSub, pos = ref 0 });
                    if tp <> tokType andalso tp <> tokDzlen andalso !(#defaultTok colObj) = NONE then
                      #defaultTok colObj := SOME tp
                    else ();
                    parseSubstreams (pA + slen, c)
                  end
              end
          val () = parseSubstreams (p2 + 1, ~1)
          val cols = DynArray.toVector colsDyn
          val nCols = Vector.length cols
          val () =
            if nCols < 1 then failCodec ("CRAM-TOK3-EMPTY", "tok3 stream has no columns") else ()
          val maxGridCells =
            IntInf.max (IntInf.fromInt 65536, IntInf.* (IntInf.fromInt maxOut, IntInf.fromInt 8))
          val () =
            if IntInf.> (IntInf.* (IntInf.fromInt nReads, IntInf.fromInt nCols), maxGridCells) then
              failLimit ("CRAM-TOK3-LIMIT", "tok3 token grid exceeds memory limit")
            else ()
          val names = Array.array (nReads, "")
          val tokGrid = Array.tabulate (nReads, fn _ => Array.array (nCols, TokNone))
          val totalBytesRef = ref 0
          fun getStream (c, tp) =
            case Array.sub (#streams (Vector.sub (cols, c)), tp) of
                SOME cur => cur
              | NONE => failCodec ("CRAM-TOK3-MISS", "missing tok3 token stream")
          fun decodeRead i =
            if i >= nReads then ()
            else
              let
                val col0Type = readStreamU8 (getStream (0, tokType))
              in
                if col0Type = tokDup then
                  let
                    val dW = readStreamU32Le (getStream (0, tokDup))
                    val () =
                      if dW = 0w0 orelse Word32.> (dW, Word32.fromInt i) then
                        failCodec ("CRAM-TOK3-DUPREF", "invalid tok3 N_DUP offset")
                      else ()
                    val d = Word32.toInt dW
                    val refIdx = i - d
                    val nm = Array.sub (names, refIdx)
                    val refRow = Array.sub (tokGrid, refIdx)
                    val curRow = Array.sub (tokGrid, i)
                    fun copyRow c =
                      if c >= nCols then ()
                      else (Array.update (curRow, c, Array.sub (refRow, c)); copyRow (c + 1))
                  in
                    copyRow 0;
                    Array.update (names, i, nm);
                    totalBytesRef := !totalBytesRef + String.size nm + 1;
                    if !totalBytesRef > maxOut then
                      failLimit ("CRAM-TOK3-LIMIT", "tok3 decoded output exceeds maxOut")
                    else
                      decodeRead (i + 1)
                  end
                else if col0Type = tokDiff then
                  let
                    val dW = readStreamU32Le (getStream (0, tokDiff))
                    val () =
                      if Word32.> (dW, Word32.fromInt i) then
                        failCodec ("CRAM-TOK3-DIFFREF", "invalid tok3 N_DIFF offset")
                      else ()
                    val d = Word32.toInt dW
                    val baseIdx = i - d
                    val curRow = Array.sub (tokGrid, i)
                    val partsRev = ref []
                    val nameBytesRef = ref 0
                    val remNameBudget = maxOut - !totalBytesRef - 1
                    fun addPart s =
                      let val sz = String.size s
                      in
                        if sz > remNameBudget - !nameBytesRef then
                          failLimit ("CRAM-TOK3-LIMIT", "tok3 decoded output exceeds maxOut")
                        else
                          (nameBytesRef := !nameBytesRef + sz;
                           partsRev := s :: !partsRev)
                      end
                    fun colLoop c =
                      if c >= nCols then ()
                      else
                        let
                          val colObj = Vector.sub (cols, c)
                          val hasBase =
                            d > 0 andalso
                            (case Array.sub (Array.sub (tokGrid, baseIdx), c) of
                                 TokNone => false
                               | _ => true)
                          val tp =
                            case Array.sub (#streams colObj, tokType) of
                                SOME tCur => readStreamU8 tCur
                              | NONE =>
                                  if hasBase then tokMatch
                                  else
                                    case !(#defaultTok colObj) of
                                        SOME dt => dt
                                      | NONE => failCodec ("CRAM-TOK3-NOTYPE", "tok3 column lacks type and default")
                        in
                          if tp = tokEnd then ()
                          else if tp = tokNop then
                            (Array.update (curRow, c, TokNone);
                             colLoop (c + 1))
                          else if tp = tokMatch then
                            let
                              val () =
                                if d <= 0 then
                                  failCodec ("CRAM-TOK3-MATCH", "tok3 N_MATCH with zero diff offset")
                                else ()
                              val tv = Array.sub (Array.sub (tokGrid, baseIdx), c)
                            in
                              Array.update (curRow, c, tv);
                              (case tv of
                                   TokNone => ()
                                 | TokText s => addPart s
                                 | TokNum (w, dz) => addPart (formatDigits (w, dz)));
                              colLoop (c + 1)
                            end
                          else if tp = tokAlpha then
                            let val s = readStreamCstr (getStream (c, tokAlpha))
                            in
                              Array.update (curRow, c, TokText s);
                              addPart s;
                              colLoop (c + 1)
                            end
                          else if tp = tokChar then
                            let
                              val b = readStreamU8 (getStream (c, tokChar))
                              val s = String.str (Char.chr b)
                            in
                              Array.update (curRow, c, TokText s);
                              addPart s;
                              colLoop (c + 1)
                            end
                          else if tp = tokDigits then
                            let
                              val w = readStreamU32Le (getStream (c, tokDigits))
                              val s = formatDigits (w, 0)
                            in
                              Array.update (curRow, c, TokNum (w, 0));
                              addPart s;
                              colLoop (c + 1)
                            end
                          else if tp = tokDigits0 then
                            let
                              val w = readStreamU32Le (getStream (c, tokDigits0))
                              val dz = readStreamU8 (getStream (c, tokDzlen))
                              val s = formatDigits (w, dz)
                            in
                              Array.update (curRow, c, TokNum (w, dz));
                              addPart s;
                              colLoop (c + 1)
                            end
                          else if tp = tokDdelta orelse tp = tokDdelta0 then
                            let
                              val delta = readStreamU8 (getStream (c, tp))
                              val () =
                                if d <= 0 then
                                  failCodec ("CRAM-TOK3-DELTA", "tok3 N_DDELTA with zero diff offset")
                                else ()
                              val (baseW, baseDz) =
                                case Array.sub (Array.sub (tokGrid, baseIdx), c) of
                                    TokNum (bw, bdz) => (bw, bdz)
                                  | _ => failCodec ("CRAM-TOK3-DELTA", "tok3 N_DDELTA base token is not numeric")
                              val w' = Word32.+ (baseW, Word32.fromInt delta)
                              val dz' = if tp = tokDdelta0 then baseDz else 0
                              val s = formatDigits (w', dz')
                            in
                              Array.update (curRow, c, TokNum (w', dz'));
                              addPart s;
                              colLoop (c + 1)
                            end
                          else
                            failCodec ("CRAM-TOK3-TYPE", "unsupported tok3 column token type")
                        end
                    val () = colLoop 1
                    val nm = String.concat (List.rev (!partsRev))
                  in
                    Array.update (names, i, nm);
                    totalBytesRef := !totalBytesRef + String.size nm + 1;
                    if !totalBytesRef > maxOut then
                      failLimit ("CRAM-TOK3-LIMIT", "tok3 decoded output exceeds maxOut")
                    else
                      decodeRead (i + 1)
                  end
                else
                  failCodec ("CRAM-TOK3-COL0", "invalid tok3 column 0 token type")
              end
        in
          decodeRead 0;
          Array.vector names
        end
    end

  fun decodeBytes (maxOut : int) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val names = decode maxOut v
      val n = Vector.length names
      val initCap = Int.min (Int.max (64, maxOut), Int.max (64, Int.min (n, 65536) * 16))
      val buf = ByteBuf.new initCap
      fun loop i =
        if i >= n then ()
        else
          (ByteBuf.pushBytes (buf, Byte.stringToBytes (Vector.sub (names, i)));
           ByteBuf.pushByte (buf, Word8.fromInt 0);
           loop (i + 1))
    in
      loop 0;
      ByteBuf.toVector buf
    end

  (* Tokenizer for tok3 encoder: splits read name into alternating non-digit / digit tokens. *)
  datatype enc_tok =
      ETokText of string
    | ETokNum of Word32.word * int (* value, dzlen (0 if unpadded) *)

  fun tokenizeName (name : string) : enc_tok list =
    let
      val len = String.size name
      fun isDigit c = c >= #"0" andalso c <= #"9"
      fun scanDigits (i, valAcc : Word64.word, okNum) =
        if i >= len then (i, valAcc, okNum)
        else
          let val c = String.sub (name, i)
          in
            if isDigit c then
              let
                val d = Word64.fromInt (Char.ord c - Char.ord #"0")
                val nv = Word64.+ (Word64.* (valAcc, 0w10 : Word64.word), d)
                val maxU32 : Word64.word = 0wxffffffff
              in
                scanDigits (i + 1, nv, okNum andalso Word64.<= (nv, maxU32))
              end
            else (i, valAcc, okNum)
          end
      fun scanNonDigits i =
        if i >= len then i
        else if isDigit (String.sub (name, i)) then i
        else scanNonDigits (i + 1)
      fun loop (i, acc) =
        if i >= len then List.rev acc
        else if isDigit (String.sub (name, i)) then
          let
            val (j, num64, okNum) = scanDigits (i, 0w0 : Word64.word, true)
            val dlen = j - i
          in
            if okNum andalso dlen <= 255 then
              let
                val hasLeadZero = dlen > 1 andalso String.sub (name, i) = #"0"
                val dz = if hasLeadZero then dlen else 0
                val w32 = Word32.fromLargeInt (Word64.toLargeInt num64)
              in
                loop (j, ETokNum (w32, dz) :: acc)
              end
            else
              loop (j, ETokText (String.substring (name, i, dlen)) :: acc)
          end
        else
          let val j = scanNonDigits i
          in loop (j, ETokText (String.substring (name, i, j - i)) :: acc)
          end
    in
      loop (0, [])
    end

  fun encode ({useArith : bool} : {useArith : bool}) (names : string vector) : Word8Vector.vector =
    let
      val nReads = Vector.length names
      val usz =
        let
          fun sum (i, acc) =
            if i >= nReads then acc
            else sum (i + 1, acc + String.size (Vector.sub (names, i)) + 1)
        in
          sum (0, 0)
        end
      val out = ByteBuf.new (32 + usz)
      val () = CramVarint.writeU32Le (out, Word32.fromInt usz)
      val () = CramVarint.writeU32Le (out, Word32.fromInt nReads)
      val () = ByteBuf.pushByte (out, Word8.fromInt (if useArith then 1 else 0))
    in
      if nReads = 0 then ByteBuf.toVector out
      else
        let
          val tokLists = Vector.tabulate (nReads, fn i => tokenizeName (Vector.sub (names, i)))
          val maxToks =
            let
              fun mx (i, m) =
                if i >= nReads then m
                else
                  let val l = List.length (Vector.sub (tokLists, i))
                  in mx (i + 1, if l > m then l else m)
                  end
            in
              mx (0, 0)
            end
          val nCols = 1 + maxToks + 1
          val colStreams = Array.tabulate (nCols, fn _ => Array.tabulate (13, fn _ => ByteBuf.new 64))
          val colUsed = Array.tabulate (nCols, fn _ => Array.array (13, false))
          fun emitU8 (c, tp, x) =
            (ByteBuf.pushByte (Array.sub (Array.sub (colStreams, c), tp), Word8.fromInt x);
             Array.update (Array.sub (colUsed, c), tp, true))
          fun emitU32 (c, tp, w) =
            (CramVarint.writeU32Le (Array.sub (Array.sub (colStreams, c), tp), w);
             Array.update (Array.sub (colUsed, c), tp, true))
          fun emitCstr (c, tp, s) =
            let val b = Array.sub (Array.sub (colStreams, c), tp)
            in
              ByteBuf.pushBytes (b, Byte.stringToBytes s);
              ByteBuf.pushByte (b, Word8.fromInt 0);
              Array.update (Array.sub (colUsed, c), tp, true)
            end
          val tokArrs = Vector.tabulate (nReads, fn i => Vector.fromList (Vector.sub (tokLists, i)))
          fun findDup i =
            let
              val cur = Vector.sub (names, i)
              val minJ = Int.max (0, i - 16)
              fun loop j =
                if j < minJ then NONE
                else if Vector.sub (names, j) = cur then SOME (i - j)
                else loop (j - 1)
            in
              loop (i - 1)
            end
          val lastBaseRef = ref ~1
          fun encRead i =
            if i >= nReads then ()
            else
              case findDup i of
                  SOME d =>
                    (emitU8 (0, tokType, tokDup);
                     emitU32 (0, tokDup, Word32.fromInt d);
                     encRead (i + 1))
                | NONE =>
                    let
                      val baseIdx = !lastBaseRef
                      val d = if baseIdx < 0 then 0 else i - baseIdx
                      val () =
                        (emitU8 (0, tokType, tokDiff);
                         emitU32 (0, tokDiff, Word32.fromInt d))
                      val curVec = Vector.sub (tokArrs, i)
                      val curLen = Vector.length curVec
                      fun encCols c =
                        if c >= nCols then ()
                        else
                          let
                            val tokIdx = c - 1
                          in
                            if tokIdx > curLen then encCols (c + 1)
                            else if tokIdx = curLen then
                              (emitU8 (c, tokType, tokEnd);
                               encCols (c + 1))
                            else
                              let
                                val curTok = Vector.sub (curVec, tokIdx)
                                val baseTokOpt =
                                  if baseIdx >= 0 then
                                    let val bv = Vector.sub (tokArrs, baseIdx)
                                    in if tokIdx < Vector.length bv then SOME (Vector.sub (bv, tokIdx)) else NONE
                                    end
                                  else NONE
                              in
                                case (curTok, baseTokOpt) of
                                    (ETokText s, SOME (ETokText bs)) =>
                                      if s = bs then emitU8 (c, tokType, tokMatch)
                                      else if String.size s = 1 then
                                        (emitU8 (c, tokType, tokChar);
                                         emitU8 (c, tokChar, Char.ord (String.sub (s, 0))))
                                      else
                                        (emitU8 (c, tokType, tokAlpha);
                                         emitCstr (c, tokAlpha, s))
                                  | (ETokText s, _) =>
                                      if String.size s = 1 then
                                        (emitU8 (c, tokType, tokChar);
                                         emitU8 (c, tokChar, Char.ord (String.sub (s, 0))))
                                      else
                                        (emitU8 (c, tokType, tokAlpha);
                                         emitCstr (c, tokAlpha, s))
                                  | (ETokNum (w, dz), SOME (ETokNum (bw, bdz))) =>
                                      if w = bw andalso dz = bdz then
                                        emitU8 (c, tokType, tokMatch)
                                      else if dz = bdz andalso Word32.>= (w, bw) andalso
                                              Word32.<= (Word32.- (w, bw), Word32.fromInt 255) then
                                        let
                                          val delta = Word32.toInt (Word32.- (w, bw))
                                          val tp = if dz > 0 then tokDdelta0 else tokDdelta
                                        in
                                          emitU8 (c, tokType, tp);
                                          emitU8 (c, tp, delta)
                                        end
                                      else if dz > 0 then
                                        (emitU8 (c, tokType, tokDigits0);
                                         emitU32 (c, tokDigits0, w);
                                         emitU8 (c, tokDzlen, dz))
                                      else
                                        (emitU8 (c, tokType, tokDigits);
                                         emitU32 (c, tokDigits, w))
                                  | (ETokNum (w, dz), _) =>
                                      if dz > 0 then
                                        (emitU8 (c, tokType, tokDigits0);
                                         emitU32 (c, tokDigits0, w);
                                         emitU8 (c, tokDzlen, dz))
                                      else
                                        (emitU8 (c, tokType, tokDigits);
                                         emitU32 (c, tokDigits, w));
                                encCols (c + 1)
                              end
                          end
                    in
                      encCols 1;
                      lastBaseRef := i;
                      encRead (i + 1)
                    end
          val () = encRead 0
          fun compressSub raw =
            if useArith then
              CramArith.encode { order = 0, rle = true, pack = true } raw
            else
              CramRans16.encode { order = 0, n32 = false, rle = false, pack = true } raw
          fun emitCols c =
            if c >= nCols then ()
            else
              let
                val usedArr = Array.sub (colUsed, c)
                val firstInCol = ref true
                fun emitType tp =
                  if tp >= 13 then ()
                  else
                    (if Array.sub (usedArr, tp) then
                       let
                         val raw = ByteBuf.toVector (Array.sub (Array.sub (colStreams, c), tp))
                         val comp = compressSub raw
                         val tt = (if !firstInCol then 128 else 0) + tp
                       in
                         firstInCol := false;
                         ByteBuf.pushByte (out, Word8.fromInt tt);
                         CramVarint.writeU7 (out, Word8Vector.length comp);
                         ByteBuf.pushBytes (out, comp)
                       end
                     else ();
                     emitType (tp + 1))
              in
                emitType 0;
                emitCols (c + 1)
              end
        in
          emitCols 0;
          ByteBuf.toVector out
        end
    end
end
