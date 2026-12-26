(* The types of `ROCQ_DECL`, and nothing else.

   Implements: ROCQ_DECL *)
structure RocqDecl : ROCQ_DECL =
struct
  type term = TermStore.term

  type 'name declared = {name : 'name, ty : term, value : term option}

  type context = RocqNames.binder declared list

  type sectionContext = (RocqNames.identifier * RocqNames.relevance) declared list

  datatype order =
      Less
    | AtMost
    | Equal

  type constraints =
    {eliminations : (RocqNames.quality * RocqNames.quality) list,
     levels : (RocqNames.level * order * RocqNames.level) list}

  type universeContext =
    {qualities : RocqNames.identifier option vector, levels : RocqNames.identifier option vector,
     constraints : constraints}

  datatype universes =
      Monomorphic
    | Polymorphic of universeContext

  type levels =
    {levels : RocqNames.level list, constraints : (RocqNames.level * order * RocqNames.level) list}

  datatype hint =
      Inline of int * (term * universeContext) option
    | Equivalent of RocqNames.kernelName

  type resolver =
    {number : int, path : RocqNames.modulePath, paths : (RocqNames.modulePath * RocqNames.modulePath) list,
     hints : (RocqNames.kernelName * hint) list}

  type substitution = {number : int, replaced : (RocqNames.modulePath * resolver) list}

  type reuse = {arguments : RocqNames.identifier list, instance : RocqNames.instance}

  type discharge =
    {number : int, constants : (RocqNames.constant * reuse) list, blocks : (RocqNames.block * reuse) list,
     context : sectionContext, universes : universeContext, instance : RocqNames.instance}

  type proof =
    {library : Names.name, index : int, sections : discharge list, substitutions : substitution list}

  datatype strategy =
      Expand
    | Level of int
    | Last

  type 'item choice = {others : bool, items : 'item list}

  type strategies =
    {variables : (RocqNames.identifier * strategy) list,
     constants : (RocqNames.constant * strategy) list,
     projections : (RocqNames.projection * strategy) list,
     transparentVariables : RocqNames.identifier choice,
     transparentConstants : RocqNames.constant choice,
     transparentProjections : RocqNames.projection choice}

  type flags =
    {guarded : bool, positive : bool, universes : bool, eliminations : bool,
     strategies : strategies, sharedReduction : bool, dependencyHeuristic : bool, machine : bool,
     native : bool, indicesMatter : bool, impredicativeSet : bool, sprop : bool, uip : bool}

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

  datatype definition =
      Assumed of int option
    | Defined of term
    | Proved of proof
    | Primitive of primitive

  type constant =
    {definition : definition, ty : term, relevance : RocqNames.relevance, universes : universes,
     sectionInstance : RocqNames.instance, inlined : bool, flags : flags}

  datatype eta =
      AlwaysEta
    | MaybeEta
    | NoEta

  datatype record =
      NoRecord
    | PlainRecord
    | PrimitiveRecord of
        {binder : RocqNames.identifier,
         projections : {name : RocqNames.identifier, relevance : RocqNames.relevance, ty : term} vector,
         eta : eta}

  datatype squash =
      NotSquashed
    | Squashed
    | SquashedFor of RocqNames.quality list

  type constructor =
    {name : RocqNames.identifier, ty : term, context : context, result : term, arguments : int,
     declarations : int}

  datatype recursive =
      NotRecursive
    | InductiveArgument of RocqNames.inductive
    | PrimitiveArgument of RocqNames.constant

  type automaton = {start : int, states : (recursive * int vector vector) vector}

  type inductive =
    {name : RocqNames.identifier, arity : term, context : context, sort : RocqNames.sort,
     relevance : RocqNames.relevance, arguments : int, declarations : int,
     constructors : constructor vector, record : record, squash : squash, automaton : automaton,
     needsIndicesNotToMatter : bool}

  type template =
    {parameters : RocqNames.sort option list, sort : RocqNames.sort, context : universeContext,
     defaults : RocqNames.instance}

  datatype variance =
      Independent
    | Covariant
    | Invariant

  datatype finiteness =
      Finite
    | CoFinite
    | NonRecursive

  type block =
    {types : inductive vector, finiteness : finiteness, parameters : int, uniform : int,
     context : context, universes : universes, template : template option,
     variance : variance vector option, sectionVariance : variance vector option,
     sectionInstance : RocqNames.instance, matching : bool option, flags : flags}

  datatype expression =
      Path of RocqNames.modulePath
    | Apply of expression * RocqNames.modulePath
    | WithModule of expression * RocqNames.identifier list * RocqNames.modulePath
    | WithDefinition of expression * RocqNames.identifier list * term * universeContext option

  type functorExpression = {parameters : int, body : expression}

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

  type library =
    {name : Names.name, body : moduleBody, levels : levels, qualities : RocqNames.quality list,
     eliminations : (RocqNames.quality * RocqNames.quality) list,
     requires : (Names.name * string) list, rewriteRules : bool, builtIns : builtIn list}
end
