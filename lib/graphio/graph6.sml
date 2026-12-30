(* McKay Graph6, Sparse6, and Digraph6 single-graph and streaming multi-graph
   codecs with strict header validation prior to allocation.

   Implements: GRAPH6 *)
structure Graph6 :> GRAPH6 =
struct
  datatype format =
      FormatGraph6
    | FormatSparse6
    | FormatDigraph6

  fun failSyn msg = GraphIoError.fail (GraphIoError.SyntaxError, "Graph6", msg)
  fun failVal msg = GraphIoError.fail (GraphIoError.ValidationError, "Graph6", msg)

  fun trimLine (s : string) : string =
    let
      val n = size s
      fun dropRight i =
        if i <= 0 then 0
        else
          let val c = String.sub (s, i - 1)
          in if c = #"\n" orelse c = #"\r" orelse c = #" " orelse c = #"\t" then dropRight (i - 1) else i end
      fun dropLeft (i, hi) =
        if i >= hi then hi
        else
          let val c = String.sub (s, i)
          in if c = #" " orelse c = #"\t" then dropLeft (i + 1, hi) else i end
      val hi = dropRight n
      val lo = dropLeft (0, hi)
    in
      String.substring (s, lo, hi - lo)
    end

  fun stripPrefix (pref : string, s : string) : string option =
    if String.isPrefix pref s then SOME (String.extract (s, size pref, NONE))
    else NONE

  fun checkSixBitByte (s : string, i : int) : int =
    let val c = Char.ord (String.sub (s, i))
    in
      if c < 63 orelse c > 126 then
        failSyn ("invalid Graph6 byte " ^ Int.toString c ^ " at index " ^ Int.toString i)
      else c - 63
    end

  (* Decode McKay N(n) header into IntInf.int and validate against maxNodes BEFORE any allocation. *)
  fun decodeHeaderN (lim : GraphIoLimits.limits, s : string, startIdx : int) : int * int =
    let
      val len = size s
      val () = if startIdx >= len then failSyn "missing vertex count N(n)" else ()
      val c0 = Char.ord (String.sub (s, startIdx))
      val (nInf, nextIdx) =
        if c0 < 63 orelse c0 > 126 then
          failSyn ("invalid vertex count byte at index " ^ Int.toString startIdx)
        else if c0 < 126 then
          (IntInf.fromInt (c0 - 63), startIdx + 1)
        else if startIdx + 1 >= len then
          failSyn "truncated extended vertex count header"
        else
          let val c1 = Char.ord (String.sub (s, startIdx + 1))
          in
            if c1 < 126 then
              if startIdx + 4 > len then failSyn "truncated 18-bit vertex count header"
              else
                let
                  val d0 = IntInf.fromInt (checkSixBitByte (s, startIdx + 1))
                  val d1 = IntInf.fromInt (checkSixBitByte (s, startIdx + 2))
                  val d2 = IntInf.fromInt (checkSixBitByte (s, startIdx + 3))
                  val p12 = IntInf.fromInt 4096
                  val p6 = IntInf.fromInt 64
                in
                  (d0 * p12 + d1 * p6 + d2, startIdx + 4)
                end
            else
              if startIdx + 8 > len then failSyn "truncated 36-bit vertex count header"
              else
                let
                  fun accBytes (k, acc) =
                    if k >= 6 then acc
                    else
                      let val d = IntInf.fromInt (checkSixBitByte (s, startIdx + 2 + k))
                      in accBytes (k + 1, acc * IntInf.fromInt 64 + d) end
                in
                  (accBytes (0, IntInf.fromInt 0), startIdx + 8)
                end
          end
      val () = GraphIoLimits.checkNodesInf (lim, nInf)
    in
      (IntInf.toInt nInf, nextIdx)
    end

  fun readBit (s : string, bodyStart : int, bitIdx : int) : int =
    let
      val byteIdx = bodyStart + (bitIdx div 6)
      val shift = 5 - (bitIdx mod 6)
      val v = Char.ord (String.sub (s, byteIdx)) - 63
    in
      Word.toInt (Word.andb (Word.>> (Word.fromInt v, Word.fromInt shift), Word.fromInt 1))
    end

  fun decodeGraph6With (lim : GraphIoLimits.limits) (raw : string) : (unit, unit) Graph.t =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size raw)
      val s0 = trimLine raw
      val s =
        case stripPrefix (">>graph6<<", s0) of
          SOME rest => rest
        | NONE => s0
      val (n, bodyStart) = decodeHeaderN (lim, s, 0)
      val nInf = IntInf.fromInt n
      val bitCountInf = (nInf * (nInf - IntInf.fromInt 1)) div IntInf.fromInt 2
      val expectedBytesInf = (bitCountInf + IntInf.fromInt 5) div IntInf.fromInt 6
      val remBytes = size s - bodyStart
      val () =
        if IntInf.fromInt remBytes <> expectedBytesInf then
          failSyn ("Graph6 payload length " ^ Int.toString remBytes
                   ^ " does not match expected " ^ IntInf.toString expectedBytesInf
                   ^ " for n=" ^ Int.toString n)
        else ()
      (* Validate all payload bytes before allocating nodes/builder *)
      fun checkPayload i =
        if i >= size s then ()
        else (ignore (checkSixBitByte (s, i)); checkPayload (i + 1))
      val () = checkPayload bodyStart

      val b = GraphBuilder.newWithLimits (GraphIoLimits.toGraphLimits lim) GraphCsr.Undirected
      fun addNodes i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNodes (i + 1))
      val () = addNodes 0

      fun addEdges (j, i, bitIdx) =
        if j >= n then ()
        else if i >= j then addEdges (j + 1, 0, bitIdx)
        else
          let
            val bit = readBit (s, bodyStart, bitIdx)
          in
            if bit = 1 then
              (ignore (GraphBuilder.addEdge (b, {src = i, dst = j, data = ()}))
               handle GraphError.GraphError {code = GraphError.LimitExceeded, message, ...} =>
                 GraphIoError.fail (GraphIoError.LimitExceeded, "Graph6", message))
            else ();
            addEdges (j, i + 1, bitIdx + 1)
          end
      val () = addEdges (1, 0, 0)
    in
      GraphBuilder.freeze b
    end

  fun decodeGraph6 text = decodeGraph6With GraphIoLimits.defaultLimits text

  fun decodeDigraph6With (lim : GraphIoLimits.limits) (raw : string) : (unit, unit) Graph.t =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size raw)
      val s0 = trimLine raw
      val s1 =
        case stripPrefix (">>digraph6<<", s0) of
          SOME rest => rest
        | NONE => s0
      val () =
        if size s1 = 0 orelse String.sub (s1, 0) <> #"&" then
          failSyn "Digraph6 input missing '&' prefix"
        else ()
      val (n, bodyStart) = decodeHeaderN (lim, s1, 1)
      val nInf = IntInf.fromInt n
      val bitCountInf = nInf * nInf
      val expectedBytesInf = (bitCountInf + IntInf.fromInt 5) div IntInf.fromInt 6
      val remBytes = size s1 - bodyStart
      val () =
        if IntInf.fromInt remBytes <> expectedBytesInf then
          failSyn ("Digraph6 payload length " ^ Int.toString remBytes
                   ^ " does not match expected " ^ IntInf.toString expectedBytesInf
                   ^ " for n=" ^ Int.toString n)
        else ()
      fun checkPayload i =
        if i >= size s1 then ()
        else (ignore (checkSixBitByte (s1, i)); checkPayload (i + 1))
      val () = checkPayload bodyStart

      val b = GraphBuilder.newWithLimits (GraphIoLimits.toGraphLimits lim) GraphCsr.Directed
      fun addNodes i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNodes (i + 1))
      val () = addNodes 0

      fun addEdges (i, j, bitIdx) =
        if i >= n then ()
        else if j >= n then addEdges (i + 1, 0, bitIdx)
        else
          let val bit = readBit (s1, bodyStart, bitIdx)
          in
            if bit = 1 then
              (ignore (GraphBuilder.addEdge (b, {src = i, dst = j, data = ()}))
               handle GraphError.GraphError {code = GraphError.LimitExceeded, message, ...} =>
                 GraphIoError.fail (GraphIoError.LimitExceeded, "Digraph6", message))
            else ();
            addEdges (i, j + 1, bitIdx + 1)
          end
      val () = addEdges (0, 0, 0)
    in
      GraphBuilder.freeze b
    end

  fun decodeDigraph6 text = decodeDigraph6With GraphIoLimits.defaultLimits text

  fun sparseK (n : int) : int =
    if n <= 1 then 1
    else
      let
        val nInf = IntInf.fromInt n
        val two = IntInf.fromInt 2
        fun loop (k, p) = if p >= nInf then k else loop (k + 1, p * two)
      in
        loop (0, IntInf.fromInt 1)
      end

  fun decodeSparse6With (lim : GraphIoLimits.limits) (raw : string) : (unit, unit) Graph.t =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size raw)
      val s0 = trimLine raw
      val s1 =
        case stripPrefix (">>sparse6<<", s0) of
          SOME rest => rest
        | NONE => s0
      val () =
        if size s1 = 0 orelse String.sub (s1, 0) <> #":" then
          failSyn "Sparse6 input missing ':' prefix"
        else ()
      val (n, bodyStart) = decodeHeaderN (lim, s1, 1)
      fun checkPayload i =
        if i >= size s1 then ()
        else (ignore (checkSixBitByte (s1, i)); checkPayload (i + 1))
      val () = checkPayload bodyStart

      val k = sparseK n
      val totalBits = (size s1 - bodyStart) * 6

      val b = GraphBuilder.newWithLimits (GraphIoLimits.toGraphLimits lim) GraphCsr.Undirected
      fun addNodes i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNodes (i + 1))
      val () = addNodes 0

      fun readBits (bitPos, count, acc) =
        if count <= 0 then acc
        else readBits (bitPos + 1, count - 1, acc * 2 + readBit (s1, bodyStart, bitPos))

      fun loop (bitPos : int, v : int) =
        if bitPos + 1 + k > totalBits then
          (* Remaining < 1 + k bits must be trailing padding *)
          ()
        else
          let
            val bBit = readBit (s1, bodyStart, bitPos)
            val v1 = if bBit = 1 then v + 1 else v
          in
            if v1 >= n then
              (* Padding reached *)
              ()
            else
              let val x = readBits (bitPos + 1, k, 0)
              in
                if x >= n then
                  ()
                else if x > v1 then
                  loop (bitPos + 1 + k, x)
                else
                  (ignore (GraphBuilder.addEdge (b, {src = x, dst = v1, data = ()}))
                   handle GraphError.GraphError {code = GraphError.LimitExceeded, message, ...} =>
                     GraphIoError.fail (GraphIoError.LimitExceeded, "Sparse6", message);
                   loop (bitPos + 1 + k, v1))
              end
          end
      val () = loop (0, 0)
    in
      GraphBuilder.freeze b
    end

  fun decodeSparse6 text = decodeSparse6With GraphIoLimits.defaultLimits text

  fun decodeAutoWith (lim : GraphIoLimits.limits) (raw : string) : (unit, unit) Graph.t =
    let
      val s = trimLine raw
    in
      if size s = 0 then failSyn "empty Graph6/Sparse6/Digraph6 input"
      else if String.isPrefix ">>sparse6<<" s orelse String.sub (s, 0) = #":" then
        decodeSparse6With lim s
      else if String.isPrefix ">>digraph6<<" s orelse String.sub (s, 0) = #"&" then
        decodeDigraph6With lim s
      else
        decodeGraph6With lim s
    end

  fun decodeAuto text = decodeAutoWith GraphIoLimits.defaultLimits text

  (* ---- Encoding ---- *)

  fun encodeHeaderN (buf : CharBuf.t, n : int) : unit =
    if n < 0 then failVal "negative node count"
    else if n <= 62 then
      CharBuf.pushChar (buf, Char.chr (n + 63))
    else if n <= 258047 then
      let
        val d0 = n div 4096
        val d1 = (n div 64) mod 64
        val d2 = n mod 64
      in
        CharBuf.pushChar (buf, Char.chr 126);
        CharBuf.pushChar (buf, Char.chr (d0 + 63));
        CharBuf.pushChar (buf, Char.chr (d1 + 63));
        CharBuf.pushChar (buf, Char.chr (d2 + 63))
      end
    else
      let
        val nInf = IntInf.fromInt n
        val p6 = IntInf.fromInt 64
        fun emitChunk (shiftAmt : int) =
          let
            fun divPow (v, 0) = v
              | divPow (v, s) = divPow (IntInf.div (v, p6), s - 1)
            val chunk = IntInf.toInt (IntInf.mod (divPow (nInf, shiftAmt), p6))
          in
            CharBuf.pushChar (buf, Char.chr (chunk + 63))
          end
      in
        CharBuf.pushChar (buf, Char.chr 126);
        CharBuf.pushChar (buf, Char.chr 126);
        emitChunk 5; emitChunk 4; emitChunk 3; emitChunk 2; emitChunk 1; emitChunk 0
      end

  fun safeBufInit (n : int, denom : int) : int =
    let
      val nInf = IntInf.fromInt n
      val est = (nInf * nInf) div IntInf.fromInt denom + IntInf.fromInt 16
      val cap = IntInf.fromInt 65536
    in
      IntInf.toInt (if est > cap then cap else est)
    end

  fun encodeGraph6 (g : ('n, 'e) Graph.t) : string =
    let
      val () =
        if Graph.direction g <> GraphCsr.Undirected then
          failVal "Graph6 requires an Undirected graph"
        else ()
      val {csr, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
      val () =
        if GraphCsr.hasSelfLoops csr then
          failVal "Graph6 does not support self-loops (use Sparse6)"
        else if GraphCsr.isMulti csr then
          failVal "Graph6 does not support parallel edges (use Sparse6)"
        else ()
      val n = GraphCsr.nodeCount csr
      val buf = CharBuf.new (safeBufInit (n, 12))
      val () = encodeHeaderN (buf, n)
      val accByte = ref 0
      val bitCount = ref 0
      fun pushBit b =
        (accByte := !accByte * 2 + b;
         bitCount := !bitCount + 1;
         if !bitCount = 6 then
           (CharBuf.pushChar (buf, Char.chr (!accByte + 63));
            accByte := 0;
            bitCount := 0)
         else ())
      val mark = Array.array (n, ~1)
      fun markNeighbors v =
        let
          val {offsets = (lo, hi), dst, ...} = GraphCsr.outNeighbors (csr, v)
          fun scan idx =
            if idx >= hi then ()
            else (Array.update (mark, Vector.sub (dst, idx), v); scan (idx + 1))
        in
          scan lo
        end
      fun loopCols j =
        if j >= n then ()
        else
          let
            val () = markNeighbors j
            fun loopRows i =
              if i >= j then ()
              else (pushBit (if Array.sub (mark, i) = j then 1 else 0); loopRows (i + 1))
          in
            loopRows 0;
            loopCols (j + 1)
          end
      val () = loopCols 1
      val () =
        if !bitCount > 0 then
          let
            fun pad () =
              if !bitCount = 0 then ()
              else (pushBit 0; pad ())
          in pad () end
        else ()
    in
      CharBuf.toString buf
    end

  fun encodeDigraph6 (g : ('n, 'e) Graph.t) : string =
    let
      val () =
        if Graph.direction g = GraphCsr.Undirected then
          failVal "Digraph6 requires a Directed graph"
        else ()
      val {csr, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
      val () =
        if GraphCsr.isMulti csr then
          failVal "Digraph6 does not support parallel edges"
        else ()
      val n = GraphCsr.nodeCount csr
      val buf = CharBuf.new (safeBufInit (n, 6))
      val () = CharBuf.pushChar (buf, #"&")
      val () = encodeHeaderN (buf, n)
      val accByte = ref 0
      val bitCount = ref 0
      fun pushBit b =
        (accByte := !accByte * 2 + b;
         bitCount := !bitCount + 1;
         if !bitCount = 6 then
           (CharBuf.pushChar (buf, Char.chr (!accByte + 63));
            accByte := 0;
            bitCount := 0)
         else ())
      val mark = Array.array (n, ~1)
      fun markOut u =
        let
          val {offsets = (lo, hi), dst, ...} = GraphCsr.outNeighbors (csr, u)
          fun scan idx =
            if idx >= hi then ()
            else (Array.update (mark, Vector.sub (dst, idx), u); scan (idx + 1))
        in
          scan lo
        end
      fun loopRows i =
        if i >= n then ()
        else
          let
            val () = markOut i
            fun loopCols j =
              if j >= n then ()
              else (pushBit (if Array.sub (mark, j) = i then 1 else 0); loopCols (j + 1))
          in
            loopCols 0;
            loopRows (i + 1)
          end
      val () = loopRows 0
      val () =
        if !bitCount > 0 then
          let fun pad () = if !bitCount = 0 then () else (pushBit 0; pad ())
          in pad () end
        else ()
    in
      CharBuf.toString buf
    end

  fun encodeSparse6 (g : ('n, 'e) Graph.t) : string =
    let
      val () =
        if Graph.direction g <> GraphCsr.Undirected then
          failVal "Sparse6 requires an Undirected graph"
        else ()
      val {csr, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
      val n = GraphCsr.nodeCount csr
      val k = sparseK n
      val m = GraphCsr.edgeCount csr
      (* Collect undirected edges as (lo, hi) with lo <= hi, sorted by (hi, lo) *)
      val edgePairs =
        List.tabulate (m, fn e =>
          let val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in if u <= v then (u, v) else (v, u) end)
      val sorted =
        ListSort.sort (fn ((u1, v1), (u2, v2)) =>
          case Int.compare (v1, v2) of
            EQUAL => Int.compare (u1, u2)
          | ord => ord) edgePairs

      val buf = CharBuf.new (m * 2 + 16)
      val () = CharBuf.pushChar (buf, #":")
      val () = encodeHeaderN (buf, n)
      val accByte = ref 0
      val bitCount = ref 0
      fun pushBit b =
        (accByte := !accByte * 2 + b;
         bitCount := !bitCount + 1;
         if !bitCount = 6 then
           (CharBuf.pushChar (buf, Char.chr (!accByte + 63));
            accByte := 0;
            bitCount := 0)
         else ())
      fun pushIntBits (x, bitsLeft) =
        if bitsLeft <= 0 then ()
        else
          let
            val shift = bitsLeft - 1
            val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt x, Word.fromInt shift), Word.fromInt 1))
          in
            pushBit bit;
            pushIntBits (x, bitsLeft - 1)
          end
      fun emitPairs ([], vCur) = vCur
        | emitPairs ((u, w) :: rest, vCur) =
            if w = vCur then
              (pushBit 0; pushIntBits (u, k); emitPairs (rest, vCur))
            else if w = vCur + 1 then
              (pushBit 1; pushIntBits (u, k); emitPairs (rest, w))
            else
              (pushBit 1; pushIntBits (w, k);
               pushBit 0; pushIntBits (u, k);
               emitPairs (rest, w))
      val lastV = emitPairs (sorted, 0)
      val () =
        if !bitCount > 0 then
          let
            val padNeeded = 6 - !bitCount
            val isPow2 = n > 0 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0
            (* McKay ntos6 rule: if n = 2^k, lastV = n - 2, and padNeeded >= k + 1,
               lead padding with a 0 bit so (0, n-1) advances v without adding a self-loop. *)
            val () =
              if isPow2 andalso lastV = n - 2 andalso padNeeded >= k + 1 then
                pushBit 0
              else ()
            fun padOnes () =
              if !bitCount = 0 then ()
              else (pushBit 1; padOnes ())
          in
            padOnes ()
          end
        else ()
    in
      CharBuf.toString buf
    end

  fun encode (FormatGraph6, g) = encodeGraph6 g
    | encode (FormatSparse6, g) = encodeSparse6 g
    | encode (FormatDigraph6, g) = encodeDigraph6 g

  (* ---- Streaming Multi-Graph Reader & Writer ---- *)

  type reader = {
    lim : GraphIoLimits.limits,
    src : ByteSource.source,
    offset : IntInf.int ref,
    size : IntInf.int,
    buf : Word8Vector.vector ref,
    bufPos : int ref,
    peek : char option ref,
    defaultFmt : format option ref,
    closed : bool ref
  }

  type writer = {
    format : format,
    sink : ByteSink.sink,
    wroteHeader : bool ref
  }

  fun readerFromSource (lim : GraphIoLimits.limits) (src : ByteSource.source) : reader =
    let val () = GraphIoLimits.validate lim
    in
      {
        lim = lim,
        src = src,
        offset = ref (IntInf.fromInt 0),
        size = ByteSource.size src,
        buf = ref (Word8Vector.fromList []),
        bufPos = ref 0,
        peek = ref NONE,
        defaultFmt = ref NONE,
        closed = ref false
      }
    end

  fun readerFromString (lim : GraphIoLimits.limits) (text : string) : reader =
    readerFromSource lim (ByteSource.fromBytes (Byte.stringToBytes text))

  fun readerFromFile (lim : GraphIoLimits.limits) (path : string) : reader =
    let
      val () = GraphIoLimits.validate lim
      val src =
        ByteSource.fromFile path
        handle IO.Io {name, ...} =>
          GraphIoError.fail (GraphIoError.IoError, "Graph6", "failed to open " ^ name)
    in
      readerFromSource lim src
    end

  fun closeReader (r : reader) =
    if !(#closed r) then ()
    else (#closed r := true; ByteSource.close (#src r))

  fun readNextByteRaw (r : reader) : char option =
    let
      val bv = !(#buf r)
      val p = !(#bufPos r)
    in
      if p < Word8Vector.length bv then
        (#bufPos r := p + 1;
         SOME (Char.chr (Word8.toInt (Word8Vector.sub (bv, p)))))
      else if !(#offset r) >= #size r then NONE
      else
        let
          val chunk = ByteSource.readAt (#src r, !(#offset r), 65536)
          val n = Word8Vector.length chunk
        in
          if n = 0 then NONE
          else
            (#offset r := !(#offset r) + IntInf.fromInt n;
             #buf r := chunk;
             #bufPos r := 1;
             SOME (Char.chr (Word8.toInt (Word8Vector.sub (chunk, 0)))))
        end
    end

  fun readNextByte (r : reader) : char option =
    case !(#peek r) of
      SOME c => (#peek r := NONE; SOME c)
    | NONE => readNextByteRaw r

  fun readNextLine (r : reader) : string option =
    let
      val maxLine = Int.max (4096, Int.min (#maxXmlBytes (#lim r), 16777216))
      val lineBuf = CharBuf.newBounded {initial = 128, maxLen = maxLine}
      fun loop hasAny =
        case readNextByte r of
          NONE => if hasAny then SOME (CharBuf.toString lineBuf) else NONE
        | SOME #"\n" => SOME (CharBuf.toString lineBuf)
        | SOME #"\r" =>
            (case readNextByteRaw r of
               NONE => SOME (CharBuf.toString lineBuf)
             | SOME #"\n" => SOME (CharBuf.toString lineBuf)
             | SOME nextC => (#peek r := SOME nextC; SOME (CharBuf.toString lineBuf)))
        | SOME c =>
            (CharBuf.pushChar (lineBuf, c)
             handle CharBuf.CapacityExceeded =>
               GraphIoError.fail (GraphIoError.LimitExceeded, "Graph6",
                 "stream line length exceeds cap " ^ Int.toString maxLine);
             loop true)
    in
      loop false
    end

  fun next (r : reader) : (unit, unit) Graph.t option =
    if !(#closed r) then NONE
    else
      case readNextLine r of
        NONE => NONE
      | SOME raw =>
          let val s = trimLine raw
          in
            if size s = 0 then next r
            else if s = ">>graph6<<" then (#defaultFmt r := SOME FormatGraph6; next r)
            else if s = ">>sparse6<<" then (#defaultFmt r := SOME FormatSparse6; next r)
            else if s = ">>digraph6<<" then (#defaultFmt r := SOME FormatDigraph6; next r)
            else
              let
                val lim = #lim r
              in
                if String.isPrefix ">>sparse6<<" s orelse String.sub (s, 0) = #":" then
                  SOME (decodeSparse6With lim s)
                else if String.isPrefix ">>digraph6<<" s orelse String.sub (s, 0) = #"&" then
                  SOME (decodeDigraph6With lim s)
                else if String.isPrefix ">>graph6<<" s then
                  SOME (decodeGraph6With lim s)
                else
                  case !(#defaultFmt r) of
                    SOME FormatSparse6 => SOME (decodeSparse6With lim (":" ^ s))
                  | SOME FormatDigraph6 => SOME (decodeDigraph6With lim ("&" ^ s))
                  | _ => SOME (decodeGraph6With lim s)
              end
          end

  fun fold f init r =
    let
      fun loop acc =
        case next r of
          NONE => acc
        | SOME g => loop (f (g, acc))
    in
      loop init
    end

  fun writerToSink {format, writeHeader} sink : writer =
    {format = format, sink = sink, wroteHeader = ref (not writeHeader)}

  fun writeGraph (w : writer, g) =
    let
      val () =
        if not (!(#wroteHeader w)) then
          let
            val hdr =
              case #format w of
                FormatGraph6 => ">>graph6<<"
              | FormatSparse6 => ">>sparse6<<"
              | FormatDigraph6 => ">>digraph6<<"
          in
            #wroteHeader w := true;
            ByteSink.writeString (#sink w, hdr)
          end
        else ()
      val line = encode (#format w, g) ^ "\n"
    in
      ByteSink.writeString (#sink w, line)
    end

  fun finishWriter (w : writer) = ByteSink.flush (#sink w)
end
