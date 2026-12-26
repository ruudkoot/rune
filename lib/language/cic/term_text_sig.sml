(* Terms as text, for tests and for people who look for a fault.

   The numbers of the theory are printed as numbers: what a name or a level is
   called is the theory's to say. It asks a node for every part it has, each
   through the store's signature, so two stores that print the same hold the
   same.

   Area: Compiler and languages *)
signature TERM_TEXT =
sig
  (* The store. *)
  type store

  (* Its terms. *)
  type term

  (* `node (s, t)` is the node of `t` on one line, the kind first and its
     children by their numbers: `App #3 #5`. *)
  val node : store * term -> string

  (* `term depth (s, t)` is `t` written out in brackets, as `(App (Const 2 0)
     (Var 0))`, with the number alone of what lies deeper than `depth`. *)
  val term : int -> store * term -> string
end
