(* XML Document Type Definitions (DTD): attribute types, default declarations,
   content models, notations, unparsed entities and compiled DTD state.

   When DTD validation is active, element content models are checked for
   1-unambiguity (Brueggemann-Klein 1993, XML 1.0 section 3.2.1 / Appendix E)
   and compiled directly to deterministic Glushkov automata whose runtime
   state per open element is a single integer.

   Area: XML and Web *)
signature XML_DTD =
sig
  (* Declared type of an attribute from `<!ATTLIST ...>`. *)
  datatype attr_type =
      CData
    | Id
    | IdRef
    | IdRefs
    | Entity
    | Entities
    | Nmtoken
    | Nmtokens
    | NotationAttr of string list
    | Enumeration of string list

  (* Defaulting mode of an attribute declaration. *)
  datatype default_decl =
      Required
    | Implied
    | Default of string
    | Fixed of string

  (* A particle inside an element-only content model (`<!ELEMENT ...>`). *)
  datatype content_particle =
      NameCp of string
    | ChoiceCp of content_particle list
    | SeqCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  (* The content specification of an `<!ELEMENT ...>` declaration. *)
  datatype content_spec =
      EmptySpec
    | AnySpec
    | MixedSpec of string list
    | ChildrenSpec of content_particle

  (* An Infoset Notation Information Item (`<!NOTATION ...>`). *)
  type notation_info = {
    name : string,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  (* An Infoset Unparsed Entity Information Item (`<!ENTITY ... NDATA ...>`). *)
  type unparsed_entity_info = {
    name : string,
    publicId : string option,
    systemId : string,
    notationName : string,
    baseUri : string option
  }

  (* Compiled DTD holding element DFAs, attribute lists, entities and notations. *)
  type dtd

  (* The empty DTD containing no declarations.

     Example: `null (notations empty) andalso null (unparsedEntities empty) andalso allDeclarationsProcessed empty` *)
  val empty : dtd

  (* `notations d` is the list of notations declared in `d`, ordered by name. *)
  val notations : dtd -> notation_info list

  (* `unparsedEntities d` is the list of unparsed entities declared in `d`,
     ordered by name. *)
  val unparsedEntities : dtd -> unparsed_entity_info list

  (* `allDeclarationsProcessed d` is whether all DTD declarations were read
     (Infoset `[all declarations processed]`).

     It is `false` in non-validating mode when an external DTD subset or
     external parameter entity was not read. *)
  val allDeclarationsProcessed : dtd -> bool

  (* ---- Shared Brueggemann-Klein 1-unambiguous Glushkov DFA compiler ---- *)

  (* Deterministic Glushkov automaton for a 1-unambiguous content model.
     State `0` is the start state; states `1..m` correspond to leaf positions. *)
  type dfa = {
    numStates : int,
    accepting : bool vector,
    transitions : int StringMap.map vector
  }

  (* Result of compiling a content particle with 1-unambiguity checking. *)
  datatype compile_result =
      DfaOk of dfa
    | DfaAmbiguous of string
    | DfaTooLarge of int

  (* `compileGlushkov {maxStates, particle, nullableTok}` checks 1-unambiguity
     and compiles `particle` to a Glushkov DFA capped at `maxStates`.

     Treats leaf tokens matching `nullableTok` (e.g. `SOME "#PCDATA"` for
     SGML mixed content) as nullable and repeatable. *)
  val compileGlushkov : {
    maxStates : int option,
    particle : content_particle,
    nullableTok : string option
  } -> compile_result

  (* `stepDfa (dfa, state, elemName)` advances `dfa` from `state` on `elemName`,
     returning `SOME nextState` or `NONE` if rejected. *)
  val stepDfa : dfa * int * string -> int option

  (* `isAcceptingDfa (dfa, state)` is `true` iff `state` is an accepting state
     of `dfa`. *)
  val isAcceptingDfa : dfa * int -> bool
end
