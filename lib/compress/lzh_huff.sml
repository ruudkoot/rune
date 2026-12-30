(* Shared internal MSB-first 3-tree canonical Huffman + LZSS streaming core
   used by both `ArjLz` (ARJ Methods 1-3) and `Lzh` (-lh4-..-lh7-, -lhx-,
   -lk7-). Not exported in library.build (docs/plans/lib/lha.md, M2). *)
structure LzhHuff =
struct
  val threshold = 3
  val maxMatch = 256
  val cbit = 9
  val tbit = 5

  val mask32Table : Word32.word vector =
    Vector.tabulate (33, fn k =>
      if k = 0 then 0w0
      else if k = 32 then 0wxFFFFFFFF
      else Word32.- (Word32.<< (0w1, Word.fromInt k), 0w1))

  fun mask32 k = Vector.sub (mask32Table, k)

  val pow2Table : int vector =
    Vector.tabulate (21, fn k => Word.toInt (Word.<< (0w1, Word.fromInt k)))

  fun pow2 k = Vector.sub (pow2Table, k)

  fun fail (code, msg) =
    raise Deflate.CompressError {byteOffset = 0, code = code, message = msg}

  (* ---- MSB-first canonical Huffman decode table ---- *)

  type huff_table = {
    nchar : int,
    tableBits : int,
    singleSym : int option,
    lens : int vector,
    table : int vector,
    left : int vector,
    right : int vector
  }

  val emptyHuffTable : huff_table = {
    nchar = 0,
    tableBits = 8,
    singleSym = SOME 0,
    lens = Vector.fromList [],
    table = Vector.fromList [],
    left = Vector.fromList [],
    right = Vector.fromList []
  }

  fun makeSingleTable (errCode : string, nchar : int, sym : int) : huff_table =
    if sym < 0 orelse sym >= nchar then
      fail (errCode, "single-symbol Huffman code out of range")
    else
      {nchar = nchar,
       tableBits = 8,
       singleSym = SOME sym,
       lens = Vector.tabulate (nchar, fn _ => 0),
       table = Vector.fromList [],
       left = Vector.fromList [],
       right = Vector.fromList []}

  fun makeHuffTable {errCode : string, nchar : int, bitlen : int array,
                     tableBits : int, allowIncomplete : bool} : huff_table =
    let
      val count = Array.array (17, 0)
      fun countLoop i =
        if i >= nchar then ()
        else
          let val l = Array.sub (bitlen, i)
          in
            if l < 0 orelse l > 16 then
              fail (errCode, "Huffman code length out of range 0..16")
            else if l > 0 then
              Array.update (count, l, Array.sub (count, l) + 1)
            else ();
            countLoop (i + 1)
          end
      val () = countLoop 0

      val start = Array.array (18, 0)
      fun startLoop i =
        if i > 16 then ()
        else
          let
            val s = Array.sub (start, i)
            val c = Array.sub (count, i)
          in
            Array.update (start, i + 1, s + c * pow2 (16 - i));
            startLoop (i + 1)
          end
      val () = startLoop 1
      val totalWeight = Array.sub (start, 17)
      val () =
        if totalWeight > 65536 orelse totalWeight = 0 then
          fail (errCode, "oversubscribed or empty Huffman tree")
        else if not allowIncomplete andalso totalWeight <> 65536 then
          fail (errCode, "incomplete Huffman tree")
        else ()

      val jutbits = 16 - tableBits
      val tableSize = pow2 tableBits
      val weight = Array.array (17, 0)
      fun weightLoop i =
        if i > 16 then ()
        else
          (if i <= tableBits then
             (Array.update (start, i, Array.sub (start, i) div pow2 jutbits);
              Array.update (weight, i, pow2 (tableBits - i)))
           else
             Array.update (weight, i, pow2 (16 - i));
           weightLoop (i + 1))
      val () = weightLoop 1

      val table = Array.array (tableSize, ~1)
      val maxNodes = nchar + nchar * (16 - tableBits) + 4
      val left = Array.array (maxNodes, ~1)
      val right = Array.array (maxNodes, ~1)
      val avail = ref nchar
      val mask = pow2 (15 - tableBits)

      fun fillCh ch =
        if ch >= nchar then ()
        else
          let val len = Array.sub (bitlen, ch)
          in
            if len = 0 then fillCh (ch + 1)
            else
              let
                val k0 = Array.sub (start, len)
                val nextcode = k0 + Array.sub (weight, len)
                val () =
                  if len <= tableBits then
                    let
                      val () =
                        if nextcode > tableSize then
                          fail (errCode, "Huffman primary table overflow")
                        else ()
                      fun fillTbl j =
                        if j >= nextcode then ()
                        else (Array.update (table, j, ch); fillTbl (j + 1))
                    in
                      fillTbl k0
                    end
                  else
                    let
                      val topIdx = k0 div pow2 jutbits
                      fun ensureNode (curVal : int) : int =
                        if curVal >= nchar then curVal
                        else
                          let val nd = !avail
                          in
                            if nd >= maxNodes then
                              fail (errCode, "Huffman overflow tree exhausted")
                            else
                              (avail := nd + 1;
                               Array.update (left, nd, ~1);
                               Array.update (right, nd, ~1);
                               nd)
                          end
                      val rootNode =
                        let val v = Array.sub (table, topIdx)
                        in
                          if v >= nchar then v
                          else
                            let val nd = ensureNode ~1
                            in Array.update (table, topIdx, nd); nd end
                        end
                      fun descend (node, k, rem) =
                        let
                          val isRight = Word.andb (Word.fromInt k, Word.fromInt mask) <> 0w0
                          val kNext = (k * 2) mod 65536
                        in
                          if rem = 1 then
                            if isRight then Array.update (right, node, ch)
                            else Array.update (left, node, ch)
                          else
                            let
                              val child0 = if isRight then Array.sub (right, node) else Array.sub (left, node)
                              val child =
                                if child0 >= nchar then child0
                                else
                                  let val nd = ensureNode ~1
                                  in
                                    (if isRight then Array.update (right, node, nd)
                                     else Array.update (left, node, nd));
                                    nd
                                  end
                            in
                              descend (child, kNext, rem - 1)
                            end
                        end
                    in
                      descend (rootNode, k0, len - tableBits)
                    end
                val () = Array.update (start, len, nextcode)
              in
                fillCh (ch + 1)
              end
          end
      val () = fillCh 0
    in
      {nchar = nchar,
       tableBits = tableBits,
       singleSym = NONE,
       lens = Vector.tabulate (nchar, fn i => Array.sub (bitlen, i)),
       table = Array.vector table,
       left = Array.vector left,
       right = Array.vector right}
    end

  (* ---- Streaming 3-Tree MSB-First Huffman + LZSS Decoder ---- *)

  type decode_params = {
    ringSize : int,
    maxDist : int,
    nc : int,
    nt : int,
    pbit : int,
    np : int,
    initialFill : Word8.word,
    zeroBlockIs65536 : bool,
    allowIncomplete : bool,
    strictDistances : bool,
    lharkMode : bool,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    errTableCode : string,
    errDistCode : string
  }

  datatype pt_phase =
      PtReadCount
    | PtReadSingle
    | PtReadLen3
    | PtReadLenOnes of int
    | PtReadSpecialSkip

  datatype c_phase =
      CReadCount
    | CReadSingle
    | CReadSym
    | CReadZero4
    | CReadZero9

  datatype huff_state =
      HReadBlockSize
    | HReadT of {phase : pt_phase, n : int, idx : int, lens : int array}
    | HReadC of {phase : c_phase, n : int, idx : int, lens : int array}
    | HReadP of {phase : pt_phase, n : int, idx : int, lens : int array}
    | HDecodeSym
    | HDecodeLharkLenExtra of {code : int, numBits : int}
    | HDecodeDistSym of int
    | HDecodeDistExtra of {matchLen : int, extraBits : int, baseDist : int}
    | HDone

  type inflater = {
    params : decode_params,
    ring : Word8Array.array,
    ringPos : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    bits : Word32.word ref,
    nbits : int ref,
    finished : bool ref,
    state : huff_state ref,
    blockRem : int ref,
    tTable : huff_table ref,
    cTable : huff_table ref,
    pTable : huff_table ref
  }

  fun newInflater (params : decode_params) : inflater =
    let
      val exp = #expectedSize params
      val () =
        if IntInf.< (exp, 0) then fail ("INVALID-LIMIT", "negative expectedSize")
        else ()
      val () =
        case #maxOutput params of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput") else ()
        | NONE => ()
      val initDone = (exp = IntInf.fromInt 0)
    in
      {params = params,
       ring = Word8Array.array (#ringSize params, #initialFill params),
       ringPos = ref 0,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       bits = ref 0w0,
       nbits = ref 0,
       finished = ref initDone,
       state = ref (if initDone then HDone else HReadBlockSize),
       blockRem = ref 0,
       tTable = ref emptyHuffTable,
       cTable = ref emptyHuffTable,
       pTable = ref emptyHuffTable}
    end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    let
      val p = #params inf
      val inLen = Word8VectorSlice.length sl
      val inPos = ref 0
      val bitsR = #bits inf
      val nbitsR = #nbits inf
      val totalInR = #totalIn inf
      val totalOutR = #totalOut inf
      val ring = #ring inf
      val ringPosR = #ringPos inf
      val rSize = #ringSize p
      val maxDist = #maxDist p
      val expSize = #expectedSize p
      val maxOutOpt = #maxOutput p
      val strictDist = #strictDistances p
      val allowInc = #allowIncomplete p
      val lharkMode = #lharkMode p
      val errTbl = #errTableCode p
      val errDist = #errDistCode p
      val nc = #nc p
      val nt = #nt p
      val np = #np p
      val pbit = #pbit p
      val finR = #finished inf
      val state = #state inf
      val blockRem = #blockRem inf
      val tTable = #tTable inf
      val cTable = #cTable inf
      val pTable = #pTable inf

      val outCap = 8192
      val outArr = Word8Array.array (outCap, 0w0)
      val outLen = ref 0

      fun flushOut () =
        let val n = !outLen
        in
          if n > 0 then
            let val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME n))
            in
              outLen := 0;
              emit (Word8VectorSlice.full vec)
            end
          else ()
        end

      fun emitByte (b : Word8.word) =
        let
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt 1)
          val () =
            case maxOutOpt of
              SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "output exceeds maxOutput") else ()
            | NONE => ()
          val () =
            if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "stream exceeds expectedSize")
            else ()
          val rp = !ringPosR
          val () = Word8Array.update (ring, rp, b)
          val rp' = rp + 1
          val () = ringPosR := (if rp' >= rSize then 0 else rp')
          val () = totalOutR := nextOut
          val op0 = !outLen
          val () = Word8Array.update (outArr, op0, b)
          val op1 = op0 + 1
          val () = outLen := op1
        in
          if op1 >= outCap then flushOut () else ()
        end

      fun emitMatch (dist : int, len : int) =
        let
          val () =
            if dist < 1 orelse dist > maxDist then
              fail (errDist, "back-reference distance out of window range")
            else ()
          val () =
            if strictDist andalso IntInf.> (IntInf.fromInt dist, !totalOutR) then
              fail (errDist, "back-reference points before start of stream")
            else ()
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt len)
          val () =
            case maxOutOpt of
              SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "output exceeds maxOutput") else ()
            | NONE => ()
          val () =
            if IntInf.> (nextOut, expSize) then
              fail ("OUTPUT-LIMIT", "match exceeds expectedSize")
            else ()
          fun cp rem =
            if rem <= 0 then ()
            else
              let
                val rp = !ringPosR
                val src0 = rp - dist
                val src = if src0 < 0 then src0 + rSize else src0
                val b = Word8Array.sub (ring, src)
              in
                emitByte b;
                cp (rem - 1)
              end
        in
          cp len
        end

      fun fillBits () =
        while !nbitsR <= 24 andalso !inPos < inLen do
          let
            val b = Word8.toLargeWord (Word8VectorSlice.sub (sl, !inPos))
            val b32 = Word32.fromLargeWord b
          in
            inPos := !inPos + 1;
            totalInR := IntInf.+ (!totalInR, IntInf.fromInt 1);
            bitsR := Word32.orb (Word32.<< (!bitsR, 0w8), b32);
            nbitsR := !nbitsR + 8
          end

      fun takeBits (k : int) : int option =
        (fillBits ();
         if !nbitsR < k then NONE
         else if k = 0 then SOME 0
         else
           let
             val nb = !nbitsR
             val shift = Word.fromInt (nb - k)
             val v = Word32.toInt (Word32.andb (Word32.>> (!bitsR, shift), mask32 k))
             val nb' = nb - k
           in
             nbitsR := nb';
             bitsR := Word32.andb (!bitsR, mask32 nb');
             SOME v
           end)

      fun decodeHuff (ht : huff_table) : int option =
        case #singleSym ht of
          SOME s => SOME s
        | NONE =>
            (fillBits ();
             let val nb = !nbitsR
             in
               if nb = 0 then NONE
               else
                 let
                   val tb = #tableBits ht
                   val nch = #nchar ht
                   val tbl = #table ht
                   val lft = #left ht
                   val rgt = #right ht
                   val lvec = #lens ht
                   val top16 =
                     if nb >= 16 then
                       Word32.toInt (Word32.andb (Word32.>> (!bitsR, Word.fromInt (nb - 16)), 0wxFFFF))
                     else
                       Word32.toInt (Word32.andb (Word32.<< (!bitsR, Word.fromInt (16 - nb)), 0wxFFFF))
                   val idx = top16 div pow2 (16 - tb)
                   val entry = Vector.sub (tbl, idx)
                   fun finishSym (sym : int) : int option =
                     if sym < 0 orelse sym >= nch then
                       fail (errTbl, "corrupt Huffman decode entry")
                     else
                       let val need = Vector.sub (lvec, sym)
                       in
                         if need = 0 then fail (errTbl, "zero-length code hit in multi-symbol tree")
                         else if need > nb then NONE
                         else
                           let val nb' = nb - need
                           in
                             nbitsR := nb';
                             bitsR := Word32.andb (!bitsR, mask32 nb');
                             SOME sym
                           end
                       end
                 in
                   if entry < 0 then
                     if nb < tb then NONE else fail (errTbl, "invalid codeword in incomplete Huffman tree")
                   else if entry < nch then
                     finishSym entry
                   else if nb <= tb then
                     NONE
                   else
                     let
                       fun walk (node, bitPos) =
                         if node < 0 then fail (errTbl, "invalid overflow codeword in Huffman tree")
                         else if node < nch then finishSym node
                         else if bitPos >= nb then NONE
                         else if bitPos >= 16 then fail (errTbl, "Huffman codeword exceeds 16 bits")
                         else
                           let
                             val shift = Word.fromInt (15 - bitPos)
                             val bit = Word.andb (Word.>> (Word.fromInt top16, shift), 0w1)
                             val nxt = if bit <> 0w0 then Vector.sub (rgt, node) else Vector.sub (lft, node)
                           in
                             walk (nxt, bitPos + 1)
                           end
                     in
                       walk (entry, tb)
                     end
                 end
             end)

      fun stepPt (nn, nbit, iSpecial, phase, n, idx, lens, onDone) =
        case phase of
          PtReadCount =>
            (case takeBits nbit of
               NONE => false
             | SOME cnt =>
                 if cnt = 0 then (state := onDone (PtReadSingle, 0, 0, lens); true)
                 else if cnt > nn then fail (errTbl, "PT table count exceeds alphabet size")
                 else (state := onDone (PtReadLen3, cnt, 0, lens); true))
        | PtReadSingle =>
            (case takeBits nbit of
               NONE => false
             | SOME sym =>
                 let val tbl = makeSingleTable (errTbl, nn, sym)
                 in
                   if iSpecial = 3 then
                     (tTable := tbl;
                      state := HReadC {phase = CReadCount, n = 0, idx = 0, lens = Array.array (nc, 0)})
                   else
                     (pTable := tbl;
                      state := HDecodeSym);
                   true
                 end)
        | PtReadLen3 =>
            if idx >= n then
              let
                fun zeroRest j = if j >= nn then () else (Array.update (lens, j, 0); zeroRest (j + 1))
                val () = zeroRest idx
                val tbl = makeHuffTable {errCode = errTbl, nchar = nn, bitlen = lens, tableBits = 8, allowIncomplete = allowInc}
              in
                if iSpecial = 3 then
                  (tTable := tbl;
                   state := HReadC {phase = CReadCount, n = 0, idx = 0, lens = Array.array (nc, 0)})
                else
                  (pTable := tbl;
                   state := HDecodeSym);
                true
              end
            else
              (case takeBits 3 of
                 NONE => false
               | SOME c =>
                   if c = 7 then (state := onDone (PtReadLenOnes 7, n, idx, lens); true)
                   else
                     let
                       val () = Array.update (lens, idx, c)
                       val idx' = idx + 1
                     in
                       if idx' = iSpecial then state := onDone (PtReadSpecialSkip, n, idx', lens)
                       else state := onDone (PtReadLen3, n, idx', lens);
                       true
                     end)
        | PtReadLenOnes c =>
            (case takeBits 1 of
               NONE => false
             | SOME b =>
                 if b = 1 then
                   if c >= 16 then fail (errTbl, "PT unary length exceeds 16")
                   else (state := onDone (PtReadLenOnes (c + 1), n, idx, lens); true)
                 else
                   let
                     val () = Array.update (lens, idx, c)
                     val idx' = idx + 1
                   in
                     if idx' = iSpecial then state := onDone (PtReadSpecialSkip, n, idx', lens)
                     else state := onDone (PtReadLen3, n, idx', lens);
                     true
                   end)
        | PtReadSpecialSkip =>
            (case takeBits 2 of
               NONE => false
             | SOME skip =>
                 let
                   val () = if idx + skip > nn then fail (errTbl, "PT special skip overruns table") else ()
                   fun zeroK k = if k >= skip then () else (Array.update (lens, idx + k, 0); zeroK (k + 1))
                   val () = zeroK 0
                 in
                   state := onDone (PtReadLen3, n, idx + skip, lens);
                   true
                 end)

      fun loop () =
        if !finR then ()
        else if !totalOutR = expSize then (finR := true; state := HDone)
        else
          let
            val progressed =
              case !state of
                HDone => (finR := true; false)
              | HReadBlockSize =>
                  (case takeBits 16 of
                     NONE => false
                   | SOME bs =>
                       if bs = 0 andalso not (#zeroBlockIs65536 p) then
                         fail (errTbl, "zero block size in Huffman stream")
                       else
                         (blockRem := (if bs = 0 then 65536 else bs);
                          state := HReadT {phase = PtReadCount, n = 0, idx = 0, lens = Array.array (nt, 0)};
                          true))
              | HReadT {phase, n, idx, lens} =>
                  stepPt (nt, tbit, 3, phase, n, idx, lens,
                          fn (ph, n', i', l) => HReadT {phase = ph, n = n', idx = i', lens = l})
              | HReadC {phase, n, idx, lens} =>
                  (case phase of
                     CReadCount =>
                       (case takeBits cbit of
                          NONE => false
                        | SOME cnt =>
                            if cnt = 0 then (state := HReadC {phase = CReadSingle, n = 0, idx = 0, lens = lens}; true)
                            else if cnt > nc then fail (errTbl, "C table count exceeds alphabet")
                            else (state := HReadC {phase = CReadSym, n = cnt, idx = 0, lens = lens}; true))
                   | CReadSingle =>
                       (case takeBits cbit of
                          NONE => false
                        | SOME sym =>
                            (cTable := makeSingleTable (errTbl, nc, sym);
                             state := HReadP {phase = PtReadCount, n = 0, idx = 0, lens = Array.array (np, 0)};
                             true))
                   | CReadSym =>
                       if idx >= n then
                         let
                           fun zeroRest j = if j >= nc then () else (Array.update (lens, j, 0); zeroRest (j + 1))
                           val () = zeroRest idx
                         in
                           cTable := makeHuffTable {errCode = errTbl, nchar = nc, bitlen = lens, tableBits = 12, allowIncomplete = allowInc};
                           state := HReadP {phase = PtReadCount, n = 0, idx = 0, lens = Array.array (np, 0)};
                           true
                         end
                       else
                         (case decodeHuff (!tTable) of
                            NONE => false
                          | SOME c =>
                              if c = 0 then
                                (Array.update (lens, idx, 0);
                                 state := HReadC {phase = CReadSym, n = n, idx = idx + 1, lens = lens};
                                 true)
                              else if c = 1 then
                                (state := HReadC {phase = CReadZero4, n = n, idx = idx, lens = lens}; true)
                              else if c = 2 then
                                (state := HReadC {phase = CReadZero9, n = n, idx = idx, lens = lens}; true)
                              else if c - 2 > 16 then
                                fail (errTbl, "C code length exceeds 16")
                              else
                                (Array.update (lens, idx, c - 2);
                                 state := HReadC {phase = CReadSym, n = n, idx = idx + 1, lens = lens};
                                 true))
                   | CReadZero4 =>
                       (case takeBits 4 of
                          NONE => false
                        | SOME extra =>
                            let
                              val run = extra + 3
                              val () = if idx + run > nc then fail (errTbl, "C zero run overruns alphabet") else ()
                              fun z k = if k >= run then () else (Array.update (lens, idx + k, 0); z (k + 1))
                              val () = z 0
                            in
                              state := HReadC {phase = CReadSym, n = n, idx = idx + run, lens = lens};
                              true
                            end)
                   | CReadZero9 =>
                       (case takeBits cbit of
                          NONE => false
                        | SOME extra =>
                            let
                              val run = extra + 20
                              val () = if idx + run > nc then fail (errTbl, "C long zero run overruns alphabet") else ()
                              fun z k = if k >= run then () else (Array.update (lens, idx + k, 0); z (k + 1))
                              val () = z 0
                            in
                              state := HReadC {phase = CReadSym, n = n, idx = idx + run, lens = lens};
                              true
                            end))
              | HReadP {phase, n, idx, lens} =>
                  stepPt (np, pbit, ~1, phase, n, idx, lens,
                          fn (ph, n', i', l) => HReadP {phase = ph, n = n', idx = i', lens = l})
              | HDecodeSym =>
                  if !blockRem <= 0 then
                    (state := HReadBlockSize; true)
                  else
                    (case decodeHuff (!cTable) of
                       NONE => false
                     | SOME sym =>
                         (blockRem := !blockRem - 1;
                          if sym < 256 then
                            (emitByte (Word8.fromInt sym);
                             if !totalOutR = expSize then (finR := true; state := HDone) else ();
                             true)
                          else if lharkMode then
                            if sym < 264 then
                              (state := HDecodeDistSym (sym - 256 + threshold); true)
                            else if sym < 288 then
                              (state := HDecodeLharkLenExtra {code = sym, numBits = (sym - 260) div 4}; true)
                            else
                              (state := HDecodeDistSym 514; true)
                          else
                            (state := HDecodeDistSym (sym - 256 + threshold); true)))
              | HDecodeLharkLenExtra {code, numBits} =>
                  (case takeBits numBits of
                     NONE => false
                   | SOME low =>
                       let val mLen = ((4 + (code mod 4)) * pow2 numBits) + low + 3
                       in state := HDecodeDistSym mLen; true end)
              | HDecodeDistSym mLen =>
                  (case decodeHuff (!pTable) of
                     NONE => false
                   | SOME j =>
                       if lharkMode then
                         if j < 4 then
                           (emitMatch (j + 1, mLen);
                            if !totalOutR = expSize then (finR := true; state := HDone)
                            else state := HDecodeSym;
                            true)
                         else if j >= np orelse j >= 32 then
                           fail (errDist, "LHARK distance symbol out of window range")
                         else
                           let
                             val eb = (j - 2) div 2
                             val base = (2 + (j mod 2)) * pow2 eb
                           in
                             if base >= maxDist then
                               fail (errDist, "back-reference distance out of window range")
                             else
                               (state := HDecodeDistExtra {matchLen = mLen, extraBits = eb, baseDist = base};
                                true)
                           end
                       else if j = 0 then
                         (emitMatch (1, mLen);
                          if !totalOutR = expSize then (finR := true; state := HDone)
                          else state := HDecodeSym;
                          true)
                       else if j = 1 then
                         (emitMatch (2, mLen);
                          if !totalOutR = expSize then (finR := true; state := HDone)
                          else state := HDecodeSym;
                          true)
                       else if j >= np then
                         fail (errTbl, "P distance symbol out of range")
                       else
                         let
                           val eb = j - 1
                           val base = pow2 eb
                         in
                           if base >= maxDist then
                             fail (errDist, "back-reference distance out of window range")
                           else
                             (state := HDecodeDistExtra {matchLen = mLen, extraBits = eb, baseDist = base};
                              true)
                         end)
              | HDecodeDistExtra {matchLen, extraBits, baseDist} =>
                  (case takeBits extraBits of
                     NONE => false
                   | SOME ex =>
                       let val dist = baseDist + ex + 1
                       in
                         emitMatch (dist, matchLen);
                         if !totalOutR = expSize then (finR := true; state := HDone)
                         else state := HDecodeSym;
                         true
                       end)
          in
            if progressed then loop () else ()
          end

      val () = if !finR then () else loop ()
      val () = flushOut ()
    in
      {consumed = !inPos, finished = !finR}
    end

  fun finishInflate (inf : inflater) : unit =
    if !(#finished inf) andalso !(#totalOut inf) = #expectedSize (#params inf) then ()
    else fail ("TRUNCATED", "truncated compressed stream")

  fun inflaterStats (inf : inflater) = {
    totalIn = !(#totalIn inf),
    totalOut = !(#totalOut inf),
    finished = !(#finished inf)
  }

  (* ---- Shared MSB-First Bit Writer & Canonical Length-Limited Code Builder ---- *)

  type bit_writer = {
    out : ByteBuf.t,
    bits : Word32.word ref,
    nbits : int ref
  }

  fun newBitWriter (cap : int) : bit_writer = {
    out = ByteBuf.new cap,
    bits = ref 0w0,
    nbits = ref 0
  }

  fun putBits (bw : bit_writer, n : int, v : int) : unit =
    if n = 0 then ()
    else
      let
        val bitsR = #bits bw
        val nbitsR = #nbits bw
        val masked = Word32.andb (Word32.fromInt v, mask32 n)
        val combined = Word32.orb (Word32.<< (!bitsR, Word.fromInt n), masked)
        val total = !nbitsR + n
        fun drain (b, nb) =
          if nb < 8 then (bitsR := Word32.andb (b, mask32 nb); nbitsR := nb)
          else
            let
              val nb' = nb - 8
              val byte = Word32.toInt (Word32.andb (Word32.>> (b, Word.fromInt nb'), 0wxFF))
            in
              ByteBuf.pushIntByte (#out bw, byte);
              drain (b, nb')
            end
      in
        drain (combined, total)
      end

  fun flushBitWriter (bw : bit_writer) : unit =
    let val nb = !(#nbits bw)
    in if nb > 0 then putBits (bw, 8 - nb, 0) else () end

  fun takeBitWriterBytes (bw : bit_writer) : Word8Vector.vector =
    let val v = ByteBuf.toVector (#out bw)
    in ByteBuf.clear (#out bw); v end

  fun makeHuffCode (nparm : int, freqIn : int array) : {root : int, lens : int array, codes : int array} =
    let
      val maxNodes = 2 * nparm
      val freq = Array.array (maxNodes, 0)
      val left = Array.array (maxNodes, 0)
      val right = Array.array (maxNodes, 0)
      val lens = Array.array (nparm, 0)
      val codes = Array.array (nparm, 0)
      val heap = Array.array (nparm + 2, 0)
      val heapSize = ref 0

      fun initLoop i =
        if i >= nparm then ()
        else
          let val f = Array.sub (freqIn, i)
          in
            Array.update (freq, i, f);
            if f > 0 then (heapSize := !heapSize + 1; Array.update (heap, !heapSize, i)) else ();
            initLoop (i + 1)
          end
      val () = initLoop 0
      val hs0 = !heapSize
    in
      if hs0 = 0 then {root = 0, lens = lens, codes = codes}
      else if hs0 = 1 then {root = Array.sub (heap, 1), lens = lens, codes = codes}
      else
        let
          fun downheap i =
            let
              val hs = !heapSize
              val k = Array.sub (heap, i)
              val fk = Array.sub (freq, k)
              fun loop pos =
                let val j0 = 2 * pos
                in
                  if j0 > hs then Array.update (heap, pos, k)
                  else
                    let
                      val j =
                        if j0 < hs andalso Array.sub (freq, Array.sub (heap, j0)) > Array.sub (freq, Array.sub (heap, j0 + 1))
                        then j0 + 1 else j0
                      val hj = Array.sub (heap, j)
                    in
                      if fk <= Array.sub (freq, hj) then Array.update (heap, pos, k)
                      else (Array.update (heap, pos, hj); loop j)
                    end
                end
            in loop i end

          fun buildHeap i = if i < 1 then () else (downheap i; buildHeap (i - 1))
          val () = buildHeap (hs0 div 2)

          val order = Array.array (nparm, 0)
          val orderLen = ref 0
          val avail = ref nparm

          fun merge () =
            let
              val i = Array.sub (heap, 1)
              val () = if i < nparm then (Array.update (order, !orderLen, i); orderLen := !orderLen + 1) else ()
              val () = Array.update (heap, 1, Array.sub (heap, !heapSize))
              val () = heapSize := !heapSize - 1
              val () = downheap 1

              val j = Array.sub (heap, 1)
              val () = if j < nparm then (Array.update (order, !orderLen, j); orderLen := !orderLen + 1) else ()

              val k = !avail
              val () = avail := k + 1
              val () = Array.update (freq, k, Array.sub (freq, i) + Array.sub (freq, j))
              val () = Array.update (left, k, i)
              val () = Array.update (right, k, j)
              val () = Array.update (heap, 1, k)
              val () = downheap 1
            in
              if !heapSize > 1 then merge () else k
            end

          val root = merge ()
          val lenCnt = Array.array (17, 0)
          fun countLen (nd, depth) =
            if nd < nparm then
              let val d = if depth < 16 then depth else 16
              in Array.update (lenCnt, d, Array.sub (lenCnt, d) + 1) end
            else
              (countLen (Array.sub (left, nd), depth + 1);
               countLen (Array.sub (right, nd), depth + 1))
          val () = countLen (root, 0)

          fun computeCum (i, acc) =
            if i <= 0 then acc else computeCum (i - 1, acc + Array.sub (lenCnt, i) * pow2 (16 - i))
          val cum0 = computeCum (16, 0)
          fun fixCum excess =
            if excess <= 0 then ()
            else
              let
                val () = Array.update (lenCnt, 16, Array.sub (lenCnt, 16) - 1)
                fun findDonor i =
                  if i <= 0 then ()
                  else if Array.sub (lenCnt, i) > 0 then
                    (Array.update (lenCnt, i, Array.sub (lenCnt, i) - 1);
                     Array.update (lenCnt, i + 1, Array.sub (lenCnt, i + 1) + 2))
                  else findDonor (i - 1)
              in findDonor 15; fixCum (excess - 1) end
          val () = fixCum (cum0 - 65536)

          val ordIdx = ref 0
          fun assignLen l =
            if l <= 0 then ()
            else
              let
                fun rep k =
                  if k <= 0 then ()
                  else
                    let val sym = Array.sub (order, !ordIdx)
                    in ordIdx := !ordIdx + 1; Array.update (lens, sym, l); rep (k - 1) end
              in rep (Array.sub (lenCnt, l)); assignLen (l - 1) end
          val () = assignLen 16

          val start = Array.array (18, 0)
          fun calcStart i =
            if i > 16 then ()
            else (Array.update (start, i + 1, (Array.sub (start, i) + Array.sub (lenCnt, i)) * 2); calcStart (i + 1))
          val () = calcStart 1
          fun assignCode s =
            if s >= nparm then ()
            else
              let val l = Array.sub (lens, s)
              in
                if l > 0 then
                  let val c = Array.sub (start, l)
                  in Array.update (codes, s, c); Array.update (start, l, c + 1) end
                else ();
                assignCode (s + 1)
              end
          val () = assignCode 0
        in
          {root = root, lens = lens, codes = codes}
        end
    end

  fun posBitWidth (p : int) : int =
    let fun loop (x, w) = if x = 0 then w else loop (x div 2, w + 1)
    in loop (p, 0) end

  (* ---- Shared Streaming 3-Tree Huffman + LZSS Deflater ---- *)

  val hashSize = 16384
  val hashMask = 16383
  val maxBlockTokens = 16384
  val ncStd = 510
  val ntStd = 19

  type encode_params = {
    maxDist : int,
    maxChain : int,
    lazy : bool,
    histSize : int,
    pbit : int,
    np : int,
    errFinishedCode : string
  }

  type deflater = {
    params : encode_params,
    buf : Word8Array.array,
    bufLen : int ref,
    pos : int ref,
    head : int array,
    prev : int array,
    tokSym : int array,
    tokDist : int array,
    tokCount : int ref,
    cFreq : int array,
    pFreq : int array,
    bw : bit_writer,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater (params : encode_params) : deflater =
    let
      val histSize = #histSize params
      val bufCap = histSize + 32768 + maxMatch + 4
    in
      {params = params,
       buf = Word8Array.array (bufCap, 0w0),
       bufLen = ref 0,
       pos = ref 0,
       head = Array.array (hashSize, ~1),
       prev = Array.array (bufCap, ~1),
       tokSym = Array.array (maxBlockTokens, 0),
       tokDist = Array.array (maxBlockTokens, 0),
       tokCount = ref 0,
       cFreq = Array.array (ncStd, 0),
       pFreq = Array.array (#np params, 0),
       bw = newBitWriter 4096,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref false}
    end

  fun hash3 (buf : Word8Array.array, p : int) : int =
    let
      val b0 = Word8.toInt (Word8Array.sub (buf, p))
      val b1 = Word8.toInt (Word8Array.sub (buf, p + 1))
      val b2 = Word8.toInt (Word8Array.sub (buf, p + 2))
      val h1 = Word.xorb (Word.<< (Word.fromInt b0, 0w5), Word.fromInt b1)
      val h2 = Word.xorb (Word.<< (h1, 0w5), Word.fromInt b2)
    in
      Word.toInt (Word.andb (h2, Word.fromInt hashMask))
    end

  fun insertHash (def : deflater, p : int) : int =
    let
      val h = hash3 (#buf def, p)
      val old = Array.sub (#head def, h)
    in
      Array.update (#head def, h, p);
      Array.update (#prev def, p, old);
      old
    end

  fun findMatch (def : deflater, p : int, limit : int, chainStart : int) : int * int =
    let
      val buf = #buf def
      val prev = #prev def
      val maxDist = #maxDist (#params def)
      val maxLen = Int.min (maxMatch, limit - p)
    in
      if maxLen < threshold orelse chainStart < 0 then (0, 0)
      else
        let
          val b0 = Word8Array.sub (buf, p)
          val b1 = Word8Array.sub (buf, p + 1)
          fun search (cand, steps, bestLen, bestPos) =
            if cand < 0 orelse steps <= 0 then (bestLen, bestPos)
            else
              let val dist = p - cand
              in
                if dist <= 0 orelse dist > maxDist then (bestLen, bestPos)
                else if Word8Array.sub (buf, cand + bestLen) <> Word8Array.sub (buf, p + bestLen)
                        orelse Word8Array.sub (buf, cand) <> b0
                        orelse Word8Array.sub (buf, cand + 1) <> b1 then
                  search (Array.sub (prev, cand), steps - 1, bestLen, bestPos)
                else
                  let
                    fun matchLen k =
                      if k >= maxLen then k
                      else if Word8Array.sub (buf, cand + k) = Word8Array.sub (buf, p + k) then matchLen (k + 1)
                      else k
                    val l = matchLen 2
                  in
                    if l > bestLen then
                      if l >= maxLen then (l, dist - 1)
                      else search (Array.sub (prev, cand), steps - 1, l, dist - 1)
                    else
                      search (Array.sub (prev, cand), steps - 1, bestLen, bestPos)
                  end
              end
        in
          search (chainStart, #maxChain (#params def), 0, 0)
        end
    end

  fun sendHuffBlock (def : deflater) : unit =
    let val cnt = !(#tokCount def)
    in
      if cnt <= 0 then ()
      else
        let
          val bw = #bw def
          val cFreq = #cFreq def
          val pFreq = #pFreq def
          val np = #np (#params def)
          val pbit = #pbit (#params def)
          val cRes = makeHuffCode (ncStd, cFreq)
          val cRoot = #root cRes
          val cLen = #lens cRes
          val cCode = #codes cRes

          val () = putBits (bw, 16, cnt)

          fun writePtLen (nn, nbit, iSpecial, ptLen) =
            let
              fun trim k = if k > 0 andalso Array.sub (ptLen, k - 1) = 0 then trim (k - 1) else k
              val n = trim nn
              val () = putBits (bw, nbit, n)
              fun loop i =
                if i >= n then ()
                else
                  let
                    val k = Array.sub (ptLen, i)
                    val () = if k <= 6 then putBits (bw, 3, k) else putBits (bw, k - 3, 0xFFFE)
                    val i1 = i + 1
                  in
                    if i1 = iSpecial then
                      let
                        fun skipZeros j =
                          if j < 6 andalso j < nn andalso Array.sub (ptLen, j) = 0 then skipZeros (j + 1)
                          else j
                        val i2 = skipZeros i1
                      in putBits (bw, 2, i2 - 3); loop i2 end
                    else loop i1
                  end
            in loop 0 end

          val () =
            if cRoot >= ncStd then
              let
                val tFreq = Array.array (ntStd, 0)
                fun trimC k = if k > 0 andalso Array.sub (cLen, k - 1) = 0 then trimC (k - 1) else k
                val nC = trimC ncStd
                fun countT i =
                  if i >= nC then ()
                  else
                    let val k = Array.sub (cLen, i)
                    in
                      if k = 0 then
                        let
                          fun zRun j = if j < nC andalso Array.sub (cLen, j) = 0 then zRun (j + 1) else j
                          val j = zRun (i + 1)
                          val run = j - i
                        in
                          if run <= 2 then Array.update (tFreq, 0, Array.sub (tFreq, 0) + run)
                          else if run <= 18 then Array.update (tFreq, 1, Array.sub (tFreq, 1) + 1)
                          else if run = 19 then
                            (Array.update (tFreq, 0, Array.sub (tFreq, 0) + 1);
                             Array.update (tFreq, 1, Array.sub (tFreq, 1) + 1))
                          else Array.update (tFreq, 2, Array.sub (tFreq, 2) + 1);
                          countT j
                        end
                      else (Array.update (tFreq, k + 2, Array.sub (tFreq, k + 2) + 1); countT (i + 1))
                    end
                val () = countT 0
                val tRes = makeHuffCode (ntStd, tFreq)
                val tRoot = #root tRes
                val tLen = #lens tRes
                val tCode = #codes tRes
                val () =
                  if tRoot >= ntStd then writePtLen (ntStd, tbit, 3, tLen)
                  else (putBits (bw, tbit, 0); putBits (bw, tbit, tRoot))
                val () = putBits (bw, cbit, nC)
                fun emitT sym = putBits (bw, Array.sub (tLen, sym), Array.sub (tCode, sym))
                fun writeC i =
                  if i >= nC then ()
                  else
                    let val k = Array.sub (cLen, i)
                    in
                      if k = 0 then
                        let
                          fun zRun j = if j < nC andalso Array.sub (cLen, j) = 0 then zRun (j + 1) else j
                          val j = zRun (i + 1)
                          val run = j - i
                        in
                          if run <= 2 then (if run = 2 then (emitT 0; emitT 0) else emitT 0)
                          else if run <= 18 then (emitT 1; putBits (bw, 4, run - 3))
                          else if run = 19 then (emitT 0; emitT 1; putBits (bw, 4, 15))
                          else (emitT 2; putBits (bw, cbit, run - 20));
                          writeC j
                        end
                      else (emitT (k + 2); writeC (i + 1))
                    end
              in writeC 0 end
            else
              (putBits (bw, tbit, 0); putBits (bw, tbit, 0);
               putBits (bw, cbit, 0); putBits (bw, cbit, cRoot))

          val pRes = makeHuffCode (np, pFreq)
          val pRoot = #root pRes
          val pLen = #lens pRes
          val pCode = #codes pRes
          val () =
            if pRoot >= np then writePtLen (np, pbit, ~1, pLen)
            else (putBits (bw, pbit, 0); putBits (bw, pbit, pRoot))

          val tokSym = #tokSym def
          val tokDist = #tokDist def
          fun writeTokens i =
            if i >= cnt then ()
            else
              let
                val s = Array.sub (tokSym, i)
                val () = putBits (bw, Array.sub (cLen, s), Array.sub (cCode, s))
                val () =
                  if s >= 256 then
                    let val d = Array.sub (tokDist, i)
                        val qc = posBitWidth d
                    in
                      putBits (bw, Array.sub (pLen, qc), Array.sub (pCode, qc));
                      if qc > 1 then putBits (bw, qc - 1, d) else ()
                    end
                  else ()
              in writeTokens (i + 1) end
          val () = writeTokens 0
          fun zeroArr (a, n, i) = if i >= n then () else (Array.update (a, i, 0); zeroArr (a, n, i + 1))
        in
          zeroArr (cFreq, ncStd, 0);
          zeroArr (pFreq, np, 0);
          #tokCount def := 0
        end
    end

  fun emitLit (def : deflater, b : int) =
    let
      val tc = !(#tokCount def)
      val () = Array.update (#tokSym def, tc, b)
      val () = Array.update (#cFreq def, b, Array.sub (#cFreq def, b) + 1)
      val tc' = tc + 1
    in
      #tokCount def := tc';
      if tc' >= maxBlockTokens then sendHuffBlock def else ()
    end

  fun emitMatch (def : deflater, mLen : int, posOff : int) =
    let
      val tc = !(#tokCount def)
      val sym = mLen + 256 - threshold
      val qc = posBitWidth posOff
      val () = Array.update (#tokSym def, tc, sym)
      val () = Array.update (#tokDist def, tc, posOff)
      val () = Array.update (#cFreq def, sym, Array.sub (#cFreq def, sym) + 1)
      val () = Array.update (#pFreq def, qc, Array.sub (#pFreq def, qc) + 1)
      val tc' = tc + 1
    in
      #tokCount def := tc';
      if tc' >= maxBlockTokens then sendHuffBlock def else ()
    end

  fun slideWindow (def : deflater) : unit =
    let
      val pos = !(#pos def)
      val bufLen = !(#bufLen def)
      val hist = #histSize (#params def)
      val shift = pos - hist
    in
      if shift <= 0 then ()
      else
        let
          val keep = bufLen - shift
          val buf = #buf def
          val prev = #prev def
          val head = #head def
          val () =
            if keep > 0 then
              Word8ArraySlice.copy {
                src = Word8ArraySlice.slice (buf, shift, SOME keep),
                dst = buf,
                di = 0
              }
            else ()
          fun cpPrev i =
            if i >= keep then ()
            else (let val v = Array.sub (prev, i + shift) - shift in Array.update (prev, i, if v < 0 then ~1 else v) end; cpPrev (i + 1))
          fun adjHead i =
            if i >= hashSize then ()
            else (let val v = Array.sub (head, i) - shift in Array.update (head, i, if v < 0 then ~1 else v) end; adjHead (i + 1))
        in
          cpPrev 0; adjHead 0;
          #pos def := pos - shift;
          #bufLen def := keep
        end
    end

  fun compressAvailable (def : deflater, flushing : bool) : unit =
    let
      val buf = #buf def
      val bufLen = !(#bufLen def)
      val minLook = if flushing then 0 else maxMatch + 2
      val lazy = #lazy (#params def)
      fun step () =
        let val p = !(#pos def)
            val rem = bufLen - p
        in
          if rem <= minLook orelse rem <= 0 then ()
          else if rem < threshold then
            (emitLit (def, Word8.toInt (Word8Array.sub (buf, p))); #pos def := p + 1; step ())
          else
            let
              val c1 = insertHash (def, p)
              val (len1, off1) = findMatch (def, p, bufLen, c1)
              val use1 = len1 >= threshold andalso not (len1 = threshold andalso off1 > 16384)
            in
              if not use1 then
                (emitLit (def, Word8.toInt (Word8Array.sub (buf, p))); #pos def := p + 1; step ())
              else if lazy andalso len1 < maxMatch andalso p + 1 + threshold <= bufLen then
                let
                  val c2 = insertHash (def, p + 1)
                  val (len2, off2) = findMatch (def, p + 1, bufLen, c2)
                  val prefer2 = len2 > len1 + 1 orelse (len2 = len1 + 1 andalso off2 div 2 < off1)
                in
                  if prefer2 then
                    let
                      val () = emitLit (def, Word8.toInt (Word8Array.sub (buf, p)))
                      val () = emitMatch (def, len2, off2)
                      fun ins k = if k >= len2 then () else (if p + 1 + k + 2 < bufLen then ignore (insertHash (def, p + 1 + k)) else (); ins (k + 1))
                    in ins 1; #pos def := p + 1 + len2; step () end
                  else
                    let
                      val () = emitMatch (def, len1, off1)
                      fun ins k = if k >= len1 then () else (if p + k + 2 < bufLen then ignore (insertHash (def, p + k)) else (); ins (k + 1))
                    in ins 2; #pos def := p + len1; step () end
                end
              else
                let
                  val () = emitMatch (def, len1, off1)
                  fun ins k = if k >= len1 then () else (if p + k + 2 < bufLen then ignore (insertHash (def, p + k)) else (); ins (k + 1))
                in ins 1; #pos def := p + len1; step () end
            end
        end
    in
      step ();
      if not flushing andalso !(#pos def) >= #histSize (#params def) + 16384 then slideWindow def else ()
    end

  fun deflateChunk (def : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished def) then fail (#errFinishedCode (#params def), "deflateChunk called after finishDeflate")
    else
      let
        val n = Word8VectorSlice.length sl
        val buf = #buf def
        val cap = Word8Array.length buf
        val () = #totalIn def := IntInf.+ (!(#totalIn def), IntInf.fromInt n)
        fun feed off =
          if off >= n then ()
          else
            let
              val () = if !(#bufLen def) >= cap - 1024 then slideWindow def else ()
              val curLen = !(#bufLen def)
              val take = Int.min (n - off, cap - curLen)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.subslice (sl, off, SOME take),
                  dst = buf,
                  di = curLen
                }
            in
              #bufLen def := curLen + take;
              compressAvailable (def, false);
              feed (off + take)
            end
        val () = feed 0
        val out = takeBitWriterBytes (#bw def)
        val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length out))
      in
        out
      end

  fun finishDeflate (def : deflater) : Word8Vector.vector =
    if !(#finished def) then fail (#errFinishedCode (#params def), "finishDeflate called twice")
    else
      let
        val () = compressAvailable (def, true)
        val () = sendHuffBlock def
        val () = flushBitWriter (#bw def)
        val () = #finished def := true
        val out = takeBitWriterBytes (#bw def)
        val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length out))
      in
        out
      end

  fun deflaterStats (def : deflater) = {
    totalIn = !(#totalIn def),
    totalOut = !(#totalOut def),
    finished = !(#finished def)
  }
end
