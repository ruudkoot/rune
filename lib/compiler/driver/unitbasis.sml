(* The export basis of a unit, as bytes (docs/units.md, *The export basis*;
   the incremental roadmap's D3, D4 and M6): what the units after it need
   of it to be compiled -- the environment it declared, its fixity
   directives, signatures, functors and overloading, and the compiler's
   tables of what it declared: each value's scheme, each exception's
   argument, each datatype's constructors, what each opaque type stands for,
   the primitives some values are, the functions that may be called by
   name -- in a form that does not depend on what was compiled before it.

   Every name -- a stamp (Stamp.counter: values, exceptions and the
   variables of the IRs), a type name (Types.tyconCounter), a type variable
   (Types.tvarCounter) -- is written as one of three:
   * a built-in one, made before any unit, as itself;
   * one of this unit's own, by a number of its own, given in the order the
     writing meets them, so that the same declarations always get the same
     numbers whatever came before (D3: Elsman's equality up to renaming);
   * one of an earlier unit's, by its place in the unit's imports, a table of
     each kind that says the earlier unit's identity and its number there.
   Loading a unit gives its numbers names of the session again, a range of
   each kind after everything before it, and registers the range, so that
   the units after it name what it declared by its identity.

   A unit's identity is its name and the hash of its basis without the
   counts of what its compile used and with no unit's identity in it: an
   earlier unit's name is hashed as what it is, its anchor and fingerprint
   (importsHash), and its unit and number, which may be others for the same
   thing, are in a table of the unit's imports that no hash covers. So a
   unit whose body changed and whose basis did not keeps its identity, and
   what was compiled against it stays valid (the cut-off), and so does a unit
   whose imports changed in nothing it names: what a compile may read of
   an earlier unit through this one is what this one names of it. Every
   unit of a compile in units is loaded this way right after it is compiled
   (Main, the REPL), and the units after it see only
   what the bytes say: a unit compiled now and one taken from the cache are
   the same to them, byte for byte.

   A basis is two layers, each its own bytes, read side by side: the static
   layer, what elaboration reads -- names, types, signatures, functors'
   signatures, fixity, constructors and how they lie -- and the ABI layer, what
   a client's code is built on: value and exception names, flags, facts by
   stamp, bodies to copy, realisations. The static layer is written first and
   nothing in it depends on the other, so a compile and an analysis that
   elaborate alike write the same bytes of it; only the first has anything to
   write in the second.

   Where a name was bound, its origin, is the editor's and nobody else's: a
   unit's origins are written to a sidecar, apart from its basis and from
   every hash, and read beside it in the same order, so that a comment that
   moves a span moves no identity (docs/units.md). A batch compile records
   none, and its sidecar is empty. The one position a basis keeps is that of
   a body kept for a later unit to copy, whose line table the copy's code
   holds (linePosition).

   A functor is written as its signature and the global of its function,
   to which it is compiled: nothing of its body, which loading needs not;
   a functor marked to be inlined, its function's Mid as well (funcode). *)
structure UnitBasis =
struct
  structure P = Pickle
  structure T = Types

  (* a pickle that names a unit the session has not loaded *)
  exception Missing of string
  (* the scheme of a global a unit taken from the cache names is another than
     its compile had (importedSchemes, schemesHold) *)
  exception SchemeChanged of string

  (* 16: origins in a sidecar of their own, outside the bytes an identity
     hashes; 17: of a copied body the hash alone of what only a hash reads;
     18: another unit's names by a table of the unit's imports, and the
     identity worked out with what they are, not with the units' identities;
     19: the static layer, written whole before the ABI layer; 20: an
     environment with origins may be a reference, as one with none; 21: a
     reference's stamps and flags as runs; 22: a reference's unit by its place
     among those the static layer refers to; the origins of a reference only
     where they are not its structure's; 23: a reference's stamps that an
     earlier reference of the unit has by the place of that one's; 24: a
     constructor's information with its datatype's stamp, a type name by its
     anchor, which its list of siblings is written once by (big-adts D6 C);
     25: a Case's keys signed (zigzag), as an int's value may be below 0
     (big-adts F3); 26: a functor's record of slots of the erased type, any
     (D12 of the mid-proposals roadmap); 27: Mid's JoinRec, a tag of its own
     in MidCodec, which writes the bodies of functors and of functions to be
     inlined that a basis keeps (mid-proposals M4, UnitMid's version 7);
     28: a functor summary's realization-only generated type names (`hidden`)
     written in the ABI layer rather than the static layer, keeping the
     static layer independent of ABI realizations; 29: what a call of a
     function does (Effects' summary), beside its being known by name
     (ir-and-optimization M4); 30: the functions kept for a later unit to
     copy with their offsets from where each begins, which goes before the
     basis's bytes (inlineValue), and their hashes after all of them
     (valueHashes), those functions being now
     its small polymorphic ones that take a function or test equality too
     (Expand.keepValues), whose Mid names an earlier unit's function where the
     unit has a copy of it (ir-and-optimization M9); 31: a function's summary
     without whether a call of it never returns (Effects.pack), which nothing
     reads since the cut after such a call went (M4); 32: a function's worker
     and how that takes its arguments (Workers.across), and the constant a
     global is (Simplify.constantsBefore), the functions kept being also those
     of a few nodes and those that take a function and are not polymorphic
     (M9 again); 33: a unit's identity and the hash of a kept body with every
     fact of each global they name (globalFacts), its constant and its worker
     too; 34: whether a global is set again (Ty.setAgain); 35: the type of a
     structure's record and of a functor's function (Ty.records), and each
     type of the IRs written once *)
  val version = 35
  val magic = "RBI"

  (* ---- the kinds of names ---- *)
  val kStamp = 0
  val kTycon = 1
  val kTvar = 2
  fun counter k = if k = kStamp then Stamp.counter else if k = kTycon then T.tyconCounter else T.tvarCounter
  fun counters () = Vector.tabulate (3, fn k => !(counter k))
  fun setCounters (v : int vector) = Vector.appi (fn (k, c) => counter k := c) v

  fun bug msg = raise Fail ("UnitBasis: " ^ msg)

  (* ---- the units of the session ---- *)

  (* A unit loaded: its identity, its name, the name its source has in
     spans, where its numbers start in the session, and how many of each
     kind. *)
  type loaded = {identity : string, name : string, file : string, base : int vector, count : int vector}

  val units : loaded list ref = ref []                        (* newest first *)
  val () = CompilerState.cellRoot ("UnitBasis.units", units)
  val byIdentity : loaded StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.byIdentity", byIdentity)
  (* every name below these is built in *)
  val builtin : int vector ref = ref (Vector.fromList [0, 0, 0])
  val () = CompilerState.cellRoot ("UnitBasis.builtin", builtin)
  (* per kind, the ranges of the units by base, for writing: (base, count,
     unit), in pieces whose lengths are powers of two, the newest and shortest
     first, so that a unit added costs the log of the units and not their
     number *)
  val ranges : (int * int * loaded) vector list array = Array.array (3, [])
  val () = CompilerState.arrayRoot ("UnitBasis.ranges", ranges)
  fun addRange (pieces, range) =
    let fun carry (piece, older :: rest) =
              if Vector.length older <= Vector.length piece then carry (Vector.concat [older, piece], rest)
              else piece :: older :: rest
          | carry (piece, []) = [piece]
    in carry (Vector.fromList [range], pieces) end
  (* the unit whose range of kind k holds v *)
  fun rangeOf (k, v) : (int * loaded) option =
    let
      fun search (rs, lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = (lo + hi) div 2
            val (b, c, u) = Vector.sub (rs, mid)
          in
            if v < b then search (rs, lo, mid)
            else if v >= b + c then search (rs, mid + 1, hi)
            else SOME (b, u)
          end
      fun piece [] = NONE
        | piece (rs :: older) =
            if v >= #1 (Vector.sub (rs, 0)) then search (rs, 0, Vector.length rs) else piece older
    in piece (Array.sub (ranges, k)) end
  (* the type variables of the units loaded, by their ids: one cell for each *)
  val tvars : T.tvar ref StampTable.table ref = ref (StampTable.table 1024)
  val () = CompilerState.refRoot ("UnitBasis.tvars", tvars, StampTable.copy)

  (* Who bound each name of the top level the session has, by its kind and
     name as Usage records them ("v x", "s A", "fix ++", ...): the identity of
     the unit, with the name the unit bound where an import renamed it
     (LibraryScope.renamedBinder); a name not here is the initial basis's *)
  val binders : string StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.binders", binders)

  (* The name of a stamp of kind k that is the same from session to
     session, and in a unit taken from the cache: built in, or the unit's
     identity and its place among the unit's own; NONE for one of the unit
     being compiled, whose identity is not known yet *)
  fun stableName (k : int, n : int) : string option =
    if n < Vector.sub (!builtin, k) then SOME ("b" ^ Int.toString n)
    else
      case rangeOf (k, n) of
        SOME (b, {identity, ...}) => SOME (identity ^ "#" ^ Int.toString (n - b))
      | NONE => NONE
  val () = Translate.printerKey := (fn s => stableName (kTycon, s))
  (* overloading resolved at a type is a usage of the type's registration,
     by the type's name ("o NAME"), which the unit that registered it binds *)
  val () = Overload.used := (fn (c : T.tycon) =>
                               if !Usage.recording
                               then Option.app (fn n => Usage.use ("o", n)) (stableName (kTycon, #stamp c))
                               else ())

  (* A session begins: what exists now is built in. *)
  (* each usage's fingerprint, by its binder and key, once worked out
     (fingerprintAt) *)
  (* M6b: the hash of each inlined functor's Mid, by its function's global
     (the usage "inl NAME"), which its basis keeps: what makes it is the body
     and what the copies take of the globals it names, and that a reader
     would only throw away (bodyHash); and the names a read function's own
     names get, below 0, each read its own *)
  val inlineHashes : string StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("UnitBasis.inlineHashes", inlineHashes, StampTable.copy)
  fun inlineHash (g : int) : string option = StampTable.find (!inlineHashes, g)
  val privateNext = ref ~2
  val () = CompilerState.cellRoot ("UnitBasis.privateNext", privateNext)
  val () = Pass.counter privateNext
  val fpMemo : string option StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.fpMemo", fpMemo)
  (* the static layer's fingerprints of the type names, as tyconFps below *)
  val staticTycons : string StampTable.table ref = ref (StampTable.table 64)
  val () = CompilerState.refRoot ("UnitBasis.staticTycons", staticTycons, StampTable.copy)
  (* RUNE_STATIC_LOAD: a load in a compile that makes no code enters nothing of
     the ABI layer in the compiler's tables: what a reader of the static
     layer alone gets, which must be what elaboration needs (docs/units.md) *)
  val staticLoad = ref false
  val () = CompilerState.cellRoot ("UnitBasis.staticLoad", staticLoad)
  (* An analysis's load (the compiler library's): the static layer alone is
     read, and of the ABI layer only what the static layer names in it, a
     value's name; nothing else of it is read or entered. So a unit loads the
     same from a compile's basis and from an analysis's where their static
     layers are the same, though their ABI layers are not (the build-system
     roadmap's D27, the shared layer) *)
  val staticOnly = ref false
  val () = CompilerState.cellRoot ("UnitBasis.staticOnly", staticOnly)
  (* Other identities of the units loaded, each to the identity its unit is
     loaded under: an analysis loads a unit under its static identity
     (NAME@STATIC), and a compile's basis or usages name it by its whole
     one, which is the same unit to an analysis (the editor's shared layer).
     An alias outlives its unit's load, truncate's too: a unit loaded again
     under the identity is that unit again *)
  val aliases : string StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.aliases", aliases)
  (* of a binder too, which keeps the name its unit bound (binders) *)
  fun canonical (identity : string) : string =
    if StringMap.isEmpty (!aliases) then identity
    else
      case LibraryScope.binderParts identity of
        {renamed = NONE, ...} => getOpt (StringMap.find (!aliases, identity), identity)
      | {unit, renamed = SOME name} => LibraryScope.renamedBinder (getOpt (StringMap.find (!aliases, unit), unit), name)
  (* RUNE_LAYER_DUMP=DIR: each export's hashes, by unit (dumpLayers) *)
  val layerDump : string option ref = ref NONE
  val () = CompilerState.cellRoot ("UnitBasis.layerDump", layerDump)
  (* RUNE_FP_ORACLE=FILE: the fingerprint oracle's checks of each unit bound
     (fpOracle) *)
  val oracleFile : string option ref = ref NONE
  val () = CompilerState.cellRoot ("UnitBasis.oracleFile", oracleFile)
  (* what an import that is a value is, by stamp, once worked out (importStamp) *)
  val stampFps : string StampTable.table ref = ref (StampTable.table 64)
  val () = CompilerState.refRoot ("UnitBasis.stampFps", stampFps, StampTable.copy)
  (* the fingerprints of the signatures' structures that a usage's stream
     names by reference (fpChild), by mode, unit, signature and path, once
     worked out (functors-units M11) *)
  val refMemo : string StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.refMemo", refMemo)
  (* each loaded unit's signatures, by its identity and their names *)
  val unitSigs : SigMatch.sigma StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.unitSigs", unitSigs)
  (* the text of a global's scheme (schemeText), by its stamp, once worked
     out in a session *)
  val schemeMemo : string option IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.schemeMemo", schemeMemo)
  (* of those: each signature's own type names by their places, and each
     structure's in the order of their first occurrence in it, by unit,
     signature (and path), once worked out *)
  val sigLocals : int IntMap.map StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.sigLocals", sigLocals)
  val targetOrders : int list StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.targetOrders", targetOrders)
  (* the templates a basis's references to those structures are read
     from, by the same keys (makeTemplate) *)
  datatype tnode = NVar | NCon of T.tycon * int list | NRec of (string * int) list | NArr of int * int
  type template = {nodes : tnode vector, orig : T.ty vector, owned : bool vector, slots : int vector}
  val templates : template StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.templates", templates)

  (* a session of units begins: in the driver, the REPL and the compiler
     library alike, whose units' Mid the lint checks against the schemes of
     the globals of the units before them, which ToMid keeps *)
  fun startSession () =
    (units := []; byIdentity := StringMap.empty; aliases := StringMap.empty; builtin := counters ();
     T.sealedInt64 := NONE; T.sealedWord64 := NONE; T.sealedIntInf := NONE;
     Array.modify (fn _ => []) ranges; tvars := StampTable.table 1024; binders := StringMap.empty;
     fpMemo := StringMap.empty; refMemo := StringMap.empty; unitSigs := StringMap.empty; schemeMemo := IntMap.empty;
     stampFps := StampTable.table 64; staticTycons := StampTable.table 64; layerDump := OS.Process.getEnv "RUNE_LAYER_DUMP";
     oracleFile := OS.Process.getEnv "RUNE_FP_ORACLE";
     staticLoad := isSome (OS.Process.getEnv "RUNE_STATIC_LOAD");
     sigLocals := StringMap.empty; targetOrders := StringMap.empty; templates := StringMap.empty;
     MidLint.importedScheme := (fn g => SOME (ToMid.globalScheme g) handle Error.Bug _ => NONE);
     MidLint.importedWorker := Workers.schemeOf)

  fun binderOf (key : string) : string = case StringMap.find (!binders, key) of SOME i => i | NONE => ""

  (* another identity of a unit loaded under identity *)
  fun alias (other : string, identity : string) : unit =
    if other = identity then () else aliases := StringMap.insert (!aliases, other, identity)
  (* the unit an identity names in the session, by an alias too *)
  fun loadedAs (identity : string) : loaded option = StringMap.find (!byIdentity, canonical identity)
  (* a usage's key with the identity in it by the one its unit is loaded
     under: an overloading's, "o IDENTITY#N" (stableName) *)
  fun canonicalKey (key : string) : string =
    if not (String.isPrefix "o " key) then key
    else
      case List.rev (String.fields (fn c => c = #"#") (String.extract (key, 2, NONE))) of
        n :: (rest as _ :: _) => "o " ^ canonical (String.concatWith "#" (List.rev rest)) ^ "#" ^ n
      | _ => key

  fun register (u : loaded) =
    (units := u :: !units;
     byIdentity := StringMap.insert (!byIdentity, #identity u, u);
     List.app (fn k => if Vector.sub (#count u, k) = 0 then ()
                       else Array.update (ranges, k, addRange (Array.sub (ranges, k),
                                                               (Vector.sub (#base u, k), Vector.sub (#count u, k), u))))
              [kStamp, kTycon, kTvar])

  (* ---- fingerprints (the incremental roadmap's M6, the third part) ---- *)

  (* The fixity the unit at hand begins with, beside its environment
     (Env.session): what a usage of an identifier's fixity is checked
     against *)
  val sessionFixity : Fixity.env ref = ref Fixity.initial
  val () = CompilerState.cellRoot ("UnitBasis.sessionFixity", sessionFixity)

  (* and the signatures and functors it begins with: a usage of one is its
     fingerprint there, as a usage of a value is its fingerprint in
     Env.session, though the unit declares another of the name before its
     usages are worked out (functors-units, F1) *)
  val sessionSigs : SigMatch.sigma StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.sessionSigs", sessionSigs)
  val sessionFuns : Elaborate.funinfo StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.sessionFuns", sessionFuns)

  (* The place of the unit about to be looked for in the cache or compiled:
     its environment and fixity, which usages are checked against *)
  fun position (env : Env.env, fixity : Fixity.env) : unit =
    (Env.session := SOME env; sessionFixity := fixity; sessionSigs := !Elaborate.sigs; sessionFuns := !Elaborate.funs)

  (* The path that reaches each name of a loaded unit in what it declared,
     by kind and stamp: the first, in the order of the names *)
  val paths : string StampTable.table vector = Vector.tabulate (3, fn _ => StampTable.table 64)
  val () = CompilerState.tableVectorRoot ("UnitBasis.paths", paths)
  (* and the other way: by a loaded unit's identity, the name of each kind that
     a path reaches in it, by kind and path *)
  val byPath : int StringMap.map StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.byPath", byPath)
  fun pathKey (k : int, p : string) = Int.toString k ^ "\000" ^ p
  fun walkPaths (delta : Env.env, sigs : (string * SigMatch.sigma) list, put : int * int * string -> unit) : unit =
    let
      fun walk (prefix, Env.Env {vals, tys, strs,...}) =
        (StringMap.appi (fn (n, v) =>
                           case v of
                             Env.Val {stamp, ...} => put (kStamp, stamp, prefix ^ n)
                           | Env.Exn {info, ...} => put (kStamp, #stamp info, prefix ^ n)
                           | Env.ExnAsVal {info, ...} => put (kStamp, #stamp info, prefix ^ n)
                           | _ => ()) vals;
         StringMap.appi (fn (n, Env.TyStr {fcn, ...}) =>
                           case fcn of T.TName c => put (kTycon, #stamp c, prefix ^ n) | _ => ()) tys;
         StringMap.appi (fn (n, e) => walk (prefix ^ n ^ ".", e)) strs)
    in
      walk ("", delta);
      (* a signature's specifications, which a unit that matched or applied
         it names, by sig:NAME and the path in it *)
      List.app (fn (n, sg : SigMatch.sigma) => walk ("sig:" ^ n ^ ".", #env sg)) sigs
    end
  (* The names that no path reaches (what a signature hides, a functor's
     copy's own) and that a copy of f names, which a later unit makes, in the
     order it meets them: f's globals and types, and those of the functions
     among them that it copies in turn (bodies, the unit's), of the types of
     the others and of the constructors of the datatypes *)
  fun hiddenIn (hides : int * int -> bool, bodies : Mid.fundef StampTable.table, f : Mid.fundef) : (int * int) list =
    let
      val seen = Vector.tabulate (3, fn _ => StampTable.table 16)
      val found : (int * int) list ref = ref []
      (* what is still to be walked, the last first *)
      val pending : (unit -> unit) list ref = ref []
      val scratch = P.writer ()
      fun meet (k, more) v =
        let val t = Vector.sub (seen, k)
        in
          if not (hides (k, v)) orelse isSome (StampTable.find (t, v)) then ()
          else (StampTable.insert (t, v, ()); found := (k, v) :: !found; more v)
        end
      fun later f = pending := f :: !pending
      fun hooks () : MidCodec.namer =
        {stamp = meet (kStamp, fn g => case StampTable.find (bodies, g) of
                                         SOME h => later (fn () => MidCodec.write (scratch, hooks ()) h)
                                       | NONE => Option.app (fn (_, t) => later (fn () => MidCodec.writeType (scratch, hooks ()) t))
                                                            (StampTable.find (!ToMid.importedSchemes, g))),
         tycon = meet (kTycon, fn c => Option.app (fn ({cons, ...} : Ty.datatypeInfo) =>
                                                     Vector.app (fn (_, a) => Option.app (fn a => later (fn () =>
                                                                   MidCodec.writeType (scratch, hooks ()) (Ty.argOf a))) a) cons)
                                                  (IntMap.find (!Ty.datatypes, c))),
         tvar = fn _ => (), file = fn _ => (), offset = fn _ => (), position = fn _ => ()}
      fun drain () = case List.rev (!pending) of [] => () | fs => (pending := []; List.app (fn f => f ()) fs; drain ())
    in MidCodec.write (scratch, hooks ()) f; drain (); List.rev (!found) end

  (* bodies: the functions of the unit that a later one copies, as read *)
  fun notePaths (u : loaded, delta : Env.env, sigs : (string * SigMatch.sigma) list, bodies : Mid.fundef StampTable.table) : unit =
    let
      fun own (k, s) = s >= Vector.sub (#base u, k) andalso s < Vector.sub (#base u, k) + Vector.sub (#count u, k)
      val reached = ref StringMap.empty
      fun hasPath (k, s) = isSome (StampTable.find (Vector.sub (paths, k), s))
      (* the functions a later unit copies, with the path that first reached
         each, the last first *)
      val copied : (Mid.fundef * string) list ref = ref []
      fun put (k, s, p) =
        if not (own (k, s)) then ()
        else
          (reached := StringMap.insert (!reached, pathKey (k, p), s);
           if hasPath (k, s) then ()
           else (StampTable.insert (Vector.sub (paths, k), s, p);
                 if k <> kStamp then ()
                 else
                   (Option.app (fn f => copied := (f, p) :: !copied) (StampTable.find (bodies, s));
                    (* its worker, which a call of it in a later unit calls
                       (Workers.across), and which nothing else names there *)
                    Option.app (fn (w, _) => put (kStamp, w, p ^ " worker")) (StampTable.find (!Workers.across, s)))))
      (* What no path reaches and a copy of one of those names, which the code
         of a unit that has the copy names too, or its basis: by its place in
         every one of them that names it (no path holds a space). So where the
         unit has changed and such a unit is loaded against it, a name found by
         its path is what the same function names at the same place, the
         function being the same by its hash; and where another of them changed
         in what it names there, it is not found, and the unit compiled. *)
      fun hidden () =
        let
          val places : string list StampTable.table vector = Vector.tabulate (3, fn _ => StampTable.table 16)
          val order : (int * int) list ref = ref []
          fun hides (k, v) = own (k, v) andalso not (hasPath (k, v))
          fun place p ((k, v), i) =
            let val t = Vector.sub (places, k) val at = p ^ " " ^ Int.toString i
            in
              (case StampTable.find (t, v) of
                 SOME ps => StampTable.insert (t, v, at :: ps)
               | NONE => (order := (k, v) :: !order; StampTable.insert (t, v, [at])));
              i + 1
            end
        in
          List.app (fn (f, p) => ignore (List.foldl (place p) 0 (hiddenIn (hides, bodies, f)))) (List.rev (!copied));
          List.app (fn (k, v) => put (k, v, String.concatWith ";" (List.rev (valOf (StampTable.find (Vector.sub (places, k), v))))))
                   (List.rev (!order))
        end
    in
      walkPaths (delta, sigs, put);
      if null (!copied) then () else hidden ();
      byPath := StringMap.insert (!byPath, #identity u, !reached);
      (* and the signatures themselves, where a fingerprint finds the
         structure a specification's stamp is in (fpChild) *)
      List.app (fn (n, sg) => unitSigs := StringMap.insert (!unitSigs, #identity u ^ "\000" ^ n, sg)) sigs
    end
  (* the same paths, of the type names of a unit not loaded: by each the path
     notePaths would give it, which an entry names a type by while its
     identity moves (the compiler library's analysis) *)
  fun typePaths (delta : Env.env, sigs : (string * SigMatch.sigma) list) : string StampTable.table =
    let
      val found = StampTable.table 64
      fun put (k, s, p) =
        if k <> kTycon orelse isSome (StampTable.find (found, s)) then () else StampTable.insert (found, s, p)
    in walkPaths (delta, sigs, put); found end

  (* What the cache keeps of a unit by its identity, for a unit compiled
     against it to be loaded against another of the same name (remapping):
     the path to each of its own names of each kind, by its number there *)
  fun pathsOf (u : loaded) : (int * int * string) list =
    List.concat
      (List.map (fn k =>
                   List.mapPartial (fn i => Option.map (fn p => (k, i, p))
                                                       (StampTable.find (Vector.sub (paths, k), Vector.sub (#base u, k) + i)))
                                   (List.tabulate (Vector.sub (#count u, k), fn i => i)))
                [kStamp, kTycon])

  (* A fingerprint of the static layer alone (docs/units.md, Layers): what
     elaboration reads of a name, without what a client's code is built on:
     no value's anchor or facts, no realisation of an opaque type. A compile's
     key is the whole of it, a compile being a reader of both layers; a
     compile that makes no code reads this one, and analysis and batch
     give the same. *)
  val staticLayer = ref false
  val () = CompilerState.cellRoot ("UnitBasis.staticLayer", staticLayer)

  (* A name, the same from session to session: built in, or its unit's name
     and the path to it there -- its place among the unit's own where no
     path reaches it, which may move as the unit changes. The static layer's
     is that place where only the copied bodies reach it too (notePaths),
     which an analysis has not: a compile and an analysis say the same. *)
  fun anchor (k : int, s : int) : string =
    if s < Vector.sub (!builtin, k) then "b" ^ Int.toString s
    else
      case rangeOf (k, s) of
        SOME (b, u) =>
          let val place = "#" ^ Int.toString (s - b)
          in
            #name u ^ ":" ^ (case StampTable.find (Vector.sub (paths, k), s) of
                               SOME p => if !staticLayer andalso CharVector.exists (fn c => c = #" ") p then place else p
                             | NONE => place)
          end
      | NONE => "?" ^ Int.toString s
  (* a type name's anchor, where it is built in or a loaded unit's *)
  fun typeAnchor (s : int) : string option =
    if s < Vector.sub (!builtin, kTycon) orelse isSome (rangeOf (kTycon, s)) then SOME (anchor (kTycon, s)) else NONE

  (* what a type name is, by stamp, once worked out: its anchor and what
     defines it, so that a change of the definition shows in every
     fingerprint that names it *)
  val tyconFps : string StampTable.table = StampTable.table 64
  val () = CompilerState.tableRoot ("UnitBasis.tyconFps", tyconFps)
  (* whether a value's fingerprint names the value (not for a signature's
     ABI: sigFingerprint) *)
  val anchorValues = ref true
  val () = CompilerState.cellRoot ("UnitBasis.anchorValues", anchorValues)

  (* What --pass-stats=hash counts, beside the bytes each place hashes
     (Pickle.counted): the part of a unit's compile that hashes them, which
     labels them, and the hits and misses of fpMemo by that part *)
  val phase = ref "other"
  val () = CompilerState.cellRoot ("UnitBasis.phase", phase)
  val memoCounts : (string * int * int) list ref = ref []     (* phase, hits, misses *)
  val () = CompilerState.cellRoot ("UnitBasis.memoCounts", memoCounts)
  fun countMemo (hit : bool) : unit =
    if !P.counting then
      let
        val l = !phase
        val (h, m) = if hit then (1, 0) else (0, 1)
        fun add [] = [(l, h, m)]
          | add ((k, a, b) :: rest) = if k = l then (k, a + h, b + m) :: rest else (k, a, b) :: add rest
      in memoCounts := add (!memoCounts) end
    else ()
  (* f, its hashes labelled by the phase and site *)
  fun labelled (site : string) (f : unit -> 'a) : 'a =
    if !P.counting then
      let val old = !P.label
      in P.label := !phase ^ ":" ^ site; (f () before P.label := old) handle e => (P.label := old; raise e) end
    else f ()
  fun hashAt (site : string, text : string) : string = labelled site (fn () => P.hash text)
  (* the part of a compile f is, for the counts *)
  fun during (ph : string) (f : unit -> 'a) : 'a =
    let val old = !phase
    in phase := ph; (f () before phase := old) handle e => (phase := old; raise e) end

  (* --pass-stats=hash: what was hashed, by phase and site, and the memo's
     hits and misses, so far in the process *)
  fun hashStats () : unit =
    if !P.counting then
      (List.app (fn (l, b, c) => TextIO.output (TextIO.stdErr, "hash " ^ l ^ ": " ^ Int.toString b ^ " bytes, "
                                                            ^ Int.toString c ^ " hashes\n")) (!P.counted);
       List.app (fn (l, h, m) => TextIO.output (TextIO.stdErr, "memo " ^ l ^ ": " ^ Int.toString h ^ " hits, "
                                                            ^ Int.toString m ^ " misses\n")) (!memoCounts))
    else ()

  (* ---- what a fingerprint is of (functors-units, S1 and S2) ----

     A fingerprint is the hash of tokens, not of text: a tag for each kind of
     node, a length before each list and string, and numbers as Pickle
     writes them, so that no two things give one sequence of tokens. The
     data is written as it is: a type variable with its equality (issue 16),
     a type abbreviation's parameters, a signature's own type names by their
     place among its bound and generated names with their arity and
     equality, constructors' tags, opaque types' realisations, the "known"
     and "prim" facts of values, values' anchors (but in a signature's ABI
     and a functor's signature), and an environment in the order of its
     names. A structure's, a signature's and a functor's fingerprint is the
     hash of their entries' names and fingerprints (S1): no text is longer
     than an entry's, and an entry of a structure a usage names is worked
     out once, by its binder and its key, as the usage of it would be
     (fpMemo). A type name's fingerprint is its anchor and the hash of the
     strongly connected group of type names its definition is in, each named
     inside the group by its anchor: one value for a recursive group,
     whichever of it is asked for first (as GHC hashes them since its
     #18733; E5 of functors-units found the spurious misses the order made). *)

  (* the type names worked out in this fingerprint that are not kept: the
     unit's own, whose stamps are given again after it is loaded *)
  val scratch : string StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("UnitBasis.scratch", scratch, StampTable.copy)
  (* the group of type names whose definitions are being written, by stamp *)
  val members : unit IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.members", members)

  (* f under the static layer, or as it is *)
  fun inStatic (f : unit -> 'a) : 'a =
    let
      val () = (staticLayer := true; scratch := StampTable.table 16)
      val x = f () handle e => (staticLayer := false; raise e)
    in staticLayer := false; x end

  fun knownTycon (s : int) : string option =
    if !staticLayer then
      (case StampTable.find (!staticTycons, s) of
         SOME f => SOME f
       | NONE => StampTable.find (!scratch, s))
    else
      case StampTable.find (tyconFps, s) of
        SOME f => SOME f
      | NONE => StampTable.find (!scratch, s)

  fun hashed (site : string) (f : P.writer -> unit) : string = let val w = P.writer () in f w; hashAt (site, P.contents w) end

  (* the type names a type names, but a signature's own (local) *)
  fun tyconsOf (local' : int IntMap.map, t : T.ty, acc : T.tycon list) : T.tycon list =
    case T.prune t of
      T.TVar _ => acc
    | T.TCon (c, args) =>
        List.foldl (fn (a, acc) => tyconsOf (local', a, acc)) (if IntMap.member (local', #stamp c) then acc else c :: acc) args
    | T.TRecord fs => List.foldl (fn ((_, a), acc) => tyconsOf (local', a, acc)) acc fs
    | T.TArrow (a, b) => tyconsOf (local', b, tyconsOf (local', a, acc))

  fun schemeOf (v : Env.valstatus) : T.ty =
    case v of
      Env.Val {scheme, ...} => scheme
    | Env.Con {scheme, ...} => scheme
    | Env.Exn {ty, ...} => ty
    | Env.Prim {scheme, ...} => scheme
    | Env.ConAsVal {scheme, ...} => scheme
    | Env.ExnAsVal {ty, ...} => ty

  (* the type names a type name's definition names: its constructors' types
     and its realisation *)
  fun definitionNames (local' : int IntMap.map, s : int) : T.tycon list =
    let
      val fromCons = case IntMap.find (!Elaborate.dataCons, s) of
                       SOME cs => List.foldl (fn ((_, v), acc) => tyconsOf (local', schemeOf v, acc)) [] cs
                     | NONE => []
    in
      if !staticLayer then fromCons else
      case StampTable.find (Ty.realizations, s) of
        SOME (T.TName c) => if IntMap.member (local', #stamp c) then fromCons else c :: fromCons
      | SOME (T.TAbbrev (_, body)) => tyconsOf (local', body, fromCons)
      | NONE => fromCons
    end

  (* How the constructors of a datatype of these constructors lie, by tag: the
     fields of one laid out flat (Ty.elabLayout, from the elaborator's own
     types), which a parameter's open constructor must fit
     (Elaborate.descriptors). The one fact of a layout elaboration reads, so
     the static layer's, in the realised types' terms *)
  fun layoutOf (s : int, cs : (string * Env.valstatus) list) : (int * int option) list =
    case Ty.pinnedLayout s of
      SOME l => l
    | NONE =>
        let
          fun shape (tag, scheme) =
            (tag, case T.prune scheme of T.TArrow (a, _) => Ty.shapeOf a | _ => NONE)
          val all = List.mapPartial (fn (_, Env.Con {scheme, info}) => SOME (shape (#tag info, scheme))
                                      | (_, Env.ConAsVal {scheme, info}) => SOME (shape (#tag info, scheme))
                                      | _ => NONE) cs
        (* by tag: a merge sort, stable as the insertion it replaces was
           (big-adts M7) *)
        in T.sortBy (fn ((t, _), (u, _)) => t < u) all end

  (* What a fingerprint says of a value (fpVal, generated from the description
     of the codecs, tools/codecs/compiler.sml) that its fields do not: which
     value it is -- but for a signature's ABI and a functor's signature, whose
     values are specifications, and in the static layer -- and what the
     compiler's tables say of its stamp, read here by hand (the build-system
     roadmap's D21: a description says a fact is in the fingerprint, not which
     table holds it) *)
  fun fpAnchored (w : P.writer, stamp : int) : unit =
    P.string (w, if !anchorValues andalso not (!staticLayer) then anchor (kStamp, stamp) else "")
  (* what a call of the function of the stamp does (Effects' summary of
     it), where a unit before gave one *)
  fun effectsOf (s : int) : int option = Option.map Effects.pack (StampTable.find (!Effects.imported, s))
  fun tableFacts (w : P.writer, stamp : int) : unit =
    ((case IntMap.find (!Translate.primAliases, stamp) of
        SOME p => (P.byte (w, 1); P.string (w, p))
      | NONE => P.byte (w, 0));
     P.bool (w, IntMap.member (!Lower.knownBefore, stamp));
     P.bool (w, isSome (StampTable.find (Ty.setAgain, stamp)));
     (* the global it is (Expand.globalAliases), which a use of it
        is, and what that one is to a call *)
     if !anchorValues then
       ((case StampTable.find (!Expand.globalAliases, stamp) of
           SOME h =>
             (P.byte (w, 1); P.string (w, anchor (kStamp, h));
              P.option P.string (w, IntMap.find (!Translate.primAliases, h));
              P.option P.string (w, StampTable.find (!Expand.primGlobals, h));
              P.bool (w, IntMap.member (!Lower.knownBefore, h)))
         | NONE => P.byte (w, 0));
        P.option P.string (w, StampTable.find (!Expand.primGlobals, stamp)))
     else ())
  (* how its worker takes its arguments, and the constant it is *)
  fun workerFact (w : P.writer, stamp : int) : unit =
    let
      fun part Workers.Whole = P.byte (w, 0)
        | part (Workers.Apart ps) = (P.byte (w, 1); parts ps)
      and parts ps = (P.nat (w, List.length ps); List.app part ps)
    in
      case StampTable.find (!Workers.across, stamp) of
        NONE => P.byte (w, 0)
      | SOME (_, Workers.Fields ps) => (P.byte (w, 1); parts ps)
      | SOME (_, Workers.Levels n) => (P.byte (w, 2); P.nat (w, n))
    end
  (* the constant a global is: of a unit before, as its basis gave it, and of
     the unit's own as Simplify found it *)
  fun constantOf (v : int) : Mid.atom option = StampTable.find (!Simplify.constantsBefore, v)
  fun constantFact (w : P.writer, stamp : int) : unit =
    case constantOf stamp of
      SOME (Mid.Const (c, _)) => (P.byte (w, 1); P.string (w, Literal.toString c))
    | SOME (Mid.Con0 (tag, _)) => (P.byte (w, 2); P.nat (w, tag))
    | _ => P.byte (w, 0)
  (* and what a call of it does, and of the global it is (ir-and-optimization
     M4), and the hash of the body a unit that names it copies, which is then
     held however the unit names it: by its name, after an `open`, or as
     another structure's (ir-and-optimization M9; until then by a usage of its
     own, "inlv", which only the first made) *)
  fun valFacts (w : P.writer, stamp : int) : unit =
    (tableFacts (w, stamp);
     P.option P.nat (w, effectsOf stamp);
     if !anchorValues then
       (P.option P.nat (w, Option.mapPartial effectsOf (StampTable.find (!Expand.globalAliases, stamp)));
        List.app (fn s => (workerFact (w, s); constantFact (w, s)))
                 [stamp, getOpt (StampTable.find (!Expand.globalAliases, stamp), stamp)];
        P.option P.string (w, Option.mapPartial inlineHash (Expand.inlinedValue stamp)))
     else ())

  (* The same of a global that a hash of its own names, not a value's
     fingerprint: an import of a unit, for the unit's identity (importStamp),
     and a global that a kept body names, for the body's hash (bodyHash,
     valueHashes). A client takes each of these facts through the unit, or the
     body, that names the global, with no usage of the global, so every one of
     them is here: text names the global and the one it is, by an anchor or
     otherwise *)
  fun globalFacts (w : P.writer, text : int -> string, g : int) : unit =
    let
      fun one g =
        (P.string (w, text g);
         P.option P.string (w, IntMap.find (!Translate.primAliases, g));
         P.option P.string (w, StampTable.find (!Expand.primGlobals, g));
         P.bool (w, IntMap.member (!Lower.knownBefore, g));
         P.bool (w, isSome (StampTable.find (Ty.setAgain, g)));
         P.option P.nat (w, effectsOf g);
         workerFact (w, g); constantFact (w, g))
    in
      one g;
      P.option (fn (_, h) => one h) (w, StampTable.find (!Expand.globalAliases, g));
      (* what a copy of it is: itself a function kept to be copied, or one
         through the globals that are others *)
      P.option P.string (w, inlineHash g);
      P.option P.string (w, Option.mapPartial inlineHash (Expand.inlinedValue g))
    end

  (* of a type: its generic variables numbered by first occurrence (tvs) *)
  fun fpTy (w : P.writer, tvs : int list ref, local' : int IntMap.map, t : T.ty) : unit =
    case T.prune t of
      T.TVar (ref (T.Unbound {id, eq, ...})) =>
        let
          fun index (_, []) = NONE
            | index (i, x :: rest) = if x = id then SOME i else index (i + 1, rest)
        in
          (* an equality variable is another type: ''a -> int is not
             'a -> int (docs/plans/build-cache-issues.md, issue 16) *)
          P.byte (w, if eq then 2 else 1);
          case index (0, !tvs) of
            SOME i => P.nat (w, i)
          | NONE => (tvs := !tvs @ [id]; P.nat (w, List.length (!tvs) - 1))
        end
    | T.TVar _ => P.byte (w, 3)
    | T.TCon (c, args) =>
        (P.byte (w, 4); fpTyconRef (w, local', c); P.nat (w, List.length args); List.app (fn a => fpTy (w, tvs, local', a)) args)
    | T.TRecord fs =>
        (P.byte (w, 5); P.nat (w, List.length fs); List.app (fn (l, a) => (P.string (w, l); fpTy (w, tvs, local', a))) fs)
    | T.TArrow (a, b) => (P.byte (w, 6); fpTy (w, tvs, local', a); fpTy (w, tvs, local', b))

  (* a type name: a signature's own by its place, one of the group being
     written by its anchor, any other by its fingerprint *)
  and fpTyconRef (w : P.writer, local' : int IntMap.map, c : T.tycon) : unit =
    case IntMap.find (local', #stamp c) of
      SOME i => (P.byte (w, 10); P.nat (w, i))
    | NONE =>
        if IntMap.member (!members, #stamp c) then (P.byte (w, 12); P.string (w, anchor (kTycon, #stamp c)))
        else (P.byte (w, 11); P.string (w, fpTycon (local', c)))

  and fpTycon (local', c : T.tycon) : string =
    case knownTycon (#stamp c) of
      SOME f => f
    | NONE => (groups (local', c);
               case knownTycon (#stamp c) of SOME f => f | NONE => bug "a type name its group did not fingerprint")

  (* Tarjan's strongly connected components of the type names reachable
     from c that are not fingerprinted yet, each fingerprinted as it is
     completed: the groups it names are done before it *)
  and groups (local', root : T.tycon) : unit =
    let
      val index : int StampTable.table = StampTable.table 16
      val low : int StampTable.table = StampTable.table 16
      val stack : T.tycon list ref = ref []
      val counter = ref 0
      fun lowOf s = valOf (StampTable.find (low, s))
      fun visit (c : T.tycon) : unit =
        let
          val s = #stamp c
          val i = !counter
          val () = (counter := i + 1; StampTable.insert (index, s, i); StampTable.insert (low, s, i); stack := c :: !stack)
          fun edge (d : T.tycon) =
            let val t = #stamp d
            in
              if isSome (knownTycon t) then ()
              else
                case StampTable.find (index, t) of
                  (* visited, not done: on the stack *)
                  SOME ti => StampTable.insert (low, s, Int.min (lowOf s, ti))
                | NONE => (visit d; StampTable.insert (low, s, Int.min (lowOf s, lowOf t)))
            end
          val () = List.app edge (definitionNames (local', s))
          fun pop acc =
            case !stack of
              d :: rest => (stack := rest; if #stamp d = s then d :: acc else pop (d :: acc))
            | [] => bug "Tarjan's stack ran out"
        in
          if lowOf s = i then group (local', pop []) else ()
        end
    in visit root end

  (* a group of type names: each by its anchor, in their order, and its
     definition; each one's fingerprint its anchor and the group's hash *)
  and group (local', cs : T.tycon list) : unit =
    let
      fun insert (x as (a, _), []) = [x]
        | insert (x as (a, _), (y as (b, _)) :: rest) = if a < b then x :: y :: rest else y :: insert (x, rest)
      val named = List.foldl insert [] (List.map (fn c => (anchor (kTycon, #stamp c), c)) cs)
      val outer = !members
      val () = members := List.foldl (fn (c, m) => IntMap.insert (m, #stamp c, ())) outer cs
      val g = hashed "tycon"
                (fn w => (P.nat (w, List.length named);
                          List.app (fn (a, c) => (P.string (w, a); definition (w, local', c))) named))
              handle e => (members := outer; raise e)
      val () = members := outer
      fun keep s = isSome (rangeOf (kTycon, s)) orelse s < Vector.sub (!builtin, kTycon)
    in
      List.app (fn (a, c) => StampTable.insert (if not (keep (#stamp c)) then !scratch
                                              else if !staticLayer then !staticTycons else tyconFps,
                                              #stamp c, a ^ "#" ^ g)) named
    end

  and definition (w : P.writer, local', c : T.tycon) : unit =
    let val s = #stamp c
    in
      P.nat (w, #arity c); P.bool (w, #eq c);
      definitionBody (w, local', s)
    end

  (* the constructors, how they lie, and the realisation *)
  and definitionBody (w : P.writer, local', s : int) : unit =
    ((case IntMap.find (!Elaborate.dataCons, s) of
        SOME cs => (P.nat (w, List.length cs); List.app (fn (n, v) => (P.string (w, n); fpVal (w, local', v))) cs;
                    fpLayout (w, layoutOf (s, cs)))
      | NONE => P.nat (w, 0));
     if !staticLayer then P.byte (w, 0)
     else
       case StampTable.find (Ty.realizations, s) of
         SOME f => (P.byte (w, 1); fpFcn (w, local', f))
       | NONE => P.byte (w, 0))

  and fpLayout (w : P.writer, l : (int * int option) list) : unit =
    (P.nat (w, List.length l); List.app (fn (t, n) => (P.nat (w, t); P.option P.nat (w, n))) l)

  (* a type function, a value's status, a type's (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): fingerprints of values and types ---- *)
  and fpFcn (w : P.writer, local' : int IntMap.map, v : T.tyfcn) : unit =
    case v of
      T.TName c' => (P.byte (w, 13); fpTyconRef (w, local', c'))
    | T.TAbbrev (ids', t') => (P.byte (w, 14); P.nat (w, List.length ids'); fpTy (w, ref ids', local', t'))

  and fpVal (w : P.writer, local' : int IntMap.map, v : Env.valstatus) : unit =
    case v of
      Env.Val {scheme = scheme', stamp = stamp', global = _} =>
        (P.byte (w, 20);
         if !staticLayer then () else fpAnchored (w, stamp');
         fpTy (w, ref [], local', scheme');
         if !staticLayer then () else valFacts (w, stamp'))
    | Env.Con {scheme = scheme', info = info'} =>
        (P.byte (w, 21);
         fpConinfo (w, local', info');
         fpTy (w, ref [], local', scheme'))
    | Env.Exn {ty = ty', info = info'} =>
        (P.byte (w, 22);
         fpExninfo (w, local', info');
         fpTy (w, ref [], local', ty'))
    | Env.Prim {scheme = scheme', name = name'} =>
        (P.byte (w, 23);
         P.string (w, name');
         fpTy (w, ref [], local', scheme'))
    | Env.ConAsVal {scheme = scheme', info = info'} =>
        (P.byte (w, 24);
         fpConinfo (w, local', info');
         fpTy (w, ref [], local', scheme'))
    | Env.ExnAsVal {ty = ty', info = info'} =>
        (P.byte (w, 25);
         fpExninfo (w, local', info');
         fpTy (w, ref [], local', ty'))

  and fpConinfo (w : P.writer, local' : int IntMap.map, v : Ast.coninfo) : unit =
    case v of
      {name = name', tag = tag', hasArg = _, ncons = _, isRef = _, stamp = _, siblings = _} =>
        (P.string (w, name');
         P.int (w, tag'))

  and fpExninfo (w : P.writer, local' : int IntMap.map, v : Ast.exninfo) : unit =
    case v of
      {name = _, hasArg = _, stamp = stamp', isGlobal = _, builtin = _} => fpAnchored (w, stamp')

  and fpTyStr (w : P.writer, local' : int IntMap.map, v : Env.tystatus) : unit =
    case v of
      Env.TyStr {fcn = fcn', cons = cons'} =>
        (fpFcn (w, local', fcn');
         (P.nat (w, List.length cons'); List.app (fn x_1 => (case x_1 of (x_2, x_3) => (P.string (w, x_2); fpVal (w, local', x_3)))) cons'))
  (* ---- end of fingerprints of values and types ---- *)

  (* a type name known by its stamp alone, as a type of the IRs names one: what
     defines it, with no arity or equality, which only its record has *)
  fun fpStampOnly (s : int) : string =
    hashed "tycon" (fn w =>
      (P.string (w, anchor (kTycon, s)); definitionBody (w, IntMap.empty, s)))

  (* a usage's fingerprint by its binder and key, from fpMemo, or worked out
     by f and kept *)
  fun memo (binder : string, key : string, f : unit -> string option) : string option =
    let val m = (if !staticLayer then "S\000" else "") ^ binder ^ "\000" ^ key
    in
      case StringMap.find (!fpMemo, m) of
        SOME r => (countMemo true; r)
      | NONE => let val () = countMemo false val r = f () in fpMemo := StringMap.insert (!fpMemo, m, r); r end
    end

  fun localsOf (cs : T.tycon list) : int IntMap.map =
    #2 (List.foldl (fn (c, (i, m)) => (i + 1, IntMap.insert (m, #stamp c, i))) (0, IntMap.empty) cs)

  (* ---- structures by reference (functors-units M11, part 1; E12) ----

     A usage's stream of a signature or a functor wrote every structure of
     its environment whole, nested signatures and all: the signatures of
     MLton's build hashed 512 MB, almost all of it the same structures again
     (E12). In such a stream (childRefs), a structure the environment holds
     -- a child -- that is a structure of a loaded signature, realised, is
     written as a reference to it: that structure's fingerprint, worked out
     once a session (refMemo), and the realisation, what each of its own
     type names is in the child. The structure is found by the path its
     first value's stamp has in the unit that declared the signature
     (sig:NAME.a.b.v, notePaths): a specification's stamp is kept by
     instantiation, realisation and the bases. A walk of both checks that
     the child is the structure realised, and derives the realisation
     (realisation). A functor's result, whose values are the summary's
     placeholders, is looked up by the names of its entries among the
     structures its parameter's children were found to be, and checked the
     same way. Where none is found or the walk fails, the child is written
     whole, its own children each tried in turn.

     A reference tells apart all that the child's tokens did: the
     structure's tokens, each of its own type names written as the
     realisation's image of it, are the child's -- the walk checks that each
     entry is there under the same name, a value with the same stamp (in a
     functor's stream, where no anchor is written, with none of a stamp's
     facts on either side), a type with the same names but the
     structure's own, each of those its image every time (a type name, or a
     type without variables for one without parameters), and each type
     variable in the same places with the same equality. Where it is not,
     nothing is assumed. *)
  val childRefs = ref false
  val () = CompilerState.cellRoot ("UnitBasis.childRefs", childRefs)
  (* in a functor's stream: whether the parameter or the result is being
     written, and the structures the parameter's children were found to be,
     with each of theirs, by the names of their entries *)
  val inParam = ref false
  val () = CompilerState.cellRoot ("UnitBasis.inParam", inParam)
  val inResult = ref false
  val () = CompilerState.cellRoot ("UnitBasis.inResult", inResult)
  val paramRefs : (string * int IntMap.map * Env.env) list StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.paramRefs", paramRefs)

  exception NoMatch

  (* the local names an environment names, by stamp, in the order of their
     first occurrence: its values', then its types', then its structures' *)
  fun localOrder (local' : int IntMap.map, en : Env.env) : int list =
    let
      val seen : unit IntMap.map ref = ref IntMap.empty
      val order : int list ref = ref []
      fun tc (c : T.tycon) =
        let val s = #stamp c
        in if IntMap.member (local', s) andalso not (IntMap.member (!seen, s))
           then (seen := IntMap.insert (!seen, s, ()); order := s :: !order) else () end
      fun ty t =
        case T.prune t of
          T.TVar _ => ()
        | T.TCon (c, args) => (tc c; List.app ty args)
        | T.TRecord fs => List.app (fn (_, a) => ty a) fs
        | T.TArrow (a, b) => (ty a; ty b)
      fun fcn f = case f of T.TName c => tc c | T.TAbbrev (_, b) => ty b
      fun walk (Env.Env {vals, tys, strs, ...}) =
        (StringMap.app (fn v => ty (schemeOf v)) vals;
         StringMap.app (fn (Env.TyStr {fcn = f, cons}) => (fcn f; List.app (fn (_, v) => ty (schemeOf v)) cons)) tys;
         StringMap.app walk strs)
    in walk en; List.rev (!order) end

  (* a value's stamp, where it has one of its own *)
  fun valueStamp (v : Env.valstatus) : int option =
    case v of
      Env.Val {stamp, ...} => SOME stamp
    | Env.Exn {info, ...} => if isSome (#builtin info) then NONE else SOME (#stamp info)
    | Env.ExnAsVal {info, ...} => if isSome (#builtin info) then NONE else SOME (#stamp info)
    | _ => NONE

  (* a loaded signature's own type names, by its unit and name ("ID\000NAME"),
     and a structure's of a loaded signature in their order, by its key
     ("ID\000NAME\000PATH"): each worked out once a session *)
  fun sigLocalsOf (key : string, sg : SigMatch.sigma) : int IntMap.map =
    case StringMap.find (!sigLocals, key) of
      SOME m => m
    | NONE => let val m = localsOf (#bound sg) in sigLocals := StringMap.insert (!sigLocals, key, m); m end
  fun orderOf (key : string, cl : int IntMap.map, c : Env.env) : int list =
    case StringMap.find (!targetOrders, key) of
      SOME l => l
    | NONE => let val l = localOrder (cl, c) in targetOrders := StringMap.insert (!targetOrders, key, l); l end

  (* the first value of en's tree with a stamp, and the path from en to the
     structure that holds it *)
  fun firstStamp (Env.Env {vals, strs, ...}) : (string list * int) option =
    let
      val stamped = valueStamp
    in
      case StringMap.foldli (fn (_, v, NONE) => stamped v | (_, _, found) => found) NONE vals of
        SOME s => SOME ([], s)
      | NONE => StringMap.foldli (fn (n, e, NONE) => Option.map (fn (q, s) => (n :: q, s)) (firstStamp e)
                                   | (_, _, found) => found) NONE strs
    end

  (* the path of the structure a structure at path strPath of a signature
     is, where a value at path q in it is at strPath there *)
  fun stripPath (q : string list, strPath : string list) : string list option =
    let val nq = List.length q val np = List.length strPath
    in if nq > np orelse List.drop (strPath, np - nq) <> q then NONE else SOME (List.take (strPath, np - nq)) end

  (* the structure of a loaded signature that a value with stamp s at path
     q of a structure may say the structure is: the unit, the signature's
     name and itself, the path, and the structure *)
  fun candidateAt (q : string list, s : int) : (loaded * string * SigMatch.sigma * string list * Env.env) option =
    case (StampTable.find (Vector.sub (paths, kStamp), s), rangeOf (kStamp, s)) of
      (SOME p, SOME (_, u)) =>
        if not (String.isPrefix "sig:" p) then NONE
        else
          (case String.fields (fn c => c = #".") (String.extract (p, 4, NONE)) of
             name :: (rest as _ :: _) =>
               (case (stripPath (q, List.take (rest, List.length rest - 1)), StringMap.find (!unitSigs, #identity u ^ "\000" ^ name)) of
                  (SOME cpath, SOME (sg : SigMatch.sigma)) =>
                    Option.map (fn c => (u, name, sg, cpath, c)) (Env.findStr' (#env sg, cpath))
                | _ => NONE)
           | _ => NONE)
    | _ => NONE

  (* the structure of a loaded signature en may be, by its first value's
     stamp: its key (unit, signature, path), the signature's own type
     names, and the structure *)
  fun candidate (en : Env.env) : (string * int IntMap.map * Env.env) option =
    case firstStamp en of
      NONE => NONE
    | SOME (q, s) =>
        Option.map (fn (u, name, sg, cpath, c) =>
                      (#identity u ^ "\000" ^ name ^ "\000" ^ String.concatWith "." cpath,
                       sigLocalsOf (#identity u ^ "\000" ^ name, sg), c))
                   (candidateAt (q, s))

  (* the realisation by which en is c, a structure whose own type names are
     cl, by their stamps; NoMatch where it is not (the checks above). bare:
     a value's stamp may differ where neither has a fact a stream writes *)
  fun realisation (cl : int IntMap.map, c : Env.env, en : Env.env, bare : bool) : T.tyfcn IntMap.map =
    let
      val phi : T.tyfcn IntMap.map ref = ref IntMap.empty
      val fromTyStr : unit IntMap.map ref = ref IntMap.empty
      fun isLocal (k : T.tycon) = IntMap.member (cl, #stamp k)
      fun factless (s : int) = not (IntMap.member (!Translate.primAliases, s)) andalso not (IntMap.member (!Lower.knownBefore, s))
                               andalso not (isSome (StampTable.find (!Effects.imported, s)))
      fun sameStamp (a : int, b : int) = a = b orelse !staticLayer orelse (bare andalso factless a andalso factless b)
      fun tvPair (tv : (int * int) list ref) (a : int, e1 : bool, b : int, e2 : bool) : unit =
        if e1 <> e2 then raise NoMatch
        else
          case List.find (fn (x, _) => x = a) (!tv) of
            SOME (_, y) => if y = b then () else raise NoMatch
          | NONE => if List.exists (fn (_, y) => y = b) (!tv) then raise NoMatch else tv := (a, b) :: !tv
      fun noTvars (t : T.ty) : unit =
        case T.prune t of
          T.TVar _ => raise NoMatch
        | T.TCon (_, args) => List.app noTvars args
        | T.TRecord fs => List.app (fn (_, a) => noTvars a) fs
        | T.TArrow (a, b) => (noTvars a; noTvars b)
      (* two types of en, the same where type variables are in the same places *)
      fun plain (tv : (int * int) list ref) (t1 : T.ty, t2 : T.ty) : unit =
        case (T.prune t1, T.prune t2) of
          (T.TVar (ref (T.Unbound {id = a, eq = e1, ...})), T.TVar (ref (T.Unbound {id = b, eq = e2, ...}))) => tvPair tv (a, e1, b, e2)
        | (T.TCon (k1, a1), T.TCon (k2, a2)) =>
            if #stamp k1 = #stamp k2 andalso List.length a1 = List.length a2 then ListPair.app (plain tv) (a1, a2) else raise NoMatch
        | (T.TRecord f1, T.TRecord f2) =>
            if List.length f1 = List.length f2
            then ListPair.app (fn ((l1, x), (l2, y)) => if l1 = l2 then plain tv (x, y) else raise NoMatch) (f1, f2)
            else raise NoMatch
        | (T.TArrow (a1, b1), T.TArrow (a2, b2)) => (plain tv (a1, a2); plain tv (b1, b2))
        | _ => raise NoMatch
      (* a type of c and one of en: the second the first realised *)
      fun ty (tv : (int * int) list ref) (t1 : T.ty, t2 : T.ty) : unit =
        case (T.prune t1, T.prune t2) of
          (T.TVar (ref (T.Unbound {id = a, eq = e1, ...})), T.TVar (ref (T.Unbound {id = b, eq = e2, ...}))) => tvPair tv (a, e1, b, e2)
        | (T.TCon (k, args1), t2') =>
            if isLocal k then
              (case IntMap.find (!phi, #stamp k) of
                 NONE =>
                   if List.null args1 then (noTvars t2'; phi := IntMap.insert (!phi, #stamp k, T.TAbbrev ([], t2')))
                   else
                     (case t2' of
                        T.TCon (k2, args2) =>
                          if List.length args2 = List.length args1
                          then (phi := IntMap.insert (!phi, #stamp k, T.TName k2); ListPair.app (ty tv) (args1, args2))
                          else raise NoMatch
                      | _ => raise NoMatch)
               | SOME (T.TName k2) =>
                   (case t2' of
                      T.TCon (k3, args2) =>
                        if #stamp k3 = #stamp k2 andalso List.length args1 = List.length args2
                        then ListPair.app (ty tv) (args1, args2) else raise NoMatch
                    | _ => raise NoMatch)
               | SOME (T.TAbbrev ([], b)) => if List.null args1 then plain (ref []) (b, t2') else raise NoMatch
               | SOME _ => raise NoMatch)
            else
              (case t2' of
                 T.TCon (k2, args2) =>
                   if #stamp k2 = #stamp k andalso List.length args1 = List.length args2
                   then ListPair.app (ty tv) (args1, args2) else raise NoMatch
               | _ => raise NoMatch)
        | (T.TRecord f1, T.TRecord f2) =>
            if List.length f1 = List.length f2
            then ListPair.app (fn ((l1, x), (l2, y)) => if l1 = l2 then ty tv (x, y) else raise NoMatch) (f1, f2)
            else raise NoMatch
        | (T.TArrow (a1, b1), T.TArrow (a2, b2)) => (ty tv (a1, a2); ty tv (b1, b2))
        | _ => raise NoMatch
      fun fcnPlain (f1 : T.tyfcn, f2 : T.tyfcn) : unit =
        case (f1, f2) of
          (T.TName a, T.TName b) => if #stamp a = #stamp b then () else raise NoMatch
        | (T.TAbbrev (p1, b1), T.TAbbrev (p2, b2)) =>
            if List.length p1 = List.length p2 then plain (ref (ListPair.zip (p1, p2))) (b1, b2) else raise NoMatch
        | _ => raise NoMatch
      (* g, an image a type gave, and f2, the one a type's specification gives *)
      fun fcnFromTy (g : T.tyfcn, f2 : T.tyfcn) : unit =
        case (g, f2) of
          (T.TAbbrev ([], t), T.TName k2) => plain (ref []) (t, T.TCon (k2, []))
        | (T.TAbbrev ([], t), T.TAbbrev ([], b)) => plain (ref []) (t, b)
        | (T.TName a, T.TName b) => if #stamp a = #stamp b then () else raise NoMatch
        | _ => raise NoMatch
      fun value (v1 : Env.valstatus, v2 : Env.valstatus) : unit =
        case (v1, v2) of
          (Env.Val {scheme = s1, stamp = a, ...}, Env.Val {scheme = s2, stamp = b, ...}) =>
            if sameStamp (a, b) then ty (ref []) (s1, s2) else raise NoMatch
        | (Env.Con {scheme = s1, info = i1}, Env.Con {scheme = s2, info = i2}) =>
            if #name i1 = #name i2 andalso #tag i1 = #tag i2 then ty (ref []) (s1, s2) else raise NoMatch
        | (Env.Exn {ty = t1, info = i1}, Env.Exn {ty = t2, info = i2}) =>
            if sameStamp (#stamp i1, #stamp i2) then ty (ref []) (t1, t2) else raise NoMatch
        | (Env.Prim {scheme = s1, name = n1}, Env.Prim {scheme = s2, name = n2}) =>
            if n1 = n2 then ty (ref []) (s1, s2) else raise NoMatch
        | (Env.ConAsVal {scheme = s1, info = i1}, Env.ConAsVal {scheme = s2, info = i2}) =>
            if #name i1 = #name i2 andalso #tag i1 = #tag i2 then ty (ref []) (s1, s2) else raise NoMatch
        | (Env.ExnAsVal {ty = t1, info = i1}, Env.ExnAsVal {ty = t2, info = i2}) =>
            if sameStamp (#stamp i1, #stamp i2) then ty (ref []) (t1, t2) else raise NoMatch
        | _ => raise NoMatch
      fun tyStr (Env.TyStr {fcn = f1, cons = c1}, Env.TyStr {fcn = f2, cons = c2}) : unit =
        ((case f1 of
            T.TName k =>
              if isLocal k then
                (case IntMap.find (!phi, #stamp k) of
                   NONE => (phi := IntMap.insert (!phi, #stamp k, f2); fromTyStr := IntMap.insert (!fromTyStr, #stamp k, ()))
                 | SOME g =>
                     if IntMap.member (!fromTyStr, #stamp k) then fcnPlain (g, f2)
                     else (fcnFromTy (g, f2); phi := IntMap.insert (!phi, #stamp k, f2);
                           fromTyStr := IntMap.insert (!fromTyStr, #stamp k, ())))
              else (case f2 of T.TName k2 => if #stamp k2 = #stamp k then () else raise NoMatch | _ => raise NoMatch)
          | T.TAbbrev (p1, b1) =>
              (case f2 of
                 T.TAbbrev (p2, b2) =>
                   if List.length p1 = List.length p2 then ty (ref (ListPair.zip (p1, p2))) (b1, b2) else raise NoMatch
               | _ => raise NoMatch));
         if List.length c1 = List.length c2
         then ListPair.app (fn ((n1, v1), (n2, v2)) => if n1 = n2 then value (v1, v2) else raise NoMatch) (c1, c2)
         else raise NoMatch)
      fun keysEq (m1 : 'a StringMap.map, m2 : 'b StringMap.map) : bool =
        StringMap.size m1 = StringMap.size m2
        andalso StringMap.foldli (fn (n, _, ok) => ok andalso isSome (StringMap.find (m2, n))) true m1
      fun env (Env.Env {vals = v1, tys = t1, strs = s1, ...}, Env.Env {vals = v2, tys = t2, strs = s2, ...}) : unit =
        if not (keysEq (v1, v2) andalso keysEq (t1, t2) andalso keysEq (s1, s2)) then raise NoMatch
        else
          (StringMap.appi (fn (n, x) => tyStr (x, valOf (StringMap.find (t2, n)))) t1;
           StringMap.appi (fn (n, x) => value (x, valOf (StringMap.find (v2, n)))) v1;
           StringMap.appi (fn (n, x) => env (x, valOf (StringMap.find (s2, n)))) s1)
    in env (c, en); !phi end

  (* The realisation by which en is c renamed, as a basis's reference must
     have it (functors-units M11, part 2): what reading c's names again
     makes of it is en. Stricter than realisation: the same type variables
     (cells), the same type names (stamp, name, arity, equality) but c's
     own, each of those the same image wherever it is; the same
     constructors and exceptions but their stamps and whether they are
     global, and a type's constructors only constructors. The
     stamps and the flags of en's values, and c's, in the order of the
     values (by name, then each structure's in turn); NoMatch where en is
     not c renamed. *)
  type renaming = {phi : T.tyfcn IntMap.map, stamps : int list, globals : bool list, cStamps : int list, cGlobals : bool list}
  fun renaming (cl : int IntMap.map, c : Env.env, en : Env.env) : renaming =
    let
      val phi : T.tyfcn IntMap.map ref = ref IntMap.empty
      val fromTyStr : unit IntMap.map ref = ref IntMap.empty
      val stamps : int list ref = ref []
      val globals : bool list ref = ref []
      val cStamps : int list ref = ref []
      val cGlobals : bool list ref = ref []
      fun isLocal (k : T.tycon) = IntMap.member (cl, #stamp k)
      fun sameTycon (a : T.tycon, b : T.tycon) =
        #stamp a = #stamp b andalso #arity a = #arity b andalso #eq a = #eq b andalso #name a = #name b
      fun noTvars (t : T.ty) : unit =
        case T.prune t of
          T.TVar _ => raise NoMatch
        | T.TCon (_, args) => List.app noTvars args
        | T.TRecord fs => List.app (fn (_, a) => noTvars a) fs
        | T.TArrow (a, b) => (noTvars a; noTvars b)
      fun plain (t1 : T.ty, t2 : T.ty) : unit =
        case (T.prune t1, T.prune t2) of
          (T.TVar r1, T.TVar r2) => if r1 = r2 then () else raise NoMatch
        | (T.TCon (k1, a1), T.TCon (k2, a2)) =>
            if sameTycon (k1, k2) andalso List.length a1 = List.length a2 then ListPair.app plain (a1, a2) else raise NoMatch
        | (T.TRecord f1, T.TRecord f2) =>
            if List.length f1 = List.length f2
            then ListPair.app (fn ((l1, x), (l2, y)) => if l1 = l2 then plain (x, y) else raise NoMatch) (f1, f2)
            else raise NoMatch
        | (T.TArrow (a1, b1), T.TArrow (a2, b2)) => (plain (a1, a2); plain (b1, b2))
        | _ => raise NoMatch
      fun ty (t1 : T.ty, t2 : T.ty) : unit =
        case (T.prune t1, T.prune t2) of
          (T.TVar r1, T.TVar r2) => if r1 = r2 then () else raise NoMatch
        | (T.TCon (k, args1), t2') =>
            if isLocal k then
              (case IntMap.find (!phi, #stamp k) of
                 NONE =>
                   if List.null args1 then (noTvars t2'; phi := IntMap.insert (!phi, #stamp k, T.TAbbrev ([], t2')))
                   else
                     (case t2' of
                        T.TCon (k2, args2) =>
                          if List.length args2 = List.length args1 andalso #arity k2 = #arity k
                          then (phi := IntMap.insert (!phi, #stamp k, T.TName k2); ListPair.app ty (args1, args2))
                          else raise NoMatch
                      | _ => raise NoMatch)
               | SOME (T.TName k2) =>
                   (case t2' of
                      T.TCon (k3, args2) =>
                        if sameTycon (k3, k2) andalso List.length args1 = List.length args2 then ListPair.app ty (args1, args2)
                        else raise NoMatch
                    | _ => raise NoMatch)
               | SOME (T.TAbbrev ([], b)) => if List.null args1 then plain (b, t2') else raise NoMatch
               | SOME _ => raise NoMatch)
            else
              (case t2' of
                 T.TCon (k2, args2) =>
                   if sameTycon (k, k2) andalso List.length args1 = List.length args2 then ListPair.app ty (args1, args2)
                   else raise NoMatch
               | _ => raise NoMatch)
        | (T.TRecord f1, T.TRecord f2) =>
            if List.length f1 = List.length f2
            then ListPair.app (fn ((l1, x), (l2, y)) => if l1 = l2 then ty (x, y) else raise NoMatch) (f1, f2)
            else raise NoMatch
        | (T.TArrow (a1, b1), T.TArrow (a2, b2)) => (ty (a1, a2); ty (b1, b2))
        | _ => raise NoMatch
      fun fcnPlain (f1 : T.tyfcn, f2 : T.tyfcn) : unit =
        case (f1, f2) of
          (T.TName a, T.TName b) => if sameTycon (a, b) then () else raise NoMatch
        | (T.TAbbrev (p1, b1), T.TAbbrev (p2, b2)) => if p1 = p2 then plain (b1, b2) else raise NoMatch
        | _ => raise NoMatch
      fun fcnFromTy (g : T.tyfcn, f2 : T.tyfcn) : unit =
        case (g, f2) of
          (T.TAbbrev ([], t), T.TName k2) => plain (t, T.TCon (k2, []))
        | (T.TAbbrev ([], t), T.TAbbrev ([], b)) => plain (t, b)
        | (T.TName a, T.TName b) => if sameTycon (a, b) then () else raise NoMatch
        | _ => raise NoMatch
      fun exn (i1 : Ast.exninfo, i2 : Ast.exninfo) : unit =
        if #name i1 = #name i2 andalso #hasArg i1 = #hasArg i2 andalso #builtin i1 = #builtin i2
        then (stamps := #stamp i2 :: !stamps; globals := #isGlobal i2 :: !globals;
              cStamps := #stamp i1 :: !cStamps; cGlobals := #isGlobal i1 :: !cGlobals)
        else raise NoMatch
      fun value (v1 : Env.valstatus, v2 : Env.valstatus) : unit =
        case (v1, v2) of
          (Env.Val {scheme = s1, stamp = a, global = g1}, Env.Val {scheme = s2, stamp = b, global = g2}) =>
            (ty (s1, s2); stamps := b :: !stamps; globals := g2 :: !globals; cStamps := a :: !cStamps; cGlobals := g1 :: !cGlobals)
        | (Env.Con {scheme = s1, info = i1}, Env.Con {scheme = s2, info = i2}) => if i1 = i2 then ty (s1, s2) else raise NoMatch
        | (Env.Exn {ty = t1, info = i1}, Env.Exn {ty = t2, info = i2}) => (ty (t1, t2); exn (i1, i2))
        | (Env.Prim {scheme = s1, name = n1}, Env.Prim {scheme = s2, name = n2}) => if n1 = n2 then ty (s1, s2) else raise NoMatch
        | (Env.ConAsVal {scheme = s1, info = i1}, Env.ConAsVal {scheme = s2, info = i2}) =>
            if i1 = i2 then ty (s1, s2) else raise NoMatch
        | (Env.ExnAsVal {ty = t1, info = i1}, Env.ExnAsVal {ty = t2, info = i2}) => (ty (t1, t2); exn (i1, i2))
        | _ => raise NoMatch
      (* a type's constructors: constructors alone, which have no stamps *)
      fun con (v1 : Env.valstatus, v2 : Env.valstatus) : unit =
        case (v1, v2) of
          (Env.Con _, Env.Con _) => value (v1, v2)
        | (Env.ConAsVal _, Env.ConAsVal _) => value (v1, v2)
        | _ => raise NoMatch
      fun tyStr (Env.TyStr {fcn = f1, cons = c1}, Env.TyStr {fcn = f2, cons = c2}) : unit =
        ((case f1 of
            T.TName k =>
              if isLocal k then
                (case IntMap.find (!phi, #stamp k) of
                   NONE => (phi := IntMap.insert (!phi, #stamp k, f2); fromTyStr := IntMap.insert (!fromTyStr, #stamp k, ()))
                 | SOME g =>
                     if IntMap.member (!fromTyStr, #stamp k) then fcnPlain (g, f2)
                     else (fcnFromTy (g, f2); phi := IntMap.insert (!phi, #stamp k, f2);
                           fromTyStr := IntMap.insert (!fromTyStr, #stamp k, ())))
              else (case f2 of T.TName k2 => if sameTycon (k, k2) then () else raise NoMatch | _ => raise NoMatch)
          | T.TAbbrev (p1, b1) =>
              (case f2 of T.TAbbrev (p2, b2) => if p1 = p2 then ty (b1, b2) else raise NoMatch | _ => raise NoMatch));
         if List.length c1 = List.length c2
         then ListPair.app (fn ((n1, v1), (n2, v2)) => if n1 = n2 then con (v1, v2) else raise NoMatch) (c1, c2)
         else raise NoMatch)
      fun keysEq (m1 : 'a StringMap.map, m2 : 'b StringMap.map) : bool =
        StringMap.size m1 = StringMap.size m2
        andalso StringMap.foldli (fn (n, _, ok) => ok andalso isSome (StringMap.find (m2, n))) true m1
      fun env (Env.Env {vals = v1, tys = t1, strs = s1, ...}, Env.Env {vals = v2, tys = t2, strs = s2, ...}) : unit =
        if not (keysEq (v1, v2) andalso keysEq (t1, t2) andalso keysEq (s1, s2))
        then raise NoMatch
        else
          (StringMap.appi (fn (n, x) => tyStr (x, valOf (StringMap.find (t2, n)))) t1;
           StringMap.appi (fn (n, x) => value (x, valOf (StringMap.find (v2, n)))) v1;
           StringMap.appi (fn (n, x) => env (x, valOf (StringMap.find (s2, n)))) s1)
    in
      env (c, en);
      {phi = !phi, stamps = List.rev (!stamps), globals = List.rev (!globals),
       cStamps = List.rev (!cStamps), cGlobals = List.rev (!cGlobals)}
    end

  (* A structure's template, which each reference to it is made from (a
     load reads it in the time of the structure's distinct types, not of
     their occurrences, and shares them as a basis read whole shares the
     types it wrote once, issue 14): its types, each once -- by what it is
     made of, its parts' numbers before it -- whether each names one of the
     structure's own type names, and the number of the type at each place a
     type is, in the order renamedEnv takes them (values by name, then
     types, each its definition's body and its constructors, then each
     structure in turn) *)

  (* the types an environment has, in the order a template numbers them *)
  fun envTypes (f : T.ty -> unit) (Env.Env {vals, tys, strs, ...}) : unit =
    (List.app (fn (_, v) => f (schemeOf v)) (StringMap.toList vals);
     List.app (fn (_, Env.TyStr {fcn, cons}) =>
                 ((case fcn of T.TAbbrev (_, b) => f b | T.TName _ => ());
                  List.app (fn (_, v) => f (schemeOf v)) cons)) (StringMap.toList tys);
     List.app (fn (_, e) => envTypes f e) (StringMap.toList strs))

  fun makeTemplate (cl : int IntMap.map, c : Env.env) : template =
    let
      val table : (int list * string list * int) list StampTable.table = StampTable.table 1024
      val nodes : tnode list ref = ref []
      val origs : T.ty list ref = ref []
      val owns : bool list ref = ref []
      val count = ref 0
      val ownedSoFar : bool StampTable.table = StampTable.table 1024
      fun owned i = getOpt (StampTable.find (ownedSoFar, i), false)
      fun fresh (node : tnode, orig : T.ty, own : bool) : int =
        let val i = !count
        in count := i + 1; nodes := node :: !nodes; origs := orig :: !origs; owns := own :: !owns;
           StampTable.insert (ownedSoFar, i, own); i end
      fun add (ints : int list, labels : string list, node : tnode, orig : T.ty, own : bool) : int =
        let
          val h = List.foldl (fn (x, h) => (h * 31 + x mod 1000003) mod 1000003) (List.length labels) ints
          val bucket = getOpt (StampTable.find (table, h), [])
        in
          case List.find (fn (is, ls, _) => is = ints andalso ls = labels) bucket of
            SOME (_, _, i) => i
          | NONE => let val i = fresh (node, orig, own) in StampTable.insert (table, h, (ints, labels, i) :: bucket); i end
        end
      fun intern (t : T.ty) : int =
        case T.prune t of
          t' as T.TVar (r as ref (T.Unbound {id, ...})) =>
            (* by its id where it is the variable of that id the session has *)
            (case StampTable.find (!tvars, id) of
               SOME cell => if cell = r then add ([0, id], [], NVar, t', false) else fresh (NVar, t', false)
             | NONE => fresh (NVar, t', false))
        | t' as T.TVar _ => fresh (NVar, t', false)
        | t' as T.TCon (k, args) =>
            let val ks = List.map intern args
            in add ([1, #stamp k, #arity k, if #eq k then 1 else 0] @ ks, [#name k], NCon (k, ks), t',
                    IntMap.member (cl, #stamp k) orelse List.exists owned ks)
            end
        | t' as T.TRecord fs =>
            let val ks = List.map (fn (_, a) => intern a) fs
            in add (2 :: ks, List.map #1 fs, NRec (ListPair.zip (List.map #1 fs, ks)), t', List.exists owned ks) end
        | t' as T.TArrow (a, b) =>
            let val ka = intern a val kb = intern b
            in add ([3, ka, kb], [], NArr (ka, kb), t', owned ka orelse owned kb) end
      val slots : int list ref = ref []
      val () = envTypes (fn t => slots := intern t :: !slots) c
    in
      {nodes = Vector.fromList (List.rev (!nodes)), orig = Vector.fromList (List.rev (!origs)),
       owned = Vector.fromList (List.rev (!owns)), slots = Vector.fromList (List.rev (!slots))}
    end

  (* each type of a template realised by phi, where it names one of the
     structure's own type names, and else the type itself *)
  fun instantiate (tp : template, phi : T.tyfcn IntMap.map) : T.ty vector =
    let
      val n = Vector.length (#nodes tp)
      val res : T.ty array = Array.array (n, T.TRecord [])
      fun r i = Array.sub (res, i)
      fun one i =
        let val orig = Vector.sub (#orig tp, i)
        in
          if not (Vector.sub (#owned tp, i)) then orig
          else
            case Vector.sub (#nodes tp, i) of
              NVar => orig
            | NCon (k, ks) =>
                (case IntMap.find (phi, #stamp k) of
                   NONE => T.TCon (k, List.map r ks)
                 | SOME (T.TName k2) => T.TCon (k2, List.map r ks)
                 | SOME (T.TAbbrev ([], b)) => if List.null ks then b else T.realize (phi, orig)
                 | SOME _ => T.realize (phi, orig))
            | NRec fs => T.TRecord (List.map (fn (l, j) => (l, r j)) fs)
            | NArr (a, b) => T.TArrow (r a, r b)
        end
      fun loop i = if i >= n then () else (Array.update (res, i, one i); loop (i + 1))
    in loop 0; Array.vector res end

  fun templateOf (key : string, cl : int IntMap.map, c : Env.env) : template =
    case StringMap.find (!templates, key) of
      SOME tp => tp
    | NONE => let val tp = makeTemplate (cl, c) in templates := StringMap.insert (!templates, key, tp); tp end

  (* c renamed: what a basis's reference reads as (renaming) -- its types
     those of instantiate, in the order its template numbers its places;
     its own type names in a type's definition by phi; its values' stamps
     and flags from the lists where they are given (in the order renaming
     gives them) *)
  fun renamedEnv (tp : template, phi : T.tyfcn IntMap.map, stamps : int list ref option, globals : bool list ref option)
                 (c : Env.env) : Env.env =
    let
      val types = instantiate (tp, phi)
      val pos = ref 0
      fun ty (_ : T.ty) : T.ty =
        let val i = !pos
        in
          if i >= Vector.length (#slots tp) then raise Pickle.Bad "a reference's template ran out"
          else (pos := i + 1; Vector.sub (types, Vector.sub (#slots tp, i)))
        end
      fun next (l : 'a list ref option, old : 'a) : 'a =
        case l of
          NONE => old
        | SOME r => (case !r of x :: rest => (r := rest; x) | [] => raise Pickle.Bad "a reference's names ran out")
      fun exn (info : Ast.exninfo) : Ast.exninfo =
        let val s = next (stamps, #stamp info) val g = next (globals, #isGlobal info)
        in {name = #name info, stamp = s, isGlobal = g, hasArg = #hasArg info, builtin = #builtin info} end
      fun value (v : Env.valstatus) : Env.valstatus =
        case v of
          Env.Val {scheme, stamp, global} =>
            let val t = ty scheme val s = next (stamps, stamp) val g = next (globals, global)
            in Env.Val {scheme = t, stamp = s, global = g} end
        | Env.Con {scheme, info} => Env.Con {scheme = ty scheme, info = info}
        | Env.Exn {ty = t, info} => let val t' = ty t in Env.Exn {ty = t', info = exn info} end
        | Env.Prim {scheme, name} => Env.Prim {scheme = ty scheme, name = name}
        | Env.ConAsVal {scheme, info} => Env.ConAsVal {scheme = ty scheme, info = info}
        | Env.ExnAsVal {ty = t, info} => let val t' = ty t in Env.ExnAsVal {ty = t', info = exn info} end
      fun tystr (Env.TyStr {fcn, cons}) : Env.tystatus =
        let
          val fcn' = case fcn of
                       T.TName k => (case IntMap.find (phi, #stamp k) of SOME g => g | NONE => fcn)
                     | T.TAbbrev (ids, body) => T.TAbbrev (ids, ty body)
          val cons' = List.map (fn (n, v) => (n, value v)) cons
        in Env.TyStr {fcn = fcn', cons = cons'} end
      fun go (Env.Env {vals, tys, strs, origins}) : Env.env =
        let
          val vals' = List.foldl (fn ((n, v), m) => StringMap.insert (m, n, value v)) StringMap.empty (StringMap.toList vals)
          val tys' = List.foldl (fn ((n, t), m) => StringMap.insert (m, n, tystr t)) StringMap.empty (StringMap.toList tys)
          val strs' = List.foldl (fn ((n, e), m) => StringMap.insert (m, n, go e)) StringMap.empty (StringMap.toList strs)
        in Env.Env {vals = vals', tys = tys', strs = strs', origins = origins} end
      val en = go c
    in
      if !pos = Vector.length (#slots tp) then en else raise Pickle.Bad "a reference's template left over"
    end

  (* the names of an environment's entries, by which a functor's result is
     looked up among the structures of its parameter *)
  fun namesKey (Env.Env {vals, tys, strs, ...}) : string =
    String.concatWith " " (StringMap.foldri (fn (n, _, acc) => n :: acc) [] vals) ^ "\000"
    ^ String.concatWith " " (StringMap.foldri (fn (n, _, acc) => n :: acc) [] tys) ^ "\000"
    ^ String.concatWith " " (StringMap.foldri (fn (n, _, acc) => n :: acc) [] strs)

  (* a structure of a signature, and each of its own, kept by the names of
     its entries for a functor's result (paramRefs) *)
  fun noteParam (key : string, cl : int IntMap.map, c : Env.env) : unit =
    let
      val k = namesKey c
      val l = getOpt (StringMap.find (!paramRefs, k), [])
    in
      if List.exists (fn (key', _, _) => key' = key) l then ()
      else paramRefs := StringMap.insert (!paramRefs, k, l @ [(key, cl, c)]);
      StringMap.appi (fn (n, sub) => noteParam (key ^ (if String.isSuffix "\000" key then "" else ".") ^ n, cl, sub)) (Env.strs c)
    end

  (* An environment written whole, its values, types and structures each
     kind in the order of the names, each entry by its name and what it is:
     a signature's and a functor's, whose entries no usage names; each
     structure by reference where it may be (fpChild) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): fingerprints of environments ---- *)
  fun fpEnvInto (w : P.writer, local' : int IntMap.map, v : Env.env) : unit =
    case v of
      Env.Env {vals = vals', tys = tys', strs = strs', origins = _} =>
        ((P.nat (w, StringMap.size vals'); StringMap.appi (fn (n_1, x_2) => (P.string (w, n_1); fpVal (w, local', x_2))) vals');
         (P.nat (w, StringMap.size tys'); StringMap.appi (fn (n_3, x_4) => (P.string (w, n_3); fpTyStr (w, local', x_4))) tys');
         (P.nat (w, StringMap.size strs'); StringMap.appi (fn (n_5, x_6) => (P.string (w, n_5); fpChild (w, local', x_6))) strs'))
  (* ---- end of fingerprints of environments ---- *)

  (* a child: whole as before but in a usage's stream, and there a byte, 0
     and the child whole, or 1 and a reference -- the structure's
     fingerprint and the image of each of its own type names in the order
     of their first occurrence in it *)
  and fpChild (w : P.writer, local' : int IntMap.map, en : Env.env) : unit =
    if not (!childRefs) then fpEnvInto (w, local', en)
    else
      case reference en of
        SOME (fp, order, phi) =>
          (P.byte (w, 1); P.string (w, fp); P.nat (w, List.length order);
           List.app (fn s => fpFcn (w, local', valOf (IntMap.find (phi, s)))) order)
      | NONE => (P.byte (w, 0); fpEnvInto (w, local', en))

  (* the reference that may stand for en: the structure's fingerprint, its
     own type names, and the realisation *)
  and reference (en : Env.env) : (string * int list * T.tyfcn IntMap.map) option =
    let
      fun check (key, cl, c) =
        let
          val order = orderOf (key, cl, c)
          val phi = realisation (cl, c, en, not (!anchorValues))
        in
          if List.all (fn s => IntMap.member (phi, s)) order then SOME (structureFp (key, cl, c, order), order, phi) else NONE
        end
        handle NoMatch => NONE
    in
      case candidate en of
        SOME (x as (key, cl, c)) =>
          (case check x of
             SOME r => (if !inParam then noteParam (key, cl, c) else (); SOME r)
           | NONE => NONE)
      | NONE =>
          if not (!inResult) then NONE
          else
            let
              fun try [] = NONE
                | try (x :: rest) = (case check x of SOME r => SOME r | NONE => try rest)
            in try (getOpt (StringMap.find (!paramRefs, namesKey en), [])) end
    end

  (* a signature's structure's fingerprint: its tokens, its own type names
     numbered in the order of their first occurrence in it, worked out once
     a session, apart from any functor's stream *)
  and structureFp (key : string, cl : int IntMap.map, c : Env.env, order : int list) : string =
    let val m = (if !staticLayer then "S" else "") ^ (if !anchorValues then "v\000" else "-\000") ^ key
    in
      case StringMap.find (!refMemo, m) of
        SOME f => f
      | NONE =>
          let
            val own = #2 (List.foldl (fn (s, (i, m)) => (i + 1, IntMap.insert (m, s, i))) (0, IntMap.empty) order)
            val saved = (!inParam, !inResult)
            val () = (inParam := false; inResult := false)
            val f = hashed "sigref" (fn w => fpEnvInto (w, own, c))
                    handle e => (inParam := #1 saved; inResult := #2 saved; raise e)
          in
            inParam := #1 saved; inResult := #2 saved;
            refMemo := StringMap.insert (!refMemo, m, f); f
          end
    end

  (* A structure's fingerprint, of one a usage names: its entries of each
     kind in the order of their names, each by its name and fingerprint,
     which is the usage of its long name's (S1): binder bound the
     structure, and prefix ^ name is an entry's long name (memo) *)
  fun fpEnv ((binder, prefix) : string * string, Env.Env {vals, tys, strs, ...}) : string =
    let
      val w = P.writer ()
      fun child (kind : string, n : string, f : unit -> string) : string =
        case memo (binder, kind ^ " " ^ prefix ^ n, fn () => SOME (f ())) of SOME d => d | NONE => ""
      fun entries (kind : string, m : 'a StringMap.map, f : string * 'a -> unit -> string) =
        (P.nat (w, StringMap.size m); StringMap.appi (fn (n, x) => (P.string (w, n); P.string (w, child (kind, n, f (n, x))))) m)
    in
      entries ("v", vals, fn (_, v) => fn () => hashed "v" (fn w => fpVal (w, IntMap.empty, v)));
      entries ("t", tys, fn (_, t) => fn () => hashed "t" (fn w => fpTyStr (w, IntMap.empty, t)));
      entries ("s", strs, fn (n, e) => fn () => fpEnv ((binder, prefix ^ n ^ "."), e));
      hashAt ("env", P.contents w)
    end

  (* a signature's or a functor's own type names: how many, and of each its
     arity and whether it admits equality (issue 16) *)
  fun fpBound (w : P.writer, cs : T.tycon list) : unit =
    (P.nat (w, List.length cs); List.app (fn c => (P.nat (w, #arity c); P.bool (w, #eq c))) cs)

  (* a signature: its own type names, and its environment with them by
     their places *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): fingerprints of signatures ---- *)
  fun fpSigmaInto (w : P.writer, local' : int IntMap.map, v : SigMatch.sigma) : unit =
    case v of
      {bound = bound', env = env', origin = _} => (fpBound (w, bound'); fpEnvInto (w, localsOf bound', env'))
  (* ---- end of fingerprints of signatures ---- *)

  fun fpSigma (sg : SigMatch.sigma) : string = hashed "sig" (fn w => fpSigmaInto (w, IntMap.empty, sg))

  (* the fingerprint of a signature's ABI (a dynamic module's: Elaborate,
     StrDynamic and StrExport): what its specifications say, the types they
     name by their units' names and paths, and nothing of where the
     signature was written *)
  (* A program compiled whole -- by a whole-program compile, or of its units'
     Mid -- loads no module and is none, and its _export's fingerprint is a
     constant, the same both ways (Main sets wholeFingerprints) *)
  val wholeFingerprints = ref false
  val () = CompilerState.cellRoot ("UnitBasis.wholeFingerprints", wholeFingerprints)
  val () = Elaborate.sigFingerprint :=
             (* a usage too: a unit made with one is not the other's *)
             (fn sg => if (Usage.use ("whole", "on"); !wholeFingerprints) then "whole"
                       else
                         let val () = (anchorValues := false; scratch := StampTable.table 16)
                             (* the ABI's form too: a structure's record with
                                its substructures' records nested (D3), so that
                                a module made for the flat records before is
                                refused, not misread *)
                             val f = labelled "sigabi" (fn () => hashAt ("sigabi", "nested records\000" ^ fpSigma sg))
                                     handle e => (anchorValues := true; raise e)
                         in anchorValues := true; f end)

  (* The fingerprint of a virtual or dynamic functor's ABI (the build-system
     roadmap's D22; Elaborate, functor F = _virtual (X : A) : B and _export
     functor): the ABI's version, its calling convention and its records'
     slots, as Elaborate gives them (Elaborate.functorShape), then A and B,
     their own type names by their places among both lists -- B names A's
     where the result's types are the parameter's (where type key = K.t)
     -- and every other type name by its unit's name and path, with what
     defines it, as the ABI layer's fingerprints have it (a realisation
     too): nothing of where the signatures were written, and nothing of an
     implementation. Pickle.hash gives every host the same (D22) *)
  val () = Elaborate.functorFingerprint :=
             (fn (param : SigMatch.sigma, result : SigMatch.sigma, shape : string) =>
                if (Usage.use ("whole", "on"); !wholeFingerprints) then "whole"
                else
                  let
                    val () = (anchorValues := false; scratch := StampTable.table 16)
                    val local' = localsOf (#bound param @ #bound result)
                    val f = labelled "funabi"
                              (fn () => hashed "funabi"
                                          (fn w => (P.string (w, shape);
                                                    fpBound (w, #bound param); fpEnvInto (w, local', #env param);
                                                    fpBound (w, #bound result); fpEnvInto (w, local', #env result))))
                            handle e => (anchorValues := true; raise e)
                  in anchorValues := true; f end)

  (* of a functor: its signature, the parameter's own type names and those
     its body made local to it, its values specifications *)
  fun fpFunctor (Elaborate.FunInfo {paramSig = {bound, env = pe,...}, summary = {generated, hidden, result}, ...}) : string option =
    let
      val local' = localsOf (bound @ generated @ (if !staticLayer then [] else hidden))
      fun reset () = (anchorValues := true; inParam := false; inResult := false; paramRefs := StringMap.empty)
      val () = (anchorValues := false; paramRefs := StringMap.empty)
      val f = hashed "fun" (fn w => (fpBound (w, bound);
                                     inParam := true; fpEnvInto (w, local', pe); inParam := false;
                                     fpBound (w, generated);
                                     if !staticLayer then () else fpBound (w, hidden);
                                     inResult := true; fpEnvInto (w, local', result); inResult := false))
              handle e => (reset (); raise e)
    in reset (); SOME f end

  (* What the REPL decided a declaration's echo by when it compiled it
     (src/repl): whether it echoed at all (the usage "echo on") and whether
     a printer was installed for a type (the usage "p KEY", KEY its stable
     name). Neither is a name a unit binds, and both shape the code of a
     declaration of a file used, which the cache keeps: a usage of either
     holds where the REPL decides the same now
     (docs/plans/build-cache-issues.md, issue 3). Off outside the REPL. *)
  val replSetting : (string -> bool) ref = ref (fn _ => false)
  val () = CompilerState.cellRoot ("UnitBasis.replSetting", replSetting)

  (* The unit that bound a usage's name: of a long name, its first
     structure's; of a setting of the REPL's, "on" where it is on *)
  fun binderOfKey (key : string) : string =
    if String.isPrefix "p " key orelse String.isPrefix "echo " key then (if !replSetting key then "on" else "")
    else if key = "whole on" then (if !wholeFingerprints then "on" else "")
    (* a functor inlined where it is applied: the unit that bound it, and
       its Mid's hash where that unit is another *)
    else if String.isPrefix "inl " key then binderOf ("fun " ^ String.extract (key, 4, NONE))
    else
    case String.fields (fn c => c = #" ") key of
      [kind, name] =>
        if kind <> "v" andalso kind <> "t" then binderOf key
        else
          (case String.fields (fn c => c = #".") name of
             first :: _ :: _ => binderOf ("s " ^ first)
           | _ => binderOf key)
    | _ => binderOf key

  (* The fingerprint of what a usage names in the session as it is now:
     NONE where nothing does. A functor is its signature (fpFunctor), and a
     functor inlined where it is applied its function's Mid too ("inl").
     An overloading is its binder's identity: what it is is the whole
     unit's. *)
  (* a usage's stream, its structures by reference where they may be (fpChild) *)
  fun byReference (f : unit -> 'a) : 'a =
    (childRefs := true; (f () before childRefs := false) handle e => (childRefs := false; raise e))

  fun fingerprint (key : string) : string option =
    let
      val (kind, name) = case String.fields (fn c => c = #" ") key of k :: rest => (k, String.concatWith " " rest) | [] => ("", "")
      val path = String.fields (fn c => c = #".") name
      val (strs, last) = (List.take (path, List.length path - 1), List.last path)
      val env = case !Env.session of SOME e => e | NONE => Env.initial
      fun inStr f = case Env.findStr' (env, strs) of SOME e => f e | NONE => NONE
      val () = scratch := StampTable.table 16
    in
      case kind of
        "v" => inStr (fn e => Option.map (fn v => hashed "v" (fn w => fpVal (w, IntMap.empty, v))) (StringMap.find (Env.vals e, last)))
      | "t" => inStr (fn e => Option.map (fn t => hashed "t" (fn w => fpTyStr (w, IntMap.empty, t))) (StringMap.find (Env.tys e, last)))
      | "s" => Option.map (fn e => fpEnv ((binderOfKey key, name ^ "."), e)) (Env.findStr' (env, path))
      | "sig" => Option.map (fn sg => byReference (fn () => fpSigma sg)) (StringMap.find (!sessionSigs, name))
      | "fun" => (case StringMap.find (!sessionFuns, name) of SOME f => byReference (fn () => fpFunctor f) | NONE => NONE)
      | "inl" => (case StringMap.find (!sessionFuns, name) of
                    SOME (Elaborate.FunInfo {code = g, ...}) => inlineHash g
                  | _ => NONE)
      | "fix" => SOME (hashAt ("fix", case StringMap.find (#table (!sessionFixity), name) of
                                        NONE => "nonfix"
                                      | SOME Fixity.Nonfix => "nonfix"
                                      | SOME (Fixity.Infix p) => "infix " ^ Int.toString p
                                      | SOME (Fixity.Infixr p) => "infixr " ^ Int.toString p))
      | _ => NONE
    end

  (* the keys the view of the compile at hand holds, NONE for every one *)
  val viewKeys : unit StringMap.map option ref = ref NONE
  val () = CompilerState.cellRoot ("UnitBasis.viewKeys", viewKeys)

  (* The key of the binder a usage's key is looked up by (binderOfKey):
     of a long name, its first structure's *)
  fun binderKey (key : string) : string =
    if String.isPrefix "inl " key then "fun " ^ String.extract (key, 4, NONE)
    else
      case String.fields (fn c => c = #" ") key of
        [kind, name] =>
          if kind <> "v" andalso kind <> "t" then key
          else (case String.fields (fn c => c = #".") name of
                  first :: _ :: _ => "s " ^ first
                | _ => key)
      | _ => key

  (* whether the view at hand holds what a usage's key names as the session
     does: every key where the view is whole; else one bound by no unit, or
     whose binder's key the view took *)
  fun inView (key : string) : bool =
    case !viewKeys of
      NONE => true
    | SOME m =>
        (* a fixity, an overloading and a setting are the session's whole:
           the fixity is kept for every unit, light or not, and every unit
           that registered an overloading is loaded *)
        List.exists (fn p => String.isPrefix p key) ["fix ", "o ", "p ", "echo ", "whole "]
        orelse let val b = binderKey key
               in StringMap.member (m, b) orelse not (StringMap.member (!binders, b)) end

  (* A usage holds as "IDENTITY FINGERPRINT": the binder's identity, which
     settles it where it is the same, and the fingerprint of what the name
     names, which settles the rest (a name no fingerprint covers -- a
     functor, an overloading, a fixity -- by its binder alone) *)
  (* a usage's fingerprint by its key and binder, once worked out: what a
     name names is its binder's entry by that name, the same in every unit
     that names it there (fingerprints are a third of a compile in units
     where each unit works out its own) *)
  (* none for a key the view at hand does not hold: what the session names
     by it is not what the view's environment says *)
  fun fingerprintAt (key : string, binder : string) : string option =
    if inView key then memo (binder, key, fn () => fingerprint key) else NONE

  fun usageValue (key : string) : string =
    let val b = binderOfKey key
    in b ^ " " ^ (case fingerprintAt (key, b) of SOME f => f | NONE => "-") end

  (* The usages of a compile: each name it looked up (Usage) *)
  fun usagesOf (names : string list) : (string * string) list = during "usages" (fn () => List.map (fn k => (k, usageValue k)) names)

  (* a unit's name, from its identity, name@hash *)
  fun nameOfIdentity (identity : string) : string =
    case List.rev (String.fields (fn c => c = #"@") identity) of
      _ :: (rest as _ :: _) => String.concatWith "@" (List.rev rest)
    | _ => identity

  (* the first usage that does not hold in the session as it is, if one.
     By its fingerprint only where the unit that bound the name is not in
     the session: the entry's code names that unit's globals, which a unit
     loaded in its place takes over (remapping), while a unit of the
     session keeps them -- where the REPL used a file again, or another
     unit binds the name now, the code would reach the old unit's. The name
     need not be what its unit calls it, which an anchor in the fingerprint
     says *)
  fun broken (us : (string * string) list) : string option = during "find" (fn () =>
    let
      fun holds (k, v) =
        let
          (* "IDENTITY FINGERPRINT", an identity a name that may have spaces in it *)
          val fs = String.fields (fn c => c = #" ") v
          val fp = List.last fs
          val i = canonical (String.concatWith " " (List.take (fs, List.length fs - 1)))
          val b = binderOfKey (canonicalKey k)
          val {unit, ...} = LibraryScope.binderParts i
        in
          b = i orelse (fp <> "-" andalso not (isSome (StringMap.find (!byIdentity, unit))) andalso fingerprintAt (k, b) = SOME fp)
        end
    in Option.map #1 (List.find (not o holds) us) end)

  (* whether every usage holds by its binder: an entry that needs no
     unit of the session other than those it was compiled against *)
  fun exact (us : (string * string) list) : bool =
    List.all (fn (k, v) =>
                let (* "IDENTITY FINGERPRINT": the identity, before the last space *)
                    fun last i = if i < 0 then 0 else if String.sub (v, i) = #" " then i else last (i - 1)
                in binderOfKey (canonicalKey k) = canonical (String.substring (v, 0, last (String.size v - 1))) end) us

  (* The first unit that the code of an entry names and the session has
     not, if one: what its usages missed (docs/plans/build-cache-issues.md,
     issue 4), which a miss compiles again rather than the link finding no
     unit to take it from *)
  fun absent (u : Link.unitCode) : string option =
    let
      fun here ({unit, ...} : Link.key) =
        unit = #unit Link.nextKey orelse unit = #identity u orelse isSome (StringMap.find (!byIdentity, unit))
    in Option.map #unit (List.find (not o here) (List.map #1 (#globals u) @ List.map #2 (#imports u))) end

  (* The schemes of the globals of other units a unit's code names -- the
     values it reads and the functions it calls, or their workers -- as the
     session has them, by the unit and the number of each, in a text whose
     type names are stable from session to session (anchor): what its compile
     had, which a cache entry keeps (UnitCache), and what a compile that
     takes the entry holds the units it names now to (schemesHold). A free
     type variable of the top level is written "_", its id being the
     session's. *)
  fun schemeText (s : int) : string option =
    case IntMap.find (!schemeMemo, s) of
      SOME t => t
    | NONE => let val t = schemeTextOf s in schemeMemo := IntMap.insert (!schemeMemo, s, t); t end
  and schemeTextOf (s : int) : string option =
    (let
       (* a worker's by its function's: no global of the front end is one *)
       val (gens, t) = case Workers.schemeOf s of SOME (scheme, _) => scheme | NONE => ToMid.globalScheme s
       fun gen i =
         let fun go (_, []) = "?" | go (k, g :: rest) = if g = i then Int.toString k else go (k + 1, rest)
         in go (0, gens) end
       (* an anchor: not by its unit's identity, which may be another while
          what the unit that holds the scheme names of it is the same *)
       fun tycon (c, n) =
         if c < Vector.sub (!builtin, kTycon) then "b" ^ Int.toString c
         else case rangeOf (kTycon, c) of
                SOME _ => anchor (kTycon, c)
              | NONE => "?" ^ n
       (* the text's pieces, last first *)
       fun ty (t, acc) =
         case Ty.view t of
           Ty.Gen i => gen i :: "'" :: acc
         | Ty.Var _ => "_" :: acc
         | Ty.Con (c, n, []) => tycon (c, n) :: acc
         | Ty.Con (c, n, args) => ")" :: list (args, "(" :: tycon (c, n) :: acc)
         | Ty.Tuple ts => "}" :: list (ts, "{" :: acc)
         | Ty.Arrow (a, b) => ")" :: ty (b, "->" :: ty (a, "(" :: acc))
         | Ty.ExnCon => "exn" :: acc
         | Ty.App (h, args) => ")" :: list (args, "(" :: ty (h, "@" :: acc))
         | Ty.Forall (vs, b) => ")" :: ty (b, "." :: list (List.map Ty.gen vs, "(!" :: acc))
       and list ([], acc) = acc
         | list ([t], acc) = ty (t, acc)
         | list (t :: ts, acc) = list (ts, "," :: ty (t, acc))
     in SOME (String.concat (List.rev (ty (t, [])))) end)
    handle Error.Bug _ => NONE

  fun keyText ({unit, number} : Link.key) : string = unit ^ "#" ^ Int.toString number

  (* by unit, its identity and the number and scheme of each of its globals
     the code names, in the order of the identities and the numbers *)
  fun importedSchemes (u : Link.unitCode) : (string * (int * string) list) list =
    let
      val named =
        List.foldl (fn ({unit, number} : Link.key, m) =>
                      if unit = "" orelse unit = #identity u orelse number < 0 then m
                      else StringMap.insert (m, unit, IntMap.insert (case StringMap.find (m, unit) of SOME ns => ns | NONE => IntMap.empty,
                                                                     number, ())))
                   StringMap.empty (List.map #1 (#globals u) @ List.map #2 (#imports u))
    in
      StringMap.foldri (fn (unit, ns, acc) =>
                          case StringMap.find (!byIdentity, unit) of
                            NONE => acc
                          | SOME ({base, ...} : loaded) =>
                              let val b = Vector.sub (base, kStamp)
                              in (unit, IntMap.foldri (fn (n, (), acc) =>
                                                         case schemeText (b + n) of SOME t => (n, t) :: acc | NONE => acc)
                                                      [] ns) :: acc
                              end)
                       [] named
    end

  (* the first of what an entry's compile had that the units of the session
     say otherwise of now, if one, by its key; checked where the entry holds
     by its binders, its keys naming the units it was compiled against. A
     unit not in the session is what absent says *)
  fun schemesHold (us : (string * (int * string) list) list) : string option =
    let
      fun inUnit (unit, ns) =
        case StringMap.find (!byIdentity, unit) of
          NONE => NONE
        | SOME ({base, ...} : loaded) =>
            let val b = Vector.sub (base, kStamp)
            in
              Option.map (fn (n, _) => keyText {unit = unit, number = n})
                         (List.find (fn (n, t) => case schemeText (b + n) of SOME t' => t' <> t | NONE => false) ns)
            end
      fun go [] = NONE
        | go (x :: rest) = case inUnit x of NONE => go rest | some => some
    in go us end
  (* the check where an entry is taken: SchemeChanged where one differs; a
     check of level 0, always on but where --lint=off says, which
     --pass-stats counts as "schemes" and which moves none of the
     compiler's counters (Pass.checkAt; the linting roadmap's D12) *)
  fun checkSchemes (us : (string * (int * string) list) list) : unit =
    Pass.checkAt ("schemes", 0) (fn us => Option.app (fn k => raise SchemeChanged k) (schemesHold us)) us

  (* The files a unit's code names other than file, its own, which are the
     sources of units of the session -- the bodies of the functors marked to
     be inlined that it expanded -- each with that unit's name: what a
     compile that takes the unit from the cache names them by where those
     units are then *)
  fun sourcesOf (u : Link.unitCode, file : string) : (string * string) list =
    List.mapPartial (fn f => if f = file then NONE
                             else Option.map (fn (l : loaded) => (f, #name l))
                                             (List.find (fn (l : loaded) => Source.pathOf (#file l) = f) (!units)))
                    (#files (#code u))

  (* Where a file of a unit's code is now: its own, file, is name, and one
     of others the source of the unit of the session that has its name *)
  fun movedTo (file : string, name : string, others : (string * string) list) (f : string) : string =
    if f = file then name
    else
      case List.find (fn (g, _) => g = f) others of
        SOME (_, uname) => (case List.find (fn (l : loaded) => #name l = uname) (!units) of
                              SOME l => Source.pathOf (#file l)
                            | NONE => f)
      | NONE => f

  (* whether a file of a unit's code from the cache is elsewhere now *)
  fun moves (u : Link.unitCode, file : string, name : string, others : (string * string) list) : bool =
    List.exists (fn f => movedTo (file, name, others) f <> f) (#files (#code u))

  (* a unit's code from the cache, its files named where they are now (S29) *)
  fun relocate (u : Link.unitCode, file : string, name : string, others : (string * string) list) : Link.unitCode =
    if moves (u, file, name, others) then UnitFile.mapFiles (u, movedTo (file, name, others)) else u

  (* ---- the state a unit begins in ---- *)

  (* What a unit's compile begins with, which its loading goes back to
     (Main, the REPL): the counters, the environment and fixity, the
     elaborator's tables, the primitives' aliases and the functions known
     by name *)
  type start = {counters : int vector, env : Env.env, fixity : Fixity.env, snapshot : Elaborate.snapshot,
                primAliases : string IntMap.map, knownBefore : unit IntMap.map}

  fun begin (env : Env.env, fixity : Fixity.env) : start =
    (Elaborate.insertedSigs := []; Elaborate.insertedFuns := []; position (env, fixity); Ty.mark (Pass.linting' 2);
     {counters = counters (), env = env, fixity = fixity, snapshot = Elaborate.snapshot (),
      primAliases = !Translate.primAliases, knownBefore = !Lower.knownBefore})

  (* the tables back as the unit found them, before its basis is loaded. The
     tables by stamp only grow, and its compile filled them under the
     stamps it made, which no unit names again: its names are loaded after
     them (load, base) -- so what it bound there is taken out, which in a
     session that compiles declaration after declaration (the REPL) would
     otherwise be the type of every variable it ever compiled; and with it
     the types it made (Ty.forget), but where a unit was loaded late under
     names it keeps, whose types are of them (materialise). *)
  fun undo (s : start) =
    let
      val now = counters ()
      fun range k = (Vector.sub (#counters s, k), Vector.sub (now, k))
      val (s0, s1) = range kStamp
      val (t0, t1) = range kTycon
      fun clearSealed (r : int option ref) =
        case !r of SOME st => if st >= t0 andalso st < t1 then r := NONE else () | NONE => ()
      fun withoutRange m = IntMap.foldRange (fn (stamp, _, kept) => IntMap.remove (kept, stamp)) m (t0, t1) m
    in
      Elaborate.restore (#snapshot s); Translate.primAliases := #primAliases s; Lower.knownBefore := #knownBefore s;
      Expand.forget (); Ty.forget ();
      clearSealed T.sealedInt64; clearSealed T.sealedWord64; clearSealed T.sealedIntInf;
      StampTable.removeRange (Ty.binders, s0, s1);
      StampTable.removeRange (Ty.exnArgs, s0, s1);
      StampTable.removeRange (Ty.setAgain, s0, s1);
      StampTable.removeRange (Ty.records, s0, s1);
      StampTable.removeRange (!Expand.globalAliases, s0, s1);
      StampTable.removeRange (!Expand.primGlobals, s0, s1);
      StampTable.removeRange (!Expand.importedValues, s0, s1);
      StampTable.removeRange (!Effects.imported, s0, s1);
      StampTable.removeRange (!Workers.across, s0, s1);
      StampTable.removeRange (!Workers.functionOf, s0, s1);
      StampTable.removeRange (!Simplify.constantsBefore, s0, s1);
      StampTable.removeRange (!ToMid.importedSchemes, s0, s1);
      StampTable.removeRange (!inlineHashes, s0, s1);
      StampTable.removeRange (Env.stampOrigins, s0, s1);
      StampTable.removeRange (Ty.realizations, t0, t1);
      StampTable.removeRange (!staticTycons, t0, t1);
      Ty.pinned := withoutRange (!Ty.pinned);
      Ty.openTypes := withoutRange (!Ty.openTypes);
      Env.typeOrigins := withoutRange (!Env.typeOrigins)
    end

  (* A load that failed part of the way undone: what it entered in the
     tables by stamp, under the names it was given since at, taken out,
     and the counters back at at -- a remapped entry can fail in the middle
     of its basis, where a name of it has no path (rname) *)
  fun abandon (at : int vector) : unit =
    let
      val now = counters ()
      fun outside k s = s < Vector.sub (at, k) orelse s >= Vector.sub (now, k)
      fun dropSealed (r : int option ref) =
        case !r of SOME st => if outside kTycon st then () else r := NONE | NONE => ()
    in
      dropSealed T.sealedInt64; dropSealed T.sealedWord64; dropSealed T.sealedIntInf;
      StampTable.removeRange (Ty.binders, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (Ty.exnArgs, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (Ty.setAgain, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (Ty.records, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Expand.globalAliases, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Expand.primGlobals, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Expand.importedValues, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Expand.imported, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Elaborate.inlinedFunctions, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (Env.stampOrigins, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      MidLint.pendingBodies := List.filter (fn {name, ...} : Mid.fundef => outside kStamp name) (!MidLint.pendingBodies);
      StampTable.removeRange (!Effects.imported, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Workers.across, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Workers.functionOf, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!Simplify.constantsBefore, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!ToMid.importedSchemes, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (!inlineHashes, Vector.sub (at, kStamp), Vector.sub (now, kStamp));
      StampTable.removeRange (Ty.realizations, Vector.sub (at, kTycon), Vector.sub (now, kTycon));
      StampTable.removeRange (!staticTycons, Vector.sub (at, kTycon), Vector.sub (now, kTycon));
      Ty.datatypes := IntMap.filteri (fn (s, _) => outside kTycon s) (!Ty.datatypes);
      Ty.pinned := IntMap.filteri (fn (s, _) => outside kTycon s) (!Ty.pinned);
      Ty.openTypes := IntMap.filteri (fn (s, _) => outside kTycon s) (!Ty.openTypes);
      Env.typeOrigins := IntMap.filteri (fn (s, _) => outside kTycon s) (!Env.typeOrigins);
      Elaborate.dataCons := IntMap.filteri (fn (s, _) => outside kTycon s) (!Elaborate.dataCons);
      Translate.primAliases := IntMap.filteri (fn (s, _) => outside kStamp s) (!Translate.primAliases);
      Lower.knownBefore := IntMap.filteri (fn (s, _) => outside kStamp s) (!Lower.knownBefore);
      setCounters at
    end

  (* ---- writing ---- *)

  (* What a basis is written from that is not in the environment: the names
     of the signatures and functors the unit declared, in their order, the
     functions it declares that are copied where they are named and the
     schemes those name, a marked functor's function's body, and whether a
     kept body's hash is to be written as it was read (exportAgain) rather
     than worked out *)
  type writing = {sigs : string list, funs : string list, values : (int * Mid.fundef) list,
                  schemes : (int * (int list * Ty.ty)) list, body : int -> Mid.fundef option, again : bool}

  type enc = {w : P.writer,                            (* the layer being written *)
              a : P.writer,                            (* the ABI layer *)
              side : P.writer,                         (* the sidecar: origins, in the order they are met *)
              spans : bool ref,                        (* whether an origin was written at all *)
              hold : Env.origin -> Env.origin,         (* an origin as it is written (export) *)
              start : int vector,
              own : int StampTable.table vector,         (* per kind: a value -> its number *)
              count : int ref vector,
              queue : (int * int) list ref,            (* own names whose tables are to be written, newest first *)
              names : int StringMap.map ref,           (* the identities named, by their place in the header *)
              nnames : int ref,                        (* how many *)
              refs : int StampTable.table,               (* the same, by the unit's range of a kind (3 * base + kind) *)
              nameList : string list ref,              (* the same, newest first *)
              imports : int StampTable.table vector,     (* per kind: another unit's name -> its place in the imports *)
              nimports : int ref vector,               (* how many *)
              importList : (int * int * int) list ref vector, (* per kind, newest first: the name, its unit's place, its number *)
              records : T.tycon StampTable.table,        (* type names of other units written, by stamp *)
              targets : (loaded * string) list ref,    (* signatures of other units referred to, newest first *)
              sigUnits : int StringMap.map ref,        (* the units of those, by their place in the static layer *)
              sigUnitList : string list ref,           (* the same, newest first *)
              tycons : int StampTable.table, ntycons : int ref,
              keys : (int list * string list * int) list StampTable.table,   (* each type's key, by what it is made of (intern) *)
              nkeys : int ref,
              types : int IntMap.map ref, ntypes : int ref,    (* the types written, by their key *)
              irTypes : int StampTable.table, nirTypes : int ref,  (* and those of the IRs, by Ty.id *)
              cons : int StringMap.map ref, ncons : int ref,   (* the constructors written, by their key *)
              sibs : (int * (string * bool) list) StringMap.map ref,  (* their lists of siblings, by their datatype's
                                                                         stamp (onceBy): the place, the list first met *)
              nsibs : int ref,
              funsDone : unit StampTable.table,          (* own functors written, by their functions *)
              bodies : (int * SigMatch.sigma * T.tycon list) list ref,  (* the same with their parameters and hidden generated types, newest first *)
              sTycons : int list ref,                  (* own type names the static layer entered, newest first *)
              stampLists : (int list * int) list StampTable.table,  (* references' stamps written, by a hash: the list, its place *)
              nstampLists : int ref,
              file : string}                           (* the unit's source, as its spans name it *)

  fun ownNumber (e : enc, k, v) : int =
    let val t = Vector.sub (#own e, k)
    in
      case StampTable.find (t, v) of
        SOME i => i
      | NONE =>
          let val c = Vector.sub (#count e, k) val i = !c
          in StampTable.insert (t, v, i); c := i + 1; #queue e := (k, v) :: !(#queue e); i end
    end

  fun unitRef (e : enc, identity : string) : int =
    case StringMap.find (!(#names e), identity) of
      SOME i => i
    | NONE =>
        let val i = !(#nnames e)
        in #names e := StringMap.insert (!(#names e), identity, i); #nnames e := i + 1; #nameList e := identity :: !(#nameList e); i end

  (* another unit's name: its place among the unit's imports, of its kind *)
  fun importOf (e : enc, k : int, v : int) : int =
    case StampTable.find (Vector.sub (#imports e, k), v) of
      SOME i => i
    | NONE =>
        case rangeOf (k, v) of
          SOME (b, u) =>
            (* the unit's place by its range, not by its identity's text,
               which a name of another unit would look up each time *)
            let
              val r = case StampTable.find (#refs e, 3 * b + k) of
                        SOME r => r
                      | NONE => let val r = unitRef (e, #identity u) in StampTable.insert (#refs e, 3 * b + k, r); r end
              val n = Vector.sub (#nimports e, k)
              val i = !n
              val l = Vector.sub (#importList e, k)
            in StampTable.insert (Vector.sub (#imports e, k), v, i); n := i + 1; l := (v, r, v - b) :: !l; i end
        | NONE => bug ("a name of no unit: kind " ^ Int.toString k ^ ", " ^ Int.toString v)

  fun nameTo (w : P.writer, e : enc, k : int, v : int) : unit =
    if v < Vector.sub (!builtin, k) then (P.byte (w, 0); P.int (w, v))
    else if v >= Vector.sub (#start e, k) then (P.byte (w, 1); P.nat (w, ownNumber (e, k, v)))
    else (P.byte (w, 2); P.nat (w, importOf (e, k, v)))

  fun name (e : enc, k : int, v : int) : unit = nameTo (#w e, e, k, v)

  (* a unit whose signature the static layer refers to, by its place among
     those: the header's list of units is in the order both layers met them,
     which a compile and an analysis meet otherwise *)
  fun sigUnit (e : enc, identity : string) : int =
    case StringMap.find (!(#sigUnits e), identity) of
      SOME i => i
    | NONE =>
        let val i = StringMap.size (!(#sigUnits e))
        in ignore (unitRef (e, identity)); #sigUnits e := StringMap.insert (!(#sigUnits e), identity, i);
           #sigUnitList e := identity :: !(#sigUnitList e); i end

  fun tycon (e : enc, c : T.tycon) : unit =
    let val w = #w e
    in
      case StampTable.find (#tycons e, #stamp c) of
        SOME i => (P.byte (w, 1); P.nat (w, i))
      | NONE =>
          (StampTable.insert (#tycons e, #stamp c, !(#ntycons e)); #ntycons e := !(#ntycons e) + 1;
           if #stamp c < Vector.sub (#start e, kTycon) then StampTable.insert (#records e, #stamp c, c) else ();
           P.byte (w, 0); name (e, kTycon, #stamp c); P.string (w, #name c); P.nat (w, #arity c); P.bool (w, #eq c))
    end

  fun tkind (e : enc, k : T.kind) : unit =
    let val w = #w e
    in
      case k of
        T.KPlain => P.byte (w, 0)
      | T.KRigid s => (P.byte (w, 1); P.string (w, s))
      | T.KOverload ss => (P.byte (w, 2); P.list P.string (w, ss))
      | T.KFlex _ => bug "a flexible record in a unit's basis"
    end

  (* A type is written once: after that, as the number of the first time
     (byte 4), which the reader takes for the same object. A basis names
     the same types over and over -- every value's in its environment and
     again in Ty.binders, the types of a signature's specifications -- and
     written whole each time, they were read as that many copies: a unit
     of MLton's whose signature took 3.7 MB elaborated took 15.7 MB read
     back (docs/plans/build-cache-issues.md, issue 14). The key is the
     type's structure, its names by stamp. *)
  (* A type and its parts, each with its key: a number for what it is made
     of, the same for two types alike in every part (intern), worked out
     once from the parts' keys, so that writing a type looks at each part
     once (it was the text of the whole part at each part, the square of
     the type's depth; functors-units, M4) *)
  datatype keyed = Keyed of int * T.ty * keyed list

  fun intern (e : enc, t : T.ty) : keyed =
    let
      (* what a part is made of: numbers (its kind, its name, its parts'
         keys) and labels, looked up by a number worked out from them *)
      fun keyOf (ints : int list, labels : string list, parts : keyed list) : keyed =
        let
          val ints = ints @ List.map (fn Keyed (k, _, _) => k) parts
          val h = List.foldl (fn (x, h) => (h * 31 + x mod 1000003) mod 1000003) (List.length labels) ints
          val bucket = getOpt (StampTable.find (#keys e, h), [])
          val k = case List.find (fn (is, ls, _) => is = ints andalso ls = labels) bucket of
                    SOME (_, _, k) => k
                  | NONE => let val k = !(#nkeys e)
                            in StampTable.insert (#keys e, h, (ints, labels, k) :: bucket); #nkeys e := k + 1; k end
        in Keyed (k, t, parts) end
    in
      case T.prune t of
        T.TVar (ref (T.Unbound {id, ...})) => keyOf ([0, id], [], [])
      | T.TVar _ => bug "a type pruned to a bound variable"
      | T.TCon (c, args) => keyOf ([1, #stamp c], [], List.map (fn a => intern (e, a)) args)
      | T.TRecord fs => keyOf ([2], List.map #1 fs, List.map (fn (_, a) => intern (e, a)) fs)
      | T.TArrow (a, b) => keyOf ([3], [], [intern (e, a), intern (e, b)])
    end

  fun ty (e : enc, t : T.ty) : unit = keyedTy (e, intern (e, t))
  and keyedTy (e : enc, Keyed (k, t, parts)) : unit =
    let val w = #w e
    in
      case IntMap.find (!(#types e), k) of
        SOME i => (P.byte (w, 4); P.nat (w, i))
      | NONE =>
          ((case (T.prune t, parts) of
              (T.TVar (ref (T.Unbound {id, level, kind, eq})), _) =>
                (P.byte (w, 0); name (e, kTvar, id); P.nat (w, if level = T.genericLevel then 0 else level + 1);
                 tkind (e, kind); P.bool (w, eq))
            | (T.TVar _, _) => bug "a type pruned to a bound variable"
            | (T.TCon (c, _), _) => (P.byte (w, 1); tycon (e, c); P.list (fn (_, a) => keyedTy (e, a)) (w, parts))
            | (T.TRecord fs, _) =>
                (P.byte (w, 2); P.list (fn (_, ((l, _), a)) => (P.string (w, l); keyedTy (e, a))) (w, ListPair.zip (fs, parts)))
            | (T.TArrow _, [a, b]) => (P.byte (w, 3); keyedTy (e, a); keyedTy (e, b))
            | (T.TArrow _, _) => bug "an arrow of other than two parts");
           (* numbered when it is written whole, as the reader numbers it *)
           #types e := IntMap.insert (!(#types e), k, !(#ntypes e));
           #ntypes e := !(#ntypes e) + 1)
    end

  (* A constructor's information is written once, and so is its list of
     siblings -- every constructor of its datatype, which each of them has:
     written whole for each, a datatype of n constructors took n * n in the
     basis and as many lists read back (MLton's DotColor, 7 MB; issue 14) *)
  fun once (table : int StringMap.map ref, count : int ref, w : P.writer, key : string, write : unit -> unit) : unit =
    case StringMap.find (!table, key) of
      SOME i => (P.byte (w, 1); P.nat (w, i))
    | NONE => (P.byte (w, 0); write (); table := StringMap.insert (!table, key, !count); count := !count + 1)

  (* whether the writing checks what onceBy rests on, at --lint=2 (set where
     a unit's writing begins) *)
  val checkSharing = ref false
  val () = CompilerState.cellRoot ("UnitBasis.checkSharing", checkSharing)
  (* A value written once, found by a key that other fields make: a
     constructor's list of siblings by its datatype's stamp, so that the key
     is not as long as the datatype (big-adts D6 C). It rests on one stamp
     having one list of siblings (Ast.coninfo); at --lint=2 each value found
     so is held to the one first written under its key, which the
     elaborator's sharing of one list makes a comparison of one object *)
  fun onceBy (table : (int * ''a) StringMap.map ref, count : int ref, w : P.writer, key : string, x : ''a, write : unit -> unit)
      : unit =
    case StringMap.find (!table, key) of
      SOME (i, first) =>
        (if !checkSharing andalso x <> first
         then raise Error.Bug ("lint after unit-export: internal compiler error: two lists of siblings under the stamp "
                               ^ key ^ " (Ast.coninfo: one stamp, one list)")
         else ();
         P.byte (w, 1); P.nat (w, i))
    | NONE => (P.byte (w, 0); write (); table := StringMap.insert (!table, key, (!count, x)); count := !count + 1)

  (* a type function; the types of the IRs (Ty); a constructor's
     information, its key a shared one is kept by; an exception's; a value's
     status; a type's (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): writers of values and types ---- *)
  fun tyfcn (e : enc, v : T.tyfcn) : unit =
    case v of
      T.TName c' => (P.byte (#w e, 0); tycon (e, c'))
    | T.TAbbrev (ids', t') =>
        (P.byte (#w e, 1);
         P.list (fn (_, x_1) => nameTo (#w e, e, kTvar, x_1)) (#w e, ids');
         ty (e, t'))

  and irTy (e : enc, v : Ty.ty) : unit =
    case StampTable.find (#irTypes e, Ty.id v) of
      SOME k => (P.byte (#w e, 8); P.nat (#w e, k))
    | NONE =>
      ((case Ty.view v of
      Ty.Gen i' => (P.byte (#w e, 0); nameTo (#w e, e, kTvar, i'))
    | Ty.Var i' => (P.byte (#w e, 1); nameTo (#w e, e, kTvar, i'))
    | Ty.Con (s', n', args') =>
        (P.byte (#w e, 2);
         nameTo (#w e, e, kTycon, s');
         P.string (#w e, n');
         P.list (fn (_, x_1) => irTy (e, x_1)) (#w e, args'))
    | Ty.Tuple ts' => (P.byte (#w e, 3); P.list (fn (_, x_2) => irTy (e, x_2)) (#w e, ts'))
    | Ty.Arrow (a', b') => (P.byte (#w e, 4); irTy (e, a'); irTy (e, b'))
    | Ty.ExnCon => P.byte (#w e, 5)
    | Ty.App (h', args') =>
        (P.byte (#w e, 6);
         irTy (e, h');
         P.list (fn (_, x_3) => irTy (e, x_3)) (#w e, args'))
    | Ty.Forall (vs', b') =>
        (P.byte (#w e, 7);
         P.list (fn (_, x_4) => nameTo (#w e, e, kTvar, x_4)) (#w e, vs');
         irTy (e, b')));
       StampTable.insert (#irTypes e, Ty.id v, !(#nirTypes e)); #nirTypes e := !(#nirTypes e) + 1)

  and coninfo (e : enc, v : Ast.coninfo) : unit =
    case v of
      {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'} =>
        (P.string (#w e, name');
         P.nat (#w e, tag');
         P.bool (#w e, hasArg');
         P.nat (#w e, ncons');
         P.bool (#w e, isRef');
         nameTo (#w e, e, kTycon, stamp');
         onceBy (#sibs e, #nsibs e, #w e, Int.toString stamp', siblings', fn () => P.list (fn (_, x_1) => (case x_1 of (x_2, x_3) => (P.string (#w e, x_2); P.bool (#w e, x_3)))) (#w e, siblings')))

  and keyConinfo (v : Ast.coninfo) : string =
    case v of
      {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'} =>
        String.concat
         [Int.toString (size name') ^ ":" ^ name',
          Int.toString tag' ^ ";",
          (if hasArg' then "+" else "-"),
          Int.toString ncons' ^ ";",
          (if isRef' then "+" else "-"),
          Int.toString stamp' ^ ";",
          (Int.toString stamp' ^ ";")]

  and exninfo (e : enc, v : Ast.exninfo) : unit =
    case v of
      {name = name', hasArg = hasArg', stamp = stamp', isGlobal = isGlobal', builtin = builtin'} =>
        (P.string (#w e, name');
         P.bool (#w e, hasArg');
         nameTo (#a e, e, kStamp, stamp');
         P.bool (#a e, isGlobal');
         P.option (fn (_, x_1) => P.int (#a e, x_1)) (#a e, builtin'))

  and valstatus (e : enc, v : Env.valstatus) : unit =
    case v of
      Env.Val {scheme = scheme', stamp = stamp', global = global'} =>
        (P.byte (#w e, 0);
         ty (e, scheme');
         nameTo (#a e, e, kStamp, stamp');
         P.bool (#a e, global'))
    | Env.Con {scheme = scheme', info = info'} =>
        (P.byte (#w e, 1);
         ty (e, scheme');
         once (#cons e, #ncons e, #w e, keyConinfo info', fn () => coninfo (e, info')))
    | Env.Exn {ty = ty', info = info'} => (P.byte (#w e, 2); ty (e, ty'); exninfo (e, info'))
    | Env.Prim {scheme = scheme', name = name'} => (P.byte (#w e, 3); ty (e, scheme'); P.string (#w e, name'))
    | Env.ConAsVal {scheme = scheme', info = info'} =>
        (P.byte (#w e, 4);
         ty (e, scheme');
         once (#cons e, #ncons e, #w e, keyConinfo info', fn () => coninfo (e, info')))
    | Env.ExnAsVal {ty = ty', info = info'} => (P.byte (#w e, 5); ty (e, ty'); exninfo (e, info'))

  and tystatus (e : enc, v : Env.tystatus) : unit =
    case v of
      Env.TyStr {fcn = fcn', cons = cons'} =>
        (tyfcn (e, fcn');
         P.list (fn (_, x_1) => (case x_1 of (x_2, x_3) => (P.string (#w e, x_2); valstatus (e, x_3)))) (#w e, cons'))
  (* ---- end of writers of values and types ---- *)

  (* an origin, into the sidecar; a fixity directive *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): writers of origins ---- *)
  fun writeOrigin' (w : P.writer, v : Env.origin) : unit =
    case v of
      Env.Unknown => P.byte (w, 0)
    | Env.Named {unit = unit', kind = kind', name = name', span = span'} =>
        (P.byte (w, 1);
         P.string (w, unit');
         P.string (w, kind');
         P.string (w, name');
         writeSpan (w, span'))
    | Env.Constrained (actual', spec') => (P.byte (w, 2); writeOrigin' (w, actual'); writeOrigin' (w, spec'))
    | Env.Held {unit = unit', key = key', last = last'} =>
        (P.byte (w, 3);
         P.string (w, unit');
         P.string (w, key');
         writeOrigin' (w, last'))

  and writeSpan (w : P.writer, v : Source.span) : unit =
    case v of
      {file = file', start = start', stop = stop'} =>
        (P.string (w, file');
         P.nat (w, start');
         P.nat (w, stop'))

  and writeFixity (w : P.writer, v : Fixity.fixity) : unit =
    case v of
      Fixity.Nonfix => P.byte (w, 0)
    | Fixity.Infix p' => (P.byte (w, 1); P.nat (w, p'))
    | Fixity.Infixr p' => (P.byte (w, 2); P.nat (w, p'))
  (* ---- end of writers of origins ---- *)
  (* A place in the unit's own source is written with no file, "\000", and
     read as where its source is now (ownOrigin): most of a sidecar's bytes
     were the one path again *)
  fun ownFile (file : string) (origin : Env.origin) : Env.origin =
    case origin of
      Env.Named {unit, kind, name, span = {file = f, start, stop}} =>
        if f = file andalso file <> "" then Env.Named {unit = unit, kind = kind, name = name, span = {file = "\000", start = start, stop = stop}}
        else origin
    | Env.Constrained (a, b) => Env.Constrained (ownFile file a, ownFile file b)
    | Env.Held {unit, key, last} => Env.Held {unit = unit, key = key, last = ownFile file last}
    | Env.Unknown => origin
  fun writeOrigin (e : enc, origin) =
    (case origin of Env.Unknown => () | _ => #spans e := true; writeOrigin' (#side e, ownFile (#file e) (#hold e origin)))

  (* ---- environments by reference (functors-units M11, part 2) ----

     A signature or a functor's summary was written whole, nested
     signatures and all: MLton's bases were 222 MB, 98% of it environments
     written before (E12). In the signatures and functors of a basis
     (refsOK), an environment that is a structure of a signature, renamed,
     is written as a reference to it: the signature by its unit (this one,
     one of those its header names) and its name, the path in it, and the
     renaming -- the image of each of the structure's own type names, in the
     order of their first occurrence in it, and its values' stamps and
     whether they are global, each list a byte where it is the structure's
     own, and its origins in the sidecar, which no renaming says. The
     structure is found as a fingerprint's reference finds one
     (candidateAt: the path its first value's stamp has in the unit that
     declared the signature), or by its first value's stamp among this
     unit's signatures written before (ownPaths); a functor's result, whose
     values are the summary's placeholders, among the structures its
     parameter was written as references to, by the names of their entries.
     renaming checks that reading the structure's names again makes the
     environment; where it does not, the environment is written whole, as
     before. A reference into a unit loaded in the place of the one the
     basis was written against (remapping) names that unit's signature, and
     the renaming's names are read by their paths as every other name of it
     is: an entry is taken where its usages hold, and the structure is in
     what one of them names -- the signature, or a signature or functor
     whose fingerprint holds it -- so it is the same there but for those
     names. *)
  datatype target = Here | Earlier of loaded
  val refsOK = ref false
  val () = CompilerState.cellRoot ("UnitBasis.refsOK", refsOK)
  (* this unit's signatures written so far, and the path each of their own
     values' stamps first has in them *)
  val ownSigs : SigMatch.sigma StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.ownSigs", ownSigs)
  val ownPaths : (string * string list) StampTable.table ref = ref (StampTable.table 64)
  val () = CompilerState.refRoot ("UnitBasis.ownPaths", ownPaths, StampTable.copy)
  val ownLocals : int IntMap.map StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.ownLocals", ownLocals)
  fun ownLocalsOf (n : string, sg : SigMatch.sigma) : int IntMap.map =
    case StringMap.find (!ownLocals, n) of
      SOME m => m
    | NONE => let val m = localsOf (#bound sg) in ownLocals := StringMap.insert (!ownLocals, n, m); m end
  (* a functor's parameter being written, or its result; and the structures
     its parameter was written as references to, and theirs, by the names
     of their entries *)
  val inParamB = ref false
  val () = CompilerState.cellRoot ("UnitBasis.inParamB", inParamB)
  val inResultB = ref false
  val () = CompilerState.cellRoot ("UnitBasis.inResultB", inResultB)
  val paramTargets : (target * string * string list * int IntMap.map * Env.env) list StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.paramTargets", paramTargets)

  fun noteOwnSig (e : enc, n : string, sg : SigMatch.sigma) : unit =
    let
      val start = Vector.sub (#start e, kStamp)
      fun walk (path : string list, Env.Env {vals, strs, ...}) =
        (StringMap.app (fn v => case valueStamp v of
                                  SOME st => if st >= start andalso not (isSome (StampTable.find (!ownPaths, st)))
                                             then StampTable.insert (!ownPaths, st, (n, List.rev path)) else ()
                                | NONE => ()) vals;
         StringMap.appi (fn (m, c) => walk (m :: path, c)) strs)
    in ownSigs := StringMap.insert (!ownSigs, n, sg); walk ([], #env sg) end

  fun noteParamTarget (x as (tg, n, path, cl, c) : target * string * string list * int IntMap.map * Env.env) : unit =
    let
      val k = namesKey c
      val l = getOpt (StringMap.find (!paramTargets, k), [])
    in
      paramTargets := StringMap.insert (!paramTargets, k, l @ [x]);
      StringMap.appi (fn (m, sub) => noteParamTarget (tg, n, path @ [m], cl, sub)) (Env.strs c)
    end

  (* the structure en may be written as a reference to *)
  fun basisCandidate (e : enc, en : Env.env) : (target * string * string list * int IntMap.map * Env.env) option =
    case firstStamp en of
      NONE => NONE
    | SOME (q, st) =>
        if st >= Vector.sub (#start e, kStamp) then
          (case StampTable.find (!ownPaths, st) of
             SOME (n, strPath) =>
               (case (stripPath (q, strPath), StringMap.find (!ownSigs, n)) of
                  (SOME cpath, SOME sg) =>
                    Option.map (fn c => (Here, n, cpath, ownLocalsOf (n, sg), c)) (Env.findStr' (#env sg, cpath))
                | _ => NONE)
           | NONE => NONE)
        else
          Option.map (fn (u, n, sg, cpath, c) => (Earlier u, n, cpath, sigLocalsOf (#identity u ^ "\000" ^ n, sg), c))
                     (candidateAt (q, st))

  fun basisReference (e : enc, en : Env.env)
      : (target * string * string list * int list * renaming * Env.env) option =
    let
      fun check (tg, n, path, cl, c) =
        let
          val order = case tg of
                        Here => localOrder (cl, c)
                      | Earlier u => orderOf (#identity u ^ "\000" ^ n ^ "\000" ^ String.concatWith "." path, cl, c)
          val m = renaming (cl, c, en)
        in if List.all (fn st => IntMap.member (#phi m, st)) order then SOME (tg, n, path, order, m, c) else NONE end
        handle NoMatch => NONE
    in
      case basisCandidate (e, en) of
        SOME x => (case check x of
                     SOME r => (if !inParamB then noteParamTarget x else (); SOME r)
                   | NONE => NONE)
      | NONE =>
          if not (!inResultB) then NONE
          else
            let
              fun try [] = NONE
                | try (x :: rest) = (case check x of SOME r => SOME r | NONE => try rest)
            in try (getOpt (StringMap.find (!paramTargets, namesKey en), [])) end
    end

  (* A reference's names, as runs of numbers one after another: the values of a
     structure met for the first time are numbered in the order they are
     written, and a reference names thousands of them in MLton's functors,
     which took more than half of its bases one at a time *)
  fun nameRuns (a : P.writer, e : enc, k : int, names : int list) : unit =
    let
      fun place v =
        if v < Vector.sub (!builtin, k) then (0, v)
        else if v >= Vector.sub (#start e, k) then (1, ownNumber (e, k, v))
        else (2, importOf (e, k, v))
      fun runs ([], acc) = List.rev acc
        | runs (v :: rest, acc) =
            let
              val (t, n) = place v
              fun go (m, []) = (m, [])
                | go (m, l as x :: xs) =
                    let val (t', n') = place x
                    in if t' = t andalso n' = n + m then go (m + 1, xs) else (m, l) end
              val (m, left) = go (1, rest)
            in runs (left, (t, n, m) :: acc) end
    in P.list (fn (a, (t, n, m)) => (P.byte (a, t); P.int (a, n); P.nat (a, m))) (a, runs (names, [])) end

  (* A reference's stamps that are not its structure's: an earlier
     reference's of the unit by its place among those, 2 and the place, or 1
     and the runs. MLton's functors refer to the same structures over and
     over: of 9.25 million stamps in 9,616 such lists, 1.80 million are in
     lists the unit has not written before *)
  fun stampList (e : enc, stamps : int list) : unit =
    let
      val a = #a e
      val h = List.foldl (fn (x, h) => (h * 31 + x mod 1000003) mod 1000003) (List.length stamps) stamps
      val bucket = getOpt (StampTable.find (#stampLists e, h), [])
    in
      case List.find (fn (l, _) => l = stamps) bucket of
        SOME (_, i) => (P.byte (a, 2); P.nat (a, i))
      | NONE =>
          let val i = !(#nstampLists e)
          in
            StampTable.insert (#stampLists e, h, (stamps, i) :: bucket); #nstampLists e := i + 1;
            P.byte (a, 1); nameRuns (a, e, kStamp, stamps)
          end
    end

  (* flags, the same way *)
  fun flagRuns (a : P.writer, flags : bool list) : unit =
    let
      fun runs ([], acc) = List.rev acc
        | runs (f :: rest, acc) =
            let
              fun go (m, []) = (m, [])
                | go (m, l as x :: xs) = if x = f then go (m + 1, xs) else (m, l)
              val (m, left) = go (1, rest)
            in runs (left, (f, m) :: acc) end
    in P.list (fn (a, (f, m)) => (P.bool (a, f); P.nat (a, m))) (a, runs (flags, [])) end

  (* an environment written as a reference has its origins in the sidecar
     all the same: its own, and each of its structures' in the order of their
     names *)
  fun originTree (e : enc, Env.Env {strs, origins, ...}) : unit =
    (P.list (fn (_, (key, origin)) => (P.string (#side e, key); writeOrigin (e, origin))) (#side e, StringMap.toList origins);
     List.app (fn (_, s) => originTree (e, s)) (StringMap.toList strs))

  (* whether two environments of one shape have the same origins throughout *)
  fun sameOrigins (Env.Env {strs = s1, origins = o1, ...}, Env.Env {strs = s2, origins = o2, ...}) : bool =
    StringMap.toList o1 = StringMap.toList o2
    andalso ListPair.allEq (fn ((_, a), (_, b)) => sameOrigins (a, b)) (StringMap.toList s1, StringMap.toList s2)

  (* an environment: a byte, 0 and the environment whole, or 1 and a
     reference (above) *)
  fun env (e : enc, en : Env.env) : unit =
    let val w = #w e
    in
      case (if !refsOK then basisReference (e, en) else NONE) of
        SOME (tg, n, path, order, {phi, stamps, globals, cStamps, cGlobals}, c) =>
          (P.byte (w, 1);
           (case tg of
              Here => P.nat (w, 0)
            | Earlier u => (P.nat (w, 1 + sigUnit (e, #identity u)); #targets e := (u, n) :: !(#targets e)));
           P.string (w, n); P.list P.string (w, path);
           P.list (fn (_, st) => tyfcn (e, valOf (IntMap.find (phi, st)))) (w, order);
           if stamps = cStamps then P.byte (#a e, 0) else stampList (e, stamps);
           if globals = cGlobals then P.byte (#a e, 0) else (P.byte (#a e, 1); flagRuns (#a e, globals));
           (* its origins, where they are not those of the structure it is,
              which a signature's copies of its specifications keep *)
           if sameOrigins (c, en) then P.byte (#side e, 0) else (P.byte (#side e, 1); originTree (e, en)))
      | NONE => (P.byte (w, 0); envWhole (e, en))
    end

  (* an environment written whole: its values, types and structures in the
     order of their names, its origins in the sidecar; a signature *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): writers of environments ---- *)
  and envWhole (e : enc, v : Env.env) : unit =
    case v of
      Env.Env {vals = vals', tys = tys', strs = strs', origins = origins'} =>
        (P.list (fn (_, (n_1, x_2)) => (P.string (#w e, n_1); valstatus (e, x_2))) (#w e, StringMap.toList vals');
         P.list (fn (_, (n_3, x_4)) => (P.string (#w e, n_3); tystatus (e, x_4))) (#w e, StringMap.toList tys');
         P.list (fn (_, (n_5, x_6)) => (P.string (#w e, n_5); env (e, x_6))) (#w e, StringMap.toList strs');
         P.list (fn (_, (n_7, x_8)) => (P.string (#side e, n_7); writeOrigin (e, x_8))) (#side e, StringMap.toList origins'))

  and sigma (e : enc, v : SigMatch.sigma) : unit =
    case v of
      {bound = bound', env = env', origin = origin'} =>
        (P.list (fn (_, x_1) => tycon (e, x_1)) (#w e, bound');
         env (e, env');
         writeOrigin (e, origin'))
  (* ---- end of writers of environments ---- *)

  (* ---- when two bindings are one ---- *)

  (* the type name a constructor's scheme ends in *)
  fun resultTycon (t : T.ty) : int =
    case T.prune t of
      T.TArrow (_, r) => resultTycon r
    | T.TCon (c, _) => #stamp c
    | _ => ~1

  fun sameType (a : T.ty, b : T.ty) : bool =
    case (T.prune a, T.prune b) of
      (T.TVar r1, T.TVar r2) => r1 = r2
    | (T.TCon (c1, a1), T.TCon (c2, a2)) => #stamp c1 = #stamp c2 andalso ListPair.allEq sameType (a1, a2)
    | (T.TRecord f1, T.TRecord f2) =>
        ListPair.allEq (fn ((l1, t1), (l2, t2)) => l1 = l2 andalso sameType (t1, t2)) (f1, f2)
    | (T.TArrow (a1, b1), T.TArrow (a2, b2)) => sameType (a1, a2) andalso sameType (b1, b2)
    | _ => false

  (* two maps of the same names, each entry the same by eq *)
  fun sameMap (eq : 'a * 'a -> bool) (m1 : 'a StringMap.map, m2 : 'a StringMap.map) : bool =
    StringMap.size m1 = StringMap.size m2
    andalso StringMap.foldli (fn (n, x, ok) => ok andalso (case StringMap.find (m2, n) of
                                                             SOME y => eq (x, y)
                                                           | NONE => false)) true m1

  (* whether two bindings are one: a value its stamp, a constructor its tag
     and name and the type it makes, an exception its stamp, a primitive its
     name and type; a type its type function and its constructors; an
     environment each of its entries, and its origins (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): samenesses ---- *)
  fun sameTyfcn (x : T.tyfcn, y : T.tyfcn) : bool =
    case (x, y) of
      (T.TName c'1, T.TName c'2) => #stamp c'1 = #stamp c'2
    | (T.TAbbrev (ids'1, t'1), T.TAbbrev (ids'2, t'2)) =>
        ListPair.allEq (fn (x_1, y_2) => x_1 = y_2) (ids'1, ids'2)
         andalso sameType (t'1, t'2)
    | _ => false

  and sameConinfo (x : Ast.coninfo, y : Ast.coninfo) : bool =
    case (x, y) of
      ({name = name'1, tag = tag'1, hasArg = _, ncons = _, isRef = _, stamp = _, siblings = _}, {name = name'2, tag = tag'2, hasArg = _, ncons = _, isRef = _, stamp = _, siblings = _}) =>
        tag'1 = tag'2
         andalso name'1 = name'2

  and sameExninfo (x : Ast.exninfo, y : Ast.exninfo) : bool =
    case (x, y) of
      ({name = _, hasArg = _, stamp = stamp'1, isGlobal = _, builtin = _}, {name = _, hasArg = _, stamp = stamp'2, isGlobal = _, builtin = _}) =>
        stamp'1 = stamp'2

  and sameVal (x : Env.valstatus, y : Env.valstatus) : bool =
    case (x, y) of
      (Env.Val {scheme = _, stamp = stamp'1, global = _}, Env.Val {scheme = _, stamp = stamp'2, global = _}) =>
        stamp'1 = stamp'2
    | (Env.Con {scheme = scheme'1, info = info'1}, Env.Con {scheme = scheme'2, info = info'2}) =>
        sameConinfo (info'1, info'2)
         andalso resultTycon scheme'1 = resultTycon scheme'2
    | (Env.Exn {ty = _, info = info'1}, Env.Exn {ty = _, info = info'2}) => sameExninfo (info'1, info'2)
    | (Env.Prim {scheme = scheme'1, name = name'1}, Env.Prim {scheme = scheme'2, name = name'2}) =>
        name'1 = name'2
         andalso sameType (scheme'1, scheme'2)
    | (Env.ConAsVal {scheme = scheme'1, info = info'1}, Env.ConAsVal {scheme = scheme'2, info = info'2}) =>
        sameConinfo (info'1, info'2)
         andalso resultTycon scheme'1 = resultTycon scheme'2
    | (Env.ExnAsVal {ty = _, info = info'1}, Env.ExnAsVal {ty = _, info = info'2}) =>
        sameExninfo (info'1, info'2)
    | _ => false

  and sameTy (x : Env.tystatus, y : Env.tystatus) : bool =
    case (x, y) of
      (Env.TyStr {fcn = fcn'1, cons = cons'1}, Env.TyStr {fcn = fcn'2, cons = cons'2}) =>
        sameTyfcn (fcn'1, fcn'2)
         andalso ListPair.allEq (fn (x_1, y_2) => (case (x_1, y_2) of ((x_3, x_4), (y_5, y_6)) => x_3 = y_5 andalso sameVal (x_4, y_6))) (cons'1, cons'2)

  and sameEnv (x : Env.env, y : Env.env) : bool =
    case (x, y) of
      (Env.Env {vals = vals'1, tys = tys'1, strs = strs'1, origins = origins'1}, Env.Env {vals = vals'2, tys = tys'2, strs = strs'2, origins = origins'2}) =>
        sameMap (fn (x_1, y_2) => x_1 = y_2) (origins'1, origins'2)
         andalso sameMap (fn (x_3, y_4) => sameVal (x_3, y_4)) (vals'1, vals'2)
         andalso sameMap (fn (x_5, y_6) => sameTy (x_5, y_6)) (tys'1, tys'2)
         andalso sameMap (fn (x_7, y_8) => sameEnv (x_7, y_8)) (strs'1, strs'2)
  (* ---- end of samenesses ---- *)

  (* ---- functors ---- *)

  (* A functor of this unit's, written whole the first time and then by
     the global of its function (a functor declared again leaves the
     first in the basis of those declared between) *)
  (* A body kept for a later unit to copy has its positions by offset, and
     the line table of the copy names them by line, from the source of this
     unit (Code): what the offsets do not say, which an edit that keeps every
     offset moves. The hash of the lines and columns is kept with the body, so
     that the unit's identity, the usage "inl" and the fingerprint of the value
     (valFacts) hold them. *)
  fun linePosition (lines : P.writer) (sp : Source.span) : unit =
    case Source.lineColOf sp of
      SOME (_, line, column) => (P.nat (lines, line); P.nat (lines, column))
    | NONE => ()

  (* A body's name for a hash, not for a reader: a built-in or an earlier
     unit's by its anchor, and the unit's own by its number, which numbers it
     as a reader will find it *)
  fun nameText (e : enc, k : int, v : int) : string =
    if v >= Vector.sub (#start e, k) then "#" ^ Int.toString (ownNumber (e, k, v)) else anchor (k, v)

  (* The hash of a body kept for a later unit to copy, whose Mid is in bytes:
     that Mid, what the copies a later unit makes take of each global the
     body names, which a change of makes the body another (globalFacts), and
     the lines of its positions (linePosition). None of this is the
     basis's: no reader keeps it, so that a basis written again from what
     loading it left is the same bytes (exportAgain). *)
  fun bodyHash (e : enc, bytes : string, named : int list, lines : P.writer) : string =
    let
      val t = P.writer ()
    in
      P.string (t, bytes);
      P.list (fn (_, g) => globalFacts (t, fn g => nameText (e, kStamp, g), g)) (t, named);
      P.string (t, P.hash (P.contents lines));
      P.hash (P.contents t)
    end

  (* the bytes of w from p0 *)
  fun bytesFrom (w : P.writer, p0 : int) : string =
    CharArraySlice.vector (CharArraySlice.slice (!(#bytes w), p0, SOME (!(#used w) - p0)))

  (* A functor compiled to a function, which is its signature -- its
     parameter's, and its summary -- and the global of its function:
     nothing of its body, so that a unit whose body changed and whose
     signature did not keeps its identity. Its parameter is written where
     its structures are those its result may be written as references to,
     and its summary as a signature of no origin (funinfo) *)
  fun paramSigma (e : enc, sg : SigMatch.sigma) : unit =
    (paramTargets := StringMap.empty; inParamB := true; sigma (e, sg); inParamB := false)
  fun summarySigma (e : enc, {generated, hidden = _, result} : Elaborate.summary) : unit =
    (inResultB := true; sigma (e, {bound = generated, env = result, origin = Env.Unknown}); inResultB := false;
     paramTargets := StringMap.empty)

  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): writers of functors ---- *)
  fun funinfo (e : enc, v : Elaborate.funinfo) : unit =
    case v of
      Elaborate.FunInfo {param = param', paramSig = paramSig', summary = summary', binding = binding', code = code'} =>
        (P.option (fn (_, x_1) => P.string (#w e, x_1)) (#w e, param');
         paramSigma (e, paramSig');
         summarySigma (e, summary');
         writeOrigin (e, binding');
         nameTo (#a e, e, kStamp, code'))
  (* ---- end of writers of functors ---- *)

  fun funref (e : enc, f as Elaborate.FunInfo {code, ...}) : unit =
    let val w = #w e
    in
      if StampTable.find (#funsDone e, code) = NONE then
        (StampTable.insert (#funsDone e, code, ()); P.byte (w, 1); funcode (e, f))
      else (P.byte (w, 0); nameTo (#a e, e, kStamp, code))
    end

  (* one written whole: its body is written in the ABI layer, after the
     static layer (functorBody) *)
  and funcode (e : enc, f as Elaborate.FunInfo {paramSig, summary = {hidden, ...}, code, ...}) : unit =
    (funinfo (e, f); #bodies e := (code, paramSig, hidden) :: !(#bodies e))

  (* a copied body's hash, kept in the basis; written again as it was read
     (exportAgain) *)
  fun keepHash (e : enc, k : writing, g : int, p0 : int, named : int list, lines : P.writer) : unit =
    let
      val w = #w e
      (* the unit's own globals those are, numbered here however the hash
         comes, for a basis written again to number its names as this does *)
      val () = List.app (fn g => case StampTable.find (!Expand.globalAliases, g) of
                                   SOME h => if h >= Vector.sub (#start e, kStamp) then ignore (ownNumber (e, kStamp, h)) else ()
                                 | NONE => ()) named
      val h = case (#again k, inlineHash g) of
                (true, SOME h) => h
              | _ => bodyHash (e, bytesFrom (w, p0), named, lines)
    in P.string (w, h); StampTable.insert (!inlineHashes, g, h) end

  (* in the ABI layer, for each functor written: where it is marked to be
     inlined, its function's Mid, its globals and type names named as the basis
     names them, which makes every one a name a later unit may name; its
     parameter's open datatypes; and the hash of it all *)
  fun functorBody (e : enc, k : writing) (code : int, paramSig : SigMatch.sigma, hidden : T.tycon list) : unit =
    (P.list (fn (_, c) => tycon (e, c)) (#w e, hidden);
     P.option (fn (w, f) =>
                let
                  val p0 = !(#used w)
                  val named : int list ref = ref []
                  val seen : unit StampTable.table = StampTable.table 64
                  fun global s =
                    (if isSome (StampTable.find (seen, s)) then () else (StampTable.insert (seen, s, ()); named := s :: !named);
                     name (e, kStamp, s))
                  val lines = P.writer ()
                in
                  (* a position in the unit's own source by nothing but
                     that, which a unit taken from the cache names where
                     the source is then, as its code's (relocate): not by
                     the path the compile was given it by *)
                  MidCodec.write (w, {stamp = global, tycon = fn c => name (e, kTycon, c),
                                      tvar = fn v => name (e, kTvar, v),
                                      file = fn f => P.option P.string (w, if f = #file e then NONE else SOME (Source.pathOf f)),
                                      offset = fn n => P.nat (w, n), position = linePosition lines}) f;
                  P.list (fn (_, c) => name (e, kTycon, c))
                         (w, List.filter Ty.isOpen (List.map #stamp (#bound paramSig)));
                  keepHash (e, k, code, p0, List.rev (!named), lines)
                end)
             (#w e, #body k code))

  (* A position's file, in a function a later unit copies: the unit's own by
     nothing, another unit's source (a functor's whose copy the function is)
     by that unit's name, which the reader makes where its source is then, so
     that the bytes do not depend on the path a compile was given a source by
     (S61) *)
  fun fileName (e : enc) (f : string) : string option =
    if f = #file e then NONE
    else case List.find (fn (l : loaded) => #file l = f) (!units) of
           SOME l => SOME ("\001" ^ #name l)
         | NONE => SOME (Source.pathOf f)

  (* A function a later unit copies (Expand.keepValues; functors-units M10):
     its global, and its Mid as a marked functor's function is written, but
     that its offsets are from the first in each source, which goes to
     offsets, the last first: they are written with what the basis's bytes and
     the unit's identity leave out (write), so that text put above a function
     moves neither, but by its lines (valueHashes), and no client is compiled
     again nor its entry loaded against another unit *)
  fun inlineValue (e : enc, offsets : int list ref) (s : int, f : Mid.fundef) : unit =
    let
      val w = #w e
      val here = ref ""
      val firsts : int StringMap.map ref = ref StringMap.empty
      fun offset n =
        case StringMap.find (!firsts, !here) of
          SOME first => P.int (w, n - first)
        | NONE => (firsts := StringMap.insert (!firsts, !here, n); offsets := n :: !offsets; P.int (w, 0))
    in
      name (e, kStamp, s);
      MidCodec.write (w, {stamp = fn g => name (e, kStamp, g), tycon = fn c => name (e, kTycon, c),
                          tvar = fn v => name (e, kTvar, v), file = fn f => (here := f; P.option P.string (w, fileName e f)),
                          offset = offset, position = fn _ => ()}) f
    end

  (* The hash of each function a later unit copies, which the value's
     fingerprint holds (valFacts): of what a copy of it is, and of nothing
     that an edit elsewhere in the source moves, a name's number or an
     offset, so that such an edit compiles no client of it again.
     * its Mid: a name of another unit's by its anchor, one of the unit's own
       by the path that reaches it (pathOf) or, where none does, by its place
       among the body's, a type variable by its place, and a position by its
       line and column, which the copy's line table holds;
     * of each global it names, what a client reads of it, as of a functor's
       body (globalFacts);
     * of each type it names, what defines it: another unit's by its
       fingerprint, a datatype of the unit's own by its constructors and its
       layout, and those of the datatypes it names, which decide what code
       the copy is where the function's scheme does not name it;
     * and the same of each function of the unit it calls that is kept too,
       and of those that one calls, since the copy copies them. *)
  fun valueHashes (e : enc, pathOf : int * int -> string option, values : (int * Mid.fundef) list,
                   schemes : (int * Mid.scheme) list) : string list =
    let
      val () = scratch := StampTable.table 16
      val typed : Mid.scheme StampTable.table = StampTable.table 16
      val () = List.app (fn (g, s) => StampTable.insert (typed, g, s)) schemes
      fun own (k, v) = v >= Vector.sub (#start e, k)
      (* a writer of Mid and of types with names so, and the globals and the
         type names it met, the last first *)
      fun canonical (t : P.writer) =
        let
          (* of each kind, the names met and their places *)
          val places : (int StampTable.table * int ref) vector = Vector.tabulate (3, fn _ => (StampTable.table 16, ref 0))
          fun place (k, v) =
            let val (seen, n) = Vector.sub (places, k)
            in
              case StampTable.find (seen, v) of
                SOME i => (i, false)
              | NONE => (n := !n + 1; StampTable.insert (seen, v, !n - 1); (!n - 1, true))
            end
          fun text (k, v) =
            if not (own (k, v)) then anchor (k, v)
            else case pathOf (k, v) of
                   SOME p => ":" ^ p
                 | NONE => "#" ^ Int.toString (#1 (place (k, v)))
          val globals : int list ref = ref []
          val tycons : int list ref = ref []
          fun note (k, l) v = (if #2 (place (k, v)) then l := v :: !l else (); P.string (t, text (k, v)))
          val hooks : MidCodec.namer =
            {stamp = note (kStamp, globals), tycon = note (kTycon, tycons),
             tvar = fn v => P.nat (t, #1 (place (kTvar, v))),
             file = fn f => P.option P.string (t, fileName e f),
             (* its line and column in place of its offsets, but where its
                source is not there to say them *)
             offset = fn _ => (),
             position = fn sp =>
                          (case Source.lineColOf sp of SOME _ => linePosition t sp | NONE => P.nat (t, #start sp);
                           P.nat (t, #stop sp - #start sp))}
        in {hooks = hooks, text = text, globals = globals, tycons = tycons} end
      (* what defines a datatype of the unit's own, and the type names it
         names *)
      val defined : (string * int list) StampTable.table = StampTable.table 16
      fun definitionOf (c : int) : string * int list =
        case StampTable.find (defined, c) of
          SOME d => d
        | NONE =>
            let
              val t = P.writer ()
              val {hooks, tycons, ...} = canonical t
              val () =
                P.option (fn (_, {params, cons, ...} : Ty.datatypeInfo) =>
                            (List.app (#tvar hooks) params;
                             P.nat (t, Vector.length cons);
                             Vector.app (fn (n, a) => (P.string (t, n);
                                                       P.option (fn (_, a) => MidCodec.writeType (t, hooks) (Ty.argOf a)) (t, a))) cons))
                         (t, IntMap.find (!Ty.datatypes, c))
              val () = P.option (P.list (fn (w, (g, n)) => (P.nat (w, g); P.option P.nat (w, n)))) (t, IntMap.find (!Ty.pinned, c))
              val d = (P.hash (P.contents t), List.rev (!tycons))
            in StampTable.insert (defined, c, d); d end
      (* the kept function of the unit's own a global is, itself or through
         the globals that are others *)
      val kept : unit StampTable.table = StampTable.table 64
      val () = List.app (fn (s, _) => StampTable.insert (kept, s, ())) values
      fun keptOf (g, n) =
        if isSome (StampTable.find (kept, g)) then SOME g
        else case StampTable.find (!Expand.globalAliases, g) of
               SOME h => if n > 16 orelse not (own (kStamp, h)) then NONE else keptOf (h, n + 1)
             | NONE => NONE
      (* of each, the hash of all but the kept functions it calls, and those *)
      val alone : (string * int list) StampTable.table = StampTable.table 64
      fun one (s, f) =
        let
          val t = P.writer ()
          val {hooks, text, globals, tycons} = canonical t
          val () = MidCodec.write (t, hooks) f
          val named = List.rev (!globals)
          val () =
            List.app (fn g =>
                        (globalFacts (t, fn g => text (kStamp, g), g);
                         (* the type of one that no path reaches, which no
                            usage holds (of one kept too, its hash) *)
                         if own (kStamp, g) andalso not (isSome (pathOf (kStamp, g))) then
                           P.option (fn (_, (vs, u)) => (List.app (#tvar hooks) vs; MidCodec.writeType (t, hooks) u))
                                    (t, case StampTable.find (typed, g) of
                                          SOME s => SOME s
                                        | NONE => SOME (ToMid.globalScheme g) handle Error.Bug _ => NONE)
                         else ())) named
          (* the type names, each datatype of the unit's own with those it
             names in turn *)
          val seen : unit StampTable.table = StampTable.table 16
          fun types [] = ()
            | types (c :: rest) =
                if isSome (StampTable.find (seen, c)) then types rest
                else
                  (StampTable.insert (seen, c, ());
                   if own (kTycon, c) then
                     let val (h, more) = definitionOf c in P.string (t, h); types (more @ rest) end
                   else
                     (P.string (t, case StampTable.find (#records e, c) of
                                     SOME r => fpTycon (IntMap.empty, r)
                                   | NONE => fpStampOnly c);
                      types rest))
          val () = types (List.rev (!tycons))
        in StampTable.insert (alone, s, (P.hash (P.contents t), List.mapPartial (fn g => keptOf (g, 0)) named)) end
      val () = List.app one values
      (* and with those *)
      fun whole (s, _) =
        let
          val t = P.writer ()
          val seen : unit StampTable.table = StampTable.table 16
          fun go [] = ()
            | go (g :: rest) =
                if isSome (StampTable.find (seen, g)) then go rest
                else
                  let val (h, calls) = valOf (StampTable.find (alone, g))
                  in StampTable.insert (seen, g, ()); P.string (t, h); go (calls @ rest) end
        in go [s]; P.hash (P.contents t) end
    in List.map whole values end

  (* ---- overloading ---- *)

  (* an overloading, its operators and its literal in the ABI layer
     (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): writers of overloading ---- *)
  fun impl (e : enc, v : Overload.impl) : unit =
    case v of
      Overload.Prim p' => (P.byte (#a e, 0); P.string (#a e, p'))
    | Overload.Global g' => (P.byte (#a e, 1); nameTo (#a e, e, kStamp, g'))

  and literal (e : enc, v : Overload.literal) : unit =
    case v of
      Overload.Bits b' => (P.byte (#a e, 0); P.int (#a e, b'))
    | Overload.Via g' => (P.byte (#a e, 1); nameTo (#a e, e, kStamp, g'))

  and overloadEntry (e : enc, v : Overload.entry) : unit =
    case v of
      {kind = kind', ops = ops', literal = literal'} =>
        (P.string (#w e, kind');
         P.list (fn (_, (n_1, x_2)) => (P.string (#w e, n_1); impl (e, x_2))) (#w e, StringMap.toList ops');
         literal (e, literal'))
  (* ---- end of writers of overloading ---- *)

  fun overload (e : enc, (s, x : Overload.entry)) : unit = (name (e, kTycon, s); overloadEntry (e, x))

  (* ---- the tables, for each own name as the writing met it ---- *)

  (* of a type name, what the static layer says: its constructors, how they
     lie (layoutOf), and in the sidecar where it was declared *)
  fun staticTycon (e : enc, v : int) : unit =
    let
      val w = #w e
      val cs = IntMap.find (!Elaborate.dataCons, v)
    in
      P.option (P.list (fn (w, (n, s)) => (P.string (w, n); valstatus (e, s)))) (w, cs);
      P.option (fn (w, l) => P.list (fn (w, (t, n)) => (P.nat (w, t); P.option P.nat (w, n))) (w, l))
               (w, Option.map (fn l => layoutOf (v, l)) cs);
      writeOrigin (e, getOpt (IntMap.find (!Env.typeOrigins, v), Env.Unknown))
    end

  (* and what the ABI layer says of it *)
  fun abiTycon (e : enc, v : int) : unit =
    let val w = #w e
    in
      (* the constructors, each with its tag, in the order of their tags:
         the bytes of the list Ty kept before it kept them by tag (big-adts
         D3 B), so that a unit file is what it was *)
      P.option (fn (w, {params, cons, ...} : Ty.datatypeInfo) =>
                  (P.list (fn (_, i) => name (e, kTvar, i)) (w, params);
                   P.nat (w, Vector.length cons);
                   Vector.appi (fn (tag, (n, a)) =>
                                  (P.nat (w, tag); P.string (w, n);
                                   P.option (fn (w, arg) =>
                                               case arg of
                                                 Ty.FromElab t => (P.byte (w, 0); ty (e, t))
                                               | Ty.Direct t => (P.byte (w, 1); irTy (e, t))) (w, a)))
                               cons))
               (w, IntMap.find (!Ty.datatypes, v));
      P.option (fn (_, f) => tyfcn (e, f)) (w, StampTable.find (Ty.realizations, v));
      (* the layout a body gave an instance of its datatype (Ty.pinned) *)
      P.option (P.list (fn (w, (t, n)) => (P.nat (w, t); P.option P.nat (w, n)))) (w, IntMap.find (!Ty.pinned, v))
    end

  (* the static layer's table: each own type name as the writing met it, the
     queue oldest first until writing an entry adds no name. The queue's
     values wait for the ABI layer *)
  fun staticTables (e : enc) : unit =
    let
      val w = #w e
      fun drain () =
        let val (ts, others) = List.partition (fn (k, _) => k = kTycon) (!(#queue e))
        in
          case List.rev ts of
            [] => ()
          | items =>
              (#queue e := others;
               List.app (fn (_, v) => (#sTycons e := v :: !(#sTycons e); P.byte (w, 1); P.nat (w, ownNumber (e, kTycon, v));
                                       staticTycon (e, v))) items;
               drain ())
        end
    in drain (); P.byte (w, 0) end

  (* how a function's worker takes its arguments (Workers.taking) *)
  fun workerPart (w, Workers.Whole) = P.byte (w, 0)
    | workerPart (w, Workers.Apart ps) = (P.byte (w, 1); P.list workerPart (w, ps))
  fun workerTaking (w, Workers.Fields ps) = (P.byte (w, 0); P.list workerPart (w, ps))
    | workerTaking (w, Workers.Levels n) = (P.byte (w, 1); P.nat (w, n))
  fun rworkerPart r =
    case P.rbyte r of 0 => Workers.Whole | 1 => Workers.Apart (P.rlist rworkerPart r) | _ => raise P.Bad "not a field of a worker's"
  fun rworkerTaking r =
    case P.rbyte r of
      0 => Workers.Fields (P.rlist rworkerPart r)
    | 1 => Workers.Levels (P.rnat r)
    | _ => raise P.Bad "not what a worker takes"

  (* the ABI layer's: what it says of the type names the static layer entered,
     and then of each name as the writing met it, a type name no static layer
     names with what the static layer would have said of it *)
  fun abiTables (e : enc) : unit =
    let
      val w = #w e
      fun drain () =
        case List.rev (!(#queue e)) of
          [] => ()
        | items => (#queue e := []; List.app entry items; drain ())
      and entry (k, v) =
        if k = kStamp then
          (P.byte (w, 1); P.nat (w, ownNumber (e, k, v));
           P.option (fn (_, t) => ty (e, t)) (w, StampTable.find (Ty.binders, v));
           P.option (P.option (fn (_, t) => ty (e, t))) (w, StampTable.find (Ty.exnArgs, v));
           P.option (fn (_, t) => irTy (e, t)) (w, StampTable.find (Ty.records, v));
           P.option P.string (w, IntMap.find (!Translate.primAliases, v));
           P.bool (w, IntMap.member (!Lower.knownBefore, v));
           (* whether it is set again (ToMid's global_read) *)
           P.bool (w, isSome (StampTable.find (Ty.setAgain, v)));
           P.option P.nat (w, effectsOf v);
           (* the global it is (Expand.globalAliases) *)
           P.option (fn (_, h) => name (e, kStamp, h)) (w, StampTable.find (!Expand.globalAliases, v));
           P.option P.string (w, StampTable.find (!Expand.primGlobals, v));
           (* its worker, and how that takes its arguments (Workers.across) *)
           P.option (fn (w, (g, t)) => (name (e, kStamp, g); workerTaking (w, t))) (w, StampTable.find (!Workers.across, v));
           (* the constant it is *)
           P.option (fn (w, a) => MidCodec.writeAtom (w, {stamp = fn g => name (e, kStamp, g), tycon = fn c => name (e, kTycon, c),
                                                          tvar = fn i => name (e, kTvar, i), file = fn _ => (), offset = fn _ => (),
                                                          position = fn _ => ()}) a)
                    (w, constantOf v))
        else if k = kTycon then
          (P.byte (w, 3); P.nat (w, ownNumber (e, k, v)); staticTycon (e, v); abiTycon (e, v))
        else ()
    in
      List.app (fn v => (P.byte (w, 2); P.nat (w, ownNumber (e, kTycon, v)); abiTycon (e, v))) (List.rev (!(#sTycons e)));
      drain ();
      P.byte (w, 0)
    end

  (* ---- a unit's basis ---- *)

  (* What export gives: the bytes, the sidecar that goes with them (empty where
     no origin was recorded), the unit's identity, the hash of its static
     layer (an analysis's identity, NAME@STATIC), and the number each of its
     own names was given, for the code of the unit (relative) *)
  type exported = {pickle : string, sidecar : string, identity : string, static : string, provenance : string,
                   own : int StampTable.table vector, counts : int vector}

  (* What a unit's imports are, for its identity to hold: of each type name its
     fingerprint, of each value and exception what fingerprints say of one
     (globalFacts), by the anchors of both, and of each signature it refers to
     that signature's. Any of these that moves moves the identity, so a unit
     that keeps its identity is the same to its clients, whatever they
     read of an import through it; the identities of the units named have no
     part in it. A type variable is its place alone. *)
  fun importStamp (s : int) : string =
    case StampTable.find (!stampFps, s) of
      SOME f => f
    | NONE =>
        let
          val f = hashed "import" (fn w =>
            let
              fun ty t = fpTy (w, ref [], IntMap.empty, t)
              (* a record's type or a functor's function's: each part of it
                 and each type name once, by what it is, then by its place,
                 and its variables by theirs *)
              val parts : int StampTable.table = StampTable.table 16
              val names : int StampTable.table = StampTable.table 16
              val tvars : int StampTable.table = StampTable.table 16
              val met = ref 0
              fun place (t, v, first) =
                case StampTable.find (t, v) of
                  SOME i => P.nat (w, i)
                | NONE => (met := !met + 1; P.nat (w, 0); StampTable.insert (t, v, !met); first ())
              fun tvar v = place (tvars, v, fn () => ())
              fun record t = place (parts, Ty.id t, fn () => part t)
              and part t =
                case Ty.view t of
                  Ty.Gen v => (P.byte (w, 0); tvar v)
                | Ty.Var v => (P.byte (w, 1); tvar v)
                | Ty.Con (c, _, args) =>
                    (P.byte (w, 2); place (names, c, fn () => P.string (w, fpStampOnly c)); records args)
                | Ty.Tuple ts => (P.byte (w, 3); records ts)
                | Ty.Arrow (a, b) => (P.byte (w, 4); record a; record b)
                | Ty.ExnCon => P.byte (w, 5)
                | Ty.App (h, args) => (P.byte (w, 6); record h; records args)
                | Ty.Forall (vs, b) => (P.byte (w, 7); P.nat (w, List.length vs); List.app tvar vs; record b)
              and records ts = (P.nat (w, List.length ts); List.app record ts)
            in
              globalFacts (w, fn g => anchor (kStamp, g), s);
              P.option (fn (_, t) => ty t) (w, StampTable.find (Ty.binders, s));
              P.option (P.option (fn (_, t) => ty t)) (w, StampTable.find (Ty.exnArgs, s));
              P.option (fn (_, t) => record t) (w, StampTable.find (Ty.records, s))
            end)
        in StampTable.insert (!stampFps, s, f); f end

  (* of an import that is a type name, and of a signature referred to, its
     fingerprint in the layer at hand *)
  fun importTycon (e : enc, w : P.writer) (s : int, _ : int, _ : int) : unit =
    P.string (w, case StampTable.find (#records e, s) of
                   SOME c => fpTycon (IntMap.empty, c)
                 | NONE => fpStampOnly s)
  fun importSig (w : P.writer) ({identity, ...} : loaded, n : string) : unit =
    (P.string (w, nameOfIdentity identity); P.string (w, n);
     P.string (w, case StringMap.find (!unitSigs, identity ^ "\000" ^ n) of
                    SOME sg => getOpt (memo (identity, "sig " ^ n, fn () => SOME (byReference (fn () => fpSigma sg))), "")
                  | NONE => bug ("a signature of no unit: " ^ n)))

  fun importsHash (e : enc) : string =
    let
      val w = P.writer ()
      val () = scratch := StampTable.table 16
    in
      List.app (importTycon (e, w)) (List.rev (!(Vector.sub (#importList e, kTycon))));
      P.nat (w, !(Vector.sub (#nimports e, kTvar)));
      List.app (fn (s, _, _) => P.string (w, importStamp s)) (List.rev (!(Vector.sub (#importList e, kStamp))));
      List.app (importSig w) (List.rev (!(#targets e)));
      hashAt ("imports", P.contents w)
    end

  (* the same of the static layer: its imports are the first of theirs, the
     ones it met, and what it says of each is its static fingerprint *)
  fun staticImports (e : enc, tycons : int, tvars : int) : string =
    inStatic (fn () =>
      let val w = P.writer ()
      in
        List.app (importTycon (e, w)) (List.take (List.rev (!(Vector.sub (#importList e, kTycon))), tycons));
        P.nat (w, tvars);
        List.app (importSig w) (List.rev (!(#targets e)));
        hashAt ("imports", P.contents w)
      end)

  (* write (k, {start, name, file, text, mode, delta, fixity, hold}): the basis
     of the unit compiled since start, which declared delta and left the
     fixity given; name is how it is known, file how its spans name its
     source, text the source and mode how it was read, hold as export has it *)
  fun write (k : writing, {start : start, name = uname : string, file : string, text : unit -> string, mode : Source.mode,
                           delta : Env.env, fixity : Fixity.env, hold : Env.origin -> Env.origin}) : exported = during "export" (fn () =>
    let
      val () = checkSharing := Pass.linting' 2
      val w = P.writer ()
      val a = P.writer ()
      val e : enc = {w = w, a = a, side = P.writer (), spans = ref false, hold = hold, start = #counters start,
                     own = Vector.tabulate (3, fn _ => StampTable.table 256),
                     count = Vector.tabulate (3, fn _ => ref 0), queue = ref [], names = ref StringMap.empty,
                     nnames = ref 0, refs = StampTable.table 64,
                     nameList = ref [], imports = Vector.tabulate (3, fn _ => StampTable.table 256),
                     nimports = Vector.tabulate (3, fn _ => ref 0), importList = Vector.tabulate (3, fn _ => ref []),
                     records = StampTable.table 64, targets = ref [], sigUnits = ref StringMap.empty, sigUnitList = ref [],
                     tycons = StampTable.table 256, ntycons = ref 0,
                     keys = StampTable.table 1024, nkeys = ref 0,
                     types = ref IntMap.empty, ntypes = ref 0, irTypes = StampTable.table 64, nirTypes = ref 0,
                     cons = ref StringMap.empty, ncons = ref 0,
                     sibs = ref StringMap.empty, nsibs = ref 0, funsDone = StampTable.table 16,
                     bodies = ref [], sTycons = ref [], stampLists = StampTable.table 64, nstampLists = ref 0, file = file}
      (* the static layer: fixity, the directives the unit added, newest first *)
      val directives = List.take (#list fixity, List.length (#list fixity) - List.length (#list (#fixity start)))
      val () = P.list (fn (w, (n, f)) => (P.string (w, n); writeFixity (w, f))) (w, directives)
      val () = env (e, delta)
      (* its signatures and functors, where an environment may be a
         reference to one written before *)
      val () = (refsOK := true; ownSigs := StringMap.empty; ownPaths := StampTable.table 64; ownLocals := StringMap.empty;
                paramTargets := StringMap.empty; inParamB := false; inResultB := false)
      fun aside () = (refsOK := false; ownSigs := StringMap.empty; ownPaths := StampTable.table 64; ownLocals := StringMap.empty;
                      paramTargets := StringMap.empty; inParamB := false; inResultB := false)
      val () = (P.list (fn (w, n) => (P.string (w, n);
                                      case StringMap.find (!Elaborate.sigs, n) of
                                        SOME s => (sigma (e, s); noteOwnSig (e, n, s))
                                      | NONE => bug ("no signature " ^ n))) (w, #sigs k);
                P.list (fn (w, n) => (P.string (w, n);
                                      case StringMap.find (!Elaborate.funs, n) of
                                        SOME f => funref (e, f)
                                      | NONE => bug ("no functor " ^ n))) (w, #funs k);
                aside ())
               handle x => (aside (); raise x)
      val before' = #overloads (#snapshot start)
      val () = P.list (fn (_, x) => overload (e, x))
                      (w, IntMap.toList (IntMap.filteri (fn (s, _) => not (IntMap.member (before', s))) (!Overload.table)))
      val () = staticTables e
      val staticTycons = !(Vector.sub (#nimports e, kTycon))
      val staticTvars = !(Vector.sub (#nimports e, kTvar))
      (* the ABI layer, the rest of it *)
      val ea : enc = {w = a, a = a, side = #side e, spans = #spans e, hold = hold, start = #start e, own = #own e, count = #count e,
                      queue = #queue e, names = #names e, nnames = #nnames e, refs = #refs e, nameList = #nameList e,
                      imports = #imports e, nimports = #nimports e, importList = #importList e, records = #records e,
                      targets = #targets e, sigUnits = #sigUnits e, sigUnitList = #sigUnitList e,
                      tycons = #tycons e, ntycons = #ntycons e, keys = #keys e, nkeys = #nkeys e,
                      types = #types e, ntypes = #ntypes e, irTypes = #irTypes e, nirTypes = #nirTypes e,
                      cons = #cons e, ncons = #ncons e, sibs = #sibs e, nsibs = #nsibs e,
                      funsDone = #funsDone e, bodies = #bodies e, sTycons = #sTycons e, stampLists = #stampLists e,
                      nstampLists = #nstampLists e, file = #file e}
      val () = List.app (functorBody (ea, k)) (List.rev (!(#bodies e)))
      (* the functions it declares that a later unit copies, as its expansion
         left them, and the hash of each, kept in the basis, as it was read
         where it is written again (exportAgain) *)
      val offsets : int list ref = ref []
      val () = P.list (fn (_, v) => inlineValue (ea, offsets) v) (a, #values k)
      val hashes =
        if #again k then List.map (fn (s, _) => valOf (inlineHash s)) (#values k)
        else if null (#values k) then []
        else
          let
            val found = Vector.tabulate (3, fn _ => StampTable.table 64)
            val walked = ref false
            val sigNames = #sigs k
            fun put (k, s, p) =
              let val t = Vector.sub (found, k) in if isSome (StampTable.find (t, s)) then () else StampTable.insert (t, s, p) end
            fun pathOf (k, s) =
              (if !walked then ()
               else (walked := true;
                     walkPaths (delta, List.mapPartial (fn n => Option.map (fn sg => (n, sg)) (StringMap.find (!Elaborate.sigs, n)))
                                                       sigNames, put));
               StampTable.find (Vector.sub (found, k), s))
          in valueHashes (ea, pathOf, #values k, #schemes k) end
      val () = P.list P.string (a, hashes)
      val () = ListPair.app (fn ((s, _), h) => StampTable.insert (!inlineHashes, s, h)) (#values k, hashes)
      (* the schemes of the unit's globals those name that nothing else
         types (a copy's own): each as a function of no parameter whose
         result is the global's type *)
      val () = P.list (fn (w, (g, (vs, t))) =>
                         MidCodec.write (w, {stamp = fn s => name (ea, kStamp, s), tycon = fn c => name (ea, kTycon, c),
                                             tvar = fn v => name (ea, kTvar, v), file = fn _ => P.option P.string (w, NONE),
                                             offset = fn n => P.nat (w, n), position = fn _ => ()})
                                        {name = g, label = NONE, place = NONE, tyvars = vs, params = [], result = t,
                                         body = Mid.Return (Mid.Atom Mid.Unit)})
                      (a, #schemes k)
      val () = abiTables ea
      val static = P.contents w
      val abi = P.contents a
      val counts = Vector.map ! (#count e)
      (* what its identity hashes: the name, the counts of its own, the
         body, and what its imports are *)
      val h = P.writer ()
      val () = (P.bytes (h, magic); P.nat (h, version); P.string (h, P.probe ()); P.string (h, uname))
      val named = P.contents h
      val () = (Vector.app (fn c => P.nat (h, c)) counts; P.nat (h, String.size static))
      val digest = hashAt ("identity", P.contents h ^ static ^ abi ^ importsHash e)
      (* the static layer's, which holds of what elaboration reads alone *)
      val staticDigest = hashAt ("identity", named ^ static ^ staticImports (e, staticTycons, staticTvars))
      (* the header: as hashed, with both hashes and the units and names of
         the imports *)
      val r = P.writer ()
      val () = (P.bytes (r, magic); P.nat (r, version); P.string (r, P.probe ()); P.string (r, uname); P.string (r, digest);
                P.string (r, staticDigest); P.list P.string (r, List.rev (!(#nameList e)));
                Vector.app (fn l => P.list (fn (w, (_, u, n)) => (P.nat (w, u); P.nat (w, n))) (r, List.rev (!l))) (#importList e);
                P.list (fn (w, i) => P.nat (w, valOf (StringMap.find (!(#names e), i)))) (r, List.rev (!(#sigUnitList e)));
                Vector.app (fn c => P.nat (r, c)) counts; P.nat (r, String.size static))
      val hashed = P.contents r ^ static ^ abi
      (* what the compile used of each kind, which loading puts aside
         first, and the hash of the source and the mode it was read in, by
         which the compiler library checks a source it is given against
         the basis (CompilerApi.readUnit, readMid), and where in the
         sources the functions a later unit copies are (inlineValue):
         none is the basis's, nor in its identity *)
      val used = Vector.tabulate (3, fn k => !(counter k) - Vector.sub (#counters start, k))
      val sourceHash = hashAt ("source", text ())
      val u = P.writer ()
      val () = Vector.app (fn c => P.nat (u, c)) used
      val () = P.string (u, sourceHash)
      val () = P.string (u, Source.modeName mode)
      val () = P.list P.nat (u, List.rev (!offsets))
      val identity = uname ^ "@" ^ digest
    in
      {pickle = P.contents u ^ hashed, sidecar = if !(#spans e) then P.contents (#side e) else "", identity = identity,
       static = staticDigest, provenance=Link.provenance (!CompilerSettings.target,mode,sourceHash),own = #own e, counts = counts}
    end)

  (* export {start, name, file, text, mode, delta, fixity, hold}: the basis of
     the unit just compiled. hold makes of an origin what the sidecar has of
     it: of a definition of another unit, which moves with that one's text
     while its identity stands, the reference that finds it where it then is
     (Env.Held). It is asked while the basis is written, so it loads nothing *)
  fun export (a as {start : start, name : string, file : string, text : unit -> string, mode : Source.mode,
                    delta : Env.env, fixity : Fixity.env, hold : Env.origin -> Env.origin}) : exported =
    let
      (* names newest first, each once, at its newest *)
      fun distinct names =
        List.rev (List.foldl (fn (n, acc) => if List.exists (fn m => m = n) acc then acc else n :: acc) [] names)
    in
      (* signatures and functors, in the order the unit declared them, the
         last of each name *)
      write ({sigs = List.rev (distinct (!Elaborate.insertedSigs)), funs = List.rev (distinct (!Elaborate.insertedFuns)),
              values = List.mapPartial (fn s => Option.map (fn f => (s, f)) (StampTable.find (!Expand.declaredValues, s)))
                                       (!Expand.declaredOrder),
              schemes = !Expand.declaredSchemes, body = fn g => StampTable.find (!Expand.declaredBodies, g),
              again = false}, a)
    end

  (* ---- a unit's code, by keys ---- *)

  (* The code of the unit just exported (x), its names made keys: its own by
     the numbers its basis gave them, and those the basis did not give --
     what no later unit can name -- numbers after those, in the order the
     code names them; an earlier unit's by that unit's identity and its
     number there (Link.unitCode) *)
  (* The names of the unit just exported (x) as the session has them once
     its basis is loaded (l): its own by the numbers its basis gave them,
     from where its range begins, and the rest as they are -- what its Mid
     is renamed by, to be one program with the units' after it (M7) *)
  fun sessionNames (x : exported, l : loaded) : {stamp : int -> int, tycon : int -> int, tvar : int -> int} =
    let
      fun f k s = case StampTable.find (Vector.sub (#own x, k), s) of
                    SOME n => Vector.sub (#base l, k) + n
                  | NONE => s
    in {stamp = f kStamp, tycon = f kTycon, tvar = f kTvar} end

  fun relative (x : exported, u : Link.sessionCode) : Link.unitCode =
    let
      val own = Vector.sub (#own x, kStamp)
      val start = Vector.sub (#counts x, kStamp)
      val private : int StampTable.table = StampTable.table 64
      val nprivate = ref 0
      fun key (s : int) : Link.key =
        if s = Link.next then Link.nextKey
        else
          case StampTable.find (own, s) of
            SOME n => {unit = #identity x, number = n}
          | NONE =>
              if s >= Vector.sub (!builtin, kStamp) then
                case rangeOf (kStamp, s) of
                  SOME (b, lu) => {unit = #identity lu, number = s - b}
                | NONE =>
                    {unit = #identity x,
                     number = case StampTable.find (private, s) of
                                SOME n => n
                              | NONE => let val n = start + !nprivate
                                        in StampTable.insert (private, s, n); nprivate := !nprivate + 1; n end}
              else bug ("a built-in name in a unit's code: " ^ Int.toString s)
      (* a global the unit sets is its own: no unit before it has it *)
      val () = List.app (fn s => if #unit (key s) = #identity x then () else bug "a global set by a unit is another's")
                        (#defines u)
      (* in the order of their places in the code, not of the session's
         stamps: the stamps of other units' names are those a session gave
         them as it loaded those units, so a unit compiled in two sessions
         would list them in two orders (found verifying HOL4's build) *)
      fun byPlace (place : 'a -> int) (l : 'a list) : 'a list =
        let val sorted = IntMap.values (List.foldl (fn (x, m) => IntMap.insert (m, place x, x)) IntMap.empty l)
        in if List.length sorted = List.length l then sorted else bug "two names of a unit's code at one place" end
    in
      {code = #code u, identity = #identity x,provenance=SOME (#provenance x),
       globals = byPlace #2 (List.map (fn (s, ix) => (key s, ix)) (#globals u)),
       imports = byPlace #1 (List.map (fn (ix, s) => (ix, key s)) (#imports u)),
       exports = byPlace #1 (List.map (fn (s, ix) => (#number (key s), ix)) (#exports u))}
    end

  (* ---- reading ---- *)

  type dec = {r : P.reader,                            (* the layer being read *)
              a : P.reader,                            (* the ABI layer *)
              side : P.reader option,                  (* the sidecar, where it has anything *)
              base : int vector, units : loaded vector, ntycons : int ref, tycons : T.tycon array ref,
              ntypes : int ref, types : T.ty array ref,    (* the types read, in the order written *)
              nirTypes : int ref, irTypes : Ty.ty StampTable.table,   (* and those of the IRs *)
              ncons : int ref, cons : Ast.coninfo array ref,
              nsibs : int ref, sibs : (string * bool) list array ref,
              imports : int vector vector,            (* per kind, the session's names of its imports *)
              sigUnits : int vector,                   (* the units the static layer refers to, by their places in units *)
              stampLists : int list array ref, nstampLists : int ref,   (* references' stamps read, by their places *)
              (* its signatures read so far, which a reference may name,
                 and the templates of their structures (renamedEnv) *)
              sigsRead : SigMatch.sigma StringMap.map ref, hereTemplates : template StringMap.map ref}

  fun rnameBy (base : int vector, imports : int vector vector) (r : P.reader, k : int) : int =
    (case P.rbyte r of
        0 => P.rint r
      | 1 => Vector.sub (base, k) + P.rnat r
      | 2 =>
          let val i = P.rnat r
          in if i >= Vector.length (Vector.sub (imports, k)) then raise P.Bad "an import out of range"
             else Vector.sub (Vector.sub (imports, k), i)
          end
      | _ => raise P.Bad "not a name")
  fun rnameAt (r : P.reader, d : dec, k : int) : int = rnameBy (#base d, #imports d) (r, k)

  (* A function that a later unit copies, from the bytes of the basis it is
     in: its names by that basis's numbers and imports, its files by fileOf,
     and the first offset of each from offsets, the rest from that one *)
  fun rvalue (base : int vector, imports : int vector vector, fileOf : string option -> string)
             (r : P.reader, offsets : int list ref) : Mid.fundef =
    let
      val name = rnameBy (base, imports)
      val next = !privateNext
      val most = ref 0
      fun local' i = (if i > !most then most := i else (); next - i)
      val here = ref ""
      val firsts : int StringMap.map ref = ref StringMap.empty
      fun offset () =
        let val n = P.rint r
        in
          case StringMap.find (!firsts, !here) of
            SOME first => first + n
          | NONE =>
              case !offsets of
                [] => raise P.Bad "where a function is"
              | first :: rest => (offsets := rest; firsts := StringMap.insert (!firsts, !here, first); first + n)
        end
      val body =
        MidCodec.read (r, {stamp = fn () => name (r, kStamp), tycon = fn () => name (r, kTycon), tvar = fn () => name (r, kTvar),
                           file = fn () => let val f = fileOf (P.roption P.rstring r) in here := f; f end,
                           offset = offset, local' = local'})
        handle MidCodec.Bad m => raise P.Bad m
    in privateNext := next - !most - 1; body end

  fun rname (d : dec, k : int) : int = rnameAt (#r d, d, k)

  fun rtycon (d : dec) : T.tycon =
    let
      val r = #r d
      val arr = #tycons d
      val n = #ntycons d
    in
      case P.rbyte r of
        0 =>
          let
            val s = rname (d, kTycon)
            val nm = P.rstring r
            val ar = P.rnat r
            val eq = P.rbool r
            val c = {name = nm, stamp = s, arity = ar, eq = eq}
          in
            if !n >= Array.length (!arr) then
              arr := Array.tabulate (2 * Array.length (!arr) + 16,
                                     fn i => if i < Array.length (!arr) then Array.sub (!arr, i) else c)
            else ();
            Array.update (!arr, !n, c); n := !n + 1; c
          end
      | 1 => let val i = P.rnat r in if i < !n then Array.sub (!arr, i) else raise P.Bad "a type name out of range" end
      | _ => raise P.Bad "not a type name"
    end

  fun rkind (d : dec) : T.kind =
    case P.rbyte (#r d) of
      0 => T.KPlain
    | 1 => T.KRigid (P.rstring (#r d))
    | 2 => T.KOverload (P.rlist P.rstring (#r d))
    | _ => raise P.Bad "not a kind"

  fun rty (d : dec) : T.ty =
    let
      val r = #r d
      (* a type read whole, numbered as the writer numbered it *)
      fun keep (t : T.ty) : T.ty =
        let val arr = #types d val n = #ntypes d
        in
          if !n >= Array.length (!arr) then
            arr := Array.tabulate (2 * Array.length (!arr) + 64,
                                   fn i => if i < Array.length (!arr) then Array.sub (!arr, i) else t)
          else ();
          Array.update (!arr, !n, t); n := !n + 1; t
        end
    in
      case P.rbyte r of
        4 => let val i = P.rnat r in if i < !(#ntypes d) then Array.sub (!(#types d), i) else raise P.Bad "a type out of range" end
      | b => keep (rtyWhole (d, b))
    end
  and rtyWhole (d : dec, b : int) : T.ty =
    let val r = #r d
    in
      case b of
        0 =>
          let
            val id = rname (d, kTvar)
            val lv = P.rnat r
            val kind = rkind d
            val eq = P.rbool r
          in
            case StampTable.find (!tvars, id) of
              SOME cell => T.TVar cell
            | NONE =>
                let val cell = ref (T.Unbound {id = id, level = if lv = 0 then T.genericLevel else lv - 1, kind = kind, eq = eq})
                in StampTable.insert (!tvars, id, cell); T.TVar cell end
          end
      | 1 => let val c = rtycon d in T.TCon (c, P.rlist (fn _ => rty d) r) end
      | 2 => T.TRecord (P.rlist (fn r => let val l = P.rstring r in (l, rty d) end) r)
      | 3 => let val a = rty d in T.TArrow (a, rty d) end
      | _ => raise P.Bad "not a type"
    end

  (* what once wrote: the n-th of its kind again, or one read whole and
     numbered *)
  fun ronce (r : P.reader, arr : 'a array ref, n : int ref, read : unit -> 'a) : 'a =
    case P.rbyte r of
      1 => let val i = P.rnat r in if i < !n then Array.sub (!arr, i) else raise P.Bad "a shared entry out of range" end
    | 0 =>
        let val x = read ()
        in
          if !n >= Array.length (!arr) then
            arr := Array.tabulate (2 * Array.length (!arr) + 64, fn i => if i < Array.length (!arr) then Array.sub (!arr, i) else x)
          else ();
          Array.update (!arr, !n, x); n := !n + 1; x
        end
    | _ => raise P.Bad "not a shared entry"

  (* a type function; the types of the IRs; a constructor's information,
     an exception's, a value's status, a type's (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): readers of values and types ---- *)
  fun rtyfcn (d : dec) : T.tyfcn =
    case P.rbyte (#r d) of
      0 => let val c' = rtycon d in T.TName c' end
    | 1 =>
        let
          val ids' = P.rlist (fn _ => rnameAt (#r d, d, kTvar)) (#r d)
          val t' = rty d
        in T.TAbbrev (ids', t') end
    | _ => raise P.Bad "not a type function"

  and rirTy (d : dec) : Ty.ty =
    case P.rbyte (#r d) of
      8 => (case StampTable.find (#irTypes d, P.rnat (#r d)) of SOME t => t | NONE => raise P.Bad "a value before it is written")
    | b =>
        let
          val t =
            case b of
              0 => let val i' = rnameAt (#r d, d, kTvar) in Ty.gen i' end
            | 1 => let val i' = rnameAt (#r d, d, kTvar) in Ty.var i' end
            | 2 => let val s' = rnameAt (#r d, d, kTycon) val n' = P.rstring (#r d) val args' = P.rlist (fn _ => rirTy d) (#r d) in Ty.con (s', n', args') end
            | 3 => let val ts' = P.rlist (fn _ => rirTy d) (#r d) in Ty.tuple ts' end
            | 4 => let val a' = rirTy d val b' = rirTy d in Ty.arrow (a', b') end
            | 5 => Ty.exnCon
            | 6 => let val h' = rirTy d val args' = P.rlist (fn _ => rirTy d) (#r d) in Ty.app (h', args') end
            | 7 => let val vs' = P.rlist (fn _ => rnameAt (#r d, d, kTvar)) (#r d) val b' = rirTy d in Ty.forall (vs', b') end
            | _ => raise P.Bad "not a type of the IRs"
        in StampTable.insert (#irTypes d, !(#nirTypes d), t); #nirTypes d := !(#nirTypes d) + 1; t end

  and rconinfo (d : dec) : Ast.coninfo =
    let
      val name' = P.rstring (#r d)
      val tag' = P.rnat (#r d)
      val hasArg' = P.rbool (#r d)
      val ncons' = P.rnat (#r d)
      val isRef' = P.rbool (#r d)
      val stamp' = rnameAt (#r d, d, kTycon)
      val siblings' = ronce (#r d, #sibs d, #nsibs d, fn () => P.rlist (fn _ => let val x_1 = P.rstring (#r d) val x_2 = P.rbool (#r d) in (x_1, x_2) end) (#r d))
    in {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'} end

  and rexninfo (d : dec) : Ast.exninfo =
    let
      val name' = P.rstring (#r d)
      val hasArg' = P.rbool (#r d)
      val stamp' = rnameAt (#a d, d, kStamp)
      val isGlobal' = P.rbool (#a d)
      val builtin' = P.roption (fn _ => P.rint (#a d)) (#a d)
    in {name = name', hasArg = hasArg', stamp = stamp', isGlobal = isGlobal', builtin = builtin'} end

  and rvalstatus (d : dec) : Env.valstatus =
    case P.rbyte (#r d) of
      0 =>
        let
          val scheme' = rty d
          val stamp' = rnameAt (#a d, d, kStamp)
          val global' = P.rbool (#a d)
        in Env.Val {scheme = scheme', stamp = stamp', global = global'} end
    | 1 =>
        let
          val scheme' = rty d
          val info' = ronce (#r d, #cons d, #ncons d, fn () => rconinfo d)
        in Env.Con {scheme = scheme', info = info'} end
    | 2 => let val ty' = rty d val info' = rexninfo d in Env.Exn {ty = ty', info = info'} end
    | 3 =>
        let
          val scheme' = rty d
          val name' = P.rstring (#r d)
        in Env.Prim {scheme = scheme', name = name'} end
    | 4 =>
        let
          val scheme' = rty d
          val info' = ronce (#r d, #cons d, #ncons d, fn () => rconinfo d)
        in Env.ConAsVal {scheme = scheme', info = info'} end
    | 5 => let val ty' = rty d val info' = rexninfo d in Env.ExnAsVal {ty = ty', info = info'} end
    | _ => raise P.Bad "not a value's status"

  and rtystatus (d : dec) : Env.tystatus =
    let
      val fcn' = rtyfcn d
      val cons' = P.rlist (fn _ => let val x_1 = P.rstring (#r d) val x_2 = rvalstatus d in (x_1, x_2) end) (#r d)
    in Env.TyStr {fcn = fcn', cons = cons'} end
  (* ---- end of readers of values and types ---- *)

  (* an origin, from the sidecar; a fixity directive *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): readers of origins ---- *)
  fun readOrigin' (r : P.reader) : Env.origin =
    case P.rbyte r of
      0 => Env.Unknown
    | 1 =>
        let
          val unit' = P.rstring (r)
          val kind' = P.rstring (r)
          val name' = P.rstring (r)
          val span' = readSpan r
        in Env.Named {unit = unit', kind = kind', name = name', span = span'} end
    | 2 => let val actual' = readOrigin' r val spec' = readOrigin' r in Env.Constrained (actual', spec') end
    | 3 =>
        let
          val unit' = P.rstring (r)
          val key' = P.rstring (r)
          val last' = readOrigin' r
        in Env.Held {unit = unit', key = key', last = last'} end
    | _ => raise P.Bad "invalid binding origin"

  and readSpan (r : P.reader) : Source.span =
    let
      val file' = P.rstring (r)
      val start' = P.rnat (r)
      val stop' = P.rnat (r)
    in {file = file', start = start', stop = stop'} end

  and readFixity (r : P.reader) : Fixity.fixity =
    case P.rbyte r of
      0 => Fixity.Nonfix
    | 1 => let val p' = P.rnat (r) in Fixity.Infix p' end
    | 2 => let val p' = P.rnat (r) in Fixity.Infixr p' end
    | _ => raise P.Bad "not a fixity"
  (* ---- end of readers of origins ---- *)
  (* the source of the unit being read, as its spans name it now (load) *)
  val readingFile = ref ""
  val () = CompilerState.cellRoot ("UnitBasis.readingFile", readingFile)
  fun ownOrigin (origin : Env.origin) : Env.origin =
    case origin of
      Env.Named {unit, kind, name, span = {file = "\000", start, stop}} =>
        Env.Named {unit = unit, kind = kind, name = name, span = {file = !readingFile, start = start, stop = stop}}
    | Env.Constrained (a, b) => Env.Constrained (ownOrigin a, ownOrigin b)
    | Env.Held {unit, key, last} => Env.Held {unit = unit, key = key, last = ownOrigin last}
    | _ => origin
  fun readOrigin (d : dec) = case #side d of SOME r => ownOrigin (readOrigin' r) | NONE => Env.Unknown

  (* an environment read as a reference, with the origins the sidecar has of it *)
  fun withOrigins (side : P.reader, Env.Env {vals, tys, strs, ...}) : Env.env =
    let
      val origins = StringMap.fromList (P.rlist (fn r => let val key = P.rstring r
                                                             val origin = ownOrigin (readOrigin' r)
                                                         in (key, origin) end) side)
      val strs' = List.foldl (fn ((n, s), m) => StringMap.insert (m, n, withOrigins (side, s))) StringMap.empty
                             (StringMap.toList strs)
    in Env.Env {vals = vals, tys = tys, strs = strs', origins = origins} end

  fun renv (d : dec) : Env.env =
    case P.rbyte (#r d) of
      0 => renvWhole d
    | 1 => rreference d
    | _ => raise P.Bad "not an environment"

  (* an environment written as a reference (env): the structure renamed *)
  and rreference (d : dec) : Env.env =
    let
      val r = #r d
      val u = P.rnat r
      val n = P.rstring r
      val path = P.rlist P.rstring r
      val (sg, key) =
        if u = 0 then
          (case StringMap.find (!(#sigsRead d), n) of SOME sg => (sg, NONE) | NONE => raise P.Bad "a reference to a signature not read")
        else
          let
            val () = if u - 1 >= Vector.length (#sigUnits d) then raise P.Bad "a unit out of range" else ()
            (* the unit, or the one loaded in its place (remapping) *)
            val lu = Vector.sub (#units d, Vector.sub (#sigUnits d, u - 1))
          in
            case StringMap.find (!unitSigs, #identity lu ^ "\000" ^ n) of
              SOME sg => (sg, SOME (#identity lu ^ "\000" ^ n))
            | NONE => raise P.Bad "a reference to a signature its unit has not"
          end
      val c = case Env.findStr' (#env sg, path) of SOME c => c | NONE => raise P.Bad "a reference to a structure not there"
      val (order, tp) =
        case key of
          SOME k =>
            let val tk = k ^ "\000" ^ String.concatWith "." path val cl = sigLocalsOf (k, sg)
            in (orderOf (tk, cl, c), templateOf (tk, cl, c)) end
        | NONE =>
            let
              val tk = n ^ "\000" ^ String.concatWith "." path
              val cl = localsOf (#bound sg)
              val tp = case StringMap.find (!(#hereTemplates d), tk) of
                         SOME tp => tp
                       | NONE => let val tp = makeTemplate (cl, c)
                                 in #hereTemplates d := StringMap.insert (!(#hereTemplates d), tk, tp); tp end
            in (localOrder (cl, c), tp) end
      val images = P.rlist (fn _ => rtyfcn d) r
      val () = if List.length images = List.length order then () else raise P.Bad "a reference's renaming of another length"
      val phi = ListPair.foldl (fn (st, f, m) => IntMap.insert (m, st, f)) IntMap.empty (order, images)
      val a = #a d
      (* a run's names, last first, onto acc *)
      fun nameRun (acc, a) =
        let
          val t = P.rbyte a
          val n = P.rint a
          val m = P.rnat a
          fun at i = case t of
                       0 => n + i
                     | 1 => Vector.sub (#base d, kStamp) + n + i
                     | 2 => (Vector.sub (Vector.sub (#imports d, kStamp), n + i)
                             handle Subscript => raise P.Bad "an import out of range")
                     | _ => raise P.Bad "not a name"
          fun go (i, acc) = if i >= m then acc else go (i + 1, at i :: acc)
        in go (0, acc) end
      fun flagRun (acc, a) =
        let
          val f = P.rbool a
          val m = P.rnat a
          fun go (i, acc) = if i >= m then acc else go (i + 1, f :: acc)
        in go (0, acc) end
      fun runs (one : 'a list * P.reader -> 'a list) : 'a list =
        let
          fun go (0, acc) = List.rev acc
            | go (k, acc) = go (k - 1, one (acc, a))
        in go (P.rnat a, []) end
      val stamps = case P.rbyte a of
                     0 => NONE
                   | 1 =>
                       let
                         val l = runs nameRun
                         val arr = #stampLists d
                         val n = #nstampLists d
                       in
                         if !n >= Array.length (!arr) then
                           arr := Array.tabulate (2 * Array.length (!arr) + 16,
                                                  fn i => if i < Array.length (!arr) then Array.sub (!arr, i) else [])
                         else ();
                         Array.update (!arr, !n, l); n := !n + 1; SOME (ref l)
                       end
                   | 2 => let val i = P.rnat a
                          in if i < !(#nstampLists d) then SOME (ref (Array.sub (!(#stampLists d), i)))
                             else raise P.Bad "a reference's stamps out of range" end
                   | _ => raise P.Bad "not a reference's stamps"
      val globals = case P.rbyte a of
                      0 => NONE
                    | 1 => SOME (ref (runs flagRun))
                    | _ => raise P.Bad "not a reference's flags"
      val en = renamedEnv (tp, phi, stamps, globals) c
      fun empty (l : 'a list ref option) = case l of NONE => true | SOME x => List.null (!x)
    in
      if not (empty stamps andalso empty globals) then raise P.Bad "a reference's names left over"
      else
        case #side d of
          SOME side => (case P.rbyte side of
                          0 => en
                        | 1 => withOrigins (side, en)
                        | _ => raise P.Bad "not a reference's origins")
        | NONE => en
    end

  (* an environment read whole, its origins from the sidecar; a signature *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): readers of environments ---- *)
  and renvWhole (d : dec) : Env.env =
    let
      val vals' = StringMap.fromList (P.rlist (fn _ => let val n_1 = P.rstring (#r d) in (n_1, rvalstatus d) end) (#r d))
      val tys' = StringMap.fromList (P.rlist (fn _ => let val n_2 = P.rstring (#r d) in (n_2, rtystatus d) end) (#r d))
      val strs' = StringMap.fromList (P.rlist (fn _ => let val n_3 = P.rstring (#r d) in (n_3, renv d) end) (#r d))
      val origins' = (case #side d of SOME s_4 => StringMap.fromList (P.rlist (fn _ => let val n_5 = P.rstring s_4 in (n_5, ownOrigin (readOrigin' s_4)) end) s_4) | NONE => StringMap.empty)
    in Env.Env {vals = vals', tys = tys', strs = strs', origins = origins'} end

  and rsigma (d : dec) : SigMatch.sigma =
    let
      val bound' = P.rlist (fn _ => rtycon d) (#r d)
      val env' = renv d
      val origin' = (case #side d of SOME s_1 => ownOrigin (readOrigin' s_1) | NONE => Env.Unknown)
    in {bound = bound', env = env', origin = origin'} end
  (* ---- end of readers of environments ---- *)

  (* a functor's summary, read as the signature it was written as *)
  fun rsummary (d : dec) : Elaborate.summary =
    let val {bound, env = result, ...} = rsigma d in {generated = bound, hidden = [], result = result} end

  (* a functor; an overloading *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): readers of functors and overloading ---- *)
  fun rfuninfo (d : dec) : Elaborate.funinfo =
    let
      val param' = P.roption (fn _ => P.rstring (#r d)) (#r d)
      val paramSig' = rsigma d
      val summary' = rsummary d
      val binding' = (case #side d of SOME s_1 => ownOrigin (readOrigin' s_1) | NONE => Env.Unknown)
      val code' = rnameAt (#a d, d, kStamp)
    in Elaborate.FunInfo {param = param', paramSig = paramSig', summary = summary', binding = binding', code = code'} end

  and rimpl (d : dec) : Overload.impl =
    case P.rbyte (#a d) of
      0 => let val p' = P.rstring (#a d) in Overload.Prim p' end
    | 1 => let val g' = rnameAt (#a d, d, kStamp) in Overload.Global g' end
    | _ => raise P.Bad "not an operator"

  and rliteral (d : dec) : Overload.literal =
    case P.rbyte (#a d) of
      0 => let val b' = P.rint (#a d) in Overload.Bits b' end
    | 1 => let val g' = rnameAt (#a d, d, kStamp) in Overload.Via g' end
    | _ => raise P.Bad "not a literal"

  and roverloadEntry (d : dec) : Overload.entry =
    let
      val kind' = P.rstring (#r d)
      val ops' = StringMap.fromList (P.rlist (fn _ => let val n_1 = P.rstring (#r d) in (n_1, rimpl d) end) (#r d))
      val literal' = rliteral d
    in {kind = kind', ops = ops', literal = literal'} end
  (* ---- end of readers of functors and overloading ---- *)

  (* ---- loading ---- *)

  (* What load gives: the unit, the environment it declared, and its
     fixity directives, newest first, which the caller adds to the start;
     and the names of the signatures and functors it declared *)
  type result = {unit : loaded, delta : Env.env, directives : (string * Fixity.fixity) list,
                 sigs : string list, funs : string list, overloads : int list,
                 values : int list, schemes : int list, static : string, sizes : int * int * int}
  (* what a load declared, which a walk over units that stay loaded declares
     again (the compiler library's analysis) *)
  type bindings = {sigs : (string * SigMatch.sigma) list, funs : (string * Elaborate.funinfo) list,
                   overloads : (int * Overload.entry) list}
  val lastBindings : bindings ref = ref {sigs = [], funs = [], overloads = []}
  val () = CompilerState.cellRoot ("UnitBasis.lastBindings", lastBindings)
  fun rebind ({sigs, funs, overloads} : bindings) : unit =
    (List.app (fn (n, s) => Elaborate.sigs := StringMap.insert (!Elaborate.sigs, n, s)) sigs;
     List.app (fn (n, f) => Elaborate.funs := StringMap.insert (!Elaborate.funs, n, f)) funs;
     List.app (fn (s, x) => Overload.table := IntMap.insert (!Overload.table, s, x)) overloads)

  (* What the unit of r declared is the session's: the names it bound, by
     the unit, for the usages of the units after it. The caller says when:
     at once, or once the unit has run (the REPL: a declaration that raises
     binds nothing) *)
  (* the keys of binders each bind sets, in order: what a scope of a build
     file added (Main, --build) *)
  val bindLog : string list ref = ref []
  val () = CompilerState.cellRoot ("UnitBasis.bindLog", bindLog)

  (* A unit's exports, at every depth: each one's key, its static layer's
     hash, and the hash of both layers, which is what a usage of it holds. In
     the order of the names; a unit whose static hashes are the same in
     analysis and in batch is one the editor and a compile can share *)
  fun exportHashes ({unit, delta, directives, sigs, funs, ...} : result) : (string * string * string) list =
    let
      val id = #identity unit
      val lines = ref []
      fun line (k, f : unit -> string) =
        let
          val () = scratch := StampTable.table 16
          val full = f ()
        in lines := (k, inStatic f, full) :: !lines end
      fun walk (prefix, Env.Env {vals, tys, strs, ...}) =
        (StringMap.appi (fn (n, v) => line ("v " ^ prefix ^ n, fn () => hashed "v" (fn w => fpVal (w, IntMap.empty, v)))) vals;
         StringMap.appi (fn (n, t) => line ("t " ^ prefix ^ n, fn () => hashed "t" (fn w => fpTyStr (w, IntMap.empty, t)))) tys;
         StringMap.appi (fn (n, c) => (line ("s " ^ prefix ^ n, fn () => fpEnv ((id, prefix ^ n ^ "."), c));
                                       walk (prefix ^ n ^ ".", c))) strs)
      val () = walk ("", delta)
      val () = List.app (fn (n, f) => line ("fix " ^ n, fn () => case f of
                                                                   Fixity.Nonfix => "nonfix"
                                                                 | Fixity.Infix p => "infix " ^ Int.toString p
                                                                 | Fixity.Infixr p => "infixr " ^ Int.toString p)) directives
      val () = List.app (fn n => case StringMap.find (!Elaborate.sigs, n) of
                                   SOME sg => line ("sig " ^ n, fn () => byReference (fn () => fpSigma sg))
                                 | NONE => ()) sigs
      val () = List.app (fn n => case StringMap.find (!Elaborate.funs, n) of
                                   SOME f => line ("fun " ^ n, fn () => getOpt (byReference (fn () => fpFunctor f), ""))
                                 | NONE => ()) funs
    in List.rev (!lines) end

  fun dumpLayers (r as {unit, ...} : result) : unit =
    case !layerDump of
      NONE => ()
    | SOME dir =>
        let
          val out = TextIO.openOut (OS.Path.joinDirFile {dir = dir, file = String.map (fn #"/" => #"%" | #":" => #"%" | c => c) (#name unit)})
        in
          List.app (fn (k, s, f) => TextIO.output (out, k ^ "\t" ^ s ^ "\t" ^ f ^ "\n")) (exportHashes r);
          TextIO.output (out, "UNIT\t" ^ #static r ^ "\t" ^ #identity unit ^ "\t"
                              ^ (case #sizes r of (a, b, c) => String.concatWith " " (List.map Int.toString [a, b, c])) ^ "\n");
          TextIO.closeOut out
        end

  (* ---- the fingerprint oracle (the build-system roadmap's D20 and M5) ----

     RUNE_FP_ORACLE=FILE: of each value, type and structure a unit binds, as
     it is bound, each field changed alone (perturbVal, perturbTy, perturbEnv,
     generated from the description of the codecs, tools/codecs/compiler.sml,
     with the other values below) moves both layers' fingerprints where the
     description marks it in both, the full one alone where it marks it in
     that alone (an anchor, a fact of the tables), and neither where it
     leaves it out; and the sameness of two bindings says they differ where
     the description has it compare the field, and not where it leaves it
     out. So does each fact the compiler's tables hold of a value, changed
     alone, for the full fingerprint (valFacts), and of a type name the unit
     declares its equality, its constructors and its realisation
     (definition): what a fingerprint reads by hand. FILE gets a line for
     each check, ok or FAIL, with the unit, the binding's key, what was
     changed and what moved. The tables are as they were after it. *)

  (* other types than t: a function of it, and t with its first type
     variable of the other equality (issue 16) *)
  fun otherTypes (t : T.ty) : T.ty list =
    let
      val flipped = ref false
      fun flip t =
        case T.prune t of
          T.TVar (ref (T.Unbound {id, level, kind, eq})) =>
            if !flipped then t else (flipped := true; T.TVar (ref (T.Unbound {id = id, level = level, kind = kind, eq = not eq})))
        | T.TCon (c, args) => T.TCon (c, List.map flip args)
        | T.TRecord fs => T.TRecord (List.map (fn (l, a) => (l, flip a)) fs)
        | T.TArrow (a, b) => let val a' = flip a in T.TArrow (a', flip b) end
        | t' => t'
      val f = flip t
    in T.TArrow (t, t) :: (if !flipped then [f] else []) end
  (* another type name, built in *)
  fun otherTycon (c : T.tycon) : T.tycon = if #stamp c = #stamp T.intTycon then T.boolTycon else T.intTycon
  fun otherOrigin (origin : Env.origin) : Env.origin =
    case origin of
      Env.Unknown => Env.Named {unit = "oracle", kind = "v", name = "oracle", span = {file = "oracle", start = 0, stop = 0}}
    | _ => Env.Unknown

  (* a type function, a constructor's information, an exception's, a value's
     status, a type's, an environment's, each changed in one field: what was
     changed, what of the fingerprint should move (2 both layers', 1 the
     full one's, 0 neither) and of the sameness (2 says another, 1 may not,
     0 says the same), and the value (tools/codecs/compiler.sml) *)
  (* ---- generated by bin/rune-codecs from tools/codecs/compiler.sml (make codecs): changes for the fingerprint oracle ---- *)
  fun perturbTyfcn (v : T.tyfcn) : (string * int * int * T.tyfcn) list =
    case v of
      T.TName c' =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("T.TName.c" ^ l_1, Int.min (2, f_2), Int.min (2, s_3), T.TName z_4)) (List.map (fn y_5 => ("", 2, 2, y_5)) ([otherTycon c']))]
    | T.TAbbrev (ids', t') =>
        List.concat
         [List.map (fn (l_6, f_7, s_8, z_9) => ("T.TAbbrev.ids" ^ l_6, Int.min (2, f_7), Int.min (2, s_8), T.TAbbrev (z_9, t'))) ((case List.rev ids' of _ :: r => [("[-1]", 2, 2, List.rev r)] | [] => [])),
          List.map (fn (l_10, f_11, s_12, z_13) => ("T.TAbbrev.t" ^ l_10, Int.min (2, f_11), Int.min (2, s_12), T.TAbbrev (ids', z_13))) (List.map (fn y_14 => ("", 2, 2, y_14)) (otherTypes t'))]

  and perturbConinfo (v : Ast.coninfo) : (string * int * int * Ast.coninfo) list =
    case v of
      {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'} =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("name" ^ l_1, Int.min (2, f_2), Int.min (2, s_3), {name = z_4, tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'})) (List.map (fn y_5 => ("", 2, 2, y_5)) ([name' ^ "'"])),
          List.map (fn (l_6, f_7, s_8, z_9) => ("tag" ^ l_6, Int.min (2, f_7), Int.min (2, s_8), {name = name', tag = z_9, hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'})) (List.map (fn y_10 => ("", 2, 2, y_10)) ([tag' + 1])),
          List.map (fn (l_11, f_12, s_13, z_14) => ("hasArg" ^ l_11, Int.min (0, f_12), Int.min (0, s_13), {name = name', tag = tag', hasArg = z_14, ncons = ncons', isRef = isRef', stamp = stamp', siblings = siblings'})) (List.map (fn y_15 => ("", 2, 2, y_15)) ([not hasArg'])),
          List.map (fn (l_16, f_17, s_18, z_19) => ("ncons" ^ l_16, Int.min (0, f_17), Int.min (0, s_18), {name = name', tag = tag', hasArg = hasArg', ncons = z_19, isRef = isRef', stamp = stamp', siblings = siblings'})) (List.map (fn y_20 => ("", 2, 2, y_20)) ([ncons' + 1])),
          List.map (fn (l_21, f_22, s_23, z_24) => ("isRef" ^ l_21, Int.min (0, f_22), Int.min (0, s_23), {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = z_24, stamp = stamp', siblings = siblings'})) (List.map (fn y_25 => ("", 2, 2, y_25)) ([not isRef'])),
          List.map (fn (l_26, f_27, s_28, z_29) => ("stamp" ^ l_26, Int.min (0, f_27), Int.min (0, s_28), {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = z_29, siblings = siblings'})) (List.map (fn y_30 => ("", 2, 2, y_30)) ([stamp' + 1])),
          List.map (fn (l_31, f_32, s_33, z_34) => ("siblings" ^ l_31, Int.min (0, f_32), Int.min (0, s_33), {name = name', tag = tag', hasArg = hasArg', ncons = ncons', isRef = isRef', stamp = stamp', siblings = z_34})) ((case List.rev siblings' of _ :: r => [("[-1]", 2, 2, List.rev r)] | [] => []))]

  and perturbExninfo (v : Ast.exninfo) : (string * int * int * Ast.exninfo) list =
    case v of
      {name = name', hasArg = hasArg', stamp = stamp', isGlobal = isGlobal', builtin = builtin'} =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("name" ^ l_1, Int.min (0, f_2), Int.min (0, s_3), {name = z_4, hasArg = hasArg', stamp = stamp', isGlobal = isGlobal', builtin = builtin'})) (List.map (fn y_5 => ("", 2, 2, y_5)) ([name' ^ "'"])),
          List.map (fn (l_6, f_7, s_8, z_9) => ("hasArg" ^ l_6, Int.min (0, f_7), Int.min (0, s_8), {name = name', hasArg = z_9, stamp = stamp', isGlobal = isGlobal', builtin = builtin'})) (List.map (fn y_10 => ("", 2, 2, y_10)) ([not hasArg'])),
          List.map (fn (l_11, f_12, s_13, z_14) => ("stamp" ^ l_11, Int.min (2, f_12), Int.min (2, s_13), {name = name', hasArg = hasArg', stamp = z_14, isGlobal = isGlobal', builtin = builtin'})) (List.map (fn y_15 => ("", 1, 2, y_15)) ([stamp' + 1])),
          List.map (fn (l_16, f_17, s_18, z_19) => ("isGlobal" ^ l_16, Int.min (0, f_17), Int.min (0, s_18), {name = name', hasArg = hasArg', stamp = stamp', isGlobal = z_19, builtin = builtin'})) (List.map (fn y_20 => ("", 2, 2, y_20)) ([not isGlobal'])),
          List.map (fn (l_21, f_22, s_23, z_24) => ("builtin" ^ l_21, Int.min (0, f_22), Int.min (0, s_23), {name = name', hasArg = hasArg', stamp = stamp', isGlobal = isGlobal', builtin = z_24})) ((case builtin' of SOME _ => [("[none]", 2, 2, NONE)] | NONE => []))]

  and perturbVal (v : Env.valstatus) : (string * int * int * Env.valstatus) list =
    case v of
      Env.Val {scheme = scheme', stamp = stamp', global = global'} =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("Env.Val.scheme" ^ l_1, Int.min (2, f_2), Int.min (0, s_3), Env.Val {scheme = z_4, stamp = stamp', global = global'})) (List.map (fn y_5 => ("", 2, 2, y_5)) (otherTypes scheme')),
          List.map (fn (l_6, f_7, s_8, z_9) => ("Env.Val.stamp" ^ l_6, Int.min (1, f_7), Int.min (2, s_8), Env.Val {scheme = scheme', stamp = z_9, global = global'})) (List.map (fn y_10 => ("", 1, 2, y_10)) ([stamp' + 1])),
          List.map (fn (l_11, f_12, s_13, z_14) => ("Env.Val.global" ^ l_11, Int.min (0, f_12), Int.min (0, s_13), Env.Val {scheme = scheme', stamp = stamp', global = z_14})) (List.map (fn y_15 => ("", 2, 2, y_15)) ([not global']))]
    | Env.Con {scheme = scheme', info = info'} =>
        List.concat
         [List.map (fn (l_16, f_17, s_18, z_19) => ("Env.Con.scheme" ^ l_16, Int.min (2, f_17), Int.min (1, s_18), Env.Con {scheme = z_19, info = info'})) (List.map (fn y_20 => ("", 2, 2, y_20)) (otherTypes scheme')),
          List.map (fn (l_21, f_22, s_23, z_24) => ("Env.Con.info" ^ l_21, Int.min (2, f_22), Int.min (2, s_23), Env.Con {scheme = scheme', info = z_24})) (List.map (fn (l_25, f_26, s_27, y_28) => ("." ^ l_25, f_26, s_27, y_28)) (perturbConinfo info'))]
    | Env.Exn {ty = ty', info = info'} =>
        List.concat
         [List.map (fn (l_29, f_30, s_31, z_32) => ("Env.Exn.ty" ^ l_29, Int.min (2, f_30), Int.min (0, s_31), Env.Exn {ty = z_32, info = info'})) (List.map (fn y_33 => ("", 2, 2, y_33)) (otherTypes ty')),
          List.map (fn (l_34, f_35, s_36, z_37) => ("Env.Exn.info" ^ l_34, Int.min (2, f_35), Int.min (2, s_36), Env.Exn {ty = ty', info = z_37})) (List.map (fn (l_38, f_39, s_40, y_41) => ("." ^ l_38, f_39, s_40, y_41)) (perturbExninfo info'))]
    | Env.Prim {scheme = scheme', name = name'} =>
        List.concat
         [List.map (fn (l_42, f_43, s_44, z_45) => ("Env.Prim.scheme" ^ l_42, Int.min (2, f_43), Int.min (2, s_44), Env.Prim {scheme = z_45, name = name'})) (List.map (fn y_46 => ("", 2, 2, y_46)) (otherTypes scheme')),
          List.map (fn (l_47, f_48, s_49, z_50) => ("Env.Prim.name" ^ l_47, Int.min (2, f_48), Int.min (2, s_49), Env.Prim {scheme = scheme', name = z_50})) (List.map (fn y_51 => ("", 2, 2, y_51)) ([name' ^ "'"]))]
    | Env.ConAsVal {scheme = scheme', info = info'} =>
        List.concat
         [List.map (fn (l_52, f_53, s_54, z_55) => ("Env.ConAsVal.scheme" ^ l_52, Int.min (2, f_53), Int.min (1, s_54), Env.ConAsVal {scheme = z_55, info = info'})) (List.map (fn y_56 => ("", 2, 2, y_56)) (otherTypes scheme')),
          List.map (fn (l_57, f_58, s_59, z_60) => ("Env.ConAsVal.info" ^ l_57, Int.min (2, f_58), Int.min (2, s_59), Env.ConAsVal {scheme = scheme', info = z_60})) (List.map (fn (l_61, f_62, s_63, y_64) => ("." ^ l_61, f_62, s_63, y_64)) (perturbConinfo info'))]
    | Env.ExnAsVal {ty = ty', info = info'} =>
        List.concat
         [List.map (fn (l_65, f_66, s_67, z_68) => ("Env.ExnAsVal.ty" ^ l_65, Int.min (2, f_66), Int.min (0, s_67), Env.ExnAsVal {ty = z_68, info = info'})) (List.map (fn y_69 => ("", 2, 2, y_69)) (otherTypes ty')),
          List.map (fn (l_70, f_71, s_72, z_73) => ("Env.ExnAsVal.info" ^ l_70, Int.min (2, f_71), Int.min (2, s_72), Env.ExnAsVal {ty = ty', info = z_73})) (List.map (fn (l_74, f_75, s_76, y_77) => ("." ^ l_74, f_75, s_76, y_77)) (perturbExninfo info'))]

  and perturbTy (v : Env.tystatus) : (string * int * int * Env.tystatus) list =
    case v of
      Env.TyStr {fcn = fcn', cons = cons'} =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("Env.TyStr.fcn" ^ l_1, Int.min (2, f_2), Int.min (2, s_3), Env.TyStr {fcn = z_4, cons = cons'})) (List.map (fn (l_5, f_6, s_7, y_8) => ("." ^ l_5, f_6, s_7, y_8)) (perturbTyfcn fcn')),
          List.map (fn (l_9, f_10, s_11, z_12) => ("Env.TyStr.cons" ^ l_9, Int.min (2, f_10), Int.min (2, s_11), Env.TyStr {fcn = fcn', cons = z_12})) ((case List.rev cons' of _ :: r => [("[-1]", 2, 2, List.rev r)] | [] => []))]

  and perturbEnv (v : Env.env) : (string * int * int * Env.env) list =
    case v of
      Env.Env {vals = vals', tys = tys', strs = strs', origins = origins'} =>
        List.concat
         [List.map (fn (l_1, f_2, s_3, z_4) => ("Env.Env.vals" ^ l_1, Int.min (2, f_2), Int.min (2, s_3), Env.Env {vals = z_4, tys = tys', strs = strs', origins = origins'})) ((case StringMap.firsti vals' of SOME (k, _) => [("[-" ^ k ^ "]", 2, 2, StringMap.remove (vals', k))] | NONE => [])),
          List.map (fn (l_5, f_6, s_7, z_8) => ("Env.Env.tys" ^ l_5, Int.min (2, f_6), Int.min (2, s_7), Env.Env {vals = vals', tys = z_8, strs = strs', origins = origins'})) ((case StringMap.firsti tys' of SOME (k, _) => [("[-" ^ k ^ "]", 2, 2, StringMap.remove (tys', k))] | NONE => [])),
          List.map (fn (l_9, f_10, s_11, z_12) => ("Env.Env.strs" ^ l_9, Int.min (2, f_10), Int.min (2, s_11), Env.Env {vals = vals', tys = tys', strs = z_12, origins = origins'})) ((case StringMap.firsti strs' of SOME (k, _) => [("[-" ^ k ^ "]", 2, 2, StringMap.remove (strs', k))] | NONE => [])),
          List.map (fn (l_13, f_14, s_15, z_16) => ("Env.Env.origins" ^ l_13, Int.min (0, f_14), Int.min (2, s_15), Env.Env {vals = vals', tys = tys', strs = strs', origins = z_16})) ((case StringMap.firsti origins' of SOME (k, _) => [("[-" ^ k ^ "]", 2, 2, StringMap.remove (origins', k))] | NONE => []))]
  (* ---- end of changes for the fingerprint oracle ---- *)

  fun fpOracle ({unit, delta, ...} : result) : unit =
    case !oracleFile of
      NONE => ()
    | SOME file =>
        let
          val out = TextIO.openAppend file
          fun say (key, label, ok, what) =
            TextIO.output (out, String.concatWith "\t" [if ok then "ok" else "FAIL", #name unit, key, label, what] ^ "\n")
          (* x's fingerprints, the static layer's and the full one *)
          fun both (f : unit -> string) : string * string =
            let val () = scratch := StampTable.table 16 val full = f () in (inStatic f, full) end
          fun moved b = if b then "moved" else "held"
          fun judge (key, label, level, (s0, f0) : string * string, (s1, f1) : string * string) =
            let
              val (sm, fm) = (s0 <> s1, f0 <> f1)
              val ok = case level of 2 => sm andalso fm | 1 => not sm andalso fm | _ => not sm andalso not fm
            in say (key, label, ok, "fingerprint " ^ Int.toString level ^ ": static " ^ moved sm ^ ", full " ^ moved fm) end
          fun judgeSame (key, label, level, same) =
            if level = 1 then ()
            else say (key, label, (level = 2) = not same, "sameness " ^ Int.toString level ^ ": " ^ (if same then "the same" else "another"))
          fun check (key : string, fp : 'a -> unit -> string, same : 'a * 'a -> bool, changed : 'a -> (string * int * int * 'a) list, x : 'a) =
            let val base = both (fp x)
            in List.app (fn (label, fl, sl, x') => (judge (key, label, fl, base, both (fp x')); judgeSame (key, label, sl, same (x, x'))))
                        (changed x) end
          fun valFp v () = hashed "v" (fn w => fpVal (w, IntMap.empty, v))
          fun tyFp t () = hashed "t" (fn w => fpTyStr (w, IntMap.empty, t))
          fun envFp en () = hashed "env" (fn w => fpEnvInto (w, IntMap.empty, en))
          (* what a unit that names a global says of it in its identity
             (importStamp), the hash it keeps for the compile put aside *)
          fun importFp stamp =
            let val kept = !stampFps
                val () = stampFps := StampTable.table 1
                val f = importStamp stamp handle e => (stampFps := kept; raise e)
            in stampFps := kept; f end
          (* a fact of the tables, changed (apply) and changed back (undo):
             of a value's fingerprint, and of a unit's identity that has the
             value from a unit before it *)
          fun fact (key, label, stamp, v, base, import, apply, undo) =
            let
              val () = apply ()
              val (x, i) = (both (valFp v), importFp stamp) handle e => (undo (); raise e)
              val () = undo ()
            in
              judge (key, "facts." ^ label, 1, base, x);
              say (key, "import." ^ label, i <> import, "an import's: " ^ moved (i <> import))
            end
          fun intTable (t : 'a StampTable.table, k : int, other : 'a) =
            let val old = StampTable.find (t, k)
            in (fn () => (case old of SOME _ => StampTable.removeRange (t, k, k + 1) | NONE => StampTable.insert (t, k, other)),
                fn () => (StampTable.removeRange (t, k, k + 1); Option.app (fn x => StampTable.insert (t, k, x)) old)) end
          fun intMap (m : 'a IntMap.map ref, k : int, other : 'a) =
            let val old = !m
            in (fn () => m := (case IntMap.find (old, k) of SOME _ => IntMap.remove (old, k) | NONE => IntMap.insert (old, k, other)),
                fn () => m := old) end
          fun facts (key, v) =
            case v of
              Env.Val {stamp, ...} =>
                let
                  val base = both (valFp v)
                  val import = importFp stamp
                  fun one (label, (apply, undo)) = fact (key, label, stamp, v, base, import, apply, undo)
                in
                  one ("primAliases", intMap (Translate.primAliases, stamp, "oracle"));
                  one ("knownBefore", intMap (Lower.knownBefore, stamp, ()));
                  one ("setAgain", intTable (Ty.setAgain, stamp, ()));
                  one ("effects", intTable (!Effects.imported, stamp, Effects.top));
                  one ("globalAliases", intTable (!Expand.globalAliases, stamp, stamp + 1));
                  one ("primGlobals", intTable (!Expand.primGlobals, stamp, "oracle"));
                  one ("across", intTable (!Workers.across, stamp, (stamp, Workers.Levels 2)));
                  one ("constantsBefore", intTable (!Simplify.constantsBefore, stamp, Mid.Con0 (0, Ty.bool)));
                  (* the body of a function the units after it copy *)
                  if isSome (StampTable.find (!Expand.importedValues, stamp))
                  then one ("inlineHashes", intTable (!inlineHashes, stamp, "oracle")) else ()
                end
            | _ => ()
          (* of a type name the unit declares *)
          fun own (c : T.tycon) =
            #stamp c >= Vector.sub (#base unit, kTycon) andalso #stamp c < Vector.sub (#base unit, kTycon) + Vector.sub (#count unit, kTycon)
          fun definitions (key, Env.TyStr {fcn, ...}) =
            case fcn of
              T.TName c =>
                if not (own c) then ()
                else
                  let
                    val s = #stamp c
                    fun defFp c' () = hashed "tycon" (fn w => definition (w, IntMap.empty, c'))
                    val base = both (defFp c)
                    fun changed (label, level, (apply, undo)) =
                      let val () = apply () val x = both (defFp c) handle e => (undo (); raise e)
                      in undo (); judge (key, "definition." ^ label, level, base, x) end
                  in
                    judge (key, "definition.eq", 2, base, both (defFp {name = #name c, stamp = s, arity = #arity c, eq = not (#eq c)}));
                    (case StampTable.find (Ty.realizations, s) of
                       SOME f => changed ("realisation", 1, intTable (Ty.realizations, s, f))
                     | NONE => ());
                    (case IntMap.find (!Elaborate.dataCons, s) of
                       SOME (_ :: rest) => changed ("constructors", 2, intMap (Elaborate.dataCons, s, rest))
                     | _ => ())
                  end
            | _ => ()
          fun walk (prefix, Env.Env {vals, tys, strs, ...}) =
            (StringMap.appi (fn (n, v) => (check ("v " ^ prefix ^ n, valFp, sameVal, perturbVal, v); facts ("v " ^ prefix ^ n, v))) vals;
             StringMap.appi (fn (n, t) => (check ("t " ^ prefix ^ n, tyFp, sameTy, perturbTy, t); definitions ("t " ^ prefix ^ n, t))) tys;
             StringMap.appi (fn (n, s) => (check ("s " ^ prefix ^ n, envFp, sameEnv, perturbEnv, s); walk (prefix ^ n ^ ".", s))) strs)
        in
          walk ("", delta) handle e => (TextIO.closeOut out; raise e);
          TextIO.closeOut out
        end

  fun bind (r as {unit, delta, directives, sigs, funs, overloads, ...} : result) : unit =
    let
      val () = dumpLayers r
      val () = fpOracle r
      val id = #identity unit
      fun put (kind, names) = List.app (fn n => (binders := StringMap.insert (!binders, kind ^ " " ^ n, id);
                                                 bindLog := (kind ^ " " ^ n) :: !bindLog)) names
    in
      put ("v", StringMap.keys (Env.vals delta));
      put ("t", StringMap.keys (Env.tys delta));
      put ("s", StringMap.keys (Env.strs delta));
      put ("fix", List.map #1 directives);
      put ("sig", sigs);
      put ("fun", funs);
      (* the types whose overloading it registered, by their names: a unit
         that resolved an operator or a constant at one used it, though it
         may never have named the unit (WideString.string, which
         widestring.sml registers and an earlier unit declares) *)
      put ("o", List.mapPartial (fn s => stableName (kTycon, s)) overloads)
    end

  (* ---- an entry against units it was not written against ---- *)

  (* What the incremental roadmap's M6 (the third part, step 3) loads an
     entry with whose usages hold and whose pickle names units the session
     has not -- a unit that changed since, which its usages held of all the
     same, by fingerprint: for each, the unit of the session of the same
     name, and each name of the old one, by kind and number, that name of
     the new one that the old's path reaches (oldPaths: what the cache keeps
     of an identity, pathsOf). A name with no path, or no name at its path
     in the new, is no remapping of it, and an entry that names it is a
     miss (rname). *)
  type remap = (string * loaded * int IntMap.map vector) list   (* the old identity, the new unit, its names *)

  (* What a pickle keeps before its basis and in no identity (write), for
     whoever reads one, the compiler library among them: what its compile
     used of each kind, the hash of its source, the mode that was read in,
     and where in the sources the functions a later unit copies are. *)
  fun preamble (r : P.reader) : {used : int vector, source : string, mode : string, offsets : int list} =
    let
      val used = Vector.tabulate (3, fn _ => P.rnat r)
      val source = P.rstring r
      val mode = P.rstring r
      val offsets = P.rlist P.rnat r
    in {used = used, source = source, mode = mode, offsets = offsets} end

  (* how the basis after it begins: with this format, written by a compiler
     whose hash gives this one's values, without which its identities and
     fingerprints are not this one's (Pickle.probe) *)
  fun begins (r : P.reader) : unit =
    let
      val () = if P.rbytes (r, 3) = magic then () else raise P.Bad "not a unit's basis"
      val () = if P.rnat r = version then () else raise P.Bad "a basis of another version"
      val () = if P.rstring r = P.probe () then () else raise P.Bad "a basis made by a compiler whose hash differs"
    in () end

  (* the identities of the units a pickle names, from its header *)
  fun namedBy (pickle : string) : string list =
    let
      val r = P.reader pickle
      val _ = preamble r
      val () = begins r
      val _ = P.rstring r   (* its name *)
      val _ = P.rstring r   (* its identity's hash *)
      val _ = P.rstring r   (* its static layer's *)
    in P.rlist P.rstring r end

  (* whether every usage holds by its binder and the entry's basis names
     only units of the session: an entry that needs nothing remapped. An
     identity moves with what it names, so a unit of the session may be the
     one its usages name and the units its basis names, by what they
     were, be others *)
  fun exactEntry (us : (string * string) list, pickle : string) : bool =
    exact us andalso (List.all (fn i => isSome (loadedAs i)) (namedBy pickle)
                      (* what is wrong with its bytes, loading it says *)
                      handle P.Bad _ => true)

  val nameOf = nameOfIdentity

  (* the units an entry's code names other than itself *)
  fun namedByCode (u : Link.unitCode) : string list =
    List.foldl (fn ({unit, ...} : Link.key, acc) =>
                  if unit = #unit Link.nextKey orelse unit = #identity u orelse List.exists (fn i => i = unit) acc then acc
                  else unit :: acc)
               [] (List.map #1 (#globals u) @ List.map #2 (#imports u))

  (* Whether an entry may be loaded against a unit other than one it names:
     not in a program that may load units while it runs (Main), which names
     its units in its file as a build from source does, for a unit loaded
     into it -- compiled from source -- to find them by *)
  val remapAllowed = ref true
  val () = CompilerState.cellRoot ("UnitBasis.remapAllowed", remapAllowed)

  (* the remapping that loads an entry -- its basis pickle, its code u -- in
     the session, or Missing: of every unit either names *)
  fun remappingOf (named : string list, oldPaths : string -> (int * int * string) list option) : remap =
    if not (!remapAllowed) then [] else
    List.mapPartial
      (fn i =>
         if isSome (loadedAs i) then NONE
         else
           let
             val name = nameOf i
             val new = case List.find (fn (l : loaded) => #name l = name) (!units) of
                         SOME l => l
                       | NONE => raise Missing (i ^ " (no unit of its name)")
             val ps = case oldPaths i of SOME ps => ps | NONE => raise Missing (i ^ " (nothing kept of it)")
             val maps = Array.array (3, IntMap.empty)
             fun add (k, n, p) =
               case Option.mapPartial (fn reached => StringMap.find (reached, pathKey (k, p))) (StringMap.find (!byPath, #identity new)) of
                 SOME s => Array.update (maps, k, IntMap.insert (Array.sub (maps, k), n, s))
               | NONE => ()
           in List.app add ps; SOME (i, new, Array.vector maps) end)
      named
  fun remapping (pickle : string, u : Link.unitCode, oldPaths : string -> (int * int * string) list option) : remap =
    remappingOf (List.foldl (fn (i, acc) => if List.exists (fn j => j = i) acc then acc else acc @ [i])
                            (namedBy pickle) (namedByCode u), oldPaths)
  (* the same, of an entry with a basis and no code *)
  fun remappingBasis (pickle : string, oldPaths : string -> (int * int * string) list option) : remap =
    remappingOf (namedBy pickle, oldPaths)

  (* an entry's code, its keys of a remapped unit's names made the new
     unit's, or Missing where one has no new name *)
  fun remapKeys (u : Link.unitCode, remap : remap) : Link.unitCode =
    if List.null remap then u
    else
      let
        fun key (k as {unit, number} : Link.key) =
          case List.find (fn (i, _, _) => i = unit) remap of
            NONE => k
          | SOME (_, new, maps) =>
              (case IntMap.find (Vector.sub (maps, kStamp), number) of
                 SOME s => {unit = #identity new, number = s - Vector.sub (#base new, kStamp)}
               | NONE => raise Missing (unit ^ " (a name no path of it reaches)"))
      in
        {code = #code u, identity = #identity u,provenance= #provenance u, globals = List.map (fn (k, ix) => (key k, ix)) (#globals u),
         imports = List.map (fn (ix, k) => (ix, key k)) (#imports u), exports = #exports u}
      end

  (* An identity no unit of the session has: identity, or else identity~2,
     identity~3, ...: for a unit loaded again where it is loaded already --
     the same text against the same units, as a file the REPL uses again --
     whose globals must be its own, as a structure that names the first
     unit's must keep naming them. Its name is the same (nameOf). *)
  fun unused (identity : string) : string =
    let
      fun taken i = isSome (StringMap.find (!byIdentity, i))
      fun go n = let val i = identity ^ "~" ^ Int.toString n in if taken i then go (n + 1) else i end
    in if taken identity then go 2 else identity end

  (* code compiled as one unit, its own keys made those of the unit of
     identity to, as it is linked when it is loaded under another identity
     than its entry's (unused) *)
  fun renamed (u : Link.unitCode, to : string) : Link.unitCode =
    if #identity u = to then u
    else
      let
        fun key (k as {unit, number} : Link.key) = if unit = #identity u then {unit = to, number = number} else k
      in
        {code = #code u, identity = to, provenance = #provenance u, globals = List.map (fn (k, ix) => (key k, ix)) (#globals u),
         imports = List.map (fn (ix, k) => (ix, key k)) (#imports u), exports = #exports u}
      end

  (* ---- the path index (the build-system roadmap's M20; Env.beyond) ----

     The path a type is printed by is the least, by Env.compareKeys, of the
     paths the whole environment has to it (Env.pathOf), and each top-level
     name's paths are its binder's alone. So a unit's paths, worked out once
     from what it declared, say what each of its top-level type and
     structure names reaches, and a view (lazyView) that holds a few units'
     names prints a type as the whole environment would: by the least of
     its own paths and those of the names it does not hold that their
     binders' paths have (beyondWith). *)
  (* a top-level name's key ("t n", "s S"), a type name it reaches by its
     stable name (stableName), and the least key of a path there to it *)
  type unitPath = string * string * Env.pathKey
  (* whether the units loaded have their paths worked out: an analysis whose
     units are loaded by need *)
  val indexPaths = ref false
  val () = CompilerState.cellRoot ("UnitBasis.indexPaths", indexPaths)
  (* each loaded unit's paths, by its identity *)
  val unitPathsOf : unitPath list StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.unitPathsOf", unitPathsOf)
  (* the paths of the units loaded, by the stamp of the type they reach:
     its top-level name's key, the unit's identity, the key *)
  val pathIndex : (string * string * Env.pathKey) list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.pathIndex", pathIndex)

  (* a unit's paths, from what it declared, its names in the session's
     ranges (a unit loaded) *)
  fun unitPaths (delta : Env.env) : unitPath list =
    let
      val found = ref []
      fun note (key, stamp, k) = case stableName (kTycon, stamp) of SOME s => found := (key, s, k) :: !found | NONE => ()
      (* each type name at most once under a name: its least key *)
      fun tycon (Env.TyStr {fcn, ...}) = T.fcnIsName fcn
      fun top (n, ts) =
        case tycon ts of
          SOME c => if n = #name c orelse not (String.isPrefix "_" n) then note ("t " ^ n, #stamp c, Env.pathKey (#name c, [], n)) else ()
        | NONE => ()
      fun under (s, e) =
        let
          val least : Env.pathKey IntMap.map ref = ref IntMap.empty
          fun offer (stamp, k) =
            case IntMap.find (!least, stamp) of
              SOME old => if Env.compareKeys (k, old) = LESS then least := IntMap.insert (!least, stamp, k) else ()
            | NONE => least := IntMap.insert (!least, stamp, k)
          fun level ([], _) = ()
            | level (_, 0) = ()
            | level (envs : (string list * Env.env) list, depth : int) =
                (List.app (fn (p, e) =>
                             (* in an environment, a type's own name, and the
                                first other in order (Env.leastBelow) *)
                             let val others = ref IntMap.empty
                             in StringMap.appi (fn (n, ts) =>
                                                  case tycon ts of
                                                    SOME c =>
                                                      if n = #name c then offer (#stamp c, Env.pathKey (#name c, p, n))
                                                      else if String.isPrefix "_" n orelse IntMap.member (!others, #stamp c) then ()
                                                      else (others := IntMap.insert (!others, #stamp c, ());
                                                            offer (#stamp c, Env.pathKey (#name c, p, n)))
                                                  | NONE => ()) (Env.tys e)
                             end) envs;
                 level (List.concat (List.map (fn (p, e) => StringMap.foldri (fn (n, x, acc) => (p @ [n], x) :: acc) [] (Env.strs e))
                                              envs),
                        depth - 1))
        in level ([([s], e)], 4); IntMap.appi (fn (stamp, k) => note ("s " ^ s, stamp, k)) (!least) end
    in
      StringMap.appi top (Env.tys delta);
      StringMap.appi under (Env.strs delta);
      List.rev (!found)
    end

  (* a type name's stamp in the session, by its stable name *)
  fun stampOfStable (s : string) : int option =
    if String.isPrefix "b" s andalso not (String.isSubstring "#" s) then Int.fromString (String.extract (s, 1, NONE))
    else
      case List.rev (String.fields (fn c => c = #"#") s) of
        n :: (rest as _ :: _) =>
          (case (Int.fromString n, loadedAs (String.concatWith "#" (List.rev rest))) of
             (SOME i, SOME u) => if i < Vector.sub (#count u, kTycon) then SOME (Vector.sub (#base u, kTycon) + i) else NONE
           | _ => NONE)
      | _ => NONE

  (* a unit's paths entered: by its identity, and by the stamps they reach *)
  fun enterPaths (identity : string, paths : unitPath list) : unit =
    (unitPathsOf := StringMap.insert (!unitPathsOf, identity, paths);
     List.app (fn (key, s, k) =>
                 case stampOfStable s of
                   SOME stamp => pathIndex := IntMap.insert (!pathIndex, stamp, (key, identity, k)
                                                                              :: getOpt (IntMap.find (!pathIndex, stamp), []))
                 | NONE => ()) paths)
  fun pathsOfUnit (identity : string) : unitPath list option = StringMap.find (!unitPathsOf, identity)
  (* the gone units' paths out *)
  fun forgetPaths (dead : unit StringMap.map) : unit =
    (unitPathsOf := StringMap.filteri (fn (i, _) => not (StringMap.member (dead, i))) (!unitPathsOf);
     pathIndex := IntMap.foldli (fn (stamp, l, m) =>
                                   case List.filter (fn (_, i, _) => not (StringMap.member (dead, i))) l of
                                     [] => m
                                   | kept => IntMap.insert (m, stamp, kept)) IntMap.empty (!pathIndex))

  (* What lies beyond env (Env.beyond) where binders say what the whole
     environment's top-level names are: of those env has not, the least key
     of the paths their binders' units have to the type *)
  fun beyondWith (b : string StringMap.map, index : (string * string * Env.pathKey) list IntMap.map)
                 (env : Env.env, c : T.tycon) : Env.pathKey option =
    case IntMap.find (index, #stamp c) of
      NONE => NONE
    | SOME entries =>
        let
          fun held key =
            case String.fields (fn ch => ch = #" ") key of
              ["t", n] => StringMap.member (Env.tys env, n)
            | ["s", n] => StringMap.member (Env.strs env, n)
            | _ => true
        in
          List.foldl (fn ((key, identity, k), best) =>
                        if StringMap.find (b, key) = SOME identity andalso not (held key) then Env.leastKey (best, SOME k) else best)
                     NONE entries
        end
  (* as the binders and the units loaded are now *)
  fun beyondNow () : Env.env * T.tycon -> Env.pathKey option = beyondWith (!binders, !pathIndex)

  (* ---- the warm path (the build-system roadmap's D25, a and d) ----

     A session may take a unit from the cache without loading its basis
     (lightLoad): where every usage of its entry holds by its binder, what
     the entry's compile read is what a compile now would read, and the
     unit is only registered -- its identity, the ranges of its names -- and
     its names bound by the keys its basis binds (bindKeys, which the cache
     keeps by its identity). Its basis is deferred, and loaded (materialise)
     when a later unit's compile or a hit that is not light reads it: the
     units of what that unit names, all the units their bases name in turn,
     and every unit that registered an overloading, which a compile reads by
     no name. Such a compile sees a view (view): the initial environment,
     and of the names its text names, the binding each binder gave, which is
     what the environment of every unit before it would give for those
     names. What the compile then looked up and what it made are held to
     what was loaded (closed): a name the view did not hold, or a unit its
     basis or code names that is not loaded, and the driver compiles the
     whole build again with every basis loaded (Unviewable). Off (lazy
     false) in the REPL, the compiler library's sessions and wherever the
     driver keeps every basis; on in the library's analysis, whose views
     are lazyView's, by default (the compiler library's Analysis.lazy). *)
  (* what a view could not give, or a compile under one read outside it:
     the driver compiles again with every basis loaded *)
  exception Unviewable of string
  (* sidecar: the origins of its names, as load reads them (an analysis's) *)
  datatype lazyUnit =
    Deferred of {pickle : string, sidecar : string, file : string, at : int vector, names : string list}
  | Materialised of {delta : Env.env, sigs : (string * SigMatch.sigma) list, funs : (string * Elaborate.funinfo) list}
  val lazy = ref false
  val () = CompilerState.cellRoot ("UnitBasis.lazy", lazy)
  val lazyUnits : lazyUnit StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("UnitBasis.lazyUnits", lazyUnits)
  (* the units deferred, newest first, which materialise loads in the
     session's order *)
  val lazyOrder : string list ref = ref []
  val () = CompilerState.cellRoot ("UnitBasis.lazyOrder", lazyOrder)
  (* the units that registered an overloading *)
  val alwaysNeeded : string list ref = ref []
  val () = CompilerState.cellRoot ("UnitBasis.alwaysNeeded", alwaysNeeded)
  (* a load of a unit registered already, whose names stay where they were *)
  val lateLoading = ref false
  val () = CompilerState.cellRoot ("UnitBasis.lateLoading", lateLoading)
  (* how many were loaded late, and deferred, for --pass-stats *)
  val lateCount = ref 0
  val () = CompilerState.cellRoot ("UnitBasis.lateCount", lateCount)
  val deferredCount = ref 0
  val () = CompilerState.cellRoot ("UnitBasis.deferredCount", deferredCount)

  fun startLazy (on : bool) : unit =
    (lazy := on; lazyUnits := StringMap.empty; lazyOrder := []; alwaysNeeded := []; lateLoading := false;
     lateCount := 0; deferredCount := 0; viewKeys := NONE; unitPathsOf := StringMap.empty; pathIndex := IntMap.empty)

  (* load {pickle, sidecar, file, at}: the unit whose basis pickle is, loaded
     after the units of the session: its numbers given the names of the
     session that follow at's counters and what its compile used, its tables
     entered, its signatures, functors and overloading declared, and the
     unit registered; sidecar is what export gave beside the pickle, or ""
     for no origins; file is its source as spans name it now. Raises
     Missing where it names a unit the session has not, and Pickle.Bad
     where the bytes are not a basis. *)
  (* loadKnown (args, known, remap): known, where it is SOME, the unit's
     identity, which whoever has it need not work out again from the
     bytes: export, which just did, and an entry of the cache, which keeps
     it (functors-units, F2) *)
  fun load' ({pickle : string, sidecar : string, file : string, at : int vector}, known : string option, remap : remap) : result =
    let
      val r = P.reader pickle
      val side = if sidecar = "" then NONE else SOME (P.reader sidecar)
      val () = readingFile := file
      val {used, offsets = places, ...} = preamble r
      val offsets = ref places
      val () = begins r
      val uname = P.rstring r
      val digest = P.rstring r
      val staticDigest = P.rstring r
      val identity = case known of
                       SOME i => if String.isPrefix (uname ^ "@") i then i else raise P.Bad "another unit's identity"
                     | NONE => uname ^ "@" ^ digest
      val identities = P.rlist P.rstring r
      val us = Vector.fromList (List.map (fn i => case loadedAs i of
                                                    SOME u => u
                                                  | NONE => (case List.find (fn (o', _, _) => o' = i) remap of
                                                               SOME (_, new, _) => new
                                                             | NONE => raise Missing i)) identities)
      (* of each unit named, where it is one the pickle was not written
         against, its names by the old numbers, by kind *)
      val remaps = Vector.fromList (List.map (fn i => case List.find (fn (o', _, _) => o' = i) remap of
                                                        SOME (_, _, maps) => if isSome (loadedAs i)
                                                                             then NONE else SOME maps
                                                      | NONE => NONE) identities)
      (* an import, as the session names it *)
      fun import k (r : P.reader) : int =
        let
          val u = P.rnat r
          val i = P.rnat r
          val () = if u >= Vector.length us then raise P.Bad "a unit out of range" else ()
          val lu = Vector.sub (us, u)
        in
          case Vector.sub (remaps, u) of
            SOME maps => (case IntMap.find (Vector.sub (maps, k), i) of
                            SOME s => s
                          | NONE => raise Missing (#identity lu ^ " (a name no path of it reaches)"))
          | NONE =>
              if i >= Vector.sub (#count lu, k) then raise P.Bad "a name out of its unit's range"
              else Vector.sub (#base lu, k) + i
        end
      val imports = Vector.tabulate (3, fn k => Vector.fromList (P.rlist (import k) r))
      val sigUnits = Vector.fromList (P.rlist (fn r => let val i = P.rnat r
                                                       in if i >= Vector.length us then raise P.Bad "a unit out of range" else i end) r)
      val counts = Vector.tabulate (3, fn _ => P.rnat r)
      val base = Vector.tabulate (3, fn k => Vector.sub (at, k) + Vector.sub (used, k))
      val () = List.app (fn k => counter k := Vector.sub (base, k) + Vector.sub (counts, k)) [kStamp, kTycon, kTvar]
      val staticSize = P.rnat r
      val staticEnd = !(#pos r) + staticSize
      val () = if staticEnd > String.size pickle then raise P.Bad "cut short" else ()
      val a : P.reader = {s = pickle, pos = ref staticEnd}
      val shared = {side = side, base = base, units = us, ntycons = ref 0, tycons = ref (Array.fromList []),
                    ntypes = ref 0, types = ref (Array.fromList []), nirTypes = ref 0, irTypes = StampTable.table 64,
                    ncons = ref 0, cons = ref (Array.fromList []),
                    nsibs = ref 0, sibs = ref (Array.fromList []),
                    imports = imports, sigUnits = sigUnits, stampLists = ref (Array.fromList []), nstampLists = ref 0,
                    sigsRead = ref StringMap.empty, hereTemplates = ref StringMap.empty}
      fun over (r : P.reader) : dec =
        {r = r, a = a, side = #side shared, base = #base shared, units = #units shared, ntycons = #ntycons shared,
         tycons = #tycons shared, ntypes = #ntypes shared, types = #types shared,
         nirTypes = #nirTypes shared, irTypes = #irTypes shared, ncons = #ncons shared, cons = #cons shared,
         nsibs = #nsibs shared, sibs = #sibs shared, imports = #imports shared, sigUnits = #sigUnits shared,
         stampLists = #stampLists shared, nstampLists = #nstampLists shared,
         sigsRead = #sigsRead shared,
         hereTemplates = #hereTemplates shared}
      val d = over r
      val da = over a
      (* RUNE_STATIC_LOAD: nothing of the ABI layer is entered in the tables,
         where no code is to be made of them *)
      val blank = (!staticLoad orelse !staticOnly) andalso not (!Elaborate.makesCode)
      (* an analysis's: nothing read past the static layer and what it names *)
      val only = !staticOnly andalso not (!Elaborate.makesCode)
      val directives = P.rlist (fn r => let val n = P.rstring r in (n, readFixity r) end) r
      val delta = renv d
      val sigs = P.rlist (fn r => let val n = P.rstring r val sg = rsigma d
                                  in #sigsRead d := StringMap.insert (!(#sigsRead d), n, sg); (n, sg) end) r
      (* its functors, by the globals of their functions: written whole
         the first time, then by the global *)
      val ownFuns : Elaborate.funinfo IntMap.map ref = ref IntMap.empty
      val written : int list ref = ref []
      fun rfunref (r : P.reader) : Elaborate.funinfo =
        case P.rbyte r of
          1 => rfuncode r
        | 0 => let val code = rnameAt (a, d, kStamp)
               in case IntMap.find (!ownFuns, code) of
                    SOME f => f
                  | NONE => raise P.Bad "a functor named before it is declared"
               end
        | _ => raise P.Bad "not a functor"
      (* one compiled to a function (funcode) *)
      and rfuncode (_ : P.reader) : Elaborate.funinfo =
        let val f as Elaborate.FunInfo {code, ...} = rfuninfo d
        in ownFuns := IntMap.insert (!ownFuns, code, f); written := code :: !written; f end
      val funs = P.rlist (fn r => let val n = P.rstring r in (n, rfunref r) end) r
      val overloads = P.rlist (fn _ => let val s = rname (d, kTycon) in (s, roverloadEntry d) end) r
      (* what a type name's static part says, in either layer (staticTycon) *)
      fun rstatic (dd : dec, c : int) : unit =
        let
          val r = #r dd
          val dcons = P.roption (P.rlist (fn r => let val n = P.rstring r in (n, rvalstatus dd) end)) r
          val layout = P.roption (fn r => P.rlist (fn r => let val t = P.rnat r in (t, P.roption P.rnat r) end) r) r
          val origin = readOrigin dd
        in
          Option.app (fn l => Elaborate.dataCons := IntMap.insert (!Elaborate.dataCons, c, l)) dcons;
          if blank then Option.app (fn l => Ty.pinLayout (c, l)) layout else ();
          case origin of Env.Unknown => () | _ => Env.typeOrigins := IntMap.insert (!Env.typeOrigins, c, origin)
        end
      fun staticEntries () =
        case P.rbyte r of
          0 => ()
        | 1 => let val c = Vector.sub (base, kTycon) + P.rnat r in rstatic (d, c); staticEntries () end
        | _ => raise P.Bad "not a table's entry"
      val () = staticEntries ()
      val () = if !(#pos r) = staticEnd then () else raise P.Bad "the static layer's length"
      (* the ABI layer, the rest of it: each functor's hidden generated type
         names and, where it is marked to be inlined, its Mid *)
      val funHidden : T.tycon list IntMap.map ref = ref IntMap.empty
      fun rbody (code : int) : unit =
        let
          val hidden = P.rlist (fn _ => rtycon da) a
          val () = if blank then () else funHidden := IntMap.insert (!funHidden, code, hidden)
        in
          case P.rbyte a of
            0 => ()
          | 1 =>
              let
                val base = !privateNext
                val most = ref 0
                fun local' i = (if i > !most then most := i else (); base - i)
                val body =
                  MidCodec.read (a, {stamp = fn () => rname (da, kStamp), tycon = fn () => rname (da, kTycon),
                                     tvar = fn () => rname (da, kTvar),
                                     file = fn () => getOpt (P.roption P.rstring a, file), offset = fn () => P.rnat a, local' = local'})
                  handle MidCodec.Bad m => raise P.Bad m
                (* linted at the next unit's passes, always on (Pipeline.functorBodies) *)
                val () = if Pass.linting' 0 then MidLint.pendingBodies := body :: !MidLint.pendingBodies else ()
                val opens = P.rlist (fn _ => rname (da, kTycon)) a
                val h = P.rstring a
              in
                privateNext := base - !most - 1;
                List.app Ty.markOpen opens;
                StampTable.insert (!Expand.imported, code, body);
                StampTable.insert (!Elaborate.inlinedFunctions, code, ());
                StampTable.insert (!inlineHashes, code, h)
              end
          | _ => raise P.Bad "not an option"
        end
      val () = if only then () else List.app rbody (List.rev (!written))
      val funs =
        if only orelse blank then funs
        else
          List.map (fn (n, Elaborate.FunInfo {param, paramSig, summary = {generated, result, ...}, binding, code}) =>
                         (n, Elaborate.FunInfo {param = param, paramSig = paramSig,
                                                summary = {generated = generated,
                                                           hidden = getOpt (IntMap.find (!funHidden, code), []),
                                                           result = result},
                                                binding = binding, code = code}))
                   funs
      (* its functions that a later unit that names one copies
         (Expand.withInlined): each read here for the names no path reaches
         (notePaths), its types in no table that would keep them, and kept
         as the bytes it is read from (Expand.importedValues) *)
      val sourceOf : (string * string) list ref = ref []
      fun fileOf NONE = file
        | fileOf (SOME f) =
            if String.isPrefix "\001" f then
              case List.find (fn (f', _) => f' = f) (!sourceOf) of
                SOME (_, path) => path
              | NONE =>
                  let
                    val n = String.extract (f, 1, NONE)
                    val path = case List.find (fn (l : loaded) => #name l = n) (!units) of SOME l => #file l | NONE => n
                  in sourceOf := (f, path) :: !sourceOf; path end
            else f
      val readValue = rvalue (base, imports, fileOf)
      val bodies : Mid.fundef StampTable.table = StampTable.table 16
      val valuesAt = !(#pos a)
      val found =
        if only then [] else
        Ty.apart (fn () =>
          P.rlist (fn a =>
                     let
                       val s = rname (da, kStamp)
                       val (at, places) = (!(#pos a) - valuesAt, !offsets)
                     in StampTable.insert (bodies, s, readValue (a, offsets)); (s, at, places) end) a)
      val values = List.map #1 found
      val () =
        if null found then ()
        else
          let val bytes = String.substring (pickle, valuesAt, !(#pos a) - valuesAt)
          in
            List.app (fn (s, at, places) =>
                        StampTable.insert (!Expand.importedValues, s,
                                           fn () => readValue ({s = bytes, pos = ref at}, ref places))) found;
            Expand.anyImported := true
          end
      val hashes = if only then [] else P.rlist P.rstring a
      val () = if List.length hashes = List.length values then () else raise P.Bad "a function's hash for each"
      val () = ListPair.app (fn (s, h) => StampTable.insert (!inlineHashes, s, h)) (values, hashes)
      val schemes =
        if only then [] else
        P.rlist (fn a =>
                   let
                     val {name = g, tyvars, result, ...} =
                       MidCodec.read (a, {stamp = fn () => rname (da, kStamp), tycon = fn () => rname (da, kTycon),
                                          tvar = fn () => rname (da, kTvar), file = fn () => (P.roption P.rstring a; file),
                                          offset = fn () => P.rnat a,
                                          local' = fn i => ~1 - i})
                       handle MidCodec.Bad m => raise P.Bad m
                   in StampTable.insert (!ToMid.importedSchemes, g, (tyvars, result)); g end) a
      (* what the ABI layer says of a type name *)
      fun rabi (c : int) : unit =
        let
          val dt = P.roption (fn a =>
                                let
                                  val params = P.rlist (fn _ => rname (da, kTvar)) a
                                  val cons = P.rlist (fn a =>
                                                        let
                                                          val tag = P.rnat a
                                                          val n = P.rstring a
                                                          val arg = P.roption (fn a => case P.rbyte a of
                                                                                         0 => Ty.FromElab (rty da)
                                                                                       | 1 => Ty.Direct (rirTy da)
                                                                                       | _ => raise P.Bad "not an argument") a
                                                        in (tag, n, arg) end) a
                                in
                                  case Ty.makeDatatype (params, cons) of
                                    SOME info => info
                                  | NONE => raise P.Bad "a constructor's tag out of order"
                                end) a
          val real = P.roption (fn _ => rtyfcn da) a
          val pin = P.roption (P.rlist (fn a => let val t = P.rnat a in (t, P.roption P.rnat a) end)) a
        in
          Option.app (fn f => T.noteSealed (c, f)) real;
          if blank then ()
          else
            (Option.app (fn l => Ty.pinLayout (c, l)) pin;
             Option.app (fn i => Ty.bindInfo (c, i)) dt;
             Option.app (fn f => StampTable.insert (Ty.realizations, c, f)) real)
        end
      (* the tables *)
      fun entries () =
        case P.rbyte a of
          0 => ()
        | 1 =>
            let
              val v = Vector.sub (base, kStamp) + P.rnat a
              val binder = P.roption (fn _ => rty da) a
              val exnArg = P.roption (P.roption (fn _ => rty da)) a
              val record = P.roption (fn _ => rirTy da) a
              val alias = P.roption P.rstring a
              val known = P.rbool a
              val again = P.rbool a
              val effects = P.roption P.rnat a
              val same = P.roption (fn _ => rname (da, kStamp)) a
              val prim = P.roption P.rstring a
              val worker = P.roption (fn a => let val g = rname (da, kStamp) in (g, rworkerTaking a) end) a
              val constant = P.roption (fn a => MidCodec.readAtom (a, {stamp = fn () => rname (da, kStamp), tycon = fn () => rname (da, kTycon),
                                                                       tvar = fn () => rname (da, kTvar), file = fn () => "", offset = fn () => 0,
                                                                       local' = fn i => i})
                                                handle MidCodec.Bad m => raise P.Bad m) a
            in
              if blank then ()
              else
                (Option.app (fn h => StampTable.insert (!Expand.globalAliases, v, h)) same;
                 Option.app (fn p => StampTable.insert (!Expand.primGlobals, v, p)) prim;
                 Option.app (fn x => Workers.tell (v, x)) worker;
                 Option.app (fn c => StampTable.insert (!Simplify.constantsBefore, v, c)) constant;
                 Option.app (fn t => Ty.bindVar (v, t)) binder;
                 Option.app (fn e => Ty.bindExn (v, e)) exnArg;
                 Option.app (fn t => StampTable.insert (Ty.records, v, t)) record;
                 Option.app (fn p => Translate.primAliases := IntMap.insert (!Translate.primAliases, v, p)) alias;
                 if known then Lower.knownBefore := IntMap.insert (!Lower.knownBefore, v, ()) else ();
                 if again then StampTable.insert (Ty.setAgain, v, ()) else ();
                 Option.app (fn e => StampTable.insert (!Effects.imported, v, Effects.unpack e)) effects);
              entries ()
            end
        | 2 => (rabi (Vector.sub (base, kTycon) + P.rnat a); entries ())
        | 3 => let val c = Vector.sub (base, kTycon) + P.rnat a in rstatic (da, c); rabi c; entries () end
        | _ => raise P.Bad "not a table's entry"
      val () = if only then () else entries ()
      val () = if only orelse P.atEnd a then () else raise P.Bad "bytes after the basis"
      val () = case side of
                 SOME x => if only orelse P.atEnd x then () else raise P.Bad "bytes after the sidecar"
               | NONE => ()
      (* declared: signatures, functors, overloading *)
      val () = List.app (fn (n, s) => Elaborate.sigs := StringMap.insert (!Elaborate.sigs, n, s)) sigs
      val () = List.app (fn (n, f) => Elaborate.funs := StringMap.insert (!Elaborate.funs, n, f)) funs
      val () = List.app (fn (s, x) => Overload.table := IntMap.insert (!Overload.table, s, x)) overloads
      val u : loaded = {identity = identity, name = uname, file = file, base = base, count = counts}
    in
      lastBindings := {sigs = sigs, funs = funs, overloads = overloads};
      if !lateLoading then () else register u;
      notePaths (u, delta, sigs, bodies);
      (* a unit loaded late has its paths from its light load *)
      if !indexPaths andalso not (!lateLoading) then enterPaths (identity, unitPaths delta) else ();
      if !lazy then lazyUnits := StringMap.insert (!lazyUnits, identity, Materialised {delta = delta, sigs = sigs, funs = funs})
      else ();
      {unit = u, delta = delta, directives = directives, sigs = List.map #1 sigs, funs = List.map #1 funs,
       overloads = List.map #1 overloads, values = values, schemes = schemes, static = staticDigest,
       sizes = (staticSize, String.size pickle - staticEnd, String.size sidecar)}
    end
    handle Overflow => raise P.Bad "a number out of range"
         | Subscript => raise P.Bad "out of range"

  fun loadKnown (args, known : string option, remap : remap) : result = during "load" (fn () => load' (args, known, remap))
  fun loadAgainst (args, remap : remap) : result = loadKnown (args, NONE, remap)
  fun load args : result = loadKnown (args, NONE, [])

  (* ---- the warm path: a unit taken without its basis, and loaded when
     it is read ---- *)

  (* the keys bind enters for a unit, in its order: what the cache keeps of
     an identity (UnitCache.storeBinds), so that a unit is bound without its
     basis *)
  fun bindKeys ({delta, directives, sigs, funs, overloads, ...} : result) : string list =
    let fun put (kind, names) = List.map (fn n => kind ^ " " ^ n) names
    in
      put ("v", StringMap.keys (Env.vals delta)) @ put ("t", StringMap.keys (Env.tys delta))
      @ put ("s", StringMap.keys (Env.strs delta)) @ put ("fix", List.map #1 directives)
      @ put ("sig", sigs) @ put ("fun", funs)
      @ put ("o", List.mapPartial (fn s => stableName (kTycon, s)) overloads)
    end

  (* what a basis says of its unit before its body: what its compile used
     and declared of each kind, the units it names, and its fixity *)
  fun header (pickle : string) =
    let
      val r = P.reader pickle
      val {used, ...} = preamble r
      val () = begins r
      val uname = P.rstring r
      val digest = P.rstring r
      val static = P.rstring r
      val identities = P.rlist P.rstring r
      val () = Vector.app (fn _ => ignore (P.rlist (fn r => (P.rnat r, P.rnat r)) r)) (Vector.tabulate (3, fn k => k))
      val _ = P.rlist P.rnat r
      val counts = Vector.tabulate (3, fn _ => P.rnat r)
      val _ = P.rnat r
      val directives = P.rlist (fn r => let val n = P.rstring r in (n, readFixity r) end) r
    in {used = used, uname = uname, digest = digest, static = static, identities = identities, counts = counts,
        directives = directives} end
    handle Overflow => raise P.Bad "a number out of range"
         | Subscript => raise P.Bad "out of range"

  (* a unit's names bound by the keys its basis binds (bindKeys), as bind
     binds them *)
  fun bindByKeys (identity : string, keys : string list) : unit =
    List.app (fn k => (binders := StringMap.insert (!binders, k, identity); bindLog := k :: !bindLog)) keys

  (* A unit taken without its basis: registered, its names given the ranges
     load would give them, and bound by the keys its basis binds; nothing of
     it in the tables by stamp until it is materialised. Missing where the
     basis names a unit the session has not *)
  (* sidecar, paths: an analysis's (load, unitPaths); a compile's "" and none *)
  fun lightLoad ({pickle : string, sidecar : string, file : string, at : int vector}, identity : string, keys : string list,
                 paths : unitPath list) : result =
    let
      val {used, uname, static, identities, counts, directives, ...} = header pickle
      val () = if String.isPrefix (uname ^ "@") identity then () else raise P.Bad "another unit's identity"
      (* by the identity each is loaded under (alias) *)
      val () = List.app (fn i => if isSome (loadedAs i) then () else raise Missing i) identities
      val () = if isSome (StringMap.find (!byIdentity, identity)) then raise Missing (identity ^ " (loaded twice)") else ()
      val base = Vector.tabulate (3, fn k => Vector.sub (at, k) + Vector.sub (used, k))
      val () = List.app (fn k => counter k := Vector.sub (base, k) + Vector.sub (counts, k)) [kStamp, kTycon, kTvar]
      val u : loaded = {identity = identity, name = uname, file = file, base = base, count = counts}
      fun pref (p, k) = if String.isPrefix p k then SOME (String.extract (k, String.size p, NONE)) else NONE
    in
      register u;
      lazyUnits := StringMap.insert (!lazyUnits, identity, Deferred {pickle = pickle, sidecar = sidecar, file = file, at = at,
                                                                     names = identities});
      if !indexPaths then enterPaths (identity, paths) else ();
      lazyOrder := identity :: !lazyOrder;
      deferredCount := !deferredCount + 1;
      bindByKeys (identity, keys);
      if List.exists (fn k => String.isPrefix "o " k) keys then alwaysNeeded := identity :: !alwaysNeeded else ();
      {unit = u, delta = Env.empty, directives = directives,
       sigs = List.mapPartial (fn k => pref ("sig ", k)) keys, funs = List.mapPartial (fn k => pref ("fun ", k)) keys,
       overloads = [], values = [], schemes = [], static = static, sizes = (0, 0, 0)}
    end

  fun isDeferred (identity : string) : bool =
    case StringMap.find (!lazyUnits, identity) of SOME (Deferred _) => true | _ => false
  fun isMaterialised (identity : string) : bool =
    case StringMap.find (!lazyUnits, identity) of SOME (Materialised _) => true | _ => false

  (* The units of seeds and those their bases name, all the way, loaded in
     the order of the session, each at the names it was registered at. A
     load late leaves the session's counters, signatures and functors as it
     found them: those are the units' after it *)
  fun materialise (seeds : string list) : unit =
    let
      val marked = ref StringMap.empty
      (* by the identity each is loaded under (alias) *)
      fun visit i' =
        let val i = canonical i'
        in
          if StringMap.member (!marked, i) then ()
          else
            (marked := StringMap.insert (!marked, i, ());
             case StringMap.find (!lazyUnits, i) of
               SOME (Deferred {names, ...}) => List.app visit names
             | _ => ())
        end
      val () = List.app visit seeds
      fun late i =
        case StringMap.find (!lazyUnits, i) of
          SOME (Deferred {pickle, sidecar, file, at, ...}) =>
            if not (StringMap.member (!marked, i)) then ()
            else
              let
                val saved = counters ()
                val keptSigs = !Elaborate.sigs
                val keptFuns = !Elaborate.funs
                fun back () = (lateLoading := false; Elaborate.sigs := keptSigs; Elaborate.funs := keptFuns; setCounters saved)
              in
                lateLoading := true; Ty.keep ();
                lateCount := !lateCount + 1;
                ignore (loadKnown ({pickle = pickle, sidecar = sidecar, file = file, at = at}, SOME i, [])) handle e => (back (); raise e);
                back ()
              end
        | _ => ()
    in
      if StringMap.isEmpty (!marked) then ()
      else
        (List.app late (List.rev (!lazyOrder));
         lazyOrder := List.filter isDeferred (!lazyOrder))
    end

  (* What a compile that names names sees (NONE: every name bound): the
     initial environment env0, and of each of its names that a unit bound,
     what that unit's basis bound it to; the signatures and functors on
     the initial ones the same way. The binders are the truth, a scoped
     build's visibility included; Elaborate.sigs and funs are set from
     them *)
  fun view (env0 : Env.env, sigs0 : SigMatch.sigma StringMap.map, funs0 : Elaborate.funinfo StringMap.map,
            names : unit StringMap.map option) : Env.env =
    let
      val wanted =
        case names of
          SOME ns =>
            StringMap.foldli (fn (n, (), acc) =>
              List.foldl (fn (kind, acc) => let val k = kind ^ " " ^ n
                                            in if StringMap.member (!binders, k) then k :: acc else acc end)
                         acc ["v", "t", "s", "sig", "fun"]) [] ns
        | NONE => List.filter (fn k => not (String.isPrefix "fix " k orelse String.isPrefix "o " k)) (StringMap.keys (!binders))
      val () = viewKeys := (case names of
                              NONE => NONE
                            | SOME _ => SOME (List.foldl (fn (k, m) => StringMap.insert (m, k, ())) StringMap.empty wanted))
      val () = materialise (List.map (fn k => StringMap.lookup (!binders, k)) wanted @ !alwaysNeeded)
      fun unitOf k =
        case StringMap.find (!lazyUnits, StringMap.lookup (!binders, k)) of
          SOME (Materialised m) => m
        | _ => raise Unviewable ("a binder not loaded: " ^ k)
      fun missing k = raise Unviewable ("not in its binder: " ^ k)
      val (vals, tys, strs, origins, sigs, funs) =
        List.foldl (fn (k, (vals, tys, strs, origins, sigs, funs)) =>
          let
            val (kind, n) = case String.fields (fn c => c = #" ") k of
                              kind :: rest => (kind, String.concatWith " " rest)
                            | [] => bug "a key"
            val m = unitOf k
            val origins = case StringMap.find (Env.origins (#delta m), k) of
                            SOME x => StringMap.insert (origins, k, x)
                          | NONE => origins
          in
            case kind of
              "v" => (StringMap.insert (vals, n, case StringMap.find (Env.vals (#delta m), n) of SOME x => x | NONE => missing k),
                      tys, strs, origins, sigs, funs)
            | "t" => (vals, StringMap.insert (tys, n, case StringMap.find (Env.tys (#delta m), n) of SOME x => x | NONE => missing k),
                      strs, origins, sigs, funs)
            | "s" => (vals, tys, StringMap.insert (strs, n, case StringMap.find (Env.strs (#delta m), n) of SOME x => x | NONE => missing k),
                      origins, sigs, funs)
            | "sig" => (vals, tys, strs, origins,
                        StringMap.insert (sigs, n, case List.find (fn (x, _) => x = n) (#sigs m) of SOME (_, x) => x | NONE => missing k),
                        funs)
            | "fun" => (vals, tys, strs, origins, sigs,
                        StringMap.insert (funs, n, case List.find (fn (x, _) => x = n) (#funs m) of SOME (_, x) => x | NONE => missing k))
            | _ => (vals, tys, strs, origins, sigs, funs)
          end)
          (StringMap.empty, StringMap.empty, StringMap.empty, StringMap.empty, sigs0, funs0) wanted
    in
      Elaborate.sigs := sigs;
      Elaborate.funs := funs;
      Env.plus (env0, Env.make {vals = vals, tys = tys, strs = strs, origins = origins})
    end

  (* An analysis's view (the compiler library's, where its units are loaded
     by need): the initial environment, less the names a unit has bound
     since, which the view takes from their binders where names has them; and
     what lies beyond it as the binders say (Env.beyond), so that a type is
     printed by the path the whole environment has. names NONE: every name,
     which a question of what is visible wants *)
  (* the initial environment less what binders b say a unit has bound *)
  fun initialLess (b : string StringMap.map) : Env.env =
    let val Env.Env {vals, tys, ...} = Env.initial
    in Env.make {vals = StringMap.filteri (fn (n, _) => not (StringMap.member (b, "v " ^ n))) vals,
                 tys = StringMap.filteri (fn (n, _) => not (StringMap.member (b, "t " ^ n))) tys,
                 strs = StringMap.empty, origins = StringMap.empty} end
  fun lazyView (sigs0 : SigMatch.sigma StringMap.map, funs0 : Elaborate.funinfo StringMap.map,
                names : unit StringMap.map option) : Env.env =
    let val env = view (initialLess (!binders), sigs0, funs0, names)
    in Env.beyond := beyondNow (); env end
  (* the names a list of usages' keys looks up first, which a view of them
     takes *)
  fun namesOfKeys (keys : string list) : unit StringMap.map =
    List.foldl (fn (k, m) =>
                  case String.fields (fn c => c = #" ") k of
                    [kind, name] =>
                      if List.exists (fn x => x = kind) ["v", "t", "s", "sig", "fun", "inl"]
                      then StringMap.insert (m, hd (String.fields (fn c => c = #".") name), ()) else m
                  | _ => m) StringMap.empty keys
  (* what a unit loaded by need declared, loaded where it was not *)
  fun materialisedOf (identity : string) : {delta : Env.env, sigs : (string * SigMatch.sigma) list,
                                            funs : (string * Elaborate.funinfo) list} option =
    (materialise [identity];
     case StringMap.find (!lazyUnits, canonical identity) of
       SOME (Materialised m) => SOME m
     | _ => NONE)

  (* The mask (the build-system roadmap's D20): a compile given what its
     entry's usages name and no more, each structure cut down to the paths
     they name, the units loaded only those the binders of the usages reach,
     so that the tables by stamp hold nothing of any other unit either; and
     the fixity of a name a unit bound and no usage names put back as the
     initial basis has it. A unit's compile under it must give its entry's
     bytes (RUNE_VERIFY_UNIT, RUNE_VERIFY_MASK; docs/testing.md). What it
     leaves: the units a used unit's basis names, whose tables are all
     there, used or not. *)
  fun viewMask (env0 : Env.env, sigs0 : SigMatch.sigma StringMap.map, funs0 : Elaborate.funinfo StringMap.map,
                keys : string list, fixity : Fixity.env) : Env.env * Fixity.env =
    let
      fun parse k =
        case String.fields (fn c => c = #" ") k of
          [kind, name] => (kind, String.fields (fn c => c = #".") name)
        | kind :: rest => (kind, [String.concatWith " " rest])
        | [] => ("", [])
      fun kindOf "inl" = "fun" | kindOf k = k
      val parsed = List.map (fn k => let val (kind, path) = parse k in (kindOf kind, path) end) keys
      val () = viewKeys := SOME (List.foldl (fn (k, m) => StringMap.insert (m, binderKey k, ())) StringMap.empty keys)
      val seeds = List.mapPartial (fn k => case binderOfKey k of "" => NONE | "on" => NONE | b => SOME b) keys
      val () = materialise (seeds @ !alwaysNeeded)
      fun unitOf id =
        case StringMap.find (!lazyUnits, id) of
          SOME (Materialised m) => m
        | _ => raise Unviewable ("a binder not loaded: " ^ id)
      val wholes = List.foldl (fn ((k, [n]), m) => if k = "s" then StringMap.insert (m, n, ()) else m | (_, m) => m)
                              StringMap.empty parsed
      fun cut (Env.Env {vals, tys, strs, ...}, items : (string * string list) list) : Env.env =
        let
          fun names kind = List.foldl (fn ((k, [n]), m) => if k = kind then StringMap.insert (m, n, ()) else m | (_, m) => m)
                                      StringMap.empty items
          val vs = names "v"
          val ts = names "t"
          val ss = names "s"
          val heads = List.foldl (fn ((_, h :: _ :: _), m) => StringMap.insert (m, h, ()) | (_, m) => m) StringMap.empty items
          fun sub h = List.mapPartial (fn (k, h' :: (rest as _ :: _)) => if h' = h then SOME (k, rest) else NONE | _ => NONE) items
        in
          Env.make {vals = StringMap.filteri (fn (n, _) => StringMap.member (vs, n)) vals,
                    tys = StringMap.filteri (fn (n, _) => StringMap.member (ts, n)) tys,
                    strs = StringMap.foldli (fn (n, e, acc) =>
                                               if StringMap.member (ss, n) then StringMap.insert (acc, n, e)
                                               else if StringMap.member (heads, n) then StringMap.insert (acc, n, cut (e, sub n))
                                               else acc) StringMap.empty strs,
                    origins = StringMap.empty}
        end
      val (vals, tys, strs, sigs, funs) =
        List.foldl (fn ((kind, path), acc as (vals, tys, strs, sigs, funs)) =>
          let
            val b = binderOfKey (kind ^ " " ^ String.concatWith "." path)
            fun delta () = #delta (unitOf b)
          in
            if b = "" orelse b = "on" then acc
            else
              case (kind, path) of
                ("v", [n]) => (case StringMap.find (Env.vals (delta ()), n) of
                                 SOME x => (StringMap.insert (vals, n, x), tys, strs, sigs, funs) | NONE => acc)
              | ("t", [n]) => (case StringMap.find (Env.tys (delta ()), n) of
                                 SOME x => (vals, StringMap.insert (tys, n, x), strs, sigs, funs) | NONE => acc)
              | ("s", [n]) => (case StringMap.find (Env.strs (delta ()), n) of
                                 SOME x => (vals, tys, StringMap.insert (strs, n, x), sigs, funs) | NONE => acc)
              | ("sig", [n]) => (case List.find (fn (x, _) => x = n) (#sigs (unitOf b)) of
                                   SOME (_, x) => (vals, tys, strs, StringMap.insert (sigs, n, x), funs) | NONE => acc)
              | ("fun", [n]) => (case List.find (fn (x, _) => x = n) (#funs (unitOf b)) of
                                   SOME (_, x) => (vals, tys, strs, sigs, StringMap.insert (funs, n, x)) | NONE => acc)
              | (_, h :: _ :: _) =>
                  if not (kind = "v" orelse kind = "t") then acc
                  else
                    (case StringMap.find (Env.strs (delta ()), h) of
                       NONE => acc
                     | SOME x =>
                         if StringMap.member (wholes, h) then (vals, tys, StringMap.insert (strs, h, x), sigs, funs)
                         else
                           let val items = List.mapPartial (fn (k, h' :: (rest as _ :: _)) => if h' = h then SOME (k, rest) else NONE
                                                             | _ => NONE) parsed
                           in (vals, tys, StringMap.insert (strs, h, cut (x, items)), sigs, funs) end)
              | _ => acc
          end)
          (StringMap.empty, StringMap.empty, StringMap.empty, sigs0, funs0) parsed
      val fixed = List.foldl (fn (k, m) => if String.isPrefix "fix " k then StringMap.insert (m, String.extract (k, 4, NONE), ()) else m)
                             StringMap.empty keys
      val table = StringMap.foldli (fn (n, f, t) =>
                                      if StringMap.member (fixed, n) orelse not (StringMap.member (!binders, "fix " ^ n))
                                      then StringMap.insert (t, n, f)
                                      else case StringMap.find (#table Fixity.initial, n) of
                                             SOME f0 => StringMap.insert (t, n, f0)
                                           | NONE => t)
                                   StringMap.empty (#table fixity)
    in
      Elaborate.sigs := sigs;
      Elaborate.funs := funs;
      (Env.plus (env0, Env.make {vals = vals, tys = tys, strs = strs, origins = StringMap.empty}),
       {list = #list fixity, table = table})
    end

  (* the type a unit bound to a name, its basis loaded where it was not:
     what a library's export of a type is checked against (Main) *)
  fun boundType (n : string) : Env.tystatus option =
    case StringMap.find (!binders, "t " ^ n) of
      NONE => NONE
    | SOME b =>
        (materialise [b];
         case StringMap.find (!lazyUnits, canonical b) of
           SOME (Materialised {delta, ...}) => StringMap.find (Env.tys delta, n)
         | _ => NONE)

  (* Whether a compile under the view read and made only what was loaded:
     every name it looked up in the view (inView), and every unit its basis
     and code name loaded. NONE where so, else what was not *)
  fun closedWith (pickle : string, named : string list, names : string list) : string option =
    case List.find (not o inView) names of
      SOME k => SOME ("its usage " ^ k)
    | NONE =>
        Option.map (fn i => "the unit " ^ i)
                   (List.find (fn i => isDeferred (canonical i)) (namedBy pickle @ named))
  fun closed (pickle : string, u : Link.unitCode, names : string list) : string option =
    closedWith (pickle, namedByCode u, names)

  (* the units an entry's basis and code name, or those of their names that
     stand in for them, materialised: what its load and its remapping read *)
  fun materialiseNamed (named : string list) : unit =
    let
      fun now i = case loadedAs i of
                    SOME l => SOME (#identity l)
                  | NONE => Option.map #identity (List.find (fn (l : loaded) => #name l = nameOf i) (!units))
    in materialise (List.mapPartial now named @ !alwaysNeeded) end
  fun materialiseFor (pickle : string, u : Link.unitCode) : unit = materialiseNamed (namedBy pickle @ namedByCode u)

  (* ---- a session whose units stay loaded between checks ---- *)

  fun isLoaded (identity : string) : bool = StringMap.member (!byIdentity, identity)

  (* The units named out of the session: what the tables hold of their names
     goes (abandon's, the paths, the fingerprints of their type names, the
     cells of their type variables), with the memos, and the counters stay,
     since a name is never used twice. What the session had of each, for the
     entries that name them: pathsOf. *)
  fun truncate (gone : string list) : (string * (int * int * string) list) list =
    let
      val dead = List.foldl (fn (i, m) => StringMap.insert (m, i, ())) StringMap.empty gone
      fun isGone (u : loaded) = StringMap.member (dead, #identity u)
      val leaving = List.filter isGone (!units)
      val kept = List.map (fn u => (#identity u, pathsOf u)) leaving
      val top = counters ()
      val low = List.foldl (fn (u : loaded, low) => Vector.tabulate (3, fn k => Int.min (Vector.sub (low, k), Vector.sub (#base u, k)))) top leaving
      fun stays (rs : (int * int * loaded) vector list) =
        List.foldl (fn ((b, c, u), pieces) => if isGone u then pieces else addRange (pieces, (b, c, u))) []
          (List.concat (List.rev (List.map (fn piece => Vector.foldr (op ::) [] piece) rs)))
    in
      units := List.filter (not o isGone) (!units);
      List.app (fn u => byIdentity := StringMap.remove (!byIdentity, #identity u)) leaving;
      List.app (fn k => Array.update (ranges, k, stays (Array.sub (ranges, k)))) [kStamp, kTycon, kTvar];
      List.app (fn u => byPath := StringMap.remove (!byPath, #identity u)) leaving;
      unitSigs := StringMap.filteri (fn (key, _) => not (StringMap.member (dead, hd (String.fields (fn c => c = #"\000") key)))) (!unitSigs);
      if List.null leaving then ()
      else (StampTable.removeRange (Vector.sub (paths, kStamp), Vector.sub (low, kStamp), Vector.sub (top, kStamp));
            StampTable.removeRange (Vector.sub (paths, kTycon), Vector.sub (low, kTycon), Vector.sub (top, kTycon));
            StampTable.removeRange (tyconFps, Vector.sub (low, kTycon), Vector.sub (top, kTycon));
            StampTable.removeRange (!tvars, Vector.sub (low, kTvar), Vector.sub (top, kTvar));
            abandon low; setCounters top);
      fpMemo := StringMap.empty; refMemo := StringMap.empty; schemeMemo := IntMap.empty; stampFps := StampTable.table 64;
      sigLocals := StringMap.empty; targetOrders := StringMap.empty; templates := StringMap.empty;
      (* and what a load by need kept of them (M6's tables): a view after
         this would take a gone load's environment, whose names are of no
         unit, and a materialise load one late at its old place *)
      lazyUnits := StringMap.filteri (fn (i, _) => not (StringMap.member (dead, i))) (!lazyUnits);
      lazyOrder := List.filter (fn i => not (StringMap.member (dead, i))) (!lazyOrder);
      alwaysNeeded := List.filter (fn i => not (StringMap.member (dead, i))) (!alwaysNeeded);
      deferredCount := StringMap.foldl (fn (Deferred _, n) => n + 1 | (_, n) => n) 0 (!lazyUnits);
      forgetPaths dead;
      kept
    end

  (* The basis of the unit just loaded (l), written again from what loading it
     left in the session: export of load. It leaves the session as it found
     it. A basis holds what its readers keep and nothing else, so of a unit
     compiled against the session this is the bytes it was loaded from
     (sameAgain); of an entry loaded across a unit that changed it names the
     new unit, and is what compiling it would give. *)
  fun exportAgain ({start : start, name : string, file : string, mode : Source.mode}, l : result) : exported =
    let
      (* reading the functions that later units copy names their own (rvalue) *)
      val next = !privateNext
    in
      write ({sigs = #sigs l, funs = #funs l,
              values = List.map (fn s => (s, valOf (StampTable.find (!Expand.importedValues, s)) ())) (#values l),
              schemes = List.map (fn g => (g, valOf (StampTable.find (!ToMid.importedSchemes, g)))) (#schemes l),
              body = fn g => StampTable.find (!Expand.imported, g), again = true},
             {start = start, name = name, file = file, text = fn () => "", mode = mode, delta = #delta l,
              fixity = Fixity.extend (#fixity start, #directives l), hold = fn origin => origin})
      before privateNext := next
    end

  (* a pickle's basis, past what its compile counted and its source's hash *)
  fun basisOf (pickle : string) : string =
    let
      val r = P.reader pickle
      val _ = preamble r
    in String.extract (pickle, !(#pos r), NONE) end

  (* a level 2 check: a unit's basis is what writing what it loads as gives *)
  fun sameAgain (a, l : result) (pickle : string) : unit =
    let
      val bytes = basisOf pickle
      val again = basisOf (#pickle (exportAgain (a, l)))
    in
      if bytes = again then ()
      else
        let
          fun first i = if i >= size bytes orelse i >= size again orelse String.sub (bytes, i) <> String.sub (again, i) then i
                        else first (i + 1)
        in Error.bug ("a basis written again from what it loads as differs at byte " ^ Int.toString (first 0) ^ " of "
                      ^ Int.toString (size bytes) ^ " and " ^ Int.toString (size again) ^ ": " ^ #name a) end
    end
end
