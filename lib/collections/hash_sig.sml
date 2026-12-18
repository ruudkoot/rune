(* Portable 31-bit-safe `Word32.word` non-cryptographic hash combinators for hash tables.

   Area: Data structures, binary, and I/O *)
signature HASH =
sig
  (* Initial FNV-1a 32-bit offset basis (`0wx811C9DC5`). *)
  val seed : Word32.word

  (* `int n` hashes integer `n` to a well-mixed `Word32.word`.

     Example: `Hash.int 42 <> Hash.int 43` *)
  val int : int -> Word32.word

  (* `word32 w` avalanches 32-bit word `w`. *)
  val word32 : Word32.word -> Word32.word

  (* `char c` hashes character `c`. *)
  val char : char -> Word32.word

  (* `string s` hashes string `s` using 32-bit FNV-1a.

     Example: `Hash.string "abc" = Hash.string "abc"` *)
  val string : string -> Word32.word

  (* `bytes v` hashes `Word8Vector.vector` `v` using 32-bit FNV-1a. *)
  val bytes : Word8Vector.vector -> Word32.word

  (* `combine (h1, h2)` mixes two hash values asymmetrically. *)
  val combine : Word32.word * Word32.word -> Word32.word

  (* `pair (hA, hB) (a, b)` hashes a pair `(a, b)`. *)
  val pair : ('a -> Word32.word) * ('b -> Word32.word) -> 'a * 'b -> Word32.word

  (* `triple (hA, hB, hC) (a, b, c)` hashes a triple `(a, b, c)`. *)
  val triple : ('a -> Word32.word) * ('b -> Word32.word) * ('c -> Word32.word) -> 'a * 'b * 'c -> Word32.word

  (* `list h xs` hashes list `xs` order-sensitively. *)
  val list : ('a -> Word32.word) -> 'a list -> Word32.word

  (* `vector h v` hashes vector `v` order-sensitively. *)
  val vector : ('a -> Word32.word) -> 'a vector -> Word32.word

  (* `toIndex (h, n)` maps hash `h` into `0 .. n - 1` safely on 31-bit and 63-bit `int`.

     Raises: `Domain` if `n <= 0`. *)
  val toIndex : Word32.word * int -> int
end
