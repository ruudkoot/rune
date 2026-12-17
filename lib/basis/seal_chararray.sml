(* What a program sees of the array of characters: the members MONO_ARRAY
   names, without the VM's array of bytes behind it, which the library's
   slices move bytes with. *)
structure CharArray : MONO_ARRAY where type vector = CharVector.vector where type elem = char = CharArray
