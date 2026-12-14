(* Growable mutable `CharArray`-backed string builder with optional capacity cap.

   Area: Data structures and binary *)
signature CHAR_BUF =
sig
  (* A mutable character buffer. *)
  type t

  (* Raised when an append would exceed a bounded buffer's `maxLen` or `CharArray.maxLen`. *)
  exception CapacityExceeded

  (* `new initialCap` allocates an unbounded character buffer with initial capacity `initialCap`.

     Example: `let val b = CharBuf.new 16 in CharBuf.pushString (b, "hi"); CharBuf.pushChar (b, #"!"); CharBuf.contents b = "hi!" end` *)
  val new : int -> t

  (* `newBounded {initial, maxLen}` allocates a buffer capped at `maxLen` characters.

     Raises: `Domain` if `maxLen < 0`. *)
  val newBounded : {initial : int, maxLen : int} -> t

  (* `length b` returns the number of characters currently buffered in `b`. *)
  val length : t -> int

  (* `reserve (b, extra)` ensures room for at least `extra` additional characters.

     Raises: `CapacityExceeded` if `length b + extra` exceeds the buffer's limit. *)
  val reserve : t * int -> unit

  (* `pushChar (b, c)` appends character `c` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushChar : t * char -> unit

  (* `pushString (b, s)` appends every character of `s` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushString : t * string -> unit

  (* `pushSubstring (b, ss)` appends substring `ss` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushSubstring : t * Substring.substring -> unit

  (* `clear b` resets `length b` to `0` while keeping backing storage. *)
  val clear : t -> unit

  (* `contents b` extracts the buffered characters as an immutable `string`. *)
  val contents : t -> string
end
