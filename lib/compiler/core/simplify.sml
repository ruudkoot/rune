(* The simplifier (docs/ir.md; docs/plans/middle-end.md, M7): shrinking
   reductions on Mid, which leave it no larger (Appel and Jim 1997), in a
   few rounds, each after a census of the uses of every variable, join point
   and function:
   * a variable bound to an atom is the atom, where it abstracts over no
     type variables;
   * a step nothing uses is dropped where it has no effect (Prims.removable);
   * what is known is used: the tag of a constructor made in the same
     function, a field of a tuple or constructor made there, an If on a
     known bool;
   * a Case of a value whose tag is known is its arm -- a nullary
     constructor, one made in the function, a variable in an arm of a Case
     of it, or in defaults of Cases of it whose arms leave one tag of its
     datatype; in a Case's default, the arms of its tags go from a Case of
     the same variable, and a default that is such a Case is the rest of
     the outer one's arms (Mid.Case);
   * a primitive of int, word or char on constants is folded, at the
     target's precision (Target.t's intBits), unless it would raise, which
     is left to run -- a division by 0, an overflow, chr of no char -- and
     a global bound to such a constant is the constant where it is used;
   * a join point nothing jumps to goes, and one jumped to once is put
     where the jump is;
   * a join point that tests its one parameter, a bool, where a jump gives
     it a constant, is two, one for each branch, and the jump goes to its
     branch's -- andalso and orelse as branches;
   * a raise in a handler's region, in the region's own code, is a jump to
     the handler, which becomes a join point;
   * a jump that gives a handler's join point an exception made in the
     function, whose constructor decides the handler's tests, goes to the
     arm they reach, with the payload: the exception is not made, nor its
     constructor tested (ir-and-optimization M7, D6 A);
   * a function nothing uses goes, and one called once, where it is made,
     is put where the call is, as is a function of the top level called
     once, alone in its group or not (groupOnce); a function of the top
     level small enough, where it is called, within a budget of growth
     (M10) -- its positions then name it as a frame inlined where it was
     called (Mid.pos);
   * a function that only calls another with its parameter is the other
     (eta), where it abstracts over no type variables;
   * a step whose value a step before it made is that step's variable, and
     a call nothing uses of a function that changes nothing goes (Cse; the
     part cse, from -O1; ir-and-optimization M4, D10 B);
   * a chain of ^ makes its string at once, not a string for each ^ (the
     part concat, from -O1; M6, D19 A).
   Every rewrite asks Pass.spend first, so that --fuel can find one that
   breaks a program. The types are kept: what is put in a variable's place
   has its type, and a function put in place is at the types it is called
   at. *)
structure Simplify =
struct
  open Mid

  fun bug msg = Error.bug ("Simplify: " ^ msg)

  (* Pass.spend, and whether this round has rewritten anything: a round
     that has not is the last. *)
  val changed = ref false
  val () = CompilerState.cellRoot ("Simplify.changed", changed)
  fun spend () = Pass.spend () andalso (changed := true; true)

  (* ---- the census ---- *)

  (* The uses of every variable and the jumps to every join point of an
     expression. Stamps are unique, so the census, and what a round knows
     of each variable, are tables of stamps, which are only asked (StampTable).
     What a rewrite makes is added to the census of the round (censusInto),
     rather than a census taken again of all around it, which is quadratic
     where a function has many calls inlined: a use counted more than there
     is only keeps what could go, but every one there is must be counted.
     Its counts of what is still to be simplified are exact (exact) until a
     rewrite counts a part of it again (knownBool, knownCon, flattenJoin):
     while they are, a function put where it is called once (inlineCall) is
     simplified with this census, what it adds counted in it, not with a
     census of all after the call, which a chain of such functions would
     take again at each (big-adts). *)
  type census = {vars : int StampTable.table, labels : int StampTable.table, exact : bool ref}

  fun bump (t, k) = StampTable.bump (t, k)

  fun censusInto (c as {vars, labels, ...} : census, e : exp) : unit =
    let
      fun atom a = case a of Var (x, _) => bump (vars, x) | _ => ()
      fun rhs r = appAtomsOfRhs atom r
      fun exp e =
        case e of
          Let (_, _, r, b) => (rhs r; exp b)
        | Fun (fs, b) => (List.app (fn f => exp (#body f)) fs; exp b)
        | Join (_, _, body, s) => (exp body; exp s)
        | JoinRec (_, _, body, s) => (exp body; exp s)
        | Jump (j, xs) => (List.app atom xs; bump (labels, j))
        | If (a, t, f) => (atom a; exp t; exp f)
        | Handle (a, _, h) => (exp a; exp h)
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => (atom a; List.app exp (caseExps (arms, d)))
    in
      exp e
    end

  fun census (e : exp) : census =
    let val c = {vars = StampTable.table 64, labels = StampTable.table 16, exact = ref true}
    in censusInto (c, e); c end

  (* The uses of atoms that are no longer there. *)
  fun uncount (c : census, xs : atom list) : unit =
    List.app (fn Var (x, _) =>
                   (case StampTable.find (#vars c, x) of
                      SOME n => StampTable.insert (#vars c, x, Int.max (n - 1, 0))
                    | NONE => ())
               | _ => ()) xs

  fun uses (c : census, x) = case StampTable.find (#vars c, x) of SOME n => n | NONE => 0
  fun jumps (c : census, j) = case StampTable.find (#labels c, j) of SOME n => n | NONE => 0

  (* ---- what may go ---- *)

  (* A step that may be dropped where nothing uses its value: it has no
     effect but to make that value. A deconstruction or a field is only made
     where the translation has tested what it takes apart. *)
  fun removable (r : rhs) : bool =
    case r of
      Atom _ => true
    | App _ => false
    | Prim (p, _, _) => Prims.removable p
    | Tuple _ => true
    | Select _ => true
    | Con _ => true
    | Decon _ => true
    | ConTag _ => true
    | NewExn _ => true
    | BuiltinExn _ => true
    | MkExn _ => true
    | ExnCon _ => true
    | ExnArg _ => true
    | SetGlobal _ => false

  (* ---- constants ---- *)

  (* int and word at the target's precision (Target.intBits), whose powers
     of two are worked out once; the 64-bit types' primitives are not folded *)
  local
    val known = ref (0, IntInf.fromInt 0, IntInf.fromInt 0)   (* the bits, 2^(bits - 1), 2^bits *)
    val () = CompilerState.cellRoot ("Simplify.known", known)
    fun powers () =
      let val bits = !Target.intBits
      in
        if #1 (!known) = bits then ()
        else known := (bits, IntInf.pow (IntInf.fromInt 2, bits - 1), IntInf.pow (IntInf.fromInt 2, bits));
        !known
      end
  in
    fun fitsInt i = let val (_, half, _) = powers () in IntInf.>= (i, IntInf.~ half) andalso IntInf.< (i, half) end
    fun wrapWord w = IntInf.mod (w, #3 (powers ()))
    (* the bits of a word, and its value read as an int, two's complement
       (word_to_int_x) *)
    fun wordBits () = #1 (powers ())
    fun signedWord w = let val (_, half, two) = powers () in if IntInf.< (w, half) then w else IntInf.- (w, two) end
  end

  fun boolAtom b = Con0 (if b then 1 else 0, Ty.bool)

  (* A primitive of constants, where its result is known and it does not
     raise: an atom. *)
  fun fold (p : string, pty : Ty.ty, xs : atom list) : atom option =
    let
      val result = case Ty.view pty of Ty.Arrow (_, r) => r | _ => Ty.int
      fun ints () = case xs of [Const (Literal.CInt a, _), Const (Literal.CInt b, _)] => SOME (a, b) | _ => NONE
      fun words () = case xs of [Const (Literal.CWord a, _), Const (Literal.CWord b, _)] => SOME (a, b) | _ => NONE
      fun int f = case ints () of
                    SOME (a, b) => let val r = f (a, b) in if fitsInt r then SOME (Const (Literal.CInt r, result)) else NONE end
                  | NONE => NONE
      (* a division by 0 raises Div, and the least int's div or quot by ~1
         Overflow (its quotient fits no int): those are left to run *)
      fun intDiv f = case ints () of SOME (_, b) => if IntInf.sign b = 0 then NONE else int f | NONE => NONE
      fun intCmp f = case ints () of SOME (a, b) => SOME (boolAtom (f (a, b))) | NONE => NONE
      fun word f = case words () of SOME (a, b) => SOME (Const (Literal.CWord (wrapWord (f (a, b))), result)) | NONE => NONE
      fun wordDiv f = case words () of SOME (_, b) => if IntInf.sign b = 0 then NONE else word f | NONE => NONE
      fun wordCmp f = case words () of SOME (a, b) => SOME (boolAtom (f (a, b))) | NONE => NONE
      (* of one argument: an int's raises Overflow where its result fits no
         int, which is left to run *)
      fun intOf r = if fitsInt r then SOME (Const (Literal.CInt r, result)) else NONE
      fun int1 f = case xs of [Const (Literal.CInt a, _)] => intOf (f a) | _ => NONE
      fun word1 f = case xs of [Const (Literal.CWord a, _)] => SOME (Const (Literal.CWord (wrapWord (f a)), result)) | _ => NONE
      (* a word's value as an int: word_to_int raises Overflow where it fits
         none, word_to_int_x reads it as two's complement *)
      fun wordInt f = case xs of [Const (Literal.CWord a, _)] => intOf (f a) | _ => NONE
      (* a shift by the word's bits or more gives 0, as the engines' does *)
      fun shift f =
        case words () of
          SOME (a, b) =>
            if IntInf.>= (b, IntInf.fromInt (wordBits ())) then SOME (Const (Literal.CWord (IntInf.fromInt 0), result))
            else SOME (Const (Literal.CWord (wrapWord (f (a, IntInf.pow (IntInf.fromInt 2, IntInf.toInt b)))), result))
        | NONE => NONE
      fun chars () = case xs of [Const (Literal.CChar a, _), Const (Literal.CChar b, _)] => SOME (a, b) | _ => NONE
      fun charCmp f = case chars () of SOME (a, b) => SOME (boolAtom (f (a, b))) | NONE => NONE
      fun eqs () =
        case xs of
          [Const (Literal.CInt a, _), Const (Literal.CInt b, _)] => SOME (boolAtom (a = b))
        | [Const (Literal.CWord a, _), Const (Literal.CWord b, _)] => SOME (boolAtom (a = b))
        | [Const (Literal.CChar a, _), Const (Literal.CChar b, _)] => SOME (boolAtom (a = b))
        | [Con0 (a, _), Con0 (b, _)] => SOME (boolAtom (a = b))
        | [Const (Literal.CString a, _), Const (Literal.CString b, _)] => SOME (boolAtom (a = b))
        | _ => NONE
    in
      case p of
        "int_add" => int IntInf.+
      | "int_sub" => int IntInf.-
      | "int_mul" => int IntInf.*
      | "int_div" => intDiv IntInf.div
      | "int_mod" => intDiv IntInf.mod
      | "int_quot" => intDiv IntInf.quot
      | "int_rem" => intDiv IntInf.rem
      | "int_lt" => intCmp IntInf.<
      | "int_le" => intCmp IntInf.<=
      | "int_gt" => intCmp IntInf.>
      | "int_ge" => intCmp IntInf.>=
      | "word_add" => word IntInf.+
      | "word_sub" => word IntInf.-
      | "word_mul" => word IntInf.*
      | "word_div" => wordDiv IntInf.div
      | "word_mod" => wordDiv IntInf.mod
      | "word_lt" => wordCmp IntInf.<
      | "word_le" => wordCmp IntInf.<=
      | "word_gt" => wordCmp IntInf.>
      | "word_ge" => wordCmp IntInf.>=
      | "int_neg" => int1 IntInf.~
      | "int_abs" => int1 IntInf.abs
      | "word_andb" => word IntInf.andb
      | "word_orb" => word IntInf.orb
      | "word_xorb" => word IntInf.xorb
      | "word_notb" => word1 (fn a => IntInf.- (IntInf.- (IntInf.pow (IntInf.fromInt 2, wordBits ()), IntInf.fromInt 1), a))
      | "word_neg" => word1 IntInf.~
      | "word_lsl" => shift IntInf.*
      | "word_lsr" => shift IntInf.div
      | "word_from_int" => (case xs of [Const (Literal.CInt a, _)] => SOME (Const (Literal.CWord (wrapWord a), result)) | _ => NONE)
      | "word_to_int" => wordInt (fn a => a)
      | "word_to_int_x" => wordInt signedWord
      | "char_ord" => (case xs of [Const (Literal.CChar c, _)] => SOME (Const (Literal.CInt (IntInf.fromInt c), result)) | _ => NONE)
      (* int_to_char raises Chr outside 0 to 255 *)
      | "int_to_char" =>
          (case xs of
             [Const (Literal.CInt a, _)] =>
               if IntInf.>= (a, IntInf.fromInt 0) andalso IntInf.<= (a, IntInf.fromInt 255)
               then SOME (Const (Literal.CChar (IntInf.toInt a), result)) else NONE
           | _ => NONE)
      | "char_lt" => charCmp Int.<
      | "char_le" => charCmp Int.<=
      | "char_gt" => charCmp Int.>
      | "char_ge" => charCmp Int.>=
      | "poly_eq" => eqs ()
      | "imm_eq" => eqs ()
      | "ptr_eq" =>
          (case xs of
             [Global (a, []), Global (b, [])] => if a = b then SOME (boolAtom true) else NONE
           | [Var (a, []), Var (b, [])] => if a = b then SOME (boolAtom true) else NONE
           | [Con0 (a, _), Con0 (b, _)] => SOME (boolAtom (a = b))
           | _ => NONE)
      | "string_eq" =>
          (case xs of
             [Var (a, []), Var (b, [])] => if a = b then SOME (boolAtom true) else NONE
           | _ => eqs ())
      | _ => NONE
    end

  (* What a round knows of a variable's tag where it walks a Case of it:
     in an arm, the arm's tag; in the default, none of the arms' tags, nor
     those it knew none of around it -- its tag where they leave one of its
     datatype's (tagLeft). A Case is the one test that sets a fact: an If
     tests a bool, and ToMid and rhc make a test of a tag a Case. A
     variable is a stamp, bound once, so a fact holds wherever it is set,
     and is taken away after (knowing). The tags it has not are a set, with
     their number, made where a Case of it asks (whenAsked): along a chain
     of Cases of it, a tag each (MatchComp by backtracking), each Case asks
     it and adds to it in the set's height, not in the length of a list; a
     default in which no Case of it asks makes none (big-adts). *)
  type tagSet = {tags : unit IntMap.map, size : int}
  val noTags : tagSet = {tags = IntMap.empty, size = 0}
  fun hasTag ({tags, ...} : tagSet, t : int) : bool = IntMap.member (tags, t)
  fun addTag (t : int, s as {tags, size} : tagSet) : tagSet =
    if IntMap.member (tags, t) then s else {tags = IntMap.insert (tags, t, ()), size = size + 1}
  fun tagSetOf (ts : int list) : tagSet = List.foldl addTag noTags ts
  (* what f gives, worked out the first time it is asked *)
  fun whenAsked (f : unit -> 'a) : unit -> 'a =
    let val r = ref NONE
    in fn () => case !r of SOME v => v | NONE => let val v = f () in r := SOME v; v end end
  datatype tagFact = TagIs of int | TagNot of unit -> tagSet
  val tagFacts : tagFact IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Simplify.tagFacts", tagFacts)
  fun knowing (key : var option, fact : tagFact) (f : unit -> 'a) : 'a =
    case key of
      NONE => f ()
    | SOME x =>
        let val saved = !tagFacts
        in tagFacts := IntMap.insert (saved, x, fact); (f () before tagFacts := saved) handle e => (tagFacts := saved; raise e) end
  (* The tags of the arms of the last Case of a variable simp made (kept,
     the one place that makes one), worked out where asked, once: a Case
     whose default's simp just gave a Case of the same variable, past
     Marks, takes that one's arms without a search of them (big-adts). It
     is that Case: each branch of simp that gives what another simp gives
     does nothing after it. *)
  val lastCase : (unit -> tagSet) option ref = ref NONE
  val () = CompilerState.cellRoot ("Simplify.lastCase", lastCase)

  (* ---- the rewriting ---- *)

  (* What a variable is known to be: a step that made it, of those whose
     parts can be read back, or an exception constructor (knownExn). *)
  datatype known = Made of rhs
                 | Fields of atom vector   (* a tuple made of these, read a field in a step: a functor's record
                                              of many *)

  (* What a round knows: the atom each variable it has dropped is, and what
     made each variable whose parts can be read back. A variable is used only
     where it is in scope, so neither need forget. *)
  type env = {subst : atom StampTable.table, known : known StampTable.table}

  (* The globals of the top level bound to a constant -- an int, a word, a
     char or a nullary constructor -- by a Val simplified before: each is
     that constant where it is used after (ir-and-optimization, M1: Int32's
     bounds and Word32's masks, made at start-up, then fold where they are
     compared and masked). A Val's global is set by nothing else (MidLint:
     it is defined once). *)
  val constants : atom StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.constants", constants, StampTable.copy)
  (* and those of the units before this one, as their bases gave them, and of
     this unit's, for its basis (UnitBasis) *)
  val constantsBefore : atom StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.constantsBefore", constantsBefore, StampTable.copy)

  (* a variable dropped is its atom, at the types it is used at where its
     type is a forall (Mid.instAtom); a global bound to a constant, that
     constant *)
  fun substAtom (env : env, a : atom) : atom =
    case a of
      Var (x, ts) => (case StampTable.find (#subst env, x) of SOME b => instAtom (b, ts) | NONE => a)
    | Global (g, []) => (case StampTable.find (!constants, g) of
                           SOME b => b
                         | NONE => if !Pass.whole then a else getOpt (StampTable.find (!constantsBefore, g), a))
    | _ => a

  fun substRhs (env, r : rhs) : rhs = mapRhs (fn a => substAtom (env, a)) r

  (* What a step is, now that what is known is used: an atom where it can
     be. *)
  (* Whether the values of a type are never in the heap, nor unit: ints,
     words, chars, and the nullary constructors of a datatype that has no
     other (bool, order). `=` of them is imm_eq (M11). *)
  fun immediate (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        List.exists (fn c => stamp = #stamp c) [Types.intTycon, Types.wordTycon, Types.charTycon, Types.boolTycon]
        orelse (case Ty.datatypeOf stamp of
                  SOME {cons, withArg, ...} => Vector.length cons > 0 andalso not withArg
                | NONE => false)
    | _ => false

  (* Whether a type's values are compared by identity: a ref, an array,
     an array of bytes or of reals, whose `=` is their address. *)
  fun identity (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        List.exists (fn c => stamp = #stamp c)
                    [Types.refTycon, Types.arrayTycon, Types.bytearrayTycon, Types.realarrayTycon]
    | _ => false

  fun isString (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (stamp, _, []) => stamp = #stamp Types.stringTycon
    | _ => false

  (* What `=` of values of type t is, given its arguments, where the type
     says more than poly_eq's walk (M11; performance M5, D7 B): imm_eq for
     values never in the heap; ptr_eq for values compared by identity, and
     where one argument is a nullary constructor -- an immediate, which no
     value in the heap equals (`l = []`, `x = NONE`); string_eq for
     strings. *)
  fun eqByType (t : Ty.ty, xs : atom list) : string option =
    if immediate t then SOME "imm_eq"
    else if identity t orelse List.exists (fn Con0 _ => true | _ => false) xs then SOME "ptr_eq"
    else if isString t then SOME "string_eq"
    else NONE

  val freshStamp = Stamp.fresh

  (* a type as a key of a table: its node's number, which is the type's
     (Ty.id) -- a key only looked up, so that the number's order is no
     order of the output *)
  fun tyKey (t : Ty.ty) : string = Int.toString (Ty.id t)

  val inlinable : fundef StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.inlinable", inlinable, StampTable.copy)
  (* whether inlining is on, for the local functions registered as they are
     met (keepFun) *)
  val inlining = ref false
  val () = CompilerState.cellRoot ("Simplify.inlining", inlining)
  (* whether a join's tuple parameters are flattened (flattenJoin, below):
     the level's (MidOptions.limits; --flatten-join), set by program *)
  val flattening = ref true
  val () = CompilerState.cellRoot ("Simplify.flattening", flattening)

  (* ---- equality functions (performance M5, D7 C) ---- *)

  (* The optional pass `equality`, from -O1 (ir-and-optimization D23, the
     owner's of 2026-12-20: -O2's before, by the owner's decision of
     2026-10-12, D7 C; tier 2 ran life 34.8% and boyer 13.8% fewer
     instructions with it, E4): `=` of a datatype at a type with no type
     variable, or of a tuple of such parts, is a call of a function made for
     that type, as MLton's poly-equal pass makes them: identity first, in a
     wrapper small enough to be put where it is called, then in a worker the
     tags, then each field by its own type -- imm_eq, ptr_eq, string_eq, the
     function of its type, or poly_eq where the type is not known. One
     function for each type (by tyKey), made where `=` is first used at it
     and put before the definition with the copies of specialisation
     (withCopies). Measured against B: HOL's kernel work 0.49% and boyer
     2.2% fewer machine instructions, the compiler compiling itself 0.44%
     more, in 1% more code (docs/plans/performance.md, M5).

     A type whose functions call one another without end (a list, a tree),
     or more than eqShape times by its shape, as where each of forty
     datatypes has two fields of the one before, whose values may be shared
     (eqLoops), has a budget of steps (ir-and-optimization M2, the owner's word of
     2026-12-21): its worker takes the steps left and gives back
     what is left where the values are equal, eqUnequal where they are
     not, and eqSpent where the budget ran out, which takes it out of
     every caller; the function `=` calls then gives the whole comparison
     to the runtime's walk (eq_walk, poly_eq to Lower). So compiled code
     takes at most eqBudget steps of a comparison, each with what types
     without a budget add to it, and past them the walk
     keeps what it promises: --equality-work's limit, pairs of shared
     values compared once, and the user's interrupt read as it goes, in
     every engine. A type whose functions end sooner by its shape alone
     has none and gives a bool. *)
  val equalities = ref false
  val () = CompilerState.cellRoot ("Simplify.equalities", equalities)
  (* each type's functions: the one `=` calls (top), and, for a type with a
     budget, the one its callers call with the steps left (inner) *)
  type eqFuns = {top : var, inner : var option}
  val eqFuns : eqFuns StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Simplify.eqFuns", eqFuns)
  val pendingEqs : fundef list ref = ref []
  val () = CompilerState.cellRoot ("Simplify.pendingEqs", pendingEqs)

  (* the steps a comparison takes in compiled code, at most: a step is a
     call of a worker, a pair of constructors or tuples compared; as many
     as the walk takes before it remembers the pairs it compares
     (runtime/runtime.c, EQ_PLAIN) *)
  val eqBudget = 1048576
  (* the most calls that a comparison at a type without a budget may take *)
  val eqShape = 8
  (* what a worker with a budget gives where the values differ, and where
     its budget ran out; the steps left are never below 0 *)
  val eqUnequal = ~1
  val eqSpent = ~2

  fun intAtom (n : int) : atom = Const (Literal.CInt (IntInf.fromInt n), Ty.int)

  fun groundTy (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (_, _, ts) => List.all groundTy ts
    | Ty.Tuple ts => List.all groundTy ts
    | _ => false

  (* The constructors of a datatype at the arguments given, each its tag and
     its argument's type. *)
  fun consAt (t : Ty.ty) : (int * Ty.ty option) list option =
    case Ty.view t of
      Ty.Con (stamp, _, args) =>
        (case Ty.datatypeOf stamp of
           SOME (info as {params, cons, ...}) =>
             if Vector.length cons = 0 orelse List.length params <> List.length args then NONE
             else
               let val s = ListPair.foldl (fn (p, a, m) => IntMap.insert (m, p, a)) IntMap.empty (params, args)
               in SOME (List.map (fn (tag, _, arg) => (tag, Option.map (Ty.subst s) arg)) (Ty.consOf info)) end
         | NONE => NONE)
    | _ => NONE

  (* Whether consAt gives the constructors of t, without making them: what
     eqKindOf asks at each `=` *)
  fun hasConsAt (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (stamp, _, args) =>
        (case Ty.datatypeOf stamp of
           SOME {params, cons, ...} => Vector.length cons > 0 andalso List.length params = List.length args
         | NONE => false)
    | _ => false

  datatype eqKind = EqPrim of string | EqTrue | EqFun | EqTuple of Ty.ty list

  (* a datatype of a functor's parameter with a constructor whose layout
     the argument gives (D4), which no function made
     here may take apart *)
  fun openLayout (t : Ty.ty) : bool =
    case Ty.view t of Ty.Con (stamp, _, _) => Ty.isOpen stamp | _ => false

  (* the largest type, in nodes as a tree (Ty.size), that = has a function
     of its own at, or is taken apart at in place *)
  val eqBound = 256

  fun eqKindOf (t : Ty.ty) : eqKind =
    case eqByType (t, []) of
      SOME p => EqPrim p
    | NONE =>
        (case Ty.view t of
           Ty.Tuple [] => EqTrue
         (* a function of = for each type: past eqBound, the runtime's walk,
            since a datatype whose constructors name it at a bigger type
            (a non-uniform one) gives a type at each level, without end, and
            a tuple of two of a tuple of two, and so on, a test of each
            field of the tree *)
         | v => if Ty.size t > eqBound then EqPrim "poly_eq"
                else
                  case v of
                    Ty.Tuple ts => EqTuple ts
                  | _ => if groundTy t andalso hasConsAt t andalso not (openLayout t) then EqFun
                         else EqPrim "poly_eq")

  (* the datatypes whose functions t's worker calls, for each constructor:
     those of its fields, through tuples, each as often as it is called *)
  fun eqCallees (t : Ty.ty) : Ty.ty list list =
    let
      fun parts (u, acc) =
        case eqKindOf u of
          EqFun => u :: acc
        | EqTuple us => List.foldl parts acc us
        | _ => acc
    in
      case Ty.view t of
        Ty.Tuple ts => [List.foldl parts [] ts]
      | _ => List.mapPartial (fn (_, arg) => Option.map (fn a => parts (a, [])) arg) (getOpt (consAt t, []))
    end

  (* whether the functions of t may call one another more than eqShape
     times in one comparison: without end, where a cycle is reached from t
     among the datatypes their workers call, or by its shape, which bounds
     the calls by those of the constructor with the most; only such a type's
     has a budget *)
  fun eqLoops (t : Ty.ty) : bool =
    let
      val most = eqShape + 1
      (* the calls a comparison at each type takes at most, most or fewer:
         those of a type on the path from t are without end *)
      val calls : int StringMap.map ref = ref StringMap.empty
      fun all us = List.foldl (fn (u, n) => if n = most then n else Int.min (most, n + go u)) 1 us
      and go u =
        let val k = tyKey u
        in
          case StringMap.find (!calls, k) of
            SOME n => n
          | NONE =>
              let
                val () = calls := StringMap.insert (!calls, k, most)
                val n = List.foldl (fn (us, n) => Int.max (n, all us)) 1 (eqCallees u)
              in calls := StringMap.insert (!calls, k, n); n end
        end
    in
      go t = most
    end

  fun eqTy t = Ty.arrow (Ty.tuple [t, t], Ty.bool)
  val intCmpTy = Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool)

  (* what a worker gives where the values are equal, and where they are
     not: true and false, or, with a budget, the steps left and eqUnequal *)
  fun eqYes (fuel : atom option) : atom = getOpt (fuel, boolAtom true)
  fun eqNo (fuel : atom option) : atom = case fuel of NONE => boolAtom false | SOME _ => intAtom eqUnequal

  (* the functions of `=` at t, made where there are none yet *)
  fun eqFunsOf (t : Ty.ty) : eqFuns =
    let val key = tyKey t
    in
      case StringMap.find (!eqFuns, key) of
        SOME fs => fs
      | NONE =>
          let
            val loops = eqLoops t
            val h = freshStamp ()
            val hi = if loops then SOME (freshStamp ()) else NONE
            val fs = {top = h, inner = hi}
            val () = eqFuns := StringMap.insert (!eqFuns, key, fs)
            val x = freshStamp ()
            val y = freshStamp ()
            (* the steps given, and those left after this one *)
            val f = freshStamp ()
            val f1 = freshStamp ()
            val fuel = if loops then SOME (Var (f1, [])) else NONE
            val cons = case consAt t of SOME cs => cs | NONE => []
            val withArg = List.filter (fn (_, a) => isSome a) cons
            fun arm (tag, arg) =
              let val a = freshStamp () val b = freshStamp () val at = valOf arg
              in
                Let (a, ([], at), Decon (tag, t, Var (x, [])),
                     Let (b, ([], at), Decon (tag, t, Var (y, [])), eqReturn (at, Var (a, []), Var (b, []), fuel)))
              end
            (* x's tag tested (Case): each constructor's arm, and unequal
               where it is none of theirs -- or, where every constructor
               has an argument, the last one's, which needs no test; the
               arms made from the last, as the tests that stood for them
               were. A nullary one, the same in both, would have been the
               same immediate *)
            fun dispatch cs =
              let
                val (tested, d) =
                  if List.length withArg = List.length cons andalso not (null cs)
                  then let val last = List.last cs in (List.take (cs, List.length cs - 1), arm last) end
                  else (cs, Return (Atom (eqNo fuel)))
                val arms = List.foldr (fn (c as (tag, _), arms) => (tag, arm c) :: arms) [] tested
              in if null arms then d else Case (Var (x, []), arms, SOME d) end
            val same = freshStamp ()
            val tx = freshStamp ()
            val ty = freshStamp ()
            val tags = freshStamp ()
            (* a tuple: its fields; a datatype: the tags, then the
               argument of the constructor *)
            val rest =
              case Ty.view t of
                Ty.Tuple ts => fields (ts, 0, Var (x, []), Var (y, []), NONE, fuel)
              | _ =>
                  Let (tx, ([], Ty.int), ConTag (Var (x, [])),
                       Let (ty, ([], Ty.int), ConTag (Var (y, [])),
                            Let (tags, ([], Ty.bool), Prim ("imm_eq", eqTy Ty.int, [Var (tx, []), Var (ty, [])]),
                                 If (Var (tags, []), dispatch withArg, Return (Atom (eqNo fuel))))))
            (* with a budget: none left, spent; else one step taken *)
            val spent = freshStamp ()
            val body =
              if not loops then rest
              else
                Let (spent, ([], Ty.bool), Prim ("imm_eq", eqTy Ty.int, [Var (f, []), intAtom 0]),
                     If (Var (spent, []), Return (Atom (intAtom eqSpent)),
                         Let (f1, ([], Ty.int), Prim ("int_sub_wrap", Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.int),
                                                     [Var (f, []), intAtom 1]),
                              rest)))
            val w = freshStamp ()
            val worker =
              {name = w, label = SOME "=", place = NONE, tyvars = [], params = (x, t) :: (y, t) :: (if loops then [(f, Ty.int)] else []),
               result = if loops then Ty.int else Ty.bool, body = body}
            (* identity first, in a wrapper small enough to be put where it
               is called; the rest in the worker, which, with a budget, is
               given eqBudget steps, and where they run out the whole
               comparison goes to the runtime's walk, from the wrapper: put
               where `=` is, a failure of the walk is traced there, as at
               -O0 *)
            val a = freshStamp ()
            val b = freshStamp ()
            val args = [Var (a, []), Var (b, [])]
            val r = freshStamp ()
            val out = freshStamp ()
            (* the answer one test, not a constant in each of two returns,
               where the wrapper is put: what follows is copied for a
               constant returned *)
            val compare =
              if not loops then Return (App (Global (w, []), args))
              else
                Let (r, ([], Ty.int), App (Global (w, []), args @ [intAtom eqBudget]),
                     Let (out, ([], Ty.bool), Prim ("imm_eq", eqTy Ty.int, [Var (r, []), intAtom eqSpent]),
                          If (Var (out, []), Return (Prim ("eq_walk", eqTy t, args)),
                              Return (Prim ("int_ge", intCmpTy, [Var (r, []), intAtom 0])))))
            val wrapper =
              {name = h, label = SOME "=", place = NONE, tyvars = [], params = [(a, t), (b, t)], result = Ty.bool,
               body = Let (same, ([], Ty.bool), Prim ("ptr_eq", eqTy t, args),
                           If (Var (same, []), Return (Atom (boolAtom true)), compare))}
            (* with a budget, what the callers call: identity first, the
               steps left given back *)
            val inner =
              case hi of
                NONE => []
              | SOME hi =>
                  let
                    val a = freshStamp () val b = freshStamp () val g = freshStamp () val s = freshStamp ()
                  in
                    [{name = hi, label = SOME "=", place = NONE, tyvars = [], params = [(a, t), (b, t), (g, Ty.int)], result = Ty.int,
                      body = Let (s, ([], Ty.bool), Prim ("ptr_eq", eqTy t, [Var (a, []), Var (b, [])]),
                                  If (Var (s, []), Return (Atom (Var (g, []))),
                                      Return (App (Global (w, []), [Var (a, []), Var (b, []), Var (g, [])]))))}]
                  end
          in
            if !inlining then List.app (fn d => StampTable.insert (!inlinable, #name d, d)) (wrapper :: inner) else ();
            pendingEqs := wrapper :: inner @ worker :: !pendingEqs;
            fs
          end
    end

  and eqFunOf (t : Ty.ty) : var = #top (eqFunsOf t)

  (* whether a and b, of type t, are equal, as what is returned: with fuel,
     the steps left after this field, eqUnequal, or eqSpent *)
  and eqReturn (t : Ty.ty, a : atom, b : atom, fuel : atom option) : exp =
    let
      fun test r = let val c = freshStamp () in Let (c, ([], Ty.bool), r, If (Var (c, []), Return (Atom (eqYes fuel)), Return (Atom (eqNo fuel)))) end
    in
      case (eqKindOf t, fuel) of
        (EqPrim p, NONE) => Return (Prim (p, eqTy t, [a, b]))
      | (EqPrim p, SOME _) => test (Prim (p, eqTy t, [a, b]))
      | (EqTrue, _) => Return (Atom (eqYes fuel))
      | (EqFun, NONE) => Return (App (Global (eqFunOf t, []), [a, b]))
      | (EqFun, SOME f) =>
          (case eqFunsOf t of
             {inner = SOME hi, ...} => Return (App (Global (hi, []), [a, b, f]))
           | {top, ...} => test (App (Global (top, []), [a, b])))
      | (EqTuple ts, _) => fields (ts, 0, a, b, NONE, fuel)
    end

  (* whether a and b, of type t, are equal: yes, given the steps left, where
     they are, else the worker's answer returned *)
  and eqTest (t : Ty.ty, a : atom, b : atom, yes : atom option -> exp, fuel : atom option) : exp =
    let
      fun test r = let val c = freshStamp () in Let (c, ([], Ty.bool), r, If (Var (c, []), yes fuel, Return (Atom (eqNo fuel)))) end
    in
      case eqKindOf t of
        EqPrim p => test (Prim (p, eqTy t, [a, b]))
      | EqTrue => yes fuel
      | EqFun =>
          (case (fuel, eqFunsOf t) of
             (SOME f, {inner = SOME hi, ...}) =>
               let val r = freshStamp () val n = freshStamp ()
               in
                 Let (r, ([], Ty.int), App (Global (hi, []), [a, b, f]),
                      Let (n, ([], Ty.bool), Prim ("int_lt", intCmpTy, [Var (r, []), intAtom 0]),
                           If (Var (n, []), Return (Atom (Var (r, []))), yes (SOME (Var (r, []))))))
               end
           | (_, {top, ...}) => test (App (Global (top, []), [a, b])))
      | EqTuple ts => fields (ts, 0, a, b, SOME yes, fuel)
    end

  (* the fields of two tuples from i, each tested in turn: then yes, given
     the steps left, or, where there is none, the last one's equality
     returned *)
  and fields (ts : Ty.ty list, i : int, a : atom, b : atom, yes : (atom option -> exp) option, fuel : atom option) : exp =
    case ts of
      [] => (case yes of SOME k => k fuel | NONE => Return (Atom (eqYes fuel)))
    | t :: rest =>
        let
          val fa = freshStamp ()
          val fb = freshStamp ()
          val (va, vb) = (Var (fa, []), Var (fb, []))
        in
          Let (fa, ([], t), Select (i, a),
               Let (fb, ([], t), Select (i, b),
                    case (rest, yes) of
                      ([], NONE) => eqReturn (t, va, vb, fuel)
                    | ([], SOME k) => eqTest (t, va, vb, k, fuel)
                    | _ => eqTest (t, va, vb, fn fuel' => fields (rest, i + 1, a, b, yes, fuel'), fuel)))
        end

  (* `=` at t, where its type says no more (eqByType): a call of t's
     function, for a datatype or a tuple whose parts are known *)
  fun eqCallable (t : Ty.ty) : bool =
    !equalities andalso
    (case eqKindOf t of
       EqFun => true
     | EqTuple ts => groundTy t andalso List.exists (fn u => case eqKindOf u of EqPrim "poly_eq" => false | _ => true) ts
     | _ => false)

  fun known (env : env, r : rhs) : rhs =
    let
      fun madeOf (Var (x, [])) = StampTable.find (#known env, x)
        | madeOf _ = NONE
    in
      case r of
        Select (i, a) =>
          (case madeOf a of
             SOME (Fields v) => if i < Vector.length v andalso spend () then Atom (Vector.sub (v, i)) else r
           | _ => r)
      | Prim ("poly_eq", pty, xs) =>
          (case Ty.view pty of
             Ty.Arrow (d, _) =>
               (case Ty.view d of
                  Ty.Tuple [t, _] =>
                    (case eqByType (t, xs) of
                       SOME p => if spend () then Prim (p, pty, xs) else r
                     | NONE => if eqCallable t andalso spend () then App (Global (eqFunOf t, []), xs) else r)
                | _ => r)
           | _ => r)
      | Decon (tag, _, a) =>
          (case madeOf a of
             SOME (Made (Con (tag', _, x))) => if tag = tag' andalso spend () then Atom x else r
           | _ => r)
      | ExnCon a =>
          (case madeOf a of
             SOME (Made (MkExn (con, _))) => if spend () then Atom con else r
           | _ => r)
      | ConTag a =>
          (case (a, madeOf a) of
             (Con0 (tag, _), _) => if spend () then Atom (Const (Literal.CInt (IntInf.fromInt tag), Ty.int)) else r
           | (_, SOME (Made (Con (tag, _, _)))) =>
               if spend () then Atom (Const (Literal.CInt (IntInf.fromInt tag), Ty.int)) else r
           | _ => r)
      | Prim (p, t, xs) =>
          (case fold (p, t, xs) of
             SOME a => if spend () then Atom a else r
           | NONE => r)
      | _ => r
    end

  (* e with each step what rhs makes of it, which maps its atoms and types,
     and f applied to every atom outside the steps, and ty to every type. *)
  fun mapExpWith (f : atom -> atom, ty : Ty.ty -> Ty.ty, rhs : rhs -> rhs) (e : exp) : exp =
    let
      fun fundef ({name, label, place, tyvars, params, result, body} : fundef) =
        {name = name, label = label, place = place, tyvars = tyvars, params = List.map (fn (x, t) => (x, ty t)) params,
         result = ty result, body = exp body}
      and exp e =
        case e of
          Let (x, (tvs, t), r, b) => Let (x, (tvs, ty t), rhs r, exp b)
        | Fun (fs, b) => Fun (List.map fundef fs, exp b)
        | Join (j, ps, body, sc) => Join (j, List.map (fn (x, t) => (x, ty t)) ps, exp body, exp sc)
        | JoinRec (j, ps, body, sc) => JoinRec (j, List.map (fn (x, t) => (x, ty t)) ps, exp body, exp sc)
        | Jump (j, xs) => Jump (j, List.map f xs)
        | If (c, t, e) => If (f c, exp t, exp e)
        | Handle (a, x, h) => Handle (exp a, x, exp h)
        | Raise a => Raise (f a)
        | Return r => Return (rhs r)
        | Mark (sp, a) => Mark (sp, exp a)
        | Case (a, arms, d) => let val a = f a val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
    in exp e end

  (* e with f applied to every atom, and ty to every type it says. *)
  fun mapExp (f : atom -> atom, ty : Ty.ty -> Ty.ty) : exp -> exp =
    mapExpWith (f, ty, mapRhsWith {ty = ty, atom = f, global = fn g => g})

  (* e with f applied to every step, in the functions made in it too. *)
  fun mapSteps (f : rhs -> rhs) (e : exp) : exp =
    let
      fun go e =
        case e of
          Let (x, s, r, b) => Let (x, s, f r, go b)
        | Fun (fs, b) =>
            Fun (List.map (fn f => withBody (f, go (#body f))) fs, go b)
        | Join (j, ps, jb, sc) => Join (j, ps, go jb, go sc)
        | JoinRec (j, ps, jb, sc) => JoinRec (j, ps, go jb, go sc)
        | Jump _ => e
        | If (a, t, e) => If (a, go t, go e)
        | Handle (a, x, h) => Handle (go a, x, go h)
        | Raise _ => e
        | Return r => Return (f r)
        | Mark (sp, a) => Mark (sp, go a)
        | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
    in go e end

  (* The body of a function called once where it is made, in place of the
     call, is at the types of the call: its type variables are those types. *)
  fun substTypes (s : Ty.ty IntMap.map) (e : exp) : exp =
    if IntMap.isEmpty s then e
    else
      let
        val ty = Ty.subst s
        fun atom a =
          case a of
            Var (x, ts) => Var (x, List.map ty ts)
          | Global (g, ts) => Global (g, List.map ty ts)
          | Const (c, t) => Const (c, ty t)
          | Con0 (tag, t) => Con0 (tag, ty t)
          | Unit => Unit
      in mapExp (atom, ty) e end

  (* The body of a function called once, put in place at the types of the
     call (substTypes): the exceptions it declares are declared there at
     those types (Ty.retypeExn), so that MidLint checks their payloads at
     them, where it will (from level 1). *)
  fun retyped (s : Ty.ty IntMap.map) (e : exp) : exp =
    if IntMap.isEmpty s then e
    else
      let
        val ty = Ty.subst s
        fun go e =
          case e of
            Let (x, _, NewExn _, b) => (Ty.retypeExn (x, ty); go b)
          | Let (_, _, _, b) => go b
          | Fun (fs, b) => (List.app (fn (f : fundef) => go (#body f)) fs; go b)
          | Join (_, _, b, sc) => (go b; go sc)
          | JoinRec (_, _, b, sc) => (go b; go sc)
          | Jump _ => ()
          | If (_, t, f) => (go t; go f)
          | Handle (a, _, h) => (go a; go h)
          | Raise _ => ()
          | Return _ => ()
          | Mark (_, a) => go a
          | Case (_, arms, d) => List.app go (caseExps (arms, d))
      in if Pass.linting' 1 then go e else (); substTypes s e end

  (* e with the variable x, which abstracts over no type, replaced by b:
     at the types it is used at where its type is a forall (Mid.instAtom). *)
  fun substVar (x : var, b : atom) (e : exp) : exp =
    mapExp (fn a as Var (y, ts) => if y = x then instAtom (b, ts) else a | a => a, fn t => t) e

  (* ---- inlining (M10) ---- *)

  (* e with every binder in it bound afresh, and its uses renamed to match:
     a copy that can stand beside the original. A function copied keeps its
     name for traces (its label). *)
  fun copy (e : exp) : exp = copyWith (IntMap.empty, e)

  (* A copy in which the variables free in e that s0 names are renamed too:
     the parameters of a function whose body is copied, renamed on the same
     walk. *)
  and copyWith (s0 : var IntMap.map, e : exp) : exp = copyAt (s0, IntMap.empty, e)

  (* A copy at the types inst gives for e's type variables. Those that a
     binder in e abstracts over are bound afresh too: the copy may be put
     where they are in scope, in a copy of the same code, and inst's types
     may name them. An exception's argument is made its copy's
     (Ty.copyExn), so that MidLint checks the copy's payloads as the
     original's. *)
  and copyAt (s0 : var IntMap.map, inst : Ty.ty IntMap.map, e : exp) : exp =
    let
      val types = ref inst
      fun ty t = Ty.subst (!types) t
      fun freshTy a = let val b = Ty.freshBound () in types := IntMap.insert (!types, a, Ty.gen b); b end
      (* the new name of each binder: one table for the whole copy, since
         stamps are unique and so no name is bound twice in it *)
      val t : var StampTable.table = StampTable.table 64
      val () = IntMap.appi (fn (x, y) => StampTable.insert (t, x, y)) s0
      fun fresh x = let val y = freshStamp () in StampTable.insert (t, x, y); y end
      fun name x = case StampTable.find (t, x) of SOME y => y | NONE => x
      fun atom a =
        case a of
          Var (x, ts) => Var (name x, List.map ty ts)
        | Global (_, []) => a
        | Global (g, ts) => Global (g, List.map ty ts)
        | Const (c, t) => Const (c, ty t)
        | Con0 (tag, t) => Con0 (tag, ty t)
        | Unit => Unit
      val rhs = mapRhsWith {ty = ty, atom = atom, global = fn g => g}
      fun params ps = List.map (fn (x, t) => (fresh x, ty t)) ps
      fun exp e =
        case e of
          Let (x, (tvs, t), r, b) =>
            let
              val tvs = List.map freshTy tvs
              val t = ty t
              val r = rhs r
              val y = fresh x
              (* an exception declared in the copy: its argument at the
                 copy's types *)
              val () = case r of NewExn _ => Ty.copyExn (x, y, ty) | _ => ()
            in Let (y, (tvs, t), r, exp b) end
        | Fun (fs, b) =>
            let
              val () = List.app (fn f => ignore (fresh (#name f))) fs
              fun fundef ({name = f, label, place, tyvars, params = ps, result, body} : fundef) =
                let
                  val tyvars = List.map freshTy tyvars
                  val ps' = params ps
                in
                  {name = name f, label = label, place = place, tyvars = tyvars, params = ps', result = ty result, body = exp body}
                end
            in Fun (List.map fundef fs, exp b) end
        | Join (j, ps, body, sc) =>
            let val j' = fresh j val ps' = params ps
            in Join (j', ps', exp body, exp sc) end
        | JoinRec (j, ps, body, sc) =>
            let val j' = fresh j val ps' = params ps
            in JoinRec (j', ps', exp body, exp sc) end
        | Jump (j, xs) => Jump (name j, List.map atom xs)
        | If (c, th, el) => If (atom c, exp th, exp el)
        | Handle (a, x, h) => let val y = fresh x in Handle (exp a, y, exp h) end
        | Raise a => Raise (atom a)
        | Return r => Return (rhs r)
        | Mark (p, a) => Mark (p, exp a)
        | Case (a, arms, d) => let val a = atom a val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
    in exp e end

  (* e's positions with a frame more, outermost -- the function e's code
     comes from, called from where the frames are -- in the code that runs
     in the activation e is put into: not in a function made there. *)
  fun inlinedFrom (frame : frame, outer : frame list) (e : exp) : exp =
    let
      fun go e =
        case e of
          Let (x, s, r, b) => Let (x, s, r, go b)
        | Fun (fs, b) => Fun (fs, go b)
        | Join (j, ps, body, sc) => Join (j, ps, go body, go sc)
        | JoinRec (j, ps, body, sc) => JoinRec (j, ps, go body, go sc)
        | Jump _ => e
        | If (c, t, f) => If (c, go t, go f)
        | Handle (a, x, h) => Handle (go a, x, go h)
        | Raise _ => e
        | Return _ => e
        | Mark ((sp, frames), a) => Mark ((sp, frames @ frame :: outer), go a)
        | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
    in go e end

  (* The calls in tail position of e, outside its handlers' regions, at the
     position p: where e is the code of a function put where it was called
     other than in tail position, such a call would have taken the place of
     that function's frame, and so shows as made from where it was called. *)
  fun markTailCalls (p : pos) (e : exp) : exp =
    let
      fun go e =
        case e of
          Let (x, s, r, b) => Let (x, s, r, go b)
        | Fun (fs, b) => Fun (fs, go b)
        | Join (j, ps, jb, sc) => Join (j, ps, go jb, go sc)
        | JoinRec (j, ps, jb, sc) => JoinRec (j, ps, go jb, go sc)
        | Jump _ => e
        | If (c, t, f) => If (c, go t, go f)
        | Handle (a, x, h) => Handle (a, x, go h)
        | Raise _ => e
        | Return (r as App _) => Mark (p, Return r)
        | Return _ => e
        | Mark (sp, a) => Mark (sp, go a)
        | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
    in go e end

  (* The code of the function called name, put where it was called, at p: a
     frame of it in its positions, where the call was -- none where it was
     a tail call (tail, and not in a handler's region), which takes the
     place of the caller's frame -- so that a trace shows what it would have
     shown, had the call been made. *)
  fun framed (name : string, p as (sp, outer) : pos, region : bool, tail : bool) (e : exp) : exp =
    if tail andalso not region then inlinedFrom ({name = name, site = NONE}, outer) e
    else markTailCalls p (inlinedFrom ({name = name, site = SOME sp}, outer) e)

  (* The nodes of an expression, for the inliner's sizes and budget: what
     it weighs (Mid.weightOfExp), a Case as the tests it stands for. *)
  val size = weightOfExp
  fun caseWeight (arms : (int * exp) list) : int = 3 * List.length arms

  (* Whether e has no more than n nodes, found without counting them all. *)
  fun sizeAtMost (e : exp, n : int) : bool =
    let
      exception Over
      fun go (e, k) =
        if k > n then raise Over
        else
          case e of
            Let (_, _, _, b) => go (b, k + 1)
          | Fun (fs, b) => List.foldl (fn (f, k) => go (#body f, k)) (go (b, k + 1)) fs
          | Join (_, _, b, s) => go (s, go (b, k + 1))
          | JoinRec (_, _, b, s) => go (s, go (b, k + 1))
          | If (_, t, f) => go (f, go (t, k + 1))
          | Handle (a, _, h) => go (h, go (a, k + 1))
          | Mark (_, a) => go (a, k)
          | Case (_, arms, d) => List.foldl go (k + caseWeight arms) (caseExps (arms, d))
          | Jump _ => k + 1
          | Raise _ => k + 1
          | Return _ => k + 1
    in go (e, 0) <= n handle Over => false end

  (* The functions of the top level small enough to put where they are
     called, by name: of no more than inlineSize nodes, and calling
     themselves nowhere. What a definition may grow by is its budget; where
     it is spent, no more is inlined in it. The functions of the top level
     named once, by a call, are put there whatever their size, which grows
     nothing: the budget grows by it, and the function goes from once, so
     that it is put in one place only (a copy of the call, made before,
     stays a call; what is left of the function Shake removes). The
     position a call is at is here. The size is the level's
     (MidOptions.limits; --inline-size), set by program. *)
  val inlineSize = ref 12
  val () = CompilerState.cellRoot ("Simplify.inlineSize", inlineSize)
  (* A function that makes functions and returns them, alone or in a
     tuple -- a record of closures made at each call, as MLton's peek's
     addPeek makes them -- may be twice as big: put where it is called, the
     functions it makes are known there, to be called, inlined or given to
     copies (performance M8). *)
  fun inlineLimit (f : fundef) : int =
    let fun isFun t = case Ty.view t of Ty.Arrow _ => true | _ => false
    in
      case Ty.view (#result f) of
        Ty.Tuple ts => if List.exists isFun ts then 2 * !inlineSize else !inlineSize
      | _ => if isFun (#result f) then 2 * !inlineSize else !inlineSize
    end
  (* the local functions alone in their groups, of one parameter and no
     type variables, that do not name themselves, by name, as simplified
     (keepFun) *)
  val localFuns : fundef StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.localFuns", localFuns, StampTable.copy)
  (* The functions too large for inlinable that call a parameter of their
     own, by name, each with the places of the parameters it calls: of at
     most takerLimit nodes, twice inlineLimit. One is put where a call gives
     it a function made there for such a parameter -- a lambda with what it
     captures, whose closure is made for the call: its calls of the
     parameter are then known calls, mostly put in place themselves, and
     the closure goes (smallAt; ir-and-optimization M22). A function of the
     top level given so is specialisation's (fspecOn). *)
  val takers : (fundef * int list) StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.takers", takers, StampTable.copy)
  fun takerLimit (f : fundef) : int = 2 * inlineLimit f
  (* the places of f's parameters that its body calls *)
  fun calledParams (f : fundef) : int list =
    let
      val called : unit StampTable.table = StampTable.table 16
      val () = appRhs (fn App (Var (x, _), _) => StampTable.insert (called, x, ()) | _ => ()) (#body f)
      fun places (_, []) = []
        | places (i, (x, _) :: rest) = if isSome (StampTable.find (called, x)) then i :: places (i + 1, rest) else places (i + 1, rest)
    in places (0, #params f) end
  val knownConSize = 16
  (* Whether e always raises: a call of a function that does is on the way
     to an error, where what the call costs does not matter, so it is not
     inlined. *)
  fun raises (e : exp) : bool =
    case e of
      Let (_, _, _, b) => raises b
    | Fun (_, b) => raises b
    | Join (_, _, body, s) => raises body andalso raises s
    | JoinRec (_, _, body, s) => raises body andalso raises s
    | If (_, t, f) => raises t andalso raises f
    | Handle (a, _, h) => raises a andalso raises h
    | Raise _ => true
    | Mark (_, a) => raises a
    | Case (_, arms, d) => List.all raises (caseExps (arms, d))
    | Jump _ => false
    | Return _ => false

  val once : fundef option StampTable.table ref = ref (StampTable.table 16)     (* NONE: put in place already *)
  val () = CompilerState.refRoot ("Simplify.once", once, StampTable.copy)
  fun onceOf g = case StampTable.find (!once, g) of SOME (SOME f) => SOME f | _ => NONE

  (* ---- loops (mid-proposals M5; D4 B, rule A) ---- *)

  (* A function of the top level called once from outside itself, each of
     whose uses of itself is a call of itself in tail position at no
     handler's depth, saturated and at its own types, is put at that call
     as a loop: a recursive join point (JoinRec), its calls of itself jumps
     to it, its returns, where the call is no tail call, given to what
     follows the call (retarget). It goes through the table of the
     functions called once, marked in loopFuns, on a whole program with
     the inline part (program, below), where --loopify (MidOptions) is
     not off: at auto where the guards in program let it, at on wherever
     this shape is but for a static parameter of function type. *)
  val loopFuns : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.loopFuns", loopFuns, StampTable.copy)
  (* the function of the top level being simplified: a loop is not put
     into itself *)
  val currentFun = ref ~1
  val () = CompilerState.cellRoot ("Simplify.currentFun", currentFun)
  (* --pass-stats=loopify: a line, after Simplify, of the loops put in
     place and what each guard left, by these names *)
  val loopStats = ref false
  val () = CompilerState.cellRoot ("Simplify.loopStats", loopStats)
  val loopCounts : int StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Simplify.loopCounts", loopCounts)
  fun loopCount (what : string) : unit =
    loopCounts := StringMap.insert (!loopCounts, what, 1 + getOpt (StringMap.find (!loopCounts, what), 0))

  (* e with each call of g in tail position at no handler's depth a jump
     to l: a loop's body, whose uses of itself are all such calls
     (selfTailCalls) *)
  fun selfJumps (g : var, l : label) (e : exp) : exp =
    let
      fun go e =
        case e of
          Let (x, s, r, b) => Let (x, s, r, go b)
        | Fun (fs, b) => Fun (fs, go b)
        | Join (j, ps, jb, sc) => Join (j, ps, go jb, go sc)
        | JoinRec (j, ps, jb, sc) => JoinRec (j, ps, go jb, go sc)
        | If (a, t, f) => If (a, go t, go f)
        | Handle (a, x, h) => Handle (a, x, go h)
        | Return (App (Global (h, _), xs)) => if h = g then Jump (l, xs) else e
        | Mark (sp, a) => Mark (sp, go a)
        | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
        | Jump _ => e
        | Raise _ => e
        | Return _ => e
    in go e end
  val budget = ref 0
  val () = CompilerState.cellRoot ("Simplify.budget", budget)
  val here : pos ref = ref (Source.noSpan, [])
  val () = CompilerState.cellRoot ("Simplify.here", here)
  (* how many handlers' regions of its function the code being simplified
     is in: a call in tail position there is no tail call *)
  val inHandler = ref 0
  val () = CompilerState.cellRoot ("Simplify.inHandler", inHandler)

  fun nameOf (f : fundef) : string = getOpt (#label f, "fn")

  (* g where it is small enough to be put at a call with args: at any
     call, or at one that gives a function made here for a parameter it
     calls (takers) *)
  fun smallAt (g : var, args : atom list) : fundef option =
    case StampTable.find (!inlinable, g) of
      SOME f => SOME f
    | NONE =>
        case StampTable.find (!takers, g) of
          SOME (f, is) =>
            if List.length args = List.length (#params f)
               andalso List.exists (fn i => case List.nth (args, i) of Var (x, _) => isSome (StampTable.find (!localFuns, x)) | _ => false) is
            then SOME f else NONE
        | NONE => NONE

  (* A call of g at ts with args, which may be inlined: g's body, copied,
     its type variables those types, its parameters bound to the
     arguments, and its positions in a frame of g, called from here; k is
     given each result of it (a return). *)
  fun inlined (g : var, ts : Ty.ty list, args : atom list, k : (rhs -> exp) option) : exp option =
    case (onceOf g, smallAt (g, args)) of
      (NONE, NONE) => NONE
    | (onceF, smallF) =>
        let
          val f as {tyvars, params, body, ...} = case onceF of SOME f => f | NONE => valOf smallF
          val n = size body
          val loop = isSome onceF andalso isSome (StampTable.find (!loopFuns, g))
        in
          if List.length params <> List.length args orelse List.length tyvars <> List.length ts
             orelse (not (isSome onceF) andalso !budget < n) orelse (loop andalso g = !currentFun) orelse not (spend ())
          then NONE
          else
            let
              val () =
                if isSome onceF then (StampTable.insert (!once, g, NONE); budget := !budget + n)
                else budget := !budget - n
              val inst = ListPair.foldl (fn (a, t, s) => IntMap.insert (s, a, t)) IntMap.empty (tyvars, ts)
              (* the parameters, renamed like the rest of the copy *)
              val ps = List.map (fn (x, t) => (x, freshStamp (), Ty.subst inst t)) params
              val renamed = List.foldl (fn ((x, y, _), m) => IntMap.insert (m, x, y)) IntMap.empty ps
            in
              if loop then
                (* a loop (rule A): a join point of its parameters, entered
                   with the arguments, its calls of itself jumps to it *)
                let
                  val l = freshStamp ()
                  val body = framed (nameOf f, !here, !inHandler > 0, not (isSome k))
                                    (selfJumps (g, l) (copyAt (renamed, inst, body)))
                in
                  loopCount (if isSome k then "A-nontail" else "A-tail");
                  SOME (JoinRec (l, List.map (fn (_, y, t) => (y, t)) ps, retarget (k, body), Jump (l, args)))
                end
              else
                let
                  val body = framed (nameOf f, !here, !inHandler > 0, not (isSome k)) (copyAt (renamed, inst, body))
                in SOME (ListPair.foldr (fn ((_, y, t), a, e) => Let (y, ([], t), Atom a, e)) (retarget (k, body)) (ps, args)) end
            end
        end

  (* body's results given to k, where there is one *)
  and retarget (k, body) =
    case k of
      NONE => body
    | SOME k =>
        let
          fun go e =
            case e of
              Let (x, s, r, b) => Let (x, s, r, go b)
            | Fun (fs, b) => Fun (fs, go b)
            | Join (j, ps, jb, s) => Join (j, ps, go jb, go s)
            | JoinRec (j, ps, jb, s) => JoinRec (j, ps, go jb, go s)
            | If (a, t, e) => If (a, go t, go e)
            | Handle (a, x, h) => Handle (go a, x, go h)
            | Return r => k r
            | Mark (sp, a) => Mark (sp, go a)
            | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
            | Jump _ => e
            | Raise _ => e
        in go body end

  (* ---- specialisation (M10) ---- *)

  (* A function of the top level that calls itself, each time with some of
     its parameters of function type passed on as they are (static), is
     copied for a call that gives those functions of the top level: in the
     copy they are known, so the calls of them are known calls, and small
     ones are inlined -- List.map of a known function is a loop that calls
     it directly (item 6 of performance.md). Only at types with no type
     variable of a scheme, so that the copy is of none; one copy for each
     function, types and functions given, which a call made later uses too.
     The copies are simplified after the definition whose calls made them,
     and put before it. A function that does not call itself is copied too:
     from a copy, given the local functions the copy was given (performance
     M8: the loop of MLton's peek calls a function with the closures it is
     given, whose results that function takes apart); from elsewhere, given
     functions of the top level only (the part fspec, fspecOn below), since
     copies of every small function for the local functions it is given
     grew the compiler by 4% and made it slower. *)
  val specialisable : (fundef * int list * bool) StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.specialisable", specialisable, StampTable.copy)
  (* the functions of the top level, with how many parameters each has *)
  val globalFuns : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.globalFuns", globalFuns, StampTable.copy)
  (* the program's globals that have no value yet where the definition being
     simplified is: those a Val or a Do after it defines, or it itself, and
     the functions after it (etaOf) *)
  val later : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.later", later, StampTable.copy)
  val copies : var StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Simplify.copies", copies)
  val pendingCopies : fundef list ref = ref []
  val () = CompilerState.cellRoot ("Simplify.pendingCopies", pendingCopies)
  (* the most nodes of a function copied, the level's (MidOptions.limits;
     --specialise-size), set by program *)
  val specialiseSize = ref 64
  val () = CompilerState.cellRoot ("Simplify.specialiseSize", specialiseSize)

  (* The places of f's static parameters of function type: none where f
     does not call itself. *)
  fun staticParams (f : fundef) : int list =
    let
      val n = List.length (#params f)
      val ps = Vector.fromList (#params f)
      val static = Array.tabulate (n, fn i => case Ty.view (#2 (Vector.sub (ps, i))) of Ty.Arrow _ => true | _ => false)
      val self = ref false
      fun given (_, []) = ()
        | given (i, a :: rest) =
            ((case a of
                Var (x, []) => if x = #1 (Vector.sub (ps, i)) then () else Array.update (static, i, false)
              | _ => Array.update (static, i, false));
             given (i + 1, rest))
      fun rhs r =
        case r of
          App (Global (g, ts), args) =>
            if g <> #name f then ()
            else
              (self := true;
               (* a call of itself at other types (polymorphic recursion,
                  which Mid may have and SML does not make) has no copy
                  that closes: no parameter of it is static *)
               if List.length args <> n orelse not (ListPair.allEq Ty.equal (ts, List.map Ty.gen (#tyvars f)))
               then Array.modify (fn _ => false) static else given (0, args))
        | _ => ()
      val () = appRhs rhs (#body f)
    in
      List.filter (fn i => Array.sub (static, i)) (List.tabulate (n, fn i => i))
    end

  (* whether a type names no generic variable *)
  fun closedTy (t : Ty.ty) : bool = List.null (Ty.gens t)

  (* What a static parameter is given in a copy: a function of the top
     level, or a local function (performance M8, D8 A, step 5) -- its code
     made a function of the top level of what it captured and its
     parameter, those it captured the copy's parameters after its own. *)
  datatype fix = FixAtom of atom | FixClosure of var * (var * Ty.ty) list * Ty.ty list option

  fun dropFixed (fixed : (int * 'b) list, xs : 'a list) : 'a list =
    List.mapPartial (fn (i, x) => if List.exists (fn (j, _) => j = i) fixed then NONE else SOME x)
                    (ListPair.zip (List.tabulate (List.length xs, fn i => i), xs))

  (* each local function made a function of the top level for a copy, by
     its name and what it captured (givenKey): the copy's own parameters
     are what it captured, which simplifying it changes *)
  val liftedFuns : (var * Ty.ty list option) StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Simplify.liftedFuns", liftedFuns)
  (* the most parameters a function made here may have (Target.maxArgs) *)
  val maxArgs = ref 0
  val () = CompilerState.cellRoot ("Simplify.maxArgs", maxArgs)
  (* the types of the variables bound in the expression a round simplifies,
     and the parameters of its function, worked out where a local function
     given asks for them, once a round *)
  val roundInput : exp ref = ref (Return (Atom Unit))
  val () = CompilerState.cellRoot ("Simplify.roundInput", roundInput)
  val roundParams : (var * Ty.ty) list ref = ref []
  val () = CompilerState.cellRoot ("Simplify.roundParams", roundParams)
  val roundTypes : scheme StampTable.table option ref = ref NONE
  val () = CompilerState.refRoot ("Simplify.roundTypes", roundTypes, Option.map StampTable.copy)
  fun typeOf (x : var) : scheme option =
    let
      val t =
        case !roundTypes of
          SOME t => t
        | NONE =>
            let
              val t = StampTable.table 256
              fun bind (y, s) = StampTable.insert (t, y, s)
              fun exp e =
                case e of
                  Let (y, s, _, b) => (bind (y, s); exp b)
                | Fun (fs, b) => (List.app (fn f => (bind (#name f, (#tyvars f, funTy f));
                                                     List.app (fn (y, u) => bind (y, ([], u))) (#params f);
                                                     exp (#body f))) fs;
                                  exp b)
                | Join (_, ps, jb, sc) => (List.app (fn (y, u) => bind (y, ([], u))) ps; exp jb; exp sc)
                | JoinRec (_, ps, jb, sc) => (List.app (fn (y, u) => bind (y, ([], u))) ps; exp jb; exp sc)
                | Jump _ => ()
                | If (_, a, b) => (exp a; exp b)
                | Handle (a, y, h) => (exp a; bind (y, ([], Ty.exn)); exp h)
                | Raise _ => ()
                | Return _ => ()
                | Mark (_, a) => exp a
                | Case (_, arms, d) => List.app exp (caseExps (arms, d))
            in
              List.app (fn (y, u) => bind (y, ([], u))) (!roundParams); exp (!roundInput); roundTypes := SOME t; t
            end
    in StampTable.find (t, x) end

  (* The tag x has where ts, the tags it is known not to have (TagNot),
     leave one, at a Case of it whose arms of tags other than ts's are of
     the tags live: a Case of it there is its arm of that tag, as in an arm
     of a Case of it. Its tags are the Case's arms' where it has no default
     (MidLint: they are every tag), else its datatype's, by its type as the
     round found its binder (typeOf: none for one a rewrite of this round
     made, which the next round sees); none where the type is no
     datatype's -- an exception, a type variable -- or one whose
     constructors' layouts an argument gives (Ty.isOpen, Ty.flatOf), which
     the shapes lint leaves out too. *)
  fun tagLeft (x : var, ts : tagSet, live : int list, d : exp option) : int option =
    case (d, live) of
      (NONE, [t]) => SOME t
    | (NONE, _) => NONE
    | (SOME _, _ :: _ :: _) => NONE
    | (SOME _, _) =>
        case typeOf x of
          SOME (_, t) =>
            (case Ty.view t of
               Ty.Con (stamp, _, _) =>
                 if isSome (Ty.flatOf stamp) orelse Ty.isOpen stamp then NONE
                 else
                   (case Ty.datatypeOf stamp of
                      SOME {cons, ...} =>
                        (* how many of its tags ts has, by its size where
                           they are all tags of the datatype; the one left
                           looked for only where there is one (big-adts) *)
                        let
                          val n = Vector.length cons
                          val {tags, size} = ts
                          val inside =
                            case (IntMap.firsti tags, IntMap.lastWhere (fn _ => true) tags) of
                              (SOME (lo, ()), SOME hi) =>
                                if lo >= 0 andalso hi < n then size
                                else IntMap.foldRange (fn (_, (), k) => k + 1) 0 (0, n) tags
                            | _ => 0
                          fun left tag = if tag >= n then NONE else if hasTag (ts, tag) then left (tag + 1) else SOME tag
                        in
                          if n - inside = 1 then left 0 else NONE
                        end
                    | NONE => NONE)
             | _ => NONE)
        | NONE => NONE
  (* how many copies and lifted functions deep the function being simplified
     is, of those made for local functions given: a copy whose body gives a
     local function of its own to another copy would go on for ever, where
     two functions give each other new ones *)
  val closureDepth : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.closureDepth", closureDepth, StampTable.copy)
  (* the local functions a copy made of a local function it gives on
     (makeCopy), which a copy for them is made for whatever the budget *)
  val wrapperFuns : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.wrapperFuns", wrapperFuns, StampTable.copy)
  val currentDepth = ref 0
  val () = CompilerState.cellRoot ("Simplify.currentDepth", currentDepth)
  val maxClosureDepth = 2
  (* The part `fspec` (ir-and-optimization M3, D13 B): a function that does
     not call itself is copied for the functions of the top level a call
     gives it, outside a copy too -- md5's XX, given F to H, whose call of
     its parameter is then a known call of each, put in place (E8: md5
     20.5% fewer instructions, the compiler 0.5%, in 3.4% more code). For
     the functions of the top level only: the local functions a call gives
     are left to the copies above, where the comment's cost was measured. *)
  val fspecOn = ref false
  val () = CompilerState.cellRoot ("Simplify.fspecOn", fspecOn)
  (* The functions that fspec copied, with the types, for the copy that a
     copy is made in, and for that copy, and so on, by the copy's name, and
     those of the function being simplified (a copy of specialisation made
     in a copy keeps the copy's): fspec makes no copy of a function among
     them at other types, since functions that call each other at growing
     types (polymorphic recursion, tests/ir/hs-nest2.mid) give each copy a
     call at types no copy was made for, for ever. At the same types the
     functions given are of the top level, which are finitely many. A call
     of a copy made already is one at any depth. *)
  val fspecChain : (var * string) list StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.fspecChain", fspecChain, StampTable.copy)
  val currentChain : (var * string) list ref = ref []
  val () = CompilerState.cellRoot ("Simplify.currentChain", currentChain)
  (* The variables free in f, by stamp: f's own name among them where it
     calls itself. *)
  fun freeVars (f : fundef) : var list =
    let
      val bound : unit StampTable.table = StampTable.table 32
      val free : unit IntMap.map ref = ref IntMap.empty
      fun bind x = StampTable.insert (bound, x, ())
      fun atom a = case a of Var (x, _) => if isSome (StampTable.find (bound, x)) then () else free := IntMap.insert (!free, x, ()) | _ => ()
      fun rhs r = appAtomsOfRhs atom r
      fun exp e =
        case e of
          Let (x, _, r, b) => (rhs r; bind x; exp b)
        | Fun (fs, b) => (List.app (fn g => bind (#name g)) fs;
                          List.app (fn g => (List.app (fn (x, _) => bind x) (#params g); exp (#body g))) fs; exp b)
        | Join (_, ps, jb, sc) => (List.app (fn (x, _) => bind x) ps; exp jb; exp sc)
        | JoinRec (_, ps, jb, sc) => (List.app (fn (x, _) => bind x) ps; exp jb; exp sc)
        | Jump (_, xs) => List.app atom xs
        | If (a, t, e) => (atom a; exp t; exp e)
        | Handle (a, x, h) => (exp a; bind x; exp h)
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => (atom a; List.app exp (caseExps (arms, d)))
    in
      List.app (fn (x, _) => bind x) (#params f); exp (#body f);
      IntMap.keys (!free)
    end

  (* Whether the parameter p, at place i of h's, is only called in e, or
     given to h's calls of itself at its place, or to a function that may
     be specialised on it in turn, at a static place of its, where a copy of
     that function may be made from the copy. *)
  fun onlyCalled (p : var, i : int, h : var, e : exp) : bool = calledOrPassed (true, p, i, h, e)
  (* where pass, the function given it may be copied for it in turn, and
     only calls it there: a copy that gives it on is then sure to be given
     a copy, and never makes a closure the call did not (makeCopy) *)
  and calledOrPassed (pass : bool, p : var, i : int, h : var, e : exp) : bool =
    let
      fun no a = case a of Var (x, _) => x <> p | _ => true
      val deeper = pass andalso !currentDepth + 1 < maxClosureDepth
      fun passed (g, k) =
        deeper andalso (case StampTable.find (!specialisable, g) of
                          SOME (gf, is, _) =>
                            List.exists (fn j => j = k) is
                            (* a copy keeps a parameter: one of all of them
                               fixed is not made *)
                            andalso List.length is < List.length (#params gf)
                            andalso calledOrPassed (false, #1 (List.nth (#params gf, k)), k, g, #body gf)
                        | NONE => false)
      fun indexed xs = ListPair.zip (List.tabulate (List.length xs, fn k => k), xs)
      fun rhs r =
        case r of
          App (Var (x, _), xs) => (x = p orelse true) andalso List.all no xs
        | App (Global (g, _), xs) =>
            if g = h then List.all (fn (k, a) => k = i orelse no a) (indexed xs)
            else List.all (fn (k, a) => no a orelse passed (g, k)) (indexed xs)
        | _ => allAtomsOfRhs no r
      fun exp e =
        case e of
          Let (_, _, r, b) => rhs r andalso exp b
        | Fun (fs, b) => List.all (fn g => exp (#body g)) fs andalso exp b
        | Join (_, _, jb, sc) => exp jb andalso exp sc
        | JoinRec (_, _, jb, sc) => exp jb andalso exp sc
        | Jump (_, xs) => List.all no xs
        | If (a, t, e) => no a andalso exp t andalso exp e
        | Handle (a, _, h) => exp a andalso exp h
        | Raise a => no a
        | Return r => rhs r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => no a andalso List.all exp (caseExps (arms, d))
    in exp e end

  (* Whether e names the variable x. *)
  fun namesVar (x : var, e : exp) : bool =
    let
      fun atom a = case a of Var (y, _) => y = x | _ => false
      fun go e =
        case e of
          Let (_, _, r, b) => existsAtomOfRhs atom r orelse go b
        | Fun (fs, b) => List.exists (fn f => go (#body f)) fs orelse go b
        | Join (_, _, body, s) => go body orelse go s
        | JoinRec (_, _, body, s) => go body orelse go s
        | Jump (_, xs) => List.exists atom xs
        | If (c, t, f) => atom c orelse go t orelse go f
        | Handle (a, _, h) => go a orelse go h
        | Raise a => atom a
        | Return r => existsAtomOfRhs atom r
        | Mark (_, a) => go a
        | Case (a, arms, d) => atom a orelse List.exists go (caseExps (arms, d))
    in go e end

  (* Whether every use of x in e takes a field of it. *)
  fun selectedOnly (x : var, e : exp) : bool =
    let
      fun no a = case a of Var (y, _) => y <> x | _ => true
      fun rhs r =
        case r of
          Select (_, Var _) => true
        | _ => allAtomsOfRhs no r
      fun exp e =
        case e of
          Let (_, _, r, b) => rhs r andalso exp b
        | Fun (fs, b) => List.all (fn g => exp (#body g)) fs andalso exp b
        | Join (_, _, jb, sc) => exp jb andalso exp sc
        | JoinRec (_, _, jb, sc) => exp jb andalso exp sc
        | Jump (_, xs) => List.all no xs
        | If (a, t, e) => no a andalso exp t andalso exp e
        | Handle (a, _, h) => exp a andalso exp h
        | Raise a => no a
        | Return r => rhs r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => no a andalso List.all exp (caseExps (arms, d))
    in exp e end

  (* A local function given to a function that is copied for it, as the
     copies' keys name it: with what it captures, in order, since a call of
     the copy gives those, and a later round may find it capturing others. *)
  fun givenKey (g : var, caps : (var * Ty.ty) list) : string =
    String.concatWith "," (List.map Int.toString (g :: List.map #1 caps))

  (* The local function f made a function of the top level (once for what it
     captures): that, then its parameter -- or, where that is a tuple it only
     takes apart, its fields, which a call then gives (the fields' types),
     where those are no more parameters than a function may have. *)
  fun liftedOf (f as {name, params, result, body, ...} : fundef, caps : (var * Ty.ty) list) : var * Ty.ty list option =
    case StringMap.find (!liftedFuns, givenKey (name, caps)) of
      SOME l => l
    | NONE =>
        let
          val g = freshStamp ()
          val caps' = List.map (fn (x, t) => (x, freshStamp (), t)) caps
          val flat =
            case params of
              [(p, t)] =>
                (* a polymorphic field a parameter of its forall's type
                   (rank-N types) *)
                (case Ty.view t of
                   Ty.Tuple (ts as _ :: _ :: _) =>
                     if List.length caps + List.length ts <= !maxArgs andalso selectedOnly (p, body) then SOME (p, ts) else NONE
                 | _ => NONE)
            | _ => NONE
          val ps' =
            case flat of
              SOME (_, ts) => List.map (fn t => (~1, freshStamp (), t)) ts
            | NONE => List.map (fn (x, t) => (x, freshStamp (), t)) params
          val s0 = List.foldl (fn ((x, y, _), m) => if x < 0 then m else IntMap.insert (m, x, y)) IntMap.empty (caps' @ ps')
          val params' = List.map (fn (_, y, t) => (y, t)) (caps' @ ps')
          val body' = copyWith (s0, body)
          val body' =
            case flat of
              SOME (p, _) =>
                mapSteps (fn r as Select (i, Var (y, _)) => if y = p then Atom (Var (#2 (List.nth (ps', i)), [])) else r
                         | r => r) body'
            | NONE => body'
          val f' = {name = g, label = SOME (nameOf f), place = #place f, tyvars = [], params = params', result = result, body = body'}
          val l = (g, Option.map #2 flat)
        in
          liftedFuns := StringMap.insert (!liftedFuns, givenKey (name, caps), l);
          StampTable.insert (!closureDepth, g, !currentDepth + 1);
          (* given to a copy as it is, where it captured nothing *)
          StampTable.insert (!globalFuns, g, List.length params');
          pendingCopies := f' :: !pendingCopies;
          l
        end

  (* f's copy named h', at the types ts, with the static parameters fixed
     given those atoms, and its calls of itself calls of the copy. *)
  fun makeCopy (f as {name, label, place, tyvars, params, result, body} : fundef, h' : var, ts : Ty.ty list,
                fixed : (int * fix) list) : fundef =
    let
      val inst = ListPair.foldl (fn (a, t, s) => IntMap.insert (s, a, t)) IntMap.empty (tyvars, ts)
      val kept = List.map (fn (x, t) => (x, freshStamp (), Ty.subst inst t)) (dropFixed (fixed, params))
      (* what each local function given captured, the copy's parameters
         after its own *)
      val extra =
        List.map (fn (i, FixClosure (g, caps, flat)) => (i, g, List.map (fn (_, t) => (freshStamp (), t)) caps, flat)
                   | (i, FixAtom _) => (i, ~1, [], NONE)) fixed
      val extraParams = List.concat (List.map #3 extra)
      val extraArgs = List.map (fn (y, _) => Var (y, [])) extraParams
      val renamed = List.foldl (fn ((x, y, _), m) => IntMap.insert (m, x, y)) IntMap.empty kept
      val body = copyAt (renamed, inst, body)
      val body = List.foldl (fn ((i, FixAtom a), e) => substVar (#1 (List.nth (params, i)), a) e | (_, e) => e) body fixed
      (* a call of a local function given: of the function of the top level
         made of it, given what it captured *)
      fun closureOf p =
        List.find (fn (i, g, _, _) => g >= 0 andalso #1 (List.nth (params, i)) = p) extra
      (* a call of a local function given, and the steps that take apart
         its argument, where its function takes the fields *)
      fun call (r, k : rhs -> exp) =
        case r of
          App (Global (g, ts'), args) =>
            k (if g = name andalso ListPair.allEq Ty.equal (ts', ts)
               then App (Global (h', []), dropFixed (fixed, args) @ extraArgs) else r)
        | App (Var (p, _), args) =>
            (case closureOf p of
               SOME (_, g, ys, NONE) => k (App (Global (g, []), List.map (fn (y, _) => Var (y, [])) ys @ args))
             | SOME (_, g, ys, SOME ts) =>
                 let
                   val a = hd args
                   val zs = List.map (fn t => (freshStamp (), t)) ts
                   val call = App (Global (g, []), List.map (fn (y, _) => Var (y, [])) ys @ List.map (fn (z, _) => Var (z, [])) zs)
                 in
                   #2 (List.foldr (fn ((z, t), (i, e)) => (i - 1, Let (z, ([], t), Select (i, a), e)))
                                  (List.length zs - 1, k call) zs)
                 end
             | NONE => k r)
        | _ => k r
      fun exp e =
        case e of
          Let (x, sc, r, b) => call (r, fn r' => Let (x, sc, r', exp b))
        | Fun (fs, b) =>
            Fun (List.map (fn f => withBody (f, exp (#body f))) fs, exp b)
        | Join (j, ps, jb, sc) => Join (j, ps, exp jb, exp sc)
        | JoinRec (j, ps, jb, sc) => JoinRec (j, ps, exp jb, exp sc)
        | If (a, t, e) => If (a, exp t, exp e)
        | Handle (a, x, h) => Handle (exp a, x, exp h)
        | Return r => call (r, Return)
        | Mark (sp, a) => Mark (sp, exp a)
        | Case (a, arms, d) => let val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
        | Jump _ => e
        | Raise _ => e
      val body = exp body
      (* a local function given that the copy gives on, to a function
         that may be specialised on it in turn (onlyCalled): a local
         function again, which calls the function of the top level made of
         the one given -- where nothing gives it on, none, so that the
         copy's calls are those simplifying leaves (copiesOnce, below) *)
      val wrappers =
        List.mapPartial (fn (i, g, _, _) =>
                           if g < 0 orelse not (namesVar (#1 (List.nth (params, i)), body)) then NONE
                           else
                             let val (p, t) = List.nth (params, i)
                             in
                               case Ty.view (Ty.subst inst t) of
                                 Ty.Arrow (a, b) =>
                                   let val z = freshStamp () val w = freshStamp ()
                                   in
                                     StampTable.insert (!wrapperFuns, w, ());
                                     SOME (p, {name = w, label = NONE, place = place, tyvars = [], params = [(z, a)], result = b,
                                               body = call (App (Var (p, []), [Var (z, [])]), Return)})
                                   end
                               | _ => NONE
                             end) extra
    in
      (* named as f, for traces *)
      {name = h', label = if null kept then NONE else SOME (nameOf f), place = place, tyvars = [],
       params = List.map (fn (_, y, t) => (y, t)) kept @ extraParams, result = Ty.subst inst result,
       body = List.foldl (fn ((p, w), e) => Fun ([w], substVar (p, Var (#name w, [])) e)) body wrappers}
    end

  (* A call of a function that may be specialised, where it gives functions
     of the top level for some of the static parameters: a call of the copy
     for those. *)
  fun specialised (r : rhs) : rhs =
    case r of
      App (Global (h, ts), args) =>
        (case StampTable.find (!specialisable, h) of
           NONE => r
         | SOME (_, _, false) =>
             if !currentDepth > 0 then specialisedOn true r else if !fspecOn then specialisedOn false r else r
         | SOME _ => specialisedOn true r)
    | _ => r
  (* where closures, the local functions given too *)
  and specialisedOn (closures : bool) (r : rhs) : rhs =
    case r of
      App (Global (h, ts), args) =>
        (case StampTable.find (!specialisable, h) of
           NONE => r
         | SOME (f, is, _) =>
             let
               (* a local function given: one alone in its group, of
                  closed types, whose code names no type variable of what is
                  around it, which captures only variables of closed types,
                  where the copy only calls it *)
               fun closure (i, g) =
                 case (if closures andalso !currentDepth < maxClosureDepth then StampTable.find (!localFuns, g) else NONE) of
                   NONE => NONE
                 | SOME lf =>
                     let
                       val fvs = freeVars lf
                       val caps = List.map (fn x => (x, typeOf x)) fvs
                     in
                       if not (List.exists (fn x => x = g) fvs)
                          andalso List.length caps + List.length (#params lf) <= !maxArgs
                          andalso List.all (fn (_, SOME ([], t)) => closedTy t | _ => false) caps
                          andalso closedTy (funTy lf)
                          andalso onlyCalled (#1 (List.nth (#params f, i)), i, h, #body f)
                          andalso not (openTypes (Funs [lf]))
                       then SOME (lf, List.map (fn (x, SOME (_, t)) => (x, t) | (x, NONE) => (x, Ty.unit)) caps)
                       else NONE
                     end
               val fixed =
                 List.mapPartial (fn i => case List.nth (args, i) of
                                            a as Global (g, ts') =>
                                              if StampTable.find (!globalFuns, g) = SOME 1 andalso List.all closedTy ts'
                                              then SOME (i, a, NONE) else NONE
                                          | a as Var (g, []) =>
                                              (case closure (i, g) of
                                                 SOME c => SOME (i, a, SOME c)
                                               | NONE => NONE)
                                          | _ => NONE) is
             in
               if null fixed orelse List.length args <> List.length (#params f)
                  orelse List.length fixed = List.length args orelse not (List.all closedTy ts)
                  orelse List.foldl (fn ((_, _, SOME (_, caps)), n) => n + List.length caps | (_, n) => n)
                                    (List.length args - List.length fixed) fixed > !maxArgs
                  orelse not (spend ())
               then r
               else
                 let
                   fun given (i, Global (g, ts'), _) =
                         Int.toString i ^ ":" ^ Int.toString g ^ "[" ^ String.concatWith "," (List.map tyKey ts') ^ "]"
                     | given (i, Var (g, _), SOME (_, caps)) = Int.toString i ^ ":L" ^ givenKey (g, caps)
                     | given _ = ""
                   val tysKey = String.concatWith ";" (List.map tyKey ts)
                   val key = String.concatWith ";" (Int.toString h :: List.map tyKey ts @ List.map given fixed)
                   fun fixes () =
                     List.map (fn (i, a, NONE) => (i, FixAtom a)
                                | (i, _, SOME (lf, caps)) =>
                                    let val (g, flat) = liftedOf (lf, caps) in (i, FixClosure (g, caps, flat)) end) fixed
                   val capArgs =
                     List.concat (List.map (fn (_, _, SOME (_, caps)) => List.map (fn (x, _) => Var (x, [])) caps
                                             | _ => []) fixed)
                   val closures = List.exists (fn (_, _, c) => isSome c) fixed
                   val h' =
                     case StringMap.find (!copies, key) of
                       SOME h' => SOME h'
                     | NONE =>
                         (* a copy for local functions grows the definition,
                            as inlining does: within its budget *)
                         if closures andalso !budget < size (#body f)
                            andalso not (List.all (fn (_, _, SOME (lf, _)) => isSome (StampTable.find (!wrapperFuns, #name lf))
                                                    | _ => true) fixed)
                         then NONE
                         else if not closures andalso List.exists (fn (g, k) => g = h andalso k <> tysKey) (!currentChain) then NONE
                         else
                           let val h' = freshStamp ()
                           in
                             if closures
                             then (StampTable.insert (!closureDepth, h', !currentDepth + 1); budget := !budget - size (#body f))
                             else ();
                             (case if closures then !currentChain else (h, tysKey) :: !currentChain of
                                [] => ()
                              | c => StampTable.insert (!fspecChain, h', c));
                             copies := StringMap.insert (!copies, key, h');
                             pendingCopies := makeCopy (f, h', ts, fixes ()) :: !pendingCopies;
                             SOME h'
                           end
                 in
                   case h' of
                     SOME h' => App (Global (h', []), dropFixed (List.map (fn (i, _, c) => (i, c)) fixed, args) @ capArgs)
                   | NONE => r
                 end
             end)
    | _ => r

  (* Whether g, called once and too big to be put at any call, is left a
     function where args call it, for a copy of it to be made for what it is
     given (specialised, the part fspec): where the call gives it, at a
     static place of its, a parameter of function type of the function being
     simplified, a polymorphic one (leaving; fundef, in program). That one
     is copied at types with no variable only, so that a call of it from
     another polymorphic function is not; but small, once simplified, it is
     put there, and g, called from there, is copied for the function given.
     With g put in it, it is neither, and that function is called through a
     closure (MLton's tensor, whose map2 gives the operation on to its
     arrays' map2: Real.+ and Real.* 32,000 times each). left says that one
     was left: where the function comes out too big to be put anywhere,
     fundef puts it in after all. *)
  val leaving = ref false
  val () = CompilerState.cellRoot ("Simplify.leaving", leaving)
  val left = ref false
  val () = CompilerState.cellRoot ("Simplify.left", left)
  fun leftToCopies (g : var, args : atom list) : bool =
    !leaving andalso not (isSome (StampTable.find (!inlinable, g))) andalso
    (case onceOf g of
       NONE => false
     | SOME f =>
         let
           fun given a =
             case a of
               Var (x, []) =>
                 List.exists (fn (y, t) => y = x andalso (case Ty.view t of Ty.Arrow _ => true | _ => false)) (!roundParams)
             | _ => false
         in
           List.exists given args andalso List.length args = List.length (#params f) andalso
           sizeAtMost (#body f, !specialiseSize) andalso
           List.exists (fn i => given (List.nth (args, i))) (staticParams f) andalso
           (left := true; true)
         end)

  (* The function a call calls, where it may be put in the call's place: one
     of the top level, but where it is left to copies, or a local one
     registered as small (keepFun). *)
  fun calleeOf (f : atom, args : atom list) : (var * Ty.ty list) option =
    case f of
      Global (g, ts) => if leftToCopies (g, args) then NONE else SOME (g, ts)
    | Var (g, ts) => if isSome (StampTable.find (!inlinable, g)) then SOME (g, ts) else NONE
    | _ => NONE

  (* ---- known exceptions at a handler (ir-and-optimization M7, D6 A) ---- *)

  (* What an exception constructor is known to be: one a NewExn made, in a
     variable or a global, which no other constructor is; or the builtin of
     a number (BuiltinExn), the same wherever it is made. *)
  datatype exnName = NewVar of var | NewGlobal of var | Builtin of int

  (* The globals of the program that a NewExn or a BuiltinExn makes, by
     their stamps: in a unit, those of the unit, since those of the units
     before it are not known. *)
  val exnGlobals : exnName StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Simplify.exnGlobals", exnGlobals, StampTable.copy)

  fun exnGlobalsOf (p : program) : exnName StampTable.table =
    let
      val t = StampTable.table 64
      fun made (g, e) =
        case e of
          Mark (_, e) => made (g, e)
        | Return (NewExn _) => StampTable.insert (t, g, NewGlobal g)
        | Return (BuiltinExn k) => StampTable.insert (t, g, Builtin k)
        | _ => ()
    in
      List.app (fn Val (g, _, e) => made (g, e) | _ => ()) p;
      t
    end

  (* Whether two exception constructors, each with what it is known to be,
     are the same: the same atom is, two builtins are where their numbers
     are, and else two that are known are not; NONE where that is not
     known. *)
  fun sameExn ((a, na) : atom * exnName option, (b, nb) : atom * exnName option) : bool option =
    let
      val same =
        case (a, b) of
          (Var (x, []), Var (y, [])) => x = y
        | (Global (x, []), Global (y, [])) => x = y
        | _ => false
    in
      if same then SOME true
      else
        case (na, nb) of
          (SOME (Builtin i), SOME (Builtin k)) => SOME (i = k)
        | (SOME _, SOME _) => SOME false
        | _ => NONE
    end

  (* A jump to j that is no longer there, out of the census. *)
  fun unjump (c : census, j : label) : unit =
    case StampTable.find (#labels c, j) of
      SOME n => StampTable.insert (#labels c, j, Int.max (n - 1, 0))
    | NONE => ()

  (* Whether e names an atom p holds of, or jumps to a label l holds of,
     in the functions made in it too. *)
  fun mentions (p : atom -> bool, l : label -> bool) (e : exp) : bool =
    let
      fun go e =
        case e of
          Let (_, _, r, b) => existsAtomOfRhs p r orelse go b
        | Fun (fs, b) => List.exists (fn (f : fundef) => go (#body f)) fs orelse go b
        | Join (_, _, jb, sc) => go jb orelse go sc
        | JoinRec (_, _, jb, sc) => go jb orelse go sc
        | Jump (k, xs) => l k orelse List.exists p xs
        | If (a, t, f) => p a orelse go t orelse go f
        | Handle (a, _, h) => go a orelse go h
        | Raise a => p a
        | Return r => existsAtomOfRhs p r
        | Mark (_, a) => go a
        | Case (a, arms, d) => p a orelse List.exists go (caseExps (arms, d))
    in go e end

  (* A join point of one parameter, an exception -- a handler's, which the
     Handle rule makes (simp) -- where a jump gives it an exception made in
     the function (MkExn) whose constructor decides the tests its body
     starts with: the jump goes to the arm they reach, with the payload for
     what the arm takes of the exception (ExnArg), so that the exception is
     not made -- what made it goes, where nothing else uses it -- nor its
     constructor tested. The tests are the exception's constructor (ExnCon)
     compared (ptr_eq) with one sameExn tells it from or not, and the
     result tested (If), among the builtins compared with (BuiltinExn),
     marks and the scopes of join points; the arm is what follows, past the
     payloads taken, and names neither the exception nor what the tests
     bind. It becomes a join point beside this one, which the body jumps to
     in its place. An arm that is a jump or a return of an atom, which
     cannot raise in the region the jump is in, is put at each jump
     instead, and may name the exception, the one the jump gives: a jump to
     an outer handler's join point, which may then decide it in turn. One
     rewrite for a constructor, the jumps of every one the same as it, with
     a payload of the type the arm takes; what it makes is counted in the
     census and what it drops taken out, so that the census stays as exact
     as it was. *)
  fun knownExn (c : census, env : env, j : label, ps : (var * Ty.ty) list, jbody : exp, scope : exp) : exp option =
    case ps of
      [(x, t)] =>
        if not (Ty.equal (t, Ty.exn)) then NONE
        else
          let
            (* in scope: the exceptions and the constructors made, and what
               each jump to j gives, in order *)
            val made : (atom * atom) StampTable.table = StampTable.table 16
            val names : exnName StampTable.table = StampTable.table 16
            val given = ref []
            fun collect e =
              case e of
                Let (v, _, MkExn (k, p), b) => (StampTable.insert (made, v, (k, p)); collect b)
              | Let (v, _, NewExn _, b) => (StampTable.insert (names, v, NewVar v); collect b)
              | Let (v, _, BuiltinExn n, b) => (StampTable.insert (names, v, Builtin n); collect b)
              | Let (_, _, _, b) => collect b
              | Fun (_, b) => collect b
              | Join (_, _, jb, sc) => (collect jb; collect sc)
              | JoinRec (_, _, jb, sc) => (collect jb; collect sc)
              | If (_, th, el) => (collect th; collect el)
              | Handle (a, _, h) => (collect a; collect h)
              | Mark (_, a) => collect a
              | Case (_, arms, d) => List.app collect (caseExps (arms, d))
              | Jump (j', [a]) => if j' = j then given := a :: !given else ()
              | Jump _ => ()
              | Raise _ => ()
              | Return _ => ()
            val () = collect scope
            (* the exception a jump gives, where it was made: its variable,
               constructor and payload *)
            fun madeOf a =
              case substAtom (env, a) of
                Var (v, []) =>
                  (case StampTable.find (made, v) of
                     SOME (k, p) => SOME (v, substAtom (env, k), substAtom (env, p))
                   | NONE =>
                       case StampTable.find (#known env, v) of
                         SOME (Made (MkExn (k, p))) => SOME (v, k, p)
                       | _ => NONE)
              | _ => NONE
            fun nameOf a =
              case a of
                Var (v, []) =>
                  (case StampTable.find (names, v) of
                     SOME n => SOME n
                   | NONE =>
                       case StampTable.find (#known env, v) of
                         SOME (Made (NewExn _)) => SOME (NewVar v)
                       | SOME (Made (BuiltinExn n)) => SOME (Builtin n)
                       | _ => NONE)
              | Global (g, []) => StampTable.find (!exnGlobals, g)
              | _ => NONE
            fun same (a, b) =
              let val (a, b) = (substAtom (env, a), substAtom (env, b))
              in sameExn ((a, nameOf a), (b, nameOf b)) end
            (* where the constructor k takes jbody: what makes jbody of
               what is put in the arm's place, the payloads the arm takes
               (each its variable, its type and the type it is taken at),
               the arm, and the position it is at; NONE where a test is not
               decided or the arm names what the tests bind *)
            fun armOf k =
              let
                exception Undecided
                val bound : unit StampTable.table = StampTable.table 8
                val cons : unit StampTable.table = StampTable.table 4
                val tests : bool StampTable.table = StampTable.table 4
                val labels : unit StampTable.table = StampTable.table 4
                fun isCon (Var (v, [])) = isSome (StampTable.find (cons, v))
                  | isCon _ = false
                fun walk (e, put, pos) =
                  case e of
                    Mark (sp, a) => walk (a, fn a => put (Mark (sp, a)), SOME sp)
                  | Let (v, s as ([], _), r, b) =>
                      let
                        fun test () = (StampTable.insert (bound, v, ()); walk (b, fn b => put (Let (v, s, r, b)), pos))
                      in
                        case r of
                          ExnCon (Var (y, [])) => if y = x then (StampTable.insert (cons, v, ()); test ()) else arm (e, put, pos)
                        | BuiltinExn n => (StampTable.insert (names, v, Builtin n); test ())
                        | Prim ("ptr_eq", _, [a1, a2]) =>
                            if isCon a1 orelse isCon a2 then
                              (case same (k, if isCon a1 then a2 else a1) of
                                 SOME is => (StampTable.insert (tests, v, is); test ())
                               | NONE => raise Undecided)
                            else arm (e, put, pos)
                        | _ => arm (e, put, pos)
                      end
                  | If (a as Var (v, []), th, el) =>
                      (case StampTable.find (tests, v) of
                         SOME true => walk (th, fn th => put (If (a, th, el)), pos)
                       | SOME false => walk (el, fn el => put (If (a, th, el)), pos)
                       | NONE => arm (e, put, pos))
                  | Join (l, qs, lb, sc) =>
                      (StampTable.insert (labels, l, ()); walk (sc, fn sc => put (Join (l, qs, lb, sc)), pos))
                  | _ => arm (e, put, pos)
                and arm (e, put, pos) =
                  let
                    fun taken (e, ys) =
                      case e of
                        Let (y, ([], t), ExnArg (t', Var (x', [])), b) =>
                          if x' = x then taken (b, (y, t, t') :: ys) else (List.rev ys, e)
                      | _ => (List.rev ys, e)
                    val (ys, body) = taken (e, [])
                    (* a jump or a return of an atom, which may name the
                       exception: the one the jump gives *)
                    val small = case body of Jump _ => true | Return (Atom _) => true | _ => false
                    fun named (Var (v, _)) = (v = x andalso not small) orelse isSome (StampTable.find (bound, v))
                      | named _ = false
                  in
                    if mentions (named, fn l => isSome (StampTable.find (labels, l))) body then NONE
                    else SOME (put, ys, body, pos, small)
                  end
              in
                walk (jbody, fn e => e, NONE) handle Undecided => NONE
              end
            (* a payload of the type the arm takes it at, where its type
               is known (typeOf: the binders the round started with) --
               as it is where its constructor is the one the tests found,
               but not taken on trust, nor from the constructor's argument
               (Ty.exnArgOf), which knows a copy's only where a lint will
               look, and so would make other bytes there *)
            fun typeOfAtom a =
              case a of
                Const (_, t) => SOME t
              | Con0 (_, t) => SOME t
              | Unit => SOME Ty.unit
              | Var (v, []) => (case typeOf v of SOME ([], t) => SOME t | _ => NONE)
              | _ => NONE
            fun typed (p, ys) =
              null ys orelse
              (case typeOfAtom p of
                 SOME u => List.all (fn (_, t, _) => Ty.equal (u, t)) ys
               | NONE => false)
            fun first [] = NONE
              | first (a :: rest) =
                  case madeOf a of
                    SOME (_, k, p) =>
                      (case armOf k of
                         SOME (arm as (_, ys, _, _, _)) => if typed (p, ys) then SOME (k, arm) else first rest
                       | NONE => first rest)
                  | NONE => first rest
          in
            case first (List.rev (!given)) of
              NONE => NONE
            | SOME (k, (put, ys, body, pos, small)) =>
                if not (spend ()) then NONE
                else
                  let
                    (* a jump that goes: of an exception made with a
                       constructor the same as k, its payload *)
                    fun takes a =
                      case madeOf a of
                        SOME (_, k', p) => if same (k, k') = SOME true andalso typed (p, ys) then SOME p else NONE
                      | NONE => NONE
                    val ja = freshStamp ()
                    fun goes (a, p) =
                      if small then List.foldl (fn ((y, _, _), e) => substVar (y, p) e) (substVar (x, a) body) ys
                      else Jump (ja, List.map (fn _ => p) ys)
                    fun redirect e =
                      case e of
                        Jump (j', [a]) =>
                          if j' <> j then e
                          else
                            (case takes a of
                               SOME p => let val e' = goes (a, p) in uncount (c, [a]); unjump (c, j); censusInto (c, e'); e' end
                             | NONE => e)
                      | Let (y, s, r, b) => Let (y, s, r, redirect b)
                      | Fun (fs, b) => Fun (fs, redirect b)
                      | Join (l, qs, lb, sc) => Join (l, qs, redirect lb, redirect sc)
                      | JoinRec (l, qs, lb, sc) => JoinRec (l, qs, redirect lb, redirect sc)
                      | If (a, th, el) => If (a, redirect th, redirect el)
                      | Handle (a, y, h) => Handle (redirect a, y, redirect h)
                      | Mark (sp, a) => Mark (sp, redirect a)
                      | Case (a, arms, d) => let val (arms, d) = mapCase redirect (arms, d) in Case (a, arms, d) end
                      | Jump _ => e
                      | Raise _ => e
                      | Return _ => e
                    val scope = redirect scope
                  in
                    if small then SOME (Join (j, ps, jbody, scope))
                    else
                      let
                        val zs = List.map (fn (_, t, t') => (freshStamp (), t, t')) ys
                        val jump = Jump (ja, List.map (fn (z, _, _) => Var (z, [])) zs)
                        val () = censusInto (c, jump)
                        val taken = List.foldr (fn ((z, t, t'), e) => Let (z, ([], t), ExnArg (t', Var (x, [])), e)) jump zs
                        val arm = case pos of SOME sp => Mark (sp, body) | NONE => body
                      in
                        SOME (Join (ja, List.map (fn (y, t, _) => (y, t)) ys, arm, Join (j, ps, put taken, scope)))
                      end
                  end
          end
    | _ => NONE

  (* ---- chains of ^ (ir-and-optimization M6, D19 A) ---- *)

  (* whether they are joined: the part concat *)
  val joining = ref false
  val () = CompilerState.cellRoot ("Simplify.joining", joining)

  (* where a raise shows in a trace: the place, and the frames it was
     inlined from *)
  fun samePlace (((a, fs), (b, gs)) : pos * pos) : bool =
    #start a = #start b andalso #file a = #file b andalso
    ListPair.allEq (fn (f : frame, g : frame) =>
                      #name f = #name g andalso
                      (case (#site f, #site g) of
                         (SOME a, SOME b) => #start a = #start b andalso #file a = #file b
                       | (NONE, NONE) => true
                       | _ => false)) (fs, gs)

  (* The code e after x, the concatenation at p of the strings xs, which
     one step uses and nothing else: where that is the step after it, and a
     concatenation too, and at the same place -- `a ^ b` begins where
     `a ^ b ^ c` does -- the strings of both joined by it, and so on up the
     chain, three by string_concat3, four by string_concat4 and more four
     at a time; NONE where it is not. The concatenations before the last
     are not made, and where one would have raised Size, for want of room
     for a part of the string, the last does, for want of room for all of
     it, with the same trace. A call or a primitive that stands between two
     ^ stands between them still, and the ^ after it is at its place, not
     at theirs. (Chains joined at any place, past steps with no effect,
     saved the compiler's run no more; and a String.concat of a list in a
     chain's place half as much, for 1.2% of its compile, the cells'
     steps.) *)
  fun chain (c : census, env : env, x : var, xs : atom list, p : pos, e : exp) : exp option =
    let
      val string2 = Ty.arrow (Ty.tuple [Ty.string, Ty.string], Ty.string)
      val string3 = Ty.arrow (Ty.tuple [Ty.string, Ty.string, Ty.string], Ty.string)
      val string4 = Ty.arrow (Ty.tuple [Ty.string, Ty.string, Ty.string, Ty.string], Ty.string)
      (* the last of the chain: the strings joined four at a time, from the
         left *)
      fun joined (xs, k : rhs -> exp) : exp =
        case xs of
          [a, b] => k (Prim ("string_concat", string2, xs))
        | [a, b, d] => k (Prim ("string_concat3", string3, xs))
        | [a, b, d, f] => k (Prim ("string_concat4", string4, xs))
        | a :: b :: d :: f :: rest =>
            let val y = freshStamp ()
            in
              StampTable.insert (#vars c, y, 1);
              Let (y, ([], Ty.string), Prim ("string_concat4", string4, [a, b, d, f]), joined (Var (y, []) :: rest, k))
            end
        | _ => bug "a chain of one string"
      (* x is the variable of the concatenation so far, xs its strings, and
         here the place of e *)
      fun after (x, xs, here, e) : exp option =
        case e of
          Mark (p', e) => Option.map (fn e => Mark (p', e)) (after (x, xs, p', e))
        | Let (y, s as (tvs, _), r, rest) =>
            (case (substRhs (env, r), tvs) of
               (Atom a, _) =>
                 (* another name of x, or of something else *)
                 if not (among (x, [a])) then Option.map (fn e => Let (y, s, r, e)) (after (x, xs, here, rest))
                 else if null tvs andalso uses (c, y) = 1 then after (y, xs, here, rest)
                 else NONE
             | (Prim ("string_concat", _, ys), []) =>
                 if not (among (x, ys)) orelse not (samePlace (p, here)) then NONE
                 else
                   let val xs = together (x, xs, ys)
                   in
                     case (if uses (c, y) = 1 then after (y, xs, here, rest) else NONE) of
                       SOME e => SOME e
                     | NONE => if spend () then SOME (joined (xs, fn r => Let (y, s, r, rest))) else NONE
                   end
             | _ => NONE)
        | Return r =>
            (case substRhs (env, r) of
               Prim ("string_concat", _, ys) =>
                 if among (x, ys) andalso samePlace (p, here) andalso spend () then SOME (joined (together (x, xs, ys), Return))
                 else NONE
             | _ => NONE)
        | _ => NONE
      and among (x, ys) = List.exists (fn Var (z, _) => z = x | _ => false) ys
      and together (x, xs, ys) = List.concat (List.map (fn a as Var (z, _) => if z = x then xs else [a] | a => [a]) ys)
    in after (x, xs, p, e) end

  (* chain, for a step of x that is a concatenation, at the place here *)
  fun chained (c : census, env : env, x : var, tvs : int list, r : rhs, body : exp) : exp option =
    case (r, tvs) of
      (Prim ("string_concat", _, xs), []) => if !joining andalso uses (c, x) = 1 then chain (c, env, x, xs, !here, body) else NONE
    | _ => NONE

  (* A round: e simplified in env, with the census taken before. *)
  fun simp (c : census, env : env, e : exp) : exp =
    case e of
      Let (x, s as (tvs, t), r, body) =>
        let val r = known (env, substRhs (env, r))
        in
          case chained (c, env, x, tvs, r, body) of
            SOME e => simp (c, env, e)
          | NONE =>
              let val r = specialised r
              in
                case (r, tvs) of
                  (App (f, args), []) =>
                    (case calleeOf (f, args) of
                       SOME (g, ts) =>
                         (* a call of a small function: its body, whose results go
                            to a join point for what follows, which is where the
                            call was *)
                         let
                           val j = freshStamp ()
                           val site = !here
                           fun give (Atom a) = Jump (j, [a])
                             | give r = let val v = freshStamp () in Let (v, ([], t), r, Jump (j, [Var (v, [])])) end
                         in
                           case inlined (g, ts, args, SOME give) of
                             SOME b => (uncount (c, f :: args); censusInto (c, b);
                                        simp (c, env, Join (j, [(x, t)], Mark (site, body), b)))
                           | NONE => letStep (c, env, x, s, r, body)
                         end
                     | NONE => letStep (c, env, x, s, r, body))
                | _ => letStep (c, env, x, s, r, body)
              end
        end
    | Fun (fs, body) =>
        if List.all (fn f => uses (c, #name f) = 0) fs andalso spend () then simp (c, env, body)
        else
          (case (fs, etaOf fs, callOnce (c, fs, body)) of
             ([f], SOME a, _) =>
               if spend () then (StampTable.insert (#subst env, #name f, substAtom (env, a)); simp (c, env, body))
               else keepFun (c, env, fs, body)
           | ([f], NONE, true) =>
               (case inlineCall (c, env, f, body) of
                  SOME e => simp (if !(#exact c) then c else census e, env, e)
                | NONE => keepFun (c, env, fs, body))
           | _ => keepFun (c, env, fs, body))
    | Join (j, ps, jbody, scope) =>
        (case knownBool (c, j, ps, jbody, scope) of
           SOME e => simp (c, env, e)
         | NONE =>
             case knownCon (c, j, ps, jbody, scope) of
               SOME e => simp (c, env, e)
             | NONE =>
                 case flattenJoin (c, j, ps, jbody, scope) of
                   SOME e => simp (c, env, e)
                 | NONE =>
                     case (ps, jbody) of
                       ([(p, _)], Return (Atom (Var (p', [])))) =>
                         if p = p' andalso spend () then
                           (* a join point that only returns its parameter:
                              each jump to it a return of what it gives *)
                           let
                             fun redirect e =
                               case e of
                                 Jump (j', [a]) => if j' = j then Return (Atom a) else e
                               | Let (y, s, r, b) => Let (y, s, r, redirect b)
                               | Fun (fs, b) => Fun (fs, redirect b)
                               | Join (k, qs, kb, sc) => Join (k, qs, redirect kb, redirect sc)
                               | JoinRec (k, qs, kb, sc) => JoinRec (k, qs, redirect kb, redirect sc)
                               | If (a, t, f) => If (a, redirect t, redirect f)
                               | Handle (a, y, h) => Handle (redirect a, y, redirect h)
                               | Mark (sp, a) => Mark (sp, redirect a)
                               | Case (a, arms, d) => let val (arms, d) = mapCase redirect (arms, d) in Case (a, arms, d) end
                               | Jump _ => e
                               | Raise _ => e
                               | Return _ => e
                           in simp (c, env, redirect scope) end
                         else simpJoin (c, env, j, ps, jbody, scope)
                     | _ => simpJoin (c, env, j, ps, jbody, scope))
    (* a loop (mid-proposals M4), conservatively: one its scope never
       jumps to goes, one its body never jumps to is a join point, and else
       its body and scope are simplified as they are -- its body is put at
       no jump, its parameters are not flattened, and simpJoin, which puts
       a join point jumped to once where the jump is, never takes it *)
    | JoinRec (j, ps, jbody, scope) =>
        if not (jumpsTo (j, scope)) andalso spend () then simp (c, env, scope)
        else if not (jumpsTo (j, jbody)) andalso spend () then simp (c, env, Join (j, ps, jbody, scope))
        else
          let
            val m = Cse.after [jbody, scope]
            val jbody' = simp (c, env, jbody)
          in
            Cse.leave m; JoinRec (j, ps, jbody', simp (c, env, scope))
          end
    | Jump (j, xs) => Jump (j, List.map (fn a => substAtom (env, a)) xs)
    | If (cond, t, f) =>
        (case substAtom (env, cond) of
           Con0 (1, _) => if spend () then simp (c, env, t) else If (Con0 (1, Ty.bool), simp (c, env, t), simp (c, env, f))
         | Con0 (0, _) => if spend () then simp (c, env, f) else If (Con0 (0, Ty.bool), simp (c, env, t), simp (c, env, f))
         | a => If (a, simp (c, env, t), simp (c, env, f)))
    (* a value whose tag is known -- a nullary constructor, one made in the
       function, a variable in an arm of a Case of it, or in defaults of
       Cases of it whose arms leave it one tag (tagLeft) -- goes to its
       arm, or to the default; an arm of a tag the variable has not -- in
       the default of a Case of it with an arm of that tag -- goes, and a
       Case left with no arm is its default. A Case with no default keeps
       every arm, those not reached too: it has an arm of every tag
       (MidLint), which dropping one would break (ruling 71) *)
    | Case (a, arms, d) =>
        let
          val a = substAtom (env, a)
          val key = case a of Var (x, []) => SOME x | _ => NONE
          val fact = case key of SOME x => IntMap.find (!tagFacts, x) | NONE => NONE
          val not' = case fact of SOME (TagNot ts) => ts () | _ => noTags
          val live = List.filter (fn (t, _) => not (hasTag (not', t))) arms
          val tag =
            case a of
              Con0 (tag, _) => SOME tag
            | Var (x, []) =>
                (case (StampTable.find (#known env, x), fact) of
                   (SOME (Made (Con (tag, _, _))), _) => SOME tag
                 | (_, SOME (TagIs tag)) => SOME tag
                 | (_, SOME (TagNot _)) => tagLeft (x, not', List.map #1 live, d)
                 | _ => NONE)
            | _ => NONE
          fun armOf (is : int -> bool) = case List.find (fn (t, _) => is t) arms of SOME (_, e) => SOME e | NONE => d
          val taken =
            case (a, tag) of
              (_, SOME tag) => armOf (fn t => t = tag)
            (* a number, which may be past any that an arm names *)
            | (Const (Literal.CInt i, _), _) => armOf (fn t => IntInf.fromInt t = i)
            | (Const (Literal.CWord w, _), _) => armOf (fn t => IntInf.fromInt t = w)
            | (Const (Literal.CChar k, _), _) => armOf (fn t => t = k)
            | _ => NONE
          (* a default that is a Case of the same variable is the rest of
             this one's arms (as Lower made one SWITCH of the tests of a
             value each in the else of the one before): its arms of tags
             this one has go, as the else of their first test is where the
             value has another -- none, mostly, which the set of its tags
             (lastCase) says without a search of its arms *)
          fun peel (Mark (_, e)) = peel e
            | peel e = e
          fun kept (arms, d) =
            let
              val arms = List.map (fn (t, e) => (t, knowing (key, TagIs t) (fn () => simp (c, env, e)))) arms
              val d =
                Option.map (fn e => knowing (key, TagNot (whenAsked (fn () => List.foldl addTag not' (List.map #1 arms))))
                                            (fn () => simp (c, env, e))) d
              val inner = !lastCase
              fun made (arms, tags) =
                (case key of SOME _ => lastCase := SOME (whenAsked tags) | NONE => ();
                 Case (a, arms, d))
            in
              case (key, Option.map peel d) of
                (SOME x, SOME (Case (Var (y, []), more, d'))) =>
                  if x = y andalso spend () then
                    let
                      val inner = Option.map (fn tags => tags ()) inner
                      fun others () =
                        let val these = tagSetOf (List.map #1 arms)
                        in List.filter (fn (t, _) => not (hasTag (these, t))) more end
                      val arms' =
                        case inner of
                          SOME s =>
                            if List.exists (fn (t, _) => hasTag (s, t)) arms then arms @ others () else arms @ more
                        | NONE => arms @ others ()
                    in
                      lastCase := SOME (whenAsked (fn () => case inner of
                                                             SOME s => List.foldl addTag s (List.map #1 arms)
                                                           | NONE => tagSetOf (List.map #1 arms')));
                      Case (a, arms', d')
                    end
                  else made (arms, fn () => tagSetOf (List.map #1 arms))
              | _ => made (arms, fn () => tagSetOf (List.map #1 arms))
            end
        in
          case taken of
            SOME e => if spend () then simp (c, env, e) else kept (arms, d)
          | NONE =>
              if List.length live = List.length arms orelse not (isSome d) orelse not (spend ()) then kept (arms, d)
              else
                case (live, d) of
                  ([], SOME e) => simp (c, env, e)
                | _ => kept (live, d)
        end
    | Handle (a, x, h) =>
        if raisesHere a andalso spend () then
          let
            val jh = freshStamp ()
            val y = freshStamp ()
            val e = Join (jh, [(x, Ty.exn)], h, Handle (raisesTo jh a, y, Jump (jh, [Var (y, [])])))
          in simp (census e, env, e) end
        else
          let
            val () = inHandler := !inHandler + 1
            val a' = simp (c, env, a)
            val () = inHandler := !inHandler - 1
            val m = Cse.after [a]
            val h' = simp (c, env, h)
          in Cse.leave m; Handle (a', x, h') end
    | Raise a => Raise (substAtom (env, a))
    | Return r =>
        (case specialised (known (env, substRhs (env, r))) of
           r as App (f, args) =>
             (case calleeOf (f, args) of
                SOME (g, ts) =>
                  (case inlined (g, ts, args, NONE) of
                     SOME b => simp (census b, env, b)
                   | NONE => returned r)
              | NONE => returned r)
         | r => returned r)
    | Mark (sp, a) =>
        let
          val saved = !here
          val () = here := sp
          val a = simp (c, env, a)
        in here := saved; Mark (sp, a) end

  (* whether a is a function of several parameters as a value, whose calls
     may give it fewer, as no call of it by its name may *)
  and ofSeveral (a : atom) : bool =
    case a of
      Global (g, _) => (case StampTable.find (!globalFuns, g) of SOME n => n > 1 | NONE => false)
    | _ => false

  (* A step, now what is known of it is used: a variable bound to an atom is
     the atom, one nothing uses goes, and what made it is known. *)
  and letStep (c, env, x, s as (tvs, _), r, body) =
    case r of
      Atom a =>
        if null tvs andalso not (ofSeveral a andalso uses (c, x) > 0) andalso spend ()
        then (StampTable.insert (#subst env, x, a); simp (c, env, body))
        else Let (x, s, r, simp (c, env, body))
    | _ =>
        (* a tuple or a constructor whose value is returned at once: made
           in the return (Lower's results in globals, performance M8) *)
        if (case (r, body) of
              (Tuple _, Return (Atom (Var (y, [])))) => y = x
            | (Con _, Return (Atom (Var (y, [])))) => y = x
            | _ => false)
           andalso null tvs andalso uses (c, x) = 1 andalso spend ()
        then Return r
        else if uses (c, x) = 0 andalso (removable r orelse Cse.dead r) andalso spend () then simp (c, env, body)
        else
          (case r of
             Tuple xs => StampTable.insert (#known env, x, Fields (Vector.fromList xs))
           | Con _ => StampTable.insert (#known env, x, Made r)
           | MkExn _ => StampTable.insert (#known env, x, Made r)
           | NewExn _ => StampTable.insert (#known env, x, Made r)
           | BuiltinExn _ => StampTable.insert (#known env, x, Made r)
           | _ => ();
           shared (c, env, x, s, r, body))

  (* A step kept, unless a step before it made its value (Cse), whose
     variable is then its own *)
  and shared (c : census, env : env, x, s as (tvs, _), r, body) =
    if not (!Cse.on) then Let (x, s, r, simp (c, env, body))
    else
      case (if null tvs then Cse.step (r, x) else Cse.unkeyed r) of
        Cse.Found y =>
          if spend () then
            (StampTable.insert (#subst env, x, Var (y, []));
             StampTable.update (#vars c, y, fn n => getOpt (n, 0) + uses (c, x));
             simp (c, env, body))
          else Let (x, s, r, simp (c, env, body))
      | m =>
          let val body' = simp (c, env, body)
          in Cse.leave m; Let (x, s, r, body') end

  (* the value of an expression: a step's whose value a step before it made
     is that step's variable *)
  and returned (r : rhs) : exp =
    if not (!Cse.on) then Return r
    else
      case Cse.step (r, ~1) of
        Cse.Found y => if spend () then Return (Atom (Var (y, []))) else Return r
      | _ => Return r

  and simpJoin (c, env, j, ps, jbody, scope) =
        if jumps (c, j) = 0 andalso spend () then simp (c, env, scope)
        else
          case knownExn (c, env, j, ps, jbody, scope) of
            SOME e => simp (c, env, e)
          | NONE =>
              (case (if jumps (c, j) = 1 then placeJump (j, ps, jbody, scope) else NONE) of
                 SOME e => if spend () then simp (c, env, e) else joined (c, env, j, ps, jbody, scope)
               | NONE => joined (c, env, j, ps, jbody, scope))

  (* a join point kept: its body after what its scope may write *)
  and joined (c, env, j, ps, jbody, scope) =
    let
      val m = Cse.after [scope]
      val jbody' = simp (c, env, jbody)
    in
      Cse.leave m; Join (j, ps, jbody', simp (c, env, scope))
    end

  and keepFun (c, env, fs, body) =
    let
      (* a function's body is in no handler's region of its own, and knows
         no tag of a Case around it (tagFacts): its code is a function's of
         its own, which Lower lowers alone, so a Decon in it keeps the test
         before it in that function (the shapes lint) -- a copy of it
         specialised elsewhere too *)
      fun inside b =
        let val saved = !inHandler
            val facts = !tagFacts
        in
          inHandler := 0; tagFacts := IntMap.empty;
          Cse.inFunction ();
          let val b = simp (c, env, b)
          in Cse.outFunction (); inHandler := saved; tagFacts := facts; b end
        end
      val fs =
        List.map (fn f => withBody (f, inside (#body f))) fs
      (* one alone in its group, which a copy may be specialised on *)
      val () =
        case fs of
          [f as {tyvars = [], params = [_], ...}] => StampTable.insert (!localFuns, #name f, f)
        | _ => ()
      (* a small one may be put where it is called in what follows, as a
         function of the top level may: what it names is in scope there too
         (M12) *)
      val () =
        if !inlining then
          List.app (fn f => if sizeAtMost (#body f, !inlineSize) andalso not (usesItself f) andalso not (raises (#body f))
                            then StampTable.insert (!inlinable, #name f, f) else ()) fs
        else ()
      val body = simp (c, env, body)
    in
      (* and no longer than in its scope: the next round may take a variable
         that one captures out of the program, and make the function too large
         to be registered again, or something else than a function kept here *)
      List.app (fn f => (StampTable.remove (!localFuns, #name f); StampTable.remove (!inlinable, #name f))) fs;
      Fun (fs, body)
    end

  (* The one function of fs, where it abstracts over no type variables and
     its body only calls another function with its parameter: that
     function, which is an atom, so to use it for this one changes nothing
     but that a call is saved. Not a function of unit, which may be a
     suspension's code (thunk_make): the other one's closure would then be
     made the suspension, and is no function any more once it is forced.
     And not a global that has no value yet: the call reads it when it is
     made, and the closure in its place would now. *)
  and etaOf (fs : fundef list) : atom option =
    let
      (* the call the body ends in, past copies of the parameter, which it
         may be given as any of them (xs) *)
      fun tail (Return r, xs) = SOME (r, xs)
        | tail (Mark (_, e), xs) = tail (e, xs)
        | tail (Let (y, ([], _), Atom (Var (z, [])), b), xs) =
            if List.exists (fn x => x = z) xs then tail (b, y :: xs) else NONE
        | tail _ = NONE
    in
      case fs of
        [{name, tyvars = [], params = [(x, t)], body, ...}] =>
          (case if Ty.equal (t, Ty.unit) then NONE else tail (body, [x]) of
             SOME (App (g, [Var (y, [])]), xs) =>
               if not (List.exists (fn x => x = y) xs) then NONE
               else
                 (case g of
                    Var (h, _) => if h <> name andalso not (List.exists (fn x => x = h) xs) then SOME g else NONE
                  | Global (h, _) => if isSome (StampTable.find (!later, h)) then NONE else SOME g
                  | _ => NONE)
           | _ => NONE)
      | _ => NONE
    end

  (* Whether the one function of fs is used once, by a call in body, where
     it is made -- not from inside a function of body, whose place would
     then be another's. *)
  and callOnce (c : census, fs : fundef list, body : exp) : bool =
    case fs of
      [f] => uses (c, #name f) = 1 andalso calledHere (#name f, body) andalso not (usesItself f)
    | _ => false

  and usesItself (f : fundef) : bool = uses (census (#body f), #name f) > 0

  (* The call of f in body: in body's own code, not a nested function's.
     callOnce asks it of an f used once, so a use of f in that code that is
     no call is the one use, and the walk stops there: an f put in place of
     a join point's parameter (placeJump), before the rest of a function --
     an inlined `(==) x` before each of a chain of tests -- is not walked
     past to the end. *)
  and calledHere (f : int, e : exp) : bool =
    let
      exception Other
      fun other a = case a of Var (g, _) => g = f | _ => false
      fun check a = if other a then raise Other else ()
      fun go e =
        case e of
          Let (_, _, r as App (Var (g, _), [_]), b) => g = f orelse (appAtomsOfRhs check r; go b)
        | Let (_, _, r, b) => (appAtomsOfRhs check r; go b)
        | Fun (_, b) => go b
        | Join (_, _, body, s) => go body orelse go s
        | JoinRec (_, _, body, s) => go body orelse go s
        | If (a, t, e) => (check a; go t orelse go e)
        | Handle (a, _, h) => go a orelse go h
        | Return (r as App (Var (g, _), [_])) => g = f orelse (appAtomsOfRhs check r; false)
        | Mark (_, a) => go a
        | Case (a, arms, d) => (check a; List.exists go (caseExps (arms, d)))
        | Jump (_, xs) => (List.app check xs; false)
        | Raise a => (check a; false)
        | Return r => (appAtomsOfRhs check r; false)
    in go e handle Other => false end

  (* The function f put where body calls it once: a call whose value goes
     on (Let) becomes a join point for what follows, which each return of f
     jumps to; a call in tail position becomes f's body. What is put in
     place has join points and variables the census c does not know of,
     which are counted in it as they are made: it is simplified with c
     where c's counts are exact (census), else after a census of its own --
     which is whole: nothing it binds is used outside it. *)
  and inlineCall (c : census, env : env, f : fundef, body : exp) : exp option =
    let
      val param = case #params f of [(p, _)] => p | _ => bug "a function of other than one parameter"
      fun instance ts =
        ListPair.foldl (fn (a, t, s) => IntMap.insert (s, a, t)) IntMap.empty (#tyvars f, ts)
      fun paramTy ts = Ty.subst (instance ts) (#2 (hd (#params f)))
      (* f's body, its returns to k *)
      fun returnsTo (e : exp, k : rhs -> exp) : exp =
        case e of
          Let (x, s, r, b) => Let (x, s, r, returnsTo (b, k))
        | Fun (fs, b) => Fun (fs, returnsTo (b, k))
        | Join (j, ps, jb, s) => Join (j, ps, returnsTo (jb, k), returnsTo (s, k))
        | JoinRec (j, ps, jb, s) => JoinRec (j, ps, returnsTo (jb, k), returnsTo (s, k))
        | If (a, t, e) => If (a, returnsTo (t, k), returnsTo (e, k))
        | Handle (a, x, h) => Handle (returnsTo (a, k), x, returnsTo (h, k))
        | Return r => k r
        | Mark (sp, a) => Mark (sp, returnsTo (a, k))
        | Case (a, arms, d) => let val (arms, d) = mapCase (fn e => returnsTo (e, k)) (arms, d) in Case (a, arms, d) end
        | Jump _ => e
        | Raise _ => e
      (* the call of f in e, at the position p, in a handler's region or
         not: f's body there, in a frame of f (framed) *)
      fun place (e : exp, p : pos, region : bool) : exp option =
        case e of
          (* a call bound at a scheme (rhc's code of a polymorphic value
             that is no function, D2 of the mid-proposals roadmap) is not
             put in place: a join point's parameter has no scheme, so the
             scheme's variables would be bound by nothing *)
          Let (x, s as ([], t), App (Var (g, ts), [arg]), rest) =>
            if g = #name f then
              if not (spend ()) then NONE
              else
                let
                  val j = freshStamp ()
                  val b = framed (nameOf f, p, region, false) (retyped (instance ts) (#body f))
                  (* the jumps and variables made here counted in c *)
                  fun jump a = (bump (#labels c, j); Jump (j, [a]))
                  fun give r = let val v = freshStamp () in bump (#vars c, v); Let (v, ([], t), r, jump (Var (v, []))) end
                in
                  SOME (Join (j, [(x, t)], Mark (p, rest),
                              Let (param, ([], paramTy ts), Atom arg,
                                   returnsTo (b, fn (Atom a) => jump a | r => give r))))
                end
            else Option.map (fn rest' => Let (x, s, App (Var (g, ts), [arg]), rest')) (place (rest, p, region))
        | Let (x, s, r, rest) => Option.map (fn rest' => Let (x, s, r, rest')) (place (rest, p, region))
        | Return (App (Var (g, ts), [arg])) =>
            if g = #name f andalso spend () then
              SOME (Let (param, ([], paramTy ts), Atom arg,
                         framed (nameOf f, p, region, true) (retyped (instance ts) (#body f))))
            else NONE
        | Fun (fs, b) => Option.map (fn b' => Fun (fs, b')) (place (b, p, region))
        | Join (j, ps, jb, s) =>
            (case place (jb, p, region) of
               SOME jb' => SOME (Join (j, ps, jb', s))
             | NONE => Option.map (fn s' => Join (j, ps, jb, s')) (place (s, p, region)))
        | JoinRec (j, ps, jb, s) =>
            (case place (jb, p, region) of
               SOME jb' => SOME (JoinRec (j, ps, jb', s))
             | NONE => Option.map (fn s' => JoinRec (j, ps, jb, s')) (place (s, p, region)))
        | If (a, t, e) =>
            (case place (t, p, region) of
               SOME t' => SOME (If (a, t', e))
             | NONE => Option.map (fn e' => If (a, t, e')) (place (e, p, region)))
        | Handle (a, x, h) =>
            (case place (a, p, true) of
               SOME a' => SOME (Handle (a', x, h))
             | NONE => Option.map (fn h' => Handle (a, x, h')) (place (h, p, region)))
        | Mark (sp, a) => Option.map (fn a' => Mark (sp, a')) (place (a, sp, region))
        | Case (a, arms, d) =>
            let
              fun inArms ([], seen) =
                    (case d of
                       SOME e => Option.map (fn e' => Case (a, List.rev seen, SOME e')) (place (e, p, region))
                     | NONE => NONE)
                | inArms ((t, e) :: rest, seen) =
                    (case place (e, p, region) of
                       SOME e' => SOME (Case (a, List.revAppend (seen, (t, e') :: rest), d))
                     | NONE => inArms (rest, (t, e) :: seen))
            in inArms (arms, []) end
        | Jump _ => NONE
        | Raise _ => NONE
        | Return _ => NONE
    in
      place (body, !here, !inHandler > 0)
    end

  (* A join point whose body tests its one parameter, where some jump gives
     it a constant: a join point for each branch, the parameter that
     branch's constant in it, and the jumps with a constant made jumps to
     theirs; the others still go through the test. What this makes is
     added to the round's census (censusInto). *)
  and knownBool (c : census, j : label, ps : (var * Ty.ty) list, jbody : exp, scope : exp) : exp option =
    case (ps, jbody) of
      ([(x, _)], If (Var (x', []), t, f)) =>
        if x = x' andalso jumpsWith (j, scope) andalso spend () then
          let
            val jt = freshStamp ()
            val jf = freshStamp ()
            fun redirect e =
              case e of
                Jump (j', [Con0 (tag, _)]) => if j' = j then Jump (if tag = 1 then jt else jf, []) else e
              | Let (y, s, r, b) => Let (y, s, r, redirect b)
              | Fun (fs, b) => Fun (fs, redirect b)
              | Join (k, qs, kb, s) => Join (k, qs, redirect kb, redirect s)
              | JoinRec (k, qs, kb, s) => JoinRec (k, qs, redirect kb, redirect s)
              | If (a, t, f) => If (a, redirect t, redirect f)
              | Handle (a, y, h) => Handle (redirect a, y, redirect h)
              | Mark (sp, a) => Mark (sp, redirect a)
              | Case (a, arms, d) => let val (arms, d) = mapCase redirect (arms, d) in Case (a, arms, d) end
              | Jump _ => e
              | Raise _ => e
              | Return _ => e
            val scope = redirect scope
            val test = If (Var (x, []), Jump (jt, []), Jump (jf, []))
          in
            #exact c := false; censusInto (c, scope); censusInto (c, test);
            SOME (Join (jt, [], substVar (x, boolAtom true) t,
                        Join (jf, [], substVar (x, boolAtom false) f, Join (j, ps, test, scope))))
          end
        else NONE
    | _ => NONE

  (* A join point of one parameter whose body is small, where some jump --
     not from inside a handler's region the join point is outside of --
     gives it a nullary constructor: at each such jump a copy of the body,
     the parameter that constructor, which the tests of its tag in it then
     fold (case of a known constructor: an inlined compare, say, and the
     case on its result). What this makes is added to the round's census. *)
  and knownCon (c : census, j : label, ps : (var * Ty.ty) list, jbody : exp, scope : exp) : exp option =
    case ps of
      [(x, _)] =>
        if sizeAtMost (jbody, knownConSize) andalso constantOutside (j, scope) andalso spend () then
          let
            fun redirect e =
              case e of
                Jump (j', [a as Con0 _]) => if j' = j then copy (substVar (x, a) jbody) else e
              | Let (y, s, r, b) => Let (y, s, r, redirect b)
              | Fun (fs, b) => Fun (fs, redirect b)
              | Join (k, qs, kb, s) => Join (k, qs, redirect kb, redirect s)
              | JoinRec (k, qs, kb, s) => JoinRec (k, qs, redirect kb, redirect s)
              | If (a, t, f) => If (a, redirect t, redirect f)
              | Handle (a, y, h) => Handle (a, y, redirect h)
              | Mark (sp, a) => Mark (sp, redirect a)
              | Case (a, arms, d) => let val (arms, d) = mapCase redirect (arms, d) in Case (a, arms, d) end
              | Jump _ => e
              | Raise _ => e
              | Return _ => e
            val scope = redirect scope
          in #exact c := false; censusInto (c, scope); SOME (Join (j, ps, jbody, scope)) end
        else NONE
    | _ => NONE

  (* A join point with a parameter that is a tuple, whose body only takes
     its fields, where some jump gives it a tuple made there (performance
     M8, D8 A, step 1: `val (a, b) = if c then (x, y) else (z, w)`): the
     fields are its parameters instead, a jump gives the tuple's parts, or
     the fields of what it gives, and the tuple, used no more, goes. One
     rewrite, since the body's fields and the jumps' arguments change
     together. What this makes is added to the round's census. Where the
     level or --flatten-join=off says (flattening, set by program), none. *)
  and flattenJoin (c : census, j : label, ps : (var * Ty.ty) list, jbody : exp, scope : exp) : exp option =
    if not (!flattening) then NONE
    else
    let
      (* the tuples made in scope, by their variables *)
      val made : atom list StampTable.table = StampTable.table 16
      fun madeOf (Var (x, [])) = StampTable.find (made, x)
        | madeOf _ = NONE
      (* the parameters that are tuples whose fields jbody only takes, each
         with what the jumps to j give it *)
      val tuples = List.exists (fn (_, t) => case Ty.view t of Ty.Tuple (_ :: _) => true | _ => false) ps
      val indexed = if tuples then ListPair.zip (List.tabulate (List.length ps, fn k => k), ps) else []
      val candidates =
        List.mapPartial (fn (k, (x, t)) =>
                           case Ty.view t of
                             Ty.Tuple (ts as _ :: _) =>
                               (* a polymorphic field a parameter of its
                                  forall's type (rank-N types) *)
                               if onlySelected (x, jbody) then SOME (k, ts, ref []) else NONE
                           | _ => NONE) indexed
      (* one walk of scope for all of them, not one for each (big-adts):
         the tuples made in it, and the arguments the jumps to j give each *)
      fun collect e =
        case e of
          Let (x, _, Tuple xs, b) => (StampTable.insert (made, x, xs); collect b)
        | Let (_, _, _, b) => collect b
        | Fun (_, b) => collect b
        | Join (_, _, jb, sc) => (collect jb; collect sc)
        | JoinRec (_, _, jb, sc) => (collect jb; collect sc)
        | If (_, t, f) => (collect t; collect f)
        | Handle (a, _, h) => (collect a; collect h)
        | Mark (_, a) => collect a
        | Case (_, arms, d) => List.app collect (caseExps (arms, d))
        | Jump (j', xs) =>
            if j' = j then List.app (fn (k, _, given) => given := List.nth (xs, k) :: !given) candidates else ()
        | Raise _ => ()
        | Return _ => ()
      val () = if null candidates then () else collect scope
      val flat = List.mapPartial (fn (k, ts, given) => if List.exists (isSome o madeOf) (!given) then SOME (k, ts) else NONE)
                                 candidates
    in
      if null flat orelse not (spend ()) then NONE
      else
        let
          fun flatAt k = List.find (fn (k', _) => k' = k) flat
          (* each parameter, or its fields as parameters *)
          val fieldsOf : var list StampTable.table = StampTable.table 4
          val ps' =
            List.concat
              (List.map (fn (k, (x, t)) =>
                           case flatAt k of
                             SOME (_, ts) =>
                               let val ys = List.map (fn _ => freshStamp ()) ts
                               in StampTable.insert (fieldsOf, x, ys); ListPair.zip (ys, ts) end
                           | NONE => [(x, t)]) indexed)
          fun field (i, x) = Atom (Var (List.nth (valOf (StampTable.find (fieldsOf, x)), i), []))
          val jbody' =
            mapSteps (fn r as Select (i, Var (x, [])) => if isSome (StampTable.find (fieldsOf, x)) then field (i, x) else r
                     | r => r) jbody
          (* a jump: each flattened argument its parts, or its fields
             taken where it is not a tuple made there *)
          fun jump xs =
            let
              fun go (k, a) =
                case flatAt k of
                  NONE => ([], [a])
                | SOME (_, ts) =>
                    (case madeOf a of
                       SOME parts => ([], parts)
                     | NONE =>
                         let val ys = List.map (fn t => (freshStamp (), t)) ts
                         in (List.tabulate (List.length ts, fn i => (#1 (List.nth (ys, i)), #2 (List.nth (ys, i)), Select (i, a))),
                             List.map (fn (y, _) => Var (y, [])) ys)
                         end)
              val parts = List.map go (ListPair.zip (List.tabulate (List.length xs, fn k => k), xs))
              val lets = List.concat (List.map #1 parts)
            in
              List.foldr (fn ((y, t, r), e) => Let (y, ([], t), r, e)) (Jump (j, List.concat (List.map #2 parts))) lets
            end
          fun redirect e =
            case e of
              Jump (j', xs) => if j' = j then jump xs else e
            | Let (y, s, r, b) => Let (y, s, r, redirect b)
            | Fun (fs, b) => Fun (fs, redirect b)
            | Join (k, qs, kb, sc) => Join (k, qs, redirect kb, redirect sc)
            | JoinRec (k, qs, kb, sc) => JoinRec (k, qs, redirect kb, redirect sc)
            | If (a, t, f) => If (a, redirect t, redirect f)
            | Handle (a, y, h) => Handle (redirect a, y, redirect h)
            | Mark (sp, a) => Mark (sp, redirect a)
            | Case (a, arms, d) => let val (arms, d) = mapCase redirect (arms, d) in Case (a, arms, d) end
            | Raise _ => e
            | Return _ => e
          val scope' = redirect scope
        in
          #exact c := false; censusInto (c, jbody'); censusInto (c, scope');
          SOME (Join (j, ps', jbody', scope'))
        end
    end

  (* Whether every use of x in e takes a field of it. *)
  and onlySelected (x : var, e : exp) : bool =
    let
      fun atom a = case a of Var (y, _) => y <> x | _ => true
      fun rhs r =
        case r of
          Select (_, Var (y, _)) => true
        | _ => allAtomsOfRhs atom r
      fun go e =
        case e of
          Let (_, _, r, b) => rhs r andalso go b
        | Fun (fs, b) => List.all (fn f => go (#body f)) fs andalso go b
        | Join (_, _, jb, sc) => go jb andalso go sc
        | JoinRec (_, _, jb, sc) => go jb andalso go sc
        | Jump (_, xs) => List.all atom xs
        | If (a, t, f) => atom a andalso go t andalso go f
        | Handle (a, _, h) => go a andalso go h
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => go a
        | Case (a, arms, d) => atom a andalso List.all go (caseExps (arms, d))
    in go e end

  (* Whether e jumps to j (a function made in it cannot) *)
  and jumpsTo (j : label, e : exp) : bool =
    Mid.fold {rhs = fn (_, b) => b, atom = fn (_, b) => b, jump = fn (j', b) => b orelse j' = j, fundef = fn (_, b) => b} false e

  (* Whether a jump in e, not in a handler's region, gives j a nullary
     constructor. *)
  and constantOutside (j : label, e : exp) : bool =
    case e of
      Jump (j', [Con0 _]) => j' = j
    | Let (_, _, _, b) => constantOutside (j, b)
    | Fun (_, b) => constantOutside (j, b)
    | Join (_, _, kb, s) => constantOutside (j, kb) orelse constantOutside (j, s)
    | JoinRec (_, _, kb, s) => constantOutside (j, kb) orelse constantOutside (j, s)
    | If (_, t, f) => constantOutside (j, t) orelse constantOutside (j, f)
    | Handle (_, _, h) => constantOutside (j, h)
    | Mark (_, a) => constantOutside (j, a)
    | Case (_, arms, d) => List.exists (fn e => constantOutside (j, e)) (caseExps (arms, d))
    | Jump _ => false
    | Raise _ => false
    | Return _ => false

  (* Whether a jump in e gives j a constant. *)
  and jumpsWith (j : label, e : exp) : bool =
    case e of
      Jump (j', [Con0 _]) => j' = j
    | Let (_, _, _, b) => jumpsWith (j, b)
    | Fun (_, b) => jumpsWith (j, b)
    | Join (_, _, kb, s) => jumpsWith (j, kb) orelse jumpsWith (j, s)
    | JoinRec (_, _, kb, s) => jumpsWith (j, kb) orelse jumpsWith (j, s)
    | If (_, t, f) => jumpsWith (j, t) orelse jumpsWith (j, f)
    | Handle (a, _, h) => jumpsWith (j, a) orelse jumpsWith (j, h)
    | Mark (_, a) => jumpsWith (j, a)
    | Case (_, arms, d) => List.exists (fn e => jumpsWith (j, e)) (caseExps (arms, d))
    | Jump _ => false
    | Raise _ => false
    | Return _ => false

  (* Whether a handler's region e raises in its own code: not in a function
     made there, nor in the region of a handler inside it -- though in that
     handler's code, which runs in e's region. *)
  and raisesHere (e : exp) : bool =
    case e of
      Raise _ => true
    | Let (_, _, _, b) => raisesHere b
    | Fun (_, b) => raisesHere b
    | Join (_, _, jb, s) => raisesHere jb orelse raisesHere s
    | JoinRec (_, _, jb, s) => raisesHere jb orelse raisesHere s
    | If (_, t, f) => raisesHere t orelse raisesHere f
    | Handle (_, _, h) => raisesHere h
    | Mark (_, a) => raisesHere a
    | Case (_, arms, d) => List.exists raisesHere (caseExps (arms, d))
    | Jump _ => false
    | Return _ => false

  (* e with each raise raisesHere finds a jump to jh. *)
  and raisesTo (jh : label) (e : exp) : exp =
    case e of
      Raise a => Jump (jh, [a])
    | Let (x, s, r, b) => Let (x, s, r, raisesTo jh b)
    | Fun (fs, b) => Fun (fs, raisesTo jh b)
    | Join (j, ps, jb, s) => Join (j, ps, raisesTo jh jb, raisesTo jh s)
    | JoinRec (j, ps, jb, s) => JoinRec (j, ps, raisesTo jh jb, raisesTo jh s)
    | If (a, t, f) => If (a, raisesTo jh t, raisesTo jh f)
    | Handle (a, x, h) => Handle (a, x, raisesTo jh h)
    | Mark (sp, a) => Mark (sp, raisesTo jh a)
    | Case (a, arms, d) => let val (arms, d) = mapCase (raisesTo jh) (arms, d) in Case (a, arms, d) end
    | Jump _ => e
    | Return _ => e

  (* A join point jumped to once: its body where the jump is, the
     parameters bound to the arguments -- but not into the body of a
     handler's region, which would catch what the join point's body raises
     where the jump left the region first. *)
  and placeJump (j : label, ps : (var * Ty.ty) list, jbody : exp, scope : exp) : exp option =
    let
      fun go e : exp option =
        case e of
          Jump (j', xs) =>
            if j' = j then SOME (ListPair.foldr (fn ((x, t), a, b) => Let (x, ([], t), Atom a, b)) jbody (ps, xs))
            else NONE
        | Let (x, s, r, b) => Option.map (fn b' => Let (x, s, r, b')) (go b)
        | Fun (fs, b) => Option.map (fn b' => Fun (fs, b')) (go b)
        | Join (j', ps', jb, s) =>
            (case go jb of
               SOME jb' => SOME (Join (j', ps', jb', s))
             | NONE => Option.map (fn s' => Join (j', ps', jb, s')) (go s))
        | JoinRec (j', ps', jb, s) =>
            (case go jb of
               SOME jb' => SOME (JoinRec (j', ps', jb', s))
             | NONE => Option.map (fn s' => JoinRec (j', ps', jb, s')) (go s))
        | If (a, t, f) =>
            (case go t of
               SOME t' => SOME (If (a, t', f))
             | NONE => Option.map (fn f' => If (a, t, f')) (go f))
        | Handle (a, x, h) => Option.map (fn h' => Handle (a, x, h')) (go h)
        | Mark (sp, a) => Option.map (fn a' => Mark (sp, a')) (go a)
        | Case (a, arms, d) =>
            let
              fun inArms ([], seen) =
                    (case d of SOME e => Option.map (fn e' => Case (a, List.rev seen, SOME e')) (go e) | NONE => NONE)
                | inArms ((t, e) :: rest, seen) =
                    (case go e of
                       SOME e' => SOME (Case (a, List.revAppend (seen, (t, e') :: rest), d))
                     | NONE => inArms (rest, (t, e) :: seen))
            in inArms (arms, []) end
        | Raise _ => NONE
        | Return _ => NONE
    in go scope end

  (* The rounds over an expression of the top level: as many as the level
     says at most (MidOptions.limits; --rounds), and none after one that
     rewrote nothing; the cse part in the first alone (firstRound, the
     level's rounds), since the rounds after it found a little more for
     as much again of the compile (M4: docs/ir.md, Levels). *)
  val cseOn = ref false
  val () = CompilerState.cellRoot ("Simplify.cseOn", cseOn)
  val firstRound = ref 0
  val () = CompilerState.cellRoot ("Simplify.firstRound", firstRound)
  fun rounds (n : int, e : exp) : exp =
    if n = 0 then e
    else
      let
        val c = census e
        val () = Cse.on := (!cseOn andalso n = !firstRound)
        val () = (changed := false; roundInput := e; roundTypes := NONE)
        val e' = simp (c, {subst = StampTable.table 64, known = StampTable.table 64}, e)
      in
        if !changed then rounds (n - 1, e') else e'
      end

  (* Whether e names the global g. *)
  fun names (g : var, e : exp) : bool =
    let
      fun atom a = case a of Global (h, _) => h = g | _ => false
      fun rhs r =
        case r of
          SetGlobal (h, a) => h = g orelse atom a
        | _ => existsAtomOfRhs atom r
      fun go e =
        case e of
          Let (_, _, r, b) => rhs r orelse go b
        | Fun (fs, b) => List.exists (fn f => go (#body f)) fs orelse go b
        | Join (_, _, body, s) => go body orelse go s
        | JoinRec (_, _, body, s) => go body orelse go s
        | Jump (_, xs) => List.exists atom xs
        | If (c, t, f) => atom c orelse go t orelse go f
        | Handle (a, _, h) => go a orelse go h
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => go a
        | Case (a, arms, d) => atom a orelse List.exists go (caseExps (arms, d))
    in go e end

  (* Each global e names, as names finds them, given to k. *)
  fun appGlobals (k : var -> unit) (e : exp) : unit =
    let
      fun atom a = case a of Global (h, _) => k h | _ => ()
      fun rhs r =
        case r of
          SetGlobal (h, a) => (k h; atom a)
        | _ => appAtomsOfRhs atom r
      fun go e =
        case e of
          Let (_, _, r, b) => (rhs r; go b)
        | Fun (fs, b) => (List.app (fn f => go (#body f)) fs; go b)
        | Join (_, _, body, s) => (go body; go s)
        | JoinRec (_, _, body, s) => (go body; go s)
        | Jump (_, xs) => List.app atom xs
        | If (c, t, f) => (atom c; go t; go f)
        | Handle (a, _, h) => (go a; go h)
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => go a
        | Case (a, arms, d) => (atom a; List.app go (caseExps (arms, d)))
    in go e end

  (* How many times each global is named in p, and how many of those are
     calls of it. *)
  fun globalUses (p : program) : (int * int) StampTable.table =
    let
      val t = StampTable.table 256
      fun name (g, call) =
        let val (n, c) = case StampTable.find (t, g) of SOME nc => nc | NONE => (0, 0)
        in StampTable.insert (t, g, (n + 1, if call then c + 1 else c)) end
      fun atom a = case a of Global (g, _) => name (g, false) | _ => ()
      fun rhs r =
        case r of
          App (Global (g, _), xs) => (name (g, true); List.app atom xs)
        | SetGlobal (g, a) => (name (g, false); atom a)
        | _ => appAtomsOfRhs atom r
      fun exp e =
        case e of
          Let (_, _, r, b) => (rhs r; exp b)
        | Fun (fs, b) => (List.app (fn f => exp (#body f)) fs; exp b)
        | Join (_, _, body, s) => (exp body; exp s)
        | JoinRec (_, _, body, s) => (exp body; exp s)
        | Jump (_, xs) => List.app atom xs
        | If (a, t, f) => (atom a; exp t; exp f)
        | Handle (a, _, h) => (exp a; exp h)
        | Raise a => atom a
        | Return r => rhs r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => (atom a; List.app exp (caseExps (arms, d)))
    in
      List.app (fn Val (_, _, e) => exp e | Funs fs => List.app (fn f => exp (#body f)) fs | Do (_, e) => exp e) p;
      t
    end

  (* The calls f makes of itself, where each of its uses of itself is a
     call in tail position of its body at no handler's depth, of as many
     arguments as it has parameters, at its own types: NONE where one is
     not (rule A, above) *)
  fun selfTailCalls (f : fundef) : int option =
    let
      val g = #name f
      val n = List.length (#params f)
      val own = List.map Ty.gen (#tyvars f)
      exception No
      val count = ref 0
      fun check a = case a of Global (h, _) => if h = g then raise No else () | _ => ()
      fun rhs r = ((case r of SetGlobal (h, _) => if h = g then raise No else () | _ => ()); appAtomsOfRhs check r)
      fun go (e, top) =
        case e of
          Let (_, _, r, b) => (rhs r; go (b, top))
        | Fun (fs, b) => (List.app (fn h => if names (g, #body h) then raise No else ()) fs; go (b, top))
        | Join (_, _, jb, sc) => (go (jb, top); go (sc, top))
        | JoinRec (_, _, jb, sc) => (go (jb, top); go (sc, top))
        | Jump (_, xs) => List.app check xs
        | If (a, t, e) => (check a; go (t, top); go (e, top))
        | Handle (a, _, h) => (go (a, false); go (h, top))
        | Raise a => check a
        | Return (App (Global (h, ts), xs)) =>
            if h = g then
              if top andalso List.length xs = n andalso ListPair.allEq Ty.equal (ts, own)
              then (List.app check xs; count := !count + 1)
              else raise No
            else List.app check xs
        | Return r => rhs r
        | Mark (_, a) => go (a, top)
        | Case (a, arms, d) => (check a; List.app (fn e => go (e, top)) (caseExps (arms, d)))
    in
      (go (#body f, true); SOME (!count)) handle No => NONE
    end

  fun isRefTy (t : Ty.ty) : bool =
    case Ty.view t of Ty.Con (s, _, [_]) => s = #stamp Types.refTycon | _ => false
  (* a datatype a constructor of which has an argument: what results
     returns in globals from a call (Results), which a loop put where it is
     called would give to a join point's parameter, which is made *)
  fun isSumTy (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (s, _, _) => (case Ty.datatypeOf s of SOME {withArg, ...} => withArg | NONE => false)
    | _ => false
  (* the parameters of f tier 2 would keep in its general registers, of
     which it has six (runtime/register/README.md, Tier 2): those that are
     no real, which has registers of its own *)
  fun isRealTy (t : Ty.ty) : bool =
    case Ty.view t of Ty.Con (s, _, []) => s = #stamp Types.realTycon | _ => false
  fun generalParams (f : fundef) : int =
    List.length (List.filter (fn (_, t) => not (isRealTy t)) (#params f))

  (* Where p calls each global from outside itself (the last such call): the
     function of the top level it is in, or ~1 for a definition; and the
     globals it calls in a tail of a function of the top level, not in a
     handler's region nor in a function made there *)
  fun callSites (p : program) : int StampTable.table * unit StampTable.table =
    let
      val owner : int StampTable.table = StampTable.table 256
      val tail : unit StampTable.table = StampTable.table 64
      fun walk (o', e) = appRhs (fn App (Global (g, _), _) => if g = o' then () else StampTable.insert (owner, g, o') | _ => ()) e
      fun tails o' e =
        case e of
          Let (_, _, _, b) => tails o' b
        | Fun (_, b) => tails o' b
        | Join (_, _, jb, sc) => (tails o' jb; tails o' sc)
        | JoinRec (_, _, jb, sc) => (tails o' jb; tails o' sc)
        | If (_, t, f) => (tails o' t; tails o' f)
        | Handle (_, _, h) => tails o' h
        | Return (App (Global (g, _), _)) => if g = o' then () else StampTable.insert (tail, g, ())
        | Mark (_, b) => tails o' b
        | Case (_, arms, d) => List.app (tails o') (caseExps (arms, d))
        | _ => ()
    in
      List.app (fn Funs fs => List.app (fn f => (walk (#name f, #body f); tails (#name f) (#body f))) fs
                 | Val (_, _, e) => walk (~1, e)
                 | Do (_, e) => walk (~1, e)) p;
      (owner, tail)
    end

  (* a functor's function (Translate.functorFun
     names it so), which is not put where it is called: that is the
     expansion's (functors-units.md, M6), with its budget, and M5's
     applications are calls *)
  fun functorFun ({label, ...} : fundef) : bool =
    case label of SOME n => String.isPrefix "functor " n | NONE => false

  (* The members of a group of functions, fs, that are put where they are
     called as a function alone in its group is (inline-once over groups;
     ir-and-optimization M1, D12 B): each called once, by calledOnce, not
     naming itself, of no more than groupOnceSize nodes, and either called
     from outside the group or naming no other member of it, so that its
     body, put in the member that calls it, makes no member call another
     that did not. Psdes-random's round function, specialisation's copy of
     a lambda put in one group with the loop that calls it (withCopies),
     returned its pair to the loop 1.125G times. The size: with none, the
     compiler compiled itself 0.75% dearer, and the compiler so made ran
     1.6% more instructions at tier 2, MLton's programs the same
     (ir-and-optimization M1, variant b). One walk of the group's bodies,
     which ToMid may make large. *)
  fun groupOnceSize () = 4 * !inlineSize
  fun groupOnce (calledOnce : var -> bool) (fs : fundef list) : fundef list =
    if not (List.exists (fn f => calledOnce (#name f)) fs) then []
    else
      let
        val members : unit StampTable.table = StampTable.table 16
        val () = List.app (fn f => StampTable.insert (members, #name f, ())) fs
        (* named by itself, by another member, and naming another member *)
        val itself : unit StampTable.table = StampTable.table 16
        val namedBy : unit StampTable.table = StampTable.table 16
        val namesOther : unit StampTable.table = StampTable.table 16
        fun member t g = isSome (StampTable.find (t, g))
        val () =
          List.app (fn f =>
                      appGlobals (fn g =>
                                    if not (member members g) then ()
                                    else if g = #name f then StampTable.insert (itself, g, ())
                                    else (StampTable.insert (namedBy, g, ()); StampTable.insert (namesOther, #name f, ())))
                                 (#body f)) fs
      in
        List.filter (fn f => calledOnce (#name f) andalso not (member itself (#name f)) andalso not (functorFun f)
                             andalso (not (member namedBy (#name f)) orelse not (member namesOther (#name f)))
                             andalso size (#body f) <= groupOnceSize ()) fs
      end

  (* What simplify does besides shrinking, which its caller says
     (MidPipeline.simplifyOptions): each is woven into its rounds. once is
     inline-once, a function called once put where it is called whatever
     its size (the part `once`), but where leftToCopies says.
     loopify is rule A's mode (MidOptions, docs/ir.md): Off takes no loop,
     Auto those its guards let by, On every one its shape allows. fspec
     is specialisation's copy of a function that does not call itself for
     the functions of the top level a call gives it (fspecOn). limits
     are the level's sizes, growth, rounds and flattenJoin
     (MidOptions.limits), and maxArgs the target's (Target.t). *)
  type options = {inline : bool, specialise : bool, equality : bool, once : bool, fspec : bool,
                  cse : bool, concat : bool, loopify : MidOptions.loopify, limits : MidOptions.limits, maxArgs : int}

  (* The tables of the program being simplified, empty, of the size given
     for each: reset, before it, and forget, once it is made. They hold
     functions of it, as they were and as they became, and nothing after
     Simplify reads them (docs/ir.md, What a compile keeps). *)
  fun tables (size : int -> int) : unit =
    let
      fun table n = StampTable.table (size n)
    in
      inlinable := table 1024; takers := table 64; once := table 256; constants := table 64;
      loopFuns := table 64; loopCounts := StringMap.empty; currentFun := ~1;
      eqFuns := StringMap.empty; pendingEqs := [];
      specialisable := table 64; copies := StringMap.empty; pendingCopies := [];
      localFuns := table 256; liftedFuns := StringMap.empty;
      closureDepth := table 64; currentDepth := 0; wrapperFuns := table 16;
      fspecChain := table 16; currentChain := [];
      globalFuns := table 1024; exnGlobals := table 64; later := table 1024;
      roundInput := Return (Atom Unit); roundParams := []; roundTypes := NONE; lastCase := NONE
    end
  fun reset () = tables (fn n => n)
  fun forget () = tables (fn _ => 1)

  fun program ({inline, specialise, equality, once = onceOn, fspec, cse, concat, loopify, limits, maxArgs = most} : options)
              (p : program) : program =
    let
      (* the summaries of p's functions, for the CSE; what Simplify makes
         of a function is never less pure than it was, so they hold through
         its rounds (MidLint checks, at level 2) *)
      val () = if cse then Effects.make p else Effects.clear ()
      val () = (Cse.reset (); Cse.on := cse; cseOn := cse)
      val () = joining := concat
      val () = inlining := inline
      val () = fspecOn := (specialise andalso fspec)
      val {inlineSize = size0, specialiseSize = size1, growth, rounds = roundsN, flattenJoin = flatten, ...} = limits
      val () = (inlineSize := size0; specialiseSize := size1; flattening := flatten; firstRound := roundsN; maxArgs := most)
      (* what a definition of n nodes may grow by inlining: growth percent
         of n, and 32 more, without a product a 31-bit int could not hold *)
      fun budgetOf n = (n div 100) * growth + ((n mod 100) * growth) div 100 + 32
      (* whether every use of a function of the top level is in the program: a
         unit's may be used by a unit after it, but for those Expand says are
         not (Pass.laterNames), as every copy made here is *)
      val some = !Pass.whole orelse isSome (!Pass.laterNames)
      fun usedHere g = !Pass.whole orelse (case !Pass.laterNames of SOME later => not (later g) | NONE => false)
      (* loops (rule A, above), of functions whose every use is in the program
         (mid-proposals M5; ir-and-optimization M9), unless --loopify=off *)
      val loopifying = inline andalso some andalso loopify <> MidOptions.Off
      (* the guards of what pays, below: all of them at auto; at on only
         static-left, which is no measure of what pays but keeps
         specialisation's copy (MLton's peek, 1.28 GB without it) *)
      val guarded = loopify = MidOptions.Auto
      val () = reset ()
      val uses = globalUses p
      fun calledOnce g = StampTable.find (uses, g) = SOME (1, 1)
      (* rule A's choice of f, by the uses of p and where its calls are: a
         loop called once from outside itself, put in once and loopFuns, or
         left a function by a guard (above): a ref parameter is left to
         Refs, which gives a function's copy its values; a static parameter
         of function type to specialisation, which copies a function, not a
         join point (MLton's peek allocated 1.28 GB, not 1,128 bytes); a
         call from a small function, which may be put elsewhere as it was,
         calling the loop, which then stays beside its copy (the compiler's
         code 2.96% larger); a call from a definition, which the JIT enters
         mid-way (tests/perf's real_nbody 27% more instructions at tier 2
         without this guard); and a result of a datatype a constructor of
         which has an argument, where the call is no tail call: its result
         would be given to a join point's parameter, which is made, not
         returned in globals (wc-input1 3,000,000 objects more) -- E3's
         measures. And for tier 2, whose code for the caller is the larger
         (M5's fix round, counted at tier 2): a loop with no real parameter
         (those that gained carry reals, mandelbrot's 35% fewer
         instructions; those without one saved little and cost tensor 3.6%,
         fft-realarray 2.8%, mlyacc 1.7% more); and one whose general
         parameters and its caller's are more than tier 2's six registers
         less two (vliw 1.6%, barnes-hut 0.96% more). These two were set on
         the MLton programs they were judged by. *)
      (* the functions a guard has left, each counted once of the two tables *)
      val judged : unit StampTable.table = StampTable.table 64
      val defs : fundef StampTable.table = StampTable.table 1024
      val () = if loopifying then List.app (fn Funs fs => List.app (fn f => StampTable.insert (defs, #name f, f)) fs | _ => ()) p
               else ()
      fun loopCandidate (uses, (owner, tail) : int StampTable.table * unit StampTable.table) (f : fundef) : bool =
        let
          fun left what =
            (if isSome (StampTable.find (judged, #name f)) then () else (StampTable.insert (judged, #name f, ()); loopCount what);
             false)
          val host = case StampTable.find (owner, #name f) of SOME h => StampTable.find (defs, h) | NONE => NONE
          val general = generalParams f + (case host of SOME h => generalParams h | NONE => 0)
          val homes = 4
        in
          case selfTailCalls f of
            SOME s =>
              if s > 0 andalso StampTable.find (uses, #name f) = SOME (s + 1, s + 1) then
                if guarded andalso List.exists (fn (_, t) => isRefTy t) (#params f) then left "refs-left"
                else if specialise andalso not (null (staticParams f)) then left "static-left"
                else if guarded andalso
                        (case StampTable.find (owner, #name f) of
                           SOME h => h >= 0 andalso isSome (StampTable.find (!inlinable, h))
                         | NONE => false)
                then left "small-left"
                else if guarded andalso StampTable.find (owner, #name f) = SOME ~1 then left "top-left"
                else if guarded andalso isSumTy (#result f) andalso not (isSome (StampTable.find (tail, #name f)))
                then left "sum-left"
                else if guarded andalso not (List.exists (fn (_, t) => isRealTy t) (#params f)) then left "real-left"
                else if guarded andalso general > homes then left "homes-left"
                else (StampTable.insert (!once, #name f, SOME f); StampTable.insert (!loopFuns, #name f, ()); true)
              else false
          | NONE => false
        end
      val () =
        if not inline then ()
        else
          List.app (fn Funs fs =>
                         List.app (fn f =>
                                     if size (#body f) <= inlineLimit f andalso not (names (#name f, #body f))
                                        andalso not (raises (#body f)) andalso not (functorFun f)
                                     then StampTable.insert (!inlinable, #name f, f) else ()) fs
                     | _ => ()) p
      (* called once in the program, where every use is in it (usedHere) *)
      val () =
        if not inline orelse not some then ()
        else
          let val sites = if loopifying then callSites p else (StampTable.table 1, StampTable.table 1)
          in
            List.app (fn Funs [f] =>
                           if onceOn andalso usedHere (#name f) andalso calledOnce (#name f) andalso not (names (#name f, #body f)) andalso not (functorFun f)
                           then StampTable.insert (!once, #name f, SOME f)
                           else if loopifying andalso usedHere (#name f) andalso not (functorFun f) then ignore (loopCandidate (uses, sites) f)
                           else ()
                       | Funs fs => if onceOn then List.app (fn f => StampTable.insert (!once, #name f, SOME f)) (groupOnce (fn g => usedHere g andalso calledOnce g) fs)
                                    else ()
                       | _ => ()) p
          end
      val () = equalities := equality
      val () = exnGlobals := exnGlobalsOf p
      val () = List.app (fn Funs fs => List.app (fn f => StampTable.insert (!globalFuns, #name f, List.length (#params f))) fs | _ => ()) p
      val () = List.app (fn Val (g, _, _) => StampTable.insert (!later, g, ())
                          | Funs fs => List.app (fn f => StampTable.insert (!later, #name f, ())) fs
                          | Do (gs, _) => List.app (fn (g, _) => StampTable.insert (!later, g, ())) gs) p
      fun made g = StampTable.remove (!later, g)
      (* each definition may grow by inlining by the level's part of its
         size (growth): at -O1 about its size, since twice that ran the
         compiler no faster, in more code *)
      fun simplify e = (budget := budgetOf (size e); here := (Source.noSpan, []); inHandler := 0; rounds (roundsN, e))
      (* a definition's value is made with a continuation (Lower), not
         returned: a call in its tail is none, and a function put there keeps
         the frame of the code around it, as at -O0 (a copy's declarations
         are definitions; check-levels) *)
      fun simplifyDef e =
        (roundParams := []; budget := budgetOf (size e); here := (Source.noSpan, []); inHandler := 1; rounds (roundsN, e))
      (* whether e calls a function called once that was put where its call
         was *)
      val callsPlaced : exp -> bool =
        existsRhs (fn App (Global (g, _), _) => (case StampTable.find (!once, g) of SOME NONE => true | _ => false) | _ => false)
      (* a function is put where it is called as it is simplified, where it
         still may be, and specialised as it is, where it may be *)
      fun fundef (f as {name, tyvars, params, body, ...} : fundef) =
        let
          val () = roundParams := params
          val () = currentDepth := (case StampTable.find (!closureDepth, name) of SOME d => d | NONE => 0)
          val () = currentChain := getOpt (StampTable.find (!fspecChain, name), [])
          val () = currentFun := name
          (* a function called once, left a function in a polymorphic one,
             goes in, in a round more, where that one is not small without
             it (leftToCopies) *)
          val () = (leaving := (!fspecOn andalso onceOn andalso not (null tyvars)); left := false)
          val f' = withBody (f, simplify body)
          val f' = if !left andalso (leaving := false; size (#body f') > inlineLimit f')
                   then withBody (f, rounds (1, #body f'))
                   else f'
          val () = leaving := false
          val () = currentFun := ~1
          val () = currentDepth := 0
          val () = currentChain := []
        in
          (* a static parameter of function type that simplifying shows
             (its call of itself gives it on through a tuple, say): the
             guard above again, the loop left to specialisation *)
          if isSome (StampTable.find (!loopFuns, name)) andalso isSome (onceOf name) andalso specialise
             andalso not (null (staticParams f'))
          then (StampTable.removeRange (!loopFuns, name, name + 1); StampTable.removeRange (!once, name, name + 1);
                if isSome (StampTable.find (judged, name)) then () else (StampTable.insert (judged, name, ()); loopCount "static-left"))
          else if isSome (onceOf name) then StampTable.insert (!once, name, SOME f') else ();
          (* small once simplified, whatever it was before (performance
             M8: a worker's body shrinks by the copies of its parameters;
             the measure of three sizes for the functions that call something
             found the compiler compiling itself 2% slower for this, in 5%
             more code, and MLton's programs allocating 3 to 7% less) *)
          if inline andalso size (#body f') <= inlineLimit f' andalso not (names (name, #body f'))
             andalso (isSome (StampTable.find (!inlinable, name)) orelse not (raises (#body f')))
             andalso not (functorFun f')
          then StampTable.insert (!inlinable, name, f')
          else
            (* small before and not now: what it was is put where it is
               called, but where a function called once went into it, which
               each such copy would call again and so keep *)
            (if isSome (StampTable.find (!inlinable, name)) andalso callsPlaced (#body f) then StampTable.remove (!inlinable, name) else ();
             if inline andalso sizeAtMost (#body f', takerLimit f') andalso not (names (name, #body f')) andalso not (raises (#body f'))
                andalso not (functorFun f')
             then (case calledParams f' of [] => () | is => StampTable.insert (!takers, name, (f', is)))
             else ());
          if specialise andalso size (#body f') <= !specialiseSize then
            (case staticParams f' of
               [] => ()
             | is => StampTable.insert (!specialisable, name, (f', is, names (name, #body f'))))
          else ();
          f'
        end
      (* Each definition as it is made, with the copies its calls made,
         checked by MidLint in the program it was taken from and the copies
         made before it, at level 2 (simplify-def; linting roadmap, E9): a
         breach is found where it was made *)
      val context = if Pass.linting' 2 then SOME (MidLint.context p) else NONE
      fun check group =
        case context of
          SOME c => (Pass.checkAt ("simplify-def", 2) (MidLint.checkIn c) group; MidLint.extend c group)
        | NONE => ()
      (* the copies made by one round of drain, called once there or in the
         definition d they were made for (where a lambda's copy, liftedOf,
         is called from the copy of the function it was given to, which
         calls itself: psdes-random's round function): put in once as the
         members of a group are, above. A copy of specialisation, which a
         later definition may call too, keeps its definition, where shake
         takes it if none does. *)
      fun copiesOnce (d, fs) =
        if not inline orelse not onceOn orelse not some then ()
        else
          let val uses = globalUses [d, Funs fs]
          in List.app (fn f => StampTable.insert (!once, #name f, SOME f))
                      (groupOnce (fn g => StampTable.find (uses, g) = SOME (1, 1)) fs)
          end
      (* the copies a definition's calls made, simplified -- which may make
         more -- as one group before it *)
      fun withCopies d =
        let
          fun drain acc =
            case !pendingCopies @ !pendingEqs of
              [] => acc
            | fs => (copiesOnce (d, List.rev (!pendingCopies));
                     pendingCopies := []; pendingEqs := []; drain (List.map fundef (List.rev fs) @ acc))
          val group = case drain [] of
                        [] => [d]
                      | fs => [Funs fs, d]
        in
          check group; group
        end
      (* the constant a definition's expression comes to, where it is one
         that is no value of the heap (constants, above) *)
      fun constantOf e =
        case e of
          Mark (_, e) => constantOf e
        | Return (Atom (a as Const (c, _))) =>
            (case c of
               Literal.CInt _ => SOME a
             | Literal.CWord _ => SOME a
             | Literal.CChar _ => SOME a
             | _ => NONE)
        | Return (Atom (a as Con0 _)) => SOME a
        | _ => NONE
      fun simplified d =
        withCopies (case d of
                      Val (g, s as (tvs, _), e) =>
                        let val e' = simplifyDef e
                        in
                          case (tvs, constantOf e') of
                            ([], SOME a) => if spend () then StampTable.insert (!constants, g, a) else ()
                          | _ => ();
                          made g;
                          Val (g, s, e')
                        end
                    | Funs fs => (List.app (fn f => made (#name f)) fs; Funs (List.map fundef fs))
                    | Do (gs, e) =>
                        (* a call in a Do may come before a global its
                           callee reads is set: none is shared *)
                        let
                          val () = Cse.calls := false
                          val e' = simplifyDef e
                        in Cse.calls := true; List.app (fn (g, _) => made g) gs; Do (gs, e') end)
      val p' = List.concat (List.map simplified p)
      val () =
        if loopifying andalso !loopStats then
          TextIO.output (TextIO.stdErr,
                         String.concatWith " "
                           ("loopify:" :: List.concat (List.map (fn w => [w, Int.toString (getOpt (StringMap.find (!loopCounts, w), 0))])
                                                                ["A-tail", "A-nontail", "refs-left", "static-left", "small-left",
                                                                 "top-left", "sum-left", "real-left", "homes-left"]))
                         ^ "\n")
        else ()
      (* the constants a unit after this one may name, for its basis *)
      val () =
        case (if !Pass.whole then NONE else !Pass.laterNames) of
          NONE => ()
        | SOME later => StampTable.app (fn (g, a) => if later g then StampTable.insert (!constantsBefore, g, a) else ()) (!constants)
      val () = forget ()
    in
      p'
    end
end
