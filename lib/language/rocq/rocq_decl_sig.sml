(* What a compiled library of Rocq declares.

   These types say what the file says. They leave out what is there for Rocq's
   virtual machine, and they follow the kernel's own division: a library is a
   module, a module has fields, a proof is apart from its constant. Much
   follows from the rest and is there for convenience, as the counts of
   arguments and the second form of a constructor's type: a kernel derives
   those and compares.

   Terms are of the store that the file was read into, and what is a type of
   `RocqNames` is of its tables.

   Rewrite rules have no place here: a file with any is declined.

   Area: Compiler and languages *)
signature ROCQ_DECL =
sig
  (* A term of the store that the file was read into. *)
  type term = TermStore.term

  (* ---- Contexts and universes ---- *)

  (* What a context has: an assumption, or a definition of the value. *)
  type 'name declared = {name : 'name, ty : term, value : term option}

  (* The outermost first. Each is under all those before it. *)
  type context = RocqNames.binder declared list

  (* The variables of a section, as `named` of the store has them. *)
  type sectionContext = (RocqNames.identifier * RocqNames.relevance) declared list

  datatype order =
      Less
    | AtMost
    | Equal

  (* `eliminations` are pairs of qualities of which the first may be eliminated
     into the second. *)
  type constraints =
    {eliminations : (RocqNames.quality * RocqNames.quality) list,
     levels : (RocqNames.level * order * RocqNames.level) list}

  (* What a polymorphic declaration binds: qualities and levels, with the names
     that they were given. In the declaration they are `QVariable i` and
     `LevelVariable i`. *)
  type universeContext =
    {qualities : RocqNames.identifier option vector, levels : RocqNames.identifier option vector,
     constraints : constraints}

  datatype universes =
      Monomorphic
    | Polymorphic of universeContext

  (* New levels with what is asked of them. *)
  type levels =
    {levels : RocqNames.level list, constraints : (RocqNames.level * order * RocqNames.level) list}

  (* ---- Substitutions of paths ---- *)

  (* What a resolver says of a name: put the term in its place where a functor
     is applied, at this level of inlining, or the term that the constant has
     where there is none; or it stands for another. *)
  datatype hint =
      Inline of int * (term * universeContext) option
    | Equivalent of RocqNames.kernelName

  (* What the names in a module stand for: `hints` for those that differ from
     what `paths` says of the path they are in.

     Its `number`, and that of a substitution and of a discharge, is to know it
     by: two that were read with one number are the same, and what a kernel has
     worked out for one, as a table of the hints, serves wherever the file has it
     again. Of all that were read since the program began no other has it. *)
  type resolver =
    {number : int, path : RocqNames.modulePath, paths : (RocqNames.modulePath * RocqNames.modulePath) list,
     hints : (RocqNames.kernelName * hint) list}

  (* `replaced` is each path that is replaced, with the resolver of what comes in
     its place, whose `path` it is. *)
  type substitution = {number : int, replaced : (RocqNames.modulePath * resolver) list}

  (* ---- Proofs ---- *)

  (* The variables and universes of a section that a constant or a block of the
     section took as arguments when the section was closed. `arguments` has the
     innermost first, and none that is a definition. *)
  type reuse = {arguments : RocqNames.identifier list, instance : RocqNames.instance}

  (* What closing a section does to a proof in it: what is in `constants` and
     `blocks` is given its arguments, and then the proof is put under `context`
     and `universes`. `instance` is what the bound universes were in it. *)
  type discharge =
    {number : int, constants : (RocqNames.constant * reuse) list, blocks : (RocqNames.block * reuse) list,
     context : sectionContext, universes : universeContext, instance : RocqNames.instance}

  (* Where the proof of a constant is: number `index` of the library's. It is to
     be changed first by the sections, then by the substitutions, both in the
     order of these lists. *)
  type proof =
    {library : Names.name, index : int, sections : discharge list, substitutions : substitution list}

  (* ---- Flags ---- *)

  (* When conversion unfolds a constant: first, last, or by its level, of which
     0 is what a constant has that no command was given for. *)
  datatype strategy =
      Expand
    | Level of int
    | Last

  (* The members of `items`, or with `others` all that are not. *)
  type 'item choice = {others : bool, items : 'item list}

  (* The strategies that a declaration was checked under, and what the tactics
     took to be transparent. *)
  type strategies =
    {variables : (RocqNames.identifier * strategy) list,
     constants : (RocqNames.constant * strategy) list,
     projections : (RocqNames.projection * strategy) list,
     transparentVariables : RocqNames.identifier choice,
     transparentConstants : RocqNames.constant choice,
     transparentProjections : RocqNames.projection choice}

  (* How a declaration was checked. The first four are false where a check was
     left out: of the guard condition, of positivity, of universes, and of what
     a quality may be eliminated into. `sharedReduction`, `dependencyHeuristic`,
     `machine` and `native` change how conversion goes about its work, and no
     answer. The rest are rules of the theory. *)
  type flags =
    {guarded : bool, positive : bool, universes : bool, eliminations : bool,
     strategies : strategies, sharedReduction : bool, dependencyHeuristic : bool, machine : bool,
     native : bool, indicesMatter : bool, impredicativeSet : bool, sprop : bool, uip : bool}

  (* ---- Constants ---- *)

  (* The operations on 63-bit integers, floats, arrays and strings, in the order
     and with the names of Rocq's kernel. *)
  datatype primitive =
      Int63head0 | Int63tail0 | Int63add | Int63sub | Int63mul | Int63div | Int63mod | Int63divs
      | Int63mods | Int63lsr | Int63lsl | Int63asr | Int63land | Int63lor | Int63lxor | Int63addc
      | Int63subc | Int63addCarryC | Int63subCarryC | Int63mulc | Int63diveucl | Int63div21
      | Int63addMulDiv | Int63eq | Int63lt | Int63le | Int63lts | Int63les | Int63compare
      | Int63compares | Float64opp | Float64abs | Float64eq | Float64lt | Float64le | Float64compare
      | Float64equal | Float64classify | Float64add | Float64sub | Float64mul | Float64div
      | Float64sqrt | Float64ofUint63 | Float64normfr_mantissa | Float64frshiftexp
      | Float64ldshiftexp | Float64next_up | Float64next_down | Arraymake | Arrayget | Arraydefault
      | Arrayset | Arraycopy | Arraylength | Stringmake | Stringlength | Stringget | Stringsub
      | Stringcat | Stringcompare

  (* A constant is assumed, and may be given a level at which functors inline it;
     defined; proved, its proof being apart; or an operation. *)
  datatype definition =
      Assumed of int option
    | Defined of term
    | Proved of proof
    | Primitive of primitive

  (* `sectionInstance` is the universes of the sections around it that it was
     declared in, and is empty in a closed library. `inlined` is whether the
     extraction of programs puts it in line. *)
  type constant =
    {definition : definition, ty : term, relevance : RocqNames.relevance, universes : universes,
     sectionInstance : RocqNames.instance, inlined : bool, flags : flags}

  (* ---- Inductive types ---- *)

  datatype eta =
      AlwaysEta
    | MaybeEta
    | NoEta

  (* A record without primitive projections is as any inductive type; one with
     them has for each its name, its relevance and its type, under the parameters
     and a value of the record, whose binder is called `binder`. *)
  datatype record =
      NoRecord
    | PlainRecord
    | PrimitiveRecord of
        {binder : RocqNames.identifier,
         projections : {name : RocqNames.identifier, relevance : RocqNames.relevance, ty : term} vector,
         eta : eta}

  (* Whether matching on a value gives results of the sort of its type alone:
     always, or where one of these qualities is not below that of the type. *)
  datatype squash =
      NotSquashed
    | Squashed
    | SquashedFor of RocqNames.quality list

  (* A constructor. `ty` is its type as it was declared, after the parameters,
     and it is that of `context`, the parameters among it, and `result`.
     `arguments` is how many it has after the parameters, `declarations` with the
     local definitions among them. In both the types of the block are `ind`s. *)
  type constructor =
    {name : RocqNames.identifier, ty : term, context : context, result : term, arguments : int,
     declarations : int}

  (* What an argument of a constructor is to the guard condition: no recursive
     one, one of an inductive type, or one of a primitive type that holds
     others. *)
  datatype recursive =
      NotRecursive
    | InductiveArgument of RocqNames.inductive
    | PrimitiveArgument of RocqNames.constant

  (* The recursive structure of a type as a finite automaton: of each state what
     it is, and for each constructor the state of each argument. *)
  type automaton = {start : int, states : (recursive * int vector vector) vector}

  (* A type of a block. `arity` is its type as it was declared, and it is that of
     `context`, the parameters among it, and `sort`. `arguments` is how many it
     has after the parameters, `declarations` with the local definitions among
     them. `needsIndicesNotToMatter` is whether it would not be accepted where
     indices matter for universes. *)
  type inductive =
    {name : RocqNames.identifier, arity : term, context : context, sort : RocqNames.sort,
     relevance : RocqNames.relevance, arguments : int, declarations : int,
     constructors : constructor vector, record : record, squash : squash, automaton : automaton,
     needsIndicesNotToMatter : bool}

  (* A block that is polymorphic although `ind`s of it have no instance: what it
     is applied to says what its levels are. They are those of `context`, and
     variables in all of the block. Of each parameter that is no definition,
     `parameters` has the sort whose variables that parameter binds, if it binds
     any; `sort` is that of the type, and `defaults` is what the variables are
     where no argument says it. *)
  type template =
    {parameters : RocqNames.sort option list, sort : RocqNames.sort, context : universeContext,
     defaults : RocqNames.instance}

  (* How a type depends on a level: not, growing with it, or in any way. *)
  datatype variance =
      Independent
    | Covariant
    | Invariant

  datatype finiteness =
      Finite
    | CoFinite
    | NonRecursive

  (* A block. `context` is the parameters, `parameters` how many are no
     definitions, and the first `uniform` of them are the same in all the block.
     `matching` is whether a match on it is allowed outside its module, where
     that was said. *)
  type block =
    {types : inductive vector, finiteness : finiteness, parameters : int, uniform : int,
     context : context, universes : universes, template : template option,
     variance : variance vector option, sectionVariance : variance vector option,
     sectionInstance : RocqNames.instance, matching : bool option, flags : flags}

  (* ---- Modules ---- *)

  (* A module as it was written. *)
  datatype expression =
      Path of RocqNames.modulePath
    | Apply of expression * RocqNames.modulePath
    | WithModule of expression * RocqNames.identifier list * RocqNames.modulePath
    | WithDefinition of expression * RocqNames.identifier list * term * universeContext option

  (* The same under so many parameters of functors, which the body of the
     module names. *)
  type functorExpression = {parameters : int, body : expression}

  (* A module, and what it is made of.

     * `implementation`: none (`Abstract`), just what the body says
       (`AsSigned`), an expression, or fields, with their resolver.
     * `body`: its fields, under the parameters of a functor.
     * `written`: the module type as it was written, if it was. *)
  datatype field =
      ConstantField of constant
    | BlockField of block
    | ModuleField of moduleBody
    | TypeField of moduleType
  and signatureBody =
      Fields of (RocqNames.identifier * field) list
    | Functor of RocqNames.modulePath * moduleType * signatureBody
  and implementation =
      Abstract
    | AsSigned
    | Expression of functorExpression
    | Implemented of resolver * (RocqNames.identifier * field) list
  and moduleBody =
      Module of
        {implementation : implementation, body : signatureBody, written : functorExpression option,
         resolver : resolver}
  and moduleType =
      ModuleType of {body : signatureBody, written : functorExpression option, resolver : resolver}

  (* ---- Libraries ---- *)

  (* What a library says that Rocq's kernel is to build in: an inductive type
     that the operations give, or the constant that is a primitive type. *)
  datatype builtIn =
      BoolType of RocqNames.inductive
    | CarryType of RocqNames.inductive
    | PairType of RocqNames.inductive
    | ComparisonType of RocqNames.inductive
    | FloatComparisonType of RocqNames.inductive
    | FloatClassType of RocqNames.inductive
    | Int63Type of RocqNames.constant
    | Float64Type of RocqNames.constant
    | StringType of RocqNames.constant
    | ArrayType of RocqNames.constant

  (* A library that was compiled.

     * `body`: all its declarations, as one module.
     * `levels`: the levels that its declarations use and the constraints on
       them, of its monomorphic proofs too.
     * `qualities`, `eliminations`: the same of qualities.
     * `requires`: the libraries it was compiled with, and of each the digest.
     * `rewriteRules`: whether it was compiled with rewrite rules allowed.
     * `builtIns`: in the order in which they are to be registered. *)
  type library =
    {name : Names.name, body : moduleBody, levels : levels, qualities : RocqNames.quality list,
     eliminations : (RocqNames.quality * RocqNames.quality) list,
     requires : (Names.name * string) list, rewriteRules : bool, builtIns : builtIn list}
end
