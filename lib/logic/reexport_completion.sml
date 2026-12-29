(* Equational completion procedures (Classic Knuth-Bendix, Huet, Ordered, and
   Peterson-Stickel AC completion) with verifiable equational proof chains,
   re-exported from `lib/logic/rewrite`.

   Area: Logic and solvers *)
signature COMPLETION = COMPLETION

(* Equational completion procedures re-exported from `lib/logic/rewrite`.

   Implements: COMPLETION *)
structure Completion : COMPLETION =
struct
  open LogicRewriteCoreFriend.Completion
end
