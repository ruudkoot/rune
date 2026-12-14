(* Word8Array: mutable arrays of bytes, a type of their own with identity
   equality, whose vectors are those of `Word8Vector`: the buffers of binary
   input and output. An array takes a byte an element and is laid out as C
   has an array of bytes; `vector`, `copy` and `copyVec` move the bytes in
   one step. The library also sees the VM's array of bytes behind each one
   (`bytes`), which the primitives that read and write in place take
   (NetSys; docs/plans/lib/net.md, D2) and which the seal file hides.

   Implements: MONO_ARRAY where type vector = Word8Vector.vector where type
   elem = Word8.word *)
structure Word8Array :> sig
                          include MONO_ARRAY where type vector = Word8Vector.vector where type elem = Word8.word
                          val bytes : array -> RuneBytes.bytes
                        end =
struct
  structure Bytes = RuneByteArrayFn (structure V = Word8Vector
                                     fun toChar w = chr (Word8.toInt w)
                                     fun fromChar c = Word8.fromInt (ord c)
                                     val vectorOf = Word8Vector.fromString
                                     val stringOf = Word8Vector.toString)
  open Bytes
  fun bytes (a : array) : RuneBytes.bytes = a
end
