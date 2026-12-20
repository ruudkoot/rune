(* First structure in multi-module file.

   Implements: MULTI_A *)
structure MultiA : MULTI_A =
struct
  val a = 3
end

(* Second structure in multi-module file. *)
structure MultiB =
struct
  (* Value b. *)
  val b = 4
end
