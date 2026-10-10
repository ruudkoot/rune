(* Item: Section 4.11, item 2, reason 1 [minor]. "There is no requirement for
   datatype constructors in sharing specifications or type realisations to
   be consistent": datatype t = A | B datatype u = C sharing type t = u is a
   legal specification, and as a functor argument "it allows a mix of
   constructors to appear in matches in the functor's body, rendering the
   terms of irredundancy and exhaustiveness completely meaningless".
   Book: prints:ok -- the signature is legal (Section G.9: inconsistent
   signatures are "not very significant in practice"); what the required
   warning on f is, the book cannot say.
   Fix:  prints:ok -- "there is no simple fix"; HaMLet "makes no attempt to
   detect this situation, so generation of warnings is arbitrary".
   Tests: a match over constructors of two datatypes shared into one, in a
   functor body; the warnings the oracles give are the observation. *)
signature S = sig
  datatype t = A | B
  datatype u = C
  sharing type t = u
end
functor F (X : S) = struct
  fun f X.A = 1 | f X.C = 2
end
val () = print "ok\n"
