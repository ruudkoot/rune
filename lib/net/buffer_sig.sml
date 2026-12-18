(* Arrays of bytes kept for I/O and used again. The arrays of a pool are
   at least the length the collector never moves (`NetSys.stableBytes`), so
   that a driver that hands a buffer to the system and returns before the
   system is done with it -- a completion of io_uring or of Windows' ports,
   later -- can use them in place; and a pool is where such a driver
   registers its buffers (docs/plans/lib/net.md, D4 and R6). On the current
   runtime a pool saves the collector the arrays a server would make for
   every read.

   Area: Networking and protocols

   See also: `NET_DRIVER` *)
signature NET_BUFFER =
sig
  (* A pool of arrays of one length. *)
  type pool

  (* `stableSize ()` is the least length of an array the collector never
     moves, or 0 where any may move. *)
  val stableSize : unit -> int

  (* `pool {size, count}` keeps up to `count` arrays of at least `size`
     bytes (and at least `stableSize ()`).

     Raises: `Size` when `size` is negative. *)
  val pool : {size : int, count : int} -> pool

  (* `take p` is an array of the pool, or a new one where none is left. *)
  val take : pool -> Word8Array.array

  (* `give (p, a)` gives `a` back to be used again; one of another length,
     or one more than `count`, is dropped. *)
  val give : pool * Word8Array.array -> unit

  (* `size p` is the length of the pool's arrays. *)
  val size : pool -> int

  (* `available p` is how many arrays wait in the pool. *)
  val available : pool -> int
end
