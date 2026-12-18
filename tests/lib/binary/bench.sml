(* libraries: test/unit *)
(* Performance benchmark suite for lib/binary (docs/plans/lib/lib-refactor1.md).

   Default invocation (no --bench argument) runs a fast (< 1s) sanity unit test
   under Test.describe "binary/bench" + Main.
   Passing `--bench` runs full -O2 benchmark workloads and prints a Markdown
   table suitable for `bin/runevm --count`. *)
structure BinaryBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun fmtMiBPerSec (bytes : int, ms : real) : string =
    if ms <= 0.001 then ">1000 MiB/s"
    else
      let val mbps = (Real.fromInt bytes / 1048576.0) / (ms / 1000.0)
      in fmt 1 mbps ^ " MiB/s" end

  fun makePayload (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn i => Word8.fromInt ((i * 73 + 19) mod 256))

  (* Old String.translate Hex baseline for direct speedup comparison *)
  val oldHexDigits = "0123456789abcdef"
  fun oldHexFromBytes (s : string) : string =
    String.translate (fn c =>
      let val b = Char.ord c
      in String.implode [String.sub (oldHexDigits, b div 16), String.sub (oldHexDigits, b mod 16)] end) s

  (* Old 8-step bit-reversal loop baseline for direct speedup comparison *)
  fun oldRevByte (b : int) : int =
    let
      fun go (8, _, acc) = acc
        | go (k, v, acc) = go (k + 1, v div 2, acc * 2 + (v mod 2))
    in go (0, b, 0) end
  fun oldReverseBitsVec (v : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.map (fn w => Word8.fromInt (oldRevByte (Word8.toInt w))) v

  fun runHexWork (n : int) : int * int =
    let
      val s = Byte.bytesToString (makePayload n)
      val enc = Hex.encodeString s
      val dec = valOf (Hex.decodeString enc)
    in
      if dec = s then (String.size enc, String.size dec)
      else raise Fail "Hex bench mismatch"
    end

  fun runBase64Work (n : int) : int * int =
    let
      val v = makePayload n
      val enc = Base64.encode v
      val dec = valOf (Base64.decode enc)
    in
      if dec = v then (String.size enc, Word8Vector.length dec)
      else raise Fail "Base64 bench mismatch"
    end

  fun runReverseBitsWork (n : int) : int =
    let
      val v = makePayload n
      val r = Binary.reverseBitsVec v
      val r2 = Binary.reverseBitsVec r
    in
      if r2 = v then Word8Vector.length r
      else raise Fail "reverseBitsVec bench mismatch"
    end

  fun runByteBufWork (n : int) : int =
    let
      val b = ByteBuf.new 64
      fun pushChunk i =
        if i >= n then ()
        else (
          ByteBuf.pushU32BE (b, Word32.fromInt i);
          ByteBuf.pushByte (b, Word8.fromInt (i mod 256));
          ByteBuf.pushByte (b, Word8.fromInt ((i + 1) mod 256));
          ByteBuf.pushByte (b, Word8.fromInt ((i + 2) mod 256));
          ByteBuf.pushByte (b, Word8.fromInt ((i + 3) mod 256));
          pushChunk (i + 8)
        )
      val () = pushChunk 0
      val v = ByteBuf.toVector b
    in
      Word8Vector.length v
    end

  fun runFloatWork (n : int) : real =
    let
      val a = Word8Array.array (8, 0w0)
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val x = Real.fromInt (i - n div 2) * 0.125 + 0.03125
            val () = BinaryFloat.setF32BE (a, 0, x)
            val v = Word8Array.vector a
            val y = BinaryFloat.getF32BE (v, 0)
            val () = BinaryFloat.setF64LE (a, 0, y)
            val v2 = Word8Array.vector a
            val z = BinaryFloat.getF64LE (v2, 0)
          in
            go (i + 1, acc + z)
          end
    in
      go (0, 0.0)
    end

  fun printMdHeader () = (
    print "Binary M2 Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (16, "Size") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (14, "Throughput") ^ " | Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (18, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (15, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (name, scope, ms, rate, details) =
    print ("| " ^ padR (42, name) ^ " | " ^ padR (16, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (14, rate) ^ " | " ^ details ^ " |\n")

  fun runBench () =
    let
      val () = printMdHeader ()
      val n256k = 262144
      val n1m = 1048576
      val p256k = makePayload n256k
      val s256k = Byte.bytesToString p256k
      val p1m = makePayload n1m

      val (hOld, msOldHex) = timeMs (fn () => oldHexFromBytes s256k)
      val (hNew, msNewHex) = timeMs (fn () => Hex.encodeString s256k)
      val () = if hOld = hNew then () else raise Fail "Hex speedup parity mismatch"
      val (_, msHexDec) = timeMs (fn () => valOf (Hex.decode hNew))
      val hexSpeedup = if msNewHex > 0.001 then msOldHex / msNewHex else 0.0

      val (b64Enc, msB64Enc) = timeMs (fn () => Base64.encode p1m)
      val (b64Dec, msB64Dec) = timeMs (fn () => valOf (Base64.decode b64Enc))
      val () = if b64Dec = p1m then () else raise Fail "Base64 1 MiB mismatch"

      val (revOld, msOldRev) = timeMs (fn () => oldReverseBitsVec p256k)
      val (revNew, msNewRev) = timeMs (fn () => Binary.reverseBitsVec p256k)
      val () = if revOld = revNew then () else raise Fail "reverseBitsVec parity mismatch"
      val revSpeedup = if msNewRev > 0.001 then msOldRev / msNewRev else 0.0

      val (bbLen, msBb) = timeMs (fn () => runByteBufWork n1m)
      val (fSum, msFlt) = timeMs (fn () => runFloatWork 16384)
    in
      printMdRow ("1a. Hex.fromBytes (old String.translate)", "256 KiB", msOldHex,
                  fmtMiBPerSec (n256k, msOldHex), "baseline");
      printMdRow ("1b. Hex.fromBytes (new CharArray loop)", "256 KiB", msNewHex,
                  fmtMiBPerSec (n256k, msNewHex), "speedup=" ^ fmt 2 hexSpeedup ^ "x");
      printMdRow ("1c. Hex.decodeBytes (256-entry LUT)", "256 KiB", msHexDec,
                  fmtMiBPerSec (n256k, msHexDec), "out=" ^ Int.toString n256k ^ " B");
      printMdRow ("2a. Base64.encode", "1 MiB", msB64Enc,
                  fmtMiBPerSec (n1m, msB64Enc), "out=" ^ Int.toString (String.size b64Enc) ^ " chars");
      printMdRow ("2b. Base64.decode (standardStrict)", "1 MiB", msB64Dec,
                  fmtMiBPerSec (n1m, msB64Dec), "out=" ^ Int.toString (Word8Vector.length b64Dec) ^ " B");
      printMdRow ("3a. reverseBitsVec (old 8-step loop)", "256 KiB", msOldRev,
                  fmtMiBPerSec (n256k, msOldRev), "baseline");
      printMdRow ("3b. Binary.reverseBitsVec (256-byte LUT)", "256 KiB", msNewRev,
                  fmtMiBPerSec (n256k, msNewRev), "speedup=" ^ fmt 2 revSpeedup ^ "x");
      printMdRow ("4.  ByteBuf append + toVector", "1 MiB", msBb,
                  fmtMiBPerSec (bbLen, msBb), "len=" ^ Int.toString bbLen ^ " B");
      printMdRow ("5.  BinaryFloat f32+f64 round-trip", "16384 ops", msFlt,
                  "-", "sum=" ^ fmt 1 fSum)
    end

  val tests =
    Test.describe "binary/bench"
      [Test.it "hex-sanity" (fn () => check ("hex", #2 (runHexWork 2048) = 2048)),
       Test.it "base64-sanity" (fn () => check ("base64", #2 (runBase64Work 2048) = 2048)),
       Test.it "reverse-bits-sanity" (fn () => check ("rev", runReverseBitsWork 2048 = 2048)),
       Test.it "byte-buf-sanity" (fn () => check ("bytebuf", runByteBufWork 4096 = 4096)),
       Test.it "float-sanity" (fn () => check ("float", Real.isFinite (runFloatWork 256)))]
end

structure BinaryBenchMain = Main (struct val name = "binary/bench" val tests = BinaryBench.tests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then BinaryBench.runBench ()
  else BinaryBenchMain.main ()
