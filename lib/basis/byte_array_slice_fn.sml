(* The functor behind the slices of the arrays of bytes, Word8ArraySlice and
   CharArraySlice: those of RuneMonoArraySliceFn, but `vector`, `copy` and
   `copyVec` are each one primitive that moves the bytes, on the VM's array
   of bytes behind the array (`A.bytes`), rather than a loop over the
   elements. *)
functor RuneByteArraySliceFn (structure V : MONO_VECTOR
                              structure A : sig
                                              include MONO_ARRAY where type elem = V.elem where type vector = V.vector
                                              val bytes : array -> RuneBytes.bytes
                                            end
                              structure VS : MONO_VECTOR_SLICE where type elem = V.elem where type vector = V.vector
                              val vectorOf : string -> V.vector     (* the string as the vector: nothing is copied *)
                              val stringOf : V.vector -> string) =
struct
  structure S = RuneMonoArraySliceFn (structure V = V structure A = A structure VS = VS)
  open S

  fun vector (s : slice) =
    let val (a, i, n) = base s in vectorOf (RuneBytes.extract (A.bytes a, i, n)) end
  (* the primitive moves the bytes as memmove does, so overlapping ranges of
     one array are right *)
  fun copy {src : slice, dst, di} =
    let val (a, i, n) = base src
    in
      if di < 0 orelse di > A.length dst - n then raise Subscript
      else RuneBytes.blit (A.bytes a, i, A.bytes dst, di, n)
    end
  fun copyVec {src : vector_slice, dst, di} =
    let val (v, i, n) = VS.base src
    in
      if di < 0 orelse di > A.length dst - n then raise Subscript
      else RuneBytes.blitString (stringOf v, i, A.bytes dst, di, n)
    end
end
