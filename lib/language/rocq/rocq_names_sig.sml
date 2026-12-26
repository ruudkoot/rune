(* The names, universes, sorts and annotations of Rocq, each made once and
   known by a number.

   A term of `TERM_STORE` holds numbers where a theory has things of its own.
   For Rocq they are:

   | In the store | The number of |
   |---|---|
   | `named` | an `Identifier`: a variable of a section |
   | `sort` | a `Sort` |
   | `const` | a `Constant` and an `Instance` |
   | `ind` | an `Inductive` and an `Instance` |
   | `con` | a `Constructor` and an `Instance` |
   | binders | a `Binder`: the name and the relevance |
   | `proj` | a `ProjectionUse`; the field is its `argument` |
   | `cast` | a cast, by `castNumber` |
   | `cases` | the family a `Family`, the relevance a `Relevance` |
   | `array` | an `Instance` |

   Number 0 is the commonest: the empty instance, the binder without a name
   whose variable is relevant, *relevant* itself and the default cast.

   **Syntax alone.** Two items are equal when they are written the same. Which
   levels are equal, or which constants stand for one another, is the kernel's.

   Area: Compiler and languages *)
signature ROCQ_NAMES =
sig
  (* The tables, which grow as things are made. *)
  type tables

  (* `new ()` is tables with what has number 0 alone, and *irrelevant*. *)
  val new : unit -> tables

  (* `paths t` is the table that the names of libraries are in: `Corelib.Init.Nat`
     is the name of three parts, the first of them outermost. *)
  val paths : tables -> Names.names

  (* ---- The kinds ---- *)

  (* A word of the language. *)
  eqtype identifier

  (* Where a declaration is: a library, a parameter of a functor, or a module in
     one of these. *)
  eqtype modulePath

  (* A path and the identifier in it. *)
  eqtype kernelName

  (* A constant. *)
  eqtype constant

  (* A block of inductive types that were declared together. *)
  eqtype block

  (* A type of a block. *)
  eqtype inductive

  (* A constructor of an inductive type. *)
  eqtype constructor

  (* A primitive projection of a record. *)
  eqtype projection

  (* A primitive projection as a term has it. *)
  eqtype projectionUse

  (* A universe level. *)
  eqtype level

  (* A universe: the largest of some levels, each with a number added. *)
  eqtype universe

  (* A quality, which is what a sort is without its universe. *)
  eqtype quality

  (* A sort. *)
  eqtype sort

  (* Whether two values of a type are always equal by conversion. *)
  eqtype relevance

  (* What a term says of a binder. *)
  eqtype binder

  (* The qualities and levels that a polymorphic constant is used at. *)
  eqtype instance

  (* What a match repeats of its inductive type. *)
  eqtype family

  (* ---- What they are made of ---- *)

  (* The `number` tells apart the parameters of one `name` in one `library`. *)
  type bound = {number : int, name : identifier, library : Names.name}

  datatype modulePathView =
      Library of Names.name
    | Bound of bound
    | Within of modulePath * identifier

  type kernelNameView = {path : modulePath, label : identifier}

  (* A constant or a block has the name under which it was declared or included,
     `user`, and that of what it stands for, `canonical`. The two are mostly
     one, and it is by the canonical one that Rocq compares. *)
  type globalView = {user : kernelName, canonical : kernelName}

  (* `index` is counted from 0, in the block. *)
  type inductiveView = {block : block, index : int}

  (* `index` is counted from 0, in the type. Rocq counts from 1. *)
  type constructorView = {inductive : inductive, index : int}

  (* `parameters` is how many the record has, and `argument` which argument of
     its constructor after them this is, from 0. *)
  type projectionView = {inductive : inductive, parameters : int, argument : int}

  (* `unfolded` is whether the projection may be reduced already, as when its
     constant has been unfolded. *)
  type projectionUseView = {projection : projection, unfolded : bool, relevance : relevance}

  (* `Set`, a level of a library, and one that a polymorphic declaration binds. A
     `process` that made proofs for others marks its levels with its name. *)
  datatype levelView =
      SetLevel
    | GlobalLevel of {library : Names.name, process : string, number : int}
    | LevelVariable of int

  (* In the order of the file. *)
  type universeView = (level * int) vector

  (* The three constant ones, one that a library declared, and variables: of a
     polymorphic declaration, and of a section. *)
  datatype qualityView =
      QProp
    | QSProp
    | QType
    | QGlobal of {library : Names.name, number : int}
    | QVariable of int
    | QSection of int

  (* The last is `Type` of a quality that is `QGlobal` or a variable. *)
  datatype sortView =
      SSProp
    | SProp
    | SSet
    | SType of universe
    | SQuality of quality * universe

  (* The last is that of a variable. *)
  datatype relevanceView =
      Relevant
    | Irrelevant
    | RelevanceOf of quality

  type binderView = {name : identifier option, relevance : relevance}

  type instanceView = {qualities : quality vector, levels : level vector}

  (* Of each constructor, in their order, how many `arguments` it has after the
     `parameters` of its type, and how many `declarations`: the arguments and
     the local definitions among them. *)
  type familyView =
    {inductive : inductive, parameters : int, arguments : int vector, declarations : int vector}

  (* ---- The tables ---- *)

  structure Identifier : ROCQ_TABLE
    where type tables = tables and type item = identifier and type view = string
  structure ModulePath : ROCQ_TABLE
    where type tables = tables and type item = modulePath and type view = modulePathView
  structure KernelName : ROCQ_TABLE
    where type tables = tables and type item = kernelName and type view = kernelNameView
  structure Constant : ROCQ_TABLE
    where type tables = tables and type item = constant and type view = globalView
  structure Block : ROCQ_TABLE
    where type tables = tables and type item = block and type view = globalView
  structure Inductive : ROCQ_TABLE
    where type tables = tables and type item = inductive and type view = inductiveView
  structure Constructor : ROCQ_TABLE
    where type tables = tables and type item = constructor and type view = constructorView
  structure Projection : ROCQ_TABLE
    where type tables = tables and type item = projection and type view = projectionView
  structure ProjectionUse : ROCQ_TABLE
    where type tables = tables and type item = projectionUse and type view = projectionUseView
  structure Level : ROCQ_TABLE
    where type tables = tables and type item = level and type view = levelView
  structure Universe : ROCQ_TABLE
    where type tables = tables and type item = universe and type view = universeView
  structure Quality : ROCQ_TABLE
    where type tables = tables and type item = quality and type view = qualityView
  structure Sort : ROCQ_TABLE
    where type tables = tables and type item = sort and type view = sortView
  structure Relevance : ROCQ_TABLE
    where type tables = tables and type item = relevance and type view = relevanceView
  structure Binder : ROCQ_TABLE
    where type tables = tables and type item = binder and type view = binderView
  structure Instance : ROCQ_TABLE
    where type tables = tables and type item = instance and type view = instanceView
  structure Family : ROCQ_TABLE
    where type tables = tables and type item = family and type view = familyView

  (* ---- What has a fixed number ---- *)

  (* The instance of a constant that is not polymorphic. *)
  val noInstance : instance

  (* The binder of which nothing is recorded: no name, and *relevant*. *)
  val plainBinder : binder

  (* *Relevant*, number 0. *)
  val relevant : relevance

  (* *Irrelevant*, number 1: the values of a type in `SProp`. *)
  val irrelevant : relevance

  (* How a cast asks to be checked: as any conversion, by Rocq's virtual machine
     or by native code. The answer is to be the same. *)
  datatype cast =
      DefaultCast
    | MachineCast
    | NativeCast

  (* `castNumber c` is 0, 1 and 2 in their order. *)
  val castNumber : cast -> int

  (* `cast i` is the cast of number `i`.

     Raises: `Subscript` if there is none. *)
  val cast : int -> cast

  (* `floatBits w` is the bits that the float with the bits `w` has in a term:
     its own, and for every NaN `0wx7FF8000000000000`. To Rocq all NaNs are one
     value, and a store of terms tells floats apart by their bits, so what an
     operation gives is to go through this as well.

     Example: `map floatBits [0wxFFF8000000000001, 0wx8000000000000000] = [0wx7FF8000000000000, 0wx8000000000000000]` *)
  val floatBits : Word64.word -> Word64.word

  (* ---- For people ---- *)

  (* `pathToString (t, p)` is the path with its parts between dots. A parameter
     of a functor stands as its name alone. *)
  val pathToString : tables * modulePath -> string

  (* `nameToString (t, n)` is the path and the label. *)
  val nameToString : tables * kernelName -> string

  (* `levelToString (t, l)` is `Set`, the library and the number of a level, or
     `Var` and the number of a variable. *)
  val levelToString : tables * level -> string
end
