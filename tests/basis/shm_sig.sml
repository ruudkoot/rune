(* requires: Shm Posix OS *)
(* SHM is Rune's extension, with an abstract owned memory-mapped region. *)
structure TestShmSig =
struct
  structure S : SHM = Shm
  val () = T.check ("Shm:SHM/region-functions", fn () =>
        let
          val _ : {fd : int, offset : Position.int, length : int, writable : bool} -> S.region = S.map
          val _ : S.region -> unit = S.unmap
          val _ : S.region -> int = S.length
          val _ : S.region -> bool = S.writable
          val _ : S.region * int * int -> Word8Vector.vector = S.read
          val _ : S.region * int * Word8Vector.vector -> unit = S.write
          val _ : S.region * int -> Word32.word = S.load32
          val _ : S.region * int * Word32.word -> unit = S.store32
          val _ : unit -> unit = S.fence
          val _ : {fd : int, offset : Position.int, length : int, writable : bool} -> (S.region -> int) -> int = S.withRegion
          val _ : exn = S.Closed
          val _ : exn = S.ReadOnly
        in true end)
end
