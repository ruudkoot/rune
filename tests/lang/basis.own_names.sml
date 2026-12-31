(* A structure, a functor or a signature of the program's own may have a name
   that the Basis Library keeps for itself, at the top level and in a local
   scope; RuneForeign is the library's and is named by programs. *)
structure RuneLock = struct val a = "the program's" datatype t = T of int exception E end
functor RuneIntNFn (val n : int) = struct val m = n + 1 end
signature RUNE_MONO_VECTOR_EQ = sig val b : string end
structure RuneShow : RUNE_MONO_VECTOR_EQ = struct val b = "own" val c = () end
structure N = RuneIntNFn (val n = 1)
val () = print (RuneLock.a ^ " " ^ RuneShow.b ^ " " ^ Int.toString N.m ^ "\n")
val f = let open RuneLock in fn T n => n end
val () = print (Int.toString (f (RuneLock.T 3)) ^ "\n")
val () = (raise RuneLock.E) handle RuneLock.E => print "E\n"
local structure RuneDynamic = struct fun cast (n : int) = Int.toString n end
in val () = print (RuneDynamic.cast 4 ^ "\n") end
structure F = RuneForeign
