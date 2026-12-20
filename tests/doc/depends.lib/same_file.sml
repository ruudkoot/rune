(* Same-file signature. *)
signature SAME_FILE =
sig
  (* Value in same-file pair. *)
  val one : int
end

(* Same-file structure.

   Implements: SAME_FILE *)
structure SameFile : SAME_FILE =
struct
  val one = 1
end
