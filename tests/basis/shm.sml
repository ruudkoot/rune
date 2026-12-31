(* requires: Shm Posix OS Word8Vector Word32 Byte Position SysWord Int *)
(* Shared memory-mapped regions over POSIX/Windows backing files. *)
structure TestShm =
struct
  fun isClosed Shm.Closed = true | isClosed _ = false
  fun isReadOnly Shm.ReadOnly = true | isReadOnly _ = false
  fun isDomain Domain = true | isDomain _ = false
  fun isSubscript Subscript = true | isSubscript _ = false

  fun withTempFd size f =
    let
      val path = OS.FileSys.tmpName ()
      val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDWR, Posix.FileSys.O.flags [])
      val () = Posix.FileSys.ftruncate (fd, Position.fromInt size)
      val fdNum = SysWord.toInt (Posix.FileSys.fdToWord fd)
      val res = f (path, fdNum)
                handle e => (Posix.IO.close fd handle _ => (); OS.FileSys.remove path handle _ => (); raise e)
    in
      Posix.IO.close fd;
      OS.FileSys.remove path;
      res
    end

  val () = T.raises ("Shm.map/negative-fd", isDomain, fn () =>
        ignore (Shm.map {fd = ~1, offset = Position.fromInt 0, length = 4096, writable = true}))
  val () = T.raises ("Shm.map/zero-length", isDomain, fn () =>
        ignore (Shm.map {fd = 0, offset = Position.fromInt 0, length = 0, writable = true}))
  val () = T.raises ("Shm.map/negative-offset", isDomain, fn () =>
        ignore (Shm.map {fd = 0, offset = Position.fromInt ~4096, length = 4096, writable = true}))
  val () = T.raises ("Shm.map/unaligned-offset", isDomain, fn () =>
        ignore (Shm.map {fd = 0, offset = Position.fromInt 128, length = 4096, writable = true}))

  val () = T.check ("Shm.map/32k-region", fn () =>
        withTempFd 65536 (fn (_, fd) =>
          let
            val r = Shm.map {fd = fd, offset = Position.fromInt 32768, length = 32768, writable = true}
            val ok = Shm.length r = 32768 andalso Shm.writable r
          in
            Shm.unmap r;
            ok
          end))

  (* read past the end of the file, such a region would end the program *)
  fun isInval (OS.SysErr (_, SOME e)) = e = Posix.Error.inval | isInval _ = false
  val () = List.app (fn (label, size, offset, length, writable) =>
             T.raises (label, isInval, fn () =>
               withTempFd size (fn (_, fd) =>
                 Shm.withRegion {fd = fd, offset = Position.fromInt offset, length = length, writable = writable}
                   (fn r => ignore (Shm.read (r, length - 1, 1))))))
             [("Shm.map/past-the-end", 5, 0, 16384, false),
              ("Shm.map/past-the-end-writable", 4096, 0, 4097, true),
              ("Shm.map/offset-past-the-end", 65536, 65536, 1, false)]
  val () = T.eq T.int ("Shm.map/to-the-end", 5, fn () =>
        withTempFd 5 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 5, writable = false}
            (fn r => Word8Vector.length (Shm.read (r, 0, 5)))))

  val () = T.eq T.int ("Shm.length/mapped", 4096, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} Shm.length))

  val () = T.eq T.bool ("Shm.writable/false", false, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} Shm.writable))

  val () = T.eq T.string ("Shm.write/read-roundtrip", "wal-shm", fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true} (fn r =>
            (Shm.write (r, 128, Byte.stringToBytes "wal-shm");
             Byte.bytesToString (Shm.read (r, 128, 7))))))

  val () = T.raises ("Shm.read/bounds", isSubscript, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            ignore (Shm.read (r, 4090, 10)))))

  val () = T.raises ("Shm.write/bounds", isSubscript, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true} (fn r =>
            Shm.write (r, 4096, Byte.stringToBytes "x"))))

  val () = T.raises ("Shm.ReadOnly/write", isReadOnly, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            Shm.write (r, 0, Byte.stringToBytes "x"))))

  val () = T.raises ("Shm.ReadOnly/store32", isReadOnly, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            Shm.store32 (r, 0, 0wx12345678))))

  val () = T.check ("Shm.store32/load32-atomic", fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true} (fn r =>
            (Shm.store32 (r, 0, 0wxCAFEBABE);
             Shm.fence ();
             Shm.load32 (r, 0) = (0wxCAFEBABE : Word32.word)))))

  val () = T.raises ("Shm.load32/unaligned", isDomain, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            ignore (Shm.load32 (r, 2)))))

  val () = T.raises ("Shm.load32/bounds", isSubscript, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            ignore (Shm.load32 (r, 4096)))))

  val () = T.raises ("Shm.store32/unaligned", isDomain, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true} (fn r =>
            Shm.store32 (r, 1, 0w1))))

  val () = T.raises ("Shm.store32/bounds", isSubscript, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true} (fn r =>
            Shm.store32 (r, 4096, 0w1))))

  val () = T.check ("Shm.fence/barrier", fn () => (Shm.fence (); true))

  val () = T.check ("Shm.unmap/idempotent", fn () =>
        withTempFd 4096 (fn (_, fd) =>
          let val r = Shm.map {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true}
          in Shm.unmap r; Shm.unmap r; true end))

  val () = T.raises ("Shm.Closed/read-after-unmap", isClosed, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          let val r = Shm.map {fd = fd, offset = Position.fromInt 0, length = 4096, writable = true}
          in Shm.unmap r; ignore (Shm.read (r, 0, 4)) end))

  val () = T.eq T.int ("Shm.withRegion/returns", 77, fn () =>
        withTempFd 4096 (fn (_, fd) =>
          Shm.withRegion {fd = fd, offset = Position.fromInt 0, length = 4096, writable = false} (fn r =>
            if Shm.length r = 4096 then 77 else 0)))
end
