(* The store that the readers, the kernels and the erasers use. They name it
   and no other, so another implementation takes its place here. What
   `PackedStore` has beside this signature is for its own tests.

   Implements: TERM_STORE *)
structure TermStore : TERM_STORE = PackedStore
