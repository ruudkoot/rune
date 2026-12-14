(* Tests Shm mapped regions, bounds/overflow checks, exceptions, and
   cross-process visibility across Posix.Process.fork. *)
structure FS = Posix.FileSys
structure IO = Posix.IO
structure P = Posix.Process

fun say s b = print (s ^ ": " ^ Bool.toString b ^ "\n")

fun expectExn pred f =
  (f (); false) handle e => pred e

val isClosed = fn Shm.Closed => true | _ => false
val isReadOnly = fn Shm.ReadOnly => true | _ => false
val isDomain = fn Domain => true | _ => false
val isSubscript = fn Subscript => true | _ => false

val path = OS.FileSys.tmpName ()
val fd = FS.openf (path, FS.O_RDWR, FS.O.flags [])
val () = Posix.FileSys.ftruncate (fd, Position.fromInt 65536)
val fdNum = SysWord.toInt (FS.fdToWord fd)

(* Validation on Shm.map *)
val () = say "map invalid fd" (expectExn isDomain (fn () =>
  ignore (Shm.map {fd = ~1, offset = Position.fromInt 0, length = 4096, writable = true})))
val () = say "map zero length" (expectExn isDomain (fn () =>
  ignore (Shm.map {fd = fdNum, offset = Position.fromInt 0, length = 0, writable = true})))
val () = say "map negative offset" (expectExn isDomain (fn () =>
  ignore (Shm.map {fd = fdNum, offset = Position.fromInt ~4096, length = 4096, writable = true})))
val () = say "map unaligned offset" (expectExn isDomain (fn () =>
  ignore (Shm.map {fd = fdNum, offset = Position.fromInt 512, length = 4096, writable = true})))
val hugeOff = Position.fromLarge (IntInf.<< (1, 0w62))
val () = say "map huge offset" (expectExn isDomain (fn () =>
  ignore (Shm.map {fd = fdNum, offset = hugeOff, length = 4096, writable = true})))

(* Single-process read/write/atomic/bounds/exceptions *)
val r = Shm.map {fd = fdNum, offset = Position.fromInt 0, length = 32768, writable = true}
val () = say "length 32768" (Shm.length r = 32768)
val () = say "writable true" (Shm.writable r)
val () = Shm.write (r, 16, Byte.stringToBytes "sqlite-wal-index")
val () = say "read written" (Byte.bytesToString (Shm.read (r, 16, 16)) = "sqlite-wal-index")
val () = say "read zero at end" (Word8Vector.length (Shm.read (r, 32768, 0)) = 0)
val () = (Shm.write (r, 32768, Word8Vector.fromList []); say "write zero at end" true)
val () = Shm.store32 (r, 64, 0wx80000001)
val () = Shm.fence ()
val () = say "load32 high bit" (Shm.load32 (r, 64) = (0wx80000001 : Word32.word))

val maxInt = valOf Int.maxInt
val alignedOverflow = maxInt - (maxInt mod 4)
val () = say "read negative off" (expectExn isSubscript (fn () => ignore (Shm.read (r, ~1, 4))))
val () = say "read negative len" (expectExn isSubscript (fn () => ignore (Shm.read (r, 0, ~1))))
val () = say "read overflow" (expectExn isSubscript (fn () => ignore (Shm.read (r, maxInt, 1))))
val () = say "write overflow" (expectExn isSubscript (fn () => Shm.write (r, maxInt, Byte.stringToBytes "a")))
val () = say "load32 unaligned" (expectExn isDomain (fn () => ignore (Shm.load32 (r, 2))))
val () = say "store32 unaligned" (expectExn isDomain (fn () => Shm.store32 (r, 3, 0w1)))
val () = say "load32 past end" (expectExn isSubscript (fn () => ignore (Shm.load32 (r, 32768))))
val () = say "load32 overflow" (expectExn isSubscript (fn () => ignore (Shm.load32 (r, alignedOverflow))))
val () = say "store32 overflow" (expectExn isSubscript (fn () => Shm.store32 (r, alignedOverflow, 0w7)))

(* Read-only view shares underlying mapping *)
val ro = Shm.map {fd = fdNum, offset = Position.fromInt 0, length = 32768, writable = false}
val () = say "readonly writable false" (not (Shm.writable ro))
val () = say "readonly sees store32" (Shm.load32 (ro, 64) = (0wx80000001 : Word32.word))
val () = say "readonly write exn" (expectExn isReadOnly (fn () => Shm.write (ro, 0, Byte.stringToBytes "x")))
val () = say "readonly store32 exn" (expectExn isReadOnly (fn () => Shm.store32 (ro, 0, 0w0)))
val () = Shm.unmap ro

(* Unmap idempotence and Closed exceptions *)
val () = (Shm.unmap r; Shm.unmap r; say "unmap idempotent" true)
val () = say "closed read" (expectExn isClosed (fn () => ignore (Shm.read (r, 0, 4))))
val () = say "closed write" (expectExn isClosed (fn () => Shm.write (r, 0, Byte.stringToBytes "x")))
val () = say "closed load32" (expectExn isClosed (fn () => ignore (Shm.load32 (r, 0))))
val () = say "closed store32" (expectExn isClosed (fn () => Shm.store32 (r, 0, 0w0)))

(* withRegion cleanup on exception *)
exception Boom
val () = say "withRegion cleans on raise"
  (expectExn (fn Boom => true | _ => false) (fn () =>
    Shm.withRegion {fd = fdNum, offset = Position.fromInt 0, length = 4096, writable = true} (fn _ =>
      raise Boom)))

val () = IO.close fd

(* Cross-process fork test at 32 KiB offset (region 1 of SQLite -shm):
   both parent and child open and map independently so this works under
   kernel fork, --emulate-fork, JIT, and native execution alike. *)
val {infd = p2cIn, outfd = p2cOut} = IO.pipe ()
val {infd = c2pIn, outfd = c2pOut} = IO.pipe ()

fun writeByte (f, c) =
  ignore (IO.writeVec (f, Word8VectorSlice.full (Byte.stringToBytes (String.str c))))

fun readByte f =
  let val v = IO.readVec (f, 1)
  in if Word8Vector.length v = 1 then SOME (Byte.byteToChar (Word8Vector.sub (v, 0))) else NONE end

val () =
  case P.fork () of
    NONE =>
      (IO.close p2cOut;
       IO.close c2pIn;
       let
         val cfd = FS.openf (path, FS.O_RDWR, FS.O.flags [])
         val cfdNum = SysWord.toInt (FS.fdToWord cfd)
         val ok =
           Shm.withRegion {fd = cfdNum, offset = Position.fromInt 32768, length = 32768, writable = true} (fn reg =>
             case readByte p2cIn of
               SOME #"G" =>
                 let
                   val () = Shm.fence ()
                   val w1 = Shm.load32 (reg, 0)
                   val w2 = Shm.load32 (reg, 128)
                   val txt = Byte.bytesToString (Shm.read (reg, 256, 9))
                   val seen = w1 = (0wx12345678 : Word32.word) andalso
                              w2 = (0wxCAFEBABE : Word32.word) andalso
                              txt = "hello-shm"
                 in
                   Shm.store32 (reg, 4, 0wx87654321);
                   Shm.write (reg, 512, Byte.stringToBytes "child-ok");
                   Shm.fence ();
                   seen
                 end
             | _ => false)
       in
         IO.close cfd;
         writeByte (c2pOut, if ok then #"P" else #"F");
         IO.close p2cIn;
         IO.close c2pOut;
         TextIO.flushOut TextIO.stdOut;
         P.exit 0w0
       end
       handle _ => (writeByte (c2pOut, #"E"); P.exit 0w1))
  | SOME pid =>
      let
        val () = (IO.close p2cIn; IO.close c2pOut)
        val pfd = FS.openf (path, FS.O_RDWR, FS.O.flags [])
        val pfdNum = SysWord.toInt (FS.fdToWord pfd)
        val (childOk, parentSaw) =
          Shm.withRegion {fd = pfdNum, offset = Position.fromInt 32768, length = 32768, writable = true} (fn reg =>
            (Shm.store32 (reg, 0, 0wx12345678);
             Shm.store32 (reg, 128, 0wxCAFEBABE);
             Shm.write (reg, 256, Byte.stringToBytes "hello-shm");
             Shm.fence ();
             writeByte (p2cOut, #"G");
             let
               val ack = readByte c2pIn
               val () = Shm.fence ()
               val w = Shm.load32 (reg, 4)
               val txt = Byte.bytesToString (Shm.read (reg, 512, 8))
             in
               (ack = SOME #"P", w = (0wx87654321 : Word32.word) andalso txt = "child-ok")
             end))
        val () = (IO.close pfd; IO.close p2cOut; IO.close c2pIn)
        val exitedOk =
          case P.waitpid (P.W_CHILD pid, []) of
            (_, P.W_EXITED) => true
          | _ => false
      in
        OS.FileSys.remove path;
        say "fork child saw parent writes" childOk;
        say "fork parent saw child writes" parentSaw;
        say "fork child exited 0" exitedOk
      end
