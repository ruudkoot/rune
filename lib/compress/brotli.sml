(* Brotli: Pure Standard ML '97 RFC 7932 Brotli decoder and encoder with full
   122,784-byte Appendix A static dictionary and all 121 Appendix B transforms
   (docs/plans/lib/http.md, M1).

   Implements: BROTLI *)
structure Brotli :> BROTLI =
struct
  val defaultMaxWindowBytes = 16777216

  type decode_options = {
    maxOutput : IntInf.int option,
    maxWindowBytes : int option
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxWindowBytes = SOME defaultMaxWindowBytes
  }

  fun fail (code, msg, off) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  (* ---- RFC 7932 Static Tables ---- *)

  (* Section 3.5: code-length-code permutation order (18 symbols) *)
  val clOrder : int vector = Vector.fromList [1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15]

  (* Section 3.5: 16-entry LSB-first fixed Huffman lookup for code-length-code lengths (bits, val) *)
  val clFixed : (int * int) vector = Vector.fromList [
    (2, 0), (2, 4), (2, 3), (3, 2), (2, 0), (2, 4), (2, 3), (4, 1),
    (2, 0), (2, 4), (2, 3), (3, 2), (2, 0), (2, 4), (2, 3), (4, 5)
  ]

  (* Section 6: block count length codes (26 symbols): (base, extraBits) *)
  val blockLenTable : (int * int) vector = Vector.fromList [
    (1, 2), (5, 2), (9, 2), (13, 2), (17, 3), (25, 3), (33, 3), (41, 3),
    (49, 4), (65, 4), (81, 4), (97, 4), (113, 5), (145, 5), (177, 5), (209, 5),
    (241, 6), (305, 6), (369, 7), (497, 8), (753, 9), (1265, 10), (2289, 11),
    (4337, 12), (8433, 13), (16625, 24)
  ]

  (* Section 4.3: 24 insert length codes (base, extraBits) *)
  val insertTable : (int * int) vector = Vector.fromList [
    (0, 0), (1, 0), (2, 0), (3, 0), (4, 0), (5, 0), (6, 1), (8, 1),
    (10, 2), (14, 2), (18, 3), (26, 3), (34, 4), (50, 4), (66, 5), (98, 5),
    (130, 6), (194, 7), (322, 8), (578, 9), (1090, 10), (2114, 12), (6210, 14), (22594, 24)
  ]

  (* Section 4.3: 24 copy length codes (base, extraBits) *)
  val copyTable : (int * int) vector = Vector.fromList [
    (2, 0), (3, 0), (4, 0), (5, 0), (6, 0), (7, 0), (8, 0), (9, 0),
    (10, 1), (12, 1), (14, 2), (18, 2), (22, 3), (30, 3), (38, 4), (54, 4),
    (70, 5), (102, 5), (134, 6), (198, 7), (326, 8), (582, 9), (1094, 10), (2118, 24)
  ]

  (* Section 4.3: 11 range descriptors (insertBase, copyBase, implicitDistZero) for 704-symbol command code *)
  val cmdRanges : (int * int * bool) vector = Vector.fromList [
    (0, 0, true),   (0, 8, true),   (0, 0, false),  (0, 8, false),
    (8, 0, false),  (8, 8, false),  (0, 16, false), (16, 0, false),
    (8, 16, false), (16, 8, false), (16, 16, false)
  ]

  (* Section 4: distance short codes 0..15 -> (ringIndex, delta) *)
  val distShort : (int * int) vector = Vector.fromList [
    (0, 0), (1, 0), (2, 0), (3, 0),
    (0, ~1), (0, 1), (0, ~2), (0, 2), (0, ~3), (0, 3),
    (1, ~1), (1, 1), (1, ~2), (1, 2), (1, ~3), (1, 3)
  ]

  (* Section 7.1: UTF8 and Signed literal context LUTs *)
  val utf8Lut0 : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, 0, 0, 4, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    8, 12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12,
    44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12,
    12, 48, 52, 52, 52, 48, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48,
    52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28, 12, 12,
    12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56,
    60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60, 24, 12, 28, 12, 0,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3
  ]

  val utf8Lut1 : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1,
    1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1,
    1, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 1, 1, 1, 1, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
  ]

  val signedLut : int vector = Vector.tabulate (256, fn i =>
    if i = 0 then 0
    else if i <= 15 then 1
    else if i <= 63 then 2
    else if i <= 127 then 3
    else if i <= 191 then 4
    else if i <= 239 then 5
    else if i <= 254 then 6
    else 7)

  fun litContext (mode : int, p1 : int, p2 : int) : int =
    case mode of
      0 => p1 mod 64 (* LSB6 *)
    | 1 => p1 div 4  (* MSB6 *)
    | 2 => Word.toInt (Word.orb (Word.fromInt (Vector.sub (utf8Lut0, p1)), Word.fromInt (Vector.sub (utf8Lut1, p2)))) (* UTF8 *)
    | _ => Vector.sub (signedLut, p1) * 8 + Vector.sub (signedLut, p2) (* Signed *)

  (* ---- LSB-First Bit Reader ---- *)

  type br = {
    data : Word8Vector.vector,
    len : int,
    pos : int ref,
    bitBuf : Word64.word ref,
    bitCnt : int ref
  }

  fun newBr v : br = {data = v, len = Word8Vector.length v, pos = ref 0, bitBuf = ref 0w0, bitCnt = ref 0}

  fun brFill (r : br, need : int) =
    while !(#bitCnt r) < need andalso !(#pos r) < #len r do
      let
        val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (#data r, !(#pos r))))
        val () = #pos r := !(#pos r) + 1
        val () = #bitBuf r := Word64.orb (!(#bitBuf r), Word64.<< (b, Word.fromInt (!(#bitCnt r))))
        val () = #bitCnt r := !(#bitCnt r) + 8
      in () end

  fun readBits (r : br, n : int) : int =
    if n = 0 then 0
    else
      let
        val () = brFill (r, n)
        val () = if !(#bitCnt r) < n then fail ("TRUNCATED", "unexpected EOF in brotli bitstream", !(#pos r)) else ()
        val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
        val v = Word64.toInt (Word64.andb (!(#bitBuf r), mask))
        val () = #bitBuf r := Word64.>> (!(#bitBuf r), Word.fromInt n)
        val () = #bitCnt r := !(#bitCnt r) - n
      in v end

  fun peekBits (r : br, n : int) : int =
    let
      val () = brFill (r, n)
      val mask = Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
    in Word64.toInt (Word64.andb (!(#bitBuf r), mask)) end

  fun dropBits (r : br, n : int) =
    if !(#bitCnt r) < n then fail ("TRUNCATED", "unexpected EOF in brotli bitstream", !(#pos r))
    else (#bitBuf r := Word64.>> (!(#bitBuf r), Word.fromInt n); #bitCnt r := !(#bitCnt r) - n)

  fun alignToByte (r : br) =
    let val rem = !(#bitCnt r) mod 8
    in
      if rem = 0 then ()
      else
        let val pad = readBits (r, rem)
        in if pad <> 0 then fail ("BROTLI-PAD", "non-zero padding bits at byte alignment", !(#pos r)) else () end
    end

  fun availAlignedBytes (r : br) : int =
    (#len r - !(#pos r)) + (!(#bitCnt r) div 8)

  fun skipAlignedBytes (r : br, n : int) : unit =
    let
      val () = alignToByte r
      val () =
        if n > availAlignedBytes r then
          fail ("TRUNCATED", "unexpected EOF skipping brotli metadata bytes", !(#pos r))
        else ()
      val fromBuf = Int.min (n, !(#bitCnt r) div 8)
      val () = if fromBuf > 0 then dropBits (r, fromBuf * 8) else ()
      val rem = n - fromBuf
    in
      #pos r := !(#pos r) + rem
    end

  fun readAlignedBytes (r : br, n : int) : Word8Vector.vector =
    let
      val () = alignToByte r
      val () =
        if n > availAlignedBytes r then
          fail ("TRUNCATED", "unexpected EOF reading uncompressed brotli bytes", !(#pos r))
        else ()
      val out = Word8Array.array (n, 0w0)
      fun lp i =
        if i = n then Word8Array.vector out
        else if !(#bitCnt r) >= 8 then
          (Word8Array.update (out, i, Word8.fromInt (readBits (r, 8))); lp (i + 1))
        else
          (Word8Array.update (out, i, Word8Vector.sub (#data r, !(#pos r))); #pos r := !(#pos r) + 1; lp (i + 1))
    in lp 0 end

  (* ---- Canonical Prefix Code Table (max 15 bits, fast 8-bit primary + subtable) ---- *)

  datatype huff =
      HuffSingle of int
    | HuffTable of DeflateHuff.decode_table

  fun buildHuff (lengths : int array, numSyms : int, maxAllowed : int) : huff =
    let
      val nonZero = ref 0
      val lastSym = ref 0
      fun scan i =
        if i = numSyms then ()
        else
          (if Array.sub (lengths, i) > 0 then (nonZero := !nonZero + 1; lastSym := i) else ();
           scan (i + 1))
      val () = scan 0
    in
      if !nonZero = 0 then HuffSingle 0
      else if !nonZero = 1 then HuffSingle (!lastSym)
      else
        case DeflateHuff.buildDecodeTable {
               lens = lengths,
               start = 0,
               count = numSyms,
               maxBits = maxAllowed,
               allowEmpty = false,
               allowIncompleteSingle = false
             } of
          DeflateHuff.Ok t => HuffTable t
        | DeflateHuff.Err DeflateHuff.InvalidLength =>
            fail ("BROTLI-HUFF", "invalid huffman code length", 0)
        | DeflateHuff.Err _ =>
            fail ("BROTLI-HUFF", "incomplete or oversubscribed brotli Huffman tree", 0)
    end

  fun readSym (r : br, h : huff) : int =
    case h of
      HuffSingle s => s
    | HuffTable {primary, sub, ...} =>
        let
          val idx = peekBits (r, 9)
          val entry = Vector.sub (primary, idx)
        in
          if entry > 0 then
            let val l = entry mod 16
            in dropBits (r, l); entry div 16 end
          else if entry = 0 then
            fail ("BROTLI-HUFF", "invalid huffman code", !(#pos r))
          else
            let
              val raw = ~(entry + 1)
              val subBits = raw mod 16
              val subOff = raw div 16
              val p = peekBits (r, 9 + subBits)
              val subIdx = p div 512
              val subEntry = Vector.sub (sub, subOff + subIdx)
            in
              if subEntry = 0 then
                fail ("BROTLI-HUFF", "invalid long huffman code", !(#pos r))
              else
                let val l = subEntry mod 16
                in dropBits (r, l); subEntry div 16 end
            end
        end

  fun ceilLog2 (n : int) : int =
    let
      fun lp (k, p) = if p >= n then k else lp (k + 1, p * 2)
    in if n <= 1 then 0 else lp (0, 1) end

  fun readVarLenUint8 (r : br) : int =
    if readBits (r, 1) = 0 then 0
    else
      let val nbits = readBits (r, 3)
      in if nbits = 0 then 1 else readBits (r, nbits) + Word.toInt (Word.<< (0w1, Word.fromInt nbits)) end

  (* RFC 7932 section 3.5: read simple or complex prefix code for alphabetSize symbols *)
  fun readPrefixCode (r : br, alphabetSize : int) : huff =
    let val hskip = readBits (r, 2)
    in
      if hskip = 1 then
        (* Simple prefix code (1..4 symbols): RFC 7932 section 3.5 sorts equal-length symbols in ascending order (canonical)! *)
        let
          val nsym = readBits (r, 2) + 1
          val abits = ceilLog2 alphabetSize
          val syms = Array.tabulate (nsym, fn _ =>
            let val s = readBits (r, abits)
            in if s >= alphabetSize then fail ("BROTLI-SYM", "simple prefix symbol out of range", !(#pos r)) else s end)
          val treeSel = if nsym = 4 then readBits (r, 1) else 0
          val lengths = Array.array (alphabetSize, 0)
          fun checkDup i =
            if i >= nsym then ()
            else
              let
                fun inner j =
                  if j >= nsym then ()
                  else if Array.sub (syms, i) = Array.sub (syms, j) then
                    fail ("BROTLI-DUP-SYM", "duplicate symbol in simple prefix code", !(#pos r))
                  else inner (j + 1)
              in inner (i + 1); checkDup (i + 1) end
          val () = checkDup 0
        in
          case nsym of
            1 => HuffSingle (Array.sub (syms, 0))
          | 2 =>
              (Array.update (lengths, Array.sub (syms, 0), 1);
               Array.update (lengths, Array.sub (syms, 1), 1);
               buildHuff (lengths, alphabetSize, 15))
          | 3 =>
              (Array.update (lengths, Array.sub (syms, 0), 1);
               Array.update (lengths, Array.sub (syms, 1), 2);
               Array.update (lengths, Array.sub (syms, 2), 2);
               buildHuff (lengths, alphabetSize, 15))
          | _ =>
              if treeSel = 0 then
                (Array.update (lengths, Array.sub (syms, 0), 2);
                 Array.update (lengths, Array.sub (syms, 1), 2);
                 Array.update (lengths, Array.sub (syms, 2), 2);
                 Array.update (lengths, Array.sub (syms, 3), 2);
                 buildHuff (lengths, alphabetSize, 15))
              else
                (Array.update (lengths, Array.sub (syms, 0), 1);
                 Array.update (lengths, Array.sub (syms, 1), 2);
                 Array.update (lengths, Array.sub (syms, 2), 3);
                 Array.update (lengths, Array.sub (syms, 3), 3);
                 buildHuff (lengths, alphabetSize, 15))
        end
      else
        (* Complex prefix code *)
        let
          val clLens = Array.array (18, 0)
          val space = ref 32
          val numNonZero = ref 0
          fun readCl i =
            if i >= 18 orelse !space <= 0 then ()
            else
              let
                val idx4 = peekBits (r, 4)
                val (nb, v) = Vector.sub (clFixed, idx4)
                val () = dropBits (r, nb)
                val sym = Vector.sub (clOrder, i)
                val () = Array.update (clLens, sym, v)
                val () =
                  if v <> 0 then
                    (space := !space - Word.toInt (Word.>> (0w32, Word.fromInt v));
                     numNonZero := !numNonZero + 1)
                  else ()
              in readCl (i + 1) end
          val () = readCl hskip
          val () = if !numNonZero <> 1 andalso !space <> 0 then
                     fail ("BROTLI-CL", "invalid code-length-code table", !(#pos r))
                   else ()
          val clHuff = buildHuff (clLens, 18, 5)
          val lengths = Array.array (alphabetSize, 0)
          val symSpace = ref 32768
          fun readLens (sym, prevLen, repeat, repeatCode) =
            if sym >= alphabetSize orelse !symSpace <= 0 then ()
            else
              let val code = readSym (r, clHuff)
              in
                if code < 16 then
                  (Array.update (lengths, sym, code);
                   if code <> 0 then
                     (symSpace := !symSpace - Word.toInt (Word.>> (0w32768, Word.fromInt code));
                      readLens (sym + 1, code, 0, 0))
                   else readLens (sym + 1, prevLen, 0, 0))
                else
                  let
                    val isZero = (code = 17)
                    val extraBits = if isZero then 3 else 2
                    val newVal = if isZero then 0 else prevLen
                    val oldRep = if repeatCode = code then repeat else 0
                    val delta0 = readBits (r, extraBits) + 3
                    val newRep =
                      if oldRep = 0 then delta0
                      else (oldRep - 2) * (if isZero then 8 else 4) + delta0
                    val addCount = newRep - oldRep
                    val () = if sym + addCount > alphabetSize then
                               fail ("BROTLI-CL-REP", "repeat exceeds alphabet size", !(#pos r))
                             else ()
                    fun put k =
                      if k = addCount then ()
                      else
                        (Array.update (lengths, sym + k, newVal);
                         if newVal <> 0 then
                           symSpace := !symSpace - Word.toInt (Word.>> (0w32768, Word.fromInt newVal))
                         else ();
                         put (k + 1))
                    val () = put 0
                  in readLens (sym + addCount, prevLen, newRep, code) end
              end
          val () = readLens (0, 8, 0, 0)
          val () = if !symSpace <> 0 then fail ("BROTLI-HUFF-SPACE", "incomplete symbol code lengths", !(#pos r)) else ()
        in buildHuff (lengths, alphabetSize, 15) end
    end

  (* RFC 7932 section 7.3: decode context map with RLE + Inverse Move-To-Front *)
  fun decodeContextMap (r : br, mapSize : int, numTrees : int) : int vector =
    if numTrees <= 1 then Vector.tabulate (mapSize, fn _ => 0)
    else
      let
        val useRle = readBits (r, 1)
        val maxRle = if useRle = 1 then readBits (r, 4) + 1 else 0
        val h = readPrefixCode (r, numTrees + maxRle)
        val arr = Array.array (mapSize, 0)
        fun lp i =
          if i >= mapSize then ()
          else
            let val c = readSym (r, h)
            in
              if c = 0 then (Array.update (arr, i, 0); lp (i + 1))
              else if c <= maxRle then
                let
                  val reps = Word.toInt (Word.<< (0w1, Word.fromInt c)) + readBits (r, c)
                  val () = if i + reps > mapSize then fail ("BROTLI-CMAP", "context map RLE overflow", !(#pos r)) else ()
                  fun z k = if k = reps then () else (Array.update (arr, i + k, 0); z (k + 1))
                in z 0; lp (i + reps) end
              else (Array.update (arr, i, c - maxRle); lp (i + 1))
            end
        val () = lp 0
        val useImtf = readBits (r, 1)
        val () =
          if useImtf = 1 then
            let
              val mtf = Array.tabulate (256, fn i => i)
              fun imtf i =
                if i = mapSize then ()
                else
                  let
                    val idx = Array.sub (arr, i)
                    val v = Array.sub (mtf, idx)
                    val () = Array.update (arr, i, v)
                    fun shift j = if j = 0 then () else (Array.update (mtf, j, Array.sub (mtf, j - 1)); shift (j - 1))
                    val () = if idx > 0 then (shift idx; Array.update (mtf, 0, v)) else ()
                  in imtf (i + 1) end
            in imtf 0 end
          else ()
      in Array.vector arr end

  fun readBlockLen (r : br, h : huff) : int =
    let
      val code = readSym (r, h)
      val (base, eb) = Vector.sub (blockLenTable, code)
    in base + readBits (r, eb) end

  type block_state = {
    numTypes : int,
    typeHuff : huff,
    lenHuff : huff,
    curType : int ref,
    prevType : int ref,
    rem : int ref
  }

  fun readBlockSetup (r : br) : block_state =
    let val nt = readVarLenUint8 r + 1
    in
      if nt = 1 then
        {numTypes = 1, typeHuff = HuffSingle 0, lenHuff = HuffSingle 0, curType = ref 0, prevType = ref 1, rem = ref 16777216}
      else
        let
          val th = readPrefixCode (r, nt + 2)
          val lh = readPrefixCode (r, 26)
          val bl = readBlockLen (r, lh)
        in {numTypes = nt, typeHuff = th, lenHuff = lh, curType = ref 0, prevType = ref 1, rem = ref bl} end
    end

  fun maybeSwitchBlock (r : br, bs : block_state) =
    if #numTypes bs <= 1 then ()
    else if !(#rem bs) > 0 then ()
    else
      let
        val sym = readSym (r, #typeHuff bs)
        val cur = !(#curType bs)
        val prev = !(#prevType bs)
        val nt = #numTypes bs
        val nextT =
          if sym = 0 then prev
          else if sym = 1 then (cur + 1) mod nt
          else sym - 2
        val () = #prevType bs := cur
        val () = #curType bs := nextT
        val () = #rem bs := readBlockLen (r, #lenHuff bs)
      in () end

  fun readWbits (r : br) : int =
    if readBits (r, 1) = 0 then 16
    else
      let val n = readBits (r, 3)
      in
        if n <> 0 then 17 + n
        else
          let val m = readBits (r, 3)
          in
            if m = 0 then 17
            else if m = 1 then fail ("BROTLI-WBITS", "unsupported large-window brotli WBITS", !(#pos r))
            else 8 + m
          end
      end

  (* ---- Complete RFC 7932 Decoder ---- *)

  fun validateDecodeOpts ({maxOutput, maxWindowBytes} : decode_options) : unit =
    (case maxOutput of
       SOME m => if IntInf.< (m, IntInf.fromInt 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
     | NONE => ();
     case maxWindowBytes of
       SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative maxWindowBytes limit", 0) else ()
     | NONE => ())

  fun decompressInternal (opts as {maxOutput, maxWindowBytes} : decode_options,
                          rejectTrailing : bool,
                          input : Word8Vector.vector) : Word8Vector.vector * int =
    let
      val () = validateDecodeOpts opts
      val r = newBr input
      val wbits = readWbits r
      val windowSize = Word.toInt (Word.<< (0w1, Word.fromInt wbits))
      val () =
        case maxWindowBytes of
          SOME cap => if windowSize > cap then fail ("BROTLI-WINDOW-LIMIT", "brotli window size exceeds maxWindowBytes", !(#pos r)) else ()
        | NONE => ()
      val maxBackwardLimit = windowSize - 16
      val maxOutIntOpt =
        case maxOutput of
          NONE => NONE
        | SOME cap =>
            let val maxArr = IntInf.fromInt Word8Array.maxLen
            in if IntInf.> (cap, maxArr) then NONE else SOME (IntInf.toInt cap) end
      val outBuf = ByteBuf.new 256
      val distRing = Array.fromList [16, 15, 11, 4]
      val distIdx = ref 3
      val p1 = ref 0
      val p2 = ref 0

      fun checkOutCap addLen =
        case maxOutIntOpt of
          SOME cap =>
            if addLen > cap - ByteBuf.length outBuf then
              fail ("OUTPUT-LIMIT", "brotli decoded output exceeds maxOutput", !(#pos r))
            else ()
        | NONE =>
            (case maxOutput of
               SOME cap =>
                 if IntInf.> (IntInf.+ (IntInf.fromInt (ByteBuf.length outBuf), IntInf.fromInt addLen), cap) then
                   fail ("OUTPUT-LIMIT", "brotli decoded output exceeds maxOutput", !(#pos r))
                 else ()
             | NONE => ())

      fun emitByte (b : Word8.word) =
        let val bi = Word8.toInt b
        in
          ByteBuf.pushByte (outBuf, b);
          p2 := !p1;
          p1 := bi
        end

      fun emitVec (v : Word8Vector.vector) =
        let val n = Word8Vector.length v
            val () = checkOutCap n
            fun lp i = if i = n then () else (emitByte (Word8Vector.sub (v, i)); lp (i + 1))
        in lp 0 end

      fun metaLoop () =
        let
          val isLast = readBits (r, 1)
          val isLastEmpty = if isLast = 1 then readBits (r, 1) else 0
        in
          if isLast = 1 andalso isLastEmpty = 1 then ()
          else
            let val mnibbles = readBits (r, 2)
            in
              if mnibbles = 3 then
                (* Metadata meta-block *)
                let
                  val resv = readBits (r, 1)
                  val () = if resv <> 0 then fail ("BROTLI-META", "non-zero reserved bit in metadata block", !(#pos r)) else ()
                  val mskipBytes = readBits (r, 2)
                  val skipLen =
                    if mskipBytes = 0 then 0
                    else
                      let
                        val rawSkip = readBits (r, mskipBytes * 8)
                        val () =
                          if mskipBytes > 1 andalso
                             rawSkip < Word.toInt (Word.<< (0w1, Word.fromInt ((mskipBytes - 1) * 8))) then
                            fail ("BROTLI-META", "non-canonical zero high byte in metadata MSKIPLEN", !(#pos r))
                          else ()
                      in rawSkip + 1 end
                  val () = skipAlignedBytes (r, skipLen)
                in if isLast = 1 then () else metaLoop () end
              else
                let
                  val mlenRaw = readBits (r, (mnibbles + 4) * 4)
                  val () =
                    if mnibbles > 0 andalso
                       mlenRaw < Word.toInt (Word.<< (0w1, Word.fromInt ((mnibbles + 3) * 4))) then
                      fail ("BROTLI-MLEN", "non-canonical zero high nibble in MNIBBLES", !(#pos r))
                    else ()
                  val mlen = mlenRaw + 1
                  val isUncomp = if isLast = 0 then readBits (r, 1) else 0
                in
                  if isUncomp = 1 then
                    let
                      val () = checkOutCap mlen
                      val raw = readAlignedBytes (r, mlen)
                      val () = emitVec raw
                    in metaLoop () end
                  else
                    let
                      val () = checkOutCap mlen
                      val bsL = readBlockSetup r
                      val bsI = readBlockSetup r
                      val bsD = readBlockSetup r
                      val npostfix = readBits (r, 2)
                      val ndirect = Word.toInt (Word.<< (Word.fromInt (readBits (r, 4)), Word.fromInt npostfix))
                      val postfixMask = Word.toInt (Word.- (Word.<< (0w1, Word.fromInt npostfix), 0w1))
                      val ctxModes = Vector.tabulate (#numTypes bsL, fn _ => readBits (r, 2))
                      val ntreesL = readVarLenUint8 r + 1
                      val cmapL = decodeContextMap (r, #numTypes bsL * 64, ntreesL)
                      val ntreesD = readVarLenUint8 r + 1
                      val cmapD = decodeContextMap (r, #numTypes bsD * 4, ntreesD)
                      val hL = Vector.tabulate (ntreesL, fn _ => readPrefixCode (r, 256))
                      val hI = Vector.tabulate (#numTypes bsI, fn _ => readPrefixCode (r, 704))
                      val distAlpha = 16 + ndirect + Word.toInt (Word.<< (0w48, Word.fromInt npostfix))
                      val hD = Vector.tabulate (ntreesD, fn _ => readPrefixCode (r, distAlpha))

                      fun cmdLoop remMeta =
                        if remMeta <= 0 then ()
                        else
                          let
                            val bitPosBefore = !(#pos r) * 8 - !(#bitCnt r)
                            val () = maybeSwitchBlock (r, bsI)
                            val () = #rem bsI := !(#rem bsI) - 1
                            val cmd = readSym (r, Vector.sub (hI, !(#curType bsI)))
                            val rangeIdx = cmd div 64
                            val sub = cmd mod 64
                            val (insBase, copyBase, distZero) = Vector.sub (cmdRanges, rangeIdx)
                            val insCode = insBase + (sub div 8)
                            val copyCode = copyBase + (sub mod 8)
                            val (iBase, iEb) = Vector.sub (insertTable, insCode)
                            val insLen = iBase + readBits (r, iEb)
                            val (cBase, cEb) = Vector.sub (copyTable, copyCode)
                            val copyLen = cBase + readBits (r, cEb)
                            val () =
                              if insLen > remMeta then
                                fail ("BROTLI-MLEN", "insert length exceeds meta-block length", !(#pos r))
                              else ()

                            fun readLits (0, remM) = remM
                              | readLits (k, remM) =
                                  let
                                    val () = maybeSwitchBlock (r, bsL)
                                    val () = #rem bsL := !(#rem bsL) - 1
                                    val lt = !(#curType bsL)
                                    val mode = Vector.sub (ctxModes, lt)
                                    val cid = litContext (mode, !p1, !p2)
                                    val treeIdx = Vector.sub (cmapL, lt * 64 + cid)
                                    val sym = readSym (r, Vector.sub (hL, treeIdx))
                                    val () = emitByte (Word8.fromInt sym)
                                  in readLits (k - 1, remM - 1) end

                            val remAfterLits = readLits (insLen, remMeta)
                          in
                            if remAfterLits <= 0 then ()
                            else
                              let
                                val curTotalOut = ByteBuf.length outBuf
                                val maxBwd = Int.min (curTotalOut, maxBackwardLimit)
                                val (dist, pushDist) =
                                  if distZero then
                                    (Array.sub (distRing, (!distIdx) mod 4), false)
                                  else
                                    let
                                      val () = maybeSwitchBlock (r, bsD)
                                      val () = #rem bsD := !(#rem bsD) - 1
                                      val dctx = if copyLen >= 5 then 3 else copyLen - 2
                                      val dt = !(#curType bsD)
                                      val dTreeIdx = Vector.sub (cmapD, dt * 4 + dctx)
                                      val dcode = readSym (r, Vector.sub (hD, dTreeIdx))
                                    in
                                      if dcode < 16 then
                                        let
                                          val (ri, delta) = Vector.sub (distShort, dcode)
                                          val baseD = Array.sub (distRing, (!distIdx - ri + 4) mod 4)
                                          val dVal = baseD + delta
                                          val () = if dVal <= 0 then fail ("BROTLI-DIST", "non-positive brotli short distance", !(#pos r)) else ()
                                        in (dVal, dcode <> 0) end
                                      else if dcode < 16 + ndirect then
                                        (dcode - 15, true)
                                      else
                                        let
                                          val hcode = dcode - 16 - ndirect
                                          val nbits = 1 + Word.toInt (Word.>> (Word.fromInt hcode, Word.fromInt (npostfix + 1)))
                                          val half = Word.toInt (Word.andb (Word.>> (Word.fromInt hcode, Word.fromInt npostfix), 0w1))
                                          val offset = Word.toInt (Word.<< (Word.fromInt (2 + half), Word.fromInt nbits)) - 4
                                          val extra = readBits (r, nbits)
                                          val dVal = Word.toInt (Word.<< (Word.fromInt (offset + extra), Word.fromInt npostfix))
                                                     + Word.toInt (Word.andb (Word.fromInt hcode, Word.fromInt postfixMask))
                                                     + ndirect + 1
                                        in (dVal, true) end
                                    end
                              in
                                if dist <= maxBwd then
                                  let
                                    val () =
                                      if pushDist then
                                        (distIdx := (!distIdx + 1) mod 4;
                                         Array.update (distRing, !distIdx, dist))
                                      else ()
                                    val () = if copyLen > remAfterLits then
                                               fail ("BROTLI-MLEN", "copy exceeds meta-block length", !(#pos r))
                                             else ()
                                    fun copyBytes 0 = ()
                                      | copyBytes k =
                                          let
                                            val b = ByteBuf.sub (outBuf, ByteBuf.length outBuf - dist)
                                          in emitByte b; copyBytes (k - 1) end
                                    val () = copyBytes copyLen
                                  in cmdLoop (remAfterLits - copyLen) end
                                else
                                  (* RFC 7932 section 8: Static Dictionary reference *)
                                  let
                                    val () = if copyLen < 4 orelse copyLen > 24 then
                                               fail ("BROTLI-DICT-LEN", "static dictionary word length outside 4..24", !(#pos r))
                                             else ()
                                    val dictIdx = dist - maxBwd - 1
                                    val sb = Vector.sub (BrotliDict.sizeBits, copyLen)
                                    val mask = Word.toInt (Word.- (Word.<< (0w1, Word.fromInt sb), 0w1))
                                    val wordId = Word.toInt (Word.andb (Word.fromInt dictIdx, Word.fromInt mask))
                                    val transId = Word.toInt (Word.>> (Word.fromInt dictIdx, Word.fromInt sb))
                                    val () = if transId < 0 orelse transId >= 121 then
                                               fail ("BROTLI-DICT-TRANS", "invalid static dictionary transform index", !(#pos r))
                                             else ()
                                    val wordBytes = BrotliDict.transformWord (copyLen, wordId, transId)
                                    val wLen = Word8Vector.length wordBytes
                                    val () = if wLen > remAfterLits then
                                               fail ("BROTLI-MLEN", "dictionary word exceeds meta-block length", !(#pos r))
                                             else ()
                                    val bitPosAfter = !(#pos r) * 8 - !(#bitCnt r)
                                    val () =
                                      if insLen = 0 andalso wLen = 0 andalso bitPosAfter = bitPosBefore then
                                        fail ("BROTLI-CORRUPT", "zero-progress brotli command", !(#pos r))
                                      else ()
                                    val () = emitVec wordBytes
                                  in cmdLoop (remAfterLits - wLen) end
                              end
                          end
                      val () = cmdLoop mlen
                    in if isLast = 1 then () else metaLoop () end
                end
            end
        end
      val () = metaLoop ()
      val () = alignToByte r
      val consumed = !(#pos r) - (!(#bitCnt r) div 8)
      val () =
        if rejectTrailing andalso consumed < #len r then
          fail ("BROTLI-TRAILING", "trailing garbage after brotli stream", consumed)
        else ()
    in (ByteBuf.toVector outBuf, consumed) end

  fun decompressWith (opts : decode_options) (input : Word8Vector.vector) : Word8Vector.vector =
    #1 (decompressInternal (opts, true, input))

  fun decompressWithLimit maxOut v =
    decompressWith {maxOutput = Option.map IntInf.fromInt maxOut, maxWindowBytes = SOME defaultMaxWindowBytes} v

  fun decompress v = decompressWith defaultDecodeOptions v

  (* ---- RFC 7932 Brotli Encoder (Uncompressed + LZ77 + Canonical Huffman Compressed Meta-Blocks!) ---- *)

  type bw = {
    buf : ByteBuf.t,
    bitBuf : Word64.word ref,
    bitCnt : int ref
  }

  fun newBw cap : bw = {buf = ByteBuf.new cap, bitBuf = ref 0w0, bitCnt = ref 0}

  fun writeBits (w : bw, v : int, n : int) =
    if n = 0 then ()
    else
      let
        val () = #bitBuf w := Word64.orb (!(#bitBuf w), Word64.<< (Word64.fromInt v, Word.fromInt (!(#bitCnt w))))
        val () = #bitCnt w := !(#bitCnt w) + n
        fun flush () =
          if !(#bitCnt w) < 8 then ()
          else
            (ByteBuf.pushByte (#buf w, Word8.fromInt (Word64.toInt (Word64.andb (!(#bitBuf w), 0wxFF))));
             #bitBuf w := Word64.>> (!(#bitBuf w), 0w8);
             #bitCnt w := !(#bitCnt w) - 8;
             flush ())
      in flush () end

  fun bwAlign (w : bw) =
    if !(#bitCnt w) > 0 then
      (ByteBuf.pushByte (#buf w, Word8.fromInt (Word64.toInt (Word64.andb (!(#bitBuf w), 0wxFF))));
       #bitBuf w := 0w0; #bitCnt w := 0)
    else ()

  fun bwPushBytes (w : bw, v : Word8Vector.vector, off : int, len : int) =
    (bwAlign w; ByteBuf.pushSlice (#buf w, Word8VectorSlice.slice (v, off, SOME len)))

  (* Write an uncompressed non-last meta-block of 1..65536 bytes (exact RFC 7932 s.9.2) *)
  fun emitUncompressedMetaBlock (w : bw, data : Word8Vector.vector, off : int, len : int) =
    (writeBits (w, 0, 1);           (* ISLAST = 0 *)
     writeBits (w, 0, 2);           (* MNIBBLES = 0 -> 4 nibbles = 16 bits *)
     writeBits (w, len - 1, 16);    (* MLEN - 1 *)
     writeBits (w, 1, 1);           (* ISUNCOMPRESSED = 1 *)
     bwPushBytes (w, data, off, len))

  fun emitLastEmptyMetaBlock (w : bw) =
    (writeBits (w, 1, 1); (* ISLAST = 1 *)
     writeBits (w, 1, 1); (* ISLASTEMPTY = 1 *)
     bwAlign w)

  (* Write an RFC 7932 prefix code (simple for 1..4 symbols, complex with flat CL code otherwise).
     Returns a fresh emit-length array (with 0-bit length for 0/1-symbol simple codes!). *)
  fun writePrefixCode (w : bw, origLens : int array, alphaSize : int) : int array =
    let
      val active = ref ([] : int list)
      fun collect i = if i = alphaSize then () else (if Array.sub (origLens, i) > 0 then active := i :: !active else (); collect (i + 1))
      val () = collect 0
      val syms = List.rev (!active)
      val n = length syms
      val emitLens = Array.array (alphaSize, 0)
    in
      if n = 0 then
        (* 1-symbol simple code for symbol 0 (0 bits per symbol) *)
        (writeBits (w, 1, 2); writeBits (w, 0, 2); writeBits (w, 0, ceilLog2 alphaSize); emitLens)
      else if n = 1 then
        (* 1-symbol simple code for hd syms (0 bits per symbol in RFC 7932!) *)
        (writeBits (w, 1, 2); writeBits (w, 0, 2); writeBits (w, hd syms, ceilLog2 alphaSize); emitLens)
      else if n = 2 then
        let val s0 = hd syms val s1 = hd (tl syms) val ab = ceilLog2 alphaSize
        in
          Array.update (emitLens, s0, 1); Array.update (emitLens, s1, 1);
          writeBits (w, 1, 2); writeBits (w, 1, 2); writeBits (w, s0, ab); writeBits (w, s1, ab);
          emitLens
        end
      else if n = 3 then
        (case syms of
           [s0, s1, s2] =>
             let val ab = ceilLog2 alphaSize
             in
               Array.update (emitLens, s0, 1); Array.update (emitLens, s1, 2); Array.update (emitLens, s2, 2);
               writeBits (w, 1, 2); writeBits (w, 2, 2);
               writeBits (w, s0, ab); writeBits (w, s1, ab); writeBits (w, s2, ab);
               emitLens
             end
         | _ => emitLens)
      else if n = 4 then
        (case syms of
           [s0, s1, s2, s3] =>
             let val ab = ceilLog2 alphaSize
             in
               Array.update (emitLens, s0, 2); Array.update (emitLens, s1, 2); Array.update (emitLens, s2, 2); Array.update (emitLens, s3, 2);
               writeBits (w, 1, 2); writeBits (w, 3, 2);
               writeBits (w, s0, ab); writeBits (w, s1, ab); writeBits (w, s2, ab); writeBits (w, s3, ab);
               writeBits (w, 0, 1);
               emitLens
             end
         | _ => emitLens)
      else
        (* Complex prefix code using fixed 4-bit code lengths for CL symbols 0..15 (Kraft sum = 16 * 1/16 = 1!) *)
        let
          val () = writeBits (w, 0, 2) (* HSKIP = 0 *)
          fun emitCl i =
            if i = 18 then ()
            else
              let val sym = Vector.sub (clOrder, i)
              in
                if sym >= 16 then writeBits (w, 0, 2) (* length 0 *)
                else writeBits (w, 1, 2);             (* length 4 *)
                emitCl (i + 1)
              end
          val () = emitCl 0
          val symSpace = ref 32768
          fun emitSymLens i =
            if i >= alphaSize orelse !symSpace <= 0 then ()
            else
              let val l = Array.sub (origLens, i)
              in
                Array.update (emitLens, i, l);
                writeBits (w, DeflateHuff.reverseBits (l, 4), 4);
                if l > 0 then symSpace := !symSpace - Word.toInt (Word.>> (0w32768, Word.fromInt l)) else ();
                emitSymLens (i + 1)
              end
          val () = emitSymLens 0
        in emitLens end
    end

  fun encodeInsertCode (len : int) : int * int * int =
    let
      fun find i =
        let val (base, eb) = Vector.sub (insertTable, i)
            val span = Word.toInt (Word.<< (0w1, Word.fromInt eb))
        in if i = 23 orelse len < base + span then (i, len - base, eb) else find (i + 1) end
    in find 0 end

  fun encodeCopyCode (len : int) : int * int * int =
    let
      fun find i =
        let val (base, eb) = Vector.sub (copyTable, i)
            val span = Word.toInt (Word.<< (0w1, Word.fromInt eb))
        in if i = 23 orelse len < base + span then (i, len - base, eb) else find (i + 1) end
    in find 0 end

  fun makeCmdCode (insCode : int, copyCode : int) : int =
    let
      val ir = insCode div 8
      val cr = copyCode div 8
      val rangeIdx =
        case (ir, cr) of
          (0, 0) => 2 | (0, 1) => 3 | (1, 0) => 4 | (1, 1) => 5
        | (0, 2) => 6 | (2, 0) => 7 | (1, 2) => 8 | (2, 1) => 9
        | _ => 10
    in rangeIdx * 64 + (insCode mod 8) * 8 + (copyCode mod 8) end

  (* NPOSTFIX=0, NDIRECT=0: distance d >= 1 -> dcode >= 16 *)
  fun encodeDistCode (dist : int) : int * int * int =
    let
      val d = dist + 3
      fun findBits b =
        if d < Word.toInt (Word.<< (0w4, Word.fromInt b)) then b else findBits (b + 1)
      val nbits = findBits 1
      val half = Word.toInt (Word.andb (Word.>> (Word.fromInt d, Word.fromInt nbits), 0w1))
      val base = Word.toInt (Word.<< (Word.fromInt (2 + half), Word.fromInt nbits))
      val hcode = (nbits - 1) * 2 + half
    in (16 + hcode, d - base, nbits) end

  (* Compress one chunk (1..65536 bytes) using hash-chain LZ77 + RFC 7932 canonical Huffman;
     falls back to uncompressed meta-block if compressed output isn't smaller! *)
  fun emitCompressedMetaBlock (w : bw, data : Word8Vector.vector, off : int, len : int) =
    if len < 24 then emitUncompressedMetaBlock (w, data, off, len)
    else
      let
        (* Hash-chain LZ77 emitting (litStart, litLen, copyLen, dist) commands *)
        val hashSize = 4096
        val hashHead = Array.array (hashSize, ~1)
        fun h4 p =
          let
            val b0 = Word8.toInt (Word8Vector.sub (data, p))
            val b1 = Word8.toInt (Word8Vector.sub (data, p + 1))
            val b2 = Word8.toInt (Word8Vector.sub (data, p + 2))
            val b3 = Word8.toInt (Word8Vector.sub (data, p + 3))
          in ((b0 * 131 + b1) * 131 + b2 * 17 + b3) mod hashSize end
        val endPos = off + len
        datatype token = Tok of {litOff : int, litLen : int, copyLen : int, dist : int}
        val tokensRev = ref ([] : token list)
        fun scan (pos, anchor) =
          if pos + 4 > endPos then
            if anchor < endPos then
              (* Final literal-only command (copyLen dummy = 2, remAfterLits = 0 stops before copy!) *)
              tokensRev := Tok {litOff = anchor, litLen = endPos - anchor, copyLen = 0, dist = 0} :: !tokensRev
            else ()
          else
            let
              val hv = h4 pos
              val cand = Array.sub (hashHead, hv)
              val () = Array.update (hashHead, hv, pos)
              val dist = pos - cand
            in
              if cand >= off andalso dist >= 1 andalso dist <= 32768 then
                let
                  fun matchLen m =
                    if pos + m >= endPos orelse m >= 2000 then m
                    else if Word8Vector.sub (data, cand + m) = Word8Vector.sub (data, pos + m) then matchLen (m + 1)
                    else m
                  val ml = matchLen 0
                in
                  if ml >= 4 then
                    (tokensRev := Tok {litOff = anchor, litLen = pos - anchor, copyLen = ml, dist = dist} :: !tokensRev;
                     scan (pos + ml, pos + ml))
                  else scan (pos + 1, anchor)
                end
              else scan (pos + 1, anchor)
            end
        val () = scan (off, off)
        val tokens = List.rev (!tokensRev)

        val litFreq = Array.array (256, 0)
        val cmdFreq = Array.array (704, 0)
        val distFreq = Array.array (64, 0)
        val () = List.app (fn Tok {litOff, litLen, copyLen, dist} =>
          let
            fun countL i =
              if i = litLen then ()
              else (let val b = Word8.toInt (Word8Vector.sub (data, litOff + i))
                    in Array.update (litFreq, b, Array.sub (litFreq, b) + 1) end; countL (i + 1))
            val () = countL 0
            val (ic, _, _) = encodeInsertCode litLen
            val (cc, _, _) = encodeCopyCode (if copyLen = 0 then 2 else copyLen)
            val cmd = makeCmdCode (ic, cc)
            val () = Array.update (cmdFreq, cmd, Array.sub (cmdFreq, cmd) + 1)
            val () =
              if copyLen > 0 then
                let val (dc, _, _) = encodeDistCode dist
                in Array.update (distFreq, dc, Array.sub (distFreq, dc) + 1) end
              else ()
          in () end) tokens

        val litLens = DeflateHuff.buildCodeLengths (litFreq, 15)
        val cmdLens = DeflateHuff.buildCodeLengths (cmdFreq, 15)
        val distLens = DeflateHuff.buildCodeLengths (distFreq, 15)

        (* Measure into a temporary bit writer; if larger than uncompressed, fall back! *)
        val tmp = newBw (len + 64)
        val () = writeBits (tmp, 0, 1)           (* ISLAST = 0 *)
        val () = writeBits (tmp, 0, 2)           (* MNIBBLES = 0 (16-bit) *)
        val () = writeBits (tmp, len - 1, 16)    (* MLEN - 1 *)
        val () = writeBits (tmp, 0, 1)           (* ISUNCOMPRESSED = 0 *)
        val () = writeBits (tmp, 0, 1)           (* NBLTYPESL = 1 *)
        val () = writeBits (tmp, 0, 1)           (* NBLTYPESI = 1 *)
        val () = writeBits (tmp, 0, 1)           (* NBLTYPESD = 1 *)
        val () = writeBits (tmp, 0, 2)           (* NPOSTFIX = 0 *)
        val () = writeBits (tmp, 0, 4)           (* NDIRECT = 0 *)
        val () = writeBits (tmp, 0, 2)           (* context mode = LSB6 *)
        val () = writeBits (tmp, 0, 1)           (* NTREESL = 1 *)
        val () = writeBits (tmp, 0, 1)           (* NTREESD = 1 *)
        val emitLitLens = writePrefixCode (tmp, litLens, 256)
        val emitCmdLens = writePrefixCode (tmp, cmdLens, 704)
        val emitDistLens = writePrefixCode (tmp, distLens, 64)
        val litCodes = DeflateHuff.buildEncodeCodes (emitLitLens, 15)
        val cmdCodes = DeflateHuff.buildEncodeCodes (emitCmdLens, 15)
        val distCodes = DeflateHuff.buildEncodeCodes (emitDistLens, 15)

        val () = List.app (fn Tok {litOff, litLen, copyLen, dist} =>
          let
            val (ic, iExtra, iEb) = encodeInsertCode litLen
            val (cc, cExtra, cEb) = encodeCopyCode (if copyLen = 0 then 2 else copyLen)
            val cmd = makeCmdCode (ic, cc)
            val () = writeBits (tmp, Array.sub (cmdCodes, cmd), Array.sub (emitCmdLens, cmd))
            val () = writeBits (tmp, iExtra, iEb)
            val () = writeBits (tmp, cExtra, cEb)
            fun emitL i =
              if i = litLen then ()
              else (let val b = Word8.toInt (Word8Vector.sub (data, litOff + i))
                    in writeBits (tmp, Array.sub (litCodes, b), Array.sub (emitLitLens, b)) end; emitL (i + 1))
            val () = emitL 0
            val () =
              if copyLen > 0 then
                let val (dc, dExtra, dEb) = encodeDistCode dist
                in writeBits (tmp, Array.sub (distCodes, dc), Array.sub (emitDistLens, dc)); writeBits (tmp, dExtra, dEb) end
              else ()
          in () end) tokens

        val estBytes = ByteBuf.length (#buf tmp) + (if !(#bitCnt tmp) > 0 then 1 else 0)
      in
        if estBytes >= len then
          emitUncompressedMetaBlock (w, data, off, len)
        else
          (* Re-emit into actual bit writer w so bit alignment is preserved continuously! *)
          (writeBits (w, 0, 1); writeBits (w, 0, 2); writeBits (w, len - 1, 16); writeBits (w, 0, 1);
           writeBits (w, 0, 1); writeBits (w, 0, 1); writeBits (w, 0, 1);
           writeBits (w, 0, 2); writeBits (w, 0, 4); writeBits (w, 0, 2);
           writeBits (w, 0, 1); writeBits (w, 0, 1);
           ignore (writePrefixCode (w, litLens, 256));
           ignore (writePrefixCode (w, cmdLens, 704));
           ignore (writePrefixCode (w, distLens, 64));
           List.app (fn Tok {litOff, litLen, copyLen, dist} =>
             let
               val (ic, iExtra, iEb) = encodeInsertCode litLen
               val (cc, cExtra, cEb) = encodeCopyCode (if copyLen = 0 then 2 else copyLen)
               val cmd = makeCmdCode (ic, cc)
               val () = writeBits (w, Array.sub (cmdCodes, cmd), Array.sub (emitCmdLens, cmd))
               val () = writeBits (w, iExtra, iEb)
               val () = writeBits (w, cExtra, cEb)
               fun emitL i =
                 if i = litLen then ()
                 else (let val b = Word8.toInt (Word8Vector.sub (data, litOff + i))
                       in writeBits (w, Array.sub (litCodes, b), Array.sub (emitLitLens, b)) end; emitL (i + 1))
               val () = emitL 0
               val () =
                 if copyLen > 0 then
                   let val (dc, dExtra, dEb) = encodeDistCode dist
                   in writeBits (w, Array.sub (distCodes, dc), Array.sub (emitDistLens, dc)); writeBits (w, dExtra, dEb) end
                 else ()
             in () end) tokens)
      end

  fun compress level data =
    let
      val n = Word8Vector.length data
      val w = newBw (n + 16)
      (* WBITS = 16 -> single 0 bit! *)
      val () = writeBits (w, 0, 1)
      fun lp off =
        if off >= n then ()
        else
          let val take = Int.min (65536, n - off)
          in
            (case level of
               Deflate.Store => emitUncompressedMetaBlock (w, data, off, take)
             | _ => emitCompressedMetaBlock (w, data, off, take));
            lp (off + take)
          end
      val () = lp 0
      val () = emitLastEmptyMetaBlock w
    in ByteBuf.toVector (#buf w) end

  (* ---- Streaming Inflater & Deflater ---- *)

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type inflater = {
    opts : decode_options,
    inChunks : Word8Vector.vector list ref,
    inBytes : IntInf.int ref,
    totalOut : IntInf.int ref,
    done : bool ref,
    failed : {code : string, message : string, byteOffset : int} option ref
  }

  fun newInflater opts : inflater =
    (validateDecodeOpts opts;
     {opts = opts,
      inChunks = ref [],
      inBytes = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      done = ref false,
      failed = ref NONE})

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#inBytes inf),
     totalOut = !(#totalOut inf),
     finished = !(#done inf)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    case !(#failed inf) of
      SOME {code, message, byteOffset} => fail (code, message, byteOffset)
    | NONE =>
      if !(#done inf) then {consumed = 0, finished = true}
      else
        let
          val n = Word8VectorSlice.length sl
          val prevLen = IntInf.toInt (!(#inBytes inf)) handle Overflow => 0
          val () =
            if n > 0 then
              (#inChunks inf := Word8VectorSlice.vector sl :: !(#inChunks inf);
               #inBytes inf := IntInf.+ (!(#inBytes inf), IntInf.fromInt n))
            else ()
          val full = Word8Vector.concat (List.rev (!(#inChunks inf)))
          val res =
            if Word8Vector.length full = 0 then NONE
            else
              (SOME (decompressInternal (#opts inf, false, full)))
              handle Deflate.CompressError {code = "TRUNCATED", ...} => NONE
                   | Deflate.CompressError (e as {code, message, byteOffset}) =>
                       (#failed inf := SOME e; fail (code, message, byteOffset))
        in
          case res of
            NONE => {consumed = n, finished = false}
          | SOME (out, totalConsumed) =>
              let
                val sliceConsumed = Int.max (0, Int.min (n, totalConsumed - prevLen))
                val unused = n - sliceConsumed
              in
                #inBytes inf := IntInf.- (!(#inBytes inf), IntInf.fromInt unused);
                #done inf := true;
                #inChunks inf := [];
                #totalOut inf := IntInf.fromInt (Word8Vector.length out);
                if Word8Vector.length out > 0 then emit (Word8VectorSlice.full out) else ();
                {consumed = sliceConsumed, finished = true}
              end
        end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    case !(#failed inf) of
      SOME {code, message, byteOffset} => fail (code, message, byteOffset)
    | NONE =>
      if !(#done inf) then {out = Word8Vector.fromList [], consumed = 0, finished = true}
      else
        let
          val n = Word8VectorSlice.length sl
          val () =
            if n > 0 then
              (#inChunks inf := Word8VectorSlice.vector sl :: !(#inChunks inf);
               #inBytes inf := IntInf.+ (!(#inBytes inf), IntInf.fromInt n))
            else ()
        in {out = Word8Vector.fromList [], consumed = n, finished = false} end

  fun finishInflate (inf : inflater) =
    case !(#failed inf) of
      SOME {code, message, byteOffset} => fail (code, message, byteOffset)
    | NONE =>
      if !(#done inf) then Word8Vector.fromList []
      else
        let
          val raw = Word8Vector.concat (List.rev (!(#inChunks inf)))
          val () = #inChunks inf := []
          val out =
            decompressWith (#opts inf) raw
            handle Deflate.CompressError (e as {code, message, byteOffset}) =>
              (#failed inf := SOME e; fail (code, message, byteOffset))
          val () = #done inf := true
          val () = #totalOut inf := IntInf.fromInt (Word8Vector.length out)
        in out end

  type deflater = {
    level : Deflate.level,
    w : bw,
    started : bool ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    done : bool ref
  }

  fun newDeflater level : deflater = {
    level = level,
    w = newBw 256,
    started = ref false,
    totalIn = ref 0,
    totalOut = ref 0,
    done = ref false
  }

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#done d)}

  fun drainBw (w : bw) =
    let val v = ByteBuf.toVector (#buf w)
        val () = ByteBuf.clear (#buf w)
    in v end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) =
    if !(#done d) then fail ("BROTLI-FINISHED", "brotli deflater already finished", 0)
    else
      let
        val () = if not (!(#started d)) then (#started d := true; writeBits (#w d, 0, 1)) else ()
        val v = Word8VectorSlice.vector sl
        val n = Word8Vector.length v
        val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt n)
        fun lp off =
          if off >= n then ()
          else
            let val take = Int.min (65536, n - off)
            in
              (case #level d of
                 Deflate.Store => emitUncompressedMetaBlock (#w d, v, off, take)
               | _ => emitCompressedMetaBlock (#w d, v, off, take));
              lp (off + take)
            end
        val () = lp 0
        val out = drainBw (#w d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end

  fun finishDeflate (d : deflater) =
    if !(#done d) then fail ("BROTLI-FINISHED", "brotli deflater already finished", 0)
    else
      let
        val () = #done d := true
        val () = if not (!(#started d)) then (#started d := true; writeBits (#w d, 0, 1)) else ()
        val () = emitLastEmptyMetaBlock (#w d)
        val out = drainBw (#w d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
      in out end
end
