(* Item: Section 5.7, rules 64 and 78 [minor]. "Both rules lack side
   conditions to ensure consistent arities for domain and range of the
   constructed realisation. Because phi can hence fail to be well-formed
   (section 5.2), the application phi(E) is not well-defined."
   Book: ill-defined -- rule 64 builds phi = {t |-> Lambda().int} for a t of
   arity 1; Section 5.2's definition of a realisation does not admit it and
   phi(E) has no meaning.
   Fix:  reject(type-arity) -- the side condition t in TyName(k) (HaMLet
   adds the check).
   Tests: where type at a different arity than the specification. *)
signature S = sig type 'a t end where type t = int
val () = print "ok\n"
