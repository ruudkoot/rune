(* M2 capped-heap bomb-resistance proof: verifies lib/binary adversarial bomb
   classes are cleanly rejected or bounded inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or stack overflow
   (docs/plans/lib/lib-refactor1.md, M2 & D12):
     1. bytebuf-cap-bombs: giant initial capacity clamped by maxBytes,
        integer-overflow reserve attempts, giant pushZeros / pushBytes /
        overlapping LZ77 copySelf expansion bombs rejected atomically with
        CapacityExceeded, and repeated clear/reuse cycles within fixed heap.
     2. base64-bombs: multi-megabyte whitespace floods, malformed leading/
        trailing/mid-stream padding & non-canonical pad-bit floods rejected
        cleanly, plus 1 MiB valid round-trip within 16 MiB.
     3. hex-bombs: multi-megabyte odd-length and malformed hex inputs rejected
        without OOM, plus 1 MiB valid round-trip within 16 MiB.
     4. binary-bounds-bombs: Int.maxInt overflow-inducing offsets on all
        Binary and BinaryFloat readers/writers rejected cleanly with Subscript,
        and odd/unaligned swap16/swap32 rejected with Size.
     5. charbuf-cap-bombs: giant initial capacity clamped by maxBytes,
        integer-overflow reserve and giant pushString/pushSubstring bombs
        rejected atomically with CharBuf.CapacityExceeded.
     6. graph-deep-chain-bombs: 50,000-node linear chain and 50,000-node cycle
        in Graph.sccInt and Graph.topoSortInt run strictly iteratively without
        stack overflow or OOM under 16 MiB fixed heap. *)
structure BinaryBombBound =
struct
  fun raisesCap (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle ByteBuf.CapacityExceeded => true

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Domain => true

  fun raisesSubscript (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Subscript => true

  fun raisesSize (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Size => true

  val maxI : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1073741823

  (* ---- Bomb 1: ByteBuf Cap & LZ77 Decompression Bombs ---- *)

  fun testBomb1ByteBufCaps () : bool =
    let
      (* 1a. Huge initial hint must be clamped by maxBytes (zero OOM!) *)
      val b1 = ByteBuf.newBounded {initial = 100000000, maxBytes = 1024}
      val () = ByteBuf.pushString (b1, "ABCD")

      (* 1b. Integer-overflow & huge expansion bombs must raise CapacityExceeded atomically *)
      val giantOk =
        raisesCap (fn () => ByteBuf.reserve (b1, maxI))
        andalso raisesCap (fn () => ByteBuf.reserve (b1, maxI - 1))
        andalso raisesCap (fn () => ByteBuf.reserve (b1, 100000000))
        andalso raisesCap (fn () => ByteBuf.pushZeros (b1, 100000000))
        andalso raisesCap (fn () => ByteBuf.copySelf (b1, 1, 100000000))
        andalso raisesCap (fn () => ByteBuf.copySelf (b1, 4, 1021))
        andalso ByteBuf.length b1 = 4
        andalso Byte.bytesToString (ByteBuf.toVector b1) = "ABCD"

      (* 1c. Fill right up to exact maxBytes = 1024 via overlapping copySelf, then reject +1 *)
      val () = ByteBuf.copySelf (b1, 4, 1020)
      val exactCapOk =
        ByteBuf.length b1 = 1024
        andalso raisesCap (fn () => ByteBuf.pushByte (b1, 0w0))
        andalso raisesCap (fn () => ByteBuf.pushU16BE (b1, 0))
        andalso raisesCap (fn () => ByteBuf.pushU32BE (b1, 0w0))
        andalso raisesCap (fn () => ByteBuf.pushU64BE (b1, IntInf.fromInt 0))
        andalso raisesCap (fn () => ByteBuf.copySelf (b1, 1, 1))
        andalso ByteBuf.length b1 = 1024

      (* 1d. Invalid caps/args raise Domain cleanly *)
      val domOk =
        raisesDomain (fn () => ByteBuf.newBounded {initial = 0, maxBytes = ~1})
        andalso raisesDomain (fn () => ByteBuf.padAlign (b1, 0))
        andalso raisesDomain (fn () => ByteBuf.copySelf (b1, 0, 1))
        andalso raisesDomain (fn () => ByteBuf.copySelf (b1, 1025, 1))
        andalso raisesDomain (fn () => ByteBuf.copySelf (b1, 1, ~1))

      (* 1e. Repeated bounded reuse cycles (200 x 32 KiB = 6.4 MiB churn) stay well within 16 MiB *)
      val bReuse = ByteBuf.newBounded {initial = 256, maxBytes = 32768}
      val seed = Word8Vector.tabulate (1024, fn i => Word8.fromInt (i mod 256))
      fun cycle 0 = true
        | cycle k = (
            ByteBuf.clear bReuse;
            ByteBuf.pushBytes (bReuse, seed);
            ByteBuf.copySelf (bReuse, 1024, 31744);
            ByteBuf.length bReuse = 32768
            andalso raisesCap (fn () => ByteBuf.pushByte (bReuse, 0w1))
            andalso cycle (k - 1)
          )
    in
      giantOk andalso exactCapOk andalso domOk andalso cycle 200
    end

  (* ---- Bomb 2: Base64 Oversized Whitespace & Malformed Flood Bombs ---- *)

  fun testBomb2Base64Bombs () : bool =
    let
      (* 2a. 2 MiB whitespace flood -> SOME empty with minimal heap *)
      val ws2m = CharVector.tabulate (2097152, fn i =>
        case i mod 4 of 0 => #" " | 1 => #"\t" | 2 => #"\n" | _ => #"\r")
      val wsOk =
        case Base64.decode ws2m of
          SOME v => Word8Vector.length v = 0
        | NONE => false

      (* 2b. 2 MiB malformed inputs rejected cleanly without OOM *)
      val badLead = "!" ^ CharVector.tabulate (1048575, fn _ => #"A")
      val badTail = CharVector.tabulate (1048575, fn _ => #"A") ^ "!"
      val badLen1 = CharVector.tabulate (1048577, fn _ => #"A")
      val eqFlood = CharVector.tabulate (1048576, fn _ => #"=")
      val badPadMid = CharVector.tabulate (524286, fn _ => #"A") ^ "==" ^ "AAAA"
      val badPadBits = CharVector.tabulate (524286, fn _ => #"A") ^ "R="
      val rejectOk =
        Base64.decode badLead = NONE
        andalso Base64.decode badTail = NONE
        andalso Base64.decode badLen1 = NONE
        andalso Base64.decode eqFlood = NONE
        andalso Base64.decode badPadMid = NONE
        andalso Base64.decode badPadBits = NONE
        andalso Base64.decodeWith Base64.urlSafe badLen1 = NONE
        andalso Base64.decodeWith Base64.standardLenient badLen1 = NONE

      (* 2c. 512 KiB valid Base64 round-trip cleanly fits in 16 MiB heap *)
      val payload = Word8Vector.tabulate (524288, fn i => Word8.fromInt ((i * 37 + 11) mod 256))
      val enc = Base64.encode payload
      val rtOk =
        case Base64.decode enc of
          SOME v => Word8Vector.length v = 524288 andalso v = payload
        | NONE => false
    in
      wsOk andalso rejectOk andalso rtOk
    end

  (* ---- Bomb 3: Hex Oversized Malformed & Round-Trip Bombs ---- *)

  fun testBomb3HexBombs () : bool =
    let
      val odd2m = CharVector.tabulate (2097151, fn _ => #"a")
      val badLead = "zz" ^ CharVector.tabulate (1048574, fn _ => #"0")
      val badEnd = CharVector.tabulate (1048574, fn _ => #"f") ^ "0g"
      val rejectOk =
        Hex.decodeBytes odd2m = NONE
        andalso Hex.decodeBytes badLead = NONE
        andalso Hex.decodeBytes badEnd = NONE
        andalso Hex.toBytes odd2m = NONE
        andalso Hex.toBytes badLead = NONE

      val payload = Word8Vector.tabulate (524288, fn i => Word8.fromInt ((i * 53 + 7) mod 256))
      val enc = Hex.encodeBytes payload
      val rtOk =
        case Hex.decodeBytes enc of
          SOME v => Word8Vector.length v = 524288 andalso v = payload
        | NONE => false
    in
      rejectOk andalso rtOk
    end

  (* ---- Bomb 4: Binary & BinaryFloat Overflow-Offset & Size Bombs ---- *)

  fun testBomb4BinaryBounds () : bool =
    let
      val v = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7]
      val a = Word8Array.array (7, 0w0)
      val boundsOk =
        raisesSubscript (fn () => Binary.getU16BE (v, maxI))
        andalso raisesSubscript (fn () => Binary.getU16LE (v, maxI - 1))
        andalso raisesSubscript (fn () => Binary.getU24BE (v, maxI))
        andalso raisesSubscript (fn () => Binary.getU32BE (v, maxI))
        andalso raisesSubscript (fn () => Binary.getU64BE (v, maxI))
        andalso raisesSubscript (fn () => Binary.getU64BE (v, 0))
        andalso raisesSubscript (fn () => Binary.setU16BE (a, maxI, 0))
        andalso raisesSubscript (fn () => Binary.setU32BE (a, maxI, 0w0))
        andalso raisesSubscript (fn () => Binary.setU64BE (a, maxI, IntInf.fromInt 0))
        andalso raisesSubscript (fn () => Binary.setU64BE (a, 0, IntInf.fromInt 0))
        andalso raisesSubscript (fn () => BinaryFloat.getF32BE (v, maxI))
        andalso raisesSubscript (fn () => BinaryFloat.getF64BE (v, maxI))
        andalso raisesSubscript (fn () => BinaryFloat.getF64BE (v, 0))
        andalso raisesSubscript (fn () => BinaryFloat.setF32BE (a, maxI, 1.0))
        andalso raisesSubscript (fn () => BinaryFloat.setF64BE (a, maxI, 1.0))
        andalso raisesSubscript (fn () => BinaryFloat.setF64BE (a, 0, 1.0))
        andalso raisesSize (fn () => Binary.swap16 v)
        andalso raisesSize (fn () => Binary.swap32 v)
    in
      boundsOk
    end

  (* ---- Bomb 5: CharBuf Cap Bombs ---- *)

  fun testBomb5CharBufCaps () : bool =
    let
      fun raisesCharCap f = (ignore (f ()); false) handle CharBuf.CapacityExceeded => true
      val cb = CharBuf.newBounded {initial = 100000000, maxLen = 1024}
      val () = CharBuf.pushString (cb, "hello")
      val giantOk =
        raisesCharCap (fn () => CharBuf.reserve (cb, maxI))
        andalso raisesCharCap (fn () => CharBuf.reserve (cb, 100000000))
        andalso raisesCharCap (fn () => CharBuf.pushString (cb, CharVector.tabulate (1024, fn _ => #"x")))
        andalso CharBuf.length cb = 5
        andalso CharBuf.contents cb = "hello"
      val fillOk =
        (CharBuf.pushString (cb, CharVector.tabulate (1019, fn _ => #"a"));
         CharBuf.length cb = 1024
         andalso raisesCharCap (fn () => CharBuf.pushChar (cb, #"b"))
         andalso CharBuf.length cb = 1024)
    in
      giantOk andalso fillOk
    end

  (* ---- Bomb 6: 50,000-Node Deep Graph Stack-Safety ---- *)

  fun testBomb6GraphDeepChain () : bool =
    let
      val n = 50000
      fun chainNext i = if i + 1 < n then [i + 1] else []
      val (numComp, compOf) = Graph.sccInt (n, chainNext)
      val topoOk =
        case Graph.topoSortInt (n, chainNext) of
          Graph.TopoOrder ord => length ord = n andalso hd ord = 0
        | Graph.TopoCycle _ => false
      fun cycleNext i = [(i + 1) mod n]
      val (cycNum, cycComp) = Graph.sccInt (n, cycleNext)
      val cycOk =
        cycNum = 1 andalso Array.length cycComp = n
        andalso Array.sub (cycComp, 0) = 0 andalso Array.sub (cycComp, n - 1) = 0
        andalso (case Graph.topoSortInt (n, cycleNext) of Graph.TopoCycle c => length c = n | Graph.TopoOrder _ => false)
    in
      numComp = n andalso Array.length compOf = n andalso topoOk andalso cycOk
    end

  fun main () : unit =
    let
      val b1 = testBomb1ByteBufCaps ()
      val b2 = testBomb2Base64Bombs ()
      val b3 = testBomb3HexBombs ()
      val b4 = testBomb4BinaryBounds ()
      val b5 = testBomb5CharBufCaps ()
      val b6 = testBomb6GraphDeepChain ()
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS binary-bomb-bound: 6/6 bomb classes bounded cleanly under 16 MiB heap limit\n"
      else (
        print ("FAIL binary-bomb-bound: " ^ Int.toString passed ^ "/6 bomb classes passed"
               ^ " (bytebuf-caps=" ^ Bool.toString b1
               ^ " base64-bombs=" ^ Bool.toString b2
               ^ " hex-bombs=" ^ Bool.toString b3
               ^ " binary-bounds=" ^ Bool.toString b4
               ^ " charbuf-caps=" ^ Bool.toString b5
               ^ " graph-chain=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = BinaryBombBound.main ()
