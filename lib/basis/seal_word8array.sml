(* What a program sees of the array of bytes: the members MONO_ARRAY names,
   without the VM's array of bytes behind it, which the library hands to the
   primitives that move bytes in place. *)
structure Word8Array : MONO_ARRAY where type vector = Word8Vector.vector where type elem = Word8.word = Word8Array
