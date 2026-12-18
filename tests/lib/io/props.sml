(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/io:
   PullBuf 1-byte-chunk invariance vs fromBytes, ByteSource.concatSources
   short-read model equivalence, and ByteSink.toBytesBounded cap model.
   100% 6-host SML '97 portable. *)
structure IoProps =
struct
  val byteGen : Word8.word Gen.gen =
    Gen.map Word8.fromInt (Gen.intRange (0, 255))

  val bytesGen : Word8Vector.vector Gen.gen =
    Gen.map Word8Vector.fromList (Gen.listOf (Gen.intRange (0, 96)) byteGen)

  datatype pb_op = OpPeek of int | OpUpTo of int | OpDrop of int

  val pbOpGen : pb_op Gen.gen =
    Gen.bind (Gen.intRange (0, 2)) (fn kind =>
      if kind = 0 then Gen.map OpPeek (Gen.intRange (0, 12))
      else if kind = 1 then Gen.map OpUpTo (Gen.intRange (0, 16))
      else Gen.map OpDrop (Gen.intRange (0, 16)))

  fun propPullBufOneByteInvariant () =
    Prop.forAllGen (Gen.pair (bytesGen, Gen.listOf (Gen.intRange (0, 24)) pbOpGen),
                    fn (v, ops) => "len=" ^ Int.toString (Word8Vector.length v) ^ " ops=" ^ Int.toString (List.length ops))
      (fn (v, ops) =>
        let
          val n = Word8Vector.length v
          val pos = ref 0
          fun oneByte () =
            if !pos >= n then NONE
            else let val i = !pos in pos := i + 1; SOME (Word8VectorSlice.slice (v, i, SOME 1)) end
          val pbRef = PullBuf.fromBytes v
          val pb1 = PullBuf.fromChunks {nextChunk = oneByte, maxBytes = NONE}

          fun step (OpPeek i) =
                PullBuf.peekByte (pbRef, i) = PullBuf.peekByte (pb1, i)
            | step (OpUpTo k) =
                PullBuf.takeUpTo (pbRef, k) = PullBuf.takeUpTo (pb1, k)
            | step (OpDrop k) =
                PullBuf.drop (pbRef, IntInf.fromInt k) = PullBuf.drop (pb1, IntInf.fromInt k)

          val opsOk =
            List.all (fn op1 =>
              step op1
              andalso PullBuf.totalRead pbRef = PullBuf.totalRead pb1
              andalso PullBuf.isEof pbRef = PullBuf.isEof pb1) ops
          val tailOk = PullBuf.takeUpTo (pbRef, n + 10) = PullBuf.takeUpTo (pb1, n + 10)
        in
          Prop.holds (opsOk andalso tailOk)
        end)

  fun propConcatSourcesModel () =
    Prop.forAllGen
      (Gen.pair (Gen.listOf (Gen.intRange (0, 6)) bytesGen,
                 Gen.listOf (Gen.intRange (0, 10)) (Gen.pair (Gen.intRange (0, 120), Gen.intRange (0, 80)))),
       fn (vols, _) => "vols=" ^ Int.toString (List.length vols))
      (fn (vols, reads) =>
        let
          val flat = Word8Vector.concat vols
          val flatN = Word8Vector.length flat
          fun mkShort (v, maxChunk) =
            let val n = Word8Vector.length v
            in
              ByteSource.fromReader {
                size = IntInf.fromInt n,
                readAt = fn (off, len) =>
                  let val oi = IntInf.toInt off
                  in
                    if oi < 0 orelse len < 0 then raise Subscript
                    else if oi >= n orelse len = 0 then Word8Vector.fromList []
                    else
                      let val k = Int.min (maxChunk, Int.min (len, n - oi))
                      in Word8Vector.tabulate (k, fn i => Word8Vector.sub (v, oi + i)) end
                  end,
                close = fn () => ()
              }
            end
          val srcs = List.map (fn v => mkShort (v, 2)) vols
          val cat = ByteSource.concatSources srcs
          fun refRead (off, len) =
            if off >= flatN orelse len <= 0 then Word8Vector.fromList []
            else
              let val k = Int.min (len, flatN - off)
              in Word8Vector.tabulate (k, fn i => Word8Vector.sub (flat, off + i)) end
          val okSize = ByteSource.size cat = IntInf.fromInt flatN
          val okReads =
            List.all (fn (off, len) =>
              ByteSource.readAt (cat, IntInf.fromInt off, len) = refRead (off, len)) reads
          val okFull =
            ByteSource.readExact (cat, IntInf.fromInt 0, flatN) = flat
          val () = ByteSource.close cat
        in
          Prop.holds (okSize andalso okReads andalso okFull)
        end)

  fun propBoundedSinkModel () =
    Prop.forAllGen (Gen.pair (Gen.intRange (0, 64), Gen.listOf (Gen.intRange (0, 10)) bytesGen),
                    fn (cap, chunks) => "cap=" ^ Int.toString cap)
      (fn (cap, chunks) =>
        let
          val (sk, finish) = ByteSink.toBytesBounded cap
          val total = List.foldl (fn (c, a) => a + Word8Vector.length c) 0 chunks
          val overflowed =
            (List.app (fn c => ByteSink.writeBytes (sk, c)) chunks; false)
            handle ByteSink.CapacityExceeded => true
        in
          if total > cap then
            Prop.holds overflowed
          else
            Prop.holds (not overflowed andalso finish () = Word8Vector.concat chunks)
        end)

  val tests =
    Test.describe "io/props"
      [Test.property "pull-buf-1byte-invariant" propPullBufOneByteInvariant,
       Test.property "concat-sources-short-read-model" propConcatSourcesModel,
       Test.property "bounded-sink-model" propBoundedSinkModel]
end

structure IoPropsMain = Main (struct val name = "io/props" val tests = IoProps.tests end)
val () = IoPropsMain.main ()
