(* Shared memory-mapped file regions over the system-layer Shm operations.

   Implements: SHM

   Status: extension *)
structure Shm =
struct
  local
    val map' = _prim "shm_map" : int * int * int * bool -> int
    val unmap' = _prim "shm_unmap" : int -> int
    val read' = _prim "shm_read" : int * int * int -> string
    val write' = _prim "shm_write" : int * int * string -> int
    val load32' = _prim "shm_load32" : int * int -> Word32.word
    val store32' = _prim "shm_store32" : int * int * Word32.word -> int
    val fence' = _prim "shm_fence" : unit -> unit
    val pageSize = Position.fromInt 4096
    val zeroPos = Position.fromInt 0
  in
    datatype region = Region of {token : int, len : int, write : bool, closed : bool ref}
    exception Closed
    exception ReadOnly

    fun map {fd, offset, length, writable} =
      if fd < 0 orelse length <= 0 orelse Position.< (offset, zeroPos)
         orelse Position.mod (offset, pageSize) <> zeroPos
      then raise Domain
      else
        let
          val offInt = Position.toInt offset handle Overflow => raise Domain
          val token = map' (fd, offInt, length, writable)
        in
          if token >= 0 then Region {token = token, len = length, write = writable, closed = ref false}
          else raise RuneError.lastError ()
        end

    fun unmap (Region {token, closed, ...}) =
      if !closed then ()
      else (closed := true; if unmap' token = 0 then () else raise RuneError.lastError ())

    fun length (Region {len, ...}) = len

    fun writable (Region {write, ...}) = write

    fun read (Region {token, len, closed, ...}, off, n) =
      if !closed then raise Closed
      else if off < 0 orelse n < 0 orelse n > len orelse off > len - n then raise Subscript
      else Word8Vector.fromString (read' (token, off, n))

    fun write (Region {token, len, write, closed}, off, bytes) =
      if !closed then raise Closed
      else if not write then raise ReadOnly
      else
        let
          val s = Word8Vector.toString bytes
          val n = String.size s
        in
          if off < 0 orelse n > len orelse off > len - n then raise Subscript
          else if write' (token, off, s) = 0 then ()
          else raise RuneError.lastError ()
        end

    fun load32 (Region {token, len, closed, ...}, off) =
      if !closed then raise Closed
      else if off mod 4 <> 0 then raise Domain
      else if off < 0 orelse 4 > len orelse off > len - 4 then raise Subscript
      else load32' (token, off)

    fun store32 (Region {token, len, write, closed}, off, w) =
      if !closed then raise Closed
      else if not write then raise ReadOnly
      else if off mod 4 <> 0 then raise Domain
      else if off < 0 orelse 4 > len orelse off > len - 4 then raise Subscript
      else if store32' (token, off, w) = 0 then ()
      else raise RuneError.lastError ()

    fun fence () = fence' ()

    fun withRegion spec f =
      let
        val r = map spec
        val res = f r handle e => (unmap r handle _ => (); raise e)
      in
        unmap r;
        res
      end
  end
end
