(* Constituency (PCFG CKY & Earley) and transition-based dependency parsing
   (Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O
   (docs/plans/lib/nlp.md, M11).

   Implements: NLP_PARSE *)
structure NlpParse :> NLP_PARSE =
struct
  datatype tree =
      Leaf of string * string
    | Node of string * tree list

  type pcfg_rule = {
    lhs : string,
    rhs : string list,
    prob : real
  }

  datatype transition_system =
      ArcStandard
    | ArcEager
    | ArcHybrid
    | Swap

  (* ---- PTB S-expression serialization & bomb-safe iterative parser ---- *)

  fun needsQuotes (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            if c = #"(" orelse c = #")" orelse c = #"\"" orelse c = #"\\"
               orelse c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
               orelse Char.ord c < 32
            then true
            else loop (i + 1)
          end
    in
      n = 0 orelse loop 0
    end

  fun pushAtom (buf : CharBuf.t, s : string) : unit =
    if not (needsQuotes s) then CharBuf.pushString (buf, s)
    else
      let
        val n = String.size s
        fun loop i =
          if i >= n then ()
          else
            let val c = String.sub (s, i)
            in
              if c = #"\"" then CharBuf.pushString (buf, "\\\"")
              else if c = #"\\" then CharBuf.pushString (buf, "\\\\")
              else if c = #"\n" then CharBuf.pushString (buf, "\\n")
              else if c = #"\r" then CharBuf.pushString (buf, "\\r")
              else if c = #"\t" then CharBuf.pushString (buf, "\\t")
              else CharBuf.pushChar (buf, c);
              loop (i + 1)
            end
      in
        CharBuf.pushChar (buf, #"\"");
        loop 0;
        CharBuf.pushChar (buf, #"\"")
      end

  datatype sexpr_cmd =
      EmitTree of tree
    | EmitSpace
    | EmitClose

  fun treeToSexpr (t : tree) : string =
    let
      val buf = CharBuf.new 128
      fun loop [] = ()
        | loop (EmitSpace :: rest) = (CharBuf.pushChar (buf, #" "); loop rest)
        | loop (EmitClose :: rest) = (CharBuf.pushChar (buf, #")"); loop rest)
        | loop (EmitTree (Leaf (pos, word)) :: rest) = (
            CharBuf.pushChar (buf, #"(");
            pushAtom (buf, pos);
            CharBuf.pushChar (buf, #" ");
            pushAtom (buf, word);
            CharBuf.pushChar (buf, #")");
            loop rest
          )
        | loop (EmitTree (Node (lbl, children)) :: rest) =
            let
              fun interleave ([], tail) = tail
                | interleave (c :: cs, tail) =
                    EmitSpace :: EmitTree c :: interleave (cs, tail)
            in
              CharBuf.pushChar (buf, #"(");
              pushAtom (buf, lbl);
              loop (interleave (children, EmitClose :: rest))
            end
    in
      loop [EmitTree t];
      CharBuf.toString buf
    end

  datatype parse_frame =
      FPending of string
    | FLeaf of string * string
    | FNode of string * tree list

  fun isSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun treeFromSexpr (lim : NlpLimits.t) (input : string) : tree =
    let
      val () = NlpLimits.validate lim
      val n = String.size input
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, n)
      val maxDepth = Int.min (256, Int.max (64, #maxChartLen lim))
      val tokCountRef = ref 0

      fun bumpTokens () =
        let val c = !tokCountRef + 1
        in
          tokCountRef := c;
          NlpLimits.checkCap ("tokens", #maxTokens lim, c)
        end

      fun skipWs i =
        if i < n andalso isSpaceChar (String.sub (input, i)) then skipWs (i + 1)
        else i

      fun readQuoted (i : int) : string * int =
        let
          val buf = CharBuf.new 16
          fun loop j =
            if j >= n then
              NlpError.fail (NlpError.Syntax, "unterminated string literal in S-expression")
            else
              let val c = String.sub (input, j)
              in
                if c = #"\"" then (CharBuf.toString buf, j + 1)
                else if c = #"\\" then
                  if j + 1 >= n then
                    NlpError.fail (NlpError.Syntax, "unterminated escape in S-expression")
                  else
                    let val esc = String.sub (input, j + 1)
                    in
                      if esc = #"n" then CharBuf.pushChar (buf, #"\n")
                      else if esc = #"r" then CharBuf.pushChar (buf, #"\r")
                      else if esc = #"t" then CharBuf.pushChar (buf, #"\t")
                      else CharBuf.pushChar (buf, esc);
                      loop (j + 2)
                    end
                else (CharBuf.pushChar (buf, c); loop (j + 1))
              end
        in
          loop (i + 1)
        end

      fun readAtom (i : int) : string * int =
        if i >= n then
          NlpError.fail (NlpError.Syntax, "unexpected end of S-expression")
        else if String.sub (input, i) = #"\"" then
          readQuoted i
        else
          let
            fun scan j =
              if j >= n then j
              else
                let val c = String.sub (input, j)
                in
                  if isSpaceChar c orelse c = #"(" orelse c = #")" orelse c = #"\"" then j
                  else scan (j + 1)
                end
            val j = scan i
          in
            if j = i then
              NlpError.fail (NlpError.Syntax, "expected atom in S-expression")
            else
              (String.substring (input, i, j - i), j)
          end

      fun openFrame (i : int, stack : parse_frame list) : parse_frame list * int =
        let
          val depth = List.length stack + 1
          val () =
            if depth > maxDepth then
              NlpError.fail (NlpError.LimitExceeded,
                "S-expression nesting depth " ^ Int.toString depth
                ^ " exceeds limit " ^ Int.toString maxDepth)
            else ()
          val () = bumpTokens ()
          val j = skipWs (i + 1)
        in
          if j >= n then
            NlpError.fail (NlpError.Syntax, "unexpected end of S-expression after '('")
          else
            let val c = String.sub (input, j)
            in
              if c = #")" then
                NlpError.fail (NlpError.Syntax, "empty '()' S-expression is invalid")
              else if c = #"(" then
                (FNode ("ROOT", []) :: stack, j)
              else
                let
                  val (lbl, j') = readAtom j
                  val () = bumpTokens ()
                in
                  (FPending lbl :: stack, j')
                end
            end
        end

      fun parseLoop (i : int, stack : parse_frame list) : tree * int =
        let val j = skipWs i
        in
          if j >= n then
            NlpError.fail (NlpError.Syntax, "unclosed '(' in S-expression")
          else
            let val c = String.sub (input, j)
            in
              if c = #"(" then
                let
                  val stack0 =
                    case stack of
                      [] => NlpError.fail (NlpError.Syntax, "internal empty stack")
                    | FLeaf _ :: _ =>
                        NlpError.fail (NlpError.Syntax, "unexpected '(' inside leaf expression")
                    | FPending lbl :: rest => FNode (lbl, []) :: rest
                    | FNode _ :: _ => stack
                  val (stack1, j1) = openFrame (j, stack0)
                in
                  parseLoop (j1, stack1)
                end
              else if c = #")" then
                let
                  val (completed, restStack) =
                    case stack of
                      [] => NlpError.fail (NlpError.Syntax, "unexpected ')'")
                    | FPending lbl :: rest => (Node (lbl, []), rest)
                    | FLeaf (pos, word) :: rest => (Leaf (pos, word), rest)
                    | FNode (lbl, revCs) :: rest => (Node (lbl, List.rev revCs), rest)
                in
                  case restStack of
                    [] => (completed, j + 1)
                  | FPending plbl :: outer =>
                      parseLoop (j + 1, FNode (plbl, [completed]) :: outer)
                  | FNode (plbl, revCs) :: outer =>
                      parseLoop (j + 1, FNode (plbl, completed :: revCs) :: outer)
                  | FLeaf _ :: _ =>
                      NlpError.fail (NlpError.Syntax, "unexpected constituent inside leaf")
                end
              else
                let
                  val (w, j1) = readAtom j
                  val () = bumpTokens ()
                  val stack1 =
                    case stack of
                      FPending lbl :: rest => FLeaf (lbl, w) :: rest
                    | FLeaf _ :: _ =>
                        NlpError.fail (NlpError.Syntax, "unexpected extra token in leaf S-expression")
                    | FNode _ :: _ =>
                        NlpError.fail (NlpError.Syntax, "unexpected bare word after constituent child")
                    | [] => NlpError.fail (NlpError.Syntax, "unexpected atom outside S-expression")
                in
                  parseLoop (j1, stack1)
                end
            end
        end

      val i0 = skipWs 0
      val () =
        if i0 >= n orelse String.sub (input, i0) <> #"(" then
          NlpError.fail (NlpError.Syntax, "S-expression must begin with '('")
        else ()
      val (initStack, i1) = openFrame (i0, [])
      val (res, iEnd) = parseLoop (i1, initStack)
      val iTrail = skipWs iEnd
      val () =
        if iTrail < n then
          NlpError.fail (NlpError.Syntax, "unexpected trailing content after S-expression")
        else ()
    in
      res
    end

  fun treeYield (t : tree) : (string * string) vector =
    let
      fun collect (Leaf (pos, word), acc) = (pos, word) :: acc
        | collect (Node (_, children), acc) = List.foldl collect acc children
    in
      Vector.fromList (List.rev (collect (t, [])))
    end

  (* ---- PCFG representation, induction, CKY (CNF), and Viterbi Earley ---- *)

  type internal_rule = {
    lhs : int,
    rhs : int vector,
    logProb : real
  }

  type pcfg = {
    start : string,
    starts : (int * real) vector,
    symNames : string vector,
    symToId : int StringMap.map,
    rules : internal_rule vector,
    hasStructural : bool vector,
    lexLogProbs : real StringMap.map option vector
  }

  val negInf : real = ~1.0e300
  val unseenWordLogProb : real = ~14.0

  fun isFiniteNegLp (lp : real) : bool = lp > ~1.0e200

  fun nodeLabel (Leaf (pos, _)) = pos
    | nodeLabel (Node (lbl, _)) = lbl

  fun inducePcfg (trees : tree list) : pcfg =
    let
      val () =
        if List.null trees then
          NlpError.fail (NlpError.Format, "inducePcfg requires at least one tree")
        else ()
      val symTable : int StringTable.table = StringTable.new 64
      val symRev : string list ref = ref []
      val numSymsRef = ref 0

      fun internSym (s : string) : int =
        case StringTable.find (symTable, s) of
          SOME id => id
        | NONE =>
            let val id = !numSymsRef
            in
              numSymsRef := id + 1;
              StringTable.insert (symTable, s, id);
              symRev := s :: !symRev;
              id
            end

      val startCounts : int IntMap.map ref = ref IntMap.empty
      val lhsTotals : int IntMap.map ref = ref IntMap.empty
      val structCounts : (int list * int) list IntMap.map ref = ref IntMap.empty
      val lexCounts : int StringMap.map IntMap.map ref = ref IntMap.empty

      fun incIntMap (mRef, k) =
        let val prev = Option.getOpt (IntMap.find (!mRef, k), 0)
        in mRef := IntMap.insert (!mRef, k, prev + 1) end

      fun addStructRule (lhsId : int, rhsIds : int list) : unit =
        let
          val cur = Option.getOpt (IntMap.find (!structCounts, lhsId), [])
          fun bump [] = [(rhsIds, 1)]
            | bump ((r, c) :: rest) =
                if r = rhsIds then (r, c + 1) :: rest
                else (r, c) :: bump rest
        in
          structCounts := IntMap.insert (!structCounts, lhsId, bump cur)
        end

      fun addLexRule (posId : int, word : string) : unit =
        let
          val wm = Option.getOpt (IntMap.find (!lexCounts, posId), StringMap.empty)
          val c = Option.getOpt (StringMap.find (wm, word), 0)
        in
          lexCounts := IntMap.insert (!lexCounts, posId, StringMap.insert (wm, word, c + 1))
        end

      fun walkTree (t : tree) : int =
        case t of
          Leaf (pos, word) =>
            let val pid = internSym pos
            in
              incIntMap (lhsTotals, pid);
              addLexRule (pid, word);
              pid
            end
        | Node (lbl, children) =>
            let
              val lid = internSym lbl
              val rhsIds = List.map walkTree children
            in
              incIntMap (lhsTotals, lid);
              addStructRule (lid, rhsIds);
              lid
            end

      fun processRoot (t : tree) : unit =
        let val rid = walkTree t
        in incIntMap (startCounts, rid) end

      val () = List.app processRoot trees

      val numSyms = !numSymsRef
      val symNames = Vector.fromList (List.rev (!symRev))
      val symToId = Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty symNames

      val totalTrees = Real.fromInt (List.length trees)
      val startPairs =
        ListSort.sort (fn ((id1, c1), (id2, c2)) =>
          case Int.compare (c2, c1) of
            EQUAL => String.compare (Vector.sub (symNames, id1), Vector.sub (symNames, id2))
          | ord => ord) (IntMap.toList (!startCounts))
      val starts = Vector.fromList (List.map (fn (id, c) =>
        (id, Math.ln (Real.fromInt c / totalTrees))) startPairs)
      val primaryStart = Vector.sub (symNames, #1 (hd startPairs))

      val hasStructural = Vector.tabulate (numSyms, fn id =>
        case IntMap.find (!structCounts, id) of
          SOME (_ :: _) => true
        | _ => false)

      val lexLogProbs = Vector.tabulate (numSyms, fn id =>
        case IntMap.find (!lexCounts, id) of
          NONE => NONE
        | SOME wm =>
            let
              val tot = Real.fromInt (IntMap.lookup (!lhsTotals, id))
              val lpm = StringMap.map (fn c => Math.ln (Real.fromInt c / tot)) wm
            in
              SOME lpm
            end)

      fun cmpRule ((r1 : internal_rule), (r2 : internal_rule)) =
        case String.compare (Vector.sub (symNames, #lhs r1), Vector.sub (symNames, #lhs r2)) of
          EQUAL =>
            let
              val v1 = #rhs r1
              val v2 = #rhs r2
              val n1 = Vector.length v1
              val n2 = Vector.length v2
              fun cmpRhs i =
                if i >= n1 andalso i >= n2 then EQUAL
                else if i >= n1 then LESS
                else if i >= n2 then GREATER
                else
                  case String.compare (Vector.sub (symNames, Vector.sub (v1, i)),
                                       Vector.sub (symNames, Vector.sub (v2, i))) of
                    EQUAL => cmpRhs (i + 1)
                  | ord => ord
            in
              cmpRhs 0
            end
        | ord => ord

      val rulesList =
        IntMap.foldli (fn (lhsId, entries, acc) =>
          let val tot = Real.fromInt (IntMap.lookup (!lhsTotals, lhsId))
          in
            List.foldl (fn ((rhsIds, c), a) =>
              {
                lhs = lhsId,
                rhs = Vector.fromList rhsIds,
                logProb = Math.ln (Real.fromInt c / tot)
              } :: a) acc entries
          end) [] (!structCounts)
      val sortedRules = ListSort.sort cmpRule rulesList
    in
      {
        start = primaryStart,
        starts = starts,
        symNames = symNames,
        symToId = symToId,
        rules = Vector.fromList sortedRules,
        hasStructural = hasStructural,
        lexLogProbs = lexLogProbs
      }
    end

  fun pcfgFromRules ({start, rules} : {start : string, rules : pcfg_rule list}) : pcfg =
    let
      val () =
        if start = "" then
          NlpError.fail (NlpError.Format, "pcfgFromRules requires non-empty start symbol")
        else if List.null rules then
          NlpError.fail (NlpError.Format, "pcfgFromRules requires at least one rule")
        else ()
      val symTable : int StringTable.table = StringTable.new 64
      val symRev : string list ref = ref []
      val numSymsRef = ref 0
      fun internSym s =
        case StringTable.find (symTable, s) of
          SOME id => id
        | NONE =>
            let val id = !numSymsRef
            in
              numSymsRef := id + 1;
              StringTable.insert (symTable, s, id);
              symRev := s :: !symRev;
              id
            end
      val startId = internSym start
      fun convRule ({lhs, rhs, prob} : pcfg_rule) : internal_rule =
        let
          val () =
            if lhs = "" then
              NlpError.fail (NlpError.Format, "PCFG rule lhs must be non-empty")
            else if not (Real.isFinite prob) orelse prob <= 0.0 orelse prob > 1.0 then
              NlpError.fail (NlpError.Format,
                "PCFG rule probability must be in (0.0, 1.0], got " ^ Real.toString prob)
            else ()
          val lid = internSym lhs
          val rids = Vector.fromList (List.map (fn s =>
            if s = "" then NlpError.fail (NlpError.Format, "PCFG rule rhs symbol must be non-empty")
            else internSym s) rhs)
        in
          {lhs = lid, rhs = rids, logProb = Math.ln prob}
        end
      val irules = Vector.fromList (List.map convRule rules)
      val numSyms = !numSymsRef
      val symNames = Vector.fromList (List.rev (!symRev))
      val symToId = Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty symNames
      val hasStructArr = Array.array (numSyms, false)
      val () = Vector.app (fn r => Array.update (hasStructArr, #lhs r, true)) irules
    in
      {
        start = start,
        starts = Vector.fromList [(startId, 0.0)],
        symNames = symNames,
        symToId = symToId,
        rules = irules,
        hasStructural = Array.vector hasStructArr,
        lexLogProbs = Vector.tabulate (numSyms, fn _ => NONE)
      }
    end

  fun pcfgStart (g : pcfg) : string = #start g

  fun pcfgRules (g : pcfg) : pcfg_rule list =
    let val syms = #symNames g
    in
      Vector.foldr (fn (r : internal_rule, acc) =>
        {
          lhs = Vector.sub (syms, #lhs r),
          rhs = Vector.foldr (fn (sid, rs) => Vector.sub (syms, sid) :: rs) [] (#rhs r),
          prob = Math.exp (#logProb r)
        } :: acc) [] (#rules g)
    end

  (* Resolve leaf emission log-probability for symbol `symId` on input `(posTag, word)`. *)
  fun leafEmitLogProb (g : pcfg, symId : int, posTag : string, word : string) : real option =
    case Vector.sub (#lexLogProbs g, symId) of
      SOME wm =>
        (case StringMap.find (wm, word) of
           SOME lp => SOME lp
         | NONE =>
             if posTag <> "" andalso posTag = Vector.sub (#symNames g, symId) then
               SOME unseenWordLogProb
             else NONE)
    | NONE =>
        if posTag <> "" andalso posTag = Vector.sub (#symNames g, symId)
           andalso not (Vector.sub (#hasStructural g, symId))
        then SOME 0.0
        else NONE

  fun matchingPreterminals (g : pcfg, posTag : string, word : string) : (int * string * real) list =
    if posTag <> "" then
      case StringMap.find (#symToId g, posTag) of
        NONE => []
      | SOME sid =>
          (case leafEmitLogProb (g, sid, posTag, word) of
             SOME lp => [(sid, posTag, lp)]
           | NONE => [])
    else
      let
        val numSyms = Vector.length (#symNames g)
        fun collect (sid, acc) =
          if sid >= numSyms then List.rev acc
          else
            case leafEmitLogProb (g, sid, "", word) of
              SOME lp => collect (sid + 1, (sid, Vector.sub (#symNames g, sid), lp) :: acc)
            | NONE => collect (sid + 1, acc)
      in
        collect (0, [])
      end

  (* ---- Epsilon elimination + CNF binarization + unary closure + CKY ---- *)

  datatype cky_bp =
      CkyLeaf of string * string
    | CkyBin of int * int * int
    | CkyUnary of int list * int
    | CkyUnaryStep of int * (int * tree) list
    | CkyEpsRemoved of cky_bp * (int * tree) list

  (* Compute maximum-probability epsilon derivation tree for every nullable symbol. *)
  fun computeNullables (g : pcfg) : (real * tree) option vector =
    let
      val numSyms = Vector.length (#symNames g)
      val bestLp = Array.array (numSyms, negInf)
      val bestTree : tree option array = Array.array (numSyms, NONE)
      val rules = #rules g

      fun relax () =
        let
          val changed = ref false
          fun checkRule (r : internal_rule) =
            let
              val rhs = #rhs r
              val m = Vector.length rhs
              fun sumRhs (k, lpAcc, csRev) =
                if k >= m then SOME (lpAcc, List.rev csRev)
                else
                  let val s = Vector.sub (rhs, k)
                  in
                    case Array.sub (bestTree, s) of
                      NONE => NONE
                    | SOME ct => sumRhs (k + 1, lpAcc + Array.sub (bestLp, s), ct :: csRev)
                  end
            in
              case sumRhs (0, #logProb r, []) of
                NONE => ()
              | SOME (candLp, cs) =>
                  if candLp > Array.sub (bestLp, #lhs r) + 1e~12 then (
                    Array.update (bestLp, #lhs r, candLp);
                    Array.update (bestTree, #lhs r,
                      SOME (Node (Vector.sub (#symNames g, #lhs r), cs)));
                    changed := true
                  ) else ()
            end
          val () = Vector.app checkRule rules
        in
          if !changed then relax () else ()
        end
      val () = relax ()
    in
      Vector.tabulate (numSyms, fn i =>
        case Array.sub (bestTree, i) of
          NONE => NONE
        | SOME t => SOME (Array.sub (bestLp, i), t))
    end

  fun parseCky (lim : NlpLimits.t) (g : pcfg) (sent : (string * string) vector) : (tree * real) option =
    let
      val () = NlpLimits.validate lim
      val n = Vector.length sent
      val () = NlpLimits.checkCap ("chartLen", #maxChartLen lim, n)
      val () = NlpLimits.checkCap ("tokens", #maxTokens lim, n)
      val nullables = computeNullables g
    in
      if n = 0 then
        let
          val best = ref (NONE : (tree * real) option)
          fun tryStart (sid, sLp) =
            case Vector.sub (nullables, sid) of
              NONE => ()
            | SOME (epsLp, t) =>
                let val tot = sLp + epsLp
                in
                  case !best of
                    NONE => best := SOME (t, tot)
                  | SOME (_, bLp) => if tot > bLp then best := SOME (t, tot) else ()
                end
          val () = Vector.app tryStart (#starts g)
        in
          Option.map (fn (t, lp) => (t, Math.exp lp)) (!best)
        end
      else
        let
          val numOrig = Vector.length (#symNames g)
          val hasAnyEps = Vector.exists (fn r => Vector.length (#rhs r) = 0) (#rules g)

          (* Expand nullable RHS positions when epsilon rules exist. *)
          type expanded_rule = {
            lhs : int,
            rhs : int vector,
            logProb : real,
            omitted : (int * tree) list
          }

          val expandedRules : expanded_rule list =
            let
              fun expandRule (r : internal_rule) : expanded_rule list =
                let
                  val rhs = #rhs r
                  val m = Vector.length rhs
                in
                  if m = 0 then []
                  else if not hasAnyEps then
                    [{lhs = #lhs r, rhs = rhs, logProb = #logProb r, omitted = []}]
                  else
                    let
                      fun gen (idx, keptCount, keptRev, omRev, lpAcc) =
                        if idx >= m then
                          if keptCount = 0 then []
                          else [{
                            lhs = #lhs r,
                            rhs = Vector.fromList (List.rev keptRev),
                            logProb = lpAcc,
                            omitted = List.rev omRev
                          }]
                        else
                          let
                            val s = Vector.sub (rhs, idx)
                            val keepBranch = gen (idx + 1, keptCount + 1, s :: keptRev, omRev, lpAcc)
                          in
                            case Vector.sub (nullables, s) of
                              NONE => keepBranch
                            | SOME (epsLp, epsT) =>
                                let
                                  val skipBranch =
                                    gen (idx + 1, keptCount, keptRev, (idx, epsT) :: omRev, lpAcc + epsLp)
                                in
                                  keepBranch @ skipBranch
                                end
                          end
                    in
                      gen (0, 0, [], [], #logProb r)
                    end
                end
            in
              Vector.foldr (fn (r, acc) => expandRule r @ acc) [] (#rules g)
            end

          (* Binarize all expanded rules with |rhs| >= 3 into right-branching binary rules. *)
          type bin_rule = {
            lhs : int,
            left : int,
            right : int,
            logProb : real,
            omitted : (int * tree) list
          }

          type unary_edge = {
            lhs : int,
            rhs : int,
            logProb : real,
            omitted : (int * tree) list
          }

          val nextAuxId = ref numOrig
          val binListRev : bin_rule list ref = ref []
          val unaryListRev : unary_edge list ref = ref []

          fun addExpanded (er : expanded_rule) : unit =
            let
              val rhs = #rhs er
              val m = Vector.length rhs
            in
              if m = 1 then
                unaryListRev := {
                  lhs = #lhs er,
                  rhs = Vector.sub (rhs, 0),
                  logProb = #logProb er,
                  omitted = #omitted er
                } :: !unaryListRev
              else if m = 2 then
                binListRev := {
                  lhs = #lhs er,
                  left = Vector.sub (rhs, 0),
                  right = Vector.sub (rhs, 1),
                  logProb = #logProb er,
                  omitted = #omitted er
                } :: !binListRev
              else
                let
                  fun chain (curLhs, idx, lp, om) =
                    if idx + 2 = m then
                      binListRev := {
                        lhs = curLhs,
                        left = Vector.sub (rhs, idx),
                        right = Vector.sub (rhs, idx + 1),
                        logProb = lp,
                        omitted = om
                      } :: !binListRev
                    else
                      let
                        val auxId = !nextAuxId
                        val () = nextAuxId := auxId + 1
                      in
                        binListRev := {
                          lhs = curLhs,
                          left = Vector.sub (rhs, idx),
                          right = auxId,
                          logProb = lp,
                          omitted = om
                        } :: !binListRev;
                        chain (auxId, idx + 1, 0.0, [])
                      end
                in
                  chain (#lhs er, 0, #logProb er, #omitted er)
                end
            end

          val () = List.app addExpanded expandedRules
          val totalSyms = !nextAuxId
          val binRules = Vector.fromList (List.rev (!binListRev))

          (* Precompute max-probability unary chains A ->+ B among original symbols (length <= numOrig).
             Note: unary rules with omitted nullable daughters (from epsilon elimination) are stored as
             single-step edges too, wrapping their omitted trees cleanly on reconstruction. *)
          type unary_path = {
            target : int,
            chain : int list,
            logProb : real
          }

          (* Store direct unary edges keyed by rhs so closure only inspects reachable base symbols.
             First compute simple all-pairs max-product unary chains for pure unary edges (omitted = []),
             and also handle unary rules with omitted daughters in iterative closure per cell. *)
          val pureUnaryEdges = List.filter (fn (u : unary_edge) => List.null (#omitted u)) (!unaryListRev)
          val epsUnaryEdges = List.filter (fn (u : unary_edge) => not (List.null (#omitted u))) (!unaryListRev)

          val pureOutByRhs : unary_edge list vector =
            let
              val arr = Array.array (numOrig, [])
              val () = List.app (fn (u : unary_edge) =>
                Array.update (arr, #rhs u, u :: Array.sub (arr, #rhs u))) pureUnaryEdges
            in
              Array.vector arr
            end

          (* For each base symbol `b` (`0 <= b < numOrig`), Dijkstra / Bellman-Ford for best paths A ->+ b. *)
          val unaryClosureByRhs : unary_path list vector =
            let
              fun closureForBase (b : int) : unary_path list =
                let
                  val dist = Array.array (numOrig, negInf)
                  val chainArr : int list array = Array.array (numOrig, [])
                  val queue : (int * real * int list) list ref = ref []
                  val () = List.app (fn (u : unary_edge) =>
                    let val a = #lhs u
                    in
                      if #logProb u > Array.sub (dist, a) then (
                        Array.update (dist, a, #logProb u);
                        Array.update (chainArr, a, [a]);
                        queue := (a, #logProb u, [a]) :: !queue
                      ) else ()
                    end) (Vector.sub (pureOutByRhs, b))

                  fun relaxSteps (step : int) =
                    if step >= numOrig then ()
                    else
                      let
                        val curQ = !queue
                        val () = queue := []
                      in
                        if List.null curQ then ()
                        else
                          let
                            fun expand (mid, midLp, midChain) =
                              List.app (fn (u : unary_edge) =>
                                let
                                  val a = #lhs u
                                  val candLp = midLp + #logProb u
                                in
                                  if candLp > Array.sub (dist, a) + 1e~12
                                     andalso not (List.exists (fn x => x = a) midChain)
                                  then (
                                    Array.update (dist, a, candLp);
                                    Array.update (chainArr, a, a :: midChain);
                                    queue := (a, candLp, a :: midChain) :: !queue
                                  ) else ()
                                end) (Vector.sub (pureOutByRhs, mid))
                          in
                            List.app expand curQ;
                            relaxSteps (step + 1)
                          end
                      end
                  val () = relaxSteps 1
                  fun collect (a, acc) =
                    if a >= numOrig then acc
                    else if isFiniteNegLp (Array.sub (dist, a)) then
                      collect (a + 1, {target = a, chain = Array.sub (chainArr, a), logProb = Array.sub (dist, a)} :: acc)
                    else collect (a + 1, acc)
                in
                  collect (0, [])
                end
            in
              Vector.tabulate (numOrig, closureForBase)
            end

          (* Index binary rules by (left, right)? Even simpler: group binary rules by `left` or keep
             a sparse list of active symbols in each cell `[i, j]` so CKY skips empty cells! *)
          val binByLeft : bin_rule list vector =
            let
              val arr = Array.array (totalSyms, [])
              val () = Vector.app (fn (br : bin_rule) =>
                Array.update (arr, #left br, br :: Array.sub (arr, #left br))) binRules
            in
              Array.vector arr
            end

          (* Chart indexed by [i][j] (`0 <= i < j <= n`): dense score/bp arrays for `totalSyms`
             plus active symbol list for sparse split iteration. *)
          val chartSize = (n + 1) * (n + 1)
          val cellScores : real array option array = Array.array (chartSize, NONE)
          val cellBaseScores : real array option array = Array.array (chartSize, NONE)
          val cellBaseBps : cky_bp option array option array = Array.array (chartSize, NONE)
          val cellBps : cky_bp option array option array = Array.array (chartSize, NONE)
          val cellActives : int list array = Array.array (chartSize, [])

          fun idx2 (i, j) = i * (n + 1) + j

          fun applyUnaryClosure (i : int, j : int, baseSc : real array, baseBp : cky_bp option array) : unit =
            let
              val sc = Array.array (totalSyms, negInf)
              val bp : cky_bp option array = Array.array (totalSyms, NONE)
              val activeRev = ref []
              val inActive = Array.array (totalSyms, false)

              fun setScore (sym, lp, b) =
                if lp > Array.sub (sc, sym) then (
                  Array.update (sc, sym, lp);
                  Array.update (bp, sym, SOME b);
                  if not (Array.sub (inActive, sym)) then (
                    Array.update (inActive, sym, true);
                    activeRev := sym :: !activeRev
                  ) else ()
                ) else ()

              (* Copy base scores (binary / preterminal). *)
              fun copyBase s =
                if s >= totalSyms then ()
                else (
                  (case Array.sub (baseBp, s) of
                     NONE => ()
                   | SOME b => setScore (s, Array.sub (baseSc, s), b));
                  copyBase (s + 1)
                )
              val () = copyBase 0

              (* Apply pure unary closure from all active original symbols in `baseBp`. *)
              fun applyPure s =
                if s >= numOrig then ()
                else (
                  (case Array.sub (baseBp, s) of
                     NONE => ()
                   | SOME _ =>
                       let val sLp = Array.sub (baseSc, s)
                       in
                         List.app (fn (up : unary_path) =>
                           setScore (#target up, sLp + #logProb up, CkyUnary (#chain up, s))
                         ) (Vector.sub (unaryClosureByRhs, s))
                       end);
                  applyPure (s + 1)
                )
              val () = applyPure 0

              (* If grammar has epsilon-derived unary rules with omitted children, propagate iteratively. *)
              fun applyEpsUnary () =
                if List.null epsUnaryEdges then ()
                else
                  let
                    fun step () =
                      let
                        val any = ref false
                        val () = List.app (fn (u : unary_edge) =>
                          let val rhsLp = Array.sub (sc, #rhs u)
                          in
                            if isFiniteNegLp rhsLp then
                              let val candLp = rhsLp + #logProb u
                              in
                                if candLp > Array.sub (sc, #lhs u) + 1e~12 then (
                                  setScore (#lhs u, candLp,
                                    CkyUnaryStep (#rhs u, #omitted u));
                                  any := true
                                ) else ()
                              end
                            else ()
                          end) epsUnaryEdges
                        val () =
                          List.app (fn (u : unary_edge) =>
                            let val rhsLp = Array.sub (sc, #rhs u)
                            in
                              if isFiniteNegLp rhsLp then
                                let val candLp = rhsLp + #logProb u
                                in
                                  if candLp > Array.sub (sc, #lhs u) + 1e~12 then (
                                    setScore (#lhs u, candLp, CkyUnaryStep (#rhs u, []));
                                    any := true
                                  ) else ()
                                end
                              else ()
                            end) pureUnaryEdges
                      in
                        if !any then step () else ()
                      end
                  in
                    step ()
                  end
              val () = applyEpsUnary ()

              val cid = idx2 (i, j)
            in
              if List.null (!activeRev) then ()
              else (
                Array.update (cellBaseScores, cid, SOME baseSc);
                Array.update (cellBaseBps, cid, SOME baseBp);
                Array.update (cellScores, cid, SOME sc);
                Array.update (cellBps, cid, SOME bp);
                Array.update (cellActives, cid, !activeRev)
              )
            end

          (* Fill length-1 preterminal spans [i, i+1). *)
          fun fillLen1 i =
            if i >= n then ()
            else
              let
                val (posTag, word) = Vector.sub (sent, i)
                val matches = matchingPreterminals (g, posTag, word)
              in
                if List.null matches then ()
                else
                  let
                    val baseSc = Array.array (totalSyms, negInf)
                    val baseBp : cky_bp option array = Array.array (totalSyms, NONE)
                  in
                    List.app (fn (sid, symName, lp) =>
                      if lp > Array.sub (baseSc, sid) then (
                        Array.update (baseSc, sid, lp);
                        Array.update (baseBp, sid, SOME (CkyLeaf (symName, word)))
                      ) else ()) matches;
                    applyUnaryClosure (i, i + 1, baseSc, baseBp)
                  end;
                fillLen1 (i + 1)
              end
          val () = fillLen1 0

          (* Fill spans of length 2 .. n. *)
          fun fillSpanLen spanLen =
            if spanLen > n then ()
            else
              let
                fun fillI i =
                  if i + spanLen > n then ()
                  else
                    let
                      val j = i + spanLen
                      val baseSc = Array.array (totalSyms, negInf)
                      val baseBp : cky_bp option array = Array.array (totalSyms, NONE)
                      val anyFound = ref false
                      fun splitK k =
                        if k >= j then ()
                        else
                          let
                            val cidL = idx2 (i, k)
                            val cidR = idx2 (k, j)
                          in
                            (case (Array.sub (cellScores, cidL), Array.sub (cellScores, cidR)) of
                               (SOME scL, SOME scR) =>
                                 List.app (fn lSym =>
                                   let val lLp = Array.sub (scL, lSym)
                                   in
                                     List.app (fn (br : bin_rule) =>
                                       let val rLp = Array.sub (scR, #right br)
                                       in
                                         if isFiniteNegLp rLp then
                                           let val candLp = #logProb br + lLp + rLp
                                           in
                                             if candLp > Array.sub (baseSc, #lhs br) then (
                                               Array.update (baseSc, #lhs br, candLp);
                                               let val b0 = CkyBin (k, #left br, #right br)
                                                   val b =
                                                     if List.null (#omitted br) then b0
                                                     else CkyEpsRemoved (b0, #omitted br)
                                               in
                                                 Array.update (baseBp, #lhs br, SOME b)
                                               end;
                                               anyFound := true
                                             ) else ()
                                           end
                                         else ()
                                       end) (Vector.sub (binByLeft, lSym))
                                   end) (Array.sub (cellActives, cidL))
                             | _ => ());
                            splitK (k + 1)
                          end
                    in
                      splitK (i + 1);
                      if !anyFound then applyUnaryClosure (i, j, baseSc, baseBp) else ();
                      fillI (i + 1)
                    end
              in
                fillI 0;
                fillSpanLen (spanLen + 1)
              end
          val () = fillSpanLen 2

          (* Reconstruct lossless tree from CKY backpointers. *)
          val symNames = #symNames g
          fun insertOmitted ([], children) = children
            | insertOmitted (omitted, children) =
                let
                  fun merge (idx, cs, om) =
                    case om of
                      (pos, t) :: restOm =>
                        if pos = idx then t :: merge (idx + 1, cs, restOm)
                        else
                          (case cs of
                             c :: restCs => c :: merge (idx + 1, restCs, om)
                           | [] => t :: merge (idx + 1, [], restOm))
                    | [] => cs
                in
                  merge (0, children, omitted)
                end

          fun buildFromBp (i : int, j : int, sym : int, b : cky_bp) : tree =
            case b of
              CkyLeaf (pos, word) => Leaf (pos, word)
            | CkyUnary (chain, baseSym) =>
                let
                  val cid = idx2 (i, j)
                  val baseBpArr = valOf (Array.sub (cellBaseBps, cid))
                  val childTree = buildFromBp (i, j, baseSym, valOf (Array.sub (baseBpArr, baseSym)))
                  fun wrap [] = childTree
                    | wrap (s :: rest) = Node (Vector.sub (symNames, s), [wrap rest])
                in
                  wrap chain
                end
            | CkyUnaryStep (rhsSym, omitted) =>
                let val childTree = buildCell (i, j, rhsSym)
                in
                  Node (Vector.sub (symNames, sym), insertOmitted (omitted, [childTree]))
                end
            | CkyBin (k, lSym, rSym) =>
                let
                  val leftTree = buildCell (i, k, lSym)
                  val rightTrees =
                    if rSym >= numOrig then collectAux (k, j, rSym)
                    else [buildCell (k, j, rSym)]
                in
                  Node (Vector.sub (symNames, sym), leftTree :: rightTrees)
                end
            | CkyEpsRemoved (inner, omitted) =>
                (case buildFromBp (i, j, sym, inner) of
                   Node (lbl, cs) => Node (lbl, insertOmitted (omitted, cs))
                 | Leaf _ =>
                     Node (Vector.sub (symNames, sym), insertOmitted (omitted, [])))

          and collectAux (i : int, j : int, auxSym : int) : tree list =
            let
              val cid = idx2 (i, j)
              val bpArr = valOf (Array.sub (cellBps, cid))
            in
              case valOf (Array.sub (bpArr, auxSym)) of
                CkyBin (k, lSym, rSym) =>
                  let
                    val leftTree = buildCell (i, k, lSym)
                    val rightTrees =
                      if rSym >= numOrig then collectAux (k, j, rSym)
                      else [buildCell (k, j, rSym)]
                  in
                    leftTree :: rightTrees
                  end
              | _ => []
            end

          and buildCell (i : int, j : int, sym : int) : tree =
            let
              val cid = idx2 (i, j)
              val bpArr = valOf (Array.sub (cellBps, cid))
            in
              buildFromBp (i, j, sym, valOf (Array.sub (bpArr, sym)))
            end

          val topCid = idx2 (0, n)
        in
          case Array.sub (cellScores, topCid) of
            NONE => NONE
          | SOME topSc =>
              let
                val bestRoot = ref (NONE : (int * real) option)
                fun checkStart (sid, sLp) =
                  let val lp = Array.sub (topSc, sid)
                  in
                    if isFiniteNegLp lp then
                      let val tot = sLp + lp
                      in
                        case !bestRoot of
                          NONE => bestRoot := SOME (sid, tot)
                        | SOME (_, bLp) => if tot > bLp then bestRoot := SOME (sid, tot) else ()
                      end
                    else ()
                  end
                val () = Vector.app checkStart (#starts g)
              in
                case !bestRoot of
                  NONE => NONE
                | SOME (sid, totLp) => SOME (buildCell (0, n, sid), Math.exp totLp)
              end
        end
    end

  (* ---- Viterbi Earley Chart Parser ---- *)

  datatype earley_bp =
      EBpStart
    | EBpScan of int * tree                (* prev state id, scanned leaf *)
    | EBpComplete of int * int             (* prev waiting state id, completed state id *)

  fun parseEarley (lim : NlpLimits.t) (g : pcfg) (sent : (string * string) vector) : (tree * real) option =
    let
      val () = NlpLimits.validate lim
      val n = Vector.length sent
      val () = NlpLimits.checkCap ("chartLen", #maxChartLen lim, n)
      val () = NlpLimits.checkCap ("tokens", #maxTokens lim, n)
    in
      if n = 0 then
        let
          val nullables = computeNullables g
          val best = ref (NONE : (tree * real) option)
          val () = Vector.app (fn (sid, sLp) =>
            case Vector.sub (nullables, sid) of
              NONE => ()
            | SOME (epsLp, t) =>
                let val tot = sLp + epsLp
                in
                  case !best of
                    NONE => best := SOME (t, tot)
                  | SOME (_, bLp) => if tot > bLp then best := SOME (t, tot) else ()
                end) (#starts g)
        in
          Option.map (fn (t, lp) => (t, Math.exp lp)) (!best)
        end
      else
        let
          val numSyms = Vector.length (#symNames g)
          val rules = #rules g
          val rulesByLhs : int list vector =
            let
              val arr = Array.array (numSyms, [])
              val () = Vector.appi (fn (rid, r : internal_rule) =>
                Array.update (arr, #lhs r, rid :: Array.sub (arr, #lhs r))) rules
            in
              Array.vector arr
            end

          (* State storage in DynArrays for fast integer-indexed backpointers. *)
          val stRule = DynArray.new (256, 0)
          val stDot = DynArray.new (256, 0)
          val stStart = DynArray.new (256, 0)
          val stEnd = DynArray.new (256, 0)
          val stGamma = DynArray.new (256, 0.0)
          val stBp : earley_bp DynArray.t = DynArray.new (256, EBpStart)
          val stQueued = DynArray.new (256, false)

          (* Per-column key map: (ruleId, dot, start) -> stateId, keyed by string or nested IntMap.
             Nested IntMap: start -> (ruleId * (n+1)? No, ruleId -> dot -> stateId). *)
          val colStateMaps : int IntMap.map IntMap.map IntMap.map array =
            Array.array (n + 1, IntMap.empty)
          (* Waiters indexed by column `endCol` and expected `rhs[dot]` symbol `sym`:
             colWaiters[endCol][sym] = list of stateIds expecting `sym` at `endCol`. *)
          val colWaiters : int list array vector =
            Vector.tabulate (n + 1, fn _ => Array.array (numSyms, []))
          (* Completed symbols at `(startCol, endCol)`:
             compBest[endCol][startCol][lhsSym] = stateId. *)
          val compBest : int IntMap.map IntMap.map array =
            Array.array (n + 1, IntMap.empty)
          val predictedCol : bool array vector =
            Vector.tabulate (n + 1, fn _ => Array.array (numSyms, false))
          val colAgendas : int list ref vector =
            Vector.tabulate (n + 1, fn _ => ref [])

          fun findState (col : int, rid : int, dot : int, start : int) : int option =
            case IntMap.find (Array.sub (colStateMaps, col), start) of
              NONE => NONE
            | SOME byR =>
                (case IntMap.find (byR, rid) of
                   NONE => NONE
                 | SOME byD => IntMap.find (byD, dot))

          fun insertStateKey (col : int, rid : int, dot : int, start : int, sid : int) : unit =
            let
              val m0 = Array.sub (colStateMaps, col)
              val byR = Option.getOpt (IntMap.find (m0, start), IntMap.empty)
              val byD = Option.getOpt (IntMap.find (byR, rid), IntMap.empty)
              val byD' = IntMap.insert (byD, dot, sid)
              val byR' = IntMap.insert (byR, rid, byD')
            in
              Array.update (colStateMaps, col, IntMap.insert (m0, start, byR'))
            end

          fun enqueue (col : int, sid : int) : unit =
            if DynArray.sub (stQueued, sid) then ()
            else (
              DynArray.update (stQueued, sid, true);
              let val r = Vector.sub (colAgendas, col)
              in r := sid :: !r end
            )

          fun addOrRelax (col : int, rid : int, dot : int, start : int, gamma : real, bp : earley_bp) : unit =
            case findState (col, rid, dot, start) of
              NONE =>
                let
                  val sid = DynArray.length stRule
                  val () = DynArray.push (stRule, rid)
                  val () = DynArray.push (stDot, dot)
                  val () = DynArray.push (stStart, start)
                  val () = DynArray.push (stEnd, col)
                  val () = DynArray.push (stGamma, gamma)
                  val () = DynArray.push (stBp, bp)
                  val () = DynArray.push (stQueued, false)
                  val () = insertStateKey (col, rid, dot, start, sid)
                  val rhs = #rhs (Vector.sub (rules, rid))
                  val () =
                    if dot < Vector.length rhs then
                      let
                        val expSym = Vector.sub (rhs, dot)
                        val wArr = Vector.sub (colWaiters, col)
                      in
                        Array.update (wArr, expSym, sid :: Array.sub (wArr, expSym))
                      end
                    else ()
                in
                  enqueue (col, sid)
                end
            | SOME sid =>
                if gamma > DynArray.sub (stGamma, sid) + 1e~12 then (
                  DynArray.update (stGamma, sid, gamma);
                  DynArray.update (stBp, sid, bp);
                  enqueue (col, sid)
                ) else ()

          (* Seed column 0 with all start symbol productions. *)
          val () = Vector.app (fn (startSym, _) =>
            List.app (fn rid =>
              let val r = Vector.sub (rules, rid)
              in addOrRelax (0, rid, 0, 0, #logProb r, EBpStart) end
            ) (Vector.sub (rulesByLhs, startSym))) (#starts g)

          (* Process columns 0 .. n. *)
          fun processColumn (col : int) : unit =
            if col > n then ()
            else
              let
                val predArr = Vector.sub (predictedCol, col)
                val agRef = Vector.sub (colAgendas, col)

                fun drainAgenda () =
                  case !agRef of
                    [] => ()
                  | _ =>
                      let
                        val batch = List.rev (!agRef)
                        val () = agRef := []
                        fun handleState (sid : int) =
                          let
                            val () = DynArray.update (stQueued, sid, false)
                            val rid = DynArray.sub (stRule, sid)
                            val dot = DynArray.sub (stDot, sid)
                            val start = DynArray.sub (stStart, sid)
                            val gamma = DynArray.sub (stGamma, sid)
                            val r = Vector.sub (rules, rid)
                            val rhs = #rhs r
                            val rhsLen = Vector.length rhs
                          in
                            if dot = rhsLen then
                              (* Completer: record best completion for (lhs, start, col) and advance waiters at `start`. *)
                              let
                                val lhsSym = #lhs r
                                val cm = Array.sub (compBest, col)
                                val bySym = Option.getOpt (IntMap.find (cm, start), IntMap.empty)
                                val improved =
                                  case IntMap.find (bySym, lhsSym) of
                                    NONE => true
                                  | SOME oldCompSid =>
                                      gamma > DynArray.sub (stGamma, oldCompSid) + 1e~12
                                val () =
                                  if improved then
                                    Array.update (compBest, col,
                                      IntMap.insert (cm, start, IntMap.insert (bySym, lhsSym, sid)))
                                  else ()
                                val waiters = Array.sub (Vector.sub (colWaiters, start), lhsSym)
                              in
                                List.app (fn wSid =>
                                  let
                                    val wRid = DynArray.sub (stRule, wSid)
                                    val wDot = DynArray.sub (stDot, wSid)
                                    val wStart = DynArray.sub (stStart, wSid)
                                    val wGamma = DynArray.sub (stGamma, wSid)
                                  in
                                    addOrRelax (col, wRid, wDot + 1, wStart, wGamma + gamma,
                                      EBpComplete (wSid, sid))
                                  end) waiters
                              end
                            else
                              let val nextSym = Vector.sub (rhs, dot)
                              in
                                (* Predictor *)
                                if not (Array.sub (predArr, nextSym)) then (
                                  Array.update (predArr, nextSym, true);
                                  List.app (fn prId =>
                                    let val pr = Vector.sub (rules, prId)
                                    in addOrRelax (col, prId, 0, col, #logProb pr, EBpStart) end
                                  ) (Vector.sub (rulesByLhs, nextSym))
                                ) else ();
                                (* Aycock-Horspool: if `nextSym` already completed at (col, col), advance immediately. *)
                                (case IntMap.find (Array.sub (compBest, col), col) of
                                   NONE => ()
                                 | SOME bySym =>
                                     (case IntMap.find (bySym, nextSym) of
                                        NONE => ()
                                      | SOME compSid =>
                                          let val cGamma = DynArray.sub (stGamma, compSid)
                                          in
                                            addOrRelax (col, rid, dot + 1, start, gamma + cGamma,
                                              EBpComplete (sid, compSid))
                                          end));
                                (* Scanner *)
                                if col < n then
                                  let val (posTag, word) = Vector.sub (sent, col)
                                  in
                                    case leafEmitLogProb (g, nextSym, posTag, word) of
                                      NONE => ()
                                    | SOME emitLp =>
                                        addOrRelax (col + 1, rid, dot + 1, start, gamma + emitLp,
                                          EBpScan (sid, Leaf (Vector.sub (#symNames g, nextSym), word)))
                                  end
                                else ()
                              end
                          end
                      in
                        List.app handleState batch;
                        drainAgenda ()
                      end
              in
                drainAgenda ();
                processColumn (col + 1)
              end

          val () = processColumn 0

          fun buildTree (sid : int) : tree =
            let
              val rid = DynArray.sub (stRule, sid)
              val lhsName = Vector.sub (#symNames g, #lhs (Vector.sub (rules, rid)))
              fun walk (curSid, acc) =
                case DynArray.sub (stBp, curSid) of
                  EBpStart => acc
                | EBpScan (prevSid, leafT) => walk (prevSid, leafT :: acc)
                | EBpComplete (prevSid, doneSid) => walk (prevSid, buildTree doneSid :: acc)
            in
              Node (lhsName, walk (sid, []))
            end

          (* Check completed start nonterminals spanning [0, n), plus single-leaf start edge case. *)
          val bestResult = ref (NONE : (tree * real) option)
          val () =
            case IntMap.find (Array.sub (compBest, n), 0) of
              NONE => ()
            | SOME bySym =>
                Vector.app (fn (startSym, sLp) =>
                  case IntMap.find (bySym, startSym) of
                    NONE => ()
                  | SOME compSid =>
                      let val totLp = sLp + DynArray.sub (stGamma, compSid)
                      in
                        case !bestResult of
                          NONE => bestResult := SOME (buildTree compSid, totLp)
                        | SOME (_, bLp) =>
                            if totLp > bLp then bestResult := SOME (buildTree compSid, totLp)
                            else ()
                      end) (#starts g)

          val () =
            if n = 1 then
              let val (posTag, word) = Vector.sub (sent, 0)
              in
                Vector.app (fn (startSym, sLp) =>
                  case leafEmitLogProb (g, startSym, posTag, word) of
                    NONE => ()
                  | SOME emitLp =>
                      let val totLp = sLp + emitLp
                      in
                        case !bestResult of
                          NONE =>
                            bestResult := SOME (Leaf (Vector.sub (#symNames g, startSym), word), totLp)
                        | SOME (_, bLp) =>
                            if totLp > bLp then
                              bestResult := SOME (Leaf (Vector.sub (#symNames g, startSym), word), totLp)
                            else ()
                      end) (#starts g)
              end
            else ()
        in
          Option.map (fn (t, lp) => (t, Math.exp lp)) (!bestResult)
        end
    end

  (* ---- Transition-Based Dependency Parsing (ArcStandard / ArcEager / ArcHybrid / Swap) ---- *)

  datatype dep_action =
      ActShift
    | ActReduce
    | ActSwap
    | ActLeftArc of string
    | ActRightArc of string

  fun actionKey (act : dep_action) : string =
    case act of
      ActShift => "S"
    | ActReduce => "R"
    | ActSwap => "W"
    | ActLeftArc r => "L:" ^ r
    | ActRightArc r => "R:" ^ r

  fun systemToString (sys : transition_system) : string =
    case sys of
      ArcStandard => "ArcStandard"
    | ArcEager => "ArcEager"
    | ArcHybrid => "ArcHybrid"
    | Swap => "Swap"

  fun systemFromString (s : string) : transition_system option =
    case s of
      "ArcStandard" => SOME ArcStandard
    | "ArcEager" => SOME ArcEager
    | "ArcHybrid" => SOME ArcHybrid
    | "Swap" => SOME Swap
    | _ => NONE

  type dep_model = {
    system : transition_system,
    actions : dep_action vector,
    features : (int * real) vector StringMap.map
  }

  type sent_tokens = {
    forms : string vector,
    lowers : string vector,
    lemmas : string vector,
    pos : string vector
  }

  fun prepSentenceTokens (toks : NlpDoc.token vector) : sent_tokens =
    let
      val n = Vector.length toks
      fun getForm i = if i = 0 then "<ROOT>" else #form (Vector.sub (toks, i - 1))
      fun getLower i = if i = 0 then "<ROOT>" else CaseFold.toLowerString (getForm i)
      fun getLemma i =
        if i = 0 then "<ROOT>"
        else
          case #lemma (Vector.sub (toks, i - 1)) of
            SOME lm => CaseFold.toLowerString lm
          | NONE => getLower i
      fun getPos i =
        if i = 0 then "<ROOT>"
        else
          let val t = Vector.sub (toks, i - 1)
          in
            case #upos t of
              SOME u => u
            | NONE => Option.getOpt (#xpos t, "<UNK>")
          end
    in
      {
        forms = Vector.tabulate (n + 1, getForm),
        lowers = Vector.tabulate (n + 1, getLower),
        lemmas = Vector.tabulate (n + 1, getLemma),
        pos = Vector.tabulate (n + 1, getPos)
      }
    end

  fun distBucket (a : int, b : int) : string =
    if a <= 0 orelse b <= 0 then "R"
    else
      let
        val diff = b - a
        val sign = if diff < 0 then "-" else "+"
        val ad = Int.abs diff
      in
        if ad <= 1 then sign ^ "1"
        else if ad = 2 then sign ^ "2"
        else if ad = 3 then sign ^ "3"
        else if ad <= 5 then sign ^ "4-5"
        else sign ^ "6+"
      end

  fun extractDepFeatures
        (st : sent_tokens,
         stack : int list,
         buf : int list,
         heads : int array,
         deprels : string array,
         lc1 : int array,
         lc2 : int array,
         rc1 : int array,
         rc2 : int array,
         lval : int array,
         rval : int array) : string list =
    let
      val (s0, s1, s2) =
        case stack of
          [] => (~1, ~1, ~1)
        | a :: [] => (a, ~1, ~1)
        | a :: b :: [] => (a, b, ~1)
        | a :: b :: c :: _ => (a, b, c)
      val (b0, b1, b2) =
        case buf of
          [] => (~1, ~1, ~1)
        | a :: [] => (a, ~1, ~1)
        | a :: b :: [] => (a, b, ~1)
        | a :: b :: c :: _ => (a, b, c)

      fun w i = if i < 0 then "<NONE>" else Vector.sub (#lowers st, i)
      fun rw i = if i < 0 then "<NONE>" else Vector.sub (#forms st, i)
      fun lm i = if i < 0 then "<NONE>" else Vector.sub (#lemmas st, i)
      fun p i = if i < 0 then "<NONE>" else Vector.sub (#pos st, i)
      fun wp i = w i ^ "/" ^ p i
      fun childP i = if i <= 0 then "<NONE>" else Vector.sub (#pos st, i)
      fun childR i = if i <= 0 then "<NONE>" else Array.sub (deprels, i)
      fun lv i = if i < 0 then "0" else Int.toString (Int.min (4, Array.sub (lval, i)))
      fun rv i = if i < 0 then "0" else Int.toString (Int.min (4, Array.sub (rval, i)))

      val s0w = w s0
      val s0rw = rw s0
      val s0l = lm s0
      val s0p = p s0
      val s0wp = wp s0
      val s1w = w s1
      val s1p = p s1
      val s1wp = wp s1
      val s2p = p s2
      val b0w = w b0
      val b0rw = rw b0
      val b0l = lm b0
      val b0p = p b0
      val b0wp = wp b0
      val b1w = w b1
      val b1p = p b1
      val b2p = p b2

      val s0lc1 = if s0 >= 0 then Array.sub (lc1, s0) else ~1
      val s0rc1 = if s0 >= 0 then Array.sub (rc1, s0) else ~1
      val s0lc2 = if s0 >= 0 then Array.sub (lc2, s0) else ~1
      val s0rc2 = if s0 >= 0 then Array.sub (rc2, s0) else ~1
      val s1lc1 = if s1 >= 0 then Array.sub (lc1, s1) else ~1
      val s1rc1 = if s1 >= 0 then Array.sub (rc1, s1) else ~1
      val b0lc1 = if b0 >= 0 then Array.sub (lc1, b0) else ~1

      val s0h = if s0 >= 0 then Array.sub (heads, s0) else ~1
      val s0hp = if s0h >= 0 then p s0h else "<NOH>"
      val s0hr = if s0 >= 0 andalso s0h >= 0 then Array.sub (deprels, s0) else "<NOH>"

      val dS0B0 = distBucket (s0, b0)
      val dS1S0 = distBucket (s1, s0)
      val ordS1S0 =
        if s1 <= 0 orelse s0 <= 0 then "ord=0"
        else if s1 < s0 then "ord=<"
        else "ord=>"
    in
      [
        "bias",
        "s0w=" ^ s0w, "s0rw=" ^ s0rw, "s0l=" ^ s0l, "s0p=" ^ s0p, "s0wp=" ^ s0wp,
        "s1w=" ^ s1w, "s1p=" ^ s1p, "s1wp=" ^ s1wp,
        "s2p=" ^ s2p,
        "b0w=" ^ b0w, "b0rw=" ^ b0rw, "b0l=" ^ b0l, "b0p=" ^ b0p, "b0wp=" ^ b0wp,
        "b1w=" ^ b1w, "b1p=" ^ b1p,
        "b2p=" ^ b2p,
        "s0b0pp=" ^ s0p ^ "|" ^ b0p,
        "s0b0ww=" ^ s0w ^ "|" ^ b0w,
        "s0b0wpp=" ^ s0wp ^ "|" ^ b0p,
        "s0b0pwp=" ^ s0p ^ "|" ^ b0wp,
        "s0b0wpwp=" ^ s0wp ^ "|" ^ b0wp,
        "s1s0pp=" ^ s1p ^ "|" ^ s0p,
        "s1s0ww=" ^ s1w ^ "|" ^ s0w,
        "s1s0wpp=" ^ s1wp ^ "|" ^ s0p,
        "s1s0pwp=" ^ s1p ^ "|" ^ s0wp,
        "s1s0wpwp=" ^ s1wp ^ "|" ^ s0wp,
        "b0b1pp=" ^ b0p ^ "|" ^ b1p,
        "s0b0b1=" ^ s0p ^ "|" ^ b0p ^ "|" ^ b1p,
        "s1s0b0=" ^ s1p ^ "|" ^ s0p ^ "|" ^ b0p,
        "s2s1s0=" ^ s2p ^ "|" ^ s1p ^ "|" ^ s0p,
        "s0lc1=" ^ s0p ^ "|" ^ childP s0lc1 ^ "|" ^ childR s0lc1,
        "s0rc1=" ^ s0p ^ "|" ^ childP s0rc1 ^ "|" ^ childR s0rc1,
        "s0lc2=" ^ s0p ^ "|" ^ childP s0lc2 ^ "|" ^ childR s0lc2,
        "s0rc2=" ^ s0p ^ "|" ^ childP s0rc2 ^ "|" ^ childR s0rc2,
        "s1lc1=" ^ s1p ^ "|" ^ childP s1lc1 ^ "|" ^ childR s1lc1,
        "s1rc1=" ^ s1p ^ "|" ^ childP s1rc1 ^ "|" ^ childR s1rc1,
        "b0lc1=" ^ b0p ^ "|" ^ childP b0lc1 ^ "|" ^ childR b0lc1,
        "s0b0lc1=" ^ s0p ^ "|" ^ b0p ^ "|" ^ childP b0lc1,
        "s1s0lc1=" ^ s1p ^ "|" ^ s0p ^ "|" ^ childP s0lc1,
        "s1s0rc1=" ^ s1p ^ "|" ^ s0p ^ "|" ^ childP s0rc1,
        "s0h=" ^ s0p ^ "|" ^ s0hp ^ "|" ^ s0hr,
        "s0b0d=" ^ s0p ^ "|" ^ b0p ^ "|" ^ dS0B0,
        "s1s0d=" ^ s1p ^ "|" ^ s0p ^ "|" ^ dS1S0,
        "s0val=" ^ s0p ^ "|" ^ lv s0 ^ "|" ^ rv s0,
        "b0val=" ^ b0p ^ "|" ^ lv b0,
        "ordpp=" ^ ordS1S0 ^ "|" ^ s1p ^ "|" ^ s0p,
        "ordww=" ^ ordS1S0 ^ "|" ^ s1w ^ "|" ^ s0w,
        "ord3=" ^ ordS1S0 ^ "|" ^ s1p ^ "|" ^ s0p ^ "|" ^ b0p
      ]
    end

  fun isActionValid (sys : transition_system,
                     stack : int list,
                     buf : int list,
                     heads : int array,
                     act : dep_action) : bool =
    case (sys, act) of
      (ArcStandard, ActShift) => not (List.null buf)
    | (ArcStandard, ActLeftArc _) =>
        (case stack of _ :: s1 :: _ => s1 <> 0 | _ => false)
    | (ArcStandard, ActRightArc _) =>
        (case stack of _ :: s1 :: _ => s1 <> 0 orelse List.null buf | _ => false)
    | (ArcStandard, ActReduce) => false
    | (ArcStandard, ActSwap) => false
    | (Swap, ActShift) => not (List.null buf)
    | (Swap, ActLeftArc _) =>
        (case stack of _ :: s1 :: _ => s1 <> 0 | _ => false)
    | (Swap, ActRightArc _) =>
        (case stack of _ :: s1 :: _ => s1 <> 0 orelse List.null buf | _ => false)
    | (Swap, ActSwap) =>
        (case stack of s0 :: s1 :: _ => s1 <> 0 andalso s1 < s0 | _ => false)
    | (Swap, ActReduce) => false
    | (ArcEager, ActShift) => not (List.null buf)
    | (ArcEager, ActReduce) =>
        (case stack of s0 :: _ => s0 <> 0 andalso Array.sub (heads, s0) >= 0 | _ => false)
    | (ArcEager, ActLeftArc _) =>
        (case (stack, buf) of
           (s0 :: _, _ :: _) => s0 <> 0 andalso Array.sub (heads, s0) < 0
         | _ => false)
    | (ArcEager, ActRightArc _) =>
        (case (stack, buf) of
           (_ :: _, b0 :: _) => Array.sub (heads, b0) < 0
         | _ => false)
    | (ArcEager, ActSwap) => false
    | (ArcHybrid, ActShift) => not (List.null buf)
    | (ArcHybrid, ActLeftArc _) =>
        (case (stack, buf) of (s0 :: _, _ :: _) => s0 <> 0 | _ => false)
    | (ArcHybrid, ActRightArc _) =>
        (case stack of s0 :: s1 :: _ => s0 <> 0 andalso (s1 <> 0 orelse List.null buf) | _ => false)
    | (ArcHybrid, ActReduce) => false
    | (ArcHybrid, ActSwap) => false

  fun applyDepAction
        (sys : transition_system,
         stack : int list,
         buf : int list,
         heads : int array,
         deprels : string array,
         lc1 : int array,
         lc2 : int array,
         rc1 : int array,
         rc2 : int array,
         lval : int array,
         rval : int array,
         loc : int array,
         act : dep_action) : int list * int list =
    let
      fun attachArc (h : int, dep : int, rel : string) =
        let in
          Array.update (heads, dep, h);
          Array.update (deprels, dep, rel);
          if dep < h then (
            Array.update (lval, h, Array.sub (lval, h) + 1);
            let val cur1 = Array.sub (lc1, h)
            in
              if cur1 < 0 orelse dep < cur1 then (
                Array.update (lc2, h, cur1);
                Array.update (lc1, h, dep)
              ) else
                let val cur2 = Array.sub (lc2, h)
                in if cur2 < 0 orelse dep < cur2 then Array.update (lc2, h, dep) else () end
            end
          ) else (
            Array.update (rval, h, Array.sub (rval, h) + 1);
            let val cur1 = Array.sub (rc1, h)
            in
              if cur1 < 0 orelse dep > cur1 then (
                Array.update (rc2, h, cur1);
                Array.update (rc1, h, dep)
              ) else
                let val cur2 = Array.sub (rc2, h)
                in if cur2 < 0 orelse dep > cur2 then Array.update (rc2, h, dep) else () end
            end
          )
        end
    in
      case (sys, act) of
        (_, ActShift) =>
          (case buf of
             b0 :: restB => (
               Array.update (loc, b0, 1);
               (b0 :: stack, restB)
             )
           | [] => (stack, buf))
      | (ArcEager, ActReduce) =>
          (case stack of
             s0 :: restS => (
               Array.update (loc, s0, 0);
               (restS, buf)
             )
           | [] => (stack, buf))
      | (ArcEager, ActLeftArc rel) =>
          (case (stack, buf) of
             (s0 :: restS, b0 :: _) => (
               attachArc (b0, s0, rel);
               Array.update (loc, s0, 0);
               (restS, buf)
             )
           | _ => (stack, buf))
      | (ArcEager, ActRightArc rel) =>
          (case (stack, buf) of
             (s0 :: _, b0 :: restB) => (
               attachArc (s0, b0, rel);
               Array.update (loc, b0, 1);
               (b0 :: stack, restB)
             )
           | _ => (stack, buf))
      | (ArcHybrid, ActLeftArc rel) =>
          (case (stack, buf) of
             (s0 :: restS, b0 :: _) => (
               attachArc (b0, s0, rel);
               Array.update (loc, s0, 0);
               (restS, buf)
             )
           | _ => (stack, buf))
      | (ArcHybrid, ActRightArc rel) =>
          (case stack of
             s0 :: s1 :: restS => (
               attachArc (s1, s0, rel);
               Array.update (loc, s0, 0);
               (s1 :: restS, buf)
             )
           | _ => (stack, buf))
      | (Swap, ActSwap) =>
          (case stack of
             s0 :: s1 :: restS => (
               Array.update (loc, s1, 2);
               (s0 :: restS, s1 :: buf)
             )
           | _ => (stack, buf))
      | (_, ActLeftArc rel) =>
          (case stack of
             s0 :: s1 :: restS => (
               attachArc (s0, s1, rel);
               Array.update (loc, s1, 0);
               (s0 :: restS, buf)
             )
           | _ => (stack, buf))
      | (_, ActRightArc rel) =>
          (case stack of
             s0 :: s1 :: restS => (
               attachArc (s1, s0, rel);
               Array.update (loc, s0, 0);
               (s1 :: restS, buf)
             )
           | _ => (stack, buf))
      | _ => (stack, buf)
    end

  fun isTerminal (sys : transition_system, stack : int list, buf : int list) : bool =
    case sys of
      ArcEager => List.null buf
    | _ => List.null buf andalso List.length stack <= 1

  (* Compute projective in-order traversal positions for Swap oracle (Nivre 2009). *)
  fun computeMpcOrder (n : int, goldHeads : int array) : int array =
    let
      val children : int list array = Array.array (n + 1, [])
      fun collect i =
        if i <= 0 then ()
        else (
          let val h = Array.sub (goldHeads, i)
          in Array.update (children, h, i :: Array.sub (children, h)) end;
          collect (i - 1)
        )
      val () = collect n
      val order = Array.array (n + 1, 0)
      val counter = ref 0
      fun dfs u =
        let
          val cs = Array.sub (children, u)
          val lefts = List.filter (fn c => c < u) cs
          val rights = List.filter (fn c => c > u) cs
        in
          List.app dfs lefts;
          Array.update (order, u, !counter);
          counter := !counter + 1;
          List.app dfs rights
        end
    in
      dfs 0;
      order
    end

  (* Dynamic oracle cost for ArcEager & ArcHybrid; static oracle action for ArcStandard & Swap. *)
  fun dynamicOracleCost
        (sys : transition_system,
         n : int,
         goldHeads : int array,
         goldRels : string array,
         stack : int list,
         buf : int list,
         heads : int array,
         loc : int array,
         act : dep_action) : int =
    case sys of
      ArcEager =>
        (case act of
           ActShift =>
             (case buf of
                [] => 1000000
              | b0 :: _ =>
                  let
                    val cHead =
                      if Array.sub (heads, b0) < 0
                         andalso Array.sub (loc, Array.sub (goldHeads, b0)) = 1
                      then 1 else 0
                    val cDeps = List.foldl (fn (s, acc) =>
                      if s <> 0 andalso Array.sub (heads, s) < 0
                         andalso Array.sub (goldHeads, s) = b0
                      then acc + 1 else acc) 0 stack
                  in
                    cHead + cDeps
                  end)
         | ActReduce =>
             (case stack of
                [] => 1000000
              | s0 :: _ =>
                  List.foldl (fn (k, acc) =>
                    if Array.sub (heads, k) < 0 andalso Array.sub (goldHeads, k) = s0
                    then acc + 1 else acc) 0 buf)
         | ActLeftArc rel =>
             (case (stack, buf) of
                (s0 :: _, b0 :: _) =>
                  let
                    val cHead = if Array.sub (goldHeads, s0) <> b0 then 2 else 0
                    val cRel =
                      if Array.sub (goldHeads, s0) = b0 andalso rel <> Array.sub (goldRels, s0)
                      then 1 else 0
                    val cRight = List.foldl (fn (k, acc) =>
                      if Array.sub (heads, k) < 0 andalso Array.sub (goldHeads, k) = s0
                      then acc + 2 else acc) 0 buf
                  in
                    cHead + cRel + cRight
                  end
              | _ => 1000000)
         | ActRightArc rel =>
             (case (stack, buf) of
                (s0 :: _, b0 :: _) =>
                  let
                    val cHead = if Array.sub (goldHeads, b0) <> s0 then 2 else 0
                    val cRel =
                      if Array.sub (goldHeads, b0) = s0 andalso rel <> Array.sub (goldRels, b0)
                      then 1 else 0
                    val cLeft = List.foldl (fn (s, acc) =>
                      if s <> 0 andalso Array.sub (heads, s) < 0
                         andalso Array.sub (goldHeads, s) = b0
                      then acc + 2 else acc) 0 stack
                  in
                    cHead + cRel + cLeft
                  end
              | _ => 1000000)
         | ActSwap => 1000000)
    | ArcHybrid =>
        (case act of
           ActShift =>
             (case (stack, buf) of
                ([], _) => 1000000
              | (_, []) => 1000000
              | (s0 :: restS, b0 :: _) =>
                  let
                    val cDeps = List.foldl (fn (s, acc) =>
                      if s <> 0 andalso Array.sub (goldHeads, s) = b0
                      then acc + 1 else acc) 0 stack
                    val cHead =
                      if List.exists (fn k => Array.sub (goldHeads, b0) = k) restS
                      then 1 else 0
                  in
                    cDeps + cHead
                  end)
         | ActLeftArc rel =>
             (case (stack, buf) of
                (s0 :: _, b0 :: _) =>
                  let
                    val cHead = if Array.sub (goldHeads, s0) <> b0 then 2 else 0
                    val cRel =
                      if Array.sub (goldHeads, s0) = b0 andalso rel <> Array.sub (goldRels, s0)
                      then 1 else 0
                    val cRight = List.foldl (fn (k, acc) =>
                      if Array.sub (goldHeads, k) = s0 then acc + 2 else acc) 0 buf
                  in
                    cHead + cRel + cRight
                  end
              | _ => 1000000)
         | ActRightArc rel =>
             (case stack of
                s0 :: s1 :: _ =>
                  let
                    val cHead = if Array.sub (goldHeads, s0) <> s1 then 2 else 0
                    val cRel =
                      if Array.sub (goldHeads, s0) = s1 andalso rel <> Array.sub (goldRels, s0)
                      then 1 else 0
                    val cRight = List.foldl (fn (k, acc) =>
                      if Array.sub (goldHeads, k) = s0 then acc + 2 else acc) 0 buf
                  in
                    cHead + cRel + cRight
                  end
              | _ => 1000000)
         | _ => 1000000)
    | _ =>
        (* Fallback unused for ArcStandard/Swap static oracle *)
        (ignore n; 0)

  fun staticOracleAction
        (sys : transition_system,
         n : int,
         goldHeads : int array,
         goldRels : string array,
         goldChildCounts : int array,
         attachedChildCounts : int array,
         mpcOrder : int array,
         stack : int list,
         buf : int list) : dep_action =
    let
      fun allChildrenAttached u =
        Array.sub (attachedChildCounts, u) >= Array.sub (goldChildCounts, u)
      fun incAttached h =
        Array.update (attachedChildCounts, h, Array.sub (attachedChildCounts, h) + 1)
    in
      case sys of
        ArcStandard =>
          (case stack of
             s0 :: s1 :: _ =>
               if s1 <> 0 andalso Array.sub (goldHeads, s1) = s0 andalso allChildrenAttached s1 then
                 (incAttached s0; ActLeftArc (Array.sub (goldRels, s1)))
               else if Array.sub (goldHeads, s0) = s1 andalso allChildrenAttached s0
                       andalso (s1 <> 0 orelse List.null buf) then
                 (incAttached s1; ActRightArc (Array.sub (goldRels, s0)))
               else if not (List.null buf) then ActShift
               else if s1 <> 0 andalso Array.sub (goldHeads, s1) = s0 then
                 (incAttached s0; ActLeftArc (Array.sub (goldRels, s1)))
               else
                 (incAttached s1; ActRightArc (Array.sub (goldRels, s0)))
           | _ => ActShift)
      | Swap =>
          (case stack of
             s0 :: s1 :: _ =>
               if s1 <> 0 andalso Array.sub (goldHeads, s1) = s0 andalso allChildrenAttached s1 then
                 (incAttached s0; ActLeftArc (Array.sub (goldRels, s1)))
               else if Array.sub (goldHeads, s0) = s1 andalso allChildrenAttached s0
                       andalso (s1 <> 0 orelse List.null buf) then
                 (incAttached s1; ActRightArc (Array.sub (goldRels, s0)))
               else if s1 <> 0 andalso s1 < s0
                       andalso Array.sub (mpcOrder, s0) < Array.sub (mpcOrder, s1) then
                 ActSwap
               else if not (List.null buf) then ActShift
               else if s1 <> 0 andalso Array.sub (goldHeads, s1) = s0 then
                 (incAttached s0; ActLeftArc (Array.sub (goldRels, s1)))
               else
                 (incAttached s1; ActRightArc (Array.sub (goldRels, s0)))
           | _ => ActShift)
      | ArcEager =>
          (case (stack, buf) of
             (s0 :: _, b0 :: _) =>
               if s0 <> 0 andalso Array.sub (goldHeads, s0) = b0 then
                 (incAttached b0; ActLeftArc (Array.sub (goldRels, s0)))
               else if Array.sub (goldHeads, b0) = s0 then
                 (incAttached s0; ActRightArc (Array.sub (goldRels, b0)))
               else if s0 <> 0 andalso allChildrenAttached s0
                       andalso (Array.sub (goldHeads, s0) < b0 orelse
                                List.exists (fn s => s = Array.sub (goldHeads, s0)) (tl stack)) then
                 ActReduce
               else ActShift
           | _ => ActShift)
      | ArcHybrid =>
          (case (stack, buf) of
             (s0 :: _, b0 :: _) =>
               if s0 <> 0 andalso Array.sub (goldHeads, s0) = b0 andalso allChildrenAttached s0 then
                 (incAttached b0; ActLeftArc (Array.sub (goldRels, s0)))
               else
                 (case stack of
                    s0' :: s1 :: _ =>
                      if s0' <> 0 andalso Array.sub (goldHeads, s0') = s1 andalso allChildrenAttached s0' then
                        (incAttached s1; ActRightArc (Array.sub (goldRels, s0')))
                      else ActShift
                  | _ => ActShift)
           | (s0 :: s1 :: _, []) =>
               (incAttached s1; ActRightArc (Array.sub (goldRels, s0)))
           | _ => ActShift)
    end

  type dep_sent_data = {
    st : sent_tokens,
    n : int,
    goldHeads : int array,
    goldRels : string array,
    goldChildCounts : int array,
    mpcOrder : int array
  }

  fun validateSentenceGold (toks : NlpDoc.token vector) : dep_sent_data =
    let
      val n = Vector.length toks
      val goldHeads = Array.array (n + 1, 0)
      val goldRels = Array.array (n + 1, "root")
      val goldChildCounts = Array.array (n + 1, 0)
      fun fill i =
        if i >= n then ()
        else
          let
            val t = Vector.sub (toks, i)
            val h =
              case #head t of
                SOME hv => hv
              | NONE => NlpError.fail (NlpError.Format, "missing dependency head in training doc")
            val r =
              case #deprel t of
                SOME rv =>
                  if rv = "" then NlpError.fail (NlpError.Format, "empty deprel in training doc")
                  else rv
              | NONE => NlpError.fail (NlpError.Format, "missing deprel in training doc")
            val () =
              if h < 0 orelse h > n orelse h = i + 1 then
                NlpError.fail (NlpError.Format,
                  "invalid dependency head " ^ Int.toString h ^ " at token " ^ Int.toString (i + 1))
              else ()
          in
            Array.update (goldHeads, i + 1, h);
            Array.update (goldRels, i + 1, r);
            Array.update (goldChildCounts, h, Array.sub (goldChildCounts, h) + 1);
            fill (i + 1)
          end
      val () = fill 0
      (* Check for cycles: every node 1..n must reach 0 in <= n steps. *)
      fun checkTree i =
        if i > n then ()
        else
          let
            fun walk (cur, steps) =
              if cur = 0 then ()
              else if steps > n then
                NlpError.fail (NlpError.Format, "cycle in gold dependency tree")
              else walk (Array.sub (goldHeads, cur), steps + 1)
          in
            walk (i, 0);
            checkTree (i + 1)
          end
      val () = checkTree 1
    in
      {
        st = prepSentenceTokens toks,
        n = n,
        goldHeads = goldHeads,
        goldRels = goldRels,
        goldChildCounts = goldChildCounts,
        mpcOrder = computeMpcOrder (n, goldHeads)
      }
    end

  type dep_cell = {
    act : int,
    w : real ref,
    acc : real ref,
    last : int ref
  }

  fun trainDepParser ({system, epochs, seed} : {system : transition_system, epochs : int, seed : Word64.word})
                     (docs : NlpDoc.t list) : dep_model =
    let
      val () =
        if epochs < 1 then
          NlpError.fail (NlpError.Format, "trainDepParser requires epochs >= 1")
        else ()
      val totalTokensRef = ref 0
      val sentRev : dep_sent_data list ref = ref []

      fun addSentToks toks =
        let val n = Vector.length toks
        in
          if n = 0 then ()
          else (
            totalTokensRef := !totalTokensRef + n;
            NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, !totalTokensRef);
            sentRev := validateSentenceGold toks :: !sentRev
          )
        end

      val () = List.app (fn doc =>
        let
          val sents = NlpDoc.sentences doc
          val ns = Vector.length sents
        in
          if ns = 0 then addSentToks (NlpDoc.tokens doc)
          else
            let
              fun loop i =
                if i >= ns then ()
                else (addSentToks (NlpDoc.sentenceTokens (doc, i)); loop (i + 1))
            in
              loop 0
            end
        end) docs

      val () =
        if List.null (!sentRev) then
          NlpError.fail (NlpError.Format, "trainDepParser corpus has no tokens")
        else ()

      val sents = Vector.fromList (List.rev (!sentRev))
      val numSents = Vector.length sents

      (* Collect all action labels across the corpus and system. *)
      val relSet = ref StringSet.empty
      val () = Vector.app (fn (sd : dep_sent_data) =>
        let
          fun loop i =
            if i > #n sd then ()
            else (relSet := StringSet.add (!relSet, Array.sub (#goldRels sd, i)); loop (i + 1))
        in
          loop 1
        end) sents
      val rels = StringSet.toList (!relSet)
      val baseActions =
        case system of
          ArcStandard => [ActShift]
        | ArcEager => [ActShift, ActReduce]
        | ArcHybrid => [ActShift]
        | Swap => [ActShift, ActSwap]
      val allActions =
        baseActions
        @ List.map ActLeftArc rels
        @ List.map ActRightArc rels
      val actions = Vector.fromList allActions
      val numActions = Vector.length actions
      val actToId =
        Vector.foldli (fn (i, a, m) => StringMap.insert (m, actionKey a, i)) StringMap.empty actions

      fun actionId (a : dep_action) : int = StringMap.lookup (actToId, actionKey a)

      (* Dynamic feature table. *)
      val featTable : int StringTable.table = StringTable.new 512
      val featNames = DynArray.new (512, "")
      val featCells : dep_cell list DynArray.t = DynArray.new (512, [])

      fun internFeat (f : string) : int =
        case StringTable.find (featTable, f) of
          SOME id => id
        | NONE =>
            let
              val id = DynArray.length featNames
              val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, id + 1)
            in
              StringTable.insert (featTable, f, id);
              DynArray.push (featNames, f);
              DynArray.push (featCells, []);
              id
            end

      fun updFeat (fid : int, aid : int, delta : real, step : int) : unit =
        let
          val cells = DynArray.sub (featCells, fid)
          fun find [] =
                DynArray.update (featCells, fid,
                  {act = aid, w = ref delta, acc = ref 0.0, last = ref step} :: cells)
            | find ((c : dep_cell) :: rest) =
                if #act c = aid then
                  let
                    val elapsed = step - !(#last c)
                    val oldW = !(#w c)
                  in
                    if elapsed > 0 then
                      (#acc c) := !(#acc c) + Real.fromInt elapsed * oldW
                    else ();
                    (#last c) := step;
                    (#w c) := oldW + delta
                  end
                else find rest
        in
          find cells
        end

      val scoresBuf = Array.array (numActions, 0.0)

      fun scoreFeatures (featIds : int list) : unit =
        let
          fun zero i = if i >= numActions then () else (Array.update (scoresBuf, i, 0.0); zero (i + 1))
          val () = zero 0
        in
          List.app (fn fid =>
            List.app (fn (c : dep_cell) =>
              let val a = #act c
              in Array.update (scoresBuf, a, Array.sub (scoresBuf, a) + !(#w c)) end
            ) (DynArray.sub (featCells, fid))
          ) featIds
        end

      val stepRef = ref 0
      val rngRef = ref (Random.fromSeed seed)
      val order = Array.tabulate (numSents, fn i => i)

      fun shuffleOrder () =
        let
          fun down i =
            if i <= 0 then ()
            else
              let
                val (j, rng') = Random.int (0, i) (!rngRef)
                val () = rngRef := rng'
                val tmp = Array.sub (order, i)
              in
                Array.update (order, i, Array.sub (order, j));
                Array.update (order, j, tmp);
                down (i - 1)
              end
        in
          down (numSents - 1)
        end

      fun trainSentence (epochIdx : int, sd : dep_sent_data) : unit =
        let
          val n = #n sd
          val heads = Array.array (n + 1, ~1)
          val deprels = Array.array (n + 1, "")
          val lc1 = Array.array (n + 1, ~1)
          val lc2 = Array.array (n + 1, ~1)
          val rc1 = Array.array (n + 1, ~1)
          val rc2 = Array.array (n + 1, ~1)
          val lval = Array.array (n + 1, 0)
          val rval = Array.array (n + 1, 0)
          val loc = Array.array (n + 1, 2)
          val () = Array.update (loc, 0, 1)
          val attachedCounts = Array.array (n + 1, 0)
          val maxSteps = 4 * n * n + 8

          fun loop (stack, buf, steps) =
            if isTerminal (system, stack, buf) orelse steps >= maxSteps then ()
            else
              let
                val feats = extractDepFeatures (#st sd, stack, buf, heads, deprels, lc1, lc2, rc1, rc2, lval, rval)
                val fIds = List.map internFeat feats
                val () = scoreFeatures fIds
                val step = !stepRef
                val () = stepRef := step + 1

                (* Pick highest-scoring valid action. *)
                val bestValidId = ref ~1
                val bestValidScore = ref negInf
                fun findValid i =
                  if i >= numActions then ()
                  else (
                    if isActionValid (system, stack, buf, heads, Vector.sub (actions, i)) then
                      let val sc = Array.sub (scoresBuf, i)
                      in
                        if !bestValidId < 0 orelse sc > !bestValidScore then (
                          bestValidId := i;
                          bestValidScore := sc
                        ) else ()
                      end
                    else ();
                    findValid (i + 1)
                  )
                val () = findValid 0
                val predId = !bestValidId
                val predAct = Vector.sub (actions, predId)

                val (goldId, nextAct) =
                  case system of
                    ArcStandard =>
                      let
                        val ga = staticOracleAction (
                          system, n, #goldHeads sd, #goldRels sd,
                          #goldChildCounts sd, attachedCounts, #mpcOrder sd, stack, buf)
                      in
                        (actionId ga, ga)
                      end
                  | Swap =>
                      let
                        val ga = staticOracleAction (
                          system, n, #goldHeads sd, #goldRels sd,
                          #goldChildCounts sd, attachedCounts, #mpcOrder sd, stack, buf)
                      in
                        (actionId ga, ga)
                      end
                  | _ =>
                      (* Dynamic oracle for ArcEager / ArcHybrid *)
                      let
                        val minCost = ref 1000000
                        val costs = Array.array (numActions, 1000000)
                        fun evalCosts i =
                          if i >= numActions then ()
                          else (
                            if isActionValid (system, stack, buf, heads, Vector.sub (actions, i)) then
                              let val c = dynamicOracleCost (
                                system, n, #goldHeads sd, #goldRels sd,
                                stack, buf, heads, loc, Vector.sub (actions, i))
                              in
                                Array.update (costs, i, c);
                                if c < !minCost then minCost := c else ()
                              end
                            else ();
                            evalCosts (i + 1)
                          )
                        val () = evalCosts 0
                        val bestGoldId = ref ~1
                        val bestGoldSc = ref negInf
                        fun findBestGold i =
                          if i >= numActions then ()
                          else (
                            if Array.sub (costs, i) = !minCost then
                              let val sc = Array.sub (scoresBuf, i)
                              in
                                if !bestGoldId < 0 orelse sc > !bestGoldSc then (
                                  bestGoldId := i;
                                  bestGoldSc := sc
                                ) else ()
                              end
                            else ();
                            findBestGold (i + 1)
                          )
                        val () = findBestGold 0
                        val gid = !bestGoldId
                        val ga = Vector.sub (actions, gid)
                        val followAct =
                          if Array.sub (costs, predId) = !minCost then predAct
                          else if epochIdx >= 2 then
                            let
                              val (coin, rng') = Random.int (0, 9) (!rngRef)
                              val () = rngRef := rng'
                            in
                              if coin < 7 then predAct else ga
                            end
                          else ga
                      in
                        (if Array.sub (costs, predId) = !minCost then predId else gid, followAct)
                      end

                val () =
                  if predId <> goldId then
                    List.app (fn fid => (
                      updFeat (fid, goldId, 1.0, step);
                      updFeat (fid, predId, ~1.0, step)
                    )) fIds
                  else ()

                val (stack', buf') =
                  applyDepAction (system, stack, buf, heads, deprels,
                    lc1, lc2, rc1, rc2, lval, rval, loc, nextAct)
              in
                loop (stack', buf', steps + 1)
              end
        in
          loop ([0], List.tabulate (n, fn i => i + 1), 0)
        end

      fun runEpochs ep =
        if ep >= epochs then ()
        else (
          shuffleOrder ();
          let
            fun runI i =
              if i >= numSents then ()
              else (
                trainSentence (ep, Vector.sub (sents, Array.sub (order, i)));
                runI (i + 1)
              )
          in
            runI 0
          end;
          runEpochs (ep + 1)
        )
      val () = runEpochs 0

      val totalSteps = if !stepRef < 1 then 1 else !stepRef
      val invSteps = 1.0 / Real.fromInt totalSteps
      val numFeats = DynArray.length featNames

      fun finalizeFeats (fid, m) =
        if fid >= numFeats then m
        else
          let
            val cells = DynArray.sub (featCells, fid)
            val kept = List.mapPartial (fn (c : dep_cell) =>
              let
                val elapsed = totalSteps - !(#last c)
                val finalAcc = !(#acc c) + Real.fromInt elapsed * !(#w c)
                val avgW = finalAcc * invSteps
              in
                if Real.abs avgW > 1e~12 then SOME (#act c, avgW) else NONE
              end) cells
          in
            if List.null kept then finalizeFeats (fid + 1, m)
            else
              let
                val sorted = ListSort.sort (fn ((a1, _), (a2, _)) => Int.compare (a1, a2)) kept
              in
                finalizeFeats (fid + 1,
                  StringMap.insert (m, DynArray.sub (featNames, fid), Vector.fromList sorted))
              end
          end
    in
      {
        system = system,
        actions = actions,
        features = finalizeFeats (0, StringMap.empty)
      }
    end

  fun parseSentenceDep (model : dep_model) (toks : NlpDoc.token vector) : NlpDoc.token vector =
    let
      val n = Vector.length toks
    in
      if n = 0 then toks
      else
        let
          val sys = #system model
          val actions = #actions model
          val numActions = Vector.length actions
          val fmap = #features model
          val st = prepSentenceTokens toks
          val heads = Array.array (n + 1, ~1)
          val deprels = Array.array (n + 1, "dep")
          val lc1 = Array.array (n + 1, ~1)
          val lc2 = Array.array (n + 1, ~1)
          val rc1 = Array.array (n + 1, ~1)
          val rc2 = Array.array (n + 1, ~1)
          val lval = Array.array (n + 1, 0)
          val rval = Array.array (n + 1, 0)
          val loc = Array.array (n + 1, 2)
          val () = Array.update (loc, 0, 1)
          val scoresBuf = Array.array (numActions, 0.0)
          val maxSteps = 4 * n * n + 8

          fun loop (stack, buf, steps) =
            if isTerminal (sys, stack, buf) orelse steps >= maxSteps then ()
            else
              let
                val feats = extractDepFeatures (st, stack, buf, heads, deprels, lc1, lc2, rc1, rc2, lval, rval)
                fun zero i = if i >= numActions then () else (Array.update (scoresBuf, i, 0.0); zero (i + 1))
                val () = zero 0
                val () = List.app (fn f =>
                  case StringMap.find (fmap, f) of
                    NONE => ()
                  | SOME vec =>
                      Vector.app (fn (aid, w) =>
                        Array.update (scoresBuf, aid, Array.sub (scoresBuf, aid) + w)) vec) feats

                val bestId = ref ~1
                val bestSc = ref negInf
                fun findBest i =
                  if i >= numActions then ()
                  else (
                    if isActionValid (sys, stack, buf, heads, Vector.sub (actions, i)) then
                      let val sc = Array.sub (scoresBuf, i)
                      in
                        if !bestId < 0 orelse sc > !bestSc then (
                          bestId := i;
                          bestSc := sc
                        ) else ()
                      end
                    else ();
                    findBest (i + 1)
                  )
                val () = findBest 0
              in
                if !bestId < 0 then ()
                else
                  let
                    val act = Vector.sub (actions, !bestId)
                    val (stack', buf') =
                      applyDepAction (sys, stack, buf, heads, deprels,
                        lc1, lc2, rc1, rc2, lval, rval, loc, act)
                  in
                    loop (stack', buf', steps + 1)
                  end
              end

          val () = loop ([0], List.tabulate (n, fn i => i + 1), 0)

          (* Ensure every token has a valid head (0 = root fallback for any headless stack node). *)
          fun fixHeadless i =
            if i > n then ()
            else (
              if Array.sub (heads, i) < 0 then (
                Array.update (heads, i, 0);
                Array.update (deprels, i, "root")
              ) else ();
              fixHeadless (i + 1)
            )
          val () = fixHeadless 1
        in
          Vector.tabulate (n, fn i =>
            let val t = Vector.sub (toks, i)
            in
              {
                id = #id t,
                form = #form t,
                span = #span t,
                lemma = #lemma t,
                upos = #upos t,
                xpos = #xpos t,
                feats = #feats t,
                head = SOME (Array.sub (heads, i + 1)),
                deprel = SOME (Array.sub (deprels, i + 1)),
                spaceAfter = #spaceAfter t
              }
            end)
        end
    end

  fun parseDep (model : dep_model) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks = NlpDoc.tokens doc
      val n = Vector.length toks
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
    in
      if n = 0 then doc
      else
        let
          val sents = NlpDoc.sentences doc
          val ns = Vector.length sents
          val newToks =
            if ns = 0 then parseSentenceDep model toks
            else
              let
                val arr = Array.tabulate (n, fn i => Vector.sub (toks, i))
                fun processSent sIdx =
                  if sIdx >= ns then ()
                  else
                    let
                      val s = Vector.sub (sents, sIdx)
                      val lo = #startToken s
                      val hi = #endToken s
                      val subToks = Vector.tabulate (hi - lo, fn k => Vector.sub (toks, lo + k))
                      val parsed = parseSentenceDep model subToks
                      fun writeBack k =
                        if k >= hi - lo then ()
                        else (Array.update (arr, lo + k, Vector.sub (parsed, k)); writeBack (k + 1))
                    in
                      writeBack 0;
                      processSent (sIdx + 1)
                    end
              in
                processSent 0;
                Array.vector arr
              end
        in
          NlpDoc.withTokens newToks doc
        end
    end

  fun depSystem (model : dep_model) : transition_system = #system model

  (* ---- JSON Serialization for `dep_model` ---- *)

  fun realToJson (r : real) : Json.value =
    if not (Real.isFinite r) then Json.Number "0.0"
    else if Real.== (r, 0.0) then Json.Number "0.0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 15)) r
        val buf = CharBuf.new (String.size s + 2)
        val n = String.size s
        fun pushLoop i =
          if i >= n then ()
          else
            let val c = String.sub (s, i)
            in
              if c = #"~" then CharBuf.pushChar (buf, #"-")
              else if c = #"E" then CharBuf.pushChar (buf, #"e")
              else CharBuf.pushChar (buf, c);
              pushLoop (i + 1)
            end
        val () = pushLoop 0
        val res = CharBuf.toString buf
        val sz = String.size res
      in
        if sz > 0 andalso String.sub (res, sz - 1) = #"." then
          Json.Number (res ^ "0")
        else
          Json.Number res
      end

  fun actionToJson (a : dep_action) : Json.value =
    case a of
      ActShift => Json.Object [("op", Json.String "Shift")]
    | ActReduce => Json.Object [("op", Json.String "Reduce")]
    | ActSwap => Json.Object [("op", Json.String "Swap")]
    | ActLeftArc r => Json.Object [("op", Json.String "LeftArc"), ("rel", Json.String r)]
    | ActRightArc r => Json.Object [("op", Json.String "RightArc"), ("rel", Json.String r)]

  fun saveDepModelJson (model : dep_model) : string =
    let
      val actionsJson =
        Json.Array (Vector.foldr (fn (a, acc) => actionToJson a :: acc) [] (#actions model))
      val featEntries =
        StringMap.foldri (fn (fname, wvec, acc) =>
          let
            val wJson = Json.Array (Vector.foldr (fn ((aid, w), a) =>
              Json.Array [Json.int aid, realToJson w] :: a) [] wvec)
          in
            Json.Object [("f", Json.String fname), ("w", wJson)] :: acc
          end) [] (#features model)
    in
      Json.encode (Json.Object [
        ("format", Json.String "rune-nlp-dep-v1"),
        ("system", Json.String (systemToString (#system model))),
        ("actions", actionsJson),
        ("features", Json.Array featEntries)
      ])
    end

  fun loadDepModelJson (lim : NlpLimits.t) (s : string) : dep_model =
    let
      val () = NlpLimits.validate lim
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, String.size s)
      val root =
        Json.parse s
        handle JsonPos.JsonError err =>
          NlpError.fail (NlpError.Format, "invalid JSON dep model: " ^ JsonPos.formatError err)

      fun reqField (obj, name) =
        case Json.getField (name, obj) of
          SOME v => v
        | NONE => NlpError.fail (NlpError.Format, "missing JSON field: " ^ name)
      fun reqString (obj, name) =
        case Json.toStringVal (reqField (obj, name)) of
          SOME str => str
        | NONE => NlpError.fail (NlpError.Format, "expected string for field: " ^ name)
      fun reqArray (obj, name) =
        case Json.toArray (reqField (obj, name)) of
          SOME xs => xs
        | NONE => NlpError.fail (NlpError.Format, "expected array for field: " ^ name)

      val fmt = reqString (root, "format")
      val () =
        if fmt <> "rune-nlp-dep-v1" then
          NlpError.fail (NlpError.Model, "unsupported dep model format: " ^ fmt)
        else ()
      val sysStr = reqString (root, "system")
      val sys =
        case systemFromString sysStr of
          SOME x => x
        | NONE => NlpError.fail (NlpError.Model, "unknown transition_system: " ^ sysStr)

      val actionItems = reqArray (root, "actions")
      val numActions = List.length actionItems
      val () =
        if numActions < 1 then
          NlpError.fail (NlpError.Model, "dep model must contain at least one action")
        else NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, numActions)

      fun parseAction v =
        case reqString (v, "op") of
          "Shift" => ActShift
        | "Reduce" => ActReduce
        | "Swap" => ActSwap
        | "LeftArc" =>
            let val r = reqString (v, "rel")
            in if r = "" then NlpError.fail (NlpError.Model, "empty LeftArc rel") else ActLeftArc r end
        | "RightArc" =>
            let val r = reqString (v, "rel")
            in if r = "" then NlpError.fail (NlpError.Model, "empty RightArc rel") else ActRightArc r end
        | other => NlpError.fail (NlpError.Model, "unknown dep action: " ^ other)

      val actions = Vector.fromList (List.map parseAction actionItems)

      val featItems = reqArray (root, "features")
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, List.length featItems)

      fun parseWeightPair v =
        case Json.toArray v of
          SOME [idV, wV] =>
            let
              val aid =
                case Json.toInt idV of
                  SOME k =>
                    if k < 0 orelse k >= numActions then
                      NlpError.fail (NlpError.Model, "action index out of range in dep model")
                    else k
                | NONE => NlpError.fail (NlpError.Format, "expected integer action index")
              val w =
                case Json.toReal wV of
                  SOME r =>
                    if Real.isFinite r then r
                    else NlpError.fail (NlpError.Model, "non-finite weight in dep model")
                | NONE => NlpError.fail (NlpError.Format, "expected real weight in dep model")
            in
              (aid, w)
            end
        | _ => NlpError.fail (NlpError.Format, "expected [actionId, weight] pair")

      fun parseFeat (item, m) =
        let
          val fname = reqString (item, "f")
          val wPairs = List.map parseWeightPair (reqArray (item, "w"))
        in
          StringMap.insert (m, fname, Vector.fromList wPairs)
        end

      val fmap = List.foldl parseFeat StringMap.empty featItems
    in
      {
        system = sys,
        actions = actions,
        features = fmap
      }
    end
end
