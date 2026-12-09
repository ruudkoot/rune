(* Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R),
   CLP(FD), and CHR (pl_solvers_sig.sml).

   Implements: PL_SOLVERS *)
structure PlSolvers : PL_SOLVERS =
struct
  type mark = {
    clpb : int,
    clpq : int,
    clpr : int,
    clpfd : int,
    chr : int
  }

  datatype fd_bool_op =
      FdNot
    | FdAnd
    | FdOr
    | FdXor
    | FdImp
    | FdEquiv

  type fd_info = {
    domain : FdDomain.t,
    min : FdDomain.bound,
    max : FdDomain.bound,
    size : IntInf.int option,
    degree : int
  }

  datatype fdset_op =
      FdSetUnion of FdDomain.t * FdDomain.t
    | FdSetInter of FdDomain.t * FdDomain.t
    | FdSetDiff of FdDomain.t * FdDomain.t
    | FdSetComplement of FdDomain.t
    | FdSetAddElem of FdDomain.t * IntInf.int
    | FdSetDelElem of FdDomain.t * IntInf.int
    | FdSetInterval of FdDomain.bound * FdDomain.bound
    | FdSetFromList of IntInf.int list

  exception SolverError of PlTerm.term

  type chr_entry = {
    id : int,
    functorId : int,
    args : PlTerm.term vector,
    alive : bool ref
  }

  datatype chr_undo =
      ChrUndoAdd of int
    | ChrUndoKill of int
    | ChrUndoHist of string

  type state = {
    active : bool ref,
    (* CLP(B) *)
    bddMgr : Bdd.manager,
    clpbStore : Bdd.node ref,
    clpbTrail : Bdd.node list ref,
    clpbTrailLen : int ref,
    clpbNextVar : int ref,
    clpbVidToBdd : (int * Bdd.var) list ref,
    clpbBddToTerm : PlTerm.term option array ref,
    (* CLP(Q) & CLP(R) *)
    clpq : RationalSimplex.state,
    clpr : FloatSimplex.state,
    (* CLP(FD) *)
    clpfd : FdSolver.store,
    (* CHR *)
    chrEntries : chr_entry option array ref,
    chrNextId : int ref,
    chrHistory : string list array,
    chrTrail : chr_undo list ref,
    chrTrailLen : int ref,
    (* Integer handle marks *)
    marks : mark option array ref,
    markCount : int ref
  }

  val histBuckets = 257

  fun hashStr (s : string) : int =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then Word.toInt (Word.mod (h, Word.fromInt histBuckets))
        else
          let val c = Word.fromInt (Char.ord (String.sub (s, i))) in
            go (i + 1, Word.* (Word.xorb (h, c), 0w16777619))
          end
    in
      go (0, 0w2166136261)
    end

  fun create () : state =
    let
      val mgr = Bdd.create ()
    in
      {active = ref false,
       bddMgr = mgr,
       clpbStore = ref (Bdd.one mgr),
       clpbTrail = ref [],
       clpbTrailLen = ref 0,
       clpbNextVar = ref 0,
       clpbVidToBdd = ref [],
       clpbBddToTerm = ref (Array.array (32, NONE)),
       clpq = RationalSimplex.create (),
       clpr = FloatSimplex.create (),
       clpfd = FdSolver.create (),
       chrEntries = ref (Array.array (32, NONE)),
       chrNextId = ref 0,
       chrHistory = Array.array (histBuckets, []),
       chrTrail = ref [],
       chrTrailLen = ref 0,
       marks = ref (Array.array (32, NONE)),
       markCount = ref 0}
    end

  fun isActive (st : state) : bool = !(#active st)
  fun touch (st : state) : unit = #active st := true

  (* ---- ISO error helpers ---- *)

  fun atomT (plSt : PlTerm.state, name : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms plSt, name))

  fun str2 (plSt : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms plSt, name)
      val fid = PlTerm.internFunctor (PlTerm.functors plSt, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun errDomain (plSt : PlTerm.state, dom : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise SolverError (str2 (plSt, "error", str2 (plSt, "domain_error", atomT (plSt, dom), culprit), atomT (plSt, ctx)))

  fun errType (plSt : PlTerm.state, ty : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise SolverError (str2 (plSt, "error", str2 (plSt, "type_error", atomT (plSt, ty), culprit), atomT (plSt, ctx)))

  (* ---- Synchronized trail checkpoints ---- *)

  fun checkpointAll (st : state) : mark =
    {clpb = !(#clpbTrailLen st),
     clpq = RationalSimplex.checkpoint (#clpq st),
     clpr = FloatSimplex.checkpoint (#clpr st),
     clpfd = FdSolver.checkpoint (#clpfd st),
     chr = !(#chrTrailLen st)}

  fun removeOneKey (key : string, xs : string list) : string list =
    case xs of
      [] => []
    | x :: rest => if x = key then rest else x :: removeOneKey (key, rest)

  fun restoreChr (st : state, targetLen : int) : unit =
    let
      fun undo () =
        if !(#chrTrailLen st) <= targetLen then ()
        else
          case !(#chrTrail st) of
            [] => #chrTrailLen st := 0
          | action :: rest =>
              (#chrTrail st := rest;
               #chrTrailLen st := !(#chrTrailLen st) - 1;
               (case action of
                  ChrUndoAdd id =>
                    let val arr = !(#chrEntries st) in
                      if id >= 0 andalso id < Array.length arr then
                        Array.update (arr, id, NONE)
                      else ()
                    end
                | ChrUndoKill id =>
                    let val arr = !(#chrEntries st) in
                      if id >= 0 andalso id < Array.length arr then
                        (case Array.sub (arr, id) of
                           SOME e => #alive e := true
                         | NONE => ())
                      else ()
                    end
                | ChrUndoHist key =>
                    let
                      val h = hashStr key
                      val bucket = Array.sub (#chrHistory st, h)
                    in
                      Array.update (#chrHistory st, h, removeOneKey (key, bucket))
                    end);
               undo ())
    in
      undo ()
    end

  fun restoreClpb (st : state, targetLen : int) : unit =
    let
      fun undo () =
        if !(#clpbTrailLen st) <= targetLen then ()
        else
          case !(#clpbTrail st) of
            [] => #clpbTrailLen st := 0
          | prevNode :: rest =>
              (#clpbTrail st := rest;
               #clpbTrailLen st := !(#clpbTrailLen st) - 1;
               #clpbStore st := prevNode;
               undo ())
    in
      undo ()
    end

  fun restoreAll (st : state, m : mark) : unit =
    (restoreClpb (st, #clpb m);
     RationalSimplex.restore (#clpq st, #clpq m);
     FloatSimplex.restore (#clpr st, #clpr m);
     FdSolver.restore (#clpfd st, #clpfd m);
     restoreChr (st, #chr m))

  fun growArray (arrRef : 'a option array ref, needed : int) : unit =
    let
      val old = !arrRef
      val n = Array.length old
    in
      if needed < n then ()
      else
        let
          fun nextCap c = if needed < c then c else nextCap (c * 2)
          val sz = nextCap (if n < 32 then 32 else n)
          val next = Array.array (sz, NONE)
          fun cp i =
            if i >= n then ()
            else (Array.update (next, i, Array.sub (old, i)); cp (i + 1))
        in
          cp 0;
          arrRef := next
        end
    end

  fun checkpointMark (st : state) : int =
    let
      val m = checkpointAll st
      val id = !(#markCount st)
      val () = #markCount st := id + 1
      val () = growArray (#marks st, id)
    in
      Array.update (!(#marks st), id, SOME m);
      id
    end

  fun restoreMark (st : state, id : int) : unit =
    let
      val arr = !(#marks st)
    in
      if id < 0 orelse id >= !(#markCount st) then ()
      else
        case Array.sub (arr, id) of
          SOME m =>
            (restoreAll (st, m);
             #markCount st := id)
        | NONE => ()
    end

  (* ---- CLP(B) ---- *)

  fun clpbVarId (st : state, plSt : PlTerm.state, t : PlTerm.term) : Bdd.var =
    case PlTerm.deref t of
      v as PlTerm.Var cell =>
        (case !cell of
           PlTerm.Unbound (vid, _, _) =>
             (case List.find (fn (id, _) => id = vid) (!(#clpbVidToBdd st)) of
                SOME (_, bv) => bv
              | NONE =>
                  let
                    val bv = !(#clpbNextVar st)
                    val () = #clpbNextVar st := bv + 1
                    val () = #clpbVidToBdd st := (vid, bv) :: !(#clpbVidToBdd st)
                    val () = growArray (#clpbBddToTerm st, bv)
                    val () = Array.update (!(#clpbBddToTerm st), bv, SOME v)
                  in
                    touch st;
                    bv
                  end)
         | PlTerm.Bound _ => errType (plSt, "variable", t, "clpb"))
    | other => errType (plSt, "variable", other, "clpb")

  fun clpbVarTerm (st : state, v : Bdd.var) : PlTerm.term option =
    let
      val arr = !(#clpbBddToTerm st)
    in
      if v < 0 orelse v >= Array.length arr then NONE
      else Array.sub (arr, v)
    end

  fun listToSml (plSt : PlTerm.state, t : PlTerm.term, ctx : string) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then List.rev acc
            else errType (plSt, "list", t, ctx)
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => errType (plSt, "list", t, ctx)
    in
      go (t, [])
    end

  fun clpbCompileFormula (st : state, plSt : PlTerm.state, t : PlTerm.term) : Bdd.node =
    let
      val mgr = #bddMgr st
      val () = touch st
      fun nameOfFid fid =
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors plSt, fid)
        in PlTerm.atomName (PlTerm.atoms plSt, aid) end

      fun parseCardRange rTerm =
        case PlTerm.deref rTerm of
          PlTerm.Int z =>
            let val k = IntInf.toInt z in (k, k) end
        | PlTerm.Str2 (fid, a, b) =>
            if nameOfFid fid = "-" then
              case (PlTerm.deref a, PlTerm.deref b) of
                (PlTerm.Int lo, PlTerm.Int hi) => (IntInf.toInt lo, IntInf.toInt hi)
              | _ => errDomain (plSt, "clpb_card_range", rTerm, "clpb")
            else errDomain (plSt, "clpb_card_range", rTerm, "clpb")
        | other => errDomain (plSt, "clpb_card_range", other, "clpb")

      fun extractVars vTerm =
        case PlTerm.deref vTerm of
          PlTerm.Var _ => [clpbVarId (st, plSt, vTerm)]
        | PlTerm.Atom aid =>
            if aid = PlTerm.atomNil then []
            else errDomain (plSt, "clpb_variable", vTerm, "clpb")
        | PlTerm.List _ =>
            List.map (fn x => clpbVarId (st, plSt, x)) (listToSml (plSt, vTerm, "clpb"))
        | other => errDomain (plSt, "clpb_variable", other, "clpb")

      fun compile expr =
        case PlTerm.deref expr of
          PlTerm.Int z =>
            if z = IntInf.fromInt 0 then Bdd.zero mgr
            else if z = IntInf.fromInt 1 then Bdd.one mgr
            else errDomain (plSt, "clpb_expr", expr, "clpb")
        | v as PlTerm.Var _ =>
            Bdd.var (mgr, clpbVarId (st, plSt, v))
        | PlTerm.Str1 (fid, a1) =>
            (case nameOfFid fid of
               "~" => Bdd.neg (mgr, compile a1)
             | "v" => compile a1
             | "+" =>
                 let val es = List.map compile (listToSml (plSt, a1, "clpb")) in
                   List.foldl (fn (n, acc) => Bdd.disj (mgr, acc, n)) (Bdd.zero mgr) es
                 end
             | "*" =>
                 let val es = List.map compile (listToSml (plSt, a1, "clpb")) in
                   List.foldl (fn (n, acc) => Bdd.conj (mgr, acc, n)) (Bdd.one mgr) es
                 end
             | _ => errDomain (plSt, "clpb_expr", expr, "clpb"))
        | PlTerm.Str2 (fid, a1, a2) =>
            (case nameOfFid fid of
               "*" => Bdd.conj (mgr, compile a1, compile a2)
             | "+" => Bdd.disj (mgr, compile a1, compile a2)
             | "#" => Bdd.xor (mgr, compile a1, compile a2)
             | "=:=" => Bdd.iff (mgr, compile a1, compile a2)
             | "=\\=" => Bdd.xor (mgr, compile a1, compile a2)
             | "=<" => Bdd.imp (mgr, compile a1, compile a2)
             | "<" => Bdd.conj (mgr, Bdd.neg (mgr, compile a1), compile a2)
             | ">=" => Bdd.imp (mgr, compile a2, compile a1)
             | ">" => Bdd.conj (mgr, compile a1, Bdd.neg (mgr, compile a2))
             | "^" => Bdd.exists (mgr, extractVars a1, compile a2)
             | "card" =>
                 let
                   val ranges = List.map parseCardRange (listToSml (plSt, a1, "clpb"))
                   val nodes = List.map compile (listToSml (plSt, a2, "clpb"))
                 in
                   Bdd.card (mgr, ranges, nodes)
                 end
             | _ => errDomain (plSt, "clpb_expr", expr, "clpb"))
        | other => errDomain (plSt, "clpb_expr", other, "clpb")
    in
      compile t
    end

  fun clpbSat (st : state, plSt : PlTerm.state, formula : PlTerm.term) : (Bdd.var * bool) list option =
    let
      val mgr = #bddMgr st
      val f = clpbCompileFormula (st, plSt, formula)
      val cur = !(#clpbStore st)
      val next = Bdd.conj (mgr, cur, f)
    in
      if Bdd.isZero (mgr, next) then NONE
      else
        (#clpbTrail st := cur :: !(#clpbTrail st);
         #clpbTrailLen st := !(#clpbTrailLen st) + 1;
         #clpbStore st := next;
         SOME (Bdd.impliedUnits (mgr, next)))
    end

  fun clpbTaut (st : state, plSt : PlTerm.state, formula : PlTerm.term) : bool option =
    let
      val mgr = #bddMgr st
      val f = clpbCompileFormula (st, plSt, formula)
      val s = !(#clpbStore st)
    in
      if Bdd.isZero (mgr, Bdd.conj (mgr, s, Bdd.neg (mgr, f))) then SOME true
      else if Bdd.isZero (mgr, Bdd.conj (mgr, s, f)) then SOME false
      else NONE
    end

  fun effectiveClpbNode (st : state, plSt : PlTerm.state, formulaOpt : PlTerm.term option) : Bdd.node =
    let
      val mgr = #bddMgr st
      val s = !(#clpbStore st)
    in
      case formulaOpt of
        NONE => s
      | SOME f => Bdd.conj (mgr, s, clpbCompileFormula (st, plSt, f))
    end

  fun clpbSatCount (st : state, plSt : PlTerm.state, vars : Bdd.var list,
                    formulaOpt : PlTerm.term option) : IntInf.int =
    let
      val node = effectiveClpbNode (st, plSt, formulaOpt)
    in
      Bdd.satCount (#bddMgr st, vars, node)
    end

  fun clpbWeightedMax (st : state, plSt : PlTerm.state,
                       weights : (Bdd.var * IntInf.int) list,
                       formulaOpt : PlTerm.term option)
                      : (IntInf.int * (Bdd.var * bool) list) option =
    let
      val node = effectiveClpbNode (st, plSt, formulaOpt)
    in
      Bdd.weightedMax (#bddMgr st, weights, node)
    end

  fun clpbLabelOne (st : state, plSt : PlTerm.state,
                    formulaOpt : PlTerm.term option) : (Bdd.var * bool) list option =
    let
      val node = effectiveClpbNode (st, plSt, formulaOpt)
    in
      Bdd.satOne (#bddMgr st, node)
    end

  fun clpbModels (st : state, plSt : PlTerm.state, vars : Bdd.var list,
                  formulaOpt : PlTerm.term option, limitOpt : int option)
                 : (Bdd.var * bool) list list =
    let
      val node = effectiveClpbNode (st, plSt, formulaOpt)
      val acc : (Bdd.var * bool) list list ref = ref []
      val cnt = ref 0
      exception StopEnum
      fun step (m, ()) =
        (acc := m :: !acc;
         cnt := !cnt + 1;
         case limitOpt of
           SOME lim => if !cnt >= lim then raise StopEnum else ()
         | NONE => ())
      val () =
        (Bdd.foldModels (#bddMgr st, vars, node) step ())
        handle StopEnum => ()
    in
      List.rev (!acc)
    end

  fun clpbImpliedUnits (st : state) : (Bdd.var * bool) list =
    Bdd.impliedUnits (#bddMgr st, !(#clpbStore st))

  (* ---- CLP(Q) ---- *)

  fun clpqFreshVar (st : state) = (touch st; RationalSimplex.freshVar (#clpq st))
  fun clpqAdd (st : state, lin, rel) = (touch st; RationalSimplex.addConstraint (#clpq st, lin, rel))
  fun clpqEntailed (st : state, lin, rel) = RationalSimplex.entailed (#clpq st, lin, rel)
  fun clpqInf (st : state, lin) = RationalSimplex.inf (#clpq st, lin)
  fun clpqSup (st : state, lin) = RationalSimplex.sup (#clpq st, lin)
  fun clpqMinimize (st : state, lin) = (touch st; RationalSimplex.minimize (#clpq st, lin))
  fun clpqMaximize (st : state, lin) = (touch st; RationalSimplex.maximize (#clpq st, lin))
  fun clpqBbInf (st : state, intVars, lin, eps) = RationalSimplex.bbInf (#clpq st, intVars, lin, eps)
  fun clpqProject (st : state, keepVars) = RationalSimplex.project (#clpq st, keepVars)
  fun clpqFixed (st : state, v) = RationalSimplex.fixedValue (#clpq st, v)

  (* ---- CLP(R) ---- *)

  fun clprFreshVar (st : state) = (touch st; FloatSimplex.freshVar (#clpr st))
  fun clprAdd (st : state, lin, rel) = (touch st; FloatSimplex.addConstraint (#clpr st, lin, rel))
  fun clprEntailed (st : state, lin, rel) = FloatSimplex.entailed (#clpr st, lin, rel)
  fun clprInf (st : state, lin) = FloatSimplex.inf (#clpr st, lin)
  fun clprSup (st : state, lin) = FloatSimplex.sup (#clpr st, lin)
  fun clprMinimize (st : state, lin) = (touch st; FloatSimplex.minimize (#clpr st, lin))
  fun clprMaximize (st : state, lin) = (touch st; FloatSimplex.maximize (#clpr st, lin))
  fun clprBbInf (st : state, intVars, lin, eps) = FloatSimplex.bbInf (#clpr st, intVars, lin, eps)
  fun clprProject (st : state, keepVars) = FloatSimplex.project (#clpr st, keepVars)
  fun clprFixed (st : state, v) = FloatSimplex.fixedValue (#clpr st, v)

  (* ---- CLP(FD) ---- *)

  fun clpfdNewVar (st : state, dom) = (touch st; FdSolver.freshVar (#clpfd st, dom))
  fun clpfdDomain (st : state, v) = FdSolver.domain (#clpfd st, v)
  fun clpfdIn (st : state, v, dom) = (touch st; FdSolver.constrainDomain (#clpfd st, v, dom))
  fun clpfdLinear (st : state, terms, rel, rhs) = (touch st; FdSolver.linear (#clpfd st, terms, rel, rhs))
  fun clpfdMul (st : state, x, y, z) = (touch st; FdSolver.mul (#clpfd st, x, y, z))
  fun clpfdDivMod (st : state, x, y, q, r) = (touch st; FdSolver.divMod (#clpfd st, x, y, q, r))
  fun clpfdQuotRem (st : state, x, y, q, r) = (touch st; FdSolver.quotRem (#clpfd st, x, y, q, r))
  fun clpfdAbs (st : state, x, y) = (touch st; FdSolver.absVal (#clpfd st, x, y))
  fun clpfdReify (st : state, b, pos, neg) = (touch st; FdSolver.reify (#clpfd st, b, pos, neg))
  fun clpfdReifyLinear (st : state, b, terms, rel, rhs) = (touch st; FdSolver.reifyLinear (#clpfd st, b, terms, rel, rhs))
  fun clpfdReifyDomain (st : state, b, x, dom) = (touch st; FdSolver.reifyDomain (#clpfd st, b, x, dom))

  fun clpfdBool (st : state, opKind : fd_bool_op, vars : FdSolver.var list) : bool =
    (touch st;
     case (opKind, vars) of
       (FdNot, [x, y]) => FdSolver.boolNot (#clpfd st, x, y)
     | (FdAnd, [r, x, y]) => FdSolver.boolAnd (#clpfd st, r, x, y)
     | (FdOr, [r, x, y]) => FdSolver.boolOr (#clpfd st, r, x, y)
     | (FdXor, [r, x, y]) => FdSolver.boolXor (#clpfd st, r, x, y)
     | (FdImp, [r, x, y]) => FdSolver.boolImp (#clpfd st, r, x, y)
     | (FdEquiv, [r, x, y]) => FdSolver.boolEquiv (#clpfd st, r, x, y)
     | _ => false)

  fun clpfdAllDifferent (st : state, vars) = (touch st; FdSolver.allDifferent (#clpfd st, vars))
  fun clpfdAllDistinct (st : state, vars) = (touch st; FdSolver.allDistinct (#clpfd st, vars))
  fun clpfdGcc (st : state, vars, counts, closed) = (touch st; FdSolver.globalCardinality (#clpfd st, vars, counts, closed))
  fun clpfdElement (st : state, idx, arr, valVar) = (touch st; FdSolver.element (#clpfd st, idx, arr, valVar))
  fun clpfdTuplesIn (st : state, rows, tuples) = (touch st; FdSolver.tuplesIn (#clpfd st, rows, tuples))
  fun clpfdCumulative (st : state, tasks, limit) = (touch st; FdSolver.cumulative (#clpfd st, tasks, limit))
  fun clpfdCircuit (st : state, succs) = (touch st; FdSolver.circuit (#clpfd st, succs))
  fun clpfdAutomaton (st : state, vars, s0, accs, trans) = (touch st; FdSolver.automaton (#clpfd st, vars, s0, accs, trans))
  fun clpfdLexChain (st : state, rows) = (touch st; FdSolver.lexChain (#clpfd st, rows))

  fun clpfdLabelAll (st : state, opts, limitOpt : int option) : (FdSolver.var * IntInf.int) list list =
    let
      val sols : (FdSolver.var * IntInf.int) list list ref = ref []
      val cnt = ref 0
      fun onSol sol =
        (sols := sol :: !sols;
         cnt := !cnt + 1;
         case limitOpt of
           SOME lim => !cnt < lim
         | NONE => true)
    in
      FdSolver.label (#clpfd st, opts) onSol;
      List.rev (!sols)
    end

  fun clpfdLabelNext (st : state, opts : {vars : FdSolver.var list, sel : FdSolver.var_sel,
                                          ord : FdSolver.val_ord, obj : FdSolver.obj})
                     : (FdSolver.var * IntInf.int) list option =
    let
      val best : (FdSolver.var * IntInf.int) list option ref = ref NONE
      fun onSol sol =
        (best := SOME sol;
         case #obj opts of
           FdSolver.NoObj => false
         | _ => true)
    in
      FdSolver.label (#clpfd st, opts) onSol;
      !best
    end

  fun clpfdFdSetOp (opKind : fdset_op) : FdDomain.t =
    case opKind of
      FdSetUnion (a, b) => FdDomain.union (a, b)
    | FdSetInter (a, b) => FdDomain.inter (a, b)
    | FdSetDiff (a, b) => FdDomain.diff (a, b)
    | FdSetComplement a => FdDomain.complement a
    | FdSetAddElem (a, x) => FdDomain.addElement (a, x)
    | FdSetDelElem (a, x) => FdDomain.delElement (a, x)
    | FdSetInterval (lo, hi) => FdDomain.interval (lo, hi)
    | FdSetFromList xs => FdDomain.fromList xs

  fun clpfdInfo (st : state, v : FdSolver.var) : fd_info =
    let
      val d = FdSolver.domain (#clpfd st, v)
    in
      {domain = d,
       min = FdDomain.min d,
       max = FdDomain.max d,
       size = FdDomain.size d,
       degree = FdSolver.degree (#clpfd st, v)}
    end

  (* ---- Trail-reversible CHR store & propagation history ---- *)

  fun pushChrUndo (st : state, act : chr_undo) : unit =
    (#chrTrail st := act :: !(#chrTrail st);
     #chrTrailLen st := !(#chrTrailLen st) + 1)

  fun chrStoreAdd (st : state, functorId : int, args : PlTerm.term vector) : int =
    let
      val () = touch st
      val id = !(#chrNextId st)
      val () = #chrNextId st := id + 1
      val () = growArray (#chrEntries st, id)
      val entry : chr_entry = {id = id, functorId = functorId, args = args, alive = ref true}
    in
      Array.update (!(#chrEntries st), id, SOME entry);
      pushChrUndo (st, ChrUndoAdd id);
      id
    end

  fun chrStoreKill (st : state, id : int) : bool =
    let
      val arr = !(#chrEntries st)
    in
      if id < 0 orelse id >= Array.length arr then false
      else
        case Array.sub (arr, id) of
          SOME e =>
            if !(#alive e) then
              (touch st;
               #alive e := false;
               pushChrUndo (st, ChrUndoKill id);
               true)
            else false
        | NONE => false
    end

  fun chrStoreAlive (st : state, id : int) : bool =
    let
      val arr = !(#chrEntries st)
    in
      if id < 0 orelse id >= Array.length arr then false
      else
        case Array.sub (arr, id) of
          SOME e => !(#alive e)
        | NONE => false
    end

  fun chrStoreGet (st : state, id : int) : (int * PlTerm.term vector) option =
    let
      val arr = !(#chrEntries st)
    in
      if id < 0 orelse id >= Array.length arr then NONE
      else
        case Array.sub (arr, id) of
          SOME e => if !(#alive e) then SOME (#functorId e, #args e) else NONE
        | NONE => NONE
    end

  fun chrStoreLookup (st : state, functorId : int) : (int * PlTerm.term vector) list =
    let
      val arr = !(#chrEntries st)
      val n = !(#chrNextId st)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case Array.sub (arr, i) of
            SOME e =>
              if !(#alive e) andalso #functorId e = functorId then
                go (i + 1, (#id e, #args e) :: acc)
              else go (i + 1, acc)
          | NONE => go (i + 1, acc)
    in
      go (0, [])
    end

  fun chrStoreAll (st : state) : (int * int * PlTerm.term vector) list =
    let
      val arr = !(#chrEntries st)
      val n = !(#chrNextId st)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case Array.sub (arr, i) of
            SOME e =>
              if !(#alive e) then
                go (i + 1, (#id e, #functorId e, #args e) :: acc)
              else go (i + 1, acc)
          | NONE => go (i + 1, acc)
    in
      go (0, [])
    end

  fun makeHistoryKey (ruleName : string, ids : int list) : string =
    ruleName ^ ":" ^ String.concatWith "," (List.map Int.toString ids)

  fun chrHistoryCheckAdd (st : state, ruleName : string, ids : int list) : bool =
    let
      val key = makeHistoryKey (ruleName, ids)
      val h = hashStr key
      val bucket = Array.sub (#chrHistory st, h)
    in
      if List.exists (fn k => k = key) bucket then false
      else
        (touch st;
         Array.update (#chrHistory st, h, key :: bucket);
         pushChrUndo (st, ChrUndoHist key);
         true)
    end
end
