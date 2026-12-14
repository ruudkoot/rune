(* CharArray: mutable arrays of characters, a type of their own with
   identity equality. Their vectors are strings: `vector` gives a `string`,
   and `copyVec` copies one in. An array takes a byte a character. The
   library also sees the VM's array of bytes behind each one (`bytes`),
   which `CharArraySlice` moves bytes with and which the seal file hides.

   Implements: MONO_ARRAY where type vector = CharVector.vector where type
   elem = char *)
structure CharArray :> sig
                         include MONO_ARRAY where type vector = CharVector.vector where type elem = char
                         val bytes : array -> RuneBytes.bytes
                       end =
struct
  structure Bytes = RuneByteArrayFn (structure V = CharVector
                                     fun toChar c = c
                                     fun fromChar c = c
                                     fun vectorOf (s : string) = s
                                     fun stringOf (s : string) = s)
  open Bytes
  fun bytes (a : array) : RuneBytes.bytes = a
end
