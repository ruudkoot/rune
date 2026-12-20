(* Separate editor parser sharing ParserCoreFn with the batch parser.
   This module owns no global mutable compiler state. *)
structure SyntaxParser =
struct
  local
    (* Editor parsing records its own dependencies, without mutating Usage.
       The ids of this parse's nodes come from a count of its own; a tree is
       given the session's ids where it is copied for the elaborator
       (SyntaxAst.copy, CompilerSyntax.bridge). *)
    structure Core = ParserCoreFn
      (struct
         type id_gen = int ref
         fun newIdGen () = ref 0
         fun freshId r = let val n = !r in r := n + 1; n end
         fun lookupFixity ({table, ...} : Fixity.env, name) =
           getOpt (StringMap.find (table, name), Fixity.Nonfix)
         val recover = true
       end)
  in
    datatype item = datatype Core.item
    datatype ctx = datatype Core.ctx
    val parseChunk = Core.parseChunk
  end
end
