(* The names of Haskell 98's modules (the Report's chapter 5; the haskell98
   roadmap's D29, D30): what each module defines, what it exports, and what
   is in scope in it, over a group of modules that import one another.

   An entity is a thing a name can stand for: its name space, the module
   that defines it, by that module's identity, and its name. A name stands
   for zero, one or several entities, and is an error only where it is used
   and stands for other than one, in the manner of Diatchki, Jones and
   Hallgren 2002. Within a strongly connected group of modules the exports
   and the scopes are defined by each other, and are solved by iteration
   from nothing: the least fixpoint, rhc's one reading of chapter 5 (D29's
   A; the haskell2010 roadmap's D8 and tests/hs/readings.md's R161), where
   no export justifies itself. Instances are not names, and every instance
   a program declares is visible in all of it.

   Area: Compiler and languages *)
signature HS_MODULES =
sig
  (* The two name spaces: values (variables, constructors, fields,
     methods) and types (type constructors, synonyms, classes). *)
  datatype space = Value | Type

  (* An entity: its space, the identity of the module that defines it, and
     its name.

     A module's identity is its name for a module of the program, and its
     library's name, a colon and its name for a library's: a program's
     `Char` is not the library's. *)
  type entity = {space : space, home : string, name : string}

  (* `key e` is `e` as a string, unique to it, for maps and sets. *)
  val key : entity -> string

  (* `moduleName id` is the name of the module of identity `id`, without
     its library. *)
  val moduleName : string -> string

  (* What a top-level definition is. *)
  datatype sort =
      Var        (* a variable *)
    | Con        (* a data constructor *)
    | Field      (* a field of a record *)
    | Label      (* a field of a record without its selector, which names no value but in a record (NoFieldSelectors) *)
    | Method     (* a class's method *)
    | TyCon      (* a type constructor of `data` or `newtype` *)
    | Synonym    (* a type synonym *)
    | Class      (* a class *)

  (* A top-level definition: its entity, what it is, and where it is.

     With them, the type or class it belongs to, for a constructor, a field
     or a method, and the number of arguments a constructor takes. *)
  type def = {entity : entity, sort : sort, parent : entity option, arity : int, span : HsSource.span}

  (* `defs (id, language, m)` is what the module `m` of identity `id`,
     read under `language`, defines at its top level, each once, in the
     order of the source.

     A field's entity has the field's name, unless a field of another type
     of the module has it too, under DuplicateRecordFields, or another
     value of the module, under NoFieldSelectors: then `fieldName` of the
     name and its type's. *)
  val defs : string * HsLanguage.t * HsAst.module -> def list

  (* `fieldName (label, tycon)` is the name of the entity of the field
     `label` of the type `tycon` where its own is another's: no name of the
     source has it. *)
  val fieldName : string * string -> string

  (* `label name` is the name of an entity as the source writes it: a
     field's own, where it is `fieldName`'s; any other name itself. *)
  val label : string -> string

  (* `recordFields (id, language, m)` is the fields of each constructor
     of `m` declared with fields, `C {...}`, by its key.

     Each constructor's fields are in order, each named as `defs` names
     it; `m` is the module of identity `id`. *)
  val recordFields : string * HsLanguage.t * HsAst.module -> (string * string list) list

  (* A module as resolution reads it: its identity, its name, its
     language, its tree, and its imports.

     Each import has the identity of the module it names, the implicit
     import of the Prelude among them where the module has one. *)
  type unit_ = {id : string, name : string, language : HsLanguage.t, ast : HsAst.module,
                imports : (HsAst.import * string) list}

  (* What is in scope in a module: the entities a name stands for, by
     `scopeKey`. *)
  type scope = entity list StringMap.map

  (* `scopeKey (space, qual, name)` is the key of the name `name` qualified
     by `qual`, `""` for none, in the space `space`. *)
  val scopeKey : space * string * string -> string

  (* `lookup (scope, space, qual, name)` is the entities the name stands
     for: none, one, or several. *)
  val lookup : scope * space * string * string -> entity list

  (* What `solve` makes of a group: each module's exports and scope, by
     identity, and the errors of the group's export and import lists. *)
  type solved = {exports : entity list StringMap.map, scopes : scope StringMap.map,
                 errors : (HsSource.span * string) list}

  (* `solve {group, exportsOf, defOf}` solves the exports and the scopes
     of the strongly connected group of modules `group`, at the least
     fixpoint.

     `exportsOf id` gives the exports of a module outside the group,
     solved before it, and `defOf` gives the definition of every entity of
     the program, by `key`. The errors are those of chapter 5: an export
     of what is not in scope, of a module that is not imported, two
     entities exported under one name, an import of what a module does not
     export. *)
  val solve : {group : unit_ list, exportsOf : string -> entity list, defOf : string -> def option} -> solved
end
