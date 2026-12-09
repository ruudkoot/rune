(* Implements: PL_DCG *)
structure PlDcg :> PL_DCG =
struct
  structure S = PlSource
  structure A = PlAst

  exception DcgError of {span : S.span, kind : string, message : string}

  type head_indicator = {
    module : string option,
    name : string,
    arity : int
  }

  fun dcgErr (sp, kind, msg) =
    raise DcgError {span = sp, kind = kind, message = msg}

  fun formatError {span, kind, message} =
    S.formatSpan span ^ ": dcg_" ^ kind ^ ": " ^ message

  fun isDcgRule (A.Compound ("-->", [_, _], _)) = true
    | isDcgRule _ = false

  fun isForbiddenHeadFunctor (name, arity) =
    case (name, arity) of
      ("[]", 0) => true
    | (".", 2) => true
    | ("{}", 0) => true
    | ("{}", 1) => true
    | ("!", 0) => true
    | (",", 2) => true
    | (";", 2) => true
    | ("|", 2) => true
    | ("->", 2) => true
    | ("*->", 2) => true
    | ("\\+", 1) => true
    | ("-->", 2) => true
    | (":-", 2) => true
    | (":-", 1) => true
    | (":", 2) => true
    | _ => false

  fun parseProperList (term, context) =
    case term of
      A.Var (_, sp) =>
        dcgErr (sp, "instantiation_error", context ^ " must be a proper list, found variable")
    | A.Anon sp =>
        dcgErr (sp, "instantiation_error", context ^ " must be a proper list, found variable")
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) => elems
         | SOME (_, SOME (A.Var (_, sp))) =>
             dcgErr (sp, "instantiation_error", context ^ " must be a proper list, found open tail")
         | SOME (_, SOME (A.Anon sp)) =>
             dcgErr (sp, "instantiation_error", context ^ " must be a proper list, found open tail")
         | SOME (_, SOME tail) =>
             dcgErr (A.spanOf tail, "type_error", context ^ " must be a proper list")
         | NONE =>
             dcgErr (A.spanOf term, "type_error", context ^ " must be a proper list"))

  fun parseSimpleNonTerminal term =
    case term of
      A.Var (_, sp) =>
        dcgErr (sp, "instantiation_error", "DCG rule head cannot be a variable")
    | A.Anon sp =>
        dcgErr (sp, "instantiation_error", "DCG rule head cannot be a variable")
    | A.Atom (name, sp) =>
        if isForbiddenHeadFunctor (name, 0) then
          dcgErr (sp, "permission_error", "cannot define DCG grammar rule for '" ^ name ^ "'/0")
        else
          (name, [], sp)
    | A.Compound (name, args, sp) =>
        if isForbiddenHeadFunctor (name, List.length args) then
          dcgErr (sp, "permission_error",
                  "cannot define DCG grammar rule for '" ^ name ^ "'/" ^ Int.toString (List.length args))
        else
          (name, args, sp)
    | _ =>
        dcgErr (A.spanOf term, "type_error", "DCG rule head must be a callable nonterminal")

  type parsed_head = {
    module : (string * S.span) option,
    name : string,
    args : A.term list,
    headSpan : S.span,
    pushback : (A.term list * S.span) option
  }

  fun parseQualNonTerminal term =
    case term of
      A.Compound (":", [modTerm, inner], sp) =>
        (case modTerm of
           A.Atom (m, msp) =>
             let val (name, args, hsp) = parseSimpleNonTerminal inner in
               (SOME (m, msp), name, args, sp, hsp)
             end
         | A.Var (_, msp) =>
             dcgErr (msp, "instantiation_error", "DCG module qualifier must be an atom, found variable")
         | A.Anon msp =>
             dcgErr (msp, "instantiation_error", "DCG module qualifier must be an atom, found variable")
         | _ =>
             dcgErr (A.spanOf modTerm, "type_error", "DCG module qualifier must be an atom"))
    | _ =>
        let val (name, args, hsp) = parseSimpleNonTerminal term in
          (NONE, name, args, hsp, hsp)
        end

  fun parseHead headTerm : parsed_head =
    case headTerm of
      A.Compound (",", [ntTerm, pbTerm], _) =>
        let
          val (modOpt, name, args, _, hsp) = parseQualNonTerminal ntTerm
          val pbElems = parseProperList (pbTerm, "DCG pushback")
        in
          {module = modOpt,
           name = name,
           args = args,
           headSpan = hsp,
           pushback = SOME (pbElems, A.spanOf pbTerm)}
        end
    | A.Compound (":", [modTerm, A.Compound (",", [ntTerm, pbTerm], _)], _) =>
        (case modTerm of
           A.Atom (m, msp) =>
             let
               val (name, args, hsp) = parseSimpleNonTerminal ntTerm
               val pbElems = parseProperList (pbTerm, "DCG pushback")
             in
               {module = SOME (m, msp),
                name = name,
                args = args,
                headSpan = hsp,
                pushback = SOME (pbElems, A.spanOf pbTerm)}
             end
         | A.Var (_, msp) =>
             dcgErr (msp, "instantiation_error", "DCG module qualifier must be an atom, found variable")
         | A.Anon msp =>
             dcgErr (msp, "instantiation_error", "DCG module qualifier must be an atom, found variable")
         | _ =>
             dcgErr (A.spanOf modTerm, "type_error", "DCG module qualifier must be an atom"))
    | _ =>
        let val (modOpt, name, args, _, hsp) = parseQualNonTerminal headTerm in
          {module = modOpt,
           name = name,
           args = args,
           headSpan = hsp,
           pushback = NONE}
        end

  fun headIndicator term =
    case term of
      A.Compound ("-->", [headTerm, _], _) =>
        let val {module, name, args, ...} = parseHead headTerm in
          SOME {module = Option.map #1 module,
                name = name,
                arity = List.length args + 2}
        end
    | _ => NONE

  (* Deterministic sorted string set for collision-free variable generation. *)
  datatype str_set =
      SEmpty
    | SNode of string * str_set * str_set

  fun setMember (SEmpty, _) = false
    | setMember (SNode (k, l, r), x) =
        case String.compare (x, k) of
          LESS => setMember (l, x)
        | GREATER => setMember (r, x)
        | EQUAL => true

  fun setInsert (SEmpty, x) = SNode (x, SEmpty, SEmpty)
    | setInsert (SNode (k, l, r), x) =
        case String.compare (x, k) of
          LESS => SNode (k, setInsert (l, x), r)
        | GREATER => SNode (k, l, setInsert (r, x))
        | EQUAL => SNode (k, l, r)

  fun collectVars (term, acc) =
    case term of
      A.Var (name, _) => setInsert (acc, name)
    | A.Anon _ => acc
    | A.Atom _ => acc
    | A.Int _ => acc
    | A.Float _ => acc
    | A.Rat _ => acc
    | A.String _ => acc
    | A.Compound (_, args, _) => List.foldl collectVars acc args
    | A.Dict (tag, kvs, _) =>
        List.foldl (fn ((_, v), s) => collectVars (v, s)) (collectVars (tag, acc)) kvs

  fun makeFreshGen usedSet =
    let
      val counter = ref 0
      fun next sp =
        let
          val n = !counter
          val () = counter := n + 1
          val candidate = "_S" ^ Int.toString n
        in
          if setMember (usedSet, candidate) then next sp
          else A.Var (candidate, sp)
        end
    in
      next
    end

  fun mkEq (lhs, rhs, sp) = A.Compound ("=", [lhs, rhs], sp)

  fun mkConj (a, b, sp) = A.Compound (",", [a, b], sp)

  fun mkConjOpt (NONE, gOpt, _) = gOpt
    | mkConjOpt (gOpt, NONE, _) = gOpt
    | mkConjOpt (SOME a, SOME b, sp) = SOME (mkConj (a, b, sp))

  fun getOrTrue (SOME g, _) = g
    | getOrTrue (NONE, sp) = A.Atom ("true", sp)

  fun wrapMod (NONE, goal, _) = goal
    | wrapMod (SOME (m, msp), goal, sp) = A.Compound (":", [A.Atom (m, msp), goal], sp)

  fun expandBodyCore (fresh, modOpt, body, sIn, sTargetOpt) : A.term option * A.term =
    let
      fun finishNoConsume (goalOpt, sp) =
        case sTargetOpt of
          NONE => (goalOpt, sIn)
        | SOME sTarget =>
            (case goalOpt of
               NONE => (SOME (mkEq (sIn, sTarget, sp)), sTarget)
             | SOME g => (SOME (mkConj (g, mkEq (sTarget, sIn, sp), sp)), sTarget))

      fun targetVar sp =
        case sTargetOpt of
          SOME v => v
        | NONE => fresh sp

      fun expandTarget (mOpt, b, si, st) =
        let val (gOpt, _) = expandBodyCore (fresh, mOpt, b, si, SOME st) in
          getOrTrue (gOpt, A.spanOf b)
        end

      fun expandFree (mOpt, b, si) =
        expandBodyCore (fresh, mOpt, b, si, NONE)
    in
      case body of
        A.Var (_, sp) =>
          let
            val sOut = targetVar sp
            val inner = wrapMod (modOpt, body, sp)
          in
            (SOME (A.Compound ("phrase", [inner, sIn, sOut], sp)), sOut)
          end
      | A.Anon sp =>
          let
            val sOut = targetVar sp
            val inner = wrapMod (modOpt, body, sp)
          in
            (SOME (A.Compound ("phrase", [inner, sIn, sOut], sp)), sOut)
          end
      | A.Atom ("[]", sp) =>
          finishNoConsume (NONE, sp)
      | A.Atom ("!", sp) =>
          finishNoConsume (SOME (A.Atom ("!", sp)), sp)
      | A.Atom ("{}", sp) =>
          finishNoConsume (NONE, sp)
      | A.Compound ("{}", [g], sp) =>
          let val goal = wrapMod (modOpt, g, sp) in
            finishNoConsume (SOME goal, sp)
          end
      | A.Compound (".", _, sp) =>
          let
            val elems = parseProperList (body, "DCG terminal list")
            val sOut = targetVar sp
            val rhs = A.mkListTail (elems, sOut, sp)
          in
            (SOME (mkEq (sIn, rhs, sp)), sOut)
          end
      | A.Compound (",", [a, b], sp) =>
          let
            val (gAOpt, sMid) = expandFree (modOpt, a, sIn)
            val (gBOpt, sOut) = expandBodyCore (fresh, modOpt, b, sMid, sTargetOpt)
          in
            (mkConjOpt (gAOpt, gBOpt, sp), sOut)
          end
      | A.Compound (";", [A.Compound ("->", [cond, thn], spIf), els], sp) =>
          let
            val sOut = targetVar sp
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, spIf)
            val gThn = expandTarget (modOpt, thn, sMid, sOut)
            val gEls = expandTarget (modOpt, els, sIn, sOut)
            val ifThen = A.Compound ("->", [gCond, gThn], spIf)
          in
            (SOME (A.Compound (";", [ifThen, gEls], sp)), sOut)
          end
      | A.Compound ("|", [A.Compound ("->", [cond, thn], spIf), els], sp) =>
          let
            val sOut = targetVar sp
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, spIf)
            val gThn = expandTarget (modOpt, thn, sMid, sOut)
            val gEls = expandTarget (modOpt, els, sIn, sOut)
            val ifThen = A.Compound ("->", [gCond, gThn], spIf)
          in
            (SOME (A.Compound (";", [ifThen, gEls], sp)), sOut)
          end
      | A.Compound (";", [A.Compound ("*->", [cond, thn], spIf), els], sp) =>
          let
            val sOut = targetVar sp
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, spIf)
            val gThn = expandTarget (modOpt, thn, sMid, sOut)
            val gEls = expandTarget (modOpt, els, sIn, sOut)
            val ifThen = A.Compound ("*->", [gCond, gThn], spIf)
          in
            (SOME (A.Compound (";", [ifThen, gEls], sp)), sOut)
          end
      | A.Compound ("|", [A.Compound ("*->", [cond, thn], spIf), els], sp) =>
          let
            val sOut = targetVar sp
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, spIf)
            val gThn = expandTarget (modOpt, thn, sMid, sOut)
            val gEls = expandTarget (modOpt, els, sIn, sOut)
            val ifThen = A.Compound ("*->", [gCond, gThn], spIf)
          in
            (SOME (A.Compound (";", [ifThen, gEls], sp)), sOut)
          end
      | A.Compound (";", [a, b], sp) =>
          let
            val sOut = targetVar sp
            val gA = expandTarget (modOpt, a, sIn, sOut)
            val gB = expandTarget (modOpt, b, sIn, sOut)
          in
            (SOME (A.Compound (";", [gA, gB], sp)), sOut)
          end
      | A.Compound ("|", [a, b], sp) =>
          let
            val sOut = targetVar sp
            val gA = expandTarget (modOpt, a, sIn, sOut)
            val gB = expandTarget (modOpt, b, sIn, sOut)
          in
            (SOME (A.Compound (";", [gA, gB], sp)), sOut)
          end
      | A.Compound ("->", [cond, thn], sp) =>
          let
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, sp)
            val (gThnOpt, sOut) = expandBodyCore (fresh, modOpt, thn, sMid, sTargetOpt)
            val gThn = getOrTrue (gThnOpt, A.spanOf thn)
          in
            (SOME (A.Compound ("->", [gCond, gThn], sp)), sOut)
          end
      | A.Compound ("*->", [cond, thn], sp) =>
          let
            val (gCondOpt, sMid) = expandFree (modOpt, cond, sIn)
            val gCond = getOrTrue (gCondOpt, sp)
            val (gThnOpt, sOut) = expandBodyCore (fresh, modOpt, thn, sMid, sTargetOpt)
            val gThn = getOrTrue (gThnOpt, A.spanOf thn)
          in
            (SOME (A.Compound ("*->", [gCond, gThn], sp)), sOut)
          end
      | A.Compound ("\\+", [inner], sp) =>
          let
            val (gInnerOpt, _) = expandFree (modOpt, inner, sIn)
            val gInner = getOrTrue (gInnerOpt, A.spanOf inner)
            val negGoal = A.Compound ("\\+", [gInner], sp)
          in
            finishNoConsume (SOME negGoal, sp)
          end
      | A.Compound (":", [modTerm, inner], sp) =>
          (case modTerm of
             A.Atom (m, msp) =>
               expandBodyCore (fresh, SOME (m, msp), inner, sIn, sTargetOpt)
           | A.Var _ =>
               let val sOut = targetVar sp in
                 (SOME (A.Compound ("phrase", [body, sIn, sOut], sp)), sOut)
               end
           | A.Anon _ =>
               let val sOut = targetVar sp in
                 (SOME (A.Compound ("phrase", [body, sIn, sOut], sp)), sOut)
               end
           | _ =>
               dcgErr (A.spanOf modTerm, "type_error", "DCG module qualifier must be an atom"))
      | A.Atom (name, sp) =>
          let
            val sOut = targetVar sp
            val call = A.Compound (name, [sIn, sOut], sp)
          in
            (SOME (wrapMod (modOpt, call, sp)), sOut)
          end
      | A.Compound (name, args, sp) =>
          let
            val sOut = targetVar sp
            val call = A.Compound (name, args @ [sIn, sOut], sp)
          in
            (SOME (wrapMod (modOpt, call, sp)), sOut)
          end
      | _ =>
          dcgErr (A.spanOf body, "type_error", "DCG body goal must be callable")
    end

  fun expandBody (body, sIn, sOut) =
    let
      val used = collectVars (sOut, collectVars (sIn, collectVars (body, SEmpty)))
      val fresh = makeFreshGen used
      val (gOpt, _) = expandBodyCore (fresh, NONE, body, sIn, SOME sOut)
    in
      getOrTrue (gOpt, A.spanOf body)
    end

  fun expandRule term =
    case term of
      A.Compound ("-->", [headTerm, bodyTerm], ruleSpan) =>
        let
          val {module, name, args, headSpan, pushback} = parseHead headTerm
          val used = collectVars (bodyTerm, collectVars (headTerm, SEmpty))
          val fresh = makeFreshGen used
          val s0 = fresh headSpan
          val sOut = fresh headSpan
          val rawHead = A.Compound (name, args @ [s0, sOut], headSpan)
          val expandedHead = wrapMod (module, rawHead, headSpan)
          val expandedBody =
            case pushback of
              NONE =>
                let val (gOpt, _) = expandBodyCore (fresh, NONE, bodyTerm, s0, SOME sOut) in
                  getOrTrue (gOpt, A.spanOf bodyTerm)
                end
            | SOME (pbElems, pbSpan) =>
                let
                  val sMid = fresh pbSpan
                  val (gOpt, _) = expandBodyCore (fresh, NONE, bodyTerm, s0, SOME sMid)
                  val bodyGoal = getOrTrue (gOpt, A.spanOf bodyTerm)
                  val pbGoal =
                    case pbElems of
                      [] => mkEq (sOut, sMid, pbSpan)
                    | _ => mkEq (sOut, A.mkListTail (pbElems, sMid, pbSpan), pbSpan)
                in
                  mkConj (bodyGoal, pbGoal, ruleSpan)
                end
        in
          A.Compound (":-", [expandedHead, expandedBody], ruleSpan)
        end
    | _ =>
        dcgErr (A.spanOf term, "type_error", "expected DCG grammar rule '-->'/2")

  fun expandItem item =
    case item of
      A.Clause (term, sp) =>
        if isDcgRule term then A.Clause (expandRule term, sp)
        else item
    | A.Directive _ => item

  fun expandItems items = List.map expandItem items
end
