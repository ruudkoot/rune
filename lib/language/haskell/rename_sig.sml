(* Haskell 98's renamer (the haskell98 roadmap's M12): every name of a
   module's tree resolved to what it stands for, in the scope that
   `HsModules` gives the module and the scopes its own bindings make.

   The renamed tree is a tree of `HsAst`, with every name rewritten: a name
   of the top level is its entity, qualified by the identity of the module
   that defines it (`{qual = home, name = name}`), and a local one, a
   variable a pattern or a local declaration binds, is unqualified and made
   unique with a `#` and a number, which no name of the source can hold.
   Type variables and the built-in names (`()`, `[]`, `:`, the tuples',
   `(->)`) stay as they are written. The static checks that need names
   are made here: a name in scope, and standing for one entity; a
   constructor applied to as many patterns as it takes; one definition of a
   name in a group of bindings, its clauses together; a signature or a
   fixity declaration only for what its group defines; an instance's method
   one of its class's.

   GHC's names of records (the haskell2010 roadmap's M19) are read here
   too: a field of a construction or a pattern is one of its constructor's
   type (DisambiguateRecordFields), a name of an update's that stands for
   several types' fields the one of the type that has a field of each name
   it gives (DuplicateRecordFields), a record's `..` the constructor's
   fields (RecordWildCards), and a field without its selector names no
   value (NoFieldSelectors).

   Area: Compiler and languages *)
signature HS_RENAME =
sig
  (* The associativity and the precedence of an operator. *)
  type fixity = HsAst.fixity * int

  (* What a module's renaming gives: the tree, the fixities declared for
     its local operators, by their unique names, and the errors, in the
     order of the source. *)
  type renamed = {module : HsAst.module, localFixities : fixity StringMap.map,
                  errors : (HsSource.span * string) list}

  (* `rename {id, scope, defOf, language, fieldsOf, withheld} m` renames
     the module `m` of identity `id`, whose scope is `scope`, read under
     `language`.

     `defOf` gives the definition of every entity of the program by
     `HsModules.key`, and `fieldsOf` the fields' names of a constructor
     declared with fields, in order, by its key (HsModules.recordFields),
     NONE for any other. `withheld` is what the Prelude exports where the
     module's language leaves out its implicit import (NoImplicitPrelude),
     else nothing: the error of a name not in scope that is one of these
     gives the hint of ImplicitPrelude (the haskell2010 roadmap's D11). *)
  val rename : {id : string, scope : HsModules.scope, defOf : string -> HsModules.def option, language : HsLanguage.t,
                fieldsOf : string -> string list option, withheld : HsModules.entity list}
               -> HsAst.module -> renamed

  (* `topFixities (id, m)` is the fixities that the module `m` of identity
     `id` declares at its top level and in its classes, by the key of the
     operator's entity. *)
  val topFixities : string * HsAst.module -> (string * fixity) list
end
