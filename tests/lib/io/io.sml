(* libraries: test/unit *)
(* Unit tests for lib/io: ByteSource, ByteSink, FileIo, and PullBuf.
   100% 6-host SML '97 portable (Basis-only, no Posix). *)
structure IoTest =
struct
  val check = Expect.that

  fun rmIgnore (p : string) : unit =
    (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun withTmpDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = rmIgnore base
      val dir = base ^ "_iodir"
      val () = OS.FileSys.mkDir dir
      fun cleanDir () =
        let
          val ds = OS.FileSys.openDir dir
          fun loop () =
            case OS.FileSys.readDir ds of
              NONE => ()
            | SOME name =>
                (if name <> "." andalso name <> ".." then
                   rmIgnore (OS.Path.joinDirFile {dir = dir, file = name})
                 else ();
                 loop ())
        in
          (loop (); OS.FileSys.closeDir ds) handle e => (OS.FileSys.closeDir ds; raise e);
          (OS.FileSys.rmDir dir) handle OS.SysErr _ => ()
        end
      val res = f dir handle e => (cleanDir (); raise e)
      val () = cleanDir ()
    in
      res
    end

  fun dirFiles (dir : string) : string list =
    let
      val ds = OS.FileSys.openDir dir
      fun loop acc =
        case OS.FileSys.readDir ds of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." then loop acc
            else loop (name :: acc)
      val fs = loop [] handle e => (OS.FileSys.closeDir ds; raise e)
      val () = OS.FileSys.closeDir ds
    in
      fs
    end

  fun raisesIo (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle IO.Io _ => true

  fun raisesSubscript (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Subscript => true

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Domain => true

  fun testByteSourceAndConcat () =
    let
      val v1 = Byte.stringToBytes "ABCDEFGHIJ"
      val v2 = Byte.stringToBytes "0123456789"
      val v3 = Byte.stringToBytes "xyz"
      val closed1 = ref false
      val closed2 = ref false
      val closed3 = ref false

      (* Short-read custom source: returns at most 3 bytes per readAt call *)
      fun mkShortSource (vec : Word8Vector.vector, closedRef : bool ref) : ByteSource.source =
        let
          val n = Word8Vector.length vec
        in
          ByteSource.fromReader {
            size = IntInf.fromInt n,
            readAt = fn (off, len) =>
              let
                val offI = IntInf.toInt off
              in
                if offI < 0 orelse len < 0 then raise Subscript
                else if offI >= n orelse len = 0 then Word8Vector.fromList []
                else
                  let val take = Int.min (3, Int.min (len, n - offI))
                  in Word8Vector.tabulate (take, fn i => Word8Vector.sub (vec, offI + i)) end
              end,
            close = fn () => closedRef := true
          }
        end

      val sMem = ByteSource.fromBytes v1
      val s1 = mkShortSource (v1, closed1)
      val s2 = mkShortSource (v2, closed2)
      val s3 = mkShortSource (v3, closed3)
      val cat = ByteSource.concatSources [s1, ByteSource.fromBytes (Byte.stringToBytes ""), s2, s3]
      val expected = "ABCDEFGHIJ0123456789xyz"
      val fullRead = ByteSource.readExact (cat, IntInf.fromInt 0, String.size expected)
      val midRead = ByteSource.readExact (cat, IntInf.fromInt 7, 9)
      val tailRead = ByteSource.readAt (cat, IntInf.fromInt 19, 100)
      val () = ByteSource.close cat
      val () = ByteSource.close cat (* idempotent *)
    in
      check ("fromBytes size & readExact",
        ByteSource.size sMem = IntInf.fromInt 10
        andalso Byte.bytesToString (ByteSource.readExact (sMem, IntInf.fromInt 2, 4)) = "CDEF"
        andalso Byte.bytesToString (ByteSource.readAt (sMem, IntInf.fromInt 8, 10)) = "IJ"
        andalso raisesSubscript (fn () => ByteSource.readAt (sMem, IntInf.fromInt (~1), 1))
        andalso raisesSubscript (fn () => ByteSource.readAt (sMem, IntInf.fromInt 0, ~1))
        andalso raisesIo (fn () => ByteSource.readExact (sMem, IntInf.fromInt 8, 5)));
      check ("concatSources short-read multi-volume integrity",
        ByteSource.size cat = IntInf.fromInt (String.size expected)
        andalso Byte.bytesToString fullRead = expected
        andalso Byte.bytesToString midRead = "HIJ012345"
        andalso Byte.bytesToString tailRead = "9xyz"
        andalso raisesIo (fn () => ByteSource.readExact (cat, IntInf.fromInt 20, 10)));
      check ("concatSources closes all underlying sources",
        !closed1 andalso !closed2 andalso !closed3)
    end

  fun testByteSinkAndCopyRange () =
    withTmpDir (fn dir =>
      let
        val (s, finish) = ByteSink.toBytes ()
        val () = ByteSink.writeBytes (s, Byte.stringToBytes "Hello, XXXXX!")
        val () = ByteSink.patchAt (s, IntInf.fromInt 7, Word8VectorSlice.full (Byte.stringToBytes "World"))
        val () = ByteSink.writeBytes (s, Byte.stringToBytes "?")
        val out = Byte.bytesToString (finish ())

        val (sb, finishB) = ByteSink.toBytesBounded 5
        val () = ByteSink.writeBytes (sb, Byte.stringToBytes "abcde")
        val capExceeded =
          (ByteSink.writeBytes (sb, Byte.stringToBytes "f"); false)
          handle ByteSink.CapacityExceeded => true

        val nonSeekPath = OS.Path.joinDirFile {dir = dir, file = "seq.bin"}
        val os = BinIO.openOut nonSeekPath
        val sSeq = ByteSink.toOutstream os
        val () = ByteSink.writeBytes (sSeq, Byte.stringToBytes "12345")
        val patchRejected = raisesIo (fn () => ByteSink.patchAt (sSeq, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "X")))
        val () = ByteSink.close sSeq
        val () = BinIO.closeOut os handle IO.Io _ => ()

        (* copyRange multi-chunk (> 64 KiB: 140000 bytes) between file source and file sink *)
        val bigPayload = Word8Vector.tabulate (140000, fn i => Word8.fromInt ((i * 29 + 7) mod 256))
        val srcPath = OS.Path.joinDirFile {dir = dir, file = "src.bin"}
        val dstPath = OS.Path.joinDirFile {dir = dir, file = "dst.bin"}
        val () = FileIo.writeBytes (srcPath, bigPayload)
        val fsrc = ByteSource.fromFile srcPath
        val fdst = ByteSink.toFile dstPath
        val () = ByteSink.copyRange {
          src = fsrc,
          offset = IntInf.fromInt 1000,
          length = IntInf.fromInt 135000,
          dst = fdst
        }
        val () = ByteSource.close fsrc
        val () = ByteSink.close fdst
        val copied = FileIo.readBytes dstPath
        val expectedSlice = Word8VectorSlice.vector (Word8VectorSlice.slice (bigPayload, 1000, SOME 135000))
      in
        check ("toBytes + patchAt preserves cursor",
          ByteSink.isSeekable s
          andalso ByteSink.position s = IntInf.fromInt 14
          andalso out = "Hello, World!?");
        check ("toBytesBounded enforces cap & Domain",
          Byte.bytesToString (finishB ()) = "abcde"
          andalso capExceeded
          andalso raisesDomain (fn () => ByteSink.toBytesBounded (~1)));
        check ("toOutstream is non-seekable",
          not (ByteSink.isSeekable sSeq) andalso patchRejected);
        check ("fromFile + toFile + copyRange 135KB",
          copied = expectedSlice)
      end)

  fun testFileIoAndAtomic () =
    withTmpDir (fn dir =>
      let
        val target = OS.Path.joinDirFile {dir = dir, file = "data.txt"}
        val () = FileIo.writeTextAtomic (target, "initial-content")
        val r1 = FileIo.readText target
        val () = FileIo.writeBytesAtomic (target, Byte.stringToBytes "0123456789")
        val bExact = FileIo.readBytesBounded (IntInf.fromInt 10, target)
        val tooLargeBytes =
          (ignore (FileIo.readBytesBounded (IntInf.fromInt 9, target)); false)
          handle FileIo.FileTooLarge {limit, ...} => limit = IntInf.fromInt 9
        val tooLargeText =
          (ignore (FileIo.readTextBounded (IntInf.fromInt 9, target)); false)
          handle FileIo.FileTooLarge {limit, ...} => limit = IntInf.fromInt 9
        val domNeg = raisesDomain (fn () => FileIo.readBytesBounded (IntInf.fromInt (~1), target))

        exception AbortAtomic
        val aborted =
          (FileIo.withAtomicFile target (fn sk =>
            (ByteSink.writeBytes (sk, Byte.stringToBytes "PARTIAL-CORRUPT");
             raise AbortAtomic));
           false)
          handle AbortAtomic => true
        val filesAfter = dirFiles dir
        val rAfter = FileIo.readText target
      in
        check ("atomic write + readText/readBytesBounded",
          r1 = "initial-content"
          andalso Byte.bytesToString bExact = "0123456789"
          andalso tooLargeBytes
          andalso tooLargeText
          andalso domNeg);
        check ("withAtomicFile cleans up temp file on exception and preserves target",
          aborted andalso rAfter = "0123456789" andalso filesAfter = ["data.txt"])
      end)

  fun testPullBuf () =
    withTmpDir (fn dir =>
      let
        val payload = Byte.stringToBytes "0123456789abcdef"
        val n = Word8Vector.length payload
        val pos = ref 0
        val step = ref 0
        (* 1-byte-chunk + occasional empty-slice emitter *)
        fun oneByteNext () =
          if !pos >= n then NONE
          else
            let val s = !step before step := !step + 1
            in
              if s mod 3 = 1 then SOME (Word8VectorSlice.full (Word8Vector.fromList []))
              else
                let val i = !pos
                in pos := i + 1; SOME (Word8VectorSlice.slice (payload, i, SOME 1)) end
            end
        val pb = PullBuf.fromChunks {nextChunk = oneByteNext, maxBytes = NONE}
        val b0 = PullBuf.peekByte (pb, 0)
        val b5 = PullBuf.peekByte (pb, 5)
        val b16 = PullBuf.peekByte (pb, 16)
        val ens = PullBuf.ensure (pb, 6)
        val t4 = PullBuf.takeExact (pb, 4)
        val d3 = PullBuf.drop (pb, IntInf.fromInt 3)
        val u5 = PullBuf.takeUpTo (pb, 5)
        val uRest = PullBuf.takeUpTo (pb, 20)
        val uEof = PullBuf.takeUpTo (pb, 10)
        val eofAfter = PullBuf.isEof pb
        val tot = PullBuf.totalRead pb

        val pos2 = ref 0
        fun oneByteLimit () =
          if !pos2 >= n then NONE
          else let val i = !pos2 in pos2 := i + 1; SOME (Word8VectorSlice.slice (payload, i, SOME 1)) end
        val pbCap = PullBuf.fromChunks {nextChunk = oneByteLimit, maxBytes = SOME (IntInf.fromInt 5)}
        val ok5 = PullBuf.takeExact (pbCap, 5)
        val hitLimit =
          (ignore (PullBuf.takeExact (pbCap, 1)); false)
          handle PullBuf.StreamLimitExceeded {limit} => limit = IntInf.fromInt 5

        val pbShort = PullBuf.fromBytes (Byte.stringToBytes "abc")
        val hitEof =
          (ignore (PullBuf.takeExact (pbShort, 4)); false)
          handle PullBuf.UnexpectedEof {wanted, got} => wanted = 4 andalso got = 3

        val fpath = OS.Path.joinDirFile {dir = dir, file = "pb.bin"}
        val () = FileIo.writeBytes (fpath, payload)
        val ins = BinIO.openIn fpath
        val pbIn = PullBuf.fromInstream {instream = ins, chunkSize = 3, maxBytes = SOME (IntInf.fromInt 32)}
        val fromIn = PullBuf.takeExact (pbIn, n)
        val () = BinIO.closeIn ins
      in
        check ("1-byte-chunk PullBuf operations",
          b0 = SOME (Byte.charToByte #"0")
          andalso b5 = SOME (Byte.charToByte #"5")
          andalso b16 = NONE
          andalso ens >= 6
          andalso Byte.bytesToString t4 = "0123"
          andalso d3 = IntInf.fromInt 3
          andalso Byte.bytesToString u5 = "789ab"
          andalso Byte.bytesToString uRest = "cdef"
          andalso Word8Vector.length uEof = 0
          andalso eofAfter
          andalso tot = IntInf.fromInt 16);
        check ("PullBuf maxBytes StreamLimitExceeded & UnexpectedEof & Domain",
          Byte.bytesToString ok5 = "01234"
          andalso hitLimit
          andalso hitEof
          andalso raisesDomain (fn () => PullBuf.takeExact (pbShort, ~1)));
        check ("PullBuf.fromInstream",
          fromIn = payload andalso PullBuf.isEof pbIn)
      end)

  fun testByteSinkWriteString () =
    let
      val (s, finish) = ByteSink.toBytes ()
      val () = ByteSink.writeString (s, "hello")
      val () = ByteSink.writeString (s, " ")
      val () = ByteSink.writeString (s, "world!")
      val () = ByteSink.patchAt (s, IntInf.fromInt 6, Word8VectorSlice.full (Byte.stringToBytes "Rune!"))
      val out = Byte.bytesToString (finish ())

      val (sb, finishB) = ByteSink.toBytesBounded 5
      val () = ByteSink.writeString (sb, "abc")
      val hitCap =
        (ByteSink.writeString (sb, "def"); false)
        handle ByteSink.CapacityExceeded => true
    in
      check ("ByteSink.writeString matches writeBytes & updates position",
        ByteSink.position s = IntInf.fromInt 12 andalso out = "hello Rune!!");
      check ("ByteSink.writeString respects toBytesBounded cap",
        Byte.bytesToString (finishB ()) = "abc" andalso hitCap)
    end

  fun testReadPrefixAndDirs () =
    withTmpDir (fn dir =>
      let
        val p = OS.Path.joinDirFile {dir = dir, file = "pref.bin"}
        val emptyP = OS.Path.joinDirFile {dir = dir, file = "empty.bin"}
        val missingP = OS.Path.joinDirFile {dir = dir, file = "missing.bin"}
        val () = FileIo.writeBytes (p, Byte.stringToBytes "0123456789")
        val () = FileIo.writeBytes (emptyP, Word8Vector.fromList [])

        val deep = OS.Path.joinDirFile {
          dir = OS.Path.joinDirFile {
            dir = OS.Path.joinDirFile {dir = dir, file = "tree"},
            file = "sub1"},
          file = "sub2"}
        val rootTree = OS.Path.joinDirFile {dir = dir, file = "tree"}
        val f1 = OS.Path.joinDirFile {dir = rootTree, file = "root.txt"}
        val f2 = OS.Path.joinDirFile {dir = deep, file = "leaf.txt"}
        val () = FileIo.mkdirs deep
        val () = FileIo.mkdirs deep (* idempotent *)
        val () = FileIo.writeText (f1, "root")
        val () = FileIo.writeText (f2, "leaf")
        val existsBefore = OS.FileSys.access (f2, [])
        val () = FileIo.removeTree rootTree
        val existsAfter = OS.FileSys.access (rootTree, [])
        val () = FileIo.removeTree rootTree (* idempotent on absent path *)

        val singleF = OS.Path.joinDirFile {dir = dir, file = "single.txt"}
        val () = FileIo.writeText (singleF, "bye")
        val () = FileIo.removeTree singleF
        val singleGone = not (OS.FileSys.access (singleF, []))
      in
        check ("FileIo.readPrefixBytes 0, partial, >= len, empty, negative, missing",
          Word8Vector.length (FileIo.readPrefixBytes (0, p)) = 0
          andalso Byte.bytesToString (FileIo.readPrefixBytes (5, p)) = "01234"
          andalso Byte.bytesToString (FileIo.readPrefixBytes (100, p)) = "0123456789"
          andalso Word8Vector.length (FileIo.readPrefixBytes (10, emptyP)) = 0
          andalso raisesDomain (fn () => FileIo.readPrefixBytes (~1, p))
          andalso raisesIo (fn () => FileIo.readPrefixBytes (4, missingP)));
        check ("FileIo.mkdirs idempotent + removeTree recursive & single-file & absent",
          existsBefore andalso not existsAfter andalso singleGone)
      end)

  fun testPatchFile () =
    withTmpDir (fn dir =>
      let
        val p = OS.Path.joinDirFile {dir = dir, file = "patch.bin"}
        val () = FileIo.writeBytes (p, Byte.stringToBytes "0123456789")
        val () = FileIo.withPatchFile p (fn pf =>
          (FileIo.patchWriteAt (pf, IntInf.fromInt 3, Word8VectorSlice.full (Byte.stringToBytes "XYZ"));
           FileIo.patchWriteAt (pf, IntInf.fromInt 10, Word8VectorSlice.full (Byte.stringToBytes "!!"))))
        val afterWrite = Byte.bytesToString (FileIo.readBytes p)

        val () = FileIo.withPatchFile p (fn pf =>
          FileIo.patchTruncate (pf, IntInf.fromInt 6))
        val afterTrunc = Byte.bytesToString (FileIo.readBytes p)

        exception AbortPatch
        val aborted =
          (FileIo.withPatchFile p (fn pf =>
            (FileIo.patchWriteAt (pf, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "AB"));
             raise AbortPatch));
           false)
          handle AbortPatch => true
        val afterAbort = Byte.bytesToString (FileIo.readBytes p)

        val fresh = OS.Path.joinDirFile {dir = dir, file = "fresh.bin"}
        val () = FileIo.withPatchFile fresh (fn pf =>
          (FileIo.patchWriteAt (pf, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "hello"));
           FileIo.patchTruncate (pf, IntInf.fromInt 0)))
        val freshLen = Word8Vector.length (FileIo.readBytes fresh)
      in
        check ("withPatchFile + patchWriteAt + patchTruncate",
          afterWrite = "012XYZ6789!!" andalso afterTrunc = "012XYZ");
        check ("withPatchFile closes cleanly on exception and creates/truncates to 0",
          aborted andalso afterAbort = "AB2XYZ" andalso freshLen = 0)
      end)

  val tests =
    Test.describe "io"
      [Test.it "byte-source-and-concat" testByteSourceAndConcat,
       Test.it "byte-sink-and-copy-range" testByteSinkAndCopyRange,
       Test.it "byte-sink-write-string" testByteSinkWriteString,
       Test.it "file-io-and-atomic" testFileIoAndAtomic,
       Test.it "read-prefix-and-dirs" testReadPrefixAndDirs,
       Test.it "patch-file" testPatchFile,
       Test.it "pull-buf" testPullBuf]
end

structure IoMain = Main (struct val name = "io" val tests = IoTest.tests end)
val () = IoMain.main ()
