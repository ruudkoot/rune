(* M1 capped-heap bomb-resistance proof for lib/io: verifies FileIo, PullBuf,
   ByteSink, and ByteSource reject oversized inputs and stream multi-megabyte
   ranges inside a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit
   16777216) without OOM or temp-file leaks:
     1. fileio-bounded-read-bomb: FileIo.readBytesBounded rejects oversized
        file cleanly with FileTooLarge without loading it into memory.
     2. pullbuf-stream-limit-bomb: PullBuf with maxBytes rejects an unbounded
        repeating chunk stream with StreamLimitExceeded under 16 MiB heap.
     3. bytesink-bounded-cap-bomb: ByteSink.toBytesBounded rejects overflow
        writes atomically with CapacityExceeded across repeated cycles.
     4. bytesink-copyrange-stream: ByteSink.copyRange streams a 20 MiB file in
        64 KiB chunks from ByteSource.fromFile to ByteSink.toFile inside 16 MiB
        fixed heap without OOM. *)
structure IoBombBound =
struct
  fun rmIgnore (p : string) : unit =
    (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun withTmpPath (tag : string) (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = rmIgnore base
      val p = base ^ "_io_bomb_" ^ tag ^ ".bin"
      val res = f p handle e => (rmIgnore p; raise e)
      val () = rmIgnore p
    in
      res
    end

  fun testBomb1FileIoBounded () : bool =
    withTmpPath "bigread" (fn path =>
      let
        val chunk = Word8Vector.tabulate (65536, fn i => Word8.fromInt (i mod 251))
        val sk = ByteSink.toFile path
        fun writeLoop 0 = ()
          | writeLoop n = (ByteSink.writeBytes (sk, chunk); writeLoop (n - 1))
        val () = writeLoop 320 (* 320 * 64 KiB = 20 MiB *)
        val () = ByteSink.close sk

        val rejectedBytes =
          BombHarness.expectReject {
            name = "fileio-readBytesBounded",
            run = fn () => FileIo.readBytesBounded (IntInf.fromInt 1048576, path),
            isExpected = fn FileIo.FileTooLarge {limit, ...} => limit = IntInf.fromInt 1048576 | _ => false
          }
        val rejectedText =
          BombHarness.expectReject {
            name = "fileio-readTextBounded",
            run = fn () => FileIo.readTextBounded (IntInf.fromInt 1048576, path),
            isExpected = fn FileIo.FileTooLarge {limit, ...} => limit = IntInf.fromInt 1048576 | _ => false
          }
      in
        rejectedBytes andalso rejectedText
      end)

  fun testBomb2PullBufStreamLimit () : bool =
    let
      val chunk = Word8Vector.tabulate (4096, fn i => Word8.fromInt (i mod 256))
      val sl = Word8VectorSlice.full chunk
      val pb = PullBuf.fromChunks {
        nextChunk = fn () => SOME sl,
        maxBytes = SOME (IntInf.fromInt 1048576)
      }
      fun drain () =
        let val v = PullBuf.takeUpTo (pb, 32768)
        in if Word8Vector.length v = 0 then false else drain () end
    in
      BombHarness.expectReject {
        name = "pullbuf-stream-limit",
        run = drain,
        isExpected = fn PullBuf.StreamLimitExceeded {limit} => limit = IntInf.fromInt 1048576 | _ => false
      }
    end

  fun testBomb3ByteSinkBounded () : bool =
    let
      val chunk = Word8Vector.tabulate (8192, fn i => Word8.fromInt (i mod 256))
      fun runCycle 0 = true
        | runCycle k =
            let
              val (sk, finish) = ByteSink.toBytesBounded 32768
              val () = ByteSink.writeBytes (sk, chunk)
              val () = ByteSink.writeBytes (sk, chunk)
              val () = ByteSink.writeBytes (sk, chunk)
              val () = ByteSink.writeBytes (sk, chunk)
              val hitCap =
                BombHarness.expectReject {
                  name = "bytesink-cap",
                  run = fn () => ByteSink.writeBytes (sk, Byte.stringToBytes "X"),
                  isExpected = fn ByteSink.CapacityExceeded => true | _ => false
                }
              val okLen = Word8Vector.length (finish ()) = 32768
            in
              hitCap andalso okLen andalso runCycle (k - 1)
            end
    in
      runCycle 200
    end

  fun testBomb4CopyRange20MiB () : bool =
    withTmpPath "src20m" (fn srcPath =>
      withTmpPath "dst20m" (fn dstPath =>
        let
          val chunk = Word8Vector.tabulate (65536, fn i => Word8.fromInt ((i * 13 + 5) mod 256))
          val sk0 = ByteSink.toFile srcPath
          fun writeLoop 0 = ()
            | writeLoop n = (ByteSink.writeBytes (sk0, chunk); writeLoop (n - 1))
          val () = writeLoop 320 (* 20 MiB > 16 MiB heap *)
          val () = ByteSink.close sk0

          val src = ByteSource.fromFile srcPath
          val dst = ByteSink.toFile dstPath
          val twentyMib = IntInf.fromInt (320 * 65536)
          val () = ByteSink.copyRange {
            src = src,
            offset = IntInf.fromInt 0,
            length = twentyMib,
            dst = dst
          }
          val () = ByteSource.close src
          val () = ByteSink.close dst

          val srcCheck = ByteSource.fromFile dstPath
          val szOk = ByteSource.size srcCheck = twentyMib
          val tailOk = ByteSource.readExact (srcCheck, IntInf.fromInt (319 * 65536), 65536) = chunk
          val () = ByteSource.close srcCheck
        in
          szOk andalso tailOk
        end))

  fun main () : unit =
    BombHarness.runSuite {
      suite = "io-bomb-bound",
      checks = [
        ("fileio-bounded", testBomb1FileIoBounded),
        ("pullbuf-limit", testBomb2PullBufStreamLimit),
        ("bytesink-cap", testBomb3ByteSinkBounded),
        ("copyrange-20m", testBomb4CopyRange20MiB)
      ]
    }
end

val () = IoBombBound.main ()
