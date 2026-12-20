(* Adams-Dybvig (2008) two-phase cycle-safe structural equality (`equal?`)
   (docs/plans/language/scheme.md, D20, M7).

   Phase 1 performs zero-allocation bounded recursive descent up to depth 64.
   Phase 2 falls back to an explicit worklist with Union-Find over lazy
   GC-safe local object identifiers (`Runtime.same` bucket lookup, never
   hashing raw memory addresses and retaining zero global state).

   Area: Compiler and languages *)
signature SCM_EQUAL =
sig
  (* `equal (a, b)` implements cycle-safe Scheme `equal?` over `ScmVal.scm_val`.

     Terminates on arbitrary cyclic graphs in pairs and vectors, and behaves
     like `ScmVal.eqv` on all atomic and opaque values. *)
  val equal : ScmVal.scm_val * ScmVal.scm_val -> bool
end
