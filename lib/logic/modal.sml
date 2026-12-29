(* Propositional and multi-modal logics (K, T, D, B, K4, S4, S5, K_n):
   Kripke semantic tableaux with subset/ancestor blocking returning closed
   proofs or finite Kripke countermodels, plus Standard Translation to FOL
   (docs/plans/lib/logic.md, M11). *)

(* Implements: MODAL *)
structure Modal :> MODAL =
struct
  datatype logic_system =
      SysK
    | SysT
    | SysD
    | SysB
    | SysK4
    | SysS4
    | SysS5
    | SysMultiK

  datatype formula =
      MTop
    | MBot
    | MVar of string
    | MNot of formula
    | MAnd of formula * formula
    | MOr of formula * formula
    | MImpl of formula * formula
    | MIff of formula * formula
    | MBox of string * formula
    | MDiamond of string * formula

  type kripke_model = {
    worlds : int list,
    relations : (string * int * int) list,
    valuation : (int * string list) list,
    rootWorld : int
  }

  datatype tableau_proof =
      TClosed of {world : int, atom : string}
    | TAlpha of string * tableau_proof
    | TBeta of string * tableau_proof * tableau_proof
    | TBlocked of {world : int, ancestor : int}

  type tableau_budget = {maxWorlds : int, maxNodes : int, maxDepth : int}

  datatype decide_result =
      Valid of tableau_proof
    | Countermodel of kripke_model
    | BudgetExhausted of string

  type modal_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option,
    boxSyms : (string * Signature.symbol_id) list,
    diamondSyms : (string * Signature.symbol_id) list
  }

  val defaultBudget : tableau_budget = {
    maxWorlds = 256,
    maxNodes = 50000,
    maxDepth = 256
  }

  structure EdgeSet = OrdSetFn(struct
    type ord_key = string * int * int
    fun compare ((a1, u1, v1), (a2, u2, v2)) =
      case String.compare (a1, a2) of
        EQUAL =>
          (case Int.compare (u1, u2) of
             EQUAL => Int.compare (v1, v2)
           | ord => ord)
      | ord => ord
  end)

  structure AgentWorldMap = OrdMapFn(struct
    type ord_key = string * int
    fun compare ((a1, w1), (a2, w2)) =
      case String.compare (a1, a2) of
        EQUAL => Int.compare (w1, w2)
      | ord => ord
  end)

  (* ---- Section 1: Term.t <-> Modal.formula Bridge ---- *)

  fun validateEncoding (ctx : string, enc : modal_encoding) : unit =
    let
      val s = #sign enc
      val p = #propSort enc
      val _ = Signature.sortName (s, p)

      fun checkSym (sym : Signature.symbol_id, ar : int, label : string) : unit =
        let
          val info = Signature.symbolInfo (s, sym)
          val expArgs = List.tabulate (ar, fn _ => p)
        in
          if #argSorts info <> expArgs orelse #resultSort info <> p then
            raise Signature.LogicError
              (ctx ^ ": symbol \"" ^ #name info ^ "\" (" ^ label ^ ") has invalid modal rank")
          else ()
        end

      fun checkOpt (NONE, _, _) = ()
        | checkOpt (SOME sym, ar, label) = checkSym (sym, ar, label)
    in
      checkOpt (#topSym enc, 0, "top");
      checkOpt (#botSym enc, 0, "bot");
      checkSym (#notSym enc, 1, "not");
      checkSym (#andSym enc, 2, "and");
      checkSym (#orSym enc, 2, "or");
      checkOpt (#implSym enc, 2, "impl");
      checkOpt (#iffSym enc, 2, "iff");
      List.app (fn (_, sym) => checkSym (sym, 1, "box")) (#boxSyms enc);
      List.app (fn (_, sym) => checkSym (sym, 1, "diamond")) (#diamondSyms enc)
    end

  fun findAgentBySym ([], _) = NONE
    | findAgentBySym ((ag, sym) :: rest, target : Signature.symbol_id) =
        if sym = target then SOME ag else findAgentBySym (rest, target)

  fun findSymByAgent ([], _) = NONE
    | findSymByAgent ((ag, sym) :: rest, target : string) =
        if ag = target then SOME sym else findSymByAgent (rest, target)

  fun fromTerm (enc : modal_encoding, tm : Term.t) : formula =
    let
      val () = validateEncoding ("Modal.fromTerm", enc)
      val s = #sign enc
      val pSort = #propSort enc
      val tmSort = Term.sortOf (s, tm)
      val () =
        if tmSort = pSort then ()
        else raise Signature.LogicError "Modal.fromTerm: term does not have propSort"

      fun go (node : Term.t) : formula =
        case node of
          Term.Var v =>
            if #index v = 0 then MVar (#name v)
            else MVar (#name v ^ "_" ^ Int.toString (#index v))
        | Term.App (sym, args) =>
            if #topSym enc = SOME sym andalso null args then MTop
            else if #botSym enc = SOME sym andalso null args then MBot
            else if sym = #notSym enc then
              (case args of
                 [a] => MNot (go a)
               | _ => raise Signature.LogicError "Modal.fromTerm: not expects 1 argument")
            else if sym = #andSym enc then
              (case args of
                 [a, b] => MAnd (go a, go b)
               | _ => raise Signature.LogicError "Modal.fromTerm: and expects 2 arguments")
            else if sym = #orSym enc then
              (case args of
                 [a, b] => MOr (go a, go b)
               | _ => raise Signature.LogicError "Modal.fromTerm: or expects 2 arguments")
            else if #implSym enc = SOME sym then
              (case args of
                 [a, b] => MImpl (go a, go b)
               | _ => raise Signature.LogicError "Modal.fromTerm: impl expects 2 arguments")
            else if #iffSym enc = SOME sym then
              (case args of
                 [a, b] => MIff (go a, go b)
               | _ => raise Signature.LogicError "Modal.fromTerm: iff expects 2 arguments")
            else
              (case findAgentBySym (#boxSyms enc, sym) of
                 SOME ag =>
                   (case args of
                      [a] => MBox (ag, go a)
                    | _ => raise Signature.LogicError "Modal.fromTerm: box expects 1 argument")
               | NONE =>
                   (case findAgentBySym (#diamondSyms enc, sym) of
                      SOME ag =>
                        (case args of
                           [a] => MDiamond (ag, go a)
                         | _ => raise Signature.LogicError "Modal.fromTerm: diamond expects 1 argument")
                    | NONE =>
                        raise Signature.LogicError
                          ("Modal.fromTerm: unrecognized modal symbol \""
                           ^ #name (Signature.symbolInfo (s, sym)) ^ "\"")))
    in
      go tm
    end

  fun toTerm (enc : modal_encoding, phi : formula) : Term.t =
    let
      val () = validateEncoding ("Modal.toTerm", enc)
      val pSort = #propSort enc
      val nodeBudget : int ref = ref Term.maxTermNodes

      fun charge (k : int) : unit =
        let
          val rem = !nodeBudget - k
        in
          if rem < 0 then
            raise Signature.LogicError "Modal.toTerm: resulting term exceeds Term.maxTermNodes"
          else
            nodeBudget := rem
        end

      fun go (depth : int, f : formula) : Term.t =
        if depth > Term.maxTermDepth then
          raise Signature.LogicError "Modal.toTerm: resulting term exceeds Term.maxTermDepth"
        else
          case f of
            MTop =>
              (case #topSym enc of
                 SOME sym => (charge 1; Term.App (sym, []))
               | NONE => raise Signature.LogicError "Modal.toTerm: topSym not configured")
          | MBot =>
              (case #botSym enc of
                 SOME sym => (charge 1; Term.App (sym, []))
               | NONE => raise Signature.LogicError "Modal.toTerm: botSym not configured")
          | MVar p => (charge 1; Term.Var (Term.mkVar (p, pSort)))
          | MNot a => (charge 1; Term.App (#notSym enc, [go (depth + 1, a)]))
          | MAnd (a, b) =>
              (charge 1; Term.App (#andSym enc, [go (depth + 1, a), go (depth + 1, b)]))
          | MOr (a, b) =>
              (charge 1; Term.App (#orSym enc, [go (depth + 1, a), go (depth + 1, b)]))
          | MImpl (a, b) =>
              (case #implSym enc of
                 SOME sym => (charge 1; Term.App (sym, [go (depth + 1, a), go (depth + 1, b)]))
               | NONE =>
                   (charge 2;
                    Term.App (#orSym enc,
                              [Term.App (#notSym enc, [go (depth + 2, a)]), go (depth + 1, b)])))
          | MIff (a, b) =>
              (case #iffSym enc of
                 SOME sym => (charge 1; Term.App (sym, [go (depth + 1, a), go (depth + 1, b)]))
               | NONE =>
                   let
                     val ab = go (depth + 1, MImpl (a, b))
                     val ba = go (depth + 1, MImpl (b, a))
                   in
                     charge 1;
                     Term.App (#andSym enc, [ab, ba])
                   end)
          | MBox (ag, a) =>
              (case findSymByAgent (#boxSyms enc, ag) of
                 SOME sym => (charge 1; Term.App (sym, [go (depth + 1, a)]))
               | NONE =>
                   (case findSymByAgent (#diamondSyms enc, ag) of
                      SOME dSym =>
                        (charge 3;
                         Term.App (#notSym enc,
                                   [Term.App (dSym,
                                              [Term.App (#notSym enc, [go (depth + 3, a)])])]))
                    | NONE =>
                        raise Signature.LogicError
                          ("Modal.toTerm: no box symbol registered for agent \"" ^ ag ^ "\"")))
          | MDiamond (ag, a) =>
              (case findSymByAgent (#diamondSyms enc, ag) of
                 SOME sym => (charge 1; Term.App (sym, [go (depth + 1, a)]))
               | NONE =>
                   (case findSymByAgent (#boxSyms enc, ag) of
                      SOME bSym =>
                        (charge 3;
                         Term.App (#notSym enc,
                                   [Term.App (bSym,
                                              [Term.App (#notSym enc, [go (depth + 3, a)])])]))
                    | NONE =>
                        raise Signature.LogicError
                          ("Modal.toTerm: no diamond symbol registered for agent \"" ^ ag ^ "\"")))
    in
      go (0, phi)
    end

  (* ---- Section 2: Kripke Semantics & Frame Verification ---- *)

  fun evalKripke (model : kripke_model, world : int, phi : formula) : bool =
    let
      val valMap : StringSet.set IntMap.map =
        List.foldl
          (fn ((vw, ps), acc) =>
             let
               val prev =
                 case IntMap.find (acc, vw) of
                   SOME s => s
                 | NONE => StringSet.empty
               val next = List.foldl (fn (p, s) => StringSet.add (s, p)) prev ps
             in
               IntMap.insert (acc, vw, next)
             end)
          IntMap.empty
          (#valuation model)

      val succMap : int list AgentWorldMap.map =
        List.foldr
          (fn ((a, u, v), acc) =>
             let
               val prev =
                 case AgentWorldMap.find (acc, (a, u)) of
                   SOME vs => vs
                 | NONE => []
             in
               AgentWorldMap.insert (acc, (a, u), v :: prev)
             end)
          AgentWorldMap.empty
          (#relations model)

      fun holdsProp (w : int, p : string) : bool =
        case IntMap.find (valMap, w) of
          SOME s => StringSet.member (s, p)
        | NONE => false

      fun succs (ag : string, w : int) : int list =
        case AgentWorldMap.find (succMap, (ag, w)) of
          SOME vs => vs
        | NONE => []

      fun eval (w : int, f : formula) : bool =
        case f of
          MTop => true
        | MBot => false
        | MVar p => holdsProp (w, p)
        | MNot a => not (eval (w, a))
        | MAnd (a, b) => eval (w, a) andalso eval (w, b)
        | MOr (a, b) => eval (w, a) orelse eval (w, b)
        | MImpl (a, b) => (not (eval (w, a))) orelse eval (w, b)
        | MIff (a, b) => eval (w, a) = eval (w, b)
        | MBox (ag, a) => List.all (fn v => eval (v, a)) (succs (ag, w))
        | MDiamond (ag, a) => List.exists (fn v => eval (v, a)) (succs (ag, w))
    in
      eval (world, phi)
    end

  fun verifyFrame (sys : logic_system, model : kripke_model) : bool =
    let
      val ws = #worlds model
      val rels = #relations model
      val wSet = IntSet.fromList ws
      val edgeSet = EdgeSet.fromList rels

      val validEndpoints =
        not (null ws)
        andalso List.all
          (fn (_, u, v) => IntSet.member (wSet, u) andalso IntSet.member (wSet, v))
          rels

      val agentsInRels =
        List.foldl (fn ((ag, _, _), acc) => StringSet.add (acc, ag)) StringSet.empty rels
      val agentsToCheck =
        case sys of
          SysK => []
        | SysMultiK => []
        | _ => StringSet.toList (StringSet.add (agentsInRels, ""))

      fun hasEdge (ag, u, v) = EdgeSet.member (edgeSet, (ag, u, v))

      fun isReflexive ag =
        List.all (fn w => hasEdge (ag, w, w)) ws

      fun isSerial ag =
        List.all (fn w => List.exists (fn v => hasEdge (ag, w, v)) ws) ws

      fun isSymmetric ag =
        List.all
          (fn (a, u, v) => a <> ag orelse hasEdge (ag, v, u))
          rels

      fun isTransitive ag =
        let
          val agRels = List.filter (fn (a, _, _) => a = ag) rels
        in
          List.all
            (fn (_, u, v) =>
               List.all
                 (fn (_, v2, w) => v <> v2 orelse hasEdge (ag, u, w))
                 agRels)
            agRels
        end
    in
      if not validEndpoints then false
      else
        case sys of
          SysK => true
        | SysMultiK => true
        | SysT => List.all isReflexive agentsToCheck
        | SysD => List.all isSerial agentsToCheck
        | SysB => List.all (fn ag => isReflexive ag andalso isSymmetric ag) agentsToCheck
        | SysK4 => List.all isTransitive agentsToCheck
        | SysS4 => List.all (fn ag => isReflexive ag andalso isTransitive ag) agentsToCheck
        | SysS5 =>
            List.all
              (fn ag => isReflexive ag andalso isSymmetric ag andalso isTransitive ag)
              agentsToCheck
    end

  fun verifyCountermodel (sys : logic_system, phi : formula, model : kripke_model) : bool =
    let
      val root = #rootWorld model
      val hasRoot = List.exists (fn w => w = root) (#worlds model)
    in
      hasRoot
      andalso verifyFrame (sys, model)
      andalso not (evalKripke (model, root, phi))
    end

  (* ---- Section 3: NNF Subformula Table & Tableau State ---- *)

  datatype sub_entry =
      STop
    | SBot
    | SPos of string
    | SNeg of string
    | SAnd of int * int
    | SOr of int * int
    | SBox of string * int
    | SDia of string * int

  fun compareSubEntry (a : sub_entry, b : sub_entry) : order =
    case (a, b) of
      (STop, STop) => EQUAL
    | (STop, _) => LESS
    | (_, STop) => GREATER
    | (SBot, SBot) => EQUAL
    | (SBot, _) => LESS
    | (_, SBot) => GREATER
    | (SPos s1, SPos s2) => String.compare (s1, s2)
    | (SPos _, _) => LESS
    | (_, SPos _) => GREATER
    | (SNeg s1, SNeg s2) => String.compare (s1, s2)
    | (SNeg _, _) => LESS
    | (_, SNeg _) => GREATER
    | (SAnd (a1, b1), SAnd (a2, b2)) =>
        (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord)
    | (SAnd _, _) => LESS
    | (_, SAnd _) => GREATER
    | (SOr (a1, b1), SOr (a2, b2)) =>
        (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord)
    | (SOr _, _) => LESS
    | (_, SOr _) => GREATER
    | (SBox (ag1, f1), SBox (ag2, f2)) =>
        (case String.compare (ag1, ag2) of EQUAL => Int.compare (f1, f2) | ord => ord)
    | (SBox _, _) => LESS
    | (_, SBox _) => GREATER
    | (SDia (ag1, f1), SDia (ag2, f2)) =>
        (case String.compare (ag1, ag2) of EQUAL => Int.compare (f1, f2) | ord => ord)

  structure SubEntryMap = OrdMapFn(struct
    type ord_key = sub_entry
    val compare = compareSubEntry
  end)

  type subformula_pool = {
    rootId : int,
    entries : sub_entry vector,
    agents : string list
  }

  val maxFormulaNodes : int = 50000
  val maxFormulaDepth : int = 512

  (* Build the hash-consed NNF subformula pool directly from `(rootPol, rootPhi)`
     in a single linear pass (using dual-polarity interning under `MIff` so nested
     biconditionals never blow up exponentially). *)
  fun buildSubformulaPool (rootPol : bool, rootPhi : formula) : subformula_pool =
    let
      val entryMapRef : int SubEntryMap.map ref = ref SubEntryMap.empty
      val revEntriesRef : sub_entry list ref = ref ([] : sub_entry list)
      val agentsRef : StringSet.set ref = ref StringSet.empty
      val nextIdRef : int ref = ref 0
      val visitsRef : int ref = ref 0

      fun checkVisit (depth : int) : unit =
        if depth > maxFormulaDepth then
          raise Signature.LogicError "Modal: formula depth exceeds maximum limit"
        else
          let
            val v = !visitsRef + 1
          in
            if v > maxFormulaNodes then
              raise Signature.LogicError "Modal: formula size exceeds maximum limit"
            else
              visitsRef := v
          end

      fun internEntry (entry : sub_entry) : int =
        case SubEntryMap.find (!entryMapRef, entry) of
          SOME id => id
        | NONE =>
            let
              val id = !nextIdRef
              val () =
                if id >= maxFormulaNodes then
                  raise Signature.LogicError "Modal: formula size exceeds maximum limit"
                else ()
              val () = nextIdRef := id + 1
              val () = entryMapRef := SubEntryMap.insert (!entryMapRef, entry, id)
              val () = revEntriesRef := entry :: !revEntriesRef
            in
              id
            end

      fun internBoth (depth : int, phi : formula) : int * int =
        let
          val () = checkVisit depth
        in
          case phi of
            MTop => (internEntry STop, internEntry SBot)
          | MBot => (internEntry SBot, internEntry STop)
          | MVar p => (internEntry (SPos p), internEntry (SNeg p))
          | MNot a =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
              in
                (fa, ta)
              end
          | MAnd (a, b) =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
                val (tb, fb) = internBoth (depth + 1, b)
              in
                (internEntry (SAnd (ta, tb)), internEntry (SOr (fa, fb)))
              end
          | MOr (a, b) =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
                val (tb, fb) = internBoth (depth + 1, b)
              in
                (internEntry (SOr (ta, tb)), internEntry (SAnd (fa, fb)))
              end
          | MImpl (a, b) =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
                val (tb, fb) = internBoth (depth + 1, b)
              in
                (internEntry (SOr (fa, tb)), internEntry (SAnd (ta, fb)))
              end
          | MIff (a, b) =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
                val (tb, fb) = internBoth (depth + 1, b)
                val posId =
                  internEntry (SAnd (internEntry (SOr (fa, tb)), internEntry (SOr (fb, ta))))
                val negId =
                  internEntry (SOr (internEntry (SAnd (ta, fb)), internEntry (SAnd (fa, tb))))
              in
                (posId, negId)
              end
          | MBox (ag, a) =>
              let
                val () = agentsRef := StringSet.add (!agentsRef, ag)
                val (ta, fa) = internBoth (depth + 1, a)
              in
                (internEntry (SBox (ag, ta)), internEntry (SDia (ag, fa)))
              end
          | MDiamond (ag, a) =>
              let
                val () = agentsRef := StringSet.add (!agentsRef, ag)
                val (ta, fa) = internBoth (depth + 1, a)
              in
                (internEntry (SDia (ag, ta)), internEntry (SBox (ag, fa)))
              end
        end

      fun intern (depth : int, pol : bool, phi : formula) : int =
        let
          val () = checkVisit depth
        in
          case phi of
            MTop => internEntry (if pol then STop else SBot)
          | MBot => internEntry (if pol then SBot else STop)
          | MVar p => internEntry (if pol then SPos p else SNeg p)
          | MNot a => intern (depth + 1, not pol, a)
          | MAnd (a, b) =>
              if pol then
                let
                  val ia = intern (depth + 1, true, a)
                  val ib = intern (depth + 1, true, b)
                in
                  internEntry (SAnd (ia, ib))
                end
              else
                let
                  val ia = intern (depth + 1, false, a)
                  val ib = intern (depth + 1, false, b)
                in
                  internEntry (SOr (ia, ib))
                end
          | MOr (a, b) =>
              if pol then
                let
                  val ia = intern (depth + 1, true, a)
                  val ib = intern (depth + 1, true, b)
                in
                  internEntry (SOr (ia, ib))
                end
              else
                let
                  val ia = intern (depth + 1, false, a)
                  val ib = intern (depth + 1, false, b)
                in
                  internEntry (SAnd (ia, ib))
                end
          | MImpl (a, b) =>
              if pol then
                let
                  val ia = intern (depth + 1, false, a)
                  val ib = intern (depth + 1, true, b)
                in
                  internEntry (SOr (ia, ib))
                end
              else
                let
                  val ia = intern (depth + 1, true, a)
                  val ib = intern (depth + 1, false, b)
                in
                  internEntry (SAnd (ia, ib))
                end
          | MIff (a, b) =>
              let
                val (ta, fa) = internBoth (depth + 1, a)
                val (tb, fb) = internBoth (depth + 1, b)
              in
                if pol then
                  internEntry (SAnd (internEntry (SOr (fa, tb)), internEntry (SOr (fb, ta))))
                else
                  internEntry (SOr (internEntry (SAnd (ta, fb)), internEntry (SAnd (fa, tb))))
              end
          | MBox (ag, a) =>
              (agentsRef := StringSet.add (!agentsRef, ag);
               if pol then internEntry (SBox (ag, intern (depth + 1, true, a)))
               else internEntry (SDia (ag, intern (depth + 1, false, a))))
          | MDiamond (ag, a) =>
              (agentsRef := StringSet.add (!agentsRef, ag);
               if pol then internEntry (SDia (ag, intern (depth + 1, true, a)))
               else internEntry (SBox (ag, intern (depth + 1, false, a))))
        end

      val rootId = intern (0, rootPol, rootPhi)
    in
      {rootId = rootId,
       entries = Vector.fromList (List.rev (!revEntriesRef)),
       agents = StringSet.toList (!agentsRef)}
    end

  fun isReflexiveSys sys =
    case sys of
      SysT => true | SysB => true | SysS4 => true | SysS5 => true | _ => false

  fun isSerialSys sys =
    case sys of
      SysD => true | SysT => true | SysB => true | SysS4 => true | SysS5 => true | _ => false

  fun isSymmetricSys sys =
    case sys of
      SysB => true | SysS5 => true | _ => false

  fun isTransitiveSys sys =
    case sys of
      SysK4 => true | SysS4 => true | SysS5 => true | _ => false

  fun usesBlockingSys sys =
    case sys of
      SysK4 => true | SysS4 => true | _ => false

  (* Undirected component reachability over ag-edges (for S5). *)
  fun sameUndirectedComponent (edges : EdgeSet.set,
                               ag : string,
                               src : int,
                               dst : int) : bool =
    if src = dst then true
    else
      let
        val edgeList = EdgeSet.toList edges
        fun neighbors (u : int) : int list =
          List.foldr
            (fn ((a, x, y), acc) =>
               if a <> ag then acc
               else if x = u then y :: acc
               else if y = u then x :: acc
               else acc)
            []
            edgeList

        fun bfs ([], _) = false
          | bfs (u :: rest, visited) =
              if u = dst then true
              else
                let
                  val ns = neighbors u
                  val (q', vis') =
                    List.foldl
                      (fn (v, (q, vis)) =>
                         if IntSet.member (vis, v) then (q, vis)
                         else (v :: q, IntSet.add (vis, v)))
                      (rest, visited)
                      ns
                in
                  bfs (q', vis')
                end
      in
        bfs ([src], IntSet.singleton src)
      end

  (* ---- Section 4: Kripke Semantic Tableaux with Ancestor Blocking ---- *)

  type branch = {
    nextWorld : int,
    worlds : int list,
    parent : (string * int) IntMap.map,
    formulas : IntSet.set IntMap.map,
    edges : EdgeSet.set
  }

  fun worldFormulas (br : branch, w : int) : IntSet.set =
    case IntMap.find (#formulas br, w) of
      SOME s => s
    | NONE => IntSet.empty

  fun hasFormula (br : branch, w : int, fid : int) : bool =
    IntSet.member (worldFormulas (br, w), fid)

  fun addFormula (br : branch, w : int, fid : int) : branch =
    let
      val cur = worldFormulas (br, w)
      val cur' = IntSet.add (cur, fid)
    in
      {nextWorld = #nextWorld br,
       worlds = #worlds br,
       parent = #parent br,
       formulas = IntMap.insert (#formulas br, w, cur'),
       edges = #edges br}
    end

  fun addWorldWithEdge (br : branch, ag : string, parentW : int, initFidOpt : int option)
        : int * branch =
    let
      val wNew = #nextWorld br
      val fSet =
        case initFidOpt of
          NONE => IntSet.empty
        | SOME fid => IntSet.singleton fid
      val br' : branch = {
        nextWorld = wNew + 1,
        worlds = #worlds br @ [wNew],
        parent = IntMap.insert (#parent br, wNew, (ag, parentW)),
        formulas = IntMap.insert (#formulas br, wNew, fSet),
        edges = EdgeSet.add (#edges br, (ag, parentW, wNew))
      }
    in
      (wNew, br')
    end

  (* Find a same-agent ancestor wAnc such that formulas[w] <= formulas[wAnc]. *)
  fun findBlockingAncestor (sys : logic_system, br : branch, w : int) : int option =
    if not (usesBlockingSys sys) then NONE
    else
      case IntMap.find (#parent br, w) of
        NONE => NONE
      | SOME (edgeAg, p0) =>
          let
            val wSet = worldFormulas (br, w)
            fun walk (cur : int) : int option =
              let
                val curSet = worldFormulas (br, cur)
              in
                if IntSet.isSubset (wSet, curSet) then SOME cur
                else
                  case IntMap.find (#parent br, cur) of
                    NONE => NONE
                  | SOME (pAg, pNext) =>
                      if pAg = edgeAg then walk pNext else NONE
              end
          in
            walk p0
          end

  fun extractModel (sys : logic_system,
                    pool : subformula_pool,
                    br : branch) : kripke_model =
    let
      val entries = #entries pool
      val allWorlds = #worlds br

      (* Resolve every blocked world to its unblocked blocking ancestor. *)
      fun resolveWorld (w : int) : int =
        case findBlockingAncestor (sys, br, w) of
          NONE => w
        | SOME anc => resolveWorld anc

      val keptWorlds =
        List.filter (fn w => not (Option.isSome (findBlockingAncestor (sys, br, w)))) allWorlds

      val keptSet = IntSet.fromList keptWorlds

      val activeAgents =
        let
          val base = StringSet.fromList (#agents pool)
          val withDefault =
            case sys of
              SysK => base
            | SysMultiK => base
            | _ => StringSet.add (base, "")
        in
          StringSet.toList withDefault
        end

      (* Redirect edges from non-blocked worlds through resolveWorld. *)
      val baseEdges0 =
        List.foldl
          (fn ((ag, u, v), acc) =>
             if IntSet.member (keptSet, u) then
               let
                 val v' = resolveWorld v
               in
                 if IntSet.member (keptSet, v') then
                   EdgeSet.add (acc, (ag, u, v'))
                 else acc
               end
             else acc)
          EdgeSet.empty
          (EdgeSet.toList (#edges br))

      fun addReflexive (edgeSet : EdgeSet.set) =
        List.foldl
          (fn (ag, acc) =>
             List.foldl (fn (w, a) => EdgeSet.add (a, (ag, w, w))) acc keptWorlds)
          edgeSet
          activeAgents

      fun addSerialLoops (edgeSet : EdgeSet.set) =
        let
          val edgeList = EdgeSet.toList edgeSet
        in
          List.foldl
            (fn (ag, acc) =>
               List.foldl
                 (fn (w, a) =>
                    if List.exists (fn (a1, u, _) => a1 = ag andalso u = w) edgeList then a
                    else EdgeSet.add (a, (ag, w, w)))
                 acc
                 keptWorlds)
            edgeSet
            activeAgents
        end

      fun addSymmetric (edgeSet : EdgeSet.set) =
        List.foldl
          (fn ((ag, u, v), acc) => EdgeSet.add (acc, (ag, v, u)))
          edgeSet
          (EdgeSet.toList edgeSet)

      fun addTransitive (edgeSet : EdgeSet.set) =
        let
          fun step (es : EdgeSet.set) : EdgeSet.set * bool =
            let
              val lst = EdgeSet.toList es
              val changedRef : bool ref = ref false
              val es' =
                List.foldl
                  (fn ((ag1, u, v), acc1) =>
                     List.foldl
                       (fn ((ag2, v2, w), acc2) =>
                          if ag1 = ag2 andalso v = v2
                             andalso not (EdgeSet.member (acc2, (ag1, u, w))) then
                            (changedRef := true; EdgeSet.add (acc2, (ag1, u, w)))
                          else acc2)
                       acc1
                       lst)
                  es
                  lst
            in
              (es', !changedRef)
            end
          fun fix es =
            let
              val (es', ch) = step es
            in
              if ch then fix es' else es'
            end
        in
          fix edgeSet
        end

      val finalEdges =
        case sys of
          SysK => baseEdges0
        | SysMultiK => baseEdges0
        | SysT => addReflexive baseEdges0
        | SysD => addSerialLoops baseEdges0
        | SysB => addSymmetric (addReflexive baseEdges0)
        | SysK4 => addTransitive baseEdges0
        | SysS4 => addTransitive (addReflexive baseEdges0)
        | SysS5 => addTransitive (addSymmetric (addReflexive baseEdges0))

      fun worldValuation (w : int) : int * string list =
        let
          val fids = IntSet.toList (worldFormulas (br, w))
          val posSet =
            List.foldl
              (fn (fid, acc) =>
                 case Vector.sub (entries, fid) of
                   SPos p => StringSet.add (acc, p)
                 | _ => acc)
              StringSet.empty
              fids
        in
          (w, StringSet.toList posSet)
        end
    in
      {worlds = keptWorlds,
       relations = EdgeSet.toList finalEdges,
       valuation = List.map worldValuation keptWorlds,
       rootWorld = 0}
    end

  fun validateBudget (bdg : tableau_budget) : unit =
    if #maxWorlds bdg <= 0 then
      raise Signature.LogicError "Modal: budget maxWorlds must be positive"
    else if #maxNodes bdg <= 0 then
      raise Signature.LogicError "Modal: budget maxNodes must be positive"
    else if #maxDepth bdg <= 0 then
      raise Signature.LogicError "Modal: budget maxDepth must be positive"
    else ()

  fun decide (bdg : tableau_budget) (sys : logic_system, phi : formula) : decide_result =
    let
      val () = validateBudget bdg
      val maxWorlds = #maxWorlds bdg
      val maxNodes = #maxNodes bdg
      val maxDepth = #maxDepth bdg

      val pool = buildSubformulaPool (false, phi)
      val entries = #entries pool
      val nodesRef : int ref = ref 0

      fun checkClosure (br : branch) : {world : int, atom : string} option =
        let
          fun checkWorld w =
            let
              val fids = IntSet.toList (worldFormulas (br, w))
              fun scan ([], _, _) = NONE
                | scan (fid :: rest, posSet, negSet) =
                    (case Vector.sub (entries, fid) of
                       SBot => SOME {world = w, atom = "bot"}
                     | SPos p =>
                         if StringSet.member (negSet, p) then
                           SOME {world = w, atom = p}
                         else
                           scan (rest, StringSet.add (posSet, p), negSet)
                     | SNeg p =>
                         if StringSet.member (posSet, p) then
                           SOME {world = w, atom = p}
                         else
                           scan (rest, posSet, StringSet.add (negSet, p))
                     | _ => scan (rest, posSet, negSet))
            in
              scan (fids, StringSet.empty, StringSet.empty)
            end
          fun go [] = NONE
            | go (w :: ws) = (case checkWorld w of SOME r => SOME r | NONE => go ws)
        in
          go (#worlds br)
        end

      (* Priority 1: Deterministic Box / Frame propagation rules on ALL worlds/edges. *)
      fun findBoxPropagation (br : branch) : (string * int * int) option =
        let
          val ws = #worlds br
          val edgeList = EdgeSet.toList (#edges br)

          fun tryWorld [] = NONE
            | tryWorld (u :: uRest) =
                let
                  val fids = IntSet.toList (worldFormulas (br, u))
                  fun tryFid [] = tryWorld uRest
                    | tryFid (fid :: fRest) =
                        (case Vector.sub (entries, fid) of
                           SBox (ag, inner) =>
                             (* Box-T (reflexivity): Box a at u => a at u *)
                             if isReflexiveSys sys andalso not (hasFormula (br, u, inner)) then
                               let
                                 val lbl =
                                   if sys = SysS5 then
                                     "boxS5:" ^ Int.toString u ^ ":" ^ Int.toString u ^ ":" ^ Int.toString fid
                                   else
                                     "boxT:" ^ Int.toString u ^ ":" ^ Int.toString fid
                               in
                                 SOME (lbl, u, inner)
                               end
                             else if sys = SysS5 then
                               (* Box-S5: Box a at u => a at every v in same undirected ag-component *)
                               let
                                 fun findV [] = tryFid fRest
                                   | findV (v :: vRest) =
                                       if not (hasFormula (br, v, inner))
                                          andalso sameUndirectedComponent (#edges br, ag, u, v) then
                                         SOME ("boxS5:" ^ Int.toString u ^ ":" ^ Int.toString v ^ ":" ^ Int.toString fid,
                                               v, inner)
                                       else findV vRest
                               in
                                 findV ws
                               end
                             else
                               (* Forward edges (ag, u, v): Box-K and Box-4 *)
                               let
                                 fun scanFwd [] =
                                       if isSymmetricSys sys then
                                         (* Backward edges (ag, v, u): Box-B *)
                                         let
                                           fun scanBack [] = tryFid fRest
                                             | scanBack ((eAg, v, u2) :: eRest) =
                                                 if eAg = ag andalso u2 = u
                                                    andalso not (hasFormula (br, v, inner)) then
                                                   SOME ("boxB:" ^ Int.toString u ^ ":" ^ Int.toString v ^ ":" ^ Int.toString fid,
                                                         v, inner)
                                                 else scanBack eRest
                                         in
                                           scanBack edgeList
                                         end
                                       else tryFid fRest
                                   | scanFwd ((eAg, u2, v) :: eRest) =
                                       if eAg = ag andalso u2 = u then
                                         if not (hasFormula (br, v, inner)) then
                                           SOME ("boxK:" ^ Int.toString u ^ ":" ^ Int.toString v ^ ":" ^ Int.toString fid,
                                                 v, inner)
                                         else if isTransitiveSys sys
                                                 andalso not (hasFormula (br, v, fid)) then
                                           SOME ("box4:" ^ Int.toString u ^ ":" ^ Int.toString v ^ ":" ^ Int.toString fid,
                                                 v, fid)
                                         else scanFwd eRest
                                       else scanFwd eRest
                               in
                                 scanFwd edgeList
                               end
                         | _ => tryFid fRest)
                in
                  tryFid fids
                end
        in
          tryWorld ws
        end

      (* Priority 2: Propositional Alpha (NAnd) on ALL worlds. *)
      fun findAndRule (br : branch) : (int * int * int * int) option =
        let
          fun tryWorld [] = NONE
            | tryWorld (w :: ws) =
                let
                  val fids = IntSet.toList (worldFormulas (br, w))
                  fun tryFid [] = tryWorld ws
                    | tryFid (fid :: rest) =
                        (case Vector.sub (entries, fid) of
                           SAnd (a, b) =>
                             if not (hasFormula (br, w, a)) orelse not (hasFormula (br, w, b)) then
                               SOME (w, fid, a, b)
                             else tryFid rest
                         | _ => tryFid rest)
                in
                  tryFid fids
                end
        in
          tryWorld (#worlds br)
        end

      (* Priority 3: Propositional Beta (NOr) on non-blocked worlds. *)
      fun findOrRule (br : branch) : (int * int * int * int) option =
        let
          fun tryWorld [] = NONE
            | tryWorld (w :: ws) =
                if Option.isSome (findBlockingAncestor (sys, br, w)) then tryWorld ws
                else
                  let
                    val fids = IntSet.toList (worldFormulas (br, w))
                    fun tryFid [] = tryWorld ws
                      | tryFid (fid :: rest) =
                          (case Vector.sub (entries, fid) of
                             SOr (a, b) =>
                               if not (hasFormula (br, w, a)) andalso not (hasFormula (br, w, b)) then
                                 SOME (w, fid, a, b)
                               else tryFid rest
                           | _ => tryFid rest)
                  in
                    tryFid fids
                  end
        in
          tryWorld (#worlds br)
        end

      (* Priority 4: Diamond witness creation on non-blocked worlds. *)
      fun findDiaRule (br : branch) : (int * int * string * int) option =
        let
          val edgeList = EdgeSet.toList (#edges br)
          val ws = #worlds br

          fun isWitnessed (w : int, ag : string, inner : int) : bool =
            if sys = SysS5 then
              List.exists
                (fn v => hasFormula (br, v, inner)
                         andalso sameUndirectedComponent (#edges br, ag, w, v))
                ws
            else
              (isReflexiveSys sys andalso hasFormula (br, w, inner))
              orelse
              List.exists
                (fn (eAg, u, v) => eAg = ag andalso u = w andalso hasFormula (br, v, inner))
                edgeList
              orelse
              (isSymmetricSys sys
               andalso List.exists
                 (fn (eAg, v, u) => eAg = ag andalso u = w andalso hasFormula (br, v, inner))
                 edgeList)

          fun tryWorld [] = NONE
            | tryWorld (w :: rest) =
                if Option.isSome (findBlockingAncestor (sys, br, w)) then tryWorld rest
                else
                  let
                    val fids = IntSet.toList (worldFormulas (br, w))
                    fun tryFid [] = tryWorld rest
                      | tryFid (fid :: fRest) =
                          (case Vector.sub (entries, fid) of
                             SDia (ag, inner) =>
                               if isWitnessed (w, ag, inner) then tryFid fRest
                               else SOME (w, fid, ag, inner)
                           | _ => tryFid fRest)
                  in
                    tryFid fids
                  end
        in
          tryWorld ws
        end

      (* Priority 5: Serial-D witness for a world that has NBox (ag, _) but no outgoing ag-edge. *)
      fun findSerialRule (br : branch) : (int * string) option =
        if sys <> SysD then NONE
        else
          let
            val edgeList = EdgeSet.toList (#edges br)
            fun hasOut (w, ag) =
              List.exists (fn (eAg, u, _) => eAg = ag andalso u = w) edgeList

            fun tryWorld [] = NONE
              | tryWorld (w :: ws) =
                  let
                    val fids = IntSet.toList (worldFormulas (br, w))
                    fun tryFid [] = tryWorld ws
                      | tryFid (fid :: fRest) =
                          (case Vector.sub (entries, fid) of
                             SBox (ag, _) =>
                               if not (hasOut (w, ag)) then SOME (w, ag)
                               else tryFid fRest
                           | _ => tryFid fRest)
                  in
                    tryFid fids
                  end
          in
            tryWorld (#worlds br)
          end

      fun search (depth : int, br : branch) : decide_result =
        let
          val n = !nodesRef + 1
          val () = nodesRef := n
        in
          if n > maxNodes then
            BudgetExhausted "maxNodes budget exhausted"
          else if depth > maxDepth then
            BudgetExhausted "maxDepth budget exhausted"
          else
            case checkClosure br of
              SOME cl => Valid (TClosed cl)
            | NONE =>
                (case findBoxPropagation br of
                   SOME (lbl, targetW, addFid) =>
                     (case search (depth + 1, addFormula (br, targetW, addFid)) of
                        Valid pf => Valid (TAlpha (lbl, pf))
                      | other => other)
                 | NONE =>
                     (case findAndRule br of
                        SOME (w, fid, a, b) =>
                          let
                            val br' = addFormula (addFormula (br, w, a), w, b)
                            val lbl = "and:" ^ Int.toString w ^ ":" ^ Int.toString fid
                          in
                            case search (depth + 1, br') of
                              Valid pf => Valid (TAlpha (lbl, pf))
                            | other => other
                          end
                      | NONE =>
                          (case findOrRule br of
                             SOME (w, fid, a, b) =>
                               let
                                 val lbl = "or:" ^ Int.toString w ^ ":" ^ Int.toString fid
                               in
                                 case search (depth + 1, addFormula (br, w, a)) of
                                   Valid pf1 =>
                                     (case search (depth + 1, addFormula (br, w, b)) of
                                        Valid pf2 => Valid (TBeta (lbl, pf1, pf2))
                                      | other => other)
                                 | other => other
                               end
                           | NONE =>
                               (case findDiaRule br of
                                  SOME (w, fid, ag, inner) =>
                                    if #nextWorld br >= maxWorlds then
                                      BudgetExhausted "maxWorlds budget exhausted"
                                    else
                                      let
                                        val (wNew, br') = addWorldWithEdge (br, ag, w, SOME inner)
                                        val lbl =
                                          "dia:" ^ Int.toString w ^ ":" ^ Int.toString wNew
                                          ^ ":" ^ Int.toString fid
                                      in
                                        case search (depth + 1, br') of
                                          Valid pf => Valid (TAlpha (lbl, pf))
                                        | other => other
                                      end
                                | NONE =>
                                    (case findSerialRule br of
                                       SOME (w, ag) =>
                                         if #nextWorld br >= maxWorlds then
                                           BudgetExhausted "maxWorlds budget exhausted"
                                         else
                                           let
                                             val (wNew, br') = addWorldWithEdge (br, ag, w, NONE)
                                             val lbl =
                                               "serialD:" ^ Int.toString w ^ ":"
                                               ^ Int.toString wNew ^ ":" ^ ag
                                           in
                                             case search (depth + 1, br') of
                                               Valid pf => Valid (TAlpha (lbl, pf))
                                             | other => other
                                           end
                                     | NONE =>
                                         Countermodel (extractModel (sys, pool, br)))))))
        end

      val initBranch : branch = {
        nextWorld = 1,
        worlds = [0],
        parent = IntMap.empty,
        formulas = IntMap.singleton (0, IntSet.singleton (#rootId pool)),
        edges = EdgeSet.empty
      }
    in
      search (0, initBranch)
    end

  fun decideSatisfiable (bdg : tableau_budget) (sys : logic_system, phi : formula)
        : kripke_model option =
    case decide bdg (sys, MNot phi) of
      Countermodel m => SOME m
    | Valid _ => NONE
    | BudgetExhausted _ => NONE

  (* ---- Section 5: Linear-Time Closed Tableau Proof Verifier ---- *)

  fun splitFirstColon (s : string) : (string * string) option =
    let
      val n = String.size s
      fun find i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then
          SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
        else find (i + 1)
    in
      find 0
    end

  fun parseNonNegInt (s : string) : int option =
    if s = "" then NONE
    else
      let
        val n = String.size s
        fun check i =
          if i >= n then true
          else Char.isDigit (String.sub (s, i)) andalso check (i + 1)
      in
        if not (check 0) then NONE
        else (Int.fromString s) handle Overflow => NONE
      end

  fun parseLabel2 (rest : string) : (int * int) option =
    case splitFirstColon rest of
      NONE => NONE
    | SOME (s1, s2) =>
        (case (parseNonNegInt s1, parseNonNegInt s2) of
           (SOME a, SOME b) => SOME (a, b)
         | _ => NONE)

  fun parseLabel3 (rest : string) : (int * int * int) option =
    case splitFirstColon rest of
      NONE => NONE
    | SOME (s1, r1) =>
        (case splitFirstColon r1 of
           NONE => NONE
         | SOME (s2, s3) =>
             (case (parseNonNegInt s1, parseNonNegInt s2, parseNonNegInt s3) of
                (SOME a, SOME b, SOME c) => SOME (a, b, c)
              | _ => NONE))

  fun parseLabel2Str (rest : string) : (int * int * string) option =
    case splitFirstColon rest of
      NONE => NONE
    | SOME (s1, r1) =>
        (case splitFirstColon r1 of
           NONE => NONE
         | SOME (s2, ag) =>
             (case (parseNonNegInt s1, parseNonNegInt s2) of
                (SOME a, SOME b) => SOME (a, b, ag)
              | _ => NONE))

  fun verifyTableauProof (sys : logic_system, phi : formula, pf : tableau_proof) : bool =
    let
      val pool = buildSubformulaPool (false, phi)
      val entries = #entries pool
      val nEntries = Vector.length entries

      fun validFid fid = fid >= 0 andalso fid < nEntries

      fun hasWorld (br : branch, w : int) : bool =
        List.exists (fn x => x = w) (#worlds br)

      fun check (br : branch, node : tableau_proof) : bool =
        case node of
          TBlocked _ => false
        | TClosed {world, atom} =>
            if not (hasWorld (br, world)) then false
            else
              let
                val fids = IntSet.toList (worldFormulas (br, world))
                val hasBot =
                  atom = "bot"
                  andalso List.exists
                    (fn fid => case Vector.sub (entries, fid) of SBot => true | _ => false)
                    fids
                val hasPos =
                  List.exists
                    (fn fid => case Vector.sub (entries, fid) of SPos p => p = atom | _ => false)
                    fids
                val hasNeg =
                  List.exists
                    (fn fid => case Vector.sub (entries, fid) of SNeg p => p = atom | _ => false)
                    fids
              in
                hasBot orelse (hasPos andalso hasNeg)
              end
        | TAlpha (lbl, sub) =>
            (case splitFirstColon lbl of
               NONE => false
             | SOME (tag, rest) =>
                 if tag = "and" then
                   (case parseLabel2 rest of
                      SOME (w, fid) =>
                        if hasWorld (br, w) andalso validFid fid andalso hasFormula (br, w, fid) then
                          (case Vector.sub (entries, fid) of
                             SAnd (a, b) =>
                               check (addFormula (addFormula (br, w, a), w, b), sub)
                           | _ => false)
                        else false
                    | NONE => false)
                 else if tag = "dia" then
                   (case parseLabel3 rest of
                      SOME (w, wNew, fid) =>
                        if hasWorld (br, w) andalso not (hasWorld (br, wNew))
                           andalso validFid fid andalso hasFormula (br, w, fid) then
                          (case Vector.sub (entries, fid) of
                             SDia (ag, inner) =>
                               let
                                 val br' : branch = {
                                   nextWorld = #nextWorld br,
                                   worlds = #worlds br @ [wNew],
                                   parent = IntMap.insert (#parent br, wNew, (ag, w)),
                                   formulas = IntMap.insert (#formulas br, wNew, IntSet.singleton inner),
                                   edges = EdgeSet.add (#edges br, (ag, w, wNew))
                                 }
                               in
                                 check (br', sub)
                               end
                           | _ => false)
                        else false
                    | NONE => false)
                 else if tag = "serialD" then
                   if not (isSerialSys sys) then false
                   else
                     (case parseLabel2Str rest of
                        SOME (w, wNew, ag) =>
                          if hasWorld (br, w) andalso not (hasWorld (br, wNew)) then
                            let
                              val br' : branch = {
                                nextWorld = #nextWorld br,
                                worlds = #worlds br @ [wNew],
                                parent = IntMap.insert (#parent br, wNew, (ag, w)),
                                formulas = IntMap.insert (#formulas br, wNew, IntSet.empty),
                                edges = EdgeSet.add (#edges br, (ag, w, wNew))
                              }
                            in
                              check (br', sub)
                            end
                          else false
                      | NONE => false)
                 else if tag = "boxK" then
                   (case parseLabel3 rest of
                      SOME (u, v, fid) =>
                        if hasWorld (br, u) andalso hasWorld (br, v)
                           andalso validFid fid andalso hasFormula (br, u, fid) then
                          (case Vector.sub (entries, fid) of
                             SBox (ag, inner) =>
                               if EdgeSet.member (#edges br, (ag, u, v)) then
                                 check (addFormula (br, v, inner), sub)
                               else false
                           | _ => false)
                        else false
                    | NONE => false)
                 else if tag = "boxT" then
                   if not (isReflexiveSys sys) then false
                   else
                     (case parseLabel2 rest of
                        SOME (u, fid) =>
                          if hasWorld (br, u) andalso validFid fid andalso hasFormula (br, u, fid) then
                            (case Vector.sub (entries, fid) of
                               SBox (_, inner) => check (addFormula (br, u, inner), sub)
                             | _ => false)
                          else false
                      | NONE => false)
                 else if tag = "boxB" then
                   if not (isSymmetricSys sys) then false
                   else
                     (case parseLabel3 rest of
                        SOME (u, v, fid) =>
                          if hasWorld (br, u) andalso hasWorld (br, v)
                             andalso validFid fid andalso hasFormula (br, u, fid) then
                            (case Vector.sub (entries, fid) of
                               SBox (ag, inner) =>
                                 if EdgeSet.member (#edges br, (ag, v, u)) then
                                   check (addFormula (br, v, inner), sub)
                                 else false
                             | _ => false)
                          else false
                      | NONE => false)
                 else if tag = "box4" then
                   if not (isTransitiveSys sys) then false
                   else
                     (case parseLabel3 rest of
                        SOME (u, v, fid) =>
                          if hasWorld (br, u) andalso hasWorld (br, v)
                             andalso validFid fid andalso hasFormula (br, u, fid) then
                            (case Vector.sub (entries, fid) of
                               SBox (ag, _) =>
                                 if EdgeSet.member (#edges br, (ag, u, v)) then
                                   check (addFormula (br, v, fid), sub)
                                 else false
                             | _ => false)
                          else false
                      | NONE => false)
                 else if tag = "boxS5" then
                   if sys <> SysS5 then false
                   else
                     (case parseLabel3 rest of
                        SOME (u, v, fid) =>
                          if hasWorld (br, u) andalso hasWorld (br, v)
                             andalso validFid fid andalso hasFormula (br, u, fid) then
                            (case Vector.sub (entries, fid) of
                               SBox (ag, inner) =>
                                 if sameUndirectedComponent (#edges br, ag, u, v) then
                                   check (addFormula (br, v, inner), sub)
                                 else false
                             | _ => false)
                          else false
                      | NONE => false)
                 else false)
        | TBeta (lbl, sub1, sub2) =>
            (case splitFirstColon lbl of
               SOME ("or", rest) =>
                 (case parseLabel2 rest of
                    SOME (w, fid) =>
                      if hasWorld (br, w) andalso validFid fid andalso hasFormula (br, w, fid) then
                        (case Vector.sub (entries, fid) of
                           SOr (a, b) =>
                             check (addFormula (br, w, a), sub1)
                             andalso check (addFormula (br, w, b), sub2)
                         | _ => false)
                      else false
                  | NONE => false)
             | _ => false)

      val initBranch : branch = {
        nextWorld = 1,
        worlds = [0],
        parent = IntMap.empty,
        formulas = IntMap.singleton (0, IntSet.singleton (#rootId pool)),
        edges = EdgeSet.empty
      }
    in
      check (initBranch, pf)
    end
    handle Signature.LogicError _ => false

  (* ---- Section 6: Standard Translation to First-Order Logic ---- *)

  fun standardTranslation (sys : logic_system, phi : formula) : {
    sign : Signature.t,
    frameAxioms : Fol.formula list,
    translatedGoal : Fol.formula
  } =
    let
      val (s0, wSort) = Signature.addSort (Signature.empty, "w")
      val (s1, oSort) = Signature.addSort (s0, "o")

      fun collect (f : formula,
                   ags : StringSet.set,
                   props : StringSet.set)
            : StringSet.set * StringSet.set =
        case f of
          MTop => (ags, props)
        | MBot => (ags, props)
        | MVar p => (ags, StringSet.add (props, p))
        | MNot a => collect (a, ags, props)
        | MAnd (a, b) =>
            let val (a1, p1) = collect (a, ags, props) in collect (b, a1, p1) end
        | MOr (a, b) =>
            let val (a1, p1) = collect (a, ags, props) in collect (b, a1, p1) end
        | MImpl (a, b) =>
            let val (a1, p1) = collect (a, ags, props) in collect (b, a1, p1) end
        | MIff (a, b) =>
            let val (a1, p1) = collect (a, ags, props) in collect (b, a1, p1) end
        | MBox (ag, a) => collect (a, StringSet.add (ags, ag), props)
        | MDiamond (ag, a) => collect (a, StringSet.add (ags, ag), props)

      val (ags0, props0) = collect (phi, StringSet.empty, StringSet.empty)
      val ags1 =
        case sys of
          SysMultiK => ags0
        | _ => StringSet.add (ags0, "")

      val agentList = StringSet.toList ags1
      val propList = StringSet.toList props0

      val sigRef : Signature.t ref = ref s1

      fun declareUnique (base : string, argSorts : Signature.sort_id list) : Signature.symbol_id =
        let
          fun pick k =
            let
              val nm = if k = 0 then base else base ^ "_" ^ Int.toString k
            in
              case Signature.findSymbol (!sigRef, nm) of
                NONE => nm
              | SOME _ => pick (k + 1)
            end
          val nm = pick 0
          val (s', sym) =
            Signature.addSymbol
              (!sigRef, {name = nm, argSorts = argSorts, resultSort = oSort,
                         props = [], syntax = NONE})
        in
          sigRef := s';
          sym
        end

      val relMap =
        List.foldl
          (fn (ag, acc) =>
             let
               val base = if ag = "" then "R" else "R_" ^ ag
               val sym = declareUnique (base, [wSort, wSort])
             in
               StringMap.insert (acc, ag, sym)
             end)
          StringMap.empty
          agentList

      val propMap =
        List.foldl
          (fn (p, acc) =>
             let
               val sym = declareUnique ("P_" ^ p, [wSort])
             in
               StringMap.insert (acc, p, sym)
             end)
          StringMap.empty
          propList

      fun relSym ag =
        case StringMap.find (relMap, ag) of
          SOME s => s
        | NONE => raise Signature.LogicError "Modal.standardTranslation: internal missing relation"

      fun propSym p =
        case StringMap.find (propMap, p) of
          SOME s => s
        | NONE => raise Signature.LogicError "Modal.standardTranslation: internal missing prop"

      fun st (depth : int, wVar : Term.var, f : formula) : Fol.formula =
        case f of
          MTop => Fol.FTrue
        | MBot => Fol.FFalse
        | MVar p => Fol.FAtom (Fol.Pred (propSym p, [Term.Var wVar]))
        | MNot a => Fol.FNot (st (depth, wVar, a))
        | MAnd (a, b) => Fol.FAnd (st (depth, wVar, a), st (depth, wVar, b))
        | MOr (a, b) => Fol.FOr (st (depth, wVar, a), st (depth, wVar, b))
        | MImpl (a, b) => Fol.FImpl (st (depth, wVar, a), st (depth, wVar, b))
        | MIff (a, b) => Fol.FIff (st (depth, wVar, a), st (depth, wVar, b))
        | MBox (ag, a) =>
            let
              val vVar : Term.var = {name = "w", index = depth + 1, sort = wSort}
              val edge = Fol.FAtom (Fol.Pred (relSym ag, [Term.Var wVar, Term.Var vVar]))
            in
              Fol.FForall (vVar, Fol.FImpl (edge, st (depth + 1, vVar, a)))
            end
        | MDiamond (ag, a) =>
            let
              val vVar : Term.var = {name = "w", index = depth + 1, sort = wSort}
              val edge = Fol.FAtom (Fol.Pred (relSym ag, [Term.Var wVar, Term.Var vVar]))
            in
              Fol.FExists (vVar, Fol.FAnd (edge, st (depth + 1, vVar, a)))
            end

      val w0 : Term.var = {name = "w", index = 0, sort = wSort}
      val goal = Fol.FForall (w0, st (0, w0, phi))

      val vx : Term.var = {name = "x", index = 0, sort = wSort}
      val vy : Term.var = {name = "y", index = 0, sort = wSort}
      val vz : Term.var = {name = "z", index = 0, sort = wSort}

      fun axiomsForRel (r : Signature.symbol_id) : Fol.formula list =
        let
          fun rAtom (a, b) = Fol.FAtom (Fol.Pred (r, [Term.Var a, Term.Var b]))
          val axRefl = Fol.FForall (vx, rAtom (vx, vx))
          val axSerial = Fol.FForall (vx, Fol.FExists (vy, rAtom (vx, vy)))
          val axSym =
            Fol.FForall (vx, Fol.FForall (vy, Fol.FImpl (rAtom (vx, vy), rAtom (vy, vx))))
          val axTrans =
            Fol.FForall (vx, Fol.FForall (vy, Fol.FForall (vz,
              Fol.FImpl (Fol.FAnd (rAtom (vx, vy), rAtom (vy, vz)), rAtom (vx, vz)))))
        in
          case sys of
            SysK => []
          | SysMultiK => []
          | SysT => [axRefl]
          | SysD => [axSerial]
          | SysB => [axRefl, axSym]
          | SysK4 => [axTrans]
          | SysS4 => [axRefl, axTrans]
          | SysS5 => [axRefl, axSym, axTrans]
        end

      val frameAxioms =
        List.concat (List.map (fn ag => axiomsForRel (relSym ag)) agentList)
    in
      {sign = !sigRef,
       frameAxioms = frameAxioms,
       translatedGoal = goal}
    end
end
