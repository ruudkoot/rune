(* From Mid to Low (docs/ir.md): each function of Mid becomes a function of
   Low, and closures become explicit on the way (closure conversion). A
   function captures the variables free in what is made of it, in the
   order of their stamps, less itself, which it reads as `Self`; the members
   of a group made together capture each other, and those not made yet are
   set after (`SetEnv`): flat closures.

   A join point becomes a block with its parameters, each of its type's
   representation, as a loop head's parameters are; a recursive one
   (JoinRec) the head of a loop, its scope's blocks before it and its
   body's after, whose parameters are its own and what its body reads of
   the variables bound before it (joinRecOf); a Handle a Push, the
   blocks of its body, and the handler's block, whose parameter is the
   exception; a jump or a return out of a handler's region pops what it
   leaves. A variable bound to another is the other (no copy), and one
   bound to a constant, a global or a captured value is read again where
   it is used. A match against a constructor's tag -- ConTag, poly_eq or
   imm_eq with the tag, If -- is one IfTag, and a chain of three or more of the same
   value, each in the other's else, one Switch.

   A call of a function of the top level is a known call (CallK), which
   passes no closure, since such a function captures nothing and names
   itself as the global it is; its arguments are as many as its
   parameters. A function of other than one parameter is only ever called
   so, and is made no closure.

   A call of a function of itself in tail position, where no handler is
   pushed, is a jump back to its head: a block after the entry whose
   parameters are the function's, so that the function is a loop; a jump
   to a JoinRec from its body is one back to its head. Those are the only
   edges of Low that go backward. *)
structure Lower =
struct
  structure M = Mid
  structure L = Low
  open Results

  fun bug msg = Error.bug ("Lower: " ^ msg)

  (* ---- what the whole program says ---- *)

  (* How many times each variable is used, and what each function captures,
     by its name. *)
  val captures : int list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.captures", captures)
  val selfRefs : bool IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.selfRefs", selfRefs)

  (* What the code made of the program declares, from the types, for a
     check of it (RegVerify; docs/plans/correctness/linting.md, D9): what
     each global holds, by its stamp -- any where the program does not say,
     or where results share it (slotsOf, sumsOf) -- and where each closure is
     made: the function that makes it, and what it captures (Low.Closure),
     whose representations there are what the closure's slots hold. *)
  val globalReps : L.rep IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.globalReps", globalReps)

  (* Whether a Case tests an int's, a char's or a word's value (Mid.Case;
     big-adts M9, F3), by what its atom holds: 1 an int, 2 a char, 3 a word
     (word, and Word8, Word16 and Word32, which are words here; a
     Word64.word's constants are tested by halving in MatchComp, never by a
     Case). A variable's Low
     representation says, where its binder in the function gave it one (a
     Let, a parameter) or the function that captured it had one of it
     (capturedReps); a join point's parameter and the part of a sum it names
     have none, or that of anything (defAny), and are kept here, by their
     Mid stamps, where Lower binds them (valueKinds); a global's type says
     too, by its representation, or an earlier unit's by its scheme
     (MidLint.importedScheme). *)
  val valueKinds : int StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Lower.valueKinds", valueKinds, StampTable.copy)
  fun kindOfTy (t : Ty.ty) : int option =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        if stamp = #stamp Types.intTycon then SOME 1
        else if stamp = #stamp Types.charTycon then SOME 2
        else if stamp = #stamp Types.wordTycon then SOME 3
        else NONE
    | _ => NONE
  fun kindOfRep (r : L.rep) : int option = case r of L.RInt => SOME 1 | L.RChar => SOME 2 | L.RWord => SOME 3 | _ => NONE
  fun noteKind (x : int, t : Ty.ty) : unit =
    case kindOfTy t of SOME k => StampTable.insert (!valueKinds, x, k) | NONE => ()
  fun kindOfAtom (reps : L.rep StampTable.table, a : M.atom, v : L.var) : int option =
    case a of
      M.Var (x, _) =>
        (case Option.mapPartial kindOfRep (StampTable.find (reps, v)) of
           NONE => StampTable.find (!valueKinds, x)
         | kind => kind)
    | M.Global (g, _) =>
        (case IntMap.find (!globalReps, g) of
           SOME r => kindOfRep r
         | NONE => (case !MidLint.importedScheme g of SOME (_, t) => kindOfTy t | NONE => NONE))
    | _ => NONE
  (* What a variable a function captures holds, by its Mid stamp: what the
     function that makes the closure says of it there, as RegVerify holds
     the closure's slot to; and its type, where that function knows it. *)
  val capturedReps : L.rep StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Lower.capturedReps", capturedReps, StampTable.copy)
  val capturedTys : Ty.ty StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Lower.capturedTys", capturedTys, StampTable.copy)
  val closureSites : (int * L.var option list) IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.closureSites", closureSites)

  (* What a datatype says of its constructors (Low.constructors), by its
     stamp, made once for all tests of its values; NONE of what is no
     datatype, and of a constructor's object seen whatever its datatype
     (Ty.flatOf), which may have constants that this type does not name. *)
  val datatypes : L.constructors option StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Lower.datatypes", datatypes, StampTable.copy)
  fun constructorsOf (t : Ty.ty) : L.constructors option =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        (case StampTable.find (!datatypes, stamp) of
           SOME cs => cs
         | NONE =>
             let
               val cs =
                 case (Ty.flatOf stamp, Ty.datatypeOf stamp) of
                   (NONE, SOME {cons, ...}) =>
                     let
                       val constant = Vector.map (fn (_, arg) => not (isSome arg)) cons
                       val constants = Vector.foldl (fn (c, n) => if c then n + 1 else n) 0 constant
                     in SOME {stamp = stamp, constant = constant, constants = constants, objects = Vector.length constant - constants} end
                 | _ => NONE
             in StampTable.insert (!datatypes, stamp, cs); cs end)
    | _ => NONE
  (* The same of a variable of Mid that names a part of a sum, whose
     variable of Low is of more than one type (defAny), by its binder's; and
     of a global, whose read has no type, by the one it is bound at. *)
  val valueConstructors : L.constructors StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Lower.valueConstructors", valueConstructors, StampTable.copy)
  fun noteConstructors (x : int, t : Ty.ty) : unit =
    case constructorsOf t of SOME cs => StampTable.insert (!valueConstructors, x, cs) | NONE => ()
  val globalConstructors : L.constructors IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.globalConstructors", globalConstructors)
  fun noteGlobal (g : int, t : Ty.ty) : unit =
    case constructorsOf t of SOME cs => globalConstructors := IntMap.insert (!globalConstructors, g, cs) | NONE => ()

  (* A variable whose value is not made where it is bound (M11): a tuple
     used once, whose parts a constructor made of its fields, or a field
     taken of it, uses as they are (Parts); or the argument of a constructor
     value made of its fields, each of whose uses takes a field (Fields: the
     tag, the number of fields, the value). A use that needs it whole makes
     it there (var). Its parts are variables of the function that binds it,
     whose id it is kept with: a function that captures it reads it whole
     from its closure, made where the closure is. *)
  datatype virt = Parts of L.var list | Fields of int * int * L.var | Sum of L.var * L.var list
  val virtuals : (int * virt) StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Lower.virtuals", virtuals, StampTable.copy)
  (* the Low variables of a virt, in order, and a virt of others *)
  fun virtVars (v : virt) : L.var list =
    case v of Parts vs => vs | Fields (_, _, v) => [v] | Sum (v, vs) => v :: vs
  fun virtWith (v : virt, hs : L.var list) : virt =
    case (v, hs) of
      (Parts _, _) => Parts hs
    | (Fields (tag, n, _), [h]) => Fields (tag, n, h)
    | (Sum _, h :: rest) => Sum (h, rest)
    | _ => Error.bug "Lower: a virt of other parts"
  (* What a loop (Mid.JoinRec; mid-proposals M4) carries round as
     parameters of its head besides its own: by its label, each variable of
     Mid its body reads that is bound in the function before it, whole or
     as the parts of a value not made (virt) *)
  datatype carry = CWhole of int | CVirt of int * virt
  val loopCarries : carry list StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Lower.loopCarries", loopCarries, StampTable.copy)
  (* Of a variable of Mid bound to a call of a function that returns its
     datatype in globals (a virt Sum), that function, whose constructors
     returned as their tuples' fields (Results.sumNest) its deconstructions
     read so (ir-and-optimization D4 A) *)
  val sumCalls : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Lower.sumCalls", sumCalls, StampTable.copy)
  fun nestedOf (a : M.atom, tag : int) : int option =
    case a of
      M.Var (y, _) => (case StampTable.find (!sumCalls, y) of SOME g => nestTag (g, tag) | NONE => NONE)
    | _ => NONE

  val int32Max : IntInf.int = IntInf.fromInt 1073741823

  (* A test of many tags (D5 B; big-adts M9): from caseTableMin arms a
     Switch whose table has up to caseHoles slots an arm, the holes the
     default's; where none fits, a halving of the tags down to caseLeafMax
     arms (searchOf). Below caseTableMin, a Switch of about four slots an
     arm, or a test of each arm in turn, as before. *)
  val caseTableMin = 32
  val caseHoles = 8
  val caseLeafMax = 4
  val maxSwitch = 1000000   (* the entries of a Switch's table: Isa.Count *)
  val int32Min : IntInf.int = IntInf.fromInt ~1073741824

  (* The arm that a Case of a constant takes, which -O0 has not folded: a
     constant constructor's by its tag, an int's, a char's or a word's by
     its value; NONE of anything else. The other arms are dead, make no
     code, and would take the constant apart as a constructor it is not
     (LowShapes). *)
  fun constantArm (a : M.atom, arms : (int * M.exp) list, d : M.exp option) : M.exp option =
    let fun arm is = case List.find (fn (k, _) => is k) arms of SOME (_, e) => SOME e | NONE => d
    in
      case a of
        M.Con0 (tag, _) =>
          (case arm (fn t => t = tag) of
             NONE => bug ("a case of constant constructor " ^ Int.toString tag ^ " with no arm of its tag")
           | e => e)
      | M.Const (c, t) =>
          (case (kindOfTy t, c) of
             (NONE, _) => NONE
           | (_, Literal.CInt i) => arm (fn k => IntInf.fromInt k = i)
           | (_, Literal.CChar i) => arm (fn k => k = i)
           | (_, Literal.CWord w) => arm (fn k => IntInf.fromInt k = w)
           | _ => d)
      | _ => NONE
    end

  (* The free variables of e, those in bound left out, added to acc; each
     function's are worked out once (captures). They are those of the code
     Lower makes of it, so that a closure captures nothing its function
     never reads. *)
  fun free (e : M.exp, bound0 : unit IntMap.map, acc : unit IntMap.map) : unit IntMap.map =
    let
      (* what is bound, in one table for the walk: each variable is bound
         once, so one bound in a branch is used in no other *)
      val bound : unit StampTable.table = StampTable.table 64
      val () = IntMap.appi (fn (x, ()) => StampTable.insert (bound, x, ())) bound0
      fun isBound x = isSome (StampTable.find (bound, x))
      fun var (x, acc) = if isBound x then acc else IntMap.insert (acc, x, ())
      fun atom (a, acc) =
        case a of
          M.Var (x, _) => var (x, acc)
        | _ => acc
      fun atoms (xs, acc) = List.foldl atom acc xs
      fun rhs (r, acc) = M.foldAtomsOfRhs atom acc r
      fun bind x = StampTable.insert (bound, x, ())
      fun go (e, acc) =
        case e of
          M.Let (x, _, r, b) =>
            (* a tuple or a constructor nothing uses is not made (exp,
               below): what it would hold is not read *)
            let val acc = if usesOf x = 0 andalso (case r of M.Tuple (_ :: _) => true | M.Con _ => true | _ => false)
                          then acc else rhs (r, acc)
            in bind x; go (b, acc) end
        | M.Fun (fs, b) =>
            (List.app (fn f => bind (#name f)) fs;
             go (b, List.foldl (fn (f, acc) =>
                                  List.foldl (fn (x, acc) => if isBound x then acc else IntMap.insert (acc, x, ()))
                                             acc (capturesOf f)) acc fs))
        | M.Join (_, ps, body, s) => (List.app (fn (x, _) => bind x) ps; go (s, go (body, acc)))
        | M.JoinRec (_, ps, body, s) => (List.app (fn (x, _) => bind x) ps; go (s, go (body, acc)))
        | M.Jump (_, xs) => atoms (xs, acc)
        | M.If (c, t, f) => go (f, go (t, atom (c, acc)))
        | M.Handle (a, x, h) => let val acc = go (a, acc) in bind x; go (h, acc) end
        | M.Raise a => atom (a, acc)
        | M.Return r => rhs (r, acc)
        | M.Mark (_, a) => go (a, acc)
        | M.Case (a, arms, d) =>
            (case constantArm (a, arms, d) of
               SOME e => go (e, acc)
             | NONE => List.foldl go (atom (a, acc)) (M.caseExps (arms, d)))
    in
      go (e, acc)
    end

  (* What a function captures: the variables free in it, but itself, in the
     order of their stamps; its siblings of a group are among them. Whether
     it names itself is found on the same walk (selfRefs). *)
  and capturesOf (f : M.fundef) : int list =
    case IntMap.find (!captures, #name f) of
      SOME cs => cs
    | NONE =>
        let
          val bound = List.foldl (fn ((x, _), m) => IntMap.insert (m, x, ())) IntMap.empty (#params f)
          val fv = free (#body f, bound, IntMap.empty)
          val self = IntMap.member (fv, #name f)
          val cs = IntMap.keys (if self then IntMap.remove (fv, #name f) else fv)
        in
          captures := IntMap.insert (!captures, #name f, cs);
          selfRefs := IntMap.insert (!selfRefs, #name f, self);
          cs
        end

  (* ---- the functions being made ---- *)

  val funcs : L.func list ref = ref []
  val () = CompilerState.cellRoot ("Lower.funcs", funcs)
  val nextFuncId = ref 0
  val () = CompilerState.cellRoot ("Lower.nextFuncId", nextFuncId)
  val () = Pass.counter nextFuncId

  (* The functions of the top level, by their globals: known ones, and the
     id each is made with, which a known call made before it is given at
     the end (resolve). *)
  val knownFuns : unit IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.knownFuns", knownFuns)
  val globalFids : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.globalFids", globalFids)
  fun isKnown g = IntMap.member (!knownFuns, g)

  (* A unit (not Pass.whole; docs/plans/incremental-compilation.md, M2):
     the functions of the top level of the units before it, which a known
     call may call too, by their globals; and those this unit calls, each
     by the id it is given here, after the unit's own functions, which the
     linker replaces (Link). A unit's top level ends in a tail call of the
     next unit's, by the stamp nextUnit. *)
  val knownBefore : unit IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.knownBefore", knownBefore)
  val imported : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Lower.imported", imported)
  val nextUnit = ~1

  (* A function being made: its id, its blocks so far, the block being
     filled, and how it reads the variables it captures. *)
  type builder = {fid : int, blocks : L.block list ref, label : L.label ref, params : L.var list ref, instrs : L.instr list ref,
                  open' : bool ref, nextLabel : int ref, nvars : int ref, env : int StampTable.table, self : int option,
                  span : Source.span option ref, head : L.label option ref,
                  reps : L.rep StampTable.table,   (* what each variable holds, where known (RAny otherwise) *)
                  tys : Ty.ty option array ref}  (* each variable's Mid type, where known *)

  (* The Mid type of each Low variable where Lower knows it, by function id,
     of the program last lowered, for the check of shapes (LowShapes; the
     linting roadmap's D14 and M6): a function's is known while it is made
     (tested reads it), and kept where that check runs, from level 1 of the
     lint (keepTys, which Lower.program sets). A variable defAny made, of
     more than one type on purpose, has none; nor has one whose first type
     another gave (setTy), as with its representation. *)
  val lastTys : Ty.ty option array ref StampTable.table ref = ref (StampTable.table 1)
  (* a ref of a table, as the state's audit has it (tools/compiler): the
     table copied, its arrays shared, which only the lowering of one program
     and the check of it after read *)
  val () = CompilerState.refRoot ("Lower.lastTys", lastTys, StampTable.copy)
  val keepTys = ref false
  val () = CompilerState.cellRoot ("Lower.keepTys", keepTys)
  (* whether the shapes will be checked, which LowShapes sets *)
  val shapesChecked : (unit -> bool) ref = ref (fn () => false)
  val () = CompilerState.cellRoot ("Lower.shapesChecked", shapesChecked)

  (* The representation of a value of a type (Low.rep): the built-in types
     by their names; a datatype by its constructors (nullary only: a
     T_CON0; none nullary: in the heap; both: either); a tuple, a
     function, an exception in the heap; a type variable any. *)
  (* open_layout's descriptor (docs/ir.md, Open constructors): the fields the
     constructor tag of the datatype its type takes is laid out in, 0 where
     it boxes its argument, by the datatype's layout now (Ty.layoutOf), after
     the expansion decided it *)
  fun openLayout (t : Ty.ty, tag : int) : int =
    case Ty.view t of
      Ty.Arrow (d, _) =>
        (case Ty.view d of
           Ty.Con (s, _, _) =>
             (case List.find (fn (t', _) => t' = tag) (Ty.layoutOf s) of
                SOME (_, SOME n) => n
              | _ => 0)
         | _ => bug "open_layout of what is no datatype")
    | _ => bug "open_layout of no function type"

  fun repOfTy (t : Ty.ty) : L.rep =
    case Ty.view t of
      Ty.Tuple [] => L.RUnit
    | Ty.Tuple _ => L.RPtr
    | Ty.Arrow _ => L.RPtr
    | Ty.ExnCon => L.RPtr
    | Ty.Gen _ => L.RAny
    | Ty.Var _ => L.RAny
    (* a type variable applied: what it stands for is not known here *)
    | Ty.App _ => L.RAny
    (* a polymorphic field's value is its body's: no type is passed *)
    | Ty.Forall (_, b) => repOfTy b
    | Ty.Con (stamp, name, _) =>
        if stamp = #stamp Types.intTycon then L.RInt
        else if stamp = #stamp Types.wordTycon then L.RWord
        else if Types.isInt64Stamp stamp then L.RInt64
        else if Types.isWord64Stamp stamp then L.RWord64
        else if stamp = #stamp Types.realTycon then L.RReal
        else if stamp = #stamp Types.charTycon then L.RChar
        else if stamp = #stamp Types.stringTycon then L.RPtr
        else if stamp = #stamp Types.bytearrayTycon then L.RPtr
        else if stamp = #stamp Types.realarrayTycon then L.RPtr
        else if stamp = #stamp Types.exnTycon then L.RPtr
        else
          case Ty.datatypeOf stamp of
            SOME {nullary, withArg, ...} =>
              if nullary andalso withArg then L.RCon
              else if nullary then L.RCon0
              else if withArg then L.RPtr
              else L.RAny
          | NONE =>
              (* a type name of the basis the elaborator made no datatype of:
                 array, vector, ref, and the abstract ones, are in the heap;
                 by stamp, since a parameter's abstract type of that name
                 reaches here *)
              if List.exists (fn c => stamp = #stamp c) [Types.arrayTycon, Types.vectorTycon, Types.refTycon]
              then L.RPtr else L.RAny
  fun setRep (b : builder, x : L.var, r : L.rep) =
    if r = L.RAny then () else
    case StampTable.find (#reps b, x) of
      SOME _ => ()   (* the first word stands: a variable that is another's has the other's *)
    | NONE => StampTable.insert (#reps b, x, r)
  (* its type: the first word stands, and a variable defAny made, which
     holds each constructor's field of a datatype, has none *)
  fun setTy (b : builder, x : L.var, t : Ty.ty) =
    if x < 0 then ()
    else
      let
        val a = !(#tys b)
        val a = if x < Array.length a then a
                else let val a' = Array.array (Int.max (2 * Array.length a, x + 1), NONE)
                     in Array.copy {src = a, dst = a', di = 0}; #tys b := a'; a' end
      in
        case Array.sub (a, x) of
          SOME _ => ()
        | NONE => (case StampTable.find (#reps b, x) of SOME L.RAny => () | _ => Array.update (a, x, SOME t))
      end
  fun tyOf (b : builder, x : L.var) : Ty.ty option =
    let val a = !(#tys b) in if x >= 0 andalso x < Array.length a then Array.sub (a, x) else NONE end

  (* What a test of v's tag is told of its datatype's constructors, where v
     is the atom a's value: none of a value that is an immediate whatever its
     type says, as its representation has it -- of a datatype of constants,
     or the tag alone of one returned in globals *)
  fun tested (b : builder, a : M.atom, v : L.var) : L.constructors option =
    case StampTable.find (#reps b, v) of
      SOME L.RCon0 => NONE
    | _ =>
        case (tyOf (b, v), a) of
          (SOME t, _) => constructorsOf t
        | (NONE, M.Var (x, _)) => StampTable.find (!valueConstructors, x)
        | (NONE, M.Global (g, _)) =>
            (case IntMap.find (!globalConstructors, g) of
               NONE => (case !MidLint.importedScheme g of SOME (_, t) => constructorsOf t | NONE => NONE)
             | cs => cs)
        | _ => NONE

  (* to what from is, its representation and its type, where known: a
     loop's parameter for a value it carries (joinRecOf) *)
  fun copyRepTy (b : builder, from : L.var, to : L.var) : unit =
    ((case StampTable.find (#reps b, from) of
        SOME L.RAny => StampTable.insert (#reps b, to, L.RAny)
      | SOME r => setRep (b, to, r)
      | NONE => ());
     case tyOf (b, from) of SOME t => setTy (b, to, t) | NONE => ())

  fun newLabel (b : builder) = let val l = !(#nextLabel b) in #nextLabel b := l + 1; l end
  (* a variable of Low: numbered from 0 in each function, so that a target
     keeps what it knows of them in arrays *)
  fun newVar (b : builder) = let val v = !(#nvars b) in #nvars b := v + 1; v end
  fun emit (b : builder, i) = if !(#open' b) then #instrs b := i :: !(#instrs b) else ()
  (* What a global holds: as its type says, or an earlier unit's by its
     scheme. No code reads it before it is set: the top level names none
     before its definition, nor may a function that it calls (MidLint). *)
  fun repOfGlobal (g : int) : L.rep =
    case IntMap.find (!globalReps, g) of
      SOME r => r
    | NONE => (case !MidLint.importedScheme g of SOME (_, t) => repOfTy t | NONE => L.RAny)
  (* A variable defined by an operation, with the representation that the
     operation alone tells: where nothing names the value (a tuple made
     again), or what names it is of a variable type *)
  fun def (b : builder, oper) =
    let val x = newVar b
    in
      emit (b, L.Def (x, oper));
      case oper of
        L.Tuple (_ :: _) => setRep (b, x, L.RPtr)
      | L.Closure _ => setRep (b, x, L.RPtr)
      | L.Self => setRep (b, x, L.RPtr)
      | L.Global g => setRep (b, x, repOfGlobal g)
      | _ => ();
      x
    end
  (* a variable defined by an operation whose representation is known *)
  fun defAs (b : builder, oper, r : L.rep) = let val x = def (b, oper) in setRep (b, x, r); x end
  (* one whose value is of more than one representation, whatever a later
     binding of it says: a datatype's global, in which each constructor
     leaves a field of its own (results) -- an int of one, a string of
     another -- read before the match takes the constructor apart *)
  fun defAny (b : builder, oper) = let val x = def (b, oper) in StampTable.insert (#reps b, x, L.RAny); x end
  fun finish (b : builder, t : L.transfer) =
    if !(#open' b) then
      (#blocks b := {label = !(#label b), params = !(#params b), instrs = List.rev (!(#instrs b)), transfer = t}
                    :: !(#blocks b);
       #open' b := false)
    else ()
  fun start (b : builder, l, params) =
    (if !(#open' b) then bug "a block started before the last was finished" else ();
     #label b := l; #params b := params; #instrs b := []; #open' b := true)

  (* x not made (virt) in the function being made: NONE where it is made, or
     is another function's *)
  fun virtualVar (b : builder, x : int) : virt option =
    case StampTable.find (!virtuals, x) of
      SOME (owner, v) => if owner = #fid b then SOME v else NONE
    | NONE => NONE
  fun virtualOf (b : builder, a : M.atom) : virt option =
    case a of M.Var (x, _) => virtualVar (b, x) | _ => NONE
  fun setVirtual (b : builder, x : int, v : virt) : unit = StampTable.insert (!virtuals, x, (#fid b, v))

  (* Where the value of an expression goes: returned from the function, to a
     block (as its parameter) with the handlers pushed when it was made, or
     to what follows it in the same block. *)
  datatype ret = FunRet | ToBlock of L.label * int | Cont of L.var -> unit

  (* What an expression is lowered in: where its value goes, how many
     handlers the function has pushed, its join points (with the handlers
     pushed where each was made), and the variable of Low each variable of
     Mid bound in the function is. *)
  type cx = {ret : ret, depth : int, labels : (L.label * int) IntMap.map, subst : L.var StampTable.table}

  (* What the REPL's debugger needs of each function (`-g`; the REPL
     roadmap's M12), where debugInfo says so: the variables of Mid bound in
     it, each with the variable of Low it is, and those it captures, each
     with its slot of the closure's environment; by the function's id.
     Kept for the function being lowered in binds, and the functions it is
     in on a stack. *)
  val debugInfo = ref false
  val () = CompilerState.cellRoot ("Lower.debugInfo", debugInfo)
  (* rune --check-casts (docs/ir.md, Suspensions; the haskell98 roadmap's
     D5): each cast whose result is no suspension asks that its value be
     evaluated (any_check). Off, the code is what it would be without it. *)
  val checkCasts = ref false
  val () = CompilerState.cellRoot ("Lower.checkCasts", checkCasts)
  val debugVars : {id : int, vars : (int * L.var) list, env : (int * int) list} list ref = ref []
  val () = CompilerState.cellRoot ("Lower.debugVars", debugVars)
  (* and, from the register target, the register of each variable of Low
     and the byte of the function's code where it has been set, ~1 for
     none, by the function's id (Regs, whose signature has no room) *)
  val debugRegs : (int * int vector * int vector) list ref = ref []
  val () = CompilerState.cellRoot ("Lower.debugRegs", debugRegs)
  val binds : (int * L.var) list ref = ref []
  val () = CompilerState.cellRoot ("Lower.binds", binds)

  (* x is v from here on: in one table for the function, since each variable
     of Mid is bound once *)
  fun bindAs (cx : cx, x : int, v : L.var) : cx =
    (StampTable.insert (#subst cx, x, v); if !debugInfo then binds := (x, v) :: !binds else (); cx)

  (* An expression with one way out, and that at its end: its value can go
     on in the same block. *)
  fun straight (e : M.exp) : bool =
    case e of
      M.Let (_, _, _, b) => straight b
    | M.Fun (_, b) => straight b
    | M.Mark (_, a) => straight a
    | M.Return _ => true
    | M.Join _ => false
    | M.JoinRec _ => false
    | M.Jump _ => false
    | M.If _ => false
    | M.Handle _ => false
    | M.Raise _ => false
    | M.Case _ => false

  (* Whether f calls itself in tail position of its body, where no handler
     is pushed: the calls a loop makes of it. *)
  fun loops (f : M.fundef) : bool =
    let
      fun self (M.Global (g, _)) = g = #name f andalso isKnown g
        | self (M.Var (x, _)) = x = #name f
        | self _ = false
      fun tail e =
        case e of
          M.Let (_, _, _, b) => tail b
        | M.Fun (_, b) => tail b
        | M.Join (_, _, body, s) => tail body orelse tail s
        | M.JoinRec (_, _, body, s) => tail body orelse tail s
        | M.If (_, t, e) => tail t orelse tail e
        | M.Handle (_, _, h) => tail h      (* its body is no tail position *)
        | M.Return (M.App (g, xs)) => self g andalso List.length xs = List.length (#params f)
        | M.Mark (_, a) => tail a
        | M.Case (_, arms, d) => List.exists tail (M.caseExps (arms, d))
        | M.Jump _ => false
        | M.Raise _ => false
        | M.Return _ => false
    in tail (#body f) end

  (* Whether f is a suspension's code (Low.suspensionCode), by what its own
     code says; one that captures nothing has nothing to read at its entry. *)
  fun suspension (f : M.fundef) : bool =
    not (List.null (capturesOf f))
    andalso M.fold {rhs = fn (M.Prim (p, _, _), acc) => acc orelse p = "thunk_blackhole" orelse p = "thunk_self_update"
                           | (_, acc) => acc,
                    atom = fn (_, acc) => acc, jump = fn (_, acc) => acc, fundef = fn (_, acc) => acc}
                   false (#body f)

  (* ---- lowering ---- *)

  (* Where the code of f before the first position of its body came from:
     where f is declared, or, of one that has no place (Mid.fundef), where
     it is made in b, since the bytecode's line table, which says nothing
     of code of no position, would put it down to the function before *)
  fun placeOf (b : builder, f : M.fundef) : Source.span option =
    case #place f of NONE => !(#span b) | place => place

  fun function (f : M.fundef, pos : Source.span option, group : int) : int =
    let
      val id = !nextFuncId
      val () = nextFuncId := id + 1
      val cs = capturesOf f
      val () = if null (#params f) then bug "a function of no parameter" else ()
      val recursive = group > 1 orelse IntMap.find (!selfRefs, #name f) = SOME true
      val name =
        case #label f of
          SOME n => n
        | NONE => if recursive then "fn" ^ Int.toString (#name f) else "fn"
      val b : builder = {fid = id, blocks = ref [], label = ref 0, params = ref [], instrs = ref [], open' = ref false,
                         nextLabel = ref 0, nvars = ref 0,
                         env = let val t = StampTable.table 16
                               in ignore (List.foldl (fn (x, i) => (StampTable.insert (t, x, i); i + 1)) 0 cs); t end,
                         self = SOME (#name f), span = ref pos, head = ref NONE, reps = StampTable.table 64,
                         tys = ref (Array.array (64, NONE))}
      val () = if !keepTys then StampTable.insert (!lastTys, id, #tys b) else ()
      val ps = List.map (fn (x, t) => let val v = newVar b in setRep (b, v, repOfTy t); setTy (b, v, t); (x, v) end) (#params f)
      val () = start (b, newLabel b, [])
      (* A suspension's code reads what it captured here, before it goes
         under evaluation, after which the collector follows none of its
         closure's fields (BLACKHOLE), or before a lazy ML one's closure may
         have become an indirection, of which it follows the first alone:
         each is a variable of it from here on, which a loop carries round
         as it does any other (joinRecOf). *)
      val cx = {ret = FunRet, depth = 0, labels = IntMap.empty, subst = StampTable.table 64}
      fun bindTo (x, v) = StampTable.insert (#subst cx, x, v)
      val lazy = suspension f
      val () = if lazy then List.app (fn x => bindTo (x, var (b, cx, x))) cs else ()
      (* a loop: the entry jumps to the head, whose parameters the body
         reads, and which the calls of the loop jump back to; not of a
         suspension's code, which nothing calls (MidLint) *)
      val bound =
        if not lazy andalso loops f then
          let
            val l = newLabel b
            val hs = List.map (fn (x, t) => let val v = newVar b in setRep (b, v, repOfTy t); setTy (b, v, t); (x, v) end) (#params f)
          in
            finish (b, L.Goto (l, List.map #2 ps)); start (b, l, List.map #2 hs); #head b := SOME l; hs
          end
        else ps
      val outer = !binds
      val () = binds := (if !debugInfo then List.rev bound else [])
      val outerSlots = !currentSlots
      val outerSum = !currentSum
      val outerResult = !currentResult
      val () = currentSlots := IntMap.find (!slotFuns, #name f)
      val () = currentSum := IntMap.find (!sumFuns, #name f)
      val () = currentResult := #result f
      val () = List.app bindTo bound
      val () = exp (b, #body f, cx)
      val () = (currentSlots := outerSlots; currentSum := outerSum; currentResult := outerResult)
      (* what it returns: a datatype's tag where it returns the datatype in
         globals, the first field where it returns a tuple so *)
      val result =
        if isSome (IntMap.find (!sumFuns, #name f)) then L.RCon0
        else
          case IntMap.find (!slotFuns, #name f) of
            SOME _ => (case Ty.view (#result f) of Ty.Tuple (t :: _) => repOfTy t | _ => L.RAny)
          | NONE => repOfTy (#result f)
      val () =
        if !debugInfo then
          debugVars := {id = id, vars = !binds, env = #2 (List.foldl (fn (c, (i, acc)) => (i + 1, (c, i) :: acc)) (0, []) cs)}
                       :: !debugVars
        else ()
      val () = binds := outer
    in
      funcs := {id = id, name = name, params = List.map #2 ps, ncaptured = List.length cs, nvars = !(#nvars b),
                blocks = List.rev (!(#blocks b)), pos = pos,
                reps = Vector.tabulate (!(#nvars b), fn x => case StampTable.find (#reps b, x) of SOME r => r | NONE => L.RAny),
                result = result, captures = []}
               :: !funcs;
      id
    end

  (* The variable an atom's value is in, made here where it is a constant,
     a global or a captured value. *)
  and atom (b : builder, cx : cx, a : M.atom) : L.var =
    case a of
      M.Var (x, _) => var (b, cx, x)
    | M.Global (g, _) => def (b, L.Global g)
    | M.Const (c, t) => defAs (b, L.Const c, repOfTy t)
    | M.Con0 (tag, t) => let val v = defAs (b, L.Con0 tag, repOfTy t) in setTy (b, v, t); v end
    | M.Unit => defAs (b, L.Unit, L.RUnit)

  and var (b : builder, cx : cx, x : int) : L.var =
    case StampTable.find (#subst cx, x) of
      SOME y => y
    | NONE =>
        case StampTable.find (#env b, x) of
          SOME i =>
            let val v = defAs (b, L.Env i, getOpt (StampTable.find (!capturedReps, x), L.RAny))
            in case StampTable.find (!capturedTys, x) of SOME t => setTy (b, v, t) | NONE => (); v end
        | NONE =>
            if #self b = SOME x then def (b, L.Self)
            else
              case virtualVar (b, x) of
                SOME (Parts vs) => def (b, L.Tuple vs)
              | SOME (Sum (v, _)) => v
              | SOME (Fields (tag, n, v)) => def (b, L.Tuple (List.tabulate (n, fn i => def (b, L.Field (tag, i, v)))))
              | NONE => bug ("v" ^ Int.toString x ^ " is not in scope")

  and oper (b : builder, cx : cx, r : M.rhs) : L.operation =
    let fun at a = atom (b, cx, a)
    in
      case r of
        M.Atom _ => bug "an atom as an operation"
      | M.App (M.Global (g, _), xs) => if isKnown g then L.CallK (g, List.map at xs) else unknown (b, cx, r)
      | M.App _ => unknown (b, cx, r)
      (* the primitives of the functors' code (docs/ir.md, Functors compiled once), which
         only the compiler makes: an open constructor's descriptor tested
         for 0 and worked out from its datatype's layout, as it is now
         (functor_view is no operation: value) *)
      | M.Prim ("open_cast", _, xs) => L.Prim ("unsafe_cast", List.map at xs)
      | M.Prim ("open_fits", _, xs) => L.Prim ("imm_eq", List.map at xs)
      (* a global that is set again, read here: a value of its own, since a
         target may read a global anew where its value is used (Low.idle) *)
      | M.Prim ("global_read", _, xs) => L.Prim ("unsafe_cast", List.map at xs)
      (* the runtime's walk, which an equality function of Simplify gives a
         comparison whose budget ran out *)
      | M.Prim ("eq_walk", _, xs) => L.Prim ("poly_eq", List.map at xs)
      | M.Prim ("open_layout", t, [M.Const (Literal.CInt tag, _)]) => L.Const (Literal.CInt (IntInf.fromInt (openLayout (t, IntInf.toInt tag))))
      (* BLACKHOLE takes no operand: the unit is not made *)
      | M.Prim ("thunk_blackhole", _, _) => L.Prim ("thunk_blackhole", [])
      | M.Prim (p, _, xs) => L.Prim (p, List.map at xs)
      | M.Tuple xs => L.Tuple (List.map at xs)
      | M.Select (i, a) =>
          (case virtualOf (b, a) of
             SOME (Fields (tag, _, v)) => L.Field (tag, i, v)
           | SOME (Parts vs) => bug "a field of a tuple not made, as an operation"
           | SOME (Sum _) => bug "a field of a constructor returned in globals"
           | NONE => L.Select (i, at a))
      | M.Con (tag, t, a) =>
          (case Rep.fields (t, tag) of
             NONE => L.Con (tag, [at a])
           | SOME n =>
               (* one object of the fields of its argument *)
               (case virtualOf (b, a) of
                  SOME (Parts vs) => L.Con (tag, vs)
                | SOME (Fields (tag', _, v)) => L.Con (tag, List.tabulate (n, fn i => def (b, L.Field (tag', i, v))))
                | SOME (Sum _) => bug "a constructor returned in globals, as an argument"
                | NONE => let val v = at a in L.Con (tag, List.tabulate (n, fn i => def (b, L.Select (i, v)))) end))
      | M.Decon (tag, t, a) =>
          (case Rep.fields (t, tag) of
             NONE => L.Decon (tag, at a)
           | SOME n =>
               (* the argument whole, where a use needs it so: a copy *)
               let val v = at a in L.Tuple (List.tabulate (n, fn i => def (b, L.Field (tag, i, v)))) end)
      | M.ConTag a => L.ConTag (at a)
      | M.NewExn n => L.NewExn n
      | M.BuiltinExn k => L.BuiltinExn k
      | M.MkExn (c, a) => let val c = at c in L.MkExn (c, at a) end
      | M.ExnCon a => L.ExnCon (at a)
      | M.ExnArg (_, a) => L.ExnArg (at a)
      | M.SetGlobal (g, a) => L.SetGlobal (g, at a)
    end

  (* a call through a closure, of one argument, or of more (D15 C: the
     register target's CALLN, which tests the closure's arity) *)
  and unknown (b, cx, r : M.rhs) : L.operation =
    case r of
      M.App (f, [a]) => let val f = atom (b, cx, f) in L.Call (f, atom (b, cx, a)) end
    | M.App (f, xs as _ :: _ :: _) => let val f = atom (b, cx, f) in L.CallN (f, List.map (fn a => atom (b, cx, a)) xs) end
    | _ => bug "a call of no argument through a closure"

  (* a call of a function that returns in globals: its first field and
     the others, read at once, each of the representation of its type --
     from the return area, at each one's place, on the register target *)
  and slotParts (b, cx, g : int, n : int, xs : M.atom list, ts : Ty.ty list, taken : int list option) : L.var list =
    let
      val v0 = defAs (b, L.CallK (g, List.map (fn a => atom (b, cx, a)) xs), repOfTy (hd ts))
      val () = setTy (b, v0, hd ts)
      fun slot (i, s, t) =
        let val v = defAs (b, if !areaOn then L.Extra (slotPlace (n, i)) else L.Slot s, repOfTy t)
        in setTy (b, v, t); v end
      fun read (i, s, t) =
        case taken of
          SOME is => if List.exists (fn j => j = i) is then slot (i, s, t) else v0
        | NONE => slot (i, s, t)
    in
      v0 :: ListPair.map (fn ((i, s), t) => read (i, s, t))
                         (ListPair.zip (List.tabulate (n - 1, fn i => i + 1), slotsOf n), tl ts)
    end

  and value (b, cx, r : M.rhs) : L.var =
    case r of
      M.Atom a => atom (b, cx, a)
    (* a record as one of less general slots, which lies as it does *)
    | M.Prim ("functor_view", _, [a]) => atom (b, cx, a)
    (* a cast into a suspension is no instruction: its value, under another
       name (docs/ir.md, Suspensions), of the representation of the type it
       is cast from where it has none yet, so that a force of it is the
       value itself. So is a cast
       into the erased type, any (The erased type; D12 of the mid-proposals
       roadmap), which costs nothing: a value of every representation is
       held where any is as it is (Low's order, x <= any), its variable
       keeping its own, which a register's home in tier 2 goes by, so that
       no representation changes; and, as any may hold a suspension, it is
       not checked either (--check-casts) *)
    | M.Prim ("unsafe_cast", pt, [a]) =>
        if castsToSusp pt orelse castsToAny pt then
          let val v = atom (b, cx, a)
          in (case Ty.view pt of Ty.Arrow (from, _) => setRep (b, v, repOfTy from) | _ => ()); v end
        else if !checkCasts then tyOfRhs (b, defAs (b, L.Prim ("any_check", [atom (b, cx, a)]), repOfRhs r), r)
        else tyOfRhs (b, defAs (b, oper (b, cx, r), repOfRhs r), r)
    (* and a force of what the code knows is no suspension, which such a
       cast made: the value itself, which a register of a representation
       holds (a suspension's is any) *)
    | M.Prim ("thunk_force", _, [a]) =>
        let val v = atom (b, cx, a)
        in
          (* not one of any, which defAny says of a global's field that
             results return a datatype in: it holds what each constructor
             leaves there *)
          case StampTable.find (#reps b, v) of
            SOME rep => if rep = L.RAny then tyOfRhs (b, defAs (b, L.Prim ("thunk_force", [v]), repOfRhs r), r) else v
          | NONE => tyOfRhs (b, defAs (b, L.Prim ("thunk_force", [v]), repOfRhs r), r)
        end
    | M.App (M.Global (g, _), xs) =>
        (case IntMap.find (!slotFuns, g) of
           SOME n => def (b, L.Tuple (slotParts (b, cx, g, n, xs, List.tabulate (n, fn _ => Ty.var 0), NONE)))
         | NONE => tyOfRhs (b, defAs (b, oper (b, cx, r), repOfRhs r), r))
    | M.Select (i, a) =>
        (case virtualOf (b, a) of
           SOME (Parts vs) => List.nth (vs, i)
         | _ => def (b, oper (b, cx, r)))
    | M.Decon (tag, t, a) =>
        (case virtualOf (b, a) of
           SOME (Sum (_, vs)) =>
             (case (Rep.fields (t, tag), nestedOf (a, tag)) of
                (SOME n, _) => def (b, L.Tuple (List.take (vs, n)))
              | (NONE, SOME k) => def (b, L.Tuple (List.take (vs, k)))
              | (NONE, NONE) => hd vs)
         | _ => tyOfRhs (b, defAs (b, oper (b, cx, r), repOfRhs r), r))
    | _ => tyOfRhs (b, defAs (b, oper (b, cx, r), repOfRhs r), r)

  (* whether a cast's type, at its use, gives a suspension *)
  and castsToSusp (pt : Ty.ty) : bool =
    case Ty.view pt of
      Ty.Arrow (_, res) => (case Ty.view res of Ty.Con (stamp, _, _) => stamp = #stamp Types.suspTycon | _ => false)
    | _ => false

  (* whether a cast's type, at its use, gives the erased type *)
  and castsToAny (pt : Ty.ty) : bool =
    case Ty.view pt of Ty.Arrow (_, res) => Ty.isAny res | _ => false

  (* its type where the operation's own says, as repOfRhs: a primitive's
     result at this use, a constructor's datatype, an exception's argument *)
  and tyOfRhs (b, v : L.var, r : M.rhs) : L.var =
    (case r of
       M.Prim (_, pt, _) => (case Ty.view pt of Ty.Arrow (_, res) => setTy (b, v, res) | _ => ())
     | M.Con (_, t, _) => setTy (b, v, t)
     | M.ExnArg (t, _) => setTy (b, v, t)
     | M.Atom _ => ()
     | M.App _ => ()
     | M.Tuple _ => ()
     | M.Select _ => ()
     | M.Decon _ => ()
     | M.ConTag _ => ()
     | M.NewExn _ => ()
     | M.BuiltinExn _ => ()
     | M.MkExn _ => ()
     | M.ExnCon _ => ()
     | M.SetGlobal _ => ();
     v)

  (* what an operation makes, where its shape says: a primitive's result
     from its type at this use, a tuple, a constructor, an exception in the
     heap, a tag an int; the rest the binder's type says (Let) *)
  and repOfRhs (r : M.rhs) : L.rep =
    case r of
      M.Prim (_, pt, _) => (case Ty.view pt of Ty.Arrow (_, res) => repOfTy res | _ => L.RAny)
    | M.Tuple (_ :: _) => L.RPtr
    | M.Tuple [] => L.RUnit
    | M.Con (_, t, _) => repOfTy t
    | M.ConTag _ => L.RInt
    | M.NewExn _ => L.RPtr
    | M.BuiltinExn _ => L.RPtr
    | M.MkExn _ => L.RPtr
    | M.ExnCon _ => L.RPtr
    | M.ExnArg (t, _) => repOfTy t
    | M.SetGlobal _ => L.RUnit
    | M.Atom _ => L.RAny
    | M.App _ => L.RAny
    | M.Select _ => L.RAny
    | M.Decon _ => L.RAny

  (* x bound to r, where its value need not be made there (virt) *)
  and virtualised (b, cx, x : int, r : M.rhs) : bool =
    case r of
      M.Tuple (xs as _ :: _ :: _) =>
        usesOf x = 1 andalso (setVirtual (b, x, Parts (List.map (fn a => atom (b, cx, a)) xs)); true)
    | M.Decon (tag, t, a) =>
        (case Rep.fields (t, tag) of
           SOME n =>
             usesOf x = selectsOf x
             andalso (setVirtual (b, x, Fields (tag, n, atom (b, cx, a))); true)
         | NONE => false)
    | M.Atom (a as M.Var _) =>
        (* another name for one: the same, where its uses would do *)
        (case virtualOf (b, a) of
           SOME (v as Parts _) => usesOf x = 1 andalso (setVirtual (b, x, v); true)
         | SOME (v as Fields _) => usesOf x = selectsOf x andalso (setVirtual (b, x, v); true)
         | SOME (v as Sum _) =>
             (setVirtual (b, x, v);
              (case a of
                 M.Var (y, _) => (case StampTable.find (!sumCalls, y) of SOME g => StampTable.insert (!sumCalls, x, g) | NONE => ())
               | _ => ());
              true)
         | NONE => false)
    | _ => false

  and pops (b, n) = if n <= 0 then () else (emit (b, L.Pop); pops (b, n - 1))

  (* Lower e into the block being filled, which it finishes, but for a Cont,
     whose rest fills it on. *)
  and exp (b : builder, e : M.exp, cx : cx) : unit =
    case e of
      (* unreachable (D12 of the mid-proposals roadmap): what a failed match
         does, Match raised; what follows it is dead *)
      M.Let (_, _, M.Prim ("unreachable", _, _), _) => unreachable b
    | M.Return (M.Prim ("unreachable", _, _)) => unreachable b
    | M.Let (x, scheme, r, body) =>
        (case (r, case r of M.App (M.Global (g, _), _) => IntMap.find (!sumFuns, g) | _ => NONE) of
           (M.App (M.Global (g, _), xs), SOME stamp) =>
             (* its tag, and what each global holds, read at once -- each
                place of the return area, on the register target *)
             let
               val v0 = defAs (b, L.CallK (g, List.map (fn a => atom (b, cx, a)) xs), L.RCon0)
               val read = case StampTable.find (!sumRead, x) of SOME n => n | NONE => 0
               val vs = List.tabulate (List.length (sumsOf stamp),
                                       fn i => if i >= read then v0
                                               else if !areaOn then defAny (b, L.Extra (i + 1))
                                               else defAny (b, L.Slot (List.nth (sumsOf stamp, i))))
             in
               (* a call that needs the value whole makes it here *)
               if isSome (StampTable.find (!rebuildCalls, x)) then
                 exp (b, body, bindAs (cx, x, rebuildSum (b, #2 scheme, g, v0, vs)))
               else (StampTable.insert (!sumCalls, x, g); setVirtual (b, x, Sum (v0, vs)); exp (b, body, cx))
             end
         | (M.Decon (tag, t, a), _) =>
             (case virtualOf (b, a) of
                SOME (Sum (_, vs)) =>
                  (case (Rep.fields (t, tag), nestedOf (a, tag)) of
                     (SOME n, _) => (setVirtual (b, x, Parts (List.take (vs, n))); exp (b, body, cx))
                   (* a tuple that came back as its fields: not made where
                      each use takes a field, else made once here *)
                   | (NONE, SOME k) =>
                       if usesOf x = selectsOf x then (setVirtual (b, x, Parts (List.take (vs, k))); exp (b, body, cx))
                       else exp (b, body, bindAs (cx, x, defAs (b, L.Tuple (List.take (vs, k)), L.RPtr)))
                   | (NONE, NONE) => (noteKind (x, #2 scheme); noteConstructors (x, #2 scheme); exp (b, body, bindAs (cx, x, hd vs))))
              | _ => letRest (b, cx, x, scheme, r, body))
         | _ => letRest (b, cx, x, scheme, r, body))
    | M.Fun (fs, body) => exp (b, body, closures (b, cx, fs))
    | M.Join (j, ps, jbody, scope) => joinOf (b, cx, j, ps, jbody, scope)
    | M.JoinRec (j, ps, jbody, scope) => joinRecOf (b, cx, j, ps, jbody, scope)
    | M.Jump (j, xs) => jumpOf (b, cx, j, xs)
    | M.If (c, t, f) => ifOf (b, cx, c, t, f)
    | M.Handle (a, x, h) => handleOf (b, cx, a, x, h)
    | M.Raise a => let val v = atom (b, cx, a) in finish (b, L.Raise v) end
    | M.Return r => returnSum (b, cx, r)
    | M.Mark (sp, a) => (emit (b, L.At sp); #span b := SOME (#1 sp); exp (b, a, cx))
    | M.Case (a, arms, d) =>
        (case constantArm (a, arms, d) of
           SOME e => exp (b, e, cx)
         | NONE =>
             let val v = atom (b, cx, a)
             in
               case kindOfAtom (#reps b, a, v) of
                 SOME kind => valueCaseOf (b, cx, kind, v, arms, d)
               | NONE => caseOf (b, cx, v, tested (b, a, v), arms, d)
             end)

  and unreachable (b : builder) : unit =
    let
      val c = defAs (b, L.BuiltinExn Lambda.exnMatch, L.RPtr)
      val u = defAs (b, L.Unit, L.RUnit)
    in finish (b, L.Raise (defAs (b, L.MkExn (c, u), L.RPtr))) end

  (* A test of a tag: a Switch where three tags or more fit a table about
     four times their number, else a test of the first and the rest after
     it, as from a test of the first (SWITCH, IFTAG). Where the arms are
     every tag (no default), the last is where the others are not. *)
  (* A test of an int's, a char's or a word's value (big-adts M9, F3;
     MatchComp makes one of a dense run of a match's constants): a
     constant's arm, or the default; a SwitchInt (a word's: SwitchWord) where
     three values or more fit a table about four times their number, from
     the lowest, of fewer than 1,000,000 entries (a count the opcode takes)
     and of keys from -2^30 to 2^30 - 1 (a word's from 0), which an
     immediate operand holds on every host; else a test of each in turn. *)
  and valueCaseOf (b, cx, kind : int, v : L.var, arms : (int * M.exp) list, d : M.exp option) =
    let
      val default = case d of SOME e => e | NONE => bug "a case of a value with no default"
      fun constOf k =
        case kind of
          2 => Literal.CChar k
        | 3 => Literal.CWord (IntInf.fromInt k)
        | _ => Literal.CInt (IntInf.fromInt k)
      val rep = case kind of 2 => L.RChar | 3 => L.RWord | _ => L.RInt
      val keyMin = if kind = 1 then ~1073741824 else 0
      val keyMax = 1073741823
    in
      case arms of
        [] => exp (b, default, cx)
      | (k0, _) :: _ =>
          let
            val n = List.length arms
            val lo = List.foldl (fn ((k, _), m) => Int.min (k, m)) k0 arms
            val hi = List.foldl (fn ((k, _), m) => Int.max (k, m)) k0 arms
            val span = IntInf.- (IntInf.fromInt hi, IntInf.fromInt lo)
          in
            if n >= 3 andalso IntInf.< (span, IntInf.fromInt (4 * n + 8)) andalso IntInf.< (span, IntInf.fromInt maxSwitch)
               andalso lo >= keyMin andalso hi <= keyMax then
              let
                val ls = List.map (fn arm => (arm, newLabel b)) arms
                val ld = newLabel b
                val cases = List.map (fn ((k, _), l) => (k, l)) ls
              in
                finish (b, if kind = 3 then L.SwitchWord (v, cases, ld) else L.SwitchInt (v, cases, ld));
                List.app (fn ((_, e), l) => (start (b, l, []); exp (b, e, cx))) ls;
                start (b, ld, []); exp (b, default, cx)
              end
            else
              let
                fun tests [] = exp (b, default, cx)
                  | tests ((k, e) :: rest) =
                      let
                        val c = defAs (b, L.Prim ("imm_eq", [v, defAs (b, L.Const (constOf k), rep)]), repOfTy Ty.bool)
                        val lt = newLabel b
                        val lf = newLabel b
                      in
                        finish (b, L.If (c, lt, lf));
                        start (b, lt, []); exp (b, e, cx);
                        start (b, lf, []); tests rest
                      end
              in tests arms end
          end
    end

  and caseOf (b, cx, v : L.var, known : L.constructors option, arms : (int * M.exp) list, d : M.exp option) =
    let
      (* the largest tag of each rest of the arms, 0 at least, found once
         for the chain of tests, as is how many arms are left *)
      val tops = List.foldr (fn ((t, _), []) => [Int.max (t, 0)]
                              | ((t, _), tops as m :: _) => Int.max (t, m) :: tops) [] arms
    in caseFrom (b, cx, v, known, arms, List.length arms, tops, d) end

  and caseFrom (b, cx, v : L.var, known, arms : (int * M.exp) list, n : int, tops : int list, d : M.exp option) =
    case (arms, d) of
      ([], SOME e) => exp (b, e, cx)
    | ([(_, e)], NONE) => exp (b, e, cx)
    | ([], NONE) => bug "a case of no arm"
    | ((tag, e) :: rest, _) =>
        let
          val top = hd tops
        in
          if top < maxSwitch andalso (n >= 3 andalso top < 4 * n + 8 orelse n >= caseTableMin andalso top < caseHoles * n + 8) then
            let
              val (tested, default) =
                case d of
                  SOME e => (arms, e)
                | NONE => (List.take (arms, n - 1), #2 (List.last arms))
              val ls = List.map (fn arm => (arm, newLabel b)) tested
              val ld = newLabel b
            in
              finish (b, L.Switch (v, known, List.map (fn ((tag, _), l) => (tag, l)) ls, ld));
              List.app (fn ((_, e), l) => (start (b, l, []); exp (b, e, cx))) ls;
              start (b, ld, []); exp (b, default, cx)
            end
          else if n >= caseTableMin then searchOf (b, cx, v, known, arms, n, d)
          else
            let
              val lt = newLabel b
              val lf = newLabel b
            in
              finish (b, L.IfTag (v, tag, known, lt, lf));
              start (b, lt, []); exp (b, e, cx);
              start (b, lf, []); caseFrom (b, cx, v, known, rest, n - 1, tl tops, d)
            end
        end

  (* The tags of many arms that no table fits (D5 B): found by halving on
     the tag (ConTag, int_lt), the arms sorted by it, down to caseLeafMax,
     each tested then (IfTag); the default once, in a block each leaf goes
     to. With no default every tag is an arm's: a leaf's last arm is where
     its others are not, since the halving has left it no other tag. *)
  and searchOf (b, cx, v : L.var, known, arms : (int * M.exp) list, n : int, d : M.exp option) =
    let
      val sorted = Types.sortBy (fn ((s, _), (t, _)) => s < t) arms
      val tag = defAs (b, L.ConTag v, L.RInt)
      val ld = newLabel b
      fun leaf arms =
        case (arms, d) of
          ([(_, e)], NONE) => exp (b, e, cx)
        | ([], _) => finish (b, L.Goto (ld, []))
        | ((t, e) :: rest, _) =>
            let
              val lt = newLabel b
              val lf = newLabel b
            in
              finish (b, L.IfTag (v, t, known, lt, lf));
              start (b, lt, []); exp (b, e, cx);
              start (b, lf, []); leaf rest
            end
      fun halve (arms, n) =
        if n <= caseLeafMax then leaf arms
        else
          let
            val h = n div 2
            val (low, high) = (List.take (arms, h), List.drop (arms, h))
            val k = defAs (b, L.Const (Literal.CInt (IntInf.fromInt (#1 (hd high)))), L.RInt)
            val c = defAs (b, L.Prim ("int_lt", [tag, k]), repOfTy Ty.bool)
            val l1 = newLabel b
            val l2 = newLabel b
          in
            finish (b, L.If (c, l1, l2));
            start (b, l1, []); halve (low, h);
            start (b, l2, []); halve (high, n - h)
          end
    in
      halve (sorted, n);
      case d of
        SOME e => (start (b, ld, []); exp (b, e, cx))
      | NONE => ()
    end

  (* a return of a function that returns its datatype in globals: the
     constructor's tag, its argument in the globals -- on the register
     target, of its fields as many as some call reads, with the tag, in the
     return area (a call reads more of a constructor of more fields, which
     it does not take apart); an argument the function returns as its
     tuple's fields (Results.sumNest), those fields *)
  and returnSum (b, cx, r : M.rhs) =
    case (r, !currentSum, #ret cx) of
      (M.Con (tag, t, a), SOME stamp, FunRet) =>
        let
          val nested = case (Rep.fields (t, tag), #self b) of (NONE, SOME f) => nestTag (f, tag) | _ => NONE
          val m = if !areaOn then Int.min (sumPlacesOf stamp, case (Rep.fields (t, tag), nested) of
                                                                (SOME n, _) => n
                                                              | (NONE, SOME k) => k
                                                              | (NONE, NONE) => 1)
                  else ~1
          val parts =
            if m = 0 then []
            else
            case Rep.fields (t, tag) of
              NONE =>
                (case nested of
                   NONE => [atom (b, cx, a)]
                 | SOME k =>
                     let val k = if m < 0 then k else m
                     in
                       case virtualOf (b, a) of
                         SOME (Parts vs) => List.take (vs, k)
                       | _ => let val v = atom (b, cx, a) in List.tabulate (k, fn i => def (b, L.Select (i, v))) end
                     end)
            | SOME n =>
                let val n = if m < 0 then n else m
                in
                  case virtualOf (b, a) of
                    SOME (Parts vs) => if m < 0 then vs else List.take (vs, n)
                  | SOME (Fields (tag', _, v)) => List.tabulate (n, fn i => def (b, L.Field (tag', i, v)))
                  | _ => let val v = atom (b, cx, a) in List.tabulate (n, fn i => def (b, L.Select (i, v))) end
                end
          val v0 = defAs (b, L.Con0 tag, L.RCon0)
        in
          if !areaOn then (pops (b, #depth cx); finish (b, if null parts then L.Return v0 else L.ReturnN (v0 :: parts)))
          else
          (ListPair.app (fn (s, v) => ignore (def (b, L.SetGlobal (s, v)))) (sumsOf stamp, parts);
           pops (b, #depth cx); finish (b, L.Return v0))
        end
    | (M.App (M.Global (g, _), xs), SOME stamp, FunRet) =>
        (* a call of one of the same datatype: its globals set by it *)
        if #depth cx = 0 then
          (case !(#head b) of
             SOME l => if #self b = SOME g then finish (b, L.Goto (l, List.map (fn a => atom (b, cx, a)) xs))
                       else knownTail (b, cx, r)
           | NONE => knownTail (b, cx, r))
        else
          let val v = defAs (b, L.CallK (g, List.map (fn a => atom (b, cx, a)) xs), L.RCon0)
          in pops (b, #depth cx); finish (b, L.Return v) end
    (* one from a function that returns otherwise: a call, and the value
       made after it from the tag and every place it fills, returned *)
    | (M.App (M.Global (g, _), xs), _, FunRet) =>
        (case IntMap.find (!sumFuns, g) of
           SOME stamp =>
             let
               val v0 = defAs (b, L.CallK (g, List.map (fn a => atom (b, cx, a)) xs), L.RCon0)
               val vs = List.tabulate (widthOf g, fn i => if !areaOn then defAny (b, L.Extra (i + 1))
                                                          else defAny (b, L.Slot (List.nth (sumsOf stamp, i))))
               val v = rebuildSum (b, !currentResult, g, v0, vs)
             in pops (b, #depth cx); finish (b, L.Return v) end
         | NONE => returnTuple (b, cx, r))
    | _ => returnTuple (b, cx, r)

  (* The value of a datatype that a call of g returned in globals, made
     whole from its tag and the places: a test of the tag, each constructor
     made in a block of its own, and a block after them whose parameter it
     is (Results, rebuildCalls) *)
  and rebuildSum (b, t : Ty.ty, g : int, v0 : L.var, vs : L.var list) : L.var =
    let
      val cons = case Ty.view t of
                   Ty.Con (stamp, _, _) =>
                     (case Ty.datatypeOf stamp of SOME info => Ty.consOf info | NONE => bug "a value made after a call of no datatype")
                 | _ => bug "a value made after a call of no datatype"
      val rep = repOfTy t
      val lj = newLabel b
      fun make (tag, arg) =
        let
          val c =
            case arg of
              NONE => defAs (b, L.Con0 tag, rep)
            | SOME _ =>
                (case (Rep.fields (t, tag), nestTag (g, tag)) of
                   (SOME n, _) => defAs (b, L.Con (tag, List.take (vs, n)), rep)
                 | (NONE, SOME k) => defAs (b, L.Con (tag, [defAs (b, L.Tuple (List.take (vs, k)), L.RPtr)]), rep)
                 | (NONE, NONE) => defAs (b, L.Con (tag, [hd vs]), rep))
        in setTy (b, c, t); finish (b, L.Goto (lj, [c])) end
      val arms = List.map (fn (tag, _, arg) => (tag, arg)) cons
      val () =
        case arms of
          [one] => make one
        | _ =>
            let
              val ls = List.map (fn arm => (arm, newLabel b)) (List.take (arms, List.length arms - 1))
              val ld = newLabel b
            in
              (case ls of
                 [((tag, _), l)] => finish (b, L.IfTag (v0, tag, NONE, l, ld))
               | _ => finish (b, L.Switch (v0, NONE, List.map (fn ((tag, _), l) => (tag, l)) ls, ld)));
              List.app (fn (arm, l) => (start (b, l, []); make arm)) ls;
              start (b, ld, []); make (List.last arms)
            end
      val r = newVar b
    in setRep (b, r, rep); setTy (b, r, t); start (b, lj, [r]); r end

  and letRest (b, cx, x, scheme, r, body) =
             case (slotCall r, Ty.view (#2 scheme)) of
               (SOME (g, n, xs), Ty.Tuple ts) =>
                 (case takenOnly x of
                    SOME is => (setVirtual (b, x, Parts (slotParts (b, cx, g, n, xs, ts, SOME is))); exp (b, body, cx))
                  | NONE =>
                      if isSome (StampTable.find (!lazyCalls, x)) then
                        (setVirtual (b, x, Parts (slotParts (b, cx, g, n, xs, ts, NONE))); exp (b, body, cx))
                      else
                      let val vs = slotParts (b, cx, g, n, xs, ts, NONE)
                      in exp (b, body, bindAs (cx, x, defAs (b, L.Tuple vs, L.RPtr))) end)
             | _ =>
             (* a tuple or a constructor nothing uses, which a rewrite of
                Simplify's last round left: not made *)
             if usesOf x = 0 andalso (case r of M.Tuple (_ :: _) => true | M.Con _ => true | _ => false) then exp (b, body, cx)
             else if virtualised (b, cx, x, r) then exp (b, body, cx)
             else
               let
                 val v = value (b, cx, r)
                 val rep = repOfTy (#2 scheme)
               in
                 setRep (b, v, rep); setTy (b, v, #2 scheme);
                 (* a part of a sum, which is of anything (defAny) *)
                 (case (kindOfRep rep, StampTable.find (#reps b, v)) of
                    (SOME _, SOME L.RAny) => noteKind (x, #2 scheme)
                  | (NONE, SOME L.RAny) => noteConstructors (x, #2 scheme)
                  | _ => ());
                 exp (b, body, bindAs (cx, x, v))
               end

  and joinOf (b, cx, j, ps, jbody, scope) =
        let val l = newLabel b
        in
          exp (b, scope, {ret = #ret cx, depth = #depth cx, labels = IntMap.insert (#labels cx, j, (l, #depth cx)),
                          subst = #subst cx});
          (* its parameters of their types' representations, as a loop
             head's are (mid-proposals M3, D13): Regs shares a register
             only within one representation, so that one of anything never
             took the register of a value passed to it, and each jump moved
             each argument *)
          let val () = List.app noteKind ps
              val vs = List.map (fn (_, t) => let val v = newVar b in setRep (b, v, repOfTy t); setTy (b, v, t); v end) ps
          in
            start (b, l, vs);
            exp (b, jbody, ListPair.foldl (fn ((x, _), v, cx) => bindAs (cx, x, v)) cx (ps, vs))
          end
        end

  (* A loop (Mid.JoinRec; mid-proposals M4): its scope first, which jumps
     forward to its head, then the head and its body, whose jumps to it go
     back. What the body reads of the function's variables bound before it
     is carried round the loop as parameters of the head after its own, so
     that nothing else it reads lives across a jump back, as Regs and
     Stack assume of every loop (Regs; LowLint, loops): a variable, as it
     is (one not made, a tuple some use needs whole, made at each way in),
     or the parts of one not made (virt), which the body takes as its own. A
     captured value, a global and the function itself are read again where
     they are used, but that a suspension's code reads what it captured once
     (function), and carries it as the rest.
     The head's parameters are of their types' representations, as a join
     point's are, and a carried one of what it carries. *)
  and joinRecOf (b, cx, j, ps, jbody, scope) =
        let
          val l = newLabel b
          val own = List.foldl (fn ((x, _), m) => IntMap.insert (m, x, ())) IntMap.empty ps
          fun carryOf x =
            case StampTable.find (#subst cx, x) of
              SOME _ => SOME (CWhole x)
            | NONE =>
                case virtualVar (b, x) of
                  SOME (v as Parts _) => if selectsOf x = usesOf x then SOME (CVirt (x, v)) else SOME (CWhole x)
                | SOME v => SOME (CVirt (x, v))
                | NONE => NONE
          (* and what an outer loop carries that the body jumps to: its
             jump reads them here *)
          val outer = M.fold {rhs = fn (_, acc) => acc, atom = fn (_, acc) => acc, fundef = fn (_, acc) => acc,
                              jump = fn (j', acc) =>
                                       case StampTable.find (!loopCarries, j') of
                                         SOME cs => List.foldl (fn (CWhole x, acc) => IntMap.insert (acc, x, ())
                                                                 | (CVirt (x, _), acc) => IntMap.insert (acc, x, ())) acc cs
                                       | NONE => acc}
                             IntMap.empty jbody
          val carries = List.mapPartial carryOf (IntMap.keys (free (jbody, own, outer)))
          val () = StampTable.insert (!loopCarries, j, carries)
          val labels = IntMap.insert (#labels cx, j, (l, #depth cx))
          val () = exp (b, scope, {ret = #ret cx, depth = #depth cx, labels = labels, subst = #subst cx})
          val () = List.app noteKind ps
          val vs = List.map (fn (_, t) => let val v = newVar b in setRep (b, v, repOfTy t); setTy (b, v, t); v end) ps
          (* a parameter for each value carried, of what it was outside *)
          fun like v = let val h = newVar b in copyRepTy (b, v, h); h end
          val saved = ref []
          val extra =
            List.concat
              (List.map (fn CWhole x =>
                              let
                                val old = StampTable.find (#subst cx, x)
                                val oldVirt = StampTable.find (!virtuals, x)
                                val h = case old of
                                          SOME v => like v
                                        | NONE => let val h = newVar b in setRep (b, h, L.RPtr); h end
                              in
                                saved := (x, old, oldVirt) :: !saved;
                                (* a tuple not made outside is the parameter whole inside *)
                                (case oldVirt of SOME (_, v) => StampTable.insert (!virtuals, x, (~1, v)) | NONE => ());
                                ignore (bindAs (cx, x, h));
                                [h]
                              end
                          | CVirt (x, v) =>
                              let
                                val hs = List.map like (virtVars v)
                              in
                                saved := (x, NONE, StampTable.find (!virtuals, x)) :: !saved;
                                setVirtual (b, x, virtWith (v, hs));
                                hs
                              end) carries)
        in
          start (b, l, vs @ extra);
          exp (b, jbody, ListPair.foldl (fn ((x, _), v, cx) => bindAs (cx, x, v))
                                        {ret = #ret cx, depth = #depth cx, labels = labels, subst = #subst cx} (ps, vs));
          (* what follows the loop sees the variables as they were *)
          List.app (fn (x, old, oldVirt) =>
                      ((case old of
                          SOME v => StampTable.insert (#subst cx, x, v)
                        | NONE => StampTable.removeRange (#subst cx, x, x + 1));
                       case oldVirt of
                         SOME ov => StampTable.insert (!virtuals, x, ov)
                       | NONE => StampTable.removeRange (!virtuals, x, x + 1)))
                   (!saved)
        end

  and jumpOf (b, cx, j, xs) =
        (case IntMap.find (#labels cx, j) of
           SOME (l, d) =>
             let
               val vs = List.map (fn a => atom (b, cx, a)) xs
               (* a loop's: what it carries, as it is here *)
               val extra =
                 case StampTable.find (!loopCarries, j) of
                   NONE => []
                 | SOME carries =>
                     List.concat (List.map (fn CWhole x => [var (b, cx, x)]
                                             | CVirt (x, _) =>
                                                 (case virtualVar (b, x) of
                                                    SOME v => virtVars v
                                                  | NONE => bug ("v" ^ Int.toString x ^ ", carried round a loop, is made")))
                                           carries)
             in pops (b, #depth cx - d); finish (b, L.Goto (l, vs @ extra)) end
         | NONE => bug "a jump to a join point not in scope")

  and ifOf (b, cx, c, t, f) =
        let
          val v = atom (b, cx, c)
          val lt = newLabel b
          val lf = newLabel b
        in
          finish (b, L.If (v, lt, lf));
          start (b, lt, []); exp (b, t, cx);
          start (b, lf, []); exp (b, f, cx)
        end

  and handleOf (b, cx, a, x, h) =
        let val lh = newLabel b
        in
          emit (b, L.Push lh);
          exp (b, a, {ret = #ret cx, depth = #depth cx + 1, labels = #labels cx, subst = #subst cx});
          let val v = newVar b
          in setRep (b, v, L.RPtr); start (b, lh, [v]); exp (b, h, bindAs (cx, x, v)) end
        end

  (* a return of a function that returns its tuple in globals: the first
     field, the others in the globals some call reads *)
  and returnTuple (b, cx, r : M.rhs) =
        (case (#ret cx, r, !currentSlots) of
           (FunRet, M.Tuple (x0 :: rest), SOME n) =>
             if !areaOn then
               (* the fields some call reads, in the return area, each at
                  its place: their order *)
               let
                 val v0 = atom (b, cx, x0)
                 val vs = List.mapPartial (fn (i, a) => if needed (n, i) then SOME (atom (b, cx, a)) else NONE)
                                          (ListPair.zip (List.tabulate (n - 1, fn i => i + 1), rest))
               in pops (b, #depth cx); finish (b, if null vs then L.Return v0 else L.ReturnN (v0 :: vs)) end
             else
             let
               val v0 = atom (b, cx, x0)
               val vs = List.map (fn a => atom (b, cx, a)) rest
             in
               ListPair.app (fn ((i, s), v) => if needed (n, i) then ignore (def (b, L.SetGlobal (s, v))) else ())
                            (ListPair.zip (List.tabulate (n - 1, fn i => i + 1), slotsOf n), vs);
               pops (b, #depth cx); finish (b, L.Return v0)
             end
         | (FunRet, M.App (M.Global (g, _), xs), SOME n) =>
             (* a call of one that returns as this one does: its globals are
                this one's, set by it (and in the return area, its places,
                which a return of its first value passes on) *)
             if #depth cx = 0 then
               (case !(#head b) of
                  SOME l => if #self b = SOME g then finish (b, L.Goto (l, List.map (fn a => atom (b, cx, a)) xs))
                            else knownTail (b, cx, r)
                | NONE => knownTail (b, cx, r))
             else
               let val v = defAs (b, L.CallK (g, List.map (fn a => atom (b, cx, a)) xs), L.RAny)
               in pops (b, #depth cx); finish (b, L.Return v) end
         | (FunRet, M.App (M.Global (g, _), xs), NONE) =>
             (case IntMap.find (!slotFuns, g) of
                SOME _ => let val v = value (b, cx, r) in pops (b, #depth cx); finish (b, L.Return v) end
              | NONE => returnOf (b, cx, r))
         | _ => returnOf (b, cx, r))

  and returnOf (b, cx, r : M.rhs) =
        (case (#ret cx, r) of
           (FunRet, M.App (f, xs)) =>
             (case (#depth cx, !(#head b), f) of
                (0, SOME l, M.Global (g, _)) =>
                  if #self b = SOME g then finish (b, L.Goto (l, List.map (fn a => atom (b, cx, a)) xs))
                  else knownTail (b, cx, r)
              | (0, SOME l, M.Var (x, _)) =>
                  if #self b = SOME x andalso not (isSome (StampTable.find (#subst cx, x))) then
                    finish (b, L.Goto (l, List.map (fn a => atom (b, cx, a)) xs))
                  else knownTail (b, cx, r)
              | _ => knownTail (b, cx, r))
         | (FunRet, _) => let val v = value (b, cx, r) in pops (b, #depth cx); finish (b, L.Return v) end
         | (ToBlock (l, d), _) => let val v = value (b, cx, r) in pops (b, #depth cx - d); finish (b, L.Goto (l, [v])) end
         | (Cont k, _) => k (value (b, cx, r)))

  (* a call in tail position of the function: a known tail call, where no
     handler is pushed, of a function of the top level *)
  and knownTail (b, cx, r : M.rhs) =
    case r of
      M.App (M.Global (g, _), xs) =>
        if #depth cx = 0 andalso isKnown g then finish (b, L.TailCallK (g, List.map (fn a => atom (b, cx, a)) xs))
        else tailCall (b, cx, r)
    | _ => tailCall (b, cx, r)

  (* one through a closure: a tail call where no handler is pushed *)
  and tailCall (b, cx, r : M.rhs) =
    case (#depth cx, r) of
      (0, M.App (f, [a])) => let val f = atom (b, cx, f) in finish (b, L.TailCall (f, atom (b, cx, a))) end
    | (0, M.App (f, xs as _ :: _ :: _)) =>
        let val f = atom (b, cx, f) in finish (b, L.TailCallN (f, List.map (fn a => atom (b, cx, a)) xs)) end
    | _ => let val v = value (b, cx, r) in pops (b, #depth cx); finish (b, L.Return v) end

  (* The closures of a group of functions: each made in turn, capturing
     those made before it and a placeholder for those after, which are set
     once all are made; the context with their names bound to them. *)
  and closures (b : builder, cx : cx, fs : M.fundef list) : cx =
    let
      (* what a captured variable is in the function's body, by its
         representation here, as var gives it; one this function captured
         itself was kept when its closure was made *)
      fun noteCaptured c =
        let
          fun note r = StampTable.insert (!capturedReps, c, r)
          fun as' v = (case tyOf (b, v) of SOME t => StampTable.insert (!capturedTys, c, t) | NONE => ();
                       case StampTable.find (#reps b, v) of SOME L.RAny => () | SOME r => note r | NONE => ())
        in
          case StampTable.find (#subst cx, c) of
            SOME v => as' v
          | NONE =>
              if isSome (StampTable.find (#env b, c)) then ()
              else case virtualVar (b, c) of
                     SOME (Sum (v, _)) => as' v
                   | _ => note L.RPtr   (* a tuple made whole, or a function: this one, or one of the group made after *)
        end
      fun go ([], cx, patches) = (cx, patches)
        | go (f :: rest, cx, patches) =
            let
              val () = List.app noteCaptured (capturesOf f)
              val fid = function (f, placeOf (b, f), List.length fs)
              val later = List.map #name rest
              val cs = capturesOf f
              val (vs, ps, _) =
                List.foldl (fn (c, (vs, ps, i)) =>
                              if List.exists (fn l => l = c) later then (NONE :: vs, (#name f, i, c) :: ps, i + 1)
                              else (SOME (var (b, cx, c)) :: vs, ps, i + 1))
                           ([], [], 0) cs
              val () = closureSites := IntMap.insert (!closureSites, fid, (#fid b, List.rev vs))
              val v = def (b, L.Closure (fid, List.rev vs))
            in go (rest, bindAs (cx, #name f, v), patches @ List.rev ps) end
      val (cx, patches) = go (fs, cx, [])
    in
      List.app (fn (f, i, c) => ignore (def (b, L.SetEnv (var (b, cx, f), i, var (b, cx, c))))) patches;
      cx
    end

  (* ---- the program ---- *)

  (* A tag the loaders take (big-adts, defect 1 and D10): an object's
     header holds a boxed constructor's tag in 16 bits, a nullary one is an
     immediate the loaders take below 2^30 (runtime/value.h, TAG_BOXED_MAX
     and TAG_IMM_MAX: Types.maxBoxedTag and maxImmediateTag), and a SWITCH's
     table has at most 1,000,000 entries, so a program that names a
     constructor past them would be refused where it is loaded. It is
     refused here, where its code is made: resolve, which sees every
     instruction, notes a tag past them, and checkTags says where, at the
     place that names it. CON0 and a test of a tag (JUMPIFNOTTAG) may name a
     nullary constructor; CON, DECON and FIELD name one with an argument,
     which elaboration and Mid's reader hold below 65,536 already *)
  fun checkTags (f : L.func) : L.func =
    let
      fun refuse (sp, msg) = Error.error (getOpt (sp, Source.noSpan), msg)
      fun tag (sp, t) =
        if t <= Types.maxImmediateTag then ()
        else refuse (sp, "constructor tag " ^ Int.toString t ^ " is past " ^ Int.toString Types.maxImmediateTag
                         ^ ", the largest the bytecode holds of a nullary constructor")
      fun boxed (sp, t) =
        if t <= Types.maxBoxedTag then ()
        else refuse (sp, "constructor tag " ^ Int.toString t ^ " is past " ^ Int.toString Types.maxBoxedTag
                         ^ ", the largest an object's header holds: a datatype of more than 65,536 constructors with an "
                         ^ "argument cannot name this one")
      fun instr (L.At ((sp, _) : L.pos), _) = SOME sp
        | instr (L.Def (_, oper), sp) =
            ((case oper of
                L.Con0 t => tag (sp, t)
              | L.Con (t, _) => boxed (sp, t)
              | L.Decon (t, _) => boxed (sp, t)
              | L.Field (t, _, _) => boxed (sp, t)
              | _ => ());
             sp)
        | instr (_, sp) = sp
      fun block ({instrs, transfer, ...} : L.block, sp) =
        let val sp = List.foldl instr sp instrs
        in
          (case transfer of
             L.IfTag (_, t, _, _, _) => tag (sp, t)
           | L.Switch (_, _, cases, _) =>
               List.app (fn (t, _) =>
                           if t < maxSwitch then ()
                           else refuse (sp, "a case on constructor tag " ^ Int.toString t ^ " is past the bytecode's table of "
                                            ^ Int.toString maxSwitch ^ " cases")) cases
           | _ => ());
          sp
        end
    in
      ignore (List.foldl block (#pos f) (#blocks f));
      f
    end

  (* The ids of the functions known calls call, now that each has one; and
     the tags f names held to the loaders' (checkTags). An operation that
     makes nothing (Low.idle) and whose value nothing reads -- a part of a
     tuple not made, the unit a definition ends in -- is left out, and so is
     a parameter of a block that nothing reads, with what the jumps to it
     give it (a payload no handler takes): the stack target gives an idle
     operation where its value is used, so never one nothing reads, where
     the register target made each, and so a string nothing reads a constant
     of the program, an object of its heap (ir-and-optimization M7). But -g
     keeps them, for the debugger to find each variable (Regs). *)
  fun resolve (f : L.func) : L.func =
    let
      val past = ref false
      fun tag t = if t > Types.maxImmediateTag then past := true else ()
      fun boxed t = if t > Types.maxBoxedTag then past := true else ()
      fun fid g =
        case IntMap.find (!globalFids, g) of
          SOME i => i
        | NONE =>
            if !Pass.whole then bug "a known call of no function"
            else
              case IntMap.find (!imported, g) of
                SOME i => i
              | NONE =>
                  let val i = !nextFuncId + IntMap.size (!imported)
                  in imported := IntMap.insert (!imported, g, i); i end
      val {read, params = paramsOf} = L.reads f
      fun isRead x = Array.sub (read, x) orelse !debugInfo
      fun instrsOf [] = []
        | instrsOf (i :: rest) =
            case i of
              L.Def (x, L.CallK (g, vs)) => let val i = L.Def (x, L.CallK (fid g, vs)) in i :: instrsOf rest end
            | L.Def (x, oper) =>
                (case oper of
                   L.Con0 t => tag t
                 | L.Con (t, _) => boxed t
                 | L.Decon (t, _) => boxed t
                 | L.Field (t, _, _) => boxed t
                 | _ => ();
                 if L.idle oper andalso not (isRead x) then instrsOf rest else i :: instrsOf rest)
            | _ => i :: instrsOf rest
      fun given (p :: ps, x :: xs) = if isRead p then x :: given (ps, xs) else given (ps, xs)
        | given (_, xs) = xs
      fun block ({label, params, instrs, transfer} : L.block) : L.block =
        {label = label, params = List.filter isRead params, instrs = instrsOf instrs,
         transfer = case transfer of
                      L.Goto (l, xs as _ :: _) => L.Goto (l, given (Array.sub (paramsOf, l), xs))
                    | L.TailCallK (g, vs) => L.TailCallK (fid g, vs)
                    | t as L.IfTag (_, k, _, _, _) => (tag k; t)
                    | t as L.Switch (_, _, cases, _) => (List.app (fn (k, _) => if k >= maxSwitch then past := true else ()) cases; t)
                    | t => t}
      val {id, name, params, ncaptured, nvars, blocks, pos, reps, result, captures} = f
      val f' = {id = id, name = name, params = params, ncaptured = ncaptured, nvars = nvars, blocks = List.map block blocks,
                pos = pos, reps = reps, result = result, captures = captures}
    in
      if !past then checkTags f' else f'
    end

  (* What each closure of f captures holds: what the function that makes it
     says of the values it captures there, and a closure of its group made
     after it, in the heap. *)
  fun withCaptures (repsOf : int -> L.rep vector option) (f : L.func) : L.func =
    let
      val {id, name, params, ncaptured, nvars, blocks, pos, reps, result, ...} = f
      val captures =
        case IntMap.find (!closureSites, id) of
          SOME (maker, vs) =>
            (case repsOf maker of
               SOME rs => List.map (fn SOME v => (Vector.sub (rs, v) handle Subscript => L.RAny) | NONE => L.RPtr) vs
             | NONE => List.map (fn _ => L.RAny) vs)
        | NONE => List.tabulate (ncaptured, fn _ => L.RAny)
    in
      {id = id, name = name, params = params, ncaptured = ncaptured, nvars = nvars, blocks = blocks,
       pos = pos, reps = reps, result = result, captures = captures}
    end

  (* The global functions of other than one parameter the program uses as
     values -- the n-ary functions Uncurry makes of curried ones, whose
     closures a call of as many arguments enters (D15 C) -- which get a
     closure in their global, as a function of one does. A unit's (not
     Pass.whole) too are those of its own uses: a unit after it knows such a
     function as a worker, which it calls (Workers.tell), or as one of
     Mid's own that a front end imports to call (MidBuilder.registerImport),
     and names none as a value. Were one named so, its global would be set
     by no unit, which the linker says (Link.linkUnit) and Runtime.load
     does. *)
  fun naryValues (p : M.program) : unit IntMap.map =
    let
      val acc = ref IntMap.empty
      fun atom (M.Global (g, _)) = acc := IntMap.insert (!acc, g, ())
        | atom _ = ()
      fun rhs (M.App (_, xs)) = List.app atom xs
        | rhs r = List.app atom (M.atomsOfRhs r)
      fun exp e =
        case e of
          M.Let (_, _, r, e) => (rhs r; exp e)
        | M.Fun (fs, e) => (List.app (exp o #body) fs; exp e)
        | M.Join (_, _, body, scope) => (exp body; exp scope)
        | M.JoinRec (_, _, body, scope) => (exp body; exp scope)
        | M.Jump (_, xs) => List.app atom xs
        | M.If (a, t, e) => (atom a; exp t; exp e)
        | M.Handle (body, _, h) => (exp body; exp h)
        | M.Raise a => atom a
        | M.Return r => rhs r
        | M.Mark (_, e) => exp e
        | M.Case (a, arms, d) => (atom a; List.app (exp o #2) arms; Option.app exp d)
      val () = List.app (fn M.Val (_, _, e) => exp e | M.Funs fs => List.app (exp o #body) fs | M.Do (_, e) => exp e) p
      val nary = List.foldl (fn (M.Funs fs, m) => List.foldl (fn (f, m) => case #params f of [_] => m | _ => IntMap.insert (m, #name f, ())) m fs
                              | (_, m) => m) IntMap.empty p
    in
      IntMap.filteri (fn (g, ()) => IntMap.member (nary, g)) (!acc)
    end

  (* What Lower keeps of the program it is given for itself alone, its own
     tables and those of Results, empty, of the size given for each: reset,
     before the program, and forget, once its Low is made, since nothing
     after reads them (docs/ir.md, What a compile keeps). What the stages
     after Lower do read stays until the next program's: what each global
     holds (globalReps), the functions' ids (globalFids, imported), what the
     debugger asks (debugVars), the facts of results in globals, for their
     check, and the types of the variables where the shapes are checked,
     which LowShapes lets go of. *)
  fun tables (size : int -> int) : unit =
    let
      fun table n = StampTable.table (size n)
    in
      useCounts := table 4096; selectUses := table 1024; selectFields := table 1024;
      sumUses := table 1024; sumRead := table 1024; deconOf := table 1024;
      binderFn := table 4096; lazyCalls := table 64; rebuildCalls := table 1;
      captures := IntMap.empty; selfRefs := IntMap.empty; valueKinds := table 64; capturedReps := table 64;
      capturedTys := table 64; datatypes := table 64; valueConstructors := table 64; globalConstructors := IntMap.empty; closureSites := IntMap.empty;
      virtuals := table 1024; loopCarries := table 16; sumCalls := table 64;
      funcs := []; knownFuns := IntMap.empty; binds := []
    end
  fun reset () = tables (fn n => n)
  fun forget () = tables (fn _ => 1)

  fun program {results : bool, area : bool} (p : M.program) : L.program =
    let
      val naryAsValues = naryValues p
      val () = resultsOn := (results andalso not (!debugInfo))
      val () = areaOn := (area andalso !resultsOn)
      (* the types of the variables, kept past their function where their shapes are checked *)
      val () = (keepTys := !shapesChecked (); lastTys := StampTable.table (if !keepTys then 256 else 1))
      val () = reset ()
      val () = (globalReps :=
                  List.foldl (fn (M.Val (g, (_, t), _), m) => IntMap.insert (m, g, repOfTy t)
                               | (M.Funs fs, m) =>
                                   List.foldl (fn (f, m) => case #params f of
                                                              [_] => IntMap.insert (m, #name f, L.RPtr)
                                                            | _ => if IntMap.member (naryAsValues, #name f) then IntMap.insert (m, #name f, L.RPtr) else m) m fs
                               | (M.Do (gs, _), m) => List.foldl (fn ((g, (_, t)), m) => IntMap.insert (m, g, repOfTy t)) m gs)
                             IntMap.empty p;
                List.app (fn M.Val (g, (_, t), _) => noteGlobal (g, t)
                           | M.Funs _ => ()
                           | M.Do (gs, _) => List.app (fn (g, (_, t)) => noteGlobal (g, t)) gs) p;
                nextFn := 0; nextFuncId := 0; globalFids := IntMap.empty; imported := IntMap.empty;
                debugVars := [];
                knownFuns := List.foldl (fn (M.Funs fs, m) => List.foldl (fn (f, m) => IntMap.insert (m, #name f, ())) m fs
                                          | (_, m) => m)
                                        (if !Pass.whole then IntMap.empty else !knownBefore) p)
      val () = List.app (fn M.Val (_, _, e) => countExp e
                          | M.Funs fs => List.app (countExp o #body) fs
                          | M.Do (_, e) => countExp e) p
      val () = List.app (fn M.Val (_, _, e) => countSelects e
                          | M.Funs fs => List.app (countSelects o #body) fs
                          | M.Do (_, e) => countSelects e) p
      val () = (slotGlobals := IntMap.empty; currentSlots := NONE; findSlotFuns p)
      val id = !nextFuncId
      val () = nextFuncId := id + 1
      val b : builder = {fid = id, blocks = ref [], label = ref 0, params = ref [], instrs = ref [], open' = ref false,
                         nextLabel = ref 0, nvars = ref 0, env = StampTable.table 1, self = NONE, span = ref NONE,
                         head = ref NONE, reps = StampTable.table 64, tys = ref (Array.array (64, NONE))}
      val () = if !keepTys then StampTable.insert (!lastTys, id, #tys b) else ()
      val param = newVar b
      val () = start (b, newLabel b, [])
      (* the globals a datatype is returned in, set before any is read (the
         return area's places are roots, unit when the VM begins) *)
      val () =
        case if !areaOn then [] else IntMap.values (!sumGlobals) of
          [] => ()
        | gss => let val u = defAs (b, L.Unit, L.RUnit)
                 in List.app (fn gs => List.app (fn g => ignore (def (b, L.SetGlobal (g, u)))) gs) gss end
      val topSubst : L.var StampTable.table = StampTable.table 1024
      val top : cx = {ret = FunRet, depth = 0, labels = IntMap.empty, subst = topSubst}
      (* a definition's expression, whose value then goes to k *)
      fun defining (e, k : L.var -> unit) =
        if straight e then exp (b, e, {ret = Cont k, depth = 0, labels = IntMap.empty, subst = topSubst})
        else
          let
            val l = newLabel b
            val x = newVar b
          in
            exp (b, e, {ret = ToBlock (l, 0), depth = 0, labels = IntMap.empty, subst = topSubst});
            start (b, l, [x]);
            k x
          end
      fun definition d =
        case d of
          M.Val (g, _, e) => defining (e, fn v => ignore (def (b, L.SetGlobal (g, v))))
        | M.Funs fs =>
            List.app (fn f =>
                        let val fid = function (f, placeOf (b, f), 1)
                        in
                          if null (capturesOf f) then ()
                          else bug "a global function that captures a variable";
                          globalFids := IntMap.insert (!globalFids, #name f, fid);
                          case #params f of
                            [_] => ignore (def (b, L.SetGlobal (#name f, def (b, L.Closure (fid, [])))))
                          | _ => if IntMap.member (naryAsValues, #name f) then ignore (def (b, L.SetGlobal (#name f, def (b, L.Closure (fid, [])))))
                                 else ()
                        end) fs
        | M.Do (_, e) => defining (e, fn _ => ())
      val () = List.app definition p
      val u = def (b, L.Unit)
      val () = finish (b, if !Pass.whole then L.Return u else L.TailCallK (nextUnit, [u]))
      val () = ignore top
      val () = if !debugInfo then debugVars := {id = id, vars = !binds, env = []} :: !debugVars else ()
      val topFunc : L.func = {id = id, name = "<toplevel>", params = [param], ncaptured = 0, nvars = !(#nvars b),
                              blocks = List.rev (!(#blocks b)), pos = NONE,
                              reps = Vector.tabulate (!(#nvars b), fn x => case StampTable.find (#reps b, x) of SOME r => r | NONE => L.RAny),
                              result = L.RUnit, captures = []}
      val byId = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, f)) IntMap.empty (topFunc :: !funcs)
      fun repsOf id = Option.map #reps (IntMap.find (byId, id))
      val low = IntMap.values (IntMap.map (resolve o withCaptures repsOf) byId)
      val () = forget ()
    in
      low
    end
end
